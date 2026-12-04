defmodule PortfolixirWeb.DashboardDeleteTest do
  # Sprint 34 E2 (#1567; ADR-0062's amendment of 2026-12-03, point 5;
  # board ux-design-2026-12-03-sprint34/01 A ②, ③): the edit mode
  # deletes. „Dashboard löschen …“ is the edit bar's last button, on a
  # stored dashboard only; it opens the app's delete dialog
  # (`PortfolixirWeb.DeletePreviewDialog`, kind `:dashboard`), which reads
  # the dry run `DELETE /api/v1/dashboards/:id?dry_run=true` answers with
  # and deletes held to that answer and to the dashboard as the dialog
  # read it. Afterwards the page opens the menu's first dashboard, or `/`.
  # The ModalDialog hook's focus return runs in a real browser
  # (test/browser/dashboard_edit_test.exs); here the dialog names its
  # opener as the fallback.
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
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Journal

  @layout [
    %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1},
    %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 1},
    %{"kind" => "crashes", "size" => "L", "col" => 1, "row" => 5}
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

  defp dashboard!(name) do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => name, "layout" => @layout})

    dashboard
  end

  defp starter!(key) do
    {:ok, _report} = Starters.seed()
    Enum.find(Dashboards.list_dashboards(), &(&1.template_key == key))
  end

  defp open_editing(conn, dashboard) do
    {:ok, view, _html} = conn |> german() |> live("/dashboards/#{dashboard.id}")
    view |> element("[data-role='edit-start']") |> render_click()
    view
  end

  defp ask_delete(view), do: view |> element("#dashboard-delete") |> render_click()

  defp confirm(view), do: view |> element("#delete-preview-confirm") |> render_click()

  defp document(view), do: view |> render() |> Floki.parse_document!()

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp dialog_text(view, selector),
    do: view |> document() |> Floki.find("#delete-preview-dialog " <> selector) |> text()

  # User story:
  # As the operator who does not want a starter the boot stored,
  # I want to delete it on the screen,
  # so that it is gone from the menu and does not come back.
  #
  # Acceptance criteria:
  # - „Dashboard löschen …“ stands in the edit bar, after „Fertig“, in the
  #   danger style; outside the edit mode there is none.
  # - It opens the delete dialog; „Dashboard löschen“ in it deletes the
  #   starter, journaled as a delete under the UI's actor.
  # - The page opens the menu's first dashboard; the deleted one is not in
  #   the menu, and the boot's starter task run again does not store it.
  test "a starter deleted in the edit bar is gone from the menu and stays deleted",
       %{conn: conn} do
    seed()
    snapshots = starter!("snapshots")
    first = hd(Dashboards.list_dashboards())
    refute first.id == snapshots.id

    {:ok, view, _html} = conn |> german() |> live("/dashboards/#{snapshots.id}")
    refute has_element?(view, "#dashboard-delete")
    view |> element("[data-role='edit-start']") |> render_click()

    assert has_element?(
             view,
             ".dashboard-edit-actions #dashboard-edit-done + #dashboard-delete.button-danger",
             "Dashboard löschen …"
           )

    ask_delete(view)
    assert has_element?(view, "#delete-preview-dialog", "Dashboard löschen")
    assert Dashboards.get_dashboard(snapshots.id)

    confirm(view)
    to = assert_patch(view)
    assert to == "/dashboards/#{first.id}"

    assert Dashboards.get_dashboard(snapshots.id) == nil

    assert %{operation: :delete, actor_type: :owner_ui} =
             Journal.list_entries(resource_type: "dashboard")
             |> Enum.filter(&(&1.resource_id == to_string(snapshots.id)))
             |> Enum.max_by(& &1.id)

    {:ok, next, _html} = conn |> german() |> live(to)

    menu =
      next |> document() |> Floki.find("#dashboard-switcher a") |> Enum.map(&text/1)

    refute "Snapshots" in menu
    assert menu != []

    {:ok, _report} = Starters.seed()
    refute Enum.any?(Dashboards.list_dashboards(), &(&1.template_key == "snapshots"))
  end

  # User story (Sprint 34 closing act, accessibility lens, finding 6;
  # ADR-0062 §7: every edit action is announced):
  # As the operator who deletes a dashboard with the keyboard,
  # I want the page the delete opens to say what was deleted and to put
  # the focus at the top bar's dashboard name,
  # so that the delete is heard and the keyboard is not left on the page's
  # body.
  #
  # Acceptance criteria:
  # - After „Dashboard löschen“ the page it opens says „Dashboard
  #   „Eigenes“ gelöscht.“ in its status region `#dashboard-edit-status`
  #   (until the closing act the region was empty and focus fell to
  #   `<body>`).
  # - It asks the focus for the top bar's switcher (`#app-topbar-switcher`,
  #   the button the compact window shows), else the top bar's title
  #   (`#app-topbar-title`, focusable by script), whichever is drawn.
  test "the page a delete opens says what was deleted and takes the focus", %{conn: conn} do
    seed()
    _kept = dashboard!("Bleibt")
    own = dashboard!("Eigenes")
    view = open_editing(conn, own)
    ask_delete(view)

    confirm(view)
    assert_patch(view, "/dashboards/#{hd(Dashboards.list_dashboards()).id}")
    next = view

    assert text(Floki.find(document(next), "#dashboard-edit-status")) ==
             "Dashboard „Eigenes“ gelöscht."

    assert_push_event(next, "dashboard-edit-focus", %{
      ids: ["app-topbar-switcher", "app-topbar-title"]
    })

    assert [_button] = Floki.find(document(next), "button#app-topbar-switcher")
    assert ["-1"] = Floki.attribute(Floki.find(document(next), "#app-topbar-title"), "tabindex")

    # The page shows the dashboard it opened, out of the edit mode, and
    # its menu no longer offers the deleted one.
    assert text(Floki.find(document(next), "#app-topbar-title .topbar-title-text")) == "Bleibt"
    refute has_element?(next, "#dashboard-edit-name")
    menu = next |> document() |> Floki.find("#dashboard-switcher a") |> Enum.map(&text/1)
    assert "Bleibt" in menu
    refute "Eigenes" in menu
  end

  # User story:
  # As the operator about to delete a dashboard,
  # I want the dialog to say what it is and what goes with it,
  # so that I delete knowing that only the arrangement goes.
  #
  # Acceptance criteria:
  # - The title „Dashboard löschen“; the subject box names the dashboard,
  #   its count of widgets and, for a copy of a template, the template
  #   („Start-Dashboard „Snapshots““ for a starter).
  # - „Sonst wird nichts mit gelöscht.“ (the dry run removes the one
  #   dashboard), what stays, and for a starter that it does not come
  #   back on its own and that „Neues Dashboard“ makes a new one; the
  #   journal's line.
  # - A dashboard made empty-handed names no template and no starter line.
  # - The dialog's answer is the dry run's: nothing is deleted by opening
  #   it, and „Abbrechen“ (which has the focus) closes it; the focus then
  #   returns to the opener, „Dashboard löschen …“, its fallback named.
  test "the dialog names the dashboard, its widgets, its template and what stays",
       %{conn: conn} do
    seed()
    snapshots = starter!("snapshots")
    view = open_editing(conn, snapshots)
    ask_delete(view)

    assert dialog_text(view, "#delete-preview-title") == "Dashboard löschen"

    assert dialog_text(view, "[data-role='delete-preview-subject'] .phone-row__name") ==
             "Snapshots"

    assert dialog_text(view, "[data-role='delete-preview-subject'] .phone-row__ids") ==
             "2 Widgets · Start-Dashboard „Snapshots“"

    assert dialog_text(view, "[data-role='delete-preview-nothing']") ==
             "Sonst wird nichts mit gelöscht."

    assert dialog_text(view, "[data-role='delete-preview-kept']") ==
             "Die Widgets lesen nur: Buchungen, Kurse, Ansichten, Snapshots und gespeicherte " <>
               "Zeiträume bleiben. Ein gelöschtes Start-Dashboard kommt nicht von selbst " <>
               "wieder; „Neues Dashboard“ legt es aus der Galerie neu an."

    assert dialog_text(view, "[data-role='delete-preview-journal']") =~ "Audit-Journal"
    assert has_element?(view, "[data-role='delete-preview-cancel'][autofocus]", "Abbrechen")

    assert has_element?(
             view,
             "#delete-preview-dialog[data-focus-fallback='#dashboard-delete']"
           )

    view |> element("[data-role='delete-preview-cancel']") |> render_click()
    refute has_element?(view, "#delete-preview-dialog")
    assert has_element?(view, "#dashboard-delete")
    assert has_element?(view, "[data-role='edit-handle']")
    assert Dashboards.get_dashboard(snapshots.id)

    own = dashboard!("Eigenes")
    view = open_editing(conn, own)
    ask_delete(view)

    assert dialog_text(view, "[data-role='delete-preview-subject'] .phone-row__ids") ==
             "3 Widgets"

    assert dialog_text(view, "[data-role='delete-preview-kept']") ==
             "Die Widgets lesen nur: Buchungen, Kurse, Ansichten, Snapshots und gespeicherte " <>
               "Zeiträume bleiben."

    # A copy of a theme template (no starter) names its template, and no
    # starter line (the S34 closing act, item 11: no test drew it).
    {:ok, pullbacks} = Dashboards.copy_template(Actor.owner_ui(), "pullbacks", %{})
    view = open_editing(conn, pullbacks)
    ask_delete(view)

    assert dialog_text(view, "[data-role='delete-preview-subject'] .phone-row__ids") ==
             "#{length(pullbacks.layout)} Widgets · Vorlage „Rücksetzer“"

    refute dialog_text(view, "[data-role='delete-preview-kept']") =~ "Start-Dashboard"
  end

  # User story (the S34 closing act, item 11: the branch no test reached):
  # As the operator whose dashboard was deleted elsewhere while its delete
  # dialog stood open,
  # I want „Dashboard löschen“ to say so and open another dashboard,
  # so that I am not left in an edit of a dashboard that is gone.
  #
  # Acceptance criteria:
  # - The agent deletes it over the API's context after the dialog opened;
  #   „Dashboard löschen“ then deletes nothing more, the page opens the
  #   menu's first dashboard and says „Das bearbeitete Dashboard wurde
  #   anderswo gelöscht; die Bearbeitung endet ungespeichert.“
  test "a dashboard deleted elsewhere while its dialog is open is said so", %{conn: conn} do
    seed()
    kept = dashboard!("Bleibt")
    own = dashboard!("Eigenes")
    view = open_editing(conn, own)
    ask_delete(view)

    {:ok, _removed} = Dashboards.delete_dashboard(Actor.api_token_rw("test-agent"), own.id)

    confirm(view)
    assert_patch(view, "/dashboards/#{kept.id}")

    assert text(Floki.find(document(view), "#dashboard-edit-status")) ==
             "Das bearbeitete Dashboard wurde anderswo gelöscht; die Bearbeitung endet ungespeichert."

    refute has_element?(view, "#delete-preview-dialog")
  end

  # User story:
  # As the operator whose agent changed the dashboard while the dialog was
  # open,
  # I want the delete to refuse what I did not see,
  # so that I never delete a dashboard other than the one the dialog
  # named.
  #
  # Acceptance criteria:
  # - A rename by the agent after the dialog opened: „Dashboard löschen“
  #   deletes nothing, the dialog says the answer changed and names the
  #   new name.
  # - The next confirm, on what is now shown, deletes it; the last
  #   dashboard gone, the page opens `/`.
  test "the held delete refuses a dashboard changed since the dialog opened", %{conn: conn} do
    seed()
    own = dashboard!("Eigenes")
    view = open_editing(conn, own)
    ask_delete(view)

    {:ok, _renamed} =
      Dashboards.update_dashboard(Actor.api_token_rw("test-agent"), own.id, %{
        "name" => "Vom Agenten"
      })

    confirm(view)

    assert Dashboards.get_dashboard(own.id)
    assert has_element?(view, "[data-role='delete-preview-changed']")

    assert dialog_text(view, "[data-role='delete-preview-subject'] .phone-row__name") ==
             "Vom Agenten"

    refute Enum.any?(
             Journal.list_entries(resource_type: "dashboard"),
             &(&1.operation == :delete)
           )

    confirm(view)
    assert_patch(view, "/")
    assert Dashboards.get_dashboard(own.id) == nil
  end

  # User story:
  # As the operator on the shipped template,
  # I want no rename and no delete,
  # so that the template stays as shipped.
  #
  # Acceptance criteria:
  # - The template „Überblick“ shows neither the name field nor
  #   „Dashboard löschen …“; the events sent to it change nothing.
  test "a template shows neither the name field nor the delete", %{conn: conn} do
    seed()
    {:ok, view, _html} = conn |> german() |> live("/")
    assert has_element?(view, "[data-role='template-banner']")
    refute has_element?(view, "#dashboard-delete")
    refute has_element?(view, "#dashboard-edit-name")

    render_click(view, "ask_delete_dashboard", %{})
    refute has_element?(view, "#delete-preview-dialog")
    render_click(view, "confirm_delete_preview", %{"kind" => "dashboard", "id" => "1"})
    refute has_element?(view, "#delete-preview-dialog")
  end
end
