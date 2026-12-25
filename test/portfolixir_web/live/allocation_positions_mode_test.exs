defmodule PortfolixirWeb.AllocationPositionsModeTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets

  # Board ux-design-2026-09-24/09-allocation-positions (#875), synthetic
  # figures only. 10 000 deposited; 5 units of a gold ETC at 1 000 (quoted
  # 1 000.10) and 40 of an equity at 100; 1 000 stays in cash; one more
  # security is held but filed nowhere. The plan puts 40 % on each category:
  # it allocates 80 %, so drift measures against the allocated portion
  # (ADR-0040 §2) and the gold position sits a few cents off its target.
  defp world do
    world = base_world(name: "Positionen")
    deposit!(world, "10000", ~D[2026-01-01])

    gold = create_security!(name: "Corvid Physical Test ETC", ticker: "CPT")
    kestrel = create_security!(name: "Kestrel Industrial Test NV", ticker: "KIT")
    loose = create_security!(name: "Loose Test Fund", ticker: "LTF")

    buy!(world, gold, quantity: "5", price: "1000", date: ~D[2026-01-02])
    buy!(world, kestrel, quantity: "40", price: "100", date: ~D[2026-01-02])
    buy!(world, loose, quantity: "1", price: "0.01", date: ~D[2026-01-02])
    put_quote!(gold, Date.utc_today(), "1000.1")
    put_quote!(kestrel, Date.utc_today(), "100")
    put_quote!(loose, Date.utc_today(), "0.01")

    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, commodities} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Commodities"})

    {:ok, growth} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    {:ok, _} = Classifications.assign_security(owner, gold.id, tree.id, commodities.id)
    {:ok, _} = Classifications.assign_security(owner, kestrel.id, tree.id, growth.id)

    plan!(world, tree, commodities, growth, "0.4")

    Map.merge(world, %{
      tree: tree,
      commodities: commodities,
      growth: growth,
      gold: gold,
      kestrel: kestrel
    })
  end

  defp plan!(world, tree, commodities, growth, weight) do
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{category_id: commodities.id, target_weight: weight},
        %{category_id: growth.id, target_weight: weight}
      ])
  end

  defp open(conn, w) do
    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&classification=#{w.tree.id}")
    render_async(view)
    view
  end

  defp flat_row(view, selector) do
    view
    |> element(~s([data-role="flat-positions"]))
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
  end

  defp position_row(view, name) do
    view
    |> flat_row(~s(tr[data-role="flat-position"]))
    |> Enum.find(&(Floki.text(&1) =~ name))
  end

  defp cells(row), do: row |> Floki.find("td") |> Enum.map(&(Floki.text(&1) |> String.trim()))

  # User story (#875; board 09, before/after; ADR-0023 hints, ADR-0040 §2/§3,
  # DESIGN.md D3 and Selected state):
  # As the operator working the Positions list on a phone,
  # I want every row to say only what is true — no "Sell ≈ 0.00 units", cash
  # never "Unassigned", a toggle that shows which mode is on — and the drift to
  # say what it measures against,
  # so that the worklist can be acted on without a second guess.
  #
  # Acceptance criteria:
  # - A hint whose quantity rounds to 0.00 is not shown; the row's drift stays
  #   and its Drift cell carries no hint (since #911 the hint sits in the
  #   Drift cell, under the figure). The tree shows no hint for it either.
  # - The cash row's category reads "—"; a held security filed nowhere keeps
  #   "Unassigned".
  # - The Tree/Positions toggle is the segmented control: the active option is
  #   filled (`is-active`) and pressed, the other not.
  # - A position without a drift of its own (filed nowhere, or valued at 0,
  #   #889, where the read answers none) reads "—" and stands after every row
  #   that has one, whichever way the drift sorts, with cash.
  # - With a plan allocating 80 %, the basis line's Σ carries no warning colour
  #   and adds "— drift against the allocated portion"; above 100 % the warning
  #   stays and the clause does not appear.
  test "the Positions list says only what is true", %{conn: conn} do
    w = world()

    # The fixture's premise, from the engine: the gold hint rounds to nothing.
    {:ok, allocation} = Allocation.for_portfolio(w.portfolio.id, w.tree.id, view: nil)
    [commodities] = Enum.filter(allocation.categories, &(&1.category_id == w.commodities.id))
    [gold] = commodities.positions
    assert Decimal.eq?(Decimal.round(Decimal.abs(gold.rebalance_quantity), 2), 0)
    refute Decimal.eq?(gold.rebalance_quantity, 0)
    assert allocation.drift_basis == "allocated_portion"

    view = open(conn, w)
    view |> element(~s([data-role="toggle-all-categories"])) |> render_click()

    tree_row =
      view
      |> element("#portfolio-allocation")
      |> render()
      |> Floki.parse_document!()
      |> Floki.find(~s([data-role="allocation-position"]))
      |> Enum.find(&(Floki.text(&1) =~ "Corvid"))

    assert tree_row, "the gold position is listed in the expanded tree"
    assert Floki.find(tree_row, ~s([data-role="rebalance-hint"])) == []

    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    [_name, category, _value, _weight, drift] = cells(position_row(view, "Corvid"))
    assert category =~ "Commodities"
    assert drift =~ "EUR"
    refute drift =~ "≈"

    refute view |> element(~s([data-role="flat-positions"])) |> render() =~
             ~s(class="rebalance-qty">0.00<)

    [_name, _category, _value, _weight, kestrel_drift] = cells(position_row(view, "Kestrel"))

    assert kestrel_drift =~ "Buy"

    [cash] = flat_row(view, ~s(tr[data-role="flat-cash"]))
    assert Enum.at(cells(cash), 1) == "—"
    loose = cells(position_row(view, "Loose"))
    assert Enum.at(loose, 1) =~ "Unassigned"
    assert List.last(loose) == "—"

    names = fn -> for row <- flat_row(view, "tbody tr"), do: row |> cells() |> hd() end
    drifting = ["Corvid Physical Test ETC", "Kestrel Industrial Test NV"]
    assert names.() == drifting ++ ["Loose Test Fund", "Cash"]
    view |> element(~s([data-role="flat-sort-drift"])) |> render_click()
    assert names.() == Enum.reverse(drifting) ++ ["Loose Test Fund", "Cash"]

    assert has_element?(
             view,
             ~s(.segmented-control[role="group"] .segmented-control__option.is-active[data-role="allocation-mode-flat"][aria-pressed="true"])
           )

    assert has_element?(
             view,
             ~s(.segmented-control .segmented-control__option[data-role="allocation-mode-tree"][aria-pressed="false"])
           )

    refute has_element?(
             view,
             ~s(.segmented-control__option.is-active[data-role="allocation-mode-tree"])
           )

    sum = view |> element(~s([data-role="target-sum-top-level"])) |> render()
    assert sum =~ "80.0"
    refute sum =~ "is-target-mismatch"

    assert has_element?(
             view,
             ~s([data-role="target-sum-top-level"] [data-role="drift-basis"]),
             "drift against the allocated portion"
           )

    plan!(w, w.tree, w.commodities, w.growth, "0.6")
    view = open(conn, w)
    sum = view |> element(~s([data-role="target-sum-top-level"])) |> render()
    assert sum =~ "120.0"
    assert sum =~ "is-target-mismatch"
    refute has_element?(view, ~s([data-role="drift-basis"]))
  end

  # User story (#911; Sprint 18 pick H4, board
  # ux-design-2026-10-02/04-tables-conformance ④, variant A for (a) and the
  # "after" of (c); DESIGN.md → Amendment 2026-08-22, the subject column, and
  # ADR-0040 §2):
  # As the operator working the Positions list on a phone,
  # I want a position's drift and its rebalancing hint to stay on screen
  # together, pinned at the scroller's edge, and the tree's drift ⓘ to say
  # that a plan allocating less than 100 % is measured against its
  # allocated portion,
  # so that I can act on the list without scrolling sideways and reconcile
  # the target, the actual weight and the drift.
  #
  # Acceptance criteria:
  # - (a, variant A) The worklist's Drift head carries `col-subject` and the
  #   Hint column is gone: the hint sits in the Drift cell beneath the
  #   figure, as in the tree's position rows. A row without a hint shows its
  #   drift alone, with no dash for the missing hint.
  # - (c) While `drift_basis` is `allocated_portion`, the tree's drift ⓘ adds
  #   the allocated sum and the first steered category's target as scaled
  #   for the comparison (40 % of an 80 % plan counts as 50 %); a plan over
  #   100 % measures against the full plan and the sentence is absent.
  test "the worklist pins drift and hint together, and the ⓘ names the portion",
       %{conn: conn} do
    w = world()
    view = open(conn, w)
    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    assert has_element?(
             view,
             ~s([data-role="flat-positions"] thead th.num.col-subject [data-role="flat-sort-drift"])
           )

    refute view |> element(~s([data-role="flat-positions"] thead)) |> render() =~ "Hint"

    kestrel = position_row(view, "Kestrel")
    assert length(cells(kestrel)) == 5
    [drift] = Floki.find(kestrel, "td.col-subject")
    assert Floki.text(drift) =~ "EUR"
    assert [_hint] = Floki.find(drift, ~s([data-role="rebalance-hint"]))

    [gold_drift] = Floki.find(position_row(view, "Corvid"), "td.col-subject")
    assert Floki.find(gold_drift, ~s([data-role="rebalance-hint"])) == []
    refute Floki.text(gold_drift) =~ "—"

    # The ⓘ sits on the tree's Drift head.
    view = open(conn, w)

    assert has_element?(
             view,
             ~s(#tip-soll-ist [data-role="drift-basis-tip"]),
             "The plan allocates 80.0%: each target is scaled up to that portion before the comparison, so 40.0% counts as 50.0%. The unallocated rest does not show as drift."
           )

    plan!(w, w.tree, w.commodities, w.growth, "0.6")
    view = open(conn, w)
    assert has_element?(view, "#tip-soll-ist")
    refute has_element?(view, ~s([data-role="drift-basis-tip"]))
  end

  # The basis clause in the page's language.
  test "the drift's basis clause is German on a German page", %{conn: conn} do
    w = world()

    conn =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

    view = open(conn, w)

    assert has_element?(
             view,
             ~s([data-role="drift-basis"]),
             "Abweichung gegen den verteilten Anteil"
           )

    # #911 (c): the ⓘ's sentence, in the board's German.
    assert has_element?(
             view,
             ~s([data-role="drift-basis-tip"]),
             "Der Plan verteilt 80,0%: Jedes Soll wird vor dem Vergleich auf diesen Anteil hochgerechnet, 40,0% zählen als 50,0%. Der unverteilte Rest erscheint nicht als Abweichung."
           )
  end

  # User story (#911 (c); ADR-0040, amendment of 2026-12-05, point 4; S37 A2):
  # As the operator whose plan for a tree steers only the cash share,
  # I want the screen to scale nothing and to say nothing about scaling,
  # so that it never names a portion no category target is measured
  # against.
  #
  # Acceptance criteria:
  # - A tree without category targets under a 10 % cash target compares
  #   the cash row with the stored 10 %; no target is scaled, so the read's
  #   drift_basis is full_plan, the Σ carries no "drift against the
  #   allocated portion" and the ⓘ no portion sentence. (Until Sprint 37
  #   the ⓘ said "The plan allocates 10.0%: each target is scaled up to
  #   that portion", while the cash target was divided by itself.)
  test "a plan steering only cash scales nothing and names no portion",
       %{conn: conn} do
    w = world()
    owner = Actor.owner_ui()
    {:ok, region} = Classifications.create_classification(owner, %{name: "Region"})

    {:ok, europe} =
      Classifications.create_category(owner, %{classification_id: region.id, name: "Europe"})

    {:ok, _} = Classifications.assign_security(owner, w.gold.id, region.id, europe.id)
    :ok = Targets.set_cash_target(owner, w.portfolio.id, "0.1")

    {:ok, allocation} = Allocation.for_portfolio(w.portfolio.id, region.id)
    assert allocation.drift_basis == "full_plan"

    assert Decimal.equal?(
             allocation.cash.drift_weight,
             Decimal.sub(allocation.cash.actual_weight, Decimal.new("0.1"))
           )

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&classification=#{region.id}")
    render_async(view)

    assert has_element?(view, ~s([data-role="target-sum-top-level"]), "10.0%")
    assert has_element?(view, "#tip-soll-ist")
    refute has_element?(view, ~s([data-role="drift-basis"]))
    refute has_element?(view, ~s([data-role="drift-basis-tip"]))
  end

  # User story (S37 A2, #1484; ADR-0040, amendment of 2026-12-05, points 4
  # to 6):
  # As the operator whose plan is short of 100 % and carries a cash target,
  # I want the drift ⓘ to say that the category targets fill what the cash
  # target leaves and that the cash target is compared as entered, with the
  # worked figure the read itself serves,
  # so that the target, the actual weight and the drift reconcile.
  #
  # Acceptance criteria:
  # - 40 % on each of two categories and a 10 % cash target (Σ 90 %): the
  #   ⓘ names 90.0 % and the 10.0 % of it that is the cash target, and
  #   works 40.0 % as 45.0 % (0.4 × 0.9 / 0.8), the first steered row's
  #   drift_target_weight of the allocation read.
  # - The same sentence in German on a German page.
  test "the ⓘ of a short plan with a cash target says what the categories fill",
       %{conn: conn} do
    w = world()
    :ok = Targets.set_cash_target(Actor.owner_ui(), w.portfolio.id, "0.1")

    {:ok, allocation} = Allocation.for_portfolio(w.portfolio.id, w.tree.id)
    assert allocation.drift_basis == "allocated_portion"
    [first | _] = allocation.categories
    assert Decimal.equal?(first.drift_target_weight, Decimal.new("0.45"))
    assert Decimal.equal?(allocation.cash.drift_target_weight, Decimal.new("0.1"))

    view = open(conn, w)

    assert has_element?(
             view,
             ~s(#tip-soll-ist [data-role="drift-basis-tip"]),
             "The plan allocates 90.0%, 10.0% of it as the cash target: each category and position target is scaled up to fill what the cash target leaves before the comparison, so 40.0% counts as 45.0%. The cash target is compared as entered. The unallocated rest does not show as drift."
           )

    conn =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

    assert has_element?(
             open(conn, w),
             ~s([data-role="drift-basis-tip"]),
             "Der Plan verteilt 90,0%, davon 10,0% als Cash-Ziel: Jedes Kategorie- und Positions-Soll wird vor dem Vergleich auf das hochgerechnet, was das Cash-Ziel übrig lässt, 40,0% zählen als 45,0%. Das Cash-Ziel wird wie eingegeben verglichen. Der unverteilte Rest erscheint nicht als Abweichung."
           )
  end

  # User story (#875, Lane C review round DC-C2; board 09 ④, DESIGN.md →
  # {components.selected-segment}):
  # As the operator moving through Allocation with the keyboard,
  # I want the Tree / Positions toggle to show which option has the focus,
  # so that tabbing to "Positions" is not a step into nothing.
  #
  # Acceptance criteria:
  # - The group does not clip its options: no `overflow: hidden`, which cut
  #   the outset ring off at the track's edge (Positions, next to the filled
  #   Tree, showed no focus at all).
  # - The outer options round their own outer corners, so the active fill
  #   still follows the track's radius without the clip.
  # - Focus stays the 2 px accent outline at a 2 px offset (board 09 ④,
  #   DESIGN.md: at least 2 px wherever the option's own fill is the accent),
  #   and the focused option paints above its neighbours.
  test "the segmented toggle's focus ring is not clipped by its track" do
    app_css = File.read!("priv/static/app.css")

    [group] = Regex.run(~r/\n\.segmented-control \{[^}]*\}/s, app_css)
    refute group =~ "overflow: hidden"
    assert group =~ "border-radius: var(--radius-md)"

    assert app_css =~
             ~r/\.segmented-control__option:first-child \{[^}]*border-start-start-radius: calc\(var\(--radius-md\) - 1px\);[^}]*border-end-start-radius: calc\(var\(--radius-md\) - 1px\);/s

    assert app_css =~
             ~r/\.segmented-control__option:last-child \{[^}]*border-start-end-radius: calc\(var\(--radius-md\) - 1px\);[^}]*border-end-end-radius: calc\(var\(--radius-md\) - 1px\);/s

    [focus] = Regex.run(~r/\.segmented-control__option:focus-visible \{[^}]*\}/s, app_css)
    assert focus =~ "outline: 2px solid var(--color-accent)"
    assert focus =~ "outline-offset: 2px"
    assert focus =~ "position: relative"
    assert focus =~ "z-index: 1"
  end

  # User story (the Sprint 16 closing act, UAT-10; DESIGN.md: a name wraps):
  # As the operator reading the rebalancing worklist on a phone,
  # I want a long security name to wrap inside its column,
  # so that the category and the figures are not all pushed off-screen by
  # one catalogue name on a single line.
  #
  # Acceptance criteria:
  # - Under 560 px, where every table keeps its cells on one line, the
  #   worklist's name column has a fixed share and wraps inside it.
  #   (Measured on the review seed at 390 px: the name column 377 → 144 px,
  #   the category head from 394 px, off-screen, to 161 px.)
  # - The rule may be shared with other selectors (the allocation tree's
  #   position names since the Sprint 21 γ closing act, DD-S4): the pin
  #   reads the worklist's selector wherever it sits in the rule's list.
  test "the worklist's security names wrap under 560 px" do
    app_css = File.read!("priv/static/app.css")

    assert app_css =~
             ~r/@media \(max-width: 560px\) \{\s*(?:[^{\n]+,\s*)*\.drift-table\[data-role="flat-positions"\] td:first-child(?:,\s*[^{\n]+)* \{[^}]*width: 9rem;[^}]*white-space: normal;/s
  end

  # User story (Sprint 37 closing act, A; ADR-0023, amendment of
  # 2026-12-05, point 4; #1518):
  # As the operator hovering or tapping the allocation sunburst,
  # I want a segment whose category the plan does not name to carry no
  # target, as its table row prints a dash,
  # so that the centre does not read "target 0.0 %" for a category I never
  # gave a target, while a target I typed as 0 % still reads as one.
  #
  # Acceptance criteria:
  # - A category segment carries `data-target` and `phx-value-target` where
  #   its row has a target (`has_target`), a stored 0 % included, and
  #   neither attribute where it has none; without a plan no segment
  #   carries one.
  # - The tapped segment's centre names a target only where one is stored.
  describe "the sunburst names a target only where the plan stores one (S37 closing act, A)" do
    # Core 100 %, held at 92 %; Legacy held at 8 %.
    defp legacy_world(plan) do
      world = base_world(name: "Sunburst")
      deposit!(world, "1000", ~D[2026-01-01])

      core = create_security!(name: "Core Test Fund", ticker: "CTF")
      legacy = create_security!(name: "Legacy Test Fund", ticker: "LGF")
      buy!(world, core, quantity: "10", price: "92", date: ~D[2026-01-02])
      buy!(world, legacy, quantity: "10", price: "8", date: ~D[2026-01-02])
      put_quote!(core, Date.utc_today(), "92")
      put_quote!(legacy, Date.utc_today(), "8")

      owner = Actor.owner_ui()
      {:ok, tree} = Classifications.create_classification(owner, %{name: "Steering"})

      {:ok, core_category} =
        Classifications.create_category(owner, %{classification_id: tree.id, name: "Core"})

      {:ok, legacy_category} =
        Classifications.create_category(owner, %{classification_id: tree.id, name: "Legacy"})

      {:ok, _} = Classifications.assign_security(owner, core.id, tree.id, core_category.id)
      {:ok, _} = Classifications.assign_security(owner, legacy.id, tree.id, legacy_category.id)

      rows =
        case plan do
          :none ->
            []

          :core_only ->
            [%{category_id: core_category.id, target_weight: "1"}]

          :legacy_zero ->
            [
              %{category_id: core_category.id, target_weight: "1"},
              %{category_id: legacy_category.id, target_weight: "0"}
            ]
        end

      if rows != [],
        do: {:ok, _} = Targets.set_targets(owner, world.portfolio.id, tree.id, rows)

      Map.put(world, :tree, tree)
    end

    defp segment(view, name) do
      [segment] =
        view
        |> element("#portfolio-allocation")
        |> render()
        |> Floki.parse_document!()
        |> Floki.find(~s(path.sunburst-seg[data-label="#{name}"]))

      segment
    end

    defp centre_sub(view) do
      view
      |> element(~s([data-role="sunburst-centre"] .sunburst-centre__sub))
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()
      |> String.trim()
    end

    test "a held category the plan does not name carries no target on its segment", %{conn: conn} do
      view = open(conn, legacy_world(:core_only))

      legacy = segment(view, "Legacy")
      assert Floki.attribute(legacy, "data-percent") == ["8.0"]
      assert Floki.attribute(legacy, "data-target") == []
      assert Floki.attribute(legacy, "phx-value-target") == []

      core = segment(view, "Core")
      assert Floki.attribute(core, "data-target") == ["100.0"]
      assert Floki.attribute(core, "phx-value-target") == ["100.0"]

      view |> element(~s(path.sunburst-seg[data-label="Legacy"])) |> render_click()
      assert centre_sub(view) == "8.0 %"

      view |> element(~s(path.sunburst-seg[data-label="Core"])) |> render_click()
      assert centre_sub(view) == "92.0 % · target 100.0 %"
    end

    test "a stored 0 % is a target on its segment", %{conn: conn} do
      view = open(conn, legacy_world(:legacy_zero))

      legacy = segment(view, "Legacy")
      assert Floki.attribute(legacy, "data-target") == ["0.0"]
      assert Floki.attribute(legacy, "phx-value-target") == ["0.0"]

      view |> element(~s(path.sunburst-seg[data-label="Legacy"])) |> render_click()
      assert centre_sub(view) == "8.0 % · target 0.0 %"
    end

    test "without a plan no segment carries a target", %{conn: conn} do
      view = open(conn, legacy_world(:none))

      for name <- ["Core", "Legacy"] do
        assert Floki.attribute(segment(view, name), "data-target") == [], name
      end
    end
  end

  # User story:
  # As the operator reading an allocation that holds import debris,
  # I want a category the plan does not name to stay in the table when an
  # oversold holding takes its value below zero,
  # so that I find the debris and the healthy holding beside it, while the
  # sunburst stays a picture of what can be drawn.
  #
  # Acceptance criteria:
  # - The table lists the category with its negative value, and expanded its
  #   positions, the oversold one with its "negative quantity" chip.
  # - The sunburst and its legend draw neither the category nor its holdings,
  #   and the next category starts at twelve o'clock, as without it.
  # - Where the whole total is below zero, no slice and no legend entry is
  #   drawn: a share of it says nothing.
  describe "a category an oversold holding takes below zero" do
    # Satellites holds Sound Co., 10 at 50, beside `oversold` shares of
    # Doomed Co. at 40 that left a depot which never held them; Core holds
    # `core` at 100. The deposit leaves `cash`.
    defp debris_world(oversold, core, cash) do
      world = base_world(name: "Debris")
      deposit!(world, Integer.to_string(500 + core * 100 + cash), ~D[2026-01-01])

      sound = create_security!(name: "Sound Co.", ticker: "SND")
      doomed = create_security!(name: "Doomed Co.", ticker: "DOOM")
      fund = create_security!(name: "Core Test Fund", ticker: "CTF")
      buy!(world, sound, quantity: "10", price: "50", date: ~D[2026-01-02])
      buy!(world, fund, quantity: Integer.to_string(core), price: "100", date: ~D[2026-01-02])
      put_quote!(sound, Date.utc_today(), "50")
      put_quote!(doomed, Date.utc_today(), "40")
      put_quote!(fund, Date.utc_today(), "100")

      owner = Actor.owner_ui()

      {:ok, _} =
        Ledger.create_transaction(owner, %{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          security_id: doomed.id,
          type: "outbound_delivery",
          date: ~D[2026-01-03],
          quantity: Integer.to_string(oversold),
          currency_code: "EUR"
        })

      {:ok, tree} = Classifications.create_classification(owner, %{name: "Steering"})

      for {name, securities} <- [{"Satellites", [sound, doomed]}, {"Core", [fund]}] do
        {:ok, category} =
          Classifications.create_category(owner, %{classification_id: tree.id, name: name})

        for security <- securities do
          {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)
        end
      end

      Map.put(world, :tree, tree)
    end

    defp allocation_html(view) do
      view |> element("#portfolio-allocation") |> render() |> Floki.parse_document!()
    end

    defp category_values(html) do
      for row <- Floki.find(html, ~s(tr[data-role="allocation-category"])) do
        {row |> Floki.attribute("data-name") |> hd(), row |> cells() |> Enum.at(1)}
      end
    end

    defp drawn(html),
      do: html |> Floki.find("path.sunburst-seg") |> Floki.attribute("data-label")

    defp legend(html),
      do: html |> Floki.find(".donut-legend .legend-name") |> Enum.map(&Floki.text/1)

    test "stays in the table and out of the picture", %{conn: conn} do
      # 500 − 520 = −20 beside 2 000 and 500 cash.
      view = open(conn, debris_world(13, 20, 500))
      view |> element(~s([data-role="toggle-all-categories"])) |> render_click()
      html = allocation_html(view)

      assert category_values(html) == [{"Satellites", "-20.00"}, {"Core", "2,000.00"}]

      marked =
        for row <- Floki.find(html, ~s(tr[data-role="allocation-position"])) do
          {row |> Floki.find(~s([data-role="position-name"])) |> Floki.text(),
           Floki.find(row, ~s([data-role="negative-holding"])) != []}
        end

      assert marked == [{"Sound Co.", false}, {"Doomed Co.", true}, {"Core Test Fund", false}]

      assert drawn(html) == ["Core", "Cash", "Core Test Fund"]
      assert legend(html) == ["Core", "Cash"]

      # Twelve o'clock is the middle of the figure's 140 units.
      assert ["M 70.0 " <> _] = view |> segment("Core") |> Floki.attribute("d")
    end

    test "draws nothing where the whole total is below zero", %{conn: conn} do
      # 500 − 1 200 = −700 beside 400: the total is −300.
      html = conn |> open(debris_world(30, 4, 0)) |> allocation_html()

      assert category_values(html) == [{"Satellites", "-700.00"}, {"Core", "400.00"}]
      assert drawn(html) == []
      assert legend(html) == []
    end
  end
end
