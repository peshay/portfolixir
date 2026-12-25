defmodule Portfolixir.RuntimeConfigTest do
  # What each variable's value is read as, refused for or warned about. That a
  # release and development hand their variables to these functions is
  # release_config_test.exs's and dev_config_test.exs's subject, that the
  # warnings reach the log application_boot_warnings_test.exs's.
  use ExUnit.Case, async: true

  import Portfolixir.ScratchDir, only: [scratch_dir!: 1]

  alias Portfolixir.RuntimeConfig

  @any {0, 0, 0, 0}
  @any6 {0, 0, 0, 0, 0, 0, 0, 0}
  @loopback {127, 0, 0, 1}
  @loopback6 {0, 0, 0, 0, 0, 0, 0, 1}
  @url "postgres://portfolixir:0123abcd@db.example.net:5432/portfolixir_prod"

  # User story (ADR-0045 §2, #758; security review 2026-10-12, H06):
  # As an operator who writes a switch the way Docker, systemd and many
  # guides write it,
  # I want every boolean switch to read one vocabulary, and each to keep its
  # safe default for any other word,
  # so that a switch I believe is on is never silently off, and an instance is
  # reachable only from its own machine until I open it deliberately.
  #
  # Acceptance criteria:
  # - 1, true, yes, on are true and 0, false, no, off are false, trimmed and in
  #   any case; unset or blank is the default; anything else is an error.
  # - PHX_FORCE_SSL, PHX_BIND_ALL and DATABASE_SSL are off, and the background
  #   fetch is on, unless the word says otherwise.
  test "every switch reads one vocabulary and keeps its default for any other word" do
    for {words, read, off_by_default, on_by_default} <- [
          {["1", "true", "TRUE", "yes", " on ", "On"], {:ok, true}, true, true},
          {["0", "false", "No", "OFF "], {:ok, false}, false, false},
          {[nil, "", "  "], {:ok, :default}, false, true},
          {["enabled", "disabled", "require"], :error, false, true}
        ],
        word <- words do
      assert RuntimeConfig.switch(word, :default) ==
               if(read == :error, do: {:error, word}, else: read)

      assert %{
               force_ssl: RuntimeConfig.force_ssl_opts(word, nil) != false,
               bind_all: RuntimeConfig.bind_ip(word) == @any,
               database_ssl: RuntimeConfig.database_options!(@url, word, nil)[:ssl],
               background_fetch: RuntimeConfig.background_fetch?(word)
             } == %{
               force_ssl: off_by_default,
               bind_all: off_by_default,
               database_ssl: off_by_default,
               background_fetch: on_by_default
             },
             inspect(word)
    end

    assert RuntimeConfig.bind_ip(nil) == @loopback
  end

  # User story (security review 2026-10-12, H06):
  # As an operator who relies on a switch that protects the instance,
  # I want a word it does not read named with the state it is read as,
  # so that I learn that it is not in force.
  test "an unreadable protective switch is named with its value and state" do
    for {name, value, state} <- [
          {"PHX_FORCE_SSL", "enabled", "read as off"},
          {"DATABASE_SSL", "require", "read as off"},
          {"PORTFOLIXIR_BACKGROUND_FETCH", "disabled", "read as on"}
        ] do
      warnings = RuntimeConfig.protective_switch_warnings(&if(&1 == name, do: value))

      assert [{:warn, message}] = Enum.reject(warnings, &(&1 == :ok)), name
      assert message =~ "#{name} is #{inspect(value)}"
      assert message =~ state
    end

    for read <- [nil, "", "on", "OFF"] do
      assert RuntimeConfig.protective_switch_warnings(fn _name -> read end) == [:ok, :ok, :ok]
    end
  end

  # User story (ADR-0045 §2, #758):
  # As an operator who writes PHX_HOST the way a browser shows it,
  # I want the Host names to be mine and loopback's, a port or an IPv6 literal
  # matching what the request carries,
  # so that "example.com:8443" or "::1" does not refuse every request.
  test "the allowed hosts are PHX_HOST, loopback and the extra names, as a request carries them" do
    for {phx_host, extra, hosts} <- [
          {nil, nil, ["localhost", "127.0.0.1"]},
          {"portfolio.home", nil, ["portfolio.home", "localhost", "127.0.0.1"]},
          {"Portfolio.Home", " nas.lan ,, 192.168.1.20 ,NAS.lan",
           ["portfolio.home", "localhost", "127.0.0.1", "nas.lan", "192.168.1.20"]},
          {"Example.com:8443", nil, ["example.com", "localhost", "127.0.0.1"]},
          {"::1", "[fd00::1]:4000, [2001:db8::1]",
           ["[::1]", "localhost", "127.0.0.1", "[fd00::1]", "[2001:db8::1]"]}
        ] do
      assert RuntimeConfig.allowed_hosts(phx_host, extra) == hosts, inspect({phx_host, extra})
    end
  end

  # User story (ADR-0045; E25 S1, F67; T-2 of the 2026-09-24 triage):
  # As an operator who opened the instance to the network,
  # I want a startup warning when the UI has no password or a short one,
  # so that "reachable from the network" is never a silent state, and a weak
  # password is named in the log without an upgrade refusing to boot.
  test "beyond loopback a missing and a short UI password each have their warning" do
    floor = RuntimeConfig.min_ui_password_length()
    short = String.duplicate("p", floor - 1)
    sound = String.duplicate("p", floor)

    for {ip, password, warned} <- [
          {@any, nil, :exposed},
          {@any, "", :exposed},
          {@any6, nil, :exposed},
          {@any, short, :short},
          {@any, sound, nil},
          {@loopback, nil, nil},
          {@loopback, short, nil},
          {@loopback6, nil, nil},
          {@loopback6, short, nil}
        ] do
      warnings = [
        exposed: RuntimeConfig.exposure_warning(ip, password),
        short: RuntimeConfig.password_warning(ip, password)
      ]

      assert for({kind, {:warn, _message}} <- warnings, do: kind) == List.wrap(warned),
             inspect({ip, password})

      for {_kind, {:warn, message}} <- warnings do
        assert message =~ "PORTFOLIXIR_UI_PASSWORD"
        assert message =~ "ADR-0045"
        refute message =~ short
      end
    end
  end

  # User story (#771; security review 2026-10-12, H04; #930, review pass 1):
  # As an operator naming the proxy in front of the instance,
  # I want addresses and blocks accepted, and an entry that is neither or that
  # would cover the clients too dropped and named,
  # so that no typo widens the set of proxies whose headers are believed, a
  # copied catch-all trusts nobody, and two halves cannot stand in for it.
  #
  # Acceptance criteria:
  # - An IPv4 block shorter than /8 and an IPv6 block shorter than /32 are too
  #   wide; they are listed as that, never as unreadable.
  # - Each warning names the variable and quotes its entries.
  test "an entry of PORTFOLIXIR_TRUSTED_PROXIES is a block, too wide or unreadable" do
    rows = [
      {"127.0.0.1", {{127, 0, 0, 1}, 32}},
      {"172.16.0.0/12", {{172, 16, 0, 0}, 12}},
      {"192.0.2.0/29", {{192, 0, 2, 0}, 29}},
      {"10.0.0.0/8", {{10, 0, 0, 0}, 8}},
      {"::1", {@loopback6, 128}},
      {"2001:db8::/32", {{0x2001, 0xDB8, 0, 0, 0, 0, 0, 0}, 32}},
      {"0.0.0.0/0", :too_wide},
      {"0.0.0.0/1", :too_wide},
      {"128.0.0.0/1", :too_wide},
      {"127.0.0.0/7", :too_wide},
      {"::/0", :too_wide},
      {"2001:db8::/31", :too_wide},
      {"nope", :unreadable},
      {"172.18.0.l", :unreadable},
      {"10.0.0.0/33", :unreadable},
      {"10.0.0.0/8x", :unreadable},
      {"2001:db8::/129", :unreadable}
    ]

    read = fn value ->
      {RuntimeConfig.trusted_proxies(value), RuntimeConfig.overbroad_trusted_proxies(value),
       RuntimeConfig.unreadable_trusted_proxies(value)}
    end

    for {entry, kind} <- rows do
      expected =
        case kind do
          :too_wide -> {[], [entry], []}
          :unreadable -> {[], [], [entry]}
          block -> {[block], [], []}
        end

      assert read.(entry) == expected, entry
    end

    # The variable holds them all, in order, whatever the spaces.
    {blocks, too_wide, unreadable} = read.(Enum.map_join(rows, " ,, ", &elem(&1, 0)))
    assert blocks == for({_entry, {_ip, _bits} = block} <- rows, do: block)
    assert length(too_wide) == 6
    assert length(unreadable) == 5
    assert read.(nil) == {[], [], []}

    for {warning, entries} <- [
          {RuntimeConfig.overbroad_proxies_warning(too_wide), too_wide},
          {RuntimeConfig.unreadable_proxies_warning(unreadable), unreadable}
        ] do
      assert {:warn, message} = warning
      assert message =~ "PORTFOLIXIR_TRUSTED_PROXIES"
      assert message =~ Enum.map_join(entries, ", ", &inspect/1)
    end

    assert RuntimeConfig.overbroad_proxies_warning([]) == :ok
    assert RuntimeConfig.unreadable_proxies_warning([]) == :ok
  end

  test "an address is a trusted proxy inside a named block of its own family" do
    blocks = RuntimeConfig.trusted_proxies("172.16.0.0/12, 192.0.2.4, 2001:db8::/32")

    for {ip, trusted?} <- [
          {{172, 31, 255, 254}, true},
          {{172, 32, 0, 1}, false},
          {{192, 0, 2, 4}, true},
          {{192, 0, 2, 5}, false},
          {{0x2001, 0xDB8, 1, 2, 3, 4, 5, 6}, true},
          {{0x2001, 0xDB9, 0, 0, 0, 0, 0, 1}, false},
          # 172.16.0.1 read as the first half of an IPv6 address.
          {{0xAC10, 1, 0, 0, 0, 0, 0, 0}, false}
        ] do
      assert RuntimeConfig.trusted_proxy?(ip, blocks) == trusted?, inspect(ip)
    end

    refute RuntimeConfig.trusted_proxy?(@loopback, [])
  end

  # User story (#759; E25 S7, F23 and its review round, S7E-1):
  # As an operator who turned PHX_FORCE_SSL on,
  # I want the names the machine itself calls the app under left on plain HTTP,
  # so that the container's health check and the MCP companion, on loopback or
  # on the Compose network, meet no redirect.
  #
  # Acceptance criteria:
  # - localhost and 127.0.0.1 are always left alone, and so is each host
  #   PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS names: comma-separated, trimmed,
  #   lower-cased, its port dropped, each once.
  test "force SSL reads the proxy's scheme, sets HSTS and leaves out loopback and the named hosts" do
    for {named, excluded} <- [
          {nil, ["localhost", "127.0.0.1"]},
          {" App:4000, ,mcp,app, localhost", ["localhost", "127.0.0.1", "app", "mcp"]}
        ] do
      assert {named, RuntimeConfig.force_ssl_opts("true", named)} ==
               {named, [rewrite_on: [:x_forwarded_proto], hsts: true, exclude: excluded]}
    end
  end

  # User story (#759):
  # As an operator,
  # I want the cookie signing salts derived from my SECRET_KEY_BASE,
  # so that no two installations share a salt printed in a public repository.
  #
  # Acceptance criteria:
  # - A salt is the same for one secret and purpose, another for another secret
  #   or purpose, and at least 32 bytes long.
  test "a signing salt follows its secret and its purpose" do
    secret = String.duplicate("s", 64)
    salt = RuntimeConfig.derived_salt(secret, "session")

    assert byte_size(salt) >= 32
    assert RuntimeConfig.derived_salt(secret, "session") == salt
    refute RuntimeConfig.derived_salt(secret, "live_view") == salt
    refute RuntimeConfig.derived_salt(String.duplicate("t", 64), "session") == salt
  end

  # User story (#930, its review passes 1 to 3):
  # As an operator who turned on PHX_FORCE_SSL in the Compose deployment,
  # I want a startup warning when no proxy beyond loopback is named that the
  # listener can see,
  # so that the redirect loop a reverse proxy on the Docker bridge then gets
  # has its cause named in the log instead of being a silent state.
  #
  # Acceptance criteria:
  # - Only entries of the listener's address family count, since TrustedProxy
  #   never matches a peer of the other one; the warning says which case it is.
  # - On loopback, with such a proxy named, or with force SSL off: no warning.
  test "force SSL beyond loopback without a proxy the listener can see warns of the loop" do
    unset = "is not set or not readable"
    loopback_only = "names loopback only"

    for {proxies, ip, says} <- [
          {nil, @any, unset},
          {nil, @any6, unset},
          {"not-an-address, 10.0.0.0/33", @any, unset},
          {"127.0.0.1, ::1, 127.0.0.0/8", @any, loopback_only},
          {"127.0.0.1, ::1, 127.0.0.0/8", @any6, loopback_only},
          {"::1, 2001:db8::1", @any, "names no IPv4 address, the family"},
          {"172.18.0.1", @any6, "names no IPv6 address, the family"},
          {"127.0.0.1, 2001:db8::1", @any, "names no IPv4 address beyond loopback"},
          {"127.0.0.1, 172.18.0.1", @any, :ok},
          {"2001:db8::1, 10.0.0.0/8", @any, :ok},
          {"::1, 2001:db8::1", @any6, :ok},
          {nil, @loopback, :ok},
          {nil, @loopback6, :ok}
        ] do
      blocks = RuntimeConfig.trusted_proxies(proxies)
      on = RuntimeConfig.force_ssl_opts("true", nil)
      row = inspect({proxies, ip})

      case {says, RuntimeConfig.trusted_proxies_warning(on, ip, blocks)} do
        {:ok, warned} ->
          assert warned == :ok, row

        {says, warned} ->
          assert {:warn, message} = warned, row
          assert message =~ "PORTFOLIXIR_TRUSTED_PROXIES #{says}", row
          assert message =~ "PHX_FORCE_SSL"
          assert message =~ ~s(docs/home-deployment.md, "The TLS contract")
      end

      for off <- [false, nil] do
        assert RuntimeConfig.trusted_proxies_warning(off, ip, blocks) == :ok, row
      end
    end
  end

  # User story (#777; security review 2026-10-12, H19):
  # As an operator who does not want to type the password every day,
  # I want the login's lifetime to be a number of days with a sensible default,
  # and a value that is not one named,
  # so that a home instance asks about once a month, and a lifetime I meant to
  # shorten does not silently become the default.
  test "a login lasts the set whole days, 30 by default, and an unreadable value is named" do
    for {values, days, warned?} <- [
          {[nil, "", "  "], 30, false},
          {["0.5", "1.5", "12h", "7d", "-1", "nope"], 30, true},
          {["7"], 7, false},
          {[" 90 "], 90, false},
          {[1], 1, false},
          # No lifetime at all: the login ends when the browser closes.
          {["0", 0], nil, false}
        ],
        value <- values do
      assert RuntimeConfig.session_max_age(value) == (days && days * 24 * 60 * 60), inspect(value)

      case RuntimeConfig.session_days_warning(value) do
        :ok ->
          refute warned?, inspect(value)

        {:warn, message} ->
          assert warned?, inspect(value)
          assert message =~ "PORTFOLIXIR_SESSION_DAYS is #{inspect(value)}"
          assert message =~ "30 days"
      end
    end
  end

  # User story (E25 S1, F67):
  # As an operator starting a production instance,
  # I want a short, placeholder or publicly committed SECRET_KEY_BASE refused at
  # boot with the variable named,
  # so that no instance signs its sessions with a value anyone can read.
  test "refuses short, placeholder and committed secret key bases" do
    sound = Base.encode64(:crypto.strong_rand_bytes(48))
    assert byte_size(sound) == 64
    assert RuntimeConfig.validate_secret_key_base!(sound) == sound

    # What config/test.exs evaluates to is committed, however it is spelled
    # there.
    committed_for_tests =
      Config.Reader.read!("config/test.exs", env: :test)[:portfolixir][PortfolixirWeb.Endpoint][
        :secret_key_base
      ]

    placeholder = "SECRET_KEY_BASE is a placeholder or a value committed in the repository"

    for {what, value, says} <- [
          {"missing", nil, "SECRET_KEY_BASE is required"},
          {"one byte short", binary_part(sound, 0, 63),
           "SECRET_KEY_BASE must be at least 64 bytes (got 63)"},
          {"what .env.example ships, padded", pad("replace-with-openssl-rand-base64-48"),
           placeholder},
          {"changeme", pad("changeme"), placeholder},
          {"secret", pad("Secret"), placeholder},
          {"example", pad("example"), placeholder},
          {"config/test.exs", committed_for_tests, placeholder},
          # config/dev.exs holds no key since N-01; the literal it held until
          # then is in the repository's history.
          {"config/dev.exs until N-01",
           "dev_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions",
           placeholder}
        ] do
      message = refusal(fn -> RuntimeConfig.validate_secret_key_base!(value) end)
      assert message =~ says, what
      if value, do: refute(message =~ value, what)
    end
  end

  # User story (security review 2026-11, N-01):
  # As an operator who runs Portfolixir from source without exporting a key,
  # I want one generated once for this checkout, readable by me alone,
  # so that no key is in the repository and a restart ends no session.
  test "without SECRET_KEY_BASE the development key is generated once per checkout" do
    dir = scratch_dir!("dev-signing-key")
    path = Path.join([dir, "build", "dev_secret_key_base"])

    for {what, unset} <- [{"no variable", nil}, {"an empty one", ""}, {"a blank one", "  "}] do
      key = RuntimeConfig.dev_secret_key_base!(unset, path)
      assert byte_size(key) >= 64, what
      assert key == String.trim(File.read!(path)), what
      # The same key on every start.
      assert RuntimeConfig.dev_secret_key_base!(unset, path) == key, what
    end

    assert Bitwise.band(File.stat!(path).mode, 0o777) == 0o600

    other = Path.join([dir, "another-checkout", "dev_secret_key_base"])
    refute RuntimeConfig.dev_secret_key_base!(nil, other) == String.trim(File.read!(path))

    # An exported key wins and writes nothing.
    exported = Path.join(dir, "never-written")
    sound = String.duplicate("k7Qm", 16)
    assert RuntimeConfig.dev_secret_key_base!(sound, exported) == sound
    refute File.exists?(exported)
  end

  test "a stored development key that is too short is refused, naming the file" do
    path = Path.join(scratch_dir!("dev-signing-key"), "dev_secret_key_base")
    File.write!(path, "short\n")

    message = refusal(fn -> RuntimeConfig.dev_secret_key_base!(nil, path) end)
    assert message =~ path
    assert message =~ "SECRET_KEY_BASE"
  end

  # User story (E25 S2, F59; Sprint 27 N3, ADR-0056 §5; ADR-0059 §3):
  # As an operator running the release image,
  # I want the logo directory, the contact my news fetcher sends to the SEC and
  # my own Esplora instance to be configuration,
  # so that the logos sit on a volume of their own, and the repository carries
  # neither my contact nor my node.
  #
  # Acceptance criteria:
  # - Unset or blank is none; a value is taken trimmed.
  # - A relative directory is refused, since a release resolves it against its
  #   own read-only tree, and so is a user agent with a control character,
  #   since it becomes a header; the variable is named, the value is not.
  # - The Esplora URL is not judged here: the adapter checks it before every
  #   run, so a refused one is a reason on the health read, not a failed boot.
  test "the logo directory, the news user agent and the Esplora URL are taken trimmed" do
    for {read, value} <- [
          {&RuntimeConfig.logo_dir/1, "/var/lib/portfolixir/logos"},
          {&RuntimeConfig.news_user_agent/1, "Example Operator ops@example.com"},
          {&RuntimeConfig.bitcoin_esplora_url/1, "https://node.example.com/api"},
          {&RuntimeConfig.bitcoin_esplora_url/1, "http://192.168.1.20/api"}
        ] do
      assert read.(" #{value} ") == value
      for none <- [nil, "", "  "], do: assert(read.(none) == nil, inspect({read, none}))
    end

    assert refusal(fn -> RuntimeConfig.logo_dir("logos") end) =~
             "PORTFOLIXIR_LOGO_DIR must be an absolute path"

    for agent <- ["Example\r\nX-Injected: 1", "Example\x7fX-Injected"] do
      message = refusal(fn -> RuntimeConfig.news_user_agent(agent) end)
      assert message =~ "PORTFOLIXIR_NEWS_USER_AGENT must not contain control characters"
      refute message =~ "Injected"
    end
  end

  # User story (security review 2026-10-12, H72 and its review round):
  # As an operator whose database password holds a character a URL reserves,
  # I want DATABASE_URL read as the Repo reads it, and refused naming what is
  # wrong with it, never its value,
  # so that an instance that booted before still boots, and the password never
  # lands in the container log or a bug report.
  test "DATABASE_URL is returned as given when the Repo can read it, else refused without its value" do
    for {userinfo, password} <- [
          {"portfolixir:0123abcd", "0123abcd"},
          {"portfolixir", nil},
          {"portfolixir:Synthetic%2FPw%23x", "Synthetic/Pw#x"},
          # What the Repo has always read as it stands.
          {~S(portfolixir:a^b|c{d}e[f]g\h"i<j>k`l m), ~S(a^b|c{d}e[f]g\h"i<j>k`l m)},
          {"portfolixir:p@ss", "p@ss"},
          {"portfolixir:p:ss", "p:ss"}
        ] do
      url = "postgres://#{userinfo}@db:5432/portfolixir_prod"
      assert RuntimeConfig.database_url!(url) == url

      parsed = Ecto.Repo.Supervisor.parse_url(url)

      assert {parsed[:hostname], parsed[:password], parsed[:database]} ==
               {"db", password, "portfolixir_prod"}
    end

    for {url, says} <- [
          {nil, "is required"},
          {"", "is required"},
          {"postgres://portfolixir:SyntheticPw/With+Slash=@db:5432/portfolixir_prod",
           "names no single database"},
          {"postgres://portfolixir:SyntheticPw#Hash@db:5432/portfolixir_prod",
           "names no single database"},
          {"postgres://portfolixir:SyntheticPw?Query@db:5432/portfolixir_prod",
           "names no single database"},
          {"postgres://portfolixir:SyntheticPw%zzBad@db:5432/portfolixir_prod",
           "holds a user or password that is not percent-encoded"},
          {"postgres:///portfolixir_prod", "names no host"},
          {"postgres://db:5432/", "names no single database"},
          {"postgres://db:5432/a/b", "names no single database"},
          {"postgres://db:5432/portfolixir_prod#SyntheticPw", "holds a # that ends it early"}
        ] do
      message = refusal(fn -> RuntimeConfig.database_url!(url) end)
      assert message =~ "DATABASE_URL #{says}", inspect(url)
      refute message =~ "SyntheticPw", inspect(url)
    end
  end

  # User story (security review 2026-10-12, H18):
  # As the operator of a release,
  # I want it to refuse to boot on an empty, placeholder or short database
  # password, naming the variable and never the value,
  # so that a forgotten replacement is reported instead of run.
  test "a database password is generated, never empty, short or a placeholder" do
    url = &"postgres://portfolixir#{&1}@db:5432/portfolixir_prod"
    generated = Base.encode16(:crypto.strong_rand_bytes(16), case: :lower)
    assert RuntimeConfig.validate_database_url!(url.(":" <> generated)) == url.(":" <> generated)

    for {password, says} <- [
          {nil, "is empty"},
          {"", "is empty"},
          {"Short-Pw-1234", "is shorter than 32 bytes (got 13)"},
          {binary_part(generated, 0, 31), "is shorter than 32 bytes (got 31)"},
          # Counted as the database reads it, not as the URL writes it.
          {String.duplicate("%41", 11), "is shorter than 32 bytes (got 11)"},
          {"replace-with-openssl-rand-hex-32", "is a placeholder"}
        ] do
      message =
        refusal(fn -> RuntimeConfig.validate_database_url!(url.(password && ":" <> password)) end)

      assert message =~ says, inspect(password)
      assert message =~ "DATABASE_URL (POSTGRES_PASSWORD in the Compose"
      if password not in [nil, ""], do: refute(message =~ password)
    end
  end

  # User story (security review 2026-10-12, K03):
  # As an operator pointing a release at a PostgreSQL outside the Compose
  # network with a provider's URL,
  # I want the URL's TLS settings honoured with verification, and refused where
  # they would allow plaintext or contradict DATABASE_SSL,
  # so that my financial records never cross the network in plaintext while I
  # believe TLS is on.
  #
  # Acceptance criteria:
  # - sslmode=require, verify-ca, verify-full and ssl=true turn TLS on with
  #   Postgrex's verifying defaults; neither key is left in the URL the Repo
  #   reads, so nothing in it overrides the decision.
  # - DATABASE_SSL alone decides when the URL is silent.
  # - Any other value or key is refused naming DATABASE_URL, never its value; a
  #   contradiction names both variables.
  test "the URL's TLS settings and DATABASE_SSL decide together, permissive ones are refused" do
    for {query, ssl, read, kept} <- [
          {"", nil, false, ""},
          {"", "true", true, ""},
          {"?sslmode=require", nil, true, ""},
          {"?sslmode=require", "on", true, ""},
          {"?sslmode=verify-ca", nil, true, ""},
          {"?sslmode=verify-full", "on", true, ""},
          {"?ssl=true", nil, true, ""},
          {"?ssl=false", "", false, ""},
          {"?ssl=false", "off", false, ""},
          {"?pool_size=5&sslmode=require&timeout=20000&idle_interval=900", nil, true,
           "?pool_size=5&timeout=20000&idle_interval=900"}
        ] do
      assert RuntimeConfig.database_options!(@url <> query, ssl, nil) == [
               url: @url <> kept,
               ssl: read
             ],
             inspect({query, ssl})
    end

    for {query, ssl, says} <- [
          {"?sslmode=disable", nil, "asks for sslmode=disable"},
          {"?sslmode=allow", nil, "asks for sslmode=allow"},
          {"?sslmode=prefer", nil, "asks for sslmode=prefer"},
          {"?sslmode=SyntheticValue", nil, "holds an sslmode the application does not read"},
          {"?ssl=require", nil, "holds an ssl= other than true or false"},
          {"?sslrootcert=SyntheticValue", nil, ~s(holds the query key "sslrootcert")},
          {"?password=SyntheticValue", nil, ~s(holds the query key "password")},
          {"?pool_size=SyntheticValue", nil, "holds a pool_size that is not a whole number"},
          {"?ssl=false&sslmode=require", nil, "turns TLS both on and off in its query"},
          {"?ssl=false", "true", "turns TLS to the database off while DATABASE_SSL turns it on"},
          {"?sslmode=require", "false",
           "turns TLS to the database on while DATABASE_SSL turns it off"}
        ] do
      message = refusal(fn -> RuntimeConfig.database_options!(@url <> query, ssl, nil) end)
      assert message =~ "DATABASE_URL #{says}", query
      refute message =~ "SyntheticValue"
      refute message =~ "0123abcd"
    end

    # The URL itself is checked on the way.
    assert refusal(fn -> RuntimeConfig.database_options!(nil, nil, nil) end) =~
             "DATABASE_URL is required"
  end

  # User story (security review 2026-10-12, K03):
  # As an operator whose database certificate a private CA signed,
  # I want to name that CA's file,
  # so that the connection is verified against it instead of not at all.
  test "DATABASE_SSL_CA_FILE names a readable file, with TLS on" do
    ca = Path.join(scratch_dir!("database-ca"), "ca.pem")
    File.write!(ca, "synthetic")
    options = &RuntimeConfig.database_options!(@url <> &1, &2, &3)

    assert options.("", "true", " #{ca} ")[:ssl] == [cacertfile: ca]
    assert options.("?sslmode=verify-full", nil, ca)[:ssl] == [cacertfile: ca]
    assert options.("", "true", "  ")[:ssl] == true

    for {ssl, file, says} <- [
          {nil, ca, "is set but TLS to the database is off"},
          {"false", ca, "is set but TLS to the database is off"},
          {"true", "relative/ca.pem", "must be an absolute path"},
          {"true", ca <> ".gone", "names no readable file"}
        ] do
      assert refusal(fn -> options.("", ssl, file) end) =~ "DATABASE_SSL_CA_FILE #{says}"
    end
  end

  defp refusal(fun), do: Exception.message(assert_raise(ArgumentError, fun))

  # Long enough that only what the value starts with can refuse it.
  defp pad(value), do: String.pad_trailing(value, 64, "x")
end
