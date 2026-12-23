defmodule Portfolixir.DevConfigTest do
  # What an instance run from source (`mix phx.server`) boots with, read from
  # the merged configuration files (Portfolixir.BootConfig). That the live
  # socket holds to these origins is live_socket_origin_test.exs's subject.
  #
  # async: false -- it sets variables of the whole VM, and starts endpoints
  # whose configuration is the application's.
  use ExUnit.Case, async: false

  import Plug.Conn, only: [put_req_header: 3]

  alias Portfolixir.BootConfig
  alias Portfolixir.DocsHandbook
  alias Portfolixir.RuntimeConfig

  @endpoint PortfolixirWeb.Endpoint
  @key String.duplicate("k7Qm", 16)

  # User story (UAT-15: the walkthrough created its database on one server and
  # migrated against another):
  # As a maintainer running a walkthrough instance against the PostgreSQL 18
  # server CI and Compose run,
  # I want the development configuration to honour DATABASE_PORT as the test
  # configuration does,
  # so that every mix task of the recipe talks to the server I named.
  #
  # Acceptance criteria:
  # - With DATABASE_PORT set, config/dev.exs gives the Repo that port.
  # - Unset, the Repo keeps PostgreSQL's default port 5432.
  test "the development Repo takes its port from DATABASE_PORT" do
    for {set, port} <- [{"5433", 5433}, {nil, 5432}] do
      assert dev_config(%{"DATABASE_PORT" => set})[Portfolixir.Repo][:port] == port, inspect(set)
    end
  end

  # User story (#963; security review 2026-10-12, H06; 2026-11, N-01):
  # As a developer who starts the application or seeds a throwaway database,
  # I want every development switch read with the release's one vocabulary,
  # so that a switch means the same under `mix phx.server` as in a release,
  # and a server run from source stays on its machine and shows no debug page
  # unless I ask.
  #
  # Acceptance criteria:
  # - The words of `Portfolixir.RuntimeConfig.switch_words/0`, in any case and
  #   with spaces around them, mean what `switch/2` reads in the release: on
  #   listens on every interface, compiles Phoenix's debugger into the
  #   endpoint, and runs logo discovery, the quote and the FX sync.
  # - Unset, or a word the release cannot read, each keeps its default:
  #   loopback, no debugger, fetching on.
  test "development's switches read the release's vocabulary" do
    assert RuntimeConfig.switch_words() == %{on: ~w(1 true yes on), off: ~w(0 false no off)}

    for {words, release_reads, ip, debug_pages?, fetching?} <- [
          {~w(1 true yes on), true, {0, 0, 0, 0}, true, true},
          {~w(0 false no off), false, {127, 0, 0, 1}, false, false},
          # Unset, or a word that is none of them: each switch's default.
          {[nil, "" | ~w(y n t f enabled disabled debug 2 -1)], nil, {127, 0, 0, 1}, false, true}
        ],
        word <- words,
        spelled <- [word, word && " #{String.upcase(word)} "] do
      assert switches(spelled) ==
               %{
                 release: release_reads,
                 ip: ip,
                 debug_pages: debug_pages?,
                 logos: fetching?,
                 quotes: fetching?,
                 fx: fetching?
               },
             inspect(spelled)
    end
  end

  # User story (security review 2026-11, N-01):
  # As an operator who runs Portfolixir from source,
  # I want an endpoint compiled with development's default to have no debugger
  # route,
  # so that the UI password locks that route as the README says it does.
  test "the debugger's path is the endpoint's own unless the developer switch asks" do
    answer = fn switch ->
      dev = dev_config(%{"PORTFOLIXIR_DEV_DEBUG_ERRORS" => switch})[@endpoint]
      debugger_action(start_probe!(dev[:debug_errors]))
    end

    conn = answer.(nil)
    assert {conn.status, conn.resp_body} == {404, "the endpoint's own pipeline"}
    refute_received :debugger_action_ran

    # With the switch on, that path is the debugger's.
    assert answer.("on").status == 302
    assert_received :debugger_action_ran
  end

  # User story (security review 2026-10-12, K18; 2026-11, N-01):
  # As an operator who runs Portfolixir from source,
  # I want that server to sign with a key that is not in the repository, by
  # the release's rules when I export one,
  # so that nobody who reads the repository can sign a session of mine. How
  # the key a checkout keeps is generated is runtime_config_test.exs's subject.
  test "the signing key and the LiveView salt come from SECRET_KEY_BASE, never from a file" do
    dev = Config.Reader.read!("config/dev.exs", env: :dev)[:portfolixir][@endpoint]
    refute Keyword.has_key?(dev, :secret_key_base)
    refute Keyword.has_key?(dev, :live_view)

    signs_with = fn endpoint -> {endpoint[:secret_key_base], endpoint[:live_view]} end
    salt = &[signing_salt: RuntimeConfig.derived_salt(&1, "live_view")]

    assert signs_with.(dev_config(%{"SECRET_KEY_BASE" => @key})[@endpoint]) == {@key, salt.(@key)}

    for refused <- [
          binary_part(@key, 0, 63),
          String.pad_trailing("replace-with-openssl-rand-base64-48", 64, "x"),
          # The one config/dev.exs held until N-01.
          "dev_secret_key_base_which_should_be_changed_in_production_and_is_long_enough_for_sessions"
        ] do
      assert_raise ArgumentError, ~r/SECRET_KEY_BASE/, fn ->
        dev_config(%{"SECRET_KEY_BASE" => refused})
      end
    end

    # Unset, the key is the one generated in the checkout the server runs in.
    keys =
      for unset <- [nil, "", "  "], _checkout <- 1..2 do
        checkout = checkout!()
        endpoint = BootConfig.source_run!(%{"SECRET_KEY_BASE" => unset}, checkout)[@endpoint]
        stored = File.read!(Path.join(checkout, RuntimeConfig.dev_secret_key_base_path()))
        key = String.trim(stored)

        assert signs_with.(endpoint) == {key, salt.(key)}, inspect(unset)
        key
      end

    assert keys == Enum.uniq(keys), "two checkouts sign with one key"

    for path <- ["config/dev.exs", "config/runtime.exs"] do
      refute File.read!(path) =~ ~r/secret_key_base\w*:?\s*=?\s*\n?\s*"/,
             "#{path} assigns a signing key literal"
    end
  end

  # User story (security review 2026-10-12, K18):
  # As an operator who runs Portfolixir from source,
  # I want the live socket to accept the names the Host guard accepts,
  # so that a website I open cannot reach my records through that socket.
  test "the live socket's origins are the Host guard's names" do
    for {env, hosts} <- [
          {%{}, ["localhost", "127.0.0.1"]},
          {%{"PHX_HOST" => "Nas.example", "PORTFOLIXIR_ALLOWED_HOSTS" => " proxy.example ,,"},
           ["nas.example", "localhost", "127.0.0.1", "proxy.example"]}
        ] do
      unset = %{"PHX_HOST" => nil, "PORTFOLIXIR_ALLOWED_HOSTS" => nil}
      config = dev_config(Map.merge(unset, env))

      assert config[PortfolixirWeb.HostGuard][:hosts] == hosts
      assert config[@endpoint][:check_origin] == Enum.map(hosts, &("//" <> &1))
    end
  end

  # User story (security review 2026-11, N-01):
  # As a contributor whose checkout holds a generated signing key,
  # I want it where neither git nor the image build looks,
  # so that the key never leaves my machine.
  test "the generated key lives where git and the image build never look" do
    assert RuntimeConfig.dev_secret_key_base_path() == "_build/dev_secret_key_base"

    for ignore <- [".gitignore", ".dockerignore"] do
      assert "/_build/" in (ignore |> File.read!() |> String.split("\n")), ignore
    end
  end

  # User story (#961):
  # As a contributor pointing a development or review instance at a
  # PostgreSQL other than the one on 127.0.0.1:5432,
  # I want the development guide and the review seed's header to name the
  # variables the development configuration reads,
  # so that I find DATABASE_PORT where I look for the recipe rather than only
  # in config/dev.exs.
  #
  # Acceptance criteria:
  # - docs/development/guide.md names every environment variable
  #   config/dev.exs reads, and says everything the background-fetch switch
  #   leaves off, the news feeds and the chain read included (#1450).
  # - The header of priv/demo/finding_surfaces_seed.exs names the database
  #   variables and the HTTP port its recipe takes.
  test "the development guide and the seed header name the dev variables" do
    read_by_dev =
      ~r/"([A-Z][A-Z0-9_]+)"/
      |> Regex.scan(File.read!("config/dev.exs"), capture: :all_but_first)
      |> List.flatten()
      |> Enum.uniq()

    assert "DATABASE_PORT" in read_by_dev

    guide = DocsHandbook.text!("docs/development/guide.md")

    for name <- read_by_dev do
      assert guide =~ "`#{name}`", "the development guide does not name #{name}"
    end

    assert guide =~
             "`PORTFOLIXIR_BACKGROUND_FETCH=off` leaves logo discovery, the quote and FX " <>
               "sync, the news feeds' fetch and the chain read off"

    refute guide =~ "leaves all three off"

    header =
      "priv/demo/finding_surfaces_seed.exs"
      |> File.read!()
      |> String.split("\n")
      |> Enum.take_while(&String.starts_with?(&1, "#"))
      |> Enum.join("\n")

    for name <- ~w(DATABASE_NAME DATABASE_HOST DATABASE_PORT PORT) do
      assert header =~ "`#{name}`", "the seed header does not name #{name}"
    end
  end

  # User story (#963):
  # As a reviewer seeding a throwaway walkthrough database,
  # I want a seed run to leave logo discovery and the quote and FX sync off,
  # so that no demo name leaves the machine without my choosing to send it.
  #
  # Acceptance criteria:
  # - Every script under priv/demo refuses to run while any of the three is
  #   on, before it reads or writes a row.
  # - Every documented command that runs one sets the switch, in every file of
  #   the repository, because the application it boots fetches for what an
  #   earlier run seeded; so does one after an `export` in the same block.
  test "every demo seed refuses to run while a background fetch is on" do
    seeds = Path.wildcard("priv/demo/**/*.exs") -- ["priv/demo/offline.exs"]
    assert "priv/demo/finding_surfaces_seed.exs" in seeds and length(seeds) >= 3

    for {key, on} <- [
          {:enable_logo_discovery, true},
          {Portfolixir.Catalog.QuoteSync, [enabled?: true]},
          {Portfolixir.Fx.RateSync, [enabled?: true]}
        ],
        seed <- seeds do
      saved = Application.fetch_env!(:portfolixir, key)
      Application.put_env(:portfolixir, key, on)

      try do
        assert_raise RuntimeError, ~r/PORTFOLIXIR_BACKGROUND_FETCH=off/, fn ->
          Code.eval_file(seed)
        end
      after
        Application.put_env(:portfolixir, key, saved)
      end
    end
  end

  test "every documented command that runs a demo seed sets the switch" do
    {listed, 0} =
      System.cmd("git", ["grep", "-lI", "--untracked", "priv/demo/", "--", ".", ":!test"])

    commands =
      for path <- String.split(listed, "\n", trim: true),
          {command, off?} <- seed_commands(File.read!(path)),
          do: {path, command, off?}

    documents = commands |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    for path <- ["priv/demo/README.md" | Path.wildcard("priv/demo/*_seed.exs")],
        do: assert(path in documents, path)

    assert for({path, command, false} <- commands, do: "#{path}: #{command}") == []
  end

  test "a seed command is read whole, with what its block exports" do
    for {text, off?} <- [
          {"PORT=4003 mix run priv/demo/quotes_seed.exs", false},
          {"PORT=4003 \\\n  mix run priv/demo/quotes_seed.exs", false},
          {"# PORT=4003 \\\n#   mix run priv/demo/quotes_seed.exs", false},
          {"mix run --no-start priv/demo/quotes_seed.exs", false},
          {"mix do ecto.migrate + run priv/demo/quotes_seed.exs", false},
          {"mix run priv/demo/quotes_seed.exs # PORTFOLIXIR_BACKGROUND_FETCH=off", false},
          {"export PORTFOLIXIR_BACKGROUND_FETCH=off\n\nmix run priv/demo/quotes_seed.exs", false},
          {"PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/quotes_seed.exs", true},
          {"PORTFOLIXIR_BACKGROUND_FETCH=off \\\n  mix run priv/demo/quotes_seed.exs", true},
          {"export PORTFOLIXIR_BACKGROUND_FETCH=off\nmix run priv/demo/quotes_seed.exs", true}
        ] do
      assert [{_command, ^off?}] = seed_commands(text), text
    end

    assert seed_commands("`mix run` boots the application; priv/demo/ holds the seeds") == []
  end

  # User story (security review 2026-10-12, H18 and K18; 2026-11, N-01):
  # As an operator who runs Portfolixir from source,
  # I want the documents to say what that route requires, signs with and logs
  # in to its database with,
  # so that I know its posture before I trust it with real records.
  test "the documents state the posture of an instance run from source" do
    flat = &(&1 |> File.read!() |> String.replace(~r/\s+/, " "))
    from_source = DocsHandbook.section!("README.md", "### Run from source", "### API and MCP")

    for {where, text, sentences} <- [
          {"README.md, Run from source", from_source, ["This route requires it"]},
          {"README.md", flat.("README.md"),
           ["`_build/dev_secret_key_base`", "`PORTFOLIXIR_DEV_DEBUG_ERRORS=on`"]},
          {"SECURITY.md", flat.("SECURITY.md"),
           ["`_build/dev_secret_key_base`", "`PORTFOLIXIR_DEV_DEBUG_ERRORS`"]},
          # The login config/dev.exs fixes (agent_entry_docs_test.exs).
          {"SECURITY.md, the paragraph on the route", from_source_paragraph("SECURITY.md"),
           ["password `postgres`"]},
          {"docs/llms.txt", flat.("docs/llms.txt"),
           ["the route requires `PORTFOLIXIR_UI_PASSWORD`"]}
        ],
        sentence <- sentences do
      assert text =~ sentence, "#{where}: #{sentence}"
    end

    # What was true while config/dev.exs held a key.
    for path <-
          ~w(README.md SECURITY.md docs/llms.txt docs/home-deployment.md
             docs/de/home-deployment.md docker-compose.dev.yml),
        claim <- [
          "a key the repository publishes",
          "public session key",
          "session key is public",
          "committed in `config/dev.exs`",
          "öffentlicher Sitzungsschlüssel",
          "eingecheckten `SECRET_KEY_BASE`"
        ] do
      refute flat.(path) =~ claim, "#{path}: #{claim}"
    end
  end

  # What the release reads `word` as (nil: its default), and what development
  # does with every switch set to `word` (nil: unset).
  defp switches(word) do
    config =
      dev_config(%{
        "PHX_BIND_ALL" => word,
        "PORTFOLIXIR_DEV_DEBUG_ERRORS" => word,
        "PORTFOLIXIR_BACKGROUND_FETCH" => word
      })

    release =
      case RuntimeConfig.switch(word, nil) do
        {:ok, on?} -> on?
        {:error, ^word} -> nil
      end

    %{
      release: release,
      ip: config[@endpoint][:http][:ip],
      debug_pages: config[@endpoint][:debug_errors],
      logos: config[:enable_logo_discovery],
      quotes: config[Portfolixir.Catalog.QuoteSync][:enabled?],
      fx: config[Portfolixir.Fx.RateSync][:enabled?]
    }
  end

  # What development boots with under `env` (nil: the variable unset).
  defp dev_config(env),
    do: env |> Map.put_new("SECRET_KEY_BASE", @key) |> BootConfig.source_run!()

  # An empty folder a server runs in, removed afterwards.
  defp checkout! do
    dir = Path.join(System.tmp_dir!(), "dev-signing-key-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    dir
  end

  # The commands of `text` that run a script under priv/demo, a line continued
  # with a backslash read as one, each with whether background fetching is off
  # for it: by a variable before it, or by an `export` above it in its block.
  defp seed_commands(text) do
    for block <- text |> join_continued_lines() |> String.split(~r/\n[ \t]*\n/),
        lines = String.split(block, "\n"),
        {line, index} <- Enum.with_index(lines),
        line =~ ~r{\bmix\b[^`]*\brun\b[^`]*\bpriv/demo/[\w./-]+\.exs} do
      exported? =
        lines
        |> Enum.take(index)
        |> Enum.any?(&(&1 =~ ~r/\bexport\b.*\bPORTFOLIXIR_BACKGROUND_FETCH=off\b/))

      {String.trim(line), exported? or line =~ ~r/\bPORTFOLIXIR_BACKGROUND_FETCH=off\s.*\bmix\b/}
    end
  end

  # A comment's marker at the start of the next line goes with the break.
  defp join_continued_lines(text), do: String.replace(text, ~r/\\\n[ \t]*(?:#|\/\/)?[ \t]*/, " ")

  defp from_source_paragraph(path) do
    path
    |> File.read!()
    |> String.split(~r/\n[ \t]*\n/)
    |> Enum.filter(&(&1 =~ ~r/run from source|mix phx\.server/i))
    |> Enum.join("\n")
  end

  # An endpoint compiled the way Phoenix compiles PortfolixirWeb.Endpoint: the
  # flag is read when the module is compiled, so the probe is compiled here,
  # with the value the development configuration gave it.
  defp start_probe!(debug_errors) do
    name = Module.concat(__MODULE__, "DebugErrors#{debug_errors}")
    settings = [debug_errors: debug_errors, secret_key_base: @key, server: false]
    Application.put_env(:portfolixir, name, settings)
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
    token = Plug.Crypto.sign(@key, "plug-debugger-actions", handler)

    :post
    |> Plug.Test.conn(
      "/__plug__/debugger/action",
      "encoded_handler=" <> URI.encode_www_form(token)
    )
    |> put_req_header("content-type", "application/x-www-form-urlencoded")
    |> probe.call(probe.init([]))
  end
end
