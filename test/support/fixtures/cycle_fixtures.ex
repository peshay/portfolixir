defmodule Portfolixir.CycleFixtures do
  @moduledoc """
  A synthetic coin with halving cycles (FR-58, ADR-0060), for the screen's
  tests and the browser walk of the cycle chart (Sprint 29 H7).

  The same coin as the cycles API test's `coin!/3`
  (`test/portfolixir_web/controllers/api_v1_security_cycles_test.exs`):
  bound to Litecoin, a chain without a source, so its halvings are written
  by hand; five halvings, four confirmed; closes that give both bands, their
  parts and `agree`. Every name, date and close is synthetic.

  `cycle_closes/0` and `cycle_halvings/0` are the engine's own world: the same
  halvings, more closes, nothing stored.
  """

  import Portfolixir.WorldFixtures, only: [create_security!: 1, unique: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Chains.ChainRead
  alias Portfolixir.Chains.Registry
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Repo

  @halvings [
    {1, "2013-01-10", true},
    {2, "2015-01-10", true},
    {3, "2017-01-10", true},
    {4, "2019-01-10", true},
    {5, "2021-01-05", false}
  ]

  @closes [
    {~D[2013-01-10], "40"},
    {~D[2013-03-01], "50"},
    {~D[2013-06-01], "80"},
    {~D[2014-09-01], "10"},
    {~D[2015-01-10], "9"},
    {~D[2016-03-01], "200"},
    {~D[2016-09-01], "30"},
    {~D[2017-01-10], "50"},
    {~D[2017-08-01], "500"},
    {~D[2018-05-01], "100"},
    {~D[2019-01-10], "470"},
    {~D[2019-10-01], "1500"},
    {~D[2020-05-01], "1000"}
  ]

  @doc """
  The closes of four halving windows as rows, a close every few months, for
  the engine that reads a series (`series/1`) and no database.
  """
  def cycle_closes do
    [
      # 2013–2015: the series begins 50 days after the halving → partial.
      {~D[2013-03-01], "50"},
      {~D[2013-06-01], "80"},
      {~D[2013-09-01], "20"},
      {~D[2014-03-01], "30"},
      {~D[2014-09-01], "10"},
      {~D[2014-12-01], "15"},
      # 2015–2017: the halving day's close (9) is this window's; equal
      # highest closes (the later one is the top) and equal lowest drawdowns
      # (the earlier one is the low).
      {~D[2015-01-10], "9"},
      {~D[2015-06-01], "40"},
      {~D[2015-12-01], "200"},
      {~D[2016-03-01], "200"},
      {~D[2016-06-01], "60"},
      {~D[2016-09-01], "30"},
      {~D[2016-11-01], "30"},
      {~D[2016-12-20], "45"},
      # 2017–2019: the 2020–2024 shape — a late rally (520) closes above the
      # window's top (500) after its low, a month before the next halving.
      {~D[2017-01-10], "50"},
      {~D[2017-05-01], "300"},
      {~D[2017-08-01], "500"},
      {~D[2017-11-01], "350"},
      {~D[2018-02-01], "120"},
      {~D[2018-05-01], "100"},
      {~D[2018-08-01], "250"},
      {~D[2018-12-01], "520"},
      {~D[2019-01-09], "480"},
      # Since 2019: open, its top 1500 fallen more than 20 % → anchored.
      {~D[2019-01-10], "470"},
      {~D[2019-06-01], "900"},
      {~D[2019-10-01], "1500"},
      {~D[2020-01-01], "1100"},
      {~D[2020-03-01], "1300"},
      {~D[2020-05-01], "1000"}
    ]
  end

  @doc """
  The halvings of `cycle_closes/0`: four confirmed ones and the next, an
  estimate over a window of days.
  """
  def cycle_halvings do
    [
      confirmed(840_000, ~D[2013-01-10]),
      confirmed(1_680_000, ~D[2015-01-10]),
      confirmed(2_520_000, ~D[2017-01-10]),
      confirmed(3_360_000, ~D[2019-01-10]),
      %{height: 4_200_000, date: ~D[2021-01-05], date_end: ~D[2021-01-20], confirmed: false}
    ]
  end

  @doc "A confirmed halving as the cycle engine takes it."
  def confirmed(height, date), do: %{height: height, date: date, date_end: nil, confirmed: true}

  @doc "Rows of a day and a close as the cycle engine takes them."
  def series(rows),
    do: Enum.map(rows, fn {date, close} -> %{date: date, close: Decimal.new(close)} end)

  @doc """
  A coin in USD without halvings or closes, bound to `chain`; `nil` leaves it
  unbound.
  """
  def chain_coin!(chain \\ :bitcoin) do
    coin =
      create_security!(
        name: unique("Synthetic Coin"),
        ticker: nil,
        asset_class: "crypto",
        currency: "USD"
      )

    if chain do
      agent = Actor.api_token_rw("synthetic-agent")
      {:ok, bound} = Catalog.update_security(agent, coin, %{halving_chain: chain})
      bound
    else
      coin
    end
  end

  @doc """
  The coin, bound to `chain` (`:litecoin` by default), with the halvings
  and closes above. Options: `:name`, `:chain`, `:halvings` (how many of
  the five halving rows to write, all by default), `:closes_from` (the
  first close kept; a later one makes the first window partial),
  `:shift_days` (every date moved by that many days, so a test can put the
  last close near today and the bands past it; Sprint 29 H8),
  `:next_window_days` (the unconfirmed halving written as a window of that
  many days after its date, as the chain reader writes the next one),
  `:closes_after` (more `{date, close}` rows on the closes' own calendar,
  moved with them, a row on a day of theirs in its place; there the next
  low's band runs from 2019-12-29 to 2020-12-31 by 300 to 382.93, and the
  open window's top is 1500 on 2019-10-01), `:times` (every close that many
  times as high, `1` by default: a hundred gives the coin prices of six
  figures).
  """
  def synthetic_cycle_coin!(opts \\ []) do
    name = Keyword.get(opts, :name, "Synthetic Cycle Coin")
    chain = Keyword.get(opts, :chain, :litecoin)
    count = Keyword.get(opts, :halvings, length(@halvings))
    shift = Keyword.get(opts, :shift_days, 0)
    agent = Actor.api_token_rw("synthetic-agent")

    coin = create_security!(name: name, ticker: nil, asset_class: "crypto", currency: "USD")
    {:ok, coin} = Catalog.update_security(agent, coin, %{halving_chain: chain})

    window = Keyword.get(opts, :next_window_days)

    for {k, date, confirmed} <- Enum.take(@halvings, count) do
      date = date |> Date.from_iso8601!() |> Date.add(shift)

      extra =
        if window && not confirmed,
          do: %{"timing" => "window", "date_end" => Date.add(date, window)},
          else: %{}

      {:ok, _event} =
        halving!(
          coin,
          chain,
          k * Registry.halving_interval(chain),
          Date.to_iso8601(date),
          confirmed,
          extra
        )
    end

    from = Keyword.get(opts, :closes_from, ~D[1900-01-01])
    times = Decimal.new(Keyword.get(opts, :times, 1))
    closes = Map.merge(Map.new(@closes), Map.new(Keyword.get(opts, :closes_after, [])))

    rows =
      for {date, close} <- closes,
          Date.compare(date, from) != :lt,
          do: %{
            date: Date.add(date, shift),
            close: Decimal.mult(Decimal.new(close), times),
            source: "manual"
          }

    {:ok, _count} = Quotes.upsert_many(coin.id, rows)
    coin
  end

  @doc """
  The `:shift_days` that puts the coin's last close `days_ago` days before
  `today`: its next low's band then runs past today and its next top's band
  lies after it (Sprint 29 H8, the range „Zyklus“).
  """
  def recent_shift(today, days_ago \\ 30),
    do: Date.diff(today, List.last(@closes) |> elem(0)) - days_ago

  @doc """
  Writes `chain`'s state row (ADR-0059 §8) as a run would have left it:
  `attrs` with `:source_host`, `:last_tried_at`, `:last_ok_at` and
  `:last_error`; `:inserted_at` defaults to the last try.
  """
  def chain_state!(chain, attrs) do
    now = DateTime.truncate(DateTime.utc_now(), :second)
    attrs = Map.new(attrs)
    first = attrs[:inserted_at] || attrs[:last_tried_at] || now

    Repo.insert!(
      struct(
        %ChainRead{chain: Atom.to_string(chain), inserted_at: first, updated_at: now},
        attrs
      )
    )
  end

  # A chain without a source takes its halvings by hand (an agent's write);
  # a chain with one only from its reader (ADR-0059 §5), so the fixture
  # writes them as the reader's run does.
  defp halving!(coin, chain, height, date, confirmed, extra) do
    attrs =
      Map.merge(
        %{
          "date" => date,
          "timing" => "exact",
          "confirmed" => confirmed,
          "source_quality" => if(confirmed, do: "primary", else: "unverified")
        },
        extra
      )

    if Registry.has_source?(chain) do
      Events.put_chain_halving(Actor.system_job("chain_read"), coin.id, chain, height, attrs)
    else
      Events.create_event(
        Actor.api_token_rw("synthetic-agent"),
        Map.merge(attrs, %{
          "security_id" => coin.id,
          "kind" => "halving",
          "chain_height" => height,
          "source_quality" => "unverified"
        })
      )
    end
  end
end
