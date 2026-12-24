defmodule Portfolixir.BucketsTest do
  # A bucket itself: its life, its name, dimension and colour, and what its
  # delete leaves of the sets it stood in. The sets an account or a position
  # carries stand in buckets/assignments_test.exs, the views over them in
  # buckets/views_test.exs, the seed per portfolio in
  # buckets/portfolio_seed_test.exs.
  #
  # A name is unique instance-wide, so each is made unique here: two async
  # tests that write one name wait for each other (#947).
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      bucket!: 1,
      bucket!: 2,
      create_security!: 1,
      policy_rule!: 4,
      unique: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.Bucket
  alias Portfolixir.Buckets.CashAccountBucket
  alias Portfolixir.Buckets.PositionBucketOverride
  alias Portfolixir.Buckets.SecuritiesAccountBucket

  # User story:
  # As a local portfolio maintainer,
  # I want to create, rename and delete buckets through an actor-first context,
  # so that every bucket-definition change is attributable in the audit journal
  # (ADR-0017, ADR-0018).
  #
  # Acceptance criteria:
  # - Each write leaves one entry on the bucket, under its actor, with the
  #   name before and after.
  # - A write on a bucket that is gone answers not found and leaves none.
  test "a bucket's life is journaled, one entry a write" do
    [old, new] = [unique("Old"), unique("New")]
    agent = Actor.api_token_rw("synthetic")
    mark = journal_mark()

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: old})
    {:ok, renamed} = Buckets.update_bucket(agent, bucket, %{name: new})
    assert Buckets.list_buckets() == [renamed]
    assert Buckets.get_bucket!(bucket.id).name == new

    {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), renamed)
    assert Buckets.get_bucket(bucket.id) == nil
    assert Buckets.delete_bucket(Actor.owner_ui(), renamed) == {:error, :not_found}
    assert Buckets.update_bucket(Actor.owner_ui(), renamed, %{name: old}) == {:error, :not_found}

    entries = entries_since(mark)

    assert Enum.map(entries, &{&1.operation, &1.actor_type, &1.before["name"], &1.after["name"]}) ==
             [
               {:create, :owner_ui, nil, old},
               {:update, :api_token_rw, old, new},
               {:delete, :owner_ui, new, nil}
             ]

    assert Enum.uniq(Enum.map(entries, &{&1.resource_type, &1.resource_id})) ==
             [{"bucket", to_string(bucket.id)}]
  end

  test "a bucket needs a name, and no two share one" do
    taken = bucket!("Core").name

    for {name, message} <- [{"", "can't be blank"}, {taken, "has already been taken"}] do
      assert {:error, changeset} = Buckets.create_bucket(Actor.owner_ui(), %{name: name})
      assert {name, errors_on(changeset)} == {name, %{name: [message]}}
    end
  end

  # User story (ADR-0024 modification 2, epic story 2):
  # As a local portfolio maintainer upgrading to the buckets/views model,
  # I want one designated exclusive "scope" bucket dimension,
  # so that scoped totals keep adding up while free tag buckets stay overlapping.
  #
  # Acceptance criteria:
  # - A bucket is a "tag" unless it is made a "scope"; no other dimension is
  #   accepted.
  # - The dimension is fixed at creation: flipping it later could silently
  #   break the at-most-one-scope-bucket invariant on existing assignments. A
  #   rename that names the dimension it has goes through.
  test "a bucket's dimension is chosen when it is made, and stays" do
    create = &Buckets.create_bucket(Actor.owner_ui(), Map.put(&1, :name, unique("Main")))

    assert {:ok, %{dimension: "tag"} = tag} = create.(%{})
    assert {:ok, %{dimension: "scope"}} = create.(%{dimension: "scope"})
    assert {:error, changeset} = create.(%{dimension: "layer"})
    assert errors_on(changeset) == %{dimension: ["is invalid"]}

    assert {:error, changeset} =
             Buckets.update_bucket(Actor.owner_ui(), tag, %{dimension: "scope"})

    assert errors_on(changeset) == %{dimension: ["cannot be changed after creation"]}

    renamed = unique("Primary")

    assert {:ok, %{name: ^renamed, dimension: "tag"}} =
             Buckets.update_bucket(Actor.owner_ui(), tag, %{name: renamed, dimension: "tag"})
  end

  # User story (#770):
  # As the operator,
  # I want a bucket colour accepted only as a six-digit hex value,
  # so that a stored value, which lands in a style attribute, can never carry
  # CSS declarations onto the page.
  #
  # Acceptance criteria:
  # - "#RRGGBB" in either case passes; blank passes (no colour).
  # - Anything else, including a value with a semicolon or url(), is refused.
  test "a colour is six hex digits or none" do
    refused = %{color: ["must be a #RRGGBB colour"]}

    for {color, errors} <- [
          {"#12ab3F", %{}},
          {"#000000", %{}},
          {nil, %{}},
          {"", %{}},
          {"red", refused},
          {"#fff", refused},
          {"#12ab3Fzz", refused},
          {"red;position:fixed;inset:0", refused},
          {"url(https://x)", refused}
        ] do
      changeset = Bucket.changeset(%Bucket{}, %{name: "B", color: color})
      assert {color, errors_on(changeset)} == {color, errors}
    end
  end

  # User story (ADR-0024, epic story 5; fix round, tag/scope dimension safety):
  # As a local portfolio maintainer importing a PP export,
  # I want a tag I enter to reuse the tag bucket of that name or make one, and
  # refused where the name is a scope bucket's,
  # so that the exclusive scope dimension is never silently reused as a tag.
  #
  # Acceptance criteria:
  # - The name counts trimmed; a bucket made for it is journaled under the
  #   import.
  # - A name the text rule refuses is answered as the name's error before it is
  #   looked up (K13).
  # - Neither refusal writes anything.
  test "an import's tag makes a tag bucket or finds the one of its name" do
    name = unique("PP Import")
    mark = journal_mark()

    assert {:ok, %{name: ^name, dimension: "tag"} = bucket} =
             Buckets.ensure_tag_bucket(Actor.import_session(), "  #{name}  ")

    assert [%{operation: :create, actor_type: :import_session, resource_type: "bucket"} = entry] =
             entries_since(mark)

    assert entry.resource_id == to_string(bucket.id)

    assert {:ok, reused} = Buckets.ensure_tag_bucket(Actor.import_session(), name)
    assert reused.id == bucket.id
    assert length(Buckets.list_buckets()) == 1
  end

  test "an import's tag is refused where the name is a scope bucket's" do
    scope = bucket!("Haushalt", "scope")
    mark = journal_mark()

    assert Buckets.ensure_tag_bucket(Actor.import_session(), "  #{scope.name} ") ==
             {:error, :name_taken_by_scope_bucket}

    assert Buckets.list_buckets() == [scope]
    assert entries_since(mark) == []
  end

  test "an import's tag with a control character is the name's error" do
    mark = journal_mark()

    assert {:error, changeset} = Buckets.ensure_tag_bucket(Actor.import_session(), "Tag\u0000")

    assert errors_on(changeset) ==
             %{name: ["must not contain control characters or line breaks"]}

    assert Buckets.list_buckets() == []
    assert entries_since(mark) == []
  end

  # User story (fix round; E25 S4, G17 and G24, #889):
  # As a local portfolio maintainer importing a PP export,
  # I want a tag that cannot be used refused in the preview,
  # so that my import never aborts at the very end with an opaque dump.
  #
  # Acceptance criteria:
  # - Each row: a name and what the pre-check says, as the apply would.
  # - The bound of 100 counts code points, the unit the database counts, not
  #   the characters a reader sees.
  test "a tag's name is checked before the import writes" do
    # One character, three code points.
    marked = "e\u0301\u0301"

    for {what, name, answer} <- [
          {"a new name", "PP Import 2026-07-12", :ok},
          {"a tag bucket's", bucket!("Krypto").name, :ok},
          {"a scope bucket's", bucket!("Firma", "scope").name,
           {:error, :name_taken_by_scope_bucket}},
          {"100 code points", String.duplicate("x", 100), :ok},
          {"101 code points", String.duplicate("x", 101), {:error, :name_too_long}},
          {"33 characters of 99 code points", String.duplicate(marked, 33), :ok},
          {"34 characters of 102 code points", String.duplicate(marked, 34),
           {:error, :name_too_long}},
          {"a NUL", "PP\u0000Import", {:error, {:text, :control_characters}}}
        ] do
      assert {what, Buckets.validate_tag_bucket_name(name)} == {what, answer}
    end
  end

  # User story (E25 S6, F45, G29, T-10):
  # As the operator whose policy rule reads a view,
  # I want deleting a bucket that the view includes or excludes to leave the
  # view's prior sets in the journal,
  # so that the rule's changed finding is traceable to the delete.
  #
  # Acceptance criteria:
  # - The bucket leaves the set it stood in through the journaled set writer:
  #   a `view` entry holds the prior and the new sets, the other set unchanged.
  # - The bucket's own delete entry names every view it was removed from.
  # - No new refusal: the delete succeeds although a rule reads the view.
  test "deleting a bucket takes it out of a view's sets, journaled" do
    world = base_world()
    security = create_security!(name: "Kestrel Industrial Group NV", ticker: nil)

    cap = %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard"
    }

    for side <- [:include, :exclude] do
      [%{id: kept}, %{id: other}] = [bucket!("Core"), bucket!("Family")]
      leaving = bucket!("Tactical")
      view = view!("Long term", [])

      {include, exclude} =
        if side == :include,
          do: {[kept, leaving.id], [other]},
          else: {[kept], [other, leaving.id]}

      :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, include, exclude)
      policy_rule!(world, "Single name at most 10 %, #{side}", cap, view_id: view.id)
      mark = journal_mark()

      assert {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), leaving)

      assert [edited, deleted] = entries_since(mark)
      sets = &{&1["include_bucket_ids"], &1["exclude_bucket_ids"]}

      assert {side, edited.operation, edited.resource_type, edited.resource_id} ==
               {side, :update, "view", to_string(view.id)}

      assert {side, sets.(edited.before)} == {side, {include, exclude}}
      assert {side, sets.(edited.after)} == {side, {[kept], [other]}}

      assert {side, deleted.operation, deleted.resource_id, deleted.before["name"]} ==
               {side, :delete, to_string(leaving.id), leaving.name}

      memberships = deleted.before["memberships"]

      assert {side, memberships["view_include"], memberships["view_exclude"]} ==
               if(side == :include, do: {side, [view.id], []}, else: {side, [], [view.id]})
    end
  end

  # User story (E25 S6, G19, T-10):
  # As the operator who gave a position its own buckets,
  # I want a position whose only specific bucket is deleted to stay at
  # "no buckets (excluded)",
  # so that it does not silently start inheriting its depot's buckets and
  # appear in views that did not contain it.
  #
  # Acceptance criteria:
  # - An override that loses its last bucket is explicit-empty afterwards,
  #   not inherit; one that keeps another bucket keeps it.
  # - The depot's default set and the cash account's set lose the bucket.
  # - Each affected owner gets its own journal entry, and the bucket's delete
  #   entry names them.
  test "an override that loses its last bucket stays without one, each owner journaled" do
    %{depot: depot, cash: cash} = base_world()
    only = create_security!(name: "Harbor Light Utilities SE", ticker: nil)
    both = create_security!(name: "Kestrel Industrial Group NV", ticker: nil)
    tactical = bucket!("Tactical")
    %{id: kept} = bucket!("Long term")

    owner = Actor.owner_ui()
    :ok = Buckets.set_depot_default_buckets(owner, depot, [tactical.id, kept])
    :ok = Buckets.set_cash_account_buckets(owner, cash, [tactical.id])
    :ok = Buckets.set_position_override(owner, depot, only, [tactical.id])
    :ok = Buckets.set_position_override(owner, depot, both, [tactical.id, kept])
    mark = journal_mark()

    assert {:ok, _} = Buckets.delete_bucket(owner, tactical)

    assert Buckets.position_override(depot.id, only.id) == :explicit_empty
    assert Buckets.position_override(depot.id, both.id) == {:explicit, [kept]}
    assert Buckets.depot_default_bucket_ids(depot.id) == [kept]
    assert Buckets.cash_account_bucket_ids(cash.id) == []

    entries = entries_since(mark)

    assert Enum.frequencies_by(entries, &{&1.resource_type, &1.operation}) == %{
             {"depot_bucket_assignment", :update} => 1,
             {"cash_account_bucket_assignment", :update} => 1,
             {"position_bucket_override", :update} => 2,
             {"bucket", :delete} => 1
           }

    assert List.last(entries).before["memberships"] == %{
             "view_include" => [],
             "view_exclude" => [],
             "depot_defaults" => [depot.id],
             "cash_accounts" => [cash.id],
             "position_overrides" => [
               %{"securities_account_id" => depot.id, "security_id" => only.id},
               %{"securities_account_id" => depot.id, "security_id" => both.id}
             ]
           }
  end

  # User story (E25 S6 review round, G19/T-10):
  # As the operator whose sets were stored before the exclusive scope rule
  # held for them,
  # I want deleting an unrelated tag bucket to go through,
  # so that a set the rule would refuse today never blocks a delete that
  # only removes a bucket from it.
  #
  # Acceptance criteria:
  # - The delete succeeds; the override, the depot's, the cash account's and
  #   the view's set keep their other buckets.
  # - Today's writers still refuse such a set.
  test "a stored set with two scope buckets does not block another bucket's delete" do
    %{depot: depot, cash: cash} = base_world()
    security = create_security!(name: "Harbor Light Utilities SE", ticker: nil)
    kept = for name <- ["Scope one", "Scope two"], do: bucket!(name, "scope").id
    tag = bucket!("Tag")
    view = view!("Both", [%{id: hd(kept)}, %{id: List.last(kept)}, tag])

    for {schema, set_owner} <- [
          {SecuritiesAccountBucket, %{securities_account_id: depot.id}},
          {CashAccountBucket, %{cash_account_id: cash.id}},
          {PositionBucketOverride, %{securities_account_id: depot.id, security_id: security.id}}
        ],
        do:
          Repo.insert_all(
            schema,
            for(id <- kept ++ [tag.id], do: Map.put(set_owner, :bucket_id, id))
          )

    assert {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), tag)

    assert Buckets.position_override(depot.id, security.id) == {:explicit, kept}
    assert Buckets.depot_default_bucket_ids(depot.id) == kept
    assert Buckets.cash_account_bucket_ids(cash.id) == kept
    assert {:ok, %{include: included}} = Buckets.view_filter(view.id)
    assert Enum.sort(included) == kept

    assert Buckets.set_position_override(Actor.owner_ui(), depot, security, kept) ==
             {:error, :exclusive_bucket_conflict}
  end
end
