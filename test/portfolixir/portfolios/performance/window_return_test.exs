defmodule Portfolixir.Portfolios.Performance.WindowReturnTest do
  # Sprint 25 Lane S, S1 (ADR-0055 §3, the plan's D-3): one function for a
  # window's price return in EUR, from stored closes and stored EUR-hub
  # rates. S2 (what a sale missed) and F2 (prediction resolution) both call
  # it, so the two cannot drift. Risk tier (ADR-0036): every figure below is
  # an exact Decimal derived by hand in the comments, at Decimal's default
  # context (34 significant digits, half-up: IEEE 754 decimal128), and the
  # window is checked at a moving rate (the plan's D-8.3).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2, put_rate!: 3, split!: 3]

  alias Portfolixir.Portfolios.Performance.Benchmark
  alias Portfolixir.Portfolios.Performance.WindowReturn
  alias Portfolixir.Portfolios.Performance.WindowSeries

  defp d(value), do: Decimal.new(value)

  defp quoted!(name, currency, closes) do
    security = create_security!(name: name, ticker: nil, currency: currency)
    put_quotes!(security, closes)
    security
  end

  # User story (S1, ADR-0055 §3):
  # As the agent reading what a call or a sale was measured against,
  # I want a EUR security's window return from its stored closes,
  # so that the figure is the close-to-close move and names the closes used.
  #
  # Acceptance criteria:
  # - The start is the last close on or before the start date, the end the
  #   last close on or before the end date; each names the date it stands
  #   for and the date of the close itself.
  # - A EUR close converts at exactly 1; the return is end / start - 1.
  test "a EUR security: the close-to-close return at a rate of exactly 1" do
    # The start date (a Saturday) has no close of its own: Friday's stands
    # for it. 100 -> 125 is 125 / 100 - 1 = 0.25.
    security = quoted!("Euro Fund", "EUR", [{~D[2026-03-06], "100"}, {~D[2026-06-01], "125"}])

    assert {:ok, result} = WindowReturn.price_return(security, ~D[2026-03-07], ~D[2026-06-01])

    assert result.security_id == security.id
    assert result.currency_code == "EUR"

    assert result.start.stands_for == ~D[2026-03-07]
    assert result.start.date == ~D[2026-03-06]
    assert_decimal(result.start.close, "100")
    assert_decimal(result.start.stored_close, "100")
    assert_decimal(result.start.fx_rate, "1")
    assert_decimal(result.start.eur_value, "100")

    assert result.end.stands_for == ~D[2026-06-01]
    assert result.end.date == ~D[2026-06-01]
    assert_decimal(result.end.close, "125")
    assert_decimal(result.end.eur_value, "125")

    assert_decimal(result.return, "0.25")
  end

  # User story (S1, ADR-0055 §3 "Currency", and the plan's D-8.3: every money
  # identity at a moving rate):
  # As the agent scoring a call on a security quoted in another currency,
  # I want the start close converted at the start's rate and the end close at
  # the end's,
  # so that the figure compares what I hold in EUR, not what the ticker shows.
  #
  # Acceptance criteria:
  # - fx_rate is EUR per one unit of the close's currency, 1 / the stored
  #   EUR-hub rate; it and eur_value are shown at 34 significant digits.
  # - The return is one division of exact products, (end close x start hub) /
  #   (start close x end hub) - 1, rounded once to 34 digits, so two identical
  #   moves in one currency read returns equal to the last digit and an
  #   excess of exactly 0 is never a 1E-33 hit.
  # - A pence quote reads through GBP x 100; the factor cancels.
  test "each close converts at its own date's rate, the return in one division" do
    rows = [
      # +20 % in USD while the euro rises: 100 x 0.8 = 80, 120 x 0.625 = 75;
      # 75 / 80 - 1. One rate for both ends would read +0.2.
      %{
        name: "a euro that rises more than the close",
        currency: "USD",
        closes: {"100", "120"},
        hub: {"USD", "1.25", "1.60"},
        fx_rates: {"0.8", "0.625"},
        eur_values: {"80", "75"},
        return: "-0.0625"
      },
      # (130 x 1.1) / (100 x 1.2) = 143 / 120 = 1.191666... rounded once
      # half-up reads ...667; the quotient of the two EUR values below reads
      # ...666.
      %{
        name: "rates whose inverse does not end",
        currency: "USD",
        closes: {"100", "130"},
        hub: {"USD", "1.1", "1.2"},
        fx_rates:
          {"0.9090909090909090909090909090909091", "0.8333333333333333333333333333333333"},
        eur_values:
          {"90.90909090909090909090909090909091", "108.3333333333333333333333333333333"},
        return: "0.191666666666666666666666666666667"
      },
      # Two +10 % moves at one rate pair: (135.3 x 1.07) / (123 x 1.13) and
      # (18.7 x 1.07) / (17 x 1.13) are both 1.1 x 1.07 / 1.13. Through the
      # rounded inverse rates they read ...390 and ...389.
      %{
        name: "a stock up a tenth",
        currency: "USD",
        closes: {"123", "135.3"},
        hub: {"USD", "1.07", "1.13"},
        fx_rates:
          {"0.9345794392523364485981308411214953", "0.8849557522123893805309734513274336"},
        eur_values:
          {"114.9532710280373831775700934579439", "119.7345132743362831858407079646018"},
        return: "0.041592920353982300884955752212389"
      },
      %{
        name: "its index up a tenth",
        currency: "USD",
        closes: {"17", "18.7"},
        hub: {"USD", "1.07", "1.13"},
        fx_rates:
          {"0.9345794392523364485981308411214953", "0.8849557522123893805309734513274336"},
        eur_values:
          {"15.88785046728971962616822429906542", "16.54867256637168141592920353982301"},
        return: "0.041592920353982300884955752212389"
      },
      # 85 and 88 pence per EUR: (1100 x 85) / (1000 x 88) - 1.
      %{
        name: "a pence quote",
        currency: "GBX",
        closes: {"1000", "1100"},
        hub: {"GBP", "0.85", "0.88"},
        fx_rates:
          {"0.01176470588235294117647058823529412", "0.01136363636363636363636363636363636"},
        eur_values: {"11.76470588235294117647058823529412", "12.5"},
        return: "0.0625"
      }
    ]

    # Each row reads a week of its own, so no row carries another's rate.
    for {row, week} <- Enum.with_index(rows) do
      {from, to} = {Date.add(~D[2019-03-04], 7 * week), Date.add(~D[2019-06-03], 7 * week)}
      {start_close, end_close} = row.closes
      {hub_currency, start_hub, end_hub} = row.hub
      put_rate!(hub_currency, from, start_hub)
      put_rate!(hub_currency, to, end_hub)
      security = quoted!(row.name, row.currency, [{from, start_close}, {to, end_close}])

      assert {:ok, read} = WindowReturn.price_return(security, from, to), row.name

      assert %{
               fx_rates: {digits(read.start.fx_rate), digits(read.end.fx_rate)},
               eur_values: {digits(read.start.eur_value), digits(read.end.eur_value)},
               return: digits(read.return)
             } == Map.take(row, [:fx_rates, :eur_values, :return]),
             "#{row.name}: #{inspect(read)}"
    end
  end

  # User story (S1, ADR-0055 §3 "Currency", "as valuation does", and
  # "unresolved ... no_fx_rate"):
  # As the operator reading a weekend or holiday close,
  # I want the conversion to use the most recent stored rate on or before the
  # close's date, as the daily valuation walk does, and never a later one,
  # so that a day without an ECB fixing converts as my holdings do and a
  # close without a rate is never measured at a guessed one.
  test "a close converts at the last rate stored by its date, or not at all" do
    for {name, currency, rates, answer} <- [
          # The start close's day has no rate; the Friday before it has:
          # (110 x 10) / (100 x 12.5) - 1.
          {"a rate three days before the start close", "SEK",
           [{~D[2019-03-01], "10"}, {~D[2019-06-03], "12.5"}], {:ok, "-0.12"}},
          # Carried forward to the end close, it cancels: 110 / 100 - 1.
          {"one rate, on the start close's day", "DKK", [{~D[2019-03-04], "7.5"}], {:ok, "0.1"}},
          {"a rate only after the start close", "PLN", [{~D[2019-03-05], "4.3"}],
           {:error, :no_fx_rate}},
          {"no rate at all", "HUF", [], {:error, :no_fx_rate}}
        ] do
      for {date, rate} <- rates, do: put_rate!(currency, date, rate)
      security = quoted!(name, currency, [{~D[2019-03-04], "100"}, {~D[2019-06-03], "110"}])

      read =
        with {:ok, read} <- WindowReturn.price_return(security, ~D[2019-03-04], ~D[2019-06-03]),
             do: {:ok, digits(read.return)}

      assert {name, read} == {name, answer}
    end
  end

  # User story (S1, ADR-0055 §3 "Staleness", "no_start_close",
  # "no_end_close"):
  # As the agent reading a call on a security whose quotes stopped or never
  # started,
  # I want a close more than 7 calendar days before the date it stands for
  # treated as no close, and a missing close named on the side it is missing
  # from,
  # so that a stale price never resolves a call and the reason says what to
  # fetch.
  #
  # Acceptance criteria:
  # - A close 7 days before the date is accepted; 8 days before is refused.
  # - A close dated after the date asked for never stands for it.
  # - With no close at all the start is named: it is checked first.
  # - An end before the start is no window.
  test "which close stands for a date, and why none does" do
    both = [{~D[2026-03-02], "100"}, {~D[2026-06-01], "110"}]

    for {name, closes, from, to, answer} <- [
          {"a start 7 days after its close", both, ~D[2026-03-09], ~D[2026-06-01],
           {~D[2026-03-02], ~D[2026-06-01]}},
          {"a start 8 days after its close", both, ~D[2026-03-10], ~D[2026-06-01],
           :no_start_close},
          {"an end 7 days after its close", both, ~D[2026-03-02], ~D[2026-06-08],
           {~D[2026-03-02], ~D[2026-06-01]}},
          {"an end 8 days after its close", both, ~D[2026-03-02], ~D[2026-06-09], :no_end_close},
          {"an end the day before its close", both, ~D[2026-03-02], ~D[2026-05-31],
           :no_end_close},
          {"a start the day before its close", both, ~D[2026-03-01], ~D[2026-06-01],
           :no_start_close},
          {"no close at all", [], ~D[2026-03-02], ~D[2026-06-01], :no_start_close},
          {"an end before the start", both, ~D[2026-03-02], ~D[2026-03-01], :invalid_window}
        ] do
      read =
        case WindowReturn.price_return(quoted!(name, "EUR", closes), from, to) do
          {:ok, read} ->
            assert {read.start.stands_for, read.end.stands_for} == {from, to}, name
            {read.start.date, read.end.date}

          {:error, reason} ->
            reason
        end

      assert {name, read} == {name, answer}
    end

    # The close lookup on its own, by the same rule.
    security = quoted!("Looked Up", "EUR", both)
    assert {:ok, close} = WindowReturn.close_on_or_before(security, ~D[2026-03-09])
    assert close.date == ~D[2026-03-02]
    assert_decimal(close.close, "100")
    assert {:error, :no_close} = WindowReturn.close_on_or_before(security, ~D[2026-03-10])
  end

  # User story (S1, the benchmark comparison's price rule, ADR-0046):
  # As the agent reading a return across a stored close of 0,
  # I want a close that is not positive treated as no close,
  # so that a legacy zero row never divides or reads as a 100 % loss.
  test "a stored close that is not positive is no close" do
    security = quoted!("Zero Row", "EUR", [{~D[2026-03-02], "100"}, {~D[2026-06-01], "120"}])
    store_close!(security, ~D[2026-03-03], "0")

    # The zero on 03-03 is skipped: 03-02's 100 stands for 03-04.
    assert {:ok, result} = WindowReturn.price_return(security, ~D[2026-03-04], ~D[2026-06-01])
    assert result.start.date == ~D[2026-03-02]
    assert_decimal(result.return, "0.2")
  end

  # User story (S1, ADR-0028 §2, the current display basis; #1421):
  # As the operator of a security that split inside the window,
  # I want both closes read in the current display basis,
  # so that a 2:1 split is not a 50 % loss.
  #
  # Acceptance criteria:
  # - A manual (raw) close before the split is divided by its ratio; the
  #   stored value stays named beside it.
  # - A ratio that does not terminate folds into the one division: computed on
  #   the rounded 100 / 3 the return misses the exact figure in the last
  #   digits, and a crash list ranks two equal falls apart.
  test "a split inside the window: both closes in the current display basis" do
    put_rate!("USD", ~D[2019-04-08], "1.07")
    put_rate!("USD", ~D[2019-07-08], "1.13")

    for {name, currency, ratio, {stored, display}, last, return} <- [
          # 200 / 2 = 100; 110 / 100 - 1.
          {"2:1", "EUR", {2, 1}, {"200", "100"}, "110", "0.1"},
          # (30 x 3 x 1.07) / (100 x 1 x 1.13) - 1 = 96.3 / 113 - 1.
          {"3:1", "USD", {3, 1}, {"100", "33.33333333333333333333333333333333"}, "30",
           "-0.1477876106194690265486725663716814"}
        ] do
      security = quoted!(name, currency, [{~D[2019-04-08], stored}, {~D[2019-07-08], last}])
      world = base_world(name: "Split #{name}")
      buy!(world, security, quantity: "3", price: stored, date: ~D[2019-04-08])
      split!(security, ~D[2019-05-06], ratio)

      assert {:ok, read} = WindowReturn.price_return(security, ~D[2019-04-08], ~D[2019-07-08])

      assert {name, digits(read.start.stored_close), digits(read.start.close),
              digits(read.return)} ==
               {name, stored, display, return}
    end
  end

  # User story (ADR-0028 §2, ADR-0061 §6.4):
  # As the operator whose shares were merged into fewer, or split on the very
  # day a window starts or ends,
  # I want both closes in the current display basis there too,
  # so that neither reads as a jump or a crash.
  #
  # Acceptance criteria:
  # - A reverse split raises the closes before it.
  # - A split on the start day divides an earlier close that stands for that
  #   day, and leaves the day's own close, traded after the split, as it is.
  test "a reverse split, and a split on either edge of the window" do
    for {name, {split_on, ratio}, {first_on, first}, last, display, return} <- [
          # 9.5 / (2 x 5) - 1.
          {"1:5 inside the window", {~D[2026-11-10], {1, 5}}, {~D[2026-11-06], "2"}, "9.5", "10",
           "-0.05"},
          # 50.5 x 2 / 100 - 1.
          {"2:1 on the start day, the close before it", {~D[2026-11-08], {2, 1}},
           {~D[2026-11-06], "100"}, "50.5", "50", "0.01"},
          # 48.3 / 46 - 1.
          {"2:1 on the start day, that day's close", {~D[2026-11-08], {2, 1}},
           {~D[2026-11-08], "46"}, "48.3", "46", "0.05"},
          # 46 x 2 / 90 - 1 = 1/45.
          {"2:1 on the end day", {~D[2026-11-12], {2, 1}}, {~D[2026-11-06], "90"}, "46", "45",
           "0.022222222222222222222222222222222"}
        ] do
      security = quoted!(name, "EUR", [{first_on, first}, {~D[2026-11-12], last}])
      buy!(base_world(name: name), security, quantity: "100", date: ~D[2026-11-02])
      split!(security, split_on, ratio)

      assert {:ok, read} = WindowReturn.price_return(security, ~D[2026-11-08], ~D[2026-11-12])

      assert {name, read.start.date, digits(read.start.close), digits(read.return)} ==
               {name, first_on, display, return}
    end
  end

  # User story (S1 for F2, ADR-0055 §3 "Benchmark return"):
  # As the agent whose call is measured against a fixed rate,
  # I want the rate's return over the window's calendar days compounded by
  # Benchmark.daily_rate_factor/1, as the benchmark comparison does,
  # so that `rate:0.05` reads the same here as on the comparison.
  #
  # Acceptance criteria:
  # - rate 0 gives exactly 0 over any span; a span of 0 days gives 0.
  # - One day gives the daily factor minus 1.
  # - 365 days compound the factor 365 times, one multiplication a day.
  test "the fixed-rate return compounds Benchmark.daily_rate_factor/1 per calendar day" do
    assert_decimal(WindowReturn.fixed_rate_return(d("0"), ~D[2025-01-01], ~D[2030-01-01]), "0")
    assert_decimal(WindowReturn.fixed_rate_return(d("0.05"), ~D[2026-03-02], ~D[2026-03-02]), "0")

    # The daily factor is (1 + 0.05)^(1/365) taken once as a float,
    # 1.0001336806171135 (the float's shortest decimal), so one day reads
    # 0.0001336806171135.
    assert_decimal(Benchmark.daily_rate_factor(d("0.05")), "1.0001336806171135")

    assert_decimal(
      WindowReturn.fixed_rate_return(d("0.05"), ~D[2026-03-02], ~D[2026-03-03]),
      "0.0001336806171135"
    )

    # 2025-01-01 to 2026-01-01 is 365 days: 1.0001336806171135 multiplied
    # into 1 365 times, each product rounded to 34 significant digits
    # (half-up), is 1.050000000000022857612005448692235, so the return is
    # 0.050000000000022857612005448692235: the annual 5 % up to the float
    # factor's own error, which the benchmark comparison carries the same
    # way.
    assert Decimal.to_string(
             WindowReturn.fixed_rate_return(d("0.05"), ~D[2025-01-01], ~D[2026-01-01])
           ) == "0.050000000000022857612005448692235"
  end

  # User story (S1): the fixed-rate span is a window, never a negative one.
  test "the fixed-rate return refuses an end before its start" do
    assert_raise FunctionClauseError, fn ->
      WindowReturn.fixed_rate_return(d("0.05"), ~D[2026-03-02], ~D[2026-03-01])
    end
  end

  # User story (ADR-0058, amendment of 2027-01-01, J3):
  # As the reader of a table of many windows,
  # I want its returns read from one bundled series,
  # so that the table costs one read and not one for each cell, and shows the
  # figure a single window's read shows.
  #
  # Acceptance criteria:
  # - For every pair of days of the span, an answer and a refusal alike are the
  #   stored rows' own: a pence security whose rate is GBP's and older than the
  #   span, one in a currency without any rate, one in EUR with a split and a
  #   close of zero, a close exactly 7 days old and one 8 days old.
  test "a bundled series answers every window as the stored rows do" do
    pence = quoted!("Pence Plc", "GBX", [{~D[2021-03-01], "812.5"}, {~D[2021-03-12], "790"}])
    unrated = quoted!("Unrated Fund", "SEK", [{~D[2021-03-01], "10"}, {~D[2021-03-09], "11"}])
    divided = quoted!("Divided Fund", "EUR", [{~D[2021-03-01], "90"}, {~D[2021-03-10], "31"}])
    store_close!(divided, ~D[2021-03-11], "0")

    put_rate!("GBP", ~D[2021-02-10], "0.8700")
    put_rate!("GBP", ~D[2021-03-11], "0.8590")

    depot = base_world(name: "Series Portfolio")
    buy!(depot, divided, quantity: "1", price: "90", date: ~D[2021-03-01])
    split!(divided, ~D[2021-03-05], {3, 1})

    series =
      WindowSeries.map(
        [pence, unrated, divided],
        ~D[2021-02-22],
        ~D[2021-03-20],
        fn security, series -> {security, series} end
      )

    assert Enum.map(series, &elem(&1, 0)) == [pence, unrated, divided]

    answers =
      for {security, series} <- series,
          from <- Date.range(~D[2021-03-01], ~D[2021-03-20]),
          to <- Date.range(from, ~D[2021-03-20]) do
        stored = WindowReturn.price_return(security, from, to)

        assert {security.name, from, to, WindowReturn.price_return(security, from, to, series)} ==
                 {security.name, from, to, stored}

        assert WindowReturn.close_on_or_before(security, to, series) ==
                 WindowReturn.close_on_or_before(security, to)

        elem(stored, if(elem(stored, 0) == :ok, do: 0, else: 1))
      end

    assert answers |> Enum.uniq() |> Enum.sort() ==
             [:no_end_close, :no_fx_rate, :no_start_close, :ok]
  end
end
