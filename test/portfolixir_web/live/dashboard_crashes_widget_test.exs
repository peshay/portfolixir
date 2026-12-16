defmodule PortfolixirWeb.DashboardCrashesWidgetTest do
  # Sprint 31 D4 (FR-60; ADR-0062 §12; ADR-0058; plan D-1 exit criterion
  # 1; planning board ux-design-2026-11-21-sprint31/01 ①, idea board
  # ux-design-2026-11-21-idea-i56/03): the widget „Crashes im Vergleich“
  # on the template (M), every figure it draws compared with the crash
  # routes' answers for the same window and universe, „Im Depot“ and
  # „Katalog“. Every name and figure is synthetic.
  #
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (risk_crashes_live_test.exs says why). It
  # reads the template, so it stores no dashboard.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Settings
  alias PortfolixirWeb.Format

  defp day(offset), do: Date.add(Portfolixir.Clock.today(), offset)

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp percent(nil), do: "—"
  # One percent format across the dashboard, as the other widgets write it
  # (Sprint 31 closing act, DS5).
  defp percent(value), do: Format.signed_percent(Decimal.new(value)) <> "%"

  # The index falls three times; one held security and one only in the
  # catalogue fall with it, by different amounts.
  defp crash_world! do
    world = base_world()
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {~D[2022-01-03], "120"},
      {~D[2022-10-12], "90"},
      {~D[2023-06-01], "125"},
      {day(-60), "130"},
      {day(-40), "110"},
      {day(-20), "131"},
      {day(-5), "115"},
      {day(-1), "118"}
    ])

    held = create_security!(name: "Synthetic Holding", ticker: "SHD")

    put_quotes!(held, [
      {~D[2022-01-03], "50"},
      {~D[2022-10-12], "35"},
      {day(-60), "60"},
      {day(-40), "51"},
      {day(-20), "58"},
      {day(-5), "50"}
    ])

    outsider = create_security!(name: "Synthetic Outsider", ticker: "SOU")

    put_quotes!(outsider, [
      {~D[2022-01-03], "10"},
      {~D[2022-10-12], "6"},
      {day(-60), "12"},
      {day(-40), "9"},
      {day(-20), "11"},
      {day(-5), "10"}
    ])

    deposit!(world, "10000", ~D[2021-05-04])
    buy!(world, held, quantity: "10", price: "45", date: ~D[2021-05-04])
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)
    Map.put(world, :index, index)
  end

  defp rows(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("#dashboard-crashes [data-form='wide'] [data-role='crash-window']")
  end

  defp assert_matches_route(rows, universe) do
    windows = api("/api/v1/crashes")
    keys = Enum.map(rows, &hd(Floki.attribute(&1, "data-key")))

    newest_first =
      (windows["detected"] ++ windows["manual"])
      |> Enum.sort_by(& &1["start"], :desc)
      |> Enum.map(& &1["key"])
      |> Enum.take(4)

    assert keys == newest_first

    for row <- rows do
      key = hd(Floki.attribute(row, "data-key"))

      ranking =
        api(
          "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings?list=losers&universe=#{universe}&limit=1"
        )

      assert text(Floki.find(row, "[data-role='crash-benchmark']")) ==
               percent(ranking["reference"]["return"])

      case ranking["entries"] do
        [lowest] ->
          assert text(Floki.find(row, "[data-role='crash-lowest'] [data-name-slot]")) ==
                   lowest["security"]["name"]

          assert text(Floki.find(row, "[data-role='crash-lowest-return']")) ==
                   percent(lowest["return"])

        [] ->
          assert text(Floki.find(row, "[data-role='crash-lowest']")) == "—"
      end
    end
  end

  # User story:
  # As the operator reading „Crashes im Vergleich“ on the dashboard,
  # I want each window's benchmark return and the lowest return of my
  # depot, or of the catalogue, to be what the crash routes answer,
  # so that the widget and the Risk tab compare the same prices.
  #
  # Acceptance criteria:
  # - The rows are GET /api/v1/crashes' windows, newest first, four at L
  #   (Sprint 38 C2; board 03).
  # - Per window, the benchmark's return is the losers' list's
  #   reference.return and the lowest entry its first entry, over
  #   universe=held for „Im Depot“ and universe=catalogue for „Katalog“.
  # - The compact rows carry the same windows and benchmark returns, and
  #   name the lowest entry as the wide column does („Tiefstes im Depot:
  #   ‹Name› −3,1 %“).
  # - Each percentage is written as the other widgets write it („−3,1%“)
  #   and never breaks across lines (the width walk measures the break).
  # - „Alle Fenster →“ opens the Risk tab.
  test "„Crashes im Vergleich“ draws the crash routes' answers", %{conn: conn} do
    crash_world!()
    {:ok, view, _html} = live(conn, "/")
    render_async(view)

    rows = rows(view)
    assert length(rows) == 3
    assert_matches_route(rows, "held")

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crash-lowest'] [data-name-slot]",
             "Synthetic Holding"
           )

    refute has_element?(
             view,
             "#dashboard-crashes [data-role='crash-lowest'] [data-name-slot]",
             "Synthetic Outsider"
           )

    # The one form names what its second figure is in its column's head
    # (Sprint 31 UAT, finding 3: „Depot −3,1 %“ read as the depot's own
    # return), at every width since Sprint 39 W1, which drew the compact
    # form's sentence in its place under 720 px.
    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crashes-table'] thead th",
             "Lowest in the depot"
           )

    view |> element("#dashboard-crashes [data-universe='catalogue']") |> render_click()
    render_async(view)

    assert has_element?(
             view,
             "#dashboard-crashes [data-universe='catalogue'][aria-pressed='true']"
           )

    assert_matches_route(rows(view), "catalogue")

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crash-lowest'] [data-name-slot]",
             "Synthetic Outsider"
           )

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crashes-table'] thead th",
             "Lowest in the catalogue"
           )

    # Sprint 39 W1: the size is one content at every width, so the L draws
    # its table alone; no compact list repeats its windows under 720 px.
    refute has_element?(view, "#dashboard-crashes [data-form='compact']")

    # Sprint 41 F4: the foot leads nowhere else; „Vergrößern“ opens its
    # full size in place (dashboard_full_size_test.exs).
    refute has_element?(view, "#dashboard-crashes .widget__foot a")
    assert has_element?(view, "#widget-full-open-crashes")
  end

  # User story:
  # As the operator who has chosen no crash benchmark,
  # I want the widget to say why it has no windows,
  # so that its frame is never empty without a word.
  #
  # Acceptance criteria:
  # - Without a crash benchmark the widget draws its frame and one quiet
  #   line, no table, and no word for a benchmark in its footer.
  test "without a crash benchmark the widget says so", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Synthetic Plain", ticker: "SPL")
    deposit!(world, "1000", day(-30))
    buy!(world, security, quantity: "1", price: "100", date: day(-20))

    {:ok, view, _html} = live(conn, "/")
    render_async(view)

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crashes-empty']",
             "No crash benchmark"
           )

    refute has_element?(view, "#dashboard-crashes [data-role='crashes-table']")

    # The footer names no benchmark it does not have (found on the review
    # seed's screenshot: a footer reading "false" while the read ran).
    refute has_element?(view, "#dashboard-crashes [data-role='widget-scope']", "false")
  end

  defp doc(view), do: view |> render() |> Floki.parse_document!()

  defp tile(view, selector), do: view |> doc() |> Floki.find("#dashboard-crashes " <> selector)

  # User story (Sprint 38 C2; board 03 „Crashes im Vergleich“ L; ADR-0062's
  # amendment of 2026-12-08, point 2):
  # As the operator reading „Crashes im Vergleich“ at L,
  # I want the benchmark's fall in the newest window as the tile's figure,
  # the benchmark and that window on its line, the number of windows, the
  # lowest in my depot and how many recovered beside it, and a table whose
  # rows each name their window and their lowest security on one line,
  # so that I read the last fall at a glance and compare it with the ones
  # before, every figure the crash routes' own.
  #
  # Acceptance criteria:
  # - The figure is the first row's benchmark return, the newest window's
  #   (the running one), which is the losers' list's reference.return of
  #   GET /api/v1/crashes/:key/rankings for that window, coloured by its
  #   sign.
  # - The line names the benchmark, the window (or „unnamed“) and its
  #   dates, „since <start>, running“ for the running one.
  # - The companions: „Windows“, the number of windows GET /api/v1/crashes
  #   answers; „Lowest in the depot“, the newest window's lowest return,
  #   the list's first entry; „Recovered“, „<n> of <m>“, the detected
  #   windows with a recovered_on among the detected ones: a manual window
  #   carries no recovery, so it counts in „Windows“ only. „Katalog“ names
  #   the catalogue's.
  # - Each row's window and lowest security stand in a name slot of their
  #   own, the dates and the figure in a second part under them.
  test "„Crashes im Vergleich“ L: the newest window's fall as the figure, its companions, a two-line table",
       %{conn: conn} do
    crash_world!()

    {:ok, _manual} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        name: "Synthetic Manual Leg",
        start: ~D[2022-01-03],
        trough: ~D[2022-10-12]
      })

    {:ok, view, _html} = live(conn, "/")
    render_async(view)

    windows = api("/api/v1/crashes")
    listed = windows["detected"] ++ windows["manual"]
    assert [_manual] = windows["manual"]
    running = Enum.find(windows["detected"], & &1["provisional"])

    ranking =
      api(
        "/api/v1/crashes/#{URI.encode_www_form(running["key"])}/rankings?list=losers&universe=held&limit=1"
      )

    [first_row | _] = rows(view)
    assert hd(Floki.attribute(first_row, "data-key")) == running["key"]

    figure = tile(view, "[data-role='crashes-newest'] .widget-figure__value")
    assert text(figure) == percent(ranking["reference"]["return"])
    assert text(figure) == text(Floki.find(first_row, "[data-role='crash-benchmark']"))
    assert "is-negative" in (figure |> Floki.attribute("class") |> hd() |> String.split())

    line = text(tile(view, "[data-slot='line']"))
    assert line =~ "Synthetic Crash Index"
    assert line =~ "unnamed"
    assert line =~ "since #{Format.date(Date.from_iso8601!(running["start"]))}, running"

    assert text(tile(view, "[data-role='crashes-count'] dd")) == Integer.to_string(length(listed))

    [lowest] = ranking["entries"]
    assert text(tile(view, "[data-role='crashes-lowest'] dt")) == "Lowest in the depot"
    assert text(tile(view, "[data-role='crashes-lowest'] dd")) == percent(lowest["return"])

    detected = windows["detected"]
    recovered = Enum.count(detected, &is_binary(&1["recovered_on"]))

    assert text(tile(view, "[data-role='crashes-recovered'] dd")) ==
             "#{recovered} of #{length(detected)}"

    for row <- rows(view) do
      assert [_name] = Floki.find(row, "th [data-name-slot]")
      assert [_dates] = Floki.find(row, "th .widget-crash-table__dates")
      assert [_lowest] = Floki.find(row, "[data-role='crash-lowest'] [data-name-slot]")
    end

    view |> element("#dashboard-crashes [data-universe='catalogue']") |> render_click()
    render_async(view)

    catalogue =
      api(
        "/api/v1/crashes/#{URI.encode_www_form(running["key"])}/rankings?list=losers&universe=catalogue&limit=1"
      )

    [lowest] = catalogue["entries"]
    assert text(tile(view, "[data-role='crashes-lowest'] dt")) == "Lowest in the catalogue"
    assert text(tile(view, "[data-role='crashes-lowest'] dd")) == percent(lowest["return"])
  end

  # User story (Sprint 38 C2; board 03):
  # As the operator whose benchmark fell once,
  # I want the tile to show that one window as its figure and its one row,
  # so that one fall reads as whole as four.
  #
  # Acceptance criteria:
  # - One recovered window: the figure is its benchmark return, the line
  #   names it with its dates, „Windows“ 1, „Recovered“ „1 of 1“, one row.
  test "„Crashes im Vergleich“ L with one window", %{conn: conn} do
    world = base_world()
    index = create_security!(name: "Synthetic Single Fall Index", ticker: "SSF")

    put_quotes!(index, [
      {day(-100), "100"},
      {day(-80), "84"},
      {day(-60), "101"},
      {day(-1), "103"}
    ])

    held = create_security!(name: "Synthetic Single Holding", ticker: "SSH")
    put_quotes!(held, [{day(-100), "20"}, {day(-80), "15"}, {day(-1), "21"}])
    deposit!(world, "1000", day(-120))
    buy!(world, held, quantity: "5", price: "20", date: day(-110))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    {:ok, view, _html} = live(conn, "/")
    render_async(view)

    [window] = api("/api/v1/crashes")["detected"]

    ranking =
      api(
        "/api/v1/crashes/#{URI.encode_www_form(window["key"])}/rankings?list=losers&universe=held&limit=1"
      )

    assert [row] = rows(view)
    assert hd(Floki.attribute(row, "data-key")) == window["key"]

    assert text(tile(view, "[data-role='crashes-newest'] .widget-figure__value")) ==
             percent(ranking["reference"]["return"])

    line = text(tile(view, "[data-slot='line']"))
    assert line =~ "Synthetic Single Fall Index"
    assert line =~ Format.date(Date.from_iso8601!(window["start"]))
    assert text(tile(view, "[data-role='crashes-count'] dd")) == "1"
    assert text(tile(view, "[data-role='crashes-recovered'] dd")) == "1 of 1"
  end

  # User story (Sprint 38 C2; board 03):
  # As the operator whose benchmark never fell by a tenth,
  # I want the tile to say there is no window,
  # so that an empty tile is never read as a missing figure.
  #
  # Acceptance criteria:
  # - A benchmark without a window: one quiet line, no figure, no
  #   companions and no table; the footer names the benchmark.
  test "„Crashes im Vergleich“ L without a window says so", %{conn: conn} do
    world = base_world()
    index = create_security!(name: "Synthetic Calm Index", ticker: "SCA")
    put_quotes!(index, [{day(-100), "100"}, {day(-50), "95"}, {day(-1), "104"}])
    deposit!(world, "1000", day(-120))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    {:ok, view, _html} = live(conn, "/")
    render_async(view)

    assert api("/api/v1/crashes")["detected"] == []

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='crashes-empty']",
             "No crash window"
           )

    assert tile(view, "[data-role='crashes-newest']") == []
    assert tile(view, "[data-slot='companions']") == []
    refute has_element?(view, "#dashboard-crashes [data-role='crashes-table']")

    assert has_element?(
             view,
             "#dashboard-crashes [data-role='widget-scope']",
             "Synthetic Calm Index"
           )
  end
end
