defmodule PortfolixirWeb.ApiV1SecuritiesRankTest do
  # The market cap rank over the API: what a write of it answers and the
  # list sorted by it. Which values are typed how is
  # whole_number_attributes_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 2, api_request: 3]

  alias Portfolixir.Catalog

  # User story (security review 2026-10-12, H37):
  # As the operator's agent writing and sorting by market cap rank,
  # I want a rank that is no whole number refused under its field, and the
  # sort to answer 200 whatever is stored,
  # so that one value never disables a documented sort.
  #
  # Acceptance criteria:
  # - The write answers 422 with the reason under attributes and stores
  #   nothing.
  # - The list comes in the rank's order both ways, by number; a rank stored
  #   as a word before the rule stands where the ones without a rank do.
  test "a rank is a whole number or refused, and the sort by it always answers" do
    refused =
      api_request(:post, "/api/v1/securities", %{
        security: %{
          name: "Refused Coin",
          currency_code: "EUR",
          attributes: %{market_cap_rank: "n/a"}
        }
      })

    assert json_response(refused, 422)["errors"] ==
             %{"attributes" => ["market_cap_rank must be a whole number"]}

    assert Catalog.list_securities() == []

    for {name, rank} <- [{"200", 200}, {"12", 12}, {"Word", "unranked"}],
        do: overwrite!(create_security!(name: name), attributes: %{"market_cap_rank" => rank})

    for {direction, names} <- [{"asc", ["12", "200", "Word"]}, {"desc", ["Word", "200", "12"]}] do
      rows =
        api_data("/api/v1/securities", %{sort: "attr_market_cap_rank", direction: direction})

      assert Enum.map(rows, & &1["name"]) == names, direction
    end
  end
end
