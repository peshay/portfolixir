defmodule PortfolixirWeb.Browser.ConnectionLineTest do
  # The line of a page without its live connection, in a real browser
  # (`connection_line.js`, which says what it does). LiveViewTest has no
  # socket to lose. What the first HTML holds of it is
  # test/portfolixir_web/live/navigation_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("connection_line.js", __DIR__)

  # An invented world, and a dashboard tall enough to scroll.
  setup do
    deposit!(base_world(), "1000", day(-300))
    items = for row <- 0..3, do: item("total_value", "L", 1, 1 + row * 4)
    %{args: %{base_url: BrowserWalk.serve!(), id: dashboard!("Verbindung", items).id}}
  end

  # User story (the owner's report of 2027-01-01):
  # As the operator who opens a dashboard while the live connection does not
  # come up, or loses it,
  # I want one quiet line that says so,
  # so that grey places do not leave me guessing whether the app is broken.
  #
  # Acceptance criteria, at 1200 x 852 and 393 x 852:
  # - With the WebSocket and the long polling refused, nothing is said for
  #   the first four seconds; then one line stands under the top bar, over
  #   the content, and stays in sight when the page is scrolled.
  # - A screen reader hears it once: the words enter a status region that was
  #   there, once, however long the page waits.
  # - Once the server can be reached again the line goes by itself and the
  #   figures are there.
  # - A page that loses its connection says the same, and takes it back.
  # - A page whose connection takes two seconds never says it.
  test "a page without its connection says so, and only then", %{args: args} do
    found = BrowserWalk.run!(@script, args)
    assert found["errors"] == []
    assert found["told"] == 4
    assert found["quiet"] == 2
  end
end
