defmodule PortfolixirWeb.SecuritiesPnlDecompositionTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Fx
  alias Portfolixir.Ledger

  # Synthetic ADR-0033 fixture figures only.

  defp usd_world do
    world = base_world(name: "LV Decomp", cash_name: "LV Cash", depot_name: "LV Depot")
    security = create_security!(name: "LV US Equity", ticker: "LUS", currency: "USD")
    Map.put(world, :security, security)
  end

  defp settled_buy!(w) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: w.security.id,
        type: "buy",
        date: ~D[2026-01-15],
        quantity: "10",
        price: "100.00",
        currency_code: "USD",
        security_amount: "1000.00",
        settlement_amount: "800.00",
        settlement_fx_rate: "0.80",
        # The cash settled in EUR (E25 S6, F71).
        gross_amount: "800.00"
      })
  end

  defp seed_current_rate!(rate) do
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-07-31],
          rate: rate,
          source: "manual"
        }
      ])
  end

  # User story (ADR-0033, issue #569):
  # As a maintainer on the security detail holdings tab,
  # I want each depot row to show the price return and the currency return
  # next to the total, with the committed explanation behind the info
  # tooltip,
  # so that price moves and FX effects are visibly separated where I read
  # the position.
  #
  # Acceptance criteria:
  # - With current rate 1 EUR = 1.00 USD: price return +100.00, currency
  #   return +200.00 (1,000 x 1 - 800), total +300.00.
  # - The tooltip carries the committed ADR-0033 copy.
  test "the holdings tab shows the price/currency decomposition with the tooltip", %{conn: conn} do
    w = usd_world()
    settled_buy!(w)
    put_quote!(w.security, ~D[2026-07-31], "110.00")
    seed_current_rate!("1.00")

    {:ok, view, _html} = live(conn, "/securities/#{w.security.id}?tab=holdings")
    html = view |> element("#detail-tab-panel-holdings") |> render()

    assert html =~ "Price return"
    assert html =~ "Currency return"
    assert html =~ "+100.00"
    assert html =~ "+200.00"
    assert html =~ "+300.00"

    assert html =~ "the change of the security&#39;s own price, converted at today&#39;s rate"
    assert html =~ "the effect of the exchange rate on the amount originally invested"
  end
end
