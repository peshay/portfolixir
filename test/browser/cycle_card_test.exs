defmodule PortfolixirWeb.Browser.CycleCardTest do
  # The range „Zyklus“, the dashboard card „‹Name›-Zyklus“ and the
  # „Halving-Kette“ question in a real browser (Sprint 29 H8; ADR-0060 §11,
  # ADR-0059 §4, §11; board ux-design-2026-11-12-sprint29/07 ①, ②, ⑤, ⑧).
  # LiveViewTest runs no client script and lays nothing out, so this test
  # boots the endpoint on a free loopback port and walks the card, the
  # chart and the dialog in Chromium through `cycle_card.js` with
  # Playwright, in both themes at 1200 and 390 px.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network: the
  # coin is bound to Bitcoin for „Jetzt lesen“, which the walk never presses.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.CycleFixtures,
    only: [synthetic_cycle_coin!: 1, recent_shift: 1, recent_shift: 2]

  import PortfolixirWeb.BrowserWalk, only: [run!: 2, serve!: 0]

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("cycle_card.js", __DIR__)

  setup do
    %{base_url: serve!()}
  end

  # User story (ADR-0060 §11; ADR-0059 §4, §11; plan row H8):
  # As the operator on the desk and on the phone, in either theme,
  # I want the card, the range „Zyklus“ and the question before halving
  # events are deleted to fit the screen,
  # so that one click from the Übersicht shows the bands and nothing runs
  # off the page.
  #
  # Acceptance criteria (both themes, 1200 and 390 px):
  # - the card „‹Name›-Zyklus“ with both events stays inside the viewport;
  # - its link opens the chart with „Zyklus“ chosen, both bands and the
  #   „heute“ line drawn, the cycle bar and „Jetzt lesen“ inside the
  #   viewport;
  # - in „Bearbeiten“, „Halving-Kette“ set to none shows the warning and
  #   „Speichern und 5 Ereignisse löschen“, inside the viewport;
  # - the page never scrolls sideways.
  test "the card, the range „Zyklus“ and the question fit at 1200 and 390 px", %{
    base_url: base_url
  } do
    walk!(base_url, "open", shift_days: recent_shift(Portfolixir.Clock.today()))
  end

  # User story (ADR-0060, amendment of 2026-12-31, point 2):
  # As the operator whose coin closed lower after the next low's band had
  # ended,
  # I want the mark „vorläufig“ to fit wherever the next top's band stands,
  # so that the longer label hides nothing on the desk or on the phone.
  #
  # Acceptance criteria (both themes, 1200 and 390 px):
  # - as above, and the card's next top reads „offen · vorläufig“;
  # - the band's label on the chart shows the mark, also at 390 px, where
  #   its first line alone stands, and stays inside the viewport.
  test "a next top that rests on the low so far shows its mark at 1200 and 390 px", %{
    base_url: base_url
  } do
    walk!(base_url, "provisional",
      # The day after the band's end is five days ago.
      shift_days: recent_shift(Portfolixir.Clock.today(), 250),
      closes_after: [{~D[2020-08-15], "250"}, {~D[2021-01-01], "320"}]
    )
  end

  defp walk!(base_url, state, opts) do
    coin =
      synthetic_cycle_coin!(
        [name: "Synthetic Cycle Coin", chain: :bitcoin, next_window_days: 25] ++ opts
      )

    result = run!(@script, [base_url, Integer.to_string(coin.id), state])
    assert result["ok"] == true, inspect(result)
  end
end
