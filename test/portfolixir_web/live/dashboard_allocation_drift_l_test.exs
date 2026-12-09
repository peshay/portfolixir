defmodule PortfolixirWeb.DashboardAllocationDriftLTest do
  # Sprint 38 C1 (ADR-0062's amendment of 2026-12-08, point 2; board 03
  # „Allokation und Drift“ L of
  # `design-language/mockups/ux-design-2026-12-08-sprint38/`; ADR-0023):
  # „Allokation und Drift“ at L draws actual and target as two share bars
  # above the top level's table, and the largest drifts one level down as
  # rows under it, each with its drift and its arithmetic to target. Every
  # figure is the allocation read the widget already makes, compared here
  # with GET /api/v1/portfolios/:id/allocation for the same portfolio, tree
  # and view (Everything; the read has no period). Synthetic data only.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Format

  @widget "section[data-widget-kind='allocation_drift']"

  # An order or a verdict, in either language (ADR-0023: arithmetic beside
  # a figure, never an order; AGENTS.md: no advice).
  @order_or_verdict ~r/\b(buy|sell|order|rebalance|should|recommend\w*|advice|signal|kaufen|verkaufen|auftrag|umschichten|sollten?|empfehl\w*|rat)\b/iu

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/u, " ") |> String.trim()

  defp loaded(conn, path \\ "/") do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
    view |> render() |> Floki.parse_document!()
  end

  # A stored dashboard holding the widget at L alone, opened in `locale`.
  defp board(conn, locale \\ "en") do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Drift",
        "layout" => [%{"kind" => "allocation_drift", "size" => "L", "col" => 1, "row" => 1}]
      })

    loaded(conn, "/dashboards/#{dashboard.id}?locale=#{locale}")
  end

  defp wide(doc), do: Floki.find(doc, "#{@widget} [data-form='wide']")
  defp weight(value), do: Format.percent(Decimal.new(value)) <> "%"

  defp category!(tree, name, parent \\ nil) do
    {:ok, category} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        parent_id: parent && parent.id,
        name: name
      })

    category
  end

  defp assign!(security, tree, category) do
    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), security.id, tree.id, category.id)
  end

  # 10,000 deposited: 5,000 in Alpha, 1,000 in Beta, 2,000 in Gamma and
  # 1,000 in Delta, 1,000 left in cash. A steering tree of two levels:
  # Core (Global: Alpha, Regional: Beta) and Satellite (Small: Gamma,
  # Micro: Delta).
  defp two_levels do
    world = base_world()
    today = Clock.today()

    securities =
      for {name, ticker, quantity} <- [
            {"Alpha Works", "ALW", "50"},
            {"Beta Lines", "BTL", "10"},
            {"Gamma Fields", "GMF", "20"},
            {"Delta Yards", "DLY", "10"}
          ] do
        security = create_security!(name: name, ticker: ticker)
        {security, quantity}
      end

    deposit!(world, "10000", Date.add(today, -40))

    [alpha, beta, gamma, delta] =
      for {security, quantity} <- securities do
        buy!(world, security, quantity: quantity, price: "100", date: Date.add(today, -30))
        put_quotes!(security, [{today, "100"}])
        security
      end

    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Steering"})
    core = category!(tree, "Core")
    global = category!(tree, "Global", core)
    regional = category!(tree, "Regional", core)
    satellite = category!(tree, "Satellite")
    small = category!(tree, "Small", satellite)
    micro = category!(tree, "Micro", satellite)

    assign!(alpha, tree, global)
    assign!(beta, tree, regional)
    assign!(gamma, tree, small)
    assign!(delta, tree, micro)

    Map.merge(world, %{
      tree: tree,
      core: core,
      satellite: satellite,
      global: global,
      regional: regional,
      small: small,
      micro: micro
    })
  end

  # Global 30 %, Regional 20 %, Small 5 %, Micro 16 % and cash 29 %: a full
  # plan, Σ 100 %. Held: Global 50 % (+20 pp), Regional 10 % (−10 pp),
  # Small 20 % (+15 pp), Micro 10 % (−6 pp); Core 60 % against its
  # children's 50 % (+10 pp), Satellite 30 % against 21 % (+9 pp), cash
  # 10 % against 29 % (−19 pp).
  defp plan!(world) do
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.tree.id, [
        %{"category_id" => world.global.id, "target_weight" => "0.30"},
        %{"category_id" => world.regional.id, "target_weight" => "0.20"},
        %{"category_id" => world.small.id, "target_weight" => "0.05"},
        %{"category_id" => world.micro.id, "target_weight" => "0.16"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.29"))
    world
  end

  defp allocation(world),
    do:
      api(
        "/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{world.tree.id}"
      )

  # The read's top-level rows and cash, as the table lists them.
  defp top_rows(answer) do
    answer["categories"]
    |> Enum.filter(&(&1["depth"] == 0))
    |> Enum.map(&{&1["name"], &1})
    |> Kernel.++([{"Cash", answer["cash"]}])
  end

  defp parts(doc, of),
    do:
      Floki.find(
        wide(doc),
        "[data-role='drift-share'][data-of='#{of}'] [data-role='drift-share-part']"
      )

  defp attribute(node, name), do: node |> Floki.attribute(name) |> List.first()

  # The style's declarations of a part, as a map.
  defp style(part) do
    part
    |> attribute("style")
    |> String.split(";", trim: true)
    |> Map.new(fn declaration ->
      [property, value] = String.split(declaration, ":", parts: 2)
      {String.trim(property), String.trim(value)}
    end)
  end

  defp percent_of(value, scale) do
    value
    |> Decimal.new()
    |> Decimal.mult(100)
    |> Decimal.div(scale)
    |> Decimal.round(2)
    |> Decimal.to_string(:normal)
    |> Kernel.<>("%")
  end

  # User story:
  # As the operator reading „Allokation und Drift“ at L,
  # I want actual and target drawn as two share bars above the table,
  # each part in its category's colour and as wide as its weight,
  # so that I see the deviation at a glance and read its figures in the
  # table under the bars, which names every part.
  #
  # Acceptance criteria:
  # - The „Actual“ bar draws one part per table row with a weight above
  #   zero, in the table's order; each part's weight is the read's
  #   actual_weight, its width that weight in percent, and its row's
  #   „Actual“ cell says the same weight.
  # - The „Target“ bar draws one part per row with a target; each part's
  #   weight is the read's drift_target_weight, the „Target“ the table
  #   shows.
  # - Both bars' parts sum to the table's weights: 100 % each here.
  # - Every part's colour is its row's swatch in the table, so no part is
  #   named by colour alone.
  test "the share bars' parts are the table's actual and target weights", %{conn: conn} do
    world = two_levels() |> plan!()
    answer = allocation(world)
    doc = loaded(conn)

    rows = top_rows(answer)
    table = Floki.find(wide(doc), "[data-role='allocation-drift-row']")
    assert Enum.map(table, &attribute(&1, "data-name")) == ["Core", "Satellite", "Cash"]

    for {of, field, cell} <- [
          {"actual", "actual_weight", "drift-actual"},
          {"target", "drift_target_weight", "drift-target"}
        ] do
      drawn = parts(doc, of)
      expected = for {name, row} <- rows, row[field], do: {name, row[field]}

      assert Enum.map(drawn, &attribute(&1, "data-name")) == Enum.map(expected, &elem(&1, 0)),
             "the #{of} bar's parts are not the table's rows"

      for {part, {name, value}} <- Enum.zip(drawn, expected) do
        assert Decimal.equal?(Decimal.new(attribute(part, "data-weight")), Decimal.new(value))
        assert style(part)["width"] == percent_of(value, 1)

        [row] =
          Floki.find(wide(doc), "[data-role='allocation-drift-row'][data-name='#{name}']")

        assert text(Floki.find(row, "[data-role='#{cell}']")) == weight(value)

        [swatch] = Floki.find(row, "[data-role='drift-swatch']")
        assert style(swatch)["background"] == style(part)["background"]
      end

      sum =
        Enum.reduce(expected, Decimal.new(0), fn {_name, value}, acc ->
          Decimal.add(acc, Decimal.new(value))
        end)

      assert Decimal.equal?(sum, 1), "the #{of} bar's parts sum to #{sum}"
    end
  end

  # User story:
  # As the operator whose plan's targets sum to more than 100 %,
  # I want both bars drawn to one scale,
  # so that the target bar is not cut at the tile's edge and the two bars
  # still compare part by part.
  #
  # Acceptance criteria:
  # - Core 60 % and Satellite 30 % with a cash target of 15 % (Σ 105 %,
  #   a full plan drawn as entered): each part is its weight ÷ 1.05 wide,
  #   in both bars; its weight stays the read's.
  test "a plan above 100 % draws both bars to the larger sum", %{conn: conn} do
    world = two_levels()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.tree.id, [
        %{"category_id" => world.core.id, "target_weight" => "0.60"},
        %{"category_id" => world.satellite.id, "target_weight" => "0.30"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.15"))
    answer = allocation(world)
    doc = loaded(conn)
    scale = Decimal.new("1.05")

    for {of, field} <- [{"actual", "actual_weight"}, {"target", "drift_target_weight"}] do
      expected = for {name, row} <- top_rows(answer), row[field], do: {name, row[field]}
      drawn = parts(doc, of)
      assert length(drawn) == length(expected)

      for {part, {_name, value}} <- Enum.zip(drawn, expected) do
        assert Decimal.equal?(Decimal.new(attribute(part, "data-weight")), Decimal.new(value))
        assert style(part)["width"] == percent_of(value, scale)
      end
    end
  end

  # User story:
  # As the operator reading „Allokation und Drift“ at L,
  # I want the largest drifts one level under the top level as rows,
  # each with its drift and the arithmetic to its target,
  # so that I see where inside a category the deviation sits, without a
  # sentence to read through.
  #
  # Acceptance criteria:
  # - Under a heading „Largest drifts one level down“ („Größte
  #   Abweichungen darunter“), the second level's rows off target
  #   (±5 pp or more, the widget's one rule), the largest drift first,
  #   three at most: Global (+20 pp), Small (+15 pp), Regional (−10 pp);
  #   Micro (−6 pp) is the fourth and left out, and a line under the rows
  #   counts it: „and 1 more off target“ („und 1 weitere abseits des
  #   Ziels“), so no row off target is left out unsaid.
  # - Each row's drift is the read's drift_weight in signed points, its
  #   arithmetic the read's drift_value with the sign turned, two places,
  #   in the base currency.
  # - The rows carry no order and no verdict word, in English or German
  #   (ADR-0023).
  # - The note under them is one line: „≈ to target: display only, no
  #   order“, without the deeper rows' amounts it listed until Sprint 38.
  test "the largest drifts one level down are rows with their drift and arithmetic",
       %{conn: conn} do
    world = two_levels() |> plan!()
    answer = allocation(world)
    doc = loaded(conn)

    by_name = Map.new(answer["categories"], &{&1["name"], &1})
    [block] = Floki.find(wide(doc), "[data-role='allocation-drift-deeper']")

    assert text(Floki.find(block, "[data-role='allocation-drift-deeper-heading']")) ==
             "Largest drifts one level down"

    deeper = Floki.find(block, "[data-role='allocation-drift-deeper-row']")
    assert Enum.map(deeper, &attribute(&1, "data-name")) == ["Global", "Small", "Regional"]

    for row <- deeper do
      name = attribute(row, "data-name")
      read = by_name[name]
      assert read["depth"] == 1
      drift = Decimal.new(read["drift_weight"])
      sign = if Decimal.negative?(drift), do: "−", else: "+"

      assert text(Floki.find(row, "[data-role='drift-points']")) ==
               sign <> Format.percent(Decimal.abs(drift)) <> " pp"

      [arithmetic] = Floki.find(row, "[data-role='drift-arithmetic'][data-name='#{name}']")

      assert text(Floki.find(arithmetic, ".num")) ==
               Format.signed_decimal(Decimal.negate(Decimal.new(read["drift_value"])), 2)

      assert text(arithmetic) =~ answer["base_currency"]
    end

    assert text(Floki.find(block, "[data-role='allocation-drift-deeper-rest']")) ==
             "and 1 more off target"

    refute text(block) =~ @order_or_verdict

    assert text(Floki.find(wide(doc), "[data-role='allocation-drift-note']")) ==
             "≈ to target: display only, no order"

    # The same rows in German, under the board's heading.
    german = board(conn, "de")
    [block] = Floki.find(wide(german), "[data-role='allocation-drift-deeper']")

    assert text(Floki.find(block, "[data-role='allocation-drift-deeper-heading']")) ==
             "Größte Abweichungen darunter"

    assert text(Floki.find(block, "[data-role='allocation-drift-deeper-rest']")) ==
             "und 1 weitere abseits des Ziels"

    refute text(block) =~ @order_or_verdict
    refute text(Floki.find(wide(german), "[data-role='drift-share']")) =~ @order_or_verdict
  end

  # User story:
  # As the operator whose steering tree has one level,
  # I want no second block,
  # so that the tile says nothing about a level that is not there.
  #
  # Acceptance criteria:
  # - Core 50 % (Satellite without a target) and a cash target of 50 %,
  #   no subcategory: the bars and the table, no block of deeper rows and
  #   no heading for one.
  test "a plan without a second level draws no second block", %{conn: conn} do
    world = base_world()
    today = Clock.today()
    alpha = create_security!(name: "Alpha Works", ticker: "ALW")
    deposit!(world, "1000", Date.add(today, -40))
    buy!(world, alpha, quantity: "5", price: "100", date: Date.add(today, -30))
    put_quotes!(alpha, [{today, "100"}])
    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Steering"})
    core = category!(tree, "Core")
    _satellite = category!(tree, "Satellite")
    assign!(alpha, tree, core)

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => core.id, "target_weight" => "0.5"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.5"))
    doc = loaded(conn)

    assert parts(doc, "actual") != []
    assert Floki.find(wide(doc), "[data-role='allocation-drift-row']") != []
    assert Floki.find(doc, "#{@widget} [data-role='allocation-drift-deeper']") == []
  end

  # User story:
  # As the operator whose second level is on target,
  # I want no block of deeper rows,
  # so that the tile lists a deeper row only where it is off target.
  #
  # Acceptance criteria:
  # - Global 50 % held against 48 %, Regional 10 % against 12 %, Small
  #   20 % against 18 %, Micro 10 % against 12 %, cash 10 % against 10 %:
  #   every row within ±5 pp, the bars drawn, no second block.
  test "a plan whose second level is within ±5 pp draws no second block", %{conn: conn} do
    world = two_levels()

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.tree.id, [
        %{"category_id" => world.global.id, "target_weight" => "0.48"},
        %{"category_id" => world.regional.id, "target_weight" => "0.12"},
        %{"category_id" => world.small.id, "target_weight" => "0.18"},
        %{"category_id" => world.micro.id, "target_weight" => "0.12"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.10"))
    answer = allocation(world)

    assert Enum.all?(answer["categories"], fn row ->
             Decimal.lt?(Decimal.abs(Decimal.new(row["drift_weight"])), Decimal.new("0.05"))
           end)

    doc = loaded(conn)
    assert parts(doc, "target") != []
    assert Floki.find(doc, "#{@widget} [data-role='allocation-drift-deeper']") == []
  end

  # User story:
  # As the operator without an active plan, or without a steering tree,
  # I want the widget's existing quiet state,
  # so that no bar or row stands for a target that is not there.
  #
  # Acceptance criteria:
  # - A tree with categories and no plan: the table of actual weights and
  #   its basis line „No active plan …: the actual weights alone“, as
  #   before; no share bar and no second block.
  # - No tree: „No classification to steer by yet.“, no share bar.
  test "no plan draws the existing empty state", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", Date.add(Clock.today(), -40))
    doc = board(conn)

    assert text(Floki.find(doc, "#{@widget} [data-role='allocation-drift-empty']")) ==
             "No classification to steer by yet."

    assert Floki.find(doc, "#{@widget} [data-role='drift-share']") == []

    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Steering"})
    core = category!(tree, "Core")
    _global = category!(tree, "Global", core)
    doc = board(conn)

    assert text(Floki.find(doc, "#{@widget} [data-role='allocation-drift-basis']")) =~
             "No active plan on Steering: the actual weights alone."

    assert Floki.find(wide(doc), "[data-role='allocation-drift-row']") != []
    assert Floki.find(doc, "#{@widget} [data-role='drift-share']") == []
    assert Floki.find(doc, "#{@widget} [data-role='allocation-drift-deeper']") == []
  end
end
