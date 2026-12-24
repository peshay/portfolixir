defmodule Portfolixir.Fx.RateSyncTest do
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3, send_as: 4]

  alias Portfolixir.Fx
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.Fx.RateSync.Ecb
  alias Portfolixir.Fx.RateSync.Fake
  alias Portfolixir.LazyLoad

  setup do
    Fake.clear_response()
    :ok
  end

  # The rows' default day is this module's own: rates are unique per (base,
  # quote, date), and another async module storing the same day would wait
  # on this test's uncommitted rows (#1018).
  defp row(quote, value, date \\ ~D[2026-05-04]) do
    %{base_currency: "EUR", quote_currency: quote, date: date, rate: value, source: "ecb"}
  end

  # User story:
  # As a self-hosting maintainer,
  # I want exchange rates refreshed from a provider into the local store,
  # so that conversions stay current without manual entry — and tests never
  # make real HTTP calls.
  #
  # Acceptance criteria:
  # - The run stores the provider's rates and says which provider answered,
  #   which feed it ran and how many it stored.
  # - Of a pair a provider names twice on one day the run keeps the first
  #   rate, as the quote adapters keep the first close of a day, and logs how
  #   many it dropped: one repeated row neither fails the run at the writer,
  #   which refuses repeats, nor lets a later row win unannounced (#937, F26).
  test "a sync stores the provider's rates, the first of a repeated pair and day" do
    Fake.put_response({:ok, [row("USD", "1.25"), row("GBP", "0.8"), row("USD", "1.26")]})

    {result, log} = with_log(fn -> RateSync.sync(provider: Fake) end)

    assert result == {:ok, %{provider: :fake, status: :ok, upserted: 2, scope: :latest}}
    assert log =~ "fx rate sync dropped 1 repeated provider rate(s)"

    assert for(rate <- Fx.list_rates(), do: {rate.quote_currency, rate.date, digits(rate.rate)}) ==
             [{"GBP", ~D[2026-05-04], "0.8"}, {"USD", ~D[2026-05-04], "1.25"}]
  end

  test "surfaces provider errors and writes nothing" do
    Fake.put_response({:error, :boom})

    log = capture_log(fn -> assert {:error, :boom} = RateSync.sync(provider: Fake) end)
    assert log =~ "fx rate fetch failed via #{inspect(Fake)}: :boom"
    assert Fx.list_rates() == []
  end

  test "parses the ECB daily XML into EUR-hub rows, dropping unsupported codes" do
    xml = """
    <gesmes:Envelope>
      <Cube>
        <Cube time='2026-05-04'>
          <Cube currency='USD' rate='1.0856'/>
          <Cube currency='GBP' rate='0.8412'/>
          <Cube currency='XYZ' rate='9.9'/>
        </Cube>
      </Cube>
    </gesmes:Envelope>
    """

    assert Ecb.parse(xml) == [row("USD", "1.0856"), row("GBP", "0.8412")]
  end

  # User story (issue #737, Sprint 9 D-1):
  # As a local portfolio maintainer whose realized gain was excluded for a
  # missing close-date rate,
  # I want a one-shot backfill of the historical ECB series through the same
  # sync path,
  # so that every past published date gains its rate at once — and a date the
  # ECB never published stays absent, exactly as the exclusion rule requires.
  #
  # Acceptance criteria:
  # - parse_history/1 reads every dated <Cube time> block into EUR-hub rows,
  #   dropping unsupported currencies and a block without a calendar day; a
  #   body that is no text holds no rate.
  # - backfill/1 fetches the provider's history and upserts it; the result
  #   states scope: :history.
  # - A provider without a history answers {:error, :history_unsupported}.
  test "parses the ECB historical XML into one row per published day and currency" do
    xml = """
    <gesmes:Envelope>
      <Cube>
        <Cube time='2026-02-20'>
          <Cube currency='USD' rate='1.0812'/>
          <Cube currency='GBP' rate='0.8500'/>
        </Cube>
        <Cube time='2026-02-19'>
          <Cube currency='USD' rate='1.0790'/>
          <Cube currency='XYZ' rate='9.9'/>
        </Cube>
        <Cube time='not-a-date'><Cube currency='USD' rate='1'/></Cube>
        <Cube time='2026-02-30'><Cube currency='USD' rate='1'/></Cube>
      </Cube>
    </gesmes:Envelope>
    """

    assert Ecb.parse_history(xml) == [
             row("USD", "1.0812", ~D[2026-02-20]),
             row("GBP", "0.8500", ~D[2026-02-20]),
             row("USD", "1.0790", ~D[2026-02-19])
           ]

    assert Ecb.parse_history(nil) == []
  end

  test "backfill/1 upserts the provider's historical series and says so" do
    Fake.put_history_response(
      {:ok, [row("GBP", "0.85", ~D[2026-02-20]), row("GBP", "0.86", ~D[2026-02-19])]}
    )

    assert {:ok, %{provider: :fake, status: :ok, upserted: 2, scope: :history}} =
             RateSync.backfill(provider: Fake)

    # The exact booking-date rate is now stored — the strict rate_on/3 finds it.
    assert {:ok, rate} = Fx.rate_on("GBP", "EUR", ~D[2026-02-20])
    assert Decimal.equal?(rate, Decimal.div(Decimal.new(1), Decimal.new("0.85")))

    # A date the series does not carry stays absent: the rule is unchanged.
    assert {:error, :no_rate} = Fx.rate_on("GBP", "EUR", ~D[2026-02-21])
  end

  defmodule NoHistory do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider
    @impl true
    def id, do: :no_history
    @impl true
    def fetch(_opts), do: {:ok, []}
  end

  test "backfill/1 names a provider without a history" do
    assert {:error, :history_unsupported} = RateSync.backfill(provider: NoHistory)
  end

  # Acceptance criteria (#936):
  # - Whether a provider publishes a history does not depend on whether
  #   anything loaded its module first: a provider nothing has touched yet
  #   is asked for its history, not answered :history_unsupported.
  test "backfill/1 asks a provider no code has loaded yet for its history" do
    provider = LazyLoad.unload!(LazyLoad.HistoryProvider)

    assert {:ok, %{provider: :lazy_history, upserted: 1, scope: :history}} =
             RateSync.backfill(provider: provider)

    assert {:ok, rate} = Fx.rate_on("EUR", "USD", ~D[2003-04-17])
    assert Decimal.equal?(rate, Decimal.new("1.0500"))
  end

  defmodule GarbageHistory do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider
    @impl true
    def id, do: :garbage
    @impl true
    def fetch(_opts), do: {:ok, []}
    @impl true
    def fetch_history(_opts), do: :not_a_tuple
  end

  defmodule RaisingHistory do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider
    @impl true
    def id, do: :raising
    @impl true
    def fetch(_opts), do: {:ok, []}
    @impl true
    def fetch_history(_opts), do: raise("boom")
  end

  # Review round: the backfill degrades like the daily sync — an unexpected
  # value or a raising adapter is an error, never a crash.
  test "backfill/1 degrades on garbage and on a raising adapter" do
    log =
      capture_log(fn ->
        assert {:error, {:unexpected_response, :not_a_tuple}} =
                 RateSync.backfill(provider: GarbageHistory)
      end)

    assert log =~ "fx history fetch returned unexpected value: :not_a_tuple"

    log =
      capture_log(fn ->
        assert {:error, {:adapter_exception, "boom"}} =
                 RateSync.backfill(provider: RaisingHistory)
      end)

    assert log =~
             ~s(fx history fetch failed via #{inspect(RaisingHistory)}: {:adapter_exception, "boom"})
  end

  # Acceptance criteria:
  # - The daily and the history fetch each ask their own feed, read its rows
  #   from a 200, name another status and pass a transport error on.
  test "the ECB's daily and history feeds are fetched alike, no network" do
    assert Ecb.id() == :ecb

    for {fetch, feed, day} <- [
          {&Ecb.fetch/1, "eurofxref-daily.xml", ~D[2026-05-04]},
          {&Ecb.fetch_history/1, "eurofxref-hist.xml", ~D[2026-02-20]}
        ] do
      xml = "<Cube><Cube time='#{day}'><Cube currency='USD' rate='1.25'/></Cube></Cube>"

      assert {feed, fetch.(req: recorded(&send_as(&1, "text/xml", xml)))} ==
               {feed, {:ok, [row("USD", "1.25", day)]}}

      assert requests() == [{"www.ecb.europa.eu", "/stats/eurofxref/" <> feed}]

      assert {feed, fetch.(req: [plug: &send_as(&1, "text/xml", "", 503)])} ==
               {feed, {:error, {:http_status, 503}}}

      down = [plug: &Req.Test.transport_error(&1, :econnrefused)]
      assert {:error, %Req.TransportError{reason: :econnrefused}} = fetch.(req: down)
    end
  end
end
