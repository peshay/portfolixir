defmodule PortfolixirWeb.DashboardRenameTest do
  # Sprint 34 E1 (#1567; ADR-0062's amendment of 2026-12-03, point 5;
  # board ux-design-2026-12-03-sprint34/01 A ①): the edit mode renames.
  # On a stored dashboard the edit bar carries a „Name“ field, prefilled;
  # „Fertig“ stores the name and the layout in one
  # `Dashboards.replace_dashboard/3` with the lock_version the edit read,
  # „Zurücksetzen“ discards both, and a name the API's rules refuse is
  # said at the field while nothing is stored.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30); every module that creates
  # one joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PreferenceCookieHelpers
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal

  @layout [
    %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1},
    %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 1}
  ]

  defp seed do
    world = base_world()

    {:ok, security} =
      Portfolixir.Catalog.create_security(Actor.owner_ui(), %{name: "ACME", currency_code: "EUR"})

    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "120")
    world
  end

  defp german(conn), do: put_preference_cookie(conn, "portfolixir_locale", "de")

  defp dashboard!(name \\ "Alpha") do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => name, "layout" => @layout})

    dashboard
  end

  defp open_editing(conn, dashboard) do
    {:ok, view, _html} = conn |> german() |> live("/dashboards/#{dashboard.id}")
    view |> element("[data-role='edit-start']") |> render_click()
    view
  end

  defp document(view), do: view |> render() |> Floki.parse_document!()

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp field_value(view) do
    view |> document() |> Floki.find("#dashboard-edit-name") |> Floki.attribute("value") |> hd()
  end

  defp type_name(view, name),
    do: view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => name})

  defp topbar_title(view), do: view |> document() |> Floki.find("#app-topbar-title") |> text()

  defp switcher_names(view) do
    view
    |> document()
    |> Floki.find("#dashboard-switcher a")
    |> Enum.map(&text/1)
  end

  defp journal_count, do: length(Journal.list_entries(resource_type: "dashboard"))

  # User story:
  # As the operator who wants a dashboard called by its own name,
  # I want a „Name“ field in the edit bar that „Fertig“ stores with the
  # layout,
  # so that I rename it where I arrange it, without the API.
  #
  # Acceptance criteria:
  # - In the edit mode of a stored dashboard the bar shows a „Name“ field
  #   (label tied to the input), prefilled with the stored name.
  # - A typed name and a moved widget, then „Fertig“: one journaled
  #   update stores both, the name trimmed; lock_version rises by one.
  # - The top bar's title and the dashboard menu show the new name.
  # - Enter in the field saves as „Fertig“ does.
  # - A template has no field.
  test "„Fertig“ stores the typed name and the layout in one write", %{conn: conn} do
    seed()
    {:ok, template, _html} = conn |> german() |> live("/")
    assert has_element?(template, "[data-role='template-banner']")
    refute has_element?(template, "#dashboard-edit-name")

    dashboard = dashboard!()

    {:ok, view, _html} = conn |> german() |> live("/dashboards/#{dashboard.id}")
    refute has_element?(view, "#dashboard-edit-name")
    view |> element("[data-role='edit-start']") |> render_click()

    assert has_element?(view, "label[for='dashboard-edit-name']", "Name")
    assert field_value(view) == "Alpha"

    type_name(view, "  Meine Übersicht  ")

    view
    |> element("[data-widget-kind='performance'] [data-role='edit-handle']")
    |> render_keydown(%{"key" => "ArrowDown"})

    assert journal_count() == 1
    view |> element("[data-role='edit-done']") |> render_click()

    stored = Dashboards.get_dashboard(dashboard.id)
    assert stored.name == "Meine Übersicht"
    assert stored.lock_version == dashboard.lock_version + 1
    assert stored.layout != dashboard.layout

    assert [%{operation: :create}, %{operation: :update, actor_type: :owner_ui}] =
             Journal.list_entries(resource_type: "dashboard") |> Enum.sort_by(& &1.id)

    refute has_element?(view, "#dashboard-edit-name")
    assert topbar_title(view) =~ "Meine Übersicht"
    assert "Meine Übersicht" in switcher_names(view)
    refute "Alpha" in switcher_names(view)

    # Enter in the field saves, as „Fertig“ does.
    view |> element("[data-role='edit-start']") |> render_click()
    assert field_value(view) == "Meine Übersicht"
    view |> element("#dashboard-edit-name-form") |> render_submit(%{"name" => "Beta"})

    assert Dashboards.get_dashboard(dashboard.id).name == "Beta"
    refute has_element?(view, "#dashboard-edit-name")
    assert journal_count() == 3

    # The S34 closing act (item 11, Codecov's uncovered line in edit.ex):
    # a submit that carries no name (a client's, not the form's) keeps the
    # name typed before and saves it, as „Fertig“ does.
    view |> element("[data-role='edit-start']") |> render_click()
    type_name(view, "Gamma")
    render_hook(view, "edit_name_submit", %{})

    assert Dashboards.get_dashboard(dashboard.id).name == "Gamma"
    refute has_element?(view, "#dashboard-edit-name")
  end

  # User story:
  # As the operator who typed a name and changed my mind,
  # I want „Zurücksetzen“ to bring the stored name back,
  # so that nothing I typed is stored.
  #
  # Acceptance criteria:
  # - After a typed name, „Zurücksetzen“ shows the stored name again.
  # - „Fertig“ after it writes nothing.
  test "„Zurücksetzen“ restores the stored name", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)

    type_name(view, "Beta")
    assert field_value(view) == "Beta"

    view |> element("[data-role='edit-reset']") |> render_click()
    assert field_value(view) == "Alpha"

    view |> element("[data-role='edit-done']") |> render_click()
    assert journal_count() == 1
    assert Dashboards.get_dashboard(dashboard.id).name == "Alpha"
  end

  # User story:
  # As the operator who typed a name the rules refuse,
  # I want to be told at the field,
  # so that I can correct it and nothing half-right is stored.
  #
  # Acceptance criteria:
  # - A 61-character name, then „Fertig“: nothing is stored (no journal
  #   entry, the name and layout as before), the edit stays open with the
  #   typed name in the field, which is marked invalid and described by
  #   its error, the error naming the limit.
  # - A blank name is refused the same way.
  # - Typing again clears the error; a 60-character name is stored.
  test "a refused name is a field error and nothing is stored", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)

    too_long = String.duplicate("x", 61)
    type_name(view, too_long)
    view |> element("[data-role='edit-done']") |> render_click()

    assert journal_count() == 1
    stored = Dashboards.get_dashboard(dashboard.id)
    assert stored.name == "Alpha"
    assert stored.lock_version == dashboard.lock_version

    assert has_element?(view, "[data-role='edit-handle']")
    assert field_value(view) == too_long

    assert has_element?(
             view,
             "#dashboard-edit-name[aria-invalid='true'][aria-describedby='dashboard-edit-name-error']"
           )

    assert view |> document() |> Floki.find("#dashboard-edit-name-error") |> text() =~ "60"
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-edit-name"]})

    type_name(view, "   ")
    refute has_element?(view, "#dashboard-edit-name-error")
    view |> element("[data-role='edit-done']") |> render_click()
    assert has_element?(view, "#dashboard-edit-name-error")
    assert journal_count() == 1

    sixty = String.duplicate("y", 60)
    type_name(view, sixty)
    refute has_element?(view, "#dashboard-edit-name[aria-invalid]")
    view |> element("[data-role='edit-done']") |> render_click()
    assert Dashboards.get_dashboard(dashboard.id).name == sixty
  end

  # User story (Sprint 34 closing act, design critic, finding 8; DESIGN.md:
  # an error is a sentence):
  # As the operator whose name was refused,
  # I want the error said as a sentence under the field and the bar's
  # status line kept,
  # so that I read what is wrong and still know that nothing is stored
  # until „Fertig“.
  #
  # Acceptance criteria:
  # - A 61-character name: „Der Name darf höchstens 60 Zeichen lang
  #   sein.“; a blank one: „Der Name darf nicht leer sein.“ (until the
  #   closing act the fragment „darf nicht leer sein“).
  # - The status line still says „Bearbeiten: Gespeichert wird erst mit
  #   „Fertig“.“ (until the closing act it emptied).
  # - The field stays marked invalid and described by the error, which is
  #   an alert.
  test "a refused name is said as a sentence and the status line stays", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)
    status = fn -> view |> document() |> Floki.find("#dashboard-edit-status") |> text() end
    error = fn -> view |> document() |> Floki.find("#dashboard-edit-name-error") |> text() end
    started = status.()
    assert started =~ "Fertig"

    type_name(view, String.duplicate("x", 61))
    view |> element("[data-role='edit-done']") |> render_click()
    assert error.() == "Der Name darf höchstens 60 Zeichen lang sein."
    assert status.() == started

    assert has_element?(
             view,
             "#dashboard-edit-name[aria-invalid='true'][aria-describedby='dashboard-edit-name-error']"
           )

    assert has_element?(view, "#dashboard-edit-name-error[role='alert']")

    type_name(view, "  ")
    view |> element("[data-role='edit-done']") |> render_click()
    assert error.() == "Der Name darf nicht leer sein."
    assert status.() == started
  end

  # User story:
  # As the operator renaming while my agent changed the same dashboard,
  # I want the name I typed kept through the stale save,
  # so that I do not type it again.
  #
  # Acceptance criteria:
  # - A replace by the agent between opening the edit and „Fertig“ makes
  #   „Fertig“ store nothing; the stale panel shows and the field keeps
  #   the typed name.
  # - „Weiter bearbeiten“ keeps it, and the next „Fertig“ stores it.
  test "a stale save keeps the typed name in the field", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)

    type_name(view, "Beta")

    {:ok, agents} =
      Dashboards.replace_dashboard(Actor.api_token_rw("test-agent"), dashboard.id, %{
        "name" => "Agent's",
        "layout" => @layout,
        "lock_version" => dashboard.lock_version
      })

    view |> element("[data-role='edit-done']") |> render_click()

    assert has_element?(view, "[data-role='edit-stale']")
    assert Dashboards.get_dashboard(dashboard.id).name == "Agent's"
    assert field_value(view) == "Beta"

    view |> element("[data-role='edit-keep']") |> render_click()
    assert field_value(view) == "Beta"
    view |> element("[data-role='edit-done']") |> render_click()

    stored = Dashboards.get_dashboard(dashboard.id)
    assert stored.name == "Beta"
    assert stored.lock_version == agents.lock_version + 1
  end

  # User story (Sprint 34 closing act, accessibility lens, finding 5):
  # As the operator whose save was refused because the dashboard was
  # renamed elsewhere,
  # I want the stored version to show the name stored now,
  # so that „Weiter bearbeiten“ and „Fertig“ never overwrite a rename I
  # did not see.
  #
  # Acceptance criteria:
  # - Renamed elsewhere to „Woanders“ while „Getippt“ is typed: the stale
  #   panel's stored version says „Name: Woanders“ as its first line
  #   (until the closing act it listed the widgets only, and the name
  #   stood nowhere on the page).
  # - Changed elsewhere without a rename: no name line.
  test "the stale panel names the name stored elsewhere", %{conn: conn} do
    seed()
    dashboard = dashboard!()
    view = open_editing(conn, dashboard)
    type_name(view, "Getippt")

    {:ok, _renamed} =
      Dashboards.rename_dashboard(Actor.api_token_rw("test-agent"), dashboard.id, "Woanders")

    view |> element("#dashboard-edit-name-form") |> render_submit(%{"name" => "Getippt"})

    stale = view |> document() |> Floki.find("[data-role='edit-stale']")
    assert text(stale) =~ "Woanders"
    # The stored version's first line, before its widgets.
    assert text(Floki.find(stale, "[data-role='stored-name']")) == "Name: Woanders"
    assert [_grid] = Floki.find(stale, "[data-role='stored-name'] + ol")

    other = dashboard!("Gamma")
    view = open_editing(conn, other)

    {:ok, _moved} =
      Dashboards.replace_dashboard(Actor.api_token_rw("test-agent"), other.id, %{
        "name" => "Gamma",
        "layout" => Enum.reverse(@layout),
        "lock_version" => other.lock_version
      })

    type_name(view, "Delta")
    view |> element("[data-role='edit-done']") |> render_click()
    assert has_element?(view, "[data-role='edit-stale']")
    refute has_element?(view, "[data-role='stored-name']")
  end
end
