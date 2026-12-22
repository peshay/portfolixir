defmodule Portfolixir.DevConfigTest do
  # Closing-act finding UAT-15: config/test.exs read DATABASE_PORT, but
  # config/dev.exs set no Repo port, so the plan's walkthrough recipe
  # ("DATABASE_PORT=5433 … MIX_ENV=dev mix ecto.create/migrate/phx.server")
  # created its database on one server and migrated against whatever listened
  # on 5432 — a different PostgreSQL than the one the plan requires.
  #
  # What development boots with is read from the merged configuration files
  # (Portfolixir.DevBootConfig), under the variables a test names.
  #
  # async: false — the read sets variables in the VM's environment.
  use ExUnit.Case, async: false

  alias Portfolixir.DevBootConfig
  alias Portfolixir.RuntimeConfig

  @sound_key String.duplicate("k7Qm", 16)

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
    assert repo_port(%{"DATABASE_PORT" => "5433"}) == 5433
    assert repo_port(%{"DATABASE_PORT" => nil}) == 5432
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
  #   config/dev.exs reads.
  # - The header of priv/demo/finding_surfaces_seed.exs names the database
  #   variables and the HTTP port its recipe takes.
  test "the development guide and the seed header name the dev variables" do
    read_by_dev =
      ~r/"([A-Z][A-Z0-9_]+)"/
      |> Regex.scan(File.read!("config/dev.exs"), capture: :all_but_first)
      |> List.flatten()
      |> Enum.uniq()

    assert "DATABASE_PORT" in read_by_dev

    guide = File.read!("docs/development/guide.md")

    for name <- read_by_dev do
      assert guide =~ "`#{name}`", "the development guide does not name #{name}"
    end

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
  # while `mix phx.server` in development keeps them on,
  # so that the seeded instance does not vary with provider availability and
  # no demo name leaves the machine without my choosing to send it.
  #
  # Acceptance criteria:
  # - With PORTFOLIXIR_BACKGROUND_FETCH=off, development boots with logo
  #   discovery, the quote sync and the FX sync off.
  # - Unset, all three stay on, as before.
  # - Every script under priv/demo refuses to run while any of the three is
  #   on, before it reads or writes a row.
  # - Every documented command that runs one sets the switch, in every file of
  #   the repository, because the application it boots fetches for what an
  #   earlier run seeded; so does one after an `export` in the same block.
  test "the background-fetch switch turns logo discovery and the quote and FX sync off" do
    assert background_fetch(%{"PORTFOLIXIR_BACKGROUND_FETCH" => "off"}) ==
             %{logos: false, quotes: false, fx: false}

    assert background_fetch(%{"PORTFOLIXIR_BACKGROUND_FETCH" => nil}) ==
             %{logos: true, quotes: true, fx: true}
  end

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

  # User story (security review 2026-10-12, H06, closing act):
  # As a developer who writes a switch the way Docker and systemd write it,
  # I want development to read PHX_BIND_ALL and PORTFOLIXIR_BACKGROUND_FETCH
  # with the release's one switch vocabulary,
  # so that a switch means the same under `mix phx.server` as in a release.
  #
  # Acceptance criteria:
  # - Every word of the vocabulary (`Portfolixir.RuntimeConfig.switch_words/0`),
  #   in any case and with spaces around it, gives development the state
  #   `Portfolixir.RuntimeConfig.switch/2` gives the release.
  # - A value the release cannot read keeps each switch's default in
  #   development too: loopback, fetching on.
  test "development reads its two switches with the release's vocabulary" do
    %{on: on, off: off} = RuntimeConfig.switch_words()
    assert "on" in on and "off" in off

    for word <- on ++ off, spelled <- [word, " " <> String.upcase(word) <> " "] do
      {:ok, on?} = RuntimeConfig.switch(spelled, false)
      assert development_reads(spelled) == {on?, on?}, inspect(spelled)
    end

    for word <- ~w(y n t f enabled disabled 2 -1) -- (on ++ off) do
      assert {:error, _} = RuntimeConfig.switch(word, false)
      assert development_reads(word) == {false, true}, inspect(word)
    end
  end

  # Whether development listens beyond loopback and fetches in the background
  # with both switches written as `word`.
  defp development_reads(word) do
    env = %{"PHX_BIND_ALL" => word, "PORTFOLIXIR_BACKGROUND_FETCH" => word}

    listens =
      case bind_ip(env) do
        {0, 0, 0, 0} -> true
        {127, 0, 0, 1} -> false
      end

    %{logos: fetches, quotes: fetches, fx: fetches} = background_fetch(env)
    {listens, fetches}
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

  defp bind_ip(env) do
    env
    |> dev_config()
    |> Keyword.fetch!(PortfolixirWeb.Endpoint)
    |> Keyword.fetch!(:http)
    |> Keyword.fetch!(:ip)
  end

  defp background_fetch(env) do
    config = dev_config(env)

    %{
      logos: Keyword.fetch!(config, :enable_logo_discovery),
      quotes:
        config |> Keyword.fetch!(Portfolixir.Catalog.QuoteSync) |> Keyword.fetch!(:enabled?),
      fx: config |> Keyword.fetch!(Portfolixir.Fx.RateSync) |> Keyword.fetch!(:enabled?)
    }
  end

  defp repo_port(env) do
    env
    |> dev_config()
    |> Keyword.fetch!(Portfolixir.Repo)
    |> Keyword.fetch!(:port)
  end

  defp dev_config(env),
    do: env |> Map.put_new("SECRET_KEY_BASE", @sound_key) |> DevBootConfig.read!()
end
