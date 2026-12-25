defmodule PortfolixirWeb.ClassificationsPlanVersionsTest do
  # A plan's versions in the plan editor: duplicated, picked, renamed,
  # activated and deleted, also after another writer changed one meanwhile.
  # What an activation or a delete does to the stored versions is
  # test/portfolixir/portfolios/plan_versions_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, category!: 2, put_targets!: 2, put_targets!: 3, tree!: 1, view!: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, node!: 2, open: 2, text: 2, text: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Targets

  @owner Actor.owner_ui()

  setup do
    world = base_world()
    Map.merge(world, planned_tree!(world))
  end

  # A tree with one category and its plan "Plan", active, Equity at 80 %.
  defp planned_tree!(%{portfolio: portfolio} = world) do
    tree = tree!("Strategy")
    equity = category!(tree, "Equity")
    put_targets!(world, [{equity, "0.8"}])
    [plan] = Targets.list_plans(portfolio.id, classification_id: tree.id)
    %{tree: tree, equity: equity, plan: plan}
  end

  # The same tree with each kind of version: "Plan" archived, its copy "Plan
  # 2027" active, and that one's copy "Idea" a draft.
  defp three_versions!(world) do
    planned = planned_tree!(world)
    active = duplicate!(planned.plan, "Plan 2027")
    activate!(active)

    Map.merge(planned, %{
      archived: planned.plan,
      active: active,
      draft: duplicate!(active, "Idea")
    })
  end

  defp duplicate!(plan, name) do
    {:ok, copy} = Targets.duplicate_plan(@owner, plan.id, %{name: name})
    copy
  end

  defp activate!(plan), do: {:ok, _} = Targets.activate_plan(@owner, plan.id)

  # Another tab, the API or the agent.
  defp delete!(plan), do: {:ok, _} = Targets.delete_plan_version(Actor.api_token_rw(), plan.id)

  defp statuses(portfolio, tree) do
    portfolio.id
    |> Targets.list_plans(classification_id: tree.id)
    |> Map.new(&{&1.id, &1.status})
  end

  defp stored_weight(portfolio, plan) do
    [target] = Targets.list_targets(portfolio.id, plan: plan.id)
    Decimal.to_string(target.target_weight, :normal)
  end

  defp reader(conn, "de"), do: german(conn)
  defp reader(conn, "en"), do: conn

  defp open_tree(conn, tree), do: open(conn, "/classifications/#{tree.id}")

  defp pick(view, %{id: id}), do: pick(view, "#{id}")

  defp pick(view, value),
    do: view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => value})

  defp press(view, event), do: view |> element("button[phx-click='#{event}']") |> render_click()

  defp rename(view, name),
    do: view |> form("details.plan-rename form", %{"plan_name" => name}) |> render_submit()

  defp save_weight(view, category, percent) do
    view
    |> form("#soll-plan-form", %{"weights" => %{"#{category.id}" => percent}})
    |> render_submit()
  end

  # What the page's result says, as a note ("status") or as a problem
  # ("alert"), without the × that dismisses it.
  defp answer(view, region) do
    view
    |> text("#classifications-result-#{region} .data-note__body", sep: "")
    |> String.trim_trailing(" ×")
  end

  # User story (2026-07-16, ADR-0027):
  # As a portfolio maintainer about to restructure my allocation plan,
  # I want to duplicate the current plan into a named draft on the
  # classifications page, edit the draft while the active plan stays in
  # charge, and activate it when I commit to the new strategy,
  # so that the old and the new plan coexist and the switch is one click.
  #
  # Acceptance criteria:
  # - "Duplicate plan" stores a draft, and the editor switches to it.
  # - Saving weights on the draft leaves the active plan's targets untouched.
  # - "Activate this plan" makes the draft active and archives the plan that
  #   was; the editor follows it.
  test "a plan is duplicated into a draft, the draft edited and activated", %{conn: conn} = ctx do
    %{portfolio: portfolio, tree: tree, plan: plan} = ctx
    view = open_tree(conn, tree)

    press(view, "duplicate_soll_plan")

    assert [%{status: "active"}, %{status: "draft"} = draft] =
             Targets.list_plans(portfolio.id, classification_id: tree.id)

    assert has_element?(view, "select[name='soll_plan'] option[selected][value='#{draft.id}']")

    save_weight(view, ctx.equity, "50")
    assert stored_weight(portfolio, plan) == "0.8"
    assert stored_weight(portfolio, draft) == "0.5"

    press(view, "activate_soll_plan")
    assert statuses(portfolio, tree) == %{draft.id => "active", plan.id => "archived"}
    assert text(view, "#soll-plan-select option[selected]") == "Plan (copy) · active"
  end

  # Review finding: with the active plan deleted, a draft beside it could not
  # be reached any more; the editor falls back to the version that is left.
  test "a draft left without an active plan is shown and can be activated",
       %{conn: conn, portfolio: portfolio, tree: tree, plan: plan} do
    draft = duplicate!(plan, "Survivor")
    delete!(plan)

    view = open_tree(conn, tree)
    assert text(view, "[data-role='soll-plan-name']") == "Survivor"

    press(view, "activate_soll_plan")
    assert statuses(portfolio, tree) == %{draft.id => "active"}
  end

  # User story (#1226; the Sprint 21 design pass, board 06):
  # As the operator duplicating a plan version on a German screen,
  # I want the copy named "… (Kopie)",
  # so that the stored name reads in my language, not "… (copy)" for good.
  #
  # Acceptance criteria:
  # - The copy carries the plan's name and the suffix in the page's language.
  # - The name ends at 120 characters, which is all a plan's name holds.
  test "a duplicated plan is named in the reader's language", %{conn: conn} = world do
    long = String.duplicate("ä", 118)

    for {row, locale, name, copy} <- [
          {"in English", "en", "Core plan", "Core plan (copy)"},
          {"in German", "de", "Kernplan", "Kernplan (Kopie)"},
          {"a name of 118 characters", "en", long, long <> " ("}
        ] do
      %{tree: tree, plan: plan} = planned_tree!(world)
      {:ok, _} = Targets.rename_plan(@owner, plan.id, name)

      conn |> reader(locale) |> open_tree(tree) |> press("duplicate_soll_plan")

      plans = Targets.list_plans(world.portfolio.id, classification_id: tree.id)
      assert Enum.map(plans, &{&1.status, &1.name}) == [{"active", name}, {"draft", copy}], row
    end
  end

  # User story (UAT; #873; board ux-design-2026-09-24/08-classification-detail,
  # ②; DESIGN.md → Components → disclosure, #854):
  # As the operator who activated "Plan 2027 (copy)",
  # I want to rename a version in the editor,
  # so that its name says what it is.
  #
  # Acceptance criteria:
  # - "Rename" opens like every other disclosure of the app, by its chevron
  #   and not by the browser's triangle.
  # - The version's new name is stored, and the page says so.
  # - A blank name is refused in words and leaves the name as it was.
  test "a version is renamed, and a blank name is refused",
       %{conn: conn, portfolio: portfolio, tree: tree} do
    view = open_tree(conn, tree)
    assert "disclosure-summary" in classes(view, "details.plan-rename > summary")
    assert node!(view, "details.plan-rename > summary > svg.disclosure-chevron")

    for {name, region, answer} <- [
          {"Plan 2026", "status", "Plan renamed"},
          {"   ", "alert", "Could not rename the plan"}
        ] do
      rename(view, name)
      assert answer(view, region) == answer
      [plan] = Targets.list_plans(portfolio.id, classification_id: tree.id)
      assert plan.name == "Plan 2026", answer
    end
  end

  # User story (#1187, Sprint 21 γ6, board 06 ④):
  # As the operator picking an archived plan version in the plan editor,
  # I want the version to open read-only, with its two remedies inside the
  # note that says why,
  # so that I cannot save targets into a version that steers nothing, and the
  # screen follows the rule the API already keeps (ADR-0027 §3, note of
  # 2026-10-08; UX-DR17 with the remedy inside the note, H6.1).
  #
  # Acceptance criteria:
  # - A `note` data note (`data-role="soll-archived-note"`) says the version
  #   steers nothing and is read-only, and carries two link-buttons,
  #   "Activate" and "Duplicate as draft", firing the existing events.
  # - The version bar keeps the picker and "Rename"; "Duplicate plan",
  #   "Activate this plan" and the version hint leave it.
  # - Every weight input is `disabled`; "Save plan" and "Copy from another
  #   view…" are not rendered; "Delete plan" stays.
  # - A draft keeps its bar, its hint and its editable weights.
  # - A picked value that is no version's id changes nothing.
  test "an archived version opens read-only with its remedies in the note",
       %{conn: conn} = world do
    %{tree: tree, archived: archived, draft: draft} = three_versions!(world)
    note = "[data-role=soll-archived-note]"
    view = open_tree(conn, tree)

    pick(view, archived)
    pick(view, "abc")

    assert "data-note--note" in classes(view, note)

    assert text(view, note <> " .data-note__body") ==
             "Archived — this version steers nothing and is read-only; the Wealth page " <>
               "follows the active plan. To change it, activate it or duplicate it as a draft. " <>
               "Activate · Duplicate as draft"

    for {event, words} <- [
          {"activate_soll_plan", "Activate"},
          {"duplicate_soll_plan", "Duplicate as draft"}
        ] do
      assert has_element?(view, "#{note} button.link-button[phx-click=#{event}]", words), event
      # The version's action stands in the note and no more in the bar.
      refute has_element?(view, ".soll-plan-versions button[phx-click=#{event}]"), event
    end

    assert has_element?(view, ".soll-plan-versions #soll-plan-select")
    assert has_element?(view, ".soll-plan-versions details.plan-rename")
    refute has_element?(view, "[data-role=soll-version-hint]")

    # Read-only: no enabled input in the plan form, no save, no copy-in.
    assert has_element?(view, "#soll-plan-form input[type=number]")
    refute has_element?(view, "#soll-plan-form input[type=number]:not([disabled])")
    refute has_element?(view, "#soll-plan-form button[type=submit]")
    refute has_element?(view, "#soll-copy-form")
    assert has_element?(view, "#soll-plan-form button[phx-click=delete_soll_plan]", "Delete plan")

    # The remedy duplicates the archived version into a draft and opens it.
    press(view, "duplicate_soll_plan")
    refute has_element?(view, note)
    assert has_element?(view, "#soll-plan-form button[type=submit]", "Save plan")

    # A draft keeps the bar's actions, its hint and editable weights.
    pick(view, draft)
    refute has_element?(view, note)
    assert has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]")
    assert text(view, "[data-role=soll-version-hint]") =~ ~r/^Draft — /
    assert has_element?(view, "#soll-plan-form input[type=number]:not([disabled])")
  end

  # User story (#1187, Sprint 21 γ6, board 06 ④, the refusal frame):
  # As the operator saving a plan version that another tab archived after I
  # loaded it,
  # I want the save refused by the same rule the API keeps, in the page's
  # result slot, and the editor reloaded as archived,
  # so that nothing lands in a version that steers nothing and I see why.
  #
  # Acceptance criteria:
  # - The stored targets are unchanged.
  # - The page's alert region says so with the name in <bdi>, brought into
  #   view and focused as every plan refusal is (#945).
  # - The editor reloads as archived: the note is shown, the save is gone.
  test "a save into a version archived meanwhile is refused and the editor reloads",
       %{conn: conn, portfolio: portfolio, tree: tree, equity: equity, plan: plan} do
    view = open_tree(conn, tree)
    plan |> duplicate!("Successor") |> activate!()

    save_weight(view, equity, "50")

    assert answer(view, "alert") ==
             "Not saved: “Plan” is archived and steers nothing. " <>
               "Activate it or duplicate it as a draft, then edit."

    assert text(view, "#classifications-result-alert bdi") == "Plan"
    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
    assert stored_weight(portfolio, plan) == "0.8"
    assert has_element?(view, "[data-role=soll-archived-note]")
    refute has_element?(view, "#soll-plan-form button[type=submit]")
  end

  # User story (S37 closing act, W; the save path W1 rewrote):
  # As the operator saving a plan version that another writer (a second
  # tab, the agent) deleted after I loaded it,
  # I want the page to say that the version is gone and show what is there,
  # so that I am not left on a dead form that answers "Not found" to every
  # further save.
  #
  # Acceptance criteria:
  # - The save writes nothing and creates no plan.
  # - The page's alert region says so, brought into view and focused as every
  #   plan refusal is (#945), in the page's language.
  # - The editor reloads on what is stored: the empty state where the
  #   deleted version was the only one, the active plan where a draft went.
  test "a save into the only version, deleted meanwhile, leaves the empty state",
       %{conn: conn, portfolio: portfolio, tree: tree, equity: equity, plan: plan} do
    view = open_tree(conn, tree)
    delete!(plan)

    save_weight(view, equity, "70")

    assert answer(view, "alert") == "Not saved: this plan version was deleted in the meantime."
    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
    assert statuses(portfolio, tree) == %{}
    assert has_element?(view, "[data-role='soll-empty']")
    refute has_element?(view, "#soll-plan-form")
  end

  test "a save into a draft deleted meanwhile gives way to the active plan, in German",
       %{conn: conn, portfolio: portfolio, tree: tree, equity: equity, plan: plan} do
    draft = duplicate!(plan, "Idea")
    view = conn |> german() |> open_tree(tree)
    pick(view, draft)
    delete!(draft)

    save_weight(view, equity, "70")

    assert answer(view, "alert") ==
             "Nicht gespeichert: Diese Planversion wurde inzwischen gelöscht."

    # The active plan is shown, with its stored weight, and takes a save.
    assert attribute(view, "#soll-weight-#{equity.id}", "value") == "80"
    save_weight(view, equity, "70")
    assert stored_weight(portfolio, plan) == "0.7"
  end

  # User story (S37 L2, #1533; R-029 of the architecture review of
  # 2026-11-24; ADR-0027, note of 2026-12-05):
  # As the operator clicking "Delete plan" on a version that another writer
  # (a second tab, the agent) gave another status after I loaded it,
  # I want the click to name the version on my screen and to be refused
  # when that version is no longer what the screen showed,
  # so that a plan I never saw is never deleted, and "Plan deleted" is said
  # only of the plan I was looking at.
  #
  # Acceptance criteria:
  # - Another writer activates a copy of the active plan. The click deletes
  #   nothing, whether the active plan was on the screen, archived by that, or
  #   the copy, a draft until then: both keep their targets.
  # - The page answers in its alert region, as the save does, the name in
  #   <bdi>, brought into view and focused, in the page's language, and the
  #   editor reloads on that version as it is now.
  # - A second click deletes the version as it now shows, and no other.
  test "Delete plan is refused when the version changed its status meanwhile",
       %{conn: conn, portfolio: portfolio} = world do
    archived = "was archived in the meantime and steers nothing"
    activated = "was activated in the meantime and steers this view"
    again = "It is shown as it is now; delete it again if it should go."
    noch = "Der Plan wird im jetzigen Stand gezeigt; erneut löschen, wenn er weg soll."

    for {shown, locale, refusal, now, weight} <- [
          {"Plan", "en", "Not deleted: “Plan” #{archived}. #{again}", "Plan · archived", "80"},
          {"Plan", "de",
           "Nicht gelöscht: „Plan“ wurde inzwischen archiviert und steuert nichts. #{noch}",
           "Plan · archiviert", "80"},
          {"Next", "en", "Not deleted: “Next” #{activated}. #{again}", "Next · active", "70"},
          {"Next", "de",
           "Nicht gelöscht: „Next“ wurde inzwischen aktiviert und steuert diese Ansicht. #{noch}",
           "Next · aktiv", "70"}
        ] do
      %{tree: tree, equity: equity, plan: plan} = planned_tree!(world)
      copy = duplicate!(plan, "Next")
      put_targets!(world, [{equity, "0.7"}], plan: copy.id)

      view = conn |> reader(locale) |> open_tree(tree)
      if shown == "Next", do: pick(view, copy)
      activate!(copy)

      press(view, "delete_soll_plan")

      assert answer(view, "alert") == refusal
      assert text(view, "#classifications-result-alert bdi") == shown
      assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
      assert statuses(portfolio, tree) == %{plan.id => "archived", copy.id => "active"}, now
      assert {stored_weight(portfolio, plan), stored_weight(portfolio, copy)} == {"0.8", "0.7"}

      # The editor reloads on the version it showed, as it is now.
      assert text(view, "#soll-plan-select option[selected]") == now
      assert attribute(view, "#soll-weight-#{equity.id}", "value") == weight, now
      refute has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]"), now

      # What is left is the version that was not on the screen.
      press(view, "delete_soll_plan")
      left = if shown == "Plan", do: %{copy.id => "active"}, else: %{plan.id => "archived"}
      assert statuses(portfolio, tree) == left, now
    end
  end

  # Review finding: "Delete plan" on a version another tab had deleted ended
  # the page. The version is gone either way, so the answer is the delete's own.
  test "Delete plan on a version that is gone answers as if it had deleted it",
       %{conn: conn} = world do
    for {shown, answer, left} <- [
          {:draft, "Draft deleted", "#soll-plan-form"},
          {:plan, "Plan deleted", "button[phx-click='create_soll_plan']"}
        ] do
      %{tree: tree, plan: plan} = planned_tree!(world)
      gone = if shown == :draft, do: duplicate!(plan, "Gone"), else: plan

      view = open_tree(conn, tree)
      if shown == :draft, do: pick(view, gone)
      delete!(gone)

      press(view, "delete_soll_plan")
      assert answer(view, "status") == answer
      assert has_element?(view, left), answer
    end
  end

  # A copy prefilled over a view without a plan stores nothing, so the
  # click has no version to name: it deletes nothing and claims nothing.
  test "Delete plan on an unsaved copy drops the copy and claims nothing",
       %{conn: conn, portfolio: portfolio, tree: tree, equity: equity, plan: plan} do
    view = open(conn, "/classifications/#{tree.id}?view=#{view!("Stocks", :all).id}")

    view |> element("#soll-copy-form-empty") |> render_change(%{"copy_from" => "total"})
    assert attribute(view, "#soll-weight-#{equity.id}", "value") == "80"

    press(view, "delete_soll_plan")

    refute has_element?(view, "#classifications-result .data-note")
    assert has_element?(view, "button[phx-click='create_soll_plan']")
    assert statuses(portfolio, tree) == %{plan.id => "active"}
  end

  # User story (S37 closing act, L; ADR-0027, note of 2026-12-05: "Delete
  # plan" removes the version the screen names):
  # As the operator deleting a draft or an archived version,
  # I want the confirm to name that version and say what keeps steering, and
  # the answer to name what went,
  # so that I am not told the view's plan goes and Wealth falls back to
  # actual-only when the active plan stays.
  #
  # Acceptance criteria:
  # - On a draft and on an archived version beside an active plan the
  #   confirm names the version by status and name and says the active
  #   plan keeps steering; it does not speak of "this view's plan".
  # - Without an active plan for the view it says that the version steers
  #   nothing and the view has no active plan.
  # - On the active version it speaks of this view's plan. With a cash target
  #   stored it reads otherwise: classifications_view_cash_test.
  # - The answer names the draft, the archived version or the plan.
  # - All of it in German on a German page.
  test "the confirm of Delete plan names the version and what keeps steering",
       %{conn: conn} = world do
    for {locale, beside_an_active_plan, without_one} <- [
          {"en",
           %{
             active: "Delete this view's plan? The Wealth page falls back to actual-only for it.",
             draft: "Delete the draft “Idea”? The active plan keeps steering.",
             archived: "Delete the archived version “Plan”? The active plan keeps steering."
           },
           %{
             draft: "Delete the draft “Idea”? It steers nothing; this view has no active plan.",
             archived:
               "Delete the archived version “Plan”? It steers nothing; this view has no active plan."
           }},
          {"de",
           %{
             active: "Plan dieser Ansicht löschen? Die Vermögensseite zeigt dann nur noch IST.",
             draft: "Entwurf „Idea“ löschen? Der aktive Plan steuert weiter.",
             archived: "Archivierte Version „Plan“ löschen? Der aktive Plan steuert weiter."
           },
           %{
             draft:
               "Entwurf „Idea“ löschen? Er steuert nichts; diese Ansicht hat keinen aktiven Plan.",
             archived:
               "Archivierte Version „Plan“ löschen? Sie steuert nichts; diese Ansicht hat keinen aktiven Plan."
           }}
        ] do
      %{tree: tree, active: active} = versions = three_versions!(world)
      view = conn |> reader(locale) |> open_tree(tree)

      confirms = fn expected ->
        Map.new(expected, fn {version, _sentence} ->
          pick(view, versions[version])
          {version, attribute(view, "button[phx-click='delete_soll_plan']", "data-confirm")}
        end)
      end

      assert confirms.(beside_an_active_plan) == beside_an_active_plan
      delete!(active)
      assert confirms.(without_one) == without_one
    end
  end

  test "the answer of Delete plan names what went", %{conn: conn} = world do
    for {locale, answers} <- [
          {"en",
           draft: "Draft deleted", archived: "Archived version deleted", active: "Plan deleted"},
          {"de",
           draft: "Entwurf gelöscht",
           archived: "Archivierte Version gelöscht",
           active: "Plan gelöscht"}
        ] do
      %{tree: tree} = versions = three_versions!(world)
      view = conn |> reader(locale) |> open_tree(tree)

      for {version, answer} <- answers do
        # The active plan is the last one left, on the screen without a pick.
        if version != :active, do: pick(view, versions[version])
        press(view, "delete_soll_plan")
        assert answer(view, "status") == answer
      end
    end
  end
end
