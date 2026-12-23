defmodule Portfolixir.Invariants.ScopeB3DependencyClassesTest do
  use ExUnit.Case, async: true

  # NFR-9 backstop B3 (Sprint 16 Lane N, #885). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:nongoal.order_creation
  #   gate:nongoal.automated_trading_or_payment
  #   gate:nongoal.raw_news_archive
  #   gate:nongoal.external_llm_calls
  #   gate:gated.b3_3_data_acquisition
  #   gate:gated.b3_7_push_delivery
  #   gate:gated.b3_8_local_model
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator who never reads the code,
  # I want a meta-test that fails when the Hex tree or the MCP companion's npm
  # tree — direct AND transitive — gains a package of a non-goal or gated
  # class (order routing and trading, payment, an LLM client, a news feed, a
  # scraper, a push channel, a local model, a banking protocol),
  # so that a capability the scope line forbids cannot arrive as a dependency
  # before anyone has written the code that uses it.
  #
  # Acceptance criteria:
  # - Every dependency mix.exs declares is listed with what it is taken for,
  #   comes from Hex under its own name, and no entry is stale; every package
  #   in mix.lock is one of them or required by one of them.
  # - Every package in mix.lock and in mcp-server/package-lock.json is checked,
  #   which covers transitive dependencies, not only the manifests.
  # - A package matching a permanent non-goal class fails unless an allowlist
  #   entry states a reason; one matching a gated class fails unless its entry
  #   names an accepted ADR.
  # - The denylist names protocols and categories generically and never a
  #   provider any one operator uses — naming one would disclose it.
  # - The matcher catches synthetic violations in both lock formats, so a
  #   clean tree cannot pass vacuously.
  # - An allowlist entry still names a locked package (stale entries fail).
  #
  # The list of direct dependencies is the stronger half: a package's name need
  # not say what it does, so a new one is read by a person whatever it is
  # called. The vocabulary covers what those packages bring with them. The MCP
  # companion's direct dependencies are listed the same way in
  # mcp_dependency_allowlist_test.exs (ADR-0002).
  #
  # Outside B3 (#926, the Sprint 20 plan's D-4): the Python manifests the
  # repository carries for its agent and CI tooling — the PEP 723
  # `dependencies` blocks of the vendored BMAD skills' scripts under
  # `.claude/skills/` (and `.claude/skills/bmad-story-automator/pyproject.toml`,
  # which declares a build backend and no runtime dependency), of the BMAD
  # runtime's scripts under `_bmad/` and of the repository's own agent
  # skills under `skills/`, and CI's hash-pinned
  # requirements under `.github/pre-commit/`. They are deliberately not read:
  # none reaches the release image (Dockerfile.release copies mix.exs,
  # mix.lock, config, lib and priv), none locks a transitive tree, and the
  # scope line binds the app ("no external LLM calls from the app"), while
  # the agent tooling is LLM tooling by design, so B3's vocabulary would not
  # apply to it unchanged. A Python dependency the tooling gains is reviewed
  # where its re-pin is, in the maintenance lane's version report; a Python
  # manifest anywhere else fails the last test below until it is named here.

  # Every dependency of mix.exs, `name => what it is taken for`. A new one is
  # read against the scope line first (AGENTS.md, Hard Rules): the entry says
  # which part of the app needs it.
  @direct %{
    "phoenix" => "the web framework: router, controllers and the endpoint (ADR-0001)",
    "phoenix_ecto" => "forms over changesets, and the sandboxed database in page tests",
    "phoenix_html" => "HTML escaping and form fields of the pages",
    "phoenix_live_view" => "the pages (ADR-0001)",
    "bandit" => "the HTTP server under Phoenix (#772)",
    "gettext" => "the interface in English and German",
    "ecto_sql" => "queries, changesets and migrations over the one database",
    "postgrex" => "the driver of that database, PostgreSQL (NFR-5)",
    "decimal" => "every money figure, quantity and rate (ADR-0003)",
    "jason" => "JSON of the API, of the Portfolio Performance export and of stored values",
    "nimble_csv" => "the Portfolio Performance CSV export",
    "saxy" => "the news feed parser's XML reader (ADR-0056), listed again below",
    "req" => "the HTTP client under Portfolixir.Net.Http, the one way out (scope_b2)",
    "telemetry_metrics" => "the request and query timings kept in the instance",
    "telemetry_poller" => "the memory and run-queue readings beside them",
    "excoveralls" => "test coverage; test environment only",
    "stream_data" => "generated test data; test environment only",
    "floki" => "reading HTML in tests; test environment only",
    "lazy_html" => "the DOM of LiveView's page tests; test environment only",
    "credo" => "code style; never in a release",
    "dialyxir" => "type checks; never in a release",
    "sobelow" => "security checks of the source; never in a release",
    "mix_audit" => "the advisory check of mix.lock; never in a release"
  }

  # Each class: the gate it backs (and any it also backs), whether it is a
  # permanent non-goal or a gated capability, and its vocabulary. `words` match a whole name token
  # (`order` matches `order-book`, not `ordered-map`); `stems` are distinctive
  # enough to match inside a token (`openai` in `openai_ex`).
  @classes [
    %{
      class: :permanent,
      gate: "nongoal.order_creation",
      category: "order routing and trading",
      words: ~w(order orders trading trader ccxt quickfix fixprotocol),
      stems: ~w(orderbook autotrad tradingbot)
    },
    %{
      class: :permanent,
      gate: "nongoal.automated_trading_or_payment",
      category: "payment",
      words: ~w(pay payment payments sepa),
      stems: ~w(stripe braintree)
    },
    %{
      class: :permanent,
      gate: "nongoal.external_llm_calls",
      category: "LLM client",
      words: ~w(ai genai gpt llm llms),
      stems: ~w(openai anthropic langchain llamaindex cohere mistralai tiktoken)
    },
    %{
      class: :permanent,
      gate: "nongoal.raw_news_archive",
      category: "news feed",
      words: ~w(news rss atom feedparser),
      stems: ~w(newsapi)
    },
    %{
      class: :gated,
      gate: "gated.b3_3_data_acquisition",
      category: "scraping",
      words: ~w(scrape crawl crawly),
      stems: ~w(scraper scraping crawler puppeteer cheerio)
    },
    %{
      class: :gated,
      gate: "gated.b3_7_push_delivery",
      category: "push delivery",
      # Mail, webhooks, web and mobile push, and the chat and SMS channels a
      # self-hosted alert would reach for — generic channels, not providers
      # anyone banks or trades with.
      words: ~w(push mail mailer smtp apns fcm firebase swoosh bamboo pigeon slack sms nadia),
      stems: ~w(webhook webpush nodemailer telegram telegex twilio discord pushover ntfy gotify)
    },
    %{
      class: :gated,
      gate: "gated.b3_8_local_model",
      category: "local model",
      words: ~w(nx exla emlx axon ortex torch torchx transformers),
      stems: ~w(bumblebee onnx tensorflow tfjs ollama llama tesseract)
    },
    %{
      class: :gated,
      gate: "gated.phase3_readonly_sync",
      # A banking or broker SDK is where an order-placing connection would
      # arrive too; it is caught until an ADR admits it as read-only.
      also_backs: ["nongoal.order_placing_connection"],
      category: "banking and broker access",
      words: ~w(bank banks banking broker brokers brokerage wallet ofx xpub bip32 bip39),
      stems: ~w(fints hbci ebics openbanking psd2 xs2a)
    }
  ]

  # `package => %{reason: text}` for a permanent class, or
  # `package => %{adr: "ADR-NNNN", reason: text}` for a gated class. Empty: no
  # locked package belongs to any class today.
  @allowlist %{}

  # Packages taken for a capability an accepted ADR opened behind a gate,
  # that no class's vocabulary names (the vocabulary names categories, and a
  # general XML reader is none): each names the gate it serves, the ADR that
  # opened it, its reason, and is pinned to one exact version in mix.exs, so
  # the dependencies that carry an opened gate stay listed and move only
  # through the maintenance lane's audit (Sprint 27 plan D-7, N1).
  @capability_packages %{
    "saxy" => %{
      gate: "gated.b3_3_data_acquisition",
      adr: "ADR-0056",
      reason:
        "the news feed parser's XML reader (ADR-0056 A1): SAX mode, no atom from a " <>
          "name, no document type declaration processed"
    }
  }

  describe "the declared dependencies" do
    test "each is on the list, comes from Hex, and brings every other locked package" do
      problems =
        direct_problems(Mix.Project.config()[:deps], File.read!("mix.lock"), Map.keys(@direct))

      assert problems == [],
             "mix.exs and mix.lock against the list of direct dependencies (NFR-9 B3) — read " <>
               "a new package against the scope line, then list what it is taken for:\n" <>
               Enum.join(problems, "\n")

      for {package, reason} <- @direct, do: assert(String.length(reason) > 10, package)
    end

    test "a package of any name, source or environment is refused until it is listed" do
      lock = ~S"""
      %{
        "jason": {:hex, :jason, "1.4.4", "abc", [:mix], [{:decimal, "~> 2.0", [hex: :decimal, repo: "hexpm", optional: false]}], "hexpm", "def"},
        "decimal": {:hex, :decimal, "2.3.0", "abc", [:mix], [], "hexpm", "def"},
        "req": {:hex, :req, "0.5.0", "abc", [:mix], [], "hexpm", "def"},
      }
      """

      listed = ["jason", "req"]
      deps = [{:jason, "~> 1.4"}, {:req, "~> 0.5", only: :test}]

      assert direct_problems(deps, lock, listed) == []

      # An assistant's client, a chat bot, a feed reader, an exchange's client: a
      # package is refused until it is listed, whatever its name says.
      for package <- ~w(anthropix instructor ex_gram nostrum feeder_ex exchange_client)a do
        assert [problem] = direct_problems(deps ++ [{package, "~> 1.0"}], lock, listed)
        assert problem == "#{package}: declared in mix.exs, not listed"

        locked =
          String.replace(
            lock,
            "%{",
            ~s|%{\n"#{package}": {:hex, :#{package}, "1.0.0", "abc", [:mix], [], "hexpm", "def"},|
          )

        assert direct_problems(deps, locked, listed) ==
                 ["#{package}: in mix.lock, required by no listed dependency"]
      end

      for source <- [
            [git: "https://example.invalid/acme/req.git"],
            [github: "acme/req"],
            [path: "vendor/req"],
            [hex: :another_client],
            [repo: "acme"],
            [organization: "acme"]
          ] do
        assert ["req: " <> problem] =
                 direct_problems([hd(deps), {:req, "~> 0.5", source}], lock, listed)

        assert problem =~ "not from Hex under its own name", inspect(source)
        assert [_same] = direct_problems([hd(deps), {:req, source}], lock, listed)
      end

      assert direct_problems([hd(deps)], lock, listed) ==
               [
                 "req: listed, no longer declared in mix.exs",
                 "req: in mix.lock, required by no listed dependency"
               ]
    end
  end

  describe "the locked dependency trees" do
    test "no Hex package, direct or transitive, belongs to a non-goal or gated class" do
      hex = hex_packages(File.read!("mix.lock"))
      direct = Mix.Project.config() |> Keyword.fetch!(:deps) |> length()

      assert "phoenix" in hex, "the mix.lock scan did not see phoenix"
      assert length(hex) > direct, "the mix.lock scan saw no transitive packages"

      offenders = hex |> classify() |> reject_allowlisted()

      assert offenders == [],
             "Hex packages of a non-goal or gated class (NFR-9 B3):\n" <> describe(offenders)
    end

    test "no npm package of the MCP companion, direct or transitive, belongs to one" do
      npm = npm_packages(File.read!("mcp-server/package-lock.json"))
      manifest = "mcp-server/package.json" |> File.read!() |> Jason.decode!()

      direct =
        manifest
        |> Map.take(["dependencies", "devDependencies"])
        |> Map.values()
        |> Enum.flat_map(&Map.keys/1)

      assert "@modelcontextprotocol/server" in npm,
             "the package-lock scan did not see the MCP SDK's server package (SDK v2, #1115)"

      assert length(npm) > length(direct), "the package-lock scan saw no transitive packages"

      offenders = npm |> classify() |> reject_allowlisted()

      assert offenders == [],
             "npm packages of a non-goal or gated class (NFR-9 B3):\n" <> describe(offenders)
    end
  end

  describe "the matcher (self-test: a clean tree cannot pass vacuously)" do
    test "a synthetic mix.lock with class members is caught, neighbours are not" do
      lock = ~S"""
      %{
        "jason": {:hex, :jason, "1.4.4", "abc", [:mix], [], "hexpm", "def"},
        "openai_ex": {:hex, :openai_ex, "0.9.0", "abc", [:mix], [{:req, "~> 0.5", [hex: :req, repo: "hexpm", optional: false]}], "hexpm", "def"},
        "stripity_stripe": {:hex, :stripity_stripe, "3.2.0", "abc", [:mix], [], "hexpm", "def"},
        "crawly": {:hex, :crawly, "0.17.2", "abc", [:mix], [], "hexpm", "def"},
        "ordered_map": {:hex, :ordered_map, "0.1.0", "abc", [:mix], [], "hexpm", "def"},
        "fints_client": {:git, "https://example.invalid/acme/fints_client.git", "0123abc", []},
        "renamed": {:hex, :bumblebee, "0.6.0", "abc", [:mix], [], "hexpm", "def"},
        "order_router": {:hex, :order_router, "0.1.0", "abc", [:mix], [], "hexpm", "def"},
        "rss_reader": {:hex, :rss_reader, "0.1.0", "abc", [:mix], [], "hexpm", "def"},
        "telegex": {:hex, :telegex, "1.8.0", "abc", [:mix], [], "hexpm", "def"},
        "ex_twilio": {:hex, :ex_twilio, "0.10.0", "abc", [:mix], [], "hexpm", "def"}
      }
      """

      packages = hex_packages(lock)

      assert "fints_client" in packages
      assert "bumblebee" in packages

      caught = lock |> hex_packages() |> classify() |> Enum.map(&elem(&1, 0)) |> MapSet.new()

      assert MapSet.subset?(
               MapSet.new(~w(openai_ex stripity_stripe crawly fints_client bumblebee order_router
                    rss_reader telegex ex_twilio)),
               caught
             )

      refute "jason" in caught
      refute "ordered_map" in caught
    end

    test "a synthetic package-lock with class members is caught, neighbours are not" do
      lock =
        Jason.encode!(%{
          "lockfileVersion" => 3,
          "packages" => %{
            "" => %{"name" => "mcp-server"},
            "node_modules/zod" => %{"version" => "3.0.0"},
            "node_modules/@anthropic-ai/sdk" => %{"version" => "1.0.0"},
            "node_modules/express/node_modules/nodemailer" => %{"version" => "6.0.0"},
            "node_modules/innocent-alias" => %{"name" => "psd2-client", "version" => "1.0.0"},
            "node_modules/strip-ansi" => %{"version" => "7.0.0"},
            "node_modules/discord.js" => %{"version" => "14.0.0"},
            "node_modules/@slack/web-api" => %{"version" => "7.0.0"},
            "node_modules/pushover-notifications" => %{"version" => "1.0.0"}
          }
        })

      packages = npm_packages(lock)

      assert "nodemailer" in packages
      assert "psd2-client" in packages
      refute "" in packages

      caught = packages |> classify() |> Enum.map(&elem(&1, 0)) |> MapSet.new()

      assert MapSet.equal?(
               caught,
               MapSet.new(~w(@anthropic-ai/sdk nodemailer psd2-client discord.js @slack/web-api
                    pushover-notifications))
             )
    end

    test "every gate the file declares is carried by a class that catches a sample" do
      samples =
        ~w(openai_ex stripity_stripe crawly fints_client bumblebee order_router rss_reader
           nodemailer telegex)

      caught_gates =
        for {_package, class} <- classify(samples), gate <- gates(class), into: MapSet.new() do
          gate
        end

      class_gates = @classes |> Enum.flat_map(&gates/1) |> MapSet.new()

      declared =
        ~r/^\s*#\s*gate:([a-z0-9_.]+)\s*$/m
        |> Regex.scan(File.read!(__ENV__.file))
        |> MapSet.new(fn [_, id] -> id end)

      assert declared == class_gates,
             "the gate: lines and the classes' gates differ (NFR-9 B7): declared " <>
               inspect(Enum.sort(declared)) <> ", classes " <> inspect(Enum.sort(class_gates))

      assert MapSet.subset?(class_gates, caught_gates),
             "gates with no caught sample: " <>
               inspect(MapSet.difference(class_gates, caught_gates) |> Enum.sort())
    end

    test "every class names its gate and a vocabulary" do
      for class <- @classes do
        assert class.class in [:permanent, :gated]
        assert Enum.all?(gates(class), &(&1 =~ ~r/^(nongoal|gated)\./))
        assert class.words ++ class.stems != []
      end
    end
  end

  test "every allowlist entry is justified by its class and still names a locked package" do
    locked =
      hex_packages(File.read!("mix.lock")) ++
        npm_packages(File.read!("mcp-server/package-lock.json"))

    matched = locked |> classify() |> Map.new()

    for {package, entry} <- @allowlist do
      assert package in locked, "stale allowlist entry #{package}: remove it"
      assert %{class: class} = Map.fetch!(matched, package)
      assert is_binary(entry[:reason]) and String.length(entry[:reason]) > 20

      if class == :gated do
        assert accepted_adr?(entry[:adr]),
               "#{package} is gated: its entry must name an accepted ADR, got #{inspect(entry[:adr])}"
      end
    end
  end

  # User story (PRD NFR-5):
  # As an operator who backs up and restores one PostgreSQL database,
  # I want it to stay the only store the instance keeps records in,
  # so that a dump holds them all and no second service has to run beside it.
  #
  # Acceptance criteria:
  # - No package of either tree, direct or transitive, belongs to a class of
  #   @stores: a client of another database, cache server or search index, or
  #   a database that runs inside the application.
  # - In mix.lock only Ecto's SQL layer and the PostgreSQL driver build on
  #   db_connection, the library a database driver of any name builds on.
  # - The deployment's services are ci_test's "the deployment's three
  #   services restart by themselves".
  describe "PostgreSQL is the only store" do
    @stores [
      %{
        category: "another database",
        words: ~w(tds riak scylla xandra dynamo),
        stems:
          ~w(mysql myxql mariadb mariaex mongo cassandra couchdb couchbase dynamodb clickhouse
             influx neo4j arangodb surrealdb firestore)
      },
      %{
        category: "a cache server or a search index",
        words: ~w(elastix meili),
        stems: ~w(redis redix valkey memcache elasticsearch opensearch meilisearch typesense)
      },
      %{
        category: "a database inside the application",
        words: ~w(khepri),
        stems: ~w(sqlite sqlean rocksdb leveldb lmdb cubdb duckdb mnesia)
      }
    ]

    test "no locked package of either tree is another store" do
      locked =
        hex_packages(File.read!("mix.lock")) ++
          npm_packages(File.read!("mcp-server/package-lock.json"))

      assert classify(locked, @stores) == []
      assert database_drivers(File.read!("mix.lock")) == ["ecto_sql", "postgrex"]
    end

    test "another store is found by its name or by what it builds on, neighbours are not" do
      lock = ~S"""
      %{
        "redix": {:hex, :redix, "1.5.2", "abc", [:mix], [{:castore, "~> 1.0", [hex: :castore, repo: "hexpm", optional: true]}], "hexpm", "def"},
        "ecto_sqlite3": {:hex, :ecto_sqlite3, "0.18.0", "abc", [:mix], [], "hexpm", "def"},
        "postgrex": {:hex, :postgrex, "0.19.0", "abc", [:mix], [{:db_connection, "~> 2.1", [hex: :db_connection, repo: "hexpm", optional: false]}], "hexpm", "def"},
        "ch": {:hex, :ch, "0.3.0", "abc", [:mix], [{:db_connection, "~> 2.0", [hex: :db_connection, repo: "hexpm", optional: false]}], "hexpm", "def"},
        "telemetry": {:hex, :telemetry, "1.3.0", "abc", [:rebar3], [], "hexpm", "def"}
      }
      """

      caught = for {package, _store} <- lock |> hex_packages() |> classify(@stores), do: package
      assert Enum.sort(caught) == ["ecto_sqlite3", "redix"]
      assert database_drivers(lock) == ["ch", "postgrex"]

      for package <- ~w(eredis myxql mongodb_driver cubdb ioredis better-sqlite3 @redis/client
                @elastic/elasticsearch memcachex),
          do: assert([{^package, _store} | _] = classify([package], @stores), package)

      for package <- ~w(postgrex ecto_sql decimal lazy_html express statuses),
          do: assert(classify([package], @stores) == [], package)
    end
  end

  # User story (Sprint 27 N1; the plan's D-7):
  # As the operator who reads decisions rather than code,
  # I want every package taken for a gated capability an ADR opened listed
  # here with its gate, its ADR and its reason, and pinned to one version,
  # so that a dependency carrying an opened gate never moves unaudited.
  #
  # Acceptance criteria:
  # - Each entry names a locked package, a gate a class backs, an accepted
  #   ADR and a reason, and its package is a direct dependency pinned with
  #   `==` in mix.exs.
  # - The check refuses a synthetic entry that is unlocked, unpinned, names
  #   no accepted ADR or an unknown gate (self-test).
  describe "the packages taken for an opened gate" do
    test "each is locked, pinned exactly and names its gate, ADR and reason" do
      locked = hex_packages(File.read!("mix.lock"))

      assert capability_problems(@capability_packages, locked, direct_requirements()) == []
    end

    test "the check refuses an unlocked, unpinned or unjustified entry" do
      entry = %{
        gate: "gated.b3_3_data_acquisition",
        adr: "ADR-0056",
        reason: String.duplicate("r", 30)
      }

      locked = ["pinned_pkg", "loose_pkg", "no_adr_pkg", "bad_gate_pkg"]

      requirements = %{
        "pinned_pkg" => "== 1.0.0",
        "loose_pkg" => "~> 1.0",
        "no_adr_pkg" => "== 1.0.0",
        "bad_gate_pkg" => "== 1.0.0"
      }

      entries = %{
        "pinned_pkg" => entry,
        "unlocked_pkg" => entry,
        "loose_pkg" => entry,
        "no_adr_pkg" => %{entry | adr: "ADR-9999"},
        "bad_gate_pkg" => %{entry | gate: "gated.nothing"}
      }

      problems = capability_problems(entries, locked, requirements)

      for package <- ~w(unlocked_pkg loose_pkg no_adr_pkg bad_gate_pkg) do
        assert Enum.any?(problems, &String.starts_with?(&1, package <> ":")), package
      end

      refute Enum.any?(problems, &String.starts_with?(&1, "pinned_pkg:"))
    end
  end

  # User story (#926; the Sprint 20 plan's D-4):
  # As the maintainer re-pinning the vendored agent tooling,
  # I want this file to say which Python manifests B3 does not read, and
  # why,
  # so that a Python dependency the tooling gains is a recorded scope
  # decision, not one nobody noticed.
  #
  # Acceptance criteria:
  # - The header names the Python manifests as outside B3, with the reason:
  #   none reaches the release image, none locks a transitive tree, and the
  #   scope line binds the app, which the agent tooling is not. No scan is
  #   added.
  # - Every Python manifest the repository tracks — a requirements or
  #   constraints file, a pyproject.toml, a Pipfile, a setup script, a lock or
  #   environment file, a script's PEP 723 block — sits under a path the header
  #   names, so a manifest anywhere else is not outside B3 unsaid. Only paths
  #   and the PEP 723 marker are read, never a dependency.
  test "the header names the Python manifests outside B3, and every one sits there" do
    header =
      __ENV__.file
      |> File.read!()
      |> String.split("\n")
      |> Enum.take_while(&(not String.starts_with?(&1, "  @classes")))
      |> Enum.join("\n")
      |> String.replace(~r/\n\s*#\s*/, " ")

    assert header =~ "Outside B3 (#926"

    outside = ~w(.claude/skills/ _bmad/ skills/ .github/pre-commit/)

    for path <- outside, do: assert(header =~ "`#{path}`", path)

    assert header =~ "none reaches the release image"
    assert header =~ "binds the app"

    {tracked, 0} = System.cmd("git", ["ls-files"])

    manifests =
      for path <- String.split(tracked, "\n", trim: true),
          python_manifest?(path),
          do: path

    assert ".github/pre-commit/requirements.in" in manifests
    assert ".github/pre-commit/requirements.txt" in manifests
    assert ".claude/skills/bmad-story-automator/pyproject.toml" in manifests

    unnamed =
      Enum.reject(manifests, fn path -> Enum.any?(outside, &String.starts_with?(path, &1)) end)

    assert unnamed == [], "Python manifests the header does not name: #{inspect(unnamed)}"
  end

  test "a Python manifest is known by each name the package managers read" do
    for name <- ~w(requirements.txt requirements.in requirements-dev.txt dev-requirements.txt
              constraints.txt pyproject.toml Pipfile Pipfile.lock setup.py setup.cfg uv.lock
              poetry.lock pdm.lock pylock.toml pylock.dev.toml environment.yml conda-lock.yml
              requirements/base.txt),
        do: assert(python_manifest?("scripts/#{name}"), name)

    for name <- ~w(docs/requirements.md docs/environment.md mix.lock mcp-server/package-lock.json),
        do: refute(python_manifest?(name), name)
  end

  # The names pip, setuptools, Poetry, PDM, uv, Pipenv and Conda read, and the
  # `requirements/` folder with a file per environment.
  @python_manifest ~r{
    (?:^|/)(?:
      [^/]*(?:requirements|constraints)[^/]*\.(?:txt|in)
      | requirements/[^/]+\.(?:txt|in)
      | pyproject\.toml | Pipfile(?:\.lock)? | setup\.(?:py|cfg)
      | (?:uv|poetry|pdm)\.lock | pylock(?:\.[^/]+)?\.toml
      | environment\.ya?ml | conda-lock\.ya?ml
    )$
  }x

  defp python_manifest?(path) do
    path =~ @python_manifest or
      (String.ends_with?(path, ".py") and File.read!(path) =~ ~r/^# \/\/\/ script$/m)
  end

  # --- matcher -------------------------------------------------------------

  # `[{package, %{class:, gate:, category:}}]` for every package of a class.
  defp classify(packages, classes \\ @classes) do
    for package <- packages, class <- classes, member?(package, class), do: {package, class}
  end

  # The gate a class backs first, and any other it backs as well.
  defp gates(class), do: [class.gate | Map.get(class, :also_backs, [])]

  defp member?(package, %{words: words, stems: stems}) do
    tokens = package |> String.downcase() |> String.split(~r/[^a-z0-9]+/, trim: true)

    Enum.any?(tokens, fn token ->
      token in words or Enum.any?(stems, &String.contains?(token, &1))
    end)
  end

  # --- lock readers --------------------------------------------------------

  # Every locked package of a mix.lock, read from its AST rather than evaluated,
  # with every atom kept as a string so the lock creates none: the lock key,
  # and the Hex package name when it differs (a renamed dep) or the repository
  # name of a git dep.
  defp hex_packages(lock_source) do
    lock_source
    |> lock_entries()
    |> Enum.flat_map(fn {key, spec} -> [key | spec_names(spec)] end)
    |> Enum.uniq()
  end

  defp lock_entries(lock_source) do
    {:%{}, _, pairs} =
      Code.string_to_quoted!(lock_source,
        emit_warnings: false,
        static_atoms_encoder: fn token, _meta -> {:ok, token} end
      )

    Enum.map(pairs, fn {key, {:{}, _, spec}} -> {key, spec} end)
  end

  # The locked Hex packages that depend on db_connection, by name.
  defp database_drivers(lock_source) do
    drivers =
      for {key, spec} <- lock_entries(lock_source), "db_connection" in required(spec), do: key

    Enum.sort(drivers)
  end

  # The packages a locked Hex package asks for, optional ones included.
  defp required(["hex", _package, _version, _checksum, _managers, dependencies | _]),
    do: for({:{}, _, [package | _]} <- dependencies, do: package)

  defp required(_spec), do: []

  defp spec_names(["hex", package | _]) when is_binary(package), do: [package]
  defp spec_names(["git", url | _]) when is_binary(url), do: [Path.basename(url, ".git")]
  defp spec_names(_spec), do: []

  # Every installed package of an npm v2/v3 lockfile, nested ones included,
  # plus the real name of an aliased install.
  defp npm_packages(lock_source) do
    lock_source
    |> Jason.decode!()
    |> Map.fetch!("packages")
    |> Enum.reject(fn {path, _} -> path == "" end)
    |> Enum.flat_map(fn {path, meta} ->
      installed = path |> String.split("node_modules/") |> List.last()
      [installed | List.wrap(meta["name"])]
    end)
    |> Enum.uniq()
  end

  # `["package: problem"]` for every dependency that is not listed or not
  # Hex's own package of that name, every listed one mix.exs no longer
  # declares, and every locked package no listed dependency leads to.
  defp direct_problems(deps, lock_source, listed) do
    declared = Enum.map(deps, &{Atom.to_string(elem(&1, 0)), options(&1)})
    names = Enum.map(declared, &elem(&1, 0))
    entries = lock_entries(lock_source)
    requires = Map.new(entries, fn {package, spec} -> {package, required(spec)} end)

    (for(
       {package, _options} <- declared,
       package not in listed,
       do: {package, "declared in mix.exs, not listed"}
     ) ++
       for(
         {package, options} <- declared,
         source = source(package, options),
         do: {package, "not from Hex under its own name: #{inspect(source)}"}
       ) ++
       for(package <- listed -- names, do: {package, "listed, no longer declared in mix.exs"}) ++
       for(
         package <- Map.keys(requires) -- brought_in(names, requires),
         do: {package, "in mix.lock, required by no listed dependency"}
       ))
    |> Enum.map(fn {package, problem} -> "#{package}: #{problem}" end)
  end

  defp options({_name, requirement}) when is_binary(requirement), do: []
  defp options({_name, options}), do: options
  defp options({_name, _requirement, options}), do: options

  defp source(package, options) do
    Enum.find(options, fn
      {:hex, name} -> to_string(name) != package
      {key, _value} -> key in [:git, :github, :path, :in_umbrella, :repo, :organization]
    end)
  end

  # The packages `names` lead to in the lock, themselves included.
  defp brought_in(names, requires) do
    case names |> Enum.flat_map(&Map.get(requires, &1, [])) |> Kernel.++(names) |> Enum.uniq() do
      ^names -> names
      more when length(more) == length(names) -> more
      more -> brought_in(more, requires)
    end
  end

  # `["package: problem"]` for every capability entry that is not locked, not
  # a direct dependency pinned with `==`, names no gate a class backs, no
  # accepted ADR or no reason.
  defp capability_problems(entries, locked, requirements) do
    class_gates = @classes |> Enum.flat_map(&gates/1) |> MapSet.new()

    for {package, entry} <- entries,
        {failed?, problem} <- [
          {package not in locked, "not locked"},
          {not String.starts_with?(requirements[package] || "", "== "),
           "not a direct dependency pinned with ==, got #{inspect(requirements[package])}"},
          {not MapSet.member?(class_gates, entry[:gate]), "names no gate a class backs"},
          {not accepted_adr?(entry[:adr]), "names no accepted ADR"},
          {not (is_binary(entry[:reason]) and String.length(entry[:reason]) > 20),
           "has no reason"}
        ],
        failed? do
      "#{package}: #{problem}"
    end
  end

  # `%{"package" => requirement}` for every direct Hex dependency of mix.exs.
  defp direct_requirements do
    for dep <- Keyword.fetch!(Mix.Project.config(), :deps),
        {name, requirement} <- [requirement(dep)],
        into: %{} do
      {Atom.to_string(name), requirement}
    end
  end

  defp requirement({name, requirement}) when is_binary(requirement), do: {name, requirement}

  defp requirement({name, requirement, _opts}) when is_binary(requirement),
    do: {name, requirement}

  defp requirement({name, _opts}), do: {name, nil}
  defp requirement({name, _requirement, _opts}), do: {name, nil}

  defp reject_allowlisted(offenders),
    do: Enum.reject(offenders, fn {package, _} -> Map.has_key?(@allowlist, package) end)

  defp describe(offenders) do
    Enum.map_join(offenders, "\n", fn {package, class} ->
      "#{package}: #{class.category} (#{class.class}, #{class.gate})"
    end)
  end

  defp accepted_adr?("ADR-" <> number) do
    case Path.wildcard("docs/decisions/#{number}-*.md") do
      [path] -> File.read!(path) =~ ~r/^- \*\*Status:\*\* Accepted/m
      _ -> false
    end
  end

  defp accepted_adr?(_adr), do: false
end
