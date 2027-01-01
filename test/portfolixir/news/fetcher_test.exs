defmodule Portfolixir.News.FetcherTest do
  # ADR-0056 §5, A1, A3, B2: one feed's fetch. Every answer comes from a
  # plug through Req's test path and every name from the test resolver; no
  # test opens a socket or resolves a real name.
  use Portfolixir.DataCase, async: true

  import Portfolixir.NewsFixtures,
    only: [
      feed!: 1,
      issuer_feed!: 0,
      issuer_feed!: 1,
      issuer_feed!: 2,
      rss: 1,
      security!: 0,
      serve: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Net.Http
  alias Portfolixir.News
  alias Portfolixir.News.Feed
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Fetcher
  alias Portfolixir.News.Item
  alias Portfolixir.News.Pace
  alias Portfolixir.News.Parser
  alias Portfolixir.Repo

  @now ~U[2026-11-07 10:00:00.000000Z]
  @operator "Example Operator ops@example.com"

  defp serving(body, status \\ 200) do
    test_pid = self()

    fn conn ->
      send(test_pid, {:requested, conn.host, conn.request_path, conn.req_headers})
      Plug.Conn.send_resp(conn, status, body)
    end
  end

  defp redirecting(location) do
    test_pid = self()

    fn conn ->
      send(test_pid, {:requested, conn.host, conn.request_path, conn.req_headers})

      case conn.request_path do
        "/start.xml" ->
          conn |> Plug.Conn.put_resp_header("location", location) |> Plug.Conn.send_resp(302, "")

        _final ->
          Plug.Conn.send_resp(conn, 200, rss([]))
      end
    end
  end

  defp fetch(feed, plug, opts \\ []) do
    serve(plug)
    Fetcher.fetch(feed, Keyword.merge([now: @now], opts))
  end

  # What the fetches left in the mailbox since the last look: the paces
  # waited for, and whose contact each request carried.
  defp left do
    receive do
      {:paced, key} ->
        [{:paced, key} | left()]

      {:requested, _host, _path, headers} ->
        {"user-agent", agent} = List.keyfind(headers, "user-agent", 0)
        [{:sent, contact(agent)} | left()]
    after
      0 -> []
    end
  end

  defp contact(@operator), do: :operator
  defp contact("portfolixir/" <> _version), do: :app

  defp reload(feed), do: Repo.get!(Feed, feed.id)

  defp errors(feed) do
    case Repo.get_by(FeedDay, feed_id: feed.id, day: Clock.local_date(@now)) do
      nil -> 0
      day -> day.errors
    end
  end

  # User story:
  # As the operator whose instance fetches the feeds I registered,
  # I want each fetch to store what is new and record how it went on the feed,
  # so that a working feed and a failing one read differently.
  #
  # Acceptance criteria:
  # - A 200 answer is parsed and ingested; `last_fetch_at` and `last_ok_at`
  #   are the clock, `last_error` is cleared, the backoff reset.
  # - A description longer than an excerpt may be is stored cut to 600
  #   characters, not refused.
  # - An item without a usable link is left out and counted, and the fetch is
  #   a success all the same.
  # - The request carries the user agent and asks for a feed.
  describe "a successful fetch" do
    test "stores the items and records the success" do
      feed = issuer_feed!()

      body =
        rss([
          %{
            title: "Northwind opens a terminal",
            link: "https://newsroom.example.com/n/1",
            description: String.duplicate("é", 601)
          },
          %{title: "Northwind names a chair", link: "https://newsroom.example.com/n/2"},
          %{title: "A space in the link", link: "https://newsroom.example.com/n/3\u3000x"}
        ])

      assert {:ok, %{stored: 2, incomplete: 1, invalid: 0}} = fetch(feed, serving(body))

      assert_received {:requested, "newsroom.example.com", _path, headers}
      assert {"user-agent", agent} = List.keyfind(headers, "user-agent", 0)
      assert agent =~ "portfolixir"

      feed = reload(feed)
      assert feed.last_fetch_at == @now
      assert feed.last_ok_at == @now
      assert feed.last_error == nil
      assert feed.failures == 0
      assert feed.retry_at == nil

      stored = from(i in Item, where: i.feed_id == ^feed.id, select: {i.canonical_url, i.excerpt})

      assert Enum.sort(Repo.all(stored)) == [
               {"https://newsroom.example.com/n/1", String.duplicate("é", 600)},
               {"https://newsroom.example.com/n/2", nil}
             ]
    end
  end

  # User story:
  # As the operator,
  # I want a feed's URL checked with name resolution before every fetch and
  # its own host the only one a request may reach,
  # so that a registered URL, a changed DNS answer or a redirect cannot point
  # my server at my own network or at a host nobody registered (B2).
  #
  # Acceptance criteria:
  # - A feed whose name resolves to a private address makes no request and
  #   records `url_not_allowed:private_address`, counted in the day's errors.
  # - A redirect to another host makes no second request and records
  #   `url_not_allowed:host_not_allowed:<host>`, the refused hop's host
  #   normalized (lower case, no trailing dot, an IPv6 literal in brackets;
  #   a host of any other shape is left out, never the Location's text,
  #   #1356); a redirect on the same host is followed.
  describe "the URL policy (B2)" do
    test "a feed whose name resolves privately makes no request" do
      for {host, reason} <- [
            {"internal.test", "private_address"},
            {"meta.test", "private_address"},
            {"unresolvable.test", "unresolvable"}
          ] do
        feed = issuer_feed!(security!(), %{url: "https://#{host}/feed.xml"})

        assert {:error, code} = fetch(feed, serving(rss([])))
        assert code == "url_not_allowed:" <> reason
        refute_received {:requested, _, _, _}

        feed = reload(feed)
        assert feed.last_error == code
        assert feed.last_fetch_at == @now
        assert feed.last_ok_at == nil
        assert errors(feed) == 1
      end
    end

    test "a redirect to another host makes no request; one on the same host is followed" do
      feed = issuer_feed!(security!(), %{url: "https://newsroom.example.com/start.xml"})

      assert {:error, "url_not_allowed:host_not_allowed:elsewhere.example.com"} =
               fetch(feed, redirecting("https://elsewhere.example.com/feed.xml"))

      assert reload(feed).last_error ==
               "url_not_allowed:host_not_allowed:elsewhere.example.com"

      assert_received {:requested, "newsroom.example.com", "/start.xml", _}
      refute_received {:requested, _, _, _}

      assert {:error, "url_not_allowed:host_not_allowed:10.0.0.5"} =
               fetch(feed, redirecting("https://10.0.0.5/feed.xml"))

      assert_received {:requested, "newsroom.example.com", "/start.xml", _}
      refute_received {:requested, _, _, _}

      # #1356: the host normalized, never the Location's own text.
      for {location, code} <- [
            {"https://Elsewhere.EXAMPLE.com./feed.xml?token=secret",
             "url_not_allowed:host_not_allowed:elsewhere.example.com"},
            {"https://[2001:DB8::1]/feed.xml", "url_not_allowed:host_not_allowed:[2001:db8::1]"},
            # #1501: what names no host is refused for its form, before the list.
            {"https://ev%0Ail.example.com/feed.xml", "url_not_allowed:host"},
            {"https://" <> String.duplicate("a", 254) <> ".example.com/", "url_not_allowed:host"}
          ] do
        assert fetch(feed, redirecting(location)) == {:error, code}, location
        assert_received {:requested, "newsroom.example.com", "/start.xml", _}
        refute_received {:requested, _, _, _}
      end

      assert {:ok, _summary} = fetch(feed, redirecting("/moved.xml"))
      assert_received {:requested, "newsroom.example.com", "/start.xml", _}
      assert_received {:requested, "newsroom.example.com", "/moved.xml", _}
    end
  end

  # User story:
  # As the operator,
  # I want a feed that fails to say why, back off when the host asks it to,
  # and never touch another feed,
  # so that one bad host costs nothing but its own feed's freshness.
  #
  # Acceptance criteria:
  # - 429 and 5xx count `failures` and set `retry_at` exponentially from the
  #   feed's interval; a success resets both.
  # - Another status, a timeout, a failed connection, an exception, a body
  #   over the cap and a parser refusal are recorded as their code, counted
  #   in the day's errors, without backoff; a parser refusal is
  #   `parse_refused:<reason>` (A1).
  describe "failures and backoff (§5)" do
    test "429 and 5xx back off exponentially and a success resets" do
      feed = issuer_feed!(security!(), %{interval_minutes: 15})

      assert {:error, "http_429"} = fetch(feed, serving("", 429))
      feed = reload(feed)
      assert feed.failures == 1
      assert feed.retry_at == DateTime.add(@now, 30, :minute)

      assert {:error, "http_503"} = fetch(feed, serving("", 503))
      feed = reload(feed)
      assert feed.failures == 2
      assert feed.retry_at == DateTime.add(@now, 60, :minute)
      assert feed.last_error == "http_503"

      assert {:ok, _} = fetch(feed, serving(rss([])))
      feed = reload(feed)
      assert feed.failures == 0
      assert feed.retry_at == nil
      assert feed.last_error == nil
      assert errors(feed) == 2
    end

    test "the backoff is capped at a day" do
      assert Fetcher.backoff_minutes(15, 1) == 30
      assert Fetcher.backoff_minutes(15, 3) == 120
      assert Fetcher.backoff_minutes(180, 4) == 1440
      assert Fetcher.backoff_minutes(10, 60) == 1440
    end

    test "other failures are recorded by code without backoff" do
      too_large = fn conn ->
        Plug.Conn.send_resp(conn, 200, :binary.copy("a", Parser.max_bytes() + 1))
      end

      dtd = ~s(<?xml version="1.0"?><!DOCTYPE rss [<!ENTITY a "b">]><rss/>)

      # {row, the host's answer, the fetch's options, the code}
      rows = [
        {"another status", serving("", 404), [], "http_404"},
        {"no answer in time", &Req.Test.transport_error(&1, :timeout), [], "timeout"},
        {"stalled past the deadline", fn _conn -> Process.sleep(:infinity) end, [deadline_ms: 50],
         "timeout"},
        {"refused", &Req.Test.transport_error(&1, :econnrefused), [], "transport_error"},
        {"an exception while requesting", fn _conn -> raise "synthetic host failure" end, [],
         "fetch_failed"},
        {"a body over the cap", too_large, [], "body_too_large"},
        {"a DTD", serving(dtd), [], "parse_refused:dtd"},
        {"no feed", serving("<html><body>not a feed</body></html>"), [],
         "parse_refused:not_a_feed"}
      ]

      found =
        for {row, plug, opts, _code} <- rows do
          feed = issuer_feed!()
          {:error, code} = fetch(feed, plug, opts)
          feed = reload(feed)
          {row, code, {feed.last_error, feed.failures, feed.retry_at, errors(feed)}}
        end

      assert found == for({row, _plug, _opts, code} <- rows, do: {row, code, {code, 0, nil, 1}})
    end
  end

  # User story:
  # As the operator whose regulatory feeds read the SEC's filings,
  # I want its fair-access rules kept: my contact in the user agent or no
  # request at all, at most ten requests a second, and IPv4,
  # so that the instance is never the one that gets blocked.
  #
  # Acceptance criteria:
  # - A feed on `sec.gov` or a subdomain without `PORTFOLIXIR_NEWS_USER_AGENT`
  #   makes no request and records `user_agent_missing`; it stays enabled
  #   and every fetch is refused so (ADR-0056 §5, #1356).
  # - Its request options do not set `inet6` (Mint then connects over IPv4).
  # - The pace hands one host's requests out at least 100 ms apart.
  # - A fetch no caller gave a pace books its slot on the node's own, and its
  #   request leaves when that slot comes, not before.
  describe "sec.gov (§5)" do
    test "without the operator's user agent no request is made" do
      feed = feed!(%{class: "regulatory", security_id: security!().id, url: sec_url()})

      assert {:error, "user_agent_missing"} =
               fetch(feed, serving(rss([])), user_agent: nil, pace: fn _ -> :ok end)

      refute_received {:requested, _, _, _}
      assert %{last_error: "user_agent_missing", failures: 0} = reload(feed)
      assert errors(feed) == 1

      # #1356 (ADR-0056 §5's wording): the feed stays enabled, and every
      # fetch is refused before a request leaves.
      assert reload(feed).enabled

      assert {:error, "user_agent_missing"} =
               fetch(feed, serving(rss([])), user_agent: nil, pace: fn _ -> :ok end)

      refute_received {:requested, _, _, _}
    end

    # User story:
    # As the operator,
    # I want sec.gov recognised however its name is spelled, and my contact
    # sent to it and its subdomains only,
    # so that a trailing dot cannot skip the SEC's rules and no other host
    # learns who I am.
    #
    # Acceptance criteria:
    # - `sec.gov` and its subdomains, with a trailing dot or in capitals too,
    #   without the operator's user agent make no request, wait for no pace
    #   and answer `user_agent_missing`; with it, they are paced and sent it.
    # - Every other host, one that only looks like it included, receives the
    #   app's own user agent, the operator's set or not, and is not paced.
    test "sec.gov in any spelling is paced and sent the operator's contact, no other host is" do
      sec = [
        without_contact: {"user_agent_missing", []},
        with_contact: {:ok, [paced: "sec.gov", sent: :operator]}
      ]

      other = [without_contact: {:ok, [sent: :app]}, with_contact: {:ok, [sent: :app]}]

      rows = [
        {sec_url(), sec},
        {"https://www.sec.gov./cgi-bin/browse-edgar?action=getcurrent", sec},
        {"https://WWW.SEC.GOV/cgi-bin/browse-edgar?action=getcurrent", sec},
        {"https://sec.gov./x", sec},
        {"https://newsroom.example.com/x", other},
        {"https://notsec.gov/x", other},
        {"https://sec.gov.example.com/x", other}
      ]

      test_pid = self()
      pace = fn key -> send(test_pid, {:paced, key}) && :ok end

      found =
        for {url, _expected} <- rows do
          feed = issuer_feed!(security!(), %{url: url})

          outcome = fn contact ->
            case fetch(feed, serving(rss([])), user_agent: contact, pace: pace) do
              {:ok, _summary} -> {:ok, left()}
              {:error, code} -> {code, left()}
            end
          end

          {url, [without_contact: outcome.(nil), with_contact: outcome.(@operator)]}
        end

      assert found == rows
    end

    # The request is private, so this reads what builds it: the bounded
    # client sets no `inet6` by default, and the fetcher's source names none.
    test "the request does not ask for IPv6" do
      req = Http.new(max_bytes: 1_000, allowed_hosts: ["www.sec.gov"])

      transport = get_in(req.options, [:finch, :conn_opts, :transport_opts]) || []
      refute Keyword.get(transport, :inet6)
      refute get_in(req.options, [:connect_options, :inet6])
      refute Map.has_key?(req.options, :inet6)

      refute File.read!("lib/portfolixir/news/fetcher.ex") =~ ~r/[^`]inet6\s*:/
    end

    test "a request leaves when its slot on the node's pace comes, not before" do
      test_pid = self()
      feed = feed!(%{class: "regulatory", security_id: security!().id, url: sec_url()})

      serve(fn conn ->
        send(test_pid, {:left_at, System.monotonic_time(:millisecond)})
        Plug.Conn.send_resp(conn, 200, rss([]))
      end)

      # Another feed's task takes the slot before this one's.
      now = System.monotonic_time(:millisecond)
      slot = now + Pace.reserve("sec.gov")

      assert {:ok, _summary} =
               Fetcher.fetch(feed, now: @now, user_agent: @operator)

      assert_received {:left_at, left_at}
      assert left_at >= slot + 100
    end

    test "the pace spaces one host's requests at least 100 ms apart" do
      pace = start_supervised!({Pace, name: nil})

      delays = for _ <- 1..11, do: Pace.reserve(pace, "sec.gov", 1_000)
      assert delays == Enum.map(0..10, &(&1 * 100))

      # Another host has its own budget; a later start waits only for the queue.
      assert Pace.reserve(pace, "other.example.com", 1_000) == 0
      assert Pace.reserve(pace, "sec.gov", 3_000) == 0
      assert Pace.reserve(pace, "sec.gov", 3_050) == 50
    end
  end

  # User story:
  # As the operator whose instance may reach only the feeds registered in it,
  # I want the fetcher to fetch a stored feed's row and nothing a caller
  # hands it,
  # so that no module can point it at a host nobody registered or add a
  # header to its request (ADR-0056 B2).
  #
  # Acceptance criteria:
  # - A feed struct that is not stored makes no request and answers
  #   `feed_not_found`, whatever URL it carries; so does a URL in its place.
  # - A stored feed is fetched at the URL stored for it, not the struct's.
  # - Request options from a caller (`req:`) are refused before anything is
  #   sent; the one plug merged is the test configuration's.
  # - The module's functions are the ones listed, and of those that take a URL
  #   or a feed only `fetch` sends a request: the check of a URL and the
  #   record of a failure send none.
  describe "only a stored feed is fetched" do
    test "an unstored feed, whatever its URL, reaches nothing" do
      serve(serving(rss([])))

      for feed <- [
            %Feed{url: "https://api.llm-vendor.example/v1/complete?q=holdings"},
            %Feed{id: -1, class: :aggregator, url: "https://api.llm-vendor.example/v1/x"},
            "https://api.llm-vendor.example/v1/x"
          ] do
        assert {:error, "feed_not_found"} = Fetcher.fetch(feed, now: @now)
      end

      refute_received {:requested, _, _, _}
    end

    test "a stored feed is fetched at its stored URL, not the struct's" do
      feed = issuer_feed!(security!(), %{url: "https://newsroom.example.com/stored.xml"})
      serve(serving(rss([])))

      assert {:ok, _summary} =
               Fetcher.fetch(%{feed | url: "https://api.llm-vendor.example/v1/complete"},
                 now: @now
               )

      assert {:ok, _summary} = Fetcher.fetch(feed.id, now: @now)

      assert_received {:requested, "newsroom.example.com", "/stored.xml", _}
      assert_received {:requested, "newsroom.example.com", "/stored.xml", _}
      refute_received {:requested, _, _, _}
    end

    test "request options from a caller are refused before a request" do
      feed = issuer_feed!()
      serve(serving(rss([])))

      for opts <- [
            [req: [headers: [{"authorization", "Bearer synthetic"}]]],
            [req: [plug: serving(rss([]))]],
            [headers: [{"authorization", "Bearer synthetic"}]],
            [url: "https://api.llm-vendor.example/v1/x"]
          ] do
        assert_raise ArgumentError, fn -> Fetcher.fetch(feed, [now: @now] ++ opts) end
      end

      refute_received {:requested, _, _, _}
    end

    test "its functions are the listed ones, and only the fetch sends a request" do
      assert Enum.sort(Fetcher.__info__(:functions)) == [
               backoff_minutes: 2,
               check_url: 1,
               check_url: 2,
               fetch: 1,
               fetch: 2,
               record_failure: 3
             ]

      serve(serving(rss([])))
      url = "https://newsroom.example.com/feed.xml"
      feed = issuer_feed!(security!(), %{url: url})

      assert :ok = Fetcher.check_url(url)
      assert :ok = Fetcher.check_url(url, [])
      assert :ok = Fetcher.record_failure(%Feed{id: -1, url: url}, @now, "fetch_failed")
      assert :ok = Fetcher.record_failure(feed, @now, "fetch_failed")

      refute_received {:requested, _, _, _}
    end
  end

  # User story:
  # As the agent that reads what is new since my last read,
  # I want an item's `first_seen_at` to be the moment its answer arrived,
  # not the moment its fetch began,
  # so that a fetch that waited for the pace or a slow host cannot stamp an
  # item before a `since` I already read past.
  #
  # Acceptance criteria:
  # - With a clock that moves while the request runs, the stored item's
  #   `first_seen_at`, the feed's `last_fetch_at` and `last_ok_at` are the
  #   clock read after the body arrived.
  # - The scheduler's tick decides only which feeds are due: a feed it
  #   fetches stamps the server's clock read after the answer, not the tick.
  describe "the clock is read after the answer" do
    test "first_seen_at is the time the body arrived" do
      feed = issuer_feed!()
      later = DateTime.add(@now, 40, :second)
      {:ok, clock} = Agent.start_link(fn -> @now end)

      serve(fn conn ->
        Agent.update(clock, fn _ -> later end)

        Plug.Conn.send_resp(
          conn,
          200,
          rss([%{title: "Northwind opens a terminal", link: "https://newsroom.example.com/n/1"}])
        )
      end)

      assert {:ok, %{stored: 1}} = Fetcher.fetch(feed, clock: fn -> Agent.get(clock, & &1) end)

      assert [%{first_seen_at: ^later}] = Repo.all(from(i in Item, where: i.feed_id == ^feed.id))
      assert %{last_fetch_at: ^later, last_ok_at: ^later} = reload(feed)
    end

    test "the scheduler's tick is not the items' first sight" do
      feed = issuer_feed!()
      tick = ~U[2026-01-05 10:00:00.000000Z]
      started = DateTime.utc_now()

      serve(serving(rss([%{title: "Northwind ships", link: "https://newsroom.example.com/s/1"}])))

      assert [{_id, {:ok, %{stored: 1}}}] = Portfolixir.News.fetch_due(tick)

      [item] = Repo.all(from(i in Item, where: i.feed_id == ^feed.id))
      assert DateTime.compare(item.first_seen_at, started) != :lt
      assert DateTime.compare(reload(feed).last_fetch_at, started) != :lt
    end
  end

  # User story:
  # As the operator reading a feed's health,
  # I want a failed fetch recorded on the feed even when a later fetch of
  # the same feed finished first,
  # so that `last_error` never reads nil while the day counts the error.
  #
  # Acceptance criteria:
  # - A failure whose clock is earlier than the feed's recorded fetch sets
  #   `last_error`, keeps the later `last_fetch_at` and `last_ok_at`, and
  #   counts in the day's errors.
  # - A success whose clock is earlier never moves `last_fetch_at` or
  #   `last_ok_at` back.
  describe "overlapping fetches" do
    test "a fetch with an earlier clock is recorded without moving the times back" do
      later = DateTime.add(@now, 2, :minute)
      ok = serving(rss([]))
      missing = serving("", 404)

      # {row, the answer to the fetch at `later`, which finishes first, the
      # answer to the one at @now, the feed's record, the day's errors}
      rows = [
        {"a failure after a success", ok, missing,
         %{last_error: "http_404", last_fetch_at: later, last_ok_at: later}, 1},
        {"a success after a failure", missing, ok,
         %{last_error: nil, last_fetch_at: later, last_ok_at: @now}, 1},
        {"a success after a success", ok, ok,
         %{last_error: nil, last_fetch_at: later, last_ok_at: later}, 0}
      ]

      found =
        for {row, first, second, record, _errors} <- rows do
          feed = issuer_feed!()
          fetch(feed, first, now: later)
          fetch(feed, second, now: @now)
          {row, Map.take(reload(feed), Map.keys(record)), errors(feed)}
        end

      assert found == for({row, _, _, record, errors} <- rows, do: {row, record, errors})
    end
  end

  # User story (Sprint 45's closing act):
  # As the operator who corrects the address of a feed that kept failing,
  # I want the new address fetched when the feed is due,
  # so that it does not wait out up to a day of the old address's backoff.
  #
  # Acceptance criteria:
  # - Another address takes the error, the failures and the wait away; when the
  #   feed was last fetched, and when with success, stays.
  # - Any other change, and the same address sent again, leaves them.
  test "a corrected address does not wait out the old one's failures" do
    feed = issuer_feed!()
    for _try <- 1..3, do: fetch(feed, fn conn -> Plug.Conn.send_resp(conn, 503, "") end)
    record = &Map.take(reload(&1), [:last_fetch_at, :last_error, :failures, :retry_at])
    failing = record.(feed)
    assert %{last_error: "http_503", failures: 3, retry_at: %DateTime{}} = failing

    change = fn attrs ->
      {:ok, :updated, _feed} = News.put_feed(Actor.owner_ui(), attrs, id: feed.id)
      record.(feed)
    end

    assert change.(%{interval_minutes: 30, url: feed.url}) == failing

    assert change.(%{url: feed.url <> "?corrected"}) ==
             %{failing | last_error: nil, failures: 0, retry_at: nil}
  end

  # User story (#1497; ADR-0056 §4):
  # As the operator who corrects a feed while its first fetch is under way,
  # I want the answer filed by what the feed names when it is stored, and
  # dropped when it came from an address the feed no longer has,
  # so that one company's release is never filed as another's own.
  #
  # Acceptance criteria:
  # - Bound to another security during the request: the item is that one's.
  # - Given another address as well: nothing is stored, the fetch answers
  #   `url_changed`, and the feed's record stays as it was, so the new address
  #   is fetched at the next tick.
  describe "a feed changed while it is fetched" do
    test "files the answer by its new binding, and drops an old address's" do
      other = "https://other-newsroom.example.com/feed.xml"

      rows = [
        {"another security", %{}, {:ok, 1}, [:corrected]},
        {"another security and address", %{url: other}, {:error, "url_changed"}, []}
      ]

      for {row, changes, outcome, filed} <- rows do
        [first, corrected] = [security!(), security!()]
        feed = issuer_feed!(first)
        body = rss([%{title: "Northwind ships", link: "https://newsroom.example.com/c/1"}])

        during = fn conn ->
          {:ok, :updated, _feed} =
            News.put_feed(Actor.owner_ui(), Map.put(changes, :security_id, corrected.id),
              id: feed.id
            )

          Plug.Conn.send_resp(conn, 200, body)
        end

        answer =
          case fetch(feed, during) do
            {:ok, %{stored: stored}} -> {:ok, stored}
            error -> error
          end

        assert {row, answer} == {row, outcome}
        names = %{first.id => :first, corrected.id => :corrected}
        items = Repo.all(from(i in Item, where: i.feed_id == ^feed.id, select: i.security_id))
        assert {row, Enum.map(items, &names[&1])} == {row, filed}

        fetched? = match?({:ok, _stored}, outcome)
        assert {row, reload(feed).last_fetch_at != nil} == {row, fetched?}
      end
    end

    # The same story, for the fetch that fails: an address is replaced because
    # it fails, so its last failure often arrives after the correction.
    #
    # Acceptance criteria:
    # - Whatever the old address answers, the fetch answers `url_changed`; the
    #   new address carries no error, no failure and no wait, and the day
    #   counts none.
    # - A fetch whose task ended without an answer leaves none there either.
    # - A failure of the address the feed still has is recorded as before.
    test "an old address's failure is not recorded on the new one" do
      untouched = %{last_fetch_at: nil, last_error: nil, failures: 0, retry_at: nil}
      record = &Map.take(reload(&1), Map.keys(untouched))

      for {row, status, body} <- [
            {"a server error", 503, ""},
            {"a missing page", 404, ""},
            {"no feed", 200, "<html></html>"}
          ] do
        feed = issuer_feed!()

        during = fn conn ->
          {:ok, :updated, _feed} =
            News.put_feed(Actor.owner_ui(), %{url: feed.url <> "?corrected"}, id: feed.id)

          Plug.Conn.send_resp(conn, status, body)
        end

        assert {row, fetch(feed, during)} == {row, {:error, "url_changed"}}
        assert {row, record.(feed), errors(feed)} == {row, untouched, 0}

        # The scheduler's record, of the feed as its task was started with it.
        assert {row, Fetcher.record_failure(feed, @now, "timeout")} == {row, :ok}
        assert {row, record.(feed), errors(feed)} == {row, untouched, 0}

        assert {row, Fetcher.record_failure(reload(feed), @now, "timeout")} == {row, :ok}
        assert {row, reload(feed).last_error, errors(feed)} == {row, "timeout", 1}
      end
    end
  end

  defp sec_url,
    do: "https://www.sec.gov/cgi-bin/browse-edgar?action=getcurrent&CIK=0000000001&output=atom"
end
