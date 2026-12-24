defmodule PortfolixirWeb.Api.V1.SecurityEventControllerTest do
  # What an event may say stands in knowledge/security_event_test.exs, which
  # events a read finds in knowledge/events_test.exs; an unknown or merged-away
  # security in merged_away_reads_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 2, create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge.Events
  alias PortfolixirWeb.Api.V1.SecurityEventController

  @event %{kind: "earnings", date: "2026-11-04", timing: "exact", source_quality: "primary"}

  defp event!(security, attrs) do
    attrs = @event |> Map.put(:security_id, security.id) |> Map.merge(Map.new(attrs))
    {:ok, event} = Events.create_event(Actor.owner_ui(), attrs)
    event
  end

  defp ids(data), do: Enum.map(data["events"], & &1["id"])

  # User story (FR-44, ADR-0048 §5.1, §6):
  # As the operator's agent,
  # I want to record and read one security's calendar over the JSON API,
  # so that a date I must not miss is kept where the instance keeps it and
  # not in a local file I rebuild from the holdings.
  #
  # Acceptance criteria:
  # - A POST records the event and answers 201 with its fields.
  # - The GET lists that security's events, soonest first, with the closed
  #   sets echoed as strings.
  test "records and lists one security's events" do
    security = create_security!(name: "Cal Co", ticker: "CAL")
    path = "/api/v1/securities/#{security.id}/events"

    stated = %{
      "kind" => "earnings",
      "date" => "2026-11-04",
      "timing" => "exact",
      "source_url" => "https://example.invalid/ir",
      "source_quality" => "primary",
      "checked_at" => "2026-09-19",
      "note" => "Q3 report"
    }

    created = :post |> api_request(path, %{event: stated}) |> json_response(201)
    assert Map.take(created["data"], Map.keys(stated)) == stated
    assert %{"confirmed" => false, "id" => id} = created["data"]
    assert created["data"]["security_id"] == security.id

    sooner = event!(security, date: ~D[2026-10-01])

    data = api_data(path)
    assert data["security_id"] == security.id
    assert ids(data) == [sooner.id, id]
    assert List.last(data["events"]) == created["data"]
    assert data["events_note"] =~ "books nothing"
  end

  # Acceptance criteria (ADR-0048 §4):
  # - A rescheduled date is a PATCH on the same row, and a duplicate is
  #   removed with a DELETE; both are journaled by the context.
  test "reschedules and removes an event" do
    event = event!(create_security!(name: "Move Co", ticker: "MOV"), [])
    path = "/api/v1/security_events/#{event.id}"
    change = %{event: %{date: "2026-11-11", confirmed: true}}

    %{"data" => moved} = :patch |> api_request(path, change) |> json_response(200)

    assert {moved["id"], moved["date"], moved["confirmed"]} == {event.id, "2026-11-11", true}

    assert :delete |> api_request(path) |> response(204) == ""
    assert Events.count_events() == 0
  end

  # User story (ADR-0048 §2, §5.2 — the read the agent is missing):
  # As the operator's agent planning a purchase,
  # I want the dates due in the next N days across the whole catalog,
  # so that a candidate I do not own yet cannot have an invisible date.
  #
  # Acceptance criteria:
  # - The default scope is the whole catalog, never what is held.
  # - The payload states the scope it applied, so the answer is
  #   self-describing (FR-13).
  test "upcoming covers the catalog by default and states its scope" do
    held = create_security!(name: "Owned Co", ticker: "OWN")
    buy!(base_world(), held)
    candidate = create_security!(name: "Wanted Co", ticker: "WNT")

    owned = event!(held, date: Date.add(Clock.today(), 3))
    wanted = event!(candidate, date: Date.add(Clock.today(), 4))

    all = api_data("/api/v1/events/upcoming?days=30")
    assert {all["days"], all["held_only"], ids(all)} == {30, false, [owned.id, wanted.id]}
    assert all["scope_note"] =~ "whole catalog"
  end

  # Acceptance criteria (ADR-0048 §5.3, §5.4):
  # - The "did it happen?" queue and the "nobody re-read this" queue are two
  #   separate reads: an event read again today is not stale, one confirmed
  #   long ago is.
  # - Never checked counts as stale, with a null age rather than a number.
  test "answers the unconfirmed-past and the stale reads" do
    security = create_security!(name: "Queue Co", ticker: "QUE")
    today = Clock.today()
    past = Date.add(today, -5)

    unread = event!(security, date: past)
    read_today = event!(security, date: past, checked_at: today)

    read_long_ago =
      event!(security, date: past, confirmed: true, checked_at: Date.add(today, -40))

    assert ids(api_data("/api/v1/events/unconfirmed")) == [unread.id, read_today.id]

    stale = api_data("/api/v1/events/stale?days=30")
    ages = Enum.map(stale["events"], &{&1["id"], &1["days_since_checked"]})
    assert {stale["days"], ages} == {30, [{unread.id, nil}, {read_long_ago.id, 40}]}
  end

  # Acceptance criteria (ADR-0048 §2, §5.2 to §5.4):
  # - The three reads across the catalog take a kind and `held_only=true`, the
  #   two queues one security too; each lists only what matches the filter it
  #   echoes.
  test "a read across the catalog lists what the filter it echoes lets through" do
    today = Clock.today()
    held = create_security!(name: "Held Co", ticker: "HLD")
    buy!(base_world(), held)
    candidate = create_security!(name: "Candidate Co", ticker: "CND")

    # Two that are due and were read today; two that are past, unconfirmed and
    # never checked, in both queues.
    [due, past] =
      for attrs <- [[date: Date.add(today, 3), checked_at: today], [date: Date.add(today, -3)]] do
        %{held: event!(held, attrs), dividend: event!(candidate, [kind: "ex_dividend"] ++ attrs)}
      end

    kind = %{"kind" => "ex_dividend"}
    held_only = %{"held_only" => true}
    one = %{"security_id" => candidate.id}

    for {read, filter, listed} <- [
          {"upcoming", kind, due.dividend},
          {"upcoming", held_only, due.held},
          {"unconfirmed", kind, past.dividend},
          {"unconfirmed", held_only, past.held},
          {"unconfirmed", one, past.dividend},
          {"stale", kind, past.dividend},
          {"stale", held_only, past.held},
          {"stale", one, past.dividend}
        ] do
      data = api_data("/api/v1/events/#{read}?#{URI.encode_query(filter)}")
      assert {read, Map.take(data, Map.keys(filter)), ids(data)} == {read, filter, [listed.id]}
    end
  end

  # User story (#811's bounded-list contract, applied to `days`):
  # As the agent calling the calendar reads,
  # I want an absurd horizon capped and echoed the way an absurd limit is,
  # so that a number nobody meant is an answer rather than a 500 or a
  # request that never returns.
  #
  # Acceptance criteria:
  # - `days` above the maximum is capped, echoed, and answers 200.
  # - The same holds for the staleness read, whose cutoff runs backwards and
  #   used to leave the range a date column can store.
  test "an oversized days is capped and echoed, never a crash" do
    max = SecurityEventController.max_days()

    for path <- ["/api/v1/events/upcoming", "/api/v1/events/stale"],
        days <- ["100000000", "99999999999999999999"] do
      assert {path, api_data("#{path}?days=#{days}")["days"]} == {path, max}
    end
  end

  # User story (ADR-0048 §4, §6):
  # As the agent calling the event surface with a malformed request, or for an
  # event the operator deleted a moment earlier,
  # I want every one of them to answer a 4xx naming what is wrong,
  # so that a parameter sent as a list, or a body sent as a string, is an error
  # I can correct rather than a 500 I cannot.
  #
  # Acceptance criteria:
  # - An unknown closed-set value is a 422 naming the field, never a silent
  #   fallback and never a new atom; so is a parameter sent as a list.
  # - An `event` that is not an object names the fields it leaves out.
  # - A write to an event that has vanished is a 404.
  test "a malformed request or a vanished event is a 4xx that says so" do
    security = create_security!(name: "Bad Co", ticker: "BAD")
    events = "/api/v1/securities/#{security.id}/events"

    vanished = event!(security, [])
    {:ok, _} = Events.delete_event(Actor.owner_ui(), vanished)
    vanished = "/api/v1/security_events/#{vanished.id}"
    # Past the column's 2,048 characters (ADR-0056 E2, #1443).
    long_link = String.pad_trailing("https://example.invalid/?q=", 2049, "a")

    invalid = ["is invalid"]
    blank = ["can't be blank"]
    gone = %{"detail" => "not found"}

    for {method, path, body, status, errors} <- [
          {:post, events, %{event: %{@event | kind: "rumour"}}, 422, %{"kind" => invalid}},
          {:post, events, %{event: Map.put(@event, :source_url, long_link)}, 422,
           %{"source_url" => ["should be at most 2048 character(s)"]}},
          {:post, events, %{event: "nonsense"}, 422,
           %{"kind" => blank, "date" => blank, "timing" => blank, "source_quality" => blank}},
          {:get, "/api/v1/events/upcoming?days=soon", nil, 422, %{"days" => invalid}},
          {:get, "/api/v1/events/upcoming?kind=rumour", nil, 422, %{"kind" => invalid}},
          {:get, "/api/v1/events/upcoming?held_only[]=yes", nil, 422, %{"held_only" => invalid}},
          {:get, "/api/v1/events/stale?kind[]=earnings", nil, 422, %{"kind" => invalid}},
          {:get, "/api/v1/events/unconfirmed?security_id=abc", nil, 422,
           %{"security_id" => invalid}},
          {:patch, vanished, %{event: %{confirmed: true}}, 404, gone},
          {:delete, vanished, nil, 404, gone}
        ] do
      answer = dispatch(api_conn(), @endpoint, method, path, body && Jason.encode!(body))
      request = {method, path, body}
      assert {request, json_response(answer, status)} == {request, %{"errors" => errors}}
    end

    assert Events.count_events() == 0
  end
end
