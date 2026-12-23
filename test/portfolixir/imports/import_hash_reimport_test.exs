defmodule Portfolixir.Imports.ImportHashReimportTest do
  # E25 S5, F36 (risk-tier: idempotency, ADR-0036): the idempotency property
  # over the content hash, whose parts used to be joined with an unescaped
  # separator, and the apply's refusal of one key for two securities.
  use Portfolixir.DataCase, async: false

  import Ecto.Query

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  defp portfolio! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Import target",
        base_currency_code: "EUR"
      })

    portfolio
  end

  defp deposit(account) do
    %Entry{
      source_row: 1,
      kind: "deposit",
      date: ~D[2024-01-10],
      currency_code: "EUR",
      gross_amount: Decimal.new("5000"),
      fees: Decimal.new("0"),
      taxes: Decimal.new("0"),
      pp_account_name: account
    }
  end

  # A depot name and a cash-account name are neighbours in the Sprint 15
  # formula's parts, so a separator can move from one to the other.
  defp buy_in(row, depot, cash) do
    security = %{
      isin: "DE000ACME008",
      wkn: nil,
      ticker: nil,
      name: "Synthetic AG",
      currency: "EUR"
    }

    %{buy(row, security) | pp_portfolio_name: depot, pp_account_name: cash}
  end

  defp buy(row, security) do
    %Entry{
      source_row: row,
      kind: "buy",
      date: ~D[2024-04-01],
      currency_code: "EUR",
      gross_amount: Decimal.new("150"),
      fees: Decimal.new("0"),
      taxes: Decimal.new("0"),
      quantity: Decimal.new("1"),
      price: Decimal.new("150"),
      security: security,
      pp_portfolio_name: "Depot",
      pp_account_name: "Cash"
    }
  end

  defp count(portfolio),
    do: Repo.aggregate(from(t in Transaction, where: t.portfolio_id == ^portfolio.id), :count)

  # User story (E25 S5, F36):
  # As the operator re-importing an export I imported before this change,
  # I want every row the database holds recognised by the hash it was stored
  # under, a name carrying the separator included,
  # so that nothing books twice.
  #
  # Acceptance criteria:
  # - A row stored under the Sprint 15 formula is a hash duplicate on
  #   re-import, and the preview counts it as already imported.
  # - A row without the separator is stored under the same hash as before.
  test "a re-import still hits a hash stored under the Sprint 15 formula" do
    portfolio = portfolio!()
    entry = deposit("Cash | EUR")
    preview = %Preview{entries: [entry]}

    assert {:ok, %{created_transactions: 1}} =
             Imports.apply(preview, %{portfolio_id: portfolio.id})

    # The row as an import before this change stored it.
    legacy = ImportHash.legacy(entry, portfolio.id)
    assert is_binary(legacy)

    # The row as an import before this change stored it (a test actor for the
    # journal guard; nothing but the hash changes).
    {:ok, {1, _}} =
      Repo.transaction(fn ->
        Repo.query!("SELECT set_config('portfolixir.journal_actor', 'test', true)")

        from(t in Transaction, where: t.portfolio_id == ^portfolio.id)
        |> Repo.update_all(set: [import_hash: legacy])
      end)

    assert %{total: %{hash: 1, new: 0}} =
             Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert result.created_transactions == 0
    assert [%{row: 1, layer: :hash}] = result.duplicate_entries
    assert count(portfolio) == 1

    plain = deposit("Cash EUR")

    assert {:ok, %{created_transactions: 1}} =
             Imports.apply(%Preview{entries: [plain]}, %{portfolio_id: portfolio.id})

    assert Repo.exists?(
             from(t in Transaction,
               where: t.import_hash == ^ImportHash.compute(plain, portfolio.id)
             )
           )

    assert ImportHash.legacy(plain, portfolio.id) == nil
  end

  # User story (E25 S5, F36):
  # As an operator whose export carries the separator in account names,
  # I want two different rows to book as two rows,
  # so that one is never skipped as already imported because of the other.
  #
  # Acceptance criteria:
  # - Two bookings whose fields joined to one string under the Sprint 15
  #   formula both book, and a re-import of the file books nothing.
  test "two rows that joined to one string under the Sprint 15 formula both book" do
    portfolio = portfolio!()
    first = buy_in(1, "Depot|A", "Cash")
    second = buy_in(2, "Depot", "A|Cash")
    assert ImportHash.legacy(first, portfolio.id) == ImportHash.legacy(second, portfolio.id)
    preview = %Preview{entries: [first, second]}

    assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert result.created_transactions == 2
    assert result.duplicate_entries == []

    assert {:ok, again} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert again.created_transactions == 0
    assert length(again.duplicate_entries) == 2
    assert count(portfolio) == 2
  end

  # User story (E25 S5 review round, F36):
  # As the operator,
  # I want an apply refused as a whole when one key would stand for two
  # references,
  # so that no decision lands on a security I did not decide and nothing of
  # the file is written.
  #
  # Acceptance criteria:
  # - The apply answers the named collision and rolls back: no transaction,
  #   no security, no account is written.
  test "an apply whose key stands for two references is refused and writes nothing" do
    portfolio = portfolio!()

    refs = [
      %{isin: nil, wkn: nil, ticker: "A", name: "One", currency: "EUR"},
      %{isin: nil, wkn: nil, ticker: "B", name: "Two", currency: "EUR"}
    ]

    preview = %Preview{entries: [buy(1, Enum.at(refs, 0)), buy(2, Enum.at(refs, 1))]}
    securities = Repo.aggregate(Portfolixir.Catalog.Security, :count)

    assert {:error, {:security_key_collision, "0000"}} =
             Imports.apply(preview, %{
               portfolio_id: portfolio.id,
               security_key: fn _ref -> "0000" end
             })

    assert Repo.aggregate(Transaction, :count) == 0
    assert Repo.aggregate(Portfolixir.Catalog.Security, :count) == securities

    assert Repo.aggregate(
             from(c in Portfolixir.Portfolios.CashAccount,
               where: c.portfolio_id == ^portfolio.id
             ),
             :count
           ) == 0
  end

  # User story (#923):
  # As the operator re-importing a file whose rows are all already imported,
  # I want a key that stands for two references to stay refused,
  # so that the rule that lets an already-imported security pass without a
  # decision never opens a way past the fail-closed key check.
  #
  # Acceptance criteria:
  # - With every row of both references a hash hit, the apply still answers
  #   the named collision and writes nothing.
  test "a key standing for two references fails closed even when every row is imported" do
    portfolio = portfolio!()

    refs = [
      %{isin: nil, wkn: nil, ticker: "A", name: "One", currency: "EUR"},
      %{isin: nil, wkn: nil, ticker: "B", name: "Two", currency: "EUR"}
    ]

    preview = %Preview{entries: [buy(1, Enum.at(refs, 0)), buy(2, Enum.at(refs, 1))]}

    assert {:ok, %{created_transactions: 2}} =
             Imports.apply(preview, %{portfolio_id: portfolio.id})

    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)
    assert %{total: %{hash: 2, new: 0}} = counts
    assert Enum.all?(Map.values(counts.securities), &(&1.hash == 1 and &1.new == 0))

    securities = Repo.aggregate(Portfolixir.Catalog.Security, :count)

    assert {:error, {:security_key_collision, "0000"}} =
             Imports.apply(preview, %{
               portfolio_id: portfolio.id,
               security_key: fn _ref -> "0000" end
             })

    assert count(portfolio) == 2
    assert Repo.aggregate(Portfolixir.Catalog.Security, :count) == securities
  end
end
