defmodule Portfolixir.News.LabelsTest do
  # ADR-0056 §7, §12 and §14 item 6 (Sprint 28, N1): the labels an outside
  # model writes — the table's rules, each refused by the context with a
  # field error and by the database when a row bypasses the context; the one
  # write, closed, idempotent per (cluster, model, prompt version) and
  # journaled under the token that wrote it; and labels that outlive their
  # story. Synthetic names and hosts only, no socket.
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures,
    only: [
      category!: 0,
      feed!: 1,
      label_body: 1,
      label_body: 2,
      security!: 0,
      security!: 1,
      story!: 1,
      story!: 2,
      thesis!: 2,
      thesis!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Label
  alias Portfolixir.News.Retention
  alias Portfolixir.Repo

  @labeller Actor.api_token_rw("labeller")

  # One past the largest id the database can hold.
  @past_bigint 9_223_372_036_854_775_808

  # What a put of `attrs` is refused with, by field; `:created` and so on for
  # one that is not.
  defp refusal(attrs) do
    case News.put_label(@labeller, attrs) do
      {:error, %Ecto.Changeset{} = changeset} -> changeset |> errors_on() |> by_name()
      {:error, errors} -> errors
      {:ok, written, _label} -> written
    end
  end

  defp by_name(errors), do: Map.new(errors, fn {field, messages} -> {"#{field}", messages} end)

  defp refused_fields(attrs) do
    with %{} = errors <- refusal(attrs), do: Map.keys(errors)
  end

  defp entries, do: Journal.list_entries(resource_type: "news_label", limit: 50)

  defp assert_nothing_written do
    assert Repo.aggregate(Label, :count) == 0
    assert entries() == []
  end

  # A new story bound to a category, not to a security.
  defp theme_story!(category),
    do: story!(nil, feed: feed!(%{class: "thematic", category_id: category.id}))

  defp note!(security, attrs) do
    {:ok, note} =
      Knowledge.append_note(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            author: :operator,
            body: "Synthetic entry",
            source_quality: :primary,
            as_of: Date.utc_today()
          },
          attrs
        )
      )

    note
  end

  defp raw_insert(row) do
    columns = Map.keys(row)
    placeholders = Enum.map_join(1..length(columns), ", ", &"$#{&1}")
    sql = "INSERT INTO news_labels (#{Enum.join(columns, ", ")}) VALUES (#{placeholders})"
    Repo.query!("SELECT set_config('portfolixir.journal_actor', 'synthetic-schema-test', true)")

    case Repo.query(sql, Enum.map(columns, &Map.fetch!(row, &1)), mode: :savepoint) do
      {:ok, _result} ->
        :inserted

      {:error, %Postgrex.Error{postgres: %{constraint: constraint}}} when constraint != nil ->
        constraint

      {:error, %Postgrex.Error{postgres: %{code: code}}} ->
        code
    end
  end

  describe "the table (§7)" do
    # User story (ADR-0056 §7):
    # As the operator who lets an outside model label stories,
    # I want every rule of a label's own fields held by the database too,
    # so that a writer that skips the context still cannot store a label
    # outside §7's schema.
    #
    # Acceptance criteria:
    # - The event type is one of the nine; materiality 0 to 3; tone -1, 0
    #   or +1; confidence a decimal from 0 to 1 with at most four places;
    #   machine_generated true; model and prompt version identifiers of at
    #   most 64 characters; a clause only with a thesis note, from 1.
    # - One label per (cluster, model, prompt version); a thesis note that
    #   does not exist is refused by its foreign key.
    # - A write without a journal actor is refused by the guard.
    # - A row inside every rule is stored, its confidence a numeric, never a
    #   float.
    test "every rule of the row is refused by the database" do
      story = story!(security!())
      now = NaiveDateTime.utc_now()

      row = %{
        cluster_id: story.id,
        model: "m",
        prompt_version: "v1",
        event_type: "earnings",
        materiality: 1,
        tone: 0,
        confidence: Decimal.new("0.5"),
        machine_generated: true,
        created_at: now,
        updated_at: now
      }

      note = thesis!(security!("Clause Holder AG"), "Margin falls")

      for {changes, refused} <- [
            {%{cluster_id: 0}, "news_labels_cluster_id_check"},
            {%{event_type: "rumour"}, "news_labels_event_type_check"},
            {%{materiality: 4}, "news_labels_materiality_check"},
            {%{materiality: -1}, "news_labels_materiality_check"},
            {%{tone: 2}, "news_labels_tone_check"},
            {%{tone: -2}, "news_labels_tone_check"},
            {%{confidence: Decimal.new("1.0001")}, "news_labels_confidence_check"},
            {%{confidence: Decimal.new("-0.1")}, "news_labels_confidence_check"},
            {%{confidence: Decimal.new("0.12345")}, "news_labels_confidence_check"},
            {%{machine_generated: false}, "news_labels_machine_generated_check"},
            {%{model: "two words"}, "news_labels_model_check"},
            {%{model: "m\u200B"}, "news_labels_model_check"},
            {%{model: String.duplicate("m", 65)}, :string_data_right_truncation},
            {%{prompt_version: ""}, "news_labels_prompt_version_check"},
            {%{suggested_security_id: 0}, "news_labels_suggested_security_id_check"},
            {%{clause_idx: 1}, "news_labels_clause_check"},
            {%{thesis_note_id: note.id, clause_idx: 0}, "news_labels_clause_check"},
            {%{thesis_note_id: note.id + 1_000_000}, "news_labels_thesis_note_id_fkey"},
            {%{updated_at: NaiveDateTime.add(now, -1)}, "news_labels_updated_at_check"}
          ],
          do: assert({changes, raw_insert(Map.merge(row, changes))} == {changes, refused})

      assert raw_insert(row) == :inserted
      assert raw_insert(%{row | event_type: "noise"}) == "news_labels_cluster_model_version_index"

      Repo.query!("SELECT set_config('portfolixir.journal_actor', '', true)")

      assert {:error, %Postgrex.Error{postgres: %{code: :restrict_violation}}} =
               Repo.query(
                 "UPDATE news_labels SET tone = 1 WHERE cluster_id = $1",
                 [story.id],
                 mode: :savepoint
               )

      %{rows: [[type]]} =
        Repo.query!(
          "SELECT data_type FROM information_schema.columns " <>
            "WHERE table_name = 'news_labels' AND column_name = 'confidence'"
        )

      assert type == "numeric"
    end
  end

  describe "put_label/2 (§7, §14 item 6)" do
    # User story (ADR-0056 §7, §14 item 6):
    # As the operator,
    # I want every label stored with the model and prompt version that made
    # it, marked machine-generated, and journaled under the token that wrote
    # it,
    # so that I can always tell which labeller said what about a story.
    #
    # Acceptance criteria:
    # - A put stores the label's fields, machine_generated true and
    #   created_at, and answers :created; the journal entry is a
    #   `news_label` create under the writer's actor and label, its after
    #   image the label with confidence as a string.
    # - The same (cluster, model, prompt version) again replaces the label
    #   in place (:updated): one row, a journaled update whose before image
    #   is the old label; an optional field not sent is cleared.
    # - The same put a third time changes nothing (:unchanged) and records
    #   no entry.
    # - Another model or prompt version is a label of its own.
    test "stores, replaces in place and journals under the writer's token" do
      security = security!()
      story = story!(security)
      suggested = security!("Harbourline Freight AG")

      assert {:ok, :created, label} =
               News.put_label(
                 @labeller,
                 label_body(story, %{"suggested_security_id" => suggested.id})
               )

      assert %Label{
               cluster_id: cluster_id,
               model: "synthetic-model-1",
               prompt_version: "v1",
               event_type: :earnings,
               materiality: 2,
               tone: 1,
               machine_generated: true,
               suggested_security_id: suggested_id
             } = label

      assert {cluster_id, suggested_id} == {story.id, suggested.id}
      assert Decimal.equal?(label.confidence, Decimal.new("0.85"))
      assert %DateTime{} = label.created_at

      assert [create] = entries()

      assert {create.operation, create.actor_type, create.actor_label} ==
               {:create, :api_token_rw, "labeller"}

      assert create.resource_id == to_string(label.id)
      assert create.after["confidence"] == "0.85"
      assert create.after["machine_generated"] == true

      assert {:ok, :updated, replaced} =
               News.put_label(
                 @labeller,
                 label_body(story, %{
                   "event_type" => "guidance",
                   "tone" => -1,
                   "confidence" => "0.6"
                 })
               )

      assert replaced.id == label.id
      assert {replaced.event_type, replaced.tone} == {:guidance, -1}
      assert replaced.suggested_security_id == nil
      assert Repo.aggregate(Label, :count) == 1

      assert [update, ^create] = entries()
      assert update.operation == :update
      assert update.actor_label == "labeller"
      assert update.before["event_type"] == "earnings"
      assert update.before["suggested_security_id"] == suggested.id
      assert update.after["event_type"] == "guidance"

      assert {:ok, :unchanged, same} =
               News.put_label(
                 @labeller,
                 label_body(story, %{
                   "event_type" => "guidance",
                   "tone" => -1,
                   "confidence" => "0.60"
                 })
               )

      assert same.id == label.id
      assert length(entries()) == 2

      assert {:ok, :created, other_model} =
               News.put_label(@labeller, label_body(story, %{"model" => "synthetic-model-2"}))

      assert {:ok, :created, other_version} =
               News.put_label(@labeller, label_body(story, %{"prompt_version" => "v2"}))

      assert length(Enum.uniq([label.id, other_model.id, other_version.id])) == 3
    end

    # User story (ADR-0056 §7: the schema is the hard limit on what a label
    # can change):
    # As the operator whose labeller is a script driven by a model,
    # I want the label write itself to refuse any key outside §7's fields
    # and any value of the wrong type, by name,
    # so that no caller of the context, the API's or another, can write a
    # security, a tier, a status, a note or a time through a label.
    #
    # Acceptance criteria:
    # - A key outside §7's fields is refused under the key as it was sent, a
    #   key that only looks like a field included: another case, a letter of
    #   another script, a fullwidth form, an invisible or a combining
    #   character, a name of JavaScript's prototype.
    # - A value of the wrong JSON type is refused naming its field and the
    #   type it takes: every field refuses an object and a list, an integer
    #   field a string, a float and a boolean, a text field a number and a
    #   boolean, confidence every JSON number, machine_generated a string and
    #   a number.
    # - Nothing is written or journaled.
    test "a key that is not a label's field is refused as it was sent" do
      keys =
        ~w(security_id tier status notes events feeds assignment created_at updated_at id label) ++
          ~w(Cluster_id CLUSTER_ID __proto__ constructor) ++
          ["m\u0430teriality", "\uFF54one", "tone\u200B", "tone\u0301"]

      errors = story!(security!()) |> label_body(Map.new(keys, &{&1, 1})) |> refusal()

      assert Enum.sort(Map.keys(errors)) == Enum.sort(keys)
      for {key, [message]} <- errors, do: assert(message =~ "is unknown", key)
      assert_nothing_written()
    end

    test "a value of the wrong JSON type is refused, naming its field and the type" do
      story = story!(security!())

      types = [
        {~w(cluster_id materiality tone thesis_note_id clause_idx suggested_security_id),
         "must be an integer", ["1", "+1", 1.0, 2.5, true]},
        {~w(model prompt_version event_type), "must be a string", [7, 1.5, true]},
        {~w(confidence), "must be a decimal string", [0.85, 1, 0, true]},
        {~w(machine_generated), "must be true or false", ["true", 1]}
      ]

      assert types |> Enum.flat_map(&elem(&1, 0)) |> Enum.sort() == Enum.sort(Label.fields())

      for {fields, message, values} <- types,
          field <- fields,
          value <- values ++ [%{"nested" => %{"security_id" => 1}}, [1, 2]] do
        assert {field, value, refusal(label_body(story, %{field => value}))} ==
                 {field, value, %{field => [message]}}
      end

      assert_nothing_written()
    end

    # User story (ADR-0056 §7; ADR-0054 §4; ADR-0003):
    # As the operator reading a label,
    # I want its values held to §7's ranges, its identifiers to visible,
    # bounded text and its confidence to a plain decimal,
    # so that a label is always one of the shapes the record names, a model
    # name cannot hide a character I cannot see, and no spelling a parser is
    # lenient about becomes a stored confidence.
    #
    # Acceptance criteria:
    # - A value outside its field's range or set is refused naming the field,
    #   an id past what the database can hold before any read;
    #   machine_generated is always true.
    # - A model or prompt version that is empty, longer than 64 characters or
    #   holds a space or a line break is refused naming the field; one with an
    #   invisible character naming its code point.
    # - A field a label needs is named when it is missing.
    # - Confidence is ASCII digits with at most one point between them, from 0
    #   to 1, at most four places and 32 bytes; what counts is the value, not
    #   the spelling.
    test "a value outside its field's range is refused, naming the field" do
      story = story!(security!())

      for {field, values} <- [
            {"cluster_id", [0, -1, @past_bigint]},
            {"materiality", [4, -1]},
            {"tone", [2, -2]},
            {"event_type", ["rumour", "Earnings", "EARNINGS", "Elixir.Portfolixir.Repo", ""]},
            {"thesis_note_id", [0, @past_bigint]},
            {"suggested_security_id", [0, @past_bigint]},
            {"machine_generated", [false]},
            {"model", ["", "two words", "-m", String.duplicate("m", 65)]},
            {"prompt_version", ["", "v1\n", String.duplicate("v", 100_000)]}
          ],
          value <- values,
          do:
            assert(
              {field, value, refused_fields(label_body(story, %{field => value}))} ==
                {field, value, [field]}
            )

      for {field, value, code_point} <- [
            {"model", "model\u200B", "U+200B"},
            {"model", "model" <> <<0xE0041::utf8>>, "U+E0041"},
            {"prompt_version", "v1\u202E", "U+202E"},
            {"prompt_version", "v\u00AD1", "U+00AD"}
          ] do
        assert %{^field => [message]} = refusal(label_body(story, %{field => value}))
        assert message =~ "invisible characters" and message =~ code_point
      end

      assert Enum.sort(refused_fields(%{})) ==
               ~w(cluster_id confidence event_type materiality model prompt_version tone)

      assert_nothing_written()

      assert refusal(label_body(story, %{"machine_generated" => true})) == :created
    end

    test "confidence is a plain decimal from 0 to 1, read as its value" do
      story = story!(security!())

      for spelling <-
            ["1.0001", "-0.1", "0.12345", "2", "", " 0.5", "0.5 ", "\t0.5", "0.5\n"] ++
              ["+0.5", ".5", "5.", "1.", "0,5", "1e-1", "0.5e0", "0x1", "0b1", "1_0"] ++
              ["NaN", "Infinity", "\uFF11", "\uFF10.\uFF15", "\u0660.\u0665", "0.9999\u200B"] ++
              [String.duplicate("0", 33)],
          do:
            assert(
              {spelling, refused_fields(label_body(story, %{"confidence" => spelling}))} ==
                {spelling, ["confidence"]}
            )

      assert_nothing_written()

      for {spelling, value} <- [
            {"0", "0"},
            {"1", "1"},
            {"0.1234", "0.1234"},
            {"00.5", "0.5"},
            {"0.50000", "0.5"},
            {String.duplicate("0", 32), "0"}
          ] do
        {:ok, _written, label} =
          News.put_label(@labeller, label_body(story, %{"confidence" => spelling}))

        assert {spelling, Decimal.to_string(label.confidence)} == {spelling, value}
      end
    end

    # User story (ADR-0056 §7: a label is about one story and names only
    # records that exist):
    # As the operator,
    # I want a label refused when its story, its suggested security or its
    # thesis note does not exist, or when the note is not a thesis of the
    # story's own security, or the clause is not one of that thesis's,
    # so that a label never points at something it cannot be about.
    #
    # Acceptance criteria:
    # - A cluster_id that names no story, a suggested_security_id that names
    #   no security: refused naming the field.
    # - A thesis_note_id that names no note, another security's thesis, or a
    #   note of the story's security that is not a thesis: refused naming
    #   thesis_note_id; a category's story names no thesis.
    # - A clause_idx without a thesis note, or outside the thesis's clauses
    #   (line breaks and semicolons split them): refused naming clause_idx;
    #   the last clause is accepted.
    test "refuses a story, a security, a note or a clause that is not there" do
      security = security!()
      story = story!(security)
      theme = theme_story!(category!())
      other = security!("Harbourline Freight AG")
      note = thesis!(security, "Margin falls below 20 %;\nThe CEO leaves; ")
      evidence = note!(security, %{kind: :evidence})

      for {name, story, attrs, field} <- [
            {"no story", story, %{"cluster_id" => story.id + 1_000_000}, "cluster_id"},
            {"no security", story, %{"suggested_security_id" => other.id + 1_000_000},
             "suggested_security_id"},
            {"no note", story, %{"thesis_note_id" => note.id + 1_000_000}, "thesis_note_id"},
            {"another security's thesis", story,
             %{"thesis_note_id" => thesis!(other, "Order book shrinks").id}, "thesis_note_id"},
            {"not a thesis", story, %{"thesis_note_id" => evidence.id}, "thesis_note_id"},
            {"a category's story", theme, %{"thesis_note_id" => note.id}, "thesis_note_id"},
            {"a clause of no thesis", story, %{"clause_idx" => 1}, "clause_idx"},
            {"before the first clause", story, %{"thesis_note_id" => note.id, "clause_idx" => 0},
             "clause_idx"},
            {"past the last clause", story, %{"thesis_note_id" => note.id, "clause_idx" => 3},
             "clause_idx"}
          ],
          do: assert({name, refused_fields(label_body(story, attrs))} == {name, [field]})

      assert_nothing_written()

      last = %{"thesis_note_id" => note.id, "clause_idx" => 2, "materiality" => 3}
      assert {:ok, :created, label} = News.put_label(@labeller, label_body(story, last))
      assert {label.thesis_note_id, label.clause_idx} == {note.id, 2}
      assert refusal(label_body(theme)) == :created
    end

    # User story (ADR-0056 §7: news.unlabeled offers "the active thesis's
    # invalidation_condition split into numbered clauses, with the note id"):
    # As the operator,
    # I want a label's thesis_note_id held to the thesis news.unlabeled
    # offers, the security's current, intact one,
    # so that a label never says a story touches clause 3 of a condition that
    # a newer thesis replaced or a retraction withdrew.
    #
    # Acceptance criteria:
    # - With thesis A (three clauses) superseded by thesis B (one clause), the
    #   labeller's read offers B; a label naming A's clause 3 is refused
    #   naming thesis_note_id.
    # - With the current thesis retracted, the read offers none; a label
    #   naming it is refused naming thesis_note_id.
    test "a label names only the thesis the labeller's read offers" do
      superseded = security!()
      old = thesis!(superseded, "Margin falls; the CEO leaves; the order book shrinks")
      new = thesis!(superseded, "Cash runs out", supersedes_id: old.id)

      retracted = security!("Harbourline Freight AG")
      withdrawn = thesis!(retracted, "Order book shrinks")
      note!(retracted, %{kind: :retraction, supersedes_id: withdrawn.id})

      of_old = %{"thesis_note_id" => old.id, "clause_idx" => 3}
      of_withdrawn = %{"thesis_note_id" => withdrawn.id, "clause_idx" => 1}

      assert refused_fields(label_body(story!(superseded), of_old)) == ["thesis_note_id"]
      assert refused_fields(label_body(story!(retracted), of_withdrawn)) == ["thesis_note_id"]
      assert [%{note_id: offered}] = News.unlabeled("v1", 10).theses
      assert offered == new.id
    end
  end

  # User story (ADR-0056 §9: "short names of at most 20 characters"; the
  # amendment of 2026-11-08, C5):
  # As the operator whose labeller pays for every token it reads,
  # I want every name news.unlabeled answers, the universe's and the
  # categories', cut at 20 characters as the companion counts them,
  # so that a name built of combining marks cannot make one entry cost ten
  # times its share of the budget.
  #
  # Acceptance criteria:
  # - A security and a category, each named with one letter and 254 combining
  #   marks (one grapheme, 255 code points), are answered with a name of at
  #   most 20 code points that begins as theirs does.
  test "the labeller's read cuts a security's and a category's name at 20 characters" do
    security = security!("A" <> String.duplicate("\u0301", 254))

    {:ok, category} =
      Classifications.update_category(Actor.owner_ui(), category!(), %{
        name: "W" <> String.duplicate("\u0302", 254)
      })

    story!(security)
    theme_story!(category)

    assert %{universe: [%{name: "A\u0301" <> _ = of_security}], categories: [named]} =
             News.unlabeled("v1", 10)

    assert %{name: "W\u0302" <> _ = of_category} = named

    for name <- [of_security, of_category],
        do: assert(name |> String.codepoints() |> length() <= 20, name)
  end

  describe "a label outlives its story (§12)" do
    # User story (ADR-0056 §12: labels are kept without limit, they are the
    # labeller's record):
    # As the operator,
    # I want retention to empty the staging area without touching labels,
    # so that a story that ages out does not take its labeller's record
    # with it, and a labelled story never blocks retention.
    #
    # Acceptance criteria:
    # - A labelled story whose item expires is deleted by retention; the
    #   label stays, naming the story's id.
    test "retention deletes the story and keeps its label" do
      at = DateTime.utc_now()
      story = story!(security!(), at: at)
      assert {:ok, :created, label} = News.put_label(@labeller, label_body(story))

      assert {:ok, %{stories_deleted: 1}} = Retention.run(DateTime.add(at, 91 * 86_400))
      assert Repo.get(Cluster, story.id) == nil
      assert %Label{cluster_id: cluster_id} = Repo.get!(Label, label.id)
      assert cluster_id == story.id
    end
  end

  # User story (ADR-0032 §3.3's allowlist):
  # As the operator whose labeller writes many labels a day,
  # I want a label write to invalidate no derived figure,
  # so that labelling news never makes every chart recompute.
  #
  # Acceptance criteria:
  # - A news_label write resolves to no portfolio and no security.
  test "a label write moves no derived figure" do
    assert BlastRadius.for_write("news_label", %Label{}) == []
    assert BlastRadius.securities_for_write("news_label", %Label{}) == []
  end
end
