defmodule Portfolixir.Invariants.HasTargetDecidedOnceTest do
  use ExUnit.Case, async: true

  alias Phoenix.LiveView.HTMLEngine
  alias Phoenix.LiveView.TagEngine
  alias Portfolixir.LibSource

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
  # - No code and no template under lib/portfolixir_web compares a row's
  #   `target_weight` with zero or nil, on either side, piped, captured, by a
  #   pattern or under another name it was given in the same function.
  # - Nor does one decide by its truthiness (`row.target_weight && …`,
  #   `Enum.filter(rows, & &1.target_weight)`): the weight is 0 and never nil on
  #   a row without a target, so the sunburst printed "target 0.0 %" for a
  #   category the plan does not name (Sprint 37 closing act, A).
  # - A position entry's `target_weight` is nil without a position target
  #   (ADR-0030), so its truthiness is the entry's own answer. An entry is
  #   told from a row by its name, `position`.
  #
  # `drift_target_weight` is another field, nil on a row without a target. Two
  # sites compare the cash row's with zero (`scaled_beside_cash/1` in the
  # allocation widget, `cash_beside?/1` in the drift widget): they decide
  # whether the sentence about a short plan names a cash target the categories
  # are scaled beside, which a stored 0 is not (ADR-0040, amendment of
  # 2026-12-05, point 5).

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

    offenders =
      for path <- read,
          {line, code} <- decisions(LibSource.read!(path)),
          do: "#{path}:#{line}: #{code}"

    assert offenders == [],
           "A web module decides \"has a target\" from the weight. Ask the row instead: " <>
             "`has_target`, a nil `drift_weight`, `Allocation.off_target?/1` " <>
             "(ADR-0023, amendment of 2026-12-05, point 4):\n" <> Enum.join(offenders, "\n")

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
    ~S/Enum.count(rows, fn %{target_weight: nil} -> false; _row -> true end)/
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
    ~S|row.drift_target_weight && Format.percent(row.target_weight)|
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

    assert for({line, _code} <- decisions(source), do: line) == [3, 5, 10]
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
  # `{line, code}`: function by function, a template as the code it compiles to
  # and a pipe as the call it stands for.
  defp decisions(source) do
    tree =
      source |> LibSource.parse!() |> Macro.prewalk(&(&1 |> template() |> LibSource.unpipe()))

    attributes = LibSource.attributes(tree)

    for {_name, {_, meta, _} = head, body} <- LibSource.defs(tree),
        # A function is read as a clause: its head a pattern, its body behind it.
        nodes = LibSource.nodes({:->, meta, [[head], body]}),
        names = Enum.flat_map(nodes, &weights_named/1),
        node <- nodes,
        decides?(node, &weight?(&1, names), &nothing?(&1, attributes)),
        uniq: true,
        do: {line(node), node |> told() |> Macro.to_string()}
  end

  # The first line the node's code stands on: what a tag's `:if` compiles to
  # has none of its own.
  defp line(node) do
    lines = for {_, meta, _} <- LibSource.nodes(node), meta[:line], do: meta[:line]
    hd(lines)
  end

  defp template({:sigil_H, meta, [{:<<>>, _, [text]}, _modifiers]}) do
    heredoc? = meta[:delimiter] == ~s(""")

    TagEngine.compile(text,
      line: if(heredoc?, do: meta[:line] + 1, else: meta[:line]),
      caller: Code.env_for_eval([]),
      tag_handler: HTMLEngine
    )
  end

  defp template(node), do: node

  # Of a clause, its pattern alone.
  defp told({:->, _, [[pattern], _body]}), do: pattern
  defp told(node), do: node

  # A row's weight, read by its field or by a name it was given.
  defp weight?({{:., _, [row, :target_weight]}, _, []}, _names), do: not position?(row)

  defp weight?({{:., _, [_map, get]}, _, [row, :target_weight | _]}, _names)
       when get in [:get, :fetch!],
       do: not position?(row)

  defp weight?({name, _, context}, names) when is_atom(context), do: name in names
  defp weight?(_node, _names), do: false

  defp position?({:position, _, context}) when is_atom(context), do: true
  defp position?({{:., _, [_assigns, :position]}, _, []}), do: true
  defp position?(_row), do: false

  # The names a node gives a weight: `weight = row.target_weight`, or a pattern
  # that takes it out of its row.
  defp weights_named({:=, _, [{name, _, context}, value]}) when is_atom(context),
    do: if(weight?(value, []), do: [name], else: [])

  defp weights_named({binds, _, [pattern, _]}) when binds in [:=, :<-, :->] do
    for {:target_weight, taken} <- LibSource.nodes(pattern),
        {name, _, context} when is_atom(context) <- LibSource.nodes(taken),
        do: name
  end

  defp weights_named(_node), do: []

  # What stands for "no target": nil, or zero in each spelling.
  defp nothing?({{:., _, [{:__aliases__, _, [:Decimal]}, :new]}, _, [value]}, attributes),
    do: nothing?(value, attributes)

  defp nothing?({:@, _, [{name, _, _context}]}, attributes) when is_map_key(attributes, name),
    do: nothing?(attributes[name], %{})

  defp nothing?(value, _attributes) when is_binary(value), do: value =~ ~r/\A0+(\.0+)?\z/
  defp nothing?(value, _attributes), do: value == nil or value == 0

  @comparisons ~w(equal? eq? compare cmp gt? gte? lt? lte? == != === !== < > <= >=)a
  @questions ~w(is_nil positive? negative? zero?)a
  @conditions ~w(if unless && || ! not)a
  @choices ~w(filter reject any? all? count find find_index find_value split_with take_while
              drop_while)a

  defp decides?({{:., _, [_module, name]}, _, args}, weight?, nothing?),
    do: decides?({name, [], args}, weight?, nothing?)

  defp decides?({name, _, [left, right | _]}, weight?, nothing?) when name in @comparisons,
    do:
      (nothing?.(left) and made_of?(right, weight?)) or
        (nothing?.(right) and made_of?(left, weight?))

  defp decides?({name, _, [value]}, weight?, _nothing?) when name in @questions,
    do: made_of?(value, weight?)

  defp decides?({name, _, [condition | _]}, weight?, _nothing?) when name in @conditions,
    do: truth?(condition, weight?)

  defp decides?({name, _, [_rows, choice]}, weight?, _nothing?) when name in @choices do
    case choice do
      {:&, _, [body]} -> truth?(body, weight?)
      {:fn, _, clauses} -> Enum.any?(clauses, fn {:->, _, [_, body]} -> truth?(body, weight?) end)
      _named -> false
    end
  end

  defp decides?({:cond, _, [[do: clauses]]}, weight?, _nothing?),
    do: Enum.any?(clauses, fn {:->, _, [[condition], _]} -> truth?(condition, weight?) end)

  defp decides?({:case, _, [value, [do: clauses]]}, weight?, nothing?),
    do: weight?.(value) and Enum.any?(clauses, fn {:->, _, [[of], _]} -> nothing?.(of) end)

  defp decides?({binds, _, [pattern, _]}, _weight?, nothing?) when binds in [:=, :<-, :->],
    do:
      LibSource.found?(pattern, fn
        {:target_weight, value} -> nothing?.(value)
        _node -> false
      end)

  defp decides?(_node, _weight?, _nothing?), do: false

  # The weight, or what one call makes of it alone (`Decimal.to_float/1`).
  defp made_of?(node, weight?) do
    weight?.(node) or
      case node do
        {_call, _, [value | rest]} -> Enum.all?(rest, &is_number/1) and made_of?(value, weight?)
        _other -> false
      end
  end

  defp truth?({joins, _, [left, right]}, weight?) when joins in [:&&, :||, :and, :or],
    do: truth?(left, weight?) or truth?(right, weight?)

  defp truth?(condition, weight?), do: weight?.(condition)
end
