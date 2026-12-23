defmodule Portfolixir.Ledger.ZeroCostBasisTest do
  # A closed trade or a held position that cost nothing has no percentage
  # return (#1142; ADR-0036, risk tier): it rose by an undefined percentage,
  # not by none, and "0.0 %" reads as a flat trade. Synthetic:
  # - "Larkspur Rail AG": 12 bonus shares booked as a buy at 0.00, 8 of them
  #   sold at 41.25 (+330.00), 25 bought at 38.50; latest close 41.80;
  # - "Fennwick Labs AG": 15 shares delivered in at no price (a spin-off),
  #   latest close 22.40, worth 336.00.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, delivery!: 5, put_quote!: 3, sell!: 3]

  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.TradeMatcher
  alias Portfolixir.Ledger.TradeReturn
  alias Portfolixir.Portfolios.RealizedGains

  @base_percentages [:price_return_pct, :currency_return_pct, :total_return_base_pct]

  # To four places, without trailing zeros.
  defp plain(nil), do: nil

  defp plain(figure),
    do: figure |> Decimal.round(4) |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp figures(row, keys), do: Enum.map(keys, &plain(Map.fetch!(row, &1)))

  # The one trade a buy at 0.00 and a sale close.
  defp closed(quantity, fee, sold_on, sold, price) do
    row = fn type, date, quantity, price, fee ->
      %{
        type: type,
        date: date,
        quantity: Decimal.new(quantity),
        price: Decimal.new(price),
        fees: Decimal.new(fee),
        taxes: Decimal.new("0"),
        currency_code: "EUR"
      }
    end

    bookings = [
      row.("buy", ~D[2025-03-03], quantity, "0", fee),
      row.("sell", sold_on, sold, price, "0")
    ]

    assert %{closed_trades: [trade]} = TradeMatcher.match(bookings)
    trade
  end

  defp larkspur! do
    world = base_world(name: "Bonus World", cash_name: "Giro", depot_name: "Depot 1")
    larkspur = create_security!(name: "Larkspur Rail AG", ticker: "LKR")
    buy!(world, larkspur, quantity: "12", price: "0", date: ~D[2025-03-03])
    buy!(world, larkspur, quantity: "25", price: "38.50", date: ~D[2025-11-11])
    sell!(world, larkspur, quantity: "8", price: "41.25", date: ~D[2026-08-13])
    put_quote!(larkspur, ~D[2026-10-06], "41.80")
    %{world: world, larkspur: larkspur}
  end

  # User story (#1142, the realized side; board 02: the zero basis is the
  # reason that comes before the 365 days and the solver's):
  # As a local portfolio maintainer who sold bonus shares booked at no cost,
  # I want the closed trade to carry its gain and no percentage, and to name
  # that it cost nothing,
  # so that +330.00 is not read as a flat trade, nor its dash as a total loss
  # or a trade held too short.
  #
  # Acceptance criteria:
  # - On a basis of 0: proceeds and result 330.00, no percentage, and no annual
  #   return for the reason :no_cost_basis, held 528 days or 92.
  # - A buy at 0.00 with a fee has a basis, the fee, and a percentage: 49.00 on
  #   1.00 is 49.
  test "a closed trade that cost nothing has a gain and no percentage" do
    keys = [:basis, :proceeds, :realized_pnl_abs, :realized_pnl_pct]
    unannualized = %{annualized_return: nil, annualized_return_reason: :no_cost_basis}

    for sold_on <- [~D[2026-08-13], ~D[2025-06-03]] do
      trade = closed("12", "0", sold_on, "8", "41.25")
      assert {sold_on, figures(trade, keys)} == {sold_on, ["0", "330", "330", nil]}
      assert {sold_on, TradeReturn.annualized(trade)} == {sold_on, unannualized}
    end

    assert TradeReturn.basis() =~ "no_cost_basis"

    with_fee = closed("10", "1.00", ~D[2025-06-03], "10", "5")
    assert figures(with_fee, keys) == ["1", "50", "49", "49"]
  end

  # User story (#1142, the security's trades and the realized-gains report):
  # As the operator and the agent reading the trades,
  # I want each read to serve the missing percentage and its reason, and the
  # open lot of the free shares left to carry none either,
  # so that every surface over the matcher says the same.
  #
  # Acceptance criteria:
  # - The closed trade: no percentage, :no_cost_basis, in the security's
  #   trades, the report and its newest trades.
  # - The 4 bonus shares left: 167.20 and no percentage, in the security's
  #   currency and in the base currency's split; the lot bought at 38.50 keeps
  #   its own, 82.50 / 962.50, none of it from the currency.
  test "the trades and the realized gains serve the missing percentage" do
    %{larkspur: larkspur} = larkspur!()

    assert %{closed_trades: [closed], open_lots: [free, bought]} =
             Ledger.list_trades_for_security(larkspur.id)

    assert %{trades: [reported]} = RealizedGains.report(base_currency: "EUR")
    assert %{trades: [newest]} = RealizedGains.newest_trades(5, base_currency: "EUR")

    assert plain(closed.realized_pnl_abs) == "330"
    assert plain(reported.realized_base) == "330"
    assert closed.annualized_return == nil

    for {read, trade} <- [trades: closed, report: reported, newest: newest] do
      assert {read, trade.realized_pnl_pct, trade.annualized_return_reason} ==
               {read, nil, :no_cost_basis}
    end

    lot = [:quantity, :buy_price_native, :unrealized_pnl_abs, :unrealized_pnl_pct]
    base = [:base_cost, :price_return_abs, :total_return_base_abs | @base_percentages]
    assert figures(free, lot) == ["4", "0", "167.2", nil]
    assert figures(free, base) == ["0", "167.2", "167.2", nil, nil, nil]
    assert figures(bought, lot) == ~w(25 38.5 82.5 0.0857)
    assert figures(bought, base) == ~w(962.5 82.5 82.5 0.0857 0 0.0857)
  end

  # User story (#1142, the unrealized side, and its base-currency split):
  # As a local portfolio maintainer holding shares delivered in at no cost,
  # I want the position to carry its gain and no percentage, in the
  # security's currency and in the split,
  # so that a holding worth 336.00 on no cost is not read as flat.
  #
  # Acceptance criteria:
  # - Fennwick on the portfolio's holdings and on the security's: cost 0,
  #   value and gain 336.00, no percentage. Its split: 336.00 from the price,
  #   0 from the currency, three missing percentages.
  # - Larkspur's 4 bonus shares left beside 25 at 38.50 are one position with
  #   a cost, so it keeps its percentage.
  test "a held position that cost nothing has a gain and no percentage" do
    %{world: world, larkspur: larkspur} = larkspur!()
    fennwick = create_security!(name: "Fennwick Labs AG", ticker: "FWL")
    delivery!(world, "inbound_delivery", fennwick, "15", ~D[2026-02-02])
    put_quote!(fennwick, ~D[2026-10-06], "22.40")

    holdings = Map.new(Ledger.holdings_for_portfolio(world.portfolio.id), &{&1.security_id, &1})
    assert [held] = Ledger.holdings_for_security(fennwick.id)
    result = [:unrealized_pnl_abs, :unrealized_pnl_pct]
    split = [:base_cost, :price_return_abs, :currency_return_abs, :total_return_base_abs]

    assert figures(holdings[fennwick.id], [:cost_basis, :market_value | result]) == [
             "0",
             "336",
             "336",
             nil
           ]

    assert figures(held, [:cost_basis, :current_value | result]) == ["0", "336", "336", nil]

    for {read, row} <- [portfolio: holdings[fennwick.id], security: held] do
      assert {read, row.decomposed} == {read, true}

      assert {read, figures(row, split ++ @base_percentages)} ==
               {read, ["0", "336", "0", "336", nil, nil, nil]}
    end

    # 962.50 on 37 shares, 8 of them gone at the running average.
    assert figures(holdings[larkspur.id], [:cost_basis | result]) == ~w(754.3919 457.8081 0.6069)
  end
end
