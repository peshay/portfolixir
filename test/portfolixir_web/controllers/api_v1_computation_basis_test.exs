defmodule PortfolixirWeb.ApiV1ComputationBasisTest do
  # The rule of AGENTS.md that every metric states its computation basis in its
  # payload, over the reads that answer a metric. What a read's basis says
  # stands in the read's own file.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.CrashFixtures, only: [manual_window!: 3]
  import Portfolixir.CycleFixtures, only: [synthetic_cycle_coin!: 0]
  import Portfolixir.WorldFixtures, only: [holding_world!: 0]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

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
  test "a metric's read names its input, window, reference and gaps" do
    %{portfolio: %{id: portfolio}, security: %{id: security}} = holding_world!()
    coin = synthetic_cycle_coin!()
    crash = manual_window!("Synthetic Fall", -30, -10)
    book = "/portfolios/#{portfolio}"
    benchmark = "benchmark=security:#{security}"

    cycles = [["series", "description"], "window_rule", ["series", "gaps"]]
    calibration = ~w(start_close end_close resolution reference excluded)

    reads = [
      {"/securities/#{security}/metrics", [], @parts},
      {"/securities/#{security}/dossier", ["metrics"], @parts},
      {"/securities/#{coin.id}/cycles", [], cycles},
      {"/predictions/calibration", [], calibration},
      {"/realized_gains", [], @report_parts},
      {"/external_flows", [], @report_parts},
      {"/costs", [], @report_parts},
      {book <> "/income", [], @report_parts},
      {"/sales/hindsight", [], @parts},
      {"/sales/hindsight?" <> benchmark, [], @parts},
      {book <> "/performance", [], @parts},
      {book <> "/performance/benchmark?" <> benchmark, [], @parts},
      {book <> "/performance/contribution", [], @parts},
      {book <> "/performance/bands", [], @parts},
      {"/performance", [], @parts},
      {"/performance/benchmark?" <> benchmark, [], @parts},
      {"/performance/contribution", [], @parts},
      {"/performance/bands", [], @parts},
      {"/movers", ["price_return"], @parts},
      {"/movers", ["contribution"], @parts},
      {book <> "/risk", ["metrics"], @parts},
      {book <> "/policy_findings", [], @parts},
      {"/crashes", [], ~w(input_series comparison gaps)},
      {"/crashes/#{crash}/rankings", [], @parts}
    ]

    unstated =
      for {path, place, parts} <- reads,
          basis = basis(path, place),
          part <- parts,
          not stated?(basis, part),
          do: {path, place, part}

    assert unstated == []
  end

  defp basis(path, place) do
    body = api_conn() |> get("/api/v1" <> path) |> json_response(200)
    get_in(body, ["data" | place] ++ ["computation_basis"]) || flunk("#{path} states no basis")
  end

  defp stated?(basis, "reference"), do: is_map_key(basis, "reference")
  defp stated?(basis, part), do: get_in(basis, List.wrap(part)) not in [nil, "", %{}]
end
