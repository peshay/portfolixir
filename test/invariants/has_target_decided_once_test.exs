defmodule Portfolixir.Invariants.HasTargetDecidedOnceTest do
  use ExUnit.Case, async: true

  # User story (Sprint 37 A3, plan D-1 criterion 4; #1518 and #1519,
  # findings R-012 and R-013; ADR-0023, amendment of 2026-12-05, point 4):
  # As the owner who reads decisions and not diffs,
  # I want a meta-test that fails when a module under lib/portfolixir_web
  # compares a target weight with 0,
  # so that "has this row a target" stays the allocation read's one answer
  # (`has_target`, a nil drift) and no screen decides it again, hiding a
  # category whose target the operator typed as 0 %.
  #
  # Acceptance criteria:
  # - No line of code or template under lib/portfolixir_web names a
  #   `target_weight` and compares a Decimal with zero on it, in either
  #   argument order, by `Decimal.equal?/eq?/compare/gt?/lt?/positive?/
  #   negative?` or by an operator.
  # - Nor does one decide it by the truthiness of a row's `target_weight`
  #   (`row.target_weight && …`, `if row.target_weight do`): the weight is 0
  #   and never nil on a row without a target, so the sunburst printed
  #   "target 0.0 %" for a category the plan does not name (Sprint 37
  #   closing act, A). A position entry's `target_weight` is nil without a
  #   position target, and its truthiness passes.
  # - A comment or a `<%!-- --%>` line is not code and is not counted.
  # - The scan sees the files it polices, and each form the screens used
  #   before this story is refused when fed to it (the attack cases).
  #
  # What the scan does not see: a weight bound to another name on one line
  # and compared on the next. Two such sites stay, on the cash row's
  # `drift_target_weight` (`scaled_beside_cash/1` in the allocation widget,
  # `cash_beside?/1` in the drift widget): they decide whether the sentence
  # about a short plan names a cash target the categories are scaled beside,
  # which a stored 0 is not (ADR-0040, amendment of 2026-12-05, point 5),
  # not whether the row has a target.

  @web_sources Path.wildcard("lib/portfolixir_web/**/*.{ex,heex}")

  @zero ~S/(?:0(?:\.0+)?|@zero|"0(?:\.0+)?"|Decimal\.new\(\s*"?0(?:\.0+)?"?\s*\))/
  @comparison ~S/Decimal\.(?:equal\?|eq\?|compare|cmp|gt\?|lt\?)/

  # A row's `target_weight`: not a position entry's, which is nil without a
  # position target (ADR-0030), and not `drift_target_weight`, which is nil
  # on a row without a target.
  @row_weight ~S/(?<!\bposition\.)(?<!\w)target_weight\b/

  @patterns [
    # Decimal.equal?(x, 0), Decimal.compare(x, @zero), Decimal.gt?(x, Decimal.new("0"))
    Regex.compile!(@comparison <> ~S/\([^()]*(?:\([^()]*\)[^()]*)*,\s*/ <> @zero <> ~S/\s*\)/),
    # Decimal.lt?(0, x)
    Regex.compile!(@comparison <> ~S/\(\s*/ <> @zero <> ~S/\s*,/),
    ~r/Decimal\.(?:positive\?|negative\?)\(/,
    # target_weight == 0, target_weight > 0
    ~r/target_weight\b[^,\n]*?(?:==|!=|>=|<=|>|<)\s*0(?:\.0+)?\b(?!\.\d)/,
    # row.target_weight && …, row.target_weight || …: the truthiness of a
    # row's target weight, which is 0 and never nil without a target.
    Regex.compile!(@row_weight <> ~S/\s*(?:&&|\|\|)/),
    # if row.target_weight do, :if={row.target_weight}, if(row.target_weight, do: …),
    # unless …, not is_nil(row.target_weight), !row.target_weight
    Regex.compile!(
      ~S/(?:\b(?:if|unless)\b|:(?:if|unless)=\{|\bis_nil\(|!)\s*\(?\s*[@\w.]*?/ <>
        @row_weight <> ~S/\s*(?:\bdo\b|,|\}|\)|%>)/
    )
  ]

  test "no module under lib/portfolixir_web compares a target weight with 0 or reads its truthiness" do
    offenders =
      for path <- @web_sources,
          {line, number} <- offending_lines(File.read!(path)) do
        "#{path}:#{number}: #{String.trim(line)}"
      end

    assert offenders == [],
           "A web module decides \"has a target\" from the weight. Ask the row instead: " <>
             "`has_target`, a nil `drift_weight`, `Allocation.off_target?/1` " <>
             "(ADR-0023, amendment of 2026-12-05, point 4):\n" <> Enum.join(offenders, "\n")
  end

  test "the scan sees the screens it polices" do
    assert length(@web_sources) > 50

    for path <- [
          "lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
          "lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex",
          "lib/portfolixir_web/live/dashboard_live.ex",
          "lib/portfolixir_web/controllers/api/v1/json.ex"
        ] do
      assert path in @web_sources, "#{path} is not scanned"
    end
  end

  describe "the scan (attack cases)" do
    # Each line is a rule a screen kept before this story (R-013's nine
    # sites and the Overview's predicate), or the same rule spelled another
    # way.
    test "every form of the comparison is refused" do
      for line <- [
            ~S|<%= if Decimal.equal?(row.target_weight, 0) do %>|,
            ~S|<%= if Decimal.equal?(@allocation.cash.target_weight, 0) do %>|,
            ~S|untargeted? = Decimal.equal?(row.target_weight, 0)|,
            ~S|steered? = allocation.has_plan and not Decimal.equal?(cash.target_weight, 0)|,
            ~S|Decimal.gt?(row.target_weight, 0) and|,
            ~S|defp targeted?(%{target_weight: %Decimal{} = target}), do: Decimal.compare(target, 0) == :gt|,
            ~S|not Decimal.equal?(row.target_weight, 0) and not is_nil(position.drift_value)|,
            ~S|Decimal.eq?(row.target_weight, @zero)|,
            ~S|Decimal.compare(Map.get(row, :target_weight), Decimal.new("0")) == :gt|,
            ~S|Decimal.equal?(row.target_weight, Decimal.new(0))|,
            ~S|Decimal.equal?(row.target_weight, "0.0")|,
            ~S|Decimal.lt?(0, row.target_weight)|,
            ~S|Decimal.positive?(row.target_weight)|,
            ~S|if row.target_weight == 0, do: "—"|,
            ~S|Decimal.to_float(row.target_weight) > 0|,
            ~S|<td :if={Decimal.equal?(row.target_weight, 0)}># not a comment</td>|,
            # The closing act's finding: a target weight is 0 and never nil
            # on a row without a target, so its truthiness says nothing.
            ~S|target: row.target_weight && Format.percent(row.target_weight),|,
            ~S/label = row.target_weight || :none/,
            ~S|<%= if row.target_weight do %>|,
            ~S|<td :if={@allocation.cash.target_weight}>|,
            ~S|if row.target_weight, do: Format.percent(row.target_weight)|,
            ~S|unless category.target_weight do|,
            ~S|not is_nil(row.target_weight) and|
          ] do
        assert offending_lines(line) == [{line, 1}], line
      end
    end

    test "a comment, another comparison and the row's own answer pass" do
      for line <- [
            ~S|# untargeted? = Decimal.equal?(row.target_weight, 0)|,
            ~S|<%!-- Decimal.equal?(row.target_weight, 0) was the rule here --%>|,
            ~S|<%= if row.has_target do %>|,
            ~S|<%= if row.drift_value do %>|,
            ~S|do: not Decimal.equal?(scaled, target)|,
            ~S|stored -> Decimal.equal?(stored, entry.target_weight)|,
            ~S|not Decimal.equal?(row.child_target_sum, row.target_weight)|,
            ~S|row.depth == 0 and scaled_target?(row)|,
            ~S|target: if(row.has_target, do: Format.percent(row.target_weight)),|,
            # A position entry's target weight is nil without a position
            # target (ADR-0030): its truthiness is the entry's own answer.
            ~S|<%= if position.target_weight do %>|,
            ~S|target: position.target_weight && Format.percent(position.target_weight),|,
            # The scaled target is nil on a row without a target.
            ~S|row.drift_target_weight && Format.percent(row.drift_target_weight)|,
            ~S|Decimal.compare(row.target_weight, Decimal.new("0.05")) == :gt|,
            ~S|if Decimal.compare(worst, 0) == :gt do|
          ] do
        assert offending_lines(line) == [], line
      end
    end

    test "the line is reported with its number" do
      source = """
      defp weight(row) do
        if Decimal.equal?(row.target_weight, 0), do: "—", else: row.target_weight
      end
      """

      assert [{line, 2}] = offending_lines(source)
      assert line =~ "Decimal.equal?"
    end
  end

  # The lines of `source` that name a target weight and compare it with
  # zero or read its truthiness.
  defp offending_lines(source) do
    source
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.filter(fn {line, _number} ->
      code = code_of(line)
      code =~ "target_weight" and Enum.any?(@patterns, &(code =~ &1))
    end)
  end

  # A line without what is not code: a whole-line Elixir comment and a
  # template comment.
  defp code_of(line) do
    if line |> String.trim_leading() |> String.starts_with?("#"),
      do: "",
      else: String.replace(line, ~r/<%!--.*?--%>/, "")
  end
end
