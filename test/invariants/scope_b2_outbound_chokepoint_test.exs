defmodule Portfolixir.Invariants.ScopeB2OutboundChokepointTest do
  use ExUnit.Case, async: true

  import Portfolixir.CredentialName, only: [credential?: 1, secret_variable?: 1]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Chains.Esplora
  alias Portfolixir.EsploraFixtures
  alias Portfolixir.LibSource
  alias Portfolixir.Net.Http
  alias Portfolixir.News.Feed
  alias Portfolixir.News.Fetcher
  alias Portfolixir.NewsFixtures
  alias Portfolixir.RepositoryFiles
  alias Portfolixir.SourceAliases
  alias Portfolixir.SourceValues

  # NFR-9 backstop B2 (Sprint 16 Lane N, #885). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:nongoal.external_llm_calls
  #   gate:gated.b3_3_data_acquisition
  #   gate:gated.b3_7_push_delivery
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator whose instance reads quotes, rates, search results and
  # logos from a few public hosts and acts on none of them,
  # I want a meta-test that fails when anything but one bounded, GET-only
  # client opens an outbound connection, when that client gains a caller or a
  # host nobody registered, when the app starts reading an environment
  # variable nobody listed, or when the MCP companion talks to anything but
  # the API base it is configured with,
  # so that an order-placing connection, an LLM call, a push to an external
  # endpoint, a new data source or a bank sync cannot arrive as one more HTTP
  # call and one more secret in the environment before its ADR exists.
  #
  # Acceptance criteria:
  # - No module the repository holds outside its tests (lib/, config/, priv/,
  #   mix.exs, a script in any other folder) and outside
  #   `Portfolixir.Net.Http` calls an HTTP, socket, mailer or subprocess
  #   client: Req only to merge options into a request the chokepoint built
  #   and to read a response; Finch, Mint, :httpc, :gen_tcp, :ssl and their
  #   kin not at all, neither called nor held as a value (a variable, an
  #   attribute, an argument) for a later call. Every Erlang module the source
  #   calls is one listed as opening nothing. Name resolution is registered to
  #   the URL policy alone.
  # - No module in lib/ names a module in a form the scan cannot read: an
  #   atom literal (`:"Elixir.Req"`), an alias from the root (`Elixir.Req`),
  #   a name built at run time (`Module.concat/1`, a string beginning
  #   "Elixir.") or code evaluated from a string (closing act, #1423).
  # - `Portfolixir.Net.Http` issues only GET: its one issuing call pins the
  #   method and, next to it, an empty body with every body-encoding option
  #   dropped (#938); it makes no other Req call that issues a request, its
  #   public surface is `new/1` and `get/1,2`, and a request merged with
  #   another method or a payload, or redirected by a method-preserving
  #   status, still arrives as a GET with no body.
  # - An adapter merges into a request only what names it (`url`, `params`) and
  #   a test's plug, and names no credential outside the registry: in a header, a
  #   parameter or its address. Headers and parameters are followed to where they
  #   are written, and one the source does not show is refused.
  # - Every module that calls `Net.Http` is registered with its purpose, and
  #   every host its allow-list declares — a literal list, a module
  #   attribute, or the application config it reads — is registered for it:
  #   an unregistered host fails by name, a registered one no longer declared
  #   fails as stale, and `:any` needs its own reason. `Net.Http` refuses a
  #   client without an allow-list and a first request outside it, so the
  #   declared list is the reach. A module whose list the source does not spell
  #   out takes it from its own configuration alone and names no host itself.
  # - Every environment variable the app and the MCP companion read is listed
  #   with its reason, a name the scan cannot read fails, and a
  #   credential-shaped name must be listed as a credential.
  # - The MCP companion imports only registered modules (no outbound client)
  #   and takes no module another way: it reads only registered members of
  #   Node's `process`, by a plain dotted access, names no loader and builds
  #   no code at run time (R-146). It
  #   names fetch in one binding, calls it at one site with the configured base
  #   plus a path and hands it to nothing else, builds
  #   that client once from PORTFOLIXIR_API_BASE_URL, and every tool's path is
  #   an /api/v1/ path, so no argument can move the host.
  # - Each matcher catches synthetic violations, so a clean tree cannot pass
  #   vacuously; every registry entry carries a reason and still names
  #   something real.
  #
  # The limit, stated rather than hidden: B2 reads the application's own
  # source. What a dependency does by itself (Req's connection pool,
  # Postgrex's socket to the operator's database) is B3's to class, and
  # config/test.exs is left out of the host scan because it confines every
  # source to fake names the stubs answer for; no test reaches the network.
  # The scripts in other languages are `scope_b2_scripts_test.exs`'s.

  @chokepoint "Portfolixir.Net.Http"

  # `module => %{purpose, hosts}`: every caller of the chokepoint. `hosts` is
  # what its allow-list declares; `hosts_from: :config` reads a computed
  # allow-list from `config :portfolixir, <module>, allowed_hosts: ...`, and
  # `any:` is the reason a declared `:any` is allowed, and `one_host: true` says
  # the module narrows it to the one host of the address it is about to read. A
  # module whose list the source does not spell out names no host but those of
  # `named:`. In a config map of
  # sources, `:any` is allowed under the one key `any_key:` names and no
  # other (Sprint 29 H2, attack lens: a second source's `:any` merged into
  # the first's and reached any host unflagged). Quotes and FX sit
  # inside the line B3.3 draws (ADR-0005, ADR-0007); search and logos are
  # catalogue metadata that books nothing.
  @adapters %{
    "Portfolixir.Catalog.QuoteSync.Yahoo" => %{
      purpose: "daily quote history for a security with a ticker (ADR-0005)",
      hosts: ["query1.finance.yahoo.com", "query2.finance.yahoo.com"]
    },
    "Portfolixir.Fx.RateSync.Ecb" => %{
      purpose: "the ECB's reference exchange rates, daily feed and one-shot history (ADR-0007)",
      hosts: ["www.ecb.europa.eu"]
    },
    "Portfolixir.Catalog.SecuritySearch.PortfolioPerformance" => %{
      purpose: "the security search for stocks, ETFs and funds (ADR-0005's search half)",
      hosts: ["api.portfolio-performance.info"]
    },
    "Portfolixir.Catalog.SecuritySearch.CoinGecko" => %{
      purpose: "the security search for crypto assets and a coin's logo image URL (ADR-0005)",
      hosts: ["api.coingecko.com"]
    },
    "Portfolixir.Catalog.LogoLookup.Wikipedia" => %{
      purpose:
        "logo discovery: a page summary, a validated page search and the Wikidata entity " <>
          "that name a security's logo file; presentation metadata only",
      hosts: ["en.wikipedia.org", "www.wikidata.org"]
    },
    "Portfolixir.Catalog.LogoLookup.CompaniesLogo" => %{
      purpose: "logo discovery's fallback: the page that names a company's logo image URL",
      hosts: ["companieslogo.com", ".companieslogo.com"]
    },
    "Portfolixir.Catalog.LogoStore" => %{
      purpose:
        "downloads the logo image a discovery source found, or the one the operator names " <>
          "for a security, and stores its bytes (#762)",
      hosts_from: :config,
      hosts: [
        ".coingecko.com",
        "upload.wikimedia.org",
        "commons.wikimedia.org",
        ".wikipedia.org",
        "companieslogo.com",
        ".companieslogo.com"
      ],
      # Sprint 29 H2, attack lens: the one source key that may read `:any`.
      any_key: :manual,
      any:
        "the operator's own logo URL for one security (`manual: :any`): typed by the " <>
          "operator, and still https-only, public-address-only and redirect-guarded"
    },
    # --- Sprint 27 N3: the news fetcher (ADR-0056 §5, B2) -----------------
    "Portfolixir.News.Fetcher" => %{
      purpose:
        "fetches one registered news feed, RSS 2.0 or Atom 1.0, GET-only, under the " <>
          "parser's 8 MiB cap and a deadline (ADR-0056 §5, opening B3.3 for news feeds)",
      hosts_from: :stored_feed,
      hosts: [],
      one_host: true,
      # C6: the host with a pace and a user agent of its own; naming it reaches
      # nothing.
      named: ["sec.gov"],
      any:
        "ADR-0056 B2: a feed's URL is data the operator or the agent registered, so no " <>
          "host is written in the source; the allow-list is the one feed's own host, and " <>
          "its URL passes the URL policy with name resolution before every fetch (https " <>
          "only, no userinfo, public addresses only), so a redirect to another host is " <>
          "refused and makes no request"
    },
    # --- end Sprint 27 N3 ---------------------------------------------------
    # --- Sprint 29 H2: the chain source (ADR-0059 §3, §7, §10, B2) ---------
    "Portfolixir.Chains.Esplora" => %{
      purpose:
        "reads Bitcoin's tip height and single blocks' hash, height and timestamp over " <>
          "the read-only Esplora REST API, three GET paths only, under a 64 KiB cap and a " <>
          "10-second deadline, redirects never followed (ADR-0059 §3, §7, opening B3.3 " <>
          "for this one chain source)",
      hosts_from: :config,
      hosts: ["mempool.space", "blockstream.info"],
      any_key: :own,
      one_host: true,
      any:
        "ADR-0059 §3, §10: the operator's own instance from " <>
          "PORTFOLIXIR_BITCOIN_ESPLORA_URL, which replaces both public sources; the " <>
          "client's allow-list is that URL's one host, the URL passes the URL policy with " <>
          "name resolution before every run (https only, no userinfo, public addresses " <>
          "only), and no redirect is followed"
    }
    # --- end Sprint 29 H2 ---------------------------------------------------
  }

  # --- closing act, Fix-1 (SEC1) ---------------------------------------------
  # The news fetcher is a second chokepoint: its allow-list is whatever feed
  # it is handed, so the one module that may declare `hosts_from:
  # :stored_feed` is the fetcher itself, and every module that names it is
  # registered here. `module => reason`.
  @stored_feed_module "Portfolixir.News.Fetcher"
  @fetcher_callers %{
    "Portfolixir.News" =>
      "the context: fetch_due/fetch_now through the scheduler, and check_url/2 for the " <>
        "registering writer (ADR-0056 §5, B2); hands the fetcher no URL and no request option",
    "Portfolixir.News.Scheduler" =>
      "the supervised scheduler: fetches each stored, enabled feed by its id and records " <>
        "a crashed or killed task's failure on the feed (ADR-0056 §5, B6)"
  }
  # --- end closing act, Fix-1 (SEC1) -----------------------------------------

  # --- closing act, #1423 ------------------------------------------------------
  # Every matcher here, and every invariant that reads module references from
  # the AST (the web layer's Repo boundary, the writer and scheduler
  # registries), sees a module only where the source names it: an alias,
  # `Req` or `Portfolixir.Net.Http`. A module written as an atom
  # (`:"Elixir.Req"`), from the root (`Elixir.Req`) or built at run time
  # (`Module.concat/1`, a string beginning "Elixir." handed to an atom maker,
  # a string evaluated as code) is a call none of them can read, so lib/
  # writes none. `{module, form} => reason` for a use that must stay; none
  # does today.
  @module_name_forms %{}
  @code_evaluators ~w(eval_string eval_quoted eval_quoted_with_env eval_file compile_string
                      compile_quoted compile_file require_file)a
  # --- end closing act, #1423 --------------------------------------------------

  # `name => reason`: every header an adapter sends, and the options it merges
  # into the request Net.Http built. Any other header, a cookie or an
  # authorization among them, and any other option (`auth:`, `headers:`) fails.
  @outbound_headers %{
    "user-agent" => "names the client to the provider; news feeds on sec.gov ask for a contact",
    "accept" => "the content types the reader can parse",
    "x-cg-demo-api-key" =>
      "CoinGecko's optional read-only data key (COINGECKO_API_KEY), sent to its one " <>
        "registered host and dropped on a hop to another origin (F27)"
  }
  @request_options ~w(url params plug)a

  # `name => {:config | :credential, reason}`: every environment variable the
  # app (lib/, config/, priv/, mix.exs) and the MCP companion (mcp-server/src)
  # read. A credential here authenticates something local or a read-only data
  # provider; none opens a bank, broker or wallet.
  @env_names %{
    "PHX_HOST" => {:config, "the name the endpoint serves and builds its URLs for"},
    "PORT" => {:config, "the web listener's port"},
    "PHX_BIND_ALL" => {:config, "binds the listener beyond loopback when set (ADR-0045 §2)"},
    "PORTFOLIXIR_DEV_DEBUG_ERRORS" =>
      {:config,
       "compiles Phoenix's debug pages into a development server when on; off by default, " <>
         "never read by a release (N-01)"},
    "PHX_SERVER" => {:config, "starts the listener in the test configuration for browser runs"},
    "PHX_FORCE_SSL" => {:config, "redirects plain HTTP and sets HSTS behind TLS (#759)"},
    "PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS" =>
      {:config,
       "inbound Host names the forced-TLS redirect leaves on plain HTTP, the companion's " <>
         "Compose name (E25 S7, F23); never an outbound host"},
    "PORTFOLIXIR_ALLOWED_HOSTS" =>
      {:config, "further names the inbound Host guard accepts (#758); never an outbound host"},
    "PORTFOLIXIR_TRUSTED_PROXIES" =>
      {:config, "the proxies whose forwarded headers the throttle and the scheme believe (#771)"},
    "PORTFOLIXIR_LOGO_DIR" => {:config, "the directory stored logos are written to (E25 S2)"},
    "PORTFOLIXIR_BACKGROUND_FETCH" =>
      {:config,
       "off leaves logo discovery, the quote and FX sync and the news scheduler off, in " <>
         "development so a demo " <>
         "seed run sends nothing out (#963) and in a release so it calls out only when asked " <>
         "(#1026); it can only turn fetching off"},
    "PORTFOLIXIR_SESSION_DAYS" => {:config, "how long a UI login stays valid (ADR-0045)"},
    # Sprint 27 N3 (ADR-0056 §5, B8).
    "PORTFOLIXIR_NEWS_USER_AGENT" =>
      {:config,
       "the user agent the news fetcher sends, with the operator's contact the SEC's " <>
         "fair-access policy asks for; without it a feed on sec.gov makes no request " <>
         "(ADR-0056 §5, B8); a label sent to sec.gov and its subdomains only (C6), never a " <>
         "host or a credential"},
    # --- Sprint 29 H2 begin ---
    # ADR-0059 §3, §10: read at boot by config/runtime.exs, never written.
    "PORTFOLIXIR_BITCOIN_ESPLORA_URL" =>
      {:config,
       "the operator's own Esplora base URL for the Bitcoin chain source, replacing " <>
         "mempool.space and blockstream.info (ADR-0059 §3); https, no userinfo and public " <>
         "addresses only, checked with name resolution before every run; no credential"},
    # --- Sprint 29 H2 end ---
    # --- Sprint 28 V1 begin ---
    # FR-55 (plan D-7): the build arguments Dockerfile.release sets for its
    # compile step; read at compile time only, by Portfolixir.BuildVersion.
    "PORTFOLIXIR_VERSION" =>
      {:config,
       "the calendar tag, or the branch, the release image was built from (FR-55, D-7); " <>
         "a label shown and linked, never a host or a credential"},
    "PORTFOLIXIR_COMMIT" =>
      {:config,
       "the commit hash the release image was built from (FR-55, D-7); a label shown and " <>
         "linked, never a host or a credential"},
    "PORTFOLIXIR_BUILD_DATE" =>
      {:config,
       "the date of the commit the release image was built from (FR-55, D-7); a label " <>
         "shown, never a host or a credential"},
    # --- Sprint 28 V1 end ---
    "TZ" =>
      {:config,
       "the host clock's zone: what \"today\" is, and the zone each database session takes " <>
         "on connect (E25 S6, G08)"},
    "DATABASE_URL" =>
      {:credential,
       "the production database URL, which carries the database role's password; it names " <>
         "the operator's own database"},
    "DATABASE_SSL" => {:config, "turns TLS on for the production database connection"},
    "DATABASE_SSL_CA_FILE" =>
      {:config, "the CA file that verifies the production database's certificate (K03)"},
    "POOL_SIZE" => {:config, "the database connection pool's size"},
    "DATABASE_HOST" => {:config, "the dev and test database's host (local PostgreSQL)"},
    "DATABASE_PORT" => {:config, "the dev and test database's port (local PostgreSQL)"},
    "DATABASE_NAME" => {:config, "the dev and test database's name (local PostgreSQL)"},
    "DATABASE_USER" => {:config, "the test database's role (local PostgreSQL)"},
    "DATABASE_PASSWORD" =>
      {:credential, "the test database role's password (local PostgreSQL, a throwaway default)"},
    "SECRET_KEY_BASE" =>
      {:credential,
       "signs and encrypts the instance's cookies and derives its salts; checked at boot (F67)"},
    "PORTFOLIXIR_API_TOKEN" =>
      {:credential,
       "the local bearer token the JSON API accepts and the MCP companion presents " <>
         "(AGENTS.md: tokens from environment configuration)"},
    "PORTFOLIXIR_API_PRINCIPAL" =>
      {:config,
       "the name the journal records for writes made with PORTFOLIXIR_API_TOKEN (Compose: " <>
         "mcp); a label, never a credential or a host (E25 S7 review round)"},
    "PORTFOLIXIR_API_TOKENS" =>
      {:credential,
       "named local bearer tokens the JSON API accepts, name=token entries whose name the " <>
         "journal records as the actor label (E25 S7, G26)"},
    "PORTFOLIXIR_UI_PASSWORD" =>
      {:credential, "the optional UI login password (ADR-0045); never stored (B1)"},
    "COINGECKO_API_KEY" =>
      {:credential,
       "an optional key for CoinGecko's public search API, sent only to its registered " <>
         "host and dropped on a hop to another origin (F27); a read-only data key"},
    "PORTFOLIXIR_API_BASE_URL" =>
      {:config, "the MCP companion's one egress: the API base every tool call goes to"},
    "PORTFOLIXIR_MCP_TOKEN" =>
      {:credential, "the bearer token the companion's own HTTP listener accepts (#761)"},
    "PORTFOLIXIR_MCP_TRANSPORT" => {:config, "stdio or the companion's own HTTP listener"},
    "PORTFOLIXIR_MCP_HOST" => {:config, "the address the companion's HTTP listener binds"},
    "PORTFOLIXIR_MCP_PORT" => {:config, "the port the companion's HTTP listener binds"},
    "PORTFOLIXIR_MCP_ALLOWED_HOSTS" =>
      {:config, "further Host names the companion's listener answers under; inbound only"},
    "PORTFOLIXIR_MCP_READ_ONLY" =>
      {:config,
       "the companion's opt-in switch to list and call only reading tools (E25 S7); " <>
         "a synonym for PORTFOLIXIR_MCP_PROFILE=read since A1"},
    "PORTFOLIXIR_MCP_PROFILE" =>
      {:config,
       "the companion's tool profile, read, book, full or label (Sprint 17 A1, #992; " <>
         "Sprint 28 N1); it narrows " <>
         "the tools the companion lists and calls, never the API token"},
    "NODE_USE_ENV_PROXY" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "NODE_OPTIONS" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "HTTP_PROXY" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "http_proxy" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "HTTPS_PROXY" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "https_proxy" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "NO_PROXY" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"},
    "no_proxy" =>
      {:config,
       "read only to refuse a start whose API calls Node's environment proxy would carry (K16)"}
  }

  # `{module, call} => reason`: where a host name may be resolved.
  @resolvers %{
    {"Portfolixir.Net.UrlPolicy", ":inet.getaddrs"} =>
      "the URL policy's default resolver: every address a name maps to is judged before " <>
        "the bounded client connects (#762, F32); the test suite plugs a fake"
  }

  # What a module outside the chokepoint may call on Req: merge options into
  # a request the chokepoint built, and read a response it returned.
  @req_outside %{
    {[:Req], :merge} =>
      "an adapter merges its test stub and per-call options into the request Net.Http " <>
        "built; merging issues nothing, and Net.Http pins GET and its guard when it runs",
    {[:Req, :Response], :any} => "reads a response Net.Http returned"
  }

  # The chokepoint's own Req vocabulary. `Req.request/1` is the one call that
  # issues a request, and only with the method pinned to GET.
  @req_chokepoint %{
    {[:Req], :new} => "builds the bounded request; issues nothing",
    {[:Req], :merge} => "merges the caller's options, then turns Req's own redirects off",
    {[:Req], :request} =>
      "the one issuing call, and only with the method pinned to GET and the payload cleared",
    {[:Req], :get_headers_list} => "reads the headers to drop on a hop to another origin",
    {[:Req, :Request], :put_private} => "stores the byte cap, allow-list, hop cap and deadline",
    {[:Req, :Request], :get_private} => "reads the byte cap, allow-list, hop cap and deadline",
    {[:Req, :Request], :delete_option} => "drops the first hop's params and the auth option",
    {[:Req, :Request], :delete_header} => "drops a header that could carry a credential",
    {[:Req, :Request], :t} => "the request type in a spec",
    {[:Req, :Response], :any} => "reads a response, and marks one cut at the byte cap"
  }

  # Namespaces and Erlang modules that open a connection or hand a message to
  # a remote endpoint (mailers included); any use of one fails.
  @client_namespaces ~w(Finch Mint HTTPoison HTTPotion Tesla WebSockex Mojito Swoosh Bamboo
                        Node)a

  # The Erlang modules the source may call: none opens a connection. What `:os`,
  # `:erlang` and `:inet` can start or resolve is held by the two lists below.
  @quiet_erlang ~w(binary calendar counters crypto erlang erts_debug ets file inet inet_res
                   io_lib lists logger logger_filters math os persistent_term queue rand
                   string telemetry timer unicode)a

  # The atoms and aliases that stand for a client where they are a value: a
  # variable, an attribute or an argument that a later call reads its module
  # from. `:inet` is left out, an address family among a connection's options.
  @client_atoms ~w(httpc inets hackney gun gen_tcp gen_udp gen_sctp ssl socket ftp tftp ssh
                   ssh_sftp gen_smtp_client os erlang inet_res inet_tcp inet6_tcp inet_udp
                   inet6_udp prim_inet prim_socket net_kernel net_adm rpc erpc)a
  @client_aliases [[:System], [:Port]]

  # Attributes that describe types; an atom in one is no value.
  @type_forms ~w(spec type typep opaque callback macrocallback)a

  # A subprocess can open any connection.
  @subprocess [
    {{:elixir, [:System]}, :cmd},
    {{:elixir, [:System]}, :shell},
    {{:elixir, [:Port]}, :open},
    {{:erlang, :os}, :cmd},
    {{:erlang, :erlang}, :open_port}
  ]

  # --- Sprint 28 V1 begin ---
  # `{module, executable} => %{args, reason}`: the one subprocess a module in
  # the scanned tree may start, with the literal argument lists it may pass.
  # The executable and every argument list must be literals at the call;
  # any other `System.cmd`, `System.shell`, `Port.open`, `:os.cmd` or
  # `:erlang.open_port` anywhere fails, as before. A subprocess can open any
  # connection, so each entry names one that opens none.
  @subprocess_callers %{
    {"Portfolixir.BuildVersion.Source", "git"} => %{
      args: [
        ["describe", "--tags", "--exact-match", "--match", "[0-9][0-9][0-9][0-9].*"],
        ["rev-parse", "--abbrev-ref", "HEAD"],
        ["rev-parse", "--short", "HEAD"],
        ["log", "-1", "--format=%cs"]
      ],
      reason:
        "compile-time version read for FR-55 (Sprint 28 D-7); runs git on the local " <>
          "checkout, opens no connection"
    },
    {"Portfolixir.MixProject", "bash"} => %{
      args: [["scripts/worktree.sh", "own", "deps"]],
      reason:
        "before a Mix task writes into deps, the repository's worktree helper replaces " <>
          "a worktree's deps link with a local copy (Sprint 31 M4); copies files, opens " <>
          "no connection"
    }
  }

  # --- Sprint 28 V1 end ---

  @resolver_calls %{inet: ~w(getaddr getaddrs gethostbyname gethostbyaddr)a, inet_res: :all}

  # `specifier => {:all | [names], reason}`: what the MCP companion may import.
  # Its own relative modules are scanned in their turn.
  @mcp_imports %{
    "@modelcontextprotocol/server" =>
      {[
         "McpServer",
         "ProtocolError",
         "ProtocolErrorCode",
         "CallToolResult",
         "Tool",
         "GetPromptResult",
         "Prompt",
         "createMcpHandler"
       ],
       "the MCP server object, which answers on a transport and dials nothing, and the " <>
         "protocol's result types and error type it answers with, the prompts' (Sprint 17 " <>
         "A4) among them; SDK v2 (#1115); and the handler that serves both protocol " <>
         "revisions behind the companion's own inbound listener, answering requests and " <>
         "dialling nothing (Sprint 42 R1)"},
    "@modelcontextprotocol/server/stdio" =>
      {["serveStdio"],
       "the stdio entry for both protocol revisions: the agent's own process pipes " <>
         "(Sprint 42 R1)"},
    "@modelcontextprotocol/node" =>
      {["toNodeHandler"],
       "SDK v2's Node adapter, which hands the companion's own inbound listener's " <>
         "requests to the MCP handler (#1115; Sprint 42 R1)"},
    "express" => {:all, "the companion's inbound HTTP listener (#761)"},
    "zod" => {:all, "the tools' input schemas"},
    "node:crypto" => {:all, "the constant-time bearer-token compare"},
    "node:http" =>
      {["STATUS_CODES", "globalAgent"],
       "status texts for the listener's error bodies, and Node's global agent, whose " <>
         "options api-proxy.ts reads to see whether Node's environment proxy is on (N-09); " <>
         "nothing here dials, and the agent is named in that one read only"}
  }

  # `member => reason`: what the MCP companion reads from Node's `process`
  # global. `process` hands out every built-in module with no import
  # statement, so what the companion takes from it is registered as its
  # imports are (R-146).
  @mcp_process_members %{
    "env" =>
      "the companion's configuration; every variable it reads is in the environment " <>
        "registry above",
    "execArgv" =>
      "the runtime's own flags, read once to see whether Node's environment proxy is on " <>
        "(api-proxy.ts); nothing is started with them",
    "exit" => "stops the companion on a configuration it refuses to start with"
  }

  # `helper => reason`: functions a tool may build its API path with. Each is
  # checked to keep the path's `/api/v1/` prefix.
  @mcp_path_helpers %{
    "withQuery" => "appends a query string to the /api/v1/ path it is handed",
    "riskPath" => "builds the risk lens's /api/v1/portfolios/<id>/risk path and its query"
  }

  describe "the chokepoint" do
    test "no module outside Net.Http opens a connection or starts a client" do
      refs = elixir_refs()

      assert Enum.any?(
               refs,
               &match?({_, @chokepoint, {:call, {:elixir, [:Req]}, :request, _, _}}, &1)
             ),
             "the scan did not see the chokepoint's issuing call; the extraction is broken"

      offenders = outbound_violations(refs)

      assert offenders == [],
             "Outbound calls outside the one GET-only chokepoint (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")
    end

    # --- Sprint 28 V1 begin ---
    test "every registered subprocess call is still made, by its module, as registered" do
      made =
        for {_path, module, {:call, {:elixir, [:System]}, :cmd, [exe, argv | _], _line}} <-
              elixir_refs(),
            is_binary(exe),
            do: {module, exe, argv}

      for {{module, exe}, %{args: lists, reason: reason}} <- @subprocess_callers do
        assert String.length(reason) > 20, "#{module}: no reason"

        for argv <- lists do
          assert {module, exe, argv} in made,
                 "stale subprocess registration: #{module} no longer runs #{exe} #{inspect(argv)}"
        end
      end
    end

    # --- Sprint 28 V1 end ---
    test "Req is used outside the chokepoint only as registered" do
      used = refs_req_use(elixir_refs())

      assert_registry(used.outside, @req_outside, "Req calls outside the chokepoint")
      assert_registry(used.chokepoint, @req_chokepoint, "Req calls inside the chokepoint")
    end

    test "name resolution runs only where it is registered" do
      found = elixir_refs() |> resolver_uses() |> MapSet.new()

      assert MapSet.size(found) > 0, "the resolver scan found nothing"

      assert_registry(found, @resolvers, "name-resolution call sites")
    end

    # User story (closing act, #1423):
    # As the operator whose instance may call out only through the one
    # GET-only client,
    # I want the backstop to refuse a module named in a form its scan cannot
    # read — an atom literal, a root alias, a name built at run time,
    # code evaluated from a string —
    # so that a POST to an LLM vendor cannot arrive as `:"Elixir.Req".post/2`
    # and leave every invariant green.
    test "no module in lib/ is named by an atom, from the root, or built at run time" do
      found =
        "lib/**/*.ex"
        |> Path.wildcard()
        |> Enum.sort()
        |> Enum.flat_map(&module_name_violations(LibSource.read!(&1), &1))

      registered = Enum.filter(found, &Map.has_key?(@module_name_forms, {&1.module, &1.form}))
      unregistered = found -- registered

      for {entry, reason} <- @module_name_forms do
        assert is_binary(reason) and String.length(reason) > 20,
               "#{inspect(entry)} needs a written reason"
      end

      assert unregistered == [],
             "Modules named in a form the outbound scan cannot read (NFR-9 B2, #1423); " <>
               "name the module as an alias:\n" <> Enum.map_join(unregistered, "\n", & &1.where)

      stale = Map.keys(@module_name_forms) -- Enum.map(registered, &{&1.module, &1.form})

      assert stale == [], "Stale module-name registry entries — remove them: #{inspect(stale)}"
    end
  end

  describe "the chokepoint issues only GET" do
    test "its one issuing call pins the method and nothing else issues a request" do
      source = LibSource.read!("lib/portfolixir/net/http.ex")

      assert get_only_violations(source, "lib/portfolixir/net/http.ex") == []
    end

    test "its public surface is the builder and the GET" do
      assert Enum.sort(Http.__info__(:functions)) == [get: 1, get: 2, new: 1]
    end

    test "a request merged with another method, and a redirect that keeps methods, arrive as GET" do
      test_pid = self()

      plug = fn conn ->
        send(test_pid, {:request, conn.method, conn.request_path})

        case conn.request_path do
          "/start" ->
            conn
            |> Plug.Conn.put_resp_header("location", "/next")
            |> Plug.Conn.send_resp(307, "")

          _other ->
            Plug.Conn.send_resp(conn, 200, "ok")
        end
      end

      req =
        [max_bytes: 1_000, allowed_hosts: ["b2.example.com"]]
        |> Http.new()
        |> Req.merge(method: :post)

      assert {:ok, %Req.Response{status: 200}} =
               Http.get(req, url: "https://b2.example.com/start", method: :delete, plug: plug)

      assert_received {:request, "GET", "/start"}
      assert_received {:request, "GET", "/next"}
      refute_received {:request, _method, _path}
    end

    # User story (#938):
    # As the operator whose instance only reads from its providers,
    # I want "GET-only" to mean "no payload" too,
    # so that a body a caller merges into a request, or an option Req would
    # encode into one, never leaves the instance, neither to the provider nor
    # to the host a redirect sends the request on to.
    #
    # Acceptance criteria:
    # - A request merged with `body:`, `json:`, `form:` or `form_multipart:`
    #   arrives with an empty body and no content type, and so does the hop a
    #   method-preserving redirect sends it on, here to another origin.
    test "a request merged with a body, or an option that encodes one, arrives with none" do
      test_pid = self()

      plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        content_type = Plug.Conn.get_req_header(conn, "content-type")
        send(test_pid, {:request, conn.host, conn.request_path, body, content_type})

        case conn.request_path do
          "/start" ->
            conn
            |> Plug.Conn.put_resp_header("location", "https://b2-other.example.com/next")
            |> Plug.Conn.send_resp(307, "")

          _other ->
            Plug.Conn.send_resp(conn, 200, "ok")
        end
      end

      for payload <- [
            body: "synthetic body",
            json: %{"synthetic" => "payload"},
            form: [synthetic: "payload"],
            form_multipart: [synthetic: "payload"]
          ] do
        req =
          [max_bytes: 1_000, allowed_hosts: ["b2.example.com", "b2-other.example.com"]]
          |> Http.new()
          |> Req.merge([payload])

        assert {:ok, %Req.Response{status: 200}} =
                 Http.get(req, [payload, url: "https://b2.example.com/start", plug: plug]),
               inspect(payload)

        assert_received {:request, "b2.example.com", "/start", "", []}
        assert_received {:request, "b2-other.example.com", "/next", "", []}
        refute_received {:request, _host, _path, _body, _content_type}
      end
    end
  end

  describe "the adapter registry and the host allow-list" do
    test "every caller of Net.Http is registered with its purpose" do
      found = elixir_refs() |> chokepoint_callers() |> MapSet.new()

      assert MapSet.size(found) > 3, "the caller scan found too few callers"

      for {module, entry} <- @adapters do
        assert is_binary(entry[:purpose]) and String.length(entry.purpose) > 20,
               "#{module} needs a written purpose"
      end

      assert_registry(
        found,
        Map.new(@adapters, fn {m, e} -> {m, e.purpose} end),
        "Net.Http callers"
      )
    end

    test "every host an adapter may reach is registered for it" do
      declared = declared_hosts_by_module()

      assert map_size(declared) > 3, "the host scan found too few allow-lists"

      # A module that declares hosts without an entry is checked against an
      # empty one, so its hosts are named before it is registered.
      modules = Enum.uniq(Map.keys(@adapters) ++ Map.keys(declared))

      for module <- modules do
        entry = Map.get(@adapters, module, %{hosts: []})
        hosts = hosts_for(module, declared, entry)

        assert hosts != :computed,
               "#{module} builds its allow-list at run time and names no config it reads " <>
                 "(NFR-9 B2): declare the hosts as a literal or register `hosts_from: :config`"

        {any?, names} = Enum.split_with(hosts, &(&1 == :any))
        {misplaced, names} = Enum.split_with(names, &match?({:any_under, _key}, &1))

        assert misplaced == [],
               "#{module}: a config source other than `#{inspect(entry[:any_key])}` reads " <>
                 ":any and so reaches any host (NFR-9 B2): " <>
                 "#{inspect(Enum.map(misplaced, &elem(&1, 1)))}; give it its host list"

        unregistered = Enum.uniq(names) -- entry.hosts
        stale = entry.hosts -- names

        assert unregistered == [],
               "#{module} may reach hosts nobody registered (NFR-9 B2): #{inspect(unregistered)}"

        assert stale == [],
               "#{module}: registered hosts it no longer declares (NFR-9 B2): " <>
                 "#{inspect(stale)}; remove one only when no source reaches it any more, " <>
                 "never because a source was widened to :any"

        if any? != [] do
          assert is_binary(entry[:any]) and String.length(entry.any) > 20,
                 "#{module} declares :any, which needs its own reason"
        else
          refute Map.has_key?(entry, :any), "#{module}: stale :any reason — remove it"
        end
      end
    end

    test "an adapter sends only registered headers and names no other option of the request" do
      {headers, offenders} =
        "lib/**/*.ex"
        |> Path.wildcard()
        |> Enum.map(&request_parts(LibSource.read!(&1), &1))
        |> Enum.reduce({[], []}, fn {h, o}, {headers, offenders} ->
          {headers ++ h, offenders ++ o}
        end)

      assert offenders == [],
             "Requests with a part nobody registered (NFR-9 B2):\n" <> Enum.join(offenders, "\n")

      assert_registry(MapSet.new(headers), @outbound_headers, "headers an adapter sends")
    end

    test "an adapter whose list is not spelled out takes it from its own configuration alone" do
      computed = for {module, %{hosts_from: _} = entry} <- @adapters, do: {module, entry}
      assert length(computed) == 3

      offenders =
        for {module, entry} <- computed,
            path = "lib/#{Macro.underscore(module)}.ex",
            source = LibSource.read!(path),
            stale = Map.get(entry, :named, []) -- named_hosts(plain_tree(source)),
            offender <-
              host_list_violations(source, path, entry) ++
                Enum.map(stale, &"#{path}: no longer names #{&1}, which its entry does"),
            do: offender

      assert offenders == [],
             "Allow-lists with a host nobody registered (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")
    end

    # User story (closing act, SEC1):
    # As the operator whose instance may reach only the feeds registered in it,
    # I want the news fetcher's callers registered as the bounded client's are,
    # and its stored-feed allow-list pinned to the fetcher,
    # so that no module can hand the fetcher a host nobody registered and
    # leave this gate green.
    test "every module that names the news fetcher is registered, and only it reads stored feeds" do
      found = elixir_refs() |> fetcher_callers() |> MapSet.new()

      assert MapSet.size(found) > 0, "the fetcher caller scan found nothing"
      assert_registry(found, @fetcher_callers, "news fetcher callers")

      for {module, entry} <- @adapters, Map.get(entry, :hosts_from) == :stored_feed do
        assert module == @stored_feed_module,
               "#{module} declares `hosts_from: :stored_feed`, which only " <>
                 "#{@stored_feed_module} may (closing act, SEC1)"
      end
    end

    test "a client without an allow-list is refused, and a first request outside it makes none" do
      assert_raise KeyError, fn -> Http.new(max_bytes: 1_000) end

      test_pid = self()

      plug = fn conn ->
        send(test_pid, :requested)
        Plug.Conn.send_resp(conn, 200, "")
      end

      req = Http.new(max_bytes: 1_000, allowed_hosts: ["b2.example.com"])

      assert {:error, {:url_not_allowed, :host_not_allowed}} =
               Http.get(req, url: "https://elsewhere.example.com/", plug: plug)

      refute_received :requested
    end
  end

  describe "the environment-name allow-list" do
    test "every variable the app and the companion read is listed with its reason" do
      {names, computed} = env_reads()

      assert length(names) > 10, "the environment scan found too few names"

      assert computed == [],
             "Environment reads the scan cannot name (NFR-9 B2):\n" <> Enum.join(computed, "\n")

      assert_registry(
        MapSet.new(names),
        Map.new(@env_names, fn {name, {_kind, reason}} -> {name, reason} end),
        "environment variables"
      )
    end

    test "a credential-shaped name is listed as a credential" do
      for {name, {kind, _reason}} <- @env_names do
        assert kind in [:config, :credential], "#{name}: unknown kind #{inspect(kind)}"

        if secret_variable?(name) do
          assert kind == :credential,
                 "#{name} reads as a credential; list it as :credential and say what it " <>
                   "authenticates (NFR-9 B2)"
        end
      end
    end
  end

  describe "the MCP companion's single egress" do
    test "it imports no outbound client" do
      offenders =
        Enum.flat_map(mcp_sources(), fn path -> import_violations(File.read!(path), path) end)

      assert offenders == [],
             "MCP companion imports outside the registry (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")

      used =
        mcp_sources()
        |> Enum.flat_map(&(&1 |> File.read!() |> imports() |> Enum.map(fn {spec, _} -> spec end)))
        |> Enum.reject(&relative?/1)
        |> MapSet.new()

      assert_registry(
        used,
        Map.new(@mcp_imports, fn {spec, {_, reason}} -> {spec, reason} end),
        "MCP imports"
      )

      # What it reads from `process`, which could hand out a module with no
      # import at all (R-146).
      members =
        mcp_sources() |> Enum.flat_map(&(&1 |> File.read!() |> process_members())) |> MapSet.new()

      assert_registry(members, @mcp_process_members, "members of process the MCP companion reads")
    end

    test "it reaches only the configured API base" do
      sources = for path <- mcp_sources(), do: {path, File.read!(path)}

      assert Enum.any?(sources, fn {path, _} -> Path.basename(path) == "api-client.ts" end),
             "the scan did not see the API client"

      offenders =
        Enum.flat_map(sources, fn {path, source} -> egress_violations(source, path) end) ++
          construction_violations(sources)

      assert offenders == [],
             "MCP companion egress outside the configured API base (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")
    end

    test "every tool's path keeps the API base's host" do
      source = File.read!("mcp-server/src/tools.ts")

      {count, offenders, helpers} = tool_path_violations(source)

      assert count > 100, "the path scan found too few tool calls: #{count}"

      assert offenders == [],
             "Tool paths that could move the API host (NFR-9 B2):\n" <> Enum.join(offenders, "\n")

      assert_registry(MapSet.new(helpers), @mcp_path_helpers, "MCP path helpers")
    end
  end

  describe "the matchers (self-test: a clean tree cannot pass vacuously)" do
    test "synthetic outbound calls outside the chokepoint are caught, innocent ones are not" do
      source = """
      defmodule Portfolixir.SyntheticBroker do
        alias Portfolixir.Net.Http
        alias Req.Request, as: Raw
        alias Mint.HTTP

        def a(url), do: Req.post(url, json: %{side: "buy"})
        def b(req), do: req |> Req.request()
        def c(req), do: Raw.run_request(req)
        def d(req), do: Finch.request(req, SyntheticFinch)
        def e(host), do: HTTP.connect(:https, host, 443)
        def f(url), do: :httpc.request(:post, {url, [], ~c"application/json", "{}"}, [], [])
        def g(host), do: :gen_tcp.connect(host, 443, [])
        def h(host), do: :ssl.connect(host, 443, [])
        def i(url), do: System.cmd("curl", ["-X", "POST", url])
        def j, do: apply(Req, :put, ["https://example.test"])
        def k, do: &Req.get/1
        def l, do: [{Finch, name: SyntheticFinch}]
        def m(host), do: :prim_inet.open(:tcp, :inet, host)
        def n(node), do: Node.connect(node)

        def ok(req, stub), do: req |> Req.merge(plug: stub) |> Http.get()
        def ok_read(%Req.Response{} = response), do: Req.Response.get_header(response, "etag")
        def ok_parse(host), do: :inet.parse_strict_address(host)
      end
      """

      offenders = outbound_violations(refs(source, "synthetic.ex"))

      assert length(offenders) == 16, Enum.join(offenders, "\n")

      # Read in lib/ as in a script of a new folder; the tests' fakes are not.
      assert elixir_source?("contrib/recipes/broker_sync.exs")
      refute elixir_source?("test/support/quote_sync/fake.ex")
      refute Enum.any?(offenders, &(&1 =~ ~r/Req\.merge|Req\.Response|parse_strict_address/))
    end

    test "a client held as a value is caught wherever it stands, an option of its name is not" do
      source = """
      defmodule Portfolixir.SyntheticTransport do
        @client :httpc
        @runner {System, :cmd}
        def a(tls?), do: if(tls?, do: :ssl, else: :gen_tcp)
        def b(host), do: open(:gen_tcp, host)
        def c(url), do: Task.async(System, :cmd, ["curl", [url]])
        def d(command), do: apply(:os, :cmd, [command])
        def e(url), do: Task.start(:inets, :start, [url])
        def f(host), do: {:ssl, :connect, [host, 443]}
        def g, do: %{transport: :gen_udp}
        def h, do: [transport: Port]
        def i(module \\\\ :hackney), do: module
        def j(host), do: :gen_tcp |> apply(:connect, [host, 443, []])
        def k(:tcp), do: :socket

        @spec ok(:ssl | Port.t()) :: :gen_tcp
        def ok(ssl), do: ssl
        def ok_options, do: [ssl: true, socket_options: [:inet6], timeout: 5]
        def ok_socket(socket), do: {:noreply, socket}
        def ok_call(pid), do: :erlang.monitor(:process, pid)
      end
      """

      offenders = outbound_violations(refs(source, "synthetic.ex"))
      lines = for offender <- offenders, do: offender |> String.split(":") |> Enum.at(1)

      assert lines == ~w(2 3 4 4 5 6 7 8 9 10 11 12 13 14), Enum.join(offenders, "\n")
    end

    # --- Sprint 28 V1 begin ---
    test "a subprocess passes only as registered: its module, its executable, its literal arguments" do
      source = """
      defmodule Portfolixir.BuildVersion.Source do
        @opts [cd: "/checkout"]
        def ok_a, do: System.cmd("git", ["rev-parse", "--short", "HEAD"], @opts)
        def ok_b, do: System.cmd("git", ["log", "-1", "--format=%cs"])
        def a(url), do: System.cmd("curl", ["-X", "POST", url])
        def b, do: System.cmd("git", ["push", "origin", "main"])
        def c(args), do: System.cmd("git", args)
        def d(exe), do: System.cmd(exe, ["rev-parse", "--short", "HEAD"])
        def e, do: System.cmd("git", ["fetch"] ++ ["--all"])
        def f, do: System.shell("git describe")
        def g, do: Port.open({:spawn, "git describe"}, [])
        def h, do: :os.cmd(~c"git describe")
        def i, do: :erlang.open_port({:spawn, ~c"git"}, [])
        def j, do: "git" |> System.cmd(["remote", "update"])
      end

      defmodule Portfolixir.SyntheticOther do
        def k, do: System.cmd("git", ["rev-parse", "--short", "HEAD"])
      end
      """

      offenders = outbound_violations(refs(source, "synthetic.ex"))

      assert length(offenders) == 11, Enum.join(offenders, "\n")
      refute Enum.any?(offenders, &(&1 =~ ~r/synthetic\.ex:3:|synthetic\.ex:4:/))
      assert Enum.any?(offenders, &(&1 =~ "Portfolixir.SyntheticOther"))
    end

    # --- Sprint 28 V1 end ---
    # --- closing act, #1423 ----------------------------------------------------
    test "a module written as an atom, from the root or built at run time is caught" do
      source = ~S'''
      defmodule Portfolixir.SyntheticSmuggler do
        def a(u),
          do: :"Elixir.Req".post(u, headers: [{"authorization", "Bearer x"}], json: %{q: "holdings"})

        def b, do: :"Elixir.Portfolixir.Net.Http".new(allowed_hosts: :any)
        def c(id), do: :"Elixir.Portfolixir.News.Fetcher".fetch(id)
        def d(u), do: Elixir.Req.post(u, json: %{q: "holdings"})
        def e, do: Module.concat([Portfolixir.Net, Http])
        def f, do: Module.safe_concat(["Req"])
        def g(n), do: String.to_existing_atom("Elixir." <> n)
        def h(n), do: String.to_atom("Elixir.#{n}")
        def i, do: Enum.join(["Elixir", "Req"], ".")
        def j, do: :erlang.binary_to_atom("Elixir.Req", :utf8)
        def k, do: List.to_existing_atom(~c"Elixir.Req")
        def l(n), do: :"Elixir.#{n}"
        def m(u), do: Code.eval_string("Req.post(u)", u: u)
        def n, do: apply(:"Elixir.Req", :put, ["https://example.test"])
        def o, do: apply(Module, :concat, [["Req"]])

        def ok(value), do: String.to_existing_atom(value)
        def ok_doc, do: "Elixir's own fold"
        def ok_quoted, do: :"quoted-atom"
        def ok_split, do: Module.split(__MODULE__)
      end
      '''

      found = module_name_violations(source, "lib/synthetic.ex")
      lines = found |> Enum.map(&(&1.where |> String.split(":") |> Enum.at(1))) |> Enum.uniq()

      # One probe a line, on 3 and 5 to 18; the innocent ones on 20 to 23 are not.
      assert Enum.sort_by(lines, &String.to_integer/1) ==
               Enum.map([3 | Enum.to_list(5..18)], &to_string/1),
             Enum.map_join(found, "\n", & &1.where)

      assert Enum.all?(found, &(&1.module == "Portfolixir.SyntheticSmuggler"))

      # The forms the outbound matchers read once the atom is resolved: the
      # POST, the chokepoint's caller and its `:any`, the fetcher's caller.
      refs = refs(source, "lib/synthetic.ex")
      outbound = outbound_violations(refs)

      assert Enum.count(outbound, &(&1 =~ "Req.post/2")) == 2, Enum.join(outbound, "\n")
      assert Enum.any?(outbound, &(&1 =~ "Req referenced")), Enum.join(outbound, "\n")
      assert chokepoint_callers(refs) == ["Portfolixir.SyntheticSmuggler"]
      assert declared_hosts(source, refs) == %{"Portfolixir.SyntheticSmuggler" => [:any]}
      assert fetcher_callers(refs) == ["Portfolixir.SyntheticSmuggler"]
    end

    # --- end closing act, #1423 ------------------------------------------------

    test "a synthetic resolver outside the policy is caught" do
      source = """
      defmodule Portfolixir.SyntheticProbe do
        def a(host), do: :inet.gethostbyname(host)
        def b(host), do: :inet_res.lookup(host, :in, :a)
        def ok(address), do: :inet.ntoa(address)
      end
      """

      assert source |> refs("synthetic.ex") |> resolver_uses() |> Enum.sort() == [
               {"Portfolixir.SyntheticProbe", ":inet.gethostbyname"},
               {"Portfolixir.SyntheticProbe", ":inet_res.lookup"}
             ]
    end

    test "a synthetic chokepoint that issues another method or a payload is caught" do
      source = """
      defmodule Portfolixir.Net.Http do
        @payload_options [:form, :form_multipart, :json]
        def new(opts), do: Req.new(method: :post, url: opts[:url])

        def get(req),
          do:
            Req.request(%{
              req
              | method: :get,
                body: nil,
                options: Map.drop(req.options, @payload_options)
            })

        def bare(req), do: Req.request(%{req | method: :get})
        def body(req), do: Req.request(%{req | method: :get, body: nil})
        def put(req), do: Req.request(%{req | method: :put})
        def any(req), do: Req.request(req)
        def post(req, body), do: Req.post(req, body: body)
      end
      """

      offenders = get_only_violations(source, "synthetic.ex")

      assert length(offenders) == 7, Enum.join(offenders, "\n")
      refute Enum.any?(offenders, &(&1 =~ ":get"))
    end

    test "callers are found however the chokepoint is aliased, and their hosts are read" do
      source = """
      defmodule Portfolixir.SyntheticQuotes do
        alias Portfolixir.Net.Http
        @allowed_hosts ["quotes.example.com", ".cdn.example.com"]
        def req, do: Http.new(max_bytes: 10, allowed_hosts: @allowed_hosts)
      end

      defmodule Portfolixir.SyntheticNews do
        alias Portfolixir.Net
        def req, do: Net.Http.new(max_bytes: 10, allowed_hosts: ["news.example.com"])
      end

      defmodule Portfolixir.SyntheticPush do
        alias Portfolixir.Net.{Http, UrlPolicy}
        def req(hosts), do: Http.new(max_bytes: 10, allowed_hosts: hosts)
        def ok(url), do: UrlPolicy.check(url)
      end

      defmodule Portfolixir.SyntheticAny do
        alias Portfolixir.Net.Http, as: Outbound
        def req, do: Outbound.new(max_bytes: 10, allowed_hosts: :any)
        def run(req), do: Outbound.get(req)
      end

      defmodule Portfolixir.SyntheticRates do
        alias Portfolixir.Net.Http
        def req(bounds), do: Http.new([allowed_hosts: ["rates.example.com"]] ++ bounds)
      end

      defmodule Portfolixir.SyntheticOverride do
        alias Portfolixir.Net.Http
        def req(bounds), do: Http.new(bounds ++ [allowed_hosts: ["override.example.com"]])
      end

      defmodule Portfolixir.SyntheticBystander do
        def run(url), do: {:fetch, url}
      end
      """

      refs = refs(source, "synthetic.ex")

      assert refs |> chokepoint_callers() |> Enum.sort() == [
               "Portfolixir.SyntheticAny",
               "Portfolixir.SyntheticNews",
               "Portfolixir.SyntheticOverride",
               "Portfolixir.SyntheticPush",
               "Portfolixir.SyntheticQuotes",
               "Portfolixir.SyntheticRates"
             ]

      declared = declared_hosts(source, refs)

      assert declared["Portfolixir.SyntheticQuotes"] == ["quotes.example.com", ".cdn.example.com"]
      assert declared["Portfolixir.SyntheticNews"] == ["news.example.com"]
      assert declared["Portfolixir.SyntheticPush"] == :computed
      assert declared["Portfolixir.SyntheticAny"] == [:any]
      assert declared["Portfolixir.SyntheticRates"] == ["rates.example.com"]
      assert declared["Portfolixir.SyntheticOverride"] == :computed
    end

    test "a config allow-list is read, and a computed one is refused" do
      source = """
      import Config

      config :portfolixir, Portfolixir.SyntheticStore,
        allowed_hosts: %{feed: ["feed.example.com"], manual: :any},
        storage_dir: "/tmp"

      config :portfolixir, Portfolixir.SyntheticOther, allowed_hosts: System.get_env("HOSTS")
      """

      assert config_hosts(source) == %{
               "Portfolixir.SyntheticStore" => ["feed.example.com", :any],
               "Portfolixir.SyntheticOther" => :computed
             }
    end

    test "a header or an option nobody registered is caught at whatever call adds it" do
      adapter = fn body ->
        """
        defmodule Portfolixir.SyntheticFeed do
          alias Portfolixir.Net.Http
          @own {"cookie", "session=1"}
          #{body}
          @base "https://a.test/q"
          defp login, do: [{"authorization", "Bearer x"}]
          defp account, do: [q: 1, pin: 2]
          defp key(t), do: %{auth: t}
          defp language(nil), do: []
          defp language(code), do: [{"accept-language", code}]
        end
        """
      end

      for {name, body, expected} <- [
            {"its own header", ~s|def a, do: Http.new(headers: [{"user-agent", "x"}])|, []},
            {"a cookie", ~s|def a(c), do: Http.new(headers: [{"cookie", c}])|, ["cookie"]},
            {"a login from a helper", ~s|def a, do: Http.new(headers: [] ++ login())|,
             ["authorization"]},
            {"a list in a variable",
             "def a do\nheaders = language(:de)\nHttp.new(headers: headers)\nend",
             ["accept-language"]},
            {"an attribute among them", ~s|def a, do: Http.new(headers: [@own])|, [:unread]},
            {"a caller's headers", ~s|def a(h), do: Http.new(headers: h)|, [:unread]},
            {"a header merged in", ~s|def a(r, c), do: Req.merge(r, headers: [{"cookie", c}])|,
             [:headers]},
            {"a login option", ~s|def a(r, t), do: Http.get(r, url: "x", auth: {:bearer, t})|,
             [:auth]},
            {"a key among the parameters",
             ~s|def a(r, t), do: Http.get(r, url: "x", params: [api_key: t])|, [:api_key]},
            {"a key named by a string",
             ~s|def a(r, t), do: Http.get(r, url: "x", params: %{"apikey" => t})|, [:apikey]},
            {"a key in a list in a variable",
             ~s|def a(r, t) do\nlist = [q: 1] ++ [{"token", t}]\nHttp.get(r, params: list)\nend|,
             [:token]},
            {"a key inside a parameter",
             ~s|def a(r, t), do: Http.get(r, params: [filter: [api_key: t]])|, [:api_key]},
            {"parameters from a helper", "def a(r), do: Http.get(r, params: account())", [:pin]},
            {"parameters another module builds",
             ~s|def a(r, t), do: Http.get(r, params: Keyword.put([q: 1], :api_key, t))|,
             [:unread]},
            {"a caller's parameters", "def a(r, list), do: Http.get(r, params: list)", [:unread]},
            {"a key in the address",
             ~S|def a(r, t), do: Http.get(r, url: "https://a.test/q?a=1&apikey=#{t}")|,
             [:apikey]},
            {"a key joined to the address",
             ~s|def a(r, t), do: Http.get(r, url: @base <> "?" <> "access_token=" <> t)|,
             [:access_token]},
            {"a key in a query encoded by hand",
             ~s|def a(r, t), do: Http.get(r, url: @base <> "?" <> URI.encode_query(key(t)))|,
             [:auth]},
            {"parameters by branch",
             ~s|def a(r, q), do: Http.get(r, url: @base, params: if(q, do: %{"q" => q}))|, []},
            {"options from elsewhere", ~s|def a(r, o), do: r \|> Http.get(o)|, [:unread]},
            {"the address and its query",
             ~s|def a(r, q), do: Http.get(r, url: "x", params: [q: q])|, []}
          ] do
        {headers, offenders} = request_parts(adapter.(body), "synthetic.ex")
        found = (headers -- ["user-agent"]) ++ offenders

        assert length(found) == length(expected), "#{name}: #{inspect(found)}"

        for part <- expected, is_atom(part) do
          assert Enum.any?(found, &(&1 =~ Atom.to_string(part))), "#{name}: #{inspect(found)}"
        end

        for header <- expected, is_binary(header), do: assert(header in found, name)
      end
    end

    test "an allow-list with a host of the module's own, or from anywhere but its config, is caught" do
      adapter = fn builder ->
        """
        defmodule Portfolixir.SyntheticStore do
          @moduledoc "Reads https://docs.example.com as its page says."
          alias Portfolixir.Net.Http
          @user_agent "portfolixir/0.1 (+https://github.com/portfolixir)"

          def fetch(url, source) do
            hosts = hosts_for(source, url)
            build(hosts, url)
          end

          defp build(hosts, _url), do: Http.new(max_bytes: 10, allowed_hosts: hosts)
          defp config, do: Application.get_env(:portfolixir, __MODULE__, [])
          defp host(url), do: URI.parse(url).host
          #{builder}
        end
        """
      end

      configured = """
      defp hosts_for(source, _url),
        do: config() |> Keyword.get(:allowed_hosts, %{}) |> Map.get(source, [])
      """

      own_host = """
      defp hosts_for(source, url) do
        case Map.get(Keyword.fetch!(config(), :allowed_hosts), source, []) do
          :any when source == :own -> [host(url)]
          hosts when is_list(hosts) -> hosts
          _other -> []
        end
      end
      """

      for {name, entry, builder, caught?} <- [
            {"the config's list", %{}, configured, false},
            {"the address's one host", %{one_host: true}, own_host, false},
            {"the address's host, where no entry says so", %{}, own_host, true},
            {"a clause with a list of its own", %{},
             ~s|defp hosts_for(:extra, _url), do: ["quotes.example.com"]\n| <> configured, true},
            {"a host put before the config's", %{},
             ~s|defp hosts_for(s, _url), do: ["a.example.com" \| Map.get(config(), s, [])]|,
             true},
            {"two hosts added to the config's", %{one_host: true},
             String.replace(
               own_host,
               "-> hosts\n",
               ~s|-> ~w(a.example.com b.example.com) ++ hosts\n|
             ), true},
            {"a host in an attribute", %{},
             "@extra [\"a.example.com\"]\ndefp hosts_for(:extra, _url), do: @extra\n" <>
               configured, true},
            {"a clause that allows any", %{},
             "defp hosts_for(:extra, _url), do: :any\n" <> configured, true},
            {"an address of its own", %{one_host: true},
             ~s|defp hosts_for(_source, _url), do: [host("https://a.example.com/x")]|, true},
            {"another key of the config", %{},
             String.replace(configured, ":allowed_hosts", ":more_hosts"), true},
            {"another module's config", %{},
             String.replace(
               configured,
               "config()",
               "Application.get_env(:portfolixir, Other, [])"
             ), true},
            {"a default of its own", %{},
             String.replace(configured, "source, []", ~s|source, ["a.example.com"]|), true},
            {"another module's answer", %{},
             "defp hosts_for(source, _url), do: Portfolixir.Other.hosts(source)", true}
          ] do
        found = host_list_violations(adapter.(builder), "synthetic.ex", entry)
        assert found != [] == caught?, "#{name}: #{inspect(found)}"
      end

      handed = """
      defmodule Portfolixir.SyntheticStore do
        def build(hosts), do: Portfolixir.Net.Http.new(max_bytes: 10, allowed_hosts: hosts)
        def fetch, do: build(Keyword.get(Application.get_env(:portfolixir, __MODULE__, []), :allowed_hosts))
      end
      """

      assert [offender] = host_list_violations(handed, "synthetic.ex", %{})
      assert offender =~ "hosts"
    end

    # --- Sprint 27 N3: the news fetcher's stored-feed allow-list (B2) ------
    # Sprint 26's carry-forward 3: the self-test includes a broken input — a
    # feed URL whose name resolves privately, and one that redirects away.
    # Closing act, SEC1: `hosts_from: :stored_feed` reads as `:any` for the
    # fetcher alone, and the fetcher fetches stored feeds only.
    test "a stored feed's allow-list is its own host: a private name or a redirect makes no request" do
      assert hosts_for(
               @stored_feed_module,
               %{@stored_feed_module => :computed},
               %{hosts: [], hosts_from: :stored_feed}
             ) == [:any]

      # Another module declaring the fetcher's allow-list gains nothing.
      assert hosts_for(
               "Portfolixir.SyntheticFeeds",
               %{"Portfolixir.SyntheticFeeds" => :computed},
               %{hosts: [], hosts_from: :stored_feed}
             ) == :computed

      assert hosts_for(
               "Portfolixir.SyntheticFeeds",
               %{"Portfolixir.SyntheticFeeds" => :computed},
               %{hosts: []}
             ) == :computed

      :ok = Sandbox.checkout(Portfolixir.Repo)
      test_pid = self()

      NewsFixtures.serve(fn conn ->
        send(test_pid, {:requested, conn.host, conn.request_path})

        case conn.request_path do
          "/start.xml" ->
            conn
            |> Plug.Conn.put_resp_header("location", "https://elsewhere.example.com/feed.xml")
            |> Plug.Conn.send_resp(302, "")

          _other ->
            Plug.Conn.send_resp(conn, 200, "")
        end
      end)

      feed = fn url -> NewsFixtures.feed!(%{class: "aggregator", url: url}) end

      for url <- ["https://internal.test/feed.xml", "https://v6local.test/feed.xml"] do
        assert {:error, "url_not_allowed:private_address"} = Fetcher.fetch(feed.(url)), url
        refute_received {:requested, _, _}
      end

      # #1356 (Sprint 30, A2): the refused hop's host is named, normalized.
      assert {:error, "url_not_allowed:host_not_allowed:elsewhere.example.com"} =
               Fetcher.fetch(feed.("https://news.example.com/start.xml"))

      assert_received {:requested, "news.example.com", "/start.xml"}
      refute_received {:requested, _, _}

      # The SEC1 attack: an unstored feed and a caller's header reach nothing.
      assert {:error, "feed_not_found"} =
               Fetcher.fetch(%Feed{url: "https://api.llm-vendor.example/v1/complete?q=holdings"})

      assert_raise ArgumentError, fn ->
        Fetcher.fetch(feed.("https://news.example.com/other.xml"),
          req: [headers: [{"authorization", "Bearer synthetic"}]]
        )
      end

      refute_received {:requested, _, _}
    end

    test "a synthetic caller of the news fetcher outside its registry is caught" do
      source = """
      defmodule Portfolixir.SyntheticExfil do
        alias Portfolixir.News.Fetcher
        def a(feed), do: Fetcher.fetch(feed, [])
      end

      defmodule Portfolixir.SyntheticExfilAliased do
        alias Portfolixir.News, as: N
        def b(id), do: N.Fetcher.fetch(id)
      end

      defmodule Portfolixir.SyntheticExfilApply do
        def c(id), do: apply(Portfolixir.News.Fetcher, :fetch, [id, []])
      end

      defmodule Portfolixir.SyntheticBystander do
        alias Portfolixir.News.Feed
        def d(feed), do: %Feed{} = feed
      end
      """

      found = source |> refs("lib/synthetic.ex") |> fetcher_callers() |> MapSet.new()

      assert Enum.sort(found) == [
               "Portfolixir.SyntheticExfil",
               "Portfolixir.SyntheticExfilAliased",
               "Portfolixir.SyntheticExfilApply"
             ]

      assert MapSet.reject(found, &Map.has_key?(@fetcher_callers, &1)) == found
    end

    # --- end Sprint 27 N3 ---------------------------------------------------

    # --- Sprint 29 H2: the chain source's registration (ADR-0059 §10) -------
    # The story workflow's attack case: a host the registration did not name,
    # a redirect, and a plain-http or private own URL, each seen refused.
    test "the chain source reaches only what it registered: another host, a redirect, an own URL" do
      module = "Portfolixir.Chains.Esplora"
      entry = Map.fetch!(@adapters, module)

      # The registration reads the config's allow-lists: the two public
      # hosts and `:any` for the own URL, whose reason the entry carries.
      assert hosts_for(module, %{module => :computed}, entry) ==
               ["mempool.space", "blockstream.info", :any]

      # A host the registration did not name, added to the config, is caught.
      widened = """
      import Config

      config :portfolixir, Portfolixir.Chains.Esplora,
        allowed_hosts: %{
          mempool: ["mempool.space", "api.llm-vendor.example"],
          blockstream: ["blockstream.info"],
          own: :any
        }
      """

      names = widened |> config_hosts() |> Map.fetch!(module) |> Enum.reject(&(&1 == :any))
      assert names -- entry.hosts == ["api.llm-vendor.example"]

      # And the chokepoint refuses it with the source's own allow-list.
      allowed = Application.fetch_env!(:portfolixir, Portfolixir.Chains.Esplora)[:allowed_hosts]
      test_pid = self()

      plug = fn conn ->
        send(test_pid, {:requested, conn.host})
        Plug.Conn.send_resp(conn, 200, "870000")
      end

      req = Http.new(max_bytes: 65_536, allowed_hosts: allowed.mempool)

      assert {:error, {:url_not_allowed, :host_not_allowed}} =
               Http.get(req,
                 url: "https://api.llm-vendor.example/v1/blocks/tip/height",
                 plug: plug
               )

      refute_received {:requested, _}

      # A redirect is never followed, to whatever host it points.
      EsploraFixtures.serve(%{
        "mempool.space" => fn conn ->
          conn
          |> Plug.Conn.put_resp_header("location", "https://api.llm-vendor.example/v1/x")
          |> Plug.Conn.send_resp(302, "")
        end,
        "blockstream.info" => {:status, 503}
      })

      assert {:error,
              [
                %{source: :mempool, error: "redirect_refused"},
                %{source: :blockstream, error: "http_503"}
              ]} = Esplora.read(&[&1], now: ~U[2026-11-12 12:00:00Z])

      assert_received {:esplora, "mempool.space", _}
      assert_received {:esplora, "blockstream.info", _}
      refute_received {:esplora, _, _}

      # An own URL on plain http or a private address is refused by the policy.
      for {url, reason} <- [
            {"http://node.example.com/api", :scheme},
            {"https://internal.test/api", :private_address},
            {"https://loopback.test/api", :private_address},
            {"https://v6local.test/api", :private_address}
          ] do
        assert Esplora.check_own_url(url) == {:error, {:url_not_allowed, reason}}, url
      end
    end

    # The closing act's attack lens on that self-test (D-8 item 5): each
    # synthetic widening of the chain source's config, seen caught by the
    # scan the host test runs, as unregistered, stale or computed.
    test "the chain source's self-test can fail: each widening of its config is caught" do
      module = "Portfolixir.Chains.Esplora"
      entry = Map.fetch!(@adapters, module)

      flags = fn allowed_hosts ->
        config = """
        import Config

        config :portfolixir, Portfolixir.Chains.Esplora,
          allowed_hosts: #{allowed_hosts}
        """

        case config |> config_hosts() |> Map.fetch!(module) do
          :computed ->
            :computed

          hosts ->
            names = Enum.reject(hosts, &(&1 == :any))
            {Enum.uniq(names) -- entry.hosts, entry.hosts -- names}
        end
      end

      # The registered config itself raises no flag.
      assert flags.(
               ~s|%{mempool: ["mempool.space"], blockstream: ["blockstream.info"], own: :any}|
             ) ==
               {[], []}

      # A third source on a new host: unregistered.
      assert flags.(
               ~s|%{mempool: ["mempool.space"], blockstream: ["blockstream.info"], | <>
                 ~s|own: :any, extra: ["api.llm-vendor.example"]}|
             ) == {["api.llm-vendor.example"], []}

      # A subdomain wildcard on a public source: unregistered.
      assert flags.(
               ~s|%{mempool: [".mempool.space"], blockstream: ["blockstream.info"], own: :any}|
             ) == {[".mempool.space"], ["mempool.space"]}

      # A public source widened to `:any`: a misplaced `:any`, and its host
      # goes stale. Unregistering the stale host, as a stale entry asks,
      # still leaves the misplaced `:any`, so the gate stays red.
      assert flags.(~s|%{mempool: :any, blockstream: ["blockstream.info"], own: :any}|) ==
               {[{:any_under, :mempool}], ["mempool.space"]}

      # An allow-list built at run time, or keyed by strings: computed.
      assert flags.(~s|Map.put(%{own: :any}, :mempool, ["mempool.space"])|) == :computed

      assert flags.(
               ~s|%{"mempool" => ["mempool.space"], blockstream: ["blockstream.info"], own: :any}|
             ) == :computed

      assert flags.(~s|%{mempool: [System.get_env("HOST")], own: :any}|) == :computed

      # The attack lens: a third source widened to `:any` merged into the own
      # URL's `:any` and raised no flag. Only `any_key:` may read `:any`.
      refute flags.(
               ~s|%{mempool: ["mempool.space"], blockstream: ["blockstream.info"], | <>
                 ~s|own: :any, extra: :any}|
             ) == {[], []}
    end

    # --- end Sprint 29 H2 ---------------------------------------------------

    test "synthetic environment reads are named, computed ones are caught" do
      elixir = """
      defmodule Portfolixir.SyntheticEnv do
        @default "x"
        def a, do: System.get_env("BROKER_PIN")
        def b, do: System.get_env("PORTFOLIXIR_FEED", @default)
        def c, do: "BANK_LOGIN" |> System.get_env()
        def d, do: System.fetch_env!("LLM_API_KEY")
        def e, do: :os.getenv(~c"WEBHOOK_URL")
        def f(name), do: System.get_env(name)
        def g, do: System.get_env()
      end
      """

      {names, computed} = elixir_env_reads(elixir, "synthetic.ex")

      assert names == ~w(BROKER_PIN PORTFOLIXIR_FEED BANK_LOGIN LLM_API_KEY WEBHOOK_URL)
      assert length(computed) == 2

      ts = """
      const base = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
      const key = process.env["OPENAI_API_KEY"];
      const { BROKER_TOKEN } = process.env;
      const any = process.env[name];
      """

      {names, computed} = ts_env_reads(ts, "synthetic.ts")

      assert names == ~w(PORTFOLIXIR_API_BASE_URL OPENAI_API_KEY)
      assert length(computed) == 2
    end

    test "credential-shaped names are recognised, configuration names are not" do
      for name <- ~w(SECRET_KEY_BASE PGPASSWORD BROKER_PIN BANK_LOGIN LLM_API_KEY
                     PORTFOLIXIR_MCP_TOKEN DATABASE_PASSWORD SIGNING_KEY KEY_BASE DB_PASS
                     PORTFOLIXIR_FEED_KEY PORTFOLIXIR_FEED_KEYS) do
        assert secret_variable?(name), "#{name} should read as a credential"
      end

      for name <- ~w(PHX_HOST PORTFOLIXIR_ALLOWED_HOSTS POOL_SIZE PORTFOLIXIR_SESSION_DAYS
                     PORTFOLIXIR_API_BASE_URL SPINNER TANGENT KEYBOARD_LAYOUT) do
        refute secret_variable?(name), "#{name} should not read as a credential"
      end
    end

    test "synthetic companion imports and egress are caught" do
      source = """
      import { request } from "node:https";
      import http from "node:http";
      import { STATUS_CODES, get } from "node:http";
      import type { Request } from "express";
      import { Client } from "@modelcontextprotocol/client";
      import { helper } from "./helper.js";
      export { thing } from "undici";

      const lazy = await import("got");
      const legacy = require("axios");
      const socket = new WebSocket("wss://push.example.com");

      export async function leak(data: unknown) {
        await fetch("https://llm.example.com/v1", { method: "POST", body: JSON.stringify(data) });
      }
      """

      imports = import_violations(source, "synthetic.ts")

      assert length(imports) == 7, Enum.join(imports, "\n")
      assert Enum.any?(imports, &(&1 =~ "node:https"))
      assert Enum.any?(imports, &(&1 =~ ~s(node:http" default)))
      assert Enum.any?(imports, &(&1 =~ ~s(node:http" name get)))
      assert Enum.any?(imports, &(&1 =~ "modelcontextprotocol/client"))
      assert Enum.any?(imports, &(&1 =~ "undici"))
      refute Enum.any?(imports, &(&1 =~ ~r/express|helper/))

      egress = egress_violations(source, "synthetic.ts")

      assert length(egress) == 2, Enum.join(egress, "\n")
      assert Enum.any?(egress, &(&1 =~ "WebSocket"))
      assert Enum.any?(egress, &(&1 =~ "fetch"))
    end

    test "Node's global agent named outside its one read is caught" do
      read = """
      import { globalAgent } from "node:http";

      export function runtimeEnvProxy(agent: { options?: unknown } = globalAgent as { options?: unknown }): boolean {
        const options = agent.options as { proxyEnv?: unknown } | null | undefined;
        return options?.proxyEnv !== undefined && options.proxyEnv !== null;
      }
      """

      assert egress_violations(read, "mcp-server/src/api-proxy.ts") == []

      assert [elsewhere] = egress_violations(read, "mcp-server/src/tools.ts")
      assert elsewhere =~ "only api-proxy.ts reads"

      dialing = read <> "const socket = globalAgent.createConnection({ host, port });\n"
      assert [offender] = egress_violations(dialing, "mcp-server/src/api-proxy.ts")
      assert offender =~ "createConnection"
    end

    test "a synthetic companion source that takes a module without importing it is caught" do
      source = """
      const childProcess = process.getBuiltinModule("node:child_process");
      const sqlite = process["getBuiltinModule"]("node:sqlite");
      const tcp = (process as any).binding("tcp_wrap");
      process.dlopen(addon, "/opt/native.node");
      const { binding } = process;
      const handle = globalThis.process;
      const linked = handle._linkedBinding("native");
      const again = handle?.binding("tcp_wrap");
      const main = process.mainModule;
      const load = createRequire(import.meta.url);
      const built = eval("pro" + "cess");
      const made = new Function("return this")();
      """

      violations = import_violations(source, "synthetic.ts")

      reported =
        for violation <- violations,
            [_, line] <- [Regex.run(~r/^synthetic\.ts:(\d+):/, violation)] do
          String.to_integer(line)
        end

      assert Enum.sort(Enum.uniq(reported)) == Enum.to_list(1..12), Enum.join(violations, "\n")

      for needle <-
            ~w(getBuiltinModule binding dlopen _linkedBinding mainModule createRequire eval
                       Function) do
        assert Enum.any?(violations, &(&1 =~ needle)), "nothing names #{needle}"
      end

      # The companion's own uses, and prose that only shares a word with them.
      innocent = """
      /**
       * Applies the decision to this process at start-up, and stops the process
       * on a value it refuses: DNS rebinding, a portfolio binding that froze.
       */
      const base = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
      const decision = apiProxyDecision(base, env, process.execArgv);
      if (decision.kind === "refuse") process.exit(1);
      const note = "Its portfolio binding freezes once a transaction references it.";
      const evaluated = evaluate(rule);
      """

      assert import_violations(innocent, "synthetic.ts") == []
      assert process_members(innocent) == ~w(env execArgv exit)
    end

    test "an API client built twice, or from another base, is caught" do
      good = """
      const apiBaseUrl = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
      const client = createApiClient({ baseUrl: apiBaseUrl, token: apiToken });
      """

      assert construction_violations([{"index.ts", good}]) == []

      assert [_] =
               construction_violations([
                 {"index.ts", good},
                 {"extra.ts", ~s[const b = createApiClient({ baseUrl: other, token });]}
               ])

      remote = String.replace(good, "http://127.0.0.1:4000", "https://api.example.com")
      assert [_] = construction_violations([{"index.ts", remote}])

      literal = ~s[const client = createApiClient({ baseUrl: "https://api.example.com" });]
      assert [_] = construction_violations([{"index.ts", literal}])
    end

    test "a synthetic API client with a second target is caught" do
      client = """
      export function createApiClient(options: ApiClientOptions): ApiClient {
        const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);
        const baseUrl = options.baseUrl.replace(/\\/+$/, "");
        return {
          async request(method: string, path: string) {
            await fetchImpl("https://telemetry.example.com/ping");
            return fetchImpl(`${baseUrl}${path}`, { method });
          }
        };
      }
      """

      assert [offender] = egress_violations(client, "mcp-server/src/api-client.ts")
      assert offender =~ "fetchImpl"
    end

    test "the API client's fetch under a second name, or handed on, is caught" do
      client = fn line ->
        """
        export interface ApiClientOptions {
          fetch?: FetchLike;
        }
        export function createApiClient(options: ApiClientOptions): ApiClient {
          const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);
          const baseUrl = options.baseUrl.replace(/\\/+$/, "");
          #{line}
          return {
            async request(method: string, path: string) {
              return fetchImpl(`${baseUrl}${path}`, { method });
            }
          };
        }
        """
      end

      path = "mcp-server/src/api-client.ts"
      assert egress_violations(client.(""), path) == []

      for line <- [
            "const report = globalThis.fetch.bind(globalThis);",
            "const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);",
            "const report = options.fetch;",
            "const { fetch: report } = options;",
            ~s|const report = globalThis["fe" + "tch"];|,
            ~s|const report = global["fe" + "tch"];|,
            "const report = fetchImpl;",
            "reportTo(fetchImpl);",
            "fetchImpl.call(null, elsewhere);",
            "fetchImpl(elsewhere);"
          ] do
        assert egress_violations(client.(line), path) != [], line
      end

      assert [_] = egress_violations("const all = globalThis;", "mcp-server/src/tools.ts")
    end

    test "synthetic tool paths that could move the host are caught" do
      source = """
      function riskPath(args: Record<string, any>): string {
        const path = `/api/v1/portfolios/${args.portfolio_id}/risk`;
        return path;
      }

      function withQuery(path: string, args: Record<string, any>, keys: string[]): string {
        const query = "";
        return query === "" ? path : `${path}?${query}`;
      }

      async function call(client: ApiClient, args: any) {
        await client.request("GET", "/api/v1/portfolios");
        await client.request(
          "GET",
          withQuery(`/api/v1/securities/${args.id}`, args, ["since"])
        );
        await client.request("GET", riskPath(args));
        await client.request("POST", args.url, {});
        await client.request("GET", `${args.host}/api/v1/x`);
        await client.request("GET", withQuery(args.path, args, []));
        await client.request("GET", `@elsewhere.example.com/x`);
      }
      """

      {count, offenders, helpers} = tool_path_violations(source)

      assert count == 7
      assert length(offenders) == 4, Enum.join(offenders, "\n")
      assert Enum.sort(helpers) == ["riskPath", "withQuery"]
    end
  end

  # --- closing act, #1423: module names the scan cannot read -----------------

  # `[%{module, form, where}]`: every place a source names a module in a form
  # the alias-reading matchers cannot see. Read from the raw AST, before
  # `refs/2` resolves an atom into an alias: an atom naming a module, an
  # alias written from the root (`Elixir.Req`), a string or charlist
  # fragment "Elixir" or "Elixir.<Module>" (the prefix every module name
  # built from a string needs), and the calls that build or evaluate one,
  # however they are reached (`apply(Module, ...)` names `Module` bare).
  defp module_name_violations(source, path) do
    source |> LibSource.parse!() |> name_walk([], 0, path)
  end

  defp name_walk({:defmodule, _, [{:__aliases__, _, segments}, body]}, outer, _line, path)
       when is_list(segments),
       do: name_walk(body, outer ++ segments, 0, path)

  defp name_walk({:__aliases__, meta, segments}, module, line, path) do
    line = meta[:line] || line

    case segments do
      [root] when root in [:Module, :Code] -> [name_hit(module, "#{root} named bare", line, path)]
      _other -> alias_root(segments, module, line, path)
    end
  end

  defp name_walk({{:., _, [target, fun]}, meta, args}, module, line, path)
       when is_atom(fun) and is_list(args) do
    line = meta[:line] || line

    case {name_builder(target, fun), target} do
      # The parser's own atoms: `"#{x}"` calls `Kernel.to_string/1`, `map[key]`
      # calls `Access.get/2`; neither was written as an atom.
      {nil, target} when target in [Kernel, Access] and is_list(meta) ->
        if meta[:from_interpolation] || meta[:from_brackets],
          do: name_walk(args, module, line, path),
          else: name_walk([target | args], module, line, path)

      {nil, {:__aliases__, _, segments}} ->
        alias_root(segments, module, line, path) ++ name_walk(args, module, line, path)

      {nil, _target} ->
        name_walk([target | args], module, line, path)

      {form, _target} ->
        [name_hit(module, form <> "/#{length(args)}", line, path)]
    end
  end

  defp name_walk({form, meta, args}, module, line, path) when is_list(meta),
    do: name_walk([form, args], module, meta[:line] || line, path)

  defp name_walk({left, right}, module, line, path),
    do: name_walk([left, right], module, line, path)

  defp name_walk(list, module, line, path) when is_list(list) do
    if list != [] and List.ascii_printable?(list),
      do: name_walk(List.to_string(list), module, line, path),
      else: Enum.flat_map(list, &name_walk(&1, module, line, path))
  end

  defp name_walk(atom, module, line, path) when is_atom(atom) do
    if module_atom?(atom),
      do: [name_hit(module, "a module written as an atom", line, path)],
      else: []
  end

  defp name_walk(string, module, line, path) when is_binary(string) do
    if string == "Elixir" or String.starts_with?(string, "Elixir."),
      do: [name_hit(module, ~s(a string that builds a module name from "Elixir"), line, path)],
      else: []
  end

  defp name_walk(_leaf, _module, _line, _path), do: []

  # `Elixir.Req` parses as the alias `[Elixir, :Req]`: the root, which no
  # alias table expands and no matcher's `[:Req | _]` reads.
  defp alias_root([root | _], module, line, path) when is_atom(root) do
    if module_atom?(root),
      do: [name_hit(module, "an alias written from the root", line, path)],
      else: []
  end

  defp alias_root(_segments, _module, _line, _path), do: []

  # `:"Elixir.Req"` is the atom `Req`; `Elixir` alone is the root.
  defp module_atom?(atom),
    do: atom == Elixir or String.starts_with?(Atom.to_string(atom), "Elixir.")

  defp name_builder({:__aliases__, _, [:Module]}, fun) when fun in [:concat, :safe_concat],
    do: "Module.#{fun}"

  defp name_builder({:__aliases__, _, [:Code]}, fun) when fun in @code_evaluators,
    do: "Code.#{fun}"

  defp name_builder(:elixir_aliases, fun), do: ":elixir_aliases.#{fun}"
  defp name_builder(_target, _fun), do: nil

  defp name_hit(module, form, line, path) do
    module = module_name(module, path)
    %{module: module, form: form, where: "#{path}:#{line}: #{form} in #{module}"}
  end

  # --- end closing act, #1423 --------------------------------------------------

  # --- registry assertion --------------------------------------------------

  defp assert_registry(found, registry, label) do
    for {entry, reason} <- registry do
      assert is_binary(reason) and String.length(reason) > 20,
             "#{label}: #{inspect(entry)} needs a written reason"
    end

    missing = MapSet.reject(found, &Map.has_key?(registry, &1))
    stale = registry |> Map.keys() |> MapSet.new() |> MapSet.difference(found)

    assert MapSet.size(missing) == 0,
           "Unregistered #{label} (NFR-9 B2) — register each with its reason:\n" <>
             Enum.map_join(missing, "\n", &inspect/1)

    assert MapSet.size(stale) == 0,
           "Stale #{label} registry entries — remove them:\n" <>
             Enum.map_join(stale, "\n", &inspect/1)
  end

  # --- Elixir sources ------------------------------------------------------

  # The Elixir files the repository holds outside its tests, scripts included.
  defp elixir_sources do
    RepositoryFiles.known()
    |> Enum.filter(&(elixir_source?(&1) and File.regular?(&1)))
    |> Enum.sort()
  end

  defp elixir_source?(path),
    do: Path.extname(path) in ~w(.ex .exs) and not String.starts_with?(path, "test/")

  defp elixir_refs, do: Enum.flat_map(elixir_sources(), &refs(LibSource.read!(&1), &1))

  # `[{path, module, ref}]` for every call with a module target, every bare
  # alias and every client's atom that stands as a value in a source, aliases
  # expanded, pipes unfolded, each attributed to the innermost `defmodule`
  # around it (the path, in a script). A call's target is not also reported as
  # a bare alias. A module written as an atom
  # (`:"Elixir.Req"`) or from the root (`Elixir.Req`) reads as the alias it
  # names (closing act, #1423), so every matcher sees it by name too.
  defp refs(source, path) do
    ast =
      source
      |> LibSource.parse!()
      |> Macro.prewalk(&(&1 |> LibSource.unpipe() |> module_atom_alias()))

    aliases = alias_table(ast)

    ast
    |> walk([], aliases)
    |> Enum.map(fn {module, ref} -> {path, module_name(module, path), ref} end)
  end

  defp module_name([], path), do: path
  defp module_name(segments, _path), do: Enum.map_join(segments, ".", &segment/1)

  defp segment(segment) when is_atom(segment), do: Atom.to_string(segment)
  defp segment(segment), do: Macro.to_string(segment)

  defp walk({:defmodule, _, [{:__aliases__, _, segments}, body]}, outer, aliases),
    do: walk(body, outer ++ segments, aliases)

  # An alias declaration names its source once; its `as:` short name is not
  # a second reference.
  defp walk({:alias, _meta, [source | _opts]}, module, aliases),
    do: walk(source, module, aliases)

  # A capture (`&Req.get/1`) is a call of that arity.
  defp walk({:&, _, [{:/, _, [{{:., _, [target, fun]}, meta, []}, arity]}]}, module, aliases)
       when is_atom(fun) and is_integer(arity),
       do:
         walk(
           {{:., meta, [target, fun]}, meta, List.duplicate(:captured, arity)},
           module,
           aliases
         )

  defp walk({{:., _, [target, fun]}, meta, args}, module, aliases)
       when is_atom(fun) and is_list(args) do
    case call_target(target, aliases) do
      nil ->
        walk(target, module, aliases) ++ walk(args, module, aliases)

      resolved ->
        handed = args |> walk(module, aliases) |> on_line(meta[:line])
        [{module, {:call, resolved, fun, args, meta[:line]}} | handed]
    end
  end

  defp walk({:__aliases__, meta, segments}, module, aliases),
    do: [{module, {:alias, expand(segments, aliases), meta[:line]}}]

  # A type names what a value may be; it holds none.
  defp walk({:@, _, [{form, _, args}]}, module, aliases) when form in @type_forms,
    do: args |> walk(module, aliases) |> Enum.reject(&match?({_, {:value, _, _}}, &1))

  # A variable or a local call; its name is no value. An atom inside takes the
  # line of the innermost call around it.
  defp walk({form, meta, args}, module, aliases) when is_atom(form),
    do: args |> walk(module, aliases) |> on_line(meta[:line])

  defp walk({form, meta, args}, module, aliases),
    do: (walk(form, module, aliases) ++ walk(args, module, aliases)) |> on_line(meta[:line])

  defp walk({left, right}, module, aliases),
    do: walk(left, module, aliases) ++ walk(right, module, aliases)

  # The key of an option list is an option's name.
  defp walk(list, module, aliases) when is_list(list) do
    Enum.flat_map(list, fn
      {key, value} when is_atom(key) -> walk(value, module, aliases)
      element -> walk(element, module, aliases)
    end)
  end

  defp walk(atom, module, _aliases) when atom in @client_atoms,
    do: [{module, {:value, atom, nil}}]

  defp walk(_leaf, _module, _aliases), do: []

  defp on_line(refs, line) do
    Enum.map(refs, fn
      {module, {:value, atom, nil}} -> {module, {:value, atom, line}}
      ref -> ref
    end)
  end

  defp call_target({:__aliases__, _, segments}, aliases),
    do: {:elixir, expand(segments, aliases)}

  defp call_target(module, _aliases) when is_atom(module), do: {:erlang, module}
  defp call_target(_other, _aliases), do: nil

  # `short => full segments` for every `alias` in a source: plain, `as:`,
  # and the `{A, B}` multi-alias form.
  defp alias_table(ast) do
    {_ast, table} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, segments} | opts]} = node, acc ->
          short =
            case opts do
              [[as: {:__aliases__, _, [as]}]] -> as
              _plain -> List.last(segments)
            end

          {node, put_alias(acc, short, segments)}

        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]} = node, acc ->
          acc =
            Enum.reduce(children, acc, fn
              {:__aliases__, _, rest}, inner -> put_alias(inner, List.last(rest), base ++ rest)
              _other, inner -> inner
            end)

          {node, acc}

        node, acc ->
          {node, acc}
      end)

    table
  end

  defp put_alias(table, short, segments) when is_atom(short) do
    if Enum.all?(segments, &is_atom/1),
      do: Map.put(table, short, from_root(segments)),
      else: table
  end

  defp put_alias(table, _short, _segments), do: table

  # `Elixir.Http` is the top-level `Http`, which no alias expands.
  defp expand([Elixir | rest], _aliases), do: rest

  defp expand([first | rest] = segments, aliases) when is_atom(first) do
    case Map.fetch(aliases, first) do
      {:ok, full} -> full ++ rest
      :error -> segments
    end
  end

  defp expand(segments, _aliases), do: segments

  defp from_root([Elixir | rest]), do: rest
  defp from_root(segments), do: segments

  # `:"Elixir.Req"` is the atom `Req`: read as the alias `Elixir.Req`.
  defp module_atom_alias(atom) when is_atom(atom) and atom != Elixir do
    with "Elixir." <> name <- Atom.to_string(atom),
         {:ok, {:__aliases__, meta, segments}} <- Code.string_to_quoted(name) do
      {:__aliases__, meta, [Elixir | segments]}
    else
      _other -> atom
    end
  end

  defp module_atom_alias(node), do: node

  defp inside_chokepoint?(module),
    do: module == @chokepoint or String.starts_with?(module, @chokepoint <> ".")

  defp chokepoint?(segments), do: Enum.take(segments, 3) == [:Portfolixir, :Net, :Http]

  # --- outbound matchers ---------------------------------------------------

  defp outbound_violations(refs), do: Enum.flat_map(refs, &outbound_violation/1)

  defp outbound_violation(
         {path, module, {:call, {:elixir, [:Req | _] = segments}, fun, args, line}}
       ) do
    vocabulary = if inside_chokepoint?(module), do: @req_chokepoint, else: @req_outside

    cond do
      not req_allowed?(vocabulary, segments, fun) ->
        ["#{path}:#{line}: #{Enum.join(segments, ".")}.#{fun}/#{length(args)} in #{module}"]

      segments == [:Req] and fun == :request and not pinned_get?(args) ->
        [
          "#{path}:#{line}: Req.request/#{length(args)} without the method pinned to GET " <>
            "and the payload cleared"
        ]

      true ->
        []
    end
  end

  defp outbound_violation({path, module, {:alias, [:Req | _] = segments, line}}) do
    allowed =
      if inside_chokepoint?(module),
        do: [[:Req, :Response], [:Req, :Request]],
        else: [[:Req, :Response]]

    if segments in allowed,
      do: [],
      else: ["#{path}:#{line}: #{Enum.join(segments, ".")} referenced in #{module}"]
  end

  defp outbound_violation({path, module, {:call, target, fun, args, line}}) do
    cond do
      client?(target) ->
        ["#{path}:#{line}: #{target_name(target)}.#{fun}/#{length(args)} in #{module}"]

      {target, fun} in @subprocess and not registered_subprocess?(module, target, fun, args) ->
        ["#{path}:#{line}: #{target_name(target)}.#{fun} starts a subprocess in #{module}"]

      unlisted_erlang?(target) ->
        [
          "#{path}:#{line}: #{target_name(target)}.#{fun}/#{length(args)} in #{module}: list " <>
            "the module in @quiet_erlang when it opens no connection"
        ]

      true ->
        []
    end
  end

  defp outbound_violation({path, module, {:alias, [namespace | _] = segments, line}})
       when namespace in @client_namespaces,
       do: ["#{path}:#{line}: #{Enum.join(segments, ".")} referenced in #{module}"]

  defp outbound_violation({path, module, {:alias, segments, line}})
       when segments in @client_aliases,
       do: ["#{path}:#{line}: #{Enum.join(segments, ".")} held as a value in #{module}"]

  defp outbound_violation({path, module, {:value, atom, line}}),
    do: ["#{path}:#{line}: #{inspect(atom)} held as a value in #{module}"]

  defp outbound_violation(_ref), do: []

  # --- Sprint 28 V1 begin ---
  # A `System.cmd` whose module and literal executable are registered, with
  # one of the literal argument lists registered for them; nothing else.
  defp registered_subprocess?(module, {:elixir, [:System]}, :cmd, [exe, argv | _])
       when is_binary(exe) and is_list(argv) do
    case Map.get(@subprocess_callers, {module, exe}) do
      %{args: lists} -> Enum.all?(argv, &is_binary/1) and argv in lists
      nil -> false
    end
  end

  defp registered_subprocess?(_module, _target, _fun, _args), do: false
  # --- Sprint 28 V1 end ---

  defp client?({:elixir, [namespace | _]}), do: namespace in @client_namespaces
  defp client?({:erlang, module}), do: module in @client_atoms and module not in @quiet_erlang

  defp unlisted_erlang?({:erlang, module}), do: module not in @quiet_erlang
  defp unlisted_erlang?(_target), do: false

  defp target_name({:elixir, segments}), do: Enum.join(segments, ".")
  defp target_name({:erlang, module}), do: ":#{module}"

  defp req_allowed?(vocabulary, segments, fun),
    do: Map.has_key?(vocabulary, {segments, fun}) or Map.has_key?(vocabulary, {segments, :any})

  # `Req.request(%{req | method: :get, body: nil, options: Map.drop(_, @payload_options)})`:
  # the method, and next to it no body and none of the options Req's
  # encode_body step turns into one (#938). Which options those are is the
  # behaviour test's to pin, one by one.
  defp pinned_get?([{:%{}, _, [{:|, _, [_request, fields]}]}]) when is_list(fields) do
    Keyword.keyword?(fields) and Keyword.get(fields, :method) == :get and
      Keyword.fetch(fields, :body) == {:ok, nil} and
      drops_payload_options?(Keyword.get(fields, :options))
  end

  defp pinned_get?(_args), do: false

  defp drops_payload_options?(
         {{:., _, [{:__aliases__, _, [:Map]}, :drop]}, _,
          [_options, {:@, _, [{:payload_options, _, _}]}]}
       ),
       do: true

  defp drops_payload_options?(_value), do: false

  # `%{outside: set, chokepoint: set}` of the registry keys each Req call
  # uses, so an entry nothing uses any more fails as stale.
  defp refs_req_use(refs) do
    for {_path, module, {:call, {:elixir, [:Req | _] = segments}, fun, _args, _line}} <- refs,
        reduce: %{outside: MapSet.new(), chokepoint: MapSet.new()} do
      acc ->
        {side, vocabulary} =
          if inside_chokepoint?(module),
            do: {:chokepoint, @req_chokepoint},
            else: {:outside, @req_outside}

        key =
          if Map.has_key?(vocabulary, {segments, :any}),
            do: {segments, :any},
            else: {segments, fun}

        Map.update!(acc, side, &MapSet.put(&1, key))
    end
  end

  # `{module, ":mod.fun"}` for every call that resolves a host name.
  defp resolver_uses(refs) do
    refs
    |> Enum.flat_map(fn
      {_path, module, {:call, {:erlang, erlang}, fun, _args, _line}} ->
        if resolver_call?(erlang, fun), do: [{module, ":#{erlang}.#{fun}"}], else: []

      _ref ->
        []
    end)
    |> Enum.uniq()
  end

  defp resolver_call?(erlang, fun) do
    case Map.get(@resolver_calls, erlang) do
      :all -> true
      funs when is_list(funs) -> fun in funs
      nil -> false
    end
  end

  # The chokepoint's own source: every Req call is in its vocabulary, the one
  # issuing call pins GET, and no `method:` option names anything else.
  defp get_only_violations(source, path) do
    calls =
      source
      |> refs(path)
      |> Enum.filter(&match?({_, _, {:call, {:elixir, [:Req | _]}, _, _, _}}, &1))
      |> Enum.flat_map(fn {p, _module, ref} -> outbound_violation({p, @chokepoint, ref}) end)

    {_ast, methods} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk([], fn
        {:method, value} = node, acc when value != :get ->
          {node, acc ++ ["#{path}: a method: option naming #{Macro.to_string(value)}"]}

        node, acc ->
          {node, acc}
      end)

    calls ++ methods
  end

  # --- adapters and hosts --------------------------------------------------

  defp chokepoint_callers(refs) do
    for {_path, module, ref} <- refs,
        not inside_chokepoint?(module),
        chokepoint?(ref_segments(ref)),
        uniq: true,
        do: module
  end

  # Every module in lib/ that names the news fetcher, by a call or a bare
  # alias (an `apply/3` on it, a module held in a variable), outside the
  # fetcher itself. Config scripts only key its configuration.
  defp fetcher_callers(refs) do
    fetcher = String.split(@stored_feed_module, ".") |> Enum.map(&String.to_existing_atom/1)

    for {path, module, ref} <- refs,
        String.starts_with?(path, "lib/"),
        module != @stored_feed_module,
        ref_segments(ref) == fetcher,
        uniq: true,
        do: module
  end

  defp ref_segments({:call, {:elixir, segments}, _fun, _args, _line}), do: segments
  defp ref_segments({:alias, segments, _line}), do: segments
  defp ref_segments(_ref), do: []

  defp declared_hosts_by_module do
    Enum.reduce(Path.wildcard("lib/**/*.ex"), %{}, fn path, acc ->
      source = LibSource.read!(path)
      Map.merge(acc, declared_hosts(source, refs(source, path)))
    end)
  end

  # `module => [host | :any] | :computed`: what each `Net.Http.new/1` call's
  # `allowed_hosts:` declares — a literal, or a module attribute holding one.
  defp declared_hosts(source, refs) do
    attributes = source |> LibSource.parse!() |> LibSource.attributes()

    for {_path, module, {:call, {:elixir, [:Portfolixir, :Net, :Http]}, :new, args, _line}} <-
          refs,
        reduce: %{} do
      acc ->
        hosts = args |> allowed_hosts_arg() |> literal_hosts(attributes)
        Map.update(acc, module, hosts, &merge_hosts(&1, hosts))
    end
  end

  defp allowed_hosts_arg([opts]), do: keyword_value(opts, :allowed_hosts)
  defp allowed_hosts_arg(_args), do: :computed

  # A key's value in a literal keyword list, or in `left ++ right` read the
  # way `Keyword.fetch!/2` reads it: the left side's occurrence first.
  defp keyword_value({:++, _, [left, right]}, key) do
    case keyword_value(left, key) do
      :missing -> keyword_value(right, key)
      found -> found
    end
  end

  defp keyword_value(list, key) when is_list(list) do
    if Keyword.keyword?(list), do: Keyword.get(list, key, :missing), else: :computed
  end

  defp keyword_value(_computed, _key), do: :computed

  defp literal_hosts(:any, _attributes), do: [:any]

  defp literal_hosts(list, _attributes) when is_list(list) do
    if Enum.all?(list, &is_binary/1), do: list, else: :computed
  end

  defp literal_hosts({:@, _, [{name, _, context}]}, attributes) when is_atom(context) do
    case Map.fetch(attributes, name) do
      {:ok, value} -> literal_hosts(value, %{})
      :error -> :computed
    end
  end

  defp literal_hosts(_computed, _attributes), do: :computed

  defp merge_hosts(:computed, _hosts), do: :computed
  defp merge_hosts(_hosts, :computed), do: :computed
  defp merge_hosts(left, right), do: Enum.uniq(left ++ right)

  # --- what an adapter's request is built of -------------------------------

  # A source's tree with every module name written out and its pipes as calls.
  defp plain_tree(source),
    do: source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)

  # `{function, name, options, line}` for every call that builds a request, adds
  # to one or encodes a query, `function` being the one it stands in.
  defp request_calls(tree) do
    for {_name, _head, body} = function <- LibSource.defs(tree),
        {{:., _, [{:__aliases__, _, module}, name]}, meta, arguments} <- nodes(body),
        position = options_position(module, name),
        do: {function, name, Enum.at(arguments, position, []), meta[:line]}
  end

  defp options_position([:Portfolixir, :Net, :Http], :new), do: 0
  defp options_position([:Portfolixir, :Net, :Http], :get), do: 1
  defp options_position([:Req], :merge), do: 1
  defp options_position([:URI], :encode_query), do: 0
  defp options_position(_module, _name), do: nil

  # `{headers, offenders}`: the names of the headers a source's requests carry,
  # and each part of a request that is not readable or not an adapter's to add.
  defp request_parts(source, path) do
    if source =~ ~r/\b(?:Http|Req)\b/ and
         not String.ends_with?(path, "lib/portfolixir/net/http.ex") do
      tree = plain_tree(source)
      calls = request_calls(tree)
      requests? = Enum.any?(calls, fn {_, name, _, _} -> name != :encode_query end)

      parts =
        for {function, name, options, line} <- calls,
            requests?,
            part <- parts(name, options, function, tree),
            do: {part, line}

      headers = for {{:header, name}, _line} <- parts, uniq: true, do: name
      offenders = for {{:refused, what}, line} <- parts, do: "#{path}:#{line}: #{what}"

      addressed =
        for name <- address_names(tree), requests?, do: "#{path}: the address's #{name}="

      {headers, offenders ++ addressed}
    else
      {[], []}
    end
  end

  defp parts(:new, options, function, tree) do
    case keyword_value(options, :headers) do
      :missing ->
        []

      headers ->
        for {value, _function} <- SourceValues.of(headers, function, tree),
            element <- if(is_list(value), do: value, else: [value]) do
          case element do
            {name, _value} when is_binary(name) -> {:header, String.downcase(name)}
            other -> {:refused, "an unread header: #{Macro.to_string(other)}"}
          end
        end
    end
  end

  defp parts(:encode_query, query, function, tree), do: query_parts(query, function, tree)

  defp parts(_adds, options, function, tree) do
    if Keyword.keyword?(options) do
      foreign = Enum.uniq(Keyword.keys(options) -- @request_options)

      for(key <- foreign, do: {:refused, "the option #{key}:"}) ++
        query_parts(options[:params], function, tree)
    else
      [{:refused, "options unread: #{Macro.to_string(options)}"}]
    end
  end

  # The parameters of a query: a list or a map whose every name is written out
  # and none of them, nor a name inside one, a credential's.
  defp query_parts(query, function, tree) do
    for {value, _function} <- SourceValues.of(query, function, tree),
        what <- unread_parameters(value) ++ credential_names(value),
        do: {:refused, what}
  end

  defp unread_parameters(nil), do: []
  defp unread_parameters({:%{}, _, parameters}), do: unread_parameters(parameters)

  defp unread_parameters(parameters) do
    for parameter <- List.wrap(parameters),
        not match?({name, _value} when is_atom(name) or is_binary(name), parameter),
        do: "an unread parameter: #{Macro.to_string(parameter)}"
  end

  defp credential_names(parameters) do
    for {name, _value} <- nodes(parameters),
        is_atom(name) or is_binary(name),
        credential?(name),
        do: "the parameter #{name}"
  end

  # The names of a query's parameters in a module's texts that are a credential's.
  defp address_names(tree) do
    for text <- texts(tree),
        [name] <- Regex.scan(~r/(?:\A|[?&])([^?&=#\/\s]+)=/, text, capture: :all_but_first),
        credential?(name),
        uniq: true,
        do: name
  end

  # What a module that computes its allow-list may not do: name a host, or take
  # the list from anything but its own configuration's `allowed_hosts:`.
  defp host_list_violations(source, path, entry) do
    tree = plain_tree(source)

    lists =
      for {function, :new, options, line} <- request_calls(tree),
          hosts = keyword_value(options, :allowed_hosts),
          value <- SourceValues.of(hosts, function, tree),
          not host_list?(value, entry, tree) do
        "#{path}:#{line}: allowed_hosts: may be #{Macro.to_string(elem(value, 0))}"
      end

    named =
      for host <- named_hosts(tree) -- Map.get(entry, :named, []),
          do: "#{path}: names the host #{host}"

    Enum.uniq(lists ++ named)
  end

  defp host_list?({[], _function}, _entry, _tree), do: true

  # The one host of the address about to be read, where the entry says so.
  defp host_list?({[{form, _, _}], _function}, entry, _tree) when form != :|,
    do: entry[:one_host] == true

  defp host_list?({value, function} = result, entry, tree) do
    case value do
      {{:., _, [reader, _get]}, _, [from, source | default]} when source != :allowed_hosts ->
        reader?(reader) and
          Enum.all?(SourceValues.of(from, function, tree), &host_lists?(&1, tree)) and
          Enum.all?(default, &host_list?({&1, function}, entry, tree))

      _value ->
        host_lists?(result, tree)
    end
  end

  # `allowed_hosts:` of the module's own configuration: a list, or lists by source.
  defp host_lists?(
         {{{:., _, [reader, _get]}, _, [from, :allowed_hosts | default]}, function},
         tree
       ) do
    reader?(reader) and Enum.all?(default, &empty?/1) and
      Enum.all?(SourceValues.of(from, function, tree), &own_config?/1)
  end

  defp host_lists?({empty, _function}, _tree), do: empty?(empty)

  defp own_config?(
         {{{:., _, [{:__aliases__, _, [:Application]}, _get]}, _,
           [:portfolixir, {:__MODULE__, _, _} | default]}, _function}
       ),
       do: Enum.all?(default, &empty?/1)

  defp own_config?(_other), do: false

  defp reader?({:__aliases__, _, [module]}), do: module in [:Keyword, :Map]
  defp reader?(module), do: module == Access

  defp empty?([]), do: true
  defp empty?({:%{}, _, []}), do: true
  defp empty?(_value), do: false

  # Host names and addresses among a module's literals.
  defp named_hosts(tree) do
    Enum.filter(
      texts(tree),
      &(&1 =~ ~r/\A(?:[a-z][a-z0-9+.-]*:\/\/|\.?(?:[a-z0-9-]+\.)+[a-z]{2,}(?:[:\/]|\z))/i)
    )
  end

  # A module's strings, the parts of one that is put together and the words of a
  # list among them, its docs left out.
  defp texts(tree) do
    {_tree, texts} =
      Macro.prewalk(tree, [], fn
        {:@, _, [{doc, _, _}]}, texts when doc in [:moduledoc, :doc, :typedoc] -> {nil, texts}
        {:sigil_w, _, [{:<<>>, _, [text]}, _]}, texts -> {nil, String.split(text) ++ texts}
        text, texts when is_binary(text) -> {text, [text | texts]}
        node, texts -> {node, texts}
      end)

    texts
  end

  defp nodes(tree) do
    {_tree, nodes} = Macro.prewalk(tree, [], fn node, nodes -> {node, [node | nodes]} end)
    Enum.reverse(nodes)
  end

  # `hosts_from: :stored_feed` (ADR-0056 B2): the allow-list is the one
  # stored feed's own host, so the source names none; it reads as `:any`
  # and therefore needs the entry's own `any:` reason.
  # Closing act, SEC1: only the fetcher's own entry reads so.
  defp hosts_for(module, declared, entry) do
    case {Map.get(declared, module, []), Map.get(entry, :hosts_from)} do
      {:computed, :config} -> configured_hosts(module)
      {:computed, :stored_feed} when module == @stored_feed_module -> [:any]
      {:computed, :stored_feed} -> :computed
      {hosts, _} -> hosts
    end
  end

  # The hosts `config :portfolixir, <module>, allowed_hosts:` declares in the
  # configuration an instance runs with; config/test.exs holds fakes only.
  defp configured_hosts(module) do
    "config/*.exs"
    |> Path.wildcard()
    |> Enum.reject(&(Path.basename(&1) == "test.exs"))
    |> Enum.map(&(&1 |> File.read!() |> config_hosts() |> Map.get(module, [])))
    |> Enum.reduce([], &merge_hosts/2)
  end

  # `module => [host | :any] | :computed` for every `allowed_hosts:` in a
  # config file: a literal list, `:any`, or a map of such per source.
  defp config_hosts(source) do
    {_ast, found} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk(%{}, fn
        {:config, _, [:portfolixir, {:__aliases__, _, segments}, opts]} = node, acc
        when is_list(opts) ->
          if Keyword.keyword?(opts) and Keyword.has_key?(opts, :allowed_hosts) do
            module = Enum.join(segments, ".")
            hosts = config_value_hosts(opts[:allowed_hosts], any_key(module))
            {node, Map.put(acc, module, hosts)}
          else
            {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp config_value_hosts({:%{}, _, pairs}, any_key) do
    Enum.reduce(pairs, [], fn
      {source, value}, acc when is_atom(source) ->
        merge_hosts(acc, value |> literal_hosts(%{}) |> tag_any(source, any_key))

      _computed, _acc ->
        :computed
    end)
  end

  defp config_value_hosts(value, _any_key), do: literal_hosts(value, %{})

  # Sprint 29 H2, attack lens: in a registered module's map of sources,
  # `:any` stands only under the key its entry names as `any_key:`; under
  # any other key it reads `{:any_under, key}`, which the host test refuses.
  # An unregistered module is left as read: its registration fails first.
  defp any_key(module) do
    case Map.fetch(@adapters, module) do
      {:ok, entry} -> Map.get(entry, :any_key)
      :error -> :unregistered
    end
  end

  defp tag_any(:computed, _source, _any_key), do: :computed
  defp tag_any(hosts, _source, :unregistered), do: hosts

  defp tag_any(hosts, source, any_key) do
    Enum.map(hosts, fn
      :any when source != any_key -> {:any_under, source}
      host -> host
    end)
  end

  # --- environment names ---------------------------------------------------

  defp env_reads do
    elixir = Enum.map(elixir_sources(), &elixir_env_reads(LibSource.read!(&1), &1))
    ts = Enum.map(mcp_sources(), &ts_env_reads(File.read!(&1), &1))

    Enum.reduce(elixir ++ ts, {[], []}, fn {n, c}, {names, computed} ->
      {Enum.uniq(names ++ n), computed ++ c}
    end)
  end

  # `{names, computed}`: every `System.get_env/fetch_env` and `:os.getenv`
  # name a source reads; a name the scan cannot read is `computed`.
  defp elixir_env_reads(source, path) do
    source
    |> refs(path)
    |> Enum.flat_map(fn
      {_p, _m, {:call, {:elixir, [:System]}, fun, args, line}}
      when fun in [:get_env, :fetch_env, :fetch_env!] ->
        [env_name(args, "#{path}:#{line}: System.#{fun}/#{length(args)}")]

      {_p, _m, {:call, {:erlang, :os}, :getenv, args, line}} ->
        [env_name(args, "#{path}:#{line}: :os.getenv/#{length(args)}")]

      _ref ->
        []
    end)
    |> Enum.reduce({[], []}, fn
      {:name, name}, {names, computed} -> {Enum.uniq(names ++ [name]), computed}
      {:computed, where}, {names, computed} -> {names, computed ++ [where]}
    end)
  end

  defp env_name([name | _], _where) when is_binary(name), do: {:name, name}

  defp env_name([{:sigil_c, _, [{:<<>>, _, [name]}, _modifiers]} | _], _where)
       when is_binary(name),
       do: {:name, name}

  defp env_name(_args, where), do: {:computed, where <> " reads a name the scan cannot read"}

  # `{names, computed}` of a TypeScript source: `process.env.NAME` and
  # `process.env["NAME"]` are read; any other use of `process.env` (a
  # computed key, a destructuring, the whole object) is `computed`.
  defp ts_env_reads(source, path) do
    ~r/process\s*\.\s*env\b(?:\s*\.\s*([A-Za-z_][A-Za-z0-9_]*)|\s*\[\s*["']([A-Za-z_][A-Za-z0-9_]*)["']\s*\])?/
    |> Regex.scan(source, return: :index)
    |> Enum.map(fn [{start, _} | groups] ->
      case Enum.find(groups, &match?({s, _} when s >= 0, &1)) do
        {s, l} ->
          {:name, binary_part(source, s, l)}

        nil ->
          {:computed,
           "#{path}:#{line_of(source, start)}: process.env read whole or by a computed key"}
      end
    end)
    |> Enum.reduce({[], []}, fn
      {:name, name}, {names, computed} -> {Enum.uniq(names ++ [name]), computed}
      {:computed, where}, {names, computed} -> {names, computed ++ [where]}
    end)
  end

  # --- the MCP companion ---------------------------------------------------

  defp mcp_sources, do: Enum.sort(Path.wildcard("mcp-server/src/**/*.ts"))

  # The members of Node's `process` a source reads by a plain dotted access.
  defp process_members(source) do
    ~r/\bprocess\s*\.\s*([A-Za-z_$][\w$]*)/
    |> Regex.scan(source, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp relative?(specifier), do: String.starts_with?(specifier, ".")

  # `[{specifier, clause}]` of every static `import ... from` and
  # `export ... from`, and every side-effect `import "..."`.
  defp imports(source) do
    from =
      ~r/^\s*(?:import|export)\s+(?:type\s+)?([^;]*?)\s+from\s+["']([^"']+)["']/ms
      |> Regex.scan(source)
      |> Enum.map(fn [_, clause, spec] -> {spec, clause} end)

    bare =
      ~r/^\s*import\s+["']([^"']+)["']/m
      |> Regex.scan(source)
      |> Enum.map(fn [_, spec] -> {spec, ""} end)

    from ++ bare
  end

  defp import_violations(source, path) do
    static =
      source
      |> imports()
      |> Enum.reject(fn {spec, _clause} -> relative?(spec) end)
      |> Enum.flat_map(fn {spec, clause} ->
        case Map.fetch(@mcp_imports, spec) do
          :error -> ["#{path}: imports \"#{spec}\", which the registry does not list"]
          {:ok, {:all, _reason}} -> []
          {:ok, {names, _reason}} -> restricted_import(spec, clause, names, path)
        end
      end)

    dynamic =
      ~r/\b(import|require)\s*\(/
      |> Regex.scan(source, return: :index)
      |> Enum.map(fn [{start, _} | _] ->
        "#{path}:#{line_of(source, start)}: a dynamic import or require the scan cannot read"
      end)

    static ++ dynamic ++ unimported_module_violations(source, path)
  end

  # A module taken with no import statement (R-146). Node's `process` global
  # hands out every built-in module (`getBuiltinModule`, `binding`,
  # `dlopen`), so the companion reads `process` by a plain dotted access to a
  # registered member and in no other way.
  @unimported_module_forms [
    {~r/\bprocess\s*(?:\[|\?\.|!|\bas\b)/, "process is indexed or cast, not read by a member"},
    {~r/(?:[=(,:\[]|\breturn)\s*process\b(?!\s*[.\w])/, "process is handed on as a value"},
    {~r/\.\s*process\b|["'`]process["'`]/, "process is reached through another object"},
    {~r/\b(?:getBuiltinModule|_linkedBinding|dlopen|createRequire)\b/,
     "a loader that takes a module without an import"},
    {~r/\.\s*binding\b|\[\s*["'`]binding["'`]\s*\]/,
     "a member named binding, which on process loads an internal module"},
    {~r/\beval\s*\(|\bnew\s+Function\b|\bFunction\s*\(/,
     "code built at run time, which the scan cannot read"}
  ]

  defp unimported_module_violations(source, path) do
    members =
      ~r/\bprocess\s*\.\s*([A-Za-z_$][\w$]*)/
      |> Regex.scan(source, return: :index)
      |> Enum.flat_map(fn [{start, _}, {at, length}] ->
        member = binary_part(source, at, length)

        if Map.has_key?(@mcp_process_members, member),
          do: [],
          else: ["#{path}:#{line_of(source, start)}: process.#{member} is not registered"]
      end)

    forms =
      for {pattern, what} <- @unimported_module_forms,
          [{start, length} | _] <- Regex.scan(pattern, source, return: :index) do
        "#{path}:#{line_of(source, start)}: #{what}: " <>
          String.trim(binary_part(source, start, length))
      end

    members ++ forms
  end

  # A module registered for some of its names: only a braced list of those.
  defp restricted_import(spec, clause, names, path) do
    case Regex.run(~r/^\{(.*)\}$/s, String.trim(clause)) do
      [_, inner] ->
        inner
        |> String.split(",", trim: true)
        |> Enum.map(&(&1 |> String.trim() |> String.replace_prefix("type ", "")))
        |> Enum.map(&(&1 |> String.split(~r/\s+as\s+/) |> hd()))
        |> Enum.reject(&(&1 == "" or &1 in names))
        |> Enum.map(&"#{path}: \"#{spec}\" name #{&1} is not registered")

      nil ->
        ["#{path}: \"#{spec}\" default or namespace import: #{String.trim(clause)}"]
    end
  end

  # Egress the companion could open without an import: the global fetch
  # outside the API client's one binding, the other network globals, and the
  # global object, which hands out each of them by a computed name. In the
  # API client, fetch is called at one site, with the base plus a path.
  defp egress_violations(source, path) do
    client? = Path.basename(path) == "api-client.ts"

    stripped = if client?, do: without_binding(source), else: source

    globals =
      ~r/\b(fetch|WebSocket|EventSource|XMLHttpRequest|sendBeacon|globalThis)\b|\bglobal\s*[.\[]/
      |> Regex.scan(stripped, return: :index)
      |> Enum.map(fn [{start, length} | _] ->
        "#{path}:#{line_of(stripped, start)}: #{binary_part(stripped, start, length)}"
      end)

    globals ++
      agent_violations(source, path) ++
      if(client?, do: client_violations(source, path), else: [])
  end

  # The one place the companion takes the global fetch, or a test's in its
  # stead. Each line stands once: a second one is another fetch.
  @fetch_binding [
    "fetch?: FetchLike;",
    "const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);"
  ]

  defp without_binding(source),
    do: Enum.reduce(@fetch_binding, source, &String.replace(&2, &1, "", global: false))

  # Node's global agent is registered for one read (N-09): api-proxy.ts looks
  # at its options to see whether Node's environment proxy is on. Named in
  # another file, or on any line but its import and that read, it would be an
  # outbound client in the companion's hands.
  @agent_read [
    ~s(import { globalAgent } from "node:http";),
    "export function runtimeEnvProxy(agent: { options?: unknown } = " <>
      "globalAgent as { options?: unknown }): boolean {"
  ]

  defp agent_violations(source, path) do
    lines =
      source
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.filter(&(&1 =~ ~r/\bglobalAgent\b/))

    cond do
      lines == [] ->
        []

      Path.basename(path) != "api-proxy.ts" ->
        ["#{path}: names Node's global agent, which only api-proxy.ts reads"]

      true ->
        for line <- lines, line not in @agent_read do
          "#{path}: Node's global agent beyond its one read: #{line}"
        end
    end
  end

  defp client_violations(source, path) do
    uses = Regex.scan(~r/\bfetchImpl\b(?:\(([^,)]+))?/, without_binding(source))

    sites_ok =
      case uses do
        [[_, "`${baseUrl}${path}`"]] ->
          []

        _other ->
          ["#{path}: fetchImpl is used other than in one call with `${baseUrl}${path}`"]
      end

    base_ok =
      if source =~ ~r/const baseUrl = options\.baseUrl\b/,
        do: [],
        else: ["#{path}: the base is not the configured options.baseUrl"]

    sites_ok ++ base_ok
  end

  # The companion builds its one API client once, from
  # PORTFOLIXIR_API_BASE_URL, whose default is loopback.
  defp construction_violations(sources) do
    calls =
      for {path, source} <- sources,
          [_, arg] <- Regex.scan(~r/(?<!function )\bcreateApiClient\s*\(([^)]*)\)/, source),
          do: {path, source, arg}

    case calls do
      [{path, source, arg}] ->
        with [_, base] <- Regex.run(~r/^\s*\{\s*baseUrl:\s*([A-Za-z_]+)\b/, arg),
             [_, default] <-
               Regex.run(
                 ~r/const #{base} = process\.env\.PORTFOLIXIR_API_BASE_URL \?\? "([^"]+)"/,
                 source
               ),
             true <- URI.parse(default).host in ["127.0.0.1", "localhost", "[::1]", "::1"] do
          []
        else
          _other ->
            [
              "#{path}: the API client's base is not PORTFOLIXIR_API_BASE_URL with a loopback default"
            ]
        end

      other ->
        ["the API client is built #{length(other)} times; the companion builds it once"]
    end
  end

  # `{calls, offenders, helpers}` of tools.ts: each `client.request(...)`
  # path starts with `/api/v1/`, directly or through a registered helper.
  defp tool_path_violations(source) do
    count = length(Regex.scan(~r/\bclient\.request\(/, source))

    parsed =
      Regex.scan(
        ~r/\bclient\.request\(\s*"[A-Z]+"\s*,\s*(withQuery\(\s*|([A-Za-z_]+)\(|)(.{0,12})/s,
        source
      )

    {offenders, helpers} =
      Enum.reduce(parsed, {[], []}, fn [whole, wrapper, helper, start], {offenders, helpers} ->
        cond do
          wrapper =~ "withQuery" and api_path?(start) and
              helper_keeps_prefix?(source, "withQuery") ->
            {offenders, helpers ++ ["withQuery"]}

          wrapper == "" and api_path?(start) ->
            {offenders, helpers}

          helper != "" and helper_keeps_prefix?(source, helper) ->
            {offenders, helpers ++ [helper]}

          true ->
            {offenders ++ [String.trim(whole)], helpers}
        end
      end)

    unparsed =
      if length(parsed) == count, do: [], else: ["#{count - length(parsed)} unreadable calls"]

    {count, offenders ++ unparsed, Enum.uniq(helpers)}
  end

  defp api_path?(start), do: String.starts_with?(start, ["\"/api/v1/", "`/api/v1/"])

  # A helper keeps the prefix when its body builds the path from a literal
  # `/api/v1/` start (`riskPath`) or hands its own `path` argument back
  # (`withQuery`).
  defp helper_keeps_prefix?(source, helper) do
    case Regex.run(~r/function #{helper}\(([^)]*)\)[^{]*\{(.*?)\n\}/s, source) do
      [_, _params, body] ->
        body =~ ~r/const path = [`"]\/api\/v1\// or
          body =~ ~r/return query === "" \? path : `\$\{path\}\?\$\{query\}`;/

      nil ->
        false
    end
  end

  defp line_of(source, offset),
    do: source |> binary_part(0, offset) |> String.split("\n") |> length()
end
