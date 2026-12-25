defmodule PortfolixirWeb.ClassificationsViewCashTest do
  # The row "Cash target of the view" in the plan section, and the plan's sum
  # that counts it (Sprint 37 L1, #1531; ADR-0027, note of 2026-12-05; ADR-0040,
  # amendment of 2026-12-05). The row's layout is
  # test/browser/plan_cash_row_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, open: 2, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  @owner Actor.owner_ui()

  # The board's example on a portfolio of 1,000.00: 920.00 in one security
  # and 80.00 of cash, so cash is held at 8 %. Tree "Strategy": Core, and
  # Satellite left blank over Sat one and Sat two.
  setup do
    world = base_world()
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    satellite = category!(tree, "Satellite")

    fund = create_security!(name: "Core Fund", ticker: nil)
    assign!(fund, core)
    deposit!(world, "1000", ~D[2026-01-02])
    buy!(world, fund, quantity: "10", price: "92", date: ~D[2026-01-05])
    put_quote!(fund, day(0), "92")

    Map.merge(world, %{
      tree: tree,
      core: core,
      satellite: satellite,
      one: category!(tree, "Sat one", parent_id: satellite.id),
      two: category!(tree, "Sat two", parent_id: satellite.id)
    })
  end

  # Core 60 %, Sat one 20 %, Sat two 15 %: the categories sum to 95 %.
  defp plan!(world),
    do: put_targets!(world, [{world.core, "0.6"}, {world.one, "0.2"}, {world.two, "0.15"}])

  defp cash_target!(%{portfolio: portfolio}, weight),
    do: :ok = Targets.set_cash_target(@owner, portfolio.id, weight)

  defp stored_cash(%{portfolio: portfolio}, opts \\ []),
    do: Targets.get_cash_target(portfolio.id, opts)

  defp planned?(%{portfolio: portfolio, tree: tree}),
    do: Targets.plan_exists?(portfolio.id, tree.id, view: nil)

  defp allocation(%{portfolio: portfolio, tree: tree}, opts \\ []) do
    {:ok, allocation} = Allocation.for_portfolio(portfolio.id, tree.id, opts)
    allocation
  end

  defp journal_count, do: length(Journal.list_entries(resource_type: "target_plan"))

  defp open_tree(conn, tree, query \\ ""),
    do: open(conn, "/classifications/#{tree.id}" <> query)

  defp save_cash(page, percent) do
    page |> form("#soll-view-cash-form", %{"cash_target" => percent}) |> render_submit()
    page
  end

  defp type_weights(page, weights) do
    weights = Map.new(weights, fn {category, percent} -> {"#{category.id}", percent} end)
    page |> element("#soll-plan-form") |> render_change(%{"weights" => weights})
  end

  defp pick(page, plan),
    do: page |> element("#soll-plan-picker-form") |> render_change(%{"soll_plan" => "#{plan.id}"})

  defp press(page, event), do: page |> element("button[phx-click='#{event}']") |> render_click()

  # What the page's result says, as a note ("status") or as a problem
  # ("alert"), without the × that dismisses it.
  defp answer(page, region) do
    page
    |> text("#classifications-result-#{region} .data-note__body", sep: "")
    |> String.trim_trailing(" ×")
  end

  # The figure beside "Cash target of the view" in the plan's table, the two
  # parts its sum names, and the sum.
  defp cash_cell(page), do: text(page, "[data-role='soll-cash-read'] td")
  defp sum_parts(page), do: text(page, "[data-role='soll-sum-parts']")
  defp sum(page), do: text(page, "[data-role='soll-sum']")

  # User story (S37 closing act, L):
  # As the operator who hears the page read to me,
  # I want the cash field's name to say its unit,
  # so that I know the figure I type is a percentage, as the plan's fields
  # say it through their column header "Target %".
  #
  # Acceptance criteria:
  # - The field's label reads "Cash target of the view in percent", on a
  #   German page „Cash-Ziel der Ansicht in Prozent“; that its unit is hidden
  #   from the eye is control_bar_test's.
  test "the cash field's label says its unit, in both languages", %{conn: conn, tree: tree} do
    for {reader, label} <- [
          {conn, "Cash target of the view in percent"},
          {german(conn), "Cash-Ziel der Ansicht in Prozent"}
        ] do
      assert reader |> open_tree(tree) |> text("label[for='soll-cash-target']") == label
    end
  end

  # User story:
  # As the operator who deletes a view's plan while a cash target is stored,
  # I want the confirm to name what stays, and the section afterwards to
  # show the figure that still steers with its own field,
  # so that I never read "actual-only" for a view that stays in target mode.
  #
  # Acceptance criteria:
  # - With a cash target stored, the confirm of "Delete plan" names it and
  #   says that it stays. With none stored it says that the Wealth page falls
  #   back to actual-only.
  # - After the delete the row stands with its field, "Create plan" is
  #   offered, and with a cash target the empty state says what still steers.
  # - What the confirm said is the allocation read's answer after the delete:
  #   target mode with cash as the one target, or no plan at all (story
  #   workflow, sixth rule).
  test "deleting a plan says what stays, and the read after it agrees",
       %{conn: conn, tree: tree} = world do
    for {row, cash, question, field, steers, read} <- [
          {
            "beside a cash target",
            "0.05",
            "Delete this view's plan? The view's cash target (5 %) stays and keeps steering.",
            "5",
            [
              "The categories have no target. Cash is measured against the view's cash target: 5 %."
            ],
            # 8 % held against the 5 % the row shows: 3 points over.
            %{has_plan: true, cash: {true, "0.05", "0.03"}, target_sum: "0.05"}
          },
          {"without one", nil,
           "Delete this view's plan? The Wealth page falls back to actual-only for it.", "", [],
           %{has_plan: false, cash: {false, "0", nil}, target_sum: "0"}}
        ] do
      plan!(world)
      cash_target!(world, cash)
      page = open_tree(conn, tree)

      assert {row, attribute(page, "button[phx-click='delete_soll_plan']", "data-confirm")} ==
               {row, question}

      assert text(page, "button[phx-click='delete_soll_plan']") == "Delete plan"
      press(page, "delete_soll_plan")

      refute planned?(world), row
      assert text(page, "button[phx-click='create_soll_plan']") == "Create plan"
      assert {row, attribute(page, "#soll-cash-target", "value")} == {row, field}
      assert {row, texts(page, "[data-role='soll-empty-steers']")} == {row, steers}

      after_delete = allocation(world)
      cash = after_delete.cash

      assert {row,
              %{
                has_plan: after_delete.has_plan,
                cash: {cash.has_target, figure(cash.target_weight), figure(cash.drift_weight)},
                target_sum: figure(after_delete.top_level_target_sum)
              }} == {row, read}
    end
  end

  defp figure(nil), do: nil
  defp figure(%Decimal{} = figure), do: digits(figure)

  # User story:
  # As the operator steering a view's cash share,
  # I want the cash target to have its own row and its own save in the plan
  # section's head, with a plan and without one,
  # so that I change the view's figure in one place, and "Save plan" writes
  # the plan and nothing else.
  #
  # Acceptance criteria:
  # - "Save cash target" writes the view's cash target and nothing of the
  #   plan; the answer names the figure saved; a blank field clears it and
  #   the answer says so; saving the stored figure again writes nothing.
  # - The row is described by its note, and the two save buttons differ by
  #   name.
  # - "Save plan" carries no cash field and leaves the stored cash target
  #   alone, also against a crafted payload that sends one.
  # - A figure out of range is refused with the row named and the field
  #   marked.
  test "the cash row saves and clears through its own button, and Save plan leaves it alone",
       %{conn: conn, tree: tree, core: core} = world do
    page = open_tree(conn, tree)

    assert text(page, "#soll-view-cash-form button[type='submit']") == "Save cash target"
    assert attribute(page, "#soll-cash-target", "aria-describedby") == "soll-view-cash-note"

    assert text(page, "#soll-view-cash-note") ==
             "Applies to every tree and every plan version of this view, " <>
               "measured against the whole portfolio."

    # Without a plan: the row saves, and creates none.
    save_cash(page, "5")
    assert answer(page, "status") == "Cash target of the view saved: 5 %."
    assert_decimal(stored_cash(world), "0.05")
    refute planned?(world)
    assert text(page, "[data-role='soll-empty-steers']") =~ "cash target: 5 %."

    # The same figure again writes nothing.
    journal = journal_count()
    save_cash(page, "5.0")
    assert answer(page, "status") == "No changes to save."
    assert journal_count() == journal

    # With a plan: "Save plan" has no cash field and does not write it.
    press(page, "create_soll_plan")
    refute has_element?(page, "#soll-plan-form [name='cash_target']")
    assert text(page, "#soll-plan-form button[type='submit']") == "Save plan"

    page
    |> form("#soll-plan-form", %{"weights" => %{"#{core.id}" => "60"}})
    |> render_submit(%{"cash_target" => "40"})

    assert_decimal(stored_cash(world), "0.05")
    [stored] = Targets.list_targets(world.portfolio.id, classification_id: tree.id)
    assert_decimal(stored.target_weight, "0.6")

    # Out of range: refused, the row named, the field marked.
    save_cash(page, "150")
    assert answer(page, "alert") =~ "Cash target: must lie between 0 and 100 %"
    assert_decimal(stored_cash(world), "0.05")
    assert attribute(page, "#soll-cash-target", "aria-invalid") == "true"

    assert attribute(page, "#soll-cash-target", "aria-describedby") ==
             "soll-view-cash-note classifications-result-alert"

    # A blank field clears it; the plan's rows stay.
    save_cash(page, "")
    assert answer(page, "status") == "Cash target of the view cleared."
    assert stored_cash(world) == nil
    assert Targets.list_targets(world.portfolio.id, classification_id: tree.id) == [stored]
    refute has_element?(page, "[data-role='soll-cash-read']")
  end

  # User story:
  # As the operator reading a plan's sum,
  # I want the plan's table to show the view's cash target as a row without
  # a field and the Σ row to name both parts,
  # so that I see what the 100 % is made of and where the cash part is
  # changed.
  #
  # Acceptance criteria:
  # - The row reads "Cash target of the view / changed above, counts here"
  #   with the stored figure and carries no input. Its figure is a cell's,
  #   with the sign attached ("5%") as the table's other figures are
  #   ("100%"; the closing act, F6); the sentences keep "5 %".
  # - The Σ row reads "Σ Categories 95 % + cash target 5 %", and its two
  #   parts and its total equal the allocation read's deep_target_sum, cash
  #   target and top_level_target_sum for the same view.
  # - Saving another cash target moves the row, the Σ and the read together.
  test "the plan's Σ names both parts, and they are the allocation read's",
       %{conn: conn, tree: tree} = world do
    plan!(world)
    cash_target!(world, "0.05")
    page = open_tree(conn, tree)

    assert text(page, "[data-role='soll-cash-read'] th") ==
             "Cash target of the view changed above, counts here"

    refute has_element?(page, "[data-role='soll-cash-read'] input")

    assert {cash_cell(page), sum_parts(page), sum(page)} ==
             {"5%", "Σ Categories 95 % + cash target 5 %", "100% ✓"}

    read = allocation(world)
    assert_decimal(read.deep_target_sum, "0.95")
    assert_decimal(read.cash.target_weight, "0.05")
    assert_decimal(read.top_level_target_sum, "1")

    # Another cash target: the row, the Σ and the read move together.
    save_cash(page, "2.5")

    assert {cash_cell(page), sum_parts(page), sum(page)} ==
             {"2.5%", "Σ Categories 95 % + cash target 2.5 %", "97.5%"}

    read = allocation(world)
    assert_decimal(read.top_level_target_sum, "0.975")
    assert_decimal(read.cash.target_weight, "0.025")

    # Without a cash target the Σ names the categories alone.
    save_cash(page, "")
    assert {sum_parts(page), sum(page)} == {"Σ Categories 95 %", "95%"}
    assert_decimal(allocation(world).top_level_target_sum, "0.95")
  end

  # User story:
  # As the operator looking at a draft or an archived version,
  # I want the view's cash row to stay open while the version's fields are
  # locked or silent, and the Σ to keep the cash target while I type,
  # so that the one figure that is not the version's is never locked with
  # it, and a draft's sum does not lose 5 % on the first keystroke.
  #
  # Acceptance criteria:
  # - A draft just picked shows the view's cash target in the field and the
  #   row and counts it in the Σ; after an input in the plan form the Σ still
  #   counts it.
  # - A figure typed into the cash row stays typed across an input in the plan
  #   form, and counts only once it is saved.
  # - On an archived version the plan's weight fields are disabled and the
  #   cash row's field and button are not; saving there writes the view's
  #   cash target and leaves the version on the screen.
  test "the cash row is open on an archived version, and a draft's Σ keeps the cash target",
       %{conn: conn, tree: tree, core: core} = world do
    plan!(world)
    cash_target!(world, "0.05")
    [original] = Targets.list_plans(world.portfolio.id, classification_id: tree.id)
    {:ok, draft} = Targets.duplicate_plan(@owner, original.id, %{name: "Plan 2027"})

    page = open_tree(conn, tree)
    pick(page, draft)
    assert has_element?(page, "#soll-cash-target[value='5']:not([disabled])")
    assert {cash_cell(page), sum(page)} == {"5%", "100% ✓"}

    weights = [{core, "50"}, {world.satellite, ""}, {world.one, "20"}, {world.two, "15"}]
    type_weights(page, weights)

    assert {sum_parts(page), sum(page)} == {"Σ Categories 85 % + cash target 5 %", "90%"}

    page |> element("#soll-view-cash-form") |> render_change(%{"cash_target" => "7"})
    type_weights(page, [{core, "51"}])
    assert has_element?(page, "#soll-cash-target[value='7']")
    assert sum_parts(page) =~ "+ cash target 5 %"

    # The original is archived once the draft is activated.
    {:ok, _} = Targets.activate_plan(@owner, draft.id)
    page = open_tree(conn, tree)
    pick(page, original)

    assert has_element?(page, "[data-role='soll-archived-note']")
    assert has_element?(page, "input[name='weights[#{core.id}]'][disabled]")
    refute has_element?(page, "#soll-plan-form button[type='submit']")
    assert has_element?(page, "#soll-cash-target:not([disabled])")
    assert has_element?(page, "#soll-view-cash-form button[type='submit']:not([disabled])")
    assert cash_cell(page) == "5%"

    save_cash(page, "10")
    assert answer(page, "status") == "Cash target of the view saved: 10 %."
    assert_decimal(stored_cash(world), "0.1")
    assert has_element?(page, "[data-role='soll-archived-note']")
    assert cash_cell(page) == "10%"
  end

  # User story:
  # As the operator steering several views,
  # I want the cash row to be the view's the switcher shows,
  # so that a figure saved under one view never lands on another.
  #
  # Acceptance criteria:
  # - Under a named view the row shows and writes that view's cash target;
  #   Everything's is untouched, and the allocation read of the view agrees.
  # - A copy from another view prefills the plan's weights and leaves the
  #   target view's cash target as stored.
  test "the row is the view's: a named view saves its own, and a copy leaves it",
       %{conn: conn, tree: tree, core: core} = world do
    plan!(world)
    cash_target!(world, "0.05")
    named = view!("Long-term reserve", :all)

    page = open_tree(conn, tree, "?view=#{named.id}")
    assert attribute(page, "#soll-cash-target", "value") == ""

    save_cash(page, "12")
    assert_decimal(stored_cash(world, view: named.id), "0.12")
    assert_decimal(stored_cash(world), "0.05")
    assert_decimal(allocation(world, view: named.id).cash.target_weight, "0.12")

    # The copy from Everything: its weights come, its cash target does not.
    page
    |> element("form[phx-change='copy_soll_plan']")
    |> render_change(%{"copy_from" => "total"})

    assert has_element?(page, "input[name='weights[#{core.id}]'][value='60']")
    assert has_element?(page, "#soll-cash-target[value='12']")
    assert cash_cell(page) == "12%"

    page |> form("#soll-plan-form") |> render_submit()
    assert_decimal(stored_cash(world, view: named.id), "0.12")
    assert_decimal(stored_cash(world), "0.05")
  end
end
