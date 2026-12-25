defmodule PortfolixirWeb.Browser.CashflowTaxLayoutTest do
  # Cash flow and Tax in a real browser: what LiveViewTest cannot see, because
  # it applies no stylesheet. The pages are opened once each and walked by
  # `cashflow_tax_layout.js`, which answers per question what breaks it. What
  # they say is income_live_test's, realized_trades_live_test's and
  # tax_live_test's.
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

  import Portfolixir.TaxFixtures, only: [allowance_order!: 4]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_cash!: 4, buy!: 3, create_security!: 1, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Tax
  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("cashflow_tax_layout.js", __DIR__)

  # User story (UX-DR15, #560; UX-DR27, #984; security review 2026-10-12, K12):
  # As the operator reading my income, my closed trades and my allowance orders
  # on a phone and on a laptop,
  # I want every bar within reach, no result cut off and each mark where it
  # belongs,
  # so that I read the figures there are, not the ones that fit.
  #
  # Acceptance criteria:
  # - charts: on a phone the years' chart scrolls in a frame of its own, to the
  #   first and to the last bar, each bar over its label, a year's months stand
  #   the same way, and the page does not widen; on a laptop the years fit.
  # - trades: on a laptop the table fits its frame, a long name wrapping for
  #   it, each figure on one line. A gain, a loss and the dash of a return
  #   nobody can state have their colours, on a phone too, where rows stand in
  #   the table's place, the figures at the row's end beside the name. The
  #   basis line is smaller than the text and muted.
  # - tax: the mark of an order the agent gave stands on the line of its bank,
  #   muted beside the bank's name.
  test "the income charts, the trades and the allowance orders lie as they should" do
    world = base_world()
    for year <- 2016..2025, do: book_cash!(world, "interest", "1204.50", Date.new!(year, 3, 14))
    for month <- 1..12, do: book_cash!(world, "interest", "310.25", Date.new!(2025, month, 20))

    # A year's gain with its return, a year's loss, and a gain of two months,
    # whose yearly return is a dash.
    for {name, bought, sold, price} <- [
          {"Nordic Timber and Forestry Holdings International AB, Namensaktien Serie B ohne Stimmrecht",
           ~D[2023-01-10], ~D[2025-02-20], "1580.40"},
          {"Kestrel NV", ~D[2024-01-10], ~D[2025-06-20], "870.15"},
          {"Saltmarsh Logistics SE", ~D[2025-03-03], ~D[2025-05-05], "1120.80"}
        ] do
      security = create_security!(name: name)
      buy!(world, security, quantity: "120", price: "1024.50", date: bought)
      sell!(world, security, quantity: "120", price: price, date: sold)
    end

    # Shares that came for nothing: their sale has no return at all.
    given = create_security!(name: "Brightwater Utilities plc")
    buy!(world, given, quantity: "10", price: "0", date: ~D[2025-01-06])
    sell!(world, given, quantity: "10", price: "12.30", date: ~D[2025-07-07])

    allowance_order!("Owner", "Harbour Bank", 2025, "600")

    {:ok, _order} =
      Tax.put_allowance_order(Actor.api_token_rw("mcp"), %{
        holder: "Owner",
        institution: "Harbour Savings",
        tax_year: 2025,
        amount_granted: "400"
      })

    assert BrowserWalk.run!(@script, %{base_url: BrowserWalk.serve!()}) ==
             %{"charts" => [], "trades" => [], "tax" => []}
  end
end
