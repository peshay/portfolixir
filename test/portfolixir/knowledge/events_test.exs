defmodule Portfolixir.Knowledge.EventsTest do
  # The calendar of security events and its reads (ADR-0048). What one event
  # may say stands in security_event_test.exs, a halving in
  # halving_events_test.exs, "held" in ledger/held_securities_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 2, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge.Events

  @today ~D[2026-09-19]

  setup do
    %{security: create_security!(name: "Event Co", ticker: nil)}
  end

  defp event!(security, attrs) do
    event = %{
      security_id: security.id,
      kind: "earnings",
      date: @today,
      timing: "exact",
      source_quality: "primary"
    }

    {:ok, event} =
      Events.create_event(Actor.owner_ui(), Map.merge(event, Map.new(attrs)), today: @today)

    event
  end

  defp written(mark), do: Enum.map(entries_since(mark), &{&1.resource_type, &1.operation})

  # User story (FR-44, ADR-0048 §1, §3, §4, §6):
  # As the operator's agent tracking a purchase candidate,
  # I want a dated calendar fact about a security that books nothing, and a
  # rescheduled one corrected in its row,
  # so that a reporting date I must not miss has somewhere to live even
  # before I own the security, and never stands there twice.
  #
  # Acceptance criteria:
  # - An event is stored with its kind, date, timing qualifier, source quality
  #   and note; it carries no money.
  # - Creating, rescheduling and deleting it leaves one journal entry each, so
  #   the old date and a removed duplicate stay on record.
  test "an event is recorded, rescheduled in place and deleted, each in the journal",
       %{security: security} do
    mark = journal_mark()

    event =
      event!(security,
        date: ~D[2026-11-04],
        source_url: "https://example.invalid/ir/calendar",
        checked_at: @today,
        note: "Q3 report, confirmed on the IR page"
      )

    assert %{
             kind: :earnings,
             date: ~D[2026-11-04],
             timing: :exact,
             source_quality: :primary,
             confirmed: false,
             machine_generated: false,
             checked_at: @today,
             source_url: "https://example.invalid/ir/calendar",
             note: "Q3 report, confirmed on the IR page"
           } = event

    assert {:ok, moved} =
             Events.update_event(Actor.owner_ui(), event, %{date: ~D[2026-11-11], confirmed: true})

    assert {moved.id, moved.date, moved.confirmed} == {event.id, ~D[2026-11-11], true}
    assert Events.count_events() == 1

    assert {:ok, _deleted} = Events.delete_event(Actor.owner_ui(), moved)
    assert Events.count_events() == 0

    assert written(mark) == for(did <- [:create, :update, :delete], do: {"security_event", did})
  end

  # User story (ADR-0048 §5.1):
  # As the operator reading one security,
  # I want all of its events, past and future, the soonest first,
  # so that the calendar of that instrument is one list.
  test "a security's events are listed by date, without another's", %{security: security} do
    for date <- [~D[2026-12-01], ~D[2026-01-15], ~D[2026-10-01]], do: event!(security, date: date)
    event!(create_security!(name: "Other Co", ticker: nil), date: ~D[2026-11-01])

    assert Enum.map(Events.list_for_security(security.id), & &1.date) ==
             [~D[2026-01-15], ~D[2026-10-01], ~D[2026-12-01]]
  end

  # User story (ADR-0048 §2, §5.2, the read the agent is missing):
  # As the operator's agent,
  # I want the dates due in the next N days across the WHOLE CATALOG,
  # so that a purchase candidate I do not yet own cannot have an invisible
  # reporting date.
  #
  # Acceptance criteria:
  # - The default scope is every security in the catalog, held or not;
  #   `held_only: true` narrows it.
  # - An event that spans days is due when ANY day it could fall on is inside
  #   the horizon.
  test "upcoming covers the whole catalog and takes a range by its nearest day",
       %{security: candidate} do
    held = create_security!(name: "Held Co", ticker: nil)
    buy!(base_world(), held)

    for {note, security, attrs} <- [
          {"today", candidate, [date: @today]},
          {"yesterday", candidate, [date: ~D[2026-09-18]]},
          {"in seven days", held, [date: ~D[2026-09-26]]},
          {"in eight days", held, [date: ~D[2026-09-27]]},
          {"the month's other days", candidate, [date: ~D[2026-09-30], timing: "month"]},
          {"next month", candidate, [date: ~D[2026-10-01], timing: "month"]},
          {"an open window", candidate,
           [date: ~D[2026-09-10], date_end: @today, timing: "window", kind: "index_review"]},
          {"a closed window", candidate,
           [date: ~D[2026-09-10], date_end: ~D[2026-09-18], timing: "window"]}
        ] do
      event!(security, [note: note] ++ attrs)
    end

    for {options, due} <- [
          {[], ["an open window", "today", "in seven days", "the month's other days"]},
          {[held_only: true], ["in seven days"]},
          {[kind: "index_review"], ["an open window"]}
        ] do
      upcoming = Events.upcoming([days: 7, today: @today] ++ options)
      assert {options, Enum.map(upcoming, & &1.note)} == {options, due}
    end
  end

  # User story (ADR-0048 §5.3):
  # As the operator,
  # I want the events whose date has passed and that nobody confirmed,
  # so that the calendar cannot quietly rot.
  test "unconfirmed events are listed once every day they could mean has passed",
       %{security: security} do
    for {note, attrs} <- [
          {"past", [date: ~D[2026-09-18]]},
          {"past and confirmed", [date: ~D[2026-09-02], confirmed: true]},
          {"today", [date: @today]},
          {"a past month", [date: ~D[2026-08-15], timing: "month"]},
          {"this month", [date: ~D[2026-09-01], timing: "month"]}
        ] do
      event!(security, [note: note] ++ attrs)
    end

    assert Enum.map(Events.unconfirmed_past(today: @today), & &1.note) == ["a past month", "past"]
  end

  # User story (ADR-0048 §5.4; #891, G09):
  # As the operator,
  # I want the events nobody has re-read in N days,
  # so that the staleness of the CALENDAR is visible, distinct from a date
  # that has passed.
  #
  # Acceptance criteria:
  # - Events whose `checked_at` is older than N days are listed, oldest first;
  #   one never checked comes first, without an age.
  # - One stored with a `checked_at` past tomorrow, before that was refused, is
  #   no re-read: it is listed rather than hidden until that day.
  test "stale lists the events nobody re-read, never-checked ones first", %{security: security} do
    for {note, checked_at} <- [
          {"31 days ago", ~D[2026-08-19]},
          {"30 days ago", ~D[2026-08-20]},
          {"never", nil},
          {"in January", ~D[2026-01-01]},
          {"tomorrow", ~D[2026-09-20]}
        ] do
      event!(security, note: note, checked_at: checked_at)
    end

    overwrite!(event!(security, note: "years ahead"), checked_at: ~D[2099-01-01])

    assert Enum.map(Events.stale(days: 30, today: @today), &{&1.note, &1.days_since_checked}) == [
             {"never", nil},
             {"in January", 261},
             {"31 days ago", 31},
             {"years ahead", Date.diff(@today, ~D[2099-01-01])}
           ]
  end

  # User story (ADR-0048 §5.3, §5.4):
  # As the operator's agent working through the calendar's two queues,
  # I want one narrowed to a kind, to what is held or to one security,
  # so that it lists what I asked about and nothing else.
  test "the unconfirmed and the stale queue narrow to a kind, to what is held, to a security",
       %{security: candidate} do
    held = create_security!(name: "Held Co", ticker: nil)
    buy!(base_world(), held)

    # Past, unconfirmed and never checked: each stands in both queues.
    for {note, security, attrs} <- [
          {"candidate's report", candidate, [date: ~D[2026-09-01]]},
          {"candidate's review", candidate, [date: ~D[2026-09-02], kind: "index_review"]},
          {"holding's report", held, [date: ~D[2026-09-03]]}
        ] do
      event!(security, [note: note] ++ attrs)
    end

    for {queue, read} <- [unconfirmed: &Events.unconfirmed_past/1, stale: &Events.stale/1],
        {options, listed} <- [
          {[], ["candidate's report", "candidate's review", "holding's report"]},
          {[kind: "index_review"], ["candidate's review"]},
          {[held_only: true], ["holding's report"]},
          {[security_id: candidate.id], ["candidate's report", "candidate's review"]}
        ] do
      notes = Enum.map(read.([today: @today] ++ options), & &1.note)
      assert {queue, options, notes} == {queue, options, listed}
    end
  end

  # User story (#891, G09):
  # As the operator trusting the stale-calendar read,
  # I want an event's checked_at no later than tomorrow (one day of slack for
  # a host in another zone),
  # so that a mistyped year cannot hide an event from the read.
  test "a checked_at past tomorrow is refused on create and on update", %{security: security} do
    event = event!(security, checked_at: @today)
    too_late = %{checked_at: ~D[2026-09-21]}
    attrs = Map.take(event, [:security_id, :kind, :date, :timing, :source_quality])

    for write <- [
          &Events.create_event(Actor.owner_ui(), Map.merge(attrs, &1), today: @today),
          &Events.update_event(Actor.owner_ui(), event, &1, today: @today)
        ] do
      assert {:error, changeset} = write.(too_late)
      assert errors_on(changeset) == %{checked_at: ["must not be later than tomorrow"]}
    end

    assert [%{checked_at: @today}] = Events.list_for_security(security.id)

    assert {:ok, %{checked_at: ~D[2026-09-20]}} =
             Events.update_event(Actor.owner_ui(), event, %{checked_at: ~D[2026-09-20]},
               today: @today
             )
  end
end
