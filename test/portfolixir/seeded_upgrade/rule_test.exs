defmodule Portfolixir.SeededUpgrade.RuleTest do
  # The seeded-upgrade rule (Sprint 17, Lane G-1, #995; widened by #1016): a
  # migration newer than the harness that adds a CHECK, a NOT NULL, a
  # backfill, a UNIQUE index, a foreign key or an exclusion constraint, or
  # changes a column's type, ships with a seeded case. Tagged :seeded_upgrade so
  # the migration-roundtrip job, which runs the cases, enforces it too; it
  # reads source files only.
  use ExUnit.Case, async: true

  alias Portfolixir.ScratchDatabase
  alias Portfolixir.SeededUpgrade.Rule

  @moduletag :seeded_upgrade

  # User story:
  # As the operator upgrading a self-hosted instance,
  # I want every new migration that can trip over the rows my instance holds
  # to have been run over such rows before it ships,
  # so that a release does not stop at boot on data a database migrated from
  # empty never had.
  #
  # Acceptance criteria:
  # - A migration newer than the rule's cutoff that adds a CHECK, a NOT NULL,
  #   a backfill, a UNIQUE index, a foreign key or an exclusion constraint, or
  #   changes a column's type, and that no seeded case covers fails this
  #   test, which names the migration, what it adds and how to add its case.
  # - Migrations up to the cutoff are not listed anywhere; they are older
  #   than the rule.
  test "every migration since the rule that can trip over a legacy row has a seeded case" do
    case Rule.uncovered() do
      [] -> :ok
      uncovered -> flunk(Rule.explain(uncovered))
    end
  end

  test "the cutoff is a migration, so it cannot exempt one by a typo" do
    assert List.keymember?(ScratchDatabase.migration_files(), Rule.since(), 0)
  end

  test "the shipped migrations the rule grew from are read for what they add" do
    # Sprint 16's two catches, and the UNIQUE index the first rule did not see
    # (D-7, #1016). All three are at or below the cutoff, so the rule lists
    # them nowhere; the index's refusal of legacy duplicates is
    # position_target_unique_test.exs's.
    for {version, changes} <- [
          {20_260_925_130_000, [:check, :foreign_key]},
          {20_260_926_121_500, [:check, :backfill]},
          {20_260_925_210_000, [:unique]}
        ] do
      {^version, file} = List.keyfind(ScratchDatabase.migration_files(), version, 0)
      assert file |> File.read!() |> Rule.changes() == changes, file
    end
  end

  test "the message names each migration, what it adds and the version to seed at" do
    message =
      [
        {20_260_926_121_500, "20260926121500_add_author.exs", [:backfill]},
        {20_261_003_120_000, "20261003120000_add_bond.exs", [:unique, :foreign_key, :exclusion]}
      ]
      |> Rule.explain()
      |> String.replace(~r/\s+/, " ")

    assert message =~
             "priv/repo/migrations/20260926121500_add_author.exs -- adds a backfill; " <>
               "seed at 20260926121400, the migration before it"

    assert message =~
             "20261003120000_add_bond.exs -- adds a UNIQUE index and a foreign key and " <>
               "an exclusion constraint; seed at 20260926121500, the migration before it"

    assert message =~
             "a CHECK, a NOT NULL, a backfill, a UNIQUE index, a foreign key, an exclusion " <>
               "constraint or a new type for a column"

    assert message =~ "@tag seeded_upgrade: <the migration's version>"
    assert message =~ "assert migration in upgrade.migrated"
    assert message =~ "Portfolixir.SeededUpgrade.upgrade!"

    # The two places the message sends a reader exist.
    assert message =~ ~s|docs/development/guide.md ("Upgrade migrations over legacy rows")|
    assert File.read!("docs/development/guide.md") =~ "\n## Upgrade migrations over legacy rows\n"
    assert File.exists?("test/portfolixir/seeded_upgrade/sprint16_test.exs")
  end

  # User story (#1016, decided by the Sprint 18 plan's D-7; its review round,
  # Sprint 18 C3):
  # As the operator upgrading a self-hosted instance,
  # I want a migration that adds a UNIQUE index, a foreign key or an
  # exclusion constraint to a table my instance already fills to have run
  # over such rows before it ships, as one that adds a CHECK, a NOT NULL or a
  # backfill does,
  # so that a legacy duplicate or orphan, or a value the column's new type
  # does not hold (the test review, G-129), never stops a release at boot
  # unseen.
  #
  # Acceptance criteria:
  # - On a table the migration does not create, each of the seven counts, in
  #   Ecto or in SQL, in either case, with a quoted name or none, and in SQL
  #   built by interpolation or concatenation.
  # - Built CONCURRENTLY or behind a cleanup step, it still counts: the
  #   cleanup is what the case proves.
  # - The same on a table the migration creates, a plain index, a read, a
  #   comment and prose are none. A false positive costs a seeded case, a miss
  #   a release that does not boot.
  test "a change a legacy row can stop is read from a migration's body" do
    bodies = [
      check: [
        "create constraint(:t, :c, check: \"x > 0\")",
        # A table named by a string or by an expression is still a table the
        # migration did not create.
        ~s|create constraint("t", :c, check: "x > 0")|,
        ~s|create constraint(@table, :c, check: "x > 0")|,
        ~s|execute("ALTER TABLE t ADD CONSTRAINT c CHECK (x > 0)")|,
        ~s|repo().query!("ALTER TABLE t VALIDATE CONSTRAINT c")|,
        # A table constraint is not a column: its NOT NULL is the CHECK's.
        ~s|execute("ALTER TABLE t ADD CONSTRAINT c CHECK (a IS NOT NULL)")|,
        ~s|execute("alter table t add constraint c check (x > 0)")|,
        ~s|execute("alter table t add check (x > 0)")|,
        ~s|execute("alter table t add column x integer check (x > 0)")|,
        ~s|execute("alter table t validate constraint c")|,
        ~S|execute(~s[alter table t add constraint "t x check" check (x > 0)])|
      ],
      not_null: [
        "alter table(:t) do\nadd :c, :string, null: false\nend",
        # timestamps/1 adds two columns Ecto makes NOT NULL unless told otherwise.
        "alter table(:t) do\ntimestamps()\nend",
        "alter table(:t) do\ntimestamps(type: :utc_datetime_usec)\nend",
        "alter table(:t) do\ntimestamps(opts)\nend",
        ~s|execute("ALTER TABLE t ALTER COLUMN c SET NOT NULL")|,
        ~s|execute("ALTER TABLE t ADD COLUMN c text NOT NULL")|,
        ~s|execute("ALTER TABLE t ADD c text NOT NULL DEFAULT ''")|,
        ~s|execute("ALTER TABLE t ADD COLUMN amount numeric(20, 8) NOT NULL DEFAULT 0")|,
        ~S|execute("ALTER TABLE #{@table} ADD COLUMN #{column} text NOT NULL")|,
        ~s|execute("alter table t alter column c set not null")|,
        ~s|execute("alter table t add column c text not null")|
      ],
      backfill: [
        ~s|execute("UPDATE accounts SET former_names = '{}'")|,
        ~s|execute("UPDATE ONLY accounts AS a SET x = 1")|,
        ~s|execute("INSERT INTO buckets (name) SELECT name FROM portfolios")|,
        # The rows read first, then written one by one.
        ~s|repo().query!("INSERT INTO buckets (name) VALUES ($1)", [name])|,
        ~s|execute("INSERT INTO buckets DEFAULT VALUES")|,
        ~s|execute("update accounts set former_names = '{}'")|,
        ~s|execute("update only accounts as a set x = 1")|,
        ~s|execute("insert into buckets (name) select name from portfolios")|,
        ~s|repo().query!("insert into buckets (name) values ($1)", [name])|,
        "repo().update_all(\"t\", set: [x: 1])",
        "repo().insert_all(\"t\", [%{x: 1}])",
        "Portfolixir.Repo.update_all(\"t\", set: [x: 1])",
        "alias Portfolixir.Repo\nRepo.update_all(\"t\", set: [x: 1])",
        # Application code, by its name or by an alias.
        "Portfolixir.Tax.seed_builtin_parameters(repo())",
        "alias Portfolixir.Portfolios.Backfill\nBackfill.run()",
        "alias Portfolixir.Portfolios.{Backfill}\nBackfill.run()",
        "alias Portfolixir.Portfolios.Backfill, as: Fill\nFill.run()",
        # Built by interpolation or concatenation, read as one text.
        ~S|repo().query!("UPDATE #{table} SET #{column} = round(#{column}, 6) WHERE #{column} IS NOT NULL")|,
        "execute(\"\"\"\nUPDATE \#{@table}\n   SET former_names = '{}'\n\"\"\")",
        ~S|execute("INSERT INTO #{table} (name) SELECT name FROM portfolios")|,
        ~S|execute("UPDATE " <> table <> " SET x = 1")|,
        ~S|execute("UPDATE " <> "#{table}" <> " SET x = 1")|
      ],
      unique: [
        "create unique_index(:t, [:a, :b])",
        "create unique_index(:t, :a)",
        "create_if_not_exists unique_index(:t, [:a], where: \"a IS NOT NULL\")",
        "create unique_index(:t, [:a], concurrently: true)",
        "create index(:t, [:a], unique: true)",
        # Behind a cleanup of the duplicates.
        ~s|execute("DELETE FROM t WHERE id NOT IN (SELECT min(id) FROM t GROUP BY a)")\n| <>
          "create unique_index(:t, [:a])",
        ~s|execute("CREATE UNIQUE INDEX t_a_index ON t (a)")|,
        ~s|execute("CREATE UNIQUE INDEX CONCURRENTLY t_a_index ON t (a)")|,
        ~S|repo().query!("CREATE UNIQUE INDEX #{@index} ON t (a) WHERE a IS NOT NULL")|,
        ~s|execute("ALTER TABLE t ADD CONSTRAINT t_a_key UNIQUE (a)")|,
        ~s|execute("ALTER TABLE t ADD UNIQUE (a)")|,
        ~s|execute("ALTER TABLE t ADD UNIQUE NULLS NOT DISTINCT (a)")|,
        ~s|execute("ALTER TABLE t ADD CONSTRAINT t_a_key UNIQUE USING INDEX t_a_index")|,
        ~S|execute(~s[ALTER TABLE t ADD CONSTRAINT "t a key" UNIQUE (a)])|,
        ~s|execute("create unique index t_a_index on t (a)")|,
        ~s|execute("alter table t add constraint t_a_key unique (a)")|,
        ~s|execute("alter table t add unique (a)")|
      ],
      foreign_key: [
        "alter table(:t) do\nadd :owner_id, references(:owners)\nend",
        "alter table(:t) do\nadd_if_not_exists :owner_id, references(:owners)\nend",
        ~s|execute("ALTER TABLE t ADD CONSTRAINT t_owner_fkey FOREIGN KEY (owner_id) REFERENCES owners (id)")|,
        ~s|execute("ALTER TABLE t ADD COLUMN owner_id bigint REFERENCES owners (id)")|,
        ~s|execute("ALTER TABLE t ADD owner_id bigint REFERENCES owners (id)")|,
        ~s|execute("ALTER TABLE t ADD x integer, ADD owner_id bigint REFERENCES owners")|,
        ~s|execute("ALTER TABLE t ADD amount numeric(20, 8) REFERENCES amounts")|,
        ~S|execute(~s[ALTER TABLE "my t" ADD "owner id" bigint REFERENCES owners])|,
        ~s|execute("alter table t add constraint t_owner_fkey foreign key (owner_id) references owners (id)")|,
        ~s|execute("alter table t add column owner_id bigint references owners (id)")|,
        ~s|execute("alter table t add owner_id bigint references owners (id)")|
      ],
      exclusion: [
        ~s|create constraint(:t, :t_no_overlap, exclude: ~s"gist (a WITH =, period WITH &&)")|,
        ~s|execute("ALTER TABLE t ADD CONSTRAINT t_no_overlap EXCLUDE USING gist (a WITH =)")|,
        ~s|execute("alter table t add constraint t_no_overlap exclude using gist (a with =)")|
      ],
      column_type: [
        "alter table(:t) do\nmodify :isin, :string, size: 12\nend",
        # A wider type too, and one for the default's sake.
        "alter table(:t) do\nmodify :url, :string, size: 2048, from: {:string, size: 255}\nend",
        "alter table(:t) do\nmodify :c, :string, default: \"\"\nend",
        # A modify's `from:` is what a rollback restores: no foreign key.
        "alter table(:t) do\nmodify :owner_id, :bigint, from: references(:owners)\nend",
        ~s|execute("ALTER TABLE t ALTER COLUMN isin TYPE varchar(12)")|,
        ~s|execute("ALTER TABLE t ALTER isin SET DATA TYPE varchar(12)")|,
        ~s|execute("ALTER TABLE t ALTER COLUMN type TYPE varchar(12)")|,
        ~S|execute("ALTER TABLE #{@table} ALTER COLUMN #{column} TYPE varchar(12)")|,
        ~s|execute("alter table t alter column isin type varchar(12) using left(isin, 12)")|
      ]
    ]

    # A modify writes its type whatever else it is for.
    modified = [
      {[:not_null, :column_type], ["alter table(:t) do\nmodify :c, :string, null: false\nend"]},
      {[:foreign_key, :column_type],
       [
         "alter table(:t) do\nmodify :owner_id, references(:owners, on_delete: :restrict)\nend",
         "alter table(:t) do\nmodify :owner_id, references(:owners), from: :bigint\nend"
       ]}
    ]

    rows = Enum.map(bodies, fn {change, bodies} -> {[change], bodies} end) ++ modified
    assert Enum.flat_map(rows, fn {changes, bodies} -> misread(bodies, changes) end) == []
  end

  test "a body that adds none of them is read as none" do
    bodies = [
      # A table the migration creates holds no legacy row.
      "create table(:t) do\nadd :c, :string, null: false\nend\n" <>
        "create constraint(:t, :c, check: \"c <> ''\")",
      "create table(:t) do\nadd :c, :string\nend\n" <>
        "alter table(:t) do\nmodify :c, :string, null: false\nend",
      ~s|create table("t") do\nadd :c, :string\nend\ncreate constraint("t", :c, check: "c <> ''")|,
      "create table(:t) do\nadd :c, :string\nend\n" <>
        "alter table(:t) do\nmodify :c, :string, size: 12\nend",
      "create table(:t) do\nadd :c, :string\ntimestamps()\nend",
      "create table(:t) do\nadd :a, :string\nend\ncreate unique_index(:t, [:a])",
      "create table(:t) do\nadd :a, :string\nend\ncreate index(:t, [:a], unique: true)",
      "create table(:t) do\nadd :owner_id, references(:owners)\nend",
      "create table(:t) do\nadd :a, :string\nend\n" <>
        "alter table(:t) do\nadd :owner_id, references(:owners)\nend",
      "create table(:t) do\nadd :a, :string\nend\n" <>
        ~s|create constraint(:t, :t_no_overlap, exclude: ~s"gist (a WITH =)")|,
      # A column that may be null, a plain index, a drop.
      "alter table(:t) do\nadd :c, :string\nend",
      "alter table(:t) do\ntimestamps(null: true)\nend",
      "create index(:t, [:a])",
      "create index(:t, :a)",
      "create index(:t, [:a], concurrently: true)",
      "drop unique_index(:t, [:a])",
      ~s|execute("DROP INDEX IF EXISTS t_a_index")|,
      ~s|execute("CREATE TRIGGER t_guard BEFORE UPDATE ON t FOR EACH ROW EXECUTE FUNCTION f()")|,
      ~s|execute("ALTER TABLE t ALTER COLUMN type SET DEFAULT 'buy'")|,
      # The type a remove names is what a rollback restores: no foreign key.
      "alter table(:t) do\nremove :owner_id, references(:owners)\nend",
      "alter table(:t) do\nremove_if_exists :owner_id, references(:owners)\nend",
      # A read.
      ~s|repo().query!("SELECT count(*) FROM t WHERE x IS NULL")|,
      ~S|repo().query!("SELECT count(*) FROM #{table} WHERE #{column} IS NULL")|,
      "Portfolixir.Repo.query!(\"SELECT 1\")",
      "alias Portfolixir.Repo\nRepo.query!(\"SELECT 1\")",
      # Code that is no write.
      "Map.update(%{}, :a, 1, & &1)",
      "alias Ecto.{Changeset, Multi}\nMulti.new()",
      ~S|"prefix_" <> name|,
      # Prose and comments.
      "# CHECK (x > 0), then UPDATE t SET x = 1 -- a comment only\n:ok",
      "Logger.warning(\"the kind check (ADR-0050) found a row\")",
      ~S|Logger.warning("updated #{count} rows; set the #{name} by hand")|,
      ~s|Logger.info("add check (ADR-0050) by hand")|,
      ~s|Logger.info("update the set of rows by hand")|,
      ~s|Logger.info("insert into the list by hand")|,
      ~s|Logger.info("alter the type by hand")|,
      ~s|Logger.info("add a note where the value is not null")|,
      ~s|Logger.info("add unique names first")|,
      ~s|Logger.info("a foreign key is dropped first")|,
      ~s|Logger.info("add the references to the note")|
    ]

    assert misread(bodies, []) == []

    documented = """
    defmodule Portfolixir.Repo.Migrations.Documented do
      @moduledoc "Adds CHECK (x > 0) and runs UPDATE t SET x = 1 -- in prose only."
      use Ecto.Migration

      @doc "INSERT INTO t SELECT 1, in prose only."
      def up, do: execute("CREATE INDEX t_x_index ON t (x)")
    end
    """

    assert Rule.changes(documented) == []
  end

  # A tag covers its migration only on a test that runs and asserts that the
  # migration ran over its seed: not in a comment (#1022), not on a skipped
  # test, and not where nothing asks whether the upgrade reached it (the test
  # review, G-127).
  test "a tag counts only on a test that runs and holds its upgrade to it" do
    held = "assert migration in upgrade.migrated"

    for {what, source, versions} <- [
          {"asserted in the migrated ones", tagged("@tag seeded_upgrade: 7", held), [7]},
          {"asserted as the one",
           tagged("@tag seeded_upgrade: 7", "assert upgrade.migrated == [migration]"), [7]},
          {"asserted as the list",
           tagged("@tag seeded_upgrade: [7, 8]", "assert upgrade.migrated == migration"), [7, 8]},
          {"asserted of each in the list",
           tagged("@tag seeded_upgrade: [7, 8]", "assert migration -- upgrade.migrated == []"),
           [7, 8]},
          {"asserted that some of the list are missing",
           tagged("@tag seeded_upgrade: [7, 8]", "assert migration -- upgrade.migrated == [8]"),
           []},
          {"in a describe block",
           "describe \"the upgrade\" do\n#{tagged("@tag seeded_upgrade: 7", held)}\nend", [7]},
          {"after a tag of another test",
           "@tag seeded_upgrade: 6\ntest \"six\" do\n:ok\nend\n" <>
             tagged("@tag seeded_upgrade: 7", held), [7]},
          {"not asserted", tagged("@tag seeded_upgrade: 7", "assert upgrade.log == \"\""), []},
          {"asserted of a version written there",
           tagged("@tag seeded_upgrade: 7", "assert 8 in upgrade.migrated"), []},
          {"asserted in a comment", tagged("@tag seeded_upgrade: 7", "# #{held}\n:ok"), []},
          {"tagged in a comment", tagged("# @tag seeded_upgrade: 7", held), []},
          {"skipped", tagged("@tag :skip\n@tag seeded_upgrade: 7", held), []},
          {"skipped with a reason", tagged("@tag seeded_upgrade: 7, skip: \"slow\"", held), []},
          {"skipped with its module",
           "@moduletag :skip\ndescribe \"the upgrade\" do\n#{tagged("@tag seeded_upgrade: 7", held)}\nend",
           []},
          {"skipped with its describe block",
           "describe \"the upgrade\" do\n@describetag :skip\n#{tagged("@tag seeded_upgrade: 7", held)}\nend",
           []}
        ] do
      dir =
        folder!(%{"case_test.exs" => "defmodule CaseTest do\nuse ExUnit.Case\n#{source}\nend"})

      assert {what, Rule.covered_versions(Path.join(dir, "*_test.exs"))} ==
               {what, MapSet.new(versions)}
    end
  end

  describe "the rule over a migrations directory of its own" do
    setup do
      migrations =
        for {file, body} <- [
              {"20990101000001_create_rule_widgets.exs",
               "create table(:rule_widgets) do\nadd :size, :integer, null: false\nend"},
              {"20990101000002_bound_rule_widgets.exs",
               "create constraint(:rule_widgets, :size_check, check: \"size > 0\")\n" <>
                 "alter table(:rule_widgets) do\nmodify :size, :integer, null: false\nend"},
              {"20990101000003_fill_rule_widgets.exs",
               ~s|execute("UPDATE rule_widgets SET size = 1 WHERE size IS NULL")|},
              {"20990101000004_index_rule_widgets.exs", "create index(:rule_widgets, [:size])"}
            ],
            into: %{},
            do: {file, migration(body)}

      # A seeded case that names the backfill.
      seeded =
        tagged("@tag seeded_upgrade: 20_990_101_000_003", "assert migration in upgrade.migrated")

      %{dir: folder!(Map.put(migrations, "test/rule_widgets_test.exs", seeded))}
    end

    test "it lists each newer risky migration no tag names, and nothing else", %{dir: dir} do
      opts = [
        migrations: dir,
        since: 20_990_101_000_001,
        tests: Path.join(dir, "test/*_test.exs")
      ]

      assert Rule.covered_versions(Path.join(dir, "test/*_test.exs")) ==
               MapSet.new([20_990_101_000_003])

      assert [
               {20_990_101_000_002, "20990101000002_bound_rule_widgets.exs",
                [:check, :not_null, :column_type]}
             ] =
               uncovered = Rule.uncovered(opts)

      message = Rule.explain(uncovered, dir)

      assert message =~
               "#{dir}/20990101000002_bound_rule_widgets.exs -- adds a CHECK and a NOT NULL and a " <>
                 "new type for a column; seed at 20990101000001, the migration before it"

      # Older than the cutoff, the same migrations are not listed.
      assert Rule.uncovered(Keyword.put(opts, :since, 20_990_101_000_004)) == []
    end

    test "the first migration of a directory is seeded on an empty database", %{dir: dir} do
      message =
        Rule.explain(
          [{20_990_101_000_001, "20990101000001_create_rule_widgets.exs", [:check]}],
          dir
        )

      assert message =~ "adds a CHECK; seed an empty database, as it is the first migration"
    end
  end

  # A folder with `files`, by their paths in it, removed with the test.
  defp folder!(files) do
    dir =
      Path.join(System.tmp_dir!(), "seeded-upgrade-rule-#{System.unique_integer([:positive])}")

    on_exit(fn -> File.rm_rf!(dir) end)

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    dir
  end

  defp tagged(tag, body),
    do: "#{tag}\ntest \"a case\", %{seeded_upgrade: migration} do\n#{body}\nend"

  # The bodies the rule does not read as `changes`, each with what it reads.
  defp misread(bodies, changes) do
    for body <- bodies, read = Rule.changes(migration(body)), read != changes, do: {body, read}
  end

  defp migration(body) do
    """
    defmodule Portfolixir.Repo.Migrations.Synthetic do
      use Ecto.Migration

      def up do
        #{body}
      end
    end
    """
  end
end
