defmodule Portfolixir.News.UniverseTest do
  # ADR-0056 §2 (Sprint 27, N4): the universe an aggregator item is matched
  # against — every security a view holds, that carries a target weight
  # above zero, or that carries `news_watch` — and the exchange-traded funds
  # left out of aggregator matching. Synthetic names only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      put_targets!: 2,
      put_targets!: 3,
      sell!: 3,
      tree!: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.News.Matcher
  alias Portfolixir.News.Universe
  alias Portfolixir.Portfolios.Targets

  defp equity!(name), do: create_security!(name: name, ticker: nil, asset_class: "equity")

  defp watch!(security, attrs) do
    {:ok, watched} =
      Catalog.update_security(Actor.owner_ui(), security, Map.put(attrs, :news_watch, true))

    watched
  end

  defp ids(members), do: Enum.map(members, & &1.id)

  # User story:
  # As the operator's agent,
  # I want aggregator news matched only against the securities I hold, aim
  # to hold, or watch,
  # so that an alias of a security I have no stake in does not pull items
  # onto it, and a candidate I am researching can still collect news.
  #
  # Acceptance criteria:
  # - A held security is in the universe; one sold to zero is not.
  # - A security with a position target above zero in an active plan is in;
  #   a zero target, or one only in a draft plan, is not.
  # - A security with `news_watch` is in; one with none of the three is not.
  # - Each member carries its id, kind, aliases, CIK, ISIN and WKN.
  test "the universe is what is held, targeted above zero, or watched; nothing else" do
    world = base_world()
    core = category!(tree!("Strategy"), "Core")
    held = equity!("Northwind Harbour Logistics AG")
    sold = equity!("Larkspur Robotics Inc")
    targeted = equity!("Quillfeather Paper SE")
    zero = equity!("Saltmarsh Water plc")
    drafted = equity!("Tidewater Rail AG")
    _outside = equity!("Ironbark Timber Ltd")

    buy!(world, held, quantity: "3")
    buy!(world, sold, quantity: "2")
    sell!(world, sold, quantity: "2", date: ~D[2026-02-02])

    for security <- [targeted, zero, drafted], do: assign!(security, core)
    put_targets!(world, [{core, targeted, "0.25"}, {core, zero, "0"}])
    [active] = Targets.list_plans(world.portfolio.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active)
    put_targets!(world, [{core, drafted, "0.4"}], plan: draft)

    watched =
      watch!(equity!("Fernhill Optics AG"), %{
        news_cik: "320193",
        isin: "DE000FHO0000",
        wkn: "FHO000",
        news_aliases: [%{token: "Fernhill", context: ["optics"], case: "insensitive"}]
      })

    assert [holding, target, member] = Universe.members()
    assert ids([holding, target, member]) == ids([held, targeted, watched])

    assert %{kind: "equity", cik: "0000320193", isin: "DE000FHO0000", wkn: "FHO000"} = member
    assert [%{token: "Fernhill", context: ["optics"], case: :insensitive}] = member.aliases
  end

  # User story:
  # As the operator who holds an index fund,
  # I want its name and aliases kept out of aggregator matching,
  # so that market and index news is not filed under the fund.
  #
  # Acceptance criteria:
  # - An ETF is a member of the universe, and is not among the securities
  #   aggregator items are matched against, as a list or compiled.
  # - An ETF by the name's inference (no class stored) is left out too.
  test "an exchange-traded fund is a member, and left out of aggregator matching" do
    alias_of_all = %{news_aliases: [%{token: "Northwind Harbour", case: "insensitive"}]}
    stock = watch!(equity!("Northwind Harbour Logistics AG"), alias_of_all)

    [by_class, by_name] =
      for name <- ["Northwind Harbour Index", "Harbour World UCITS ETF"],
          do: watch!(create_security!(name: name, ticker: nil, asset_class: "etf"), alias_of_all)

    # A row stored before a class was inferred on every write holds none.
    overwrite!(by_name, asset_class: nil)

    assert ids(Universe.members()) == ids([stock, by_class, by_name])
    assert Enum.map(Universe.members(), &Universe.etf?/1) == [false, true, true]
    assert ids(Universe.aggregator()) == [stock.id]

    # The alias of all three names one security only.
    assert Matcher.match("Northwind Harbour wins a contract", Universe.aggregator_index()) ==
             {:assigned, stock.id}
  end
end
