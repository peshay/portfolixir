defmodule Portfolixir.Ledger.TransactionKindsTest do
  # What the ledger accepts and refuses of a booking, kind by kind. A split is
  # booked through its own flow (split_transaction_test.exs); the cash of a
  # cross-currency trade is settlement_guard_test.exs. Every figure is
  # synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [under_actor!: 1]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, cash!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  setup do
    world = base_world(name: "Kinds World", cash_name: "Main Cash", depot_name: "Main Depot")

    %{cash: second_cash, depot: second_depot} =
      add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")

    %{
      w:
        Map.merge(world, %{
          second_cash: second_cash,
          second_depot: second_depot,
          dollars: cash!(world.portfolio, "Dollar Cash", "USD"),
          security: create_security!(name: "Euro Co", ticker: "EUC"),
          dollar_security: create_security!(name: "Dollar Co", ticker: "DLC", currency: "USD")
        })
    }
  end

  # The fields each kind needs beside its portfolio, day and currency.
  defp needed(w) do
    trade = %{
      security_id: w.security.id,
      securities_account_id: w.depot.id,
      cash_account_id: w.cash.id,
      quantity: "10",
      price: "150.25"
    }

    cash = %{cash_account_id: w.cash.id, gross_amount: "100.00"}

    delivery = %{
      security_id: w.security.id,
      securities_account_id: w.depot.id,
      quantity: "2.123456789012"
    }

    %{
      "buy" => trade,
      "sell" => trade,
      "dividend" => Map.put(cash, :security_id, w.security.id),
      "interest" => cash,
      "deposit" => cash,
      "removal" => cash,
      "fee" => cash,
      "tax" => cash,
      "tax_refund" => cash,
      "balance_adjustment" => cash,
      "cash_transfer" => Map.put(cash, :counter_cash_account_id, w.second_cash.id),
      "inbound_delivery" => delivery,
      "outbound_delivery" => delivery,
      "security_transfer" => Map.put(delivery, :counter_securities_account_id, w.second_depot.id)
    }
  end

  defp attrs(w, type, fields) do
    %{portfolio_id: w.portfolio.id, date: ~D[2026-04-01], currency_code: "EUR", type: type}
    |> Map.merge(Map.get(needed(w), type, %{}))
    |> Map.merge(Map.new(fields))
  end

  defp create(attrs, opts \\ []), do: Ledger.create_transaction(Actor.owner_ui(), attrs, opts)

  # User story:
  # As a local portfolio maintainer importing my Portfolio Performance
  # export,
  # I want the ledger to book every kind with the fields it needs and no
  # more,
  # so that my whole bookkeeping history is kept, to the last decimal.
  test "every kind is booked with the fields it needs", %{w: w} do
    assert Enum.sort(["split" | Map.keys(needed(w))]) == Enum.sort(Transaction.kinds())

    for {type, _fields} <- needed(w), do: assert_booked(type, attrs(w, type, []))

    dollar_buy = [
      security_id: w.dollar_security.id,
      currency_code: "USD",
      gross_amount: "1365.91",
      settlement_fx_rate: "0.909091"
    ]

    for {row, type, fields} <- [
          {"a buy with its cash", "buy", gross_amount: "1502.50"},
          {"a worthless sale at price 0", "sell",
           quantity: "2000", price: "0.00", gross_amount: "2.00"},
          {"a dollar buy from a euro account with its rate", "buy", dollar_buy},
          {"a fee for a security", "fee", security_id: w.security.id},
          {"a tax for a security", "tax", security_id: w.security.id},
          {"a tax refund for a security", "tax_refund", security_id: w.security.id},
          {"a delivery written off at price 0", "inbound_delivery", price: "0"},
          {"a delivery in dollars, which moves no cash", "inbound_delivery",
           currency_code: "USD"},
          {"a security transfer with its value", "security_transfer", gross_amount: "1000.00"}
        ],
        do: assert_booked(row, attrs(w, type, fields))
  end

  # Booked and stored as given; an account the attributes do not name stays
  # empty.
  defp assert_booked(row, attrs) do
    created = create(attrs)
    assert {:ok, %Transaction{id: id}} = created, "#{row}: #{inspect(created)}"
    stored = Repo.get!(Transaction, id)

    for {field, value} <- Map.merge(%{cash_account_id: nil, security_id: nil}, attrs) do
      kept = Map.fetch!(stored, field)

      assert kept == value or (is_struct(kept, Decimal) and Decimal.equal?(kept, value)),
             "#{row}: #{field} reads #{inspect(kept)}, not #{inspect(value)}"
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a booking without a field its kind needs refused on that field,
  # so that no half a booking reaches my figures.
  #
  # Acceptance criteria:
  # - Every needed field left out is refused as blank, and nothing is
  #   stored. A trade without its cash account is the exception: it takes
  #   its depot's (the case at the end of this file).
  test "a booking without a field its kind needs is refused on that field", %{w: w} do
    for {type, fields} <- needed(w),
        field <- Map.keys(fields),
        {type, field} not in [{"buy", :cash_account_id}, {"sell", :cash_account_id}] do
      assert_refused("#{type} without #{field}", attrs(w, type, [{field, nil}]), %{
        field => ["can't be blank"]
      })
    end

    assert Repo.aggregate(Transaction, :count) == 0
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a transfer onto the account it leaves and a kind the ledger does
  # not know refused,
  # so that no booking is stored that moves nothing or means nothing.
  test "a transfer onto itself and an unknown kind are refused", %{w: w} do
    for {row, type, fields, errors} <- [
          {"a cash transfer onto its own account", "cash_transfer",
           [counter_cash_account_id: w.cash.id],
           %{counter_cash_account_id: ["must differ from cash_account_id"]}},
          {"a security transfer onto its own depot", "security_transfer",
           [counter_securities_account_id: w.depot.id],
           %{counter_securities_account_id: ["must differ from securities_account_id"]}},
          {"an unknown kind", "made_up_kind", [cash_account_id: w.cash.id, gross_amount: "1.00"],
           %{type: ["is invalid"]}}
        ],
        do: assert_refused(row, attrs(w, type, fields), errors)

    assert Repo.aggregate(Transaction, :count) == 0
  end

  # Refused for exactly these reasons.
  defp assert_refused(row, attrs, errors) do
    result = create(attrs)
    assert {:error, %Ecto.Changeset{} = changeset} = result, "#{row}: #{inspect(result)}"
    assert errors_on(changeset) == errors, "#{row}: #{inspect(errors_on(changeset))}"
  end

  # User story:
  # As a maintainer entering bookings,
  # I want every amount to be a positive magnitude whose sign the kind gives,
  # so that a sign error can never corrupt a position, a fee or a balance.
  #
  # Acceptance criteria:
  # - A quantity and a gross amount are above 0; a price, the fees and the
  #   taxes are 0 or more.
  # - Negative taxes name the remedy: a refund is its own tax_refund booking
  #   with a positive gross_amount (issue #686).
  # - A stated balance is the one exception: it may be below 0, an overdraft
  #   (ADR-0009).
  test "every amount is refused below its lowest value", %{w: w} do
    kinds = Map.keys(needed(w))
    traded = ~w(buy sell inbound_delivery outbound_delivery)
    above_zero = "must be greater than 0"
    zero_or_more = "must be greater than or equal to 0"

    for {field, types, accepted, refused, message} <- [
          {:quantity, ["security_transfer" | traded], "0.01", ["0", "-0.01"], above_zero},
          {:gross_amount, kinds -- ["balance_adjustment"], "0.01", ["0", "-0.01"], above_zero},
          {:gross_amount, ["balance_adjustment"], "-100.00", [], nil},
          {:price, traded, "0", ["-0.01"], zero_or_more},
          {:fees, kinds, "0", ["-0.01"], zero_or_more},
          {:taxes, kinds, "0", ["-0.01"],
           "must be greater than or equal to 0 — a refunded tax is booked as a separate " <>
             "tax_refund transaction whose positive gross_amount credits the cash account"}
        ],
        type <- types do
      assert sign_errors(w, type, field, accepted) == nil, "#{type}: #{field} #{accepted}"

      for value <- refused do
        assert sign_errors(w, type, field, value) == [message], "#{type}: #{field} #{value}"
      end
    end
  end

  defp sign_errors(w, type, field, value),
    do: errors_on(Transaction.changeset(%Transaction{}, attrs(w, type, [{field, value}])))[field]

  # User story (issue #1356):
  # As the agent whose write reaches the database without the sign rule having
  # run on its final value,
  # I want the database's refusal answered as an error on `taxes`,
  # so that I get the 422 naming the tax_refund remedy, not a 500.
  #
  # Acceptance criteria:
  # - A changeset whose taxes become negative after its checks is refused by the
  #   database, and the refusal reads as the sign rule's own.
  test "negative taxes the database refuses are an error on the taxes", %{w: w} do
    checked = Transaction.changeset(%Transaction{}, attrs(w, "deposit", []))
    assert checked.valid?

    negative = Ecto.Changeset.force_change(checked, :taxes, Decimal.new("-1"))

    # The savepoint keeps the refusal from ending the actor's transaction.
    assert {:error, refused} = under_actor!(fn -> Repo.insert(negative, mode: :savepoint) end)
    assert errors_on(refused) == %{taxes: sign_errors(w, "deposit", :taxes, "-1")}
  end

  # User story (issue #388, ADR-0015):
  # As a local portfolio maintainer who buys dollar securities through a
  # euro account,
  # I want a booking in another currency than its cash account refused until
  # it carries a settlement rate, and a cash transfer kept to one currency,
  # so that a dollar amount is never folded into a euro balance unnoticed.
  #
  # Acceptance criteria:
  # - A booking refused for its currency names what is wrong with it: the
  #   rate it lacks, the currency its security and its account share, the
  #   two currencies of a transfer.
  # - An edit is held to the same rule, and a currency cannot be cleared.
  test "a booking in another currency than its account needs a rate", %{w: w} do
    missing = %{settlement_fx_rate: ["is required for a cross-currency settlement"]}

    not_positive = %{
      settlement_fx_rate: ["must be greater than 0 for a cross-currency settlement"]
    }

    dollar_buy = [security_id: w.dollar_security.id, currency_code: "USD"]

    for {row, type, fields, errors} <- [
          {"a deposit without a rate", "deposit", [currency_code: "USD"], missing},
          {"a dollar security bought without a rate", "buy", dollar_buy, missing},
          {"a dollar security bought at rate 0", "buy", [{:settlement_fx_rate, "0"} | dollar_buy],
           not_positive},
          {"a dollar security bought at a negative rate", "buy",
           [{:settlement_fx_rate, "-1.1"} | dollar_buy], not_positive},
          {"a euro security bought in dollars without a rate", "buy", [currency_code: "USD"],
           Map.put(missing, :currency_code, [
             "must be EUR (the currency of the security and of its cash account)"
           ])},
          {"a euro transfer to a dollar account", "cash_transfer",
           [counter_cash_account_id: w.dollars.id],
           %{
             cash_account_id: [
               "holds EUR and the receiving account USD: a cash transfer moves one amount " <>
                 "between two accounts of one currency"
             ],
             counter_cash_account_id: ["must match the transaction currency (EUR)"]
           }}
        ],
        do: assert_refused(row, attrs(w, type, fields), errors)

    assert {:ok, deposit} = create(attrs(w, "deposit", []))

    for {code, errors} <- [
          {"USD", missing},
          {nil, %{currency_code: ["can't be blank"]}},
          {"", %{currency_code: ["can't be blank"]}}
        ] do
      edit = Ledger.update_transaction(Actor.owner_ui(), deposit, %{currency_code: code})
      assert {:error, changeset} = edit, "an edit to #{inspect(code)}: #{inspect(edit)}"
      assert errors_on(changeset) == errors
    end
  end

  # User story:
  # As an agent booking with an id from an earlier read,
  # I want an account or a security that does not exist refused as that,
  # so that I look the id up again instead of hunting for a currency.
  test "a reference to nothing is no currency conflict", %{w: w} do
    dollar_buy = [currency_code: "USD", gross_amount: "1352.25", settlement_fx_rate: "0.9"]

    for {type, reference, fields} <- [
          {"cash_transfer", "cash_account", [cash_account_id: -1]},
          {"cash_transfer", "counter_cash_account", [counter_cash_account_id: -1]},
          {"buy", "security", [security_id: -1] ++ dollar_buy}
        ] do
      assert {:error, changeset} = create(attrs(w, type, fields))

      # Two keys hold an account, its own and the one with its portfolio; the
      # database answers with either.
      assert [{field, ["does not exist"]}] = Map.to_list(errors_on(changeset))
      assert String.replace_suffix("#{field}", "_id", "") == reference
    end
  end

  # User story (issue #766):
  # As the operator whose ledger is re-imported from a Portfolio Performance
  # export,
  # I want one booking per import hash, and no hash on a booking entered by
  # hand or over the API,
  # so that no caller can make a later import skip a row or fail.
  #
  # Acceptance criteria:
  # - The importer passes the hash as an option; the booking keeps it, and a
  #   second one with the same hash is refused.
  # - Two alike bookings without a hash are both stored.
  # - The public create and update refuse `import_hash`, and nothing takes it.
  test "an import hash is the importer's alone and is held once", %{w: w} do
    dividend = attrs(w, "dividend", [])

    assert {:ok, imported} = create(dividend, import_hash: "sha256-synthetic")
    assert Repo.reload!(imported).import_hash == "sha256-synthetic"
    assert {:error, changeset} = create(dividend, import_hash: "sha256-synthetic")
    assert errors_on(changeset) == %{import_hash: ["has already been taken"]}

    assert {:ok, %{import_hash: nil}} = create(dividend)
    assert {:ok, booked} = create(dividend)

    refused = %{import_hash: ["is set by the importer"]}
    agent = Actor.api_token_rw()

    assert {:error, changeset} =
             Ledger.create_transaction(agent, Map.put(dividend, :import_hash, "sha256-forged"))

    assert errors_on(changeset) == refused

    assert {:error, changeset} =
             Ledger.update_transaction(agent, booked, %{"import_hash" => "sha256-forged"})

    assert errors_on(changeset) == refused
    assert Repo.reload!(booked).import_hash == nil
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a trade to use the cash account linked to its depot,
  # so that I cannot post a buy or a sale against the wrong account.
  #
  # Acceptance criteria:
  # - A trade that names no cash account takes its depot's; another
  #   portfolio's is refused.
  # - The depot then holds what was bought less what was sold.
  test "a trade takes its depot's cash account and refuses another", %{w: w} do
    trade = &attrs(w, &1, cash_account_id: &2, quantity: &3, fees: "1.50")
    other = base_world(name: "Other World")

    for {type, quantity} <- [{"buy", "10.5"}, {"sell", "2.25"}] do
      assert {:ok, booked} = create(trade.(type, nil, quantity))
      assert booked.cash_account_id == w.cash.id, type
    end

    assert {:error, changeset} = create(trade.("buy", other.cash.id, "1"))
    assert errors_on(changeset) == %{cash_account_id: ["must match the selected depot"]}

    held = Ledger.positions_for_portfolio(w.portfolio.id)
    assert Map.keys(held) == [{w.depot.id, w.security.id}]
    assert Decimal.equal?(held[{w.depot.id, w.security.id}], "8.25")
  end

  # User story (E25 S6, F49: an update starts from the row as stored):
  # As the operator saving an edit opened before another writer changed the
  # same trade,
  # I want the depot's change judged against the trade as it is stored now,
  # so that my older copy never moves its cash.
  #
  # Acceptance criteria:
  # - A trade moved to the depot and paired with another account since the
  #   caller read it keeps that account when the caller names the depot:
  #   the depot is the stored one, so nothing moves.
  test "an edit built from an earlier read judges the depot by the stored trade", %{w: w} do
    update = &Ledger.update_transaction(Actor.owner_ui(), &1, &2)
    move = %{securities_account_id: w.second_depot.id}

    {:ok, read} = create(attrs(w, "buy", []))

    assert {:ok, moved} = update.(read, move)
    assert moved.cash_account_id == w.second_cash.id
    assert {:ok, paired} = update.(moved, %{cash_account_id: w.cash.id})
    assert paired.cash_account_id == w.cash.id

    assert {:ok, saved} = update.(read, Map.put(move, :notes, "from the first read"))
    assert saved.notes == "from the first read"
    assert saved.securities_account_id == w.second_depot.id
    assert saved.cash_account_id == w.cash.id
  end
end
