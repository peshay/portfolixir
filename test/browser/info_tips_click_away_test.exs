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

  import Portfolixir.WorldFixtures, only: [base_world: 0]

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
  # - An ⓘ's panel floats: opening the view switcher's moves none of the
  #   key-figure cards under it (#1350).
  test "opening one ⓘ closes the other, and a click elsewhere closes it" do
    base_world()
    url = BrowserWalk.serve!() <> "/portfolio"
    assert BrowserWalk.run!(@script, [url]) == %{"ok" => true}
  end
end
