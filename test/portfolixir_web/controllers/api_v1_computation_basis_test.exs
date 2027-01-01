defmodule PortfolixirWeb.ApiV1ComputationBasisTest do
  # The rule of AGENTS.md that every metric states its computation basis in its
  # payload, over the reads listed here. The list is kept by hand: nothing finds
  # a new metric's read, so whoever adds one adds its row. A read known to break
  # the rule stands in a list of its own. What a read's basis says stands in the
  # read's own file.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.CrashFixtures, only: [manual_window!: 3]
  import Portfolixir.CycleFixtures, only: [synthetic_cycle_coin!: 0]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, holding_world!: 0, tree!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  @parts ~w(input_series window reference gaps)
  # The reports over bookings name their input "series".
  @report_parts ~w(series window reference gaps)

  # User story (AGENTS.md, Hard Rules; the cross-cutting rule for FR-39 to
  # FR-42, FR-47 and FR-48):
  # As the operator's agent reading a figure I did not compute,
  # I want each metric's answer to say what it was read from, over which
  # window, against what, and what was left out,
  # so that I can check the figure without asking the documentation.
  #
  # Acceptance criteria:
  # - Each read below names its input series, its window and its treatment of gaps in
  #   its computation_basis, and its reference: the series, rate or benchmark,
  #   or null where the figure is compared with nothing.
  # - Three reads name the parts in words of their own: the cycles and the crash
  #   windows, whose windows are what they answer, and the calibration.
  # - The one read known to state less, the allocation, still leaves out exactly
  #   the parts named here: the day it states them, its row moves up to the
  #   others.
  test "a metric's read names its input, window, reference and gaps" do
    %{portfolio: %{id: portfolio}, security: %{id: security}} = holding_world!()
    coin = synthetic_cycle_coin!()
    crash = manual_window!("Synthetic Fall", -30, -10)
    book = "/portfolios/#{portfolio}"
    benchmark = "benchmark=security:#{security}"

    bond = create_security!(asset_class: "government_bond")
    tree = tree!("Synthetic Tree")

    cycles = [["series", "description"], "window_rule", ["series", "gaps"]]
    calibration = ~w(start_close end_close resolution reference excluded)

    reads = [
      {"/securities/#{security}/metrics", [], @parts},
      {"/securities/#{security}/dossier", ["metrics"], @parts},
      {"/securities/#{bond.id}", ["bond", "nominal_held"], @parts},
      {"/securities/#{bond.id}", ["bond", "remaining_term"], @parts},
      {"/securities/#{bond.id}", ["bond", "current_yield"], @parts},
      {"/securities/#{bond.id}", ["bond", "yield_to_maturity"], @parts},
      {"/securities/#{coin.id}/cycles", [], cycles},
      {"/predictions/calibration", [], calibration},
      {"/realized_gains", [], @report_parts},
      {"/external_flows", [], @report_parts},
      {"/costs", [], @report_parts},
      {"/income", [], @report_parts},
      {book <> "/income", [], @report_parts},
      {"/sales/hindsight", [], @parts},
      {"/sales/hindsight?" <> benchmark, [], @parts},
      {"/valuation", ["by_asset_class"], @parts},
      {book <> "/performance", [], @parts},
      {book <> "/performance?calendar=true", ["calendar"], @parts},
      {book <> "/performance/benchmark?" <> benchmark, [], @parts},
      {book <> "/performance/contribution", [], @parts},
      {book <> "/performance/bands", [], @parts},
      {book <> "/trading_activity", [], @parts},
      {"/trading_activity", [], @parts},
      {"/performance", [], @parts},
      {"/performance/benchmark?" <> benchmark, [], @parts},
      {"/performance/contribution", [], @parts},
      {"/performance/bands", [], @parts},
      {"/movers", ["price_return"], @parts},
      {"/movers", ["contribution"], @parts},
      {book <> "/risk", ["metrics"], @parts},
      {book <> "/policy_findings", [], @parts},
      {"/crashes", [], ~w(input_series comparison gaps)},
      {"/crashes/#{crash}/rankings", [], @parts},
      {"/crashes/comparison", [], @parts}
    ]

    # Its basis is the position rows' drift share alone.
    incomplete = [
      {book <> "/allocation?classification_id=#{tree.id}", [], ~w(input_series window reference)}
    ]

    left_out =
      for {path, place, parts} <- reads,
          missing = unstated(path, place, parts),
          missing != [],
          do: {path, place, missing}

    assert left_out == []

    known =
      for {path, place, _missing} <- incomplete,
          do: {path, place, unstated(path, place, @parts)}

    assert known == incomplete
  end

  # The parts the read of `path` leaves out of the basis at `place`.
  defp unstated(path, place, parts) do
    basis = get_in(api_data("/api/v1" <> path), place ++ ["computation_basis"])
    Enum.reject(parts, &stated?(basis || %{}, &1))
  end

  defp stated?(basis, "reference"), do: is_map_key(basis, "reference")
  defp stated?(basis, part), do: get_in(basis, List.wrap(part)) not in [nil, "", %{}]
end
