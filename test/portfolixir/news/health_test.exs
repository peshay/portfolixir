defmodule Portfolixir.News.HealthTest do
  # ADR-0056 §6, §14 item 5, A3 (Sprint 27, N6): the health read, at a
  # fixture clock. Items are stored through the ingest at that clock; a
  # feed's fetch record is written as the fetcher writes it. Synthetic
  # items and hosts only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.News
  alias Portfolixir.News.Feed
  alias Portfolixir.News.Fetcher
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  @now ~U[2026-11-07 10:00:00.000000Z]

  defp parsed(n, attrs \\ %{}) do
    struct!(
      Parsed,
      Map.merge(
        %{title: "Synthetic item #{n}", link: "https://newsroom.example.com/h/#{n}"},
        attrs
      )
    )
  end

  defp ingest!(feed, items, at) do
    {:ok, %{stored: stored}} = Ingest.ingest(feed, items, at)
    assert stored == length(items)
  end

  defp promote!(url, note_id) do
    Item
    |> Repo.get_by!(canonical_url: url)
    |> Item.changeset(%{status: :promoted, note_ids: [note_id]})
    |> Repo.update!()
  end

  defp health(feed, now), do: now |> News.health() |> Map.fetch!(:feeds) |> by_id(feed)

  defp by_id(feeds, feed), do: Enum.find(feeds, &(&1.id == feed.id))

  defp issuer_feed!, do: feed!(%{class: "issuer", security_id: security!().id})

  # User story:
  # As the operator who must not mistake a dead feed for a quiet one,
  # I want a feed that has had no successful fetch for 24 hours to read
  # stale, and a new feed not to read stale before it had its chance,
  # so that a dead collector is visibly dead within a day (§6, §14 item 5).
  #
  # Acceptance criteria:
  # - `stale` is false 1 µs before 24 hours after `last_ok_at` and true at
  #   exactly 24 hours.
  # - A feed never fetched is stale once it was created 24 hours ago or
  #   more, and not before.
  # - A disabled feed is never stale: nobody asked it to fetch.
  # - `enabled`, `last_ok_at` and `last_error` are reported as stored.
  test "a feed is stale 24 hours after its last successful fetch, or its creation" do
    day_ago = DateTime.add(@now, -24, :hour)
    within = DateTime.add(day_ago, 1, :microsecond)

    rows =
      for {name, fields, stale} <- [
            {"fetched 24 hours ago", [last_ok_at: day_ago, last_fetch_at: day_ago], true},
            {"fetched within them",
             [last_ok_at: within, last_fetch_at: @now, last_error: "timeout"], false},
            {"never fetched, created 24 hours ago", [inserted_at: day_ago], true},
            {"never fetched, created within them", [inserted_at: within], false},
            {"disabled", [inserted_at: day_ago, enabled: false], false}
          ],
          do: {name, overwrite!(issuer_feed!(), fields), stale}

    feeds = News.health(@now).feeds

    for {name, stored, stale} <- rows do
      told = by_id(feeds, stored)
      assert {name, told.stale} == {name, stale}

      for field <- [:enabled, :last_ok_at, :last_error],
          do: assert({name, field, told[field]} == {name, field, Map.fetch!(stored, field)})
    end
  end

  # User story (#1356, Sprint 30 A2; Sprint 30 closing act, agent's lens,
  # finding 3):
  # As the operator's agent checking the collector,
  # I want `retry_at` only while a backoff is in force,
  # so that a feed whose backoff ended and then failed without backing off
  # does not read as still waiting.
  #
  # Acceptance criteria:
  # - A 429 sets `failures` 1 and `retry_at` in the future; health answers it.
  # - After the backoff's end a timeout (no backoff) leaves both stored, and
  #   health answers `retry_at` nil while `failures` stays 1: the
  #   consecutive 429 and 5xx answers until the next success.
  # - At the very instant of `retry_at` the backoff is over: nil.
  describe "the backoff (§5)" do
    test "retry_at is answered only while it is in the future" do
      feed = issuer_feed!()

      serve(fn conn -> Plug.Conn.send_resp(conn, 429, "") end)
      assert {:error, "http_429"} = Fetcher.fetch(feed, now: @now)
      retry_at = Repo.get!(Feed, feed.id).retry_at
      assert DateTime.compare(retry_at, @now) == :gt

      assert %{failures: 1, retry_at: ^retry_at} = health(feed, @now)
      assert %{retry_at: nil} = health(feed, retry_at)

      after_backoff = DateTime.add(retry_at, 1, :minute)
      serve(fn conn -> Req.Test.transport_error(conn, :timeout) end)
      assert {:error, "timeout"} = Fetcher.fetch(feed, now: after_backoff)

      assert %{retry_at: ^retry_at, failures: 1} = Repo.get!(Feed, feed.id)

      assert %{failures: 1, retry_at: nil, last_error: "timeout"} =
               health(feed, after_backoff)
    end
  end

  # User story:
  # As the operator,
  # I want each feed's items and errors of the last 24 hours,
  # so that a feed that answers but brings nothing, or fails half the time,
  # shows it.
  #
  # Acceptance criteria:
  # - `items_24h` counts the feed's items first seen within the 24 hours
  #   before the clock (an item first seen exactly 24 hours ago is out).
  # - `err_24h` is the errors of the feed's day rows of today and yesterday
  #   (FeedDay: overlap, never loss), not of the day before.
  describe "the last 24 hours" do
    test "items_24h and err_24h" do
      feed = issuer_feed!()

      ingest!(feed, [parsed(1)], DateTime.add(@now, -24, :hour))
      ingest!(feed, [parsed(2), parsed(3)], DateTime.add(@now, -23, :hour))

      for {days, errors} <- [{0, 1}, {1, 2}, {2, 4}],
          do: Ingest.add_to_day(feed.id, DateTime.add(@now, -days, :day), errors: errors)

      assert %{items_24h: 2, err_24h: 3} = health(feed, @now)
    end
  end

  # User story (A3; ADR-0056 amendment of 2026-11-08, C4, answered by
  # Sprint 28's N2 now that §8's promotion exists, N5):
  # As the operator whose agent may register feeds nobody reads,
  # I want each feed's items and promoted stories of 30 days, its yield,
  # and a flag on a busy feed none of whose stories was kept,
  # so that I see which feed floods without being read, and decide.
  #
  # Acceptance criteria:
  # - `items_30d` counts the feed's items first seen within 30 days.
  # - `promoted_30d` counts the promoted stories those items are in (§8: a
  #   story is promoted once a member is; an item outside a story is its
  #   own), each story once.
  # - `yield_30d` is promoted_30d over items_30d, an exact Decimal rounded
  #   to 4 places (nil without items); `low_yield` is true at 50 items or
  #   more with none promoted, false at 49 or with one promoted. C4's
  #   `yield` placeholder is gone.
  describe "yield (A3, C4)" do
    test "yield_30d is promoted stories over items, and low_yield flags 50 items none kept" do
      feed = issuer_feed!()
      at = DateTime.add(@now, -2, :day)
      ingest!(feed, Enum.map(1..49, &parsed/1), at)

      assert %{items_30d: 49, promoted_30d: 0, low_yield: false} = reported = health(feed, @now)
      assert Decimal.equal?(reported.yield_30d, Decimal.new("0.0000"))
      refute Map.has_key?(reported, :yield)

      ingest!(feed, [parsed(50)], at)
      assert %{items_30d: 50, promoted_30d: 0, low_yield: true} = health(feed, @now)

      promote!("https://newsroom.example.com/h/7", 9001)
      promote!("https://newsroom.example.com/h/8", 9002)
      promote!("https://newsroom.example.com/h/9", 9003)

      assert %{promoted_30d: 3, low_yield: false, yield_30d: yield} = health(feed, @now)
      assert Decimal.equal?(yield, Decimal.new("0.06"))
      assert yield == Decimal.new("0.0600")

      quiet = issuer_feed!()
      assert %{items_30d: 0, yield_30d: nil, low_yield: false} = health(quiet, @now)
    end

    test "a promoted story counts once, for every feed with an item in it" do
      {:ok, security} =
        Catalog.update_security(Actor.owner_ui(), security!(), %{
          news_watch: true,
          news_aliases: [%{token: "Northwind", context: [], case: "insensitive"}]
        })

      issuer = feed!(%{class: "issuer", security_id: security.id})
      search = feed!(%{class: "aggregator", url: "https://search.example.com/rss?q=y"})
      at = DateTime.add(@now, -1, :day)

      release = "Northwind ships a crane order"

      ingest!(
        issuer,
        [
          parsed(1, %{title: release}),
          parsed(2, %{title: "Northwind ships crane order"}),
          parsed(3, %{title: "Northwind names a new chair"}),
          parsed(4, %{title: "Northwind opens a terminal"})
        ],
        at
      )

      ingest!(
        search,
        [
          parsed(5, %{
            title: release <> " today",
            link: "https://search.example.com/r?u=5",
            source_domain: "wire.example.com"
          }),
          parsed(6, %{
            title: "Northwind wins an award",
            link: "https://search.example.com/r?u=6",
            source_domain: "wire.example.com"
          })
        ],
        at
      )

      # Both of the issuer's members of the story are promoted: one story.
      promote!("https://newsroom.example.com/h/1", 9002)
      promote!("https://newsroom.example.com/h/2", 9003)

      assert %{items_30d: 4, promoted_30d: 1} = health(issuer, @now)

      # The aggregator's item sits in the promoted story.
      assert %{items_30d: 2, promoted_30d: 1} = health(search, @now)

      # Beyond 30 days nothing counts.
      later = DateTime.add(at, 30, :day)
      assert %{items_30d: 0, promoted_30d: 0} = health(issuer, later)
    end
  end

  # User story:
  # As the operator's agent checking the collection each morning,
  # I want the day's unassigned and ambiguous items and what was dropped,
  # by reason, and blocked,
  # so that a queue that grows or a source that floods is seen the same day.
  #
  # Acceptance criteria (§6):
  # - `day.unassigned` and `day.ambiguous` count the items first seen on
  #   the server's day of the clock that are still unassigned or ambiguous;
  #   an item first seen the day before is not counted.
  # - `day.dropped` gives today's `cap`, `no_source` and `old` over every
  #   feed, `day.blocked` today's blocked drops; yesterday's rows are not
  #   counted.
  describe "the day's counts (§6)" do
    test "unassigned, ambiguous, dropped by reason and blocked" do
      for {name, token} <- [{"Northwind Harbour AG", "Northwind"}, {"Larkspur Inc", "Larkspur"}] do
        {:ok, _} =
          Catalog.update_security(Actor.owner_ui(), security!(name), %{
            news_watch: true,
            news_aliases: [%{token: token, context: [], case: "insensitive"}]
          })
      end

      search = feed!(%{class: "aggregator", url: "https://search.example.com/rss?q=d"})
      other = issuer_feed!()

      agg = fn n, title ->
        parsed(n, %{
          title: title,
          link: "https://search.example.com/r?u=#{n}",
          source_domain: "wire.example.com"
        })
      end

      today = Clock.local_date(@now)
      yesterday = DateTime.add(@now, -1, :day)

      ingest!(search, [agg.(1, "Markets drift")], yesterday)

      ingest!(
        search,
        [
          agg.(2, "Markets drift again"),
          agg.(3, "Northwind and Larkspur merge"),
          agg.(4, "Northwind grows")
        ],
        @now
      )

      Ingest.add_to_day(search.id, @now, dropped_cap: 1, dropped_no_source: 2, dropped_old: 3)
      Ingest.add_to_day(other.id, @now, dropped_old: 1, dropped_blocked: 4)
      Ingest.add_to_day(other.id, yesterday, dropped_cap: 9, dropped_blocked: 9)

      assert %{
               date: ^today,
               unassigned: 1,
               ambiguous: 1,
               dropped: %{cap: 1, no_source: 2, old: 4},
               blocked: 4
             } = News.health(@now).day
    end
  end

  # User story (N-15; ADR-0056 F5):
  # As the operator's agent watching the collector,
  # I want the health read to count the assigned items that sit in no story,
  # so that a stored item no read shows is visible as a number.
  #
  # Acceptance criteria:
  # - `unfiled` counts the assigned items in no story from 120 seconds after
  #   they entered their scope, the time a fetch may take to write a story;
  #   0 once they are filed.
  test "unfiled counts the assigned items left without a story" do
    story = story!(security!(), at: @now)
    settled = DateTime.add(@now, 120, :second)
    assert News.health(settled).unfiled == 0

    :ok = Item |> Repo.get!(story.representative_item_id) |> Stories.detach()
    assert News.health(DateTime.add(settled, -1, :microsecond)).unfiled == 0
    assert News.health(settled).unfiled == 1

    Stories.recluster_unfiled(settled)
    assert News.health(DateTime.add(settled, 1, :day)).unfiled == 0
  end
end
