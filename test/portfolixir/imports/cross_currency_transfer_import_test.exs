defmodule Portfolixir.Imports.CrossCurrencyTransferImportTest do
  # Risk-tier (ADR-0036, money): the security review of 2026-11-11, N-02
  # (#1490). The importer books through `Ledger.Transaction`'s validator,
  # the one the API and the booking form share, so a Portfolio Performance
  # cash transfer between two accounts of different currencies is refused by
  # its row, with the same field error. The export is synthetic Portfolio
  # Performance JSON; every name and amount is invented.
  #
  # async: false: the applier's after-commit enrichment runs in a task that
  # needs the shared sandbox connection.
  use Portfolixir.DataCase, async: false

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Import target",
        base_currency_code: "EUR"
      })

    for {name, currency} <- [{"Dollar Konto", "USD"}, {"Euro Konto", "EUR"}] do
      {:ok, _} =
        Portfolios.create_cash_account(Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: name,
          currency_code: currency
        })
    end

    %{portfolio: portfolio}
  end

  defp parse!(transactions) do
    body = Jason.encode!(%{"version" => 1, "transactions" => transactions})
    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.json")
    preview
  end

  defp transfer(from, to, currency) do
    %{
      "type" => "CASH_TRANSFER",
      "account" => from,
      "otherAccount" => to,
      "date" => "2026-03-02",
      "currency" => currency,
      "amount" => Jason.Fragment.new("100.00")
    }
  end

  # User story (#1490, N-02):
  # As the operator importing a Portfolio Performance export,
  # I want a cash transfer between my USD account and my EUR account
  # refused by its row, with the rule the API states,
  # so that an import cannot book one amount out in dollars and in in euros.
  #
  # Acceptance criteria:
  # - A CASH_TRANSFER of 100.00 EUR from "Dollar Konto" (USD) to "Euro
  #   Konto" (EUR), both existing accounts found by name, is refused: the
  #   apply names row 1 and the error on cash_account_id names both
  #   currencies, never a missing settlement rate.
  # - Nothing of the apply is stored.
  test "a PP cash transfer from a USD account to a EUR account is refused by its row",
       %{portfolio: portfolio} do
    preview = parse!([transfer("Dollar Konto", "Euro Konto", "EUR")])

    assert {:error, %{row: 1, reason: {:insert_failed, changeset}}} =
             Imports.apply(preview, %{portfolio_id: portfolio.id})

    assert errors_on(changeset)[:cash_account_id] == [
             "holds USD and the receiving account EUR: a cash transfer moves one amount " <>
               "between two accounts of one currency"
           ]

    refute Map.has_key?(errors_on(changeset), :settlement_fx_rate)
    assert Repo.aggregate(Transaction, :count) == 0
  end
end
