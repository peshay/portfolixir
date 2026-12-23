defmodule Portfolixir.News.AssignTest do
  # ADR-0056 §9: news.assign, an aggregator item assigned by hand or given
  # back to the matcher, journaled under its actor, its stories re-clustered in
  # its transaction, also when the matcher or retention is at work on it: the
  # other writer runs at the exact point through `Portfolixir.Interleave`.
  # Synthetic names and hosts only, no socket.
  use Portfolixir.DataCase, async: true

  import Ecto.Query

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 1,
      aggregator_item!: 2,
      label!: 2,
      security!: 1,
      story!: 2,
      watched!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Interleave
  alias Portfolixir.Journal
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Item
  alias Portfolixir.News.Label
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Stories
  alias Portfolixir.News.Universe
  alias Portfolixir.Repo

  @agent Actor.api_token_rw("synthetic-agent")
  @title "Northwind Harbour reports third quarter results"

  defp ago(amount, unit), do: DateTime.add(DateTime.utc_now(), -amount, unit)

  defp reload(item), do: Repo.get!(Item, item.id)

  defp story(item), do: Repo.get!(Cluster, reload(item).cluster_id)

  defp entries, do: Journal.list_entries(resource_type: "news_item", order: :asc)

  # The securities with a row in the digest of what is new since `position`.
  defp new_since(position) do
    {:ok, ids} = Reads.digest_securities(nil)
    Enum.map(Reads.digest(ids, position, false, 10).rows, & &1.id)
  end

  defp story_rows(security) do
    {:ok, page} = Reads.list({:security, security.id}, limit: 20)
    page.rows
  end

  setup do
    northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
    harbourline = watched!("Harbourline Shipping AG", "Harbourline")
    %{northwind: northwind, harbourline: harbourline}
  end

  # User story (ADR-0056 §9):
  # As the operator whose agent finds an aggregator's item filed under the
  # wrong security, or under none,
  # I want to assign it by hand, or give it back to the matcher, in one
  # journaled write that re-clusters the stories it leaves and joins,
  # so that the item reads in the right security's stories at once and the
  # journal says who moved it.
  #
  # Acceptance criteria:
  # - An aggregator item assigned to a security leaves its story there and
  #   joins the target's stories in the same transaction: the old story is
  #   recounted, and the item joins the target's story of the same event.
  # - Assigning null gives the item back to the matcher's answer now: here
  #   the security its title names, back in that security's story.
  # - Each move is one journal entry, `news_item` update, under the actor,
  #   with the item before and after; assigning what the item already has
  #   writes and journals nothing.
  # - The item enters the target's scope at the assignment (`scope_at`, C3): a
  #   reader that confirmed its position before the assignment, hours after the
  #   item's first sight, reads the target's story as new.
  # - An issuer item, an unknown item and a security that does not exist
  #   are refused, and nothing is written.
  # - A retired security is accepted, though no universe holds it
  #   (characterised).
  test "an item assigned by hand moves between stories in one journaled write", %{
    northwind: northwind,
    harbourline: harbourline
  } do
    release = story!(northwind, title: @title, at: ago(30, :hour))
    other = story!(harbourline, title: @title, at: ago(30, :hour))
    item = aggregator_item!(@title, ago(2, :hour))

    assert {item.assignment, item.security_id} == {:assigned, northwind.id}
    assert %{id: story_id, member_count: 2} = story(item)
    assert story_id == release.id

    position = Reads.as_of()
    assert new_since(position) == []

    assert {:ok, moved} = News.assign_item(@agent, item.id, harbourline.id)
    assert %Item{assignment: :assigned, candidates: []} = moved
    assert moved.security_id == harbourline.id
    assert %{id: story_id, member_count: 2} = story(item)
    assert story_id == other.id
    assert Repo.reload!(release).member_count == 1
    assert DateTime.compare(moved.scope_at, position) == :gt
    assert new_since(position) == [harbourline.id]

    # The same assignment again changes nothing and records nothing.
    assert {:ok, _same} = News.assign_item(@agent, item.id, harbourline.id)
    assert [entry] = entries()
    assert {entry.actor_label, entry.operation} == {"synthetic-agent", :update}
    assert entry.resource_id == to_string(item.id)
    assert entry.before["security_id"] == northwind.id
    assert entry.after["security_id"] == harbourline.id
    # An item is read by no walk, quote, rate or rule: no derived value moves.
    assert BlastRadius.for_write("news_item", %Item{}) == []
    assert BlastRadius.securities_for_write("news_item", %Item{}) == []

    # Back to the matcher: the title names Northwind Harbour.
    assert {:ok, back} = News.assign_item(@agent, item.id, nil)
    assert back.security_id == northwind.id
    assert %{id: story_id, member_count: 2} = story(item)
    assert story_id == release.id
    assert Repo.reload!(other).member_count == 1
    assert length(entries()) == 2

    issuer_item = Repo.get_by!(Item, cluster_id: release.id, class: :issuer)

    assert {:error, %{"news_id" => [message]}} =
             News.assign_item(@agent, issuer_item.id, harbourline.id)

    assert message =~ "issuer"
    assert {:error, %{"security_id" => [_]}} = News.assign_item(@agent, item.id, 2_000_000_000)
    assert {:error, :not_found} = News.assign_item(@agent, 2_000_000_000, harbourline.id)
    assert length(entries()) == 2
  end

  test "null gives an item the matcher's answer now: ambiguous, out of any story", %{
    northwind: northwind,
    harbourline: harbourline
  } do
    item = aggregator_item!("Northwind Harbour and Harbourline agree on a joint venture")
    assert %Item{assignment: :ambiguous, cluster_id: nil} = item

    {:ok, assigned} = News.assign_item(@agent, item.id, harbourline.id)
    assert %Item{assignment: :assigned, cluster_id: cluster_id} = assigned
    assert is_integer(cluster_id)

    {:ok, undone} = News.assign_item(@agent, item.id, nil)
    assert %Item{assignment: :ambiguous, cluster_id: nil, security_id: nil} = undone
    assert undone.candidates == Enum.sort([northwind.id, harbourline.id])
    refute Repo.get(Cluster, cluster_id)
  end

  test "null on an item the matcher still leaves unassigned writes and journals nothing" do
    item = aggregator_item!("A harbour somewhere reports results")
    assert item.assignment == :unassigned

    assert {:ok, after_null} = News.assign_item(@agent, item.id, nil)
    assert after_null == item
    assert reload(item) == item
    assert entries() == []
  end

  # User story (ADR-0056 C3, §9):
  # As the operator whose agent gives an ambiguous item back to the matcher
  # after a third security started naming it,
  # I want the item to enter the new candidate's remainder now,
  # so that a view holding that security reads it as new.
  #
  # Acceptance criteria:
  # - null on an item ambiguous between two securities, which a third now also
  #   names (first seen 8 days ago, outside the re-match's window), keeps it
  #   ambiguous with three candidates and stamps `scope_at` with the time of
  #   the write.
  test "null on an ambiguous item whose candidates change stamps scope_at anew" do
    before = DateTime.utc_now()
    item = aggregator_item!("Northwind Harbour and Harbourline at Quayside", ago(8, :day))
    assert %Item{assignment: :ambiguous, candidates: [_, _]} = item

    watched!("Quayside Terminals AG", "Quayside")
    assert reload(item).candidates == item.candidates

    assert {:ok, moved} = News.assign_item(@agent, item.id, nil)
    assert %Item{assignment: :ambiguous, candidates: [_, _, _]} = moved
    assert DateTime.compare(moved.scope_at, before) == :gt
  end

  test "an item assigned to a retired security is accepted, out of the universe" do
    {:ok, retired} =
      Catalog.update_security(Actor.owner_ui(), security!("Retired Harbour AG"), %{
        is_retired: true
      })

    item = aggregator_item!(@title)

    assert {:ok, moved} = News.assign_item(@agent, item.id, retired.id)
    assert moved.security_id == retired.id
    refute retired.id in Enum.map(Universe.members(), & &1.id)
  end

  # User story (ADR-0056 §8: the story becomes promoted and links the note;
  # §12: a promoted item is kept as the note's source):
  # As the operator's agent assigning items by hand,
  # I want an item kept in a security's research log refused by news.assign,
  # so that a note's source never moves to another security, nor into the
  # queue, and „kept“ never claims another security's entry.
  #
  # Acceptance criteria:
  # - An aggregator item promoted to a note is refused naming news_id, both for
  #   another security and for null; the item stays as it was and nothing is
  #   journaled for it.
  # - The note is named by a story of its own security and by none of the
  #   other's.
  test "an item kept in the research log is not assigned", %{
    northwind: northwind,
    harbourline: harbourline
  } do
    item = aggregator_item!("Northwind Harbour wins a synthetic terminal contract")
    assert item.security_id == northwind.id

    {:ok, note} =
      News.append_note_from_story(
        @agent,
        %{"security_id" => northwind.id, "author" => "agent", "body" => "Kept."},
        item.cluster_id
      )

    assert %Item{status: :promoted} = kept = reload(item)

    for target <- [harbourline.id, nil],
        do: assert({:error, %{"news_id" => [_]}} = News.assign_item(@agent, item.id, target))

    assert reload(item) == kept
    assert entries() == []
    assert [%{note_ids: [note_id]}] = story_rows(northwind)
    assert note_id == note.id
    assert story_rows(harbourline) == []
  end

  # User story (ADR-0056 §7, §9):
  # As the operator whose labeller rates stories and suggests securities,
  # I want a label to stay with its story, and its suggestion never to move an
  # item by itself,
  # so that only news.assign assigns, and no label ends on another event.
  #
  # Acceptance criteria:
  # - A label with suggested_security_id leaves every item where it was.
  # - An item leaving a labelled story leaves the label on the story the
  #   remaining member holds; the story it joins keeps its own.
  test "a label's suggestion moves nothing", %{northwind: northwind, harbourline: harbourline} do
    item = aggregator_item!(@title)
    label!(item.cluster_id, suggested_security_id: harbourline.id)
    assert {reload(item), item.security_id} == {item, northwind.id}
  end

  test "a labelled story keeps its label when one member leaves; the target keeps its own", %{
    harbourline: harbourline
  } do
    stays = aggregator_item!(@title)
    leaves = aggregator_item!(@title)
    assert reload(leaves).cluster_id == stays.cluster_id
    label = label!(stays.cluster_id, materiality: 3)

    target = story!(harbourline, title: "Harbourline reports third quarter results")
    target_label = label!(target.id, materiality: 1, model: "synthetic-model-2")

    assert {:ok, _moved} = News.assign_item(@agent, leaves.id, harbourline.id)

    assert reload(stays).cluster_id == stays.cluster_id
    assert story(leaves).security_id == harbourline.id
    assert Repo.get!(Label, label.id).cluster_id == stays.cluster_id
    assert Repo.get!(Label, target_label.id).cluster_id == target.id
  end

  # User story (plan D-8 carry-forward 5, the order lens):
  # As the operator whose agent assigns an item while the matcher or
  # retention is at work on it,
  # I want the assignment to act on the item as it is when it holds the
  # item's lock, never on what it read before,
  # so that no story is left pointing at an item that moved, and no item is
  # written that retention has removed.
  #
  # Acceptance criteria:
  # - The matcher assigning the item (and folding it into a story) between
  #   the assignment's first read and its lock: the assignment takes it out
  #   of that story and into the target's; no story of the matcher's
  #   security holds it.
  # - Retention removing the item at that point: the assignment answers
  #   not found and journals nothing.
  test "an assignment racing the matcher acts on the item the matcher left", %{
    northwind: northwind,
    harbourline: harbourline
  } do
    story!(harbourline, title: @title)
    item = aggregator_item!("Northwind Harbur reports third quarter results")
    assert %Item{assignment: :unassigned, cluster_id: nil} = item

    first_read? = fn %{query: query, params: params} ->
      query =~ ~s(FROM "news_items") and params == [item.id]
    end

    # The matcher, meanwhile, learns the misspelt name: the identity
    # change's re-match files the item under Northwind and into a story.
    matcher = fn ->
      {:ok, _} =
        Catalog.update_security(Actor.owner_ui(), northwind, %{
          news_aliases: [
            %{token: "Northwind Harbour", context: [], case: "insensitive"},
            %{token: "Northwind Harbur", context: [], case: "insensitive"}
          ]
        })

      Repo.get!(Item, item.id)
    end

    {result, matched} =
      Interleave.run(first_read?, matcher, fn ->
        News.assign_item(@agent, item.id, harbourline.id)
      end)

    assert %Item{security_id: matched_id, cluster_id: story_id} = matched
    assert matched_id == northwind.id and is_integer(story_id)

    assert {:ok, %Item{security_id: target}} = result
    assert target == harbourline.id
    assert reload(item).security_id == harbourline.id
    assert story(item).security_id == harbourline.id

    refute Repo.exists?(
             from(c in Cluster,
               join: i in Item,
               on: i.cluster_id == c.id,
               where: c.security_id == ^northwind.id and i.id == ^item.id
             )
           )
  end

  test "an assignment racing retention answers not found", %{
    northwind: northwind,
    harbourline: harbourline
  } do
    item = aggregator_item!(@title)
    assert item.security_id == northwind.id

    first_read? = fn %{query: query, params: params} ->
      query =~ ~s(FROM "news_items") and params == [item.id]
    end

    retention = fn ->
      Stories.remove(
        {:security, northwind.id},
        "en",
        from(i in Item, where: i.id == ^item.id),
        DateTime.utc_now()
      )
    end

    {result, {:ok, %{items: 1}}} =
      Interleave.run(first_read?, retention, fn ->
        News.assign_item(@agent, item.id, harbourline.id)
      end)

    # The removal ran inside the assignment's transaction (Interleave), so
    # the assignment's rollback takes it back: only the answer is read.
    assert result == {:error, :not_found}
    assert entries() == []
  end
end
