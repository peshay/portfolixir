defmodule PortfolixirWeb.Api.V1.DashboardControllerTest do
  # The widget catalogue and the dashboards over the API (FR-60; ADR-0062 §1,
  # §2, §3, §8, §11): GET /api/v1/widgets, GET /api/v1/dashboards, GET
  # /api/v1/dashboards/:id (a stored dashboard, or a template as
  # template:<key>), POST, PUT, PATCH and DELETE (with dry_run). What a layout
  # may hold is layout_test.exs, each write's rules are writes_test.exs, a
  # dashboard's own view is own_scope_test.exs; here is what the API makes of
  # them.
  #
  # group: :dashboards -- every module that creates a dashboard joins it
  # (the create's count lock, `Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, fill_menu!: 1, item: 4, item: 5]
  import Portfolixir.WorldFixtures, only: [view!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Journal
  alias Portfolixir.Periods

  defp entries, do: Journal.list_entries(resource_type: "dashboard", order: :asc)

  # The answer to `method` on `path` with the dashboard's `fields`: its body.
  defp send_dashboard(conn, method, path, fields, status) do
    conn
    |> api_conn()
    |> dispatch(@endpoint, method, path, %{"dashboard" => fields})
    |> json_response(status)
  end

  # --- the catalogue -------------------------------------------------------

  # User story (ADR-0062 §1, §8):
  # As the agent the operator runs,
  # I want the widget catalogue as one read,
  # so that I can compose a dashboard without reading the code.
  #
  # Acceptance criteria:
  # - GET /api/v1/widgets answers every registered kind in the registry's
  #   order, each with its key, its English title and its title key (the
  #   msgid and its context), its group, its sizes, its source (routes, the
  #   context function, the note), its period rule ("none", or the periods
  #   it answers, the source's parameter, its values, the trailing ranges
  #   and the translated ones), its scope, its compact flag and, since
  #   Sprint 41 F1, its full form (what its full size draws); since
  #   Sprint 34 C1 „Datenqualität“, „Fällig“, „Abseits des Ziels“ and
  #   „Tops und Flops“ take M.
  # - It answers the groups with their titles, the grid (12 columns, the
  #   highest row, the item cap and each grid size's columns and rows; full
  #   is the full size, opened in place, never placed), the dashboard
  #   periods and their default, and the two limits (50 dashboards, a name
  #   of 60 characters).
  # - It takes no parameter: one answers 422 naming it.
  test "the catalogue answers every kind and the rules a layout is checked against", %{
    conn: conn
  } do
    %{"data" => data} = conn |> api_conn() |> get("/api/v1/widgets") |> json_response(200)

    assert Enum.map(data["widgets"], & &1["key"]) == Widgets.keys()

    movers = Enum.find(data["widgets"], &(&1["key"] == "movers"))

    assert movers == %{
             "key" => "movers",
             "title" => "Tops and flops",
             "title_key" => %{"context" => "widget kind", "msgid" => "Tops and flops"},
             "group" => "performance",
             "sizes" => ["S", "M", "L"],
             "source" => %{
               "routes" => ["GET /api/v1/movers", "GET /api/v1/views/:view_id/movers"],
               "function" => "Portfolixir.Portfolios.Performance.Movers.read/3",
               "note" => nil
             },
             # The period vocabulary's fixed keys, the keyed year, and
             # what each is translated to.
             "period" => %{
               "periods" => Periods.keys(),
               "param" => "window",
               "values" => %{
                 "1d" => "day",
                 "1w" => "week",
                 "1m" => "month",
                 "3m" => "quarter",
                 "6m" => "quarter",
                 "1y" => "1y",
                 "3y" => "1y",
                 "5y" => "1y",
                 "max" => "1y",
                 "mtd" => "month",
                 "prev_month" => "month",
                 "qtd" => "quarter",
                 "prev_quarter" => "quarter",
                 "q1" => "quarter",
                 "q2" => "quarter",
                 "q3" => "quarter",
                 "q4" => "quarter",
                 "ytd" => "ytd",
                 "prev_year" => "1y"
               },
               "ranges" => [],
               "years" => [],
               "keyed" => %{"year:YYYY" => "1y"},
               "spans" => [
                 %{"window" => "day", "up_to_days" => 1},
                 %{"window" => "week", "up_to_days" => 7},
                 %{"window" => "month", "up_to_days" => 31},
                 %{"window" => "quarter", "up_to_days" => 184}
               ],
               "spans_else" => "1y",
               "translated" => (Periods.keys() -- ~w(ytd 1y)) ++ ["year:YYYY", "saved:<id>"]
             },
             "scope" => "view",
             "compact" => true,
             # Sprint 41 F1 (idea I67): its largest size, as it has no „Zeile“.
             "full_form" => "L"
           }

    # ADR-0062's amendment of 2026-12-03, points 1 and 6 (Sprint 34 C1):
    # four kinds gain an M, which takes the list their desk S drew.
    sizes = Map.new(data["widgets"], &{&1["key"], &1["sizes"]})
    assert sizes["data_quality"] == ["S", "M", "L"]
    assert sizes["due"] == ["S", "M"]
    assert sizes["off_target"] == ["S", "M", "L"]
    assert sizes["movers"] == ["S", "M", "L"]

    crashes = Enum.find(data["widgets"], &(&1["key"] == "crashes"))
    assert crashes["period"] == "none"
    assert crashes["scope"] == "none"

    for kind <- data["widgets"] do
      {:ok, registered} = Widgets.fetch(kind["key"])
      assert kind["title"] == registered.title
      assert kind["sizes"] == registered.sizes
      assert kind["source"]["routes"] == registered.source.routes
      # Sprint 41 F1: what the kind's full size draws, one of its sizes.
      assert kind["full_form"] == Widgets.full_form(kind["key"])
      assert kind["full_form"] in kind["sizes"]
      assert Enum.all?(kind["source"]["routes"], &String.starts_with?(&1, "GET /api/v1/"))
    end

    assert data["groups"] == [
             %{"key" => "overview", "title" => "Overview"},
             %{"key" => "performance", "title" => "Performance"},
             %{"key" => "allocation", "title" => "Allocation"},
             %{"key" => "risk", "title" => "Risk"},
             %{"key" => "analyses", "title" => "Analyses"},
             # Sprint 42 T1: the tab „Steuern“'s sections.
             %{"key" => "tax", "title" => "Taxes"}
           ]

    assert data["grid"]["columns"] == 12
    assert data["grid"]["max_row"] == 200
    assert data["grid"]["max_items"] == 40

    # Sprint 32 E4: Apple's families, each named, rows of a fixed height,
    # and the rule each kind's sizes are read against.
    assert data["grid"]["sizes"] == %{
             "S" => %{"columns" => 3, "rows" => 2, "family" => "small", "height" => "fixed"},
             "M" => %{"columns" => 6, "rows" => 2, "family" => "medium", "height" => "fixed"},
             "L" => %{"columns" => 6, "rows" => 4, "family" => "large", "height" => "fixed"},
             "XL" => %{
               "columns" => 12,
               "rows" => 4,
               "family" => "extra large",
               "height" => "fixed"
             },
             "row" => %{"columns" => 12, "rows" => 1, "family" => nil, "height" => "content"}
           }

    assert data["grid"]["row_height"] == "7rem"
    # ADR-0062's amendment of 2026-12-03, point 1 (Sprint 34 closing act):
    # a size is one content at every width, no longer "more of the same".
    assert data["grid"]["size_rule"] =~ "one content at every width"
    assert data["grid"]["size_rule"] =~ "S the short form"
    refute data["grid"]["size_rule"] =~ "more of the same"

    assert data["grid"]["full"] =~ "never placed"
    # Sprint 41 F1 (ADR-0062's addition of 2026-12-15, point 6): full is
    # the widget's full size, opened in place, no longer a page.
    assert data["grid"]["full"] =~ "opened in place"
    assert data["grid"]["full"] =~ "full_form"
    refute data["grid"]["full"] =~ "page of its own"

    assert data["periods"] == %{
             "values" => Periods.keys(),
             "keyed" => ["year:YYYY", "saved:<id>"],
             "default" => "1y"
           }

    assert data["max_dashboards"] == 50
    assert data["name_max"] == 60

    assert conn |> api_conn() |> get("/api/v1/widgets?group=risk") |> json_response(422) ==
             %{"errors" => %{"group" => ["is unknown: this request takes no parameters"]}}
  end

  # --- the reads -------------------------------------------------------------

  # User story (ADR-0062 §3, §8):
  # As the agent the operator runs,
  # I want the dashboards listed as the menu shows them, the templates
  # beside them, each marked,
  # so that I know what the operator sees first and what I can copy.
  #
  # Acceptance criteria:
  # - On a fresh instance the list is the template „Überblick“ alone,
  #   type template, key overview, read_only, in_menu true; the read writes
  #   nothing (no row, no journal entry).
  # - With dashboards stored, they come first by position, then id, each
  #   type dashboard with id, name, position, lock_version, item_count,
  #   in_menu true, read_only false; the template follows, in_menu false.
  # - The list takes no parameter.
  test "the list is the menu: the template alone on a fresh instance, else the stored ones first",
       %{conn: conn} do
    %{"data" => fresh} = conn |> api_conn() |> get("/api/v1/dashboards") |> json_response(200)

    # The starter „Überblick“ in the menu; the other starters have no address
    # until the boot stores them, and the themes never are.
    assert [overview | others] = fresh

    assert Enum.map(others, &{&1["key"], &1["group"], &1["in_menu"]}) == [
             {"holdings", "starter", false},
             {"allocation_targets", "starter", false},
             {"snapshots", "starter", false},
             {"risk", "starter", false},
             {"taxes", "starter", false},
             {"predictions", "starter", false},
             {"krypto_lover", "theme", false},
             {"pullbacks", "theme", false}
           ]

    assert [overview] == [
             %{
               "type" => "template",
               "id" => nil,
               "key" => "overview",
               "name" => "Overview",
               "group" => "starter",
               "starter" => true,
               "asks_scope" => false,
               "subtitle" => "as today's start page",
               "read_only" => true,
               "in_menu" => true,
               "item_count" => 11
             }
           ]

    assert Dashboards.list_dashboards() == []
    assert entries() == []

    second = dashboard!("Zweites", [item("due", "S", 1, 1)])
    first = dashboard!("Erstes", [])

    {:ok, second} =
      Dashboards.update_dashboard(Actor.owner_ui(), second.id, %{"position" => 3})

    %{"data" => listed} = conn |> api_conn() |> get("/api/v1/dashboards") |> json_response(200)

    assert [one, two, template | _themes] = listed
    assert {one["id"], two["id"]} == {first.id, second.id}

    assert Map.drop(two, ["inserted_at", "updated_at"]) == %{
             "type" => "dashboard",
             "id" => second.id,
             "key" => nil,
             "name" => "Zweites",
             "position" => 3,
             "lock_version" => 2,
             "view_id" => nil,
             "view_dangling" => false,
             "template_key" => nil,
             "read_only" => false,
             "in_menu" => true,
             "item_count" => 1
           }

    assert {:ok, _at, 0} = DateTime.from_iso8601(two["updated_at"])
    assert template["type"] == "template"
    assert template["in_menu"] == false

    assert conn |> api_conn() |> get("/api/v1/dashboards?type=template") |> json_response(422) ==
             %{"errors" => %{"type" => ["is unknown: this request takes no parameters"]}}
  end

  # User story (ADR-0062 §8, §11):
  # As the agent the operator runs,
  # I want one dashboard, or one template, with each widget's source route,
  # so that I can read what each widget shows from the route it names.
  #
  # Acceptance criteria:
  # - GET /api/v1/dashboards/:id answers the stored dashboard with its
  #   layout, each item its kind, size, col, row, settings, its title and
  #   its source (the registry's routes, function and note).
  # - GET /api/v1/dashboards/template:overview answers the template the same
  #   way, type template, read_only, with its group, whether it asks for a
  #   scope and its line, its layout the one in code.
  # - An unknown id, a template key that names none, and an id that is
  #   neither answer 404; a template key that names none names the keys
  #   offered, as POST's 422 does (Sprint 31 closing act, A4); a parameter
  #   answers 422 naming it.
  test "one dashboard or one template, each item with its source", %{conn: conn} do
    view = view!("Synthetic short term", :all)
    movers = item("movers", "L", 1, 3, %{"view_id" => view.id, "period" => "1w"})
    stored = dashboard!("Kurzfristig", [item("due", "S", 1, 1), movers])

    %{"data" => data} =
      conn |> api_conn() |> get("/api/v1/dashboards/#{stored.id}") |> json_response(200)

    assert data["type"] == "dashboard"
    assert data["name"] == "Kurzfristig"
    assert data["lock_version"] == 1

    assert [due_item, movers_item] = data["layout"]

    assert movers_item ==
             Map.merge(movers, %{
               "title" => "Tops and flops",
               "source" => %{
                 "routes" => ["GET /api/v1/movers", "GET /api/v1/views/:view_id/movers"],
                 "function" => "Portfolixir.Portfolios.Performance.Movers.read/3",
                 "note" => nil
               }
             })

    assert due_item["source"]["routes"] == ["GET /api/v1/events/upcoming"]

    %{"data" => template} =
      conn |> api_conn() |> get("/api/v1/dashboards/template:overview") |> json_response(200)

    {:ok, overview} = Templates.fetch("overview")

    assert Map.take(template, ~w(type id key read_only group starter asks_scope subtitle)) == %{
             "type" => "template",
             "id" => nil,
             "key" => "overview",
             "read_only" => true,
             "group" => "starter",
             "starter" => true,
             "asks_scope" => false,
             "subtitle" => "as today's start page"
           }

    assert Enum.map(template["layout"], &Map.take(&1, ~w(kind size col row settings))) ==
             overview.layout

    assert Enum.all?(template["layout"], &match?(%{"source" => %{"routes" => [_ | _]}}, &1))

    for path <- ["/api/v1/dashboards/template:nope", "/api/v1/dashboards/template:"] do
      assert conn |> api_conn() |> get(path) |> json_response(404) ==
               %{
                 "errors" => %{
                   "detail" =>
                     "not found: names no template; offered: overview, holdings, allocation_targets, snapshots, risk, taxes, predictions, krypto_lover, pullbacks"
                 }
               },
             path
    end

    for path <- [
          "/api/v1/dashboards/#{stored.id + 1_000}",
          "/api/v1/dashboards/overview",
          "/api/v1/dashboards/0",
          "/api/v1/dashboards/99999999999999999999"
        ] do
      assert conn |> api_conn() |> get(path) |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}},
             path
    end

    assert conn
           |> api_conn()
           |> get("/api/v1/dashboards/#{stored.id}?projection=full")
           |> json_response(422) ==
             %{"errors" => %{"projection" => ["is unknown: this request takes no parameters"]}}
  end

  # --- the writes ------------------------------------------------------------

  # User story (ADR-0062 §2, §3, §8):
  # As the agent the operator runs,
  # I want to create a dashboard, or copy a template, in one call,
  # so that „stell mir ein Dashboard für kurzfristige Bewegungen zusammen“
  # is one write, journaled under my token.
  #
  # Acceptance criteria:
  # - POST {"dashboard": {name, layout}} answers 201 with the dashboard as
  #   GET answers it, its layout normalized, at the end of the menu,
  #   lock_version 1; one journal entry, a create under the token's actor.
  # - POST {"dashboard": {template, name?}} copies the template's layout,
  #   under the name given or the template's title.
  test "a create and a template's copy, journaled under the token", %{conn: conn} do
    create = fn fields ->
      send_dashboard(conn, :post, "/api/v1/dashboards", fields, 201)["data"]
    end

    unset = &Map.delete(&1, "settings")
    sent = [unset.(item("movers", "L", 1, 1)), unset.(item("performance", "S", 7, 1))]

    created = create.(%{"name" => "Kurzfristig", "layout" => sent})

    assert Map.take(created, ~w(type name position lock_version)) == %{
             "type" => "dashboard",
             "name" => "Kurzfristig",
             "position" => 1,
             "lock_version" => 1
           }

    assert Enum.map(created["layout"], & &1["settings"]) == [%{}, %{}]
    assert Enum.map(created["layout"], & &1["title"]) == ["Tops and flops", "Performance"]

    assert [%{operation: :create, actor_type: :api_token_rw} = entry] = entries()
    assert entry.resource_id == to_string(created["id"])

    {:ok, overview} = Templates.fetch("overview")
    copied = create.(%{"template" => "overview"})
    assert {copied["name"], copied["position"]} == {"Overview", 2}
    assert Enum.map(copied["layout"], &Map.drop(&1, ~w(title source))) == overview.layout

    named = create.(%{"template" => "overview", "name" => "Mein Überblick"})
    assert named["name"] == "Mein Überblick"
    assert length(entries()) == 3
  end

  # User story (ADR-0062 §2, §8):
  # As the agent the operator runs,
  # I want a refused write to name the first bad item — its index, its
  # field and the reason — and the field it lacks or does not take,
  # so that I can correct my layout without guessing.
  #
  # Acceptance criteria:
  # - A layout refused answers 422 with errors.layout (the message) and
  #   errors.layout_item {index, field, reason}, with other for an overlap;
  #   index and field are null where the layout itself is refused.
  # - A bad name answers 422 naming name.
  # - A key the create does not take, inside the wrapper or beside it,
  #   answers 422 naming it and the keys it takes; an unknown template names
  #   the ones offered; a wrapper that is no object answers 422.
  # - Nothing is written on any refusal.
  test "a refused create names the first bad item and writes nothing", %{conn: conn} do
    refused = fn fields ->
      send_dashboard(conn, :post, "/api/v1/dashboards", fields, 422)["errors"]
    end

    due = item("due", "S", 1, 1)

    for {layout, item, message} <- [
          {[due, item("due", "S", 11, 1)],
           %{"index" => 1, "field" => "col", "reason" => "off_grid"}, "is off the grid"},
          {[due, due], %{"index" => 1, "field" => "col", "reason" => "overlap", "other" => 0},
           "overlaps another widget"},
          {%{"0" => due}, %{"index" => nil, "field" => nil, "reason" => "not_a_list"},
           "must be a list of widgets"}
        ] do
      assert refused.(%{"name" => "N", "layout" => layout}) ==
               %{"layout" => [message], "layout_item" => item}
    end

    offered =
      "overview, holdings, allocation_targets, snapshots, risk, taxes, predictions, " <>
        "krypto_lover, pullbacks"

    for {fields, errors} <- [
          {%{"name" => String.duplicate("x", 61)},
           %{"name" => ["should be at most 60 character(s)"]}},
          {%{"name" => "N", "position" => 3},
           %{"position" => ["is unknown: dashboard takes only name, layout, view_id"]}},
          {%{"template" => "overview", "layout" => []},
           %{"layout" => ["is unknown: dashboard takes only template, name, view_id"]}},
          {%{"template" => "income"},
           %{"template" => ["names no template; offered: " <> offered]}},
          {"Kurzfristig", %{"dashboard" => ["must be an object"]}}
        ],
        do: assert(refused.(fields) == errors)

    assert conn
           |> api_conn()
           |> post("/api/v1/dashboards", %{"dashboard" => %{"name" => "N"}, "name" => "N"})
           |> json_response(422) ==
             %{
               "errors" => %{
                 "name" => ["is unknown: this write takes its fields under dashboard"]
               }
             }

    assert Dashboards.list_dashboards() == []
    assert entries() == []
  end

  # User story (ADR-0062 §2):
  # As the operator,
  # I want the 51st dashboard refused over the API as on the screen,
  # so that an agent cannot grow the menu without bound.
  #
  # Acceptance criteria:
  # - With 50 stored, a create answers 422 with errors.code
  #   too_many_dashboards and a detail naming 50.
  test "the 51st dashboard is refused", %{conn: conn} do
    fill_menu!(50)

    assert send_dashboard(conn, :post, "/api/v1/dashboards", %{"name" => "Zu viel"}, 422) == %{
             "errors" => %{
               "code" => "too_many_dashboards",
               "detail" => "at most 50 dashboards are stored: delete one before adding another"
             }
           }
  end

  # User story (ADR-0062 §2, §8):
  # As the agent the operator runs, or the operator on the screen,
  # I want a replace to carry the lock_version I read, and a stale one
  # refused with the dashboard as stored,
  # so that neither of us overwrites the other's layout unseen.
  #
  # Acceptance criteria:
  # - PUT {"dashboard": {name, layout, lock_version}} with the stored
  #   lock_version answers 200, lock_version one higher, journaled.
  # - With an older one it answers 409, errors.code stale, a detail, and
  #   errors.stored: the dashboard as GET answers it; nothing is written.
  # - A missing field answers 422 naming it; a lock_version that is no whole
  #   number 422 naming lock_version; a bad layout 422 naming its item; an
  #   unknown id 404; a template 422 naming id, never edited.
  test "a replace with lock_version; a stale one answers 409 with the stored dashboard", %{
    conn: conn
  } do
    stored = dashboard!("Kurzfristig", [item("due", "S", 1, 1)])
    path = "/api/v1/dashboards/#{stored.id}"
    layout = [item("movers", "S", 1, 1)]

    replace = fn lock_version ->
      %{"name" => "Bewegungen", "layout" => layout, "lock_version" => lock_version}
    end

    %{"data" => replaced} = send_dashboard(conn, :put, path, replace.(1), 200)
    assert {replaced["name"], replaced["lock_version"]} == {"Bewegungen", 2}
    assert [%{"kind" => "movers"}] = replaced["layout"]
    journaled = length(entries())

    %{"errors" => errors} = send_dashboard(conn, :put, path, replace.(1), 409)
    assert errors["code"] == "stale"
    assert errors["detail"] =~ "lock_version 2"

    %{"data" => as_read} = conn |> api_conn() |> get(path) |> json_response(200)
    assert errors["stored"] == as_read

    for refused <- [Map.delete(replace.(2), "lock_version"), replace.("2")] do
      assert %{"errors" => %{"lock_version" => [_]}} =
               send_dashboard(conn, :put, path, refused, 422),
             inspect(refused)
    end

    bad_item = %{replace.(2) | "layout" => [item("nope", "S", 1, 1)]}

    assert %{"errors" => %{"layout_item" => %{"index" => 0, "reason" => "unknown_kind"}}} =
             send_dashboard(conn, :put, path, bad_item, 422)

    elsewhere = &"/api/v1/dashboards/#{&1}"

    assert send_dashboard(conn, :put, elsewhere.(stored.id + 1_000), replace.(1), 404) ==
             %{"errors" => %{"detail" => "not found"}}

    assert %{"errors" => %{"id" => [read_only]}} =
             send_dashboard(conn, :put, elsewhere.("template:overview"), replace.(1), 422)

    assert read_only =~ "template"
    assert length(entries()) == journaled
  end

  # User story (ADR-0062's amendment of 2026-11-25, point 2; I58):
  # As the agent the operator runs,
  # I want to ask the server to make room for the item I changed,
  # so that I can resize or move one widget without placing every other
  # one myself, and still never have a layout rearranged I did not ask for.
  #
  # Acceptance criteria:
  # - With `arrange: "push"` and `arranged_index: 0`, the item sent at index 0
  #   keeps the place it was given, what it covers moves on to the next free
  #   place after its own in reading order, then every gap closes; the answer
  #   and the stored layout are that arrangement.
  # - Asked for wrongly, it answers 422 naming the field, and nothing is
  #   written.
  test "arrange: push makes room for the changed item", %{conn: conn} do
    [snapshots, movers, crashes] =
      before = [
        item("snapshots", "S", 1, 1),
        item("movers", "L", 1, 3),
        item("crashes", "L", 7, 3)
      ]

    stored = dashboard!("Arranged", before)
    # Snapshots widened to M and moved down onto Tops und Flops.
    widened = %{snapshots | "size" => "M", "row" => 3}

    arrange = fn index, status ->
      send_dashboard(
        conn,
        :put,
        "/api/v1/dashboards/#{stored.id}",
        %{
          "name" => stored.name,
          "layout" => [widened, movers, crashes],
          "lock_version" => 1,
          "arrange" => "push",
          "arranged_index" => index
        },
        status
      )
    end

    assert %{"errors" => %{"arranged_index" => [_]}} = arrange.(3, 422)
    assert Dashboards.get_dashboard(stored.id) == stored

    # Tops und Flops moves on to column 7 of row 3, and Crashes, whose place
    # that is, under Snapshots; then Tops und Flops floats to row 1.
    arranged = [widened, item("movers", "L", 7, 1), item("crashes", "L", 1, 5)]

    assert %{"data" => %{"layout" => answered, "lock_version" => 2}} = arrange.(0, 200)
    assert Enum.map(answered, &Map.drop(&1, ~w(title source))) == arranged
    assert Dashboards.get_dashboard(stored.id).layout == arranged
  end

  # User story (ADR-0062 §2, §8, §11):
  # As the agent the operator runs,
  # I want to send a layout back as GET, a 409's errors.stored or a
  # template's read answered it, with only my change made,
  # so that get, modify and put is one round trip and not a rebuild of
  # every item.
  #
  # Acceptance criteria:
  # - A layout read and sent back with its items' title and source answers
  #   200; neither is stored, and the answer's are the registry's, whatever
  #   the item sent (they are read-only and ignored on write).
  # - The 409's errors.stored, changed and sent with its lock_version,
  #   answers 200; its detail says title and source are ignored on write.
  # - A template's layout as read creates a dashboard (201).
  test "a layout as read is written back as read; title and source are ignored", %{conn: conn} do
    stored =
      dashboard!("Kurzfristig", [
        item("movers", "L", 1, 1, %{"period" => "1w"}),
        item("due", "S", 7, 1)
      ])

    path = "/api/v1/dashboards/#{stored.id}"
    %{"data" => read} = conn |> api_conn() |> get(path) |> json_response(200)
    assert Enum.all?(read["layout"], &(Map.has_key?(&1, "title") and Map.has_key?(&1, "source")))

    moved =
      read["layout"]
      |> Enum.map(&Map.put(&1, "row", 2))
      |> List.update_at(
        1,
        &Map.merge(&1, %{"title" => "X", "source" => %{"routes" => ["GET /x"]}})
      )

    put_back = fn layout, lock_version, status ->
      fields = %{"name" => read["name"], "layout" => layout, "lock_version" => lock_version}
      send_dashboard(conn, :put, path, fields, status)
    end

    %{"data" => written} = put_back.(moved, read["lock_version"], 200)

    {:ok, due_kind} = Widgets.fetch("due")
    assert [%{"row" => 2}, %{"row" => 2, "title" => "Due"} = due_item] = written["layout"]
    assert due_item["source"]["routes"] == due_kind.source.routes

    assert Enum.map(Dashboards.get_dashboard(stored.id).layout, &Map.keys/1) ==
             List.duplicate(~w(col kind row settings size), 2)

    %{"errors" => errors} = put_back.(moved, read["lock_version"], 409)

    assert errors["detail"] =~ "title and source are read-only and ignored on write"
    rebuilt = List.update_at(errors["stored"]["layout"], 0, &Map.put(&1, "row", 3))

    assert %{"data" => %{"lock_version" => 3, "layout" => [%{"row" => 3}, _]}} =
             put_back.(rebuilt, errors["stored"]["lock_version"], 200)

    %{"data" => template} =
      conn |> api_conn() |> get("/api/v1/dashboards/template:overview") |> json_response(200)

    copy = %{"name" => "Kopie", "layout" => template["layout"]}

    assert %{"data" => %{"layout" => copied}} =
             send_dashboard(conn, :post, "/api/v1/dashboards", copy, 201)

    assert copied == template["layout"]
  end

  # User story (ADR-0062 §8):
  # As the agent the operator runs,
  # I want to rename a dashboard or move it in the menu, and to send the
  # lock_version I read when my rename must not land on a save I have not
  # seen,
  # so that a rename racing the screen's save is never lost unseen.
  #
  # Acceptance criteria:
  # - PATCH {"dashboard": {name?, position?, lock_version?}} renames and/or
  #   moves, answering the dashboard.
  # - With a stale lock_version it answers 409 with the stored dashboard;
  #   without one it applies.
  # - None of its fields, one it does not take, a value it refuses, an unknown
  #   id and a template are refused, and nothing is written.
  test "a rename and a reposition, with an optional lock_version", %{conn: conn} do
    stored = dashboard!("Erstes", [])
    path = "/api/v1/dashboards/#{stored.id}"
    change = &send_dashboard(conn, :patch, path, &1, &2)

    %{"data" => both} =
      change.(%{"name" => "Kurz", "position" => 4, "lock_version" => 1}, 200)

    assert {both["name"], both["position"], both["lock_version"]} == {"Kurz", 4, 2}

    %{"errors" => errors} = change.(%{"name" => "Verloren", "lock_version" => 1}, 409)
    assert errors["code"] == "stale"
    assert errors["stored"] == both

    %{"data" => renamed} = change.(%{"name" => "Lang"}, 200)
    assert {renamed["name"], renamed["position"], renamed["lock_version"]} == {"Lang", 4, 3}
    journaled = length(entries())

    for {fields, named} <- [
          {%{"lock_version" => 3}, ["name", "position", "view_id"]},
          {%{"name" => "N", "layout" => []}, ["layout"]},
          {%{"position" => "2"}, ["position"]},
          {%{"name" => "N", "lock_version" => "3"}, ["lock_version"]}
        ],
        do: assert(Map.keys(change.(fields, 422)["errors"]) == named)

    elsewhere = &"/api/v1/dashboards/#{&1}"

    assert send_dashboard(conn, :patch, elsewhere.(stored.id + 1_000), %{"name" => "N"}, 404) ==
             %{"errors" => %{"detail" => "not found"}}

    assert %{"errors" => %{"id" => [_]}} =
             send_dashboard(conn, :patch, elsewhere.("template:overview"), %{"name" => "N"}, 422)

    assert Dashboards.get_dashboard(stored.id).name == "Lang"
    assert length(entries()) == journaled
  end

  # User story (ADR-0062's amendment of 2026-11-25, point 4; I61):
  # As the agent composing a dashboard for one part of the operator's
  # holdings,
  # I want to give it a view of its own on create, on a template's copy and
  # by PATCH, and to read it back with the template it came from,
  # so that I compose what the operator's gallery composes.
  #
  # Acceptance criteria:
  # - POST with `view_id` answers 201 with `view_id`, `view_dangling: false`
  #   and `template_key: null`; a copy with `template` answers its key.
  # - A `view_id` that names no view answers 422 on `view_id`; a
  #   `template_key` sent answers 422 naming it (no write takes it).
  # - PATCH with `view_id` alone changes it; `null` clears it.
  # - After the view's delete, GET answers the stored id with
  #   `view_dangling: true`; the list answers the same.
  test "a dashboard's own view is written on create, copy and PATCH, and read back", %{
    conn: conn
  } do
    [crypto, other] = for name <- ["Krypto", "Andere"], do: view!(name, :all).id
    create = &send_dashboard(conn, :post, "/api/v1/dashboards", &1, &2)
    scope = &Map.take(&1, ~w(view_id view_dangling template_key))
    scoped = &%{"view_id" => &1, "view_dangling" => &2, "template_key" => nil}

    %{"data" => created} =
      create.(%{"name" => "Eigenes", "layout" => [], "view_id" => crypto}, 201)

    assert scope.(created) == scoped.(crypto, false)

    %{"data" => copied} = create.(%{"template" => "overview", "view_id" => crypto}, 201)
    assert scope.(copied) == %{scoped.(crypto, false) | "template_key" => "overview"}

    assert create.(%{"name" => "X", "view_id" => 999_999_999}, 422) ==
             %{"errors" => %{"view_id" => ["names no view"]}}

    for fields <- [%{"name" => "X"}, %{"template" => "overview"}] do
      sent = Map.put(fields, "template_key", "overview")
      assert %{"errors" => %{"template_key" => [_]}} = create.(sent, 422)
    end

    path = "/api/v1/dashboards/#{created["id"]}"
    change = &send_dashboard(conn, :patch, path, %{"view_id" => &1}, 200)["data"]
    assert scope.(change.(other)) == scoped.(other, false)

    {:ok, _deleted} = Buckets.delete_view(Actor.owner_ui(), Buckets.get_view(other))

    %{"data" => read} = conn |> api_conn() |> get(path) |> json_response(200)
    %{"data" => listed} = conn |> api_conn() |> get("/api/v1/dashboards") |> json_response(200)
    in_the_list = Enum.find(listed, &(&1["id"] == created["id"]))
    for answer <- [read, in_the_list], do: assert(scope.(answer) == scoped.(other, true))

    assert scope.(change.(nil)) == scoped.(nil, false)
  end

  # User story (ADR-0062 §2, §8):
  # As the agent the operator runs,
  # I want to ask what a delete would remove before I delete,
  # so that I see that a dashboard deletes nothing else.
  #
  # Acceptance criteria:
  # - DELETE ?dry_run=true answers 200 {dry_run: true, would_remove:
  #   {dashboards: {count: 1, ids: [id]}}}, the one kind it reaches, and
  #   deletes nothing.
  # - DELETE answers 204, journaled as a delete; the dashboard is gone.
  # - An unknown id answers 404; a dry_run that is not a boolean, or another
  #   parameter, 422; a template 422 naming id.
  test "a delete and its dry run, which says a dashboard deletes nothing else", %{conn: conn} do
    stored = dashboard!("Weg", [])
    path = "/api/v1/dashboards/#{stored.id}"

    assert conn |> api_conn() |> delete(path <> "?dry_run=true") |> json_response(200) == %{
             "data" => %{
               "dry_run" => true,
               "would_remove" => %{"dashboards" => %{"count" => 1, "ids" => [stored.id]}}
             }
           }

    assert Dashboards.get_dashboard(stored.id)

    assert conn |> api_conn() |> delete(path <> "?dry_run=maybe") |> json_response(422) ==
             %{"errors" => %{"dry_run" => ["is invalid"]}}

    assert conn |> api_conn() |> delete(path <> "?dryRun=true") |> json_response(422) ==
             %{"errors" => %{"dryRun" => ["is unknown: this delete takes only dry_run"]}}

    assert %{"errors" => %{"id" => [_]}} =
             conn
             |> api_conn()
             |> delete("/api/v1/dashboards/template:overview")
             |> json_response(422)

    assert conn |> api_conn() |> delete(path) |> response(204) == ""
    assert Dashboards.get_dashboard(stored.id) == nil
    assert [_create, deleted] = entries()
    assert deleted.operation == :delete

    for dry_run <- ["", "?dry_run=true"] do
      assert conn |> api_conn() |> delete(path <> dry_run) |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}}
    end
  end

  # User story (ADR-0062 §11):
  # As the operator,
  # I want every dashboard route behind the API's bearer token,
  # so that no one without it reads or writes my layouts.
  #
  # Acceptance criteria:
  # - Each route without the token answers 401, and nothing is written.
  test "every route takes the bearer token", %{conn: conn} do
    stored = dashboard!("Geschützt", [])

    for {method, path} <- [
          {:get, "/api/v1/widgets"},
          {:get, "/api/v1/dashboards"},
          {:get, "/api/v1/dashboards/#{stored.id}"},
          {:post, "/api/v1/dashboards"},
          {:put, "/api/v1/dashboards/#{stored.id}"},
          {:patch, "/api/v1/dashboards/#{stored.id}"},
          {:delete, "/api/v1/dashboards/#{stored.id}"}
        ] do
      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> dispatch(@endpoint, method, path, %{"dashboard" => %{"name" => "X"}})

      assert conn.status == 401, "#{method} #{path}"
    end

    assert [%{id: id, name: "Geschützt"}] = Dashboards.list_dashboards()
    assert id == stored.id
  end
end
