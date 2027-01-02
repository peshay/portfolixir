defmodule PortfolixirWeb.Browser.DashboardCycleTest do
  # The widget „Bitcoin-Zyklus“ in a real browser (Sprint 46 C3 and C4; board
  # ux-design-2027-01-01-sprint46/01 ⑨). LiveViewTest renders the server's
  # markup and lays nothing out, so what the stylesheet decides is measured
  # here: how large the chart is, and how the bands' table stands. The test
  # boots the endpoint on a free loopback port, seeds the synthetic coin of
  # `Portfolixir.CycleFixtures` and drives Chromium through
  # `dashboard_cycle.js`. What the tile says against the cycles route:
  # test/portfolixir_web/live/dashboard_cycle_widget_test.exs.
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
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Portfolixir.CycleFixtures, only: [recent_shift: 2, synthetic_cycle_coin!: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]

  alias Portfolixir.Clock

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_cycle.js", __DIR__)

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

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}"}
  end

  # User story (Sprint 46 C3 and C4; ADR-0062's third amendment of 2027-01-01,
  # points 6 and 7):
  # As the operator who wants to read the cycle on its chart,
  # I want the chart as wide as the widget and high enough, and the bands' table
  # whole under it, on a phone as on a desk,
  # so that I see where the course stands between the bands.
  #
  # Acceptance criteria, at windows of 390, 951, 1200 and 1468 px, in Inter and
  # in DejaVu Sans:
  # - The chart of „Zeile“ spans the tile and is at least 400 px high on a tile
  #   of 1200 px, 230 px on one of 683 px and 200 px on a phone.
  # - The bands' table stays inside the tile, its figures at their column's right
  #   edge; where its columns have no room a band is a column, each figure on its
  #   head's line.
  # - L and XL draw the key figures, the chart, both bands and at XL the sentence
  #   of a later low whole inside their tile, none over another, the chart at
  #   least 110 px high, at XL as wide as the tile. Asked of the fullest state: a
  #   long name, which ends in an ellipsis where it has no room, a low after the
  #   band's end and a provisional next top.
  test "the chart has the room, and every part stands whole in its tile", %{base_url: base_url} do
    synthetic_cycle_coin!(
      name: "Synthetic Cycle Coin with a name as long as a fund's own, seventy characters",
      shift_days: recent_shift(Clock.today(), 300),
      closes_after: [{~D[2020-10-01], "350"}, {~D[2021-01-15], "250"}, {~D[2021-01-25], "320"}]
    )

    dashboard =
      dashboard!("Zyklus", [
        item("bitcoin_cycle", "L", 1, 1),
        item("bitcoin_cycle", "XL", 1, 5),
        item("bitcoin_cycle", "row", 1, 9)
      ])

    assert walk(base_url, dashboard) == %{"ok" => true}
  end

  defp walk(base_url, dashboard) do
    arguments = Jason.encode!(%{base_url: base_url, path: "/dashboards/#{dashboard.id}"})
    {output, status} = System.cmd("node", [@script, arguments], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output
    output |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()
  end
end
