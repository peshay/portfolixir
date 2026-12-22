defmodule PortfolixirWeb.ApiV1RunningBalanceTest do
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures, only: [base_world: 1, book_cash!: 4, cash!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 1]

  defp get_json(conn, path) do
    conn |> api_conn() |> get(path)
  end

  defp world do
    w = base_world(name: "Bal", cash_name: "Cash", depot_name: "Depot")

    Map.put(w, :other, cash!(w.portfolio, "Other Cash"))
  end

  defp rows(response), do: response |> Map.fetch!("data")

  defp row_for(response, id),
    do: response |> rows() |> Enum.find(&(&1["id"] == id))

  # User story (#414 parity gap, found by the Sprint 7 closing act):
  # As the LLM agent reconciling one account,
  # I want each transaction row to carry the balance that account stood at
  # after it,
  # so that I can follow the money the same way the Transactions page does,
  # instead of re-deriving a fold the app already performs.
  #
  # Acceptance criteria:
  # - `?running_balance_for=<cash_account_id>` attaches `running_balance` to
  #   every row, as a Decimal STRING (AR-11).
  # - A row that does not move that account carries `null`, never a repeat of
  #   the previous figure.
  # - The fold covers the account's WHOLE history, so a narrowed read does not
  #   restate the opening balance as zero.
  # - The response states which account the balances belong to.
  # - An unknown or non-numeric account is a field-specific 422.
  test "each row carries the balance the account stood at after it", %{conn: conn} do
    w = world()

    deposit =
      book_cash!(w, "deposit", "1000", ~D[2026-01-01])

    fee =
      book_cash!(w, "fee", "10", ~D[2026-02-01])

    theirs =
      book_cash!(%{w | cash: w.other}, "deposit", "500", ~D[2026-03-01])

    response =
      get_json(conn, "/api/v1/transactions?running_balance_for=#{w.cash.id}")
      |> json_response(200)

    assert row_for(response, deposit.id)["running_balance"] == "1000"
    assert row_for(response, fee.id)["running_balance"] == "990"

    # Not this account's row: absent rather than repeating 990, which would
    # read as "nothing happened here".
    assert row_for(response, theirs.id)["running_balance"] == nil

    # The payload says whose balances these are.
    assert response["running_balance_basis"]["cash_account_id"] == w.cash.id
  end

  test "the fold covers the whole history even when the read is narrowed", %{conn: conn} do
    w = world()

    book_cash!(w, "deposit", "1000", ~D[2026-01-01])

    fee =
      book_cash!(w, "fee", "10", ~D[2026-02-01])

    # Narrowed by date to the fee alone: its balance must still be 990, not
    # -10. `from` is a filter the listing actually supports, which is the point
    # -- the fold must survive the caller's own narrowing.
    response =
      get_json(conn, "/api/v1/transactions?running_balance_for=#{w.cash.id}&from=2026-02-01")
      |> json_response(200)

    assert [row] = rows(response)
    assert row["id"] == fee.id
    assert row["running_balance"] == "990"
  end

  test "an unknown or non-numeric account is a field-specific 422", %{conn: conn} do
    world()

    assert get_json(conn, "/api/v1/transactions?running_balance_for=abc") |> json_response(422) ==
             %{"errors" => %{"running_balance_for" => ["is invalid"]}}

    assert get_json(conn, "/api/v1/transactions?running_balance_for=9999999")
           |> json_response(422) ==
             %{"errors" => %{"running_balance_for" => ["is invalid"]}}
  end

  test "without the parameter the rows are unchanged", %{conn: conn} do
    w = world()

    book_cash!(w, "deposit", "1000", ~D[2026-01-01])

    response = get_json(conn, "/api/v1/transactions") |> json_response(200)

    refute Map.has_key?(hd(rows(response)), "running_balance")
    refute Map.has_key?(response, "running_balance_basis")
  end
end
