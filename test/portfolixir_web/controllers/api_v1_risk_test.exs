defmodule PortfolixirWeb.ApiV1RiskTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      portfolio!: 1,
      put_quote!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 1, api_data: 1, api_data: 2, api_errors: 1]

  alias Portfolixir.Catalog.AssetClasses

  @quoted_on ~D[2026-01-03]

  defp equity!(name, ticker),
    do: create_security!(name: name, ticker: ticker, asset_class: "equity")

  # A world whose steerable basis is exactly 1000 EUR: stocks of 600, 90 and
  # 50 and an ETF of 260, priced from stored quotes.
  defp risk_world do
    world = base_world()
    deposit!(world, "2000", ~D[2026-01-01])

    for {name, asset_class, quantity, price} <- [
          {"Stock Big", "equity", "6", "100"},
          {"Stock Mid", "equity", "9", "10"},
          {"Stock Small", "equity", "5", "10"},
          {"Big World ETF", "etf", "26", "10"}
        ] do
      security = create_security!(name: name, ticker: nil, asset_class: asset_class)
      buy!(world, security, quantity: quantity, price: price)
      put_quote!(security, @quoted_on, price)
    end

    world
  end

  defp path(portfolio), do: "/api/v1/portfolios/#{portfolio.id}/risk"

  # What the lens says of the risk world where nothing is asked: the largest
  # holdings with their weight and severity, how many of them it lists at
  # most, the HHI, the caps and what is over them.
  @default_lens %{
    top_n: 10,
    holdings: [
      {"Stock Big", "60", "hard"},
      {"Big World ETF", "26", "warn"},
      {"Stock Mid", "9", "warn"},
      {"Stock Small", "5", "ok"}
    ],
    hhi: %{"value" => "4382", "band" => "concentrated"},
    caps: %{},
    violations: []
  }

  defp lens(data) do
    %{
      top_n: data["top_n"],
      holdings:
        for(
          row <- data["top_holdings"],
          do: {row["security_name"], row["weight"], row["severity"]}
        ),
      hhi: data["hhi"],
      caps: data["asset_class_caps"],
      violations: data["asset_class_violations"]
    }
  end

  # User story (FR10; FR-40, ADR-0047 §3, §6 and §9):
  # As an API client (and the LLM I connect over MCP),
  # I want the portfolio's concentration, its volatility, drawdown and
  # risk-adjusted return and the Top-N correlation matrix from one endpoint,
  # so that I rebuild none of them from the valuation, the classifications
  # and the daily series myself.
  #
  # Acceptance criteria:
  # - The largest names with their weight and severity and the Top-N applied,
  #   the HHI value and band, and the steerable basis, as Decimal strings;
  #   caps are opt-in, so none asked is no violation.
  # - `metrics`: every metric per window with value (a Decimal string or
  #   null), window, observations, required and insufficient_data; the shared
  #   computation_basis sits once inside it.
  # - A drawdown of exactly 0 names no peak, trough or recovery date.
  # - At the default risk_free_rate the basis's reference says the figure is
  #   return per unit of risk; the rate is echoed on each window.
  test "serves the concentration lens and the portfolio metrics as Decimal strings" do
    world = risk_world()
    data = api_data(path(world.portfolio))

    assert data["portfolio_id"] == world.portfolio.id
    assert data["base_currency"] == "EUR"
    assert data["steerable_basis"] == "1000"
    assert lens(data) == @default_lens

    metrics = data["metrics"]

    for key <- ~w(volatility max_drawdown risk_adjusted_return),
        window <- ~w(30d 90d 365d) do
      metric = metrics[key][window]

      assert Map.has_key?(metric, "value")
      assert is_nil(metric["value"]) or is_binary(metric["value"])
      assert %{"start_date" => _, "end_date" => _} = metric["window"]
      assert is_integer(metric["observations"])
      assert is_integer(metric["required"])
      assert is_boolean(metric["insufficient_data"])
    end

    assert metrics["volatility"]["30d"]["required"] == 20

    assert %{
             "value" => "0",
             "required" => 2,
             "peak_date" => nil,
             "trough_date" => nil,
             "recovery_date" => nil
           } = metrics["max_drawdown"]["30d"]

    assert metrics["risk_adjusted_return"]["90d"]["risk_free_rate"] == "0"
    assert metrics["computation_basis"]["reference"] =~ "return per unit of risk"
    assert metrics["computation_basis"]["input_series"] =~ "flow-adjusted"
    assert metrics["computation_basis"]["assumptions"] =~ "√365"

    correlations = metrics["correlations"]
    assert correlations["security_ids"] == Enum.map(data["top_holdings"], & &1["security_id"])
    assert length(correlations["pairs"]) == 6
    assert correlations["excluded"] == []

    for pair <- correlations["pairs"] do
      assert pair["required"] == 60
      assert is_integer(pair["observations"])
    end
  end

  # User story (test review C-31):
  # As the agent reading how concentrated a portfolio is,
  # I want the read's note to name the scale of each figure beside it,
  # so that an HHI of 5200 is not read against a scale that ends at 100.
  #
  # Acceptance criteria:
  # - One holding is a weight of 100 and an HHI of 10000; 60 and 40 are an
  #   HHI of 5200.
  # - risk_note puts the weights and caps on 0-100 and the HHI on 0-10000,
  #   the same words whatever the portfolio holds.
  # - A holding below zero counts with its negative value: 1000 beside -500 are
  #   weights of 200 and -100 and an HHI of 50000, and the note says that a
  #   figure can then lie outside its range, and where such a holding is listed.
  test "risk_note names the scale of the weights and that of the HHI" do
    note =
      "Weights and caps are on a 0-100 percentage scale, the HHI on 0-10000, over the " <>
        "steerable basis"

    world = base_world()
    first = equity!("First Stock", "ONE")
    second = equity!("Second Stock", "TWO")
    deposit!(world, "2000", ~D[2026-01-01])

    buy!(world, first, quantity: "6", price: "100")
    put_quote!(first, @quoted_on, "100")
    one = api_data(path(world.portfolio))

    assert Enum.map(one["top_holdings"], & &1["weight"]) == ["100"]
    assert one["hhi"] == %{"value" => "10000", "band" => "concentrated"}
    assert String.starts_with?(one["risk_note"], note), one["risk_note"]

    buy!(world, second, quantity: "4", price: "100")
    put_quote!(second, @quoted_on, "100")
    two = api_data(path(world.portfolio))

    assert Enum.map(two["top_holdings"], & &1["weight"]) == ["60", "40"]
    assert two["hhi"] == %{"value" => "5200", "band" => "concentrated"}
    assert two["risk_note"] == one["risk_note"]

    oversold = base_world()
    held = equity!("Held Stock", "HLD")
    sold = equity!("Sold Stock", "SLD")
    deposit!(oversold, "2000", ~D[2026-01-01])
    buy!(oversold, held, quantity: "10", price: "100")
    sell!(oversold, sold, quantity: "5", price: "100")
    put_quote!(held, @quoted_on, "100")
    put_quote!(sold, @quoted_on, "100")
    below_zero = api_data(path(oversold.portfolio))

    assert below_zero["steerable_basis"] == "500"
    assert Enum.map(below_zero["top_holdings"], & &1["weight"]) == ["200", "-100"]
    assert below_zero["hhi"] == %{"value" => "50000", "band" => "concentrated"}
    assert below_zero["risk_note"] == one["risk_note"]

    assert String.ends_with?(
             one["risk_note"],
             " A holding below zero (GET /api/v1/holdings/negative) counts with its negative " <>
               "value; a weight and the HHI can then lie outside these ranges."
           ),
           one["risk_note"]
  end

  # User story (FR10):
  # As the operator's agent with thresholds of my own,
  # I want each figure of the lens measured against the limits I ask for,
  # so that a generic limit never decides what I report.
  #
  # Acceptance criteria:
  # - Each override changes its own figure and no other: the length of the
  #   list, the HHI's band, a stock's severity, an ETF's severity.
  # - Of the asset classes asked for, the ones above their cap come back with
  #   the overage in percentage points, beside the caps applied.
  test "an override changes its own figure and nothing else" do
    world = risk_world()

    for {name, query, changed} <- [
          # Equity is at 74 %, the ETF's 26 % is under its cap.
          {"asset class caps", "asset_class_caps[equity]=50&asset_class_caps[etf]=30",
           %{
             caps: %{"equity" => "50", "etf" => "30"},
             violations: [
               %{
                 "asset_class" => "equity",
                 "current_weight" => "74",
                 "cap" => "50",
                 "overage" => "24"
               }
             ]
           }},
          {"the length of the list", "top_n=2",
           %{
             top_n: 2,
             holdings: [{"Stock Big", "60", "hard"}, {"Big World ETF", "26", "warn"}]
           }},
          {"the HHI's bands", "hhi_bands[low]=5000&hhi_bands[high]=6000",
           %{hhi: %{"value" => "4382", "band" => "low"}}},
          {"a stock's limits", "stock_thresholds[warn]=50&stock_thresholds[hard]=70",
           %{
             holdings: [
               {"Stock Big", "60", "warn"},
               {"Big World ETF", "26", "warn"},
               {"Stock Mid", "9", "ok"},
               {"Stock Small", "5", "ok"}
             ]
           }},
          {"an ETF's limit", "etf_thresholds[warn]=50",
           %{
             holdings: [
               {"Stock Big", "60", "hard"},
               {"Big World ETF", "26", "ok"},
               {"Stock Mid", "9", "warn"},
               {"Stock Small", "5", "ok"}
             ]
           }}
        ] do
      assert lens(api_data(path(world.portfolio) <> "?" <> query)) ==
               Map.merge(@default_lens, changed),
             name
    end
  end

  # User story (architecture review 2026-11, R-018; decision AD-9):
  # As the agent asking whether any asset class is over its cap,
  # I want a cap on a word that is no asset class refused by name,
  # so that an empty list of violations never stands for a cap that met no
  # class.
  #
  # Acceptance criteria:
  # - A key of `asset_class_caps` outside the asset class codes answers 422
  #   `errors["asset_class_caps[<key>]"]`, naming the codes; a right cap
  #   beside it is refused with it, so nothing is applied in part.
  # - An inner key `hhi_bands`, `stock_thresholds` or `etf_thresholds` does
  #   not take answers 422 `errors["<map>[<key>]"]` naming the keys it takes.
  test "refuses a cap, a band or a threshold on a word it does not know" do
    path = path(portfolio!("Synthetic Bare"))

    codes =
      "asset_class_caps takes only the asset class codes " <>
        Enum.join(AssetClasses.codes(), ", ")

    for {key, query, takes} <- [
          {"asset_class_caps[stock]", "asset_class_caps[stock]=50", codes},
          {"asset_class_caps[equities]", "asset_class_caps[equities]=50", codes},
          {"asset_class_caps[Equity]", "asset_class_caps[Equity]=50", codes},
          {"asset_class_caps[EQUITY]", "asset_class_caps[EQUITY]=50", codes},
          {"asset_class_caps[aktien]", "asset_class_caps[aktien]=50", codes},
          {"asset_class_caps[stock]", "asset_class_caps[stock]=50&asset_class_caps[etf]=30",
           codes},
          {"hhi_bands[hig]", "hhi_bands[hig]=20000", "hhi_bands takes only low, high"},
          {"stock_thresholds[hrad]", "stock_thresholds[hrad]=101",
           "stock_thresholds takes only warn, hard"},
          {"stock_thresholds[warning]", "stock_thresholds[warning]=101",
           "stock_thresholds takes only warn, hard"},
          {"etf_thresholds[hard]", "etf_thresholds[hard]=10", "etf_thresholds takes only warn"}
        ],
        do: assert(api_errors(path <> "?" <> query) == %{key => ["is unknown: " <> takes]}, query)
  end

  # User story (FR10; ADR-0046's rate bound; E25 S4, G15):
  # As the operator's agent,
  # I want a parameter the lens cannot read refused by its name,
  # so that a typo costs me one round trip, never a server error and never an
  # answer that ignored it.
  #
  # Acceptance criteria:
  # - A top_n below 1, a value that is no decimal, a negative one, NaN or an
  #   infinity, and a plain value where a map belongs, are a 422 naming the
  #   parameter alone.
  # - So is a risk_free_rate that is no decimal or lies outside the bound.
  test "refuses a parameter it cannot read, naming it" do
    path = path(portfolio!("Synthetic Bare"))

    for {field, query} <- [
          {"top_n", "top_n=0"},
          {"asset_class_caps", "asset_class_caps[equity]=abc"},
          {"asset_class_caps", "asset_class_caps[equity]=-5"},
          {"asset_class_caps", "asset_class_caps[equity]=NaN"},
          {"asset_class_caps", "asset_class_caps[equity]=Infinity"},
          {"asset_class_caps", "asset_class_caps=5"},
          {"hhi_bands", "hhi_bands[low]=abc"},
          {"hhi_bands", "hhi_bands[low]=NaN"},
          {"hhi_bands", "hhi_bands=5"},
          {"stock_thresholds", "stock_thresholds[hard]=abc"},
          {"stock_thresholds", "stock_thresholds[warn]=Infinity"},
          {"stock_thresholds", "stock_thresholds=5"},
          {"etf_thresholds", "etf_thresholds[warn]=abc"},
          {"etf_thresholds", "etf_thresholds=5"},
          {"risk_free_rate", "risk_free_rate=abc"},
          {"risk_free_rate", "risk_free_rate="},
          {"risk_free_rate", "risk_free_rate=NaN"},
          {"risk_free_rate", "risk_free_rate=11"},
          {"risk_free_rate", "risk_free_rate=-1"}
        ] do
      assert api_errors(path <> "?" <> query) == %{field => ["is invalid"]}, query
    end
  end

  # User story (ADR-0047 §3):
  # As the operator's agent,
  # I want the risk-adjusted return over the risk-free rate I name,
  # so that I compare it with what my cash would have earned.
  #
  # Acceptance criteria:
  # - The rate is a Decimal string, echoed on each window and named in the
  #   basis; equal rates read equal.
  # - A rate too small for a float is a rate, never a server error.
  test "takes the risk_free_rate as a Decimal string and echoes it" do
    world = risk_world()

    for {given, echoed} <- [
          {"0.02", "0.02"},
          {"0.020000", "0.02"},
          {"-0", "0"},
          {"1e-308", "0." <> String.duplicate("0", 307) <> "1"},
          {"1e-400", "0." <> String.duplicate("0", 399) <> "1"},
          {"-1e-309", "-0." <> String.duplicate("0", 308) <> "1"}
        ] do
      metrics = api_data(path(world.portfolio), risk_free_rate: given)["metrics"]

      for window <- ~w(30d 90d 365d),
          do: assert(metrics["risk_adjusted_return"][window]["risk_free_rate"] == echoed, given)

      assert metrics["computation_basis"]["reference"] =~ "risk_free_rate #{echoed}", given
    end
  end

  test "returns 404 for an unknown portfolio", %{conn: conn} do
    body = conn |> api_conn() |> get("/api/v1/portfolios/999999/risk") |> json_response(404)
    assert body["errors"]["detail"] == "not found"
  end
end
