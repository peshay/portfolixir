defmodule PortfolixirWeb.DashboardRenameTest do
  # The edit mode renames (ADR-0062's amendment of 2026-12-03, point 5): on a
  # stored dashboard the edit bar carries a „Name“ field, prefilled;
  # „Fertig“ stores the name and the layout in one
  # `Dashboards.replace_dashboard/3` with the lock_version the edit read, and
  # a name the API's rules refuse is said at the field while nothing is
  # stored. „Zurücksetzen“ discards both: dashboard_edit_test.exs. The rules
  # of a name are test/portfolixir/dashboards/dashboard_test.exs.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30); every module that creates
  # one joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal

  setup do
    world = base_world()
    security = create_security!(name: "ACME")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "120")
    %{dashboard: dashboard!("Alpha", [item("performance", "L", 1, 1), item("movers", "L", 7, 1)])}
  end

  defp open_editing(conn, dashboard) do
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    press(view, "edit-start")
    view
  end

  defp press(view, role), do: view |> element("[data-role='#{role}']") |> render_click()

  defp typed(view), do: attribute(view, "#dashboard-edit-name", "value")

  defp type_name(view, name),
    do: view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => name})

  defp journal_count, do: length(Journal.list_entries(resource_type: "dashboard"))

  defp stored(dashboard), do: Dashboards.get_dashboard(dashboard.id)

  # User story:
  # As the operator who wants a dashboard called by its own name,
  # I want a „Name“ field in the edit bar that „Fertig“ stores with the
  # layout,
  # so that I rename it where I arrange it, without the API.
  #
  # Acceptance criteria:
  # - In the edit mode of a stored dashboard the bar shows a „Name“ field
  #   (label tied to the input), prefilled with the stored name; a template
  #   has none.
  # - A typed name and a moved widget, then „Fertig“: one journaled
  #   update stores both, the name trimmed; lock_version rises by one.
  # - The top bar's title and the dashboard menu show the new name.
  # - Enter in the field saves as „Fertig“ does; a submit without a name (a
  #   client's, not the form's) saves the one typed before.
  test "„Fertig“ stores the typed name and the layout in one write", %{
    conn: conn,
    dashboard: dashboard
  } do
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    refute has_element?(view, "#dashboard-edit-name")
    press(view, "edit-start")

    assert has_element?(view, "label[for='dashboard-edit-name']", "Name")
    assert typed(view) == "Alpha"

    type_name(view, "  Meine Übersicht  ")

    view
    |> element("[data-widget-kind='performance'] [data-role='edit-handle']")
    |> render_keydown(%{"key" => "ArrowDown"})

    assert journal_count() == 1
    press(view, "edit-done")

    saved = stored(dashboard)
    assert saved.name == "Meine Übersicht"
    assert saved.lock_version == dashboard.lock_version + 1
    assert saved.layout != dashboard.layout

    assert [%{operation: :create}, %{operation: :update, actor_type: :owner_ui}] =
             Journal.list_entries(resource_type: "dashboard") |> Enum.sort_by(& &1.id)

    refute has_element?(view, "#dashboard-edit-name")
    assert text(view, "#app-topbar-title") =~ "Meine Übersicht"
    menu = texts(view, "#dashboard-switcher a")
    assert "Meine Übersicht" in menu
    refute "Alpha" in menu

    press(view, "edit-start")
    assert typed(view) == "Meine Übersicht"
    view |> element("#dashboard-edit-name-form") |> render_submit(%{"name" => "Beta"})
    assert stored(dashboard).name == "Beta"
    refute has_element?(view, "#dashboard-edit-name")
    assert journal_count() == 3

    press(view, "edit-start")
    type_name(view, "Gamma")
    render_hook(view, "edit_name_submit", %{})
    assert stored(dashboard).name == "Gamma"
    refute has_element?(view, "#dashboard-edit-name")

    {:ok, _deleted} = Dashboards.delete_dashboard(Actor.owner_ui(), dashboard.id)
    template = conn |> german() |> open("/")
    assert has_element?(template, "[data-role='template-banner']")
    refute has_element?(template, "#dashboard-edit-name")
  end

  # User story:
  # As the operator who typed a name the rules refuse,
  # I want to be told at the field, in a sentence,
  # so that I can correct it and nothing half-right is stored.
  #
  # Acceptance criteria:
  # - A 61-character and a blank name, then „Fertig“: nothing is stored, the
  #   edit stays open with the typed name in the field, which is marked
  #   invalid, described by its error, an alert, and gets the focus; the
  #   status line still says that nothing is stored until „Fertig“.
  # - Typing again clears the error; a 60-character name is stored.
  test "a refused name is said as a sentence at the field, and nothing is stored", %{
    conn: conn,
    dashboard: dashboard
  } do
    view = open_editing(conn, dashboard)
    status = text(view, "#dashboard-edit-status")
    assert status =~ "Fertig"

    for {name, sentence} <- [
          {String.duplicate("x", 61), "Der Name darf höchstens 60 Zeichen lang sein."},
          {"   ", "Der Name darf nicht leer sein."}
        ] do
      type_name(view, name)
      refute has_element?(view, "#dashboard-edit-name-error")
      refute has_element?(view, "#dashboard-edit-name[aria-invalid]")

      press(view, "edit-done")
      assert text(view, "#dashboard-edit-name-error[role='alert']") == sentence
      assert typed(view) == name

      assert has_element?(
               view,
               "#dashboard-edit-name[aria-invalid='true'][aria-describedby='dashboard-edit-name-error']"
             )

      assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-name"]})
      assert text(view, "#dashboard-edit-status") == status
      assert has_element?(view, "[data-role='edit-handle']")
      assert stored(dashboard) == dashboard
      assert journal_count() == 1
    end

    sixty = String.duplicate("y", 60)
    type_name(view, sixty)
    press(view, "edit-done")
    assert stored(dashboard).name == sixty
  end

  # User story:
  # As the operator renaming while my agent changed the same dashboard,
  # I want the name I typed kept through the stale save, and a name stored
  # meanwhile shown,
  # so that I do not type mine again and never overwrite a rename I did not
  # see.
  #
  # Acceptance criteria:
  # - A write by the agent between opening the edit and „Fertig“ makes
  #   „Fertig“ store nothing; the stale panel shows and the field keeps the
  #   typed name.
  # - Renamed elsewhere, the panel's stored version says „Name: Woanders“ as
  #   its first line, before its widgets; changed elsewhere without a rename,
  #   it has no name line.
  # - „Weiter bearbeiten“ keeps the typed name, and the next „Fertig“ stores
  #   it.
  test "a stale save keeps the typed name and names the one stored elsewhere", %{
    conn: conn,
    dashboard: dashboard
  } do
    agent = Actor.api_token_rw("test-agent")
    view = open_editing(conn, dashboard)
    type_name(view, "Getippt")

    {:ok, moved} =
      Dashboards.replace_dashboard(agent, dashboard.id, %{
        "name" => "Alpha",
        "layout" => Enum.reverse(dashboard.layout),
        "lock_version" => dashboard.lock_version
      })

    press(view, "edit-done")
    assert has_element?(view, "[data-role='edit-stale']")
    refute has_element?(view, "[data-role='stored-name']")
    assert stored(dashboard) == moved
    assert typed(view) == "Getippt"
    press(view, "edit-keep")

    {:ok, renamed} = Dashboards.rename_dashboard(agent, dashboard.id, "Woanders")
    view |> element("#dashboard-edit-name-form") |> render_submit(%{"name" => "Getippt"})
    assert text(view, "[data-role='edit-stale'] [data-role='stored-name']") == "Name: Woanders"
    assert has_element?(view, "[data-role='stored-name'] + ol")
    assert stored(dashboard) == renamed

    press(view, "edit-keep")
    assert typed(view) == "Getippt"
    press(view, "edit-done")
    assert %{name: "Getippt", lock_version: version} = stored(dashboard)
    assert version == renamed.lock_version + 1
  end
end
