defmodule PortfolixirWeb.ClassificationsPositionTargetsTest do
  # The position rows of the plan editor: a security's target typed under its
  # category, whose own weight follows them. The rules of a save are
  # `Targets.edit_plan/5`'s (test/portfolixir/portfolios/targets_edit_plan_test);
  # how a refusal is shown is classifications_plan_save_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.Assertions, only: [assert_decimal: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      category!: 2,
      category!: 3,
      create_security!: 1,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ClassificationPage,
    only: [answer: 2, save_plan: 2, stored_plan: 2, stored_plan: 3, type_plan: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Targets

  # The tree "Strategy" with an empty plan: Equity with Nordic Timber and
  # Helios Solar, Bonds with one bond.
  setup do
    world = base_world()
    tree = tree!("Strategy")
    equity = category!(tree, "Equity")
    bonds = category!(tree, "Bonds")
    {:ok, _plan} = Targets.ensure_plan(Actor.owner_ui(), world.portfolio.id, tree.id)

    Map.merge(world, %{
      tree: tree,
      equity: equity,
      bonds: bonds,
      timber: filed!("Nordic Timber", equity),
      solar: filed!("Helios Solar", equity),
      bond: filed!("Placeholder Bond 2031", bonds)
    })
  end

  defp filed!(name, category) do
    security = create_security!(name: name, ticker: nil)
    assign!(security, category)
    security
  end

  defp open_tree(conn, tree, query \\ ""),
    do: open(conn, "/classifications/#{tree.id}" <> query)

  defp toggle(page, category),
    do: page |> element("#soll-positions-toggle-#{category.id}") |> render_click()

  defp weight(category), do: "#soll-weight-#{category.id}"
  defp position(category, security), do: "#soll-position-#{category.id}-#{security.id}"

  # The "Σ positions" shown in place of a category's field; none without one.
  defp position_sum(page, category), do: texts(page, "#soll-position-sum-#{category.id}")

  # Whether a category's position rows are open, and the toggle says so.
  defp open?(page, category) do
    rows = "tr.soll-row--position[data-category='#{category.id}']"
    expanded = attribute(page, "#soll-positions-toggle-#{category.id}", "aria-expanded")
    {expanded, page |> document() |> Floki.find(rows <> "[hidden]") |> Enum.empty?()}
  end

  # The fields marked as refused.
  defp marked(page) do
    invalid = "#soll-plan-form [aria-invalid='true']"
    page |> document() |> Floki.find(invalid) |> Floki.attribute("id") |> Enum.map(&("#" <> &1))
  end

  # User story (#481 rescoped, pick F2-A of board 02-position-soll-entry):
  # As the operator steering single positions,
  # I want to enter a position's target in the same plan form as the
  # categories,
  # so that the Wealth page's hint to "align the position targets on the
  # Classifications page" points at a field that exists.
  #
  # Acceptance criteria:
  # - Each category with assigned securities offers "Positions (n)"; closed
  #   at first, its rows are inputs of the same form: one save, one live Σ.
  # - Once a position under a category carries a target, the category's input
  #   becomes the read-only "Σ positions" (ADR-0030 §2), and the Σ counts it
  #   and the view's cash target.
  # - Saving writes the position rows, and the category's row follows their
  #   sum, so a stored category weight that disagreed no longer conflicts.
  test "position targets are entered inline and the category follows them",
       %{conn: conn, tree: tree, equity: equity, bonds: bonds} = world do
    # A category weight stored before any position target, now superseded.
    put_targets!(world, [{equity, "0.5"}])
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, "0.1")

    page = open_tree(conn, tree)
    toggle = "#soll-positions-toggle-#{equity.id}"
    assert text(page, toggle) == "Positions (2)"
    assert open?(page, equity) == {"false", false}
    toggle(page, equity)
    assert open?(page, equity) == {"true", true}

    typed = [{bonds, "30"}, {equity, world.timber, "8"}, {equity, world.solar, "52"}]
    type_plan(page, typed)
    assert position_sum(page, equity) == ["60"]
    refute has_element?(page, weight(equity))
    assert text(page, "[data-role='soll-sum']") == "100% ✓"

    save_plan(page, typed)

    assert stored_plan(world, tree) == %{
             "Equity" => "0.6",
             {"Equity", "Nordic Timber"} => "0.08",
             {"Equity", "Helios Solar"} => "0.52",
             "Bonds" => "0.3"
           }
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want the plan editor's "Σ positions" of a category held against the
  # position targets the agent reads after the save,
  # so that the sum the editor computes and the stored plan cannot drift
  # apart unnoticed.
  #
  # Acceptance criteria (the registry row
  # `classifications_live.ex position_sum/2` in
  # page_figures_have_a_twin_test.exs):
  # - Period: none; the plan as saved (view Everything).
  # - Equity's two positions saved at 8.25 % and 51.5 %; the reopened
  #   editor's "Σ positions" for Equity equals GET
  #   /api/v1/portfolios/:id/position_targets position_targets[] target_weight
  #   of Equity's rows summed, and that read's effective_targets[] position_sum
  #   for Equity, each a fraction read in percent (× 100).
  test "the category's position sum is the position targets read, summed",
       %{conn: conn, tree: tree, equity: equity} = world do
    typed = [{equity, world.timber, "8.25"}, {equity, world.solar, "51.5"}]
    conn |> open_tree(tree) |> save_plan([{world.bonds, "30"} | typed])

    data =
      api_data(
        "/api/v1/portfolios/#{world.portfolio.id}/position_targets?classification_id=#{tree.id}"
      )

    in_equity = &Enum.filter(data[&1], fn row -> row["category_id"] == equity.id end)
    weights = Enum.map(in_equity.("position_targets"), & &1["target_weight"])
    assert length(weights) == 2
    summed = Enum.reduce(weights, Decimal.new(0), &Decimal.add/2)
    [effective] = in_equity.("effective_targets")

    assert [shown] = conn |> open_tree(tree) |> position_sum(equity)
    assert shown == "59.75"
    assert_decimal(Decimal.mult(summed, 100), shown)
    assert_decimal(Decimal.mult(effective["position_sum"], 100), shown)
  end

  # User story (#481, the distinction the plan pins):
  # As the operator clearing a position's target,
  # I want an empty field to mean "no position target", never zero,
  # so that clearing a field returns the steering to the category instead of
  # pinning the position at 0 %, which would change the roll-up.
  #
  # Acceptance criteria:
  # - Rows that carry a target are open when the page opens.
  # - A stored row whose input is cleared is deleted, not set to zero; "0" is
  #   a target of zero and is stored as one.
  # - With no position target left the category's field returns, empty: the
  #   row that only followed their sum is gone, too.
  test "an empty position input means no position target, and 0 means zero",
       %{conn: conn, tree: tree, equity: equity, timber: timber, solar: solar} = world do
    put_targets!(world, [{equity, timber, "0.08"}, {equity, solar, "0.52"}])

    page = open_tree(conn, tree)
    assert open?(page, equity) == {"true", true}

    save_plan(page, [{equity, timber, ""}, {equity, solar, "0"}])
    assert stored_plan(world, tree) == %{"Equity" => "0", {"Equity", "Helios Solar"} => "0"}
    assert position_sum(page, equity) == ["0"]

    save_plan(page, [{equity, timber, ""}, {equity, solar, ""}])
    assert stored_plan(world, tree) == %{}
    assert position_sum(page, equity) == []
    assert attribute(page, weight(equity), "value") == ""
  end

  # Hidden, not removed: a collapsed row still submits its value, so
  # collapsing can never read as clearing.
  test "collapsing a category keeps its position inputs in the form",
       %{conn: conn, tree: tree, equity: equity, timber: timber} = world do
    put_targets!(world, [{equity, timber, "0.08"}])
    stored = stored_plan(world, tree)

    page = open_tree(conn, tree)
    toggle(page, equity)
    assert open?(page, equity) == {"false", false}
    assert attribute(page, position(equity, timber), "value") == "8"

    save_plan(page, [{world.bonds, "30"}])
    assert stored_plan(world, tree) == Map.put(stored, "Bonds", "0.3")
  end

  # Acceptance criteria (closing act):
  # - A security filed elsewhere since its target was stored leaves a stale
  #   row. Sent back unchanged it does not block the plan; changed, it is
  #   refused with its reason.
  # - A security filed under a sub-category has a row there and under the
  #   parent that carries its stored target. A second target is refused.
  # - The refusal names the security and marks the stale row's field, and
  #   changes nothing: a position cleared in the same save is still there.
  test "a position target that cannot be stored is refused by the security's name",
       %{conn: conn, tree: tree, equity: equity, timber: timber, solar: solar} = world do
    nordics = category!(tree, "Nordics", parent_id: equity.id)
    put_targets!(world, [{equity, timber, "0.08"}, {equity, solar, "0.2"}])
    before = stored_plan(world, tree)

    for {moved_to, changed, refusal, marked} <- [
          {world.bonds, {equity, timber, "9"},
           "Nordic Timber no longer sits under Equity — clear its position target there",
           [position(equity, timber)]},
          {nordics, {nordics, timber, "5"},
           "Nordic Timber already carries a position target under another category", []}
        ] do
      assign!(timber, moved_to)
      page = open_tree(conn, tree)

      save_plan(page, [{equity, timber, "8"}, {equity, solar, "20"}])
      assert {refusal, answer(page, "status")} == {refusal, "No changes to save."}

      save_plan(page, [changed, {equity, solar, ""}])
      assert answer(page, "alert") == refusal
      assert {refusal, marked(page)} == {refusal, marked}
      assert {refusal, stored_plan(world, tree)} == {refusal, before}
    end
  end

  # User story (#467; closing act, UAT persona):
  # As a maintainer building a view's plan from scratch,
  # I want to copy another view's plan for the same tree,
  # so that I start from an existing plan instead of entering it again.
  #
  # Acceptance criteria:
  # - A view without a plan says so, whatever plan another view has.
  # - "Copy from another view…" fills its editor with the source's category
  #   weights and position targets, the position rows open.
  # - Saving writes both into this view's plan; the source keeps its own.
  test "copying a plan from another view carries its position targets",
       %{conn: conn, tree: tree, equity: equity, timber: timber, solar: solar} = world do
    put_targets!(world, [
      {equity, "0.3"},
      {world.bonds, "0.7"},
      {equity, timber, "0.1"},
      {equity, solar, "0.2"}
    ])

    source = stored_plan(world, tree)
    assert map_size(source) == 4
    view = view!("Stocks", :all)

    page = open_tree(conn, tree, "?view=#{view.id}")
    assert text(page, "button[phx-click='create_soll_plan']") == "Create plan"
    refute has_element?(page, "#soll-plan-form")

    page |> element("#soll-copy-form-empty") |> render_change(%{"copy_from" => "total"})
    assert attribute(page, weight(world.bonds), "value") == "70"
    assert attribute(page, position(equity, timber), "value") == "10"
    assert open?(page, equity) == {"true", true}

    save_plan(page, [])
    assert stored_plan(world, tree, view: view.id) == source
    assert stored_plan(world, tree) == source
  end

  # The hint "children Σ" beside a category's field, and whether it is flagged.
  defp child_hint(page, category) do
    [row] =
      page
      |> document()
      |> Floki.find("#soll-plan-form tr.soll-row")
      |> Enum.filter(&(Floki.find(&1, weight(category)) != []))

    hint = "[data-role='soll-child-hint']"
    {text(row, hint), "is-target-mismatch" in classes(row, hint)}
  end

  # The plan of a nested tree: Growth 60 % over Core, steered by two
  # positions (15 % and 10 %), and Platforms (35 %); Stability 30 % over
  # Govies (20 %) and Gold (10 %).
  defp nested!(world) do
    tree = tree!("Nested")
    growth = category!(tree, "Growth")
    core = category!(tree, "Core market", parent_id: growth.id)
    platforms = category!(tree, "Platforms", parent_id: growth.id)
    stability = category!(tree, "Stability")
    govies = category!(tree, "Govies", parent_id: stability.id)
    gold = category!(tree, "Gold", parent_id: stability.id)
    kestrel = filed!("Kestrel Industrial", core)
    meridian = filed!("Meridian Global ETF", core)

    put_targets!(world, [
      {growth, "0.60"},
      {platforms, "0.35"},
      {core, meridian, "0.15"},
      {core, kestrel, "0.10"},
      {stability, "0.30"},
      {govies, "0.20"},
      {gold, "0.10"}
    ])

    %{tree: tree, growth: growth, core: core, stability: stability, kestrel: kestrel}
  end

  # User story (#874; board ux-design-2026-09-24/08-classification-detail,
  # "#874"; DESIGN.md → the plan editor, #467's per-parent hint):
  # As the operator editing a nested plan,
  # I want each parent's "children Σ" to stay on screen and follow my typing,
  # so that Growth at 65 % over children adding up to 60 % is flagged while I
  # type, not only after "Save plan".
  #
  # Acceptance criteria:
  # - On load and on every change the hint counts each child with the weight
  #   it steers by: one that follows its position targets with their sum
  #   (ADR-0030 §2).
  # - A changed parent's weight keeps its hint and flags the mismatch; a
  #   parent nobody touched keeps its hint too.
  # - A changed position target under a child moves the parent's hint.
  test "the children Σ hint stays live while the plan is edited", %{conn: conn} = world do
    %{growth: growth, stability: stability} = nested = nested!(world)
    page = open_tree(conn, nested.tree)

    for {row, typed, in_growth} <- [
          {"loaded", nil, {"children Σ 60%", false}},
          {"the parent's weight", [{growth, "65"}], {"children Σ 60%", true}},
          {"a child's position", [{growth, "60"}, {nested.core, nested.kestrel, "15"}],
           {"children Σ 65%", true}}
        ] do
      if typed, do: type_plan(page, typed)
      assert {row, child_hint(page, growth)} == {row, in_growth}
      assert {row, child_hint(page, stability)} == {row, {"children Σ 30%", false}}
    end
  end

  # User story (Sprint 26 closing act, design critic on P1):
  # As the operator who switched the privacy mode on before sharing my
  # screen,
  # I want the plan editor to keep its percentages,
  # so that the plan stays readable: a target weight is no amount.
  test "the plan editor's sums stay with the privacy mode on", %{conn: conn} = world do
    %{growth: growth} = nested = nested!(world)

    page =
      conn |> put_preference_cookie("portfolixir_privacy", "on") |> open_tree(nested.tree)

    assert has_element?(page, "#privacy-mode[data-privacy-mode='on']")

    assert child_hint(page, growth) == {"children Σ 60%", false}
    assert position_sum(page, nested.core) == ["25"]
    assert text(page, "[data-role='soll-sum']") == "90%"
    assert text(page, "[data-role='soll-remainder']") == "10%"
  end
end
