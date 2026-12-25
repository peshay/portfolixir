defmodule Portfolixir.Portfolios.AllocationCurrencyTreeTest do
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest). The other
  # trees' allocation stands in allocation_test.exs, outside the group.
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      put_rate!: 3,
      tree!: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # A EUR share worth 200, 100 EUR and 110 USD in cash, one euro being 1.1
  # dollars: 400 in all, half of it cash.
  setup do
    Classifications.ensure_builtins()
    world = base_world(name: "Currency Portfolio")
    usd_cash = cash!(world.portfolio, "USD Cash", "USD")
    put_rate!("USD", ~D[2026-03-24], "1.1")

    share = create_security!(name: "Euro Share", ticker: "EURS", asset_class: "equity")
    deposit!(world, "300", ~D[2026-01-01])
    buy!(world, share, quantity: "4", price: "50")

    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), usd_cash, %{date: ~D[2026-01-01], amount: "110"})

    %{world: world, prices: %{share.id => Decimal.new("50")}}
  end

  defp read!(%{world: world, prices: prices}, classification) do
    {:ok, allocation} =
      Allocation.for_portfolio(world.portfolio.id, classification.id, prices: prices)

    allocation
  end

  # User story:
  # As a local portfolio maintainer who steers currency exposure,
  # I want cash attributed to its account's currency bucket in the Currency
  # classification view (EUR cash → EUR, USD cash → USD),
  # so that the drift table and sunburst reflect my true currency exposure
  # including cash — not a separate, currency-less "Cash" lump (issue #407).
  #
  # Acceptance criteria:
  # - In the Currency classification, each cash account's balance is attributed
  #   to its own currency_code bucket (grouped with securities of that
  #   currency), foreign cash at its value in EUR.
  # - The read says so (`distributed`), so no separate cash row is drawn.
  # - Every other tree keeps cash as its own row (#335).
  # - The basis is the same on every tree: counting cash enters the 100 %.
  test "cash counts into its currency's category on the currency tree and beside the categories elsewhere",
       world do
    trees = [
      {"currency", Classifications.get_classification_by_key("currency")},
      {"asset class", Classifications.get_classification_by_key("asset_class")},
      {"the operator's own", tree!("Custom")}
    ]

    assert for(
             {name, tree} <- trees,
             allocation = read!(world, tree),
             do:
               {name, digits(allocation.total_value), allocation.cash.distributed,
                digits(allocation.cash.market_value),
                for(
                  row <- allocation.categories,
                  do: {row.name, digits(row.market_value), digits(row.actual_weight)}
                )}
           ) == [
             # tree, basis, cash inside the categories, cash, the categories
             {"currency", "400", true, "200",
              [{"EUR – Euro", "300", "0.75"}, {"USD – US Dollar", "100", "0.25"}]},
             {"asset class", "400", false, "200", [{"Equity", "200", "0.5"}]},
             {"the operator's own", "400", false, "200", []}
           ]
  end

  # User story (S37 A2, #1484, R-027; ADR-0040, amendment of 2026-12-05):
  # As the operator who steers a cash quote and reads the currency tree,
  # I want a category's target measured as target / sum there,
  # so that cash that sits inside the categories is not taken off a second
  # time.
  #
  # Acceptance criteria:
  # - The cash target is not added to the plan's sum (#407), so it leaves the
  #   categories the whole.
  # - The cash target itself is a share of the whole, as on every tree.
  test "a cash target takes no part in the currency tree's sum", %{world: world} = context do
    tree = Classifications.get_classification_by_key("currency")
    eur = Enum.find(Classifications.list_categories(tree.id), &(&1.key == "EUR"))

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => eur.id, "target_weight" => "0.5"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.2"))

    allocation = read!(context, tree)

    assert allocation.cash.distributed
    assert digits(allocation.top_level_target_sum) == "0.5"
    assert allocation.drift_basis == "allocated_portion"

    # 0.5 / 0.5 is the whole, and EUR holds three quarters of it.
    row = Enum.find(allocation.categories, &(&1.category_id == eur.id))

    assert {digits(row.actual_weight), digits(row.drift_target_weight), digits(row.drift_weight)} ==
             {"0.75", "1", "-0.25"}

    assert {digits(allocation.cash.drift_target_weight), digits(allocation.cash.drift_weight)} ==
             {"0.2", "0.3"}
  end
end
