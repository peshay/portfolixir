defmodule Portfolixir.Invariants.LifecycleForeignKeyDispositionsTest do
  # ADR-0050 §14 and §16 invariant 16 (risk-tier: audit, ADR-0036). The
  # lifecycle writers — the merges of ADR-0050 §7 and §9 and the hardened
  # deletes of §11 — act on every row that references a security, a cash
  # account or a depot. This test reads the real foreign keys from the
  # database, so a table added later cannot slip past the map: it would
  # otherwise break every merge (RESTRICT) or lose data silently (CASCADE).
  use Portfolixir.DataCase, async: true

  alias Portfolixir.ForeignKeyCatalog
  alias Portfolixir.Lifecycle.ForeignKeys

  @lifecycle_tables ~w(securities cash_accounts securities_accounts)

  # User story:
  # As the maintainer of the lifecycle merges and deletes,
  # I want every foreign key that points at a security, a cash account or a
  # depot to carry a declared disposition for a merge and one for a delete,
  # so that no reference is ever handled by accident — a new one fails the
  # build until someone decides what a merge and a delete do with it.
  #
  # Acceptance criteria:
  # - The foreign keys are enumerated from pg_constraint, composite ones
  #   included, never from a hand-kept list.
  # - Each appears in the lifecycle module's disposition map exactly once,
  #   with one merge and one delete disposition from the closed vocabularies.
  # - A foreign key missing from the map, listed twice, declared but gone, or
  #   declared with another shape fails, and the failure names it.
  test "every foreign key onto the lifecycle tables has one merge and one delete disposition" do
    ForeignKeyCatalog.assert_declared(
      lifecycle_keys(),
      ForeignKeys.dispositions(),
      "foreign keys onto #{Enum.join(@lifecycle_tables, ", ")} without a declared merge and " <>
        "delete disposition in Portfolixir.Lifecycle.ForeignKeys (ADR-0050 §14)"
    )
  end

  test "every disposition comes from the closed vocabularies" do
    offenders =
      for entry <- ForeignKeys.dispositions(),
          not (entry.merge in ForeignKeys.merge_dispositions() and
                 entry.delete in ForeignKeys.delete_dispositions() and
                 is_binary(entry.basis) and entry.basis != "") do
        "#{entry.constraint}: merge #{inspect(entry.merge)}, delete #{inspect(entry.delete)}, " <>
          "basis #{inspect(entry.basis)}"
      end

    assert offenders == [],
           "dispositions outside the closed vocabularies or without a basis:\n" <>
             Enum.join(offenders, "\n")
  end

  # User story (ADR-0050 §11, §16 invariant 11):
  # As the maintainer of the audit trail,
  # I want no foreign key onto a security, a cash account or a depot to
  # remove or rewrite its referencing rows when that row is deleted,
  # so that no lifecycle path removes a row by cascade — a membership is
  # removed by its journaled writer first, or the database refuses the delete.
  #
  # Acceptance criteria:
  # - Every such foreign key is RESTRICT or NO ACTION: under a `:restrict`
  #   delete disposition the 409 then has a backstop, and a
  #   `:remove_journaled` one is no cascade either. CASCADE, SET NULL and SET
  #   DEFAULT fail, naming the key.
  test "no foreign key onto the lifecycle tables removes a row by cascade" do
    offenders =
      for {name, %{on_delete: action}} <- lifecycle_keys(),
          action not in ["r", "a"],
          do: "#{name}: ON DELETE action #{inspect(action)}"

    assert offenders == [],
           "foreign keys onto the lifecycle tables that act on their own when the row is " <>
             "deleted (ADR-0050 §11):\n" <> Enum.join(offenders, "\n")
  end

  defp lifecycle_keys do
    Map.filter(ForeignKeyCatalog.all(), fn {_name, key} -> key.references in @lifecycle_tables end)
  end
end
