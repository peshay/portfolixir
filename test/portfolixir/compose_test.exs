defmodule Portfolixir.ComposeTest do
  # The two Compose files, .env.example, and what the deployment guide says of
  # them.
  use ExUnit.Case, async: true

  alias Portfolixir.ComposeFile
  alias Portfolixir.CredentialName
  alias Portfolixir.DocsHandbook
  alias Portfolixir.RepositoryFiles

  @release "docker-compose.yml"
  @development "docker-compose.dev.yml"

  setup_all do
    files = Map.new(ComposeFile.paths(), &{&1, ComposeFile.read!(&1)})
    %{files: files, services: Map.new(files, fn {path, file} -> {path, file["services"]} end)}
  end

  # User story (E25 S2, F08):
  # As an operator who starts the development stack on a machine in a network,
  # I want both Compose files to publish every port on loopback only,
  # so that the development app and its database, which run on public
  # development secrets, are never reachable from the rest of the network.
  #
  # Acceptance criteria, read from the parsed files:
  # - Every entry of every service's `ports:` names 127.0.0.1, in the short
  #   form or the long one; no service shares the host's network or stands in
  #   one that gives it an address of its own; no part of a service is taken
  #   from another file. The two files are the repository's only ones.
  # - The deployment publishes no database port.
  # - SECURITY.md names the development stack's public secrets.
  test "every published port in both Compose files is on loopback", %{files: files} do
    for {path, compose} <- files do
      assert for({name, %{"ports" => _}} <- compose["services"], do: name) != [],
             "#{path} publishes no port at all"

      assert {path, beyond_loopback(compose)} == {path, []}
    end

    refute Map.has_key?(files[@release]["services"]["db"], "ports")

    compose_files =
      Enum.filter(
        RepositoryFiles.tracked(),
        &(&1 =~ ~r/(^|\/)(docker-)?compose(\.[\w.-]+)?\.ya?ml$/)
      )

    assert Enum.sort(compose_files) == Enum.sort(ComposeFile.paths())

    security = DocsHandbook.text!("SECURITY.md")
    assert security =~ "`docker-compose.dev.yml`"
    assert security =~ "a public database password"
  end

  test "a port published beyond loopback is found in every form Compose reads" do
    for {name, service} <- [
          {"a comment line before the entry",
           """
           ports:
             # the application
             - "4000:4000"
           """},
          {"a second entry",
           """
           ports:
             - "127.0.0.1:4000:4000"
             - "4001:4001"
           """},
          {"the one-line form", ~s(ports: ["5432:5432"])},
          {"every interface by name", ~s(ports: ["0.0.0.0:4000:4000"])},
          {"every IPv6 interface", ~s(ports: ["[::]:4000:4000"])},
          {"a port alone", "ports: [4000]"},
          {"an address the operator's shell names", ~S(ports: ["${BIND:-127.0.0.1}:4000:4000"])},
          {"the long form without an address",
           """
           ports:
             - target: 4000
               published: "4000"
           """},
          {"the long form on every interface",
           """
           ports:
             - {target: 4000, published: "4000", host_ip: 0.0.0.0}
           """},
          {"the host's network", "network_mode: host"},
          {"an address in the local network", "networks: [lan]"},
          {"a part of another file", "extends: {file: other.yml, service: app}"}
        ] do
      compose =
        ComposeFile.parse!("""
        networks:
          lan: {driver: macvlan}
        services:
          app:
        #{indent(service, 4)}
        """)

      problems = beyond_loopback(compose)
      assert Enum.any?(problems, &(&1 =~ "app")), "#{name}: #{inspect(problems)}"
    end

    merged = """
    x-open: &open
      ports: ["4000:4000"]
    services:
      app:
        <<: *open
    """

    assert [_] = merged |> ComposeFile.parse!() |> beyond_loopback()
    assert [_] = beyond_loopback(%{"include" => ["other.yml"], "services" => %{}})

    loopback = """
    services:
      app:
        ports:
          # this machine only
          - "127.0.0.1:4000:4000"
          - "127.0.0.1:4001-4002:4001-4002/tcp"
          - {target: 4003, published: "4003", host_ip: 127.0.0.1}
      db:
        expose: [5432]
    """

    assert loopback |> ComposeFile.parse!() |> beyond_loopback() == []
  end

  # User story (security review 2026-10-12, H09):
  # As the operator whose instance answers on the network,
  # I want the app's descriptor limit above the listener's own cap on
  # connections,
  # so that a flood of connections meets the listener's bound, which
  # listener_bounds_test.exs holds, and never a process out of descriptors.
  test "both Compose files give the app a descriptor limit above the listener's cap",
       %{services: services} do
    bounds = Application.fetch_env!(:portfolixir, PortfolixirWeb.Endpoint)[:http]
    bounds = bounds[:thousand_island_options]
    cap = bounds[:num_acceptors] * bounds[:num_connections]

    for {path, services} <- services do
      limits = services["app"]["ulimits"]["nofile"]
      assert limits == %{"soft" => 4_096, "hard" => 4_096}, path
      assert limits["soft"] > cap, path
    end
  end

  # User story (#932):
  # As an operator or contributor who runs the production stack and the
  # development stack from one checkout,
  # I want the development stack to be a Compose project of its own, with a
  # database volume of its own,
  # so that the documented development reset never deletes the production
  # database, and neither stack replaces the other's containers.
  #
  # Acceptance criteria:
  # - docker-compose.dev.yml names its own project, and declares no volume
  #   docker-compose.yml declares, so the data stays apart even when one
  #   project name is forced on both (COMPOSE_PROJECT_NAME, -p).
  # - docker-compose.yml names no project and keeps the database volume
  #   `portfolixir-postgres-data`, the one existing deployments hold: a
  #   renamed one would come up empty on the next upgrade.
  # - The deployment guide (EN, DE) and the development guide name the
  #   development project, and the development reset is the development
  #   file's `down -v`.
  # - The move off the development stack (EN, DE) reaches an instance from
  #   before #760 through the production stack's project, where its database
  #   still lives, and never through the development file, whose project no
  #   longer holds it.
  test "the development stack's project and database volume are its own", %{files: files} do
    %{@release => release, @development => development} = files

    refute Map.has_key?(release, "name"), "a project name would rename every deployed volume"
    assert Map.has_key?(release["volumes"], "portfolixir-postgres-data")

    assert release["services"]["db"]["volumes"] ==
             ["portfolixir-postgres-data:/var/lib/postgresql"]

    assert development["name"] == "portfolixir-dev"

    shared = Map.take(development["volumes"], Map.keys(release["volumes"]))
    assert shared == %{}, "both stacks declare #{inspect(Map.keys(shared))}"

    for {path, heading} <- [
          {"docs/home-deployment.md", "### Moving off the development stack"},
          {"docs/de/home-deployment.md", "### Umzug vom Entwicklungs-Stack"}
        ] do
      guide = File.read!(path)
      assert guide =~ "`portfolixir-dev`", path
      assert guide =~ "docker compose -f docker-compose.dev.yml down -v", path

      move = section(guide, heading)
      dump = "pg_dump -U postgres -d portfolixir_dev --format=custom"
      assert move =~ "docker compose exec -T db \\\n  #{dump}", path
      assert move =~ ~r/^docker compose down -v$/m, path
      refute move =~ "docker-compose.dev.yml", path
    end

    guide = File.read!("docs/development/guide.md")
    assert guide =~ "`portfolixir-dev`"
    assert guide =~ "`docker compose -f docker-compose.dev.yml down -v`"
  end

  # User story (#1017):
  # As a stranger following the README or the deployment guide to a reset,
  # I want every command that deletes the production stack's volumes to come
  # after a warning and a backup, and the contributor workflow to run and reset
  # the development stack,
  # so that no documented step deletes an instance's data without a copy.
  #
  # Acceptance criteria:
  # - In every Markdown document at the root and under docs/, and in
  #   llms.txt, each production `docker compose down -v` (the development
  #   reset names its file) comes after a `pg_dump` and a `pg_restore --list`
  #   of the file it wrote, in its own section.
  # - The README's Compose section and the deployment guide's reset (EN, DE)
  #   name the two volumes `down -v` deletes, and back both up with the
  #   documented commands: the `pg_dump` of the production database and the
  #   logos' `tar`.
  # - CONTRIBUTING.md's Docker workflow starts and resets the development
  #   stack, `portfolixir-dev`, and names no production `up` or `down`.
  test "every documented production reset comes after a backup" do
    production_reset = ~r/^docker compose down -v$/m
    documents = Path.wildcard("*.md") ++ Path.wildcard("docs/**/*.md") ++ ["docs/llms.txt"]

    for path <- documents,
        text = File.read!(path),
        text =~ production_reset,
        part <- markdown_sections(text),
        part =~ production_reset do
      [before | _] = String.split(part, production_reset, parts: 2)
      assert before =~ "pg_dump -U", "#{path}: a `down -v` with no backup before it"
      assert before =~ "pg_restore --list <", "#{path}: a `down -v` before the backup is read"
    end

    for {path, heading} <- [
          {"README.md", "### Run with Docker Compose"},
          {"docs/home-deployment.md", "## Reset"},
          {"docs/de/home-deployment.md", "## Zurücksetzen"}
        ] do
      [before, _after] =
        path |> File.read!() |> section(heading) |> String.split(production_reset)

      for backup <- [
            "pg_dump -U portfolixir -d portfolixir_prod --format=custom",
            "tar -C /var/lib/portfolixir/logos -cf - .",
            "`portfolixir-postgres-data`",
            "`portfolixir-logos`"
          ] do
        assert before =~ backup, "#{path}: #{backup}"
      end
    end

    contributing = File.read!("CONTRIBUTING.md")
    assert contributing =~ "docker compose -f docker-compose.dev.yml up --build"
    assert contributing =~ "docker compose -f docker-compose.dev.yml down -v"
    assert contributing =~ "`portfolixir-dev`"
    refute contributing =~ ~r/^docker compose (up|down)\b/m
  end

  # User story (PRD NFR-5):
  # As an operator who runs the documented deployment always on,
  # I want the database, the application and the companion to come back by
  # themselves after a crash or a reboot of the host, with PostgreSQL as the
  # one store among them,
  # so that the instance is there when I or my agent ask for it.
  #
  # Acceptance criteria:
  # - docker-compose.yml has exactly these three services, each restarted
  #   unless it was stopped by hand; the database is PostgreSQL's image.
  test "the deployment's three services restart by themselves", %{services: services} do
    services = services[@release]

    assert Map.new(services, fn {name, service} -> {name, service["restart"]} end) ==
             Map.new(~w(app db mcp), &{&1, "unless-stopped"})

    assert services["db"]["image"] =~ ~r/^postgres:/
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

  # User story (ADR-0045 §1 and §2; #1026; E25 S7, F23, G26 and T-8; Sprint 17
  # A1, #992):
  # As the operator who configures the Compose deployment in .env,
  # I want every setting passed on by docker-compose.yml, the companion's
  # switch and profile and further API tokens by both files, and each carried
  # by the example environment I copy, at the default it has without it,
  # so that setting one takes a line in .env, and leaving it out changes
  # nothing: the password I wrote there switches the login on, a companion I
  # made read-only does not write, and a copied file starts the agent's full
  # one. What a release reads of the app's environment is
  # release_config_test.exs's subject.
  test "Compose passes each setting on, and .env.example carries it",
       %{services: services} do
    shipped = dotenv()

    for {paths, service, name, carried, default, {set, passed}} <- [
          {ComposeFile.paths(), "app", "PORTFOLIXIR_API_TOKENS", "", "", {"cli=t", "cli=t"}},
          {[@release], "app", "PORTFOLIXIR_UI_PASSWORD", "", "",
           {"synthetic-password", "synthetic-password"}},
          {[@release], "app", "PHX_HOST", "localhost", "localhost",
           {"nas.example", "nas.example"}},
          {[@release], "app", "PHX_FORCE_SSL", "false", "false", {"true", "true"}},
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

    # Left out it is empty, which the app reads as the 30 days .env.example names.
    name = "PORTFOLIXIR_SESSION_DAYS"
    given = &ComposeFile.environment(services[@release]["app"], &1)[name]
    assert {given.(%{}), given.(shipped), given.(%{name => "7"})} == {"", "30", "7"}, name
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

  # User story (security review 2026-10-12, H09, H70, K03):
  # As the operator who follows the deployment guide,
  # I want it to say how the containers' logs are rotated, what a run outside
  # Compose has to do itself, that the port sits behind a reverse proxy with
  # header timeouts, and how TLS to a database elsewhere is set,
  # so that neither the disk nor a connection depends on what I did not know.
  test "the deployment guide names log rotation, the proxy's timeouts and database TLS" do
    for {page, sentences} <- [
          {"docs/home-deployment.md",
           ["`local` log driver", "outside Compose", "header timeouts"]},
          {"docs/de/home-deployment.md",
           ["`local`-Log-Treiber", "außerhalb von Compose", "Header-Timeouts"]}
        ] do
      guide = DocsHandbook.text!(page)
      sentences = ["`DATABASE_SSL`", "`DATABASE_SSL_CA_FILE`", "sslmode", "HTTP/2" | sentences]
      assert Enum.reject(sentences, &String.contains?(guide, &1)) == [], page
    end
  end

  # A Markdown document's sections: a new one starts at every heading outside
  # a code fence, where a line opening with `# ` is a shell comment.
  defp markdown_sections(markdown) do
    markdown
    |> String.split("\n")
    |> Enum.reduce({[[]], false}, fn line, {[current | done], fenced} ->
      cond do
        String.starts_with?(line, "```") -> {[[line | current] | done], not fenced}
        not fenced and line =~ ~r/^\#{1,6} / -> {[[line], current | done], fenced}
        true -> {[[line | current] | done], fenced}
      end
    end)
    |> elem(0)
    |> Enum.map(&(&1 |> Enum.reverse() |> Enum.join("\n")))
  end

  # A Markdown section: from its heading up to the next `##` or `###`
  # heading (a `#` line inside a code block is a shell comment).
  defp section(markdown, heading) do
    [_before, rest] = String.split(markdown, heading, parts: 2)
    rest |> String.split(~r/^\#{2,3} /m, parts: 2) |> hd()
  end

  # Where a parsed Compose file makes a service reachable from other machines,
  # or leaves it to another file.
  defp beyond_loopback(compose) do
    own_address =
      for {name, network} <- compose["networks"] || %{},
          (network["driver"] || "bridge") != "bridge" or network["driver_opts"] != nil,
          do: name

    published =
      for {name, service} <- compose["services"],
          problem <- reachable(service, own_address),
          do: "#{name}: #{problem}"

    published ++ for(other <- List.wrap(compose["include"]), do: "includes #{inspect(other)}")
  end

  defp reachable(service, own_address) do
    ports =
      for port <- service["ports"] || [], not loopback?(port), do: "publishes #{inspect(port)}"

    networks = service["networks"] || []
    networks = if is_map(networks), do: Map.keys(networks), else: networks

    ports ++
      for(name <- networks, name in own_address, do: "has its own address in #{name}") ++
      if(service["network_mode"] == "host", do: ["shares the host's network"], else: []) ++
      if(service["extends"], do: ["extends #{inspect(service["extends"])}"], else: [])
  end

  defp loopback?(%{} = port), do: port["host_ip"] == "127.0.0.1"
  defp loopback?(port), do: is_binary(port) and String.starts_with?(port, "127.0.0.1:")

  defp indent(text, columns) do
    text
    |> String.split("\n", trim: true)
    |> Enum.map_join("\n", &(String.duplicate(" ", columns) <> &1))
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
