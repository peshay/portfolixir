defmodule PortfolixirWeb.ApiV1DeltaCursorTest do
  # `since`, the cut of a delta read, and `as_of`, the cut its answer hands
  # back. A row's updated_at is stamped when its transaction writes it, not
  # when that transaction commits (E25 S6, G06), so an `as_of` of the read
  # instant lost every row a writer still open had stamped by then.
  # Commit-ordered cursors are the long-term design (issue #897); this pins
  # the bound that closes the loss today.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Repo
  alias PortfolixirWeb.Api.V1.SinceParam

  # A writer on a connection of its own, outside the sandbox: it opens a
  # transaction, writes (so it holds a transaction id, as every writer
  # does), reports the stamp a row it writes carries, and stays open until
  # told. Its write is rolled back: nothing it does outlives the test.
  defp open_writer do
    parent = self()

    Task.async(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.transaction(fn ->
          Repo.query!("INSERT INTO derived_data_version_events (basis) VALUES ('g06-writer')")
          send(parent, {:stamped, NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)})

          receive do
            :finish -> Repo.rollback(:done)
          end
        end)
      end)
    end)
  end

  defp poll(since),
    do: api_conn() |> get("/api/v1/securities", since: since) |> json_response(200)

  # User story:
  # As an agent polling a delta read with the `as_of` of my last poll,
  # I want a row written by a transaction that was still open during that
  # poll to come back on the next one,
  # so that a long import never leaves rows my copy will never see.
  #
  # Acceptance criteria:
  # - While a writer's transaction is open, a poll's `as_of` lies no later
  #   than one second before that transaction's first write.
  # - The row the writer stamped then — committed after the poll — is
  #   delivered by the next poll from that `as_of`.
  test "a row stamped before a poll but committed after it is delivered by the next poll from the returned as_of" do
    writer = open_writer()
    assert_receive {:stamped, stamp}, 5_000

    # The poll happens more than the margin after the writer's stamp.
    Process.sleep(1_200)
    first = poll("2026-01-01T00:00:00Z")

    send(writer.pid, :finish)
    Task.await(writer)

    # What the writer committed: a row carrying the stamp it took inside its
    # transaction, visible only now.
    security = create_security!(name: "Harbor Light Utilities SE", ticker: "HLU")
    overwrite!(security, updated_at: stamp)

    assert security.id in Enum.map(poll(first["as_of"])["data"], & &1["id"]),
           "a row stamped #{stamp} was lost by a poll from #{first["as_of"]}"
  end

  # User story (FR-38, issue #666, review findings):
  # As an agent polling with `?since=`,
  # I want `as_of` captured BEFORE the query runs and backdated one second,
  # so that a row committed between the query and the stamp — or inside the
  # stamp's own wall-clock second, where second-precision `updated_at`
  # equals `as_of` — falls into the next poll's window (overlap) instead of
  # being skipped forever by the strictly-after cut.
  #
  # Acceptance criteria:
  # - `SinceParam.parse/1` captures the read instant at parse time, at least a
  #   second before the current one.
  # - `put_envelope/2` serializes exactly that pre-query stamp, never a
  #   fresh `DateTime.utc_now/0` taken at render time.
  test "as_of is the parse-time stamp less the margin, not a render-time one" do
    {:ok, parsed} = SinceParam.parse(%{"since" => "2026-06-01"})
    now = DateTime.utc_now(:second)
    assert DateTime.compare(parsed.as_of, DateTime.add(now, -1, :second)) in [:lt, :eq]

    envelope = SinceParam.put_envelope(%{data: []}, %{parsed | as_of: ~U[2026-06-02 08:00:00Z]})
    assert %{since: "2026-06-01", as_of: "2026-06-02T08:00:00Z", data: []} = envelope
  end

  # User story (FR-38; security review 2026-10-12, K17):
  # As an agent that keeps its last `as_of`,
  # I want `since` to take an instant, a day or a page's cursor and to refuse
  # any other text,
  # so that a garbled cut is a 422 rather than a whole list or a 500.
  #
  # Acceptance criteria:
  # - An instant is taken in UTC, whatever offset it names; without one it is
  #   UTC; a day is its first moment; an empty value is no cut.
  # - A cursor, `<instant>~<id>`, is taken by the paged reads alone.
  # - A year before 1, which the database cannot hold, is no cut.
  test "since takes an instant, a day or a cursor, and refuses the rest" do
    eight = ~N[2026-06-01 08:00:00]

    for {since, cut} <- [
          {"2026-06-01T08:00:00Z", eight},
          {"2026-06-01T10:00:00+02:00", eight},
          {"2026-06-01T08:00:00", eight},
          {"2026-06-01", ~N[2026-06-01 00:00:00]},
          {"0001-01-01", ~N[0001-01-01 00:00:00]}
        ] do
      assert {:ok, %{raw: ^since, cut: ^cut}} = SinceParam.parse(%{"since" => since})
      assert {:ok, %{cut: ^cut, after_id: nil}} = SinceParam.parse_page(%{"since" => since})
    end

    cursor = %{"since" => "2026-06-01T08:00:00Z~5"}
    assert {:ok, %{cut: ^eight, after_id: 5}} = SinceParam.parse_page(cursor)
    assert SinceParam.parse(cursor) == {:error, :since}

    for parse <- [&SinceParam.parse/1, &SinceParam.parse_page/1] do
      for absent <- [%{}, %{"since" => nil}, %{"since" => ""}],
          do: assert(parse.(absent) == {:ok, nil}, inspect(absent))

      for since <-
            ["soon", "2026-13-01", "-9999-01-01T00:00:00Z", "0000-12-31", ["2026-06-01"]] ++
              ["~5", "2026-01-01T00:00:00Z~0", "2026-01-01T00:00:00Z~x", "soon~5", "a~b~c"],
          do: assert(parse.(%{"since" => since}) == {:error, :since}, inspect(since))
    end
  end

  # User story (#1503):
  # As an agent told that one row was left out of a page for its size,
  # I want the `since` that starts a page at that row,
  # so that `limit=1` answers it alone, the first row of a table included.
  test "a page can be started at a row, the first one too" do
    stamp = ~U[2026-06-01 08:00:00.250000Z]

    for {id, cut, after_id} <- [
          {7, ~N[2026-06-01 08:00:00.250000], 6},
          {2, ~N[2026-06-01 08:00:00.250000], 1},
          {1, ~N[2026-06-01 08:00:00.249999], nil}
        ] do
      since = SinceParam.starting_at(stamp, id)
      assert {:ok, %{cut: ^cut, after_id: ^after_id}} = SinceParam.parse_page(%{"since" => since})
    end
  end
end
