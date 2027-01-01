defmodule Portfolixir.Portfolios.Performance.CalendarReturnsTest do
  # The return and the money result of each calendar month and year, cut out of
  # the daily walk the performance reads make (ADR-0063 §1).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book_cash!: 4,
      book_days!: 3,
      create_security!: 1,
      view_over!: 2
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.CalendarReturns

  @today ~D[2026-02-10]

  # Invented figures. Ten units at 100 in November 2024, ten more in January,
  # all of it sold and paid out in February, ten bought again in October.
  defp invested! do
    world = base_world()
    fund = create_security!(ticker: nil)

    book_days!(world, fund, [
      {~D[2024-11-15], deposit: "1000", buy: {"10", "100"}, close: "100"},
      {~D[2024-11-29], close: "110"},
      {~D[2024-12-31], close: "99"},
      {~D[2025-01-15], deposit: "990", buy: {"10", "99"}, close: "99"},
      {~D[2025-01-31], close: "108.9"},
      {~D[2025-02-14], sell: {"20", "108.9"}},
      {~D[2025-10-06], deposit: "1089", buy: {"10", "108.9"}, close: "108.9"},
      {~D[2025-10-31], close: "119.79"},
      {~D[2026-01-30], close: "131.769"}
    ])

    book_cash!(world, "removal", "2178", ~D[2025-02-14])
    Map.put(world, :fund, fund)
  end

  defp calendar!(world, opts) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id, [calendar: true] ++ opts)
    result.calendar
  end

  # A month's figures on one line: the return, the result and, where the walk
  # covers it in part, its days.
  defp line(%{return: return, result: result, partial: partial}),
    do: {digits(return, 12), digits(result), partial && {partial.days, partial.days_in_month}}

  defp months(year), do: for(month <- 1..12, do: line(year.months[month]))

  # A walk of the points given, each `{day, value, flow}`.
  defp walk([{first, _, _} | _] = days, today) do
    %{
      base_currency: "EUR",
      first_date: first,
      today: today,
      daily:
        for {date, value, flow} <- days do
          %{date: date, value: Decimal.new(value), flow: Decimal.new(flow)}
        end
    }
  end

  # `value` and no flow on every day from `first` to `last`.
  defp still(first, last, value), do: for(day <- Date.range(first, last), do: {day, value, "0"})

  # User story (ADR-0063 §1):
  # As the operator reading my returns month by month,
  # I want each month, and the year above them, from the walk the performance
  # draws,
  # so that the grid and the chart never disagree.
  #
  # Acceptance criteria:
  # - The newest year comes first, each with its twelve months.
  # - A month is measured from the close before its first day to the close of
  #   its last; money paid in on the way moves neither its return nor its
  #   result.
  # - A month without holdings is null and does not break the year's product; a
  #   month outside the walk is null too.
  # - The first and the running month say how many of their days the walk has.
  # - A year's return is the walk's for the same span, digit for digit, and the
  #   product of its months; its result is their sum.
  test "the months of a year multiply to it, and the year is the walk's" do
    world = invested!()
    calendar = calendar!(world, today: @today)

    none = {nil, nil, nil}

    assert {calendar.start_date, calendar.end_date} == {~D[2024-11-15], @today}

    assert for(year <- calendar.years, do: {year.year, months(year)}) == [
             {2026, [{"0.1", "119.79", nil}, {"0", "0", {10, 28}}] ++ List.duplicate(none, 10)},
             {2025,
              [{"0.1", "198", nil}, {"0", "0", nil}] ++
                List.duplicate(none, 7) ++
                [{"0.1", "108.9", nil}, {"0", "0", nil}, {"0", "0", nil}]},
             {2024, List.duplicate(none, 10) ++ [{"0.1", "100", {16, 30}}, {"-0.1", "-110", nil}]}
           ]

    for year <- calendar.years do
      {:ok, walked} =
        Performance.for_portfolio(world.portfolio.id, period: {:year, year.year}, today: @today)

      assert {year.year, year.return, digits(year.result)} ==
               {year.year, walked.ttwror, digits(walked.result)}

      product =
        for %{return: %Decimal{} = return} <- Map.values(year.months), reduce: Decimal.new(1) do
          growth -> Decimal.mult(growth, Decimal.add(1, return))
        end

      assert digits(Decimal.sub(product, 1), 12) == digits(year.return, 12)
    end
  end

  # User story (ADR-0063 §1):
  # As the operator whose history is no plain row of full months,
  # I want a month to say what the walk knows of it and nothing more,
  # so that no cell reads as a calm month that was none.
  test "a month says what the walk knows of it" do
    # The walk's days and today; then the months that are not null.
    table = [
      {"a first day on the first covers the month",
       still(~D[2026-01-02], ~D[2026-01-31], "100")
       |> List.insert_at(0, {~D[2026-01-01], "100", "100"}), ~D[2026-01-31],
       [{1, {"0", "0", nil}}]},
      {"the first month is the running one",
       [{~D[2026-01-05], "100", "100"}, {~D[2026-01-06], "110", "0"}], ~D[2026-01-06],
       [{1, {"0.1", "10", {2, 31}}}]},
      # A view's walk starts with its portfolio's first booking, whatever the view
      # held that day.
      {"days before anything was held are no days of the grid",
       still(~D[2025-11-03], ~D[2026-01-19], "0") ++
         [{~D[2026-01-20], "100", "100"}, {~D[2026-01-21], "105", "0"}], ~D[2026-01-21],
       [{1, {"0.05", "5", {2, 31}}}]},
      # Interest on an overdraft: no base for a return, and money lost.
      {"a month in debt has a result and no return",
       [{~D[2026-01-01], "-100", "-100"}] ++
         still(~D[2026-01-02], ~D[2026-01-30], "-100") ++ [{~D[2026-01-31], "-105", "0"}],
       ~D[2026-01-31], [{1, {nil, "-5", nil}}]},
      {"after a total loss new money has a return of its own",
       [{~D[2026-01-30], "100", "100"}, {~D[2026-01-31], "0", "0"}] ++
         [{~D[2026-02-01], "50", "50"}, {~D[2026-02-02], "60", "0"}], ~D[2026-02-02],
       [{1, {"-1", "-100", {2, 31}}}, {2, {"0.2", "10", {2, 28}}}]}
    ]

    read =
      for {name, days, today, _months} <- table do
        %{years: [year]} = CalendarReturns.of(walk(days, today))

        {name,
         for({line, month} <- Enum.with_index(months(year), 1), line != {nil, nil, nil}) do
           {month, line}
         end}
      end

    assert read == for({name, _days, _today, months} <- table, do: {name, months})

    nothing = walk(still(~D[2026-01-01], ~D[2026-01-03], "0"), ~D[2026-01-03])

    for empty <- [nothing, %{nothing | daily: [], first_date: nil}] do
      assert %{start_date: nil, end_date: ~D[2026-01-03], years: []} = CalendarReturns.of(empty)
    end
  end

  # User story (ADR-0063 §1 and §3):
  # As the operator's agent asking for the months beside the performance,
  # I want them from the walk that read made, for the scope I asked for, up to
  # the day it is where the instance runs,
  # so that the grid costs no second walk, and a night hour books no month of
  # another day.
  #
  # Acceptance criteria:
  # - The read sends the same queries with the months as without them, and has
  #   no `calendar` unless asked.
  # - The months are the whole history's, whatever period was asked for.
  # - A view reads its own months; no view reads every account's.
  # - The last day is the operator's today, and the basis names the zone.
  test "the months come from the read's own walk, for its scope, to the operator's day" do
    world = invested!()
    id = world.portfolio.id
    sent = fn opts -> capture_queries(fn -> Performance.for_portfolio(id, opts) end) end

    {{:ok, plain}, queries} = sent.(today: @today)
    {{:ok, asked}, with_months} = sent.(today: @today, calendar: true)

    refute is_map_key(plain, :calendar)
    assert length(with_months) == length(queries)
    assert calendar!(world, today: @today, period: {:year, 2024}).years == asked.calendar.years

    depot_only = view_over!([world.depot], [])

    for {name, view_id} <- [{"no view", nil}, {"the depot alone", depot_only.id}] do
      {:ok, across} = Performance.for_view(view_id, today: @today, calendar: true)
      [_running, year, _first] = across.calendar.years
      assert {name, months(year)} == {name, months(Enum.at(asked.calendar.years, 1))}
    end

    now = calendar!(world, [])
    assert now.end_date == Clock.today()
    assert now.computation_basis.time_zone == Clock.zone()
    assert now.computation_basis.window == %{start_date: ~D[2024-11-15], end_date: now.end_date}
  end
end
