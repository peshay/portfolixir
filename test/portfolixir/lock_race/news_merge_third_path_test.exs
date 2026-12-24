defmodule Portfolixir.LockRace.NewsMergeThirdPathTest do
  # Sprint 30 closing act, the edge-case and order lens: a third path into
  # the security merge's rows (#1457's rule, "every news writer takes the
  # securities before any news row"; `Portfolixir.LockTable`, row 13). A
  # merge holds both securities `FOR UPDATE` and then UPDATEs the source's
  # items and stories (`News.reassign_security/3`). Finding 2: a promotion
  # held its story's members `FOR UPDATE` and then INSERTed the note, whose
  # foreign key asked the security `FOR KEY SHARE`; it now takes the
  # security first. Finding 3: a label write held its story `FOR KEY SHARE`
  # and then asked the suggested security `FOR KEY SHARE`, while the
  # merge's UPDATE of the story's `security_id` (a column of a unique
  # index) asks the story `FOR UPDATE`; it now checks the suggested
  # security first. A deadlock fails the race.
  #
  # async: false -- the races share a scratch database. Every name and host
  # is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [merge_securities: 2]
  import Portfolixir.NewsFixtures, only: [security!: 1, story!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.Repo

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # Two securities of one name (the merge's resolvability guard), the source
  # with a story of one item.
  defp world(name) do
    [source, target] = for _ <- 1..2, do: security!("#{name} AG")
    %{source: source, target: target, story: story!(source)}
  end

  defp merge(w), do: merge_securities(w.source, w.target)

  test "a promotion holding its story's members, then a merge of the story's security",
       %{db: db} do
    w = world("Promotion Merge Quay")

    {promoted, merged} =
      LockRace.race!(
        db,
        {fn ->
           News.append_note_from_story(
             agent(),
             %{"security_id" => w.source.id, "author" => "agent", "body" => "Synthetic."},
             w.story.id
           )
         end, LockRace.locks?("news_items")},
        fn -> merge(w) end
      )

    # The promotion commits first; the merge, released, then finds a note on
    # its source and refuses on its `research_notes` guard -- never a
    # deadlock.
    assert {:ok, _note} = promoted
    assert {:error, {:refused, guards}} = merged
    assert :research_notes in for(%{passed: false, code: code} <- guards, do: code)
  end

  test "a merge holding the securities, then a promotion of the source's story", %{db: db} do
    w = world("Merge Promotion Quay")

    {merged, promoted} =
      LockRace.race!(
        db,
        {fn -> merge(w) end, LockRace.locks?("securities")},
        fn ->
          News.append_note_from_story(
            agent(),
            %{"security_id" => w.source.id, "author" => "agent", "body" => "Synthetic."},
            w.story.id
          )
        end
      )

    # The promotion waits at the security, holding nothing; the merge moves
    # the story to the target, and the promotion, released, refuses it as
    # another security's story.
    assert {:ok, _record, :applied} = merged
    assert {:error, %{"cluster_id" => [_refused]}} = promoted
  end

  test "a label write holding its story, suggesting the source, then a merge", %{db: db} do
    w = world("Label Merge Quay")

    attrs = %{
      "cluster_id" => w.story.id,
      "model" => "synthetic-model-1",
      "prompt_version" => "v1",
      "event_type" => "earnings",
      "materiality" => 2,
      "tone" => 1,
      "confidence" => "0.85",
      "suggested_security_id" => w.source.id
    }

    {labelled, merged} =
      LockRace.race!(
        db,
        {fn -> News.put_label(agent(), attrs) end,
         LockRace.locks?("news_clusters", "FOR KEY SHARE")},
        fn -> merge(w) end
      )

    assert {:ok, _written, _label} = labelled
    assert {:ok, _record, :applied} = merged
  end

  test "a merge holding the securities, then a label write suggesting the source", %{db: db} do
    w = world("Merge Label Quay")

    attrs = %{
      "cluster_id" => w.story.id,
      "model" => "synthetic-model-1",
      "prompt_version" => "v1",
      "event_type" => "earnings",
      "materiality" => 2,
      "tone" => 1,
      "confidence" => "0.85",
      "suggested_security_id" => w.source.id
    }

    {merged, labelled} =
      LockRace.race!(
        db,
        {fn -> merge(w) end, LockRace.locks?("securities")},
        fn -> News.put_label(agent(), attrs) end
      )

    # The label write waits at the security, holding no row; the merge
    # deletes the source, and the write, released, refuses the suggestion.
    assert {:ok, _record, :applied} = merged
    assert {:error, changeset} = labelled
    assert {"names no security", _} = changeset.errors[:suggested_security_id]
  end
end
