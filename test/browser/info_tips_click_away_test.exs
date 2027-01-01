defmodule PortfolixirWeb.Browser.InfoTipsClickAwayTest do
  # The ⓘ panels as one popover, in a real browser (Sprint 23 C1, the
  # owner's report of 2026-11-02; plan D-11, D-1 criterion 5). LiveViewTest
  # renders the server's markup and runs no client script, so this test
  # boots the endpoint on a free loopback port and drives Chromium through
  # `info_tips_click_away.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures, only: [base_world: 0, deposit!: 3]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("info_tips_click_away.js", __DIR__)

  # User story (C1):
  # As the operator reading a page full of ⓘ,
  # I want the ⓘ panels to behave as one popover,
  # so that a panel I have read does not stay open over the figures beside
  # it once I move on.
  #
  # Acceptance criteria:
  # - Opening an ⓘ, by pointer or keyboard, closes any other open ⓘ.
  # - A click or a tap inside an open panel leaves it open.
  # - A click or a tap anywhere else closes it; the click still lands where
  #   it was aimed and the focus goes where the click put it, never back to
  #   the ⓘ.
  # - Escape still closes the ⓘ and returns the focus to its summary (#1342).
  # - An ⓘ's panel floats: opening a section's moves no section of the dashboard
  #   (#1350).
  test "opening one ⓘ closes the other, and a click elsewhere closes it" do
    world = base_world()
    deposit!(world, "1000", Date.add(Date.utc_today(), -30))

    board =
      dashboard!("Tips", [
        item("wealth_key_figures", "row", 1, 1),
        item("contribution", "row", 1, 2)
      ])

    url = BrowserWalk.serve!() <> "/dashboards/#{board.id}"
    assert BrowserWalk.run!(@script, [url]) == %{"ok" => true}
  end
end
