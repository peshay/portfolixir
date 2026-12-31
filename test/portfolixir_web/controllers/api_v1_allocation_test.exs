defmodule PortfolixirWeb.ApiV1AllocationTest do
  # GET /portfolios/:id/allocation: what a client reads of an allocation. How
  # its figures come about varies in portfolios/allocation_test.exs and
  # portfolios/allocation_positions_test.exs; `include_positions` and
  # `min_drift` stand in api_v1_read_ergonomics_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      bucket!: 1,
      category!: 2,
      category!: 3,
      create_security!: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      hold!: 3,
      put_quote!: 3,
      put_targets!: 2,
      put_targets!: 3,
      sell!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Targets

  defp path(world), do: "/api/v1/portfolios/#{world.portfolio.id}/allocation"

  defp read(world, tree, params \\ []),
    do: api_data(path(world), [classification_id: tree.id] ++ params)

  # The named fields of each row, in this order; a row must carry every one.
  defp fields(rows, names) when is_list(rows), do: Enum.map(rows, &fields(&1, names))
  defp fields(%{} = row, names), do: Enum.map(names, &Map.fetch!(row, &1))

  @category ~w(name target_source has_target target_weight child_target_sum market_value
               actual_weight drift_target_weight drift_weight drift_value)
  @position ~w(security_name quantity market_value drift_value rebalance_quantity unit_price
               hint_basis price_date)
  @cash ~w(market_value actual_weight has_target target_weight drift_target_weight drift_weight
           drift_value)
  @sums ~w(total_value top_level_target_sum deep_target_sum unallocated_remainder drift_basis)

  # User story (Sprint 37 A1 and A3; #1484, #1518, #1519; ADR-0040 and
  # ADR-0023, amendments of 2026-12-05):
  # As an API client (and the LLM I connect over MCP),
  # I want one read to answer each category's value, target and drift, where
  # its target comes from, and whether it has one at all,
  # so that my weekly drift check never re-derives a target from the tree and
  # never reads "sell all of it" for a holding the plan leaves alone.
  #
  # Acceptance criteria:
  # - Every weight and value is a Decimal string.
  # - A row carries the id of its category, a position that of its security: a
  #   target is written back by id, and two categories can share a name.
  # - `target_source` is "own", "children" for a blank parent, "positions" or
  #   null; `child_target_sum` is null without a target below the row.
  # - A row without a target serves `has_target` false and null for its drift
  #   and its positions' hints, the cash row too; a stored 0 is a target.
  # - `computation_basis` names what a position's drift is and what has none,
  #   a position valued at 0 among them, and what `unit_price` is.
  # - A hint carries the price it was divided by, that price's day, and
  #   whether it is the position's own or a share of its category's.
  test "an allocation names each row's target, its source and the drift against it" do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])
    tree = tree!("Strategy")

    [core, satellite, rest, loose] =
      for name <- ["Core", "Satellite", "Rest", "Loose"], do: category!(tree, name)

    [one, two] = for name <- ["One", "Two"], do: category!(tree, name, parent_id: satellite.id)

    # 1000 in all, so no cash is left.
    fund_core = hold!(world, core, "600")
    hold!(world, one, "200")
    fund_two = hold!(world, two, "100")
    hold!(world, loose, "100")

    # Never quoted and half of it sold off at 0: the rest is valued at 0.
    worthless = create_security!(name: "Worthless", ticker: nil)
    assign!(worthless, core)
    deliver_untraded!(world, worthless, "20")
    sell!(world, worthless, quantity: "10", price: "0")

    put_targets!(world, [{core, "0.54"}, {one, "0.2"}, {two, fund_two, "0.1"}, {rest, "0.16"}])

    data = read(world, tree)

    assert fields(data["categories"], @category) == [
             ["Core", "own", true, "0.54", nil, "600", "0.6", "0.54", "0.06", "60"],
             ["Satellite", "children", true, "0.3", "0.3", "300", "0.3", "0.3", "0", "0"],
             ["One", "own", true, "0.2", nil, "200", "0.2", "0.2", "0", "0"],
             ["Two", "positions", true, "0.1", nil, "100", "0.1", "0.1", "0", "0"],
             ["Rest", "own", true, "0.16", nil, "0", "0", "0.16", "-0.16", "-160"],
             ["Loose", nil, false, "0", nil, "100", "0.1", nil, nil, nil]
           ]

    assert fields(data["categories"], ["category_id"]) ==
             Enum.map([core, satellite, one, two, rest, loose], &[&1.id])

    [core_row, _satellite, _one, _two, _rest, loose_row] = data["categories"]

    assert fields(core_row["positions"], ["security_id"]) == [[fund_core.id], [worthless.id]]

    assert fields(core_row["positions"], @position) == [
             ["Core fund", "10", "600", "60", "1", "60", "category_share", "2026-01-02"],
             ["Worthless", "10", "0", nil, nil, nil, nil, "2026-01-02"]
           ]

    assert fields(loose_row["positions"], @position) ==
             [["Loose fund", "10", "100", nil, nil, nil, nil, "2026-01-02"]]

    assert fields(data["cash"], @cash) == ["0", "0", false, "0", nil, nil, nil]
    assert fields(data, @sums) == ["1000", "1", "1", "0", "full_plan"]

    assert data["computation_basis"]["drift_value"] =~ "market value"
    assert data["computation_basis"]["unit_price"] =~ "base currency"
    assert Enum.any?(data["computation_basis"]["gaps"], &(&1 =~ "valued at 0"))

    # A threshold never selects a row without a target.
    selected = fn -> fields(read(world, tree, min_drift: "0.05")["categories"], ["name"]) end
    assert selected.() == [["Core"], ["Rest"]]

    # A stored 0 is a target, on a category and on the cash row.
    put_targets!(world, [{loose, "0"}])
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, Decimal.new("0"))
    data = read(world, tree)

    assert %{"name" => "Loose"} = loose_row = List.last(data["categories"])

    assert fields(loose_row, @category) ==
             ["Loose", "own", true, "0", nil, "100", "0.1", "0", "0.1", "100"]

    assert fields(loose_row["positions"], @position) ==
             [["Loose fund", "10", "100", "100", "10", "10", "category_share", "2026-01-02"]]

    assert fields(data["cash"], @cash) == ["0", "0", true, "0", "0", "0", "0"]
    assert selected.() == [["Core"], ["Rest"], ["Loose"]]
  end

  # User story:
  # As an API client (and the LLM I connect over MCP) steering by a cash
  # target beside category targets,
  # I want each drift served with the target it was measured against,
  # so that I read "3 pp over" for 8 % of cash held against 5 % and never
  # divide to check a drift.
  #
  # Acceptance criteria (ADR-0040, amendment of 2026-12-05, points 4 to 6):
  # - Short of 100 % with a cash target: a category's drift is measured
  #   against target × (1 − cash target) / (sum − cash target), served as
  #   drift_target_weight, a Decimal string; the cash row's against its own.
  # - The cash target counts in the plan's sum and not in `deep_target_sum`.
  test "a row names the target its drift was measured against, the cash row's never scaled" do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    hold!(world, core, "920")
    put_targets!(world, [{core, "0.55"}])

    # The deprecated portfolio field writes the whole portfolio's cash target.
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}"
    patch = %{"portfolio" => %{"cash_target_weight" => "0.05"}}
    assert json_response(api_request(:patch, portfolio, patch), 200)

    data = read(world, tree)
    assert fields(data, @sums) == ["1000", "0.6", "0.55", "0.4", "allocated_portion"]

    # Core fills what the cash target leaves: 0.55 × 0.95 / 0.55 = 0.95.
    assert [row] = data["categories"]

    assert fields(row, @category) ==
             ["Core", "own", true, "0.55", nil, "920", "0.92", "0.95", "-0.03", "-30"]

    assert fields(data["cash"], @cash) == ["80", "0.08", true, "0.05", "0.05", "0.03", "30"]

    # A position without a target of its own names none.
    assert fields(row["positions"], ~w(target_weight drift_target_weight drift_weight)) ==
             [[nil, nil, nil]]
  end

  # User story:
  # As an API client reading the allocation under a view,
  # I want the SOLL side of the allocation to reflect that view's plan (ADR-0020),
  # so that the drift table steers against the view's coherent 100% plan, not the
  # Gesamt one.
  #
  # Acceptance criteria:
  # - GET allocation?view=<id> echoes the active view (#445), holds what the
  #   view shows, and reports the view's plan, not the Gesamt plan's.
  test "an allocation under a view holds the view's positions against the view's plan" do
    world = base_world()
    tree = tree!("Strategy")
    [core, satellite] = for name <- ["Core", "Satellite"], do: category!(tree, name)
    shown = hold!(world, core, "600")
    hold!(world, satellite, "400")

    bucket = bucket!("Shown")
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, shown, [bucket.id])
    view = view!("Stocks", [bucket])
    put_targets!(world, [{core, "0.4"}, {satellite, "0.6"}])
    put_targets!(world, [{core, "0.9"}, {satellite, "0.1"}], view: view)

    data = read(world, tree, view: view.id)

    assert data["view"] == %{"id" => view.id, "name" => view.name}
    assert data["total_value"] == "600"

    assert fields(data["categories"], ~w(name market_value target_weight drift_weight)) == [
             ["Core", "600", "0.9", "0.1"],
             ["Satellite", "0", "0.1", "-0.1"]
           ]
  end

  # User story (#481 slice 2a, ADR-0030 — the owner's own words):
  # As an API client (and the LLM I connect over MCP),
  # I want the allocation to report position SOLL — including positions I do
  # not own yet, visible with IST 0 — and the category's EFFECTIVE target,
  # so that the machine-readable plan view matches what the owner steers.
  #
  # Acceptance criteria:
  # - Each allocation category carries `conflict` and `has_stale`; its
  #   `target_weight` is the effective target (position sum wins).
  # - Each position row carries `target_weight`, `drift_weight` (strings) and
  #   `held`; a SOLL-only row reports IST 0 and the indicative quantity at the
  #   latest quote, with that price and its date.
  # - A figure that does not end is served with every digit it was computed
  #   with (ADR-0016): the display rounds, the API does not.
  test "an allocation shows position targets, of positions not held yet too" do
    world = base_world()
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    held = hold!(world, core, "1200")
    wanted = create_security!(name: "Next Buy", ticker: nil)
    assign!(wanted, core)
    put_quote!(wanted, ~D[2026-06-01], "60")

    # Of 0.75 in all, so 0.5 is compared as two thirds and 0.25 as one.
    put_targets!(world, [{core, "0.6"}, {core, held, "0.5"}, {core, wanted, "0.25"}])

    data = read(world, tree)

    assert data["top_level_target_sum"] == "0.75"
    assert [category] = data["categories"]
    assert fields(category, ~w(target_weight conflict has_stale)) == ["0.75", true, false]

    names = ~w(security_name held quantity market_value weight target_weight drift_weight
               drift_value rebalance_quantity unit_price hint_basis stale quote_date)

    assert fields(category["positions"], names) == [
             ["Core fund", true, "10", "1200", "1", "0.5"] ++
               ["0.3333333333333333333333333333333333", "400"] ++
               ["3.333333333333333333333333333333333", "120", "own_target", false, nil],
             ["Next Buy", false, "0", "0", "0", "0.25"] ++
               ["-0.3333333333333333333333333333333333", "-400"] ++
               ["-6.666666666666666666666666666666667", "60", "own_target", false, "2026-06-01"]
           ]
  end

  test "an allocation needs a classification, and answers 404 for one it does not find" do
    world = base_world()
    not_found = %{"errors" => %{"detail" => "not found"}}

    for {params, status, answer} <- [
          {[], 422, %{"errors" => %{"classification_id" => ["is required"]}}},
          {[classification_id: "abc"], 404, not_found},
          {[classification_id: 999_999], 404, not_found}
        ] do
      assert {params, api_conn() |> get(path(world), params) |> json_response(status)} ==
               {params, answer}
    end
  end
end
