defmodule PortfolixirWeb.ClassificationsPlanSaveTest do
  # "Save plan" and "Save cash target" on a classification's page: what the page
  # hands the context, what it answers, and where a refusal is shown. What one
  # save writes and clears is `Targets.edit_plan/5`'s rule
  # (test/portfolixir/portfolios/targets_edit_plan_test), a version that another
  # writer changed classifications_plan_versions_test's, the position rows
  # classifications_position_targets_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      category!: 2,
      category!: 3,
      create_security!: 1,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ClassificationPage,
    only: [
      answer: 2,
      marked: 1,
      open_tree: 2,
      open_tree: 3,
      plan_sum: 1,
      save_cash: 2,
      save_plan: 1,
      save_plan: 2,
      stored_plan: 2,
      stored_plan: 3,
      type_plan: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.Targets

  @owner Actor.owner_ui()

  setup do
    world = base_world()
    Map.merge(world, planned_tree!(world))
  end

  # A tree with two categories and its plan: Equity 60 %, Bonds 40 %.
  defp planned_tree!(world) do
    tree = tree!("Strategy")
    equity = category!(tree, "Equity")
    bonds = category!(tree, "Bonds")
    put_targets!(world, [{equity, "0.6"}, {bonds, "0.4"}])
    %{tree: tree, equity: equity, bonds: bonds}
  end

  defp filed!(name, category) do
    security = create_security!(name: name, ticker: nil)
    assign!(security, category)
    security
  end

  defp copy_from(page, view_id) do
    page
    |> element("form[phx-change='copy_soll_plan']")
    |> render_change(%{"copy_from" => "#{view_id}"})
  end

  defp dismiss(page),
    do: page |> element("#classifications-result .inline-result__dismiss") |> render_click()

  defp rest(page), do: texts(page, "[data-role='soll-remainder']")
  defp copy_note(page), do: texts(page, "[data-role='soll-copy-preview']")

  # User story (#1520; R-014, runs 1 and 5, their assertions turned round):
  # As the operator removing one category's target from a plan,
  # I want an emptied field to remove the stored weight when I save,
  # so that the plan stored is the plan the editor showed me, and "Plan
  # saved" is true.
  #
  # Acceptance criteria:
  # - The sum follows the typing, and reads the same after the save.
  # - A stored weight blanked is deleted; its field stays empty.
  # - A parent's weight moved down to its children leaves the parent without
  #   a row, and the children with theirs.
  # - A field the submit does not carry leaves its row alone.
  test "a save stores the typed weights and clears the blanked ones", %{conn: conn} = world do
    for {row, typed, sum, rest, stored} <- [
          {"one blanked", [bonds: ""], "60%", "40%", %{"Equity" => "0.6"}},
          {"moved to the children", [equity: "", global: "30", emerging: "20"], "90%", "10%",
           %{"Bonds" => "0.4", "Global" => "0.3", "Emerging" => "0.2"}}
        ] do
      %{tree: tree, equity: equity} = planned = planned_tree!(world)
      global = category!(tree, "Global", parent_id: equity.id)
      emerging = category!(tree, "Emerging", parent_id: equity.id)
      categories = Map.merge(planned, %{global: global, emerging: emerging})
      typed = for {key, percent} <- typed, do: {categories[key], percent}

      page = open_tree(conn, tree)
      assert {row, plan_sum(page), rest(page)} == {row, "100% ✓", []}

      type_plan(page, typed)
      assert {row, plan_sum(page), rest(page)} == {row, sum, [rest]}

      save_plan(page, typed)
      assert {row, answer(page, "status")} == {row, "Plan saved"}
      assert {row, stored_plan(world, tree)} == {row, stored}
      assert {row, plan_sum(page), rest(page)} == {row, sum, [rest]}

      for {category, percent} <- typed do
        assert {row, attribute(page, "#soll-weight-#{category.id}", "value")} == {row, percent}
      end
    end

    # `element/2`, not `form/2`: only the named field is sent.
    page = open_tree(conn, world.tree)
    only_equity = %{"weights" => %{"#{world.equity.id}" => "55"}}
    page |> element("#soll-plan-form") |> render_submit(only_equity)
    assert stored_plan(world, world.tree) == %{"Equity" => "0.55", "Bonds" => "0.4"}
  end

  # User story (R-057's run):
  # As the operator whose agent wrote this plan over the API,
  # I want "Save plan" with no field changed to write nothing,
  # so that the editor does not rewrite what the API stored and the journal
  # holds no entry for a save that changed nothing.
  #
  # Acceptance criteria:
  # - After two API writes, an explicit 50 % for a category and a position
  #   target of 30 % under it, the roll-up reads both and their conflict. A
  #   save without a change leaves it so and journals nothing.
  # - The page says so: "No changes to save.", in the result slot, the focus
  #   left where it stands.
  test "a save with no field changed writes nothing and journals nothing",
       %{conn: conn, portfolio: portfolio} do
    tree = tree!("Agent's")
    equity = category!(tree, "Equity")
    timber = filed!("Nordic Timber Test AB", equity)

    for entry <- [
          %{category_id: equity.id, target_weight: "0.5"},
          %{category_id: equity.id, security_id: timber.id, target_weight: "0.3"}
        ] do
      assert :put
             |> api_request("/api/v1/portfolios/#{portfolio.id}/targets", %{
               classification_id: tree.id,
               targets: [entry]
             })
             |> json_response(200)
    end

    roll_up = fn ->
      [target] = Targets.effective_targets(portfolio.id, classification_id: tree.id)
      {digits(target.explicit), digits(target.position_sum), target.conflict}
    end

    assert roll_up.() == {"0.5", "0.3", true}
    entries = length(Journal.list_entries())

    page = open_tree(conn, tree)
    assert text(page, "#soll-position-sum-#{equity.id}") == "30"
    save_plan(page)

    assert answer(page, "status") == "No changes to save."
    refute_push_event(page, "focus-into-view", %{})
    assert roll_up.() == {"0.5", "0.3", true}
    assert length(Journal.list_entries()) == entries
  end

  # User story (R-014, run 3; ADR-0030, amendment of 2026-12-05, point 3):
  # As the operator copying another view's plan over this view's plan,
  # I want the save to replace my plan and the editor to say beforehand how
  # many stored rows go,
  # so that the stored plan is the copy I saw, not the union of both plans.
  #
  # Acceptance criteria:
  # - The copy fills the editor with the source's weights and writes nothing
  #   yet; its note counts the stored rows the save removes.
  # - A weight typed back into a field the copy left empty keeps that row,
  #   and the note counts one less. The save does exactly what it says.
  # - The save after it is a plain one again: no note, nothing to save.
  # - All of it in German on a German page.
  test "a copy over a plan replaces it and says how many rows go", %{conn: conn} = world do
    for {locale, conn, two, one, saved, unchanged, percent} <- [
          {"en", conn, "Saving replaces this plan with the copy: 2 stored rows are removed.",
           "Saving replaces this plan with the copy: 1 stored row is removed.", "Plan saved",
           "No changes to save.", "%"},
          {"de", german(conn),
           "Speichern ersetzt diesen Plan durch die Kopie: 2 gespeicherte Zeilen werden entfernt.",
           "Speichern ersetzt diesen Plan durch die Kopie: 1 gespeicherte Zeile wird entfernt.",
           "Plan gespeichert", "Keine Änderungen zu speichern.", "\u00A0%"}
        ] do
      tree = tree!("Strategy")
      equity = category!(tree, "Equity")
      bonds = category!(tree, "Bonds")
      timber = filed!("Nordic Timber Test AB", equity)
      view = view!("Stocks", :all)

      # The source is the plan of "Everything"; the view's plan steers Equity
      # through a position.
      put_targets!(world, [{equity, "0.7"}])
      rows = [{bonds, "0.4"}, {equity, "0.1"}, {equity, timber, "0.1"}]
      put_targets!(world, rows, view: view.id)
      before = stored_plan(world, tree, view: view.id)
      assert map_size(before) == 3

      page = open_tree(conn, tree, "?view=#{view.id}")
      assert {locale, plan_sum(page), copy_note(page)} == {locale, "50" <> percent, []}

      copy_from(page, "total")
      assert attribute(page, "#soll-weight-#{equity.id}", "value") == "70"
      assert {locale, plan_sum(page), copy_note(page)} == {locale, "70" <> percent, [two]}

      type_plan(page, [{bonds, "30"}])

      assert {locale, plan_sum(page), copy_note(page)} ==
               {locale, "100" <> percent <> " ✓", [one]}

      assert stored_plan(world, tree, view: view.id) == before

      save_plan(page, [{bonds, "30"}])
      assert {locale, answer(page, "status")} == {locale, saved}

      assert stored_plan(world, tree, view: view.id) == %{"Equity" => "0.7", "Bonds" => "0.3"}
      assert {locale, plan_sum(page), copy_note(page)} == {locale, "100" <> percent <> " ✓", []}

      save_plan(page)
      assert {locale, answer(page, "status")} == {locale, unchanged}
    end
  end

  # User story (S37 closing act, W; ADR-0030, amendment of 2026-12-05, point 3):
  # As the operator copying another view's plan over this view's plan,
  # I want a category's stored weight to follow the copy also where its
  # position rows are already the source's,
  # so that no explicit weight of the old plan stays beside the copy.
  #
  # Acceptance criteria:
  # - Both plans hold the position at 30 %; the source's category follows it,
  #   the view's has an explicit 50 %. No field differs, and the save still
  #   leaves the view with the source's rows.
  # - The row is rewritten, not removed: the note counts no removed row, and
  #   the save answers "Plan saved".
  test "a copy over a plan rewrites a category's row beside unchanged positions",
       %{conn: conn} = world do
    tree = tree!("Positions")
    equity = category!(tree, "Equity")
    timber = filed!("Nordic Timber Test AB", equity)
    view = view!("Stocks", :all)
    put_targets!(world, [{equity, "0.3"}, {equity, timber, "0.3"}])
    put_targets!(world, [{equity, "0.5"}, {equity, timber, "0.3"}], view: view.id)

    source = stored_plan(world, tree)
    assert source == %{"Equity" => "0.3", {"Equity", "Nordic Timber Test AB"} => "0.3"}
    assert stored_plan(world, tree, view: view.id) == %{source | "Equity" => "0.5"}

    page = open_tree(conn, tree, "?view=#{view.id}")
    copy_from(page, "total")

    assert copy_note(page) ==
             ["Saving replaces this plan with the copy: 0 stored rows are removed."]

    save_plan(page)
    assert answer(page, "status") == "Plan saved"
    assert stored_plan(world, tree, view: view.id) == source
  end

  # User story (S37 closing act, W):
  # As the operator copying an empty plan onto a view without a plan,
  # I want "Save plan" to save what the editor shows,
  # so that the view has its plan, as the editor that offered the save
  # said, and I am not dropped back to "No plan for this view."
  #
  # Acceptance criteria:
  # - The save answers "Plan saved", the view has a plan without rows, and
  #   the editor stays open on it.
  # - A second save changes nothing and says so.
  test "a copy of an empty plan onto a view without a plan is saved as an empty plan",
       %{conn: conn, portfolio: portfolio} = world do
    tree = tree!("Empty")
    category!(tree, "Equity")
    view = view!("Stocks", :all)
    {:ok, _plan} = Targets.ensure_plan(@owner, portfolio.id, tree.id)

    page = open_tree(conn, tree, "?view=#{view.id}")
    assert has_element?(page, "[data-role='soll-empty']")

    copy_from(page, "total")
    save_plan(page)
    assert answer(page, "status") == "Plan saved"

    assert Targets.plan_exists?(portfolio.id, tree.id, view: view.id)
    assert stored_plan(world, tree, view: view.id) == %{}
    refute has_element?(page, "[data-role='soll-empty']")

    save_plan(page)
    assert answer(page, "status") == "No changes to save."
  end

  # User story (#945, board 08.5; the closing act of PR γ, the design critic's
  # #1):
  # As the operator who scrolled down to "Save plan" of a plan with several
  # categories and open position rows,
  # I want a refused weight to name its row before the rule, the answer
  # brought into view and focused, and the input it names marked invalid,
  # so that I do not hunt for the input by eye while the refusal stands out of
  # sight at the page's top.
  #
  # Acceptance criteria:
  # - A category's weight, a position's and the cash target: refused above
  #   100 %, below 0 % and with more than four decimal places in percent. The
  #   stored names sit in <bdi>.
  # - Nothing of a refused save is stored: not a valid field of the same save,
  #   and no clear; the cash target stays as it was.
  # - Only the named input is marked, and it is described by the refusal; the
  #   cash field keeps its note as a description.
  # - The inputs leave the step and the range to the store: with the browser's
  #   own checks its generic message would stand instead of the refusal.
  # - A cash target that is no number is refused by the same sentence.
  test "a refused save names its row, marks its input and stores nothing",
       %{conn: conn, portfolio: portfolio, tree: tree} = world do
    %{equity: equity, bonds: bonds} = world
    timber = filed!("Nordic Timber Test AB", equity)
    solar = filed!("Helios Solar Test SE", equity)
    put_targets!(world, [{equity, timber, "0.1"}, {equity, solar, "0.5"}])
    :ok = Targets.set_cash_target(@owner, portfolio.id, "0.05")
    before = stored_plan(world, tree)
    assert map_size(before) == 4

    page = open_tree(conn, tree)
    german = conn |> german() |> open_tree(tree)
    alert = "classifications-result-alert"
    bonds_field = "soll-weight-#{bonds.id}"
    solar_field = "soll-position-#{equity.id}-#{solar.id}"

    # What is typed into the named field, beside fields that could be saved.
    weight = &save_plan(&1, [{bonds, &2}, {equity, timber, "20"}])
    position = &save_plan(&1, [{bonds, "30"}, {equity, timber, ""}, {equity, solar, &2}])

    for {row, page, save, typed, field, sentence, names} <- [
          {"a weight of five decimal places", page, weight, "12.34567", bonds_field,
           "Target of “Bonds”: at most four decimal places in percent", ["Bonds"]},
          {"a weight above 100", page, weight, "150", bonds_field,
           "Target of “Bonds”: must lie between 0 and 100%", ["Bonds"]},
          {"a weight below 0", page, weight, "-5", bonds_field,
           "Target of “Bonds”: must lie between 0 and 100%", ["Bonds"]},
          {"a position of five decimal places", page, position, "12.33333", solar_field,
           "Position target of “Helios Solar Test SE” under “Equity”: " <>
             "at most four decimal places in percent", ["Helios Solar Test SE", "Equity"]},
          {"a position above 100", page, position, "150", solar_field,
           "Position target of “Helios Solar Test SE” under “Equity”: " <>
             "must lie between 0 and 100%", ["Helios Solar Test SE", "Equity"]},
          {"a cash target of five decimal places", page, &save_cash/2, "10.00001",
           "soll-cash-target", "Cash target: at most four decimal places in percent", []},
          {"a cash target above 100", page, &save_cash/2, "150", "soll-cash-target",
           "Cash target: must lie between 0 and 100%", []},
          {"a cash target that is no number", page, &save_cash/2, "Infinity", "soll-cash-target",
           "Cash target: must lie between 0 and 100%", []},
          {"a position, in German", german, position, "12.33333", solar_field,
           "Positionsziel von „Helios Solar Test SE“ unter „Equity“: " <>
             "höchstens vier Nachkommastellen in Prozent", ["Helios Solar Test SE", "Equity"]}
        ] do
      save.(page, typed)

      assert {row, answer(page, "alert")} == {row, sentence}
      assert {row, texts(page, "##{alert} bdi")} == {row, names}
      assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
      assert {row, marked(page)} == {row, [field]}
      assert {row, stored_plan(world, tree)} == {row, before}
      assert {row, digits(Targets.get_cash_target(portfolio.id))} == {row, "0.05"}
    end

    # Only a crafted payload sends a weight that is no number.
    weight.(page, "NaN")
    assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
    assert texts(page, "##{alert} .data-note--problem") != []
    assert stored_plan(world, tree) == before

    for {save, field, described_by} <- [
          {weight, bonds_field, alert},
          {position, solar_field, alert},
          {&save_cash/2, "soll-cash-target", "soll-view-cash-note " <> alert}
        ] do
      save.(page, "150")
      input = &attribute(page, "##{field}", &1)

      assert {field, input.("aria-describedby"), input.("step"), input.("min"), input.("max")} ==
               {field, described_by, "any", nil, nil}
    end
  end

  # User story (#945; cascade layer 2 of the PR γ closing act):
  # As the operator whose weight was refused and who then saved another one,
  # picked another plan version or copied another view's plan in,
  # I want the refused mark to go with the refusal,
  # so that a valid "45" does not say it is invalid and describe itself with
  # a refusal that is not its own.
  #
  # Acceptance criteria:
  # - Each of the three clears the mark. The saves that pass, the plan's and
  #   the cash target's, answer in place: the focus stays where it is (a valid
  #   save threw the operator from 505 px to the page's top).
  test "the refused mark goes with the next answer", %{conn: conn, tree: tree} = world do
    %{bonds: bonds, portfolio: portfolio} = world
    view = view!("Stocks", :all)
    put_targets!(world, [{bonds, "0.3"}], view: view.id)
    [plan] = Targets.list_plans(portfolio.id, classification_id: tree.id, view: nil)
    {:ok, draft} = Targets.duplicate_plan(@owner, plan.id, %{name: "Draft"})
    put_targets!(world, [{bonds, "0.2"}], plan: draft.id)

    pick = fn page ->
      page |> element("#soll-plan-picker-form") |> render_change(%{"soll_plan" => "#{draft.id}"})
    end

    for {row, next, shown, answer} <- [
          {"another version", pick, "20", []},
          {"another view's plan", &copy_from(&1, view.id), "30", []},
          {"a passing save", &save_plan(&1, [{bonds, "35"}]), "35", ["Plan saved"]},
          {"a passing cash save", &save_cash(&1, "5"), "35",
           ["Cash target of the view saved: 5%."]}
        ] do
      page = open_tree(conn, tree)
      save_plan(page, [{bonds, "150"}])
      assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
      assert {row, marked(page)} == {row, ["soll-weight-#{bonds.id}"]}

      next.(page)
      assert {row, marked(page)} == {row, []}
      assert {row, attribute(page, "#soll-weight-#{bonds.id}", "value")} == {row, shown}

      if answer != [] do
        assert [answer(page, "status")] == answer
        refute_push_event(page, "focus-into-view", %{})
      end
    end

    assert stored_plan(world, tree) == %{"Equity" => "0.6", "Bonds" => "0.35"}
  end

  # User story (#1324; #1166's pick N13 A; #945):
  # As the keyboard operator who read an answer and dismissed it,
  # I want the focus to go back once, where the shared rule puts it,
  # so that it neither falls to the page's start nor lands on the trigger and
  # then jumps to a heading.
  #
  # Acceptance criteria:
  # - The page pushes no focus of its own on a dismiss; the shared
  #   `InlineResult` hook gives the focus back. A refusal that named an input
  #   names it for that; any other result falls back to the tree's heading.
  # - What takes the focus is a target outside the tab order.
  test "dismissing a result leaves the focus to the shared hook",
       %{conn: conn, tree: tree, bonds: bonds} do
    page = open_tree(conn, tree)
    result = "#classifications-result"
    assert attribute(page, result, "data-focus-fallback") == "#classification-heading"

    for id <- ~w(classifications-result classification-heading soll-editor-heading) do
      assert {id, attribute(page, "##{id}", "tabindex")} == {id, "-1"}
    end

    save_plan(page, [{bonds, "150"}])
    assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
    assert attribute(page, result, "data-focus-return") == "#soll-weight-#{bonds.id}"

    dismiss(page)
    refute_push_event(page, "focus-into-view", %{})
    assert {texts(page, result <> " .data-note"), marked(page)} == {[], []}
    assert attribute(page, result, "data-focus-return") == nil

    save_plan(page, [{bonds, "45"}])
    assert answer(page, "status") == "Plan saved"
    dismiss(page)
    refute_push_event(page, "focus-into-view", %{})
    assert texts(page, result <> " .data-note") == []
  end
end
