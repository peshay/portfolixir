defmodule PortfolixirWeb.ApiV1QuotesTest do
  # The security search, the quotes a client writes and reads, and the quote
  # and exchange-rate syncs it starts. No request leaves the test: every
  # source is a fake.
  #
  # async: false -- the adapter a quote sync takes is the application's
  # configuration.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 1, deposit!: 4, put_rate!: 3]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Fake, as: QuoteSource
  alias Portfolixir.Fx.RateSync.Fake, as: RateSource

  setup do
    configured = Application.get_env(:portfolixir, QuoteSync, [])
    adapters = %{"manual" => QuoteSource}
    Application.put_env(:portfolixir, QuoteSync, Keyword.put(configured, :adapter_for, adapters))
    on_exit(fn -> Application.put_env(:portfolixir, QuoteSync, configured) end)
  end

  defp security!(attrs) do
    base = %{name: "Synced Security", currency_code: "USD", provider: "manual"}
    {:ok, security} = Catalog.create_security(Actor.owner_ui(), Map.merge(base, attrs))
    security
  end

  # User story:
  # As a local portfolio maintainer,
  # I want online security search and quote maintenance exposed through the API,
  # so that MCP can wrap these actions without adding a second domain layer.
  #
  # Acceptance criteria:
  # - Online search uses the configured provider abstraction.
  # - A quote sync stores the source's close, a client's upsert its own; the
  #   history of a range answers both as decimal strings.
  # - An upsert for an unknown security is the normal 404.
  test "searches a security, syncs and writes its quotes and reads them back" do
    assert [%{"name" => "Arbolia Inc.", "provider" => "portfolio_performance"}] =
             api_data("/api/v1/securities/search?query=arbolia&type=security")

    security = security!(%{})

    QuoteSource.put_response(
      security.id,
      {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("42.50")}]}
    )

    path = "/api/v1/securities/#{security.id}"

    assert :post |> api_request("#{path}/sync_quotes") |> json_response(200) ==
             %{"data" => %{"status" => "ok"}}

    written = %{
      "quotes" => [%{"date" => "2026-05-16", "close" => "43.75", "source" => "manual"}]
    }

    assert %{"data" => %{"upserted" => 1}} =
             :put |> api_request("#{path}/quotes", written) |> json_response(200)

    history = api_data("#{path}/quotes?from=2026-05-01&to=2026-05-31")
    assert Enum.map(history, & &1["close"]) == ["42.5", "43.75"]

    assert :put |> api_request("/api/v1/securities/999999/quotes", written) |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}
  end

  # User story (#1410, Sprint 28 Q1; #1411, Q2):
  # As an agent syncing one security's quotes,
  # I want an answer that says why nothing was stored,
  # so that I never take a missing provider, the operator's manual feed or
  # another listing for fresh quotes.
  #
  # Acceptance criteria:
  # - The answer is the status and, unless it is "ok", its reason, and nothing
  #   else: no word of the source is echoed (#770).
  # - Without an adapter for its provider, or with the feed set to MANUAL, a
  #   security is skipped; a retired one is synced.
  # - An answer in another currency, or with a currency that is no code, is an
  #   error of its own.
  # - A quote is stored on "ok" alone.
  test "a quote sync answers its status and reason, and stores a quote on ok alone" do
    quotes = {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("8.00")}]}
    skipped = &%{"status" => "skipped", "reason" => &1}
    failed = &%{"status" => "error", "reason" => &1}

    for {name, attrs, source, answer, stored} <- [
          {"no adapter", %{provider: "coingecko"}, quotes, skipped.("no_provider_adapter"), nil},
          {"a manual feed", %{feed: "MANUAL"}, quotes, skipped.("manual_feed"), nil},
          {"a retired security", %{is_retired: true}, quotes, %{"status" => "ok"}, "8"},
          {"another currency", %{}, {:error, {:currency_mismatch, "GBP"}},
           failed.("currency_mismatch"), nil},
          {"no currency code", %{}, {:error, {:invalid_currency, "€€€"}},
           failed.("invalid_currency"), nil}
        ] do
      security = security!(attrs)
      QuoteSource.put_response(security.id, source)

      {response, _log} =
        with_log(fn -> api_request(:post, "/api/v1/securities/#{security.id}/sync_quotes") end)

      assert {name, json_response(response, 200)} == {name, %{"data" => answer}}

      latest = Quotes.latest(security.id)
      assert {name, latest && digits(latest.close)} == {name, stored}
    end
  end

  # User story:
  # As an API client (and the LLM behind it),
  # I want to refresh and read exchange rates,
  # so that multi-currency valuations convert into the portfolio base currency.
  #
  # Acceptance criteria:
  # - `POST /api/v1/exchange_rates/sync` returns the provider sync result.
  # - `GET /api/v1/exchange_rates` lists the stored rates as decimal strings.
  # - Beside them, whatever the limit, `coverage` says per currency the
  #   instance uses from which day to which day rates are stored, the newest
  #   rate as a decimal string, the earliest booking in it, and whether that
  #   booking is older than the first stored day (#1620).
  test "syncs and lists exchange rates" do
    RateSource.put_response(
      {:ok,
       [
         %{
           base_currency: "EUR",
           quote_currency: "USD",
           date: ~D[2026-06-04],
           rate: "1.25",
           source: "ecb"
         }
       ]}
    )

    assert %{"data" => %{"provider" => "fake", "status" => "ok", "upserted" => 1}} =
             api_conn() |> post("/api/v1/exchange_rates/sync") |> json_response(200)

    assert [
             %{
               "base_currency" => "EUR",
               "quote_currency" => "USD",
               "rate" => "1.25",
               "source" => "ecb"
             }
           ] = api_data("/api/v1/exchange_rates")

    dollars = base_world(cash_currency: "USD")
    deposit!(dollars, "100", ~D[2025-02-03], currency: "USD")
    put_rate!("USD", ~D[2026-06-03], "1.20")

    assert %{"data" => [_newest], "truncated" => true, "coverage" => coverage} =
             api_conn() |> get("/api/v1/exchange_rates?limit=1") |> json_response(200)

    assert coverage == [
             %{
               "currency" => "USD",
               "first_date" => "2026-06-03",
               "newest_date" => "2026-06-04",
               "newest_rate" => "1.25",
               "first_booking_date" => "2025-02-03",
               "gap" => true
             }
           ]
  end
end
