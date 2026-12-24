defmodule Portfolixir.Invariants.IdentityFreezeWritersTest do
  # ADR-0050 §11 first bullet and §16 invariant 15 (risk-tier: money and
  # identity, ADR-0036). The identity-field freezes — a cash account's
  # currency and portfolio binding, a depot's portfolio binding, a security's
  # currency — live in the three schemas' `changeset/2`, "so every writer is
  # covered". That holds only while every writer of the three tables builds
  # its write there. The Sprint 15 lesson: an invariant is swept over every
  # writer of the table, not shown on one path. This test is the sweep's
  # static half — it enumerates the writers from the source, so a new one
  # fails here until it is classified; the dynamic half shows each update
  # writer refused (test/portfolixir/lifecycle/freeze_test.exs, the API and
  # LiveView freeze tests).
  #
  # The same sweep holds ADR-0050 §4's name guard: with no unique index, the
  # guard in the account schemas' `changeset/2` is the single enforcement
  # point of account-name uniqueness, "every writer passes through it". So
  # every schema function that can write `name` runs it, every writer of
  # `former_names` is known and classified, and no code writes either around
  # them.
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @lib_sources Path.wildcard("lib/**/*.ex")

  # {schema, the fields, the guard every function that can write one runs}
  @guards [
    {"lib/portfolixir/portfolios/cash_account.ex", ~w(currency_code portfolio_id), :Freeze},
    {"lib/portfolixir/portfolios/securities_account.ex", ~w(portfolio_id), :Freeze},
    {"lib/portfolixir/catalog/security.ex", ~w(currency_code), :Freeze},
    {"lib/portfolixir/portfolios/cash_account.ex", ~w(name), :AccountNames},
    {"lib/portfolixir/portfolios/securities_account.ex", ~w(name), :AccountNames}
  ]
  @schema_sources for {path, _fields, :Freeze} <- @guards, do: path
  @account_schema_sources for {path, _fields, :AccountNames} <- @guards, do: path

  @schemas ~w(CashAccount SecuritiesAccount Security)a
  @tables ~w(cash_accounts securities_accounts securities)
  @frozen ~w(currency_code portfolio_id)

  # Every function outside the schemas that builds a changeset of one of the
  # three, and why the freeze holds on it:
  #   :insert        — a new row, which nothing can reference yet;
  #   :update        — an update through `changeset/2`, which carries the
  #                    freeze (shown refused in the dynamic half);
  #   :isin_only     — `changeset/2` with an ISIN alone (ADR-0029 §3), so it
  #                    carries the freeze and changes no frozen field;
  #   :logo_only     — `logo_changeset/2`, which writes `attributes` alone;
  #   :former_names_only — `former_names_changeset/2` (ADR-0050 §4), which
  #                    writes `former_names` alone, for the remembered remap,
  #                    the removal and a merge's append of the source's names;
  #   :cash_link_only  — `SecuritiesAccount.reassign_changeset/2` (ADR-0050 §7
  #                    step 5), which writes a depot's `cash_account_id` alone,
  #                    for a cash-account merge re-pointing the source's
  #                    linked depots; no frozen field and no name is cast.
  #   :replay_no_write — `changeset/2` built and applied in memory, never
  #                    handed to a Repo write: the security merge's preview
  #                    replays its writes of the target's identifiers to state
  #                    the asset class the catalog derives (ADR-0050 §9, §16
  #                    invariant 12). The writes it replays go through
  #                    `Catalog.update_security/3` and the ISIN change, both
  #                    classified above, where the freeze runs.
  #   :check_no_write  — `changeset/2` built only to read its errors, never
  #                    handed to a Repo write: the security dialog checks the
  #                    rest of its form in the round a figure was refused
  #                    (#330, closing act on U7, finding 7). The save that
  #                    follows goes through `Catalog.create_security/2` or
  #                    `Catalog.update_security/3`, classified above.
  #   :simulate_no_write — `changeset/2` of a new row, validated and applied
  #                    in memory, never handed to a Repo write: the import
  #                    preview's dry run keeps what the apply would create
  #                    in memory (security review 2026-10-12, H53). The
  #                    apply's own creations go through
  #                    `Catalog.create_security/2`, classified above.
  #   :provider_currency_only — `Security.provider_currency_changeset/3`
  #                    (#1415, Sprint 28 Q3), which writes `provider_currency`
  #                    and `provider_currency_at` alone, the quote sync's
  #                    record of the currency its provider stated; no frozen
  #                    field and no name is changed.
  @expected_writers %{
    {"lib/portfolixir/portfolios.ex", :create_cash_account, "CashAccount.changeset"} => :insert,
    {"lib/portfolixir/portfolios.ex", :update_cash_account, "CashAccount.changeset"} => :update,
    {"lib/portfolixir/portfolios.ex", :create_securities_account, "SecuritiesAccount.changeset"} =>
      :insert,
    {"lib/portfolixir/portfolios.ex", :update_securities_account, "SecuritiesAccount.changeset"} =>
      :update,
    {"lib/portfolixir/catalog.ex", :create_security, "Security.changeset"} => :insert,
    {"lib/portfolixir/catalog.ex", :update_security, "Security.changeset"} => :update,
    {"lib/portfolixir/catalog.ex", :put_logo_attributes, "Security.logo_changeset"} => :logo_only,
    # The logo reconciliation's mark (#933): `logo_file_missing` alone.
    {"lib/portfolixir/catalog.ex", :put_logo_file_mark, "Security.logo_changeset"} => :logo_only,
    # --- Sprint 28 Q3 begin ---
    {"lib/portfolixir/catalog.ex", :put_provider_currency, "Security.provider_currency_changeset"} =>
      :provider_currency_only,
    # --- Sprint 28 Q3 end ---
    {"lib/portfolixir/catalog/identifier_aliases.ex", :write_new_isin, "Security.changeset"} =>
      :isin_only,
    {"lib/portfolixir/lifecycle/account_names.ex", :former_names_changeset,
     "CashAccount.former_names_changeset"} => :former_names_only,
    {"lib/portfolixir/lifecycle/account_names.ex", :former_names_changeset,
     "SecuritiesAccount.former_names_changeset"} => :former_names_only,
    {"lib/portfolixir/lifecycle/merge_writer.ex", :append_former_names,
     "CashAccount.former_names_changeset"} => :former_names_only,
    {"lib/portfolixir/lifecycle/merge_writer.ex", :append_former_names,
     "SecuritiesAccount.former_names_changeset"} => :former_names_only,
    {"lib/portfolixir/lifecycle/merge_writer.ex", :reassign_depot,
     "SecuritiesAccount.reassign_changeset"} => :cash_link_only,
    {"lib/portfolixir/lifecycle/security_merge.ex", :stored_asset_class, "Security.changeset"} =>
      :replay_no_write,
    {"lib/portfolixir/imports/applier.ex", :write_security, "Security.changeset"} =>
      :simulate_no_write,
    # A cash account's or a depot's, whichever schema it is handed. The apply
    # creates both through `Portfolios`, classified above.
    {"lib/portfolixir/imports/applier.ex", :write_account, "schema.changeset"} =>
      :simulate_no_write,
    {"lib/portfolixir_web/live/securities/security_form_dialog.ex", :refuse, "Security.changeset"} =>
      :check_no_write
  }

  # Every other function that writes a row or many and names one of the three
  # schemas or tables, or builds its bulk write from a query of its module that
  # does: what it writes instead of a frozen field or a name.
  @other_writers %{
    {"lib/portfolixir/buckets.ex", :write_position_override} =>
      "the override's own rows, for the depot and the security it is handed",
    {"lib/portfolixir/catalog.ex", :backfill_inferred_asset_classes} =>
      "a security's asset_class alone, for two historical migrations (#1042)",
    {"lib/portfolixir/catalog.ex", :write_asset_class} =>
      "the securities' asset_class and updated_at, the bulk change of the class",
    {"lib/portfolixir/catalog/identifier_aliases.ex", :insert_alias} =>
      "the former ISIN's own row, for the security it is handed (ADR-0029 §3)"
  }

  # Every function that changes a row by fields its source does not show: a
  # frozen field or a name could be among them, so each says whose fields come.
  @changes_handed_in %{
    {"lib/portfolixir/input/blank.ex", :as_null} =>
      "null into fields a tax record's changeset lists, sent as a blank",
    {"lib/portfolixir/knowledge/security_event.ex", :put_closed_set_atom} =>
      "a security event's own closed-set fields",
    {"lib/portfolixir/knowledge/security_event.ex", :put_closed_set_string} =>
      "a security event's own closed-set fields",
    {"lib/portfolixir/knowledge/security_note.ex", :put_closed_set_atom} =>
      "a security note's own closed-set fields",
    {"lib/portfolixir/knowledge/security_note.ex", :put_closed_set_string} =>
      "a security note's own closed-set fields",
    {"lib/portfolixir/ledger/transaction.ex", :put_decimal_default} =>
      "a booking's fees and taxes, zero where none are given",
    {"lib/portfolixir/news/ingest.ex", :add_to_day} => "a feed's counters of one day",
    {"lib/portfolixir/portfolios/policy_rule_version.ex", :put_closed_set_atom} =>
      "a rule version's own closed-set fields",
    {"lib/portfolixir/portfolios/policy_rule_version.ex", :put_closed_set_string} =>
      "a rule version's own closed-set fields"
  }

  @changeset_writes ~w(put_change force_change change)a
  @row_writes ~w(insert insert! insert_or_update insert_or_update! update update!)a
  @bulk_writes ~w(insert_all update_all)a
  @upserts ~w(insert insert! insert_all insert_or_update insert_or_update!)a
  @field_writes ~w(cast put_change force_change change insert_all update_all)a

  @account_schemas ~w(CashAccount SecuritiesAccount)a
  @account_tables ~w(cash_accounts securities_accounts)

  # Every function that can write `former_names` (ADR-0050 §4), and why the
  # name guard holds on it:
  #   :schema_builder — the schemas' `former_names_changeset/2`, called only
  #                     by the writers below;
  #   :rename_rule    — `changeset/2`'s guard forces the list on a rename,
  #                     under the account-identity lock;
  #   :remember_or_removal — the remembered remap and the removal, which hold
  #                     the lock and decide the outcome first;
  #   :backfill       — the one-time migration from the journal, held against
  #                     the guard before it writes (it runs alone, at upgrade);
  #   :merge          — a merge's append of the source's names to the target
  #                     (ADR-0050 §7 step 7, L3): the merge holds the
  #                     account-identity lock it took first, and appends only
  #                     what `AccountNames.merge_names/2` answered after the
  #                     source was deleted — the guard's check, with the
  #                     target's live name, its own former names and every
  #                     name another account carries left out.
  @former_name_writers %{
    {"lib/portfolixir/portfolios/cash_account.ex", :former_names_changeset} => :schema_builder,
    {"lib/portfolixir/portfolios/securities_account.ex", :former_names_changeset} =>
      :schema_builder,
    {"lib/portfolixir/lifecycle/account_names.ex", :guard_rename} => :rename_rule,
    {"lib/portfolixir/lifecycle/account_names.ex", :former_names_changeset} =>
      :remember_or_removal,
    {"lib/portfolixir/lifecycle/former_names_backfill.ex", :write_row} => :backfill,
    {"lib/portfolixir/lifecycle/merge_writer.ex", :append_former_names} => :merge
  }

  # User story:
  # As the maintainer of the identity-field freezes,
  # I want every code path that builds a write of a cash account, a depot or
  # a security to be known by name, with the reason the freeze holds on it,
  # so that a new writer cannot appear around the freeze unswept.
  #
  # Acceptance criteria:
  # - The functions outside the three schemas that call one of their
  #   changeset builders, under whatever alias, or a builder of a schema held
  #   in a variable, are exactly the expected set.
  # - Every update among them goes through `changeset/2`, which carries the
  #   freeze; the only other builder is the logo changeset.
  # - Any other function that writes a row and names one of the three is listed
  #   with what it writes instead, whatever stands in the call.
  # - A function that changes a row by fields its source does not show is
  #   listed with whose they are.
  test "the writers of the three tables are exactly the known, classified set" do
    found =
      @lib_sources
      |> Enum.reject(&(&1 in @schema_sources))
      |> Enum.flat_map(&builder_calls_in/1)
      |> MapSet.new()

    expected = @expected_writers |> Map.keys() |> MapSet.new()
    unexpected = found |> MapSet.difference(expected) |> Enum.sort()
    gone = expected |> MapSet.difference(found) |> Enum.sort()

    assert unexpected == [],
           "new writers of cash_accounts, securities_accounts or securities — classify each " <>
             "in @expected_writers and, if it updates a stored row, show the freeze refusing it " <>
             "(ADR-0050 §11):\n" <> Enum.map_join(unexpected, "\n", &inspect/1)

    assert gone == [],
           "expected writers no longer found — did they move?\n" <>
             Enum.map_join(gone, "\n", &inspect/1)

    for {{_path, _fun, builder}, :update} <- @expected_writers do
      assert builder =~ ~r/\.changeset$/, "#{builder} is an update without the freeze"
    end
  end

  test "every other write beside the three, and every change by fields handed in, is known" do
    builders = for {path, name, _builder} <- Map.keys(@expected_writers), do: {path, name}

    (@lib_sources -- @schema_sources)
    |> Enum.flat_map(&writers_in_source(&1, LibSource.read!(&1)))
    |> Enum.reject(&(&1 in builders))
    |> assert_registry(@other_writers, "writers that name a cash account, a depot or a security")

    @lib_sources
    |> Enum.flat_map(&changes_handed_in(&1, LibSource.read!(&1)))
    |> assert_registry(@changes_handed_in, "changes by fields the source does not show")
  end

  # User story:
  # As the maintainer of the identity-field freezes and of the name guard
  # (ADR-0050 §4),
  # I want every function in the schemas that can put a frozen field or an
  # account's name on a row to run the check of it,
  # so that a second changeset added beside `changeset/2` cannot bypass it.
  #
  # Acceptance criteria:
  # - In each schema, the functions that cast or change a field of @guards are
  #   exactly `changeset/2`, and each pipes into the guard's `validate/1`.
  test "each schema function that can write a guarded field runs its guard" do
    for {path, fields, guard} <- @guards do
      ast = path |> LibSource.read!() |> LibSource.parse!()
      attributes = LibSource.attributes(ast)

      writers =
        for {name, _head, body} <- LibSource.defs(ast),
            writes_frozen?(body, fields, attributes),
            uniq: true,
            do: {name, runs?(body, guard)}

      assert writers == [{:changeset, true}],
             "#{path}: the functions that can write #{Enum.join(fields, ", ")} must be " <>
               "exactly changeset/2, piped into #{guard}.validate/1; found #{inspect(writers)}"
    end
  end

  test "no code writes a frozen field around the changeset" do
    offenders = Enum.flat_map(@lib_sources -- @schema_sources, &side_writes_in/1)

    assert offenders == [],
           "a frozen identity field written outside the schemas' changeset/2 " <>
             "(ADR-0050 §11):\n" <> Enum.join(offenders, "\n")
  end

  # The sweep must not pass vacuously: it finds a writer and each kind of
  # side write in a sample.
  test "the source sweep finds a writer and the side writes in a sample" do
    sample = """
    defmodule Sample do
      def a(s), do: Security.changeset(s, %{})
      def b(s), do: s |> Ecto.Changeset.change(currency_code: "USD") |> Repo.update()
      def c(id), do: from(a in CashAccount, where: a.id == ^id) |> Repo.update_all(set: [portfolio_id: 2])
      def d, do: Repo.query!("UPDATE securities SET currency_code = 'USD'")
      def e(rows), do: Repo.insert_all(Security, rows, on_conflict: {:replace, [:currency_code]})
      def f(params), do: %CashAccount{} |> Ecto.Changeset.cast(params, [:currency_code]) |> Repo.insert()
      def g(id), do: from(a in "cash_accounts", where: a.id == ^id) |> Repo.update_all(set: [currency_code: "USD"])
      def h(rows), do: Repo.insert_all(Security, rows, on_conflict: :replace_all)
      def i(cs), do: Repo.insert(cs, on_conflict: {:replace_all_except, [:id]}, conflict_target: :id, into: SecuritiesAccount)
      @currency ~w(currency_code)a
      def j(%Security{} = row, attrs), do: row |> cast(attrs, [:notes | @currency]) |> Repo.update()
      alias Portfolixir.Portfolios.CashAccount, as: Till
      def k(till, attrs), do: till |> Till.changeset(attrs) |> Repo.update()
      def l(schema, row, attrs), do: row |> schema.changeset(attrs) |> Repo.update()
      def m(schema, rows, names), do: Enum.map(rows, &schema.former_names_changeset(&1, names))
      def n(schema, row, attrs), do: schema |> apply(:changeset, [row, attrs]) |> Repo.update()
      def o(rows, attrs), do: Enum.map(rows, &Note.changeset(&1, attrs))
    end
    """

    # a by name, k under another alias, l to n whichever schema is handed in; o
    # is another table's.
    assert builder_calls_in_source("sample.ex", sample) == [
             {"sample.ex", :a, "Security.changeset"},
             {"sample.ex", :k, "CashAccount.changeset"},
             {"sample.ex", :l, "schema.changeset"},
             {"sample.ex", :m, "schema.former_names_changeset"},
             {"sample.ex", :n, "schema.changeset"}
           ]

    offenders = side_writes_in_source("sample.ex", sample)

    # b's change, c's update_all, d's raw SQL, e's upsert; f's and j's casts
    # outside the schemas, g's schemaless update_all, h's and i's replace-all
    # upserts.
    assert length(offenders) == 9, Enum.join(offenders, "\n")
    assert Enum.any?(offenders, &(&1 =~ "cast"))
    assert Enum.count(offenders, &(&1 =~ "replace_all")) == 2
  end

  # What the two lists above are read by: each write of a stored account,
  # depot or security around its changeset, and the reads and the other
  # tables' writes beside them.
  test "a write beside the three and a change by fields handed in are found in a sample" do
    sample = """
    defmodule Sample do
      alias Portfolixir.Catalog.Security, as: Paper

      def a(actor, %CashAccount{} = account, changes),
        do: Multi.new() |> Multi.update(:account, Ecto.Changeset.change(account, changes)) |> Journal.record(actor)

      def b(id, code),
        do: from(a in CashAccount, where: a.id == ^id, update: [set: [currency_code: ^code]]) |> Repo.update_all([])

      def c(id, changes), do: id |> depot() |> Repo.update_all(changes)
      defp depot(id), do: from(a in "securities_accounts", where: a.id == ^id)
      def d(row), do: Repo.insert_all(Paper, [row], on_conflict: {:replace, Map.keys(row)}, conflict_target: :id)
      def e(row, field, value), do: row |> Changeset.put_change(field, value) |> Repo.update()
      def f(row, attrs, fields), do: row |> cast(attrs, fields) |> Repo.update()
      def g(id), do: Repo.get(CashAccount, id)
      def h(actor, attrs), do: Multi.new() |> Multi.insert(:note, Note.changeset(%Note{}, attrs)) |> Journal.record(actor)
      def i(row), do: row |> Ecto.Changeset.change(%{notes: nil}) |> Ecto.Changeset.change()
      def j(row, attrs), do: cast(row, attrs, [:notes | @more])
      @more ~w(comment)a
      def k(%Paper{} = row), do: Repo.transaction(fn repo -> repo.update!(renamed(row)) end)
      def l(actor, name), do: Multi.new() |> Multi.insert(:account, %CashAccount{name: name}) |> Journal.record(actor)
    end
    """

    assert writers_in_source("sample.ex", sample) ==
             for(name <- ~w(a b c d k l)a, do: {"sample.ex", name})

    assert changes_handed_in("sample.ex", sample) ==
             for(name <- ~w(a e f)a, do: {"sample.ex", name})

    assert ["sample.ex:8 update_all"] = side_writes_in_source("sample.ex", sample)
  end

  # --- Sprint 28 Q begin ---
  # The quote provider's stated currency (#1415): `provider_currency` and
  # `provider_currency_at`, written only through
  # `Security.provider_currency_changeset/3`, inside
  # `Catalog.put_provider_currency/4`. Every caller of that function, and
  # why it may set what a provider stated (closing act, QA2):
  #   :quote_sync — the quote sync's record of what its provider stated, as
  #                 the system job `quote_sync` (B5), a refused answer's too;
  #   :merge_carry — a security merge carrying the source's stored value and
  #                 its time onto a target that has none, under the merge's
  #                 actor, because the source's quotes move with it (QA1).
  @provider_currency_callers %{
    {"lib/portfolixir/catalog/quote_sync.ex", :keep_provider_currency} => :quote_sync,
    {"lib/portfolixir/lifecycle/security_merge.ex", :carry_provider_currency} => :merge_carry
  }

  # The one function that may name either column in a write.
  @provider_currency_builders [
    {"lib/portfolixir/catalog/security.ex", :provider_currency_changeset}
  ]

  @provider_currency_columns ~w(provider_currency provider_currency_at)

  # User story (closing act, QA2):
  # As the maintainer of the provider-currency column,
  # I want every caller of `Catalog.put_provider_currency/4` and every write
  # naming `provider_currency` or `provider_currency_at` known by name,
  # so that no API controller, import or second job can set what a provider
  # stated under another actor without a reviewer reading it.
  #
  # Acceptance criteria:
  # - The functions calling `put_provider_currency` are exactly the
  #   classified callers.
  # - The functions whose change, put_change, force_change, cast, update_all
  #   or insert_all names either column (a module attribute's list
  #   included) are exactly the registered builder, and no raw SQL UPDATE of
  #   securities sets either.
  test "the provider currency's callers and writers are exactly the classified set" do
    callers = @lib_sources |> Enum.flat_map(&provider_currency_callers_in/1) |> MapSet.new()
    expected = @provider_currency_callers |> Map.keys() |> MapSet.new()

    assert MapSet.difference(callers, expected) |> Enum.sort() == [],
           "new callers of Catalog.put_provider_currency/4 — classify each in " <>
             "@provider_currency_callers with the reason it may set what a provider stated"

    assert MapSet.difference(expected, callers) |> Enum.sort() == [],
           "classified callers of put_provider_currency no longer found — did they move?"

    writers = Enum.flat_map(@lib_sources, &provider_currency_writes_in/1)

    assert Enum.sort(writers) == Enum.sort(@provider_currency_builders),
           "provider_currency written outside Security.provider_currency_changeset/3 " <>
             "(#1415):\n" <> Enum.map_join(writers, "\n", &inspect/1)
  end

  test "the provider-currency sweep finds each kind of offender in a sample" do
    sample = """
    defmodule Sample do
      @fields [:name, :provider_currency]
      def a(actor, s), do: Catalog.put_provider_currency(actor, s, "USD", DateTime.utc_now())
      def b(s), do: s |> Ecto.Changeset.change(provider_currency: "USD") |> Repo.update()
      def c(cs), do: Changeset.put_change(cs, :provider_currency_at, nil)
      def d(cs), do: force_change(cs, :provider_currency, "USD")
      def e(s, p), do: Ecto.Changeset.cast(s, p, [:name, :provider_currency])
      def f(s, p), do: cast(s, p, @fields)
      def g(id), do: from(s in Security, where: s.id == ^id) |> Repo.update_all(set: [provider_currency_at: nil])
      def h(rows), do: Repo.insert_all(Security, rows, on_conflict: {:replace, [:provider_currency]})
      def i, do: Repo.query!("UPDATE securities SET provider_currency = 'USD'")
      def j(s), do: Ecto.Changeset.change(s, name: "provider_currency")
      def k(s), do: s.provider_currency
    end
    """

    assert provider_currency_callers_in_source("sample.ex", sample) == [{"sample.ex", :a}]

    # b to i write a column (i as raw SQL); j writes a name whose value only
    # spells it, k reads it.
    assert provider_currency_writes_in_source("sample.ex", sample) ==
             Enum.map(~w(b c d e f g h)a, &{"sample.ex", &1}) ++ [{"sample.ex", :raw_sql}]
  end

  # --- Sprint 28 Q end ---

  # User story:
  # As the maintainer of the name guard (ADR-0050 §4),
  # I want every code path that can write an account's name or its former
  # names to be known (@guards holds the schemas' own functions),
  # so that a new writer cannot give two accounts one name, or one former
  # name to two accounts, where no unique index would stop it.
  #
  # Acceptance criteria:
  # - The functions that write `former_names` are exactly the classified set.
  # - No code writes `name` or `former_names` of an account around them: no
  #   change, cast, bulk write or raw SQL naming them outside the schemas and
  #   the classified writers.
  test "the writers of former_names are exactly the known, classified set" do
    found = @lib_sources |> Enum.flat_map(&former_name_writers_in/1) |> MapSet.new()
    expected = @former_name_writers |> Map.keys() |> MapSet.new()

    assert MapSet.difference(found, expected) |> Enum.sort() == [],
           "new writers of former_names — classify each in @former_name_writers with the " <>
             "reason the name guard holds on it (ADR-0050 §4)"

    assert MapSet.difference(expected, found) |> Enum.sort() == [],
           "expected writers of former_names no longer found — did they move?"
  end

  test "no code writes an account's name around the changeset" do
    offenders =
      @lib_sources
      |> Kernel.--(@account_schema_sources)
      |> Enum.flat_map(&name_side_writes_in/1)

    assert offenders == [],
           "an account's name written outside its changeset/2 (ADR-0050 §4):\n" <>
             Enum.join(offenders, "\n")
  end

  test "the name sweeps find their writers in a sample" do
    sample = """
    defmodule Sample do
      def a(acc, names), do: Ecto.Changeset.change(acc, former_names: names)
      def b(cs, names), do: Changeset.force_change(cs, :former_names, names)
      def c(acc, names), do: CashAccount.former_names_changeset(acc, names)
      def d(id), do: from(a in "securities_accounts", where: a.id == ^id) |> Repo.update_all(set: [former_names: []])
      def e(%CashAccount{} = acc), do: acc |> Ecto.Changeset.change(name: "Other") |> Repo.update()
      def f(id), do: from(a in CashAccount, where: a.id == ^id) |> Repo.update_all(set: [name: "X"])
      def g, do: Repo.query!("UPDATE securities_accounts SET name = 'X'")
      def h(category), do: category |> Ecto.Changeset.change(name: "Core") |> Repo.update()
      def i(%CashAccount{} = acc, name), do: Changeset.force_change(acc, :notes, name)
      def j(schema, acc, names), do: acc |> schema.former_names_changeset(names) |> Repo.update()
    end
    """

    assert "sample.ex"
           |> former_name_writers_in_source(sample)
           |> Enum.map(&elem(&1, 1))
           |> Enum.sort() ==
             [:a, :b, :c, :d, :j]

    offenders = name_side_writes_in_source("sample.ex", sample)

    # a to d and j write former_names; e to g write an account's name; h
    # renames something that is not an account, and i only passes a variable
    # called name.
    assert length(offenders) == 8, Enum.join(offenders, "\n")
    refute Enum.any?(offenders, &(&1 =~ ~r/sample\.ex:(9|10) /))
  end

  # --- the sweep ---------------------------------------------------------------

  defp builder_calls_in(path), do: builder_calls_in_source(path, LibSource.read!(path))

  defp builder_calls_in_source(path, source) do
    tree = source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)

    for {name, _head, body} <- LibSource.defs(tree),
        node <- LibSource.nodes(body),
        builder = builder_called(node),
        uniq: true,
        do: {path, name, builder}
  end

  # One of the three schemas by its name; any other expression before the dot,
  # as it is written, for it may hold one.
  defp builder_called({{:., _, [schema, fun]}, _, _args}) when is_atom(fun),
    do: builder_called(schema, fun)

  defp builder_called({:apply, _, [schema, fun, _args]}) when is_atom(fun),
    do: builder_called(schema, fun)

  defp builder_called(_node), do: nil

  defp builder_called(schema, fun) do
    named =
      case schema do
        {:__aliases__, _, segments} -> if List.last(segments) in @schemas, do: List.last(segments)
        handed_in -> Macro.to_string(handed_in)
      end

    if named && String.ends_with?(Atom.to_string(fun), "changeset"), do: "#{named}.#{fun}"
  end

  # The functions that hold a write of the repository, for one row or many, and
  # name one of the three schemas or tables in their head or body; a bulk write
  # also where a function it calls names one, for its query may come from there.
  defp writers_in_source(path, source) do
    tree = SourceAliases.resolve(source)
    naming = naming_functions(tree)
    reaches = LibSource.reaches(tree)

    for {name, _head, body} <- LibSource.defs(tree),
        (name in naming and writes?(body, @row_writes ++ @bulk_writes)) or
          (Enum.any?(reaches[name], &(&1 in naming)) and writes?(body, @bulk_writes)),
        uniq: true,
        do: {path, name}
  end

  defp naming_functions(tree) do
    for {name, head, body} <- LibSource.defs(tree),
        names_a_schema?([head, body]),
        uniq: true,
        do: name
  end

  defp writes?(body, writes), do: LibSource.found?(body, &LibSource.repo_call?(&1, writes))

  # The functions that hand change, put_change, force_change or cast fields
  # that are no literal, no word list and no attribute of the module.
  defp changes_handed_in(path, source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)
    attributes = LibSource.attributes(tree)

    for {name, _head, body} <- LibSource.defs(tree),
        LibSource.found?(
          body,
          &(fields_changed(&1) |> Enum.any?(fn f -> not shown?(f, attributes) end))
        ),
        uniq: true,
        do: {path, name}
  end

  defp fields_changed({{:., _, [{:__aliases__, _, segments}, fun]}, meta, args}),
    do: if(List.last(segments) == :Changeset, do: fields_changed({fun, meta, args}), else: [])

  defp fields_changed({:change, _, [_row, fields]}), do: [fields]

  defp fields_changed({fun, _, [_row, field, _]}) when fun in [:put_change, :force_change],
    do: [field]

  defp fields_changed({:cast, _, [_row, _params, fields | _opts]}), do: [fields]
  defp fields_changed(_node), do: []

  defp shown?({:%{}, _, pairs}, attributes), do: shown?(pairs, attributes)
  defp shown?({:sigil_w, _, _words}, _attributes), do: true
  defp shown?({:|, _, [first, rest]}, attributes), do: shown?([first, rest], attributes)
  defp shown?({:@, _, [{name, _, _}]}, attributes), do: is_map_key(attributes, name)
  defp shown?({field, _value}, _attributes), do: is_atom(field)

  defp shown?(fields, attributes) when is_list(fields),
    do: Enum.all?(fields, &shown?(&1, attributes))

  defp shown?(field, _attributes), do: is_atom(field)

  defp side_writes_in(path), do: side_writes_in_source(path, LibSource.read!(path))

  # A side write is a frozen field written without `changeset/2`: a
  # put_change/force_change/change naming `currency_code` or `portfolio_id`
  # anywhere (the struct it changes cannot be told from the source); a cast,
  # an update_all or an insert_all naming one (an upsert's on_conflict replace
  # and a query's update clause included) in a function that names one of the
  # three schemas or tables; an insert or insert_all there that replaces every
  # column on conflict (`:replace_all`, `{:replace_all_except, _}`), which names
  # no field; or a raw SQL UPDATE of one of the three tables.
  defp side_writes_in_source(path, source) do
    ast = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)
    attributes = LibSource.attributes(ast)

    in_defs =
      for {_name, head, body} <- LibSource.defs(ast),
          offender <- frozen_writes(body, path, names_a_schema?([head, body]), attributes),
          do: offender

    raw_sql =
      ast
      |> strings()
      |> Enum.filter(&raw_sql_write?/1)
      |> Enum.map(fn _sql -> "#{path} raw_sql" end)

    in_defs ++ raw_sql
  end

  # Of each write, what it writes: without the row, the changeset or the Multi
  # it is handed first, whose earlier steps have their own node.
  defp frozen_writes(body, path, names_a_schema?, attributes) do
    frozen? = &names_field?(&1, @frozen, attributes)

    {_ast, offenders} =
      Macro.prewalk(body, [], fn
        {fun, meta, [_row | written]} = node, acc when fun in @changeset_writes ->
          {node, maybe_offender(acc, frozen?.(written), path, meta, fun)}

        {{:., _, [_mod, fun]}, meta, [_row | written]} = node, acc
        when fun in @changeset_writes ->
          {node, maybe_offender(acc, frozen?.(written), path, meta, fun)}

        {:cast, meta, [_row | written]} = node, acc ->
          offends? = names_a_schema? and frozen?.(written)
          {node, maybe_offender(acc, offends?, path, meta, :cast)}

        {{:., _, [_mod, :cast]}, meta, [_row | written]} = node, acc ->
          offends? = names_a_schema? and frozen?.(written)
          {node, maybe_offender(acc, offends?, path, meta, :cast)}

        {{:., _, [{:__aliases__, _, segments}, fun]}, meta, args} = node, acc
        when fun in @upserts or fun in @bulk_writes ->
          written = if List.last(segments) == :Multi, do: Enum.drop(args, 1), else: args
          {node, upsert_offender(acc, names_a_schema?, frozen?, written, path, meta, fun)}

        {{:., _, [_repo, fun]}, meta, args} = node, acc
        when fun in @upserts or fun in @bulk_writes ->
          {node, upsert_offender(acc, names_a_schema?, frozen?, args, path, meta, fun)}

        {fun, meta, args} = node, acc when fun in @bulk_writes and is_list(args) ->
          {node, upsert_offender(acc, names_a_schema?, frozen?, args, path, meta, fun)}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(offenders)
  end

  defp upsert_offender(acc, names_a_schema?, frozen?, args, path, meta, fun) do
    cond do
      not names_a_schema? -> acc
      replaces_all?(args) -> maybe_offender(acc, true, path, meta, "#{fun} replace_all")
      fun in @bulk_writes -> maybe_offender(acc, frozen?.(args), path, meta, fun)
      true -> acc
    end
  end

  defp replaces_all?(args) do
    LibSource.found?(args, fn
      {:on_conflict, :replace_all} -> true
      {:on_conflict, {:replace_all_except, _columns}} -> true
      _other -> false
    end)
  end

  defp maybe_offender(acc, false, _path, _meta, _what), do: acc

  defp maybe_offender(acc, true, path, meta, what),
    do: ["#{path}:#{Keyword.get(meta, :line, "?")} #{what}" | acc]

  # An alias of one of the three schemas, or one of their table names (a
  # schemaless query writes the table as well).
  defp names_a_schema?(body) do
    LibSource.found?(body, fn
      {:__aliases__, _, segments} -> List.last(segments) in @schemas
      table when is_binary(table) -> table in @tables
      _other -> false
    end)
  end

  # SQL syntax, not prose.
  defp raw_sql_write?(string) do
    string =~
      ~r/\bUPDATE\s+(#{Enum.join(@tables, "|")})\s+SET\b[^;]*\b(currency_code|portfolio_id)\b/i
  end

  defp strings(ast) do
    {_ast, strings} =
      Macro.prewalk(ast, [], fn
        binary, acc when is_binary(binary) -> {binary, [binary | acc]}
        node, acc -> {node, acc}
      end)

    strings
  end

  # --- the provider currency (Sprint 28 Q, closing act QA2) ---------------------

  defp provider_currency_callers_in(path),
    do: provider_currency_callers_in_source(path, LibSource.read!(path))

  defp provider_currency_callers_in_source(path, source) do
    for {name, _head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
        calls_put_provider_currency?(body),
        uniq: true,
        do: {path, name}
  end

  defp calls_put_provider_currency?(body) do
    LibSource.found?(body, fn
      {{:., _, [_module, :put_provider_currency]}, _, _args} -> true
      {:put_provider_currency, _, args} when is_list(args) -> true
      _other -> false
    end)
  end

  defp provider_currency_writes_in(path),
    do: provider_currency_writes_in_source(path, LibSource.read!(path))

  # A function whose change, put_change, force_change, cast, update_all or
  # insert_all names either column as an atom, a word list or a module
  # attribute holding one; and a raw SQL UPDATE of securities setting one.
  defp provider_currency_writes_in_source(path, source) do
    ast = LibSource.parse!(source)
    attributes = LibSource.attributes(ast)

    in_defs =
      for {name, _head, body} <- LibSource.defs(ast),
          writes_provider_currency?(body, attributes),
          uniq: true,
          do: {path, name}

    raw_sql =
      for string <- strings(ast),
          string =~ ~r/\bUPDATE\s+securities\s+SET\b[^;]*\bprovider_currency/i,
          do: {path, :raw_sql}

    in_defs ++ Enum.uniq(raw_sql)
  end

  defp writes_provider_currency?(body, attributes) do
    LibSource.found?(body, fn
      {fun, _, args} when fun in @field_writes and is_list(args) ->
        names_field?(args, @provider_currency_columns, attributes)

      {{:., _, [_mod, fun]}, _, args} when fun in @field_writes ->
        names_field?(args, @provider_currency_columns, attributes)

      _other ->
        false
    end)
  end

  # --- the schema side ---------------------------------------------------------

  defp writes_frozen?(body, fields, attributes) do
    LibSource.found?(body, fn
      {:cast, _, [_data, _params, cast_fields | _]} ->
        names_field?(cast_fields, fields, attributes)

      {:cast, _, [_params, cast_fields | _]} ->
        names_field?(cast_fields, fields, attributes)

      {fun, _, args} when fun in @changeset_writes and is_list(args) ->
        names_field?(args, fields, attributes)

      _other ->
        false
    end)
  end

  # --- the name guard's writers (ADR-0050 §4) --------------------------------------

  defp former_name_writers_in(path),
    do: former_name_writers_in_source(path, LibSource.read!(path))

  defp former_name_writers_in_source(path, source) do
    for {name, _head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
        writes_former_names?(body),
        uniq: true,
        do: {path, name}
  end

  defp writes_former_names?(body) do
    LibSource.found?(body, fn
      {fun, _, args} when fun in @field_writes and is_list(args) ->
        mentions?(args, :former_names)

      {{:., _, [_mod, fun]}, _, args} when fun in @field_writes ->
        mentions?(args, :former_names)

      {{:., _, [_schema, :former_names_changeset]}, _, _args} ->
        true

      _other ->
        false
    end)
  end

  defp name_side_writes_in(path), do: name_side_writes_in_source(path, LibSource.read!(path))

  # A former-names write by a function not classified in @former_name_writers;
  # a change, cast or bulk write naming `name` in a function that names an
  # account schema or table (anywhere else `name` is some other record's); or
  # a raw SQL UPDATE of an account table setting either.
  defp name_side_writes_in_source(path, source) do
    ast = LibSource.parse!(source)

    in_defs =
      Enum.flat_map(LibSource.defs(ast), fn {name, head, body} ->
        former =
          if writes_former_names?(body) and
               not Map.has_key?(@former_name_writers, {path, name}),
             do: ["#{path}:#{line_of(head)} former_names"],
             else: []

        names =
          if names_an_account?({head, body}),
            do: name_writes(body, path),
            else: []

        former ++ names
      end)

    raw_sql =
      for string <- strings(ast),
          string =~
            ~r/\bUPDATE\s+(#{Enum.join(@account_tables, "|")})\s+SET\b[^;]*\b(name|former_names)\b/i,
          do: "#{path}:? raw_sql"

    in_defs ++ raw_sql
  end

  defp name_writes(body, path) do
    {_ast, offenders} =
      Macro.prewalk(body, [], fn
        {fun, meta, args} = node, acc
        when fun in @field_writes and is_list(args) ->
          {node, maybe_offender(acc, mentions?(args, :name), path, meta, "#{fun} name")}

        {{:., _, [_mod, fun]}, meta, args} = node, acc
        when fun in @field_writes ->
          {node, maybe_offender(acc, mentions?(args, :name), path, meta, "#{fun} name")}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(offenders)
  end

  defp names_an_account?(ast) do
    LibSource.found?(ast, fn
      {:__aliases__, _, segments} -> List.last(segments) in @account_schemas
      table when is_binary(table) -> table in @account_tables
      _other -> false
    end)
  end

  # The field as an atom in the call — a keyword key or a field list — never
  # a variable that happens to share its name (`name` in AccountNames).
  defp mentions?(ast, field) do
    ast
    |> Macro.prewalk(fn
      {var, _meta, context} when is_atom(var) and is_atom(context) -> nil
      node -> node
    end)
    |> LibSource.found?(&(&1 == field))
  end

  defp line_of({:when, meta, _args}), do: Keyword.get(meta, :line, "?")
  defp line_of({_name, meta, _args}), do: Keyword.get(meta, :line, "?")

  defp runs?(body, guard) do
    LibSource.found?(body, fn
      {{:., _, [{:__aliases__, _, [^guard]}, :validate]}, _, _args} -> true
      _other -> false
    end)
  end

  defp names_field?(ast, fields, attributes) do
    LibSource.found?(ast, fn
      atom when is_atom(atom) ->
        Atom.to_string(atom) in fields

      {:sigil_w, _, [{:<<>>, _, [words]}, _modifiers]} ->
        Enum.any?(String.split(words), &(&1 in fields))

      {:@, _, [{name, _, context}]} when is_atom(context) ->
        attribute_names?(attributes, name, fields)

      _other ->
        false
    end)
  end

  defp attribute_names?(attributes, name, fields) do
    case Map.fetch(attributes, name) do
      {:ok, value} -> names_field?(value, fields, %{})
      :error -> false
    end
  end
end
