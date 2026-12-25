defmodule Portfolixir.Ledger.CrossCurrencySettlementTest do
  # A trade in another currency than its cash account's: what is stored of
  # it, what each read makes of it, and which currencies it may be priced in
  # (ADR-0015 and its amendment of 2026-10-09; ADR-0036, risk tier).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3, digits: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      cash!: 2,
      create_security!: 1,
      depot!: 3,
      put_quote!: 3,
      put_rate!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Repo

  @day ~D[2026-04-01]

  setup do
    dollar = create_security!(name: "US Equity", ticker: "USX", currency: "USD")
    euro = create_security!(name: "EU Equity", ticker: "EUX")
    %{world: base_world(), dollar: dollar, euro: euro}
  end

  defp book(world, security, attrs) do
    Ledger.create_transaction(
      Actor.owner_ui(),
      Map.merge(
        %{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
          type: "buy",
          date: @day,
          quantity: "10"
        },
        attrs
      )
    )
  end

  # 10 at 200 USD, settled 1,818.181818 EUR.
  @dollar_buy %{
    price: "200",
    currency_code: "USD",
    security_amount: "2000",
    settlement_amount: "1818.181818",
    settlement_fx_rate: "0.909091",
    gross_amount: "1818.181818"
  }

  # 10 at 90 CHF of a dollar share through a euro account, with figures the
  # settlement guard accepts.
  @franc_buy %{
    price: Decimal.new("90"),
    currency_code: "CHF",
    security_amount: Decimal.new("1000"),
    settlement_amount: Decimal.new("800"),
    settlement_fx_rate: Decimal.new("0.888889"),
    gross_amount: Decimal.new("800")
  }

  # The row as a database holds it from before the ledger refused it (#1199).
  defp stored_franc_buy!(world, security) do
    row = %{type: "buy", date: @day, quantity: Decimal.new("10"), fees: Decimal.new("0")}
    store_booking!(world, security, Map.merge(row, @franc_buy))
  end

  defp journaled(operation),
    do: Journal.list_entries(resource_type: "transaction", operation: operation)

  # User story:
  # As a local portfolio maintainer who buys a dollar security through a euro
  # cash account,
  # I want the trade booked in the security's currency while the cash settles
  # in euros at the broker's rate,
  # so that the cost read against the dollar price shows no gain on the first
  # day and the euro balance is right.
  #
  # Acceptance criteria (ADR-0015, FR1 to FR4):
  # - The security amount, the settlement amount and the rate are stored.
  # - Cost and average cost are in dollars: at the price paid the holding's
  #   result is zero.
  # - The account is debited the settled euros.
  # - Without a euro rate the position is reported unvalued, with no value;
  #   with one it is valued at that rate.
  test "a dollar buy through a euro account keeps both currencies apart",
       %{world: world, dollar: dollar} do
    assert {:ok, tx} = book(world, dollar, @dollar_buy)
    assert tx.currency_code == "USD"
    assert_decimal(tx.security_amount, "2000")
    assert_decimal(tx.settlement_amount, "1818.181818")
    assert_decimal(tx.settlement_fx_rate, "0.909091")

    put_quote!(dollar, @day, "200")
    assert [holding] = Ledger.holdings_for_portfolio(world.portfolio.id)

    for {figure, expected} <- [
          avg_cost: "200",
          cost_basis: "2000",
          market_value: "2000",
          unrealized_pnl_abs: "0",
          unrealized_pnl_pct: "0"
        ],
        do: assert_decimal(Map.fetch!(holding, figure), expected, figure)

    balances = Ledger.cash_balances(portfolio_id: world.portfolio.id)
    assert_decimal(balances[world.cash.id], "-1818.181818")

    assert %{positions: [%{valued: false, market_value: nil}], unvalued_count: 1} =
             Valuation.for_portfolio(world.portfolio.id)

    # A rate day of this test's own: a rate is one row per currency and day.
    put_rate!("USD", ~D[2026-03-29], "1.10")

    assert %{positions: [%{valued: true} = position], unvalued_count: 0} =
             Valuation.for_portfolio(world.portfolio.id)

    # The engine's own arithmetic: 2,000 USD times 1 / 1.10.
    in_euros = Decimal.mult("2000", Decimal.div("1", "1.10"))
    assert_decimal(position.market_value, in_euros)
  end

  # Acceptance criteria (FR1): a rate left out is the settlement amount over
  # the security amount, at the six places it is stored in.
  test "a missing settlement rate is derived from the two amounts",
       %{world: world, dollar: dollar} do
    assert {:ok, tx} = book(world, dollar, Map.delete(@dollar_buy, :settlement_fx_rate))
    assert_decimal(tx.settlement_fx_rate, "0.909091")
  end

  # Acceptance criteria (the counter-metric): a trade in its account's own
  # currency has no settlement.
  test "a euro buy through a euro account stores no settlement",
       %{world: world, euro: euro} do
    buy = %{price: "100", gross_amount: "1000", currency_code: "EUR"}
    assert {:ok, tx} = book(world, euro, buy)
    assert {tx.settlement_fx_rate, tx.security_amount, tx.settlement_amount} == {nil, nil, nil}

    balances = Ledger.cash_balances(portfolio_id: world.portfolio.id)
    assert_decimal(balances[world.cash.id], "-1000")
  end

  # User story (#1199; the ADR-0015 amendment of 2026-10-09, point 1 and
  # identity 5):
  # As the operator booking a trade,
  # I want a buy or sell priced in neither its security's currency nor its
  # cash account's refused, with the currencies it may have named,
  # so that no closed trade ever adds a lot in a currency no stored leg
  # converts.
  #
  # Acceptance criteria:
  # - The refusal is on currency_code and names both currencies, or the one
  #   the security and its account share; nothing is stored or journaled.
  # - The same trade in the security's currency, or in the account's with its
  #   legs, is accepted.
  test "a trade is priced in its security's or its account's currency",
       %{world: world, dollar: dollar, euro: euro} do
    either = "must be USD (the security's currency) or EUR (the cash account's)"
    shared = "must be EUR (the currency of the security and of its cash account)"

    refused = [
      {dollar, @franc_buy, either},
      {dollar, Map.put(@franc_buy, :type, "sell"), either},
      {euro, %{@franc_buy | currency_code: "USD"}, shared}
    ]

    for {security, attrs, message} <- refused do
      assert {:error, changeset} = book(world, security, attrs)
      assert errors_on(changeset)[:currency_code] == [message]
    end

    assert Ledger.count_transactions() == 0
    assert journaled(:create) == []

    in_euros = %{@franc_buy | currency_code: "EUR", price: "80", settlement_fx_rate: "0.8"}

    for attrs <- [@dollar_buy, in_euros],
        do: assert({:ok, _tx} = book(world, dollar, attrs))
  end

  # User story (ADR-0053, amendment of 2026-11-02, point 1, and the second one
  # of 2026-12-24; ADR-0015; #1493, #1669):
  # As the operator whose agent corrects a trade's currencies or its kind,
  # I want the booking the edit makes held to the rule of the currencies it
  # then has,
  # so that no edit stores a trade whose cash misses its figures by moving it
  # past one rule and out of the other's reach.
  #
  # Acceptance criteria (10 shares, fees 5.00, taxes 1.00, cash 806.00 EUR):
  # - In the account's currency the cash agrees with quantity × price: a
  #   settlement amount sent beside it is no way past that, nor is a trade
  #   across currencies turned into one of the euro share, one priced in
  #   dollars relabelled in euros, or a euro dividend of the dollar share
  #   turned into a buy with its settlement. A new price states the cash.
  # - A trade that becomes one of the euro share empties its amount in dollars
  #   (third amendment of 2026-12-24, point 2).
  # - A dividend turned into a buy priced in dollars asks for its cash, never
  #   naming a dollar figure for it, and takes the euros it states.
  # - A refused edit leaves the row.
  test "an edit is held to the rule of the currencies it gives a trade",
       %{world: world, dollar: dollar, euro: euro} do
    costs = %{type: "buy", fees: "5.00", taxes: "1.00", gross_amount: "806.00"}
    settled = Map.put(costs, :settlement_amount, "800.00")
    euros = Map.merge(costs, %{price: "80.00", currency_code: "EUR"})
    in_euros = Map.merge(settled, %{price: "80.00", currency_code: "EUR", security_amount: "880"})
    in_dollars = %{in_euros | price: "90.00", currency_code: "USD", security_amount: "900"}
    dividend = %{type: "dividend", quantity: nil, currency_code: "EUR", gross_amount: "100.00"}

    of_euro = %{security_id: euro.id, currency_code: "EUR"}
    bought = %{type: "buy", currency_code: "USD", quantity: "10", price: "81.00"}
    bought = Map.put(bought, :settlement_fx_rate, "0.925926")

    in_full = &%{dividend | gross_amount: &1}
    as_buy = Map.drop(in_euros, [:currency_code, :gross_amount])
    as_buy = Map.put(as_buy, :quantity, "10")

    asked =
      "is required when quantity, price, fees, taxes or buy/sell change on a booking that " <>
        "stores its cash"

    misses = &"does not match quantity × price, fees and taxes — expected #{&1}"
    no_dollars = Map.put(of_euro, :security_amount, nil)

    rows = [
      {euro, euros, %{price: "81", gross_amount: "806", settlement_amount: "800"},
       misses.("816.00")},
      {euro, euros, %{gross_amount: "706", settlement_amount: "700"}, misses.("806.00")},
      {euro, euros, %{price: "81", gross_amount: "816", settlement_amount: "810"}, "816"},
      {dollar, in_dollars, no_dollars, misses.("906.00")},
      {dollar, in_dollars, %{currency_code: "EUR"}, misses.("906.00")},
      {dollar, in_euros, Map.put(no_dollars, :price, "90"), asked},
      {dollar, in_euros, Map.merge(no_dollars, %{price: "90", gross_amount: "806"}),
       misses.("906.00")},
      {dollar, in_euros,
       Map.merge(no_dollars, %{price: "90", gross_amount: "906", settlement_amount: "900"}),
       "906"},
      {dollar, in_full.("806.00"), %{as_buy | price: "82"}, misses.("826.00")},
      {dollar, in_full.("806.00"), as_buy, "806"},
      {dollar, dividend, bought, asked},
      {dollar, dividend, Map.put(bought, :gross_amount, "750"), "750"}
    ]

    for {security, stored, attrs, outcome} <- rows do
      assert {:ok, tx} = book(world, security, stored)
      before = Repo.get!(Transaction, tx.id)

      case Ledger.update_transaction(Actor.owner_ui(), tx, attrs) do
        {:ok, edited} ->
          assert digits(edited.gross_amount) == outcome, inspect(attrs)

        {:error, changeset} ->
          assert errors_on(changeset) == %{gross_amount: [outcome]}, inspect(attrs)
          assert Repo.get!(Transaction, tx.id) == before
      end
    end
  end

  # Acceptance criteria (ADR-0015, amendment of 2026-11-01, point 2): a trade
  # an import booked in euros without its settlement keeps to its stored
  # currency whatever the rate does: 10 at 81.00 with 6.00 of costs are 816.00
  # EUR, never 1,020.00 or 897.60 at the 1.25 and 1.10 stored for its day and
  # after it; it gets no settlement from them.
  test "a stored rate moves no cash of a trade without its settlement", %{world: world} do
    kauri = create_security!(name: "Kauri Equity", ticker: "KEQ", currency: "NZD")
    for {day, rate} <- [{@day, "1.25"}, {~D[2026-05-15], "1.10"}], do: put_rate!("NZD", day, rate)

    booked = %{price: "80", currency_code: "EUR", fees: "5", taxes: "1", gross_amount: "806"}
    assert {:ok, tx} = book(world, kauri, booked)
    edit = &Ledger.update_transaction(Actor.owner_ui(), tx, %{price: "81", gross_amount: &1})

    for converted <- ["1020.00", "897.60"] do
      assert {:error, changeset} = edit.(converted)
      assert [message] = errors_on(changeset)[:gross_amount]
      assert message =~ "expected 816.00"
    end

    assert {:ok, edited} = edit.("816.00")
    assert edited.currency_code == "EUR"

    assert {edited.settlement_fx_rate, edited.security_amount, edited.settlement_amount} ==
             {nil, nil, nil}

    assert_decimal(Ledger.cash_balances(portfolio_id: world.portfolio.id)[world.cash.id], "-816")
  end

  # Acceptance criteria (identity 5, the stored row): one priced in francs
  # from before the refusal takes a note, which is journaled and changes no
  # figure.
  test "a stored trade in a third currency takes a note and keeps its figures",
       %{world: world, dollar: dollar} do
    stored = stored_franc_buy!(world, dollar)

    assert {:ok, updated} =
             Ledger.update_transaction(Actor.owner_ui(), stored, %{notes: "checked the note"})

    assert {updated.notes, updated.currency_code} == {"checked the note", "CHF"}

    for field <- [
          :quantity,
          :price,
          :security_amount,
          :settlement_amount,
          :settlement_fx_rate,
          :gross_amount
        ],
        do: assert_decimal(Map.fetch!(updated, field), Map.fetch!(stored, field), field)

    assert [entry] = journaled(:update)
    assert entry.resource_id == to_string(stored.id)
  end

  # Acceptance criteria (identity 5): an edit of a field the check reads runs
  # it, as the settlement guard does, and is refused on currency_code;
  # nothing is journaled.
  test "an edit of a stored trade in a third currency is checked",
       %{world: world, dollar: dollar} do
    stored = stored_franc_buy!(world, dollar)
    twin = create_security!(name: "US Equity Twin", ticker: "USXT", currency: "USD")

    for attrs <- [
          %{currency_code: "GBP"},
          %{security_id: twin.id},
          %{cash_account_id: cash!(world.portfolio, "Second EUR Cash").id},
          # On the same euro account: only the depot changes.
          %{securities_account_id: depot!(world.portfolio, world.cash, "Second Depot").id},
          %{type: "sell"},
          # The cash with its settlement, so the settlement guard agrees and
          # the currency is what refuses.
          %{settlement_amount: "801", gross_amount: "801"}
        ] do
      assert {:error, changeset} = Ledger.update_transaction(Actor.owner_ui(), stored, attrs)
      assert [_message] = errors_on(changeset)[:currency_code], inspect(attrs)
    end

    assert journaled(:update) == []
    assert Repo.get!(Transaction, stored.id).updated_at == stored.updated_at
  end
end
