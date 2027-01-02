defmodule PortfolixirWeb.DashboardDriftWidgetsTest do
  # The dashboard's two drift widgets, „Allokation und Drift“ and „Abseits
  # des Ziels“ (ADR-0023; ADR-0040; ADR-0062's amendment of 2026-12-08,
  # point 2): every figure is GET /api/v1/portfolios/:id/allocation's for the
  # same portfolio, tree and view, and both count the same rows as off
  # target. What the first draws of a read alone is
  # test/portfolixir_web/dashboard/widgets/allocation_drift_test.exs, how
  # „Allokation“ shows a stored target of 0 % dashboard_allocation_plan_test.exs, the M
  # of the second dashboard_anatomy_kinds_test.exs. Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [assert_push_event: 3, render_click: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1, starter_path!: 1]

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
      deposit!: 4,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      click: 2,
      document: 1,
      node!: 2,
      open: 2,
      text: 2,
      text: 3,
      texts: 2
    ]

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

  defp weight(value), do: Format.percent(Decimal.new(value))

  # What would close a row's gap: its drift in money, the sign turned.
  defp to_target(row),
    do: row["drift_value"] |> Decimal.new() |> Decimal.negate() |> Format.signed_decimal(2)

  defp named(nodes), do: Floki.attribute(nodes, "data-name")

  # The amount a row draws in whole units, exact as its tooltip has it, or nil.
  defp amount(row) do
    row
    |> Floki.find("[data-role='drift-to-target'] [title]")
    |> Floki.attribute("title")
    |> List.first()
  end

  # A length of a row's bar, in percent of its track.
  defp length_of(row, part, property) do
    {length, "%"} = row |> node!(".target-bar__#{part}") |> style(property) |> Decimal.parse()
    length
  end

  # The declaration `property` of a node's style.
  defp style(node, property) do
    [style] = Floki.attribute(node, "style")
    [_all, value] = Regex.run(~r/(?:^|; )#{property}: ([^;]+)/, style)
    value
  end

  # User story:
  # As the operator reading „Allokation und Drift“,
  # I want each category with its weights, its drift and the arithmetic to its
  # target, the widest drift first, over a bar that shows how far off it is,
  # so that I see the deviation at a glance, in the figures my agent reads.
  #
  # Acceptance criteria:
  # - Held and planned: Global 50 % against 30 %, Regional 10 % against 20 %,
  #   Small 20 % against 5 %, Micro 10 % against 22 %, cash 10 % against
  #   23 %. Core, over the first two, is 10 pp above target, Satellite 3 pp.
  # - The list has the top level and cash by the size of their drift, each with
  #   the route's actual_weight, the drift_target_weight its drift is measured
  #   against and its drift_weight, and its drift_value with the sign turned, in
  #   whole units with the exact amount as their tooltip; a row 5 pp or more off
  #   target is marked, a row inside not. The units stand in the heads.
  # - A row's bar is full to the smaller of its two weights and lighter to the
  #   larger, its stroke at the target, on one scale that the note names.
  # - No word of an order or a verdict, in English or German; the note says
  #   that the arithmetic is display only.
  # - „Edit targets →“ opens the plan editor for the tree and the view read.
  test "„Allokation und Drift“ draws the allocation read, each row with its bar",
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

    top =
      answer
      |> rows()
      |> Enum.filter(&(Map.get(&1, "depth", 0) == 0))
      |> Enum.sort_by(&Decimal.abs(drift(&1)), {:desc, Decimal})

    table = Floki.find(page, "#{@drift} [data-role='allocation-drift-row']")
    assert named(table) == ["Cash", "Core", "Satellite"]
    assert Enum.map(top, &beyond?/1) == [true, true, false]

    assert texts(page, "#{@drift} [data-role='allocation-drift-table'] thead th") ==
             ["Category", "Actual %", "Target %", "Drift pp", "≈ to target EUR"]

    for {drawn, row} <- Enum.zip(table, top) do
      assert text(drawn, "[data-role='drift-actual']") == weight(row["actual_weight"])
      assert text(drawn, "[data-role='drift-target']") == weight(row["drift_target_weight"])
      assert text(drawn, "[data-role='drift-points']") == Format.signed_percent(drift(row))
      assert amount(drawn) == to_target(row)
    end

    assert named(
             Floki.find(page, "#{@drift} [data-role='allocation-drift-row'][data-off-target]")
           ) ==
             for(row <- top, beyond?(row), do: row["name"])

    # Core's 60 % is the largest weight on the list, so its tracks end at 70 %.
    for {drawn, row} <- Enum.zip(table, top) do
      [actual, target] =
        for field <- ["actual_weight", "drift_target_weight"],
            do: row[field] |> Decimal.div("0.7") |> Decimal.mult(100)

      for {part, property, expected} <- [
            {"value", "width", Decimal.min(actual, target)},
            {"difference", "left", Decimal.min(actual, target)},
            {"difference", "width", Decimal.abs(Decimal.sub(actual, target))},
            {"target", "left", target}
          ] do
        off = drawn |> length_of(part, property) |> Decimal.sub(expected) |> Decimal.abs()
        assert {row["name"], part, Decimal.compare(off, "0.011")} == {row["name"], part, :lt}
      end
    end

    assert text(page, "#{@drift} [data-role='allocation-drift-note']") ==
             "Bar actual, stroke target, scale 0 to 70% · bold from #{Format.in_points("5")} · " <>
               "display only, no order"

    assert attribute(page, "#{@drift} [data-role='allocation-edit-targets']", "href") ==
             "/classifications/#{world.tree.id}?view=total&form=plan"

    for drawn <- [page, conn |> open("/?locale=de") |> document()] do
      refute text(drawn, "#{@drift} [data-role='allocation-drift-table']") =~ @order_or_verdict
    end
  end

  # What the widget `within` shows of its open level: the line over the table
  # (nil at the top) and the rows' names.
  defp level(view, within \\ @drift) do
    page = document(view)

    {page |> texts("#{within} [data-role='allocation-drift-here']") |> List.first(),
     page |> Floki.find("#{within} [data-role='allocation-drift-row']") |> named()}
  end

  defp open_category(view, name, within \\ @drift),
    do: click(view, "#{within} [data-role='allocation-drift-open'][title='#{name}']")

  defp back(view, within \\ @drift),
    do: click(view, "#{within} [data-role='allocation-drift-back']")

  # User story (ADR-0062, amendment of 2026-12-31, point 4):
  # As the operator who sees a category drift,
  # I want to open it where it stands, down to its securities, each with its
  # quantity, its amount, its price and that price's day,
  # so that I know what the drift is made of without leaving the dashboard.
  #
  # Acceptance criteria:
  # - Core holds 60 % against 45 %: Global in it 40 % against 30 %, with Alpha
  #   40 % against a target of its own of 30 %; Beta, right in Core, 20 %.
  # - A press on Core replaces the rows by Global, with its bar, and Beta,
  #   under a line that names Core with its weights; one on Global by Alpha.
  #   Back leads to Core, then to the top level.
  # - A security's row says the route's `rebalance_quantity` and `drift_value`
  #   with their signs turned, its `unit_price` and its `price_date`, and „pro
  #   rata“ where the `hint_basis` is `category_share`.
  # - The focus goes to the way back, and back to the category that was left.
  # - Nothing is stored: the page opened anew stands at the top.
  # - No word of an order or a verdict on any level, in English or German.
  test "a category opens in place, down to its securities, and leads back", %{conn: conn} do
    world = world!("10000", [{"Alpha Works", 4000}, {"Beta Lines", 2000}])
    core = category!(world.tree, "Core")
    global = category!(world.tree, "Global", parent_id: core.id)
    [alpha, beta] = world.securities
    assign!(alpha, global)
    assign!(beta, core)
    put_targets!(world, [{core, "0.45"}, {global, "0.3"}, {global, alpha, "0.3"}])
    cash_target!(world, "0.55")
    dashboard!("Drift", stacked([{"allocation_drift", "L"}]))

    positions =
      for category <- allocation(world)["categories"],
          position <- category["positions"],
          into: %{},
          do: {position["security_name"], position}

    assert %{"hint_basis" => "own_target", "unit_price" => "100"} = positions["Alpha Works"]
    assert %{"hint_basis" => "category_share"} = positions["Beta Lines"]

    view = open(conn, "/")
    top = level(view)
    assert top == {nil, ["Core", "Cash"]}

    open_category(view, "Core")
    in_core = {"Core · Actual 60.0% · Target 45.0%", ["Global", "Beta Lines"]}
    assert level(view) == in_core
    assert length(Floki.find(document(view), "#{@drift} [data-role='target-bar']")) == 1
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-allocation-drift-back"]})

    open_category(view, "Global")
    assert level(view) == {"Global · Actual 40.0% · Target 30.0%", ["Alpha Works"]}

    hint = fn view, name ->
      row = "#{@drift} [data-role='allocation-drift-row'][data-name='#{name}']"
      page = document(view)

      {page |> Floki.find(row) |> amount(),
       text(page, "#{row} [data-role='allocation-drift-hint']")}
    end

    expected = fn name, mark ->
      read = positions[name]
      units = read["rebalance_quantity"] |> Decimal.new() |> Decimal.negate()

      {to_target(read),
       "#{mark}≈ #{Format.signed_decimal(units, 0)} units · price " <>
         "#{Format.money(Decimal.new(read["unit_price"]))} EUR of #{read["price_date"]}"}
    end

    assert hint.(view, "Alpha Works") == expected.("Alpha Works", "")

    back(view)
    assert level(view) == in_core
    assert hint.(view, "Beta Lines") == expected.("Beta Lines", "pro rata · ")

    opener = "dashboard-allocation-drift-open-#{global.id}"
    assert_push_event(view, "dashboard-edit-focus", %{ids: [^opener | _], restore: true})

    back(view)
    assert level(view) == top
    assert length(Floki.find(document(view), "#{@drift} [data-role='target-bar']")) == 2

    open_category(view, "Core")
    assert conn |> open("/") |> level() == top

    german = open(conn, "/?locale=de")
    open_category(german, "Core")
    page = document(german)

    assert text(page, "#{@drift} [data-role='allocation-drift-here']") ==
             "Core · Ist 60,0\u00A0% · Soll 45,0\u00A0%"

    beta = "#{@drift} [data-role='allocation-drift-row'][data-name='Beta Lines']"

    assert text(page, "#{beta} [data-role='allocation-drift-hint']") =~
             ~r/^anteilig · ≈ −\d[\d.,]* Stück · Kurs 100,00 EUR vom \d\d\.\d\d\.\d{4}$/u

    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      assert text(page, "#{@drift} [data-role='allocation-drift-note']") =~
               Gettext.gettext(PortfolixirWeb.Gettext, "display only, no order")
    end)

    for drawn <- [document(view), page] do
      refute text(drawn, "#{@drift} [data-role='allocation-drift-table']") =~ @order_or_verdict
    end
  end

  # User story:
  # As the operator with the widget twice on a dashboard, on two views,
  # I want each to open for itself, and a stray event to change nothing,
  # so that one widget never moves the other and none shows a level that no
  # button offers.
  #
  # Acceptance criteria:
  # - Core opened in the second widget leaves the first at the top level, and
  #   stays open in that widget's full size.
  # - An id that is no category's, one that is no id, a category with nothing
  #   below it, a widget that is not there, and the way back at the top level
  #   change nothing.
  test "two of the widget open each for itself, and a stray event opens nothing", %{conn: conn} do
    world = quarters!()
    empty = category!(world.tree, "Empty")
    put_targets!(world, [{world.core, "0.5"}, {empty, "0.5"}])
    dashboard!("Drift", stacked([{"allocation_drift", "L"}, {"allocation_drift", "L"}]))
    second = "#{@drift}-2"
    view = open(conn, "/")
    top = level(view)

    open_category(view, "Core", second)
    assert {"Core · " <> _weights, ["Alpha Works"]} = opened = level(view, second)
    assert level(view) == top

    for {event, params} <- [
          {"open_drift_category", %{"item" => "", "category-id" => "0"}},
          {"open_drift_category", %{"item" => "", "category-id" => "not an id"}},
          {"open_drift_category", %{"item" => "", "category-id" => to_string(empty.id)}},
          {"open_drift_category", %{"item" => "-3", "category-id" => to_string(world.core.id)}},
          {"leave_drift_category", %{"item" => ""}},
          {"leave_drift_category", %{"item" => "-3"}}
        ] do
      render_click(view, event, params)
      assert {event, params, level(view), level(view, second)} == {event, params, top, opened}
    end

    click(view, "#{second} [data-role='widget-full']")
    assert level(view, second) == opened

    back(view, second)
    assert level(view, second) == top
  end

  # User story:
  # As the operator without a steering tree, or without an active plan,
  # I want each drift widget to say so,
  # so that no bar or row stands for a target that is not there.
  #
  # Acceptance criteria:
  # - No tree: „No classification to steer by yet.“; nothing is off target
  #   and no plan is named.
  # - A tree with categories and no plan: the actual weights, the larger first,
  #   their bars without a stroke, and „No active plan …“ under both. A category
  #   opens without a plan too, its securities with their weight alone.
  test "without a tree or a plan both widgets say so", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", Date.add(Clock.today(), -40))
    dashboard!("Drift", stacked([{"off_target", "L"}, {"allocation_drift", "L"}]))
    no_target = "No target weights set yet."

    page = conn |> open("/") |> document()

    assert text(page, "#{@drift} [data-role='allocation-drift-empty']") ==
             "No classification to steer by yet."

    assert text(page, "#{@off_target} [data-role='off-target-missing']") == no_target
    assert texts(page, "#{@off_target} [data-role='attention-basis']") == []

    tree = tree!("Steering")
    alpha = create_security!(name: "Alpha Works", ticker: nil)
    buy!(world, alpha, quantity: "5", price: "100", date: Date.add(Clock.today(), -30))
    put_quote!(alpha, Clock.today(), "100")
    assign!(alpha, category!(tree, "Global", parent_id: category!(tree, "Core").id))
    view = open(conn, "/")
    page = document(view)

    assert text(page, "#{@drift} [data-role='allocation-drift-basis']") ==
             "No active plan on Steering: the actual weights alone."

    assert page |> Floki.find("#{@drift} [data-role='allocation-drift-row']") |> named() ==
             ["Core", "Cash"]

    assert length(Floki.find(page, "#{@drift} .target-bar__value")) == 2
    assert Floki.find(page, "#{@drift} .target-bar__target") == []
    assert text(page, "#{@off_target} [data-role='off-target-missing']") == no_target

    assert text(page, "#{@off_target} [data-role='attention-basis']") ==
             "View Everything — no active plan on Steering"

    open_category(view, "Core")
    open_category(view, "Global")
    assert {"Global · Actual 50.0% · Target — No target", ["Alpha Works"]} = level(view)
    assert texts(document(view), "#{@drift} [data-role='allocation-drift-hint']") == []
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
  # - Each target shown is the route's drift_target_weight, and each has its
  #   stroke, one of 0 % too.
  test "a plan under 100 % shows the target its drift is measured against", %{conn: conn} do
    world = quarters!()
    put_targets!(world, [{world.core, "0.32"}])
    name_plan!(world, "Plan One")
    dashboard!("Drift", stacked([{"allocation_drift", "L"}]))

    for {core, satellite, cash, shown, basis} <- [
          {"0.32", "0.08", nil,
           [
             {"Core", "80.0", "−55.0", "+2,200.00"},
             {"Satellite", "20.0", "+5.0", "−200.00"},
             {"Cash", "—No target", "—No drift: the plan sets no target", nil}
           ], " · Σ target top level 40.0%: target and drift against the allocated portion"},
          {"0.32", "0.08", "0",
           [
             {"Core", "80.0", "−55.0", "+2,200.00"},
             {"Cash", "0.0", "+50.0", "−2,000.00"},
             {"Satellite", "20.0", "+5.0", "−200.00"}
           ], " · Σ target top level 40.0%: target and drift against the allocated portion"},
          {"0.2", "0.1", "0.2",
           [
             {"Cash", "20.0", "+30.0", "−1,200.00"},
             {"Core", "53.3", "−28.3", "+1,133.33"},
             {"Satellite", "26.7", "−1.7", "+66.67"}
           ],
           " · Σ target top level 50.0%: category targets and their drift against the " <>
             "allocated portion, the cash target as entered"},
          {"0.3", "0.25", "0.45",
           [
             {"Core", "30.0", "−5.0", "+200.00"},
             {"Cash", "45.0", "+5.0", "−200.00"},
             {"Satellite", "25.0", "0.0", "0.00"}
           ], ""}
        ] do
      put_targets!(world, [{world.core, core}, {world.satellite, satellite}])
      if cash, do: cash_target!(world, cash)
      page = conn |> open("/") |> document()

      table = Floki.find(page, "#{@drift} [data-role='allocation-drift-row']")

      drawn =
        for row <- table do
          [name] = named([row])

          {name, text(row, "[data-role='drift-target']", sep: ""),
           text(row, "[data-role='drift-points']", sep: ""), amount(row)}
        end

      assert drawn == shown

      targets = for {name, target, _drift, _money} <- shown, target =~ ~r/\d/, do: {name, target}

      read =
        for %{"drift_target_weight" => target} = row when target != nil <- rows(allocation(world)),
            do: {row["name"], weight(target)}

      assert Enum.sort(read) == Enum.sort(targets)

      stroked = Enum.filter(table, &(Floki.find(&1, ".target-bar__target") != []))
      assert named(stroked) == Enum.map(targets, &elem(&1, 0))

      scope = "#{@drift} [data-role='widget-scope']"

      # The count first: behind the plan's name a narrow line left it out.
      assert [off_target, plan, "· View Everything" | portion] = texts(page, scope <> " > span")
      assert off_target =~ "at ±5\u00A0pp or more"
      assert Enum.join([plan | portion], " ") == "· Plan “Plan One” on Steering" <> basis
      assert page |> node!(scope) |> Floki.attribute("title") == [text(page, scope)]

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
  #   und Drift“ marks each on its level and its footer says the count, on
  #   every level; the route answers the same categories for min_drift=0.05.
  test "both drift widgets count the same rows: every level, inclusive at 5\u00A0pp", %{
    conn: conn
  } do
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
      view = open(conn, "/")
      page = document(view)
      count = length(off_target)

      assert text(page, "#{@off_target} [data-role='off-target-count'] .widget-figure__value") ==
               "#{count} categories"

      list = "#{@off_target}-2"
      assert Enum.sort(texts(page, "#{list} [data-role='drift-alert']")) == off_target

      assert length(Floki.find(page, "#{list} [data-role='all-clear']")) ==
               if(count == 0, do: 1, else: 0)

      open_category(view, "Equity")
      levels = [page, document(view)]

      assert levels
             |> Enum.flat_map(&(&1 |> Floki.find("#{@drift} [data-off-target]") |> named()))
             |> Enum.sort() == off_target

      for level <- levels,
          do: assert(text(level, "#{@drift} .widget__foot") =~ "#{count} at ±5\u00A0pp or more")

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
  test "a drift inside ±5\u00A0pp has its amount to target too", %{conn: conn} do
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

    for {name, expected} <- [{"Core", "−200.00"}, {"Satellite", "+200.00"}] do
      row = "#{@drift} [data-role='allocation-drift-row'][data-name='#{name}']"
      assert {name, page |> Floki.find(row) |> amount()} == {name, expected}
    end

    assert Floki.find(page, "#{@drift} [data-off-target]") == []
    assert text(page, "#{@drift} .widget__foot") =~ "0 at ±5\u00A0pp or more"

    assert text(page, "#{@drift} [data-role='allocation-drift-note']") ==
             "Bar actual, stroke target, scale 0 to 60% · bold from #{Format.in_points("5")} · " <>
               "display only, no order"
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

    assert {"Legacy", "+8.0", "+800.00"} in alerts(page, @off_target)
    assert Floki.find(page, "#{@off_target} [data-role='all-clear']") == []

    assert text(page, @legacy <> " [data-role='drift-target']") == "0.0"
    assert text(page, @legacy <> " [data-role='drift-points']") == "+8.0"
    assert page |> Floki.find(@legacy) |> amount() == "−800.00"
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
    assert Floki.find(page, @legacy <> " .target-bar__target") == []
    assert page |> Floki.find(@legacy) |> amount() == nil
  end

  # User story:
  # As the operator with two portfolios,
  # I want each drift widget to say which portfolios it reads,
  # so that two counts of two scopes are read as two scopes.
  #
  # Acceptance criteria:
  # - „Allokation und Drift“ names the portfolio whose allocation it
  #   draws, and first: a short line leaves its last parts out (Sprint 43,
  #   closing act). „Abseits des Ziels“ says it reads every portfolio.
  # - With one portfolio neither names it: the cases beside this one.
  test "with two portfolios each drift widget says which it reads", %{conn: conn} do
    first = base_world(name: "First Synthetic")
    base_world(name: "Second Synthetic", cash_name: "Second Cash", depot_name: "Second Depot")
    deposit!(first, "1000", Date.add(Clock.today(), -40))
    tree!("Steering")
    dashboard!("Drift", stacked([{"off_target", "S"}, {"allocation_drift", "L"}]))
    page = conn |> open("/") |> document()

    assert text(page, "#{@drift} [data-role='widget-scope']") ==
             "Portfolio First Synthetic · No active plan on Steering: the actual weights " <>
               "alone. · View Everything"

    assert text(page, "#{@off_target} [data-role='attention-explainer']") ==
             "Categories ±5\u00A0pp or more off their target weight, at every tree level, in every portfolio."
  end

  # User story:
  # As the operator reading „Abseits des Ziels“ at M,
  # I want its line to say which plan the drift is measured against, also
  # where there is none or there are several,
  # so that the count is never read against a plan that is not there.
  #
  # Acceptance criteria:
  # - A steering tree and no plan: no count, for nothing was measured; the tile
  #   says no target is set.
  # - Two portfolios, each with its own active plan on the tree: „beyond
  #   ±5 pp · several active plans“.
  test "„Abseits des Ziels“ M names no plan, or several, in its line", %{conn: conn} do
    tree = tree!("Steering")
    core = category!(tree, "Core")
    first = Map.put(base_world(name: "First Synthetic"), :tree, tree)
    deposit!(first, "1000", Date.add(Clock.today(), -40))
    dashboard!("Drift", stacked([{"off_target", "M"}]))
    line = fn -> conn |> open("/") |> text("#{@off_target} [data-slot='line']") end

    assert conn |> open("/") |> text("#{@off_target} [data-role='off-target-missing']") ==
             "No target weights set yet."

    second =
      base_world(name: "Second Synthetic", cash_name: "Second Cash", depot_name: "Second Depot")

    for {world, name} <- [{first, "Plan One"}, {Map.put(second, :tree, tree), "Plan Two"}] do
      put_targets!(world, [{core, "1"}])
      name_plan!(world, name)
    end

    assert line.() == "beyond ±5\u00A0pp · several active plans"
  end

  # The rows „Abseits des Ziels“ lists: each category, its drift in points and
  # its drift in money, to the cent.
  defp alerts(page, list) do
    for row <- Floki.find(page, "#{list} tbody tr") do
      [points, _brief] = texts(row, "td.num")
      [amount] = row |> Floki.find(".whole-amount") |> Floki.attribute("title")
      {text(row, "[data-role='drift-alert']"), points, amount}
    end
  end

  # The bar of a row: the weight, the drift and the target's stroke.
  defp bars(page, list, row) do
    page
    |> Floki.find("#{list} tbody .target-bar")
    |> Enum.at(row)
    |> Floki.children()
    |> Floki.attribute("style")
  end

  defp signed(drift), do: Format.signed_percent(drift)
  defp exact(value), do: Format.signed_decimal(value, 2)

  # User story (ADR-0022; ADR-0023):
  # As the operator steering against a target plan,
  # I want the categories off their target listed, the worst first, each with
  # its drift in points and in money and its weight drawn against its target,
  # so that the morning glance answers whether anything needs me and leads to
  # the allocation where I would look.
  #
  # Acceptance criteria:
  # - Six rows are off target: Equity by 26 pp, Satellite 21, Bonds and cash
  #   10, Gold 6, Core 5. At S the figure is six; at L the five largest are
  #   listed, each the route's drift_weight and drift_value, both with their
  #   sign, the weight's bar, the target's stroke and the part between them on
  #   one scale, a link to the allocation; the footer says one more is off.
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
    targets = starter_path!("allocation_targets") <> "?scope=total"
    page = conn |> open("/") |> document()
    list = "#{@off_target}-2"

    assert text(page, "#{@off_target} [data-role='off-target-count'] .widget-figure__value") ==
             "6 categories"

    assert text(page, "#{@off_target} [data-role='off-target-beyond']") == "beyond ±5\u00A0pp"

    read = Map.new(rows(allocation(world)), &{&1["name"], &1})
    drawn = alerts(page, list)
    assert Enum.map(drawn, &elem(&1, 0)) == ~w(Equity Satellite Bonds Cash Gold)
    assert texts(page, "#{list} thead th") == ["Category", "Drift pp", "Drift EUR"]

    for {name, points, amount} <- drawn do
      value = Decimal.new(read[name]["drift_value"])
      assert {name, points, amount} == {name, signed(drift(read[name])), exact(value)}
    end

    # Equity holds 50 % against the 24 % its children's targets add up to, the
    # largest of both is cash's target of 60 %.
    assert bars(page, list, 0) == ["width: 38.1%", "left: 38.1%; width: 41.27%", "left: 38.1%"]

    assert page |> Floki.find("#{list} [data-role='drift-alert']") |> Floki.attribute("href") ==
             List.duplicate(targets, 5)

    assert text(page, "#{list} [data-role='off-target-more']") == "1 more in the list"

    assert text(page, "#{list} h2") == "Off target"

    assert text(page, "#{list} [data-role='attention-basis']") ==
             "View Everything · plan “Plan One” on Steering"

    assert text(page, "#{list} [data-role='attention-explainer']") ==
             "Categories ±5\u00A0pp or more off their target weight, at every tree level."
  end

  # User story (ADR-0024; the closing act of Sprint 46):
  # As the operator with one portfolio in euro and one in dollars,
  # I want each drift in money to name the currency it is in,
  # so that I never read dollars as euro.
  #
  # Acceptance criteria:
  # - With one currency the column's head names it, and no row does.
  # - With two, the head names none and every row its own portfolio's.
  test "a drift in money names its own portfolio's currency", %{conn: conn} do
    tree = tree!("Steering")
    goal = category!(tree, "Goal")
    dashboard!("Drift", stacked([{"off_target", "L"}]))

    planned = fn currency, amount ->
      world = base_world(name: "In #{currency}", currency: currency)
      deposit!(world, amount, Date.add(Clock.today(), -40), currency: currency)
      put_targets!(world, [{goal, "1"}])
    end

    # The head over the drifts in money, and each of them as it is read.
    drawn = fn ->
      page = conn |> open("/") |> document()
      [_name, _points, head | _] = texts(page, "#{@off_target} thead th")
      {head, texts(page, "#{@off_target} tbody td.measured__quiet")}
    end

    planned.("EUR", "1000")
    assert {"Drift EUR", [amount]} = drawn.()
    refute amount =~ "EUR"

    planned.("USD", "400")
    assert {"Drift", amounts} = drawn.()
    assert [dollars, euro] = Enum.sort_by(amounts, &(&1 =~ "EUR"))
    assert euro =~ ~r/1,000\.00 EUR$/
    assert dollars =~ ~r/400\.00 USD$/
  end
end
