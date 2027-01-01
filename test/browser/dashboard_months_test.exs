defmodule PortfolixirWeb.Browser.DashboardMonthsTest do
  # The widgets of calendar months in a real browser (ADR-0063; board
  # `ux-design-2027-01-01-sprint45/01`), through `dashboard_months.js`: what
  # stands in each tile at each width, what its switch does when it is pressed
  # and how well a figure reads on its shade. Their figures against the API and
  # their words: test/portfolixir_web/dashboard/widgets/monthly_returns_test.exs.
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
    only: [base_world: 0, book_days!: 3, create_security!: 1, view_over!: 2]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Clock

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_months.js", __DIR__)

  # A fund's months, in per cent: every step of a shade, up and down.
  @moves [1, -1, 2, -2, 3, -4, 5, -6, 8, -9, 12, -13]

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    %{found: run!(@script, %{base_url: base_url, path: world!(), locales: locales()})}
  end

  # Invented depots whose months differ only in size: amounts of up to four, six
  # and seven figures, over the six years to today.
  defp world! do
    year = Clock.today().year

    items =
      for {units, n} <- Enum.with_index(["700", "9000", "90000"]),
          view = view!(units, year),
          {size, row} <- [{"L", 1}, {"row", 2}],
          do:
            item("monthly_returns", size, 1, 1 + 10 * n + 4 * (row - 1), %{"view_id" => view.id})

    "/dashboards/#{dashboard!("Months", items).id}"
  end

  defp view!(units, year) do
    world = base_world()
    first = Date.new!(year - 5, 4, 14)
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

  # User story (ADR-0063 §1; board ①):
  # As the operator on a phone, a tablet or a desk,
  # I want every month of the table whole in its tile,
  # so that I read a year at a glance without opening or scrolling anything.
  #
  # Acceptance criteria:
  # - No figure, month or year is cut, over the footer or out of its cell, in
  #   per cent or in money of up to seven figures, in Inter and in DejaVu Sans;
  #   the page never scrolls sideways; nothing is under 12 px.
  # - An L draws the same four years and „Zeile“ the same six at every width
  #   (ADR-0062: a size is one content).
  # - A year is one row where twelve months fit, else rows of six that name
  #   each month; half a year without a month of the table takes no room.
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

  # User story:
  # As the operator who reads the months by their shade first,
  # I want each figure legible on its shade, light and dark,
  # so that the color never costs me the number.
  test "every figure holds 4.5:1 on its shade, and a step is never the paler", %{found: found} do
    assert_answers(found, "shade")
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each rule broken on purpose and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  test "the walk names a row over the footer, a figure out of its cell and a shade too strong",
       %{found: found} do
    for {broken, says} <- [
          {"high", "over the footer"},
          {"large", "leaves its cell"},
          {"small", "px type"},
          {"shade", "holds"}
        ] do
      assert {broken, true} ==
               {broken, Enum.any?(found["attack"][broken], &String.contains?(&1, says))},
             inspect(found["attack"][broken])
    end
  end
end
