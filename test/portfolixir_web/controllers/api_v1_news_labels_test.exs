defmodule PortfolixirWeb.ApiV1NewsLabelsTest do
  # ADR-0056 §7 and §14 item 6: the label write over the API and the
  # labeller's one read. A label is written by a script driven by an outside
  # model, so this file reads every request as a labeller that wants to write
  # more than a label. Which value a field takes and what a label may name is
  # labels_test's; the read's budget is api_v1_news_budget_test's. Synthetic
  # names and hosts only, no socket.
  #
  # Sync: a label is journaled under its token's name, and the tokens' names
  # are the application's configuration.
  use PortfolixirWeb.ConnCase

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.NewsFixtures
  import Portfolixir.PPExport, only: [isin: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Journal
  alias Portfolixir.News.Label
  alias Portfolixir.Repo

  @labeller_token String.duplicate("l", 40)
  @agent_token String.duplicate("a", 40)

  setup %{conn: conn} do
    previous = Application.get_env(:portfolixir, :api_tokens)

    Application.put_env(:portfolixir, :api_tokens, [
      {"labeller", @labeller_token},
      {"mcp", @agent_token}
    ])

    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, previous) end)

    security = security!()
    %{conn: api_conn(conn, @labeller_token), security: security, story: story!(security)}
  end

  # A put of `body`: JSON text, or a map to write as JSON.
  defp put_body(conn, body, query \\ "")

  defp put_body(conn, body, query) when is_binary(body),
    do: put(conn, "/api/v1/news/labels" <> query, body)

  defp put_body(conn, body, query), do: put_body(conn, Jason.encode!(body), query)

  defp put_label(conn, label), do: put_body(conn, %{label: label})

  defp label(story, attrs \\ %{}) do
    Map.merge(
      %{
        "cluster_id" => story.id,
        "model" => "synthetic-model-1",
        "prompt_version" => "v1",
        "event_type" => "earnings",
        "materiality" => 2,
        "tone" => 1,
        "confidence" => "0.85"
      },
      attrs
    )
  end

  defp entries, do: Journal.list_entries(resource_type: "news_label", limit: 50)

  # The errors a refused put answers with, having written nothing.
  defp refused!(conn) do
    %{"errors" => errors} = json_response(conn, 422)
    assert Repo.aggregate(Label, :count) == 0, "a refused put stored a label"
    assert entries() == [], "a refused put journaled"
    errors
  end

  defp refused_keys!(conn), do: conn |> refused!() |> Map.keys()

  # User story (ADR-0056 §7, §14 item 6):
  # As the operator whose labeller is a script an outside model drives,
  # I want PUT /api/v1/news/labels to store exactly one label and answer it
  # compactly, and the journal to name the token that wrote it,
  # so that I can tell which labeller said what, and a second run of the
  # same labeller corrects its label instead of piling up copies.
  #
  # Acceptance criteria:
  # - A new label answers 201 with its fields, confidence as a string,
  #   machine_generated true and its times; null fields are left out.
  # - The same (cluster, model, prompt version) answers 200 and replaces
  #   the label in place; an equal put answers 200 and journals nothing.
  # - Each entry names the token that wrote it: the labeller's token, or
  #   the agent's when the agent's token writes.
  describe "PUT /api/v1/news/labels" do
    test "stores a label, replaces it in place, and journals the token", %{
      conn: conn,
      story: story
    } do
      created = conn |> put_label(label(story)) |> json_response(201) |> Map.fetch!("data")

      assert %{
               "cluster_id" => cluster_id,
               "model" => "synthetic-model-1",
               "prompt_version" => "v1",
               "event_type" => "earnings",
               "materiality" => 2,
               "tone" => 1,
               "confidence" => "0.85",
               "machine_generated" => true
             } = created

      assert cluster_id == story.id
      assert {:ok, _at, 0} = DateTime.from_iso8601(created["created_at"])

      for absent <- ~w(thesis_note_id clause_idx suggested_security_id),
          do: refute(Map.has_key?(created, absent), absent)

      replaced =
        conn
        |> put_label(label(story, %{"tone" => -1, "confidence" => "0.5"}))
        |> json_response(200)
        |> Map.fetch!("data")

      assert replaced["id"] == created["id"]
      assert {replaced["tone"], replaced["confidence"]} == {-1, "0.5"}

      assert conn
             |> put_label(label(story, %{"tone" => -1, "confidence" => "0.50"}))
             |> json_response(200)

      assert [update, create] = entries()
      assert {create.operation, update.operation} == {:create, :update}

      for entry <- [create, update] do
        assert {entry.actor_type, entry.actor_label} == {:api_token_rw, "labeller"}
        assert entry.resource_id == to_string(created["id"])
      end

      conn
      |> api_conn(@agent_token)
      |> put_label(label(story, %{"model" => "synthetic-model-2"}))
      |> json_response(201)

      assert [by_agent | _] = entries()
      assert by_agent.actor_label == "mcp"
      assert Repo.aggregate(Label, :count) == 2
    end
  end

  describe "the closed schema of the write" do
    # User story (ADR-0056 §7, plan D-1 criterion 2: a label can change
    # nothing but a label):
    # As the operator,
    # I want a label put that names any field outside §7 refused whole,
    # naming each such field, inside or beside the label or in the query,
    # so that a labeller cannot move a story to a security, rate a source,
    # promote an item, write a note or set a time through its one write.
    #
    # Acceptance criteria:
    # - Keys outside §7 inside the label: 422 naming each as it was sent, one
    #   that only looks like a field included.
    # - A key beside the label in the body or in the query, and a label in
    #   the query beside the body's: 422 naming it, never dropped.
    # - A label that is no object, or missing: 422 naming label.
    # - Nothing is stored or journaled.
    test "a field outside it is refused, naming it, wherever it is sent", %{
      conn: conn,
      story: story
    } do
      outside =
        ~w(security_id tier status notes events feeds assignment created_at) ++
          ["id", "CLUSTER_ID", "tone\u200B"]

      body = %{label: label(story)}

      for {name, body, query, refused} <- [
            {"inside the label", %{label: label(story, Map.new(outside, &{&1, "x"}))}, "",
             Enum.sort(outside)},
            {"beside the label", Map.put(body, :security_id, 1), "", ["security_id"]},
            {"in the query", body, "?tier=primary", ["tier"]},
            {"an outside field of a label in the query", body, "?label[security_id]=1",
             ["label"]},
            {"a field of a label in the query", body, "?label[tone]=1", ["label"]},
            {"text for a label in the query", body, "?label=x", ["label"]},
            {"a text", %{label: "earnings"}, "", ["label"]},
            {"a number", %{label: 42}, "", ["label"]},
            {"a list", %{label: [label(story)]}, "", ["label"]},
            {"null", %{label: nil}, "", ["label"]},
            {"no label", %{}, "", ["label"]}
          ],
          do: assert({name, conn |> put_body(body, query) |> refused_keys!()} == {name, refused})
    end

    # User story (ADR-0056 §7; ADR-0003: decimals are strings in the API):
    # As the operator,
    # I want a value the label's schema does not take answered with 422
    # naming its field and what is wrong with it,
    # so that a labeller's script learns what to correct.
    #
    # Acceptance criteria:
    # - One value each that the type check, the ranges, the text rule and the
    #   records a label names refuse: 422 with the field and its message.
    test "a value it does not take answers 422, naming the field and the reason", %{
      conn: conn,
      story: story
    } do
      for {field, value, reason} <- [
            {"confidence", 0.85, "must be a decimal string"},
            {"materiality", 4, "must be less than or equal to 3"},
            {"model", "model\u200B", "U+200B"},
            {"cluster_id", story.id + 1_000_000, "names no story"}
          ] do
        errors = conn |> put_label(label(story, %{field => value})) |> refused!()
        assert %{^field => [message]} = errors
        assert {field, Map.keys(errors), message =~ reason} == {field, [field], true}
      end
    end

    # User story (the security lens: another body encoding):
    # As the operator,
    # I want a label sent form-encoded, through the method override, or as a
    # top-level JSON array refused whole,
    # so that no parser but JSON's can carry a label, and no parser's own key
    # (`_method`, `_json`) passes for one.
    #
    # Acceptance criteria:
    # - A form-encoded PUT of every label field: 422 naming the integer fields
    #   (a form carries only strings).
    # - A form-encoded POST with _method=PUT: 422 naming _method.
    # - A JSON array body: 422 naming _json.
    test "a form, a method override and a top-level array carry no label", %{
      conn: conn,
      story: story
    } do
      form = label(story) |> Enum.map(fn {k, v} -> {"label[#{k}]", to_string(v)} end)
      form_conn = put_req_header(conn, "content-type", "application/x-www-form-urlencoded")

      assert form_conn |> put_body(URI.encode_query(form)) |> refused_keys!() ==
               ~w(cluster_id materiality tone)

      override = URI.encode_query([{"_method", "PUT"} | form])
      assert "_method" in (form_conn |> post("/api/v1/news/labels", override) |> refused_keys!())

      assert "_json" in (conn |> put_body([%{label: label(story)}]) |> refused_keys!())
    end

    # User story (the security lens: JSON's own ambiguities):
    # As the operator,
    # I want a duplicated key read one way only — the value the shape check
    # and the ranges saw is the value stored and answered, never a mix — and
    # numbers that only look like integers refused,
    # so that a body two parsers would read differently cannot store a value
    # the checks did not see.
    #
    # Acceptance criteria:
    # - materiality given twice: the first counts, for the checks and for the
    #   stored label. (The companion's JSON.parse keeps the last, but it
    #   encodes again what it validated, so no duplicate reaches the API
    #   through it.) So does the first of two labels.
    # - materiality 1.0, 1e0 and 2E0: 422 naming it; -0 is the integer 0.
    test "a duplicated key is read once, and a float that equals an integer is refused", %{
      conn: conn,
      story: story
    } do
      # The label as JSON text, so that a key may stand in it twice.
      text = fn model, materialities ->
        "{" <> rest =
          story |> label(%{"model" => model}) |> Map.delete("materiality") |> Jason.encode!()

        "{" <> Enum.map_join(materialities, &~s("materiality":#{&1},)) <> rest
      end

      for materialities <- [["4", "3"], ["1.0"], ["1e0"], ["2E0"]] do
        answer = put_body(conn, ~s({"label":#{text.("m", materialities)}}))
        assert {materialities, refused_keys!(answer)} == {materialities, ["materiality"]}
      end

      for {model, body, read} <- [
            {"twice", ~s({"label":#{text.("twice", ["3", "4"])}}), 3},
            {"two-labels", ~s({"label":#{text.("two-labels", ["1"])},"label":"x"}), 1},
            {"minus-zero", ~s({"label":#{text.("minus-zero", ["-0"])}}), 0}
          ] do
        answered = conn |> put_body(body) |> json_response(201) |> get_in(["data", "materiality"])
        assert {model, answered} == {model, read}
        assert Repo.get_by!(Label, model: model).materiality == read
        assert hd(entries()).after["materiality"] == read
      end
    end

    # User story (AGENTS.md: no atom from external input):
    # As the operator,
    # I want an unknown key and an unknown event type to make no atom,
    # so that a labeller cannot fill the VM's atom table through the one
    # write it has.
    #
    # Acceptance criteria:
    # - After a put of 20 unknown keys and one of an unknown event type,
    #   refused naming them, none of those names exists as an atom.
    test "unknown keys and event types make no atom", %{conn: conn, story: story} do
      new = "zz#{System.unique_integer([:positive])}"
      keys = for n <- 1..20, do: "#{new}k#{n}"

      assert conn |> put_label(label(story, Map.new(keys, &{&1, 1}))) |> refused_keys!() ==
               Enum.sort(keys)

      assert conn |> put_label(label(story, %{"event_type" => new})) |> refused_keys!() ==
               ["event_type"]

      assert Enum.filter([new | keys], &atom?/1) == []
    end
  end

  defp atom?(name) do
    is_atom(String.to_existing_atom(name))
  rescue
    ArgumentError -> false
  end

  # User story (ADR-0056 §7; plan D-1 criterion 2: a label can change nothing
  # but a label):
  # As the operator,
  # I want a label put, accepted or refused, to leave every other record as
  # it was, and no other method to reach a label,
  # so that the labeller's token reaching the API changes the labels and the
  # journal and nothing else.
  #
  # Acceptance criteria:
  # - A refused put naming security_id, tier and status changes no table; an
  #   accepted one naming a suggested security and a thesis changes the
  #   labels and the journal alone.
  # - POST, PATCH and DELETE on /news/labels answer 404.
  describe "what a put reaches" do
    test "it changes nothing but a label", %{conn: conn, story: story, security: security} do
      other = security!("Harbourline Freight AG")
      note = thesis!(security, "Margin falls")
      before = fingerprint()

      more = %{"security_id" => other.id, "tier" => "primary", "status" => "promoted"}
      assert conn |> put_label(label(story, more)) |> refused_keys!() == Enum.sort(Map.keys(more))
      assert fingerprint() == before

      named = %{
        "suggested_security_id" => other.id,
        "thesis_note_id" => note.id,
        "clause_idx" => 1,
        "materiality" => 3
      }

      stored = conn |> put_label(label(story, named)) |> json_response(201) |> Map.fetch!("data")
      assert Map.take(stored, Map.keys(named)) == named

      # The journal and the derived values' version events ride every
      # journaled write.
      now = fingerprint()
      changed = for {table, was} <- before, now[table] != was, do: table

      assert Enum.sort(changed) == ~w(audit_journal derived_data_version_events news_labels)
    end

    test "no other method reaches one", %{conn: conn, story: story} do
      body = Jason.encode!(%{label: label(story)})

      for method <- [:post, :patch, :delete] do
        answer = dispatch(conn, @endpoint, method, "/api/v1/news/labels", body)
        assert {method, answer.status} == {method, 404}
      end
    end
  end

  # -- news.unlabeled ----------------------------------------------------------

  defp unlabeled(conn, query),
    do: get(conn, "/api/v1/news/unlabeled?" <> URI.encode_query(query))

  defp unlabeled!(conn, query),
    do: conn |> unlabeled(query) |> json_response(200) |> Map.fetch!("data")

  defp row_ids(data), do: Enum.map(data["rows"], & &1["id"])

  # User story (ADR-0056 §7, the labeller's one read):
  # As the labeller (a script and an outside model),
  # I want the stories that have no label of my prompt version, with what a
  # label needs — the title, the excerpt, the domain, the tier and the time
  # — and once per answer the securities I may name and each story's
  # security's thesis split into numbered clauses,
  # so that one read gives me everything to label a batch, and a story I
  # labelled does not come back.
  #
  # Acceptance criteria:
  # - GET /api/v1/news/unlabeled?prompt_version= answers rows without a
  #   label of that version from any model: id, security_id (or
  #   category_id), title, excerpt, domain, tier, at; newest first. A story
  #   labelled under another version is listed.
  # - universe: once per answer, every security of the news universe and
  #   of the rows, each id, a name of at most 20 characters and its ISIN
  #   when it has one; categories once for the category rows.
  # - theses: per security of the rows with an intact thesis that states an
  #   invalidation condition, the note id and the condition's clauses split
  #   at line breaks and semicolons, numbered from 1 (idx), the numbering
  #   the label write checks clause_idx against. A thesis of a security with
  #   no story in the answer is not listed; nor is a retracted one
  #   (labels_test).
  # - limit 10 by default, at most 25; truncated when more stories match.
  describe "GET /api/v1/news/unlabeled" do
    test "lists the stories without a label of the version, with the universe and clauses", %{
      conn: conn,
      story: story,
      security: security
    } do
      {:ok, watched} =
        Catalog.update_security(
          Actor.owner_ui(),
          watched!("Harbourline Freight Holdings International AG", "Harbourline"),
          %{isin: isin("XS", 1)}
        )

      labelled = story!(watched)
      later = story!(security)

      note = thesis!(security, "Margin falls below 20 %;\nThe CEO leaves; \n\nNet debt doubles")
      of_watched = thesis!(watched, "Order book shrinks")

      conn
      |> put_label(label(labelled, %{"model" => "another-model"}))
      |> json_response(201)

      data = unlabeled!(conn, prompt_version: "v1")

      assert %{"prompt_version" => "v1", "limit" => 10, "truncated" => false} = data
      assert row_ids(data) == [later.id, story.id]

      [row | _] = data["rows"]
      assert row["security_id"] == security.id
      assert Map.keys(row) == ~w(at domain id security_id tier title)
      assert {row["tier"], row["domain"]} == {"primary", "ir.example.com"}

      assert Enum.sort_by(data["universe"], & &1["id"]) == [
               %{"id" => security.id, "name" => "Northwind Harbour L…"},
               %{"id" => watched.id, "name" => "Harbourline Freight…", "isin" => watched.isin}
             ]

      assert data["theses"] == [
               %{
                 "security_id" => security.id,
                 "note_id" => note.id,
                 "clauses" => [
                   %{"idx" => 1, "text" => "Margin falls below 20 %"},
                   %{"idx" => 2, "text" => "The CEO leaves"},
                   %{"idx" => 3, "text" => "Net debt doubles"}
                 ]
               }
             ]

      refute Map.has_key?(data, "categories")

      under_v2 = unlabeled!(conn, prompt_version: "v2")
      assert row_ids(under_v2) == [later.id, labelled.id, story.id]
      assert Enum.map(under_v2["theses"], & &1["note_id"]) == [note.id, of_watched.id]

      of_clause = &label(story, %{"thesis_note_id" => note.id, "clause_idx" => &1})
      assert conn |> put_label(of_clause.(4)) |> json_response(422)
      assert conn |> put_label(of_clause.(3)) |> json_response(201)
      assert conn |> unlabeled!(prompt_version: "v1") |> row_ids() == [later.id]
    end

    test "pages by limit, and a category's story names its category", %{
      conn: conn,
      security: security
    } do
      feed = feed!(%{class: "issuer", security_id: security.id})
      for _n <- 1..25, do: story!(security, feed: feed)

      page = fn query ->
        data = unlabeled!(conn, [prompt_version: "v1"] ++ query)
        {length(data["rows"]), data["limit"], data["truncated"]}
      end

      assert page.([]) == {10, 10, true}
      assert page.(limit: 100) == {25, 25, true}

      category = category!()

      story!(nil,
        feed: feed!(%{class: "thematic", category_id: category.id}),
        title: "Water utilities face new rules",
        excerpt: "Regulators propose a new tariff rule."
      )

      data = unlabeled!(conn, prompt_version: "v1", limit: 1)

      assert [%{"category_id" => category_id} = row] = data["rows"]
      assert category_id == category.id
      refute Map.has_key?(row, "security_id")
      assert row["excerpt"] == "Regulators propose a new tariff rule."
      assert data["categories"] == [%{"id" => category.id, "name" => "Water"}]
      assert data["theses"] == []
    end

    # User story (the closed read; ADR-0054 §4 for the version it filters by):
    # As the operator,
    # I want the labeller's read closed like every news read,
    # so that a misspelt parameter is never taken for a filter that ran.
    #
    # Acceptance criteria:
    # - No prompt_version, an empty one, one with an invisible character, a
    #   space or 65 characters: 422 naming prompt_version.
    # - An unknown parameter, a list or a map, a label's fields included: 422
    #   naming it; a limit of 0 or text: 422 naming limit.
    test "an unknown, missing or malformed parameter answers 422 naming it", %{conn: conn} do
      for {query, refused} <- [
            {[], "prompt_version"},
            {[prompt_version: ""], "prompt_version"},
            {[prompt_version: "v1\u200B"], "prompt_version"},
            {[prompt_version: "v 1"], "prompt_version"},
            {[prompt_version: String.duplicate("v", 65)], "prompt_version"},
            {[{"prompt_version[]", "v1"}], "prompt_version"},
            {[prompt_version: "v1", limit: 0], "limit"},
            {[prompt_version: "v1", limit: "ten"], "limit"},
            {[prompt_version: "v1", security_id: 1], "security_id"},
            {[{"prompt_version", "v1"}, {"label[cluster_id]", 1}], "label"}
          ] do
        %{"errors" => errors} = conn |> unlabeled(query) |> json_response(422)
        assert {query, Map.keys(errors)} == {query, [refused]}
      end
    end
  end
end
