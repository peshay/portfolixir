defmodule PortfolixirWeb.Browser.DashboardCrashChartTest do
  # The widget „Crash-Chart“ (Sprint 32 S5; board
  # ux-design-2026-11-25-sprint32/11 ① and ②; Sprint 38 K4, board 02 ③),
  # the names of its windows in a real browser (the S32 closing act).
  # LiveViewTest renders the server's markup and lays nothing out, so the
  # names' size, their room and their overprint are measured here: the test boots the endpoint on a free loopback port,
  # seeds a synthetic crash world and a copy of „Rücksetzer“, and drives
  # Chromium through `dashboard_crash_chart.js`. The names' words against
  # the crash route: test/portfolixir_web/dashboard/widgets/crash_chart_test.exs.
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
    only: [base_world: 0, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards
  alias Portfolixir.Settings

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("dashboard_crash_chart.js", __DIR__)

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

    # Invented names and figures: an index that fell and recovered, dipped by
    # 7.1% in the year, and is falling again since five weeks; a manual window
    # a few days before that, which also began before the last month. Both
    # start before the zoom's first day.
    deposit!(base_world(), "1000", day(-720))
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {day(-700), "120"},
      {day(-600), "90"},
      {day(-500), "125"},
      {day(-300), "126"},
      {day(-260), "117"},
      {day(-200), "127"},
      {day(-60), "130"},
      {day(-45), "110"},
      {day(-35), "131"},
      {day(-5), "115"},
      {day(-1), "118"}
    ])

    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    {:ok, _} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic manual dip",
        "start" => day(-38),
        "trough" => day(-20)
      })

    {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), "pullbacks", %{})

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", path: "/dashboards/#{dashboard.id}"}
  end

  # User story (board 11 ① and ②; the S32 closing act; Sprint 38 K4,
  # board 02 ③):
  # As the operator reading the last falls over the year and in the zoom,
  # I want every window the plot washes named whole under it, with its
  # swatch, its name on the plot where it fits whole, and none printed
  # over another,
  # so that I can tell the falls apart in the small chart too, and no
  # window is named by colour alone.
  #
  # Acceptance criteria:
  # - At 1200 px, in the chart over the year (XL) and the one pinned to 1M
  #   (L), every window the plot washes has its legend row with a swatch,
  #   drawn whole at 12 px or more inside the tile's body, and no two rows
  #   overprint.
  # - A window's name stands on the plot exactly where it fits its room
  #   whole (its window, up to the next named window's start), inside its
  #   wash's width, above the plot, at 12 px or more, over no other name.
  #   Over the year every window begins inside the period and has its
  #   name; the manual dip, three days before the running window, has no
  #   room: its name is absent from the plot and whole in the legend.
  # - Over the year the dip (Sprint 44 C1) is washed paler than every crash,
  #   on the plot and in its swatch, and its row says „Dip“; „Ab 10 %“ takes
  #   it off the plot and out of the legend and leaves every other window.
  test "the crash chart names every window whole under its plot", %{
    base_url: base_url,
    path: path
  } do
    {output, status} =
      System.cmd("node", [@script, Jason.encode!(%{base_url: base_url, path: path})],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result == %{"ok" => true}, output
  end
end
