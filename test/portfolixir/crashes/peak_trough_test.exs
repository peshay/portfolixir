defmodule Portfolixir.Crashes.PeakTroughTest do
  # ADR-0058 §2, §7 (FR-54): the detection rule peak_trough_v1, a pure
  # function of one close series; every figure is an exact Decimal. The key,
  # the rule's name and its threshold are read off the served windows in
  # detected_test.exs. Every series is synthetic.
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Portfolixir.Crashes.PeakTrough

  defp d(iso), do: Date.from_iso8601!(iso)

  defp series(points), do: Enum.map(points, fn {iso, close} -> point(iso, close) end)

  defp point(iso, close), do: %{date: d(iso), close: Decimal.new(close)}

  # Compares a window's fields as strings, so 90.00 and 90 never pass for
  # each other and a float could never match.
  defp shape(window) do
    %{
      start: Date.to_iso8601(window.start),
      peak_close: Decimal.to_string(window.peak_close),
      trough: Date.to_iso8601(window.trough),
      trough_close: Decimal.to_string(window.trough_close),
      decline: Decimal.to_string(window.decline),
      recovered_on: window.recovered_on && Date.to_iso8601(window.recovered_on),
      provisional: window.provisional,
      max_gap_days: window.max_gap_days
    }
  end

  defp detect(points), do: points |> PeakTrough.detect() |> Enum.map(&shape/1)

  # User story (ADR-0058 §2):
  # As the operator, and every agent I run,
  # I want a crash window found by one rule from the benchmark's closes,
  # so that two agents asking about "the crash" read the same dates.
  #
  # Acceptance criteria:
  # - A window opens on the first close at least 10 % below the running
  #   peak; its start is the peak's date, its trough the lowest close
  #   before the series closes at or above the peak again, and it closes
  #   on that close (recovered_on).
  # - Its decline is (trough − peak) / peak, an exact Decimal.
  # - The walk continues from the recovery close as the new running peak,
  #   so a second fall is a second window and windows never overlap.
  # - Closes of zero or below are not prices and are skipped.
  test "one window per fall, from the peak to the recovery" do
    points =
      series([
        {"2024-01-02", "100"},
        {"2024-01-03", "104"},
        {"2024-01-04", "98"},
        {"2024-01-05", "93.6"},
        {"2024-01-08", "0"},
        {"2024-01-09", "91"},
        {"2024-01-10", "97"},
        {"2024-01-11", "104"},
        {"2024-01-12", "110"},
        {"2024-01-15", "98"},
        {"2024-01-16", "99"},
        {"2024-01-17", "111"}
      ])

    assert detect(points) == [
             %{
               start: "2024-01-03",
               peak_close: "104",
               trough: "2024-01-09",
               trough_close: "91",
               decline: "-0.125",
               recovered_on: "2024-01-11",
               provisional: false,
               max_gap_days: 4
             },
             %{
               start: "2024-01-12",
               peak_close: "110",
               trough: "2024-01-15",
               trough_close: "98",
               decline: "-0.1090909090909090909090909090909091",
               recovered_on: "2024-01-17",
               provisional: false,
               max_gap_days: 3
             }
           ]
  end

  # ADR-0058 §7.7: can the threshold flap? A decline of exactly 10.00 %
  # opens a window, 9.99 % does not; exact Decimal, no float, no rounding
  # before the comparison — also where the peak has no exact binary form.
  test "exactly 10.00 % opens a window, 9.99 % does not" do
    assert [%{start: "2024-03-01", trough_close: "90.00", decline: "-0.1"}] =
             detect(series([{"2024-03-01", "100.00"}, {"2024-03-04", "90.00"}]))

    assert detect(series([{"2024-03-01", "100.00"}, {"2024-03-04", "90.01"}])) == []

    # 123.45 × 0.9 = 111.105 exactly; a float reads 0.1 as more than 0.1.
    assert [%{trough_close: "111.105", decline: "-0.1"}] =
             detect(series([{"2024-03-01", "123.45"}, {"2024-03-04", "111.105"}]))

    assert detect(series([{"2024-03-01", "123.45"}, {"2024-03-04", "111.1050001"}])) == []
  end

  # ADR-0058 §2.1 and §2.3: ties are decided by dates and values alone.
  test "the latest of equal peaks starts the window, the earliest of equal lows is its trough" do
    points =
      series([
        {"2024-05-01", "100"},
        {"2024-05-02", "100"},
        {"2024-05-03", "95"},
        {"2024-05-06", "100"},
        {"2024-05-07", "88"},
        {"2024-05-08", "90"},
        {"2024-05-09", "88"},
        {"2024-05-10", "100"}
      ])

    assert [
             %{
               start: "2024-05-06",
               trough: "2024-05-07",
               trough_close: "88",
               recovered_on: "2024-05-10"
             }
           ] = detect(points)
  end

  # ADR-0058 §7.1: can the read order change a window? No: the walk is by
  # date over one series.
  property "any order of the same closes gives the same windows" do
    two_falls =
      series([
        {"2024-05-01", "100"},
        {"2024-05-02", "100"},
        {"2024-05-03", "88"},
        {"2024-05-06", "88"},
        {"2024-05-07", "101"},
        {"2024-05-08", "90"}
      ])

    for order <- [
          two_falls,
          Enum.reverse(two_falls),
          Enum.sort_by(two_falls, &Decimal.to_string(&1.close))
        ] do
      assert Enum.map(detect(order), &{&1.start, &1.trough}) ==
               [{"2024-05-02", "2024-05-03"}, {"2024-05-07", "2024-05-08"}]
    end

    check all(
            closes <- list_of(integer(50..150), min_length: 2, max_length: 40),
            seed <- integer()
          ) do
      points =
        closes
        |> Enum.with_index()
        |> Enum.map(fn {close, i} ->
          %{date: Date.add(~D[2024-01-01], i), close: Decimal.new(close)}
        end)

      shuffled = Enum.sort_by(points, &:erlang.phash2({&1.date, seed}))

      assert PeakTrough.detect(shuffled) == PeakTrough.detect(points)
    end
  end

  # ADR-0058 §7.8: can a gap hide a fall? A fall inside a gap shows on the
  # first close after it, and the window names its longest gap.
  test "a fall over a gap shows on the first close after it, with max_gap_days" do
    points =
      series([
        {"2024-01-02", "100"},
        {"2024-02-15", "85"},
        {"2024-02-16", "86"},
        {"2024-03-01", "100"}
      ])

    assert detect(points) == [
             %{
               start: "2024-01-02",
               peak_close: "100",
               trough: "2024-02-15",
               trough_close: "85",
               decline: "-0.15",
               recovered_on: "2024-03-01",
               provisional: false,
               max_gap_days: 44
             }
           ]
  end

  # ADR-0058 §2: a decline in several legs with no recovery in between is
  # one window (the outbreak of a war folds into the bear market).
  test "a fall in two legs without a recovery is one window" do
    points =
      series([
        {"2022-01-03", "100"},
        {"2022-02-01", "88"},
        {"2022-03-01", "99.99"},
        {"2022-04-01", "80"},
        {"2022-05-02", "95"},
        {"2022-06-01", "75"},
        {"2022-09-01", "100"}
      ])

    assert [
             %{
               start: "2022-01-03",
               trough: "2022-06-01",
               trough_close: "75",
               decline: "-0.25",
               recovered_on: "2022-09-01",
               provisional: false
             }
           ] = detect(points)
  end

  # ADR-0058 §2.5, §7.5: a window not recovered at the series' last close
  # is ongoing; its trough is the lowest close so far, provisional, and it
  # moves while prices fall further.
  test "a series ending inside a fall is one provisional window whose trough moves" do
    points =
      series([
        {"2025-03-03", "100"},
        {"2025-03-04", "89"},
        {"2025-03-05", "85"},
        {"2025-03-06", "88"}
      ])

    assert detect(points) == [
             %{
               start: "2025-03-03",
               peak_close: "100",
               trough: "2025-03-05",
               trough_close: "85",
               decline: "-0.15",
               recovered_on: nil,
               provisional: true,
               max_gap_days: 1
             }
           ]

    assert [%{trough: "2025-03-07", trough_close: "84", provisional: true}] =
             detect(points ++ [point("2025-03-07", "84")])
  end

  # User story (Sprint 44 C1):
  # As the operator, and every agent I run, reading a fall that still runs,
  # I want how far the newest close is below its high beside how deep it went,
  # so that a fall almost made up does not read as if it stood at its low.
  #
  # Acceptance criteria:
  # - A window not recovered by the last close answers last_decline, that
  #   close / peak - 1, negative like its decline; at the low the two are
  #   equal. A recovered window answers nil.
  # - Across a 3:1 split the one division is of the exact fractions: 33 after
  #   a high of 100 stored before it is 1 % below, to the last digit.
  test "a running fall names how far the last close is below its high" do
    points = [point("2025-03-03", "100"), point("2025-03-04", "85"), point("2025-03-05", "97")]
    last = fn points -> points |> PeakTrough.detect() |> Enum.map(& &1.last_decline) end

    assert last.(points) == [Decimal.new("-0.03")]
    assert last.(Enum.take(points, 2)) == [Decimal.new("-0.15")]
    assert last.(points ++ [point("2025-03-06", "100")]) == [nil]

    high = Decimal.new("100")
    display = Decimal.div(high, 3)
    before_split = %{date: d("2025-03-03"), close: display, stored_close: high}

    assert last.([
             Map.put(before_split, :display_ratio, {3, 1}),
             point("2025-03-04", "28"),
             point("2025-03-05", "33")
           ]) == [Decimal.new("-0.01")]
  end

  # User story (Sprint 46 C2):
  # As the operator looking at the market's falls,
  # I want how far it is below its high today, whether a fall runs or not,
  # so that „no fall is running“ still says how close one is.
  #
  # Acceptance criteria:
  # - It is the last close / the highest close - 1: a running window's
  #   last_decline, 0 on the day of the high, a fall too small for a window
  #   otherwise, whatever the order the closes are handed over in.
  # - Across a split it is of the exact fractions, and closes that are no price
  #   are skipped; without a close there is none.
  test "the distance to the high is the last close against the highest" do
    points = [point("2025-03-03", "100"), point("2025-03-04", "85"), point("2025-03-05", "97")]
    [running] = PeakTrough.detect(points)

    assert PeakTrough.below_high(points) == running.last_decline
    assert PeakTrough.below_high(Enum.reverse(points)) == Decimal.new("-0.03")
    assert Decimal.equal?(PeakTrough.below_high(points ++ [point("2025-03-06", "120")]), 0)

    higher = points ++ [point("2025-03-06", "200"), point("2025-03-07", "196")]
    assert PeakTrough.below_high(higher) == Decimal.new("-0.02")
    assert PeakTrough.below_high(higher ++ [point("2025-03-08", "0")]) == Decimal.new("-0.02")

    high = Decimal.new("100")
    split = %{date: d("2025-03-03"), close: Decimal.div(high, 3), stored_close: high}

    assert PeakTrough.below_high([
             Map.put(split, :display_ratio, {3, 1}),
             point("2025-03-05", "33")
           ]) == Decimal.new("-0.01")

    assert PeakTrough.below_high([]) == nil
    assert PeakTrough.below_high([point("2025-03-03", "0")]) == nil
  end

  # User story (ADR-0058, amendment of 2027-01-01, J1):
  # As the operator who wants to see more falls than the crashes,
  # I want a fall from 5 % found by the same rule and called a dip,
  # so that every window I know keeps its dates and its key.
  #
  # Acceptance criteria:
  # - Asked for dips, the rule answers each fall of at least 5 %, every one
  #   with its depth: crash from exactly 10 %, dip from exactly 5 % to under
  #   10 %; 4.99 % is neither, also where a peak has no exact binary form.
  # - Asked for crashes, or for nothing, it answers the crashes alone, each
  #   as it stands among the dips: a lower threshold adds windows between
  #   the known ones and moves none.
  # - A dip that falls on is a crash with the same start.
  test "a fall from 5 % is a dip, and no crash moves for it" do
    falls =
      series([
        {"2024-01-02", "100.00"},
        {"2024-01-03", "95.01"},
        {"2024-01-04", "100.00"},
        {"2024-01-05", "95.00"},
        {"2024-01-08", "100.00"},
        {"2024-01-09", "90.01"},
        {"2024-01-10", "123.45"},
        {"2024-01-11", "117.2775001"},
        {"2024-01-12", "123.45"},
        {"2024-01-15", "117.2775"},
        {"2024-01-16", "123.45"},
        {"2024-01-17", "111.105"},
        {"2024-01-18", "124"},
        {"2024-01-19", "117"}
      ])

    shown = fn windows ->
      for w <- windows,
          do: {Date.to_iso8601(w.start), Decimal.to_string(w.trough_close), w.depth}
    end

    assert shown.(PeakTrough.detect(falls, :dip)) == [
             {"2024-01-04", "95.00", :dip},
             {"2024-01-08", "90.01", :dip},
             {"2024-01-12", "117.2775", :dip},
             {"2024-01-16", "111.105", :crash},
             {"2024-01-18", "117", :dip}
           ]

    assert [%{provisional: true, recovered_on: nil}] =
             falls |> PeakTrough.detect(:dip) |> Enum.filter(& &1.provisional)

    assert shown.(PeakTrough.detect(falls, :crash)) == [{"2024-01-16", "111.105", :crash}]

    assert [%{depth: :crash, trough_close: %Decimal{}}, %{depth: :crash, provisional: true}] =
             PeakTrough.detect(falls ++ [point("2024-01-22", "110")])
  end

  property "the crashes are the dips' windows of 10 % and more, unchanged" do
    check all(closes <- list_of(integer(80..110), min_length: 2, max_length: 60)) do
      points =
        closes
        |> Enum.with_index()
        |> Enum.map(fn {close, i} ->
          %{date: Date.add(~D[2024-01-01], i), close: Decimal.new(close)}
        end)

      from_dips = PeakTrough.detect(points, :dip)

      assert PeakTrough.detect(points) == Enum.filter(from_dips, &(&1.depth == :crash))

      for window <- from_dips do
        fall = Decimal.mult(Decimal.sub(window.peak_close, window.trough_close), 100)
        percent = &Decimal.mult(window.peak_close, &1)
        assert Decimal.compare(fall, percent.(5)) != :lt
        assert window.depth == :crash == (Decimal.compare(fall, percent.(10)) != :lt)
      end
    end
  end

  test "no closes, one close, or no fall of 10 % detect nothing" do
    assert PeakTrough.detect([]) == []
    assert detect(series([{"2024-01-02", "100"}])) == []
    assert detect(series([{"2024-01-02", "100"}, {"2024-01-03", "95"}])) == []
  end
end
