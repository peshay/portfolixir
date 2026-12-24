defmodule Portfolixir.Invariants.QuoteWritersTest do
  # ADR-0017 exempts the quote sync from the audit journal, and T-9 (E25 S6)
  # keeps that exemption to two writers: the sync, and the security merge,
  # whose manifest records what it moved and dropped (ADR-0050 §9, §13). An
  # authored quote write is journaled. This test holds which functions of the
  # quote module write, who calls the two outside the journal, and that
  # nobody writes the table around them.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Crashes
  alias Portfolixir.Journal
  alias Portfolixir.LibSource
  alias Portfolixir.Lifecycle.SecurityMerge
  alias Portfolixir.Repo
  alias Portfolixir.SourceAliases

  @schema_source "lib/portfolixir/catalog/quote.ex"
  @quotes_source "lib/portfolixir/catalog/quotes.ex"

  # Each writer outside the journal, and the one module it is for.
  @unjournaled %{upsert_many: [QuoteSync], merge_gap_fill: [SecurityMerge]}

  # The functions that read closes and rewrite a stored row that is no quote:
  # a crash window is found in the closes, and its name is what is written.
  @rewrites_no_quote [
    {Crashes, :manual_window_from_name},
    {Crashes, :name_window},
    {Crashes, :put_window}
  ]

  @quote_path [:Portfolixir, :Catalog, :Quote]
  @quotes_path [:Portfolixir, :Catalog, :Quotes]

  @rewrites ~w(update update! delete delete! insert_or_update insert_or_update!)a
  @writes ~w(insert_all delete_all update_all insert insert!)a ++ @rewrites
  @changes ~w(cast change put_change force_change)a

  # Elixir's own containers, whose `delete` and `update!` write nothing.
  @containers [[:Map], [:MapSet], [:Keyword], [:List]]

  # User story:
  # As a maintainer keeping ADR-0017's exemption narrow,
  # I want each writer of quotes outside the journal known by name and called
  # by the one module it is for, and no other module writing a quote at all,
  # so that no authored path can write a quote without a trace.
  #
  # Acceptance criteria:
  # - Of the quote module's public functions, those that write are exactly the
  #   four below, and the two authored ones reach the journal.
  # - In the compiled call graph only the sync calls `Quotes.upsert_many`, and
  #   only the security merge calls `Quotes.merge_gap_fill`, in any arity and
  #   however the caller aliases or imports them; no other source hands them
  #   on by name. The demo seeds, which are not compiled, name neither.
  # - No other function that reads quotes updates or deletes a stored row, but
  #   those named above with the row they rewrite.
  # - No file in lib/ or the seeds but the quote module itself writes the
  #   quote schema or the security_quotes table — by a Repo or Multi write, a
  #   changeset or raw SQL — under any alias (E25 S6 review round, M1).
  test "only the sync and the security merge write quotes outside the journal" do
    calls = calls(Application.app_dir(:portfolixir, "ebin"))

    assert writers(calls, Quotes) == [
             merge_gap_fill: :unjournaled,
             release_manual: :journaled,
             upsert_authored: :journaled,
             upsert_many: :unjournaled
           ]

    # The call graph does not show what a statement in raw SQL does.
    refute writes_in_sql?(LibSource.read!(@quotes_source)),
           "the quote module writes quotes in raw SQL"

    for {writer, modules} <- @unjournaled do
      assert {writer, calls |> callers(writer) |> Enum.map(&elem(&1, 0)) |> Enum.uniq()} ==
               {writer, modules}
    end

    assert rewriters(calls) == @rewrites_no_quote
  end

  test "no source but the quote module's writes the quote table" do
    sources = for path <- lib_files() ++ seed_files(), do: {path, LibSource.read!(path)}

    # The schema's file holds the changeset the quote module writes through.
    assert for({path, source} <- sources, writes_quotes?(source), do: path) ==
             [@schema_source, @quotes_source]

    assert for({path, source} <- sources, names_unjournaled?(source), do: path) ==
             ~w(lib/portfolixir/catalog/quote_sync.ex lib/portfolixir/lifecycle/security_merge.ex)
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
          "alias Portfolixir.Catalog.Quote\ndef drop(%Quote{} = stored), do: Repo.delete(stored)",
          "alias Portfolixir.Catalog.Quote\nquery = from(q in Quote)\nrepo.delete_all(query)",
          "alias Portfolixir.Catalog.Quote\nimport Ecto.Multi\ndelete_all(multi, :old, Quote)",
          "alias Portfolixir.Catalog.Quote\n@rows Quote\ndef drop, do: Repo.delete_all(@rows)",
          ~s|@table "security_quotes"\ndef store(rows), do: Repo.insert_all(@table, rows)|,
          "stored |> Ecto.Changeset.change(close: close) |> Repo.update()",
          "stored |> change(%{close: close}) |> Repo.update()",
          "stored |> cast(attrs, [:close, :date]) |> Repo.update()",
          "stored |> change() |> put_change(:close, close) |> Repo.update()",
          ~s|Repo.delete_all(from q in "security_quotes")|,
          ~s|Repo.query!("DELETE FROM security_quotes WHERE id = $1", [id])|,
          ~s|Repo.query!("insert into \\"security_quotes\\" (close) values (1)")|
        ] do
      assert writes_quotes?(source), "missed: #{source}"
    end

    for source <- [
          "alias Portfolixir.Catalog.Quote, as: SecurityQuote\n%SecurityQuote{} = q",
          "alias Portfolixir.Catalog.Quote\nQuote |> where(id: ^id) |> Repo.all()",
          "alias Portfolixir.Catalog.Quote\nMap.update!(counts, Quote, &(&1 + 1))",
          "prediction |> Ecto.Changeset.change(anchor: stored.close) |> Repo.update()",
          "Repo.delete_all(Portfolixir.Catalog.Security)",
          ~s|foreign_key_constraint(quote, :id, name: "security_quotes_security_id_fkey")|
        ] do
      refute writes_quotes?(source), "no write: #{source}"
    end

    for source <- [
          "alias Portfolixir.Catalog.Quotes\nQuotes.upsert_many(id, rows)",
          "alias Portfolixir.Catalog\nCatalog.Quotes.merge_gap_fill(from, to, moved, dropped)",
          "alias Portfolixir.Catalog.Quotes\nTask.start(Quotes, :upsert_many, [id, rows])"
        ] do
      assert names_unjournaled?(source), "missed: #{source}"
    end

    refute names_unjournaled?("alias Portfolixir.Catalog.Quotes\nQuotes.latest(id)")
    refute names_unjournaled?("alias Portfolixir.Fx\nFx.upsert_many(rows)")
  end

  # A caller of the quote module in each spelling, and what a quote module with
  # further writers would hold. The graph is read from a module's debug
  # information, which a test run leaves out of what it compiles itself.
  @sample """
  defmodule QuoteWritersSample do
    @compile :debug_info

    import Portfolixir.Catalog.Quotes, only: [upsert_many: 2]

    alias Ecto.Multi
    alias Portfolixir.Catalog.Quotes
    alias Portfolixir.Journal
    alias Portfolixir.Repo

    def two_arguments(id, rows), do: Quotes.upsert_many(id, rows)
    def three_arguments(id, rows), do: Quotes.upsert_many(id, rows, protect_manual: true)
    def imported(id, rows), do: upsert_many(id, rows)
    def captured, do: &Quotes.upsert_many/2
    def later(id, rows), do: fn -> Quotes.upsert_many(id, rows) end
    def applied(id, rows), do: apply(Quotes, :upsert_many, [id, rows])

    def latest(id), do: Quotes.latest(id)
    def remove(id), do: id |> latest() |> remove_row()
    def store(rows), do: rows |> Enum.chunk_every(2) |> Enum.each(&store_chunk/1)

    def replace(actor, rows) do
      Multi.new()
      |> Multi.run(:rows, fn repo, _done -> {:ok, repo.insert_all("rows", rows)} end)
      |> Journal.record(actor, resource_type: "rows", operation: :upsert, source: :rows)
    end

    defp remove_row(row), do: Repo.delete(row)
    defp store_chunk(rows), do: Repo.insert_all("rows", rows)
  end
  """

  @tag :tmp_dir
  test "the call graph shows a writer in every spelling, and one hidden behind others",
       %{tmp_dir: dir} do
    [{sample, beam}] = Code.compile_string(@sample, "sample.ex")
    File.write!(Path.join(dir, "#{sample}.beam"), beam)

    on_exit(fn ->
      :code.delete(sample)
      :code.purge(sample)
    end)

    calls = calls(dir)

    assert callers(calls, :upsert_many) ==
             for(
               name <- ~w(applied captured imported later three_arguments two_arguments)a,
               do: {sample, name}
             )

    assert writers(calls, sample) ==
             [remove: :unjournaled, replace: :journaled, store: :unjournaled]

    assert rewriters(calls) == [{sample, :remove}]
  end

  defp lib_files, do: Path.wildcard("lib/**/*.ex")

  # The scripts under priv/ the app runs but does not compile (the demo
  # seeds); a migration writes the schema, not quotes.
  defp seed_files do
    "priv/**/*.exs"
    |> Path.wildcard()
    |> Enum.reject(&String.starts_with?(&1, "priv/repo/migrations/"))
  end

  # --- the compiled call graph ---------------------------------------------------

  # Each function of the modules compiled into `directory` with the functions
  # it calls, those in its closures among them: an alias or an import resolves
  # at compile time, so none hides a call. A call on a variable, as a Multi's
  # step makes on its `repo`, has `:"$M_EXPR"` for a module.
  defp calls(directory) do
    {:ok, xref} = :xref.start([])

    try do
      :ok = :xref.set_default(xref, warnings: false, verbose: false)
      {:ok, _modules} = :xref.add_directory(xref, to_charlist(directory))
      {:ok, edges} = :xref.q(xref, ~c"E")
      Enum.group_by(edges, &elem(&1, 0), &elem(&1, 1))
    after
      :xref.stop(xref)
    end
  end

  # What a function calls, by itself or through functions of its own module.
  defp reached(calls, {module, _name, _arity} = function, seen \\ MapSet.new()) do
    calls
    |> Map.get(function, [])
    |> Enum.reject(&(&1 in seen))
    |> Enum.reduce(seen, fn called, seen ->
      seen = MapSet.put(seen, called)
      if elem(called, 0) == module, do: reached(calls, called, seen), else: seen
    end)
  end

  # The public functions of `module` that write, and whether each reaches the
  # journal.
  defp writers(calls, module) do
    for {name, arity} <- module.__info__(:functions),
        reached = reached(calls, {module, name, arity}),
        Enum.any?(reached, &writes?(&1, @writes)),
        uniq: true do
      journaled? = Enum.any?(reached, &match?({Journal, :record, _}, &1))
      {name, if(journaled?, do: :journaled, else: :unjournaled)}
    end
  end

  # Without arguments it is a field of that name, read off a variable.
  defp writes?({receiver, name, arity}, writes),
    do: receiver in [Repo, Ecto.Multi, :"$M_EXPR"] and name in writes and arity > 0

  # The functions outside the quote module that call its `writer`.
  defp callers(calls, writer),
    do:
      outside(calls, fn _function, called ->
        Enum.any?(called, &match?({Quotes, ^writer, _}, &1))
      end)

  # The functions outside the quote module that read quotes through it and
  # rewrite a stored row, by themselves or through others of their module.
  defp rewriters(calls) do
    outside(calls, fn function, _called ->
      reached = reached(calls, function)

      Enum.any?(reached, &match?({Quotes, _, _}, &1)) and
        Enum.any?(reached, &writes?(&1, @rewrites))
    end)
  end

  # The test fixtures are compiled into the same directory and left out.
  defp outside(calls, holds?) do
    found =
      for {{module, name, _arity} = function, called} <- calls,
          module != Quotes and holds?.(function, called) and not fixture?(module),
          uniq: true,
          do: {module, name}

    Enum.sort(found)
  end

  defp fixture?(module) do
    module.module_info(:compile)[:source]
    |> to_string()
    |> Path.relative_to_cwd()
    |> String.starts_with?("test/support/")
  end

  # --- the source ------------------------------------------------------------------

  # A file writes quotes when it names them, the schema by whatever alias or
  # the table, and writes anything; when it builds the schema's changeset, or
  # one that sets a `close`, which no other schema has; or when it writes the
  # table in raw SQL.
  defp writes_quotes?(source) do
    tree = tree(source)

    (LibSource.found?(tree, &names_quotes?/1) and LibSource.found?(tree, &write?/1)) or
      LibSource.found?(tree, &changes_quote?/1) or writes_in_sql?(source)
  end

  defp names_quotes?({:__aliases__, _, @quote_path}), do: true
  defp names_quotes?(node), do: node == "security_quotes"

  defp write?({:., _, [{:__aliases__, _, module}, name]}) when name in @writes,
    do: module not in @containers

  defp write?({:., _, [_repo, name]}), do: name in @writes
  defp write?({:import, _, [{:__aliases__, _, [:Ecto, :Multi]} | _only]}), do: true
  defp write?({:import, _, [{:__aliases__, _, [:Portfolixir, :Repo]} | _only]}), do: true
  defp write?(_node), do: false

  defp changes_quote?({{:., _, [{:__aliases__, _, @quote_path}, :changeset]}, _, _args}), do: true

  defp changes_quote?({{:., _, [_changeset, change]}, _, args}) when change in @changes,
    do: sets_close?(args)

  defp changes_quote?({change, _, args}) when change in @changes and is_list(args),
    do: sets_close?(args)

  defp changes_quote?(_node), do: false

  # The field as a key, in a list of fields or as the field of a `put_change`;
  # reading `stored.close` into another field is none.
  defp sets_close?(args) do
    :close in args or
      LibSource.found?(args, fn
        {:close, _value} -> true
        fields when is_list(fields) -> :close in fields
        _node -> false
      end)
  end

  defp writes_in_sql?(source) do
    LibSource.found?(LibSource.parse!(source), &(is_binary(&1) and &1 =~ sql_write()))
  end

  # A call, or a module, function and arguments handed on: the name stands
  # right behind the module.
  defp names_unjournaled?(source) do
    LibSource.found?(tree(source), fn
      {_call, _, [_ | rest] = args} ->
        args
        |> Enum.zip(rest)
        |> Enum.any?(fn
          {{:__aliases__, _, @quotes_path}, name} -> is_map_key(@unjournaled, name)
          _pair -> false
        end)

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
