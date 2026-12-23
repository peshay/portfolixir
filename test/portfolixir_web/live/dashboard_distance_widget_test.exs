defmodule PortfolixirWeb.DashboardDistanceWidgetTest do
  # The widget „Abstand zum Hoch“ on a dashboard (Sprint 32 S5; I61; boards
  # ux-design-2026-11-25-sprint32/03 ①, 05): every figure it draws compared
  # with GET /api/v1/securities/:id/metrics for the same security and day,
  # its order with the distances that route answers. What the module draws
  # from a row is test/portfolixir_web/dashboard/widgets/distance_to_high_test.exs.
  # Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, signed_percent: 1, text: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.Format

  defp percent(nil), do: "—"
  defp percent(value), do: signed_percent(value)

  # `name` held in `world`'s depot since its first close, `closes` its
  # stored closes as `{days ago, close}`.
  defp hold!(world, name, closes) do
    today = Clock.today()
    security = create_security!(name: name)
    put_quotes!(security, for({ago, close} <- closes, do: {Date.add(today, -ago), close}))
    [{first_day, first} | _] = closes
    buy!(world, security, quantity: "1", price: first, date: Date.add(today, -first_day))
    security
  end

  # A year and more of closes: the first, the high, one between, today's.
  defp year(first, high, between, last),
    do: [{400, first}, {200, high}, {100, between}, {0, last}]

  # Too few closes for a distance: the metrics read refuses it.
  @short [{3, "10"}, {0, "11"}]

  defp metrics(security), do: api_data("/api/v1/securities/#{security.id}/metrics")

  defp rows(view, tile),
    do: view |> document() |> Floki.find(tile <> " [data-role='distance-row']")

  # User story (Sprint 39 R1; ADR-0062's amendment of 2026-12-08, point 2,
  # and of 2026-12-10, points 1 and 3; board 03 of
  # ux-design-2026-12-08-sprint38 and board 02 of
  # ux-design-2026-12-10-sprint39):
  # As the operator reading how far my holdings stand below their highs,
  # I want „Abstand zum Hoch“ L to list as many as its tile holds whole,
  # each name on one line and the distance with a bar, and XL its table,
  # with the figures the metrics read gives an agent and nothing said about
  # them,
  # so that the tile is filled and both of us read the same.
  #
  # Acceptance criteria:
  # - Of thirteen held securities L lists nine, XL eight, the farthest below
  #   its high first (the one without a distance, made first, not among
  #   them); each row's high, distance and 365-day largest drawdown equal
  #   the route's for that security today.
  # - Each name stands in its cell whole, and in its tooltip (`title`).
  # - Each L row draws its distance as a signed bar from zero
  #   (`Widget.bar/1`, its zero at the track's start), the largest
  #   distance listed filling 90 % of the track; an XL row draws none.
  # - The footer's line counts the rest and names the one currency.
  # - The ⓘ states the computation basis: the 365-day window, latest ÷
  #   high − 1, own currency, a day without a close skipped.
  test "L lists nine with a bar each, XL eight, the metrics read's figures, the farthest first",
       %{conn: conn} do
    world = base_world()
    deposit!(world, "100000", Date.add(Clock.today(), -420))
    hold!(world, "Synthetic Short Fund", @short)

    # The first −50 % below its high of 200, each next 3.5 points nearer; the
    # names as long as a fund's legal name.
    farthest_first =
      for i <- 0..11 do
        name = "Synthetic Distance Accumulating Fund #{i + 1} Class A"
        hold!(world, name, year("100", "200", "150", Integer.to_string(100 + 7 * i)))
      end

    dashboard =
      dashboard!("Distances", [
        item("distance_to_high", "L", 1, 1),
        item("distance_to_high", "XL", 1, 5)
      ])

    view = open(conn, "/dashboards/#{dashboard.id}")

    expected =
      for security <- farthest_first do
        payload = metrics(security)
        extremes = payload["metrics"]["distance_to_extremes"]
        assert payload["security_name"] == security.name

        {to_string(security.id), security.name, [security.name],
         percent(extremes["distance_to_high_pct"]),
         Format.money(Decimal.new(extremes["high"]["close"])),
         percent(payload["metrics"]["max_drawdown"]["365d"]["value"])}
      end

    for {tile, count, foot} <- [
          {"#dashboard-distance", 9, "4 more in the list · prices in EUR"},
          {"#dashboard-distance-2", 8, "5 more in the list · prices in EUR"}
        ] do
      drawn =
        for row <- rows(view, tile) do
          [id] = Floki.attribute(row, "data-security-id")
          figure = &text(row, "[data-role='distance-#{&1}']")

          {id, text(row, "th"), Floki.attribute(row, "th [title]", "title"), figure.("value"),
           figure.("high"), figure.("drawdown")}
        end

      assert drawn == Enum.take(expected, count), tile
      assert text(view, tile <> " [data-role='distance-foot']") == foot
    end

    # The bars: L's, from the track's start; the distances are −50.0 %,
    # −46.5 % … −22.0 %, the first at 90 % of the track.
    bars =
      for row <- rows(view, "#dashboard-distance") do
        assert "widget-bar--from-start" in classes(row, "[data-anatomy='bar']")
        assert "is-under" in classes(row, "[data-anatomy='bar'] .widget-bar__fill")
        attribute(row, "[data-anatomy='bar'] .widget-bar__fill", "style")
      end

    assert bars ==
             for(
               width <- ~w(90.0 83.7 77.4 71.1 64.8 58.5 52.2 45.9 39.6),
               do: "width: #{width}%"
             )

    assert Floki.find(document(view), "#dashboard-distance-2 [data-anatomy='bar']") == []

    info = text(view, "#dashboard-distance [data-role='section-info']")
    for basis <- ["365 days", "latest ÷ high − 1", "own currency"], do: assert(info =~ basis)
  end

  # User story:
  # As the operator whose dashboard reads one view,
  # I want „Abstand zum Hoch“ to list only what that view holds, equal
  # distances by name and the refused ones last by name,
  # so that the list is the view's and reads the same each time.
  #
  # Acceptance criteria:
  # - On a dashboard scoped to a view of one of two depots, L lists that
  #   depot's six securities and none of the other's: the farthest below its
  #   high first, two at one distance by name, two whose distance the route
  #   refuses (too few closes) last by name; each distance the one
  #   GET /api/v1/securities/:id/metrics answers.
  # - The footer's line counts no rest („Kurse in EUR“ alone); the footer
  #   names the view.
  test "L reads the dashboard's view, ties by name, the refused last", %{conn: conn} do
    Classifications.ensure_builtins()
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")

    overseas =
      base_world(name: "Overseas", cash_name: "Overseas Cash", depot_name: "Overseas Depot")

    for world <- [home, overseas],
        do: deposit!(world, "100000", Date.add(Clock.today(), -420))

    hold!(home, "Outside Home", year("100", "200", "100", "50"))

    # Made in an order the list's is not: a refused one first.
    held =
      for {name, closes} <- [
            {"Zulu Kurz", @short},
            {"Uniform Tie", year("100", "125", "100", "100")},
            {"Bravo Tie", year("100", "125", "100", "100")},
            {"Steep Fall", year("100", "200", "100", "60")},
            {"Near High", year("100", "110", "100", "108")},
            {"Kilo Kurz", @short}
          ],
          into: %{},
          do: {name, hold!(overseas, name, closes)}

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Overseas tag"})
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), overseas.depot, [bucket.id])
    {:ok, scope} = Buckets.create_view(Actor.owner_ui(), %{name: "Overseas", include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), scope, [bucket.id], [])

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Übersee",
        "view_id" => scope.id,
        "layout" => [item("distance_to_high", "L", 1, 1)]
      })

    view = conn |> german() |> open("/dashboards/#{dashboard.id}")

    drawn =
      for row <- rows(view, "#dashboard-distance"),
          do: {text(row, "th"), text(row, "[data-role='distance-value']")}

    assert drawn == [
             {"Steep Fall", "-70,0%"},
             {"Bravo Tie", "-20,0%"},
             {"Uniform Tie", "-20,0%"},
             {"Near High", "-1,8%"},
             {"Kilo Kurz", "—"},
             {"Zulu Kurz", "—"}
           ]

    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    for {name, distance} <- drawn do
      extremes = metrics(held[name])["metrics"]["distance_to_extremes"]
      assert percent(extremes["distance_to_high_pct"]) == distance, name
    end

    assert text(view, "#dashboard-distance [data-role='distance-foot']") == "Kurse in EUR"
    assert text(view, "#dashboard-distance [data-role='widget-scope']") =~ "Overseas"
  end
end
