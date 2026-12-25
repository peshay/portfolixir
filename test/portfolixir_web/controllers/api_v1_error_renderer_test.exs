defmodule PortfolixirWeb.ApiV1ErrorRendererTest do
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Changeset
  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Tax
  alias PortfolixirWeb.Api.V1.JSON

  # User story (security review 2026-10-12, H30):
  # As the agent writing through the API or the companion,
  # I want a malformed value answered with a 422 that names the field,
  # so that I can correct my request instead of meeting a bare 500.
  #
  # Acceptance criteria:
  # - Every error a changeset can carry is rendered as text: the cast error of
  #   a list or of a closed set, whose opts hold no text; a message that names
  #   atoms; one whose placeholder has no value, which stays as written.
  test "every changeset error renders as text" do
    types = %{
      rates: {:array, :decimal},
      kind: Ecto.ParameterizedType.init(Ecto.Enum, values: [:alpha, :beta]),
      tags: {:array, :string},
      level: :integer
    }

    changeset =
      {%{}, types}
      |> cast(%{"rates" => ["abc"], "kind" => "gamma", "level" => "7"}, Map.keys(types))
      |> add_error(:tags, "must be one of %{allowed}", allowed: [:alpha, :beta], shape: {:a, :b})
      |> add_error(:level, "is %{missing} here", other: %{"a" => 1})

    # Ecto hands the renderer the type itself, a tuple no string can hold.
    assert {"is invalid", opts} = changeset.errors[:rates]
    assert opts[:type] == {:array, :decimal}

    assert JSON.errors(changeset) == %{
             rates: ["is invalid"],
             kind: ["is invalid"],
             tags: ["must be one of alpha, beta"],
             level: ["is %{missing} here"]
           }
  end

  # Acceptance criteria:
  # - Church tax rates that are no list, a null or a list with an element that
  #   is no decimal, a null or a blank answer 422 on the field, for a year
  #   without parameters and for one that has them.
  # - A blank jurisdiction answers 422, and the year's stored rates stay.
  # - A list of decimal strings is stored and answered.
  test "malformed church tax rates are a 422 on their field, and the stored ones stay" do
    rates = ["0.08", "0.09"]
    stored = put_parameters(%{"church_tax_rates" => rates})
    assert %{"data" => %{"church_tax_rates" => ^rates}} = json_response(stored, 200)

    for year <- [2032, 2031],
        malformed <- [["8%"], ["0,08"], "not-a-list", [nil], nil, "", " ", [""], ["", "0.08"]] do
      refused = put_parameters(%{"tax_year" => year, "church_tax_rates" => malformed})
      assert {year, malformed, refused.status} == {year, malformed, 422}
      assert %{"errors" => errors} = json_response(refused, 422)
      assert {malformed, Map.keys(errors)} == {malformed, ["church_tax_rates"]}
    end

    for blank <- ["", " "] do
      assert %{"jurisdiction" => blank} |> put_parameters() |> json_response(422) ==
               %{"errors" => %{"jurisdiction" => ["can't be blank"]}}
    end

    assert {:ok, %{church_tax_rates: kept}} = Tax.fetch_parameters("DE", 2031)
    assert Enum.map(kept, &Decimal.to_string/1) == rates
  end

  defp put_parameters(attrs) do
    parameters = %{
      "jurisdiction" => "DE",
      "tax_year" => 2031,
      "capital_gains_tax_rate" => "0.25",
      "solidarity_surcharge_rate" => "0.055",
      "saver_allowance_single" => "1000.00",
      "saver_allowance_joint" => "2000.00"
    }

    api_request(:put, "/api/v1/tax/parameters", %{"parameters" => Map.merge(parameters, attrs)})
  end
end
