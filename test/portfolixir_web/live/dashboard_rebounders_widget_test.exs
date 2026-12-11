defmodule PortfolixirWeb.DashboardReboundersWidgetTest do
  # „Erholer nach Crashes“ L and XL (Sprint 39 R2; ADR-0062's amendment of
  # 2026-12-08, point 2's row and point 5, and of 2026-12-10, point 4;
  # board 03 of `ux-design-2026-12-08-sprint38/`, board 02 rule 4 of
  # `ux-design-2026-12-10-sprint39/`): a column per window that has an
  # answer, up to seven rows a window, three where an L holds three
  # windows, each figure the ranking's. The page itself is driven: a
  # dashboard holds the kind at L and at XL, the crash benchmark is chosen
  # and the windows are manual ones, so each case names its windows. The
  # columns' arrangement (side by side, one under the other under a 440 px
  # tile) is measured in a browser: test/browser/dashboard_lists.js.
  #
  # async: false -- this module stores a dashboard (the count lock,
  # LockTable row 30) and chooses the crash benchmark (row 27), whose
  # groups are two; run alone, it takes both. Synthetic names and figures
  # only.
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.PreferenceCookieHelpers

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards
  alias Portfolixir.Settings
  alias PortfolixirWeb.Dashboard.Widgets.Rebounders
  alias PortfolixirWeb.Format

  # Nine funds, so a column of seven leaves two out.
  @funds 9

  defp day(offset), do: Date.add(Portfolixir.Clock.today(), offset)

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

  defp percent(nil), do: "—"

  defp percent(value),
    do:
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        Format.signed_percent(Decimal.new(value)) <> "%"
      end)

  # The windows by their start and trough (days from today). A: each
  # fund's own low on day −190; D: on −145; C: on −410; B: no fund has a
  # close from its start to its trough, so its ranking has no answer.
  @windows %{
    "A" => {-200, -180},
    "B" => {-300, -280},
    "C" => {-420, -400},
    "D" => {-150, -140}
  }

  @lows %{-410 => 70, -190 => 60, -145 => 80}

  # A close every five days, so each window's start and the end of its
  # three months have one within the ranking's seven days.
  defp days, do: Enum.reject(-430..-1//5, &(&1 in -300..-280//1))

  # Fund `i` closes at 100 + i, but on its lows (70 + i in C, 60 + 2i in
  # A, 80 + i in D): each window ranks the nine apart.
  defp close(i, -190), do: Integer.to_string(60 + 2 * i)
  defp close(i, day) when is_map_key(@lows, day), do: Integer.to_string(@lows[day] + i)
  defp close(i, _day), do: Integer.to_string(100 + i)

  # A crash benchmark that only rises (no detected window), nine held
  # funds with a low in A, C and D and none in B, and the manual windows
  # `names`, each named „Synthetic <name>“.
  defp world!(names) do
    world = base_world()
    index = create_security!(name: "Synthetic Rising Index", ticker: "SRI")
    put_quotes!(index, for(d <- days(), do: {day(d), Integer.to_string(600 + d)}))

    funds =
      for i <- 0..(@funds - 1) do
        fund = create_security!(name: "Synthetic Rebound Fund #{i + 1}", ticker: "SRF#{i}")
        put_quotes!(fund, for(d <- days(), do: {day(d), close(i, d)}))
        fund
      end

    deposit!(world, "100000", day(-430))
    for fund <- funds, do: buy!(world, fund, quantity: "10", price: "100", date: day(-425))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    for name <- names do
      {start, trough} = Map.fetch!(@windows, name)

      {:ok, window} =
        Crashes.create_manual_window(Actor.owner_ui(), %{
          "name" => "Synthetic #{name}",
          "start" => day(start),
          "trough" => day(trough)
        })

      {name, "m:#{window.id}"}
    end
    |> Map.new()
  end

  # The kind at L and at XL on one dashboard, opened in German.
  defp open!(conn) do
    {:ok, board} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Erholer",
        "layout" => [
          %{"kind" => "rebounders", "size" => "L", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "rebounders", "size" => "XL", "col" => 1, "row" => 5, "settings" => %{}}
        ]
      })

    conn = put_preference_cookie(conn, "portfolixir_locale", "de")
    {:ok, view, _html} = live(conn, "/dashboards/#{board.id}")
    render_async(view)
    view
  end

  defp tiles(view) do
    doc = view |> render() |> Floki.parse_document!()

    %{
      "L" => Floki.find(doc, "#dashboard-rebounders"),
      "XL" => Floki.find(doc, "#dashboard-rebounders-2")
    }
  end

  defp ranking(key, universe),
    do:
      api(
        "/api/v1/crashes/#{URI.encode_www_form(key)}/rankings?list=rebounders" <>
          "&universe=#{universe}&limit=7"
      )

  # Each tile's columns are `keys`, in that order, each drawing `shown`
  # (by size) rows, and each row is the ranking's at its place: the same
  # security, name and rise.
  defp assert_columns(view, keys, shown, universe \\ "held") do
    for {size, tile} <- tiles(view) do
      assert length(Floki.find(tile, "[data-role='rebounders-lists']")) == 1, size

      columns = Floki.find(tile, "[data-role='rebounders-list']")
      assert Enum.map(columns, &hd(Floki.attribute(&1, "data-key"))) == keys, size

      for column <- columns do
        key = hd(Floki.attribute(column, "data-key"))
        expected = Enum.take(ranking(key, universe)["entries"], Map.fetch!(shown, size))
        rows = Floki.find(column, "[data-role='rebounder']")
        assert length(rows) == Map.fetch!(shown, size), "#{size} #{key}: #{length(rows)} rows"

        for {row, entry} <- Enum.zip(rows, expected) do
          assert hd(Floki.attribute(row, "data-security-id")) ==
                   Integer.to_string(entry["security"]["id"])

          assert text(Floki.find(row, "bdi")) == entry["security"]["name"]

          assert text(Floki.find(row, "[data-role='rebounder-return']")) ==
                   percent(entry["return"])
        end
      end
    end
  end

  # User story (Sprint 39 R2; ADR-0062's amendment of 2026-12-08, point 2
  # „Erholer nach Crashes | L · XL“ and point 5):
  # As the operator who placed „Erholer nach Crashes“ at L or XL,
  # I want each crash window that has an answer to take a column, the
  # columns sharing the tile's whole width, each with up to seven
  # rebounders, and three where an L holds three windows,
  # so that one window fills its tile instead of 40 % of it, and every
  # rise is the ranking's.
  #
  # Acceptance criteria:
  # - One window: L and XL each draw one column of seven (nine funds
  #   answer), each row GET /api/v1/crashes/:key/rankings?list=rebounders
  #   &universe=held&limit=7's at its place.
  # - Two windows: two columns of seven at L and at XL, newest first.
  # - Three windows: three columns, three rows each at L and seven at XL.
  # - The tile's read asks the ranking for seven rows, and the widget
  #   catalogue (GET /api/v1/widgets, `source.note`) says the same seven
  #   (Sprint 39 closing act: it still said `limit=5`).
  # - An ended window's column says its span as the ranking's basis does:
  #   to three months after the window's trough (Sprint 39 closing act;
  #   „ab dem eigenen Tief“ named a span the ranking does not measure).
  test "one, two and three windows at L and XL, each row the ranking's", %{conn: conn} do
    keys = world!(["A"])
    view = open!(conn)
    assert_columns(view, [keys["A"]], %{"L" => 7, "XL" => 7})

    assert ranking(keys["A"], "held")["computation_basis"]["recovery_span"] =~
             "trough plus 3 calendar months"

    for {size, tile} <- tiles(view) do
      assert text(Floki.find(tile, "[data-role='rebounders-span']")) ==
               "bis 3 Monate nach dem Tief des Fensters",
             size
    end

    assert [%{entries: entries}] =
             Rebounders.read("held").lists

    assert length(entries) == 7

    note =
      api("/api/v1/widgets")["widgets"]
      |> Enum.find(&(&1["key"] == "rebounders"))
      |> get_in(["source", "note"])

    assert note =~ "limit=7"
    refute note =~ "limit=5"
  end

  test "two windows draw two columns of seven at L and XL", %{conn: conn} do
    keys = world!(["A", "C"])
    view = open!(conn)
    assert_columns(view, [keys["A"], keys["C"]], %{"L" => 7, "XL" => 7})
  end

  test "three windows draw three columns, three rows at L and seven at XL", %{conn: conn} do
    keys = world!(["A", "C", "D"])
    view = open!(conn)
    assert_columns(view, [keys["D"], keys["A"], keys["C"]], %{"L" => 3, "XL" => 7})
  end

  # User story (Sprint 39 R2; board 03 „Nur Fenster mit Antwort bekommen
  # eine Spalte“):
  # As the operator whose newest windows include one that no security of
  # the scope answers,
  # I want that window to draw no column, and the others to share the
  # width as if it were not there,
  # so that no empty column stands for a list the ranking does not have.
  #
  # Acceptance criteria:
  # - Windows A, B and C, B's ranking without an entry: L and XL draw A
  #   and C, seven rows each (an L holding two windows).
  # - „Katalog“ chooses one body in every tile, read over the catalogue.
  # - No ended window answered at all: the tile says no security answered,
  #   and draws no column.
  test "a window without an answer draws no column", %{conn: conn} do
    keys = world!(["A", "B", "C"])
    assert ranking(keys["B"], "held")["entries"] == []

    view = open!(conn)
    assert_columns(view, [keys["A"], keys["C"]], %{"L" => 7, "XL" => 7})

    view |> element("#dashboard-rebounders [data-universe='catalogue']") |> render_click()
    render_async(view)
    assert_columns(view, [keys["A"], keys["C"]], %{"L" => 7, "XL" => 7}, "catalogue")
  end

  test "no window with an answer says so and draws no column", %{conn: conn} do
    world!(["B"])
    view = open!(conn)

    for {_size, tile} <- tiles(view) do
      assert Floki.find(tile, "[data-role='rebounders-list']") == []

      assert text(Floki.find(tile, "[data-role='rebounders-unanswered']")) ==
               "Kein Wertpapier lieferte einen Wert."
    end
  end
end
