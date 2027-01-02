defmodule PortfolixirWeb.DashboardAllocationPlanTest do
  # „Allokation“ on the starter „Allokation & Ziele“ beside a plan (ADR-0023,
  # ADR-0040): the target and the drift of each category, the drift and the
  # hint of each position, in the tree and in the list of single positions, and
  # what the section finds in the plan. A figure is the allocation route's.
  #
  # What the section says for a given read, the sentences of the drift's basis
  # in both languages among them, is dashboard/widgets/allocation_test.exs, the
  # order of the list dashboard_allocation_widgets_test.exs, and how the
  # Overview reads a target of 0 % dashboard_drift_widgets_test.exs. That „Daten
  # als Tabelle“ stays open across a patch is measured in
  # test/browser/section_widgets_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [element: 2, has_element?: 2, render_click: 1]

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, money: 1, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  @legacy "tr[data-role='allocation-category'][data-name='Legacy']"

  # The category `name` as the allocation route answers it, its positions in it.
  defp category_read(world, tree, name) do
    "/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{tree.id}"
    |> api_data()
    |> Map.fetch!("categories")
    |> Enum.find(&(&1["name"] == name))
  end

  defp click(view, role), do: view |> element("[data-role='#{role}']") |> render_click()

  # Hides the categories closer than 5 pp to their target.
  defp from_five_points(view),
    do: view |> element("[data-role='drift-chip'][phx-value-pp='5']") |> render_click()

  # The cells of the one listed `role` row that names `security`.
  defp cells(view, role, security) do
    [row] =
      for row <- view |> document() |> Floki.find("tr[data-role='#{role}']"),
          text(row, "td:first-child [data-role='position-name']") == security,
          do: row

    texts(row, "td")
  end

  # What the sunburst says of a category: the target its segment carries, for
  # the pointer and for the tap, and the centre's line once it is tapped.
  defp segment(view, name) do
    path = "path.sunburst-seg[data-label='#{name}']"
    targets = for key <- ~w(data-target phx-value-target), do: attribute(view, path, key)
    view |> element(path) |> render_click()
    {targets, text(view, "[data-role='sunburst-centre'] .sunburst-centre__sub")}
  end

  # Core 50 % and Satellite 50 %, each held at 46 %; Legacy held at 8 %, with
  # the target `legacy_target` names: "0" stores a target of 0 %, nil leaves the
  # category out of the plan. 1000 deposited and spent, so no cash is left.
  # Answers the route's Legacy.
  defp legacy!(legacy_target) do
    world = base_world()
    deposit!(world, "1000", day(-30))
    tree = tree!("Strategy")

    [core, satellite, legacy] =
      for {name, price} <- [{"Core", "46"}, {"Satellite", "46"}, {"Legacy", "8"}] do
        category = category!(tree, name)
        security = create_security!(name: "#{name} Test Fund", ticker: nil)
        assign!(security, category)
        buy!(world, security, quantity: "10", price: price, date: day(-29))
        put_quote!(security, day(0), price)
        category
      end

    targets = [{core, "0.5"}, {satellite, "0.5"}]
    put_targets!(world, targets ++ if(legacy_target, do: [{legacy, legacy_target}], else: []))
    category_read(world, tree, "Legacy")
  end

  # User story (ADR-0023, amendment of 2026-12-05):
  # As the operator who typed 0 % for a category I still hold,
  # I want the allocation to show that target and how far I am from it,
  # so that a holding I decided to wind down reads as off target, not as a
  # category the plan forgot.
  test "a stored 0 % is shown as a target with its drift", %{conn: conn} do
    legacy = legacy!("0")

    assert %{"has_target" => true, "drift_weight" => "0.08", "drift_value" => "80"} = legacy
    assert [%{"rebalance_quantity" => "10", "drift_value" => drift}] = legacy["positions"]

    view = open(conn, starter_path!("allocation_targets"))

    assert texts(view, "#{@legacy} td") ==
             ["▸ Legacy", "80.00", "8.0%", "0.0%", money(legacy["drift_value"]) <> " EUR"]

    assert segment(view, "Legacy") == {["0.0%", "0.0%"], "8.0% · target 0.0%"}

    from_five_points(view)
    assert text(view, "[data-role='drift-filter-summary']") =~ "Showing 1 of 3 categories"
    assert texts(view, "tr[data-role='allocation-category'] td:first-child") == ["▸ Legacy"]

    click(view, "toggle-all-categories")

    assert List.last(cells(view, "allocation-position", "Legacy Test Fund")) ==
             money(drift) <> " EUR Sell ≈ 10.00 units"
  end

  # User story (ADR-0023, amendment of 2026-12-05):
  # As the operator holding a category my plan does not name,
  # I want the allocation to print no drift and no hint for it, and to say why,
  # so that I am never told to sell a holding the plan leaves alone.
  test "a category the plan does not name has a dash and no hint", %{conn: conn} do
    legacy = legacy!(nil)

    assert %{"has_target" => false, "drift_weight" => nil, "drift_value" => nil} = legacy
    assert [%{"drift_value" => nil, "rebalance_quantity" => nil}] = legacy["positions"]

    view = open(conn, starter_path!("allocation_targets"))

    # A dash is hidden from a screen reader, which hears the reason.
    assert texts(view, "#{@legacy} td") ==
             ["▸ Legacy", "80.00", "8.0%", "— No target", "— No drift: the plan sets no target"]

    assert texts(view, "#{@legacy} td.num [aria-hidden='true']") == ["—", "—"]

    assert segment(view, "Legacy") == {[nil, nil], "8.0%"}
    assert segment(view, "Core") == {["50.0%", "50.0%"], "46.0% · target 50.0%"}

    click(view, "toggle-all-categories")
    assert List.last(cells(view, "allocation-position", "Legacy Test Fund")) == "—"

    from_five_points(view)
    assert text(view, "[data-role='drift-filter-summary']") =~ "Showing 0 of 3 categories"
    refute has_element?(view, @legacy)

    click(view, "allocation-mode-flat")
    assert List.last(cells(view, "flat-position", "Legacy Test Fund")) == "—"
  end

  # 10 000 deposited; 5 units of a gold ETC at 1 000, quoted a few cents higher,
  # and 40 of an equity at 100; one more security is held but filed nowhere. The
  # plan puts 40 % on each category: it allocates 80 %, so drift measures against
  # that portion (ADR-0040 §2) and the gold sits a few cents off its target.
  # Answers the gold's position as the allocation route does.
  defp gold! do
    world = base_world()
    deposit!(world, "10000", day(-30))

    [gold, kestrel, _loose] =
      for {name, quantity, price, close} <- [
            {"Corvid Physical Test ETC", "5", "1000", "1000.1"},
            {"Kestrel Industrial Test NV", "40", "100", "100"},
            {"Loose Test Fund", "1", "0.01", "0.01"}
          ] do
        security = create_security!(name: name, ticker: nil)
        buy!(world, security, quantity: quantity, price: price, date: day(-29))
        put_quote!(security, day(0), close)
        security
      end

    tree = tree!("Strategy")
    [commodities, growth] = for name <- ~w(Commodities Growth), do: category!(tree, name)
    assign!(gold, commodities)
    assign!(kestrel, growth)
    put_targets!(world, [{commodities, "0.4"}, {growth, "0.4"}])

    assert %{"positions" => [position]} = category_read(world, tree, "Commodities")
    position
  end

  defp option(view, mode) do
    option = ".segmented-control[role='group'] [data-role='allocation-mode-#{mode}']"
    {"is-active" in classes(view, option), attribute(view, option, "aria-pressed")}
  end

  # User story (ADR-0023 "hints"; ADR-0040 §2 and §3):
  # As the operator working the positions list on a phone,
  # I want every row to say only what is true, no "Sell ≈ 0.00 units", cash
  # never "Unassigned", the drift and its hint in one pinned cell, a switch that
  # shows which list is on, and the drift to say what it measures against,
  # so that I can act on the list without a second guess or a sideways scroll.
  #
  # Acceptance criteria:
  # - A position without a drift of its own (filed nowhere, or valued at 0, where
  #   the read answers none) reads "—" and stands, with cash, after every row that
  #   has one, whichever way the drift sorts.
  test "the positions list says only what is true", %{conn: conn} do
    gold = gold!()

    # Off its target by less than the hint's two decimals show.
    assert Decimal.gt?(gold["rebalance_quantity"], 0)
    assert Decimal.lt?(gold["rebalance_quantity"], "0.005")
    drift = money(gold["drift_value"]) <> " EUR"

    view = open(conn, starter_path!("allocation_targets"))

    assert text(view, "[data-role='target-sum-top-level']") =~
             ~r/80\.0% — drift against the allocated portion$/

    refute "is-target-mismatch" in classes(view, "[data-role='target-sum-top-level']")

    assert text(view, "#dashboard-allocation-tip-soll-ist [data-role='drift-basis-tip']") =~
             "The plan allocates 80.0%: each target is scaled up to that portion before the " <>
               "comparison, so 40.0% counts as 50.0%."

    assert {option(view, "tree"), option(view, "flat")} == {{true, "true"}, {false, "false"}}

    click(view, "toggle-all-categories")
    assert List.last(cells(view, "allocation-position", "Corvid Physical Test ETC")) == drift

    click(view, "allocation-mode-flat")
    assert {option(view, "tree"), option(view, "flat")} == {{false, "false"}, {true, "true"}}

    # The hint stands in the drift's cell, which is the pinned one.
    list = "[data-role='flat-positions'] "
    assert [_security, _category, _value, _weight, head] = texts(view, list <> "thead th")
    assert head =~ "Drift"
    assert has_element?(view, list <> "th.num.col-subject [data-role='flat-sort-drift']")

    assert [_name, "Commodities", _value, _weight, ^drift] =
             cells(view, "flat-position", "Corvid Physical Test ETC")

    assert [_name, "Growth", _value, _weight, kestrel] =
             cells(view, "flat-position", "Kestrel Industrial Test NV")

    assert kestrel =~ ~r/^−[\d,.]+ EUR Buy ≈ [\d.]+ units$/u
    assert has_element?(view, list <> "td.col-subject [data-role='rebalance-hint']")

    assert [_name, "Unassigned", _value, _weight, "—"] =
             cells(view, "flat-position", "Loose Test Fund")

    assert [_name, "—" | _figures] = texts(view, "tr[data-role='flat-cash'] td")

    drifting = ["Corvid Physical Test ETC", "Kestrel Industrial Test NV"]
    listed = fn -> texts(view, list <> "tbody [data-role='position-name']") end
    assert listed.() == drifting ++ ["Loose Test Fund", "Cash"]
    click(view, "flat-sort-drift")
    assert listed.() == Enum.reverse(drifting) ++ ["Loose Test Fund", "Cash"]
  end

  # World ETF filed in Core, then moved to Edge: its position target stays filed
  # in Core (stale) and steers Core against Core's own weight (conflict), so Core
  # counts its 50 % and Edge its 60 %: 110 % (overshoot).
  defp flawed_plan! do
    world = base_world()
    security = create_security!(name: "World ETF", ticker: nil)
    deposit!(world, "1000", day(-10))
    buy!(world, security, quantity: "8", price: "100", date: day(-10))
    put_quotes!(security, [{day(-10), "100"}, {day(0), "110"}])

    tree = tree!("Strategy")
    [core, edge] = for name <- ~w(Core Edge), do: category!(tree, name)
    assign!(security, core)
    put_targets!(world, [{core, "0.7"}, {edge, "0.6"}, {core, security, "0.5"}])
    assign!(security, edge)
  end

  # Each finding in its order: its role, its severity, its text and its remedy.
  # A finding clamps under an id of its own, and its text holds no link the
  # clamp could cut.
  defp findings(view) do
    list = "#dashboard-allocation [role='status'].allocation-findings > *"

    for finding <- view |> document() |> Floki.find(list) do
      assert ["data-note", "data-note--" <> severity, "data-note--clamped"] =
               classes(finding, ":root")

      assert attribute(finding, ":root", "id")
      assert Floki.find(finding, ".data-note__text a") == []

      {attribute(finding, ":root", "data-role"), severity, text(finding, ".data-note__text"),
       texts(finding, ".data-note__actions a[href^='/classifications']")}
    end
  end

  # User story:
  # As the operator reading a plan's findings above the drift table,
  # I want the problem first, each finding cut to its first lines, and each
  # remedy as a link of its own under the text,
  # so that the remedy stays one press away when the text is clamped, and no
  # sentence ends in half a link.
  test "the plan's findings: the problem leads, each clamps, its remedy in the actions",
       %{conn: conn} do
    flawed_plan!()
    view = open(conn, starter_path!("allocation_targets"))

    assert findings(view) == [
             {"target-conflict-note", "problem",
              "The position targets steer in Core: their sum overrides the stored category weight.",
              ["Align the position targets and the category weight on the Classifications page"]},
             {"plan-overshoot-note", "attention",
              "The plan's top-level targets sum to 110.0% — more than 100%. Drift keeps " <>
                "steering against the stored weights.",
              ["Trim the plan on the Classifications page"]},
             {"stale-target-note", "attention",
              "A position target filed in Core is stale: its security was moved or unassigned. " <>
                "It keeps counting there until it is re-filed.",
              ["Re-file it on the Classifications page"]}
           ]

    # Above 100 % the sum warns, and names no portion.
    assert text(view, "[data-role='target-sum-top-level']") =~ ~r/110\.0%$/
    assert "is-target-mismatch" in classes(view, "[data-role='target-sum-top-level']")

    assert conn |> german() |> open(starter_path!("allocation_targets")) |> findings() == [
             {"target-conflict-note", "problem",
              "In Core steuern die Positionsziele: ihre Summe übersteuert das gespeicherte " <>
                "Kategoriegewicht.",
              ["Positionsziele und Kategoriegewicht auf der Klassifizierungsseite angleichen"]},
             {"plan-overshoot-note", "attention",
              "Die Top-Level-Ziele des Plans summieren sich auf 110,0\u00A0% — mehr als 100\u00A0%. Die " <>
                "Drift steuert weiter gegen die gespeicherten Gewichte.",
              ["Plan auf der Klassifizierungsseite kürzen"]},
             {"stale-target-note", "attention",
              "Ein in Core hinterlegtes Positionsziel ist veraltet: sein Wertpapier wurde " <>
                "verschoben oder die Zuordnung entfernt. Es zählt dort weiter, bis es neu " <>
                "hinterlegt wird.", ["Auf der Klassifizierungsseite neu hinterlegen"]}
           ]
  end
end
