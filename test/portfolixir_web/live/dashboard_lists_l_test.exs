defmodule PortfolixirWeb.DashboardListsLTest do
  # Sprint 38 C3 (ADR-0062's amendment of 2026-12-08, point 2; board 03
  # „Tops und Flops“ L and „Beitrag je Position“ L of
  # `design-language/mockups/ux-design-2026-12-08-sprint38/`; board 01,
  # findings 3 and 9: a half-empty tile, a list without its sum). The two
  # L lists drawn as the board draws them: as many rows as the tile holds
  # whole, each with its signed bar, and one line for the rest. Every
  # figure is compared with the API's answer for the same view and period;
  # the walk test/browser/dashboard_lists.js measures that the rows stand
  # whole in both fonts. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Dashboard.MoversCard
  alias PortfolixirWeb.Format

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp rendered(conn, path) do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
    view |> render() |> Floki.parse_document!()
  end

  defp dashboard! do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Listen L",
        "layout" => [
          %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "contribution", "size" => "L", "col" => 7, "row" => 1, "settings" => %{}}
        ]
      })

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

  defp side_rows(doc, side, half),
    do:
      Floki.find(
        doc,
        "#dashboard-movers [data-form='wide'] [data-role='#{side}'] [data-half='#{half}'] [data-role='movers-row']"
      )

  defp name(row), do: row |> Floki.find("[data-name-slot]") |> text()
  defp figure(row), do: row |> Floki.find("[data-role='movers-figure']") |> text()

  # User story (Sprint 38 C3; board 03 „Tops und Flops“ L):
  # As the operator reading „Tops und Flops“ at L,
  # I want as many rows a half as the tile holds whole, each with its bar,
  # and one line that says what is left out and what has no figure,
  # so that the tile is filled, not half empty, and nothing is dropped
  # without a word.
  #
  # Acceptance criteria:
  # - With twenty securities ranked, each half of each ranking draws seven
  #   rows, the API's answer for the same window with `limit=7`, in its
  #   order, each name, figure and link the API's; a contribution reads
  #   without its currency, which each half's head names („Highest · in
  #   EUR“), since the basis stands behind ⓘ (the closing act's UAT
  #   persona found no currency on the tile).
  # - Each row carries its signed bar.
  # - Under each ranking one line: „6 more with a price return · 2 without
  #   a price return: 1 without a close at the start, 1 without an
  #   exchange rate“, and on the contribution's side „6 more with a
  #   contribution · 1 position not valued on any day of the period · 1
  #   position without a contribution in the period“.
  test "„Tops und Flops“ L draws seven a half and one line for the rest", %{conn: conn} do
    seed!(20)
    path = dashboard!()
    answer = api("/api/v1/movers?window=1y&limit=7")
    doc = rendered(conn, path)

    for {side, ranking, shown} <- [
          {"movers-return", "price_return",
           &(Format.signed_percent(Decimal.new(&1["return"])) <> "%")},
          {"movers-contribution", "contribution",
           &Format.signed_decimal(Decimal.new(&1["contribution"]), 2)}
        ],
        half <- ~w(highest lowest) do
      rows = side_rows(doc, side, half)
      entries = answer[ranking][half]
      assert length(entries) == 7
      assert length(rows) == 7, "#{side} #{half}: #{length(rows)} rows"

      for {row, entry} <- Enum.zip(rows, entries) do
        assert Floki.attribute(row, "href") == ["/securities/#{entry["security"]["id"]}"]
        assert name(row) == entry["security"]["name"]
        assert figure(row) == shown.(entry)
        assert [_bar] = Floki.find(row, "[data-anatomy='bar']")
      end
    end

    heads = fn side ->
      doc
      |> Floki.find("#dashboard-movers [data-form='wide'] [data-role='#{side}'] .movers-l__head")
      |> Enum.map(&text([&1]))
    end

    assert heads.("movers-return") == ["Highest", "Lowest"]
    assert heads.("movers-contribution") == ["Highest · in EUR", "Lowest · in EUR"]

    assert answer["price_return"]["answered"] == 20
    assert answer["contribution"]["answered"] == 20

    assert doc |> Floki.find("[data-role='movers-return'] [data-role='movers-rest']") |> text() ==
             "6 more with a price return · 2 without a price return: 1 without a close at the start, 1 without an exchange rate"

    assert doc
           |> Floki.find("[data-role='movers-contribution'] [data-role='movers-rest']")
           |> text() ==
             "6 more with a contribution · 1 position not valued on any day of the period · 1 position without a contribution in the period"
  end

  # User story (Sprint 38 C3; the plan's D-4: a count that a row's second
  # line changes):
  # As the operator reading „Tops und Flops“ on „Day“,
  # I want each price row to keep its two closes' dates,
  # so that I see which closes a return compares, and the rows that no
  # longer fit are counted on the line, not cut.
  #
  # Acceptance criteria:
  # - On „Day“ every price row names its two closes under its name, so a
  #   half draws four rows (a row with a second line takes one and a half
  #   rows' room), the first four of the API's half; the contribution's
  #   rows carry no second line and draw seven.
  # - The line counts what is left out: 12 more with a price return.
  test "on „Day“ a price row keeps its dates, and fewer rows fit", %{conn: conn} do
    seed!(20)
    path = dashboard!()
    answer = api("/api/v1/movers?window=day&limit=7")
    doc = rendered(conn, path <> "?period=1d")

    for half <- ~w(highest lowest) do
      rows = side_rows(doc, "movers-return", half)
      assert length(rows) == 4, "price #{half}: #{length(rows)} rows"

      assert Enum.map(rows, &name/1) ==
               answer["price_return"][half] |> Enum.take(4) |> Enum.map(& &1["security"]["name"])

      for row <- rows,
          do: assert(row |> Floki.find("[data-role='movers-dates']") |> text() =~ "→")

      assert length(side_rows(doc, "movers-contribution", half)) == 7
    end

    assert doc
           |> Floki.find("[data-role='movers-return'] [data-role='movers-more']")
           |> text() == "#{answer["price_return"]["answered"] - 8} more with a price return"
  end

  # User story (the S38 closing act; the C lens, finding 2):
  # As the operator whose largest contributions were sold in the period
  # and counted at zero on some days,
  # I want „Tops und Flops“ L to draw only the rows whose marks fit,
  # so that the line under the rows is never cut.
  #
  # Acceptance criteria:
  # - A row is two half rows, and each mark under it one more on a line of
  #   its own (app.css's „S38 C3“ block): „sold“ and its days at zero take
  #   two lines, so of four such rows a half (fourteen half rows) draws
  #   three; with „sold“ alone, four and one plain row.
  test "a row with „sold“ and its days at zero takes two rows' room" do
    both = for i <- 1..4, do: %{id: i, held_at_end: false, unvalued_days: 12}
    sold = for i <- 1..4, do: %{id: i, held_at_end: false, unvalued_days: 0}
    plain = for i <- 5..9, do: %{id: i, held_at_end: true, unvalued_days: 0}

    ids = fn rows -> rows |> MoversCard.drawn(:contribution, %{}) |> Enum.map(& &1.id) end

    assert ids.(both ++ plain) == [1, 2, 3]
    assert ids.(sold ++ plain) == [1, 2, 3, 4, 5]
    assert ids.(plain) == [5, 6, 7, 8, 9]
  end

  # User story (Sprint 38 C3; the plan's C3 row, „fewer rows than the
  # count“):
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
    path = dashboard!()
    doc = rendered(conn, path)

    for side <- ~w(movers-return movers-contribution) do
      assert length(side_rows(doc, side, "highest")) == 2
      assert length(side_rows(doc, side, "lowest")) == 1

      items =
        Floki.find(doc, "#dashboard-movers [data-form='wide'] [data-role='#{side}'] li")

      assert length(items) == 3
      assert Enum.all?(items, &(Floki.find(&1, "[data-role='movers-row']") != []))
      assert Floki.find(doc, "[data-role='#{side}'] [data-role='movers-more']") == []
    end

    items =
      Floki.find(
        doc,
        "#dashboard-contribution [data-form='wide'] [data-role='contribution-item']"
      )

    assert length(items) == 3
    assert Floki.find(doc, "#dashboard-contribution [data-role='contribution-widget-more']") == []
  end

  # User story (Sprint 38 C3; board 03 „Beitrag je Position“ L; board 01,
  # finding 9: a list without its sum):
  # As the operator reading „Beitrag je Position“ at L,
  # I want the period's result over the list as its figure, its basis on
  # the line, and the six largest contributions with their bars,
  # so that I read what the rows add up to.
  #
  # Acceptance criteria:
  # - The figure is GET /api/v1/performance/contribution?period=1y's
  #   totals.result with the base currency, and that is the read's sum:
  #   every position's contribution plus the three remainder lines.
  # - Its line reads „Result of the period · sum of all contributions“.
  # - The six largest contributions by their amount stand as rows, each
  #   with its figure and its bar; one line counts the rest, on the
  #   footer's line, which a row's taller neighbour never cuts (the UAT
  #   persona saw it cut under the rows at 1200 px).
  # - Each bar's length is its amount against the largest amount listed,
  #   which fills 45 % of the track (`Widget.bar/1`): the largest by value,
  #   not by the Decimal struct's fields (a 400.00 is not larger than a
  #   1916.5; the closing act's D1 lens, from Sprint 36's code).
  test "„Beitrag je Position“ L draws the period's result and six contributions", %{
    conn: conn
  } do
    seed!(20)
    path = dashboard!()
    read = api("/api/v1/performance/contribution?period=1y")
    doc = rendered(conn, path)

    result = Decimal.new(read["totals"]["result"])

    sum =
      Enum.reduce(
        Enum.map(read["positions"], & &1["contribution"]) ++ Map.values(read["remainder"]),
        Decimal.new(0),
        &Decimal.add(Decimal.new(&1), &2)
      )

    assert Decimal.eq?(sum, result)

    [figure] = Floki.find(doc, "#dashboard-contribution [data-role='contribution-result']")

    assert figure |> Floki.find(".widget-figure__value") |> text() ==
             Format.signed_decimal(result, 2) <> " " <> read["base_currency"]

    assert doc |> Floki.find("#dashboard-contribution [data-slot='line']") |> text() ==
             "Result of the period · sum of all contributions"

    items =
      Floki.find(
        doc,
        "#dashboard-contribution [data-form='wide'] [data-role='contribution-item']"
      )

    largest =
      read["positions"]
      |> Enum.sort_by(&Decimal.abs(Decimal.new(&1["contribution"])), {:desc, Decimal})
      |> Enum.take(6)

    assert Enum.map(items, &hd(Floki.attribute(&1, "data-security-id"))) ==
             Enum.map(largest, &to_string(&1["security_id"]))

    top = largest |> hd() |> Map.fetch!("contribution") |> Decimal.new() |> Decimal.abs()

    for {item, position} <- Enum.zip(items, largest) do
      amount = Decimal.new(position["contribution"])

      assert item |> Floki.find(".widget-row__figure") |> text() ==
               Format.signed_decimal(amount, 2)

      assert [bar] = Floki.find(item, "[data-anatomy='bar'] .widget-bar__fill")

      width =
        amount
        |> Decimal.abs()
        |> Decimal.div(top)
        |> Decimal.mult(45)
        |> Decimal.round(1)
        |> Decimal.to_string(:normal)

      assert Floki.attribute(bar, "style") == ["width: #{width}%"],
             "the bar of #{position["security_name"]} is #{inspect(Floki.attribute(bar, "style"))}, not #{width} %"
    end

    assert doc
           |> Floki.find(
             "#dashboard-contribution [data-slot='footer'] [data-role='contribution-widget-more']"
           )
           |> text() == "#{length(read["positions"]) - 6} more in the list"

    assert Floki.find(
             doc,
             "#dashboard-contribution [data-form='wide'] [data-role='contribution-widget-more']"
           ) == []
  end
end
