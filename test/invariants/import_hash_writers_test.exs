defmodule Portfolixir.Invariants.ImportHashWritersTest do
  # ADR-0050 §1, §3 and §16 invariant 4, its static half (risk-tier:
  # idempotency, ADR-0036). A merge removes rows; each removed row's content
  # hash is retired so that no re-import can book the row again (O1), and the
  # database refuses a retired hash on a booking and a held one's retirement
  # (test/portfolixir/lifecycle/retired_import_hash_test.exs). An invariant is
  # swept over every writer of the table, not shown on one path (the Sprint 15
  # lesson), so this test enumerates from the source who writes an
  # `import_hash` and who retires one: a new writer or a new path fails here
  # until its refusal is shown and it is listed.
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @lib_sources Path.wildcard("lib/**/*.ex")

  # Every function that can put an `import_hash` on a row, with the table it
  # writes. The transactions writers are the two ADR-0050 §3 names: the
  # importer's applier and `Ledger.create_transaction/3`'s `import_hash:`
  # option, both through the one changeset that casts the field.
  @expected_writers MapSet.new([
                      {"lib/portfolixir/ledger/transaction.ex", :import_changeset, :casts},
                      {"lib/portfolixir/ledger.ex", :transaction_changeset, :import_changeset},
                      {"lib/portfolixir/imports/applier.ex", :insert_new_transaction,
                       :import_changeset},
                      # The retired-hash table itself, written by merges only.
                      {"lib/portfolixir/lifecycle/retired_import_hash.ex", :changeset, :casts}
                    ])

  # Every function that retires a hash: `MergeWriter.retire_hash/5` is the one
  # caller of `Lifecycle.retire_import_hash/2`, which is the one caller of the
  # retired table's changeset, and the three merges' removals call it.
  @retire_paths MapSet.new([
                  {"lib/portfolixir/lifecycle.ex", :retire_import_hash, :changeset},
                  {"lib/portfolixir/lifecycle/merge_writer.ex", :retire_hash,
                   :retire_import_hash},
                  {"lib/portfolixir/lifecycle/cash_merge.ex", :delete_rows, :retire_hash},
                  {"lib/portfolixir/lifecycle/depot_merge.ex", :delete_rows, :retire_hash},
                  {"lib/portfolixir/lifecycle/security_merge.ex", :delete_rows, :retire_hash}
                ])

  @changeset_writes ~w(put_change force_change change)a
  @bulk_writes ~w(insert_all update_all)a

  # User story:
  # As the maintainer of the post-merge re-import contract,
  # I want every code path that can put an import hash on a row to be known
  # by name,
  # so that the database refusal of a retired hash is shown on each of them
  # and a new writer cannot appear unswept.
  #
  # Acceptance criteria:
  # - The functions that cast `:import_hash`, or call
  #   `Transaction.import_changeset/2`, are exactly the expected set, whether
  #   the cast names the field in place, in a sigil, in an attribute or in a
  #   function of the module.
  # - No code writes `import_hash` through put_change/force_change/change,
  #   an insert_all/update_all, a `%Transaction{}` struct literal or update
  #   naming it, or a raw SQL INSERT or UPDATE; and no code bulk-writes the
  #   transactions table at all (rows built elsewhere could carry a hash): no
  #   function runs a bulk write and names the table, itself or in the
  #   functions of its module it calls, however the call is written.
  test "the writers of import_hash are exactly the two ADR-0050 §3 names and the retired table" do
    found = @lib_sources |> Enum.flat_map(&writers_in/1) |> MapSet.new()

    unexpected = found |> MapSet.difference(@expected_writers) |> Enum.sort()
    gone = @expected_writers |> MapSet.difference(found) |> Enum.sort()

    assert unexpected == [],
           "new writers of import_hash — show the refusal of a retired hash on each, as " <>
             "cash_merge_test.exs does on the ledger's and cash_merge_reimport_test.exs on " <>
             "the importer's, then add it to @expected_writers (ADR-0050 §3):\n" <>
             Enum.map_join(unexpected, "\n", &inspect/1)

    assert gone == [],
           "expected writers no longer found — did they move?\n" <>
             Enum.map_join(gone, "\n", &inspect/1)
  end

  test "no code writes import_hash around the changeset" do
    offenders = Enum.flat_map(@lib_sources, &side_writes_in/1)

    assert offenders == [],
           "import_hash written outside Transaction.import_changeset/2:\n" <>
             Enum.join(offenders, "\n")
  end

  # The sweep must not pass vacuously: it finds a writer in a sample source.
  test "a cast of the hash is found however its fields are listed" do
    for {what, fields, writer?} <- [
          {"a list", "[:amount, :import_hash]", true},
          {"a sigil", "~w(amount import_hash)a", true},
          {"an attribute's sigil", "@hashed", true},
          {"an attribute built on another", "@all", true},
          {"a function of the module", "hashed()", true},
          {"lists put together", "@plain ++ @hashed", true},
          {"the fields without it", "@plain", false}
        ],
        cast <- ["cast(tx, attrs, FIELDS)", "tx |> Ecto.Changeset.cast(attrs, FIELDS)"] do
      source = """
      defmodule Sample do
        @plain ~w(amount type)a
        @hashed ~w(amount import_hash)a
        @all @plain ++ @hashed
        def changeset(tx, attrs), do: #{String.replace(cast, "FIELDS", fields)}
        defp hashed, do: [:type | @hashed]
      end
      """

      found = writers_in_source("sample.ex", source)
      assert found == if(writer?, do: [{"sample.ex", :changeset, :casts}], else: []), what
    end
  end

  test "the source sweep finds a writer and a side write in a sample" do
    sample = """
    defmodule Sample do
      @fields [:name, :import_hash]
      def a(tx), do: Transaction.import_changeset(tx, %{})
      def b(cs), do: put_change(cs, :import_hash, "x")
      def c, do: Repo.query!("UPDATE transactions SET import_hash = $1", ["x"])
      def d(row, attrs), do: row |> cast(attrs, @fields)
      def e(h), do: Repo.insert(%Transaction{type: "deposit", import_hash: h})
      def f(tx, h), do: persist(%Transaction{tx | import_hash: h})
      def g(rows), do: Repo.insert_all(Transaction, rows)
      def h(q), do: Repo.update_all(from(t in "transactions", where: t.id > 0), set: [notes: q])
      def read(%Transaction{import_hash: h}), do: h
    end
    """

    assert [{"sample.ex", :a, :import_changeset}, {"sample.ex", :d, :casts}] =
             "sample.ex" |> writers_in_source(sample) |> Enum.sort()

    offenders = side_writes_in_source("sample.ex", sample)

    # put_change, the raw SQL, the struct literal and the struct update, and
    # the two bulk writes on the table whatever their rows or sets name; the
    # pattern in read/1's head writes nothing.
    assert length(offenders) == 6, Enum.join(offenders, "\n")
    assert Enum.count(offenders, &(&1 =~ "struct")) == 2
    assert Enum.count(offenders, &(&1 =~ ~r/insert_all|update_all/)) == 2
  end

  test "a bulk write of the transactions table is found in each form it takes" do
    for {form, functions} <- [
          {"a journaled Multi",
           """
           def write(actor, rows),
             do: Multi.new() |> Multi.insert_all(:rows, Transaction, rows) |> Journal.record(actor)
           """},
          {"a Multi's query and set",
           """
           def write(ids, set),
             do: Multi.update_all(Multi.new(), :rows, from(t in Transaction, where: t.id in ^ids), set)
           """},
          {"a query piped into the write",
           """
           def write(ids, set),
             do: from(t in Transaction, where: t.id in ^ids) |> Repo.update_all(set)
           """},
          {"a query in a variable",
           """
           def write(ids, set) do
             query = where("transactions", [t], t.id in ^ids)
             Repo.update_all(query, set)
           end
           """},
          {"the repo a transaction hands on",
           """
           def write(rows),
             do: Multi.run(Multi.new(), :rows, fn repo, _ -> {:ok, repo.insert_all(Transaction, rows)} end)
           """},
          {"a schema under another name",
           """
           alias Portfolixir.Ledger.Transaction, as: Row
           def write(rows), do: Repo.insert_all(Row, rows)
           """},
          {"a query of the module's own",
           """
           def write(ids, set), do: ids |> of() |> Repo.update_all(set)
           defp of(ids), do: from(t in Transaction, where: t.id in ^ids)
           """},
          {"a write of the module's own",
           """
           def write(rows), do: store(Transaction, rows)
           defp store(schema, rows), do: Repo.insert_all(schema, rows)
           """}
        ] do
      assert [_one] = side_writes_in_source("sample.ex", "defmodule Sample do\n#{functions}end"),
             form
    end

    reading = """
    defmodule Sample do
      def count(ids), do: Repo.aggregate(from(t in Transaction, where: t.id in ^ids), :count)
      def write(rows), do: Repo.insert_all(Quote, rows)
    end
    """

    assert side_writes_in_source("sample.ex", reading) == []
  end

  # User story:
  # As the maintainer of the post-merge re-import contract,
  # I want the paths that retire a hash known by name,
  # so that each is shown to delete the row before it retires the row's hash,
  # and no writer can retire a booking that is still there.
  #
  # Acceptance criteria:
  # - The callers of the retired table's changeset, of
  #   `Lifecycle.retire_import_hash/2` and of `MergeWriter.retire_hash/5` are
  #   exactly the listed ones.
  test "the paths that retire a hash are exactly the three merges' removals" do
    found = @lib_sources |> Enum.flat_map(&retire_paths_in/1) |> MapSet.new()

    assert found == @retire_paths,
           "the callers of RetiredImportHash.changeset/1, Lifecycle.retire_import_hash/2 " <>
             "and MergeWriter.retire_hash/5 changed — show each new path retiring after " <>
             "its delete, as \"every removed row's hash is retired\" does in " <>
             "cash_merge_test.exs, depot_merge_test.exs and security_merge_test.exs, then " <>
             "list it in @retire_paths:\n" <>
             "new: #{inspect(Enum.sort(MapSet.difference(found, @retire_paths)))}\n" <>
             "gone: #{inspect(Enum.sort(MapSet.difference(@retire_paths, found)))}"
  end

  test "the retire-path sweep finds each kind of call in a sample" do
    sample = """
    defmodule Sample do
      def a(attrs), do: RetiredImportHash.changeset(attrs)
      def b(actor, attrs), do: Portfolixir.Lifecycle.retire_import_hash(actor, attrs)
      def c(actor, row), do: MergeWriter.retire_hash(actor, row, 1, :internal_transfer, nil)
      def d(attrs), do: Other.changeset(attrs)
      def e(attrs), do: changeset(attrs)
    end
    """

    assert retire_paths_in_source("sample.ex", sample) |> Enum.sort() == [
             {"sample.ex", :a, :changeset},
             {"sample.ex", :b, :retire_import_hash},
             {"sample.ex", :c, :retire_hash}
           ]
  end

  test "a retiring function called by its name alone is found where that name is known" do
    for {what, source, found} <- [
          {"a call in its own module",
           "defmodule Portfolixir.Lifecycle do\ndef drop(actor, row), do: retire_import_hash(actor, row)\nend",
           [:retire_import_hash]},
          {"a capture in its own module",
           "defmodule Portfolixir.Lifecycle.MergeWriter do\ndef drop(rows), do: Enum.each(rows, &retire_hash/5)\nend",
           [:retire_hash]},
          {"a call through __MODULE__",
           "defmodule Portfolixir.Lifecycle.MergeWriter do\ndef drop(actor, row), do: __MODULE__.retire_hash(actor, row, 1, :gone, nil)\nend",
           [:retire_hash]},
          {"an import",
           "defmodule Portfolixir.Ledger do\nimport Portfolixir.Lifecycle.MergeWriter\ndef drop(actor, row), do: retire_hash(actor, row, 1, :gone, nil)\nend",
           [:retire_hash]},
          {"another name for the module",
           "defmodule Portfolixir.Ledger do\nalias Portfolixir.Lifecycle, as: Life\ndef drop(actor, row), do: Life.retire_import_hash(actor, row)\nend",
           [:retire_import_hash]},
          {"a function of that name elsewhere",
           "defmodule Portfolixir.Other do\ndef drop(actor, row), do: retire_hash(actor, row)\nend",
           []}
        ] do
      assert retire_paths_in_source("sample.ex", source) ==
               Enum.map(found, &{"sample.ex", :drop, &1}),
             what
    end
  end

  # --- the source sweep -------------------------------------------------------

  defp writers_in(path), do: writers_in_source(path, LibSource.read!(path))

  defp writers_in_source(path, source) do
    ast = SourceAliases.resolve(source)
    by_name = by_name(ast)

    ast
    |> LibSource.defs()
    |> Enum.flat_map(fn {name, _head, body} ->
      calls =
        if calls?(body, :Transaction, :import_changeset, by_name),
          do: [{path, name, :import_changeset}],
          else: []

      casts = if casts_import_hash?(body, ast), do: [{path, name, :casts}], else: []
      calls ++ casts
    end)
    |> Enum.uniq()
  end

  # The calls that retire a hash, by the last segment of the module's name.
  @retire_calls [
    {:RetiredImportHash, :changeset},
    {:Lifecycle, :retire_import_hash},
    {:MergeWriter, :retire_hash}
  ]

  defp retire_paths_in(path), do: retire_paths_in_source(path, LibSource.read!(path))

  # `{path, function, called}` for every function whose body makes one of
  # the calls above.
  defp retire_paths_in_source(path, source) do
    ast = SourceAliases.resolve(source)
    by_name = by_name(ast)

    ast
    |> LibSource.defs()
    |> Enum.flat_map(fn {name, _head, body} ->
      for {module, fun} <- @retire_calls,
          calls?(body, module, fun, by_name),
          do: {path, name, fun}
    end)
    |> Enum.uniq()
  end

  # The modules whose functions a source calls by the function's name alone: its
  # own and those it imports, by the last segment of each name.
  defp by_name(ast) do
    for {form, _, [{:__aliases__, _, segments} | _]} <- LibSource.nodes(ast),
        form in [:defmodule, :import],
        do: List.last(segments)
  end

  # Whether a body calls or captures `module.fun`, by the module's name or, where
  # `by_name` holds the module, by the function's alone.
  defp calls?(body, module, fun, by_name) do
    LibSource.found?(body, fn
      {{:., _, [{:__aliases__, _, segments}, ^fun]}, _, _args} -> List.last(segments) == module
      {{:., _, [{:__MODULE__, _, _}, ^fun]}, _, _args} -> module in by_name
      {^fun, _, args} when is_list(args) -> module in by_name
      {:/, _, [{^fun, _, context}, _arity]} when is_atom(context) -> module in by_name
      _other -> false
    end)
  end

  defp side_writes_in(path), do: side_writes_in_source(path, LibSource.read!(path))

  # A side write: put_change/force_change/change naming `import_hash`; a
  # function's insert_all/update_all naming it, or on the transactions table at
  # all (its rows or its set may be built elsewhere); a raw SQL INSERT or
  # UPDATE naming it; or, inside a function body, a `%Transaction{}` literal or
  # update naming it (a pattern in a function head reads, it does not write).
  defp side_writes_in_source(path, source) do
    ast = SourceAliases.resolve(source)

    {_ast, offenders} =
      Macro.prewalk(ast, [], fn
        {fun, meta, args} = node, acc when fun in @changeset_writes and is_list(args) ->
          {node, maybe_offender(acc, mentions_import_hash?(args), path, meta, fun)}

        {{:., _, [_mod, fun]}, meta, args} = node, acc when fun in @changeset_writes ->
          {node, maybe_offender(acc, mentions_import_hash?(args), path, meta, fun)}

        binary = node, acc when is_binary(binary) ->
          {node, maybe_offender(acc, raw_sql_write?(binary), path, [], :raw_sql)}

        node, acc ->
          {node, acc}
      end)

    struct_writes =
      for {_name, _head, body} <- LibSource.defs(ast),
          {line, :struct} <- transaction_structs(body),
          do: "#{path}:#{line} struct"

    Enum.reverse(offenders) ++ struct_writes ++ bulk_writes(path, ast)
  end

  # Every function that holds a bulk write and comes together with the
  # transactions table, or with the hash, in a function of its module: in its
  # own, in one it calls or in one that calls it.
  defp bulk_writes(path, ast) do
    defs = LibSource.defs(ast)
    named = for {name, _, _} = function <- defs, names_a_booking?(function), uniq: true, do: name

    together =
      for {_, reached} <- LibSource.reaches(ast), Enum.any?(named, &(&1 in reached)), do: reached

    for {name, _head, body} <- defs,
        LibSource.found?(body, &bulk_write?/1),
        Enum.any?(together, &(name in &1)),
        uniq: true,
        do: "#{path}: insert_all or update_all in #{name}"
  end

  defp bulk_write?({{:., _, [_repo, fun]}, _, _args}), do: fun in @bulk_writes
  defp bulk_write?({fun, _, args}) when is_list(args), do: fun in @bulk_writes
  defp bulk_write?(_node), do: false

  defp names_a_booking?({_name, head, body}) do
    LibSource.found?([head, body], fn
      {:__aliases__, _, segments} -> List.last(segments) == :Transaction
      node -> node in ["transactions", :import_hash]
    end)
  end

  defp transaction_structs(body) do
    {_ast, found} =
      Macro.prewalk(body, [], fn
        {:%, meta, [{:__aliases__, _, segments}, {:%{}, _, fields}]} = node, acc ->
          if List.last(segments) == :Transaction and mentions_import_hash?(fields),
            do: {node, [{Keyword.get(meta, :line, "?"), :struct} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp maybe_offender(acc, false, _path, _meta, _what), do: acc

  defp maybe_offender(acc, true, path, meta, what),
    do: ["#{path}:#{Keyword.get(meta, :line, "?")} #{what}" | acc]

  # SQL syntax, not prose: a moduledoc may say "UPDATE" and "import_hash" in
  # one paragraph without writing anything.
  defp raw_sql_write?(string) do
    string =~ ~r/\bINSERT\s+INTO\s+\w+[^;]*\bimport_hash\b/ or
      string =~ ~r/\bUPDATE\s+\w+\s+SET\b[^;]*\bimport_hash\b/
  end

  defp casts_import_hash?(body, ast) do
    LibSource.found?(body, fn
      {:cast, _, [_data, _params, fields | _]} -> lists_import_hash?(fields, ast)
      {:cast, _, [_params, fields | _]} -> lists_import_hash?(fields, ast)
      {{:., _, [_changeset, :cast]}, _, args} -> lists_import_hash?(args, ast)
      _other -> false
    end)
  end

  # A cast's fields name the hash themselves, or in an attribute or a function
  # of the module that they name, or that one names.
  defp lists_import_hash?(fields, ast) do
    attributes = LibSource.attributes(ast)
    functions = Enum.group_by(LibSource.defs(ast), &elem(&1, 0), &elem(&1, 2))
    fields |> named([], Map.merge(functions, attributes)) |> mentions_import_hash?()
  end

  # `tree` and every tree of `sources` it names, directly or through another.
  defp named(tree, seen, sources) do
    names =
      for {name, _, args} <- LibSource.nodes(tree),
          is_atom(args) or args == [],
          is_map_key(sources, name) and name not in seen,
          uniq: true,
          do: name

    [tree | Enum.map(names, &named(sources[&1], names ++ seen, sources))]
  end

  defp mentions_import_hash?(ast) do
    LibSource.found?(ast, fn
      {:sigil_w, _, [{:<<>>, _, [words]}, _modifiers]} -> "import_hash" in String.split(words)
      node -> node == :import_hash
    end)
  end
end
