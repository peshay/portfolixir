defmodule Portfolixir.Imports.ImportHashReimportTest do
  # E25 S5, F36 (risk-tier: idempotency, ADR-0036): the apply's refusal of
  # one key for two securities.
  use Portfolixir.DataCase, async: false

  import Ecto.Query

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Entry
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
