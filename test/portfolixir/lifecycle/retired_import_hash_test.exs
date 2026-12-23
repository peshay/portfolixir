defmodule Portfolixir.Lifecycle.RetiredImportHashTest do
  # ADR-0050 §1, §3 and §16 invariant 4, its database half (risk-tier:
  # idempotency, ADR-0036). A merge removes rows and retires each one's content
  # hash, so that no re-import books it again: the database refuses a retired
  # hash on a transaction and, the mirror, the retirement of a hash a
  # transaction still holds (#917), and no balance anchor and no split carries
  # a hash at all. Which code writes or retires one is
  # test/invariants/import_hash_writers_test.exs's; that each merge retires its
  # removed rows is the merge tests' (cash_merge_test.exs and its two sisters);
  # the race of a booking with a retirement is in
  # test/portfolixir/lock_race/import_hash_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [under_actor!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.WorldFixtures

  # The import-hash lock both triggers of
  # priv/repo/migrations/20261006120000_refuse_retiring_a_held_import_hash.exs
  # take (#917), the two-key advisory lock (727_209_017, scope), as pg_locks
  # shows it: classid, objid, and objsubid 2 for the two-key form. The scope is
  # 0 in the application; DataCase scopes it to the test's connection, so here
  # it is the backend's process id.
  @import_hash_lock_key 727_209_017

  setup do
    world = WorldFixtures.base_world(cash_name: "Savings")

    {:ok, record} =
      Lifecycle.record_merge(Actor.owner_ui(), %{
        kind: "cash_account",
        source_id: world.cash.id + 1_000_000,
        target_id: world.cash.id,
        portfolio_id: world.portfolio.id,
        source_snapshot: %{"name" => "Savings (old)"},
        manifest: %{},
        plan_digest: "sha256:synthetic-plan"
      })

    Map.put(world, :record, record)
  end

  describe "a hash is live or retired, never both (§16 invariant 4)" do
    # User story:
    # As the operator who merged an obsolete account into its successor,
    # I want an internal transfer the merge removed to stay removed,
    # so that re-importing the export that still carries it never books it
    # again, whichever writer tries.
    #
    # Acceptance criteria:
    # - A raw insert of a transaction carrying a retired hash is refused by
    #   the database (the backstop beside the unique index); so is an update
    #   that would put a retired hash on an existing row.
    test "a raw insert or update carrying a retired hash is refused", world do
      hash = "synthetic-retired-raw"
      {:ok, _retired} = retire(world, hash, 9_000_001)

      assert_raise Postgrex.Error, ~r/retired by a merge/, fn -> book_raw!(world, [hash]) end

      live = book!(world, "synthetic-live", ~D[2026-01-06])

      assert_raise Postgrex.Error, ~r/retired by a merge/, fn ->
        under_actor!(fn ->
          Repo.query!("UPDATE transactions SET import_hash = $1 WHERE id = $2", [hash, live.id])
        end)
      end

      assert Repo.all(from(t in Transaction, select: t.import_hash)) == ["synthetic-live"]
    end

    # User story:
    # As the maintainer of the post-merge re-import contract,
    # I want the database to refuse retiring a hash a live transaction still
    # holds, as it refuses booking a hash a merge retired,
    # so that no writer can retire a booking that is still there.
    #
    # Acceptance criteria:
    # - `Lifecycle.retire_import_hash/2` with a held hash answers a changeset
    #   error on `import_hash`, writes no row and journals nothing. The answer
    #   has no other source than the trigger's refusal.
    test "retiring a held hash answers a changeset error and writes nothing", world do
      held = book!(world, "synthetic-held", ~D[2026-01-05])

      assert {:error, changeset} = retire(world, held.import_hash, held.id)

      assert %{import_hash: ["is still held by a transaction"]} = errors_on(changeset)
      assert Repo.all(RetiredImportHash) == []
      assert Journal.list_entries(resource_type: "retired_import_hash") == []
      assert Repo.get!(Transaction, held.id).import_hash == held.import_hash
    end
  end

  describe "the import-hash lock is one key per transaction (#917, the closing act)" do
    # User story:
    # As the operator importing a Portfolio Performance file of many rows,
    # I want the lock that keeps a booking and a retirement of one hash apart
    # to cost the database one lock-table entry per transaction, however many
    # rows the transaction books,
    # so that a file up to the importer's 100,000-row cap books, and its
    # preview's dry run counts it, without running out the database's shared
    # lock table (a lock per hash ran it out at 11,000 to 15,000 rows).
    #
    # Acceptance criteria:
    # - A transaction that books hashed rows, through the ledger or a raw
    #   insert, holds exactly one advisory lock it did not hold before: the
    #   import-hash lock, keys (727_209_017, scope), in share mode.
    # - A retirement holds the same key in exclusive mode.
    test "a transaction that books many hashed rows holds the one key, shared", world do
      before = advisory_locks()

      for day <- 1..25 do
        book!(world, "synthetic-lock-ledger-#{day}", Date.add(~D[2026-01-01], day))
      end

      book_raw!(world, for(n <- 1..200, do: "synthetic-lock-raw-#{n}"))

      assert MapSet.difference(advisory_locks(), before) |> Enum.to_list() == [
               {import_hash_lock(), "ShareLock"}
             ]
    end

    test "a retirement holds the same key, exclusively", world do
      before = advisory_locks()

      {:ok, _retired} = retire(world, "synthetic-lock-retired", 9_000_001)

      assert MapSet.difference(advisory_locks(), before) |> Enum.to_list() == [
               {import_hash_lock(), "ExclusiveLock"}
             ]
    end
  end

  describe "a balance anchor or a split never carries an import hash (§1, §3)" do
    # User story:
    # As the maintainer of the post-merge re-import contract,
    # I want no balance anchor and no split to hold an import hash,
    # so that the rows a merge removes by declared restatement (§7's folded
    # anchors, §9's collapsed splits) leave no hash that would have to be
    # retired.
    #
    # Acceptance criteria:
    # - `Ledger.create_transaction/3` with `import_hash:` refuses a
    #   `balance_adjustment` and a `split` with a changeset error, which has no
    #   other source than the table's check.
    # - The applier builds a row only for the importable kinds: an entry of
    #   either kind is a reported skip, counted unimportable before the apply,
    #   and never lands as a hashed row.
    test "Ledger.create_transaction/3 refuses a hash on an anchor or a split", world do
      security = WorldFixtures.create_security!(name: "Split Co.", ticker: "SPLT")

      for attrs <- [
            %{
              type: "balance_adjustment",
              cash_account_id: world.cash.id,
              gross_amount: Decimal.new("100")
            },
            %{
              type: "split",
              security_id: security.id,
              split_ratio_numerator: 2,
              split_ratio_denominator: 1
            }
          ] do
        attrs =
          Map.merge(attrs, %{
            portfolio_id: world.portfolio.id,
            currency_code: "EUR",
            date: ~D[2026-01-08]
          })

        # `split_flow: true` passes the ledger's own split refusal (K10), so
        # the database's kind check beneath it is what answers.
        assert {:error, changeset} =
                 Ledger.create_transaction(Actor.import_session(), attrs,
                   import_hash: "synthetic-#{attrs.type}",
                   split_flow: true
                 )

        assert %{import_hash: ["is never set on a balance anchor or a split"]} =
                 errors_on(changeset)
      end

      assert Repo.all(Transaction) == []
    end

    # User story:
    # As an agent editing a booking over the API,
    # I want a re-type of an imported row into an anchor or a split refused on
    # the field I sent,
    # so that the answer names the type I asked for, not an import hash I
    # never set, and no hashed anchor or split appears through an edit.
    #
    # Acceptance criteria:
    # - `Ledger.update_transaction/3` refuses a hashed row's change of type to
    #   `balance_adjustment` or `split` with an error on `type`.
    # - The row keeps its type and its hash.
    test "an imported row is never re-typed into an anchor or a split", world do
      deposit = book!(world, "synthetic-imported-deposit", ~D[2026-01-05])

      for type <- ~w(balance_adjustment split) do
        assert {:error, changeset} =
                 Ledger.update_transaction(Actor.api_token_rw("synthetic-agent"), deposit, %{
                   "type" => type
                 })

        assert "cannot become a balance anchor or a split: the row was imported" in errors_on(
                 changeset
               ).type
      end

      stored = Repo.get!(Transaction, deposit.id)
      assert stored.type == "deposit"
      assert stored.import_hash == "synthetic-imported-deposit"
    end

    test "the applier never lands an anchor or a split as a hashed row", world do
      for kind <- ~w(balance_adjustment split) do
        entry = %Imports.Entry{
          source_row: 1,
          kind: kind,
          date: ~D[2026-01-10],
          currency_code: "EUR",
          gross_amount: Decimal.new("100"),
          fees: Decimal.new("0"),
          taxes: Decimal.new("0"),
          pp_account_name: "Local Cash"
        }

        preview = %Imports.Preview{format: :json, entries: [entry], errors: []}

        # No export carries either kind (the parsers map none to it), so an
        # entry of one is a reported skip — never a row, never a crash.
        assert {:ok, result} = Imports.apply(preview, %{portfolio_id: world.portfolio.id})

        assert result.created_transactions == 0
        assert result.skipped_entries == [%{row: 1, reason: "skipped: #{kind} is never imported"}]
        assert Repo.all(Transaction) == []

        assert Imports.reimport_counts(preview, portfolio_id: world.portfolio.id).total ==
                 %{
                   hash: 0,
                   retired: 0,
                   unimportable: 1,
                   economics: 0,
                   internal_transfer: 0,
                   held_back: 0,
                   new: 0
                 }
      end
    end
  end

  # --- helpers ---------------------------------------------------------------

  defp retire(world, hash, former_id) do
    Lifecycle.retire_import_hash(Actor.owner_ui(), %{
      import_hash: hash,
      former_transaction_id: former_id,
      merge_record_id: world.record.id,
      reason: "internal_transfer"
    })
  end

  # A deposit as the importer books it, with its content hash.
  defp book!(world, hash, date) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.import_session(),
        %{
          type: "deposit",
          portfolio_id: world.portfolio.id,
          cash_account_id: world.cash.id,
          currency_code: "EUR",
          date: date,
          gross_amount: Decimal.new("10")
        },
        import_hash: hash
      )

    tx
  end

  # A deposit for each hash, in one INSERT past the ledger.
  defp book_raw!(world, hashes) do
    under_actor!(fn ->
      Repo.query!(
        """
        INSERT INTO transactions
          (portfolio_id, cash_account_id, type, date, currency_code, gross_amount,
           fees, taxes, import_hash, inserted_at, updated_at)
        SELECT $1, $2, 'deposit', DATE '2026-01-05', 'EUR', 10, 0, 0, hash, now(), now()
        FROM unnest($3::text[]) AS hash
        """,
        [world.portfolio.id, world.cash.id, hashes]
      )
    end)
  end

  # The import-hash lock as pg_locks shows it on this test's connection, whose
  # scope DataCase set to the connection's process id.
  defp import_hash_lock do
    %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
    {@import_hash_lock_key, pid, 2}
  end

  # The advisory locks this connection holds, `{{classid, objid, objsubid},
  # mode}`.
  defp advisory_locks do
    %{rows: rows} =
      Repo.query!("""
      SELECT classid::bigint, objid::bigint, objsubid::integer, mode FROM pg_locks
      WHERE locktype = 'advisory' AND pid = pg_backend_pid()
      """)

    MapSet.new(rows, fn [classid, objid, objsubid, mode] -> {{classid, objid, objsubid}, mode} end)
  end
end
