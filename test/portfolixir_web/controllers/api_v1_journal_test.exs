defmodule PortfolixirWeb.ApiV1JournalTest do
  # GET /api/v1/journal (FR-28, FR-13; ADR-0017), and `since` on it as the
  # family's paged delta (Sprint 24 J2). The forms of `since` are
  # api_v1_delta_cursor_test's, the rules of a page api_v1_delta_paging_test's.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_errors: 1, api_request: 3]

  alias Portfolixir.Journal.Entry
  alias Portfolixir.Repo

  @max_polls 200

  # What an unfiltered read echoes of its filters.
  @no_filter %{
    "resource_type" => nil,
    "resource_id" => nil,
    "actor_type" => nil,
    "operation" => nil,
    "include_scenarios" => false,
    "since" => nil,
    "limit" => 100
  }

  defp read(filters),
    do: api_conn() |> get("/api/v1/journal", filters) |> json_response(200)

  defp ids(body), do: Enum.map(body["data"], & &1["id"])

  # Fourteen entries in three waves, fifteen, ten and five minutes ago: rows
  # stamped "now" lie past the read's in-flight bound, which a full page never
  # steps over (Portfolixir.DeltaCursor). Five share one stamp, three another
  # half a second later in the same second, so page boundaries of two fall
  # inside both groups, and the journal stamps to the microsecond, so a cursor
  # carries the fraction too. `cut` lies between the two groups.
  defp entries! do
    now = DateTime.utc_now(:second)
    at = &(now |> DateTime.add(-&1, :minute) |> Map.put(:microsecond, {&2, 6}))
    early = at.(15, 0)
    shared = at.(10, 250_000)
    same_second = at.(10, 750_000)
    late = at.(5, 999_999)

    %{
      account: entry!(early, resource_type: "cash_account"),
      early: for(_ <- 1..2, do: entry!(early)),
      shared: for(n <- 1..5, do: entry!(shared, resource_id: "#{n}")),
      deletes: for(_ <- 1..3, do: entry!(same_second, operation: :delete, after: nil)),
      agent: for(_ <- 1..2, do: entry!(late, actor_type: :api_token_rw)),
      scenario: entry!(late, scenario_id: 7),
      cut: DateTime.to_iso8601(at.(10, 500_000))
    }
  end

  defp entry!(inserted_at, attrs \\ []) do
    row =
      Map.merge(
        %{
          actor_type: :owner_ui,
          actor_label: nil,
          operation: :update,
          resource_type: "security",
          resource_id: "1",
          before: %{"name" => "Synthetic A"},
          after: %{"name" => "Synthetic B"},
          scenario_id: nil,
          inserted_at: inserted_at
        },
        Map.new(attrs)
      )

    {1, [%{id: id}]} = Repo.insert_all(Entry, [row], returning: [:id])
    id
  end

  # User story:
  # As an API or MCP client,
  # I want to list the append-only audit journal,
  # so that I can see who changed which financial record, when, and how, with
  # a self-describing response (FR-28, FR-13).
  #
  # Acceptance criteria:
  # - A write through the API is an entry of the read-write token's, with the
  #   record before and after it; the newest entry comes first.
  # - meta states the read's instant, its order, the count and the filters.
  test "a write through the API is read back, with what the read applied" do
    created =
      api_request(:post, "/api/v1/securities", %{
        security: %{name: "Journaled Co", currency_code: "EUR"}
      })

    id = json_response(created, 201)["data"]["id"]

    assert api_request(:patch, "/api/v1/securities/#{id}", %{security: %{name: "Renamed Co"}})
           |> json_response(200)

    assert %{"data" => [update, create | _], "meta" => meta} = body = read(%{})

    for {entry, operation, before, now} <- [
          {update, "update", "Journaled Co", "Renamed Co"},
          {create, "create", nil, "Journaled Co"}
        ] do
      assert %{"resource_type" => "security", "actor_type" => "api_token_rw"} = entry
      assert {entry["operation"], entry["resource_id"]} == {operation, "#{id}"}
      assert {entry["before"]["name"], entry["after"]["name"]} == {before, now}
    end

    assert create["before"] == nil

    assert {:ok, _instant, 0} = DateTime.from_iso8601(meta["as_of"])
    assert meta["order"] == "inserted_at:desc,id:desc"
    assert meta["count"] == length(body["data"])
    assert meta["filters"] == @no_filter
  end

  # User story (FR-28; Sprint 24 J2, I16; decision D-4):
  # As the agent narrowing the journal,
  # I want each filter applied and echoed, alone and beside `since`,
  # so that "what did the agent delete since Monday" is one read.
  #
  # Acceptance criteria:
  # - Without `since` the matching entries come newest first, without
  #   `has_more` or a delta note, and meta.filters.since is null.
  # - With it only those after the cut come, oldest first, as a page.
  # - meta.filters echoes every filter as it was applied. A scenario's entry
  #   is left out until include_scenarios=true asks for it.
  # - A limit keeps the entries its order reaches first; one past the family's
  #   most, 1000, is cut to it and echoed as cut (#811).
  test "each filter narrows the read to its entries, with and without since" do
    %{
      account: account,
      early: [e1, e2],
      shared: [s1, s2, s3, s4, s5],
      deletes: [d1, d2, d3],
      agent: [a1, a2],
      scenario: scenario,
      cut: cut
    } = entries!()

    for {filters, newest_first, after_the_cut} <- [
          {%{"resource_type" => "cash_account"}, [account], []},
          {%{"resource_type" => "security"}, [a2, a1, d3, d2, d1, s5, s4, s3, s2, s1, e2, e1],
           [d1, d2, d3, a1, a2]},
          {%{"resource_type" => "security", "include_scenarios" => true},
           [scenario, a2, a1, d3, d2, d1, s5, s4, s3, s2, s1, e2, e1],
           [d1, d2, d3, a1, a2, scenario]},
          {%{"resource_type" => "security", "resource_id" => "3"}, [s3], []},
          {%{"resource_type" => "security", "operation" => "delete"}, [d3, d2, d1], [d1, d2, d3]},
          {%{"resource_type" => "security", "actor_type" => "api_token_rw"}, [a2, a1], [a1, a2]},
          {%{"resource_type" => "security", "actor_type" => "owner_ui", "limit" => 4},
           [d3, d2, d1, s5], [d1, d2, d3]},
          {%{"resource_type" => "security", "resource_id" => "1", "operation" => "update"},
           [a2, a1, s1, e2, e1], [a1, a2]}
        ] do
      sent = Map.new(filters, fn {name, value} -> {name, "#{value}"} end)
      row = inspect(filters)

      plain = read(sent)
      assert ids(plain) == newest_first, row
      assert plain["meta"]["filters"] == Map.merge(@no_filter, filters), row
      assert plain["meta"]["order"] == "inserted_at:desc,id:desc", row
      refute Map.has_key?(plain, "has_more") or Map.has_key?(plain, "delta_note"), row

      delta = read(Map.put(sent, "since", cut))
      assert ids(delta) == after_the_cut, row
      assert delta["meta"]["filters"] == Map.merge(plain["meta"]["filters"], %{"since" => cut})
      assert delta["meta"]["order"] == "inserted_at:asc,id:asc", row
      assert delta["has_more"] == false, row
    end

    assert %{"limit" => 1000, "meta" => %{"filters" => %{"limit" => 1000}}} =
             read(%{"limit" => "999999"})
  end

  # User story (#1503, N-26):
  # As the agent reading the journal after a run of large writes,
  # I want a page whose images are bounded in bytes, saying what it left out,
  # so that no few dozen entries take the whole journal away from me.
  #
  # Acceptance criteria:
  # - A page carries at most 4 MiB of before and after. What does not fit is
  #   left out, the largest entries first: both images null, and `omitted`
  #   with the bytes of each, null for an image the entry never had. An entry
  #   sent whole says `omitted: null`.
  # - Every entry stays on its page, in its order, in either direction.
  # - `omitted.since` with limit=1 answers that entry whole; it is null for an
  #   entry larger than a page alone, which no read answers whole.
  test "a page is bounded in bytes, and an entry it leaves out says its sizes" do
    at = DateTime.add(DateTime.utc_now(), -10, :minute)
    left_out = large_entry!(at, 800_000, 1_000_000)
    second = large_entry!(at, 700_000, 1_000_000)
    first = large_entry!(at, 0, 1_500_000)
    too_large = large_entry!(at, 2_500_000, 2_500_000)
    small = entry!(at)

    cut = DateTime.to_iso8601(DateTime.add(at, -1, :second))
    page = read(%{"resource_type" => "security"})
    delta = read(%{"resource_type" => "security", "since" => cut})

    assert ids(page) == [small, too_large, first, second, left_out]
    assert ids(delta) == Enum.reverse(ids(page))
    assert %{"truncated" => false, "has_more" => false, "meta" => %{"count" => 5}} = delta

    for body <- [page, delta] do
      entries = Map.new(body["data"], &{&1["id"], &1})

      assert lengths(entries[small]) == {11, 11}
      assert lengths(entries[first]) == {nil, 1_500_000}
      assert lengths(entries[second]) == {700_000, 1_000_000}
      for id <- [small, first, second], do: assert(entries[id]["omitted"] == nil)

      assert lengths(entries[left_out]) == {nil, nil}
      assert %{"since" => since} = omitted = entries[left_out]["omitted"]
      assert omitted["before_bytes"] == 800_000 + byte_size(~s({"name": ""}))
      assert omitted["after_bytes"] == 1_000_000 + byte_size(~s({"name": ""}))

      assert [%{"id" => ^left_out, "omitted" => nil} = alone] =
               read(%{"since" => since, "limit" => "1"})["data"]

      assert lengths(alone) == {800_000, 1_000_000}

      assert lengths(entries[too_large]) == {nil, nil}
      assert %{"since" => nil, "before_bytes" => bytes} = entries[too_large]["omitted"]
      assert bytes > 2_500_000
    end
  end

  # How long the stored name is before and after; nil for an image not there.
  defp lengths(entry) do
    length = &(&1 && String.length(&1["name"]))
    {length.(entry["before"]), length.(entry["after"])}
  end

  # An entry whose images hold a name of that many characters, built in the
  # database so the test holds no copy of it; 0 is an image the entry lacks.
  defp large_entry!(inserted_at, before, now) do
    %{rows: [[id]]} =
      Repo.query!(
        """
        INSERT INTO audit_journal
          (actor_type, operation, resource_type, resource_id, before, after, inserted_at)
        VALUES
          ('owner_ui', 'upsert', 'security', '1',
           CASE WHEN $1::int > 0 THEN jsonb_build_object('name', repeat('b', $1::int)) END,
           jsonb_build_object('name', repeat('a', $2::int)), $3)
        RETURNING id
        """,
        [before, now, inserted_at]
      )

    id
  end

  # User story (FR-28; #811; Sprint 24 J2):
  # As the agent narrowing the journal,
  # I want a filter value it does not know refused by name,
  # so that a typo never reads as "no such entry".
  #
  # Acceptance criteria:
  # - An unknown operation or kind of actor, a limit that is no positive whole
  #   number and an unreadable `since` are a 422 naming the filter.
  test "a filter value the journal does not know is refused by name" do
    for {filter, value} <- [
          {"operation", "frobnicate"},
          {"actor_type", "ghost"},
          {"limit", "lots"},
          {"limit", "0"},
          {"since", "soon"},
          {"since", "2026-01-01T00:00:00Z~0"}
        ] do
      assert api_errors("/api/v1/journal?#{filter}=#{value}") == %{filter => ["is invalid"]},
             "#{filter}=#{value}"
    end
  end

  # User story (Sprint 24 J2, I16; decision D-4, D-1 criterion 2):
  # As the agent reading the audit journal,
  # I want `since=` on the journal read to answer the entries after the cut,
  # oldest first, as a page whose `as_of` continues where it ended,
  # so that a walk from any date reaches every entry exactly once, including
  # the entries past the newest 1000 that no plain read can reach.
  #
  # Acceptance criteria:
  # - A walk from since=1970-01-01, feeding each answered `as_of` back as
  #   the next `since` literally, returns every real entry exactly once, on
  #   a fixture of more than one page, also where entries share a stamp
  #   across a page boundary. The read without `since` answers the same
  #   entries the other way round.
  # - Each page is oldest first; a full page carries has_more true, the
  #   applied limit, truncated true and a cursor `<instant>~<id>`; the last
  #   page carries has_more false.
  test "a cursor walk from 1970-01-01 returns every entry exactly once" do
    entries!()

    oldest_first =
      Repo.all(
        from(e in Entry,
          where: is_nil(e.scenario_id),
          order_by: [asc: e.inserted_at, asc: e.id],
          select: e.id
        )
      )

    [first | _] = pages = walk("1970-01-01", [])

    assert length(pages) > 1
    assert Enum.flat_map(pages, &ids/1) == oldest_first
    assert ids(read(%{"limit" => "1000"})) == Enum.reverse(oldest_first)

    assert %{"has_more" => true, "truncated" => true, "limit" => 2, "since" => "1970-01-01"} =
             first

    assert first["as_of"] =~ ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z~\d+$/
    assert first["meta"]["order"] == "inserted_at:asc,id:asc"
    assert first["meta"]["filters"]["since"] == "1970-01-01"
    assert first["delta_note"] =~ "oldest first"
    assert first["delta_note"] =~ "A cursor belongs to the read that answered it"

    assert List.last(pages)["has_more"] == false
  end

  # Follows the answered `as_of` literally as the next `since` until a page
  # says no more rows wait (D-9 rule 4), bounded.
  defp walk(since, pages) do
    page = read(%{"since" => since, "limit" => "2"})

    if page["has_more"] and length(pages) < @max_polls,
      do: walk(page["as_of"], pages ++ [page]),
      else: pages ++ [page]
  end
end
