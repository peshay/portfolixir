defmodule PortfolixirWeb.Browser.DashboardCrashChartTest do
  # The widget „Dips und Crashes“ in a real browser (Sprint 46 C2; board
  # ux-design-2027-01-01-sprint46/01 ⑥). LiveViewTest renders the server's
  # markup and lays nothing out, so what the stylesheet decides is measured
  # here: how many falls a tile of a fixed height lists, where the chosen
  # fall's name stands over the plot, how long the bars are, and that „Namen
  # geben“ arrives in the field it promises. The test boots the endpoint on a
  # free loopback port, seeds the synthetic falls and drives Chromium through
  # `dashboard_crash_chart.js`. What the entries say against the crash route:
  # test/portfolixir_web/dashboard/widgets/crash_chart_test.exs.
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

  import Portfolixir.CrashFixtures, only: [falls_world!: 0, manual_window!: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_crash_chart.js", __DIR__)
  @long "Synthetic fall with a name of seventy characters, which no tile has in"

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

    deposit!(base_world(), "1000", day(-1600))
    %{keys: keys} = falls_world!()
    # Newer than the falls with a recovery, so a fixed tile lists it too.
    manual_window!(@long, -300, -200)
    period = %{"period" => "max"}

    dashboard =
      dashboard!("Rückgänge", [
        item("crash_chart", "row", 1, 1, period),
        item("crash_chart", "XL", 1, 2, period),
        item("crash_chart", "L", 1, 6, period),
        item("crash_chart", "L", 7, 6, period)
      ])

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{
      base_url: "http://localhost:#{port}",
      path: "/dashboards/#{dashboard.id}",
      unnamed: keys.last,
      oldest: keys.first
    }
  end

  # User story (Sprint 46 C2; ADR-0062's third amendment of 2027-01-01, points 6
  # and 7):
  # As the operator reading the falls on a phone, a tablet and a desk,
  # I want as many of them as my tile holds, whole, the others counted, and the
  # one I press named on the chart,
  # so that no fall is half a fall and none is missing without a word.
  #
  # Acceptance criteria, at windows of 390, 951, 1200 and 1468 px, in Inter and
  # in DejaVu Sans:
  # - „Zeile“ draws the newest five and the others once its button says so; they
  #   stay when a fall is pressed.
  # - L and XL draw at least one, each whole inside the tile, and their link
  #   counts exactly those they leave out; on the grid the plot keeps 100 px and
  #   has no room left for one more.
  # - The days of the falls stand under each other, and a bar's two parts
  #   together are as long as its days on the longest fall's scale.
  # - The chosen fall's name stands over its wash and inside the plot, above it,
  #   at 12 px or more, for the newest and for the oldest; its wash is the
  #   strongest, a dip's the palest.
  # - „Namen geben“ opens the page Risk with the cursor in the name's field,
  #   inside the window.
  # - On the phone every control under the title is 44 px high for a thumb.
  test "a tile lists the falls it has room for and marks the one pressed", context do
    arguments = Map.take(context, [:base_url, :path, :unnamed, :oldest])

    {output, status} =
      System.cmd("node", [@script, Jason.encode!(arguments)], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result == %{"ok" => true}, output
  end
end
