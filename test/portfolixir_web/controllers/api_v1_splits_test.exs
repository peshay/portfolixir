defmodule PortfolixirWeb.ApiV1SplitsTest do
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  @auth {"authorization", "Bearer test-api-token"}

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header(elem(@auth, 0), elem(@auth, 1))
  end

  defp split_world do
    world_a = base_world(name: "Api Split A", cash_name: "ASA Cash", depot_name: "ASA Depot")
    world_b = base_world(name: "Api Split B", cash_name: "ASB Cash", depot_name: "ASB Depot")
    security = create_security!(name: "Api Fanout Co", ticker: "AFN")
    buy!(world_a, security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(world_b, security, quantity: "4", price: "100", date: ~D[2026-01-02])
    %{a: world_a, b: world_b, security: security}
  end

  defp split_body(security, extra \\ %{}) do
    Map.merge(
      %{
        "security_id" => security.id,
        "date" => "2026-02-02",
        "ratio_numerator" => 10,
        "ratio_denominator" => 5
      },
      extra
    )
  end

  # User story (ADR-0028 §1/§5, issue #589):
  # As an agent operating Portfolixir over the JSON API,
  # I want a dedicated preview endpoint for the split booking flow,
  # so that I can inspect the per-portfolio fan-out (quantities before and
  # after, current position, warnings) before writing anything.
  #
  # Acceptance criteria:
  # - POST /api/v1/splits/preview returns the normalized ratio, warnings and
  #   one row per positioned portfolio with all quantities as Decimal strings.
  # - The preview writes nothing.
  test "POST /api/v1/splits/preview previews the fan-out with Decimal strings", %{conn: conn} do
    %{a: world_a, b: world_b, security: security} = split_world()

    response =
      conn
      |> api_conn()
      |> post("/api/v1/splits/preview", Jason.encode!(split_body(security)))
      |> json_response(200)

    data = response["data"]
    assert data["security_id"] == security.id
    assert data["date"] == "2026-02-02"
    assert data["ratio_numerator"] == 2
    assert data["ratio_denominator"] == 1
    # No quotes exist in this world: the §2 basis guard says so explicitly
    # instead of implying a clean check (issue #590).
    assert data["warnings"] == ["insufficient_quotes_to_verify_basis"]
    assert data["quote_basis_check"]["status"] == "insufficient_quotes"
    assert data["quotes_around"] == []

    rows = Enum.sort_by(data["portfolios"], & &1["portfolio_id"])
    assert [row_a, row_b] = rows
    assert row_a["portfolio_id"] == world_a.portfolio.id
    assert row_a["portfolio_name"] == "Api Split A"
    assert row_a["quantity_before"] == "10"
    assert row_a["quantity_after"] == "20"
    assert row_a["current_position"] == "20"
    assert row_a["bookable"] == true
    assert row_b["portfolio_id"] == world_b.portfolio.id
    assert row_b["quantity_before"] == "4"
    assert row_b["quantity_after"] == "8"
    assert row_b["current_position"] == "8"
    assert row_b["bookable"] == true

    # Read-only: nothing was booked.
    assert [] ==
             Ledger.list_transactions(security_id: security.id)
             |> Enum.filter(&(&1.type == "split"))
  end

  # User story (ADR-0028 §2, #590):
  # As an MCP agent previewing a split booking,
  # I want the preview to carry the stored closes around the effective date
  # and the basis check, with the flag that overrides it named,
  # so that I can detect an already-adjusted history before booking.
  test "the preview carries the closes around the day and the check of their basis",
       %{conn: conn} do
    %{security: security} = split_world()
    # No jump at the split: the closes stored as raw are adjusted already.
    put_quotes!(security, [{~D[2026-02-01], "10"}, {~D[2026-02-02], "10.2"}])

    %{"data" => data} =
      conn
      |> api_conn()
      |> post("/api/v1/splits/preview", Jason.encode!(split_body(security)))
      |> json_response(200)

    assert data["warnings"] == ["quote_basis_contradiction"]

    assert %{"status" => "contradiction", "expected_basis" => "raw", "observed" => "continuous"} =
             data["quote_basis_check"]

    assert data["quote_basis_check"]["note"] =~ "treat_quotes_as_raw"

    assert [
             %{"date" => "2026-02-01", "close" => "10", "source" => "manual"},
             %{"date" => "2026-02-02", "close" => "10.2", "source" => "manual"}
           ] = data["quotes_around"]
  end

  # User story (ADR-0028 §1/§5, issue #589):
  # As an agent operating Portfolixir over the JSON API,
  # I want one booking call to fan the split out across all positioned
  # portfolios,
  # so that the split books identically through API and UI-less MCP flows.
  #
  # Acceptance criteria:
  # - POST /api/v1/splits returns 201 with the created transactions in the
  #   existing transaction JSON shape (ratio parts as integers).
  test "POST /api/v1/splits books one row per positioned portfolio", %{conn: conn} do
    %{a: world_a, b: world_b, security: security} = split_world()

    response =
      conn
      |> api_conn()
      |> post("/api/v1/splits", Jason.encode!(split_body(security)))
      |> json_response(201)

    transactions = response["data"]["transactions"]
    assert length(transactions) == 2

    for tx <- transactions do
      assert tx["type"] == "split"
      assert tx["security_id"] == security.id
      assert tx["date"] == "2026-02-02"
      assert tx["split_ratio_numerator"] == 2
      assert tx["split_ratio_denominator"] == 1
      assert tx["quantity"] == nil
      assert tx["price"] == nil
    end

    booked = transactions |> Enum.map(& &1["portfolio_id"]) |> Enum.sort()
    assert booked == Enum.sort([world_a.portfolio.id, world_b.portfolio.id])
  end

  # User story (issue #589, API contract):
  # As the operator of a locally exposed API,
  # I want the split endpoints to require the bearer token,
  # so that the write path stays behind the same auth wall as every other
  # /api/v1 route.
  #
  # Acceptance criteria:
  # - Both endpoints return 401 JSON without credentials.
  test "split endpoints require the bearer token", %{conn: conn} do
    for path <- ["/api/v1/splits/preview", "/api/v1/splits"] do
      response =
        conn
        |> put_req_header("accept", "application/json")
        |> put_req_header("content-type", "application/json")
        |> post(path, Jason.encode!(%{}))
        |> json_response(401)

      assert %{"errors" => %{"detail" => "unauthorized"}} = response
    end
  end

  # User story (ADR-0028 §1, issue #589):
  # As an API consumer sending an invalid split request,
  # I want 422 errors in the API's field-keyed shape and 404 for an unknown
  # security,
  # so that failures are machine-readable like every other endpoint's.
  #
  # Acceptance criteria:
  # - Identity ratio, future date and no-position requests return 422 with
  #   %{errors: %{field => [message]}}.
  # - A second same-day split returns 422 naming the existing event.
  # - An unknown security returns 404.
  test "split endpoints translate context errors into API error shapes", %{conn: conn} do
    %{security: security} = split_world()

    identity =
      conn
      |> api_conn()
      |> post(
        "/api/v1/splits/preview",
        Jason.encode!(split_body(security, %{"ratio_numerator" => 5, "ratio_denominator" => 5}))
      )
      |> json_response(422)

    assert [message] = identity["errors"]["ratio"]
    assert message =~ "share count"

    invalid_ratio =
      conn
      |> api_conn()
      |> post(
        "/api/v1/splits",
        Jason.encode!(split_body(security, %{"ratio_numerator" => 0}))
      )
      |> json_response(422)

    assert [message] = invalid_ratio["errors"]["ratio"]
    assert message =~ "positive integers"

    future =
      conn
      |> api_conn()
      |> post(
        "/api/v1/splits",
        Jason.encode!(
          split_body(security, %{"date" => Date.to_iso8601(Date.add(Date.utc_today(), 3))})
        )
      )
      |> json_response(422)

    assert [message] = future["errors"]["date"]
    assert message =~ "future"

    unheld = create_security!(name: "Api Unheld Co", ticker: "AUN")

    no_position =
      conn
      |> api_conn()
      |> post("/api/v1/splits", Jason.encode!(split_body(unheld)))
      |> json_response(422)

    assert [message] = no_position["errors"]["security_id"]
    assert message =~ "position"

    not_found =
      conn
      |> api_conn()
      |> post(
        "/api/v1/splits/preview",
        Jason.encode!(split_body(security, %{"security_id" => security.id + 1000}))
      )
      |> json_response(404)

    assert not_found["errors"]["detail"] == "not found"

    # Book once, then retry: the conflict names the existing event.
    assert {:ok, [existing | _]} =
             Splits.book_split(Actor.api_token_rw(), %{
               security_id: security.id,
               date: ~D[2026-02-02],
               ratio_numerator: 2,
               ratio_denominator: 1
             })

    conflict =
      conn
      |> api_conn()
      |> post("/api/v1/splits", Jason.encode!(split_body(security)))
      |> json_response(422)

    assert [message] = conflict["errors"]["date"]
    assert message =~ "already booked"
    assert message =~ "##{existing.id}"
    assert message =~ "2:1"
    assert message =~ "2026-02-02"

    # A same-day booking with a DIFFERENT ratio is a conflicting security-
    # level event (E17 review, finding 2): 422 naming the existing row.
    ratio_conflict =
      conn
      |> api_conn()
      |> post(
        "/api/v1/splits",
        Jason.encode!(split_body(security, %{"ratio_numerator" => 3, "ratio_denominator" => 1}))
      )
      |> json_response(422)

    assert [message] = ratio_conflict["errors"]["ratio"]
    assert message =~ "different ratio"
    assert message =~ "2:1"
  end

  # User story (#965, Sprint 20 γ closing act; ADR-0054 §4):
  # As an agent re-sending a split that is already booked,
  # I want the refusal's sentence to name the portfolio by its id,
  # so that a stored name, which may read like an instruction, never sits
  # inside the app's own words.
  #
  # Acceptance criteria:
  # - The 422 on date names the existing event's transaction and its
  #   portfolio as "for portfolio #<id>".
  # - The sentence carries no portfolio's stored name.
  test "a re-booked split's refusal names its portfolio by id, not by name", %{conn: conn} do
    %{a: world_a, b: world_b, security: security} = split_world()

    assert {:ok, [existing | _]} =
             Splits.book_split(Actor.api_token_rw(), %{
               security_id: security.id,
               date: ~D[2026-02-02],
               ratio_numerator: 2,
               ratio_denominator: 1
             })

    refused =
      conn
      |> api_conn()
      |> post("/api/v1/splits", Jason.encode!(split_body(security)))
      |> json_response(422)

    assert [message] = refused["errors"]["date"]
    assert message =~ "transaction ##{existing.id}"
    assert message =~ "for portfolio ##{existing.portfolio_id}"

    for name <- [world_a.portfolio.name, world_b.portfolio.name] do
      refute message =~ name
    end
  end

  # User story (E17 closing-act review, finding 4 — int4 bound):
  # As an API consumer sending an oversized split ratio,
  # I want values beyond the int4 column range answered with a 422
  # validation error on preview AND create,
  # so that no request can crash into a database exception (500).
  #
  # Acceptance criteria:
  # - ratio parts above 2_147_483_647 return 422 with the ratio error shape
  #   from both endpoints.
  test "split endpoints reject ratio parts beyond int4 with 422, not 500", %{conn: conn} do
    %{security: security} = split_world()

    for path <- ["/api/v1/splits/preview", "/api/v1/splits"] do
      response =
        conn
        |> api_conn()
        |> post(path, Jason.encode!(split_body(security, %{"ratio_numerator" => 3_000_000_000})))
        |> json_response(422)

      assert [message] = response["errors"]["ratio"]
      assert message =~ "positive integers"
    end
  end

  # User story (E25 S4, G12):
  # As an agent booking splits over the API,
  # I want a split that takes the security's splits past their bound
  # answered with a ratio error,
  # so that the refusal reads like every other ratio refusal, never a 500.
  #
  # Acceptance criteria:
  # - Preview and create answer 422 on ratio naming the bound, and create
  #   writes nothing.
  test "split endpoints answer a split past the cumulative bound with 422", %{conn: conn} do
    %{security: security} = split_world()

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: ~D[2026-01-10],
        ratio_numerator: 1_000_000_000,
        ratio_denominator: 1
      })

    for path <- ["/api/v1/splits/preview", "/api/v1/splits"] do
      response =
        conn
        |> api_conn()
        |> post(path, Jason.encode!(split_body(security, %{"ratio_numerator" => 10_000})))
        |> json_response(422)

      assert [message] = response["errors"]["ratio"]
      assert message =~ "10^12"
    end

    assert Ledger.list_transactions_for_security(security.id)
           |> Enum.count(&(&1.type == "split")) == 2
  end

  # User story (E17 closing-act review, finding 5 — divergence made explicit):
  # As an agent previewing a split nobody held at the effective date,
  # I want each row's bookable flag serialized and the
  # no_position_at_effective_date warning present,
  # so that I can tell from the preview alone that booking would fail.
  #
  # Acceptance criteria:
  # - Rows with quantity_before 0 serialize "bookable": false.
  # - The warning list contains "no_position_at_effective_date".
  test "preview serializes bookable rows and the no-position warning", %{conn: conn} do
    world = base_world(name: "Api Div", cash_name: "ADV Cash", depot_name: "ADV Depot")
    security = create_security!(name: "Api Div Co", ticker: "ADV")
    # Positioned only AFTER the effective date.
    buy!(world, security, quantity: "5", price: "50", date: ~D[2026-03-01])

    response =
      conn
      |> api_conn()
      |> post("/api/v1/splits/preview", Jason.encode!(split_body(security)))
      |> json_response(200)

    data = response["data"]
    assert "no_position_at_effective_date" in data["warnings"]
    assert [row] = data["portfolios"]
    assert row["bookable"] == false
    assert row["quantity_before"] == "0"
  end

  # User story (ADR-0028 §1, §5, #589):
  # As an API or MCP client,
  # I want a booked split among the transactions with its ratio as whole
  # numbers, and the transaction endpoints to refuse one of my own,
  # so that nothing of the ledger is lost on the read, and a split is only
  # booked through its flow, in every portfolio at once.
  #
  # Acceptance criteria:
  # - GET /api/v1/transactions answers type "split" with the ratio in its
  #   lowest terms as integers; the fields a split does not have are null.
  # - POST of a split, and a PATCH that turns a booking into one, answer 422 on
  #   type naming the split flow; nothing is written.
  test "GET /api/v1/transactions serves a split with its ratio", %{conn: conn} do
    %{a: world, security: security} = split_world()
    conn |> api_conn() |> post("/api/v1/splits", Jason.encode!(split_body(security)))

    assert %{"data" => rows} =
             conn
             |> api_conn()
             |> get("/api/v1/transactions?portfolio_id=#{world.portfolio.id}")
             |> json_response(200)

    assert [row] = Enum.filter(rows, &(&1["type"] == "split"))

    assert Map.take(row, ~w(date security_id split_ratio_numerator split_ratio_denominator)) ==
             %{
               "date" => "2026-02-02",
               "security_id" => security.id,
               "split_ratio_numerator" => 2,
               "split_ratio_denominator" => 1
             }

    for field <- ~w(quantity price gross_amount cash_account_id securities_account_id) do
      assert {field, Map.fetch!(row, field)} == {field, nil}
    end
  end

  test "the transaction endpoints refuse to store a split", %{conn: conn} do
    world = base_world(name: "Api Split Refused")
    security = create_security!(name: "Api Refused Co", ticker: "ARF")
    buy = buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-02])

    split = %{
      "portfolio_id" => world.portfolio.id,
      "security_id" => security.id,
      "type" => "split",
      "date" => "2026-03-01",
      "currency_code" => "EUR",
      "split_ratio_numerator" => 10,
      "split_ratio_denominator" => 5
    }

    requests = [
      {:post, "/api/v1/transactions", split},
      {:patch, "/api/v1/transactions/#{buy.id}", %{"type" => "split"}}
    ]

    for {method, path, attrs} <- requests do
      answer =
        conn
        |> api_conn()
        |> dispatch(@endpoint, method, path, Jason.encode!(%{"transaction" => attrs}))
        |> json_response(422)

      assert {method, answer["errors"]["type"]} ==
               {method,
                [
                  "split transactions are booked via the dedicated split flow, not the generic transaction endpoint"
                ]}
    end

    assert [%{type: "buy"}] = Ledger.list_transactions(portfolio_id: world.portfolio.id)
  end
end
