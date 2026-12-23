defmodule Portfolixir.Imports.NegativeTaxBookingTest do
  # ADR-0053, the amendment of 2026-10-07 (#1098; risk-tier: money and import
  # idempotency, ADR-0036). A negative tax unit inside a Portfolio
  # Performance row is split off as a `tax_refund` beside its booking. The
  # row's cash cell (a JSON row's `amount`, a PP CSV row's Gesamtpreis, a
  # converter row's Betrag) already holds the refund, so the parent books
  # that cell less the refund on a credit and plus it on a debit: parent and
  # refund net to the cell, and every account ends at Portfolio
  # Performance's balance.
  #
  # Every name and amount is synthetic. The JSON fixtures follow the shape
  # Portfolio Performance writes (JTransaction, JTransactionUnit); each CSV
  # below is the same history as PP writes it (Kurs and Betrag the gross
  # values, Gesamtpreis the cash). How one row is read, a converter's too, is
  # in the two parsers' tests.
  #
  # async: false: other import tests read the same stored exports, and two
  # inserts of one ISIN wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3, digits: 1]
  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [base_world: 1, portfolio!: 1]

  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  # sale_with_negative_tax.json as Portfolio Performance's CSV export writes
  # it: the sale's Betrag is its gross value, 120,00 + 5,00 - 25,00 = 100,00,
  # Steuern the signed TAX unit, Gesamtpreis the cash.
  @sale_pp_csv [
    "2024-03-01 00:00:00;Einlage;;;;1.100,00;;;1.100,00;Test-Cash;;;",
    "2024-03-04 10:01:00;Kauf;Arbolia Inc.;10;10,00;100,00;;;100,00;Test-Depot;Test-Cash;;",
    "2024-06-14 15:30:00;Verkauf;Arbolia Inc.;10;10,00;100,00;5,00;-25,00;120,00;Test-Depot;Test-Cash;;"
  ]

  # sample_with_negative_tax.json as PP's CSV export writes it: Steuern is
  # the TAX units' sum, 27,00 - 0,01 = 26,99, so nothing is split off, and
  # Betrag the gross value, 181,49 + 26,99 = 208,48.
  @dividend_pp_csv [
    "2022-02-14 00:00:00;Dividende;Arbolia Inc.;400;;208,48;;26,99;181,49;Test-Cash;;;"
  ]

  # A portfolio of its own that took the export. Each test here holds one
  # history in several portfolios on purpose, so each apply books beside the
  # others (ADR-0050 as amended on 2026-11-01, #1313: held back by default).
  defp imported(name, body, filename) do
    portfolio = portfolio!(name)
    body |> parse!(filename) |> apply_beside!(portfolio)
    portfolio
  end

  defp from_json(file), do: imported("JSON #{file}", fixture!(file), file)
  defp from_csv(name, rows), do: imported("CSV #{name}", csv(rows), "#{name}.csv")

  defp cash(portfolio, name) do
    account =
      portfolio.id
      |> Portfolios.list_cash_accounts_for_portfolio()
      |> Enum.find(&(&1.name == name))

    Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(account.id)
  end

  defp booked(portfolio, type) do
    portfolio.id
    |> Ledger.list_transactions_for_portfolio()
    |> Enum.filter(&(&1.type == type))
  end

  # User story (ADR-0053 A1, K9; risk-tier: money):
  # As the operator importing a Portfolio Performance history whose bookings
  # carry a negative tax unit,
  # I want every account to end at the balance Portfolio Performance shows,
  # whichever format I export,
  # so that a tax refund inside a booking is counted once, never twice.
  #
  # Acceptance criteria:
  # - sample_with_negative_tax.json (a dividend of 181.49 with tax units
  #   27.00 and -0.01) leaves Test-Cash at 181.49, PP's balance, as PP's CSV
  #   of the same dividend does (today 181.50).
  # - The synthetic sale (amount 120.0, 10 shares, FEE 5.0, TAX -25.0) into
  #   Test-Cash holding 1,000.00 leaves it at 1,120.00 (today 1,145.00): the
  #   sale books 95.00 and its refund 25.00.
  # - Its PP CSV (Betrag 100,00; Gebühren 5,00; Steuern -25,00; Gesamtpreis
  #   120,00) books the same, sale and refund alike.
  test "a negative tax unit books once: every account ends at PP's balance, JSON and CSV alike" do
    json = from_json("sample_with_negative_tax.json")
    assert_decimal(cash(json, "Test-Cash"), "181.49")
    assert_decimal(cash(from_csv("dividend", @dividend_pp_csv), "Test-Cash"), "181.49")

    json_sale = from_json("sale_with_negative_tax.json")
    csv_sale = from_csv("sale", @sale_pp_csv)

    for {format, portfolio} <- [{"JSON", json_sale}, {"CSV", csv_sale}] do
      assert_decimal(cash(portfolio, "Test-Cash"), "1120.00", format)

      assert [sale] = booked(portfolio, "sell")
      assert_decimal(sale.gross_amount, "95.00", format)

      assert [refund] = booked(portfolio, "tax_refund")
      assert_decimal(refund.gross_amount, "25.00", format)
    end
  end

  # User story (ADR-0053 A2, K12; risk-tier: money):
  # As the operator whose Portfolio Performance sale carries a tax refund,
  # I want the sale priced from its gross value, as Portfolio Performance
  # prices it, and its realized result to leave the refund out,
  # so that the refund counts once, as income of its own, and never inside
  # the trade's result too.
  #
  # Acceptance criteria:
  # - The synthetic JSON sale is priced 10.00 (today 12.50): its gross value,
  #   120.0 + 5.0 - 25.0 = 100.0, over its 10 shares, PP's Kurs.
  # - Its closed trade's proceeds equal the sale's own cash, 95.00 (today
  #   120.00), and against the purchase's cost of 100.00 its realized result
  #   is -5.00 (today 20.00). The refund books 25.00 beside it.
  # - The PP CSV of the same history closes the same trade.
  test "a JSON sale is priced from its gross value, and its realized result leaves the refund out" do
    assert [json_sale] = booked(from_json("sale_with_negative_tax.json"), "sell")
    assert [csv_sale] = booked(from_csv("sale", @sale_pp_csv), "sell")

    # One security: the CSV's name finds the one the JSON's ISIN created, so
    # its trades are the two portfolios' sales, one closed trade each.
    assert json_sale.security_id == csv_sale.security_id

    assert %{closed_trades: [_, _] = trades, orphan_sells: []} =
             Ledger.list_trades_for_security(json_sale.security_id,
               latest_price: Decimal.new("10.00")
             )

    for trade <- trades do
      assert_decimal(trade.proceeds, "95.00", "proceeds")
      assert_decimal(trade.basis, "100.00", "basis")
      assert_decimal(trade.realized_pnl_abs, "-5.00", "realized result")
      assert_decimal(trade.avg_sell_price, "10.00", "price")
    end

    for sale <- [json_sale, csv_sale] do
      assert_decimal(sale.price, "10.00")
      assert_decimal(sale.gross_amount, "95.00")
    end
  end

  defp account_names(portfolio) do
    portfolio.id |> Portfolios.list_cash_accounts_for_portfolio() |> Enum.map(& &1.name)
  end

  # User story (#1188 and #1177's negative FEE unit; ADR-0053 A8 and A9, K16,
  # K17 and K18; risk-tier: money):
  # As the operator importing a Portfolio Performance history whose delivery,
  # cash transfer or purchase carries a refund its booking cannot hold,
  # I want that row left out with its row error and every other row booked,
  # so that one row never rolls back the whole file, and no account ends at
  # a figure Portfolio Performance never shows.
  #
  # Acceptance criteria:
  # - K16: the delivery is left out, its split-off refund with it; the deposit
  #   and the purchase of 5 shares book.
  # - K17: the transfer is left out, and nothing books on Test-Savings.
  # - K18: a JSON purchase with a negative FEE unit is left out until a
  #   fee-refund kind exists; a converter's Gebühren of -2,50 books as the fee.
  test "a row refused for its refund is left out, and the rest of the file books" do
    # {file, the rows left out, Test-Cash, the shares held, the bookings}
    for {file, refused, balance, held, types} <- [
          {"k16_delivery_negative_tax.json", [2], "499.00", ["5"], ~w(buy deposit)},
          {"k16_delivery_negative_tax.csv", [3], "499.00", ["5"], ~w(buy deposit)},
          {"k17_transfer_negative_tax.json", [2], "1000.00", [], ~w(deposit)},
          {"k17_transfer_negative_tax.csv", [3], "1000.00", [], ~w(deposit)},
          {"k18_negative_fee.json", [2], "2000.00", [], ~w(deposit)},
          {"k18_converter_negative_fee.csv", [], "997.50", ["10"], ~w(buy deposit)}
        ] do
      # The depot first appears on the delivery, which names no cash account,
      # so it is linked to Test-Cash beforehand, as an operator's mapping
      # links it: without the refusal the apply would reach the refund.
      %{portfolio: portfolio} =
        base_world(name: file, cash_name: "Test-Cash", depot_name: "Test-Depot")

      preview = preview!(fixture!(file))
      assert Enum.map(preview.errors, & &1.row) == refused, file
      apply_beside!(preview, portfolio)

      assert_decimal(cash(portfolio, "Test-Cash"), balance, file)
      assert account_names(portfolio) == ["Test-Cash"], file

      shares = Enum.map(Ledger.holdings_for_portfolio(portfolio.id), &digits(&1.quantity))
      assert shares == held, file

      booked = portfolio.id |> Ledger.list_transactions_for_portfolio() |> Enum.map(& &1.type)
      assert Enum.sort(booked) == types, file
    end
  end
end
