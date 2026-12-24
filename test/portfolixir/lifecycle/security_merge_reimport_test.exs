defmodule Portfolixir.Lifecycle.SecurityMergeReimportTest do
  # What importing an export again does after a security merge, and after a
  # chain of them: ADR-0050 §2 with its obligation O2, §9's precondition that
  # every identity stays resolvable, and the §16 invariants 1, 5, 6 and 14
  # (risk-tier: import idempotency, ADR-0036). The exports are synthetic;
  # every name, amount and identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [create_security!: 1, portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Imports
  alias Portfolixir.Imports.SecurityResolver
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle

  # ADR-0050's third example, the wrong-order ISIN duplicate (ADR-0029 §3):
  # "Example Fund" was imported under its older ISIN, then from an export that
  # carries the newer one. The name matches and the ISIN vetoes, and the
  # operator chose to create it: a second "Example Fund" with a second copy of
  # the history.
  describe "after the duplicate of an ISIN change was merged" do
    setup do
      portfolio = portfolio!("Security import target")
      apply!(export(:old, :applied), portfolio)

      newer = export(:new, :applied)
      [%{key: key}] = Imports.resolve_securities(newer).resolutions

      {{:ok, _result}, %{securities: 1, bookings: 3}} =
        attempt(newer, %{portfolio_id: portfolio.id, security_mappings: %{key => :create}})

      %{
        portfolio: portfolio,
        target: Repo.get_by!(Security, isin: isin(:old)),
        source: Repo.get_by!(Security, isin: isin(:new))
      }
    end

    # User story:
    # As the operator who merged the duplicate "Example Fund" into the
    # original,
    # I want the next import of either export, byte-identical or drifted, to
    # create nothing, and a later export of either to book its new rows once,
    # on the security I kept,
    # so that the merge never books the history a second time, whichever ISIN
    # the export carries, and the history stays on one security.
    #
    # Acceptance criteria, under both identity choices, every booking kept or
    # the pairs of equal key collapsed:
    # - The identities through which either security was found before the
    #   merge, as stored and as the importer's create recorded them, find the
    #   target after it.
    # - Either export as it was applied creates nothing; each row is reported
    #   with its layer: `hash` for a row that stayed or moved, `retired` for a
    #   collapsed one.
    # - Either export drifted (another decimal precision, so no content hash
    #   matches) creates nothing: its security is the target, by its current
    #   or its former ISIN, and its rows are caught by their figures.
    # - Either export with one new purchase books that purchase on the target,
    #   and nothing else; the file imported again creates nothing.
    for choice <- [:keep_target_isin, :adopt_source_isin], collapse? <- [false, true] do
      @tag choice: choice, collapse: collapse?
      test "either export books only what is new (#{choice}, collapse_key_equal #{collapse?})",
           %{portfolio: portfolio, source: source, target: target} = ctx do
        identities = [
          {"the source as stored", stored(source)},
          {"the target as stored", stored(target)},
          {"the source as imported", as_imported(source)},
          {"the target as imported", as_imported(target)}
        ]

        merge_duplicate!(ctx)

        index = SecurityResolver.load_index()

        found =
          for {whose, identity} <- identities do
            {answer, security, _tier} = SecurityResolver.resolve(identity, index)
            {whose, answer, security.id}
          end

        assert found == for({whose, _identity} <- identities, do: {whose, :match, target.id})

        # Rows: 1 the deposit, 2 and 3 the purchases, 4 the sale.
        moved = if ctx.collapse, do: :retired, else: :hash

        for {file, trades} <- [old: :hash, new: moved] do
          assert {file, redrop!(export(file, :applied), portfolio)} ==
                   {file, %{1 => :hash, 2 => trades, 3 => trades, 4 => trades}}

          drifted = export(file, :drifted)

          assert {file, [%{status: :matched, matched: %{security_id: matched}}]} =
                   {file, Imports.resolve_securities(drifted).resolutions}

          assert {file, matched} == {file, target.id}

          assert {file, redrop!(drifted, portfolio)} ==
                   {file, Map.new(1..4, &{&1, :economics})}
        end

        for {file, date} <- [new: "2025-06-01", old: "2025-07-01"] do
          newer = export(file, :applied, [buy(fund(file), {"1", "110.00"}, date)])

          {{:ok, _result}, written} = attempt(newer, %{portfolio_id: portfolio.id})
          booked = Repo.get_by!(Transaction, date: Date.from_iso8601!(date))

          assert {file, written, booked.security_id} == {file, %{bookings: 1}, target.id}

          {{:ok, _result}, written} = attempt(newer, %{portfolio_id: portfolio.id})
          assert {file, "once more", written} == {file, "once more", %{}}
        end
      end
    end
  end

  # A security that a name-only import created is merged into a survivor that
  # answers to its name; the survivor is then merged into a third security.
  describe "a chain of merges" do
    setup do
      portfolio = portfolio!("Chain import target")
      apply!(named_export(:applied), portfolio)
      imported = Repo.one!(Security)

      survivor = create_security!(name: "Fund A", isin: isin("XT", 5), ticker: nil)
      assert {:ok, _record, :applied} = merge(imported, survivor, %{})

      %{portfolio: portfolio, imported: imported, survivor: survivor}
    end

    # User story:
    # As the operator merging a survivor of an earlier merge away in turn,
    # I want the merge refused when a Portfolio Performance export that
    # created the first security would no longer find the history,
    # so that a later import never books that history a second time.
    #
    # Acceptance criteria:
    # - Merging the survivor ("Fund A", resolved by name) into a security
    #   named "Fund B" is refused with identity_unresolvable, on the preview
    #   and the apply, under either identity choice, naming the first
    #   security's identity as its import recorded it (merged_imported, name
    #   "Fund A").
    # - Nothing is written, and a drifted re-import of the first export still
    #   creates nothing.
    test "that would strand an earlier import's identity is refused", ctx do
      other = create_security!(name: "Fund B", isin: isin("XT", 6), ticker: nil)

      assert {:error, {:refused, guards}} =
               Lifecycle.preview_security_merge(ctx.survivor.id, other.id)

      assert %{passed: false, unresolvable: failures} =
               Enum.find(guards, &(&1.code == :identity_unresolvable))

      assert %{identity: :merged_imported, ref: %{name: "Fund A"}, identity_choices: choices} =
               Enum.find(failures, &(&1.security_id == ctx.imported.id))

      assert Enum.sort(choices) == [:adopt_source_isin, :keep_target_isin]

      before = fingerprint()

      for choice <- choices do
        assert {:error, {:refused, _guards}} =
                 merge(ctx.survivor, other, %{
                   plan_digest: "sha256:whatever",
                   identity_choice: choice
                 })
      end

      assert fingerprint() == before

      assert redrop!(named_export(:drifted), ctx.portfolio) == %{1 => :economics, 2 => :economics}
    end

    # User story:
    # As the operator merging a survivor into a security that still answers
    # to the name the first import carried,
    # I want the merge to go through and every later import of the first
    # export, byte-identical or drifted, to create nothing,
    # so that a chain of merges keeps the re-import contract.
    test "that keeps every earlier identity resolvable leaves nothing to import again", ctx do
      last = create_security!(name: "Fund A", isin: isin("XT", 6), ticker: nil)

      assert {:ok, _record, :applied} =
               merge(ctx.survivor, last, %{identity_choice: :keep_target_isin})

      for {variant, layer} <- [applied: :hash, drifted: :economics] do
        assert {variant, redrop!(named_export(variant), ctx.portfolio)} ==
                 {variant, %{1 => layer, 2 => layer}}
      end
    end
  end

  # --- the exports ----------------------------------------------------------------

  # One deposit and the fund's history: two purchases and a sale. The two
  # exports differ only in the ISIN the fund carries; the drifted variant
  # writes every number with another precision, as an export after an edit
  # inside Portfolio Performance would.
  defp export(file, variant, more \\ []) do
    {paid_in, first, second, sold} =
      case variant do
        :applied -> {"10000.00", {"5", "500.00"}, {"2", "220.00"}, {"1", "120.00"}}
        :drifted -> {"10000.0", {"5.0", "500.0"}, {"2.00", "220.0"}, {"1.0", "120.000"}}
      end

    rows = [
      deposit("Giro", paid_in, "2025-01-02"),
      buy(fund(file), first, "2025-01-10"),
      buy(fund(file), second, "2025-03-01"),
      Map.put(buy(fund(file), sold, "2025-04-01"), "type", "SALE")
    ]

    parse!(json(rows ++ more), "the #{file} ISIN's export, #{variant}.json")
  end

  # A deposit and one purchase of a fund the file knows only by its name and
  # currency.
  defp named_export(variant) do
    {paid_in, bought} =
      case variant do
        :applied -> {"1000.00", {"5", "500.00"}}
        :drifted -> {"1000.0", {"5.0", "500.0"}}
      end

    fund = %{"name" => "Fund A", "currency" => "EUR"}

    parse!(
      json([deposit("Giro", paid_in, "2025-01-02"), buy(fund, bought, "2025-01-10")]),
      "the first export, #{variant}.json"
    )
  end

  defp buy(fund, amounts, date), do: purchase({"Depot 1", "Giro"}, fund, amounts, date)

  defp fund(file), do: %{"name" => "Example Fund", "isin" => isin(file), "currency" => "EUR"}

  defp isin(:old), do: isin("XT", 3)
  defp isin(:new), do: isin("XT", 4)

  # --- the merges -----------------------------------------------------------------

  defp merge_duplicate!(%{source: source, target: target} = ctx) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)
    assert preview.identifiers.choice_required
    assert length(preview.key_equal_pairs) == 3

    assert {:ok, _record, :applied} =
             merge(source, target, %{
               plan_digest: preview.plan_digest,
               collapse_key_equal: ctx.collapse,
               identity_choice: ctx.choice
             })
  end

  # Under the digest of a preview of its own unless `params` name one.
  defp merge(source, target, params) do
    params =
      %{collapse_key_equal: false}
      |> Map.merge(params)
      |> Map.put_new_lazy(:plan_digest, fn ->
        {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)
        preview.plan_digest
      end)

    Lifecycle.merge_security(
      Actor.api_token_rw("synthetic-agent"),
      source.id,
      target.id,
      params
    )
  end

  # --- an identity as the importer reads it ---------------------------------------

  defp stored(%Security{} = security) do
    SecurityResolver.normalize_ref(%{
      isin: security.isin,
      wkn: security.wkn,
      ticker: security.ticker_symbol,
      name: security.name,
      currency: security.currency_code
    })
  end

  # As the importer's journaled create recorded it.
  defp as_imported(%Security{id: id}) do
    %{after: recorded} =
      Repo.get_by!(Journal.Entry,
        resource_type: "security",
        resource_id: to_string(id),
        operation: :create,
        actor_type: :import_session
      )

    SecurityResolver.normalize_ref(%{
      isin: recorded["isin"],
      wkn: recorded["wkn"],
      ticker: recorded["ticker_symbol"],
      name: recorded["name"],
      currency: recorded["currency_code"]
    })
  end
end
