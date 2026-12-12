defmodule PortfolixirWeb.PeriodResultOneOwnerTest do
  # Sprint 40 P2 (#1604, R-048; plan D-9): the period's result, end value −
  # start value − net external flows, has one owner. `Performance.summarise/2`
  # answers it as `result`, GET /api/v1/performance serves it as a Decimal
  # string with its basis, and the three surfaces that printed their own
  # subtraction (`KeyFigures.result/1`, `PerformanceSection`'s badge and
  # `DashboardLive`'s „Gesamtwert“ companion) print the read's figure. Each
  # figure here is compared with the API's answer for the same scope
  # (Everything) and the same period (1Y). Synthetic data only.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Format

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.split() |> Enum.join(" ")

  # Invented figures, all in EUR, every date relative to today, so the 1Y
  # window holds a start value, a deposit and a price move:
  #
  #   −500 days  deposit 5000; −480 buy Alpha 10 @ 100 (close 100)
  #   −400 days  close 110: the start value is 1100 + 4000 cash = 5100
  #   −100 days  deposit 1000, inside the window
  #   −50 days   close 130; today close 125
  #
  # End value 1250 + 5000 cash = 6250, so the result is 6250 − 5100 − 1000
  # = 150.
  defp world do
    today = Clock.today()
    world = base_world(name: "Owner", cash_name: "Cash", depot_name: "Depot")
    alpha = create_security!(name: "Alpha Owner Fund", ticker: "AOF")

    deposit!(world, "5000", Date.add(today, -500))
    buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -480))
    deposit!(world, "1000", Date.add(today, -100))

    put_quotes!(alpha, [
      {Date.add(today, -480), "100"},
      {Date.add(today, -400), "110"},
      {Date.add(today, -50), "130"},
      {today, "125"}
    ])

    world
  end

  defp money(value), do: Format.signed_decimal(Decimal.new(value), 2) <> " EUR"

  # User story (S40 P2, #1604):
  # As the operator's agent reading a period's result,
  # I want the performance read to answer it,
  # so that I take the figure the screens print instead of subtracting it
  # myself, and it is the contribution read's sum to the digit.
  #
  # Acceptance criteria:
  # - GET /api/v1/performance answers `result` as a Decimal string, the
  #   end value less the start value less the net external flows.
  # - It equals the contribution read's `totals.result` for the same scope
  #   and period, exactly.
  # - The basis says what `result` is.
  test "the performance read's result is the contribution read's totals.result" do
    world()

    perf = api("/api/v1/performance?period=1y")
    contribution = api("/api/v1/performance/contribution?period=1y")

    assert is_binary(perf["result"])
    assert Decimal.equal?(Decimal.new(perf["result"]), Decimal.new("150"))

    assert Decimal.equal?(
             Decimal.new(perf["result"]),
             Decimal.new(contribution["totals"]["result"])
           )

    assert Decimal.equal?(
             Decimal.new(perf["result"]),
             perf["end_value"]
             |> Decimal.new()
             |> Decimal.sub(Decimal.new(perf["start_value"]))
             |> Decimal.sub(Decimal.new(perf["net_external_flows"]))
           )

    assert perf["computation_basis"]["assumptions"] =~
             "result = end_value − start_value − net_external_flows"

    # A scope with nothing to walk answers a result of 0, never a missing one.
    empty = api("/api/v1/performance?period=1y&year=1999")
    assert Decimal.equal?(Decimal.new(empty["result"]), Decimal.new("0"))
  end

  # User story (S40 P2, #1604):
  # As the operator reading a period's result on a dashboard and on Wealth,
  # I want every surface to print the performance read's figure,
  # so that the three places never compute it three ways.
  #
  # Acceptance criteria:
  # - „Gesamtwert“ M's result companion, „Kennzahlen“ M's and Wealth's
  #   period badge print GET /api/v1/performance's `result` for the 1Y
  #   period, the period named beside each.
  test "the three surfaces print the read's result for the period", %{conn: conn} do
    world()

    layout = [
      %{"kind" => "total_value", "size" => "M", "col" => 1, "row" => 1},
      %{"kind" => "wealth_key_figures", "size" => "M", "col" => 7, "row" => 1}
    ]

    {:ok, _dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Owner", "layout" => layout})

    {:ok, view, _html} = live(conn, "/")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    for kind <- ~w(total_value wealth_key_figures) do
      {:ok, params} = Widgets.source_params(kind, "1y", Clock.today())
      perf = api("/api/v1/performance?" <> URI.encode_query(params))
      assert Decimal.equal?(Decimal.new(perf["result"]), Decimal.new("150"))
    end

    perf = api("/api/v1/performance?period=1y")

    # „Gesamtwert“ M (DashboardLive's companion).
    total = Floki.find(doc, "[data-role='total-result']")
    assert text(Floki.find(total, "dt")) == "Result · 1Y"
    assert text(Floki.find(total, "dd")) == money(perf["result"])

    # „Kennzahlen“ M (KeyFigures).
    key_figures = Floki.find(doc, "[data-role='kf-result']")
    assert text(Floki.find(key_figures, "dt")) == "Result · 1Y"
    assert text(Floki.find(key_figures, "dd")) == money(perf["result"])

    # Wealth's period badge (PerformanceSection), over the same 1Y.
    {:ok, wealth, _html} = live(conn, "/portfolio")
    render_async(wealth)

    badge =
      wealth |> render() |> Floki.parse_document!() |> Floki.find("[data-role='period-badge']")

    assert text(Floki.find(badge, "[data-role='period-badge-money']")) == money(perf["result"])
    assert text(Floki.find(badge, ".perf-badge-period")) == "(1Y)"
  end

  # The period result is subtracted in one place, `Performance.summarise/2`.
  # A plain source check, kept simple on purpose: Sprint 40's P1 gate
  # (test/invariants/page_figures_have_a_twin_test.exs) registers every
  # Decimal call in the web layer and replaces this test.
  test "no surface and no other read subtracts the period result itself" do
    for path <- [
          "lib/portfolixir_web/live/dashboard/widgets/key_figures.ex",
          "lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
          "lib/portfolixir_web/live/dashboard_live.ex",
          "lib/portfolixir/portfolios/performance/contribution.ex"
        ] do
      source = File.read!(path)
      refute source =~ ~r/Decimal\.sub\((summary|performance|result)\.start_value\)/, path

      refute source =~ ~r/Decimal\.sub\((summary|performance|result)\.net_external_flows\)/,
             path
    end
  end
end
