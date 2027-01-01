defmodule Portfolixir.Ledger.History do
  @moduledoc """
  The ledger as the transaction history reads it: one page of the newest
  bookings a filter keeps, and what stands beside them over every booking,
  loaded or not (#1517).

  A filter is a map. Its keys compose as AND, and a key that is absent or
  `nil` narrows nothing:

    * `:types` and `:security_ids`: bookings of one of them;
    * `:cash_account_ids`: bookings with one of them at either end, so a
      transfer belongs to both its accounts and a booking without a cash
      account to none;
    * `:from` and `:to`: booking days, both included;
    * `:updated_since`: rows changed strictly after the naive-UTC cut, the
      cut `Portfolixir.Ledger.list_transactions/1` takes;
    * `:ids`: these rows, a ledger check's;
    * `:text`: rows whose security's name, kind, note and currency, joined by
      a blank in this order, hold the text, whatever its case and the blanks
      around it.

  A list that is empty keeps nothing.
  """

  import Ecto.Query

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Ledger.CrossCurrencyTransfers
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @type filter :: %{
          optional(:types) => [String.t()] | nil,
          optional(:security_ids) => [integer()] | nil,
          optional(:cash_account_ids) => [integer()] | nil,
          optional(:from) => Date.t() | nil,
          optional(:to) => Date.t() | nil,
          optional(:updated_since) => NaiveDateTime.t() | nil,
          optional(:ids) => Enumerable.t() | nil,
          optional(:text) => String.t() | nil
        }

  # What `Projection.cash_balance_series/2` reads of a booking.
  @balance_fields [
    :id,
    :type,
    :date,
    :quantity,
    :price,
    :fees,
    :taxes,
    :gross_amount,
    :cash_account_id,
    :counter_cash_account_id
  ]

  @one Decimal.new(1)

  @doc """
  The newest `limit` bookings of `filter`, a day's later booking before its
  earlier one, each with its security and its accounts.
  """
  @spec page(filter(), pos_integer()) :: [Transaction.t()]
  def page(filter, limit) when is_integer(limit) and limit > 0 do
    from(t in kept(filter),
      order_by: [desc: t.date, desc: t.id],
      limit: ^limit,
      preload: [:security, :cash_account, :securities_account]
    )
    |> Repo.all()
  end

  @doc "How many bookings of `filter` each month holds, by its `YYYY-MM`."
  @spec months(filter()) :: %{String.t() => pos_integer()}
  def months(filter) do
    from(t in kept(filter),
      group_by: fragment("to_char(?, 'YYYY-MM')", t.date),
      select: {fragment("to_char(?, 'YYYY-MM')", t.date), count(t.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  The bookings of `filter` summed: for each kind, booking currency and cash
  account's currency one `booking` that holds the sums, and the `count` of
  the bookings it stands for.

  What a kind does to its account is `Projection.effects/1`'s alone to say.
  It adds figures and never multiplies two bookings', so the effect of the
  summed booking is the sum of the effects. The bookings that state their
  cash are summed apart from those whose cash follows from quantity, price
  and costs, because the projection reads one or the other.

  `left_out?` marks the transfers across two currencies
  (`CrossCurrencyTransfers`), which are counted and have no one currency to
  be summed in (#1577).
  """
  @spec sums(filter()) :: [
          %{booking: Transaction.t(), count: pos_integer(), left_out?: boolean()}
        ]
  def sums(filter) do
    from(t in kept(filter),
      left_join: account in assoc(t, :cash_account),
      left_join: crossing in subquery(CrossCurrencyTransfers.ids()),
      on: crossing.id == t.id,
      group_by: [
        t.type,
        t.currency_code,
        account.currency_code,
        is_nil(t.gross_amount),
        is_nil(crossing.id)
      ],
      select: %{
        count: count(t.id),
        left_out?: not is_nil(crossing.id),
        type: t.type,
        currency_code: t.currency_code,
        account_currency_code: account.currency_code,
        gross_amount: sum(t.gross_amount),
        traded: coalesce(sum(t.quantity * t.price), 0),
        fees: coalesce(sum(t.fees), 0),
        taxes: coalesce(sum(t.taxes), 0)
      }
    )
    |> Repo.all()
    |> Enum.map(&%{booking: summed_booking(&1), count: &1.count, left_out?: &1.left_out?})
  end

  defp summed_booking(%{account_currency_code: account_currency} = sums) do
    %Transaction{
      type: sums.type,
      currency_code: sums.currency_code,
      cash_account: account_currency && %CashAccount{currency_code: account_currency},
      gross_amount: sums.gross_amount,
      quantity: sums.traded,
      price: @one,
      fees: sums.fees,
      taxes: sums.taxes
    }
  end

  @doc """
  What the whole ledger gives a filter to choose from: the kinds booked, the
  cash accounts at either end of a booking, and the securities booked with
  what tells two of one name apart.
  """
  @spec choices() :: %{
          types: [String.t()],
          cash_account_ids: MapSet.t(integer()),
          securities: [map()]
        }
  def choices do
    booked = from(t in Transaction, where: not is_nil(t.security_id), select: t.security_id)

    %{
      types: distinct_values(:type),
      cash_account_ids:
        MapSet.new(distinct_values(:cash_account_id) ++ distinct_values(:counter_cash_account_id)),
      securities:
        from(s in Security,
          where: s.id in subquery(booked),
          order_by: s.id,
          select: map(s, [:id, :name, :isin, :wkn, :ticker_symbol])
        )
        |> Repo.all()
    }
  end

  defp distinct_values(field) do
    from(t in Transaction,
      where: not is_nil(field(t, ^field)),
      distinct: true,
      select: field(t, ^field)
    )
    |> Repo.all()
    |> Enum.sort()
  end

  @doc """
  The balance of `cash_account_id` after each booking of `ids` that moves it
  (`Projection.cash_balance_series/2`). It is folded over the account's whole
  history: a balance is the account's and does not depend on the rows shown.
  """
  @spec balances(integer(), [integer()]) :: %{integer() => Decimal.t()}
  def balances(cash_account_id, ids) when is_integer(cash_account_id) and is_list(ids) do
    from(t in kept(%{cash_account_ids: [cash_account_id]}), select: struct(t, ^@balance_fields))
    |> Repo.all()
    |> Projection.cash_balance_series(cash_account_id)
    |> Map.take(ids)
  end

  @doc """
  Per cash account the day of the first balance set on or after the day of
  `transaction`, itself left out: from that day on the booking no longer
  counts there (ADR-0009).
  """
  @spec first_set_balances(Transaction.t()) :: %{integer() => Date.t()}
  def first_set_balances(%Transaction{id: id, date: date}) do
    from(t in Transaction,
      where: t.type == "balance_adjustment" and t.id != ^id and t.date >= ^date,
      group_by: t.cash_account_id,
      select: {t.cash_account_id, min(t.date)}
    )
    |> Repo.all()
    |> Map.new()
  end

  defp kept(filter), do: Enum.reduce(filter, Transaction, &narrow/2)

  defp narrow({_key, nil}, query), do: query
  defp narrow({:types, types}, query), do: where(query, [t], t.type in ^types)
  defp narrow({:security_ids, ids}, query), do: where(query, [t], t.security_id in ^ids)

  defp narrow({:cash_account_ids, ids}, query),
    do: where(query, [t], t.cash_account_id in ^ids or t.counter_cash_account_id in ^ids)

  defp narrow({:from, date}, query), do: where(query, [t], t.date >= ^date)
  defp narrow({:to, date}, query), do: where(query, [t], t.date <= ^date)
  defp narrow({:updated_since, cut}, query), do: where(query, [t], t.updated_at > ^cut)
  defp narrow({:ids, ids}, query), do: where(query, [t], t.id in ^Enum.to_list(ids))

  # PostgreSQL stores neither a zero byte nor broken UTF-8 and refuses both
  # as a parameter; no note holds them, so neither finds a booking.
  defp narrow({:text, text}, query) do
    needle = String.trim(text)

    cond do
      not String.valid?(needle) or String.contains?(needle, "\0") -> where(query, false)
      needle == "" -> query
      true -> holding(query, needle)
    end
  end

  # `position`, not LIKE: a per cent sign and an underscore in the needle
  # stand for themselves. Both sides are folded by the one `lower`.
  defp holding(query, needle) do
    from(t in query,
      left_join: s in assoc(t, :security),
      where:
        fragment(
          "position(lower(?) in lower(concat_ws(' ', ?, ?, ?, ?))) > 0",
          type(^needle, :string),
          s.name,
          t.type,
          t.notes,
          t.currency_code
        )
    )
  end
end
