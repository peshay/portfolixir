defmodule PortfolixirWeb.DashboardTaxWidgetsTest do
  # Sprint 42 Lane T (ADR-0062's amendment of 2026-12-13, point 2, and of
  # 2026-12-17, point 3; board ux-design-2026-12-13-sprint41/03 and board
  # ux-design-2026-12-17-sprint42/01 ③): the sections of the tab „Steuern“
  # as section widgets in a new catalogue group „Steuern“. The tax subject
  # and the tax year are each widget's own switches in its head, not
  # stored, opening where the page opens. Each widget's module draws its
  # section on the page and on a dashboard, so one code path draws both,
  # and every figure it draws is compared with its route's for the same
  # subject and year. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Tax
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
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Steuern", "layout" => layout})

    dashboard
  end

  defp open(conn, path) do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
    view
  end

  defp doc(view), do: view |> render() |> Floki.parse_document!()

  defp statement!(attrs) do
    defaults = %{
      holder: "Owner",
      taxable_income: Decimal.new("0"),
      allowance_granted: Decimal.new("0"),
      allowance_used: Decimal.new("0"),
      capital_gains_tax_withheld: Decimal.new("0"),
      solidarity_surcharge_withheld: Decimal.new("0")
    }

    {:ok, snapshot} =
      Tax.create_snapshot(Actor.owner_ui(), Map.merge(defaults, attrs), today: Clock.today())

    snapshot
  end

  # A booking, so the dashboard reads its widgets (it reads none without
  # one), and statements of the taxpayer „Owner“ in two tax years: the
  # year the page opens on (last year) at two banks, the year before at
  # one; and a second taxpayer with a statement in last year. Every figure
  # differs between the years. Each statement is older than the age
  # threshold, so the budget is stale.
  defp world do
    today = Clock.today()
    world = base_world(name: "Steuern")
    deposit!(world, "1000", Date.add(today, -300))
    last = today.year - 1
    before = today.year - 2

    statement!(%{
      institution: "Musterbank",
      tax_year: last,
      as_of: Date.add(today, -200),
      taxable_income: Decimal.new("4200.00"),
      allowance_granted: Decimal.new("1000.00"),
      allowance_used: Decimal.new("640.00"),
      loss_pot_equities: Decimal.new("2500.00"),
      loss_pot_other: Decimal.new("300.00"),
      capital_gains_tax_withheld: Decimal.new("800.00"),
      solidarity_surcharge_withheld: Decimal.new("44.00")
    })

    statement!(%{
      institution: "Beispielbank",
      tax_year: last,
      as_of: Date.add(today, -150),
      taxable_income: Decimal.new("380.00"),
      capital_gains_tax_withheld: Decimal.new("95.00"),
      solidarity_surcharge_withheld: Decimal.new("5.22")
    })

    statement!(%{
      institution: "Musterbank",
      tax_year: before,
      as_of: Date.add(today, -500),
      taxable_income: Decimal.new("1500.00"),
      allowance_granted: Decimal.new("801.00"),
      allowance_used: Decimal.new("120.50"),
      loss_pot_equities: Decimal.new("310.25"),
      capital_gains_tax_withheld: Decimal.new("150.00"),
      solidarity_surcharge_withheld: Decimal.new("8.25")
    })

    statement!(%{
      institution: "Musterbank",
      holder: "Second holder",
      tax_year: last,
      as_of: Date.add(today, -180),
      taxable_income: Decimal.new("90.00"),
      allowance_granted: Decimal.new("200.00"),
      allowance_used: Decimal.new("90.00")
    })

    %{last: last, before: before}
  end

  defp budget(holder, year),
    do: api("/api/v1/tax/trim_budget?" <> URI.encode_query(holder: holder, tax_year: year))

  defp money(value), do: value |> Decimal.new() |> Format.money()

  # What the widget's body prints, read the way an operator reads it.
  defp printed(doc, root) do
    body = Floki.find(doc, root <> " [data-role='tax-budget-body']")

    %{
      value: body |> Floki.find("[data-role='budget-value']") |> text(),
      basis: body |> Floki.find("[data-role='budget-basis']") |> text(),
      figures:
        for {_tag, attrs, _children} = node <- Floki.find(body, "[data-figure]"), into: %{} do
          {:proplists.get_value("data-figure", attrs), node |> Floki.find("dd") |> text()}
        end,
      stale: Floki.find(body, "[data-role='budget-stale']")
    }
  end

  # Every figure the route answers is the one printed, for its subject
  # and year: the budget, its terms and the ceiling, the allowance used
  # of granted and the as-of date on the basis line, the institutions.
  defp assert_route_figures(printed, route) do
    assert printed.value =~ money(route["tax_free_trim_budget"])
    assert printed.figures["loss_pot_equities"] == money(route["loss_pot_equities"])
    assert printed.figures["allowance_remaining"] == money(route["allowance_remaining"])
    assert printed.figures["tax_free_trim_budget"] == money(route["tax_free_trim_budget"])

    if route["allowance_ceiling"],
      do: assert(printed.figures["allowance_ceiling"] == money(route["allowance_ceiling"])),
      else: refute(Map.has_key?(printed.figures, "allowance_ceiling"))

    case route["as_of"] do
      nil ->
        assert printed.basis == "No statement recorded for this year."
        assert route["institutions"] == []
        assert printed.stale == []

      as_of ->
        assert printed.basis =~ money(route["allowance_used"])
        assert printed.basis =~ money(route["allowance_granted"])
        assert printed.basis =~ Format.date(Date.from_iso8601!(as_of))
        for institution <- route["institutions"], do: assert(printed.basis =~ institution)
        assert printed.stale != [] == route["staleness"]["warning"]
    end
  end

  defp active(doc, root, role),
    do: doc |> Floki.find(root <> " [data-role='#{role}'] .is-active") |> text()

  describe "the registry" do
    # User story:
    # As the operator, or the agent I run, composing a dashboard,
    # I want the budget section of „Steuern“ registered as a kind in a
    # group of its own,
    # so that a layout can name it and the catalogue lists the read it
    # draws.
    #
    # Acceptance criteria:
    # - `tax_budget` („Steuerfreier Verkaufsspielraum“) is registered in
    #   the group `tax` („Steuern“), in the size „Zeile“ alone, drawing
    #   GET /api/v1/tax/trim_budget over `Tax.holder_summary/2`; it takes
    #   no period and no view.
    # - GET /api/v1/widgets names it and the group.
    test "names the budget with its size, group and route" do
      assert {:ok, kind} = Widgets.fetch("tax_budget")
      assert kind.sizes == ~w(row)
      assert kind.group == "tax"
      assert kind.period == :none
      assert kind.scope == :none
      assert kind.source.routes == ["GET /api/v1/tax/trim_budget"]
      assert kind.source.function == {Portfolixir.Tax, :holder_summary, 2}
      assert "tax" in Widgets.groups()

      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        assert Widgets.title("tax_budget") == "Steuerfreier Verkaufsspielraum"
        assert Widgets.group_title("tax") == "Steuern"
      end)

      catalogue = api("/api/v1/widgets")

      assert Enum.any?(
               catalogue["widgets"],
               &(&1["key"] == "tax_budget" and &1["group"] == "tax")
             )

      assert %{"key" => "tax", "title" => "Taxes"} in catalogue["groups"]
    end
  end

  describe "Steuerfreier Verkaufsspielraum" do
    # User story:
    # As the operator who keeps the tab „Steuern“ as a dashboard,
    # I want the tax-free sale headroom as a widget with its own switches
    # for the taxpayer and the tax year,
    # so that the budget stands on my dashboard as the page shows it, for
    # the year a bank's statement covers, each figure the API's.
    #
    # Acceptance criteria:
    # - The widget opens on the taxpayer and the year the page opens on.
    # - Every figure it prints equals GET /api/v1/tax/trim_budget's for
    #   the same taxpayer and year (ADR-0062 §1's per-kind figure test).
    # - A switch to another year, or to another taxpayer, changes the
    #   figures to the route's for it; nothing is stored.
    # - Its foot names the year and the taxpayer and says that no view
    #   applies, and carries no link; the stale warning's „Neue
    #   Abrechnung erfassen →“ leads to the page's statement form for that
    #   taxpayer and year.
    test "prints the route's figures for the subject and year the page opens on", %{conn: conn} do
      %{last: last} = world()
      %{id: id} = dashboard!([{"tax_budget", "row"}])

      page = conn |> open("/tax") |> doc()
      holder = active(page, "#tax-budget", "tax-holders")
      assert holder == "Owner"
      assert active(page, "#tax-budget", "tax-years") == Integer.to_string(last)

      doc = conn |> open("/dashboards/#{id}") |> doc()
      root = "#dashboard-tax-budget"
      assert active(doc, root, "tax-holders") == holder
      assert active(doc, root, "tax-years") == Integer.to_string(last)

      route = budget(holder, last)
      assert route["institutions"] |> Enum.sort() == ["Beispielbank", "Musterbank"]
      assert_route_figures(printed(doc, root), route)
      # The page draws its section with the widget's body: the same figures.
      assert_route_figures(printed(page, "#tax-budget"), route)

      foot = doc |> Floki.find(root <> " [data-role='widget-foot']")

      assert text(Floki.find(foot, "[data-role='widget-scope']")) ==
               "Tax year #{last} · Owner · whatever the view"

      assert Floki.find(foot, "a") == []
      assert Floki.find(doc, root <> " [data-role='widget-period']") == []

      [href] =
        doc
        |> Floki.find(root <> " [data-role='budget-stale'] a")
        |> Floki.attribute("href")

      assert href == "/tax?" <> URI.encode_query(form: "statement", holder: "Owner", year: last)
    end

    test "a switch to another year or taxpayer prints the route's figures for it", %{conn: conn} do
      %{last: last, before: before} = world()
      %{id: id} = dashboard!([{"tax_budget", "row"}])
      view = open(conn, "/dashboards/#{id}")
      root = "#dashboard-tax-budget"

      view
      |> element(root <> " [data-role='tax-years'] button[phx-value-year='#{before}']")
      |> render_click()

      render_async(view)
      doc = doc(view)
      assert active(doc, root, "tax-years") == Integer.to_string(before)
      route = budget("Owner", before)
      assert route["tax_free_trim_budget"] != budget("Owner", last)["tax_free_trim_budget"]
      assert_route_figures(printed(doc, root), route)

      assert text(Floki.find(doc, root <> " [data-role='widget-scope']")) =~
               "Tax year #{before} · Owner"

      view
      |> element(root <> " [data-role='tax-holders'] button[phx-value-holder='Second holder']")
      |> render_click()

      render_async(view)
      doc = doc(view)
      assert active(doc, root, "tax-holders") == "Second holder"
      # The second taxpayer has no statement in that year: none is printed.
      assert_route_figures(printed(doc, root), budget("Second holder", before))

      view
      |> element(root <> " [data-role='tax-years'] button[phx-value-year='#{last}']")
      |> render_click()

      render_async(view)
      doc = doc(view)
      assert active(doc, root, "tax-holders") == "Second holder"
      assert_route_figures(printed(doc, root), budget("Second holder", last))
      assert printed(doc, root).basis =~ "Musterbank"

      # Nothing is stored: the dashboard reopens where the page opens.
      doc = conn |> open("/dashboards/#{id}") |> doc()
      assert active(doc, root, "tax-years") == Integer.to_string(last)
      assert active(doc, root, "tax-holders") == "Owner"
    end

    test "two items of the kind keep their own switches", %{conn: conn} do
      %{last: last, before: before} = world()
      %{id: id} = dashboard!([{"tax_budget", "row"}, {"tax_budget", "row"}])
      view = open(conn, "/dashboards/#{id}")

      view
      |> element(
        "#dashboard-tax-budget-2 [data-role='tax-years'] button[phx-value-year='#{before}']"
      )
      |> render_click()

      render_async(view)
      doc = doc(view)

      assert active(doc, "#dashboard-tax-budget", "tax-years") == Integer.to_string(last)
      assert active(doc, "#dashboard-tax-budget-2", "tax-years") == Integer.to_string(before)
      assert_route_figures(printed(doc, "#dashboard-tax-budget"), budget("Owner", last))
      assert_route_figures(printed(doc, "#dashboard-tax-budget-2"), budget("Owner", before))
    end
  end
end
