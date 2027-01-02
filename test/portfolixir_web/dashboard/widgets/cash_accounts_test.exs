defmodule PortfolixirWeb.Dashboard.Widgets.CashAccountsTest do
  # The module of the section „Verrechnungskonten“, drawn without a page from
  # a valuation as the read gives it. Its rows and its total against the
  # API's are test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashAccounts

  @no_tags %{cash: %{}, depot: %{}}

  # €1,000 free and a €5,000 reserve beside €4,000 in securities, a credit
  # line not drawn, an account the cash quote leaves out without a role, and a
  # dollar account no rate converts: the cash of the valued accounts is 6,000,
  # the quote's deployable cash 1,000 of 5,000.
  defp valuation do
    %{
      base_currency: "EUR",
      total_cash: Decimal.new("6000"),
      cash_quote: Decimal.new("0.2"),
      cash_balances: [
        account(1, "Free Cash", "1000"),
        account(2, "Reserve Cash", "5000", deployable: false, liquidity_role: "reserve"),
        account(3, "Lombard", "0", deployable: false, liquidity_role: "credit_line"),
        account(4, "Escrow", "0", deployable: false),
        account(5, "Dollar Cash", "250", currency: "USD", valued: false)
      ]
    }
  end

  defp account(id, name, balance, opts \\ []) do
    %{
      cash_account_id: id,
      name: name,
      balance: Decimal.new(balance),
      currency: Keyword.get(opts, :currency, "EUR"),
      deployable: Keyword.get(opts, :deployable, true),
      liquidity_role: opts[:liquidity_role],
      valued: Keyword.get(opts, :valued, true)
    }
  end

  # The table's heads and its rows: the name with its marks, the balance as it
  # is drawn, whether it is muted.
  defp table(valuation) do
    page =
      (&CashAccounts.table/1)
      |> render_component(valuation: valuation, tags: @no_tags)
      |> document()

    rows =
      for row <- Floki.find(page, "table[data-rows] [data-role='cash-account']") do
        balance = row |> Floki.find("[data-lead]") |> Floki.filter_out(".visually-hidden")

        {text(row, "td:first-child"), text(balance),
         Floki.attribute(row, "class") == ["is-muted"]}
      end

    {texts(page, "thead th"), rows}
  end

  # User story (Sprint 32 closing act, PR 2, the correctness lens):
  # As the operator who reads the cash accounts at S beside a reserve,
  # I want its ⓘ to name the basis the figure really has, and its count
  # to count the accounts the figure sums,
  # so that a reserve inside the figure is not read as deployable cash.
  #
  # Acceptance criteria:
  # - The figure is the valuation's total_cash with its currency, without
  #   cents; under it a row counts the accounts it sums, the one without a rate
  #   left out, and one has the cash quote.
  # - It is called as the „Zeile“ is (Sprint 46 P4).
  # - Its ⓘ says so: all valued cash accounts, reserves and credit lines
  #   included, and that the cash quote counts only the deployable share;
  #   it never calls the figure deployable cash.
  test "at S the cash figure states its true basis and counts the accounts it sums" do
    [item] = Widget.items([item("cash_accounts", "S", 1, 1)], nil, [])

    widget =
      render_component(&CashAccounts.widget/1,
        item: item,
        card: %{valuation: valuation(), tags: @no_tags}
      )

    assert text(widget, ".widget__head h2") == "Cash accounts"
    figure = "[data-slot='figure'][data-role='cash-total'] "
    assert text(widget, figure <> ".whole-amount__brief") == "6,000"
    assert text(widget, figure <> ".widget-figure__unit") == "EUR"
    assert texts(widget, "[data-slot='companions'] dt") == ["Accounts", "Cash quote"]
    assert texts(widget, "[data-slot='companions'] dd") == ["4", "20.0%"]

    info = text(widget, "[data-role='section-info']")
    assert info =~ "reserves and credit lines included"
    assert info =~ "The cash quote counts only the deployable share"
    refute info =~ "deployable cash in the base currency"
  end

  # User story (Sprint 32 closing act, PR 2, the edge-case lens):
  # As the operator who reads the cash accounts on a phone,
  # I want an account no rate converts, and one the cash quote leaves out,
  # marked there as at the desk,
  # so that its balance is not read as part of the totals.
  #
  # Acceptance criteria:
  # - Each account is a row of the one table (`data-rows`), its balance
  #   leading, without cents; where every account has one currency the head
  #   names it, else each balance has its own.
  # - The account without a rate says „⚠ no exchange rate“ beside its name, so
  #   that every balance ends at one edge; the others do not.
  # - An account outside the cash quote is muted and named by its role.
  test "a row marks an account without a rate and one outside the cash quote" do
    {heads, rows} = table(valuation())

    assert heads == ["Account", "Balance"]

    assert rows == [
             {"Free Cash", "1,000 EUR", false},
             {"Reserve Cash reserve", "5,000 EUR", true},
             {"Lombard credit line", "0 EUR", true},
             {"Escrow not in cash quote", "0 EUR", true},
             {"Dollar Cash ⚠ no exchange rate", "250 USD", false}
           ]

    euros = Map.update!(valuation(), :cash_balances, &Enum.take(&1, 2))

    assert table(euros) ==
             {["Account", "Balance EUR"],
              [{"Free Cash", "1,000", false}, {"Reserve Cash reserve", "5,000", true}]}
  end
end
