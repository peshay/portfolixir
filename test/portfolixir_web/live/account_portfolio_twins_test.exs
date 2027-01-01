defmodule PortfolixirWeb.AccountPortfolioTwinsTest do
  # Sprint 22 U2 (#1333; board `ux-design-2026-11-01-sprint22/03-drawer-import`,
  # section ⑤, and the plan's D-9 finding for U2). Account names are unique
  # per portfolio, not across portfolios: two portfolios may each hold a
  # "Coupon-Cash" and a "Coupon-Depot". Where an account's name is also the
  # name of an account of its kind in another portfolio, the account carries
  # its portfolio's name after its own (`.twin-id.twin-id--portfolio`, a
  # visually hidden "Portfolio" before it) on the Accounts page, the
  # history's account chips, the booking drawer's depot and cash account
  # selects and Wealth's cash table. An account with a unique name stays
  # bare. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]
  import Portfolixir.WorldFixtures, only: [add_depot: 2, base_world: 1, deposit!: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]

  setup do
    main =
      base_world(name: "Hauptportfolio", cash_name: "Coupon-Cash", depot_name: "Coupon-Depot")

    %{cash: demo_cash, depot: demo_depot} =
      add_depot(main.portfolio, cash_name: "Demo Cash", depot_name: "Demo Depot")

    bonds = base_world(name: "Anleihen", cash_name: "Coupon-Cash", depot_name: "Coupon-Depot")

    deposit!(main, "450.00", ~D[2026-10-01])
    deposit!(bonds, "450.00", ~D[2026-09-30])
    deposit!(%{main | cash: demo_cash}, "2899.90", ~D[2026-10-29])

    %{main: main, bonds: bonds, demo_cash: demo_cash, demo_depot: demo_depot}
  end

  # User story (#1333, board 03 ⑤):
  # As the operator whose two portfolios each hold an account named
  # "Coupon-Cash" and a depot named "Coupon-Depot",
  # I want each of them to read with its portfolio's name on the Accounts
  # page,
  # so that I can tell the pairs apart and act on the right one.
  #
  # Acceptance criteria:
  # - Each twin depot and each twin cash account carries a
  #   `.twin-id--portfolio` tag reading "Portfolio <its portfolio>".
  # - The unique "Demo Depot" and "Demo Cash" carry none.
  test "the Accounts page names the portfolio of each twin account, and only of twins",
       %{conn: conn, main: main, bonds: bonds, demo_depot: demo_depot} do
    page = open(conn, "/portfolios")

    for {%{depot: depot}, tag} <- [
          {main, "Portfolio Hauptportfolio"},
          {bonds, "Portfolio Anleihen"}
        ],
        cell <- [".cell-name--depot", ".cell-name--cash"] do
      assert text(page, "#account-row-depot-#{depot.id} #{cell} .twin-id--portfolio") == tag
    end

    assert texts(page, "#account-row-depot-#{demo_depot.id} .twin-id--portfolio") == []
    assert length(texts(page, ".twin-id--portfolio")) == 4
  end

  # User story (#1333, board 03 ⑤ and D-9's finding for U2):
  # As the operator filtering the history by account, or booking a buy or a
  # deposit in the drawer,
  # I want two same-named accounts to name their portfolios wherever I pick
  # one,
  # so that I filter on, and book into, the account I mean.
  #
  # Acceptance criteria:
  # - A twin's chip reads "Coupon-Cash Portfolio <its portfolio>" (the word
  #   "Portfolio" visually hidden).
  # - The depot select names each depot's cash account, which the form asks
  #   for no more than for a currency; the cash form's select names each
  #   account's currency.
  # - The unique "Demo Cash" and "Demo Depot" read their name alone.
  test "the history's chips and the drawer's selects name the portfolio of each twin",
       %{conn: conn, main: main, bonds: bonds, demo_cash: demo_cash, demo_depot: demo_depot} do
    view = open(conn, "/transactions")

    for {account, chip} <- [
          {main.cash, "Coupon-Cash Portfolio Hauptportfolio"},
          {bonds.cash, "Coupon-Cash Portfolio Anleihen"},
          {demo_cash, "Demo Cash"}
        ] do
      assert text(view, "#transaction-chips #tx-chip-account-#{account.id}") == chip
    end

    view |> element("#open-booking") |> render_click()

    for {depot, option} <- [
          {main.depot, "Coupon-Depot · Hauptportfolio (Coupon-Cash)"},
          {bonds.depot, "Coupon-Depot · Anleihen (Coupon-Cash)"},
          {demo_depot, "Demo Depot (Demo Cash)"}
        ] do
      assert text(view, select("securities_account_id") <> " option[value='#{depot.id}']") ==
               option
    end

    refute has_element?(view, select("cash_account_id"))
    refute has_element?(view, "#transaction-form [name='transaction[currency_code]']")

    view |> form("#transaction-form", transaction: %{type: "deposit"}) |> render_change()

    for {account, option} <- [
          {main.cash, "Coupon-Cash · Hauptportfolio (EUR)"},
          {bonds.cash, "Coupon-Cash · Anleihen (EUR)"},
          {demo_cash, "Demo Cash (EUR)"}
        ] do
      assert text(view, select("cash_account_id") <> " option[value='#{account.id}']") == option
    end
  end

  defp select(field), do: "#transaction-form select[name='transaction[#{field}]']"

  # User story (#1333, D-9's finding for U2):
  # As the operator reading the section „Verrechnungskonten“,
  # I want the two "Coupon-Cash" rows to name their portfolios,
  # so that the two 450,00 EUR balances are not one account printed twice.
  #
  # Acceptance criteria:
  # - The twin rows carry "Portfolio Anleihen" and "Portfolio
  #   Hauptportfolio"; "Demo Cash" carries none.
  test "the table of cash accounts names the portfolio of each twin", %{conn: conn} do
    page = open(conn, starter_path!("holdings"))

    assert page |> texts("#dashboard-cash-accounts .twin-id--portfolio") |> Enum.sort() ==
             ["Portfolio Anleihen", "Portfolio Hauptportfolio"]

    assert Enum.any?(
             texts(page, "#dashboard-cash-accounts tbody tr"),
             &String.starts_with?(&1, "Demo Cash 2,899.90 EUR")
           )
  end
end
