defmodule Portfolixir.LockRace.NewsPromotionLabelMergeOrderTest do
  # A promotion of a story into the research log, and a label written on a
  # story, each against a merge of the security they name, raced on two real
  # connections by the lock-order harness (`Portfolixir.LockRace`). Every news
  # writer takes the securities before any news row (`Portfolixir.LockTable`,
  # row 13). The merge holds both securities `FOR UPDATE` and then updates
  # the source's items and stories. The promotion holds its story's members
  # `FOR UPDATE`, and its note's foreign key asks the security `FOR KEY
  # SHARE`. The label write holds its story `FOR KEY SHARE`, which the
  # merge's update of the story's security waits for, and asks the suggested
  # security `FOR KEY SHARE`. A writer that took its news row first would
  # close a cycle with the merge; the harness fails a race that ends in a
  # deadlock.
  #
  # async: false -- the races share a scratch database. Every name and host
  # is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.MergeWorlds, only: [failed: 1, merge_securities: 2]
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

  # Two securities of one name (the merge's resolvability guard), the source
  # with a story of one item.
  defp world(name) do
    [source, target] = for _ <- 1..2, do: security!("#{name} AG")
    %{source: source, target: target, story: story!(source)}
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp merge(w), do: merge_securities(w.source, w.target)

  # The source's story kept as a note on the source.
  defp promote(w) do
    note = %{"security_id" => w.source.id, "author" => "agent", "body" => "Synthetic."}
    News.append_note_from_story(agent(), note, w.story.id)
  end

  # A label on the source's story that suggests the source.
  defp label(w) do
    News.put_label(agent(), %{
      "cluster_id" => w.story.id,
      "model" => "synthetic-model-1",
      "prompt_version" => "v1",
      "event_type" => "earnings",
      "materiality" => 2,
      "tone" => 1,
      "confidence" => "0.85",
      "suggested_security_id" => w.source.id
    })
  end

  # User story (ADR-0044; ADR-0050 §9; ADR-0056):
  # As the operator merging a duplicate while an agent keeps one of its
  # stories in the research log,
  # I want the two to take turns,
  # so that the note lands on a security that stays, or is refused, and
  # neither writer is aborted by a deadlock.
  #
  # Acceptance criteria:
  # - A promotion holding its story's members: the merge waits for it, finds
  #   a note on its source and refuses for it.
  # - A merge holding the securities: the promotion waits at the security,
  #   holding nothing; the merge moves the story to the target, and the
  #   promotion refuses it as another security's story.
  describe "a promotion and a security merge" do
    test "a promotion holding its story's members: the merge then refuses for the note",
         %{db: db} do
      w = world("Promotion Merge Quay")
      promotion = {fn -> promote(w) end, LockRace.locks?("news_items")}

      assert {{:ok, _note}, {:error, {:refused, guards}}} =
               LockRace.race!(db, promotion, fn -> merge(w) end)

      assert :research_notes in failed(guards)
    end

    test "a merge holding the securities: the promotion then refuses the moved story",
         %{db: db} do
      w = world("Merge Promotion Quay")
      merge = {fn -> merge(w) end, LockRace.locks?("securities")}

      assert {{:ok, _record, :applied}, {:error, %{"cluster_id" => [_refused]}}} =
               LockRace.race!(db, merge, fn -> promote(w) end)
    end
  end

  # User story (ADR-0050 §9; ADR-0056):
  # As the operator merging a duplicate while an agent labels one of its
  # stories and suggests the duplicate for it,
  # I want the two to take turns,
  # so that no label suggests a security that is gone, and neither writer is
  # aborted by a deadlock.
  #
  # Acceptance criteria:
  # - A label write holding its story: the merge waits for it and applies.
  # - A merge holding the securities: the label write waits at the security,
  #   holding no row; the merge deletes the source, and the write refuses the
  #   suggestion.
  describe "a label write and a security merge" do
    test "a label write holding its story: the merge then applies", %{db: db} do
      w = world("Label Merge Quay")
      label = {fn -> label(w) end, LockRace.locks?("news_clusters", "FOR KEY SHARE")}

      assert {{:ok, _written, _label}, {:ok, _record, :applied}} =
               LockRace.race!(db, label, fn -> merge(w) end)
    end

    test "a merge holding the securities: the label write then refuses the suggestion",
         %{db: db} do
      w = world("Merge Label Quay")
      merge = {fn -> merge(w) end, LockRace.locks?("securities")}

      assert {{:ok, _record, :applied}, {:error, changeset}} =
               LockRace.race!(db, merge, fn -> label(w) end)

      assert {"names no security", _} = changeset.errors[:suggested_security_id]
    end
  end
end
