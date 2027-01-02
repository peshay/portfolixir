defmodule PortfolixirWeb.DashboardSavedPeriodTest do
  # A period of the operator's own on a dashboard (I59; ADR-0062's amendment
  # of 2026-11-25, point 6): in the address and as a widget's pin by
  # reference, and what the page does when one is changed or deleted, here or
  # elsewhere, while the dashboard is open. Each figure is compared with the
  # API's answer for the same key. The menu and the dialog themselves are
  # dashboard_period_menu_test.exs. Every name and figure is synthetic.
  #
  # group: :dashboards -- a period's create takes the advisory lock that
  # counts the stored periods (`Portfolixir.LockTable` row 31), a dashboard's
  # that of row 30: every module that creates either joins this group, so no
  # test waits for another one's lock.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, open: 2, settle: 1, signed_percent: 1, text: 2, texts: 2]

  import PortfolixirWeb.PeriodMenuHelpers,
    only: [
      open_period_dialog: 2,
      open_period_menu: 1,
      open_pin_menu: 2,
      pin_widget_period: 3,
      save_period: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Periods

  @kinds ~w(total_value performance movers)

  # A deposit of 1000 spent on 10 January of the year before last on ten
  # shares at 100, their price up by 1 a week since: every period has a
  # return, 1J on each day of a year too, and two that start in different
  # weeks have two.
  setup do
    world = base_world()
    first = Date.new!(Clock.today().year - 2, 1, 10)
    deposit!(world, "1000", first)
    security = create_security!(name: "ACME")
    buy!(world, security, quantity: "10", price: "100", date: first)
    weeks = div(Date.diff(Clock.today(), first), 7)

    put_quotes!(
      security,
      for(week <- 0..weeks, do: {Date.add(Clock.today(), -7 * week), "#{100 + weeks - week}"})
    )

    :ok
  end

  defp last_year(month, day), do: Date.new!(Clock.today().year - 1, month, day)

  defp own!(name, from, to \\ nil) do
    {:ok, own} =
      Periods.create_saved(Actor.owner_ui(), %{"name" => name, "from" => from, "to" => to})

    own
  end

  # „Gesamtwert“, „Wertentwicklung“ and „Tops und Flops“, `pins` the period
  # each kind named in it is pinned to.
  defp board!(pins \\ %{}) do
    layout =
      for %{"kind" => kind} = item <-
            stacked([{"total_value", "S"}, {"performance", "L"}, {"movers", "L"}]) do
        if pins[kind], do: %{item | "settings" => %{"period" => pins[kind]}}, else: item
      end

    dashboard!("Perioden", layout)
  end

  defp open_board(conn, dashboard, query \\ ""),
    do: conn |> german() |> open("/dashboards/#{dashboard.id}" <> query)

  defp kind(kind), do: "[data-widget-kind='#{kind}']"
  defp tag(view, kind), do: text(view, "#{kind(kind)} [data-role='widget-period']")
  defp change_line(view), do: text(view, "[data-role='card-period-change']")
  defp ttwror(view), do: text(view, "[data-role='performance-ttwror']")

  defp notes(view, kind), do: texts(view, "#{kind(kind)} [data-role='widget-pin-dangling']")

  defp pin(view, kind, key), do: pin_widget_period(view, kind(kind), key)

  defp stored_pin(id, kind) do
    layout = Dashboards.get_dashboard(id).layout
    Enum.find(layout, &(&1["kind"] == kind))["settings"]["period"]
  end

  # What GET /api/v1/performance answers for the period `key`.
  defp api_ttwror(key),
    do:
      signed_percent(
        api_data("/api/v1/performance?period=" <> URI.encode_www_form(key))["ttwror"]
      )

  # User story (T2):
  # As the operator handing over a link on my own period,
  # I want the dashboard to open on it, each widget reading it by its
  # kind's rule and naming it by its name,
  # so that „Seit Umschichtung“ means the same on the screen and the API.
  #
  # Acceptance criteria:
  # - `?period=saved:<id>` opens on it: „Gesamtwert“ says „folgt · Seit
  #   Umschichtung“ and its change line's TTWROR is the one
  #   GET /api/v1/performance answers for `period=saved:<id>`.
  # - Tops und Flops reads the window nearest the span and says so:
  #   „folgt · 1J“.
  # - A deleted period's key opens 1J.
  test "an own period in the address: its name, its figure the API's, tops and flops by length",
       %{conn: conn} do
    own = own!("Seit Umschichtung", last_year(3, 1))
    key = "saved:#{own.id}"
    dashboard = board!()
    view = open_board(conn, dashboard, "?period=" <> key)

    assert tag(view, "total_value") == "folgt · Seit Umschichtung"
    assert tag(view, "movers") == "folgt · 1J"
    assert attribute(view, "#dashboard-movers", "data-window") == "1y"
    assert change_line(view) == api_ttwror(key) <> " TTWROR · Seit Umschichtung"

    {:ok, _} = Periods.delete_saved(Actor.owner_ui(), own.id)
    view = open_board(conn, dashboard, "?period=" <> key)
    assert tag(view, "total_value") == "folgt · 1J"
  end

  # The figures each kind draws for its pin, beside the API's for the same
  # key: the total's change line and the performance's TTWROR are
  # GET /api/v1/performance?period=<key>'s; tops and flops read the window
  # their rule names and show GET /api/v1/movers?window=<window>'s price
  # returns.
  defp assert_figures_are_the_api(view, key, window) do
    settle(view)
    assert change_line(view) =~ api_ttwror(key)
    assert ttwror(view) == api_ttwror(key)
    assert attribute(view, "#dashboard-movers", "data-window") == window

    highest = api_data("/api/v1/movers?window=#{window}")["price_return"]["highest"]
    assert highest != []

    shown =
      texts(
        view,
        "#dashboard-movers [data-role='movers-return'] [data-half='highest'] [data-role='movers-figure']"
      )

    # Without their unit, which the half's head names.
    assert Enum.take(shown, length(highest)) ==
             Enum.map(highest, &String.trim_trailing(signed_percent(&1["return"]), "\u00A0%"))
  end

  # User story (T5):
  # As the operator pinning a widget to my own period,
  # I want „Zeitraum festpinnen“ to open the same menu as the top bar, and
  # the pin to name the period by reference,
  # so that a change to „Seit Umschichtung“ reaches every widget pinned to
  # it.
  #
  # Acceptance criteria:
  # - A pick in the menu a widget's ⋯ opened stores the pin in the item's
  #   settings, an own period as `saved:<id>`, and the widget says
  #   „eigener: <name>“.
  # - Per kind, for a calendar key and for an own period, the widget's
  #   figure is its route's for the same key (the total's change line and
  #   the performance's TTWROR GET /api/v1/performance's, tops and flops
  #   GET /api/v1/movers's for the window their rule names).
  # - A change to the own period reaches the pinned widget.
  test "a pin stores an own period by reference, and each kind reads its route", %{conn: conn} do
    own = own!("Seit Umschichtung", last_year(3, 1))
    key = "saved:#{own.id}"
    dashboard = board!()
    view = open_board(conn, dashboard)

    for {period, name, window, reads} <- [
          {"prev_quarter", "Vorquartal", "quarter", "Quartal"},
          {key, "Seit Umschichtung", "1y", "1J"}
        ] do
      for kind <- @kinds, do: pin(view, kind, period)
      assert Enum.map(@kinds, &stored_pin(dashboard.id, &1)) == [period, period, period]
      assert tag(view, "performance") == "eigener: " <> name
      assert tag(view, "movers") == "eigener: #{reads}"
      assert_figures_are_the_api(view, period, window)
    end

    {:ok, _} =
      Periods.replace_saved(Actor.api_token_rw("mcp"), own.id, %{
        "name" => "Letzte Wochen",
        "from" => Date.to_iso8601(Date.add(Clock.today(), -6)),
        "to" => nil,
        "lock_version" => own.lock_version
      })

    view = open_board(conn, dashboard)
    assert tag(view, "performance") == "eigener: Letzte Wochen"
    assert tag(view, "movers") == "eigener: Woche"
    assert_figures_are_the_api(view, key, "week")
  end

  # User story (T5):
  # As the operator whose own period was deleted,
  # I want the widgets pinned to it to read the top bar's period and say
  # so, and the next save to let the pin go,
  # so that no widget reads a period that is not there, and none is lost
  # unseen.
  #
  # Acceptance criteria:
  # - The pinned widget follows the top bar („folgt · 1J“) and its footer
  #   says „eigener Zeitraum gelöscht · folgt 1J“; the stored pin is left
  #   as it is (a read never writes).
  # - The next save of the dashboard (another widget's pin) drops it.
  test "a deleted own period leaves the pin dangling, said in the footer, dropped on the next save",
       %{conn: conn} do
    own = own!("Sommer", "2025-06-01", "2025-08-31")
    key = "saved:#{own.id}"
    dashboard = board!(%{"performance" => key})
    {:ok, _} = Periods.delete_saved(Actor.owner_ui(), own.id)

    view = open_board(conn, dashboard)
    assert tag(view, "performance") == "folgt · 1J"
    assert notes(view, "performance") == ["eigener Zeitraum gelöscht · folgt 1J"]
    assert stored_pin(dashboard.id, "performance") == key

    pin(view, "movers", "ytd")
    assert stored_pin(dashboard.id, "movers") == "ytd"
    assert stored_pin(dashboard.id, "performance") == nil
    assert notes(view, "performance") == []
  end

  # User story (T5):
  # As the operator whose widget is pinned to a period that has not begun
  # yet — a year to come, or a quarter pinned last year that the new year
  # has not reached —,
  # I want the widget to read the top bar's period and say why,
  # so that no widget shows an empty span as if it were a figure.
  #
  # Acceptance criteria:
  # - The pinned widget follows the top bar („folgt · 1J“) and its footer
  #   says „festgepinnter Zeitraum noch nicht begonnen · folgt 1J“; its
  #   figure is the one GET /api/v1/performance answers for the bar's 1y.
  # - The stored pin is left as it is (a read never writes); a widget
  #   without a pin says nothing.
  test "a pin on a period not yet begun follows the top bar and says why", %{conn: conn} do
    next_year = "year:#{Clock.today().year + 1}"
    dashboard = board!(%{"performance" => next_year})
    view = open_board(conn, dashboard)

    assert tag(view, "performance") == "folgt · 1J"
    assert notes(view, "performance") == ["festgepinnter Zeitraum noch nicht begonnen · folgt 1J"]
    assert ttwror(view) == api_ttwror("1y")
    assert stored_pin(dashboard.id, "performance") == next_year
    assert notes(view, "movers") == []
  end

  # User story (the closing act of Sprint 32):
  # As the operator changing my own period while a dashboard shows it,
  # I want every figure under it to follow the new dates at once, whether I
  # changed it from the bar or from the widget pinned to it,
  # so that the dates and the figures under them never disagree.
  #
  # Acceptance criteria:
  # - Each row: where the dialog is opened, the page's address, the period
  #   „Wertentwicklung“ is pinned to, and which figures read the own period.
  # - From the bar, on `?period=saved:<id>`, the change („Speichern und
  #   anwenden“) shows Gesamtwert's change, Wertentwicklung, „Kennzahlen“
  #   and the section „Performance“ with the TTWROR
  #   GET /api/v1/performance answers for `saved:<id>` after it.
  # - From the menu of a Wertentwicklung pinned to it, on 1J, that widget
  #   does; the others stay on 1J's.
  test "a changed own period is read again by every figure that reads it", %{conn: conn} do
    key = "saved:#{own!("Mine", last_year(2, 1)).id}"

    [first, pinned | sections] =
      stacked([
        {"total_value", "S"},
        {"performance", "L"},
        {"wealth_key_figures", "row"},
        {"performance", "row"}
      ])

    figures = %{
      total: &change_line/1,
      widget: &text(&1, "#dashboard-performance [data-role='performance-ttwror']"),
      key_figures: &text(&1, "#dashboard-wealth-key-figures [data-role='kf-ttwror-value']"),
      section: &text(&1, "[id^='dashboard-performance-section'] [data-role='period-badge']")
    }

    for {row, open_menu, query, settings, reads_it, from} <- [
          {"the bar", &open_period_menu/1, "?period=" <> key, %{}, Map.keys(figures),
           last_year(10, 1)},
          {"the pinned widget", &open_pin_menu(&1, "#dashboard-performance"), "",
           %{"period" => key}, [:widget], last_year(2, 1)}
        ] do
      dashboard = dashboard!(row, [first, %{pinned | "settings" => settings} | sections])
      view = open_board(conn, dashboard, query)
      before = api_ttwror(key)
      for name <- reads_it, do: assert(figures[name].(view) =~ before, "#{row}: #{name}")

      open_menu.(view)
      open_period_dialog(view, key)
      save_period(view, name: "Mine", from: Date.to_iso8601(from))
      settle(view)

      refute api_ttwror(key) == before

      for {name, shown} <- figures do
        reads = if name in reads_it, do: key, else: "1y"
        assert shown.(view) =~ api_ttwror(reads), "#{row}: #{name}"
      end
    end
  end

  # User story:
  # As the operator deleting my own period that a widget is pinned to,
  # I want that widget to show the dashboard's period's figures at once,
  # so that it never waits on a read nobody started.
  #
  # Acceptance criteria:
  # - A Wertentwicklung pinned to `saved:<id>` on a dashboard on 1J: after
  #   „Löschen“ in the menu, it shows 1J's TTWROR as the API answers it,
  #   and no skeleton remains.
  test "deleting a pinned own period reads the dashboard's period for the widget",
       %{conn: conn} do
    key = "saved:#{own!("Mine", last_year(2, 1)).id}"
    [item] = stacked([{"performance", "L"}])
    dashboard = dashboard!("Perioden", [%{item | "settings" => %{"period" => key}}])
    view = open_board(conn, dashboard)

    open_period_menu(view)
    open_period_dialog(view, key)
    view |> element("#period-dialog [data-role='period-delete']") |> render_click()
    settle(view)

    assert Periods.list_saved() == []
    refute has_element?(view, "[data-role='performance-skeleton']")
    assert ttwror(view) == api_ttwror("1y")
  end

  # User story:
  # As the operator whose agent deleted the own period the dashboard shows,
  # I want the page to read the default period from then on instead of
  # failing,
  # so that a pin or an edit still works.
  #
  # Acceptance criteria:
  # - On `?period=saved:<id>`, the period deleted elsewhere: a pin from a
  #   widget's ⋯ menu is stored, the page lives on, Gesamtwert follows 1J
  #   with the API's figure, and Tops und Flops reads the 1J window.
  test "a dashboard period deleted elsewhere reads as the default on the next action",
       %{conn: conn} do
    own = own!("Mine", last_year(2, 1))
    dashboard = board!()
    view = open_board(conn, dashboard, "?period=saved:#{own.id}")
    {:ok, _} = Periods.delete_saved(Actor.api_token_rw("mcp"), own.id)

    pin(view, "performance", "ytd")
    settle(view)

    assert stored_pin(dashboard.id, "performance") == "ytd"
    assert ttwror(view) == api_ttwror("ytd")
    assert tag(view, "total_value") == "folgt · 1J"
    assert change_line(view) =~ api_ttwror("1y")
    assert attribute(view, "#dashboard-movers", "data-window") == "1y"
  end

  # User story:
  # As the operator saving an own period while another of my quick choice
  # was deleted elsewhere,
  # I want the quick choice stored without the deleted one,
  # so that the save neither fails nor blames a full quick choice.
  #
  # Acceptance criteria:
  # - Each row: what stands in the quick choice beside 1W and the deleted
  #   period, whether „in der Schnellwahl zeigen“ is ticked when Beta is
  #   saved, and the quick choice after it: unticked, Beta leaves it or stays
  #   out; ticked, it joins. The status line says Beta is stored and applied.
  test "a save stores the quick choice without a period deleted elsewhere", %{conn: conn} do
    b = own!("Beta", last_year(3, 1))
    b_key = "saved:#{b.id}"
    dashboard = board!()

    for {others, ticked, stored} <- [
          {[b_key], "false", ["1w"]},
          {[], "false", ["1w"]},
          {[], "true", ["1w", b_key]}
        ] do
      gone = own!("Alpha", last_year(2, 1))

      {:ok, _} =
        Periods.put_quick_choice(Actor.owner_ui(), ["1w", "saved:#{gone.id}"] ++ others)

      view = open_board(conn, dashboard)
      {:ok, _} = Periods.delete_saved(Actor.api_token_rw("mcp"), gone.id)
      open_period_menu(view)
      open_period_dialog(view, b_key)
      save_period(view, name: "Beta", from: Date.to_iso8601(last_year(4, 1)), quick: ticked)

      assert Periods.quick_choice().keys == stored
      assert Periods.get_saved(b.id).from == last_year(4, 1)
      assert text(view, "[data-role='period-say']") == "„Beta“ ist gespeichert und angewendet."
    end
  end

  # User story:
  # As the operator starring a period while one of my quick choice was
  # deleted elsewhere,
  # I want the star stored without the deleted one,
  # so that no star fails until a reload.
  #
  # Acceptance criteria:
  # - Quick choice 1W, A; A deleted elsewhere; ☆ on Max: the quick choice
  #   is 1W, Max, and the status line says Max joined it.
  test "a star stores the quick choice without a period deleted elsewhere", %{conn: conn} do
    a = own!("Alpha", last_year(2, 1))
    dashboard = board!()
    {:ok, _} = Periods.put_quick_choice(Actor.owner_ui(), ["1w", "saved:#{a.id}"])
    view = open_board(conn, dashboard)
    {:ok, _} = Periods.delete_saved(Actor.api_token_rw("mcp"), a.id)

    open_period_menu(view)
    view |> element("[data-role='period-star'][data-period='max']") |> render_click()

    assert Periods.quick_choice().keys == ["1w", "max"]
    assert text(view, "[data-role='period-say']") == "„Max“ steht in der Schnellwahl."
  end
end
