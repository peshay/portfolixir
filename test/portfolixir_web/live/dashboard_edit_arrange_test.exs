defmodule PortfolixirWeb.DashboardEditArrangeTest do
  # Sprint 32 E2 (ADR-0062's amendment of 2026-11-25, point 1; I58;
  # planning board ux-design-2026-11-25-sprint32/01 ①, ③): the edit mode
  # arranges instead of refusing. A resize, a move by the arrow keys, a
  # drop and an add take the place they were given and the others make
  # room (`Portfolixir.Dashboards.Arrange`); the widgets that moved are
  # marked until the next step; the feedback stands at the widget acted
  # on, in a polite live region, with „Rückgängig“ (and Ctrl+Z, the
  # DashboardEdit hook's `edit_undo`) for that one step; the bar's status
  # line carries no step. The browser half (the note in the viewport after
  # a click at the page's foot, Ctrl+Z) is
  # test/browser/dashboard_edit_test.exs.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PreferenceCookieHelpers
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Journal

  # On Apple's families (Sprint 32 E4): Wertentwicklung and Tops und
  # Flops side by side at L, Crashes im Vergleich under the first.
  @layout [
    %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1},
    %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 1},
    %{"kind" => "crashes", "size" => "L", "col" => 1, "row" => 5}
  ]

  defp seed do
    world = base_world()

    {:ok, security} =
      Portfolixir.Catalog.create_security(Actor.owner_ui(), %{name: "ACME", currency_code: "EUR"})

    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "120")
    world
  end

  defp dashboard!(layout \\ @layout) do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Alpha", "layout" => layout})

    dashboard
  end

  defp open_editing(conn, dashboard) do
    {:ok, view, _html} =
      conn
      |> put_preference_cookie("portfolixir_locale", "de")
      |> live("/dashboards/#{dashboard.id}")

    view |> element("[data-role='edit-start']") |> render_click()
    view
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp document(view), do: view |> render() |> Floki.parse_document!()

  # The note at the widget of `kind`: its words, and whether „Rückgängig“
  # stands beside it.
  defp note(view, kind) do
    doc = document(view)

    {doc |> Floki.find("[data-widget-kind='#{kind}'] [data-role='edit-note']") |> text(),
     doc |> Floki.find("[data-widget-kind='#{kind}'] [data-role='edit-undo']") |> length() == 1}
  end

  # Every note on the page that says something, by the widget it stands at.
  defp notes(view) do
    for widget <- Floki.find(document(view), "[data-widget-kind]"),
        said = widget |> Floki.find("[data-role='edit-note']") |> text(),
        said != "",
        do: {widget |> Floki.attribute("data-widget-kind") |> hd(), said}
  end

  defp bar(view), do: view |> document() |> Floki.find("#dashboard-edit-status") |> text()

  defp place(view, kind) do
    [widget] = Floki.find(document(view), "[data-widget-kind='#{kind}']")

    {widget |> Floki.attribute("data-col") |> hd() |> String.to_integer(),
     widget |> Floki.attribute("data-row") |> hd() |> String.to_integer(),
     widget |> Floki.attribute("data-size") |> hd()}
  end

  defp moved(view) do
    view
    |> document()
    |> Floki.find("[data-widget-kind][data-moved='true']")
    |> Enum.flat_map(&Floki.attribute(&1, "data-widget-kind"))
    |> Enum.sort()
  end

  defp size(view, kind, size) do
    view
    |> element("[data-widget-kind='#{kind}'] [data-role='edit-size'][data-size='#{size}']")
    |> render_click()
  end

  defp key(view, kind, key) do
    view
    |> element("[data-widget-kind='#{kind}'] [data-role='edit-handle']")
    |> render_keydown(%{"key" => key})
  end

  defp item_key(view, kind) do
    view
    |> document()
    |> Floki.find("[data-widget-kind='#{kind}'] [data-role='edit-handle']")
    |> Floki.attribute("data-item")
    |> hd()
  end

  defp journal_count, do: length(Journal.list_entries(resource_type: "dashboard"))

  # User story:
  # As the operator making a widget larger,
  # I want the widgets in its way to make room, and to see at the widget
  # what happened, with a way back,
  # so that I never delete a widget to make room and never look for the
  # answer at the top of the page.
  #
  # Acceptance criteria:
  # - „Wertentwicklung“ to XL covers „Tops und Flops“: the size is taken,
  #   „Tops und Flops“ moves on to the next free place after its own in
  #   reading order, the first under it, and „Crashes im Vergleich“, whose
  #   place that is, moves on beside it; both are marked as moved; nothing
  #   is refused.
  # - The note stands at „Wertentwicklung“, in a polite live region, with
  #   the step and how many made room, as board 01 ③ words it: „… ist
  #   jetzt XL · 2 Widgets sind nachgerückt“, the column and the row in a
  #   visually hidden span („· Spalte 1, Zeile 1“), „Rückgängig“ beside it; no
  #   other widget says anything, and the bar's status line says nothing.
  # - „Rückgängig“ takes back that one step: the layout as before, said at
  #   the same widget, and no second „Rückgängig“. Ctrl+Z (the hook's
  #   `edit_undo`) does the same after the next step.
  # - The marks last until the next step; nothing is written.
  test "a resize arranges, its note stands at the widget, „Rückgängig“ takes it back",
       %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)

    size(view, "performance", "XL")

    assert place(view, "performance") == {1, 1, "XL"}
    assert place(view, "movers") == {1, 5, "L"}
    assert place(view, "crashes") == {7, 5, "L"}
    assert moved(view) == ["crashes", "movers"]

    assert note(view, "performance") ==
             {"Wertentwicklung ist jetzt XL · Spalte 1, Zeile 1 · 2 Widgets sind nachgerückt",
              true}

    # Board 01 ③'s words are what is seen; the column and the row stand in
    # a visually hidden span, for a screen reader (the S32 closing act).
    [said] =
      view |> document() |> Floki.find("[data-widget-kind='performance'] [data-role='edit-note']")

    assert said |> Floki.filter_out(".visually-hidden") |> text() ==
             "Wertentwicklung ist jetzt XL · 2 Widgets sind nachgerückt"

    assert said |> Floki.find(".visually-hidden") |> text() == "· Spalte 1, Zeile 1"

    assert [{"performance", _}] = notes(view)
    assert bar(view) == ""

    performance = item_key(view, "performance")

    assert has_element?(
             view,
             "[data-widget-kind='performance'] #dashboard-edit-note-#{performance}[role='status'][aria-live='polite']"
           )

    assert has_element?(
             view,
             "#dashboard-edit-handle-#{performance}[aria-describedby~='dashboard-edit-note-#{performance}']"
           )

    view |> element("[data-widget-kind='performance'] [data-role='edit-undo']") |> render_click()

    assert place(view, "performance") == {1, 1, "L"}
    assert place(view, "movers") == {7, 1, "L"}
    assert place(view, "crashes") == {1, 5, "L"}
    assert note(view, "performance") == {"Letzter Schritt rückgängig gemacht", false}
    assert moved(view) == ["crashes", "movers"]
    assert bar(view) == ""

    # The next step clears the marks; Ctrl+Z takes it back.
    key(view, "crashes", "ArrowRight")
    assert place(view, "crashes") == {2, 5, "L"}
    assert moved(view) == []
    render_hook(view, "edit_undo", %{})
    assert place(view, "crashes") == {1, 5, "L"}
    assert note(view, "crashes") == {"Letzter Schritt rückgängig gemacht", false}

    # One step only: a second undo changes nothing.
    render_hook(view, "edit_undo", %{})
    assert place(view, "crashes") == {1, 5, "L"}

    assert Dashboards.get_dashboard(dashboard.id).layout == dashboard.layout
    assert journal_count() == 1
  end

  # User story (the S39 closing act, finding 1 of Lane W):
  # As the operator sizing a widget where the dashboard draws no 12-column
  # grid (a phone, a dashboard under 720 px),
  # I want the size to change that widget in place and leave every other
  # in the order I see,
  # so that a size never reorders the tiles I can only see as a column.
  #
  # Acceptance criteria:
  # - Off the grid (the size switch's `order: "reading"`, which the
  #   DashboardEdit hook adds where the dashboard draws no 12 columns):
  #   „Gesamtwert“ S → M keeps the reading order Gesamtwert, Fällig, Tops
  #   und Flops, Snapshots, Datenqualität; where the others' making room
  #   would let „Datenqualität“ float above „Tops und Flops“, the layout is
  #   laid out again in the order before the step.
  # - On the grid (no `order`), the same step arranges as before: the
  #   others make room and the gaps close, „Datenqualität“ floating up
  #   beside „Fällig“ (ADR-0062's amendment of 2026-11-25, point 1).
  test "off the grid a size keeps the reading order; on the grid the others make room",
       %{conn: conn} do
    seed()

    layout = [
      %{"kind" => "total_value", "size" => "S", "col" => 1, "row" => 1},
      %{"kind" => "due", "size" => "S", "col" => 4, "row" => 1},
      %{"kind" => "movers", "size" => "M", "col" => 7, "row" => 1},
      %{"kind" => "snapshots", "size" => "S", "col" => 1, "row" => 3},
      %{"kind" => "data_quality", "size" => "S", "col" => 4, "row" => 3}
    ]

    kinds = ~w(total_value due movers snapshots data_quality)

    reading = fn view ->
      kinds |> Enum.sort_by(&{elem(place(view, &1), 1), elem(place(view, &1), 0)})
    end

    view = open_editing(conn, dashboard!(layout))

    view
    |> element("[data-widget-kind='total_value'] [data-role='edit-size'][data-size='M']")
    |> render_click(%{"order" => "reading"})

    assert place(view, "total_value") == {1, 1, "M"}
    assert reading.(view) == kinds

    assert note(view, "total_value") ==
             {"Gesamtwert ist jetzt M · Spalte 1, Zeile 1 · 4 Widgets sind nachgerückt", true}

    view |> element("[data-widget-kind='total_value'] [data-role='edit-undo']") |> render_click()
    assert place(view, "total_value") == {1, 1, "S"}

    size(view, "total_value", "M")

    assert Enum.map(kinds, &place(view, &1)) == [
             {1, 1, "M"},
             {7, 1, "S"},
             {1, 3, "M"},
             {7, 3, "S"},
             {10, 1, "S"}
           ]
  end

  # The empty cells of the 12-column grid above the foot of its lowest
  # widget: what the desktop shows as holes.
  defp holes(view, kinds) do
    rects =
      for kind <- kinds do
        {col, row, size} = place(view, kind)
        {:ok, {w, h}} = Widgets.dimensions(size)
        {col, row, w, h}
      end

    foot = rects |> Enum.map(fn {_c, row, _w, h} -> row + h - 1 end) |> Enum.max()
    12 * foot - Enum.sum(Enum.map(rects, fn {_c, _r, w, h} -> w * h end))
  end

  defp reading_order(view, kinds),
    do: Enum.sort_by(kinds, &{elem(place(view, &1), 1), elem(place(view, &1), 0)})

  # User story (the S39 closing act, UAT finding: holes off the grid):
  # As the operator who sizes and moves a widget on the phone,
  # I want the desktop's grid to hold no hole that step made,
  # so that a tile sized on the phone does not leave a band of empty
  # cells on the 12-column grid.
  #
  # Acceptance criteria:
  # - On „Überblick“ (the starter's layout), „Abseits des Ziels“ S → L off
  #   the grid leaves every other widget in the order before the step and
  #   stores what the grid stores: „Abseits des Ziels“ at column 7, row 1,
  #   „Wertentwicklung“ (XL) at row 5, six empty cells, as at 1200 px. The
  #   order before the step and no hole cannot both hold here: „Gesamtwert“
  #   M, „Datenqualität“ S and an L do not fit one row, and the XL follows
  #   the L.
  # - A following ↑ keeps „Wertentwicklung“ at row 5: no band opens.
  # - From the layout the regression stored („Abseits des Ziels“ L at
  #   column 1, row 3, the XL at row 7), ↑ swaps it with „Datenqualität“
  #   and the gaps close in the new order: the XL rises to row 5.
  test "a size or a move off the grid leaves no hole in the grid", %{conn: conn} do
    seed()
    {:ok, overview} = Templates.fetch("overview")
    kinds = Enum.map(overview.layout, & &1["kind"])
    others = List.delete(kinds, "off_target")

    view = open_editing(conn, dashboard!(overview.layout))
    before = reading_order(view, others)

    view
    |> element("[data-widget-kind='off_target'] [data-role='edit-size'][data-size='L']")
    |> render_click(%{"order" => "reading"})

    assert place(view, "off_target") == {7, 1, "L"}
    assert place(view, "performance") == {1, 5, "XL"}
    assert reading_order(view, others) == before
    assert holes(view, kinds) == 6

    view |> element("[data-widget-kind='off_target'] [data-role='edit-up']") |> render_click()
    assert place(view, "off_target") == {1, 1, "L"}
    assert place(view, "performance") == {1, 5, "XL"}
    assert holes(view, kinds) == 6

    stored =
      Enum.map(overview.layout, fn
        %{"kind" => "off_target"} = item -> %{item | "size" => "L", "col" => 1, "row" => 3}
        %{"kind" => "data_quality"} = item -> %{item | "col" => 7, "row" => 1}
        %{"row" => row} = item when row >= 3 -> %{item | "row" => row + 4}
        item -> item
      end)

    view = open_editing(conn, dashboard!(stored))
    assert place(view, "performance") == {1, 7, "XL"}

    view |> element("[data-widget-kind='off_target'] [data-role='edit-up']") |> render_click()

    assert reading_order(view, kinds) |> Enum.take(4) ==
             ~w(total_value off_target data_quality performance)

    assert place(view, "off_target") == {7, 1, "L"}
    assert place(view, "performance") == {1, 5, "XL"}
    assert holes(view, kinds) == 6
  end

  # Acceptance criteria (the same finding, the reorder's laying out
  # again):
  # - „Gesamtwert“ L first (the classes walk's layout after its sizes and
  #   its ↑), ↓ past „Fällig“ S, where the two cannot swap:
  #   the grid is laid out again in the new order and leaves 18 empty
  #   cells, the fewest that order allows, not 42: „Gesamtwert“ stands at
  #   column 7, so „Tops und Flops“ M takes the row under „Fällig“.
  test "a reorder that lays the grid out again leaves no hole its order does not need",
       %{conn: conn} do
    seed()

    layout = [
      %{"kind" => "total_value", "size" => "L", "col" => 1, "row" => 1},
      %{"kind" => "due", "size" => "S", "col" => 7, "row" => 1},
      %{"kind" => "movers", "size" => "M", "col" => 7, "row" => 3},
      %{"kind" => "snapshots", "size" => "S", "col" => 1, "row" => 5},
      %{"kind" => "crashes", "size" => "L", "col" => 4, "row" => 5},
      %{"kind" => "data_quality", "size" => "S", "col" => 10, "row" => 5}
    ]

    kinds = Enum.map(layout, & &1["kind"])
    view = open_editing(conn, dashboard!(layout))
    assert holes(view, kinds) == 18

    view |> element("[data-widget-kind='total_value'] [data-role='edit-down']") |> render_click()

    assert reading_order(view, kinds) == ~w(due total_value movers snapshots crashes data_quality)
    assert place(view, "total_value") == {7, 1, "L"}
    assert place(view, "movers") == {1, 3, "M"}
    assert holes(view, kinds) == 18
  end

  # User story:
  # As the operator moving a widget by keyboard or by pointer,
  # I want it to land where I put it and the others to give way,
  # so that a move onto another widget is never refused.
  #
  # Acceptance criteria:
  # - ArrowDown on „Wertentwicklung“ moves it a row down; „Crashes im
  #   Vergleich“ below it makes room, moving on beside it, said at
  #   „Wertentwicklung“ with „· 1 Widget ist nachgerückt“; ArrowUp brings
  #   it back, and nothing needs to move.
  # - A drop of „Tops und Flops“ onto „Crashes im Vergleich“ lands there
  #   and „Crashes im Vergleich“ gives way, then floats up into the gap.
  # - Only a step off the grid is refused, said at the widget, without
  #   „Rückgängig“; the bar's status line stays silent.
  test "the arrow keys and a drop arrange; only a step off the grid is refused",
       %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)

    key(view, "performance", "ArrowDown")
    assert place(view, "performance") == {1, 2, "L"}
    assert place(view, "crashes") == {7, 5, "L"}
    assert place(view, "movers") == {7, 1, "L"}
    assert moved(view) == ["crashes"]

    assert note(view, "performance") ==
             {"Wertentwicklung nach unten verschoben, Spalte 1, Zeile 2 · 1 Widget ist nachgerückt",
              true}

    key(view, "performance", "ArrowUp")
    assert place(view, "performance") == {1, 1, "L"}
    assert place(view, "crashes") == {7, 5, "L"}
    assert moved(view) == []

    key(view, "performance", "ArrowLeft")
    assert place(view, "performance") == {1, 1, "L"}

    assert note(view, "performance") ==
             {"Wertentwicklung kann nicht nach links: Es verließe das Raster.", false}

    assert bar(view) == ""

    movers = item_key(view, "movers")
    render_hook(view, "edit_place", %{"item" => movers, "col" => 7, "row" => 5})
    assert place(view, "movers") == {7, 5, "L"}
    assert place(view, "crashes") == {1, 5, "L"}

    assert note(view, "movers") ==
             {"Tops und Flops an Spalte 7, Zeile 5 gesetzt · 1 Widget ist nachgerückt", true}

    assert bar(view) == ""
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
    seed()

    forty =
      for n <- 0..39,
          do: %{
            "kind" => "due",
            "size" => "S",
            "col" => 1 + rem(n, 4) * 3,
            "row" => 1 + div(n, 4) * 2
          }

    dashboard = dashboard!(forty)
    view = open_editing(conn, dashboard)

    view |> element("[data-role='edit-add'][data-kind='snapshots']") |> render_click()
    refute has_element?(view, "[data-widget-kind='snapshots']")

    assert view
           |> document()
           |> Floki.find("#dashboard-catalogue-status[role='status'][aria-live='polite']")
           |> text() ==
             "Snapshots kann nicht hinzugefügt werden: Ein Dashboard hält höchstens 40 Widgets."

    assert notes(view) == []
    assert bar(view) == ""
  end
end
