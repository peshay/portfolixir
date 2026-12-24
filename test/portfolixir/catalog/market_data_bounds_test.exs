defmodule Portfolixir.Catalog.MarketDataBoundsTest do
  # What `Portfolixir.Catalog.MarketDataBounds` holds a stored close and a
  # stored exchange rate to, at each place that applies it (#888): a date no
  # later than today, with one day of zone slack, and a positive value its
  # column holds, so that one implausible row can neither become the valuation
  # price nor hide a stale one. The changesets refuse such a point, adapters
  # and syncs drop it instead of failing the batch, and the latest reads never
  # serve a row dated past the bound.
  # Not async: the FX backfill is single-flight across the node (G04), and
  # this module runs one.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 4, store_past_changeset!: 1]
  import Portfolixir.StubPlug, only: [send_as: 3, send_json: 2]
  import Portfolixir.WorldFixtures, only: [day: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.MarketDataBounds
  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Fx
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.Fx.RateSync.Ecb

  defp security!(attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(
          %{
            name: "Synthetic Provider Co",
            currency_code: "EUR",
            provider: "portfolio_performance",
            ticker_symbol: "SYNP",
            asset_class: "equity"
          },
          attrs
        )
      )

    security
  end

  # User story:
  # As an operator, and as the agent, writing quotes and rates by hand beside
  # the sync,
  # I want one set of plausibility bounds on every writer,
  # so that no path stores what another refuses, and no stored zero becomes a
  # valuation price or a divisor.
  #
  # Acceptance criteria:
  # - The Quote and ExchangeRate changesets refuse a date past the bound, today
  #   and one day of slack; today and the slack day are accepted.
  # - They round the value to its column's scale before the positive check: a
  #   value that rounds to zero is refused, a finer positive value is kept
  #   rounded half up. A value past its column's precision is refused.
  # - The sync judges a point as the changeset does.
  test "a close and a rate are held to the same bounds, by hand and at the sync" do
    today = day(0)
    assert MarketDataBounds.latest_date() == day(1)

    rows = [
      {:close, today, "10", "10"},
      {:close, day(1), "10", "10"},
      {:close, day(2), "10", :date},
      {:close, today, "0", :close},
      {:close, today, "-1.5", :close},
      {:close, today, "0.0000004", :close},
      {:close, today, "0.0000005", "0.000001"},
      {:close, today, "100000000000000", :close},
      {:close, today, "1e15", :close},
      {:rate, today, "1.1", "1.1"},
      {:rate, day(1), "1.1", "1.1"},
      {:rate, day(2), "1.1", :date},
      {:rate, today, "0", :rate},
      {:rate, today, "-1.1", :rate},
      {:rate, today, "0.0000000000000004", :rate},
      {:rate, today, "0.0000000000000005", "0.000000000000001"},
      {:rate, today, "1000000000000000", :rate}
    ]

    stored =
      for {kind, date, value, _expected} <- rows do
        changeset = changeset(kind, date, value)

        outcome =
          if changeset.valid?,
            do: digits(Map.fetch!(changeset.changes, kind)),
            else: changeset |> errors_on() |> Map.keys() |> hd()

        {kind, date, value, outcome}
      end

    assert stored == rows

    judged_otherwise =
      for {kind, date, value, _expected} <- rows,
          MarketDataBounds.plausible?(date, value, column(kind)) !=
            changeset(kind, date, value).valid?,
          do: {kind, date, value}

    assert judged_otherwise == []
  end

  defp changeset(:close, date, close),
    do: Quote.changeset(%Quote{}, %{security_id: 1, source: "manual", close: close, date: date})

  defp changeset(:rate, date, rate) do
    attrs = %{base_currency: "EUR", quote_currency: "USD", source: "manual"}
    ExchangeRate.changeset(%ExchangeRate{}, Map.merge(attrs, %{rate: rate, date: date}))
  end

  defp column(:close), do: MarketDataBounds.close_column()
  defp column(:rate), do: MarketDataBounds.rate_column()

  # User story:
  # As an operator whose valuation prices every position from the latest
  # provider close,
  # I want a provider point that no bound allows dropped at the sync,
  # so that one implausible row can neither become my valuation price nor make
  # a stale security look fresh — and the rest of the batch still lands.
  #
  # Acceptance criteria:
  # - Stubbed Yahoo points dated past the bound, with a zero or negative close,
  #   or with one that rounds to zero at its column or overflows it, store
  #   nothing; the plausible points of the same batch are stored.
  # - The sync reports the security as ok, not as a failed batch.
  # - The adapter drops them itself (defense in depth), before the writer.
  test "a quote sync drops implausible provider points and keeps the batch" do
    security = security!()

    points = [
      {day(-10), 101.5},
      {day(-9), 0},
      {day(-8), -4.25},
      {day(-5), 1.0e-7},
      {day(-4), 1.0e15},
      {day(-3), 103.0},
      {day(30), 999.0},
      {day(4000), 1.0e9}
    ]

    req = [plug: &send_json(&1, yahoo_body(points))]

    assert %{status: :ok, upserted: 2} =
             QuoteSync.sync_security(security,
               adapter_for: %{"portfolio_performance" => Yahoo},
               req: req
             )

    assert stored_closes(security) == [{day(-10), "101.5"}, {day(-3), "103"}]

    assert {:ok, fetched} = Yahoo.fetch(security, req: req)
    assert Enum.map(fetched, & &1.date) == [day(-10), day(-3)]
  end

  defp yahoo_body(points) do
    at = fn {date, _close} ->
      date |> DateTime.new!(~T[14:30:00], "Etc/UTC") |> DateTime.to_unix()
    end

    closes = [%{"close" => Enum.map(points, &elem(&1, 1))}]
    result = %{"timestamp" => Enum.map(points, at), "indicators" => %{"quote" => closes}}
    %{"chart" => %{"result" => [result]}}
  end

  defp stored_closes(security) do
    Quote
    |> where([q], q.security_id == ^security.id)
    |> order_by([q], asc: q.date)
    |> Repo.all()
    |> Enum.map(&{&1.date, digits(&1.close)})
  end

  test "the sync writer drops what any adapter returns out of bounds" do
    security = security!(%{provider: "coingecko", ticker_symbol: "SYNC", currency_code: "USD"})

    QuoteSync.Fake.put_response(
      security.id,
      {:ok,
       [
         %{date: day(-2), close: Decimal.new("12.5")},
         %{date: day(9), close: Decimal.new("13")},
         %{date: day(-1), close: Decimal.new("0")}
       ]}
    )

    {result, log} =
      with_log(fn ->
        QuoteSync.sync_security(security, adapter_for: %{"coingecko" => QuoteSync.Fake})
      end)

    assert %{status: :ok, upserted: 1} = result
    assert stored_closes(security) == [{day(-2), "12.5"}]

    assert log =~
             "quote sync dropped 2 implausible provider point(s) for security ##{security.id}"
  end

  # User story:
  # As an operator whose multi-currency figures convert through the ECB rates,
  # I want a published rate that no bound allows dropped,
  # so that no implausible rate converts my positions.
  #
  # Acceptance criteria:
  # - The daily feed dated past the bound stores nothing and is no failed run.
  # - The history feed's implausible cubes (dated past the bound, zero, rounding
  #   to zero, overflowing) store nothing; its plausible ones are stored.
  # - The adapter drops them itself (defense in depth), before the writer.
  test "an FX sync drops implausible provider rates" do
    # No plausible rate in the daily feed: the writer gets an empty batch,
    # which only this case shows it to take.
    daily = ~s(<Cube><Cube time="#{day(20)}"><Cube currency="USD" rate="1.1"/></Cube></Cube>)

    assert {:ok, %{upserted: 0}} = RateSync.sync(provider: Ecb, req: ecb(daily))
    assert Ecb.parse(daily) == []

    history = """
    <Cube>
      <Cube time="#{day(20)}"><Cube currency="USD" rate="1.2"/></Cube>
      <Cube time="#{day(-5)}">
        <Cube currency="USD" rate="1.1"/>
        <Cube currency="GBP" rate="0.000"/>
        <Cube currency="CHF" rate="0.0000000000000001"/>
        <Cube currency="JPY" rate="1000000000000000"/>
      </Cube>
    </Cube>
    """

    assert {:ok, %{upserted: 1}} = RateSync.backfill(provider: Ecb, req: ecb(history))
    assert stored_rates() == [{"USD", day(-5), "1.1"}]
    assert [%{quote_currency: "USD", rate: "1.1"}] = Ecb.parse_history(history)
  end

  defp ecb(xml), do: [plug: &send_as(&1, "application/xml", xml)]

  defp stored_rates,
    do: for(rate <- Fx.list_rates(), do: {rate.quote_currency, rate.date, digits(rate.rate)})

  # Acceptance criteria:
  # - Whatever a provider other than the ECB adapter returns, the FX sync
  #   writer drops a rate dated past the bound or not positive, stores the
  #   plausible rows of the same batch and answers ok, not a failed batch.
  test "the FX sync writer drops what any provider returns out of bounds" do
    row = fn quote, rate, date ->
      %{base_currency: "EUR", quote_currency: quote, date: date, rate: rate, source: "ecb"}
    end

    RateSync.Fake.put_response(
      {:ok, [row.("USD", "1.1", day(-2)), row.("GBP", "0.9", day(30)), row.("CHF", "0", day(-2))]}
    )

    {result, log} = with_log(fn -> RateSync.sync(provider: RateSync.Fake) end)

    assert {:ok, %{upserted: 1}} = result
    assert log =~ "dropped 2 implausible provider rate(s)"
    assert stored_rates() == [{"USD", day(-2), "1.1"}]
  end

  # User story:
  # As an operator upgrading an instance that may already hold a row dated in
  # the future,
  # I want the latest-quote and latest-rate reads, and the close a day change
  # is measured against, capped at the bound,
  # so that such a row neither prices my positions nor hides a stale quote.
  #
  # Acceptance criteria:
  # - A stored quote dated past the bound is not the latest quote, in the
  #   single, bulk, last-two and catalog-metrics reads.
  # - The day change goes from the older plausible close to the newer one:
  #   9 to 10 is +1, exactly one ninth.
  # - A security whose newest plausible quote is stale stays in stale_quote.
  # - A stored rate dated past the bound is not the latest rate.
  test "the latest reads never serve a row dated past the bound" do
    security = security!()
    {older, old, future} = {day(-31), day(-30), day(60)}

    for {date, close} <- [{older, "9"}, {old, "10"}, {future, "5000"}],
        do: store_close!(security, date, close, "auto")

    assert %Quote{date: ^old} = Quotes.latest(security.id)
    assert %{date: ^old} = Quotes.adjusted_latest(security.id)
    latest = Quotes.latest_by_security_ids([security.id])
    assert %Quote{date: ^old} = latest[security.id]
    assert [%Quote{date: ^old}, %Quote{date: ^older}] = Quotes.latest_two(security.id)

    [%{metrics: metrics}] = Quotes.attach_metrics([security])
    assert {metrics.latest_price_date, digits(metrics.latest_price)} == {old, "10"}
    assert_decimal(metrics.day_change_abs, "1")
    assert_decimal(metrics.day_change_pct, Decimal.div(1, 9))

    assert security.id in Enum.map(DataQuality.list("stale_quote"), & &1.security.id)

    for {date, rate} <- [{old, "1.1"}, {future, "900"}] do
      store_past_changeset!(%ExchangeRate{
        base_currency: "EUR",
        quote_currency: "USD",
        date: date,
        rate: Decimal.new(rate),
        source: "ecb"
      })
    end

    assert %ExchangeRate{date: ^old} = Fx.latest("EUR", "USD")
    assert_decimal(Fx.hub_rates(["USD"])["USD"], "1.1")
    assert {:ok, rate} = Fx.rate("EUR", "USD")
    assert_decimal(rate, "1.1")
  end
end
