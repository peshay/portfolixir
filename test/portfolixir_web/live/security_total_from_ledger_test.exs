defmodule PortfolixirWeb.SecurityTotalFromLedgerTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import Portfolixir.Assertions, only: [assert_decimal: 3]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1, text: 2, texts: 2]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, delivery!: 6, put_quote!: 3]

  alias Portfolixir.Ledger

  @holdings "#detail-tab-panel-holdings"
  @no_cost_note "#{@holdings} [data-role='holdings-no-cost'] .data-note__text"

  # A dollar security held in the depots of one portfolio, each `{name,
  # how its ten units arrived}`, quoted at 110 USD unless `quote: false`.
  defp world!(depots, opts \\ []) do
    [{name, arrival} | others] = depots
    cash_currency = if arrival == :bought_in_euros, do: "EUR", else: "USD"
    security = create_security!(name: "Northwind Example Inc.", ticker: "NWX", currency: "USD")

    world = base_world(name: "Board Two", cash_currency: cash_currency, depot_name: name)
    book_ten!(arrival, world, security)

    for {name, arrival} <- others do
      depot = add_depot(world.portfolio, cash_name: "#{name} Cash", depot_name: name)
      book_ten!(arrival, Map.merge(world, depot), security)
    end

    if Keyword.get(opts, :quote, true), do: put_quote!(security, ~D[2026-06-01], "110")
    %{portfolio: world.portfolio, security: security}
  end

  # Bought in dollars at 100: a cost of 1,000 USD.
  defp book_ten!(:bought_in_dollars, world, security) do
    buy!(world, security, quantity: "10", price: "100", currency: "USD", date: ~D[2026-03-02])
  end

  # Bought in euros, with no dollar amount and no stored rate: no cost in
  # dollars can be derived for it.
  defp book_ten!(:bought_in_euros, world, security),
    do: buy!(world, security, quantity: "10", price: "80", date: ~D[2026-03-09])

  # Delivered in without a price, in the security's own currency: its cost
  # is known and is 0.
  defp book_ten!(:delivered_free, world, security) do
    delivery!(world, "inbound_delivery", security, "10", ~D[2026-03-09], currency_code: "USD")
  end

  defp tiles(view) do
    for tile <- ~w(holding value unrealised),
        do: text(view, "[data-role='overview-#{tile}'] dd")
  end

  defp total_row(view) do
    for cell <- ~w(value pnl pct),
        do: text(view, "#{@holdings} [data-role='holdings-total-#{cell}']")
  end

  # The depot and its result in the security's currency, per row.
  defp depot_results(view) do
    for row <- view |> document() |> Floki.find("#{@holdings} tbody tr:not(.bucket-override-row)") do
      [depot, _quantity, _average, _value, result | _] = Floki.find(row, "td")
      {text(depot), text(result)}
    end
  end

  # What the API's holdings rows of the security add up to.
  defp api_sum(rows, key) do
    for row <- rows, row[key] != nil, reduce: Decimal.new(0) do
      sum -> Decimal.add(sum, row[key])
    end
  end

  # User story (S40 S3, #1528, R-024; ADR-0033 for the depot row's dash;
  # board 02 option A):
  # As the operator reading a security held in several depots, some of which
  # have no cost in the security's currency,
  # I want the Overview and the Holdings tab to print the same unrealised
  # result and percent, the Ledger's total, and to name the depots it leaves
  # out,
  # so that two tabs of one page never answer two different things, a
  # partial figure never reads as the whole, and no figure sets dollars
  # against euros.
  #
  # Acceptance criteria:
  # - Both tabs print the result of the depots with a cost, over that cost;
  #   the value counts every depot. The API's rows add up to the same total.
  # - A depot without a cost has a dash for its result. The note under the
  #   Holdings table names it with the reason, and the Overview's tile says
  #   how many depots its figure counts; past three, three names and the
  #   rest counted (D-4).
  # - A priceless delivery in the security's own currency has a known cost
  #   of 0: every depot counts, and no note stands.
  # - No depot with a cost: the dash on both tabs, and the value stands.
  test "both tabs print the Ledger's total and name the depots without a cost", %{conn: conn} do
    half = [{"Depot Nord", :bought_in_dollars}, {"Depot Süd", :bought_in_euros}]

    for row <- [
          %{
            world: half,
            total: {"20", "2200", "100", "0.1"},
            tiles: [
              "20.0000 units 2 depots",
              "2,200.00 USD",
              "+100.00 +10.0% · 1 of 2 depots, without Depot Süd"
            ],
            tab: ["2,200.00 USD", "+100.00", "+10.0%"],
            depots: [{"Depot Nord", "+100.00"}, {"Depot Süd", "—"}],
            note:
              "1 position is missing from the unrealised result — no cost in USD can be derived for it: Depot Süd."
          },
          %{
            world: half,
            locale: "de",
            total: {"20", "2200", "100", "0.1"},
            tiles: [
              "20,0000 Stück 2 Depots",
              "2.200,00 USD",
              "+100,00 +10,0\u00A0% · 1 von 2 Depots, ohne Depot Süd"
            ],
            tab: ["2.200,00 USD", "+100,00", "+10,0\u00A0%"],
            depots: [{"Depot Nord", "+100,00"}, {"Depot Süd", "—"}],
            note:
              "1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand in USD herleitbar: Depot Süd."
          },
          %{
            world: [{"Depot Nord", :bought_in_dollars}, {"Depot Süd", :delivered_free}],
            total: {"20", "2200", "1200", "1.2"},
            tiles: [
              "20.0000 units 2 depots",
              "2,200.00 USD",
              "+1,200.00 +120.0% · against average cost"
            ],
            tab: ["2,200.00 USD", "+1,200.00", "+120.0%"],
            depots: [{"Depot Nord", "+100.00"}, {"Depot Süd", "+1,100.00"}],
            note: nil
          },
          %{
            world: [{"Depot Süd", :bought_in_euros}],
            total: {"10", "1100", nil, nil},
            tiles: [
              "10.0000 units Depot Süd",
              "1,100.00 USD",
              "— 0 of 1 depot, without Depot Süd"
            ],
            tab: ["1,100.00 USD", "—", "—"],
            depots: [{"Depot Süd", "—"}],
            note:
              "1 position is missing from the unrealised result — no cost in USD can be derived for it: Depot Süd."
          },
          %{
            world: for(letter <- ~w(A B C D E), do: {"Depot #{letter}", :bought_in_euros}),
            total: {"50", "5500", nil, nil},
            tiles: [
              "50.0000 units 5 depots",
              "5,500.00 USD",
              "— 0 of 5 depots, without Depot A, Depot B, Depot C and 2 more"
            ],
            tab: ["5,500.00 USD", "—", "—"],
            depots: for(letter <- ~w(A B C D E), do: {"Depot #{letter}", "—"}),
            note:
              "5 positions are missing from the unrealised result — no cost in USD can be derived for them: Depot A, Depot B, Depot C and 2 more."
          }
        ] do
      name = "#{length(row.world)} depots, #{List.last(row.tiles)}"
      %{portfolio: portfolio, security: security} = world!(row.world)
      path = "/securities/#{security.id}?locale=#{row[:locale] || "en"}"

      overview = open(conn, path)
      assert tiles(overview) == row.tiles, "#{name}: #{inspect(tiles(overview))}"

      tab = open(conn, path <> "&tab=holdings")
      assert total_row(tab) == row.tab, "#{name}: #{inspect(total_row(tab))}"
      results = Enum.sort(depot_results(tab))
      assert results == row.depots, "#{name}: #{inspect(results)}"
      notes = texts(tab, @no_cost_note)
      assert notes == List.wrap(row.note), "#{name}: #{inspect(notes)}"

      %{total: total} = Ledger.security_holdings(security.id)
      rows = api_data("/api/v1/portfolios/#{portfolio.id}/holdings", security_id: security.id)
      {quantity, value, result, percent} = row.total

      assert_decimal(total.quantity, quantity, name)
      assert_decimal(total.value, value, name)
      assert_decimal(api_sum(rows, "quantity"), quantity, name)
      assert_decimal(api_sum(rows, "market_value"), value, name)

      if result do
        assert_decimal(total.unrealized_pnl_abs, result, name)
        assert_decimal(total.unrealized_pnl_pct, percent, name)
        assert_decimal(api_sum(rows, "unrealized_pnl_abs"), result, name)
      else
        assert {total.unrealized_pnl_abs, total.unrealized_pnl_pct} == {nil, nil}, name
        assert Enum.all?(rows, &(&1["unrealized_pnl_abs"] == nil)), name
      end
    end
  end

  # S40 closing act (edge-case lens): the price is one per security, so a
  # total either has a value for every depot or for none; with none, there
  # is no partial total to name.
  #
  # Acceptance criteria:
  # - Three depots and no price at all: value and result read "—" with no
  #   depot count, and neither names a depot left out (Depot Nord has a cost
  #   and lacks only the price).
  # - The Holdings tab's note says why: no price is known for the security.
  test "three depots and no price: the dash, with no depot line", %{conn: conn} do
    %{security: security} =
      world!(
        [
          {"Depot Nord", :bought_in_dollars},
          {"Depot Süd", :bought_in_euros},
          {"Depot West", :bought_in_euros}
        ],
        quote: false
      )

    overview = open(conn, "/securities/#{security.id}")
    assert tiles(overview) == ["30.0000 units 3 depots", "—", "— against average cost"]

    tab = open(conn, "/securities/#{security.id}?tab=holdings")
    assert total_row(tab) == ["—", "—", "—"]
    refute has_element?(tab, @no_cost_note)

    assert text(tab, "#{@holdings} [data-role='holdings-unvalued']") =~
             "no price is known for this security"
  end
end
