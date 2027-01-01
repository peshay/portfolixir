defmodule PortfolixirWeb.DashboardPlaceTest do
  # The edit mode orders the menu: on a stored dashboard the edit bar carries
  # the select „Platz im Menü“, and „Fertig“ stores the place with the name and
  # the layout. What a place does to the other dashboards' positions, and which
  # is refused, is test/portfolixir/dashboards/writes_test.exs; the select's
  # target in a browser is test/browser/dashboard_edit_test.exs.
  #
  # group: :dashboards -- a save at another place takes the lock that counts
  # the dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures, only: [holding_world!: 0]

  import PortfolixirWeb.DashboardEditHelpers,
    only: [journal_count: 0, open_editing: 2, press: 2, stored: 1]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PeriodMenuHelpers, only: [pick_period: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards

  @select "#dashboard-edit-place"
  @title "#app-topbar-title .topbar-title-text"
  @status "#dashboard-edit-status"

  setup do
    holding_world!()

    %{boards: for(name <- ~w(Alpha Beta Gamma), do: dashboard!(name, [item("due", "S", 1, 1)]))}
  end

  defp agent, do: Actor.api_token_rw("test-agent")

  defp choose(view, place),
    do: view |> element("#dashboard-edit-place-form") |> render_change(%{"place" => place})

  # The places offered, and the one shown.
  defp places(view),
    do:
      {texts(view, "#{@select} option"), attribute(view, "#{@select} option[selected]", "value")}

  defp menu(view), do: texts(view, "#app-sidebar a[id^='nav-dashboard-']")
  defp stored_menu, do: Enum.map(Dashboards.list_dashboards(), & &1.name)

  # User story:
  # As the operator whose most-read dashboard stands last in the menu,
  # I want to choose its place where I edit it,
  # so that it comes first, and `/` opens it.
  #
  # Acceptance criteria:
  # - In the edit mode the bar shows „Platz im Menü“, a select tied to its
  #   label, with one place per stored dashboard and the present one chosen;
  #   outside the mode there is none.
  # - A place chosen stores nothing and moves nothing in the menu; „Fertig“
  #   stores it with the name typed, and the page's menu and `/` follow.
  # - „Zurücksetzen“ shows the place as read, and „Fertig“ then writes
  #   nothing; so does a place that is none of those offered.
  test "„Fertig“ puts the dashboard at the place chosen, in the menu and on /", %{
    conn: conn,
    boards: [_alpha, _beta, gamma]
  } do
    refute conn |> open("/dashboards/#{gamma.id}") |> has_element?(@select)

    view = open_editing(conn, gamma)
    assert text(view, "label[for='dashboard-edit-place']") == "Platz im Menü"
    assert places(view) == {~w(1 2 3), "3"}

    choose(view, "1")
    assert places(view) == {~w(1 2 3), "1"}
    press(view, "edit-reset")
    assert places(view) == {~w(1 2 3), "3"}

    for place <- ["0", "4", "x"], do: choose_past_the_form(view, place)
    assert places(view) == {~w(1 2 3), "3"}
    press(view, "edit-done")
    assert text(view, @status) == "Keine Änderungen zu speichern."
    assert journal_count() == 3

    press(view, "edit-start")
    view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => "Delta"})
    choose(view, "1")
    assert menu(view) == ~w(Alpha Beta Gamma)
    assert stored_menu() == ~w(Alpha Beta Gamma)

    press(view, "edit-done")
    assert text(view, @status) == "Dashboard gespeichert."
    assert stored_menu() == ~w(Delta Alpha Beta)
    assert menu(view) == ~w(Delta Alpha Beta)
    assert stored(gamma).lock_version == gamma.lock_version + 1

    assert conn |> open("/") |> text(@title) == "Delta"

    press(view, "edit-start")
    assert places(view) == {~w(1 2 3), "1"}
  end

  # A place the select does not offer, as only a client of its own sends it.
  defp choose_past_the_form(view, place),
    do: render_hook(view, "edit_menu_place", %{"place" => place})

  # User story:
  # As the operator reading the first dashboard at `/`,
  # I want the page to stay on it when I move it down the menu,
  # so that its address does not name another one from then on.
  #
  # Acceptance criteria:
  # - Saved at another place, the page shows the dashboard still, at its own
  #   address with the period picked before; a period picked next stays on it.
  # - Moved to the first place again there, the address stays its own.
  test "a dashboard moved away from / keeps the page, at its own address", %{
    conn: conn,
    boards: [alpha | _others]
  } do
    view = conn |> german() |> open("/?period=3m")
    press(view, "edit-start")
    choose(view, "3")
    press(view, "edit-done")

    assert_patch(view, "/dashboards/#{alpha.id}?period=3m")
    assert text(view, @title) == "Alpha"
    assert text(view, @status) == "Dashboard gespeichert."
    assert menu(view) == ~w(Beta Gamma Alpha)

    pick_period(view, "6m")
    assert_patch(view, "/dashboards/#{alpha.id}?period=6m")
    assert text(view, @title) == "Alpha"

    press(view, "edit-start")
    choose(view, "1")
    press(view, "edit-done")
    assert menu(view) == ~w(Alpha Beta Gamma)
    refute_patched(view, "/")
  end

  # User story:
  # As the operator ordering the menu while my agent writes to it,
  # I want a save the menu has overtaken to move nothing and to keep the place
  # I chose,
  # so that I can save again knowing what is stored.
  #
  # Acceptance criteria:
  # - Renamed by the agent since the edit began, „Fertig“ is refused as stale
  #   and moves nothing; „Weiter bearbeiten“ keeps the place chosen, and the
  #   next „Fertig“ stores it. A place not touched follows the stored menu.
  # - Where a dashboard was deleted meanwhile, so that the place chosen is gone,
  #   nothing is stored, the bar at the foot says why, and the select, which
  #   takes the focus, offers the places there are, the last one chosen.
  test "a save the menu has overtaken moves nothing and keeps the place chosen", %{
    conn: conn,
    boards: [alpha, beta, gamma]
  } do
    view = open_editing(conn, gamma)
    choose(view, "1")
    {:ok, _renamed} = Dashboards.update_dashboard(agent(), gamma.id, %{"name" => "Woanders"})

    press(view, "edit-done")
    assert has_element?(view, "[data-role='edit-stale']")
    assert stored_menu() == ~w(Alpha Beta Woanders)

    press(view, "edit-keep")
    assert places(view) == {~w(1 2 3), "1"}
    press(view, "edit-done")
    assert stored_menu() == ~w(Woanders Alpha Beta)

    # Untouched: the agent's move is what the select then shows.
    press(view, "edit-start")
    {:ok, _moved} = Dashboards.update_dashboard(agent(), gamma.id, %{"position" => 9})
    view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => "Gamma"})
    press(view, "edit-done")
    press(view, "edit-keep")
    assert places(view) == {~w(1 2 3), "3"}
    press(view, "edit-done")
    assert stored_menu() == ~w(Alpha Beta Gamma)

    view = open_editing(conn, alpha)
    choose(view, "3")
    {:ok, _deleted} = Dashboards.delete_dashboard(agent(), beta.id)
    journaled = journal_count()
    press(view, "edit-done")

    assert text(view, "#dashboard-edit-said") =~ "Das Menü hat inzwischen weniger Plätze"
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-place" | _]})
    assert places(view) == {~w(1 2), "2"}
    assert stored_menu() == ~w(Alpha Gamma)
    assert journal_count() == journaled

    press(view, "edit-done")
    assert stored_menu() == ~w(Gamma Alpha)
  end

  # User story:
  # As the operator with one dashboard, or with none of my own,
  # I want no control that could change nothing,
  # so that the edit bar offers only what has an effect.
  #
  # Acceptance criteria:
  # - With one dashboard stored the edit bar has the name but no place.
  # - The template has neither, and the event sent to it changes nothing.
  test "a menu of one has no place to choose, and a template none", %{
    conn: conn,
    boards: [alpha | others]
  } do
    delete = &({:ok, _deleted} = Dashboards.delete_dashboard(agent(), &1.id))
    Enum.each(others, delete)

    view = open_editing(conn, alpha)
    assert has_element?(view, "#dashboard-edit-name")
    refute has_element?(view, "#dashboard-edit-place-form")

    delete.(alpha)
    template = conn |> german() |> open("/")
    assert has_element?(template, "[data-role='template-banner']")
    choose_past_the_form(template, "1")
    refute has_element?(template, @select)
    assert stored_menu() == []
  end
end
