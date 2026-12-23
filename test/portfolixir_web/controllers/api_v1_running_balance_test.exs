defmodule PortfolixirWeb.ApiV1RunningBalanceTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0, book_cash!: 4, cash!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  # User story (#414):
  # As the LLM agent reconciling one account,
  # I want each transaction row to carry the balance that account stood at
  # after it,
  # so that I can follow the money the same way the Transactions page does,
  # instead of re-deriving a fold the app already performs.
  #
  # Acceptance criteria:
  # - `running_balance_for=<cash account id>` gives every row its
  #   `running_balance`, a decimal string, and names the account. A row that
  #   does not move it carries null, never the previous figure again.
  # - The balance covers the account's whole history: a read narrowed by date
  #   does not restate the opening balance as zero.
  # - Without the parameter neither the rows nor the envelope name one.
  test "each row carries the balance the account stood at after it" do
    world = base_world()
    account = to_string(world.cash.id)
    other = %{world | cash: cash!(world.portfolio, "Other Cash")}
    deposit = book_cash!(world, "deposit", "1000", ~D[2026-01-01])
    fee = book_cash!(world, "fee", "10", ~D[2026-02-01])
    theirs = book_cash!(other, "deposit", "500", ~D[2026-03-01])

    for {query, balances} <- [
          {"?running_balance_for=#{account}",
           %{deposit.id => "1000", fee.id => "990", theirs.id => nil}},
          {"?running_balance_for=#{account}&from=2026-02-01",
           %{fee.id => "990", theirs.id => nil}}
        ] do
      answer = read(query, 200)
      assert Map.new(answer["data"], &{&1["id"], &1["running_balance"]}) == balances, query
      assert answer["running_balance_basis"]["cash_account_id"] == world.cash.id, query
    end

    plain = read("", 200)
    assert length(plain["data"]) == 3
    refute Enum.any?(plain["data"], &Map.has_key?(&1, "running_balance"))
    refute Map.has_key?(plain, "running_balance_basis")
  end

  # User story (#414):
  # As the LLM agent naming the account,
  # I want a value that names none refused on the parameter,
  # so that a mistyped account never reads as one no booking moved.
  test "an account that is none is refused on the parameter" do
    for account <- ["abc", "9999999"] do
      assert read("?running_balance_for=#{account}", 422) ==
               %{"errors" => %{"running_balance_for" => ["is invalid"]}},
             account
    end
  end

  defp read(query, status),
    do: api_conn() |> get("/api/v1/transactions" <> query) |> json_response(status)
end
