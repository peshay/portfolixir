defmodule PortfolixirWeb.Browser.DashboardDipsTest do
  # „Dips im Vergleich“ L and XL in a real browser (Sprint 44 W1; board 01 ①
  # of `ux-design-2027-01-01-sprint44/`): what stands in the tile at each
  # width, what each switch and each head does when it is pressed, and where
  # the press leaves the focus, through `dashboard_dips.js`. Its figures
  # against the API and its words: test/portfolixir_web/live/dashboard_dips_test.exs
  # and test/portfolixir_web/dashboard/widgets/dips_test.exs.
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
  # dashboards (`Portfolixir.LockTable` row 30); a module that runs alone
  # (async: false) may choose the crash benchmark too.
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.CrashFixtures, only: [falls_world!: 0]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [buy!: 3, create_security!: 1, day: 1, put_quotes!: 2]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_dips.js", __DIR__)

  # The securities held beside the three of `falls_world!/0`, and those only
  # in the catalogue beside its one.
  @held 13
  @unheld 4

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()

    %{
      found:
        run!(@script, %{
          base_url: base_url,
          path: world!(),
          risk: "/risk",
          locales: locales(),
          securities: @held + 3,
          catalogue: @held + 3 + @unheld + 1
        })
    }
  end

  # Invented names and figures: more securities than a tile holds, named as
  # long as a fund's legal name, with falls and rises from 1 % to 90 %, so
  # every shade is drawn.
  defp world! do
    world = falls_world!()

    for n <- 1..(@held + @unheld) do
      security =
        create_security!(
          name: "Synthetic Global Equity Accumulating Index Fund Class #{n}",
          ticker: "SG#{n}"
        )

      for {high, low, back} <- [
            {-1500, -1480, -1450},
            {-1300, -1270, -1200},
            {-1100, -1085, -1050},
            {-900, -870, -830},
            {-700, -685, -650},
            {-400, -380, -340},
            {-30, -10, -2}
          ] do
        fallen = Decimal.sub(1000, 55 * n)

        put_quotes!(security, [
          {day(high), "1000"},
          {day(low), "#{fallen}"},
          {day(back), "#{if rem(n, 3) == 0, do: 970, else: 1001}"}
        ])
      end

      if n <= @held,
        do: buy!(world, security, quantity: "0.1", price: "1000", date: day(-1500))
    end

    dashboard = dashboard!("Dips", stacked([{"dips", "L"}, {"dips", "XL"}]))
    "/?dashboard=#{dashboard.id}"
  end

  # User story (Sprint 44 W1):
  # As the operator on a phone, a tablet or a desk,
  # I want every name, figure and count of the comparison whole in its tile,
  # so that I read the falls side by side without opening anything.
  #
  # Acceptance criteria:
  # - No row, head or figure is cut, over the footer or out of its cell, in
  #   either view, in Inter and in DejaVu Sans; a cut name is whole in its
  #   tooltip; the page never scrolls sideways.
  # - An XL has six falls and an L the three newest, each the same securities
  #   at every width (ADR-0062: a size is one content), and its foot counts the
  #   rest; a phone sets the cells under the name, three falls at a time.
  # - An L beside other widgets cuts no name to a few letters (Sprint 46 P8).
  test "the tile holds its rows whole at every width, and the phone its own form", %{found: found} do
    for question <- ~w(whole form), do: assert_answers(found, question)
  end

  # User story (ADR-0062, third amendment of 2027-01-01):
  # As the operator on a phone,
  # I want to turn from the three newest falls to the older ones by a button or
  # by a swipe,
  # so that every figure keeps its fall's name over it and no row moves.
  test "a phone turns the falls three at a time, by the buttons and by a swipe", %{found: found} do
    assert_answers(found, "page")
  end

  # User story:
  # As the operator with a finger or the keyboard,
  # I want each switch and each head to do what it says and to leave me where
  # I pressed it,
  # so that I can turn the table without looking for my place.
  test "each switch and each head answers a press, by pointer and by keyboard", %{found: found} do
    for question <- ~w(press keep full keyboard), do: assert_answers(found, question)
  end

  # User story (Sprint 44 W2):
  # As the operator who reads the falls on the Risk tab,
  # I want the table there as whole and as quick to turn as on a dashboard,
  # so that it costs me nothing to read it beside the lists of one fall.
  test "the Risk tab's table answers each press and stands whole", %{found: found} do
    assert_answers(found, "risk")
  end

  # User story:
  # As the operator who reads the falls by their shade first,
  # I want each figure legible on its shade, light and dark,
  # so that the color never costs me the number.
  test "every figure holds 4.5:1 on its shade", %{found: found} do
    assert_answers(found, "shade")
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each rule broken on purpose and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  test "the walk names a row over the footer, a cut name, a lost figure, a lost focus and a wrong page",
       %{found: found} do
    for {broken, says} <- [
          {"high", "over the footer"},
          {"narrow", "a name cut to"},
          {"shade", "holds"},
          {"focus", "the focus stands on"},
          {"page", "under the heads of page"}
        ] do
      assert {broken, true} ==
               {broken, Enum.any?(found["attack"][broken], &String.contains?(&1, says))},
             inspect(found["attack"][broken])
    end
  end
end
