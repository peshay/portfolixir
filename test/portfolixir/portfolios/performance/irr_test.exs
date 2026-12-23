defmodule Portfolixir.Portfolios.Performance.IRRTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Portfolios.Performance.IRR

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want the portfolio's money-weighted return (IRR) alongside TTWROR,
  # so that I can also see how the timing of my deposits and withdrawals
  # affected the outcome, the way Portfolio Performance shows it.
  #
  # Acceptance criteria:
  # - IRR is solved deterministically from dated cashflows (Σ cf/(1+r)^(d/365)).
  # - A known multi-flow example resolves to its expected rate within a
  #   documented tolerance.
  # - Degenerate inputs return nil and never crash: fewer than two flows, all
  #   flows the same sign / no sign change, and non-convergence within the
  #   iteration budget.

  defp dec(value), do: Decimal.new(value)
  defp cf(date, amount), do: {date, dec(amount)}

  # The rate `solve/2` finds, nil where it names a reason instead.
  defp compute(cashflows, opts \\ []) do
    case IRR.solve(cashflows, opts) do
      {:ok, rate} -> rate
      {:error, _reason} -> nil
    end
  end

  test "solves a known multi-flow cashflow example to its expected IRR" do
    # Python-verified (bisection on Σ cf/(1+r)^(days/365)):
    #   -10000 @2024-01-01, -2000 @2024-03-01, +3000 @2024-07-01, +12000 @2025-01-01
    #   => 0.292517 (6 dp)
    cashflows = [
      cf(~D[2024-01-01], "-10000"),
      cf(~D[2024-03-01], "-2000"),
      cf(~D[2024-07-01], "3000"),
      cf(~D[2025-01-01], "12000")
    ]

    irr = compute(cashflows)

    assert %Decimal{} = irr
    assert Decimal.compare(Decimal.abs(Decimal.sub(irr, dec("0.292517"))), dec("0.000001")) != :gt
  end

  test "an exact one-year double in value resolves to 10%" do
    cashflows = [cf(~D[2024-01-01], "-1000"), cf(~D[2024-12-31], "1100")]

    assert compute(cashflows) |> Decimal.equal?(dec("0.1"))
  end

  # User story (#568, ADR-0034):
  # As a maintainer comparing Portfolixir's IRR against Excel/PP,
  # I want the solver to be Newton's method from guess 0.1 with a bracketed
  # bisection fallback on (−0.999999, +10],
  # so that the figure matches Excel XIRR (both float64) and a root is still
  # found when the fallback bracket shows no sign change.
  #
  # Acceptance criteria:
  # - The Excel XIRR documentation example resolves to 0.373363 (6 dp).
  # - A two-root flow pattern whose NPV is negative at both fallback-bracket
  #   ends is still solved (Newton from 0.1 lands on 0.237339).
  # - A root far above the fallback bracket's upper end is still found.

  test "matches the Excel XIRR reference example (ADR-0034)" do
    # Excel XIRR docs example, independently verified (Newton + bisection,
    # Act/365): −10000 @2008-01-01, 2750 @2008-03-01, 4250 @2008-10-30,
    # 3250 @2009-02-15, 2750 @2009-04-01 => 0.373363 (6 dp).
    cashflows = [
      cf(~D[2008-01-01], "-10000"),
      cf(~D[2008-03-01], "2750"),
      cf(~D[2008-10-30], "4250"),
      cf(~D[2009-02-15], "3250"),
      cf(~D[2009-04-01], "2750")
    ]

    irr = compute(cashflows)

    assert %Decimal{} = irr
    assert Decimal.compare(Decimal.abs(Decimal.sub(irr, dec("0.373363"))), dec("0.000001")) != :gt
  end

  test "solves a two-root pattern the fallback bracket cannot see (ADR-0034)" do
    # NPV is negative at both bracket ends (−0.999999 and +10) but has two
    # roots in between (0.237339 and 1.091886, independently verified).
    # Bisection alone returns nil here; Newton from 0.1 finds the nearer root.
    cashflows = [
      cf(~D[2024-01-01], "-1000"),
      cf(~D[2024-07-01], "2550"),
      cf(~D[2024-12-31], "-1600")
    ]

    irr = compute(cashflows)

    assert %Decimal{} = irr
    assert Decimal.compare(Decimal.abs(Decimal.sub(irr, dec("0.237339"))), dec("0.000001")) != :gt
  end

  test "finds a root far above the fallback bracket's upper end (ADR-0034)" do
    # −100 grows to 5000 in exactly one Act/365 year: r = 49 (4900% p.a.),
    # beyond the +10 fallback bracket — reachable only through Newton.
    cashflows = [cf(~D[2024-01-01], "-100"), cf(~D[2024-12-31], "5000")]

    irr = compute(cashflows)

    assert %Decimal{} = irr
    assert Decimal.compare(Decimal.abs(Decimal.sub(irr, dec("49"))), dec("0.000001")) != :gt
  end

  test "returns nil for fewer than two cashflows" do
    assert compute([]) == nil
    assert compute([cf(~D[2024-01-01], "-1000")]) == nil
  end

  test "returns nil when every flow has the same sign (no sign change)" do
    assert compute([cf(~D[2024-01-01], "-1000"), cf(~D[2024-06-01], "-500")]) == nil
    assert compute([cf(~D[2024-01-01], "1000"), cf(~D[2024-06-01], "500")]) == nil
  end

  test "invents no rate when every cashflow shares one date (review finding)" do
    # A one-day window gives money no time to weight: NPV is constant in r,
    # so when it nets to zero EVERY rate "solves" it — Newton must not hand
    # back its 10% guess as if it were a result (ADR-0034: no root is
    # invented). A non-zero constant has no root at all.
    day = ~D[2024-06-01]

    assert compute([cf(day, "-1000"), cf(day, "1000")]) == nil
    assert compute([cf(day, "-1000"), cf(day, "1200")]) == nil
  end

  test "an underflowing fallback bracket yields nil, never a raise" do
    # A 60-year span: at the bracket's lower end (rate −0.999999) the
    # discount factor underflows float64 to 0.0 and the division raises —
    # the fallback absorbs it into "no IRR". Newton is exhausted first via
    # a zero budget, forcing the bracketed path.
    cashflows = [cf(~D[1970-01-01], "-1000"), cf(~D[2030-01-01], "500")]

    assert compute(cashflows, max_iterations: 0) == nil
  end

  test "returns nil on non-convergence within the iteration budget" do
    # Root is 0.2 — deliberately away from the Newton guess (0.1), so a
    # one-step budget can converge in neither Newton nor the fallback.
    cashflows = [cf(~D[2024-01-01], "-1000"), cf(~D[2024-12-31], "1200")]

    assert compute(cashflows, max_iterations: 1, tolerance: 1.0e-12) == nil
    assert IRR.solve(cashflows, max_iterations: 1, tolerance: 1.0e-12) == {:error, :no_root}
  end

  # A summary without flows: `start` at the open, `finish` after `days`.
  defp held(start, finish, days) do
    %{
      start_date: ~D[2026-01-01],
      end_date: Date.add(~D[2026-01-01], days),
      start_value: dec(start),
      end_value: dec(finish),
      series: []
    }
  end

  # Both figures are made here so float64 stays confined to this module
  # (ADR-0034 §2 — the single sanctioned float island, review finding).
  test "for_summary/2 restates the solved rate for a window's day count" do
    # 365 days: the period rate IS the annual rate.
    assert IRR.for_summary(held("1000", "1100", 365)) == %{
             irr: dec("0.100000"),
             mwr: dec("0.100000")
           }

    # 5% over 90 days is 21.8805% a year (1.05^(365/90) − 1 = 0.218805 at
    # 6 dp, independently verified).
    assert IRR.for_summary(held("1000", "1050", 90)) == %{
             irr: dec("0.218805"),
             mwr: dec("0.050000")
           }

    # Degenerate inputs stay nil, never a crash.
    assert IRR.for_summary(held("0", "1050", 90)) == %{irr: nil, mwr: nil}
  end

  # User story:
  # As the operator reading a window of a few days,
  # I want its money-weighted return solved for those days,
  # so that a year of such days, which no float or no reader can take, never
  # costs me the figure the window has.
  #
  # Acceptance criteria (ADR-0034 §2):
  # - Over 1 to 7 days without flows the MWR is the window's own move, to the
  #   sixth decimal, for a gain and a loss, small and large amounts alike.
  # - The irr is null above 1000 (100,000 % a year) and reads -0.999999 where
  #   it rounds to -1 or below the bracket's floor; solve/2 says the same.
  # - The MWR comes from the unrounded rate, over a long window too.
  # - Flows that several rates can solve get no rate the annual solve did not
  #   find: none is invented.
  describe "a window's own rate" do
    test "is the price move over one to seven days without flows" do
      for days <- 1..7,
          start <- ["1000", "900000", "250000000"],
          move <- ~w(0.018 0.025 0.13 1 9 -0.036 -0.05 -0.1 -0.29 -0.8 -0.99) do
        finish = start |> dec() |> Decimal.mult(Decimal.add(dec("1"), dec(move)))
        summary = held(start, Decimal.to_string(finish, :normal), days)

        assert {days, start, IRR.for_summary(summary).mwr} ==
                 {days, start, Decimal.round(dec(move), 6)}
      end
    end

    test "leaves the irr null above 1000 and at the floor below it" do
      # 1.13^(365/6) − 1 = 1693.1 a year; 0.7^(365/7) − 1 = −0.9999999916.
      assert IRR.for_summary(held("1000", "1130", 6)) == %{irr: nil, mwr: dec("0.130000")}

      assert IRR.for_summary(held("1000", "700", 7)) == %{
               irr: dec("-0.999999"),
               mwr: dec("-0.300000")
             }

      day = ~D[2026-01-01]
      gain = [cf(day, "-1000"), cf(Date.add(day, 6), "1130")]
      loss = [cf(day, "-1000"), cf(Date.add(day, 7), "700")]
      assert IRR.solve(gain) == {:error, :no_root}
      assert IRR.solve(loss) == {:ok, dec("-0.999999")}

      # Eightfold in a day is 8^365 a year, past what a float holds.
      assert IRR.for_summary(held("1000", "8000", 1)) == %{irr: nil, mwr: dec("7.000000")}
    end

    test "weighs the window's flows" do
      # 1000 for six days and 500 for the last two of them, at 13 % over the
      # window: 1000 × 1.13 + 500 × 1.13^(2/6) = 1650.790218...
      summary = %{
        held("1000", "1650.790219", 6)
        | series: [%{date: ~D[2026-01-05], flow: dec("500")}]
      }

      assert IRR.for_summary(summary) == %{irr: nil, mwr: dec("0.130000")}
    end

    test "is not derived from the rounded annual rate" do
      # Doubled in ten years: 7.1773 % a year, which rounded and compounded
      # again reads 0.999991.
      assert IRR.for_summary(held("1000", "2000", 3650)) == %{
               irr: dec("0.071773"),
               mwr: dec("1.000000")
             }
    end

    # The summary of a window of `days` days from 2026-01-01, whose value at
    # each day's end and whose flows are given by the day they start to hold.
    defp walked(days, values, flows) do
      dates = Enum.map(0..days, &Date.add(~D[2026-01-01], &1))

      {series, _value} =
        Enum.map_reduce(Enum.with_index(dates), "0", fn {date, day}, value ->
          value = Map.get(values, day, value)
          {%{date: date, value: dec(value), flow: dec(Map.get(flows, day, "0"))}, value}
        end)

      %{
        start_date: hd(dates),
        end_date: List.last(dates),
        start_value: dec("0"),
        end_value: List.last(series).value,
        series: series
      }
    end

    # Acceptance criterion (ADR-0034 §2: annualizing a short window explodes
    # the figure): a rate the annual solve cannot reach is stated for the
    # window only where the window held money on every one of its days. The
    # rate of three days compounded over the 352 without money is a return
    # nobody made.
    test "is null where the window held no money on some of its days" do
      # Bought three days before the end, up 6 %: 1.06^(355/3) - 1 = 986.
      late = walked(355, %{352 => "10000", 355 => "10600"}, %{352 => "10000"})
      assert IRR.for_summary(late) == %{irr: nil, mwr: nil}

      # Bought on day 4 and sold, its money gone, on day 7.
      closed =
        walked(355, %{4 => "10000", 7 => "0"}, %{4 => "10000", 7 => "-10600"})

      assert IRR.for_summary(closed) == %{irr: nil, mwr: nil}

      # Held to day 3 (+7 %), and again from day 352 (+8 %): the flows reach
      # from the first day to the last, the money does not.
      gap =
        walked(
          355,
          %{0 => "1000", 3 => "0", 352 => "10000", 355 => "10800"},
          %{0 => "1000", 3 => "-1070", 352 => "10000"}
        )

      assert IRR.for_summary(gap) == %{irr: nil, mwr: nil}

      # A loss of 30 % in three days: the year's rate is at the floor.
      lost = walked(355, %{352 => "10000", 355 => "7000"}, %{352 => "10000"})
      assert IRR.for_summary(lost) == %{irr: dec("-0.999999"), mwr: nil}

      # All the money may leave on the last day: it was in on every day.
      last_day = walked(6, %{0 => "1000", 6 => "0"}, %{0 => "1000", 6 => "-1130"})
      assert IRR.for_summary(last_day) == %{irr: nil, mwr: dec("0.130000")}
    end

    # Acceptance criterion: where the discounted flows sum to nothing before
    # the window's end, that sum is the solver's own remainder, a few 1e-8 to
    # either side of zero. Its sign decides nothing: at every price the same
    # question has the same answer.
    test "does not hang on the remainder the solver leaves" do
      # 1000 in, a part of it out after two days, the rest worthless after
      # four: the money that came back is all there was, so x per two days
      # solves it and the window reads x^2 - 1.
      for {out, mwr} <- [
            {"1050", "0.102500"},
            {"1100", "0.210000"},
            {"1120", "0.254400"},
            {"1130", "0.276900"},
            {"900", "-0.190000"},
            {"750", "-0.437500"},
            {"700", "-0.510000"}
          ] do
        window = walked(4, %{0 => "1000", 2 => "400", 4 => "0"}, %{0 => "1000", 2 => "-" <> out})
        assert {out, IRR.for_summary(window).mwr} == {out, dec(mwr)}
      end

      # 1000 at the open, sold and paid out on day 4 of 6. The year's rate of
      # each of these losses is under the floor, so each reads the floor.
      for out <- ["800", "790", "780", "770", "760", "750", "740", "730", "720", "700"] do
        paid_out = walked(6, %{0 => "1000", 4 => "0"}, %{0 => "1000", 4 => "-" <> out})
        assert {out, IRR.for_summary(paid_out)} == {out, %{irr: dec("-0.999999"), mwr: nil}}
      end
    end

    test "is null where several rates solve the flows" do
      # 1000 in, 1750 out after ten days, 1750 in again, 900 left: -71.9 %
      # and +734 % a year both solve it, and the annual solve finds neither.
      flows = [
        cf(~D[2025-01-01], "-1000"),
        cf(~D[2025-01-11], "1750"),
        cf(~D[2025-04-13], "-1750"),
        cf(~D[2025-06-30], "900")
      ]

      assert IRR.solve(flows) == {:error, :no_root}
    end
  end

  test "derives a cashflow vector from a summary with the series flow sign" do
    summary = %{
      start_date: ~D[2024-01-01],
      end_date: ~D[2024-12-31],
      start_value: dec("0"),
      end_value: dec("1100"),
      series: [
        %{date: ~D[2024-01-01], flow: dec("1000")},
        %{date: ~D[2024-06-01], flow: dec("0")}
      ]
    }

    # A +1000 inflow to the portfolio becomes a −1000 investor cashflow; the
    # end value is the terminal inflow. Zero-flow days are dropped.
    assert IRR.cashflows(summary) == [
             {~D[2024-01-01], dec("-1000")},
             {~D[2024-12-31], dec("1100")}
           ]

    assert IRR.for_summary(summary) == %{irr: dec("0.100000"), mwr: dec("0.100000")}
  end

  # Closing-act finding (risk-tier pass): a rate of exactly 0 % solved from
  # a float a hair below zero rounded to a signed zero and read "-0" on the
  # wire. A zero is a zero.
  test "a zero rate is never a signed zero" do
    rates = IRR.for_summary(held("1000", "1000", 10))

    assert Decimal.to_string(rates.irr, :normal) == "0.000000"
    assert Decimal.to_string(rates.mwr, :normal) == "0.000000"
  end

  # User story (E25 S4, G12):
  # As the operator whose stored history holds an amount beyond what the
  # solver's one float step can carry,
  # I want the IRR to be absent with its reason instead of failing the read,
  # so that every later performance read still renders.
  #
  # Acceptance criteria:
  # - An amount past the float range, either way, yields
  #   {:error, :amount_out_of_range} from solve/2, never a raise.
  # - Ordinary inputs solve as before, and the other degenerate cases name
  #   their own reason.
  test "an out-of-range amount yields nil with a reason, never a raise" do
    huge = [cf(~D[2024-01-01], "-1e400"), cf(~D[2025-01-01], "2e400")]
    tiny = [cf(~D[2024-01-01], "-1e-400"), cf(~D[2025-01-01], "1000")]

    for cashflows <- [huge, tiny] do
      assert IRR.solve(cashflows) == {:error, :amount_out_of_range}
    end

    assert {:ok, rate} = IRR.solve([cf(~D[2025-01-01], "-1000"), cf(~D[2026-01-01], "1100")])
    assert Decimal.equal?(rate, dec("0.1"))

    assert IRR.solve([cf(~D[2024-01-01], "-1000")]) == {:error, :too_few_cashflows}

    assert IRR.solve([cf(~D[2024-01-01], "-1000"), cf(~D[2025-01-01], "-1")]) ==
             {:error, :no_sign_change}
  end

  # User story:
  # As an operator whose book is large in a high-nominal currency,
  # I want the money-weighted return to read the rate its flows have,
  # so that a large portfolio never shows "n/a" where a smaller one with the
  # same flows shows a rate.
  #
  # Acceptance criteria (ADR-0034 amendment of 2026-10-02, #1031; risk-tier):
  # - Identity 2: flows whose largest amount runs to about 1e8 or 1e9 return
  #   the rate the same flows return at one millionth of the amounts, within
  #   the six-decimal rounding. Unscaled, the solver answers no_root for most
  #   of them, so removing the scaling turns this red (the mutation check).
  # - The portfolio and view read (`for_summary/2`) carries the same property.
  # - Identity 1: under a largest flow of one million nothing is scaled, so
  #   every fixture of this file, the walk's, the benchmark's and the trade
  #   return's keeps its rate byte for byte.
  # - Identity 3: no rate is ever at or below -1.
  describe "large flows (ADR-0034 amendment 2026-10-02)" do
    defp synthetic_flows(i, base) do
      d0 = ~D[2020-01-01]
      b = Decimal.add(dec(base), Decimal.mult(dec("3.7"), i))

      [
        {d0, Decimal.negate(b)},
        {Date.add(d0, 90 + i), Decimal.negate(Decimal.add(Decimal.mult(b, dec("0.3")), i))},
        {Date.add(d0, 400 + 3 * i), Decimal.add(Decimal.mult(b, dec("0.2")), 7 * i)},
        {Date.add(d0, 700 + 5 * i), Decimal.negate(Decimal.mult(b, dec("0.1")))},
        {Date.add(d0, 1100 + 11 * i),
         Decimal.mult(b, Decimal.add(dec("1.4"), Decimal.div(i, 100)))}
      ]
    end

    defp times(flows, factor),
      do: Enum.map(flows, fn {date, amount} -> {date, Decimal.mult(amount, dec(factor))} end)

    defp within_rounding?(a, b),
      do: Decimal.compare(Decimal.abs(Decimal.sub(a, b)), dec("0.000001")) != :gt

    test "flows at about 1e8 and 1e9 solve to their millionth's rate" do
      for base <- ["100", "1000"], i <- 1..40 do
        small = synthetic_flows(i, base)
        assert {:ok, small_rate} = IRR.solve(small)
        assert {:ok, large_rate} = IRR.solve(times(small, "1000000")), "case #{base}/#{i}"
        assert within_rounding?(large_rate, small_rate), "case #{base}/#{i}"
      end
    end

    test "a large portfolio's money-weighted return reads the same rate" do
      summary = fn factor ->
        %{
          start_date: ~D[2021-01-01],
          end_date: ~D[2024-06-30],
          start_value: Decimal.mult(dec("4000"), dec(factor)),
          end_value: Decimal.mult(dec("6100"), dec(factor)),
          series: [
            %{date: ~D[2022-03-01], flow: Decimal.mult(dec("1200"), dec(factor))},
            %{date: ~D[2023-05-15], flow: Decimal.mult(dec("-300"), dec(factor))}
          ]
        }
      end

      small = IRR.for_summary(summary.("1"))
      assert %{irr: %Decimal{}, mwr: %Decimal{}} = small

      for factor <- ["100000", "1000000"], figure <- [:irr, :mwr] do
        assert %Decimal{} = large = IRR.for_summary(summary.(factor))[figure], "factor #{factor}"
        assert within_rounding?(large, small[figure]), "#{figure}, factor #{factor}"
      end
    end

    test "flows up to a largest amount of one million are not scaled" do
      # The rate is scale-free, so no solved figure can tell whether flows
      # were scaled: the threshold and the places are pinned on scaled/1.
      at_threshold = [cf(~D[2025-01-01], "-1000000"), cf(~D[2026-01-01], "123.456")]
      assert IRR.scaled(at_threshold) == at_threshold

      # One cent above it, the largest flow becomes exactly one million.
      assert [{_, largest}, _] =
               IRR.scaled([cf(~D[2025-01-01], "-1000000.01"), cf(~D[2026-01-01], "1")])

      assert Decimal.equal?(largest, dec("-1000000"))

      # A flow keeps 18 places after scaling: beside a largest flow of 1e12
      # (a factor of 1e-6), 1.23456789012345678901 reads 0.000001234567890123.
      assert [_, {_, small}] =
               IRR.scaled([
                 cf(~D[2025-01-01], "-1e12"),
                 cf(~D[2026-01-01], "1.23456789012345678901")
               ])

      assert Decimal.to_string(small, :normal) == "0.000001234567890123"

      # At a largest flow of exactly one million the flows go in as they are.
      flows = [cf(~D[2025-01-01], "-1000000"), cf(~D[2026-01-01], "1000000")]
      assert IRR.solve(flows) == {:ok, Decimal.round(dec("0"), 6)}

      flows = [cf(~D[2025-01-01], "-500000"), cf(~D[2026-01-01], "550000")]
      assert IRR.solve(flows) == {:ok, dec("0.100000")}
    end

    test "a large flow next to a vanishing one never raises" do
      # Scaled to a largest flow of one million, the 1e-290 cashflow falls
      # far below the float range; it is negligible, never a raise.
      flows = [
        cf(~D[2025-01-01], "-1e290"),
        cf(~D[2025-06-01], "1e-290"),
        cf(~D[2026-01-01], "1.1e290")
      ]

      assert IRR.solve(flows) == {:ok, dec("0.100000")}
    end

    test "no rate is ever at or below -1" do
      # Two years at -99.99 % a year compound to a period rate a hair above
      # -1, which six decimals round to -1.000000.
      assert IRR.for_summary(held("1000", "0.00001", 730)) == %{
               irr: dec("-0.999900"),
               mwr: dec("-0.999999")
             }

      # Nor does it take a rate that low: a ten-year window at -80 % a year compounds
      # to 0.2^10 - 1, which also rounds to -1.000000. The period figure reads
      # the floor, and the payload's computation basis says so.
      assert IRR.for_summary(held("1000", "0.0001024", 3650)) == %{
               irr: dec("-0.800000"),
               mwr: dec("-0.999999")
             }
    end
  end
end
