defmodule Portfolixir.Ledger.SellConsumptionPreviewTest do
  # What a sale that is still being typed would close, and its gross gain
  # (#620; ADR-0031, correction 1; ADR-0036, risk tier). The preview stores
  # nothing. What prices it when no price is typed is
  # open_lots_trade_price_test. All figures are synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 0,
      create_security!: 1,
      cross_trade!: 3,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3,
      split_row!: 4
    ]

  alias Portfolixir.Ledger

  setup do
    %{world: base_world()}
  end

  defp preview(security, quantity, opts),
    do: Ledger.sell_consumption_preview(security.id, Decimal.new(quantity), opts)

  defp price(price), do: [price: Decimal.new(price)]

  defp dollar_share!,
    do: create_security!(name: "SP US Equity", ticker: "SPU", currency: "USD")

  # 10 at 80 EUR as an import books them, with or without the legs that state
  # 1,000 USD.
  defp import_buy!(world, security, legs) do
    figures = Map.merge(%{quantity: "10", price: "80"}, legs)
    account_trade!(world, "buy", security, ~D[2026-01-05], figures)
  end

  # User story (#620):
  # As a local portfolio maintainer deciding a sale on the transaction form,
  # I want to see which purchases the sale would consume and the gross gain of
  # each,
  # so that I can judge the sale where it is decided, without re-deriving the
  # matching myself, and an over-sell shows before the ledger refuses it.
  #
  # Acceptance criteria:
  # - Lots are consumed first in, first out, the last one in part; each names
  #   its day, quantity, buy price and gain, quantity x (sale - buy price).
  # - The total is the sum; more than the lots hold is named as the shortfall,
  #   and only what they hold is totalled.
  test "a planned sale names the lots it would consume", %{world: world} do
    fund = create_security!()
    buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(world, fund, quantity: "10", price: "120", date: ~D[2026-02-02])

    first = {~D[2026-01-02], "10", "100", "500"}

    for {name, quantity, lots, total, shortfall} <- [
          {"15 of 20 held", "15", [first, {~D[2026-02-02], "5", "120", "150"}], "650", "0"},
          {"22 of 20 held", "22", [first, {~D[2026-02-02], "10", "120", "300"}], "800", "2"}
        ] do
      preview = preview(fund, quantity, price("150"))
      assert preview.price_source == :entered, name
      assert_decimal(preview.sell_price, "150", name)
      assert length(preview.lots) == length(lots), name

      for {lot, {date, consumed, cost, gain}} <- Enum.zip(preview.lots, lots) do
        lot_name = "#{name}, the lot of #{date}"
        assert lot.open_date == date, lot_name
        assert_decimal(lot.quantity, consumed, lot_name)
        assert_decimal(lot.buy_price_native, cost, lot_name)
        assert_decimal(lot.gross_gain, gain, lot_name)
      end

      assert_decimal(preview.total_gross_gain, total, name)
      assert_decimal(preview.shortfall, shortfall, name)
    end
  end

  # User story (ADR-0028: a split scales the lots):
  # As a maintainer entering a sale after a split, or a forgotten one from
  # before it,
  # I want lots, quantity and price read in the shares of the sale's day,
  # so that the gain is not off by the split's ratio.
  #
  # Acceptance criteria (10 bought at 100, split 2:1 on 2026-03-01, quoted at
  # 55 since):
  # - Dated the day before, a sale of 10 closes the lot of 10 at 100, priced at
  #   110, the stored price in that day's shares and marked as such: +100.
  # - On the split's day it is in the new shares: 10 of 20 at 50, priced at
  #   55, +50.
  # - Without a day it is a sale of today, at an entered 60: +100.
  test "a planned sale is in the shares of its day", %{world: world} do
    fund = create_security!()
    buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-01-02])
    split_row!(world.portfolio, fund, ~D[2026-03-01], {2, 1})
    put_quote!(fund, ~D[2026-03-02], "55")

    for {opts, sold_at, restated, cost, gain} <- [
          {[date: ~D[2026-02-28]], "110", true, "100", "100"},
          {[date: ~D[2026-03-01]], "55", false, "50", "50"},
          {price("60"), "60", false, "50", "100"}
        ] do
      preview = preview(fund, "10", opts)
      assert [lot] = preview.lots
      assert_decimal(lot.quantity, "10", sold_at)
      assert_decimal(lot.buy_price_native, cost, sold_at)
      assert_decimal(preview.sell_price, sold_at)
      assert preview.price_restated == restated, sold_at
      assert_decimal(lot.gross_gain, gain, sold_at)
      assert_decimal(preview.total_gross_gain, gain, sold_at)
      assert_decimal(preview.shortfall, "0", sold_at)
    end
  end

  # User story (security review 2026-10-12, K09; the queue is the security's
  # across portfolios, ADR-0015's amendment of 2026-10-09):
  # As the operator holding one security in two portfolios,
  # I want a planned sale to take the shares a split left me, whatever portfolio
  # they were bought in,
  # so that the preview, the trade it becomes and the holdings tell one story.
  #
  # Acceptance criteria (each portfolio buys 10 at 100, the second sells its 10
  # at 110, which takes the first's older lot; then a 2:1 split in the first
  # alone):
  # - A sale of the first's 20 at 55 has no shortfall and gains 100; booked, it
  #   realizes the same 100 after the second's 100, and no share is left.
  test "a planned sale takes the shares every portfolio's bookings left", %{world: world} do
    fund = create_security!()
    second = base_world(name: "Second")
    buy!(world, fund, quantity: "10", price: "100", date: ~D[2026-02-02])
    buy!(second, fund, quantity: "10", price: "100", date: ~D[2026-02-03])
    sell!(second, fund, quantity: "10", price: "110", date: ~D[2026-02-04])
    split_row!(world.portfolio, fund, ~D[2026-03-02], {2, 1})

    preview = preview(fund, "20", price("55"))
    assert_decimal(preview.shortfall, "0")
    assert_decimal(preview.total_gross_gain, "100")

    sell!(world, fund, quantity: "20", price: "55", date: ~D[2026-03-05])
    trades = Ledger.list_trades_for_security(fund.id)
    assert {trades.open_lots, trades.orphan_sells} == {[], []}
    assert [first, last] = trades.closed_trades
    assert_decimal(first.realized_pnl_abs, "100")
    assert_decimal(last.realized_pnl_abs, "100")
    assert Ledger.holdings_for_security(fund.id) == []
  end

  # User story (#620, #569; ADR-0033; ADR-0007: the rate on or before a day):
  # As a maintainer planning to sell an imported cross-currency position,
  # I want its lots in the security's currency with the holdings' split, and
  # the euros counted at the rate of the sale's day,
  # so that the preview answers for the sale, not for a sale of today, and
  # never disagrees with the holdings.
  #
  # Acceptance criteria (10 bought at 100 USD for 800 EUR, sold at 110 USD:
  # +100 USD):
  # - Dated between two stored rates, the earlier counts (0.80 EUR a dollar):
  #   price +80, currency 0.
  # - Without a day it is a sale of today, at the latest rate (0.50): +50 and
  #   -300. A rate handed in (0.90) counts before a stored one: +90, +100.
  # - Dated before the first stored rate it has none: no euro figure, though a
  #   later rate is stored.
  # - The sale's own rate (0.90) comes first where its cash account is in
  #   euros; one of a franc account says nothing about euros and is not read.
  test "a planned cross-currency sale counts at the rate of its day, or its own",
       %{world: world} do
    security = dollar_share!()

    legs = %{security_amount: "1000", settlement_amount: "800", settlement_fx_rate: "0.80"}
    import_buy!(world, security, legs)

    # Rate days of this test's own: a rate is one row per currency and day.
    put_rate!("USD", ~D[2026-02-08], "1.25")
    put_rate!("USD", ~D[2026-06-14], "2")

    own = [date: ~D[2026-03-05], settlement_fx_rate: Decimal.new("0.90")]

    for {name, opts, returns} <- [
          {"between two rates", [date: ~D[2026-03-05]], ~w(80 0 80)},
          {"today", [], ~w(50 -300 -250)},
          {"a rate handed in", [fx_rates: %{"USD" => Decimal.new("0.90")}], ~w(90 100 190)},
          {"before any rate", [date: ~D[2026-01-20]], nil},
          {"its own rate, in euros", [account_currency: "EUR"] ++ own, ~w(90 100 190)},
          {"its own rate, in francs", [account_currency: "CHF"] ++ own, ~w(80 0 80)}
        ] do
      assert [lot] = preview(security, "10", price("110") ++ opts).lots
      assert_decimal(lot.buy_price_native, "100", name)
      assert_decimal(lot.gross_gain, "100", name)
      assert lot.base_currency == "EUR", name

      shown = [lot.price_return_abs, lot.currency_return_abs, lot.total_return_base_abs]

      if returns do
        assert lot.decomposed, name
        for {figure, value} <- Enum.zip(shown, returns), do: assert_decimal(figure, value, name)
      else
        assert {shown, lot.undecomposed_reason} == {[nil, nil, nil], :missing_fx}, name
      end
    end
  end

  # User story (#620; ADR-0015, amendment of 2026-10-09, points 2 and 3):
  # As a maintainer previewing a sale priced in its cash account's currency,
  # I want each lot entered in that currency through its own figures,
  # so that the preview states the result its closed trade will.
  #
  # Acceptance criteria (10 of a dollar share bought for 800 EUR, 1,000 USD;
  # one euro is worth one dollar on the day of the sale):
  # - Sold at 99 EUR: +190 EUR, 990 less 800. In dollars the price fell to 99,
  #   -10 EUR, and the dollar rose, +200 EUR.
  # - At a rate of its own, 0.90 EUR a dollar, the same +190 EUR are +90 and
  #   +100.
  # - Sold for francs, of which the lot has no figure, or priced in pounds,
  #   the currency of neither the security nor the account, it has no gain and
  #   says why.
  # - Without an entered price it is priced in dollars, as the quote is.
  test "a planned sale priced in its account's currency enters its lots in it",
       %{world: world} do
    security = dollar_share!()
    put_quote!(security, ~D[2026-03-04], "110")
    put_rate!("USD", ~D[2026-03-08], "1")

    buy = [quantity: "10", price: "100", settled: "800", gross: "800", date: ~D[2026-01-05]]
    cross_trade!(world, security, buy)
    own_rate = [settlement_fx_rate: Decimal.new("0.90")]

    for {name, currency, account, price, opts, gain, returns} <- [
          {"sold in euros", "EUR", "EUR", "99", [], "190", ["-10", "200", "190"]},
          {"at a rate of its own", "EUR", "EUR", "99", own_rate, "190", ["90", "100", "190"]},
          {"sold for francs", "CHF", "CHF", "99", [], nil, :other_account_currency},
          {"priced in pounds", "GBP", "EUR", "99", [], nil, :third_currency},
          {"without a price", "EUR", "EUR", nil, [], "100", ["100", "200", "300"]}
        ] do
      sale = [date: ~D[2026-03-09], currency_code: currency, account_currency: account] ++ opts
      preview = preview(security, "10", sale ++ if(price, do: price(price), else: []))

      assert preview.currency_code == if(price, do: currency, else: "USD"), name
      assert [lot] = preview.lots

      if gain do
        assert_decimal(lot.entry_price, if(price, do: "80", else: "100"), name)
        assert_decimal(lot.gross_gain, gain, name)
        assert_decimal(preview.total_gross_gain, gain, name)

        # 990 / 0.90 does not terminate.
        shown = [lot.price_return_abs, lot.currency_return_abs, lot.total_return_base_abs]

        for {figure, value} <- Enum.zip(shown, returns),
            do: assert_decimal(Decimal.round(figure, 10), value, name)
      else
        assert {lot.gross_gain, lot.entry_price, lot.undecomposed_reason} == {nil, nil, returns},
               name

        assert preview.total_gross_gain == nil, name
      end
    end
  end

  # User story (ADR-0033, hard requirement 4):
  # As a maintainer whose imported lot has no cost in the security's currency,
  # I want the preview to show no gain for it and no total,
  # so that it never compares euros with dollars.
  test "a lot without a cost in the security's currency has no gain", %{world: world} do
    security = dollar_share!()
    import_buy!(world, security, %{})

    preview = preview(security, "10", price("110"))
    assert [%{decomposed: false, undecomposed_reason: :missing_native_cost} = lot] = preview.lots
    assert {lot.buy_price_native, lot.gross_gain, preview.total_gross_gain} == {nil, nil, nil}
  end
end
