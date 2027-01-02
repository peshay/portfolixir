defmodule PortfolixirWeb.WidgetAddDialogTest do
  # „Widget hinzufügen“, the dialog of the edit mode in which a widget is seen
  # before it is added (`PortfolixirWeb.Dashboard.AddDialog`; ADR-0062's third
  # amendment of 2027-01-01, points 4 and 5; Sprint 46 V4; board
  # ux-design-2027-01-01-sprint46/02). What a preview draws and that it writes
  # nothing is dashboard_preview_test.exs; the same dialog on „Alle Widgets“ is
  # widget_catalogue_test.exs; the two steps of a narrow window, the arrow
  # keys, the focus and the stage run in test/browser/widget_preview_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, dashboard!: 3, item: 4]
  import Portfolixir.WorldFixtures, only: [holding_world!: 0, view_over!: 2]
  import PortfolixirWeb.DashboardEditHelpers, only: [journal_count: 0, press: 2, stored: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.Edit
  alias PortfolixirWeb.Dashboard.PreviewLive

  setup do
    %{world: holding_world!()}
  end

  defp editing(conn, dashboard, query) do
    view = open(conn, "/dashboards/#{dashboard.id}#{query}")
    press(view, "edit-start")
    view
  end

  defp adding(conn, dashboard, query \\ "") do
    view = editing(conn, dashboard, query)
    press(view, "add-open")
    view
  end

  defp look(view, kind), do: view |> element("#widget-add-kind-#{kind}") |> render_click()

  defp size(view, size),
    do: view |> element(~s([data-role="add-size"][data-size="#{size}"])) |> render_click()

  defp preview(view, kind, size), do: find_live_child(view, PreviewLive.dom_id(kind, size))

  defp offered(view) do
    for row <- view |> document() |> Floki.find("[data-role='add-kind']"),
        do: row |> Floki.attribute("data-kind") |> hd()
  end

  # User story (Sprint 46 V4):
  # As the operator arranging a dashboard,
  # I want to choose a widget by what it shows, not by its name alone,
  # so that I find the one that answers my question.
  #
  # Acceptance criteria:
  # - „Add widget“ opens the dialog with every registered kind, in the
  #   registry's order, each with the sign of its form, its title and its
  #   sentence. Nothing is looked at yet and nothing is read for it.
  # - The chips narrow the choice to one topic, each kind under the one the
  #   registry files it under; „All“ brings every kind back. Something that is
  #   no topic shows all.
  # - The choice is one group of radio buttons with one stop of the Tab key.
  # - Without the edit mode there is no dialog, whatever event is sent.
  test "the choice names every kind and says what it shows, by topic", %{conn: conn} do
    dashboard = dashboard!("Alpha", [item("performance", "L", 1, 1)])
    view = open(conn, "/dashboards/#{dashboard.id}")
    render_click(view, "add_open", %{})
    refute has_element?(view, "#widget-add")

    press(view, "edit-start")
    refute has_element?(view, "#widget-add")
    press(view, "add-open")

    assert offered(view) == Widgets.keys()
    assert live_children(view) == []

    for kind <- Widgets.kinds() do
      row = node!(view, "#widget-add-kind-#{kind.key}")
      assert text(row) == "#{Widgets.title(kind.key)} #{Widgets.description(kind.key)}"
      assert attribute(row, "svg", "data-form") == kind.form
      assert kind.form
    end

    groups =
      view |> document() |> Floki.find("[data-role='add-group']") |> Floki.attribute("data-group")

    assert groups == ["all" | Widgets.groups()]

    for group <- Widgets.groups() do
      view |> element("[data-role='add-group'][data-group='#{group}']") |> render_click()
      assert offered(view) == for(kind <- Widgets.kinds(), kind.group == group, do: kind.key)
      assert has_element?(view, "[data-group='#{group}'][aria-pressed='true']")
      assert length(Floki.find(document(view), "#widget-add [role='radio'][tabindex='0']")) == 1
    end

    render_click(view, "add_group", %{"group" => "nonsense"})
    assert offered(view) == Widgets.keys()
  end

  # User story:
  # As the operator who found a widget in the list,
  # I want to see it with my figures, as large as it will stand there,
  # so that I add what I want and not what I guess.
  #
  # Acceptance criteria:
  # - A kind opens in the size the registry opens it in, and its switch offers
  #   exactly its sizes; another size draws it in that size.
  # - The preview reads the dashboard's view and its period.
  # - A kind or a size that is none changes nothing.
  # - Choosing another kind or size ends the preview before it, and closing the
  #   dialog the last one: no read goes on for a widget nobody looks at.
  # - Nothing is stored and nothing journaled by looking.
  test "a kind is seen in each of its sizes, one preview at a time", %{conn: conn, world: world} do
    scope = view_over!([world.depot], [world.cash])
    dashboard = dashboard!("Alpha", [item("performance", "L", 1, 1)], scope.id)
    view = adding(conn, dashboard, "?period=3m")

    look(view, "total_value")
    assert text(view, "#widget-add-look-title") == Widgets.title("total_value")
    first = preview(view, "total_value", Widgets.default_size("total_value"))
    settle(first)
    assert text(first, "[data-role='widget-scope']") == "View #{scope.name}"
    assert text(first, "[data-role='widget-period']") =~ "3M"

    assert texts(view, "[data-role='add-size']") == Edit.grid_sizes("total_value")
    assert has_element?(view, "[data-role='add-size'][data-size='S'][aria-pressed='true']")
    ref = Process.monitor(first.pid)
    size(view, "M")
    assert_receive {:DOWN, ^ref, :process, _pid, _reason}
    second = preview(view, "total_value", "M")
    assert has_element?(second, "[data-widget-kind='total_value'][data-size='M']")

    render_click(view, "add_look", %{"kind" => "nonsense"})
    render_click(view, "add_size", %{"size" => "XL"})
    render_click(view, "add_size", %{"size" => "full"})
    assert [%{pid: pid}] = live_children(view)
    assert pid == second.pid

    ref = Process.monitor(second.pid)
    look(view, "positions")
    assert_receive {:DOWN, ^ref, :process, _pid, _reason}
    third = preview(view, "positions", "row")
    settle(third)

    ref = Process.monitor(third.pid)
    press(view, "add-close")
    assert_receive {:DOWN, ^ref, :process, _pid, _reason}
    refute has_element?(view, "#widget-add")
    assert live_children(view) == []

    assert stored(dashboard) == dashboard
    assert journal_count() == 1
  end

  # User story:
  # As the operator composing a dashboard,
  # I want to add one widget after the other from the dialog,
  # so that I see each before it stands there and need not open it again.
  #
  # Acceptance criteria:
  # - „Add“ puts the widget at the first free place in the size looked at, says
  #   in the dialog where it went, and offers „Undo“ beside it; the preview
  #   stays, and so does the dialog.
  # - „Undo“ takes back that one step and says so; the same add again is said
  #   again, so a screen reader hears it.
  # - Closed, the focus goes to the widget added last; with nothing added, to
  #   the button that opened the dialog, which the dialog's hook does.
  # - Nothing is stored until „Done“.
  # - A size is said as its switch names it: „Row“, not the key the layout
  #   stores it under.
  test "several widgets are added in a row, each said with a way back", %{conn: conn} do
    dashboard = dashboard!("Alpha", [item("performance", "L", 1, 1)])
    view = adding(conn, dashboard)

    look(view, "snapshots")
    size(view, "S")
    press(view, "add-widget")
    assert place(view, "snapshots") == {"7", "1", "S"}

    assert text(view, "#widget-add-status[role='status']") ==
             "Snapshots added at column 7, row 1, size S"

    assert has_element?(view, "#widget-add")
    assert preview(view, "snapshots", "S")

    look(view, "income")
    press(view, "add-widget")
    assert text(view, "#widget-add-status") == "Income added at column 1, row 5, size Row"
    press(view, "add-undo")

    look(view, "due")
    assert text(view, "#widget-add-status") == ""
    press(view, "add-widget")
    assert place(view, "due") == {"7", "3", "M"}

    press(view, "add-undo")
    assert text(view, "#widget-add-status") == "Last step undone"
    refute has_element?(view, "[data-role='add-undo']")
    refute has_element?(view, "#dashboard-grid [data-widget-kind='due']")

    press(view, "add-widget")
    once = text(view, "#widget-add-status")
    press(view, "add-widget")
    assert length(Floki.find(document(view), "#dashboard-grid [data-widget-kind='due']")) == 2
    refute text(view, "#widget-add-status") == once

    press(view, "add-close")

    last = "#dashboard-grid [data-widget-kind='due'] [data-role='edit-handle']"
    handles = view |> document() |> Floki.find(last) |> Enum.flat_map(&Floki.attribute(&1, "id"))
    added = List.last(handles)
    assert_push_event(view, "dashboard-edit-focus", %{ids: [^added | _rest]})

    assert stored(dashboard).layout == dashboard.layout
    press(view, "edit-done")
    assert length(stored(dashboard).layout) == 4
    assert journal_count() == 2
    settle(view)
  end

  # Acceptance criteria:
  # - On a dashboard of 40 widgets, and on one whose grid has no place as high
  #   as the widget, the add is refused in the dialog, with the reason and no
  #   „Undo“; the dashboard is as it was.
  test "an add the dashboard cannot take is refused in the dialog", %{conn: conn} do
    forty = for n <- 0..39, do: item("due", "S", 1 + rem(n, 4) * 3, 1 + div(n, 4) * 2)
    # Three free rows between two widgets, where the widget asked for has four.
    gaps =
      for(n <- 0..27, do: item("performance", "L", 1, 4 + n * 7)) ++ [item("due", "S", 1, 199)]

    for {layout, why} <- [
          {forty, "a dashboard holds at most 40 widgets."},
          {gaps, "the grid has no free place."}
        ] do
      view = adding(conn, dashboard!("Full", layout))
      look(view, "dips")
      size(view, "XL")
      press(view, "add-widget")

      assert text(view, "#widget-add-status") ==
               "#{Widgets.title("dips")} can't be added: #{why}"

      refute has_element?(view, "[data-role='add-undo']")
      refute has_element?(view, "#dashboard-grid [data-widget-kind='dips']")
      settle(view)
    end
  end

  defp place(view, kind) do
    at = "#dashboard-grid [data-widget-kind='#{kind}']"

    {attribute(view, at, "data-col"), attribute(view, at, "data-row"),
     attribute(view, at, "data-size")}
  end
end
