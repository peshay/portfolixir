defmodule Portfolixir.Ledger.SplitTransactionTest do
  # A stock split as a booking of the ledger (ADR-0028 §1, §3): one row per
  # portfolio with its ratio and its day, and what it does to positions, cost
  # and lots without rewriting a stored booking or quote.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_days!: 3,
      buy!: 3,
      create_security!: 1,
      split_row!: 4
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Performance

  setup do
    %{world: base_world(), security: create_security!(ticker: nil)}
  end

  defp split_attrs(world, security, attrs) do
    Map.merge(
      %{
        portfolio_id: world.portfolio.id,
        security_id: security.id,
        type: "split",
        date: ~D[2026-03-01],
        currency_code: "EUR",
        split_ratio_numerator: 2,
        split_ratio_denominator: 1
      },
      attrs
    )
  end

  defp split(world, security, attrs) do
    Ledger.create_transaction(Actor.owner_ui(), split_attrs(world, security, attrs),
      split_flow: true
    )
  end

  defp position(world, security) do
    world.portfolio.id
    |> Ledger.positions_for_portfolio()
    |> Map.get({world.depot.id, security.id})
    |> digits()
  end

  defp lots(security) do
    for lot <- Ledger.list_trades_for_security(security.id).open_lots,
        do: {digits(lot.quantity), digits(lot.buy_price)}
  end

  defp holding(row), do: {digits(row.quantity), digits(row.cost_basis), digits(row.avg_cost)}

  # User story (ADR-0028 §1, issue #589; ADR-0017):
  # As a local portfolio maintainer whose security had a stock split,
  # I want to book the split with its ratio and its day,
  # so that every figure reflects it from one immutable, journaled input.
  test "a split is stored in lowest terms without a cash leg, and journaled", context do
    split = split_row!(context.world.portfolio, context.security, ~D[2026-03-01], {10, 5})

    ratio = %{"type" => "split", "split_ratio_numerator" => 2, "split_ratio_denominator" => 1}

    assert {split.type, split.split_ratio_numerator, split.split_ratio_denominator} ==
             {"split", 2, 1}

    for field <- ~w(quantity price gross_amount cash_account_id securities_account_id)a do
      assert {field, Map.fetch!(split, field)} == {field, nil}
    end

    assert [created] = Journal.list_entries(resource_type: "transaction", operation: :create)
    assert created.resource_id == to_string(split.id)
    assert Map.take(created.after, Map.keys(ratio)) == ratio

    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), split)
    assert [deleted] = Journal.list_entries(resource_type: "transaction", operation: :delete)
    assert Map.take(deleted.before, Map.keys(ratio)) == ratio
  end

  # User story (ADR-0028 §1, issue #589):
  # As a local portfolio maintainer,
  # I want a split that states no split, or carries what a split has none of,
  # refused at the field that is wrong,
  # so that no row can scale a position by a mistyped ratio or move cash.
  #
  # Acceptance criteria:
  # - A ratio that reduces to 1:1 changes nothing and is refused.
  # - A split needs its security and a ratio of two whole numbers above 0.
  # - Quantity, price, amount and accounts stay blank on a split, and a ratio on
  #   any other kind of booking.
  test "a split that is none, and a ratio on another booking, are refused at the field",
       %{world: world, security: security} do
    buy = %{
      type: "buy",
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      quantity: "10",
      price: "100"
    }

    share_count = "must change the share count (a 1:1 split is meaningless)"
    blank = "must be blank for a split"

    table = [
      {"1:1", %{split_ratio_numerator: 1}, :split_ratio_numerator, share_count},
      {"5:5", %{split_ratio_numerator: 5, split_ratio_denominator: 5}, :split_ratio_numerator,
       share_count},
      {"no security", %{security_id: nil}, :security_id, "can't be blank"},
      {"0:1", %{split_ratio_numerator: 0}, :split_ratio_numerator, "must be greater than 0"},
      {"2:-3", %{split_ratio_denominator: -3}, :split_ratio_denominator,
       "must be greater than 0"},
      {"a quantity", %{quantity: "10"}, :quantity, blank},
      {"a price", %{price: "100"}, :price, blank},
      {"an amount", %{gross_amount: "1000"}, :gross_amount, blank},
      {"a cash account", %{cash_account_id: world.cash.id}, :cash_account_id, blank},
      {"a depot", %{securities_account_id: world.depot.id}, :securities_account_id, blank},
      {"a buy with a ratio", buy, :split_ratio_numerator, "is only allowed for a split"}
    ]

    read =
      for {name, attrs, field, _message} <- table do
        {:error, changeset} = split(world, security, attrs)
        {name, errors_on(changeset)[field]}
      end

    assert read == for({name, _attrs, _field, message} <- table, do: {name, [message]})
  end

  # User story (ADR-0028 §1; security review 2026-10-12, K10; E25 S6, #891,
  # G07):
  # As the operator whose splits re-base a security's quotes for every
  # portfolio,
  # I want a split row to enter the ledger, and to change, through the split
  # flow alone,
  # so that no split is stored, moved or re-rated without the checks that book
  # one, and no other portfolio's position is rescaled behind them.
  #
  # Acceptance criteria:
  # - The generic create and update answer an error on type that names the
  #   split flow; nothing is stored.
  # - A stored split's date, ratio, security, portfolio and type are refused,
  #   each on its field with the way to correct it, deleting and booking
  #   again; nothing is stored or journaled.
  # - Its note still changes, with one journal entry.
  describe "the split flow is the one way in (§1)" do
    test "the generic create refuses a split", %{world: world, security: security} do
      assert {:error, changeset} =
               Ledger.create_transaction(
                 Actor.owner_ui(),
                 split_attrs(world, security, %{split_ratio_numerator: 3})
               )

      assert %{type: [message]} = errors_on(changeset)
      assert message =~ "POST /api/v1/splits"
      assert Ledger.count_transactions() == 0
    end

    test "the generic update turns no booking into a split", %{world: world, security: security} do
      buy = buy!(world, security, quantity: "10")

      attrs = %{
        type: "split",
        quantity: nil,
        price: nil,
        securities_account_id: nil,
        cash_account_id: nil,
        split_ratio_numerator: 2,
        split_ratio_denominator: 1
      }

      assert {:error, changeset} = Ledger.update_transaction(Actor.owner_ui(), buy, attrs)
      assert %{type: [message]} = errors_on(changeset)
      assert message =~ "split flow"
      assert %{type: "buy", split_ratio_numerator: nil} = Ledger.get_transaction(buy.id)
    end

    test "a stored split changes its note and nothing else", %{world: world, security: security} do
      split = split_row!(world.portfolio, security, ~D[2026-03-01], {2, 1})
      other = create_security!(ticker: nil)
      second = base_world(name: "Second").portfolio

      refused = [
        date: %{date: ~D[2026-01-20]},
        split_ratio_numerator: %{split_ratio_numerator: 3},
        split_ratio_denominator: %{split_ratio_denominator: 3},
        security_id: %{security_id: other.id},
        portfolio_id: %{portfolio_id: second.id},
        type: %{type: "buy", quantity: "10", price: "1", securities_account_id: world.depot.id}
      ]

      stored = Ledger.get_transaction(split.id)

      for {field, attrs} <- refused do
        assert {:error, changeset} = Ledger.update_transaction(Actor.owner_ui(), split, attrs),
               "#{field} was accepted"

        assert [message] = errors_on(changeset)[field], "no error on #{field}"
        assert message =~ "delete", "#{field}"
      end

      assert Ledger.get_transaction(split.id) == stored
      updates = fn -> Journal.list_entries(resource_type: "transaction", operation: :update) end
      assert updates.() == []

      assert {:ok, %{notes: "per the statement"}} =
               Ledger.update_transaction(Actor.owner_ui(), split, %{notes: "per the statement"})

      assert [_entry] = updates.()
    end
  end

  # User story (issue #589):
  # As a local portfolio maintainer,
  # I want the database itself to refuse a split that names an account,
  # so that a row written past the changeset cannot scale another portfolio's
  # position.
  test "the database refuses a split that names a counter account", context do
    split = split_row!(context.world.portfolio, context.security, ~D[2026-03-01], {2, 1})

    assert_raise Postgrex.Error, ~r/transactions_split_required_fields_check/, fn ->
      overwrite!(split, counter_securities_account_id: context.world.depot.id)
    end
  end

  # User story (ADR-0028 §1):
  # As a local portfolio maintainer,
  # I want one split per portfolio, security and day,
  # so that a repeated request cannot scale the position twice.
  test "a portfolio takes one split of a security a day", %{world: world, security: security} do
    split_row!(world.portfolio, security, ~D[2026-03-01], {2, 1})

    assert {:error, changeset} = split(world, security, %{split_ratio_numerator: 3})
    assert %{date: [message]} = errors_on(changeset)
    assert message =~ "already"

    # Another day, or another portfolio on the same day, takes one.
    split_row!(world.portfolio, security, ~D[2026-03-02], {2, 1})
    split_row!(base_world(name: "Other").portfolio, security, ~D[2026-03-01], {2, 1})
  end

  # User story (ADR-0028 §3):
  # As a local portfolio maintainer whose shares were merged one for three,
  # I want the scaled quantity rounded once to six places, as brokers state it,
  # so that selling what the broker shows closes the position without dust.
  test "a reverse split's quantity is what the broker states, so its sale closes the position",
       %{world: world, security: security} do
    book_days!(world, security, [
      {~D[2026-01-02], buy: {"10", "30"}},
      {~D[2026-02-02], split: {1, 3}}
    ])

    assert position(world, security) == "3.333333"

    book_days!(world, security, [{~D[2026-02-10], sell: {"3.333333", "90"}}])

    assert Ledger.positions_for_portfolio(world.portfolio.id) == %{}
    assert Ledger.holdings_for_portfolio(world.portfolio.id) == []

    trades = Ledger.list_trades_for_security(security.id)
    assert {trades.open_lots, trades.orphan_sells} == {[], []}
    assert [closed] = trades.closed_trades
    assert_decimal(closed.quantity, "3.333333")
  end

  # User story (ADR-0028 §3; ADR-0015, amendment of 2026-10-09):
  # As a local portfolio maintainer with one security in two portfolios,
  # I want a split row to scale the position of its own portfolio alone,
  # so that a split booked for one never moves the other's holdings.
  #
  # Acceptance criteria:
  # - The queue of lots is the security's, not a portfolio's: the split scales
  #   every open lot in it once. The split writer books a row in every
  #   portfolio that holds the security, where the two agree; a row written for
  #   one portfolio alone shows the matcher's rule.
  test "a split row scales its own portfolio's position and the security's whole lot queue",
       %{world: world, security: security} do
    other = base_world(name: "Other")
    for w <- [world, other], do: buy!(w, security, quantity: "10", date: ~D[2026-01-02])
    split_row!(world.portfolio, security, ~D[2026-02-02], {2, 1})

    assert {position(world, security), position(other, security)} == {"20", "10"}

    assert Map.new(Ledger.holdings_for_security(security.id), &{&1.portfolio.id, holding(&1)}) ==
             %{
               world.portfolio.id => {"20", "1000", "50"},
               other.portfolio.id => {"10", "1000", "100"}
             }

    assert lots(security) == [{"20", "50"}, {"20", "50"}]
  end

  # User story (ADR-0028 §3):
  # As a local portfolio maintainer who bought on the day of a split,
  # I want the split applied before the day's other bookings,
  # so that positions, holdings, lots and the walk all count that buy in new
  # units, in whatever order the two were booked.
  #
  # Acceptance criteria:
  # - The split multiplies the units held and leaves their total cost.
  test "a split applies before the same day's buy", %{world: world, security: security} do
    book_days!(world, security, [
      {~D[2026-01-02], deposit: "1250", buy: {"10", "100"}, close: "100"},
      {~D[2026-01-05], buy: {"5", "50"}, split: {2, 1}, close: "50"}
    ])

    # 20 of the 10 old units, and 5.
    assert position(world, security) == "25"

    assert Enum.map(Ledger.holdings_for_portfolio(world.portfolio.id), &holding/1) == [
             {"25", "1250", "50"}
           ]

    assert lots(security) == [{"20", "50"}, {"5", "50"}]

    {:ok, walk} = Performance.for_portfolio(world.portfolio.id, today: ~D[2026-01-05])
    assert Enum.map(walk.series, &digits(&1.value)) == ~w(1250 1250 1250 1250)
    assert_decimal(walk.ttwror, "0")
  end
end
