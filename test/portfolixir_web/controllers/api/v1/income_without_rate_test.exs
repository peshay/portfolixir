defmodule PortfolixirWeb.Api.V1.IncomeWithoutRateTest do
  # The income report converts each payment into the portfolio's base
  # currency through the EUR hub. A payment with no stored rate on or before
  # its booking date stays out of every base-currency total and is named, as
  # the sibling Cash-flow facets (realized gains, flows, costs) do; over the
  # API, and on the /cashflow page. Synthetic data only.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.WorldFixtures

  defp dividend!(portfolio, cash, security, net, currency, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        security_id: WorldFixtures.security_id_for(security),
        type: "dividend",
        date: date,
        gross_amount: net,
        taxes: "0",
        currency_code: currency
      })

    tx
  end

  # A EUR portfolio with two depots: one on a EUR cash account (a 100 EUR
  # dividend) and one on a TWD cash account (a 3300 TWD dividend). No rate
  # is stored at all, so the TWD payment has no rate path to EUR.
  setup do
    world = WorldFixtures.base_world(name: "Synthetic Book", currency: "EUR")

    twd =
      WorldFixtures.add_depot(world.portfolio,
        cash_currency: "TWD",
        cash_name: "Synthetic TWD Cash",
        depot_name: "Synthetic TWD Depot"
      )

    eur_payer = WorldFixtures.create_security!(name: "Synthetic Euro Payer", ticker: "SEP")

    twd_payer =
      WorldFixtures.create_security!(
        name: "Synthetic Taipei Payer",
        ticker: "STP",
        currency: "TWD"
      )

    dividend!(world.portfolio, world.cash, eur_payer, "100", "EUR", ~D[2025-03-14])
    dividend!(world.portfolio, twd.cash, twd_payer, "3300", "TWD", ~D[2025-03-14])

    %{portfolio: world.portfolio, twd_payer: twd_payer}
  end

  # User story (security review 2026-10-12, K07):
  # As the operator on the /cashflow income facet,
  # I want an attention note naming a payment the page could not convert,
  # with the backfill beside it, and figures that leave it out,
  # so that I read the total for what it is and know the remedy.
  #
  # Acceptance criteria:
  # - #income-excluded names the count and "TWD (Synthetic Taipei Payer)"
  #   and holds the backfill control.
  # - The 3,400.00 sum of two currencies is shown nowhere.
  # - The ⓘ states the rate rule: the most recent stored rate on or before
  #   each booking date, a payment with no such rate excluded and named.
  test "page: the income facet names a payment it could not convert", %{conn: conn} do
    {:ok, view, html} = live(conn, "/cashflow")

    assert html =~ "income-annual"
    assert html =~ "Synthetic Taipei Payer"

    assert has_element?(
             view,
             "#income-excluded",
             "1 payment could not be converted — no stored exchange rate to EUR on or before its booking date — and is excluded from every total."
           )

    assert has_element?(
             view,
             "#income-excluded",
             "Affected currency: TWD (Synthetic Taipei Payer)."
           )

    assert has_element?(view, "#income-excluded #fx-backfill-button")
    refute html =~ "3,400.00"

    assert has_element?(
             view,
             "[data-role='facet-composition']",
             "at the most recent stored rate on or before each booking date; a payment with no such rate is excluded and named"
           )
  end

  # User story (security review 2026-10-12, K07):
  # As the operator drilling into a year's payments,
  # I want a payment that could not be converted listed in its own
  # currency,
  # so that the table never shows a native amount as a base-currency one.
  #
  # Acceptance criteria:
  # - The drilled year's row of the TWD payment reads 3,300.00 with TWD,
  #   from its native figures.
  test "page: the drilled year lists an unconverted payment in its own currency", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/cashflow")

    render_click(view, "select_year", %{"year" => "2025"})

    text =
      view
      |> element("[data-role='income-payments-disclosure'] tbody tr", "Synthetic Taipei Payer")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()

    assert text =~ "3,300.00"
    assert text =~ "TWD"
  end
end
