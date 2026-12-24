defmodule Portfolixir.Ledger.TradeReturnTest do
  # The annualized return of a closed round trip (#984; ADR-0034 §2; ADR-0036,
  # risk tier): the money-weighted return of the trade's own flows, null under
  # 365 days of holding. The solver itself, large flows and no solution
  # included, is irr_test. Every rate is exact at its six places.
  use ExUnit.Case, async: true

  alias Portfolixir.Ledger.TradeMatcher
  alias Portfolixir.Ledger.TradeReturn

  @open ~D[2024-01-01]

  # The trade that a sale `days` after the first buy closes. A booking is its
  # day, counted from the first, its quantity and price, and its costs.
  defp closed_trade(buys, sale) do
    rows = Enum.map(buys, &booking("buy", &1)) ++ [booking("sell", sale)]
    assert %{closed_trades: [trade]} = TradeMatcher.match(rows)
    trade
  end

  defp booking(type, {day, quantity, price}), do: booking(type, {day, quantity, price, "0"})

  defp booking(type, {day, quantity, price, costs}) do
    # Half the costs as fees, half as taxes: both are in the flows.
    half = Decimal.div(Decimal.new(costs), 2)

    %{
      type: type,
      date: Date.add(@open, day),
      quantity: Decimal.new(quantity),
      price: Decimal.new(price),
      fees: half,
      taxes: half,
      currency_code: "EUR"
    }
  end

  defp annualized(trade) do
    %{annualized_return: rate, annualized_return_reason: reason} = TradeReturn.annualized(trade)
    if rate, do: {Decimal.to_string(rate, :normal), reason}, else: reason
  end

  # User story (#984):
  # As the operator asking whether a trade was worth it,
  # I want an annualized return beside each closed trade's percentage,
  # so that a two-week trade and a three-year trade with the same percentage
  # no longer read alike.
  #
  # Acceptance criteria:
  # - A single lot held N days returns (proceeds / basis)^(365 / N) - 1, fees
  #   and taxes in both.
  # - A loss stays above -100 %, where percent times 365 / N would not; a total
  #   loss has no rate, with its reason.
  # - Several lots are weighted by money: each lot's own cost at its own day,
  #   neither at an averaged day nor by its quantity.
  test "a trade's flows give its annualized return, or the reason for none" do
    ten = {0, "10", "100"}

    rows = [
      # (1440 / 1000)^(365 / 730) - 1.
      {"two years", [ten], {730, "10", "144"}, {"0.200000", nil}},
      {"a rate that does not terminate", [ten], {500, "10", "150"}, {"0.344456", nil}},
      # (1495 / 1005)^(365 / 400) - 1.
      {"costs on both sides", [{0, "10", "100", "5"}], {400, "10", "150", "5"},
       {"0.436758", nil}},
      {"a loss", [ten], {730, "10", "64"}, {"-0.200000", nil}},
      {"almost all lost", [ten], {400, "10", "1"}, {"-0.985038", nil}},
      {"all lost", [ten], {400, "10", "0"}, :no_sign_change},
      # 1000 x 1.2^2 + 1000 x 1.2 = 2640. Over the 548 weighted days the row
      # shows, an averaged day would read 0.2033.
      {"two lots of one price", [ten, {365, "10", "100"}], {730, "20", "132"}, {"0.200000", nil}},
      # -1003, -1303 and +2793; by quantity it would read 0.127414.
      {"two lots of two prices", [{0, "10", "100", "3"}, {900, "10", "130", "3"}],
       {1000, "20", "140", "7"}, {"0.141642", nil}}
    ]

    shown = for {name, buys, sale, _} <- rows, do: {name, annualized(closed_trade(buys, sale))}
    assert shown == for({name, _buys, _sale, rate} <- rows, do: {name, rate})

    two_lots = closed_trade([ten, {365, "10", "100"}], {730, "20", "132"})
    assert two_lots.holding_period_days == 548
  end

  # Acceptance criteria (ADR-0034 §2, the short window):
  # - Under 365 days there is no rate, with the reason: 5 % in 14 days would
  #   read as 257 % a year. At exactly 365 it is the period's return.
  # - The days are the trade's own, weighted by quantity as the row shows them,
  #   not the span from its oldest lot: one share held 1000 days and 99 held 30
  #   are 40 days.
  test "a holding of under 365 days has no annualized return" do
    short = :holding_period_under_365_days

    rows = [
      {14, [{0, "10", "100"}], {14, "10", "105"}, short},
      {364, [{0, "10", "100"}], {364, "10", "150"}, short},
      {365, [{0, "10", "100"}], {365, "10", "109"}, {"0.090000", nil}},
      {40, [{0, "1", "100"}, {970, "99", "100"}], {1000, "100", "110"}, short}
    ]

    for {days, buys, sale, rate} <- rows do
      trade = closed_trade(buys, sale)
      assert {trade.holding_period_days, annualized(trade)} == {days, rate}
    end
  end

  # Acceptance criteria (the metric rule, AGENTS.md): the sentence both reads
  # carry in their computation_basis names the flows, the currency, the
  # threshold and which holding period it reads, the scale, and every reason
  # for a missing rate.
  test "the stated basis names the flows, the threshold and every reason" do
    for phrase <- [
          "XIRR",
          "prorated cost",
          "proceeds",
          "own currency",
          "holding_period_days",
          "365",
          "6 decimal places",
          "holding_period_under_365_days",
          "no_sign_change",
          "no_root",
          "amount_out_of_range",
          "income received while the trade was open is not included"
        ],
        do: assert(TradeReturn.basis() =~ phrase, phrase)
  end
end
