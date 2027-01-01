defmodule PortfolixirWeb.ApiV1IncomeTest do
  # GET /api/v1/portfolios/:portfolio_id/income. What a payment counts for, with
  # a rate and without one, stands in portfolios/income_test.exs. A rate is one
  # row per pair and day: the day with a rate here is this file's own.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ConnCase, only: [api_conn: 1, api_data: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_cash!: 5, cash!: 3, create_security!: 1, put_rate!: 3]

  alias Portfolixir.Portfolios.Income

  # The twelve months of a year row, `paid` over months without a payment.
  defp months(paid) do
    nothing = %{"dividends" => "0", "interest" => "0", "total" => "0"}
    Map.merge(Map.new(1..12, &{"#{&1}", nothing}), paid)
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want the portfolio's received dividends and interest from one endpoint,
  # so that the income report is available without a manual ledger query.
  #
  # Acceptance criteria:
  # - GET /portfolios/:id/income returns the annual matrix with each year's
  #   excluded payments, the per-position rows and the payments, every amount a
  #   decimal string, in the payment's currency and in the portfolio's.
  # - A payment no rate converts has null for its converted figures and is
  #   counted and named in `excluded`.
  # - The conversion note and the computation basis go with the figures.
  test "the income report answers its years, positions and payments as decimal strings" do
    put_rate!("USD", ~D[2025-05-07], "1.25")

    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    payer = create_security!(name: "US Payer", ticker: "USP", currency: "USD")
    dividend = %{security_id: payer.id, currency_code: "USD"}

    book_cash!(dollars, "dividend", "20.00", ~D[2024-03-01], dividend)
    book_cash!(dollars, "dividend", "100.00", ~D[2025-05-15], Map.put(dividend, :taxes, "25.00"))
    book_cash!(world, "interest", "73.62", ~D[2025-06-30], taxes: "26.38")

    data = api_data("/api/v1/portfolios/#{world.portfolio.id}/income")

    converted = %{
      "security_id" => payer.id,
      "security_name" => "US Payer",
      "currency" => "USD",
      "native_gross" => "125",
      "native_tax" => "25",
      "native_net" => "100",
      "gross" => "100",
      "tax" => "20",
      "net" => "80"
    }

    interest = %{
      "security_id" => nil,
      "security_name" => nil,
      "currency" => "EUR",
      "native_gross" => "100",
      "native_tax" => "26.38",
      "native_net" => "73.62",
      "gross" => "100",
      "tax" => "26.38",
      "net" => "73.62"
    }

    assert data["transactions"] == [
             Map.merge(interest, %{
               "kind" => "interest",
               "date" => "2025-06-30",
               "year" => 2025,
               "converted" => true
             }),
             Map.merge(converted, %{
               "kind" => "dividend",
               "date" => "2025-05-15",
               "year" => 2025,
               "converted" => true
             }),
             %{
               "kind" => "dividend",
               "date" => "2024-03-01",
               "year" => 2024,
               "security_id" => payer.id,
               "security_name" => "US Payer",
               "currency" => "USD",
               "native_gross" => "20",
               "native_tax" => "0",
               "native_net" => "20",
               "gross" => nil,
               "tax" => nil,
               "net" => nil,
               "converted" => false
             }
           ]

    assert Enum.sort_by(data["positions"], & &1["currency"]) == [
             Map.merge(interest, %{
               "security_currency" => "EUR",
               "payment_count" => 1,
               "last_payment" => "2025-06-30"
             }),
             Map.merge(converted, %{
               "security_currency" => "USD",
               "payment_count" => 1,
               "last_payment" => "2025-05-15"
             })
           ]

    assert data["annual"] == [
             %{
               "year" => 2025,
               "dividends_total" => "100",
               "interest_total" => "100",
               "total" => "200",
               "excluded_count" => 0,
               "months" =>
                 months(%{
                   "5" => %{"dividends" => "100", "interest" => "0", "total" => "100"},
                   "6" => %{"dividends" => "0", "interest" => "100", "total" => "100"}
                 })
             },
             %{
               "year" => 2024,
               "dividends_total" => "0",
               "interest_total" => "0",
               "total" => "0",
               "excluded_count" => 1,
               "months" => months(%{})
             }
           ]

    assert data["excluded"] == %{
             "count" => 1,
             "currencies" => [
               %{
                 "currency_code" => "USD",
                 "count" => 1,
                 "securities" => ["US Payer"],
                 "interest_count" => 0
               }
             ]
           }

    assert Map.take(data, ["portfolio_id", "base_currency", "unconverted_count"]) == %{
             "portfolio_id" => world.portfolio.id,
             "base_currency" => "EUR",
             "unconverted_count" => 1
           }

    report = Income.for_portfolio(world.portfolio.id)
    assert data["conversion_note"] == report.conversion_note

    assert data["computation_basis"] ==
             Map.new(report.computation_basis, fn {field, text} -> {"#{field}", text} end)
  end

  test "an unknown portfolio has no income report", %{conn: conn} do
    assert conn |> api_conn() |> get("/api/v1/portfolios/999999/income") |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}
  end
end
