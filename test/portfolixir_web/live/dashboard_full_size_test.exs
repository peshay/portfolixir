defmodule PortfolixirWeb.DashboardFullSizeTest do
  # A widget's full size opens in place (ADR-0062's amendment of
  # 2026-12-13, the addition of 2026-12-15, point 6): „Vergrößern“ in the
  # head of every item that is not a „Zeile“ opens the dashboard's address
  # with the item named (`?full=<kind><n>`), and the dashboard draws that
  # item alone, over the grid's whole width, in its kind's full form
  # (`Widgets.full_form/1`), under the dashboard's period and view as the
  # tile had them. „Verkleinern“, Esc and back return; nothing is stored
  # and nothing is journaled. How it is arranged, that it is as high as its
  # content and that nothing of it is cut is measured by
  # test/browser/dashboard_widths_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4, item: 5]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, settle: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal
  alias PortfolixirWeb.Format

  # The widgets the grid draws, one node each.
  defp tiles(view), do: view |> document() |> Floki.find("#dashboard-grid > .dashboard-widget")

  defp attr(node, name), do: node |> Floki.attribute(name) |> List.first()

  # What the grid names as enlarged, `nil` for none.
  defp full(view), do: attribute(view, "#dashboard-grid", "data-full")

  defp seed do
    world = base_world()
    today = Clock.today()
    fresh = create_security!(name: "Fresh Co", ticker: "FRS")
    deposit!(world, "5000", Date.add(today, -400))
    buy!(world, fresh, quantity: "10", price: "100", date: Date.add(today, -380))

    put_quotes!(fresh, [
      {Date.add(today, -369), "105"},
      {Date.add(today, -100), "110"},
      {Date.add(today, -1), "120"},
      {today, "125"}
    ])
  end

  # „Gesamtwert“ S, pinned to YTD; „Wertentwicklung“ S, following the
  # dashboard; „Wertentwicklung“ as a „Zeile“ under them, and „Tops und
  # Flops“ L.
  defp board!,
    do:
      dashboard!("Voll", [
        item("total_value", "S", 1, 1, %{"period" => "ytd"}),
        item("performance", "S", 4, 1),
        item("performance", "row", 1, 3),
        item("movers", "L", 1, 4)
      ])

  defp journal, do: Journal.list_entries(resource_type: "dashboard")

  # User story:
  # As the operator looking at a widget on my dashboard,
  # I want „Vergrößern“ in its head to show it alone in its full size, in
  # place, and „Verkleinern“ or back to bring me to the dashboard at it,
  # so that I see more of a widget without leaving the dashboard or
  # changing its layout.
  #
  # Acceptance criteria:
  # - Every item that is not a „Zeile“ has „Vergrößern“ in its head before
  #   ⋯, named for its widget, and an S tile or a head with a switch also
  #   as ⋯'s first entry (where its head has no room for the icon); a
  #   „Zeile“ has none.
  # - The click opens the dashboard's address with the item named
  #   (`?full=total_value`), and the page holds exactly one widget: that
  #   item, at its kind's full form (L for „Gesamtwert“), over the grid's
  #   whole width, with „Verkleinern“ in its head.
  # - The layout, its lock_version and the journal are unchanged.
  # - „Verkleinern“ opens the dashboard's address again, every widget is
  #   back, and the focus goes to the item's „Vergrößern“ (an S tile's ⋯
  #   where its icon yields); Esc and the browser's back (the address
  #   without `full`) do the same.
  test "„Vergrößern“ opens one widget in its full form, „Verkleinern“ and back return",
       %{conn: conn} do
    seed()
    dashboard = board!()
    dips = dashboard!("Dips", [item("dips", "L", 1, 1)])
    before = journal()
    view = open(conn, "/dashboards/#{dashboard.id}")

    assert length(tiles(view)) == 4
    assert has_element?(view, "#widget-full-open-total_value[aria-label='Enlarge “Total value”']")
    assert has_element?(view, "#widget-full-open-performance[aria-label='Enlarge “Return”']")

    # Before ⋯, in the head.
    head = node!(view, "#dashboard-wealth > .widget__head")

    assert head
           |> Floki.find("[data-role='widget-full'], [data-role='widget-menu']")
           |> Enum.map(&attr(&1, "data-role")) == ["widget-full", "widget-menu"]

    # An S tile's ⋯ opens it too: on the 12-column grid its head has no
    # room for the icon, which yields there (app.css).
    assert has_element?(
             view,
             "#dashboard-wealth [data-role='widget-menu'] #widget-full-menu-total_value",
             "Enlarge"
           )

    # So does ⋯ of a head with a switch („Dips im Vergleich“'s), where the
    # icon yields by touch on the grid; an L's without one does not.
    switched = open(conn, "/dashboards/#{dips.id}")
    assert has_element?(switched, "#widget-full-menu-dips", "Enlarge")
    refute has_element?(view, "#widget-full-menu-movers")
    refute has_element?(view, "#widget-full-menu-performance-2")

    # A „Zeile“ has none.
    zeile =
      node!(view, "#dashboard-grid > [data-widget-kind='performance'][data-size='row']")

    assert Floki.find(zeile, "[data-role='widget-full']") == []

    view |> element("#widget-full-open-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?full=total_value")
    settle(view)

    assert [tile] = tiles(view)
    assert attr(tile, "data-widget-kind") == "total_value"
    assert attr(tile, "data-size") == "L"
    assert attr(tile, "data-full") == "true"
    assert attr(tile, "style") =~ "--widget-col: 1; --widget-row: 1; --widget-w: 12;"
    assert full(view) == "total_value"
    assert has_element?(view, "#widget-full-close-total_value[aria-label='Shrink “Total value”']")
    refute has_element?(view, "[data-role='widget-full'][href*='full=']")
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["widget-full-close-total_value"]})

    stored = Dashboards.get_dashboard(dashboard.id)
    assert stored.layout == dashboard.layout
    assert stored.lock_version == dashboard.lock_version
    assert journal() == before

    view |> element("#widget-full-close-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}")
    assert length(tiles(view)) == 4

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["widget-full-open-total_value", "widget-menu-total_value"]
    })

    # Esc, as „Verkleinern“, while no menu is open.
    view |> element("#widget-full-open-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?full=total_value")
    view |> element("#dashboard-full-escape") |> render_keydown(%{"key" => "Escape"})
    assert_patch(view, "/dashboards/#{dashboard.id}")
    assert length(tiles(view)) == 4

    # Back: the address without `full`, from the full size.
    view |> element("#widget-full-open-performance") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?full=performance")
    assert [_one] = tiles(view)
    render_patch(view, "/dashboards/#{dashboard.id}")
    assert length(tiles(view)) == 4

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["widget-full-open-performance", "widget-menu-performance"]
    })

    assert journal() == before
    assert Dashboards.get_dashboard(dashboard.id).lock_version == dashboard.lock_version
  end

  # User story:
  # As the operator enlarging a widget,
  # I want its full size to show the figures its tile showed, under the
  # same period and view,
  # so that a larger look never shows another answer than the tile.
  #
  # Acceptance criteria:
  # - On the dashboard at 3M, „Gesamtwert“ pinned to YTD opens at its L
  #   with the total of GET /api/v1/valuation and the TTWROR of GET
  #   /api/v1/performance?period=ytd: the pin stays pinned.
  # - „Wertentwicklung“ S, following the dashboard, opens its section
  #   („Zeile“) with the TTWROR and the result of the performance read for
  #   3M, the range the registry spans for it, and the period kept in the
  #   address.
  test "the full size draws the tile's period and view, a pin kept", %{conn: conn} do
    seed()
    dashboard = board!()
    view = open(conn, "/dashboards/#{dashboard.id}?period=3m")

    view |> element("#widget-full-open-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?period=3m&full=total_value")
    page = view |> settle() |> document()

    valuation = api_data("/api/v1/valuation?include_positions=false")
    ytd = api_data("/api/v1/performance?period=ytd")

    assert text(
             page,
             "#dashboard-wealth [data-slot='figure'] [data-role='total-digits'] .whole-amount__exact"
           ) ==
             Format.money(Decimal.new(valuation["total_with_cash"]))

    assert text(page, "#dashboard-wealth [data-slot='line']") ==
             Format.signed_percent(Decimal.new(ytd["ttwror"])) <> "% TTWROR · YTD"

    render_patch(view, "/dashboards/#{dashboard.id}?period=3m")
    view |> element("#widget-full-open-performance") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?period=3m&full=performance")
    settle(view)

    {:ok, params} = Dashboards.Widgets.source_params("performance", "3m", Clock.today())
    three = api_data("/api/v1/performance?" <> URI.encode_query(params))
    [tile] = tiles(view)
    assert attr(tile, "data-size") == "row"

    assert text(tile, "[data-form='wide'] [data-role='period-badge-return']") ==
             Format.signed_percentage(Decimal.new(three["ttwror"]))

    assert text(tile, "[data-form='wide'] [data-role='period-badge-money']") =~
             Format.signed_decimal(Decimal.new(three["result"]), 2)
  end

  # User story:
  # As the operator,
  # I want the full size only where it means something,
  # so that an address or a mode never shows me a half state.
  #
  # Acceptance criteria:
  # - An address that names an item the layout does not hold (another
  #   kind, a second item that is not there, a „Zeile“) opens the
  #   dashboard as it is.
  # - While the dashboard is edited no „Vergrößern“ is offered; opening
  #   the edit from the full size draws every widget and drops `full` from
  #   the address.
  # - A template's dashboard, which is read-only, opens a full size too,
  #   and stores nothing.
  test "an unknown item, the edit mode and a template", %{conn: conn} do
    seed()
    dashboard = board!()

    view = open(conn, "/dashboards/#{dashboard.id}?full=due")

    for missing <- ~w(due performance-3 performance-2 total_value-2) do
      render_patch(view, "/dashboards/#{dashboard.id}?full=#{missing}")
      assert {length(tiles(view)), full(view)} == {4, nil}, missing
    end

    render_patch(view, "/dashboards/#{dashboard.id}?full=total_value")
    assert [_one] = tiles(view)
    render_click(view, "edit_start", %{})
    assert_patch(view, "/dashboards/#{dashboard.id}")
    assert length(tiles(view)) == 4
    refute has_element?(view, "[data-role='widget-full']")

    # The address asked while editing draws the edit, not the full size.
    render_patch(view, "/dashboards/#{dashboard.id}?full=total_value")
    assert length(tiles(view)) == 4
    refute has_element?(view, "[data-role='widget-full']")

    Dashboards.delete_dashboard(Actor.owner_ui(), dashboard.id)
    before = journal()
    template = open(conn, "/")

    [first | _rest] =
      template |> document() |> Floki.find("#dashboard-grid [data-role='widget-full']")

    "widget-full-open-" <> key = attr(first, "id")
    template |> element("#widget-full-open-#{key}") |> render_click()
    assert_patch(template, "/?full=#{key}")
    assert [tile] = tiles(template)
    assert attr(tile, "data-full") == "true"
    assert Dashboards.list_dashboards() == []
    assert journal() == before
  end

  # User story:
  # As the operator enlarging „Wertentwicklung nach Kategorien“ (XL),
  # I want its full size to open at the level and series the tile draws,
  # so that the plot I enlarged is the one I see, with its table under it.
  #
  # Acceptance criteria:
  # - The full size of „Wertentwicklung“ XL opens the section at the level
  #   „Kategorien“ and the series „Wert (EUR)“, both pressed.
  # - The full size of „Wertentwicklung“ S opens it at „Gesamt“ and
  #   „% (TTWROR)“, as a „Zeile“ opens.
  # - A level picked at the full size is kept while it stays open.
  test "the full size of „Wertentwicklung nach Kategorien“ opens at its level and series",
       %{conn: conn} do
    seed()

    dashboard =
      dashboard!("Kategorien", [
        item("performance", "XL", 1, 1),
        item("performance", "S", 1, 5)
      ])

    pressed = fn view ->
      view
      |> document()
      |> Floki.find(
        ":is([data-role='chart-series'], [data-role='performance-level']) [aria-pressed='true']"
      )
      |> Enum.flat_map(
        &(Floki.attribute(&1, "phx-value-to") ++ Floki.attribute(&1, "phx-value-mode"))
      )
      |> Enum.sort()
    end

    view = open(conn, "/dashboards/#{dashboard.id}?full=performance")
    assert [tile] = tiles(view)
    assert attr(tile, "data-size") == "row"
    assert pressed.(view) == ["category", "value"]

    view
    |> element("[data-role='performance-level'] button[phx-value-to='security']")
    |> render_click()

    settle(view)
    assert pressed.(view) == ["security", "value"]

    view = open(conn, "/dashboards/#{dashboard.id}?full=performance-2")
    assert [_tile] = tiles(view)
    assert pressed.(view) == ["total", "ttwror"]
  end

  # User story:
  # As the operator enlarging a widget that has no section,
  # I want its full size to show every row its largest tile shows,
  # so that a look at the whole never holds less than the grid.
  #
  # Acceptance criteria:
  # - „Tops und Flops“ L opens at L with the rows its tile drew, the price
  #   returns' and the contributions'.
  test "a sized full form draws every row its tile draws", %{conn: conn} do
    seed()
    dashboard = board!()
    view = open(conn, "/dashboards/#{dashboard.id}")
    rows = fn -> texts(view, "#dashboard-movers [data-role='movers-row']") end
    drawn = rows.()
    assert length(drawn) == 2

    render_patch(view, "/dashboards/#{dashboard.id}?full=movers")
    settle(view)
    assert [tile] = tiles(view)
    assert attr(tile, "data-size") == "L"
    assert rows.() == drawn
  end

  # User story:
  # As the operator who enlarged „Wertentwicklung“ and picks a benchmark,
  # I want „Anwenden“ to keep me at the full size, under the period and
  # view I chose,
  # so that applying a benchmark does not drop me back on the grid.
  #
  # Acceptance criteria:
  # - The picker's GET form carries the page address's other pairs as
  #   hidden inputs: `full`, `period`, `scope` and any other pair the page
  #   keeps (`locale`), each once.
  # - It carries none of the address's benchmark pairs again (`benchmark[]`,
  #   `benchmark_order`, `benchmark_rate`): the form's own fields set them.
  test "the benchmark picker at the full size keeps the full size, period and scope",
       %{conn: conn} do
    seed()

    dashboard = dashboard!("Benchmark", [item("performance", "XL", 1, 1)])

    view =
      open(
        conn,
        "/dashboards/#{dashboard.id}?period=3m&scope=total&full=performance&locale=de" <>
          "&benchmark[]=rate:3&benchmark_order=rate:3&benchmark_rate=3"
      )

    form = node!(view, "#dashboard-grid form[data-role='benchmark-form']")
    assert attr(form, "action") == "/dashboards/#{dashboard.id}"

    hidden =
      form
      |> Floki.find("input[type='hidden'][data-role='benchmark-kept']")
      |> Enum.map(&{attr(&1, "name"), attr(&1, "value")})

    assert Enum.sort(hidden) == [
             {"full", "performance"},
             {"locale", "de"},
             {"period", "3m"},
             {"scope", "total"}
           ]
  end

  # User story:
  # As the operator handed an address that asks for the edit with „Widget
  # hinzufügen“ open and names a full size,
  # I want the page to open the edit,
  # so that an address made of two requests never breaks the page.
  #
  # Acceptance criteria:
  # - `?edit=catalogue&full=total_value` mounts and opens the edit mode
  #   with that dialog open and every widget drawn, no full size.
  # - The address drops both requests in one patch (replace), its other
  #   pairs kept.
  test "an address asking for the edit and a full size opens the edit", %{conn: conn} do
    seed()
    dashboard = board!()

    {:ok, view, _html} =
      live(conn, "/dashboards/#{dashboard.id}?period=3m&edit=catalogue&full=total_value")

    assert has_element?(view, "[data-role='dashboard-grid'][data-editing='true']")
    assert has_element?(view, "#widget-add")
    assert length(tiles(view)) == 4
    assert full(view) == nil
    # The page's address, as the language switch links back to it.
    assert attribute(view, "#locale-de", "href") ==
             "/dashboards/#{dashboard.id}?period=3m&locale=de"
  end

  # User story (ADR-0062's second amendment of 2027-01-01, point 5; #1620):
  # As the operator whose old link names one section of a page that became a
  # dashboard,
  # I want the dashboard to open at that section,
  # so that I do not search it under four others.
  #
  # Acceptance criteria:
  # - `?full=` naming a „Zeile“, which is its full size already, draws the
  #   whole dashboard and, once its reads have landed, asks the browser once
  #   to bring that section into the window.
  # - The dashboard's first widget, a widget drawn alone, an address without
  #   `full` and one that names no widget of it ask for nothing.
  test "an address that names a „Zeile“ opens the dashboard at it", %{conn: conn} do
    seed()

    %{id: id} =
      dashboard!("Zeilen", [
        item("external_flows", "row", 1, 1),
        item("costs", "row", 1, 2),
        item("total_value", "S", 1, 3)
      ])

    view = open(conn, "/dashboards/#{id}?full=costs")
    assert length(tiles(view)) == 3
    assert full(view) == nil

    target = "#dashboard-grid > [data-widget-kind='costs'][data-row='2']"
    assert_push_event(view, "focus-into-view", %{first: ^target, arrival: true})
    refute_push_event(view, "focus-into-view", %{arrival: true}, 0)

    for query <- ["?full=external_flows", "?full=total_value", "", "?full=income"] do
      other = open(conn, "/dashboards/#{id}" <> query)
      refute_push_event(other, "focus-into-view", %{arrival: true}, 0)
    end
  end
end
