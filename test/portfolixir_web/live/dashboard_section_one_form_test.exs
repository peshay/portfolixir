defmodule PortfolixirWeb.DashboardSectionOneFormTest do
  # Sprint 41 Lane N (#1598; ADR-0062's amendment of 2026-12-13, point 1;
  # board ux-design-2026-12-13-sprint41/02 A): a section („Zeile“) is one
  # content in every width class. The server half: a section draws one
  # form, which the browser walk test/browser/dashboard_widths.js measures
  # at 393, 700 and 1200 px; a table that becomes rows under a tile of
  # 440 px opts in (`data-rows`) and names each column a row's pair shows
  # (`data-label`), its leading cell marked (`data-lead`); every figure a
  # pair shows is held against the section's route for the same view and
  # period. LiveViewTest applies no CSS, so where the rows stand is the
  # walk's. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo
  alias PortfolixirWeb.Dashboard.Widgets.Positions, as: PositionsWidget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.ReviewSeedBoard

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

  defp dashboard!(items) do
    layout =
      items
      |> Enum.with_index()
      |> Enum.map(fn {{kind, size}, index} ->
        %{"kind" => kind, "size" => size, "col" => 1, "row" => 1 + index * 4}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Zeilen", "layout" => layout})

    dashboard
  end

  # A board over the review seed waits as long as that fixture needs
  # (#1606), and a board over a small world returns as soon as it landed.
  defp doc(conn, path \\ "/") do
    {:ok, view, _html} = live(conn, path)
    ReviewSeedBoard.render_board(view)
    view |> render() |> Floki.parse_document!()
  end

  # The pairs of a row: each `data-label` cell's label and its text.
  defp pairs(row) do
    for cell <- Floki.find(row, "td[data-label]") do
      {hd(Floki.attribute(cell, "data-label")), text(cell)}
    end
  end

  defp lead(row), do: row |> Floki.find("[data-lead]") |> text()

  # A section draws one form: no compact form, its table rows ready.
  defp one_form!(doc, id) do
    assert [_section] = Floki.find(doc, "##{id}")
    assert Floki.find(doc, "##{id} [data-form='compact']") == [], "#{id} draws a compact form"
  end

  # Twelve securities bought a year and a bit ago, each quoted since, so
  # the contribution lists more than ten rows.
  defp contribution_world do
    today = Clock.today()
    world = base_world(name: "Zeilen")
    deposit!(world, "20000", Date.add(today, -400))

    for {name, n} <-
          Enum.with_index(
            ~w(Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda My),
            1
          ) do
      security = create_security!(name: name <> " Linien")

      put_quotes!(security, [
        {Date.add(today, -390), "50"},
        {today, Integer.to_string(40 + 3 * n)}
      ])

      buy!(world, security, quantity: "2", price: "50", date: Date.add(today, -390))
    end

    world
  end

  describe "„Beitrag je Position“, „Größte Einzelpositionen“ and „Eigene Regeln“ (Sprint 41 N2)" do
    # User story (Sprint 41 N2; board 02 A, rule 1):
    # As the operator who reads which position made the period's result
    # on a phone,
    # I want „Beitrag je Position“ to draw every row and column it draws
    # at the desk, the rows no position owns and the sum too,
    # so that the phone shows the same contributions as the desk and the
    # API.
    #
    # Acceptance criteria:
    # - The section draws no compact form; its table becomes rows under a
    #   tile of 820 px, the width its columns take (`data-rows="wide"`).
    # - Each position's row leads with its contribution and names its five
    #   other columns as pairs, Start, Flows, Income, Costs and End, each
    #   the figure GET /api/v1/performance/contribution?period=1y answers
    #   for that position.
    # - The rows no position owns lead with the read's remainder figures;
    #   their dashes are no pair. The sum row leads with totals.result.
    # - „Show all 12“ stands in the table, as at the desk.
    test "„Beitrag je Position“ draws every row and column as rows, as the API answers",
         %{conn: conn} do
      contribution_world()
      dashboard!([{"contribution", "row"}])
      read = api("/api/v1/performance/contribution?period=1y")
      doc = doc(conn)

      one_form!(doc, "dashboard-contribution")
      assert [_table] = Floki.find(doc, ~s(#dashboard-contribution table[data-rows="wide"]))
      rows = Floki.find(doc, "#dashboard-contribution table [data-role='contribution-row']")
      assert length(rows) == 10
      positions = Map.new(read["positions"], &{to_string(&1["security_id"]), &1})
      money = &Format.money(Decimal.new(&1))
      signed = &Format.signed_decimal(Decimal.new(&1), 2)

      for row <- rows do
        p = positions[hd(Floki.attribute(row, "data-security-id"))]

        assert pairs(row) == [
                 {"Start", money.(p["start_value"])},
                 {"Flows", signed.(p["net_flows"])},
                 {"Income", signed.(p["income"])},
                 {"Costs", money.(p["costs"])},
                 {"End", money.(p["end_value"])}
               ]

        assert lead(row) == signed.(p["contribution"])
      end

      remainder = Floki.find(doc, "#dashboard-contribution [data-role='contribution-remainder']")

      assert Enum.map(remainder, &{hd(Floki.attribute(&1, "data-line")), lead(&1)}) ==
               Enum.map(
                 ~w(interest standalone_fees_and_taxes cash_currency_effect),
                 &{&1, signed.(read["remainder"][&1])}
               )

      assert Enum.all?(remainder, &(pairs(&1) == []))
      assert Enum.all?(remainder, &(length(Floki.find(&1, "td[data-none]")) == 5))

      sum = Floki.find(doc, "#dashboard-contribution [data-role='contribution-sum']")
      assert lead(sum) =~ signed.(read["totals"]["result"])
      assert Enum.map(pairs(sum), &elem(&1, 0)) == ~w(Start Flows Income Costs End)

      assert text(Floki.find(doc, "#dashboard-contribution [data-role='contribution-show-all']")) ==
               "Show all 12"
    end

    # User story (Sprint 41 N2; board 02 A, „Größte Einzelpositionen“ and
    # „Eigene Regeln“):
    # As the operator who reads the risk sections on a phone,
    # I want „Größte Einzelpositionen“ to keep its asset class and value
    # and „Eigene Regeln“ its line beside the measured figure,
    # so that no column of the desk is left out on the phone.
    #
    # Acceptance criteria:
    # - „Größte Einzelpositionen“: each holding leads with its weight; its
    #   asset class, its value and its threshold mark stand on its second
    #   line, the value and the weight GET /api/v1/portfolios/:id/risk's.
    # - „Eigene Regeln“: each finding leads with its state; measured and
    #   line are two pairs, as GET /api/v1/portfolios/:id/policy_findings
    #   answers; the line is not drawn a second time under the measured
    #   figure.
    # - Neither draws a compact form.
    test "„Größte Einzelpositionen“ and „Eigene Regeln“ keep every column as rows, as the API answers",
         %{conn: conn} do
      world = contribution_world()
      [first | _] = Portfolixir.Catalog.list_securities(sort: {:name, :asc})

      {:ok, _rule} =
        PolicyRules.create_rule(
          Actor.owner_ui(),
          %{
            portfolio_id: world.portfolio.id,
            view_id: nil,
            name: "Alpha cap",
            version: %{
              subject_type: "security",
              security_id: first.id,
              measure: "weight",
              kind: "cap",
              threshold: "5",
              severity: "hard"
            }
          },
          today: Clock.today()
        )

      dashboard!([{"top_holdings", "row"}, {"own_rules", "row"}])
      risk = api("/api/v1/portfolios/#{world.portfolio.id}/risk")
      findings = api("/api/v1/portfolios/#{world.portfolio.id}/policy_findings")
      doc = doc(conn)

      one_form!(doc, "dashboard-top-holdings")
      one_form!(doc, "dashboard-own-rules")

      rows = Floki.find(doc, "#dashboard-top-holdings table[data-rows] tbody tr")
      assert length(rows) == length(risk["top_holdings"])
      by_id = Map.new(risk["top_holdings"], &{to_string(&1["security_id"]), &1})

      for row <- rows do
        h = by_id[hd(Floki.attribute(row, "data-security-id"))]
        assert lead(row) == Format.plain_decimal(Decimal.new(h["weight"]), 1) <> " %"
        assert [{"", _class}, {"", value}, {"", mark}] = pairs(row)

        assert value ==
                 Format.money(Decimal.new(h["market_value"])) <> " " <> risk["base_currency"]

        assert mark != ""
      end

      [finding] = findings["findings"]
      [row] = Floki.find(doc, "#dashboard-own-rules table[data-rows] tbody tr")
      assert Floki.attribute(row, "data-state") == [finding["state"]]
      assert lead(row) =~ "breached"
      assert [{"Measured", measured}, {"Line", line}] = pairs(row)
      assert measured =~ Format.plain_decimal(Decimal.new(finding["value"]), 1)
      assert line =~ "5"
      assert Floki.find(row, ".policy-rule__line-sub") != []
    end
  end

  describe "„Wertentwicklung“, „Allokation“ and the two snapshot sections on the review seed (Sprint 41 N3)" do
    setup do
      ReviewSeedBoard.load_seed!()

      starters =
        Map.new(~w(holdings allocation_targets snapshots), fn key ->
          {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), key, %{})
          {key, dashboard}
        end)

      benchmark =
        Repo.one(
          from(s in Portfolixir.Catalog.Security,
            where: s.is_benchmark,
            order_by: s.id,
            limit: 1,
            select: s.id
          )
        )

      %{starters: starters, benchmark: benchmark}
    end

    # User story (Sprint 41 N3; board 02 A, rules 1 and 3; #1598's case of
    # a narrow „Wertentwicklung“ without its benchmark):
    # As the operator who compares the portfolio with a benchmark on a
    # phone,
    # I want the section „Wertentwicklung“ to draw its benchmark's line as
    # at the desk and „Daten als Tabelle“ as rows,
    # so that the phone shows the comparison the desk shows.
    #
    # Acceptance criteria:
    # - With a benchmark chosen the section draws one chart, no compact
    #   form, and that chart names the benchmark in its legend.
    # - „Daten als Tabelle“ is a `data-rows` table: each period leads with
    #   its return and names its start, end, flows and the benchmark's
    #   return as pairs.
    # - The S41 closing act, group N, finding 4: the pairs carry the unit
    #   the hidden head carried, the base currency („Start (EUR)“, „End
    #   (EUR)“, „Flows (EUR)“), and the leading return is named „TTWROR“
    #   (`data-lead-label`), as its head names it.
    test "„Wertentwicklung“ draws its benchmark at every width and its table as rows",
         %{conn: conn, starters: starters, benchmark: benchmark} do
      query = URI.encode_query(%{"benchmark[]" => "security:#{benchmark}"})
      doc = doc(conn, "/dashboards/#{starters["holdings"].id}?" <> query)
      one_form!(doc, "dashboard-performance-section")
      assert [figure] = Floki.find(doc, "#dashboard-performance-section .perf-figure")
      legend = text(Floki.find(figure, "[data-role='benchmark-legend']"))
      name = Repo.get!(Portfolixir.Catalog.Security, benchmark).name
      assert legend =~ name

      rows = Floki.find(figure, "table[data-rows][data-role='perf-summary-table'] tbody tr")
      assert rows != []

      [currency] =
        Regex.run(
          ~r/Start value \((\w{3})\)/,
          text(Floki.find(figure, "table[data-role='perf-summary-table'] thead")),
          capture: :all_but_first
        )

      for row <- rows do
        assert Enum.map(pairs(row), &elem(&1, 0)) ==
                 ["Start (#{currency})", "End (#{currency})", "Flows (#{currency})", name]

        assert lead(row) =~ "%"
        assert Floki.attribute(row, "[data-lead]", "data-lead-label") == ["TTWROR"]
      end
    end

    # User story (Sprint 41 N3; board 02 A, rule 1):
    # As the operator who checks the drift and the snapshots on a phone,
    # I want the drift table of „Allokation“, „Vergleich gegen einen
    # Snapshot“'s table and „Snapshot-Liste“ as rows,
    # so that no table scrolls sideways in its tile.
    #
    # Acceptance criteria:
    # - The drift table is a `data-rows` table: each category with a
    #   target leads with its drift and names its value, actual and target
    #   weights as pairs, each the figure GET
    #   /api/v1/portfolios/:id/allocation answers for the classification
    #   the section shows.
    # - The comparison's weekly rows lead with the frozen value and name
    #   both returns; the list's rows lead with the as-of date and name
    #   the scope.
    # - The S41 closing act, group N, finding 4: the comparison's leading
    #   figure is named „Frozen value“ (`data-lead-label`), as its head
    #   names it; a date needs no name.
    # - None of the three draws a compact form.
    test "the drift table, the comparison and the snapshot list are rows, as the API answers",
         %{conn: conn, starters: starters} do
      doc = doc(conn, "/dashboards/#{starters["allocation_targets"].id}")
      one_form!(doc, "dashboard-allocation")

      [classification] =
        Floki.attribute(doc, "#dashboard-allocation select option[selected]", "value")

      portfolio = Portfolios.first_portfolio()

      read =
        api("/api/v1/portfolios/#{portfolio.id}/allocation?classification_id=#{classification}")

      by_name = Map.new(read["categories"], &{&1["name"], &1})

      rows =
        Floki.find(
          doc,
          "#dashboard-allocation table[data-rows] [data-role='allocation-category']"
        )

      assert rows != []

      for row <- rows do
        category = by_name[hd(Floki.attribute(row, "data-name"))]
        [{"Value", value}, {"Actual", actual}, {"Target", _target}] = pairs(row)
        assert value == Format.money(Decimal.new(category["market_value"]))
        assert actual == Format.percent(Decimal.new(category["actual_weight"])) <> "%"

        if category["drift_value"],
          do: assert(lead(row) =~ Format.money(Decimal.new(category["drift_value"])))
      end

      doc = doc(conn, "/dashboards/#{starters["snapshots"].id}")
      one_form!(doc, "dashboard-snapshot-comparison")
      one_form!(doc, "dashboard-snapshot-list")

      weeks = Floki.find(doc, "#dashboard-snapshot-comparison table[data-rows] tbody tr")
      assert weeks != []

      assert Enum.all?(
               weeks,
               &(Enum.map(pairs(&1), fn {l, _} -> l end) == ["Frozen return", "Real return"])
             )

      assert Enum.all?(weeks, &(lead(&1) != ""))

      assert Enum.all?(
               weeks,
               &(Floki.attribute(&1, "[data-lead]", "data-lead-label") == ["Frozen value"])
             )

      snapshots = api("/api/v1/snapshots")["snapshots"]
      listed = Floki.find(doc, "#dashboard-snapshot-list table[data-rows] tbody tr")
      assert length(listed) == length(snapshots)

      assert Enum.map(listed, &lead/1) ==
               Enum.map(snapshots, &Format.date(Date.from_iso8601!(&1["as_of"])))
    end
  end

  describe "„Positionen“, „Verrechnungskonten“, „Crashes“ and the correlations on the review seed (Sprint 41 N4)" do
    setup do
      ReviewSeedBoard.load_seed!()

      starters =
        Map.new(~w(holdings risk), fn key ->
          {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), key, %{})
          {key, dashboard}
        end)

      %{starters: starters}
    end

    # User story (Sprint 41 N4; board 02 A, rule 1):
    # As the operator who reads the holdings and the risk sections on a
    # phone,
    # I want „Positionen“, „Verrechnungskonten“, the crash windows of
    # „Crashes“ and the correlations of „Anlageklassen-Obergrenzen“ as
    # rows of their tables, as the other sections,
    # so that each shows the columns of the desk and none scrolls sideways.
    #
    # Acceptance criteria:
    # - „Positionen“ draws no compact form and no phone rows of Wealth's:
    #   each position's security names its row (`data-name`), its
    #   quantity leads it (the picker's defaults), its depot stands as a
    #   pair without a name; one row per holding of GET
    #   /api/v1/portfolios/:id/holdings for every portfolio.
    # - „Verrechnungskonten“ draws no compact form; each account leads
    #   with its balance.
    # - „Crashes“ draws its windows' table, not Wealth's phone rows: each
    #   window leads with its decline (a dash for a manual one) and names
    #   its high and low as pairs.
    # - The correlations lead with the correlation and name the
    #   observations.
    # User story (the S41 closing act, gate lens, design case 6; plan
    # D-4, D-5):
    # As the operator who picks more of „Positionen“' columns,
    # I want its table to turn to its rows on every tile its picked
    # columns do not fit,
    # so that it scrolls sideways at no width.
    #
    # Acceptance criteria:
    # - Up to three picked columns the table is rows under 440 px
    #   (`data-rows`), as before; four to six need up to 769 px with the
    #   tile's inset (the widest six measured in DejaVu Sans) and are rows
    #   under 820 px (`data-rows="wide"`, „Beitrag je Position“'s class);
    #   seven to eleven need up to 1245 px and are rows under 1340 px
    #   (`data-rows="wider"`).
    test "„Positionen“ is rows on a wider tile the more columns are picked",
         %{conn: conn, starters: starters} do
      {:ok, view, _html} = live(conn, "/dashboards/#{starters["holdings"].id}")
      ReviewSeedBoard.render_board(view)

      every =
        PositionsWidget.default_columns() ++
          ~w(isin wkn currency avg_cost latest_price market_value unrealized_pnl_abs unrealized_pnl_pct)

      for {columns, rows} <- [
            {PositionsWidget.default_columns(), ""},
            {~w(security quantity), ""},
            {PositionsWidget.default_columns() ++ ~w(market_value), "wide"},
            {PositionsWidget.default_columns() ++ ~w(latest_price market_value), "wide"},
            {Enum.take(every, 6), "wide"},
            {Enum.take(every, 7), "wider"},
            {every, "wider"}
          ] do
        render_change(view, "set_holdings_columns", %{"columns" => columns})

        marked =
          view
          |> render()
          |> Floki.parse_document!()
          |> Floki.attribute("#dashboard-positions table.holdings-positions-table", "data-rows")

        assert marked == [rows], "#{length(columns)} columns: #{inspect(marked)}"
      end
    end

    test "„Positionen“, „Verrechnungskonten“, „Crashes“ and the correlations are rows",
         %{conn: conn, starters: starters} do
      doc = doc(conn, "/dashboards/#{starters["holdings"].id}")
      one_form!(doc, "dashboard-positions")
      one_form!(doc, "dashboard-cash-accounts")
      assert Floki.find(doc, "#dashboard-positions .phone-rows") == []

      rows = Floki.find(doc, "#dashboard-positions table[data-rows] tbody tr")

      holdings =
        Portfolios.list_portfolios()
        |> Enum.flat_map(&api("/api/v1/portfolios/#{&1.id}/holdings"))

      assert length(rows) == length(holdings)

      for row <- rows do
        assert [_name] = Floki.find(row, "td[data-name][data-column='security']")
        assert [_lead] = Floki.find(row, "td[data-lead][data-column='quantity']")
        assert [{"", _depot}] = pairs(row)
      end

      accounts = Floki.find(doc, "#dashboard-cash-accounts table[data-rows] tbody tr")
      assert accounts != []
      assert Enum.all?(accounts, &(lead(&1) != ""))

      doc = doc(conn, "/dashboards/#{starters["risk"].id}")
      one_form!(doc, "dashboard-crash-section")
      assert Floki.find(doc, "#dashboard-crash-section .phone-rows") == []

      windows =
        Floki.find(doc, "#dashboard-crash-section table.crash-windows-table[data-rows] tbody tr")

      assert windows != []

      for window <- windows do
        assert ["High", "Low" | _] = Enum.map(pairs(window), &elem(&1, 0))
        assert lead(window) =~ ~r/%|—/
      end

      pairs_rows = Floki.find(doc, "#dashboard-asset-class-limits table[data-rows] tbody tr")
      assert pairs_rows != []
      assert Enum.all?(pairs_rows, &(Enum.map(pairs(&1), fn {l, _} -> l end) == ["Observations"]))
    end
  end

  describe "„Wertentwicklung“ at its levels on the review seed (Sprint 41 F3)" do
    setup do
      ReviewSeedBoard.load_seed!()
      {:ok, holdings} = Dashboards.copy_template(Actor.owner_ui(), "holdings", %{})
      %{holdings: holdings}
    end

    # User story (Sprint 41 F3; ADR-0062's amendment of 2026-12-13, the
    # addition of 2026-12-15, point 6; board ux-design-2026-12-13-sprint41/04
    # A):
    # As the operator who reads „Wertentwicklung“ by its categories or its
    # securities,
    # I want its plot across the width and its table under it, the table
    # rows on a phone,
    # so that the plot has the room of the tile and the table every
    # figure, in every class.
    #
    # Acceptance criteria:
    # - At the levels „Kategorien“ and „Wertpapiere“ in the value series
    #   the legend is a `data-rows` table: each band leads with its value
    #   and names its share and its change as pairs, the value GET
    #   /api/v1/performance/bands answers for that band, level and period.
    # - Where the plot and the table stand is the browser walk's
    #   (dashboard_widths.js, the plot's rule and the table under it).
    test "the levels' table is rows under its plot, its values the bands read's",
         %{conn: conn, holdings: holdings} do
      {:ok, view, _html} = live(conn, "/dashboards/#{holdings.id}")
      ReviewSeedBoard.render_board(view)
      section = "#dashboard-performance-section"
      view |> element(section <> " [data-role='chart-series'] button", "Value") |> render_click()
      ReviewSeedBoard.render_board(view)

      for {label, level} <- [{"Categories", "category"}, {"Securities", "security"}] do
        view
        |> element(section <> " [data-role='performance-level'] button", label)
        |> render_click()

        ReviewSeedBoard.render_board(view)
        doc = view |> render() |> Floki.parse_document!()
        read = api("/api/v1/performance/bands?level=#{level}&period=1y")
        by_key = Map.new(read["bands"], &{&1["key"], &1})
        rows = Floki.find(doc, section <> " table.stack-legend[data-rows] tbody tr")
        assert rows != [], level

        for row <- rows do
          band = by_key[hd(Floki.attribute(row, "data-band"))]
          assert lead(row) == Format.money(Decimal.new(band["end_value"])), level
          assert Enum.map(pairs(row), &elem(&1, 0)) == ["Share", "Change"]
        end
      end
    end
  end

  describe "the row form's head and its dashes (the S41 closing act, group N)" do
    # A depot with cash, two securities filed into two categories of an
    # own tree and one filed nowhere; a plan putting 40 % on each
    # category, so the plan allocates 80 % and the drift measures against
    # that portion (ADR-0040 §2): the drift's ⓘ then carries the worked
    # figure that says why a drift is not Ist − Soll.
    defp allocation_world do
      today = Clock.today()
      world = base_world(name: "Allokation")
      deposit!(world, "10000", Date.add(today, -200))

      gold = create_security!(name: "Corvid Physical Test ETC", ticker: "CPT")
      kestrel = create_security!(name: "Kestrel Industrial Test NV", ticker: "KIT")
      loose = create_security!(name: "Loose Test Fund", ticker: "LTF")

      buy!(world, gold, quantity: "5", price: "1000", date: Date.add(today, -190))
      buy!(world, kestrel, quantity: "30", price: "100", date: Date.add(today, -190))
      buy!(world, loose, quantity: "2", price: "50", date: Date.add(today, -190))
      put_quotes!(gold, [{Date.add(today, -190), "1000"}, {today, "1100"}])
      put_quotes!(kestrel, [{Date.add(today, -190), "100"}, {today, "90"}])
      put_quotes!(loose, [{Date.add(today, -190), "50"}, {today, "55"}])

      owner = Actor.owner_ui()

      {:ok, tree} =
        Portfolixir.Classifications.create_classification(owner, %{name: "Strategy"})

      {:ok, commodities} =
        Portfolixir.Classifications.create_category(owner, %{
          classification_id: tree.id,
          name: "Commodities"
        })

      {:ok, growth} =
        Portfolixir.Classifications.create_category(owner, %{
          classification_id: tree.id,
          name: "Growth"
        })

      {:ok, _} =
        Portfolixir.Classifications.assign_security(owner, gold.id, tree.id, commodities.id)

      {:ok, _} =
        Portfolixir.Classifications.assign_security(owner, kestrel.id, tree.id, growth.id)

      {:ok, _} =
        Targets.set_targets(owner, world.portfolio.id, tree.id, [
          %{category_id: commodities.id, target_weight: "0.4"},
          %{category_id: growth.id, target_weight: "0.4"}
        ])

      world
    end

    defp allocation_view(conn) do
      allocation_world()
      dashboard!([{"allocation", "row"}])
      {:ok, view, _html} = live(conn, "/")
      ReviewSeedBoard.render_board(view)
      view
    end

    @controls "button, a[href], summary, input, select"

    # Every `data-rows` table's head on the page: those that hold a
    # control are marked `data-controls`, the others not.
    defp heads_marked!(doc) do
      heads = Floki.find(doc, "table[data-rows] > thead")
      assert heads != []

      for head <- heads do
        holds = Floki.find(head, @controls) != []
        marked = Floki.attribute(head, "data-controls") != []

        assert holds == marked,
               "a head #{if holds, do: "with", else: "without"} a control: " <> text(head)
      end
    end

    # User story (the S41 closing act, group N, the correctness lens's
    # finding 1, S2):
    # As the operator who sorts the flat worklist or reads why a drift is
    # not Ist − Soll on a phone,
    # I want the sort controls and the drift's ⓘ there in the row form,
    # and every column's name kept for a screen reader,
    # so that the phone offers what the desk offers.
    #
    # Acceptance criteria:
    # - A `data-rows` table's head that holds a control is marked
    #   `data-controls`; the row form draws it as a strip of its controls
    #   above the rows (app.css, the block „S41 N“), and hides every other
    #   head only from sight, never from assistive technology.
    # - The drift table's head holds the ⓘ with the drift basis' worked
    #   figure; the flat worklist's head its three sort controls.
    # - Where the strip stands, and that every control the desk shows is
    #   shown and visible at 393 px, is the browser walk's
    #   (dashboard_widths.js, sections mode).
    test "a head with a control stays in the row form, every head stays for a screen reader",
         %{conn: conn} do
      view = allocation_view(conn)
      widget = "#dashboard-allocation"
      doc = view |> render() |> Floki.parse_document!()

      assert [_tip] =
               Floki.find(
                 doc,
                 widget <> " table.drift-table[data-rows] > thead[data-controls] summary"
               )

      assert text(Floki.find(doc, widget <> " [data-role='drift-basis-tip']")) != ""
      heads_marked!(doc)

      view |> element(widget <> " [data-role='allocation-mode-flat']") |> render_click()
      doc = view |> render() |> Floki.parse_document!()

      sorts =
        Floki.find(
          doc,
          widget <> " table[data-role='flat-positions'][data-rows] > thead[data-controls] button"
        )

      assert Enum.map(sorts, &hd(Floki.attribute(&1, "data-role"))) ==
               ~w(flat-sort-category flat-sort-value flat-sort-drift)

      heads_marked!(doc)

      # The row form hides a head from sight only: no rule of the block
      # sets a `data-rows` table's head `display: none`.
      css = File.read!("priv/static/app.css")
      [_, block] = String.split(css, "/* --- S41 N begin --- */")
      [block, _] = String.split(block, "/* --- S41 N end --- */")

      refute block =~ ~r/table\[data-rows(="wide")?\] > thead \{\s*display: none;/,
             "the row form drops a table's head with display: none"
    end

    # The pairs and leads of a `data-rows` table: every one that says
    # nothing („“ or a dash alone) is marked `data-none`, and every one
    # marked says nothing.
    defp dashes_marked!(doc, widget) do
      # Two selectors, not `:is(…)`: Floki reads only the last selector
      # of an `:is` list, which left the labelled cells unchecked (the
      # closing act's gate lens).
      cells =
        Floki.find(
          doc,
          widget <>
            " table[data-rows] tbody td[data-label], " <>
            widget <> " table[data-rows] tbody td[data-lead]"
        )

      assert cells != []

      for cell <- cells do
        empty = text(cell) in ["", "—"]
        marked = Floki.attribute(cell, "data-none") != []
        assert empty == marked, "a cell reading #{inspect(text(cell))}, data-none: #{marked}"
      end

      Enum.count(cells, &(Floki.attribute(&1, "data-none") != []))
    end

    # User story (the S41 closing act, group N, the correctness lens's
    # finding 5, S3):
    # As the operator who reads the drift on a phone,
    # I want a row to draw no empty „Soll“ pair and no lone dash,
    # so that a pair always says something, as „Beitrag je Position“'s
    # rows do.
    #
    # Acceptance criteria:
    # - In the drift table, each category expanded, „Nicht zugeordnet“
    #   included, and in the flat worklist, every pair or lead that reads
    #   nothing or a dash alone (a position without its own target, the
    #   unassigned bucket's target and drift, cash's category) is marked
    #   `data-none`, which the row form does not draw; a cell that says
    #   „no target“ to a screen reader is not marked.
    test "an empty pair and a lone dash are marked data-none in the drift table and the worklist",
         %{conn: conn} do
      view = allocation_view(conn)
      widget = "#dashboard-allocation"

      for id <-
            view
            |> render()
            |> Floki.parse_document!()
            |> Floki.attribute(
              widget <> " [data-role='toggle-positions']",
              "phx-value-category-id"
            ) do
        view
        |> element(
          widget <> " button[data-role='toggle-positions'][phx-value-category-id='#{id}']"
        )
        |> render_click()
      end

      doc = view |> render() |> Floki.parse_document!()
      assert Floki.find(doc, widget <> " [data-role='allocation-position']") != []
      assert dashes_marked!(doc, widget) > 0

      view |> element(widget <> " [data-role='allocation-mode-flat']") |> render_click()
      doc = view |> render() |> Floki.parse_document!()
      assert dashes_marked!(doc, widget) > 0
    end
  end
end
