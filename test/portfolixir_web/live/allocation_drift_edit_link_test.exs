defmodule PortfolixirWeb.AllocationDriftEditLinkTest do
  # „Ziele bearbeiten →“ of the widget „Allokation und Drift“ (ADR-0062's
  # amendment of 2026-12-17, point 3) and the plan editor „Soll-Plan“ it
  # opens on the classification's page. That the page brings the editor into
  # the window, clear of the bars, is test/browser/widget_links_arrive_test.
  # Synthetic data only.
  #
  # group: :builtin_classifications -- a test seeds the built-in trees, whose
  # keys are unique (see test/portfolixir/classifications_test.exs).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 3,
      tree!: 1,
      unique: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2]

  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Targets

  # A depot that holds Alpha.
  defp held_world! do
    world = base_world()
    today = Clock.today()
    alpha = create_security!(name: "Alpha Works", ticker: "ALW")
    deposit!(world, "2000", Date.add(today, -40))
    buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -30))
    put_quote!(alpha, today, "100")
    Map.put(world, :alpha, alpha)
  end

  # The same with Alpha in the one category of the operator's own tree.
  defp tree_world! do
    world = held_world!()
    tree = tree!("Steering")
    core = category!(tree, "Core")
    assign!(world.alpha, core)
    Map.merge(world, %{tree: tree, core: core})
  end

  # Where the widget's link leads, on a dashboard that holds it with
  # `settings`.
  defp edit_href(conn, settings) do
    dashboard =
      dashboard!(unique("Drift"), [item("allocation_drift", "L", 1, 1, settings)])

    conn
    |> open("/dashboards/#{dashboard.id}")
    |> attribute("#dashboard-allocation-drift [data-role='allocation-edit-targets']", "href")
  end

  # The plans of `tree`, those of Everything and those of `view`.
  defp plans(world, tree, view \\ nil) do
    for scope <- [nil, view && view.id],
        do: Targets.list_plans(world.portfolio.id, classification_id: tree.id, view: scope)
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
  #   (`#soll-editor`) for that view, asks the browser to bring its heading
  #   into the window and focus it (the layout's `phx:focus-into-view`),
  #   and writes nothing.
  # - With no plan yet the link leads to the same place, where the first
  #   plan is made.
  # - Any other `form` value opens the classification's page as it is.
  test "„Ziele bearbeiten →“ opens the plan editor for the widget's tree and view",
       %{conn: conn} do
    w = tree_world!()
    view = view!("Alles drin", :all)
    put_targets!(w, [{w.core, "0.6"}], view: view.id)
    plans = plans(w, w.tree, view)

    for {row, settings, scope, name, holds} <- [
          {"a view with a plan", %{"view_id" => view.id}, view.id, view.name,
           "input[value='60']"},
          {"Everything, with no plan yet", %{}, "total", "Everything",
           "[data-role='soll-empty'] button[phx-click='create_soll_plan']"}
        ] do
      href = edit_href(conn, settings)
      assert href == "/classifications/#{w.tree.id}?view=#{scope}&form=plan", row

      page = open(conn, href)
      assert has_element?(page, "#soll-editor #soll-editor-heading[tabindex='-1']"), row
      assert text(page, "[data-role='soll-editor-scope']") == "for view #{name}", row
      assert has_element?(page, "#soll-editor #{holds}"), row
      assert_push_event(page, "focus-into-view", %{id: "soll-editor-heading"})
      assert plans(w, w.tree, view) == plans, row
    end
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
  # - That page holds no editor; it asks the browser to bring the note that
  #   names the API and the agent (`#builtin-plan-note`, focusable by
  #   script) into the window and focus it, and writes nothing.
  test "on a built-in tree it arrives at the note that says how its plan is written",
       %{conn: conn} do
    w = held_world!()

    # The built-in trees, as the boot seeds them, and none of the operator's.
    Classifications.ensure_builtins()
    trees = Classifications.list_classifications()
    assert trees != [] and Enum.all?(trees, & &1.built_in)
    tree = Enum.find(trees, &(&1.key == "asset_class"))

    href = edit_href(conn, %{})
    assert href == "/classifications/#{tree.id}?view=total&form=plan"

    page = open(conn, href)
    refute has_element?(page, "#soll-editor")

    assert has_element?(
             page,
             "#builtin-plan-note[tabindex='-1'][data-role='builtin-plan-note']",
             "over the API or by the agent"
           )

    assert_push_event(page, "focus-into-view", %{id: "builtin-plan-note"})
    assert plans(w, tree) == [[], []]
  end

  test "an unknown form opens the classification's page as it is", %{conn: conn} do
    w = tree_world!()
    page = open(conn, "/classifications/#{w.tree.id}?view=total")
    address = &"/classifications/#{w.tree.id}?#{URI.encode_query(view: "total", form: &1)}"

    for form <- ["Plan", "plan ", "", "new", "plan;new"] do
      render_patch(page, address.(form))
      assert has_element?(page, "#soll-editor"), form
      # What a patch pushes has arrived when its markup is back: no wait.
      refute_push_event(page, "focus-into-view", %{id: _id}, 0)
    end

    render_patch(page, address.("plan"))
    assert_push_event(page, "focus-into-view", %{id: "soll-editor-heading"}, 0)
  end
end
