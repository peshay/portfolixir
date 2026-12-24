defmodule Portfolixir.Catalog.FeedsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Feeds

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "en")
    :ok
  end

  # User story:
  # As a local portfolio maintainer choosing a quote feed for a security,
  # I want the feed dropdown to offer only known, serviceable feed codes with
  # readable labels,
  # so that I cannot save a feed string none of the adapters can fetch.
  test "the dropdown offers the known feeds, each by its name" do
    assert Feeds.options() == [
             {"None", "NONE"},
             {"Manual", "MANUAL"},
             {"Portfolio Performance", "PORTFOLIO_PERFORMANCE"},
             {"CoinGecko", "COINGECKO"}
           ]

    assert Feeds.codes() == ~w(NONE MANUAL PORTFOLIO_PERFORMANCE COINGECKO)
  end

  test "an unset or a known feed is supported, nothing else" do
    for {feed, supported?} <- [
          {nil, true},
          {"", true},
          {"NONE", true},
          {"MANUAL", true},
          {"PORTFOLIO_PERFORMANCE", true},
          {"COINGECKO", true},
          {"UNKNOWN", false},
          {"manual", false},
          {:MANUAL, false}
        ] do
      assert {feed, Feeds.supported?(feed)} == {feed, supported?}
    end
  end

  # #785: an identifier an import carried in from outside the set reads as
  # words, never as its slug.
  test "no feed reads as its slug" do
    for {feed, label} <- [
          {"PORTFOLIO_PERFORMANCE", "Portfolio Performance"},
          {"COINGECKO", "CoinGecko"},
          {"WEIRD", "Weird"},
          {"SOME_OTHER_FEED", "Some other feed"},
          {nil, ""},
          {"", ""}
        ] do
      assert {feed, Feeds.label(feed)} == {feed, label}
    end
  end
end
