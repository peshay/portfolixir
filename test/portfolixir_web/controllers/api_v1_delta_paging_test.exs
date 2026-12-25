defmodule PortfolixirWeb.ApiV1DeltaPagingTest do
  # A capped delta read is a page (K17): `as_of` is its cursor. The forms of
  # `since` are api_v1_delta_cursor_test's, what each read counts as changed
  # is api_v1_delta_reads_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, create_security!: 1, deposit!: 3, policy_rule!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_errors: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityNote

  @max_polls 6

  # Three rows behind each of the five reads, all stamped with one instant ten
  # minutes ago: time has passed since the writes, and rows sharing a stamp are
  # the shape an import leaves.
  defp reads! do
    stamp = seconds_from_now(-600)
    world = base_world()

    [security | _] =
      securities = for name <- ["Alpha", "Beta", "Gamma"], do: create_security!(name: name)

    deposits =
      for date <- [~D[2020-01-02], ~D[2025-01-02], ~D[2026-01-02]],
          do: deposit!(world, "1.00", date)

    # The log refuses an update, so its entries are written with their stamp.
    notes =
      for body <- ["one", "two", "three"] do
        store_past_changeset!(%SecurityNote{
          security_id: security.id,
          author: :agent,
          kind: :evidence,
          body: body,
          source_quality: :primary,
          as_of: ~D[2026-01-01],
          inserted_at: stamp
        })
      end

    events =
      for date <- [~D[2026-11-04], ~D[2026-11-05], ~D[2026-11-06]] do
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

    rules =
      for n <- 1..3 do
        policy_rule!(world, "Paging cap #{n}", %{
          subject_type: "security",
          security_id: security.id,
          measure: "weight",
          kind: "cap",
          threshold: "50",
          severity: "hard"
        })
      end

    for row <- securities ++ deposits ++ events ++ rules ++ Enum.flat_map(rules, & &1.versions),
        do: overwrite!(row, updated_at: stamp)

    [
      {"/api/v1/transactions", nil, 10_000, ids(deposits)},
      {"/api/v1/securities", nil, 5_000, ids(securities)},
      {"/api/v1/securities/#{security.id}/notes", "entries", 1_000, ids(notes)},
      {"/api/v1/securities/#{security.id}/events", "events", 1_000, ids(events)},
      {"/api/v1/portfolios/#{world.portfolio.id}/policy_rules", "rules", 1_000, ids(rules)}
    ]
  end

  defp ids(rows), do: Enum.map(rows, & &1.id)

  defp seconds_from_now(seconds),
    do: NaiveDateTime.utc_now(:second) |> NaiveDateTime.add(seconds, :second)

  # The agent's cursor from its previous poll: an hour ago, before every write.
  defp previous_cursor, do: NaiveDateTime.to_iso8601(seconds_from_now(-3600)) <> "Z"

  defp poll(path, since, params \\ %{}),
    do: api_conn() |> get(path, Map.put(params, "since", since)) |> json_response(200)

  # What a page says: its rows, whether more wait, and the limit it applied. A
  # read echoes its limit beside the rows, inside `data` where that is an object.
  defp page(body, key) do
    {holder, rows} = if key, do: {body["data"], body["data"][key]}, else: {body, body["data"]}
    {Enum.map(rows, & &1["id"]), body["has_more"], holder["truncated"], holder["limit"]}
  end

  # The documented protocol: each answer's `as_of` is the next `since`, until a
  # poll returns no row.
  defp follow(path, key, params) do
    Enum.reduce_while(1..@max_polls, {previous_cursor(), []}, fn _poll, {since, pages} ->
      body = poll(path, since, params)
      page = page(body, key)
      next = {body["as_of"], [page | pages]}
      if elem(page, 0) == [], do: {:halt, next}, else: {:cont, next}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  # User story (security review 2026-10-12, K17):
  # As the agent keeping its copy of the ledger by delta reads,
  # I want a delta read whose change set exceeds the read's limit to come
  # back as a page that says more rows are waiting and whose `as_of`
  # continues where the page ended,
  # so that following `as_of` delivers every changed row exactly once and a
  # large import never leaves bookings my copy will never see.
  #
  # Acceptance criteria:
  # - A full page carries `has_more: true`, `truncated: true` and the applied
  #   `limit`; the last page carries both as false.
  # - Following `as_of` from page to page delivers every row changed after
  #   the first cursor, each exactly once, also when the rows share one stamp.
  # - Without a limit the page holds the read's default and echoes it.
  test "following as_of delivers every changed row once, on each of the five delta reads" do
    wrong =
      for {path, key, default, [one, two, three]} <- reads!(),
          {params, pages} <- [
            {%{"limit" => "2"},
             [{[one, two], true, true, 2}, {[three], false, false, 2}, {[], false, false, 2}]},
            {%{}, [{[one, two, three], false, false, default}, {[], false, false, default}]}
          ],
          answered = follow(path, key, params),
          answered != pages,
          do: {path, params, answered, pages}

    assert wrong == []
  end

  # User story (security review 2026-10-12, K17):
  # As the agent paging a delta read,
  # I want a full page whose rows sit behind a write still in flight to say
  # that the rest waits on that write,
  # so that I poll again later instead of re-reading the same page at once.
  #
  # Acceptance criteria:
  # - When the page's last row is newer than the read's in-flight bound, the
  #   page carries `has_more: true` and an `as_of` without `~<id>`: the bound.
  # - The delta note tells the two apart: a cursor ending in `~<id>` is read
  #   again at once, an `as_of` without it means poll again later.
  test "a full page held at the in-flight bound says to poll again later, not at once" do
    world = base_world()

    # Rows stamped after the read's bound: what a write still in flight, or
    # one committed within the bound's margin, leaves.
    [one, two, _three] =
      for _ <- 1..3 do
        deposit!(world, "1.00", ~D[2026-01-02])
        |> overwrite!(updated_at: seconds_from_now(60))
        |> Map.fetch!(:id)
      end

    first = poll("/api/v1/transactions", previous_cursor(), %{"limit" => "2"})
    assert page(first, nil) == {[one, two], true, true, 2}
    refute first["as_of"] =~ "~"

    for sentence <- [
          "ending in `~<id>`",
          "read again with it at once",
          "without `~<id>`",
          "poll again later, not at once",
          # A cursor belongs to the read that answered it, and paging is by it.
          "A cursor belongs to the read that answered it",
          "page by `as_of`, never by `offset`"
        ],
        do: assert(first["delta_note"] =~ sentence)

    # Polling at once re-reads the held page: nothing is lost, nothing moves.
    again = poll("/api/v1/transactions", first["as_of"], %{"limit" => "2"})
    assert page(again, nil) == page(first, nil)
  end

  # User story (#1295, Sprint 22 A2):
  # As the agent paging a delta read,
  # I want `offset` beside a cursor to be refused, naming `offset`,
  # so that a page walk that mixes the two cannot skip rows unnoticed.
  #
  # Acceptance criteria:
  # - On each of the five delta reads, `offset` beside a cursor-form `since`
  #   (`<instant>~<id>`) answers 422 errors.offset
  #   ["is not used with a cursor; page by as_of"].
  # - The same cursor without `offset` is read as before, and so is a plain
  #   instant `since` beside `offset` on the securities list.
  test "every delta read refuses offset beside a cursor" do
    cursor = previous_cursor() <> "~1"

    for {path, key, default, ids} <- reads!() do
      assert api_errors(path, since: cursor, offset: "10") ==
               %{"offset" => ["is not used with a cursor; page by as_of"]},
             path

      assert page(poll(path, cursor), key) == {ids, false, false, default}, path
    end

    securities = poll("/api/v1/securities", previous_cursor(), %{"offset" => "1"})
    assert length(securities["data"]) == 2
  end
end
