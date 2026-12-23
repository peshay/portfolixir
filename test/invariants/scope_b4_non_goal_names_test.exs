defmodule Portfolixir.Invariants.ScopeB4NonGoalNamesTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.LibSource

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
  # - Every router route, every tool in mcp-server/src/tools.ts, every literal
  #   `handle_event/3` name under lib/portfolixir_web, every table of the
  #   database schema and every application module is checked.
  # - Legitimate words are excused by phrase, never by dropping the word: an
  #   allowance order is a tax record (ADR-0031), quote and FX sync are inside
  #   the line B3.3 draws (ADR-0005, ADR-0007). A permanent-class excuse carries
  #   a reason; a gated-class excuse names an accepted ADR.
  # - The ledger's transfer kinds and ADR-0023's display-only rebalancing hints
  #   are values and payload fields, not names of a surface, so nothing is
  #   excused for them today; a surface named for one takes an entry with
  #   ADR-0023 or the ledger's reason.
  # - The matcher catches synthetic violations of every kind of name, so a
  #   clean tree cannot pass vacuously, and an excuse still excuses a real name.

  # `{class, gate, words}` or `{class, gate, phrases}`: a name violates when a
  # word, or a phrase's tokens in order, appears among its tokens — the last
  # word also in its plural, since Ecto names a table in the plural
  # (`simulations`, `advisories`). Words with
  # an innocent ledger meaning on their own (`trade` for a recorded buy, `feed`
  # for a quote source) are listed only inside phrases.
  @vocabulary [
    # Permanent non-goals: identity, not backlog.
    {:permanent, "nongoal.order_placing_connection",
     [~w(broker connection), ~w(broker api), ~w(order routing)]},
    {:permanent, "nongoal.order_creation", ~w(order orders rebalance rebalancing rebalancer)},
    {:permanent, "nongoal.automated_trading_or_payment",
     ~w(trading autotrade autotrading pay payment payments transfer transfers remittance wire)},
    {:permanent, "nongoal.automated_trading_or_payment",
     [~w(trade execution), ~w(execute trade), ~w(execute trades), ~w(auto trade)]},
    {:permanent, "nongoal.automated_trading_or_payment", [~w(send money), ~w(move money)]},
    {:permanent, "nongoal.advice",
     ~w(advice advisor advisory recommendation recommendations robo)},
    {:permanent, "nongoal.raw_news_archive", ~w(news newsfeed headline headlines)},
    {:permanent, "nongoal.external_llm_calls",
     ~w(llm llms chat chatbot completion completions openai gpt genai)},
    {:permanent, "nongoal.external_llm_calls", [~w(open ai)]},
    # Gated: each opens only with its own ADR.
    {:gated, "gated.level_d_backtesting",
     ~w(backtest backtests backtesting simulator simulation simulate scenario scenarios
        whatif counterfactual replay)},
    {:gated, "gated.level_d_backtesting", [~w(what if)]},
    {:gated, "gated.b3_3_data_acquisition", ~w(scrape scraper scraping crawl crawler rss)},
    {:gated, "gated.b3_7_push_delivery",
     ~w(webhook webhooks push notify notifier notification notifications mailer email smtp
        sms)},
    {:gated, "gated.b3_8_local_model", ~w(ollama llama inference embedding embeddings ocr)},
    {:gated, "gated.phase3_readonly_sync",
     ~w(sync broker brokers brokerage bank banks banking fints hbci psd2 openbanking wallet
        wallets xpub)}
  ]

  @terms (for {class, gate, entries} <- @vocabulary, entry <- entries do
            %{tokens: List.wrap(entry), class: class, gate: gate}
          end)

  # An excuse masks a phrase in a name before the terms are matched, so
  # `portfolixir.quotes.sync_broker` still fails on `broker`. `kinds: :all` or a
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
    %{
      phrases: [~w(sync now)],
      kinds: [:event],
      class: :gated,
      adr: "ADR-0005",
      reason: "the securities page's button that runs the quote sync (QuoteSync.sync_all/0)"
    }
  ]

  test "no route, MCP tool, LiveView event, table or module is named for a non-goal or an unopened gate" do
    names = live_names()

    for kind <- [:route, :tool, :event, :table, :module] do
      assert Enum.count(names, &match?({^kind, _}, &1)) > 5,
             "the #{kind} scan found too few names to be meaningful"
    end

    offenders = Enum.flat_map(names, &violations/1)

    assert offenders == [],
           "Names for a non-goal or a gated capability without its ADR (NFR-9 B4):\n" <>
             Enum.map_join(offenders, "\n", fn {{kind, name}, term} ->
               "#{kind} #{name}: '#{Enum.join(term.tokens, " ")}' (#{term.class}, #{term.gate})"
             end)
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
    {:table, "news_articles"},
    {:table, "news_archives"},
    {:module, "Portfolixir.Knowledge.NewsArchive"},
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
    {:module, "Portfolixir.Alerts.SMSNotifier"},
    {:module, "Portfolixir.Imports.OCRPipeline"},
    {:module, "Portfolixir.Notifications.WebhookDelivery"},
    {:module, "Portfolixir.Acquisition.Scraper"},
    {:module, "Portfolixir.Catalog.NewsArchive"},
    {:module, "PortfolixirWeb.NewsArchiveLive"},
    {:table, "portfolixir_news"},
    {:module, "PortfolixirWeb.Api.V1.PaymentController"}
  ]

  describe "the matcher (self-test: a clean tree cannot pass vacuously)" do
    test "synthetic names of every kind are caught" do
      for name <- @caught_samples do
        assert violations(name) != [], "#{inspect(name)} should be caught"
      end
    end

    test "every gate of the vocabulary catches a sample, and the gate lines match it" do
      vocabulary_gates = @vocabulary |> Enum.map(&elem(&1, 1)) |> MapSet.new()

      caught_gates =
        for name <- @caught_samples, {_name, term} <- violations(name), into: MapSet.new() do
          term.gate
        end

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

    test "excused phrases and innocent neighbours are not caught" do
      for name <- [
            {:tool, "portfolixir.allowance_orders.list"},
            {:route, "DELETE /api/v1/tax/allowance_orders/:id"},
            {:tool, "portfolixir.quotes.sync"},
            {:route, "POST /api/v1/exchange_rates/sync"},
            {:module, "Portfolixir.Catalog.QuoteSync.Yahoo"},
            {:event, "sync_now"},
            {:module, "Portfolixir.Ledger.TradeMatcher"},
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
            # --- S28 N7 begin ---
            {:route, "GET /news"},
            {:module, "PortfolixirWeb.NewsLive"},
            {:route, "GET /api/v1/news/registry"},
            {:tool, "portfolixir.news.registry"}
            # --- S28 N7 end ---
          ] do
        assert violations(name) == [], "#{inspect(name)} should not be caught"
      end
    end

    test "literal handle_event names are extracted, guarded clauses included" do
      source = """
      defmodule PortfolixirWeb.SyntheticLive do
        def handle_event("place_order", _params, socket), do: {:noreply, socket}

        def handle_event("bank_sync", params, socket) when is_map(params),
          do: {:noreply, socket}

        def handle_info(:tick, socket), do: {:noreply, socket}
      end
      """

      assert event_names(source) == ["place_order", "bank_sync"]
    end
  end

  test "every excuse is justified by its class and still excuses a real name" do
    names = live_names()

    for excuse <- @excuses do
      assert is_binary(excuse[:reason]) and String.length(excuse.reason) > 20

      if excuse.class == :gated do
        assert accepted_adr?(excuse[:adr]),
               "a gated-class excuse must name an accepted ADR: #{inspect(excuse)}"
      end

      for phrase <- excuse.phrases do
        assert Enum.any?(names, &excuses_a_term?(excuse, phrase, &1)),
               "stale excuse #{inspect(phrase)}: no current name needs it"
      end
    end
  end

  # --- matcher -------------------------------------------------------------

  # `[{name, term}]` for every term occurring in the name's unmasked tokens.
  defp violations({kind, name} = named) do
    tokens = tokens(name)

    masked =
      for excuse <- @excuses,
          applies?(excuse, kind),
          phrase <- excuse.phrases,
          at <- occurrences(tokens, phrase),
          position <- span(at, phrase),
          into: MapSet.new(),
          do: position

    for term <- @terms,
        at <- term_occurrences(tokens, term.tokens),
        not Enum.any?(span(at, term.tokens), &MapSet.member?(masked, &1)),
        uniq: true,
        do: {named, term}
  end

  # Where a term occurs: its words in order, the last one also plural.
  defp term_occurrences(tokens, words) do
    size = length(words)
    last = length(tokens) - size
    {leading, [final]} = Enum.split(words, -1)

    if last < 0,
      do: [],
      else:
        Enum.filter(0..last, fn at ->
          {head, [token]} = tokens |> Enum.slice(at, size) |> Enum.split(-1)
          head == leading and token in plural_forms(final)
        end)
  end

  defp plural_forms(word) do
    ies = if String.ends_with?(word, "y"), do: [String.slice(word, 0..-2//1) <> "ies"], else: []
    [word, word <> "s", word <> "es" | ies]
  end

  # The excuse's phrase occurs in the name and covers a term there — the
  # excuse is still needed.
  defp excuses_a_term?(excuse, phrase, {kind, name}) do
    tokens = tokens(name)

    applies?(excuse, kind) and
      Enum.any?(occurrences(tokens, phrase), fn at ->
        covered = span(at, phrase)

        Enum.any?(@terms, fn term ->
          tokens
          |> term_occurrences(term.tokens)
          |> Enum.any?(&(span(&1, term.tokens) -- covered == []))
        end)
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

  # `Portfolixir.Catalog.QuoteSync`, `portfolixir.quotes.sync_broker` and
  # `POST /api/v1/exchange_rates/sync` all split into lowercase word tokens; an
  # acronym fused to the next word splits off it (`LLMClient` reads as
  # ["llm", "client"]), as Elixir spells acronyms.
  defp tokens(name) do
    name
    |> to_string()
    |> String.replace(~r/([A-Z]+)([A-Z][a-z])/, "\\1_\\2")
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/, trim: true)
  end

  # --- sources -------------------------------------------------------------

  defp live_names do
    routes = for r <- PortfolixirWeb.Router.__routes__(), do: {:route, "#{r.verb} #{r.path}"}

    tools =
      ~r/tool\(\s*"(portfolixir\.[a-z0-9_.]+)"/
      |> Regex.scan(File.read!("mcp-server/src/tools.ts"))
      |> Enum.map(fn [_, name] -> {:tool, name} end)

    events =
      "lib/portfolixir_web/**/*.ex"
      |> Path.wildcard()
      |> Enum.flat_map(&event_names(LibSource.read!(&1)))
      |> Enum.uniq()
      |> Enum.map(&{:event, &1})

    %{rows: rows} =
      Repo.query!(
        "SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema()"
      )

    tables = for [table] <- rows, do: {:table, table}

    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    routes ++ tools ++ events ++ tables ++ Enum.map(modules, &{:module, inspect(&1)})
  end

  defp event_names(source) do
    {_ast, names} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk([], fn
        {:def, _, [{:when, _, [{:handle_event, _, [name | _]} | _]} | _]} = node, acc
        when is_binary(name) ->
          {node, acc ++ [name]}

        {:def, _, [{:handle_event, _, [name | _]} | _]} = node, acc when is_binary(name) ->
          {node, acc ++ [name]}

        node, acc ->
          {node, acc}
      end)

    names
  end

  defp accepted_adr?("ADR-" <> number) do
    case Path.wildcard("docs/decisions/#{number}-*.md") do
      [path] -> File.read!(path) =~ ~r/^- \*\*Status:\*\* Accepted/m
      _ -> false
    end
  end

  defp accepted_adr?(_adr), do: false
end
