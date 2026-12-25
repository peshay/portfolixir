defmodule PortfolixirWeb.Api.V1.SaleHindsightControllerTest do
  # `GET /api/v1/sales/hindsight`: what a sale missed, and with
  # `include=reinvestment` what its money bought instead (ADR-0057 §4). The
  # figures are held by
  # test/portfolixir/portfolios/performance/sale_hindsight_test.exs and its
  # neighbours; here is the wire: strings, filters, the benchmark, refusals.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quotes!: 2, sell!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2, api_errors: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock

  @path "/api/v1/sales/hindsight"

  # A sale on 2025-01-15 whose 1m, 3m and 12m spans have passed by today, and
  # one three days ago whose spans have not.
  defp world do
    world = base_world()
    security = create_security!(name: "Synthetic Sold Fund")
    put_quotes!(security, [{~D[2025-01-15], "100"}, {~D[2025-02-14], "110"}])
    sale = sell!(world, security, quantity: "10", price: "101.50", date: ~D[2025-01-15])

    day = Date.add(Clock.today(), -3)
    fresh = create_security!(name: "Synthetic Recent Fund")
    put_quotes!(fresh, [{day, "40"}])
    recent = sell!(world, fresh, quantity: "1", price: "40", date: day)

    Map.merge(world, %{security: security, sale: sale, recent: recent})
  end

  # A sale whose money went into one buy five days later, and one whose money
  # went nowhere within 30 days.
  defp switch_world do
    world = base_world()
    sold = create_security!(name: "Synthetic Switched Fund")
    bought = create_security!(name: "Synthetic Bought Fund")
    idle = create_security!(name: "Synthetic Idle Fund")
    put_quotes!(sold, [{~D[2025-01-15], "100"}, {~D[2025-02-14], "110"}])
    put_quotes!(bought, [{~D[2025-02-14], "210"}])

    # Proceeds 10 x 100 = 1000; the buy's debit 5 x 200 = 1000.
    sale = sell!(world, sold, quantity: "10", price: "100", date: ~D[2025-01-15])
    buy = buy!(world, bought, quantity: "5", price: "200", date: ~D[2025-01-20])
    alone = sell!(world, idle, quantity: "1", price: "40", date: ~D[2024-03-01])

    Map.merge(world, %{sale: sale, buy: buy, bought: bought, alone: alone})
  end

  defp row(data, sale), do: Enum.find(data["rows"], &(&1["sale_id"] == sale.id))
  defp span(row, label), do: Enum.find(row["spans"], &(&1["span"] == label))
  defp ids(data), do: Enum.map(data["rows"], & &1["sale_id"])

  # User story (I18):
  # As the agent asked what the operator's sales missed,
  # I want one read answering every sale with its four spans,
  # so that I hand over the server's figures rather than recompute them.
  #
  # Acceptance criteria:
  # - A row names the sale, its day, security, booked quantity and price and
  #   the close it starts from; every figure is a decimal string.
  # - Each span states its end, its days and the return, or that it is still
  #   to come or cannot be told, and why.
  # - The answer states its day, its spans and the basis of its figures.
  test "each sale is answered with its four spans, newest first" do
    world = world()
    data = api_data(@path)

    assert {data["as_of"], data["spans"]} ==
             {Date.to_iso8601(Clock.today()), ["1m", "3m", "12m", "latest"]}

    assert {data["benchmark"], data["include"]} == {nil, []}
    assert {data["limit"], data["truncated"]} == {100, false}
    assert ids(data) == [world.recent.id, world.sale.id]

    row = row(data, world.sale)

    start = %{
      "stands_for" => "2025-01-15",
      "date" => "2025-01-15",
      "close" => "100",
      "stored_close" => "100",
      "source" => "manual",
      "fx_rate" => "1",
      "eur_value" => "100"
    }

    assert Map.delete(row, "spans") == %{
             "sale_id" => world.sale.id,
             "portfolio_id" => world.portfolio.id,
             "securities_account_id" => world.depot.id,
             "date" => "2025-01-15",
             "security" => %{
               "id" => world.security.id,
               "name" => "Synthetic Sold Fund",
               "currency_code" => "EUR"
             },
             "quantity" => "10",
             "price" => "101.5",
             "currency_code" => "EUR",
             "start" => start,
             "start_reason" => nil
           }

    assert span(row, "1m") == %{
             "span" => "1m",
             "end_on" => "2025-02-15",
             "days" => 31,
             "status" => "complete",
             "reason" => nil,
             "security" => %{
               "return" => "0.1",
               "start" => start,
               "end" => %{
                 start
                 | "stands_for" => "2025-02-15",
                   "date" => "2025-02-14",
                   "close" => "110",
                   "stored_close" => "110",
                   "eur_value" => "110"
               }
             },
             "benchmark" => nil,
             "difference" => nil
           }

    # 2025-04-15 has no close in the seven days before it.
    assert %{"status" => "incomplete", "reason" => "no_end_close"} = span(row, "3m")

    assert %{"status" => "pending", "security" => nil} =
             data |> row(world.recent) |> span("1m")

    for key <- ~w(input_series window reference gaps price_only sales booked_price),
        do: assert(is_binary(data["computation_basis"][key]), key)
  end

  # User story (ADR-0046 and its amendment of 2026-11-07; #1416):
  # As the agent comparing a sale with a rate, an index or a fund still held,
  # I want `benchmark=` read as the benchmark comparison reads it,
  # so that one spelling works on both reads, and a security without a price is
  # refused, never silently compared against.
  #
  # Acceptance criteria:
  # - The answer echoes the benchmark and gives each span its return and the
  #   difference; without one both are null.
  # - The basis says whether the security is a benchmark by its flag or as a
  #   holding.
  # - A value that is no benchmark answers 422 on `benchmark`.
  test "a sale is compared with a rate, a flagged index or a held fund" do
    world = world()
    index = create_security!(name: "Synthetic Bench Index")
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), index, %{is_benchmark: true})
    put_quotes!(index, [{~D[2025-01-15], "200"}, {~D[2025-02-14], "210"}])

    fund = create_security!(name: "Synthetic Held Fund")
    buy!(world, fund, quantity: "4", price: "50", date: ~D[2025-01-02])
    put_quotes!(fund, [{~D[2025-01-15], "50"}, {~D[2025-02-14], "55"}])

    echo = fn security ->
      %{
        "kind" => "security",
        "security_id" => security.id,
        "name" => security.name,
        "currency_code" => "EUR"
      }
    end

    # The sold fund made 0.1 in the month; the index 210 / 200 - 1, the held
    # fund 55 / 50 - 1.
    for {security, basis, return, difference} <- [
          {index, "flagged", "0.05", "0.05"},
          {fund, "held", "0.1", "0"}
        ] do
      data = api_data(@path, benchmark: "security:#{security.id}")
      month = data |> row(world.sale) |> span("1m")

      assert data["benchmark"] == echo.(security)
      assert data["computation_basis"]["benchmark_security"] == basis
      assert data["computation_basis"]["reference"] =~ "security #{security.id} (EUR)"
      assert {month["benchmark"]["return"], month["difference"]} == {return, difference}
      assert month["benchmark"]["start"]["date"] == "2025-01-15"
    end

    # 31 days at 5 % a year: 1.05 ^ (31 / 365) - 1.
    data = api_data(@path, benchmark: "rate:0.05")
    assert data["benchmark"] == %{"kind" => "rate", "annual_rate" => "0.05"}
    assert data["computation_basis"]["benchmark_security"] == nil

    assert span(row(data, world.sale), "1m")["benchmark"] ==
             %{"return" => "0.004152419664798823558111758969043", "start" => nil, "end" => nil}

    unquoted = create_security!(name: "Synthetic Unquoted Fund")

    for {value, message} <- [
          {"security:#{unquoted.id}", "has no stored quote"},
          {"security:999999999", "is not a benchmark security"},
          {"security:abc", "is invalid"},
          {"index:1", "is invalid"},
          {"rate:11", "is invalid"},
          {"rate:x", "is invalid"}
        ] do
      assert %{"benchmark" => [shown]} = api_errors(@path, benchmark: value)
      assert {value, shown} == {value, message}
    end
  end

  # User story (I18):
  # As the agent asked about one depot, one security or one year,
  # I want the sales narrowed, and what the read cannot apply refused,
  # so that an answer never covers other sales than I asked for.
  #
  # Acceptance criteria:
  # - A portfolio, a security and the days of the sale narrow the rows; a
  #   limit keeps the newest and says that it cut.
  # - An end before the start is refused on `to`; an `include` other than
  #   `reinvestment`, empty, repeated or combined, on `include`.
  test "the sales are narrowed by portfolio, security, day and limit" do
    world = world()

    other =
      sell!(base_world(), world.security, quantity: "1", price: "100", date: ~D[2025-01-20])

    for {params, sales} <- [
          {%{portfolio_id: world.portfolio.id}, [world.recent, world.sale]},
          {%{security_id: world.security.id}, [other, world.sale]},
          {%{from: "2025-01-16", to: "2025-12-31"}, [other]},
          {%{portfolio_id: 999_999}, []}
        ],
        do: assert({params, ids(api_data(@path, params))} == {params, Enum.map(sales, & &1.id)})

    capped = api_data(@path, limit: 1)
    assert {capped["limit"], capped["truncated"]} == {1, true}
    assert ids(capped) == [world.recent.id]

    assert api_errors(@path, from: "2025-02-01", to: "2025-01-31") ==
             %{"to" => ["must be on or after from"]}

    for value <- ["reinvestmnt", "", "reinvestment,benchmark", ["reinvestment"]] do
      assert %{"include" => [message]} = api_errors(@path, %{"include" => value})
      assert message =~ "reinvestment", inspect(value)
    end
  end

  # User story (ADR-0057 §4):
  # As the agent asked whether a switch was worth it,
  # I want `include=reinvestment` to add the buys a sale's money went into
  # and, per span, the kept and the switched side,
  # so that I hand over the server's comparison, found by rule, and never pick
  # the buy myself.
  #
  # Acceptance criteria:
  # - A row names the proceeds, the buys with what they took, what is left and
  #   each span's two sides; a sale without a match says why.
  # - The basis states the rule: the days, the order, before tax, price only,
  #   money as fungible, transfers not followed.
  # - It stands beside a benchmark. Without it, a misspelt key included, no
  #   row carries the block, and the answer says that none was applied.
  test "include=reinvestment adds what each switch cost" do
    world = switch_world()
    data = api_data(@path, include: "reinvestment", benchmark: "rate:0.05")
    assert data["include"] == ["reinvestment"]

    row = row(data, world.sale)
    assert is_binary(span(row, "1m")["benchmark"]["return"])
    {spans, block} = Map.pop(row["reinvestment"], "spans")

    assert block == %{
             "status" => "matched",
             "reason" => nil,
             "cash_account_id" => world.cash.id,
             "currency_code" => "EUR",
             "proceeds" => "1000",
             "buys" => [
               %{
                 "buy_id" => world.buy.id,
                 "date" => "2025-01-20",
                 "security" => %{
                   "id" => world.bought.id,
                   "name" => "Synthetic Bought Fund",
                   "currency_code" => "EUR"
                 },
                 "quantity" => "5",
                 "cash_debit" => "1000",
                 "amount_taken" => "1000",
                 "share_of_buy" => "1"
               }
             ],
             "days_to_first_buy" => 5,
             "share_of_proceeds_matched" => "1",
             "unallocated" => "0"
           }

    assert Enum.map(spans, & &1["span"]) == ["1m", "3m", "12m", "latest"]

    # Kept 10 x 110, switched 5 x 210.
    assert span(%{"spans" => spans}, "1m") == %{
             "span" => "1m",
             "end_on" => "2025-02-15",
             "status" => "complete",
             "side" => nil,
             "reason" => nil,
             "kept" => "1100",
             "switched" => "1050",
             "difference" => "-50",
             "fees_inside" => "0",
             "taxes_apart" => "0",
             "income_apart" => "0"
           }

    assert %{"status" => "incomplete", "side" => "kept", "reason" => "no_end_close"} =
             span(%{"spans" => spans}, "3m")

    assert %{"status" => "no_match", "reason" => "no_buy_within_30_days", "proceeds" => "40"} =
             row(data, world.alone)["reinvestment"]

    basis = data["computation_basis"]["reinvestment"]

    for {key, said} <- [
          {"window", "30 calendar days"},
          {"order", "oldest"},
          {"before_tax", "before tax"},
          {"price_only", "never added"},
          {"fungible_money", "fungible"},
          {"transfers", "not followed"}
        ],
        do: assert(basis[key] =~ said, key)

    for key <- ~w(rule days_to_first_buy spans prices dates no_match currency no_total),
        do: assert(is_binary(basis[key]), key)

    for params <- [%{}, %{"includ" => "reinvestment"}] do
      data = api_data(@path, params)
      assert {params, data["include"]} == {params, []}
      refute Enum.any?(data["rows"], &Map.has_key?(&1, "reinvestment"))
      refute Map.has_key?(data["computation_basis"], "reinvestment")
    end
  end
end
