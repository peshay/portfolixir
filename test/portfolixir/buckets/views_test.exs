defmodule Portfolixir.Buckets.ViewsTest do
  # A view over buckets: its definition and the journal of it (E25 S6, F45),
  # the filter it is, and who is in it. The algebra itself stands in
  # engines/bucket_resolution_test.exs, the sets it is asked of in
  # buckets/assignments_test.exs, a bucket's delete out of a view in
  # buckets_test.exs, a view's delete with what hangs on it in
  # dry_run_delete_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, bucket!: 1, create_security!: 1, unique: 1, view!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Interleave

  defp owner, do: Actor.owner_ui()

  # What a view's journal image says of its definition.
  defp definition(image) do
    Map.take(image, ~w(name include_all include_bucket_ids exclude_bucket_ids))
  end

  defp definition(name, include_all, include, exclude) do
    %{
      "name" => name,
      "include_all" => include_all,
      "include_bucket_ids" => include,
      "exclude_bucket_ids" => exclude
    }
  end

  # User story:
  # As the operator whose policy rules read a view,
  # I want every change to a view's definition journaled with the definition
  # before and after it,
  # so that a finding that shifts because the view changed has an audit
  # trace that says how (ADR-0018 §5 as amended in Sprint 16; E25 S6, F45).
  #
  # Acceptance criteria:
  # - Creating a view is not journaled; setting its buckets, editing it and
  #   deleting it leave one entry each, filed under the view and its actor,
  #   with the name, include_all and both sets.
  # - Resending the same definition journals nothing.
  test "a view's life is journaled with its whole definition, the create aside" do
    [%{id: core}, %{id: satellite}] = [bucket!("Core"), bucket!("Satellite")]
    [draft, final] = [unique("Draft"), unique("Final")]
    agent = Actor.api_token_rw("synthetic")
    mark = journal_mark()

    {:ok, view} = Buckets.create_view(owner(), %{name: draft, include_all: false})
    assert entries_since(mark) == []

    :ok = Buckets.set_view_buckets(agent, view, [core], [satellite])
    {:ok, edited} = Buckets.update_view(owner(), view, %{name: final, include_all: true})
    :ok = Buckets.set_view_buckets(owner(), view, [core], [satellite])
    {:ok, _} = Buckets.update_view(owner(), view, %{name: final, include_all: true})

    assert Buckets.list_views() == [edited]
    assert Buckets.get_view!(view.id) == edited
    {:ok, _} = Buckets.delete_view(owner(), edited)
    assert Buckets.get_view(view.id) == nil

    made = definition(draft, false, [], [])
    filled = definition(draft, false, [core], [satellite])
    renamed = definition(final, true, [core], [satellite])
    entries = entries_since(mark)

    assert Enum.map(entries, &{&1.operation, &1.actor_type, definition(&1.before)}) == [
             {:update, :api_token_rw, made},
             {:update, :owner_ui, filled},
             {:delete, :owner_ui, renamed}
           ]

    assert Enum.map(entries, &(&1.after && definition(&1.after))) == [filled, renamed, nil]

    assert Enum.uniq(Enum.map(entries, &{&1.resource_type, &1.resource_id})) ==
             [{"view", to_string(view.id)}]
  end

  # User story (security review 2026-10-12, H44):
  # As the operator saving a view's bucket picker,
  # I want the include-all flag and both bucket sets written as one locked,
  # journaled write,
  # so that a refused save changes nothing and a save leaves one trace.
  test "the include-all flag and both sets are one write, or none" do
    core = bucket!("Core").id
    doomed = bucket!("Doomed")
    view = view!("Picker", :all)
    {:ok, _} = Buckets.delete_bucket(owner(), doomed)
    mark = journal_mark()

    :ok = Buckets.set_view_buckets(owner(), view, [core], [], include_all: false)
    refused = Buckets.set_view_buckets(owner(), view, [], [doomed.id], include_all: true)
    assert refused == {:error, :bucket_ids}

    assert [entry] = entries_since(mark)
    assert definition(entry.before) == definition(view.name, true, [], [])
    assert definition(entry.after) == definition(view.name, false, [core], [])
    refute Buckets.get_view(view.id).include_all
    assert Buckets.view_filter(view.id) == {:ok, %{include: [core], exclude: []}}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to define a view as the buckets it includes, or everything, less
  # the buckets it excludes,
  # so that every read of the view asks one filter (ADR-0018).
  #
  # Acceptance criteria:
  # - A bucket named twice in one list counts once (E25 S4, F12).
  # - A view that includes everything says so, whatever set it holds.
  test "a view's filter is its two sets, or everything less one" do
    [%{id: alpha}, %{id: beta}] = [bucket!("Alpha"), bucket!("Beta")]
    view = view!("Twice", [])
    filter = fn -> Buckets.view_filter(view.id) end

    assert filter.() == {:ok, %{include: [], exclude: []}}
    :ok = Buckets.set_view_buckets(owner(), view, [alpha, alpha], [beta, beta, beta])
    assert filter.() == {:ok, %{include: [alpha], exclude: [beta]}}
    {:ok, _} = Buckets.update_view(owner(), view, %{include_all: true})
    assert filter.() == {:ok, %{include: :all, exclude: [beta]}}
  end

  test "a view needs a name, and no two share one" do
    taken = view!("Strategy", :all).name

    for {name, message} <- [{"", "can't be blank"}, {taken, "has already been taken"}] do
      assert {:error, changeset} = Buckets.create_view(owner(), %{name: name})
      assert {name, errors_on(changeset)} == {name, %{name: [message]}}
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a scope that says whether a position or a cash account is in a
  # chosen view, with no view meaning "everything",
  # so that analytics can restrict to a view over the single-count universe
  # without re-querying per holding (ADR-0018, #444).
  #
  # Acceptance criteria:
  # - Each row: the view (what it includes and excludes), the depot's
  #   default, the position's own buckets, the cash account's, and whether
  #   the position and the cash account are in it.
  # - The portfolio's scope and the instance's say the same.
  test "who is in a view" do
    %{portfolio: portfolio, depot: depot, cash: cash} = base_world()
    security = create_security!(name: "Harbor Light Utilities SE", ticker: nil)
    [%{id: core}, %{id: other}] = [bucket!("Core"), bucket!("Krypto")]
    view = view!("Core", [])

    # What the two scopes say of the position and the cash: one answer where
    # they agree.
    in_view = fn view_id ->
      for scope <- [Buckets.load_scope(portfolio.id, view_id), Buckets.load_global_scope(view_id)],
          uniq: true do
        {Buckets.position_in_scope?(scope, depot.id, security.id),
         Buckets.cash_in_scope?(scope, cash.id)}
      end
    end

    for {what, {include, exclude}, default, own, cash_set, expected} <- [
          {"the depot's bucket, inherited", {[core], []}, [core], nil, [core], {true, true}},
          {"another of its own", {[core], []}, [core], [other], [other], {false, false}},
          {"its own, not the depot's", {[core], []}, [other], [core], [], {true, false}},
          {"no buckets of its own", {[core], []}, [core], [], [], {false, false}},
          {"no buckets, in everything", {:all, []}, [core], [], [], {true, true}},
          {"excluded from everything", {:all, [other]}, [core], [other], [other], {false, false}},
          {"excluded wins", {[core], [other]}, [core, other], nil, [core, other], {false, false}}
        ] do
      {sets, all} = if include == :all, do: {[], true}, else: {include, false}
      :ok = Buckets.set_view_buckets(owner(), view, sets, exclude, include_all: all)
      :ok = Buckets.set_depot_default_buckets(owner(), depot, default)
      :ok = Buckets.set_cash_account_buckets(owner(), cash, cash_set)

      :ok =
        if own,
          do: Buckets.set_position_override(owner(), depot, security, own),
          else: Buckets.clear_position_override(owner(), depot, security)

      assert {what, in_view.(view.id)} == {what, [expected]}
    end

    # The last row's buckets, out of the view that excludes one of them.
    assert in_view.(nil) == [{true, true}]
  end

  # User story (fix round, matches-nothing views):
  # As a local portfolio maintainer,
  # I want a view whose resolution matches zero accounts to be detectable,
  # so that the UI can hint "matches no accounts" instead of showing a
  # silent 0 total.
  #
  # Acceptance criteria:
  # - A depot, a cash account or one position's own buckets keep a view
  #   matching; a position with deliberately no buckets does not, nor does a
  #   view whose only bucket was deleted.
  # - Everything, as a view or without one, always matches.
  test "whether a view matches any account" do
    %{depot: depot, cash: cash} = base_world()
    security = create_security!(name: "Harbor Light Utilities SE", ticker: nil)
    solo = bucket!("Solo")
    view = view!("Solo", [solo])
    matches? = &Buckets.scope_matches_any_account?(Buckets.load_global_scope(&1))
    ids = [solo.id]

    for {what, write, matches} <- [
          {"assigned nowhere", fn -> :ok end, false},
          {"a depot", fn -> Buckets.set_depot_default_buckets(owner(), depot, ids) end, true},
          {"no longer", fn -> Buckets.set_depot_default_buckets(owner(), depot, []) end, false},
          {"a cash account", fn -> Buckets.set_cash_account_buckets(owner(), cash, ids) end,
           true},
          {"neither", fn -> Buckets.set_cash_account_buckets(owner(), cash, []) end, false},
          {"no buckets of its own",
           fn -> Buckets.set_position_override(owner(), depot, security, []) end, false},
          {"a position", fn -> Buckets.set_position_override(owner(), depot, security, ids) end,
           true},
          {"its bucket deleted", fn -> elem(Buckets.delete_bucket(owner(), solo), 0) end, false}
        ] do
      assert {what, write.(), matches?.(view.id)} == {what, :ok, matches}
    end

    assert matches?.(view!("All", :all).id)
    assert matches?.(nil)
  end

  # User story (fix round, deleted-view degradation):
  # As a local portfolio maintainer with two tabs open,
  # I want a stale view (deleted in the other tab) to answer not found on
  # every read and write instead of crashing,
  # so that every surface can degrade to the Everything scope.
  test "a view deleted meanwhile answers not found" do
    view = view!("Gone", :all)
    {:ok, _} = Buckets.delete_view(owner(), view)
    mark = journal_mark()

    for {what, answer} <- [
          {"the edit", Buckets.update_view(owner(), view, %{name: "Back"})},
          {"the sets", Buckets.set_view_buckets(owner(), view, [], [])},
          {"the delete", Buckets.delete_view(owner(), view)}
        ],
        do: assert({what, answer} == {what, {:error, :not_found}})

    assert entries_since(mark) == []

    for {what, answer} <- [
          {"the filter", Buckets.view_filter(view.id)},
          {"a portfolio's scope", Buckets.load_scope(1, view.id)},
          {"the instance's scope", Buckets.load_global_scope(view.id)}
        ],
        do: assert({what, answer} == {what, {:error, :view_not_found}})
  end

  # User story (E25 S6 review round, M2):
  # As the operator setting a view's buckets while someone deletes one of them,
  # I want the write refused as naming a bucket that no longer exists,
  # so that it never fails with a server error.
  #
  # Acceptance criteria:
  # - The buckets are checked under the view's lock: one deleted between the
  #   page's read and the write answers `{:error, :bucket_ids}`, and nothing
  #   is written. The delete runs right after the view is locked, inside the
  #   write's transaction, and is rolled back with it.
  test "a bucket deleted while a view's sets are written is refused by name" do
    view = view!("Racing", [])
    [kept, doomed] = [bucket!("Kept"), bucket!("Doomed")]
    mark = journal_mark()

    {answer, other} =
      Interleave.run(
        &(&1.query =~ ~r/FROM "views".*FOR NO KEY UPDATE/s),
        fn -> Buckets.delete_bucket(owner(), doomed) end,
        fn -> Buckets.set_view_buckets(owner(), view, [kept.id, doomed.id], []) end
      )

    assert {answer, elem(other, 0)} == {{:error, :bucket_ids}, :ok}
    assert entries_since(mark) == []
    assert Buckets.view_filter(view.id) == {:ok, %{include: [], exclude: []}}
  end
end
