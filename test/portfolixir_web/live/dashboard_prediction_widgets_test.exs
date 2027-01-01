defmodule PortfolixirWeb.DashboardPredictionWidgetsTest do
  # The sections of the page „Prognosen“ on a dashboard, „Kalibrierung“
  # and „Alle Prognosen“ (ADR-0055 §§4-5): the author, the model and the
  # status are each widget's own filters, kept for the page's life by the
  # item, never stored; every figure and row is its route's answer for the
  # same filters. The page /predictions, with its one bar and its address,
  # is predictions_live_test.exs; that a pressed chip sends its own choice
  # test/browser/prediction_filters_test.exs; that the status pill is whole
  # test/browser/dashboard_widths_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, create_security!: 1, day: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Predictions
  alias PortfolixirWeb.Format

  @kinds ~w(prediction_calibration prediction_list)
  @calibration "#dashboard-prediction-calibration"
  @list "#dashboard-prediction-list"

  defp predict!(actor, security, made, attrs) do
    {:ok, made_at} = DateTime.new(day(made), ~T[12:00:00.000000], "Etc/UTC")

    {:ok, prediction} =
      Predictions.create_prediction(
        actor,
        Map.merge(
          %{
            "security_id" => security.id,
            "direction" => "outperform",
            "benchmark" => "rate:0",
            "resolves_on" => Date.to_iso8601(day(-10))
          },
          attrs
        ),
        now: made_at
      )

    prediction
  end

  # Four resolved calls (two hits, two misses) by two authors and two
  # models, one not resolved, one due and one open; and cash, so the
  # dashboard draws its widgets and not the first-run wizard.
  defp world! do
    deposit!(base_world(), "1000", day(-200))
    gear = create_security!(name: "Synthetic Gearworks AG")
    harbor = create_security!(name: "Synthetic Harbor Co")

    {:ok, index} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Synthetic Industrial Index",
        currency_code: "EUR",
        asset_class: "etf",
        is_benchmark: true
      })

    put_quotes!(gear, [{day(-100), "100"}, {day(-10), "110"}])
    put_quotes!(harbor, [{day(-100), "100"}, {day(-10), "95"}])
    put_quotes!(index, [{day(-100), "200"}, {day(-10), "206"}])

    agent = Actor.api_token_rw("research-agent")
    operator = Actor.owner_ui()

    predict!(agent, gear, -100, %{"model" => "model-alpha-2", "probability" => "0.70"})
    predict!(agent, harbor, -99, %{"model" => "model-alpha-3", "probability" => "0.60"})

    against_index =
      predict!(agent, gear, -98, %{
        "model" => "model-alpha-3",
        "direction" => "underperform",
        "probability" => "0.55",
        "benchmark" => "security:#{index.id}"
      })

    operators =
      predict!(operator, harbor, -97, %{"direction" => "underperform", "probability" => "0.80"})

    unresolved =
      predict!(agent, gear, -80, %{"model" => "model-alpha-3", "probability" => "0.90"})

    due =
      predict!(agent, harbor, -40, %{
        "model" => "model-alpha-2",
        "probability" => "0.75",
        "resolves_on" => Date.to_iso8601(day(-2))
      })

    predict!(operator, gear, -2, %{
      "probability" => "0.65",
      "resolves_on" => Date.to_iso8601(day(60))
    })

    %{
      gear: gear,
      against_index: against_index,
      operators: operators,
      unresolved: unresolved,
      due: due
    }
  end

  defp board!(kinds), do: dashboard!("Prognosen", stacked(for kind <- kinds, do: {kind, "row"}))

  defp press(view, widget, chip),
    do: view |> element("#{widget}-prediction-chip-#{chip}") |> render_click()

  defp pressed(page, widget) do
    for chip <- page |> document() |> Floki.find("#{widget} .filter-chip[aria-pressed='true']"),
        do: chip |> Floki.attribute("id") |> hd() |> String.replace(~r/^.*-prediction-chip-/, "")
  end

  defp plain(value, places), do: value |> Decimal.new() |> Format.plain_decimal(places)
  defp percent(value), do: value |> Decimal.new() |> Format.percent()

  # The calibration's counts line, as the route counts.
  defp counts_line(%{"counts" => counts}) do
    "#{counts["resolved"]} resolved · #{counts["open"]} open · " <>
      "#{unresolved(counts)} not resolved"
  end

  defp unresolved(counts), do: counts["unresolved"] |> Map.values() |> Enum.sum()

  # The report the widget draws is the route's for the filters: the cards,
  # the counts line, the row of the agent's calls, a row per author and per
  # model, the bands' counts.
  defp assert_calibration(page, filters) do
    data = api_data("/api/v1/predictions/calibration", filters)
    %{"brier" => brier, "hit_rate" => hit, "counts" => counts, "groups" => groups} = data
    drawn = fn role -> text(page, "#{@calibration} [data-role='prediction-#{role}']") end

    for {role, figure} <- [
          {"brier",
           "Brier score #{plain(brier["score"], 3)} ± #{plain(brier["standard_error"], 3)}"},
          {"sharpness", "Sharpness #{plain(data["sharpness"], 2)}"},
          {"hit-rate", "Hit rate #{percent(hit["rate"])} %"},
          {"counts",
           "Resolved #{counts["resolved"]} #{counts["open"]} open and #{unresolved(counts)} " <>
             "not resolved count in no score"},
          {"bands",
           Enum.map_join(data["bands"], " · ", &"#{&1["from"]}–#{&1["to"]}: #{&1["count"]}")}
        ],
        do: assert(drawn.(role) =~ figure, "#{inspect(filters)}: #{role} reads #{drawn.(role)}")

    assert drawn.("calibration-summary") == counts_line(data)

    # Between „±“ and its error stands a no-break space.
    rows =
      for row <- texts(page, @calibration <> " .prediction-groups-table tbody tr"),
          do: String.replace(row, "±\u00A0", "±")

    models = for %{"model" => model} <- groups["model"], is_binary(model), do: model
    assert length(rows) == length(groups["author"]) + length(models)

    assert [agent] = Enum.filter(groups["author"], &(&1["author"] == "agent"))
    %{"brier" => brier, "hit_rate" => hit} = agent

    assert ("Agent all models #{agent["counts"]["resolved"]} " <>
              "#{plain(brier["score"], 3)} ± #{plain(brier["standard_error"], 3)} " <>
              "#{plain(agent["sharpness"], 2)} " <>
              "#{percent(hit["rate"])}% ± #{percent(hit["standard_error"])}\u00A0pp " <>
              "#{percent(hit["mean_probability"])}%") in rows
  end

  defp listed(page, widget \\ @list) do
    page
    |> document()
    |> Floki.find(widget <> " tr[data-role='prediction-row']")
    |> Enum.flat_map(&Floki.attribute(&1, "data-prediction-id"))
  end

  defp route_ids(filters),
    do: Enum.map(api_data("/api/v1/predictions", filters)["predictions"], &"#{&1["id"]}")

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
  #   it. Nothing is stored: a fresh load opens unfiltered.
  # - Its ⓘ carries the computation basis the page prints; its foot says
  #   „all securities · independent of the view“ and leads nowhere.
  test "„Kalibrierung“ draws the route's report for its own author and model", %{conn: conn} do
    world!()
    stored = board!(["prediction_calibration"])
    view = open(conn, "/")
    assert_calibration(view, %{})

    assert text(view, @calibration <> " [data-role='widget-foot']") ==
             "all securities · independent of the view"

    refute has_element?(view, @calibration <> " [data-role='widget-foot'] a")

    assert view |> texts(@calibration <> " [data-role='section-info']") |> Enum.join() =~
             "Brier score: the mean of (p − o)² over the resolved predictions"

    assert text(view, @calibration <> " [data-role='prediction-basis']") =~
             "Basis: every resolved prediction once"

    agent = %{"author" => "agent"}

    for {chip, filters, model} <- [
          {"author-agent", agent, []},
          {"model-model-alpha-3", Map.put(agent, "model", "model-alpha-3"),
           ["model-model-alpha-3"]},
          {"model-model-alpha-3", agent, []}
        ] do
      press(view, @calibration, chip)
      settle(view)
      assert_calibration(view, filters)
      assert pressed(view, @calibration) == ["author-agent" | model]
    end

    assert Dashboards.get_dashboard(stored.id).layout == stored.layout
    assert_calibration(open(conn, "/"), %{})
  end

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
  test "„Alle Prognosen“ lists the route's rows for its own status, author and model", %{
    conn: conn
  } do
    world = world!()
    board!(@kinds)
    view = open(conn, "/")

    chips = @list <> " [data-role='prediction-status-chips']"
    assert length(listed(view)) == 7
    assert listed(view) == route_ids(%{})
    assert text(view, chips) == "All 7 Open 2 Due 1 Resolved 4 Not resolved 1"

    row = @list <> " tr[data-prediction-id='#{world.against_index.id}'] "
    assert has_element?(view, row <> "a[href='/securities/#{world.gear.id}?tab=predictions']")

    assert text(view, @list <> " [data-role='widget-foot']") ==
             "all securities · independent of the view"

    refute has_element?(view, @list <> " [data-role='widget-foot'] a")

    today = Date.to_iso8601(Clock.today())

    for {pressed, filters, ids, counts} <- [
          {["status-resolved"], %{"status" => "resolved"}, nil,
           "All 7 Open 2 Due 1 Resolved 4 Not resolved 1"},
          {["author-operator"], %{"status" => "resolved", "author" => "operator"},
           [world.operators.id], "All 2 Open 1 Due 0 Resolved 1 Not resolved 0"},
          {["author-agent", "status-due"], %{"author" => "agent", "due_before" => today},
           [world.due.id], "All 5 Open 1 Due 1 Resolved 3 Not resolved 1"},
          {["model-model-alpha-3", "status-all"],
           %{"author" => "agent", "model" => "model-alpha-3"}, nil,
           "All 3 Open 0 Due 0 Resolved 2 Not resolved 1"}
        ] do
      for chip <- pressed, do: press(view, @list, chip)
      settle(view)
      assert {pressed, listed(view)} == {pressed, route_ids(filters)}
      if ids, do: assert(listed(view) == Enum.map(ids, &"#{&1}"))
      assert {pressed, text(view, chips)} == {pressed, counts}
      assert_calibration(view, %{})
    end
  end

  # User story (S42 P1):
  # As the operator who keeps two lists side by side,
  # I want each to keep its own filters and to say when none matches,
  # so that I compare two choices, and a request naming no such widget or no
  # such choice changes neither.
  test "two lists keep their own filters, and a filter matching none says so", %{conn: conn} do
    world = world!()
    board!(["prediction_list", "prediction_list"])
    view = open(conn, "/")

    press(view, @list <> "-2", "status-unresolved")
    settle(view)
    assert listed(view) == route_ids(%{})
    assert listed(view, @list <> "-2") == ["#{world.unresolved.id}"]

    press(view, @list <> "-2", "author-operator")
    settle(view)

    assert text(view, @list <> "-2 [data-role='prediction-list-none']") ==
             "No prediction matches this filter."

    for {item, field, choice} <- [
          {"-3", "status", "resolved"},
          {"", "status", "won"},
          {"", "model", "a\u0000b"}
        ] do
      render_click(view, "prediction_filter", %{
        "kind" => "prediction_list",
        "item" => item,
        "field" => field,
        "choice" => choice
      })

      settle(view)
      assert {field, choice, listed(view)} == {field, choice, route_ids(%{})}
    end
  end

  # User story (#1505, N-28 of the security review of 2026-11-11):
  # As the operator who keeps both sections beside each other for years,
  # I want them to work through the recorded calls once, and each list to open
  # with its newest hundred and a button for the next,
  # so that a record nobody may shorten does not make the dashboard slower each
  # month.
  #
  # Acceptance criteria:
  # - „Kalibrierung“ and „Alle Prognosen“ on the same filters resolve each call
  #   once for both.
  # - A list's button loads the next calls of that list alone and hands the
  #   focus to the first of them; another choice opens with its newest again.
  # - A request naming no list of the dashboard changes nothing.
  test "each call is resolved once for both, and a list loads more", %{conn: conn} do
    deposit!(base_world(), "1000", day(-200))
    gear = create_security!(name: "Synthetic Gearworks AG")
    put_quotes!(gear, [{day(-100), "100"}, {day(-10), "110"}])
    agent = Actor.api_token_rw("research-agent")
    call = %{"model" => "model-alpha-2", "probability" => "0.70"}
    newest = for _n <- 1..103, do: predict!(agent, gear, -100, call).id
    newest = newest |> Enum.reverse() |> Enum.map(&"#{&1}")

    board!(@kinds ++ ["prediction_list"])
    {view, queries} = capture_all_queries(fn -> open(conn, "/") end)

    # Resolving a call reads its security's start close and its end close.
    assert Enum.count(queries, &(&1.query =~ ~s(FROM "security_quotes"))) == 2 * 103
    assert text(view, @calibration <> " [data-role='prediction-counts']") =~ "Resolved 103"

    foot = &text(view, &1 <> " .load-more")
    second = @list <> "-2"
    for list <- [@list, second], do: assert(listed(view, list) == Enum.take(newest, 100))
    assert foot.(second) == "100 of 103 predictions Load 3 more"

    render_click(view, "prediction_more", %{"item" => "-3"})
    view |> element(second <> " .load-more button") |> render_click()
    settle(view)
    assert listed(view, second) == newest
    assert foot.(second) == "103 of 103 predictions"
    assert foot.(@list) == "100 of 103 predictions Load 3 more"

    link = "#{second}-prediction-list-table [data-prediction-id='#{Enum.at(newest, 100)}'] a"
    assert has_element?(view, link)
    assert_push_event(view, "focus-into-view", %{first: selector, block: "nearest"})
    assert link in String.split(selector, ", ")

    press(view, second, "status-resolved")
    settle(view)
    assert listed(view, second) == Enum.take(newest, 100)
  end

  # User story (S42 P1):
  # As the operator whose agent has recorded no prediction,
  # I want each widget to say how one is recorded, as the page does, and to
  # draw no chips,
  # so that an empty report is not taken for a broken one.
  test "both say how a prediction is recorded while none is", %{conn: conn} do
    deposit!(base_world(), "100", day(-5))
    board!(@kinds)
    view = open(conn, "/")

    for widget <- [@calibration, @list] do
      assert {widget, text(view, widget <> " [data-role='predictions-empty']")} ==
               {widget,
                "No prediction is recorded yet. Predictions are recorded over the API or MCP."}

      refute has_element?(view, widget <> " .filter-chip")
    end
  end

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
  test "a pressed author never labels figures it does not cover unless the widget is busy", %{
    conn: conn
  } do
    world!()
    board!(@kinds)
    view = open(conn, "/")
    operator = %{"author" => "operator"}
    line = counts_line(api_data("/api/v1/predictions/calibration", operator))
    summary = @calibration <> " [data-role='prediction-calibration-summary']"

    for {widget, covers} <- [
          {@calibration, &(text(&1, summary) == line)},
          {@list, &(listed(&1) == route_ids(operator))}
        ] do
      clicked = press(view, widget, "author-operator")
      assert "author-operator" in pressed(clicked, widget)

      if attribute(clicked, widget, "aria-busy") == "true",
        do: assert(text(clicked, widget <> " [data-role='prediction-reading']") =~ "loading"),
        else: assert(covers.(clicked), "#{widget}: „Operator“ labels another filter's figures")

      settle(view)
      assert covers.(view), widget
      assert attribute(view, widget, "aria-busy") == nil, widget
      refute has_element?(view, widget <> " [data-role='prediction-reading']")
    end
  end

  # User story (S42 P1; ADR-0062's amendment of 2026-12-13, point 1;
  # DESIGN.md, 2026-12-16, „A section in the narrow classes“, item 3):
  # As the operator reading „Prognosen“ on a phone and at the desk,
  # I want each section's table as rows that lead with one figure and name
  # every other column, a pair without a figure left out,
  # so that the phone never shows less than the desk, and a pair always says
  # something.
  #
  # Acceptance criteria:
  # - Each table opts in to the rows (`data-rows`); in each row one cell
  #   leads (`data-lead`), the first or the one marked `data-name` names it,
  #   every other names itself (`data-label`). No phone rows of the page's.
  # - Every pair or lead that reads nothing or a dash alone is marked
  #   `data-none`, and no other is; the Operator's model cell is one.
  test "each section's tables become rows with a lead, named pairs and no lone dash", %{
    conn: conn
  } do
    world!()
    board!(@kinds)
    page = conn |> open("/") |> document()
    marked = fn cell, name -> Floki.attribute(cell, name) != [] end

    for widget <- [@calibration, @list] do
      assert "widget--single-form" in classes(page, widget)
      assert Floki.find(page, widget <> " .phone-rows") == []
      assert length(Floki.find(page, widget <> " .prediction-widget-filters")) == 1

      tables = Floki.find(page, widget <> " table")
      assert tables != [] and Enum.all?(tables, &marked.(&1, "data-rows"))

      for row <- Floki.find(tables, "tbody tr"), [first | cells] = Floki.find(row, "td") do
        assert Enum.count([first | cells], &marked.(&1, "data-lead")) == 1, text(row)

        nameless =
          Enum.reject(cells, fn cell ->
            Enum.any?(~w(data-lead data-name data-label), &marked.(cell, &1))
          end)

        assert Enum.map(nameless, &Floki.raw_html/1) == []
      end

      for cell <- Floki.find(tables, "tbody td[data-label], tbody td[data-lead]"),
          do:
            assert(
              {text(cell), marked.(cell, "data-none")} == {text(cell), text(cell) in ["", "—"]}
            )
    end

    # The list is rows in every width its whole pills do not fit in.
    assert attribute(page, @list <> " .prediction-list-table", "data-rows") == "wide"

    [operator] =
      page
      |> Floki.find(@calibration <> " .prediction-groups-table tbody tr")
      |> Enum.filter(&String.starts_with?(text(&1), "Operator"))

    assert text(operator, "td[data-none]:nth-child(2)") == "—"
  end
end
