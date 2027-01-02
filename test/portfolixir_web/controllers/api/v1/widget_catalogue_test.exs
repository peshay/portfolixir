defmodule PortfolixirWeb.Api.V1.WidgetCatalogueTest do
  # GET /api/v1/widgets (FR-60; ADR-0062 §1, §8): the registry as the agent
  # reads it. What the registry holds is
  # test/portfolixir/dashboards/widgets_test.exs, the page „Alle Widgets“
  # test/portfolixir_web/live/widget_catalogue_test.exs; that the route takes
  # the bearer token stands beside the dashboards' routes in
  # dashboard_controller_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ConnCase, only: [api_conn: 1]

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Periods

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
  #   „Tops und Flops“ take M; since Sprint 46 V1 the sentence that says what
  #   it shows, in English, the size it opens in when it is chosen, and by
  #   size the settings the screen gives a new item of it: the crash chart
  #   begins with the whole history where it lists every fall.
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
             # Sprint 46 V1 (ADR-0062's third amendment of 2027-01-01, point 4).
             "description" => "What rose and what fell the most over the period.",
             "default_size" => "M",
             "begins_with" => %{},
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

    falls = Enum.find(data["widgets"], &(&1["key"] == "crash_chart"))
    assert falls["begins_with"]["row"] == %{"period" => "max"}

    due = Enum.find(data["widgets"], &(&1["key"] == "due"))
    assert due["period"] == "none"
    assert due["scope"] == "none"

    for kind <- data["widgets"] do
      {:ok, registered} = Widgets.fetch(kind["key"])
      assert kind["title"] == registered.title
      assert kind["sizes"] == registered.sizes
      assert kind["source"]["routes"] == registered.source.routes
      # Sprint 41 F1: what the kind's full size draws, one of its sizes.
      assert kind["full_form"] == Widgets.full_form(kind["key"])
      assert kind["full_form"] in kind["sizes"]
      # Sprint 46 V1: the registry's sentence, and the size it opens in.
      assert kind["description"] == registered.description
      assert kind["default_size"] == Widgets.default_size(kind["key"])
      assert kind["default_size"] in kind["sizes"]

      assert kind["begins_with"] ==
               for(
                 size <- kind["sizes"],
                 settings = Widgets.begins_with(kind["key"], size),
                 settings != %{},
                 into: %{},
                 do: {size, settings}
               )

      assert Enum.all?(kind["source"]["routes"], &String.starts_with?(&1, "GET /api/v1/"))
    end

    assert data["groups"] == [
             %{"key" => "overview", "title" => "Overview"},
             %{"key" => "performance", "title" => "Performance"},
             %{"key" => "allocation", "title" => "Allocation"},
             %{"key" => "risk", "title" => "Risk"},
             %{"key" => "analyses", "title" => "Analyses"},
             %{"key" => "cashflow", "title" => "Cash flow"},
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
end
