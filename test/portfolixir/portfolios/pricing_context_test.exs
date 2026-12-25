defmodule Portfolixir.Portfolios.PricingContextTest do
  # The market data one read loads and hands to every valuation inside it
  # (ADR-0035), against the lookups it replaces. The rates loaded in bulk stand
  # in fx_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      cross_trade!: 3,
      deliver_untraded!: 4,
      deposit!: 3,
      deposit!: 4,
      further_depot: 3,
      portfolio!: 1,
      put_quote!: 3,
      put_rate!: 3,
      put_targets!: 2,
      split!: 3,
      tree!: 1
    ]

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.PricingContext
  alias Portfolixir.Portfolios.Valuation

  # Five portfolios: A and C in EUR, B in USD, P in pence, whose base is itself
  # converted through the pound, and one without an account. They hold eight
  # securities: four quoted (in EUR, USD, pence and NOK), two whose newest close
  # is older than their splits, one priced only by its own buy, one priced by
  # nothing. The NOK has no rate, here, in C's second cash account and for the
  # security nobody holds. One euro is 1.25 USD, 0.80 GBP and 0.95 CHF; the 1.05
  # USD is an older rate.
  setup do
    put_rate!("USD", ~D[2026-03-11], "1.05")

    for {currency, rate} <- [{"USD", "1.25"}, {"GBP", "0.80"}, {"CHF", "0.95"}],
        do: put_rate!(currency, ~D[2026-04-17], rate)

    securities =
      for {key, currency} <- [
            eur: "EUR",
            usd: "USD",
            gbx: "GBX",
            nok: "NOK",
            split: "EUR",
            split_twice: "USD",
            traded: "USD",
            unpriced: "EUR"
          ],
          into: %{},
          do: {key, create_security!(name: "Fund #{key}", ticker: nil, currency: currency)}

    a = base_world(name: "A", currency: "EUR")
    deposit!(a, "50000", ~D[2026-01-02])
    buy!(a, securities.eur, quantity: "40", price: "125.50", date: ~D[2026-01-06])
    buy!(a, securities.split, quantity: "10", price: "100", date: ~D[2026-01-06])
    bought_across!(a, securities.split_twice, "10", "100", "800", ~D[2026-01-06])
    bought_across!(a, securities.usd, "30", "88.25", "2118", ~D[2026-01-07])
    bought_across!(a, securities.gbx, "12", "1234.5", "185.175", ~D[2026-02-10])

    # 20 units of the one, 75 of the other.
    split!(securities.split, ~D[2026-03-01], {2, 1})
    split!(securities.split_twice, ~D[2026-02-01], {3, 1})
    split!(securities.split_twice, ~D[2026-04-01], {5, 2})

    b = base_world(name: "B", currency: "USD")
    deposit!(b, "20000", ~D[2026-01-02], currency: "USD")
    bought = [date: ~D[2026-01-08], currency: "USD"]
    buy!(b, securities.usd, [quantity: "10", price: "90"] ++ bought)
    buy!(b, securities.traded, [quantity: "25", price: "40"] ++ bought)

    c = base_world(name: "C", currency: "EUR")
    deposit!(c, "10000", ~D[2026-01-02])
    buy!(c, securities.eur, quantity: "10", price: "120", date: ~D[2026-01-09])
    deliver_untraded!(c, securities.unpriced, "7", date: ~D[2026-01-10])

    krone = further_depot(c, "Krone", "NOK")
    deposit!(krone, "5000", ~D[2026-01-02], currency: "NOK")
    bought = [date: ~D[2026-01-11], currency: "NOK"]
    buy!(krone, securities.nok, [quantity: "15", price: "210"] ++ bought)

    p = base_world(name: "P", currency: "GBX")
    deposit!(p, "100000", ~D[2026-01-02], currency: "GBX")
    bought_across!(p, securities.eur, "5", "100", "40000", ~D[2026-01-06])
    bought_across!(p, securities.usd, "3", "50", "9600", ~D[2026-01-07])

    for {key, close} <- [eur: "131.25", usd: "94.60", gbx: "1310.5", nok: "225.75"],
        do: put_quote!(securities[key], ~D[2026-06-30], close)

    # Both from before the splits: 100 and 40 for a unit of today.
    put_quote!(securities.split, ~D[2026-02-15], "200")
    put_quote!(securities.split_twice, ~D[2026-01-15], "300")

    %{
      portfolios: %{
        "A" => a.portfolio,
        "B" => b.portfolio,
        "C" => c.portfolio,
        "P" => p.portfolio,
        "the empty one" => portfolio!("Empty")
      },
      securities: securities,
      unheld: create_security!(name: "Fund unheld", ticker: nil, currency: "NOK")
    }
  end

  # Bought in the security's currency, `settled` in the account's.
  defp bought_across!(world, security, quantity, price, settled, date) do
    cross_trade!(world, security,
      quantity: quantity,
      price: price,
      settled: settled,
      gross: settled,
      date: date
    )
  end

  # The holdings by the letter of their portfolio and the key of their
  # security, whichever read they come from.
  defp keyed(rows, letter, securities) do
    keys = Map.new(securities, fn {key, security} -> {security.id, key} end)
    Map.new(rows, &{{letter, keys[&1.security_id]}, &1})
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the market data a page needs loaded once per read and reused by
  # every valuation and allocation in it,
  # so that opening the dashboard stops asking the database the same questions
  # hundreds of times, without any number on the page changing.
  #
  # Acceptance criteria (ADR-0035 hard requirements 1 and 4):
  # - Every read answers with a shared context exactly what it answers alone,
  #   scale of the decimals included, whichever context it is handed: one of
  #   every portfolio, of one, of one security and of nothing. What a context
  #   lacks is looked up, never read as absent.
  # - So do a portfolio kept in pence, one without an account, base currencies
  #   no context covers, holdings split since their last close, and a security
  #   nobody holds.
  # - Through the context a holding priced by its own buy still says so, and
  #   one without a price or without a rate still says which of them it lacks:
  #   a key the context does not hold is never read as "no price".
  test "every read answers with a shared context what it answers alone", w do
    %{portfolios: %{"A" => a, "P" => pence} = portfolios, securities: securities} = w
    tree = tree!("Strategy")
    [core, satellite] = Enum.map(["Core", "Satellite"], &category!(tree, &1))

    for {key, security} <- securities,
        do: assign!(security, if(key in [:eur, :usd], do: core, else: satellite))

    for {_letter, portfolio} <- portfolios,
        do: put_targets!(%{portfolio: portfolio}, [{core, "0.7"}, {satellite, "0.3"}])

    instance_wide = PricingContext.for_all_portfolios("EUR")

    contexts = [
      {"every portfolio", instance_wide},
      {"portfolio A", PricingContext.for_portfolio(a.id, "EUR")},
      {"one security", PricingContext.for_securities([securities.eur.id])},
      {"nothing", PricingContext.for_securities([])}
    ]

    whole =
      for base <- ["EUR", "CHF"] do
        {"the whole instance in #{base}", &Valuation.for_view(nil, [base_currency: base] ++ &1)}
      end ++ [{"the holdings by security", &Valuation.holdings_by_security/1}]

    per_portfolio =
      for {letter, %{id: id}} <- portfolios,
          {name, read} <- [
            {"valuation", &Valuation.for_portfolio(id, &1)},
            {"allocation", &Allocation.for_portfolio(id, tree.id, &1)}
          ],
          do: {"the #{name} of #{letter}", read}

    rebased =
      for base <- ["GBX", "NOK"] do
        {"the valuation of A in #{base}",
         &Valuation.for_portfolio(a.id, [base_currency: base] ++ &1)}
      end

    per_security =
      for {key, %{id: id}} <- Map.put(securities, :unheld, w.unheld),
          bases <- [["EUR"], ["EUR", "USD", "GBX", "CHF", "NOK"]] do
        {"the status of #{key} in #{Enum.join(bases, " and ")}",
         &Valuation.security_status(id, bases, &1)}
      end

    answers =
      for {name, read} <- whole ++ per_portfolio ++ rebased ++ per_security,
          do: {name, read, read.([])}

    differing =
      for {name, read, alone} <- answers,
          {covers, context} <- contexts,
          read.(pricing_context: context) != alone,
          do: {name, "handed the context of " <> covers}

    assert differing == []

    # The same answers in figures: 12116.975 in A, 1946 USD in B, 1312.5 in C
    # and in P 5 x 131.25 EUR and 3 x 94.60 USD, a euro being 80 pence.
    shared = Valuation.for_view(nil, base_currency: "EUR", pricing_context: instance_wide)
    assert digits(shared.total_value) == "15869.565"
    in_pence = Valuation.for_portfolio(pence.id, pricing_context: instance_wide)
    assert digits(in_pence.total_value) == "70663.2"

    said =
      for {{_, key}, position} <- keyed(shared.positions, nil, securities) do
        {key, digits(position.latest_price), position.price_currency, position.price_source,
         if(position.valued, do: :valued, else: position.unvalued_reason)}
      end

    assert Enum.sort(said) == [
             {:eur, "131.25", "EUR", :quote, :valued},
             {:gbx, "1310.5", "GBX", :quote, :valued},
             {:nok, "225.75", "NOK", :quote, :missing_fx},
             {:split, "100", "EUR", :quote, :valued},
             {:split_twice, "40", "USD", :quote, :valued},
             {:traded, "40", "USD", :trade, :valued},
             {:unpriced, nil, "EUR", nil, :no_price},
             {:usd, "94.6", "USD", :quote, :valued}
           ]

    cash = Enum.map(shared.cash_balances, &{&1.currency, &1.valued, digits(&1.base_value)})

    assert Enum.sort(cash) == [
             {"EUR", true, "40876.825"},
             {"EUR", true, "8800"},
             {"GBX", true, "630"},
             {"NOK", false, nil},
             {"USD", true, "14480"}
           ]

    unheld = Valuation.security_status(w.unheld.id, ["EUR"], pricing_context: instance_wide)
    assert {unheld.price_currency, unheld.unvalued_reason} == {"NOK", :no_price}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a read handed market data that does not cover what it needs to look
  # the rest up itself,
  # so that a narrower context can never turn a priced position into an
  # unvalued one or a stored rate into a missing one.
  #
  # Acceptance criteria:
  # - A context says that it lacks a portfolio's positions, cash accounts or
  #   balances, a security, its quote or its price. The table above holds that
  #   the read then answers the same.
  # - A holding outside the context that only its own buy prices is still
  #   priced by it.
  test "what a context does not cover is looked up, not guessed", w do
    %{portfolios: %{"A" => a, "B" => b, "C" => c}, securities: securities} = w
    only_a = PricingContext.for_portfolio(a.id, "EUR")
    only_eur = PricingContext.for_securities([securities.eur.id])

    assert Enum.uniq([
             PricingContext.positions(only_a, b.id),
             PricingContext.cash_accounts(only_a, b.id),
             PricingContext.cash_balances(only_a, b.id),
             PricingContext.security(only_a, securities.traded.id),
             PricingContext.quote_row(only_a, securities.traded.id),
             PricingContext.price(only_a, securities.traded.id),
             PricingContext.positions(only_eur, c.id),
             PricingContext.cash_accounts(only_eur, c.id),
             PricingContext.cash_balances(only_eur, :all)
           ]) == [:miss]

    held = Valuation.for_portfolio(b.id, pricing_context: only_a).positions
    traded = keyed(held, "B", securities)[{"B", :traded}]
    assert {traded.price_source, traded.valued} == {:trade, true}
  end

  # User story:
  # As a local portfolio maintainer reading the holdings beside the total they
  # add up to,
  # I want a holding's row priced and converted as the valuation does it,
  # so that the holdings read, which takes no context, never states another
  # price, source or worth than the total counts (ADR-0010, ADR-0033).
  test "a holding's row has the price and the worth the valuation counts", w do
    # {price, source, worth in the portfolio's currency}
    table = %{
      {"A", :eur} => {"131.25", :quote, "5250"},
      {"A", :usd} => {"94.6", :quote, "2270.4"},
      {"A", :gbx} => {"1310.5", :quote, "196.575"},
      {"A", :split} => {"100", :quote, "2000"},
      {"A", :split_twice} => {"40", :quote, "2400"},
      {"B", :usd} => {"94.6", :quote, "946"},
      {"B", :traded} => {"40", :trade, "1000"},
      {"C", :eur} => {"131.25", :quote, "1312.5"},
      {"C", :nok} => {"225.75", :quote, nil},
      {"C", :unpriced} => {nil, nil, nil},
      {"P", :eur} => {"131.25", :quote, "52500"},
      {"P", :usd} => {"94.6", :quote, "18163.2"}
    }

    counted =
      for {letter, portfolio} <- w.portfolios,
          {key, position} <-
            keyed(Valuation.for_portfolio(portfolio.id).positions, letter, w.securities),
          into: %{} do
        {key,
         {digits(position.latest_price), position.price_source, digits(position.market_value)}}
      end

    assert counted == table

    stated =
      for {letter, portfolio} <- w.portfolios,
          {key, row} <-
            keyed(Ledger.holdings_for_portfolio(portfolio.id), letter, w.securities),
          into: %{} do
        # What was paid and what it returned since, both in that currency.
        worth = row.decomposed && Decimal.add(row.base_cost, row.total_return_base_abs)
        {key, {digits(row.latest_price), row.price_source, digits(worth || nil)}}
      end

    assert stated == table
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the shared market data to live for one read,
  # so that a page never counts at a price an earlier page loaded: nothing is
  # stored, so nothing can go stale (ADR-0035).
  test "the next read sees a newer price and rate, the read before keeps its own", w do
    %{id: id} = w.portfolios["A"]
    worth = &digits(Valuation.for_portfolio(id, &1).total_value)
    earlier = PricingContext.for_all_portfolios("EUR")
    assert worth.(pricing_context: earlier) == "12116.975"

    put_quote!(w.securities.eur, ~D[2026-07-01], "140")
    put_rate!("USD", ~D[2026-04-18], "1.2")

    # 40 x 140, 2838 and 3000 USD at 1.2, the pence and the 2000 as before.
    assert worth.([]) == "12661.575"
    assert worth.(pricing_context: PricingContext.for_all_portfolios("EUR")) == "12661.575"
    assert worth.(pricing_context: earlier) == "12116.975"
  end

  # Without this the equal answers above would also hold if every lookup fell
  # back to the query the context is meant to replace: nothing would be saved,
  # and nothing would say so.
  test "the instance-wide context covers every held security, account and currency", w do
    context = PricingContext.for_all_portfolios("EUR")

    covered =
      for {key, %{id: id}} <- w.securities, into: %{} do
        assert {:ok, %{id: ^id}} = PricingContext.security(context, id)
        assert {:ok, quote} = PricingContext.quote_row(context, id)
        assert {:ok, price} = PricingContext.price(context, id)
        # Loaded with the others, a close is the one the single read answers.
        assert {key, quote} == {key, Quotes.adjusted_latest(id)}
        {key, {digits(quote && quote.close), digits(price && price.close)}}
      end

    # The newest close, and the price it or the own buy gives.
    assert covered == %{
             eur: {"131.25", "131.25"},
             usd: {"94.6", "94.6"},
             gbx: {"1310.5", "1310.5"},
             nok: {"225.75", "225.75"},
             split: {"100", "100"},
             split_twice: {"40", "40"},
             traded: {nil, "40"},
             unpriced: {nil, nil}
           }

    for {_letter, %{id: id}} <- w.portfolios do
      assert {:ok, _held} = PricingContext.positions(context, id)
      assert {:ok, _accounts} = PricingContext.cash_accounts(context, id)
      assert {:ok, _balances} = PricingContext.cash_balances(context, id)
    end

    assert {:ok, usd} = PricingContext.rate(context, "USD", "EUR")
    assert digits(usd) == "0.8"
    # Covered, and there is none.
    assert PricingContext.rate(context, "NOK", "EUR") == {:error, :no_rate}
    assert MapSet.member?(context.currencies, "NOK")
  end
end
