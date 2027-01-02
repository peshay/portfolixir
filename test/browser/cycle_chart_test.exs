defmodule PortfolixirWeb.Browser.CycleChartTest do
  # The halving cycles on the security chart in a real browser (Sprint 29
  # H7; ADR-0060 §11, ADR-0059 §8; board ux-design-2026-11-12-sprint29/07,
  # ③ and ⑧). LiveViewTest runs no client script and lays nothing out, so
  # this test boots the endpoint on a free loopback port and drives the
  # chart in Chromium through `cycle_chart.js` with Playwright: in both
  # themes at 1200, 690 and 390 px, and in the privacy mode.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.CycleFixtures,
    only: [chain_state!: 2, recent_shift: 2, synthetic_cycle_coin!: 1]

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("cycle_chart.js", __DIR__)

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
    %{base_url: "http://localhost:#{port}"}
  end

  # User story (ADR-0060 §11; plan row H7):
  # As the operator reading a coin's chart on the desk and on the phone,
  # in either theme and in the privacy mode,
  # I want the cycles, their bar and their tables to fit the screen,
  # so that I can switch them as I read and nothing runs off the page.
  #
  # Acceptance criteria (both themes, 1200, 690 and 390 px; the privacy mode
  # at each width):
  # - after „Max“ and „Zyklen“, then „Top – Top“, „Ausgerichtet“ and back,
  #   and with „Bänder und ihre Teile“ open, the page never scrolls
  #   sideways and the cycle bar stays inside the viewport;
  # - at 390 px each bar label stands over its controls (board 07 ⑧);
  # - every cycle label and every value of an axis is at least 7 CSS px tall;
  # - no cycle label lies over another or over a value of an axis, and none
  #   leaves the plot (Sprint 46, Lane C; issue 1358);
  # - the four halvings and the next low's band are drawn;
  # - in the privacy mode the axis is in percent and no price shows;
  # - at 1200 px the bands table fits its frame, and a figure of it or of the
  #   interval table never breaks over two lines;
  # - „Jetzt lesen“, waiting because the chain was just read, is muted, takes
  #   no press and follows its health line, which is as wide as its text, in
  #   the bar and in „Bearbeiten“ (board 07 ⑨).
  test "the cycles fit at 1200, 690 and 390 px, in both themes and the privacy mode", %{
    base_url: base_url
  } do
    now = DateTime.truncate(DateTime.utc_now(), :second)
    chain_state!(:bitcoin, %{source_host: "mempool.space", last_tried_at: now, last_ok_at: now})
    coin = synthetic_cycle_coin!(chain: :bitcoin)

    walk!([base_url <> "/securities/#{coin.id}?tab=chart"])
  end

  # User story (issue 1358; Sprint 46, Lane C):
  # As the operator whose coin has prices of six figures and fell below the
  # next low's band,
  # I want each name on the chart to stand by what it names, free of the
  # others, of the axis and of the course,
  # so that I can read the chart on the desk, on a half screen and on the phone.
  #
  # Acceptance criteria (both themes, 1200, 690 and 390 px, „Zyklus“, „Max“
  # and „Ausgerichtet“):
  # - no cycle label lies over another or over a value of an axis, and none
  #   leaves the plot;
  # - each band has its name at every width, and the halvings, the tops and
  #   the lows from 561 px on;
  # - on the phone no name is wider than three fifths of the plot, and none
  #   hides the course along more than a third of its width;
  # - the walk names each of these where it is broken on purpose.
  test "the names of a coin with six figures stand free of each other and the axis", %{
    base_url: base_url
  } do
    coin =
      synthetic_cycle_coin!(
        chain: :bitcoin,
        next_window_days: 25,
        # The day after the next low's band ends is five days ago.
        shift_days: recent_shift(Portfolixir.Clock.today(), 250),
        closes_after: [{~D[2020-08-15], "250"}, {~D[2021-01-01], "320"}],
        times: 100
      )

    walk!([base_url <> "/securities/#{coin.id}?tab=chart", "labels"])
  end

  defp walk!(arguments) do
    {output, status} = System.cmd("node", [@script | arguments], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result["ok"] == true, inspect(result)
  end
end
