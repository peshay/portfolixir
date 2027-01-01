defmodule PortfolixirWeb.PredictionsLiveTest do
  # Wealth's tab „Prognosen“ (`/predictions`, ADR-0055 §4 and §5): the report
  # reads `Predictions.calibration_report/2`, the read
  # `GET /api/v1/predictions/calibration` answers from, so every figure is
  # compared with the API's answer for the same filter. What a section says
  # for given calls is dashboard/widgets/prediction_calibration_test.exs and
  # prediction_list_test.exs beside it.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers,
    only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Predictions
  alias PortfolixirWeb.Format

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

  defp world do
    gear = create_security!(name: "Synthetic Gearworks AG", ticker: nil, currency: "EUR")
    harbor = create_security!(name: "Synthetic Harbor Co", ticker: nil, currency: "EUR")

    {:ok, index} =
      Catalog.create_security(operator(), %{
        name: "Synthetic Industrial Index",
        currency_code: "EUR",
        asset_class: "etf",
        is_benchmark: true
      })

    # Gearworks +10 %, Harbor -5 %, the index +3 %, from -100 to -10.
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

    # Unresolved: Gearworks has no close within 7 days of -80.
    unresolved =
      predict!(agent(), gear, -80, %{"model" => "model-alpha-3", "probability" => "0.90"})

    # Due: past its day, waiting for Harbor's close.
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
      hit_a2: hit_a2,
      miss_a3: miss_a3,
      miss_index: miss_index,
      hit_op: hit_op,
      unresolved: unresolved,
      due: due,
      open: open
    }
  end

  @calibration "/api/v1/predictions/calibration"
  @predictions "/api/v1/predictions"

  defp d(string), do: Decimal.new(string)
  defp places(figure, places), do: Format.decimal(d(figure), places)
  defp percent(figure), do: Format.percent(d(figure))

  defp listed(view),
    do:
      view
      |> document()
      |> Floki.find("#prediction-list-table tr[data-role='prediction-row']")
      |> Floki.attribute("data-prediction-id")

  defp ids(predictions), do: Enum.map(predictions, &"#{&1.id}")
  defp row(prediction), do: "tr[data-prediction-id='#{prediction.id}']"

  # The calibration cards as the API's answer reads on the page.
  defp assert_cards(view, data) do
    %{"brier" => brier, "hit_rate" => hit, "counts" => counts} = data
    unresolved = counts["unresolved"] |> Map.values() |> Enum.sum()

    assert text(view, "[data-role='prediction-brier']") ==
             "Brier score #{places(brier["score"], 3)} ± #{places(brier["standard_error"], 3)} " <>
               "± standard error · reference #{places(brier["reference"], 2)} = always 50 % · " <>
               "lower is better"

    assert text(view, "[data-role='prediction-sharpness']") =~
             "Sharpness #{places(data["sharpness"], 2)}"

    assert text(view, "[data-role='prediction-hit-rate']") ==
             "Hit rate #{percent(hit["rate"])} % ± #{percent(hit["standard_error"])} pp " <>
               "standard error · mean stated #{percent(hit["mean_probability"])} %"

    assert text(view, "[data-role='prediction-counts']") ==
             "Resolved #{counts["resolved"]} #{counts["open"]} open and #{unresolved} not " <>
               "resolved count in no score"
  end

  # The rows by author and model as the API's answer reads, in the table and on
  # the phone: the operator, the agent over all its models, then each model.
  defp assert_groups(view, groups) do
    by = fn key, value -> Enum.find(groups[key], &(&1[key] == value)) end

    rows = [
      {"Operator —", "Operator", by.("author", "operator")},
      {"Agent all models", "Agent", by.("author", "agent")},
      {"Agent model-alpha-2", "Agent · model-alpha-2", by.("model", "model-alpha-2")},
      {"Agent model-alpha-3", "Agent · model-alpha-3", by.("model", "model-alpha-3")}
    ]

    {table, phone} =
      for {in_table, on_phone, group} <- rows do
        %{"brier" => brier, "hit_rate" => hit, "counts" => %{"resolved" => resolved}} = group
        score = "#{places(brier["score"], 3)} ± #{error(brier, &places(&1, 3))}"
        rate = "#{percent(hit["rate"])} % ± #{error(hit, &"#{percent(&1)} pp")}"
        sharpness = places(group["sharpness"], 2)
        mean = "#{percent(hit["mean_probability"])} %"

        {"#{in_table} #{resolved} #{score} #{sharpness} #{rate} #{mean}",
         "#{on_phone} #{resolved} resolved · sharpness #{sharpness} · mean stated #{mean} " <>
           "#{score} Hit rate #{rate}"}
      end
      |> Enum.unzip()

    # A no-break space keeps an error with its sign.
    drawn = fn rows -> view |> texts(rows) |> Enum.map(&String.replace(&1, "\u00A0", "")) end

    assert drawn.("#prediction-groups-table tbody tr") == table
    assert drawn.("#prediction-groups-phone-rows > li") == phone
  end

  # One resolved call has no standard error: the row says so, never ± 0.
  defp error(%{"standard_error" => nil}, _written), do: "—"
  defp error(%{"standard_error" => error}, written), do: written.(error)

  # User story (ADR-0055 §4):
  # As the operator asking how much weight the agent's calls deserve,
  # I want the calibration report on its own Wealth tab, per author and model and
  # filtered by both,
  # so that I read the scores with their uncertainty without the API.
  #
  # Acceptance criteria:
  # - "Predictions" is Wealth's last tab, current on the page; the subtitle says
  #   it spans every security, whatever the view.
  # - The cards and the rows by author and model are the API's.
  # - A chip filters the report and puts the filter in the address; an address
  #   with an author and a model opens filtered; a model no stored one can be
  #   filters nothing.
  test "the report is the API's calibration, filtered by its chips and its address", %{conn: conn} do
    world()
    view = open(conn, "/predictions")

    tabs = view |> document() |> Floki.find("nav[data-role='area-tabs'] a.area-tab")
    assert length(tabs) == 7
    assert tabs |> List.last() |> Floki.attribute("href") == ["/predictions"]
    assert tabs |> List.last() |> Floki.attribute("aria-current") == ["page"]

    assert render(view) =~
             "How well the recorded predictions have scored · across all securities, independent of the view"

    everything = "Calibration · 4 resolved · 2 open · 1 not resolved"
    assert text(view, "#prediction-calibration-title") == everything

    report = api_data(@calibration)
    assert_cards(view, report)
    assert_groups(view, report["groups"])

    # The chips stand in Wealth's control band, whose gutter keeps them off the
    # screen's edge.
    assert has_element?(
             view,
             ".workspace-section.workspace-section--controls > #prediction-filters"
           )

    view |> element("#prediction-chip-author-agent") |> render_click()
    assert_patch(view, "/predictions?author=agent")
    settle(view)
    assert has_element?(view, "#prediction-chip-author-agent[aria-pressed='true']")
    assert_cards(view, api_data(@calibration, %{"author" => "agent"}))

    view |> element("#prediction-chip-model-model-alpha-3") |> render_click()
    assert_patch(view, "/predictions?author=agent&model=model-alpha-3")

    view = open(conn, "/predictions?author=agent&model=model-alpha-3")

    assert_cards(
      view,
      api_data(@calibration, %{"author" => "agent", "model" => "model-alpha-3"})
    )

    # A second click on the pressed model chip clears it.
    view |> element("#prediction-chip-model-model-alpha-3") |> render_click()
    assert_patch(view, "/predictions?author=agent")

    view = open(conn, "/predictions?model=%00")
    assert text(view, "#prediction-calibration-title") == everything
    assert length(listed(view)) == 7
  end

  # User story (ADR-0055 §5 "the due query"):
  # As the operator checking which calls are due,
  # I want every prediction across securities in one list, newest first, with
  # status chips and the due query,
  # so that I find the calls the agent should look at without opening each
  # security.
  #
  # Acceptance criteria:
  # - Each call: the day it was made and its author, the security, a link to its
  #   Predictions tab, the claim, the probability, the state (an unresolved call
  #   with its reason) and the excess once resolved.
  # - The chips count All, Open, Due, Resolved and Not resolved; Due is the API's
  #   `due_before` today; a chip puts `status` in the address.
  # - The author and the model narrow the list too.
  test "the list across securities, with the status chips and the due query", %{conn: conn} do
    w = world()
    view = open(conn, "/predictions")

    all = [w.open, w.due, w.unresolved, w.hit_op, w.miss_index, w.miss_a3, w.hit_a2]
    assert listed(view) == ids(all)

    assert view
           |> document()
           |> Floki.find("#prediction-list-phone-rows li")
           |> Floki.attribute("data-prediction-id") == ids(all)

    assert text(view, "#prediction-status-chips") ==
             "All 7 Open 2 Due 1 Resolved 4 Not resolved 1"

    assert text(view, row(w.miss_index)) ==
             "#{Format.date(day(-98))} Agent · model-alpha-3 Synthetic Gearworks AG " <>
               "Underperforms Synthetic Industrial Index by #{Format.date(day(-10))} " <>
               "55 % missed +7.00 pp"

    assert text(view, "#prediction-list-phone-rows li[data-prediction-id='#{w.miss_index.id}']") ==
             "Synthetic Gearworks AG Underperforms Synthetic Industrial Index by " <>
               "#{Format.date(day(-10))} · 55 % #{Format.date(day(-98))} · " <>
               "Agent · model-alpha-3 +7.00 pp missed"

    assert has_element?(
             view,
             "#{row(w.miss_index)} a[href='/securities/#{w.gear.id}?tab=predictions']"
           )

    assert text(view, row(w.unresolved)) =~ "not resolved no start close"

    view |> element("#prediction-chip-status-due") |> render_click()
    assert_patch(view, "/predictions?status=due")

    due = api_data(@predictions, %{"due_before" => Date.to_iso8601(Clock.today())})["predictions"]
    assert listed(view) == Enum.map(due, &"#{&1["id"]}")
    assert listed(view) == ids([w.due])
    assert text(view, row(w.due)) =~ "open · waiting for the close"

    view = open(conn, "/predictions?author=operator&status=resolved")
    assert listed(view) == ids([w.hit_op])

    # An address with all three opens filtered by them, each chip pressed.
    filtered = open(conn, "/predictions?author=agent&model=model-alpha-3&status=resolved")

    three = %{"author" => "agent", "model" => "model-alpha-3", "status" => "resolved"}
    answered = api_data(@predictions, three)["predictions"]
    assert listed(filtered) == Enum.map(answered, &"#{&1["id"]}")
    assert listed(filtered) == ids([w.miss_index, w.miss_a3])

    counts = api_data(@calibration, Map.delete(three, "status"))["counts"]
    assert counts["resolved"] == 2

    assert text(filtered, "#prediction-calibration-title") ==
             "Calibration · 2 resolved · #{counts["open"]} open · 1 not resolved"

    for chip <- ~w(author-agent model-model-alpha-3 status-resolved),
        do: assert(has_element?(filtered, "#prediction-chip-#{chip}[aria-pressed='true']"), chip)
  end

  # How many calls `queries` resolved: resolving one against a fixed rate reads
  # its security's start close and its end close, one query each.
  defp resolved(queries),
    do: div(Enum.count(queries, &(&1.query =~ ~s(FROM "security_quotes"))), 2)

  # User story (#1505, N-28 of the security review of 2026-11-11):
  # As the operator whose agent has recorded calls for years,
  # I want the page to work through them once, beside its frame, and the list to
  # open with the newest hundred and a button for the next,
  # so that a record nobody may shorten does not make the page slower each month.
  #
  # Acceptance criteria:
  # - The page answers before a call is resolved, busy.
  # - A load resolves each call once, for the report and the list together.
  # - Under the hundred stand how many of how many are shown, by the status
  #   pressed, and the button; it resolves the calls that are not loaded yet
  #   and no other.
  # - After a load the focus goes to the first call it brought.
  # - Another status opens with its own newest hundred and resolves none again.
  test "a long list opens with the newest hundred, each call resolved once", %{conn: conn} do
    gear = create_security!(name: "Synthetic Gearworks AG", ticker: nil, currency: "EUR")
    put_quotes!(gear, [{day(-100), "100"}, {day(-10), "110"}])
    model = %{"model" => "model-alpha-2"}
    calls = for _n <- 1..103, do: predict!(agent(), gear, -100, model)
    open = predict!(operator(), gear, -2, %{"resolves_on" => Date.to_iso8601(day(60))})
    newest = ids([open | Enum.reverse(calls)])

    frame = conn |> get("/predictions") |> html_response(200)

    assert frame |> document() |> Floki.find("[data-role='predictions-skeleton'][aria-busy]") !=
             []

    {view, queries} = capture_all_queries(fn -> open(conn, "/predictions") end)
    assert resolved(queries) == 103
    assert text(view, "[data-role='prediction-counts']") =~ "Resolved 103 1 open"

    more = "#prediction-list-more"
    assert listed(view) == Enum.take(newest, 100)
    assert text(view, more) == "100 of 104 predictions Load 4 more"

    {_page, queries} =
      capture_all_queries(fn ->
        view |> element(more <> " button") |> render_click()
        settle(view)
      end)

    # The first of the four is among the newest hundred resolved ones.
    assert resolved(queries) == 3
    assert listed(view) == newest
    assert text(view, more) == "104 of 104 predictions"

    first = Enum.at(newest, 100)
    assert_push_event(view, "focus-into-view", %{first: selector, block: "nearest"})
    assert view |> document() |> Floki.find(selector) |> length() == 2
    assert selector =~ "[data-prediction-id='#{first}']"

    {_page, queries} =
      capture_all_queries(fn ->
        view |> element("#prediction-chip-status-resolved") |> render_click()
        settle(view)
      end)

    assert resolved(queries) == 0
    assert listed(view) == newest |> tl() |> Enum.take(100)
    assert text(view, more) == "100 of 103 predictions Load 3 more"
  end

  # User story (#1505):
  # As the operator who presses an author on the page,
  # I want the figures of the filter before to stay, marked as such, until the
  # author's are read,
  # so that a pressed chip never labels figures it does not cover.
  test "the figures stay marked until the pressed author's are read", %{conn: conn} do
    w = world()
    view = open(conn, "/predictions")
    busy = &(&1 |> document() |> Floki.find("section[aria-busy='true']") |> Floki.attribute("id"))
    assert busy.(view) == []

    clicked = view |> element("#prediction-chip-author-operator") |> render_click()
    assert busy.(clicked) == ["prediction-calibration", "prediction-list"]
    assert text(clicked, "[data-role='prediction-reading']") =~ "figures of the previous filter"
    assert length(listed(clicked)) == 7

    settle(view)
    assert busy.(view) == []
    refute has_element?(view, "[data-role='prediction-reading']")
    assert listed(view) == ids([w.open, w.hit_op])
  end

  # User story (ADR-0055 §5):
  # As the operator before the first call is recorded,
  # I want the page to say there is none yet and how one is recorded,
  # so that an empty report is not mistaken for a broken one.
  test "the empty report says how a prediction is recorded", %{conn: conn} do
    view = open(conn, "/predictions")

    assert text(view, "[data-role='predictions-empty']") ==
             "No prediction is recorded yet. Predictions are recorded over the API or MCP."

    refute has_element?(view, "[data-role='prediction-brier']")
    refute has_element?(view, "#prediction-list-table")

    view = conn |> german() |> open("/predictions")
    assert text(view, ".area-tab[href='/predictions']") == "Prognosen"
  end

  # User story:
  # As the operator who switched the privacy mode on before sharing my screen,
  # I want the report and the list to read as they do without it,
  # so that the mode hides amounts, not the scores of my predictions: a
  # probability, a score, its error and an excess are ratios.
  test "the report and the list read in the privacy mode as without it", %{conn: conn} do
    world()
    plain = open(conn, "/predictions")

    private = conn |> put_preference_cookie("portfolixir_privacy", "on") |> open("/predictions")

    assert has_element?(private, "#privacy-mode[data-privacy-mode='on']")
    assert text(private, "main") == text(plain, "main")
  end
end
