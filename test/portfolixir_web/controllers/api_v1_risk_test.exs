defmodule PortfolixirWeb.ApiV1RiskTest do
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, create_security!: 1, buy!: 3, sell!: 3, deposit!: 3]

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.Quotes

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  defp equity!(name, ticker),
    do: create_security!(name: name, ticker: ticker, asset_class: "equity")

  defp etf!(name, ticker),
    do: create_security!(name: name, ticker: ticker, asset_class: "etf")

  defp quote!(security, close) do
    {:ok, _} =
      Quotes.upsert_many(security.id, [%{date: ~D[2026-01-03], close: close, source: "manual"}])
  end

  # Builds a world whose steerable basis is exactly 1000 EUR, priced from stored
  # quotes (so the API path needs no test-only price overrides).
  defp risk_world do
    world = base_world()

    stock_big = equity!("Stock Big", "BIG")
    stock_mid = equity!("Stock Mid", "MID")
    stock_small = equity!("Stock Small", "SML")
    big_etf = etf!("Big World ETF", "WRLD")

    deposit!(world, "2000", ~D[2026-01-01])

    buy!(world, stock_big, quantity: "6", price: "100")
    buy!(world, stock_mid, quantity: "9", price: "10")
    buy!(world, stock_small, quantity: "5", price: "10")
    buy!(world, big_etf, quantity: "26", price: "10")

    quote!(stock_big, "100")
    quote!(stock_mid, "10")
    quote!(stock_small, "10")
    quote!(big_etf, "10")

    Map.merge(world, %{
      stock_big: stock_big,
      stock_mid: stock_mid,
      stock_small: stock_small,
      big_etf: big_etf
    })
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want the portfolio's risk/concentration lens from one endpoint,
  # so that single-name and asset-class concentration are visible without
  # joining the valuation and the classifications by hand.
  #
  # Acceptance criteria:
  # - GET /portfolios/:id/risk returns the Top-N single names (weight Decimal
  #   string + severity), the HHI value/band and the steerable basis.
  # - Asset-class caps are opt-in via a request param; only classes over cap come
  #   back, with the overage in percentage points.
  # - top_n overrides the default of 10. An unknown portfolio returns 404.
  test "returns the risk lens with Decimal strings and severities", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk")
      |> json_response(200)

    data = body["data"]

    assert data["portfolio_id"] == world.portfolio.id
    assert data["base_currency"] == "EUR"
    assert data["steerable_basis"] == "1000"

    weights = Map.new(data["top_holdings"], &{&1["security_id"], &1})

    assert Enum.map(data["top_holdings"], & &1["security_id"]) == [
             world.stock_big.id,
             world.big_etf.id,
             world.stock_mid.id,
             world.stock_small.id
           ]

    assert weights[world.stock_big.id]["weight"] == "60"
    assert weights[world.stock_big.id]["severity"] == "hard"
    assert weights[world.stock_mid.id]["severity"] == "warn"
    assert weights[world.stock_small.id]["severity"] == "ok"
    assert weights[world.big_etf.id]["weight"] == "26"
    assert weights[world.big_etf.id]["severity"] == "warn"

    assert data["hhi"]["value"] == "4382"
    assert data["hhi"]["band"] == "concentrated"

    # Caps are opt-in: none requested -> no violations.
    assert data["asset_class_violations"] == []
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
  test "risk_note names the scale of the weights and that of the HHI", %{conn: conn} do
    note =
      "Weights and caps are on a 0-100 percentage scale, the HHI on 0-10000, over the " <>
        "steerable basis"

    world = base_world()
    first = equity!("First Stock", "ONE")
    second = equity!("Second Stock", "TWO")
    deposit!(world, "2000", ~D[2026-01-01])

    read = fn world ->
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk")
      |> json_response(200)
      |> Map.fetch!("data")
    end

    buy!(world, first, quantity: "6", price: "100")
    quote!(first, "100")
    one = read.(world)

    assert Enum.map(one["top_holdings"], & &1["weight"]) == ["100"]
    assert one["hhi"] == %{"value" => "10000", "band" => "concentrated"}
    assert String.starts_with?(one["risk_note"], note), one["risk_note"]

    buy!(world, second, quantity: "4", price: "100")
    quote!(second, "100")
    two = read.(world)

    assert Enum.map(two["top_holdings"], & &1["weight"]) == ["60", "40"]
    assert two["hhi"] == %{"value" => "5200", "band" => "concentrated"}
    assert two["risk_note"] == one["risk_note"]

    oversold = base_world()
    held = equity!("Held Stock", "HLD")
    sold = equity!("Sold Stock", "SLD")
    deposit!(oversold, "2000", ~D[2026-01-01])
    buy!(oversold, held, quantity: "10", price: "100")
    sell!(oversold, sold, quantity: "5", price: "100")
    quote!(held, "100")
    quote!(sold, "100")
    below_zero = read.(oversold)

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

  test "returns asset-class cap violations when caps are requested", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get(
        "/api/v1/portfolios/#{world.portfolio.id}/risk" <>
          "?asset_class_caps[equity]=50&asset_class_caps[etf]=30"
      )
      |> json_response(200)

    # Equity = 74% > 50% cap; ETF = 26% <= 30% so it is omitted.
    assert [violation] = body["data"]["asset_class_violations"]
    assert violation["asset_class"] == "equity"
    assert violation["current_weight"] == "74"
    assert violation["cap"] == "50"
    assert violation["overage"] == "24"
  end

  # User story (architecture review 2026-11, R-018; decision AD-9):
  # As the agent asking whether any asset class is over its cap,
  # I want a cap on a word that is no asset class refused by name, and the
  # caps the answer applied stated in it,
  # so that an empty list of violations never stands for a cap that met no
  # class.
  #
  # Acceptance criteria:
  # - A key of `asset_class_caps` outside the asset class codes answers 422
  #   `errors["asset_class_caps[<key>]"]`, naming the codes; a right cap
  #   beside it is refused with it, so nothing is applied in part.
  # - An inner key `hhi_bands`, `stock_thresholds` or `etf_thresholds` does
  #   not take answers 422 `errors["<map>[<key>]"]` naming the keys it takes.
  # - The answer carries `asset_class_caps`, the caps it applied, as decimal
  #   strings keyed by class; `{}` when none was asked.
  test "refuses a cap on a word that is no asset class and echoes the caps it applied",
       %{conn: conn} do
    world = risk_world()
    path = "/api/v1/portfolios/#{world.portfolio.id}/risk"

    applied =
      conn
      |> api_conn()
      |> get(path <> "?asset_class_caps[equity]=50&asset_class_caps[etf]=30")
      |> json_response(200)

    assert applied["data"]["asset_class_caps"] == %{"equity" => "50", "etf" => "30"}
    assert [%{"asset_class" => "equity"}] = applied["data"]["asset_class_violations"]

    none = conn |> api_conn() |> get(path) |> json_response(200)
    assert none["data"]["asset_class_caps"] == %{}

    codes = Enum.join(AssetClasses.codes(), ", ")
    refusal = ["is unknown: asset_class_caps takes only the asset class codes " <> codes]

    for key <- ~w(stock equities Equity EQUITY aktien) do
      body =
        conn |> api_conn() |> get(path <> "?asset_class_caps[#{key}]=50") |> json_response(422)

      assert body["errors"] == %{"asset_class_caps[#{key}]" => refusal}, key
    end

    beside =
      conn
      |> api_conn()
      |> get(path <> "?asset_class_caps[stock]=50&asset_class_caps[etf]=30")
      |> json_response(422)

    assert beside["errors"] == %{"asset_class_caps[stock]" => refusal}

    for {query, key, takes} <- [
          {"hhi_bands[hig]=20000", "hhi_bands[hig]", "hhi_bands takes only low, high"},
          {"stock_thresholds[hrad]=101", "stock_thresholds[hrad]",
           "stock_thresholds takes only warn, hard"},
          {"stock_thresholds[warning]=101", "stock_thresholds[warning]",
           "stock_thresholds takes only warn, hard"},
          {"etf_thresholds[hard]=10", "etf_thresholds[hard]", "etf_thresholds takes only warn"}
        ] do
      body = conn |> api_conn() |> get(path <> "?" <> query) |> json_response(422)
      assert body["errors"] == %{key => ["is unknown: " <> takes]}, query
    end
  end

  test "top_n overrides the default Top-N length", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?top_n=2")
      |> json_response(200)

    assert Enum.map(body["data"]["top_holdings"], & &1["security_id"]) == [
             world.stock_big.id,
             world.big_etf.id
           ]
  end

  test "rejects an invalid top_n with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?top_n=0")
      |> json_response(422)

    assert body["errors"]["top_n"] == ["is invalid"]
  end

  test "returns 404 for an unknown portfolio", %{conn: conn} do
    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/999999/risk")
      |> json_response(404)

    assert body["errors"]["detail"] == "not found"
  end

  test "hhi_bands override reclassifies the HHI band", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get(
        "/api/v1/portfolios/#{world.portfolio.id}/risk" <>
          "?hhi_bands[low]=5000&hhi_bands[high]=6000"
      )
      |> json_response(200)

    # HHI 4382 now falls below the raised low cutoff of 5000.
    assert body["data"]["hhi"]["value"] == "4382"
    assert body["data"]["hhi"]["band"] == "low"
  end

  test "stock_thresholds override reclassifies single-name severity", %{conn: conn} do
    world = risk_world()

    weights =
      conn
      |> api_conn()
      |> get(
        "/api/v1/portfolios/#{world.portfolio.id}/risk" <>
          "?stock_thresholds[warn]=50&stock_thresholds[hard]=70"
      )
      |> json_response(200)
      |> get_in(["data", "top_holdings"])
      |> Map.new(&{&1["security_id"], &1})

    # 60% now sits between the raised warn(50)/hard(70) cutoffs -> warn, not hard.
    assert weights[world.stock_big.id]["severity"] == "warn"
    assert weights[world.stock_mid.id]["severity"] == "ok"
  end

  test "etf_thresholds override reclassifies ETF severity", %{conn: conn} do
    world = risk_world()

    weights =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?etf_thresholds[warn]=50")
      |> json_response(200)
      |> get_in(["data", "top_holdings"])
      |> Map.new(&{&1["security_id"], &1})

    # The 26% ETF drops below the raised warn cutoff of 50 -> ok.
    assert weights[world.big_etf.id]["severity"] == "ok"
  end

  test "rejects a malformed asset-class cap with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?asset_class_caps[equity]=abc")
      |> json_response(422)

    assert body["errors"]["asset_class_caps"] == ["is invalid"]
  end

  test "rejects a negative asset-class cap with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?asset_class_caps[equity]=-5")
      |> json_response(422)

    assert body["errors"]["asset_class_caps"] == ["is invalid"]
  end

  test "rejects a non-map asset_class_caps with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?asset_class_caps=5")
      |> json_response(422)

    assert body["errors"]["asset_class_caps"] == ["is invalid"]
  end

  test "rejects malformed hhi_bands with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?hhi_bands[low]=abc")
      |> json_response(422)

    assert body["errors"]["hhi_bands"] == ["is invalid"]
  end

  test "rejects a non-map hhi_bands with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?hhi_bands=5")
      |> json_response(422)

    assert body["errors"]["hhi_bands"] == ["is invalid"]
  end

  test "rejects malformed stock_thresholds with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?stock_thresholds[hard]=abc")
      |> json_response(422)

    assert body["errors"]["stock_thresholds"] == ["is invalid"]
  end

  test "rejects a non-map stock_thresholds with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?stock_thresholds=5")
      |> json_response(422)

    assert body["errors"]["stock_thresholds"] == ["is invalid"]
  end

  test "rejects malformed etf_thresholds with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?etf_thresholds[warn]=abc")
      |> json_response(422)

    assert body["errors"]["etf_thresholds"] == ["is invalid"]
  end

  test "rejects a non-map etf_thresholds with 422", %{conn: conn} do
    world = risk_world()

    body =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk?etf_thresholds=5")
      |> json_response(422)

    assert body["errors"]["etf_thresholds"] == ["is invalid"]
  end

  # User story (FR-40, ADR-0047 §3, §6 and §9):
  # As the operator's agent reading a portfolio's risk,
  # I want the portfolio's volatility, drawdown, risk-adjusted return and the
  # Top-N correlation matrix on the risk read I already poll,
  # so that I do not rebuild them from the daily valuation series myself.
  #
  # Acceptance criteria:
  # - The risk read carries `metrics`, additively: every metric per window with
  #   value (a Decimal string or null), window, observations, required and
  #   insufficient_data; the shared computation_basis sits once inside it.
  # - At the default risk_free_rate the basis's reference says the figure is
  #   return per unit of risk; the rate is echoed on each window.
  # - A risk_free_rate that is not a Decimal, or lies outside ADR-0046's rate
  #   bound, is a 422 naming the field.
  test "carries the portfolio metrics additively, with required on every metric", %{conn: conn} do
    world = risk_world()

    data =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk")
      |> json_response(200)
      |> Map.fetch!("data")

    # The lens is unchanged.
    assert data["hhi"]["band"]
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
    assert metrics["max_drawdown"]["30d"]["required"] == 2
    assert metrics["risk_adjusted_return"]["90d"]["risk_free_rate"] == "0"
    assert metrics["computation_basis"]["reference"] =~ "return per unit of risk"
    assert metrics["computation_basis"]["input_series"] =~ "flow-adjusted"
    assert metrics["computation_basis"]["assumptions"] =~ "√365"

    correlations = metrics["correlations"]
    assert length(correlations["security_ids"]) == 4
    assert length(correlations["pairs"]) == 6
    assert correlations["excluded"] == []

    for pair <- correlations["pairs"] do
      assert pair["required"] == 60
      assert is_integer(pair["observations"])
    end
  end

  # User story (#1343, Sprint 22 U4, board 02 ④):
  # As the operator's agent reading the risk of a cash-only portfolio,
  # I want a maximum drawdown of exactly 0 to serve no peak, trough or
  # recovery date,
  # so that I do not report a decline that never happened.
  #
  # Acceptance criteria:
  # - Every window's max_drawdown reads "0" with peak_date,
  #   trough_date and recovery_date null, and is not insufficient_data.
  # - The computation basis says a drawdown of exactly 0 carries null dates.
  test "a zero drawdown serves null peak, trough and recovery dates", %{conn: conn} do
    world = base_world()
    deposit!(world, "1000", Date.add(Date.utc_today(), -400))

    metrics =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{world.portfolio.id}/risk")
      |> json_response(200)
      |> get_in(["data", "metrics"])

    for window <- ~w(30d 90d 365d) do
      drawdown = metrics["max_drawdown"][window]
      assert drawdown["value"] == "0"
      refute drawdown["insufficient_data"]
      assert drawdown["peak_date"] == nil
      assert drawdown["trough_date"] == nil
      assert drawdown["recovery_date"] == nil
    end

    assert metrics["computation_basis"]["gaps"] =~
             "A max_drawdown of exactly 0 carries null peak_date, trough_date and recovery_date"
  end

  test "takes risk_free_rate as a Decimal string and refuses a malformed one", %{conn: conn} do
    world = risk_world()
    path = "/api/v1/portfolios/#{world.portfolio.id}/risk"

    metrics =
      conn
      |> api_conn()
      |> get(path, %{"risk_free_rate" => "0.02"})
      |> json_response(200)
      |> get_in(["data", "metrics"])

    assert metrics["risk_adjusted_return"]["30d"]["risk_free_rate"] == "0.02"
    assert metrics["computation_basis"]["reference"] =~ "0.02"

    for bad <- ["abc", "11", "-1", ""] do
      body = conn |> api_conn() |> get(path, %{"risk_free_rate" => bad}) |> json_response(422)
      assert body["errors"]["risk_free_rate"] == ["is invalid"], "#{inspect(bad)} was accepted"
    end
  end

  # Acceptance criteria (closing-act findings, error contract):
  # - A subnormal but in-bound risk_free_rate is a rate, not a crash: 200.
  # - Equal rates read equal: "0.020000" echoes as "0.02", "-0" as "0".
  # - A NaN or infinite cap or band is a 422 naming the field, never a 500
  #   and never a silent "no violation".
  test "risk_free_rate and the lens overrides at their numeric edges", %{conn: conn} do
    world = risk_world()
    path = "/api/v1/portfolios/#{world.portfolio.id}/risk"

    for tiny <- ["1e-308", "1e-400", "-1e-309"] do
      metrics =
        conn
        |> api_conn()
        |> get(path, %{"risk_free_rate" => tiny})
        |> json_response(200)
        |> get_in(["data", "metrics"])

      assert metrics["risk_adjusted_return"]["30d"]["risk_free_rate"]
    end

    for {raw, echoed} <- [{"0.020000", "0.02"}, {"-0", "0"}] do
      metrics =
        conn
        |> api_conn()
        |> get(path, %{"risk_free_rate" => raw})
        |> json_response(200)
        |> get_in(["data", "metrics"])

      assert metrics["risk_adjusted_return"]["30d"]["risk_free_rate"] == echoed
    end

    for {query, field} <- [
          {"asset_class_caps[equity]=NaN", "asset_class_caps"},
          {"asset_class_caps[equity]=Infinity", "asset_class_caps"},
          {"hhi_bands[low]=NaN", "hhi_bands"},
          {"stock_thresholds[warn]=Infinity", "stock_thresholds"}
        ] do
      body = conn |> api_conn() |> get(path <> "?" <> query) |> json_response(422)
      assert body["errors"][field] == ["is invalid"], query
    end
  end
end
