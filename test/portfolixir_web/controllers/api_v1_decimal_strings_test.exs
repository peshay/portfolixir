defmodule PortfolixirWeb.ApiV1DecimalStringsTest do
  # Risk-tier (ADR-0036, money; ADR-0003, amendment of 2026-11-01, #1291): a
  # JSON number is decoded as a binary float before it is cast, so one past
  # about 17 digits was stored as another number than the one sent.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3]
  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Ledger

  setup do
    world = base_world(name: "Decimal strings")
    security = create_security!(name: "Strict Decimal Co")

    buy = %{
      "portfolio_id" => world.portfolio.id,
      "securities_account_id" => world.depot.id,
      "security_id" => security.id,
      "type" => "buy",
      "date" => "2026-04-01",
      "quantity" => "10",
      "price" => "100",
      "currency_code" => "EUR"
    }

    %{world: world, security: security, buy: buy}
  end

  # User story:
  # As a hand-written client writing amounts through the API,
  # I want a quantity, price, fee, tax, amount or rate sent as a JSON number
  # refused with a 422 that names the field,
  # so that a float never decides which number is stored.
  #
  # Acceptance criteria:
  # - A JSON number, whole or not, answers 422 with errors.<field> ==
  #   ["must be a decimal string"] and nothing else, on a new record and an
  #   edited one, in a row of a batch and in a list of rates.
  # - Nothing is stored, not even the batch's other rows.
  test "a JSON number in a financial field is refused, whatever the write", context do
    %{world: world, security: security, buy: buy} = context
    booked = buy!(world, security, date: ~D[2026-03-02])
    edited = "/api/v1/transactions/#{booked.id}"

    quote_row = %{"date" => "2026-01-02", "close" => "10.5", "source" => "manual"}

    parameters = %{
      "jurisdiction" => "DE",
      "tax_year" => 2031,
      "capital_gains_tax_rate" => "0.25",
      "solidarity_surcharge_rate" => "0.055",
      "saver_allowance_single" => "1000.00",
      "saver_allowance_joint" => "2000.00"
    }

    stored = fingerprint()

    for {field, method, path, body} <- [
          {"quantity", :post, "/api/v1/transactions",
           %{"transaction" => %{buy | "quantity" => 10.5}}},
          {"quantity", :post, "/api/v1/transactions",
           %{"transaction" => %{buy | "quantity" => 10}}},
          {"price", :post, "/api/v1/transactions", %{"transaction" => %{buy | "price" => 100.1}}},
          {"fees", :post, "/api/v1/transactions", %{"transaction" => Map.put(buy, "fees", 1.5)}},
          {"taxes", :post, "/api/v1/transactions", %{"transaction" => Map.put(buy, "taxes", 2)}},
          {"gross_amount", :post, "/api/v1/transactions",
           %{"transaction" => Map.put(buy, "gross_amount", 1001)}},
          {"settlement_fx_rate", :post, "/api/v1/transactions",
           %{"transaction" => Map.put(buy, "settlement_fx_rate", 0.9)}},
          {"price", :patch, edited, %{"transaction" => %{"price" => 101.25}}},
          {"amount", :post, "/api/v1/cash_accounts/#{world.cash.id}/balance",
           %{"date" => "2026-06-01", "amount" => 4250}},
          {"close", :put, "/api/v1/securities/#{security.id}/quotes",
           %{"quotes" => [quote_row, %{quote_row | "date" => "2026-01-05", "close" => 11.25}]}},
          {"coupon_rate", :patch, "/api/v1/securities/#{security.id}",
           %{"security" => %{"coupon_rate" => 2.5}}},
          {"capital_gains_tax_rate", :put, "/api/v1/tax/parameters",
           %{"parameters" => %{parameters | "capital_gains_tax_rate" => 0.25}}},
          {"church_tax_rates", :put, "/api/v1/tax/parameters",
           %{"parameters" => Map.put(parameters, "church_tax_rates", ["0.08", 0.09])}}
        ] do
      conn = api_request(method, path, body)
      assert conn.status == 422, "#{method} #{path} #{field}: #{conn.status}"

      assert {path, field, json_response(conn, 422)} ==
               {path, field, %{"errors" => %{field => ["must be a decimal string"]}}}
    end

    assert fingerprint() == stored
  end

  # Acceptance criteria:
  # - The amounts no common ending names (a security's face value, a tax
  #   year's allowances, an allowance order's amount, a tax statement's pots)
  #   are refused as a JSON number the same way, and nothing is stored.
  # - The same write with every amount as a string is taken as it was sent.
  test "a face value and every tax amount sent as a JSON number is refused", context do
    writes = [
      {:patch, "/api/v1/securities/#{context.security.id}", "security", %{}, ~w(face_value)},
      {:put, "/api/v1/tax/parameters", "parameters",
       %{
         "jurisdiction" => "DE",
         "tax_year" => 2031,
         "capital_gains_tax_rate" => "0.25",
         "solidarity_surcharge_rate" => "0.055"
       }, ~w(saver_allowance_single saver_allowance_joint)},
      {:put, "/api/v1/tax/allowance_orders", "allowance_order",
       %{"holder" => "Owner", "institution" => "Example Bank", "tax_year" => 2025},
       ~w(amount_granted)},
      {:post, "/api/v1/tax/statement_snapshots", "statement_snapshot",
       %{
         "holder" => "Owner",
         "institution" => "Example Bank",
         "tax_year" => 2025,
         "as_of" => "2025-12-31"
       }, ~w(taxable_income allowance_granted allowance_used loss_pot_equities loss_pot_other
          loss_carryforward_prior_years withholding_tax_pot withholding_tax_credited)}
    ]

    stored = fingerprint()

    answers =
      for {method, path, wrapper, record, fields} <- writes, field <- fields do
        amounts = fields |> Map.new(&{&1, "2500.5"}) |> Map.put(field, 2500.5)
        conn = api_request(method, path, %{wrapper => Map.merge(record, amounts)})
        {field, conn.status, Jason.decode!(conn.resp_body)}
      end

    refused = &{&1, 422, %{"errors" => %{&1 => ["must be a decimal string"]}}}
    assert answers == for({_, _, _, _, fields} <- writes, field <- fields, do: refused.(field))
    assert fingerprint() == stored

    for {method, path, wrapper, record, fields} <- writes do
      amounts = Map.new(fields, &{&1, "2500.5"})
      conn = api_request(method, path, %{wrapper => Map.merge(record, amounts)})
      assert conn.status in [200, 201], "#{path}: #{conn.resp_body}"
      assert Map.take(Jason.decode!(conn.resp_body)["data"], fields) == amounts
    end
  end

  # Acceptance criteria:
  # - 18 significant digits, more than a binary float holds, sent as a string
  #   are answered and stored as they were sent.
  test "a string past a float's precision is stored exactly", %{buy: buy} do
    exact = "1234567890.12345678"
    bought = book(%{buy | "quantity" => exact, "price" => "0.000001"})

    assert bought["quantity"] == exact
    assert_decimal(Ledger.get_transaction(bought["id"]).quantity, exact, "stored")
  end

  # Acceptance criteria:
  # - A null is no number, an id is no amount, and a security's own attributes
  #   may hold a number under any name.
  test "a null, an id and a security's own attribute pass", %{buy: buy, security: security} do
    assert %{"fees" => "0"} = book(Map.put(buy, "fees", nil))

    noted =
      api_request(:patch, "/api/v1/securities/#{security.id}", %{
        "security" => %{"attributes" => %{"price" => 12.5}}
      })

    assert json_response(noted, 200)["data"]["attributes"] == %{"price" => 12.5}
  end

  defp book(transaction) do
    :post
    |> api_request("/api/v1/transactions", %{"transaction" => transaction})
    |> json_response(201)
    |> Map.fetch!("data")
  end
end
