defmodule Portfolixir.Fx do
  @moduledoc """
  Foreign-exchange rates and currency conversion.

  Rates are stored as a dated upsert log (`exchange_rates`) against a single hub
  currency, **EUR**, matching the ECB reference rates (`1 EUR = rate quote`).
  Any pair is converted by triangulation through EUR; same-currency conversion
  is the identity. The `GBX` (pence) pseudo-currency is handled as `GBP × 100`,
  so it falls out of the same arithmetic with no special case in the conversion
  path.

  All arithmetic stays at full `Decimal` precision — never floats, never an
  intermediate round (see ADR-0003, ADR-0007). Rounding is a display concern.

  ## A stored rate that is not positive is no rate

  Every writer refuses a rate that is not positive once rounded to its
  column (`Portfolixir.Catalog.MarketDataBounds`), but a release before
  2026.10.1 judged the value before the column rounded it, so a rate finer
  than the column could be stored as 0. Every lookup here reads only
  positive rows (`positive/1`), so such a row is no rate: the caller's
  missing-rate path applies — excluded and named, or valued as missing —
  instead of a division by zero (security review 2026-10-12, K06). No read
  deletes or changes the row; `report_non_positive_rates/0` names it at
  boot.
  """

  import Ecto.Query

  require Logger

  alias Portfolixir.Catalog.MarketDataBounds
  alias Portfolixir.Derived.Invalidation
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.Repo

  @hub "EUR"
  @gbx_per_gbp Decimal.new(100)
  # Rows per INSERT, below PostgreSQL's 65,535 bind parameters per statement
  # at seven parameters a row (E25 S3, F28): the full ECB series is written in
  # chunks inside one transaction.
  @insert_chunk 5_000
  @one Decimal.new(1)

  @doc """
  Bulk upsert of EUR-hub rates keyed by `(base_currency, quote_currency, date)`.

  Validates each row through the schema changeset first; if any row fails, a
  row is not a map, or two rows name one key (#937), we return
  `{:error, changeset}` and write nothing. Returns `{:ok, count}`.
  """
  def upsert_many(rows) when is_list(rows) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    case prepare_rows(rows, now) do
      {:ok, []} ->
        {:ok, 0}

      {:ok, prepared} ->
        {:ok, count} =
          Repo.transaction(fn ->
            count =
              prepared
              |> Enum.chunk_every(@insert_chunk)
              |> Enum.reduce(0, fn chunk, total ->
                {count, _} =
                  Repo.insert_all(ExchangeRate, chunk,
                    on_conflict: {:replace, [:rate, :source, :updated_at]},
                    conflict_target: [:base_currency, :quote_currency, :date]
                  )

                total + count
              end)

            # Allowlisted out of the journal for the same reason as quotes, so
            # the invalidation is announced here (ADR-0032 §3.4) — in the
            # same transaction as the rates (E25 S6, F47).
            Invalidation.after_exchange_rate_write(Repo)
            count
          end)

        {:ok, count}

      {:error, _} = err ->
        err
    end
  end

  @doc "Most recent rate for `base/quote` on or before `date`, or nil."
  def at_or_before(base, quote, %Date{} = date) do
    base_quote(base, quote)
    |> positive()
    |> where([r], r.date <= ^date)
    |> order_by([r], desc: r.date)
    |> limit(1)
    |> Repo.one()
  end

  @doc """
  Most recent stored rate for `base/quote`, or nil. Like `hub_rates/1`, it
  never serves a row dated past `MarketDataBounds.latest_date/0` (E25 S3, F26).
  """
  def latest(base, quote) do
    latest_date = MarketDataBounds.latest_date()

    base_quote(base, quote)
    |> positive()
    |> where([r], r.date <= ^latest_date)
    |> order_by([r], desc: r.date)
    |> limit(1)
    |> Repo.one()
  end

  @doc """
  All EUR-hub rates for `quote_currency` from `from` onward, ascending by date.

  Used by read-time engines (e.g. the daily performance walk) to preload a
  currency's whole rate series once and convert in memory instead of issuing
  one lookup query per day.
  """
  def series(quote_currency, %Date{} = from) do
    base_quote(@hub, quote_currency)
    |> positive()
    |> where([r], r.date >= ^from)
    |> order_by([r], asc: r.date)
    |> Repo.all()
  end

  @doc "Most recent EUR-hub rate for `quote_currency` on or before `date`, or nil."
  def hub_rate_before(quote_currency, %Date{} = date) do
    at_or_before(@hub, quote_currency, date)
  end

  @doc """
  The EUR-hub rates of several currencies for dates from `from` to `to`, in
  two queries however many there are: `%{currency => [{date, rate}]}`, oldest
  first. The first entry is the rate standing for `from`, carried forward and
  dated `from`, when one is stored on or before it. The most recent entry on or
  before a day of the span is therefore `hub_rate/2`'s answer for that day
  (`1` for EUR, `GBP × 100` for GBX), and a currency without one has none.
  """
  @spec hub_series([String.t()], Date.t(), Date.t()) :: %{
          String.t() => [{Date.t(), Decimal.t()}]
        }
  def hub_series(currencies, %Date{} = from, %Date{} = to) when is_list(currencies) do
    requested = Enum.uniq(currencies)
    standing = hub_rates(requested, through: from)

    later =
      hub_rates_after(requested |> Enum.map(&hub_source_currency/1) |> Enum.uniq(), from, to)

    Map.new(requested, fn currency ->
      first = for {:ok, rate} <- [Map.fetch(standing, currency)], do: {from, rate}
      {currency, first ++ hub_series_of(currency, later)}
    end)
  end

  defp hub_series_of("GBX", later) do
    for {date, rate} <- Map.get(later, "GBP", []), do: {date, Decimal.mult(rate, @gbx_per_gbp)}
  end

  defp hub_series_of(currency, later), do: Map.get(later, currency, [])

  defp hub_rates_after(currencies, from, to) do
    from(r in ExchangeRate,
      where: r.base_currency == ^@hub and r.quote_currency in ^currencies,
      where: r.date > ^from and r.date <= ^to,
      order_by: [asc: r.date],
      select: {r.quote_currency, r.date, r.rate}
    )
    |> positive()
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), fn {_currency, date, rate} -> {date, rate} end)
  end

  @doc """
  The latest EUR-hub rate (units of the currency per 1 EUR) for each of
  `currencies`, in ONE query — the bulk form of the per-row lookup `rate/3`
  issues (ADR-0035).

  Returns `%{currency => Decimal}`. A currency with no stored rate path is
  **absent** from the map, which is what makes an absent key mean exactly
  `{:error, :no_rate}` for the callers below and nothing else. The hub itself
  resolves to `1` and `GBX` (pence) to `GBP × 100`, so the map answers the same
  questions `eur_rate/2` answers with `date: nil`.

  Options: `through:` — only rates dated on or before this day count (the
  valuation's today, as the walk converts each day at the rates dated on
  or before it; the Sprint 33 closing act). Without it the bound is
  `MarketDataBounds.latest_date/0`, today + 1.
  """
  def hub_rates(currencies, opts \\ []) when is_list(currencies) do
    requested = currencies |> Enum.filter(&is_binary/1) |> Enum.uniq()
    through = Keyword.get(opts, :through, MarketDataBounds.latest_date())

    stored =
      requested
      |> Enum.map(&hub_source_currency/1)
      |> Enum.reject(&(&1 == @hub))
      |> Enum.uniq()
      |> latest_hub_rates(through)

    Enum.reduce(requested, %{}, fn currency, acc ->
      case hub_rate_from(currency, stored) do
        {:ok, rate} -> Map.put(acc, currency, rate)
        {:error, :no_rate} -> acc
      end
    end)
  end

  @doc """
  `convert/4` (latest rates) resolved from a preloaded `hub_rates/1` map.

  Same arithmetic, same order, same short-circuit for a same-currency pair, so
  the result is Decimal-identical to `convert/3` — only the rate lookup moves
  from a query to memory.
  """
  def convert_with_hub_rates(%Decimal{} = amount, from, to, _hub_rates) when from == to,
    do: {:ok, amount}

  def convert_with_hub_rates(%Decimal{} = amount, from, to, hub_rates) when is_map(hub_rates) do
    with {:ok, rate} <- rate_from_hub_rates(from, to, hub_rates) do
      {:ok, Decimal.mult(amount, rate)}
    end
  end

  @doc """
  `rate/3` (latest rates) resolved from a preloaded `hub_rates/1` map.

  Triangulates through the hub exactly as `rate/3` does; a currency missing
  from the map yields `{:error, :no_rate}`, the same answer the query path
  gives for a currency with no stored rate.
  """
  def rate_from_hub_rates(from, to, _hub_rates) when from == to, do: {:ok, @one}

  def rate_from_hub_rates(from, to, hub_rates) when is_map(hub_rates) do
    with {:ok, from_rate} <- fetch_hub_rate(hub_rates, from),
         {:ok, to_rate} <- fetch_hub_rate(hub_rates, to) do
      {:ok, Decimal.div(to_rate, from_rate)}
    end
  end

  defp fetch_hub_rate(hub_rates, currency) do
    case Map.get(hub_rates, currency) do
      %Decimal{} = rate -> {:ok, rate}
      _missing -> {:error, :no_rate}
    end
  end

  # GBX is not stored; it is derived from GBP (see `eur_rate/2`).
  defp hub_source_currency("GBX"), do: "GBP"
  defp hub_source_currency(currency), do: currency

  defp hub_rate_from(@hub, _stored), do: {:ok, @one}

  defp hub_rate_from("GBX", stored) do
    with {:ok, gbp} <- hub_rate_from("GBP", stored) do
      {:ok, Decimal.mult(gbp, @gbx_per_gbp)}
    end
  end

  defp hub_rate_from(currency, stored) do
    case Map.get(stored, currency) do
      %Decimal{} = rate -> {:ok, rate}
      _missing -> {:error, :no_rate}
    end
  end

  # One `DISTINCT ON` per quote currency, ordered like `latest/2`: the row with
  # the greatest date on or before `through` wins, and `(base, quote, date)` is
  # unique, so without a `through:` the pick is the same row `latest/2`
  # returns.
  defp latest_hub_rates([], _through), do: %{}

  defp latest_hub_rates(currencies, %Date{} = through) do
    Repo.all(
      from(r in ExchangeRate,
        where:
          r.base_currency == ^@hub and r.quote_currency in ^currencies and
            r.date <= ^through and r.rate > 0,
        order_by: [asc: r.quote_currency, desc: r.date],
        distinct: r.quote_currency,
        select: {r.quote_currency, r.rate}
      )
    )
    |> Map.new()
  end

  @doc "Stored rates, most recent first; `limit:` bounds the read (#771)."
  def list_rates(opts \\ []) do
    query =
      from(r in ExchangeRate,
        order_by: [desc: r.date, asc: r.base_currency, asc: r.quote_currency]
      )

    query =
      case Keyword.get(opts, :limit) do
        n when is_integer(n) and n > 0 -> limit(query, ^n)
        _ -> query
      end

    Repo.all(query)
  end

  @doc """
  Converts `amount` from one currency to another.

  Pass a `%Date{}` as the third argument to value as of that date (most recent
  rate on or before it); omit it to use the latest known rate. Returns
  `{:ok, Decimal}` or `{:error, :no_rate}` when no rate path exists.
  """
  def convert(amount, from, to, date \\ nil)

  def convert(%Decimal{} = amount, from, to, _date) when from == to, do: {:ok, amount}

  def convert(%Decimal{} = amount, from, to, date) do
    with {:ok, rate} <- rate(from, to, date) do
      {:ok, Decimal.mult(amount, rate)}
    end
  end

  @doc """
  Returns the rate to convert one unit of `from` into `to` (`to` per 1 `from`).

  Triangulates through EUR. Returns `{:ok, Decimal}` or `{:error, :no_rate}`.
  """
  def rate(from, to, date \\ nil)

  def rate(from, to, _date) when from == to, do: {:ok, @one}

  def rate(from, to, date) do
    with {:ok, from_rate} <- eur_rate(from, date),
         {:ok, to_rate} <- eur_rate(to, date) do
      {:ok, Decimal.div(to_rate, from_rate)}
    end
  end

  @doc """
  The EUR-hub rate of `currency` on or before `date`: units of the currency
  per 1 EUR, the rate `rate/3` triangulates on (`1` for EUR, `GBP × 100` for
  GBX), carried forward from the most recent stored positive rate.
  `{:error, :no_rate}` when none is stored on or before the date.

  `rate(currency, "EUR", date)` is `1 / hub_rate(currency, date)`; a caller
  that divides two converted amounts can multiply by the hub rates instead
  and divide once, so no 34-digit inverse is rounded into its quotient.
  """
  @spec hub_rate(String.t(), Date.t()) :: {:ok, Decimal.t()} | {:error, :no_rate}
  def hub_rate(currency, %Date{} = date), do: eur_rate(currency, date)

  @doc """
  Converts `amount` using the rate stored on **exactly** `date`.

  `convert/4` values at the most recent rate on or before the date, which is
  right for a valuation: yesterday's rate is the best estimate of today's when
  today has none. It is wrong for a figure that must be *auditable against its
  own booking date* — realized gains (#724, D-1): valuing a sale at a
  neighbouring date's rate produces a wrong number wearing the right units.
  A caller that must not do that asks for this one and handles `:no_rate` by
  excluding and naming the row.
  """
  @spec convert_on(Decimal.t(), String.t(), String.t(), Date.t()) ::
          {:ok, Decimal.t()} | {:error, :no_rate}
  def convert_on(%Decimal{} = amount, from, to, %Date{} = date) do
    with {:ok, rate} <- rate_on(from, to, date) do
      {:ok, Decimal.mult(amount, rate)}
    end
  end

  @doc """
  The rate on **exactly** `date`, triangulated through EUR. Never falls back
  to an earlier date; `{:error, :no_rate}` when either leg has no row for
  that day.
  """
  @spec rate_on(String.t(), String.t(), Date.t()) :: {:ok, Decimal.t()} | {:error, :no_rate}
  def rate_on(from, to, %Date{} = _date) when from == to, do: {:ok, @one}

  def rate_on(from, to, %Date{} = date) do
    with {:ok, from_rate} <- eur_rate_on(from, date),
         {:ok, to_rate} <- eur_rate_on(to, date) do
      {:ok, Decimal.div(to_rate, from_rate)}
    end
  end

  @typedoc "EUR-hub rates by currency and day, as `dated_rates/2` loads them."
  @type dated_rates :: %{{String.t(), Date.t()} => Decimal.t()}

  @doc """
  The EUR-hub rates a list of bookings is converted at, in the two queries of
  `hub_series/3` however many they are: `needed` names each booking's currency
  and the one it becomes, with its day. `:on` takes the rate stored on exactly
  that day (`rate_on/3`), `:through` the most recent one on or before it
  (`rate/3`). A day without one is absent, which is `:no_rate` for
  `convert_dated/5`.
  """
  @spec dated_rates([{String.t(), Date.t()}], :on | :through) :: dated_rates()
  def dated_rates([], _reading), do: %{}

  def dated_rates(needed, reading) when is_list(needed) and reading in [:on, :through] do
    days = needed |> Enum.uniq() |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    every_day = Enum.map(needed, &elem(&1, 1))
    first = Enum.min(every_day, Date)
    # The series opens with a rate carried forward: dated before the first
    # booking, it is no booking's own.
    series = days |> Map.keys() |> hub_series(Date.add(first, -1), Enum.max(every_day, Date))

    for {currency, wanted} <- days,
        {day, rate} <- rates_of_days(currency, series[currency], wanted, reading),
        into: %{},
        do: {{currency, day}, rate}
  end

  defp rates_of_days(@hub, _series, wanted, _reading), do: Enum.map(wanted, &{&1, @one})

  defp rates_of_days(_currency, series, wanted, :on) do
    wanted = MapSet.new(wanted)
    Enum.filter(series, fn {day, _rate} -> day in wanted end)
  end

  defp rates_of_days(_currency, series, wanted, :through) do
    {found, _later, _standing} =
      wanted
      |> Enum.sort(Date)
      |> Enum.reduce({[], series, nil}, fn day, {found, series, standing} ->
        {passed, later} = Enum.split_while(series, &(Date.compare(elem(&1, 0), day) != :gt))
        standing = List.last(passed) || standing
        {if(standing, do: [{day, elem(standing, 1)} | found], else: found), later, standing}
      end)

    found
  end

  @doc """
  `convert_on/4` or `convert/4`, as `rates` was loaded `:on` or `:through`
  (`dated_rates/2`): the same arithmetic in the same order, so the result is
  Decimal-identical and only the lookup moves from a query to memory.
  """
  @spec convert_dated(Decimal.t(), String.t(), String.t(), Date.t(), dated_rates()) ::
          {:ok, Decimal.t()} | {:error, :no_rate}
  def convert_dated(%Decimal{} = amount, from, to, _date, _rates) when from == to,
    do: {:ok, amount}

  def convert_dated(%Decimal{} = amount, from, to, %Date{} = date, rates) do
    case rates do
      %{{^from, ^date} => from_rate, {^to, ^date} => to_rate} ->
        {:ok, Decimal.mult(amount, Decimal.div(to_rate, from_rate))}

      _missing ->
        {:error, :no_rate}
    end
  end

  defp eur_rate_on(@hub, _date), do: {:ok, @one}

  defp eur_rate_on("GBX", date) do
    with {:ok, gbp} <- eur_rate_on("GBP", date) do
      {:ok, Decimal.mult(gbp, @gbx_per_gbp)}
    end
  end

  defp eur_rate_on(ccy, date) do
    base_quote(@hub, ccy)
    |> positive()
    |> where([r], r.date == ^date)
    |> Repo.one()
    |> case do
      %ExchangeRate{rate: rate} -> {:ok, rate}
      nil -> {:error, :no_rate}
    end
  end

  # Units of `ccy` per 1 EUR, the hub-relative rate everything triangulates on.
  defp eur_rate(@hub, _date), do: {:ok, @one}

  defp eur_rate("GBX", date) do
    with {:ok, gbp} <- eur_rate("GBP", date) do
      {:ok, Decimal.mult(gbp, @gbx_per_gbp)}
    end
  end

  defp eur_rate(ccy, date) do
    case lookup(ccy, date) do
      %ExchangeRate{rate: rate} -> {:ok, rate}
      nil -> {:error, :no_rate}
    end
  end

  defp lookup(ccy, nil), do: latest(@hub, ccy)
  defp lookup(ccy, %Date{} = date), do: at_or_before(@hub, ccy, date)

  defp base_quote(base, quote) do
    from(r in ExchangeRate, where: r.base_currency == ^base and r.quote_currency == ^quote)
  end

  # K06: a rate a release before 2026.10.1 stored as 0 is no rate to a read.
  defp positive(query), do: where(query, [r], r.rate > 0)

  @doc """
  The stored rates that are not positive, oldest first, as
  `{base_currency, quote_currency, date}`: rows a release before 2026.10.1
  could store (a rate finer than the column rounded to 0), which no lookup
  reads (K06).
  """
  @spec non_positive_rates() :: [{String.t(), String.t(), Date.t()}]
  def non_positive_rates do
    Repo.all(
      from(r in ExchangeRate,
        where: r.rate <= 0,
        order_by: [asc: r.date, asc: r.base_currency, asc: r.quote_currency],
        select: {r.base_currency, r.quote_currency, r.date}
      )
    )
  end

  @doc """
  The boot step of `report_non_positive_rates/0`, gated by the
  `:report_non_positive_rates_on_boot` config (default true; off in tests,
  where the boot runs outside any test's database ownership).
  """
  @spec report_non_positive_rates_on_boot() :: :ok
  def report_non_positive_rates_on_boot do
    if Application.get_env(:portfolixir, :report_non_positive_rates_on_boot, true),
      do: report_non_positive_rates(),
      else: :ok
  end

  @doc """
  Logs one warning at boot naming each stored rate that is not positive
  (`non_positive_rates/0`), and nothing when there is none. It deletes and
  changes nothing: no read uses such a row, and a history backfill of a
  published day replaces it. Answers `:ok`, also when the table cannot be
  read, so it never stops the boot.
  """
  @spec report_non_positive_rates() :: :ok
  def report_non_positive_rates do
    case non_positive_rates() do
      [] ->
        :ok

      rows ->
        count = length(rows)

        Logger.warning(
          "#{count} stored exchange rate#{if count == 1, do: " is", else: "s are"} not " <>
            "positive and no conversion uses #{if count == 1, do: "it", else: "them"}; a day " <>
            "without a rate is excluded and named where a figure needs it. A history " <>
            "backfill (POST /api/v1/exchange_rates/sync with scope=history) replaces a day " <>
            "the provider publishes. " <>
            Enum.map_join(rows, ", ", fn {base, quote, date} ->
              "#{base}/#{quote} on #{Date.to_iso8601(date)}"
            end)
        )
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] -> :ok
  end

  # A key named twice is refused here, by name (#937, the F13 pattern of
  # Quotes.prepare_rows/3): in one insert chunk the database would refuse the
  # upsert as a whole, and across two chunks the later row would win unseen.
  # A row that is not a map is refused by name too, where the changeset's
  # cast would raise.
  defp prepare_rows(rows, now) do
    Enum.reduce_while(rows, {:ok, [], MapSet.new()}, fn
      row, {:ok, acc, seen} when is_map(row) -> prepare_row(row, acc, seen, now)
      _not_a_row, _acc -> {:halt, {:error, not_a_rate()}}
    end)
    |> case do
      {:ok, prepared, _seen} -> {:ok, Enum.reverse(prepared)}
      {:error, _} = err -> err
    end
  end

  defp prepare_row(row, acc, seen, now) do
    case ExchangeRate.changeset(%ExchangeRate{}, row) do
      %{valid?: true} = changeset ->
        entry =
          changeset.changes
          |> Map.take([:base_currency, :quote_currency, :date, :rate, :source])
          |> Map.put(:inserted_at, now)
          |> Map.put(:updated_at, now)

        key = {entry.base_currency, entry.quote_currency, entry.date}

        if MapSet.member?(seen, key) do
          {:halt, {:error, repeated_key(changeset, key)}}
        else
          {:cont, {:ok, [entry | acc], MapSet.put(seen, key)}}
        end

      invalid ->
        {:halt, {:error, invalid}}
    end
  end

  defp not_a_rate do
    %ExchangeRate{}
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.add_error(:rates, "must be a list of rate objects")
  end

  defp repeated_key(changeset, {base, quote, date}) do
    message = "#{base}/#{quote} on #{Date.to_iso8601(date)} is given more than once"
    Ecto.Changeset.add_error(changeset, :date, message)
  end
end
