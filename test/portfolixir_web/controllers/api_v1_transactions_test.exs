defmodule PortfolixirWeb.ApiV1TransactionsTest do
  # The transactions over the API: the list's filters, a booking corrected and
  # deleted, a trade that settles in another currency, and the accounts a trade
  # may name or move to. The rules on the amounts are the ledger's
  # (test/portfolixir/ledger).
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      add_depot: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 0,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase,
    only: [api_data: 1, api_errors: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.MergeWorlds

  @path "/api/v1/transactions"

  defp post_transaction(attrs), do: api_request(:post, @path, %{"transaction" => attrs})

  defp patch_transaction(id, attrs),
    do: api_request(:patch, "#{@path}/#{id}", %{"transaction" => attrs})

  defp cash_balances(accounts) do
    balances = Map.new(api_data("/api/v1/cash_accounts"), &{&1["id"], &1["balance"]})
    Enum.map(accounts, &Map.fetch!(balances, &1.id))
  end

  # User story:
  # As an API/MCP client correcting a mis-imported booking,
  # I want to filter, patch and delete transactions,
  # so that I can fix the ledger instead of only appending to it.
  #
  # Acceptance criteria:
  # - A date and a security each narrow the list. A booking on the day `from`
  #   or `to` names is in it; a malformed date is named.
  # - A PATCH answers the changed booking, a DELETE nothing, and the booking is
  #   gone.
  test "filters, updates and deletes transactions" do
    world = base_world()
    security = create_security!()
    deposit = deposit!(world, "1000", ~D[2026-01-01])
    buy = buy!(world, security, quantity: "4", price: "10", date: ~D[2026-02-01])

    for {filter, listed} <- [
          {"from=2026-02-01", [buy.id]},
          {"to=2026-02-01", [buy.id, deposit.id]},
          {"to=2026-01-31", [deposit.id]},
          {"security_id=#{security.id}", [buy.id]}
        ] do
      assert {filter, Enum.map(api_data("#{@path}?#{filter}"), & &1["id"])} == {filter, listed}
    end

    assert api_errors("#{@path}?from=nope") == %{"from" => ["is invalid"]}

    assert %{"data" => %{"notes" => "opening balance"}} =
             deposit.id
             |> patch_transaction(%{"notes" => "opening balance"})
             |> json_response(200)

    assert Ledger.get_transaction(deposit.id).notes == "opening balance"

    assert :delete |> api_request("#{@path}/#{buy.id}") |> response(204) == ""
    assert Ledger.get_transaction(buy.id) == nil
  end

  # User story (#766):
  # As the operator whose agent writes bookings over the API,
  # I want an import hash in a booking's body refused,
  # so that no caller can stand in for the importer.
  #
  # Acceptance criteria:
  # - A POST and a PATCH that name one answer 422 on the field.
  test "an import hash in the body is refused" do
    world = base_world()
    booking = deposit!(world, "1000", ~D[2026-01-01])
    forged = %{"import_hash" => "sha256-forged"}

    deposit = %{
      "portfolio_id" => world.portfolio.id,
      "cash_account_id" => world.cash.id,
      "type" => "deposit",
      "date" => "2026-01-02",
      "currency_code" => "EUR",
      "gross_amount" => "10"
    }

    for answer <- [
          post_transaction(Map.merge(deposit, forged)),
          patch_transaction(booking.id, forged)
        ],
        do:
          assert(
            json_response(answer, 422) ==
              %{"errors" => %{"import_hash" => ["is set by the importer"]}}
          )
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
  # - A cash amount that is not the settlement plus the fees answers 422 with
  #   the amount it must be (#395), a rate with neither amount 422 asking for
  #   the cash (H35); neither is booked.
  test "creates a cross-currency buy with settlement FX fields" do
    world = base_world()
    dollar = create_security!(name: "US Equity", ticker: "USX", currency: "USD")

    attrs = %{
      "portfolio_id" => world.portfolio.id,
      "securities_account_id" => world.depot.id,
      "security_id" => dollar.id,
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

    assert %{
             "data" => %{
               "currency_code" => "USD",
               "security_amount" => "2000",
               "settlement_amount" => "1818.181818",
               "settlement_fx_rate" => "0.909091"
             }
           } = attrs |> post_transaction() |> json_response(201)

    unpaid_fee = Map.merge(attrs, %{"fees" => "4.90", "gross_amount" => "1818.18"})
    rate_only = Map.drop(attrs, ["security_amount", "settlement_amount", "gross_amount"])

    for {refused, reason} <- [
          {unpaid_fee,
           "must equal the settlement amount plus fees and taxes (1823.081818), within 0.01"},
          {rate_only, "is required for a cross-currency trade without a settlement amount"}
        ] do
      assert %{"errors" => %{"gross_amount" => [message]} = errors} =
               refused |> post_transaction() |> json_response(422)

      assert map_size(errors) == 1
      assert message =~ reason
    end

    assert cash_balances([world.cash]) == ["-1818.181818"]
  end

  # User story (E25 S4, G16):
  # As the operator's agent booking an amount with more decimals than the
  # ledger keeps,
  # I want what I am answered, what is stored and what the journal records to
  # be the one rounded number,
  # so that no two reads of a booking disagree.
  test "an amount past the ledger's scale is stored, answered and journaled alike" do
    world = base_world()

    booked =
      %{
        "portfolio_id" => world.portfolio.id,
        "securities_account_id" => world.depot.id,
        "security_id" => create_security!().id,
        "type" => "buy",
        "date" => "2026-01-02",
        "quantity" => "1.0000000000005",
        "price" => "10.1234565",
        "currency_code" => "EUR"
      }
      |> post_transaction()
      |> json_response(201)
      |> Map.fetch!("data")

    stored = Ledger.get_transaction(booked["id"])
    [entry] = Journal.list_entries(resource_type: "transaction")

    for {field, rounded} <- [quantity: "1.000000000001", price: "10.123457"] do
      name = to_string(field)
      assert booked[name] == rounded
      assert_decimal(Map.fetch!(stored, field), rounded, name)
      assert_decimal(Decimal.new(entry.after[name]), rounded, name)
    end
  end

  # User story (#1371; ADR-0053, amendment of 2026-11-02, the identity):
  # As an API client correcting an imported buy (and the LLM I connect over
  # MCP),
  # I want a PATCH of its price refused unless it states the cash too, and
  # every reading to follow the cash stated,
  # so that the cash balance, the holding's cost and the lot read one cost.
  #
  # Acceptance criteria (10 at 80.00, fees 5.00, taxes 1.00, cash 806.00):
  # - A price of 81.00 alone, or beside the cash the old figures gave, answers
  #   422 on gross_amount; the booking and the balance stay.
  # - Beside 816.00 it is stored. The balance reads -816, the holding's cost
  #   810 (quantity × price by its own rule, ADR-0033), the open lot carries
  #   the fees and the taxes, and a sale at 90 closes it on a basis of 816.
  test "a corrected buy states its cash, and every reading follows it" do
    world = base_world()
    security = create_security!()

    buy =
      MergeWorlds.import_row!(
        %{
          portfolio_id: world.portfolio.id,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-04-15],
          quantity: "10",
          price: "80.00",
          fees: "5.00",
          taxes: "1.00",
          currency_code: "EUR",
          gross_amount: "806.00"
        },
        "stated-cash"
      )

    assert cash_balances([world.cash]) == ["-806"]
    booked = Ledger.get_transaction(buy.id)

    for {attrs, message} <- [
          {%{"price" => "81.00"},
           "is required when quantity, price, fees, taxes or buy/sell change on a booking " <>
             "that stores its cash"},
          {%{"price" => "81.00", "gross_amount" => "806.00"},
           "does not match quantity × price, fees and taxes — expected 816.00"}
        ] do
      assert buy.id |> patch_transaction(attrs) |> json_response(422) ==
               %{"errors" => %{"gross_amount" => [message]}}
    end

    assert Ledger.get_transaction(buy.id) == booked
    assert cash_balances([world.cash]) == ["-806"]

    assert %{"data" => %{"price" => "81", "gross_amount" => "816"}} =
             buy.id
             |> patch_transaction(%{"price" => "81.00", "gross_amount" => "816.00"})
             |> json_response(200)

    assert cash_balances([world.cash]) == ["-816"]

    assert [%{"cost_basis" => "810"}] =
             api_data("/api/v1/portfolios/#{world.portfolio.id}/holdings")

    trades = fn -> api_data("/api/v1/securities/#{security.id}/trades") end

    assert [%{"buy_price" => "81", "buy_fees" => "5", "buy_taxes" => "1"}] =
             trades.()["open_lots"]

    sell!(world, security, quantity: "10", price: "90", date: ~D[2026-05-04])
    assert [%{"basis" => "816", "realized_pnl_abs" => "84"}] = trades.()["closed_trades"]
  end

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015, #1669):
  # As the operator whose agent corrects an imported trade of a dollar security
  # paid from my euro account over the API (and over MCP, whose
  # portfolixir.transactions.update sends this same PATCH),
  # I want the PATCH refused until it states the euros the account moved and the
  # dollars they bought beside the new figure,
  # so that the balance, the cost and the shares keep telling of one trade.
  #
  # Acceptance criteria (a buy of 10 at 181.818 EUR, 1,818.18 EUR = 2,000.00
  # USD):
  # - Quantity 5 alone answers 422 on each of the three amounts; the booking and
  #   the balance stay.
  # - Beside 909.09, 909.09 and 1,000.00 it is stored: the balance reads -909.09
  #   and the rate is the two amounts'.
  test "a trade booked in its account's currency states its settlement with its cash" do
    world = base_world()
    dollar = create_security!(name: "Legs Stated Inc.", ticker: "LSI", currency: "USD")

    buy =
      account_trade!(world, "buy", dollar, ~D[2026-04-15],
        quantity: "10",
        price: "181.818",
        gross_amount: "1818.18",
        settlement_amount: "1818.18",
        security_amount: "2000.00"
      )

    booked = Ledger.get_transaction(buy.id)
    settlement = "is required when quantity, price, fees, taxes, buy/sell or the cash change on "
    settlement = settlement <> "a booking that stores its settlement"

    assert buy.id |> patch_transaction(%{"quantity" => "5"}) |> json_response(422) == %{
             "errors" => %{
               "gross_amount" => [
                 "is required when quantity, price, fees, taxes or buy/sell change on a " <>
                   "booking that stores its cash"
               ],
               "settlement_amount" => [settlement],
               "security_amount" => [settlement]
             }
           }

    assert Ledger.get_transaction(buy.id) == booked
    assert cash_balances([world.cash]) == ["-1818.18"]

    halved = %{
      "quantity" => "5",
      "gross_amount" => "909.09",
      "settlement_amount" => "909.09",
      "security_amount" => "1000"
    }

    assert %{"data" => data} = buy.id |> patch_transaction(halved) |> json_response(200)
    halved = Map.put(halved, "settlement_fx_rate", "0.90909")
    assert Map.take(data, Map.keys(halved)) == halved
    assert cash_balances([world.cash]) == ["-909.09"]
  end

  # User story (ADR-0053, third amendment of 2026-12-24; ADR-0015; #1698,
  # #1699, #1700):
  # As the operator whose agent books and corrects a dollar security paid from
  # my euro account, priced in dollars (and over MCP, whose
  # portfolixir.transactions.create and .update send these requests),
  # I want each write refused that would part the amounts from quantity × price,
  # and the message to name the right one,
  # so that the holding's cost and the euros the account paid tell of one trade.
  #
  # Acceptance criteria (10 at 200.00 USD, 1,818.18 EUR = 2,000.00 USD):
  # - Quantity 5 alone answers 422 on each of the three amounts, and the booking
  #   and the balance stay. A new booking beside 1,000.00 USD answers 422 on it,
  #   naming 2,000.00, and stores nothing.
  # - Beside 909.09, 909.09 and 1,000.00 it is stored: the holding costs
  #   1,000.00 USD, the balance reads -909.09 and the rate is as it was.
  # - Stored with its cash and its rate alone, quantity 5 beside 1,000.00
  #   answers 422 naming 909.09 and the rate, with a settlement amount sent
  #   beside it too; 909.09 is stored.
  # - A delivery that stores the two amounts answers 422 on both to quantity 1
  #   alone; beside 181.82 EUR and 200.00 USD it is stored and the share costs
  #   200.00 USD.
  test "a trade and a delivery abroad state their amounts with their figures" do
    world = base_world()
    dollar = create_security!(name: "Priced Abroad Inc.", ticker: "PAI", currency: "USD")
    holdings = &api_data("/api/v1/portfolios/#{&1.portfolio.id}/holdings")
    cost = &hd(holdings.(&1))["cost_basis"]
    refused = &(&1 |> patch_transaction(&2) |> json_response(422) |> Map.fetch!("errors"))
    corrected = &(&1 |> patch_transaction(&2) |> json_response(200) |> Map.fetch!("data"))

    anew =
      "is required when quantity, price, currency or security amount change: the stored " <>
        "amount belongs to the old figures"

    fields = [quantity: "10", price: "200.00", settled: "1818.18", gross: "1818.18"]
    buy = cross_trade!(world, dollar, [date: ~D[2026-04-15]] ++ fields)
    booked = Ledger.get_transaction(buy.id)
    amounts = ~w(gross_amount settlement_amount security_amount)
    assert refused.(buy.id, %{"quantity" => "5"}) == Map.new(amounts, &{&1, [anew]})
    assert Ledger.get_transaction(buy.id) == booked

    contradicts = %{
      "portfolio_id" => world.portfolio.id,
      "securities_account_id" => world.depot.id,
      "security_id" => dollar.id,
      "type" => "buy",
      "date" => "2026-04-16",
      "currency_code" => "USD",
      "quantity" => "10",
      "price" => "200.00",
      "gross_amount" => "1818.18",
      "settlement_amount" => "1818.18",
      "security_amount" => "1000.00"
    }

    assert contradicts |> post_transaction() |> json_response(422) == %{
             "errors" => %{
               "security_amount" => ["does not match quantity × price — expected 2000.00"]
             }
           }

    assert {cash_balances([world.cash]), cost.(world)} == {["-1818.18"], "2000"}

    paid = %{"quantity" => "5", "gross_amount" => "909.09"}
    halved = Map.merge(paid, %{"settlement_amount" => "909.09", "security_amount" => "1000"})
    assert %{"settlement_fx_rate" => "0.90909"} = corrected.(buy.id, halved)
    assert {cash_balances([world.cash]), cost.(world)} == {["-909.09"], "1000"}
    assert {:ok, _deleted} = Ledger.delete_transaction(Actor.owner_ui(), buy)

    rated =
      contradicts
      |> Map.drop(["settlement_amount", "security_amount"])
      |> Map.put("settlement_fx_rate", "0.90909")
      |> post_transaction()
      |> json_response(201)
      |> get_in(["data", "id"])

    dollars = %{paid | "gross_amount" => "1000"}

    for stated <- [dollars, Map.put(dollars, "settlement_amount", "1000")] do
      assert refused.(rated, stated) == %{
               "gross_amount" => [
                 "does not match quantity × price at the rate 0.909090, fees and taxes — " <>
                   "expected 909.09; if the rate is rounded, state both settlement amounts"
               ]
             }
    end

    assert cash_balances([world.cash]) == ["-1818.18"]
    assert %{"gross_amount" => "909.09"} = corrected.(rated, paid)
    assert cash_balances([world.cash]) == ["-909.09"]

    second = base_world(name: "Delivered")
    fields = [quantity: "10", price: "181.818"]
    fields = fields ++ [settlement_amount: "1818.18", security_amount: "2000.00"]
    delivery = account_trade!(second, "inbound_delivery", dollar, ~D[2026-04-15], fields)

    assert refused.(delivery.id, %{"quantity" => "1"}) ==
             %{"settlement_amount" => [anew], "security_amount" => [anew]}

    assert cost.(second) == "2000"
    one = %{"quantity" => "1", "settlement_amount" => "181.82", "security_amount" => "200.00"}
    corrected.(delivery.id, one)
    assert cost.(second) == "200"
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

    test "refuses a value that is no id and books nothing",
         %{world: world, trade: trade} do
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
          answer = post_transaction(attrs)
          {type, value, answer.status, json_response(answer, answer.status)["errors"]}
        end

      assert answers ==
               for(
                 {type, value, _attrs} <- attempts,
                 do: {type, value, 422, %{"cash_account_id" => ["is invalid"]}}
               )

      assert length(Ledger.list_transactions_for_portfolio(world.portfolio.id)) == 2
      assert cash_balances([world.cash]) == ["400"]
    end

    test "books on the depot's account when none or that account is named",
         %{world: world, trade: trade} do
      named = [
        %{},
        %{"cash_account_id" => nil},
        %{"cash_account_id" => ""},
        %{"cash_account_id" => world.cash.id},
        %{"cash_account_id" => to_string(world.cash.id)}
      ]

      for type <- ["buy", "sell"], cash <- named do
        assert %{"data" => booked} =
                 post_transaction(trade |> Map.put("type", type) |> Map.merge(cash))
                 |> json_response(201)

        assert {type, cash, booked["cash_account_id"]} == {type, cash, world.cash.id}
      end

      assert cash_balances([world.cash]) == ["400"]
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
         %{world: world, trade: trade} do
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
        post_transaction(attrs) |> json_response(422) |> Map.fetch!("errors")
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

    test "moves a buy and a sell to that depot's cash account",
         %{world: world, two: two, security: security, buy: buy} do
      sell = sell!(world, security, quantity: "1", price: "30", date: ~D[2026-01-06])
      assert cash_balances([world.cash, two.cash]) == ["430", "500"]

      for tx <- [buy, sell] do
        assert %{"data" => moved} =
                 patch_transaction(tx.id, %{"securities_account_id" => two.depot.id})
                 |> json_response(200)

        assert moved["securities_account_id"] == two.depot.id
        assert moved["cash_account_id"] == two.cash.id
      end

      assert cash_balances([world.cash, two.cash]) == ["500", "430"]
    end

    test "refuses another account than the depot's and another portfolio's depot alone",
         %{world: world, two: two, buy: buy} do
      other = base_world(name: "Move 3", cash_name: "Move Cash 3", depot_name: "Move Depot 3")

      assert %{"errors" => %{"cash_account_id" => ["must match the selected depot"]}} =
               patch_transaction(buy.id, %{
                 "securities_account_id" => two.depot.id,
                 "cash_account_id" => world.cash.id
               })
               |> json_response(422)

      assert %{
               "errors" =>
                 %{"securities_account_id" => ["must belong to the selected portfolio"]} = errors
             } =
               patch_transaction(buy.id, %{"securities_account_id" => other.depot.id})
               |> json_response(422)

      assert Map.keys(errors) == ["securities_account_id"]

      stored = Ledger.get_transaction(buy.id)
      assert stored.securities_account_id == world.depot.id
      assert stored.cash_account_id == world.cash.id
      assert cash_balances([world.cash, two.cash, other.cash]) == ["400", "500", "0"]

      assert %{"data" => moved} =
               patch_transaction(buy.id, %{
                 "portfolio_id" => other.portfolio.id,
                 "securities_account_id" => other.depot.id
               })
               |> json_response(200)

      assert moved["portfolio_id"] == other.portfolio.id
      assert moved["cash_account_id"] == other.cash.id
      assert cash_balances([world.cash, two.cash, other.cash]) == ["500", "500", "-100"]
    end

    test "refuses a cash account that is no id as that alone, a new depot beside it or not",
         %{two: two, buy: buy} do
      stored = Ledger.get_transaction(buy.id)

      for {value, error} <- [{"Tagesgeld", "is invalid"}, {"  ", "can't be blank"}],
          move <- [%{"securities_account_id" => two.depot.id}, %{}] do
        assert patch_transaction(buy.id, Map.put(move, "cash_account_id", value))
               |> json_response(422) == %{"errors" => %{"cash_account_id" => [error]}}
      end

      assert Ledger.get_transaction(buy.id) == stored
    end

    test "keeps the account of a trade paired with another one while its depot stays",
         %{world: world, two: two, buy: buy} do
      # The pairing an import may store: the first depot, the second account.
      assert patch_transaction(buy.id, %{"cash_account_id" => two.cash.id})
             |> json_response(200)

      for attrs <- [
            %{"notes" => "paid from the second account"},
            %{"securities_account_id" => world.depot.id, "notes" => "the depot sent back"}
          ] do
        assert %{"data" => kept} =
                 patch_transaction(buy.id, attrs) |> json_response(200)

        assert kept["notes"] == attrs["notes"]
        assert kept["securities_account_id"] == world.depot.id
        assert kept["cash_account_id"] == two.cash.id
      end

      assert cash_balances([world.cash, two.cash]) == ["500", "400"]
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

    defp refused_fields(id, attrs) do
      %{"errors" => errors} = patch_transaction(id, attrs) |> json_response(422)
      assert errors |> Map.values() |> Enum.uniq() == [[@restate]]
      errors |> Map.keys() |> Enum.sort()
    end

    test "names each amount to state and stores nothing",
         %{world: world, usd: usd, eur: eur, gbp: gbp, trade: trade} do
      stored = Ledger.get_transaction(trade.id)
      amounts = ["fees", "gross_amount", "settlement_amount", "settlement_fx_rate"]

      for move <- [
            %{"securities_account_id" => gbp.depot.id},
            %{"cash_account_id" => gbp.cash.id}
          ] do
        assert refused_fields(trade.id, move) == amounts

        assert refused_fields(trade.id, Map.put(move, "gross_amount", "640")) ==
                 amounts -- ["gross_amount"]
      end

      all_but_fees = %{
        "securities_account_id" => gbp.depot.id,
        "security_amount" => "810",
        "settlement_amount" => "640",
        "gross_amount" => "645"
      }

      assert refused_fields(trade.id, all_but_fees) == ["fees"]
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
               patch_transaction(imported.id, move) |> json_response(422)

      assert map_size(errors) == 1
      move = Map.put(move, "currency_code", "GBP")

      assert refused_fields(imported.id, move) ==
               ["gross_amount", "price", "settlement_amount", "settlement_fx_rate"]

      plain = booked_in_eur.(eur, %{})
      move = %{"securities_account_id" => gbp.depot.id, "settlement_fx_rate" => "0.85"}
      assert refused_fields(plain.id, move) == ["gross_amount"]

      assert cash_balances([world.cash, gbp.cash]) == ["-2255", "0"]
    end

    test "books the amounts it states, and none is owed within one currency",
         %{world: world, gbp: gbp, trade: trade} do
      euro = add_depot(world.portfolio, cash_name: "FXM EUR 2", depot_name: "FXM EUR Depot 2")

      assert %{"data" => %{"gross_amount" => "755", "settlement_amount" => "750"}} =
               patch_transaction(trade.id, %{"securities_account_id" => euro.depot.id})
               |> json_response(200)

      assert cash_balances([world.cash, euro.cash, gbp.cash]) == ["0", "-755", "0"]

      assert %{"data" => moved} =
               patch_transaction(trade.id, %{
                 "securities_account_id" => gbp.depot.id,
                 "security_amount" => "810",
                 "settlement_amount" => "640",
                 "fees" => "5",
                 "gross_amount" => "645"
               })
               |> json_response(200)

      assert moved["cash_account_id"] == gbp.cash.id
      assert moved["settlement_fx_rate"] == "0.790123"
      assert cash_balances([world.cash, euro.cash, gbp.cash]) == ["0", "0", "-645"]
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
         %{world: world, two: two, dividend: dividend, delivery: delivery} do
      figures = %{"quantity" => "10", "price" => "81.00"}

      for {type, balances} <- [{"buy", ["-810", "0"]}, {"sell", ["0", "0"]}] do
        assert %{"data" => trade} =
                 patch_transaction(dividend.().id, Map.put(figures, "type", type))
                 |> json_response(200)

        assert trade["securities_account_id"] == world.depot.id
        assert trade["cash_account_id"] == world.cash.id
        assert cash_balances([world.cash, two.cash]) == balances
      end

      for {attrs, balance} <- [
            {%{"type" => "buy"}, "-800"},
            {%{"type" => "sell", "cash_account_id" => nil}, "0"}
          ] do
        assert %{"data" => trade} =
                 patch_transaction(delivery.().id, attrs) |> json_response(200)

        assert trade["cash_account_id"] == world.cash.id
        assert cash_balances([world.cash, two.cash]) == [balance, "0"]
      end
    end

    test "refuses another account than its depot's",
         %{two: two, dividend: dividend, delivery: delivery} do
      for {row, attrs} <- [
            {dividend.(), %{"type" => "buy", "quantity" => "10", "price" => "81.00"}},
            {delivery.(), %{"type" => "sell"}}
          ] do
        stored = Ledger.get_transaction(row.id)

        assert %{"errors" => %{"cash_account_id" => ["must match the selected depot"]} = errors} =
                 patch_transaction(row.id, Map.put(attrs, "cash_account_id", two.cash.id))
                 |> json_response(422)

        assert Map.keys(errors) == ["cash_account_id"]
        assert Ledger.get_transaction(row.id) == stored
      end
    end
  end
end
