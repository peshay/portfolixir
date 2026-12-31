defmodule Portfolixir.Engines.CyclesTest do
  # ADR-0060 §1, §2, §3, §11 to §13 (FR-58): the cycles read's past — the
  # halving windows, each window's top and low as the peak and the trough of
  # its maximum drawdown, the six intervals with n, min and max, and the
  # windows laid over each other. The band of the next low and top stands in
  # cycles_projection_test.exs.
  #
  # Every series, date and halving below is synthetic; the shapes reproduce
  # the cycles ADR-0060 describes (a partial first window, a late rally above
  # the top inside one window, an open window), never a real price. Every
  # expected figure was recomputed independently with Python's `decimal`
  # module at precision 34 (Elixir Decimal's default context) and
  # ROUND_HALF_UP at scale 6, the maximum drawdown by brute force over every
  # pair of closes, the tie rules applied to the brute-force result, and the
  # days as calendar days (`date - date`). The recomputation is quoted beside
  # each assertion as "py:".
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [assert_decimal_text: 2]

  import Portfolixir.CycleFixtures,
    only: [confirmed: 2, cycle_closes: 0, cycle_halvings: 0, series: 1]

  alias Portfolixir.Engines.Cycles

  # The four confirmed halvings and three unconfirmed ones, each as a window:
  # the next one, the one after it, given before it, and an old estimate below
  # the confirmed ones.
  defp halvings do
    [
      %{height: 5_040_000, date: ~D[2023-01-05], date_end: ~D[2023-01-20], confirmed: false},
      %{height: 420_000, date: ~D[2011-01-05], date_end: ~D[2011-01-20], confirmed: false}
      | cycle_halvings()
    ]
  end

  defp cycle_series, do: series(cycle_closes())

  defp point(nil), do: nil
  defp point(%{date: date, close: close}), do: {date, Decimal.to_string(close, :normal)}

  defp window(result, start), do: Enum.find(result.windows, &(&1.start == start))

  # User story (ADR-0060 §1, §2, §12):
  # As the operator or the agent reading the cycles,
  # I want each window from one confirmed halving to the next, with its
  # kind, its top and its low, the top being the high its bear market fell
  # from,
  # so that the cycles reproduce from the stored closes and the halvings, and
  # a late rally above the old top a month before the next halving is not
  # taken for the cycle's top (the March 2024 close above the November 2021
  # top, in 2020–2024).
  #
  # Acceptance criteria:
  # - Four windows, from each confirmed halving; an unconfirmed one forms
  #   none. The next halving is the lowest unconfirmed one above the
  #   confirmed ones: 2021-01-05, neither the one after it nor the old
  #   estimate of 2011.
  # - The halving day's close belongs to the window that starts there:
  #   9 on 2015-01-10 is the 2015 window's, so the 2013 window's low stays
  #   10 (with it, it would be 9 at -0.8875).
  # - The first window starts 50 days before the first stored close: it is
  #   partial, with no top (`before_first_close`) and its low marked
  #   partial.
  # - Ties: equal highest closes give the latest peak (2016-03-01, not
  #   2015-12-01); equal maximum drawdowns the earliest trough (2016-09-01,
  #   not 2016-11-01).
  # - The 2017 window has the 2020–2024 shape: its top is the peak of its
  #   maximum drawdown, not the 520 of 2018-12-01, its highest close, which
  #   lies after the low.
  # - Closed windows are final; the open one's top is not final, anchored
  #   after a fall of at least 20 %, and its low is only `low_so_far`.
  # - The counts: two complete, one partial, one open.
  test "the windows, their kinds, tops and lows, with the tie rules and the halving-day close" do
    result = Cycles.compute(cycle_series(), halvings())
    [partial, w2015, _w2017, open] = result.windows

    assert Enum.map(result.windows, &{&1.start, &1.end, &1.kind}) == [
             {~D[2013-01-10], ~D[2015-01-10], :partial},
             {~D[2015-01-10], ~D[2017-01-10], :complete},
             {~D[2017-01-10], ~D[2019-01-10], :complete},
             {~D[2019-01-10], nil, :open}
           ]

    assert Enum.map(
             result.windows,
             &{point(&1.top), point(&1.low), Decimal.to_string(&1.max_drawdown, :normal)}
           ) == [
             # py: mdd from 2013-06-01 80 to 2014-09-01 10.
             {nil, {~D[2014-09-01], "10"}, "-0.875000"},
             # py: latest peak 2016-03-01 200 (the highest close's first
             # occurrence is 2015-12-01), earliest trough 2016-09-01 30.
             {{~D[2016-03-01], "200"}, {~D[2016-09-01], "30"}, "-0.850000"},
             # py: brute-force mdd over the window; highest close 2018-12-01
             # 520, after the low.
             {{~D[2017-08-01], "500"}, {~D[2018-05-01], "100"}, "-0.800000"},
             # py: from 2019-10-01 1500 to 2020-05-01 1000; 1000 <= 0.80 × 1500
             # → anchored.
             {{~D[2019-10-01], "1500"}, nil, "-0.333333"}
           ]

    # The closes of each window, its first and its last, its longest gap in days.
    assert Enum.map(
             result.windows,
             &{&1.closes, &1.first_close, &1.last_close, &1.max_gap_days}
           ) == [
             {6, ~D[2013-03-01], ~D[2014-12-01], 184},
             {8, ~D[2015-01-10], ~D[2016-12-20], 183},
             {9, ~D[2017-01-10], ~D[2019-01-09], 122},
             {6, ~D[2019-01-10], ~D[2020-05-01], 142}
           ]

    assert {partial.partial, partial.final} == {true, true}
    assert partial.top_reason == :before_first_close
    assert {partial.low.partial, partial.low.final} == {true, true}

    assert {w2015.top.final, w2015.top.anchor} == {true, true}
    assert {w2015.low.partial, w2015.low.final} == {false, true}

    assert {open.final, open.top.final, open.top.anchor} == {false, false, true}
    assert open.low_reason == :window_open
    assert point(open.low_so_far) == {~D[2020-05-01], "1000"}

    assert result.next_halving == %{
             height: 4_200_000,
             date: ~D[2021-01-05],
             date_end: ~D[2021-01-20]
           }

    assert result.counts == %{cycles_complete: 2, cycles_partial: 1, cycle_open: true}
  end

  # User story (ADR-0060 §3, §12):
  # As the operator comparing the current cycle with the past ones,
  # I want the six intervals with their days, their change and n, min and
  # max,
  # so that the comparison is level (b) with nothing averaged or fitted.
  #
  # Acceptance criteria:
  # - halving_to_top: 416, 203 and 264 (the open window's anchored top,
  #   provisional) days; n 3.
  # - top_to_low: 184 days at -0.850000 and 273 days at -0.800000; n 2.
  # - low_to_top: ×20 (from the partial low, marked partial), ×16.666667
  #   and ×15 (to the open top, provisional); n 3.
  # - top_to_top: ×2.5 and ×3 (provisional); n 2.
  # - low_to_low: ×3 (partial) and ×3.333333; n 2.
  # - low_to_next_halving: 131 (partial), 131 and 254 days; n 3.
  # - The open window's low is no end of any observation.
  test "the six intervals with n, min and max, provisional and partial marked" do
    %{intervals: i} = Cycles.compute(cycle_series(), halvings())

    assert Map.keys(i) |> Enum.sort() ==
             Enum.sort(~w(halving_to_top top_to_low low_to_top top_to_top low_to_low
                          low_to_next_halving)a)

    # py: halving_to_top [416, 203, 264]
    assert i.halving_to_top.n == 3
    assert Enum.map(i.halving_to_top.observations, & &1.days) == [416, 203, 264]
    assert Enum.map(i.halving_to_top.observations, & &1.provisional) == [false, false, true]
    assert i.halving_to_top.days == %{min: 203, max: 416}
    assert i.halving_to_top.factor == nil
    assert i.halving_to_top.change == nil

    # py: top_to_low [(184, -0.850000), (273, -0.800000)]
    assert i.top_to_low.n == 2
    assert Enum.map(i.top_to_low.observations, & &1.days) == [184, 273]

    assert Enum.map(i.top_to_low.observations, &Decimal.to_string(&1.change, :normal)) ==
             ["-0.850000", "-0.800000"]

    assert i.top_to_low.days == %{min: 184, max: 273}
    assert_decimal_text(i.top_to_low.change.min, "-0.850000")
    assert_decimal_text(i.top_to_low.change.max, "-0.800000")
    assert i.top_to_low.factor == nil

    # py: low_to_top [(547, 20.000000), (334, 16.666667), (518, 15.000000)]
    assert i.low_to_top.n == 3
    assert Enum.map(i.low_to_top.observations, & &1.days) == [547, 334, 518]

    assert Enum.map(i.low_to_top.observations, &Decimal.to_string(&1.factor, :normal)) ==
             ["20.000000", "16.666667", "15.000000"]

    assert Enum.map(i.low_to_top.observations, &{&1.partial, &1.provisional}) ==
             [{true, false}, {false, false}, {false, true}]

    assert i.low_to_top.days == %{min: 334, max: 547}
    assert_decimal_text(i.low_to_top.factor.min, "15.000000")
    assert_decimal_text(i.low_to_top.factor.max, "20.000000")

    first = hd(i.low_to_top.observations)

    assert first.from == %{
             event: :low,
             window_start: ~D[2013-01-10],
             date: ~D[2014-09-01],
             close: Decimal.new("10")
           }

    assert first.to == %{
             event: :top,
             window_start: ~D[2015-01-10],
             date: ~D[2016-03-01],
             close: Decimal.new("200")
           }

    # py: top_to_top [(518, 2.500000), (791, 3.000000)]
    assert i.top_to_top.n == 2
    assert Enum.map(i.top_to_top.observations, & &1.days) == [518, 791]

    assert Enum.map(i.top_to_top.observations, &Decimal.to_string(&1.factor, :normal)) ==
             ["2.500000", "3.000000"]

    assert Enum.map(i.top_to_top.observations, & &1.provisional) == [false, true]

    # py: low_to_low [(731, 3.000000), (607, 3.333333)]
    assert i.low_to_low.n == 2
    assert Enum.map(i.low_to_low.observations, & &1.days) == [731, 607]

    assert Enum.map(i.low_to_low.observations, &Decimal.to_string(&1.factor, :normal)) ==
             ["3.000000", "3.333333"]

    assert Enum.map(i.low_to_low.observations, & &1.partial) == [true, false]
    assert i.low_to_low.days == %{min: 607, max: 731}
    assert_decimal_text(i.low_to_low.factor.min, "3.000000")
    assert_decimal_text(i.low_to_low.factor.max, "3.333333")

    # py: low_to_next_halving [131, 131, 254]
    assert i.low_to_next_halving.n == 3
    assert Enum.map(i.low_to_next_halving.observations, & &1.days) == [131, 131, 254]
    assert Enum.map(i.low_to_next_halving.observations, & &1.partial) == [true, false, false]
    assert i.low_to_next_halving.days == %{min: 131, max: 254}

    last = List.last(i.low_to_next_halving.observations)

    assert last.to == %{
             event: :halving,
             window_start: ~D[2017-01-10],
             date: ~D[2019-01-10],
             close: nil
           }

    for {_relation, %{reason: reason}} <- i, do: assert(reason == nil)
  end

  # Three confirmed halvings, the last one's window open, and the closes
  # given: the open window's anchor threshold in isolation.
  defp open_case(open_closes) do
    rows =
      [{~D[2020-01-01], "40"}, {~D[2020-06-01], "60"}, {~D[2020-12-01], "30"}] ++
        [{~D[2021-01-01], "50"}, {~D[2021-06-01], "90"}, {~D[2021-12-01], "45"}] ++
        Enum.map(open_closes, fn {date, close} -> {date, close} end)

    Cycles.compute(series(rows), [
      confirmed(1, ~D[2020-01-01]),
      confirmed(2, ~D[2021-01-01]),
      confirmed(3, ~D[2022-01-01])
    ])
  end

  # User story (ADR-0060 §2, §13 item 4):
  # As the operator reading the open cycle,
  # I want its top to anchor the intervals only once a close has been at
  # least 20 % below it, and to stay anchored through a recovery until a
  # deeper fall replaces it,
  # so that a dip in the first week after a halving anchors nothing, and a
  # replaced top is shown as replaced.
  #
  # Acceptance criteria:
  # - 125 then 100: exactly -20 % (compared exactly in Decimal) anchors.
  # - 125 then 100.01: -0.199920 does not; the top is shown with
  #   `anchor: false`, the relations that need it answer `no_top_yet` and
  #   count no observation of it. 110 then 125, no fall at all: no top to
  #   show, and the same wait.
  # - A recovery to 130 after the 100 leaves 125 the anchored top.
  # - A fall from 130 to 90 (-0.307692, deeper) replaces the top with 130.
  test "the open window's top anchors at a 20 % fall, a recovery keeps it, a deeper fall replaces it" do
    # py: 100 <= 0.80 × 125 → True, 100/125 − 1 = -0.200000
    exact = open_case([{~D[2022-01-01], "110"}, {~D[2022-03-01], "125"}, {~D[2022-05-01], "100"}])
    open = List.last(exact.windows)
    assert point(open.top) == {~D[2022-03-01], "125"}
    assert open.top.anchor
    assert_decimal_text(open.max_drawdown, "-0.200000")
    assert exact.intervals.halving_to_top.n == 3
    assert exact.intervals.top_to_top.n == 2
    assert exact.intervals.low_to_top.n == 2
    assert exact.intervals.halving_to_top.reason == nil

    # py: 100.01 <= 0.80 × 125 → False, 100.01/125 − 1 = -0.199920
    short =
      open_case([{~D[2022-01-01], "110"}, {~D[2022-03-01], "125"}, {~D[2022-05-01], "100.01"}])

    open = List.last(short.windows)
    assert point(open.top) == {~D[2022-03-01], "125"}
    refute open.top.anchor
    assert_decimal_text(open.max_drawdown, "-0.199920")

    rising = open_case([{~D[2022-01-01], "110"}, {~D[2022-03-01], "125"}])
    open = List.last(rising.windows)
    assert {open.top, open.top_reason} == {nil, :no_decline}

    for {fall, waiting} <- [{"short of 20 %", short}, {"none", rising}] do
      assert List.last(waiting.windows).anchor_reason == :no_top_yet, "fall: #{fall}"

      assert Map.new(waiting.intervals, fn {relation, i} -> {relation, {i.n, i.reason}} end) == %{
               halving_to_top: {2, :no_top_yet},
               top_to_top: {1, :no_top_yet},
               low_to_top: {1, :no_top_yet},
               top_to_low: {2, nil},
               low_to_low: {1, nil},
               low_to_next_halving: {2, nil}
             },
             "fall: #{fall}"
    end

    recovered =
      open_case([
        {~D[2022-01-01], "110"},
        {~D[2022-03-01], "125"},
        {~D[2022-05-01], "100"},
        {~D[2022-08-01], "130"}
      ])

    open = List.last(recovered.windows)
    assert point(open.top) == {~D[2022-03-01], "125"}
    assert open.top.anchor

    # py: 90/130 − 1 = -0.307692, deeper than -0.2 → the top is 130.
    replaced =
      open_case([
        {~D[2022-01-01], "110"},
        {~D[2022-03-01], "125"},
        {~D[2022-05-01], "100"},
        {~D[2022-08-01], "130"},
        {~D[2022-10-01], "90"}
      ])

    open = List.last(replaced.windows)
    assert point(open.top) == {~D[2022-08-01], "130"}
    assert point(open.low_so_far) == {~D[2022-10-01], "90"}
    assert_decimal_text(open.max_drawdown, "-0.307692")
  end

  # User story (ADR-0060, amendment of 2026-12-31, point 5):
  # As the operator whose coin closed above its cycle's top,
  # I want that close named as the open window's high so far, with its date
  # and its days since the halving,
  # so that a new high is on the page before a fall says whether it was the
  # top.
  #
  # Acceptance criteria:
  # - With an anchored top: the highest close, once it is above that top; a
  #   close equal to it is not. Without one, whether no close fell yet or the
  #   fall is short of 20 %: the window's highest close.
  # - Among equal highest closes the latest, as §2 takes a top.
  # - It becomes the top by §2 alone: a fall of 20 % from it that is not the
  #   deeper one leaves the old top, a deeper one replaces it, and then no
  #   high lies above the top.
  # - A closed window and one without a close name none.
  test "the open window's high so far, until a deeper fall makes it the top" do
    first = {~D[2022-01-01], "110"}
    top = {~D[2022-03-01], "125"}
    low = {~D[2022-05-01], "100"}
    high = {~D[2022-08-01], "130"}

    # {the case, the open window's closes, its top with `anchor`, the high};
    # py: 2022-01-01 to 2022-03-01 is 59 days, to 2022-06-01 151, to 2022-08-01 212
    rows = [
      {"no close", [], nil, nil},
      {"no fall yet", [first, top], nil, {~D[2022-03-01], "125", 59}},
      {"a fall short of 20 %", [first, top, {~D[2022-05-01], "100.01"}],
       {~D[2022-03-01], "125", false}, {~D[2022-03-01], "125", 59}},
      {"a higher close after a fall short of 20 %",
       [first, top, {~D[2022-05-01], "100.01"}, high], {~D[2022-03-01], "125", false},
       {~D[2022-08-01], "130", 212}},
      {"two equal highest closes", [first, top, {~D[2022-04-01], "120"}, {~D[2022-06-01], "125"}],
       {~D[2022-03-01], "125", false}, {~D[2022-06-01], "125", 151}},
      {"an anchored top, nothing above it", [first, top, low, {~D[2022-08-01], "124.99"}],
       {~D[2022-03-01], "125", true}, nil},
      {"a close equal to the top", [first, top, low, {~D[2022-08-01], "125"}],
       {~D[2022-03-01], "125", true}, nil},
      {"a close above the top", [first, top, low, high], {~D[2022-03-01], "125", true},
       {~D[2022-08-01], "130", 212}},
      # py: 90/125 − 1 = -0.28; 104/130 − 1 = -0.2, not the deeper one
      {"fallen by 20 %, not the deeper fall",
       [first, top, {~D[2022-05-01], "90"}, high, {~D[2022-10-01], "104"}],
       {~D[2022-03-01], "125", true}, {~D[2022-08-01], "130", 212}},
      # py: 90/130 − 1 = -0.307692, deeper than -0.2
      {"the deeper fall", [first, top, low, high, {~D[2022-10-01], "90"}],
       {~D[2022-08-01], "130", true}, nil}
    ]

    read = fn closes ->
      open = List.last(open_case(closes).windows)

      {open.top && {open.top.date, Decimal.to_string(open.top.close), open.top.anchor},
       open[:high_so_far] &&
         {open.high_so_far.date, Decimal.to_string(open.high_so_far.close), open.high_so_far.days}}
    end

    assert for({name, closes, _top, _high} <- rows, do: {name, read.(closes)}) ==
             for({name, _closes, top, high} <- rows, do: {name, {top, high}})

    # The 2017 window's highest close, 520 after its low, is no high so far:
    # the window has closed (§2).
    closed = Enum.filter(Cycles.compute(cycle_series(), halvings()).windows, & &1.final)
    assert Enum.map(closed, & &1.high_so_far) == [nil, nil, nil]
  end

  # User story (ADR-0060 §1, §2):
  # As the operator of a product listed long after its chain's last halving,
  # I want the open window's top named and anchored like any other's,
  # so that a cycle that has fallen by a third does not answer that it waits
  # for a fall of 20 %.
  #
  # Acceptance criteria:
  # - Only a closed window is partial: the open one is not, however late the
  #   series starts, and neither is its low so far.
  # - Closes from 2019-10-01 (264 days after the halving), 1500 falling to
  #   1000: the top is 1500, not final, an anchor, with no reason of absence.
  # - The relations that end on a top count it, provisional, and the band's
  #   top_to_low part no longer waits for the top.
  # - A fall short of 20 % still names the top without anchoring it.
  test "an open window whose series starts after its halving names and anchors its top" do
    late = Enum.filter(cycle_series(), &(Date.compare(&1.date, ~D[2019-10-01]) != :lt))
    result = Cycles.compute(late, halvings())
    open = window(result, ~D[2019-01-10])

    # py: 1000/1500 − 1 = -0.333333; 1000 <= 0.80 × 1500 → True
    assert_decimal_text(open.max_drawdown, "-0.333333")
    assert {point(open.top), open.top_reason} == {{~D[2019-10-01], "1500"}, nil}
    assert {open.kind, open.partial, open.first_close} == {:open, false, ~D[2019-10-01]}
    assert {open.top.final, open.top.anchor, open.anchor_reason} == {false, true, nil}
    assert {point(open.low_so_far), open.low_so_far.partial} == {{~D[2020-05-01], "1000"}, false}
    assert result.counts == %{cycles_complete: 0, cycles_partial: 0, cycle_open: true}

    # py: 2019-10-01 − 2019-01-10 = 264 days
    assert result.intervals.halving_to_top.reason == nil

    assert Enum.map(result.intervals.halving_to_top.observations, &{&1.days, &1.provisional}) ==
             [{264, true}]

    top_to_low = Enum.find(result.projection.next_low.parts, &(&1.relation == :top_to_low))
    assert top_to_low.reason == :too_few_observations
    assert point(top_to_low.anchor) == {~D[2019-10-01], "1500"}

    # py: 1201 <= 0.80 × 1500 → False
    short = series([{~D[2019-10-01], "1500"}, {~D[2020-01-01], "1201"}])
    open = short |> Cycles.compute(halvings()) |> window(~D[2019-01-10])
    assert {point(open.top), open.top_reason} == {{~D[2019-10-01], "1500"}, nil}
    assert {open.top.anchor, open.anchor_reason} == {false, :no_top_yet}
  end

  # User story (ADR-0060 §1, §2):
  # As the agent reading an incomplete series,
  # I want the edge windows named rather than guessed,
  # so that an absent figure is never a zero.
  #
  # Acceptance criteria:
  # - A closed window without a close is `no_closes`, with no top and no
  #   low, and counts as neither complete nor partial.
  # - A window whose closes never fall below their running peak has no top
  #   and no low (`no_decline`), not a top and low on one day.
  # - An open window without a close yet has no top (`no_closes`), and it
  #   alone waits for one (`no_top_yet`), as the intervals that end on a top
  #   then do.
  # - A close of zero or below is not a price and is skipped.
  test "a window without closes, without a decline, and non-positive closes" do
    result =
      Cycles.compute(
        series([
          {~D[2021-01-05], "10"},
          {~D[2021-03-01], "0"},
          {~D[2021-04-01], "20"},
          {~D[2021-05-01], "-5"},
          {~D[2021-06-01], "30"}
        ]),
        [
          confirmed(1, ~D[2019-01-01]),
          confirmed(2, ~D[2020-01-01]),
          confirmed(3, ~D[2021-01-01]),
          confirmed(4, ~D[2022-01-01])
        ]
      )

    [empty, before, rising, open] = result.windows

    # The first two windows end before the first stored close.
    assert empty.kind == :no_closes

    assert {empty.top, empty.low, empty.top_reason, empty.low_reason} ==
             {nil, nil, :no_closes, :no_closes}

    assert before.kind == :no_closes

    assert rising.kind == :complete
    assert rising.closes == 3
    assert {rising.top, rising.low} == {nil, nil}
    assert {rising.top_reason, rising.low_reason} == {:no_decline, :no_decline}
    assert_decimal_text(rising.max_drawdown, "0.000000")

    assert open.kind == :open
    assert open.closes == 0
    assert {open.top, open.low_so_far, open.top_reason} == {nil, nil, :no_closes}
    assert Enum.map(result.windows, & &1.anchor_reason) == [nil, nil, nil, :no_top_yet]
    assert result.intervals.halving_to_top.reason == :no_top_yet

    assert result.counts == %{cycles_complete: 1, cycles_partial: 0, cycle_open: true}
    # No unconfirmed halving was given: there is no next one to name.
    assert result.next_halving == nil
  end

  # User story (ADR-0060 §11, `include=aligned`):
  # As the agent laying the windows over each other from their halving,
  # I want a window indexed only to a close that stands for its halving day,
  # so that no window starts from a price of weeks before or after it.
  #
  # Acceptance criteria:
  # - The base is the last close on or before the halving, at most 7 days old;
  #   each close inside the window reads as the days since the halving and its
  #   index at scale 6.
  # - A window without such a close is left out with its reason: a close 10
  #   days after the halving, or 8 days before it, is no base.
  test "a window is laid from its halving only with a close at most 7 days before it" do
    closes =
      series([
        {~D[2020-01-20], "10"},
        {~D[2020-06-01], "20"},
        {~D[2021-01-03], "30"},
        {~D[2021-06-01], "60"},
        {~D[2022-01-02], "40"},
        {~D[2022-03-01], "80"},
        {~D[2023-01-04], "25"},
        {~D[2023-01-09], "50"},
        {~D[2023-06-01], "100"}
      ])

    %{windows: windows} =
      Cycles.compute(closes, [
        confirmed(1, ~D[2020-01-10]),
        confirmed(2, ~D[2021-01-10]),
        confirmed(3, ~D[2022-01-10]),
        confirmed(4, ~D[2023-01-10])
      ])

    left_out = %{base: nil, points: [], reason: :no_halving_close}

    # py: 60 / 30 = 2, 40 / 30 = 1.333333…; 142 and 357 days after 2021-01-10.
    # 100 / 50 = 2, the 50 being the later of two closes that would do.
    assert Cycles.aligned(closes, windows) == [
             Map.merge(left_out, %{start: ~D[2020-01-10], start_height: 1}),
             %{
               start: ~D[2021-01-10],
               start_height: 2,
               base: %{date: ~D[2021-01-03], close: Decimal.new("30")},
               points: [
                 %{days: 142, index: Decimal.new("2.000000")},
                 %{days: 357, index: Decimal.new("1.333333")}
               ],
               reason: nil
             },
             Map.merge(left_out, %{start: ~D[2022-01-10], start_height: 3}),
             %{
               start: ~D[2023-01-10],
               start_height: 4,
               base: %{date: ~D[2023-01-09], close: Decimal.new("50")},
               points: [%{days: 142, index: Decimal.new("2.000000")}],
               reason: nil
             }
           ]
  end
end
