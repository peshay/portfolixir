defmodule PortfolixirWeb.ApiV1Test do
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      sell!: 3
    ]

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync.Fake, as: QuoteSyncFake
  alias Portfolixir.Fx.RateSync.Fake, as: FxRateFake
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  @auth {"authorization", "Bearer test-api-token"}

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header(elem(@auth, 0), elem(@auth, 1))
  end

  defp post_json(conn, path, body) do
    conn |> api_conn() |> post(path, Jason.encode!(body))
  end

  defp patch_json(conn, path, body) do
    conn |> api_conn() |> patch(path, Jason.encode!(body))
  end

  defp put_json(conn, path, body) do
    conn |> api_conn() |> put(path, Jason.encode!(body))
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the local API to require a configured bearer token,
  # so that portfolio data is not exposed by accident when API and MCP access
  # are enabled.
  #
  # Acceptance criteria:
  # - Missing or invalid credentials return 401 JSON.
  # - A valid bearer token can access API resources.
  test "requires bearer token authentication for api v1", %{conn: conn} do
    conn = get(conn, "/api/v1/securities")
    assert %{"errors" => %{"detail" => "unauthorized"}} = json_response(conn, 401)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer wrong")
      |> get("/api/v1/securities")

    assert %{"errors" => %{"detail" => "unauthorized"}} = json_response(conn, 401)

    conn = build_conn() |> api_conn() |> get("/api/v1/securities")
    assert json_response(conn, 200) == %{"data" => [], "limit" => 5000, "truncated" => false}
  end

  # User story:
  # As an API client creating master data,
  # I want the securities API to accept government bond as a first-class type,
  # so that local tools can create state bonds that get flag fallbacks in the UI.
  #
  # Acceptance criteria:
  # - `asset_class=government_bond` is accepted by POST /api/v1/securities.
  # - The response serializes the asset class as the stable string code.
  test "creates a government bond security through the API", %{conn: conn} do
    response =
      conn
      |> post_json("/api/v1/securities", %{
        "security" => %{
          "name" => "Gravonia Federal Bond",
          "isin" => "DEEXMPL20530",
          "currency_code" => "EUR",
          "asset_class" => "government_bond"
        }
      })
      |> json_response(201)

    assert response["data"]["asset_class"] == "government_bond"
    assert response["data"]["isin"] == "DEEXMPL20530"
  end

  # User story:
  # As the operating LLM agent listing securities routinely,
  # I want a slim default projection for the securities list,
  # so that listings stop paying tokens for notes, feeds, attributes and
  # timestamps I did not ask for.
  #
  # Acceptance criteria:
  # - The default listing carries exactly the fixed slim whitelist
  #   (id, name, ticker_symbol, isin, wkn, currency_code, asset_class).
  # - `?projection=full` returns the full projection (timestamps included).
  # - An empty value counts as absent (default slim), like every other param.
  # - An invalid projection value returns a field-specific 422.
  # - Scope lock: securities list ONLY — no generic field-selection framework.
  test "securities list defaults to a slim projection with projection=full escape", %{conn: conn} do
    {:ok, security} =
      Portfolixir.Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Slim Equity",
        ticker_symbol: "SLIM",
        isin: "DEEXMPL30018",
        wkn: "IDENT7",
        currency_code: "EUR",
        asset_class: "equity",
        note: "verbose note that must not ride along in listings"
      })

    [slim] =
      conn
      |> api_conn()
      |> get("/api/v1/securities")
      |> json_response(200)
      |> Map.fetch!("data")

    assert slim == %{
             "id" => security.id,
             "name" => "Slim Equity",
             "ticker_symbol" => "SLIM",
             "isin" => "DEEXMPL30018",
             "wkn" => "IDENT7",
             "currency_code" => "EUR",
             "asset_class" => "equity"
           }

    [full] =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities?projection=full")
      |> json_response(200)
      |> Map.fetch!("data")

    assert full["note"] == "verbose note that must not ride along in listings"
    assert is_binary(full["inserted_at"])

    # Empty value counts as absent, like every other param on this route.
    [empty] =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities?projection=")
      |> json_response(200)
      |> Map.fetch!("data")

    assert empty == slim

    assert build_conn()
           |> api_conn()
           |> get("/api/v1/securities?projection=everything")
           |> json_response(422) == %{"errors" => %{"projection" => ["is invalid"]}}
  end

  # User story:
  # As an API client listing securities,
  # I want to filter by derived holding status,
  # so that MCP and other local clients can request active or inactive securities without duplicating ledger logic.
  #
  # Acceptance criteria:
  # - `holding_status=held` returns securities with non-zero net quantity.
  # - `holding_status=not_held` returns sold-out and never-held securities.
  # - Invalid holding_status values return a field-specific 422 error.
  test "lists securities with a derived holding_status filter", %{conn: conn} do
    {:ok, held} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Held API ETF",
        ticker_symbol: "HAPI",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, flat} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Flat API ETF",
        ticker_symbol: "FAPI",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, _never} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Never API ETF",
        ticker_symbol: "NAPI",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "API Filter Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash_account} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "API Filter Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash_account.id,
        name: "API Filter Depot"
      })

    for {security, type, quantity, date} <- [
          {held, "buy", "5", ~D[2026-01-02]},
          {flat, "buy", "2", ~D[2026-01-03]},
          {flat, "sell", "2", ~D[2026-01-04]}
        ] do
      assert {:ok, _} =
               Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
                 portfolio_id: portfolio.id,
                 securities_account_id: depot.id,
                 cash_account_id: cash_account.id,
                 security_id: security.id,
                 type: type,
                 date: date,
                 quantity: Decimal.new(quantity),
                 price: Decimal.new("10"),
                 fees: Decimal.new("0"),
                 taxes: Decimal.new("0"),
                 currency_code: "EUR"
               })
    end

    held_names =
      conn
      |> api_conn()
      |> get("/api/v1/securities?holding_status=held&sort=name&direction=asc")
      |> json_response(200)
      |> Map.fetch!("data")
      |> Enum.map(& &1["name"])

    assert held_names == ["Held API ETF"]

    not_held_names =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities?holding_status=not_held&sort=name&direction=asc")
      |> json_response(200)
      |> Map.fetch!("data")
      |> Enum.map(& &1["name"])

    assert not_held_names == ["Flat API ETF", "Never API ETF"]

    invalid =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities?holding_status=__bad__")
      |> json_response(422)

    assert invalid == %{"errors" => %{"holding_status" => ["is invalid"]}}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the manual portfolio workflow available through JSON API calls,
  # so that non-browser clients and the MCP companion can perform the same
  # local actions as the UI.
  #
  # Acceptance criteria:
  # - The API can create securities, one portfolio, linked cash/depot accounts,
  #   and manual buy/sell transactions.
  # - Decimal values are accepted and returned as strings, not floats.
  # - Holdings are derived from the recorded transactions.
  test "creates the manual portfolio workflow and returns decimal strings", %{conn: conn} do
    security =
      conn
      |> post_json("/api/v1/securities", %{
        "security" => %{
          "name" => "Synthetic Global ETF",
          "ticker_symbol" => "SYN",
          "currency_code" => "EUR",
          "asset_class" => "equity",
          "provider" => "manual"
        }
      })
      |> json_response(201)
      |> Map.fetch!("data")

    assert security["ticker_symbol"] == "SYN"

    portfolio =
      conn
      |> post_json("/api/v1/portfolios", %{
        "portfolio" => %{"name" => "Local Portfolio", "base_currency_code" => "EUR"}
      })
      |> json_response(201)
      |> Map.fetch!("data")

    cash_account =
      conn
      |> post_json("/api/v1/cash_accounts", %{
        "cash_account" => %{
          "portfolio_id" => portfolio["id"],
          "name" => "Cash EUR",
          "currency_code" => "EUR"
        }
      })
      |> json_response(201)
      |> Map.fetch!("data")

    depot =
      conn
      |> post_json("/api/v1/securities_accounts", %{
        "securities_account" => %{
          "portfolio_id" => portfolio["id"],
          "cash_account_id" => cash_account["id"],
          "name" => "Depot"
        }
      })
      |> json_response(201)
      |> Map.fetch!("data")

    transaction =
      conn
      |> post_json("/api/v1/transactions", %{
        "transaction" => %{
          "portfolio_id" => portfolio["id"],
          "securities_account_id" => depot["id"],
          "security_id" => security["id"],
          "type" => "buy",
          "date" => "2026-05-15",
          "quantity" => "3.25",
          "price" => "101.23",
          "fees" => "1.50",
          "taxes" => "0",
          "currency_code" => "EUR"
        }
      })
      |> json_response(201)
      |> Map.fetch!("data")

    assert transaction["quantity"] == "3.25"
    assert transaction["price"] == "101.23"
    assert transaction["fees"] == "1.5"
    assert transaction["taxes"] == "0"
    assert is_binary(transaction["quantity"])

    holdings =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio["id"]}/holdings")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [
             %{
               "portfolio_id" => portfolio_id,
               "securities_account_id" => securities_account_id,
               "security_id" => security_id,
               "quantity" => "3.25"
             }
           ] = holdings

    assert portfolio_id == portfolio["id"]
    assert securities_account_id == depot["id"]
    assert security_id == security["id"]
  end

  # User story:
  # As an API/MCP client booking a USD security through a EUR cash account,
  # I want to create a cross-currency buy with the settlement FX fields,
  # so that the security-currency cost basis and the EUR cash settlement are
  # both recorded (issue #388, ADR-0015), instead of the booking being
  # rejected as a currency mismatch.
  #
  # Acceptance criteria:
  # - The buy is created (201) with currency_code = the security currency.
  # - security_amount, settlement_amount and settlement_fx_rate round-trip as
  #   Decimal strings.
  # - A mismatch with no FX rate and no amounts to derive one is rejected (422).
  test "creates a cross-currency buy with settlement FX fields", %{conn: conn} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "FX Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "EUR Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "US Equity",
        currency_code: "USD",
        asset_class: "equity"
      })

    attrs = %{
      "portfolio_id" => portfolio.id,
      "securities_account_id" => depot.id,
      "security_id" => security.id,
      "type" => "buy",
      "date" => "2026-04-01",
      "quantity" => "10",
      "price" => "200.00",
      "currency_code" => "USD",
      "security_amount" => "2000.00",
      "settlement_amount" => "1818.181818",
      "settlement_fx_rate" => "0.909091",
      "gross_amount" => "1818.181818"
    }

    transaction =
      conn
      |> post_json("/api/v1/transactions", %{"transaction" => attrs})
      |> json_response(201)
      |> Map.fetch!("data")

    assert transaction["currency_code"] == "USD"
    assert transaction["security_amount"] == "2000"
    assert transaction["settlement_amount"] == "1818.181818"
    assert transaction["settlement_fx_rate"] == "0.909091"

    errors =
      conn
      |> post_json("/api/v1/transactions", %{
        "transaction" =>
          attrs
          |> Map.drop(["security_amount", "settlement_amount", "settlement_fx_rate"])
      })
      |> json_response(422)
      |> Map.fetch!("errors")

    assert errors["settlement_fx_rate"] == ["is required for a cross-currency settlement"]

    # #395: the cash and the settlement agree — the settlement plus fees is
    # what a buy pays, and the 422 names that amount.
    errors =
      conn
      |> post_json("/api/v1/transactions", %{
        "transaction" => Map.merge(attrs, %{"fees" => "4.90", "gross_amount" => "1818.18"})
      })
      |> json_response(422)
      |> Map.fetch!("errors")

    assert errors["gross_amount"] == [
             "must equal the settlement amount plus fees and taxes (1823.081818), within 0.01"
           ]

    # E25 S6 (F71): without a cash amount the ledger would book quantity ×
    # price, dollars as euros; that is checked, and named, the same way.
    errors =
      conn
      |> post_json("/api/v1/transactions", %{
        "transaction" => Map.delete(attrs, "gross_amount")
      })
      |> json_response(422)
      |> Map.fetch!("errors")

    assert [message] = errors["gross_amount"]
    assert message =~ "(2000)"
    assert message =~ "(1818.181818)"
  end

  # User story (#1199, Sprint 21 α1; the ADR-0015 amendment of 2026-10-09,
  # point 1 and identity 5):
  # As an API/MCP client booking a USD security through a EUR cash account,
  # I want a buy priced in a third currency refused with both allowed
  # currencies named, and a stored one still open to a note,
  # so that an agent learns at once which currency to send, and history
  # written before the rule is never revalidated behind my back.
  #
  # Acceptance criteria:
  # - A new buy priced in CHF, with a settlement rate, answers 422 on
  #   currency_code: "must be USD (the security's currency) or EUR (the
  #   cash account's)"; nothing is stored or journaled (before: 201).
  # - A stored buy priced in CHF, written as it was before the check, takes
  #   a notes-only PATCH: 200, journaled, every figure unchanged.
  test "refuses a trade priced in a third currency and lets a stored one take a note", %{
    conn: conn
  } do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Third Currency Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "EUR Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "US Equity Third",
        currency_code: "USD",
        asset_class: "equity"
      })

    attrs = %{
      "portfolio_id" => portfolio.id,
      "securities_account_id" => depot.id,
      "security_id" => security.id,
      "type" => "buy",
      "date" => "2026-04-01",
      "quantity" => "10",
      "price" => "90.00",
      "currency_code" => "CHF",
      "security_amount" => "1000.00",
      "settlement_amount" => "800.00",
      "settlement_fx_rate" => "0.888889",
      "gross_amount" => "800.00"
    }

    errors =
      conn
      |> post_json("/api/v1/transactions", %{"transaction" => attrs})
      |> json_response(422)
      |> Map.fetch!("errors")

    assert errors["currency_code"] == [
             "must be USD (the security's currency) or EUR (the cash account's)"
           ]

    assert Ledger.list_transactions_for_portfolio(portfolio.id) == []
    assert Portfolixir.Journal.list_entries(resource_type: "transaction") == []

    # The row as a database holds it from before the check.
    {:ok, stored} =
      Portfolixir.Repo.transaction(fn ->
        {type, _label} = Portfolixir.Actor.to_columns(Portfolixir.Actor.owner_ui())

        Portfolixir.Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [
          type
        ])

        Portfolixir.Repo.insert!(%Portfolixir.Ledger.Transaction{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-04-01],
          quantity: Decimal.new("10"),
          price: Decimal.new("90.00"),
          currency_code: "CHF",
          security_amount: Decimal.new("1000.00"),
          settlement_amount: Decimal.new("800.00"),
          settlement_fx_rate: Decimal.new("0.888889"),
          gross_amount: Decimal.new("800.00")
        })
      end)

    updated =
      conn
      |> patch_json("/api/v1/transactions/#{stored.id}", %{
        "transaction" => %{"notes" => "a note on an old booking"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert updated["notes"] == "a note on an old booking"
    assert updated["currency_code"] == "CHF"
    assert updated["price"] == "90"
    assert updated["settlement_fx_rate"] == "0.888889"
    assert updated["gross_amount"] == "800"

    assert [_entry] =
             Portfolixir.Journal.list_entries(resource_type: "transaction", operation: :update)
  end

  # User story:
  # As a local portfolio maintainer,
  # I want online security search and quote maintenance exposed through the API,
  # so that MCP can wrap these actions without adding a second domain layer.
  #
  # Acceptance criteria:
  # - Online search uses the configured provider abstraction.
  # - Manual quote upserts and quote sync return Decimal closes as strings.
  # - Tests use fake providers and make no real network calls.
  test "searches online securities and manages quote history through fake providers", %{
    conn: conn
  } do
    QuoteSyncFake.clear_responses()

    search =
      conn
      |> api_conn()
      |> get("/api/v1/securities/search?query=arbolia&type=security")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [%{"name" => "Arbolia Inc.", "provider" => "portfolio_performance"}] = search

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Manual Sync",
        currency_code: "USD",
        provider: "manual"
      })

    QuoteSyncFake.put_response(
      security.id,
      {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("42.50")}]}
    )

    prior_cfg = Application.get_env(:portfolixir, Portfolixir.Catalog.QuoteSync, [])

    Application.put_env(
      :portfolixir,
      Portfolixir.Catalog.QuoteSync,
      Keyword.put(prior_cfg, :adapter_for, %{"manual" => QuoteSyncFake})
    )

    try do
      sync =
        conn
        |> post_json("/api/v1/securities/#{security.id}/sync_quotes", %{})
        |> json_response(200)

      assert sync == %{"data" => %{"status" => "ok"}}
    after
      Application.put_env(:portfolixir, Portfolixir.Catalog.QuoteSync, prior_cfg)
    end

    quotes =
      conn
      |> put_json("/api/v1/securities/#{security.id}/quotes", %{
        "quotes" => [
          %{"date" => "2026-05-16", "close" => "43.75", "source" => "manual"}
        ]
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert quotes["upserted"] == 1

    quote_history =
      conn
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/quotes?from=2026-05-01&to=2026-05-31")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(quote_history, & &1["close"]) == ["42.5", "43.75"]
  end

  # User story:
  # As an API client triggering quote sync,
  # I want skipped syncs to include a reason,
  # so that clients do not treat missing provider setup as fresh quote data.
  #
  # Acceptance criteria:
  # - `sync_quotes` returns `status: "skipped"` for skipped syncs.
  # - The response includes a stable `reason`.
  # - The response remains under the existing `data` envelope.
  test "quote sync API reports skipped status and reason", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "No Adapter Security",
        currency_code: "USD",
        provider: "manual"
      })

    prior_cfg = Application.get_env(:portfolixir, Portfolixir.Catalog.QuoteSync, [])

    Application.put_env(
      :portfolixir,
      Portfolixir.Catalog.QuoteSync,
      Keyword.put(prior_cfg, :adapter_for, %{})
    )

    try do
      response =
        conn
        |> post_json("/api/v1/securities/#{security.id}/sync_quotes", %{})
        |> json_response(200)

      assert response == %{
               "data" => %{"status" => "skipped", "reason" => "no_provider_adapter"}
             }
    after
      Application.put_env(:portfolixir, Portfolixir.Catalog.QuoteSync, prior_cfg)
    end
  end

  # User story (#1410, Sprint 28 Q1):
  # As an agent syncing one security's quotes,
  # I want a security whose feed is Manual to answer skipped with its reason,
  # and a retired one to sync,
  # so that the operator's manual feed stops my call too, and a retired
  # security's history can still be refilled on purpose.
  #
  # Acceptance criteria:
  # - A security whose feed is MANUAL answers `status: "skipped"`,
  #   `reason: "manual_feed"`, and no quote is stored.
  # - A retired security answers `status: "ok"` and its rows are stored.
  test "quote sync API skips a manual feed and syncs a retired security", %{conn: conn} do
    {:ok, manual} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Manual Feed Security",
        currency_code: "USD",
        provider: "manual",
        feed: "MANUAL"
      })

    {:ok, retired} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Retired Security",
        currency_code: "USD",
        provider: "manual",
        is_retired: true
      })

    QuoteSyncFake.put_response(
      manual.id,
      {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("7.00")}]}
    )

    QuoteSyncFake.put_response(
      retired.id,
      {:ok, [%{date: ~D[2026-05-15], close: Decimal.new("8.00")}]}
    )

    prior_cfg = Application.get_env(:portfolixir, Portfolixir.Catalog.QuoteSync, [])

    Application.put_env(
      :portfolixir,
      Portfolixir.Catalog.QuoteSync,
      Keyword.put(prior_cfg, :adapter_for, %{"manual" => QuoteSyncFake})
    )

    try do
      assert conn
             |> post_json("/api/v1/securities/#{manual.id}/sync_quotes", %{})
             |> json_response(200) == %{
               "data" => %{"status" => "skipped", "reason" => "manual_feed"}
             }

      assert conn
             |> post_json("/api/v1/securities/#{retired.id}/sync_quotes", %{})
             |> json_response(200) == %{"data" => %{"status" => "ok"}}
    after
      Application.put_env(:portfolixir, Portfolixir.Catalog.QuoteSync, prior_cfg)
    end

    assert Quotes.latest(manual.id) == nil
    assert Decimal.equal?(Quotes.latest(retired.id).close, Decimal.new("8.00"))
  end

  # User story (#1411, Sprint 28 Q2):
  # As an agent syncing one security's quotes,
  # I want a refused answer in another currency to read as its own reason,
  # so that I can tell a wrong listing from a provider that failed.
  #
  # Acceptance criteria:
  # - An adapter answering `{:error, {:currency_mismatch, "USD"}}` gives
  #   `status: "error"`, `reason: "currency_mismatch"`, and no quote is
  #   stored; the provider's word itself is not echoed (#770).
  test "quote sync API names a currency mismatch as its reason", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Wrong Listing Security",
        currency_code: "EUR",
        provider: "manual"
      })

    QuoteSyncFake.put_response(security.id, {:error, {:currency_mismatch, "USD"}})
    prior_cfg = Application.get_env(:portfolixir, Portfolixir.Catalog.QuoteSync, [])

    Application.put_env(
      :portfolixir,
      Portfolixir.Catalog.QuoteSync,
      Keyword.put(prior_cfg, :adapter_for, %{"manual" => QuoteSyncFake})
    )

    try do
      {response, _log} =
        ExUnit.CaptureLog.with_log(fn ->
          conn
          |> post_json("/api/v1/securities/#{security.id}/sync_quotes", %{})
          |> json_response(200)
        end)

      assert response == %{"data" => %{"status" => "error", "reason" => "currency_mismatch"}}
    after
      Application.put_env(:portfolixir, Portfolixir.Catalog.QuoteSync, prior_cfg)
    end

    assert Quotes.latest(security.id) == nil
  end

  # User story (closing act, QA3):
  # As an agent syncing one security's quotes,
  # I want an answer whose stated currency is no currency code to read as
  # its own reason,
  # so that I can tell a garbled answer from another listing.
  #
  # Acceptance criteria:
  # - An adapter answering `{:error, {:invalid_currency, "€€€"}}` gives
  #   `status: "error"`, `reason: "invalid_currency"`; the provider's text
  #   is not echoed and no quote is stored.
  test "quote sync API names a malformed stated currency as its reason", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Garbled Listing Security",
        currency_code: "EUR",
        provider: "manual"
      })

    QuoteSyncFake.put_response(security.id, {:error, {:invalid_currency, "€€€"}})
    prior_cfg = Application.get_env(:portfolixir, Portfolixir.Catalog.QuoteSync, [])

    Application.put_env(
      :portfolixir,
      Portfolixir.Catalog.QuoteSync,
      Keyword.put(prior_cfg, :adapter_for, %{"manual" => QuoteSyncFake})
    )

    try do
      {response, _log} =
        ExUnit.CaptureLog.with_log(fn ->
          conn
          |> post_json("/api/v1/securities/#{security.id}/sync_quotes", %{})
          |> json_response(200)
        end)

      assert response == %{"data" => %{"status" => "error", "reason" => "invalid_currency"}}
    after
      Application.put_env(:portfolixir, Portfolixir.Catalog.QuoteSync, prior_cfg)
    end

    assert Quotes.latest(security.id) == nil
  end

  # User story:
  # As a local portfolio maintainer preserving auditable price history,
  # I want quote history to block security deletion through the API,
  # so that recorded quotes are not silently removed with their security.
  #
  # Acceptance criteria:
  # - Deleting a security referenced only by quote history returns 409 JSON.
  # - The security record is preserved.
  # - The quote history row is preserved.
  test "delete returns conflict when quote history references the security", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Quoted Security",
        currency_code: "EUR",
        provider: "manual"
      })

    assert {:ok, 1} =
             Quotes.upsert_many(security.id, [
               %{"date" => "2026-05-16", "close" => "43.75", "source" => "manual"}
             ])

    conflict =
      conn
      |> api_conn()
      |> delete("/api/v1/securities/#{security.id}")
      |> json_response(409)

    # ADR-0050 §11: the 409 counts what references the security and names
    # the merge that would carry it.
    assert %{"errors" => %{"detail" => detail, "referenced_by" => referenced_by}} = conflict
    assert detail =~ "security is referenced by existing records"
    assert referenced_by == %{"security_quotes" => 1}
    assert conflict["errors"]["remedy"] == "merge"
    assert Catalog.get_security(security.id)
    assert [%{close: close}] = Quotes.range(security.id, ~D[2026-05-01], ~D[2026-05-31])
    assert Decimal.equal?(close, Decimal.new("43.75"))
  end

  # User story:
  # As an API client requesting derived holdings,
  # I want syntactically valid but unknown portfolio IDs to return not found,
  # so that an empty holdings list is reserved for existing portfolios with no positions.
  #
  # Acceptance criteria:
  # - `GET /api/v1/portfolios/:portfolio_id/holdings` returns 404 for a missing portfolio.
  # - The response uses the normal JSON not-found shape.
  test "holdings returns not found for a syntactically valid missing portfolio", %{conn: conn} do
    response =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/999999/holdings")
      |> json_response(404)

    assert response == %{"errors" => %{"detail" => "not found"}}
  end

  # User story:
  # As an API client (and the LLM behind it),
  # I want a live portfolio valuation endpoint,
  # so that I can read current market values and actual weights as decimal strings.
  #
  # Acceptance criteria:
  # - `GET /api/v1/portfolios/:portfolio_id/valuation` returns a total and per-position weights.
  # - Market values, weights, and the total serialize as decimal strings.
  # - A missing portfolio returns the normal 404 JSON shape.
  test "values a portfolio and returns decimal-string weights", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Synthetic ETF",
        ticker_symbol: "SYN",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Valued Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash EUR",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, _tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-02],
        quantity: "4",
        price: "10",
        fees: "0",
        taxes: "0",
        currency_code: "EUR"
      })

    {:ok, _} =
      Quotes.upsert_many(security.id, [%{date: ~D[2026-06-01], close: "25", source: "manual"}])

    valuation =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio.id}/valuation")
      |> json_response(200)
      |> Map.fetch!("data")

    assert valuation["total_value"] == "100"
    assert valuation["unvalued_count"] == 0

    # FR-13: the valuation is self-describing about its read date and that totals
    # are in base_currency via the EUR hub, with staleness shown per position.
    assert valuation["as_of"] == Date.to_iso8601(Date.utc_today())
    assert valuation["base_currency"] == "EUR"
    assert valuation["valuation_note"] =~ "base_currency"
    assert valuation["valuation_note"] =~ "EUR hub"
    assert valuation["valuation_note"] =~ "price_source"
    assert valuation["valuation_note"] =~ "valued"

    assert [position] = valuation["positions"]
    assert position["security_id"] == security.id
    assert position["market_value"] == "100"
    assert position["weight"] == "1"
    assert position["valued"] == true
    assert is_binary(position["market_value"])

    missing =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/999999/valuation")
      |> json_response(404)

    assert missing == %{"errors" => %{"detail" => "not found"}}
  end

  # User story (#406):
  # As an API client (and the LLM behind it),
  # I want each valuation position to say WHY it is unvalued — no price at
  # all vs. a known native price without a stored FX path to the base,
  # so that automation reads the same honest states the UI shows.
  #
  # Acceptance criteria:
  # - Positions carry price_currency and unvalued_reason
  #   ("no_price" | "missing_fx" | null).
  # - A missing-FX position keeps its native latest_price as a Decimal string.
  test "valuation positions carry the honest unvalued reason", %{conn: conn} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Reason Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash EUR",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, usd} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "US Co.",
        ticker_symbol: "USCO",
        currency_code: "USD",
        asset_class: "equity"
      })

    {:ok, dark} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Dark Co.",
        ticker_symbol: "DARK",
        currency_code: "EUR",
        asset_class: "equity"
      })

    for {security, currency} <- [{usd, "USD"}, {dark, "EUR"}] do
      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          security_id: security.id,
          type: "inbound_delivery",
          date: ~D[2026-01-02],
          quantity: "5",
          currency_code: currency
        })
    end

    {:ok, _} =
      Quotes.upsert_many(usd.id, [%{date: ~D[2026-06-01], close: "120", source: "manual"}])

    valuation =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio.id}/valuation")
      |> json_response(200)
      |> Map.fetch!("data")

    by_id = Map.new(valuation["positions"], &{&1["security_id"], &1})

    usd_row = by_id[usd.id]
    assert usd_row["valued"] == false
    assert usd_row["unvalued_reason"] == "missing_fx"
    assert usd_row["latest_price"] == "120"
    assert usd_row["price_currency"] == "USD"

    dark_row = by_id[dark.id]
    assert dark_row["unvalued_reason"] == "no_price"
    assert dark_row["latest_price"] == nil

    assert valuation["valuation_note"] =~ "unvalued_reason"
  end

  # User story:
  # As an API/MCP client managing a depot,
  # I want cash balances surfaced per account and folded into the valuation,
  # so that I can compute cash quote and floors directly.
  test "reports cash balances per account and in the valuation", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "ETF",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Cash Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash EUR",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        type: "deposit",
        date: ~D[2026-01-01],
        gross_amount: "1000",
        currency_code: "EUR"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-02],
        quantity: "4",
        price: "10",
        currency_code: "EUR"
      })

    accounts =
      conn
      |> api_conn()
      |> get("/api/v1/cash_accounts")
      |> json_response(200)
      |> Map.fetch!("data")

    # 1000 deposited - 40 spent on the buy (4 * 10).
    assert [account] = accounts
    assert account["balance"] == "960"

    valuation =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio.id}/valuation")
      |> json_response(200)
      |> Map.fetch!("data")

    assert valuation["total_cash"] == "960"
    assert [cash_entry] = valuation["cash_balances"]
    assert cash_entry["cash_account_id"] == cash.id
    assert cash_entry["balance"] == "960"
    assert cash_entry["valued"] == true
  end

  # User story:
  # As an API/MCP client correcting a mis-imported booking,
  # I want to filter, patch and delete transactions,
  # so that I can fix the ledger instead of only appending to it.
  test "filters, updates and deletes transactions", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "ETF",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, deposit} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        type: "deposit",
        date: ~D[2026-01-01],
        gross_amount: "1000",
        currency_code: "EUR"
      })

    {:ok, buy} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-02-01],
        quantity: "4",
        price: "10",
        currency_code: "EUR"
      })

    by_date =
      conn
      |> api_conn()
      |> get("/api/v1/transactions?from=2026-02-01")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(by_date, & &1["id"]) == [buy.id]

    by_security =
      conn
      |> api_conn()
      |> get("/api/v1/transactions?security_id=#{security.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(by_security, & &1["id"]) == [buy.id]

    bad =
      conn
      |> api_conn()
      |> get("/api/v1/transactions?from=nope")
      |> json_response(422)

    assert bad["errors"]["from"] == ["is invalid"]

    updated =
      conn
      |> patch_json("/api/v1/transactions/#{deposit.id}", %{
        "transaction" => %{"notes" => "opening balance"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert updated["notes"] == "opening balance"

    deleted = conn |> api_conn() |> delete("/api/v1/transactions/#{buy.id}")
    assert response(deleted, 204) == ""
    assert Ledger.get_transaction(buy.id) == nil
  end

  # User story (docs/integration/api-and-mcp.md, "Ids"):
  # As the agent booking a trade,
  # I want a cash account that is no id refused by name,
  # so that a trade never books quietly on an account I did not name.
  #
  # Acceptance criteria:
  # - A buy or a sell whose `cash_account_id` is text, a fraction, a boolean, a
  #   list or an object answers 422 with "is invalid" on `cash_account_id` alone,
  #   as a deposit with the same value does, and books nothing.
  # - An absent, `null` or empty `cash_account_id` takes the depot's account, and
  #   the depot's own id books as a number and as a string.
  describe "a POST of a trade's cash account" do
    setup do
      world = base_world(name: "Trade Cash", cash_name: "Trade Cash 1", depot_name: "Trade Depot")
      security = create_security!(name: "Trade Co", ticker: "TRC")
      deposit!(world, "500", ~D[2026-01-01])
      buy!(world, security, quantity: "4", price: "25", date: ~D[2026-01-05])

      trade = %{
        "portfolio_id" => world.portfolio.id,
        "securities_account_id" => world.depot.id,
        "security_id" => security.id,
        "date" => "2026-01-06",
        "quantity" => "1",
        "price" => "25",
        "currency_code" => "EUR"
      }

      %{world: world, trade: trade}
    end

    defp post_transaction(conn, attrs),
      do: post_json(conn, "/api/v1/transactions", %{"transaction" => attrs})

    test "refuses a value that is no id and books nothing",
         %{conn: conn, world: world, trade: trade} do
      deposit =
        trade
        |> Map.take(["portfolio_id", "date", "currency_code"])
        |> Map.put("gross_amount", "9")

      attempts =
        for {type, attrs} <- [{"buy", trade}, {"sell", trade}, {"deposit", deposit}],
            value <- ["Tagesgeld", "12abc", 1.5, true, false, ["1"], %{"id" => 1}],
            do: {type, value, Map.merge(attrs, %{"type" => type, "cash_account_id" => value})}

      answers =
        for {type, value, attrs} <- attempts do
          answer = post_transaction(conn, attrs)
          {type, value, answer.status, json_response(answer, answer.status)["errors"]}
        end

      assert answers ==
               for(
                 {type, value, _attrs} <- attempts,
                 do: {type, value, 422, %{"cash_account_id" => ["is invalid"]}}
               )

      assert length(Ledger.list_transactions_for_portfolio(world.portfolio.id)) == 2
      assert cash_balances(conn, [world.cash]) == ["400"]
    end

    test "books on the depot's account when none or that account is named",
         %{conn: conn, world: world, trade: trade} do
      named = [
        %{},
        %{"cash_account_id" => nil},
        %{"cash_account_id" => ""},
        %{"cash_account_id" => world.cash.id},
        %{"cash_account_id" => to_string(world.cash.id)}
      ]

      for type <- ["buy", "sell"], cash <- named do
        assert %{"data" => booked} =
                 conn
                 |> post_transaction(trade |> Map.put("type", type) |> Map.merge(cash))
                 |> json_response(201)

        assert {type, cash, booked["cash_account_id"]} == {type, cash, world.cash.id}
      end

      assert cash_balances(conn, [world.cash]) == ["400"]
    end

    # User story (docs/integration/api-and-mcp.md, `POST /api/v1/transactions`):
    # As the agent booking a trade on a wrong depot,
    # I want the refusal to name the depot and not the account I left out,
    # so that I correct the depot instead of adding a field a trade never needs.
    #
    # Acceptance criteria:
    # - A buy or a sell without `cash_account_id` whose depot is another
    #   portfolio's, unknown, no id or missing answers 422 with
    #   `securities_account_id` as the only key, and books nothing.
    # - A second mistake is still named beside it: a missing quantity, and a
    #   cash account that is no id.
    test "names the depot alone when the depot is wrong",
         %{conn: conn, world: world, trade: trade} do
      other = base_world(name: "Trade 2", cash_name: "Trade Cash 2", depot_name: "Trade Depot 2")

      depots = [
        {other.depot.id, "must belong to the selected portfolio"},
        {to_string(other.depot.id), "must belong to the selected portfolio"},
        {other.depot.id + 1_000_000, "does not exist"},
        {"Depot 2", "is invalid"},
        {nil, "can't be blank"}
      ]

      attempts = for type <- ["buy", "sell"], {depot, error} <- depots, do: {type, depot, error}

      errors = fn attrs ->
        conn |> post_transaction(attrs) |> json_response(422) |> Map.fetch!("errors")
      end

      wrong_depot = fn type, depot ->
        Map.merge(trade, %{"type" => type, "securities_account_id" => depot})
      end

      answers =
        for {type, depot, _error} <- attempts,
            do: {type, depot, errors.(wrong_depot.(type, depot))}

      assert answers ==
               for(
                 {type, depot, error} <- attempts,
                 do: {type, depot, %{"securities_account_id" => [error]}}
               )

      for {type, depot, error} <- attempts do
        no_quantity = type |> wrong_depot.(depot) |> Map.delete("quantity")

        assert errors.(no_quantity) == %{
                 "securities_account_id" => [error],
                 "quantity" => ["can't be blank"]
               }

        no_id = type |> wrong_depot.(depot) |> Map.put("cash_account_id", "Tagesgeld")

        assert errors.(no_id) == %{
                 "securities_account_id" => [error],
                 "cash_account_id" => ["is invalid"]
               }
      end

      assert length(Ledger.list_transactions_for_portfolio(world.portfolio.id)) == 2
      assert Ledger.list_transactions_for_portfolio(other.portfolio.id) == []
    end
  end

  # User story (docs/integration/api-and-mcp.md, `PATCH /api/v1/transactions/:id`):
  # As the agent correcting a trade booked to the wrong depot,
  # I want a PATCH of its depot to move its cash with it, under the checks a
  # new trade meets,
  # so that the shares and the cash never end up with two depots.
  #
  # Acceptance criteria:
  # - A PATCH of `securities_account_id` alone moves a buy and a sell to that
  #   depot's cash account; the answer names it and both balances follow.
  # - A `cash_account_id` named beside the new depot that is not that depot's
  #   answers 422 on `cash_account_id`; another portfolio's depot without its
  #   `portfolio_id` answers 422 on `securities_account_id`. Neither writes.
  # - A `cash_account_id` that is no id or blank text is refused as that
  #   alone, as without a new depot: no account was named to compare.
  # - With both named, the trade moves to that portfolio, depot and account.
  # - A trade paired with another account than its depot's, as an import may
  #   store it, keeps it under a PATCH that leaves the depot as stored, the
  #   depot sent back unchanged included.
  describe "a PATCH of a trade's depot" do
    setup do
      world = base_world(name: "Depot Move", cash_name: "Move Cash 1", depot_name: "Move Depot 1")
      two = add_depot(world.portfolio, cash_name: "Move Cash 2", depot_name: "Move Depot 2")
      security = create_security!(name: "Move Co", ticker: "MVE")
      deposit!(world, "500", ~D[2026-01-01])
      deposit!(%{world | cash: two.cash}, "500", ~D[2026-01-01])
      buy = buy!(world, security, quantity: "4", price: "25", date: ~D[2026-01-05])

      %{world: world, two: two, security: security, buy: buy}
    end

    defp cash_balances(conn, accounts) do
      balances =
        conn
        |> api_conn()
        |> get("/api/v1/cash_accounts")
        |> json_response(200)
        |> Map.fetch!("data")
        |> Map.new(&{&1["id"], &1["balance"]})

      Enum.map(accounts, &Map.fetch!(balances, &1.id))
    end

    defp patch_transaction(conn, id, attrs),
      do: patch_json(conn, "/api/v1/transactions/#{id}", %{"transaction" => attrs})

    test "moves a buy and a sell to that depot's cash account",
         %{conn: conn, world: world, two: two, security: security, buy: buy} do
      sell = sell!(world, security, quantity: "1", price: "30", date: ~D[2026-01-06])
      assert cash_balances(conn, [world.cash, two.cash]) == ["430", "500"]

      for tx <- [buy, sell] do
        assert %{"data" => moved} =
                 conn
                 |> patch_transaction(tx.id, %{"securities_account_id" => two.depot.id})
                 |> json_response(200)

        assert moved["securities_account_id"] == two.depot.id
        assert moved["cash_account_id"] == two.cash.id
      end

      assert cash_balances(conn, [world.cash, two.cash]) == ["500", "430"]
    end

    test "refuses another account than the depot's and another portfolio's depot alone",
         %{conn: conn, world: world, two: two, buy: buy} do
      other = base_world(name: "Move 3", cash_name: "Move Cash 3", depot_name: "Move Depot 3")

      assert %{"errors" => %{"cash_account_id" => ["must match the selected depot"]}} =
               conn
               |> patch_transaction(buy.id, %{
                 "securities_account_id" => two.depot.id,
                 "cash_account_id" => world.cash.id
               })
               |> json_response(422)

      assert %{
               "errors" =>
                 %{"securities_account_id" => ["must belong to the selected portfolio"]} = errors
             } =
               conn
               |> patch_transaction(buy.id, %{"securities_account_id" => other.depot.id})
               |> json_response(422)

      assert Map.keys(errors) == ["securities_account_id"]

      stored = Ledger.get_transaction(buy.id)
      assert stored.securities_account_id == world.depot.id
      assert stored.cash_account_id == world.cash.id
      assert cash_balances(conn, [world.cash, two.cash, other.cash]) == ["400", "500", "0"]

      assert %{"data" => moved} =
               conn
               |> patch_transaction(buy.id, %{
                 "portfolio_id" => other.portfolio.id,
                 "securities_account_id" => other.depot.id
               })
               |> json_response(200)

      assert moved["portfolio_id"] == other.portfolio.id
      assert moved["cash_account_id"] == other.cash.id
      assert cash_balances(conn, [world.cash, two.cash, other.cash]) == ["500", "500", "-100"]
    end

    test "refuses a cash account that is no id as that alone, a new depot beside it or not",
         %{conn: conn, two: two, buy: buy} do
      stored = Ledger.get_transaction(buy.id)

      for {value, error} <- [{"Tagesgeld", "is invalid"}, {"  ", "can't be blank"}],
          move <- [%{"securities_account_id" => two.depot.id}, %{}] do
        assert conn
               |> patch_transaction(buy.id, Map.put(move, "cash_account_id", value))
               |> json_response(422) == %{"errors" => %{"cash_account_id" => [error]}}
      end

      assert Ledger.get_transaction(buy.id) == stored
    end

    test "keeps the account of a trade paired with another one while its depot stays",
         %{conn: conn, world: world, two: two, buy: buy} do
      # The pairing an import may store: the first depot, the second account.
      assert conn
             |> patch_transaction(buy.id, %{"cash_account_id" => two.cash.id})
             |> json_response(200)

      for attrs <- [
            %{"notes" => "paid from the second account"},
            %{"securities_account_id" => world.depot.id, "notes" => "the depot sent back"}
          ] do
        assert %{"data" => kept} =
                 conn |> patch_transaction(buy.id, attrs) |> json_response(200)

        assert kept["notes"] == attrs["notes"]
        assert kept["securities_account_id"] == world.depot.id
        assert kept["cash_account_id"] == two.cash.id
      end

      assert cash_balances(conn, [world.cash, two.cash]) == ["500", "400"]
    end
  end

  # User story (docs/integration/api-and-mcp.md, `PATCH /api/v1/transactions/:id`;
  # ADR-0015: a settlement amount is in the cash account's currency):
  # As the agent moving a USD trade from my EUR account's depot to my GBP
  # account's,
  # I want the PATCH refused until it states the amounts in GBP,
  # so that the 750 euros the broker settled never become 750 pounds.
  #
  # Acceptance criteria:
  # - A buy of 10 at 81.00 USD, settled 750.00 EUR with fees of 5.00, moved by
  #   its depot or by its cash account alone, answers 422 on each amount it
  #   stores in EUR, naming both currencies; the row and the balances stay.
  # - A trade of the USD security booked in EUR is refused on its currency
  #   first; called GBP by the PATCH, it owes its price too. The cash of a EUR
  #   security's buy is no different.
  # - With the amounts stated, the same number included, the trade moves and
  #   the GBP account pays them.
  # - A move between two EUR accounts states nothing.
  describe "a PATCH that moves a trade to a cash account in another currency" do
    setup do
      world = base_world(name: "FX Move", cash_name: "FXM EUR", depot_name: "FXM EUR Depot")
      usd = create_security!(name: "FX Move Inc.", ticker: "FXM", currency: "USD")
      eur = create_security!(name: "FX Move AG", ticker: "FXA", currency: "EUR")

      gbp =
        add_depot(world.portfolio,
          cash_name: "FXM GBP",
          depot_name: "FXM GBP Depot",
          cash_currency: "GBP"
        )

      trade =
        cross_trade!(world, usd,
          quantity: "10",
          price: "81",
          settled: "750",
          fees: "5",
          gross: "755",
          date: ~D[2026-01-07]
        )

      %{world: world, usd: usd, eur: eur, gbp: gbp, trade: trade}
    end

    @restate "is stored in EUR: state it in GBP"

    defp refused_fields(conn, id, attrs) do
      %{"errors" => errors} = conn |> patch_transaction(id, attrs) |> json_response(422)
      assert errors |> Map.values() |> Enum.uniq() == [[@restate]]
      errors |> Map.keys() |> Enum.sort()
    end

    test "names each amount to state and stores nothing",
         %{conn: conn, world: world, usd: usd, eur: eur, gbp: gbp, trade: trade} do
      stored = Ledger.get_transaction(trade.id)
      amounts = ["fees", "gross_amount", "settlement_amount", "settlement_fx_rate"]

      for move <- [
            %{"securities_account_id" => gbp.depot.id},
            %{"cash_account_id" => gbp.cash.id}
          ] do
        assert refused_fields(conn, trade.id, move) == amounts

        assert refused_fields(conn, trade.id, Map.put(move, "gross_amount", "640")) ==
                 amounts -- ["gross_amount"]
      end

      all_but_fees = %{
        "securities_account_id" => gbp.depot.id,
        "security_amount" => "810",
        "settlement_amount" => "640",
        "gross_amount" => "645"
      }

      assert refused_fields(conn, trade.id, all_but_fees) == ["fees"]
      assert Ledger.get_transaction(trade.id) == stored

      booked_in_eur = fn security, legs ->
        {:ok, tx} =
          Ledger.create_transaction(
            Portfolixir.Actor.owner_ui(),
            Map.merge(
              %{
                portfolio_id: world.portfolio.id,
                securities_account_id: world.depot.id,
                security_id: security.id,
                type: "buy",
                date: ~D[2026-01-08],
                quantity: "10",
                price: "75",
                currency_code: "EUR",
                gross_amount: "750"
              },
              legs
            )
          )

        tx
      end

      imported = booked_in_eur.(usd, %{settlement_amount: "750", security_amount: "810"})
      move = %{"securities_account_id" => gbp.depot.id}

      assert %{"errors" => %{"currency_code" => [_neither_currency]} = errors} =
               conn |> patch_transaction(imported.id, move) |> json_response(422)

      assert map_size(errors) == 1
      move = Map.put(move, "currency_code", "GBP")

      assert refused_fields(conn, imported.id, move) ==
               ["gross_amount", "price", "settlement_amount", "settlement_fx_rate"]

      plain = booked_in_eur.(eur, %{})
      move = %{"securities_account_id" => gbp.depot.id, "settlement_fx_rate" => "0.85"}
      assert refused_fields(conn, plain.id, move) == ["gross_amount"]

      assert cash_balances(conn, [world.cash, gbp.cash]) == ["-2255", "0"]
    end

    test "books the amounts it states, and none is owed within one currency",
         %{conn: conn, world: world, gbp: gbp, trade: trade} do
      euro = add_depot(world.portfolio, cash_name: "FXM EUR 2", depot_name: "FXM EUR Depot 2")

      assert %{"data" => %{"gross_amount" => "755", "settlement_amount" => "750"}} =
               conn
               |> patch_transaction(trade.id, %{"securities_account_id" => euro.depot.id})
               |> json_response(200)

      assert cash_balances(conn, [world.cash, euro.cash, gbp.cash]) == ["0", "-755", "0"]

      assert %{"data" => moved} =
               conn
               |> patch_transaction(trade.id, %{
                 "securities_account_id" => gbp.depot.id,
                 "security_amount" => "810",
                 "settlement_amount" => "640",
                 "fees" => "5",
                 "gross_amount" => "645"
               })
               |> json_response(200)

      assert moved["cash_account_id"] == gbp.cash.id
      assert moved["settlement_fx_rate"] == "0.790123"
      assert cash_balances(conn, [world.cash, euro.cash, gbp.cash]) == ["0", "0", "-645"]
    end
  end

  # User story (docs/integration/api-and-mcp.md, `PATCH /api/v1/transactions/:id`):
  # As the agent correcting a booking of the wrong kind,
  # I want a dividend or a delivery that I PATCH to a buy or a sell to book on
  # its depot's cash account, under the checks a new trade meets,
  # so that the shares and the cash do not end up with two depots.
  #
  # Acceptance criteria:
  # - A dividend on the first depot, credited to the second one's account,
  #   PATCHed to a buy of 10 at 81 takes the 810 from the first depot's
  #   account and none from the second's; PATCHed to a sell it credits it.
  # - A delivery, which has no cash account, PATCHed with `type` alone books on
  #   its depot's account, a `cash_account_id` of null beside it included.
  # - Another account named, the one the dividend was credited to included,
  #   answers 422 on `cash_account_id` and nothing is stored.
  describe "a PATCH that turns another kind into a trade" do
    setup do
      world = base_world(name: "Retype", cash_name: "Retype Cash 1", depot_name: "Retype Depot 1")
      two = add_depot(world.portfolio, cash_name: "Retype Cash 2", depot_name: "Retype Depot 2")
      security = create_security!(name: "Retype Co", ticker: "RTY")

      booked = fn attrs ->
        {:ok, tx} =
          Ledger.create_transaction(
            Portfolixir.Actor.owner_ui(),
            Map.merge(
              %{
                portfolio_id: world.portfolio.id,
                securities_account_id: world.depot.id,
                security_id: security.id,
                date: ~D[2026-01-05],
                currency_code: "EUR"
              },
              attrs
            )
          )

        tx
      end

      %{
        world: world,
        two: two,
        dividend: fn ->
          booked.(%{type: "dividend", cash_account_id: two.cash.id, gross_amount: "810.00"})
        end,
        delivery: fn ->
          booked.(%{type: "inbound_delivery", quantity: "10", price: "80.00"})
        end
      }
    end

    test "books on its depot's cash account",
         %{conn: conn, world: world, two: two, dividend: dividend, delivery: delivery} do
      figures = %{"quantity" => "10", "price" => "81.00"}

      for {type, balances} <- [{"buy", ["-810", "0"]}, {"sell", ["0", "0"]}] do
        assert %{"data" => trade} =
                 conn
                 |> patch_transaction(dividend.().id, Map.put(figures, "type", type))
                 |> json_response(200)

        assert trade["securities_account_id"] == world.depot.id
        assert trade["cash_account_id"] == world.cash.id
        assert cash_balances(conn, [world.cash, two.cash]) == balances
      end

      for {attrs, balance} <- [
            {%{"type" => "buy"}, "-800"},
            {%{"type" => "sell", "cash_account_id" => nil}, "0"}
          ] do
        assert %{"data" => trade} =
                 conn |> patch_transaction(delivery.().id, attrs) |> json_response(200)

        assert trade["cash_account_id"] == world.cash.id
        assert cash_balances(conn, [world.cash, two.cash]) == [balance, "0"]
      end
    end

    test "refuses another account than its depot's",
         %{conn: conn, two: two, dividend: dividend, delivery: delivery} do
      for {row, attrs} <- [
            {dividend.(), %{"type" => "buy", "quantity" => "10", "price" => "81.00"}},
            {delivery.(), %{"type" => "sell"}}
          ] do
        stored = Ledger.get_transaction(row.id)

        assert %{"errors" => %{"cash_account_id" => ["must match the selected depot"]} = errors} =
                 conn
                 |> patch_transaction(row.id, Map.put(attrs, "cash_account_id", two.cash.id))
                 |> json_response(422)

        assert Map.keys(errors) == ["cash_account_id"]
        assert Ledger.get_transaction(row.id) == stored
      end
    end
  end

  # User story:
  # As an API/MCP client cleaning up account setup,
  # I want to rename accounts and be stopped from deleting ones still in use,
  # so that I never orphan a referenced transaction.
  test "updates accounts and refuses to delete referenced ones", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "ETF",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-02],
        quantity: "1",
        price: "10",
        currency_code: "EUR"
      })

    renamed_cash =
      conn
      |> patch_json("/api/v1/cash_accounts/#{cash.id}", %{"cash_account" => %{"name" => "Main"}})
      |> json_response(200)
      |> Map.fetch!("data")

    assert renamed_cash["name"] == "Main"

    renamed_depot =
      conn
      |> patch_json("/api/v1/securities_accounts/#{depot.id}", %{
        "securities_account" => %{"name" => "Main Depot"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert renamed_depot["name"] == "Main Depot"

    # ADR-0050 §11: the 409 counts what references the account and names the
    # merge preview as the remedy.
    assert %{"errors" => depot_conflict} =
             conn
             |> api_conn()
             |> delete("/api/v1/securities_accounts/#{depot.id}")
             |> json_response(409)

    assert depot_conflict["detail"] =~ "securities account is referenced by existing records"
    assert depot_conflict["referenced_by"] == %{"transactions" => 1}
    assert depot_conflict["remedy"] == "merge"

    assert %{"errors" => cash_conflict} =
             conn
             |> api_conn()
             |> delete("/api/v1/cash_accounts/#{cash.id}")
             |> json_response(409)

    assert cash_conflict["detail"] =~ "cash account is referenced by existing records"
    assert cash_conflict["referenced_by"] == %{"transactions" => 1, "securities_accounts" => 1}
    assert cash_conflict["remedy"] == "merge"

    {:ok, spare} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Spare",
        currency_code: "EUR"
      })

    deleted = conn |> api_conn() |> delete("/api/v1/cash_accounts/#{spare.id}")
    assert response(deleted, 204) == ""
    assert Portfolios.get_cash_account(spare.id) == nil
  end

  # User story:
  # As an API/MCP client inspecting a large portfolio,
  # I want to filter holdings by security,
  # so that I do not fetch every position to read one.
  test "filters holdings by security", %{conn: conn} do
    {:ok, s1} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "A",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, s2} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "B",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    for security <- [s1, s2] do
      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-01-02],
          quantity: "1",
          price: "10",
          currency_code: "EUR"
        })
    end

    all =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio.id}/holdings")
      |> json_response(200)
      |> Map.fetch!("data")

    assert length(all) == 2

    filtered =
      conn
      |> api_conn()
      |> get("/api/v1/portfolios/#{portfolio.id}/holdings?security_id=#{s1.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(filtered, & &1["security_id"]) == [s1.id]
  end

  # User story:
  # As an API client (and the LLM behind it),
  # I want to refresh and read exchange rates,
  # so that multi-currency valuations convert into the portfolio base currency.
  #
  # Acceptance criteria:
  # - `POST /api/v1/exchange_rates/sync` returns the provider sync result.
  # - `GET /api/v1/exchange_rates` lists the stored rates as decimal strings.
  test "syncs and lists exchange rates", %{conn: conn} do
    FxRateFake.clear_response()

    FxRateFake.put_response(
      {:ok,
       [
         %{
           base_currency: "EUR",
           quote_currency: "USD",
           date: ~D[2026-06-04],
           rate: "1.25",
           source: "ecb"
         }
       ]}
    )

    sync =
      conn
      |> api_conn()
      |> post("/api/v1/exchange_rates/sync")
      |> json_response(200)
      |> Map.fetch!("data")

    assert sync["provider"] == "fake"
    assert sync["status"] == "ok"
    assert sync["upserted"] == 1

    rates =
      conn
      |> api_conn()
      |> get("/api/v1/exchange_rates")
      |> json_response(200)
      |> Map.fetch!("data")

    assert [
             %{
               "base_currency" => "EUR",
               "quote_currency" => "USD",
               "rate" => "1.25",
               "source" => "ecb"
             }
           ] = rates
  end

  # User story:
  # As an API client (and the LLM behind it),
  # I want to read classification trees and build custom ones with assignments,
  # so that securities can be organised like folders, alongside the locked
  # built-in asset-class and currency trees.
  test "lists built-in classifications and manages custom trees", %{conn: conn} do
    Portfolixir.Classifications.ensure_builtins()

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Arbolia",
        currency_code: "USD",
        asset_class: "equity"
      })

    trees =
      conn
      |> api_conn()
      |> get("/api/v1/classifications")
      |> json_response(200)
      |> Map.fetch!("data")

    asset = Enum.find(trees, &(&1["key"] == "asset_class"))
    assert asset["built_in"] == true
    assert Enum.any?(asset["categories"], &(&1["key"] == "equity"))

    classification =
      conn
      |> post_json("/api/v1/classifications", %{"classification" => %{"name" => "My Strategy"}})
      |> json_response(201)
      |> Map.fetch!("data")

    refute classification["built_in"]

    category =
      conn
      |> post_json("/api/v1/classifications/#{classification["id"]}/categories", %{
        "category" => %{"name" => "Core", "color" => "#7C3AED"}
      })
      |> json_response(201)
      |> Map.fetch!("data")

    assert category["color"] == "#7c3aed"

    assignment =
      conn
      |> put_json("/api/v1/classifications/#{classification["id"]}/assignments", %{
        "security_id" => security.id,
        "category_id" => category["id"]
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert assignment["category_id"] == category["id"]

    # Built-in trees reject structural edits.
    locked =
      conn
      |> post_json("/api/v1/classifications/#{asset["id"]}/categories", %{
        "category" => %{"name" => "Nope"}
      })
      |> json_response(422)

    assert locked["errors"]["detail"] =~ "built-in"
  end

  # User story:
  # As an API/MCP client refining a taxonomy,
  # I want to update and delete classifications and categories and bulk-assign
  # securities, so that I can maintain trees in place rather than only create.
  test "updates, bulk-assigns and deletes custom classification trees", %{conn: conn} do
    {:ok, s1} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Alpha",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, s2} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Beta",
        currency_code: "EUR",
        asset_class: "equity"
      })

    classification =
      conn
      |> post_json("/api/v1/classifications", %{"classification" => %{"name" => "Strategy"}})
      |> json_response(201)
      |> Map.fetch!("data")

    cid = classification["id"]

    parent =
      conn
      |> post_json("/api/v1/classifications/#{cid}/categories", %{
        "category" => %{"name" => "Equity"}
      })
      |> json_response(201)
      |> Map.fetch!("data")

    child =
      conn
      |> post_json("/api/v1/classifications/#{cid}/categories", %{
        "category" => %{"name" => "Core"}
      })
      |> json_response(201)
      |> Map.fetch!("data")

    # Patch classification metadata in place.
    updated =
      conn
      |> patch_json("/api/v1/classifications/#{cid}", %{
        "classification" => %{"name" => "Strategy v2", "description" => "Core/satellite"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert updated["name"] == "Strategy v2"
    assert updated["description"] == "Core/satellite"

    # Patch a category: description, color and re-home it under a parent.
    recolored =
      conn
      |> patch_json("/api/v1/classifications/#{cid}/categories/#{child["id"]}", %{
        "category" => %{
          "description" => "Core holdings",
          "color" => "#2563EB",
          "parent_id" => parent["id"]
        }
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert recolored["description"] == "Core holdings"
    assert recolored["color"] == "#2563eb"
    assert recolored["parent_id"] == parent["id"]

    # A single assign reports that it created a fresh slot.
    created =
      conn
      |> put_json("/api/v1/classifications/#{cid}/assignments", %{
        "security_id" => s1.id,
        "category_id" => child["id"]
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert created["status"] == "created"

    # Bulk assign moves several securities to one category in one call.
    bulk =
      conn
      |> put_json("/api/v1/classifications/#{cid}/assignments/bulk", %{
        "category_id" => parent["id"],
        "security_ids" => [s1.id, s2.id]
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert bulk["assigned"] == 2

    # Re-assigning the moved security now reports a move, not a create.
    moved =
      conn
      |> put_json("/api/v1/classifications/#{cid}/assignments", %{
        "security_id" => s1.id,
        "category_id" => child["id"]
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert moved["status"] == "moved"
    assert moved["previous_category_id"] == parent["id"]

    # Deleting a category cascades its assignments; deleting the tree cascades all.
    assert conn
           |> api_conn()
           |> delete("/api/v1/classifications/#{cid}/categories/#{child["id"]}")
           |> json_response(200)
           |> Map.fetch!("data") == %{"deleted" => true}

    assert conn
           |> api_conn()
           |> delete("/api/v1/classifications/#{cid}")
           |> json_response(200)
           |> Map.fetch!("data") == %{"deleted" => true}
  end

  # User story:
  # As an API/MCP client paging a large catalog,
  # I want limit/offset on the securities list,
  # so that responses stay small instead of dumping the whole table.
  test "paginates the securities list with limit and offset", %{conn: conn} do
    for name <- ["Aaa", "Bbb", "Ccc"] do
      {:ok, _} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{name: name, currency_code: "EUR"})
    end

    page1 =
      conn
      |> api_conn()
      |> get("/api/v1/securities?limit=2")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(page1, & &1["name"]) == ["Aaa", "Bbb"]

    page2 =
      conn
      |> api_conn()
      |> get("/api/v1/securities?limit=2&offset=2")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Enum.map(page2, & &1["name"]) == ["Ccc"]

    invalid =
      conn
      |> api_conn()
      |> get("/api/v1/securities?limit=-1")
      |> json_response(422)

    assert invalid["errors"]["limit"] == ["is invalid"]
  end

  # User story:
  # As an API client filtering quote history by date,
  # I want invalid date parameters to return field-specific validation errors,
  # so that clients can distinguish malformed filters from missing securities.
  #
  # Acceptance criteria:
  # - Invalid `from` returns 422 with a `from` error.
  # - Invalid `to` returns 422 with a `to` error.
  # - The existing security is not treated as missing when only date params are invalid.
  test "quote list returns field errors for invalid date filters", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Date Filter Security",
        currency_code: "EUR",
        provider: "manual"
      })

    invalid_from =
      conn
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/quotes?from=not-a-date")
      |> json_response(422)

    assert invalid_from == %{"errors" => %{"from" => ["is invalid"]}}

    invalid_to =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/quotes?to=2026-99-99")
      |> json_response(422)

    assert invalid_to == %{"errors" => %{"to" => ["is invalid"]}}
  end

  # User story:
  # As a local portfolio maintainer using API clients,
  # I want updates, deletes, and validation errors to be predictable,
  # so that clients can recover without scraping HTML or stack traces.
  #
  # Acceptance criteria:
  # - PATCH updates an existing security and DELETE removes it.
  # - DELETE returns 409 JSON when existing transactions still reference the security.
  # - Validation errors are returned as structured JSON field errors.
  # - Invalid external action inputs are rejected without creating atoms.
  test "updates deletes and reports structured validation errors", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Old Name",
        currency_code: "EUR",
        provider: "manual"
      })

    updated =
      conn
      |> patch_json("/api/v1/securities/#{security.id}", %{
        "security" => %{"name" => "New Name", "ticker_symbol" => "new"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert updated["name"] == "New Name"
    assert updated["ticker_symbol"] == "NEW"

    invalid =
      conn
      |> post_json("/api/v1/securities", %{"security" => %{"name" => ""}})
      |> json_response(422)

    assert %{"errors" => %{"currency_code" => [_], "name" => [_]}} = invalid

    invalid_search =
      conn
      |> api_conn()
      |> get("/api/v1/securities/search?query=arbolia&type=__bad__")
      |> json_response(422)

    assert invalid_search == %{"errors" => %{"type" => ["is invalid"]}}

    invalid_sort =
      conn
      |> api_conn()
      |> get("/api/v1/securities?sort=__bad__")
      |> json_response(422)

    assert invalid_sort == %{"errors" => %{"sort" => ["is invalid"]}}

    missing_quote_target =
      conn
      |> put_json("/api/v1/securities/999999/quotes", %{
        "quotes" => [%{"date" => "2026-05-16", "close" => "43.75", "source" => "manual"}]
      })
      |> json_response(404)

    assert missing_quote_target == %{"errors" => %{"detail" => "not found"}}

    {:ok, protected_security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Referenced Security",
        currency_code: "EUR",
        provider: "manual"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Delete Guard Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash_account} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Delete Guard Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash_account.id,
        name: "Delete Guard Depot"
      })

    assert {:ok, _transaction} =
             Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
               portfolio_id: portfolio.id,
               securities_account_id: depot.id,
               cash_account_id: cash_account.id,
               security_id: protected_security.id,
               type: "buy",
               date: ~D[2026-05-15],
               quantity: Decimal.new("1"),
               price: Decimal.new("100"),
               fees: Decimal.new("0"),
               taxes: Decimal.new("0"),
               currency_code: "EUR"
             })

    conflict =
      build_conn()
      |> api_conn()
      |> delete("/api/v1/securities/#{protected_security.id}")
      |> json_response(409)

    assert conflict["errors"]["detail"] =~ "security is referenced by existing records"
    assert conflict["errors"]["referenced_by"] == %{"transactions" => 1}
    assert Catalog.get_security(protected_security.id)

    conn = build_conn() |> api_conn() |> delete("/api/v1/securities/#{security.id}")
    assert response(conn, 204) == ""
    assert Catalog.get_security(security.id) == nil
  end

  # User story:
  # As a non-browser client (or the MCP companion),
  # I want to request the FIFO-matched trades for a security,
  # so that I can show realised P&L and open exposure outside the UI.
  #
  # Acceptance criteria:
  # - GET /api/v1/securities/:id/trades returns open_lots, closed_trades and
  #   orphan_sells.
  # - Decimal financial values are serialized as strings.
  # - Unknown ids return 404.
  test "exposes FIFO trades through GET /api/v1/securities/:id/trades", %{conn: _conn} do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Arbolia Inc.",
        ticker_symbol: "ARBL",
        currency_code: "USD",
        asset_class: "equity"
      })

    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Trades Portfolio",
        base_currency_code: "USD"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "USD",
        currency_code: "USD"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "USD Depot"
      })

    common = %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      fees: Decimal.new("0"),
      taxes: Decimal.new("0"),
      currency_code: "USD"
    }

    {:ok, _} =
      Ledger.create_transaction(
        Portfolixir.Actor.owner_ui(),
        Map.merge(common, %{
          type: "buy",
          date: ~D[2026-01-10],
          quantity: Decimal.new("10"),
          price: Decimal.new("100.00")
        })
      )

    {:ok, _} =
      Ledger.create_transaction(
        Portfolixir.Actor.owner_ui(),
        Map.merge(common, %{
          type: "sell",
          date: ~D[2026-04-10],
          quantity: Decimal.new("4"),
          price: Decimal.new("150.00")
        })
      )

    response =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/trades")
      |> json_response(200)

    assert %{
             "data" => %{
               "method" => "fifo",
               "open_lots" => [_],
               "closed_trades" => [closed],
               "orphan_sells" => []
             }
           } = response

    # Decimals are strings, not floats
    assert is_binary(closed["realized_pnl_abs"])
    assert closed["quantity"] == "4"
    assert closed["realized_pnl_abs"] == "200"
    assert closed["holding_period_days"] == 90

    not_found =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/999999/trades")
      |> json_response(404)

    assert not_found == %{"errors" => %{"detail" => "not found"}}

    # A from/to window covering only the open lot's open date keeps the open lot
    # but drops the later-closed round trip (filtered by its close date).
    windowed =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/trades?from=2026-01-01&to=2026-02-01")
      |> json_response(200)

    assert %{"data" => %{"open_lots" => [_], "closed_trades" => [], "orphan_sells" => []}} =
             windowed

    # An invalid date is a 422 naming the offending field, not a crash.
    invalid_from =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/trades?from=not-a-date")
      |> json_response(422)

    assert invalid_from == %{"errors" => %{"from" => ["is invalid"]}}

    invalid_to =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/#{security.id}/trades?to=2026-13-99")
      |> json_response(422)

    assert invalid_to == %{"errors" => %{"to" => ["is invalid"]}}

    # A non-numeric security id is a 404, not a 500.
    bad_id =
      build_conn()
      |> api_conn()
      |> get("/api/v1/securities/not-a-number/trades")
      |> json_response(404)

    assert bad_id == %{"errors" => %{"detail" => "not found"}}
  end

  # User story:
  # As a local portfolio maintainer steering a cash quote (issue #335),
  # I want to set a portfolio's cash target weight through the API,
  # so that non-browser clients and the MCP companion can manage the SOLL cash
  # share like the UI.
  #
  # Acceptance criteria:
  # - PATCH /api/v1/portfolios/:portfolio_id with a valid cash_target_weight in
  #   [0, 1] returns 200 and the stored value as a decimal string.
  # - An out-of-range cash_target_weight returns 422 with a field error.
  # - A non-numeric cash_target_weight returns 422 with a field error.
  # - A syntactically valid but unknown portfolio id returns the normal 404 JSON.
  # - A non-numeric portfolio id in the path returns the normal 404 JSON.
  test "patches a portfolio's cash target weight and reports errors", %{conn: conn} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Cash Target Portfolio",
        base_currency_code: "EUR"
      })

    updated =
      conn
      |> patch_json("/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "0.05"}
      })
      |> json_response(200)
      |> Map.fetch!("data")

    assert updated["id"] == portfolio.id
    assert updated["cash_target_weight"] == "0.05"

    out_of_range =
      conn
      |> patch_json("/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "2"}
      })
      |> json_response(422)

    assert %{"errors" => %{"cash_target_weight" => [_]}} = out_of_range

    not_a_number =
      conn
      |> patch_json("/api/v1/portfolios/#{portfolio.id}", %{
        "portfolio" => %{"cash_target_weight" => "not-a-number"}
      })
      |> json_response(422)

    assert %{"errors" => %{"cash_target_weight" => [_]}} = not_a_number

    missing =
      conn
      |> patch_json("/api/v1/portfolios/999999", %{
        "portfolio" => %{"cash_target_weight" => "0.05"}
      })
      |> json_response(404)

    assert missing == %{"errors" => %{"detail" => "not found"}}

    invalid_id =
      conn
      |> patch_json("/api/v1/portfolios/not-an-id", %{
        "portfolio" => %{"cash_target_weight" => "0.05"}
      })
      |> json_response(404)

    assert invalid_id == %{"errors" => %{"detail" => "not found"}}
  end
end
