defmodule Portfolixir.Tax.IdentityBackfillTest do
  # The one-time normalisation of the holders and institutions stored before
  # Portfolixir.Tax.Identity composed letters, dropped invisible characters and
  # collapsed every Unicode space. The filters normalise the value they are
  # given, so a row stored under such a spelling was out of their reach.
  #
  # What the migration does over a whole upgrade stands in
  # seeded_upgrade/app_code_migrations_test.exs.
  #
  # async: false: one case adds a constraint to tax_profiles. Every name is
  # synthetic.
  use Portfolixir.DataCase, async: false

  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Input.Text
  alias Portfolixir.Tax
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.Identity
  alias Portfolixir.Tax.IdentityBackfill
  alias Portfolixir.Tax.Profile
  alias Portfolixir.Tax.StatementSnapshot

  @migration "priv/repo/migrations/20260925230000_normalize_tax_identities.exs"

  defp run! do
    assert {:ok, report} = IdentityBackfill.run(Actor.system_job("tax_identity_backfill"))
    report
  end

  defp profile!(holder),
    do: store_past_changeset!(%Profile{holder: holder, valid_from: ~D[2025-01-01]})

  defp order!(holder, institution) do
    store_past_changeset!(%AllowanceOrder{
      holder: holder,
      institution: institution,
      tax_year: 2025,
      amount_granted: Decimal.new("400.00")
    })
  end

  defp statement!(holder, institution, as_of) do
    store_past_changeset!(%StatementSnapshot{
      holder: holder,
      institution: institution,
      tax_year: 2025,
      as_of: as_of,
      allowance_granted: Decimal.new("500.00"),
      allowance_used: Decimal.new("100.00")
    })
  end

  defp stored(%schema{id: id}), do: Repo.get!(schema, id)

  defp spelling(row), do: Map.take(row, [:holder, :institution])

  # Why the backfill kept `row`: its refusal's sentence after the table, the id
  # and the words every refusal has.
  defp reason(report, %schema{id: id}) do
    table = schema.__schema__(:source)
    refusal = Enum.find(report.refused, &(&1.table == table and &1.id == id))

    refusal &&
      String.replace_prefix(
        IdentityBackfill.describe(refusal),
        "#{table} ##{id} keeps its stored holder or institution spelling: ",
        ""
      )
  end

  # The entries the backfill's own actor wrote.
  defp journaled do
    Repo.all(
      from(e in "audit_journal",
        where: e.actor_type == "system_job" and e.actor_label == "tax_identity_backfill",
        order_by: e.id,
        select: %{
          type: e.resource_type,
          id: e.resource_id,
          before: e.before,
          after: e.after
        }
      )
    )
  end

  # User story:
  # As the operator whose taxpayer and bank spellings were recorded before
  # the identity rule tightened (a no-break space, a zero-width character,
  # a decomposed letter),
  # I want those rows stored under the one spelling they read as,
  # so that the filters, the roll-ups and the Tax page reach them.
  #
  # Acceptance criteria:
  # - The backfill normalises every stored holder and institution the way a
  #   write does, each row journaled with its before-image.
  # - Afterwards the legacy rows match their filters and a bank recorded
  #   under two such spellings rolls up once.
  # - A second run writes and journals nothing.
  test "stored spellings are normalised, journaled, and reached by the filters" do
    legacy = statement!("Anna\u{00A0}Muster", "Bank\u{200B} Eins", ~D[2025-06-30])
    _clean = statement!("Anna Muster", "Bank Eins", ~D[2025-12-31])
    profile = profile!("Mu\u{0308}ller")
    order = order!("Anna\u{2007}Muster", "Bank  Eins")

    assert length(Tax.list_snapshots(holder: "Anna Muster")) == 1

    assert run!() == %{
             written: [
               %{table: "tax_profiles", id: profile.id},
               %{table: "allowance_orders", id: order.id},
               %{table: "tax_statement_snapshots", id: legacy.id}
             ],
             refused: []
           }

    entries = journaled()

    assert for(e <- entries, do: {e.type, e.id}) == [
             {"tax_profile", to_string(profile.id)},
             {"allowance_order", to_string(order.id)},
             {"tax_statement_snapshot", to_string(legacy.id)}
           ]

    entry = List.last(entries)
    assert entry.before["holder"] == "Anna\u{00A0}Muster"
    assert entry.before["institution"] == "Bank\u{200B} Eins"
    assert entry.after["holder"] == "Anna Muster"
    assert entry.after["institution"] == "Bank Eins"

    assert length(Tax.list_snapshots(holder: "Anna Muster")) == 2
    assert [%{holder: "M\u{00FC}ller"}] = Tax.list_profiles("M\u{00FC}ller")

    assert [%{id: order_id}] =
             Tax.list_allowance_orders(holder: "Anna Muster", institution: "Bank Eins")

    assert order_id == order.id
    assert Tax.list_snapshot_holders() == ["Anna Muster"]
    assert [_one_bank] = Tax.holder_summary("Anna Muster", 2025).institutions

    assert run!() == %{written: [], refused: []}
    assert journaled() == entries
  end

  # User story:
  # As the operator,
  # I want a stored spelling that would become another row's identity named
  # instead of rewritten,
  # so that the upgrade never merges or drops a row on my behalf.
  #
  # Acceptance criteria:
  # - A row whose normalised spelling another row of its table holds under
  #   the unique key is reported with both ids and left as stored.
  # - The migration runs the backfill and logs each refusal; the upgrade
  #   goes on.
  test "a spelling that would collide is reported, never written, and the migration goes on" do
    legacy = profile!("Anna\u{00A0}Muster")
    clean = profile!("Anna Muster")
    other = profile!("Bank\u{200B}Kunde")

    [{module, _bytecode}] = Code.require_file(@migration)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert :ok = module.up()
      end)

    assert log =~
             "tax_profiles ##{legacy.id} keeps its stored holder or institution spelling: " <>
               "normalised, it is the identity tax_profiles ##{clean.id} already holds"

    assert stored(legacy).holder == "Anna\u{00A0}Muster"
    assert stored(clean).holder == "Anna Muster"
    assert stored(other).holder == "BankKunde"
  end

  # User story:
  # As the operator upgrading an instance, or restoring an older backup into
  # a current release, whose tax records hold a spelling that normalisation
  # lengthens past its column or leaves empty,
  # I want that row reported by table and id and kept as stored,
  # so that the release boots and I correct the row on the Tax page.
  #
  # Acceptance criteria:
  # - The normalised value is counted in code points, as its varchar(255)
  #   column counts it, not in the characters a reader sees: 256 are
  #   refused, 255 are written.
  # - A refused row keeps its spelling, is not journaled, and the sentence
  #   the migration logs names it by table and id, with the reason.
  test "a spelling whose normalised form its column cannot hold is reported and kept" do
    # U+FB2C is three code points once normalised, U+0344 is two.
    holder_of_258 = String.duplicate("\u{FB2C}", 86)
    institution_of_256 = String.duplicate("\u{0344}", 128)
    holder_of_255 = String.duplicate("\u{FB2C}", 85)

    for {spelling, code_points} <- [{holder_of_258, 258}, {institution_of_256, 256}] do
      normalised = Identity.normalize(spelling)
      assert Text.codepoint_length(normalised) == code_points
      assert String.length(normalised) <= 255
    end

    outgrown = "normalised, it would outgrow its column; correct it on the Tax page"
    emptied = "normalised, nothing is left of it; correct it on the Tax page"

    kept = [
      {"a holder of 258 code points", profile!(holder_of_258), outgrown},
      {"an institution of 256 code points", order!("Anna Muster", institution_of_256), outgrown},
      {"a holder of invisible characters alone", profile!("\u{200B}\u{FEFF}"), emptied}
    ]

    written = profile!(holder_of_255)

    report = run!()

    assert for({name, row, _reason} <- kept, do: {name, reason(report, row), spelling(row)}) ==
             for({name, row, reason} <- kept, do: {name, reason, spelling(stored(row))})

    assert report.written == [%{table: "tax_profiles", id: written.id}]
    assert stored(written).holder == Identity.normalize(holder_of_255)
    assert Text.codepoint_length(stored(written).holder) == 255
    assert for(e <- journaled(), do: {e.type, e.id}) == [{"tax_profile", to_string(written.id)}]
  end

  # User story:
  # As the operator upgrading an instance with a tax row the database will
  # not take in its normalised form, for whatever reason,
  # I want that one row reported by table and id and kept as stored,
  # so that no single row can stop the upgrade, and the other rows are still
  # normalised and journaled.
  #
  # Acceptance criteria:
  # - With a constraint that refuses one row's normalised holder, that row is
  #   refused, keeps its stored spelling and leaves no journal entry; the
  #   other row is written and journaled.
  # - The refusal's sentence names the table and the id, never the value.
  test "a row the database refuses is reported by table and id, and the run goes on" do
    refused = profile!("Refused  Holder")
    written = profile!("Kept  Holder")

    Repo.query!(
      "ALTER TABLE tax_profiles ADD CONSTRAINT identity_backfill_probe " <>
        "CHECK (holder <> 'Refused Holder') NOT VALID"
    )

    report = run!()

    assert report.written == [%{table: "tax_profiles", id: written.id}]
    assert length(report.refused) == 1

    assert reason(report, refused) ==
             "normalised, the database refused to store it; correct it on the Tax page"

    assert stored(refused).holder == "Refused  Holder"
    assert stored(written).holder == "Kept Holder"
    assert for(e <- journaled(), do: {e.type, e.id}) == [{"tax_profile", to_string(written.id)}]
  end
end
