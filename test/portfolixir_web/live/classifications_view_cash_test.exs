defmodule PortfolixirWeb.ClassificationsViewCashTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # Sprint 37, story L1 (#1531, R-027; R-136; board
  # ux-design-2026-12-05-sprint37, 01 variant A; ADR-0027, note of
  # 2026-12-05; ADR-0040, amendment of 2026-12-05, point 4): the cash target
  # is the view's, and the plan section says so.

  defp live_drained(conn, path) do
    {:ok, view, html} = live(conn, path)
    render_async(view)
    {:ok, view, html}
  end

  defp d(value), do: Decimal.new(value)

  # The board's example on a portfolio of 1,000.00: 920.00 in one security
  # and 80.00 of cash, so cash is held at 8 %. Tree "Strategy": Core, and
  # Satellite left blank over Sat one and Sat two.
  defp cash_world do
    world = base_world()
    owner = Actor.owner_ui()

    deposit!(world, "1000", ~D[2026-01-02])
    fund = create_security!(name: "Core Fund", ticker: "CRF")
    buy!(world, fund, quantity: "10", price: "92", date: ~D[2026-01-05])
    put_quote!(fund, Date.utc_today(), "92")

    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    category = fn name, parent ->
      {:ok, category} =
        Classifications.create_category(owner, %{
          classification_id: tree.id,
          name: name,
          parent_id: parent
        })

      category
    end

    core = category.("Core", nil)
    satellite = category.("Satellite", nil)
    one = category.("Sat one", satellite.id)
    two = category.("Sat two", satellite.id)

    {:ok, _} = Classifications.assign_security(owner, fund.id, tree.id, core.id)

    Map.merge(world, %{tree: tree, core: core, satellite: satellite, one: one, two: two})
  end

  # Core 60 %, Sat one 20 %, Sat two 15 %: the categories sum to 95 %.
  defp plan!(%{portfolio: portfolio, tree: tree} = world, opts \\ []) do
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        tree.id,
        [
          %{category_id: world.core.id, target_weight: "0.6"},
          %{category_id: world.one.id, target_weight: "0.2"},
          %{category_id: world.two.id, target_weight: "0.15"}
        ],
        opts
      )

    :ok
  end

  defp cash_target!(%{portfolio: portfolio}, weight, opts \\ []),
    do: :ok = Targets.set_cash_target(Actor.owner_ui(), portfolio.id, weight, opts)

  defp stored_cash(%{portfolio: portfolio}, opts \\ []),
    do: Targets.get_cash_target(portfolio.id, opts)

  defp allocation(%{portfolio: portfolio, tree: tree}, opts \\ []) do
    {:ok, allocation} = Allocation.for_portfolio(portfolio.id, tree.id, opts)
    allocation
  end

  defp text(view, selector),
    do: view |> element(selector) |> render() |> Floki.parse_fragment!() |> Floki.text()

  defp squish(text), do: text |> String.replace(~r/\s+/, " ") |> String.trim()

  defp journal_count, do: Journal.list_entries(resource_type: "target_plan") |> length()

  # User story (S37 closing act, L):
  # As the operator who hears the page read to me,
  # I want the cash field's name to say its unit,
  # so that I know the figure I type is a percentage, as the plan's fields
  # say it through their column header "Target %".
  #
  # Acceptance criteria:
  # - The field's label reads "Cash target of the view in percent"; the
  #   words " in percent" stand in a visually hidden span inside the label,
  #   so the visible label and the "%" behind the field stay as they are.
  # - On a German page it reads „Cash-Ziel der Ansicht in Prozent“.
  test "the cash field's label says its unit to a screen reader, in both languages",
       %{conn: conn} do
    world = cash_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    assert text(view, "label[for='soll-cash-target']") == "Cash target of the view in percent"
    assert text(view, "label[for='soll-cash-target'] > span.visually-hidden") == " in percent"

    {:ok, view, _html} =
      conn
      |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie("portfolixir_locale", "de")
      |> live_drained("/classifications/#{world.tree.id}")

    assert text(view, "label[for='soll-cash-target']") == "Cash-Ziel der Ansicht in Prozent"
    assert text(view, "label[for='soll-cash-target'] > span.visually-hidden") == " in Prozent"
  end

  # User story:
  # As the operator who deletes a view's plan while a cash target is stored,
  # I want the confirm to name what stays, and the section afterwards to
  # show the figure that still steers with its own field,
  # so that I never read "actual-only" for a view that stays in target mode.
  #
  # Acceptance criteria:
  # - With a cash target stored, the confirm of "Delete plan" reads "Delete
  #   this view's plan? The view's cash target (5 %) stays and keeps
  #   steering." With none stored it keeps the sentence that is then true.
  # - After the delete the row "Cash target of the view" stands with its
  #   field at 5 and its own save, and the empty state says "The categories
  #   have no target. Cash is measured against the view's cash target: 5 %."
  # - The figure the confirm and the row show is the allocation read's after
  #   the delete: its cash row carries the same target with has_target true,
  #   and the view stays in target mode on it (story workflow, sixth rule).
  test "deleting a plan beside a cash target says what stays, and the read after it agrees",
       %{conn: conn} do
    world = cash_world()
    plan!(world)
    cash_target!(world, "0.05")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    confirm =
      view
      |> element("button[phx-click='delete_soll_plan']")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.attribute("data-confirm")

    assert confirm == [
             "Delete this view's plan? The view's cash target (5 %) stays and keeps steering."
           ]

    view |> element("button[phx-click='delete_soll_plan']", "Delete plan") |> render_click()

    refute Targets.plan_exists?(world.portfolio.id, world.tree.id, view: nil)
    assert has_element?(view, "button[phx-click='create_soll_plan']", "Create plan")

    # The row, with its field, its label, its note and its own save.
    assert has_element?(view, "#soll-view-cash-form input#soll-cash-target[value='5']")
    assert has_element?(view, "label[for='soll-cash-target']", "Cash target of the view")
    assert has_element?(view, "#soll-view-cash-form button[type='submit']", "Save cash target")

    # The row is a bar of labelled controls (the component, so the layout
    # walk measures it), its label the bar's and the field's, and the field
    # with its unit and its save one control (S37 closing act).
    assert has_element?(
             view,
             "#soll-view-cash-form .control-bar label.control-bar__label[for='soll-cash-target']",
             "Cash target of the view"
           )

    assert has_element?(
             view,
             "#soll-view-cash-form .control-bar__group .soll-view-cash__control #soll-cash-target"
           )

    assert has_element?(
             view,
             "#soll-view-cash-form .control-bar__group .soll-view-cash__control button[type='submit']"
           )

    # One sentence (open prose: a free paragraph is one sentence of at most
    # 25 words), outside the bar and inside the form.
    assert has_element?(view, "#soll-view-cash-form > #soll-view-cash-note")

    assert squish(text(view, "#soll-view-cash-note")) ==
             "Applies to every tree and every plan version of this view, " <>
               "measured against the whole portfolio."

    # The empty state says what still steers.
    assert squish(text(view, "[data-role='soll-empty-steers']")) ==
             "The categories have no target. Cash is measured against the view's cash target: 5 %."

    # The pin: the read after the action carries the figure the screen named.
    after_delete = allocation(world)
    assert after_delete.cash.has_target
    assert Decimal.equal?(after_delete.cash.target_weight, d("0.05"))
    assert Decimal.equal?(after_delete.top_level_target_sum, d("0.05"))
    assert after_delete.has_plan
    # 8 % held against the 5 % the row shows: +3 pp, measured against the whole.
    assert Decimal.equal?(after_delete.cash.drift_weight, d("0.03"))
    assert Decimal.equal?(stored_cash(world), d("0.05"))
  end

  test "without a cash target the confirm keeps its sentence and the empty state adds none",
       %{conn: conn} do
    world = cash_world()
    plan!(world)

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    assert has_element?(
             view,
             "button[phx-click='delete_soll_plan']" <>
               "[data-confirm=\"Delete this view's plan? The Wealth page falls back to actual-only for it.\"]"
           )

    view |> element("button[phx-click='delete_soll_plan']") |> render_click()

    # The sentence was true: the read after the delete has no plan at all.
    after_delete = allocation(world)
    refute after_delete.has_plan
    refute after_delete.cash.has_target

    refute has_element?(view, "[data-role='soll-empty-steers']")
    # The row is there without a plan, its field blank.
    assert has_element?(view, "#soll-view-cash-form input#soll-cash-target")

    refute has_element?(
             view,
             "#soll-view-cash-form input#soll-cash-target[value]:not([value=''])"
           )
  end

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
       %{conn: conn} do
    world = cash_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    # Without a plan: the row saves.
    assert has_element?(view, "[data-role='soll-empty']")

    html = view |> form("#soll-view-cash-form", %{"cash_target" => "5"}) |> render_submit()
    assert html =~ "Cash target of the view saved: 5 %."
    assert Decimal.equal?(stored_cash(world), d("0.05"))
    refute Targets.plan_exists?(world.portfolio.id, world.tree.id, view: nil)
    assert has_element?(view, "[data-role='soll-empty-steers']", "5 %")

    assert has_element?(
             view,
             "#soll-cash-target[aria-describedby='soll-view-cash-note']"
           )

    # The same figure again writes nothing.
    journal = journal_count()
    html = view |> form("#soll-view-cash-form", %{"cash_target" => "5.0"}) |> render_submit()
    assert html =~ "No changes to save."
    assert journal_count() == journal

    # With a plan: "Save plan" has no cash field and does not write it.
    view |> element("button[phx-click='create_soll_plan']", "Create plan") |> render_click()
    refute has_element?(view, "#soll-plan-form [name='cash_target']")
    assert has_element?(view, "#soll-plan-form button[type='submit']", "Save plan")

    view
    |> form("#soll-plan-form", %{"weights" => %{"#{world.core.id}" => "60"}})
    |> render_submit(%{"cash_target" => "40"})

    assert Decimal.equal?(stored_cash(world), d("0.05"))

    [core] = Targets.list_targets(world.portfolio.id, classification_id: world.tree.id)
    assert Decimal.equal?(core.target_weight, d("0.6"))

    # Out of range: refused, the row named, the field marked.
    html = view |> form("#soll-view-cash-form", %{"cash_target" => "150"}) |> render_submit()
    assert html =~ "Cash target: must lie between 0 and 100 %"
    assert Decimal.equal?(stored_cash(world), d("0.05"))

    assert has_element?(
             view,
             "#soll-cash-target[aria-invalid='true']" <>
               "[aria-describedby='soll-view-cash-note classifications-result-alert']"
           )

    # A blank field clears it; the plan's rows stay.
    html = view |> form("#soll-view-cash-form", %{"cash_target" => ""}) |> render_submit()
    assert html =~ "Cash target of the view cleared."
    assert stored_cash(world) == nil
    assert [_core] = Targets.list_targets(world.portfolio.id, classification_id: world.tree.id)
    refute has_element?(view, "[data-role='soll-cash-read']")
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
  test "the plan's Σ names both parts, and they are the allocation read's", %{conn: conn} do
    world = cash_world()
    plan!(world)
    cash_target!(world, "0.05")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    assert squish(text(view, "[data-role='soll-cash-read'] th")) ==
             "Cash target of the view changed above, counts here"

    assert squish(text(view, "[data-role='soll-cash-read'] td")) == "5%"
    refute has_element?(view, "[data-role='soll-cash-read'] input")

    assert squish(text(view, "[data-role='soll-sum-parts']")) ==
             "Σ Categories 95 % + cash target 5 %"

    assert squish(text(view, "[data-role='soll-sum']")) =~ ~r/^100 ?% ✓$/

    read = allocation(world)
    assert Decimal.equal?(read.deep_target_sum, d("0.95"))
    assert Decimal.equal?(read.cash.target_weight, d("0.05"))
    assert Decimal.equal?(read.top_level_target_sum, d("1"))

    # Another cash target: the row, the Σ and the read move together.
    view |> form("#soll-view-cash-form", %{"cash_target" => "2.5"}) |> render_submit()

    assert squish(text(view, "[data-role='soll-cash-read'] td")) == "2.5%"

    assert squish(text(view, "[data-role='soll-sum-parts']")) ==
             "Σ Categories 95 % + cash target 2.5 %"

    assert squish(text(view, "[data-role='soll-sum']")) =~ ~r/^97\.5 ?%$/

    read = allocation(world)
    assert Decimal.equal?(read.top_level_target_sum, d("0.975"))
    assert Decimal.equal?(read.cash.target_weight, d("0.025"))

    # Without a cash target the Σ names the categories alone.
    view |> form("#soll-view-cash-form", %{"cash_target" => ""}) |> render_submit()
    assert squish(text(view, "[data-role='soll-sum-parts']")) == "Σ Categories 95 %"
    assert Decimal.equal?(allocation(world).top_level_target_sum, d("0.95"))
  end

  # User story:
  # As the operator looking at a draft or an archived version,
  # I want the view's cash row to stay open while the version's fields are
  # locked or silent, and the Σ to keep the cash target while I type,
  # so that the one figure that is not the version's is never locked with
  # it, and a draft's sum does not lose 5 % on the first keystroke.
  #
  # Acceptance criteria:
  # - On an archived version the plan's weight fields are disabled and the
  #   cash row's field and button are not; saving there writes the view's
  #   cash target.
  # - A draft just picked shows the view's cash target in the field and the
  #   row and counts it in the Σ, without the hint about the cash field; after
  #   an input in the plan form the Σ still counts it.
  # - On the active plan an input keeps it too, and a field typed into the
  #   cash row stays typed across that input.
  test "the cash row is open on an archived version, and a draft's Σ keeps the cash target",
       %{conn: conn} do
    world = cash_world()
    plan!(world)
    cash_target!(world, "0.05")
    owner = Actor.owner_ui()

    [original] = Targets.list_plans(world.portfolio.id, classification_id: world.tree.id)
    {:ok, draft} = Targets.duplicate_plan(owner, original.id, %{name: "Plan 2027"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")

    # The draft: the view's cash target in its field, its row and the Σ, no
    # hint, and the first input keeps it in the Σ.
    view |> element("#soll-plan-picker-form") |> render_change(%{"soll_plan" => "#{draft.id}"})
    refute has_element?(view, "[data-role='soll-cash-lock-hint']")
    assert has_element?(view, "#soll-cash-target[value='5']:not([disabled])")
    assert squish(text(view, "[data-role='soll-cash-read'] td")) == "5%"
    assert squish(text(view, "[data-role='soll-sum']")) =~ ~r/^100 ?%/

    view
    |> element("#soll-plan-form")
    |> render_change(%{
      "weights" => %{
        "#{world.core.id}" => "50",
        "#{world.satellite.id}" => "",
        "#{world.one.id}" => "20",
        "#{world.two.id}" => "15"
      }
    })

    assert squish(text(view, "[data-role='soll-sum-parts']")) ==
             "Σ Categories 85 % + cash target 5 %"

    assert squish(text(view, "[data-role='soll-sum']")) =~ ~r/^90 ?%$/

    # A figure typed into the cash row and not saved stays typed across an
    # input in the plan form.
    view |> element("#soll-view-cash-form") |> render_change(%{"cash_target" => "7"})

    view
    |> element("#soll-plan-form")
    |> render_change(%{"weights" => %{"#{world.core.id}" => "51"}})

    assert has_element?(view, "#soll-cash-target[value='7']")
    # The Σ counts the stored figure until the cash row is saved.
    assert squish(text(view, "[data-role='soll-sum-parts']")) =~ "+ cash target 5 %"

    # The archived version: activate the draft, pick the original.
    {:ok, _} = Targets.activate_plan(owner, draft.id)
    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.tree.id}")
    view |> element("#soll-plan-picker-form") |> render_change(%{"soll_plan" => "#{original.id}"})

    assert has_element?(view, "[data-role='soll-archived-note']")
    assert has_element?(view, "input[name='weights[#{world.core.id}]'][disabled]")
    refute has_element?(view, "#soll-plan-form button[type='submit']")
    assert has_element?(view, "#soll-cash-target:not([disabled])")
    assert has_element?(view, "#soll-view-cash-form button[type='submit']:not([disabled])")
    assert has_element?(view, "[data-role='soll-cash-read'] td", "5%")

    html = view |> form("#soll-view-cash-form", %{"cash_target" => "10"}) |> render_submit()
    assert html =~ "Cash target of the view saved: 10 %."
    assert Decimal.equal?(stored_cash(world), d("0.1"))
    # Still on the archived version, which the save did not touch.
    assert has_element?(view, "[data-role='soll-archived-note']")
    assert has_element?(view, "[data-role='soll-cash-read'] td", "10%")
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
  test "the row is the view's: a named view saves its own, and a copy leaves it", %{conn: conn} do
    world = cash_world()
    plan!(world)
    cash_target!(world, "0.05")

    {:ok, named} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Long-term reserve and growth, both depots"})

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.tree.id}?view=#{named.id}")

    refute has_element?(view, "#soll-cash-target[value='5']")

    view |> form("#soll-view-cash-form", %{"cash_target" => "12"}) |> render_submit()

    assert Decimal.equal?(stored_cash(world, view: named.id), d("0.12"))
    assert Decimal.equal?(stored_cash(world), d("0.05"))
    assert Decimal.equal?(allocation(world, view: named.id).cash.target_weight, d("0.12"))

    # The copy from Everything: its weights come, its cash target does not.
    view
    |> element("form[phx-change='copy_soll_plan']")
    |> render_change(%{"copy_from" => "total"})

    assert has_element?(view, "input[name='weights[#{world.core.id}]'][value='60']")
    assert has_element?(view, "#soll-cash-target[value='12']")
    assert squish(text(view, "[data-role='soll-cash-read'] td")) == "12%"

    view |> form("#soll-plan-form") |> render_submit()
    assert Decimal.equal?(stored_cash(world, view: named.id), d("0.12"))
    assert Decimal.equal?(stored_cash(world), d("0.05"))
  end

  # A built-in tree has no plan section (S37 L3's note stands where it would
  # be), so the row, which belongs to the section, is not there either.
  test "a built-in tree carries no cash row", %{conn: conn} do
    world = cash_world()
    cash_target!(world, "0.05")
    :ok = Classifications.ensure_builtins()

    builtin =
      Enum.find(
        Classifications.list_classifications(),
        &(&1.built_in and &1.key == "asset_class")
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{builtin.id}")

    assert has_element?(view, "[data-role='builtin-plan-note']")
    refute has_element?(view, "#soll-view-cash-form")
  end
end
