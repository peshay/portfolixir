defmodule Portfolixir.LibSource do
  @moduledoc """
  The Elixir files of `lib/`, read and parsed once per test run, for the
  gates in `test/invariants` that scan the source.

    * `read!/1` answers a file's text, and the first call for any file reads
      and parses all of `lib/`;
    * `parse!/1` and `parse/1` answer a text's syntax tree: for the text of a
      `lib/` file the one tree parsed for the run, for any other text (a
      gate's attack source, a migration, a template) a tree parsed there and
      then.

  A tree is looked up by its text and not by its path. A gate's matcher
  therefore takes a source, as it would without this module, and its attack
  source goes the same way as the files it polices; a tree can never belong
  to another text; and a gate that reads its files itself is slower, not
  wrong.

  Texts and trees stand in `:persistent_term`, which hands a term out without
  copying it: forty megabytes that a `setup_all` context or an Agent's state
  would copy into every case that asks. They hold for the run, so a VM that
  runs tests again after an edit of `lib/` would read the old text.

  Beside the trees stand the readings several gates repeat: `defs/1`,
  `scopes/1`, `attributes/1`, `nodes/1`, `found?/2`, `names_field?/3`,
  `unpipe/1`, `reaches/1` and `repo_call?/2`.
  """

  @files "lib/**/*.ex"

  @doc "The text of the file at `path`; a file outside `lib/` is read as it is."
  @spec read!(Path.t()) :: String.t()
  def read!(path) do
    load_once()
    :persistent_term.get({__MODULE__, :text, path}, nil) || File.read!(path)
  end

  @doc "The syntax tree of `source`; raises on a text that is no Elixir."
  @spec parse!(String.t()) :: Macro.t()
  def parse!(source), do: held_tree(source) || Code.string_to_quoted!(source)

  @doc "As `parse!/1`, for a source that may be a template or a fragment."
  @spec parse(String.t()) :: {:ok, Macro.t()} | {:error, term()}
  def parse(source) do
    case held_tree(source) do
      nil -> Code.string_to_quoted(source)
      tree -> {:ok, tree}
    end
  end

  @defs [:def, :defp, :defmacro, :defmacrop]

  @doc """
  Every function and macro with a body, as `{name, head, body}` in source
  order, whatever module of the file it stands in.
  """
  @spec defs(Macro.t()) :: [{atom(), Macro.t(), Macro.t()}]
  def defs(tree) do
    {_tree, defs} =
      Macro.prewalk(tree, [], fn
        {kind, _meta, [head, body]} = node, acc when kind in @defs ->
          {node, [{def_name(head), head, body} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(defs)
  end

  defp def_name({:when, _meta, [head | _guards]}), do: def_name(head)
  defp def_name({name, _meta, _args}) when is_atom(name), do: name

  @doc """
  All of `tree` in the shape of `defs/1`: first, as `:module`, what stands
  outside every entry of it (an attribute, a schema's field, a component's
  `attr`, a head without a body), then `defs/1`. A gate that asks what a
  function does and refuses it wherever it stands reads these.
  """
  @spec scopes(Macro.t()) :: [{atom(), Macro.t(), Macro.t()}]
  def scopes(tree) do
    outside =
      Macro.prewalk(tree, fn
        {kind, _meta, [_head, _body]} when kind in @defs -> :def
        node -> node
      end)

    [{:module, {:module, [], []}, outside} | defs(tree)]
  end

  @doc """
  The module attributes a tree sets, each name with its value's tree, so that
  a field list written as `@fields` is read as the list it names.
  """
  @spec attributes(Macro.t()) :: %{atom() => Macro.t()}
  def attributes(tree) do
    {_tree, attributes} =
      Macro.prewalk(tree, %{}, fn
        {:@, _, [{name, _, [value]}]} = node, acc when is_atom(name) ->
          {node, Map.put(acc, name, value)}

        node, acc ->
          {node, acc}
      end)

    attributes
  end

  @doc "Every node of `tree`, each before what stands in it."
  @spec nodes(Macro.t()) :: [Macro.t()]
  def nodes(tree) do
    {_tree, nodes} = Macro.prewalk(tree, [], fn node, nodes -> {node, [node | nodes]} end)
    Enum.reverse(nodes)
  end

  @doc "Whether `predicate` holds for any node of `tree`."
  @spec found?(Macro.t(), (Macro.t() -> boolean())) :: boolean()
  def found?(tree, predicate) do
    {_tree, found} =
      Macro.prewalk(tree, false, fn
        node, true -> {node, true}
        node, false -> {node, predicate.(node)}
      end)

    found
  end

  @doc """
  Whether `tree` names one of `fields` (texts): as an atom, in a word list, or
  by an attribute that does, looked up in the module's `attributes/1`.
  """
  @spec names_field?(Macro.t(), [String.t()], %{atom() => Macro.t()}) :: boolean()
  def names_field?(tree, fields, attributes) do
    found?(tree, fn
      atom when is_atom(atom) ->
        Atom.to_string(atom) in fields

      {:sigil_w, _, [{:<<>>, _, [words]}, _modifiers]} ->
        Enum.any?(String.split(words), &(&1 in fields))

      {:@, _, [{name, _, context}]} when is_atom(context) and is_map_key(attributes, name) ->
        names_field?(attributes[name], fields, %{})

      _other ->
        false
    end)
  end

  @doc """
  A pipe's node as the call it stands for (`a |> f(b)` as `f(a, b)`), any
  other node as it is; for `Macro.prewalk/2`.
  """
  @spec unpipe(Macro.t()) :: Macro.t()
  def unpipe({:|>, _, [left, right]} = node) do
    Macro.pipe(left, right, 0)
  rescue
    ArgumentError -> node
  end

  def unpipe(node), do: node

  @doc """
  What each function of `tree` runs in its module, by name: itself and every
  function it calls or captures, directly or through another, so that a gate
  finds what a function does in a helper of its. Two functions of one name are
  one.
  """
  @spec reaches(Macro.t()) :: %{atom() => [atom()]}
  def reaches(tree) do
    functions = tree |> defs() |> Enum.group_by(&elem(&1, 0), &Tuple.delete_at(&1, 0))

    calls =
      for {name, clauses} <- functions, into: %{} do
        named = for {head, body} <- clauses, node <- nodes([head, body]), do: called(node)
        {name, for(called <- named, is_map_key(functions, called), uniq: true, do: called)}
      end

    Map.new(calls, fn {name, _called} -> {name, follow([name], calls, [])} end)
  end

  defp called({:/, _, [{name, _, context}, arity]}) when is_atom(context) and is_integer(arity),
    do: name

  defp called({name, _, args}) when is_list(args), do: name
  defp called(_node), do: nil

  defp follow([], _calls, reached), do: Enum.reverse(reached)

  defp follow([name | rest], calls, reached) do
    if name in reached,
      do: follow(rest, calls, reached),
      else: follow(calls[name] ++ rest, calls, [name | reached])
  end

  @doc """
  Whether `node` calls one of `names` on `Repo`, on `Multi` or on a variable,
  which is how the repo a transaction hands on is called.
  """
  @spec repo_call?(Macro.t(), [atom()]) :: boolean()
  def repo_call?({{:., _, [{:__aliases__, _, path}, name]}, _, _args}, names),
    do: name in names and List.last(path) in [:Repo, :Multi]

  def repo_call?({{:., _, [{variable, _, context}, name]}, _, _args}, names)
      when is_atom(variable) and is_atom(context),
      do: name in names

  def repo_call?(_node, _names), do: false

  # Never loads: an attack source parses alone, so one attack case run by its
  # line does not wait for the whole tree. `nil` is no held tree: that of a
  # file with a module in it is a tuple.
  defp held_tree(source), do: :persistent_term.get({__MODULE__, :tree, source}, nil)

  # The gates run async, so several ask at once. The first starts an Agent
  # that loads in its `init`; the others find the name taken and wait for its
  # first answer, instead of parsing the same files beside it.
  defp load_once do
    unless :persistent_term.get({__MODULE__, :loaded}, false) do
      case Agent.start(&load/0, name: __MODULE__, timeout: :infinity) do
        {:ok, _pid} -> :ok
        {:error, {:already_started, pid}} -> Agent.get(pid, & &1, :infinity)
      end
    end

    :ok
  end

  # Each task stores what it parsed, a term per file: answering the trees to
  # the Agent would copy them all once more.
  defp load do
    @files
    |> Path.wildcard()
    |> Task.async_stream(&hold/1, timeout: :infinity)
    |> Stream.run()

    :persistent_term.put({__MODULE__, :loaded}, true)
  end

  defp hold(path) do
    text = File.read!(path)
    tree = Code.string_to_quoted!(text, file: path)
    :persistent_term.put({__MODULE__, :text, path}, text)
    :persistent_term.put({__MODULE__, :tree, text}, tree)
  end
end
