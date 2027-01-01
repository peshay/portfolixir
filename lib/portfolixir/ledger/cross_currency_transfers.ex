defmodule Portfolixir.Ledger.CrossCurrencyTransfers do
  @moduledoc """
  The read-only check of cash transfers stored between accounts of two
  currencies (#1490; the security review of 2026-11-11, N-02, and its D-2,
  adopted by #1487).

  A cash transfer carries one amount. The projection moves it out of the
  sending account and into the receiving one, each in that account's own
  currency, and never applies a rate (`Ledger.Projection`), so a transfer
  between a USD and a EUR account changes the two balances by the same
  figure in two currencies, and the total moves with no external flow.
  `Ledger.Transaction.validate_cash_account_currency/3` refuses such a
  transfer on every write path since #1490; this read lists the ones stored
  before, so the operator finds and corrects them. Nothing is rewritten:
  how a stored booking is corrected is the operator's decision (AGENTS.md,
  "Ask the owner only what only the owner knows").

  The siblings are `SettlementGuard.rate_only_report/0`,
  `StatedCash.report/0` and `Splits.incomplete_events_report/0`; the API
  read is `GET /api/v1/transactions/cross_currency_transfer`, the human
  view the history filter `?dq=cross_currency_transfer` and the Overview's
  data-quality finding (`PortfolixirWeb.Transactions.LedgerChecks`).
  """

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @doc """
  Every stored `cash_transfer` whose sending and receiving accounts hold
  different currencies, read-only.

  Returns `%{as_of, note, remedy, rows}`. Each row carries the transfer's
  id, portfolio, date, booking currency, amount (`gross_amount`), stored
  `settlement_fx_rate` (which the ledger never applies to a transfer, `nil`
  where none is stored) and stored `settlement_amount` (the cash the
  operator most likely meant to move, `nil` where none is stored), and both
  accounts with their names and
  currencies; ordered by date, then id.
  """
  @spec report() :: %{
          as_of: Date.t(),
          note: String.t(),
          remedy: String.t(),
          rows: [map()]
        }
  def report do
    rows =
      from([t, c, cc] in stored(),
        order_by: [t.date, t.id],
        select: %{
          id: t.id,
          portfolio_id: t.portfolio_id,
          date: t.date,
          currency_code: t.currency_code,
          gross_amount: t.gross_amount,
          settlement_fx_rate: t.settlement_fx_rate,
          settlement_amount: t.settlement_amount,
          cash_account_id: c.id,
          cash_account_name: c.name,
          cash_account_currency_code: c.currency_code,
          counter_cash_account_id: cc.id,
          counter_cash_account_name: cc.name,
          counter_cash_account_currency_code: cc.currency_code
        }
      )
      |> Repo.all()

    %{
      as_of: Clock.today(),
      note:
        "Stored cash transfers between accounts of two currencies: the ledger moves the one " <>
          "amount out of the sending account and into the receiving one, each in that " <>
          "account's own currency, and never applies a rate, so the total changes with no " <>
          "deposit or removal. A new such transfer is refused.",
      remedy:
        "Correct each one yourself: delete the transfer (DELETE /api/v1/transactions/:id, " <>
          "or Delete on the Transactions page) and record what happened, for example a " <>
          "removal from the sending account and a deposit into the receiving one, each in " <>
          "its account's currency (POST /api/v1/transactions). Nothing is changed " <>
          "automatically.",
      rows: rows
    }
  end

  @doc "The ids of the transfers `report/0` lists, as a query for another read to join."
  @spec ids() :: Ecto.Query.t()
  def ids, do: from(t in stored(), select: %{id: t.id})

  defp stored do
    from(t in Transaction,
      join: c in CashAccount,
      on: c.id == t.cash_account_id,
      join: cc in CashAccount,
      on: cc.id == t.counter_cash_account_id,
      where: t.type == "cash_transfer" and c.currency_code != cc.currency_code
    )
  end
end
