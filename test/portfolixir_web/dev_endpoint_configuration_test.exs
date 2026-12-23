defmodule PortfolixirWeb.DevEndpointConfigurationTest do
  # async: false -- it reads the configuration files under an environment it
  # sets and restores, and starts endpoints of its own.
  use ExUnit.Case, async: false

  import Plug.Conn, only: [put_req_header: 3]

  alias Portfolixir.BootConfig
  alias Portfolixir.ComposeFile
  alias Portfolixir.CredentialName
  alias Portfolixir.RuntimeConfig

  @endpoint_mod PortfolixirWeb.Endpoint
  @switch "PORTFOLIXIR_DEV_DEBUG_ERRORS"
  @sound_key String.duplicate("k7Qm", 16)
  @probe_key String.duplicate("p4Xz", 16)

  # User story (security review 2026-11, N-01):
  # As an operator who runs Portfolixir from source,
  # I want the development configuration to serve no debug pages and to sign
  # with a key that is not in the repository,
  # so that the UI password locks that route as the README says it does.
  #
  # Acceptance criteria:
  # - config/dev.exs leaves `debug_errors` off unless PORTFOLIXIR_DEV_DEBUG_ERRORS
  #   switches it on, in the release's switch vocabulary.
  # - An endpoint compiled with that default has no debugger route: a request
  #   to the debugger's action path reaches the endpoint's own pipeline.
  # - No configuration file gives the development endpoint a signing key.
  #   config/runtime.exs takes it, under :dev, from SECRET_KEY_BASE by the
  #   release's rules, or from a file generated per checkout that git does
  #   not track, and derives the LiveView salt from it.
  # - What the endpoint boots with is read from the merged configuration, so
  #   a value config/runtime.exs sets over config/dev.exs is the one checked.
  # - The README, SECURITY.md, llms.txt and the deployment guides say so.
  describe "debug pages" do
    test "config/dev.exs leaves them off unless the developer switch asks" do
      assert dev_endpoint(%{@switch => nil})[:debug_errors] == false

      for off <- ["", " ", "0", "false", "no", "off", "OFF", "debug", "2"] do
        assert dev_endpoint(%{@switch => off})[:debug_errors] == false,
               "#{@switch}=#{inspect(off)} switched debug pages on"
      end

      for on <- ["1", "true", "yes", "on", " ON ", "True"] do
        assert dev_endpoint(%{@switch => on})[:debug_errors] == true,
               "#{@switch}=#{inspect(on)} left debug pages off"
      end
    end

    test "an endpoint compiled with the development default has no debugger route" do
      default = dev_endpoint(%{@switch => nil})[:debug_errors]
      probe = start_probe!(PortfolixirWeb.DevDefaultEndpointProbe, default)

      conn = debugger_action(probe)

      assert conn.status == 404
      assert conn.resp_body == "the endpoint's own pipeline"
      refute_received :debugger_action_ran
    end

    test "control: with the developer switch on, that path is the debugger's" do
      switched = dev_endpoint(%{@switch => "on"})[:debug_errors]
      probe = start_probe!(PortfolixirWeb.DevSwitchedEndpointProbe, switched)

      conn = debugger_action(probe)

      assert conn.status == 302
      assert_received :debugger_action_ran
    end
  end

  describe "the signing key" do
    test "config/dev.exs gives the development endpoint none" do
      dev =
        "config/dev.exs"
        |> Config.Reader.read!(env: :dev, target: :host)
        |> get_in([:portfolixir, @endpoint_mod])

      refute Keyword.has_key?(dev, :secret_key_base)
      refute Keyword.has_key?(dev, :live_view)

      # Whatever a file evaluates to is in the repository; a literal spelled
      # out in it is too.
      for path <- ["config/dev.exs", "config/runtime.exs"] do
        refute File.read!(path) =~ ~r/secret_key_base\w*:?\s*=?\s*\n?\s*"/,
               "#{path} assigns a signing key literal"
      end
    end

    test "a server started without SECRET_KEY_BASE signs with its own checkout's generated key" do
      keys =
        for unset <- [nil, "", "  "], _checkout <- 1..2 do
          checkout = tmp_dir!()

          endpoint =
            BootConfig.source_run!(%{"SECRET_KEY_BASE" => unset}, checkout)[@endpoint_mod]

          stored = File.read!(Path.join(checkout, RuntimeConfig.dev_secret_key_base_path()))

          assert endpoint[:secret_key_base] == String.trim(stored)

          assert endpoint[:live_view] == [
                   signing_salt: RuntimeConfig.derived_salt(String.trim(stored), "live_view")
                 ]

          endpoint[:secret_key_base]
        end

      assert keys == Enum.uniq(keys), "two checkouts sign with one key"
    end

    test "config/runtime.exs takes it under :dev from SECRET_KEY_BASE, by the release's rules" do
      endpoint = dev_endpoint(%{"SECRET_KEY_BASE" => @sound_key})

      assert endpoint[:secret_key_base] == @sound_key

      assert endpoint[:live_view] == [
               signing_salt: RuntimeConfig.derived_salt(@sound_key, "live_view")
             ]

      for refused <- [
            binary_part(@sound_key, 0, 63),
            String.pad_trailing("replace-with-openssl-rand-base64-48", 64, "x"),
            "dev_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions"
          ] do
        assert_raise ArgumentError, ~r/SECRET_KEY_BASE/, fn ->
          dev_endpoint(%{"SECRET_KEY_BASE" => refused})
        end
      end
    end

    test "without SECRET_KEY_BASE it is generated once per checkout, for its owner only" do
      tmp_dir = tmp_dir!()
      path = Path.join([tmp_dir, "build", "dev_secret_key_base"])

      for unset <- [nil, "", "  "] do
        key = RuntimeConfig.dev_secret_key_base!(unset, path)

        assert byte_size(key) >= 64
        assert key == String.trim(File.read!(path))
        # The same key on every start: a restart ends no session.
        assert RuntimeConfig.dev_secret_key_base!(unset, path) == key
      end

      assert Bitwise.band(File.stat!(path).mode, 0o777) == 0o600

      other = Path.join([tmp_dir, "another-checkout", "dev_secret_key_base"])
      refute RuntimeConfig.dev_secret_key_base!(nil, other) == File.read!(path)

      # An exported key wins and writes nothing.
      exported = Path.join(tmp_dir, "never-written")
      assert RuntimeConfig.dev_secret_key_base!(@sound_key, exported) == @sound_key
      refute File.exists?(exported)
    end

    test "a stored key that is too short is refused, naming the file" do
      tmp_dir = tmp_dir!()
      path = Path.join(tmp_dir, "dev_secret_key_base")
      File.write!(path, "short\n")

      error =
        assert_raise ArgumentError, fn -> RuntimeConfig.dev_secret_key_base!(nil, path) end

      assert error.message =~ path
      assert error.message =~ "SECRET_KEY_BASE"
    end

    test "the generated key lives where git and the image build never look" do
      path = RuntimeConfig.dev_secret_key_base_path()

      assert path == "_build/dev_secret_key_base"

      for ignore <- [".gitignore", ".dockerignore"] do
        assert ignore |> File.read!() |> String.split("\n") |> Enum.member?("/_build/"),
               "#{ignore} no longer leaves out /_build/, where #{path} is written"
      end
    end
  end

  # User story (security review 2026-11, N-01):
  # As an operator who starts a Compose stack,
  # I want every key, token and password it runs with to come from me,
  # so that none of them stands in the public repository.
  #
  # Acceptance criteria, read from both parsed Compose files:
  # - A variable or build argument named as a key, token, password or secret
  #   holds the one value the operator sets, whole; without it the variable
  #   is empty, or Compose refuses to start. The same holds for the password
  #   in an address such as DATABASE_URL.
  # - No service reads its variables from a file the repository could hold.
  # - A public value is listed in @public_secrets with its reason, and
  #   still is one.
  describe "the secrets a Compose stack runs with" do
    @public_secrets %{
      {"docker-compose.dev.yml", "db", "POSTGRES_PASSWORD"} =>
        "the development database's password, published on loopback only (SECURITY.md)"
    }

    test "come from the operator, in both files" do
      stated =
        for path <- ComposeFile.paths(),
            {service, name} <- stated_secrets(ComposeFile.read!(path)),
            do: {path, service, name}

      assert Enum.sort(stated) == Enum.sort(Map.keys(@public_secrets))
    end

    test "are found where the file states one, however it is spelled" do
      for {name, service} <- [
            {"KEY_BASE", ~S(environment: {KEY_BASE: "k7Qmk7Qmk7Qm"})},
            {"SECRET_KEY_BASE", ~S(environment: {SECRET_KEY_BASE: "${SECRET_KEY_BASE:-k7Qm}"})},
            {"SECRET_KEY_BASE", ~S(environment: {SECRET_KEY_BASE: "${SECRET_KEY_BASE-k7Qm}"})},
            {"API_TOKEN", ~S(environment: {API_TOKEN: "${API_TOKEN:-${OTHER:-k7Qm}}"})},
            {"API_TOKEN", ~S(environment: {API_TOKEN: "${API_TOKEN:+k7Qm}"})},
            {"API_TOKENS", ~S(environment: {API_TOKENS: "script=k7Qm,${API_TOKENS:-}"})},
            {"UI_PASSWORD", ~S(environment: ["UI_PASSWORD=k7Qm"])},
            {"SIGNING_SALT", "environment: {SIGNING_SALT: 12345678}"},
            {"SMTP_PWD", ~S(environment: {SMTP_PWD: "k7Qm"})},
            {"SERVICE_PIN", "environment: {SERVICE_PIN: 4711}"},
            {"DATABASE_URL", ~S(environment: {DATABASE_URL: "postgres://app:k7Qm@db/app"})},
            {"RELEASE_COOKIE", ~S(build: {context: ".", args: {RELEASE_COOKIE: "k7Qm"}})},
            {"env_file", "env_file: docker/shared.env"}
          ] do
        assert stated_secrets(compose_app(service)) == [{"app", name}], service
      end

      for service <- [
            ~S(environment: {SECRET_KEY_BASE: "${SECRET_KEY_BASE:?set it in .env}"}),
            ~S(environment: {UI_PASSWORD: "${UI_PASSWORD:-}", API_TOKEN: "$API_TOKEN"}),
            ~S(environment: [API_TOKEN]),
            ~S(environment: {DATABASE_URL: "postgres://app:${DB_PASSWORD:?set it}@db/app"}),
            ~S(environment: {PHX_HOST: "${PHX_HOST:-localhost}", API_PRINCIPAL: mcp}),
            "env_file: .env"
          ] do
        assert stated_secrets(compose_app(service)) == [], service
      end
    end
  end

  test "the documents say what the development configuration signs with and serves" do
    flat = fn path -> path |> File.read!() |> String.replace(~r/\s+/, " ") end

    readme = flat.("README.md")
    assert readme =~ "`_build/dev_secret_key_base`"
    assert readme =~ "`#{@switch}=on`"
    refute readme =~ "a key the repository publishes"

    security = flat.("SECURITY.md")
    assert security =~ "`_build/dev_secret_key_base`"
    assert security =~ "`#{@switch}`"
    refute security =~ "`SECRET_KEY_BASE` committed in `config/dev.exs`"
    refute security =~ "the same public session key"

    refute flat.("docs/llms.txt") =~ "session key is public"

    for path <- [
          "docs/home-deployment.md",
          "docs/de/home-deployment.md",
          "docker-compose.dev.yml"
        ] do
      text = flat.(path)
      refute text =~ "public session key", path
      refute text =~ "öffentlicher Sitzungsschlüssel", path
      refute text =~ "committed in `config/dev.exs`", path
      refute text =~ "eingecheckten `SECRET_KEY_BASE`", path
    end
  end

  # -- helpers -----------------------------------------------------------------

  # A directory of the test's own outside the checkout, removed afterwards.
  defp tmp_dir! do
    dir =
      Path.join(System.tmp_dir!(), "dev-signing-key-#{System.unique_integer([:positive])}")

    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    dir
  end

  # What a server run from source gives the endpoint under the given
  # environment (nil unsets a variable).
  defp dev_endpoint(env) do
    %{@switch => nil, "SECRET_KEY_BASE" => @sound_key}
    |> Map.merge(env)
    |> BootConfig.source_run!()
    |> Keyword.fetch!(@endpoint_mod)
  end

  defp compose_app(service),
    do: ComposeFile.parse!("services:\n  app:\n    " <> service)

  # The secrets a parsed Compose file states itself, as `{service, variable}`:
  # each is evaluated once with nothing set by the operator, where it must be
  # empty or refused, and once with every variable set, where it must be one
  # of them, whole.
  defp stated_secrets(compose) do
    for {service, spec} <- compose["services"], name <- stated_by(spec), do: {service, name}
  end

  defp stated_by(spec) do
    build = if is_map(spec["build"]), do: spec["build"]["args"]
    files = spec["env_file"] |> List.wrap() |> Enum.reject(&(&1 == ".env"))

    named =
      for part <- [spec["environment"], build],
          set = ComposeFile.variables(part, &"<#{&1}>"),
          {name, unset} <- ComposeFile.variables(part, %{}),
          not operators?(secret(name, unset), secret(name, set[name])),
          do: name

    named ++ if(files == [], do: [], else: ["env_file"])
  end

  # The secret in a variable's value: the value of one named as a secret, the
  # password of an address, or nothing.
  defp secret(_name, {:required, _message}), do: nil
  defp secret(_name, nil), do: nil

  defp secret(name, value) do
    if CredentialName.secret_variable?(name) do
      value
    else
      case Regex.run(~r{://[^/@]*?:([^/@]*)@}, value) do
        [_address, password] -> password
        nil -> nil
      end
    end
  end

  defp operators?(unset, set),
    do: unset in [nil, ""] and (is_nil(set) or set =~ ~r/\A(<\w+>)?\z/)

  # An endpoint compiled the way Phoenix compiles PortfolixirWeb.Endpoint: the
  # flag is read when the module is compiled, so the probe is compiled here,
  # with the value the development configuration gave it.
  defp start_probe!(name, debug_errors) do
    Application.put_env(:portfolixir, name,
      debug_errors: debug_errors,
      secret_key_base: @probe_key,
      server: false
    )

    on_exit(fn -> Application.delete_env(:portfolixir, name) end)

    Code.compile_quoted(
      quote do
        defmodule unquote(name) do
          use Phoenix.Endpoint, otp_app: :portfolixir

          plug(:answer)

          def answer(conn, _opts),
            do: Plug.Conn.send_resp(conn, 404, "the endpoint's own pipeline")
        end
      end
    )

    start_supervised!(name)
    name
  end

  # The debugger's own action request, signed with the probe's own key.
  defp debugger_action(probe) do
    handler = {Kernel, :send, [self(), :debugger_action_ran]}
    token = Plug.Crypto.sign(@probe_key, "plug-debugger-actions", handler)

    :post
    |> Plug.Test.conn(
      "/__plug__/debugger/action",
      "encoded_handler=" <> URI.encode_www_form(token)
    )
    |> put_req_header("content-type", "application/x-www-form-urlencoded")
    |> probe.call(probe.init([]))
  end
end
