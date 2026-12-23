defmodule Portfolixir.Ledger.SellConsumptionPreviewTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, cross_trade!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  # All figures are synthetic. The preview is presentational (ADR-0031
  # correction 1 / issue #620): it shows a GROSS gain and changes nothing
  # about how cost basis is stored or projected.

  defp world do
    world = base_world(name: "Sell Preview", cash_name: "SP Cash", depot_name: "SP Depot")
    security = create_security!(name: "SP Equity", ticker: "SPE", asset_class: "equity")
    Map.put(world, :security, security)
  end

  # User story (issue #620):
  # As a local portfolio maintainer deciding a sale on the transaction form,
  # I want to see which FIFO purchase tranches the sale would consume and
  # the resulting gross gain per tranche,
  # so that I can judge the sale where it is decided, without re-deriving
  # the lot matching myself.
  #
  # Acceptance criteria:
  # - Lots are consumed first-in, first-out, partial last lot included.
  # - Per tranche: open date, consumed quantity, buy price, gross gain
  #   (consumed x (sale price - buy price)), exact Decimals.
  # - The total is the sum of the tranche gains.
  # - The figure is a gross gain: fees and the moving-average basis play no
  #   role here, and nothing about the stored cost basis changes.
  test "walks the FIFO lots for the entered quantity with per-lot gross gains" do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(w, w.security, quantity: "10", price: "120", date: ~D[2026-02-02])

    preview =
      Ledger.sell_consumption_preview(w.security.id, Decimal.new("15"), price: Decimal.new("150"))

    assert preview.price_source == :entered
    assert Decimal.equal?(preview.sell_price, Decimal.new("150"))
    assert [first, second] = preview.lots

    assert first.open_date == ~D[2026-01-02]
    assert Decimal.equal?(first.quantity, Decimal.new("10"))
    assert Decimal.equal?(first.buy_price_native, Decimal.new("100"))
    assert Decimal.equal?(first.gross_gain, Decimal.new("500"))

    assert second.open_date == ~D[2026-02-02]
    assert Decimal.equal?(second.quantity, Decimal.new("5"))
    assert Decimal.equal?(second.buy_price_native, Decimal.new("120"))
    assert Decimal.equal?(second.gross_gain, Decimal.new("150"))

    assert Decimal.equal?(preview.total_gross_gain, Decimal.new("650"))
    assert Decimal.equal?(preview.shortfall, Decimal.new("0"))
  end

  # User story (ADR-0028 — splits scale the lots):
  # As a maintainer selling after a split,
  # I want the preview's lots split-scaled exactly like the trade matcher,
  # so that the two surfaces cannot disagree.
  test "split-scaled lots price the preview in the post-split basis" do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    put_quote!(w.security, ~D[2026-03-01], "55")

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: w.security.id,
        date: ~D[2026-03-01],
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    preview =
      Ledger.sell_consumption_preview(w.security.id, Decimal.new("10"), price: Decimal.new("60"))

    assert [lot] = preview.lots
    assert Decimal.equal?(lot.quantity, Decimal.new("10"))
    assert Decimal.equal?(lot.buy_price_native, Decimal.new("50"))
    assert Decimal.equal?(lot.gross_gain, Decimal.new("100"))
    assert Decimal.equal?(preview.total_gross_gain, Decimal.new("100"))
  end

  # User story (ADR-0028, a sale dated before a split):
  # As a maintainer entering a forgotten sale from before a split,
  # I want lots, quantity and price read in the shares of the sale's day,
  # so that the gain is not off by the split's ratio.
  #
  # Acceptance criteria:
  # - 10 bought at 100, split 2:1 on 2026-03-01, quoted at 55 since: a sale of
  #   10 dated the day before closes the lot of 10 at 100, and without an
  #   entered price it is priced at 110, the stored price in that day's
  #   shares and marked as such, so the gain is +100.
  # - Dated on the split's day, the sale is in the new shares: 10 of the 20 at
  #   50, priced at 55, +50.
  test "a sale dated before a split is previewed in the shares of its day" do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: w.security.id,
        date: ~D[2026-03-01],
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    put_quote!(w.security, ~D[2026-03-02], "55")

    for {date, price, cost, gain} <- [
          {~D[2026-02-28], "110", "100", "100"},
          {~D[2026-03-01], "55", "50", "50"}
        ] do
      preview = Ledger.sell_consumption_preview(w.security.id, Decimal.new("10"), date: date)

      assert [lot] = preview.lots
      assert Decimal.equal?(lot.quantity, Decimal.new("10"))
      assert Decimal.equal?(lot.buy_price_native, Decimal.new(cost))
      assert Decimal.equal?(preview.sell_price, Decimal.new(price))
      assert preview.price_restated == (price == "110")
      assert Decimal.equal?(preview.total_gross_gain, Decimal.new(gain))
      assert Decimal.equal?(preview.shortfall, Decimal.new("0"))
    end
  end

  # User story (over-sell honesty):
  # As a maintainer entering more quantity than the open lots hold,
  # I want the preview to name the shortfall,
  # so that an over-sell is visible before the ledger rejects or orphans it.
  test "an over-sell reports the uncovered shortfall" do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])

    preview =
      Ledger.sell_consumption_preview(w.security.id, Decimal.new("12"), price: Decimal.new("150"))

    assert [lot] = preview.lots
    assert Decimal.equal?(lot.quantity, Decimal.new("10"))
    assert Decimal.equal?(preview.shortfall, Decimal.new("2"))
    assert Decimal.equal?(preview.total_gross_gain, Decimal.new("500"))
  end

  # User story (price fallback):
  # As a maintainer who has not typed a price yet,
  # I want the preview priced at the latest stored quote,
  # so that the tranche view appears as soon as security and quantity are
  # chosen.
  test "falls back to the latest price when no price is entered" do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    put_quote!(w.security, ~D[2026-06-01], "130")

    preview = Ledger.sell_consumption_preview(w.security.id, Decimal.new("4"))

    assert preview.price_source == :quote
    assert Decimal.equal?(preview.sell_price, Decimal.new("130"))
    assert [lot] = preview.lots
    assert Decimal.equal?(lot.gross_gain, Decimal.new("120"))
  end

  # User story (#620 hard constraint — adopts the #569 currency basis):
  # As a maintainer selling an imported cross-currency position,
  # I want the preview's lots priced on the same security-currency basis and,
  # for cross-currency lots, the same price/currency decomposition as the
  # holdings and lot surfaces,
  # so that the sale preview can never disagree with them.
  #
  # Acceptance criteria (ADR-0033 fixture, sale at USD 110, rate 0.90):
  # - gross gain native: 10 x (110 - 100) = USD 100.
  # - price return 90.00 EUR, currency return 100.00 EUR, total 190.00 EUR.
  test "a cross-currency lot carries the ADR-0033 decomposition" do
    w = base_world(name: "SP FX", cash_name: "SPF Cash", depot_name: "SPF Depot")
    security = create_security!(name: "SP US Equity", ticker: "SPU", currency: "USD")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-15],
        quantity: "10",
        price: "80.00",
        currency_code: "EUR",
        security_amount: "1000.00",
        settlement_amount: "800.00",
        settlement_fx_rate: "0.80"
      })

    preview =
      Ledger.sell_consumption_preview(security.id, Decimal.new("10"),
        price: Decimal.new("110.00"),
        fx_rates: %{"USD" => Decimal.new("0.90")}
      )

    assert [lot] = preview.lots
    assert Decimal.equal?(lot.buy_price_native, Decimal.new("100.00"))
    assert Decimal.equal?(lot.gross_gain, Decimal.new("100.00"))
    assert lot.decomposed
    assert lot.base_currency == "EUR"
    assert Decimal.equal?(lot.price_return_abs, Decimal.new("90.00"))
    assert Decimal.equal?(lot.currency_return_abs, Decimal.new("100.00"))
    assert Decimal.equal?(lot.total_return_base_abs, Decimal.new("190.00"))
  end

  # User story (#620, ADR-0007: the rate stored on or before a date):
  # As a maintainer entering a cross-currency sale of an earlier day,
  # I want its euros counted at that day's rate,
  # so that the preview answers for the sale, not for a sale of today.
  #
  # Acceptance criteria (10 bought at 100 USD for 800 EUR, sold at 110 USD):
  # - Dated between two stored rates, the earlier counts (0.80 EUR a dollar):
  #   880 EUR less 800, +80.
  # - Without a date it is a sale of today, at the latest rate (0.50): 550 EUR
  #   less 800, -250.
  # - Dated before the first stored rate it has none: no euro figure, though a
  #   later rate is stored.
  # - The sale's own rate (0.90) comes first where its cash account is in
  #   euros; one of a franc account says nothing about euros and is not read.
  test "a cross-currency sale counts at the rate of its day, or its own" do
    w = base_world(name: "SP FX", cash_name: "SPF Cash", depot_name: "SPF Depot")
    security = create_security!(name: "SP US Equity", ticker: "SPU", currency: "USD")

    cross_trade!(w, security,
      date: ~D[2026-01-05],
      quantity: "10",
      price: "100",
      settled: "800",
      gross: "800"
    )

    {:ok, _} =
      Fx.upsert_many(
        for {date, rate} <- [{~D[2026-02-01], "1.25"}, {~D[2026-06-01], "2"}] do
          %{base_currency: "EUR", quote_currency: "USD", date: date, rate: rate, source: "manual"}
        end
      )

    own = [date: ~D[2026-03-05], settlement_fx_rate: Decimal.new("0.90")]

    for {opts, total} <- [
          {[date: ~D[2026-03-05]], "80"},
          {[], "-250"},
          {[date: ~D[2026-01-20]], nil},
          {[account_currency: "EUR"] ++ own, "190"},
          {[account_currency: "CHF"] ++ own, "80"}
        ] do
      preview =
        Ledger.sell_consumption_preview(
          security.id,
          Decimal.new("10"),
          [price: Decimal.new("110")] ++ opts
        )

      assert [lot] = preview.lots
      assert Decimal.equal?(lot.gross_gain, Decimal.new("100"))

      if total do
        assert Decimal.equal?(lot.total_return_base_abs, Decimal.new(total))
      else
        assert %{total_return_base_abs: nil, undecomposed_reason: :missing_fx} = lot
      end
    end
  end

  # User story (#620; ADR-0015, amendment of 2026-10-09, points 2 and 3):
  # As a maintainer previewing a sale priced in its cash account's currency,
  # I want each lot entered in that currency through its own figures,
  # so that the preview states the result its closed trade will.
  #
  # Acceptance criteria (10 of a dollar security bought for 800 EUR, 1,000
  # USD; one euro is worth one dollar on the day of the sale):
  # - Sold at 99 EUR: +190 EUR, 990 less 800. In dollars the price fell to 99,
  #   -10 EUR, and the dollar rose, +200 EUR.
  # - At a rate of its own, 0.90 EUR a dollar, the same +190 EUR are +90 and
  #   +100.
  # - Sold for francs, of which the lot has no figure, or priced in pounds,
  #   the currency of neither the security nor the account, it has no gain and
  #   says why.
  # - Without an entered price it is priced in dollars, as the quote is.
  test "a sale priced in its account's currency enters its lots in it" do
    w = base_world(name: "SP FX", cash_name: "SPF Cash", depot_name: "SPF Depot")
    security = create_security!(name: "SP US Equity", ticker: "SPU", currency: "USD")
    put_quote!(security, ~D[2026-03-04], "110")

    cross_trade!(w, security,
      date: ~D[2026-01-05],
      quantity: "10",
      price: "100",
      settled: "800",
      gross: "800"
    )

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-03-05],
          rate: "1",
          source: "manual"
        }
      ])

    own_rate = [settlement_fx_rate: Decimal.new("0.90")]

    for {currency, account, price, opts, gain, returns} <- [
          {"EUR", "EUR", "99", [], "190", ["-10", "200", "190"]},
          {"EUR", "EUR", "99", own_rate, "190", ["90", "100", "190"]},
          {"CHF", "CHF", "99", [], nil, :other_account_currency},
          {"GBP", "EUR", "99", [], nil, :third_currency},
          {"EUR", "EUR", nil, [], "100", ["100", "200", "300"]}
        ] do
      preview =
        Ledger.sell_consumption_preview(
          security.id,
          Decimal.new("10"),
          [
            date: ~D[2026-03-05],
            price: price && Decimal.new(price),
            currency_code: currency,
            account_currency: account
          ] ++ opts
        )

      assert preview.currency_code == if(price, do: currency, else: "USD")
      assert [lot] = preview.lots

      if gain do
        assert Decimal.equal?(lot.entry_price, if(price, do: "80", else: "100"))
        assert Decimal.equal?(lot.gross_gain, gain)
        assert Decimal.equal?(preview.total_gross_gain, gain)

        shown = [lot.price_return_abs, lot.currency_return_abs, lot.total_return_base_abs]
        assert Enum.map(shown, &Decimal.round(&1, 10)) == Enum.map(returns, &ten_places/1)
      else
        assert %{gross_gain: nil, entry_price: nil, undecomposed_reason: ^returns} = lot
        assert preview.total_gross_gain == nil
      end
    end
  end

  defp ten_places(figure), do: figure |> Decimal.new() |> Decimal.round(10)

  # User story (honesty over availability):
  # As a maintainer whose imported lot has no derivable native leg,
  # I want the preview to show no gain for that lot instead of a blind
  # cross-currency figure, and no total,
  # so that the preview inherits the #569 honesty rules.
  test "a lot with no derivable native leg yields no gain and no total" do
    w = base_world(name: "SP Legacy", cash_name: "SPL Cash", depot_name: "SPL Depot")
    security = create_security!(name: "SP US Legacy", ticker: "SPL", currency: "USD")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-15],
        quantity: "10",
        price: "80.00",
        currency_code: "EUR"
      })

    preview =
      Ledger.sell_consumption_preview(security.id, Decimal.new("10"),
        price: Decimal.new("110.00")
      )

    assert [lot] = preview.lots
    assert lot.buy_price_native == nil
    assert lot.gross_gain == nil
    refute lot.decomposed
    assert lot.undecomposed_reason == :missing_native_cost
    assert preview.total_gross_gain == nil
  end
end
