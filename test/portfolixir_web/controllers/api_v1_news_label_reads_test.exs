defmodule PortfolixirWeb.ApiV1NewsLabelReadsTest do
  # ADR-0056 §7, §9, §14 items 7 and 8 (Sprint 28, N2; plan D-1 criterion
  # 3): the labels in the agent's reads. A label sorts aggregator and
  # thematic stories and never hides an issuer's or a regulator's; the
  # active label is the newest per prompt version; tone is never a filter
  # or a sort key; with no label every read answers. Items are stored
  # through the ingest at times relative to now, labels through the one
  # write; synthetic names and hosts only, no socket.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.NewsFixtures,
    only: [
      category!: 0,
      feed!: 1,
      held!: 3,
      hours_ago: 2,
      label!: 2,
      story!: 2,
      story_of!: 1,
      watched!: 2
    ]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_data: 2, api_errors: 2]

  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.Repo

  setup do
    %{now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  # One aggregator item naming `token`, stored at `at`: its story's id.
  defp aggregator_story!(title, link, at) do
    {:ok, %{stored: 1}} =
      Ingest.ingest(
        feed!(%{class: "aggregator"}),
        [%Parsed{title: title, link: link, source_domain: "wire.example.com"}],
        at
      )

    story_of!(link)
  end

  defp thematic_story!(category, title, link, at) do
    {:ok, %{stored: 1}} =
      Ingest.ingest(
        feed!(%{class: "thematic", category_id: category.id}),
        [%Parsed{title: title, link: link}],
        at
      )

    story_of!(link)
  end

  # Three securities and a category, each with one new story of one class:
  # Northwind an issuer's release, Southwind and Eastwind an aggregator's
  # report, the category a thematic story.
  defp world!(now) do
    world = base_world(name: "Labels", cash_name: "Cash", depot_name: "Depot")
    north = held!(world, "Northwind Harbour Logistics AG", "Northwind")
    south = held!(world, "Southwind Shipping SE", "Southwind")
    east = held!(world, "Eastwind Ferries plc", "Eastwind")
    category = category!()

    issuer = story!(north, title: "Northwind annual report", at: hours_ago(now, 5)).id

    report =
      aggregator_story!("Southwind freight slips", "https://agg.example.com/s", hours_ago(now, 4))

    other =
      aggregator_story!("Eastwind adds a ferry", "https://agg.example.com/e", hours_ago(now, 3))

    theme =
      thematic_story!(
        category,
        "Water tariffs rise",
        "https://theme.example.com/w",
        hours_ago(now, 2)
      )

    %{
      north: north,
      south: south,
      east: east,
      category: category,
      issuer: issuer,
      report: report,
      other: other,
      theme: theme
    }
  end

  defp row_ids(rows), do: Enum.map(rows, & &1["id"])

  # User story (ADR-0056 §7, §14 item 7; plan D-1 criterion 3):
  # As the operator whose agent reads the digest a model's labels sort,
  # I want a label to order and filter only the stories that may be noise —
  # an aggregator's and a thematic feed's — and never to hide what an issuer
  # or a regulator published, whatever materiality a model gave it,
  # so that a mislabelled release still reaches me.
  #
  # Acceptance criteria:
  # - An issuer story labelled materiality 0 appears in the digest at the
  #   default (min_materiality 2); an aggregator story labelled 1 does not,
  #   and is counted in hidden; an aggregator story labelled 2 and a
  #   thematic story labelled 3 do, the thematic one under categories,
  #   without include_unlabeled.
  # - A row names its highest materiality and its stories' event types; the
  #   rows come by highest materiality first, so a label orders them.
  # - min_materiality=0 shows the story labelled 1; min_materiality=3 hides
  #   the one labelled 2 but never the issuer's.
  # - include_unlabeled=true adds an unlabeled aggregator story, never one
  #   labelled below min_materiality.
  # - The digest names the prompt_version its labels are read under, and
  #   unlabeled counts the new stories without a label of it.
  describe "the digest (§14 item 7)" do
    test "a label sorts aggregator and thematic stories and never hides an issuer's",
         %{now: now} do
      w = world!(now)

      label!(w.issuer, materiality: 0, event_type: "noise")
      label!(w.report, materiality: 1, event_type: "macro")
      label!(w.theme, materiality: 3, event_type: "regulatory")

      data = api_data("/api/v1/news/digest")

      assert row_ids(data["rows"]) == [w.north.id]
      assert [%{"materiality" => 0, "event_types" => ["noise"]}] = data["rows"]
      assert [%{"id" => category_id, "materiality" => 3}] = data["categories"]
      assert category_id == w.category.id
      # Southwind's story labelled 1 and Eastwind's unlabeled one.
      assert data["hidden"] == 2
      assert data["unlabeled"] == 1
      assert data["prompt_version"] == "v1"

      # Eastwind's story has no label; Southwind's, labelled below the
      # threshold, stays out.
      data = api_data("/api/v1/news/digest", include_unlabeled: true)
      assert row_ids(data["rows"]) == [w.north.id, w.east.id]
      refute Map.has_key?(List.last(data["rows"]), "materiality")
      assert [%{"id" => ^category_id}] = data["categories"]
      assert data["hidden"] == 1 and data["unlabeled"] == 1

      label!(w.other, materiality: 2, event_type: "product")
      data = api_data("/api/v1/news/digest")

      # Eastwind's story labelled 2 now shows, before Northwind's labelled 0.
      assert row_ids(data["rows"]) == [w.east.id, w.north.id]
      assert data["hidden"] == 1 and data["unlabeled"] == 0

      every = api_data("/api/v1/news/digest", min_materiality: 0)
      assert row_ids(every["rows"]) == [w.east.id, w.south.id, w.north.id]
      assert every["hidden"] == 0

      high = api_data("/api/v1/news/digest", min_materiality: 3)
      assert row_ids(high["rows"]) == [w.north.id]
      assert high["hidden"] == 2
    end

    # User story (ADR-0056 §9, D2: a row names "at most two event types, the
    # most material first"):
    # As the operator's agent reading a security with several new stories,
    # I want its one row to say how material the most material of them is and
    # what kind of event that was,
    # so that a small change never stands where the large one belongs.
    #
    # Acceptance criteria:
    # - Three stories labelled 2, 3 and 1 in the order they came give
    #   materiality 3 and the event types of the 3 and the 2, in that order;
    #   the third type is left out. The oldest and the newest story are not
    #   the most material one.
    test "a row names its highest materiality and two event types, the most material first",
         %{now: now} do
      north = watched!("Northwind Harbour Logistics AG", "Northwind")

      for {title, event_type, materiality} <- [
            {"Northwind raises its outlook", "guidance", 2},
            {"Northwind opens a second terminal", "product", 3},
            {"Northwind issues new shares", "capital_measure", 1}
          ] do
        story = story!(north, title: title, at: hours_ago(now, 1))
        label!(story.id, event_type: event_type, materiality: materiality)
      end

      assert [row] = api_data("/api/v1/news/digest")["rows"]

      assert Map.take(row, ~w(id count materiality event_types)) == %{
               "id" => north.id,
               "count" => 3,
               "materiality" => 3,
               "event_types" => ["product", "guidance"]
             }
    end
  end

  # User story (ADR-0056 §7: "the active label of a cluster is the newest
  # one per prompt_version"):
  # As the operator whose labeller may change its prompt or its model,
  # I want each read to use one prompt version's labels — the newest
  # version unless I name one — and of it each story's newest label,
  # so that materialities from two prompts are never compared in one answer.
  #
  # Acceptance criteria:
  # - Two models label one story under v1: the newer label is the active one.
  # - A label under v2 makes v2 the default: the digest, the list and get
  #   read v2 and name it; a story without a v2 label is unlabeled there.
  # - prompt_version=v1 reads v1's labels; a prompt_version that is not an
  #   identifier answers 422 naming it.
  # - The newest version is that of the label created last (D2), whatever it
  #   is called: v10 follows v9, and a label of v9 written again after v10's
  #   moves no read back to v9.
  # - The active label of a version is the one written last, a label written
  #   again included; of two written at one time the smaller model name's,
  #   whichever was stored first (D2).
  describe "the active label" do
    test "the newest label of the newest prompt version, unless one is named",
         %{now: now} do
      w = world!(now)

      label!(w.report, model: "model-a", materiality: 1, event_type: "macro")
      label!(w.report, model: "model-b", materiality: 3, event_type: "legal")

      list = api_data("/api/v1/news/stories", security_id: w.south.id)
      assert [%{"materiality" => 3, "event_type" => "legal"}] = list["rows"]
      assert list["prompt_version"] == "v1"

      label!(w.other, prompt_version: "v2", materiality: 2, event_type: "product")

      digest = api_data("/api/v1/news/digest")
      assert digest["prompt_version"] == "v2"
      assert row_ids(digest["rows"]) == [w.east.id, w.north.id]

      v2_list = api_data("/api/v1/news/stories", security_id: w.south.id)
      assert [row] = v2_list["rows"]
      refute Map.has_key?(row, "materiality")
      assert v2_list["prompt_version"] == "v2"

      v1 = api_data("/api/v1/news/digest", prompt_version: "v1")
      assert v1["prompt_version"] == "v1"
      assert row_ids(v1["rows"]) == [w.south.id, w.north.id]

      story = api_data("/api/v1/news/stories/#{w.report}", prompt_version: "v1")
      assert story["label"]["materiality"] == 3

      assert %{"prompt_version" => _} = api_errors("/api/v1/news/digest", prompt_version: "v 1")
    end

    test "a label of an older version written again moves no read back to it", %{now: now} do
      w = world!(now)

      label!(w.report, prompt_version: "v9", materiality: 1)
      label!(w.report, prompt_version: "v10", materiality: 2)
      label!(w.report, prompt_version: "v9", materiality: 3)

      digest = api_data("/api/v1/news/digest")
      list = api_data("/api/v1/news/stories", security_id: w.south.id)

      assert {digest["prompt_version"], list["prompt_version"]} == {"v10", "v10"}
      assert [%{"materiality" => 2}] = list["rows"]
    end

    test "the label written last stands, then the one of the smaller model name", %{now: now} do
      w = world!(now)

      materiality = fn security ->
        [row] = api_data("/api/v1/news/stories", security_id: security.id)["rows"]
        row["materiality"]
      end

      for {model, materiality} <- [{"model-a", 1}, {"model-b", 3}, {"model-a", 2}],
          do: label!(w.report, model: model, materiality: materiality)

      assert materiality.(w.south) == 2

      # Two stories, each with a label of either model written at one time;
      # model-a's, a 1, is stored first of one and last of the other.
      written = DateTime.utc_now()

      for {story, models} <- [{w.report, ~w(model-a model-b)}, {w.other, ~w(model-b model-a)}],
          model <- models do
        label = label!(story, model: model, materiality: if(model == "model-a", do: 1, else: 3))
        overwrite!(label, created_at: written, updated_at: written)
      end

      assert {materiality.(w.south), materiality.(w.east)} == {1, 1}
    end
  end

  # User story (ADR-0056 §9, NFR-10):
  # As the operator's agent,
  # I want a story's rows to carry its materiality and event type, and the
  # one-story read its whole label marked as machine-generated,
  # so that I see what a model said and that a model said it.
  #
  # Acceptance criteria:
  # - news.list's story rows carry materiality and event_type when labelled;
  #   min_materiality leaves out aggregator and thematic stories below it,
  #   never an issuer's; on a story's items or the remainder it answers 422
  #   naming it (a label is a story's).
  # - news.get of a story answers label {event_type, materiality, tone,
  #   confidence (a string), thesis_note_id, clause_idx, machine_generated
  #   true}; of an item, no label.
  describe "news.list and news.get" do
    test "rows carry the label, get its whole proposal", %{now: now} do
      w = world!(now)
      story!(w.south, title: "Southwind quarterly release", at: hours_ago(now, 1))
      label!(w.report, materiality: 1, event_type: "macro", tone: -1, confidence: "0.4")

      rows = api_data("/api/v1/news/stories", security_id: w.south.id)["rows"]

      assert [%{"event_type" => nil}, %{"materiality" => 1, "event_type" => "macro"}] =
               Enum.map(rows, &Map.put_new(&1, "event_type", nil))

      filtered = api_data("/api/v1/news/stories", security_id: w.south.id, min_materiality: 2)
      assert [%{"title" => "Southwind quarterly release"}] = filtered["rows"]

      for query <- [[cluster_id: w.report], [assignment: "unassigned"]] do
        errors = api_errors("/api/v1/news/stories", query ++ [min_materiality: 1])
        assert Map.has_key?(errors, "min_materiality"), inspect(query)
      end

      story = api_data("/api/v1/news/stories/#{w.report}")

      assert story["label"] == %{
               "event_type" => "macro",
               "materiality" => 1,
               "tone" => -1,
               "confidence" => "0.4",
               "machine_generated" => true
             }

      item = Repo.get_by!(Item, cluster_id: w.report)
      refute Map.has_key?(api_data("/api/v1/news/items/#{item.id}"), "label")
    end
  end

  # User story (ADR-0056 §7: "tone is never a filter or a sort key"):
  # As the operator,
  # I want every news read to refuse tone as a filter or a sort,
  # so that a model's reading of a story's mood never decides what my
  # agent sees or in which order.
  #
  # Acceptance criteria:
  # - tone, min_tone, tone_min, sort=tone and order=tone, passed to the
  #   list, a story, an item, the digest, the health and the labeller's
  #   read, each answer 422 naming the parameter.
  test "tone is refused as a filter or a sort by every news read", %{now: now} do
    w = world!(now)
    label!(w.report, tone: 1)
    item = Repo.get_by!(Item, cluster_id: w.report)

    paths = [
      {"/api/v1/news/stories", [security_id: w.south.id]},
      {"/api/v1/news/stories/#{w.report}", []},
      {"/api/v1/news/items/#{item.id}", []},
      {"/api/v1/news/digest", []},
      {"/api/v1/news/health", []},
      {"/api/v1/news/unlabeled", [prompt_version: "v2"]}
    ]

    for {path, base} <- paths,
        {key, value} <- [tone: 1, min_tone: 0, tone_min: 0, sort: "tone", order: "tone"] do
      errors = api_errors(path, base ++ [{key, value}])
      assert Map.has_key?(errors, Atom.to_string(key)), "#{path} #{key}: #{inspect(errors)}"
    end
  end

  # User story (ADR-0056 §7 "Fail-open", §14 item 8; plan D-1 criterion 3):
  # As the operator whose labeller may never have run,
  # I want every read to answer as it did before labels existed,
  # so that nothing waits for the labeller.
  #
  # Acceptance criteria:
  # - With no label at all, the digest, the list, a story and an item
  #   answer 200; the digest shows the issuer's story and counts the
  #   aggregator and thematic ones as hidden, as before labels; no answer
  #   carries a materiality, a label or a prompt_version.
  # - Only unlabeled grows: a new story adds one to it, and nothing else in
  #   the digest's counts moves but its own row.
  test "fail-open: with no label every read answers and only unlabeled grows",
       %{now: now} do
    w = world!(now)

    before = api_data("/api/v1/news/digest")
    assert row_ids(before["rows"]) == [w.north.id]
    assert before["hidden"] == 3 and before["unlabeled"] == 4

    story!(w.north, title: "Northwind names a new chief", at: hours_ago(now, 1))
    later = api_data("/api/v1/news/digest")
    assert later["unlabeled"] == 5

    assert Map.drop(later, ~w(rows unlabeled as_of since)) ==
             Map.drop(before, ~w(rows unlabeled as_of since))

    item = Repo.get_by!(Item, cluster_id: w.report)

    for {path, id} <- [
          {"digest", w.north.id},
          {"stories?security_id=#{w.south.id}", w.report},
          {"stories/#{w.report}", w.report},
          {"items/#{item.id}", item.id}
        ] do
      answer = get(api_conn(), "/api/v1/news/" <> path)
      data = json_response(answer, 200)["data"]
      assert row_ids(data["rows"] || [data]) == [id], path

      for field <- ~w("label" "materiality" "prompt_version"),
          do: refute(answer.resp_body =~ field, "#{path} carries #{field}")
    end
  end
end
