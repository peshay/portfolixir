defmodule Portfolixir.Ledger.PriceOnDay do
  @moduledoc """
  The price of a security on day D (ADR-0010, amendment of 2026-12-03;
  R-001, #1508): the one rule the valuation reads for today and the
  performance walk for each walked day, so the total of today and the walk's
  end value state one amount for the same bookings.

  **The observations** are the stored closes above 0 (`:quote`; a close of 0
  or below is no price, ADR-0051's amendment of 2026-11-21), the priced buys
  and sells (`:trade`) and the priced inbound and outbound deliveries
  (`:delivery`), each dated on or before D (ADR-0004's cut,
  `Portfolixir.Ledger.counts_as_of/2`). An acquisition at 0 or below — a
  buy or an inbound delivery, a free allotment or a spin-off — is no price,
  as a close of 0 is none; a sale or an outbound delivery at 0, a
  write-off, stays one (the owner's decision of 2026-12-03 in the Sprint 33
  closing act; ADR-0010's residuals).

  **The order.** The newest by date wins; on one day a close wins over a
  booking's price, and the bookings of one day follow the ledger's replay
  order (their id). A priced delivery is the weaker observation of the
  amendment of 2026-09-15, which the amendment of 2026-12-03 keeps (the
  walk's history does not move): it prices a security that nothing priced
  before it, or a retired one whose close has no later close (a stopped
  feed, #610), and leaves an already priced security's price as it is. A
  price a delivery set is served as `:trade`, a booking's price.

  **Whose bookings** give a price is the caller's argument (point 3 of the
  amendment): `price/3` takes the observations it is handed. The valuation
  hands it the whole instance's (`on_day/3`, #406), the walk the walked
  portfolio's own, and reads it incrementally, one walked day after the
  other, through `order_key/1` and `takes?/3`.

  Prices are as the caller states them: the valuation's in the current
  display basis (ADR-0028 §2), the walk's in each day's as-traded basis.
  """

  import Ecto.Query

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @trade_types ["buy", "sell"]
  @delivery_types ["inbound_delivery", "outbound_delivery"]
  @acquisition_types ["buy", "inbound_delivery"]
  @zero Decimal.new("0")

  @type source :: :quote | :trade | :delivery
  @type observation :: %{
          required(:date) => Date.t(),
          required(:close) => Decimal.t(),
          required(:currency) => String.t() | nil,
          required(:price_source) => source(),
          optional(:seq) => integer(),
          optional(:type) => String.t()
        }
  @type price :: %{
          close: Decimal.t(),
          currency: String.t() | nil,
          date: Date.t(),
          price_source: :quote | :trade
        }

  @doc """
  The kind of observation a booking is: `:trade` for a priced buy or sell,
  `:delivery` for a priced delivery, `nil` for every other booking and for
  an acquisition (a buy or an inbound delivery) priced at 0 or below, which
  is no price (`acquisition_at_zero?/2`). A sale or an outbound delivery at
  0 stays an observation. The walk's flow at the booked price is not this
  function's: it reads the row's price, whatever it is.
  """
  @spec source(map()) :: :trade | :delivery | nil
  def source(%{type: type, price: %Decimal{} = price})
      when type in @trade_types or type in @delivery_types do
    cond do
      acquisition_at_zero?(type, price) -> nil
      type in @trade_types -> :trade
      true -> :delivery
    end
  end

  def source(_booking), do: nil

  @doc """
  Whether a booking of `type` at `price` is an acquisition at 0 or below (a
  buy or an inbound delivery: a free allotment, a spin-off), which is no
  price observation, as a close of 0 or below is none.
  """
  @spec acquisition_at_zero?(String.t() | nil, Decimal.t()) :: boolean()
  def acquisition_at_zero?(type, %Decimal{} = price),
    do: type in @acquisition_types and Decimal.compare(price, @zero) != :gt

  @doc """
  The sort key of an observation: its date, then a booking's price before
  a close of the same day (the later one consumed wins), then `seq`, the
  booking's place in the ledger's replay order (`{date, intra_day_order,
  id}`, ADR-0028 §3): its id for the valuation, its index in the walked
  bookings for the walk.
  """
  @spec order_key(observation()) :: {:calendar.date(), 0 | 1, integer()}
  def order_key(%{date: %Date{} = date, price_source: source} = observation),
    do: {Date.to_erl(date), rank(source), Map.get(observation, :seq, 0)}

  @doc "The rank inside one day: a close (1) is consumed after a booking (0)."
  @spec rank(source()) :: 0 | 1
  def rank(:quote), do: 1
  def rank(_booking), do: 0

  @doc """
  Whether an observation of `source` replaces the `current` price (`nil`
  when nothing priced the security yet). A close and a trade always do; a
  priced delivery only when there is no price yet or the current one is
  stale (`stale?`, a boolean or a function computing it on demand): a
  retired security with no later close.
  """
  @spec takes?(map() | nil, source(), boolean() | (-> boolean())) :: boolean()
  def takes?(_current, source, _stale?) when source in [:quote, :trade], do: true
  def takes?(nil, :delivery, _stale?), do: true
  def takes?(_current, :delivery, stale?) when is_function(stale?, 0), do: stale?.()
  def takes?(_current, :delivery, stale?), do: stale? == true

  @doc """
  The price `source` is served as: a close is a quote, a trade's and a
  delivery's booked price is a booking's price, `:trade`.
  """
  @spec served_source(source()) :: :quote | :trade
  def served_source(:quote), do: :quote
  def served_source(_booking), do: :trade

  @doc """
  The price on `day` among `observations` (in any order), or `nil`.

  Options:
    * `:retired` – the security is retired (the catalog's flag): a priced
      delivery after its newest close replaces the price.
    * `:close_ahead` – a close above 0 is stored after `day` that the
      observations do not carry; a retired security's close is then no
      stopped feed.
  """
  @spec price([observation()], Date.t(), keyword()) :: price() | nil
  def price(observations, %Date{} = day, opts \\ []) when is_list(observations) do
    retired? = Keyword.get(opts, :retired, false)

    sorted =
      observations
      |> Enum.reject(&no_price?/1)
      |> Enum.sort_by(&order_key/1)

    last_close = last_close_index(sorted)
    close_ahead? = Keyword.get(opts, :close_ahead, false)

    sorted
    |> Enum.with_index()
    |> Enum.take_while(fn {observation, _index} -> Date.compare(observation.date, day) != :gt end)
    |> Enum.reduce(nil, fn {observation, index}, current ->
      stale? = retired? and not close_ahead? and index >= last_close

      if takes?(current, observation.price_source, stale?),
        do: as_price(observation),
        else: current
    end)
  end

  defp no_price?(%{price_source: :quote, close: %Decimal{} = close}),
    do: Decimal.compare(close, @zero) != :gt

  # A booking observation names its kind where the caller has it (`:type`):
  # an acquisition at 0 or below is no price.
  defp no_price?(%{type: type, close: %Decimal{} = close}),
    do: acquisition_at_zero?(type, close)

  defp no_price?(%{close: %Decimal{}}), do: false
  defp no_price?(_observation), do: true

  # The index of the last close in the sorted list, -1 without one: a
  # point at or after it has no close ahead of it in the list.
  defp last_close_index(sorted) do
    sorted
    |> Enum.with_index()
    |> Enum.filter(fn {observation, _index} -> observation.price_source == :quote end)
    |> Enum.map(fn {_observation, index} -> index end)
    |> Enum.max(fn -> -1 end)
  end

  defp as_price(observation) do
    %{
      close: observation.close,
      currency: observation.currency,
      date: observation.date,
      price_source: served_source(observation.price_source)
    }
  end

  @doc """
  The rule as the computation basis states it in a payload (AGENTS.md:
  every metric states its basis in its payload): `:portfolio` for the
  walk's reads, which price by the walked portfolio's own bookings,
  `:instance` for the valuation's, which price by the whole instance's, in
  the few words the valuation note and a holdings row's basis carry (the
  slim reads' budget, `include_positions=false` and `fields=`).
  """
  @spec basis(:portfolio | :instance) :: String.t()
  def basis(:portfolio) do
    "a security's price on a day is its newest observation dated on or before " <>
      "it — a close above 0, a priced buy or sell of the walked portfolio, or a " <>
      "priced delivery where nothing priced the security before it or a retired " <>
      "security's close has no later close — and on one day a close wins over a " <>
      "booking's price (ADR-0010)"
  end

  def basis(:instance) do
    "the newest close or booked price of any portfolio (ADR-0010)"
  end

  @doc """
  The price on `day` of every security in `security_ids`, from the whole
  instance's bookings (`:instance`, the valuation's argument, #406), in the
  current display basis (ADR-0028 §2): `%{security_id => price | nil}`.

  Reads the newest close above 0 dated on or before `day`, the newest
  priced buy or sell and the first and the newest priced delivery dated on
  or before it, an acquisition at 0 or below left out — the observations `price/3` can let win, as the full list
  would — and, for a retired security, whether a close above 0 is stored
  after `day`.

  Options: `:securities` (`%{id => %Security{}}`) and `:closes` (the
  newest adjusted close per security dated on or before `day`, as
  `Quotes.adjusted_latest_by_security_ids/2` with `through: day` serves
  it) when the caller has loaded them already.
  """
  @spec on_day([integer()], Date.t(), :instance, keyword()) :: %{integer() => price() | nil}
  def on_day(security_ids, day, bookings, opts \\ [])

  def on_day([], _day, :instance, _opts), do: %{}

  def on_day(security_ids, %Date{} = day, :instance, opts) when is_list(security_ids) do
    ids = Enum.uniq(security_ids)
    securities = Keyword.get_lazy(opts, :securities, fn -> Catalog.get_securities_by_ids(ids) end)

    closes =
      Keyword.get_lazy(opts, :closes, fn ->
        Quotes.adjusted_latest_by_security_ids(ids, through: day)
      end)

    booked = booked_observations(ids, day)

    retired_ids =
      for id <- ids, match?(%Security{is_retired: true}, Map.get(securities, id)), do: id

    ahead = Quotes.positive_close_after(retired_ids, day)

    Map.new(ids, fn id ->
      security = Map.get(securities, id)

      observations =
        close_observation(Map.get(closes, id), security) ++ Map.get(booked, id, [])

      {id,
       price(observations, day,
         retired: id in retired_ids,
         close_ahead: MapSet.member?(ahead, id)
       )}
    end)
  end

  defp close_observation(%{date: %Date{} = date, close: %Decimal{} = close}, security) do
    [
      %{
        date: date,
        close: close,
        currency: security && security.currency_code,
        price_source: :quote
      }
    ]
  end

  defp close_observation(_none, _security), do: []

  # The bookings that can win (`price/3`): the newest priced trade, and the
  # first and the newest priced delivery, each dated on or before `day` and
  # none an acquisition at 0 or below (no price, `source/1`)
  # (`Ledger.counts_as_of/2`), in the display basis. A later trade
  # replaces every earlier observation, a delivery only an unpriced or a
  # stale retired security, which the first and the newest decide.
  defp booked_observations(ids, day) do
    newest_trade = distinct_booking(ids, day, @trade_types, :desc)
    first_delivery = distinct_booking(ids, day, @delivery_types, :asc)
    newest_delivery = distinct_booking(ids, day, @delivery_types, :desc)
    events = Quotes.split_events_by_security(ids)

    (newest_trade ++ first_delivery ++ newest_delivery)
    |> Enum.uniq_by(& &1.id)
    |> Enum.group_by(& &1.security_id, fn row ->
      %{
        seq: row.id,
        type: row.type,
        date: row.date,
        currency: row.currency,
        price_source: source(row),
        close: display_price(row, Map.get(events, row.security_id))
      }
    end)
  end

  defp distinct_booking(ids, day, types, direction) do
    from(t in Transaction,
      where: t.security_id in ^ids and t.type in ^types and not is_nil(t.price),
      where: t.price > 0 or t.type not in ^@acquisition_types,
      order_by: [{:asc, t.security_id}, {^direction, t.date}, {^direction, t.id}],
      distinct: t.security_id,
      select: %{
        id: t.id,
        security_id: t.security_id,
        type: t.type,
        date: t.date,
        price: t.price,
        currency: t.currency_code
      }
    )
    |> Ledger.counts_as_of(day)
    |> Repo.all()
  end

  # A booked price is always raw basis (ADR-0028 §2): divided by the
  # cumulative ratio of the splits effective after its date, it prices the
  # post-split quantity in the current basis.
  defp display_price(row, nil), do: row.price

  defp display_price(row, events),
    do: QuoteAdjustment.display_trade_price(row.price, row.date, events)
end
