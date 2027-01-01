defmodule PortfolixirWeb.ApiV1NewsDigestCursorTest do
  # ADR-0056 §9: the digest of a consumer, read at least once: its confirmed
  # position, the pages of an answer too long for one, and the cursor the last
  # one carries. What the server signs, and which edit of it is refused, is
  # digest_cursor_test's. Items are stored through the ingest at times relative
  # to now; synthetic names and hosts only, no socket.
  #
  # group: :digest_consumers -- a consumer's first read takes the one lock of
  # their count (`Portfolixir.News.DigestCursor`), which a sandboxed test holds
  # until it ends.
  use PortfolixirWeb.ConnCase, async: true, group: :digest_consumers

  import Portfolixir.NewsFixtures,
    only: [
      aggregator_item!: 2,
      feed!: 1,
      hours_ago: 2,
      label!: 2,
      story!: 2,
      story_of!: 1,
      watched!: 2
    ]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 2, api_errors: 2]

  alias Portfolixir.Actor
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Sources
  alias Portfolixir.Repo
  alias PortfolixirWeb.Api.V1.DigestCursorKey

  @path "/api/v1/news/digest"

  setup do
    %{now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  defp digest(query), do: api_data(@path, query)
  defp refused(query), do: api_errors(@path, query)

  defp row_ids(digest), do: Enum.map(digest["rows"], & &1["id"])
  defp top_titles(digest), do: Enum.map(digest["rows"], & &1["top"]["title"])

  defp consumer(name), do: Repo.get_by!(DigestConsumer, name: name)
  defp position(name), do: consumer(name).position

  # `count` watched securities, each with one new story; two of them fill a
  # page of `max_rows: 2`.
  defp released!(prefix, count, at) do
    for n <- 1..count do
      security = watched!("#{prefix} #{n} AG", "#{prefix}#{n}")
      written!(story!(security, title: "#{prefix} #{n} release", at: at), at)
      security.id
    end
  end

  # The story as the tick of `at` wrote it: a continued page answers again
  # what was written since the first, and a test stores its whole day at once.
  defp written!(story, at), do: overwrite!(story, updated_at: at)

  # Every page of one read, from its first call to the one that carries the
  # cursor.
  defp pages(query) do
    case digest(query) do
      %{"next_page" => token} = page ->
        refute Map.has_key?(page, "cursor")
        [page | pages(query |> Keyword.delete(:ack_cursor) |> Keyword.put(:page, token))]

      last ->
        [last]
    end
  end

  # User story (ADR-0056 §9, plan D-1 criterion 4):
  # As the operator whose agent reads the news digest once a run,
  # I want the server to keep my agent's confirmed position, and to read
  # again from it until my agent confirms the cursor of an answer it has
  # handled,
  # so that a run that breaks off after the read loses no story, and two
  # agents reading the digest under their own names never move each other.
  #
  # Acceptance criteria:
  # - With `consumer` the digest reads from the consumer's confirmed position
  #   (a new consumer starts 24 hours back, the default window), answers it as
  #   `since`, and carries a `cursor` in place of `as_of`.
  # - A call without `ack_cursor` reads again from the confirmed position: the
  #   same stories come back.
  # - `ack_cursor` confirms that cursor before the read: the position moves to
  #   it, and the read starts there. A story entering scope after it is new.
  # - One consumer's confirmation never moves another's position.
  test "a run that breaks off reads again; a confirmed cursor moves only its consumer",
       %{now: now} do
    northwind = watched!("Northwind Cursor AG", "Northwind")
    story!(northwind, title: "Northwind first release", at: hours_ago(now, 2))

    first = digest(consumer: "morning-run")
    assert %{"since" => since, "cursor" => cursor} = first
    refute Map.has_key?(first, "as_of")
    {:ok, start, 0} = DateTime.from_iso8601(since)
    assert abs(DateTime.diff(start, hours_ago(now, 24))) <= 2
    assert top_titles(first) == ["Northwind first release"]

    # The run breaks off: no confirmation. The next call reads the same.
    again = digest(consumer: "morning-run")
    assert {again["since"], top_titles(again)} == {since, ["Northwind first release"]}

    assert top_titles(digest(consumer: "evening-run")) == ["Northwind first release"]

    # The morning run confirms what it handled: the story is behind it.
    confirmed = digest(consumer: "morning-run", ack_cursor: cursor)
    assert confirmed["since"] > since
    assert %{"rows" => [], "cursor" => _next} = confirmed

    # The evening run did not move.
    assert top_titles(digest(consumer: "evening-run")) == ["Northwind first release"]

    story!(northwind, title: "Northwind second release", at: now)
    assert top_titles(digest(consumer: "morning-run")) == ["Northwind second release"]
  end

  # User story (ADR-0056 B4 and D3: "a little early, so a story may repeat
  # and never be skipped"):
  # As the operator whose agent reads the news while a feed is being fetched,
  # I want the position a read answers to lie a whole fetch's time before the
  # read,
  # so that a story the fetch saw before the read and stored after it is
  # never behind the position my agent goes on from.
  #
  # Acceptance criteria:
  # - A story first seen 90 seconds before a consumer's digest, a digest
  #   without one and a list, and stored only after them, is in the next read
  #   of each: from the confirmed cursor, and since the `as_of` answered.
  test "a story seen before a read and stored after it is in the next one", %{now: now} do
    security = watched!("Latestored Harbour AG", "Latestored")
    stories = "/api/v1/news/stories"

    consumed = digest(consumer: "late-run")
    plain = digest([])
    listed = api_data(stories, security_id: security.id)
    assert {consumed["rows"], plain["rows"], listed["rows"]} == {[], [], []}

    story!(security, title: "Latestored slow release", at: DateTime.add(now, -90, :second))

    since = api_data(stories, security_id: security.id, since: listed["as_of"])

    assert [
             cursor: top_titles(digest(consumer: "late-run", ack_cursor: consumed["cursor"])),
             digest: top_titles(digest(since: plain["as_of"])),
             list: Enum.map(since["rows"], & &1["title"])
           ] ==
             Enum.map([:cursor, :digest, :list], &{&1, ["Latestored slow release"]})
  end

  # User story (ADR-0056 §9 "at least once", plan D-1 criterion 4):
  # As the operator whose agent reads the digest under a consumer name on a
  # busy day,
  # I want an answer that cannot hold every row to be paged, and only its
  # last page to carry the cursor my agent confirms,
  # so that no row an answer left out falls behind the confirmed position,
  # whatever arrives while my agent pages.
  #
  # Acceptance criteria:
  # - Three securities with news, max_rows 2: the first page has two rows,
  #   truncated, more 1 and next_page, and no cursor; the page next_page names
  #   has the third and the cursor.
  # - Three more securities' news arriving between the pages: page and
  #   confirmation lose none of the six; the next read, paged again, has the
  #   three new ones and none of the earlier.
  # - Paging moves no position; only the confirmation does.
  test "a truncated digest is paged, and confirming its last page loses no row", %{now: now} do
    early = released!("Early", 3, hours_ago(now, 2))

    first = digest(consumer: "paging-run", max_rows: 2)
    assert %{"truncated" => true, "more" => 1, "next_page" => token} = first
    assert length(first["rows"]) == 2
    refute Map.has_key?(first, "cursor")
    start = position("paging-run")

    # The later ones arrive between the first page and the second.
    late = released!("Late", 3, DateTime.utc_now())

    second = digest(consumer: "paging-run", max_rows: 2, page: token)
    assert %{"truncated" => false, "cursor" => cursor} = second
    refute Map.has_key?(second, "next_page")
    assert Enum.sort(row_ids(first) ++ row_ids(second)) == Enum.sort(early)
    assert position("paging-run") == start

    after_ack = pages(consumer: "paging-run", max_rows: 2, ack_cursor: cursor)
    assert DateTime.compare(position("paging-run"), start) == :gt
    assert Enum.map(after_ack, &length(&1["rows"])) == [2, 1]
    assert after_ack |> Enum.flat_map(&row_ids/1) |> Enum.sort() == Enum.sort(late)
    assert %{"cursor" => _} = List.last(after_ack)
  end

  # User story (ADR-0056 §9 "at least once"; #1496):
  # As the operator whose agent pages the digest while feeds are fetched and
  # sources are rated,
  # I want the last pages to answer again every row such a write touched,
  # so that a security that climbs past the page my agent holds still tells
  # its story before the cursor confirms it.
  #
  # Acceptance criteria:
  # - Six securities, max_rows 2. After the first page the fourth and the
  #   fifth get a newer release and the sixth's source is rated above the others', so
  #   all three now stand before the rows already answered: the pages after
  #   it still answer them, the earlier release counted beside the newer one,
  #   none of the two rows answered and untouched, and only then the cursor.
  # - Another release of a row already answered again keeps the paging from
  #   nothing: it ends, and the next read, from the confirmed cursor, has the
  #   newer releases alone.
  test "a row that climbs between two pages is answered before the cursor", %{now: now} do
    press = "climbing-press.example.org"
    feed = feed!(%{class: "aggregator"})

    [first, second, third, fourth, fifth, sixth] =
      for n <- 1..6 do
        at = hours_ago(now, 2 + n)
        security = watched!("Climbing #{n} AG", "Climbing#{n}")
        link = "https://#{press}/#{n}"
        host = if n == 6, do: press, else: "wire.example.com"
        item = %Parsed{title: "Climbing#{n} release", link: link, source_domain: host}
        {:ok, %{stored: 1}} = Ingest.ingest(feed, [item], at)
        written!(Repo.get!(Cluster, story_of!(link)), at)
        security
      end

    read = [consumer: "climb-run", max_rows: 2, include_unlabeled: true]
    page = digest(read)
    assert {row_ids(page), page["more"]} == {[first.id, second.id], 4}

    for security <- [fourth, fifth],
        do: story!(security, title: "#{security.name} again", at: DateTime.utc_now())

    {:ok, _source} = Sources.put_source(Actor.owner_ui(), press, "secondary")

    page = digest(read ++ [page: page["next_page"]])
    assert {row_ids(page), page["more"]} == {[third.id, fourth.id], 2}

    story!(fourth, title: "Climbing 4 once more", at: DateTime.utc_now())
    last = digest(read ++ [page: page["next_page"]])
    assert Enum.map(last["rows"], &{&1["id"], &1["count"]}) == [{fifth.id, 2}, {sixth.id, 1}]
    assert %{"truncated" => false, "cursor" => cursor} = last

    next = pages(read ++ [ack_cursor: cursor])

    assert next |> Enum.flat_map(& &1["rows"]) |> Enum.map(&{&1["id"], &1["count"]}) ==
             [{fourth.id, 2}, {fifth.id, 1}]
  end

  # User story (ADR-0056 §7, §9; #1496):
  # As the operator who runs two labellers, each with its own prompt,
  # I want the pages of one read to keep the labels its first page read,
  # so that the other labeller's write between two pages cannot put a
  # security before the rows my agent has already passed.
  #
  # Acceptance criteria:
  # - The first page names no prompt_version and reads the newest, v1. A v2
  #   label is then written: the second page still reads v1 and holds the row
  #   that v2 rates highest; a read from the start takes v2.
  # - A prompt_version named with the page is the one it reads.
  test "the pages of one read keep its first page's prompt version", %{now: now} do
    early = hours_ago(now, 3)

    [rated, _other] =
      for {name, hours} <- [{"Rated", 3}, {"Other", 2}] do
        at = hours_ago(now, hours)
        security = watched!("#{name} Prompt AG", "#{name}Prompt")
        {security.id, written!(story!(security, title: "#{name} release", at: at), at)}
      end

    {rated_id, story} = rated
    old = label!(story.id, prompt_version: "v2", materiality: 3)
    overwrite!(old, created_at: early, updated_at: early)
    marker = story!(watched!("Marker Prompt AG", "MarkerPrompt"), title: "Marker", at: early)
    label!(marker.id, prompt_version: "v1", materiality: 3)

    read = [consumer: "prompt-run", max_rows: 2]
    assert %{"prompt_version" => "v1", "next_page" => token} = digest(read)
    label!(marker.id, prompt_version: "v2", materiality: 1)

    page = digest(read ++ [page: token])
    assert {page["prompt_version"], rated_id in row_ids(page)} == {"v1", true}
    assert digest(read)["prompt_version"] == "v2"
    assert digest(read ++ [page: token, prompt_version: "v2"])["prompt_version"] == "v2"
  end

  # User story (ADR-0056 §9; the security lens):
  # As the operator whose two agents page the digest under their own names
  # at once,
  # I want a page to be its consumer's own and to move nothing,
  # so that neither agent skips the other's rows or moves its position.
  #
  # Acceptance criteria:
  # - Two consumers paging at once each read their own pages; one's page
  #   token sent under the other's name answers 422 naming page.
  # - No page moves a position; one consumer's confirmation moves only its
  #   own, and the other's page token still reads.
  test "two consumers paging concurrently never move each other", %{now: now} do
    ids = "Twopager" |> released!(3, hours_ago(now, 2)) |> Enum.sort()

    a1 = digest(consumer: "run-a", max_rows: 2)
    b1 = digest(consumer: "run-b", max_rows: 2)
    {a_start, b_start} = {position("run-a"), position("run-b")}

    assert %{"page" => [_]} = refused(consumer: "run-a", page: b1["next_page"])
    assert %{"page" => [_]} = refused(consumer: "run-b", page: a1["next_page"])

    a2 = digest(consumer: "run-a", page: a1["next_page"])
    assert Enum.sort(row_ids(a1) ++ row_ids(a2)) == ids
    assert {position("run-a"), position("run-b")} == {a_start, b_start}

    digest(consumer: "run-a", ack_cursor: a2["cursor"])
    assert DateTime.compare(position("run-a"), a_start) == :gt
    assert position("run-b") == b_start

    b2 = digest(consumer: "run-b", page: b1["next_page"])
    refute Map.has_key?(b2, "restarted")
    assert Enum.sort(row_ids(b1) ++ row_ids(b2)) == ids
  end

  # User story (ADR-0056 §9; the security lens):
  # As the operator whose agent holds a page token and a cursor at once,
  # I want neither to pass for the other, and an edited or borrowed one
  # refused,
  # so that no client confirms a position by a page or skips rows by a
  # cursor.
  #
  # Acceptance criteria:
  # - A page token sent as ack_cursor, another consumer's cursor and one with
  #   another tag answer 422 naming ack_cursor and the consumer; a cursor sent
  #   as page and an edited page token answer 422 naming page.
  # - A cursor signed with the instance's secret itself, or with the pages'
  #   key, is refused: the cursors' key is derived for them alone, and an
  #   answer does not carry it.
  # - Nothing moves.
  test "a page token is no cursor, a cursor no page, and an edited one is refused",
       %{now: now} do
    released!("Tokenpage", 3, hours_ago(now, 2))
    %{"next_page" => token} = digest(consumer: "token-run", max_rows: 2)
    %{"cursor" => cursor} = digest(consumer: "token-run", page: token)
    %{"cursor" => borrowed} = digest(consumer: "other-run")
    start = position("token-run")

    signed_with = &News.issue_digest_cursor(consumer("token-run"), hours_ago(now, 1), &1)
    secret = PortfolixirWeb.Endpoint.config(:secret_key_base)

    for {name, parameter, sent} <- [
          {"a page token", :ack_cursor, token},
          {"another consumer's", :ack_cursor, borrowed},
          {"another tag", :ack_cursor, cursor <> "0"},
          {"signed with the secret", :ack_cursor, signed_with.(secret)},
          {"signed with the pages' key", :ack_cursor, signed_with.(DigestCursorKey.page_key())},
          {"a cursor", :page, cursor},
          {"another page tag", :page, token <> "0"}
        ] do
      field = to_string(parameter)
      errors = refused([{:consumer, "token-run"}, {parameter, sent}])
      assert {name, Map.keys(errors)} == {name, [field]}
      assert hd(errors[field]) =~ "token-run", name
    end

    assert position("token-run") == start

    key = DigestCursorKey.key()
    body = api_conn() |> get(@path, consumer: "token-run") |> response(200)
    assert byte_size(key) == 32

    for form <- [key, Base.encode64(key), Base.url_encode64(key, padding: false)],
        do: refute(String.contains?(body, form))

    # Signed with that key, it is the server's own.
    assert %{"since" => since} =
             digest(consumer: "token-run", ack_cursor: signed_with.(key))

    assert since == DateTime.to_iso8601(hours_ago(now, 1))
  end

  # User story (ADR-0056 §9):
  # As the operator whose agent resumes paging after another run of the
  # same consumer confirmed a newer position,
  # I want the stale page to start again from the confirmed position, and
  # to say so,
  # so that the agent neither skips the rows after it nor mistakes a fresh
  # first page for the rest of its old read.
  #
  # Acceptance criteria:
  # - A page token issued before the position moved answers the first page
  #   from the new position, with restarted true; its since is the new
  #   position.
  test "a page whose position moved meanwhile starts again from it, flagged", %{now: now} do
    released!("Stalepage", 3, hours_ago(now, 2))
    [%{"next_page" => stale}, %{"cursor" => cursor}] = pages(consumer: "stale-run", max_rows: 2)

    late = released!("Stalelate", 2, DateTime.utc_now())
    moved = digest(consumer: "stale-run", ack_cursor: cursor)
    assert Enum.sort(row_ids(moved)) == Enum.sort(late)
    refute Map.has_key?(moved, "restarted")

    restarted = digest(consumer: "stale-run", page: stale)
    assert %{"restarted" => true, "cursor" => _} = restarted
    assert Map.take(restarted, ["since", "rows"]) == Map.take(moved, ["since", "rows"])
  end

  # User story (ADR-0056 §7 fail-open, §9 at least once, C5):
  # As the operator whose labeller runs after the fetcher,
  # I want an aggregator story the digest hid as unlabelled to reach my
  # agent once the labeller rates it material,
  # so that a confirmed cursor never turns "not labelled yet" into "never".
  #
  # Acceptance criteria:
  # - A story counted `hidden` (unlabelled) in an answer whose cursor the
  #   consumer confirms, then labelled materiality 3, reads in the
  #   consumer's next digest; the stateless digest over the same window
  #   shows it.
  # - Once that answer's cursor is confirmed, it does not read again: the
  #   label's time counts once, as a member's does.
  test "a story hidden as unlabelled and labelled after the confirmation reaches the consumer once",
       %{now: now} do
    northwind = watched!("Northwind Harbour Logistics AG", "Northwind Harbour")
    item = aggregator_item!("Northwind Harbour issues a profit warning", hours_ago(now, 2))

    first = digest(consumer: "label-lag-run")
    assert %{"hidden" => 1, "rows" => []} = first

    # The labeller runs after the agent's read, and before its next one.
    label = label!(item.cluster_id, materiality: 3)

    assert row_ids(digest(since: DateTime.to_iso8601(hours_ago(now, 24)))) == [northwind.id]

    next = digest(consumer: "label-lag-run", ack_cursor: first["cursor"])
    assert row_ids(next) == [northwind.id]

    # The label was written between the two reads; a test's two cursors
    # fall within one second, so its time is set where the wall clock
    # would have put it, before the second cursor's position.
    [seconds, _tag] = String.split(next["cursor"], "~")
    before_next = DateTime.from_unix!(String.to_integer(seconds) * 1_000_000 - 1, :microsecond)
    overwrite!(label, created_at: before_next, updated_at: before_next)

    assert digest(consumer: "label-lag-run", ack_cursor: next["cursor"])["rows"] == []
  end

  # User story (ADR-0056 §9, the cap; plan D-8 security lens):
  # As the operator whose agent may call the digest with a fresh consumer
  # name each run,
  # I want the server to keep at most 32 of them and to say so,
  # so that a read cannot fill the table.
  #
  # Acceptance criteria:
  # - With 32 consumers stored, a new name answers 422 naming the cap and is
  #   not stored; a stored one still reads.
  # - No path of the API removes a consumer: DELETE answers 404.
  test "the server keeps at most 32 consumers; a new one beyond answers 422 naming the cap" do
    for n <- 1..32,
        do: Repo.insert!(%DigestConsumer{name: "run-#{n}", position: DateTime.utc_now()})

    assert %{"consumer" => [message]} = refused(consumer: "run-33")
    assert message =~ "32"
    assert %{"cursor" => _} = digest(consumer: "run-7")

    for path <- [@path <> "/consumers/run-7", "/api/v1/news/consumers/run-7"],
        do: assert({path, delete(api_conn(), path).status} == {path, 404})

    assert Repo.aggregate(DigestConsumer, :count) == 32
  end
end
