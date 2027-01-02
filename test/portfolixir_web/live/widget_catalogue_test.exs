defmodule PortfolixirWeb.WidgetCatalogueTest do
  # „Alle Widgets“ (`/widgets`; ADR-0062 §1, §2, and its third amendment of
  # 2027-01-01, point 4; Sprint 31 D7, Sprint 46 V6): every registered kind by
  # topic with the sign of its form, its sentence and its sizes. A press opens
  # the dialog of the edit mode (widget_add_dialog_test.exs), in which the
  # widget is seen; „Hinzufügen“ there asks for the dashboard and puts it at
  # the first free place through the journaled replace with the lock_version
  # read.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable`); every module that creates one
  # joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures, only: [holding_world!: 0, view_over!: 2]
  import PortfolixirWeb.DashboardEditHelpers, only: [press: 2, stored: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Journal
  alias Portfolixir.Settings
  alias PortfolixirWeb.Dashboard.PreviewLive

  defp journal, do: Journal.list_entries(resource_type: "dashboard", order: :asc)

  defp card(view, kind),
    do: element(view, "[data-role='widget-card'][data-widget-kind='#{kind}']")

  # The widget looked at from its card, and „Add“ pressed: the page asks for
  # the dashboard.
  defp asking(conn, kind) do
    view = open(conn, "/widgets")
    view |> card(kind) |> render_click()
    press(view, "add-widget")
    view
  end

  defp add_to(view, dashboard),
    do: view |> element("[data-role='add-to'][phx-value-id='#{dashboard.id}']") |> render_click()

  defp listed(view) do
    view
    |> document()
    |> Floki.find("[data-role='widget-card']")
    |> Enum.flat_map(&Floki.attribute(&1, "data-widget-kind"))
  end

  # User story:
  # As the operator looking for what a dashboard can show,
  # I want every widget the app has on one page, by topic, with what it shows
  # and the sizes it takes,
  # so that I find the one that answers my question without knowing its name.
  #
  # Acceptance criteria:
  # - The page answers at /widgets, titled „Alle Widgets“ in German.
  # - The kinds listed are the registry's, none more, none fewer, each under
  #   its topic, in the registry's order.
  # - Each has the sign of its form, its title, its sentence and its sizes in
  #   the registry's order.
  # - Every one can be added: the page promises nothing that is not built.
  test "the page lists the registry's kinds by topic, each with what it shows", %{conn: conn} do
    assert conn |> german() |> open("/widgets") |> text("#app-topbar-title") == "Alle Widgets"

    view = open(conn, "/widgets")

    groups =
      view
      |> document()
      |> Floki.find("[data-role='widget-group']")
      |> Floki.attribute("data-group")

    assert groups == Widgets.groups()

    assert listed(view) ==
             for(group <- groups, kind <- Widgets.kinds(), kind.group == group, do: kind.key)

    for kind <- Widgets.kinds() do
      card = node!(view, "[data-group='#{kind.group}'] button[data-widget-kind='#{kind.key}']")
      assert text(card) =~ "#{Widgets.title(kind.key)} #{Widgets.description(kind.key)}"
      assert attribute(card, "svg", "data-form") == kind.form

      assert texts(card, "[data-role='widget-size']") ==
               Enum.map(kind.sizes, &(%{"full" => "Full", "row" => "Row"}[&1] || &1))
    end

    assert Floki.find(document(view), ".widget-card:not(button)") == []
  end

  # User story:
  # As the operator who knows the widget's name, or what it is about,
  # I want to type it and see only the matching widgets,
  # so that I do not read the whole catalogue for one.
  #
  # Acceptance criteria:
  # - „Suchen …“ keeps the kinds whose title or sentence holds the text,
  #   ignoring case; a topic with none left is not shown, and where none is
  #   left at all the page says so.
  test "the search keeps the matching widgets", %{conn: conn} do
    view = open(conn, "/widgets")
    search = fn text -> view |> form("#widget-search", %{"q" => text}) |> render_change() end

    search.("CYCLE")
    assert "bitcoin_cycle" in listed(view)
    refute has_element?(view, "[data-group='overview']")

    # No title holds it; „Total value“ says it.
    search.("whole wealth in one")
    assert listed(view) == ["total_value"]

    search.("no such widget")
    assert listed(view) == []
    assert has_element?(view, "[data-role='widget-search-none']")

    search.("")
    assert length(listed(view)) == length(Widgets.keys())
  end

  # User story (ADR-0062, third amendment of 2027-01-01, point 4):
  # As the operator browsing what a dashboard can show,
  # I want to see a widget with my own figures here too,
  # so that I need not open a dashboard's edit mode to know what it is.
  #
  # Acceptance criteria:
  # - A press on a widget opens the dialog of the edit mode on it, in the size
  #   it opens in, with the whole choice beside it.
  # - It reads what a dashboard without a view of its own reads: the default
  #   view, over the default period.
  # - Another widget is looked at without closing the dialog; closed, nothing
  #   is stored.
  # - An event that names no widget opens nothing.
  test "a widget is looked at from its card, in the default view", %{conn: conn} do
    world = holding_world!()
    scope = view_over!([world.depot], [world.cash])
    assert :ok = Settings.set_default_view(Actor.owner_ui(), scope.id)
    view = open(conn, "/widgets")

    for event <- ~w(look add_look), do: render_click(view, event, %{"kind" => "nonsense"})
    refute has_element?(view, "#widget-add")

    view |> card("total_value") |> render_click()
    assert text(view, "#widget-add #widget-add-look-title") == Widgets.title("total_value")
    assert length(Floki.find(document(view), "[data-role='add-kind']")) == length(Widgets.keys())

    seen =
      find_live_child(
        view,
        PreviewLive.dom_id("total_value", Widgets.default_size("total_value"))
      )

    settle(seen)
    assert text(seen, "[data-role='widget-scope']") == "View #{scope.name}"

    view |> element("#widget-add-kind-snapshots") |> render_click()
    assert text(view, "#widget-add-look-title") == Widgets.title("snapshots")
    settle(hd(live_children(view)))

    press(view, "add-close")
    refute has_element?(view, "#widget-add")
    assert live_children(view) == []
    assert journal() == []
  end

  # User story:
  # As the operator who found a widget in the catalogue,
  # I want „Hinzufügen“ to ask which dashboard and put it there where it
  # fits, in the size I looked at,
  # so that I add it without rearranging anything by hand.
  #
  # Acceptance criteria:
  # - „Hinzufügen“ lists the stored dashboards in the menu's order, by name;
  #   ‹ leads back to the widget.
  # - Choosing one adds the kind in the size looked at, at the first free place
  #   of that dashboard's grid, as one journaled update under the UI's
  #   actor; lock_version rises by one; the other dashboard is untouched.
  # - The dialog says where it went and links the dashboard; the widget is
  #   looked at again, so another can be added next.
  # - A kind that begins with settings of its own is added with them.
  test "„Add“ asks for the dashboard and adds at its first free place, journaled", %{conn: conn} do
    first = dashboard!("Short run", [item("total_value", "S", 1, 1), item("due", "S", 4, 1)])
    second = dashboard!("Long run", [])
    before = length(journal())

    view = open(conn, "/widgets")
    view |> card("movers") |> render_click()
    view |> element("[data-role='add-size'][data-size='M']") |> render_click()
    press(view, "add-widget")

    assert text(view, "#widget-add-look-title") == "Add #{Widgets.title("movers")}"
    assert texts(view, "#widget-add [data-role='add-to']") == ["Short run", "Long run"]
    assert live_children(view) == []

    press(view, "add-back")
    assert text(view, "#widget-add-look-title") == Widgets.title("movers")
    assert has_element?(view, "[data-role='add-size'][data-size='M'][aria-pressed='true']")
    press(view, "add-widget")
    add_to(view, first)

    assert stored(first).lock_version == first.lock_version + 1
    assert %{"kind" => "movers", "size" => "M"} = added = List.last(stored(first).layout)
    assert {added["col"], added["row"]} == {7, 1}
    assert stored(second).layout == []

    assert [%{operation: :update, actor_type: :owner_ui} = entry] = Enum.drop(journal(), before)
    assert entry.resource_id == to_string(first.id)

    assert text(view, "#widget-add-status[role='status']") =~
             "#{Widgets.title("movers")} was added to Short run"

    assert has_element?(view, "#widget-add a[href='/dashboards/#{first.id}']", "Open it")
    refute has_element?(view, "[data-role='add-undo']")

    view |> element("#widget-add-kind-due") |> render_click()
    press(view, "add-widget")
    add_to(view, second)

    assert [%{"kind" => "due", "col" => 1, "row" => 1, "settings" => none}] =
             stored(second).layout

    assert none == %{}

    view |> element("#widget-add-kind-crash_chart") |> render_click()
    press(view, "add-widget")
    add_to(view, second)

    assert %{"size" => "row", "settings" => %{"period" => "max"}} =
             List.last(stored(second).layout)
  end

  # User story:
  # As the operator adding a widget while my agent rearranged the same
  # dashboard, or deleted it,
  # I want the add refused rather than written over the agent's change,
  # so that neither write is lost unseen.
  #
  # Acceptance criteria:
  # - A dashboard changed since the dialog read it: nothing is added, nothing
  #   more is journaled, the dialog says so and lists the dashboards as now
  #   stored; choosing again adds it.
  # - One deleted meanwhile is said gone by its name and no longer offered.
  test "a dashboard changed or deleted since the dialog read it is not written over", %{
    conn: conn
  } do
    board = dashboard!("Short run", [item("total_value", "S", 1, 1)])
    gone = dashboard!("Dropped", [])
    view = asking(conn, "due")
    agent = Actor.api_token_rw("agent")

    {:ok, changed} =
      Dashboards.replace_dashboard(agent, board.id, %{
        "name" => "Short run",
        "layout" => [item("total_value", "S", 1, 1), item("off_target", "S", 4, 1)],
        "lock_version" => board.lock_version
      })

    {:ok, _deleted} = Dashboards.delete_dashboard(agent, gone.id)
    before = length(journal())

    add_to(view, gone)
    assert text(view, "[data-role='widget-add-stale']") =~ "Dropped no longer exists"
    assert texts(view, "[data-role='add-to']") == ["Short run"]

    view = asking(conn, "due")

    {:ok, changed} =
      Dashboards.update_dashboard(agent, board.id, %{
        "name" => "Renamed",
        "lock_version" => changed.lock_version
      })

    add_to(view, board)
    assert stored(board) == changed
    assert length(journal()) == before + 1
    assert text(view, "[data-role='widget-add-stale']") =~ "Short run was changed elsewhere"
    assert texts(view, "[data-role='add-to']") == ["Renamed"]

    add_to(view, board)
    assert stored(board).lock_version == changed.lock_version + 1
    assert %{"kind" => "due", "col" => 7} = List.last(stored(board).layout)
  end

  # User story:
  # As the operator adding a widget to a dashboard that is full,
  # I want to be told so,
  # so that the widget is never dropped or stacked unseen.
  #
  # Acceptance criteria:
  # - A dashboard of 40 widgets says so in the dialog; nothing is written or
  #   journaled, and another dashboard can be chosen.
  test "a full dashboard is refused in the dialog", %{conn: conn} do
    board = dashboard!("Full", for(row <- 1..40, do: item("due", "S", 1, 2 * row - 1)))
    before = length(journal())
    view = asking(conn, "due")
    add_to(view, board)

    assert text(view, "#widget-add [data-role='widget-add-refused']") =~ "Full already holds 40"
    assert texts(view, "[data-role='add-to']") == ["Full"]
    assert stored(board).lock_version == board.lock_version
    assert length(journal()) == before
  end

  # User story:
  # As the operator on a fresh instance, where no dashboard is stored,
  # I want „Hinzufügen“ to offer to make one,
  # so that the catalogue is never a dead end.
  #
  # Acceptance criteria:
  # - The dialog says no dashboard is stored yet, offers to copy
  #   „Überblick“ with this widget and links „Neues Dashboard“.
  # - Opening the dialog writes nothing.
  # - The copy is one journaled create: the template's layout with the
  #   widget at its first free place, in the size looked at, under the
  #   template's title; the page opens it.
  test "on a fresh instance the choice offers to create a dashboard", %{conn: conn} do
    view = conn |> german() |> asking("movers")
    size = Widgets.default_size("movers")

    assert text(view, "[data-role='widget-add-none']") =~ "Noch kein Dashboard"
    assert text(view, "#widget-add a[href='/dashboards/new']") == "Neues Dashboard"
    assert {Dashboards.list_dashboards(), journal()} == {[], []}

    press(view, "add-to-template")

    assert [created] = Dashboards.list_dashboards()
    {:ok, template} = Templates.fetch("overview")
    assert created.name == "Überblick"
    # Every row of the template is full down to row 18 (Sprint 34 C5), so
    # the first free place is below it.
    assert created.layout == template.layout ++ [item("movers", size, 1, 19)]
    assert [%{operation: :create}] = journal()
    assert_redirect(view, "/dashboards/#{created.id}")
  end
end
