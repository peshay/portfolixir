defmodule PortfolixirWeb.ApiV1NotesTest do
  # The research log over the API (ADR-0044 §§1, 4, 7; its amendment of
  # 2026-11-06): append, the reads, and the thesis state in the security's
  # detail. What an entry may hold is held by
  # test/portfolixir/knowledge_test.exs, a malformed parameter by
  # api_v1_read_param_bounds_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, create_security!: 1]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge

  @finding %{
    "kind" => "evidence",
    "body" => "Synthetic finding.",
    "source_quality" => "primary",
    "as_of" => "2026-08-01"
  }

  defp log(security), do: "/api/v1/securities/#{security.id}/notes"

  defp post_note(security, attrs),
    do: api_request(:post, log(security), %{"note" => Map.merge(@finding, attrs)})

  defp posted!(security, attrs),
    do: security |> post_note(attrs) |> json_response(201) |> Map.fetch!("data")

  defp append!(security, attrs) do
    base = %{
      security_id: security.id,
      author: "agent",
      kind: "evidence",
      body: "finding",
      source_quality: "primary",
      as_of: ~D[2026-08-01]
    }

    {:ok, note} = Knowledge.append_note(Actor.owner_ui(), Map.merge(base, attrs))
    note
  end

  # User story (ADR-0044 §§2–4, §7.1; #750):
  # As the operating agent,
  # I want to append an entry to a security's research log and read the log
  # newest first,
  # so that my next run starts from one call, and a refuted finding is
  # withdrawn by a retraction, never by an edit or a delete.
  #
  # Acceptance criteria:
  # - An entry is answered as stored and journaled under the API token.
  # - The log lists the newest first, names what superseded an entry, carries
  #   the thesis state derived from it and says that entries never vanish.
  # - There is no PATCH, PUT or DELETE route for the log or an entry.
  test "an entry is appended, listed newest first and withdrawn by a retraction" do
    security = create_security!(name: "Log Co.")

    thesis =
      posted!(security, %{
        "kind" => "thesis",
        "body" => "Pricing power holds through 2027.",
        "conviction" => "high",
        "invalidation_condition" => "gross margin below 40% for two quarters",
        "time_stop" => "2027-06-30",
        "source_url" => "https://example.invalid/ir/annual"
      })

    assert {id, thesis} = Map.pop!(thesis, "id")
    assert {written, thesis} = Map.pop!(thesis, "inserted_at")
    assert {:ok, _} = NaiveDateTime.from_iso8601(written)

    assert thesis == %{
             "security_id" => security.id,
             "author" => "agent",
             "machine_generated" => false,
             "kind" => "thesis",
             "body" => "Pricing power holds through 2027.",
             "source_url" => "https://example.invalid/ir/annual",
             "source_quality" => "primary",
             "as_of" => "2026-08-01",
             "supersedes_id" => nil,
             "superseded_by_ids" => [],
             "superseded" => false,
             "valid_until" => nil,
             "conviction" => "high",
             "invalidation_condition" => "gross margin below 40% for two quarters",
             "time_stop" => "2027-06-30",
             "headline" => nil,
             "event_type" => nil,
             "tone" => nil,
             "news_label_id" => nil
           }

    assert [%{actor_type: :api_token_rw}] = Journal.list_entries(resource_type: "security_note")

    retraction =
      posted!(security, %{
        "kind" => "retraction",
        "body" => "Guided down twice; thesis withdrawn.",
        "supersedes_id" => id,
        "as_of" => "2026-08-20"
      })

    data = api_data(log(security))
    assert data["security_id"] == security.id
    assert [newest, oldest] = data["entries"]
    assert {newest["id"], newest["superseded"]} == {retraction["id"], false}
    assert {oldest["id"], oldest["superseded"]} == {id, true}
    assert oldest["superseded_by_ids"] == [newest["id"]]

    assert %{
             "status" => "retracted",
             "derived_from_entry_id" => ^id,
             "retracted_by_entry_id" => withdrawn_by
           } = data["thesis_state"]

    assert withdrawn_by == newest["id"]
    assert data["log_note"] =~ "never updated, never deleted"

    for verb <- [:patch, :put, :delete],
        path <- [log(security), "#{log(security)}/#{id}", "/api/v1/notes/#{id}"],
        do: assert({verb, path, api_request(verb, path).status} == {verb, path, 404})
  end

  # User story (ADR-0044 §2):
  # As the operating agent writing an entry,
  # I want one the log cannot take refused under its fields,
  # so that I correct it instead of losing the finding.
  #
  # Acceptance criteria:
  # - A value outside its closed set and a marker on a kind that takes none
  #   answer 422 on the field; a body that is no object, on what it needs.
  # - A security that does not exist answers 404, on the append and the list.
  test "an entry the log cannot take is refused, and an unknown security not found" do
    security = create_security!(name: "Strict Co.")

    for {attrs, errors} <- [
          {%{"kind" => "hunch", "source_quality" => "vibes"},
           %{"kind" => ["is invalid"], "source_quality" => ["is invalid"]}},
          {%{"kind" => "thesis", "headline" => "A headline"},
           %{"headline" => ["is only recorded on an evidence or event_result entry"]}}
        ],
        do: assert(security |> post_note(attrs) |> json_response(422) == %{"errors" => errors})

    no_object = api_request(:post, log(security), %{"note" => "garbage"})
    assert %{"errors" => %{"body" => ["can't be blank"]}} = json_response(no_object, 422)
    assert api_data(log(security))["entries"] == []

    unknown = "/api/v1/securities/999999/notes"
    not_found = %{"errors" => %{"detail" => "not found"}}
    assert :post |> api_request(unknown, %{"note" => %{}}) |> json_response(404) == not_found
    assert api_conn() |> get(unknown) |> json_response(404) == not_found
  end

  # User story (ADR-0044 §4, #766):
  # As the operator reading the research log,
  # I want an entry's author to say who wrote it,
  # so that an agent cannot record an entry as mine or drop the marker of a
  # machine-made one.
  #
  # Acceptance criteria:
  # - What the body says of the author, the marker or a news label is not
  #   taken: an entry over the API is the agent's.
  test "the server states where an entry came from, not the body" do
    security = create_security!(name: "Author Co.")

    claim = %{"author" => "operator", "machine_generated" => true, "news_label_id" => 7}
    entry = posted!(security, claim)

    assert {entry["author"], entry["machine_generated"], entry["news_label_id"]} ==
             {"agent", false, nil}

    assert [%{author: :agent, machine_generated: false}] = Knowledge.list_notes(security.id)
  end

  # User story (ADR-0044, amendment of 2026-11-06):
  # As the operating agent keeping a finding worth drawing on the chart,
  # I want to state its headline, event type and tone with the entry,
  # so that the operator sees it at its date without opening the log.
  #
  # Acceptance criteria:
  # - The append answers the three, and so does the log.
  test "an entry takes a headline, an event type and a tone" do
    security = create_security!(name: "Markers AG")
    markers = %{"headline" => "Guidance raised", "event_type" => "guidance", "tone" => 1}

    entry = posted!(security, markers)
    assert Map.take(entry, Map.keys(markers)) == markers
    assert api_data(log(security))["entries"] == [entry]
  end

  # User story (ADR-0044 §1; #749):
  # As the operating agent reading a security,
  # I want its thesis state in the detail,
  # so that I get the current thesis without reducing the log myself.
  #
  # Acceptance criteria:
  # - The detail carries the state with the entry it derives from, `none`
  #   while the log is empty; a listing carries it as null.
  test "a security's detail carries the thesis state, a listing does not" do
    security = create_security!(name: "State Co.")
    path = "/api/v1/securities/#{security.id}"

    assert %{"status" => "none", "basis" => basis} = api_data(path)["thesis_state"]
    assert basis =~ "research log"

    thesis =
      append!(security, %{
        kind: "thesis",
        body: "compounder",
        conviction: "medium",
        time_stop: ~D[2027-01-01]
      })

    assert Map.delete(api_data(path)["thesis_state"], "basis") == %{
             "status" => "intact",
             "thesis" => "compounder",
             "conviction" => "medium",
             "invalidation_condition" => nil,
             "time_stop" => "2027-01-01",
             "as_of" => "2026-08-01",
             "derived_from_entry_id" => thesis.id,
             "retracted_by_entry_id" => nil,
             "last_reviewed_at" => "2026-08-01",
             "last_reviewed_by" => "agent"
           }

    assert [%{"thesis_state" => nil}] =
             api_data("/api/v1/securities?projection=full&query=State")
  end

  # User story (ADR-0044 §7.2–7.4; #750):
  # As the operating agent running review hygiene,
  # I want the positions nobody wrote on for a time, the entries that still
  # need a primary source, and the blocks about to end,
  # so that the weekly run asks three questions instead of re-reading the log.
  #
  # Acceptance criteria:
  # - Each read answers its rows and echoes its parameters and its rule; the
  #   unreviewed read's names the kinds that move a quantity, deliveries
  #   included.
  test "the three reviews name what is due" do
    world = base_world()
    stale = create_security!(name: "Stale Co.", ticker: "STAL")
    fresh = create_security!(name: "Fresh Co.", ticker: "FRSH")
    for security <- [stale, fresh], do: buy!(world, security, quantity: "1", price: "10")

    today = Clock.today()
    last = Date.add(today, -200)
    append!(stale, %{as_of: last})
    rumour = append!(fresh, %{as_of: Date.add(today, -3), source_quality: "awareness"})
    block = append!(fresh, %{kind: "decision", body: "no adds", valid_until: Date.add(today, 4)})

    unreviewed = api_data("/api/v1/notes/unreviewed?days=90")
    assert {unreviewed["days"], unreviewed["as_of"]} == {90, Date.to_iso8601(today)}
    assert unreviewed["basis"] =~ "Held securities"
    assert unreviewed["basis"] =~ "inbound_delivery"
    refute unreviewed["basis"] =~ "buy/sell"

    assert unreviewed["positions"] == [
             %{
               "security_id" => stale.id,
               "security_name" => "Stale Co.",
               "isin" => nil,
               "ticker_symbol" => "STAL",
               "last_entry_as_of" => Date.to_iso8601(last),
               "days_since_last_entry" => 200
             }
           ]

    uncorroborated = api_data("/api/v1/notes/uncorroborated")
    assert [%{"id" => id, "source_quality" => "awareness"}] = uncorroborated["entries"]
    assert id == rumour.id
    assert uncorroborated["basis"] =~ "not primary"

    expiring = api_data("/api/v1/notes/expiring?days=7")
    assert expiring["days"] == 7
    assert expiring["basis"] =~ "valid_until"
    assert [%{"id" => id, "days_until_expiry" => 4}] = expiring["entries"]
    assert id == block.id

    assert api_data("/api/v1/notes/expiring?days=2")["entries"] == []
  end

  # User story (ADR-0044 §7; #750):
  # As the operating agent narrowing a review,
  # I want an absent or empty parameter to mean its default and the answer to
  # say what it used,
  # so that a review never covers less than I think.
  #
  # Acceptance criteria:
  # - Without `days` the unreviewed read takes 90 and the expiring one 30.
  # - A `security_id` keeps one security's entries; `include_superseded=true`
  #   brings the superseded ones back.
  test "a review says the days, the security and the entries it covered" do
    edge = create_security!(name: "Edge Co.")
    other = create_security!(name: "Other Co.")
    first = append!(edge, %{source_quality: "unverified"})
    second = append!(edge, %{source_quality: "unverified", supersedes_id: first.id})
    third = append!(other, %{source_quality: "unverified"})

    for query <- ["", "?days="] do
      assert api_data("/api/v1/notes/unreviewed" <> query)["days"] == 90
      assert api_data("/api/v1/notes/expiring" <> query)["days"] == 30
    end

    for {query, security_id, superseded, listed} <- [
          {"", nil, false, [second, third]},
          {"?security_id=&include_superseded=", nil, false, [second, third]},
          {"?security_id=#{edge.id}", edge.id, false, [second]},
          {"?security_id=#{edge.id}&include_superseded=true", edge.id, true, [first, second]}
        ] do
      data = api_data("/api/v1/notes/uncorroborated" <> query)
      ids = Enum.sort(Enum.map(data["entries"], & &1["id"]))

      assert {query, data["security_id"], data["include_superseded"], ids} ==
               {query, security_id, superseded, Enum.map(listed, & &1.id)}
    end
  end
end
