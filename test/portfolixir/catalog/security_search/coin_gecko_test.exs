defmodule Portfolixir.Catalog.SecuritySearch.CoinGeckoTest do
  # Not async: one case sets COINGECKO_API_KEY in the environment.
  use ExUnit.Case, async: false

  import Portfolixir.StubPlug, only: [send_json: 2]

  alias Portfolixir.Catalog.SecuritySearch.CoinGecko
  alias Portfolixir.Catalog.SecuritySearch.SearchResult

  defp search(body), do: CoinGecko.search("coin", req: [plug: &send_json(&1, body)])

  # User story:
  # As a local portfolio maintainer adding a coin from a search hit,
  # I want its name, symbol and feed taken over and its currency left open,
  # so that I choose the one I hold it in.
  test "a coin is a crypto hit with its feed and without a currency" do
    coin = %{"id" => "bitcoin", "name" => "Bitcoin", "symbol" => "btc", "market_cap_rank" => 1}

    assert search(%{"coins" => [coin]}) ==
             {:ok,
              [
                %SearchResult{
                  provider: :coingecko,
                  online_id: "bitcoin",
                  name: "Bitcoin",
                  ticker_symbol: "BTC",
                  asset_class: "crypto",
                  currency_code: nil,
                  feed: "COINGECKO",
                  raw: %{"type" => "Cryptocurrency", "market_cap_rank" => 1}
                }
              ]}
  end

  test "an answer without coins has no hits" do
    for body <- [%{"coins" => []}, %{}, %{"coins" => "none"}],
        do: assert({body, search(body)} == {body, {:ok, []}})
  end

  # User story (E25 S3, F29, #888):
  # As an operator who creates securities from a public search API I do not
  # control,
  # I want a coin's fields checked for their type and size,
  # so that a broken answer costs me the field or the coin, not the search.
  test "a mistyped field is left out, a coin without a usable id or name dropped" do
    {:ok, results} =
      search(%{
        "coins" => [
          %{
            "id" => "synthetic-coin",
            "name" => "Synthetic Coin",
            "symbol" => 42,
            "market_cap_rank" => %{"not" => "a rank"},
            "unlisted_blob" => String.duplicate("s", 100_000)
          },
          %{"id" => "plain-coin", "name" => "Plain Coin", "symbol" => "pln"},
          %{"id" => String.duplicate("i", 129), "name" => "Long Id Coin"},
          %{"id" => 7, "name" => "Number Id Coin"},
          %{"id" => "nameless-coin", "name" => nil},
          "no coin"
        ]
      })

    assert Enum.map(results, &{&1.online_id, &1.ticker_symbol, &1.raw}) == [
             {"synthetic-coin", nil, %{"type" => "Cryptocurrency"}},
             {"plain-coin", "PLN", %{"type" => "Cryptocurrency"}}
           ]

    assert Enum.map(results, &SearchResult.to_security_attrs(&1).attributes) ==
             List.duplicate(%{"type" => "Cryptocurrency"}, 2)
  end

  test "a configured COINGECKO_API_KEY is sent as the demo header" do
    System.put_env("COINGECKO_API_KEY", "test-key")
    on_exit(fn -> System.delete_env("COINGECKO_API_KEY") end)
    test_pid = self()

    answer = fn conn ->
      send(test_pid, {:key, Plug.Conn.get_req_header(conn, "x-cg-demo-api-key")})
      send_json(conn, %{"coins" => []})
    end

    assert {:ok, []} = CoinGecko.search("btc", req: [plug: answer])
    assert_received {:key, ["test-key"]}
  end
end
