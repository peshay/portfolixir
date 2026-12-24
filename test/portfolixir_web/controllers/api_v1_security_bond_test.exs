defmodule PortfolixirWeb.ApiV1SecurityBondTest do
  # #330 (ADR-0052): a bond's master data set and read over the securities
  # routes, and the bond reading on the detail read — the API half of the
  # Overview's bond strip. The MCP tools are portfolixir.securities.create,
  # .update and .get. Every name, ISIN, figure and date is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 3]

  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios.Bonds

  defp create_bond!(name, isin) do
    :post
    |> api_request("/api/v1/securities", %{
      "security" => %{
        "name" => name,
        "isin" => isin,
        "currency_code" => "EUR",
        "asset_class" => "government_bond",
        "coupon_rate" => "2.5",
        "coupon_frequency" => "annual",
        "maturity_date" => "2031-06-15",
        "issue_date" => "2021-06-15",
        "face_value" => "1000",
        "face_value_currency_code" => "EUR"
      }
    })
    |> json_response(201)
    |> Map.fetch!("data")
  end

  # User story (#330, ADR-0052 §1; ADR-0003, amended 2026-11-01):
  # As the operator's agent recording a bond from a statement,
  # I want to set its coupon, payment frequency, maturity, issue date and
  # denomination through the securities API and read them back,
  # so that the master data I enter is the master data the screen shows.
  #
  # Acceptance criteria:
  # - POST takes a security of the class government_bond, and POST and PATCH
  #   /api/v1/securities take the six fields and answer them with decimals as
  #   strings and dates as ISO dates.
  # - A PATCH with null clears a field; an impossible value and a coupon sent
  #   as a JSON number are a 422 naming the field, and nothing is written.
  test "sets, reads, clears and refuses a bond's master data" do
    created = create_bond!("Musterland Anleihe 2031", "XSAPIBND0318")

    assert %{
             "asset_class" => "government_bond",
             "isin" => "XSAPIBND0318",
             "coupon_rate" => "2.5",
             "coupon_frequency" => "annual",
             "maturity_date" => "2031-06-15",
             "issue_date" => "2021-06-15",
             "face_value" => "1000",
             "face_value_currency_code" => "EUR"
           } = created

    path = "/api/v1/securities/#{created["id"]}"

    patched =
      :patch
      |> api_request(path, %{
        "security" => %{"issue_date" => nil, "coupon_frequency" => "semi_annual"}
      })
      |> json_response(200)

    assert %{"issue_date" => nil, "coupon_frequency" => "semi_annual"} = patched["data"]
    stored = api_data(path)
    assert %{"coupon_rate" => "2.5", "issue_date" => nil} = stored

    for {refused, attrs, errors} <- [
          {"out of range", %{"coupon_rate" => "250", "coupon_frequency" => "monthly"},
           %{
             "coupon_rate" => ["must be less than or equal to 100"],
             "coupon_frequency" => ["is invalid"]
           }},
          {"a JSON number", %{"coupon_rate" => 3.5},
           %{"coupon_rate" => ["must be a decimal string"]}}
        ] do
      answer = :patch |> api_request(path, %{"security" => attrs}) |> json_response(422)
      assert {refused, answer} == {refused, %{"errors" => errors}}
    end

    assert api_data(path) == stored
  end

  # User story (#330, ADR-0052 §2 to §4):
  # As the operator's agent reading a bond,
  # I want the detail read to carry the nominal held, the remaining term,
  # the current yield and the linear yield to maturity, each with its
  # computation basis, and the two-scales finding,
  # so that I read the figures the Overview shows, with how they were made,
  # and never report a current yield of 254 % from a price per unit of 0.984.
  #
  # Acceptance criteria:
  # - A bond held at 100 units and quoted 97.25 carries nominal_held 10000
  #   EUR, the remaining term in days, current_yield 0.025707 with its price
  #   and source, and the linear yield to maturity; decimals are strings.
  # - Every metric carries computation_basis with input_series, window,
  #   reference, gaps and assumptions.
  # - Over an own trade price on the unit scale both yields are null with
  #   price_on_unit_scale true and the price they refused, gaps naming the
  #   rule; a computed yield carries price_on_unit_scale false.
  # - two_scales is null for the hundredth reading and names a bond bought at
  #   0.984 per unit and quoted 97.25.
  # - A non-bond has bond: null, and so has every row of the listing.
  test "the detail read carries the bond reading, on both price scales" do
    world = base_world()
    %{"id" => id} = create_bond!("Musterland Anleihe 2031", "XSAPIBND0318")
    buy!(world, id, quantity: "100", price: "98.50", date: ~D[2026-03-12])
    put_quote!(id, ~D[2026-09-30], "97.25")

    bond = api_data("/api/v1/securities/#{id}")["bond"]
    # The term and the yield to maturity move with the day.
    reading = id |> Catalog.get_security() |> Bonds.reading()

    assert bond["as_of"] == Date.to_iso8601(reading.as_of)
    assert bond["quantity"] == "100"
    assert %{"amount" => "10000", "currency_code" => "EUR"} = bond["nominal_held"]
    assert %{"matured" => false} = bond["remaining_term"]
    assert bond["remaining_term"]["days"] == reading.remaining_term.days

    assert %{
             "value" => "0.025707",
             "price" => %{"value" => "97.25", "source" => "quote", "date" => "2026-09-30"},
             "missing" => [],
             "price_on_unit_scale" => false
           } = bond["current_yield"]

    assert bond["yield_to_maturity"]["value"] ==
             reading.yield_to_maturity.value |> Decimal.normalize() |> Decimal.to_string(:normal)

    for metric <- ~w(nominal_held remaining_term current_yield yield_to_maturity),
        key <- ~w(input_series window reference gaps assumptions) do
      basis = bond[metric]["computation_basis"][key]
      assert is_binary(basis) and basis != "", "#{metric}.computation_basis.#{key}"
    end

    assert bond["two_scales"] == nil

    # Booked at its face amount, before a quote is stored.
    %{"id" => face_id} = create_bond!("Musterland Anleihe 2033", "XSAPIBND0334")
    buy!(world, face_id, quantity: "10000", price: "0.984", date: ~D[2026-03-12])
    unquoted = api_data("/api/v1/securities/#{face_id}")["bond"]

    for metric <- ~w(current_yield yield_to_maturity) do
      assert %{
               "value" => nil,
               "price_on_unit_scale" => true,
               "insufficient_data" => false,
               "matured" => false,
               "missing" => [],
               "price" => %{"value" => "0.984", "source" => "trade"},
               "computation_basis" => %{"gaps" => gaps}
             } = unquoted[metric]

      assert gaps =~ "price_on_unit_scale"
    end

    # And quoted in percent of its face amount since.
    put_quote!(face_id, ~D[2026-09-30], "97.25")
    face = api_data("/api/v1/securities/#{face_id}")["bond"]
    assert face["nominal_held"]["amount"] == "1000000"

    assert %{
             "direction" => "forward",
             "latest_quote" => %{"close" => "97.25", "date" => "2026-09-30"},
             "unit_scale_bookings" => 1,
             "last_unit_scale_booking" => %{"price" => "0.984", "date" => "2026-03-12"},
             "rule" => rule
           } = face["two_scales"]

    assert rule =~ "between 20 and 500 times a booked price per unit"

    etf = create_security!(name: "Examplia World ETF", ticker: nil)
    assert %{"bond" => nil} = api_data("/api/v1/securities/#{etf.id}")

    rows = api_data("/api/v1/securities?projection=full")
    assert length(rows) == 3
    assert Enum.all?(rows, &(&1["bond"] == nil))
  end
end
