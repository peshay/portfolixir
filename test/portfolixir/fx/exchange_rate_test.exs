defmodule Portfolixir.Fx.ExchangeRateTest do
  use ExUnit.Case, async: true

  import Portfolixir.DataCase, only: [errors_on: 1]

  alias Portfolixir.Fx.ExchangeRate

  # User story:
  # As a maintainer storing EUR-hub exchange rates,
  # I want each rate row validated and its currency codes normalised,
  # so that the rate log holds only supported, well-formed entries regardless
  # of how the input was cased or typed.
  #
  # Acceptance criteria:
  # - A rate names its provenance: auto, manual or ecb, and no other.
  # - A valid row normalises currency codes to trimmed upper case.
  # - An unsupported currency, and a code that is no text, is refused on its
  #   field. The bounds on the value and the date are the provider data
  #   bounds' own (catalog/provider_data_bounds_test).

  defp changeset(overrides \\ %{}) do
    attrs = %{
      base_currency: "eur",
      quote_currency: " usd ",
      date: ~D[2026-06-01],
      rate: Decimal.new("1.25"),
      source: "manual"
    }

    ExchangeRate.changeset(%ExchangeRate{}, Map.merge(attrs, overrides))
  end

  test "a rate may come from the sync, by hand or from the ECB" do
    for source <- ~w(auto manual ecb), do: assert(changeset(%{source: source}).valid?, source)
  end

  test "a valid row normalises currency codes to trimmed upper case" do
    assert %{base_currency: "EUR", quote_currency: "USD"} = changeset().changes
  end

  test "a row that is not well formed is refused on its field" do
    rows = [
      {%{quote_currency: "ZZZ"}, %{quote_currency: ["is not a supported currency"]}},
      {%{base_currency: 978}, %{base_currency: ["is invalid"]}},
      {%{source: "bogus"}, %{source: ["is invalid"]}}
    ]

    assert for({row, _errors} <- rows, do: {row, errors_on(changeset(row))}) == rows
  end
end
