defmodule Portfolixir.Catalog.SecuritySearch.PortfolioPerformanceTest do
  # The mapping of Portfolio Performance's security search, answered by a stub.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.SecuritySearch.PortfolioPerformance
  alias Portfolixir.Catalog.SecuritySearch.SearchResult

  defp search(body, status \\ 200) do
    answer = fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(status, Jason.encode!(body))
    end

    PortfolioPerformance.search("muster", req: [plug: answer])
  end

  # User story:
  # As a local portfolio maintainer adding a security from a search hit,
  # I want the hit's name, identifiers and markets taken over,
  # so that the new security needs no typing.
  #
  # Acceptance criteria:
  # - Ticker and currency are the first market's; the ISIN is the online id,
  #   because the search returns no stable one of its own.
  test "a full hit maps to name, identifiers and its first market" do
    xnas = %{"symbol" => "ARBL", "currency" => "USD", "exchange" => "XNAS"}
    xetr = %{"symbol" => "AR8.DE", "currency" => "EUR", "exchange" => "XETR"}

    assert {:ok, [%SearchResult{provider: :portfolio_performance} = result]} =
             search([
               %{
                 "description" => "ARBOLIA INC",
                 "isin" => "USEXMPL10014",
                 "wkn" => "ARBOL1",
                 "type" => "Common Stock",
                 "provider" => "PP",
                 "markets" => [xnas, xetr]
               }
             ])

    assert {result.name, result.isin, result.wkn, result.online_id} ==
             {"Arbolia Inc", "USEXMPL10014", "ARBOL1", "USEXMPL10014"}

    assert {result.ticker_symbol, result.currency_code, result.asset_class} ==
             {"ARBL", "USD", "equity"}

    assert length(result.markets) == 2
  end

  # User story (#314):
  # As a local portfolio maintainer adding a security from a search hit,
  # I want every type Portfolio Performance names to keep the class it
  # had, government bonds a class of their own,
  # so that the security list can show the ISIN's country flag at once.
  #
  # Acceptance criteria:
  # - Every type the mapping knows, in any case and with spaces around it,
  #   maps to its class; a bond type with a government-bond description is
  #   government_bond; an unknown type is "other".
  # - A hit without a type is government_bond on such a description,
  #   "other" otherwise.
  test "every known type keeps its class" do
    table = [
      {"Government Bond", "Muster Industrie 2030", "government_bond"},
      {" sovereign bond ", nil, "government_bond"},
      {"Treasury", nil, "government_bond"},
      {"treasury bond", nil, "government_bond"},
      {"Treasury Note", nil, "government_bond"},
      {"treasury bill", nil, "government_bond"},
      {"GOVT BOND", nil, "government_bond"},
      {"public bond", nil, "government_bond"},
      {"Staatsanleihe", nil, "government_bond"},
      {"Bundesanleihe", nil, "government_bond"},
      {"Bond", "BUNDESREPUBLIK EXAMPLIA 2031", "government_bond"},
      {"Fixed Income", "KINGDOM OF EXAMPLIA 2029", "government_bond"},
      {"Bond", "MUSTER INDUSTRIE AG 2030", "bond"},
      {"fixed income", "MUSTER INDUSTRIE AG 2030", "bond"},
      {"Common Stock", nil, "equity"},
      {"Preferred Stock", nil, "equity"},
      {"Stock", nil, "equity"},
      {"Share", nil, "equity"},
      {"Equity", nil, "equity"},
      {"ADR", nil, "equity"},
      {"GDR", nil, "equity"},
      {"ETF", nil, "etf"},
      {"Exchange-Traded Fund", nil, "etf"},
      {"ETP", nil, "etf"},
      {"ETN", nil, "etf"},
      {"ETC", nil, "etf"},
      {"Mutual Fund", nil, "fund"},
      {"Open-End Fund", nil, "fund"},
      {"Fund", nil, "fund"},
      {"Investment Fund", nil, "fund"},
      {"Cryptocurrency", nil, "crypto"},
      {"Crypto", nil, "crypto"},
      {"Commodity", nil, "commodity"},
      {"Futures", nil, "commodity"},
      {"Index", nil, "index"},
      {"WizardThingy", "REPUBLIC OF EXAMPLIA", "other"},
      {nil, "REPUBLIC OF EXAMPLIA 2034", "government_bond"},
      {nil, "MUSTER INDUSTRIE AG", "other"}
    ]

    {:ok, results} =
      search(
        for {type, description, _class} <- table do
          %{"description" => description || "MUSTER", "type" => type, "markets" => []}
        end
      )

    read =
      for {{type, description, _class}, result} <- Enum.zip(table, results),
          do: {type, description, result.asset_class}

    assert read == table
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a hit that lacks an identifier or a market taken with what it has,
  # so that an incomplete answer still saves me the rest of the typing.
  test "an incomplete hit keeps what it has" do
    market = %{"symbol" => "MYS", "currency" => "USD", "exchange" => "XNAS"}

    # Ticker, currency and the number of markets.
    table = [
      {"a market without a currency", %{"markets" => [%{"symbol" => "MYS"}]}, {"MYS", nil, 1}},
      {"no market", %{"markets" => []}, {nil, nil, 0}},
      {"no list of markets", %{}, {nil, nil, 0}},
      {"one market twice", %{"markets" => [market, market]}, {"MYS", "USD", 1}}
    ]

    {:ok, results} =
      search(for {name, hit, _fields} <- table, do: Map.put(hit, "description", name))

    read =
      for {{name, hit, _fields}, result} <- Enum.zip(table, results) do
        assert {result.isin, result.wkn, result.online_id} == {nil, nil, nil}
        {name, hit, {result.ticker_symbol, result.currency_code, length(result.markets)}}
      end

    assert read == table
  end

  # User story:
  # As a local portfolio maintainer,
  # I want an answer that is no list of hits to be none, and a failed request to
  # say so,
  # so that the search never shows invented or missing results as complete.
  test "an answer that is no list has no hits, one that is not 200 is an error" do
    assert search(%{"error" => "bad"}) == {:ok, []}
    assert search("boom", 500) == {:error, {:http_status, 500}}
  end
end
