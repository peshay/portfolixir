defmodule PortfolixirWeb.DashboardPredictionWidgetsTest do
  # Sprint 42 P1 (ADR-0062's amendment of 2026-12-13, point 2, and of
  # 2026-12-17, point 4; ADR-0055 §§4-5; boards
  # ux-design-2026-12-13-sprint41/03, bottom half, and
  # ux-design-2026-12-17-sprint42/01 ①, variant A): the two sections of
  # Wealth's tab „Prognosen“ as section widgets. „Kalibrierung“
  # (`prediction_calibration`) draws the read behind GET
  # /api/v1/predictions/calibration with the author and the model as its
  # own filters; „Alle Prognosen“ (`prediction_list`) the read behind GET
  # /api/v1/predictions with the status, the author and the model as its
  # own. Each widget's filters are its own, kept for the page's life by the
  # item, never stored. Every figure and row is compared with its route's
  # answer for the same filters (ADR-0062 §1's figure test per kind). The
  # page /predictions draws both sections with the widgets' components and
  # keeps its one bar and its address. Every name, date and figure is
  # synthetic and relative to the instance's today.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Predictions
  alias PortfolixirWeb.Format

  @kinds ~w(prediction_calibration prediction_list)

  defp day(offset), do: Date.add(Clock.today(), offset)

  defp agent, do: Actor.api_token_rw("research-agent")
  defp operator, do: Actor.owner_ui()

  defp predict!(actor, security, made, attrs) do
    {:ok, made_at} = DateTime.new(day(made), ~T[12:00:00.000000], "Etc/UTC")

    attrs =
      Map.merge(
        %{
          "security_id" => security.id,
          "direction" => "outperform",
          "probability" => "0.70",
          "benchmark" => "rate:0",
          "resolves_on" => Date.to_iso8601(day(-10))
        },
        attrs
      )

    {:ok, prediction} = Predictions.create_prediction(actor, attrs, now: made_at)
    prediction
  end

  # The world of predictions_live_test.exs: four resolved calls (two
  # hits, two misses) by two authors and two models, one not resolved, one
  # due and one open; and a portfolio with cash, so the dashboard draws
  # its widgets and not the first-run wizard.
  defp world do
    home = base_world(name: "Prognosen")
    deposit!(home, "1000", day(-200))

    gear = create_security!(name: "Synthetic Gearworks AG", ticker: nil, currency: "EUR")
    harbor = create_security!(name: "Synthetic Harbor Co", ticker: nil, currency: "EUR")

    {:ok, index} =
      Catalog.create_security(operator(), %{
        name: "Synthetic Industrial Index",
        currency_code: "EUR",
        asset_class: "etf",
        is_benchmark: true
      })

    put_quotes!(gear, [{day(-100), "100"}, {day(-10), "110"}])
    put_quotes!(harbor, [{day(-100), "100"}, {day(-10), "95"}])
    put_quotes!(index, [{day(-100), "200"}, {day(-10), "206"}])

    hit_a2 =
      predict!(agent(), gear, -100, %{"model" => "model-alpha-2", "probability" => "0.70"})

    miss_a3 =
      predict!(agent(), harbor, -99, %{"model" => "model-alpha-3", "probability" => "0.60"})

    miss_index =
      predict!(agent(), gear, -98, %{
        "model" => "model-alpha-3",
        "direction" => "underperform",
        "probability" => "0.55",
        "benchmark" => "security:#{index.id}"
      })

    hit_op =
      predict!(operator(), harbor, -97, %{"direction" => "underperform", "probability" => "0.80"})

    unresolved =
      predict!(agent(), gear, -80, %{"model" => "model-alpha-3", "probability" => "0.90"})

    due =
      predict!(agent(), harbor, -40, %{
        "model" => "model-alpha-2",
        "probability" => "0.75",
        "resolves_on" => Date.to_iso8601(day(-2))
      })

    open =
      predict!(operator(), gear, -2, %{
        "probability" => "0.65",
        "resolves_on" => Date.to_iso8601(day(60))
      })

    %{
      gear: gear,
      harbor: harbor,
      hit_a2: hit_a2,
      miss_a3: miss_a3,
      miss_index: miss_index,
      hit_op: hit_op,
      unresolved: unresolved,
      due: due,
      open: open
    }
  end

  defp api(path, query \\ %{}) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path, query)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp dashboard!(kinds) do
    layout =
      kinds
      |> Enum.with_index()
      |> Enum.map(fn {kind, index} ->
        %{"kind" => kind, "size" => "row", "col" => 1, "row" => 1 + index}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Prognosen", "layout" => layout})

    dashboard
  end

  defp open(conn, dashboard) do
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)
    view
  end

  defp squish(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()
  defp text(nodes), do: nodes |> Floki.text(sep: " ") |> squish()
  defp doc(view), do: view |> render() |> Floki.parse_document!()
  defp d(string), do: Decimal.new(string)

  defp widget(doc, kind, uid \\ ""),
    do: Floki.find(doc, "section#dashboard-#{String.replace(kind, "_", "-")}#{uid}")

  # The calibration's cards and its bands' line as the route's answer
  # reads them (the page's own figure test, predictions_live_test.exs).
  defp calibration_figures(data) do
    brier = data["brier"]
    hit = data["hit_rate"]
    unresolved = data["counts"]["unresolved"] |> Map.values() |> Enum.sum()

    %{
      brier:
        "Brier score #{Format.plain_decimal(d(brier["score"]), 3)} ± #{Format.plain_decimal(d(brier["standard_error"]), 3)}",
      sharpness: "Sharpness #{Format.plain_decimal(d(data["sharpness"]), 2)}",
      hit: "Hit rate #{Format.percent(d(hit["rate"]))} %",
      counts:
        "Resolved #{data["counts"]["resolved"]} #{data["counts"]["open"]} open and #{unresolved} not resolved count in no score",
      summary:
        "#{data["counts"]["resolved"]} resolved · #{data["counts"]["open"]} open · #{unresolved} not resolved"
    }
  end

  defp drawn_calibration(widget) do
    card = fn role -> widget |> Floki.find("[data-role='#{role}']") |> text() end

    %{
      brier: card.("prediction-brier"),
      sharpness: card.("prediction-sharpness"),
      hit: card.("prediction-hit-rate"),
      counts: card.("prediction-counts"),
      summary: card.("prediction-calibration-summary")
    }
  end

  defp assert_calibration(widget, data) do
    drawn = drawn_calibration(widget)
    expected = calibration_figures(data)

    assert drawn.brier =~ expected.brier
    assert drawn.sharpness =~ expected.sharpness
    assert drawn.hit =~ expected.hit
    assert drawn.counts == expected.counts
    assert drawn.summary == expected.summary

    # The groups, one row per author and per model, as the route groups.
    groups = data["groups"]
    rows = widget |> Floki.find(".prediction-groups-table tbody tr") |> Enum.map(&text/1)
    agent = Enum.find(groups["author"], &(&1["author"] == "agent"))

    agent_row =
      Enum.find(rows, &String.starts_with?(&1, "Agent all models"))

    if agent do
      assert agent_row ==
               "Agent all models #{agent["counts"]["resolved"]} " <>
                 "#{Format.plain_decimal(d(agent["brier"]["score"]), 3)} ± #{Format.plain_decimal(d(agent["brier"]["standard_error"]), 3)} " <>
                 "#{Format.plain_decimal(d(agent["sharpness"]), 2)} " <>
                 "#{Format.percent(d(agent["hit_rate"]["rate"]))} % ± #{Format.percent(d(agent["hit_rate"]["standard_error"]))} pp " <>
                 "#{Format.percent(d(agent["hit_rate"]["mean_probability"]))} %"
    end

    models = for %{"model" => model} <- groups["model"], is_binary(model), do: model
    assert length(rows) == length(groups["author"]) + length(models)

    # The bands' count line, as the route counts each band.
    counts = Enum.map_join(data["bands"], " · ", &"#{&1["from"]}–#{&1["to"]}: #{&1["count"]}")
    assert widget |> Floki.find("[data-role='prediction-bands']") |> text() =~ counts
  end

  defp listed_ids(widget) do
    widget
    |> Floki.find("tr[data-role='prediction-row']")
    |> Enum.flat_map(&Floki.attribute(&1, "data-prediction-id"))
  end

  defp api_ids(query),
    do: api("/api/v1/predictions", query)["predictions"] |> Enum.map(&"#{&1["id"]}")

  describe "the registry" do
    # User story (S42 P1):
    # As the operator, or the agent I run, composing a dashboard,
    # I want „Kalibrierung“ and „Alle Prognosen“ registered as kinds,
    # so that a layout can name them and the catalogue lists their reads.
    #
    # Acceptance criteria:
    # - prediction_calibration and prediction_list are registered, each a
    #   „Zeile“ only, in the group „Analysen“ (`analyses`), with no period
    #   and no view (`period: :none`, `scope: :none`), with the German
    #   titles the board draws.
    # - Their sources are the routes the page and the agent read: GET
    #   /api/v1/predictions/calibration and GET /api/v1/predictions, with
    #   the context functions behind them; GET /api/v1/widgets lists both.
    test "names the two sections with their size, group, titles and routes" do
      german = %{
        "prediction_calibration" => "Kalibrierung",
        "prediction_list" => "Alle Prognosen"
      }

      routes = %{
        "prediction_calibration" => ["GET /api/v1/predictions/calibration"],
        "prediction_list" => ["GET /api/v1/predictions"]
      }

      functions = %{
        "prediction_calibration" => {Predictions, :calibration_report, 2},
        "prediction_list" => {Predictions, :list_with_resolution, 2}
      }

      for key <- @kinds do
        assert {:ok, kind} = Widgets.fetch(key), key
        assert kind.sizes == ~w(row), key
        assert kind.group == "analyses", key
        assert kind.period == :none, key
        assert kind.scope == :none, key
        assert kind.source.routes == routes[key], key
        assert kind.source.function == functions[key], key

        Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
          assert Widgets.title(key) == german[key]
        end)
      end

      catalogue = Enum.map(api("/api/v1/widgets")["widgets"], & &1["key"])
      for key <- @kinds, do: assert(key in catalogue, key)
    end
  end

  describe "„Kalibrierung“" do
    # User story (S42 P1; board 03 of 2026-12-13, „Kalibrierung“):
    # As the operator who keeps „Prognosen“ as a dashboard,
    # I want the calibration report as a widget with its own author and
    # model filters,
    # so that I read how the calls scored, by author and model, beside my
    # other figures, each the API's.
    #
    # Acceptance criteria:
    # - The widget draws the route's Brier score ± its standard error, the
    #   sharpness, the hit rate, the resolved count with what is counted in
    #   no score, the counts line, the bands' counts and the groups by
    #   author and model, as GET /api/v1/predictions/calibration answers
    #   them for the same filters.
    # - Its author and model chips are its own: a click on „Agent“ redraws
    #   it as the route answers author=agent, a click on a model as the
    #   route answers author and model; a second click on the model clears
    #   it. Nothing is stored and the address does not change.
    # - Its ⓘ carries the computation basis the page prints; its foot says
    #   „all securities · independent of the view“ and leads nowhere.
    test "draws the route's report for its own author and model", %{conn: conn} do
      world()
      dashboard = dashboard!(["prediction_calibration"])
      view = open(conn, dashboard)

      calibration = widget(doc(view), "prediction_calibration")
      assert calibration != []
      assert_calibration(calibration, api("/api/v1/predictions/calibration"))

      assert calibration |> Floki.find("[data-role='widget-foot']") |> text() ==
               "all securities · independent of the view"

      assert Floki.find(calibration, "[data-role='widget-foot'] a") == []

      assert calibration |> Floki.find("[data-role='section-info']") |> text() =~
               "Brier score: the mean of (p − o)² over the resolved predictions"

      assert calibration |> Floki.find("[data-role='prediction-basis']") |> text() =~
               "Basis: every resolved prediction once"

      view
      |> element("#dashboard-prediction-calibration-prediction-chip-author-agent")
      |> render_click()

      render_async(view)

      assert_calibration(
        widget(doc(view), "prediction_calibration"),
        api("/api/v1/predictions/calibration", %{"author" => "agent"})
      )

      view
      |> element("#dashboard-prediction-calibration-prediction-chip-model-model-alpha-3")
      |> render_click()

      render_async(view)

      assert_calibration(
        widget(doc(view), "prediction_calibration"),
        api("/api/v1/predictions/calibration", %{
          "author" => "agent",
          "model" => "model-alpha-3"
        })
      )

      assert view
             |> element("#dashboard-prediction-calibration-prediction-chip-model-model-alpha-3")
             |> render() =~ ~s(aria-pressed="true")

      # A second click on the pressed model clears it.
      view
      |> element("#dashboard-prediction-calibration-prediction-chip-model-model-alpha-3")
      |> render_click()

      render_async(view)

      assert_calibration(
        widget(doc(view), "prediction_calibration"),
        api("/api/v1/predictions/calibration", %{"author" => "agent"})
      )

      # The filter is the page's state, never the dashboard's: a fresh
      # load opens unfiltered, and the stored layout is as it was.
      assert Dashboards.get_dashboard(dashboard.id).layout == dashboard.layout
      fresh = conn |> open(dashboard) |> doc() |> widget("prediction_calibration")
      assert_calibration(fresh, api("/api/v1/predictions/calibration"))
    end
  end

  describe "„Alle Prognosen“" do
    # User story (S42 P1; board 01 of 2026-12-17, ① variant A):
    # As the operator who keeps „Prognosen“ as a dashboard,
    # I want every prediction across securities as a widget, with the
    # status, the author and the model as its own filters,
    # so that I narrow the list to one author's due calls without the page
    # and without changing what „Kalibrierung“ beside it reads.
    #
    # Acceptance criteria:
    # - The rows are GET /api/v1/predictions's for the same filters, in its
    #   order; each row links to its security's Predictions tab.
    # - The status chips count All, Open, Due, Resolved and Not resolved
    #   for the widget's author and model, as the page counts them.
    # - A click on a status, an author or a model changes the list to the
    #   route's answer for those filters (Due: `due_before` today) and
    #   leaves „Kalibrierung“ on the same dashboard as it was.
    # - Its foot says „all securities · independent of the view“ and leads
    #   nowhere.
    test "lists the route's rows for its own status, author and model", %{conn: conn} do
      w = world()
      dashboard = dashboard!(["prediction_calibration", "prediction_list"])
      view = open(conn, dashboard)
      page = doc(view)
      list = widget(page, "prediction_list")

      assert listed_ids(list) == api_ids(%{})
      assert length(listed_ids(list)) == 7

      assert list |> Floki.find("[data-role='prediction-status-chips']") |> text() ==
               "All 7 Open 2 Due 1 Resolved 4 Not resolved 1"

      assert Floki.find(
               list,
               "tr[data-prediction-id='#{w.miss_index.id}'] a[href='/securities/#{w.gear.id}?tab=predictions']"
             ) != []

      assert list |> Floki.find("[data-role='widget-foot']") |> text() ==
               "all securities · independent of the view"

      assert Floki.find(list, "[data-role='widget-foot'] a") == []

      unfiltered = api("/api/v1/predictions/calibration")
      assert_calibration(widget(page, "prediction_calibration"), unfiltered)

      view
      |> element("#dashboard-prediction-list-prediction-chip-status-resolved")
      |> render_click()

      render_async(view)
      page = doc(view)
      assert listed_ids(widget(page, "prediction_list")) == api_ids(%{"status" => "resolved"})
      assert_calibration(widget(page, "prediction_calibration"), unfiltered)

      view
      |> element("#dashboard-prediction-list-prediction-chip-author-operator")
      |> render_click()

      render_async(view)
      page = doc(view)

      assert listed_ids(widget(page, "prediction_list")) ==
               api_ids(%{"status" => "resolved", "author" => "operator"})

      assert listed_ids(widget(page, "prediction_list")) == ["#{w.hit_op.id}"]

      assert widget(page, "prediction_list")
             |> Floki.find("[data-role='prediction-status-chips']")
             |> text() == "All 2 Open 1 Due 0 Resolved 1 Not resolved 0"

      assert_calibration(widget(page, "prediction_calibration"), unfiltered)

      view |> element("#dashboard-prediction-list-prediction-chip-author-agent") |> render_click()
      view |> element("#dashboard-prediction-list-prediction-chip-status-due") |> render_click()
      render_async(view)
      page = doc(view)

      due = api_ids(%{"author" => "agent", "due_before" => Date.to_iso8601(Clock.today())})
      assert due == ["#{w.due.id}"]
      assert listed_ids(widget(page, "prediction_list")) == due

      view
      |> element("#dashboard-prediction-list-prediction-chip-model-model-alpha-3")
      |> render_click()

      view |> element("#dashboard-prediction-list-prediction-chip-status-all") |> render_click()
      render_async(view)
      page = doc(view)

      assert listed_ids(widget(page, "prediction_list")) ==
               api_ids(%{"author" => "agent", "model" => "model-alpha-3"})

      assert_calibration(widget(page, "prediction_calibration"), unfiltered)
    end

    # Acceptance criteria:
    # - Two „Alle Prognosen“ on one dashboard keep their own filters: a
    #   status picked in the second leaves the first listing every call.
    # - A filter that matches none says so in the widget.
    # - An event naming no such widget, or a value outside the closed
    #   lists, changes nothing.
    test "two lists keep their own filters, and a filter matching none says so",
         %{conn: conn} do
      w = world()
      view = conn |> open(dashboard!(["prediction_list", "prediction_list"]))

      view
      |> element("#dashboard-prediction-list-2-prediction-chip-status-unresolved")
      |> render_click()

      render_async(view)
      page = doc(view)
      assert listed_ids(widget(page, "prediction_list")) == api_ids(%{})
      assert listed_ids(widget(page, "prediction_list", "-2")) == ["#{w.unresolved.id}"]

      view
      |> element("#dashboard-prediction-list-2-prediction-chip-author-operator")
      |> render_click()

      render_async(view)

      assert widget(doc(view), "prediction_list", "-2")
             |> Floki.find("[data-role='prediction-list-none']")
             |> text() == "No prediction matches this filter."

      render_click(view, "prediction_filter", %{
        "kind" => "prediction_list",
        "item" => "-3",
        "field" => "status",
        "choice" => "resolved"
      })

      render_click(view, "prediction_filter", %{
        "kind" => "prediction_list",
        "item" => "",
        "field" => "status",
        "choice" => "won"
      })

      render_click(view, "prediction_filter", %{
        "kind" => "prediction_list",
        "item" => "",
        "field" => "model",
        "choice" => "a\u0000b"
      })

      assert listed_ids(widget(doc(view), "prediction_list")) == api_ids(%{})
    end

    # Acceptance criteria:
    # - With no prediction recorded, each widget says how one is recorded,
    #   as the page does, and draws no chips.
    test "say how a prediction is recorded while none is", %{conn: conn} do
      base_world(name: "Leer") |> deposit!("100", day(-5))
      page = conn |> open(dashboard!(@kinds)) |> doc()

      for kind <- @kinds do
        assert widget(page, kind) |> Floki.find("[data-role='predictions-empty']") |> text() ==
                 "No prediction is recorded yet. Predictions are recorded over the API or MCP.",
               kind

        assert Floki.find(widget(page, kind), ".filter-chip") == [], kind
      end
    end
  end

  describe "while a filter's read runs" do
    # User story (S42 closing act, lens 1 F1):
    # As the operator who presses a predictions widget's author chip,
    # I want the widget to say it is loading while the figures for that
    # author are read,
    # so that a pressed chip never labels figures it does not cover.
    #
    # Acceptance criteria:
    # - In the HTML the click answers, before the new read lands, either
    #   the pressed author chip matches the drawn figures' author, or the
    #   widget carries aria-busy="true" and says in words that it is
    #   loading; for both kinds. The pressed chip stays pressed, so the
    #   chips do not jump under the operator's focus.
    # - Once the read lands, the figures are the route's for the new
    #   filters and the widget is no longer busy.
    test "a pressed author never labels figures it does not cover unless the widget is busy",
         %{conn: conn} do
      world()
      view = open(conn, dashboard!(@kinds))

      # The operator's counts line as the route answers it (one resolved
      # call, so its standard errors are none and only the line is read).
      operator = api("/api/v1/predictions/calibration", %{"author" => "operator"})["counts"]
      unresolved = operator["unresolved"] |> Map.values() |> Enum.sum()

      summary =
        "#{operator["resolved"]} resolved · #{operator["open"]} open · #{unresolved} not resolved"

      covers = %{
        "prediction_calibration" => fn widget -> drawn_calibration(widget).summary == summary end,
        "prediction_list" => fn widget ->
          listed_ids(widget) == api_ids(%{"author" => "operator"})
        end
      }

      for kind <- @kinds do
        chip = "#dashboard-#{String.replace(kind, "_", "-")}-prediction-chip-author-operator"
        html = view |> element(chip) |> render_click()
        clicked = html |> Floki.parse_document!() |> widget(kind)

        assert clicked |> Floki.find(chip) |> Floki.attribute("aria-pressed") == ["true"], kind

        busy? = Floki.attribute(clicked, "aria-busy") == ["true"]

        assert covers[kind].(clicked) or busy?,
               "#{kind}: the pressed „Operator“ labels another filter's figures, not busy"

        if busy? do
          assert clicked |> Floki.find("[data-role='prediction-reading']") |> text() =~
                   "loading",
                 kind
        end

        render_async(view)
        landed = widget(doc(view), kind)
        assert covers[kind].(landed), kind
        assert Floki.attribute(landed, "aria-busy") == [], kind
        assert Floki.find(landed, "[data-role='prediction-reading']") == [], kind
      end
    end
  end

  describe "one content in every width class" do
    # User story (S42 P1; ADR-0062's amendment of 2026-12-13, point 1):
    # As the operator reading „Prognosen“ on a phone and at the desk,
    # I want each section to draw the same rows and figures in every width,
    # so that the phone never shows less than the desk.
    #
    # Acceptance criteria:
    # - Each widget draws one form (`widget--single-form`) and no phone
    #   rows of its own: its tables opt into the section's rows under
    #   440 px (`data-rows`), the name and its leading figure on the first
    #   line (`data-lead`), every other column a pair naming itself
    #   (`data-label`).
    # - Its chips wrap in the widget (`.prediction-widget-filters`), never
    #   a sideways scroller.
    test "each widget is one form whose tables become rows", %{conn: conn} do
      world()
      page = conn |> open(dashboard!(@kinds)) |> doc()

      for kind <- @kinds do
        widget = widget(page, kind)
        assert widget |> Floki.attribute("class") |> hd() =~ "widget--single-form", kind
        assert Floki.find(widget, ".phone-rows") == [], kind
        assert Floki.find(widget, ".prediction-widget-filters") != [], kind

        tables = Floki.find(widget, "table")
        assert tables != [], kind

        for table <- tables do
          assert Floki.attribute(table, "data-rows") != [], kind

          for row <- Floki.find(table, "tbody tr") do
            cells = Floki.find(row, "td")
            assert Enum.count(cells, &(Floki.attribute(&1, "data-lead") != [])) == 1, kind

            for cell <- cells,
                Floki.attribute(cell, "data-lead") == [],
                Floki.attribute(cell, "data-name") == [],
                cell != hd(cells) do
              assert Floki.attribute(cell, "data-label") != [], "#{kind}: #{Floki.raw_html(cell)}"
            end
          end
        end
      end

      css = File.read!("priv/static/app.css")
      assert css =~ "/* --- S42 P1 begin --- */"
      assert css =~ ".prediction-widget-filters"
    end

    # User story (the S42 closing act, lens 4, finding 2, S3):
    # As the operator reading „Alle Prognosen“ on a tablet,
    # I want a call's status pill to stay on one line, and the list to
    # fit its tile,
    # so that „offen · noch 90 Tage“ reads as one pill, not two lines, and
    # nothing scrolls sideways.
    #
    # Acceptance criteria:
    # - The block `S42 P1` keeps the status pill of the widget's table
    #   whole on the grid (`white-space: nowrap`); at 700 px it broke
    #   after „noch“. The page's own table keeps its rule.
    # - With the pill whole the five columns need up to 625 px, more than
    #   a 700 px window's tile, so the list is the section's rows under
    #   820 px (`data-rows="wide"`), as „Kalibrierung“'s groups are.
    test "the list's status pill stays on one line, the list rows under 820 px", %{conn: conn} do
      world()
      page = conn |> open(dashboard!(["prediction_list"])) |> doc()

      assert [_table] =
               Floki.find(
                 widget(page, "prediction_list"),
                 ~s(table.prediction-list-table[data-rows="wide"])
               )

      css = File.read!("priv/static/app.css")
      [_, block] = String.split(css, "/* --- S42 P1 begin --- */")
      [block, _] = String.split(block, "/* --- S42 P1 end --- */")

      assert block =~
               ~r/\n\.dashboard-grid > \.dashboard-widget\.widget--row \.prediction-list-table \[data-role="prediction-status"\] \{\n  white-space: nowrap;\n\}/
    end

    # User story (the S42 closing act, lens 4, finding 1, S3):
    # As the operator reading „Kalibrierung“ at 390 to 834 px,
    # I want the Operator's row to draw no lone dash for the model it has
    # none of,
    # so that a pair always says something (DESIGN.md, 2026-12-16, „A
    # section in the narrow classes“, item 3).
    #
    # Acceptance criteria:
    # - In both widgets' tables, every pair or lead that reads nothing or
    #   a dash alone is marked `data-none`, and every one marked reads
    #   nothing or a dash alone; the Operator's model cell is one of them.
    # - The desk table still reads the dash: the mark hides it only in
    #   the section's row form.
    test "a lone dash is marked data-none, the Operator's model among them", %{conn: conn} do
      world()
      page = conn |> open(dashboard!(@kinds)) |> doc()

      for kind <- @kinds do
        cells =
          Floki.find(
            widget(page, kind),
            "table[data-rows] tbody td[data-label], table[data-rows] tbody td[data-lead]"
          )

        assert cells != [], kind

        for cell <- cells do
          empty = text(cell) in ["", "—"]
          marked = Floki.attribute(cell, "data-none") != []

          assert empty == marked,
                 "#{kind}: a cell reading #{inspect(text(cell))}, data-none: #{marked}"
        end
      end

      [operator_row] =
        page
        |> widget("prediction_calibration")
        |> Floki.find(".prediction-groups-table tbody tr")
        |> Enum.filter(&String.starts_with?(text(&1), "Operator"))

      [model] = operator_row |> Floki.find("td") |> Enum.slice(1, 1)
      assert text(model) == "—"
      assert Floki.attribute(model, "data-none") != []
    end
  end

  describe "the page" do
    # User story (S42 P1; ADR-0062's amendment of 2026-12-17, point 2):
    # As the operator, or a reader of the handbook, who follows the link
    # /predictions?author=…&model=…&status=…,
    # I want the page to open filtered as before, drawn with the widgets'
    # sections,
    # so that the documented link keeps working and the page and the
    # dashboard draw one code path.
    #
    # Acceptance criteria:
    # - /predictions?author=agent&model=model-alpha-3&status=resolved draws
    #   the route's calibration for author and model, and the route's list
    #   for all three; its one bar of chips is pressed for author and model
    #   and its status chip for the status.
    # - The page's sections are the widgets' components: its tables carry
    #   the sections' `data-rows`, and the page keeps its phone rows and
    #   its ids.
    test "answers its address as before, drawn with the widgets' components", %{conn: conn} do
      world()

      {:ok, view, _html} =
        live(conn, "/predictions?author=agent&model=model-alpha-3&status=resolved")

      page = doc(view)
      calibration = Floki.find(page, "#prediction-calibration")

      data =
        api("/api/v1/predictions/calibration", %{"author" => "agent", "model" => "model-alpha-3"})

      expected = calibration_figures(data)

      assert calibration |> Floki.find("[data-role='prediction-brier']") |> text() =~
               expected.brier

      assert calibration |> Floki.find("[data-role='prediction-counts']") |> text() ==
               expected.counts

      assert page |> Floki.find("#prediction-calibration-title") |> text() ==
               "Calibration · " <> expected.summary

      assert listed_ids(Floki.find(page, "#prediction-list")) ==
               api_ids(%{"author" => "agent", "model" => "model-alpha-3", "status" => "resolved"})

      for chip <- ~w(#prediction-chip-author-agent #prediction-chip-model-model-alpha-3
                     #prediction-chip-status-resolved) do
        assert page |> Floki.find(chip) |> Floki.attribute("aria-pressed") == ["true"], chip
      end

      assert Floki.find(page, ".workspace-section--controls > #prediction-filters") != []
      assert Floki.find(page, "#prediction-groups-table[data-rows]") != []
      assert Floki.find(page, "#prediction-list-table[data-rows]") != []
      assert Floki.find(page, "#prediction-list-phone-rows li") != []
      assert Floki.find(page, "#prediction-groups-phone-rows li") != []
    end
  end
end
