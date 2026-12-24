bind_all_http = String.downcase(System.get_env("PHX_BIND_ALL", "false"))
server_enabled = String.downcase(System.get_env("PHX_SERVER", "false")) in ["1", "true", "yes"]

import Config

config :portfolixir, Portfolixir.Repo,
  database: System.get_env("DATABASE_NAME", "portfolixir_test"),
  username: System.get_env("DATABASE_USER", "postgres"),
  password: System.get_env("DATABASE_PASSWORD", "postgres"),
  hostname: System.get_env("DATABASE_HOST", "127.0.0.1"),
  port: String.to_integer(System.get_env("DATABASE_PORT", "5432")),
  # One collation for every test database, on every machine (Sprint 31 M3,
  # #1475): a test passed in C.UTF-8 locally and failed in CI's en_US.utf8.
  # Every path that creates one runs `mix ecto.create` with this config (CI,
  # the SessionStart hook, scripts/worktree.sh --db, the scratch databases);
  # template0, because PostgreSQL refuses another collation for a copy of
  # template1. test/invariants/test_database_collation_test.exs checks it.
  lc_collate: "C.UTF-8",
  lc_ctype: "C.UTF-8",
  template: "template0",
  pool: Ecto.Adapters.SQL.Sandbox,
  # One connection per concurrent test case: ExUnit runs up to twice the
  # schedulers' cases at once, and a smaller pool leaves a long test holding
  # a connection while a queued case's sandbox checkout is dropped.
  pool_size: System.schedulers_online() * 2,
  # The reads a page starts side by side share its test's one connection, so
  # they queue for it by construction, which they do nowhere else. The pool's
  # own limits (a tenth of a second, looked at once a second) then dropped a
  # read behind a slow one, and the page showed a failed read: seen in CI on
  # a dashboard's performance section. 20 seconds here, twice the target.
  queue_target: 10_000

# Preloads run on the calling process: under the sandbox a test has one
# connection, which parallel preload tasks could only queue for (#1018).
config :portfolixir, :preload_in_parallel, false

config :portfolixir, PortfolixirWeb.Endpoint,
  url: [host: System.get_env("PHX_HOST", "localhost"), port: 4002],
  http: [
    ip: if(bind_all_http in ["1", "true", "yes"], do: {0, 0, 0, 0}, else: {127, 0, 0, 1}),
    port: 4002
  ],
  secret_key_base:
    "test_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions",
  server: server_enabled

# Plug.Test builds every conn with host "www.example.com" (#758).
config :portfolixir, PortfolixirWeb.HostGuard,
  hosts: ["www.example.com", "localhost", "127.0.0.1"]

config :logger, level: :warning

config :phoenix, :plug_init_mode, :runtime

config :portfolixir, :api_token, "test-api-token"

# The performance memo (ADR-0032) is OFF in tests by default. Two reasons: a
# process-global memo would leak results across sandboxed tests, and ADR-0032
# §7.3 requires the whole suite to pass with the cache off — which is what
# makes "dropping it changes only latency" a checked claim. The cache's own
# tests switch it on for their duration.
config :portfolixir, Portfolixir.Derived, enabled?: false
config :portfolixir, Portfolixir.Portfolios.Performance.Warmup, enabled?: false
config :portfolixir, Portfolixir.Derived.Refresher, enabled?: false
config :portfolixir, Portfolixir.Derived.PostCommit, enabled?: false

# The search kills a provider task at timeout_ms + 500. No test relies on
# that kill (a test of the timeout passes its own), so the budget is a cap,
# not a delay: at 1000 a loaded machine killed a provider still parsing its
# stubbed payload, and the search answered no hits (SecuritySearchTest, the
# same class as #1268).
config :portfolixir, Portfolixir.Catalog.SecuritySearch,
  providers: [Portfolixir.Catalog.SecuritySearch.Fake],
  timeout_ms: 10_000

config :portfolixir, Portfolixir.Catalog.QuoteSync,
  enabled?: false,
  interval_ms: 60_000,
  adapter_for: %{}

config :portfolixir, Portfolixir.Fx.RateSync,
  enabled?: false,
  interval_ms: 60_000,
  provider: Portfolixir.Fx.RateSync.Fake

# Each test seeds the built-in classification trees within its own sandbox
# transaction when it needs them; a global boot seed would pollute tests that
# assert a clean slate (#529).
config :portfolixir, :seed_builtins_on_boot, false
# Sprint 32 S3: the starter dashboards are seeded by each test that needs
# them, in its own sandbox (Portfolixir.Dashboards.Starters).
config :portfolixir, :seed_starters_on_boot, false

# The boot reconciliation of stored logos with the logo directory (#933)
# would run as a task outside any test's sandbox; tests start it, or call
# LogoStore.reconcile_missing_files/1, with a directory of their own.
config :portfolixir, :reconcile_logos_on_boot, false

# The boot's report of a stored rate that is not positive (K06) reads the
# database outside any test's sandbox ownership; its test calls it directly.
config :portfolixir, :report_non_positive_rates_on_boot, false

# Logo discovery is gated off in tests so create_security/1 doesn't make
# outbound HTTP calls. Tests that need it call LogoLookup.run/2 directly
# with a Req plug stub.
config :portfolixir, :enable_logo_discovery, false

# The URL policy (#762) resolves through a fake so no test touches DNS, and
# the discovery sources are confined to the fake hosts the stubs answer for.
config :portfolixir, Portfolixir.Net.UrlPolicy,
  resolver: {Portfolixir.Net.FakeResolver, :resolve, []}

config :portfolixir, Portfolixir.Catalog.LogoStore,
  allowed_hosts: %{
    coingecko: ["coingecko"],
    wikipedia: ["wikipedia", "example.test"],
    companieslogo: ["logos"],
    manual: :any
  }

# Drain immediately and never auto-rescan in tests, so the discovery suite is
# fast and deterministic (the queue is driven explicitly).
config :portfolixir, :logo_discovery_drain_ms, 0
config :portfolixir, :logo_discovery_refresh_ms, 0

# A phx-change form without an id cannot recover its contents after a
# disconnect (issue 653), and the warning flood made CI failures scroll out
# of the retrievable log window. Raise so the next one fails the build.
config :phoenix_live_view, :test_warnings, missing_form_id: :raise

# The one request option a provider adapter takes from its caller (#1356):
# a test's `plug:` stub, passed as `req: [plug: ...]` to the Yahoo, ECB and
# logo adapters (`Portfolixir.Net.TestPlug`). No other configuration sets it,
# so outside the tests a caller's plug is refused like every other option.
config :portfolixir, Portfolixir.Net.TestPlug, allow: true

# The news fetcher's adapter in tests (ADR-0056 §5): the one plug the fetcher
# merges (closing act, SEC1). It answers with the test's own stub
# (`Portfolixir.NewsFixtures.serve/1`) and every request no test stubbed as a
# refused connection, so no fetch in the suite opens a socket.
config :portfolixir, Portfolixir.News.Fetcher, plug: Portfolixir.News.NoNetwork

# The chain source's adapter in tests (ADR-0059 §10): the one plug it merges.
# It answers with the test's own stub (`Portfolixir.EsploraFixtures.serve/1`)
# and every request no test stubbed as a refused connection, so no read in
# the suite opens a socket.
config :portfolixir, Portfolixir.Chains.Esplora, plug: Portfolixir.Chains.NoNetwork
