defmodule PortfolixirWeb.Browser.KeyFiguresRowTest do
  # „Kennzahlen“ as „Zeile“ measured in a real browser, in its narrow and its
  # wide windows (`key_figures_row.js`, which says what it measures). What the
  # figures are is test/portfolixir_web/dashboard/widgets/key_figures_test.exs.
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

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, day: 1, deposit!: 3, put_quotes!: 2]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("key_figures_row.js", __DIR__)

  # An invented world whose result over a year has seven digits.
  setup do
    world = base_world()
    fund = create_security!(name: "Alpha Werke")
    deposit!(world, "2000000", day(-300))
    buy!(world, fund, quantity: "10000", price: "100", date: day(-299))
    put_quotes!(fund, [{day(-299), "100"}, {day(-100), "180"}, {day(0), "223.45"}])

    board = dashboard!("Kennzahlen", [item("wealth_key_figures", "row", 1, 1)])
    %{base_url: BrowserWalk.serve!(), id: board.id}
  end

  # User story (found while reproducing the owner's report of 2027-01-01):
  # As the operator with a window of medium width,
  # I want the result, the TTWROR and the MWR each in a place of its own,
  # so that I can read them.
  #
  # Acceptance criteria:
  # - At 393, 640, 760, 834, 1000, 1200 and 1440 px, in Inter and in DejaVu
  #   Sans, no figure's text lies over another's and none leaves the tile.
  # - The walk names two figures laid over each other, so it checks something.
  test "no figure of „Kennzahlen“ lies over another at any width", %{base_url: base_url, id: id} do
    found = BrowserWalk.run!(@script, %{base_url: base_url, id: id})
    assert found["overlaps"] == []
    assert found["measured"] == 14
    assert found["caught"] != []
  end
end
