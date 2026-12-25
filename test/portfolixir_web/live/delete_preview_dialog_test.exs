defmodule PortfolixirWeb.DeletePreviewDialogTest do
  # What the delete dialog says for given data: of a dashboard, and of a
  # classification, a category and a view what goes, what stays and which
  # rules refuse it. A page's own part, from the button to the delete, is
  # dashboard_delete_test.exs and delete_preview_dialog_live_test.exs, the
  # dialog's focus in a browser test/browser/dashboard_edit_test.exs.
  # group: :dashboards -- the test stores dashboards, and a create takes the
  # count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, node!: 2, text: 1, text: 2, text: 3, texts: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.DeletePreviewDialog

  defp copy!(template) do
    {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), template, %{})
    dashboard
  end

  # The dialog as the page draws it for `dashboard`, in German.
  defp drawn(dashboard) do
    in_locale("de", fn ->
      subject = DeletePreviewDialog.dashboard_subject(dashboard)
      {:ok, dialog} = DeletePreviewDialog.open(Actor.owner_ui(), :dashboard, dashboard, subject)
      render(dialog)
    end)
  end

  # The dialog of the category, tree or view „Growth“, from what it holds.
  defp drawn(kind, locale, held) do
    dialog =
      Map.merge(
        %{
          kind: kind,
          id: 7,
          name: "Growth",
          subject: %{name: "Growth"},
          state: :removes,
          removed: nil,
          rules: [],
          changed?: false
        },
        Map.new(held)
      )

    in_locale(locale, fn -> render(dialog) end)
  end

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)

  defp render(dialog) do
    render_component(&DeletePreviewDialog.dialog/1,
      dialog: dialog,
      focus_fallback: "#dashboard-delete"
    )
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

  # User story (V4, #894; board 04):
  # As the operator deleting a classification, a category or a view,
  # I want the dialog to say what goes with it and what stays, in the
  # language I read the app in,
  # so that I know what I give up before I give it up.
  #
  # Acceptance criteria:
  # - One line per kind of row with its count, in a fixed order. A kind
  #   without rows gets none, nor do the subject itself and a view's bucket
  #   sets; a category is named in the line of the categories below it.
  # - With no line left the dialog says that nothing else goes.
  # - The title and the confirm name the act; what stays and the journal's
  #   sentence follow.
  test "the dialog counts each kind of row that goes with the subject" do
    for {row, kind, removed, english, german} <- [
          {"every kind", :classification,
           [
             classifications: 1,
             categories: 6,
             assignments: 2,
             target_plans: 2,
             targets: 3,
             depot_snapshots: 2
           ],
           [
             "6 categories",
             "2 security assignments",
             "2 target plans",
             "3 target weights",
             "2 snapshots"
           ],
           [
             "6 Kategorien",
             "2 Wertpapierzuordnungen",
             "2 Soll-Pläne",
             "3 Zielgewichte",
             "2 Snapshots"
           ]},
          {"one of each", :classification,
           [categories: 1, assignments: 1, target_plans: 1, targets: 1, depot_snapshots: 1],
           [
             "1 category",
             "1 security assignment",
             "1 target plan",
             "1 target weight",
             "1 snapshot"
           ],
           ["1 Kategorie", "1 Wertpapierzuordnung", "1 Soll-Plan", "1 Zielgewicht", "1 Snapshot"]},
          {"a branch of two", :category, [categories: 2, assignments: 2],
           ["“Growth” and 1 category below it", "2 security assignments"],
           ["„Growth“ und 1 Kategorie darunter", "2 Wertpapierzuordnungen"]},
          {"a branch of three", :category, [categories: 3],
           ["“Growth” and 2 categories below it"], ["„Growth“ und 2 Kategorien darunter"]},
          {"a category alone", :category, [categories: 1, targets: 1], ["1 target weight"],
           ["1 Zielgewicht"]},
          {"a view", :view, [views: 1, view_include_buckets: 2, target_plans: 1],
           ["1 target plan"], ["1 Soll-Plan"]}
        ],
        {locale, lead, lines} <- [
          {"en", "The delete removes:", english},
          {"de", "Das Löschen entfernt:", german}
        ] do
      html = drawn(kind, locale, removed: counts(removed))
      list = node!(html, "[data-role='delete-preview-removes']")

      assert texts(list, "p", []) ++ texts(list, "li", sep: "") == [lead | lines],
             "#{row}, #{locale}"
    end
  end

  test "the dialog names its act and says what stays" do
    for {kind, removed, locale, act, stays} <- [
          {:classification, [classifications: 1], "en", "Delete classification",
           "The securities themselves, their bookings and quotes stay."},
          {:classification, [classifications: 1], "de", "Klassifizierung löschen",
           "Die Wertpapiere selbst, ihre Buchungen und Kurse bleiben."},
          {:category, [categories: 1], "en", "Delete category",
           "The securities themselves stay; in this classification they then sit under “Unassigned”."},
          {:category, [categories: 1], "de", "Kategorie löschen",
           "Die Wertpapiere selbst bleiben; in dieser Klassifizierung stehen sie danach unter „Nicht zugeordnet“."},
          {:view, [views: 1, view_include_buckets: 1], "en", "Delete view",
           "The buckets and their assignments stay."},
          {:view, [views: 1, view_include_buckets: 1], "de", "Ansicht löschen",
           "Die Buckets und ihre Zuordnungen bleiben."}
        ] do
      html = drawn(kind, locale, removed: counts(removed))
      {nothing, journal} = always_said(locale)

      assert {text(html, "#delete-preview-title"), text(html, "#delete-preview-confirm"),
              said(html, "nothing"), said(html, "kept"), said(html, "journal")} ==
               {act, act, nothing, stays, journal}
    end
  end

  # User story (V4, #894; board 04, "the confirm holds to the list it showed"):
  # As the operator whose confirm came after the subject had changed,
  # I want the dialog to say that nothing was deleted and that it now shows
  # the new state,
  # so that I read the list again before I confirm.
  test "a dialog confirmed too late says that nothing was deleted" do
    for {locale, note} <- [
          {"en",
           "What the delete removes changed while this dialog was open. Nothing was deleted; the dialog now shows the new state."},
          {"de",
           "Was das Löschen entfernt, hat sich geändert, während dieser Dialog offen war. Nichts wurde gelöscht; der Dialog zeigt jetzt den neuen Stand."}
        ] do
      late = drawn(:category, locale, removed: counts(categories: 1), changed?: true)
      assert text(late, "[data-role='delete-preview-changed'] .data-note__body") == note

      asked = drawn(:category, locale, removed: counts(categories: 1))
      assert texts(asked, "[data-role='delete-preview-changed']", []) == [], locale
    end
  end

  defp counts(removed), do: Map.new(removed, fn {of, count} -> {of, %{count: count}} end)

  defp always_said("en"),
    do:
      {"Nothing else is removed with it.",
       "The audit journal records each deletion with every value; none of it can be restored."}

  defp always_said("de"),
    do:
      {"Sonst wird nichts mit gelöscht.",
       "Das Audit-Journal hält jede Löschung mit allen Werten fest; wiederherstellen lässt sich nichts davon."}

  # User story (ADR-0049 §8; #871, pick G6-A, board
  # ux-design-2026-09-24/06-view-rule-reach; V4, #894):
  # As the operator whose delete is refused because rules read the subject,
  # I want the dialog to name each rule, its status and the view it applies
  # in, and the name to take me to Wealth → Risk in that view,
  # so that I find the rule where the message says it is.
  #
  # Acceptance criteria:
  # - The rule's name, and only it, is a link, with the view the rule applies
  #   in or `view=total` for a rule of the whole portfolio. The name is text,
  #   never markup.
  # - The dialog says that the delete stays blocked and that retiring the rule
  #   stops its evaluation. It offers "Close" and no delete, and lists nothing
  #   as removed.
  test "a refusal names its rules, each linked to Risk in the view it applies in" do
    rules = [
      %{id: 3, name: "Spielgeld <b>klein</b>", status: :in_force, view_id: nil, view_name: nil},
      %{id: 4, name: "Breit streuen", status: :retired, view_id: 9, view_name: "Spekulativ"}
    ]

    for {locale, title, lead, first, second, why, close} <- [
          {"en", "Cannot delete", "Growth is read by policy rules:",
           "“Spielgeld <b>klein</b>” (in force, view “Everything”)",
           "“Breit streuen” (retired, view “Spekulativ”)",
           "A rule that has been in force keeps its subject as part of its history, so the delete stays blocked; retiring the rule on Wealth → Risk stops its evaluation.",
           "Close"},
          {"de", "Kann nicht gelöscht werden", "Growth wird von eigenen Regeln gelesen:",
           "„Spielgeld <b>klein</b>“ (gilt, Ansicht „Alles“)",
           "„Breit streuen“ (beendet, Ansicht „Spekulativ“)",
           "Eine Regel, die gegolten hat, behält ihren Bezug als Teil ihrer Geschichte; darum bleibt das Löschen gesperrt. Sie auf „Vermögen → Risiko“ zu beenden, stoppt ihre Auswertung.",
           "Schließen"}
        ] do
      html = drawn(:view, locale, state: :refused, rules: rules)

      assert text(html, "#delete-preview-title") == title
      assert text(html, ".modal-body > p:not([data-role])", sep: "") == lead
      assert texts(html, "[data-role='delete-preview-rules'] li", sep: "") == [first, second]
      assert said(html, "refusal-why") == why

      links = Floki.find(node!(html, "[data-role='delete-preview-rules']"), "a")

      assert Enum.map(links, &{attribute(&1, "a", "href"), text(&1)}) ==
               [{"/risk?view=total", "Spielgeld <b>klein</b>"}, {"/risk?view=9", "Breit streuen"}]

      assert texts(html, ".modal-footer button", []) == [close]
      assert Floki.find(node!(html, ".modal-body"), "[data-role='delete-preview-removes']") == []
    end
  end
end
