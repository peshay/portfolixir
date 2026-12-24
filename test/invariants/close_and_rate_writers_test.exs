defmodule Portfolixir.Invariants.CloseAndRateWritersTest do
  # ADR-0039 §5 I5: every write announces itself to the derived layer. The
  # journal does not see every write of a close or a rate, so each function
  # that makes one announces it by itself. This is the static half: it
  # enumerates those functions from the source. The dynamic half,
  # test/portfolixir/derived/invalidation_test.exs, calls each of them and
  # reads the versions it raised.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Fx
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @dynamic_half "test/portfolixir/derived/invalidation_test.exs"

  # The functions that store, change or remove a close or a rate.
  @writers [
    {Quotes, :merge_gap_fill},
    {Quotes, :release_manual},
    {Quotes, :upsert_authored},
    {Quotes, :upsert_many},
    {Fx, :upsert_many}
  ]

  # User story (ADR-0039 §5 I5):
  # As a local portfolio maintainer,
  # I want a new way to store, change or remove a close or a rate refused until
  # a test shows which figures it makes old,
  # so that no stored figure outlives a write nobody announced.
  #
  # Acceptance criteria:
  # - The public functions that reach such a write, by the schema, the table or
  #   a statement, through the file's own functions, are the ones listed here.
  # - Each of them has its row in the dynamic half, and no row names another.
  # - A writer is found whatever its write looks like; a reader is none.
  test "every function that writes a close or a rate is known and has its row" do
    found = for path <- Path.wildcard("lib/**/*.ex"), do: path |> LibSource.read!() |> writers()

    rows =
      Regex.scan(~r/\{\{(\w+), :(\w+)\},/, File.read!(@dynamic_half), capture: :all_but_first)

    assert found |> List.flatten() |> Enum.sort() == Enum.sort(@writers)

    assert Enum.sort(rows) ==
             Enum.sort(for {module, name} <- @writers, do: [last_name(module), "#{name}"])
  end

  defp last_name(module), do: module |> Module.split() |> List.last()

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
