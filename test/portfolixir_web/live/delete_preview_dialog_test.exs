defmodule PortfolixirWeb.DeletePreviewDialogTest do
  # What the delete dialog says of a dashboard. The delete itself is
  # dashboard_delete_test.exs; the dialog of a classification, a category and
  # a view delete_preview_dialog_live_test.exs, its focus in a browser
  # test/browser/dashboard_edit_test.exs.
  # group: :dashboards -- the test stores dashboards, and a create takes the
  # count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, node!: 2, text: 1, text: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.DeletePreviewDialog

  defp copy!(template) do
    {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), template, %{})
    dashboard
  end

  # The dialog as the page draws it for `dashboard`, in German.
  defp drawn(dashboard) do
    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      subject = DeletePreviewDialog.dashboard_subject(dashboard)
      {:ok, dialog} = DeletePreviewDialog.open(Actor.owner_ui(), :dashboard, dashboard, subject)

      render_component(&DeletePreviewDialog.dialog/1,
        dialog: dialog,
        focus_fallback: "#dashboard-delete"
      )
    end)
  end

  defp said(html, part), do: text(html, "[data-role='delete-preview-#{part}']")

  # User story (#1567; ADR-0062's amendment of 2026-12-03, point 5):
  # As the operator about to delete a dashboard,
  # I want the dialog to say what it is and what goes with it,
  # so that I delete knowing that only the arrangement goes.
  #
  # Acceptance criteria:
  # - The box names the dashboard, its count of widgets and the template it
  #   was copied from, a starter as one; an empty-handed one names none.
  # - Nothing else goes, the widgets' data stay, and only a starter's dialog
  #   says that it does not come back; the journal's line stands under them.
  # - Cancel has the focus, and the confirm names the dashboard. Opening
  #   deletes nothing.
  test "the dialog names the dashboard, its template and what stays" do
    stays =
      "Die Widgets lesen nur: Buchungen, Kurse, Ansichten, Snapshots und gespeicherte " <>
        "Zeiträume bleiben."

    gone =
      " Ein gelöschtes Start-Dashboard kommt nicht von selbst wieder; „Neues Dashboard“ " <>
        "legt es aus der Galerie neu an."

    for {dashboard, name, ids, kept} <- [
          {copy!("snapshots"), "Snapshots", "2 Widgets · Start-Dashboard „Snapshots“",
           stays <> gone},
          {copy!("pullbacks"), "Rücksetzer", "6 Widgets · Vorlage „Rücksetzer“", stays},
          {dashboard!("Eigenes", stacked([{"due", "S"}])), "Eigenes", "1 Widget", stays}
        ] do
      html = drawn(dashboard)
      box = node!(html, "[data-role='delete-preview-subject']")

      assert {name, text(html, "#delete-preview-title"), text(box, ".phone-row__name"),
              text(box, ".phone-row__ids"), said(html, "nothing"), said(html, "kept")} ==
               {name, "Dashboard löschen", name, ids, "Sonst wird nichts mit gelöscht.", kept}

      assert said(html, "journal") =~ "Audit-Journal", name
      assert text(html, "[autofocus]") == "Abbrechen", name

      confirm = node!(html, "#delete-preview-confirm.button-danger")

      assert {text(confirm), attribute(confirm, "button", "phx-value-kind"),
              attribute(confirm, "button", "phx-value-id")} ==
               {"Dashboard löschen", "dashboard", to_string(dashboard.id)}

      assert Dashboards.get_dashboard(dashboard.id), name
    end
  end
end
