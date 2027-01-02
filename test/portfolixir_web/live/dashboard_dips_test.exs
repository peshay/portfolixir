defmodule PortfolixirWeb.DashboardDipsTest do
  # „Dips im Vergleich“ on a dashboard: each tile's own switches and heads and
  # the read they ask, against GET /api/v1/crashes/comparison. What a cell, a
  # head and the foot say is test/portfolixir_web/dashboard/widgets/dips_test.exs;
  # the presses in a browser, the keyboard and the widths are
  # test/browser/dashboard_dips_test.exs.
  # async: false -- two serialised groups: the modules that create dashboards
  # (`Portfolixir.LockTable` row 30) and those that choose the crash benchmark
  # (row 27), and a module has one group.
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.CrashFixtures, only: [falls_world!: 0]

  import Portfolixir.DashboardFixtures,
    only: [crash_kinds_as_dips_layout: 1, dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures, only: [day: 1, view!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @large "#dashboard-dips "
  @extra "#dashboard-dips-2 "

  setup %{conn: conn} do
    world = falls_world!()
    dashboard = dashboard!("Dips", stacked([{"dips", "L"}, {"dips", "XL"}]))

    {:ok,
     Map.merge(world, %{view: open(conn, "/dashboards/#{dashboard.id}"), dashboard: dashboard})}
  end

  defp press(view, selector) do
    view |> element(selector) |> render_click()
    settle(view)
  end

  defp pick(tile, field, value),
    do: tile <> "[data-role='dips-#{field}'] [phx-value-to='#{value}']"

  defp column(tile, by), do: tile <> "[data-role='dips-head'] [phx-value-by='#{by}']"

  # The names drawn under the benchmark's, and the first figure of each row.
  defp names(view, tile),
    do: view |> document() |> texts(tile <> "[data-role='dips-row'] [data-name-slot]")

  defp newest(view, tile) do
    for cell <- view |> document() |> Floki.find(tile <> "[data-role='dips-row']"),
        do: cell |> Floki.find("[data-role='dips-cell']") |> hd() |> text()
  end

  defp compared(query) do
    read = api_data("/api/v1/crashes/comparison?windows=6&" <> query)
    {Enum.map(read["rows"], & &1["security"]["name"]), read}
  end

  # User story (Sprint 44 W1; board ux-design-2027-01-01-sprint44/01 ①):
  # As the operator with „Dips im Vergleich“ twice on one dashboard,
  # I want the falls in one and the recoveries in the other, each over the
  # securities and from the depth I chose for it,
  # so that the two questions stand side by side.
  #
  # Acceptance criteria:
  # - „Gefallen · Erholt“ stands in both heads; the other two switches in the
  #   head at XL and in the ⋯ menu at L, where a press sends the focus back to
  #   the menu's button.
  # - Each switch turns its own tile alone, which then reads
  #   GET /api/v1/crashes/comparison's answer for its depth, its securities
  #   and its view's count.
  # - A value no switch offers, or a tile that is not there, changes nothing.
  test "each tile has its own switches and the read they ask", %{view: view, keys: keys} do
    for {tile, where} <- [{@large, ".widget__menu "}, {@extra, ".widget__switch "}],
        field <- ~w(depth universe) do
      assert has_element?(view, tile <> ".widget__switch [data-role='dips-mode']")
      assert has_element?(view, tile <> where <> "[data-role='dips-#{field}']")

      assert view |> document() |> Floki.find(tile <> "[data-role='dips-#{field}']") |> length() ==
               1
    end

    {fallen, _read} = compared("universe=held&min_depth=dip&order=fell_less")
    assert {names(view, @large), names(view, @extra)} == {fallen, fallen}

    press(view, pick(@extra, "mode", "recovery"))
    press(view, pick(@extra, "universe", "catalogue"))

    {recovered, read} = compared("universe=catalogue&min_depth=dip&order=back_first")
    assert "Synthetic Outsider" in recovered
    assert names(view, @extra) == recovered

    first = read["rows"] |> Enum.map(&hd(&1["cells"])) |> Enum.map(& &1["rise"])
    assert [_ | _] = rises = Enum.reject(first, &is_nil/1)

    for rise <- rises,
        do:
          assert(
            Enum.any?(newest(view, @extra), &(&1 =~ Format.signed_percent(Decimal.new(rise))))
          )

    assert names(view, @large) == fallen
    assert attribute(view, pick(@large, "mode", "fall"), "aria-pressed") == "true"

    press(view, pick(@large, "depth", "crash"))
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["widget-menu-dips"]})

    assert view
           |> document()
           |> Floki.find(@large <> "th[data-key]")
           |> Floki.attribute("data-key") ==
             [keys.sixth, keys.fourth, keys.second]

    assert view |> document() |> Floki.find(@extra <> "th[data-key]") |> length() == 6

    before = render(view)

    for params <- [
          %{"item" => "dips", "field" => "mode", "to" => "elsewhere"},
          %{"item" => "dips", "field" => "elsewhere", "to" => "fall"},
          %{"item" => "dips-3", "field" => "mode", "to" => "recovery"}
        ],
        do: render_click(view, "dips_pick", params)

    for by <- ["elsewhere", "d:0:2001-01-01"],
        do: render_click(view, "dips_sort", %{"item" => "dips", "by" => by})

    assert render(view) == before
  end

  # User story (Sprint 44 W1):
  # As the operator asking which holding stood best in one certain fall,
  # I want to press that fall's head and have the rows in its order,
  # so that the market's row stays on top and mine rank under it.
  #
  # Acceptance criteria:
  # - A head is a button in its column's head, which says with `aria-sort`
  #   which order the rows have; the order is the comparison's `order`, never
  #   one the page makes of a rounded figure.
  # - In „Erholt“ a second press on a fall sorts by the days until back.
  # - A status line says the order after a press, and nothing before one.
  # - The benchmark's row stays first; the switch to the other view keeps the
  #   fall the rows are sorted by.
  test "a pressed head gives the rows the comparison's order", %{view: view, keys: keys} do
    status = @extra <> "[data-role='dips-status']"

    sorted = fn ->
      for head <- view |> document() |> Floki.find(@extra <> "th[aria-sort]"),
          do:
            {head |> Floki.attribute("data-key") |> List.first(),
             head |> Floki.attribute("aria-sort") |> hd()}
    end

    assert sorted.() == [{nil, "descending"}]
    assert text(view, status) == ""

    fifth = Format.month(day(-700))

    for {press, order, aria, said} <- [
          {{"by", keys.sixth}, "return:#{keys.sixth}", {keys.sixth, "descending"},
           "Autumn, the highest return"},
          {{"by", "name"}, "name", {nil, "ascending"}, "by name"},
          {{"mode", "recovery"}, "name", {nil, "ascending"}, "by name"},
          {{"by", keys.sixth}, "rise:#{keys.sixth}", {keys.sixth, "descending"},
           "Autumn, the highest rise"},
          {{"by", keys.sixth}, "days_back:#{keys.sixth}", {keys.sixth, "ascending"},
           "the fewest days until back"},
          {{"by", keys.fifth}, "rise:#{keys.fifth}", {keys.fifth, "descending"}, fifth},
          {{"by", "count"}, "back_first", {nil, "descending"}, "Back first"}
        ] do
      case press do
        {"by", by} -> press(view, column(@extra, by))
        {"mode", mode} -> press(view, pick(@extra, "mode", mode))
      end

      {names, read} = compared("universe=held&min_depth=dip&order=" <> order)
      assert {order, names(view, @extra)} == {order, names}
      assert {order, sorted.()} == {order, [aria]}
      assert text(view, status) =~ said

      assert text(view, @extra <> "[data-role='dips-reference'] [data-name-slot]") ==
               read["benchmark"]["name"]
    end

    assert names(view, @large) == elem(compared("universe=held&min_depth=dip&order=fell_less"), 0)
  end

  # User story (Sprint 44 W1; ADR-0062's amendment of 2027-01-01, point 3):
  # As the operator who reads the recoveries every day,
  # I want „Ansicht merken“ to keep the table and the falls I chose, per tile,
  # so that each opens with them on every device, and a short look at the
  # other view changes nothing.
  #
  # Acceptance criteria:
  # - Where the switches show the kept view no „Ansicht merken“ is drawn; a
  #   switch away draws it, beside the switches at XL and in the ⋯ menu at L,
  #   and stores nothing.
  # - A press stores `mode` and `depth` beside the item's other settings; the
  #   button leaves, a status line says what the tile opens with, the focus
  #   goes to the switch or back to ⋯, and a new page opens with it. The
  #   securities and the order are not kept.
  # - The full size keeps the view of its tile.
  # - On the view a tile opens with anyway a press removes the two settings,
  #   and no other.
  test "„Ansicht merken“ keeps each tile's own view, a switch alone nothing", %{conn: conn} do
    everything = view!("Synthetic Everything", :all)
    [large, extra] = stacked([{"dips", "L"}, {"dips", "XL"}])
    scoped = %{"view_id" => everything.id}
    dashboard = dashboard!("Gemerkt", [Map.put(large, "settings", scoped), extra])
    path = "/dashboards/#{dashboard.id}"
    view = open(conn, path)
    keep = "[data-role='keep-view']"

    stored = fn -> Enum.map(Repo.reload!(dashboard).layout, & &1["settings"]) end

    shown = fn view, tile ->
      for field <- ~w(mode depth),
          do:
            attribute(
              view,
              tile <> "[data-role='dips-#{field}'] [aria-pressed='true']",
              "phx-value-to"
            )
    end

    refute has_element?(view, keep)
    press(view, pick(@extra, "mode", "recovery"))
    press(view, pick(@extra, "universe", "catalogue"))
    press(view, pick(@large, "depth", "crash"))
    assert has_element?(view, @extra <> ".widget__switch " <> keep, "Keep view")
    assert has_element?(view, @large <> ".widget__menu " <> keep)
    refute has_element?(view, @large <> ".widget__switch " <> keep)
    assert stored.() == [scoped, %{}]

    press(view, @extra <> ".widget__switch " <> keep)

    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-dips-mode-recovery-2" | _]})

    assert text(view, @extra <> "[data-role='keep-view-status'][role='status']") ==
             "View kept: the widget opens with “Recovered”, “From 5%”."

    press(view, @large <> ".widget__menu " <> keep)
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["widget-menu-dips" | _]})
    refute has_element?(view, keep)

    fell = Map.merge(scoped, %{"mode" => "fall", "depth" => "crash"})
    assert stored.() == [fell, %{"mode" => "recovery", "depth" => "dip"}]

    fresh = open(conn, path)
    assert shown.(fresh, @large) == ~w(fall crash)
    assert shown.(fresh, @extra) == ~w(recovery dip)
    assert attribute(fresh, pick(@extra, "universe", "held"), "aria-pressed") == "true"
    refute has_element?(fresh, keep)

    full = open(conn, path <> "?full=dips")
    assert shown.(full, @large) == ~w(fall crash)
    press(full, pick(@large, "depth", "dip"))
    press(full, @large <> ".widget__switch " <> keep)
    assert stored.() == [scoped, %{"mode" => "recovery", "depth" => "dip"}]
    refute has_element?(full, keep)
  end

  # User story (Sprint 44 W2):
  # As the operator who enlarges the tile,
  # I want the full size in the view and the order I left the tile in,
  # so that I go on reading where I was.
  #
  # Acceptance criteria:
  # - „Vergrößern“ draws every fall in the tile's view and order, and a fall
  #   the tile does not show sorts there.
  # - Back in the tile, whose falls do not hold that one, the rows have the
  #   count's order again.
  test "the full size goes on in the tile's view and order", %{view: view, keys: keys} do
    order = fn order ->
      read =
        api_data(
          "/api/v1/crashes/comparison?windows=20&universe=held&min_depth=dip&order=" <> order
        )

      Enum.map(read["rows"], & &1["security"]["name"])
    end

    falls = fn -> view |> document() |> Floki.find(@large <> "th[data-key]") |> length() end

    press(view, column(@large, keys.fifth))
    press(view, "#widget-full-open-dips")
    assert falls.() == 7
    assert names(view, @large) == order.("return:" <> keys.fifth)

    press(view, column(@large, keys.first))
    assert names(view, @large) == order.("return:" <> keys.first)
    assert attribute(view, @large <> "th[data-key='#{keys.first}']", "aria-sort") == "descending"

    press(view, "#widget-full-close-dips")
    assert falls.() == 3
    assert names(view, @large) == order.("fell_less")
    assert attribute(view, @large <> "th.dips-table__count", "aria-sort") == "descending"
  end

  # Acceptance criteria:
  # - A tile that takes a removed one's place opens in its own stored view and
  #   order, not with the switches of the one that stood there.
  test "a tile that takes a removed one's place opens as it is kept", %{
    view: view,
    dashboard: dashboard,
    keys: keys
  } do
    first = names(view, @large)
    press(view, pick(@large, "mode", "recovery"))
    press(view, pick(@large, "universe", "catalogue"))
    press(view, column(@large, keys.fifth))

    press(view, "#dashboard-edit-start")
    press(view, "#dashboard-edit-remove-1")
    press(view, "#dashboard-edit-done")

    assert [%{"size" => "XL"}] = Repo.reload!(dashboard).layout
    assert attribute(view, pick(@large, "mode", "fall"), "aria-pressed") == "true"
    assert attribute(view, pick(@large, "universe", "held"), "aria-pressed") == "true"
    assert names(view, @large) == first
    refute has_element?(view, "[data-role='keep-view']")
  end

  # Acceptance criteria:
  # - The page stands before the comparison is read: the tile is a busy
  #   placeholder until then, and a page opened in German draws it all.
  test "the comparison loads after the page", %{conn: conn} do
    dashboard = dashboard!("Dips later", stacked([{"dips", "XL"}]))
    html = conn |> get("/dashboards/#{dashboard.id}") |> html_response(200)

    assert attribute(html, @large <> "[data-role='dips-skeleton']", "aria-busy") == "true"
    refute html =~ "dips-table"
  end

  # User story (Sprint 44 W3; ADR-0062's amendment of 2027-01-01, point 2):
  # As the operator whose dashboard held the crashes compared and the
  # rebounders before the update,
  # I want to open it and find a tile in each place,
  # so that I go on reading where I read before.
  #
  # Acceptance criteria:
  # - The layout the migration leaves (test/portfolixir/seeded_upgrade/
  #   dashboards_dips_test.exs) is drawn with every tile: the former crashes
  #   open in „Gefallen“, the former rebounders in „Erholt“, over the view
  #   each item names.
  test "a dashboard that held both former kinds draws every tile", %{conn: conn} do
    %{id: id} = view!("Kern", [])
    dashboard = dashboard!("Before", crash_kinds_as_dips_layout(id))
    view = open(conn, "/dashboards/#{dashboard.id}")
    settle(view)

    assert view |> document() |> Floki.attribute("[data-widget-kind]", "data-widget-kind") ==
             ~w(snapshots due dips dips dips)

    for {tile, mode, rows} <- [
          {"#dashboard-dips ", "recovery", 0},
          {"#dashboard-dips-2 ", "fall", 1},
          {"#dashboard-dips-3 ", "recovery", 0}
        ] do
      assert view
             |> document()
             |> attribute(tile <> "[data-role='dips-mode'] .is-active", "phx-value-to") == mode

      assert has_element?(view, tile <> "[data-role='dips-table']") == rows > 0
    end
  end
end
