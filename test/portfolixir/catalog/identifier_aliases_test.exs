defmodule Portfolixir.Catalog.IdentifierAliasesTest do
  # A security's former ISINs (ADR-0029 §3). The unique index is
  # instance-wide, so these ISINs are this file's own: another test holding
  # one would keep it waiting.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.IdentifierAlias
  alias Portfolixir.Catalog.IdentifierAliases
  alias Portfolixir.Clock

  @first "DE00FORMER00"
  @second "DE00FORMER18"
  @third "DE00FORMER26"
  @others "DE00FORMER34"
  @formerly_others "DE00FORMER42"
  @free "DE00FORMER59"

  defp security!(name, isin), do: create_security!(name: name, ticker: nil, isin: isin)

  defp change!(security, isin) do
    {:ok, changed} = Catalog.record_isin_change(Actor.owner_ui(), security, isin)
    changed
  end

  # `field`'s refusal: its message, and the name that travels as data beside
  # it (#965: a stored name never sits inside the sentence an agent reads).
  defp refusal({:error, %Ecto.Changeset{} = changeset}, field) do
    {_message, opts} = changeset.errors[field]
    {errors_on(changeset), opts[:security_name]}
  end

  defp written(mark), do: Enum.map(entries_since(mark), &{&1.resource_type, &1.operation})

  # User story:
  # As a local portfolio maintainer whose security got a new ISIN through a
  # corporate action,
  # I want to record the ISIN change so the former ISIN becomes a journaled
  # alias and the security carries the new ISIN,
  # so that a later re-import of an old or new PP export keeps matching the
  # same security instead of duplicating it (ADR-0029 §3).
  #
  # Acceptance criteria:
  # - The former ISIN is stored as a `security_identifier_aliases` row with
  #   `changed_on` and the optional note.
  # - The security carries the new ISIN after the call, in catalog normal
  #   form (trimmed, upcased).
  # - Alias insert and security update are journaled with the acting actor.
  test "an ISIN change moves the former ISIN into a dated alias, journaled" do
    security = security!("Example AG", @first)
    mark = journal_mark()

    assert {:ok, %{security: updated, alias: alias_row}} =
             Catalog.record_isin_change(
               Actor.owner_ui(),
               security,
               "  #{String.downcase(@second)}  ",
               changed_on: ~D[2026-07-01],
               note: "merger rename"
             )

    assert updated.isin == @second

    assert {alias_row.security_id, alias_row.former_isin, alias_row.changed_on, alias_row.note} ==
             {security.id, @first, ~D[2026-07-01], "merger rename"}

    assert Enum.map(Catalog.list_identifier_aliases(updated), & &1.former_isin) == [@first]

    assert [created, changed] = entries_since(mark)
    assert {created.resource_type, created.operation} == {"security_identifier_alias", :create}
    assert created.actor_type == :owner_ui
    assert {changed.resource_type, changed.operation} == {"security", :update}
    assert {changed.before["isin"], changed.after["isin"]} == {@first, @second}
  end

  # User story (#965, E25 G17 and G23 for the shape):
  # As the operator recording an ISIN change,
  # I want one that names no ISIN, or one a security already goes by,
  # refused with the security that has it,
  # so that an export never matches two securities.
  test "an ISIN change onto an ISIN that cannot be its next one is refused, nothing written" do
    security = security!("Example AG", @first)
    unlisted = security!("Unlisted AG", nil)
    %{security: other} = change!(security!("Other AG", @formerly_others), @others)

    shape = "is not an ISIN (two letters, nine letters or digits and a check digit)"
    mark = journal_mark()

    for {security, new_isin, message, name} <- [
          {security, String.downcase(@first), "must differ from the current ISIN", nil},
          {security, @others, "is already the current ISIN of security ##{other.id}", "Other AG"},
          {security, @formerly_others, "is recorded as a former ISIN of security ##{other.id}",
           "Other AG"},
          {unlisted, @free, "cannot be recorded: the security has no current ISIN", nil},
          {security, "   ", "can't be blank", nil},
          {security, nil, "can't be blank", nil},
          # The check digit of another, and a Cyrillic letter that reads as an E.
          {security, "DE00FORMER58", shape, nil},
          {security, "D\u041500FORMER59", shape, nil}
        ] do
      refused = Catalog.record_isin_change(Actor.owner_ui(), security, new_isin)
      assert {new_isin, refusal(refused, :new_isin)} == {new_isin, {%{new_isin: [message]}, name}}
    end

    assert entries_since(mark) == []
    assert Catalog.get_security!(security.id).isin == @first
    assert Catalog.list_identifier_aliases(security) == []
  end

  # User story (ADR-0029 §3 "chains and reverts"):
  # As the operator whose security changes its ISIN again and again,
  # I want every former ISIN kept, and a change back to one of them to take
  # it off the list,
  # so that the security goes by each of its ISINs once.
  test "a chain A, B, C keeps A and B; the change back to A consumes its alias" do
    %{security: security} = "Example AG" |> security!(@first) |> change!(@second)
    %{security: security} = change!(security, @third)

    former = fn ->
      security |> Catalog.list_identifier_aliases() |> Enum.map(& &1.former_isin) |> Enum.sort()
    end

    assert {security.isin, former.()} == {@third, [@first, @second]}

    mark = journal_mark()
    assert change!(security, @first).security.isin == @first
    assert former.() == [@second, @third]

    assert [%{operation: :delete, before: %{"former_isin" => @first}} | _] = entries_since(mark)
  end

  # User story:
  # As a local portfolio maintainer who recorded an ISIN change by mistake,
  # I want to delete, reassign or correct an identifier alias with a journal
  # trail,
  # so that aliases stay correctable master data (ADR-0029 §3, not write-once).
  describe "correcting an alias" do
    setup do
      %{security: security, alias: alias_row} = change!(security!("Example AG", @first), @second)
      %{security: security, alias_row: alias_row}
    end

    test "it is deleted, the ISIN it held in the journal", %{security: security, alias_row: row} do
      mark = journal_mark()
      assert {:ok, _deleted} = Catalog.delete_identifier_alias(Actor.owner_ui(), row)
      assert Catalog.list_identifier_aliases(security) == []

      assert [entry] = entries_since(mark)
      assert {entry.resource_type, entry.operation} == {"security_identifier_alias", :delete}
      assert entry.before["former_isin"] == @first
    end

    test "it is moved to another security or given another ISIN, journaled",
         %{alias_row: alias_row} do
      other = security!("Other AG", @others)

      for {field, value} <- [security_id: other.id, former_isin: @free] do
        mark = journal_mark()

        assert {:ok, updated} =
                 Catalog.update_identifier_alias(Actor.owner_ui(), alias_row, %{field => value})

        assert {field, Map.fetch!(updated, field)} == {field, value}
        assert Repo.get!(IdentifierAlias, alias_row.id) == updated

        assert [entry] = entries_since(mark)
        assert {entry.resource_type, entry.operation} == {"security_identifier_alias", :update}
        assert entry.after["#{field}"] == value
      end

      assert Enum.map(Catalog.list_identifier_aliases(other), & &1.id) == [alias_row.id]
    end

    test "an ISIN a security carries, or another alias holds, is refused for it",
         %{security: security, alias_row: alias_row} do
      other = security!("Other AG", @others)
      %{alias: second} = change!(security, @third)

      for {isin, message, name} <- [
            {@others, "is already the current ISIN of security ##{other.id}", "Other AG"},
            {second.former_isin, "is already recorded as a former ISIN", nil}
          ] do
        refused =
          Catalog.update_identifier_alias(Actor.owner_ui(), alias_row, %{former_isin: isin})

        assert refusal(refused, :former_isin) == {%{former_isin: [message]}, name}
      end

      assert Repo.get!(IdentifierAlias, alias_row.id).former_isin == @first
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want every security-ISIN write path to reject an ISIN that is recorded
  # as a former ISIN of any security,
  # so that current ISINs and aliases stay unique across both tables and a
  # stale export can never mint a duplicate carrying a retired ISIN
  # (ADR-0029 §3 bidirectional guard).
  #
  # Acceptance criteria:
  # - A create, the import's in any letter case among them, and an edit are
  #   refused, naming the aliased security by its id, its name as data (#965).
  # - An edit that leaves the ISIN alone passes.
  test "no write gives a security another's former ISIN" do
    %{security: aliased} = change!(security!("Other AG", @first), @second)
    fresh = security!("Fresh AG", @others)

    create = fn actor, isin ->
      Catalog.create_security(actor, %{name: "New AG", currency_code: "EUR", isin: isin})
    end

    message =
      "is recorded as a former ISIN of security ##{aliased.id}; delete that alias " <>
        "or record an ISIN change instead"

    for {name, refused} <- [
          {"a create", create.(Actor.owner_ui(), @first)},
          {"the import's create", create.(Actor.import_session(), String.downcase(@first))},
          {"an edit", Catalog.update_security(Actor.owner_ui(), fresh, %{isin: @first})}
        ] do
      assert {name, refusal(refused, :isin)} == {name, {%{isin: [message]}, "Other AG"}}
    end

    assert {:ok, %{name: "Renamed AG", isin: @second}} =
             Catalog.update_security(Actor.owner_ui(), aliased, %{name: "Renamed AG"})
  end

  # User story:
  # As the operator whose ISIN write, alias correction or alias delete ran
  # on a row another writer removed after I read it,
  # I want a not-found answer, never a server error,
  # so that I reload and see what is there (E25 S6, F49).
  describe "a row gone under the write" do
    test "an ISIN change of a deleted security answers not_found" do
      security = security!("Example AG", @first)
      {:ok, _} = Catalog.delete_security(Actor.owner_ui(), security)

      assert {:error, :not_found} =
               Catalog.record_isin_change(Actor.owner_ui(), security, @second)

      assert Repo.aggregate(IdentifierAlias, :count) == 0
    end

    test "a delete or an update of a deleted alias answers not_found" do
      %{alias: alias_row} = change!(security!("Example AG", @first), @second)
      assert {:ok, _} = Catalog.delete_identifier_alias(Actor.owner_ui(), alias_row)

      assert {:error, :not_found} = Catalog.delete_identifier_alias(Actor.owner_ui(), alias_row)

      assert {:error, :not_found} =
               Catalog.update_identifier_alias(Actor.owner_ui(), alias_row, %{note: "late"})
    end
  end

  # User story:
  # As the operator merging away a security whose ISIN the kept one does not
  # take (ADR-0050 §9, keep_target_isin),
  # I want the merged-away ISIN recorded as a former ISIN of the kept
  # security, and refused while it is anyone's current or former ISIN,
  # so that an export still carrying it resolves to the kept security, and
  # never to two.
  #
  # Acceptance criteria:
  # - The ISIN, normalized, becomes one journaled alias row of the kept
  #   security, changed today unless a date is given; the kept security's
  #   own ISIN is unchanged.
  # - An ISIN still live on a security is refused on former_isin, naming
  #   that security; one recorded as a former ISIN already is refused by the
  #   unique index; neither writes anything.
  describe "record_merged_isin/4" do
    test "records the merged-away ISIN as a former ISIN, dated today by default" do
      kept = security!("Kept AG", @first)
      mark = journal_mark()

      for {given, stored, opts, changed_on} <- [
            {" #{String.downcase(@second)} ", @second, [], Clock.today()},
            {@third, @third, [changed_on: ~D[2025-01-02]], ~D[2025-01-02]}
          ] do
        assert {:ok, %IdentifierAlias{} = alias_row} =
                 IdentifierAliases.record_merged_isin(Actor.owner_ui(), kept, given, opts)

        assert {alias_row.security_id, alias_row.former_isin, alias_row.changed_on} ==
                 {kept.id, stored, changed_on}
      end

      assert Catalog.get_security!(kept.id).isin == @first

      assert written(mark) ==
               List.duplicate({"security_identifier_alias", :create}, 2)

      assert Enum.map(entries_since(mark), & &1.after["former_isin"]) == [@second, @third]
    end

    test "refuses an ISIN that is still live or already a former ISIN" do
      kept = security!("Kept AG", @first)
      %{security: live} = change!(security!("Live AG", @formerly_others), @others)
      mark = journal_mark()

      for {isin, message, name} <- [
            {@others, "is still the current ISIN of security ##{live.id}", "Live AG"},
            {@formerly_others, "is already recorded as a former ISIN", nil}
          ] do
        refused = IdentifierAliases.record_merged_isin(Actor.owner_ui(), kept, isin)
        assert refusal(refused, :former_isin) == {%{former_isin: [message]}, name}
      end

      assert Catalog.list_identifier_aliases(kept) == []
      assert entries_since(mark) == []
    end
  end

  # User story:
  # As a local portfolio maintainer deleting an unused security,
  # I want its identifier aliases to be removed with it (journaled),
  # so that no orphaned alias keeps blocking the retired ISIN
  # (ADR-0029 §3 correctability; the security delete guard protects history).
  test "a deleted security takes its aliases with it, journaled, and frees the former ISIN" do
    %{security: security} = change!(security!("Example AG", @first), @second)
    mark = journal_mark()

    assert {:ok, _} = Catalog.delete_security(Actor.owner_ui(), security)

    assert [%{before: %{"former_isin" => @first}}] =
             Enum.filter(
               entries_since(mark),
               &({&1.resource_type, &1.operation} == {"security_identifier_alias", :delete})
             )

    assert security!("Fresh AG", @first).isin == @first
  end
end
