defmodule Portfolixir.Ledger.SettlementGuardTest do
  # The cash a trade moves agrees with the settlement it records (#395;
  # ADR-0015, ADR-0016; ADR-0036, risk tier): on every write that could part
  # them, and in a read of the stored rows. Synthetic: 10 at 200 USD settled
  # 1,818.18 EUR, fees 4.90 EUR, so a buy moves 1,823.08 EUR.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3]
  import Portfolixir.StoredRows, only: [overwrite!: 2, store_booking!: 3]
  import Portfolixir.WorldFixtures, only: [add_depot: 2, base_world: 0, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  setup do
    %{
      world: base_world(),
      dollar: create_security!(name: "US Guard Co", ticker: "USG", currency: "USD")
    }
  end

  defp trade_attrs(world, security, type, overrides) do
    Map.merge(
      %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: type,
        date: ~D[2026-04-01],
        quantity: Decimal.new("10"),
        price: Decimal.new("200"),
        currency_code: "USD",
        security_amount: Decimal.new("2000"),
        settlement_amount: Decimal.new("1818.18"),
        settlement_fx_rate: Decimal.new("0.90909"),
        fees: Decimal.new("4.90"),
        taxes: Decimal.new("0")
      },
      overrides
    )
  end

  defp trade(world, security, type, overrides),
    do:
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, type, overrides)
      )

  defp trade!(world, security, overrides) do
    {:ok, tx} = trade(world, security, "buy", overrides)
    tx
  end

  defp edit(tx, attrs), do: Ledger.update_transaction(Actor.owner_ui(), tx, attrs)

  # The refusal's one message on gross_amount; nil where the write went through.
  defp refusal({:ok, _tx}), do: nil

  defp refusal({:error, changeset}) do
    assert %{gross_amount: [message]} = errors_on(changeset)
    message
  end

  @cash %{gross_amount: "1823.08"}

  # A rate and neither amount: the shape the guard refuses since the security
  # review of 2026-10-12 (H35).
  @rate_only %{security_amount: nil, settlement_amount: nil}

  # In the account's currency, quantity x price the settlement: as the import
  # and the backfill store a row without a cash amount.
  @in_euros %{price: Decimal.new("181.818"), currency_code: "EUR"}

  # User story (#395, owner decision 2026-07-19; #891, F71):
  # As the operator, or the agent, booking a dollar share through a euro
  # account,
  # I want the cash the booking moves to agree with the settlement it records,
  # also where I leave the cash out and the ledger would book quantity x
  # price,
  # so that no typo leaves the balance and the cost telling two stories, and a
  # trade priced in dollars never moves dollars' worth of euros.
  #
  # Acceptance criteria:
  # - A buy's cash is the settlement plus fees and taxes, a sale's the
  #   settlement less them, within one cent: 0.01 off passes, 0.02 does not.
  # - Without a cash amount quantity x price, with the fees and taxes, stands
  #   for it.
  # - The refusal is on gross_amount and names the cash implied, and the one
  #   that would be booked; nothing is written.
  # - A trade at price zero needs no cash, also with a fee, and a cash stated
  #   for it is its fee; one in its account's currency without a settlement
  #   is not checked.
  test "a trade's cash is its settlement with fees and taxes, within a cent",
       %{world: world, dollar: dollar} do
    sale = %{taxes: "12.50", fees: "5"}
    free = %{price: "0", security_amount: "0", settlement_amount: "0"}

    refused = [
      {"a buy two cents off", "buy", %{gross_amount: "1823.10"}, ["1823.08"]},
      # The typo the guard is for.
      {"a buy with its fees forgotten", "buy", %{gross_amount: "1818.18"}, ["1823.08"]},
      {"a sale with its costs forgotten", "sell", Map.put(sale, :gross_amount, "1818.18"),
       ["1800.68"]},
      {"a free buy that moves more than its fee", "buy", Map.put(free, :gross_amount, "10"),
       ["4.9"]},
      {"a buy without its cash", "buy", %{}, ["2004.9", "1823.08"]},
      {"a sale without its cash", "sell", sale, ["1982.5", "1800.68"]}
    ]

    for {name, type, overrides, amounts} <- refused do
      message = world |> trade(dollar, type, overrides) |> refusal()
      assert message, "#{name} was booked"
      for amount <- amounts, do: assert(message =~ amount, "#{name}: #{message}")
    end

    assert Ledger.count_transactions() == 0

    euro = create_security!(name: "EUR Guard Co", ticker: "EUG")
    unsettled = Map.put(@rate_only, :settlement_fx_rate, nil)

    accepted = [
      {"a buy to the cent", dollar, "buy", @cash},
      {"a buy a cent above", dollar, "buy", %{gross_amount: "1823.09"}},
      {"a buy a cent below", dollar, "buy", %{gross_amount: "1823.07"}},
      {"a sale to the cent", dollar, "sell", Map.put(sale, :gross_amount, "1800.68")},
      {"a buy priced in euros, without its cash", dollar, "buy", @in_euros},
      {"a free buy with a fee, without its cash", dollar, "buy", free},
      {"a free buy, without its cash", dollar, "buy", Map.put(free, :fees, "0")},
      {"a euro security without a settlement", euro, "buy",
       Map.merge(unsettled, %{currency_code: "EUR", gross_amount: "123.45"})}
    ]

    for {name, security, type, overrides} <- accepted do
      {answer, tx} = trade(world, security, type, overrides)
      assert answer == :ok, "#{name}: #{inspect(tx)}"

      if cash = overrides[:gross_amount],
        do: assert_decimal(tx.gross_amount, cash, name),
        else: assert(tx.gross_amount == nil, name)
    end
  end

  # Acceptance criteria (closing act, hostile input): the legs are magnitudes
  # like every other amount; a negative settlement with fees larger than the
  # trade could otherwise meet the guard.
  test "the settlement legs are never negative", %{world: world, dollar: dollar} do
    negative = %{settlement_amount: "-5", security_amount: "-5.50"}
    sent = Map.merge(negative, %{fees: "10", gross_amount: "5"})

    assert {:error, changeset} = trade(world, dollar, "buy", sent)
    assert %{settlement_amount: [_], security_amount: [_]} = errors_on(changeset)
  end

  # Acceptance criteria (ADR-0016 §1): the implied cash is exact at full
  # precision and the tolerance one minor unit; other kinds have none.
  test "the implied cash is exact" do
    assert_decimal(SettlementGuard.tolerance(), "0.01")

    for {type, fees, taxes, cash} <- [
          {"buy", "4.90", "0.000001", "1823.081819"},
          {"sell", "5", "12.5", "1800.681818"}
        ] do
      settled = Decimal.new("1818.181818")

      implied =
        SettlementGuard.expected_cash(type, settled, Decimal.new(fees), Decimal.new(taxes))

      assert_decimal(implied, cash)
    end

    one = Decimal.new("1")
    assert SettlementGuard.expected_cash("dividend", one, Decimal.new("0"), nil) == nil
  end

  # Acceptance criteria (closing act, fix round B): what an import and the
  # backfill read off a row's cash, `trade_amount/4`, is the guard's relation
  # inverted, exactly.
  test "the trade amount read off the cash meets the guard again" do
    [gross, fees, taxes] = Enum.map(~w(1021.37 4.90 12.05), &Decimal.new/1)

    for {type, amount} <- [{"buy", "1004.42"}, {"sell", "1038.32"}] do
      read = SettlementGuard.trade_amount(type, gross, fees, taxes)
      assert_decimal(read, amount)
      assert_decimal(SettlementGuard.expected_cash(type, read, fees, taxes), gross)
    end

    assert SettlementGuard.trade_amount("dividend", gross, fees, taxes) == nil
    assert SettlementGuard.trade_amount("buy", nil, fees, taxes) == nil
  end

  # User story (plan D-5; #1199, the ADR-0015 amendment of 2026-10-09, point
  # 1):
  # As the operator editing an old booking that misses the guard,
  # I want a note or a date taken, and every edit of what the guard reads
  # checked,
  # so that a later rule does not turn a harmless correction into a refused
  # write, and no edit parts the cash from the settlement.
  #
  # Acceptance criteria:
  # - Refused on gross_amount: an edit of the fees, the taxes, the settlement,
  #   the cash, the type or the security; the row keeps its security.
  # - The repair, the cash the settlement implies, passes.
  # - An old trade with a rate and neither amount takes its note, its date
  #   and its cash the same way.
  test "an edit of what the guard reads is checked, a note or a date is not",
       %{world: world, dollar: dollar} do
    legacy = overwrite!(trade!(world, dollar, @cash), gross_amount: Decimal.new("1818.18"))
    twin = create_security!(name: "US Guard Twin", ticker: "USGT", currency: "USD")

    for attrs <- [
          %{fees: "5"},
          %{taxes: "0.10"},
          %{settlement_amount: "1818.19"},
          %{gross_amount: "1818.19"},
          %{type: "sell"},
          %{security_id: twin.id}
        ],
        do: assert(legacy |> edit(attrs) |> refusal(), inspect(attrs))

    assert Repo.get!(Transaction, legacy.id).security_id == dollar.id

    rate_only = store_booking!(world, dollar, trade_attrs(world, dollar, "buy", @rate_only))

    for old <- [legacy, rate_only] do
      assert {:ok, noted} = edit(old, %{notes: "re-read the note"})
      assert noted.notes == "re-read the note"
      assert {:ok, dated} = edit(noted, %{date: ~D[2026-04-02]})
      assert {:ok, _repaired} = edit(dated, @cash)
    end
  end

  # Acceptance criteria (#891, F71; D-5): without a cash amount a new price
  # changes the cash booked, so it is checked against the settlement stated
  # with it (ADR-0053, second amendment of 2026-12-24), a note is not; with
  # one the price of a trade priced in dollars asks for the cash as well (its
  # third amendment), which is held to the settlement stated beside it.
  test "a price edit is checked where quantity x price is the cash",
       %{world: world, dollar: dollar} do
    cashless = trade!(world, dollar, @in_euros)
    assert {:ok, cashless} = edit(cashless, %{notes: "backfilled"})
    kept = %{settlement_amount: "1818.18", security_amount: "2000"}
    assert cashless |> edit(Map.put(kept, :price, "200")) |> refusal()

    settled = trade!(world, dollar, @cash)
    assert settled |> edit(%{price: "201"}) |> refusal() =~ "is required"
    anew = %{price: "201", settlement_amount: "1827.27", security_amount: "2010"}
    assert settled |> edit(Map.merge(anew, @cash)) |> refusal() =~ "1832.17"
    assert {:ok, _} = edit(settled, Map.put(anew, :gross_amount, "1832.17"))
  end

  # Acceptance criteria (D-5; F71): the read-only check lists each stored trade
  # that misses, with its cash, the cash implied and the difference, one
  # without a cash amount with the cash it books; it rewrites nothing.
  test "the read-only check lists the stored trades that miss",
       %{world: world, dollar: dollar} do
    trade!(world, dollar, @cash)
    legacy = overwrite!(trade!(world, dollar, @cash), gross_amount: Decimal.new("1818.18"))
    cashless = overwrite!(trade!(world, dollar, @in_euros), price: Decimal.new("200"))

    assert [with_cash, without] = Enum.sort_by(SettlementGuard.violations(), & &1.id)
    assert {with_cash.id, without.id} == {legacy.id, cashless.id}
    assert_decimal(with_cash.gross_amount, "1818.18")
    assert without.gross_amount == nil
    assert_decimal(without.booked_cash, "2004.90")

    for {row, difference} <- [{with_cash, "-4.90"}, {without, "181.82"}] do
      assert_decimal(row.expected_cash, "1823.08")
      assert_decimal(row.difference, difference)
    end

    for row <- [legacy, cashless], do: assert(Repo.get!(Transaction, row.id) == row)
  end

  # User story (security review 2026-10-12, H35):
  # As the operator booking a dollar share through a euro account,
  # I want a trade that carries a rate but neither its cash nor its settlement
  # refused on every write path the guard covers,
  # so that quantity x price in dollars is never booked as euros.
  #
  # Acceptance criteria:
  # - A buy and a sale are refused on gross_amount, the message naming the
  #   cash that would be booked; so is the importer's changeset with its
  #   currency check; nothing is written.
  # - The amount in the security's currency beside the rate is no cash, and a
  #   booked trade keeps its two amounts against an edit that empties them.
  # - With the cash the broker settled the same buy passes; one in its
  #   account's currency with a rate is no such trade.
  test "a rate without the cash or the settlement is refused",
       %{world: world, dollar: dollar} do
    assert world |> trade(dollar, "buy", @rate_only) |> refusal() =~ "(2004.9)"
    assert world |> trade(dollar, "sell", @rate_only) |> refusal() =~ "(1995.1)"
    dollars_only = %{settlement_amount: nil}
    assert world |> trade(dollar, "buy", dollars_only) |> refusal() =~ "(2004.9)"

    imported = Map.put(@rate_only, :import_hash, "h35-rate-only")

    changeset =
      %Transaction{}
      |> Transaction.import_changeset(trade_attrs(world, dollar, "buy", imported))
      |> Transaction.validate_cash_account_currency(%{world.cash.id => "EUR"})

    assert refusal({:error, changeset})
    assert Ledger.count_transactions() == 0

    assert {:ok, _} = trade(world, dollar, "buy", Map.merge(@rate_only, @cash))
    settled = trade!(world, dollar, @cash)

    for none <- [nil, ""] do
      emptied = %{"gross_amount" => none, "settlement_amount" => none}
      assert settled |> edit(emptied) |> refusal(), inspect(none)
      assert_decimal(Repo.get!(Transaction, settled.id).gross_amount, "1823.08")
    end

    in_euros = Map.put(@rate_only, :currency_code, "EUR")
    assert {:ok, %{gross_amount: nil}} = trade(world, dollar, "buy", in_euros)
  end

  # User story (H35; the ADR-0015 amendment of 2026-10-09, point 1):
  # As the operator editing a stored trade,
  # I want a change of its currency, its cash account or its depot checked,
  # so that no edit leaves a rate without either amount behind.
  #
  # Acceptance criteria:
  # - A trade in its account's currency with a rate alone is refused once its
  #   currency, or its account to one of another currency, changes; a stored
  #   cross-currency one once its depot does.
  # - A trade with its amounts passes a change of its account and its depot,
  #   and one of its currency with the price in it: 10 at 181.818 EUR for
  #   200.00 USD (ADR-0053, second amendment of 2026-12-24).
  test "an edit of the currency, the account or the depot is checked",
       %{world: world, dollar: dollar} do
    names = &[cash_name: "#{&1} Cash 2", depot_name: "#{&1} Depot 2"]

    [euros, dollars] =
      for c <- ~w(EUR USD), do: add_depot(world.portfolio, [currency: c] ++ names.(c))

    in_euros = trade!(world, dollar, Map.put(@rate_only, :currency_code, "EUR"))

    stored =
      store_booking!(
        world,
        dollar,
        trade_attrs(world, dollar, "buy", @rate_only)
      )

    for {tx, attrs} <- [
          {in_euros, %{currency_code: "USD"}},
          {in_euros, %{cash_account_id: dollars.cash.id}},
          {stored, %{securities_account_id: euros.depot.id}}
        ],
        do: assert(tx |> edit(attrs) |> refusal() =~ "(2004.9)", inspect(attrs))

    settled = trade!(world, dollar, @cash)
    assert {:ok, settled} = edit(settled, %{securities_account_id: euros.depot.id})
    assert {:ok, settled} = edit(settled, %{cash_account_id: euros.cash.id})
    assert {:ok, %{currency_code: "EUR", gross_amount: cash}} = edit(settled, @in_euros)
    assert_decimal(cash, "1823.08")
  end
end
