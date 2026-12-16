defmodule PortfolixirWeb.DashboardFullSizeTest do
  # Sprint 41 F2 (idea I67; plan Lane F; ADR-0062's amendment of
  # 2026-12-13, the addition of 2026-12-15, point 6; board 04 A): a
  # widget's full size opens in place. „Vergrößern“ in the head of every
  # item that is not a „Zeile“ opens the dashboard's address with the item
  # named (`?full=<kind><n>`), and the dashboard draws that item alone,
  # over the grid's whole width, in its kind's full form
  # (`Widgets.full_form/1`), under the dashboard's period and view as the
  # tile had them. „Verkleinern“, Esc and back return; nothing is stored
  # and nothing is journaled. Synthetic data only.
  #
  # group: :dashboards -- every module that creates a dashboard joins it
  # (the create's count lock, `Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal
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

  defp doc(view), do: view |> render() |> Floki.parse_document!()

  defp tiles(view), do: Floki.find(doc(view), "#dashboard-grid > .dashboard-widget")

  defp attr(nodes, name), do: nodes |> Floki.attribute(name) |> List.first()

  defp seed do
    world = base_world()
    today = Clock.today()
    fresh = create_security!(name: "Fresh Co", ticker: "FRS")
    deposit!(world, "5000", Date.add(today, -400))
    buy!(world, fresh, quantity: "10", price: "100", date: Date.add(today, -380))

    put_quotes!(fresh, [
      {Date.add(today, -100), "110"},
      {Date.add(today, -1), "120"},
      {today, "125"}
    ])

    world
  end

  # „Gesamtwert“ S, pinned to YTD; „Wertentwicklung“ S, following the
  # dashboard; „Wertentwicklung“ as a „Zeile“ under them, and „Tops und
  # Flops“ L, whose head holds its window's switch.
  @layout [
    %{
      "kind" => "total_value",
      "size" => "S",
      "col" => 1,
      "row" => 1,
      "settings" => %{"period" => "ytd"}
    },
    %{"kind" => "performance", "size" => "S", "col" => 4, "row" => 1},
    %{"kind" => "performance", "size" => "row", "col" => 1, "row" => 3},
    %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 4}
  ]

  defp dashboard! do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Voll", "layout" => @layout})

    dashboard
  end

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
    dashboard = dashboard!()
    before = journal()
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)

    assert length(tiles(view)) == 4
    assert has_element?(view, "#widget-full-open-total_value[aria-label='Enlarge “Total value”']")
    assert has_element?(view, "#widget-full-open-performance[aria-label='Enlarge “Return”']")

    # Before ⋯, in the head.
    [head] = Floki.find(doc(view), "#dashboard-wealth > .widget__head")

    roles =
      head
      |> Floki.find("[data-role='widget-full'], [data-role='widget-menu']")
      |> Enum.map(&attr([&1], "data-role"))

    assert roles == ["widget-full", "widget-menu"]

    # An S tile's ⋯ opens it too: on the 12-column grid its head has no
    # room for the icon, which yields there (app.css).
    assert has_element?(
             view,
             "#dashboard-wealth [data-role='widget-menu'] #widget-full-menu-total_value",
             "Enlarge"
           )

    # So does ⋯ of a head with a switch („Tops und Flops“ L's window),
    # where the icon yields by touch on the grid.
    assert has_element?(view, "#widget-full-menu-movers", "Enlarge")
    refute has_element?(view, "#widget-full-menu-performance-2")

    # A „Zeile“ has none.
    [row] =
      Enum.filter(
        tiles(view),
        &(attr([&1], "data-widget-kind") == "performance" and attr([&1], "data-size") == "row")
      )

    assert Floki.find(row, "[data-role='widget-full']") == []

    view |> element("#widget-full-open-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?full=total_value")
    render_async(view)

    assert [tile] = tiles(view)
    assert attr([tile], "data-widget-kind") == "total_value"
    assert attr([tile], "data-size") == "L"
    assert attr([tile], "data-full") == "true"
    assert attr([tile], "style") =~ "--widget-col: 1; --widget-row: 1; --widget-w: 12;"
    assert attr(Floki.find(doc(view), "#dashboard-grid"), "data-full") == "total_value"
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
    dashboard = dashboard!()
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?period=3m")
    render_async(view)

    view |> element("#widget-full-open-total_value") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?period=3m&full=total_value")
    render_async(view)

    valuation = api("/api/v1/valuation?include_positions=false")
    ytd = api("/api/v1/performance?period=ytd")
    page = doc(view)

    assert text(Floki.find(page, "#dashboard-wealth [data-slot='figure'] [data-count-digits]")) ==
             Format.money(Decimal.new(valuation["total_with_cash"]))

    assert text(Floki.find(page, "#dashboard-wealth [data-slot='line']")) ==
             Format.signed_percent(Decimal.new(ytd["ttwror"])) <> "% TTWROR · YTD"

    render_patch(view, "/dashboards/#{dashboard.id}?period=3m")
    view |> element("#widget-full-open-performance") |> render_click()
    assert_patch(view, "/dashboards/#{dashboard.id}?period=3m&full=performance")
    render_async(view)

    {:ok, params} = Dashboards.Widgets.source_params("performance", "3m", Clock.today())
    three = api("/api/v1/performance?" <> URI.encode_query(params))
    [tile] = tiles(view)
    assert attr([tile], "data-size") == "row"

    assert text(Floki.find(tile, "[data-form='wide'] [data-role='period-badge'] strong")) ==
             Format.signed_percent(Decimal.new(three["ttwror"])) <> "%"

    assert text(Floki.find(tile, "[data-form='wide'] [data-role='period-badge-money']")) =~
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
    dashboard = dashboard!()

    for missing <- ~w(due performance-3 performance-2 total_value-2) do
      {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?full=#{missing}")
      render_async(view)
      assert length(tiles(view)) == 4, missing
      assert attr(Floki.find(doc(view), "#dashboard-grid"), "data-full") == nil
    end

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?full=total_value")
    render_async(view)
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
    {:ok, template, _html} = live(conn, "/")
    render_async(template)
    [first | _rest] = Floki.find(doc(template), "#dashboard-grid [data-role='widget-full']")
    "widget-full-open-" <> key = attr([first], "id")
    template |> element("#widget-full-open-#{key}") |> render_click()
    assert_patch(template, "/?full=#{key}")
    assert [tile] = tiles(template)
    assert attr([tile], "data-full") == "true"
    assert Dashboards.list_dashboards() == []
    assert journal() == before
  end

  # User story (Sprint 41 first slice; plan F3: „the full size of
  # „Wertentwicklung nach Kategorien“ is the owner's example: it opens the
  # section at the level „Kategorien““; board 04 ②):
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

    layout = [
      %{"kind" => "performance", "size" => "XL", "col" => 1, "row" => 1},
      %{"kind" => "performance", "size" => "S", "col" => 1, "row" => 5}
    ]

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Kategorien", "layout" => layout})

    pressed = fn view ->
      doc(view)
      |> Floki.find(".segmented-control__option[aria-pressed='true']")
      |> Enum.map(
        &(Floki.attribute(&1, "phx-value-level") ++ Floki.attribute(&1, "phx-value-mode"))
      )
      |> List.flatten()
      |> Enum.sort()
    end

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?full=performance&locale=de")
    render_async(view)
    assert [tile] = tiles(view)
    assert attr([tile], "data-size") == "row"
    assert pressed.(view) == ["category", "value"]

    render_click(view, "performance_level", %{"level" => "security", "item" => ""})
    render_async(view)
    assert pressed.(view) == ["security", "value"]

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?full=performance-2&locale=de")
    render_async(view)
    assert [_tile] = tiles(view)
    assert pressed.(view) == ["total", "ttwror"]
  end

  # User story (Sprint 41 F3, the rest: plan Lane F, „A full form that is
  # a size's content (a kind with no section) is arranged as that size is
  # in the one-column class, its plot at the full size's height“; board
  # 04 A):
  # As the operator enlarging a sized widget,
  # I want its full size as high as its content, nothing of it cut,
  # so that the full size shows all that the size shows on a phone.
  #
  # Acceptance criteria:
  # - The full size of a sized form („Tops und Flops“ L, „Gesamtwert“ at
  #   its L) stands on one row of the grid that is as high as its content
  #   (`--grid-zeile`, the row a „Zeile“ stands on), not on its size's
  #   fixed rows of 7rem.
  # - It holds every row its tile holds on the dashboard.
  # (Its arrangement, nothing cut and its plot's height are the browser's:
  # `dashboard_widths.js`.)
  test "a sized full form stands on one row as high as its content", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)

    rows = fn tile -> length(Floki.find(tile, "li, tbody > tr, .widget-row")) end
    [movers] = Floki.find(doc(view), "#dashboard-grid > [data-widget-kind='movers']")

    for {key, size} <- [{"movers", "L"}, {"total_value", "L"}] do
      {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?full=#{key}")
      render_async(view)
      assert [tile] = tiles(view)
      assert attr([tile], "data-size") == size
      assert attr([tile], "style") =~ "--widget-row: 1; --widget-w: 12; --widget-h: 1;", key

      assert attr(Floki.find(doc(view), "#dashboard-grid"), "style") ==
               "--dashboard-rows: repeat(1, var(--grid-zeile)) [unit];",
             key

      if key == "movers", do: assert(rows.(tile) == rows.(movers) and rows.(tile) > 0)
    end
  end

  # User story (Sprint 41 closing act, group F correctness lens, finding 1):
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

    layout = [%{"kind" => "performance", "size" => "XL", "col" => 1, "row" => 1}]

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Benchmark", "layout" => layout})

    {:ok, view, _html} =
      live(
        conn,
        "/dashboards/#{dashboard.id}?period=3m&scope=total&full=performance&locale=de" <>
          "&benchmark[]=rate:3&benchmark_order=rate:3&benchmark_rate=3"
      )

    render_async(view)
    assert [form] = Floki.find(doc(view), "#dashboard-grid form[data-role='benchmark-form']")
    assert attr([form], "action") == "/dashboards/#{dashboard.id}"

    hidden =
      form
      |> Floki.find("input[type='hidden'][data-role='benchmark-kept']")
      |> Enum.map(&{attr([&1], "name"), attr([&1], "value")})

    assert Enum.sort(hidden) == [
             {"full", "performance"},
             {"locale", "de"},
             {"period", "3m"},
             {"scope", "total"}
           ]
  end

  # User story (Sprint 41 closing act, group F correctness lens, finding 2):
  # As the operator handed an address that asks for the edit with the
  # catalogue open and names a full size,
  # I want the page to open the edit,
  # so that an address made of two requests never breaks the page.
  #
  # Acceptance criteria:
  # - `?edit=catalogue&full=total_value` mounts and opens the edit mode
  #   with the catalogue open and every widget drawn, no full size.
  # - The address drops both requests in one patch (replace), its other
  #   pairs kept.
  test "an address asking for the edit and a full size opens the edit", %{conn: conn} do
    seed()
    dashboard = dashboard!()

    {:ok, view, _html} =
      live(conn, "/dashboards/#{dashboard.id}?period=3m&edit=catalogue&full=total_value")

    assert has_element?(view, "[data-role='dashboard-grid'][data-editing='true']")
    assert has_element?(view, "#dashboard-catalogue.is-open")
    assert length(tiles(view)) == 4
    assert attr(Floki.find(doc(view), "#dashboard-grid"), "data-full") == nil
    # The page's address, as the language switch links back to it.
    assert attr(Floki.find(doc(view), "#locale-de"), "href") ==
             "/dashboards/#{dashboard.id}?period=3m&locale=de"
  end
end
