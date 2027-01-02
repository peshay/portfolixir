defmodule PortfolixirWeb.DashboardPeriodTest do
  # One period above every dashboard (FR-60; ADR-0062 §5, §6): `period=` in
  # the address when it is not 1J, kept when the operator switches
  # dashboards; every widget says whether it follows, has pinned its own,
  # translates the period or has none; a pin is stored in the item's settings
  # through the journaled replace. The bar and its menu are
  # dashboard_period_menu_test.exs, a period of the operator's own
  # dashboard_saved_period_test.exs, the rule a kind reads a period by
  # test/portfolixir/dashboards/widgets_test.exs. The per-browser memory is
  # read in a real browser by test/browser/dashboard_period_test.exs; here
  # the server's half.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 2]

  import PortfolixirWeb.PeriodMenuHelpers,
    only: [active_period: 1, open_pin_menu: 2, pick_period: 2, pin_widget_period: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Journal
  alias PortfolixirWeb.Format

  # Ten shares bought 400 days ago at 100, the price up by half since and
  # down again: over 3M the return is a loss, over 1J and Max a gain.
  setup do
    bought = Date.add(Clock.today(), -400)
    world = base_world()
    deposit!(world, "1000", bought)
    gamma = create_security!(name: "Gamma Rise")
    buy!(world, gamma, quantity: "10", price: "100", date: bought)

    put_quotes!(
      gamma,
      for(
        {days, close} <- [{-400, "100"}, {-120, "150"}, {-20, "130"}, {0, "120"}],
        do: {Date.add(Clock.today(), days), close}
      )
    )

    :ok
  end

  defp kind(kind), do: "[data-widget-kind='#{kind}']"
  defp tag(view, kind), do: text(view, "#{kind(kind)} [data-role='widget-period']")

  defp state(view, kind),
    do: attribute(view, "#{kind(kind)} [data-role='widget-period']", "data-period-state")

  defp pin(view, kind, period), do: pin_widget_period(view, kind(kind), period)

  defp settings(id, kind) do
    Enum.find(Dashboards.get_dashboard(id).layout, &(&1["kind"] == kind))["settings"]
  end

  # User story:
  # As the operator handing over a link,
  # I want the link to open the dashboard on its period,
  # so that the reader sees the span I saw.
  #
  # Acceptance criteria:
  # - Each row: the address's `period=`, and the period the dashboard opens
  #   on. A value that is no period, and a year not yet begun, open 1J.
  # - The scope's choices keep the period.
  test "a link opens the dashboard on its period; an invalid one opens 1J", %{conn: conn} do
    dashboard!("Alpha", stacked([{"performance", "S"}]))

    for {addressed, opened, name} <- [
          {"3m", "3m", "3M"},
          {"prev_quarter", "prev_quarter", "Vorquartal"},
          {"decade", "1y", "1J"},
          {"year:#{Clock.today().year + 1}", "1y", "1J"}
        ] do
      view = conn |> german() |> open("/?period=#{addressed}")
      assert active_period(view) == opened, addressed
      assert tag(view, "performance") == "folgt · " <> name, addressed

      scope =
        attribute(view, "[data-role='dashboard-scope'] a[data-scope='total']", "href")

      assert Map.get(URI.decode_query(URI.parse(scope).query), "period", "1y") == opened
    end
  end

  # The tooltip of a mark whose figures are for another window than the picked
  # period's. Its German comes with the sprint's last commit.
  defp read_as(period, window) do
    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      Gettext.gettext(PortfolixirWeb.Gettext, "%{period}, read as %{window}",
        period: period,
        window: window
      )
    end)
  end

  # User story:
  # As the operator reading a widget,
  # I want it to say quietly which period its figures are for,
  # so that no figure is read for another span than its own.
  #
  # Acceptance criteria:
  # - Each row: the period picked above, the name a widget that follows it
  #   says („folgt · 3M“), and the window Tops und Flops reads for it. It
  #   knows Tag, Woche, Monat, Quartal, YTD and 1J, and its mark names the one
  #   its figures are for („folgt · Quartal“); where that is another span than
  #   the one picked its tooltip names both, in words.
  # - A widget without a period draws no tag; its ⋯ menu says it has none.
  test "a widget follows, translates, or has no period, and says so", %{conn: conn} do
    dashboard!(
      "Alpha",
      stacked([
        {"performance", "S"},
        {"total_value", "S"},
        {"movers", "L"},
        {"dips", "L"},
        {"snapshots", "S"}
      ])
    )

    view = conn |> german() |> open("/")
    last_year = Clock.today().year - 1

    for {period, name, window, reads} <- [
          {"1d", "1T", "day", "Tag"},
          {"1w", "1W", "week", "Woche"},
          {"3m", "3M", "quarter", "Quartal"},
          {"max", "Max", "1y", "1J"},
          {"mtd", "lfd. Monat", "month", "Monat"},
          {"prev_quarter", "Vorquartal", "quarter", "Quartal"},
          {"year:#{last_year}", "#{last_year}", "1y", "1J"},
          {"ytd", "YTD", "ytd", nil},
          {"1y", "1J", "1y", nil}
        ] do
      pick_period(view, period)
      settle(view)

      for follower <- ~w(performance total_value) do
        assert tag(view, follower) == "folgt · " <> name
        assert state(view, follower) == "follows"
      end

      assert tag(view, "movers") == "folgt · " <> (reads || name)

      assert attribute(view, "#{kind("movers")} [data-role='widget-period']", "title") ==
               "folgt · " <> if(reads, do: read_as(name, reads), else: name)

      assert attribute(view, "#dashboard-movers", "data-window") == window, period
    end

    for without <- ~w(dips snapshots) do
      refute has_element?(view, "#{kind(without)} [data-role='widget-period']")

      assert text(view, "#{kind(without)} [data-role='widget-menu']") =~
               "Dieses Widget hat keinen Zeitraum."
    end
  end

  # User story:
  # As the operator who wants one widget beside the others on its own span,
  # I want to pin its period in its ⋯ menu,
  # so that it keeps that span whatever the top bar says, marked so.
  #
  # Acceptance criteria:
  # - The ⋯ menu says „Folgt dem Dashboard (3M)“ and offers „Zeitraum
  #   festpinnen …“, which opens the period menu for the widget, the
  #   vocabulary's keys in it.
  # - For Wertentwicklung and for Gesamtwert, whose line names the period of
  #   its change: a pin is stored in the item's `settings.period` by one
  #   journaled replace under the UI's actor; the widget says „eigener: Max“
  #   in the accent and keeps it when the top bar changes.
  # - Unpinning stores the item without the pin and the widget follows.
  test "a pin is stored in the item's settings, drawn in the accent, and undone", %{conn: conn} do
    dashboard = dashboard!("Alpha", stacked([{"performance", "S"}, {"total_value", "S"}]))
    view = conn |> german() |> open("/dashboards/#{dashboard.id}?period=3m")
    change = &text(&1, "[data-role='card-period-change']")

    menu = text(view, "#{kind("performance")} [data-role='widget-menu']")
    assert menu =~ "Folgt dem Dashboard (3M)"
    assert menu =~ "Zeitraum festpinnen …"
    assert change.(view) =~ "TTWROR · 3M"

    open_pin_menu(view, kind("performance"))
    menu = "#dashboard-period-menu[data-pin-kind='performance']"
    assert has_element?(view, menu, "Zeitraum für „Wertentwicklung“ festpinnen")

    options =
      view
      |> document()
      |> Floki.find("#{menu} [data-role='period-option']")
      |> Floki.attribute("data-period")

    assert Enum.take(options, length(Widgets.periods())) == Widgets.periods()
    view |> element("#dashboard-period-menu") |> render_keydown(%{"key" => "Escape"})

    for {kind, version} <- [{"performance", 2}, {"total_value", 3}] do
      pin(view, kind, "max")
      refute has_element?(view, "#dashboard-period-menu")
      assert settings(dashboard.id, kind) == %{"period" => "max"}
      assert Dashboards.get_dashboard(dashboard.id).lock_version == version
    end

    assert [%{operation: :create} | pins] =
             Journal.list_entries(resource_type: "dashboard") |> Enum.sort_by(& &1.id)

    assert Enum.map(pins, &{&1.operation, &1.actor_type}) ==
             [{:update, :owner_ui}, {:update, :owner_ui}]

    pick_period(view, "1w")
    settle(view)

    for kind <- ~w(performance total_value) do
      assert tag(view, kind) == "eigener: Max"
      assert state(view, kind) == "pinned"
      assert has_element?(view, "#{kind(kind)} .widget__period--pinned")
    end

    assert change.(view) =~ "TTWROR · Max"

    view |> element("#{kind("performance")} [data-role='unpin-period']") |> render_click()
    assert settings(dashboard.id, "performance") == %{}
    assert tag(view, "performance") == "folgt · 1W"
    assert state(view, "performance") == "follows"
  end

  # User story:
  # As the operator pinning while my agent changed the same dashboard,
  # I want the stored dashboard shown rather than my pin written over it,
  # so that neither change is lost unseen.
  #
  # Acceptance criteria:
  # - A pin read at a lock_version another write has passed stores
  #   nothing; the page draws the stored layout and says it was changed
  #   elsewhere, without crashing.
  # - A pin that names no item, or a period the kind lacks, stores nothing.
  test "a stale lock_version on the pin's save shows the stored state", %{conn: conn} do
    layout = stacked([{"performance", "S"}, {"movers", "L"}, {"dips", "L"}])
    dashboard = dashboard!("Alpha", layout)
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")

    {:ok, elsewhere} =
      Dashboards.replace_dashboard(Actor.api_token_rw("test-agent"), dashboard.id, %{
        "name" => dashboard.name,
        "layout" => put_in(layout, [Access.at(1), "settings"], %{"period" => "1w"}),
        "lock_version" => dashboard.lock_version
      })

    pin(view, "performance", "max")

    assert Dashboards.get_dashboard(dashboard.id).layout == elsewhere.layout
    assert tag(view, "movers") == "eigener: Woche"
    assert tag(view, "performance") == "folgt · 1J"
    assert has_element?(view, "[data-role='period-pin-status']", "anderswo geändert")

    for {index, period} <- [{"99", "max"}, {"2", "max"}, {"0", "6y"}] do
      render_click(view, "pin_period", %{"index" => index, "period" => period})
      assert Dashboards.get_dashboard(dashboard.id).lock_version == elsewhere.lock_version
    end
  end

  # User story:
  # As the operator switching from one dashboard to another,
  # I want the period to stay,
  # so that two dashboards never show two spans unasked.
  #
  # Acceptance criteria:
  # - On one LiveView, a switch to another dashboard keeps the period and
  #   the address names it; the same dashboard's address without a period
  #   (Back from ?period=3m) opens 1J.
  # - On a fresh page, the browser's memory asks for its kept period
  #   (`restore_period`) and the page opens on it; an address that names a
  #   period wins, and a kept value that is no period changes nothing.
  test "the period stays when switching dashboards", %{conn: conn} do
    layout = stacked([{"performance", "S"}])
    a = dashboard!("Alpha", layout)
    b = dashboard!("Beta", layout)

    view = conn |> german() |> open("/dashboards/#{a.id}")
    pick_period(view, "3m")
    assert_patch(view, "/dashboards/#{a.id}?period=3m")

    render_patch(view, "/dashboards/#{b.id}")
    assert_patch(view, "/dashboards/#{b.id}?period=3m")
    assert text(view, "#app-topbar-title") =~ "Beta"
    assert active_period(view) == "3m"
    assert tag(view, "performance") == "folgt · 3M"

    render_patch(view, "/dashboards/#{b.id}")
    assert active_period(view) == "1y"
    assert tag(view, "performance") == "folgt · 1J"

    for {query, addressed, kept, opened} <- [
          {"", "false", "3m", "3m"},
          {"?period=1w", "true", "3m", "1w"},
          {"", "false", "decade", "1y"}
        ] do
      fresh = conn |> german() |> open("/dashboards/#{b.id}#{query}")
      assert attribute(fresh, "#dashboard-period-memory", "data-addressed") == addressed

      fresh
      |> element("#dashboard-period-memory")
      |> render_hook("restore_period", %{"period" => kept})

      address = "/dashboards/#{b.id}?period=#{kept}"
      if opened == kept, do: assert_patch(fresh, address), else: refute_patched(fresh, address)
      assert active_period(fresh) == opened
    end
  end

  # User story:
  # As the operator with one widget pinned beside the others,
  # I want a period picked above to change the figures of the widgets that
  # follow it and of no other,
  # so that the pinned figure stays the one I compare with.
  #
  # Acceptance criteria:
  # - On 3M, Wertentwicklung and the change line of Gesamtwert show
  #   the TTWROR GET /api/v1/performance answers for 3m, a Wertentwicklung
  #   pinned to Max the one for max.
  # - Pinned to Max from its menu, the first shows that one too.
  test "a pick reads the widgets that follow it again; a pin keeps its own", %{conn: conn} do
    [first, second, third] =
      stacked([{"performance", "S"}, {"performance", "L"}, {"total_value", "S"}])

    dashboard!("Periods", [first, %{second | "settings" => %{"period" => "max"}}, third])
    view = open(conn, "/")
    pick_period(view, "3m")
    settle(view)

    ttwror = fn period ->
      answer = api_data("/api/v1/performance?period=#{period}")["ttwror"]
      Format.signed_percentage(Decimal.new(answer))
    end

    shown = fn id -> text(view, "##{id} [data-role='performance-ttwror']") end
    refute ttwror.("3m") in [ttwror.("max"), ttwror.("1y")]

    assert shown.("dashboard-performance") == ttwror.("3m")
    assert shown.("dashboard-performance-2") == ttwror.("max")
    assert text(view, "[data-role='card-period-change']") == ttwror.("3m") <> " TTWROR · 3M"

    pin_widget_period(view, "#dashboard-performance", "max")
    settle(view)
    assert shown.("dashboard-performance") == ttwror.("max")
  end
end
