defmodule Portfolixir.Catalog.QuoteSync.YahooTest do
  # What Yahoo's chart feed is asked for, and what its answers mean. Every
  # answer is synthetic, given by a stub in the request's place.
  use ExUnit.Case, async: true

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_json: 2, send_json: 3]

  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Catalog.Security

  @empty %{"chart" => %{"result" => []}}

  # User story:
  # As a local portfolio maintainer,
  # I want the closes of my stocks and funds read from Yahoo's chart feed,
  # so that the chart shows real historical closes for the tickers I added.
  #
  # Acceptance criteria:
  # - Each UNIX timestamp is paired with the close beside it, ascending by
  #   day, a day's first close standing for it; a day without a close is left
  #   out.
  # - The answer carries the currency it stated, for the sync to keep on the
  #   security (#1415).
  test "a chart answer becomes one dated close a day and names its currency" do
    chart =
      chart(%{"currency" => "USD"}, [
        {1_715_174_400, 105.25},
        {1_715_001_600, 100.10},
        {1_715_088_000, nil},
        {1_715_177_700, 106.5}
      ])

    security = security(ticker_symbol: "ARBL", currency_code: "USD")

    assert fetch(security, chart) ==
             {:ok,
              [
                %{date: ~D[2024-05-06], close: Decimal.new("100.1")},
                %{date: ~D[2024-05-08], close: Decimal.new("105.25")}
              ], %{currency: "USD"}}
  end

  test "an answer without a result has no closes" do
    for body <- [@empty, %{"chart" => %{}}, %{"chart" => %{"result" => nil}}] do
      assert {body, fetch(security([]), body)} == {body, {:ok, []}}
    end
  end

  test "a failed answer is named by its HTTP status" do
    opts = recorded(&send_json(&1, @empty, 429))
    assert Yahoo.fetch(security([]), req: opts) == {:error, {:http_status, 429}}
  end

  # User story:
  # As an operator whose tickers come from an import,
  # I want a security that cannot be asked for refused before any request,
  # and every ticker sent as one encoded part of the address,
  # so that a value with reserved characters can change neither the endpoint
  # nor the query (#763).
  #
  # Acceptance criteria:
  # - No request leaves for a security without a ticker, nor for a coin
  #   without a currency; each answers its own reason.
  # - A coin is asked for as its ticker and currency in capitals, any other
  #   security by its ticker as it stands.
  # - The query asks for the daily closes from the first one to now, whatever
  #   the ticker holds: Yahoo thins a `range=max` answer to months.
  test "a security that cannot be asked for is refused before any request" do
    coin = [provider: "coingecko", ticker_symbol: "BTC"]

    rows = [
      {[ticker_symbol: nil], :missing_ticker},
      {[ticker_symbol: ""], :missing_ticker},
      {coin ++ [currency_code: nil], :missing_currency},
      {coin ++ [currency_code: ""], :missing_currency}
    ]

    for {fields, reason} <- rows do
      assert {fields, fetch(security(fields), @empty)} == {fields, {:error, reason}}
    end

    assert requests() == []
  end

  test "asks for the whole daily history under the security's own symbol" do
    rows = [
      {[ticker_symbol: "ARBL.DE"], "ARBL.DE"},
      {[provider: "coingecko", ticker_symbol: "btc", currency_code: "eur"], "BTC-EUR"},
      {[provider: "manual", ticker_symbol: "A/B?x=1#frag&y"], "A%2FB%3Fx%3D1%23frag%26y"}
    ]

    for {fields, symbol} <- rows do
      started = System.os_time(:second)
      assert Yahoo.fetch(security(fields), req: [plug: asked_by(self())]) == {:ok, []}

      assert_received {:asked, address, query}
      assert address == "query1.finance.yahoo.com/v8/finance/chart/" <> symbol
      assert {now, query} = Map.pop!(query, "period2")
      assert query == %{"period1" => "0", "interval" => "1d"}
      assert String.to_integer(now) in started..System.os_time(:second)
    end
  end

  # User story (#1411, #1415, Sprint 28 Q2 and Q3; closing act, QA3):
  # As a local portfolio maintainer,
  # I want a chart answer refused whose stated currency is not the security's
  # own, or is no currency at all,
  # so that a ticker that resolves to another listing never stores USD closes
  # as EUR closes, and every figure built on them stays right.
  #
  # Acceptance criteria:
  # - The security's own currency answers the rows and that currency.
  # - Another currency answers `{:error, {:currency_mismatch, currency}}` and
  #   no rows. It is compared as written: Yahoo's minor units (`GBp` pence,
  #   `ZAc` cents, `ILA` agorot) are another currency than their major one.
  # - A stated value that is not three ASCII letters answers
  #   `{:error, {:invalid_currency, value}}` and no rows, the value cut to 16
  #   characters.
  # - An answer that states none answers its rows alone.
  test "closes are taken in the security's own currency, or where none is stated" do
    closes = [%{date: ~D[2024-05-06], close: Decimal.new("100.1")}]
    mismatch = &{:error, {:currency_mismatch, &1}}
    invalid = &{:error, {:invalid_currency, &1}}

    # The security's currency, what the answer states, what is returned.
    rows = [
      {"EUR", %{"currency" => "EUR"}, {:ok, closes, %{currency: "EUR"}}},
      {"EUR", %{"currency" => "USD"}, mismatch.("USD")},
      {"GBP", %{"currency" => "GBp"}, mismatch.("GBp")},
      {"ZAR", %{"currency" => "ZAc"}, mismatch.("ZAc")},
      {"ILS", %{"currency" => "ILA"}, mismatch.("ILA")},
      {"EUR", %{"currency" => "€€€"}, invalid.("€€€")},
      {"EUR", %{"currency" => "USDX"}, invalid.("USDX")},
      {"EUR", %{"currency" => "US D"}, invalid.("US D")},
      {"EUR", %{"currency" => "USD\n"}, invalid.("USD\n")},
      {"EUR", %{"currency" => "U$D"}, invalid.("U$D")},
      {"EUR", %{"currency" => "US\u200BD"}, invalid.("US\u200BD")},
      {"EUR", %{"currency" => "ＵＳＤ"}, invalid.("ＵＳＤ")},
      {"EUR", %{"currency" => String.duplicate("X", 5000)}, invalid.("XXXXXXXXXXXXXXXX")},
      {"EUR", nil, {:ok, closes}},
      {"EUR", %{}, {:ok, closes}},
      {"EUR", %{"currency" => nil}, {:ok, closes}},
      {"EUR", %{"currency" => ""}, {:ok, closes}},
      {"EUR", %{"currency" => 42}, {:ok, closes}}
    ]

    answers =
      for {own, meta, _answer} <- rows do
        security = security(ticker_symbol: "ARBL", currency_code: own)
        {own, meta, fetch(security, chart(meta, [{1_715_001_600, 100.10}]))}
      end

    assert answers == rows
  end

  defp security(fields) do
    struct!(
      %Security{id: 1, provider: "portfolio_performance", ticker_symbol: "ARBL"},
      fields
    )
  end

  defp fetch(security, body), do: Yahoo.fetch(security, req: recorded(&send_json(&1, body)))

  # An answer of one result; `meta` nil leaves the key out.
  defp chart(meta, points) do
    {timestamps, closes} = Enum.unzip(points)
    quotes = %{"timestamp" => timestamps, "indicators" => %{"quote" => [%{"close" => closes}]}}
    %{"chart" => %{"result" => [if(meta, do: Map.put(quotes, "meta", meta), else: quotes)]}}
  end

  defp asked_by(test) do
    fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      send(test, {:asked, conn.host <> conn.request_path, conn.query_params})
      send_json(conn, @empty)
    end
  end
end
