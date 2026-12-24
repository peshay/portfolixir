defmodule Portfolixir.Invariants.JournalKindsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias PortfolixirWeb.Journal.Row

  # User story (Sprint 23 V3):
  # As the operator reading the audit journal,
  # I want every kind a writer files its entries under among the kinds the
  # page offers,
  # so that no entry is one I cannot filter for and read as a raw code.
  #
  # Acceptance criteria:
  # - The kinds given to `Journal.record/3` anywhere in `lib/portfolixir` and
  #   the kinds of the page's select are the same. Each one's word and link
  #   are in journal/row_test.exs.
  # - A kind that cannot be read from the source fails, naming its file; so
  #   does an entry whose options do not stand in the call.

  # Filed, and not offered by the page: found when this check was written.
  # The page's list takes them, with a word and a decided link, and they go
  # from here.
  @not_offered ~w(dashboard_seed news_feed news_item news_label news_source)

  # The backfills of immutable migrations. Each corrects rows of kinds that
  # have a writer of their own, and takes the kind beside its table.
  @backfills ~w(
    lib/portfolixir/lifecycle/former_names_backfill.ex
    lib/portfolixir/tax/author_backfill.ex
    lib/portfolixir/tax/identity_backfill.ex
  )

  test "the page offers the kinds the writers file under" do
    filed =
      for path <- Path.wildcard("lib/portfolixir/**/*.ex"),
          path not in @backfills,
          kind <- path |> LibSource.read!() |> filed(),
          uniq: true,
          do: if(kind == :unread, do: {:unread, path}, else: kind)

    offered = Row.kinds() ++ @not_offered

    new = filed -- offered
    gone = offered -- filed

    assert new == [],
           "kinds the page does not offer; add them to Row.kinds/0, and state an unread one in " <>
             "its call: #{inspect(new)}"

    assert gone == [], "kinds listed twice, or that no writer files under: #{inspect(gone)}"
  end

  test "a kind is read however the writer states it" do
    source = """
    defmodule Synthetic do
      @kind "from_an_attribute"
      @kinds %{Depot => "from_a_map", Account => "from_the_same_map"}

      def plain(multi, actor) do
        multi |> Journal.record(actor, resource_type: "plain", operation: :create)
      end

      def attribute(multi, actor), do: Journal.record(multi, actor, resource_type: @kind)

      def map(multi, actor, schema),
        do: Journal.record(multi, actor, resource_type: Map.fetch!(@kinds, schema))

      def bound(multi, actor, depot?) do
        kind = if depot?, do: "bound", else: "bound_too"
        Journal.record(multi, actor, resource_type: kind)
      end

      def handed(actor, row), do: actor |> write(row, "handed_on")
      defp write(actor, row, kind), do: Journal.record(row, actor, resource_type: kind)
    end
    """

    assert source |> filed() |> Enum.sort() == [
             "bound",
             "bound_too",
             "from_a_map",
             "from_an_attribute",
             "from_the_same_map",
             "handed_on",
             "plain"
           ]
  end

  test "an entry whose kind the source does not say is unread" do
    for {name, body} <- [
          {"a kind no caller names", "Journal.record(multi, actor, resource_type: given)"},
          {"options without a kind", "Journal.record(multi, actor, operation: :create)"},
          {"options in a variable",
           """
           options = [resource_type: "hidden", operation: :create]
           multi |> Journal.record(actor, options)
           """},
          {"options joined to others",
           ~s|Journal.record(multi, actor, [resource_type: "hidden"] ++ given)|},
          {"options ahead of others",
           ~s'Journal.record(multi, actor, [{:resource_type, "hidden"} | given])'},
          {"the function handed on", "Enum.reduce(given, multi, &Journal.record/3)"}
        ] do
      source = """
      defmodule Synthetic do
        def write(multi, actor, given) do
          #{body}
        end
      end
      """

      assert filed(source) == [:unread], name
    end
  end

  # The kinds the functions of `source` file entries under.
  defp filed(source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)
    attributes = LibSource.attributes(tree)
    defs = LibSource.defs(tree)

    for {name, head, body} <- defs,
        given <- given(body),
        kind <- kinds(given, {name, head, body}, defs, attributes),
        uniq: true,
        do: kind
  end

  # What each `record/3` in `body` is given as its `resource_type:`, `nil`
  # where the call does not say. The function named without its arguments
  # (`&Journal.record/3`) reads as a call without any.
  defp given(body) do
    for {_name, args} <- calls(body, :record), length(args) in [0, 3] do
      options = List.last(args)
      if Keyword.keyword?(options), do: options[:resource_type]
    end
  end

  # The strings it stands for: its own or its attribute's; those of the
  # variable it is bound to; or those the callers hand on.
  defp kinds(given, {name, head, body}, defs, attributes) do
    bound = for {:=, _, [variable, value]} <- nodes(body), same?(variable, given), do: value

    handed_on =
      for index <- head |> parameters() |> Enum.with_index() |> positions(given),
          {_caller, _head, caller} <- defs,
          {_name, args} <- calls(caller, name),
          do: Enum.at(args, index)

    [[given], bound, handed_on]
    |> Enum.map(&strings(&1, attributes))
    |> Enum.find([:unread], &(&1 != []))
  end

  defp positions(parameters, given),
    do: for({parameter, index} <- parameters, same?(parameter, given), do: index)

  defp parameters({:when, _, [head | _guards]}), do: parameters(head)
  defp parameters({_name, _, args}), do: args || []

  defp same?({name, _, context}, {name, _, context}) when is_atom(context), do: true
  defp same?(_other, _given), do: false

  defp strings(values, attributes) do
    values
    |> Macro.prewalk(fn
      {:@, _, [{name, _, context}]} when is_atom(context) -> attributes[name]
      node -> node
    end)
    |> nodes()
    |> Enum.filter(&is_binary/1)
  end

  # Every call of `name` in `tree`, of whatever module or of this one.
  defp calls(tree, name) do
    Enum.flat_map(nodes(tree), fn
      {{:., _, [_module, ^name]}, _, args} -> [{name, args}]
      {^name, _, args} when is_list(args) -> [{name, args}]
      _node -> []
    end)
  end

  defp nodes(tree) do
    {_tree, nodes} = Macro.prewalk(tree, [], &{&1, [&1 | &2]})
    nodes
  end
end
