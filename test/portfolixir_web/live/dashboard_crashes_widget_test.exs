defmodule PortfolixirWeb.DashboardCrashesWidgetTest do
  # The widget „Crashes im Vergleich“ on a dashboard, its figures compared
  # with the crash routes' answers for the same window and universe. The order
  # of its windows, their days to recover and a tile with one window or none
  # are test/portfolixir_web/dashboard/widgets/crashes_test.exs.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest
  import Portfolixir.CrashFixtures, only: [crash_world!: 0, manual_window!: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      open: 2,
      settle: 1,
      signed_percent: 1,
      text: 2,
      texts: 2
    ]

  alias PortfolixirWeb.Format

  @tile "#dashboard-crashes "

  defp open_tile(conn),
    do: open(conn, "/dashboards/#{dashboard!("Crashes", stacked([{"crashes", "L"}])).id}")

  # The losers' first entry and the benchmark's return over a window, as the
  # rankings route answers them.
  defp ranking(key, universe) do
    api_data(
      "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings" <>
        "?list=losers&universe=#{universe}&limit=1"
    )
  end

  # User story (Sprint 38 C2; board 03 „Crashes im Vergleich“ L):
  # As the operator reading „Crashes im Vergleich“ on the dashboard,
  # I want the benchmark's fall in the newest window as the tile's figure, the
  # number of windows, the lowest in my depot and how many recovered beside
  # it, and a row per window with its lowest security, over my depot or the
  # catalogue,
  # so that the widget and the Risk tab compare the same prices.
  #
  # Acceptance criteria:
  # - Per window the benchmark's return is the losers' list's
  #   reference.return and the lowest its first entry, of GET
  #   /api/v1/crashes/:key/rankings over universe=held for „Im Depot“ and
  #   universe=catalogue for „Katalog“; the column's head and the companion
  #   say which; the info names the currency the route states, EUR.
  # - The figure and its companion are the newest window's, the running one;
  #   its line names the benchmark and „since <start>, running“.
  # - „Windows“ counts every window GET /api/v1/crashes answers, „Recovered“
  #   the detected ones: one stored by hand carries no recovery.
  # - The foot leads nowhere else; „Enlarge“ opens the full size in place.
  test "every figure is the crash routes', over the depot and over the catalogue", %{conn: conn} do
    %{keys: keys} = crash_world!()
    manual = manual_window!("Synthetic Manual Leg", -700, -600)

    listed = api_data("/api/v1/crashes")
    assert {length(listed["detected"]), length(listed["manual"])} == {3, 1}

    view = open_tile(conn)

    for {universe, label, dip_lowest} <- [
          {"held", "Lowest in the depot", "Synthetic Holding"},
          {"catalogue", "Lowest in the catalogue", "Synthetic Outsider"}
        ] do
      view |> element(@tile <> "[data-universe='#{universe}']") |> render_click()
      drawn = view |> settle() |> document()

      assert attribute(drawn, @tile <> "[data-universe][aria-pressed='true']", "data-universe") ==
               universe

      rows =
        for row <- Floki.find(drawn, @tile <> "[data-role='crash-window']") do
          {row |> Floki.attribute("data-key") |> hd(),
           for(part <- ~w(benchmark lowest), do: text(row, "[data-role='crash-#{part}']"))}
        end

      expected =
        for key <- [keys.running, keys.dip, keys.old, manual] do
          %{"reference" => reference, "entries" => [lowest]} = answer = ranking(key, universe)
          assert answer["computation_basis"]["currency"] == "EUR"
          assert text(drawn, @tile <> "[data-role='section-info']") =~ "; each in EUR,"

          {key,
           [
             signed_percent(reference["return"]),
             "#{lowest["security"]["name"]} #{signed_percent(lowest["return"])}"
           ]}
        end

      assert {universe, rows} == {universe, expected}

      assert drawn
             |> texts(@tile <> "[data-role='crash-lowest'] [data-name-slot]")
             |> Enum.at(1) == dip_lowest

      assert label in texts(drawn, @tile <> "[data-role='crashes-table'] thead th")

      %{"reference" => reference, "entries" => [lowest]} = ranking(keys.running, universe)
      figure = @tile <> "[data-role='crashes-newest'] .widget-figure__value"
      assert text(drawn, figure) == signed_percent(reference["return"])
      assert "is-negative" in classes(drawn, figure)

      companions =
        for part <- ~w(count lowest recovered),
            do: text(drawn, @tile <> "[data-role='crashes-#{part}']")

      assert companions == [
               "Windows 4",
               "#{label} #{signed_percent(lowest["return"])}",
               "Recovered 2 of 3"
             ]
    end

    assert text(view, @tile <> "[data-slot='line']") ==
             "Synthetic Crash Index · unnamed · since #{Format.date(day(-35))}, running"

    refute has_element?(view, @tile <> "[data-form='compact']")
    refute has_element?(view, @tile <> ".widget__foot a")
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
    deposit!(base_world(), "1000", day(-30))
    view = open_tile(conn)

    assert text(view, @tile <> "[data-role='crashes-empty']") ==
             "No crash benchmark chosen: the windows are detected on its closes."

    refute has_element?(view, @tile <> "[data-role='crashes-table']")

    # The footer names no benchmark it does not have (found on the review
    # seed's screenshot: a footer reading "false" while the read ran).
    refute has_element?(view, @tile <> "[data-role='widget-scope']", "false")
  end
end
