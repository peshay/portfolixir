defmodule Portfolixir.Derived.InvalidationTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 2,
      create_security!: 1,
      depot!: 3,
      put_quote!: 3,
      put_quotes!: 2,
      put_rate!: 3
    ]

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Fx
  alias Portfolixir.Journal
  alias Portfolixir.Journal.Entry
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Journal.Row

  # User story (ADR-0039 §5 I5):
  # As a local portfolio maintainer,
  # I want every write to announce itself to the derived layer,
  # so that no stored figure outlives a write that could have moved it.
  #
  # Acceptance criteria:
  # - Each write raises the version of every basis it can move and of no
  #   other: the portfolio that holds the security, one with an account in
  #   another currency, the instance, the security, and a second security.
  # - The journal announces each operation on each kind of record it files.
  # - The journal does not see every write of a close or a rate, so each
  #   function that stores, changes or removes one stands in the table with a
  #   call of it. test/invariants/close_and_rate_writers_test.exs finds them
  #   in the source and fails for one without its row.

  setup do
    world = base_world(name: "Holder")
    foreign = base_world(name: "Foreign", cash_currency: "USD")
    [security, duplicate] = for name <- ["Held", "Duplicate"], do: create_security!(name: name)

    buy!(world, security, date: ~D[2024-01-10])
    put_quote!(security, ~D[2024-02-01], "110")
    put_quotes!(duplicate, [{~D[2024-02-01], "111"}, {~D[2024-02-02], "112"}])

    %{world: Map.merge(world, %{foreign: foreign, security: security, duplicate: duplicate})}
  end

  test "a write raises the version of every basis it can move, and of no other", %{world: world} do
    owner = Actor.owner_ui()

    journaled = [
      {"a booking", fn -> buy!(world, world.security, date: ~D[2024-01-11]) end,
       [:portfolio, :instance, :security]},
      {"a cash account", fn -> cash!(world.portfolio, "Second cash") end,
       [:portfolio, :instance]},
      {"a depot", fn -> depot!(world.portfolio, world.cash, "Second depot") end,
       [:portfolio, :instance]},
      {"the portfolio's own row",
       fn -> Portfolios.update_portfolio(owner, world.portfolio, %{name: "Renamed"}) end,
       [:portfolio, :instance]},
      {"the security's own row",
       fn -> Catalog.update_security(owner, world.security, %{name: "Renamed"}) end,
       [:portfolio, :foreign, :instance, :security]}
    ]

    writes = journaled ++ writes_of_closes_and_rates(world)

    assert for({write, make, _bases} <- writes, do: {write, raised_by(make, world)}) ==
             for({write, _make, bases} <- writes, do: {write, bases})
  end

  # The functions that store, change or remove a close or a rate, each with a
  # call of it and the bases the call can move.
  defp writes_of_closes_and_rates(world) do
    %{security: security, duplicate: duplicate} = world
    owner = Actor.owner_ui()
    day = ~D[2024-02-01]

    [
      {{Quotes, :upsert_many}, fn -> put_quote!(security, ~D[2024-03-01], "120") end,
       [:portfolio, :instance, :security]},
      {{Quotes, :upsert_authored},
       fn -> Quotes.upsert_authored(owner, security.id, [%{date: day, close: "115"}]) end,
       [:portfolio, :instance, :security]},
      {{Quotes, :release_manual}, fn -> Quotes.release_manual(owner, security.id, day, day) end,
       [:portfolio, :instance, :security]},
      {{Quotes, :merge_gap_fill},
       fn ->
         [dropped, moved] = Quotes.range(duplicate.id, day, ~D[2024-02-02])
         Quotes.merge_gap_fill(duplicate.id, security.id, [moved], [dropped])
       end, [:portfolio, :instance, :security, :duplicate]},
      {{Fx, :upsert_many}, fn -> put_rate!("NOK", ~D[2024-02-01], "11.40") end,
       [:foreign, :instance]}
    ]
  end

  defp raised_by(make, world) do
    before = versions(world)
    make.()
    for {basis, version} <- versions(world), version > before[basis], do: basis
  end

  defp versions(world) do
    for {name, basis} <- [
          portfolio: DataVersion.portfolio_basis(world.portfolio.id),
          foreign: DataVersion.portfolio_basis(world.foreign.portfolio.id),
          instance: DataVersion.global_basis(),
          security: DataVersion.security_basis(world.security.id),
          duplicate: DataVersion.security_basis(world.duplicate.id)
        ],
        do: {name, DataVersion.current(basis)}
  end

  # The record is one no resolver can place, as a bulk write's is, so every
  # one of these writes raises the instance's version.
  test "the journal announces every operation on every kind of record" do
    instance = fn -> DataVersion.current(DataVersion.global_basis()) end

    silent =
      for kind <- Row.kinds(), operation <- Entry.operations() do
        before = instance.()

        {:ok, _changes} =
          Multi.new()
          |> Multi.put(:record, %{})
          |> Journal.record(Actor.owner_ui(),
            resource_type: kind,
            operation: operation,
            source: :record
          )
          |> Repo.transaction()

        if instance.() == before, do: {kind, operation}
      end

    assert Enum.reject(silent, &is_nil/1) == []
  end
end
