defmodule PortfolixirWeb.Browser.DashboardMonthsTest do
  # The widgets of calendar months in a real browser (ADR-0063; board
  # `ux-design-2027-01-01-sprint46/01` ⑦ and ⑧), through `dashboard_months.js`: what
  # stands in each tile at each width, what its switch does when it is pressed
  # and how well a figure reads on its shade. Their figures against the API and
  # their words: monthly_returns_test.exs and trading_activity_test.exs in
  # test/portfolixir_web/dashboard/widgets/.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the processes the browser's
  # requests start read the world seeded once for the walk. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_days!: 3,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      sell!: 3,
      view!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_months.js", __DIR__)

  # A fund's months, in per cent: every step of a shade, up and down.
  @moves [1, -1, 2, -2, 3, -4, 5, -6, 8, -9, 12, -13]

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    args = Map.merge(world!(), %{base_url: base_url, locales: locales()})
    %{found: run!(@script, args)}
  end

  # Invented depots whose months differ only in size: amounts of up to four, six
  # and seven figures, over the seven years to today, and one that traded. Beside
  # each on the grid stands a tile with a figure, whose lines the row shares.
  defp world! do
    year = Clock.today().year

    items =
      for {units, n} <- Enum.with_index(["700", "9000", "90000"]),
          view = fund!(units, year),
          {kind, size, col, row} <- [
            {"monthly_returns", "L", 1, 1},
            {"total_value", "L", 7, 1},
            {"monthly_returns", "row", 1, 5}
          ],
          do: item(kind, size, col, 10 * n + row, %{"view_id" => view.id})

    {trades, rated} = trades!(year)

    traded =
      for {kind, size, col, row, view} <- [
            {"trading_activity", "M", 1, 1, trades},
            {"total_value", "M", 7, 1, trades},
            {"trading_activity", "L", 1, 5, trades},
            {"total_value", "L", 7, 5, trades},
            {"trading_activity", "row", 1, 9, trades},
            {"trading_activity", "M", 1, 13, rated},
            {"total_value", "M", 7, 13, rated},
            {"trading_activity", "M", 1, 17, trades}
          ],
          # The last stands alone, and its own period takes a line of its head.
          do: item(kind, size, col, row, Map.merge(%{"view_id" => view.id}, pinned(kind, row)))

    %{
      months: "/dashboards/#{dashboard!("Months", items).id}",
      trades: "/dashboards/#{dashboard!("Trades", traded).id}?period=max"
    }
  end

  defp fund!(units, year) do
    world = base_world()
    first = Date.new!(year - 6, 4, 14)
    months = Stream.iterate(Date.end_of_month(first), &(&1 |> Date.add(1) |> Date.end_of_month()))

    closes =
      months
      |> Enum.take_while(&(not Date.after?(&1, Clock.today())))
      |> Enum.zip(Stream.cycle(@moves))
      |> Enum.scan({first, 0, Decimal.new(100)}, fn {day, move}, {_day, _move, close} ->
        {day, move,
         close |> Decimal.mult(Decimal.new(100 + move)) |> Decimal.div(100) |> Decimal.round(4)}
      end)

    opening =
      {first, deposit: "#{String.to_integer(units) * 100}", buy: {units, "100"}, close: "100"}

    fund = create_security!(ticker: nil)

    book_days!(world, fund, [
      opening | for({day, _move, close} <- closes, do: {day, close: close})
    ])

    view_over!([world.depot], [world.cash])
  end

  # A view of trades of up to six figures: a large buy, then buys and sells in
  # every second month of two years, a small one among them, a delivery, and a
  # buy in a currency without a rate, whose line takes its room at every size. And
  # the view without that buy.
  defp pinned("trading_activity", 17), do: %{"period" => "max"}
  defp pinned(_kind, _row), do: %{}

  defp trades!(year) do
    [world, abroad] = [base_world(), base_world(name: "Abroad", currency: "SEK")]
    [fund, foreign] = [create_security!(ticker: nil), create_security!(currency_code: "SEK")]
    buy!(world, fund, quantity: "9000", price: "100", date: Date.new!(year - 5, 4, 14))
    buy!(abroad, foreign, currency: "SEK", date: Date.new!(year - 1, 5, 4))

    for back <- [2, 1], month <- 1..12//2, on = &Date.new!(year - back, month, &1) do
      buy!(world, fund, quantity: "#{month * 150}", price: "100", fees: "12.5", date: on.(8))

      sell!(world, fund,
        quantity: "#{if month == 3, do: 1, else: month * 110}",
        price: "100",
        fees: "9.9",
        taxes: "1250",
        date: on.(21)
      )
    end

    delivery!(world, "inbound_delivery", fund, "5", Date.new!(year - 1, 2, 3))
    [rated, all] = [bucket!("Rated"), bucket!("All")]

    for {depot, buckets} <- [{world.depot, [rated.id, all.id]}, {abroad.depot, [all.id]}],
        do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, buckets)

    {view!("All", [all]), view!("Rated", [rated])}
  end

  # User story (ADR-0063 §1; board ⑦):
  # As the operator on a phone, a tablet or a desk,
  # I want every year as one row of the table, whole in its tile,
  # so that I see my years at a glance without opening or scrolling anything.
  #
  # Acceptance criteria:
  # - No figure that is seen, month or year is cut, over the footer or out of its
  #   cell, in
  #   per cent or in money of up to seven figures, in Inter and in DejaVu Sans,
  #   also beside a tile whose figure and lines share the row;
  #   the page never scrolls sideways; nothing is under 12 px.
  # - An L draws the same six years and „Zeile“ the same seven at every width
  #   (ADR-0062: a size is one content), each on one row.
  # - From a tile of 600 px each month shows its figure under its name; in a
  #   narrower one twelve figures of 12 px do not fit, so it shows its shade
  #   under a letter, and a screen reader still meets every figure.
  test "every month stands whole in its tile at every width", %{found: found} do
    for question <- ~w(whole form), do: assert_answers(found, question)
  end

  # User story:
  # As the operator with a finger or the keyboard,
  # I want the switch to turn its own tile and leave me where I pressed it,
  # so that I compare a month's per cent and its money without looking for my
  # place.
  test "the switch turns its own tile, moves nothing and keeps the focus", %{found: found} do
    assert_answers(found, "press")
  end

  # User story (Sprint 46 W7; board ⑦):
  # As the operator whose phone shows the months as shades,
  # I want to press one, or walk to it with the arrows, and read it under the
  # table,
  # so that the shade leads me to a figure without opening anything.
  #
  # Acceptance criteria:
  # - Until one is chosen the newest whole month is read. A month pressed by mouse
  #   or finger, or reached by an arrow, Home or End, is read in the words its
  #   cell carries, is the one marked cell and has the focus with its ring.
  # - The table is one stop of the Tab key, met again where it was left.
  # - The switch keeps the month and turns its figure.
  # - An amount the privacy mode hides is read as its bar.
  test "a month pressed or walked to is read under the table", %{found: found} do
    assert_answers(found, "pick")
  end

  # User story:
  # As the operator who reads the months by their shade first,
  # I want each figure legible on its shade, light and dark,
  # so that the color never costs me the number.
  test "every figure holds 4.5:1 on its shade, and a step is never the paler", %{found: found} do
    assert_answers(found, "shade")
  end

  # User story (ADR-0063 §2; board ⑧):
  # As the operator on a phone, a tablet or a desk,
  # I want the trades' sums, bars and months whole in their tile,
  # so that a busy month is seen at once and read where I stand.
  #
  # Acceptance criteria:
  # - M, L and „Zeile“ draw the same bars at every width, the smallest trade
  #   among them, in a plot of 20 px at M, 100 at L and 120 in „Zeile“, at the
  #   least, also beside a tile with a figure; nothing is cut, over the footer or
  #   over its neighbour, in Inter and in DejaVu Sans.
  # - The switch changes the bars and moves nothing else; it is a finger high
  #   under a finger and off the grid.
  # - Both colours hold 3:1 on the tile, light and dark.
  test "the trades stand whole in their tile at every width", %{found: found} do
    assert_answers(found, "trades")
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each rule broken on purpose and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  test "the walk names a row over the footer, a figure out of its cell and a pale bar",
       %{found: found} do
    for {broken, says} <- [
          {"high", "over the footer"},
          {"large", "leaves its cell"},
          {"small", "px type"},
          {"halves", "rows"},
          {"seen", "of its figures"},
          {"pick", "a press reads"},
          {"shade", "holds"},
          {"flat", "px high"},
          {"values", "lie over each other"},
          {"pale", "a bar up holds"}
        ] do
      assert {broken, true} ==
               {broken, Enum.any?(found["attack"][broken], &String.contains?(&1, says))},
             "#{broken}: #{inspect(found["attack"][broken])}"
    end

    assert found["attack"]["unheard"] != []
  end
end
