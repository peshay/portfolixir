defmodule Portfolixir.Portfolios.ViewValuationTest do
  # What a view, or everything, is worth across the portfolios (ADR-0024):
  # every account counted once, each position priced and converted as its own
  # portfolio's valuation does. How a position gets its price is
  # `valuation_test.exs`.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      deposit!: 4,
      further_depot: 2,
      further_depot: 3,
      put_quote!: 3,
      put_rate!: 3,
      view!: 2
    ]

  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Portfolios.Valuation

  @no_overlap %{overlapping?: false, securities_account_ids: [], cash_account_ids: []}

  # Files a world's depot and cash account in `buckets`.
  defp file!(%{depot: depot, cash: cash}, buckets) do
    ids = Enum.map(buckets, & &1.id)
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, ids)
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, ids)
  end

  # Portfolios partition the accounts, so their valuations under one scope add
  # up to that scope's worth over all of them, each account once.
  defp sum_over(worlds, opts) do
    worlds
    |> Enum.map(&Valuation.for_portfolio(&1.portfolio.id, opts).total_with_cash)
    |> Enum.reduce(&Decimal.add/2)
  end

  defp totals(valuation),
    do:
      Enum.map(
        [valuation.total_value, valuation.total_cash, valuation.total_with_cash],
        &digits/1
      )

  # User story (ADR-0024 story 1):
  # As a local portfolio maintainer,
  # I want a view's total wealth computed across all portfolios with each
  # account counted once,
  # so that views become the trustworthy aggregation scope of the app.
  #
  # Acceptance criteria:
  # - A depot and a cash account in two buckets of the view count once, and the
  #   view names them as its overlap; a bucket outside the view makes none.
  # - A view is worth what the portfolios are worth under it, added up, dollars
  #   through the EUR hub and a trade's price included.
  # - A view that holds every account of a portfolio changes no figure of it.
  test "a view counts each of its accounts once, over all portfolios" do
    alpha = base_world(name: "Alpha")
    dollars = further_depot(alpha, "Dollar", "USD")
    beta = base_world(name: "Beta")

    quoted = create_security!(name: "Quoted Co.", ticker: nil)
    dollar = create_security!(name: "Dollar Co.", ticker: nil, currency: "USD")
    traded = create_security!(name: "Trade-Priced Co.", ticker: nil)

    # A day of this module's own: another async file that stored the same one
    # would wait for this test to end (#1018).
    put_rate!("USD", ~D[2026-05-11], "1.25")

    deposit!(alpha, "300", ~D[2026-01-01])
    buy!(alpha, quoted, quantity: "10", price: "10")
    deposit!(dollars, "1500", ~D[2026-01-01], currency: "USD")
    buy!(dollars, dollar, quantity: "10", price: "100", currency: "USD")
    deposit!(beta, "300", ~D[2026-01-01])
    buy!(beta, traded, quantity: "4", price: "25")

    mine = bucket!("Mine")
    household = bucket!("Household")
    file!(alpha, [mine, household])
    file!(dollars, [household])
    file!(beta, [household])

    prices = %{quoted.id => Decimal.new("10"), dollar.id => Decimal.new("100")}

    # Alpha 100 and 200, its dollars 1000 and 500 at 1.25, Beta 100 and 200;
    # with Alpha's accounts counted twice the first would be 2100.
    views = [
      {"both buckets", view!("Both", [mine, household]), ~w(1000 800 1800),
       %{
         overlapping?: true,
         securities_account_ids: [alpha.depot.id],
         cash_account_ids: [alpha.cash.id]
       }},
      {"the wide bucket", view!("Household", [household]), ~w(1000 800 1800), @no_overlap},
      {"the narrow bucket", view!("Mine", [mine]), ~w(100 200 300), @no_overlap}
    ]

    for {name, view, worth, overlap} <- views do
      valuation = Valuation.for_view(view.id, prices: prices)

      assert {name, totals(valuation), valuation.overlap} == {name, worth, overlap}
      assert {name, valuation.view_id, valuation.base_currency} == {name, view.id, "EUR"}

      in_portfolios = sum_over([alpha, beta], prices: prices, view: view.id)
      assert {name, digits(in_portfolios)} == {name, List.last(worth)}
    end

    [{_name, both, _worth, _overlap} | _rest] = views
    valuation = Valuation.for_view(both.id, prices: prices)

    # Each position once, its weight the share of the view's securities.
    assert Enum.sort(
             for row <- valuation.positions do
               {row.securities_account_id, row.security_id, row.price_source,
                digits(row.market_value), digits(row.weight)}
             end
           ) ==
             Enum.sort([
               {alpha.depot.id, quoted.id, :quote, "100", "0.1"},
               {dollars.depot.id, dollar.id, :quote, "800", "0.8"},
               {beta.depot.id, traded.id, :trade, "100", "0.1"}
             ])

    assert valuation.trade_priced_count == 1

    assert Valuation.for_portfolio(alpha.portfolio.id, prices: prices, view: both.id) ==
             Valuation.for_portfolio(alpha.portfolio.id, prices: prices)
  end

  # User story (ADR-0024 story 1; #406, owner decision 2026-07-31):
  # As a local portfolio maintainer,
  # I want everything I hold valued as one scope, each position at the same
  # price whichever surface reads it,
  # so that the instance's total needs no catch-all view, and a position
  # delivered into one portfolio but traded in another is worth the same
  # everywhere.
  #
  # Acceptance criteria:
  # - Without a view the total is the sum of the portfolios' own totals, with
  #   the cash quote over it and no overlap.
  # - A security without a quote is priced by its latest trade in any portfolio:
  #   in every portfolio's rows, in the portfolio that has no trade of it, and
  #   in the read per security.
  test "everything is the sum of the portfolios, a trade in one pricing the other" do
    alpha = base_world(name: "Alpha")
    beta = base_world(name: "Beta")
    quoted = create_security!(name: "Quoted Co.", ticker: nil)
    ghost = create_security!(name: "Ghost Co.", ticker: nil)

    deposit!(alpha, "300", ~D[2026-01-01])
    buy!(alpha, quoted, quantity: "10", price: "10")
    # Held in Alpha without any price of its own there; traded in Beta.
    deliver_untraded!(alpha, ghost, "7", date: ~D[2026-01-02])

    deposit!(beta, "500", ~D[2026-01-01])
    buy!(beta, quoted, quantity: "5", price: "20")
    buy!(beta, ghost, quantity: "2", price: "30")
    put_quote!(quoted, ~D[2026-01-05], "10")

    everything = Valuation.for_view(nil)

    row = fn position ->
      {position.securities_account_id, position.security_id, position.price_source,
       digits(position.market_value)}
    end

    of_alpha = [
      {alpha.depot.id, quoted.id, :quote, "100"},
      {alpha.depot.id, ghost.id, :trade, "210"}
    ]

    of_beta = [{beta.depot.id, quoted.id, :quote, "50"}, {beta.depot.id, ghost.id, :trade, "60"}]

    assert Enum.sort(Enum.map(everything.positions, row)) == Enum.sort(of_alpha ++ of_beta)
    assert {everything.trade_priced_count, everything.unvalued_count} == {2, 0}

    for {world, rows} <- [{alpha, of_alpha}, {beta, of_beta}] do
      alone = Valuation.for_portfolio(world.portfolio.id)
      assert Enum.sort(Enum.map(alone.positions, row)) == Enum.sort(rows)
      assert alone.unvalued_count == 0
    end

    # Cash 200 in Alpha, 340 in Beta.
    assert totals(everything) == ~w(420 540 960)
    assert digits(everything.cash_quote) == "0.5625"
    assert digits(sum_over([alpha, beta], [])) == "960"
    assert {everything.view_id, everything.overlap} == {nil, @no_overlap}

    held =
      for {id, held} <- Valuation.holdings_by_security(),
          into: %{},
          do: {id, {held.valued, digits(held.market_value)}}

    assert held == %{quoted.id => {true, "150"}, ghost.id => {true, "270"}}
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 2):
  # As the operator who asks what the wealth consists of,
  # I want the valuation to answer its parts per asset class and the cash,
  # so that the bar, its legend and the agent read one composition that adds up
  # to the total beside it.
  #
  # Acceptance criteria:
  # - With every class held, one of them in dollars, and a security without a
  #   class, the parts and the cash add up to the total with cash to the cent,
  #   and the classes alone to the securities' total.
  # - A security in two depots is one position of its class, its values summed;
  #   one whose class only its name says is in that class.
  # - An account below zero lowers the cash, not the classes' values, and every
  #   share is of the same total.
  # - A position without a price is counted and in no part.
  # - A view answers the parts of what it holds.
  test "a view's worth is its asset classes and its cash, to the cent" do
    first = base_world(name: "Parts")
    second = further_depot(first, "Second")
    credit = further_depot(first, "Credit")
    # A day of this module's own, as above.
    put_rate!("USD", ~D[2026-05-12], "1.17")

    held =
      for {code, i} <- Enum.with_index(AssetClasses.codes(), 1), into: %{} do
        currency = if code == "commodity", do: "USD", else: "EUR"
        security = create_security!(name: "Part #{i}", asset_class: code, currency: currency)
        deliver_untraded!(first, security, "3", date: ~D[2026-01-02])
        put_quote!(security, ~D[2026-01-05], "#{100 * i}.37")
        {code, security}
      end

    deliver_untraded!(second, held["etf"], "4", date: ~D[2026-01-02])
    named = create_security!(name: "Synthetic World UCITS ETF", asset_class: nil)
    unnamed = create_security!(name: "Part 98", asset_class: nil)
    dark = create_security!(name: "Part 99", asset_class: "crypto")
    for security <- [named, unnamed, dark], do: deliver_untraded!(first, security, "1", [])
    for security <- [named, unnamed], do: put_quote!(security, ~D[2026-01-05], "11.11")

    stated_balance!(first.cash, "900.55", ~D[2026-01-03])
    stated_balance!(credit.cash, "-400.10", ~D[2026-01-03])

    valuation = Valuation.for_view(nil)
    %{classes: classes, cash: cash} = parts = valuation.by_asset_class

    assert Enum.sort(Enum.map(classes, & &1.asset_class)) ==
             Enum.sort([nil | AssetClasses.codes()])

    sum = fn values -> values |> Enum.reduce(&Decimal.add/2) |> Decimal.round(2) |> digits() end
    in_classes = Enum.map(classes, & &1.value)

    assert sum.(in_classes) == sum.([valuation.total_value])
    assert sum.([cash.value | in_classes]) == sum.([valuation.total_with_cash])
    assert digits(cash.value) == "500.45"

    by_class = Map.new(classes, &{&1.asset_class, &1})
    # Seven of the second class at 200.37 and the one its name files there.
    assert {digits(by_class["etf"].value), by_class["etf"].position_count} == {"1413.7", 2}
    assert {digits(by_class[nil].value), by_class[nil].position_count} == {"11.11", 1}
    assert by_class["crypto"].position_count == 1
    assert parts.unvalued_position_count == 1

    # 3 at 700.37 dollars and 1.17 to the euro.
    assert by_class["commodity"].value |> Decimal.round(2) |> digits() == "1795.82"

    for %{value: value, share: share} <- [cash | classes] do
      assert digits(share) == digits(Decimal.div(value, valuation.total_with_cash))
    end

    bucket = bucket!("Second")
    file!(second, [bucket])

    assert %{classes: [%{asset_class: "etf", position_count: 1} = only], cash: none} =
             Valuation.for_view(view!("Second", [bucket]).id).by_asset_class

    assert {digits(only.value), digits(only.share), digits(none.value)} == {"801.48", "1", "0"}
  end

  # User story (ADR-0024 story 1):
  # As a local portfolio maintainer,
  # I want per-position bucket overrides honored in the cross-portfolio scope,
  # so that a position deliberately re-tagged out of a view never leaks back in.
  #
  # Acceptance criteria:
  # - A position's own bucket wins over its depot's: the position is in the view
  #   of its bucket, without the cash, and out of the depot's.
  test "a position filed on its own leaves its depot's view" do
    world = base_world(name: "Alpha")
    kept = create_security!(name: "Kept Co.", ticker: nil)
    moved = create_security!(name: "Moved Co.", ticker: nil)

    deposit!(world, "500", ~D[2026-01-01])
    buy!(world, kept, quantity: "1", price: "100")
    buy!(world, moved, quantity: "1", price: "100")

    household = bucket!("Household")
    side = bucket!("Side")
    file!(world, [household])
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, moved, [side.id])

    for {bucket, security, worth} <- [
          {household, kept, ~w(100 300 400)},
          {side, moved, ~w(100 0 100)}
        ] do
      valuation = Valuation.for_view(view!("Filed", [bucket]).id)

      assert {bucket.name, Enum.map(valuation.positions, & &1.security_id), totals(valuation)} ==
               {bucket.name, [security.id], worth}
    end
  end

  # User story (#1091, the screen half):
  # As a local portfolio maintainer reading the classification screen under a
  # view,
  # I want each security's quantity and value to be what the view holds,
  # so that "Positions" and "Value" agree with the view's category result beside
  # them.
  #
  # Acceptance criteria:
  # - Only what the view holds counts; a security it holds none of is absent.
  # - A security in two depots of the view is one entry: the summed quantity and
  #   the summed value in EUR.
  # - A security the view cannot convert keeps its quantity and has no value, so
  #   that the screen shows a dash instead of a smaller number.
  # - It says when the view matches no account at all, and an unknown view is an
  #   error, as for the view's valuation.
  test "a view's holdings are its positions by security, in EUR" do
    first = base_world(name: "Holdings")
    second = further_depot(first, "Second")
    outside = further_depot(first, "Outside")
    dollars = base_world(name: "Dollar Holdings", currency: "USD")

    ash = create_security!(name: "Ashgrove Fund", ticker: nil)
    birch = create_security!(name: "Birchline AG", ticker: nil)
    cedar = create_security!(name: "Cedarpoint Ltd", ticker: nil)
    dunmore = create_security!(name: "Dunmore Inc", ticker: nil, currency: "USD")

    buy!(first, ash, quantity: "4", price: "10")
    buy!(second, ash, quantity: "6", price: "12")
    buy!(outside, birch, quantity: "3", price: "50")
    buy!(first, cedar, quantity: "2", price: "30")
    # No rate for the dollar is stored.
    buy!(dollars, dunmore, quantity: "5", price: "20", currency: "USD")

    bucket = bucket!("In")

    # Depots alone, none of their cash accounts: the view still matches.
    for %{depot: depot} <- [first, second, dollars],
        do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [bucket.id])

    prices = %{ash.id => Decimal.new("15"), birch.id => Decimal.new("55")}

    assert {:ok, %{holdings: holdings, matches_no_accounts: false}} =
             Valuation.holdings_by_security_for_view(view!("In", [bucket]).id, prices: prices)

    rows =
      for {id, held} <- holdings, into: %{} do
        {id,
         {digits(held.quantity), held.valued, digits(held.market_value), held.price_source,
          held.unvalued_reason}}
      end

    assert rows == %{
             ash.id => {"10", true, "150", :quote, nil},
             cedar.id => {"2", true, "60", :trade, nil},
             dunmore.id => {"5", false, nil, :trade, :missing_fx}
           }

    assert Valuation.holdings_by_security_for_view(view!("Nothing", [bucket!("Empty")]).id) ==
             {:ok, %{holdings: %{}, matches_no_accounts: true}}

    assert Valuation.holdings_by_security_for_view(-1) == {:error, :view_not_found}
    assert Valuation.for_view(-1) == {:error, :view_not_found}
  end
end
