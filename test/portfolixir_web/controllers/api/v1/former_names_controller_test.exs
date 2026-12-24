defmodule PortfolixirWeb.Api.V1.FormerNamesControllerTest do
  # ADR-0050 §4 over the API (L2, #884; risk-tier: import idempotency,
  # ADR-0036): a cash account's and a depot's former names are listed on
  # their payloads, a rename says on its answer which case applied, the name
  # guard answers 422, and a former name is removed journaled with
  # DELETE .../former_names?name=. The MCP tools call these routes and say the
  # same in their descriptions (mcp-server/test/tools-accounts.test.ts).
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [store_cash!: 2]
  import Portfolixir.WorldFixtures, only: [cash!: 2, depot!: 3, portfolio!: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios

  setup %{conn: conn} do
    %{conn: api_conn(conn), portfolio: portfolio!("Household")}
  end

  # User story:
  # As the agent renaming an imported account over the API,
  # I want the answer to list the names the account keeps answering to,
  # so that I can tell whether an import that still names the old one books
  # here.
  #
  # Acceptance criteria:
  # - A rename's 200 answer lists the previous name in former_names; GET and
  #   the index list it too, for a cash account and for a depot.
  # - While another account of the kind still carries the previous name as
  #   its live name, former_names stays empty.
  test "former names are on every account payload", %{conn: conn, portfolio: portfolio} do
    cash = cash!(portfolio, "Giro")
    depot = depot!(portfolio, cash, "Depot")

    assert %{"data" => %{"name" => "Main account", "former_names" => ["Giro"]}} =
             conn
             |> patch("/api/v1/cash_accounts/#{cash.id}", %{cash_account: %{name: "Main account"}})
             |> json_response(200)

    assert %{"data" => %{"former_names" => ["Giro"]}} =
             conn |> get("/api/v1/cash_accounts/#{cash.id}") |> json_response(200)

    assert %{"data" => [%{"former_names" => ["Giro"]}]} =
             conn |> get("/api/v1/cash_accounts") |> json_response(200)

    assert %{"data" => %{"former_names" => ["Depot"], "cash_account" => %{"former_names" => _}}} =
             conn
             |> patch("/api/v1/securities_accounts/#{depot.id}", %{
               securities_account: %{name: "Broker depot"}
             })
             |> json_response(200)

    assert %{"data" => [%{"former_names" => ["Depot"]}]} =
             conn |> get("/api/v1/securities_accounts") |> json_response(200)

    # Two live accounts of one name from before the guard: renaming one keeps
    # nothing, because the name still resolves to the other.
    savings = store_cash!(portfolio, "Savings")
    _twin = store_cash!(portfolio, "Savings")

    assert %{"data" => %{"former_names" => []}} =
             conn
             |> patch("/api/v1/cash_accounts/#{savings.id}", %{cash_account: %{name: "Reserve"}})
             |> json_response(200)
  end

  # User story:
  # As the agent creating or renaming accounts over the API,
  # I want a name another account already answers to refused,
  # so that I never re-route an old export onto a new account.
  #
  # Acceptance criteria:
  # - POST with another account's live or former name answers 422 on name.
  # - PATCH to another account's former name answers 422 on name.
  # - Nothing is written.
  test "the name guard answers 422", %{conn: conn, portfolio: portfolio} do
    giro = cash!(portfolio, "Giro")
    savings = cash!(portfolio, "Savings")
    {:ok, _main} = Portfolios.update_cash_account(Actor.owner_ui(), giro, %{name: "Main account"})

    for name <- ["Main account", "Giro"] do
      assert %{"errors" => %{"name" => [_message]}} =
               conn
               |> post("/api/v1/cash_accounts", %{
                 cash_account: %{portfolio_id: portfolio.id, name: name, currency_code: "EUR"}
               })
               |> json_response(422)
    end

    assert %{"errors" => %{"name" => [message]}} =
             conn
             |> patch("/api/v1/cash_accounts/#{savings.id}", %{cash_account: %{name: "Giro"}})
             |> json_response(422)

    assert message =~ "is a former name of cash account ##{giro.id}"
    assert Portfolios.count_cash_accounts() == 2
  end

  # User story:
  # As the agent who no longer wants an old name routed to an account,
  # I want to remove it from the account's former names over the API,
  # so that an import naming it creates a new account again — and I want the
  # removal on the record.
  #
  # Acceptance criteria:
  # - DELETE /api/v1/cash_accounts/:id/former_names?name=Giro answers 200
  #   with the account, its former_names without the name; the removal is
  #   journaled under the API token with before and after.
  # - The depot twin does the same.
  # - A name the account does not carry answers 404; a missing name 422; an
  #   unknown account 404.
  test "a former name is removed, journaled", %{conn: conn, portfolio: portfolio} do
    giro = cash!(portfolio, "Giro")
    {:ok, main} = Portfolios.update_cash_account(Actor.owner_ui(), giro, %{name: "Main account"})
    depot = depot!(portfolio, main, "Depot")

    {:ok, broker} =
      Portfolios.update_securities_account(Actor.owner_ui(), depot, %{name: "Broker depot"})

    assert %{"data" => %{"id" => id, "former_names" => []}} =
             conn
             |> delete("/api/v1/cash_accounts/#{main.id}/former_names?name=Giro")
             |> json_response(200)

    assert id == main.id

    [entry | _] = Journal.list_entries(resource_type: "cash_account", resource_id: "#{main.id}")
    assert entry.actor_type == :api_token_rw
    assert entry.before["former_names"] == ["Giro"]
    assert entry.after["former_names"] == []

    assert %{"data" => %{"former_names" => []}} =
             conn
             |> delete("/api/v1/securities_accounts/#{broker.id}/former_names?name=Depot")
             |> json_response(200)

    assert %{"errors" => %{"detail" => detail}} =
             conn
             |> delete("/api/v1/cash_accounts/#{main.id}/former_names?name=Giro")
             |> json_response(404)

    assert detail =~ "not a former name"

    assert %{"errors" => %{"name" => ["can't be blank"]}} =
             conn
             |> delete("/api/v1/cash_accounts/#{main.id}/former_names")
             |> json_response(422)

    conn
    |> delete("/api/v1/cash_accounts/999999999/former_names?name=Giro")
    |> json_response(404)
  end
end
