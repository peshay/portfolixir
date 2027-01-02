defmodule PortfolixirWeb.DashboardPageTest do
  # The dashboard page as a frame: which dashboard an address opens, what the
  # shipped template withholds, the widgets' order and place, and whose view a
  # widget reads. What stands across the Overview's widgets is
  # dashboard_test.exs, the period dashboard_period_test.exs, the edit mode
  # dashboard_edit_test.exs.
  # group: :dashboards -- „Anpassen“ creates a dashboard, which takes the
  # count lock, and a test stores the default view, one row for the instance
  # (`Portfolixir.LockTable` rows 30 and 27).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, dashboard!: 3, item: 4, item: 5, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [bucket!: 1, holding_world!: 0, sell!: 3, view!: 2, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, heard: 2, open: 2, settle: 1, text: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Journal
  alias Portfolixir.Settings
  alias PortfolixirWeb.Format

  @title "#app-topbar-title .topbar-title-text"
  @banner "[data-role='template-banner']"
  @scope "[data-role='dashboard-scope-name']"

  # What a write would leave: the stored dashboards and their journal.
  defp stored,
    do: {Dashboards.list_dashboards(), Journal.list_entries(resource_type: "dashboard")}

  # The total under a scope's name, as the valuation routes answer it.
  defp total(name, scope \\ "") do
    data = api_data("/api/v1#{scope}/valuation?include_positions=false")
    "#{name} #{Format.money(Decimal.new(data["total_with_cash"]))} EUR"
  end

  defp drawn_total(view, uid \\ ""),
    do: view |> heard("#dashboard-wealth-card" <> uid) |> List.first()

  defp foot(view, uid \\ ""),
    do: text(view, "#dashboard-wealth#{uid} [data-role='widget-scope']")

  # User story (ADR-0062 §2, §4; ADR-0022's amendment of 2026-11-21, point 4):
  # As the operator opening the app on a fresh instance,
  # I want the shipped „Überblick“ shown read-only, with „Anpassen“ to make it
  # mine,
  # so that I see the dashboard at once and nothing is stored until I ask.
  #
  # Acceptance criteria:
  # - `/` shows the template under its title, with the banner that says what it
  #   is; a widget's menu offers „Anpassen“ where a stored dashboard's pins.
  # - It draws no pin, no „Bearbeiten“, no name field and no delete, and each
  #   of their events sent all the same opens nothing and stores nothing.
  # - A read never writes: with every background read landed, no dashboard and
  #   no journal entry stand, before any event is sent.
  test "a fresh instance shows the template read-only and stores nothing", %{conn: conn} do
    holding_world!()
    view = conn |> german() |> open("/")
    assert stored() == {[], []}

    assert text(view, @title) == "Überblick"
    assert text(view, @banner) =~ "Vorlage · mitgeliefert, nur lesend"
    assert has_element?(view, "[data-role='customize']", "Anpassen")
    menu = "[data-widget-kind='performance'] [data-role='widget-menu']"
    assert text(view, menu <> " [data-role='menu-customize']") =~ "Anpassen"

    for {withheld, event, params} <- [
          {"[data-role='pin-menu']", "pin_period", %{"index" => "4", "period" => "max"}},
          {"[data-role='edit-start']", "edit_start", %{}},
          {"#dashboard-edit-name", "edit_name", %{"name" => "Meins"}},
          {"#dashboard-delete", "ask_delete_dashboard", %{}},
          {"#delete-preview-confirm", "confirm_delete_preview",
           %{"kind" => "dashboard", "id" => "1"}}
        ] do
      refute has_element?(view, withheld), withheld
      render_click(view, event, params)
      refute has_element?(view, "#dashboard-edit-name, #delete-preview-dialog"), event
      assert {event, stored()} == {event, {[], []}}
    end
  end

  # User story (ADR-0062 §4):
  # As the operator who wants the Overview arranged their own way,
  # I want „Anpassen“ to copy the template into a dashboard of mine,
  # so that I can change it while the template stays as shipped.
  #
  # Acceptance criteria:
  # - One dashboard is stored, the template's layout under its title, journaled
  #   once under the UI's actor.
  # - The page opens the copy at its own address, without the banner.
  test "„Anpassen“ copies the template and opens the copy", %{conn: conn} do
    holding_world!()
    conn = german(conn)
    view = open(conn, "/")

    assert {:error, {:live_redirect, %{to: to}}} =
             view |> element("[data-role='customize']") |> render_click()

    {:ok, template} = Templates.fetch("overview")

    assert {[%{name: "Überblick"} = copy], [%{actor_type: :owner_ui, operation: :create}]} =
             stored()

    assert copy.layout == Enum.map(template.layout, &Map.put_new(&1, "settings", %{}))
    assert to == "/dashboards/#{copy.id}"

    view = open(conn, to)
    assert text(view, @title) == "Überblick"
    refute has_element?(view, @banner)
  end

  # User story (ADR-0062 §2):
  # As the operator with dashboards of my own,
  # I want `/` to open the first by its place in the menu and
  # `/dashboards/:id` the one I name,
  # so that my first dashboard is where the Overview was.
  #
  # Acceptance criteria:
  # - `/` opens the dashboard at the lowest position, not the one stored first.
  # - An id opens its own; an unknown one, or none, leads to `/`.
  test "stored dashboards open by position and by id", %{conn: conn} do
    holding_world!()
    [alpha, beta] = for name <- ~w(Alpha Beta), do: dashboard!(name, stacked([{"due", "S"}]))
    {:ok, _} = Dashboards.reposition_dashboard(Actor.owner_ui(), beta.id, 1)
    {:ok, _} = Dashboards.reposition_dashboard(Actor.owner_ui(), alpha.id, 2)

    view = open(conn, "/")
    assert text(view, @title) == "Beta"
    refute has_element?(view, @banner)

    assert conn |> open("/dashboards/#{alpha.id}") |> text(@title) == "Alpha"

    for id <- [beta.id + 1000, "nope"] do
      assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, "/dashboards/#{id}")
    end
  end

  # User story (ADR-0062 §3 and its amendment of 2026-12-10, point 5):
  # As the operator reading the dashboard,
  # I want every widget in its frame, in the order the layout reads (row, then
  # column) and at its place on the grid,
  # so that the wide grid, the columns below it and a screen reader meet the
  # widgets in one order.
  #
  # Acceptance criteria:
  # - One frame per item of the template, in that order, each with its size,
  #   column and row, and the units it takes on the grid of two: the two S that
  #   follow one another one each, every other item two.
  # - Each has a heading and a ⋯ menu; the kinds of the first Overview an ⓘ.
  test "the template's items are widgets in reading order, placed on the grid", %{conn: conn} do
    world = holding_world!()
    sell!(world, world.security, quantity: "2", price: "130", date: ~D[2026-02-10])
    view = open(conn, "/")

    {:ok, template} = Templates.fetch("overview")
    items = Enum.sort_by(template.layout, &{&1["row"], &1["col"]})
    frames = view |> document() |> Floki.find("[data-role='dashboard-grid'] > [data-widget-kind]")
    units = ~w(2 1 1 2 2 2 2 2 2 2 2)

    assert for(
             frame <- frames,
             do: for(name <- ~w(widget-kind size col row units), do: data(frame, name))
           ) ==
             for(
               {item, units} <- Enum.zip(items, units),
               do:
                 Enum.map([item["kind"], item["size"], item["col"], item["row"], units], &"#{&1}")
             )

    for {frame, item} <- Enum.zip(frames, items), kind = item["kind"] do
      [style] = Floki.attribute(frame, "style")
      assert style =~ "--widget-col: #{item["col"]};", kind
      assert style =~ "--widget-row: #{item["row"]};", kind
      assert [_heading] = Floki.find(frame, ".widget__head h2"), kind
      assert [_menu] = Floki.find(frame, "[data-role='widget-menu']"), kind

      if kind in ~w(total_value data_quality off_target movers sale_review),
        do: assert([_] = Floki.find(frame, ".widget__head [data-role='section-info']"), kind)
    end
  end

  defp data(frame, name), do: frame |> Floki.attribute("data-" <> name) |> List.first()

  # User story (ADR-0062 §1 and its amendment of 2026-11-25, point 4; I61):
  # As the operator with a dashboard made for one view and a widget that reads
  # another,
  # I want each widget to read the view it was given, wherever I open the
  # dashboard from, and the page to say when that view is gone,
  # so that no widget shows another scope's figure unnamed.
  #
  # Acceptance criteria:
  # - The dashboard's own view is read before the address's: its total and name
  #   are that view's, the bar names it as the dashboard's own and offers no
  #   other. An item's own view is read before the dashboard's.
  # - An item whose view was deleted reads the dashboard's and says so in its
  #   footer; a dashboard whose view was deleted reads the default, says so
  #   above the widgets, and offers the views again.
  test "an item's own view is read first, then the dashboard's, then the address's",
       %{conn: conn} do
    world = holding_world!()
    own = view_over!([world.depot], [])
    items = view!("Items", :all)

    layout = [
      item("total_value", "S", 1, 1),
      item("total_value", "S", 4, 1, %{"view_id" => items.id})
    ]

    board = dashboard!("Own view", layout, own.id)

    path = "/dashboards/#{board.id}?scope=total"
    scoped = total(own.name, "/views/#{own.id}")
    refute scoped == total(own.name)

    view = open(conn, path)
    assert drawn_total(view) == scoped
    assert foot(view) == "View " <> own.name
    assert drawn_total(view, "-2") == total(items.name)
    assert foot(view, "-2") == "View " <> items.name
    assert text(view, @scope) =~ own.name
    assert has_element?(view, "[data-role='dashboard-scope-own']")
    refute has_element?(view, "#dashboard-scope nav")

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), items)
    view = open(conn, path)
    assert drawn_total(view, "-2") == scoped
    assert foot(view, "-2") == "Its view no longer exists · reads #{own.name}"

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), own)
    view = open(conn, path)
    assert drawn_total(view) == total("Everything")

    assert text(view, "[data-role='dashboard-scope-dangling']") =~
             "This dashboard's own view no longer exists · reads Everything"

    assert has_element?(view, "#dashboard-scope nav")
  end

  # User story (ADR-0024):
  # As the operator looking at the dashboard through another view,
  # I want the scope above the widgets to pick it for this address only,
  # so that a link can open the dashboard on a view and my default stays.
  #
  # Acceptance criteria:
  # - With a default view set, `?scope=<id>` reads the view it names, named
  #   above the widgets and in them; the scope's „Everything“ reads everything;
  #   an id that names no view reads the default and says so.
  # - Neither changes the default view, nor stores a dashboard.
  test "the scope above the widgets is read from the address, never stored", %{conn: conn} do
    world = holding_world!()
    mine = view_over!([world.depot], [])
    whole = view!("Whole", :all)
    :ok = Settings.set_default_view(Actor.owner_ui(), mine.id)
    dashboard!("Board", stacked([{"total_value", "S"}]))
    before = stored()
    gone = "[data-role='dashboard-scope-gone']"

    view = open(conn, "/?scope=#{whole.id}")
    assert text(view, @scope) =~ whole.name
    assert drawn_total(view) == total(whole.name)

    view |> element("[data-scope='total']") |> render_click()
    settle(view)
    assert text(view, @scope) =~ "Everything"
    assert drawn_total(view) == total("Everything")
    refute has_element?(view, gone)

    view = open(conn, "/?scope=#{whole.id + 1000}")
    assert text(view, gone) == "The selected view no longer exists · reads #{mine.name}"
    assert text(view, @scope) =~ mine.name
    assert drawn_total(view) == total(mine.name, "/views/#{mine.id}")
    assert {Settings.default_view_id(), stored()} == {mine.id, before}
  end

  # User story (fix round, matches-nothing views; #1620):
  # As a local portfolio maintainer whose view's only included bucket was
  # deleted,
  # I want the dashboard's bar to say that the view matches no account,
  # so that a total of 0 reads as a definition to mend, not as missing data.
  #
  # Acceptance criteria:
  # - It stands whoever names the view: the address, my default or the
  #   dashboard itself; and leads to the page of the views.
  # - A view that covers an account, and Everything, say nothing of it.
  test "a dashboard on a view that matches no account says so", %{conn: conn} do
    world = holding_world!()
    covering = view_over!([world.depot], [])
    bucket = bucket!("Orphan")
    empty = view!("Empty", [bucket])
    {:ok, _bucket} = Buckets.delete_bucket(Actor.owner_ui(), bucket)
    dashboard!("Board", stacked([{"total_value", "S"}]))
    own = dashboard!("Own", stacked([{"total_value", "S"}]), empty.id)
    note = "[data-role='dashboard-scope-empty'][role='status']"

    for path <- ["/?scope=#{empty.id}", "/dashboards/#{own.id}"] do
      view = open(conn, path)

      assert text(view, note) ==
               "#{empty.name} matches no account: its buckets are empty or no longer assigned. " <>
                 "Edit views",
             path

      assert attribute(view, note <> " a", "href") == "/buckets"
    end

    for path <- ["/?scope=#{covering.id}", "/?scope=total"],
        do: refute(conn |> open(path) |> has_element?(note), path)

    :ok = Settings.set_default_view(Actor.owner_ui(), empty.id)
    assert conn |> open("/") |> has_element?(note)
  end

  # User story (#1358):
  # As the owner who trusts the browser walks,
  # I want the page to say it is busy while any background read runs,
  # so that a walk never leaves the page, and ends its test, with a read
  # running.
  #
  # Acceptance criteria:
  # - The grid is marked busy on the first paint, and not once all have landed.
  test "the grid is busy while a background read runs", %{conn: conn} do
    holding_world!()
    board = dashboard!("Quality", stacked([{"data_quality", "S"}]))
    grid = "[data-role='dashboard-grid']"

    {:ok, view, painted} = live(conn, "/dashboards/#{board.id}")
    assert attribute(painted, grid, "aria-busy") == "true"
    view |> settle()
    assert attribute(view, grid, "aria-busy") == nil
  end
end
