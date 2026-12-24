defmodule PortfolixirWeb.PerformancePeriodControlTest do
  # The period control above Wealth's performance: the tokens, the chart's
  # unit beside them, and the popover "Custom range…" with the walked years
  # and a from/to pair (#669, #721, #563, #801). What each period does to the
  # address is wealth_period_address_live_test.exs; how the options look,
  # focus and size is measured by test/browser/control_bar_test.exs, and that
  # a load does not fold the popover by benchmark_picker_layout_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Clock

  # User story (#669, DESIGN.md → Components → segmented control /
  # {components.period-control}):
  # As a local portfolio maintainer picking a performance period,
  # I want the period and the chart's unit to be one named group of options
  # each, the chosen one marked,
  # so that the performance surface uses the one control vocabulary.
  #
  # Acceptance criteria:
  # - Each group has a name, and each of its options says whether it is pressed
  #   ("true" or "false"); exactly one is, the one that looks active, and a pick
  #   moves both.
  # - An instance without a booking offers no year: a labelled group with
  #   nothing in it says nothing.
  test "the period and the unit are named groups with one pressed option", %{conn: conn} do
    base_world(name: "Control World")
    view = open(conn, "/portfolio")

    for {role, name, options, first, second} <- [
          {"period-tokens", "Period", ["YTD", "1Y", "3Y", "5Y", "Max"], "1Y", "YTD"},
          {"chart-series", "Chart series", ["% (TTWROR)", "Value (EUR)"], "% (TTWROR)",
           "Value (EUR)"}
        ] do
      group = "#portfolio-performance [data-role='#{role}'][role='group']"
      assert attribute(view, group, "aria-label") == name

      for {pressed, others} <- [{first, second}, {second, first}] do
        assert states(view, group) ==
                 Enum.map(options, &{&1, "#{&1 == pressed}", &1 == pressed})

        view |> element("#{group} button", others) |> render_click()
      end
    end

    refute has_element?(view, "[data-role='period-year']")
  end

  # A group's options: name, what a screen reader is told, whether it looks
  # active.
  defp states(view, group) do
    for option <- view |> document() |> Floki.find("#{group} button") do
      {text(option), attribute(option, "button", "aria-pressed"),
       "is-active" in classes(option, "button")}
    end
  end

  # User story (#563; #721, D5; #801, review C5, variant A):
  # As a local portfolio maintainer asking how last year or a period of my
  # own went,
  # I want the walked years and a labelled from/to pair in a popover on the
  # trigger "Custom range…", which shows the applied period in the control
  # and reports a mistake on the field that can fix it,
  # so that the control always answers "what am I looking at", and opening
  # the range moves neither the heading nor the chart.
  #
  # Acceptance criteria:
  # - The popover offers exactly the years with data, dates typed as
  #   YYYY-MM-DD under a visible label each (issue 641), Cancel and Apply.
  # - A year, or a range clamped to the history, re-chains the analysis,
  #   stands in the control as its one pressed option, and closes the popover,
  #   which then shows it too: the year pressed, the range in its fields.
  # - A backwards range is refused on "To", a date that is none on its own
  #   field; the popover stays open and the shown period keeps.
  test "a year or a custom range is applied, a wrong one refused on its field", %{conn: conn} do
    today = Clock.today()
    last_year = today.year - 1
    start = Date.new!(last_year, 1, 10)
    year_end = Date.new!(last_year, 12, 31)

    # Last year: 1000 in at 100, closing at 110 (+10 %). This year: 121.
    world = base_world(name: "Range World", cash_name: "Giro", depot_name: "Depot")
    security = create_security!(name: "Range Synthetic ETF")
    deposit!(world, "1000", start)
    buy!(world, security, quantity: "10", price: "100", date: start)
    put_quotes!(security, [{start, "100"}, {year_end, "110"}, {today, "121"}])

    view = open(conn, "/portfolio")
    popover = "#portfolio-performance details#period-custom[phx-hook='PopoverDisclosure']"

    assert text(view, popover <> " > summary") == "Custom range…"

    assert texts(view, popover <> " .period-popover button") ==
             ["#{today.year}", "#{last_year}", "Cancel", "Apply"]

    for {field, name} <- [{"from", "From"}, {"to", "To"}] do
      input = "#{popover} input[name='#{field}'][type='text']"
      id = attribute(view, input, "id")

      assert text(view, "#{popover} label[for='#{id}']:not(.visually-hidden)") == name
      assert attribute(view, input, "placeholder") == "YYYY-MM-DD"
      assert attribute(view, input, "pattern") == "[0-9]{4}-[0-9]{2}-[0-9]{2}"
    end

    submit = fn from, to ->
      view |> form("[data-role='period-range']", from: "#{from}", to: "#{to}") |> render_submit()
    end

    pressed = "[data-role='period-tokens'] button[aria-pressed='true']"

    # A calendar year, from the start of its data: 1000 to 1100.
    view |> element("#period-custom button[phx-value-year='#{last_year}']") |> render_click()
    assert_push_event(view, "close-popover", %{id: "period-custom"})
    assert texts(view, pressed) == ["#{last_year}"]
    assert texts(view, "#period-custom button[aria-pressed='true']") == ["#{last_year}"]
    assert text(view, "[data-role='period-badge']") =~ ~r/^\+10\.0% .*\(#{last_year}\)$/

    # From last year's close, 1100, to today, 1210, on the 1000 of its start.
    submit.(year_end, today)
    assert_push_event(view, "close-popover", %{id: "period-custom"})
    range = "#{year_end} – #{today}"
    assert texts(view, pressed) == [range]
    assert text(view, "[data-role='period-badge']") =~ "+21.0%"
    assert texts(view, "#period-custom button[aria-pressed='true']") == []

    assert Enum.map(~w(from to), &attribute(view, "#period-custom input[name='#{&1}']", "value")) ==
             ["#{year_end}", "#{today}"]

    for {from, to, field} <- [
          {today, year_end, "to"},
          {"not-a-date", today, "from"},
          {year_end, "2026-13-40", "to"}
        ] do
      submit.(from, to)
      row = "from #{from} to #{to}"

      invalid = view |> document() |> Floki.find("#period-custom input[aria-invalid='true']")
      assert {row, Floki.attribute(invalid, "name")} == {row, [field]}
      assert [described] = Floki.attribute(invalid, "aria-describedby")
      assert attribute(view, "##{described}", "role") == "alert"
      assert {row, texts(view, pressed)} == {row, [range]}
      refute_push_event(view, "close-popover", %{id: "period-custom"})
    end
  end
end
