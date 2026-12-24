defmodule Portfolixir.ReleaseConfigTest do
  # The configuration a release boots with (Portfolixir.BootConfig): config.exs,
  # prod.exs and runtime.exs as one. What a value may be, and what it is read
  # as, is
  # runtime_config_test.exs's subject; here a variable reaches its setting and
  # a refusal stops the boot.
  #
  # async: false -- the variables belong to the whole VM.
  use ExUnit.Case, async: false

  import Portfolixir.ScratchDir, only: [scratch_dir!: 1]

  alias Ecto.Repo.Supervisor, as: RepoSupervisor
  alias Portfolixir.BootConfig
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.SecuritySearch
  alias Portfolixir.ComposeFile
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.RuntimeConfig

  @endpoint PortfolixirWeb.Endpoint
  @host_guard PortfolixirWeb.HostGuard
  @fetcher Portfolixir.News.Fetcher
  @esplora Portfolixir.Chains.Esplora

  @key String.duplicate("s7Kd", 16)
  @password String.duplicate("w5Xb", 8)
  @url "postgres://portfolixir:#{@password}@db.example/portfolixir_prod"
  @token String.duplicate("t3Zx", 12)
  @script_token String.duplicate("r4Yv", 12)
  # 44 characters ending in "=", what `openssl rand -base64 32` prints.
  @padded_token Base.encode64(for i <- 1..32, into: <<>>, do: <<rem(i * 37 + 11, 256)>>)

  # What a release reads and does without.
  @optional ~w(
    DATABASE_SSL DATABASE_SSL_CA_FILE PHX_BIND_ALL PHX_FORCE_SSL POOL_SIZE PORT
    PORTFOLIXIR_ALLOWED_HOSTS PORTFOLIXIR_API_PRINCIPAL PORTFOLIXIR_API_TOKENS
    PORTFOLIXIR_BACKGROUND_FETCH PORTFOLIXIR_BITCOIN_ESPLORA_URL
    PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS PORTFOLIXIR_LOGO_DIR
    PORTFOLIXIR_NEWS_USER_AGENT PORTFOLIXIR_TRUSTED_PROXIES
  )

  # User story (ADR-0045 §2, #758, #759, #771; E25 S1, S2 and S7; ADR-0056 §5;
  # ADR-0059 §3; security review 2026-10-12, K03):
  # As the operator who configures a release through its environment,
  # I want each variable to reach the setting it is for, and a safe setting
  # where I leave it out,
  # so that what the deployment guide says of a variable is what the instance
  # does.
  test "each variable reaches the setting it is for" do
    rows = [
      # Nothing optional set.
      {%{}, [@endpoint, :server], true},
      {%{}, [@endpoint, :cache_static_manifest], "priv/static/cache_manifest.json"},
      {%{}, [@endpoint, :http, :ip], {127, 0, 0, 1}},
      {%{}, [@endpoint, :http, :port], 4000},
      {%{}, [@endpoint, :https], nil},
      {%{}, [@host_guard, :hosts], ["portfolixir.example", "localhost", "127.0.0.1"]},
      {%{}, [:force_ssl], false},
      {%{}, [:trusted_proxies], []},
      {%{}, [:api_tokens], [{nil, @token}]},
      {%{}, [Portfolixir.Catalog.LogoStore, :storage_dir], nil},
      {%{}, [@fetcher, :user_agent], nil},
      {%{}, [@esplora, :own_url], nil},
      {%{}, [Portfolixir.Repo, :pool_size], 10},
      # Each variable.
      {%{"PHX_HOST" => "nas.example"}, [@endpoint, :url, :host], "nas.example"},
      {%{"PHX_HOST" => "nas.example"}, [@host_guard, :hosts],
       ["nas.example", "localhost", "127.0.0.1"]},
      {%{"PORTFOLIXIR_ALLOWED_HOSTS" => "proxy.example"}, [@host_guard, :hosts],
       ["portfolixir.example", "localhost", "127.0.0.1", "proxy.example"]},
      # The socket accepts the names the Host guard does.
      {%{"PORTFOLIXIR_ALLOWED_HOSTS" => "proxy.example"}, [@endpoint, :check_origin],
       ["//portfolixir.example", "//localhost", "//127.0.0.1", "//proxy.example"]},
      {%{"PHX_BIND_ALL" => "true"}, [@endpoint, :http, :ip], {0, 0, 0, 0}},
      {%{"PHX_BIND_ALL" => "true"}, [@endpoint, :https], nil},
      {%{"PHX_BIND_ALL" => "false"}, [@endpoint, :http, :ip], {127, 0, 0, 1}},
      {%{"PHX_BIND_ALL" => "every"}, [@endpoint, :http, :ip], {127, 0, 0, 1}},
      {%{"PORT" => "4100"}, [@endpoint, :http, :port], 4100},
      {%{"SECRET_KEY_BASE" => @key}, [@endpoint, :secret_key_base], @key},
      {%{"SECRET_KEY_BASE" => @key}, [@endpoint, :live_view, :signing_salt],
       RuntimeConfig.derived_salt(@key, "live_view")},
      {%{"PHX_FORCE_SSL" => "true", "PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS" => "app"},
       [:force_ssl],
       [
         rewrite_on: [:x_forwarded_proto],
         hsts: true,
         exclude: ["localhost", "127.0.0.1", "app"]
       ]},
      {%{"PORTFOLIXIR_TRUSTED_PROXIES" => "172.18.0.1"}, [:trusted_proxies],
       [{{172, 18, 0, 1}, 32}]},
      {%{
         "PORTFOLIXIR_API_TOKEN" => @token,
         "PORTFOLIXIR_API_PRINCIPAL" => "mcp",
         "PORTFOLIXIR_API_TOKENS" => "script=#{@script_token}"
       }, [:api_tokens], [{"script", @script_token}, {"mcp", @token}]},
      {%{"PORTFOLIXIR_LOGO_DIR" => " /srv/logos "}, [Portfolixir.Catalog.LogoStore, :storage_dir],
       "/srv/logos"},
      {%{"PORTFOLIXIR_NEWS_USER_AGENT" => "Example Operator ops@example.com"},
       [@fetcher, :user_agent], "Example Operator ops@example.com"},
      {%{"PORTFOLIXIR_BITCOIN_ESPLORA_URL" => "https://node.example.com/api"},
       [@esplora, :own_url], "https://node.example.com/api"},
      {%{"DATABASE_URL" => @url}, [Portfolixir.Repo, :url], @url},
      {%{"DATABASE_URL" => @url <> "?sslmode=require"}, [Portfolixir.Repo, :url], @url},
      {%{"POOL_SIZE" => "5"}, [Portfolixir.Repo, :pool_size], 5}
    ]

    # Each {set, setting, expected, read}.
    wrong =
      rows
      |> Enum.map(fn {set, setting, expected} ->
        {set, setting, expected, get_in(release!(set), setting)}
      end)
      |> Enum.reject(fn {_set, _setting, expected, read} -> read == expected end)

    assert wrong == []
  end

  # User story (security review 2026-10-12, K03):
  # As an operator whose release reaches its database across a network,
  # I want the connection to have the TLS my variables ask for, and nothing
  # beside it,
  # so that what the Repo is started with is what I wrote down.
  #
  # Acceptance criteria:
  # - `ssl: true` is Postgrex's verifying default, a CA file replaces the trust
  #   store alone, and a contradiction stops the boot.
  test "a release connects to its database with the TLS its variables ask for" do
    ca = Path.join(scratch_dir!("database-ca"), "ca.pem")
    File.write!(ca, "synthetic")

    for {name, env, ssl} <- [
          {"nothing asks for TLS", %{}, false},
          {"off", %{"DATABASE_SSL" => "off"}, false},
          {"on", %{"DATABASE_SSL" => "true"}, true},
          {"the URL asks", %{"DATABASE_URL" => @url <> "?sslmode=verify-full"}, true},
          {"the URL asks for TLS alone", %{"DATABASE_URL" => @url <> "?sslmode=require"}, true},
          {"a private CA", %{"DATABASE_SSL" => "on", "DATABASE_SSL_CA_FILE" => ca},
           [cacertfile: ca]}
        ] do
      # As Ecto reads the Repo's options at its start, the URL's own over them.
      {:ok, options} =
        RepoSupervisor.init_config(
          :runtime,
          Portfolixir.Repo,
          :portfolixir,
          release!(env)[Portfolixir.Repo]
        )

      assert {options[:hostname], options[:ssl], options[:ssl_opts]} == {"db.example", ssl, nil},
             name
    end

    contradiction = %{"DATABASE_URL" => @url <> "?ssl=false", "DATABASE_SSL" => "true"}
    assert refusal(fn -> release!(contradiction) end) =~ "DATABASE_SSL turns it on"
  end

  # User story (ADR-0056 §5; ADR-0059 §3):
  # As the operator who runs an own Esplora instance and names a contact to
  # the SEC,
  # I want both read under `mix phx.server` as in a release, and never by the
  # test suite,
  # so that a test run on my machine never sends my contact or asks my node.
  test "development reads the news user agent and the Esplora URL, the test suite neither" do
    set = %{
      # Set, so that development generates no key file for this read.
      "SECRET_KEY_BASE" => @key,
      "PORTFOLIXIR_NEWS_USER_AGENT" => "Example Operator ops@example.com",
      "PORTFOLIXIR_BITCOIN_ESPLORA_URL" => "https://node.example.com/api"
    }

    runtime_for_tests =
      BootConfig.with_env(set, fn ->
        Config.Reader.read!("config/runtime.exs", env: :test, target: :host)
      end)

    for {name, config, expected} <- [
          {"development", BootConfig.source_run!(set),
           {"Example Operator ops@example.com", "https://node.example.com/api"}},
          {"the test suite", runtime_for_tests[:portfolixir], {nil, nil}}
        ] do
      assert {config[@fetcher][:user_agent], config[@esplora][:own_url]} == expected, name
    end
  end

  # User story (E25 S1, F67; security review 2026-10-12, H18, H22, H72, K03):
  # As the operator whose boot log is kept and may be shared,
  # I want a release that lacks a required variable, or holds a value it cannot
  # run with, to stop with the variable's name and without its value,
  # so that a forgotten replacement is reported instead of run, and no secret
  # lands in the log.
  test "a release refuses to boot naming the variable, never its value" do
    placeholder = "SECRET_KEY_BASE is a placeholder or a value committed in the repository"

    committed_keys = [
      Config.Reader.read!("config/test.exs", env: :test)[:portfolixir][@endpoint][
        :secret_key_base
      ],
      # What config/dev.exs held until N-01.
      "dev_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions"
    ]

    padded = &String.pad_trailing(&1, 64, "x")
    placeholders = ~w(replace-with-openssl-rand-base64-48 changeme secret example)

    keys =
      for key <- Enum.map(placeholders, padded) ++ committed_keys,
          do: {"the signing key #{key}", %{"SECRET_KEY_BASE" => key}, placeholder, key}

    # A password that is not percent-encoded, as a URL reads it.
    passwords =
      for {password, named} <- [
            {"SyntheticPw/With+Slash=", "names no single database"},
            {"SyntheticPw#Hash", "names no single database"},
            {"SyntheticPw?Query", "names no single database"},
            {"SyntheticPw%zzBad", "holds a user or password that is not percent-encoded"}
          ] do
        url = "postgres://portfolixir:#{password}@db:5432/portfolixir_prod"

        {"the database password #{password}", %{"DATABASE_URL" => url}, "DATABASE_URL #{named}",
         "SyntheticPw"}
      end

    rows = [
      # {what is wrong, the environment, what the boot prints, what it never does}
      {"no signing key", %{"SECRET_KEY_BASE" => nil}, "SECRET_KEY_BASE is required", nil},
      {"a signing key one byte short", %{"SECRET_KEY_BASE" => binary_part(@key, 0, 63)},
       "SECRET_KEY_BASE must be at least 64 bytes (got 63)", binary_part(@key, 0, 63)},
      {"no host name", %{"PHX_HOST" => nil}, "PHX_HOST", nil},
      {"no API token", %{"PORTFOLIXIR_API_TOKEN" => nil}, "PORTFOLIXIR_API_TOKEN", nil},
      {"a token without its name", %{"PORTFOLIXIR_API_TOKENS" => @padded_token},
       "PORTFOLIXIR_API_TOKENS entry 1", String.trim_trailing(@padded_token, "=")},
      {"no database URL", %{"DATABASE_URL" => nil}, "DATABASE_URL is required", nil},
      {"a short database password",
       %{"DATABASE_URL" => "postgres://portfolixir:Short-Pw-1234@db:5432/portfolixir_prod"},
       "POSTGRES_PASSWORD", "Short-Pw-1234"}
    ]

    for {wrong, set, named, secret} <- rows ++ keys ++ passwords do
      printed = refusal(fn -> release!(set) end)
      assert printed =~ named, "#{wrong}: #{printed}"
      if secret, do: refute(printed =~ secret, "#{wrong}: #{printed}")
    end
  end

  # User story (#1026, Sprint 18 C5, decided by the plan's D-7):
  # As an operator who wants the instance to call out only when asked,
  # I want PORTFOLIXIR_BACKGROUND_FETCH=off to leave the release's scheduled
  # fetches off, as it already does in development,
  # so that the instance calls out only when someone asks it to.
  #
  # Acceptance criteria:
  # - With the switch off, a release boots with logo discovery, the quote sync
  #   and the FX sync off.
  # - Unset, on, or unreadable, it leaves the three as config/prod.exs sets
  #   them: on.
  test "the background-fetch switch only turns the release's own fetches off" do
    for {word, fetches} <- [
          {"off", {false, false, false}},
          {" NO ", {false, false, false}},
          {nil, {true, true, true}},
          {"on", {true, true, true}},
          {"disabled", {true, true, true}}
        ] do
      config = release!(%{"PORTFOLIXIR_BACKGROUND_FETCH" => word})
      assert fetches(config) == fetches, inspect(word)
    end
  end

  # User story (ADR-0005; ADR-0007):
  # As an operator who looks a share, a fund or a coin up by its name,
  # I want a release to ask Portfolio Performance and CoinGecko for it, Yahoo
  # for the prices of either and the European Central Bank for exchange rates,
  # so that each is found, has its full daily history and is valued in my
  # currency without my naming a source.
  #
  # config/test.exs puts the suite's own providers in their place, so no other
  # test meets these.
  test "a release asks the providers the decisions name" do
    config = release!(%{})

    assert config[SecuritySearch][:providers] ==
             [SecuritySearch.PortfolioPerformance, SecuritySearch.CoinGecko]

    assert config[QuoteSync][:adapter_for] ==
             %{"portfolio_performance" => QuoteSync.Yahoo, "coingecko" => QuoteSync.Yahoo}

    assert config[RateSync][:provider] == RateSync.Ecb
  end

  # User story (E25 S2, F66; #382; #1026):
  # As an operator reading my container's log behind my reverse proxy,
  # I want the release to log at info, to leave the HTTPS redirect to
  # PHX_FORCE_SSL, and to fetch quotes, rates and logos by itself,
  # so that no query, form or session content (my figures among them) reaches
  # the log, an instance without TLS answers, and its charts stay current.
  test "prod.exs logs at info, forces no HTTPS and fetches in the background" do
    prod = Config.Reader.read!("config/prod.exs", env: :prod)

    assert prod[:logger][:level] == :info
    assert prod[:portfolixir][:force_ssl] == false
    assert fetches(prod[:portfolixir]) == {true, true, true}
  end

  # User story (ADR-0045 §2; E25 S7, F23 and G26; security review 2026-10-12,
  # H18):
  # As the operator who copies .env.example for the Compose deployment,
  # I want the stack to start once I have set its secrets, answer under the
  # name its companion calls it by, and never run on a value the example ships,
  # so that the first `docker compose up` works and no instance runs on a
  # string printed in the repository.
  test "a release boots on Compose's environment, and on no secret .env.example ships" do
    shipped = ".env.example" |> File.read!() |> ComposeFile.dotenv()

    ready =
      Map.merge(shipped, %{
        "POSTGRES_PASSWORD" => @password,
        "SECRET_KEY_BASE" => @key,
        "PORTFOLIXIR_API_TOKEN" => @token
      })

    config = boot_in_compose(ready)
    assert config[@host_guard][:hosts] == ["localhost", "127.0.0.1", "app"]
    assert config[@endpoint][:http][:ip] == {0, 0, 0, 0}
    assert config[:api_tokens] == [{"mcp", @token}]

    assert config[Portfolixir.Repo][:url] ==
             "postgres://portfolixir:#{@password}@db:5432/portfolixir_prod"

    # The companion calls the app over plain HTTP as "app".
    secured = boot_in_compose(Map.put(ready, "PHX_FORCE_SSL", "true"))
    assert "app" in secured[:force_ssl][:exclude]

    for {name, refusal} <- [
          {"POSTGRES_PASSWORD", "docker compose: set POSTGRES_PASSWORD in .env"},
          {"SECRET_KEY_BASE", "SECRET_KEY_BASE must be"},
          {"PORTFOLIXIR_API_TOKEN", "PORTFOLIXIR_API_TOKEN is a placeholder"}
        ] do
      as_shipped = Map.put(ready, name, shipped[name])
      assert refusal(fn -> boot_in_compose(as_shipped) end) =~ refusal, name
    end
  end

  # What a release prints when config/runtime.exs raises (Config.Provider's
  # run_providers/2): the error with its stack trace.
  defp refusal(boot) do
    boot.()
    "the release booted"
  rescue
    error -> Exception.format(:error, error, __STACKTRACE__)
  end

  defp fetches(config) do
    {config[:enable_logo_discovery], config[QuoteSync][:enabled?], config[RateSync][:enabled?]}
  end

  # A release whose environment holds `set` and what no release boots without.
  defp release!(set),
    do: @optional |> Map.from_keys(nil) |> Map.merge(set) |> BootConfig.release!()

  # The release with nothing in its environment but what docker-compose.yml
  # hands the app service, its variables taken from `dotenv`.
  defp boot_in_compose(dotenv) do
    app = ComposeFile.read!("docker-compose.yml")["services"]["app"]

    handed =
      Map.new(ComposeFile.environment(app, dotenv), fn
        {_name, {:required, message}} -> raise "docker compose: #{message}"
        variable -> variable
      end)

    BootConfig.release_env()
    |> Map.new(fn {name, _value} -> {name, nil} end)
    |> Map.merge(handed)
    |> release!()
  end
end
