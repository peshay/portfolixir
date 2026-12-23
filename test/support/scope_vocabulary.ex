defmodule Portfolixir.ScopeVocabulary do
  @moduledoc """
  The words that name a permanent non-goal or a gated capability (AGENTS.md,
  "Hard Rules"), one list for the gate on dependencies
  (`scope_b3_dependency_classes_test.exs`) and the gate on routes, tools,
  events, tables and modules (`scope_b4_non_goal_names_test.exs`).

  An entry names the gate it backs, whether that is a permanent non-goal or
  opens with an ADR, and how its words match a name's tokens:

    * `words`: a whole token, in its plural too, since Ecto names a table in
      the plural (`order` finds `order-book` and `orders`, not `ordered-map`);
    * `exact`: a whole token and no plural of it (`atom` is a feed format, an
      object's atoms are none);
    * `stems`: distinctive enough to match inside a token (`openai` in
      `openaiclient`);
    * `phrases`: words in this order, the last one in its plural too;
    * `together`: a word of the first list and one of the second anywhere in
      the name, for words that are innocent alone (`trade` for a recorded buy);
    * `only_names`: words a package's name uses for something innocent (`sync`
      says there that a call blocks).

  The words are generic. A provider that one operator uses is never named, since
  naming it would disclose it: a package's name need not say what it does, so a
  new dependency is listed by hand whatever this vocabulary says of it.
  """

  @type entry :: %{
          required(:class) => :permanent | :gated,
          required(:gate) => String.t(),
          required(:category) => String.t(),
          optional(atom()) => list() | {list(), list()}
        }

  @typedoc "An entry found in a name: the words that matched and their tokens."
  @type hit :: %{entry: entry(), words: [String.t()], at: [non_neg_integer()]}

  @entries [
    # Permanent non-goals: identity, not backlog.
    %{
      class: :permanent,
      gate: "nongoal.order_placing_connection",
      category: "broker connection",
      phrases: ["broker connection", "broker api", "order routing"]
    },
    %{
      class: :permanent,
      gate: "nongoal.order_creation",
      category: "order routing and trading",
      words: ~w(order trader rebalance rebalancing rebalancer ccxt quickfix fixprotocol),
      stems: ~w(orderbook),
      together: {~w(trade buy sell), ~w(place submit send route transmit now)}
    },
    %{
      class: :permanent,
      gate: "nongoal.automated_trading_or_payment",
      category: "automated trading and payment",
      words: ~w(trading pay payment remittance sepa),
      stems: ~w(autotrad tradingbot stripe braintree),
      phrases: ["send money", "move money"],
      together: {~w(trade buy sell), ~w(execute execution executor auto automatic automated bot)},
      only_names: ~w(transfer wire)
    },
    %{
      class: :permanent,
      gate: "nongoal.advice",
      category: "advice",
      words: ~w(advice advisor adviser advisory recommendation recommender robo)
    },
    %{
      class: :permanent,
      gate: "nongoal.raw_news_archive",
      category: "raw news archive",
      words: ~w(news newsfeed headline),
      stems: ~w(newsapi),
      together: {~w(news newsfeed headline), ~w(archive archiver article fulltext raw)}
    },
    %{
      class: :permanent,
      gate: "nongoal.external_llm_calls",
      category: "LLM client",
      words: ~w(ai llm chat chatbot gpt genai claude gemini copilot instructor),
      stems: ~w(openai anthropi langchain llamaindex cohere mistral tiktoken),
      phrases: ["open ai"],
      only_names: ~w(completion)
    },
    # Gated: each opens only with its own ADR.
    %{
      class: :gated,
      gate: "gated.level_d_backtesting",
      category: "rule backtesting",
      words: ~w(backtest backtesting backtester simulator simulation simulate scenario whatif
                counterfactual),
      phrases: ["what if"],
      only_names: ~w(replay)
    },
    %{
      class: :gated,
      gate: "gated.b3_3_data_acquisition",
      category: "scraping and feed reading",
      words: ~w(scrape crawl crawly rss feedparser),
      exact: ~w(atom),
      stems: ~w(scraper scraping crawler puppeteer cheerio),
      phrases: ["feeder ex"]
    },
    %{
      class: :gated,
      gate: "gated.b3_7_push_delivery",
      category: "push delivery",
      # Mail, webhooks, web and mobile push, and the chat and SMS channels a
      # self-hosted alert would reach for.
      words: ~w(push notify notifier notification mail mailer email smtp sms apns fcm firebase
                swoosh bamboo pigeon slack nadia nostrum),
      stems: ~w(webhook webpush nodemailer telegram telegex twilio discord pushover ntfy gotify),
      phrases: ["ex gram"]
    },
    %{
      class: :gated,
      gate: "gated.b3_8_local_model",
      category: "local model",
      words: ~w(inference embedding ocr nx exla emlx axon ortex torch torchx transformers),
      stems: ~w(bumblebee onnx tensorflow tfjs ollama llama tesseract)
    },
    %{
      class: :gated,
      gate: "gated.phase3_readonly_sync",
      # A banking or broker package is where an order-placing connection would
      # arrive too; it is caught until an ADR admits it as read-only.
      also_backs: ["nongoal.order_placing_connection"],
      category: "banking and broker access",
      words: ~w(bank banking broker brokerage wallet ofx xpub bip32 bip39),
      stems: ~w(fints hbci ebics openbanking psd2 xs2a),
      only_names: ~w(sync)
    },
    %{
      class: :gated,
      gate: "gated.document_intake",
      category: "XML intake",
      # Inside a token too: `PPXMLImport` reads as `ppxml`, two acronyms no
      # tokenizer can part.
      stems: ~w(xml)
    }
  ]

  @doc "The vocabulary for the names of a surface or for those of packages."
  @spec entries(:name | :package) :: [entry()]
  def entries(:package), do: @entries

  def entries(:name) do
    for entry <- @entries do
      Map.put(entry, :words, Map.get(entry, :words, []) ++ Map.get(entry, :only_names, []))
    end
  end

  @doc "The gates an entry backs."
  @spec gates(entry()) :: [String.t()]
  def gates(entry), do: [entry.gate | Map.get(entry, :also_backs, [])]

  @doc "Every match of `entries` in `name`, with the positions of its tokens."
  @spec hits(String.t(), [entry()]) :: [hit()]
  def hits(name, entries) do
    tokens = name |> tokens() |> Enum.with_index()

    for entry <- entries,
        found <- [
          alone(tokens, entry),
          phrases(tokens, Map.get(entry, :phrases, [])),
          together(tokens, Map.get(entry, :together, {[], []}))
        ],
        {words, at} <- found,
        uniq: true,
        do: %{entry: entry, words: words, at: at}
  end

  defp alone(tokens, entry) do
    words = Map.get(entry, :words, [])
    exact = Map.get(entry, :exact, [])
    stems = Map.get(entry, :stems, [])

    for {token, at} <- tokens,
        word <-
          Enum.filter(words, &form_of?(token, &1)) ++
            Enum.filter(exact, &(&1 == token)) ++ Enum.filter(stems, &(token =~ &1)),
        do: {[word], [at]}
  end

  defp phrases(tokens, phrases) do
    for phrase <- phrases,
        words = String.split(phrase),
        window <- Enum.chunk_every(tokens, length(words), 1, :discard),
        {leading, [{last, _at}]} = Enum.split(window, -1),
        Enum.map(leading, &elem(&1, 0)) == Enum.drop(words, -1),
        form_of?(last, List.last(words)),
        do: {words, Enum.map(window, &elem(&1, 1))}
  end

  defp together(tokens, {firsts, seconds}) do
    for {first, at} <- tokens,
        word <- Enum.filter(firsts, &form_of?(first, &1)),
        {second, beside} <- tokens,
        other <- Enum.filter(seconds, &form_of?(second, &1)),
        do: {[word, other], [at, beside]}
  end

  defp form_of?(token, word) do
    token in [word, word <> "s", word <> "es"] or
      (String.ends_with?(word, "y") and token == String.slice(word, 0..-2//1) <> "ies")
  end

  @doc """
  The lowercase words of a name. `Portfolixir.Catalog.QuoteSync`,
  `portfolixir.quotes.sync_broker` and `POST /api/v1/exchange_rates/sync` all
  split; an acronym fused to the next word splits off it (`LLMClient` reads as
  `["llm", "client"]`), as Elixir spells acronyms.
  """
  @spec tokens(String.t()) :: [String.t()]
  def tokens(name) do
    name
    |> String.replace(~r/([A-Z]+)([A-Z][a-z])/, "\\1_\\2")
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/, trim: true)
  end
end
