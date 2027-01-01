defmodule Portfolixir.LockRace.PreviewDryRunTest do
  # The import preview's dry run (ADR-0050 as amended on 2026-10-09) against
  # the writers it shares the database with, raced on two real connections by
  # the lock-order harness (#996), where every lock has its production scope.
  # The dry run judges a file the way the apply would, but a preview that is
  # only being looked at must hold no lock another writer waits for: it
  # simulates what the run would create in memory and inserts nothing.
  #
  # The table of every writer's lock order is `Portfolixir.LockTable`.
  #
  # async: false -- the races share the barrier's limits, and need no other
  # test's load on the cores.
  #
  # Every name, figure and identifier is synthetic.
  use ExUnit.Case, async: false

  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  import Portfolixir.PPExport,
    only: [
      deposit: 3,
      isin: 2,
      json: 1,
      num: 1,
      old_reading: 1,
      parse!: 1,
      purchase: 4,
      purchase: 5
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.LockRace
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo
  alias Portfolixir.ScratchDatabase

  @moduletag :lock_race

  setup_all do
    db = LockRace.database!()

    # The one portfolio of the scratch database: `Imports.reimport_counts/1`,
    # called as the Imports page calls it, binds to the first portfolio.
    portfolio =
      ScratchDatabase.run(db, fn ->
        {:ok, portfolio} =
          Portfolios.create_portfolio(Actor.owner_ui(), %{
            name: "Synthetic Import Target",
            base_currency_code: "EUR"
          })

        portfolio
      end)

    %{db: db, portfolio: portfolio}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # User story (security review 2026-10-12, H53):
  # As the operator whose agent sets up a cash account while I look at an
  # import preview,
  # I want the agent's write to pass the preview's dry run,
  # so that looking at a file never makes another writer wait or fail.
  #
  # Acceptance criteria:
  # - The dry run held inside its run, after the first row's hash check: an
  #   agent's cash-account create in the portfolio does not wait for it, and
  #   succeeds.
  test "an agent's cash-account create in the portfolio passes the dry run",
       %{db: db, portfolio: portfolio} do
    preview = preview!(file(3, 2, "XS", 100))

    {_counts, created} =
      LockRace.race!(
        db,
        {fn -> Imports.reimport_counts(preview) end, after_hash_checks(1)},
        fn ->
          Portfolios.create_cash_account(Actor.api_token_rw("synthetic-agent"), %{
            portfolio_id: portfolio.id,
            name: "Agent Cash",
            currency_code: "EUR"
          })
        end,
        second: :passes
      )

    assert {:ok, %CashAccount{name: "Agent Cash"}} = created
  end

  # User story (security review 2026-10-12, H53):
  # As the operator whose agent records a security while I look at an import
  # preview of a file with securities new to the catalog,
  # I want the agent's write to pass the preview's dry run,
  # so that a preview never holds the identifier writers of the whole
  # instance.
  #
  # Acceptance criteria:
  # - The dry run held after a row whose security it would create: an
  #   agent's POST /api/v1/securities with an unrelated ISIN does not wait
  #   for it, and answers 201.
  # - The dry run still runs to its end: every row of the file counts as new,
  #   and the amounts of what the confirm would book are stated.
  test "an agent's security create with an unrelated ISIN passes the dry run", %{db: db} do
    preview = preview!(file(3, 2, "XS", 200))

    {counts, status} =
      LockRace.race!(
        db,
        {fn -> Imports.reimport_counts(preview) end, after_hash_checks(2)},
        fn -> api_create_security(isin("XF", 701)) end,
        second: :passes
      )

    assert status == 201
    assert counts.total.new == 5
    assert {:ok, _booked} = counts.amounts
  end

  # User story (security review 2026-10-12, H53):
  # As the operator merging accounts of another portfolio while an import
  # preview is open,
  # I want the merge's hash retirement to pass the preview's dry run,
  # so that a preview never holds a lock a merge in any portfolio needs.
  #
  # Acceptance criteria:
  # - The dry run held after a row it would book: a retirement of an import
  #   hash in another portfolio does not wait for it, and succeeds.
  test "a merge's hash retirement in another portfolio passes the dry run", %{db: db} do
    {:ok, other} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Other Synthetic",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: other.id,
        name: "Other Synthetic Cash",
        currency_code: "EUR"
      })

    {:ok, record} =
      Lifecycle.record_merge(Actor.owner_ui(), %{
        kind: "cash_account",
        source_id: cash.id + 1_000_000,
        target_id: cash.id,
        portfolio_id: other.id,
        source_snapshot: %{"name" => "Other Synthetic Cash (old)"},
        manifest: %{},
        plan_digest: "sha256:synthetic-plan"
      })

    preview = preview!(file(0, 3, "XS", 300))

    {_counts, retired} =
      LockRace.race!(
        db,
        {fn -> Imports.reimport_counts(preview) end, after_hash_checks(2)},
        fn ->
          Lifecycle.retire_import_hash(Actor.owner_ui(), %{
            import_hash: "synthetic-preview-retired",
            former_transaction_id: 9_000_053,
            merge_record_id: record.id,
            reason: "internal_transfer"
          })
        end,
        second: :passes
      )

    assert {:ok, %RetiredImportHash{}} = retired
  end

  # User story (security review 2026-10-12, H53):
  # As the operator renaming an account of a portfolio while an import
  # preview of it is open,
  # I want the preview's dry run neither to wait for the rename nor to read
  # the names mid-change,
  # so that a look at a file never waits on a writer and never prefills a
  # name on counts read under a change in flight.
  #
  # Acceptance criteria:
  # - A re-export whose purchase moved from 10:00 to 10:30: on its own the
  #   dry run releases "Synthetic Depot" (its purchase is booked), which the
  #   first pass (the hash layers alone) names unknown.
  # - With a rename of another cash account of the portfolio held after it
  #   took the account-identity lock, the dry run does not wait for it, and
  #   stops: its counts stay on the hash layers and it names what the first
  #   pass names, "Synthetic Depot" among them. (Mutation: without the check
  #   for a writer of the portfolio's account names in flight, it runs on
  #   and releases the name.)
  test "a rename in flight stops the dry run at once, which then releases nothing",
       %{db: db} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Synthetic Rename Target",
        base_currency_code: "EUR"
      })

    fund = %{"name" => "Synthetic Fund R", "isin" => isin("XR", 1), "currency" => "EUR"}
    {:ok, _} = Imports.apply(preview!(history(fund, "10:00")), %{portfolio_id: portfolio.id})

    {:ok, other} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Synthetic Other Cash",
        currency_code: "EUR"
      })

    drifted = preview!(history(fund, "10:30"))
    first = Imports.reimport_counts(drifted, portfolio_id: portfolio.id, dry_run: false)
    assert first.unseen_names == %{cash_accounts: [], depots: ["Synthetic Depot"]}

    assert Imports.reimport_counts(drifted, portfolio_id: portfolio.id).unseen_names ==
             %{cash_accounts: [], depots: []}

    {renamed, counts} =
      LockRace.race!(
        db,
        {fn ->
           Portfolios.update_cash_account(Actor.owner_ui(), other, %{
             name: "Synthetic Other Cash Renamed"
           })
         end, &LockRace.lock?/1},
        fn -> Imports.reimport_counts(drifted, portfolio_id: portfolio.id) end,
        second: :passes
      )

    assert {:ok, %CashAccount{name: "Synthetic Other Cash Renamed"}} = renamed
    assert counts.unseen_names == first.unseen_names
    assert counts.total == first.total
  end

  # User story:
  # As the operator of two databases on one server, a live one and a copy,
  # I want an account written in the copy to leave the live preview alone,
  # so that it does not lose its amounts to a portfolio that only shares the
  # number of mine.
  #
  # Acceptance criteria:
  # - With the account-identity lock of the portfolio's number held in another
  #   database of the server, the dry run runs to its end and states the
  #   amounts. (Mutation: `pg_locks` lists every database's locks, so a check
  #   that does not ask for its own stops the run.)
  test "a writer in another database of the server does not stop the dry run",
       %{portfolio: portfolio} do
    {:ok, elsewhere} =
      Postgrex.start_link(
        Keyword.merge(Repo.config(),
          database: "postgres",
          pool: DBConnection.ConnectionPool,
          pool_size: 1
        )
      )

    preview = preview!(file(2, 1, "XS", 600))

    {:ok, counts} =
      Postgrex.transaction(elsewhere, fn conn ->
        Postgrex.query!(conn, "SELECT pg_advisory_xact_lock($1::int, $2::int)", [
          AccountNames.lock_key(),
          AccountNames.lock_portfolio_key(portfolio.id)
        ])

        Imports.reimport_counts(preview, portfolio_id: portfolio.id)
      end)

    GenServer.stop(elsewhere)

    assert {:ok, _booked} = counts.amounts
  end

  # User story (security review 2026-10-12, H53):
  # As the operator looking at an import preview,
  # I want its dry run to run in a transaction the database itself keeps
  # read-only,
  # so that a write the simulation still sent would be refused, never
  # committed and never held.
  #
  # Acceptance criteria:
  # - Asked from inside the dry run, right after it opens its transaction,
  #   the database answers that the transaction is read-only ("on").
  #   (Mutation: without `SET TRANSACTION READ ONLY` it answers "off".)
  test "the dry run runs in a read-only transaction" do
    me = self()
    handler = "preview-read-only-#{inspect(me)}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        &__MODULE__.ask_read_only/4,
        %{process: me}
      )

    try do
      Imports.reimport_counts(preview!(file(1, 1, "XS", 500)))
    after
      :telemetry.detach(handler)
    end

    assert_received {:transaction_read_only, "on"}
  end

  @doc false
  # Once, on the dry run's first query after it set up its transaction (its
  # check for a writer of the portfolio's account names), asks the database
  # on the same connection whether that transaction is read-only.
  def ask_read_only(_event, _measurements, %{query: query}, %{process: process})
      when is_binary(query) do
    if self() == process and String.contains?(query, "pg_locks") and
         !Process.get(:preview_read_only_asked) do
      Process.put(:preview_read_only_asked, true)
      %{rows: [[mode]]} = Repo.query!("SHOW transaction_read_only")
      send(process, {:transaction_read_only, mode})
    end
  end

  def ask_read_only(_event, _measurements, _metadata, _config), do: :ok

  # --- the dry run's progress ----------------------------------------------------------

  # A pause predicate: past the dry run's `n`th per-row hash check, a query
  # only the run of the apply sends (the first pass reads every row's hashes
  # in one query per table).
  defp after_hash_checks(n) do
    fn metadata ->
      if hash_check?(metadata) do
        count = Process.get(:preview_hash_checks, 0) + 1
        Process.put(:preview_hash_checks, count)
        count == n
      else
        false
      end
    end
  end

  defp hash_check?(%{query: query}) when is_binary(query),
    do: String.starts_with?(query, ~s(SELECT TRUE FROM "transactions"))

  defp hash_check?(_metadata), do: false

  # --- the agent ---------------------------------------------------------------------

  defp api_create_security(isin) do
    security = %{
      "name" => "Unrelated Agent Fund #{isin}",
      "isin" => isin,
      "currency_code" => "EUR"
    }

    api_request(:post, "/api/v1/securities", %{"security" => security}).status
  end

  # User story (#1205, Sprint 21 α7; ADR-0053 A12; the H53 review of the
  # correction's confirm):
  # As the operator who confirms a correction while my agent renames
  # another cash account of the same portfolio,
  # I want the confirm to wait for the rename and correct every line it
  # listed, the one found by its figures too,
  # so that a confirmed correction is never silently cut down to the lines
  # found by their hashes.
  #
  # Acceptance criteria:
  # - K23's world: the sale stored under the old reading (120.00, the
  #   refund 25.00 beside it), its re-export drifted by a minute; the
  #   correction lists it by its figures, with a confirm.
  # - The confirm, raced against a rename of another cash account of the
  #   portfolio that holds the account-identity lock, waits for it, then
  #   corrects the sale: 120.00 → 95.00, Race-Cash 1,120.00; nothing is
  #   listed afterwards.
  test "the correction's confirm waits for a rename in flight and corrects the line found by its figures",
       %{db: db} do
    security = %{"name" => "Race Arbolia Inc.", "isin" => isin("XQ", 1), "currency" => "EUR"}

    sale = fn time ->
      %{
        "type" => "SALE",
        "account" => "Race-Cash",
        "portfolio" => "Race-Depot",
        "date" => "2026-06-15",
        "time" => time,
        "currency" => "EUR",
        "amount" => num("120.00"),
        "shares" => num("10"),
        "security" => security,
        "units" => [
          %{"type" => "FEE", "amount" => num("5.00")},
          %{"type" => "TAX", "amount" => num("-25.00")}
        ]
      }
    end

    history = [
      deposit("Race-Cash", "1100.00", "2026-03-02"),
      purchase({"Race-Depot", "Race-Cash"}, security, {"10", "100.00"}, "2026-03-03", %{
        "time" => "10:00"
      })
    ]

    {portfolio, other, drifted} =
      ScratchDatabase.run(db, fn ->
        {:ok, portfolio} =
          Portfolios.create_portfolio(Actor.owner_ui(), %{
            name: "Synthetic Correction Target",
            base_currency_code: "EUR"
          })

        # As the importer booked it before ADR-0053's amendment: the sale's
        # cash cell whole, priced the old way, the refund beside it.
        stored = preview!(history ++ [sale.("15:30")])

        {:ok, _} = Imports.apply(old_reading(stored), %{portfolio_id: portfolio.id})

        {:ok, other} =
          Portfolios.create_cash_account(Actor.owner_ui(), %{
            portfolio_id: portfolio.id,
            name: "Race-Other",
            currency_code: "EUR"
          })

        drifted = preview!(history ++ [sale.("15:31")])

        assert [%{row: 3, state: :confirm, match: :figures}] =
                 Imports.cash_corrections(drifted, portfolio_id: portfolio.id)

        {portfolio, other, drifted}
      end)

    {{:ok, _renamed}, corrected} =
      LockRace.race!(
        db,
        {fn ->
           Portfolios.update_cash_account(Actor.owner_ui(), other, %{name: "Race-Other 2"})
         end, &LockRace.lock?/1},
        fn ->
          Imports.correct_cash(Imports.correction_actor(), drifted, portfolio_id: portfolio.id)
        end
      )

    assert {:ok, [%{row: 3, match: :figures}]} = corrected

    ScratchDatabase.run(db, fn ->
      cash = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Race-Cash"))

      assert [portfolio_id: portfolio.id]
             |> Ledger.cash_balances()
             |> Map.fetch!(cash.id)
             |> Decimal.equal?(Decimal.new("1120"))

      assert Imports.cash_corrections(drifted, portfolio_id: portfolio.id) == []
    end)
  end

  # --- files -------------------------------------------------------------------------

  @accounts {"Synthetic Depot", "Synthetic Cash"}

  # `buys` purchases, each of its own new security, then `deposits` deposits.
  defp file(buys, deposits, prefix, offset) do
    bought =
      for n <- 1..buys//1 do
        fund = %{
          "name" => "Synthetic Fund #{offset + n}",
          "isin" => isin(prefix, offset + n),
          "currency" => "EUR"
        }

        purchase(@accounts, fund, {"1", "#{100 + n}.25"}, day(~D[2015-01-05], n))
      end

    paid_in =
      for n <- 1..deposits//1 do
        deposit("Synthetic Cash", "#{offset + n}.01", day(~D[2000-01-03], offset + n))
      end

    bought ++ paid_in
  end

  defp day(from, n), do: from |> Date.add(n) |> Date.to_iso8601()

  # A deposit and a purchase of `fund` at `time` (a drifted re-export moves
  # the time).
  defp history(fund, time) do
    [
      deposit("Synthetic Cash", "2000.00", "2026-01-02"),
      purchase(@accounts, fund, {"10", "1000.00"}, "2026-01-15", %{"time" => time})
    ]
  end

  defp preview!(rows), do: rows |> json() |> parse!()
end
