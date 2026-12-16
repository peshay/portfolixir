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

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios.PolicyRules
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

  defp doc(conn, path \\ "/") do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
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
end
