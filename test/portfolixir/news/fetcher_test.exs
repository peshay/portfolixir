defmodule Portfolixir.News.FetcherTest do
  # ADR-0056 §5, A1, A3, B2 (Sprint 27, N3): one feed's fetch. Every
  # answer comes from a plug through Req's test path and every name from
  # the test resolver; no test opens a socket or resolves a real name.
  use Portfolixir.DataCase, async: true

  import Ecto.Query
  import Portfolixir.NewsFixtures

  alias Portfolixir.Clock
  alias Portfolixir.Net.Http
  alias Portfolixir.News.Feed
  alias Portfolixir.News.FeedDay
  alias Portfolixir.News.Fetcher
  alias Portfolixir.News.Item
  alias Portfolixir.News.Pace
  alias Portfolixir.News.Parser
  alias Portfolixir.Repo

  @now ~U[2026-11-07 10:00:00.000000Z]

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

  defp reload(feed), do: Repo.get!(Feed, feed.id)

  defp errors(feed) do
    case Repo.get_by(FeedDay, feed_id: feed.id, day: Clock.local_date(@now)) do
      nil -> 0
      day -> day.errors
    end
  end

  defp issuer_feed!(attrs \\ %{}),
    do: feed!(Map.merge(%{class: "issuer", security_id: security!().id}, attrs))

  # User story:
  # As the operator whose instance fetches the feeds I registered,
  # I want each fetch to store what is new and record how it went on the feed,
  # so that a working feed and a failing one read differently.
  #
  # Acceptance criteria:
  # - A 200 answer is parsed and ingested; `last_fetch_at` and `last_ok_at`
  #   are the clock, `last_error` is cleared, the backoff reset.
  # - The request carries the user agent and asks for a feed.
  describe "a successful fetch" do
    test "stores the items and records the success" do
      feed = issuer_feed!()

      body =
        rss([
          %{title: "Northwind opens a terminal", link: "https://newsroom.example.com/n/1"},
          %{title: "Northwind names a chair", link: "https://newsroom.example.com/n/2"}
        ])

      assert {:ok, %{stored: 2}} = fetch(feed, serving(body))

      assert_received {:requested, "newsroom.example.com", _path, headers}
      assert {"user-agent", agent} = List.keyfind(headers, "user-agent", 0)
      assert agent =~ "portfolixir"

      feed = reload(feed)
      assert feed.last_fetch_at == @now
      assert feed.last_ok_at == @now
      assert feed.last_error == nil
      assert feed.failures == 0
      assert feed.retry_at == nil

      assert Repo.aggregate(from(i in Item, where: i.feed_id == ^feed.id), :count) == 2
    end

    # Closing act, C6: the operator's contact goes to sec.gov only.
    test "the operator's user agent is not sent to a host other than sec.gov" do
      feed = issuer_feed!()
      fetch(feed, serving(rss([])), user_agent: "Example Operator ops@example.com")

      assert_received {:requested, _host, _path, headers}
      assert {"user-agent", agent} = List.keyfind(headers, "user-agent", 0)
      assert agent =~ "portfolixir"
      refute agent =~ "ops@example.com"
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
        feed = issuer_feed!(%{url: "https://#{host}/feed.xml"})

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

    test "check_url/1 refuses what the registration must refuse" do
      assert :ok = Fetcher.check_url("https://newsroom.example.com/feed.xml")

      assert {:error, {:url_not_allowed, :private_address}} =
               Fetcher.check_url("https://lan.test/feed.xml")

      assert {:error, {:url_not_allowed, :scheme}} =
               Fetcher.check_url("http://newsroom.example.com/feed.xml")

      assert {:error, {:url_not_allowed, :userinfo}} =
               Fetcher.check_url("https://u:p@newsroom.example.com/feed.xml")
    end

    test "a redirect to another host makes no request; one on the same host is followed" do
      feed = issuer_feed!(%{url: "https://newsroom.example.com/start.xml"})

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
            {"https://ev%0Ail.example.com/feed.xml", "url_not_allowed:host_not_allowed"},
            {"https://" <> String.duplicate("a", 254) <> ".example.com/",
             "url_not_allowed:host_not_allowed"}
          ] do
        assert {:error, ^code} = fetch(feed, redirecting(location)), location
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
  # - Another status, a timeout, a body over the cap and a parser refusal
  #   are recorded as their code, counted in the day's errors, without
  #   backoff; a parser refusal is `parse_refused:<reason>` (A1).
  describe "failures and backoff (§5)" do
    test "429 and 5xx back off exponentially and a success resets" do
      feed = issuer_feed!(%{interval_minutes: 15})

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

      stalled = fn conn ->
        Process.sleep(500)
        Plug.Conn.send_resp(conn, 200, rss([]))
      end

      cases = [
        {serving("", 404), [], "http_404"},
        {fn conn -> Req.Test.transport_error(conn, :timeout) end, [], "timeout"},
        {stalled, [deadline_ms: 50], "timeout"},
        {fn conn -> Req.Test.transport_error(conn, :econnrefused) end, [], "transport_error"},
        {too_large, [], "body_too_large"},
        {serving(~s(<?xml version="1.0"?><!DOCTYPE rss [<!ENTITY a "b">]><rss/>)), [],
         "parse_refused:dtd"},
        {serving("<html><body>not a feed</body></html>"), [], "parse_refused:not_a_feed"}
      ]

      for {plug, opts, code} <- cases do
        feed = issuer_feed!()
        assert {:error, ^code} = fetch(feed, plug, opts)

        feed = reload(feed)
        assert feed.last_error == code
        assert feed.failures == 0
        assert feed.retry_at == nil
        assert errors(feed) == 1
      end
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

      assert {:ok, _} =
               fetch(feed, serving(rss([])),
                 user_agent: "Example Operator ops@example.com",
                 pace: fn _ -> :ok end
               )

      assert_received {:requested, "www.sec.gov", _, headers}
      assert {"user-agent", "Example Operator ops@example.com"} in headers
    end

    # The request is private (closing act, SEC1), so this reads what builds
    # it: the bounded client sets no `inet6` by default, and the fetcher's
    # source names none.
    # User story (closing act, SEC3 and C6):
    # As the operator,
    # I want sec.gov recognised however its name is spelled, and my contact
    # sent to it and its subdomains only,
    # so that a trailing dot cannot skip the SEC's rules and no other host
    # learns who I am.
    #
    # Acceptance criteria:
    # - `www.sec.gov.` (a trailing dot) and `WWW.SEC.GOV` without the
    #   operator's user agent make no request and record
    #   `user_agent_missing`; with it, they are paced and sent it.
    # - Every host but sec.gov and its subdomains receives the app's own
    #   user agent, the operator's set or not.
    test "a trailing dot or capitals do not skip the user agent or the pace" do
      test_pid = self()
      pace = fn key -> send(test_pid, {:paced, key}) && :ok end

      for url <- [
            "https://www.sec.gov./cgi-bin/browse-edgar?action=getcurrent",
            "https://WWW.SEC.GOV/cgi-bin/browse-edgar?action=getcurrent",
            "https://sec.gov./x"
          ] do
        feed = feed!(%{class: "regulatory", security_id: security!().id, url: url})

        assert {:error, "user_agent_missing"} =
                 fetch(feed, serving(rss([])), user_agent: nil, pace: pace),
               url

        refute_received {:requested, _, _, _}
        refute_received {:paced, _}

        assert {:ok, _} =
                 fetch(feed, serving(rss([])),
                   user_agent: "Example Operator ops@example.com",
                   pace: pace
                 )

        assert_received {:paced, "sec.gov"}
        assert_received {:requested, _host, _path, headers}
        assert {"user-agent", "Example Operator ops@example.com"} in headers
      end
    end

    test "a look-alike of sec.gov is neither paced nor sent the operator's user agent" do
      test_pid = self()
      pace = fn key -> send(test_pid, {:paced, key}) && :ok end

      for url <- ["https://notsec.gov/x", "https://sec.gov.example.com/x"] do
        feed = issuer_feed!(%{url: url})
        fetch(feed, serving(rss([])), user_agent: "Example Operator ops@example.com", pace: pace)

        refute_received {:paced, _}
        assert_received {:requested, _host, _path, headers}
        refute {"user-agent", "Example Operator ops@example.com"} in headers
      end
    end

    test "the request does not ask for IPv6" do
      req = Http.new(max_bytes: 1_000, allowed_hosts: ["www.sec.gov"])

      transport = get_in(req.options, [:finch, :conn_opts, :transport_opts]) || []
      refute Keyword.get(transport, :inet6)
      refute get_in(req.options, [:connect_options, :inet6])
      refute Map.has_key?(req.options, :inet6)

      refute File.read!("lib/portfolixir/news/fetcher.ex") =~ ~r/[^`]inet6\s*:/
    end

    test "every sec.gov request goes through the pace, other hosts do not" do
      test_pid = self()
      pace = fn key -> send(test_pid, {:paced, key}) && :ok end
      agent = [user_agent: "Example Operator ops@example.com", pace: pace]

      feed = feed!(%{class: "regulatory", security_id: security!().id, url: sec_url()})
      fetch(feed, serving(rss([])), agent)
      assert_received {:paced, "sec.gov"}

      fetch(issuer_feed!(), serving(rss([])), agent)
      refute_received {:paced, _}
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
               Fetcher.fetch(feed, now: @now, user_agent: "Example Operator ops@example.com")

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

  # --- closing act, Fix-1 ---------------------------------------------------

  # User story (closing act, SEC1):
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
  describe "only a stored feed is fetched (closing act, SEC1)" do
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
      feed = issuer_feed!(%{url: "https://newsroom.example.com/stored.xml"})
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

      assert :ok = Fetcher.check_url(url)
      assert :ok = Fetcher.check_url(url, [])
      assert :ok = Fetcher.record_failure(%Feed{id: -1, url: url}, @now, "fetch_failed")
      assert :ok = Fetcher.record_failure(issuer_feed!(%{url: url}), @now, "fetch_failed")

      refute_received {:requested, _, _, _}
    end
  end

  # User story (closing act, KNOWN first_seen_at):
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
  describe "the clock is read after the answer (closing act, KNOWN)" do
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

  # User story (closing act, EDGE4):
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
  describe "overlapping fetches (closing act, EDGE4)" do
    test "an earlier failure is recorded after a later success" do
      feed = issuer_feed!()
      later = DateTime.add(@now, 2, :minute)

      assert {:ok, _} = fetch(feed, serving(rss([])), now: later)
      assert {:error, "http_404"} = fetch(feed, serving("", 404), now: @now)

      assert %{last_error: "http_404", last_fetch_at: ^later, last_ok_at: ^later} = reload(feed)
      assert errors(feed) == 1
    end

    test "an earlier success never moves the record back" do
      feed = issuer_feed!()
      later = DateTime.add(@now, 2, :minute)

      assert {:error, "http_404"} = fetch(feed, serving("", 404), now: later)
      assert {:ok, _} = fetch(feed, serving(rss([])), now: @now)

      assert %{last_error: nil, last_fetch_at: ^later, last_ok_at: @now} = reload(feed)
    end
  end

  # --- end closing act, Fix-1 -----------------------------------------------

  defp sec_url,
    do: "https://www.sec.gov/cgi-bin/browse-edgar?action=getcurrent&CIK=0000000001&output=atom"
end
