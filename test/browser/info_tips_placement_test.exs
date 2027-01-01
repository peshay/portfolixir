defmodule PortfolixirWeb.Browser.InfoTipsPlacementTest do
  # Where an ⓘ panel opens, in a real browser (the stacked PR's closing act,
  # Sprint 23: V2's merge dialog and Lane I's heading ⓘs). LiveViewTest
  # renders the server's markup and runs no client script, so this test
  # boots the endpoint on a free loopback port and drives Chromium through
  # `info_tips_placement.js` with Playwright, as
  # `PortfolixirWeb.Browser.InfoTipsClickAwayTest` does.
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

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1, template_copy!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      day: 1,
      delivery!: 6,
      deposit!: 3,
      put_quotes!: 2
    ]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("info_tips_placement.js", __DIR__)

  # User story (stacked PR closing act; V2 and Lane I):
  # As the operator opening an ⓘ,
  # I want its panel to open where I can read all of it,
  # so that no line hides under a dialog's scroll edge or the top bar.
  #
  # Acceptance criteria:
  # - In the depot merge preview at 1280 px, the external flows section's ⓘ
  #   panel lies inside the dialog's scrolling body.
  # - A heading's ⓘ near the top of the page (Snapshots at 1280 px, Risk's
  #   "Own rules" at 390 px) opens below the sticky top bar, never over it.
  # - Each stays within the viewport's width. A section's ⓘ stands beside its
  #   heading, and its panel is 26 rem wide where the screen has the room.
  # - The two ⓘ in the accounts table's head are drawn at 1280 px and out of
  #   the tab order at 390 px, where the rows carry their own.
  # - PR 2's closing act (board 06 ⑬): a section's ⓘ on its basis line
  #   (the positions' at 390 px) opens under its line; with no room
  #   under the line it opens above.
  # - Escape in the merge preview's ⓘ closes that ⓘ, and the dialog stays
  #   open (#1342).
  # - On a phone the ⓘ of every section of the dashboard „Cash flow“ opens
  #   below the top bar and at least 1 rem off both edges of the screen (#1336).
  test "an ⓘ panel opens inside the box that clips it and below the top bar" do
    world = risk_world!()
    {source, target} = merge_pair!(world)

    args = %{
      base_url: BrowserWalk.serve!(),
      source_id: source.id,
      target_id: target.id,
      cashflow: template_copy!("cashflow").id,
      holdings: starter_path!("holdings")
    }

    assert BrowserWalk.run!(@script, args) == %{"ok" => true}
  end

  # A book with enough days of quotes for Risk to show its figures.
  defp risk_world! do
    world = base_world()
    deposit!(world, "10000", day(-400))

    for {name, ticker, quantity, step} <- [
          {"Nordic Timber Holdings AB", "NTH", "20", 7},
          {"Helios Solar Systems SE", "HSS", "5", 5}
        ] do
      security = create_security!(name: name, ticker: ticker, asset_class: "equity")
      buy!(world, security, quantity: quantity, price: "100", date: day(-400))
      put_quotes!(security, for(o <- -400..0, do: {day(o), "#{100 + rem(o, step)}"}))
    end

    world
  end

  # Two depots with one equal inbound delivery each, so the merge preview
  # lists the external flow a collapse removes.
  defp merge_pair!(world) do
    security = create_security!(name: "Meridian Global Equity ETF", ticker: "MRDN")

    [target, source] =
      for {cash, depot} <- [{"Broker cash", "Depot 1"}, {"Broker cash 2", "Depot 2"}] do
        pair = Map.merge(world, add_depot(world.portfolio, cash_name: cash, depot_name: depot))
        delivery!(pair, "inbound_delivery", security, "10", ~D[2025-03-03], price: "80.00")
        pair.depot
      end

    {source, target}
  end
end
