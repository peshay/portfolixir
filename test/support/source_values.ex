defmodule Portfolixir.SourceValues do
  @moduledoc """
  What an expression of a module can come to, read from the module's source, for
  a gate that must know every value and not only the one written at the call.

  `of/3` follows an expression through

    * the branches of a `case`, `cond`, `if`, `with` or `try`, a block's last
      line, and both sides of `++` and `||`;
    * a variable to all it is bound to in its function, a parameter to its
      default, and a private function's to what the module's calls hand in;
    * a call of the module's own function to the body of each of its clauses;
    * a module attribute to its value.

  It answers what is left, each with the function it stands in: a literal, a call
  into another module, or a variable bound in a way it does not follow (a part of
  a pattern, the parameter of a public function). A caller that knows which of
  these are right refuses every other, so what the reading does not follow is
  refused and not missed.
  """

  alias Portfolixir.LibSource

  @typedoc "An entry of `LibSource.defs/1`: a function's name, head and body."
  @type function_def :: {atom(), Macro.t(), Macro.t()}

  @doc """
  What `expression`, standing in the body of `function`, can come to in the
  module `tree` is the syntax tree of (its pipes read as calls).
  """
  @spec of(Macro.t(), function_def(), Macro.t()) :: [{Macro.t(), function_def()}]
  def of(expression, function, tree) do
    module = %{
      functions: LibSource.defs(tree),
      public: public_heads(tree),
      declared: declared_heads(tree),
      attributes: LibSource.attributes(tree)
    }

    expression |> results(function, module, MapSet.new()) |> Enum.uniq()
  end

  defp public_heads(tree) do
    {_tree, heads} =
      Macro.prewalk(tree, [], fn
        {kind, _, [head, _body]} = node, heads when kind in [:def, :defmacro] ->
          {node, [head | heads]}

        node, heads ->
          {node, heads}
      end)

    heads
  end

  # The heads without a body, which hold the defaults of the clauses below them.
  defp declared_heads(tree) do
    for {kind, _, [head]} <- LibSource.nodes(tree),
        kind in [:def, :defp, :defmacro, :defmacrop],
        do: signature(head)
  end

  defp results({:__block__, _, [_ | _] = lines}, function, module, seen),
    do: lines |> List.last() |> results(function, module, seen)

  defp results({joined, _, [left, right]}, function, module, seen) when joined in [:++, :||],
    do: results(left, function, module, seen) ++ results(right, function, module, seen)

  defp results({:if, _, [_condition, branches]}, function, module, seen),
    do:
      branch(branches[:do], function, module, seen) ++
        branch(branches[:else], function, module, seen)

  defp results({kind, _, arguments}, function, module, seen)
       when kind in [:case, :cond, :with, :try, :unless] and is_list(arguments) do
    for {_name, branch} <- List.last(arguments),
        result <- branch(branch, function, module, seen),
        do: result
  end

  defp results({:@, _, [{name, _, context}]} = attribute, function, module, seen)
       when is_atom(context) do
    case module.attributes do
      %{^name => value} -> results(value, function, module, seen)
      _none -> [{attribute, function}]
    end
  end

  defp results({name, _, context} = variable, {_, head, body} = function, module, seen)
       when is_atom(name) and is_atom(context) do
    if {head, name} in seen do
      []
    else
      seen = MapSet.put(seen, {head, name})

      case bound(name, body, function) ++ handed(name, head, function, module) do
        [] ->
          [{variable, function}]

        sources ->
          Enum.flat_map(sources, fn
            {:unread, function} -> [{variable, function}]
            {value, function} -> results(value, function, module, seen)
          end)
      end
    end
  end

  defp results({name, _, arguments} = call, function, module, seen)
       when is_atom(name) and is_list(arguments) do
    clauses = own_clauses(module, name, length(arguments))

    cond do
      clauses == [] ->
        [{call, function}]

      {name, length(arguments)} in seen ->
        []

      true ->
        seen = MapSet.put(seen, {name, length(arguments)})
        Enum.flat_map(clauses, fn {_, _, body} = clause -> branch(body, clause, module, seen) end)
    end
  end

  defp results(value, function, _module, _seen), do: [{value, function}]

  # A branch is an expression, a list of `->` clauses, or a function's `[do: _]`.
  defp branch([{:->, _, _} | _] = clauses, function, module, seen),
    do:
      Enum.flat_map(clauses, fn {:->, _, [_, body]} -> results(body, function, module, seen) end)

  defp branch([{:do, _} | _] = body, function, module, seen),
    do: Enum.flat_map(body, fn {_kind, part} -> branch(part, function, module, seen) end)

  defp branch(expression, function, module, seen), do: results(expression, function, module, seen)

  # All a body binds `name` to: the right side of a match, a case's subject where
  # a clause names it whole, `:unread` for a part of a pattern.
  defp bound(name, body, function) do
    {_body, found} =
      Macro.prewalk(body, [], fn
        {:=, _, [left, right]} = node, found ->
          {node, whole(left, name, right) ++ found}

        {:case, meta, [subject, [do: clauses]]}, found ->
          bound =
            Enum.flat_map(clauses, fn {:->, _, [[left], _]} -> whole(left, name, subject) end)

          bodies = Enum.map(clauses, fn {:->, _, [_, body]} -> body end)
          {{:__block__, meta, [subject | bodies]}, bound ++ found}

        {:<-, _, [left, _right]} = node, found ->
          {node, part(left, name) ++ found}

        {:->, _, [patterns, _body]} = node, found ->
          {node, part(patterns, name) ++ found}

        node, found ->
          {node, found}
      end)

    for value <- found, do: {value, function}
  end

  defp whole({:when, _, [left, _guard]}, name, value), do: whole(left, name, value)
  defp whole({name, _, context}, name, value) when is_atom(context), do: [value]
  defp whole(left, name, _value), do: part(left, name)

  defp part(left, name), do: if(names?(left, name), do: [:unread], else: [])

  # What the calls of a function hand in for its parameter `name`: the module's
  # own for a private one, `:unread` beside them for one anybody can call.
  defp handed(name, head, function, module) do
    {function_name, parameters} = signature(head)

    case Enum.find_index(parameters, &names?(&1, name)) do
      nil ->
        []

      position ->
        others = if head in module.public, do: [{:unread, function}], else: []
        called = calls(function_name, length(parameters), position, module)

        declared =
          for declared <- declared(function_name, length(parameters), module),
              {:\\, _, [_parameter, default]} <- [Enum.at(declared, position)],
              do: {default, function}

        case Enum.at(parameters, position) do
          {^name, _, _} -> declared ++ others ++ called
          {:\\, _, [{^name, _, _}, default]} -> [{default, function} | others ++ called]
          _pattern -> [{:unread, function}]
        end
    end
  end

  defp calls(name, arity, position, module) do
    for {_, _, body} = caller <- module.functions,
        arguments <- arguments(body, name),
        do:
          {if(length(arguments) == arity, do: Enum.at(arguments, position), else: :unread),
           caller}
  end

  # The arguments of each local call of `name`; a capture of it hands in what
  # its caller chooses, so it counts as a call with none.
  defp arguments(body, name) do
    {_body, found} =
      Macro.prewalk(body, [], fn
        {:/, _, [{^name, _, context}, _arity]} = node, found when is_atom(context) ->
          {node, [[] | found]}

        {^name, _, arguments} = node, found when is_list(arguments) ->
          {node, [arguments | found]}

        node, found ->
          {node, found}
      end)

    found
  end

  defp own_clauses(module, name, arity) do
    Enum.filter(module.functions, fn {_, head, _} ->
      {own, parameters} = signature(head)

      optional =
        for parameters <- [parameters | declared(own, length(parameters), module)],
            {:\\, _, _} = default <- parameters,
            do: default

      own == name and arity in (length(parameters) - length(optional))..length(parameters)
    end)
  end

  defp declared(name, arity, module),
    do: for({^name, parameters} <- module.declared, length(parameters) == arity, do: parameters)

  defp signature({:when, _, [head | _guards]}), do: signature(head)
  defp signature({name, _, parameters}) when is_list(parameters), do: {name, parameters}
  defp signature({name, _, _none}), do: {name, []}

  defp names?(tree, name),
    do: LibSource.found?(tree, &match?({^name, _, context} when is_atom(context), &1))
end
