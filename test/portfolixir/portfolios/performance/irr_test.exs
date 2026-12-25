defmodule Portfolixir.Portfolios.Performance.IRRTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Portfolios.Performance.IRR

  defp dec(value), do: Decimal.new(value)
  defp cf(date, amount), do: {date, dec(amount)}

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

  # The two rates of a summary; why there is no mwr has its own cases.
  defp rates(summary), do: summary |> IRR.for_summary() |> Map.take([:irr, :mwr])

  # User story (#568, ADR-0034):
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want the money-weighted return (IRR) of my dated deposits and
  # withdrawals solved by Newton's method from the guess 0.1, with a bracketed
  # bisection on (-0.999999, +10] behind it,
  # so that I see how their timing affected the outcome, the figure matches
  # Excel's XIRR (both float64), and a root the bracket cannot see is still
  # found.
  #
  # Acceptance criteria:
  # - The rate solves the sum of cf / (1 + r)^(days / 365) to six decimals.
  test "solves dated cashflows to their yearly rate" do
    for {name, flows, rate} <- [
          {"a tenth over 365 days", [{~D[2025-01-01], "-1000"}, {~D[2026-01-01], "1100"}],
           "0.100000"},
          # Bisection in Python.
          {"flows in and out over a year",
           [
             {~D[2024-01-01], "-10000"},
             {~D[2024-03-01], "-2000"},
             {~D[2024-07-01], "3000"},
             {~D[2025-01-01], "12000"}
           ], "0.292517"},
          # The example of Excel's XIRR documentation, solved again by Newton
          # and by bisection.
          {"the XIRR reference example",
           [
             {~D[2008-01-01], "-10000"},
             {~D[2008-03-01], "2750"},
             {~D[2008-10-30], "4250"},
             {~D[2009-02-15], "3250"},
             {~D[2009-04-01], "2750"}
           ], "0.373363"},
          # The NPV is negative at both ends of the bracket and has two roots
          # between them, 0.237339 and 1.091886: only Newton reaches one, the
          # nearer to its guess.
          {"two roots the bracket cannot see",
           [{~D[2024-01-01], "-1000"}, {~D[2024-07-01], "2550"}, {~D[2024-12-31], "-1600"}],
           "0.237339"},
          # 100 grows to 5000 in 365 days: 49, beyond the bracket's +10, so
          # again only Newton reaches it.
          {"a root far above the bracket", [{~D[2024-01-01], "-100"}, {~D[2024-12-31], "5000"}],
           "49.000000"},
          # 8208.20 / 8.20 - 1: the highest rate that is still a return.
          {"a yearly rate of 1000", [{~D[2025-01-01], "-8.20"}, {~D[2026-01-01], "8208.20"}],
           "1000.000000"},
          # Newton's first step from 0.1 leaves the range: only the bisection
          # reaches the rate.
          {"nine tenths lost in a year", [{~D[2025-01-01], "-1000"}, {~D[2026-01-01], "100"}],
           "-0.900000"},
          # 0.7^(365/7) - 1 = -0.9999999916, which six decimals round to -1.
          {"a year's rate at the floor", [{~D[2026-01-01], "-1000"}, {~D[2026-01-08], "700"}],
           "-0.999999"}
        ] do
      assert {name, IRR.solve(for {date, amount} <- flows, do: cf(date, amount))} ==
               {name, {:ok, dec(rate)}}
    end
  end

  # User story (ADR-0034; E25 S4, G12):
  # As the operator whose history holds flows no rate solves, or an amount
  # beyond what the solver's one float step can carry,
  # I want the IRR to be absent with its reason instead of failing the read,
  # so that no rate is invented and every later performance read still
  # renders.
  test "names why there is no rate, never a raise and never a guess" do
    day = ~D[2024-06-01]

    for {name, flows, opts, reason} <- [
          {"no flow", [], [], :too_few_cashflows},
          {"one flow", [{day, "-1000"}], [], :too_few_cashflows},
          {"only money in", [{day, "-1000"}, {~D[2025-01-01], "-1"}], [], :no_sign_change},
          {"only money out", [{day, "1000"}, {~D[2025-01-01], "500"}], [], :no_sign_change},
          # One day gives money no time to weight: the NPV is constant in r,
          # so when it nets to zero every rate solves it and Newton would hand
          # back its guess; a non-zero constant has no root at all.
          {"one day, netting to zero", [{day, "-1000"}, {day, "1000"}], [], :single_date},
          {"one day, not netting to zero", [{day, "-1000"}, {day, "1200"}], [], :single_date},
          # At the bracket's lower end sixty years of 0.000001 underflow
          # float64 and the division raises. The empty budget keeps Newton
          # from solving these flows first.
          {"a bracket end that underflows", [{~D[1970-01-01], "-1000"}, {~D[2030-01-01], "500"}],
           [max_iterations: 0], :no_root},
          # The root is 0.2, away from Newton's guess and from the bracket's
          # middle, so one step reaches it in neither.
          {"a budget too small", [{~D[2024-01-01], "-1000"}, {~D[2024-12-31], "1200"}],
           [max_iterations: 1, tolerance: 1.0e-12], :no_root},
          # The bisection reaches -0.9 in 38 steps, 23 into the lower half and 15
          # into the upper: the budget counts both.
          {"a budget the bisection uses up", [{~D[2025-01-01], "-1000"}, {~D[2026-01-01], "100"}],
           [max_iterations: 30], :no_root},
          # 1.01911^365 - 1 = 1000.6 a year.
          {"a yearly rate just above 1000", [{day, "-1000"}, {~D[2024-06-02], "1019.11"}], [],
           :no_root},
          # -71.9 % and +734 % a year both solve these; the annual solve
          # finds neither.
          {"several rates",
           [
             {~D[2025-01-01], "-1000"},
             {~D[2025-01-11], "1750"},
             {~D[2025-04-13], "-1750"},
             {~D[2025-06-30], "900"}
           ], [], :no_root},
          {"amounts past the float range", [{day, "-1e400"}, {~D[2025-01-01], "2e400"}], [],
           :amount_out_of_range},
          {"an amount below the float range", [{day, "-1e-400"}, {~D[2025-01-01], "1000"}], [],
           :amount_out_of_range}
        ] do
      assert {name, IRR.solve(for({date, amount} <- flows, do: cf(date, amount)), opts)} ==
               {name, {:error, reason}}
    end
  end

  # User story (ADR-0034 §2):
  # As the operator reading a window's money-weighted return,
  # I want the rate per year and the same rate over the window's own days,
  # so that a year of such days, which no float or no reader can take, never
  # costs me the figure the window has.
  #
  # Acceptance criteria:
  # - Over 365 days the two are one rate.
  # - The irr is null above 1000 (100,000 % a year); neither figure is ever at
  #   or below -1: each reads -0.999999 where it rounds there.
  # - The window's rate comes from the unrounded yearly one.
  # - A rate of exactly 0 is no signed zero, which would read "-0" on the
  #   wire.
  # - A window that opens on nothing has neither.
  test "states a window's rate per year and over its own days" do
    for {name, start, finish, days, irr, mwr} <- [
          {"365 days", "1000", "1100", 365, "0.100000", "0.100000"},
          # 1.05^(365/90) - 1 = 0.218805.
          {"a quarter", "1000", "1050", 90, "0.218805", "0.050000"},
          {"unchanged", "1000", "1000", 10, "0.000000", "0.000000"},
          # Doubled in ten years: 7.1773 % a year, which rounded and
          # compounded again reads 0.999991.
          {"ten years, doubled", "1000", "2000", 3650, "0.071773", "1.000000"},
          # 1.13^(365/6) - 1 = 1693.1 a year.
          {"six days at 13 %", "1000", "1130", 6, nil, "0.130000"},
          # Eightfold in a day is 8^365 a year, past what a float holds.
          {"a day, eightfold", "1000", "8000", 1, nil, "7.000000"},
          # 0.7^(365/7) - 1 = -0.9999999916.
          {"seven days at -30 %", "1000", "700", 7, "-0.999999", "-0.300000"},
          # Two years at -99.99 % a year compound to a hair above -1.
          {"two years at -99.99 %", "1000", "0.00001", 730, "-0.999900", "-0.999999"},
          # Ten years at -80 % a year: 0.2^10 - 1 rounds to -1 as well.
          {"ten years at -80 %", "1000", "0.0001024", 3650, "-0.800000", "-0.999999"},
          {"nothing at the open", "0", "1050", 90, nil, nil}
        ] do
      assert {name, rates(held(start, finish, days))} ==
               {name, %{irr: irr && dec(irr), mwr: mwr && dec(mwr)}}
    end
  end

  # User story:
  # As the operator reading a window of a few days,
  # I want its money-weighted return solved for those days,
  # so that a year of such days never costs me the figure the window has.
  #
  # Acceptance criteria (ADR-0034 §2):
  # - Over 1 to 7 days without flows the MWR is the window's own move, to the
  #   sixth decimal, for a gain and a loss, small and large amounts alike.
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

    test "weighs the window's flows" do
      # 1000 for six days and 500 for the last two of them, at 13 % over the
      # window: 1000 × 1.13 + 500 × 1.13^(2/6) = 1650.790218...
      summary = %{
        held("1000", "1650.790219", 6)
        | series: [%{date: ~D[2026-01-05], flow: dec("500")}]
      }

      assert rates(summary) == %{irr: nil, mwr: dec("0.130000")}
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

    # User story (#1670, ADR-0034, amendment of 2026-12-24):
    # As the operator reading a period under a year in which my money was
    # there for a few days,
    # I want no money-weighted return for it, and the reason,
    # so that three days at 1 % never stand as +224.6 %.
    #
    # Acceptance criteria:
    # - Without money on more than one in twenty of its days a window under a
    #   year has no mwr, for a gain and a loss, wherever those days lie, and
    #   its reason is days_without_money. Its irr is the one it was.
    # - Up to one day in twenty takes no figure away.
    # - A window of a year or more, a calendar year included, keeps its mwr.
    test "is null where the window held no money on more than one day in twenty" do
      for {name, days, values, flows, mwr, reason} <- [
            {"money in three days before the end", 355, %{352 => "1000", 355 => "1010"},
             %{352 => "1000"}, nil, :days_without_money},
            {"the same with a loss", 355, %{352 => "1000", 355 => "990"}, %{352 => "1000"}, nil,
             :days_without_money},
            {"paid out after three days", 355, %{0 => "1000", 3 => "0"},
             %{0 => "1000", 3 => "-1010"}, nil, :days_without_money},
            {"fifty days between a sale and a purchase", 355,
             %{0 => "1000", 100 => "0", 150 => "1050", 355 => "1155"},
             %{0 => "1000", 100 => "-1050", 150 => "1050"}, nil, :days_without_money},
            {"fifty days below zero between them", 355,
             %{0 => "1000", 100 => "-1", 150 => "1050", 355 => "1155"},
             %{0 => "1000", 100 => "-1051", 150 => "1051"}, nil, :days_without_money},
            {"the day before the first deposit", 355, %{1 => "1000", 355 => "1100"},
             %{1 => "1000"}, "0.100296", nil},
            {"the day between a sale and a purchase", 355,
             %{0 => "1000", 100 => "0", 101 => "1050", 355 => "1155"},
             %{0 => "1000", 100 => "-1050", 101 => "1050"}, "0.155474", nil},
            {"one day in twenty", 20, %{1 => "1000", 20 => "1100"}, %{1 => "1000"}, "0.105532",
             nil},
            {"one day in nineteen", 19, %{1 => "1000", 19 => "1100"}, %{1 => "1000"}, nil,
             :days_without_money},
            {"one day in twenty-five, the year's rate above 1000", 25,
             %{1 => "1000", 25 => "1600"}, %{1 => "1000"}, "0.631642", nil},
            {"the longest window under a year", 363, %{360 => "1000", 363 => "1010"},
             %{360 => "1000"}, nil, :days_without_money},
            {"a calendar year", 364, %{361 => "1000", 364 => "1010"}, %{361 => "1000"},
             "2.344465", nil}
          ] do
        read = IRR.for_summary(walked(days, values, flows))

        assert {name, read.mwr && Decimal.to_string(read.mwr), read.mwr_reason} ==
                 {name, mwr, reason}
      end
    end

    # User story (#1710, ADR-0034, amendment of 2026-12-25):
    # As the operator reading a period that opens with an overdraft,
    # I want the debt among the flows, as money I had received,
    # so that a period that made money never reads as a loss.
    #
    # Acceptance criteria:
    # - An opening value below zero is the mirror of one above it. What is paid in
    #   on the first day pays it back.
    # - A period that opens below zero has neither figure where more than one in
    #   twenty of its days were without money, whatever its length: their rate is
    #   the debt's, and a debt that grew would read as a gain.
    # - One that opens above zero keeps the irr it had.
    #
    # The rates are the roots of the flows, worked out in decimals.
    test "an opening value below zero is money received" do
      grown = %{0 => "-900", 365 => "-950"}

      for {name, start, days, values, flows, read} <- [
            # 900 - 1,792.20 - 538.70 / 1.400195^(2/3) - 810 / 1.400195
            #   + 2,661.92 / 1.400195 = 0
            {"an overdraft repaid on the first day", "-900", 3,
             %{0 => "1150.20", 1 => "1169.34", 2 => "1761.92", 3 => "2661.92"},
             %{0 => "1792.20", 2 => "538.70", 3 => "810"}, {nil, "0.400195", nil}},
            {"the same over a year", "-100", 365, %{0 => "1000", 365 => "1100"}, %{0 => "1100"},
             {"0.100000", "0.100000", nil}},
            {"repaid on day 18 of a year", "-100", 365,
             %{0 => "-100", 18 => "1000", 365 => "1100"}, %{18 => "1100"},
             {"0.106032", "0.106032", nil}},
            {"repaid on day 19", "-100", 365, %{0 => "-100", 19 => "1000", 365 => "1100"},
             %{19 => "1100"}, {nil, nil, :days_without_money}},
            {"a debt that grew for a year", "-900", 365, grown, %{},
             {nil, nil, :days_without_money}},
            {"the same from an opening value of zero", "0", 365, grown, %{0 => "-900"},
             {"0.055556", "0.055556", nil}}
          ] do
        window = %{walked(days, values, flows) | start_value: dec(start)}
        %{irr: irr, mwr: mwr, mwr_reason: reason} = IRR.for_summary(window)
        written = &(&1 && Decimal.to_string(&1))
        assert {name, {written.(irr), written.(mwr), reason}} == {name, read}
      end
    end

    # The irr of such a window is the year's rate, as it always was.
    test "days without money leave the irr as it was" do
      late = walked(355, %{352 => "1000", 355 => "1010"}, %{352 => "1000"})
      assert IRR.for_summary(late).irr == dec("2.355576")
    end

    test "names why there is no mwr" do
      for {reason, summary} <- [
            too_few_cashflows: %{held("0", "0", 90) | end_value: nil},
            no_sign_change: held("1000", "0", 90),
            single_date: %{held("1000", "1100", 90) | end_date: ~D[2026-01-01]},
            amount_out_of_range: held("1e400", "2e400", 90),
            days_without_money: walked(6, %{0 => "1000", 4 => "0"}, %{0 => "1000", 4 => "-1000"})
          ] do
        read = IRR.for_summary(summary)
        assert {read.mwr, read.mwr_reason} == {nil, reason}
      end

      assert IRR.for_summary(held("1000", "1050", 90)).mwr_reason == nil
    end

    # Acceptance criterion (ADR-0034 §2: annualizing a short window explodes
    # the figure): a rate the annual solve cannot reach is stated for the
    # window only where the window held money on its days, one in twenty set
    # aside. The rate of three days compounded over the 352 without money is
    # a return nobody made.
    test "is null where the window held no money on some of its days" do
      # Bought three days before the end, up 6 %: 1.06^(355/3) - 1 = 986.
      late = walked(355, %{352 => "10000", 355 => "10600"}, %{352 => "10000"})
      assert rates(late) == %{irr: nil, mwr: nil}

      # Bought on day 4 and sold, its money gone, on day 7.
      closed =
        walked(355, %{4 => "10000", 7 => "0"}, %{4 => "10000", 7 => "-10600"})

      assert rates(closed) == %{irr: nil, mwr: nil}

      # Held to day 3 (+7 %), and again from day 352 (+8 %): the flows reach
      # from the first day to the last, the money does not.
      gap =
        walked(
          355,
          %{0 => "1000", 3 => "0", 352 => "10000", 355 => "10800"},
          %{0 => "1000", 3 => "-1070", 352 => "10000"}
        )

      assert rates(gap) == %{irr: nil, mwr: nil}

      # A loss of 30 % in three days: the year's rate is at the floor.
      lost = walked(355, %{352 => "10000", 355 => "7000"}, %{352 => "10000"})
      assert rates(lost) == %{irr: dec("-0.999999"), mwr: nil}

      # All the money may leave on the last day: it was in on every day.
      last_day = walked(6, %{0 => "1000", 6 => "0"}, %{0 => "1000", 6 => "-1130"})
      assert rates(last_day) == %{irr: nil, mwr: dec("0.130000")}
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
        assert {out, rates(paid_out)} == {out, %{irr: dec("-0.999999"), mwr: nil}}
      end
    end
  end

  # User story (#568, ADR-0034 §2):
  # As a local portfolio maintainer,
  # I want the rates solved from the flows and values the chart shows,
  # so that IRR and MWR describe the same money as the series beside them.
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

    assert rates(summary) == %{irr: dec("0.100000"), mwr: dec("0.100000")}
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

    test "solve to their millionth's rate, through solve/2 and a summary alike" do
      for base <- ["100", "1000"], i <- 1..40 do
        small = synthetic_flows(i, base)
        assert {:ok, small_rate} = IRR.solve(small)
        assert {:ok, large_rate} = IRR.solve(times(small, "1000000")), "case #{base}/#{i}"
        assert within_rounding?(large_rate, small_rate), "case #{base}/#{i}"
      end

      # The portfolio and view read, with a value at the window's open.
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
  end
end
