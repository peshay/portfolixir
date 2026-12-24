defmodule Portfolixir.Catalog.WholeNumberAttributesTest do
  # The attributes the field registry types as whole numbers; the market cap
  # rank is the one there is (security review 2026-10-12, H37). What the API
  # answers is api_v1_securities_rank_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Catalog.SecuritySearch.Market
  alias Portfolixir.Catalog.SecuritySearch.SearchResult

  @rank "market_cap_rank"

  # A security added from a search hit whose rank stands in the hit itself,
  # as CoinGecko answers, or among its market's properties, as a listing's.
  # Each hit is a listing of its own: one already stored is not stored again.
  defp from_hit(raw, properties) do
    symbol = "SYC#{System.unique_integer([:positive])}"
    market = %Market{symbol: symbol, currency_code: "EUR", properties: properties}

    hit = %SearchResult{
      provider: :coingecko,
      online_id: String.downcase(symbol),
      name: "Synthetic Coin",
      raw: raw,
      markets: [market]
    }

    Catalog.create_from_search_result(Actor.owner_ui(), hit, market, %{currency_code: "EUR"})
  end

  defp written(rank) do
    Catalog.create_security(Actor.owner_ui(), %{
      name: "Synthetic Coin",
      currency_code: "EUR",
      attributes: %{@rank => rank}
    })
  end

  # User story (H37):
  # As the operator and the agent sorting securities by market cap rank,
  # I want that attribute stored as a number or not at all,
  # so that no value a provider or a writer sent disables the sort.
  #
  # Acceptance criteria:
  # - A whole number and its text are stored as the number, whether written
  #   or found by a search.
  # - Anything else is refused where it is written, with a field error, and
  #   dropped where a provider sent it, since nobody can correct that.
  test "a rank is stored as a whole number or not at all" do
    assert SecurityFields.whole_number_attribute_keys() == [@rank]

    for {sent, stored} <- [
          {7, 7},
          {"12", 12},
          {"unranked", nil},
          {true, nil},
          {1.5, nil},
          {%{"rank" => 1}, nil}
        ] do
      label = inspect(sent)

      for {door, raw, properties} <- [
            {"the hit", %{@rank => sent}, %{}},
            {"its market", %{}, %{@rank => sent}}
          ] do
        assert {:ok, found} = from_hit(raw, properties), "#{label} in #{door}"
        assert found.attributes[@rank] == stored, "#{label} in #{door}"
      end

      case written(sent) do
        {:ok, security} ->
          assert security.attributes[@rank] == stored, label

        {:error, changeset} ->
          assert stored == nil, label

          assert errors_on(changeset) == %{attributes: ["market_cap_rank must be a whole number"]},
                 label
      end
    end
  end

  # User story (H37): the same operator, whose catalog holds a rank an
  # earlier release stored as it came.
  #
  # Acceptance criteria:
  # - An update of another attribute keeps the stored rank and is not
  #   refused for it.
  # - The sort answers whatever is stored: the numbers by value, 200 behind
  #   12, a word, a boolean and a number with an exponent as if there were
  #   none; behind the ranked going up, before them going down.
  test "a rank stored before the rule neither blocks an update nor breaks the sort" do
    stray = overwrite!(create_security!(name: "Word"), attributes: %{@rank => "unranked"})

    assert {:ok, %{attributes: %{@rank => "unranked", "exchange_name" => "Synthetic Exchange"}}} =
             Catalog.update_security(Actor.owner_ui(), stray, %{
               attributes: %{"exchange_name" => "Synthetic Exchange"}
             })

    for {name, rank} <- [{"200", 200}, {"12", "12"}, {"Boolean", true}, {"Exponent", "1e5"}],
        do: overwrite!(create_security!(name: name), attributes: %{@rank => rank})

    unranked = ["Word", "Boolean", "Exponent"]

    for {direction, names} <- [
          asc: ["12", "200" | unranked],
          desc: unranked ++ ["200", "12"]
        ] do
      sorted = Catalog.list_securities(sort: {:attr_market_cap_rank, direction})
      assert Enum.map(sorted, & &1.name) == names, inspect(direction)
    end
  end
end
