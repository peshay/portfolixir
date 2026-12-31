defmodule PortfolixirWeb.DashboardDriftWidgetsTest do
  # The dashboard's two drift widgets, „Allokation und Drift“ and „Abseits
  # des Ziels“ (ADR-0023; ADR-0040; ADR-0062's amendment of 2026-12-08,
  # point 2): every figure is GET /api/v1/portfolios/:id/allocation's for the
  # same portfolio, tree and view, and both count the same rows as off
  # target. What the first draws of a read alone is
  # test/portfolixir_web/dashboard/widgets/allocation_drift_test.exs, how
  # Wealth shows a stored target of 0 % wealth_allocation_plan_test.exs, the M
  # of the second dashboard_anatomy_kinds_test.exs. Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, node!: 2, open: 2, text: 2, text: 3, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Format

  @drift "#dashboard-allocation-drift"
  @off_target "#dashboard-attention"

  # An order or a verdict, in either language (ADR-0023: arithmetic beside
  # a figure, never an order; AGENTS.md: no advice).
  @order_or_verdict ~r/\b(buy|sell|order|rebalance|should|recommend\w*|advice|signal|kaufen|verkaufen|auftrag|umschichten|sollten?|empfehl\w*|rat)\b/iu

  # `cash` EUR deposited, and each of `holdings` ({name, amount}) bought from
  # it at 100 and still quoted there.
  defp world!(cash, holdings) do
    world = base_world()
    today = Clock.today()
    deposit!(world, cash, Date.add(today, -40))

    securities =
      for {name, amount} <- holdings do
        security = create_security!(name: name, ticker: nil)
        quantity = amount |> div(100) |> to_string()
        buy!(world, security, quantity: quantity, price: "100", date: Date.add(today, -30))
        put_quote!(security, today, "100")
        security
      end

    Map.merge(world, %{tree: tree!("Steering"), securities: securities})
  end

  # 4,000 EUR: a quarter in „Core“, a quarter in „Satellite“, both under
  # `parent` where one is named, half in cash.
  defp quarters!(parent \\ nil) do
    world = world!("4000", [{"Alpha Works", 1000}, {"Beta Lines", 1000}])
    under = if parent, do: [parent_id: category!(world.tree, parent).id], else: []
    core = category!(world.tree, "Core", under)
    satellite = category!(world.tree, "Satellite", under)
    [alpha, beta] = world.securities
    assign!(alpha, core)
    assign!(beta, satellite)
    Map.merge(world, %{core: core, satellite: satellite})
  end

  defp cash_target!(world, weight) do
    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new(weight))
    world
  end

  # Names the world's active plan, and leaves a draft beside it, which no
  # widget measures against or names.
  defp name_plan!(world, name) do
    [plan] = Targets.list_plans(world.portfolio.id, classification_id: world.tree.id)
    {:ok, plan} = Targets.rename_plan(Actor.owner_ui(), plan, name)
    {:ok, _draft} = Targets.duplicate_plan(Actor.owner_ui(), plan)
    world
  end

  defp allocation(world, query \\ "") do
    api_data(
      "/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{world.tree.id}" <>
        query
    )
  end

  # The route's categories and its cash, each with its name.
  defp rows(answer), do: answer["categories"] ++ [Map.put(answer["cash"], "name", "Cash")]

  defp drift(row), do: Decimal.new(row["drift_weight"])
  defp beyond?(row), do: Decimal.compare(Decimal.abs(drift(row)), Decimal.new("0.05")) != :lt

  defp weight(value), do: Format.percent(Decimal.new(value)) <> "%"

  defp points(row) do
    sign = if Decimal.negative?(drift(row)), do: "−", else: "+"
    sign <> Format.percent(Decimal.abs(drift(row))) <> " pp"
  end

  # What would close a row's gap: its drift in money, the sign turned.
  defp to_target(row),
    do: row["drift_value"] |> Decimal.new() |> Decimal.negate() |> Format.signed_decimal(2)

  defp named(nodes), do: Floki.attribute(nodes, "data-name")

  # The declaration `property` of a node's style.
  defp style(node, property) do
    [style] = Floki.attribute(node, "style")
    [_all, value] = Regex.run(~r/(?:^|; )#{property}: ([^;]+)/, style)
    value
  end

  # User story:
  # As the operator reading „Allokation und Drift“,
  # I want actual and target as two bars, each category with its weights, its
  # drift and the arithmetic to its target, and the largest drifts one level
  # down as rows of their own,
  # so that I see the deviation at a glance and where inside a category it
  # sits, in the figures my agent reads.
  #
  # Acceptance criteria:
  # - Held and planned: Global 50 % against 30 %, Regional 10 % against 20 %,
  #   Small 20 % against 5 %, Micro 10 % against 22 %, cash 10 % against
  #   23 %. Core, over the first two, is 10 pp above target, Satellite 3 pp.
  # - The table lists the top level and cash, each with the route's
  #   actual_weight, the drift_target_weight its drift is measured against
  #   and its drift_weight, and its drift_value with the sign turned, in the
  #   base currency; a row 5 pp or more off target is marked, a row inside not.
  # - A row's drift bar goes from the middle of its track to the side of the
  #   drift's sign, inside its half; the largest drift's is the longest.
  # - Each share bar draws a part per row, in the table's order, of the
  #   weight the row says and in the colour of its swatch; the table is hidden
  #   from no reader, so no part is named by colour alone.
  # - „Largest drifts one level down“ lists Global, Small and Micro, the
  #   largest first, with their drift and arithmetic, and counts Regional.
  # - No word of an order or a verdict, in English or German; the note says
  #   that the arithmetic is display only.
  # - „Edit targets →“ opens the plan editor for the tree and the view read.
  test "„Allokation und Drift“ draws the allocation read, its bars and its second level",
       %{conn: conn} do
    world =
      world!("10000", [
        {"Alpha Works", 5000},
        {"Beta Lines", 1000},
        {"Gamma Fields", 2000},
        {"Delta Yards", 1000}
      ])

    core = category!(world.tree, "Core")
    satellite = category!(world.tree, "Satellite")

    plan =
      for {security, {name, parent, target}} <-
            Enum.zip(world.securities, [
              {"Global", core, "0.30"},
              {"Regional", core, "0.20"},
              {"Small", satellite, "0.05"},
              {"Micro", satellite, "0.22"}
            ]) do
        category = category!(world.tree, name, parent_id: parent.id)
        assign!(security, category)
        {category, target}
      end

    put_targets!(world, plan)
    cash_target!(world, "0.23")
    dashboard!("Drift", stacked([{"allocation_drift", "L"}]))
    answer = allocation(world)
    page = conn |> open("/") |> document()

    top = Enum.filter(rows(answer), &(Map.get(&1, "depth", 0) == 0))
    table = Floki.find(page, "#{@drift} [data-role='allocation-drift-row']")
    assert named(table) == ["Core", "Satellite", "Cash"]
    assert Enum.map(top, &beyond?/1) == [true, false, true]

    for {drawn, row} <- Enum.zip(table, top) do
      assert text(drawn, "[data-role='drift-actual']") == weight(row["actual_weight"])
      assert text(drawn, "[data-role='drift-target']") == weight(row["drift_target_weight"])
      assert text(drawn, "[data-role='drift-points']") == points(row)

      assert texts(drawn, "[data-role='drift-arithmetic']") ==
               ["#{row["name"]} ≈ #{to_target(row)} EUR"]
    end

    assert named(
             Floki.find(page, "#{@drift} [data-role='allocation-drift-row'][data-off-target]")
           ) ==
             for(row <- top, beyond?(row), do: row["name"])

    bars =
      for {drawn, row} <- Enum.zip(table, top) do
        side = if Decimal.negative?(drift(row)), do: "is-under", else: "is-over"
        fill = node!(drawn, ".drift-bar[aria-hidden='true'] .drift-bar__fill.#{side}")
        {width, "%"} = fill |> style("width") |> Decimal.parse()
        assert Decimal.compare(width, 50) == :lt
        {row["name"], width}
      end

    assert {"Cash", _longest} = Enum.max_by(bars, &elem(&1, 1), Decimal)

    for {of, field} <- [{"actual", "actual_weight"}, {"target", "drift_target_weight"}] do
      parts = Floki.find(page, "#{@drift} [data-of='#{of}'] [data-role='drift-share-part']")
      assert named(parts) == named(table)

      for {part, drawn, row} <- Enum.zip([parts, table, top]) do
        assert [weight] = Floki.attribute(part, "data-weight")
        assert Decimal.equal?(weight, row[field])
        assert {width, "%"} = Decimal.parse(style(part, "width"))
        assert Decimal.equal?(width, Decimal.mult(row[field], 100))

        assert style(part, "background") ==
                 drawn |> node!("[data-role='drift-swatch']") |> style("background")
      end
    end

    deeper = "#{@drift} [data-role='allocation-drift-deeper"
    assert text(page, "#{deeper}-heading']") == "Largest drifts one level down"
    drawn = Floki.find(page, "#{deeper}-row']")
    assert named(drawn) == ["Global", "Small", "Micro"]

    for row <- drawn do
      read = Enum.find(answer["categories"], &([&1["name"]] == named([row])))
      assert text(row, "[data-role='drift-points']") == points(read)

      assert text(row, "[data-role='drift-arithmetic']") ==
               "#{read["name"]} ≈ #{to_target(read)} EUR"
    end

    assert text(page, "#{deeper}-rest']") == "and 1 more off target"

    assert text(page, "#{@drift} [data-role='allocation-drift-note']") ==
             "≈ to target: display only, no order"

    assert attribute(page, "#{@drift} [data-role='allocation-edit-targets']", "href") ==
             "/classifications/#{world.tree.id}?view=total&form=plan"

    german = conn |> open("/?locale=de") |> document()
    assert text(german, "#{deeper}-heading']") == "Größte Abweichungen darunter"
    assert text(german, "#{deeper}-rest']") == "und 1 weitere abseits des Ziels"

    for drawn <- [page, german], part <- ["table", "deeper"] do
      refute text(drawn, "#{@drift} [data-role='allocation-drift-#{part}']") =~ @order_or_verdict
    end
  end

  # User story:
  # As the operator without a steering tree, or without an active plan,
  # I want each drift widget to say so,
  # so that no bar or row stands for a target that is not there.
  #
  # Acceptance criteria:
  # - No tree: „No classification to steer by yet.“; nothing is off target
  #   and no plan is named.
  # - A tree with categories and no plan: the table of actual weights and
  #   „No active plan …“ under both; no share bar and no second level.
  test "without a tree or a plan both widgets say so", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", Date.add(Clock.today(), -40))
    dashboard!("Drift", stacked([{"off_target", "L"}, {"allocation_drift", "L"}]))
    all_clear = "All targets within ±5 pp — nothing needs rebalancing."

    page = conn |> open("/") |> document()

    assert text(page, "#{@drift} [data-role='allocation-drift-empty']") ==
             "No classification to steer by yet."

    assert text(page, "#{@off_target} [data-role='all-clear']") == all_clear
    assert texts(page, "#{@off_target} [data-role='attention-basis']") == []

    tree = tree!("Steering")
    alpha = create_security!(name: "Alpha Works", ticker: nil)
    buy!(world, alpha, quantity: "5", price: "100", date: Date.add(Clock.today(), -30))
    put_quote!(alpha, Clock.today(), "100")
    assign!(alpha, category!(tree, "Global", parent_id: category!(tree, "Core").id))
    page = conn |> open("/") |> document()

    assert text(page, "#{@drift} [data-role='allocation-drift-basis']") ==
             "No active plan on Steering: the actual weights alone."

    assert page |> Floki.find("#{@drift} [data-role='allocation-drift-row']") |> named() ==
             ["Core", "Cash"]

    assert Floki.find(page, "#{@drift} [data-role='drift-share']") == []
    assert Floki.find(page, "#{@drift} [data-role='allocation-drift-deeper']") == []
    assert text(page, "#{@off_target} [data-role='all-clear']") == all_clear

    assert text(page, "#{@off_target} [data-role='attention-basis']") ==
             "View Everything — no active plan on Steering"
  end

  # User story:
  # As the operator whose plan allocates less than 100 % at the top level,
  # I want „Allokation und Drift“ to show the target its drift is measured
  # against, and to say so,
  # so that a row's actual and target give its drift and its arithmetic does
  # not read as the opposite of the row.
  #
  # Acceptance criteria (ADR-0040 §2, and points 4 to 6 of its amendment of
  # 2026-12-05):
  # - Core and Satellite hold 25 % each, cash 50 %. Each row: the targets of
  #   Core, Satellite and cash, then each row's shown target, drift and
  #   arithmetic, and what the basis line adds.
  # - Short of 100 % without a cash target, a target is divided by the sum
  #   (0.32 ÷ 0.4 = 80 %). Beside a cash target it fills what that leaves
  #   (0.2 × 0.8 ÷ 0.3 = 53.3 %), and the cash target counts as entered; one
  #   of 0 % leaves nothing out. A full plan shows its targets as entered.
  # - Each target shown is the route's drift_target_weight, and the share
  #   bar's part is of that weight, a target of 0 % none.
  test "a plan under 100 % shows the target its drift is measured against", %{conn: conn} do
    world = quarters!()
    put_targets!(world, [{world.core, "0.32"}])
    name_plan!(world, "Plan One")
    dashboard!("Drift", stacked([{"allocation_drift", "L"}]))

    for {core, satellite, cash, shown, basis} <- [
          {"0.32", "0.08", nil,
           [
             {"Core", "80.0%", "−55.0 pp", "+2,200.00"},
             {"Satellite", "20.0%", "+5.0 pp", "-200.00"},
             {"Cash", "—No target", "—No drift: the plan sets no target", nil}
           ], " · Σ target top level 40.0%: target and drift against the allocated portion"},
          {"0.32", "0.08", "0",
           [
             {"Core", "80.0%", "−55.0 pp", "+2,200.00"},
             {"Satellite", "20.0%", "+5.0 pp", "-200.00"},
             {"Cash", "0.0%", "+50.0 pp", "-2,000.00"}
           ], " · Σ target top level 40.0%: target and drift against the allocated portion"},
          {"0.2", "0.1", "0.2",
           [
             {"Core", "53.3%", "−28.3 pp", "+1,133.33"},
             {"Satellite", "26.7%", "−1.7 pp", "+66.67"},
             {"Cash", "20.0%", "+30.0 pp", "-1,200.00"}
           ],
           " · Σ target top level 50.0%: category targets and their drift against the " <>
             "allocated portion, the cash target as entered"},
          {"0.3", "0.25", "0.45",
           [
             {"Core", "30.0%", "−5.0 pp", "+200.00"},
             {"Satellite", "25.0%", "0.0 pp", "0.00"},
             {"Cash", "45.0%", "+5.0 pp", "-200.00"}
           ], ""}
        ] do
      put_targets!(world, [{world.core, core}, {world.satellite, satellite}])
      if cash, do: cash_target!(world, cash)
      page = conn |> open("/") |> document()

      drawn =
        for row <- Floki.find(page, "#{@drift} [data-role='allocation-drift-row']") do
          [name] = named([row])

          {name, text(row, "[data-role='drift-target']", sep: ""),
           text(row, "[data-role='drift-points']", sep: ""),
           row |> texts("[data-role='drift-arithmetic'] .num") |> List.first()}
        end

      assert drawn == shown

      targets = for {name, target, _drift, _money} <- shown, target =~ "%", do: {name, target}

      read =
        for %{"drift_target_weight" => target} = row when target != nil <- rows(allocation(world)),
            do: {row["name"], weight(target)}

      assert read == targets

      bar =
        for part <-
              Floki.find(page, "#{@drift} [data-of='target'] [data-role='drift-share-part']") do
          [target] = Floki.attribute(part, "data-weight")
          {part |> List.wrap() |> named() |> hd(), weight(target)}
        end

      assert bar == List.delete(targets, {"Cash", "0.0%"})

      assert text(page, "#{@drift} [data-role='allocation-drift-basis']") ==
               "Plan “Plan One” on Steering" <> basis

      info = text(page, "#{@drift} [data-role='section-info']")
      assert info =~ "without a cash target it is divided by that sum"
      assert info =~ "The cash target is compared as entered."
    end
  end

  # User story:
  # As the operator reading the two drift widgets side by side,
  # I want „Abseits des Ziels“ and „Allokation und Drift“ to count the
  # same rows as off target, by the rule the API's min_drift= applies,
  # so that the two widgets of one dashboard never disagree.
  #
  # Acceptance criteria:
  # - Core and Satellite hold 25 % each under Equity, cash 50 %. Each row: the
  #   targets of Core, Satellite and cash, and the rows off target. Every
  #   level of the tree and cash count, from exactly 5 pp on.
  # - „Abseits des Ziels“ counts them at S and names them at L; „Allokation
  #   und Drift“ gives each its arithmetic and its footer the count; the route
  #   answers the same categories for min_drift=0.05.
  test "both drift widgets count the same rows: every level, inclusive at 5 pp", %{conn: conn} do
    world = quarters!("Equity")

    dashboard!(
      "Drift",
      stacked([{"off_target", "S"}, {"off_target", "L"}, {"allocation_drift", "L"}])
    )

    for {core, satellite, cash, off_target} <- [
          {"0.5", "0.1", "0.4", ["Cash", "Core", "Equity", "Satellite"]},
          {"0.2", "0.25", "0.55", ["Cash", "Core", "Equity"]},
          {"0.21", "0.25", "0.54", []}
        ] do
      put_targets!(world, [{world.core, core}, {world.satellite, satellite}])
      cash_target!(world, cash)
      page = conn |> open("/") |> document()
      count = length(off_target)

      assert text(page, "#{@off_target} [data-role='off-target-count'] .widget-figure__value") ==
               "#{count} categories"

      list = "#{@off_target}-2"
      assert Enum.sort(texts(page, "#{list} .attention-name")) == off_target

      assert length(Floki.find(page, "#{list} [data-role='all-clear']")) ==
               if(count == 0, do: 1, else: 0)

      assert page
             |> Floki.find(
               "#{@drift} [data-off-target], #{@drift} [data-role='allocation-drift-deeper-row']"
             )
             |> named()
             |> Enum.sort() ==
               off_target

      assert text(page, "#{@drift} .widget__foot") =~ "#{count} at ±5 pp or more"

      assert Enum.sort(Enum.map(allocation(world, "&min_drift=0.05")["categories"], & &1["name"])) ==
               off_target -- ["Cash"]
    end
  end

  # 46 % in Core and in Satellite, which the plan puts at 50 % each, and 8 % in
  # Legacy, with the target `legacy` names: "0" stores a target of 0 %, nil
  # leaves the category out of the plan. Answers the route's Legacy.
  defp legacy!(legacy) do
    world = world!("10000", [{"Alpha Works", 4600}, {"Beta Lines", 4600}, {"Gamma Fields", 800}])
    categories = for name <- ~w(Core Satellite Legacy), do: category!(world.tree, name)

    for {security, category} <- Enum.zip(world.securities, categories),
        do: assign!(security, category)

    plan = Enum.zip(categories, ["0.5", "0.5", legacy])
    put_targets!(world, Enum.filter(plan, fn {_category, target} -> target end))
    dashboard!("Drift", stacked([{"off_target", "L"}, {"allocation_drift", "L"}]))
    Enum.find(rows(allocation(world)), &(&1["name"] == "Legacy"))
  end

  @legacy "#{@drift} [data-role='allocation-drift-row'][data-name='Legacy']"

  # User story:
  # As the operator whose categories all sit within ±5 pp of their targets,
  # I want „≈ zum Soll“ to give each its amount all the same,
  # so that the column is never empty while the drift beside it is not.
  #
  # Acceptance criteria:
  # - 52 % and 48 % held against 50 % each: no row counts as off target, and
  #   each names the amount that would close its gap.
  # - The note says once that the amounts are display only.
  test "a drift inside ±5 pp has its amount to target too", %{conn: conn} do
    world = world!("10000", [{"Alpha Works", 5200}, {"Beta Lines", 4800}])

    plan =
      for {security, name} <- Enum.zip(world.securities, ~w(Core Satellite)) do
        category = category!(world.tree, name)
        assign!(security, category)
        {category, "0.5"}
      end

    put_targets!(world, plan)
    dashboard!("Drift", stacked([{"allocation_drift", "L"}]))
    page = conn |> open("/") |> document()

    assert texts(page, "#{@drift} [data-role='drift-arithmetic']") ==
             ["Core ≈ -200.00 EUR", "Satellite ≈ +200.00 EUR"]

    assert Floki.find(page, "#{@drift} [data-off-target]") == []
    assert text(page, "#{@drift} .widget__foot") =~ "0 at ±5 pp or more"

    assert text(page, "#{@drift} [data-role='allocation-drift-note']") ==
             "≈ to target: display only, no order"
  end

  # User story (ADR-0023, amendment of 2026-12-05):
  # As the operator glancing at the Overview,
  # I want a category I set to 0 % and still hold at 8 % listed as off
  # target,
  # so that the card never says "all within ±5 pp" over a holding I meant
  # to sell.
  test "a stored 0 % held at 8 % is off target in both widgets", %{conn: conn} do
    assert %{"has_target" => true, "drift_value" => "800"} = legacy!("0")
    page = conn |> open("/") |> document()

    alert = text(page, "#{@off_target} [data-role='drift-alert']")
    assert alert =~ "Legacy"
    assert alert =~ "8.0 pp above target"
    assert alert =~ "800.00 EUR"
    assert Floki.find(page, "#{@off_target} [data-role='all-clear']") == []

    assert text(page, @legacy <> " [data-role='drift-target']") == "0.0%"
    assert text(page, @legacy <> " [data-role='drift-points']") == "+8.0 pp"
    assert text(page, @legacy <> " [data-role='drift-arithmetic']") == "Legacy ≈ -800.00 EUR"
  end

  # User story (ADR-0023, amendment of 2026-12-05):
  # As the operator holding a category my plan does not name,
  # I want the Overview to leave it out of the off-target count and to print
  # no drift for it,
  # so that both screens and the route agree that it has none.
  test "a category the plan does not name has no drift in either widget", %{conn: conn} do
    assert %{"has_target" => false, "drift_weight" => nil} = legacy!(nil)
    page = conn |> open("/") |> document()

    assert Floki.find(page, "#{@off_target} [data-role='drift-alert']") == []
    assert [_all_clear] = Floki.find(page, "#{@off_target} [data-role='all-clear']")

    row = text(page, @legacy)
    assert row =~ "— No target"
    assert row =~ "— No drift: the plan sets no target"
    refute row =~ "pp"
    assert Floki.find(page, @legacy <> " .drift-bar") == []
    assert Floki.find(page, @legacy <> " [data-role='drift-arithmetic']") == []
  end

  # User story:
  # As the operator with two portfolios,
  # I want each drift widget to say which portfolios it reads,
  # so that two counts of two scopes are read as two scopes.
  #
  # Acceptance criteria:
  # - „Allokation und Drift“ names the portfolio whose allocation it
  #   draws; „Abseits des Ziels“ says it reads every portfolio.
  # - With one portfolio neither names it: the cases beside this one.
  test "with two portfolios each drift widget says which it reads", %{conn: conn} do
    first = base_world(name: "First Synthetic")
    base_world(name: "Second Synthetic", cash_name: "Second Cash", depot_name: "Second Depot")
    deposit!(first, "1000", Date.add(Clock.today(), -40))
    tree!("Steering")
    dashboard!("Drift", stacked([{"off_target", "S"}, {"allocation_drift", "L"}]))
    page = conn |> open("/") |> document()

    assert text(page, "#{@drift} [data-role='allocation-drift-basis']") ==
             "Portfolio First Synthetic · No active plan on Steering: the actual weights alone."

    assert text(page, "#{@off_target} [data-role='attention-explainer']") ==
             "Categories ±5 pp or more off their target weight, at every tree level, in every portfolio."
  end

  # User story:
  # As the operator reading „Abseits des Ziels“ at M,
  # I want its line to say which plan the drift is measured against, also
  # where there is none or there are several,
  # so that the count is never read against a plan that is not there.
  #
  # Acceptance criteria:
  # - A steering tree and no plan: „beyond ±5 pp · no active plan“.
  # - Two portfolios, each with its own active plan on the tree: „beyond
  #   ±5 pp · several active plans“.
  test "„Abseits des Ziels“ M names no plan, or several, in its line", %{conn: conn} do
    tree = tree!("Steering")
    core = category!(tree, "Core")
    first = Map.put(base_world(name: "First Synthetic"), :tree, tree)
    deposit!(first, "1000", Date.add(Clock.today(), -40))
    dashboard!("Drift", stacked([{"off_target", "M"}]))
    line = fn -> conn |> open("/") |> text("#{@off_target} [data-slot='line']") end

    assert line.() == "beyond ±5 pp · no active plan"

    second =
      base_world(name: "Second Synthetic", cash_name: "Second Cash", depot_name: "Second Depot")

    for {world, name} <- [{first, "Plan One"}, {Map.put(second, :tree, tree), "Plan Two"}] do
      put_targets!(world, [{core, "1"}])
      name_plan!(world, name)
    end

    assert line.() == "beyond ±5 pp · several active plans"
  end

  # User story (ADR-0022; ADR-0023):
  # As the operator steering against a target plan,
  # I want the categories off their target listed, the worst first, each with
  # its drift in words and in money,
  # so that the morning glance answers whether anything needs me and leads to
  # the allocation where I would look.
  #
  # Acceptance criteria:
  # - Six rows are off target: Equity by 26 pp, Satellite 21, Bonds and cash
  #   10, Gold 6, Core 5. At S the figure is six; at L the five largest are
  #   listed, each the route's drift_weight as „above“ or „below target“ and
  #   its drift_value, a bar to the side of its sign, a link to the allocation.
  # - Nothing else stands in a row: the portfolio read is not named.
  # - The card is named for what it contains; its basis line names the view,
  #   the plan and the tree, its ⓘ the rule.
  test "„Abseits des Ziels“ lists the worst five of the rows it counts", %{conn: conn} do
    world = quarters!("Equity")

    put_targets!(world, [
      {world.core, "0.2"},
      {world.satellite, "0.04"},
      {category!(world.tree, "Bonds"), "0.1"},
      {category!(world.tree, "Gold"), "0.06"}
    ])

    world |> cash_target!("0.6") |> name_plan!("Plan One")
    dashboard!("Drift", stacked([{"off_target", "S"}, {"off_target", "L"}]))
    page = conn |> open("/") |> document()
    list = "#{@off_target}-2"

    assert text(page, "#{@off_target} [data-role='off-target-count'] .widget-figure__value") ==
             "6 categories"

    assert text(page, "#{@off_target} [data-role='off-target-beyond']") == "beyond ±5 pp"

    read = Map.new(rows(allocation(world)), &{&1["name"], &1})
    drawn = Floki.find(page, "#{list} [data-role='drift-alert']")
    assert Enum.map(drawn, &text(&1, ".attention-name")) == ~w(Equity Satellite Bonds Cash Gold)

    for row <- drawn do
      name = text(row, ".attention-name")
      %{"drift_value" => value} = read[name]
      under? = Decimal.negative?(drift(read[name]))
      pp = Format.percent(Decimal.abs(drift(read[name])))

      assert text(row, sep: "") |> String.replace(~r/\s+/, " ") ==
               "#{name} #{pp} pp #{if under?, do: "below", else: "above"} target · " <>
                 "#{Format.money(Decimal.new(value))} EUR"

      side = if under?, do: "is-under", else: "is-over"
      assert "drift-bar__fill" in classes(row, ".drift-bar[aria-hidden='true'] .#{side}")
      assert Floki.attribute(row, "href") == ["/portfolio?tab=allocation"]
    end

    assert text(page, "#{list} h2") == "Off target"

    assert text(page, "#{list} [data-role='attention-basis']") ==
             "View Everything · plan “Plan One” on Steering"

    assert text(page, "#{list} [data-role='attention-explainer']") ==
             "Categories ±5 pp or more off their target weight, at every tree level."
  end
end
