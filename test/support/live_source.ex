defmodule PortfolixirWeb.LiveSource do
  @moduledoc """
  Reads a LiveView's (or LiveComponent's) own source, so a boundary test can
  enumerate what the page accepts instead of a list somebody has to keep in
  step with it (E25 S4, F16, F17, #868).

    * `events/1` — every event the module's `handle_event/3` clauses name,
      with every string key a clause reads from its payload;
    * `param_keys/1` — every string key read on the way from `mount/3` and
      `handle_params/3`, through the private functions they reach, which is
      where a page reads its URL;
    * `event_names/1` — the names of the events a source text answers, however
      its clauses spell them, for a gate that judges names.

  The first two over-approximate on purpose: a key that is not a URL or
  payload key is just one more value a test sends and the page ignores.
  """

  alias Portfolixir.LibSource

  @doc "The module's `{event, keys}` pairs, sorted by event."
  @spec events(module()) :: [{String.t(), [String.t()]}]
  def events(module) do
    module
    |> clauses()
    |> Enum.flat_map(fn
      {{:handle_event, 3}, [event, pattern, _socket], body} when is_binary(event) ->
        [{event, keys_in({pattern, body})}]

      _clause ->
        []
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {event, key_lists} -> {event, key_lists |> List.flatten() |> Enum.uniq()} end)
    |> Enum.sort()
  end

  @doc """
  The events `source` answers, and the lines of the clauses whose event's name
  the source does not spell out.

  It reads each `handle_event/3` clause and each function attached as a hook on
  `:handle_event`: the name a clause matches, or the names its guard compares the
  event with (`==` and `in`, module attributes resolved). A clause that takes any
  event and never looks at it names none. One that hands the event on, or builds
  the name from parts, is `unread`: what it answers stands elsewhere, so a gate
  refuses it.
  """
  @spec event_names(String.t()) :: %{names: [String.t()], unread: [pos_integer()]}
  def event_names(source) do
    tree = LibSource.parse!(source)
    attributes = LibSource.attributes(tree)
    read = tree |> event_clauses() |> Enum.map(&clause_names(&1, attributes))

    %{
      names: Enum.uniq(for {:names, names} <- read, name <- names, do: name),
      unread: for({:unread, line} <- read, do: line)
    }
  end

  # `{line, arguments, guards, body}` of every clause that answers an event.
  defp event_clauses(tree) do
    hooks = hooked_functions(tree)

    {_tree, found} =
      Macro.prewalk(tree, [], fn
        {kind, meta, [head | body]} = node, found when kind in [:def, :defp, :defdelegate] ->
          {node, function_clause(kind, meta, head, body, hooks) ++ found}

        {:attach_hook, meta, arguments} = node, found when is_list(arguments) ->
          {node, hook_clauses(meta, arguments) ++ found}

        {{:., _, [_module, :attach_hook]}, meta, arguments} = node, found ->
          {node, hook_clauses(meta, arguments) ++ found}

        node, found ->
          {node, found}
      end)

    Enum.reverse(found)
  end

  defp function_clause(kind, meta, head, body, hooks) do
    {{name, _, arguments}, guards} = unguard(head)

    cond do
      not is_list(arguments) or length(arguments) != 3 -> []
      name != :handle_event and name not in hooks -> []
      kind == :defdelegate -> [{meta[:line], arguments, [], arguments}]
      true -> [{meta[:line], arguments, guards, body}]
    end
  end

  defp unguard({:when, _, [head | guards]}), do: {head, guards}
  defp unguard(head), do: {head, []}

  # A hook's clauses where it is written in place; a function of the module is
  # read where it stands, and any other says nothing here.
  defp hook_clauses(meta, arguments) do
    if :handle_event in arguments do
      case List.last(arguments) do
        {:fn, _, clauses} -> Enum.map(clauses, &hook_clause/1)
        {:&, _, [{:/, _, [{name, _, _}, 3]}]} when is_atom(name) -> []
        elsewhere -> [{meta[:line], [{:elsewhere, [], [elsewhere]}], [], []}]
      end
    else
      []
    end
  end

  # `when` stands around all the arguments of an anonymous function's clause.
  defp hook_clause({:->, meta, [[{:when, _, guarded}], body]}) do
    {patterns, [guard]} = Enum.split(guarded, -1)
    {meta[:line], patterns, [guard], body}
  end

  defp hook_clause({:->, meta, [patterns, body]}), do: {meta[:line], patterns, [], body}

  # The functions captured as a hook on `:handle_event` (`&guard/3`).
  defp hooked_functions(tree) do
    {_tree, names} =
      Macro.prewalk(tree, [], fn
        {:attach_hook, _, arguments} = node, names when is_list(arguments) ->
          {node, captured(arguments) ++ names}

        {{:., _, [_module, :attach_hook]}, _, arguments} = node, names ->
          {node, captured(arguments) ++ names}

        node, names ->
          {node, names}
      end)

    names
  end

  defp captured(arguments) do
    with true <- :handle_event in arguments,
         {:&, _, [{:/, _, [{name, _, _}, 3]}]} when is_atom(name) <- List.last(arguments) do
      [name]
    else
      _other -> []
    end
  end

  defp clause_names({line, [event | _], guards, body}, attributes) do
    case pattern(event) do
      {:name, name} ->
        {:names, [name]}

      {:variable, variable} ->
        case guards |> Enum.map(&compared(&1, variable, attributes)) |> either() do
          {:ok, names} -> {:names, names}
          :any -> if uses?(body, variable), do: {:unread, line}, else: {:names, []}
        end

      :built ->
        {:unread, line}
    end
  end

  defp pattern(name) when is_binary(name), do: {:name, name}
  defp pattern({name, _, context}) when is_atom(name) and is_atom(context), do: {:variable, name}

  defp pattern({:=, _, [left, right]}) do
    Enum.find([pattern(left), pattern(right)], :built, &match?({:name, _}, &1))
  end

  defp pattern(_other), do: :built

  # What a guard lets the event be: `{:ok, names}`, or `:any` where it does not
  # say. Several `when`s are alternatives, as `or` is.
  defp compared({:when, _, guards}, event, attributes),
    do: guards |> Enum.map(&compared(&1, event, attributes)) |> either()

  defp compared({joined, _, [left, right]}, event, attributes) when joined in [:or, :and] do
    sides = [compared(left, event, attributes), compared(right, event, attributes)]
    if joined == :or, do: either(sides), else: Enum.find(sides, :any, &match?({:ok, _}, &1))
  end

  defp compared({equal, _, sides}, event, attributes) when equal in [:==, :===, :in] do
    case Enum.split_with(sides, &match?({^event, _, context} when is_atom(context), &1)) do
      {[_event], [value]} -> literals(value, attributes)
      _other -> :any
    end
  end

  defp compared(_guard, _event, _attributes), do: :any

  defp either([]), do: :any

  defp either(sides) do
    if :any in sides, do: :any, else: {:ok, Enum.flat_map(sides, &elem(&1, 1))}
  end

  defp literals(name, _attributes) when is_binary(name), do: {:ok, [name]}

  defp literals({:sigil_w, _, [{:<<>>, _, [words]}, _modifiers]}, _attributes)
       when is_binary(words),
       do: {:ok, String.split(words)}

  defp literals({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: attributes |> Map.get(name) |> literals(%{})

  defp literals([_ | _] = list, _attributes),
    do: if(Enum.all?(list, &is_binary/1), do: {:ok, list}, else: :any)

  defp literals(_value, _attributes), do: :any

  defp uses?(tree, variable),
    do: LibSource.found?(tree, &match?({^variable, _, context} when is_atom(context), &1))

  @doc """
  Whether the module's last `handle_event/3` clause takes any event, any
  payload and any socket: three plain variables and no guard.
  """
  @spec catch_all_event?(module()) :: boolean()
  def catch_all_event?(module) do
    module
    |> clauses()
    |> Enum.filter(&match?({{:handle_event, 3}, _args, _body}, &1))
    |> List.last()
    |> case do
      {_fun, args, _body} -> Enum.all?(args, &variable?/1) and not guarded_last?(module)
      nil -> false
    end
  end

  defp variable?({name, _meta, context}) when is_atom(name) and is_atom(context), do: true
  defp variable?(_pattern), do: false

  defp guarded_last?(module) do
    module
    |> source_ast()
    |> heads()
    |> Enum.filter(fn {name, arity, _guarded?} -> name == :handle_event and arity == 3 end)
    |> List.last()
    |> elem(2)
  end

  @doc "The string keys read from `mount/3` and `handle_params/3` onwards."
  @spec param_keys(module()) :: [String.t()]
  def param_keys(module) do
    clauses = clauses(module)
    by_name = Enum.group_by(clauses, &elem(&1, 0))

    [{:mount, 3}, {:handle_params, 3}]
    |> reachable(by_name, MapSet.new())
    |> Enum.flat_map(fn fun -> Map.get(by_name, fun, []) end)
    |> Enum.flat_map(fn {_fun, args, body} -> keys_in({args, body}) end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp reachable([], _by_name, seen), do: MapSet.to_list(seen)

  defp reachable([fun | rest], by_name, seen) do
    if MapSet.member?(seen, fun) or not Map.has_key?(by_name, fun) do
      reachable(rest, by_name, seen)
    else
      calls =
        by_name
        |> Map.fetch!(fun)
        |> Enum.flat_map(fn {_fun, args, body} -> local_calls({args, body}) end)

      reachable(calls ++ rest, by_name, MapSet.put(seen, fun))
    end
  end

  # A local call counts at its own arity and, as the right side of a pipe,
  # one more — over-approximating is harmless here.
  defp local_calls(ast) do
    {_ast, calls} =
      Macro.prewalk(ast, [], fn
        {:&, _, [{:/, _, [{name, _, _}, arity]}]} = node, acc
        when is_atom(name) and is_integer(arity) ->
          {node, [{name, arity} | acc]}

        {name, _meta, args} = node, acc when is_atom(name) and is_list(args) ->
          arity = length(args)
          {node, [{name, arity}, {name, arity + 1} | acc]}

        node, acc ->
          {node, acc}
      end)

    calls
  end

  defp keys_in(ast) do
    {_ast, keys} =
      Macro.prewalk(ast, [], fn
        {:%{}, _meta, pairs} = node, acc when is_list(pairs) ->
          {node, for({key, _value} when is_binary(key) <- pairs, do: key) ++ acc}

        {{:., _, [Access, :get]}, _, [_map, key]} = node, acc when is_binary(key) ->
          {node, [key | acc]}

        {{:., _, [{:__aliases__, _, [:Map]}, fun]}, _, [_map, key | _]} = node, acc
        when fun in [:get, :fetch, :fetch!, :has_key?] and is_binary(key) ->
          {node, [key | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(keys)
  end

  defp source_ast(module) do
    source = module.module_info(:compile)[:source] |> to_string()
    {:ok, ast} = source |> File.read!() |> Code.string_to_quoted()
    ast
  end

  # `{name, arity, guarded?}` for every `def` head, in source order.
  defp heads(ast) do
    {_ast, heads} =
      Macro.prewalk(ast, [], fn
        {:def, _meta, [{:when, _, [{name, _, args} | _guards]} | _body]} = node, acc
        when is_atom(name) and is_list(args) ->
          {node, [{name, length(args), true} | acc]}

        {:def, _meta, [{name, _, args} | _body]} = node, acc
        when is_atom(name) and is_list(args) ->
          {node, [{name, length(args), false} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(heads)
  end

  # `{{name, arity}, args, body}` for every `def`/`defp` clause in the source.
  defp clauses(module) do
    ast = source_ast(module)

    {_ast, clauses} =
      Macro.prewalk(ast, [], fn
        {kind, _meta, [head, body]} = node, acc when kind in [:def, :defp] ->
          case head(head) do
            {:ok, name, args} -> {node, [{{name, length(args)}, args, body} | acc]}
            :error -> {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(clauses)
  end

  defp head({:when, _meta, [head | _guards]}), do: head(head)
  defp head({name, _meta, args}) when is_atom(name) and is_list(args), do: {:ok, name, args}
  defp head({name, _meta, nil}) when is_atom(name), do: {:ok, name, []}
  defp head(_head), do: :error
end
