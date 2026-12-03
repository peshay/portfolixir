defmodule Portfolixir.Ledger.DatedAhead do
  @moduledoc """
  The read-only check of bookings dated after today (#1509; the
  architecture review of 2026-11-24, R-002, and ADR-0004's amendment of
  2026-12-03, point 2).

  A booking counts from its date: every current read of the ledger folds
  the bookings dated up to today through the Ledger's one cut
  (`Portfolixir.Ledger.counts_as_of/2`), as the performance walk applies a
  booking on its day. A booking dated ahead is therefore in no balance,
  holding or total until its day. It is named, not refused: a
  value-dated booking is correct as it stands, and a mistyped year is
  visible here instead of silent. Nothing is rewritten.

  "Today" is the server's day in its configured time zone
  (`Portfolixir.Clock.today/0`); with `TZ` left empty that is UTC, so east
  of UTC a booking typed with the local date just after local midnight is
  listed here until midnight UTC (point 4).

  The siblings are `Portfolixir.Ledger.CrossCurrencyTransfers.report/0`,
  `SettlementGuard.rate_only_report/0`, `StatedCash.report/0` and
  `Splits.incomplete_events_report/0`; the API read is `GET
  /api/v1/transactions/dated_ahead`, the human view the history filter
  `?dq=dated_ahead` and the Overview's data-quality finding
  (`PortfolixirWeb.Transactions.LedgerChecks`).
  """

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @doc """
  Every stored booking dated after the day the Ledger's cut counts as of
  (`Portfolixir.Ledger.counting_day/1`, today), read-only.

  Returns `%{as_of, time_zone, note, remedy, rows}`: `as_of` is that day,
  `time_zone` the zone the server's clock runs in (`Clock.zone/0`, `nil`
  when none is named). Each row carries the booking's id, portfolio, kind,
  date, `days_ahead` (days after `as_of`), currency, `gross_amount`,
  `quantity` and `price` (each `nil` where the kind stores none), its
  security's id and name, and its cash and securities accounts; ordered by
  date, then id. Where a split row is listed, the remedy adds the split's
  own correction: deleted whole and booked again, as its date is fixed.
  """
  @spec report() :: %{
          as_of: Date.t(),
          time_zone: String.t() | nil,
          note: String.t(),
          remedy: String.t(),
          rows: [map()]
        }
  def report do
    as_of = Ledger.counting_day(nil)

    rows =
      from(t in Transaction,
        left_join: s in Security,
        on: s.id == t.security_id,
        where: t.date > ^as_of,
        order_by: [t.date, t.id],
        select: %{
          id: t.id,
          portfolio_id: t.portfolio_id,
          type: t.type,
          date: t.date,
          currency_code: t.currency_code,
          gross_amount: t.gross_amount,
          quantity: t.quantity,
          price: t.price,
          security_id: t.security_id,
          security_name: s.name,
          cash_account_id: t.cash_account_id,
          securities_account_id: t.securities_account_id
        }
      )
      |> Repo.all()
      |> Enum.map(&Map.put(&1, :days_ahead, Date.diff(&1.date, as_of)))

    %{
      as_of: as_of,
      time_zone: Clock.zone(),
      note:
        "Stored bookings dated after today, the server's day in its time zone (UTC when TZ " <>
          "is empty). Each counts from its date: until then it is in no cash balance, " <>
          "position, holding or total, as the performance walk applies it on its day. A " <>
          "value-dated booking is correct as it stands; nothing is refused.",
      remedy: remedy(rows),
      rows: rows
    }
  end

  # A split row's date is fixed (the split is deleted whole and booked
  # again, U1 #912), so a listed split row adds its own correction to the
  # remedy; without one the remedy stays as it is.
  defp remedy(rows) do
    base =
      "Correct a mistyped date yourself (PATCH /api/v1/transactions/:id, or Edit on the " <>
        "Transactions page). A booking typed with the local date just after local " <>
        "midnight is listed until the server's day turns; setting TZ to your time zone " <>
        "removes that case. Nothing is changed automatically."

    if Enum.any?(rows, &(&1.type == "split")),
      do:
        base <>
          " A split refuses that edit: it is deleted whole (DELETE " <>
          "/api/v1/splits/:transaction_id, from any of its rows) and booked again with " <>
          "its date (POST /api/v1/splits).",
      else: base
  end
end
