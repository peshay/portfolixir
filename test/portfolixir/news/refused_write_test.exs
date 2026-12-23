defmodule Portfolixir.News.RefusedWriteTest do
  # One write the database refuses never stops the others (ADR-0056 §2, A1,
  # F4, F5). Not async: each case adds a check or a trigger to a news table
  # inside its sandbox transaction (rolled back with it), which locks the
  # table for every other test meanwhile.
  use Portfolixir.DataCase, async: false

  @moduletag :capture_log

  import Ecto.Query
  import ExUnit.CaptureLog, only: [with_log: 1]

  import Portfolixir.NewsFixtures,
    only: [aggregator_item!: 2, feed!: 1, rss: 1, security!: 1, serve: 1, story!: 2]

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.DigestCursor
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Retention
  alias Portfolixir.News.Scheduler
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  # Two securities; what the first one's scope writes is refused. A run takes
  # the scopes by id, so the refused one comes before the other.
  setup do
    %{troubled: security!("Eastwind Dock Services AG"), healthy: security!("Northwind Canal SE")}
  end

  # The database refuses each `event` on `table` whose row meets `condition`,
  # until `allow!/1`.
  defp refuse!(event, table, condition) do
    Repo.query!("""
    CREATE FUNCTION synthetic_refusal() RETURNS trigger LANGUAGE plpgsql
    AS $$ BEGIN RAISE EXCEPTION 'synthetic failure'; END $$
    """)

    Repo.query!("""
    CREATE TRIGGER synthetic_refusal BEFORE #{event} ON #{table} FOR EACH ROW
    WHEN (#{condition}) EXECUTE FUNCTION synthetic_refusal()
    """)
  end

  defp allow!(table), do: Repo.query!("DROP TRIGGER synthetic_refusal ON #{table}")

  # User story:
  # As the operator whose feed may carry one item the database will not take,
  # I want that item refused alone, and the rest of the answer stored,
  # so that one bad item cannot stop a feed from storing anything.
  #
  # Acceptance criteria:
  # - An item the database refuses where the changeset did not is counted
  #   `invalid` in its own savepoint; the items before and after it in the
  #   same answer are stored.
  test "an item the database refuses is invalid alone", %{troubled: security} do
    feed = feed!(%{class: "issuer", security_id: security.id})

    Repo.query!(
      "ALTER TABLE news_items ADD CONSTRAINT synthetic_refusal " <>
        "CHECK (title <> 'Refused by the database')"
    )

    items =
      for {title, n} <- Enum.with_index(["First", "Refused by the database", "Third"]),
          do: %Parsed{title: title, link: "https://newsroom.example.com/n/#{n}"}

    assert {:ok, %{stored: 2, invalid: 1}} = Ingest.ingest(feed, items, DateTime.utc_now())

    stored = from(i in Item, where: i.feed_id == ^feed.id, order_by: i.id, select: i.title)
    assert Repo.all(stored) == ["First", "Third"]
  end

  # User story (N-14; ADR-0056 §12, F4):
  # As the operator whose news layer must stay a staging area,
  # I want a retention run to finish for every scope but the one whose
  # removal failed,
  # so that one scope in trouble never keeps another scope's expired items,
  # the unclaimed items, the old day rows or an abandoned consumer.
  #
  # Acceptance criteria:
  # - With the removal of the first scope refused, the run answers
  #   `{:ok, summary}`: the second scope's expired item, the expired item no
  #   security claims, the day rows older than 30 days and the consumer not
  #   confirmed for 90 days are gone.
  # - The refused scope keeps its item, is counted in `scopes_failed` and
  #   named in the log; the next run tries it again and counts none.
  test "a scope whose items cannot be removed keeps them until the next run alone", ctx do
    now = DateTime.utc_now()
    old = DateTime.add(now, -91, :day)

    for security <- [ctx.troubled, ctx.healthy], do: story!(security, at: old)
    aggregator_item!("Synthetic market wrap naming no company", old)

    {:ok, _} = DigestCursor.consumer("abandoned", nil, now, String.duplicate("k", 32))
    DigestConsumer |> Repo.get_by!(name: "abandoned") |> overwrite!(updated_at: old)

    refuse!("DELETE", "news_items", "OLD.security_id = #{ctx.troubled.id}")
    {result, log} = with_log(fn -> Retention.run(now) end)

    assert {:ok, %{scopes_failed: 1, items: 2, feed_days: 3, consumers: 1}} = result
    assert log =~ "{:security, #{ctx.troubled.id}} (en) kept for the next run"
    assert Repo.all(from(i in Item, select: i.security_id)) == [ctx.troubled.id]

    for pruned <- [FeedDay, DigestConsumer],
        do: assert({pruned, Repo.all(pruned)} == {pruned, []})

    allow!("news_items")
    assert {:ok, %{scopes_failed: 0, items: 1}} = Retention.run(now)
    assert Repo.all(Item) == []
  end

  # User story (N-15; ADR-0056 F5):
  # As the operator's agent watching the collector,
  # I want one scope whose stories cannot be written not to keep another
  # scope's items waiting,
  # so that a scope in trouble is alone with it, and its items are filed as
  # soon as they can be.
  #
  # Acceptance criteria:
  # - A fetch whose stories are refused fails, and its item stays stored on
  #   its security, in no story.
  # - Filing the unfiled items takes each scope on its own: the refused one is
  #   counted and named in the log, the other's item is filed; the next sweep
  #   tries the refused one again.
  test "a scope whose stories cannot be written keeps its item until the next sweep alone", ctx do
    now = DateTime.utc_now()
    earlier = DateTime.add(now, -600, :second)
    waiting = Repo.get!(Item, story!(ctx.healthy, at: earlier).representative_item_id)
    :ok = Stories.detach(waiting)

    refuse!("INSERT", "news_clusters", "NEW.security_id = #{ctx.troubled.id}")

    feed = feed!(%{class: "issuer", security_id: ctx.troubled.id})
    release = %{title: "Eastwind Dock issues a warning", link: "https://ir.example.com/unfiled"}
    serve(fn conn -> Plug.Conn.send_resp(conn, 200, rss([release])) end)

    assert {:error, "fetch_failed"} = Scheduler.run_one(feed.id, clock: fn -> earlier end)
    assert %{assignment: :assigned, cluster_id: nil} = kept = Repo.get_by!(Item, feed_id: feed.id)

    {result, log} = with_log(fn -> Stories.recluster_unfiled(now) end)
    assert result == %{scopes: 2, failed: 1}
    assert log =~ "{:security, #{ctx.troubled.id}} (en)"
    assert Repo.reload!(kept).cluster_id == nil
    assert is_integer(Repo.reload!(waiting).cluster_id)

    allow!("news_clusters")
    assert Stories.recluster_unfiled(now) == %{scopes: 1, failed: 0}
    assert is_integer(Repo.reload!(kept).cluster_id)
  end
end
