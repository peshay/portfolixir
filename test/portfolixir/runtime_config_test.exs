defmodule Portfolixir.RuntimeConfigTest do
  # The checks are pure functions; that a release boots with what they return
  # is read from its merged configuration (Portfolixir.BootConfig).
  #
  # async: false -- that read sets environment variables the whole VM reads.
  use ExUnit.Case, async: false

  alias Ecto.Repo.Supervisor, as: RepoSupervisor
  alias Portfolixir.BootConfig
  alias Portfolixir.RuntimeConfig

  # User story:
  # As an operator running Portfolixir in internal Compose,
  # I want database SSL to default off while still being configurable,
  # so that app-to-Postgres traffic inside the Compose network does not require TLS.
  #
  # Acceptance criteria:
  # - DATABASE_SSL defaults to false.
  # - The accepted true values are 1, true, yes and on (H06).
  # - Other values are parsed as false.
  test "parses DATABASE_SSL with a false default and explicit true values" do
    refute RuntimeConfig.database_ssl?(nil)
    refute RuntimeConfig.database_ssl?("")
    refute RuntimeConfig.database_ssl?("false")
    refute RuntimeConfig.database_ssl?("no")
    refute RuntimeConfig.database_ssl?("off")
    refute RuntimeConfig.database_ssl?("require")

    assert RuntimeConfig.database_ssl?("1")
    assert RuntimeConfig.database_ssl?("true")
    assert RuntimeConfig.database_ssl?("TRUE")
    assert RuntimeConfig.database_ssl?("yes")
    assert RuntimeConfig.database_ssl?("on")
  end

  # User story (security review 2026-10-12, H06):
  # As an operator who writes a switch the way Docker, systemd and many
  # guides write it,
  # I want every boolean switch to read one vocabulary, and a value outside
  # it to be named at boot for the switches that protect the instance,
  # so that a switch I believe is on is never silently off.
  #
  # Acceptance criteria:
  # - switch/2 reads 1, true, yes, on as true and 0, false, no, off as false,
  #   trimmed and in any case; unset or blank gives the default; anything else
  #   is {:error, value}.
  # - PHX_FORCE_SSL, DATABASE_SSL and PHX_BIND_ALL accept on; the background
  #   fetch switch accepts the same words.
  # - switch_warning/3 names the variable and the value it could not read,
  #   and the state it is read as; a recognised or absent value gives :ok.
  # - protective_switch_warnings/1 names each of PHX_FORCE_SSL, DATABASE_SSL
  #   and PORTFOLIXIR_BACKGROUND_FETCH with the state it is read as, in the
  #   function it is given and in the environment.
  test "reads one switch vocabulary and names an unrecognised protective switch" do
    for value <- ["1", "true", "YES", " on ", "On"] do
      assert RuntimeConfig.switch(value, false) == {:ok, true}
    end

    for value <- ["0", "false", "No", "OFF "] do
      assert RuntimeConfig.switch(value, true) == {:ok, false}
    end

    assert RuntimeConfig.switch(nil, true) == {:ok, true}
    assert RuntimeConfig.switch("  ", false) == {:ok, false}
    assert RuntimeConfig.switch("enabled", false) == {:error, "enabled"}

    assert [_ | _] = RuntimeConfig.force_ssl_opts("on", nil)
    assert RuntimeConfig.force_ssl_opts("off", nil) == false
    assert RuntimeConfig.bind_ip("on") == {0, 0, 0, 0}
    refute RuntimeConfig.background_fetch?("off")
    assert RuntimeConfig.background_fetch?("on")

    assert RuntimeConfig.switch_warning("PHX_FORCE_SSL", "on", false) == :ok
    assert RuntimeConfig.switch_warning("PHX_FORCE_SSL", nil, false) == :ok

    assert {:warn, message} = RuntimeConfig.switch_warning("PHX_FORCE_SSL", "enabled", false)
    assert message =~ "PHX_FORCE_SSL"
    assert message =~ ~s("enabled")
    assert message =~ "read as off"

    assert {:warn, message} =
             RuntimeConfig.switch_warning("PORTFOLIXIR_BACKGROUND_FETCH", "disabled", true)

    assert message =~ "read as on"

    unreadable = %{
      "PHX_FORCE_SSL" => "enabled",
      "DATABASE_SSL" => "require",
      "PORTFOLIXIR_BACKGROUND_FETCH" => "disabled"
    }

    named = [
      ["DATABASE_SSL", "require", "off"],
      ["PHX_FORCE_SSL", "enabled", "off"],
      ["PORTFOLIXIR_BACKGROUND_FETCH", "disabled", "on"]
    ]

    assert named_switches(RuntimeConfig.protective_switch_warnings(&Map.get(unreadable, &1))) ==
             named

    assert BootConfig.with_env(unreadable, fn ->
             named_switches(RuntimeConfig.protective_switch_warnings())
           end) == named

    assert Enum.all?(RuntimeConfig.protective_switch_warnings(fn _ -> nil end), &(&1 == :ok))
  end

  # Each switch the warnings name, its value and the state it is read as.
  defp named_switches(warnings) do
    Enum.sort(
      for {:warn, message} <- warnings do
        Regex.run(~r/\A(\w+) is "(\w+)", .* it is read as (on|off)\./, message,
          capture: :all_but_first
        )
      end
    )
  end

  # User story:
  # As an operator deploying Portfolixir (ADR-0045 §2, #758),
  # I want production to bind loopback unless I say otherwise,
  # so that an instance is reachable only from its own machine until I open it deliberately.
  #
  # Acceptance criteria:
  # - PHX_BIND_ALL unset or false binds 127.0.0.1; 1/true/yes binds 0.0.0.0.
  # - The allowed Host list is PHX_HOST plus localhost and 127.0.0.1, extended by
  #   PORTFOLIXIR_ALLOWED_HOSTS (comma-separated, trimmed, lower-cased, blanks dropped).
  test "binds loopback unless PHX_BIND_ALL is set" do
    assert RuntimeConfig.bind_ip(nil) == {127, 0, 0, 1}
    assert RuntimeConfig.bind_ip("false") == {127, 0, 0, 1}
    assert RuntimeConfig.bind_ip("true") == {0, 0, 0, 0}
    assert RuntimeConfig.bind_ip("YES") == {0, 0, 0, 0}
    assert RuntimeConfig.bind_ip("1") == {0, 0, 0, 0}
  end

  # - A release's listener has that address, whatever else the configuration
  #   gives the endpoint, and it is the release's only one.
  test "a release listens on loopback alone unless PHX_BIND_ALL is on" do
    for {bind_all, ip} <- [
          {nil, {127, 0, 0, 1}},
          {"false", {127, 0, 0, 1}},
          {"every", {127, 0, 0, 1}},
          {"true", {0, 0, 0, 0}}
        ] do
      endpoint = BootConfig.release!(%{"PHX_BIND_ALL" => bind_all})[PortfolixirWeb.Endpoint]

      assert endpoint[:http][:ip] == ip, inspect(bind_all)
      refute endpoint[:https]
    end
  end

  test "builds the allowed Host list from PHX_HOST and the extra hosts variable" do
    assert RuntimeConfig.allowed_hosts("portfolio.home", nil) ==
             ["portfolio.home", "localhost", "127.0.0.1"]

    assert RuntimeConfig.allowed_hosts("Portfolio.Home", " nas.lan ,, 192.168.1.20 ") ==
             ["portfolio.home", "localhost", "127.0.0.1", "nas.lan", "192.168.1.20"]

    assert RuntimeConfig.allowed_hosts(nil, nil) == ["localhost", "127.0.0.1"]
  end

  # User story:
  # As an operator who opened the instance to the network without a UI password,
  # I want a startup warning naming the risk and the variable,
  # so that "reachable from the network" is never a silent state.
  #
  # Acceptance criteria:
  # - Bound beyond loopback with no UI password: a warning naming ADR-0045 and PORTFOLIXIR_UI_PASSWORD.
  # - Bound to loopback, or a password set: no warning.
  test "warns when bound beyond loopback with no UI password" do
    assert {:warn, message} = RuntimeConfig.exposure_warning({0, 0, 0, 0}, nil)
    assert message =~ "ADR-0045"
    assert message =~ "PORTFOLIXIR_UI_PASSWORD"

    assert RuntimeConfig.exposure_warning({0, 0, 0, 0}, "") == {:warn, message}
    assert RuntimeConfig.exposure_warning({127, 0, 0, 1}, nil) == :ok
    assert RuntimeConfig.exposure_warning({0, 0, 0, 0}, "a-long-enough-password") == :ok
  end

  test "the IPv6 loopback is loopback too" do
    assert RuntimeConfig.exposure_warning({0, 0, 0, 0, 0, 0, 0, 1}, nil) == :ok
  end

  # The zero-arity forms read the environment; each must agree with the
  # explicit form fed the same variable, so the wiring cannot drift.
  test "the environment-reading defaults agree with the explicit forms" do
    assert RuntimeConfig.database_ssl?() ==
             RuntimeConfig.database_ssl?(System.get_env("DATABASE_SSL", "false"))

    assert RuntimeConfig.bind_ip() == RuntimeConfig.bind_ip(System.get_env("PHX_BIND_ALL"))

    assert RuntimeConfig.force_ssl_opts() ==
             RuntimeConfig.force_ssl_opts(
               System.get_env("PHX_FORCE_SSL"),
               System.get_env("PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS")
             )

    assert RuntimeConfig.allowed_hosts() ==
             RuntimeConfig.allowed_hosts(
               System.get_env("PHX_HOST"),
               System.get_env("PORTFOLIXIR_ALLOWED_HOSTS")
             )
  end

  # User story:
  # As an operator who writes PHX_HOST the way a browser shows it,
  # I want a port or an IPv6 literal to match the Host the request carries,
  # so that "example.com:8443" or "::1" does not refuse every request.
  test "normalises a port and an IPv6 literal in the Host list" do
    assert RuntimeConfig.allowed_hosts("Example.com:8443", nil) ==
             ["example.com", "localhost", "127.0.0.1"]

    assert RuntimeConfig.allowed_hosts("::1", "[fd00::1]:4000, [2001:db8::1]") ==
             ["[::1]", "localhost", "127.0.0.1", "[fd00::1]", "[2001:db8::1]"]
  end

  # User story:
  # As an operator naming the proxy in front of the instance,
  # I want addresses and CIDR blocks accepted and anything else dropped,
  # so that a typo cannot widen the set of proxies whose header is believed.
  test "parses trusted proxies as addresses and blocks" do
    blocks =
      RuntimeConfig.trusted_proxies(
        "127.0.0.1, 172.16.0.0/12,::1, 2001:db8::/32, nope, 10.0.0.0/33"
      )

    assert blocks == [
             {{127, 0, 0, 1}, 32},
             {{172, 16, 0, 0}, 12},
             {{0, 0, 0, 0, 0, 0, 0, 1}, 128},
             {{0x2001, 0xDB8, 0, 0, 0, 0, 0, 0}, 32}
           ]

    assert RuntimeConfig.trusted_proxies(nil) == []
    assert RuntimeConfig.trusted_proxy?({172, 31, 255, 254}, blocks)
    refute RuntimeConfig.trusted_proxy?({172, 32, 0, 1}, blocks)
    assert RuntimeConfig.trusted_proxy?({0x2001, 0xDB8, 1, 2, 3, 4, 5, 6}, blocks)
    refute RuntimeConfig.trusted_proxy?({0x2001, 0xDB9, 0, 0, 0, 0, 0, 1}, blocks)
    refute RuntimeConfig.trusted_proxy?({127, 0, 0, 1}, [])

    assert RuntimeConfig.trusted_proxies() ==
             RuntimeConfig.trusted_proxies(System.get_env("PORTFOLIXIR_TRUSTED_PROXIES"))
  end

  # User story (security review 2026-10-12, H04):
  # As an operator naming the proxy in front of the instance,
  # I want a block wide enough to cover the clients refused and named,
  # so that a copied catch-all does not trust every client's forwarding
  # headers, and two halves cannot stand in for it.
  #
  # Acceptance criteria:
  # - An IPv4 block shorter than /8 and an IPv6 block shorter than /32 are
  #   dropped by trusted_proxies/1 and listed by overbroad_trusted_proxies/1,
  #   never as unreadable.
  # - A single address, a /29, a /8 and an IPv6 /32 still parse.
  # - overbroad_proxies_warning/1 names the variable, quotes each entry and
  #   says what such a block would do; none, no warning.
  test "refuses and names a trusted-proxy block wide enough to cover the clients" do
    raw =
      "0.0.0.0/0, 0.0.0.0/1, 128.0.0.0/1, 127.0.0.0/7, ::/0, 2001:db8::/31, " <>
        "172.18.0.1, 192.0.2.0/29, 10.0.0.0/8, 2001:db8::/32, nope"

    assert RuntimeConfig.trusted_proxies(raw) == [
             {{172, 18, 0, 1}, 32},
             {{192, 0, 2, 0}, 29},
             {{10, 0, 0, 0}, 8},
             {{0x2001, 0xDB8, 0, 0, 0, 0, 0, 0}, 32}
           ]

    overbroad = [
      "0.0.0.0/0",
      "0.0.0.0/1",
      "128.0.0.0/1",
      "127.0.0.0/7",
      "::/0",
      "2001:db8::/31"
    ]

    assert RuntimeConfig.overbroad_trusted_proxies(raw) == overbroad
    assert RuntimeConfig.unreadable_trusted_proxies(raw) == ["nope"]
    assert RuntimeConfig.overbroad_trusted_proxies("172.18.0.1") == []
    assert RuntimeConfig.overbroad_trusted_proxies(nil) == []

    assert RuntimeConfig.overbroad_trusted_proxies() ==
             RuntimeConfig.overbroad_trusted_proxies(
               System.get_env("PORTFOLIXIR_TRUSTED_PROXIES")
             )

    assert RuntimeConfig.overbroad_proxies_warning([]) == :ok
    assert {:warn, message} = RuntimeConfig.overbroad_proxies_warning(overbroad)
    assert message =~ "PORTFOLIXIR_TRUSTED_PROXIES"
    assert message =~ "X-Forwarded-For"

    for entry <- overbroad do
      assert message =~ inspect(entry)
    end
  end

  # User story (ADR-0045 §2; #758, #759, #771):
  # As an operator who opens a release to a network,
  # I want the hosts it answers under, the proxies it believes and the redirect
  # to HTTPS to be what my variables name,
  # so that the release runs behind the perimeter I wrote down.
  #
  # Acceptance criteria:
  # - With none of the variables set, a release answers under PHX_HOST and the
  #   loopback names, believes no proxy and redirects nothing.
  # - Set, each variable is what the release boots with.
  test "a release takes its hosts, its proxies and its redirect from its variables" do
    perimeter = fn env ->
      release =
        %{
          "PORTFOLIXIR_ALLOWED_HOSTS" => nil,
          "PORTFOLIXIR_TRUSTED_PROXIES" => nil,
          "PHX_FORCE_SSL" => nil,
          "PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS" => nil
        }
        |> Map.merge(env)
        |> BootConfig.release!()

      {release[PortfolixirWeb.HostGuard], release[:trusted_proxies], release[:force_ssl]}
    end

    hosts = ["portfolixir.example", "localhost", "127.0.0.1"]
    assert perimeter.(%{}) == {[hosts: hosts], [], false}

    assert perimeter.(%{
             "PORTFOLIXIR_ALLOWED_HOSTS" => "nas.example",
             "PORTFOLIXIR_TRUSTED_PROXIES" => "172.18.0.1",
             "PHX_FORCE_SSL" => "true",
             "PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS" => "app"
           }) ==
             {[hosts: hosts ++ ["nas.example"]], [{{172, 18, 0, 1}, 32}],
              [
                rewrite_on: [:x_forwarded_proto],
                hsts: true,
                exclude: ["localhost", "127.0.0.1", "app"]
              ]}
  end

  # User story (#777):
  # As an operator who does not want to type the password every day,
  # I want the session lifetime to be a setting with a sensible default,
  # so that a home instance asks about once a month and a stricter setup can say otherwise.
  #
  # Acceptance criteria:
  # - Unset, blank or nonsense means the 30-day default.
  # - A positive number of days becomes that many seconds.
  # - Zero means no lifetime at all: the browser-session cookie of before.
  test "parses the session lifetime in days, defaulting to 30" do
    day = 24 * 60 * 60

    assert RuntimeConfig.session_max_age(nil) == 30 * day
    assert RuntimeConfig.session_max_age("") == 30 * day
    assert RuntimeConfig.session_max_age("  ") == 30 * day
    assert RuntimeConfig.session_max_age("nope") == 30 * day
    assert RuntimeConfig.session_max_age("-7") == 30 * day
    assert RuntimeConfig.session_max_age("7") == 7 * day
    assert RuntimeConfig.session_max_age(" 90 ") == 90 * day
    assert RuntimeConfig.session_max_age(1) == day
    assert RuntimeConfig.session_max_age("0") == nil
    assert RuntimeConfig.session_max_age(0) == nil
  end

  # User story (E25 S1, F67):
  # As an operator starting a production instance,
  # I want a short, placeholder or publicly committed SECRET_KEY_BASE refused at
  # boot with the variable named,
  # so that no instance signs its sessions with a value anyone can read.
  #
  # Acceptance criteria:
  # - A value shorter than 64 bytes (what the cookie store needs) raises, naming SECRET_KEY_BASE.
  # - A missing value raises the same way.
  # - The .env.example placeholder and the other placeholder prefixes are
  #   refused whatever their length.
  # - The literal committed in config/test.exs, and the one config/dev.exs held
  #   until N-01, are refused.
  # - A 64-byte random value is returned unchanged, and is what a release
  #   signs with; each of the refused values stops its boot, and the message
  #   carries none of them.
  test "refuses short, placeholder and committed secret key bases" do
    sound = Base.encode64(:crypto.strong_rand_bytes(48))
    assert byte_size(sound) == 64

    refused = fn value, message ->
      for check <- [&RuntimeConfig.validate_secret_key_base!/1, &release_key/1] do
        error = assert_raise ArgumentError, message, fn -> check.(value) end
        if value, do: refute(error.message =~ value)
      end
    end

    assert RuntimeConfig.validate_secret_key_base!(sound) == sound
    assert release_key(sound) == sound

    refused.(binary_part(sound, 0, 63), ~r/SECRET_KEY_BASE/)
    refused.(nil, ~r/SECRET_KEY_BASE/)

    for placeholder <- ["replace-with-openssl-rand-base64-48", "changeme", "secret", "example"] do
      refused.(String.pad_trailing(placeholder, 64, "x"), ~r/SECRET_KEY_BASE.*placeholder/)
    end

    # What config/test.exs evaluates to is committed, however it is spelled
    # there.
    committed_for_tests =
      "config/test.exs"
      |> Config.Reader.read!(env: :test, target: :host)
      |> Keyword.fetch!(:portfolixir)
      |> Keyword.fetch!(PortfolixirWeb.Endpoint)
      |> Keyword.fetch!(:secret_key_base)

    # config/dev.exs holds no key since N-01; the literal it held until then
    # is in the repository's history, so a release keeps refusing it.
    held_by_dev_until_n01 =
      "dev_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions"

    for committed <- [committed_for_tests, held_by_dev_until_n01],
        do: refused.(committed, ~r/SECRET_KEY_BASE/)
  end

  # The key a release given `value` signs with.
  defp release_key(value) do
    BootConfig.release!(%{"SECRET_KEY_BASE" => value})[PortfolixirWeb.Endpoint][:secret_key_base]
  end

  # User story (E25 S1, F67; T-2 of the 2026-09-24 triage):
  # As an operator who opened the instance beyond loopback with a UI password,
  # I want a startup warning when that password is short,
  # so that a weak password is named in the log without an upgrade refusing to boot.
  #
  # Acceptance criteria:
  # - Bound beyond loopback with a password shorter than the floor: a warning
  #   naming PORTFOLIXIR_UI_PASSWORD and ADR-0045; never an exception.
  # - A password at the floor, or any password on loopback: no warning.
  # - No password at all is the exposure warning's case, not this one.
  test "warns about a short UI password beyond loopback" do
    floor = RuntimeConfig.min_ui_password_length()
    short = String.duplicate("p", floor - 1)

    assert {:warn, message} = RuntimeConfig.password_warning({0, 0, 0, 0}, short)
    assert message =~ "PORTFOLIXIR_UI_PASSWORD"
    assert message =~ "ADR-0045"
    refute message =~ short

    assert RuntimeConfig.password_warning({0, 0, 0, 0}, String.duplicate("p", floor)) == :ok
    assert RuntimeConfig.password_warning({127, 0, 0, 1}, short) == :ok
    assert RuntimeConfig.password_warning({0, 0, 0, 0, 0, 0, 0, 1}, short) == :ok
    assert RuntimeConfig.password_warning({0, 0, 0, 0}, nil) == :ok
    assert RuntimeConfig.password_warning({0, 0, 0, 0}, "") == :ok
  end

  # User story (#930):
  # As an operator who turned on PHX_FORCE_SSL in the Compose deployment,
  # I want a startup warning when the listener is bound beyond loopback and no
  # trusted proxy is named,
  # so that the redirect loop a reverse proxy on the Docker bridge then gets
  # has its cause named in the log instead of being a silent state.
  #
  # Acceptance criteria:
  # - Force SSL on, bound beyond loopback, no trusted proxies: a warning naming
  #   PORTFOLIXIR_TRUSTED_PROXIES and the deployment guide's TLS contract,
  #   never an exception.
  # - A value that parsed to nothing counts as none ("set or not readable").
  # - On loopback (127.0.0.1 or ::1), with a proxy named, or with force SSL
  #   off: no warning.
  test "warns when force SSL is on beyond loopback with no trusted proxies" do
    on = RuntimeConfig.force_ssl_opts("true", nil)
    any = RuntimeConfig.bind_ip("true")

    assert {:warn, message} = RuntimeConfig.trusted_proxies_warning(on, any, [])
    assert message =~ "PORTFOLIXIR_TRUSTED_PROXIES"
    assert message =~ "PHX_FORCE_SSL"
    assert message =~ "not set or not readable"
    assert message =~ "docs/home-deployment.md"
    assert message =~ "The TLS contract"

    garbage = RuntimeConfig.trusted_proxies("not-an-address, 10.0.0.0/33")
    assert garbage == []
    assert RuntimeConfig.trusted_proxies_warning(on, any, garbage) == {:warn, message}

    assert RuntimeConfig.trusted_proxies_warning(on, {0, 0, 0, 0, 0, 0, 0, 0}, nil) ==
             {:warn, message}

    assert RuntimeConfig.trusted_proxies_warning(on, {127, 0, 0, 1}, []) == :ok
    assert RuntimeConfig.trusted_proxies_warning(on, {0, 0, 0, 0, 0, 0, 0, 1}, []) == :ok

    proxies = RuntimeConfig.trusted_proxies("10.0.0.0/8")
    assert RuntimeConfig.trusted_proxies_warning(on, any, proxies) == :ok

    off = RuntimeConfig.force_ssl_opts("false", nil)
    assert off == false
    assert RuntimeConfig.trusted_proxies_warning(off, any, []) == :ok
    assert RuntimeConfig.trusted_proxies_warning(nil, any, []) == :ok
  end

  # User story (#930, review passes 1 and 2):
  # As an operator who named only loopback in PORTFOLIXIR_TRUSTED_PROXIES,
  # named only addresses of the other family, or mistyped an entry,
  # I want the loop warning to cover a list that trusts nothing the listener
  # can see beyond loopback, and a warning of its own for every entry that
  # did not parse,
  # so that the loop's cause is named even when the variable is set, and a
  # typo is shown to me whatever PHX_FORCE_SSL and the bind say.
  #
  # Acceptance criteria:
  # - Every parsed entry of the listener's family inside loopback
  #   (127.0.0.0/8, ::1): the loop warning, saying loopback only.
  # - Entries of the other family only (IPv6 for an IPv4 listener, IPv4 for
  #   an IPv6 one), or those beside loopback of the listener's family: the
  #   loop warning, naming the listener's family, since TrustedProxy never
  #   matches a peer of the other family.
  # - One entry of the listener's family beyond loopback: no loop warning.
  # - unreadable_proxies_warning/1 names the entries that did not parse,
  #   quoted, on its own; none, no warning. unreadable_trusted_proxies/1
  #   finds them, and its zero-arity form reads the variable.
  test "warns for a loopback-only or other-family list; unreadable entries warn on their own" do
    on = RuntimeConfig.force_ssl_opts("true", nil)
    any = RuntimeConfig.bind_ip("true")
    any6 = {0, 0, 0, 0, 0, 0, 0, 0}

    loopback = RuntimeConfig.trusted_proxies("127.0.0.1, ::1, 127.0.0.0/8")
    assert {:warn, message} = RuntimeConfig.trusted_proxies_warning(on, any, loopback)
    assert message =~ "PORTFOLIXIR_TRUSTED_PROXIES names loopback only"
    refute message =~ "not set or not readable"
    assert {:warn, _} = RuntimeConfig.trusted_proxies_warning(on, any6, loopback)

    for beyond <- ["127.0.0.1, 172.18.0.1", "10.0.0.0/8", "2001:db8::1, 172.18.0.1"] do
      assert RuntimeConfig.trusted_proxies_warning(on, any, RuntimeConfig.trusted_proxies(beyond)) ==
               :ok,
             beyond
    end

    ipv6_only = RuntimeConfig.trusted_proxies("::1, 2001:db8::1")
    assert {:warn, other} = RuntimeConfig.trusted_proxies_warning(on, any, ipv6_only)
    assert other =~ "PORTFOLIXIR_TRUSTED_PROXIES names no IPv4 address"
    assert RuntimeConfig.trusted_proxies_warning(on, any6, ipv6_only) == :ok

    # Loopback of the listener's family beside an address of the other one:
    # the warning names the family, never "loopback only" (review pass 3).
    mixed = RuntimeConfig.trusted_proxies("127.0.0.1, 2001:db8::1")
    assert {:warn, mixed_message} = RuntimeConfig.trusted_proxies_warning(on, any, mixed)
    assert mixed_message =~ "PORTFOLIXIR_TRUSTED_PROXIES names no IPv4 address beyond loopback"
    refute mixed_message =~ "loopback only"

    ipv4_only = RuntimeConfig.trusted_proxies("172.18.0.1")
    assert {:warn, other6} = RuntimeConfig.trusted_proxies_warning(on, any6, ipv4_only)
    assert other6 =~ "PORTFOLIXIR_TRUSTED_PROXIES names no IPv6 address"

    raw = "nope, 10.0.0.0/33 , 127.0.0.1"
    assert RuntimeConfig.unreadable_trusted_proxies(raw) == ["nope", "10.0.0.0/33"]
    assert RuntimeConfig.unreadable_trusted_proxies("172.18.0.1") == []
    assert RuntimeConfig.unreadable_trusted_proxies(nil) == []

    assert RuntimeConfig.unreadable_trusted_proxies() ==
             RuntimeConfig.unreadable_trusted_proxies(
               System.get_env("PORTFOLIXIR_TRUSTED_PROXIES")
             )

    assert RuntimeConfig.unreadable_proxies_warning([]) == :ok

    assert {:warn, named} =
             RuntimeConfig.unreadable_proxies_warning(
               RuntimeConfig.unreadable_trusted_proxies(raw)
             )

    assert named =~ "PORTFOLIXIR_TRUSTED_PROXIES"
    assert named =~ ~s("nope", "10.0.0.0/33")
    refute message =~ "nope"
  end

  # User story (E25 S2, F59):
  # As an operator running the release image,
  # I want the directory stored logos live in to be configuration,
  # so that the logos sit on a volume of their own, outside the release tree
  # the running user cannot write, survive a rebuild and are backed up.
  #
  # Acceptance criteria:
  # - PORTFOLIXIR_LOGO_DIR unset or blank leaves the default (nil here).
  # - A value is taken trimmed; a relative path is refused, naming the variable,
  #   because a release resolves it against its own read-only tree.
  # - A release stores logos in that directory.
  test "reads the logo directory from PORTFOLIXIR_LOGO_DIR" do
    assert RuntimeConfig.logo_dir(nil) == nil
    assert RuntimeConfig.logo_dir("") == nil
    assert RuntimeConfig.logo_dir("  ") == nil
    assert RuntimeConfig.logo_dir(" /var/lib/portfolixir/logos ") == "/var/lib/portfolixir/logos"

    assert_raise ArgumentError, ~r/PORTFOLIXIR_LOGO_DIR.*absolute/, fn ->
      RuntimeConfig.logo_dir("logos")
    end

    for {value, dir} <- [{nil, nil}, {" /srv/logos ", "/srv/logos"}] do
      release = BootConfig.release!(%{"PORTFOLIXIR_LOGO_DIR" => value})
      assert release[Portfolixir.Catalog.LogoStore][:storage_dir] == dir
    end
  end

  # User story (Sprint 27 N3, ADR-0056 §5):
  # As an operator whose regulatory feeds read the SEC's filings,
  # I want the news fetcher's user agent to be my configuration,
  # so that the contact the SEC asks for is mine and the repository carries none.
  #
  # Acceptance criteria:
  # - PORTFOLIXIR_NEWS_USER_AGENT unset or blank is no user agent (nil).
  # - A value is taken trimmed; one with a control character is refused,
  #   naming the variable and not the value, since it becomes a header.
  # - A server run from source and a release send it; the test suite's
  #   configuration never holds it.
  test "reads the news fetcher's user agent from PORTFOLIXIR_NEWS_USER_AGENT" do
    assert RuntimeConfig.news_user_agent(nil) == nil
    assert RuntimeConfig.news_user_agent("") == nil
    assert RuntimeConfig.news_user_agent("   ") == nil

    assert RuntimeConfig.news_user_agent(" Example Operator ops@example.com ") ==
             "Example Operator ops@example.com"

    error =
      assert_raise ArgumentError, ~r/PORTFOLIXIR_NEWS_USER_AGENT/, fn ->
        RuntimeConfig.news_user_agent("Example\r\nX-Injected: 1")
      end

    refute Exception.message(error) =~ "Injected"

    assert booted("PORTFOLIXIR_NEWS_USER_AGENT", "Example Operator ops@example.com", [
             Portfolixir.News.Fetcher,
             :user_agent
           ]) == %{
             source_run: "Example Operator ops@example.com",
             release: "Example Operator ops@example.com",
             test: nil
           }
  end

  # What a server run from source, a release and the test suite hold at `path`
  # of their configuration, with `variable` set to `value`.
  defp booted(variable, value, path) do
    env = %{variable => value}

    runtime_for_tests =
      BootConfig.with_env(env, fn ->
        Config.Reader.read!("config/runtime.exs", env: :test, target: :host)
      end)

    %{
      source_run: env |> BootConfig.source_run!() |> get_in(path),
      release: env |> BootConfig.release!() |> get_in(path),
      test: get_in(runtime_for_tests, [:portfolixir | path])
    }
  end

  # --- Sprint 29 H2 begin ---
  # User story (ADR-0059 §3):
  # As an operator who runs an own mempool or Esplora instance,
  # I want PORTFOLIXIR_BITCOIN_ESPLORA_URL read at boot as the chain source's
  # one base URL,
  # so that my instance replaces both public sources without a UI that
  # writes the environment.
  #
  # Acceptance criteria:
  # - Unset or blank is no own URL (nil); a value is taken trimmed. Its
  #   checks (https, public addresses) are the adapter's, before every run,
  #   so a refused URL is a reason on the health read, not a failed boot.
  # - A server run from source and a release read it; the test suite's
  #   configuration never holds it.
  test "reads the chain source's own URL from PORTFOLIXIR_BITCOIN_ESPLORA_URL" do
    assert RuntimeConfig.bitcoin_esplora_url(nil) == nil
    assert RuntimeConfig.bitcoin_esplora_url("") == nil
    assert RuntimeConfig.bitcoin_esplora_url("  ") == nil

    assert RuntimeConfig.bitcoin_esplora_url(" https://node.example.com/api ") ==
             "https://node.example.com/api"

    # Refused later, with its reason on the health read; never at boot.
    assert RuntimeConfig.bitcoin_esplora_url("http://192.168.1.20/api") ==
             "http://192.168.1.20/api"

    assert booted("PORTFOLIXIR_BITCOIN_ESPLORA_URL", "https://node.example.com/api", [
             Portfolixir.Chains.Esplora,
             :own_url
           ]) == %{
             source_run: "https://node.example.com/api",
             release: "https://node.example.com/api",
             test: nil
           }
  end

  # --- Sprint 29 H2 end ---

  # User story (security review 2026-10-12, H72):
  # As an operator whose database password holds a character a URL reserves,
  # I want the release to refuse DATABASE_URL at boot naming the variable and
  # what is wrong with it, never its value,
  # so that the password never lands in the container log or a bug report.
  #
  # Acceptance criteria:
  # - A URL with a host, a port and one database name is returned as given;
  #   so is one whose password is percent-encoded.
  # - A password holding '/', '#', '?' or a malformed percent sequence, a URL
  #   without a host or without a database name, and an unset variable each
  #   raise an ArgumentError that names DATABASE_URL and holds no part of the
  #   password.
  # - Every URL it returns parses for the Repo without an error.
  # - A release given such a value stops at boot with the same message.
  test "refuses a malformed DATABASE_URL naming the variable, never the password" do
    for url <- [
          "postgres://portfolixir:0123abcd@db:5432/portfolixir_prod",
          "postgres://portfolixir:Synthetic%2FPw%23x@db:5432/portfolixir_prod",
          "postgresql://portfolixir@127.0.0.1/portfolixir_prod"
        ] do
      assert RuntimeConfig.database_url!(url) == url
      assert Keyword.fetch!(Ecto.Repo.Supervisor.parse_url(url), :database) == "portfolixir_prod"
    end

    for password <- [
          "SyntheticPw/With+Slash=",
          "SyntheticPw#Hash",
          "SyntheticPw?Query",
          "SyntheticPw%zzBad"
        ] do
      url = "postgres://portfolixir:#{password}@db:5432/portfolixir_prod"
      error = assert_raise ArgumentError, fn -> RuntimeConfig.database_url!(url) end
      assert error.message =~ "DATABASE_URL"
      refute error.message =~ "SyntheticPw"

      assert_raise ArgumentError, error.message, fn ->
        BootConfig.release!(%{"DATABASE_URL" => url})
      end
    end

    for url <- ["postgres:///portfolixir_prod", "postgres://db:5432/", "postgres://db:5432/a/b"] do
      error = assert_raise ArgumentError, fn -> RuntimeConfig.database_url!(url) end
      assert error.message =~ "DATABASE_URL"
    end

    error = assert_raise ArgumentError, fn -> RuntimeConfig.database_url!(nil) end
    assert error.message =~ "DATABASE_URL is required"
  end

  # User story (security review 2026-10-12, K03):
  # As an operator pointing a release at a PostgreSQL outside the Compose
  # network with a provider's URL,
  # I want the URL's TLS settings honoured with verification, refused where
  # they would allow plaintext or contradict DATABASE_SSL, and a private CA
  # to be named,
  # so that my financial records never cross the network in plaintext while I
  # believe TLS is on.
  #
  # Acceptance criteria:
  # - ?sslmode=require, verify-ca or verify-full turns TLS on with
  #   Postgrex's verifying defaults; ?ssl=true does too; neither key is left
  #   in the URL the Repo reads, so nothing in it overrides the decision.
  # - ?sslmode=disable, allow or prefer, a ?ssl= other than true or false,
  #   and any key outside ssl, sslmode, pool_size, timeout and idle_interval
  #   are refused naming DATABASE_URL, never a query value.
  # - A URL TLS setting that contradicts an explicit DATABASE_SSL is refused
  #   naming both; DATABASE_SSL alone still decides when the URL is silent.
  # - DATABASE_SSL_CA_FILE names an absolute, readable file used as the CA
  #   over the verifying defaults; with TLS off, relative or missing, it is
  #   refused naming the variable.
  # - The deployment guide names both variables in English and German.
  test "maps the database URL's TLS settings and refuses permissive or contradicting ones" do
    url = "postgres://portfolixir:0123abcd@db.example.net:5432/portfolixir_prod"

    assert RuntimeConfig.database_options!(url, nil, nil) == [url: url, ssl: false]
    assert RuntimeConfig.database_options!(url, "true", nil) == [url: url, ssl: true]

    for mode <- ~w(require verify-ca verify-full) do
      assert RuntimeConfig.database_options!(url <> "?sslmode=" <> mode, nil, nil) ==
               [url: url, ssl: true]

      assert RuntimeConfig.database_options!(url <> "?sslmode=" <> mode, "on", nil) ==
               [url: url, ssl: true]
    end

    assert RuntimeConfig.database_options!(url <> "?ssl=true", nil, nil) == [url: url, ssl: true]
    assert RuntimeConfig.database_options!(url <> "?ssl=false", "", nil) == [url: url, ssl: false]

    assert [url: kept, ssl: true] =
             RuntimeConfig.database_options!(url <> "?sslmode=require&pool_size=5", nil, nil)

    parsed = Ecto.Repo.Supervisor.parse_url(kept)
    assert parsed[:pool_size] == 5
    refute Keyword.has_key?(parsed, :ssl)
    refute Keyword.has_key?(parsed, :sslmode)

    refusals = [
      {url <> "?sslmode=disable", nil},
      {url <> "?sslmode=allow", nil},
      {url <> "?sslmode=prefer", nil},
      {url <> "?ssl=require", nil},
      {url <> "?sslrootcert=SyntheticValue", nil},
      {url <> "?password=SyntheticValue", nil},
      {url <> "?ssl=false", "true"},
      {url <> "?sslmode=require", "false"},
      {url <> "?ssl=false&sslmode=require", nil}
    ]

    for {bad, ssl} <- refusals do
      error = assert_raise ArgumentError, fn -> RuntimeConfig.database_options!(bad, ssl, nil) end
      assert error.message =~ "DATABASE_URL", bad
      refute error.message =~ "SyntheticValue"
      refute error.message =~ "0123abcd"
    end

    error =
      assert_raise ArgumentError, fn ->
        RuntimeConfig.database_options!(url <> "?ssl=false", "true", nil)
      end

    assert error.message =~ "DATABASE_SSL"

    ca =
      Path.join(System.tmp_dir!(), "runtime-config-ca-#{System.unique_integer([:positive])}.pem")

    File.write!(ca, "synthetic")
    on_exit(fn -> File.rm(ca) end)

    assert RuntimeConfig.database_options!(url, "true", ca) == [url: url, ssl: [cacertfile: ca]]

    assert RuntimeConfig.database_options!(url <> "?sslmode=verify-full", nil, ca) ==
             [url: url, ssl: [cacertfile: ca]]

    for {ssl, file} <- [
          {nil, ca},
          {"false", ca},
          {"true", "relative/ca.pem"},
          {"true", ca <> ".gone"}
        ] do
      error =
        assert_raise ArgumentError, fn -> RuntimeConfig.database_options!(url, ssl, file) end

      assert error.message =~ "DATABASE_SSL_CA_FILE"
    end

    assert RuntimeConfig.database_options!(url, "true", "  ") == [url: url, ssl: true]

    error = assert_raise ArgumentError, fn -> RuntimeConfig.database_options!(nil, nil, nil) end
    assert error.message =~ "DATABASE_URL is required"

    for guide <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      text = File.read!(guide)
      assert text =~ "`DATABASE_SSL`", guide
      assert text =~ "`DATABASE_SSL_CA_FILE`", guide
      assert text =~ "sslmode", guide
    end
  end

  # - A release's connection has the TLS its variables ask for, and nothing
  #   beside it: `ssl: true` is Postgrex's verifying default, a CA file
  #   replaces the trust store alone, and a contradiction stops the boot.
  test "a release connects to its database with the TLS its variables ask for" do
    ca =
      Path.join(System.tmp_dir!(), "runtime-config-ca-#{System.unique_integer([:positive])}.pem")

    File.write!(ca, "synthetic")
    on_exit(fn -> File.rm(ca) end)

    url = BootConfig.release_env()["DATABASE_URL"]

    for {name, env, ssl} <- [
          {"nothing asks for TLS", %{}, false},
          {"off", %{"DATABASE_SSL" => "off"}, false},
          {"on", %{"DATABASE_SSL" => "true"}, true},
          {"the URL asks", %{"DATABASE_URL" => url <> "?sslmode=verify-full"}, true},
          {"a private CA", %{"DATABASE_SSL" => "on", "DATABASE_SSL_CA_FILE" => ca},
           [cacertfile: ca]}
        ] do
      assert release_connection(env) == %{hostname: "db.example", ssl: ssl, ssl_opts: nil}, name
    end

    assert_raise ArgumentError, ~r/DATABASE_SSL/, fn ->
      release_connection(%{"DATABASE_URL" => url <> "?ssl=false", "DATABASE_SSL" => "true"})
    end
  end

  # The host and the TLS options Postgrex is given: the Repo's options as Ecto
  # reads them at its start, the URL's own over them.
  defp release_connection(env) do
    options =
      %{"DATABASE_SSL" => nil, "DATABASE_SSL_CA_FILE" => nil}
      |> Map.merge(env)
      |> BootConfig.release!()
      |> Keyword.fetch!(Portfolixir.Repo)

    {:ok, options} =
      RepoSupervisor.init_config(:runtime, Portfolixir.Repo, :portfolixir, options)

    %{hostname: options[:hostname], ssl: options[:ssl], ssl_opts: options[:ssl_opts]}
  end

  # User story (security review 2026-10-12, H72, review round):
  # As an operator whose database password holds characters the Repo has
  # always read, such as ^ | { } [ ] \\ " < > ` or a space,
  # I want the DATABASE_URL check to read the URL as the Repo does,
  # so that an instance that booted before still boots, and only a URL the
  # Repo could not read is refused.
  #
  # Acceptance criteria:
  # - A URL whose password holds those characters (and @ or :) is returned as
  #   given, and the Repo reads the same host, password and database from it.
  test "a DATABASE_URL password the Repo has always accepted still boots" do
    for password <- [~s(a^b|c{d}e[f]g\\h"i<j>k`l m), "p@ss", "p:ss"] do
      url = "postgres://portfolixir:#{password}@db:5432/portfolixir_prod"

      assert RuntimeConfig.database_url!(url) == url

      parsed = Ecto.Repo.Supervisor.parse_url(url)
      assert parsed[:hostname] == "db"
      assert parsed[:password] == password
      assert parsed[:database] == "portfolixir_prod"
    end
  end
end
