defmodule Portfolixir.LockRace.AccountIdentityLockTest do
  # The account-identity lock of a portfolio (ADR-0050 §4 and §10; Sprint 16
  # retrospective, "lock-order cycles", #884), raced on two real connections
  # by the lock-order harness (#996): every writer of account names takes it
  # before any row lock. An import that booked onto an account first held
  # that account's row and then asked for the lock to create the next one,
  # while a rename held the lock and waited for the row.
  #
  # The table of every writer's lock order is `Portfolixir.LockTable`.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits, and need no other test's load on the cores.
  use ExUnit.Case, async: false

  import Portfolixir.PPExport, only: [deposit: 3, json: 1, parse!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.LockRace
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  # The test process writes its fixtures and reads the outcome on the
  # scratch database too; the process ends with the test.
  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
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
end
