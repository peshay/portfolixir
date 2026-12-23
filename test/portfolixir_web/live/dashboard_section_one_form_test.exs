defmodule PortfolixirWeb.DashboardSectionOneFormTest do
  # A section („Zeile“) is one content in every width class (DESIGN.md →
  # "Components"; ADR-0062's amendment of 2026-12-13, point 1): its table
  # becomes rows on a narrow tile. The markup's half: a table opts in with
  # `data-rows`, names each column a row's pair shows (`data-label`) and the
  # figure the row leads with (`data-lead`). A new section with a table is a
  # line of @sections.
  #
  # Elsewhere: how the rows are drawn, and that no head is dropped, is
  # measured by test/browser/section_rows_test.exs and
  # dashboard_widths_test.exs; the figures of „Beitrag je Position“, the
  # performance bands, „Größte Einzelpositionen“ and „Eigene Regeln“ in
  # their rows are dashboard_holdings_widgets_test.exs and
  # dashboard_risk_widgets_test.exs, with their routes; the width class by
  # the number of picked columns is
  # test/portfolixir_web/dashboard/widgets/positions_test.exs.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [element: 2, live: 2, render_click: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.ReviewSeedBoard

  # Of each section on the review seed: its starter, its item, what its rows
  # are, the lead's name and how it reads, and the names of a row's pairs.
  # `""` is a pair without a name (a depot, a view, a class); a lead that
  # says what it is (a date, a balance) has no name.
  @percent ~r/^[+-]?[\d.,]+ ?%$/
  @money ~r/^-?[\d.,]+( [A-Z]{3})?$/
  @sections [
    {"holdings", "performance-section", "table[data-role='perf-summary-table'][data-rows]",
     {"TTWROR", @percent}, ["Start (EUR)", "End (EUR)", "Flows (EUR)", :benchmark]},
    {"holdings", "positions", "table.holdings-positions-table[data-rows='']", {nil, @money},
     [""]},
    {"holdings", "cash-accounts", "table.cash-table[data-rows]", {nil, ~r/^-?[\d.,]+ [A-Z]{3}/},
     []},
    {"allocation_targets", "allocation", "table.drift-table[data-rows]",
     {nil, ~r/^-?[\d.,]+ EUR$|^—$/}, ["Value", "Actual", "Target"]},
    {"snapshots", "snapshot-comparison", "table[data-role='comparison-table'][data-rows]",
     {"Frozen value", @money}, ["Frozen return", "Real return"]},
    {"snapshots", "snapshot-list", "table[data-role='snapshot-list'][data-rows]",
     {nil, ~r/^\d{4}-\d\d-\d\d$/}, [""]},
    {"risk", "crash-section", "table.crash-windows-table[data-rows]", {nil, ~r/ %$|^—$/},
     ["High", "Low"]},
    {"risk", "asset-class-limits", "table[data-rows]", {nil, ~r/^-?\d|^not computable$/},
     ["Observations"]}
  ]

  # The pairs of a row: each named cell's name and its text.
  defp pairs(row),
    do:
      Enum.map(
        Floki.find(row, "td[data-label]"),
        &{hd(Floki.attribute(&1, "data-label")), text(&1)}
      )

  # User story:
  # As the operator who reads the sections of my dashboards on a phone,
  # I want each section's table as rows that lead with the figure that
  # matters and name every other column of the desk,
  # so that the phone shows what the desk shows and nothing scrolls sideways.
  #
  # Acceptance criteria:
  # - On the review seed every section of the four starters that has a table
  #   opts in to the row form and draws at least one row: its lead reads as
  #   the table above says and carries its name where the hidden head did
  #   (the return is „TTWROR“, the frozen value „Frozen value“), its pairs
  #   have the head's names in the head's order, the currency in them.
  # - With a benchmark in the address „Wertentwicklung“ draws one chart; its
  #   legend and each period's last pair name the benchmark.
  # - „Positionen“ has a row per holding of GET
  #   /api/v1/portfolios/:id/holdings over every portfolio, named by its
  #   security (`data-name`), led by its quantity.
  # - „Allokation“ pairs each category with the value and the actual weight
  #   GET /api/v1/portfolios/:id/allocation answers; the snapshot list leads
  #   with the days GET /api/v1/snapshots answers, in its order.
  # - „Anlageklassen-Obergrenzen“ leads each pair of securities with the
  #   coefficient of GET /api/v1/portfolios/:id/risk, its sign included, or
  #   with „not computable“, and pairs it with its observations of those it
  #   needs.
  # - A section draws no phone rows of Wealth's beside its table.
  # - A head that holds a control is marked for the row form's strip, any
  #   other is not.
  test "each section's table is rows with their lead and their named pairs", %{conn: conn} do
    ReviewSeedBoard.load_seed!()
    close_against_each_other!("DE0008404005", "IE00B4L5Y983")

    benchmark =
      Catalog.list_securities() |> Enum.filter(& &1.is_benchmark) |> Enum.min_by(& &1.id)

    pages =
      Map.new(~w(holdings allocation_targets snapshots risk), fn key ->
        {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), key, %{})
        query = URI.encode_query(%{"benchmark[]" => "security:#{benchmark.id}"})
        {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?" <> query)
        ReviewSeedBoard.render_board(view)
        {key, document(view)}
      end)

    wrong =
      for {starter, item, table, {lead_name, lead}, names} <- @sections,
          rows = rows(pages[starter], item, table),
          names = Enum.map(names, &if(&1 == :benchmark, do: benchmark.name, else: &1)),
          problem <- row_problems(rows, lead_name, lead, names),
          do: "#{item}: #{problem}"

    assert wrong == []

    for {starter, page} <- pages do
      assert Floki.find(page, "[data-role='dashboard-grid'] .phone-rows") == [], starter
      heads_marked!(page)
    end

    assert text(
             pages["holdings"],
             "#dashboard-performance-section .perf-figure [data-role='benchmark-legend']"
           ) =~
             benchmark.name

    positions = rows(pages["holdings"], "positions", "table")

    holdings =
      Enum.flat_map(
        Portfolios.list_portfolios(),
        &api_data("/api/v1/portfolios/#{&1.id}/holdings")
      )

    assert length(positions) == length(holdings)

    for row <- positions do
      assert [_name] = Floki.find(row, "td[data-name][data-column='security']")
      assert [_lead] = Floki.find(row, "td[data-lead][data-column='quantity']")
    end

    [tree] =
      Floki.attribute(
        pages["allocation_targets"],
        "#dashboard-allocation select option[selected]",
        "value"
      )

    allocation =
      api_data(
        "/api/v1/portfolios/#{Portfolios.first_portfolio().id}/allocation?classification_id=#{tree}"
      )

    categories = Map.new(allocation["categories"], &{&1["name"], &1})

    for row <- categories_of(pages["allocation_targets"]) do
      category = categories[hd(Floki.attribute(row, "data-name"))]
      assert [{"Value", value}, {"Actual", actual}, {"Target", _target}] = pairs(row)
      assert value == Format.money(Decimal.new(category["market_value"]))
      assert actual == Format.percent(Decimal.new(category["actual_weight"])) <> "%"

      if category["drift_value"],
        do: assert(lead(row) =~ Format.money(Decimal.new(category["drift_value"])))
    end

    assert pages["snapshots"] |> rows("snapshot-list", "table") |> Enum.map(&lead/1) ==
             Enum.map(
               api_data("/api/v1/snapshots")["snapshots"],
               &Format.date(Date.from_iso8601!(&1["as_of"]))
             )

    risk = api_data("/api/v1/portfolios/#{Portfolios.first_portfolio().id}/risk")
    names = Map.new(risk["top_holdings"], &{&1["security_id"], &1["security_name"]})
    correlations = risk["metrics"]["correlations"]["pairs"]

    drawn =
      for row <- rows(pages["risk"], "asset-class-limits", "table"),
          do: {text(row, "td:first-child"), lead(row), pairs(row)}

    assert drawn ==
             for(
               pair <- correlations,
               do:
                 {names[pair["security_id_a"]] <> " · " <> names[pair["security_id_b"]],
                  coefficient(pair["value"]),
                  [{"Observations", "#{pair["observations"]} / #{pair["required"]}"}]}
             )

    assert ["-" <> _] = for(%{"value" => value} <- correlations, value, do: value)
    assert Enum.any?(correlations, &is_nil(&1["value"]))
  end

  defp coefficient(nil), do: "not computable"
  defp coefficient(value), do: value |> Decimal.new() |> Format.plain_decimal(2)

  # The seed closes each security once a week, too seldom for a correlation:
  # two of its largest positions get a close a day for ten weeks, the one up
  # when the other is down, so that their pair has a coefficient, below zero.
  defp close_against_each_other!(one_isin, other_isin) do
    for {isin, up} <- [{one_isin, 0}, {other_isin, 1}],
        security <- Catalog.list_securities(),
        security.isin == isin do
      put_quotes!(
        security,
        for(
          back <- 0..69,
          do: {Date.add(Clock.today(), -back), if(rem(back, 2) == up, do: "104", else: "100")}
        )
      )
    end
  end

  defp rows(page, item, table), do: Floki.find(page, "#dashboard-#{item} #{table} > tbody > tr")

  defp categories_of(page), do: Floki.find(page, "[data-role='allocation-category']")

  defp lead(row), do: text(row, "[data-lead]")

  defp row_problems([], _lead_name, _lead, _names), do: ["draws no row"]

  defp row_problems(rows, lead_name, lead, names) do
    Enum.flat_map(rows, fn row ->
      drawn = Enum.map(pairs(row), &elem(&1, 0))

      [
        lead(row) =~ lead || "leads with #{inspect(lead(row))}",
        Floki.attribute(row, "[data-lead]", "data-lead-label") == List.wrap(lead_name) ||
          "names its lead other than #{inspect(lead_name)}",
        List.starts_with?(drawn, names) || "names its pairs #{inspect(drawn)}"
      ]
      |> Enum.reject(&(&1 == true))
    end)
  end

  @controls "button, a[href], summary, input, select"

  # Every `data-rows` table's head on the page: those that hold a control
  # are marked `data-controls`, the others not.
  defp heads_marked!(page) do
    heads = Floki.find(page, "table[data-rows] > thead")
    assert heads != []

    for head <- heads do
      holds = Floki.find(head, @controls) != []
      marked = Floki.attribute(head, "data-controls") != []

      assert holds == marked,
             "a head #{if holds, do: "with", else: "without"} a control: " <> text(head)
    end
  end

  # A depot with cash, two securities filed into two categories of an own
  # tree and one filed nowhere; a plan of 40 % on each category, so it
  # allocates 80 % and the drift's ⓘ carries the worked figure that says why
  # a drift is not Ist − Soll (ADR-0040 §2).
  defp allocation_world do
    today = Clock.today()
    world = base_world(name: "Allokation")
    deposit!(world, "10000", Date.add(today, -200))
    tree = tree!("Strategy")

    categories =
      for {name, quantity, price, close, category} <- [
            {"Corvid Physical Test ETC", "5", "1000", "1100", "Commodities"},
            {"Kestrel Industrial Test NV", "30", "100", "90", "Growth"},
            {"Loose Test Fund", "2", "50", "55", nil}
          ] do
        security = create_security!(name: name)
        buy!(world, security, quantity: quantity, price: price, date: Date.add(today, -190))
        put_quotes!(security, [{Date.add(today, -190), price}, {today, close}])

        if category do
          category = category!(tree, category)
          assign!(security, category)
          category
        end
      end

    put_targets!(world, for(category <- categories, category, do: {category, "0.4"}))
  end

  # User story:
  # As the operator who sorts the flat worklist or reads why a drift is not
  # Ist − Soll on a phone,
  # I want the sort controls and the drift's ⓘ there in the row form, and no
  # pair or lead that says nothing,
  # so that the phone offers what the desk offers and each pair says
  # something.
  #
  # Acceptance criteria:
  # - The drift table's head holds the ⓘ with the drift basis' worked figure,
  #   the flat worklist's its three sort controls; both heads are marked for
  #   the row form's strip.
  # - In the drift table, each category opened, „Nicht zugeordnet“ included,
  #   and in the flat worklist, every pair or lead that reads nothing or a
  #   dash alone (a position without its own target, the unassigned bucket's
  #   target and drift, cash's category) is marked `data-none`, which the row
  #   form does not draw, and no other is.
  test "a head with a control and a cell without a figure are marked for the row form", %{
    conn: conn
  } do
    allocation_world()
    dashboard!("Zeilen", stacked([{"allocation", "row"}]))
    {:ok, view, _html} = live(conn, "/")
    ReviewSeedBoard.render_board(view)
    widget = "#dashboard-allocation"
    press = &(view |> element(widget <> " " <> &1) |> render_click())

    drift = document(view)
    assert [_tip] = Floki.find(drift, widget <> " table.drift-table thead[data-controls] summary")
    assert text(drift, widget <> " [data-role='drift-basis-tip']") =~ "80"
    heads_marked!(drift)

    for id <-
          Floki.attribute(
            drift,
            widget <> " [data-role='toggle-positions']",
            "phx-value-category-id"
          ),
        do: press.("button[data-role='toggle-positions'][phx-value-category-id='#{id}']")

    drift = document(view)

    assert texts(drift, widget <> " [data-role='allocation-position'] td:first-child")
           |> length() == 3

    press.("[data-role='allocation-mode-flat']")
    flat = document(view)

    assert Floki.attribute(
             flat,
             widget <> " table[data-role='flat-positions'] thead[data-controls] button",
             "data-role"
           ) == ~w(flat-sort-category flat-sort-value flat-sort-drift)

    heads_marked!(flat)

    for {name, page} <- [{"the drift table", drift}, {"the flat worklist", flat}] do
      cells =
        for cell <- Floki.find(page, widget <> " table[data-rows] tbody td"),
            Floki.attribute(cell, "data-label") ++ Floki.attribute(cell, "data-lead") != [],
            do: {text(cell), Floki.attribute(cell, "data-none") != []}

      assert Enum.reject(cells, fn {text, marked} -> marked == text in ["", "—"] end) == [], name
      assert Enum.any?(cells, &elem(&1, 1)), "#{name} has no empty cell to mark"
    end
  end
end
