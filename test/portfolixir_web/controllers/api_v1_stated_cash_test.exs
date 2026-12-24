defmodule PortfolixirWeb.ApiV1StatedCashTest do
  # ADR-0053, amendment of 2026-11-02 (#1371) and second one of 2026-12-24
  # (#1669): the identity the building batch pins, at the JSON API. Risk tier
  # (how a stored booking is corrected, ADR-0036): every figure is an exact
  # Decimal string.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.TradeMatcher
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @required "is required when quantity, price, fees, taxes or buy/sell change on a booking that stores its cash"

  @settlement "is required when quantity, price, fees, taxes, buy/sell or the cash change on a booking that stores its settlement"

  # Every field a booking stores that a refused PATCH could move.
  @figures [
    :type,
    :date,
    :currency_code,
    :quantity,
    :price,
    :fees,
    :taxes,
    :gross_amount,
    :security_amount,
    :settlement_amount,
    :settlement_fx_rate,
    :notes
  ]

  defp api(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  # Synthetic figures only (#1371's example): an imported buy, 10 at 80.00,
  # fees 5.00, taxes 1.00, its cash 806.00 as the file stated it.
  defp imported_buy!(world, security, currency) do
    {:ok, buy} =
      Ledger.create_transaction(
        Actor.owner_ui(),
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
          currency_code: currency,
          gross_amount: "806.00"
        },
        import_hash: String.duplicate("c", 64)
      )

    buy
  end

  defp patch_tx(conn, id, attrs),
    do: conn |> api() |> patch("/api/v1/transactions/#{id}", %{"transaction" => attrs})

  defp figures(id), do: Transaction |> Repo.get!(id) |> Map.take(@figures)

  defp cash_balance(conn, cash_id) do
    conn
    |> api()
    |> get("/api/v1/cash_accounts")
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.find(&(&1["id"] == cash_id))
    |> Map.fetch!("balance")
  end

  defp holding(conn, portfolio_id, security_id) do
    conn
    |> api()
    |> get("/api/v1/portfolios/#{portfolio_id}/holdings")
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.find(&(&1["security_id"] == security_id))
  end

  defp trades(conn, security_id) do
    conn
    |> api()
    |> get("/api/v1/securities/#{security_id}/trades")
    |> json_response(200)
    |> Map.fetch!("data")
  end

  # User story (#1371):
  # As an API client correcting an imported buy (and the LLM I connect over
  # MCP),
  # I want a PATCH of its price to be refused unless it states the cash too,
  # and the stated cash checked to the cent,
  # so that the cash balance, the holding's cost and the lot read one cost.
  #
  # Acceptance criteria (ADR-0053, amendment of 2026-11-02, the identity):
  # - price 81.00 alone: 422 naming gross_amount, the row unchanged.
  # - price 81.00 with gross_amount "816.00": stored; the cash balance reads
  #   -816.00, the open lot 816.00 (10 × 81.00 + 5.00 + 1.00) and the closed
  #   trade's basis after a sale 816.00; the holding's cost basis, quantity ×
  #   price by its own rule, reads 810.00.
  # - price 81.00 with gross_amount "806.00": refused by §2's check, the
  #   message naming 816.00.
  test "the identity: 806.00 before, 816.00 after a stated edit, on every reading",
       %{conn: conn} do
    world = base_world(name: "Identity", cash_name: "ID Cash", depot_name: "ID Depot")
    security = create_security!(name: "Identity Co", ticker: "IDC", currency: "EUR")
    buy = imported_buy!(world, security, "EUR")
    stored = figures(buy.id)

    assert cash_balance(conn, world.cash.id) == "-806"

    # price 81.00 alone: refused, nothing moves.
    assert %{"errors" => %{"gross_amount" => [@required]}} =
             conn |> patch_tx(buy.id, %{"price" => "81.00"}) |> json_response(422)

    assert figures(buy.id) == stored

    # with the cash the old figures gave: refused by §2's check.
    assert %{"errors" => %{"gross_amount" => [mismatch]}} =
             conn
             |> patch_tx(buy.id, %{"price" => "81.00", "gross_amount" => "806.00"})
             |> json_response(422)

    assert mismatch == "does not match quantity × price, fees and taxes — expected 816.00"
    assert figures(buy.id) == stored

    # with the cash the new figures give: stored.
    data =
      conn
      |> patch_tx(buy.id, %{"price" => "81.00", "gross_amount" => "816.00"})
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["price"] == "81"
    assert data["gross_amount"] == "816"

    # The cash projection.
    assert cash_balance(conn, world.cash.id) == "-816"

    # The holding's cost basis is quantity × price by its own rule (ADR-0033,
    # fees and taxes outside it), so it reads the corrected price: 810.
    assert holding(conn, world.portfolio.id, security.id)["cost_basis"] == "810"

    # The open lot (TradeMatcher): 10 × 81.00 + 5.00 + 1.00.
    assert [lot] = trades(conn, security.id)["open_lots"]
    assert lot["buy_price"] == "81"
    assert {lot["buy_fees"], lot["buy_taxes"]} == {"5", "1"}

    assert [open] = Ledger.list_trades_for_security(security.id).open_lots
    assert Decimal.equal?(TradeMatcher.lot_cost(open), Decimal.new("816.00"))

    # The closed trade (realized): its basis is the same 816.00.
    sell!(world, security, quantity: "10", price: "90", date: ~D[2026-05-04])
    assert [closed] = trades(conn, security.id)["closed_trades"]
    assert closed["basis"] == "816"
    assert closed["realized_pnl_abs"] == "84"
  end

  # Acceptance criteria (the amendment's point 1, "on every write"; the
  # sprint PR's closing act):
  # - After the correction to 81.00 / 816.00, a PATCH of gross_amount alone
  #   is checked against the stored figures: "806.00" and "5000.00" are
  #   refused naming 816.00 and nothing moves; "816.01" is stored.
  test "a cash-only PATCH is checked against the stored figures", %{conn: conn} do
    world = base_world(name: "Cash Only", cash_name: "CO Cash", depot_name: "CO Depot")
    security = create_security!(name: "Cash Only Co", ticker: "COC", currency: "EUR")
    buy = imported_buy!(world, security, "EUR")

    assert conn
           |> patch_tx(buy.id, %{"price" => "81.00", "gross_amount" => "816.00"})
           |> json_response(200)

    corrected = figures(buy.id)

    for cash <- ["806.00", "5000.00"] do
      assert %{"errors" => %{"gross_amount" => [mismatch]}} =
               conn |> patch_tx(buy.id, %{"gross_amount" => cash}) |> json_response(422)

      assert mismatch == "does not match quantity × price, fees and taxes — expected 816.00"
    end

    assert figures(buy.id) == corrected

    assert %{"data" => %{"gross_amount" => "816.01"}} =
             conn |> patch_tx(buy.id, %{"gross_amount" => "816.01"}) |> json_response(200)
  end

  # Acceptance criteria (the amendment keeps the broker's cash, "never
  # re-derived on the operator's behalf"; the sprint PR's closing act):
  # - A PATCH of gross_amount null, or "", with no figure changed is refused
  #   with 422 "can't be blank" on gross_amount; the row and the cash
  #   balance (-806) are unchanged.
  test "a PATCH cannot clear a stored-cash trade's cash", %{conn: conn} do
    world = base_world(name: "Cleared", cash_name: "CL Cash", depot_name: "CL Depot")
    security = create_security!(name: "Cleared Co", ticker: "CLC", currency: "EUR")
    buy = imported_buy!(world, security, "EUR")
    stored = figures(buy.id)

    for cleared <- [nil, ""] do
      assert %{"errors" => %{"gross_amount" => ["can't be blank"]}} =
               conn |> patch_tx(buy.id, %{"gross_amount" => cleared}) |> json_response(422)
    end

    assert figures(buy.id) == stored
    assert cash_balance(conn, world.cash.id) == "-806"
  end

  # Acceptance criteria (a sell, whose cash is net of fees and taxes):
  # - price 91.00 alone is refused; with gross_amount "358.50" (4 × 91.00 −
  #   3.00 − 2.50) it is stored and the cash balance credits 358.50.
  test "a sell's edit states its net cash", %{conn: conn} do
    world = base_world(name: "Sell Side", cash_name: "SS Cash", depot_name: "SS Depot")
    security = create_security!(name: "Sell Side Co", ticker: "SSC", currency: "EUR")
    _buy = imported_buy!(world, security, "EUR")

    {:ok, sell} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "sell",
        date: ~D[2026-05-04],
        quantity: "4",
        price: "90.00",
        fees: "3.00",
        taxes: "2.50",
        currency_code: "EUR",
        gross_amount: "354.50"
      })

    assert %{"errors" => %{"gross_amount" => [@required]}} =
             conn |> patch_tx(sell.id, %{"price" => "91.00"}) |> json_response(422)

    assert %{"errors" => %{"gross_amount" => [_mismatch]}} =
             conn
             |> patch_tx(sell.id, %{"price" => "91.00", "gross_amount" => "354.50"})
             |> json_response(422)

    conn
    |> patch_tx(sell.id, %{"price" => "91.00", "gross_amount" => "358.50"})
    |> json_response(200)

    # -806.00 for the buy, +358.50 for the sale.
    assert cash_balance(conn, world.cash.id) == "-447.5"
  end

  # User story (#1493; the security review of 2026-11-11, N-05):
  # As the operator whose agent corrects an imported buy over the API (and
  # over MCP, whose portfolixir.transactions.update sends this same PATCH),
  # I want a settlement amount sent beside the cash of a trade booked in one
  # currency to be no way past the stated-cash rule,
  # so that the cash balance and the lot read one cost whichever path wrote
  # the edit, as the booking drawer already holds them.
  #
  # Acceptance criteria (Sprint 35 L1):
  # - On the imported buy (10 at 80.00 EUR, fees 5.00, taxes 1.00, cash
  #   806.00; security, cash account and booking in EUR), a PATCH of price
  #   81.00 with gross_amount "806.00" and settlement_amount "800.00" is
  #   refused with 422 on gross_amount naming 816.00, the drawer's error,
  #   and nothing moves.
  # - A cash-only PATCH of gross_amount "706.00" with settlement_amount
  #   "700.00" is refused naming 806.00, and nothing moves.
  # - The stated cash the figures give, with or without a settlement amount
  #   that agrees with it, is stored.
  test "a settlement amount is no way past the rule on a trade booked in one currency",
       %{conn: conn} do
    world = base_world(name: "One Currency", cash_name: "OC Cash", depot_name: "OC Depot")
    security = create_security!(name: "One Currency Co", ticker: "OCC", currency: "EUR")
    buy = imported_buy!(world, security, "EUR")
    stored = figures(buy.id)

    assert %{"errors" => %{"gross_amount" => [priced]}} =
             conn
             |> patch_tx(buy.id, %{
               "price" => "81.00",
               "gross_amount" => "806.00",
               "settlement_amount" => "800.00"
             })
             |> json_response(422)

    assert priced == "does not match quantity × price, fees and taxes — expected 816.00"
    assert figures(buy.id) == stored

    assert %{"errors" => %{"gross_amount" => [cash_only]}} =
             conn
             |> patch_tx(buy.id, %{"gross_amount" => "706.00", "settlement_amount" => "700.00"})
             |> json_response(422)

    assert cash_only == "does not match quantity × price, fees and taxes — expected 806.00"
    assert figures(buy.id) == stored
    assert cash_balance(conn, world.cash.id) == "-806"

    assert %{"data" => %{"gross_amount" => "816", "settlement_amount" => "810"}} =
             conn
             |> patch_tx(buy.id, %{
               "price" => "81.00",
               "gross_amount" => "816.00",
               "settlement_amount" => "810.00"
             })
             |> json_response(200)

    assert cash_balance(conn, world.cash.id) == "-816"
  end

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015, #1669):
  # As the operator whose agent corrects an imported trade of a dollar
  # security paid from my euro account over the API (and over MCP, whose
  # portfolixir.transactions.update sends this same PATCH),
  # I want the PATCH refused until it states the euros the account moved and
  # the dollars they bought beside the new figure,
  # so that the balance, the cost and the shares keep telling of one trade.
  #
  # Acceptance criteria:
  # - A buy of 10 at 181.818 EUR, cash and settlement 1818.18 EUR, 2000.00
  #   USD: quantity 5 alone answers 422 on each of the three amounts, and the
  #   row and the balance stay. With 909.09, 909.09 and 1000.00 stated it is
  #   stored; the balance reads -909.09 and the rate is the two amounts'.
  # - A sale's price alone is refused the same way.
  # - A trade priced in its security's currency stays the settlement
  #   guard's: its price alone is stored.
  # - A security in pounds alone answers 422 on the security amount, naming
  #   both currencies; with 750.00 stated the rate is the two amounts'.
  test "a trade booked in its account's currency states its settlement with its cash",
       %{conn: conn} do
    world = base_world(name: "Legs Stated", cash_name: "LS Cash", depot_name: "LS Depot")
    usd = create_security!(name: "Legs Stated Inc.", ticker: "LSI", currency: "USD")

    abroad = fn type, fields ->
      book!(
        world,
        usd,
        Map.merge(
          %{
            type: type,
            quantity: "10",
            price: "181.818",
            gross_amount: "1818.18",
            settlement_amount: "1818.18",
            security_amount: "2000.00"
          },
          fields
        )
      )
    end

    each_amount = %{
      "gross_amount" => [@required],
      "settlement_amount" => [@settlement],
      "security_amount" => [@settlement]
    }

    buy = abroad.("buy", %{})
    stored = figures(buy.id)

    assert %{"errors" => ^each_amount} =
             conn |> patch_tx(buy.id, %{"quantity" => "5"}) |> json_response(422)

    assert figures(buy.id) == stored
    assert cash_balance(conn, world.cash.id) == "-1818.18"

    halved = %{
      "quantity" => "5",
      "gross_amount" => "909.09",
      "settlement_amount" => "909.09",
      "security_amount" => "1000.00"
    }

    assert %{"data" => data} = conn |> patch_tx(buy.id, halved) |> json_response(200)

    assert Map.take(data, ["settlement_fx_rate" | Map.keys(halved)]) ==
             %{halved | "security_amount" => "1000"} |> Map.put("settlement_fx_rate", "0.90909")

    assert cash_balance(conn, world.cash.id) == "-909.09"

    sale =
      abroad.("sell", %{
        quantity: "2",
        gross_amount: "363.64",
        settlement_amount: "363.64",
        security_amount: "400"
      })

    stored = figures(sale.id)

    assert %{"errors" => ^each_amount} =
             conn |> patch_tx(sale.id, %{"price" => "190.00"}) |> json_response(422)

    assert figures(sale.id) == stored

    in_dollars = abroad.("buy", %{currency_code: "USD", price: "200.00"})

    assert %{"data" => %{"price" => "210", "gross_amount" => "1818.18"}} =
             conn |> patch_tx(in_dollars.id, %{"price" => "210.00"}) |> json_response(200)

    pound = create_security!(name: "Legs Stated plc", ticker: "LSP", currency: "GBP")
    to_pounds = %{"security_id" => pound.id}

    assert conn |> patch_tx(buy.id, to_pounds) |> json_response(422) |> Map.fetch!("errors") ==
             %{"security_amount" => ["is stored in USD: state it in GBP"]}

    assert %{"data" => %{"security_amount" => "750", "settlement_fx_rate" => "1.21212"}} =
             conn
             |> patch_tx(buy.id, Map.put(to_pounds, "security_amount", "750.00"))
             |> json_response(200)
  end

  # Acceptance criteria (the plan's carry-forward, D-7: a money identity is
  # checked at a moving rate too; ADR-0015, amendment of 2026-11-01, point 2):
  # - A legless cross-currency buy (an NZD security, stored in EUR from a EUR
  #   account, no legs) follows the rule in its stored currency: the derived
  #   cash is 816.00 EUR whatever the EUR/NZD rate on its day or today, and a
  #   cash converted at either rate is refused.
  # - With the rate moving between the buy's day and today, the stored cash
  #   and the cash balance read 816.00 EUR, and the row stays legless and in
  #   EUR.
  test "a legless cross-currency row follows the rule in its stored currency at a moving rate",
       %{conn: conn} do
    world = base_world(name: "Moving Rate", cash_name: "MR EUR Cash", depot_name: "MR Depot")
    nzd = create_security!(name: "Moving Rate Inc.", ticker: "MRI", currency: "NZD")
    buy = imported_buy!(world, nzd, "EUR")

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "NZD",
          date: ~D[2026-04-15],
          rate: "1.25",
          source: "manual"
        },
        %{
          base_currency: "EUR",
          quote_currency: "NZD",
          date: ~D[2026-05-15],
          rate: "1.10",
          source: "manual"
        }
      ])

    assert %{"errors" => %{"gross_amount" => [@required]}} =
             conn |> patch_tx(buy.id, %{"price" => "81.00"}) |> json_response(422)

    # 816.00 EUR at either rate: 1020.00 and 897.60 are refused.
    for converted <- ["1020.00", "897.60"] do
      assert %{"errors" => %{"gross_amount" => [mismatch]}} =
               conn
               |> patch_tx(buy.id, %{"price" => "81.00", "gross_amount" => converted})
               |> json_response(422)

      assert mismatch == "does not match quantity × price, fees and taxes — expected 816.00"
    end

    conn
    |> patch_tx(buy.id, %{"price" => "81.00", "gross_amount" => "816.00"})
    |> json_response(200)

    corrected = Repo.get!(Transaction, buy.id)
    assert corrected.currency_code == "EUR"
    assert Decimal.equal?(corrected.gross_amount, Decimal.new("816.00"))
    assert {corrected.settlement_amount, corrected.security_amount} == {nil, nil}
    assert is_nil(corrected.settlement_fx_rate)

    assert cash_balance(conn, world.cash.id) == "-816"
  end

  # --- S35 closing act begin ---
  # The cross-currency row with its legs, booked in EUR from a EUR account
  # in a USD security (synthetic figures: 10 at `price`, fees 5.00, taxes
  # 1.00, cash 806.00, settlement 800.00).
  defp cross_buy!(world, security, currency, price, security_amount) do
    {:ok, buy} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-04-15],
        quantity: "10",
        price: price,
        fees: "5.00",
        taxes: "1.00",
        currency_code: currency,
        gross_amount: "806.00",
        settlement_amount: "800.00",
        security_amount: security_amount
      })

    buy
  end

  # User story (the L-lane lens of Sprint 35's closing act):
  # As the operator whose agent corrects a cross-currency buy over the API
  # (and over MCP, whose portfolixir.transactions.update sends this PATCH),
  # I want an update that turns the row into one booked in one currency to
  # fall under the stated-cash rule in the same request,
  # so that no PATCH stores a one-currency trade whose cash misses its
  # figures by moving it out of the settlement guard's scope and past the
  # rule at once.
  #
  # Acceptance criteria:
  # - The buy of 10 at 80.00, cash 806.00 and settlement 800.00, booked in EUR
  #   from a EUR account in a USD security: a PATCH of the EUR security with
  #   price 90.00 answers 422 on gross_amount, required with a new price as on
  #   every row in its account's currency, and nothing moves; stated as the
  #   kept 806.00 it is refused naming 906.00; with gross_amount 906.00 (and
  #   the settlement 900.00 the settlement guard relates to it) it is stored.
  # - The security-mode row booked in USD from the EUR account, 10 at 90.00
  #   USD: a PATCH of the EUR security and currency EUR alone, no figure
  #   changed, answers 422 on gross_amount naming 906.00 against the kept
  #   cash 806.00, and nothing moves.
  # - A row booked in EUR that moves to a GBP security stays booked in its
  #   account's currency: a price sent with it states the settlement too.
  # - The security-mode row booked in USD, its currency PATCHed to EUR alone,
  #   is a trade in its account's currency from then on: 10 at 90.00 EUR are
  #   not its cash of 806.00, so it is refused naming 906.00.
  test "an update that brings a cross-currency trade into one currency states its cash",
       %{conn: conn} do
    world = base_world(name: "Into One", cash_name: "IO Cash", depot_name: "IO Depot")
    usd = create_security!(name: "Into One Inc.", ticker: "IOU", currency: "USD")
    eur = create_security!(name: "Into One AG", ticker: "IOE", currency: "EUR")
    gbp = create_security!(name: "Into One plc", ticker: "IOG", currency: "GBP")

    buy = cross_buy!(world, usd, "EUR", "80.00", "880.00")
    stored = figures(buy.id)

    priced = %{"security_id" => eur.id, "price" => "90.00"}

    for {cash, refusal} <- [
          {%{}, @required},
          {%{"gross_amount" => "806.00"},
           "does not match quantity × price, fees and taxes — expected 906.00"}
        ] do
      assert %{"errors" => %{"gross_amount" => [^refusal]}} =
               conn |> patch_tx(buy.id, Map.merge(priced, cash)) |> json_response(422)
    end

    assert figures(buy.id) == stored
    assert Repo.get!(Transaction, buy.id).security_id == usd.id

    security_mode = cross_buy!(world, usd, "USD", "90.00", "900.00")
    stored = figures(security_mode.id)

    assert %{"errors" => %{"gross_amount" => [kept]}} =
             conn
             |> patch_tx(security_mode.id, %{"security_id" => eur.id, "currency_code" => "EUR"})
             |> json_response(422)

    assert kept == "does not match quantity × price, fees and taxes — expected 906.00"
    assert figures(security_mode.id) == stored
    assert Repo.get!(Transaction, security_mode.id).security_id == usd.id

    assert %{"data" => %{"price" => "90", "gross_amount" => "906"}} =
             conn
             |> patch_tx(buy.id, %{
               "security_id" => eur.id,
               "price" => "90.00",
               "gross_amount" => "906.00",
               "settlement_amount" => "900.00"
             })
             |> json_response(200)

    still_cross = cross_buy!(world, usd, "EUR", "80.00", "880.00")
    stored = figures(still_cross.id)

    assert %{"errors" => errors} =
             conn
             |> patch_tx(still_cross.id, %{"security_id" => gbp.id, "price" => "82.00"})
             |> json_response(422)

    assert Enum.sort(Map.keys(errors)) == ~w(gross_amount security_amount settlement_amount)
    assert figures(still_cross.id) == stored

    stored = figures(security_mode.id)

    assert %{"errors" => %{"gross_amount" => [relabelled]}} =
             conn |> patch_tx(security_mode.id, %{"currency_code" => "EUR"}) |> json_response(422)

    assert relabelled == "does not match quantity × price, fees and taxes — expected 906.00"
    assert figures(security_mode.id) == stored
  end

  # --- S35 closing act end ---

  # User story:
  # As the operator whose agent corrects a booking of the wrong kind over the
  # API (and over MCP, whose portfolixir.transactions.update sends this
  # PATCH),
  # I want a dividend or a delivery turned into a buy to be refused while
  # its cash misses the buy's figures,
  # so that the cash balance and the open lot read one cost for the trade
  # the PATCH makes of it.
  #
  # Acceptance criteria (ADR-0053, amendment of 2026-11-02, point 1):
  # - A EUR dividend with a cash of 100.00: a PATCH to a buy of 10 at 81.00
  #   answers 422 on gross_amount naming 810.00, with or without the 100.00
  #   stated; the row and the balance (100) stay as they were and no lot
  #   opens. With gross_amount 810.00 it is stored: the balance reads -810,
  #   the open lot 810.00.
  # - A delivery of 10 at 80.00 with a gross_amount of 500.00: a PATCH to a
  #   buy answers 422 naming 800.00, and nothing moves.
  # - A EUR dividend of a USD security that becomes a buy with its
  #   settlement is booked in its account's currency too: its cash of 806.00
  #   is refused beside 10 at 82.00 with 6.00 of costs, naming 826.00, and
  #   stored beside 10 at 80.00.
  test "a dividend or a delivery turned into a buy states a cash its figures give",
       %{conn: conn} do
    world = base_world(name: "Retyped", cash_name: "RT Cash", depot_name: "RT Depot")
    security = create_security!(name: "Retyped Co", ticker: "RTC", currency: "EUR")
    dividend = book!(world, security, %{type: "dividend", gross_amount: "100.00"})
    stored = figures(dividend.id)
    as_buy = %{"type" => "buy", "quantity" => "10", "price" => "81.00"}

    for attrs <- [as_buy, Map.put(as_buy, "gross_amount", "100.00")] do
      assert %{"errors" => %{"gross_amount" => [mismatch]}} =
               conn |> patch_tx(dividend.id, attrs) |> json_response(422)

      assert mismatch == "does not match quantity × price, fees and taxes — expected 810.00"
    end

    assert figures(dividend.id) == stored
    assert cash_balance(conn, world.cash.id) == "100"
    assert trades(conn, security.id)["open_lots"] == []

    assert %{"data" => %{"type" => "buy", "gross_amount" => "810"}} =
             conn
             |> patch_tx(dividend.id, Map.put(as_buy, "gross_amount", "810.00"))
             |> json_response(200)

    assert cash_balance(conn, world.cash.id) == "-810"
    assert [open] = Ledger.list_trades_for_security(security.id).open_lots
    assert Decimal.equal?(TradeMatcher.lot_cost(open), Decimal.new("810.00"))

    delivery =
      book!(world, security, %{
        type: "inbound_delivery",
        quantity: "10",
        price: "80.00",
        gross_amount: "500.00"
      })

    stored = figures(delivery.id)

    assert %{"errors" => %{"gross_amount" => [delivered]}} =
             conn |> patch_tx(delivery.id, %{"type" => "buy"}) |> json_response(422)

    assert delivered == "does not match quantity × price, fees and taxes — expected 800.00"
    assert figures(delivery.id) == stored
    assert cash_balance(conn, world.cash.id) == "-810"

    usd = create_security!(name: "Retyped Inc.", ticker: "RTI", currency: "USD")
    abroad = book!(world, usd, %{type: "dividend", gross_amount: "806.00"})

    as_buy = %{
      "type" => "buy",
      "quantity" => "10",
      "price" => "82.00",
      "fees" => "5.00",
      "taxes" => "1.00",
      "settlement_amount" => "800.00",
      "security_amount" => "880.00"
    }

    stored = figures(abroad.id)

    assert %{"errors" => %{"gross_amount" => [mismatch]}} =
             conn |> patch_tx(abroad.id, as_buy) |> json_response(422)

    assert mismatch == "does not match quantity × price, fees and taxes — expected 826.00"
    assert figures(abroad.id) == stored

    assert %{"data" => %{"type" => "buy", "gross_amount" => "806"}} =
             conn |> patch_tx(abroad.id, %{as_buy | "price" => "80.00"}) |> json_response(200)
  end

  # User story:
  # As the operator whose agent turns a dividend into the buy it was, of a USD
  # security paid from my EUR account,
  # I want the PATCH to take the euros the broker settled, as a new booking
  # takes them,
  # so that a right cash is not refused with a dollar figure in its place.
  #
  # Acceptance criteria (ADR-0015; ADR-0053, amendment of 2026-11-02, point 1):
  # - 10 at 81.00 USD with a rate and a gross_amount of 750.00 EUR, no
  #   settlement_amount: a new buy is stored, and so is the dividend PATCHed
  #   to it; the balance pays 750 for each.
  # - Without a gross_amount the PATCH answers 422 asking for it: the
  #   dividend's 100.00 is no cash of the buy, and no figure in dollars is
  #   named for it. The row stays as it was.
  test "a dividend turned into a buy settled in another currency takes the cash it states",
       %{conn: conn} do
    world = base_world(name: "Retyped FX", cash_name: "RF Cash", depot_name: "RF Depot")
    security = create_security!(name: "Retyped FX Inc.", ticker: "RFX", currency: "USD")
    dividend = book!(world, security, %{type: "dividend", gross_amount: "100.00"})
    stored = figures(dividend.id)

    as_buy = %{
      "type" => "buy",
      "currency_code" => "USD",
      "quantity" => "10",
      "price" => "81.00",
      "settlement_fx_rate" => "0.925926"
    }

    settled = Map.put(as_buy, "gross_amount", "750.00")

    assert {:ok, _new} =
             Ledger.create_transaction(
               Actor.owner_ui(),
               Map.merge(settled, %{
                 "portfolio_id" => world.portfolio.id,
                 "securities_account_id" => world.depot.id,
                 "security_id" => security.id,
                 "date" => "2026-04-15"
               })
             )

    assert conn |> patch_tx(dividend.id, as_buy) |> json_response(422) == %{
             "errors" => %{
               "gross_amount" => [
                 "is required when quantity, price, fees, taxes or buy/sell change on a " <>
                   "booking that stores its cash"
               ]
             }
           }

    assert figures(dividend.id) == stored
    assert cash_balance(conn, world.cash.id) == "-650"

    assert %{"data" => %{"type" => "buy", "currency_code" => "USD", "gross_amount" => "750"}} =
             conn |> patch_tx(dividend.id, settled) |> json_response(200)

    assert cash_balance(conn, world.cash.id) == "-1500"
  end

  # A EUR booking of `security` on the world's depot, dated as the buys.
  defp book!(world, security, fields) do
    {:ok, booking} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(
          %{
            portfolio_id: world.portfolio.id,
            securities_account_id: world.depot.id,
            cash_account_id: world.cash.id,
            security_id: security.id,
            date: ~D[2026-04-15],
            currency_code: "EUR"
          },
          fields
        )
      )

    booking
  end
end
