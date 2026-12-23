defmodule PortfolixirWeb.DashboardEditTest do
  # The dashboard's edit mode on the page (FR-60; ADR-0062 §2, §7 and its
  # amendments of 2026-11-25, point 1, and 2026-12-08, point 3): what it
  # offers, how an event becomes a step, where a step is said and the focus
  # goes, what „Fertig“ stores. The steps themselves, the layout and the
  # sentence of each, are test/portfolixir_web/dashboard/edit_test.exs; the
  # name in the bar is dashboard_rename_test.exs; the DashboardEdit hook (the
  # drag, the focus, Ctrl+Z) runs in test/browser/dashboard_edit_test.exs.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30); every module that creates
  # one joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PeriodMenuHelpers, only: [pick_period: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal

  setup do
    world = base_world()
    security = create_security!(name: "ACME")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "120")
    :ok
  end

  # „Wertentwicklung“ and „Tops und Flops“ beside each other, „Crashes im
  # Vergleich“ under the first.
  defp three,
    do: [item("performance", "L", 1, 1), item("movers", "L", 7, 1), item("crashes", "L", 1, 5)]

  defp open_editing(conn, dashboard) do
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    press(view, "edit-start")
    view
  end

  defp press(view, role), do: view |> element("[data-role='#{role}']") |> render_click()

  defp press(view, kind, role), do: view |> element(at(kind, role)) |> render_click()

  defp size(view, kind, size, params \\ %{}),
    do: view |> element(at(kind, "edit-size") <> "[data-size='#{size}']") |> render_click(params)

  defp add(view, kind),
    do: view |> element("[data-role='edit-add'][data-kind='#{kind}']") |> render_click()

  defp key(view, kind, key),
    do: view |> element(at(kind, "edit-handle")) |> render_keydown(%{"key" => key})

  # The element with `role` in the widget of `kind`.
  defp at(kind, role), do: "[data-widget-kind='#{kind}'] [data-role='#{role}']"

  defp item_key(view, kind), do: attribute(view, at(kind, "edit-handle"), "data-item")

  defp place(source, kind) do
    [col, row, size] =
      for name <- ~w(data-col data-row data-size),
          do: attribute(source, "[data-widget-kind='#{kind}']", name)

    {String.to_integer(col), String.to_integer(row), size}
  end

  defp places(view, kinds) do
    page = document(view)
    Enum.map(kinds, &place(page, &1))
  end

  defp moved(view) do
    view
    |> document()
    |> Floki.find("[data-widget-kind][data-moved='true']")
    |> Enum.flat_map(&Floki.attribute(&1, "data-widget-kind"))
    |> Enum.sort()
  end

  # What is said after a step: at each widget that says something, its words
  # and whether „Rückgängig“ stands beside them.
  defp notes(view) do
    for widget <- Floki.find(document(view), "[data-widget-kind]"),
        note <- Floki.find(widget, "[data-role='edit-note']"),
        said = text(note),
        said != "",
        do:
          {widget |> Floki.attribute("data-widget-kind") |> hd(), said,
           Floki.find(widget, "[data-role='edit-undo']") != []}
  end

  # The bar's status line: what its buttons did, never a step.
  defp bar(view), do: text(view, "#dashboard-edit-status")

  # A test whose steps start reads (another size, an added widget, another
  # period) ends with `settle/1`: a read that outlives the test loses its
  # connection and logs.
  defp journal_count, do: length(Journal.list_entries(resource_type: "dashboard"))

  defp stored(dashboard), do: Dashboards.get_dashboard(dashboard.id)

  # User story:
  # As the operator looking at a dashboard of my own,
  # I want „Bearbeiten“ to give each widget a handle, its sizes and ×, and
  # the catalogue beside the grid, each control named for its widget,
  # so that I can rearrange it where I read it, by sight or by ear.
  #
  # Acceptance criteria:
  # - A stored dashboard offers „Bearbeiten“; the template does not (it
  #   offers „Anpassen“), and an edit event sent to it changes nothing.
  # - In the edit mode each widget has a handle, ×, ↑ and ↓ and a size switch
  #   with exactly the grid sizes its kind takes („Zeile“ among them, never
  #   „full“), its own pressed; a kind with one size has no switch; the ⋯
  #   menu is hidden; „Zurücksetzen“ and „Fertig“ replace „Bearbeiten“.
  # - ⓘ, ⋯, ↑ and ↓ name their widget; a widget without a period draws no
  #   mark for it.
  # - The catalogue lists every registered kind with its sizes, as a button
  #   that adds it.
  # - The live region says the edit mode began; nothing is written.
  # - The same refusal twice changes the note's text, so it is announced
  #   again; the words stay the same.
  test "„Bearbeiten“ opens the edit mode with handles, sizes, × and the catalogue",
       %{conn: conn} do
    template = conn |> german() |> open("/")
    refute has_element?(template, "[data-role='edit-start']")
    render_click(template, "edit_start", %{})
    refute has_element?(template, "[data-role='edit-handle']")

    dashboard = dashboard!("Alpha", three() ++ [item("sale_review", "row", 1, 9)])
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    assert has_element?(view, "[data-role='edit-start']", "Bearbeiten")
    refute has_element?(view, "[data-role='edit-handle']")
    assert has_element?(view, "#dashboard-edit-status[role='status'][aria-live='polite']")

    assert attribute(view, at("crashes", "section-info") <> " > summary", "aria-label") ==
             "Zu „Crashes im Vergleich“"

    assert attribute(view, at("crashes", "widget-menu") <> " > summary", "aria-label") ==
             "Menü für „Crashes im Vergleich“"

    press(view, "edit-start")
    page = document(view)

    refute has_element?(view, "[data-role='edit-start']")
    assert text(page, "[data-role='edit-reset']") == "Zurücksetzen"
    assert text(page, "[data-role='edit-done']") == "Fertig"
    assert Floki.find(page, "[data-role='widget-menu']") == []
    assert attribute(page, "[data-role='dashboard-grid']", "data-editing") == "true"
    assert bar(page) =~ "Bearbeiten"

    for kind <- ~w(performance movers crashes sale_review),
        role <- ~w(edit-handle edit-remove),
        do: assert([_one] = Floki.find(page, at(kind, role)), "#{kind} #{role}")

    sizes = fn kind ->
      for size <- Floki.find(page, at(kind, "edit-size")),
          do: {text(size), Floki.attribute(size, "aria-pressed") == ["true"]}
    end

    assert sizes.("performance") == [{"S", false}, {"L", true}, {"XL", false}, {"Zeile", false}]
    assert sizes.("movers") == [{"S", false}, {"M", false}, {"L", true}]
    assert sizes.("sale_review") == [{"L", false}, {"Zeile", true}]
    assert sizes.("crashes") == []

    assert attribute(page, at("crashes", "edit-up"), "aria-label") ==
             "Crashes im Vergleich nach oben verschieben"

    assert attribute(page, at("crashes", "edit-down"), "aria-label") ==
             "Crashes im Vergleich nach unten verschieben"

    assert [_mark] = Floki.find(page, at("performance", "widget-period"))
    assert Floki.find(page, at("crashes", "widget-period")) == []

    assert text(page, "[data-role='edit-catalogue'] h2") == "Widget hinzufügen"

    added =
      page
      |> Floki.find("[data-role='edit-catalogue'] [data-role='edit-add']")
      |> Enum.flat_map(&Floki.attribute(&1, "data-kind"))

    assert Enum.sort(added) == Enum.sort(Enum.map(Dashboards.widgets(), & &1.key))

    assert text(page, "[data-role='edit-add'][data-kind='performance']") =~
             "Wertentwicklung S L XL Zeile"

    assert journal_count() == 1

    said = fn -> view |> node!(at("performance", "edit-note")) |> Floki.text() end
    key(view, "performance", "ArrowLeft")
    first = said.()
    key(view, "performance", "ArrowLeft")
    second = said.()
    assert first != second
    assert String.trim(first, "\u00A0") == String.trim(second, "\u00A0")
    assert first =~ "kann nicht"
  end

  # User story:
  # As the operator arranging a dashboard by keyboard, by pointer or by its
  # buttons,
  # I want each step taken where I asked, said at its widget and my focus
  # kept on it,
  # so that the edit mode needs neither a mouse nor sight.
  #
  # Acceptance criteria:
  # - On the handle the four arrow keys move the widget, Delete and Backspace
  #   (the Mac's delete key) remove it, any other key changes nothing; the
  #   hook's `edit_place` drops it at a column and row; ↑ and ↓ exchange it
  #   with its neighbour.
  # - A step is said at the widget it acted on, with „Rückgängig“, and the
  #   widgets that made room are marked until the next step; the bar's status
  #   line stays silent. A refused step is said there without „Rückgängig“
  #   and changes nothing.
  # - The focus stays on the control used: the handle, or ↑ and ↓ where the
  #   handle is hidden; after a removal it goes to the widget that says it.
  # - A place that is no whole number and an item that does not exist change
  #   nothing.
  # - None of it writes: the layout, its lock_version and the journal stay.
  test "keys, a drop and the buttons take a step, said at its widget", %{conn: conn} do
    dashboard = dashboard!("Alpha", three())
    view = open_editing(conn, dashboard)
    [performance, movers, crashes] = Enum.map(~w(performance movers crashes), &item_key(view, &1))
    kinds = ~w(performance movers crashes)

    key(view, "crashes", "ArrowRight")
    assert places(view, kinds) == [{1, 1, "L"}, {7, 1, "L"}, {2, 5, "L"}]

    assert notes(view) ==
             [{"crashes", "Crashes im Vergleich nach rechts verschoben, Spalte 2, Zeile 5", true}]

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["dashboard-edit-handle-" <> ^crashes | _]
    })

    key(view, "crashes", "ArrowLeft")
    assert place(view, "crashes") == {1, 5, "L"}

    key(view, "performance", "ArrowDown")
    assert places(view, kinds) == [{1, 2, "L"}, {7, 1, "L"}, {7, 5, "L"}]
    assert moved(view) == ["crashes"]
    assert [{"performance", "Wertentwicklung nach unten verschoben" <> _, true}] = notes(view)

    key(view, "performance", "ArrowUp")
    assert places(view, kinds) == [{1, 1, "L"}, {7, 1, "L"}, {7, 5, "L"}]
    assert moved(view) == []

    key(view, "performance", "ArrowLeft")
    assert places(view, kinds) == [{1, 1, "L"}, {7, 1, "L"}, {7, 5, "L"}]

    assert notes(view) ==
             [
               {"performance", "Wertentwicklung kann nicht nach links: Es verließe das Raster.",
                false}
             ]

    key(view, "movers", "a")
    render_hook(view, "edit_place", %{"item" => movers, "col" => "x", "row" => 1})
    render_hook(view, "edit_place", %{"item" => "999", "col" => 1, "row" => 9})
    assert places(view, kinds) == [{1, 1, "L"}, {7, 1, "L"}, {7, 5, "L"}]

    render_hook(view, "edit_place", %{"item" => movers, "col" => 7, "row" => 5})
    assert places(view, kinds) == [{1, 1, "L"}, {7, 5, "L"}, {1, 5, "L"}]

    assert notes(view) ==
             [
               {"movers",
                "Tops und Flops an Spalte 7, Zeile 5 gesetzt · 1 Widget ist nachgerückt", true}
             ]

    press(view, "crashes", "edit-up")
    assert places(view, kinds) == [{1, 5, "L"}, {7, 5, "L"}, {1, 1, "L"}]

    assert notes(view) ==
             [{"crashes", "Crashes im Vergleich nach oben verschoben, Position 1 von 3", true}]

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["dashboard-edit-up-" <> ^crashes, "dashboard-edit-handle-" <> ^crashes | _]
    })

    press(view, "crashes", "edit-down")
    assert places(view, kinds) == [{1, 1, "L"}, {7, 5, "L"}, {1, 5, "L"}]

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["dashboard-edit-down-" <> ^crashes | _]
    })

    key(view, "crashes", "Delete")
    refute has_element?(view, "[data-widget-kind='crashes']")
    assert place(view, "movers") == {7, 1, "L"}

    assert notes(view) ==
             [{"movers", "Crashes im Vergleich entfernt · 1 Widget ist nachgerückt", true}]

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["dashboard-edit-handle-" <> ^movers | _]
    })

    key(view, "movers", "Backspace")
    refute has_element?(view, "[data-widget-kind='movers']")
    assert notes(view) == [{"performance", "Tops und Flops entfernt", true}]

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["dashboard-edit-handle-" <> ^performance | _]
    })

    assert bar(view) == ""
    assert stored(dashboard) == dashboard
    assert journal_count() == 1
  end

  # User story:
  # As the operator removing the last widget of a dashboard,
  # I want the removal said where I can still read it, and the focus on
  # „Fertig“,
  # so that the step is not lost with the widget it stood at.
  #
  # Acceptance criteria:
  # - × on the only widget removes it; no widget is left, and the bar's
  #   status line says „Wertentwicklung entfernt“ (no widget is left to
  #   say it at); the focus goes to „Fertig“.
  # - Nothing is stored until „Fertig“, which stores the empty layout.
  test "the last widget removed is said in the bar, the focus on „Fertig“", %{conn: conn} do
    dashboard = dashboard!("Einzeln", [item("performance", "L", 1, 1)])
    view = open_editing(conn, dashboard)

    press(view, "performance", "edit-remove")

    refute has_element?(view, "[data-widget-kind]")
    assert bar(view) == "Wertentwicklung entfernt"
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-done"]})
    assert stored(dashboard).layout == dashboard.layout

    press(view, "edit-done")
    assert stored(dashboard).layout == []
  end

  # User story:
  # As the operator composing a dashboard,
  # I want to add a widget from the catalogue in one tap,
  # so that I need not find a free place first.
  #
  # Acceptance criteria:
  # - A catalogue entry adds its kind in its smallest grid size at the
  #   first free place (row by row, column by column) and says where:
  #   „Snapshots hinzugefügt, Spalte 7, Zeile 5, Größe S“.
  # - The added widget reads its source (its body is drawn, not a hole),
  #   and the focus goes to its handle.
  # - A kind the registry does not hold changes nothing.
  # - An undo takes the widget away, and the note that stood at it goes with
  #   it: it is said in the bar, or at the catalogue while that is open.
  test "the catalogue adds a widget at the first free place in its smallest size",
       %{conn: conn} do
    dashboard = dashboard!("Alpha", three())
    view = open_editing(conn, dashboard)

    add(view, "snapshots")
    assert place(view, "snapshots") == {7, 5, "S"}

    assert notes(view) ==
             [{"snapshots", "Snapshots hinzugefügt, Spalte 7, Zeile 5, Größe S", true}]

    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-handle-" <> _ | _]})

    # L is 6 wide and 4 rows tall: no room beside Snapshots, the first
    # free place is under it.
    add(view, "allocation_drift")
    assert place(view, "allocation_drift") == {7, 7, "L"}

    settle(view)
    assert has_element?(view, "[data-widget-kind='snapshots'] [data-form='wide']")

    render_click(view, "edit_add", %{"kind" => "nonsense"})
    assert view |> document() |> Floki.find("[data-widget-kind]") |> length() == 5
    assert journal_count() == 1

    render_click(view, "edit_undo", %{})
    refute has_element?(view, "[data-widget-kind='allocation_drift']")
    assert bar(view) == "Letzter Schritt rückgängig gemacht"

    render_click(view, "edit_catalogue", %{"open" => "true"})
    add(view, "allocation_drift")
    render_click(view, "edit_undo", %{})
    refute has_element?(view, "[data-widget-kind='allocation_drift']")
    assert text(view, "#dashboard-catalogue-status") == "Letzter Schritt rückgängig gemacht"
    settle(view)
  end

  # User story:
  # As the operator whose dashboard is full,
  # I want an add that cannot be done to be said where I asked for it,
  # so that I see why nothing was added.
  #
  # Acceptance criteria:
  # - With 40 widgets, a catalogue entry adds nothing and the catalogue's
  #   own polite region says why; no widget and not the bar says it.
  test "the 41st widget is refused at the catalogue", %{conn: conn} do
    forty = for n <- 0..39, do: item("due", "S", 1 + rem(n, 4) * 3, 1 + div(n, 4) * 2)
    view = open_editing(conn, dashboard!("Voll", forty))

    add(view, "snapshots")
    refute has_element?(view, "[data-widget-kind='snapshots']")

    assert text(view, "#dashboard-catalogue-status[role='status'][aria-live='polite']") ==
             "Snapshots kann nicht hinzugefügt werden: Ein Dashboard hält höchstens 40 Widgets."

    assert notes(view) == []
    assert bar(view) == ""
  end

  # User story:
  # As the operator making a widget larger,
  # I want to see at the widget what happened, with a way back,
  # so that I never look for the answer at the top of the page.
  #
  # Acceptance criteria:
  # - A size is said in a polite live region at the widget, which its handle
  #   is described by, as board 01 ③ words it: „… ist jetzt XL · 2 Widgets
  #   sind nachgerückt“, the column and the row in a visually hidden span;
  #   the widgets that made room are marked.
  # - „Rückgängig“ takes back that one step: the layout as before, said at
  #   the same widget, and no second „Rückgängig“. Ctrl+Z (the hook's
  #   `edit_undo`) does the same after the next step, once.
  # - The marks last until the next step; nothing is written.
  test "a size is said at the widget, and „Rückgängig“ takes it back", %{conn: conn} do
    dashboard = dashboard!("Alpha", three())
    view = open_editing(conn, dashboard)
    kinds = ~w(performance movers crashes)

    size(view, "performance", "XL")
    assert places(view, kinds) == [{1, 1, "XL"}, {1, 5, "L"}, {7, 5, "L"}]
    assert moved(view) == ["crashes", "movers"]

    assert has_element?(
             view,
             at("performance", "edit-size") <> "[data-size='XL'][aria-pressed='true']"
           )

    assert notes(view) ==
             [
               {"performance",
                "Wertentwicklung ist jetzt XL · Spalte 1, Zeile 1 · 2 Widgets sind nachgerückt",
                true}
             ]

    said = node!(view, at("performance", "edit-note"))

    assert said |> Floki.filter_out(".visually-hidden") |> text() ==
             "Wertentwicklung ist jetzt XL · 2 Widgets sind nachgerückt"

    assert text(said, ".visually-hidden") == "· Spalte 1, Zeile 1"

    note = "dashboard-edit-note-" <> item_key(view, "performance")

    assert has_element?(
             view,
             "[data-widget-kind='performance'] ##{note}[role='status'][aria-live='polite']"
           )

    assert has_element?(view, at("performance", "edit-handle") <> "[aria-describedby~='#{note}']")

    press(view, "performance", "edit-undo")
    assert places(view, kinds) == [{1, 1, "L"}, {7, 1, "L"}, {1, 5, "L"}]
    assert notes(view) == [{"performance", "Letzter Schritt rückgängig gemacht", false}]
    assert moved(view) == ["crashes", "movers"]

    key(view, "crashes", "ArrowRight")
    assert place(view, "crashes") == {2, 5, "L"}
    assert moved(view) == []

    for _once_and_again <- 1..2 do
      render_hook(view, "edit_undo", %{})
      assert place(view, "crashes") == {1, 5, "L"}
      assert notes(view) == [{"crashes", "Letzter Schritt rückgängig gemacht", false}]
    end

    assert bar(view) == ""
    assert stored(dashboard) == dashboard
    assert journal_count() == 1
    settle(view)
  end

  # User story:
  # As the operator sizing a widget where the dashboard draws no 12-column
  # grid (a phone, a dashboard under 720 px),
  # I want the size to change that widget in place and leave every other
  # in the order I see,
  # so that a size never reorders the tiles I can only see as a column.
  #
  # Acceptance criteria:
  # - Off the grid (the size switch's `order: "reading"`, which the
  #   DashboardEdit hook adds where the dashboard draws no 12 columns) the
  #   widgets keep their reading order; on the grid (no `order`) „Datenqualität“
  #   floats up beside „Fällig“.
  test "off the grid a size keeps the reading order; on the grid the others make room",
       %{conn: conn} do
    kinds = ~w(total_value due movers snapshots data_quality)

    dashboard =
      dashboard!("Alpha", [
        item("total_value", "S", 1, 1),
        item("due", "S", 4, 1),
        item("movers", "M", 7, 1),
        item("snapshots", "S", 1, 3),
        item("data_quality", "S", 4, 3)
      ])

    view = open_editing(conn, dashboard)

    size(view, "total_value", "M", %{"order" => "reading"})
    off_grid = places(view, kinds)
    assert hd(off_grid) == {1, 1, "M"}
    assert off_grid == Enum.sort_by(off_grid, fn {col, row, _size} -> {row, col} end)

    press(view, "total_value", "edit-undo")
    size(view, "total_value", "M")

    assert places(view, kinds) ==
             [{1, 1, "M"}, {7, 1, "S"}, {1, 3, "M"}, {7, 3, "S"}, {10, 1, "S"}]

    settle(view)
  end

  # User story:
  # As the operator who rearranged a dashboard,
  # I want „Fertig“ to store the edit as one change,
  # so that the journal says what I did once, not per drag.
  #
  # Acceptance criteria:
  # - Several moves, a resize, a removal and an add, then „Fertig“: one
  #   journal entry, an update under the UI's actor, and the stored layout
  #   is the edited one, arranged (the gaps closed); the lock_version
  #   rises by one.
  # - The edit mode ends, the dashboard is drawn as stored, the ⋯ menu is
  #   back and the region says „Dashboard gespeichert.“
  # - „Fertig“ with nothing changed writes nothing.
  test "„Fertig“ saves the whole edit as one journaled write", %{conn: conn} do
    dashboard = dashboard!("Alpha", three())
    view = open_editing(conn, dashboard)

    key(view, "performance", "ArrowRight")
    key(view, "performance", "ArrowRight")

    render_hook(view, "edit_place", %{"item" => item_key(view, "movers"), "col" => 1, "row" => 13})

    size(view, "movers", "S")
    press(view, "performance", "edit-remove")
    add(view, "snapshots")
    assert stored(dashboard) == dashboard
    assert journal_count() == 1

    press(view, "edit-done")

    entries = Journal.list_entries(resource_type: "dashboard") |> Enum.sort_by(& &1.id)
    assert [%{operation: :create}, %{operation: :update, actor_type: :owner_ui}] = entries
    assert stored(dashboard).lock_version == dashboard.lock_version + 1

    # Removing Wertentwicklung closed its gap: Crashes im Vergleich and Tops
    # und Flops floated up; Snapshots took the first free place.
    assert stored(dashboard).layout ==
             [item("movers", "S", 1, 1), item("crashes", "L", 7, 1), item("snapshots", "S", 4, 1)]

    refute has_element?(view, "[data-role='edit-handle']")
    assert has_element?(view, "[data-role='edit-start']")
    assert has_element?(view, at("crashes", "widget-menu"))
    assert bar(view) == "Dashboard gespeichert."

    press(view, "edit-start")
    press(view, "edit-done")
    assert journal_count() == 2
    settle(view)
  end

  # User story:
  # As the operator who changed my mind halfway,
  # I want „Zurücksetzen“ to discard the unsaved edit,
  # so that the dashboard is as stored again.
  #
  # Acceptance criteria:
  # - After a move, a removal and a name typed, „Zurücksetzen“ draws the
  #   layout and the name as read, stays in the edit mode and says
  #   „Ungespeicherte Änderungen verworfen.“; nothing was written.
  # - „Fertig“ after it writes nothing.
  # - While editing, a pin sent to the page writes nothing.
  test "„Zurücksetzen“ discards the unsaved edit", %{conn: conn} do
    dashboard = dashboard!("Alpha", three())
    view = open_editing(conn, dashboard)
    name = fn -> attribute(view, "#dashboard-edit-name", "value") end

    key(view, "performance", "ArrowRight")
    press(view, "movers", "edit-remove")
    view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => "Beta"})
    assert name.() == "Beta"
    render_click(view, "pin_period", %{"index" => "0", "period" => "max"})

    press(view, "edit-reset")
    assert places(view, ~w(performance movers)) == [{1, 1, "L"}, {7, 1, "L"}]
    assert name.() == "Alpha"
    assert has_element?(view, "[data-role='edit-handle']")
    assert bar(view) == "Ungespeicherte Änderungen verworfen."

    press(view, "edit-done")
    assert stored(dashboard) == dashboard
    assert journal_count() == 1
  end

  # User story:
  # As the operator editing at a desk narrower than 1400 px,
  # I want the catalogue to open over the page when I ask for it,
  # so that the widgets keep their width while I arrange them.
  #
  # Acceptance criteria:
  # - The edit mode draws „Widget hinzufügen“ (aria-expanded false) and
  #   the catalogue closed; the button opens it (aria-expanded true, the
  #   focus on its ×).
  # - × and Esc close it, the focus back on „Widget hinzufügen“.
  test "„Widget hinzufügen“ opens the catalogue, × and Esc close it", %{conn: conn} do
    view = open_editing(conn, dashboard!("Alpha", three()))
    toggle = element(view, "#dashboard-catalogue-toggle")

    assert has_element?(view, "#dashboard-catalogue-toggle[aria-expanded='false']")
    refute has_element?(view, "#dashboard-catalogue.is-open")

    render_click(toggle)
    assert has_element?(view, "#dashboard-catalogue.is-open")
    assert has_element?(view, "#dashboard-catalogue-toggle[aria-expanded='true']")
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-catalogue-close"]})

    view |> element("#dashboard-catalogue-close") |> render_click()
    refute has_element?(view, "#dashboard-catalogue.is-open")
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-catalogue-toggle"]})

    render_click(toggle)
    view |> element("#dashboard-catalogue") |> render_keydown(%{"key" => "Escape"})
    refute has_element?(view, "#dashboard-catalogue.is-open")
  end

  # User story:
  # As the operator saving while my agent changed the same dashboard,
  # I want to see the stored layout and choose,
  # so that neither change is lost unseen.
  #
  # Acceptance criteria:
  # - A replace between opening the edit and „Fertig“ (the agent's `put`)
  #   makes „Fertig“ write nothing; the page stays in the edit mode, says
  #   the dashboard was changed elsewhere and draws the stored layout,
  #   with „Gespeicherte Fassung laden“ and „Weiter bearbeiten“.
  # - „Gespeicherte Fassung laden“ ends the edit and draws the stored
  #   dashboard; the focus goes to „Bearbeiten“.
  # - „Weiter bearbeiten“ keeps the edit, the focus on „Fertig“; the next
  #   „Fertig“ replaces the stored version knowingly, under its name: one
  #   more journal entry.
  test "a stale save shows the stored layout and offers to load it", %{conn: conn} do
    dashboard = dashboard!("Alpha", three())

    elsewhere = fn version, row ->
      {:ok, stored} =
        Dashboards.replace_dashboard(Actor.api_token_rw("test-agent"), dashboard.id, %{
          "name" => "Agent's",
          "layout" => List.replace_at(three(), 1, item("movers", "L", 7, row)),
          "lock_version" => version
        })

      stored
    end

    view = open_editing(conn, dashboard)
    key(view, "performance", "ArrowRight")
    agents = elsewhere.(dashboard.lock_version, 7)

    press(view, "edit-done")

    assert stored(dashboard) == agents
    assert journal_count() == 2

    assert has_element?(view, "[data-role='edit-handle']")
    assert place(view, "performance") == {2, 1, "L"}
    assert has_element?(view, "[data-role='edit-stale']", "anderswo geändert")

    assert texts(view, "[data-role='edit-stale'] [data-role='stored-item']") == [
             "Wertentwicklung L · Spalte 1, Zeile 1",
             "Crashes im Vergleich L · Spalte 1, Zeile 5",
             "Tops und Flops L · Spalte 7, Zeile 7"
           ]

    press(view, "edit-load-stored")
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-start"]})
    refute has_element?(view, "[data-role='edit-handle']")
    refute has_element?(view, "[data-role='edit-stale']")
    assert places(view, ~w(performance movers)) == [{1, 1, "L"}, {7, 7, "L"}]

    # Again, and this time keep editing: the next save replaces knowingly.
    press(view, "edit-start")
    key(view, "performance", "ArrowRight")
    agents = elsewhere.(agents.lock_version, 8)
    press(view, "edit-done")
    assert has_element?(view, "[data-role='edit-stale']")

    press(view, "edit-keep")
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-done"]})
    refute has_element?(view, "[data-role='edit-stale']")
    assert has_element?(view, "[data-role='edit-handle']")
    press(view, "edit-done")

    # The edit's own layout: the step closed the agent's gap above row 7, and
    # the agent's later row 8 was not taken over.
    assert %{name: "Agent's", lock_version: version, layout: [performance, movers, _crashes]} =
             stored(dashboard)

    assert version == agents.lock_version + 1
    assert {performance["col"], movers["row"]} == {2, 5}
    assert journal_count() == 4
  end

  # User story:
  # As the operator editing the dashboard `/` opened,
  # I want a period or a scope pick to keep my edit on that dashboard,
  # so that an agent reordering the menu meanwhile neither drops my edit
  # nor shows me another dashboard.
  #
  # Acceptance criteria:
  # - With an edit open on `/`, the agent moves another dashboard first;
  #   a period pick keeps the edit, on the dashboard it edits, its step
  #   still applied.
  test "on /, a period pick keeps the open edit on its dashboard", %{conn: conn} do
    a = dashboard!("A", [item("performance", "L", 1, 1)])
    b = dashboard!("B", [])
    view = conn |> german() |> open("/")
    press(view, "edit-start")
    key(view, "performance", "ArrowDown")

    {:ok, _} = Dashboards.update_dashboard(Actor.api_token_rw("agent"), a.id, %{"position" => 5})
    assert hd(Dashboards.list_dashboards()).id == b.id
    pick_period(view, "3m")

    assert has_element?(view, "[data-role='edit-handle']")
    assert has_element?(view, "#app-topbar-title", "A")
    assert place(view, "performance") == {1, 2, "L"}
    settle(view)
  end

  # Acceptance criteria:
  # - Where the edited dashboard was deleted elsewhere, the pick ends the
  #   edit and the status line says so.
  # - The bar names the edit mode as a state, „Editing“, not by a bare verb.
  test "on /, an edit whose dashboard was deleted elsewhere ends, and says so", %{conn: conn} do
    a = dashboard!("A", [item("performance", "L", 1, 1)])
    dashboard!("B", [])
    view = open(conn, "/")
    press(view, "edit-start")
    assert texts(view, ".dashboard-edit-actions__label") == ["Editing"]
    key(view, "performance", "ArrowDown")

    {:ok, _deleted} = Dashboards.delete_dashboard(Actor.api_token_rw("agent"), a.id)
    pick_period(view, "3m")

    refute has_element?(view, "[data-role='edit-handle']")
    assert bar(view) =~ "deleted elsewhere; the edit ended unsaved"
    settle(view)
  end
end
