defmodule Portfolixir.DevConfigTest do
  # Closing-act finding UAT-15: config/test.exs read DATABASE_PORT, but
  # config/dev.exs set no Repo port, so the plan's walkthrough recipe
  # ("DATABASE_PORT=5433 … MIX_ENV=dev mix ecto.create/migrate/phx.server")
  # created its database on one server and migrated against whatever listened
  # on 5432 — a different PostgreSQL than the one the plan requires.
  #
  # What development boots with is read from the merged configuration files
  # (Portfolixir.BootConfig), under the variables a test names.
  #
  # async: false — the read sets variables in the VM's environment.
  use ExUnit.Case, async: false

  alias Portfolixir.BootConfig
  alias Portfolixir.DocsHandbook
  alias Portfolixir.RuntimeConfig

  @endpoint PortfolixirWeb.Endpoint
  @key String.duplicate("k7Qm", 16)

  # User story (closing-act finding UAT-15):
  # As a maintainer running a walkthrough instance against the PostgreSQL 18
  # server CI and Compose run,
  # I want the development configuration to honour DATABASE_PORT as the test
  # configuration does,
  # so that every mix task of the recipe talks to the server I named.
  #
  # Acceptance criteria:
  # - With DATABASE_PORT set, development gives the Repo that port.
  # - Unset, the Repo keeps PostgreSQL's default port 5432.
  test "the development Repo takes its port from DATABASE_PORT" do
    for {set, port} <- [{"5433", 5433}, {nil, 5432}] do
      assert dev_config(%{"DATABASE_PORT" => set})[Portfolixir.Repo][:port] == port, inspect(set)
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

  # User story (security review 2026-10-12, H18):
  # As an operator who runs the instance from source,
  # I want the database login that route uses, which config/dev.exs fixes
  # (agent_entry_docs_test.exs), stated in SECURITY.md,
  # so that I know what the route's posture is before I trust it with real
  # records.
  test "SECURITY.md states the from-source route's database password" do
    paragraphs = "SECURITY.md" |> File.read!() |> String.split(~r/\n[ \t]*\n/)

    assert Enum.any?(
             paragraphs,
             &(&1 =~ "password `postgres`" and &1 =~ ~r/run from source|mix phx\.server/i)
           )
  end

  # User story (#963; security review 2026-10-12, H06):
  # As a developer who starts the application or seeds a throwaway database,
  # I want PHX_BIND_ALL and PORTFOLIXIR_BACKGROUND_FETCH read with the
  # release's one switch vocabulary,
  # so that a switch means the same under `mix phx.server` as in a release,
  # and a seeded instance does not vary with provider availability.
  #
  # Acceptance criteria:
  # - The words of `Portfolixir.RuntimeConfig.switch_words/0`, in any case and
  #   with spaces around them, mean what `switch/2` reads in the release: on
  #   listens on every interface, and runs logo discovery, the quote and the
  #   FX sync.
  # - Unset, or a word the release cannot read, each switch keeps its default
  #   in development too: loopback, fetching on.
  test "development's bind and background-fetch switches read the release's vocabulary" do
    assert RuntimeConfig.switch_words() == %{on: ~w(1 true yes on), off: ~w(0 false no off)}

    for {words, release_reads, ip, fetching?} <- [
          {~w(1 true yes on), true, {0, 0, 0, 0}, true},
          {~w(0 false no off), false, {127, 0, 0, 1}, false},
          # Unset, or a word that is none of them: each switch's default.
          {[nil, "" | ~w(y n t f enabled disabled 2 -1)], nil, {127, 0, 0, 1}, true}
        ],
        word <- words,
        spelled <- [word, word && " #{String.upcase(word)} "] do
      assert switches(spelled) ==
               %{
                 release: release_reads,
                 ip: ip,
                 logos: fetching?,
                 quotes: fetching?,
                 fx: fetching?
               },
             inspect(spelled)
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

  # What the release reads `word` as (nil: its default), and the address
  # development listens on and what it fetches by itself with both switches
  # set to `word` (nil: unset).
  defp switches(word) do
    config = dev_config(%{"PHX_BIND_ALL" => word, "PORTFOLIXIR_BACKGROUND_FETCH" => word})

    release =
      case RuntimeConfig.switch(word, nil) do
        {:ok, on?} -> on?
        {:error, ^word} -> nil
      end

    %{
      release: release,
      ip: config[@endpoint][:http][:ip],
      logos: config[:enable_logo_discovery],
      quotes: config[Portfolixir.Catalog.QuoteSync][:enabled?],
      fx: config[Portfolixir.Fx.RateSync][:enabled?]
    }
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

  # What development boots with under `env` (nil: the variable unset).
  defp dev_config(env),
    do: env |> Map.put_new("SECRET_KEY_BASE", @key) |> BootConfig.source_run!()
end
