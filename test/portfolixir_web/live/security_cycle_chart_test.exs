defmodule PortfolixirWeb.SecurityCycleChartTest do
  # The halving cycles on the security page's chart tab (ADR-0060 §11): the
  # „Cycles“ toggle and what the bar's buttons change, the range „Cycle“, the
  # address `cycles=1`, the privacy mode, and the tables' figures against the
  # API's answer for the same security. What the layers, labels, tables and
  # the health line say for a given read stands in
  # components/cycle_chart_test.exs, the look in
  # test/browser/cycle_chart_test.exs.
  #
  # The coin is synthetic (`Portfolixir.CycleFixtures`), its closes run from
  # 2013-01-10 to 2020-05-01; `recent_coin!/1` moves its dates so that the
  # last close lies 30 days before today, its next low's band runs past
  # today and its next top's band lies after it.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.CycleFixtures
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  @cycle_range "button[phx-value-range='CYCLE']"

  defp recent_coin!(opts \\ []),
    do: synthetic_cycle_coin!([shift_days: recent_shift(Clock.today())] ++ opts)

  defp chart_path(security), do: "/securities/#{security.id}?tab=chart"

  defp press(view, selector) do
    view |> element(selector) |> render_click()
    view
  end

  # The whole stored history on the axis, with cycles on.
  defp open_max(conn, coin) do
    conn
    |> open(chart_path(coin))
    |> press("button[phx-value-range='MAX']")
    |> press("#toggle-cycles")
  end

  defp api_cycles(security), do: api_data("/api/v1/securities/#{security.id}/cycles")

  defp iso(value), do: Date.from_iso8601!(value)
  defp axis_dates(view), do: texts(view, "text.chart-axis-x")

  # User story (ADR-0060 §1, §11):
  # As the operator reading a security's chart,
  # I want a „Cycles“ toggle only where the security has the cycle view,
  # so that a toggle never opens an empty view.
  #
  # Acceptance criteria:
  # - A security bound to no chain, and a bound one with fewer than two
  #   confirmed halvings, have no toggle.
  # - A security with the view has the toggle, unpressed, and nothing of the
  #   cycles until it is pressed; pressing it shows the bar with „Timeline“
  #   pressed, „Top ↔ low“ on and the other lines off, the chain's health,
  #   the layer on the chart and the basis under it; pressing it again takes
  #   them away.
  test "the toggle stands only where the view exists, and opens and closes it", %{conn: conn} do
    for security <- [
          create_security!(name: "Plain Synthetic Fund"),
          synthetic_cycle_coin!(name: "One Halving Coin", halvings: 1)
        ] do
      refute conn |> open(chart_path(security)) |> has_element?("#toggle-cycles"), security.name
    end

    cycles = ["[data-role='cycle-bar']", "g.cycle-layer", "[data-role='cycle-basis']"]

    shown = fn view ->
      page = document(view)
      Enum.filter(cycles, &(Floki.find(page, &1) != []))
    end

    view = open(conn, chart_path(recent_coin!()))
    assert has_element?(view, "#toggle-cycles[aria-pressed='false']", "Cycles")
    assert shown.(view) == []

    press(view, "#toggle-cycles")
    assert has_element?(view, "#toggle-cycles[aria-pressed='true']")
    assert shown.(view) == cycles

    buttons =
      for button <- view |> document() |> Floki.find("[data-role='cycle-bar'] button"),
          do: {text(button), Floki.attribute(button, "aria-pressed")}

    assert buttons == [
             {"Timeline", ["true"]},
             {"Aligned", ["false"]},
             {"Top ↔ low", ["true"]},
             {"Top – top", ["false"]},
             {"Low – low", ["false"]}
           ]

    assert text(view, "[data-role='cycle-health']") ==
             "Halvings entered by hand · no chain source for Litecoin"

    press(view, "#toggle-cycles")
    assert shown.(view) == []
  end

  # User story (ADR-0060 §6, §11):
  # As the operator with cycles on,
  # I want each line switch to add or remove its own segments, and
  # „Aligned“ to replace the price chart,
  # so that I read one comparison at a time.
  #
  # Acceptance criteria:
  # - „Top ↔ low“ draws six segments, „Low – low“ two, „Top – top“ three;
  #   each switch changes its own alone.
  # - On the linear scale no price on the axis is below 0.
  # - „Aligned“ draws the four windows in place of the price chart; the line
  #   switches and the time axis' basis leave with it. „Timeline“ brings the
  #   chart back with the switches as they were.
  test "the bar's buttons change the lines, and „Aligned“ replaces the chart", %{conn: conn} do
    view = open_max(conn, synthetic_cycle_coin!())

    segments = fn ->
      view
      |> document()
      |> Floki.attribute("line.cycle-segment", "data-line")
      |> Enum.frequencies()
    end

    assert segments.() == %{"top_low" => 6}
    refute Enum.any?(texts(view, ".security-chart text.chart-axis-y"), &(&1 =~ ~r/^[-−]/u))

    press(view, "#cycle-line-low_low")
    assert segments.() == %{"top_low" => 6, "low_low" => 2}
    assert has_element?(view, "#cycle-line-low_low[aria-pressed='true']")

    press(view, "#cycle-line-top_low")
    assert segments.() == %{"low_low" => 2}
    press(view, "#cycle-line-top_top")
    assert segments.() == %{"low_low" => 2, "top_top" => 3}

    page = view |> press("#cycle-mode-aligned") |> document()
    assert length(Floki.find(page, "[data-role='cycle-aligned'] polyline")) == 4
    assert has_element?(view, "#cycle-mode-aligned[aria-pressed='true']")

    assert Floki.find(
             page,
             "polyline.quote-line, #cycle-line-top_low, [data-role='cycle-basis']"
           ) == []

    press(view, "#cycle-mode-timeline")
    refute has_element?(view, "[data-role='cycle-aligned']")
    assert segments.() == %{"low_low" => 2, "top_top" => 3}
  end

  # User story (ADR-0060 §3, §4, §12):
  # As the operator with cycles on,
  # I want the intervals and the bands under the chart to be the figures the
  # agent reads,
  # so that we speak about the same cycles.
  #
  # Acceptance criteria:
  # - One row per relation with the n the API answers.
  # - Each band and each of its parts with the window and the price range
  #   the API answers, each part with its time n and price n, without a
  #   price n where it borrows the price side; an absent part shows none.
  # - After the next low's parts the open window's low so far, by the date
  #   and the close the API answers.
  test "the tables under the chart carry the figures the API answers", %{conn: conn} do
    coin = synthetic_cycle_coin!()
    api = api_cycles(coin)
    page = conn |> open_max(coin) |> document()

    assert text(page, "[data-role='cycle-count']") =~ "3 complete, 0 partial, 1 open"

    intervals = Floki.find(page, "table[data-role='cycle-intervals'] tbody tr")

    assert Map.new(intervals, &{relation(&1), text(&1, "td[data-role='n']")}) ==
             Map.new(api["intervals"], fn {relation, %{"n" => n}} -> {relation, "n = #{n}"} end)

    assert length(intervals) == 6

    bands =
      for row <- Floki.find(page, "[data-role='cycle-bands'] tbody tr"),
          do:
            {relation(row), text(row, "td[data-role='window']"),
             text(row, "td[data-role='price']"),
             ~r/n = (\d+)/
             |> Regex.scan(text(row, "td[data-role='origin']"), capture: :all_but_first)
             |> List.flatten()}

    answered =
      Enum.flat_map(~w(next_low next_top), fn event ->
        answer = api["projection"][event]

        [
          {event, window(answer["band"]["window"]), price(answer["band"]["price"]), []}
          | for(
              part <- answer["parts"],
              do:
                {part["relation"], window(part["window"]), price(part["price"]),
                 part_counts(part)}
            )
        ] ++ low_so_far(answer["low_so_far"])
      end)

    assert bands == answered
    assert length(bands) == 8
  end

  defp low_so_far(nil), do: []

  defp low_so_far(%{"date" => date, "close" => close}),
    do: [
      {"low_so_far", Format.date(iso(date)), "#{close |> Decimal.new() |> Format.decimal(2)} USD",
       []}
    ]

  defp relation(row),
    do: hd(Floki.attribute(row, "data-row") ++ Floki.attribute(row, "data-relation"))

  defp part_counts(part) do
    cond do
      part["reason"] -> []
      part["price_from"] -> [to_string(part["n_time"])]
      true -> [to_string(part["n_time"]), to_string(part["n_price"])]
    end
  end

  defp window(nil), do: ""

  defp window(%{"from" => from, "to" => to}),
    do: "#{Format.date(iso(from))} – #{Format.date(iso(to))}"

  defp price(nil), do: ""

  defp price(%{"from" => from, "to" => to}) do
    [from, to] = Enum.map([from, to], &(&1 |> Decimal.new() |> Format.decimal(2)))
    "#{from} – #{to} USD"
  end

  # User story (ADR-0060 §11, the privacy mode):
  # As the operator showing the chart to someone,
  # I want the cycles drawn without a price in the privacy mode,
  # so that a top's close or a band's price never reaches the screen,
  # while the percent axis, the dates and the counts stay.
  #
  # Acceptance criteria:
  # - The axis is in percent.
  # - A top's label names its month, no close; the band's label the band,
  #   its dates and its state, no price; nor does a marker's title give one.
  # - The disclosure hides its prices as every amount; „Ausgerichtet“ keeps
  #   its index axis, which is no amount.
  # - The German page says „Zyklen“, „Zeitachse“, „Top ↔ Tief“.
  test "the privacy mode draws the cycles without a price", %{conn: conn} do
    coin = synthetic_cycle_coin!()

    view =
      conn |> german() |> put_preference_cookie("portfolixir_privacy", "on") |> open_max(coin)

    page = document(view)

    assert text(page, "#toggle-cycles") == "Zyklen"
    assert text(page, "#cycle-mode-timeline") == "Zeitachse"
    assert text(page, "#cycle-line-top_low") == "Top ↔ Tief"

    axis = texts(page, ".chart-axis-y")
    assert length(axis) > 1
    assert Enum.reject(axis, &(&1 =~ "%")) == []

    assert text(page, "text.cycle-label[data-date='2019-10-01']") ==
             "10.2019 verankert · vorläufig"

    assert text(page, "text.cycle-label[data-event='next_low']") ==
             "Tief-Band 29.12.2019 – 31.12.2020 beide Wege läuft"

    refute page |> Floki.find("g.cycle-layer") |> text() =~ "USD"

    prices = Floki.find(page, "[data-role='cycle-bands'] td[data-role='price']")
    assert length(Floki.find(prices, ".pf-mask")) == 7
    assert text(page, "tr[data-row='next_low'] td[data-role='agree']") == "beide Wege"
    refute text(page, "[data-role='cycle-bands']") =~ "USD"

    press(view, "#cycle-mode-aligned")
    assert "×1" in texts(view, "[data-role='cycle-aligned'] .chart-axis-y")
  end

  # ADR-0060 §11: from three months before the last confirmed halving to
  # four months after the later end of the two bands, read from the API.
  defp cycle_axis(api) do
    last_halving = api["halvings"] |> Enum.filter(& &1["confirmed"]) |> List.last()

    band_end =
      ~w(next_low next_top)
      |> Enum.map(&iso(api["projection"][&1]["band"]["window"]["to"]))
      |> Enum.max(Date)

    [
      last_halving["date"] |> iso() |> Date.shift(month: -3) |> Format.date(),
      band_end |> Date.shift(month: 4) |> Format.date()
    ]
  end

  # User story (ADR-0060 §11):
  # As the operator with cycles on,
  # I want a range „Cycle“ that runs from shortly before the last halving to
  # past the later of the two bands, on the logarithmic scale,
  # so that the bands, which lie mostly in the future, are large enough to
  # read, and the axis right of today holds only the halving window and the
  # bands.
  #
  # Acceptance criteria:
  # - „Cycle“ stands beside 1M to Max only while cycles are on; a pushed one
  #   with cycles off changes nothing.
  # - Chosen, the axis runs from three months before the last confirmed
  #   halving to four months after the later band's end, and the
  #   logarithmic scale is on; the basis' ⓘ then starts with the range.
  # - Right of today: both bands at the API's dates, the next halving's
  #   window, a „today“ line; the price line ends at the last close.
  # - Cycles off while „Cycle“ is chosen: the button goes and the chart
  #   returns to the default range, which ends at the last close.
  test "the range „Cycle“ reaches past today to the later band's end", %{conn: conn} do
    coin = recent_coin!(next_window_days: 25)
    api = api_cycles(coin)
    today = Clock.today()
    last_close = Date.add(today, -30)
    basis = &text(&1, "[data-role='cycle-basis'] p[role=tooltip]")

    view = open(conn, chart_path(coin))
    default_axis = axis_dates(view)
    assert List.last(default_axis) == Format.date(last_close)

    render_click(view, "set_detail_range", %{"range" => "CYCLE"})
    assert axis_dates(view) == default_axis
    refute has_element?(view, @cycle_range)

    press(view, "#toggle-cycles")
    assert has_element?(view, "#toggle-log[aria-pressed='false']")
    refute basis.(view) =~ "Range"

    page = view |> press(@cycle_range) |> document()
    assert texts(page, "[phx-click='set_detail_range'].is-active") == ["Cycle"]
    assert texts(page, "text.chart-axis-x") == cycle_axis(api)
    assert Floki.attribute(page, "#toggle-log", "aria-pressed") == ["true"]
    assert basis.(page) =~ ~r/^Range „Cycle“: /

    for event <- ~w(next_low next_top) do
      %{"from" => from, "to" => to} = api["projection"][event]["band"]["window"]
      band = Floki.find(page, "rect.cycle-band[data-event='#{event}']")
      assert Floki.attribute(band, "data-from") == [from], event
      assert Floki.attribute(band, "data-to") == [to], event
      assert Date.after?(iso(to), today), event
    end

    %{"date" => from, "date_end" => to} = api["next_halving"]
    assert Floki.attribute(page, "line.cycle-halving.is-estimate", "data-date") == [from]
    assert Floki.attribute(page, "rect.cycle-halving-window", "data-date") == [from]
    assert Floki.attribute(page, "rect.cycle-halving-window", "data-to") == [to]

    assert Floki.attribute(page, "line.cycle-today", "data-date") == [Date.to_iso8601(today)]
    assert text(page, "text.cycle-label--today") == "today"

    [payload] = Floki.find(page, "#detail-tab-panel-chart script[type='application/json']")
    points = payload |> Floki.text(js: true) |> Jason.decode!() |> Map.fetch!("points")
    assert points |> List.last() |> hd() == Date.to_iso8601(last_close)

    page = view |> press("#toggle-cycles") |> document()
    assert Floki.find(page, @cycle_range <> ", line.cycle-today") == []
    assert texts(page, "text.chart-axis-x") == default_axis
  end

  # User story (ADR-0060 §11):
  # As the operator handed a link, or reloading the page,
  # I want the address to carry „Cycles“,
  # so that the chart opens with cycles on, and a link from the dashboard
  # opens it on the range „Cycle“ in one click.
  #
  # Acceptance criteria:
  # - `?tab=chart&cycles=1` opens with the toggle pressed, „Cycle“ chosen
  #   and the logarithmic scale on.
  # - Pressing the toggle puts `cycles=1` in the address, pressing it again
  #   takes it out; the range the operator chose stays.
  # - On a security without the view, `cycles=1` shows no toggle, no bar and
  #   the default range.
  test "the address carries „Cycles“ and opens the range „Cycle“", %{conn: conn} do
    coin = recent_coin!()
    active = &texts(&1, "[phx-click='set_detail_range'].is-active")

    page = conn |> open(chart_path(coin) <> "&cycles=1") |> document()
    assert Floki.attribute(page, "#toggle-cycles", "aria-pressed") == ["true"]
    assert Floki.attribute(page, "#toggle-log", "aria-pressed") == ["true"]
    assert length(Floki.find(page, "[data-role='cycle-bar']")) == 1
    assert active.(page) == ["Cycle"]
    assert texts(page, "text.chart-axis-x") == coin |> api_cycles() |> cycle_axis()

    view = open_max(conn, coin)
    assert_patch(view, "/securities/#{coin.id}?cycles=1&tab=chart")
    assert has_element?(view, "#toggle-cycles[aria-pressed='true']")
    assert active.(view) == ["Max"]

    press(view, "#toggle-cycles")
    assert_patch(view, "/securities/#{coin.id}?tab=chart")
    assert has_element?(view, "#toggle-cycles[aria-pressed='false']")
    assert active.(view) == ["Max"]

    plain = create_security!(name: "Plain Synthetic Fund")
    page = conn |> open(chart_path(plain) <> "&cycles=1") |> document()

    assert Floki.find(page, "#toggle-cycles, [data-role='cycle-bar'], " <> @cycle_range) == []
    assert active.(page) == ["1Y"]
  end
end
