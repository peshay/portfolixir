defmodule PortfolixirWeb.Browser.SharedComponentsTest do
  # The components every page shares, as a browser draws them: a dialog's
  # footer, a status region that waits for its sentence, a control that reads
  # as a link, the question before a delete. LiveViewTest applies no CSS and
  # runs no client script, so the file boots the endpoint once and opens each
  # page once in Chromium through `shared_components.js` with Playwright;
  # each case is one question and reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      policy_rule!: 4,
      put_quote!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias PortfolixirWeb.PreferenceCookieHelpers

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("shared_components.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)
    %{found: run!(@script, %{base_url: serve!(), locale: locale(), ids: world!()})}
  end

  # User story (#1138; the closing act of Sprint 15, F27 and F29; boards
  # 07-closing-act-repairs and 08-shared-copy):
  # As the operator closing a dialog,
  # I want its last button inside the dialog's padding and every label on one
  # line,
  # so that no button and no focus ring is cut by the dialog's edge.
  #
  # Acceptance criteria:
  # - A footer of the dialog's own (what cannot be deleted, a logo, a rule)
  #   stands 18 px inside its right and lower edge, a band 18 and 12 px.
  # - Up to 480 px "Retire rule" takes a row of its own at the start, the
  #   other two share the next; a new rule, which has nothing to retire,
  #   keeps one row.
  test "a dialog's buttons stand inside its padding", %{found: found} do
    assert found["footers"] == []
    assert found["rows"]["footers"] == 12
  end

  # User story (#1119, #1160; boards 08-shared-copy and 07-floor):
  # As the operator before any action, reading or listening,
  # I want the place of an answer to take no room and to be known to my
  # screen reader,
  # so that the page looks as it does until an answer comes, and I hear the
  # first one.
  #
  # Acceptance criteria:
  # - An empty region is in the accessibility tree under its role, and
  #   nothing on the page stands elsewhere when it is taken out: the results
  #   of the accounts, the securities, the rules, the snapshots and a
  #   classification, both notes of either merge, a booking's and a
  #   category's delete, what the total and a category's result leave out,
  #   the period menu's answer.
  # - A result that came keeps 8 px above and below.
  test "an empty region takes no room and is announced", %{found: found} do
    assert found["empty"] == []
    assert found["rows"]["empty"] == 16
  end

  # User story (#871, #872; the closing act of Sprint 15, F26; boards
  # 06-view-rule-reach and 07-rule-name-affordance):
  # As the operator on a phone, where nothing hovers,
  # I want a control in a line of text to look like the link it is,
  # so that I find the way into a rule from its name and from a refusal.
  #
  # Acceptance criteria:
  # - A rule's name is bold, in the accent, underlined, as high as its line
  #   and without a button's ground, border, corners and shadow.
  # - A rule named in a refusal has the refusal's own colour and is
  #   underlined 2 px under its words.
  # - An open column picker's button has an accent border and bold accent
  #   words.
  test "a control in a text reads as a link", %{found: found} do
    assert found["links"] == []
    assert found["rows"]["links"] == 5
  end

  # User story (#765):
  # As the operator who pressed a delete by mistake,
  # I want "No" to stop it,
  # so that the question is a question and not a decoration.
  #
  # Acceptance criteria (the classification's "Unassign", whose click a hook
  # of the page handles):
  # - It asks once. Answered no, the security stays in its category; answered
  #   yes, it leaves.
  test "a question answered no changes nothing", %{found: found} do
    assert found["asks"] == []
    assert found["rows"]["asks"] == 2
  end

  # An account with bookings and one to merge it with; two securities that can
  # be merged and one a rule reads; a category of its own that a rule reads;
  # a dashboard whose total leaves nothing out.
  defp world! do
    today = Date.utc_today()
    yesterday = Date.add(today, -1)

    world =
      base_world(name: "Harbour", cash_name: "Harbour Cash", depot_name: "Harbour Depot")

    add_depot(world.portfolio, cash_name: "Quay Cash", depot_name: "Quay Depot")

    [ruled, held, twin] =
      for name <- ["Quintessa Harbour Works AG", "Larkspur Rail AG", "Larkspur Rail Holding AG"] do
        security = create_security!(name: name, ticker: nil)
        put_quote!(security, today, "110")
        security
      end

    buy!(world, ruled, quantity: "10", price: "100", date: yesterday)
    buy!(world, held, quantity: "5", price: "100", date: yesterday)

    tree = tree!("Regions")
    category = category!(tree, "Harbour towns")
    assign!(ruled, category)

    cap = %{measure: "weight", kind: "cap", threshold: "90", severity: "warn"}

    for {name, subject} <- [
          {"Quintessa at most 90 %", %{subject_type: "security", security_id: ruled.id}},
          {"Harbour towns at most 90 %",
           %{
             subject_type: "category",
             classification_id: tree.id,
             category_id: category.id
           }}
        ] do
      policy_rule!(world, name, Map.merge(cap, subject), today: yesterday)
    end

    %{
      cash: world.cash.id,
      depot: world.depot.id,
      ruled: ruled.id,
      held: held.id,
      twin: twin.id,
      tree: tree.id,
      category: category.id,
      board: dashboard!("Total", [item("total_value", "L", 1, 1)]).id
    }
  end

  defp locale do
    "portfolixir_locale"
    |> PreferenceCookieHelpers.cookie_pair("de")
    |> String.split("=", parts: 2)
    |> List.last()
  end
end
