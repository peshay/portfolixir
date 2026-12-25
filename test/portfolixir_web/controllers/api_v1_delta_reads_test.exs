defmodule PortfolixirWeb.ApiV1DeltaReadsTest do
  # `?since=` (FR-38, #666, #830): what each row collection counts as changed
  # after the cut, so that an agent's recurring run fetches what changed instead
  # of diffing the full state. The forms `since` takes are
  # api_v1_delta_cursor_test's, a page's cursor is api_v1_delta_paging_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Repo

  # A row of each world last changed in January, before the cut in June; the
  # rest are written by the test, after it.
  @january ~N[2026-01-02 08:00:00]
  @cut "2026-06-01T00:00:00Z"

  defp read(path), do: api_conn() |> get(path) |> json_response(200)

  # The rows a read answers after the cut, with the envelope every delta read
  # carries, whose note says `note`; the read without `since` carries none.
  defp changed(path, note) do
    delta = read(path <> "?since=" <> @cut)
    assert delta["since"] == @cut
    assert {:ok, %DateTime{}, 0} = DateTime.from_iso8601(delta["as_of"])
    assert delta["delta_note"] =~ note

    plain = read(path)
    for key <- ~w(since as_of delta_note), do: refute(is_map_key(plain, key), key)

    assert api_errors(path <> "?since=soon") == %{"since" => ["is invalid"]}
    delta["data"]
  end

  defp ids(rows), do: rows |> Enum.map(& &1["id"]) |> Enum.sort()

  defp append_note!(security, attrs) do
    {:ok, note} =
      Knowledge.append_note(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            author: "agent",
            kind: "evidence",
            body: "new finding",
            source_quality: "primary",
            as_of: ~D[2026-08-01]
          },
          attrs
        )
      )

    note
  end

  defp event!(security, date) do
    {:ok, event} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: security.id,
        kind: "earnings",
        date: date,
        timing: "exact",
        source_quality: "primary"
      })

    event
  end

  # User story (FR-38, issue #666):
  # As the operating LLM agent on a recurring run,
  # I want `?since=<ISO8601>` on the transactions read,
  # so that I fetch the rows created or updated since my last run instead of
  # pulling the whole ledger and diffing it locally.
  #
  # Acceptance criteria:
  # - Only rows with updated_at strictly after `since` (UTC) return.
  # - The response echoes `since`, carries `as_of` (the read instant, usable
  #   as the next `since`) and a `delta_note` stating the semantics —
  #   including that deletions are NOT represented (a caller that must
  #   detect deletions performs a full read).
  # - `since` composes with `fields=` and takes a plain date.
  # - An invalid `since` is a 422; the plain read is unchanged.
  test "transactions ?since= returns only rows changed after the cut" do
    world = base_world()
    old = deposit!(world, "100.00", ~D[2026-01-02])
    new = deposit!(world, "100.00", ~D[2026-01-03])
    overwrite!(old, updated_at: @january)

    assert "/api/v1/transactions" |> changed("Deletions are not represented") |> ids() == [new.id]
    assert ids(api_data("/api/v1/transactions")) == [old.id, new.id]

    assert api_data("/api/v1/transactions?since=2026-06-01&fields=id,type") ==
             [%{"id" => new.id, "type" => "deposit"}]
  end

  # User story (FR-38, issue #666):
  # As the operating LLM agent keeping a catalog state file,
  # I want `?since=` on the securities read,
  # so that a recurring catalog sync transfers only what changed.
  #
  # Acceptance criteria:
  # - Only securities with updated_at strictly after `since` return.
  # - The delta envelope (since / as_of / delta_note) travels with it.
  # - An invalid `since` is a 422.
  test "securities ?since= returns only rows changed after the cut" do
    old = create_security!(name: "Old Equity", ticker: nil)
    new = create_security!(name: "New Equity", ticker: nil)
    overwrite!(old, updated_at: @january)

    assert "/api/v1/securities" |> changed("Deletions are not represented") |> ids() == [new.id]
  end

  # User story (FR-38, issue #830, D-5):
  # As the operating LLM agent on a scheduled run,
  # I want `?since=` on the per-security research-log read,
  # so that my run fetches the entries appended since the last run instead of
  # re-reading a log that only ever grows.
  #
  # Acceptance criteria:
  # - Only entries inserted strictly after `since` return (the log is
  #   append-only, so inserted_at is when an entry last changed).
  # - The delta envelope (since / as_of / delta_note) travels at the top
  #   level, as on the transactions and securities reads.
  # - thesis_state still derives from the WHOLE log, not the delta.
  # - An invalid `since` is a 422; the plain read is unchanged.
  test "notes ?since= returns only entries appended after the cut" do
    security = create_security!(name: "Delta Notes")
    path = "/api/v1/securities/#{security.id}/notes"

    # The log refuses an update, so the old entries are written with their stamp.
    [evidence, thesis] =
      for {kind, fields} <- [evidence: %{}, thesis: %{conviction: :high}] do
        %SecurityNote{
          security_id: security.id,
          author: :agent,
          kind: kind,
          body: "old finding",
          source_quality: :primary,
          as_of: ~D[2026-01-01],
          inserted_at: @january
        }
        |> struct!(fields)
        |> store_past_changeset!()
      end

    new = append_note!(security, %{})

    delta = changed(path, "by their inserted_at, oldest first. The log is append-only")
    assert ids(delta["entries"]) == [new.id]
    assert delta["thesis_state"]["derived_from_entry_id"] == thesis.id

    assert ids(api_data(path)["entries"]) == [evidence.id, thesis.id, new.id]
  end

  # User story (FR-38, issue #830, D-5):
  # As the operating LLM agent keeping a calendar state file,
  # I want `?since=` on the per-security events read,
  # so that a rescheduled date reaches my run as one changed row.
  #
  # Acceptance criteria:
  # - Only events with updated_at strictly after `since` return — a PATCH on
  #   an old row brings it back into the delta.
  # - The delta envelope travels with it, deletions stated as not represented.
  # - An invalid `since` is a 422.
  test "events ?since= returns only rows created or updated after the cut" do
    security = create_security!(name: "Delta Calendar")
    path = "/api/v1/securities/#{security.id}/events"

    [old, touched] =
      for date <- [~D[2026-10-01], ~D[2026-10-02]],
          do: security |> event!(date) |> overwrite!(updated_at: @january)

    new = event!(security, ~D[2026-10-03])
    {:ok, _} = Events.update_event(Actor.owner_ui(), touched, %{date: ~D[2026-10-05]})

    assert ids(changed(path, "Deletions are not represented")["events"]) == [touched.id, new.id]
    assert ids(api_data(path)["events"]) == [old.id, touched.id, new.id]
  end

  # User story (FR-38, issue #830, D-5):
  # As the operating LLM agent on a scheduled drift check,
  # I want `?since=` on the category and position target reads,
  # so that a run notices a changed target weight without diffing the plan.
  #
  # Acceptance criteria:
  # - Only target rows changed strictly after `since` return, on both reads;
  #   the note says that a row whose plan changed counts too, which is
  #   targets_test's.
  # - The position read's effective roll-up still covers the whole plan, a
  #   category without a changed row included.
  # - An invalid `since` is a 422 on both reads.
  test "targets ?since= returns only rows changed after the cut" do
    world = base_world()
    tree = tree!("Delta Strategy")
    [core, satellite] = for name <- ["Core", "Satellite"], do: category!(tree, name)

    [one, two, three] =
      for {name, category} <- [{"One", core}, {"Two", core}, {"Three", satellite}] do
        security = create_security!(name: "Delta " <> name)
        assign!(security, category)
        security
      end

    unchanged = [{satellite, "0.4"}, {core, one, "0.3"}, {satellite, three, "0.4"}]
    old = put_targets!(world, [{core, "0.6"} | unchanged])
    for row <- [Repo.one!(TargetPlan) | old], do: overwrite!(row, updated_at: @january)
    put_targets!(world, [{core, "0.7"}, {core, two, "0.2"}])

    of_portfolio = "/api/v1/portfolios/#{world.portfolio.id}"

    assert [%{"category_id" => category_id, "target_weight" => "0.7"}] =
             changed(of_portfolio <> "/targets", "its own updated_at or its plan's")["targets"]

    assert category_id == core.id
    assert length(api_data(of_portfolio <> "/targets")["targets"]) == 2

    positions = changed(of_portfolio <> "/position_targets", "its own updated_at or its plan's")
    assert Enum.map(positions["position_targets"], & &1["security_id"]) == [two.id]

    # The roll-up is derived from the whole plan, not from the delta.
    assert Map.new(positions["effective_targets"], &{&1["category_id"], &1["position_sum"]}) ==
             %{core.id => "0.5", satellite.id => "0.4"}
  end

  # User story (FR-38, issue #830, D-5 — the shape that must NOT carry it):
  # As the operating LLM agent polling the review and calendar queues,
  # I want the time-derived queues to keep answering in full whatever
  # `since` I send,
  # so that a note that became unreviewed overnight, or a date that entered
  # the horizon, is never dropped because no row changed.
  #
  # Acceptance criteria:
  # - /notes/unreviewed, /notes/expiring, /notes/uncorroborated,
  #   /events/upcoming, /events/stale and /events/unconfirmed IGNORE `since`
  #   the way the API ignores every parameter a read does not define: the
  #   answer is the full queue, with no delta envelope, and a malformed
  #   `since` is not a 422 there.
  test "the time-derived queues do not honour since" do
    security = create_security!(name: "Queue Co")
    buy!(base_world(), security, quantity: "1", price: "10")
    today = Portfolixir.Clock.today()

    append_note!(security, %{as_of: Date.add(today, -200), source_quality: "awareness"})

    append_note!(security, %{
      kind: "decision",
      body: "no adds",
      as_of: Date.add(today, -200),
      valid_until: Date.add(today, 4)
    })

    for days <- [5, -5], do: event!(security, Date.add(today, days))

    # A cut in the future: an honouring read would answer nothing at all.
    for {queue, key} <- [
          {"notes/unreviewed", "positions"},
          {"notes/expiring", "entries"},
          {"notes/uncorroborated", "entries"},
          {"events/upcoming", "events"},
          {"events/stale", "events"},
          {"events/unconfirmed", "events"}
        ],
        since <- ["2099-01-01T00:00:00Z", "not-a-time"] do
      answer = read("/api/v1/#{queue}?since=#{since}")

      assert answer["data"][key] != [], "#{queue} dropped its rows under since=#{since}"
      for name <- ["since", "delta_note"], do: refute(is_map_key(answer, name), queue)
    end
  end
end
