defmodule Portfolixir.Lifecycle.MergeFifoTest do
  # The realized gains the app reads are FIFO, one queue per security across
  # every depot. A security merge pools two queues, so a sale can close the
  # other security's older lot: this is what the restatement says of that,
  # over bookings built in memory (ADR-0050 §9, §16 invariant 12; security
  # review of 2026-10-12, K11). What the reads answer after the apply is
  # held on the wire in security_merge_controller_test.exs. Every amount is
  # synthetic.
  use ExUnit.Case, async: true

  alias Portfolixir.Clock
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle.MergeFifo
  alias Portfolixir.Portfolios.CashAccount

  # User story (#1523, #1585; ADR-0004's amendment of 2026-12-03):
  # As the operator or the agent about to merge a duplicate security,
  # I want the FIFO realized gains per close year and the open lots' cost of
  # each security before and of the merged one after,
  # so that a merge that cannot be undone never moves the realized gains I
  # read without my having been shown it.
  #
  # Acceptance criteria:
  # - A sale of the target that closes the source's older lot restates the
  #   year and the open cost by the same amount; a side that closes no trade
  #   in a year reads none there.
  # - Where the source's lot is younger than the sale, nothing moves.
  # - A lot bought in the account's currency enters a sale in the security's
  #   through its own stored legs: 153.39 CHF to the cent.
  # - A sale dated ahead is in no figure until its day.
  test "the restatement states each side before and the pooled queue after" do
    january = trade("buy", "10", "100", ~D[2025-01-02])
    february = trade("buy", "10", "200", ~D[2025-02-03])
    march = trade("sell", "10", "150", ~D[2025-03-03])
    april = trade("buy", "10", "100", ~D[2025-04-01])

    francs = [
      trade("buy", "20", "50", ~D[2026-07-11],
        fees: "4",
        security_amount: "940",
        settlement_amount: "1000",
        settlement_fx_rate: "1.063830"
      ),
      trade("sell", "20", "55", ~D[2026-10-21],
        fees: "3.00",
        currency_code: "CHF",
        security_amount: "1100",
        settlement_amount: "1157.90",
        settlement_fx_rate: Decimal.div(Decimal.new("1157.90"), Decimal.new("1100"))
      )
    ]

    franc_lot =
      trade("buy", "5", "60", ~D[2026-11-02],
        currency_code: "CHF",
        security_amount: "300",
        settlement_amount: "315.00",
        settlement_fx_rate: "1.05"
      )

    rows = [
      {"a pooled older lot", "EUR", [january], [february, march],
       years: [{2025, "EUR", nil, "-500.00", "500.00", "1000.00"}],
       open: [{"EUR", "1000.00", "0.00", "2000.00", "1000.00"}],
       unchanged: false},
      {"a lot younger than the sale", "EUR", [april], [february, march],
       years: [{2025, "EUR", nil, "-500.00", "-500.00", "0.00"}],
       open: [{"EUR", "1000.00", "0.00", "1000.00", "0.00"}],
       unchanged: true},
      {"a lot in the account's currency", "CHF", francs, [franc_lot],
       years: [{2026, "CHF", "153.39", nil, "153.39", "0.00"}],
       open: [{"CHF", "0.00", "300.00", "300.00", "0.00"}],
       unchanged: true},
      {"a sale dated ahead", "EUR", [january],
       [february, trade("sell", "10", "150", Date.add(Clock.today(), 1))],
       years: [], open: [{"EUR", "1000.00", "2000.00", "3000.00", "0.00"}], unchanged: true},
      {"no booking at all", "EUR", [], [],
       years: [], open: [{"EUR", "0.00", "0.00", "0.00", "0.00"}], unchanged: true}
    ]

    for {row, currency, source, target, stated} <- rows do
      restated = restated(source, target, currency)
      assert {row, Keyword.take(restated, [:years, :open, :unchanged])} == {row, stated}
      assert {row, restated[:unavailable]} == {row, {0, 0, 0}}
    end
  end

  # User story (#1198; the ADR-0015 amendment of 2026-10-09, point 3):
  # As the operator about to merge a duplicate whose pooled queue closes a
  # lot that has no leg in the sale's currency, or covers a sale that had
  # no lot,
  # I want that sale counted on each side, rather than euros added under a
  # dollar code,
  # so that the restatement I am shown is the realized gains I will read,
  # and no sale leaves or enters a sum unnamed.
  #
  # Acceptance criteria:
  # - A dollar sale that closes a lot booked in euros without its legs is
  #   counted as unavailable after the merge and is in no year.
  # - A sale no lot covered before and the source's lot covers after is
  #   counted as unmatched before only, and its result is in the year.
  # - Neither reads as unchanged.
  test "a sale outside the sums is counted on the side it is outside of" do
    legs = [
      currency_code: "USD",
      security_amount: "1200",
      settlement_amount: "960",
      settlement_fx_rate: "0.8"
    ]

    euro_lot = trade("buy", "10", "80", ~D[2025-01-02])
    dollar_sale = trade("sell", "10", "120", ~D[2025-03-03], legs)
    euro_sale = trade("sell", "10", "120", ~D[2025-03-03])

    rows = [
      {"a lot without its leg", "USD", dollar_sale,
       years: [],
       open: [{"EUR", "800.00", "0.00", "0.00", "-800.00"}],
       unmatched: {0, 1, 0},
       unavailable: {0, 0, 1},
       unchanged: false},
      {"a sale no lot covered", "EUR", euro_sale,
       years: [{2025, "EUR", nil, nil, "400.00", "400.00"}],
       open: [{"EUR", "800.00", "0.00", "0.00", "-800.00"}],
       unmatched: {0, 1, 0},
       unavailable: {0, 0, 0},
       unchanged: false}
    ]

    for {row, currency, sale, stated} <- rows do
      assert {row, restated([euro_lot], [sale], currency)} == {row, stated}
    end
  end

  # -- helpers ----------------------------------------------------------------

  # The restatement of one pair of `currency`, its amounts to the cent.
  defp restated(source, target, currency) do
    after_rows = Enum.sort_by(source ++ target, & &1.date, Date)
    codes = %{source: currency, target: currency}
    restated = MergeFifo.restatement(source, target, after_rows, codes)

    [
      years:
        for(
          %{year: year, currency_code: code} = line <- restated.years,
          do: List.to_tuple([year, code | amounts(line)])
        ),
      open:
        for(line <- restated.open_lots, do: List.to_tuple([line.currency_code | amounts(line)])),
      unmatched: sides(restated.unmatched_sells),
      unavailable: sides(restated.unavailable_trades),
      unchanged: restated.unchanged
    ]
  end

  defp amounts(line),
    do: for(key <- [:source, :target, :after, :change], do: cents(Map.fetch!(line, key)))

  defp cents(nil), do: nil
  defp cents(%Decimal{} = amount), do: amount |> Decimal.round(2) |> Decimal.to_string()

  defp sides(%{source: source, target: target, after: merged}), do: {source, target, merged}

  # A booking as the ledger reads it, paid through a euro account.
  defp trade(type, quantity, price, date, attrs \\ []) do
    fields =
      for {field, value} <- Keyword.merge([fees: "0", taxes: "0", currency_code: "EUR"], attrs),
          do: {field, if(field == :currency_code, do: value, else: Decimal.new(value))}

    struct!(
      Transaction,
      [
        id: System.unique_integer([:positive, :monotonic]),
        portfolio_id: 1,
        type: type,
        date: date,
        quantity: Decimal.new(quantity),
        price: Decimal.new(price),
        cash_account: %CashAccount{currency_code: "EUR"}
      ] ++ fields
    )
  end
end
