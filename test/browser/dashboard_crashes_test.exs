defmodule PortfolixirWeb.Browser.DashboardCrashesTest do
  # „Crashes im Vergleich“ L (Sprint 38 C2; board 03 of
  # `ux-design-2026-12-08-sprint38/`; board 01 found its names broken into
  # three and four lines), its table in a real browser. LiveViewTest
  # renders the server's markup and lays nothing out, so the rows' lines
  # are measured here: the test boots the endpoint on a free loopback
  # port, seeds a synthetic crash world of five windows with long names, a
  # dashboard with the tile at L beside the crash chart, and drives
  # Chromium through `dashboard_crashes.js`. The figures against the crash
  # routes: test/portfolixir_web/live/dashboard_crashes_widget_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30); a module that runs alone
  # (async: false) may choose the crash benchmark too.
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards
  alias Portfolixir.Settings

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_crashes.js", __DIR__)

  defp day(offset), do: Date.add(Clock.today(), offset)

  setup do
    server =
      PortfolixirWeb.TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)

    # Invented names and figures: an index that fell four times — three
    # recovered, the last running — and a manual window, so the table has
    # one more window than its four rows; each window named long, and the
    # held securities named as long as a fund's legal name.
    world = base_world()
    deposit!(world, "10000", day(-900))
    index = create_security!(name: "Synthetic World Equity Crash Index", ticker: "SWC")

    put_quotes!(index, [
      {day(-880), "100"},
      {day(-850), "85"},
      {day(-800), "101"},
      {day(-600), "110"},
      {day(-560), "92"},
      {day(-500), "112"},
      {day(-300), "120"},
      {day(-270), "104"},
      {day(-200), "121"},
      {day(-60), "130"},
      {day(-30), "112"},
      {day(-1), "115"}
    ])

    long =
      for {name, ticker, closes} <- [
            {"Synthetic Global Equity Accumulating Index Fund Class A", "SGE",
             [40, 30, 41, 44, 33, 45, 48, 39, 49, 52, 41, 43]},
            {"Synthetic Northern Timber and Paper Holdings Registered Shares", "SNT",
             [20, 17, 21, 22, 18, 23, 24, 21, 25, 26, 22, 23]}
          ] do
        security = create_security!(name: name, ticker: ticker)

        put_quotes!(
          security,
          Enum.zip(
            [-880, -850, -800, -600, -560, -500, -300, -270, -200, -60, -30, -1],
            closes
          )
          |> Enum.map(fn {offset, close} -> {day(offset), Integer.to_string(close)} end)
        )

        buy!(world, security, quantity: "10", price: "40", date: day(-890))
        security
      end

    true = length(long) == 2
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    for {start, name} <- [
          {-880, "Synthetic early spring pullback of the long name"},
          {-600, "Synthetic rate shock of the second year"},
          {-300, "Synthetic autumn dip with a long name"}
        ] do
      {:ok, _} =
        Crashes.name_window(Actor.owner_ui(), "d:#{index.id}:#{day(start)}", %{"name" => name})
    end

    {:ok, _} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic manual fall marked by hand",
        "start" => day(-150),
        "trough" => day(-140)
      })

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Crashes L",
        "layout" => [
          %{"kind" => "crashes", "size" => "L", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "crash_chart", "size" => "L", "col" => 7, "row" => 1, "settings" => %{}}
        ]
      })

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", path: "/dashboards/#{dashboard.id}"}
  end

  defp run!(args) do
    {output, status} = System.cmd("node", [@script, Jason.encode!(args)], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> Jason.decode!()
  end

  # User story (Sprint 38 C2; board 03 „Crashes im Vergleich“ L; board 01,
  # finding 7):
  # As the operator comparing the last falls at L,
  # I want each row to name its window and its lowest security on one
  # line each, with the dates and the figure on a second,
  # so that four windows fit the tile and none is broken into three or
  # four lines.
  #
  # Acceptance criteria:
  # - At 1200 x 900 (the L 462 px wide), 834 x 1112 and 760 x 580, in Inter
  #   and in DejaVu Sans, and in a body 288 px wide: no name cell (the
  #   window's, the lowest security's) is taller than two lines.
  # - The table draws four rows, each whole inside the tile's body; in a
  #   body 40 px shorter (a neighbour's taller companions), the fourth is
  #   left out whole and three stand whole.
  test "„Crashes im Vergleich“ L: two lines a row, four rows whole", %{
    base_url: base_url,
    path: path
  } do
    result = run!(%{base_url: base_url, path: path, mode: "walk"})

    assert result["ok"] == true,
           (result["error"] || "") <> "\nmeasured: " <> inspect(result["measured"])
  end

  # The walk's own check (the story workflow's fifth rule): a window's name
  # let wrap into three lines or more is named.
  test "the walk names a name cell three lines tall", %{base_url: base_url, path: path} do
    result = run!(%{base_url: base_url, path: path, mode: "attack"})
    assert result["ok"] == true, inspect(result)
    assert [_ | _] = result["caught"], inspect(result)

    assert Enum.all?(result["caught"], &(&1 =~ ~r/window cell .* stands on [3-9] lines/)),
           inspect(result)
  end
end
