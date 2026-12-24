defmodule PortfolixirWeb.PerformanceContributionLiveTest do
  # „Beitrag je Position“ on Wealth → Holdings → Performance (FR-41,
  # ADR-0051 §12): what the page owns, which is the read it asks for its
  # period and its view, the control that shows every position, and that the
  # table's sum never leaves the badge's figure. What the table draws for a
  # given answer is test/portfolixir_web/components/contribution_table_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, money: 1, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # -- synthetic worlds -----------------------------------------------------------
  #
  # Invented names and figures only; every date is relative to the page's own
  # today (`Clock.today/0`), so the default 1Y period covers the bookings.

  defp today, do: Clock.today()
  defp days_ago(days), do: Date.add(today(), -days)

  # Three positions and two remainder lines, all inside the default 1Y window
  # (the walk starts in it, so every start value is 0):
  #
  #   Alpha  10 @ 100, fees 5; quoted 120 today      →  1200 − 1000 − 5 = +195
  #   Gamma   5 @ 200, fees 2; sold 5 @ 220, fees 3  →  1100 − 1000 − 5 =  +95
  #   Beta   20 @ 50; dividend 30; quoted 45 today   →  900 − 1000 + 30 =  −70
  #   interest 12, a standalone fee 7                                  +12, −7
  #
  # The period's money result is 10225 − 0 − 10000 = +225. Alpha and Beta bear
  # one name.
  defp sum_world do
    world = base_world(name: "Contribution World", cash_name: "Giro", depot_name: "Depot")
    alpha = create_security!(name: "Harbour Industrial AG", ticker: "ALPH", wkn: "CNTRB1")
    beta = create_security!(name: "Harbour Industrial AG", ticker: "BETA", wkn: "CNTRB2")
    gamma = create_security!(name: "Gamma Robotics NV", ticker: "GAMR")
    d0 = days_ago(40)

    deposit!(world, "10000", d0)
    buy!(world, alpha, quantity: "10", price: "100", fees: "5", date: d0)
    buy!(world, beta, quantity: "20", price: "50", date: d0)
    buy!(world, gamma, quantity: "5", price: "200", fees: "2", date: Date.add(d0, 5))
    book_cash!(world, "dividend", "30", Date.add(d0, 10), security_id: beta.id)
    book_cash!(world, "interest", "12", Date.add(d0, 15))
    book_cash!(world, "fee", "7", Date.add(d0, 16))
    sell!(world, gamma, quantity: "5", price: "220", fees: "3", date: Date.add(d0, 20))

    put_quotes!(alpha, [{d0, "100"}, {today(), "120"}])
    put_quotes!(beta, [{d0, "50"}, {today(), "45"}])
    put_quotes!(gamma, [{Date.add(d0, 5), "200"}, {Date.add(d0, 20), "220"}])
  end

  # Twelve positions, each one unit bought at 100 and named by what it moved:
  # ten gain 1..10, two lose 40 and 50. The ten largest by absolute amount leave out the +1 and the +2;
  # the sum still covers all twelve: 55 − 90 = −35.
  defp twelve_world do
    world = base_world(name: "Twelve World", cash_name: "Giro", depot_name: "Depot")
    d0 = days_ago(30)
    deposit!(world, "2000", d0)

    for gain <- Enum.to_list(1..10) ++ [-40, -50] do
      security = create_security!(name: "Moves #{gain}", ticker: nil)
      buy!(world, security, quantity: "1", price: "100", date: d0)
      put_quotes!(security, [{d0, "100"}, {today(), Integer.to_string(100 + gain)}])
    end
  end

  # One position bought for 1,000 before the 1Y window and worth 1,500 since
  # before it began: nothing in 1Y, +500 since the first booking.
  defp delta_world do
    world = base_world(name: "Long World", cash_name: "Giro", depot_name: "Depot")
    delta = create_security!(name: "Delta Shipping ASA", ticker: "DLTA")

    deposit!(world, "1000", days_ago(500))
    buy!(world, delta, quantity: "10", price: "100", date: days_ago(500))
    put_quotes!(delta, [{days_ago(500), "100"}, {days_ago(400), "150"}, {today(), "150"}])
    world
  end

  # Two depots with one position each, +20 inside and −50 outside, and a view
  # over the first one.
  defp two_depot_world do
    world = base_world(name: "Scoped World", cash_name: "Giro A", depot_name: "Depot A")

    other =
      Map.merge(world, add_depot(world.portfolio, cash_name: "Giro B", depot_name: "Depot B"))

    d0 = days_ago(30)

    [inside, outside] =
      for {held_in, name, close} <- [
            {world, "Inside Holdings AG", "104"},
            {other, "Outside Holdings AG", "90"}
          ] do
        security = create_security!(name: name)
        deposit!(held_in, "1000", d0)
        buy!(held_in, security, quantity: "5", price: "100", date: d0)
        put_quotes!(security, [{d0, "100"}, {today(), close}])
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

  @table "#contribution-table"

  # The table's rows under `role`, each cell as it reads.
  defp rows(view, role) do
    for row <- view |> document() |> Floki.find("#{@table} tr[data-role='#{role}']"),
        do: row |> Floki.find("td") |> Enum.map(&text/1)
  end

  defp names(view), do: view |> rows("contribution-row") |> Enum.map(&hd/1)

  defp scope(view), do: text(view, "#performance-contribution [data-role='contribution-scope']")

  defp pick(view, period),
    do: view |> element("button[phx-value-period='#{period}']") |> render_click()

  # The period's result as the table sums it and as the badge above it states
  # it.
  defp sum_and_badge(view) do
    {text(view, "#{@table} [data-role='contribution-sum-figure']"),
     text(view, "[data-role='period-badge'] [data-role='period-badge-money']")}
  end

  # User story (FR-41, ADR-0051 §1–§3 and §12, board pick A; Sprint 40 P3,
  # #1603, R-048, the parity pin; #1154):
  # As a local portfolio maintainer reading my period result on Wealth,
  # I want a table directly under the performance chart that says which
  # position made how much of it, with what no position owns listed apart,
  # held against the contribution read my agent gets,
  # so that the "+x EUR in the period" beside the TTWROR has an address and
  # the page and the API cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry row
  # `contribution_table.ex sum/1` in page_figures_have_a_twin_test.exs):
  # - Under the chart stands the read of the section's period, 1Y, and view
  #   (`GET /api/v1/performance/contribution?period=1y`): its positions in its
  #   order, largest contribution first, a position sold inside the period
  #   too, then its three remainder lines.
  # - Each of start value, flows, income, costs and end value in the sum row
  #   is the read's `positions[]` summed over that column, its contribution
  #   `totals.result`, which is the badge's money figure to the cent.
  # - Two positions of one name are told apart, by the WKN here, which the
  #   page's read carries and the API's does not.
  # - The table is not on the Allocation & targets tab.
  test "the table is the contribution read, and its sum the badge's figure", %{conn: conn} do
    sum_world()
    view = open(conn, "/portfolio")
    read = api_data("/api/v1/performance/contribution", period: "1y")

    blocks = "#portfolio-performance #performance-figure, #performance-contribution"

    assert view |> document() |> Floki.find(blocks) |> Floki.attribute("id") ==
             ["performance-figure", "performance-contribution"]

    assert scope(view) == "1Y · View Everything · sorted by contribution"

    assert names(view) == [
             "Harbour Industrial AG WKN CNTRB1 not held at the start",
             "Gamma Robotics NV held at neither end",
             "Harbour Industrial AG WKN CNTRB2 not held at the start"
           ]

    figures = fn row ->
      [
        money(row["start_value"]),
        signed(row["net_flows"]),
        signed(row["income"]),
        money(row["costs"]),
        money(row["end_value"])
      ]
    end

    assert Enum.map(rows(view, "contribution-row"), &tl/1) ==
             Enum.map(read["positions"], &(figures.(&1) ++ [signed(&1["contribution"])]))

    lines = ~w(interest standalone_fees_and_taxes cash_currency_effect)

    assert Enum.map(rows(view, "contribution-remainder"), &List.last/1) ==
             Enum.map(lines, &signed(read["remainder"][&1]))

    summed =
      for column <- ~w(start_value net_flows income costs end_value), into: %{} do
        amounts = Enum.map(read["positions"], &Decimal.new(&1[column]))
        {column, amounts |> Enum.reduce(&Decimal.add/2) |> Decimal.to_string(:normal)}
      end

    assert [[_label | sums]] = rows(view, "contribution-sum")
    assert sums == figures.(summed) ++ [signed(read["totals"]["result"]) <> " EUR"]

    # The world's own figures, so an empty read cannot pass by matching.
    assert sums == ["0.00", "+1,900.00", "+30.00", "10.00", "2,100.00", "+225.00 EUR"]
    assert sum_and_badge(view) == {"+225.00 EUR", "+225.00 EUR"}

    refute conn |> open("/portfolio?tab=allocation") |> has_element?("#performance-contribution")
  end

  defp signed(amount), do: Format.signed_decimal(Decimal.new(amount), 2)

  # User story (FR-41, ADR-0051 §12):
  # As a local portfolio maintainer with many positions,
  # I want the table to show the ten that moved the most and let me open
  # the rest,
  # so that the table stays readable while its sum never leaves one out.
  #
  # Acceptance criteria:
  # - The control opens every row, in the table and in the phone's rows, and
  #   closes them again.
  # - The sum covers every position, shown or not, and equals the badge.
  test "the control shows every position and the ten largest again", %{conn: conn} do
    twelve_world()
    view = open(conn, "/portfolio")

    ten = for gain <- Enum.to_list(10..3//-1) ++ [-40, -50], do: "Moves #{gain}"
    all = for gain <- Enum.to_list(10..1//-1) ++ [-40, -50], do: "Moves #{gain}"

    for shown <- [ten, all, ten] do
      assert names(view) == Enum.map(shown, &(&1 <> " not held at the start"))

      assert texts(view, "#contribution-phone-rows li[data-security-id] .phone-row__name") ==
               shown

      assert sum_and_badge(view) == {"-35.00 EUR", "-35.00 EUR"}
      view |> element("#{@table} button[data-role='contribution-show-all']") |> render_click()
    end
  end

  # User story (FR-41, ADR-0051 §4, board pick A; design critic R1):
  # As a local portfolio maintainer switching the performance period,
  # I want the contribution table to follow the period control,
  # so that its sum keeps answering the badge above it.
  #
  # Acceptance criteria:
  # - The table opens on the section's period (1Y) and recomputes when the
  #   period changes; its scope line names the period.
  # - Under each period the sum row equals the badge's money figure; a zero
  #   takes the badge's flat colour, whatever the TTWROR beside it.
  test "a period change updates the table with the badge", %{conn: conn} do
    delta_world()
    view = open(conn, "/portfolio")

    assert rows(view, "contribution-row") ==
             [["Delta Shipping ASA", "1,500.00", "0.00", "0.00", "0.00", "1,500.00", "0.00"]]

    assert sum_and_badge(view) == {"0.00 EUR", "0.00 EUR"}
    assert has_element?(view, "[data-role='period-badge-money'].is-flat", "0.00 EUR")

    pick(view, "max")
    settle(view)

    assert scope(view) =~ "Max · "

    assert [["Delta Shipping ASA not held at the start" | figures]] =
             rows(view, "contribution-row")

    assert figures == ["0.00", "+1,000.00", "0.00", "0.00", "1,500.00", "+500.00"]
    assert sum_and_badge(view) == {"+500.00 EUR", "+500.00 EUR"}
  end

  # User story (#1058):
  # As a local portfolio maintainer clicking through periods quickly,
  # I want the table to land for the period I stopped on,
  # so that the walks for the periods I passed neither run beside it nor
  # overwrite it.
  #
  # Acceptance criteria:
  # - Four switches in a row, without waiting for a table, end with the
  #   table and its scope line on the last period and the sum on the badge.
  test "rapid period switches land the table for the last one", %{conn: conn} do
    delta_world()
    view = open(conn, "/portfolio")

    for period <- ~w(3y ytd 5y max), do: pick(view, period)
    settle(view)

    assert scope(view) =~ "Max · "
    assert sum_and_badge(view) == {"+500.00 EUR", "+500.00 EUR"}
  end

  # User story (FR-41 review round, ADR-0051 §12, ADR-0032 §6):
  # As a local portfolio maintainer whose data changes while the page is open
  # (a second tab, an agent's booking, an import, the background quote sync),
  # I want a period switch to keep the table's sum on the badge's figure,
  # so that the two never answer from different data.
  #
  # Acceptance criteria:
  # - After a booking lands behind the open page, a period switch shows a sum
  #   row equal to the badge's money figure, both reading the new booking.
  # - After the page's view is deleted in another tab, a period switch shows
  #   the Everything table under the Everything badge, the sum equal to it.
  test "data that changes behind the open page: a period switch keeps the sum on the badge",
       %{conn: conn} do
    world = delta_world()
    view = open(conn, "/portfolio")

    # Booked behind the open page, as an agent or a second tab would.
    book_cash!(world, "interest", "50", days_ago(10))

    pick(view, "max")
    settle(view)

    assert sum_and_badge(view) == {"+550.00 EUR", "+550.00 EUR"}
  end

  test "a view deleted behind the open page: the period switch reads Everything on both",
       %{conn: conn} do
    %{view: scoped} = two_depot_world()

    path = "/portfolio?view=#{scoped.id}"
    view = conn |> get(path) |> open(path)
    assert sum_and_badge(view) == {"+20.00 EUR", "+20.00 EUR"}

    {:ok, _deleted} = Buckets.delete_view(Actor.owner_ui(), scoped)

    pick(view, "max")
    settle(view)

    assert names(view) == [
             "Inside Holdings AG not held at the start",
             "Outside Holdings AG not held at the start"
           ]

    assert sum_and_badge(view) == {"-30.00 EUR", "-30.00 EUR"}
  end

  # User story (FR-41, ADR-0051 §6):
  # As a local portfolio maintainer working in a view,
  # I want the contribution table scoped to the page's view,
  # so that it breaks down the same result the badge shows for that view.
  #
  # Acceptance criteria:
  # - With a view picked, only what the view holds is a row, and the sum
  #   row equals the view's badge figure; its scope line names the view.
  # - A dividend credited inside the view for a position outside it is that
  #   security's income: an ordinary row, held at neither end (ADR-0051 §6).
  # - Without a view (Everything) every position is a row.
  test "the table follows the page's view", %{conn: conn} do
    %{world: world, outside: outside, view: scoped} = two_depot_world()
    # Credited to Giro A, inside the view, for the position in Depot B.
    book_cash!(world, "dividend", "6", days_ago(20), security_id: outside.id)

    table = [
      {"/portfolio", "View Everything",
       [
         ["Inside Holdings AG not held at the start", "0.00", "+500.00", "0.00", "+20.00"],
         ["Outside Holdings AG not held at the start", "0.00", "+500.00", "+6.00", "-44.00"]
       ], "-24.00 EUR"},
      {"/portfolio?view=#{scoped.id}", "View #{scoped.name}",
       [
         ["Inside Holdings AG not held at the start", "0.00", "+500.00", "0.00", "+20.00"],
         ["Outside Holdings AG held at neither end", "0.00", "0.00", "+6.00", "+6.00"]
       ], "+26.00 EUR"}
    ]

    for {path, name, rows, sum} <- table do
      view = conn |> get(path) |> open(path)
      assert scope(view) =~ " · #{name} · "

      assert for(
               [name, start, flows, income, _costs, _end, figure] <-
                 rows(view, "contribution-row"),
               do: [name, start, flows, income, figure]
             ) == rows

      assert sum_and_badge(view) == {sum, sum}
    end
  end

  # User story (Sprint 18 PR β design critic, R1; board
  # ux-review-2026-10-03/01-contribution-repairs; DESIGN.md → Colors,
  # "Semantic color applies wherever a sign exists"):
  # As a local portfolio maintainer whose return and money result point in
  # different directions,
  # I want the badge's money figure in the colour of its own sign,
  # so that a loss never reads green above the table's red sum of the same
  # figure.
  #
  # Acceptance criteria:
  # - With a positive TTWROR and a negative money result, the badge's money
  #   span carries `is-negative`, as the contribution table's sum figure
  #   does; the TTWROR keeps its own colour.
  # - A zero money result takes the badge's flat colour, never the TTWROR's.
  test "the badge's money figure carries its own sign's colour", %{conn: conn} do
    # A doubling on 100, then a deposit of 10,000 bought at the top and a 5 %
    # fall: the time-weighted return is about +90 %, the money result
    # 51 × 190 − 0 − 10,100 = −410.
    world = base_world(name: "Timing World", cash_name: "Giro", depot_name: "Depot")
    echo = create_security!(name: "Echo Rail AG", ticker: "ECHR")
    d0 = days_ago(100)

    deposit!(world, "100", d0)
    buy!(world, echo, quantity: "1", price: "100", date: d0)
    deposit!(world, "10000", Date.add(d0, 31))
    buy!(world, echo, quantity: "50", price: "200", date: Date.add(d0, 31))

    put_quotes!(echo, [
      {d0, "100"},
      {Date.add(d0, 30), "200"},
      {Date.add(d0, 31), "200"},
      {today(), "190"}
    ])

    view = open(conn, "/portfolio")

    assert has_element?(view, "[data-role='period-badge'].is-positive")

    assert has_element?(
             view,
             "[data-role='period-badge'] [data-role='period-badge-money'].is-negative",
             "-410.00 EUR"
           )

    assert has_element?(view, "[data-role='contribution-sum-figure'] span.is-negative", "-410.00")

    css = File.read!("priv/static/app.css")
    assert css =~ ~r/\.perf-badge \.is-flat\s*\{[^}]*color:\s*var\(--color-text-muted\)/
  end
end
