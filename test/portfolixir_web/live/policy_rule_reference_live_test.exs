defmodule PortfolixirWeb.PolicyRuleReferenceLiveTest do
  # The rules that keep a security from being deleted, named in the dialog of
  # the Securities page and found on Risk behind their link. The refusal of a
  # classification, a category and a view is delete_preview_dialog_live_test,
  # a rule's line in both languages delete_preview_dialog_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, policy_rule!: 4, view!: 2]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, text: 3]

  alias Portfolixir.Catalog

  # User story (ADR-0049 §8, board 06-rule-reference-409; #871, pick G6-A,
  # board ux-design-2026-09-24/06-view-rule-reach):
  # As the operator deleting a security from the catalog,
  # I want the refusal to name the rule that reads it and to take me to it,
  # so that the dialog does not claim a booking or a quote that is not there.
  #
  # Acceptance criteria:
  # - The dialog names the rule with its status and the view it applies in,
  #   says that a rule that has been in force keeps its subject, and offers
  #   "Retire instead". The security is not deleted.
  # - The rule's name, a plain link, opens Risk in that view, where the rule is.
  test "a security a rule reads is kept, and its rule is a link to Risk", %{conn: conn} do
    world = base_world(name: "Refs")
    security = create_security!(name: "Nordic Timber Holdings AB", ticker: "NTH")
    speculative = view!("Spekulativ", :all)

    cap = %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard"
    }

    policy_rule!(world, "Einzeltitel höchstens 10 %", cap, view_id: speculative.id)

    {:ok, view, _html} = live(conn, "/securities")
    render_hook(view, "row_action", %{"action" => "delete", "id" => "#{security.id}"})

    assert text(view, "#delete-blocked-dialog .modal-body", sep: "") ==
             "Nordic Timber Holdings AB is read by policy rules: " <>
               "“Einzeltitel höchstens 10 %” (in force, view “#{speculative.name}”) " <>
               "A rule that has been in force keeps its subject as part of its history. " <>
               "Retiring the security hides it from the active list and keeps both."

    assert has_element?(view, "#delete-blocked-dialog button", "Retire instead")
    assert Catalog.get_security(security.id)

    link = "#delete-blocked-dialog li a"
    assert text(view, link) == "Einzeltitel höchstens 10 %"
    assert attribute(view, link, "href") == "/risk?view=#{speculative.id}"

    risk = open(conn, attribute(view, link, "href"))
    assert has_element?(risk, "#policy-findings", "Einzeltitel höchstens 10 %")
  end
end
