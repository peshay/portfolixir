defmodule Portfolixir.Knowledge.SecurityEventTest do
  # What one calendar event may say (ADR-0048 §3, §6). The closed sets are cast
  # by hand, so that an unknown value is a plain "is invalid" and never a new
  # atom. That is pinned here rather than through the controller, where a JSON
  # body carries no atom. A halving's own rules stand in halving_events_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [atom?: 1]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityEvent

  setup do
    %{security: create_security!(name: "Closed Set Co", ticker: nil)}
  end

  defp create(security, attrs) do
    event = %{
      security_id: security.id,
      kind: "earnings",
      date: ~D[2026-02-20],
      timing: "exact",
      source_quality: "primary"
    }

    Events.create_event(Actor.owner_ui(), Map.merge(event, Map.new(attrs)))
  end

  defp create!(security, attrs) do
    {:ok, event} = create(security, attrs)
    event
  end

  # User story (FR-44, ADR-0048 §3, §6):
  # As the agent writing an event over the JSON API or MCP,
  # I want a value outside a closed set, or a range on an event that has none,
  # refused on its field,
  # so that a typo in `kind` is an error I can read rather than a new atom in a
  # table that is never garbage-collected, and a guess stays marked as one.
  #
  # Acceptance criteria:
  # - A blank kind is missing, not wrong: "is invalid" would send the operator
  #   looking for a typo in something never typed.
  # - Only a window carries an end, and none before its start.
  test "an event that leaves out or misstates a field is refused on it", %{security: security} do
    # Unique per run, so that no other code can have made its atom.
    unknown = "not_an_event_word_#{System.unique_integer([:positive])}"
    window_only = ["is only recorded on a window event"]
    day_before = ~D[2026-02-19]

    for {name, attrs, errors} <- [
          {"an unknown kind", [kind: unknown], %{kind: ["is invalid"]}},
          {"an unknown timing", [timing: unknown], %{timing: ["is invalid"]}},
          {"an unknown quality", [source_quality: unknown], %{source_quality: ["is invalid"]}},
          {"a near-miss in each set",
           [kind: "earnings_call", timing: "roughly", source_quality: "hearsay"],
           %{kind: ["is invalid"], timing: ["is invalid"], source_quality: ["is invalid"]}},
          {"a number for a word", [kind: 7], %{kind: ["is invalid"]}},
          {"numbers for texts", [note: 42, source_url: 42],
           %{note: ["is invalid"], source_url: ["is invalid"]}},
          {"an atom outside the set", [kind: :earnings_call], %{kind: ["is invalid"]}},
          {"no day", [date: nil], %{date: ["can't be blank"]}},
          {"no kind", [kind: nil], %{kind: ["can't be blank"]}},
          {"a blank kind", [kind: ""], %{kind: ["can't be blank"]}},
          {"a window without an end", [timing: "window"],
           %{date_end: ["is required for a window event"]}},
          {"a window that ends before it starts", [timing: "window", date_end: day_before],
           %{date_end: ["must be on or after date"]}},
          {"an end on an exact day", [date_end: ~D[2026-02-28]], %{date_end: window_only}},
          {"an end on a month", [timing: "month", date_end: ~D[2026-02-28]],
           %{date_end: window_only}}
        ] do
      assert {:error, changeset} = create(security, attrs), name
      assert {name, errors_on(changeset)} == {name, errors}
    end

    refute atom?(unknown)
    assert Events.count_events() == 0
  end

  # User story (ADR-0048 §3):
  # As the operator recording "earnings expected late February",
  # I want a guess stored with the days it could mean,
  # so that the reads of what is due miss none of them.
  test "an event spans the days it could fall on", %{security: security} do
    for {timing, date_end, span} <- [
          {"exact", nil, {~D[2026-02-20], ~D[2026-02-20]}},
          {"estimated", nil, {~D[2026-02-20], ~D[2026-02-20]}},
          {"window", ~D[2026-02-28], {~D[2026-02-20], ~D[2026-02-28]}},
          {"window", ~D[2026-02-20], {~D[2026-02-20], ~D[2026-02-20]}},
          {"month", nil, {~D[2026-02-01], ~D[2026-02-28]}}
        ] do
      event = create!(security, timing: timing, date_end: date_end)
      assert {timing, SecurityEvent.span(event)} == {timing, span}
    end
  end

  # User story (ADR-0048 §6; #841, ADR-0056 E2 for the length):
  # As the operator opening an event's source from the calendar,
  # I want only a web address stored as its link,
  # so that a click never runs a script or leads to another host than shown.
  #
  # Acceptance criteria:
  # - Only http and https, and no backslash, which a browser reads as `/` and
  #   RFC 3986 does not (Sprint 29's closing act, F2).
  # - The column's 2,048 characters are code points, not graphemes.
  # - An event a machine extracted is a proposal and names its source (NFR-10).
  test "an event's source link is a web address the column holds", %{security: security} do
    link = fn length -> String.pad_trailing("https://example.invalid/?q=", length, "a") end
    # 2,048 characters as a reader counts them, 4,078 as the column does.
    accents = "https://x.invalid/" <> String.duplicate("e\u0301", 2030)

    for {name, attrs, message} <- [
          {"a script", [source_url: "javascript:alert(1)"], "must be an http(s) URL"},
          {"a path", [source_url: "/ir/calendar"], "must be an http(s) URL"},
          {"a backslash", [source_url: "https://attacker.example\\@ir.example/report"],
           "must be an http(s) URL"},
          {"2,049 characters", [source_url: link.(2049)], "should be at most 2048 character(s)"},
          {"accents", [source_url: accents], "should be at most 2048 character(s)"},
          {"none on an extracted event", [machine_generated: true],
           "is required for a machine-generated event"}
        ] do
      assert {:error, changeset} = create(security, attrs), name
      assert {name, errors_on(changeset)} == {name, %{source_url: [message]}}
    end

    assert create!(security, source_url: link.(2048)).source_url == link.(2048)
    assert create!(security, source_url: link.(40), machine_generated: true).machine_generated
  end

  test "a closed value may be an atom from an internal caller", %{security: security} do
    event = create!(security, kind: :ex_dividend, timing: :estimated, source_quality: :awareness)

    assert {event.kind, event.timing, event.source_quality} ==
             {:ex_dividend, :estimated, :awareness}
  end

  # User story (ADR-0048 §6):
  # As the operator correcting an event in a form,
  # I want a field I blanked out stored as empty rather than as spaces, and a
  # kind I left blank kept,
  # so that "no source link yet" and "a link made of whitespace" are the same
  # row, and a correction never loses what every event must have.
  test "blank text is stored as none, on an update too; a blank kind is kept",
       %{security: security} do
    blank = create!(security, source_url: "   ", note: "  Q3 call  ")
    assert {blank.source_url, blank.note} == {nil, "Q3 call"}

    stored = [kind: "index_review", source_url: "https://example.invalid/ir", note: "Q3 call"]
    link = "https://example.invalid/ir"

    for {change, kept} <- [
          {%{source_url: nil}, {:index_review, nil, "Q3 call"}},
          {%{"note" => "   "}, {:index_review, link, nil}},
          {%{"kind" => ""}, {:index_review, link, "Q3 call"}}
        ] do
      event = create!(security, stored)
      assert {:ok, updated} = Events.update_event(Actor.owner_ui(), event, change)
      assert {change, {updated.kind, updated.source_url, updated.note}} == {change, kept}
    end
  end

  # The three accessors are what the API contract and the MCP tool schemas
  # enumerate; a set that grew in the schema and not in its accessor would
  # ship a tool schema that rejects a value the database accepts.
  test "the closed sets are the words the API and MCP schemas carry" do
    assert SecurityEvent.kinds() ==
             ~w(earnings ex_dividend dividend_payment lockup_expiry index_review
                shareholder_meeting regulatory_decision guidance_update halving)

    assert SecurityEvent.timings() == ~w(exact estimated window month)
    assert SecurityEvent.source_qualities() == ~w(primary secondary_multi awareness unverified)
  end
end
