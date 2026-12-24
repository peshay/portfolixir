defmodule Portfolixir.Invariants.HasTargetDecidedOnceTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # User story (Sprint 37 A3, plan D-1 criterion 4; #1518 and #1519,
  # findings R-012 and R-013; ADR-0023, amendment of 2026-12-05, point 4):
  # As the owner who reads decisions and not diffs,
  # I want a meta-test that fails when a module under lib/portfolixir_web
  # reads from a target weight whether there is a target,
  # so that "has this row a target" stays the allocation read's one answer
  # (`has_target`, a nil drift) and no screen decides it again, hiding a
  # category whose target the operator typed as 0 %.
  #
  # Acceptance criteria:
  # - No code and no template under lib/portfolixir_web compares a
  #   `target_weight` or a `drift_target_weight` with zero, on either side,
  #   piped, captured, by a pattern or under another name it was given in the
  #   same function: a target typed as 0 % is a target, a row's as a position
  #   entry's (ADR-0023, amendment of 2026-12-05, point 2).
  # - Nor does one compare a row's `target_weight` with nil or decide by its
  #   truthiness (`row.target_weight && …`,
  #   `Enum.filter(rows, & &1.target_weight)`): the weight is 0 and never nil on
  #   a row without a target, so the sunburst printed "target 0.0 %" for a
  #   category the plan does not name (Sprint 37 closing act, A).
  # - Two weights are nil without a target, so nil and their truthiness are the
  #   read's own answer: a position entry's `target_weight` (ADR-0030; an entry
  #   is told from a row by its name, `position`), and `drift_target_weight`.
  # - A comparison with zero that decides something else is registered with its
  #   reason.

  # {file, function} => what its comparison with zero decides.
  @registered %{
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex", :scaled_beside_cash} =>
      "whether the sentence about a short plan names a cash target the categories are " <>
        "scaled beside, which a stored 0 is not (ADR-0040, amendment of 2026-12-05, point 5)",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", :cash_beside?} =>
      "the same sentence in the drift widget (ADR-0040, amendment of 2026-12-05, point 5)"
  }

  @web_sources Path.wildcard("lib/portfolixir_web/**/*.ex")

  # Screens and a payload that print a target weight: the scan reads them.
  @screens ~w(
    lib/portfolixir_web/live/dashboard/widgets/allocation.ex
    lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex
    lib/portfolixir_web/live/classifications_live.ex
    lib/portfolixir_web/controllers/api/v1/json.ex
  )

  test "no module under lib/portfolixir_web decides from a target weight whether there is a target" do
    read =
      for path <- @web_sources,
          source = LibSource.read!(path),
          source =~ "target_weight",
          do: path

    found =
      for path <- read,
          {line, function, code} <- decisions(LibSource.read!(path)),
          do: {{path, function}, "#{path}:#{line}: #{code}"}

    offenders = for {site, told} <- found, not is_map_key(@registered, site), do: told

    assert offenders == [],
           "A web module decides \"has a target\" from the weight. Ask the row instead: " <>
             "`has_target`, a nil `drift_weight`, `Allocation.off_target?/1` " <>
             "(ADR-0023, amendment of 2026-12-05, point 4):\n" <> Enum.join(offenders, "\n")

    assert Map.keys(@registered) -- Enum.map(found, &elem(&1, 0)) == [],
           "a registered comparison is gone; take it off the register"

    assert @screens -- read == [], "screens the scan does not read"
  end

  # A line of a function or, where it starts with a tag, of its template: first
  # the rules the screens kept before this story (R-013's nine sites and the
  # Overview's predicate), then the same decision written another way.
  @refused [
    ~S|<%= if Decimal.equal?(row.target_weight, 0) do %>—<% end %>|,
    ~S|<%= if Decimal.equal?(@allocation.cash.target_weight, 0) do %>—<% end %>|,
    ~S|untargeted? = Decimal.equal?(row.target_weight, 0)|,
    ~S|steered? = allocation.has_plan and not Decimal.equal?(cash.target_weight, 0)|,
    ~S|Decimal.gt?(row.target_weight, 0) and row.ready|,
    ~S|not Decimal.equal?(row.target_weight, 0) and not is_nil(position.drift_value)|,
    ~S|%{target: row.target_weight && Format.percent(row.target_weight)}|,
    # Zero in each spelling, on either side, by a function or an operator.
    ~S|Decimal.eq?(row.target_weight, @zero)|,
    ~S|Decimal.compare(Map.get(row, :target_weight), Decimal.new("0")) == :gt|,
    ~S|Decimal.equal?(row[:target_weight], Decimal.new(0))|,
    ~S|Decimal.equal?(row.target_weight, "0.0")|,
    ~S|Decimal.lt?(0, row.target_weight)|,
    ~S|Decimal.positive?(row.target_weight)|,
    ~S|if row.target_weight == 0, do: "—"|,
    ~S|Decimal.to_float(row.target_weight) > 0|,
    ~S|<td :if={Decimal.equal?(row.target_weight, 0)}># not a comment</td>|,
    # The same in a pipe.
    ~S/@allocation.cash.target_weight |> Decimal.gt?(0)/,
    ~S/row |> Map.get(:target_weight) |> Decimal.compare("0")/,
    ~S'<td class={if row.target_weight |> Decimal.positive?(), do: "num"}>x</td>',
    # Nil, which the weight never is.
    ~S|not is_nil(row.target_weight) and row.ready|,
    ~S|row.target_weight != nil|,
    ~S|nil == row.target_weight|,
    ~S'<td data-none={row.target_weight |> is_nil()}>x</td>',
    ~S/Enum.reject(rows, &is_nil(&1.target_weight))/,
    ~S/case row.target_weight do nil -> "—"; weight -> Format.percent(weight) end/,
    # Its truthiness.
    ~S/label = row.target_weight || :none/,
    ~S|<%= if row.target_weight do %>x<% end %>|,
    ~S|<td :if={@allocation.cash.target_weight}>x</td>|,
    ~S|<td :if={row.ready && row.target_weight}>x</td>|,
    ~S|unless category.target_weight do :none end|,
    ~S/cond do row.target_weight -> :steered; true -> :free end/,
    ~S/Enum.filter(rows, & &1.target_weight)/,
    ~S/rows |> Enum.any?(fn row -> row.target_weight end)/,
    # Under another name.
    "weight = row.target_weight\nif Decimal.equal?(weight, 0), do: nil",
    ~S/for %{target_weight: weight} <- rows, not is_nil(weight), do: weight/,
    ~S/Enum.count(rows, fn %{target_weight: nil} -> false; _row -> true end)/,
    # By its name in a payload.
    ~S|row["target_weight"] && row["name"]|,
    ~S|Decimal.gt?(Map.get(row, "target_weight"), 0)|,
    ~S/for %{"target_weight" => weight} <- rows, not is_nil(weight), do: weight/,
    # A weight that is nil without a target, and 0 where the operator typed 0 %.
    ~S|<%= if position.target_weight && Decimal.gt?(position.target_weight, 0) do %>x<% end %>|,
    ~S|<td data-none={is_nil(position.target_weight) or Decimal.equal?(position.target_weight, 0)}>x</td>|,
    ~S|position.target_weight == 0|,
    ~S|Decimal.positive?(position.target_weight)|,
    ~S|Decimal.gt?(row.drift_target_weight, 0)|,
    ~S/row.drift_target_weight |> Decimal.compare(@zero)/,
    "scaled = row.drift_target_weight\nif Decimal.gt?(scaled, 0), do: scaled",
    ~S/for %{drift_target_weight: %Decimal{} = scaled} <- rows, Decimal.gt?(scaled, 0), do: scaled/
  ]

  # Other comparisons, the row's own answer, and the two other weights.
  @passed [
    "# untargeted? = Decimal.equal?(row.target_weight, 0)\n:none",
    ~S|<%!-- Decimal.equal?(row.target_weight, 0) was the rule here --%>|,
    ~S|<%= if row.has_target do %><%= Format.percent(row.target_weight) %><% end %>|,
    ~S|<td :if={row.drift_value}><%= row.target_weight %></td>|,
    ~S|%{target: if(row.has_target, do: Format.percent(row.target_weight))}|,
    ~S|Decimal.equal?(stored, entry.target_weight)|,
    ~S|not Decimal.equal?(row.child_target_sum, row.target_weight)|,
    ~S|Decimal.compare(row.target_weight, Decimal.new("0.05")) == :gt|,
    ~S|if Decimal.compare(worst, 0) == :gt, do: row.target_weight|,
    ~S|if row.depth == 0 and scaled?(row), do: row.target_weight|,
    ~S/Enum.map(rows, & &1.target_weight)/,
    ~S|%{target_weight: weight, stale: weight == 0}|,
    ~S|<%= if position.target_weight do %>x<% end %>|,
    ~S|%{target: position.target_weight && Format.percent(position.target_weight)}|,
    ~S|not is_nil(position.target_weight)|,
    ~S/case position.target_weight do nil -> "—"; weight -> Format.percent(weight) end/,
    ~S|row.drift_target_weight && Format.percent(row.target_weight)|,
    ~S|Enum.reject(rows, &is_nil(&1.drift_target_weight))|,
    ~S|Decimal.gt?(row.drift_target_weight, row.target_weight)|,
    ~S/case row do %{drift_target_weight: nil} -> :free; _row -> :measured end/
  ]

  test "each way to decide from the weight is refused, and the row's own answer is none" do
    missed = for code <- @refused, decisions(source(code)) == [], do: "passes: #{code}"

    wrong =
      for code <- @passed,
          [_ | _] = read <- [decisions(source(code))],
          do: "#{inspect(read)}: #{code}"

    assert missed ++ wrong == [], Enum.join(missed ++ wrong, "\n")
  end

  test "a decision is named by its line, in a function's head, its body and its template" do
    source = """
    defmodule Row do
      defp targeted?(%{target_weight: %Decimal{} = target}),
        do: Decimal.compare(target, 0) == :gt

      defp label(%{target_weight: nil}), do: "—"

      def row(assigns) do
        ~H\"""
        <tr>
          <td :if={@row.target_weight}>x</td>
        </tr>
        \"""
      end
    end
    """

    assert for({line, function, _code} <- decisions(source), do: {line, function}) ==
             [{3, :targeted?}, {5, :label}, {10, :row}]
  end

  # A module that holds `code` in a function, a template where it is one.
  defp source(code) do
    body = if String.starts_with?(code, "<"), do: ~s(~H"""\n#{code}\n"""), else: code

    """
    defmodule Row do
      @zero Decimal.new(0)
      def row(assigns) do
        #{body}
      end
    end
    """
  end

  # -- the reading ------------------------------------------------------------

  # Each place of a source that decides from a target weight, as
  # `{line, function, code}`: function by function, a template as the code it
  # compiles to and a pipe as the call it stands for.
  defp decisions(source) do
    tree =
      source
      |> LibSource.parse!()
      |> Macro.prewalk(&(&1 |> TemplateTree.compiled() |> LibSource.unpipe()))

    attributes = LibSource.attributes(tree)

    for {function, {_, meta, _} = head, body} <- LibSource.defs(tree),
        # A function is read as a clause: its head a pattern, its body behind it.
        nodes = LibSource.nodes({:->, meta, [[head], body]}),
        names = Enum.flat_map(nodes, &weights_named/1),
        node <- nodes,
        decides?(node, &weight(&1, names), &nothing(&1, attributes)),
        uniq: true,
        do: {line(node), function, node |> told() |> Macro.to_string()}
  end

  # The first line the node's code stands on: what a tag's `:if` compiles to
  # has none of its own.
  defp line(node) do
    lines = for {_, meta, _} <- LibSource.nodes(node), meta[:line], do: meta[:line]
    hd(lines)
  end

  # Of a clause, its pattern alone.
  defp told({:->, _, [[pattern], _body]}), do: pattern
  defp told(node), do: node

  @fields [:target_weight, "target_weight"]
  @scaled_fields [:drift_target_weight, "drift_target_weight"]

  # Which weight a node is, read by its field or by a name it was given:
  # `:row`, a row's own, 0 without a target; `:optional`, a position entry's or
  # the scaled one, nil without a target; or nil, none.
  defp weight({{:., _, [row, field]}, _, []}, _names), do: weight_of(row, field)

  defp weight({{:., _, [_map, get]}, _, [row, field | _]}, _names) when get in [:get, :fetch!],
    do: weight_of(row, field)

  defp weight({name, _, context}, names) when is_atom(context), do: names[name]
  defp weight(_node, _names), do: nil

  defp weight_of(row, field) when field in @fields,
    do: if(position?(row), do: :optional, else: :row)

  defp weight_of(_row, field) when field in @scaled_fields, do: :optional
  defp weight_of(_row, _field), do: nil

  defp position?({:position, _, context}) when is_atom(context), do: true
  defp position?({{:., _, [_assigns, :position]}, _, []}), do: true
  defp position?(_row), do: false

  # The names a node gives a weight, each with which it is:
  # `weight = row.target_weight`, or a pattern that takes it out of its row.
  defp weights_named({:=, _, [{name, _, context}, value]}) when is_atom(context),
    do: if(weight = weight(value, []), do: [{name, weight}], else: [])

  defp weights_named({binds, _, [pattern, _]}) when binds in [:=, :<-, :->] do
    for {field, taken} <- LibSource.nodes(pattern),
        weight = weight_of(nil, field),
        {name, _, context} when is_atom(context) <- LibSource.nodes(taken),
        do: {name, weight}
  end

  defp weights_named(_node), do: []

  # What stands for "no target": `:none`, or `:zero` in each spelling.
  defp nothing({{:., _, [{:__aliases__, _, [:Decimal]}, :new]}, _, [value]}, attributes),
    do: nothing(value, attributes)

  defp nothing({:@, _, [{name, _, _context}]}, attributes) when is_map_key(attributes, name),
    do: nothing(attributes[name], %{})

  defp nothing(nil, _attributes), do: :none

  defp nothing(value, _attributes) when is_binary(value),
    do: if(value =~ ~r/\A0+(\.0+)?\z/, do: :zero)

  defp nothing(value, _attributes), do: if(value == 0, do: :zero)

  # Zero says nothing about any weight, nil nothing about a row's.
  defp decided?(:zero, weight), do: weight != nil
  defp decided?(:none, weight), do: weight == :row
  defp decided?(nil, _weight), do: false

  @comparisons ~w(equal? eq? compare cmp gt? gte? lt? lte? == != === !== < > <= >=)a
  @signs ~w(positive? negative? zero?)a
  @conditions ~w(if unless && || ! not)a
  @choices ~w(filter reject any? all? count find find_index find_value split_with take_while
              drop_while)a

  defp decides?({{:., _, [_module, name]}, _, args}, weight, nothing),
    do: decides?({name, [], args}, weight, nothing)

  defp decides?({name, _, [left, right | _]}, weight, nothing) when name in @comparisons,
    do:
      decided?(nothing.(left), made_of(right, weight)) or
        decided?(nothing.(right), made_of(left, weight))

  defp decides?({name, _, [value]}, weight, _nothing) when name in @signs,
    do: decided?(:zero, made_of(value, weight))

  defp decides?({:is_nil, _, [value]}, weight, _nothing),
    do: decided?(:none, made_of(value, weight))

  defp decides?({name, _, [condition | _]}, weight, _nothing) when name in @conditions,
    do: truth?(condition, weight)

  defp decides?({name, _, [_rows, choice]}, weight, _nothing) when name in @choices do
    case choice do
      {:&, _, [body]} -> truth?(body, weight)
      {:fn, _, clauses} -> Enum.any?(clauses, fn {:->, _, [_, body]} -> truth?(body, weight) end)
      _named -> false
    end
  end

  defp decides?({:cond, _, [[do: clauses]]}, weight, _nothing),
    do: Enum.any?(clauses, fn {:->, _, [[condition], _]} -> truth?(condition, weight) end)

  defp decides?({:case, _, [value, [do: clauses]]}, weight, nothing),
    do: Enum.any?(clauses, fn {:->, _, [[of], _]} -> decided?(nothing.(of), weight.(value)) end)

  defp decides?({binds, _, [pattern, _]}, _weight, nothing) when binds in [:=, :<-, :->] do
    LibSource.found?(pattern, fn
      {field, value} -> decided?(nothing.(value), weight_of(nil, field))
      _node -> false
    end)
  end

  defp decides?(_node, _weight, _nothing), do: false

  # Which weight a node is, itself or as what one call makes of it alone
  # (`Decimal.to_float/1`).
  defp made_of(node, weight) do
    weight.(node) ||
      case node do
        {_call, _, [value | rest]} -> if Enum.all?(rest, &is_number/1), do: made_of(value, weight)
        _other -> nil
      end
  end

  defp truth?({joins, _, [left, right]}, weight) when joins in [:&&, :||, :and, :or],
    do: truth?(left, weight) or truth?(right, weight)

  defp truth?(condition, weight), do: decided?(:none, weight.(condition))
end
