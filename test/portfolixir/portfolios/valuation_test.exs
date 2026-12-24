defmodule Portfolixir.Portfolios.ValuationTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      create_security!: 1,
      buy!: 3,
      deliver_untraded!: 3,
      sell!: 3,
      deposit!: 3,
      put_quote!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.ValuationNotes

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want a live valuation of my portfolio that prices each held position
  # from its latest quote and reports each position's share of the total,
  # so that I can see current market values and actual weights without doing
  # the maths by hand.
  #
  # Acceptance criteria:
  # - Each held position carries a market value (quantity x latest close).
  # - The portfolio total equals the sum of the valued positions' market values.
  # - Actual weights of the valued positions sum to 1.
  # - A held position without a quote falls back to the latest own trade price
  #   (price_source :trade), like Portfolio Performance seeds prices from
  #   bookings, so a freshly imported portfolio is not valued at zero.
  # - A held position with neither quote nor trade price is reported as
  #   unvalued (nil market value and weight), for want of a price, and does
  #   not break the total or the weights; a retired one still held as well.

  defp equity!(name, ticker),
    do: create_security!(name: name, ticker: ticker, asset_class: "equity")

  defp etf!(name, ticker), do: create_security!(name: name, ticker: ticker, asset_class: "etf")

  defp june_quote!(security, close), do: put_quote!(security, ~D[2026-06-01], close)

  test "prices held positions, totals them, and weights each share of the total" do
    world = base_world()

    equity = equity!("Arbolia Inc.", "ARBL")
    etf = etf!("World ETF", "XWLD")
    no_quote = equity!("Quiet Co.", "QUIET")
    no_price = equity!("Delivered Co.", "DLVR")
    closed = equity!("Closed Co.", "CLSD")
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), closed, %{is_retired: true})

    buy!(world, equity, quantity: "10", price: "80")
    buy!(world, etf, quantity: "5", price: "150")
    buy!(world, no_quote, quantity: "10", price: "50")

    # Held via delivery only: no quote and no own trade price exists.
    for security <- [no_price, closed], do: deliver_untraded!(world, security, "7")

    june_quote!(equity, "100")
    june_quote!(etf, "200")

    valuation = Valuation.for_portfolio(world.portfolio.id)

    # 1000 (quote) + 1000 (quote) + 500 (latest trade price fallback).
    assert Decimal.equal?(valuation.total_value, Decimal.new("2500"))

    by_security = Map.new(valuation.positions, &{&1.security_id, &1})

    equity_row = by_security[equity.id]
    etf_row = by_security[etf.id]
    trade_row = by_security[no_quote.id]

    assert Decimal.equal?(equity_row.market_value, Decimal.new("1000"))
    assert Decimal.equal?(equity_row.weight, Decimal.new("0.4"))
    assert equity_row.price_source == :quote
    assert Decimal.equal?(etf_row.market_value, Decimal.new("1000"))
    assert Decimal.equal?(etf_row.weight, Decimal.new("0.4"))

    assert trade_row.valued
    assert trade_row.price_source == :trade
    assert Decimal.equal?(trade_row.market_value, Decimal.new("500"))
    assert Decimal.equal?(trade_row.weight, Decimal.new("0.2"))

    for security <- [no_price, closed] do
      row = by_security[security.id]

      assert {security.name, row.valued, row.unvalued_reason} ==
               {security.name, false, :no_price}

      assert {row.price_source, row.market_value, row.weight} == {nil, nil, nil}
    end

    assert valuation.trade_priced_count == 1
    assert valuation.unvalued_count == 2

    valued_weights =
      valuation.positions
      |> Enum.filter(& &1.valued)
      |> Enum.map(& &1.weight)
      |> Enum.reduce(Decimal.new("0"), &Decimal.add/2)

    assert Decimal.equal?(valued_weights, Decimal.new("1"))
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to value a chosen view of my portfolio (e.g. everything except the
  # long-term Krypto reserve), while the default view stays my whole, single-count
  # wealth, so that I can analyse a slice without distorting my net worth (#444).
  #
  # Acceptance criteria:
  # - With no view, the result is byte-for-byte identical to the unscoped path
  #   (an include-everything view equals no view).
  # - A view restricts positions to those matching it; the total and weights are
  #   computed over the scoped, single-count universe.
  # - A view excluding a bucket also drops cash assigned to that bucket.
  test "scopes positions and cash to a view; the default stays identical" do
    world = base_world()
    core = equity!("Core Co.", "CORE")
    krypto = equity!("Krypto Co.", "KRYP")
    buy!(world, core, quantity: "10", price: "10")
    buy!(world, krypto, quantity: "10", price: "10")
    deposit!(world, "300", ~D[2026-01-01])

    prices = %{core.id => Decimal.new("10"), krypto.id => Decimal.new("10")}

    {:ok, krypto_bucket} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: "Krypto #{System.unique_integer([:positive])}"
      })

    {:ok, no_krypto} =
      Buckets.create_view(Actor.owner_ui(), %{name: "NoKrypto", include_all: true})

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), no_krypto, [], [krypto_bucket.id])
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, krypto, [krypto_bucket.id])
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), world.cash, [krypto_bucket.id])

    {:ok, everything} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Everything #{System.unique_integer([:positive])}",
        include_all: true
      })

    unscoped = Valuation.for_portfolio(world.portfolio.id, prices: prices)
    permissive = Valuation.for_portfolio(world.portfolio.id, prices: prices, view: everything.id)

    # An include-everything view is byte-for-byte identical to no view (AC 3).
    assert permissive == unscoped
    assert Decimal.equal?(unscoped.total_value, Decimal.new("200"))
    # 300 deposited minus the two 100-EUR buys.
    assert Decimal.equal?(unscoped.total_cash, Decimal.new("100"))

    scoped = Valuation.for_portfolio(world.portfolio.id, prices: prices, view: no_krypto.id)

    # Krypto position and Krypto-tagged cash are both out of the view (AC 2, 5).
    assert Enum.map(scoped.positions, & &1.security_id) == [core.id]
    assert Decimal.equal?(scoped.total_value, Decimal.new("100"))
    assert Decimal.equal?(scoped.total_cash, Decimal.new("0"))

    [row] = scoped.positions
    assert Decimal.equal?(row.weight, Decimal.new("1"))
  end

  test "injects prices for tests without touching quote history" do
    world = base_world()
    security = equity!("Arbolia Inc.", "ARBL")
    buy!(world, security, quantity: "4", price: "10")

    valuation =
      Valuation.for_portfolio(world.portfolio.id, prices: %{security.id => Decimal.new("25")})

    [row] = valuation.positions
    assert Decimal.equal?(row.market_value, Decimal.new("100"))
    assert Decimal.equal?(valuation.total_value, Decimal.new("100"))
  end

  # User story:
  # As a maintainer reviewing a classification tree (issue #334),
  # I want one global per-security view of current quantity and EUR market value,
  # so the tree can show holdings/value per security without an N+1 query per
  # node and can hide securities I no longer hold.
  #
  # Acceptance criteria:
  # - Held securities map to their summed quantity and EUR market value.
  # - A held security with no quote and no trade price is reported unvalued
  #   (nil market value) rather than distorting the result.
  # - Fully sold securities are absent from the map.
  test "holdings_by_security reports quantity and EUR value per held security" do
    world = base_world()
    held = equity!("Arbolia Inc.", "ARBL")
    unvalued = equity!("Delivered Co.", "DLVR")
    sold = equity!("Gone Co.", "GONE")

    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, held, quantity: "10", price: "80")
    buy!(world, sold, quantity: "4", price: "50")
    sell!(world, sold, quantity: "4", price: "60", date: ~D[2026-01-03])

    # Held with neither quote nor own trade price: an inbound delivery only.
    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: unvalued.id,
        type: "inbound_delivery",
        date: ~D[2026-01-02],
        quantity: "7",
        currency_code: "EUR"
      })

    june_quote!(held, "100")

    holdings = Valuation.holdings_by_security()

    assert Decimal.equal?(holdings[held.id].quantity, Decimal.new("10"))
    assert Decimal.equal?(holdings[held.id].market_value, Decimal.new("1000"))
    assert holdings[held.id].valued

    assert Decimal.equal?(holdings[unvalued.id].quantity, Decimal.new("7"))
    refute holdings[unvalued.id].valued
    assert is_nil(holdings[unvalued.id].market_value)

    refute Map.has_key?(holdings, sold.id)
  end

  test "holdings_by_security accepts injected prices without touching quotes" do
    world = base_world()
    security = equity!("Arbolia Inc.", "ARBL")
    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, security, quantity: "4", price: "10")

    holdings = Valuation.holdings_by_security(prices: %{security.id => Decimal.new("25")})

    assert Decimal.equal?(holdings[security.id].market_value, Decimal.new("100"))
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want the global per-security EUR valuation as a self-describing report,
  # so that I can read every held security's hub value without a LiveView.
  #
  # Acceptance criteria:
  # - The report carries currency "EUR", a read-date as_of, and a note.
  # - holdings is a list sorted by security_id with quantity, market_value and
  #   the valued flag, valued positions priced in the EUR hub.
  # - An unvalued security (no quote, no trade price) is listed valued: false.
  test "holdings_by_security_report wraps the global view self-describingly" do
    world = base_world()
    held = equity!("Arbolia Inc.", "ARBL")
    unvalued = equity!("Delivered Co.", "DLVR")

    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, held, quantity: "10", price: "80")

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: unvalued.id,
        type: "inbound_delivery",
        date: ~D[2026-01-02],
        quantity: "7",
        currency_code: "EUR"
      })

    june_quote!(held, "100")

    report = Valuation.holdings_by_security_report()

    assert report.currency == "EUR"
    assert report.as_of == Date.utc_today()
    assert report.note =~ "EUR"

    assert report.holdings == Enum.sort_by(report.holdings, & &1.security_id)

    held_row = Enum.find(report.holdings, &(&1.security_id == held.id))
    assert Decimal.equal?(held_row.quantity, Decimal.new("10"))
    assert Decimal.equal?(held_row.market_value, Decimal.new("1000"))
    assert held_row.valued

    unvalued_row = Enum.find(report.holdings, &(&1.security_id == unvalued.id))
    assert Decimal.equal?(unvalued_row.quantity, Decimal.new("7"))
    refute unvalued_row.valued
    assert is_nil(unvalued_row.market_value)
  end

  # User story (#798):
  # As the operator or the agent asking whether a total is current,
  # I want the date of the newest quote behind it,
  # so that I read how fresh the figure is without comparing every position.
  #
  # Acceptance criteria:
  # - newest_quote_date is the newest quote date over the held positions
  #   priced from a quote, for a portfolio and for a view.
  # - A position priced from its own trade does not count, however new the
  #   trade; nor does a retired one, whose stopped feed is expected (#610).
  # - It is nil when no other position is quoted.
  test "newest_quote_date is the newest quote of the held, quoted, non-retired positions" do
    world = base_world()
    today = Clock.today()
    deposit!(world, "10000", Date.add(today, -100))

    quoted = fn name, days_ago ->
      security = equity!(name, nil)
      buy!(world, security, price: "10", date: Date.add(today, -50))
      put_quote!(security, Date.add(today, -days_ago), "9")
      security
    end

    retired = quoted.("Delisted Co.", 1)
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired, %{is_retired: true})
    buy!(world, equity!("Traded Co.", nil), price: "10", date: today)

    newest = fn ->
      for valuation <- [Valuation.for_portfolio(world.portfolio.id), Valuation.for_view(nil)],
          do: valuation.newest_quote_date
    end

    assert newest.() == [nil, nil]

    quoted.("Newer Co.", 2)
    quoted.("Older Co.", 4)
    assert newest.() == [Date.add(today, -2), Date.add(today, -2)]
  end

  # User story (#1081, D-3 — the agent's half):
  # As the agent reading a valuation,
  # I want it to count the cash accounts its totals leave out,
  # so that a roll-up read says what total_cash does not hold.
  #
  # Acceptance criteria:
  # - Both forms, the portfolio valuation and the view valuation, count the
  #   accounts in scope with no rate path to the base currency and a
  #   non-zero balance, an overdrawn one, a reserve and a credit line
  #   included, in unvalued_cash_count.
  # - An empty such account is listed with valued: false and not counted.
  # - The count and the screens' list of those accounts
  #   (ValuationNotes.unvalued_cash/1) agree.
  test "counts the cash accounts with no rate path and a non-zero balance" do
    world = base_world()

    for {name, balance, role} <- [
          {"USD Settlement", "1850", "free_cash"},
          {"USD Overdraft", "-40", "free_cash"},
          {"USD Reserve", "500", "reserve"},
          {"USD Kreditlinie", "-250", "credit_line"},
          {"Leer USD", nil, "free_cash"}
        ] do
      {:ok, account} =
        Portfolios.create_cash_account(Actor.owner_ui(), %{
          portfolio_id: world.portfolio.id,
          name: name,
          currency_code: "USD",
          liquidity_role: role
        })

      if balance do
        {:ok, _} =
          Ledger.set_cash_balance(Actor.owner_ui(), account, %{
            date: ~D[2026-01-05],
            amount: balance
          })
      end
    end

    deposit!(world, "300", ~D[2026-01-01])

    # View names are unique instance-wide, and CategoryResultTest, async as
    # this module, created a view named "Everything" too: one test's insert
    # waited on the other's uncommitted row until that test ended (#1131,
    # the class of #1018). The view gets a name of its own.
    {:ok, everything} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Everything #{System.unique_integer([:positive])}"
      })

    for valuation <- [
          Valuation.for_portfolio(world.portfolio.id),
          Valuation.for_view(everything.id),
          Valuation.for_view(nil)
        ] do
      assert valuation.unvalued_cash_count == 4
      assert Decimal.equal?(valuation.total_cash, Decimal.new("300"))
      assert length(ValuationNotes.unvalued_cash(valuation)) == valuation.unvalued_cash_count

      assert valuation.cash_balances
             |> Enum.reject(& &1.valued)
             |> Enum.map(& &1.name)
             |> Enum.sort() ==
               ["Leer USD", "USD Kreditlinie", "USD Overdraft", "USD Reserve", "USD Settlement"]
    end
  end
end
