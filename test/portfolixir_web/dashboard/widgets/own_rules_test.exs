defmodule PortfolixirWeb.Dashboard.Widgets.OwnRulesTest do
  # The findings of the operator's own rules, drawn without a page from a read
  # as `PolicyFindings` gives it, as the page „Risiko“ and a dashboard draw
  # them. The figures against the API's are
  # test/portfolixir_web/live/dashboard_risk_widgets_test.exs; the dialog and
  # the words of a rule test/portfolixir_web/live/risk_policy_rules_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widgets.OwnRules
  alias PortfolixirWeb.Format

  # A finding of a rule over the portfolio: its measure, the value read and the
  # line, a threshold or the ends of a band.
  defp finding(id, measure, value, line) do
    lines =
      case line do
        {lower, upper} -> %{kind: :band, lower: Decimal.new(lower), upper: Decimal.new(upper)}
        threshold -> %{kind: :cap, threshold: Decimal.new(threshold), lower: nil, upper: nil}
      end

    Map.merge(
      %{
        rule_id: id,
        rule_name: "Rule #{id}",
        rule_name_author: :operator,
        author: :operator,
        measure: measure,
        window: nil,
        subject_type: :basis,
        severity: :warn,
        state: if(value, do: :ok, else: :undetermined),
        value: value && Decimal.new(value),
        distance: nil,
        reason: :insufficient_data,
        observations: 4,
        required: 20
      },
      lines
    )
  end

  defp drawn(findings) do
    (&OwnRules.body/1)
    |> render_component(
      findings: %{findings: findings, as_of: ~D[2026-03-02]},
      rules: [],
      names: OwnRules.empty_names(),
      view_name: "Everything"
    )
    |> document()
  end

  # What a row draws: the measured figure, its line and, in percent of the
  # track, where the bar ends and the strokes stand.
  defp rows(page) do
    for row <- Floki.find(page, "tbody tr") do
      [measured, line, _state] = texts(row, "td.num")
      at = &(row |> Floki.find(&1) |> Floki.attribute("style") |> Enum.map(fn s -> number(s) end))
      {measured, line, at.(".target-bar__value"), at.(".target-bar__target")}
    end
  end

  defp number(style) do
    [share] = Regex.run(~r/[\d.]+/, style)
    {share, ""} = Float.parse(share)
    share
  end

  # User story (Sprint 46 P3; ADR-0062's third amendment of 2027-01-01, points
  # 2 and 3; board ux-design-2027-01-01-sprint46/03 ⑥):
  # As the operator with limits of my own,
  # I want what each rule measured and its line in two columns, with a bar and
  # the line's stroke,
  # so that I see how near a limit I am without reading a sentence.
  #
  # Acceptance criteria:
  # - Rules of one unit name it in the head; of several, each figure has its
  #   own, and the bars of each unit stand on a scale of their own, which ends
  #   a twentieth above its largest figure.
  # - A fall and its limit are both below zero: the bar is as long as the fall.
  # - A band has two strokes and says its unit once. Where the figures stand on both sides of zero
  #   there is no bar.
  # - A rule that could not be read has a dash, its line's stroke and its
  #   reason.
  test "a rule is what it measured against its line, with a bar on its unit's scale" do
    shares = [finding(1, :weight, "18.1", "20"), finding(2, :volatility, "5", {"10", "40"})]
    page = drawn(shares)

    assert texts(page, "thead th") == ["Rule", "Measured %", "Line %", "State"]

    assert rows(page) == [
             {"18.1", "20.0", [43.1], [47.62]},
             {"5.0", "10.0 … 40.0", [11.9], [23.81, 95.24]}
           ]

    less = &Format.plain_signed_decimal(Decimal.new(&1), 1)

    page =
      drawn([
        finding(1, :weight, "10", "20"),
        finding(2, :hhi, "1200", "1000"),
        finding(3, :max_drawdown, "-10", "-20"),
        finding(4, :drift, "-1", {"-5", "5"}),
        finding(5, :weight, nil, "10")
      ])

    assert texts(page, "thead th") == ["Rule", "Measured", "Line", "State"]

    assert [
             {"10.0%", "20.0%", [47.62], [95.24]},
             {"1,200", "1,000", [95.24], [79.37]},
             {fall, limit, [47.62], [95.24]},
             {_drift, band, [], []},
             {"—", "10.0%", [], [47.62]}
           ] = rows(page)

    assert band == less.("-5") <> " … " <> Format.in_points(less.("5"))
    assert {fall, limit} == {less.("-10") <> "%", less.("-20") <> "%"}
    assert text(page, "tbody tr:last-child .policy-rule__reason") =~ "4 of 20 observations"
  end
end
