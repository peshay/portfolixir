defmodule Portfolixir.Journal.AppendOnlyTest do
  # ADR-0017 (risk tier: audit, ADR-0036): what the database itself refuses,
  # whichever code asks: a change to a record that is never rewritten, and a
  # write to a journaled table that names no actor.
  #
  # Not async: a refused TRUNCATE still asks for an ACCESS EXCLUSIVE lock
  # first, which waits for every open transaction on the table (#947), and
  # the guard's cases run outside the SQL sandbox, on the test's own
  # connection.
  use ExUnit.Case, async: false

  import Portfolixir.StoredRows, only: [under_actor!: 1]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.DataCase
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Lifecycle
  alias Portfolixir.Predictions
  alias Portfolixir.Repo

  # User story (ADR-0017; ADR-0044 §3; ADR-0050 §3 and §12; ADR-0055 §2):
  # As the operator who judges the agent by what it wrote,
  # I want a journal entry, a research note, a prediction, a merge record and
  # a retired import hash to be impossible to change or remove, even with raw
  # SQL,
  # so that a thesis is not rewritten after the fact, every call that was made
  # is scored, and a row a merge removed can never be booked again.
  #
  # Acceptance criteria:
  # - An UPDATE, a DELETE and a TRUNCATE of each table raise, naming the table
  #   and the operation, for a write that names its actor too.
  # - The row stays as it was written.
  describe "a record that is never rewritten" do
    setup tags do
      DataCase.setup_sandbox(tags)
      :ok
    end

    test "every append-only table refuses an UPDATE, a DELETE and a TRUNCATE" do
      actor = Actor.api_token_rw("synthetic-agent")
      security = create_security!(name: "Kestrel ETF", ticker: "KST")
      id = to_string(security.id)
      [entry] = Journal.list_entries(resource_type: "security", resource_id: id)

      {:ok, note} =
        Knowledge.append_note(actor, %{
          security_id: security.id,
          author: "agent",
          kind: "evidence",
          body: "a finding that must never vanish",
          source_quality: "primary",
          as_of: ~D[2026-08-01]
        })

      {:ok, prediction} =
        Predictions.create_prediction(actor, %{
          "security_id" => security.id,
          "direction" => "outperform",
          "probability" => "0.70",
          "benchmark" => "rate:0",
          "resolves_on" => Date.to_iso8601(Date.add(Date.utc_today(), 30)),
          "model" => "example-model-1"
        })

      {:ok, merge} =
        Lifecycle.record_merge(actor, %{
          kind: "security",
          source_id: 4_101,
          target_id: security.id,
          source_snapshot: %{"name" => "Kestrel ETF (old)"},
          manifest: %{},
          plan_digest: "sha256:synthetic-plan"
        })

      {:ok, retired} =
        Lifecycle.retire_import_hash(actor, %{
          import_hash: "synthetic-hash-kept",
          former_transaction_id: 4_102,
          merge_record_id: merge.id,
          reason: "internal_transfer"
        })

      # The sandbox never commits, so the deferred check that the retired hash
      # names a merge record is still pending, and PostgreSQL refuses a
      # TRUNCATE with a pending check before any trigger runs. Checked now, the
      # tables stand where a committed merge leaves them.
      Repo.query!("SET CONSTRAINTS ALL IMMEDIATE")

      # Other tables reference the log and the merge records: only a TRUNCATE
      # with CASCADE gets as far as their triggers, the named table's first.
      for {table, row, change, truncated} <- [
            {"audit_journal", entry, "actor_label = 'tampered'", "audit_journal"},
            {"security_notes", note, "body = 'tampered'", "security_notes CASCADE"},
            {"predictions", prediction, "probability = 0.99", "predictions"},
            {"merge_records", merge, "target_id = 1", "merge_records CASCADE"},
            {"retired_import_hashes", retired, "import_hash = 'freed'", "retired_import_hashes"}
          ] do
        stored = Repo.reload!(row)

        for {operation, sql} <- [
              {"UPDATE", "UPDATE #{table} SET #{change} WHERE id = #{row.id}"},
              {"DELETE", "DELETE FROM #{table} WHERE id = #{row.id}"},
              {"TRUNCATE", "TRUNCATE #{truncated}"}
            ] do
          assert refusal(fn -> under_actor!(fn -> Repo.query!(sql) end) end) ==
                   "#{table} is append-only: #{operation} is not permitted"
        end

        assert Repo.reload!(row) == stored, table
      end
    end
  end

  # User story (ADR-0017, architecture amendment 2):
  # As the operator who lets an agent write,
  # I want the database to refuse a write to a journaled table that names no
  # actor,
  # so that no code path can change my records past the journal.
  #
  # These run outside the SQL sandbox, on real commits, as a write does in
  # production: the sandbox's one transaction would keep an actor that a write
  # left standing, and hide a later write that names none.
  describe "the journal-actor guard" do
    # Acceptance criteria:
    # - A bare insert into a journaled table is refused by the guard, before
    #   any other rule of the table is read. `write_actor_test.exs` holds which
    #   tables carry the guard.
    # - The actor of a journaled write ends with that write: a bare write after
    #   it, in the same transaction, is refused as well.
    test "a write that names no actor is refused, also right after one that did" do
      unboxed(fn ->
        for table <- ~w(securities portfolios cash_accounts securities_accounts transactions
                        security_notes predictions merge_records retired_import_hashes) do
          assert refusal(fn -> Repo.query!("INSERT INTO #{table} DEFAULT VALUES") end) =~
                   "write to #{table} requires a journal actor"
        end

        bare_after_journaled = fn ->
          Repo.transaction(fn ->
            security = create_security!(name: "Kestrel ETF", ticker: "KST")
            Repo.query!("UPDATE securities SET name = 'Tampered' WHERE id = $1", [security.id])
            Repo.rollback(:the_bare_write_passed)
          end)
        end

        assert refusal(bare_after_journaled) =~ "write to securities requires a journal actor"
      end)
    end

    # Acceptance criteria:
    # - An actor-first write commits the business row and its one journal entry
    #   together: a security's and a bucket's.
    test "an actor-first write commits the row and its journal entry together" do
      unboxed(fn ->
        marker = "guard_ok_#{System.unique_integer([:positive])}"
        actor = Actor.system_job(marker)

        for {type, create} <- [
              {"security", &Catalog.create_security/2},
              {"bucket", &Buckets.create_bucket/2}
            ] do
          {:ok, row} = create.(actor, %{name: marker, currency_code: "EUR"})

          try do
            assert {type, Repo.reload!(row).name} == {type, marker}
            entries = Journal.list_entries(resource_type: type, resource_id: to_string(row.id))

            assert {type, Enum.map(entries, &{&1.operation, &1.actor_type, &1.actor_label})} ==
                     {type, [{:create, :system_job, marker}]}
          after
            forget!(type, row)
          end
        end
      end)
    end
  end

  defp unboxed(fun), do: Sandbox.unboxed_run(Repo, fun)

  defp refusal(write), do: assert_raise(Postgrex.Error, write).postgres.message

  # The documented escape hatch (`session_replication_role = replica`,
  # ADR-0017) is the only way to take a row out of the journal; each row a
  # test commits leaves by it with its entry, also when the test fails.
  defp forget!(type, %schema{id: id}) do
    {:ok, _} =
      Repo.transaction(fn ->
        Repo.query!("SET LOCAL session_replication_role = replica")
        Repo.query!("DELETE FROM #{schema.__schema__(:source)} WHERE id = $1", [id])

        Repo.query!(
          "DELETE FROM audit_journal WHERE resource_type = $1 AND resource_id = $2",
          [type, to_string(id)]
        )
      end)
  end
end
