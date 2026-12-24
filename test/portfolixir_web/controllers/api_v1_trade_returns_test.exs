defmodule PortfolixirWeb.ApiV1TradeReturnsTest do
  # #984 rescoped (Sprint 17 T1): the annualized return per closed
  # round-trip on both reads that serve closed trades, with its reason and
  # its rule in the payload (AGENTS.md metric rule). Risk-tier: the pins
  # below hold every field the two reads served before, value for value.
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, sell!: 3]

  alias Portfolixir.Fx

  defp get_json(conn, path, status \\ 200) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(status)
  end

  defp refused(conn, path, status), do: get_json(conn, path, status)["errors"]

  # 10 bought at 100 with 5 in fees, sold 545 days later at 150 with 5 in
  # fees: basis 1005, proceeds 1495, (1495 / 1005)^(365 / 545) - 1 =
  # 0.30470061616... -> 0.304701. A second security closes after 30 days.
  defp seed! do
    world = base_world(name: "Returns World", cash_name: "RW Cash", depot_name: "RW Depot")
    long = create_security!(name: "Longhold Industries", ticker: "LHI")
    short = create_security!(name: "Quickturn Retail", ticker: "QTR")

    buy!(world, long, quantity: "10", price: "100", fees: "5", date: ~D[2024-01-02])
    sell!(world, long, quantity: "10", price: "150", fees: "5", date: ~D[2025-06-30])

    buy!(world, short, quantity: "4", price: "50", date: ~D[2025-03-01])
    sell!(world, short, quantity: "4", price: "45", date: ~D[2025-03-31])

    %{long: long, short: short}
  end

  # realized_pnl_pct as the wire writes a Decimal: realized / basis, normalized.
  defp pct(realized, basis) do
    realized
    |> Decimal.new()
    |> Decimal.div(Decimal.new(basis))
    |> Decimal.normalize()
    |> Decimal.to_string(:normal)
  end

  @new_keys ["annualized_return", "annualized_return_reason"]

  # User story (#984 rescoped, Sprint 17 T1):
  # As the operating LLM agent,
  # I want the annualized return of every closed trade on the realized-gains
  # read, with its reason when it is absent and its rule in the payload,
  # so that I answer "was the trade worth it" with the operator's figure and
  # can say why a short trade has none.
  #
  # Acceptance criteria:
  # - Every trade row carries annualized_return (a decimal string, or null)
  #   and annualized_return_reason (null when the figure is present).
  # - A trade held under 365 days has null with holding_period_under_365_days.
  # - computation_basis.annualized_return states the rule.
  # - Every field a row served before is unchanged, value for value.
  test "GET /api/v1/realized_gains carries the annualized return per trade", %{conn: conn} do
    %{long: long, short: short} = seed!()

    %{"data" => data} = get_json(conn, "/api/v1/realized_gains")

    assert [newest, oldest] = data["trades"]

    # The rows as they were served before #984, field for field.
    assert Map.drop(newest, @new_keys) == %{
             "security_id" => long.id,
             "security_name" => "Longhold Industries",
             "open_date" => "2024-01-02",
             "close_date" => "2025-06-30",
             "quantity" => "10",
             "basis" => "1005",
             "proceeds" => "1495",
             "holding_period_days" => 545,
             "currency_code" => "EUR",
             "realized_pnl_abs" => "490",
             "realized_pnl_pct" => pct("490", "1005"),
             "realized_base" => "490",
             # The ADR-0015 amendment's note of 2026-10-31 (#1198): a EUR
             # round trip names the close-date path, its figures unchanged.
             "realized_base_source" => "close_date_rate"
           }

    assert Map.drop(oldest, @new_keys) == %{
             "security_id" => short.id,
             "security_name" => "Quickturn Retail",
             "open_date" => "2025-03-01",
             "close_date" => "2025-03-31",
             "quantity" => "4",
             "basis" => "200",
             "proceeds" => "180",
             "holding_period_days" => 30,
             "currency_code" => "EUR",
             "realized_pnl_abs" => "-20",
             "realized_pnl_pct" => "-0.1",
             "realized_base" => "-20",
             # The ADR-0015 amendment's note of 2026-10-31 (#1198): a EUR
             # round trip names the close-date path, its figures unchanged.
             "realized_base_source" => "close_date_rate"
           }

    assert newest["annualized_return"] == "0.304701"
    assert newest["annualized_return_reason"] == nil

    assert oldest["annualized_return"] == nil
    assert oldest["annualized_return_reason"] == "holding_period_under_365_days"

    basis = data["computation_basis"]
    assert basis["annualized_return"] =~ "XIRR"
    assert basis["annualized_return"] =~ "holding_period_under_365_days"
    assert basis["annualized_return"] =~ "own currency"

    # The figures and the basis keys the read carried before are unchanged.
    assert data["summary"] == %{
             "realized_total" => "470",
             "hit_rate" => "0.5",
             "average_holding_period_days" => 288,
             "trade_count" => 2
           }

    assert Map.take(basis, ~w(series window reference gaps)) == %{
             "series" =>
               "realized_pnl_abs per FIFO-matched closed trade (proceeds net of sell fees and taxes, minus consumed basis)",
             "window" => "full ledger history, grouped by each trade's close date",
             # #1317 (Sprint 22 R5): the reference and the gaps name both paths
             # of realized_base, changed deliberately; a trade read on its
             # settlement legs needs no close-date rate. "At or before" was
             # never true: the close-date path reads the rate stored on that
             # day only (Fx.convert_on/4).
             "reference" =>
               "close_date_rate: the EUR hub rate stored on each trade's close date, never a " <>
                 "neighbouring day's (D-1, issue #724); settlement_legs: no rate, the trade's " <>
                 "own stored settlement legs in the base currency, the cash its bookings moved " <>
                 "(realized_base_source, realized_base)",
             # #1198 (Sprint 21 α3): the second exclusion reason joins the gaps;
             # #1310 (Sprint 22 R5): the third.
             "gaps" =>
               "a sale read on the close_date_rate path with no rate stored on its close date " <>
                 "is excluded from the converted totals and named in excluded " <>
                 "(by_reason.no_rate); a sale read on the settlement_legs path needs no " <>
                 "close-date rate and is never excluded for one; a sale that closes a lot with " <>
                 "no settlement leg in its currency is excluded too, never summed " <>
                 "(by_reason.missing_settlement_leg, fees_and_taxes), and so is a sale whose " <>
                 "sell or lot is priced in a third currency (by_reason.third_currency), one that " <>
                 "closes a lot paid through an account in neither the security's currency nor " <>
                 "the sale's (by_reason.other_account_currency), and one that closes a lot of " <>
                 "zero amount without its leg (by_reason.zero_amount); no rate fixes the last three"
           }
  end

  # User story (#984 rescoped, Sprint 17 T1):
  # As the operating LLM agent,
  # I want the same figure on a security's trades read,
  # so that the per-security answer and the roll-up never disagree.
  #
  # Acceptance criteria:
  # - Every closed trade carries annualized_return and its reason, the same
  #   values the realized-gains read serves for the same round-trip.
  # - The payload carries computation_basis.annualized_return.
  # - Every field a closed trade served before is unchanged.
  test "GET /api/v1/securities/:id/trades carries the annualized return per closed trade",
       %{conn: conn} do
    %{long: long, short: short} = seed!()

    %{"data" => data} = get_json(conn, "/api/v1/securities/#{long.id}/trades")

    assert [closed] = data["closed_trades"]

    assert Map.drop(closed, @new_keys) == %{
             "open_date" => "2024-01-02",
             "close_date" => "2025-06-30",
             "quantity" => "10",
             "avg_buy_price" => "100",
             "avg_sell_price" => "150",
             "buy_fees" => "5",
             "buy_taxes" => "0",
             "sell_fees" => "5",
             "sell_taxes" => "0",
             "basis" => "1005",
             "proceeds" => "1495",
             "realized_pnl_abs" => "490",
             "realized_pnl_pct" => pct("490", "1005"),
             "holding_period_days" => 545,
             "currency_code" => "EUR",
             # #1198 (Sprint 21 α3): every available trade says so.
             "unavailable_reason" => nil,
             "lots_missing_leg" => []
           }

    assert closed["annualized_return"] == "0.304701"
    assert closed["annualized_return_reason"] == nil
    assert data["computation_basis"]["annualized_return"] =~ "XIRR"

    # The keys the read carried before are all still there, unchanged in kind.
    assert data["method"] == "fifo"
    assert data["open_lots"] == []
    assert data["orphan_sells"] == []
    assert data["basis"]["method"] == "fifo"

    %{"data" => short_data} = get_json(conn, "/api/v1/securities/#{short.id}/trades")
    assert [short_closed] = short_data["closed_trades"]
    assert short_closed["annualized_return"] == nil
    assert short_closed["annualized_return_reason"] == "holding_period_under_365_days"
  end

  # User story:
  # As a non-browser client (or the MCP companion),
  # I want to request the FIFO-matched trades for a security, also of a time,
  # so that I can show realised P&L and open exposure outside the UI.
  #
  # Acceptance criteria:
  # - GET /api/v1/securities/:id/trades returns the open lot, the closed trade
  #   and the orphan sells, decimal financial values as strings.
  # - from and to keep an open lot by its open date and a closed trade by its
  #   close date; a malformed day is refused by its name.
  # - An unknown and a non-numeric id are the normal 404.
  test "GET /api/v1/securities/:id/trades narrows the trades to a time", %{conn: conn} do
    world = base_world(name: "Trades Portfolio", currency: "USD")
    security = create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")

    for {book, quantity, price, date} <- [
          {&buy!/3, "10", "100", ~D[2026-01-10]},
          {&sell!/3, "4", "150", ~D[2026-04-10]}
        ],
        do: book.(world, security, quantity: quantity, price: price, date: date, currency: "USD")

    path = "/api/v1/securities/#{security.id}/trades"

    assert %{
             "method" => "fifo",
             "open_lots" => [%{"quantity" => "6"}],
             "closed_trades" => [
               %{"quantity" => "4", "realized_pnl_abs" => "200", "holding_period_days" => 90}
             ],
             "orphan_sells" => []
           } = get_json(conn, path)["data"]

    assert %{"open_lots" => [_], "closed_trades" => [], "orphan_sells" => []} =
             get_json(conn, path <> "?from=2026-01-01&to=2026-02-01")["data"]

    for {query, field} <- [{"from=not-a-date", "from"}, {"to=2026-13-99", "to"}],
        do: assert(refused(conn, "#{path}?#{query}", 422) == %{field => ["is invalid"]}, query)

    for id <- ["999999", "not-a-number"],
        do:
          assert(
            refused(conn, "/api/v1/securities/#{id}/trades", 404) == %{"detail" => "not found"},
            id
          )
  end

  # Acceptance criteria (closing act γ, money lens M2):
  # - The figure is solved over the trade's own currency on both reads: a
  #   USD trade in an EUR portfolio reads the same rate on the realized-gains
  #   read, whose rows also carry the EUR result, as on the trades read —
  #   never a rate over the converted amounts.
  test "both reads annualize a foreign-currency trade in its own currency", %{conn: conn} do
    world = base_world(name: "Dollar World", cash_name: "DW Cash", depot_name: "DW Depot")

    usd =
      add_depot(world.portfolio, cash_currency: "USD", cash_name: "DW USD", depot_name: "DW US")
      |> Map.put(:portfolio, world.portfolio)

    security = create_security!(name: "Synthetic Harbor Corp", ticker: "SHC", currency: "USD")

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2023-05-02],
          rate: "1.1",
          source: "manual"
        }
      ])

    # -251 USD on 2021-01-04, +399 USD on 2023-05-02 (848 days): the exact
    # XIRR is 0.22079882358261..., where the converted flows would read
    # 0.202907.
    trade = [currency: "USD"]
    buy!(usd, security, [quantity: "5", price: "50", fees: "1", date: ~D[2021-01-04]] ++ trade)
    sell!(usd, security, [quantity: "5", price: "80", fees: "1", date: ~D[2023-05-02]] ++ trade)

    %{"data" => realized} = get_json(conn, "/api/v1/realized_gains")
    assert [row] = realized["trades"]
    assert row["currency_code"] == "USD"
    assert row["annualized_return"] == "0.220799"

    %{"data" => trades} = get_json(conn, "/api/v1/securities/#{security.id}/trades")
    assert [closed] = trades["closed_trades"]
    assert closed["annualized_return"] == "0.220799"
  end
end
