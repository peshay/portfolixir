defmodule PortfolixirWeb.DashboardDistanceWidgetTest do
  # Sprint 32 S5 (I61; boards ux-design-2026-11-25-sprint32/03 ①, 05): the
  # widget „Abstand zum Hoch“, every figure it draws, in its wide form and
  # its compact form, compared with GET /api/v1/securities/:id/metrics for
  # the same security and day, and its order with the distances that route
  # answers. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.DistanceToHigh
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

  defp percent(nil), do: "—"
  defp percent(value), do: Format.signed_percent(Decimal.new(value)) <> "%"

  # A year and more of closes for three held securities that stand at
  # different distances from their highs, and one with too few closes.
  defp seed do
    world = base_world()
    today = Clock.today()
    deposit!(world, "100000", Date.add(today, -420))

    for {name, closes} <- [
          {"Alpha Werke", ["100", "140", "120"]},
          {"Beta Linien", ["50", "55", "54"]},
          {"Gamma Netz", ["80", "120", "60"]}
        ] do
      security = create_security!(name: name)
      [first, high, last] = closes

      put_quotes!(security, [
        {Date.add(today, -400), first},
        {Date.add(today, -200), high},
        {Date.add(today, -100), first},
        {today, last}
      ])

      buy!(world, security, quantity: "10", price: first, date: Date.add(today, -390))
      security
    end
    |> then(fn securities ->
      short = create_security!(name: "Delta Kurz")
      put_quotes!(short, [{Date.add(today, -3), "10"}, {today, "11"}])
      buy!(world, short, quantity: "1", price: "10", date: Date.add(today, -3))
      securities ++ [short]
    end)
  end

  # User story (the closing act of Sprint 39, the accessibility pass):
  # As the operator who hears the widget read out under a 440 px tile,
  # I want each row's cells in the order the screen draws them, the
  # distance named as the high and the drawdown are,
  # so that what I hear is what I see.
  #
  # Acceptance criteria:
  # - At L each row's cells stand in the markup as the row under 440 px
  #   draws them: the name, the distance, its bar, the 52-week high, the
  #   largest drawdown; at XL the same without the bar.
  # - The distance cell carries its label „Abstand“, as the high and the
  #   drawdown carry theirs.
  # - The head's columns follow the cells' order, so each cell's column
  #   head is its own: „Wertpapier“, „Abstand“ (over the bar and the
  #   distance at L), „52W-Hoch“, „Größter Rückgang“; the 12-column grid
  #   draws them in the order of before (app.css, S39 R1).
  test "„Abstand zum Hoch“ rows read in the order a narrow tile draws them", %{conn: conn} do
    seed()

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Hoch gelesen",
        "layout" => [
          %{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1},
          %{"kind" => "distance_to_high", "size" => "XL", "col" => 1, "row" => 5}
        ]
      })

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    for {id, cells, heads} <- [
          {"#dashboard-distance", ~w(name value bar high drawdown),
           [{"Wertpapier", nil}, {"Abstand", "2"}, {"52W-Hoch", nil}, {"Größter Rückgang", nil}]},
          {"#dashboard-distance-2", ~w(name value high drawdown),
           [{"Wertpapier", nil}, {"Abstand", nil}, {"52W-Hoch", nil}, {"Größter Rückgang", nil}]}
        ] do
      rows = Floki.find(doc, id <> " [data-role='distance-row']")
      assert length(rows) == 4

      for {"tr", _attrs, children} <- rows do
        order =
          for {_tag, attrs, _} <- children do
            class = attrs |> Enum.into(%{}) |> Map.get("class", "")
            [_, part] = Regex.run(~r/widget-distance-table__(\w+)/, class)
            part
          end

        assert order == cells, inspect({id, order})
      end

      for row <- rows do
        value = Floki.find(row, "td.widget-distance-table__value")
        assert text(Floki.find(value, ".widget-distance-table__label")) == "Abstand"
        assert text(Floki.find(value, "[data-role='distance-value']")) =~ ~r/%|—/
      end

      head =
        for th <- Floki.find(doc, id <> " thead th"),
            do: {text([th]), th |> Floki.attribute("colspan") |> List.first()}

      assert head == heads, inspect({id, head})
    end
  end

  # User story:
  # As the operator who looks at how far each holding stands below its
  # high,
  # I want the widget to list them with the distance and the largest
  # drawdown the metrics read gives, the farthest below first,
  # so that I see the same figures an agent reads, and nothing said about
  # them.
  #
  # Acceptance criteria:
  # - L lists the held securities, the farthest below its 52-week high
  #   first, one with a refused distance last; each row's 52-week high,
  #   distance and 365-day largest drawdown equal the route's for that
  #   security today.
  # - Every width draws that one form (Sprint 39 W1): no compact form
  #   repeats the securities under 720 px.
  # - Its ⓘ states the computation basis: the 365-day window, latest ÷
  #   high − 1, own currency, a day without a close skipped.
  test "„Abstand zum Hoch“ draws the metrics read's figures, the farthest below first",
       %{conn: conn} do
    securities = seed()

    {:ok, _} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Hoch",
        "layout" => [%{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1}]
      })

    {:ok, view, _html} = live(conn, "/")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    metrics =
      Map.new(securities, fn security ->
        {security.id, api("/api/v1/securities/#{security.id}/metrics")}
      end)

    expected_order =
      securities
      |> Enum.map(
        &{&1.id, metrics[&1.id]["metrics"]["distance_to_extremes"]["distance_to_high_pct"]}
      )
      |> Enum.sort_by(fn {_id, d} -> {is_nil(d), d && Decimal.to_float(Decimal.new(d))} end)
      |> Enum.map(fn {id, _d} -> to_string(id) end)

    rows = Floki.find(doc, "#dashboard-distance [data-form='wide'] [data-role='distance-row']")
    assert Enum.map(rows, &hd(Floki.attribute(&1, "data-security-id"))) == expected_order
    assert List.last(expected_order) == to_string(List.last(securities).id)

    for row <- rows do
      id = String.to_integer(hd(Floki.attribute(row, "data-security-id")))
      payload = metrics[id]
      extremes = payload["metrics"]["distance_to_extremes"]
      drawdown = payload["metrics"]["max_drawdown"]["365d"]

      assert text(Floki.find(row, "th")) == payload["security_name"]

      assert text(Floki.find(row, "[data-role='distance-value']")) ==
               percent(extremes["distance_to_high_pct"])

      assert text(Floki.find(row, "[data-role='distance-drawdown']")) ==
               percent(drawdown["value"])

      # Every listed high is in euros: the cells carry the amount, the
      # footer's line the currency once (board 03).
      high = extremes["high"] && Format.money(Decimal.new(extremes["high"]["close"]))
      assert payload["currency_code"] == "EUR"
      assert text(Floki.find(row, "[data-role='distance-high']")) == (high || "—")
    end

    assert text(Floki.find(doc, "#dashboard-distance [data-role='distance-foot']")) ==
             "prices in EUR"

    assert Floki.find(doc, "#dashboard-distance [data-form='compact']") == []

    info = doc |> Floki.find("#dashboard-distance [data-role='section-info']") |> text()
    assert info =~ "365 days"
    assert info =~ "latest ÷ high − 1"
    assert info =~ "own currency"
  end

  # A view that holds one depot of two: Overseas Depot's securities, two
  # at the same distance, two with too few closes and two more, six that
  # L shows all of; Home Depot holds one the view does not.
  defp view_world do
    Classifications.ensure_builtins()
    today = Clock.today()
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")

    overseas =
      base_world(name: "Overseas", cash_name: "Overseas Cash", depot_name: "Overseas Depot")

    for world <- [home, overseas], do: deposit!(world, "100000", Date.add(today, -420))

    hold = fn world, name, closes ->
      security = create_security!(name: name)
      put_quotes!(security, closes)
      {first_day, first} = hd(closes)
      buy!(world, security, quantity: "1", price: first, date: first_day)
      security
    end

    year = fn first, high, last ->
      [
        {Date.add(today, -400), first},
        {Date.add(today, -200), high},
        {Date.add(today, -100), first},
        {today, last}
      ]
    end

    short = [{Date.add(today, -3), "10"}, {today, "11"}]

    hold.(home, "Outside Home", year.("100", "200", "50"))

    # Made in an order the list's is not: a refused one first.
    held = [
      hold.(overseas, "Zulu Kurz", short),
      hold.(overseas, "Uniform Tie", year.("100", "125", "100")),
      hold.(overseas, "Bravo Tie", year.("100", "125", "100")),
      hold.(overseas, "Steep Fall", year.("100", "200", "60")),
      hold.(overseas, "Near High", year.("100", "110", "108")),
      hold.(overseas, "Kilo Kurz", short)
    ]

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Overseas tag"})
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), overseas.depot, [bucket.id])
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Overseas", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])

    %{view: view, held: held}
  end

  # User story:
  # As the operator whose dashboard reads one view,
  # I want „Abstand zum Hoch“ to list only what that view holds, equal
  # distances by name and the refused ones last by name,
  # so that the list is the view's and reads the same each time.
  #
  # Acceptance criteria:
  # - On a dashboard scoped to the view, L lists the view's six securities
  #   and none of the other depot's: the farthest below its high first,
  #   two at one distance by name, two whose distance the route refuses
  #   (too few closes) last by name; each distance the one
  #   GET /api/v1/securities/:id/metrics answers.
  # - The footer's line counts no rest („Kurse in EUR“ alone); the footer
  #   names the view.
  test "„Abstand zum Hoch“ reads the dashboard's view, ties by name, the refused last",
       %{conn: conn} do
    %{view: view, held: held} = view_world()

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Übersee",
        "view_id" => view.id,
        "layout" => [%{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1}]
      })

    {:ok, live_view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    render_async(live_view)
    doc = live_view |> render() |> Floki.parse_document!()

    by_name = Map.new(held, &{&1.name, &1})

    distance = fn name ->
      api("/api/v1/securities/#{by_name[name].id}/metrics")["metrics"]["distance_to_extremes"][
        "distance_to_high_pct"
      ]
    end

    order = ["Steep Fall", "Bravo Tie", "Uniform Tie", "Near High", "Kilo Kurz", "Zulu Kurz"]

    # The order the route's distances give: ascending, ties by name, the
    # refused last by name.
    assert distance.("Bravo Tie") == distance.("Uniform Tie")
    assert distance.("Kilo Kurz") == nil and distance.("Zulu Kurz") == nil

    assert Decimal.lt?(Decimal.new(distance.("Steep Fall")), Decimal.new(distance.("Bravo Tie")))
    assert Decimal.lt?(Decimal.new(distance.("Uniform Tie")), Decimal.new(distance.("Near High")))

    rows = Floki.find(doc, "#dashboard-distance [data-form='wide'] [data-role='distance-row']")
    assert Enum.map(rows, &text(Floki.find(&1, "th"))) == order

    for row <- rows do
      name = text(Floki.find(row, "th"))
      assert text(Floki.find(row, "[data-role='distance-value']")) == percent(distance.(name))
    end

    assert Floki.find(doc, "#dashboard-distance [data-role='distance-more']") == []

    assert text(Floki.find(doc, "#dashboard-distance [data-role='distance-foot']")) ==
             "Kurse in EUR"

    refute text(Floki.find(doc, "#dashboard-distance")) =~ "Outside Home"
    assert text(Floki.find(doc, "#dashboard-distance [data-role='widget-scope']")) =~ "Overseas"
  end

  # User story:
  # As the operator whose view was deleted while the page read it, or
  # holds nothing today,
  # I want the widget to say which of the two it is,
  # so that an empty list never stands for a failed read.
  #
  # Acceptance criteria:
  # - The read of a view that no longer exists answers no rows but
  #   :no_view, drawn „Die Abstände konnten nicht geladen werden.“.
  # - A view that holds nothing answers no rows, drawn „Kein Wertpapier in
  #   dieser Ansicht im Bestand.“; neither draws a table.
  test "„Abstand zum Hoch“ tells a deleted view from an empty one" do
    {:ok, empty} = Buckets.create_view(Actor.owner_ui(), %{name: "Leer", include_all: false})
    {:ok, gone} = Buckets.create_view(Actor.owner_ui(), %{name: "Weg", include_all: false})
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), gone)

    [item] =
      [%{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1}]
      |> Widget.items(nil, [])

    draw = fn card ->
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        render_component(&DistanceToHigh.widget/1, item: item, card: card)
      end)
      |> Floki.parse_document!()
    end

    assert DistanceToHigh.read(gone.id) == %{state: :no_view}
    failed = draw.(DistanceToHigh.read(gone.id))

    assert text(Floki.find(failed, "[data-role='distance-failed']")) ==
             "Die Abstände konnten nicht geladen werden."

    assert DistanceToHigh.read(empty.id) == %{state: :ok, rows: []}
    none = draw.(DistanceToHigh.read(empty.id))

    assert text(Floki.find(none, "[data-role='distance-empty']")) ==
             "Kein Wertpapier in dieser Ansicht im Bestand."

    for doc <- [failed, none], do: assert(Floki.find(doc, "[data-role='distance-table']") == [])
  end

  # Twelve held securities, each with a year of closes that end at its own
  # distance below a high of 200 (the first at −50 %, each next 3.5
  # points nearer), the names as long as a fund's legal name.
  defp twelve do
    world = base_world()
    today = Clock.today()
    deposit!(world, "100000", Date.add(today, -420))

    for i <- 0..11 do
      security =
        create_security!(name: "Synthetic Distance Accumulating Fund #{i + 1} Class A")

      last = Decimal.add(Decimal.new(100), Decimal.mult(Decimal.new(7), Decimal.new(i)))

      put_quotes!(security, [
        {Date.add(today, -400), "100"},
        {Date.add(today, -200), "200"},
        {Date.add(today, -100), "150"},
        {today, Decimal.to_string(last)}
      ])

      buy!(world, security, quantity: "1", price: "100", date: Date.add(today, -390))
      security
    end
  end

  # User story (Sprint 39 R1; ADR-0062's amendment of 2026-12-08, point 2,
  # and of 2026-12-10, points 1 and 3; board 03 of
  # ux-design-2026-12-08-sprint38 and board 02 of
  # ux-design-2026-12-10-sprint39):
  # As the operator reading how far my holdings stand below their highs,
  # I want „Abstand zum Hoch“ L to list as many as its tile holds whole,
  # each name on one line and the distance with a bar, and XL its table,
  # so that the tile is filled and reads the same in every width.
  #
  # Acceptance criteria:
  # - L lists nine of the twelve, XL eight, the farthest below its high
  #   first; each row's high, distance and largest drawdown equal GET
  #   /api/v1/securities/:id/metrics for that security.
  # - Each name stands in its cell whole in its tooltip (`title`).
  # - Each L row draws its distance as a signed bar from zero
  #   (`Widget.bar/1`, its zero at the track's start), the largest
  #   distance listed filling 90 % of the track; an XL row draws none.
  # - The footer's line counts the rest and names the one currency:
  #   „3 weitere in der Liste · Kurse in EUR“ at L, „4 weitere …“ at XL.
  test "„Abstand zum Hoch“ L lists nine with a bar each, XL eight, the rest on the footer's line",
       %{conn: conn} do
    securities = twelve()

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Zwölf",
        "layout" => [
          %{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1},
          %{"kind" => "distance_to_high", "size" => "XL", "col" => 1, "row" => 5}
        ]
      })

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    metrics =
      Map.new(securities, fn security ->
        {to_string(security.id), api("/api/v1/securities/#{security.id}/metrics")}
      end)

    farthest_first = securities |> Enum.map(&to_string(&1.id))

    for {tile, count, rest} <- [{"#dashboard-distance", 9, 3}, {"#dashboard-distance-2", 8, 4}] do
      rows = Floki.find(doc, tile <> " [data-role='distance-row']")

      assert Enum.map(rows, &hd(Floki.attribute(&1, "data-security-id"))) ==
               Enum.take(farthest_first, count)

      for row <- rows do
        payload = metrics[hd(Floki.attribute(row, "data-security-id"))]
        extremes = payload["metrics"]["distance_to_extremes"]

        assert text(Floki.find(row, "th")) == payload["security_name"]
        assert Floki.attribute(row, "th [title]", "title") == [payload["security_name"]]

        assert text(Floki.find(row, "[data-role='distance-value']")) ==
                 percent(extremes["distance_to_high_pct"])

        assert text(Floki.find(row, "[data-role='distance-high']")) ==
                 Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
                   Format.money(Decimal.new(extremes["high"]["close"]))
                 end)

        assert text(Floki.find(row, "[data-role='distance-drawdown']")) ==
                 percent(payload["metrics"]["max_drawdown"]["365d"]["value"])
      end

      assert text(Floki.find(doc, tile <> " [data-role='distance-foot']")) ==
               "#{rest} weitere in der Liste · Kurse in EUR"
    end

    # The bars: L's, from the track's start, the farthest at 90 %.
    l_rows = Floki.find(doc, "#dashboard-distance [data-role='distance-row']")
    distances = Enum.map(l_rows, &bar_distance(&1, metrics))
    largest = distances |> Enum.map(&Decimal.abs/1) |> Enum.max(Decimal)

    for {row, distance} <- Enum.zip(l_rows, distances) do
      assert [bar] = Floki.find(row, "[data-anatomy='bar']")
      assert hd(Floki.attribute(bar, "class")) =~ "widget-bar--from-start"
      [fill] = Floki.find(bar, ".widget-bar__fill")

      width =
        distance
        |> Decimal.abs()
        |> Decimal.div(largest)
        |> Decimal.mult(90)
        |> Decimal.round(1)
        |> Decimal.to_string(:normal)

      assert Floki.attribute(fill, "style") == ["width: #{width}%"]
      assert hd(Floki.attribute(fill, "class")) =~ "is-under"
    end

    assert Floki.find(doc, "#dashboard-distance-2 [data-anatomy='bar']") == []
  end

  defp bar_distance(row, metrics) do
    payload = metrics[hd(Floki.attribute(row, "data-security-id"))]
    Decimal.new(payload["metrics"]["distance_to_extremes"]["distance_to_high_pct"])
  end

  # User story (Sprint 39 R1):
  # As the operator holding a security with no close in the last year,
  # beside one quoted in another currency,
  # I want its row to say that there is no high, and each high its own
  # currency,
  # so that a missing figure never reads as a zero and no amount reads in
  # a currency it is not in.
  #
  # Acceptance criteria:
  # - The security without a close stands last, its name whole, its high,
  #   distance and largest drawdown „—“ as GET
  #   /api/v1/securities/:id/metrics answers no high for it; its bar's
  #   track is kept (so its row is as tall as the others) and draws no
  #   fill, and is marked as having no figure.
  # - With a dollar security listed, each high carries its own currency
  #   and the footer's line names none.
  test "„Abstand zum Hoch“ L: a security with no 52-week high, and highs in two currencies",
       %{conn: conn} do
    world = base_world()
    today = Clock.today()
    deposit!(world, "100000", Date.add(today, -420))

    euro = create_security!(name: "Synthetic Euro Fund")

    put_quotes!(euro, [
      {Date.add(today, -400), "100"},
      {Date.add(today, -200), "120"},
      {today, "90"}
    ])

    buy!(world, euro, quantity: "1", price: "100", date: Date.add(today, -300))

    dollar = create_security!(name: "Synthetic Dollar Fund", currency: "USD")

    put_quotes!(dollar, [
      {Date.add(today, -400), "50"},
      {Date.add(today, -200), "60"},
      {today, "57"}
    ])

    buy!(world, dollar, quantity: "1", price: "50", date: Date.add(today, -300))

    unquoted = create_security!(name: "Synthetic Unquoted Bond")
    buy!(world, unquoted, quantity: "1", price: "100", date: Date.add(today, -300))

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Ohne Hoch",
        "layout" => [%{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 1}]
      })

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    none = api("/api/v1/securities/#{unquoted.id}/metrics")
    assert none["metrics"]["distance_to_extremes"]["high"] == nil
    assert none["metrics"]["distance_to_extremes"]["distance_to_high_pct"] == nil

    rows = Floki.find(doc, "#dashboard-distance [data-role='distance-row']")

    assert Enum.map(rows, &hd(Floki.attribute(&1, "data-security-id"))) ==
             Enum.map([euro, dollar, unquoted], &to_string(&1.id))

    [euro_row, dollar_row, unquoted_row] = rows

    assert text(Floki.find(unquoted_row, "th")) == "Synthetic Unquoted Bond"

    for role <- ~w(distance-high distance-value distance-drawdown) do
      assert text(Floki.find(unquoted_row, "[data-role='#{role}']")) == "—"
    end

    assert [bar] = Floki.find(unquoted_row, "[data-anatomy='bar']")
    assert hd(Floki.attribute(bar, "class")) =~ "is-none"
    assert Floki.find(bar, ".widget-bar__fill") == []

    assert text(Floki.find(euro_row, "[data-role='distance-high']")) ==
             Format.money(Decimal.new("120")) <> " EUR"

    assert text(Floki.find(dollar_row, "[data-role='distance-high']")) ==
             Format.money(Decimal.new("60")) <> " USD"

    assert Floki.find(doc, "#dashboard-distance [data-role='distance-foot']") == []
  end
end
