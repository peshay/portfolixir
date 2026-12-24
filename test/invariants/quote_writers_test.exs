defmodule Portfolixir.Invariants.QuoteWritersTest do
  # ADR-0017 exempts the quote sync from the audit journal, and T-9 (E25 S6)
  # keeps that exemption to two writers: the sync, and the security merge,
  # whose manifest records what it moved and dropped (ADR-0050 §9, §13). An
  # authored quote write is journaled. This test holds who calls the two, and
  # that nobody writes the table around them.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.LibSource
  alias Portfolixir.Lifecycle.SecurityMerge
  alias Portfolixir.SourceAliases

  @quotes_source "lib/portfolixir/catalog/quotes.ex"

  @unjournaled %{upsert_many: [QuoteSync], merge_gap_fill: [SecurityMerge]}

  @quote_path [:Portfolixir, :Catalog, :Quote]
  @quotes_path [:Portfolixir, :Catalog, :Quotes]

  @writes ~w(insert_all delete_all update_all insert insert! update update! delete delete!
             insert_or_update insert_or_update!)a

  # User story:
  # As a maintainer keeping ADR-0017's exemption narrow,
  # I want each writer of quotes outside the journal called by the one module
  # it is for, and no other module writing the quote table at all,
  # so that no authored path can write a quote without a trace.
  #
  # Acceptance criteria:
  # - In the compiled call graph only the sync calls `Quotes.upsert_many`, and
  #   only the security merge calls `Quotes.merge_gap_fill`, in any arity and
  #   however the caller aliases or imports them. The demo seeds, which are
  #   not compiled, call neither.
  # - No file in lib/ or the seeds but the quote module itself writes the
  #   quote schema or the security_quotes table — by a Repo or Multi write, a
  #   changeset of the schema or raw SQL — under any alias (E25 S6 review
  #   round, M1).
  test "only the sync and the security merge write quotes outside the journal" do
    assert callers(Quotes, Map.keys(@unjournaled)) == @unjournaled

    seeds = Enum.map(seed_files(), &{&1, File.read!(&1)})
    lib = for path <- Path.wildcard("lib/**/*.ex"), do: {path, LibSource.read!(path)}

    assert for({path, source} <- seeds, calls_unjournaled?(source), do: path) == []

    assert for({path, source} <- lib ++ seeds, writes_quotes?(source), do: path) ==
             [@quotes_source]
  end

  test "the scan sees a write under any alias and in raw SQL, and no read" do
    for source <- [
          "alias Portfolixir.Catalog.Quote, as: Q\nRepo.insert_all(Q, rows)",
          "alias Portfolixir.Catalog.Quote\nRepo.delete_all(from q in Quote)",
          "alias Portfolixir.Catalog.Quote\nQuote |> where(id: ^id) |> Repo.delete_all()",
          "alias Portfolixir.Catalog.{Quote, Security}\nRepo.update_all(Quote, set: [])",
          "alias Portfolixir.Catalog\nMulti.insert_all(multi, :quotes, Catalog.Quote, rows)",
          "%Portfolixir.Catalog.Quote{} |> Portfolixir.Catalog.Quote.changeset(a) |> store()",
          "alias Portfolixir.Catalog.Quote\n%Quote{close: close} |> Repo.insert!()",
          ~s|Repo.delete_all(from q in "security_quotes")|,
          ~s|Repo.query!("DELETE FROM security_quotes WHERE id = $1", [id])|,
          ~s|Repo.query!("insert into \\"security_quotes\\" (close) values (1)")|
        ] do
      assert writes_quotes?(source), "missed: #{source}"
    end

    for source <- [
          "alias Portfolixir.Catalog.Quote, as: SecurityQuote\n%SecurityQuote{} = q",
          "alias Portfolixir.Catalog.Quote\nQuote |> where(id: ^id) |> Repo.all()",
          ~s|foreign_key_constraint(quote, :id, name: "security_quotes_security_id_fkey")|
        ] do
      refute writes_quotes?(source), "no write: #{source}"
    end

    for source <- [
          "alias Portfolixir.Catalog.Quotes\nQuotes.upsert_many(id, rows)",
          "alias Portfolixir.Catalog\nCatalog.Quotes.merge_gap_fill(from, to, moved, dropped)"
        ] do
      assert calls_unjournaled?(source), "missed: #{source}"
    end

    refute calls_unjournaled?("alias Portfolixir.Catalog.Quotes\nQuotes.latest(id)")
  end

  # The scripts under priv/ the app runs but does not compile (the demo
  # seeds); a migration writes the schema, not quotes.
  defp seed_files do
    "priv/**/*.exs"
    |> Path.wildcard()
    |> Enum.reject(&String.starts_with?(&1, "priv/repo/migrations/"))
  end

  # The other modules of the app that call each of `module`'s `functions`, in
  # any arity, from the compiled call graph: an alias or an import resolves at
  # compile time, so none hides a call. The test fixtures are compiled into
  # the same directory and are left out.
  defp callers(module, functions) do
    {:ok, xref} = :xref.start([])

    try do
      :ok = :xref.set_default(xref, warnings: false, verbose: false)

      {:ok, _modules} =
        :xref.add_directory(xref, to_charlist(Application.app_dir(:portfolixir, "ebin")))

      for function <- functions, into: %{} do
        edges =
          for {^function, arity} <- module.__info__(:functions) do
            {:ok, edges} = :xref.q(xref, ~c"E || '#{module}':#{function}/#{arity}")
            edges
          end

        callers = for {{caller, _, _}, _callee} <- List.flatten(edges), do: caller
        {function, callers |> Enum.uniq() |> List.delete(module) |> Enum.reject(&fixture?/1)}
      end
    after
      :xref.stop(xref)
    end
  end

  defp fixture?(module) do
    module.module_info(:compile)[:source]
    |> to_string()
    |> Path.relative_to_cwd()
    |> String.starts_with?("test/support/")
  end

  # A source writes quotes when it hands the schema, by whatever name the
  # file gives it, or its table to a write, builds the schema's changeset, or
  # names the table in a writing SQL statement.
  defp writes_quotes?(source) do
    LibSource.found?(tree(source), fn
      {{:., _, [{:__aliases__, _, @quote_path}, :changeset]}, _, _args} -> true
      {{:., _, [_repo, write]}, _, args} when write in @writes -> names_quote?(args)
      text when is_binary(text) -> text =~ sql_write()
      _node -> false
    end)
  end

  defp names_quote?(args) do
    LibSource.found?(args, fn
      {:__aliases__, _, @quote_path} -> true
      node -> node == "security_quotes"
    end)
  end

  defp calls_unjournaled?(source) do
    LibSource.found?(tree(source), fn
      {:., _, [{:__aliases__, _, @quotes_path}, function]} ->
        is_map_key(@unjournaled, function)

      _node ->
        false
    end)
  end

  # Every module name written out, every pipe as the call it stands for.
  defp tree(source),
    do: source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)

  defp sql_write do
    ~r/\b(insert\s+into|update|delete\s+from|truncate(\s+table)?)\s+"?security_quotes\b/i
  end
end
