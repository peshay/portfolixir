defmodule Portfolixir.Fx.Coverage do
  @moduledoc """
  What is stored of the exchange rates of each currency the instance uses
  (#1620; ADR-0062's second amendment of 2027-01-01, point 4): from which
  day to which day, the newest rate, and the earliest booking in it. It is
  the section „Exchange rates“ of Accounts & depots and the `coverage` of
  `GET /api/v1/exchange_rates`, so the operator and the agent decide by one
  read whether today's rates are missing or the historical ones.

  A currency is used when an account, a portfolio's base, a booking or a
  booked security is in it (`Portfolixir.Fx.HistoryGaps`, whose ways a
  booking is in a currency it shares). The hub is never listed, every rate
  being against it, and GBX is read as GBP, whose rate converts it.
  """

  import Ecto.Query

  alias Portfolixir.Fx
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.Fx.HistoryGaps
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Repo

  @hub "EUR"

  @typedoc """
  One used currency. `gap`: a booking in it is older than its first stored
  rate, or it has none, which the historical series closes where the
  provider publishes it.
  """
  @type t :: %{
          currency: String.t(),
          first_date: Date.t() | nil,
          newest_date: Date.t() | nil,
          newest_rate: Decimal.t() | nil,
          first_booking_date: Date.t() | nil,
          gap: boolean()
        }

  @doc "Every used currency but the hub, by its code."
  @spec list() :: [t()]
  def list do
    booked = HistoryGaps.earliest_bookings()
    currencies = booked |> Map.keys() |> Enum.concat(account_currencies()) |> Enum.uniq()
    stored = stored(currencies)
    rates = Fx.hub_rates(currencies)

    for currency <- Enum.sort(currencies) do
      {first, newest} = Map.get(stored, currency, {nil, nil})

      %{
        currency: currency,
        first_date: first,
        newest_date: newest,
        newest_rate: Map.get(rates, currency),
        first_booking_date: Map.get(booked, currency),
        gap: gap?(Map.get(booked, currency), first)
      }
    end
  end

  defp gap?(nil, _first), do: false
  defp gap?(_booked, nil), do: true
  defp gap?(booked, first), do: Date.before?(booked, first)

  defp account_currencies do
    accounts = from(c in CashAccount, select: c.currency_code)
    bases = from(p in Portfolio, select: p.base_currency_code)

    for code <- Repo.all(union(accounts, ^bases)),
        currency = HistoryGaps.stored_currency(code),
        do: currency
  end

  # A stored rate that is not positive is no rate to any lookup
  # (`Portfolixir.Fx`, K06), so it is no stored day either.
  defp stored(currencies) do
    from(r in ExchangeRate,
      where: r.base_currency == ^@hub and r.quote_currency in ^currencies and r.rate > 0,
      group_by: r.quote_currency,
      select: {r.quote_currency, {min(r.date), max(r.date)}}
    )
    |> Repo.all()
    |> Map.new()
  end
end
