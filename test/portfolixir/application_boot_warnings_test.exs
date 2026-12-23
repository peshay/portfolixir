defmodule Portfolixir.ApplicationBootWarningsTest do
  # What Portfolixir.Application does once the instance is up: the steps it
  # takes and the warnings it logs. When a value warns, and in which words, is
  # runtime_config_test.exs's subject; here each warning reaches the log the
  # operator reads.
  #
  # async: false -- it sets the application's configuration and the variables
  # the warnings read.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog

  alias Portfolixir.Actor
  alias Portfolixir.BootConfig
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.LibSource
  alias Portfolixir.LogoFixtures
  alias Portfolixir.RuntimeConfig
  alias Portfolixir.StoredRows
  alias Portfolixir.WorldFixtures
  alias PortfolixirWeb.SocketCrashReport

  @any {0, 0, 0, 0}
  @loopback {127, 0, 0, 1}
  @force_ssl RuntimeConfig.force_ssl_opts("true", nil)
  # Synthetic, deterministic: 48 bytes as `openssl rand -base64 48` prints them.
  @random_token Base.encode64(for i <- 1..48, into: <<>>, do: <<rem(i * 53 + 7, 256)>>)

  # An instance that owes no warning: open to the network, with a UI password,
  # HTTPS forced behind a named proxy, a random token and nothing else set.
  @sound [
    ip: @any,
    ui_password: "synthetic-operator-password",
    force_ssl: @force_ssl,
    trusted_proxies: [{{172, 18, 0, 1}, 32}],
    api_tokens: [{"mcp", @random_token}],
    session_days: nil
  ]

  setup do
    keys = [PortfolixirWeb.Endpoint | Keyword.keys(@sound) -- [:ip]]
    previous = Map.new(keys, &{&1, Application.fetch_env(:portfolixir, &1)})

    on_exit(fn -> Enum.each(previous, fn {key, value} -> restore(key, value) end) end)
  end

  # User story (#930, its review passes 1 and 2; security review 2026-10-12,
  # H04):
  # As an operator who turned on PHX_FORCE_SSL behind a reverse proxy,
  # I want the boot log to name what is wrong with PORTFOLIXIR_TRUSTED_PROXIES,
  # so that the redirect loop it leads to has its cause in the log, and a
  # mistyped or copied catch-all entry is shown to me.
  #
  # Acceptance criteria:
  # - A list that trusts no proxy beyond loopback gives the loop's warning,
  #   while HTTPS is forced and the listener is open to the network.
  # - An entry that is no address, or a block too wide, is named whatever else
  #   is set.
  # - A named proxy gives none.
  test "names what is wrong with the trusted proxies" do
    loop = &loop_warning(RuntimeConfig.trusted_proxies(&1))
    {:warn, unreadable} = RuntimeConfig.unreadable_proxies_warning(["172.18.0.l"])
    {:warn, too_wide} = RuntimeConfig.overbroad_proxies_warning(["0.0.0.0/0"])
    closed = [ip: @loopback, force_ssl: false]

    for {proxies, other, warnings} <- [
          {nil, [], [loop.(nil)]},
          {"127.0.0.1", [], [loop.("127.0.0.1")]},
          {"127.0.0.1, 172.18.0.l", [], [loop.("127.0.0.1"), unreadable]},
          {"0.0.0.0/0", [], [loop.(nil), too_wide]},
          {"172.18.0.l", closed, [unreadable]},
          {"0.0.0.0/0", closed, [too_wide]},
          {nil, closed, []},
          {"172.18.0.1", [], []}
        ] do
      set = [trusted_proxies: RuntimeConfig.trusted_proxies(proxies)] ++ other
      log = boot_log(set, %{"PORTFOLIXIR_TRUSTED_PROXIES" => proxies})
      assert warnings(log) == warnings, "#{inspect(proxies)} #{inspect(other)}"
    end
  end

  # User story (security review 2026-10-12, H06, H19):
  # As an operator who wrote a protective switch or the login's lifetime in a
  # spelling the application does not read,
  # I want the boot log to name the variable and the value,
  # so that I learn that it is not in force before I rely on it.
  test "names a variable whose value is not read" do
    {:warn, session_days} = RuntimeConfig.session_days_warning("0.5")
    assert session_days =~ "PORTFOLIXIR_SESSION_DAYS"

    for {name, value, {:warn, message}} <- [
          {"PHX_FORCE_SSL", "enabled",
           RuntimeConfig.switch_warning("PHX_FORCE_SSL", "enabled", false)},
          {"DATABASE_SSL", "require",
           RuntimeConfig.switch_warning("DATABASE_SSL", "require", false)},
          {"PORTFOLIXIR_BACKGROUND_FETCH", "disabled",
           RuntimeConfig.switch_warning("PORTFOLIXIR_BACKGROUND_FETCH", "disabled", true)},
          {"PORTFOLIXIR_SESSION_DAYS", "0.5", {:warn, session_days}}
        ] do
      assert warnings(boot_log([], %{name => value})) == [message], name
    end
  end

  # User story (security review 2026-10-12, H21):
  # As an operator who binds the web UI beyond loopback,
  # I want the exposure warning and the short-password warning written to the
  # log at boot, not only decided by a function,
  # so that dropping either from the boot wiring cannot pass unnoticed while
  # SECURITY.md and ADR-0045 still promise it.
  test "names a missing and a short web password" do
    {:warn, exposed} = RuntimeConfig.exposure_warning(@any, nil)
    {:warn, short} = RuntimeConfig.password_warning(@any, "eightchr")

    for {password, variable, warnings} <- [
          {nil, nil, [exposed]},
          {"eightchr", nil, [short]},
          {nil, "eightchr", [short]},
          {nil, "synthetic-operator-password", []}
        ] do
      log = boot_log([ui_password: password], %{"PORTFOLIXIR_UI_PASSWORD" => variable})
      assert warnings(log) == warnings, inspect({password, variable})
    end
  end

  # User story (security review 2026-10-12, H20; #1202; T-17):
  # As the operator who sets the API tokens,
  # I want a token with few distinct characters named in a startup warning,
  # so that a hand-typed token the length floor accepts does not pass for a
  # random one, now that the lock no longer slows guessing.
  #
  # Acceptance criteria:
  # - A configured token of one repeated character, or of a counting run,
  #   meets the 32-byte floor and boots, and is named in a warning by its
  #   variable or its name; the warning never carries the token and says how
  #   to generate one.
  # - A token generated as documented is named in no such warning.
  test "names a token with few distinct characters, never showing it" do
    repeated = String.duplicate("a", 32)
    counting = String.duplicate("0123456789", 3) <> "01"

    tokens =
      RuntimeConfig.api_tokens!(repeated, "scripts=#{counting}, mcp=#{@random_token}")

    assert [warning] = warnings(boot_log(api_tokens: tokens))

    assert warning =~ ~s("scripts", PORTFOLIXIR_API_TOKEN.)
    assert warning =~ "openssl rand -base64 48"
    refute warning =~ repeated
    refute warning =~ counting
  end

  # User story (#930, review pass 2):
  # As an operator who reads the boot log once,
  # I want the steps the application runs when it is up to write each warning
  # one time,
  # so that the log shows one cause as one line.
  test "the application's start writes the warnings, each once" do
    # The seeds and the logo reconciliation are off in the test configuration.
    log =
      boot_log(
        [trusted_proxies: [], ui_password: nil],
        %{},
        &Portfolixir.Application.after_start/0
      )

    {:warn, exposed} = RuntimeConfig.exposure_warning(@any, nil)
    assert warnings(log) == [exposed, loop_warning([])]
  end

  defp loop_warning(proxies) do
    {:warn, message} = RuntimeConfig.trusted_proxies_warning(@force_ssl, @any, proxies)
    message
  end

  # The log of `boot` over the sound instance with `set` changed in its
  # configuration and `env` in its environment.
  defp boot_log(set, env \\ %{}, boot \\ &Portfolixir.Application.warn_if_exposed/0) do
    {ip, settings} = @sound |> Keyword.merge(set) |> Keyword.pop!(:ip)
    endpoint = Application.get_env(:portfolixir, PortfolixirWeb.Endpoint, [])
    http = endpoint |> Keyword.get(:http, []) |> Keyword.put(:ip, ip)
    Application.put_env(:portfolixir, PortfolixirWeb.Endpoint, Keyword.put(endpoint, :http, http))
    for {key, value} <- settings, do: Application.put_env(:portfolixir, key, value)

    unset =
      Map.from_keys(
        ~w(DATABASE_SSL PHX_FORCE_SSL PORTFOLIXIR_BACKGROUND_FETCH PORTFOLIXIR_SESSION_DAYS
           PORTFOLIXIR_TRUSTED_PROXIES PORTFOLIXIR_UI_PASSWORD),
        nil
      )

    BootConfig.with_env(Map.merge(unset, env), fn ->
      capture_log([level: :warning, format: "$metadata$message\n", metadata: [:module]], fn ->
        assert boot.() == :ok
      end)
    end)
  end

  # What the application itself wrote, a warning a line.
  defp warnings(log) do
    ~r/module=Portfolixir\.Application (.*)$/m
    |> Regex.scan(log, capture: :all_but_first)
    |> List.flatten()
  end

  # The switches of the boot steps; config/test.exs turns the database ones off.
  @step_switches [
    :redact_socket_crash_reports,
    :seed_builtins_on_boot,
    :seed_starters_on_boot,
    :reconcile_logos_on_boot,
    :report_non_positive_rates_on_boot
  ]

  # User story:
  # As the operator of a release,
  # I want every step the boot takes once its supervisor is up to run on every
  # start, with nothing of mine configured,
  # so that the log filter, the seeds, the logo check and the warnings are
  # never missing without a word.
  #
  # Acceptance criteria:
  # - `start/2` calls `after_start/0` once the supervisor answered, under no
  #   condition of its own.
  # - Under the configuration a release boots with, `after_start/0` installs the
  #   crash-log filter, seeds the built-in trees and the starter dashboards,
  #   marks a stored logo whose file is gone, logs the exposure warnings and
  #   names a stored rate that is not positive.
  describe "a release's boot" do
    test "start/2 runs the steps once the supervisor is up" do
      assert runs_steps?(LibSource.read!("lib/portfolixir/application.ex"))

      for body <- [
            "after_start()\n{:ok, pid}",
            ":ok = after_start()\n{:ok, pid}",
            "__MODULE__.after_start()\n{:ok, pid}"
          ] do
        assert runs_steps?(start(body)), body
      end

      for body <- [
            "{:ok, pid}",
            "# after_start()\n{:ok, pid}",
            "if Application.get_env(:portfolixir, :boot_steps), do: after_start()\n{:ok, pid}",
            "warn_if_exposed()\n{:ok, pid}",
            "{:ok, pid}\nelse\nerror ->\nafter_start()\nerror"
          ] do
        refute runs_steps?(start(body)), body
      end
    end

    test "after_start/0 takes every step under a release's configuration" do
      release = BootConfig.release!()

      previous =
        Map.new([LogoStore | @step_switches], &{&1, Application.fetch_env(:portfolixir, &1)})

      on_exit(fn ->
        :logger.remove_primary_filter(SocketCrashReport)
        Enum.each(previous, fn {key, value} -> restore(key, value) end)
      end)

      Enum.each(@step_switches, &restore(&1, Keyword.fetch(release, &1)))

      logos = Application.get_env(:portfolixir, LogoStore, [])
      logos = Keyword.put(logos, :storage_dir, LogoFixtures.logo_dir!())
      Application.put_env(:portfolixir, LogoStore, logos)

      security = WorldFixtures.create_security!()

      {:ok, security} =
        Catalog.put_logo_attributes(Actor.owner_ui(), security, %{
          "logo_path" => "/security_logos/#{security.id}.png"
        })

      StoredRows.store_past_changeset!(%ExchangeRate{
        base_currency: "EUR",
        quote_currency: "USD",
        date: ~D[2026-02-03],
        rate: Decimal.new(0),
        source: "ecb"
      })

      log =
        boot_log([trusted_proxies: []], %{}, fn ->
          taken = Portfolixir.Application.after_start()

          for pid <- Task.Supervisor.children(Portfolixir.LogoSupervisor) do
            ref = Process.monitor(pid)
            assert_receive {:DOWN, ^ref, :process, ^pid, _reason}, 5_000
          end

          taken
        end)

      assert List.keymember?(:logger.get_primary_config().filters, SocketCrashReport, 0)
      assert Classifications.get_classification_by_key("asset_class")
      assert Classifications.get_classification_by_key("currency")
      assert Dashboards.list_dashboards() != []
      assert Catalog.logo_status(Catalog.get_security!(security.id)).file_missing
      assert log =~ "PORTFOLIXIR_TRUSTED_PROXIES"
      assert log =~ "EUR/USD on 2026-02-03"
    end
  end

  defp restore(key, {:ok, value}), do: Application.put_env(:portfolixir, key, value)
  defp restore(key, :error), do: Application.delete_env(:portfolixir, key)

  defp start(body) do
    """
    defmodule Portfolixir.Application do
      def start(_type, _args) do
        with {:ok, pid} <- Supervisor.start_link(children(), strategy: :one_for_one) do
          #{body}
        end
      end

      def after_start, do: :ok
    end
    """
  end

  # Whether `after_start/0` is a line of its own where `start/2` goes on with
  # the supervisor's `{:ok, pid}`.
  defp runs_steps?(source) do
    [body] = for {:start, _head, body} <- LibSource.defs(LibSource.parse!(source)), do: body[:do]

    Enum.any?(lines(body), fn
      {:after_start, _, []} -> true
      {{:., _, [{:__MODULE__, _, _}, :after_start]}, _, []} -> true
      _line -> false
    end)
  end

  defp lines({:__block__, _, lines}), do: Enum.flat_map(lines, &lines/1)
  defp lines({:=, _, [_left, right]}), do: lines(right)
  defp lines({:with, _, clauses}), do: lines(List.last(clauses)[:do])

  defp lines({:case, _, [_supervisor, [do: branches]]}) do
    for {:->, _, [[{:ok, _pid}], line]} <- branches, line <- lines(line), do: line
  end

  defp lines(line), do: [line]
end
