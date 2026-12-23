defmodule Portfolixir.Ledger.CrossCurrencyTransferTest do
  # Risk-tier (ADR-0036, money): the security review of 2026-11-11, N-02
  # (#1490), and its D-2, adopted by #1487. A cash transfer carries one
  # amount; the projection moves it out of the sending account and into the
  # receiving one, each in its own currency, and never applies a rate. The
  # cross-currency escape of ADR-0015 was written for trades, so a transfer
  # between two currencies is refused in `Ledger.Transaction`'s pure
  # validator, the one create, update and the importers share. Every figure
  # is synthetic and exact.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 1, deposit!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.CrossCurrencyTransfers
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  defp refusal(sending, receiving) do
    "holds #{sending} and the receiving account #{receiving}: a cash transfer moves one " <>
      "amount between two accounts of one currency"
  end

  setup do
    world = base_world(name: "Transfer World", cash_name: "Euro Cash", depot_name: "TW Depot")

    {:ok, dollars} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Dollar Cash",
        currency_code: "USD"
      })

    {:ok, savings} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Euro Savings",
        currency_code: "EUR"
      })

    deposit!(%{world | cash: dollars}, Decimal.new("500.00"), ~D[2026-02-01], currency: "USD")

    %{world: world, dollars: dollars, savings: savings}
  end

  defp transfer_attrs(world, from, to, overrides \\ %{}) do
    Map.merge(
      %{
        portfolio_id: world.portfolio.id,
        type: "cash_transfer",
        date: ~D[2026-03-02],
        cash_account_id: from.id,
        counter_cash_account_id: to.id,
        gross_amount: "100.00",
        currency_code: "EUR"
      },
      overrides
    )
  end

  defp transaction_count, do: Repo.aggregate(Transaction, :count)

  # User story (#1490, N-02):
  # As the operator whose cash accounts hold two currencies,
  # I want a cash transfer from a USD account to a EUR account refused, a
  # settlement rate or not,
  # so that no transfer moves the one amount out in dollars and in in euros
  # and changes the Wealth total with no external flow.
  #
  # Acceptance criteria:
  # - The verification run's transfer (100.00 EUR from the USD account to
  #   the EUR account, with a settlement_fx_rate of 1.1) is refused with an
  #   error on cash_account_id naming both currencies; nothing is stored
  #   and neither balance moves.
  # - Without the rate it is refused the same way, on cash_account_id, never
  #   as a missing settlement rate.
  test "the verification run's USD to EUR transfer with a rate is refused on the sending account",
       %{world: world, dollars: dollars} do
    before = transaction_count()
    balances = Ledger.cash_balances(portfolio_id: world.portfolio.id)

    assert {:error, changeset} =
             Ledger.create_transaction(
               Actor.owner_ui(),
               transfer_attrs(world, dollars, world.cash, %{settlement_fx_rate: "1.1"})
             )

    assert errors_on(changeset)[:cash_account_id] == [refusal("USD", "EUR")]
    refute Map.has_key?(errors_on(changeset), :settlement_fx_rate)

    assert {:error, changeset} =
             Ledger.create_transaction(
               Actor.owner_ui(),
               transfer_attrs(world, dollars, world.cash)
             )

    assert errors_on(changeset)[:cash_account_id] == [refusal("USD", "EUR")]
    refute Map.has_key?(errors_on(changeset), :settlement_fx_rate)

    assert transaction_count() == before
    assert Ledger.cash_balances(portfolio_id: world.portfolio.id) == balances
    assert Decimal.equal?(balances[dollars.id], Decimal.new("500.00"))
  end

  # Acceptance criteria (#1490, the update path):
  # - A stored EUR to EUR transfer moved onto the USD account, as its sender
  #   or its receiver, with a rate, is refused on cash_account_id; the
  #   stored row keeps its accounts.
  test "an update that makes a transfer cross two currencies is refused",
       %{world: world, dollars: dollars, savings: savings} do
    {:ok, transfer} =
      Ledger.create_transaction(Actor.owner_ui(), transfer_attrs(world, savings, world.cash))

    for {field, sending, receiving} <- [
          {:cash_account_id, "USD", "EUR"},
          {:counter_cash_account_id, "EUR", "USD"}
        ] do
      moved = %{field => dollars.id, :settlement_fx_rate => "1.1"}

      assert {:error, changeset} =
               Ledger.update_transaction(Actor.owner_ui(), transfer, moved)

      assert errors_on(changeset)[:cash_account_id] == [refusal(sending, receiving)], "#{field}"
    end

    stored = Repo.get!(Transaction, transfer.id)

    assert {stored.cash_account_id, stored.counter_cash_account_id} ==
             {savings.id, world.cash.id}
  end

  # Acceptance criteria (#1490; the guard's rule that a stored row is never
  # revalidated behind the operator's back, `SettlementGuard`):
  # - A transfer stored across two currencies before the refusal takes a
  #   notes-only edit and keeps its figures; an edit of its amount is
  #   refused on cash_account_id.
  test "a stored cross-currency transfer takes a note and refuses a new amount",
       %{world: world, dollars: dollars} do
    stored = insert_cross_currency_transfer!(world, dollars, world.cash)

    assert {:ok, noted} =
             Ledger.update_transaction(Actor.owner_ui(), stored, %{notes: "to be corrected"})

    assert noted.notes == "to be corrected"
    assert Decimal.equal?(noted.gross_amount, Decimal.new("100.00"))

    assert {:error, changeset} =
             Ledger.update_transaction(Actor.owner_ui(), noted, %{gross_amount: "90.00"})

    assert errors_on(changeset)[:cash_account_id] == [refusal("USD", "EUR")]
  end

  # User story (#1490, N-02; D-2 of the triage: "a read-only listing of
  # stored transfers whose two accounts differ in currency"):
  # As the operator whose ledger may hold a transfer between two currencies
  # stored before the refusal,
  # I want a read that lists every such transfer with both accounts and
  # their currencies,
  # so that I find it and correct it myself; nothing rewrites it.
  #
  # Acceptance criteria:
  # - A stored transfer from the USD account to the EUR account is listed
  #   with its id, portfolio, date, currency, amount (exact), its stored
  #   settlement rate and both accounts with their names and currencies.
  # - A transfer between two EUR accounts is not listed.
  # - The report carries as_of, a note naming the two currencies and a
  #   remedy; reading it writes nothing, and the stored row is unchanged.
  # - Deleting the transfer, one remedy, takes it off the list.
  describe "the read-only check of transfers across two currencies" do
    test "lists a stored transfer with both accounts and their currencies, and rewrites nothing",
         %{world: world, dollars: dollars, savings: savings} do
      stored = insert_cross_currency_transfer!(world, dollars, world.cash)

      {:ok, _same} =
        Ledger.create_transaction(Actor.owner_ui(), transfer_attrs(world, world.cash, savings))

      before = transaction_count()

      report = CrossCurrencyTransfers.report()

      assert report.as_of == Clock.today()
      assert report.note =~ "two currencies"
      assert report.remedy =~ "Nothing is changed automatically."

      assert [row] = report.rows
      assert row.id == stored.id
      assert row.portfolio_id == world.portfolio.id
      assert row.date == ~D[2026-03-02]
      assert row.currency_code == "EUR"
      assert Decimal.equal?(row.gross_amount, Decimal.new("100.00"))
      assert Decimal.equal?(row.settlement_fx_rate, Decimal.new("1.1"))
      assert row.cash_account_id == dollars.id
      assert row.cash_account_name == "Dollar Cash"
      assert row.cash_account_currency_code == "USD"
      assert row.counter_cash_account_id == world.cash.id
      assert row.counter_cash_account_name == "Euro Cash"
      assert row.counter_cash_account_currency_code == "EUR"

      assert transaction_count() == before
      reread = Repo.get!(Transaction, stored.id)
      assert reread.updated_at == stored.updated_at

      assert {reread.cash_account_id, reread.counter_cash_account_id} ==
               {dollars.id, world.cash.id}

      assert Decimal.equal?(reread.gross_amount, Decimal.new("100.00"))
    end

    test "deleting the transfer takes it off the list", %{world: world, dollars: dollars} do
      stored = insert_cross_currency_transfer!(world, dollars, world.cash)
      assert [%{id: id}] = CrossCurrencyTransfers.report().rows
      assert id == stored.id

      assert {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), stored)
      assert CrossCurrencyTransfers.report().rows == []
    end
  end

  # A transfer stored before the refusal, inserted below the ledger the way
  # the other checks' tests store a pre-guard row.
  defp insert_cross_currency_transfer!(world, from, to) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: ~D[2026-03-02],
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: Decimal.new("100.00"),
          currency_code: "EUR",
          settlement_fx_rate: Decimal.new("1.1")
        })
      end)

    row
  end
end
