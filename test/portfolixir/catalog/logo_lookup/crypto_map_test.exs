defmodule Portfolixir.Catalog.LogoLookup.CryptoMapTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.LogoLookup.CryptoMap
  alias Portfolixir.Catalog.Security

  # User story:
  # As a maintainer importing cryptos from Portfolio Performance (which carry
  # no CoinGecko online_id), I want their ticker or name mapped to the right
  # CoinGecko coin id so a logo can still be fetched.
  #
  # Acceptance criteria:
  # - The ticker decides, without its currency pair; the spelled-out name only
  #   where the ticker names no coin.
  test "a coin is found by its ticker, else by its name" do
    for {ticker, name, coin} <- [
          {"BTC", "Bitcoin", "bitcoin"},
          {"ETH", "Ether", "ethereum"},
          {"XRP", "XRP", "ripple"},
          {"DOGE", "Dogecoin", "dogecoin"},
          {"BTC-EUR", "x", "bitcoin"},
          {"eth.x", "x", "ethereum"},
          {"BTC", "Solana", "bitcoin"},
          {nil, "Bitcoin", "bitcoin"},
          {"", "Solana", "solana"},
          {"ZZZ", " SOLANA ", "solana"},
          {"ZZZ", "Mystery Coin", nil},
          {nil, nil, nil}
        ] do
      security = %Security{ticker_symbol: ticker, name: name}
      assert {ticker, name, CryptoMap.coin_id(security)} == {ticker, name, coin}
    end
  end
end
