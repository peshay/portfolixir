defmodule Portfolixir.Invariants.RawJournalWritersTest do
  # #1042, review pass 1. `Portfolixir.Journal` writes `audit_journal`
  # through its schema, and two frozen migration seeds write it as plain SQL
  # naming the journal's columns at their own version (#1015, #1042). This
  # test reads lib/ for every other way to a journal entry, by the table's
  # name or by its schema, and for every other way past the database's check
  # that a write has an actor, so a third writer fails here until someone
  # decides it is a frozen migration seed too.
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @table ~r/\baudit_journal\b/i
  @raw_insert ~r/insert\s+into\s+(?:"?\w+"?\s*\.\s*)?"?audit_journal"?\b/i

  # `{path, what it does with the table} => reason`.
  @table_users %{
    {"lib/portfolixir/journal/entry.ex", :schema} =>
      "the schema Portfolixir.Journal writes and reads its entries through",
    {"lib/portfolixir/tax/builtin_seed.ex", :raw_insert} =>
      "the statutory tax history, frozen to 20260725140000_seed_tax_parameters (#1015)",
    {"lib/portfolixir/buckets/scope_seed.ex", :raw_insert} =>
      "the portfolio scope seed and its rollback, frozen to " <>
        "20260712130000_seed_portfolio_scope_buckets (#1042)",
    {"lib/portfolixir/lifecycle/former_names_backfill.ex", :query} =>
      "reads the renames the journal holds, frozen to its migration's columns"
  }

  @builders %{
    "lib/portfolixir/journal.ex" => "the one module that builds an entry and stores it"
  }

  @actor_setters %{
    "lib/portfolixir/journal.ex" => "record/3 names the actor of the write whose entry it stores",
    "lib/portfolixir/tax/builtin_seed.ex" =>
      "the frozen tax seed names itself around its rows and their entries (#1015)",
    "lib/portfolixir/buckets/scope_seed.ex" =>
      "the frozen scope seed and its rollback name themselves likewise (#1042)"
  }

  # User story:
  # As the maintainer of the audit journal,
  # I want every module that names the journal's table to be listed with what
  # it does there and why,
  # so that no write bypasses `Portfolixir.Journal` unseen, and the only
  # ones that do are code an immutable migration calls at its own version.
  #
  # Acceptance criteria:
  # - Exactly the two frozen migration seeds insert into `audit_journal` with
  #   raw SQL. Any other use of the table's name in code, in a statement or
  #   handed to the repository, fails, naming its file; so does a listed one
  #   that is gone.
  # - Documentation and comments may name it.
  test "the journal's table is named by its schema, two frozen seeds and one listed reader" do
    found = for {path, source} <- sources(), use <- table_uses(source), do: {path, use}
    assert_registry(found, @table_users, "uses of the journal's table")
  end

  # User story:
  # As the operator reading what changed in my records,
  # I want an entry built by the journal alone,
  # so that each one holds the state read under the lock and the actor who wrote.
  #
  # Acceptance criteria:
  # - `Portfolixir.Journal` alone builds an entry of the schema or hands the
  #   schema to the repository; every other module hands its write to
  #   `Journal.record/3`.
  # - Others may match an entry they were given, query the schema with `from`,
  #   name its type and ask for its operations.
  test "no module but the journal builds or stores an entry" do
    found = for {path, source} <- sources(), builds_an_entry?(source), do: path
    assert_registry(found, @builders, "modules that build a journal entry")
  end

  # User story (ADR-0017):
  # As the operator whose database refuses a write that names no actor,
  # I want the journal alone to name one,
  # so that no write satisfies that check and leaves no entry behind.
  #
  # Acceptance criteria:
  # - `Journal.record/3` and the two frozen seeds set the variable the check
  #   reads. Any other module that names it, that sets a database variable by a
  #   name its source does not show, or that switches triggers off, fails.
  # - Another setting under its own name (a time zone, a lock's timeout) is free.
  test "no module but the journal and two frozen seeds names the actor of a write" do
    found = for {path, source} <- sources(), sets_the_actor?(source), do: path
    assert_registry(found, @actor_setters, "modules that name a write's actor to the database")
  end

  test "each way to the journal's table is found, and prose is none" do
    for {body, expected} <- [
          {~s|"INSERT INTO audit_journal (actor_type) VALUES ($1)"|, [:raw_insert]},
          {~s|"insert into audit_journal (actor_type) values ($1)"|, [:raw_insert]},
          {~S|"INSERT INTO \"audit_journal\" (actor_type) VALUES ($1)"|, [:raw_insert]},
          {~S|"INSERT INTO\n  audit_journal\n  (actor_type) VALUES ($1)"|, [:raw_insert]},
          {~s|"INSERT INTO public.audit_journal (actor_type) VALUES ($1)"|, [:raw_insert]},
          {~S|"INSERT INTO #{prefix}.audit_journal (actor_type) VALUES ($1)"|, [:other]},
          {~s|Repo.insert_all("audit_journal", rows)|, [:other]},
          {~S|(table = "audit_journal"; Repo.query!("INSERT INTO #{table} VALUES ($1)"))|,
           [:other]},
          {~s|"DELETE FROM audit_journal"|, [:other]},
          {~s|Repo.all(from(e in "audit_journal", select: e.id))|, [:query]},
          {~s|Repo.insert_all("audit_journal", from(e in "audit_journal"))|, [:query, :other]},
          {~s|"INSERT INTO audit_journal_archive (id) VALUES ($1)"|, []},
          {~s|:ok # INSERT INTO audit_journal|, []}
        ] do
      source = """
      defmodule Attack do
        @moduledoc "Writes `audit_journal`."
        @doc "INSERT INTO audit_journal"
        def f(rows), do: #{body}
      end
      """

      assert Enum.sort(table_uses(source)) == Enum.sort(expected), body
    end
  end

  test "an entry built or stored is found by any name of the schema, one read is not" do
    alias_entry = "alias Portfolixir.Journal.Entry\n  "

    for {body, expected} <- [
          {"def f(a), do: Repo.insert(Portfolixir.Journal.Entry.changeset(a, %{}))", true},
          {alias_entry <> "def f(a), do: %Entry{} |> Entry.changeset(a) |> Repo.insert()", true},
          {alias_entry <> "def f(a), do: Repo.insert(struct(Entry, a))", true},
          {alias_entry <> "def f(entry \\\\ %Entry{}), do: Repo.insert(entry)", true},
          {alias_entry <> "def f(a), do: (entry = %Entry{after: a}; Repo.insert(entry))", true},
          {"alias Portfolixir.Journal\n  def f, do: %Journal.Entry{}", true},
          {"alias Portfolixir.Journal.Entry, as: Row\n  def f(r), do: Repo.insert_all(Row, r)",
           true},
          {"alias Portfolixir.{Journal, Repo}\n  def f(r), do: Repo.insert_all(Journal.Entry, r)",
           true},
          {"alias Portfolixir.Imports.Entry\n  def f(a), do: struct(Entry, a)", false},
          {alias_entry <> "@spec f(Entry.t()) :: atom()\n  def f(%Entry{} = e), do: e.operation",
           false},
          {alias_entry <> "def f(e), do: match?(%Entry{}, e)", false},
          {alias_entry <> "def f(e), do: (case e do %Entry{after: a} -> a end)", false},
          {alias_entry <> "def f(list), do: (for %Entry{} = e <- list, do: e.id)", false},
          {alias_entry <> "def f, do: Repo.all(from(e in Entry, select: e.id))", false},
          {alias_entry <> "def f(e), do: (all = Entry.operations(); e.operation in all)", false}
        ] do
      assert builds_an_entry?("defmodule Attack do\n  #{body}\nend\n") == expected, body
    end
  end

  test "each way past the check for an actor is found, and another setting is none" do
    for {statement, expected} <- [
          {~s|"SELECT set_config('portfolixir.journal_actor', 'x', true)"|, true},
          {~s|"SET LOCAL portfolixir.journal_actor = 'x'"|, true},
          {~s|"SET portfolixir.journal_actor TO 'x'"|, true},
          {~s|"SELECT set_config($1, $2, true)"|, true},
          {~S|"SELECT set_config('#{name}', $1, true)"|, true},
          {~S{"SELECT set_config('portfolixir.' || $1, $2, true)"}, true},
          {~S|"SET LOCAL #{name} = 'x'"|, true},
          {~S|"SET #{name} = 'x'"|, true},
          {~S|"SELECT 1; set portfolixir.#{name} = 'x'"|, true},
          {~s|"SET " <> name <> " = 'x'"|, true},
          {~s|"SET " <> "portfolixir." <> name <> " = 'x'"|, true},
          {~s|["SET ", name, " = 'x'"]|, true},
          {~s|"SET LOCAL session_replication_role = replica"|, true},
          {~s|"ALTER TABLE transactions DISABLE TRIGGER USER"|, true},
          {~s|"SELECT set_config('TimeZone', $1, false)"|, false},
          {~S|"SET LOCAL lock_timeout = '#{wait}'"|, false},
          {~S|"SET lock_timeout = '#{wait}'"|, false},
          {~S|"UPDATE portfolios SET #{name} = $1"|, false},
          {~s|"It is off; set " <> "the switch to turn " <> name <> " on"|, false},
          {~s|"Set targets"|, false},
          {~s|"SELECT 1" # SET LOCAL portfolixir.journal_actor = 'x'|, false}
        ] do
      source = """
      defmodule Attack do
        @moduledoc "Sets `portfolixir.journal_actor` as `set_config($1, $2, true)` does."
        def f(repo, name, values, wait) do
          statement = #{statement}
          repo.query!(statement, values)
        end
      end
      """

      assert sets_the_actor?(source) == expected, statement
    end
  end

  defp sources, do: for(path <- Path.wildcard("lib/**/*.ex"), do: {path, LibSource.read!(path)})

  # What a source does with the journal's table, once for each kind of use.
  defp table_uses(source) do
    if source =~ @table do
      {_tree, uses} =
        source
        |> LibSource.parse!()
        |> Macro.prewalk(&without_documentation/1)
        |> Macro.prewalk([], &read/2)

      Enum.uniq(uses)
    else
      []
    end
  end

  defp read({:schema, _, ["audit_journal" | rest]}, uses), do: {rest, [:schema | uses]}
  defp read({:in, _, [_binding, "audit_journal"]}, uses), do: {:query, [:query | uses]}

  defp read(node, uses) when is_binary(node) or is_atom(node) do
    text = to_string(node)

    cond do
      text =~ @raw_insert -> {node, [:raw_insert | uses]}
      text =~ @table -> {node, [:other | uses]}
      true -> {node, uses}
    end
  end

  defp read(node, uses), do: {node, uses}

  # The variable's name and the two ways to switch triggers off; and a variable
  # set by a name that is bound, joined or interpolated.
  @named ~r/journal_actor|session_replication_role|disable\s+trigger/i
  @unshown ~r/set_config\s*\(\s*(?!'[\w.]+'\s*,)|\bset\s+(?:local|session)\s+[\w.]*$/i
  # The start of a statement, up to what is joined to it.
  @set_open ~r/(?:\A|;)\s*set\s+[\w.]*$/i
  @worth_parsing ~r/#{@named.source}|set_config|\bset\s+(?:local\s|session\s|[\w.]*(?:#\{|"\s*(?:<>|,)))/i

  defp sets_the_actor?(source) do
    source =~ @worth_parsing and
      source
      |> LibSource.parse!()
      |> Macro.prewalk(&without_documentation/1)
      |> LibSource.found?(&names_a_variable?/1)
  end

  # A statement that begins with SET, up to the first part its text does not
  # show, whether interpolated, joined or in a list.
  defp names_a_variable?({operator, _, [_ | _]} = node) when operator in [:<<>>, :<>],
    do: node |> pieces() |> opens_a_set?()

  defp names_a_variable?([text | _] = list) when is_binary(text),
    do: list |> Enum.flat_map(&pieces/1) |> opens_a_set?()

  defp names_a_variable?(node) when is_binary(node) or is_atom(node),
    do: to_string(node) =~ @named or to_string(node) =~ @unshown

  defp names_a_variable?(_node), do: false

  defp opens_a_set?(pieces) do
    :set ==
      Enum.reduce_while(pieces, "", fn piece, text ->
        cond do
          is_binary(piece) -> {:cont, text <> piece}
          text =~ @set_open -> {:halt, :set}
          true -> {:cont, text <> "?"}
        end
      end)
  end

  defp pieces({:<<>>, _, parts}), do: Enum.flat_map(parts, &pieces/1)
  defp pieces({:<>, _, [left, right]}), do: pieces(left) ++ pieces(right)
  defp pieces(piece), do: [piece]

  defp without_documentation({:@, _, [{name, _, [_text]}]})
       when name in [:moduledoc, :doc, :typedoc],
       do: :documentation

  defp without_documentation(node), do: node

  @entry [:Portfolixir, :Journal, :Entry]

  # Whether a source names the schema otherwise than to read an entry.
  defp builds_an_entry?(source) do
    source =~ "Entry" and
      source
      |> SourceAliases.resolve()
      |> Macro.prewalk(&without_reading/1)
      |> LibSource.found?(&match?({:__aliases__, _, @entry}, &1))
  end

  # A node without what only reads an entry: a type; the patterns of a function's
  # head (its defaults stay), a clause, a match or a generator; a query's source;
  # the operations. What is left stands in a list, so that the walk goes on in it.
  defp without_reading({:@, _, [{name, _, _}]}) when name in [:spec, :type, :typep, :callback],
    do: :type

  defp without_reading({kind, _, [head, body]}) when kind in [:def, :defp],
    do: [for({:\\, _, [_name, default]} <- LibSource.nodes(head), do: default), body]

  defp without_reading({:defmodule, _, [_name, body]}), do: [body]
  defp without_reading({:->, _, [_patterns, body]}), do: [body]
  defp without_reading({:<-, _, [_pattern, value]}), do: [value]
  defp without_reading({:=, _, [_pattern, value]}), do: [value]
  defp without_reading({:match?, _, [_pattern, value]}), do: [value]
  defp without_reading({:in, _, [_binding, {:__aliases__, _, @entry}]}), do: :query
  defp without_reading({{:., _, [{:__aliases__, _, @entry}, :operations]}, _, []}), do: :read
  defp without_reading(node), do: node
end
