defmodule Portfolixir.Catalog.QuoteSyncTest do
  # The quote sync over the whole catalog and over one security, every
  # provider answered by a stub. A full sync runs once at a time across the
  # node: not async. What Yahoo's answers mean is in `quote_sync/yahoo_test.exs`.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_json: 2]
  import Portfolixir.WorldFixtures, only: [put_quote!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Fake
  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Journal
  alias Portfolixir.RefusedWrite

  # Tells the test which security it was asked for, and answers a close, so
  # that a call which should not be made leaves a quote behind too.
  defmodule Asked do
    @moduledoc false
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :asked

    @impl true
    def fetch(security, _opts) do
      send(self(), {:asked, security.name})
      {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("999")}]}
    end
  end

  # Tells the test, which it finds in the sync's options, of each fetch and
  # waits for its word.
  defmodule Held do
    @moduledoc false
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :held

    @impl true
    def fetch(security, opts) do
      send(opts[:test], {:fetch, security.id, self()})

      receive do
        :go -> {:ok, []}
      after
        5_000 -> {:ok, []}
      end
    end
  end

  @day ~D[2026-05-15]

  # User story:
  # As a local portfolio maintainer,
  # I want quote sync to report the securities it skipped, each with its
  # reason,
  # so that missing setup is auditable instead of being counted as success.
  #
  # Acceptance criteria:
  # - A security whose provider has no adapter, or that has no provider, is
  #   skipped as `:no_provider_adapter`; one its adapter cannot ask for as
  #   `:missing_ticker` or `:missing_currency`. No request leaves for it.
  # - The full sync counts them as skipped and gives the same reasons.
  test "a security nothing can be asked for is skipped with its reason" do
    opts = [adapter_for: %{"manual" => Yahoo}, req: recorded(&send_json(&1, %{}))]

    rows = [
      {security!("No adapter", provider: "coingecko"), :no_provider_adapter},
      {security!("No provider", provider: nil), :no_provider_adapter},
      {security!("No ticker", ticker_symbol: nil), :missing_ticker}
    ]

    skipped =
      for {security, reason} <- rows, into: %{}, do: {security.id, {:skipped, reason, nil}}

    alone = for {security, _} <- rows, do: QuoteSync.sync_security(security, opts)
    assert outcomes(alone) == skipped

    assert {:ok, %{ok: 0, skipped: 3, error: 0, results: results}} = QuoteSync.sync_all(opts)
    assert outcomes(results) == skipped

    # A coin is asked for as a pair with its currency, which a stored one has.
    coin = %{security!("Coin", provider: "coingecko", ticker_symbol: "SYN") | currency_code: nil}
    opts = Keyword.put(opts, :adapter_for, %{"coingecko" => Yahoo})

    assert %{status: :skipped, reason: :missing_currency} = QuoteSync.sync_security(coin, opts)
    assert requests() == []
  end

  # User story (#1410):
  # As a local portfolio maintainer who keeps a security's quotes by hand,
  # I want the scheduled run and "sync all" to leave a security alone whose
  # feed is Manual or None, and a retired one, and an explicit sync of one
  # security to still fetch a retired one,
  # so that no provider row lands behind a feed the screen says is manual, or
  # on a sold-out or delisted security nobody prices any more, while I can
  # refill a retired security's history on purpose.
  #
  # Acceptance criteria:
  # - A security whose feed is MANUAL or NONE is skipped as `:manual_feed` on
  #   both paths; the full run skips a retired one as `:retired`. No provider
  #   is asked for them and no quote is stored.
  # - The other securities of the run are synced as before; an explicit sync
  #   of the retired security asks its provider and stores the rows.
  test "a manual feed stops every sync, a retired security only the full run" do
    adapters = [adapter_for: %{"manual" => Asked}]
    manual = security!("Manual", feed: "MANUAL")
    none = security!("None", feed: "NONE")
    retired = security!("Retired", is_retired: true)
    synced = security!("Synced", feed: "PORTFOLIO_PERFORMANCE")

    assert {:ok, %{ok: 1, skipped: 3, error: 0, results: results}} = QuoteSync.sync_all(adapters)

    assert outcomes(results) == %{
             manual.id => {:skipped, :manual_feed, nil},
             none.id => {:skipped, :manual_feed, nil},
             retired.id => {:skipped, :retired, nil},
             synced.id => {:ok, nil, 1}
           }

    assert asked() == ["Synced"]

    alone =
      for security <- [manual, none, retired], do: QuoteSync.sync_security(security, adapters)

    assert outcomes(alone) == %{
             manual.id => {:skipped, :manual_feed, nil},
             none.id => {:skipped, :manual_feed, nil},
             retired.id => {:ok, nil, 1}
           }

    assert asked() == ["Retired"]
    assert Enum.map([manual, none], &stored/1) == [[], []]
    assert Enum.map([retired, synced], &stored/1) == List.duplicate([{@day, "999", "manual"}], 2)
  end

  # User story (T-9, Sprint 17; closing act, γ D7; #1410):
  # As the operator releasing the manual quotes of a security,
  # I want the page to know beforehand whether a sync can refill it,
  # so that it says the released days stay empty and never promises a refill
  # the sync will skip.
  #
  # Acceptance criteria:
  # - `adapter?/2` is true exactly when the configured adapter map (or
  #   `:adapter_for`) has an adapter for the security's provider and that
  #   adapter can ask for the security: Yahoo needs a ticker, and for a coin
  #   a currency too. An adapter that does not say can ask for any.
  # - It is false for a feed of MANUAL or NONE, and true for a retired one.
  test "adapter?/2 says whether a sync could fetch the security's quotes" do
    fake = %{"manual" => Fake}
    yahoo = %{"portfolio_performance" => Yahoo, "coingecko" => Yahoo}
    listed = %{provider: "portfolio_performance", ticker_symbol: "MGEQ.DE"}
    coin = %{provider: "coingecko", ticker_symbol: "BTC"}

    rows = [
      {"an adapter for the provider", %{}, fake, true},
      {"none for the provider", %{}, yahoo, false},
      {"no provider", %{provider: nil}, fake, false},
      {"a feed of MANUAL", %{feed: "MANUAL"}, fake, false},
      {"a feed of NONE", %{feed: "NONE"}, fake, false},
      {"a retired security", %{is_retired: true}, fake, true},
      {"Yahoo with a ticker", listed, yahoo, true},
      {"Yahoo without a ticker", %{listed | ticker_symbol: nil}, yahoo, false},
      {"Yahoo with an empty ticker", %{listed | ticker_symbol: ""}, yahoo, false},
      {"Yahoo with a coin and its currency", coin, yahoo, true},
      {"Yahoo with a coin without one", Map.put(coin, :currency_code, nil), yahoo, false}
    ]

    security = security!("Meridian Global Equity ETF")

    answers =
      for {name, fields, adapters, _expected} <- rows do
        {name, fields, adapters,
         QuoteSync.adapter?(Map.merge(security, fields), adapter_for: adapters)}
      end

    assert answers == rows

    # The test configuration names no adapter at all.
    refute QuoteSync.adapter?(security)
  end

  # User story (security review 2026-10-12, H39):
  # As the operator,
  # I want one sync of every security at a time, whoever starts it (a page, a
  # second window, the scheduled tick),
  # so that overlapping runs never ask a provider twice.
  #
  # Acceptance criteria:
  # - While one runs, a second answers {:error, :sync_in_progress} at once and
  #   asks no provider; once the first has ended, a new one runs.
  test "one sync of every security runs at a time" do
    %{id: id} = security!("Alpha")
    opts = [adapter_for: %{"manual" => Held}, test: self()]
    first = Task.async(fn -> QuoteSync.sync_all(opts) end)
    assert_receive {:fetch, ^id, held}

    second = Task.async(fn -> QuoteSync.sync_all(opts) end)
    assert Task.await(second) == {:error, :sync_in_progress}
    refute_received {:fetch, _, _}

    send(held, :go)
    assert {:ok, %{ok: 1}} = Task.await(first)

    third = Task.async(fn -> QuoteSync.sync_all(opts) end)
    assert_receive {:fetch, ^id, held}
    send(held, :go)
    assert {:ok, %{ok: 1}} = Task.await(third)
  end

  # User story:
  # As an operator syncing every security on a schedule,
  # I want one security whose quotes cannot be fetched or stored reported as
  # that security's error,
  # so that the rest of the catalog is still synced in the same run.
  #
  # Acceptance criteria:
  # - The failing security's result is an error with its reason, logged with
  #   the provider's or the database's own words; it keeps no quote, and
  #   every other security's quotes are stored.
  test "a failed fetch is that security's error alone" do
    failing = security!("Failing")
    healthy = security!("Healthy")
    Fake.put_response(failing.id, {:error, :timeout})
    Fake.put_response(healthy.id, {:ok, [point(@day, "50")]})

    {{:ok, result}, log} =
      with_log(fn -> QuoteSync.sync_all(adapter_for: %{"manual" => Fake}) end)

    assert %{ok: 1, error: 1, skipped: 0} = result

    assert outcomes(result.results) ==
             %{failing.id => {:error, :timeout, nil}, healthy.id => {:ok, nil, 1}}

    assert log =~ "quote fetch failed for security ##{failing.id} via #{inspect(Fake)}: :timeout"
    assert {stored(failing), stored(healthy)} == {[], [{@day, "50", "manual"}]}
  end

  test "a failed write is that security's error alone" do
    failing = security!("Refused")
    healthy = security!("Healthy")
    RefusedWrite.install!("security_quotes", "NEW.security_id = #{failing.id}")

    for security <- [failing, healthy],
        do: Fake.put_response(security.id, {:ok, [point(@day, "42")]})

    {{:ok, result}, log} =
      with_log(fn -> QuoteSync.sync_all(adapter_for: %{"manual" => Fake}) end)

    assert %{ok: 1, error: 1, skipped: 0} = result

    assert outcomes(result.results) ==
             %{failing.id => {:error, :persist_failed, nil}, healthy.id => {:ok, nil, 1}}

    assert log =~
             "quote persistence failed for security ##{failing.id}: " <>
               "ERROR P0001 (raise_exception) synthetic persistence failure"

    assert {stored(failing), stored(healthy)} == {[], [{@day, "42", "manual"}]}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want quote history to keep itself up to date, and never to overwrite a
  # quote I entered by hand,
  # so that the list and the chart reflect today's market without manual
  # entry, and a correction survives every sync.
  #
  # Acceptance criteria:
  # - The sync stores the provider's closes under the provider's name, a new
  #   day as well as one an earlier sync stored.
  # - A stored manual quote keeps its close and source; the result counts it
  #   as skipped, and a warning says so.
  test "a sync stores new closes, replaces its own and leaves a manual one alone" do
    security = security!("Gamma", provider: "coingecko")
    put_quote!(security, ~D[2026-05-14], "90", "coingecko")
    put_quote!(security, ~D[2026-05-15], "100", "manual")

    Fake.put_response(
      security.id,
      {:ok,
       [point(~D[2026-05-13], "85"), point(~D[2026-05-14], "95"), point(~D[2026-05-15], "110")]}
    )

    {result, log} =
      with_log(fn -> QuoteSync.sync_all(adapter_for: %{"coingecko" => Fake}) end)

    assert {:ok, %{ok: 1, skipped: 0, error: 0, results: [%{upserted: 2, skipped_manual: 1}]}} =
             result

    assert log =~ "quote sync skipped 1 manual quote row(s) for security ##{security.id}"

    assert stored(security) == [
             {~D[2026-05-13], "85", "coingecko"},
             {~D[2026-05-14], "95", "coingecko"},
             {~D[2026-05-15], "100", "manual"}
           ]
  end

  # User story (#1411, #1415; Sprint 28 Q2 and Q3):
  # As a local portfolio maintainer,
  # I want the sync to store nothing for a security whose provider answers in
  # another currency, to name it in the sync's result, and to keep the
  # currency a provider stated on the security, a refused one too,
  # so that a wrong listing never writes a series every figure then reads,
  # the others still sync, and a series stored before the check, or a ticker
  # that moved to another listing, can be named later without fetching
  # anything.
  #
  # Acceptance criteria:
  # - Through the shipped Yahoo adapter, a USD answer for a EUR security and
  #   a GBp answer for a GBP security are each that security's error,
  #   `{:currency_mismatch, provider_currency}`, with no quote stored.
  # - An answer in the security's own currency, and one that states none, are
  #   stored.
  # - Each stated currency is on its security afterwards, journaled under the
  #   system job "quote_sync"; the answer that stated none leaves none.
  test "an answer in another currency stores no quote, and the currency stated is kept" do
    usd = security!("Listing USD", currency_code: "EUR", ticker_symbol: "ALSD")
    pence = security!("Listing GBp", currency_code: "GBP", ticker_symbol: "ALGB")
    own = security!("Listing EUR", currency_code: "EUR", ticker_symbol: "ALEU")
    unstated = security!("Listing none", currency_code: "EUR", ticker_symbol: "ALNO")

    result = sync_stating(%{"ALSD" => "USD", "ALGB" => "GBp", "ALEU" => "EUR", "ALNO" => nil})

    assert %{ok: 2, skipped: 0, error: 2} = result

    assert outcomes(result.results) == %{
             usd.id => {:error, {:currency_mismatch, "USD"}, nil},
             pence.id => {:error, {:currency_mismatch, "GBp"}, nil},
             own.id => {:ok, nil, 1},
             unstated.id => {:ok, nil, 1}
           }

    quotes = [{~D[2024-05-06], "100.1", "manual"}]

    for {security, currency, writes, stored} <- [
          {usd, "USD", [:update], []},
          {pence, "GBp", [:update], []},
          {own, "EUR", [:update], quotes},
          {unstated, nil, [], quotes}
        ] do
      kept = Catalog.get_security!(security.id)

      assert {security.name, kept.provider_currency, is_nil(kept.provider_currency_at),
              currency_writes(security), stored(security)} ==
               {security.name, currency, is_nil(currency), writes, stored}
    end
  end

  # Acceptance criteria (#1415):
  # - A later sync that reads the same currency writes nothing: the time stays
  #   the first read's, no journal entry. One that reads another currency
  #   replaces both.
  test "a currency stated again writes nothing, another one replaces it" do
    listing = security!("Listing", currency_code: "EUR", ticker_symbol: "PCUS")
    before_sync = DateTime.utc_now() |> DateTime.truncate(:second)

    sync_stating(%{"PCUS" => "USD"})
    %{provider_currency_at: read_at} = first = Catalog.get_security!(listing.id)
    assert first.provider_currency == "USD"
    assert DateTime.compare(read_at, before_sync) != :lt

    sync_stating(%{"PCUS" => "USD"})
    assert Catalog.get_security!(listing.id) == first
    assert currency_writes(listing) == [:update]

    # The ticker fixed: the provider now states the security's own currency.
    assert %{ok: 1, error: 0} = sync_stating(%{"PCUS" => "EUR"})
    assert Catalog.get_security!(listing.id).provider_currency == "EUR"
    assert currency_writes(listing) == [:update, :update]
  end

  # User story (Sprint 28 Q, coverage):
  # As a local portfolio maintainer whose adapter's answer carries a currency
  # the security cannot store,
  # I want the closes stored and the failed record logged, never the sync
  # failed for it,
  # so that the stated currency, a record about the security, never costs a
  # quote.
  #
  # Acceptance criteria:
  # - An adapter answering its rows with `%{currency: "EURO"}` (not three
  #   letters) has its rows stored and the sync ok; nothing is kept as the
  #   provider currency, and the log names the security.
  # - An answer whose meta carries no currency string stores its rows and
  #   keeps nothing.
  test "a stated currency the writer refuses costs no quote and is logged" do
    unstorable = security!("Unstorable", currency_code: "EUR")
    unstated = security!("Unstated", currency_code: "EUR")
    Fake.put_response(unstorable.id, {:ok, [point(@day, "100")], %{currency: "EURO"}})
    Fake.put_response(unstated.id, {:ok, [point(@day, "100")], %{currency: nil}})

    {{:ok, %{ok: 2, error: 0}}, log} =
      with_log(fn -> QuoteSync.sync_all(adapter_for: %{"manual" => Fake}) end)

    assert log =~ "quote sync kept no provider currency for security ##{unstorable.id}"
    refute log =~ "##{unstated.id}"

    for security <- [unstorable, unstated] do
      assert stored(security) == [{@day, "100", "manual"}]
      assert Catalog.get_security!(security.id).provider_currency == nil
    end
  end

  # A full sync through the Yahoo adapter, each ticker answered with one close
  # in the currency `stated` names for it.
  defp sync_stating(stated) do
    answer = fn conn ->
      currency = Map.fetch!(stated, List.last(conn.path_info))
      meta = if currency, do: %{"currency" => currency}, else: %{}

      result = %{
        "meta" => meta,
        "timestamp" => [1_715_001_600],
        "indicators" => %{"quote" => [%{"close" => [100.10]}]}
      }

      send_json(conn, %{"chart" => %{"result" => [result]}})
    end

    opts = [adapter_for: %{"manual" => Yahoo}, req: recorded(answer)]
    {{:ok, result}, _log} = with_log(fn -> QuoteSync.sync_all(opts) end)
    result
  end

  defp security!(name, attrs \\ []) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{name: name, currency_code: "USD", provider: "manual"}, Map.new(attrs))
      )

    security
  end

  defp point(date, close), do: %{date: date, close: Decimal.new(close)}

  defp outcomes(results),
    do: Map.new(results, &{&1.security_id, {&1.status, &1.reason, &1.upserted}})

  # The names `Asked` was asked for since the last call.
  defp asked do
    receive do
      {:asked, name} -> [name | asked()]
    after
      0 -> []
    end
  end

  defp stored(security) do
    security.id
    |> Quotes.range(~D[2024-01-01], ~D[2026-12-31])
    |> Enum.map(&{&1.date, digits(&1.close), &1.source})
  end

  # What the sync journaled on the security under its own system job.
  defp currency_writes(security) do
    [resource_type: "security", resource_id: to_string(security.id)]
    |> Journal.list_entries()
    |> Enum.filter(&(&1.actor_type == :system_job and &1.actor_label == "quote_sync"))
    |> Enum.map(& &1.operation)
  end
end
