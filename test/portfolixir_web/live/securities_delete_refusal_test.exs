defmodule PortfolixirWeb.SecuritiesDeleteRefusalTest do
  # What the securities page says before a delete, and when a security cannot
  # be deleted: what still refers to it, and the way out (#918, pick H8.2 = A,
  # board 08-dialogs-copy). Policy rules that hold a security are
  # policy_rule_reference_live_test.exs. Every name is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quotes!: 2]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, texts: 2, texts: 3]

  import PortfolixirWeb.SecuritiesPage,
    only: [open_row_menu: 2, pick_row_action: 3, row_action: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Knowledge
  alias Portfolixir.Lifecycle.Delete
  alias PortfolixirWeb.Securities.RowContextMenu

  @dialog "#delete-blocked-dialog"

  # User story (#918; pick H8.2 = A, board 08-dialogs-copy):
  # As the operator deleting a security,
  # I want the confirmation to say what blocks a delete and what goes with
  # the security, and "Cannot delete" to name what blocks this one, counted,
  # so that I see why the way out is merge or retire, and take it there.
  #
  # Acceptance criteria:
  # - The confirmation names what blocks and what is removed with the
  #   security, "recorded in the journal" (R10d; the review of Sprint 19 U6).
  # - Research entries hold a security for good: the counts, the reason, and
  #   Cancel and Retire instead only; its name stands apart in <bdi>.
  # - Bookings and quotes are what a merge carries: the counts, the reason,
  #   and "Merge into…" beside them.
  # - The security is still there after either refusal; "Retire instead"
  #   closes the dialog and retires it.
  test "Cannot delete names what blocks, counted, and offers the way out", %{conn: conn} do
    world = base_world()
    researched = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")
    duplicate = create_security!(name: "Meridian Global Equity ETF", ticker: "MGEQ")

    for day <- [5, 6], do: buy!(world, researched, quantity: "1", date: Date.new!(2026, 1, day))
    buy!(world, duplicate, quantity: "1", date: ~D[2026-01-07])
    put_quotes!(duplicate, [{~D[2026-01-05], "100"}, {~D[2026-01-06], "100"}])

    {:ok, _} =
      Knowledge.append_note(Actor.owner_ui(), %{
        security_id: researched.id,
        author: "operator",
        kind: "evidence",
        body: "The order book held up.",
        source_quality: "primary",
        as_of: ~D[2026-01-10]
      })

    view = open(conn, "/securities")

    open_row_menu(view, researched)

    assert attribute(view, "#row-menu-#{researched.id} [phx-value-action=delete]", "data-confirm") ==
             "Delete this security? Bookings, quotes, events, research entries, predictions and policy rules block the deletion. Removed with it: its classifications, position targets, bucket assignments and former ISINs, each recorded in the journal, and its logo."

    pick_row_action(view, researched, "delete")

    assert texts(view, "#{@dialog} .modal-body p", sep: "") == [
             "“Nordwind Industrie AG” still has 2 bookings and 1 research entry.",
             "Research entries are never removed, and no merge carries them. Retiring hides the security from the active list; everything is kept."
           ]

    assert has_element?(view, "#{@dialog} .modal-body bdi", "Nordwind Industrie AG")
    assert texts(view, "#{@dialog} .modal-footer button") == ["Cancel", "Retire instead"]

    view |> element("#{@dialog} .modal-footer button", "Cancel") |> render_click()
    refute has_element?(view, @dialog)

    row_action(view, duplicate, "delete")

    assert texts(view, "#{@dialog} .modal-body p", sep: "") == [
             "“Meridian Global Equity ETF” still has 1 booking and 2 quotes.",
             "If it is a duplicate, “Merge into…” moves its bookings, quotes and events into the other security. Retiring hides it from the active list; everything is kept."
           ]

    assert texts(view, "#{@dialog} .modal-footer button") ==
             ["Cancel", "Merge into…", "Retire instead"]

    for security <- [researched, duplicate] do
      assert %{is_retired: false} = Catalog.get_security(security.id), security.name
    end

    view |> element("#{@dialog} .modal-footer button", "Retire instead") |> render_click()
    refute has_element?(view, @dialog)
    assert Catalog.get_security(duplicate.id).is_retired
  end

  # User story (#918; #1365 line 1 and board 02 part 3 ① for predictions):
  # As the operator deleting a security on a German page,
  # I want the confirmation in German, with the same list,
  # so that I read what blocks and what goes before I confirm.
  test "the confirmation reads in German" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    menu =
      render_component(&RowContextMenu.menu/1,
        security: %Security{id: 7, name: "Nordwind Industrie AG"}
      )

    assert attribute(menu, "[phx-value-action=delete]", "data-confirm") ==
             "Dieses Wertpapier löschen? Buchungen, Kurse, Termine, Research-Einträge, Prognosen und eigene Regeln blockieren das Löschen. Mit entfernt werden seine Klassifizierungen, Positionsziele, Bucket-Zuordnungen und früheren ISINs, jeweils im Journal festgehalten, und das Logo."
  end

  # User story (#918, pick H8.2 = A; ADR-0055 §2 for predictions):
  # As the operator whose delete is refused,
  # I want "Cannot delete" to give the reason that fits what holds the
  # security, in my language,
  # so that it offers a merge where one helps and none where it would be
  # refused, and invents no number where the refusal carried none.
  #
  # Rendered with the refusal as the page passes it: rule versions alone,
  # and no count, reach the page only in a race.
  #
  # Acceptance criteria (a row each): the counts, whether a merge is
  # offered, and the two paragraphs in English and in German; the name
  # stands in <bdi>.
  test "Cannot delete gives the reason that fits what holds the security" do
    security = %Security{id: 7, name: "Nordwind Industrie AG"}

    rows = [
      {"what a merge carries",
       %{"transactions" => 1, "security_quotes" => 2, "security_events" => 1}, true,
       [
         "“Nordwind Industrie AG” still has 1 booking, 2 quotes and 1 event.",
         "If it is a duplicate, “Merge into…” moves its bookings, quotes and events into the other security. Retiring hides it from the active list; everything is kept."
       ],
       [
         "„Nordwind Industrie AG“ hat noch 1 Buchung, 2 Kurse und 1 Termin.",
         "Ist es ein Duplikat, führt „Zusammenführen in…“ seine Buchungen, Kurse und Termine in das andere Wertpapier. Stilllegen blendet es aus der aktiven Liste aus; alles bleibt erhalten."
       ]},
      {"research entries", %{"transactions" => 2, "security_notes" => 2}, false,
       [
         "“Nordwind Industrie AG” still has 2 bookings and 2 research entries.",
         "Research entries are never removed, and no merge carries them. Retiring hides the security from the active list; everything is kept."
       ],
       [
         "„Nordwind Industrie AG“ hat noch 2 Buchungen und 2 Research-Einträge.",
         "Research-Einträge werden nie entfernt und ziehen bei keiner Zusammenführung mit. Stilllegen blendet das Wertpapier aus der aktiven Liste aus; alles bleibt erhalten."
       ]},
      {"predictions", %{"transactions" => 1, "predictions" => 2}, false,
       [
         "“Nordwind Industrie AG” still has 1 booking and 2 predictions.",
         "A prediction is a permanent record, and no merge carries it. Retiring hides the security from the active list; everything is kept."
       ],
       [
         "„Nordwind Industrie AG“ hat noch 1 Buchung und 2 Prognosen.",
         "Eine Prognose ist ein dauerhafter Eintrag und zieht bei keiner Zusammenführung mit. Stilllegen blendet das Wertpapier aus der aktiven Liste aus; alles bleibt erhalten."
       ]},
      {"rule versions", %{"policy_rule_versions" => 2}, false,
       [
         "“Nordwind Industrie AG” still has 2 rule versions.",
         "A rule version keeps the security as part of its rule's history, and no merge carries it. Retiring hides the security from the active list; everything is kept."
       ],
       [
         "„Nordwind Industrie AG“ hat noch 2 Regelversionen.",
         "Eine Regelversion behält das Wertpapier als Teil der Geschichte ihrer Regel und zieht bei keiner Zusammenführung mit. Stilllegen blendet das Wertpapier aus der aktiven Liste aus; alles bleibt erhalten."
       ]},
      {"a refusal without a count", nil, false,
       [
         "“Nordwind Industrie AG” has bookings, quotes, events or research entries and cannot be deleted. Retiring hides the security from the active list; everything is kept."
       ],
       [
         "„Nordwind Industrie AG“ hat Buchungen, Kurse, Termine oder Research-Einträge und kann nicht gelöscht werden. Stilllegen blendet das Wertpapier aus der aktiven Liste aus; alles bleibt erhalten."
       ]}
    ]

    for {row, counts, merge?, english, german} <- rows,
        {locale, paragraphs} <- [{"en", english}, {"de", german}] do
      at = "#{row}, #{locale}"

      dialog =
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
          render_component(&RowContextMenu.delete_blocked_dialog/1,
            security: security,
            counts: counts,
            merge?: counts != nil and Delete.remedy(security, counts) == :merge
          )
        end)

      assert texts(dialog, ".modal-body p", sep: "") == paragraphs, at
      assert texts(dialog, ".modal-body bdi") == ["Nordwind Industrie AG"], at
      assert texts(dialog, "[data-role='delete-blocked-merge']") != [] == merge?, at
    end
  end
end
