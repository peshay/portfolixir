defmodule PortfolixirWeb.DashboardPreviewTest do
  # A widget looked at before it is added (`PortfolixirWeb.Dashboard.PreviewLive`;
  # ADR-0062's third amendment of 2027-01-01, point 5; Sprint 46 plan D-3). The
  # dialog around it is test/portfolixir_web/live/widget_add_dialog_test.exs, its
  # width on a screen test/browser/widget_preview.js.
  #
  # group: :crash_benchmark -- the review seed chooses the crash benchmark, one
  # settings row for the instance (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark
  @moduletag :sweep

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, every_kind_stacked: 0, item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, settle: 1, squish: 1, text: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.DatabaseProbe
  alias PortfolixirWeb.Dashboard.PreviewLive
  alias PortfolixirWeb.DashboardLive
  alias PortfolixirWeb.LiveSource
  alias PortfolixirWeb.ReviewSeedBoard

  # What the frame draws for a dashboard alone: the ⋯ menu with the pin, and
  # the way into the full size.
  @frame_only ".widget__menu, .widget__full"

  # User story (Sprint 46 V3):
  # As the operator choosing a widget,
  # I want to see it with my own figures in the size I would add it in,
  # so that I know what I get before it stands on my dashboard.
  #
  # Acceptance criteria:
  # - Every kind in every size the grid takes shows, word for word and figure
  #   for figure, what the same widget shows on a dashboard it was added to.
  # - No id of the preview is one of the page's under it, and none stands
  #   twice: a label, a heading or a script finds the one it means.
  # - Nothing is stored and nothing journaled, whatever is looked at.
  #
  # In two halves: each look computes its figures anew, and all of them in one
  # test take most of the minute a test has.
  for half <- [0, 1] do
    test "every kind in every size reads as on a dashboard, and nothing is written (#{half + 1}/2)",
         %{conn: conn} do
      looks =
        for {kind, n} <- Enum.with_index(Widgets.kinds()),
            rem(n, 2) == unquote(half),
            size <- kind.sizes -- ["full"],
            do: {kind.key, size}

      assert length(looks) > 25
      ReviewSeedBoard.load_seed!()

      pages =
        for {layout, n} <- Enum.with_index(every_kind_stacked(), 1),
            layout =
              for(
                %{"kind" => kind, "size" => size} = place <- layout,
                {kind, size} in looks,
                do: Layout.new_item(kind, size, place)
              ) do
          {:ok, view, _html} = live(conn, "/dashboards/#{dashboard!("Kinds #{n}", layout).id}")
          view |> settle() |> document()
        end

      page_ids = MapSet.new(pages, &ids/1) |> Enum.concat() |> MapSet.new()
      before = {DatabaseProbe.journal_mark(), DatabaseProbe.fingerprint()}

      for {kind, size} <- looks do
        shown = conn |> preview(kind, size) |> settle() |> document()
        at = "section[data-widget-kind='#{kind}'][data-size='#{size}']"
        [stored] = Enum.flat_map(pages, &Floki.find(&1, at))

        assert {kind, size, words(Floki.find(shown, at))} == {kind, size, words(stored)}

        ids = ids(shown)
        assert ids -- Enum.uniq(ids) == [], "#{kind} #{size}"
        assert Enum.filter(ids, &(&1 in page_ids)) == [], "#{kind} #{size}"
      end

      assert {DatabaseProbe.journal_mark(), DatabaseProbe.fingerprint()} == before
    end
  end

  # Acceptance criteria:
  # - Whatever event the dashboard page knows is sent to the preview, with
  #   every key its clauses read: nothing is stored, journaled or kept in the
  #   browser, no address changes, and the preview stands as before.
  # - The switches of the picture answer: another look at the same widget.
  # - The edit mode, the pin, „Keep this view“ and a template's copy are not
  #   offered; its ⋯ says which period it follows.
  test "no event the dashboard knows writes from a preview; its own switches answer", %{
    conn: conn
  } do
    world = base_world()
    deposit!(world, "1000", ~D[2024-01-02])
    security = create_security!(name: "Preview fund")
    put_quotes!(security, [{~D[2024-01-02], "10"}, {~D[2026-06-30], "12"}])
    buy!(world, security, quantity: "10", price: "10", date: ~D[2024-01-03])
    stored = dashboard!("Kept", [item("performance", "row", 1, 1), item("dips", "XL", 1, 2)])

    events = LiveSource.events(DashboardLive)
    assert length(events) > 60
    assert List.keymember?(events, "keep_view", 0) and List.keymember?(events, "edit_done", 0)

    before = {DatabaseProbe.journal_mark(), DatabaseProbe.fingerprint()}

    for {kind, size} <- [{"performance", "row"}, {"dips", "XL"}, {"positions", "row"}] do
      view = conn |> preview(kind, size) |> settle()
      refute has_element?(view, "[phx-click='pin_menu'], [phx-click='unpin_period']"), kind
      refute has_element?(view, "[phx-click='customize'], [phx-click='keep_view']"), kind

      # An event names its widget by the ids' suffix or by the kind with it.
      for {event, keys} <- events, item <- ["-preview", kind <> "-preview"] do
        render_hook(view, event, Map.new(keys, &{&1, value(&1, item, stored)}))
        settle(view)

        assert has_element?(view, "section[data-widget-kind='#{kind}'][data-size='#{size}']"),
               event
      end

      refute has_element?(view, "[data-role='widget-edit'], [data-role='keep-view']"), kind
      assert_no_push()
    end

    assert {DatabaseProbe.journal_mark(), DatabaseProbe.fingerprint()} == before

    view = conn |> preview("performance", "row") |> settle()
    at_value = "button[phx-click='set_chart_mode'][phx-value-mode='value']"
    assert view |> element(at_value) |> render() =~ ~s(aria-pressed="false")
    view |> element(at_value) |> render_click()
    assert view |> element(at_value) |> render() =~ ~s(aria-pressed="true")

    assert text(settle(view), ".widget__menu-panel > .widget__menu-note") ==
             "Follows the dashboard (1Y)"
  end

  # What a press would send under `key`: for the previewed widget, or for the
  # dashboard that is stored.
  defp value("item", item, _stored), do: item
  defp value("index", _item, _stored), do: "0"
  defp value("id", _item, stored), do: Integer.to_string(stored.id)
  defp value("kind", _item, _stored), do: "dashboard"
  defp value("name", _item, _stored), do: "Renamed"
  defp value("period", _item, _stored), do: "3m"
  defp value("open", _item, _stored), do: "true"
  defp value("columns", _item, _stored), do: ["quantity"]
  defp value("level", _item, _stored), do: "category"
  defp value("mode", _item, _stored), do: "value"
  defp value("size", _item, _stored), do: "S"
  defp value("direction", _item, _stored), do: "up"
  defp value("key", _item, _stored), do: "Escape"
  defp value("to", _item, _stored), do: "recovery"
  defp value("field", _item, _stored), do: "mode"
  defp value(_key, _item, _stored), do: "1"

  # No message that has the browser keep something.
  defp assert_no_push do
    refute_received {_ref, {:push_event, "period-memory", _payload}}
    refute_received {_ref, {:push_event, "column-prefs-changed", _payload}}
  end

  # Acceptance criteria:
  # - It shows the dashboard's view and its period, and says both as the widget
  #   does; a view deleted meanwhile reads the default, as the dashboard does.
  test "a preview stands under the dashboard's view and period", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Scoped fund")
    put_quotes!(security, [{~D[2024-01-02], "10"}, {~D[2026-06-30], "12"}])
    deposit!(world, "1000", ~D[2024-01-02])
    buy!(world, security, quantity: "10", price: "10", date: ~D[2024-01-03])
    view = view_over!([world.depot], [world.cash])

    shown = conn |> preview("total_value", "M", %{scope: view.id, period: "3m"}) |> settle()
    assert text(shown, "[data-role='widget-scope']") == "View #{view.name}"
    assert text(shown, "[data-role='widget-period']") =~ "3M"

    {:ok, _deleted} = Buckets.delete_view(Actor.owner_ui(), view)
    shown = conn |> preview("total_value", "M", %{scope: view.id, period: "nonsense"}) |> settle()
    assert text(shown, "[data-role='widget-scope']") == "View Everything"
    assert text(shown, "[data-role='widget-period']") =~ "1Y"
  end

  defp preview(conn, kind, size, opts \\ %{}) do
    preview = Map.merge(%{kind: kind, size: size, scope: nil, period: "1y"}, opts)

    {:ok, view, _html} =
      live_isolated(conn, PreviewLive, session: PreviewLive.session(preview, %{locale: "en"}))

    view
  end

  defp ids(nodes), do: nodes |> Floki.find("[id]") |> Floki.attribute("id")

  # The two are read one after the other, so the minute a series was computed
  # at may differ; the figures may not.
  defp words(nodes) do
    nodes
    |> Floki.filter_out(@frame_only)
    |> Floki.text(sep: " ")
    |> squish()
    |> String.replace(~r/computed [\d-]+ \d\d:\d\d UTC/, "computed at its read")
  end
end
