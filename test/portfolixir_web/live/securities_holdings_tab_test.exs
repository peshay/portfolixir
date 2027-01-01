defmodule PortfolixirWeb.SecuritiesHoldingsTabTest do
  # The Holdings tab of a security: a row per depot, its total and the
  # buckets of each position. The total against the Ledger and the API is
  # security_total_from_ledger_test.exs, a position on no cost
  # zero_cost_basis_screens_test.exs. Every name and figure is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [form: 3, render_submit: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deliver_untraded!: 4,
      delivery!: 5,
      put_quote!: 3,
      put_rate!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Valuation

  @table "#detail-tab-panel-holdings table.detail-holdings-table"

  defp holdings(conn, security), do: open(conn, "/securities/#{security.id}?tab=holdings")

  # The depots' rows, each cell as it reads, without the bucket rows between.
  defp rows(view) do
    for row <- view |> document() |> Floki.find(@table <> " > tbody > tr:not([id])"),
        do: texts(row, "td")
  end

  defp total(view), do: texts(view, @table <> " > tfoot td")

  # User story (ADR-0033, #569; ADR-0024):
  # As a local portfolio maintainer,
  # I want each depot's row on a security's Holdings tab to state its value,
  # its result and how much of it is the price's and how much the currency's,
  # with the explanation behind the ⓘ,
  # so that price moves and FX effects are visibly separated where I read the
  # position.
  #
  # Acceptance criteria:
  # - 10 bought at 100.00 USD for 800.00 EUR, the close 110.00 USD, one euro
  #   1.00 USD: the result is +100.00 USD, +10.0%; the price return +100.00
  #   and the currency return +200.00 (1,000 × 1 - 800) make +300.00 EUR.
  # - The internal portfolio is no column.
  # - The labelled ⓘ says what the two returns are and what a dash means.
  test "a depot's row states value, result, price return and currency return", %{conn: conn} do
    world = base_world(name: "Currency Books", depot_name: "Harbour Depot")
    equity = create_security!(name: "Harborline Freight Inc", ticker: "HBLF", currency: "USD")

    cross_trade!(world, equity,
      quantity: "10",
      price: "100.00",
      settled: "800.00",
      gross: "800.00",
      date: ~D[2026-01-15]
    )

    put_quote!(equity, ~D[2026-08-07], "110.00")
    put_rate!("USD", ~D[2026-08-07], "1.00")
    view = holdings(conn, equity)

    assert texts(view, @table <> " > thead th") ==
             ["Depot", "Quantity", "Avg cost", "Current value", "Unrealised P&L", "%"] ++
               ["Price return", "Currency return", "Total (base)"]

    assert rows(view) == [
             ["Harbour Depot", "10.0000", "100.00 USD", "1,100.00 USD", "+100.00", "+10.0%"] ++
               ["+100.00", "+200.00", "+300.00 EUR"]
           ]

    assert total(view) == ["Total", "1,100.00 USD", "+100.00", "+10.0%", ""]

    info = "details.metric-tooltip--labelled[data-role='pnl-decomposition-info']"
    assert text(view, info <> " summary") == "ⓘ Price & currency return"

    assert text(view, info <> " p[role='tooltip']") ==
             "Price return — the change of the security's own price, converted at today's rate. " <>
               "Currency return — the effect of the exchange rate on the amount originally " <>
               "invested. Together they equal the position's total gain or loss in EUR. A dash " <>
               "marks a position whose decomposition cannot be derived from the recorded data."
  end

  # User story (#1316; ADR-0010's amendment of 2026-06-10; Sprint 22 plan
  # D-6, board 02 ①):
  # As a local portfolio maintainer,
  # I want the Holdings tab to value a position without a quote at its last
  # own trade price, and to say so,
  # so that its rows add up to its total and agree with the portfolio total
  # that already counts the position that way.
  #
  # Acceptance criteria:
  # - Each row's value is quantity × the last own trade price, 19.20, with
  #   "at trade price" beneath it, also in the depot that paid 18.00.
  # - The total is the sum of the rows, and so is its result; the value is the
  #   portfolio valuation's own.
  test "a position without a quote is valued at its last trade price and named so",
       %{conn: conn} do
    world = base_world(name: "Helios World", depot_name: "Depot Nord")
    south = add_depot(world.portfolio, depot_name: "Depot Süd", cash_name: "South")
    helios = create_security!(name: "Helios Example SE", ticker: "HLX")
    buy!(world, helios, quantity: "15", price: "18.00", date: ~D[2025-01-10])
    buy!(Map.merge(world, south), helios, quantity: "5", price: "19.20", date: ~D[2025-03-14])

    view = holdings(conn, helios)

    assert rows(view) == [
             ["Depot Nord", "15.0000", "18.00 EUR", "288.00 EUR at trade price", "+18.00"] ++
               ["+6.7%", "+18.00", "0.00", "+18.00 EUR"],
             ["Depot Süd", "5.0000", "19.20 EUR", "96.00 EUR at trade price", "0.00"] ++
               ["0.0%", "0.00", "0.00", "0.00 EUR"]
           ]

    assert ["Total", "384.00 EUR", "+18.00" | _rest] = total(view)

    assert Decimal.equal?(Valuation.for_portfolio(world.portfolio.id).total_value, "384.00")
  end

  # User story (#1316, board 02 ① 1b; UX-DR25):
  # As a local portfolio maintainer,
  # I want a position with no price at all (no quote, no own trade) to read
  # "no price known" and to be named beneath the total that leaves it out,
  # so that a missing figure never reads as a value of nothing.
  #
  # Acceptance criteria:
  # - Value, result and returns are dashes, in the row and in the total; the
  #   value's cell adds "no price known".
  # - A note under the table names the depot and the units left out.
  test "a position with no price reads no price and is named beside the total",
       %{conn: conn} do
    world = base_world(name: "Dark World", depot_name: "Demo Depot")
    dark = create_security!(name: "Placeholder Bond", ticker: "PLB")
    deliver_untraded!(world, dark, "5", date: ~D[2025-02-01])

    view = holdings(conn, dark)

    assert rows(view) == [
             ["Demo Depot", "5.0000", "0.00 EUR", "— no price known", "—", "—", "—", "—", "—"]
           ]

    assert total(view) == ["Total", "—", "—", "—", ""]

    assert text(view, "[data-role='holdings-unvalued'] .data-note__text") ==
             "1 position is missing from the total — no price is known for this security " <>
               "(no quote and no own trade): Demo Depot (5 units)."
  end

  # User story (#570):
  # As a local portfolio maintainer,
  # I want a negative holding in a depot visibly marked on the security's
  # Holdings tab instead of blending in,
  # so that import debris from an unmodeled corporate action is recognisable
  # right where I inspect the position.
  #
  # Acceptance criteria:
  # - The row of a depot with a negative derived quantity carries a marker in
  #   words beside the depot's name (no colour-only signal, UX-DR7).
  test "a negative quantity in a depot is marked in words", %{conn: conn} do
    world = base_world(depot_name: "Main Depot")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM")
    delivery!(world, "outbound_delivery", doomed, "500", ~D[2026-02-02])

    view = holdings(conn, doomed)

    assert text(view, @table <> " > tbody [data-role='negative-holding']") == "negative quantity"
    assert [["Main Depot negative quantity", "−500.0000" | _figures]] = rows(view)
  end

  # User story (Sprint 20 β B3, board ux-design-2026-10-07/02-money-findings,
  # found while drawing 11; #1060's alignment carried to the Holdings tab):
  # As a local portfolio maintainer reading a security's Holdings tab,
  # I want its "%" column in the form the Trades tab uses, coloured by the
  # percent it shows,
  # so that a percent never wraps onto two lines, and one that reads zero is
  # not printed in the gain colour of the amount beside it.
  #
  # Acceptance criteria (a row each):
  # - One decimal, the sign and the percent sign glued on: "+18,7%".
  # - A gain of 4.00 EUR on 100,000.00 is "+4.00" beside "0.0%", unsigned and
  #   flat.
  test "the percent has the Trades tab's form and its own colour", %{conn: conn} do
    world = base_world(name: "Percent Books")

    for {conn, name, {quantity, price}, close, shown, colour} <- [
          {german(conn), "Kestrel Robotik SE", {"40", "52.10"}, "61.85",
           ["+390,00", "+18,7\u00A0%"], "is-positive"},
          {conn, "Hairline Gain plc", {"1000", "100"}, "100.004", ["+4.00", "0.0%"], "is-flat"}
        ] do
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: quantity, price: price, date: ~D[2024-03-14])
      put_quote!(security, ~D[2026-10-01], close)
      view = holdings(conn, security)

      assert [row] = rows(view)
      assert Enum.slice(row, 4, 2) == shown, name

      assert classes(view, @table <> " > tbody > tr:not([id]) > td:nth-child(6)") ==
               ["num", colour],
             name
    end
  end

  # User story (#446):
  # As a local portfolio maintainer,
  # I want to override the buckets of one position, also with none on
  # purpose, and to see what inheriting from the depot applies,
  # so that a single holding can be scoped precisely.
  #
  # Acceptance criteria (a row each, in turn on one position):
  # - Chosen buckets, deliberately none and inherited are three states: each
  #   is stored as its own and named in the row's line.
  # - "Inherit from depot" names the depot's default buckets.
  test "a position's buckets are its own, none on purpose, or the depot's", %{conn: conn} do
    %{security: security, depot: depot} = position!()
    core = bucket!("Core")
    income = bucket!("Income")
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [income.id])

    view = holdings(conn, security)
    row = "#position-buckets-#{depot.id}"

    assert texts(view, row <> " [role='radiogroup'] label") ==
             ["Inherit from depot (#{income.name})", "No buckets (excluded)"] ++
               ["Choose specific buckets"]

    for {choice, stored, named} <- [
          {%{"mode" => "explicit", "bucket_ids" => ["#{core.id}"]}, {:explicit, [core.id]},
           "specific buckets"},
          {%{"mode" => "empty"}, :explicit_empty, "no buckets (excluded)"},
          {%{"mode" => "inherit"}, :inherit, "inherited from depot"}
        ] do
      view |> form(row <> " form", choice) |> render_submit()

      assert Buckets.position_override(depot.id, security.id) == stored, named
      assert text(view, row <> " [data-role='override-state']") == named
    end
  end

  # User story (#446):
  # As a local portfolio maintainer,
  # I want a bucket that was deleted while its form was open refused in
  # words,
  # so that a concurrent delete is a sentence, not a crash.
  test "a bucket deleted meanwhile is refused and nothing is stored", %{conn: conn} do
    %{security: security, depot: depot} = position!()
    core = bucket!("Core")
    view = holdings(conn, security)
    {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), core)

    refused =
      view
      |> form("#position-buckets-#{depot.id} form", %{
        "mode" => "explicit",
        "bucket_ids" => ["#{core.id}"]
      })
      |> render_submit()

    assert refused =~ "That bucket no longer exists"
    assert Buckets.position_override(depot.id, security.id) == :inherit
  end

  # Ten units of one security in one depot.
  defp position! do
    world = base_world(name: "Bucket Books")
    security = create_security!(name: "Acme Example AG", ticker: "ACM")
    buy!(world, security, quantity: "10", price: "100.00", date: ~D[2026-01-10])
    Map.put(world, :security, security)
  end
end
