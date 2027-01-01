defmodule Portfolixir.Invariants.ScopeB4NonGoalNamesTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.ScopeVocabulary
  alias PortfolixirWeb.LiveSource

  # NFR-9 backstop B4 (Sprint 16 Lane N, #885). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:nongoal.order_creation
  #   gate:nongoal.automated_trading_or_payment
  #   gate:nongoal.advice
  #   gate:nongoal.raw_news_archive
  #   gate:nongoal.external_llm_calls
  #   gate:gated.level_d_backtesting
  #   gate:gated.b3_3_data_acquisition
  #   gate:gated.b3_7_push_delivery
  #   gate:gated.b3_8_local_model
  #   gate:gated.phase3_readonly_sync
  #   gate:gated.document_intake
  #
  # User story:
  # As the operator who reads decisions rather than code,
  # I want a meta-test that fails when a route, an MCP tool, a LiveView event,
  # a table or a module is named for a permanent non-goal (orders, trading,
  # payment, moving money, executing a rebalance, advice, a news archive, an
  # LLM call) or for a gated capability that has no accepted ADR,
  # so that the first file of a forbidden feature is refused by name, before
  # its behaviour exists to be reviewed.
  #
  # Acceptance criteria:
  # - Every router route, every tool in mcp-server/src/tools.ts, every event a
  #   page answers, every table of the database schema and every application
  #   module is checked. The words are those of Portfolixir.ScopeVocabulary,
  #   which the gate on dependencies uses too.
  # - An event counts whether a clause of `handle_event/3` matches its name or a
  #   guard compares it; a clause that acts on an event it does not name fails.
  # - Legitimate words are excused by phrase, never by dropping the word: an
  #   allowance order is a tax record (ADR-0031), quote and FX sync are inside
  #   the line B3.3 draws (ADR-0005, ADR-0007). A permanent-class excuse carries
  #   a reason; a gated-class excuse names an accepted ADR. It excuses the words
  #   it spells: `news archive` is refused wherever the news layer names it.
  # - The ledger's transfer kinds and ADR-0023's display-only rebalancing hints
  #   are values and payload fields, not names of a surface, so nothing is
  #   excused for them today; a surface named for one takes an entry with
  #   ADR-0023 or the ledger's reason.
  # - The matcher catches synthetic violations of every kind of name, so a
  #   clean tree cannot pass vacuously, and an excuse still excuses a real name.

  @vocabulary ScopeVocabulary.entries(:name)

  # An excuse masks the words of a phrase in a name. A match with a word outside
  # the mask stands, so `portfolixir.quotes.sync_broker` fails on `broker` and
  # `Portfolixir.News.Archive` on `news` with `archive`. `kinds: :all` or a
  # list of name kinds. A permanent-class excuse needs a `reason`, a gated-class
  # one an accepted `adr`.
  @excuses [
    %{
      phrases: [~w(allowance order), ~w(allowance orders)],
      kinds: :all,
      class: :permanent,
      reason:
        "a tax-exemption instruction (Freistellungsauftrag) transcribed as a " <>
          "recorded tax parameter (ADR-0031) — not a market order"
    },
    %{
      phrases: [~w(quote sync), ~w(quotes sync), ~w(sync quotes)],
      kinds: :all,
      class: :gated,
      adr: "ADR-0005",
      reason: "quote history acquisition, inside the line B3.3 draws ('beyond quotes and FX')"
    },
    %{
      phrases: [~w(rate sync), ~w(rates sync), ~w(sync rates)],
      kinds: :all,
      class: :gated,
      adr: "ADR-0007",
      reason: "ECB exchange-rate acquisition, inside the line B3.3 draws ('beyond quotes and FX')"
    },
    # --- ADR-0056 news layer (N2) ----------------------------------------
    %{
      phrases: [
        ~w(news sources),
        ~w(news feeds),
        ~w(news feed),
        ~w(news items),
        ~w(news clusters),
        ~w(news item tombstones),
        ~w(news feed drops)
      ],
      kinds: [:table],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "ADR-0056 opened B3.3 for news feeds; retention §12 and the 600-char cap keep it " <>
          "from being an archive. Exactly the news layer's tables (feeds, sources, items, " <>
          "stories, day counters, retention's URL-hash tombstones and the day's drop " <>
          "record: closing act COR2, COR4); " <>
          "another news name (news_articles, news_archives) is " <>
          "still caught"
    },
    # --- end ADR-0056 news layer (N2) ------------------------------------
    # Sprint 27 N1: the news context's modules. Modules only: a table, a route
    # or a tool named for news takes its own entry in the story that adds it.
    %{
      phrases: [~w(portfolixir news)],
      kinds: [:module],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "the news layer ADR-0056 opened (gate B3.3, for news feeds only): excerpts of " <>
          "at most 600 characters kept 90 days, so not the raw news archive the non-goal names"
    },
    # --- Sprint 27 N8 begin ---
    # The news layer's upkeep writes (ADR-0056 §9, B1): their routes, tools and
    # web modules. Exactly feeds, sources, the upkeep controller and a
    # security's news identity; a route or tool for news archives is caught.
    %{
      phrases: [~w(news feeds), ~w(news sources), ~w(news upkeep), ~w(news identity)],
      kinds: [:route, :tool, :module],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "registering a feed, rating a source and naming a security's news identity, the " <>
          "upkeep ADR-0056 §9 and B1 open with the fetcher; what the feeds bring is capped " <>
          "and kept 90 days (§12), not the raw news archive the non-goal names"
    },
    # --- Sprint 27 N8 end ---
    # --- Sprint 27 N7 begin ---
    # The news layer's reads (ADR-0056 §9, §11): their routes, tools and web
    # module. Exactly a scope's stories, a story's items, the health and the
    # digest; a route or tool for news archives is still caught.
    %{
      phrases: [
        ~w(news stories),
        ~w(news items),
        ~w(news health),
        ~w(news digest),
        ~w(news read),
        ~w(news list),
        ~w(news get)
      ],
      kinds: [:route, :tool, :module],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "reading the stories, items and health the news layer of ADR-0056 §9 and §11 keeps: " <>
          "compact rows, one excerpt of at most 600 characters per story or item read, " <>
          "items kept 90 days (§12), not the raw news archive the non-goal names"
    },
    # --- Sprint 27 N7 end ---
    # --- S28 N1 begin ---
    # The labels of ADR-0056 §7: the table. Exactly news_labels; a news
    # table for articles or archives is still caught.
    %{
      phrases: [~w(news labels)],
      kinds: [:table],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "an outside model's labels on the stories the news layer keeps (ADR-0056 §7): an " <>
          "event type, a materiality, a tone and a confidence per story, no text of the " <>
          "story's own, so not the raw news archive the non-goal names"
    },
    # The labeller's routes, tools and web module (ADR-0056 §7). Exactly the
    # labels' write and the unlabeled stories' read; a route or tool for news
    # archives is still caught.
    %{
      phrases: [~w(news labels), ~w(news label), ~w(news unlabeled)],
      kinds: [:route, :tool, :module],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "the outside labeller's one write and one read of ADR-0056 §7: a label per story " <>
          "(event type, materiality, tone, confidence), closed to every other field, and " <>
          "the stories still without one, each excerpt at most 600 characters kept 90 days " <>
          "(§12), so not the raw news archive the non-goal names"
    },
    # --- S28 N1 end ---
    # --- S28 N3 begin ---
    # The digest's consumer cursor (ADR-0056 §9): the table of the readers'
    # confirmed positions. Exactly news_digest_consumers; a news table for
    # articles or archives is still caught.
    %{
      phrases: [~w(news digest consumers)],
      kinds: [:table],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "each named reader's confirmed position in the digest of ADR-0056 §9 (a name and " <>
          "an instant, no text of any story), so not the raw news archive the non-goal names"
    },
    # --- S28 N3 end ---
    # --- S28 N4 begin ---
    # news.assign (ADR-0056 §9): the tool. Exactly an item's assignment by
    # hand; its route, under news/items, is the N7 entry's phrase.
    %{
      phrases: [~w(news assign)],
      kinds: [:tool],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "filing one stored item under a security by hand, or back under the matcher's " <>
          "answer (ADR-0056 §9): it moves an item between stories and keeps no text, so " <>
          "not the raw news archive the non-goal names"
    },
    # --- S28 N4 end ---
    # --- S28 N7 begin ---
    # The operator's view of the news reads (ADR-0056 §10): the page's
    # route and its LiveView. Exactly `GET /news` and `NewsLive`; a news
    # route under another verb, or a module for news archives, is still
    # caught.
    %{
      phrases: [~w(get news), ~w(news live)],
      kinds: [:route, :module],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "the page that shows the operator what the news reads answer the agent (ADR-0056 " <>
          "§10): the health, the queue with its one assign write, the digest, the feeds and " <>
          "the rated sources, nothing kept beyond the reads' 90 days (§12), so not the raw " <>
          "news archive the non-goal names"
    },
    # N7's coverage (AGENTS.md "Coverage runs both ways"): the read that
    # lists to the agent the feeds and sources the page shows. Exactly
    # `news registry`, its route and its tool.
    %{
      phrases: [~w(news registry)],
      kinds: [:route, :tool],
      class: :permanent,
      adr: "ADR-0056",
      reason:
        "listing the registered feeds and the rated sources the news page shows (ADR-0056 " <>
          "§10): links, classes, bindings and tiers, no text of any story, so not the raw " <>
          "news archive the non-goal names"
    },
    # --- S28 N7 end ---
    # --- S33 L1 begin ---
    # #1490 (N-02): the read-only check of the ledger's cash_transfer kind
    # stored between two currencies: its route, its tool and its domain
    # module. Exactly `cross currency transfer(s)`; a route, tool or module
    # for money transfers is still caught.
    %{
      phrases: [~w(cross currency transfer), ~w(cross currency transfers)],
      kinds: [:route, :tool, :module],
      class: :permanent,
      reason:
        "the ledger's cash_transfer kind, a recorded booking between two of the " <>
          "operator's own cash accounts, read-only: the check lists the stored ones whose " <>
          "accounts hold two currencies and moves no money, so not the automated payment " <>
          "the non-goal names"
    },
    # --- S33 L1 end ---
    # The read of what was bought and sold in each calendar month (ADR-0063 §2):
    # its routes, its tool, its modules and its widget's module. Exactly `trading activity`;
    # any other name with `trading` is still caught.
    %{
      phrases: [~w(trading activity)],
      kinds: [:route, :module, :tool],
      class: :permanent,
      adr: "ADR-0063",
      reason:
        "a read-only sum of the buys and sells the operator has booked, per calendar month " <>
          "(ADR-0063 §2): it places, proposes and sizes no trade, so not the automated " <>
          "trading the non-goal names"
    },
    %{
      phrases: [~w(sync now)],
      kinds: [:event],
      class: :gated,
      adr: "ADR-0005",
      reason: "the securities page's button that runs the quote sync (QuoteSync.sync_all/0)"
    }
  ]

  test "no live name is one of a non-goal or an unopened gate, and each excuse is justified and needed" do
    names = live_names()

    for kind <- [:route, :tool, :event, :table, :module] do
      assert Enum.count(names, &match?({^kind, _}, &1)) > 5,
             "the #{kind} scan found too few names to be meaningful"
    end

    offenders = Enum.flat_map(names, &violations/1)

    assert offenders == [],
           "Names for a non-goal or a gated capability without its ADR (NFR-9 B4):\n" <>
             Enum.map_join(offenders, "\n", fn {{kind, name}, %{entry: entry} = hit} ->
               "#{kind} #{name}: '#{Enum.join(hit.words, " ")}' (#{entry.class}, #{entry.gate})"
             end)

    for excuse <- @excuses do
      assert is_binary(excuse[:reason]) and String.length(excuse.reason) > 20,
             "an excuse without a written reason: #{inspect(excuse)}"

      if excuse.class == :gated do
        assert accepted_adr?(excuse[:adr]),
               "a gated-class excuse must name an accepted ADR: #{inspect(excuse)}"
      end
    end

    stale =
      for excuse <- @excuses,
          phrase <- excuse.phrases,
          not Enum.any?(names, &excuses_a_term?(excuse, phrase, &1)),
          do: inspect(phrase)

    assert stale == [], "Excuses no current name needs:\n" <> Enum.join(stale, "\n")
  end

  test "every event a page answers is spelled out, and every tool's name is read" do
    unread =
      for path <- web_sources(),
          line <- LiveSource.event_names(LibSource.read!(path)).unread,
          do: "#{path}:#{line}"

    assert unread == [],
           "A clause acts on an event it does not name — match the names, or compare them in " <>
             "its guard (NFR-9 B4):\n" <> Enum.join(unread, "\n")

    tools = File.read!("mcp-server/src/tools.ts")
    calls = Regex.scan(~r/(?<!function )\btool\(/, tools)

    assert length(tool_names(tools)) == length(calls),
           "tools.ts declares a tool whose name is no portfolixir. literal"
  end

  # Synthetic names the matcher must catch: every kind of name, acronyms
  # spelled as Elixir spells them, Ecto's plural table names, and at least one
  # for every gate of the vocabulary.
  @caught_samples [
    {:route, "POST /api/v1/orders"},
    {:route, "GET /api/v1/portfolios/:portfolio_id/backtest"},
    {:route, "GET /api/v1/recommendations"},
    {:tool, "portfolixir.broker.sync"},
    {:tool, "portfolixir.quotes.sync_broker"},
    {:tool, "portfolixir.accounts.sync_now"},
    {:event, "place_order"},
    {:event, "execute_rebalance"},
    {:event, "place_trade"},
    {:event, "submit_trade"},
    {:event, "buy_now"},
    {:route, "POST /api/v1/portfolios/:portfolio_id/trades/execute"},
    {:route, "POST /api/v1/trading"},
    {:module, "Portfolixir.Portfolios.TradingActivity.AutoTrading"},
    {:table, "news_articles"},
    {:table, "news_archives"},
    {:module, "Portfolixir.Knowledge.NewsArchive"},
    {:module, "Portfolixir.News.Archive"},
    {:module, "Portfolixir.News.ArticleStore"},
    {:module, "Portfolixir.News.RawStories"},
    {:route, "GET /news/archive"},
    {:tool, "portfolixir.news.list_articles"},
    {:table, "money_transfers"},
    {:table, "simulations"},
    {:table, "scrapers"},
    {:table, "advisors"},
    {:table, "advisories"},
    {:table, "notifiers"},
    {:table, "counterfactuals"},
    {:table, "chatbots"},
    {:table, "broker_connections"},
    {:module, "Portfolixir.Llm.ChatCompletion"},
    {:module, "Portfolixir.LLMClient"},
    {:module, "Portfolixir.AI.OpenAIClient"},
    {:module, "Portfolixir.AI.Client"},
    {:module, "Portfolixir.Anthropic.Client"},
    {:module, "Portfolixir.Knowledge.ClaudeSummary"},
    {:module, "Portfolixir.Portfolios.Backtester"},
    {:module, "Portfolixir.Alerts.SMSNotifier"},
    {:module, "Portfolixir.Imports.OCRPipeline"},
    {:module, "Portfolixir.Notifications.WebhookDelivery"},
    {:module, "Portfolixir.Acquisition.Scraper"},
    {:module, "Portfolixir.Catalog.NewsArchive"},
    {:module, "PortfolixirWeb.NewsArchiveLive"},
    {:table, "portfolixir_news"},
    {:module, "PortfolixirWeb.Api.V1.PaymentController"},
    {:route, "POST /api/v1/imports/xml"},
    {:tool, "portfolixir.imports.parse_xml"},
    {:module, "Portfolixir.Imports.PortfolioPerformance.XmlParser"},
    {:module, "Portfolixir.Imports.PortfolioPerformance.XMLParser"},
    {:module, "Portfolixir.Imports.PPXMLImport"}
  ]

  # Excused phrases, and the innocent neighbours of the vocabulary's words.
  @passed_samples [
    {:tool, "portfolixir.allowance_orders.list"},
    {:route, "DELETE /api/v1/tax/allowance_orders/:id"},
    {:tool, "portfolixir.quotes.sync"},
    {:route, "POST /api/v1/exchange_rates/sync"},
    {:module, "Portfolixir.Catalog.QuoteSync.Yahoo"},
    {:event, "sync_now"},
    {:module, "Portfolixir.Ledger.TradeMatcher"},
    {:route, "GET /api/v1/securities/:security_id/trades"},
    {:route, "GET /api/v1/views/:view_id/trading_activity"},
    {:module, "Portfolixir.Portfolios.TradingActivity"},
    {:event, "record_trade"},
    {:event, "close_buy_dialog"},
    {:route, "GET /api/v1/portfolios/:portfolio_id/allocation"},
    {:table, "security_notes"},
    {:module, "PortfolixirWeb.Api.V1.PolicyJSON"},
    {:module, "PortfolixirWeb.SessionHTML"},
    {:module, "Portfolixir.Portfolios.Performance.IRR"},
    {:module, "Portfolixir.News.Parser"},
    {:table, "status_checks"},
    {:table, "news_items"},
    {:module, "Portfolixir.News.FeedDay"},
    {:table, "news_item_tombstones"},
    {:table, "news_feed_drops"},
    {:route, "GET /news"},
    {:module, "PortfolixirWeb.NewsLive"},
    {:route, "GET /api/v1/news/registry"},
    {:tool, "portfolixir.news.registry"},
    {:module, "Portfolixir.Fx.RateSync.Ecb"},
    {:tool, "portfolixir.imports.preview"}
  ]

  describe "the matcher (self-test: a clean tree cannot pass vacuously)" do
    test "a name of a forbidden feature is caught, an excused or innocent one passes" do
      missed = for name <- @caught_samples, violations(name) == [], do: name
      assert missed == [], "not caught: #{inspect(missed)}"

      caught = for name <- @passed_samples, violations(name) != [], do: name
      assert caught == [], "caught: #{inspect(caught)}"
    end

    test "every gate of the vocabulary catches a sample, and the gate lines match it" do
      vocabulary_gates = @vocabulary |> Enum.flat_map(&ScopeVocabulary.gates/1) |> MapSet.new()

      caught_gates =
        for name <- @caught_samples,
            {_name, hit} <- violations(name),
            gate <- ScopeVocabulary.gates(hit.entry),
            into: MapSet.new(),
            do: gate

      assert MapSet.subset?(vocabulary_gates, caught_gates),
             "gates with no caught sample: " <>
               inspect(MapSet.difference(vocabulary_gates, caught_gates) |> Enum.sort())

      declared =
        ~r/^\s*#\s*gate:([a-z0-9_.]+)\s*$/m
        |> Regex.scan(File.read!(__ENV__.file))
        |> MapSet.new(fn [_, id] -> id end)

      assert declared == vocabulary_gates,
             "the gate: lines and the vocabulary's gates differ (NFR-9 B7): declared " <>
               inspect(Enum.sort(declared)) <>
               ", vocabulary " <> inspect(Enum.sort(vocabulary_gates))
    end

    test "an event's name is read from its clause, a guard or a hook" do
      source = """
      defmodule PortfolixirWeb.SyntheticLive do
        @orders ~w(place_order cancel_order)

        def mount(_params, _session, socket) do
          {:ok,
           socket
           |> attach_hook(:trades, :handle_event, fn
             "place_trade", _params, socket -> {:halt, socket}
             event, _params, socket when event in ["sell_now"] -> {:halt, sell(event, socket)}
             _event, _params, socket -> {:cont, socket}
           end)
           |> attach_hook(:pay, :handle_event, &pay/3)}
        end

        def handle_event("bank_sync", _params, socket), do: {:noreply, socket}

        def handle_event("wire" = event, params, socket) when is_map(params),
          do: {:noreply, act(event, socket)}

        def handle_event(event, _params, socket) when event in @orders,
          do: {:noreply, act(event, socket)}

        def handle_event(event, params, socket)
            when is_map(params) and (event == "buy_now" or "pay_now" == event),
            do: {:noreply, act(event, socket)}

        def handle_event(event, _params, socket) when is_binary(event), do: {:noreply, socket}
        def handle_event(_event, _params, socket), do: {:noreply, socket}

        def handle_info(:tick, socket), do: {:noreply, socket}

        defp pay("send_payment", _params, socket), do: {:halt, socket}
        defp pay(_event, _params, socket), do: {:cont, socket}
      end
      """

      assert %{names: names, unread: []} = LiveSource.event_names(source)

      assert Enum.sort(names) ==
               ~w(bank_sync buy_now cancel_order pay_now place_order place_trade sell_now
                  send_payment wire)
    end

    test "a clause that acts on an event it does not name is reported by its line" do
      for clause <- [
            "def handle_event(event, params, socket), do: Orders.handle(event, params, socket)",
            "def handle_event(event, _, socket) when is_binary(event), do: act(event, socket)",
            "def handle_event(event, _, socket) when event in @unknown, do: act(event, socket)",
            "def handle_event(event, _, s) when event == \"a\" or s.any, do: act(event, s)",
            "def handle_event(\"place_\" <> what, _params, socket), do: act(what, socket)",
            "defdelegate handle_event(event, params, socket), to: Orders, as: :act",
            "def mount(_, _, s), do: attach_hook(s, :x, :handle_event, &Orders.act/3)"
          ] do
        source = "defmodule PortfolixirWeb.SyntheticLive do\n  #{clause}\nend\n"
        assert LiveSource.event_names(source) == %{names: [], unread: [2]}, clause
      end
    end
  end

  # --- matcher -------------------------------------------------------------

  # `[{name, hit}]` for every match of the vocabulary with a word that no
  # excuse masks.
  defp violations({kind, name} = named) do
    tokens = ScopeVocabulary.tokens(name)

    masked =
      for excuse <- @excuses,
          applies?(excuse, kind),
          phrase <- excuse.phrases,
          at <- occurrences(tokens, phrase),
          position <- span(at, phrase),
          do: position

    for hit <- ScopeVocabulary.hits(name, @vocabulary), hit.at -- masked != [], do: {named, hit}
  end

  # The excuse's phrase occurs in the name and covers a match there — the
  # excuse is still needed.
  defp excuses_a_term?(excuse, phrase, {kind, name}) do
    applies?(excuse, kind) and
      Enum.any?(occurrences(ScopeVocabulary.tokens(name), phrase), fn at ->
        covered = span(at, phrase)
        name |> ScopeVocabulary.hits(@vocabulary) |> Enum.any?(&(&1.at -- covered == []))
      end)
  end

  defp applies?(%{kinds: :all}, _kind), do: true
  defp applies?(%{kinds: kinds}, kind), do: kind in kinds

  defp occurrences(tokens, phrase) do
    size = length(phrase)
    last = length(tokens) - size

    if last < 0, do: [], else: Enum.filter(0..last, &(Enum.slice(tokens, &1, size) == phrase))
  end

  defp span(at, phrase), do: Enum.to_list(at..(at + length(phrase) - 1))

  # --- sources -------------------------------------------------------------

  defp live_names do
    routes = for r <- PortfolixirWeb.Router.__routes__(), do: {:route, "#{r.verb} #{r.path}"}

    tools = for name <- tool_names(File.read!("mcp-server/src/tools.ts")), do: {:tool, name}

    events =
      for path <- web_sources(),
          name <- LiveSource.event_names(LibSource.read!(path)).names,
          uniq: true,
          do: {:event, name}

    %{rows: rows} =
      Repo.query!(
        "SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema()"
      )

    tables = for [table] <- rows, do: {:table, table}

    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    routes ++ tools ++ events ++ tables ++ Enum.map(modules, &{:module, inspect(&1)})
  end

  defp web_sources, do: Path.wildcard("lib/portfolixir_web/**/*.ex")

  defp tool_names(source) do
    ~r/\btool\(\s*"(portfolixir\.[a-z0-9_.]+)"/
    |> Regex.scan(source)
    |> Enum.map(fn [_, name] -> name end)
  end

  defp accepted_adr?("ADR-" <> number) do
    case Path.wildcard("docs/decisions/#{number}-*.md") do
      [path] -> File.read!(path) =~ ~r/^- \*\*Status:\*\* Accepted/m
      _ -> false
    end
  end

  defp accepted_adr?(_adr), do: false
end
