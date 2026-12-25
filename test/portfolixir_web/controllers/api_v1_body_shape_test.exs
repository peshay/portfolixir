defmodule PortfolixirWeb.ApiV1BodyShapeTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [create_security!: 1, portfolio!: 1]
  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Catalog

  @not_an_object ["must be an object"]

  # User story (#853, the error contract of docs/integration/api-and-mcp.md):
  # As the operator's agent sending a malformed write,
  # I want a 422 naming the field,
  # so that I can tell a bad request from a broken server — a 500 tells me
  # neither.
  #
  # Acceptance criteria:
  # - Every write whose body carries its attributes under one wrapper key
  #   answers 422 naming that key when the wrapper is not an object, whether
  #   or not the record it names exists; the news, dashboard, prediction and
  #   crash routes are held by their own files.
  # - A text, a number, a list, a boolean and a null are no object.
  # - An event reads a wrapper that is none as an empty one, and names what it
  #   misses; an ISIN change says "is invalid".
  # - A rule's first version is a wrapper within the rule's, and a body
  #   without its wrapper names the fields it misses.
  test "a body whose wrapper is not an object is a 422 naming it, on every wrapped write" do
    security = create_security!(name: "Shape Co")
    portfolio = portfolio!("Shapes")
    rules = "/api/v1/portfolios/#{portfolio.id}/policy_rules"

    for {method, path, key} <- [
          {:post, "/api/v1/views", "view"},
          {:patch, "/api/v1/views/1", "view"},
          {:put, "/api/v1/tax/parameters", "parameters"},
          {:post, "/api/v1/tax/profiles", "profile"},
          {:patch, "/api/v1/tax/profiles/1", "profile"},
          {:put, "/api/v1/tax/allowance_orders", "allowance_order"},
          {:post, "/api/v1/tax/statement_snapshots", "statement_snapshot"},
          {:patch, "/api/v1/tax/statement_snapshots/1", "statement_snapshot"},
          {:post, "/api/v1/transactions", "transaction"},
          {:patch, "/api/v1/transactions/1", "transaction"},
          {:post, "/api/v1/classifications", "classification"},
          {:patch, "/api/v1/classifications/1", "classification"},
          {:post, "/api/v1/classifications/1/categories", "category"},
          {:patch, "/api/v1/classifications/1/categories/1", "category"},
          {:post, "/api/v1/buckets", "bucket"},
          {:patch, "/api/v1/buckets/1", "bucket"},
          {:post, "/api/v1/portfolios", "portfolio"},
          {:patch, "/api/v1/portfolios/1", "portfolio"},
          {:post, "/api/v1/predictions", "prediction"},
          {:post, "/api/v1/securities", "security"},
          {:patch, "/api/v1/securities/1", "security"},
          {:post, "/api/v1/portfolios/1/policy_rules", "rule"},
          {:post, "/api/v1/policy_rules/1/versions", "version"},
          {:post, "/api/v1/cash_accounts", "cash_account"},
          {:patch, "/api/v1/cash_accounts/1", "cash_account"},
          {:post, "/api/v1/securities_accounts", "securities_account"},
          {:patch, "/api/v1/securities_accounts/1", "securities_account"},
          {:post, "/api/v1/periods", "period"},
          {:put, "/api/v1/periods/1", "period"},
          {:put, "/api/v1/periods/quick", "quick"}
        ] do
      errors = errors!(method, path, %{key => "x"})
      assert {method, path, errors} == {method, path, %{key => @not_an_object}}
    end

    for value <- ["x", 42, ["x"], true, nil] do
      assert {value, errors!(:post, "/api/v1/views", %{"view" => value})} ==
               {value, %{"view" => @not_an_object}}

      assert {value, errors!(:post, rules, %{"rule" => %{"name" => "Cap", "version" => value}})} ==
               {value, %{"version" => @not_an_object}}
    end

    assert errors!(:post, "/api/v1/securities/#{security.id}/isin-change", %{"isin_change" => "x"}) ==
             %{"isin_change" => ["is invalid"]}

    for {method, path, body, missing} <- [
          {:post, "/api/v1/securities/#{security.id}/events", %{"event" => "x"},
           ~w(date kind source_quality timing)},
          {:put, "/api/v1/tax/parameters", %{},
           ~w(capital_gains_tax_rate saver_allowance_joint saver_allowance_single
              solidarity_surcharge_rate tax_year)}
        ] do
      errors = errors!(method, path, body)
      assert {path, errors} == {path, Map.new(missing, &{&1, ["can't be blank"]})}
    end
  end

  defp errors!(method, path, body) do
    conn = api_request(method, path, body)
    assert conn.status == 422, "#{method} #{path} #{inspect(body)}: #{conn.status}"
    Jason.decode!(conn.resp_body)["errors"]
  end

  # User story (#1356):
  # As the agent writing a security over raw HTTP,
  # I want a field sent beside the security wrapper refused by name, as the news
  # writes refuse one,
  # so that I never believe a write landed that changed nothing.
  #
  # Acceptance criteria:
  # - A field outside the wrapper is a 422 on that field, saying where the write
  #   takes its fields, alone and beside a valid wrapper; nothing is stored.
  # - The wrapper alone is written.
  test "a security's update refuses a field outside its wrapper" do
    security = create_security!(name: "Wrapped Holding", ticker: "WRH")
    path = "/api/v1/securities/#{security.id}"
    refusal = %{"feed" => ["is unknown: this write takes its fields under security"]}
    renamed = %{"security" => %{"name" => "Renamed Holding"}}

    for body <- [%{"feed" => "MANUAL"}, Map.put(renamed, "feed", "MANUAL")] do
      assert json_response(api_request(:patch, path, body), 422) == %{"errors" => refusal}
      assert Catalog.get_security(security.id) == security
    end

    assert %{"data" => %{"name" => "Renamed Holding"}} =
             json_response(api_request(:patch, path, renamed), 200)
  end
end
