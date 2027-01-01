defmodule Portfolixir.Crashes.ComparisonTest do
  # ADR-0058, amendment of 2027-01-01, J3 to J5: several windows side by side,
  # a row per security and a cell per window. Every name and figure is
  # synthetic.
  #
  # The foreign security is in New Zealand dollars: a rate is one row per
  # currency and day, and no other async module stores NZD on these days.
  # group: :crash_benchmark -- the crash benchmark is one settings row for the
  # instance (`Portfolixir.LockTable` row 27).
  use Portfolixir.DataCase, async: true, group: :crash_benchmark

  import Portfolixir.CrashFixtures, only: [choose_crash_benchmark!: 1, manual_window!: 3]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      put_quotes!: 2,
      put_rate!: 3,
      split!: 3
    ]

  alias Portfolixir.Crashes

  @today ~D[2025-06-30]

  # Four falls of an NZD index: a crash and a dip that both ended, a dip that
  # ended, and a crash that still runs.
  @peaks %{
    crash: ~D[2023-01-10],
    dip: ~D[2023-07-10],
    late: ~D[2024-02-12],
    running: ~D[2025-03-03]
  }

  defp world! do
    index = create_security!(name: "Synthetic Falls Index", ticker: "SFI", currency: "NZD")

    put_quotes!(index, [
      {~D[2023-01-10], "100"},
      {~D[2023-02-10], "80"},
      {~D[2023-04-11], "101"},
      {~D[2023-05-10], "104"},
      {~D[2023-07-10], "110"},
      {~D[2023-08-10], "103"},
      {~D[2023-09-11], "111"},
      {~D[2023-11-10], "112"},
      {~D[2024-02-12], "130"},
      {~D[2024-03-12], "121"},
      {~D[2024-05-13], "131"},
      {~D[2024-06-12], "132"},
      {~D[2025-03-03], "150"},
      {~D[2025-04-07], "120"},
      {~D[2025-06-27], "135"}
    ])

    for {date, rate} <- [
          {~D[2022-12-30], "1.6800"},
          {~D[2023-02-09], "1.7010"},
          {~D[2023-05-02], "1.7770"},
          {~D[2023-08-10], "1.8230"},
          {~D[2024-03-11], "1.7680"},
          {~D[2025-04-04], "1.9510"}
        ],
        do: put_rate!("NZD", date, rate)

    quoted = fn name, ticker, opts, quotes ->
      security = create_security!([name: name, ticker: ticker] ++ opts)
      put_quotes!(security, quotes)
      security
    end

    steady =
      quoted.("Synthetic Steady", "SST", [], [
        {~D[2023-01-10], "50"},
        {~D[2023-02-10], "48"},
        {~D[2023-02-20], "51"},
        {~D[2023-05-10], "52"},
        {~D[2023-07-10], "55"},
        {~D[2023-08-10], "54"},
        {~D[2023-08-15], "56"},
        {~D[2023-11-10], "57"},
        {~D[2024-02-12], "60"},
        {~D[2024-03-12], "58"},
        {~D[2024-05-13], "61"},
        {~D[2024-06-12], "62"},
        {~D[2025-03-03], "70"},
        {~D[2025-04-07], "66"},
        {~D[2025-06-27], "69"}
      ])

    # In the index's own currency, with the index's own falls in 2024: equal
    # is not less, and back on the same day is not earlier.
    twin =
      quoted.("Synthetic Twin", "STW", [currency: "NZD"], [
        {~D[2023-01-09], "20"},
        {~D[2023-02-08], "13"},
        {~D[2023-05-10], "17.5"},
        {~D[2023-07-10], "18"},
        {~D[2023-08-10], "15"},
        {~D[2023-11-10], "17"},
        {~D[2024-02-12], "26"},
        {~D[2024-03-12], "24.2"},
        {~D[2024-05-13], "26.2"},
        {~D[2024-06-12], "26.5"},
        {~D[2025-03-03], "30"},
        {~D[2025-04-07], "21"}
      ])

    # A 3:1 split inside the first fall; the closes are the stored ones.
    divided =
      quoted.("Synthetic Divided", "SDV", [], [
        {~D[2023-01-10], "90"},
        {~D[2023-02-10], "25"},
        {~D[2023-04-20], "31"},
        {~D[2023-05-10], "31.5"},
        {~D[2023-07-10], "33"},
        {~D[2023-08-10], "31"},
        {~D[2023-11-10], "34"},
        {~D[2024-02-12], "35"},
        {~D[2024-03-12], "34"},
        {~D[2024-05-13], "36"},
        {~D[2024-06-12], "37"},
        {~D[2025-03-03], "40"},
        {~D[2025-04-07], "41"},
        {~D[2025-06-27], "42"}
      ])

    # No close within seven days of the dip's low, and none after 2024.
    gapped =
      quoted.("Synthetic Gapped", "SGP", [], [
        {~D[2023-01-10], "10"},
        {~D[2023-02-10], "9"},
        {~D[2023-05-10], "9.5"},
        {~D[2023-07-10], "11"},
        {~D[2023-08-01], "10"},
        {~D[2024-02-12], "12"},
        {~D[2024-03-12], "8"}
      ])

    young =
      quoted.("Synthetic Young", "SYG", [], [
        {~D[2024-12-02], "5"},
        {~D[2025-03-03], "6"},
        {~D[2025-04-07], "4"},
        {~D[2025-04-28], "6.5"},
        {~D[2025-06-27], "7"}
      ])

    quoted.("Synthetic Unrated", "SUR", [currency: "HUF"], [
      {~D[2023-01-10], "7"},
      {~D[2023-02-10], "6"}
    ])

    depot = base_world(name: "Synthetic Dips Portfolio")
    buy!(depot, divided, quantity: "1", price: "90", date: ~D[2023-01-10])
    split!(divided, ~D[2023-01-25], {3, 1})
    buy!(depot, steady, quantity: "2", price: "48", date: ~D[2023-02-10])

    choose_crash_benchmark!(index)

    %{index: index, steady: steady, twin: twin, divided: divided, gapped: gapped, young: young}
  end

  defp key(index, name), do: "d:#{index.id}:#{@peaks[name]}"

  defp compare!(universe, opts \\ []) do
    {:ok, comparison} = Crashes.comparison(universe, Keyword.put_new(opts, :today, @today))
    comparison
  end

  defp row(comparison, security),
    do: Enum.find(comparison.rows, &(&1.security.id == security.id))

  defp names(comparison), do: Enum.map(comparison.rows, & &1.security.name)

  # What the lists of one window say about each security, in a cell's words.
  defp from_the_lists(key) do
    lists =
      for list <- ["losers", "rebounders"] do
        {:ok, read} =
          Crashes.rankings(key, "catalogue",
            list: list,
            limit: 50,
            include_unanswered: true,
            today: @today
          )

        read
      end

    [fall, rebound] = Enum.map(lists, &figures/1)

    cells =
      Map.new(fall.figures, fn {id, {return, reason}} ->
        {rise, rise_reason} = rebound.figures[id]

        {id,
         Map.merge(
           %{return: return, return_reason: reason, rise_reason: rise_reason},
           rise || %{rise: nil, back_on: nil, days_back: nil, not_yet: nil}
         )}
      end)

    %{cells: cells, fall: fall.reference, rise: rebound.reference, lists: lists}
  end

  defp figures(%{list: list} = read) do
    answered =
      Map.new(read.entries, fn entry ->
        figure =
          if list == "losers",
            do: entry.return,
            else: %{
              rise: entry.return,
              back_on: entry.back_on,
              days_back: entry.days_back,
              not_yet: entry.not_yet
            }

        {entry.security.id, {figure, nil}}
      end)

    unanswered = Map.new(read.unanswered_entries, &{&1.security.id, {nil, &1.reason}})
    %{figures: Map.merge(answered, unanswered), reference: read.reference}
  end

  # User story (ADR-0058, amendment of 2027-01-01, J3):
  # As the operator, or the agent I run,
  # I want the newest falls side by side, a row per security,
  # so that I see who held and who came back without reading one list a fall.
  #
  # Acceptance criteria:
  # - Every cell is the figure the lists of that window answer for that
  #   security, digit for digit, the reason included when there is none: a
  #   security in a foreign currency, one that split inside the fall, one
  #   without a close near the low, one too young, one without a rate.
  # - The benchmark's own row is the lists' reference.
  # - The windows are the newest first, each with its depth, whether it still
  #   runs, and what the rise beside it is measured to.
  test "every cell is the figure the lists of its window answer" do
    %{index: index, twin: twin, young: young, gapped: gapped} = world!()
    comparison = compare!("catalogue", min_depth: :dip)

    keys = Enum.map([:running, :late, :dip, :crash], &key(index, &1))
    assert Enum.map(comparison.windows, & &1.key) == keys

    assert Enum.map(comparison.windows, &{&1.depth, &1.provisional}) ==
             [{:crash, true}, {:dip, false}, {:dip, false}, {:crash, false}]

    assert length(comparison.rows) == 6
    assert comparison.securities == 6

    for {key, position} <- Enum.with_index(keys) do
      lists = from_the_lists(key)
      window = Enum.at(comparison.windows, position)
      [_losers, rebounders] = lists.lists

      assert Map.take(window, [:measured_to, :rise_provisional, :completes_on]) == %{
               measured_to: rebounders.measured_to,
               rise_provisional: rebounders.provisional,
               completes_on: rebounders.completes_on
             }

      for row <- comparison.rows do
        assert {row.security.name, Enum.at(row.cells, position)} ==
                 {row.security.name, Map.put(lists.cells[row.security.id], :key, key)}
      end

      assert %{key: ^key, return: return, rise: rise} =
               Enum.at(comparison.reference.cells, position)

      assert {return, rise} == {lists.fall.return, lists.rise.return}
    end

    # The seed shows what it is there for.
    reasons = fn security, field -> comparison |> row(security) |> cells(field) end
    assert reasons.(young, :return_reason) == [nil | List.duplicate("no_close_at_start", 3)]
    assert reasons.(gapped, :return_reason) == ["no_close_at_start", nil, "no_close_at_end", nil]
    assert [_running, late | _rest] = reasons.(twin, :return)
    assert Enum.at(comparison.reference.cells, 1).return == late
  end

  defp cells(row, field), do: Enum.map(row.cells, &Map.fetch!(&1, field))

  # User story (J4):
  # As the operator, or the agent I run,
  # I want to know in how many of the falls a security held better than the
  # market and in how many it was back sooner, and of how many,
  # so that four of five reads differently from one of one.
  #
  # Acceptance criteria:
  # - A window that still runs is shown and counted nowhere.
  # - An equal return is not less, and back on the same day is not earlier.
  # - A window in which the security could not be measured is not in its n.
  # - One never back is in the n and not in the count.
  # - A manual window is shown on request only, and counted nowhere.
  # - Without a crash benchmark no row has a count.
  test "the counts take finished falls only and name how many there were" do
    world = world!()
    manual = manual_window!("Synthetic Chosen Fall", ~D[2023-01-10], ~D[2023-02-10])
    comparison = compare!("catalogue", min_depth: :dip)

    counts = fn comparison, security ->
      row = row(comparison, security)
      {{row.fell_less.count, row.fell_less.n}, {row.back_first.count, row.back_first.n}}
    end

    assert counts.(comparison, world.steady) == {{3, 3}, {2, 3}}
    assert counts.(comparison, world.twin) == {{0, 3}, {0, 3}}
    assert counts.(comparison, world.divided) == {{3, 3}, {0, 3}}
    assert counts.(comparison, world.gapped) == {{1, 2}, {0, 1}}
    assert counts.(comparison, world.young) == {{0, 0}, {0, 0}}

    refute Enum.any?(comparison.windows, &(&1.key == manual))
    assert Enum.map(comparison.windows, & &1.counted) == [false, true, true, true]

    asked = compare!("catalogue", min_depth: :dip, include_manual: true)
    assert %{kind: "manual", counted: false} = Enum.find(asked.windows, &(&1.key == manual))
    assert counts.(asked, world.steady) == counts.(comparison, world.steady)

    choose_crash_benchmark!(nil)
    bare = compare!("catalogue", min_depth: :dip, include_manual: true)

    assert %{benchmark: nil, reference: nil, reason: "no_crash_benchmark"} = bare
    assert Enum.map(bare.windows, & &1.key) == [manual]
    assert counts.(bare, world.steady) == {{0, 0}, {0, 0}}

    assert row(bare, world.steady).cells == [
             %{hd_cell(asked, world.steady, manual) | key: manual}
           ]
  end

  defp hd_cell(comparison, security, key),
    do: comparison |> row(security) |> Map.fetch!(:cells) |> Enum.find(&(&1.key == key))

  # User story (J5):
  # As the operator, or the agent I run,
  # I want to put the rows in the order my question asks for,
  # so that the answer to it stands on top.
  #
  # Acceptance criteria:
  # - By either count: the higher share first, of equal shares the larger n,
  #   then the lists' order of ties; a row without a count comes last.
  # - By a window's return or rise, the highest first; by its days back, the
  #   fewest first, one not back yet after them, a row without the figure last.
  # - By name, as the lists order ties. No answer carries a rank.
  # - An order that names a window the answer does not show is refused, as is
  #   any other value.
  test "the rows stand in the order that was asked for" do
    %{index: index} = world!()
    order = fn order -> "catalogue" |> compare!(min_depth: :dip, order: order) |> names() end
    short = fn names -> Enum.map(names, &String.replace_prefix(&1, "Synthetic ", "")) end

    assert short.(order.("fell_less")) == ~w(Divided Steady Gapped Twin Unrated Young)
    assert order.("fell_less") == "catalogue" |> compare!(min_depth: :dip) |> names()
    assert short.(order.("back_first")) == ~w(Steady Divided Twin Gapped Unrated Young)
    assert short.(order.("name")) == ~w(Divided Gapped Steady Twin Unrated Young)

    crash = key(index, :crash)

    assert short.(order.("return:" <> crash)) == ~w(Steady Gapped Divided Twin Unrated Young)
    assert short.(order.("days_back:" <> crash)) == ~w(Steady Divided Gapped Twin Unrated Young)
    running = order.("days_back:" <> key(index, :running))
    assert short.(running) == ~w(Divided Young Steady Gapped Twin Unrated)

    assert [_first | _rest] = rises = compare!("catalogue", order: "rise:" <> crash).rows

    for [a, b] <- rises |> Enum.map(&hd_rise(&1, crash)) |> Enum.chunk_every(2, 1, :discard),
        a && b,
        do: assert(Decimal.compare(a, b) != :lt)

    refute rises |> hd() |> Map.has_key?(:rank)

    for bad <- ["return:" <> key(index, :dip), "best", "return:", "rise:m:1"] do
      assert {bad, Crashes.comparison("catalogue", order: bad, today: @today)} ==
               {bad, {:error, :invalid_order}}
    end
  end

  defp hd_rise(row, key), do: Enum.find(row.cells, &(&1.key == key)).rise

  # Acceptance criteria (J1 to J3):
  # - The crashes alone unless the caller asks for the dips; the newest
  #   `windows` of them, eight unless asked, at most twenty.
  # - `held` and `view:<id>` as the lists read them; the limit cuts the rows
  #   and `securities` still counts them all.
  # - Each refusal by its name, before anything is read.
  test "the universe, the depth and the numbers are the caller's" do
    %{index: index} = world!()

    assert Enum.map(compare!("held").windows, & &1.key) ==
             Enum.map([:running, :crash], &key(index, &1))

    assert "held" |> compare!(order: "name") |> names() ==
             ["Synthetic Divided", "Synthetic Steady"]

    newest = compare!("held", min_depth: :dip, windows: 2, limit: 1)
    assert Enum.map(newest.windows, & &1.key) == Enum.map([:running, :late], &key(index, &1))
    assert {length(newest.rows), newest.securities} == {1, 2}

    for {universe, opts, refusal} <- [
          {"all", [], :invalid_universe},
          {"held", [windows: 0], :invalid_windows},
          {"held", [windows: 21], :invalid_windows},
          {"held", [limit: 0], :invalid_limit},
          {"held", [order: "best"], :invalid_order},
          {"view:999999999", [], :view_not_found}
        ] do
      assert {universe, opts, Crashes.comparison(universe, opts)} ==
               {universe, opts, {:error, refusal}}
    end
  end

  # Acceptance criteria (the plan's D-1.4): the read asks the database as many
  # times for four falls as for one, and for six securities as for two. The
  # closes alone come twenty securities at a time, so that what the read holds
  # does not grow with the depot: one query more for each further twenty.
  test "the number of queries follows neither the falls nor the securities" do
    %{index: index} = world!()

    count = fn universe, opts ->
      {_comparison, queries} = capture_queries(fn -> compare!(universe, opts) end)
      length(queries)
    end

    one = count.("catalogue", windows: 1)
    assert one > 0
    assert count.("catalogue", min_depth: :dip, windows: 20) == one

    for n <- 1..4 do
      security = create_security!(name: "Synthetic More #{n}", ticker: "SM#{n}")
      put_quotes!(security, [{~D[2025-03-03], "10"}, {~D[2025-04-07], "#{n}"}])
    end

    assert count.("catalogue", min_depth: :dip, windows: 20) == one

    for n <- 5..19 do
      security = create_security!(name: "Synthetic More #{n}", ticker: "SM#{n}")
      put_quotes!(security, [{~D[2025-03-03], "10"}, {~D[2025-04-07], "#{n}"}])
    end

    {comparison, queries} = capture_queries(fn -> compare!("catalogue", min_depth: :dip) end)
    assert comparison.securities > 20
    assert length(queries) == one + 1

    for %{security: %{name: "Synthetic More " <> n}, cells: cells} <- comparison.rows do
      fall = Enum.find(cells, &(&1.key == key(index, :running)))
      risen = n |> Decimal.new() |> Decimal.div(10) |> Decimal.sub(1)
      assert {n, Decimal.equal?(fall.return, risen)} == {n, true}
    end

    ids = for %{params: params} <- queries, list when is_list(list) <- params, do: length(list)
    assert 20 in ids
  end

  # User story (Sprint 44, closing act, lens 2):
  # As the operator with a security whose closes stopped, or come once a month,
  # I want the row to say since when it is priced,
  # so that a fall without a figure is not taken for one before its time.
  #
  # Acceptance criteria:
  # - A row names the day of the security's first close above 0, whatever the
  #   falls shown; nil for one that has none.
  test "a row says since when its security is priced" do
    %{steady: steady, young: young} = world!()
    unpriced = create_security!(name: "Synthetic Unpriced", ticker: "SUP")
    store_close!(unpriced, ~D[2024-01-02], "0")

    comparison = compare!("catalogue", windows: 1)
    first = fn security -> row(comparison, security).first_close_on end

    assert first.(steady) == ~D[2023-01-10]
    assert first.(young) == ~D[2024-12-02]
    assert first.(unpriced) == nil
  end

  # Acceptance criteria (AGENTS.md, the computation basis; ADR-0058 §7, §8):
  # - The basis names the rule and both thresholds, what a cell and a count
  #   is, what is not counted, the order, the gaps and survivorship.
  test "the basis says what a cell and a count rest on" do
    world!()
    basis = compare!("held", min_depth: :dip).basis

    assert %{rule: "peak_trough_v1", min_depth: "dip", threshold: "0.05", order: "fell_less"} =
             basis

    assert basis.counts =~ "finished"
    assert basis.counts =~ "manual"
    assert basis.cells =~ "WindowReturn.price_return/3"
    assert basis.survivorship =~ "removed"
    assert basis.gaps =~ "never"
  end
end
