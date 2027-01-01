defmodule Portfolixir.Predictions.ResolutionTest do
  # ADR-0055 §3 (risk tier: money math). A prediction is resolved at read,
  # from stored closes in EUR, through the window return
  # (`Portfolixir.Portfolios.Performance.WindowReturn`), so the resolution
  # and the sale hindsight read cannot drift. Nothing is stored. Every figure
  # below is an exact Decimal derived by hand, at Decimal's default context
  # (34 significant digits, half-up).
  #
  # The fixture's calendar: unless a case says otherwise a call is made on
  # Wednesday 2026-03-04 at 15:00 UTC (the test clock seam of
  # `create_prediction/3`), so its start closes stand for 2026-03-04, the day
  # made (ADR-0055, amendment of 2026-11-05: the last close on or before the
  # day made), and it resolves on Monday 2026-06-01. The reads pass `today:
  # 2026-11-05`, long past the 7 days a resolution may wait for its end close.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [create_security!: 1, put_quotes!: 2, put_rate!: 3, unique: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Predictions
  alias Portfolixir.Predictions.Resolution

  @made_at ~U[2026-03-04 15:00:00.000000Z]
  @saturday ~U[2026-03-07 12:00:00.000000Z]
  @start_on ~D[2026-03-04]
  @resolves_on ~D[2026-06-01]
  @today ~D[2026-11-05]

  # A security with `closes`; any security with a stored quote may be the
  # benchmark of a call.
  defp priced!(closes, currency \\ "EUR") do
    security =
      create_security!(
        name: unique("Synthetic Co."),
        ticker: nil,
        currency: currency,
        asset_class: "equity"
      )

    put_quotes!(security, closes)
    security
  end

  # A benchmark needs a stored quote when the call is made: one old close, far
  # from every date a call here reads.
  defp index!(closes, currency \\ "EUR"),
    do: priced!([{~D[2020-01-02], "100"} | closes], currency)

  defp against(security), do: "security:#{security.id}"

  defp predict!(security, direction, benchmark, opts \\ []) do
    attrs = %{
      "security_id" => security.id,
      "direction" => direction,
      "probability" => "0.70",
      "benchmark" => benchmark,
      "resolves_on" => Date.to_iso8601(Keyword.get(opts, :resolves_on, @resolves_on)),
      "model" => "example-model-1"
    }

    {:ok, prediction} =
      Predictions.create_prediction(Actor.api_token_rw("research-agent"), attrs,
        now: Keyword.get(opts, :made_at, @made_at)
      )

    prediction
  end

  defp resolve(prediction, today \\ @today), do: Predictions.resolve(prediction, today: today)

  # User story (ADR-0055 §3 "Start" and "Outcome", as amended on 2026-11-05):
  # As the operator's agent coming back to an absolute call,
  # I want it resolved from the last close on or before the day I made it
  # to the last close on or before its date,
  # so that no call scores a move it had already seen.
  #
  # Acceptance criteria:
  # - `rate:0` is the absolute call: the benchmark return is exactly 0 and
  #   the excess is the security's return.
  # - The resolution names both closes, their dates, the dates they stand
  #   for, both returns and the excess.
  # - The start close is the made day's own close when one is stored, also
  #   for a call made in the evening after it; on a day without a close it is
  #   the last one before it, never one after it.
  describe "a resolved call" do
    test "names both closes, the dates they stand for, both returns and the excess" do
      security = priced!([{~D[2026-03-04], "100"}, {~D[2026-06-01], "110"}])

      assert %Resolution{} = resolution = resolve(predict!(security, "outperform", "rate:0"))
      assert {resolution.status, resolution.outcome} == {:resolved, :hit}
      assert resolution.reason == nil
      assert resolution.start_on == @start_on
      assert resolution.end_on == @resolves_on

      # 110 / 100 - 1 = 0.1; rate:0 returns exactly 0; excess 0.1 - 0 = 0.1.
      assert resolution.security.currency_code == "EUR"
      assert resolution.security.start.stands_for == @start_on
      assert resolution.security.start.date == ~D[2026-03-04]
      assert_decimal(resolution.security.start.close, "100")
      assert_decimal(resolution.security.start.eur_value, "100")
      assert resolution.security.end.stands_for == @resolves_on
      assert resolution.security.end.date == ~D[2026-06-01]
      assert_decimal(resolution.security.end.close, "110")
      assert_decimal(resolution.security.return, "0.1")

      # 2026-03-04 -> 2026-06-01: 27 + 30 + 31 + 1 = 89 days.
      assert resolution.benchmark.kind == :rate
      assert_decimal(resolution.benchmark.rate, "0")
      assert resolution.benchmark.from == @start_on
      assert resolution.benchmark.to == @resolves_on
      assert resolution.benchmark.days == 89
      assert_decimal(resolution.benchmark.return, "0")

      assert_decimal(resolution.excess, "0.1")
    end

    test "starts from the last close on or before the day made" do
      evening = ~U[2026-03-03 22:00:00.000000Z]

      # {made, the closes before the end's 110, the day made, the start close's
      #  date, return and excess, outcome}
      rows = [
        {"on a day with a close, not from the day before's", @made_at,
         [{~D[2026-03-03], "200"}, {~D[2026-03-04], "100"}], @start_on, ~D[2026-03-04], "0.1",
         :hit},
        # From Monday's 100 the jump seen before writing would score +0.1.
        {"in the evening, after the day's close", evening,
         [{~D[2026-03-02], "100"}, {~D[2026-03-03], "110"}], ~D[2026-03-03], ~D[2026-03-03], "0",
         :miss},
        {"on a Saturday: Friday's close, not Monday's", @saturday,
         [{~D[2026-03-06], "100"}, {~D[2026-03-09], "300"}], ~D[2026-03-07], ~D[2026-03-06],
         "0.1", :hit}
      ]

      got =
        for {name, made_at, closes, _on, _close, _return, _outcome} <- rows, into: %{} do
          security = priced!(closes ++ [{~D[2026-06-01], "110"}])
          r = resolve(predict!(security, "outperform", "rate:0", made_at: made_at))
          assert r.security.start.stands_for == r.start_on, name

          {name,
           {r.start_on, r.security.start.date, digits(r.security.return), digits(r.excess),
            r.outcome}}
        end

      assert got ==
               Map.new(rows, fn {name, _made_at, _closes, on, close, return, outcome} ->
                 {name, {on, close, return, return, outcome}}
               end)
    end

    # User story (ADR-0055 §3 "Outcome"):
    # As the agent scored on its calls,
    # I want a hit and a miss read the same way in both directions,
    # so that the score counts what the prices did, not how a call was worded.
    #
    # Acceptance criteria:
    # - outperform hits iff excess > 0, underperform iff excess < 0; an excess
    #   of exactly 0 is a miss for both, against a flat absolute call and
    #   against a security that moved exactly as much.
    test "hits by the sign of its excess, and an excess of 0 is a miss" do
      # Each from 100, the index from 50: +0.1, -0.1, 0 and +0.1.
      up = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "110"}])
      down = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "90"}])
      flat = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "100"}])
      index = against(index!([{~D[2026-03-03], "50"}, {~D[2026-06-01], "55"}]))

      # {security, benchmark, its return, excess, outperform, underperform}
      rows = [
        {"up", up, "rate:0", "0", "0.1", :hit, :miss},
        {"down", down, "rate:0", "0", "-0.1", :miss, :hit},
        {"flat", flat, "rate:0", "0", "0", :miss, :miss},
        {"up as much as the index", up, index, "0.1", "0", :miss, :miss},
        {"flat below the index", flat, index, "0.1", "-0.1", :miss, :hit}
      ]

      got =
        for {name, security, benchmark, _return, _excess, _out, _under} <- rows, into: %{} do
          [out, under] =
            for direction <- ["outperform", "underperform"],
                do: resolve(predict!(security, direction, benchmark))

          assert {out.status, under.status} == {:resolved, :resolved}, name
          assert digits(out.excess) == digits(under.excess), name
          {name, {digits(out.benchmark.return), digits(out.excess), out.outcome, under.outcome}}
        end

      assert got ==
               Map.new(rows, fn {name, _security, _benchmark, return, excess, out, under} ->
                 {name, {return, excess, out, under}}
               end)
    end
  end

  # User story (ADR-0055 §3 "Benchmark return" and "Currency"):
  # As the agent whose call is scored against the money's alternative,
  # I want a fixed rate compounded by Benchmark.daily_rate_factor/1 over
  # the calendar days between the two dates the security's closes stand
  # for, and an index measured by the same rule on the same dates, both in
  # EUR,
  # so that both sides of the excess are like for like.
  #
  # Acceptance criteria:
  # - The rate's days run from start.stands_for (2026-03-04) to
  #   end.stands_for (2026-06-01): 89 days, not counted from the close dates.
  # - The index's start and end closes are the last on or before those dates.
  # - A security in another currency is read in EUR at the rate of each
  #   close's own day; two sides that moved exactly alike read an excess of
  #   exactly 0, a miss, not a 1E-33 hit.
  describe "the benchmark" do
    test "a nonzero rate compounds the daily factor over the stand-for days" do
      # The end close is dated Friday 05-29 and stands for Monday 06-01: the
      # rate still runs to 06-01.
      security = priced!([{~D[2026-03-03], "100"}, {~D[2026-05-29], "101"}])
      resolution = resolve(predict!(security, "outperform", "rate:0.05"))

      # 2026-03-04 -> 2026-06-01: 27 days to 03-31, 30 in April, 31 in May
      # and 1 in June = 89 days. Benchmark.daily_rate_factor(0.05) is
      # 1.0001336806171135 (the window return's test pins it); multiplied into
      # 1 eighty-nine times, each product rounded to 34 significant digits
      # half-up (Python decimal, prec 34, ROUND_HALF_UP), it is
      # 1.011967827909202849631225425164531, so the rate's return is
      # 0.011967827909202849631225425164531.
      # Security: 101 / 100 - 1 = 0.01 (the 03-03 close stands for 03-04).
      # Excess: 0.01 - 0.011967827909202849631225425164531
      #       = -0.001967827909202849631225425164531 < 0: outperform misses.
      assert resolution.security.end.date == ~D[2026-05-29]
      assert resolution.security.end.stands_for == @resolves_on
      assert resolution.benchmark.kind == :rate
      assert resolution.benchmark.days == 89

      assert Decimal.to_string(resolution.benchmark.return) ==
               "0.011967827909202849631225425164531"

      assert_decimal(resolution.security.return, "0.01")
      assert Decimal.to_string(resolution.excess) == "-0.001967827909202849631225425164531"
      assert {resolution.status, resolution.outcome} == {:resolved, :miss}

      underperform = resolve(predict!(security, "underperform", "rate:0.05"))
      assert {underperform.status, underperform.outcome} == {:resolved, :hit}
    end

    test "a security is measured by the same rule on the same dates" do
      security = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "120"}])
      # The index's start close (Friday 02-27, five days before) stands for
      # the made day 03-04 too; its close of 03-09, after the made day, is
      # never the start.
      index =
        index!([{~D[2026-02-27], "200"}, {~D[2026-03-09], "400"}, {~D[2026-06-01], "230"}])

      resolution = resolve(predict!(security, "outperform", against(index)))

      # Security: 120 / 100 - 1 = 0.2. Index: 230 / 200 - 1 = 0.15.
      # Excess: 0.2 - 0.15 = 0.05 > 0: hit.
      assert resolution.benchmark.kind == :security
      assert resolution.benchmark.security_id == index.id
      assert resolution.benchmark.currency_code == "EUR"
      assert resolution.benchmark.start.stands_for == @start_on
      assert resolution.benchmark.start.date == ~D[2026-02-27]
      assert_decimal(resolution.benchmark.start.close, "200")
      assert resolution.benchmark.end.date == ~D[2026-06-01]
      assert_decimal(resolution.benchmark.end.close, "230")
      assert_decimal(resolution.benchmark.return, "0.15")
      assert_decimal(resolution.security.return, "0.2")
      assert_decimal(resolution.excess, "0.05")
      assert {resolution.status, resolution.outcome} == {:resolved, :hit}
    end

    test "both sides of a USD call are read in EUR at each close's own day's rate" do
      stock = priced!([{~D[2026-03-04], "123"}, {~D[2026-06-01], "135.3"}], "USD")
      index = index!([{~D[2026-03-04], "17"}, {~D[2026-06-01], "18.7"}], "USD")
      put_rate!("USD", ~D[2026-03-04], "1.07")
      put_rate!("USD", ~D[2026-06-01], "1.13")

      # Both rose 10 % in USD. In EUR both returned (end x 1.07) / (start x
      # 1.13) - 1, one division of exact products =
      # 0.041592920353982300884955752212389 (the window return's test); excess
      # 0.
      resolution = resolve(predict!(stock, "outperform", against(index)))
      in_eur = "0.041592920353982300884955752212389"

      for side <- [resolution.security, resolution.benchmark] do
        assert side.currency_code == "USD"
        assert Decimal.to_string(side.return) == in_eur
      end

      assert_decimal(resolution.excess, "0")
      assert {resolution.status, resolution.outcome} == {:resolved, :miss}

      # Against rate:0 the same call hits by its return in EUR, not by the 0.1
      # in USD.
      assert digits(resolve(predict!(stock, "outperform", "rate:0")).excess) == in_eur
    end
  end

  # User story (ADR-0055 §3 "Staleness"):
  # As the agent reading its score,
  # I want a call without a usable close or rate named unresolved with its
  # reason,
  # so that nothing is ever estimated into my score.
  #
  # Acceptance criteria:
  # - A close more than 7 days before the date it should stand for is none,
  #   and a close after the made day is never the start.
  # - no_benchmark_close: the benchmark has no close standing for the start or
  #   for the end; the security's side is still named.
  # - no_fx_rate: the security or the benchmark has no stored rate path to EUR.
  # - The security's own reason comes before the benchmark's.
  test "a call without a usable close or rate is unresolved, with its reason" do
    closes = [{~D[2026-03-03], "100"}, {~D[2026-06-01], "110"}]
    priced = priced!(closes)

    # {name, security, benchmark, options, reason, the security's return}
    rows = [
      # 02-27 is eight days before Saturday 03-07 (February has 28 days).
      {"no close in the 7 days before the made day, one after it",
       priced!([{~D[2026-02-27], "100"}, {~D[2026-03-09], "100"}, {~D[2026-06-01], "110"}]),
       "rate:0", [made_at: @saturday], :no_start_close, nil},
      # 05-24 is eight days before 06-01.
      {"no close in the 7 days before the resolution",
       priced!([{~D[2026-03-03], "100"}, {~D[2026-05-24], "110"}]), "rate:0", [], :no_end_close,
       nil},
      # 02-24 is eight days before 03-04.
      {"no start close of the benchmark", priced,
       against(index!([{~D[2026-02-24], "50"}, {~D[2026-06-01], "55"}])), [], :no_benchmark_close,
       "0.1"},
      {"no end close of the benchmark", priced,
       against(index!([{~D[2026-03-03], "50"}, {~D[2026-05-24], "55"}])), [], :no_benchmark_close,
       "0.1"},
      {"no rate for the security", priced!(closes, "USD"), "rate:0", [], :no_fx_rate, nil},
      {"no rate for the benchmark", priced, against(index!(closes, "USD")), [], :no_fx_rate,
       "0.1"},
      {"no close on either side", priced!([]), against(index!([])), [], :no_start_close, nil}
    ]

    got =
      for {name, security, benchmark, opts, _reason, _return} <- rows, into: %{} do
        r = resolve(predict!(security, "outperform", benchmark, opts))
        assert {name, r.outcome, r.excess, r.benchmark} == {name, nil, nil, nil}
        {name, {r.status, r.reason, r.security && digits(r.security.return)}}
      end

    assert got ==
             Map.new(rows, fn {name, _security, _benchmark, _opts, reason, return} ->
               {name, {:unresolved, reason, return}}
             end)
  end

  # User story (ADR-0055 §3 "open until resolves_on has passed"):
  # As the agent asking about a call whose date has not passed,
  # I want it read `open`, with nothing computed,
  # so that a call is never scored on the day it resolves, before that
  # day's close can be stored.
  #
  # Acceptance criteria:
  # - open while today is on or before resolves_on; resolved from the day
  #   after once the close of resolves_on is stored (finality, below).
  # - The default today is the instance's calendar day,
  #   Portfolixir.Clock.today/0.
  test "open until resolves_on has passed" do
    security = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "110"}])
    prediction = predict!(security, "outperform", "rate:0")
    open = %Resolution{status: :open, start_on: @start_on, end_on: @resolves_on}

    for today <- [~D[2026-03-04], ~D[2026-05-31], @resolves_on] do
      assert {today, resolve(prediction, today)} == {today, open}
    end

    assert resolve(prediction, ~D[2026-06-02]).status == :resolved

    # Without today:, the instance's calendar day decides: a call due today
    # is open, one due yesterday waits for its end close (open), one due
    # eight days ago has passed the wait (and, with no close, is
    # unresolved).
    today = Clock.today()
    made_at = DateTime.new!(Date.add(today, -30), ~T[12:00:00.000000], "Etc/UTC")

    for {days_ago, status} <- [{0, :open}, {1, :open}, {8, :unresolved}] do
      resolves_on = Date.add(today, -days_ago)
      opts = [resolves_on: resolves_on, made_at: made_at]
      prediction = predict!(priced!([]), "outperform", "rate:0", opts)
      assert {days_ago, Predictions.resolve(prediction).status} == {days_ago, status}
    end
  end

  # User story (ADR-0055 amendment of 2026-11-05, §2, finality):
  # As the operator quoting an agent's score,
  # I want a call to stay open after its date until its end close is in,
  # so that a resolved call never flips when a late close arrives.
  #
  # Acceptance criteria:
  # - resolves_on has passed and only an older close is stored: open; once a
  #   close dated on or after resolves_on is stored: resolved. The later close
  #   is the evidence that the day's data is in, never the end close.
  # - A security benchmark waits for its own close on or after resolves_on.
  # - 7 days after resolves_on the wait ends: from resolves_on + 8 a call
  #   resolves with what is stored, or reads unresolved with its reason.
  test "a call past its date waits up to 7 days for its end close" do
    # Friday 05-29's 110 stands for Saturday 05-30 and for Monday 06-01.
    friday = {~D[2026-05-29], "110"}
    index = [{~D[2026-03-04], "200"}, {~D[2026-05-29], "230"}]
    hit_from_friday = {:hit, ~D[2026-05-29], "0.1"}

    # {resolves on, the closes after 03-04's 100, the index's closes, what a
    #  read on each day answers: open, a reason, or the outcome, the end
    #  close's date and the excess}
    rows = [
      {"an older close only", @resolves_on, [friday], nil,
       [
         {~D[2026-06-02], :open},
         {~D[2026-06-05], :open},
         {~D[2026-06-08], :open},
         {~D[2026-06-09], hit_from_friday}
       ]},
      # From Friday's 110 it would have read a hit and flipped.
      {"the day's close is in", @resolves_on, [friday, {~D[2026-06-01], "99"}], nil,
       [{~D[2026-06-02], {:miss, ~D[2026-06-01], "-0.01"}}]},
      {"no close at all", @resolves_on, [], nil,
       [{~D[2026-06-08], :open}, {~D[2026-06-09], :no_end_close}]},
      {"a Saturday, Monday's close not in", ~D[2026-05-30], [friday], nil,
       [{~D[2026-06-02], :open}]},
      {"a Saturday, Monday's close in", ~D[2026-05-30], [friday, {~D[2026-06-01], "50"}], nil,
       [{~D[2026-06-02], hit_from_friday}]},
      {"the index's close not in", @resolves_on, [{~D[2026-06-01], "120"}], index,
       [{~D[2026-06-02], :open}]},
      {"the security's close not in, the index's in", @resolves_on, [friday],
       index ++ [{~D[2026-06-01], "250"}], [{~D[2026-06-02], :open}]},
      # The index returned 250 / 200 - 1 = 0.25; 0.2 - 0.25 = -0.05.
      {"the index's close in", @resolves_on, [{~D[2026-06-01], "120"}],
       index ++ [{~D[2026-06-01], "250"}], [{~D[2026-06-02], {:miss, ~D[2026-06-01], "-0.05"}}]}
    ]

    got =
      for {name, resolves_on, closes, index, reads} <- rows, into: %{} do
        security = priced!([{~D[2026-03-04], "100"} | closes])
        benchmark = if index, do: against(index!(index)), else: "rate:0"
        prediction = predict!(security, "outperform", benchmark, resolves_on: resolves_on)
        {name, for({today, _answer} <- reads, do: {today, answer(resolve(prediction, today))})}
      end

    assert got == Map.new(rows, fn {name, _on, _closes, _index, reads} -> {name, reads} end)
  end

  defp answer(%Resolution{status: :open, outcome: nil, security: nil, excess: nil}), do: :open
  defp answer(%Resolution{status: :unresolved, reason: reason}), do: reason

  defp answer(%Resolution{status: :resolved, security: security} = resolution) do
    assert security.end.stands_for == resolution.end_on
    {resolution.outcome, security.end.date, digits(resolution.excess)}
  end

  # User story (ADR-0055 §5 "filtered by ... status ... and due_before"):
  # As the agent coming back to its calls,
  # I want to list them by their derived status and to ask which open calls
  # come due by a date,
  # so that I find the calls to look at without resolving each myself.
  #
  # Acceptance criteria:
  # - list_with_resolution/2 answers each prediction with its resolution,
  #   newest first, under the storage filters of list_predictions/2.
  # - `status` filters by the derived status; an unknown status matches
  #   nothing and mints no atom; `limit` counts what the status kept, and is
  #   at least 1.
  # - `due_before` is the due query: OPEN predictions whose resolves_on is
  #   on or before the date, so a call already resolved is not due, and a
  #   call past its date that still waits for its end close is.
  # - `resolves_from` and `resolves_to` bound resolves_on, both inclusive.
  test "the calls are listed by status, by due date and by the date they resolve on" do
    priced = priced!([{~D[2026-03-03], "100"}, {~D[2026-06-01], "110"}])

    # Oldest first. Read on 2026-11-05: `today` is its date, `awaiting` is four
    # days past its date with no close since 06-01.
    calls = [
      resolved: {priced, ~D[2026-06-01]},
      unresolved: {priced!([]), ~D[2026-06-01]},
      today: {priced, ~D[2026-11-05]},
      soon: {priced, ~D[2026-12-01]},
      later: {priced, ~D[2027-03-01]},
      awaiting: {priced, ~D[2026-11-01]}
    ]

    names =
      for {name, {security, resolves_on}} <- calls, into: %{} do
        {predict!(security, "outperform", "rate:0", resolves_on: resolves_on).id, name}
      end

    all = Predictions.list_with_resolution([], today: @today)

    assert for(%{prediction: p, resolution: r} <- all, do: {names[p.id], r.status}) == [
             awaiting: :open,
             later: :open,
             soon: :open,
             today: :open,
             unresolved: :unresolved,
             resolved: :resolved
           ]

    assert %{resolution: %Resolution{outcome: :hit}} = List.last(all)
    assert %{resolution: %Resolution{reason: :no_start_close}} = Enum.at(all, 4)

    with_resolution = fn filters, today ->
      filters
      |> Predictions.list_with_resolution(today: today)
      |> Enum.map(&names[&1.prediction.id])
    end

    stored = fn filters, today ->
      filters |> Predictions.list_predictions(today: today) |> Enum.map(&names[&1.id])
    end

    december = ~D[2026-12-01]
    range = [resolves_from: ~D[2026-11-05], resolves_to: december]

    rows = [
      {with_resolution, [status: :open], @today, [:awaiting, :later, :soon, :today]},
      {with_resolution, [status: "resolved"], @today, [:resolved]},
      {with_resolution, [status: :unresolved], @today, [:unresolved]},
      {with_resolution, [status: "nobody_status_zz"], @today, []},
      {with_resolution, [author: "nobody_zz", limit: 1], @today, []},
      # The one resolved call is found behind four newer open ones.
      {with_resolution, [status: :resolved, limit: 1], @today, [:resolved]},
      {with_resolution, [status: :open, limit: 2], @today, [:awaiting, :later]},
      {with_resolution, [due_before: december], @today, [:awaiting, :soon, :today]},
      {with_resolution, [due_before: december, status: :resolved], @today, []},
      {stored, [due_before: december], @today, [:awaiting, :soon, :today]},
      {stored, [due_before: ~D[2026-11-05]], @today, [:awaiting, :today]},
      {stored, [due_before: ~D[2026-11-04]], @today, [:awaiting]},
      {stored, [due_before: ~D[2026-10-31]], @today, []},
      # Eight days after 11-05 both waits have ended.
      {stored, [due_before: december], ~D[2026-11-13], [:soon]},
      {stored, range, @today, [:soon, :today]},
      {stored, [resolves_to: ~D[2026-06-01]], @today, [:unresolved, :resolved]},
      {stored, [resolves_from: ~D[2027-03-01]], @today, [:later]},
      {stored, [resolves_from: ~D[2027-03-02]], @today, []}
    ]

    assert for({list, filters, today, _found} <- rows, do: {filters, list.(filters, today)}) ==
             for({_list, filters, _today, found} <- rows, do: {filters, found})

    assert_raise ArgumentError, fn -> String.to_existing_atom("nobody_status_zz") end

    for filters <- [[limit: 0], [status: :open, limit: 0]] do
      assert_raise ArgumentError, ~r/:limit: 0/, fn -> with_resolution.(filters, @today) end
    end
  end

  # User story (#1505, N-28 of the security review of 2026-11-11):
  # As the operator whose agent asks for its newest resolved calls,
  # I want the limit to bound how many calls are resolved, not only how many
  # are answered,
  # so that a small question stays small however many calls are recorded.
  #
  # Acceptance criteria:
  # - With a status and a limit the calls are resolved newest first and only
  #   until the status has kept that many.
  # - The answer is the one a full read gives, across every batch, also where
  #   calls were made at the same moment, and where the status kept fewer.
  # - `ids` names the calls to read.
  test "a limit bounds the calls a status resolves" do
    priced = priced!([{~D[2026-03-04], "100"}, {~D[2026-06-01], "110"}])
    oldest = predict!(priced!([]), "outperform", "rate:0")
    for _n <- 1..120, do: predict!(priced, "outperform", "rate:0")

    read = fn filters ->
      {entries, queries} =
        capture_queries(fn -> Predictions.list_with_resolution(filters, today: @today) end)

      {Enum.map(entries, & &1.prediction.id),
       Enum.count(queries, &(&1.query =~ ~s(FROM "security_quotes")))}
    end

    {all, _closes} = read.([])
    {resolved, every_close} = read.(status: :resolved)
    assert resolved == all -- [oldest.id]

    for limit <- [1, 50, 51, 119, 120, 121, 500] do
      {ids, closes} = read.(status: :resolved, limit: limit)
      assert {limit, ids} == {limit, Enum.take(resolved, limit)}
      if limit <= 50, do: assert(closes < every_close / 2)
    end

    assert {[id], _closes} = read.(status: :unresolved, limit: 1)
    assert id == oldest.id

    some = [Enum.at(all, 7), Enum.at(all, 90)]
    assert {^some, _closes} = read.(ids: Enum.reverse(some))
  end
end
