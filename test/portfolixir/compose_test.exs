defmodule Portfolixir.ComposeTest do
  # The two Compose files, .env.example, and what the deployment guide says of
  # them.
  use ExUnit.Case, async: true

  alias Portfolixir.ComposeFile
  alias Portfolixir.CredentialName
  alias Portfolixir.DocsHandbook

  @release "docker-compose.yml"
  @development "docker-compose.dev.yml"

  setup_all do
    %{services: Map.new(ComposeFile.paths(), &{&1, ComposeFile.read!(&1)["services"]})}
  end

  # User story (security review 2026-10-12, H70):
  # As the operator who runs the documented Compose deployment,
  # I want every container's log rotated,
  # so that a client that makes the application log a lot cannot fill the
  # disk the database lives on.
  #
  # Acceptance criteria:
  # - Every service of docker-compose.yml and docker-compose.dev.yml logs
  #   through Docker's `local` driver, at most five files of 10 MB each.
  # - The deployment guide (EN, DE) says how the logs are rotated in Compose
  #   and that a run outside Compose rotates its own.
  test "every service of both Compose files rotates its container log", %{services: services} do
    rotated = %{"driver" => "local", "options" => %{"max-size" => "10m", "max-file" => "5"}}
    every_service = %{"app" => rotated, "db" => rotated, "mcp" => rotated}

    for {path, services} <- services do
      assert Map.new(services, fn {name, service} -> {name, service["logging"]} end) ==
               every_service,
             path
    end
  end

  # User story (ADR-0045 §2; #1026; E25 S7, F23, G26 and T-8; Sprint 17 A1,
  # #992):
  # As the operator who configures the Compose deployment in .env,
  # I want every setting passed on by docker-compose.yml, the companion's
  # switch and profile and further API tokens by both files, and each carried
  # by the example environment I copy, at the default it has without it,
  # so that setting one takes a line in .env, and leaving it out changes
  # nothing: a companion I made read-only does not write, and a copied file
  # starts the agent's full one. What a release reads of the app's environment
  # is release_config_test.exs's subject.
  test "Compose passes each setting on, and .env.example carries it",
       %{services: services} do
    shipped = dotenv()

    for {paths, service, name, carried, default, {set, passed}} <- [
          {ComposeFile.paths(), "app", "PORTFOLIXIR_API_TOKENS", "", "", {"cli=t", "cli=t"}},
          {[@release], "app", "PORTFOLIXIR_ALLOWED_HOSTS", "", "app,",
           {"nas.example", "app,nas.example"}},
          {[@release], "app", "PORTFOLIXIR_TRUSTED_PROXIES", "", "",
           {"172.18.0.1", "172.18.0.1"}},
          {[@release], "app", "PORTFOLIXIR_BACKGROUND_FETCH", "", "", {"off", "off"}},
          {[@release], "mcp", "PORTFOLIXIR_MCP_ALLOWED_HOSTS", "", "",
           {"mcp.example", "mcp.example"}},
          {ComposeFile.paths(), "mcp", "PORTFOLIXIR_MCP_READ_ONLY", "false", "false",
           {"true", "true"}},
          {ComposeFile.paths(), "mcp", "PORTFOLIXIR_MCP_PROFILE", "", "", {"book", "book"}}
        ] do
      assert shipped[name] == carried, ".env.example: #{name}"

      for path <- paths do
        given = &ComposeFile.environment(services[path][service], &1)[name]

        assert {given.(%{}), given.(shipped), given.(%{name => set})} ==
                 {default, default, passed},
               "#{path}: #{name}"
      end
    end
  end

  # User story (ADR-0045 §2; E25 S7, F23 and G26):
  # As an operator starting the documented Compose deployment,
  # I want the companion to reach the app under its Compose name, and its
  # writes to be journaled under its own,
  # so that the first `docker compose up` works instead of answering 421 or
  # redirecting to HTTPS the Compose network does not have.
  test "the companion reaches the app as app and is journaled as mcp", %{services: services} do
    app = services[@release]["app"]["environment"]
    mcp = services[@release]["mcp"]["environment"]

    assert mcp["PORTFOLIXIR_API_BASE_URL"] == "http://app:4000"
    assert app["PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS"] == "app"
    assert app["PORTFOLIXIR_API_PRINCIPAL"] == "mcp"
    assert mcp["PORTFOLIXIR_API_TOKEN"] == app["PORTFOLIXIR_API_TOKEN"]

    assert services[@development]["app"]["environment"]["PORTFOLIXIR_ALLOWED_HOSTS"] == "app"
  end

  # User story (security review 2026-10-12, H18):
  # As the operator who copies .env.example for the Compose deployment,
  # I want the stack unable to start on the database password it ships, and
  # the file to say how to make one,
  # so that the bootstrap superuser never runs on a string printed in the
  # repository.
  test "the stack does not start until a database password is set", %{services: services} do
    given = &ComposeFile.environment(services[@release][&1], dotenv())
    refused = {:required, "set POSTGRES_PASSWORD in .env"}

    assert given.("db")["POSTGRES_PASSWORD"] == refused
    assert given.("app")["DATABASE_URL"] == refused
    assert File.read!(".env.example") =~ "openssl rand -hex 32"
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

  # User story (security review 2026-10-12, H70, K03):
  # As the operator who follows the deployment guide,
  # I want it to say how the containers' logs are rotated, what a run outside
  # Compose has to do itself, and how TLS to a database elsewhere is set,
  # so that neither the disk nor the connection depends on what I did not
  # know.
  test "the deployment guide names log rotation and TLS to the database" do
    for {page, sentences} <- [
          {"docs/home-deployment.md", ["`local` log driver", "outside Compose"]},
          {"docs/de/home-deployment.md", ["`local`-Log-Treiber", "außerhalb von Compose"]}
        ] do
      guide = DocsHandbook.text!(page)
      sentences = ["`DATABASE_SSL`", "`DATABASE_SSL_CA_FILE`", "sslmode" | sentences]
      assert Enum.reject(sentences, &String.contains?(guide, &1)) == [], page
    end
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

  defp dotenv, do: ".env.example" |> File.read!() |> ComposeFile.dotenv()
end
