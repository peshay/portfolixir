defmodule PortfolixirWeb.Browser.RailPersistsTest do
  # The sidebar's collapsed rail across pages, in a real browser (Sprint 24
  # P2, #1357's rail line, the owner's report of 2026-11-04). LiveViewTest
  # renders the server's markup and runs no client script or CSS, so this
  # test boots the endpoint on a free loopback port and drives Chromium
  # through `rail_persists.js` with Playwright. The server half, the cookie
  # and the render, is test/portfolixir_web/plugs/rail_preference_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds (none: an empty
  # instance). No external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("rail_persists.js", __DIR__)

  # User story (P2):
  # As the operator who collapsed the sidebar to its rail on a phone,
  # I want the rail to stay collapsed when I follow a menu item,
  # so that the navigation does not open again over the page at every step.
  #
  # Acceptance criteria:
  # - On a phone held sideways (915 px, wider than the 900 px breakpoint),
  #   the toggle collapses the rail and asks the server to remember it.
  # - A live redirect (data-phx-link="redirect") keeps the rail collapsed,
  #   with no frame showing it expanded.
  # - A click the server answers with an update of the page keeps it
  #   collapsed too, with no frame showing it expanded (#1330).
  # - A sidebar link, a full page load, renders the rail collapsed before
  #   any script runs, and it stays collapsed once the page is connected;
  #   the checkbox is checked while the rail is collapsed.
  # - Expanded again, the next full load opens expanded.
  # - Turned upright (390 px), the remembered rail does not open the
  #   off-canvas sidebar.
  # - A mounted page with the rail collapsed at 915 px or 1200 px, narrowed
  #   to 390 px, keeps the off-canvas sidebar closed; widened again, the
  #   rail is still collapsed, 72 px (closing act, P2).
  # - The version at the open sidebar's foot (FR-55, board 04 ①): a line
  #   above it, a small label in capitals over the value, the value in
  #   monospace, an unknown one in italics.
  test "a collapsed rail stays collapsed until its toggle opens it" do
    assert BrowserWalk.run!(@script, [BrowserWalk.serve!()]) == %{"ok" => true}
  end
end
