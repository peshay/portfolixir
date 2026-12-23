defmodule PortfolixirWeb.DashboardDeleteTest do
  # A dashboard deleted from its edit bar: the page, the journal and what
  # opens next. What the dialog says is delete_preview_dialog_test.exs, that a
  # template offers no delete dashboard_page_test.exs, the focus in a browser
  # test/browser/dashboard_edit_test.exs.
  # group: :dashboards -- every test stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 0, deposit!: 3]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, node!: 2, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Journal

  @dialog "#delete-preview-dialog"
  @status "#dashboard-edit-status"

  # With nothing booked the page is the onboarding wizard, no dashboard.
  setup do
    deposit!(base_world(), "1000", ~D[2026-01-10])
    :ok
  end

  defp board!(name), do: dashboard!(name, stacked([{"due", "S"}]))

  defp edit(conn, dashboard) do
    view = conn |> german() |> open("/dashboards/#{dashboard.id}")
    view |> element("[data-role='edit-start']") |> render_click()
    view
  end

  defp ask(view), do: view |> element("#dashboard-delete") |> render_click()
  defp cancel(view), do: view |> element("[data-role='delete-preview-cancel']") |> render_click()
  defp confirm(view), do: view |> element("#delete-preview-confirm") |> render_click()

  defp deletes do
    for %{operation: :delete} = entry <- Journal.list_entries(resource_type: "dashboard"),
        do: {entry.resource_id, entry.actor_type}
  end

  # User story (#1567; ADR-0062's amendment of 2026-12-03, point 5, and §7):
  # As the operator who does not want a starter the boot stored,
  # I want to delete it on the screen, by keyboard too,
  # so that it is gone from the menu, does not come back, and I hear it.
  #
  # Acceptance criteria:
  # - „Dashboard löschen …“ stands after „Fertig“ in the edit bar, in the
  #   danger style, and nowhere outside the edit mode. The dialog alone
  #   deletes nothing.
  # - The confirm deletes, journaled under the UI's actor, and opens the
  #   menu's first dashboard, out of the edit mode, the deleted one no longer
  #   offered; the status region says what was deleted, and the focus is asked
  #   for the top bar's name, whichever form of it is drawn.
  # - The boot's starter task run again does not store it.
  test "a starter deleted in the edit bar is gone from the menu and stays deleted",
       %{conn: conn} do
    first = board!("Bleibt")
    {:ok, _report} = Starters.seed()
    snapshots = Enum.find(Dashboards.list_dashboards(), &(&1.template_key == "snapshots"))

    refute conn
           |> german()
           |> open("/dashboards/#{snapshots.id}")
           |> has_element?("#dashboard-delete")

    view = edit(conn, snapshots)
    assert "Snapshots" in texts(view, "#dashboard-switcher a")

    button = ".dashboard-edit-actions #dashboard-edit-done + #dashboard-delete.button-danger"
    assert text(view, button) == "Dashboard löschen …"
    ask(view)
    assert has_element?(view, @dialog, "Snapshots")
    assert deletes() == []

    confirm(view)
    assert_patch(view, "/dashboards/#{first.id}")
    assert deletes() == [{to_string(snapshots.id), :owner_ui}]
    assert Dashboards.get_dashboard(snapshots.id) == nil

    refute has_element?(view, @dialog)
    refute has_element?(view, "#dashboard-edit-name")
    assert text(view, "#app-topbar-title .topbar-title-text") == "Bleibt"
    menu = texts(view, "#dashboard-switcher a")
    assert "Bleibt" in menu
    refute "Snapshots" in menu

    assert text(view, @status) == "Dashboard „Snapshots“ gelöscht."

    assert_push_event(view, "dashboard-edit-focus", %{
      ids: ["app-topbar-switcher", "app-topbar-title"]
    })

    assert node!(view, "button#app-topbar-switcher")
    assert attribute(view, "#app-topbar-title", "tabindex") == "-1"

    {:ok, _report} = Starters.seed()
    refute Enum.any?(Dashboards.list_dashboards(), &(&1.template_key == "snapshots"))
  end

  # User story (Sprint 34's closing act):
  # As the operator whose dashboard was deleted elsewhere while its dialog
  # stood open,
  # I want the confirm to say so and open another dashboard,
  # so that I am not left in an edit of a dashboard that is gone.
  #
  # Acceptance criteria:
  # - Nothing more is deleted; the menu's first dashboard opens, the dialog is
  #   closed, and the status region says what happened to the edit.
  test "a dashboard deleted elsewhere while its dialog is open is said so", %{conn: conn} do
    kept = board!("Bleibt")
    own = board!("Eigenes")
    view = edit(conn, own)
    ask(view)
    {:ok, _removed} = Dashboards.delete_dashboard(Actor.api_token_rw("test-agent"), own.id)

    confirm(view)
    assert_patch(view, "/dashboards/#{kept.id}")
    assert deletes() == [{to_string(own.id), :api_token_rw}]
    refute has_element?(view, @dialog)

    assert text(view, @status) ==
             "Das bearbeitete Dashboard wurde anderswo gelöscht; die Bearbeitung endet " <>
               "ungespeichert."
  end

  # User story (#1567; ADR-0062 §7):
  # As the operator whose agent changes the dashboard while the dialog is open,
  # I want the delete to refuse what I did not see,
  # so that I never delete a dashboard other than the one the dialog named.
  #
  # Acceptance criteria:
  # - „Abbrechen“ closes the dialog, the dashboard stored and its edit open;
  #   the dialog returns the focus to the button that opened it.
  # - After a rename by the agent the confirm deletes nothing; the dialog says
  #   so and names the dashboard as it is stored now.
  # - The next confirm deletes it, and with the last dashboard gone `/` opens.
  test "a dashboard changed since the dialog opened is not deleted", %{conn: conn} do
    own = board!("Eigenes")
    view = edit(conn, own)
    ask(view)
    assert attribute(view, @dialog, "data-focus-fallback") == "#dashboard-delete"
    cancel(view)
    refute has_element?(view, @dialog)
    assert has_element?(view, "[data-role='edit-handle']")

    ask(view)
    agent = Actor.api_token_rw("test-agent")
    {:ok, _renamed} = Dashboards.update_dashboard(agent, own.id, %{"name" => "Vom Agenten"})
    confirm(view)

    assert deletes() == []
    assert has_element?(view, "[data-role='delete-preview-changed']")
    name = "[data-role='delete-preview-subject'] .phone-row__name"
    assert text(view, name) == "Vom Agenten"

    confirm(view)
    assert_patch(view, "/")
    assert deletes() == [{to_string(own.id), :owner_ui}]
  end
end
