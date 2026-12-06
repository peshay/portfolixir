defmodule PortfolixirWeb.ClassificationsPlanVersionsTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets

  # User story (Andi, 2026-07-16, ADR-0027):
  # As a portfolio maintainer about to restructure my allocation plan,
  # I want to duplicate the current plan into a named draft on the
  # classifications page, edit the draft while the active plan stays in
  # charge, and activate it when I commit to the new strategy,
  # so that the old and the new plan coexist and the switch is one click.
  #
  # Acceptance criteria:
  # - The SOLL editor offers "Duplicate plan"; the copy appears as a draft in
  #   a plan picker and the editor switches to it.
  # - Saving weights on the draft leaves the active plan's targets untouched.
  # - "Activate this plan" makes the draft active and archives the previous
  #   active plan; the editor follows the newly active plan.

  defp plan_world do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, equity} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Equity"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, classification.id, [
        %{category_id: equity.id, target_weight: Decimal.new("0.8")}
      ])

    Map.merge(world, %{classification: classification, equity: equity})
  end

  defp live_drained(conn, path) do
    {:ok, view, html} = live(conn, path)
    render_async(view)
    {:ok, view, html}
  end

  test "duplicates the active plan into a draft the editor then edits", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view |> element("button[phx-click='duplicate_soll_plan']") |> render_click()

    # A draft exists and the picker shows it selected.
    plans = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert [%{status: "active"}, %{status: "draft"} = draft] = plans
    assert has_element?(view, "select[name='soll_plan'] option[selected][value='#{draft.id}']")

    # Editing the draft leaves the active plan untouched.
    # The cash target stays with the active plan, so its input is disabled in
    # draft mode and only the category weights are submitted.
    view
    |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "50"}})
    |> render_submit()

    [active_target] =
      Targets.list_targets(portfolio.id, classification_id: classification.id)

    assert Decimal.equal?(active_target.target_weight, Decimal.new("0.8"))

    [draft_target] = Targets.list_targets(portfolio.id, plan: draft.id)
    assert Decimal.equal?(draft_target.target_weight, Decimal.new("0.5"))
  end

  test "activates a draft, archiving the previously active plan", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Plan 2027"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Switch the editor to the draft, then activate it.
    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{draft.id}"})

    view |> element("button[phx-click='activate_soll_plan']") |> render_click()

    plans = Targets.list_plans(portfolio.id, classification_id: classification.id)
    statuses = Map.new(plans, &{&1.id, &1.status})
    assert statuses[draft.id] == "active"
    assert statuses[active.id] == "archived"
  end

  # Review finding: after deleting the active plan while a draft survives, the
  # lone draft used to be unreachable (picker hidden, editor in empty state).
  # The editor now falls back to the first remaining version.
  test "a lone surviving draft stays reachable and activatable", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Survivor"})
    {:ok, _} = Targets.delete_plan_version(Actor.owner_ui(), active.id)

    {:ok, view, html} = live_drained(conn, "/classifications/#{classification.id}")

    # The draft is selected (name visible), editable and activatable.
    assert html =~ "Survivor"
    assert has_element?(view, "button[phx-click='activate_soll_plan']")

    view |> element("button[phx-click='activate_soll_plan']") |> render_click()

    [survivor] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert survivor.id == draft.id
    assert survivor.status == "active"
  end

  # Review finding: deleting a draft that vanished in another tab crashed the
  # LiveView through a {:ok, _} match on {:error, :not_found}.
  test "deleting an already-deleted draft does not crash", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Gone"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{draft.id}"})

    # The draft vanishes out-of-band (other tab / API / MCP).
    {:ok, _} = Targets.delete_plan_version(Actor.owner_ui(), draft.id)

    html = view |> element("button[phx-click='delete_soll_plan']") |> render_click()
    assert html =~ "Draft deleted"
  end

  # Steve UAT finding: the Σ check must not call a complete plan broken while
  # a draft is selected — the Σ counts the view's cash target. Since S37 L1
  # the cash target has its own row in the section's head, the view's: it is
  # no field of a version, so a draft neither locks it nor needs the hint
  # "Follows the active plan until this version is activated".
  test "a draft shows and counts the view's cash target", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    :ok = Targets.set_cash_target(Actor.owner_ui(), portfolio.id, Decimal.new("0.2"))

    [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Draft"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{draft.id}"})

    html = render(view)
    assert html =~ ~s(id="soll-cash-target")
    assert html =~ ~s(value="20")
    refute has_element?(view, "#soll-cash-target[disabled]")
    refute has_element?(view, "[data-role=soll-cash-lock-hint]")
    assert has_element?(view, "[data-role=soll-cash-read] td", "20%")
    # Σ counts weights (80) + active cash (20) = 100.
    assert view |> element("[data-role=soll-sum]") |> render() =~ "100"
  end

  # Steve UAT finding: plans need renaming in the UI (drop the "(Entwurf)"
  # suffix after activation, fix "(copy)" names).
  test "renames the selected plan from the version row", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> form("details.plan-rename form", %{"plan_name" => "Plan 2026"})
    |> render_submit()

    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert plan.name == "Plan 2026"
    assert render(view) =~ "Plan renamed"
  end

  # User story (#873; board ux-design-2026-09-24/08-classification-detail, ②;
  # DESIGN.md → Components → disclosure, #854):
  # As the operator editing a plan,
  # I want "Rename" to open like every other disclosure of the app,
  # so that the browser's triangle does not sit beside the chevron the rest
  # of the editor uses.
  #
  # Acceptance criteria:
  # - The rename summary is a `.disclosure-summary` carrying the chevron, the
  #   one marker #854 set for every disclosure; no bare `<summary>` is left.
  test "the rename disclosure carries the one marker, the chevron", %{conn: conn} do
    %{classification: classification} = plan_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    assert has_element?(
             view,
             "details.plan-rename > summary.disclosure-summary svg.disclosure-chevron"
           )

    refute render(view) =~ ~r/<details class="plan-rename">\s*<summary>/
  end

  test "an archived version gets its own banner and garbage picker input is ignored",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), original.id, %{name: "Successor"})
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft.id)

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Select the now-archived original: the banner says archived, not draft.
    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{original.id}"})

    # #1187: the archived banner is the read-only note, not the draft hint.
    hint = view |> element("[data-role=soll-archived-note]") |> render()
    assert hint =~ "Archived"
    refute hint =~ "Draft"
    refute has_element?(view, "[data-role=soll-version-hint]")

    # A crafted non-integer picker payload changes nothing and does not crash.
    html = view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "abc"})
    assert html =~ "Archived"
  end

  test "a blank rename fails with feedback instead of silently succeeding", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> form("details.plan-rename form", %{"plan_name" => "   "})
    |> render_submit()

    assert render(view) =~ "Could not rename the plan"
    [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    assert plan.name == "Plan"
  end

  # User story (#1187, Sprint 21 γ6, board 06 ④):
  # As the operator picking an archived plan version in the SOLL editor,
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
  test "an archived version opens read-only with its remedies in the note", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, successor} = Targets.duplicate_plan(Actor.owner_ui(), original.id, %{name: "Successor"})
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), successor.id)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), successor.id, %{name: "Next"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{original.id}"})

    note = view |> element("[data-role=soll-archived-note]") |> render()

    assert note =~ "data-note--note"

    assert note =~
             "Archived — this version steers nothing and is read-only; the Wealth page " <>
               "follows the active plan. To change it, activate it or duplicate it as a draft."

    assert has_element?(
             view,
             "[data-role=soll-archived-note] button.link-button[phx-click=activate_soll_plan]",
             "Activate"
           )

    assert has_element?(
             view,
             "[data-role=soll-archived-note] button.link-button[phx-click=duplicate_soll_plan]",
             "Duplicate as draft"
           )

    # The bar keeps the picker and Rename; the two version actions moved.
    assert has_element?(view, ".soll-plan-versions #soll-plan-select")
    assert has_element?(view, ".soll-plan-versions details.plan-rename")
    refute has_element?(view, ".soll-plan-versions button[phx-click=duplicate_soll_plan]")
    refute has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]")
    refute has_element?(view, "[data-role=soll-version-hint]")

    # Read-only: no enabled input in the plan form, no save, no copy-in.
    assert has_element?(view, "#soll-plan-form input[type=number]")
    refute has_element?(view, "#soll-plan-form input[type=number]:not([disabled])")
    refute has_element?(view, "#soll-plan-form button[type=submit]")
    refute has_element?(view, "#soll-copy-form")
    assert has_element?(view, "#soll-plan-form button[phx-click=delete_soll_plan]", "Delete plan")

    # The remedy duplicates the archived version into a draft and opens it.
    view
    |> element("[data-role=soll-archived-note] button[phx-click=duplicate_soll_plan]")
    |> render_click()

    refute has_element?(view, "[data-role=soll-archived-note]")
    assert has_element?(view, "#soll-plan-form button[type=submit]", "Save plan")

    # A draft keeps the bar's actions, its hint and editable weights.
    view
    |> element("form.soll-plan-picker")
    |> render_change(%{"soll_plan" => "#{draft.id}"})

    refute has_element?(view, "[data-role=soll-archived-note]")
    assert has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]")
    assert has_element?(view, "[data-role=soll-version-hint]", "Draft")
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
  # - The context refuses the write (`{:error, :plan_archived}`): the stored
  #   targets are unchanged.
  # - The page's alert region says "Not saved: “Plan” is archived and steers
  #   nothing. Activate it or duplicate it as a draft, then edit.", the name
  #   in <bdi>, brought into view and focused as every plan refusal is (#945).
  # - The editor reloads as archived: the note is shown, the save is gone.
  test "a save into a version archived meanwhile is refused and the editor reloads",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Another tab activates a successor, which archives the loaded plan.
    {:ok, successor} = Targets.duplicate_plan(Actor.owner_ui(), original.id, %{name: "Successor"})
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), successor.id)

    view
    |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "50"}})
    |> render_submit()

    assert has_element?(
             view,
             "#classifications-result-alert",
             "Not saved: “Plan” is archived and steers nothing. " <>
               "Activate it or duplicate it as a draft, then edit."
           )

    assert view |> element("#classifications-result-alert") |> render() =~ "<bdi>Plan</bdi>"
    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})

    [kept] = Targets.list_targets(portfolio.id, plan: original.id)
    assert Decimal.equal?(kept.target_weight, Decimal.new("0.8"))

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
  # - The page's alert region says "Not saved: this plan version was
  #   deleted in the meantime.", brought into view and focused as every
  #   plan refusal is (#945).
  # - The editor reloads on what is stored: the empty state where the
  #   deleted version was the only one, the active plan where a draft went.
  # - The refusal reads in German on a German page.
  describe "a save into a version deleted meanwhile (S37 closing act)" do
    test "says so and shows the empty state", %{conn: conn} do
      %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()

      [plan] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
      {:ok, _} = Targets.delete_plan_version(Actor.api_token_rw(), plan.id)

      view
      |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "70"}})
      |> render_submit()

      assert has_element?(
               view,
               "#classifications-result-alert",
               "Not saved: this plan version was deleted in the meantime."
             )

      assert_push_event(view, "focus-into-view", %{id: "classifications-result"})

      assert Targets.list_plans(portfolio.id, classification_id: classification.id) == []
      assert has_element?(view, "[data-role='soll-empty']")
      refute has_element?(view, "#soll-plan-form")
    end

    test "a deleted draft gives way to the active plan, in German", %{conn: conn} do
      %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()

      [active] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), active.id, %{name: "Idea"})

      {:ok, view, _html} =
        conn
        |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
          "portfolixir_locale",
          "de"
        )
        |> live_drained("/classifications/#{classification.id}")

      view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "#{draft.id}"})
      {:ok, _} = Targets.delete_plan_version(Actor.api_token_rw(), draft.id)

      view
      |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "70"}})
      |> render_submit()

      assert has_element?(
               view,
               "#classifications-result-alert",
               "Nicht gespeichert: Diese Planversion wurde inzwischen gelöscht."
             )

      # The active plan is shown, with its stored weight, and takes a save.
      assert has_element?(view, "#soll-weight-#{equity.id}[value='80']")

      view
      |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "70"}})
      |> render_submit()

      [kept] = Targets.list_targets(portfolio.id, plan: active.id)
      assert Decimal.equal?(kept.target_weight, Decimal.new("0.7"))
    end
  end

  # User story (S37 L2, #1533; R-029 of the architecture review of
  # 2026-11-24, its run with the assertions turned round; ADR-0027, note of
  # 2026-12-05):
  # As the operator clicking "Delete plan" on a version that another writer
  # (a second tab, the agent) gave another status after I loaded it,
  # I want the click to name the version on my screen and to be refused
  # when that version is no longer what the screen showed,
  # so that a plan I never saw is never deleted, and "Plan deleted" is said
  # only of the plan I was looking at.
  #
  # Acceptance criteria:
  # - The editor shows the active plan; another writer activates a
  #   successor. The click deletes nothing: the successor keeps steering
  #   with its targets, the version on screen is kept, now archived.
  # - The page answers in its alert region, as the save does: "Not deleted:
  #   “Plan” was archived in the meantime…", the name in <bdi>, brought into
  #   view and focused, and the editor reloads on that version, read-only.
  # - A second click, on the version as it now shows, deletes that version
  #   and no other, and answers "Archived version deleted" (S37 closing
  #   act: the answer follows the status).
  # - A draft that was activated in the meantime is not deleted either: the
  #   answer says it steers the view now, and the editor shows it as active.
  # - An active plan that is simply gone still answers "Plan deleted".
  # - The refusal reads in German on a German page.
  test "Delete plan refuses when a successor was activated meanwhile", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()
    owner = Actor.owner_ui()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")

    # Another writer duplicates the plan, edits the copy and activates it.
    {:ok, successor} = Targets.duplicate_plan(owner, original.id, %{name: "Successor"})

    {:ok, _} =
      Targets.set_targets(
        owner,
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: Decimal.new("0.7")}],
        plan: successor.id
      )

    {:ok, _} = Targets.activate_plan(owner, successor.id)

    view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    # Nothing is deleted: the plan that steers was never on the screen.
    assert [
             %{id: successor_id, status: "active"},
             %{id: original_id, status: "archived"}
           ] =
             portfolio.id
             |> Targets.list_plans(classification_id: classification.id)
             |> Enum.sort_by(& &1.status)

    assert {successor_id, original_id} == {successor.id, original.id}

    [steering] = Targets.list_targets(portfolio.id, plan: successor.id)
    assert Decimal.equal?(steering.target_weight, Decimal.new("0.7"))
    [kept] = Targets.list_targets(portfolio.id, plan: original.id)
    assert Decimal.equal?(kept.target_weight, Decimal.new("0.8"))

    assert has_element?(
             view,
             "#classifications-result-alert",
             "Not deleted: “Plan” was archived in the meantime and steers nothing. " <>
               "It is shown as it is now; delete it again if it should go."
           )

    assert view |> element("#classifications-result-alert") |> render() =~ "<bdi>Plan</bdi>"
    refute render(view) =~ "Plan deleted"
    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})

    # The editor reloads on the version it showed, as it is now.
    assert has_element?(view, "[data-role=soll-archived-note]")
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")

    # The second click names the same version, now with the status shown.
    html = view |> element("button[phx-click='delete_soll_plan']") |> render_click()
    assert html =~ "Archived version deleted"
    refute html =~ "Plan deleted"

    assert [%{id: ^successor_id, status: "active"}] =
             Targets.list_plans(portfolio.id, classification_id: classification.id)

    [steering] = Targets.list_targets(portfolio.id, plan: successor.id)
    assert Decimal.equal?(steering.target_weight, Decimal.new("0.7"))
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='70']")
  end

  test "Delete plan refuses a draft that was activated meanwhile", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()
    owner = Actor.owner_ui()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, draft} = Targets.duplicate_plan(owner, original.id, %{name: "Next"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "#{draft.id}"})
    assert has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]")

    {:ok, _} = Targets.activate_plan(owner, draft.id)

    view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    assert %{status: "active"} =
             portfolio.id
             |> Targets.list_plans(classification_id: classification.id)
             |> Enum.find(&(&1.id == draft.id))

    assert [_target] = Targets.list_targets(portfolio.id, plan: draft.id)

    assert has_element?(
             view,
             "#classifications-result-alert",
             "Not deleted: “Next” was activated in the meantime and steers this view. " <>
               "It is shown as it is now; delete it again if it should go."
           )

    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})

    # Shown as it is now: the active plan has no "Activate this plan".
    refute has_element?(view, ".soll-plan-versions button[phx-click=activate_soll_plan]")
    refute has_element?(view, "[data-role=soll-archived-note]")
  end

  test "Delete plan on an active plan that is gone answers as before", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)
    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    {:ok, _} = Targets.delete_plan_version(Actor.owner_ui(), original.id)

    html = view |> element("button[phx-click='delete_soll_plan']") |> render_click()
    assert html =~ "Plan deleted"
    assert html =~ "Create plan"
  end

  # A copy prefilled over a view without a plan stores nothing, so the
  # click has no version to name: it deletes nothing and claims nothing.
  test "Delete plan on an unsaved copy drops the copy and claims nothing", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = plan_world()
    {:ok, named} = Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Stocks"})

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?view=#{named.id}")

    view |> element("#soll-copy-form-empty") |> render_change(%{"copy_from" => "total"})
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")

    html = view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    refute html =~ "Plan deleted"
    assert html =~ "Create plan"
    assert [_everything] = Targets.list_plans(portfolio.id, classification_id: classification.id)
  end

  test "the delete's refusal reads in German", %{conn: conn} do
    %{portfolio: portfolio, classification: classification} = plan_world()
    owner = Actor.owner_ui()

    [original] = Targets.list_plans(portfolio.id, classification_id: classification.id)

    {:ok, view, _html} =
      conn
      |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie("portfolixir_locale", "de")
      |> live_drained("/classifications/#{classification.id}")

    {:ok, successor} = Targets.duplicate_plan(owner, original.id, %{name: "Successor"})
    {:ok, _} = Targets.activate_plan(owner, successor.id)

    view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    assert has_element?(
             view,
             "#classifications-result-alert",
             "Nicht gelöscht: „Plan“ wurde inzwischen archiviert und steuert nichts. " <>
               "Der Plan wird im jetzigen Stand gezeigt; erneut löschen, wenn er weg soll."
           )

    # The other refusal, on a draft activated meanwhile.
    {:ok, draft} = Targets.duplicate_plan(owner, successor.id, %{name: "Next"})
    view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "#{draft.id}"})
    {:ok, _} = Targets.activate_plan(owner, draft.id)

    view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    assert has_element?(
             view,
             "#classifications-result-alert",
             "Nicht gelöscht: „Next“ wurde inzwischen aktiviert und steuert diese Ansicht. " <>
               "Der Plan wird im jetzigen Stand gezeigt; erneut löschen, wenn er weg soll."
           )
  end

  # User story (S37 closing act, L; ADR-0027, note of 2026-12-05: "Delete
  # plan" removes the version the screen names):
  # As the operator deleting a draft or an archived version,
  # I want the confirm to name that version and say what keeps steering,
  # so that I am not told the view's plan goes and Wealth falls back to
  # actual-only when the active plan stays.
  #
  # Acceptance criteria:
  # - On a draft and on an archived version beside an active plan the
  #   confirm names the version by status and name and says the active
  #   plan keeps steering; it does not speak of "this view's plan".
  # - Without an active plan for the view it says that the version steers
  #   nothing and the view has no active plan.
  # - On the active version it reads as before (L1's two sentences).
  # - The sentences read in German on a German page.
  describe "the confirm of Delete plan on a version that does not steer (S37 closing act)" do
    defp delete_confirm(view) do
      [confirm] =
        view
        |> element("button[phx-click='delete_soll_plan']")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.attribute("data-confirm")

      confirm
    end

    defp pick(view, plan),
      do:
        view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "#{plan.id}"})

    test "a draft and an archived version beside the active plan", %{conn: conn} do
      %{portfolio: portfolio, classification: classification} = plan_world()
      owner = Actor.owner_ui()

      [first] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, second} = Targets.duplicate_plan(owner, first.id, %{name: "Plan 2027"})
      {:ok, _} = Targets.activate_plan(owner, second.id)
      {:ok, draft} = Targets.duplicate_plan(owner, second.id, %{name: "Idea"})

      {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

      assert delete_confirm(view) ==
               "Delete this view's plan? The Wealth page falls back to actual-only for it."

      pick(view, draft)
      assert delete_confirm(view) == "Delete the draft “Idea”? The active plan keeps steering."

      pick(view, first)

      assert delete_confirm(view) ==
               "Delete the archived version “Plan”? The active plan keeps steering."
    end

    test "a draft and an archived version of a view without an active plan", %{conn: conn} do
      %{portfolio: portfolio, classification: classification} = plan_world()
      owner = Actor.owner_ui()

      [first] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, second} = Targets.duplicate_plan(owner, first.id, %{name: "Plan 2027"})
      {:ok, _} = Targets.activate_plan(owner, second.id)
      {:ok, draft} = Targets.duplicate_plan(owner, second.id, %{name: "Idea"})
      {:ok, _} = Targets.delete_plan_version(owner, second.id)

      {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

      pick(view, draft)

      assert delete_confirm(view) ==
               "Delete the draft “Idea”? It steers nothing; this view has no active plan."

      pick(view, first)

      assert delete_confirm(view) ==
               "Delete the archived version “Plan”? It steers nothing; this view has no active plan."
    end

    test "the sentences read in German", %{conn: conn} do
      %{portfolio: portfolio, classification: classification} = plan_world()
      owner = Actor.owner_ui()

      [first] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, second} = Targets.duplicate_plan(owner, first.id, %{name: "Plan 2027"})
      {:ok, _} = Targets.activate_plan(owner, second.id)
      {:ok, draft} = Targets.duplicate_plan(owner, second.id, %{name: "Idea"})

      {:ok, view, _html} =
        conn
        |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
          "portfolixir_locale",
          "de"
        )
        |> live_drained("/classifications/#{classification.id}")

      pick(view, draft)
      assert delete_confirm(view) == "Entwurf „Idea“ löschen? Der aktive Plan steuert weiter."

      pick(view, first)

      assert delete_confirm(view) ==
               "Archivierte Version „Plan“ löschen? Der aktive Plan steuert weiter."

      {:ok, _} = Targets.delete_plan_version(owner, second.id)
      pick(view, draft)

      assert delete_confirm(view) ==
               "Entwurf „Idea“ löschen? Er steuert nichts; diese Ansicht hat keinen aktiven Plan."

      pick(view, first)

      assert delete_confirm(view) ==
               "Archivierte Version „Plan“ löschen? Sie steuert nichts; " <>
                 "diese Ansicht hat keinen aktiven Plan."
    end
  end

  # User story (S37 closing act, L; ADR-0027, note of 2026-12-05):
  # As the operator who deleted a draft or an archived version after a
  # confirm that said the active plan keeps steering,
  # I want the answer to name what went, as the confirm did,
  # so that "Plan deleted" does not tell me the plan that steers is gone.
  #
  # Acceptance criteria:
  # - Deleting a draft answers "Draft deleted", deleting an archived
  #   version "Archived version deleted", and neither says "Plan deleted".
  # - Deleting the active plan answers "Plan deleted", as before.
  # - On a German page: „Entwurf gelöscht“, „Archivierte Version gelöscht“
  #   and „Plan gelöscht“.
  describe "the answer of Delete plan follows the version's status (S37 closing act)" do
    defp versions(conn, locale) do
      %{portfolio: portfolio, classification: classification} = plan_world()
      owner = Actor.owner_ui()

      [first] = Targets.list_plans(portfolio.id, classification_id: classification.id)
      {:ok, second} = Targets.duplicate_plan(owner, first.id, %{name: "Plan 2027"})
      {:ok, _} = Targets.activate_plan(owner, second.id)
      {:ok, draft} = Targets.duplicate_plan(owner, second.id, %{name: "Idea"})

      {:ok, view, _html} =
        conn
        |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
          "portfolixir_locale",
          locale
        )
        |> live_drained("/classifications/#{classification.id}")

      %{view: view, archived: first, draft: draft}
    end

    # The page's result after the click, as text.
    defp delete_answer(view) do
      view |> element("button[phx-click='delete_soll_plan']") |> render_click()

      view
      |> element("#classifications-result")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()
    end

    defp pick_version(view, plan),
      do:
        view |> element("form.soll-plan-picker") |> render_change(%{"soll_plan" => "#{plan.id}"})

    test "a draft, an archived version and the active plan", %{conn: conn} do
      %{view: view, archived: archived, draft: draft} = versions(conn, "en")

      pick_version(view, draft)
      answer = delete_answer(view)
      assert answer =~ "Draft deleted"
      refute answer =~ "Plan deleted"

      pick_version(view, archived)
      answer = delete_answer(view)
      assert answer =~ "Archived version deleted"
      refute answer =~ "Plan deleted"

      # The active plan is the one left, and the one on the screen.
      assert delete_answer(view) =~ "Plan deleted"
    end

    test "the answers read in German", %{conn: conn} do
      %{view: view, archived: archived, draft: draft} = versions(conn, "de")

      pick_version(view, draft)
      answer = delete_answer(view)
      assert answer =~ "Entwurf gelöscht"
      refute answer =~ "Plan gelöscht"

      pick_version(view, archived)
      answer = delete_answer(view)
      assert answer =~ "Archivierte Version gelöscht"
      refute answer =~ "Plan gelöscht"

      assert delete_answer(view) =~ "Plan gelöscht"
    end
  end
end
