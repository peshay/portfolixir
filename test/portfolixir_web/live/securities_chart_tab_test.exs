defmodule PortfolixirWeb.SecuritiesChartTabTest do
  # The Chart tab of a security: its controls, the range, the overlays named
  # in the legend, the metric grid under the chart and the basis its prices
  # are stated on. Every name, close and date is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2, split!: 3]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock

  # A close a day up to today that rises by one each day and gives five back
  # today, so there is a gain and a drawdown to state.
  defp quoted_security!(name, days) do
    security = create_security!(name: name)

    closes =
      for back <- (days - 1)..0//-1 do
        close = if back == 0, do: 100 + days - 6, else: 100 + days - 1 - back
        {Date.add(Clock.today(), -back), Integer.to_string(close)}
      end

    put_quotes!(security, closes)
    security
  end

  defp open_chart(conn, security), do: open(conn, "/securities/#{security.id}?tab=chart")

  defp click(view, selector), do: view |> element(selector) |> render_click()

  defp pick(view, range), do: click(view, "button.range-button[phx-value-range='#{range}']")

  defp active_ranges(view), do: texts(view, "#detail-tab-panel-chart .range-button.is-active")

  defp pressed(view, id),
    do: view |> document() |> Floki.attribute(id, "aria-pressed") |> List.first()

  # The closes the price line draws.
  defp drawn_closes(view) do
    [points] = view |> document() |> Floki.attribute("polyline.quote-line", "points")
    points |> String.split() |> length()
  end

  # User story:
  # As the operator reading a security's chart, with a screen reader too,
  # I want each of its switches to say whether it is on, and the chart to be
  # exported as a file,
  # so that I know what the chart shows and can keep it.
  #
  # Acceptance criteria:
  # - Log scale, Percent, Show transactions, Show notes and Cost basis carry
  #   `aria-pressed="true"` or `"false"` in both states; transactions and
  #   notes start pressed.
  # - The chart is offered as SVG and as PNG.
  test "the switches say their state before and after a click, and the chart is exported",
       %{conn: conn} do
    view = open_chart(conn, quoted_security!("Controls Co", 10))

    opening = [
      {"#toggle-log", "Log scale", "false"},
      {"#toggle-transactions", "Show transactions", "true"},
      {"#toggle-notes", "Show notes", "true"},
      {"#toggle-cost-basis", "Cost basis", "false"},
      # Last: in percent the log scale is locked.
      {"#toggle-percent-mode", "Percent", "false"}
    ]

    for {id, label, state} <- opening do
      assert text(view, id) == label
      assert pressed(view, id) == state, "#{label} before the click"
      click(view, id)
      assert pressed(view, id) != state, "#{label} after the click"
      assert pressed(view, id) in ~w(true false), label
    end

    assert text(view, "#chart-export-svg[data-chart-export='svg']") == "Export SVG"
    assert text(view, "#chart-export-png[data-chart-export='png']") == "Export PNG"
  end

  # User story (#824, ADR-0047 §9; design pick D1-A of 2026-09-19; the
  # legend found by the design critic in the Sprint 13 closing act):
  # As a local portfolio maintainer reading one security,
  # I want its derived metrics beside the price history they describe, and
  # each overlay named where it is drawn,
  # so that a moving average means its distance to the price, and "which
  # dashed line is which" has an answer other than the tint on a pill.
  #
  # Acceptance criteria:
  # - The metric grid under the chart holds the two moving averages, the
  #   volatility, the drawdown, the momentum and the distance to the 52-week
  #   extremes, each with the window and the observations it was measured
  #   over.
  # - The signed figure carries the sign's colour; the drawdown, which is
  #   always negative, does not.
  # - MA50 and MA200 are drawn from the start; the legend names each drawn
  #   overlay beside its own stroke, and drops one that is turned off.
  test "the metric grid and the legend stand under the chart", %{conn: conn} do
    view = open_chart(conn, quoted_security!("Metric Co", 400))

    assert texts(view, "#detail-metrics dt") ==
             ["SMA 50", "SMA 200", "Volatility", "Max drawdown", "Momentum", "52-week range"]

    cells = metric_cells(view)

    for cell <- cells do
      assert text(cell, "[data-role='metric-window']") =~ ~r/^[\d-]{10} – [\d-]{10}$/
      assert {:computed, observations} = measured(cell)
      assert observations =~ ~r/^\d+ observations$/
    end

    [_sma_50, _sma_200, _volatility, drawdown, momentum, _extremes] = cells
    assert classes(momentum, "dd") == ["is-positive"]
    assert classes(drawdown, "dd") == []

    assert {pressed(view, "#toggle-ma-50"), pressed(view, "#toggle-ma-200")} == {"true", "true"}
    assert legend(view) == [{"MA50", "chart-ma-50"}, {"MA200", "chart-ma-200"}]

    click(view, "#toggle-ma-200")
    assert legend(view) == [{"MA50", "chart-ma-50"}]
    refute has_element?(view, "polyline.chart-ma-200")
  end

  defp legend(view) do
    for item <- view |> document() |> Floki.find("[data-role='detail-chart-legend'] li") do
      {text(item, []), item |> Floki.attribute("line", "class") |> List.first()}
    end
  end

  # User story (#824, ADR-0047 §4; the window's name: DESIGN.md →
  # security-metric-grid.period):
  # As a local portfolio maintainer who picked a range on the chart,
  # I want the closes of that range, and each metric to say which window it
  # was measured over,
  # so that the snap to the engine's fixed windows is disclosed in words
  # rather than left to be inferred from two dates.
  #
  # Acceptance criteria:
  # - A range draws the closes from its first day to today, that day
  #   included; MAX draws all, and a custom range of one day the one close.
  # - Volatility, drawdown and momentum name the window each range snaps them
  #   to; a custom range takes the widest.
  test "a range draws its own closes and names the windows its metrics take", %{conn: conn} do
    security = create_security!(name: "Range Co")
    today = Clock.today()
    # A close on the first day of each range counted in days, one the day
    # before it, and one today.
    starts = [30, 90, 180, 365, 3 * 365, 5 * 365]
    days = [today | for(start <- starts, back <- [start, start + 1], do: Date.add(today, -back))]
    put_quotes!(security, Enum.map(days, &{&1, "100"}))
    view = open_chart(conn, security)

    for {range, closes, {short, long}} <- [
          {"1M", 2, {"30 days", "3 months"}},
          {"3M", 4, {"90 days", "3 months"}},
          {"6M", 6, {"90 days", "6 months"}},
          {"YTD", Enum.count(days, &(&1.year == today.year)), {"365 days", "12 months"}},
          {"1Y", 8, {"365 days", "12 months"}},
          {"3Y", 10, {"365 days", "12 months"}},
          {"5Y", 12, {"365 days", "12 months"}},
          {"MAX", 13, {"365 days", "12 months"}}
        ] do
      pick(view, range)
      assert drawn_closes(view) == closes, "#{range} draws #{drawn_closes(view)} closes"
      assert window_names(view) == [short, short, long], range
    end

    pick(view, "1M")
    submit_range(view, today, today)
    assert drawn_closes(view) == 1
    assert window_names(view) == ["365 days", "365 days", "12 months"]
  end

  defp window_names(view), do: texts(view, "#detail-metrics [data-role='metric-window-name']")

  # Acceptance criteria (#824):
  # - A metric below its minimum of observations reads "not computable" and
  #   names the observations there are; a drawdown needs no minimum.
  test "a security too young for a metric says so instead of showing a number", %{conn: conn} do
    view = open_chart(conn, quoted_security!("Young Co", 10))

    assert for(cell <- metric_cells(view), do: {text(cell, "dt"), measured(cell)}) == [
             {"SMA 50", {:not_computable, "10 observations"}},
             {"SMA 200", {:not_computable, "10 observations"}},
             {"Volatility", {:not_computable, "9 observations"}},
             {"Max drawdown", {:computed, "10 observations"}},
             {"Momentum", {:not_computable, "1 observation"}},
             {"52-week range", {:not_computable, "10 observations"}}
           ]
  end

  defp metric_cells(view),
    do: view |> document() |> Floki.find("#detail-metrics [data-role='metric-cell']")

  # Whether the cell states a figure, and over how many observations.
  defp measured(cell) do
    state = if text(cell, "dd") =~ ~r/^not computable /, do: :not_computable, else: :computed
    {state, text(cell, "[data-role='metric-observations']")}
  end

  defp submit_range(view, from, to) do
    view
    |> form("#detail-custom-range", %{
      "from" => Date.to_iso8601(from),
      "to" => Date.to_iso8601(to)
    })
    |> render_submit()
  end

  # User story (#721, D5; #801, review C5, variant A):
  # As a local portfolio maintainer picking a custom period,
  # I want labelled From and To fields in a popover on "Custom range…",
  # checked as a range, and the applied range to show itself,
  # so that opening it moves neither the toolbar nor the chart, and a
  # refused range says why instead of leaving the chart as it was.
  #
  # Acceptance criteria:
  # - The fields sit in a popover that closes by itself once a range is
  #   applied; a range that ends before it starts is refused on the To
  #   field and leaves it open.
  # - An applied range draws its closes only, shows its dates in the range
  #   group and takes the preset's place; clearing it brings the preset back.
  test "a custom range is checked, applied and cleared", %{conn: conn} do
    view = open_chart(conn, quoted_security!("Range Co", 90))
    {from, to} = {Date.add(Clock.today(), -45), Date.add(Clock.today(), -10)}

    form =
      "details#detail-period-custom.period-disclosure[phx-hook='PopoverDisclosure'] > " <>
        ".period-popover > #detail-custom-range"

    assert text(view, "#{form} label[for='detail-range-from']") == "From"
    assert text(view, "#{form} label[for='detail-range-to']") == "To"
    assert texts(view, "#{form} button") == ["Cancel", "Apply"]
    assert {active_ranges(view), drawn_closes(view)} == {["1Y"], 90}

    submit_range(view, to, from)
    assert has_element?(view, "[data-role='detail-range-error']")
    assert has_element?(view, "#detail-range-to[aria-invalid='true']")
    refute has_element?(view, "#detail-range-from[aria-invalid]")
    refute_push_event(view, "close-popover", %{id: "detail-period-custom"})
    assert {active_ranges(view), drawn_closes(view)} == {["1Y"], 90}

    submit_range(view, from, to)
    refute has_element?(view, "[data-role='detail-range-error']")
    assert_push_event(view, "close-popover", %{id: "detail-period-custom"})
    assert has_element?(view, "#{form}[data-active='true']")
    assert {active_ranges(view), drawn_closes(view)} == {["#{from} – #{to}"], 36}

    render_hook(view, "clear_detail_custom_range", %{})
    assert has_element?(view, "#{form}[data-active='false']")
    assert {active_ranges(view), drawn_closes(view)} == {["1Y"], 90}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a 30-day average over the price and the price as percent change,
  # so that I read a trend and compare relative performance without
  # rebuilding the data.
  test "the 30-day average draws its own line, and Percent draws percent change",
       %{conn: conn} do
    view = open_chart(conn, quoted_security!("Average Co", 60))
    refute has_element?(view, "polyline.chart-ma-30")
    assert chart_mode(view) == "absolute"

    click(view, "#toggle-ma-30")
    assert has_element?(view, "polyline.chart-ma-30")
    refute has_element?(view, "polyline.chart-cost-basis")

    click(view, "#toggle-percent-mode")
    assert has_element?(view, "#toggle-percent-mode.is-active")
    assert chart_mode(view) == "percent"
  end

  defp chart_payload(view) do
    [script] = view |> document() |> Floki.find("script[data-chart-payload]")
    script |> Floki.text(js: true) |> Jason.decode!()
  end

  defp chart_mode(view), do: chart_payload(view)["mode"]

  # User story (ADR-0028 §2, UX-DR10/11, #590; E17 closing-act review,
  # finding 11):
  # As a local portfolio maintainer reading a security's chart,
  # I want the closes before a split on the basis of today's share, and the
  # line under the chart to say which basis I look at,
  # so that the history shows no cliff at the split, and a security without
  # one is not said to be adjusted.
  test "the chart draws and names its price basis, with a split and without", %{conn: conn} do
    day = &Date.add(Clock.today(), -&1)

    for {name, ratio, basis, closes} <- [
          {"Split Co", {10, 1}, "split-adjusted", ["11.00 EUR", "11.00 EUR"]},
          {"Plain Co", nil, "as recorded", ["110.00 EUR", "11.00 EUR"]}
        ] do
      security = create_security!(name: name)
      buy!(base_world(name: name), security, quantity: "10", price: "100", date: day.(40))
      put_quotes!(security, [{day.(20), "110"}, {day.(5), "11"}])
      if ratio, do: split!(security, day.(10), ratio)

      view = open_chart(conn, security)
      assert text(view, "[data-role='chart-basis']") =~ "Price basis: #{basis}.", name

      drawn = for [_date, close | _place] <- chart_payload(view)["points"], do: close
      assert drawn == closes, "#{name}: #{inspect(drawn)}"
    end
  end

  # User story (#1033; board ux-design-2026-10-02/07-phone-390, H7.3; the
  # Overview: board ux-review-2026-10-03/03-gamma-surface-repairs, G3):
  # As the operator reading a security in German,
  # I want the Chart tab's range buttons, the Quotes tab's basis line and
  # the Overview's one-year figure to name the range in German,
  # so that no English token stands beside the "1J" the other pages say.
  #
  # Acceptance criteria:
  # - One label for each of the eight ranges serves all three; "MAX" reads
  #   "Max" in both languages.
  # - The value a button sends stays the code.
  test "the ranges are named in the reader's language on three tabs", %{conn: conn} do
    security = quoted_security!("Label Co", 2)
    codes = ~w(1M 3M 6M YTD 1Y 3Y 5Y MAX)

    for {locale, conn, labels, range, basis, year} <- [
          {"de", german(conn), ~w(1M 3M 6M YTD 1J 3J 5J Max), "1Y",
           "Zeitraum 1J · wie im Diagramm", "1J"},
          {"en", conn, ~w(1M 3M 6M YTD 1Y 3Y 5Y Max), "MAX", "Range Max · as on the Chart tab",
           "1Y"}
        ] do
      view = open_chart(conn, security)
      buttons = view |> document() |> Floki.find("#detail-tab-panel-chart .range-button")

      assert Enum.map(buttons, &{Floki.attribute(&1, "phx-value-range"), text(&1, [])}) ==
               Enum.zip(Enum.map(codes, &[&1]), labels),
             locale

      assert active_ranges(view) == [year], locale

      pick(view, range)
      click(view, "#detail-tab-quotes")
      assert text(view, "#detail-tab-panel-quotes [data-role='quotes-range-basis']") == basis

      click(view, "#detail-tab-overview")
      assert text(view, "[data-role='overview-1y'] dt") == year
    end
  end
end
