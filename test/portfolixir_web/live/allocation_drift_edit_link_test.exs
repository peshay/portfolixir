defmodule PortfolixirWeb.AllocationDriftEditLinkTest do
  # Sprint 42 L2 (ADR-0062's amendment of 2026-12-17, point 3; board
  # ux-design-2026-12-17-sprint42/01 ② A; the line „„Ziele bearbeiten →“
  # leads to a tab without the target form“ of the polish list #1358):
  # „Ziele bearbeiten →“ of „Allokation und Drift“ leads to the plan's
  # editor „Soll-Plan“ on the classification's page, for the tree and the
  # view the widget measures, where until now it led to Wealth's tab
  # „Allokation & Ziele“, which holds no target form. Synthetic data only.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios.Targets

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  # A depot with Alpha in the tree's one category, and a view.
  defp world! do
    world = base_world()
    today = Clock.today()
    alpha = create_security!(name: "Alpha Works", ticker: "ALW")
    deposit!(world, "2000", Date.add(today, -40))
    buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -30))
    put_quotes!(alpha, [{today, "100"}])
    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Steering"})

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Core"
      })

    {:ok, _} = Classifications.assign_security(Actor.owner_ui(), alpha.id, tree.id, core.id)
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Alles drin", include_all: true})
    Map.merge(world, %{tree: tree, core: core, view: view})
  end

  defp dashboard!(settings) do
    item = %{"kind" => "allocation_drift", "size" => "L", "col" => 1, "row" => 1}
    item = if settings == %{}, do: item, else: Map.put(item, "settings", settings)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Drift", "layout" => [item]})

    dashboard
  end

  defp edit_href(conn, dashboard) do
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)

    [href] =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("#dashboard-allocation-drift [data-role='allocation-edit-targets']")
      |> Floki.attribute("href")

    href
  end

  # User story:
  # As the operator reading „Allokation und Drift“ on a dashboard,
  # I want „Ziele bearbeiten →“ to open the plan editor for the tree and
  # the view the widget measures, its heading in the window,
  # so that I change the targets the drift is measured against, not land
  # on a tab that shows the same drift again and holds no form.
  #
  # Acceptance criteria:
  # - The link's address is the classification's page for the widget's
  #   tree, in the widget's view (`?view=<id>`, `total` for Everything),
  #   naming the editor (`form=plan`), where until Sprint 42 it was
  #   `/portfolio?tab=allocation`.
  # - That page at that address holds the editor „Soll-Plan“
  #   (`#soll-editor`) for that view, brings its heading into the window
  #   below the sticky top bar and focuses it (the layout's
  #   `phx:focus-into-view` on `#soll-editor-heading`, which carries the
  #   top bar's `scroll-margin-top`), and writes nothing.
  # - With no plan yet the link leads to the same place, where the first
  #   plan is made.
  # - Any other `form` value opens the classification's page as it is.
  test "„Ziele bearbeiten →“ opens the plan editor for the widget's tree and view",
       %{conn: conn} do
    w = world!()

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        w.portfolio.id,
        w.tree.id,
        [%{"category_id" => w.core.id, "target_weight" => "0.6"}],
        view: w.view.id
      )

    href = edit_href(conn, dashboard!(%{"view_id" => w.view.id}))

    assert href == "/classifications/#{w.tree.id}?view=#{w.view.id}&form=plan"

    plans = Targets.list_plans(w.portfolio.id, classification_id: w.tree.id, view: w.view.id)
    {:ok, page, _html} = live(conn, href)
    render_async(page)

    assert has_element?(page, "#soll-editor #soll-editor-heading[tabindex='-1']")

    assert text(
             page
             |> render()
             |> Floki.parse_document!()
             |> Floki.find("[data-role='soll-editor-scope']")
           ) =~
             "Alles drin"

    assert has_element?(page, "#soll-editor input[value='60']")
    assert_push_event(page, "focus-into-view", %{id: "soll-editor-heading"})

    assert Targets.list_plans(w.portfolio.id, classification_id: w.tree.id, view: w.view.id) ==
             plans

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\n#soll-editor-heading,\n[^{]*\{\n  scroll-margin-top: calc\(var\(--topbar-height\)/
  end

  test "with no plan yet it leads to the same editor, where the first is made", %{conn: conn} do
    w = world!()

    href = edit_href(conn, dashboard!(%{}))
    assert href == "/classifications/#{w.tree.id}?view=total&form=plan"

    {:ok, page, _html} = live(conn, href)
    render_async(page)

    assert has_element?(page, "#soll-editor #soll-editor-heading")

    assert has_element?(
             page,
             "#soll-editor [data-role='soll-empty'] button[phx-click='create_soll_plan']"
           )

    assert_push_event(page, "focus-into-view", %{id: "soll-editor-heading"})
    assert Targets.list_plans(w.portfolio.id, classification_id: w.tree.id) == []
  end

  # User story (Sprint 42 closing act, lens 2 F5):
  # As the operator whose drift is measured on a built-in tree, having
  # made no tree of my own,
  # I want „Ziele bearbeiten →“ to arrive where the page says how a plan on
  # that tree is written,
  # so that I do not land on a page with no editor and nothing in view
  # that tells me why.
  #
  # Acceptance criteria:
  # - With built-in trees only, the link leads to the built-in tree the
  #   widget measures (`asset_class`), in its view, with `form=plan`.
  # - That page holds no editor; it brings the note that names the API and
  #   the agent (`#builtin-plan-note`, focusable by script) into the window
  #   below the top bar and focuses it, and writes nothing.
  test "on a built-in tree it arrives at the note that says how its plan is written",
       %{conn: conn} do
    world = base_world()
    today = Clock.today()
    alpha = create_security!(name: "Alpha Works", ticker: "ALW")
    deposit!(world, "2000", Date.add(today, -40))
    buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -30))
    put_quotes!(alpha, [{today, "100"}])

    # The built-in trees, as the boot seeds them, and none of the operator's.
    Classifications.ensure_builtins()
    trees = Classifications.list_classifications()
    assert trees != [] and Enum.all?(trees, & &1.built_in)
    tree = Enum.find(Classifications.list_classifications(), &(&1.key == "asset_class"))

    href = edit_href(conn, dashboard!(%{}))
    assert href == "/classifications/#{tree.id}?view=total&form=plan"

    {:ok, page, _html} = live(conn, href)
    render_async(page)

    refute has_element?(page, "#soll-editor")

    assert has_element?(
             page,
             "#builtin-plan-note[tabindex='-1'][data-role='builtin-plan-note']",
             "over the API or by the agent"
           )

    assert_push_event(page, "focus-into-view", %{id: "builtin-plan-note"})
    assert Targets.list_plans(world.portfolio.id, classification_id: tree.id) == []

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/
#builtin-plan-note[,\s][^{]*\{\n  scroll-margin-top: calc\(var\(--topbar-height\)/

    # The focused note's ring keeps clear of its text and of the warning
    # under it (the S42 closing act, lens 4 F3: it hugged the text and
    # touched the warning).
    [_, note] = Regex.run(~r/\n#builtin-plan-note \{([^}]*)\}/, css)
    assert note =~ "padding: var(--space-1) var(--space-2);"
    assert note =~ "margin-block-end: var(--space-2);"
  end

  test "an unknown form opens the classification's page as it is", %{conn: conn} do
    w = world!()

    for form <- ["Plan", "plan ", "", "new", "plan;new"] do
      {:ok, page, _html} =
        live(
          conn,
          "/classifications/#{w.tree.id}?" <> URI.encode_query(view: "total", form: form)
        )

      render_async(page)
      assert has_element?(page, "#soll-editor"), form
      refute_push_event(page, "focus-into-view", %{id: _id})
    end
  end
end
