defmodule Portfolixir.Engines.BondMetricsTest do
  # #330 (ADR-0052 §2–§4): the bond metrics as pure arithmetic over injected
  # master data, a price and a quantity. Every figure is invented: a 2.50 %
  # bond maturing 2031-06-15, quoted 97.25, read on 2026-10-02.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions,
    only: [assert_decimal: 3, assert_decimal_text: 2, assert_decimal_text: 3]

  alias Portfolixir.Engines.BondMetrics

  @as_of ~D[2026-10-02]

  @terms %{coupon_rate: Decimal.new("2.5"), maturity_date: ~D[2031-06-15]}
  @quote_price %{value: Decimal.new("97.25"), date: ~D[2026-09-30], source: :quote}

  defp dec(value), do: Decimal.new(value)

  # User story (#330, ADR-0052 §2 and §3; board A4):
  # As the operator checking a bond against its statement,
  # I want the nominal I hold, the remaining term, the current yield and a
  # linear yield to maturity computed from the master data and the price the
  # valuation uses, and told which price that was,
  # so that the bond reads as a bond, and the figures and the value beside
  # them cannot disagree.
  #
  # Acceptance criteria:
  # - The nominal held is quantity × 100 (one unit is a hundredth of the face
  #   amount), exact.
  # - The remaining term counts calendar days from the read day to the
  #   maturity (1717), in years of 365 days (4.704110), and in whole years
  #   and months (4 and 8).
  # - The current yield is coupon ÷ price, the linear yield to maturity
  #   (coupon + (100 − price) ÷ years) ÷ price, both ratios at scale 6, the
  #   years taken at full precision.
  # - Each yield carries the price, its date and its source: a quote, or my
  #   own last trade when no quote has priced the bond yet.
  test "computes the nominal, the remaining term and both yields from master data and price" do
    trade_price = %{value: dec("98.50"), date: ~D[2026-03-12], source: :trade}

    for {price, current, to_maturity} <- [
          {@quote_price, "0.025707", "0.031718"},
          {trade_price, "0.025381", "0.028618"}
        ] do
      metrics = BondMetrics.compute(@terms, price, dec("100"), @as_of)

      assert_decimal(metrics.nominal_held, "10000", price.source)

      assert %{days: 1717, whole_years: 4, whole_months: 8} = metrics.remaining_term
      assert_decimal_text(metrics.remaining_term.years, "4.704110", price.source)
      refute metrics.remaining_term.matured
      refute metrics.remaining_term.insufficient_data

      assert_decimal_text(metrics.current_yield.value, current, price.source)
      assert_decimal_text(metrics.yield_to_maturity.value, to_maturity, price.source)

      for yield <- [metrics.current_yield, metrics.yield_to_maturity] do
        assert %{price: ^price, missing: [], insufficient_data: false} = yield
      end
    end
  end

  # User story (#330, ADR-0052 §3; board A4):
  # As the operator reading a bond's remaining term in years and months,
  # I want a month counted from the day its day of the month is reached,
  # so that the term is not a month too long or too short.
  #
  # Acceptance criteria:
  # - Five years before the maturity to the day are 5 years and 0 months; a
  #   day later they are 4 years and 11 months.
  test "counts a month of the remaining term once its day is reached, not before" do
    for {as_of, whole_years, whole_months} <- [
          {~D[2026-06-15], 5, 0},
          {~D[2026-06-16], 4, 11}
        ] do
      term = BondMetrics.remaining_term(~D[2031-06-15], as_of)
      assert {as_of, term.whole_years, term.whole_months} == {as_of, whole_years, whole_months}
    end
  end

  # User story (#330, board A2 and A3):
  # As the operator reading a bond whose master data is partly entered, or
  # that has matured,
  # I want each figure that cannot be computed to say which input it lacks,
  # or that the bond has matured, instead of a number,
  # so that a missing figure is never read as zero.
  #
  # Acceptance criteria:
  # - Without a coupon both yields are null, insufficient_data, missing
  #   coupon_rate; the remaining term still computes.
  # - Without a maturity the remaining term and the yield to maturity are
  #   null and name maturity_date; the current yield still computes.
  # - Without a price both yields name price.
  # - On and after the maturity date the term is matured and neither yield
  #   computes (matured, not insufficient data).
  # - A zero coupon is a current yield of exactly 0.
  test "names the missing input, or the maturity, instead of computing a number" do
    no_coupon = BondMetrics.compute(%{@terms | coupon_rate: nil}, @quote_price, dec("1"), @as_of)
    assert no_coupon.current_yield.value == nil
    assert no_coupon.current_yield.insufficient_data
    assert no_coupon.current_yield.missing == ["coupon_rate"]
    assert no_coupon.yield_to_maturity.missing == ["coupon_rate"]
    assert no_coupon.remaining_term.days == 1717

    no_maturity =
      BondMetrics.compute(%{@terms | maturity_date: nil}, @quote_price, dec("1"), @as_of)

    assert no_maturity.remaining_term.years == nil
    assert no_maturity.remaining_term.insufficient_data
    assert no_maturity.remaining_term.missing == ["maturity_date"]
    assert no_maturity.yield_to_maturity.missing == ["maturity_date"]
    assert_decimal_text(no_maturity.current_yield.value, "0.025707")

    no_price = %{value: nil, date: nil, source: nil}
    unpriced = BondMetrics.compute(@terms, no_price, dec("1"), @as_of)
    assert unpriced.current_yield.missing == ["price"]
    assert unpriced.yield_to_maturity.missing == ["price"]

    for as_of <- [~D[2031-06-15], ~D[2031-07-01]] do
      matured = BondMetrics.compute(@terms, @quote_price, dec("1"), as_of)
      assert matured.remaining_term.matured
      assert matured.remaining_term.years == nil
      refute matured.remaining_term.insufficient_data

      for yield <- [matured.current_yield, matured.yield_to_maturity] do
        assert yield.value == nil
        assert yield.matured
        refute yield.insufficient_data
      end
    end

    zero = BondMetrics.compute(%{@terms | coupon_rate: dec("0")}, @quote_price, dec("1"), @as_of)
    assert Decimal.equal?(zero.current_yield.value, dec("0"))
  end

  # User story (#330, closing act on U7, finding 3):
  # As the operator whose export booked a bond's nominal as its quantity,
  # before any quote is stored,
  # I want no yield computed from my own trade price of about 1 per unit,
  # and the reason said instead,
  # so that a current yield of 254 % and a yield to maturity of about
  # 2,400 % never stand on the page or in the payload.
  #
  # Acceptance criteria:
  # - With the last own trade price at most 5 (the two-scales band's
  #   mirror, 100 ÷ 20), both yields are null with price_on_unit_scale true,
  #   neither insufficient data nor matured, and they keep the price they
  #   refused.
  # - A trade price above 5 computes; a stored quote at any level computes,
  #   since a quote is a percent price; a computed yield says
  #   price_on_unit_scale false.
  test "refuses the yields when the price is an own trade price on the unit scale" do
    assert Decimal.equal?(BondMetrics.unit_scale_price_ceiling(), dec("5"))

    for value <- ["0.984", "5"] do
      price = %{value: dec(value), date: ~D[2026-03-12], source: :trade}
      metrics = BondMetrics.compute(@terms, price, dec("10000"), @as_of)

      for yield <- [metrics.current_yield, metrics.yield_to_maturity] do
        assert yield.value == nil, value
        assert yield.price_on_unit_scale
        refute yield.insufficient_data
        refute yield.matured
        assert yield.missing == []
        assert yield.price == price
      end
    end

    above = %{value: dec("5.01"), date: ~D[2026-03-12], source: :trade}
    computed = BondMetrics.compute(@terms, above, dec("100"), @as_of)
    assert_decimal_text(computed.current_yield.value, "0.499002")
    refute computed.current_yield.price_on_unit_scale

    quoted = %{value: dec("0.984"), date: ~D[2026-09-30], source: :quote}
    from_quote = BondMetrics.compute(@terms, quoted, dec("100"), @as_of)
    assert from_quote.current_yield.value != nil
    refute from_quote.yield_to_maturity.price_on_unit_scale
  end

  # User story (#330, the two-scales guard; bond discovery, point 5):
  # As the operator whose export may have booked a bond's nominal as its
  # quantity,
  # I want a bond whose stored quotes sit near 100 while its booked price per
  # unit sits near 1 named as priced on two scales,
  # so that a hundredfold value the TTWROR cannot show is visible.
  #
  # Acceptance criteria:
  # - A latest quote of 97.25 against a booking at 0.985 per unit is named,
  #   with the quote, the count of bookings on the unit scale and the last
  #   of them (closing act on U7, finding 4: a booking is a buy or a priced
  #   inbound delivery).
  # - A buy at 98.50 (the hundredth reading) is not named, nor is a bond
  #   without a quote.
  # - The band is 20 to 500 times, both ends included; a ratio just under
  #   20 or just over 500 is not named.
  test "names a bond priced on two scales, and nothing else" do
    latest = %{close: dec("97.25"), date: ~D[2026-09-30]}

    bookings = [
      %{price: dec("0.98"), date: ~D[2026-02-01]},
      %{price: dec("0.985"), date: ~D[2026-03-12]}
    ]

    finding = BondMetrics.two_scales(latest, bookings)
    assert finding.direction == :forward
    assert finding.latest_quote == latest
    assert finding.unit_scale_bookings == 2
    assert finding.last_unit_scale_booking == %{price: dec("0.985"), date: ~D[2026-03-12]}

    assert BondMetrics.two_scales(latest, [%{price: dec("98.50"), date: ~D[2026-03-12]}]) == nil
    assert BondMetrics.two_scales(nil, bookings) == nil
    assert BondMetrics.two_scales(latest, []) == nil
    # A booking with no price per unit, or at 0 (a free allotment, which the
    # ledger accepts), has no scale to compare.
    assert BondMetrics.two_scales(latest, [%{price: nil, date: ~D[2026-03-12]}]) == nil
    assert BondMetrics.two_scales(latest, [%{price: dec("0"), date: ~D[2026-03-12]}]) == nil

    at = fn close, price ->
      BondMetrics.two_scales(%{close: dec(close), date: @as_of}, [
        %{price: dec(price), date: @as_of}
      ])
    end

    assert at.("100", "5")
    assert at.("100", "0.2")
    refute at.("99.99", "5")
    refute at.("100.01", "0.2")
  end

  # User story (#1068, D-15; board 02, pin 4):
  # As the operator whose stored quotes may sit on the unit scale (near 1)
  # while the bond was booked at percent of face (near 100 per unit),
  # I want that bond named too, with the direction of its two scales,
  # so that a bond counting a hundredfold too low in every total is not
  # silent because its scales point the other way.
  #
  # Acceptance criteria:
  # - A latest quote of 0.981 against a buy at 98.40 is named in the reverse
  #   direction, with the quote, the count of bookings in the band and the
  #   last of them; a forward finding says it is forward.
  # - The reverse band is the forward band inverted: a ratio of quote to
  #   booked price per unit from 1/500 to 1/20, both ends included; 1/501
  #   and a ratio just over 1/20 are not named. A distressed bond bought at
  #   10 and quoted 4 fell to two fifths, which is one scale.
  # - The band's ends stay 20 and 500, and nothing is converted: the
  #   finding carries the quote and the booking as given.
  # - Where both directions occur among a bond's bookings, the forward
  #   finding is the one reported.
  # - The reverse case needs the quote itself on the unit scale, at most
  #   100 ÷ 20 = 5: a percent quote of 98.5 beside a booking of 4925 per
  #   piece (a denomination booked per piece) is no reverse case.
  test "names the reverse case, quotes near 1 beside bookings near 100, with its direction" do
    latest = %{close: dec("0.981"), date: ~D[2026-09-30]}
    booking = %{price: dec("98.40"), date: ~D[2026-03-12]}

    assert %{
             direction: :reverse,
             latest_quote: ^latest,
             unit_scale_bookings: 1,
             last_unit_scale_booking: ^booking
           } = BondMetrics.two_scales(latest, [booking, %{price: dec("0.99"), date: @as_of}])

    assert BondMetrics.two_scales_band() == {dec("20"), dec("500")}

    at = fn close, price ->
      BondMetrics.two_scales(%{close: dec(close), date: @as_of}, [
        %{price: dec(price), date: @as_of}
      ])
    end

    # 1/500 and 1/20 exactly, both named; 1/501 and 5.01/100 not.
    assert %{direction: :reverse} = at.("0.2", "100")
    assert %{direction: :reverse} = at.("1", "500")
    assert %{direction: :reverse} = at.("5", "100")
    assert %{direction: :reverse} = at.("1", "20")
    refute at.("1", "501")
    refute at.("5.01", "100")
    refute at.("1", "19.99")
    refute at.("98.5", "4925")
    refute at.("5.01", "250")
    # 2.5 times and 22.2 times: the booked price divided by the quote.
    refute at.("4", "10")
    assert %{direction: :reverse} = at.("0.9", "20")

    both =
      BondMetrics.two_scales(%{close: dec("10"), date: @as_of}, [
        %{price: dec("1000"), date: ~D[2026-01-05]},
        %{price: dec("0.1"), date: ~D[2026-02-05]}
      ])

    assert %{direction: :forward, unit_scale_bookings: 1} = both
    assert Decimal.equal?(both.last_unit_scale_booking.price, dec("0.1"))
  end
end
