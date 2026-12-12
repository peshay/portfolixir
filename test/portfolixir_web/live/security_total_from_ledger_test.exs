defmodule PortfolixirWeb.SecurityTotalFromLedgerTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Ledger

  @holdings "#detail-tab-panel-holdings"

  # Board 02's world (Sprint 40, R-024): a dollar security held in two
  # depots, quoted at 110 USD. Depot Nord bought 10 in dollars at 100;
  # Depot Süd's 10 arrive by `sued_booking`.
  defp board_world(sued_booking) do
    world =
      base_world(
        name: "Board Two",
        cash_currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Depot Nord"
      )

    sued =
      Map.merge(
        world,
        add_depot(world.portfolio, cash_name: "Euro Cash", depot_name: "Depot Süd")
      )

    security = create_security!(name: "Northwind Example Inc.", ticker: "NWX", currency: "USD")

    buy!(world, security, quantity: "10", price: "100", currency: "USD", date: ~D[2026-03-02])
    sued_booking.(sued, security)
    put_quote!(security, ~D[2026-06-01], "110")

    %{world: world, security: security}
  end

  # Bought in euros, with no dollar amount and no stored rate: no cost in
  # dollars can be derived for it.
  defp euro_buy_without_amount(world, security) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-03-09],
        quantity: "10",
        price: "80",
        currency_code: "EUR"
      })
  end

  # Delivered in without a price, in the security's own currency: its cost
  # is known and is 0.
  defp priceless_delivery_in_dollars(world, security) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: ~D[2026-03-09],
        quantity: "10",
        currency_code: "USD"
      })
  end

  defp text(view, selector),
    do: view |> element(selector) |> render() |> Floki.parse_fragment!() |> Floki.text()

  defp squish(text), do: text |> String.split() |> Enum.join(" ")

  # The first decimal a cell prints ("2,200.00 USD" → 2200.00).
  defp figure(text) do
    [number | _] = Regex.run(~r/[+-]?[\d,]+\.\d+/, text)
    number |> String.replace(",", "") |> Decimal.new()
  end

  defp overview(conn, security) do
    {:ok, view, _html} = live(conn, "/securities/#{security.id}")

    %{
      quantity: text(view, ~s([data-role="overview-holding"] dd)),
      value: text(view, ~s([data-role="overview-value"] dd)),
      unrealised: text(view, ~s([data-role="overview-unrealised"] dd))
    }
  end

  defp holdings(conn, security) do
    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=holdings")

    %{
      value: text(view, ~s(#{@holdings} [data-role="holdings-total-value"])),
      unrealised: text(view, ~s(#{@holdings} [data-role="holdings-total-pnl"])),
      percent: text(view, ~s(#{@holdings} [data-role="holdings-total-pct"])),
      no_cost_note:
        if(has_element?(view, ~s(#{@holdings} [data-role="holdings-no-cost"])),
          do: text(view, ~s(#{@holdings} [data-role="holdings-no-cost"]))
        ),
      view: view
    }
  end

  defp api_rows(conn, world, security) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get("/api/v1/portfolios/#{world.portfolio.id}/holdings?security_id=#{security.id}")
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp api_sum(rows, key) do
    rows
    |> Enum.map(&Map.fetch!(&1, key))
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&Decimal.new/1)
    |> Enum.reduce(Decimal.new(0), &Decimal.add/2)
  end

  defp equal_at_two?(printed, %Decimal{} = ledger),
    do: Decimal.equal?(printed, Decimal.round(ledger, 2))

  # User story (S40 S3, #1528, R-024; board 02 option A):
  # As the operator reading a security held in two depots, one of which has
  # no cost in the security's currency,
  # I want the Overview and the „Bestände“ tab to print the same unrealised
  # result and percent, the Ledger's total, and to name the depot it leaves
  # out,
  # so that two tabs of one page never answer two different things, and a
  # partial figure never reads as the whole.
  #
  # Acceptance criteria:
  # - Both tabs print +100.00 and +10.0%: the result of the depot with a
  #   cost, over its cost; the value counts both depots (2,200.00).
  # - A note under the „Bestände“ table names Depot Süd, with the reason.
  # - The Overview's tile says „1 of 2 depots, without Depot Süd“.
  # - Each printed figure equals the Ledger's total, and the API's holdings
  #   rows for the same security add up to it (read on the same day, today,
  #   at the stored quote of 110 USD).
  test "board 02: both tabs print the Ledger's total and name the depot without a cost",
       %{conn: conn} do
    %{world: world, security: security} = board_world(&euro_buy_without_amount/2)
    %{total: total} = Ledger.security_holdings(security.id)

    over = overview(conn, security)
    tab = holdings(conn, security)

    assert over.unrealised =~ "+100.00"
    assert over.unrealised =~ "+10.0%"
    assert squish(over.unrealised) =~ "1 of 2 depots, without Depot Süd"
    assert tab.unrealised =~ "+100.00"
    assert tab.percent =~ "+10.0%"

    assert squish(tab.no_cost_note) =~
             "1 position is missing from the unrealised result — no cost in USD can be derived for it: Depot Süd."

    # The same figure, the Ledger's, on both tabs.
    assert equal_at_two?(figure(over.unrealised), total.unrealized_pnl_abs)
    assert equal_at_two?(figure(tab.unrealised), total.unrealized_pnl_abs)
    assert equal_at_two?(figure(over.value), total.value)
    assert equal_at_two?(figure(tab.value), total.value)
    assert Decimal.equal?(figure(over.quantity), total.quantity)
    assert Decimal.equal?(Decimal.new("0.1"), total.unrealized_pnl_pct)

    # The API's rows for the security add up to the Ledger's total.
    rows = api_rows(conn, world, security)
    assert Decimal.equal?(api_sum(rows, "market_value"), total.value)
    assert Decimal.equal?(api_sum(rows, "unrealized_pnl_abs"), total.unrealized_pnl_abs)
    assert Decimal.equal?(api_sum(rows, "quantity"), total.quantity)
  end

  # Acceptance criteria (board 02 A's strings, the German UI):
  # - The tile reads „+10,0 % · 1 von 2 Depots, ohne Depot Süd“ and the note
  #   „1 Position fehlt im unrealisierten Ergebnis — für sie ist kein
  #   Einstand in USD herleitbar: Depot Süd.“
  test "board 02 in German: the tile's sub-line and the note", %{conn: conn} do
    %{security: security} = board_world(&euro_buy_without_amount/2)

    {:ok, over, _html} = live(conn, "/securities/#{security.id}?locale=de")
    tile = squish(text(over, ~s([data-role="overview-unrealised"] dd)))
    assert tile =~ "+100,00"
    assert tile =~ "+10,0% · 1 von 2 Depots, ohne Depot Süd"

    {:ok, tab, _html} = live(conn, "/securities/#{security.id}?tab=holdings&locale=de")

    assert squish(text(tab, ~s(#{@holdings} [data-role="holdings-no-cost"]))) =~
             "1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand in USD herleitbar: Depot Süd."
  end

  # Acceptance criteria (the control, R-024's verification basis):
  # - A priceless delivery in the security's own currency has a known cost
  #   of 0: both tabs print +1,200.00 and +120.0% and no note.
  test "the control: a priceless delivery in the security's currency keeps its figures",
       %{conn: conn} do
    %{world: world, security: security} = board_world(&priceless_delivery_in_dollars/2)
    %{total: total} = Ledger.security_holdings(security.id)

    over = overview(conn, security)
    tab = holdings(conn, security)

    assert over.unrealised =~ "+1,200.00"
    assert over.unrealised =~ "+120.0%"
    assert over.unrealised =~ "against average cost"
    assert tab.unrealised =~ "+1,200.00"
    assert tab.percent =~ "+120.0%"
    assert tab.no_cost_note == nil

    assert equal_at_two?(figure(over.unrealised), total.unrealized_pnl_abs)
    assert equal_at_two?(figure(tab.unrealised), total.unrealized_pnl_abs)

    rows = api_rows(conn, world, security)
    assert Decimal.equal?(api_sum(rows, "unrealized_pnl_abs"), total.unrealized_pnl_abs)
  end

  # Acceptance criteria:
  # - A security no depot of which has a cost prints the dash on both tabs,
  #   with the note naming the depot and the tile's „0 of 1 depot“.
  test "no depot with a cost: the dash, with the note", %{conn: conn} do
    world = base_world(name: "Euro Only", depot_name: "Depot Süd")
    security = create_security!(name: "Southwind Example Inc.", ticker: "SWX", currency: "USD")
    euro_buy_without_amount(world, security)
    put_quote!(security, ~D[2026-06-01], "110")

    over = overview(conn, security)
    tab = holdings(conn, security)

    assert over.unrealised =~ "—"
    refute over.unrealised =~ ~r/\d+\.\d\d/
    assert squish(over.unrealised) =~ "0 of 1 depot, without Depot Süd"
    assert squish(tab.unrealised) == "—"
    assert squish(tab.no_cost_note) =~ "1 position is missing from the unrealised result"
    assert tab.no_cost_note =~ "Depot Süd"

    # The value stands: 10 × 110.
    assert over.value =~ "1,100.00"
    assert tab.value =~ "1,100.00"
  end

  # S40 closing act (edge-case lens): the price is one per security, so a
  # total either has a value for every depot or for none; with none, there
  # is no partial total to name.
  #
  # Acceptance criteria:
  # - Three depots and no price at all: „Wert“ and „Unrealisiert“ read „—“
  #   with no „0 of 3 depots“ line, and neither names a depot left out
  #   (Depot Nord has a cost and lacks only the price).
  # - The „Bestände“ tab's note says why: no price is known for the
  #   security.
  test "three depots and no price: the dash, with no depot line", %{conn: conn} do
    world =
      base_world(
        name: "Three",
        cash_currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Depot Nord"
      )

    security = create_security!(name: "Northwind Example Inc.", ticker: "NWX", currency: "USD")
    buy!(world, security, quantity: "10", price: "100", currency: "USD", date: ~D[2026-03-02])

    for name <- ["Depot Süd", "Depot West"] do
      depot =
        Map.merge(world, add_depot(world.portfolio, cash_name: name <> " Cash", depot_name: name))

      euro_buy_without_amount(depot, security)
    end

    over = overview(conn, security)

    for tile <- [over.value, over.unrealised] do
      assert tile =~ "—"
      refute tile =~ ~r/\d+\.\d\d/
      refute tile =~ "of 3 depots"
      refute tile =~ "Depot Nord"
    end

    tab = holdings(conn, security)

    assert squish(text(tab.view, ~s(#{@holdings} [data-role="holdings-unvalued"]))) =~
             "no price is known for this security"
  end

  # Acceptance criteria (D-4, „decides without asking“): more than three
  # depots left out read as three names and „and n more“.
  test "more than three depots without a cost: three names and the rest counted",
       %{conn: conn} do
    world = base_world(name: "Many", depot_name: "Depot A")
    security = create_security!(name: "Eastwind Example Inc.", ticker: "EWX", currency: "USD")
    euro_buy_without_amount(world, security)

    for name <- ["Depot B", "Depot C", "Depot D", "Depot E"] do
      depot =
        Map.merge(world, add_depot(world.portfolio, cash_name: name <> " Cash", depot_name: name))

      euro_buy_without_amount(depot, security)
    end

    put_quote!(security, ~D[2026-06-01], "110")

    tab = holdings(conn, security)
    over = overview(conn, security)

    assert squish(tab.no_cost_note) =~
             "5 positions are missing from the unrealised result — no cost in USD can be derived for them: Depot A, Depot B, Depot C and 2 more."

    assert squish(over.unrealised) =~
             "0 of 5 depots, without Depot A, Depot B, Depot C and 2 more"
  end
end
