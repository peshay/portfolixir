defmodule Portfolixir.LockRace.AccountIdentityLockTest do
  # The account-identity lock of a portfolio (ADR-0050 §4, §10; #884;
  # risk-tier: import idempotency, ADR-0036), raced on two real connections
  # by the lock-order harness (#996). Every writer of an account's name, the
  # importer and every merge take it before any row lock
  # (`Portfolixir.LockTable`, rows 5 to 7, 9, 12, 13 and 18), so that the
  # name guard reads what the other writer stored, and no two of them take
  # an account and a security in opposite orders.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and figure is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.PPExport, only: [deposit: 3, isin: 2, json: 1, parse!: 1, purchase: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.LockRace
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp portfolio!(name), do: WorldFixtures.base_world(name: name).portfolio

  defp create(portfolio, name) do
    Portfolios.create_cash_account(agent(), %{
      portfolio_id: portfolio.id,
      name: name,
      currency_code: "EUR"
    })
  end

  defp cash!(portfolio, name) do
    {:ok, cash} = create(portfolio, name)
    cash
  end

  defp identity_lock, do: LockRace.query?("pg_advisory_xact_lock")

  # User story (ADR-0050 §4):
  # As the operator naming an account while an agent names another one in the
  # same portfolio,
  # I want the second name read against the first,
  # so that no two accounts of a portfolio end up with one name, which an
  # import could then not tell apart.
  #
  # Acceptance criteria:
  # - A writer holding the portfolio's lock: the second waits for it, and is
  #   refused naming the account that took the name, whether both create an
  #   account of the name, or one renames an account to it while the other
  #   moves an account of that name in from another portfolio.
  test "two writers of one name in a portfolio take turns, and the second is refused",
       %{db: db} do
    portfolio = portfolio!("Synthetic Household")
    renamed = cash!(portfolio, "Old name")
    moved = cash!(portfolio!("Synthetic Elsewhere"), "Moved")

    rows = [
      {"two creates", "Giro", fn -> create(portfolio, "Giro") end,
       fn -> create(portfolio, "Giro") end},
      {"a rename and a move", "Moved",
       fn -> Portfolios.update_cash_account(agent(), renamed, %{name: "Moved"}) end,
       fn -> Portfolios.update_cash_account(agent(), moved, %{portfolio_id: portfolio.id}) end}
    ]

    for {row, name, first, second} <- rows do
      {written, refused} = LockRace.race!(db, {first, identity_lock()}, second, row: row)

      assert {^row, {:ok, %CashAccount{name: ^name, id: id}}} = {row, written}
      assert {^row, {:error, %Ecto.Changeset{errors: errors}}} = {row, refused}
      {message, _opts} = Keyword.get(errors, :name, {"no error on the name", []})
      assert message == "is already the name of cash account ##{id} in this portfolio", row
    end
  end

  # User story:
  # As the operator renaming a cash account while an import books onto it,
  # I want the import and the rename to take their locks in one order,
  # so that one waits for the other and neither is aborted by a deadlock.
  #
  # Acceptance criteria:
  # - The import held right after its first booking onto the account, the
  #   rename run into it: neither deadlocks. That holds for the import that
  #   resolves the file's names itself and for one under the operator's
  #   mapping, which remembers no name and so has written none before.
  # - The import books both rows, one onto the account and one onto an
  #   account it creates; the rename lands, and the renamed account keeps its
  #   former name.
  test "an import and a rename of the account it books onto do not deadlock", %{db: db} do
    # Each path has a day of its own: a row another portfolio holds is held back.
    paths = [
      {"names resolved by the import", "2025-01-02",
       fn %{portfolio: portfolio} -> %{portfolio_id: portfolio.id} end},
      {"names mapped by the operator", "2025-01-03",
       fn %{portfolio: portfolio, cash: giro} ->
         %{
           portfolio: {:existing, portfolio.id},
           cash_accounts: %{
             "Giro" => {:existing, giro.id},
             "Fresh Savings" => {:create, "Fresh Savings"}
           },
           depots: %{},
           remember: %{cash_accounts: %{"Giro" => false}}
         }
       end}
    ]

    for {path, day, params} <- paths do
      file =
        parse!(json([deposit("Giro", "100.00", day), deposit("Fresh Savings", "50.00", day)]))

      world = WorldFixtures.base_world(name: path, cash_name: "Giro")
      rename = %{name: "Giro Renamed"}

      {imported, renamed} =
        LockRace.race!(
          db,
          {fn -> Imports.apply(file, params.(world)) end,
           LockRace.query?(~s(INSERT INTO "transactions"))},
          fn -> Portfolios.update_cash_account(Actor.owner_ui(), world.cash, rename) end
        )

      assert {^path, {:ok, %Result{created_transactions: 2}}} = {path, imported}
      assert {^path, {:ok, %{name: "Giro Renamed"}}} = {path, renamed}

      accounts = Portfolios.list_cash_accounts_for_portfolio(world.portfolio.id)

      assert {path, Enum.sort(Enum.map(accounts, &{&1.name, &1.former_names}))} ==
               {path, [{"Fresh Savings", []}, {"Giro Renamed", ["Giro"]}]}
    end
  end

  # User story (ADR-0050 §10, "every race ends in a clean 409, never a 500";
  # the L3-L5 review round, finding R-L-4):
  # As the operator who starts an import while an agent merges two
  # securities,
  # I want the two to wait for each other in one order,
  # so that neither fails with a database error half-way.
  #
  # The importer takes its portfolio's lock before any row, and every row it
  # inserts takes a key-share lock on its security. A merge that locked the
  # two securities before that portfolio's lock would close a cycle with it.
  #
  # Acceptance criteria:
  # - An import held at its portfolio's lock, into a portfolio neither
  #   security has a booking in: the merge of a security the file buys waits
  #   for it, because it takes the lock of every portfolio first.
  # - The import books its row; the merge, whose preview did not hold that
  #   row, answers plan_changed with a fresh preview, and the next applies.
  # - Neither writer deadlocks (40P01).
  test "an import holding its portfolio's lock, then a merge of a security it books",
       %{db: db} do
    elsewhere = portfolio!("Synthetic Import Portfolio")
    source = WorldFixtures.create_security!(name: "Synthetic Lock Fund", ticker: nil)

    target =
      WorldFixtures.create_security!(
        name: "Synthetic Lock Fund",
        ticker: nil,
        isin: isin("XF", 1)
      )

    fund = %{"name" => target.name, "isin" => target.isin, "currency" => "EUR"}

    file =
      parse!(json([purchase({"Broker", "Giro"}, fund, {"1", "10.00"}, "2025-01-05")]))

    {imported, merged} =
      LockRace.race!(
        db,
        {fn -> Imports.apply(file, %{portfolio_id: elsewhere.id}) end, identity_lock()},
        fn -> merge_securities(source, target) end
      )

    assert {:ok, %Result{created_securities: 0, created_transactions: 1}} = imported
    assert {:error, {:plan_changed, _fresh}} = merged
    assert {:ok, _record, :applied} = merge_securities(source, target)
  end

  # User story (ADR-0050 §4, review round):
  # As the operator booking onto an account while an import remembers a
  # name on it,
  # I want the import's lock on the account to leave bookings alone,
  # so that a booking over the API does not wait for the whole import.
  #
  # Acceptance criteria:
  # - Remembering or removing a former name, held after its write: a booking
  #   onto the account passes it (the account is locked FOR NO KEY UPDATE,
  #   which the foreign key's KEY SHARE does not wait on; the portfolio's
  #   lock already serializes the name writers).
  test "a booking passes a former-name write on its account", %{db: db} do
    portfolio = portfolio!("Synthetic Bookings")
    cash = cash!(portfolio, "Broker USD")

    rows = [
      {"remembering", {:ok, :appended}, ["Cash USD"],
       fn -> AccountNames.remember(Actor.import_session(), CashAccount, cash.id, "Cash USD") end},
      {"removing", {:ok, :removed}, [],
       fn ->
         with {:ok, _account} <- AccountNames.remove_former_name(agent(), cash, "Cash USD"),
              do: {:ok, :removed}
       end}
    ]

    for {row, answer, names, write} <- rows do
      {written, booked} =
        LockRace.race!(
          db,
          {write, LockRace.updates?("cash_accounts")},
          fn ->
            Ledger.create_transaction(agent(), %{
              portfolio_id: portfolio.id,
              type: "deposit",
              date: ~D[2025-01-02],
              cash_account_id: cash.id,
              gross_amount: "10.00",
              currency_code: "EUR"
            })
          end,
          second: :passes,
          row: row
        )

      assert {row, written} == {row, answer}
      assert {^row, {:ok, _booking}} = {row, booked}
      assert {row, Repo.get!(CashAccount, cash.id).former_names} == {row, names}
    end
  end
end
