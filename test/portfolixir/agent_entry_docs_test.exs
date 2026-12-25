defmodule Portfolixir.AgentEntryDocsTest do
  # What an agent reads that installs, connects and recommends Portfolixir:
  # docs/llms.txt, served at the docs site's root, the README, the deployment
  # guide and the "Connect an agent" page, in English and German. The schema
  # figures the entry states are held to the measured ones by the companion's
  # own test (mcp-server/test/llms-entry.test.ts).
  use ExUnit.Case, async: true
  @moduletag :sweep

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias Portfolixir.ComposeFile
  alias Portfolixir.DocsHandbook

  @site "https://portfolixir.app"
  @repo "https://github.com/peshay/portfolixir"

  @readme "README.md"
  @llms "docs/llms.txt"
  @guide "docs/home-deployment.md"
  @guide_de "docs/de/home-deployment.md"
  @connect "docs/integration/connect-an-agent.md"
  @connect_de "docs/de/integration/connect-an-agent.md"

  # A site URL resolves when docs/ holds the page it renders from: a .html
  # page from its .md (or .html) source, any other file as itself.
  defp page_exists?("/" <> path) do
    path = path |> String.split("#") |> hd()

    cond do
      path == "" ->
        File.exists?("docs/index.md")

      String.ends_with?(path, ".html") ->
        base = String.replace_suffix(path, ".html", "")
        File.exists?("docs/#{base}.md") or File.exists?("docs/#{path}")

      true ->
        File.exists?("docs/#{path}")
    end
  end

  # User story (A5, #982):
  # As an agent deciding whether to recommend Portfolixir and how to set it up,
  # I want one entry written for me at the docs site's root,
  # so that I can tell my user what it is, when it is the wrong choice, how to
  # install it, how to connect, what it costs to connect, and where to read on.
  #
  # Acceptance criteria:
  # - docs/llms.txt exists, is plain text Jekyll copies as it is (no front
  #   matter), and opens with the product's name and a one-line summary.
  # - It says when not to recommend it (no broker sync, no phone app, no
  #   hosted service, no advice), how to install it, how to connect the
  #   companion and pick a profile (PORTFOLIXIR_MCP_PROFILE with read, book
  #   and full), names both prompts, and gives the schema cost per profile.
  # - Every link it carries is the repository or a page of the docs site that
  #   exists in docs/, the API and MCP reference and the Connect page among
  #   them.
  # - It names the total across every portfolio as a read with no view
  #   (#1007, Sprint 18 plan D-5) and no longer sends the agent to create a
  #   view for it.
  test "llms.txt is the agent's entry and links only to pages that exist" do
    entry = File.read!(@llms)
    assert String.starts_with?(entry, "# Portfolixir\n\n> ")

    DocsHandbook.states!([
      {@llms,
       says: [
         "## When not to recommend it",
         "no broker or bank sync",
         "no phone app",
         "no hosted service",
         "no advice",
         "## Install",
         "docker compose up --build",
         "## Connect the MCP companion",
         "`PORTFOLIXIR_MCP_PROFILE`",
         "`read`",
         "`book`",
         "`full`",
         "A profile narrows the companion, not the API token.",
         "## Prompts",
         "`first_setup`",
         "`import_converter`",
         "`position_review`",
         "## What connecting costs",
         "## Read on",
         "The total across every portfolio needs no view: `portfolixir.views.valuation` without an id"
       ],
       gone: ["one created with `portfolixir.views.create`", "The view tools need a view."]}
    ])

    links =
      ~r/\]\((https?:\/\/[^)\s]+)\)/
      |> Regex.scan(entry, capture: :all_but_first)
      |> List.flatten()

    assert "#{@site}/integration/api-and-mcp.html" in links
    assert "#{@site}/integration/connect-an-agent.html" in links

    for link <- links do
      cond do
        link == @repo ->
          :ok

        String.starts_with?(link, @site <> "/") ->
          assert page_exists?(String.replace_prefix(link, @site, "")), "#{link} has no page"

        true ->
          flunk("llms.txt links outside the docs site and the repository: #{link}")
      end
    end
  end

  # User story (the launch tests of Sprints 17 to 20, D-1, #1037):
  # As the fresh agent that installs Portfolixir from the README and llms.txt
  # alone,
  # I want what I once had to find elsewhere written where I read,
  # so that I install by Compose, connect and lock the web UI without trying.
  #
  # Acceptance criteria:
  # - The README's Compose step names both tokens it means; the README and
  #   llms.txt say that the companion's profile goes in .env and the mcp
  #   service is recreated.
  # - The README, llms.txt and the deployment guide (EN, DE) say what the
  #   first build downloads and that a proxy reaches it, and agree on the UI
  #   password: set it for a Compose install.
  # - The README, llms.txt and the Connect pages (EN, DE) start the stack
  #   detached, never in the foreground, and name the Imports page's address;
  #   the README and llms.txt say the login asks only for the password. Both
  #   addresses are routes the router serves.
  # - The Connect pages name the HTTP transport: Streamable HTTP, POSTs to
  #   /mcp with both Accept types, stateless.
  # - The deployment guide (EN, DE) names the scheduled ECB exchange-rate
  #   fetch and the quote sync's switch among the outbound calls.
  test "the Compose route is told where an agent reads" do
    downloads =
      "Debian packages, Hex packages from hex.pm and npm packages from the npm registry"

    entry_says = [
      "`PORTFOLIXIR_MCP_PROFILE=book` in `.env`",
      "`docker compose up -d mcp`",
      downloads,
      "`HTTPS_PROXY`",
      "Set `PORTFOLIXIR_UI_PASSWORD` for a Compose install",
      "The login, at `/login`, asks only for `PORTFOLIXIR_UI_PASSWORD`",
      "there is no user name"
    ]

    started = [
      says: ["docker compose up --build -d", "`/imports`"],
      gone: [~r/docker compose up --build(?! -d)/]
    ]

    DocsHandbook.states!([
      {@readme,
       says: [
         "`PORTFOLIXIR_API_TOKEN`, `PORTFOLIXIR_MCP_TOKEN` and `SECRET_KEY_BASE` each from `openssl rand -base64 48`"
         | entry_says
       ]},
      {@llms,
       says: entry_says,
       gone: ["before the instance is reachable from anywhere but its own machine"]},
      {@guide,
       says: [
         downloads,
         "`HTTPS_PROXY`",
         "Set `PORTFOLIXIR_UI_PASSWORD` for a Compose install",
         "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml",
         "`config/prod.exs`"
       ]},
      {@guide_de,
       says: [
         "Debian-Pakete, Hex-Pakete von hex.pm und npm-Pakete aus der npm-Registry",
         "`HTTPS_PROXY`",
         "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml",
         "`config/prod.exs`"
       ]},
      {@connect,
       says: [
         "Streamable HTTP",
         "`application/json` and `text/event-stream`",
         "stateless",
         "`Mcp-Session-Id`"
       ]},
      {@connect_de,
       says: [
         "Streamable HTTP",
         "`application/json` und `text/event-stream`",
         "zustandslos",
         "`Mcp-Session-Id`"
       ]},
      {@readme, started},
      {@llms, started},
      {@connect, started},
      {@connect_de, started}
    ])

    routes = Enum.map(PortfolixirWeb.Router.__routes__(), & &1.path)
    assert ["/imports", "/login"] -- routes == []
  end

  # User story (#1172, the launch tests of Sprints 19 and 20):
  # As the fresh agent installing Portfolixir from source by the README and
  # llms.txt alone, through a shell nobody types into,
  # I want the route's conditions, its database, the order of its commands,
  # its login and the companion's start written where I read, and one answer
  # to whom it serves,
  # so that I find it where the Compose build cannot run, set up the right
  # database, lock the web UI without typing and get my shell back.
  #
  # Acceptance criteria:
  # - llms.txt's Install and the README's "Run from source" offer the route
  #   to a machine without Docker and to a host that reaches no Debian
  #   mirror: a `MIX_ENV=dev` server, not a release; `mix` reads no `.env`.
  #   llms.txt's "When not to recommend it" names it instead of ruling out a
  #   user who lacks Docker; the deployment guide (EN, DE) names it for a
  #   host without a second machine.
  # - The README (its prerequisites and "Run from source"), llms.txt's
  #   Install and the development guide name the database's floor.
  # - The README says the web UI asks for a login only with the password
  #   exported, generates it into a file only its owner can read, exports it
  #   from there, never as a literal, and sets every export before
  #   `mix deps.get`.
  # - It runs the server in the background with `nohup`, its process id in a
  #   file, and stops it; llms.txt names both and sends the agent there.
  # - The README and CONTRIBUTING.md start the companion with `node`, never
  #   `npm start`, whose banner precedes the JSON-RPC on stdout; the Connect
  #   pages' stdio section takes the token the instance runs with, from
  #   `.env` for Compose or the exported value.
  test "the from-source route is told where an agent reads" do
    floor = "PostgreSQL 15 or newer, with its contrib modules (btree_gist)"

    route = [
      "reaches no Debian mirror",
      "`MIX_ENV=dev`",
      "not a release",
      "`mix` reads no `.env`",
      "`PORTFOLIXIR_UI_PASSWORD`",
      floor
    ]

    node_only = [
      says: ["node mcp-server/dist/index.js"],
      gone: ["npm start --prefix mcp-server"]
    ]

    DocsHandbook.states!([
      {@readme, under: "### Prerequisites", says: [floor]},
      {@readme,
       under: "### Run from source",
       says:
         route ++
           [
             "The route for a machine without Docker, or a host where the Compose build",
             "asks for a login only when `PORTFOLIXIR_UI_PASSWORD` is exported before `mix phx.server`",
             "read -rs PORTFOLIXIR_UI_PASSWORD && export PORTFOLIXIR_UI_PASSWORD",
             "Set them before `mix ecto.setup`",
             "(umask 077 && openssl rand -base64 24 > ~/portfolixir-ui-password)",
             ~S|export PORTFOLIXIR_UI_PASSWORD="$(cat ~/portfolixir-ui-password)"|,
             "nohup mix phx.server > ~/portfolixir.log 2>&1 < /dev/null &",
             "echo $! > ~/portfolixir.pid",
             ~S|kill "$(cat ~/portfolixir.pid)"|,
             "Ctrl+C twice stops it"
           ]},
      {@llms,
       under: "## Install",
       says:
         route ++
           [
             "On a machine without Docker, or where the Compose build cannot run",
             ~s(the README's "Run from source" has the commands),
             "`umask 077`",
             "`openssl rand -base64 24`",
             "no command line and no shell history holds it",
             "`nohup`",
             "`kill`"
           ]},
      {@llms,
       under: "## When not to recommend it",
       says: [
         "Docker (Engine 28.3.3 or newer)",
         ~s(Without Docker, the README's "Run from source"),
         "a development server (`MIX_ENV=dev`), not a release",
         "Elixir 1.18 or newer",
         "PostgreSQL 15 or newer"
       ],
       gone: ["The user cannot run Docker (Engine 28.3.3 or newer) on a machine they control."]},
      {@guide, says: [~s(Without a second machine, the README's "Run from source")]},
      {@guide_de, says: ["Ohne zweiten Rechner startet „Run from source“"]},
      {"docs/development/guide.md", says: [floor]},
      {@readme, node_only},
      {"CONTRIBUTING.md", node_only},
      {@connect,
       says: [
         "the token the instance runs with: from `.env` for Compose, the value you exported for a server run from source"
       ],
       gone: ["from the instance's `.env`", "PORTFOLIXIR_API_TOKEN from .env>"]},
      {@connect_de,
       says: [
         "dem Token, mit dem die Instanz läuft: aus der `.env` für Compose, dem Wert, den Sie für einen aus dem Quellcode gestarteten Server exportiert haben"
       ],
       gone: ["aus der `.env` der Instanz", "PORTFOLIXIR_API_TOKEN aus .env>"]}
    ])

    from_source = DocsHandbook.section!(@readme, "### Run from source")
    [exports, _rest] = String.split(from_source, "mix deps.get", parts: 2)

    for export <- [
          "export DATABASE_NAME=",
          "read -rs PORTFOLIXIR_UI_PASSWORD",
          "export PORTFOLIXIR_API_TOKEN="
        ] do
      assert exports =~ export, "README: #{export} does not stand before mix deps.get"
    end

    passwords =
      Regex.scan(~r/PORTFOLIXIR_UI_PASSWORD=(\S*)/, from_source, capture: :all_but_first)

    assert passwords != []
    for [value] <- passwords, do: assert(String.starts_with?(value, "\"$("), value)
  end

  # User story (#1172, the Sprint 20 launch test, finding 1):
  # As the fresh agent installing Portfolixir from source,
  # I want the port and the database settings named where I read to be the
  # ones the server reads, and its fixed database login said to be fixed,
  # so that I move the port without reading config/dev.exs, point the route at
  # the right database, and look for no variable that changes its user.
  #
  # Acceptance criteria:
  # - config/dev.exs reads PORT, DATABASE_NAME, DATABASE_HOST and
  #   DATABASE_PORT, each with a default, and no DATABASE_URL, and fixes the
  #   user and the password `postgres`.
  # - The README's "Run from source" and llms.txt's Install name each with its
  #   default, and the deployment guide (EN, DE) has a table of the four.
  # - These, and .env.example, say the user and the password are fixed; none
  #   lists them among the defaults. .env.example says this route reads no
  #   DATABASE_URL and carries no line of it.
  # - The migrations need the database floor the documents name: PostgreSQL 15
  #   (`NULLS NOT DISTINCT`) with its contrib modules (`btree_gist`).
  test "the from-source documents name the settings config/dev.exs reads" do
    dev = File.read!("config/dev.exs")
    names = ~w(PORT DATABASE_NAME DATABASE_HOST DATABASE_PORT)

    defaults =
      for [name, default] <-
            Regex.scan(~r/System\.get_env\("([A-Z_]+)", "([^"]+)"\)/, dev,
              capture: :all_but_first
            ),
          name in names,
          into: %{},
          do: {name, default}

    assert names -- Map.keys(defaults) == [],
           "config/dev.exs reads with a default: #{inspect(defaults)}"

    refute dev =~ ~s("DATABASE_URL")
    assert dev =~ ~r/username: "postgres",\s+password: "postgres",/

    fixed =
      "user `postgres` with password `postgres`, which `config/dev.exs` fixes: " <>
        "no variable changes them"

    settings = [
      "`PORT` (default `#{defaults["PORT"]}`)",
      "`#{defaults["DATABASE_NAME"]}` on `#{defaults["DATABASE_HOST"]}:#{defaults["DATABASE_PORT"]}`",
      "`DATABASE_NAME`",
      "`DATABASE_HOST`",
      "`DATABASE_PORT`",
      fixed
    ]

    table = for {name, default} <- defaults, do: "| `#{name}` | `#{default}` |"

    DocsHandbook.states!([
      {@readme,
       under: "### Run from source", says: settings, gone: ["user and password `postgres`"]},
      {@llms, under: "## Install", says: settings, gone: ["user and password `postgres`"]},
      {@guide, says: [fixed | table]},
      {@guide_de,
       says: [
         "Benutzer `postgres` mit dem Passwort `postgres`, die `config/dev.exs` festlegt: " <>
           "keine Variable ändert sie"
         | table
       ]}
    ])

    env_example = File.read!(".env.example")
    refute env_example =~ ~r/^DATABASE_URL=/m

    comments = comment_text(env_example)

    for said <- [
          "reads no .env and no DATABASE_URL",
          "DATABASE_NAME, DATABASE_HOST and DATABASE_PORT",
          "user postgres with password postgres, which config/dev.exs fixes"
        ] do
      assert comments =~ said, ".env.example: #{said}"
    end

    refute comments =~ "reads DATABASE_URL directly"
    refute comments =~ "user and password postgres"

    migrations = "priv/repo/migrations/*.exs" |> Path.wildcard() |> Enum.map(&File.read!/1)

    for needs <- ["NULLS NOT DISTINCT", "CREATE EXTENSION IF NOT EXISTS btree_gist"],
        do: assert(Enum.any?(migrations, &(&1 =~ needs)), needs)
  end

  # User story (the Sprint 20 launch test, finding 4):
  # As an agent that knows the import_converter prompt only from the pages,
  # I want them to name the file the prompt has me write as the prompt does,
  # so that I do not write a CSV, which carries no ISIN and books in EUR
  # only, for an export the prompt sends to JSON v1.
  #
  # Acceptance criteria:
  # - The prompt states that the CSV carries no ISIN and books every row in
  #   EUR, sends an export in another currency to the JSON v1 variant, and
  #   keeps that variant for other currencies and for ISINs.
  # - The README's "How your data gets in", llms.txt's Prompts and the
  #   Connect page's "First steps" (EN, DE) name both files: the CSV v1, which
  #   carries no ISIN and books every row in EUR, and the JSON v1 variant for
  #   other currencies and for ISINs; the README and llms.txt no longer say
  #   the converter writes a CSV and nothing else.
  test "the pages name the converter's file as the import_converter prompt does" do
    files = [
      "CSV v1",
      "carries no ISIN",
      "books every row in EUR",
      "JSON v1 variant",
      "for other currencies and for ISINs"
    ]

    DocsHandbook.states!([
      {"mcp-server/src/prompts.ts",
       says: [
         "The CSV carries no ISIN",
         "The CSV books every row in EUR",
         "If the export holds amounts in another currency, do not convert them yourself; " <>
           "write the JSON v1 variant",
         "## The JSON v1 variant, for other currencies and for ISINs"
       ]},
      {@readme,
       under: "## How your data gets in",
       says: files,
       gone: ["turns the export into a Portfolio Performance CSV file"]},
      {@llms,
       under: "## Prompts",
       says: files,
       gone: ["a converter from a bank or broker export to a Portfolio Performance CSV v1 file"]},
      {@connect, under: "## First steps", says: files},
      {@connect_de,
       under: "## Erste Schritte",
       says: [
         "CSV v1",
         "trägt keine ISIN",
         "bucht jede Zeile in EUR",
         "JSON-v1-Variante",
         "für andere Währungen und für ISINs"
       ]}
    ])
  end

  # User story (#1093, Sprint 19 B2a):
  # As a stranger following the Compose quick start,
  # I want its secrets step to have me set the web UI's password, and the
  # entry points to say where Import sits in the UI,
  # so that my instance does not start with an open web UI, and I find the
  # Imports page from the sidebar.
  #
  # Acceptance criteria:
  # - The secrets step of the README ("Run with Docker Compose") and of
  #   llms.txt (step 2) names `PORTFOLIXIR_UI_PASSWORD`, how to generate it
  #   (`openssl rand -base64 24`, or a passphrase in single quotes, which
  #   Compose does not interpolate, holding no single quote and not ending in
  #   a backslash), and that left empty the web UI is open.
  # - .env.example keeps the variable empty, under a comment that says the web
  #   UI is open while it is empty.
  # - The README, llms.txt and the Connect pages name Import where the UI puts
  #   it, next to `/imports`: the Transactions area's Import tab, in the labels
  #   the application renders ("Transactions → Import", in German
  #   "Transaktionen → Import"); the sidebar has no Import entry.
  test "the quick start sets the UI password in its secrets step and places Import under Transactions" do
    secrets_steps = [
      {@readme,
       DocsHandbook.section!(
         @readme,
         "### Run with Docker Compose",
         "docker compose up --build -d"
       )},
      {@llms, DocsHandbook.section!(@llms, " 2. ", " 3. ")}
    ]

    for {path, step} <- secrets_steps,
        said <- [
          "`PORTFOLIXIR_UI_PASSWORD`",
          "`openssl rand -base64 24`",
          "passphrase",
          "in single quotes in `.env`",
          # #1093 review round: a single quote ends the quoted value, and a
          # trailing backslash escapes the closing quote.
          "holds no single quote",
          "does not end in a backslash",
          "left empty, the web UI is open"
        ] do
      assert step =~ said, "#{path}: #{said}"
    end

    assert [_, comment] =
             Regex.run(~r/((?:^#.*\n)+)PORTFOLIXIR_UI_PASSWORD=\n/m, File.read!(".env.example"))

    assert comment_text(comment) =~ "web UI is open while it is empty"

    # The sidebar's Transactions entry, then the tab of its area that opens
    # /imports, as the application renders them in each language; no sidebar
    # entry opens /imports itself.
    place = fn locale ->
      Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
        sidebar =
          render_component(&PortfolixirWeb.AppShell.shell/1, %{inner_block: []})
          |> Floki.parse_fragment!()
          |> Floki.find("nav.primary-nav")

        assert sidebar != [], "no primary navigation rendered"

        refute "/imports" in Floki.attribute(sidebar, "a", "href"),
               "a sidebar entry opens /imports"

        area =
          sidebar |> Floki.find("#nav-transactions .nav-label") |> Floki.text() |> String.trim()

        assert area != "", "the sidebar has no entry nav-transactions"

        import_tab = Enum.find(PortfolixirWeb.AppShell.transactions_tabs(:import), & &1.current)
        assert import_tab, "AppShell.transactions_tabs(:import) marks no tab as current"
        assert import_tab.href == "/imports"
        "#{area} → #{import_tab.label}"
      end)
    end

    assert place.("en") == "Transactions → Import"
    assert place.("de") == "Transaktionen → Import"

    for {path, locale} <- [{@readme, "en"}, {@llms, "en"}, {@connect, "en"}, {@connect_de, "de"}] do
      expected = Regex.escape(place.(locale))

      assert DocsHandbook.text!(path) =~
               ~r/#{expected}.{0,80}`\/imports`|`\/imports`.{0,80}#{expected}/u,
             "#{path}: #{place.(locale)} is not named next to `/imports`"
    end
  end

  # User story (A5, #982):
  # As the operator connecting my agent's MCP client,
  # I want a page with configurations I can copy, for stdio and for HTTP,
  # in English and German,
  # so that connecting is a paste, not a reading of the companion's source.
  #
  # Acceptance criteria (one case per page):
  # - It carries a stdio configuration (node and the built dist/index.js,
  #   the API base URL and token, the profile) and an HTTP one (the /mcp URL
  #   and the bearer header with the companion's own token,
  #   PORTFOLIXIR_MCP_TOKEN). Both are read as the client reads them: parsed.
  # - Every variable it names, in a block or in a sentence, is one the
  #   companion reads, and every default the companion's source gives a
  #   variable is the default the page states for it.
  for {language, path} <- [{"English", @connect}, {"German", @connect_de}] do
    @path path
    test "the #{language} Connect page carries configurations to copy" do
      sources = "mcp-server/src/*.ts" |> Path.wildcard() |> Enum.map_join("\n", &File.read!/1)

      read =
        ~r/process\.env\.([A-Z_]+)/
        |> Regex.scan(sources, capture: :all_but_first)
        |> List.flatten()

      defaults =
        for [name, default] <-
              Regex.scan(~r/process\.env\.([A-Z_]+) \?\? "([^"]+)"/, sources,
                capture: :all_but_first
              ),
            do: "| `#{name}` | `#{default}` |"

      assert defaults != []

      DocsHandbook.states!([
        {@path,
         says: [
           "Authorization: Bearer <PORTFOLIXIR_MCP_TOKEN>",
           "first_setup",
           "import_converter",
           "position_review"
           | defaults
         ]}
      ])

      page = File.read!(@path)
      assert variables(page) -- read == [], "variables the companion does not read"

      # What is copied: the first block starts the companion, the second
      # reaches the one Compose runs.
      blocks = Regex.scan(~r/^```json\n(.*?)^```$/ms, page, capture: :all_but_first)

      assert [stdio, http] =
               Enum.map(blocks, fn [json] -> Jason.decode!(json)["mcpServers"]["portfolixir"] end)

      assert %{"command" => "node", "args" => [script], "env" => env} = stdio
      assert String.ends_with?(script, "/mcp-server/dist/index.js")

      assert %{env | "PORTFOLIXIR_API_TOKEN" => "the instance's"} == %{
               "PORTFOLIXIR_API_BASE_URL" => "http://127.0.0.1:4000",
               "PORTFOLIXIR_API_TOKEN" => "the instance's",
               "PORTFOLIXIR_MCP_PROFILE" => "book"
             }

      assert %{"url" => "http://127.0.0.1:4001/mcp", "headers" => headers} = http
      assert %{"Authorization" => "Bearer " <> token} = headers
      assert variables(token) == ["PORTFOLIXIR_MCP_TOKEN"]
    end
  end

  # What the comment lines of `.env.example` say, on one line.
  defp comment_text(lines),
    do: lines |> String.replace(~r/^# ?/m, "") |> String.replace(~r/\s+/, " ")

  # The companion's and the instance's variables a text names.
  defp variables(text),
    do: ~r/PORTFOLIXIR_[A-Z_]+/ |> Regex.scan(text) |> List.flatten() |> Enum.uniq()

  # User story (found by Sprint 20's launch test at the close-out):
  # As the operator copying .env.example to .env,
  # I want every setting in it to be one the instance reads,
  # so that changing a line changes something.
  #
  # Acceptance criteria:
  # - Each setting in .env.example changes what one of the two Compose files
  #   starts: they are the only reader, since neither names an env_file and
  #   mix reads no .env. A setting both fix themselves, such as the port the
  #   application listens on, is no line of it.
  # - Its comment says where the published host port is changed instead.
  test "every setting in .env.example is one a Compose file takes from it" do
    env_example = File.read!(".env.example")
    assert idle(env_example) == []

    for name <- ~w(PORT PHX_BIND_ALL MIX_ENV PORTFOLIXIR_MCP_TRANSPORT PORTFOLIXIR_API_BASE_URL),
        do: assert(idle(env_example <> "\n#{name}=synthetic\n") == [name])

    assert String.replace(env_example, ~r/\s+/, " ") =~
             "docker-compose.yml publishes it on 127.0.0.1:4000"

    for path <- ComposeFile.paths() do
      services = ComposeFile.read!(path)["services"]
      assert ComposeFile.environment(services["app"])["PORT"] == "4000", path
      for {name, service} <- services, do: refute(Map.has_key?(service, "env_file"), name)
    end
  end

  # The settings of an `.env` text that change nothing in what the Compose files
  # start.
  defp idle(env) do
    values = ComposeFile.paths() |> Enum.flat_map(&values(ComposeFile.read!(&1), &1)) |> Map.new()
    env |> ComposeFile.dotenv() |> Map.keys() |> Enum.sort() |> Enum.filter(&idle?(values, &1))
  end

  # The Compose files start the same with the setting `name` left out, at one
  # value and at another.
  defp idle?(values, name) do
    left_out = started(values, name, nil)
    started(values, name, "one") == left_out and started(values, name, "two") == left_out
  end

  # What the Compose files start with `name` at `value`, every other setting set.
  defp started(values, name, value),
    do: ComposeFile.variables(values, &if(&1 == name, do: value, else: "set"))

  # Every value a Compose file holds, under its place in the file.
  defp values(map, at) when is_map(map),
    do: Enum.flat_map(map, fn {key, value} -> values(value, "#{at} #{key}") end)

  defp values(list, at) when is_list(list),
    do:
      list |> Enum.with_index() |> Enum.flat_map(fn {value, n} -> values(value, "#{at} #{n}") end)

  defp values(value, at), do: [{at, value}]
end
