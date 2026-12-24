defmodule Portfolixir.Portfolios.CategoryResultTest do
  # What a category cost, is worth and has made, at every scope the roll-up is
  # read at. Every name and amount is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deliver_untraded!: 3,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_rate!: 3,
      tree!: 1,
      view!: 2,
      view_over!: 2
    ]

  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.CategoryResult
  alias Portfolixir.Portfolios.Valuation

  # User story (#712, ADR-0041 §§1-4):
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want each category in my tree to state what it cost me, what it is worth
  # now and what it has made,
  # so that "how is my Core doing?" is answered where the positions already sit
  # side by side, instead of by me adding up rows.
  #
  # Acceptance criteria:
  # - Per category: invested (Σ base-currency cost), current value, result in
  #   base currency, and result as a percentage of invested. A category
  #   without members states zeroes and no percentage.
  # - The figure is a statement about the CURRENT COMPOSITION -- no period, no
  #   membership basis, no as-of. That one line is the whole computation basis
  #   (ADR-0041 §1), and it travels with the payload.
  # - The category expands to the member positions that produced it, each with
  #   its own contribution (§3): the aggregate and the expansion ship together.
  # - A parent rolls up from the members of the level below it (§2).
  # - A member whose result is not derivable is left out of both sides of the
  #   sum and named with its reason, never counted as zero (§4).
  describe "money-weighted category roll-up (#712)" do
    test "rolls invested, value and result up from the members" do
      world = world_with_tree()
      alpha = filed!("Alpha AG", world.core)
      beta = filed!("Beta AG", world.core)

      deposit!(world, "10000", ~D[2026-01-01])
      buy!(world, alpha, quantity: "10", price: "100")
      buy!(world, beta, quantity: "10", price: "50")

      {:ok, result} =
        CategoryResult.for_portfolio(world.portfolio.id, world.tree.id,
          prices: prices([{alpha, "150"}, {beta, "40"}])
        )

      # THE risk-tier property (ADR-0041 §2, and the single most likely way to
      # ship a plausible wrong number here): the percentage is Σ result ÷ Σ
      # invested, 400 / 1500, NEVER the mean of the members' percentages,
      # which would be 0.15.
      assert row(result, world.core) == {"1500", "1900", "400", "0.266667", "2 of 2"}

      assert positions(result, world.core) == [
               {"Alpha AG", "10", "1000", "1500", "500", "0.5"},
               {"Beta AG", "10", "500", "400", "-100", "-0.2"}
             ]

      assert excluded(result, world.core) == []

      # No invested capital means no percentage to state -- not a zero
      # percentage, which would claim the category is flat.
      assert row(result, world.satellite) == {"0", "0", "0", nil, "0 of 0"}
      assert positions(result, world.satellite) == []

      assert result.basis == "current_composition"
    end

    test "a parent reconstructs from the level below it" do
      world = base_world()
      tree = tree!("Strategy")
      equities = category!(tree, "Equities")
      europe = category!(tree, "Europe", parent_id: equities.id)
      usa = category!(tree, "USA", parent_id: equities.id)
      eu = filed!("Euro AG", europe)
      us = filed!("States AG", usa)

      deposit!(world, "10000", ~D[2026-01-01])
      buy!(world, eu, quantity: "10", price: "100")
      buy!(world, us, quantity: "10", price: "50")

      {:ok, result} =
        CategoryResult.for_portfolio(world.portfolio.id, tree.id,
          prices: prices([{eu, "120"}, {us, "40"}])
        )

      assert row(result, europe) == {"1000", "1200", "200", "0.2", "1 of 1"}
      assert row(result, usa) == {"500", "400", "-100", "-0.2", "1 of 1"}

      # The parent is the sum of the level below it on BOTH sides of the
      # ratio, so its percentage is 100 / 1500, NOT the mean of its children's
      # +20 % and -20 %, which would read as 0 % and hide a real gain.
      assert row(result, equities) == {"1500", "1600", "100", "0.066667", "2 of 2"}
    end

    test "a security filed in no category is in no row and in no list" do
      world = world_with_tree()
      filed = filed!("Filed AG", world.core)
      loose = create_security!(name: "Loose AG")
      dark = create_security!(name: "Loose Dark AG")

      deposit!(world, "10000", ~D[2026-01-01])
      buy!(world, filed, quantity: "10", price: "100")
      buy!(world, loose, quantity: "10", price: "100")
      # No price at all: filed, it would be named as left out.
      deliver_untraded!(world, dark, "10")

      {:ok, result} =
        CategoryResult.for_portfolio(world.portfolio.id, world.tree.id,
          prices: prices([{filed, "150"}, {loose, "150"}])
        )

      assert [{"Filed AG", _, _, _, _, _}] = positions(result, world.core)
      assert row(result, world.core) == {"1000", "1500", "500", "0.5", "1 of 1"}
      assert row(result, world.satellite) == {"0", "0", "0", nil, "0 of 0"}
      assert result.excluded_members == []
    end

    # ADR-0033: a position whose base-currency decomposition is unavailable is
    # the OTHER exclusion path (§4), distinct from having no price at all.
    test "a priced member without a base-currency result is excluded and named with its reason" do
      world = world_with_tree()
      no_leg = filed!("No Leg Inc", world.core, currency: "USD")
      no_rate = filed!("No Rate Inc", world.core, currency: "USD")

      deposit!(world, "10000", ~D[2026-01-01])
      # Booked in EUR alone: its cost in USD is not known.
      buy!(world, no_leg, quantity: "10", price: "100")
      # Its cost is known in both currencies, but no rate converts today's price.
      cross_trade!(world, no_rate,
        quantity: "10",
        price: "110",
        settled: "1000",
        gross: "1000",
        date: ~D[2026-01-02]
      )

      {:ok, result} =
        CategoryResult.for_portfolio(world.portfolio.id, world.tree.id,
          prices: prices([{no_leg, "150"}, {no_rate, "150"}]),
          fx_rates: %{}
        )

      assert excluded(result, world.core) == [
               {"No Leg Inc", :missing_native_cost},
               {"No Rate Inc", :missing_fx}
             ]

      assert row(result, world.core) == {"0", "0", "0", nil, "0 of 2"}
    end
  end

  # User story (#901; ADR-0041 §1, ADR-0051 §6):
  # As the operator's agent reading the category result,
  # I want it at the scopes the performance family reads — one portfolio,
  # narrowed by a view, or a view across every portfolio —
  # so that "how is Core doing in my retirement view?" is one read, not a
  # join of holdings to buckets I would do myself.
  #
  # Acceptance criteria:
  # - for_portfolio/3 with `view:` rolls up only that portfolio's positions
  #   matching the view; without it the result is unchanged.
  # - for_view/3 rolls up the positions matching the view across every
  #   portfolio, each account once, in EUR: a member whose cost was not paid
  #   in EUR is excluded and named (missing_base_cost), never summed across
  #   currencies.
  # - A member a non-EUR portfolio already excludes for another reason keeps
  #   that reason: missing_base_cost names only a cost known, but not in EUR.
  # - The result states its scope, its view and its base currency; an
  #   unknown classification or view is refused, and a portfolio that no
  #   longer exists (deleted between the API's lookup and the read) rolls up
  #   nothing and names no currency instead of failing.
  describe "the view scope (#901)" do
    test "narrows one portfolio to the positions matching a view" do
      world = world_with_tree()

      other =
        Map.merge(world, add_depot(world.portfolio, depot_name: "Other", cash_name: "Other"))

      view = view_over!([world.depot], [])
      alpha = filed!("Alpha AG", world.core)
      beta = filed!("Beta AG", world.core)

      for account <- [world, other], do: deposit!(account, "10000", ~D[2026-01-01])
      buy!(world, alpha, quantity: "10", price: "100")
      buy!(other, beta, quantity: "10", price: "50")
      prices = prices([{alpha, "150"}, {beta, "40"}])

      {:ok, scoped} =
        CategoryResult.for_portfolio(world.portfolio.id, world.tree.id,
          view: view.id,
          prices: prices
        )

      # Only the view's depot, which holds Alpha.
      assert row(scoped, world.core) == {"1000", "1500", "500", "0.5", "1 of 1"}
      assert [{"Alpha AG", _, _, _, _, _}] = positions(scoped, world.core)
      assert scope(scoped) == {:portfolio, world.portfolio.id, view.id, "EUR"}

      {:ok, unscoped} =
        CategoryResult.for_portfolio(world.portfolio.id, world.tree.id, prices: prices)

      assert row(unscoped, world.core) == {"1500", "1900", "400", "0.266667", "2 of 2"}
      assert scope(unscoped) == {:portfolio, world.portfolio.id, nil, "EUR"}
    end

    test "rolls a view up across every portfolio, each account once, in EUR" do
      first = world_with_tree()
      second = base_world(name: "Second")
      outside = base_world(name: "Outside")
      dollar = base_world(name: "Dollar", currency: "USD")
      view = view_over!([first.depot, second.depot, dollar.depot], [])

      alpha = filed!("Alpha AG", first.core)
      yankee = filed!("Yankee Inc", first.core, currency: "USD")

      for world <- [first, second, outside], do: deposit!(world, "10000", ~D[2026-01-01])
      deposit!(dollar, "10000", ~D[2026-01-01], currency: "USD")

      buy!(first, alpha, quantity: "10", price: "100")
      buy!(second, alpha, quantity: "5", price: "200")
      # Outside the view: never counted.
      buy!(outside, alpha, quantity: "100", price: "1")
      # Paid in USD: the view's figures are in EUR, so this cost has no EUR
      # amount to add.
      buy!(dollar, yankee, quantity: "3", price: "10", currency: "USD")

      {:ok, result} =
        CategoryResult.for_view(view.id, first.tree.id,
          prices: prices([{alpha, "150"}, {yankee, "12"}])
        )

      assert row(result, first.core) == {"2000", "2250", "250", "0.125", "1 of 2"}

      assert positions(result, first.core) ==
               [{"Alpha AG", "15", "2000", "2250", "250", "0.125"}]

      assert excluded(result, first.core) == [{"Yankee Inc", :missing_base_cost}]

      assert scope(result) == {:view, nil, view.id, "EUR"}
      assert result.basis == "current_composition"
    end

    test "a member already excluded in a non-EUR portfolio keeps its own reason" do
      first = world_with_tree()
      dollar = base_world(name: "Dollar", currency: "USD")
      view = view_over!([dollar.depot], [])

      # A yen security bought in dollars with no yen amount recorded: its
      # cost in its own currency is unknown, so the member is excluded for
      # that, not for its portfolio's currency.
      kyoto = filed!("Kyoto Works", first.core, currency: "JPY")
      deposit!(dollar, "1000", ~D[2026-01-01], currency: "USD")
      buy!(dollar, kyoto, quantity: "4", price: "25", currency: "USD")

      {:ok, result} =
        CategoryResult.for_view(view.id, first.tree.id, prices: prices([{kyoto, "3000"}]))

      assert excluded(result, first.core) == [{"Kyoto Works", :missing_native_cost}]
      assert row(result, first.core) == {"0", "0", "0", nil, "0 of 1"}
    end

    test "a portfolio that does not exist rolls up nothing and names no currency" do
      world = world_with_tree()

      assert {:ok, result} = CategoryResult.for_portfolio(9_999_999, world.tree.id)

      assert scope(result) == {:portfolio, 9_999_999, nil, nil}

      for category <- [world.core, world.satellite] do
        assert row(result, category) == {"0", "0", "0", nil, "0 of 0"}
        assert positions(result, category) == []
      end
    end

    test "an unknown classification or view is refused in every read" do
      world = world_with_tree()
      view = view!("Everything", :all)
      {portfolio, tree, unknown} = {world.portfolio.id, world.tree.id, 9_999_999}

      answers = [
        {"a portfolio, unknown tree", CategoryResult.for_portfolio(portfolio, unknown),
         :not_found},
        {"a view, unknown tree", CategoryResult.for_view(view.id, unknown), :not_found},
        {"every portfolio, unknown tree", CategoryResult.for_all_portfolios(unknown), :not_found},
        {"a portfolio, unknown view",
         CategoryResult.for_portfolio(portfolio, tree, view: unknown), :view_not_found},
        {"a view, unknown view", CategoryResult.for_view(unknown, tree), :view_not_found}
      ]

      assert Enum.reject(answers, fn {_read, answer, error} -> answer == {:error, error} end) ==
               []
    end
  end

  # User story (#1048; pick J10.2 A of board 10, ADR-0041 §1, §2 and §4):
  # As a local portfolio maintainer whose instance has a portfolio outside
  # EUR,
  # I want the classification screen's "Einstand" and "Ergebnis" to add EUR
  # only, and to name a member whose cost was not paid in EUR with that cost,
  # so that "Einstand" and "Ergebnis" add one currency under a cell that
  # promises EUR, the member left out is named instead of silently mixed in,
  # and the screen and the agent's #901 read follow one rule.
  #
  # Acceptance criteria:
  # - for_all_portfolios/2 follows for_view/3's EUR rule: a member held in a
  #   portfolio whose base currency is not EUR leaves both sides of the sum
  #   (missing_base_cost) and is counted in covered_count / member_count; it
  #   is never counted as zero. Its result states base_currency "EUR" and
  #   scope :all.
  # - The result carries the excluded members once each across the tree,
  #   sorted by name, each with the category it is filed under, its reason
  #   and, for a cost not paid in EUR, its native cost -- never converted. A
  #   security held in both kinds of portfolio is excluded whole, its native
  #   costs listing every slice per currency.
  # - On an all-EUR instance every portfolio's cost is added, a security held
  #   twice is one member, and nothing is excluded.
  # - for_view/3 and for_portfolio/3 carry the same list; no figure moves.
  describe "every portfolio, in EUR (#1048)" do
    test "adds every EUR portfolio's cost and shows a security held twice once" do
      first = world_with_tree()
      second = base_world(name: "Second")
      alpha = filed!("Alpha AG", first.core)
      beta = filed!("Beta AG", first.satellite)

      for world <- [first, second], do: deposit!(world, "10000", ~D[2026-01-01])
      buy!(first, alpha, quantity: "10", price: "100")
      buy!(second, alpha, quantity: "5", price: "200.5")
      buy!(first, beta, quantity: "3", price: "33.33")

      {:ok, result} =
        CategoryResult.for_all_portfolios(first.tree.id,
          prices: prices([{alpha, "150.25"}, {beta, "41.2"}])
        )

      assert row(result, first.core) == {"2002.5", "2253.75", "251.25", "0.125468", "1 of 1"}

      assert positions(result, first.core) ==
               [{"Alpha AG", "15", "2002.5", "2253.75", "251.25", "0.125468"}]

      assert row(result, first.satellite) == {"99.99", "123.6", "23.61", "0.236124", "1 of 1"}
      assert result.excluded_members == []
    end

    test "members it cannot add are left out of the sums and named once, with a cost or a reason" do
      world = currency_world()
      kestrel = filed!("Kestrel Systems AG", world.platforms)
      harborline = filed!("Harborline Freight Inc", world.platforms, currency: "USD")
      eastwind = filed!("eastwind Cargo Inc", world.platforms, currency: "USD")
      ashgrove = filed!("Ashgrove Mining Ltd", world.core, currency: "USD")
      brackwater = filed!("Brackwater Dormant AG", world.platforms)

      buy!(world.euro, kestrel, quantity: "10", price: "580")
      buy!(world.dollar, harborline, quantity: "10", price: "150", currency: "USD")
      buy!(world.dollar, eastwind, quantity: "1", price: "10", currency: "USD")
      buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
      # Delivered in, never traded or quoted (#1368): no price at all.
      deliver_untraded!(world.euro, brackwater, "2")

      {:ok, result} =
        CategoryResult.for_all_portfolios(world.tree.id,
          prices:
            prices([
              {kestrel, "756.711"},
              {harborline, "180"},
              {eastwind, "12"},
              {ashgrove, "70"}
            ])
        )

      assert scope(result) == {:all, nil, nil, "EUR"}
      assert result.basis == "current_composition"

      # The EUR member alone, on both sides of the ratio, for the category and
      # its parent: a plain sum would add 5.800,00 EUR and the USD costs.
      assert row(result, world.platforms) ==
               {"5800", "7567.11", "1767.11", "0.304674", "1 of 4"}

      assert row(result, world.growth) == {"5800", "7567.11", "1767.11", "0.304674", "1 of 5"}
      assert row(result, world.core) == {"0", "0", "0", nil, "0 of 1"}
      assert [{"Kestrel Systems AG", _, _, _, _, _}] = positions(result, world.growth)
      assert excluded(result, world.core) == [{"Ashgrove Mining Ltd", :missing_base_cost}]

      # Once across the tree, although each rolls into two rows; sorted
      # without regard to case, the cost in the currency it was paid in.
      assert named(result) == [
               {"Ashgrove Mining Ltd", :missing_base_cost, [{"250", "USD"}]},
               {"Brackwater Dormant AG", :no_usable_price, []},
               {"eastwind Cargo Inc", :missing_base_cost, [{"10", "USD"}]},
               {"Harborline Freight Inc", :missing_base_cost, [{"1500", "USD"}]}
             ]

      assert Enum.map(result.excluded_members, &{&1.security_id, &1.category_id}) == [
               {ashgrove.id, world.core.id},
               {brackwater.id, world.platforms.id},
               {eastwind.id, world.platforms.id},
               {harborline.id, world.platforms.id}
             ]
    end

    test "a security with one slice outside EUR is out whole, with every slice's cost per currency" do
      world = currency_world()
      dollar_two = base_world(name: "Dollar Two", currency: "USD")
      franc = base_world(name: "Franken", currency: "CHF")
      deposit!(dollar_two, "20000", ~D[2026-01-01], currency: "USD")
      deposit!(franc, "20000", ~D[2026-01-01], currency: "CHF")

      # A slice in EUR states its price in the security's currency and what it
      # was settled at.
      slices = [
        {"Crossing Lines Inc", "USD",
         [{world.euro, "10", "110", settled: "1000"}, {world.dollar, "10", "150"}],
         [{"1000", "EUR"}, {"1500", "USD"}]},
        {"Harborline Freight Inc", "USD",
         [{world.dollar, "10", "150"}, {dollar_two, "5", "100.25"}], [{"2001.25", "USD"}]},
        # The result's currency first, although "CHF" sorts before "EUR".
        {"Alpenrand Holding AG", "CHF",
         [{world.euro, "10", "105", settled: "1000"}, {franc, "4", "120.5"}],
         [{"1000", "EUR"}, {"482", "CHF"}]}
      ]

      held =
        for {name, currency, slices, _costs} <- slices do
          security = filed!(name, world.platforms, currency: currency)
          for slice <- slices, do: buy_slice!(security, slice)
          security
        end

      opts = [
        prices: Map.new(held, &{&1.id, Decimal.new("180")}),
        fx_rates: %{"USD" => Decimal.new("0.9"), "CHF" => Decimal.new("0.95")}
      ]

      # On their own, the two EUR slices are covered...
      {:ok, euro} = CategoryResult.for_portfolio(world.euro.portfolio.id, world.tree.id, opts)
      assert {"2000", _, _, _, "2 of 2"} = row(euro, world.platforms)

      # ...but §4 allows no partial sum of a security: the whole row leaves.
      {:ok, result} = CategoryResult.for_all_portfolios(world.tree.id, opts)
      assert row(result, world.platforms) == {"0", "0", "0", nil, "0 of 3"}

      assert named(result) ==
               slices
               |> Enum.map(fn {name, _, _, costs} -> {name, :missing_base_cost, costs} end)
               |> Enum.sort()
    end

    test "the view read and the portfolio read carry the same list, and no figure moves" do
      world = currency_world()
      kestrel = filed!("Kestrel Systems AG", world.platforms)
      harborline = filed!("Harborline Freight Inc", world.platforms, currency: "USD")
      brackwater = filed!("Brackwater Dormant AG", world.platforms)
      buy!(world.euro, kestrel, quantity: "10", price: "580")
      buy!(world.dollar, harborline, quantity: "10", price: "150", currency: "USD")
      deliver_untraded!(world.euro, brackwater, "2")

      opts = [prices: prices([{kestrel, "756.711"}, {harborline, "180"}])]
      everything = view!("Everything", :all)

      {:ok, all} = CategoryResult.for_all_portfolios(world.tree.id, opts)
      {:ok, view} = CategoryResult.for_view(everything.id, world.tree.id, opts)

      # One rule for every scope: the view over every account is the same
      # roll-up, figure for figure, and names the same members.
      assert view.categories == all.categories
      assert view.excluded_members == all.excluded_members

      assert named(view) == [
               {"Brackwater Dormant AG", :no_usable_price, []},
               {"Harborline Freight Inc", :missing_base_cost, [{"1500", "USD"}]}
             ]

      # The portfolio read keeps its own base currency and names what it
      # leaves out, with no cost to state: nothing in it is converted.
      {:ok, euro} = CategoryResult.for_portfolio(world.euro.portfolio.id, world.tree.id, opts)
      assert {"5800", _, _, _, "1 of 2"} = row(euro, world.platforms)
      assert named(euro) == [{"Brackwater Dormant AG", :no_usable_price, []}]

      {:ok, dollar} = CategoryResult.for_portfolio(world.dollar.portfolio.id, world.tree.id, opts)
      assert dollar.base_currency == "USD"
      assert {"1500", _, _, _, "1 of 1"} = row(dollar, world.platforms)
      assert dollar.excluded_members == []
    end
  end

  # User story (#1368; plan R3 and D-4, ADR-0010):
  # As a local portfolio maintainer reading a category's cost and result
  # (and the LLM I connect over MCP, reading the same roll-up),
  # I want a member without a quote valued at its last own trade price, the
  # rule Wealth and the holdings read already use, with its price source
  # named,
  # so that a category's figures add up to what Wealth shows for the same
  # positions instead of silently leaving trade-priced members out.
  #
  # Acceptance criteria:
  # - A member without a quote is covered at its last own trade price, its
  #   price_source :trade; a quoted member's is :quote.
  # - The category's invested, current value and result equal, exactly, the
  #   sums Wealth's valuation and the holdings read give for those positions,
  #   also for an HKD member at a rate that moved since its buys.
  # - A member with neither a quote nor a trade price stays excluded and
  #   named with no_usable_price.
  # - Every scope (the portfolio read, the every-portfolio read) follows the
  #   one rule.
  describe "one valuation rule: a member without a quote at its last own trade price (#1368)" do
    test "the roll-up reads the same figures as Wealth and names each member's price source" do
      world = trade_priced_world()
      wealth = wealth_figures(world)

      # The Wealth side first, so the identity below is against known figures.
      assert_decimal(wealth.value, "3855")
      assert_decimal(wealth.invested, "3585")
      assert_decimal(wealth.result, "270")

      {:ok, by_portfolio} = CategoryResult.for_portfolio(world.portfolio.id, world.tree.id)
      {:ok, everything} = CategoryResult.for_all_portfolios(world.tree.id)

      for result <- [by_portfolio, everything] do
        core = category(result, world.core)

        assert Decimal.equal?(core.current_value, wealth.value)
        assert Decimal.equal?(core.invested, wealth.invested)
        assert Decimal.equal?(core.result_abs, wealth.result)
        assert Decimal.equal?(core.result_pct, Decimal.div(wealth.result, wealth.invested))
        assert {core.covered_count, core.member_count} == {3, 4}

        # The HKD member at the moving rate: 15 × 120 × 0,625.
        assert positions(result, world.core) == [
                 {"Alpha AG", "10", "1000", "1500", "500", "0.5"},
                 {"Beta AG", "20", "1115", "1230", "115", "0.103139"},
                 {"Gamma Inc", "15", "1470", "1125", "-345", "-0.234694"}
               ]

        assert core.positions
               |> Enum.map(&{&1.security_name, &1.price_source, &1.price_date})
               |> Enum.sort() == [
                 {"Alpha AG", :quote, ~D[2026-03-02]},
                 {"Beta AG", :trade, ~D[2026-02-02]},
                 {"Gamma Inc", :trade, ~D[2026-02-02]}
               ]

        # Only the member no rule can value stays out, and is named.
        assert excluded(result, world.core) == [{"Dark AG", :no_usable_price}]
        assert named(result) == [{"Dark AG", :no_usable_price, []}]
      end
    end
  end

  defp world_with_tree do
    tree = tree!("Strategy")

    Map.merge(base_world(), %{
      tree: tree,
      core: category!(tree, "Core"),
      satellite: category!(tree, "Satellite")
    })
  end

  # A EUR portfolio and a USD portfolio, and a "Wachstum" tree whose
  # "Plattformen" and "Kern global" sit under it (board 10's names).
  defp currency_world do
    euro = base_world()
    dollar = base_world(name: "Dollar", currency: "USD")
    deposit!(euro, "20000", ~D[2026-01-01])
    deposit!(dollar, "20000", ~D[2026-01-01], currency: "USD")

    tree = tree!("Strategie")
    growth = category!(tree, "Wachstum")

    %{
      euro: euro,
      dollar: dollar,
      tree: tree,
      growth: growth,
      platforms: category!(tree, "Plattformen", parent_id: growth.id),
      core: category!(tree, "Kern global", parent_id: growth.id)
    }
  end

  # A EUR portfolio holding four members of "Core", each priced the way
  # ADR-0010 prices it:
  #
  # - Alpha AG, quoted: 10 at 100,00, now 150,00 -- cost 1.000,00, worth
  #   1.500,00, result +500,00.
  # - Beta AG, no quote: 10 at 50,00, then 10 at 61,50, its last own trade
  #   price -- cost 1.115,00, worth 1.230,00, result +115,00.
  # - Gamma Inc, an HKD security with no quote, bought in EUR at a rate that
  #   moved: 10 at 110 HKD settled at 990,00 EUR (0,90), then 5 at 120 HKD
  #   settled at 480,00 EUR (0,80); the stored EUR-hub rate is now 1,60 HKD
  #   per EUR (0,625). Worth 15 × 120 × 0,625 = 1.125,00 EUR against a cost
  #   of 1.470,00 EUR, result −345,00.
  # - Dark AG, delivered in, never traded and never quoted: no rule values
  #   it.
  defp trade_priced_world do
    world = world_with_tree()
    put_rate!("HKD", ~D[2026-01-01], "1.6")

    alpha = filed!("Alpha AG", world.core)
    beta = filed!("Beta AG", world.core)
    gamma = filed!("Gamma Inc", world.core, currency: "HKD")
    dark = filed!("Dark AG", world.core)

    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, alpha, quantity: "10", price: "100")
    buy!(world, beta, quantity: "10", price: "50", date: ~D[2026-01-02])
    buy!(world, beta, quantity: "10", price: "61.5", date: ~D[2026-02-02])

    for {quantity, price, settled, date} <- [
          {"10", "110", "990", ~D[2026-01-02]},
          {"5", "120", "480", ~D[2026-02-02]}
        ] do
      cross_trade!(world, gamma,
        quantity: quantity,
        price: price,
        settled: settled,
        gross: settled,
        date: date
      )
    end

    deliver_untraded!(world, dark, "7")
    put_quote!(alpha, ~D[2026-03-02], "150")

    Map.put(world, :covered, [alpha.id, beta.id, gamma.id])
  end

  # What the valuation (the Wealth total) and the holdings read give for the
  # covered members, summed: the figures the roll-up must equal exactly.
  defp wealth_figures(world) do
    valuation = Valuation.for_portfolio(world.portfolio.id)
    holdings = Ledger.holdings_for_portfolio(world.portfolio.id)

    sum = fn rows, key ->
      rows
      |> Enum.filter(&(&1.security_id in world.covered))
      |> Enum.reduce(Decimal.new("0"), &Decimal.add(&2, Map.fetch!(&1, key)))
    end

    %{
      value: sum.(valuation.positions, :market_value),
      invested: sum.(holdings, :base_cost),
      result: sum.(holdings, :total_return_base_abs)
    }
  end

  # A security filed under `category`.
  defp filed!(name, category, opts \\ []) do
    security = create_security!([name: name] ++ opts)
    assign!(security, category)
    security
  end

  # One portfolio's buy of `security`: in the portfolio's own currency, or
  # settled in another than the security's.
  defp buy_slice!(security, {world, quantity, price}) do
    buy!(world, security, quantity: quantity, price: price, currency: security.currency_code)
  end

  defp buy_slice!(security, {world, quantity, price, settled: settled}) do
    cross_trade!(world, security,
      quantity: quantity,
      price: price,
      settled: settled,
      gross: settled,
      date: ~D[2026-01-02]
    )
  end

  defp prices(rows),
    do: Map.new(rows, fn {security, price} -> {security.id, Decimal.new(price)} end)

  defp category(result, %{id: id}), do: Enum.find(result.categories, &(&1.category_id == id))

  # A category's row: invested, current value, result, result over invested,
  # and how many of its members the sums cover.
  defp row(result, category) do
    row = category(result, category)

    {digits(row.invested), digits(row.current_value), digits(row.result_abs),
     digits(row.result_pct, 6), "#{row.covered_count} of #{row.member_count}"}
  end

  # The members behind a category's sums, by name: quantity, invested, current
  # value, result, result over invested.
  defp positions(result, category) do
    for member <- Enum.sort_by(category(result, category).positions, & &1.security_name) do
      {member.security_name, digits(member.quantity), digits(member.invested),
       digits(member.current_value), digits(member.result_abs), digits(member.result_pct, 6)}
    end
  end

  # The members a category leaves out of its sums, by name.
  defp excluded(result, category) do
    category(result, category).excluded
    |> Enum.map(&{&1.security_name, &1.reason})
    |> Enum.sort()
  end

  # The members the whole read leaves out, in its order, each with its reason
  # and what it cost in the currency it was paid in.
  defp named(result) do
    for member <- result.excluded_members do
      {member.security_name, member.reason,
       Enum.map(member.native_costs, &{digits(&1.amount), &1.currency})}
    end
  end

  defp scope(result),
    do: {result.scope, result.portfolio_id, result.view_id, result.base_currency}
end
