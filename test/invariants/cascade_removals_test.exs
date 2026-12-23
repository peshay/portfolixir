defmodule Portfolixir.Invariants.CascadeRemovalsTest do
  # E25 S6 (#891), F43 (risk-tier: audit, ADR-0036). A database cascade
  # removes rows the journal never sees: the entry records the parent only.
  # This test reads the real foreign keys from pg_constraint, so a cascading
  # key added later cannot slip past `Portfolixir.Journal.Cascades` — it
  # fails the build until someone names the journaled delete that removes its
  # rows per row first.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.ForeignKeyCatalog
  alias Portfolixir.Journal.Cascades

  # The lib sources and those naming `delete_portfolio`, read once when this
  # file is compiled (every `mix test` run compiles it anew), not inside a
  # test: under load the scan waited on the file server, one call per
  # directory and per file, past the test's 60 s (#1467).
  @lib_sources Path.wildcard("lib/**/*.ex")
  @delete_portfolio_sources for path <- @lib_sources,
                                File.read!(path) =~ "delete_portfolio",
                                do: path

  # User story:
  # As the maintainer of the audit journal,
  # I want every foreign key that deletes or rewrites rows on its own to be
  # listed with the context delete that removes those rows per row, journaled,
  # before the parent goes,
  # so that no delete path records only the parent while the database removes
  # the children silently.
  #
  # Acceptance criteria:
  # - The cascading foreign keys (ON DELETE CASCADE, SET NULL or SET
  #   DEFAULT) are enumerated from pg_constraint, never from a hand-kept list.
  # - Each one, into a journal-armed table or into a scope table (ADR-0018 §5)
  #   whose writers journal, is listed exactly once in
  #   Portfolixir.Journal.Cascades with its table, columns and parent; a
  #   missing, a stale or a reshaped one fails, naming it.
  test "every cascading foreign key is listed once, with its shape, and none is stale" do
    keys = Map.filter(ForeignKeyCatalog.all(), fn {_name, key} -> key.on_delete in ~w(c n d) end)

    ForeignKeyCatalog.assert_declared(
      keys,
      Cascades.cascades(),
      "cascading foreign keys without a per-row journaled removal in " <>
        "Portfolixir.Journal.Cascades (E25 S6, F43)"
    )

    # The two actions the list is about are read as what they are.
    assert keys["portfolio_targets_plan_id_fkey"].on_delete == "c"
    assert keys["buckets_source_portfolio_id_fkey"].on_delete == "n"
  end

  test "every listed removal names a delete that exists, or a parent no path deletes" do
    offenders =
      for %{removed_by: removed_by, constraint: name, basis: basis} <- Cascades.cascades(),
          not valid_removal?(removed_by) or not (is_binary(basis) and basis != ""),
          do: "#{name}: #{inspect(removed_by)}"

    assert offenders == [], "invalid removals:\n" <> Enum.join(offenders, "\n")

    # The one parent listed as never deleted must stay so: a delete path for
    # it would have to remove its children per row first, and be listed.
    for %{removed_by: :no_delete_path, references: "portfolios"} <- Cascades.cascades() do
      Code.ensure_loaded!(Portfolixir.Portfolios)

      for arity <- 0..4,
          do: refute(function_exported?(Portfolixir.Portfolios, :delete_portfolio, arity))

      assert @lib_sources != [], "no lib source found: the scan would pass vacuously"

      assert @delete_portfolio_sources == [],
             "a portfolio delete path exists — list what it removes per row first:\n" <>
               Enum.join(@delete_portfolio_sources, "\n")
    end
  end

  defp valid_removal?(:no_delete_path), do: true

  defp valid_removal?({module, function, arity}) do
    Code.ensure_loaded?(module) and function_exported?(module, function, arity)
  end

  defp valid_removal?(_other), do: false
end
