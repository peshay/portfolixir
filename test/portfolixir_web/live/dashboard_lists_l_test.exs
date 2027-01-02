defmodule PortfolixirWeb.DashboardListsLTest do
  # The two lists at L, „Tops und Flops“ and „Beitrag je Position“, on a
  # page: as many rows as the tile holds, each figure the API's for the same
  # view and period, and one line for the rest (DESIGN.md → "Components";
  # ADR-0062). How many rows a half takes with a second line, the card's
  # words and its marks are
  # test/portfolixir_web/dashboard/movers_card_test.exs; that the rows stand
  # whole in both fonts is measured by test/browser/dashboard_lists_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, heard: 2, node!: 2, open: 2, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # The address of a stored dashboard with both lists side by side.
  defp lists! do
    dashboard =
      dashboard!("Listen L", [item("movers", "L", 1, 1), item("contribution", "L", 7, 1)])

    "/dashboards/#{dashboard.id}"
  end

  # `count` securities bought 390 days ago at 100, each priced on the
  # days the windows read: the close before the year (day −366), the day
  # before yesterday, yesterday and today. Each one's year ends at its own
  # close, 72 to 129 (so no return and no contribution is zero), and each
  # moved by its own step on the last day. With `unanswered`, a bond with
  # no close (no price return; valued at its booking's price, so its
  # contribution is exactly zero) and a dollar fund with closes and no
  # exchange rate (no price return; valued on no day).
  defp seed!(count, unanswered \\ true) do
    today = Clock.today()
    day = &Date.add(today, &1)
    world = base_world(name: "Listen", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "100000", day.(-400))

    for i <- 0..(count - 1) do
      security = create_security!(name: "Synthetic List Fund #{i + 1}", ticker: "SL#{i}")
      close = Decimal.new(72 + 3 * i)
      before = Decimal.sub(close, Decimal.new("0.#{i + 1}"))

      put_quotes!(security, [
        {day.(-400), "100"},
        {day.(-366), "100"},
        {day.(-2), Decimal.to_string(before)},
        {day.(-1), Decimal.to_string(before)},
        {today, Decimal.to_string(close)}
      ])

      buy!(world, security, quantity: "10", price: "100", date: day.(-390))
    end

    if unanswered do
      bond = create_security!(name: "Synthetic Unpriced Bond", ticker: "SUB")
      dollar = create_security!(name: "Synthetic Dollar Fund", ticker: "SDO", currency: "USD")

      put_quotes!(dollar, [
        {day.(-400), "50"},
        {day.(-366), "50"},
        {day.(-1), "51"},
        {today, "52"}
      ])

      for security <- [bond, dollar],
          do: buy!(world, security, quantity: "10", price: "100", date: day.(-390))
    end

    :ok
  end

  defp rows(page, side, half),
    do:
      Floki.find(
        page,
        "#dashboard-movers [data-role='#{side}'] [data-half='#{half}'] [data-role='movers-row']"
      )

  # User story:
  # As the operator reading „Tops und Flops“ at L,
  # I want as many rows a half as the tile holds whole and one line that
  # says what is left out and what has no figure,
  # so that I read the ranking my agent reads and nothing is dropped without
  # a word.
  #
  # Acceptance criteria:
  # - With twenty securities ranked, each half of each ranking draws the
  #   first rows of the API's half for the page's period with `limit=7`, in
  #   its order, each name, figure and link the API's, each with its bar:
  #   seven, or four on „Day“, where a price row keeps its two closes' dates
  #   under its name.
  # - A contribution is in whole units, its amount to the cent in its tooltip.
  # - A figure reads without its unit, which its half's head names; a return is
  #   marked as the ratio it is, a contribution is not, so the privacy walk
  #   tells them apart.
  # - Under each ranking one line counts the rest and, by reason, what has
  #   no figure: a bond without a close and a fund without an exchange rate.
  test "„Tops und Flops“ draws the API's rows and one line for the rest", %{conn: conn} do
    seed!(20)
    path = lists!()
    percent = &Format.signed_percent(Decimal.new(&1["return"]))
    amount = &Format.signed_decimal(Decimal.new(&1["contribution"]), 2)

    for {query, window, returns, no_close, without} <- [
          {"", "1y", 7, "1 without a close at the start",
           "1 position without a contribution in the period"},
          {"?period=1d", "day", 4, "1 without a recent close",
           "1 position without a contribution on its day"}
        ] do
      answer = api_data("/api/v1/movers?window=#{window}&limit=7")
      page = conn |> open(path <> query) |> document()

      for {side, ranking, figure, n} <- [
            {"movers-return", "price_return", percent, returns},
            {"movers-contribution", "contribution", amount, 7}
          ],
          half <- ~w(highest lowest) do
        drawn =
          for row <- rows(page, side, half) do
            assert [_bar] = Floki.find(row, "[data-anatomy='bar']")

            assert Floki.attribute(row, "[data-role='movers-figure']", "data-figure") ==
                     if(side == "movers-return", do: ["ratio"], else: [])

            [exact] = heard(row, "[data-role='movers-figure']")

            if side == "movers-contribution" do
              assert text(row, ".whole-amount__brief") != ""
              assert attribute(row, ".whole-amount", "title") == exact
            end

            {hd(Floki.attribute(row, "href")), text(row, "[data-name-slot]"), exact}
          end

        entries = Enum.take(answer[ranking][half], n)
        assert length(entries) == n

        assert {window, side, half, drawn} ==
                 {window, side, half,
                  for(
                    %{"security" => security} = entry <- entries,
                    do: {"/securities/#{security["id"]}", security["name"], figure.(entry)}
                  )}
      end

      assert texts(page, "#dashboard-movers h4") ==
               ["Highest, %", "Lowest, %", "Highest, EUR", "Lowest, EUR"]

      if window == "day" do
        for half <- ~w(highest lowest) do
          assert texts(
                   page,
                   "[data-role='movers-return'] [data-half='#{half}'] [data-role='movers-dates']"
                 ) ==
                   for(
                     entry <- Enum.take(answer["price_return"][half], returns),
                     do:
                       Enum.map_join(
                         ~w(start end),
                         " → ",
                         &Format.date(Date.from_iso8601!(entry[&1]["date"]))
                       )
                   )
        end
      end

      assert answer["price_return"]["answered"] == 20
      assert answer["contribution"]["answered"] == 20

      assert texts(page, "#dashboard-movers [data-role='movers-rest']") == [
               "#{20 - 2 * returns} more with a price return · 2 without a price return: " <>
                 "#{no_close}, 1 without an exchange rate",
               "6 more with a contribution · 1 position not valued on any day of the period · " <>
                 without
             ]
    end
  end

  # User story:
  # As the operator whose view holds three positions,
  # I want each list to draw the three it has,
  # so that the tile shows no empty rows and no line for a rest there is
  # not.
  #
  # Acceptance criteria:
  # - „Tops und Flops“ L draws two over one in each ranking, no empty
  #   list item, and no „more“ on the line.
  # - „Beitrag je Position“ L draws three rows and no „more in the list“.
  test "a view with three positions draws three rows, none empty", %{conn: conn} do
    seed!(3, false)
    page = conn |> open(lists!()) |> document()

    for side <- ~w(movers-return movers-contribution) do
      assert length(rows(page, side, "highest")) == 2
      assert length(rows(page, side, "lowest")) == 1
      items = Floki.find(page, "#dashboard-movers [data-role='#{side}'] li")

      assert length(items) == 3
      assert Enum.all?(items, &(Floki.find(&1, "[data-role='movers-row']") != []))
      assert Floki.find(page, "[data-role='#{side}'] [data-role='movers-more']") == []
    end

    assert length(Floki.find(page, "#dashboard-contribution [data-role='contribution-item']")) ==
             3

    assert Floki.find(page, "#dashboard-contribution [data-role='contribution-widget-more']") ==
             []
  end

  # User story:
  # As the operator reading „Beitrag je Position“ at L,
  # I want the period's result over the list as its figure, its basis on the
  # line, and the six largest contributions with their bars,
  # so that I read what the rows add up to.
  #
  # Acceptance criteria:
  # - The figure is GET /api/v1/performance/contribution?period=1y's
  #   totals.result with the base currency, and that is the read's sum:
  #   every position's contribution plus the remainder lines.
  # - Its line reads „Result of the period · sum of all contributions“.
  # - The six largest contributions by their amount are the entries of a list
  #   with the widget's name, each with its figure and its bar, as long as its
  #   amount against the largest listed, which fills 45 % of the track.
  # - Each amount is drawn without cents and has the exact one behind it.
  # - One line counts the rest, on the footer's line, which a row's taller
  #   neighbour never cuts, not under the rows.
  test "„Beitrag je Position“ draws the period's result and six contributions", %{conn: conn} do
    seed!(20)
    path = lists!()
    read = api_data("/api/v1/performance/contribution?period=1y")
    card = conn |> open(path) |> node!("#dashboard-contribution")
    result = Decimal.new(read["totals"]["result"])

    parts =
      Enum.map(read["positions"], & &1["contribution"]) ++ Map.values(read["remainder"])

    assert Decimal.eq?(Enum.reduce(parts, 0, &Decimal.add(Decimal.new(&1), &2)), result)

    figure = "[data-role='contribution-result'] .widget-figure__value"
    assert attribute(card, figure <> " .whole-amount", "title") == signed(result)
    assert text(card, figure) =~ ~r/ #{read["base_currency"]}$/

    assert text(card, "[data-slot='line']") == "Result of the period · sum of all contributions"

    largest =
      read["positions"]
      |> Enum.map(&{to_string(&1["security_id"]), Decimal.new(&1["contribution"])})
      |> Enum.sort_by(fn {_id, amount} -> Decimal.abs(amount) end, {:desc, Decimal})
      |> Enum.take(6)

    [{_id, top} | _] = largest

    width = fn amount ->
      amount |> Decimal.div(top) |> Decimal.abs() |> Decimal.mult(45) |> Decimal.round(1)
    end

    assert for(
             item <- Floki.find(card, "ul > li > [data-role='contribution-item']"),
             do:
               {hd(Floki.attribute(item, "data-security-id")),
                attribute(item, ".widget-row__figure .whole-amount", "title"),
                attribute(item, "[data-anatomy='bar'] .widget-bar__fill", "style")}
           ) ==
             for(
               {id, amount} <- largest,
               do: {id, signed(amount), "width: #{width.(amount)}%"}
             )

    assert attribute(card, "ul:has([data-role='contribution-item'])", "aria-label") ==
             "Contribution by position"

    more = "[data-role='contribution-widget-more']"

    assert text(card, "[data-slot='footer'] " <> more) ==
             "#{length(read["positions"]) - 6} more in the list"

    assert length(Floki.find(card, more)) == 1
  end

  # User story (the design review of Sprint 46, finding 4):
  # As the operator reading „Beitrag je Position“ at XL,
  # I want start, end and contribution of every position in columns under one
  # head, as in the „Zeile“,
  # so that I run down a column instead of reading „Start“ and „End“ again in
  # every row.
  #
  # Acceptance criteria:
  # - One head names the position, the start, the end and the contribution with
  #   the base currency; no row repeats a head's word.
  # - The eight largest contributions by their amount are its rows, each with
  #   the read's start value, end value and contribution in this order, drawn
  #   without cents with the exact amount behind them, and its bar.
  test "„Beitrag je Position“ XL is one table of start, end and contribution", %{conn: conn} do
    seed!(20)
    dashboard = dashboard!("Liste XL", [item("contribution", "XL", 1, 1)])
    read = api_data("/api/v1/performance/contribution?period=1y")
    card = conn |> open("/dashboards/#{dashboard.id}") |> node!("#dashboard-contribution")
    currency = read["base_currency"]

    assert texts(card, "thead th") ==
             ["Position", "Start #{currency}", "End #{currency}", "Contribution #{currency}"]

    largest =
      read["positions"]
      |> Enum.sort_by(&Decimal.abs(Decimal.new(&1["contribution"])), {:desc, Decimal})
      |> Enum.take(8)

    exact = &Format.decimal(Decimal.new(&1), 2)
    rows = Floki.find(card, "tbody tr[data-role='contribution-item']")

    assert for(
             row <- rows,
             do:
               {hd(Floki.attribute(row, "data-security-id")),
                for(
                  figure <- Floki.find(row, "td.num .whole-amount"),
                  do: hd(Floki.attribute(figure, "title"))
                )}
           ) ==
             for(
               position <- largest,
               do:
                 {to_string(position["security_id"]),
                  [
                    exact.(position["start_value"]),
                    exact.(position["end_value"]),
                    signed(Decimal.new(position["contribution"]))
                  ]}
             )

    assert length(Floki.find(rows, "[data-anatomy='bar'] .widget-bar__fill")) == 8
    refute Enum.any?(texts(rows, "td"), &(&1 =~ ~r/Start|End/))
  end

  defp signed(amount), do: Format.signed_decimal(amount, 2)
end
