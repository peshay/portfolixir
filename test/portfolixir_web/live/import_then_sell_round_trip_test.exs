defmodule PortfolixirWeb.ImportThenSellRoundTripTest do
  # A Portfolio Performance file buys a foreign security from a EUR account, and
  # the booking drawer sells it in the security's currency (the ADR-0015
  # amendment of 2026-10-09, identity 1, and its note of 2026-10-31). What each
  # step does alone stands with the importer, the drawer and the matcher.
  # group: :dashboards -- the sale review stands on a stored dashboard, and a
  # create takes the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.PPExport,
    only: [apply!: 2, deposit: 3, json: 1, num: 1, parse!: 1, purchase: 5]

  import Portfolixir.WorldFixtures, only: [portfolio!: 1, put_rate!: 3]
  import PortfolixirWeb.BookingDrawer, only: [change: 3, record: 1, save: 2]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]

  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.RealizedGains
  alias Portfolixir.Repo

  # User story (#1198, Sprint 21 α3; D-1 round trip 1):
  # As the operator who imported my Portfolio Performance history, a foreign
  # share bought from my euro account, and then sold it in the booking drawer in
  # its own currency,
  # I want the closed trade's realized result to be the cash the two bookings
  # moved, whatever the rate did between them,
  # so that the first sale after my first import agrees with my bank.
  #
  # Acceptance criteria (exact figures):
  # - The import books the buy in EUR with its legs at the stored rate of its
  #   day: the euros and the amount in the share's currency.
  # - The trade reads in the share's currency, each fee at its booking's rate.
  # - The realized gains, the Trades facet and the Overview's sale review read
  #   the euros of the sale less the euros of the buy.
  for trip <- [
        %{
          rate: "stood still",
          currency: "USD",
          isin: "US00ARBOLTR5",
          bought: %{
            date: ~D[2025-04-10],
            rate: "1.25",
            shares: "10",
            cash: "806",
            costs: [{"FEE", "5.00"}, {"TAX", "1.00"}],
            legs: ["800", "1000", "0.8"]
          },
          sold: %{
            date: ~D[2025-05-13],
            rate: "1.25",
            form: [price: "120", settlement_amount: "960", settlement_fx_rate: "0.8"],
            cash: "957"
          },
          # Cost, proceeds and result in the share's currency.
          trade: ["1007.5", "1196.25", "188.75"],
          # 957.00 − 806.00
          result: "+151.00 EUR"
        },
        %{
          rate: "moved",
          currency: "CHF",
          isin: "CH00LAKETRB2",
          bought: %{
            date: ~D[2026-07-11],
            rate: "0.94",
            shares: "20",
            cash: "1004",
            costs: [{"FEE", "4.00"}],
            legs: ["1000", "940", "1.06383"]
          },
          sold: %{
            date: ~D[2026-10-21],
            rate: "0.95",
            form: [price: "55", settlement_amount: "1157.90", settlement_fx_rate: "1.052636"],
            cash: "1154.9"
          },
          trade: ["943.76", "1097.15", "153.39"],
          # 1,154.90 − 1,004.00; the franc result at the sale's rate is 161.46.
          result: "+150.90 EUR"
        }
      ] do
    @trip trip
    test "an imported foreign buy sold in the drawer reads the cash moved, the rate #{trip.rate}",
         %{conn: conn} do
      %{bought: bought, sold: sold} = @trip
      put_rate!(@trip.currency, bought.date, bought.rate)
      put_rate!(@trip.currency, sold.date, sold.rate)

      security = %{"name" => "Arbolia", "isin" => @trip.isin, "currency" => @trip.currency}
      costs = for {type, amount} <- bought.costs, do: %{"type" => type, "amount" => num(amount)}
      day = Date.to_iso8601(bought.date)
      paid = {bought.shares, bought.cash}

      [
        deposit("Test-Cash", "2000.00", day),
        purchase({"Test-Depot", "Test-Cash"}, security, paid, day, %{"units" => costs})
      ]
      |> json()
      |> parse!()
      |> apply!(portfolio!("Round Trip"))

      buy = Repo.get_by!(Transaction, type: "buy")
      legs = [buy.settlement_amount, buy.security_amount, buy.settlement_fx_rate]
      assert {buy.currency_code, digits(buy.gross_amount)} == {"EUR", bought.cash}
      assert Enum.map(legs, &digits/1) == bought.legs

      drawer =
        conn
        |> open("/transactions")
        |> record()
        |> change(:type, "sell")
        |> change(:securities_account_id, buy.securities_account_id)
        |> change(:security_id, buy.security_id)

      save(drawer, [date: sold.date, quantity: bought.shares, fees: "3"] ++ sold.form)
      sale = Repo.get_by!(Transaction, type: "sell")
      assert {sale.currency_code, digits(sale.gross_amount)} == {@trip.currency, sold.cash}

      assert [trade] = Ledger.list_trades_for_security(buy.security_id).closed_trades
      figures = [trade.basis, trade.proceeds, trade.realized_pnl_abs]

      assert {trade.currency_code, Enum.map(figures, &digits(&1, 2))} ==
               {@trip.currency, @trip.trade}

      assert [%{realized_base: realized}] = RealizedGains.report(base_currency: "EUR").trades
      assert Decimal.equal?(realized, Decimal.sub(sale.gross_amount, buy.gross_amount))

      facet = open(conn, "/cashflow?tab=realized")
      assert facet |> text("td[data-role='trade-result']") |> String.starts_with?(@trip.result)

      dashboard!("Sales", stacked([{"sale_review", "L"}]))
      assert conn |> open("/") |> text("[data-role='closed-trade'] .num") =~ @trip.result
    end
  end
end
