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
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios
  alias Portfolixir.SourceAliases
  alias PortfolixirWeb.Journal.Row

  # One case reads every file of lib/.
  @moduletag :sweep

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
  #   call of it. A new one fails the test until it has its row.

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
      for kind <- Row.kinds(), operation <- Entry.operations(), before = instance.() do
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

  test "every function that writes a close or a rate has its row", %{world: world} do
    writers = for path <- Path.wildcard("lib/**/*.ex"), do: path |> LibSource.read!() |> writers()

    assert writers |> List.flatten() |> Enum.sort() ==
             world
             |> writes_of_closes_and_rates()
             |> Enum.map(fn {writer, _make, _bases} -> writer end)
             |> Enum.sort()
  end

  test "a writer of closes or rates is found however it writes" do
    writing = [
      ~s|def f(rows), do: Repo.insert_all(Portfolixir.Catalog.Quote, rows)|,
      ~s|def f(day), do: Repo.delete_all(from(r in Portfolixir.Fx.ExchangeRate, where: r.date < ^day))|,
      ~s|def f(%Portfolixir.Fx.ExchangeRate{} = row), do: row \|> change(rate: 1) \|> Repo.update()|,
      ~s|def f(multi), do: Multi.delete_all(multi, :rates, Portfolixir.Fx.ExchangeRate)|,
      ~s|def f(repo) when is_atom(repo), do: repo.delete_all(Portfolixir.Fx.ExchangeRate)|,
      ~s|def f(rows), do: Repo.insert_all("exchange_rates", rows)|,
      ~s|def f(id), do: Repo.delete_all(from(q in "security_quotes", where: q.id == ^id))|,
      ~s|def f, do: Repo.query!("DELETE FROM security_quotes")|,
      """
      def f(rows), do: Enum.each(rows, &checked/1)
      defp checked(row), do: drop(row)
      defp drop(%Portfolixir.Catalog.Quote{} = row), do: Repo.delete(row)
      """
    ]

    other = [
      ~s|def f, do: Repo.all(Portfolixir.Fx.ExchangeRate)|,
      ~s|def f, do: Repo.query!("SELECT count(*) FROM security_quotes")|,
      ~s|def f(%Portfolixir.Catalog.Quote{} = row), do: Map.update(row, :close, 1, & &1)|,
      ~s|def f(row), do: if(kind(row) == "security_quotes", do: Repo.delete(row))|
    ]

    for {sources, expected} <- [{writing, [{Synthetic, :f}]}, {other, []}], source <- sources do
      assert writers("defmodule Synthetic do\n#{source}\nend") == expected, source
    end
  end

  @schemas [[:Portfolixir, :Catalog, :Quote], [:Portfolixir, :Fx, :ExchangeRate]]
  @tables ["security_quotes", "exchange_rates"]
  @names ~r/\bQuote\b|\bExchangeRate\b|security_quotes|exchange_rates/
  @statement ~r/\b(insert\s+into|update|delete\s+from|truncate(\s+table)?)\s+"?(security_quotes|exchange_rates)\b/i
  @writes ~w(insert insert! insert_all insert_or_update insert_or_update! update update!
             update_all delete delete! delete_all)a
  @queries ~w(query query! query_many query_many!)a

  # The public functions of a file that names the closes or the rates, by
  # their schema or their table, and reach a write through the file's own
  # functions.
  defp writers(source) do
    if source =~ @names and names_closes_or_rates?(source),
      do: source |> LibSource.parse!() |> public_writers(),
      else: []
  end

  defp public_writers(tree) do
    defs = LibSource.defs(tree)
    writing = for {name, _head, body} <- defs, writes?(body), uniq: true, do: name
    reaching = reaching(defs, writing)

    for name <- public(tree), name in reaching, uniq: true, do: {module(tree), name}
  end

  defp names_closes_or_rates?(source) do
    Enum.any?(SourceAliases.references(source), &(&1 in @schemas)) or
      source |> LibSource.parse!() |> LibSource.found?(&table?/1)
  end

  # A table in a query, handed to a write, or in a statement that writes it.
  defp table?({:in, _, [_row, table]}), do: table in @tables

  defp table?({{:., _, [_target, name]}, _, args}) when name in @writes,
    do: Enum.any?(args, &(&1 in @tables))

  defp table?(text), do: is_binary(text) and text =~ @statement

  defp writes?(body), do: LibSource.found?(body, &write?(&1, body))

  defp write?({{:., _, [target, name]}, _, _args}, _body) when name in @writes, do: repo?(target)

  defp write?({{:., _, [target, name]}, _, _args}, body) when name in @queries,
    do: repo?(target) and LibSource.found?(body, &(is_binary(&1) and &1 =~ @statement))

  defp write?(_node, _body), do: false

  # `Repo`, `Multi`, `SQL`, or a variable a transaction handed the repo on as.
  defp repo?({:__aliases__, _, path}), do: List.last(path) in [:Repo, :Multi, :SQL]
  defp repo?({name, _, context}), do: is_atom(name) and is_atom(context)
  defp repo?(_target), do: false

  # `names` and every function that calls one of them, until none is added.
  defp reaching(defs, names) do
    found =
      for {name, _head, body} <- defs,
          name in names or LibSource.found?(body, &calls?(&1, names)),
          uniq: true,
          do: name

    if length(found) == length(names), do: found, else: reaching(defs, found)
  end

  defp calls?({name, _, _}, names), do: name in names
  defp calls?(_node, _names), do: false

  defp public(tree) do
    {_tree, names} =
      Macro.prewalk(tree, [], fn
        {:def, _, [{:when, _, [{name, _, _} | _]} | _]} = node, names -> {node, [name | names]}
        {:def, _, [{name, _, _} | _]} = node, names -> {node, [name | names]}
        node, names -> {node, names}
      end)

    names
  end

  defp module({:defmodule, _, [{:__aliases__, _, path} | _]}), do: Module.concat(path)
  defp module({:__block__, _, [first | _]}), do: module(first)
end
