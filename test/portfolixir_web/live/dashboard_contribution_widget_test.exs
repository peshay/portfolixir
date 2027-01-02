defmodule PortfolixirWeb.DashboardContributionWidgetTest do
  # „Beitrag je Position“ on the starter „Bestände“ (FR-41, ADR-0051 §12), on
  # worlds whose sum a reader can check: the read it asks for its period and
  # its view, the control that shows every position, and that the table's sum is
  # the money figure of the badge of „Performance“ above it. The widget's sizes
  # are dashboard_holdings_widgets_test.exs; what the table draws for a given
  # answer is test/portfolixir_web/components/contribution_table_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      document: 1,
      heard: 2,
      lines: 2,
      money: 1,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias PortfolixirWeb.Format

  # -- synthetic worlds -----------------------------------------------------------
  #
  # Invented names and figures only; every date is relative to the page's own
  # today (`Clock.today/0`), so the default 1Y period covers the bookings.

  # Three positions and three remainder lines, all inside the default 1Y window
  # (the walk starts in it, so every start value is 0):
  #
  #   Alpha  10 @ 100, fees 5; quoted 120 today      →  1200 − 1000 − 5 = +195
  #   Gamma   5 @ 200, fees 2; sold 5 @ 220, fees 3  →  1100 − 1000 − 5 =  +95
  #   Beta   20 @ 50; dividend 30; quoted 45 today   →  900 − 1000 + 30 =  −70
  #   interest 12, a standalone fee 7                                  +12, −7
  #   2,000 CHF paid in 18 days before the franc's first rate,
  #   0.8 a euro                                                       +2500
  #
  # The period's money result is 12725 − 0 − 10000 = +2725. Alpha and Beta bear
  # one name.
  defp sum_world do
    world = base_world(name: "Contribution World", cash_name: "Giro", depot_name: "Depot")
    alpha = create_security!(name: "Harbour Industrial AG", ticker: "ALPH", wkn: "CNTRB1")
    beta = create_security!(name: "Harbour Industrial AG", ticker: "BETA", wkn: "CNTRB2")
    gamma = create_security!(name: "Gamma Robotics NV", ticker: "GAMR")
    d0 = day(-40)

    deposit!(world, "10000", d0)
    buy!(world, alpha, quantity: "10", price: "100", fees: "5", date: d0)
    buy!(world, beta, quantity: "20", price: "50", date: d0)
    buy!(world, gamma, quantity: "5", price: "200", fees: "2", date: Date.add(d0, 5))
    book_cash!(world, "dividend", "30", Date.add(d0, 10), security_id: beta.id)
    book_cash!(world, "interest", "12", Date.add(d0, 15))
    book_cash!(world, "fee", "7", Date.add(d0, 16))
    sell!(world, gamma, quantity: "5", price: "220", fees: "3", date: Date.add(d0, 20))

    put_quotes!(alpha, [{d0, "100"}, {day(0), "120"}])
    put_quotes!(beta, [{d0, "50"}, {day(0), "45"}])
    put_quotes!(gamma, [{Date.add(d0, 5), "200"}, {Date.add(d0, 20), "220"}])

    francs = %{world | cash: cash!(world.portfolio, "Tagesgeld CHF", "CHF")}
    deposit!(francs, "2000", Date.add(d0, 2), currency: "CHF")
    put_rate!("CHF", Date.add(d0, 20), "0.8")
  end

  # Twelve positions, each one unit bought at 100 and named by what it moved:
  # ten gain 1..10, two lose 40 and 50. The ten largest by absolute amount leave out the +1 and the +2;
  # the sum still covers all twelve: 55 − 90 = −35.
  defp twelve_world do
    world = base_world(name: "Twelve World", cash_name: "Giro", depot_name: "Depot")
    d0 = day(-30)
    deposit!(world, "2000", d0)

    for gain <- Enum.to_list(1..10) ++ [-40, -50] do
      security = create_security!(name: "Moves #{gain}", ticker: nil)
      buy!(world, security, quantity: "1", price: "100", date: d0)
      put_quotes!(security, [{d0, "100"}, {day(0), Integer.to_string(100 + gain)}])
    end
  end

  # One position bought for 1,000 before the 1Y window and worth 1,500 since
  # before it began: nothing in 1Y, +500 since the first booking.
  defp delta_world do
    world = base_world(name: "Long World", cash_name: "Giro", depot_name: "Depot")
    delta = create_security!(name: "Delta Shipping ASA", ticker: "DLTA")

    deposit!(world, "1000", day(-500))
    buy!(world, delta, quantity: "10", price: "100", date: day(-500))
    put_quotes!(delta, [{day(-500), "100"}, {day(-400), "150"}, {day(0), "150"}])
    world
  end

  # Two depots with one position each, +20 inside and −50 outside, and a view
  # over the first one.
  defp two_depot_world do
    world = base_world(name: "Scoped World", cash_name: "Giro A", depot_name: "Depot A")

    other =
      Map.merge(world, add_depot(world.portfolio, cash_name: "Giro B", depot_name: "Depot B"))

    d0 = day(-30)

    [inside, outside] =
      for {held_in, name, close} <- [
            {world, "Inside Holdings AG", "104"},
            {other, "Outside Holdings AG", "90"}
          ] do
        security = create_security!(name: name)
        deposit!(held_in, "1000", d0)
        buy!(held_in, security, quantity: "5", price: "100", date: d0)
        put_quotes!(security, [{d0, "100"}, {day(0), close}])
        security
      end

    %{
      world: world,
      inside: inside,
      outside: outside,
      view: view_over!([world.depot], [world.cash])
    }
  end

  # -- reading the page -------------------------------------------------------------

  # The entries of one part of the list: the positions, the lines of the
  # remainder or the sum. Each is its name, what is said of it under it and its
  # figures to the cent, the contribution first.
  defp entries(view, part) do
    for row <-
          view |> document() |> Floki.find("#dashboard-contribution-block-table #{part} tr"),
        figures = Floki.find(row, "td.num"),
        figures != [] do
      {row |> texts(".entries__name") |> hd(), texts(row, ".entries__note div div"),
       Enum.flat_map(figures, &Floki.attribute(&1, ".whole-amount", "title"))}
    end
  end

  defp scope(view), do: text(view, "#dashboard-contribution [data-role='contribution-scope']")

  defp starter(conn, query \\ ""), do: open(conn, starter_path!("holdings") <> query)

  # The period's result as the table sums it and as the badge above it states
  # it.
  defp sum_and_badge(view) do
    [badge] = heard(view, "[data-role='period-badge-money']")
    [{_name, [], [sum | _]}] = entries(view, "tfoot")
    {sum <> " EUR", badge <> " EUR"}
  end

  # User story (FR-41, ADR-0051 §1–§3 and §12, board pick A; Sprint 40 P3,
  # #1603, R-048, the parity pin; #1154; #1690):
  # As a local portfolio maintainer reading my period result,
  # I want a table under the performance chart that says which position made
  # how much of it, with what no position owns listed apart, held against the
  # contribution read my agent gets,
  # so that the "+x EUR" beside the TTWROR has an address and the page and the
  # API cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry row
  # `contribution_table.ex sum/1` in page_figures_have_a_twin_test.exs):
  # - It is the read of the dashboard's period, 1Y, and view
  #   (`GET /api/v1/performance/contribution?period=1y`): its positions in its
  #   order, largest contribution first, a position sold inside the period
  #   too, then its remainder lines. The franc account's 2,500.00 stand in the
  #   fourth, value without an exchange rate, beside its mark, and none of
  #   them in the currency effect.
  # - Each of start value, flows, income, costs and end value in the sum row
  #   is the read's `positions[]` summed over that column, its contribution
  #   `totals.result`, which is the badge's money figure to the cent.
  # - Two positions of one name are told apart, by the WKN here, which the
  #   page's read carries and the API's does not.
  test "the table is the contribution read, and its sum the badge's figure", %{conn: conn} do
    sum_world()
    view = starter(conn)
    read = api_data("/api/v1/performance/contribution", period: "1y")

    assert scope(view) == "1Y · View Everything · sorted by contribution"

    positions = entries(view, "tbody:first-of-type")

    assert for({name, notes, _figures} <- positions, do: {name, notes}) == [
             {"Harbour Industrial AG WKN CNTRB1", ["not held at the start"]},
             {"Gamma Robotics NV", ["held at neither end"]},
             {"Harbour Industrial AG WKN CNTRB2", ["not held at the start"]}
           ]

    figures = fn row, contribution ->
      [
        signed(contribution),
        money(row["start_value"]),
        signed(row["net_flows"]),
        signed(row["income"]),
        money(row["costs"]),
        money(row["end_value"])
      ]
    end

    assert for({_name, _notes, figures} <- positions, do: figures) ==
             Enum.map(read["positions"], &figures.(&1, &1["contribution"]))

    lines = ~w(interest standalone_fees_and_taxes cash_currency_effect unrated_value)
    remainder = entries(view, ".entries__lines")

    assert for({_name, _notes, [figure]} <- remainder, do: figure) ==
             Enum.map(lines, &signed(read["remainder"][&1]))

    assert {"Value without an exchange rate", ["Tagesgeld CHF: 18 days at zero", _what_it_holds],
            ["+2,500.00"]} = List.last(remainder)

    for {_name, notes, _figures} <- Enum.drop(remainder, -1), do: assert([_what_it_holds] = notes)

    summed =
      for column <- ~w(start_value net_flows income costs end_value), into: %{} do
        amounts = Enum.map(read["positions"], &Decimal.new(&1[column]))
        {column, amounts |> Enum.reduce(&Decimal.add/2) |> Decimal.to_string(:normal)}
      end

    assert [{_name, [], sums}] = entries(view, "tfoot")
    assert sums == figures.(summed, read["totals"]["result"])

    # The world's own figures, so an empty read cannot pass by matching.
    assert sums == ["+2,725.00", "0.00", "+1,900.00", "+30.00", "10.00", "2,100.00"]
    assert sum_and_badge(view) == {"+2,725.00 EUR", "+2,725.00 EUR"}
  end

  defp signed(amount), do: Format.signed_decimal(Decimal.new(amount), 2)

  # User story (#1351, board ux-design-2026-11-01-sprint22/01-i1 ① ② ③):
  # As the operator reading "Contribution by position",
  # I want the formula and the method behind one ⓘ at its head,
  # so that the table is followed by nothing but what it is computed in, and
  # the formula is one tap away.
  #
  # Acceptance criteria:
  # - The head's ⓘ holds the formula, the start value's day, the read and what
  #   adds up to the result, one per line.
  test "the method sits behind the head's ⓘ", %{conn: conn} do
    sum_world()
    info = "#dashboard-contribution .widget__head [data-role='section-info']"

    assert [formula, start, read, sum] = conn |> starter() |> lines(info <> " [role='tooltip']")
    assert formula == "Contribution = end value − start value − flows + income − costs"
    assert start == "start value: the close of the day before the period"
    assert read =~ "GET /api/v1/performance/contribution"

    assert sum ==
             "positions and remainder lines add up to exactly the result in the period; " <>
               "deposits and removals are no result"
  end

  # User story (FR-41, ADR-0051 §12):
  # As a local portfolio maintainer with many positions,
  # I want the table to show the ten that moved the most and let me open
  # the rest,
  # so that the table stays readable while its sum never leaves one out.
  #
  # Acceptance criteria:
  # - The control opens every row and closes them again.
  # - The sum covers every position, shown or not, and equals the badge.
  test "the control shows every position and the ten largest again", %{conn: conn} do
    twelve_world()
    view = starter(conn)

    ten = for gain <- Enum.to_list(10..3//-1) ++ [-40, -50], do: "Moves #{gain}"
    all = for gain <- Enum.to_list(10..1//-1) ++ [-40, -50], do: "Moves #{gain}"

    loss = signed("-35") <> " EUR"

    for shown <- [ten, all, ten] do
      assert for({name, _notes, _figures} <- entries(view, "tbody:first-of-type"), do: name) ==
               shown

      assert sum_and_badge(view) == {loss, loss}

      view
      |> element("#dashboard-contribution button[data-role='contribution-show-all']")
      |> render_click()
    end
  end

  # User story (FR-41, ADR-0051 §4, board pick A; design critic R1):
  # As a local portfolio maintainer switching the performance period,
  # I want the contribution table to follow the period control,
  # so that its sum keeps answering the badge above it.
  #
  # Acceptance criteria:
  # - The table opens on the dashboard's period (1Y) and recomputes when the
  #   period changes; its scope line names the period.
  # - Under each period the sum row equals the badge's money figure; a zero
  #   takes the badge's flat colour, whatever the TTWROR beside it.
  test "a period change updates the table with the badge", %{conn: conn} do
    delta_world()
    view = starter(conn)

    assert entries(view, "tbody:first-of-type") ==
             [
               {"Delta Shipping ASA", [],
                ["0.00", "1,500.00", "0.00", "0.00", "0.00", "1,500.00"]}
             ]

    assert sum_and_badge(view) == {"0.00 EUR", "0.00 EUR"}
    assert has_element?(view, "[data-role='period-badge-money'].is-flat", "0.00")

    render_hook(view, "set_period", %{"period" => "max"})
    settle(view)

    assert scope(view) =~ "Max · "

    assert [{"Delta Shipping ASA", ["not held at the start"], figures}] =
             entries(view, "tbody:first-of-type")

    assert figures == ["+500.00", "0.00", "+1,000.00", "0.00", "0.00", "1,500.00"]
    assert sum_and_badge(view) == {"+500.00 EUR", "+500.00 EUR"}
  end

  # User story (FR-41, ADR-0051 §6):
  # As a local portfolio maintainer working in a view,
  # I want the contribution table scoped to the dashboard's view,
  # so that it breaks down the same result the badge shows for that view.
  #
  # Acceptance criteria:
  # - With a view picked, only what the view holds is a row, and the sum
  #   row equals the view's badge figure; its scope line names the view.
  # - A dividend credited inside the view for a position outside it is that
  #   security's income: an ordinary row, held at neither end (ADR-0051 §6).
  # - Without a view (Everything) every position is a row.
  test "the table follows the dashboard's view", %{conn: conn} do
    %{world: world, outside: outside, view: scoped} = two_depot_world()
    # Credited to Giro A, inside the view, for the position in Depot B.
    book_cash!(world, "dividend", "6", day(-20), security_id: outside.id)

    table = [
      {"", "View Everything",
       [
         {"Inside Holdings AG", ["not held at the start"], ["+20.00", "0.00", "+500.00", "0.00"]},
         {"Outside Holdings AG", ["not held at the start"],
          [signed("-44"), "0.00", "+500.00", "+6.00"]}
       ], signed("-24") <> " EUR"},
      {"?scope=#{scoped.id}", "View #{scoped.name}",
       [
         {"Inside Holdings AG", ["not held at the start"], ["+20.00", "0.00", "+500.00", "0.00"]},
         {"Outside Holdings AG", ["held at neither end"], ["+6.00", "0.00", "0.00", "+6.00"]}
       ], "+26.00 EUR"}
    ]

    for {query, name, rows, sum} <- table do
      view = starter(conn, query)
      assert scope(view) =~ " · #{name} · "

      assert for(
               {name, notes, figures} <- entries(view, "tbody:first-of-type"),
               do: {name, notes, Enum.take(figures, 4)}
             ) == rows

      assert sum_and_badge(view) == {sum, sum}
    end
  end
end
