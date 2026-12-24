defmodule PortfolixirWeb.DashboardSnapshotWidgetsTest do
  # The tile „Snapshots“ and the sections „Vergleich gegen einen Snapshot“
  # and „Snapshot-Liste“ on a dashboard: each figure is its route's, and
  # Wealth's tab draws the sections with the same modules. A snapshot is made
  # and deleted on the tab: snapshots_live_test.exs. The positions a
  # comparison leaves out are
  # test/portfolixir/portfolios/snapshot_comparison_test.exs.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      open: 2,
      settle: 1,
      signed_percent: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios.Snapshots
  alias PortfolixirWeb.Format

  @comparison "#dashboard-snapshot-comparison "
  @list "#dashboard-snapshot-list "

  # The pages are read in German, so the figures are written so.
  setup %{conn: conn} do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    %{conn: german(conn)}
  end

  defp date(iso), do: iso |> Date.from_iso8601!() |> Format.date()

  # A depot bought into 200 days back, its quotes since.
  defp world! do
    world = base_world(name: "Snapshots")
    deposit!(world, "10000", day(-200))
    alpha = create_security!(name: "Alpha Werke")
    beta = create_security!(name: "Beta Linien")
    buy!(world, alpha, quantity: "40", price: "100", date: day(-190))
    buy!(world, beta, quantity: "20", price: "50", date: day(-100))

    put_quotes!(alpha, [{day(-190), "100"}, {day(-150), "104"}, {day(-60), "98"}, {day(0), "112"}])

    put_quotes!(beta, [{day(-100), "50"}, {day(-60), "55"}, {day(0), "51"}])
    world
  end

  defp snapshot!(name, days_back, attrs \\ %{}) do
    {:ok, snapshot} =
      Snapshots.create_snapshot(
        Actor.owner_ui(),
        Map.merge(%{name: name, as_of: day(-days_back)}, attrs)
      )

    snapshot
  end

  defp comparison(world, snapshot),
    do: api_data("/api/v1/portfolios/#{world.portfolio.id}/snapshots/#{snapshot.id}/comparison")

  # User story (Wealth's polish list #1366, line R-047, among others):
  # As the operator who keeps the tab „Snapshots“ as a dashboard,
  # I want the comparison and the list as widgets,
  # so that the newest snapshot's comparison stands on my dashboard as
  # the tab shows it, and a name in the list picks another, each figure
  # the API's, printed as every other figure is.
  #
  # Acceptance criteria:
  # - The comparison compares the newest snapshot: its real TTWROR and
  #   the frozen return equal GET
  #   /api/v1/portfolios/:id/snapshots/:id/comparison's, and its scope line
  #   names it; the table's two returns are that series' index less one, with
  #   a sign and a comma. The tab draws the same figures and the same table.
  # - The list's rows are GET /api/v1/snapshots' in its order, each
  #   name, scope and as-of date as the tab lists them; the compared one is
  #   marked „Im Vergleich“. It carries no row menu and no form:
  #   „Neuer Snapshot →“ leads to the tab, which keeps them.
  # - A click on the older name makes the comparison compare it, its
  #   figures the route's for that snapshot; nothing is stored.
  test "compare the newest snapshot, list every one, and a name picks the one compared", %{
    conn: conn
  } do
    world = world!()
    older = snapshot!("Vor dem Umbau", 150)
    newest = snapshot!("Nach dem Umbau", 60)

    stored =
      dashboard!("Snapshots", stacked([{"snapshot_comparison", "row"}, {"snapshot_list", "row"}]))

    view = open(conn, "/")
    tab = conn |> open("/snapshots") |> document()
    route = comparison(world, newest)

    figures = fn page ->
      for role <- ~w(kpi-real kpi-frozen),
          do: text(page, @comparison <> "[data-role='#{role}'] strong")
    end

    page = document(view)

    assert figures.(page) == [
             signed_percent(route["real_ttwror"]),
             signed_percent(route["snapshot_return"])
           ]

    assert text(page, @comparison <> "[data-role='comparison-scope']") =~ "Nach dem Umbau"
    assert Floki.find(page, @comparison <> ".widget__foot a") == []

    for role <- ~w(kpi-real kpi-frozen comparison-basis comparison-table) do
      assert text(tab, "[data-role='snapshot-comparison'] [data-role='#{role}']") ==
               text(page, @comparison <> "[data-role='#{role}']"),
             role
    end

    series = Map.new(route["series"], &{date(&1["date"]), &1})
    rows = Floki.find(page, @comparison <> "[data-role='comparison-table'] tbody tr")
    assert rows != []

    for row <- rows do
      [on, _value, frozen, real] = texts(row, "td")
      point = Map.fetch!(series, on)

      assert {on, frozen, real} ==
               {on, since_start(point["snapshot_indexed"]), since_start(point["real_indexed"])}
    end

    listed = api_data("/api/v1/snapshots")["snapshots"]
    rows = Floki.find(page, @list <> "[data-role='snapshot-row']")

    assert Enum.map(rows, &text(&1, "[data-role='snapshot-select']")) ==
             Enum.map(listed, & &1["name"])

    for {row, snapshot} <- Enum.zip(rows, listed),
        do: assert(text(row) =~ date(snapshot["as_of"]))

    assert tab
           |> Floki.find("[data-role='snapshot-row']")
           |> Enum.map(&(&1 |> texts("td") |> Enum.take(3))) == Enum.map(rows, &texts(&1, "td"))

    assert text(hd(rows), "[data-role='in-comparison']") == "Im Vergleich"

    assert Floki.find(page, @list <> ":is([data-role='snapshot-kebab'], .row-actions, form)") ==
             []

    assert has_element?(view, @list <> "a[href='/snapshots?form=new'][data-role='snapshot-new']")

    view |> element(@list <> "[data-role='snapshot-select']", "Vor dem Umbau") |> render_click()
    page = view |> settle() |> document()
    route = comparison(world, older)

    assert figures.(page) == [
             signed_percent(route["real_ttwror"]),
             signed_percent(route["snapshot_return"])
           ]

    assert text(page, @comparison <> "[data-role='comparison-scope']") =~ "Vor dem Umbau"
    assert length(Floki.find(page, @list <> "[data-role='in-comparison']")) == 1

    assert Dashboards.get_dashboard(stored.id).lock_version == stored.lock_version
    assert length(Snapshots.list_snapshots()) == 2
  end

  defp since_start(nil), do: "—"
  defp since_start(indexed), do: indexed |> Decimal.new() |> Decimal.sub(1) |> signed_percent()

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who froze one view,
  # I want the comparison to name that view beside the snapshot,
  # so that I read whose holdings were frozen.
  #
  # Acceptance criteria:
  # - The newest snapshot is frozen on the view „Alles drin“: the
  #   comparison's scope line names it and the snapshot, and its real
  #   TTWROR is GET /api/v1/portfolios/:id/snapshots/:id/comparison's.
  test "a snapshot of a view names the view beside the snapshot", %{conn: conn} do
    world = world!()
    frozen = snapshot!("Ansicht eingefroren", 30, %{view_id: view!("Alles drin", :all).id})
    dashboard!("Snapshots", stacked([{"snapshot_comparison", "row"}]))
    view = open(conn, "/")

    scope = text(view, @comparison <> "[data-role='comparison-scope']")
    assert scope =~ "Ansicht eingefroren"
    assert scope =~ "Alles drin"

    assert text(view, @comparison <> "[data-role='kpi-real'] strong") ==
             signed_percent(comparison(world, frozen)["real_ttwror"])
  end

  # User story:
  # As the operator who has made no snapshot yet,
  # I want each widget to say so and lead to the tab's form,
  # so that none waits for a comparison that cannot come.
  #
  # Acceptance criteria (since Sprint 42 L1, ADR-0062's amendment of
  # 2026-12-17, point 3): „Neuer Snapshot →“ of „Snapshot-Liste“, and of
  # „Snapshots“ while no snapshot exists, leads to `/snapshots?form=new`,
  # the page with its form open (snapshots_form_address_test.exs).
  test "without a snapshot both sections say so, the list and the tile lead to the form", %{
    conn: conn
  } do
    deposit!(base_world(), "100", day(-10))

    dashboard!(
      "Snapshots",
      stacked([{"snapshot_comparison", "row"}, {"snapshot_list", "row"}, {"snapshots", "S"}])
    )

    view = open(conn, "/")

    for section <- [@comparison, @list],
        do: assert(text(view, section) =~ "Noch keine Snapshots.")

    assert has_element?(view, @list <> "a[href='/snapshots?form=new']")

    link = "#dashboard-snapshots [data-role='snapshots-compare']"
    assert attribute(view, link, "href") == "/snapshots?form=new"
    assert text(view, link) == "Neuer Snapshot →"
  end

  # User story (Sprint 34 C2 and C4):
  # As the operator reading the tile „Snapshots“,
  # I want its date, its count and the change since to be the snapshots'
  # list and comparison the agent reads,
  # so that the widget shows what the Snapshots page compares.
  #
  # Acceptance criteria:
  # - At S and at M the figure is real_ttwror of GET
  #   /api/v1/portfolios/:id/snapshots/:id/comparison for the newest of GET
  #   /api/v1/snapshots; the line names its day and ends in the count at S
  #   and in the snapshot's name at M.
  # - „Vergleichen →“ opens the newest snapshot's comparison.
  test "the tile draws the return since the newest snapshot, its day and how many there are", %{
    conn: conn
  } do
    world = world!()
    newest = snapshot!("Nach dem Umbau", 60)
    snapshot!("Vor dem Umbau", 150)
    view = tiles!(conn)

    for {tile, role, last} <- [
          {"#dashboard-snapshots ", "count", "letzter von 2"},
          {"#dashboard-snapshots-2 ", "name", "Nach dem Umbau"}
        ] do
      line = tile <> "[data-slot='line'] "

      assert text(view, tile <> "[data-slot='figure']") ==
               signed_percent(comparison(world, newest)["real_ttwror"])

      assert text(view, line <> "[data-role='snapshots-latest']") == Format.date(newest.as_of)
      assert text(view, line <> "[data-role='snapshots-#{role}']") == last
      refute has_element?(view, tile <> "[data-form='compact']")

      assert attribute(view, tile <> "[data-role='snapshots-compare']", "href") ==
               "/snapshots?snapshot=#{newest.id}"
    end
  end

  # User story:
  # As the operator whose newest snapshot was taken before the first booking,
  # I want the tile to lead with its day,
  # so that a return that does not exist is not promised by an empty figure.
  #
  # Acceptance criteria:
  # - Where the comparison answers no `real_ttwror`, the day is the figure and
  #   the line says no „seitdem“, at S and at M.
  test "the tile of a snapshot without a return since leads with its day", %{conn: conn} do
    world = world!()
    early = snapshot!("Vor der ersten Einzahlung", 600)
    assert comparison(world, early)["real_ttwror"] == nil
    view = tiles!(conn)

    for tile <- ["#dashboard-snapshots ", "#dashboard-snapshots-2 "] do
      assert text(view, tile <> "[data-slot='figure']") == Format.date(early.as_of)
      refute text(view, tile <> "[data-slot='line']") =~ "seitdem"
    end
  end

  defp tiles!(conn) do
    dashboard!("Snapshots", stacked([{"snapshots", "S"}, {"snapshots", "M"}]))
    open(conn, "/")
  end
end
