defmodule Portfolixir.ApiTokenPolicyTest do
  # async: false -- what an instance boots with is read under environment
  # variables the whole VM reads (Portfolixir.BootConfig).
  use ExUnit.Case, async: false

  alias Portfolixir.BootConfig
  alias Portfolixir.ComposeFile
  alias Portfolixir.CredentialName
  alias Portfolixir.RuntimeConfig

  # One byte under the floor, and no part of it a word a message could hold.
  @short "Zq7Lm2Xv9Kp4Wd6Hs8Jt3Rb5Nf1Gc0Y"

  # User story:
  # As an operator starting a production instance (#761),
  # I want a short or placeholder API token refused at boot with the variable named,
  # so that the agent's credential is never the string a public example file shipped.
  #
  # Acceptance criteria:
  # - A token shorter than 32 bytes raises with PORTFOLIXIR_API_TOKEN in the message.
  # - The placeholders the example files ship are refused whatever their length.
  # - A missing token raises the same way; a 32-byte random token is returned unchanged.
  # - The message, which the kept boot log holds, carries no part of the token.
  test "refuses short, placeholder and missing tokens and returns a sound one" do
    sound = String.duplicate("k", 32)

    assert RuntimeConfig.validate_api_token!(sound) == sound

    refused!(~r/^PORTFOLIXIR_API_TOKEN must be .*got 31/, [@short], fn ->
      RuntimeConfig.validate_api_token!(@short)
    end)

    refused!(~r/^PORTFOLIXIR_API_TOKEN is required/, [], fn ->
      RuntimeConfig.validate_api_token!(nil)
    end)

    for placeholder <- ["dev-api-token", "replace-with-local-api-token", "replace-me", "changeme"] do
      token = placeholder <> @short

      refused!(~r/^PORTFOLIXIR_API_TOKEN is a placeholder/, [token], fn ->
        RuntimeConfig.validate_api_token!(token)
      end)
    end
  end

  # The refusal `fun` raises: its message matches `message` and holds no six
  # characters of any of `tokens` in a row.
  defp refused!(message, tokens, fun) do
    error = assert_raise ArgumentError, fun
    assert error.message =~ message

    for token <- tokens, at <- 0..(String.length(token) - 6) do
      part = String.slice(token, at, 6)
      refute error.message =~ part, "the boot error carries #{part}: #{error.message}"
    end

    error
  end

  # User story (E25 S1, F01, F67; #761):
  # As an operator who copies .env.example and overlooks a line,
  # I want each secret it ships to be empty or refused by the check that reads
  # it,
  # so that no instance runs on a string printed in the repository.
  #
  # Acceptance criteria, read from the file as Compose reads it:
  # - With one of its secrets kept and the others the operator's own, the
  #   release refuses to boot; the companion holds its token to the API
  #   token's rule (its own test here), so it refuses what the release would.
  # - One that nothing refuses, such as the UI password, ships empty.
  # - A variable counts as a secret by its name, so a new one is held too.
  test ".env.example ships every secret empty or as a value the boot refuses" do
    shipped = ComposeFile.dotenv(File.read!(".env.example"))

    for name <- ~w(POSTGRES_PASSWORD SECRET_KEY_BASE PORTFOLIXIR_API_TOKEN PORTFOLIXIR_MCP_TOKEN
                   PORTFOLIXIR_API_TOKENS PORTFOLIXIR_UI_PASSWORD),
        do: assert(is_map_key(shipped, name), name)

    assert secrets_taken(shipped) == []
  end

  test "a shipped secret that would be taken is found, however the line is written" do
    for {name, line} <- [
          {"PORTFOLIXIR_MCP_TOKEN",
           "PORTFOLIXIR_MCP_TOKEN=your-token-from-openssl-rand-base64-48"},
          {"PORTFOLIXIR_API_TOKEN",
           "PORTFOLIXIR_API_TOKEN='your-token-from-openssl-rand-base64-48' # yours"},
          {"PORTFOLIXIR_API_TOKENS",
           "export PORTFOLIXIR_API_TOKENS=script=your-token-from-openssl-rand-base64-48"},
          {"SECRET_KEY_BASE", ~s(SECRET_KEY_BASE="#{String.duplicate("your-key", 8)}")},
          {"POSTGRES_PASSWORD", "POSTGRES_PASSWORD=#{String.duplicate("your-password", 3)}"},
          {"PORTFOLIXIR_UI_PASSWORD", "  PORTFOLIXIR_UI_PASSWORD: correct-horse-battery"},
          {"PORTFOLIXIR_FEED_KEY", "PORTFOLIXIR_FEED_KEY=k7Qm"},
          {"SMTP_PWD", "SMTP_PWD=correct-horse-battery"},
          {"DB_PASS", "DB_PASS=correct-horse-battery"},
          {"SERVICE_PIN", "SERVICE_PIN=4711"}
        ] do
      assert secrets_taken(ComposeFile.dotenv(line)) == [name], line
    end

    for line <- [
          "PORTFOLIXIR_MCP_TOKEN=replace-with-openssl-rand-base64-48",
          "PORTFOLIXIR_API_TOKENS=script=example",
          "PORTFOLIXIR_UI_PASSWORD= # openssl rand -base64 24",
          "# PORTFOLIXIR_UI_PASSWORD=correct-horse-battery",
          "PORTFOLIXIR_SESSION_DAYS=30"
        ] do
      assert secrets_taken(ComposeFile.dotenv(line)) == [], line
    end
  end

  # The secrets `dotenv` gives a value that what reads them takes.
  defp secrets_taken(dotenv) do
    for {name, value} <- dotenv,
        CredentialName.secret_variable?(name),
        value != "",
        taken?(name, value),
        do: name
  end

  defp taken?("PORTFOLIXIR_MCP_TOKEN", value), do: taken?("PORTFOLIXIR_API_TOKEN", value)

  defp taken?(name, value) do
    "docker-compose.yml" |> compose_app(%{name => value}) |> BootConfig.release!()
    true
  rescue
    ArgumentError -> false
  end

  # The variables the application service of a Compose file gets, with
  # `dotenv` as the .env beside it over secrets of the operator's own.
  defp compose_app(path, dotenv) do
    sound = %{
      "POSTGRES_PASSWORD" => String.duplicate("d8Wq", 16),
      "SECRET_KEY_BASE" => String.duplicate("k7Qm", 16),
      "PORTFOLIXIR_API_TOKEN" => String.duplicate("t3Zx", 12)
    }

    ComposeFile.environment(
      ComposeFile.read!(path)["services"]["app"],
      Map.merge(sound, dotenv)
    )
  end

  # User story (E25 S7, G26, architecture FU-6):
  # As an operator who gives each agent or script its own API token,
  # I want the tokens configured as name–token pairs and each checked at boot
  # like the one token, with PORTFOLIXIR_API_TOKEN still working unnamed,
  # so that the journal can name the token that wrote, an upgrade changes
  # nothing, and a bad entry stops the boot naming the entry, never its token.
  #
  # Acceptance criteria:
  # - PORTFOLIXIR_API_TOKENS "mcp=<token>,scripts=<token>" yields both
  #   principals by name, in order; blank entries and spaces around names,
  #   tokens and commas are skipped.
  # - PORTFOLIXIR_API_TOKEN alone is the unnamed default ({nil, token}); with
  #   both set, the named entries come first and the default last.
  # - Refused at boot, naming PORTFOLIXIR_API_TOKENS and the entry, with no
  #   part of a token in the message: an entry without "=", a name that is not
  #   1 to 32 of a-z, 0-9, "_" and "-" starting with a letter or digit, a name
  #   used twice, a short or placeholder token; a token given twice, across
  #   both variables too.
  # - Neither set: refused naming both variables.
  test "named tokens are name–token pairs, checked like the one token" do
    mcp = String.duplicate("m", 40)
    scripts = String.duplicate("s", 40)
    default = String.duplicate("d", 40)

    assert RuntimeConfig.api_tokens!(nil, " mcp=#{mcp}, ,scripts=#{scripts},") ==
             [{"mcp", mcp}, {"scripts", scripts}]

    assert RuntimeConfig.api_tokens!(default, nil) == [{nil, default}]
    assert RuntimeConfig.api_tokens!(default, "") == [{nil, default}]

    assert RuntimeConfig.api_tokens!(default, "mcp=#{mcp}") == [{"mcp", mcp}, {nil, default}]

    # A token keeps every character after the first "=", its own "=" included.
    padded = String.duplicate("p", 38) <> "=="
    assert RuntimeConfig.api_tokens!(nil, "mcp=#{padded}") == [{"mcp", padded}]

    # Spaces around the "=" belong to neither side (closing-act finding
    # EH-6): kept on the token, no client would ever send them, and every
    # request with it would answer 401 with nothing at boot saying why.
    assert RuntimeConfig.api_tokens!(nil, "mcp = #{mcp} , scripts =\t#{scripts}") ==
             [{"mcp", mcp}, {"scripts", scripts}]

    refusals = [
      {"mcp#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*entry 1.*name=token/},
      {"MCP=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*"MCP"/},
      {"-x=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*"-x"/},
      {"_x=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*"_x"/},
      {"#{String.duplicate("n", 33)}=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS/},
      {"mcp=#{mcp},mcp=#{scripts}", ~r/PORTFOLIXIR_API_TOKENS.*"mcp".*twice/},
      # A short token's name is not quoted: on a pair written token=name it
      # would be the token (#1262).
      {"mcp=#{@short}", ~r/PORTFOLIXIR_API_TOKENS entry 1.*32 bytes.*3 characters.*name=token/},
      {"mcp=replace-me#{@short}", ~r/entry 1: the token is a placeholder/},
      {"mcp=#{mcp},scripts=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*"scripts".*same token/}
    ]

    given = [mcp, scripts, @short, "replace-me" <> @short]

    for {value, message} <- refusals,
        do: refused!(message, given, fn -> RuntimeConfig.api_tokens!(nil, value) end)

    refused!(~r/PORTFOLIXIR_API_TOKEN the same token as "mcp"/, given, fn ->
      RuntimeConfig.api_tokens!(mcp, "mcp=#{mcp}")
    end)

    refused!(~r/PORTFOLIXIR_API_TOKEN or PORTFOLIXIR_API_TOKENS/, given, fn ->
      RuntimeConfig.api_tokens!(nil, " , ")
    end)

    # The single token keeps its own refusals and its own variable's name.
    refused!(~r/^PORTFOLIXIR_API_TOKEN must be/, given, fn ->
      RuntimeConfig.api_tokens!(@short, "mcp=#{mcp}")
    end)
  end

  # User story (E25 S7 review round, S7E-5):
  # As an operator upgrading a Compose deployment whose PORTFOLIXIR_API_TOKEN
  # the old check accepted — one with a comma, or with a space at an edge —
  # I want the app to take that token as it is and still name it "mcp",
  # so that the upgrade neither stops the boot nor leaves the companion's
  # token unmatched.
  #
  # Acceptance criteria:
  # - PORTFOLIXIR_API_PRINCIPAL names PORTFOLIXIR_API_TOKEN: the default
  #   becomes {name, token}, the token taken whole, checked only by
  #   validate_api_token!/1 as before; unset or blank, it stays unnamed.
  # - Its name follows the entry names' rule; a name PORTFOLIXIR_API_TOKENS
  #   uses too, or a name with no PORTFOLIXIR_API_TOKEN to name, stops the
  #   boot naming the variable, never a token.
  test "the one token is named by its own variable and taken whole" do
    comma = String.duplicate("c", 20) <> "," <> String.duplicate("d", 20)
    edged = " " <> String.duplicate("e", 40) <> " "
    scripts = String.duplicate("s", 40)

    assert RuntimeConfig.api_tokens!(comma, nil, "mcp") == [{"mcp", comma}]
    assert RuntimeConfig.api_tokens!(edged, "", " mcp ") == [{"mcp", edged}]

    assert RuntimeConfig.api_tokens!(comma, "scripts=#{scripts}", "mcp") ==
             [{"scripts", scripts}, {"mcp", comma}]

    assert RuntimeConfig.api_tokens!(comma, nil, nil) == [{nil, comma}]
    assert RuntimeConfig.api_tokens!(comma, nil, "") == [{nil, comma}]

    refusals = [
      {{comma, nil, "MCP"}, ~r/^PORTFOLIXIR_API_PRINCIPAL.*"MCP"/},
      {{comma, "mcp=#{scripts}", "mcp"},
       ~r/PORTFOLIXIR_API_PRINCIPAL and PORTFOLIXIR_API_TOKENS both name "mcp"/},
      {{nil, "scripts=#{scripts}", "mcp"}, ~r/^PORTFOLIXIR_API_PRINCIPAL.*not set/},
      {{@short, nil, "mcp"}, ~r/^PORTFOLIXIR_API_TOKEN must be/}
    ]

    for {{single, named, name}, message} <- refusals do
      refused!(message, [comma, scripts, @short], fn ->
        RuntimeConfig.api_tokens!(single, named, name)
      end)
    end
  end

  # User story (E25 S7, G26, S7E-5, S7E-7):
  # As an operator who reads in the journal which credential wrote,
  # I want an instance to boot with exactly the principals my variables name,
  # so that the companion's writes stand under "mcp" and a script's under its
  # own name, however I run the application.
  #
  # Acceptance criteria, read from the configuration each boots with:
  # - PORTFOLIXIR_API_TOKENS gives the named principals in order, then
  #   PORTFOLIXIR_API_TOKEN stands under PORTFOLIXIR_API_PRINCIPAL's name, or
  #   unnamed: in a release, and in a server run from source where one of the
  #   two is set.
  # - Both Compose files take the operator's token whole, a comma or an edge
  #   space included, under the name "mcp", beside the entries of
  #   PORTFOLIXIR_API_TOKENS.
  test "an instance boots with exactly the principals its variables name" do
    token = String.duplicate("c", 20) <> "," <> String.duplicate("d", 20) <> " "
    script = String.duplicate("s", 40)
    boots = %{release: &BootConfig.release!/1, source_run: &BootConfig.source_run!/1}

    for {name, named, principal, expected} <- [
          {"the token alone", nil, nil, %{release: [{nil, token}], source_run: nil}},
          {"a principal", nil, "mcp", [{"mcp", token}]},
          {"a named token", "script=#{script}", "", [{"script", script}, {nil, token}]},
          {"both", "script=#{script}", "mcp", [{"script", script}, {"mcp", token}]}
        ],
        {boot, read!} <- boots do
      config =
        read!.(%{
          "PORTFOLIXIR_API_TOKEN" => token,
          "PORTFOLIXIR_API_TOKENS" => named,
          "PORTFOLIXIR_API_PRINCIPAL" => principal
        })

      expected = if is_map(expected), do: expected[boot], else: expected
      assert {name, boot, config[:api_tokens]} == {name, boot, expected}
    end

    for {path, read!} <- [
          {"docker-compose.yml", boots.release},
          {"docker-compose.dev.yml", boots.source_run}
        ] do
      dotenv = %{
        "PORTFOLIXIR_API_TOKEN" => token,
        "PORTFOLIXIR_API_TOKENS" => "script=#{script}"
      }

      assert {path, read!.(compose_app(path, dotenv))[:api_tokens]} ==
               {path, [{"script", script}, {"mcp", token}]}
    end
  end

  # User story (E25 S7 review round, S7E-7):
  # As a developer running the app with `mix phx.server` from the .env the
  # example file describes,
  # I want PORTFOLIXIR_API_TOKENS and PORTFOLIXIR_API_PRINCIPAL to take effect
  # there too,
  # so that a named token is accepted and journaled by name, as .env.example
  # says, instead of answering 401.
  #
  # Acceptance criteria:
  # - With neither set, development keeps its fallback to
  #   PORTFOLIXIR_API_TOKEN alone, unchecked, as before (nil: nothing
  #   configured).
  # - With either set, development builds the principals by the release's
  #   rules and refuses what the release refuses.
  test "development takes named tokens when they are set" do
    mcp = String.duplicate("m", 40)
    scripts = String.duplicate("s", 40)

    assert RuntimeConfig.dev_api_tokens("dev-api-token", nil, nil) == nil
    assert RuntimeConfig.dev_api_tokens(nil, " ", "") == nil

    assert RuntimeConfig.dev_api_tokens(mcp, "scripts=#{scripts}", nil) ==
             [{"scripts", scripts}, {nil, mcp}]

    assert RuntimeConfig.dev_api_tokens(mcp, nil, "mcp") == [{"mcp", mcp}]

    refused!(~r/^PORTFOLIXIR_API_TOKEN is a placeholder/, [mcp, scripts], fn ->
      RuntimeConfig.dev_api_tokens("dev-api-token-" <> mcp, "scripts=#{scripts}", nil)
    end)
  end

  # User story (security review 2026-11, N-35):
  # As a contributor starting the development stack,
  # I want its API token held to the rule CONTRIBUTING.md states,
  # so that the stack starts only with a token of my own.
  #
  # Acceptance criteria:
  # - docker-compose.dev.yml names the app's principal, as docker-compose.yml
  #   does, so development builds its principals by the release's rules.
  # - With the environment that file gives the app, the placeholder
  #   .env.example prints and a token under 32 bytes are refused, naming the
  #   variable; a sound token is taken under the name `mcp`.
  # - CONTRIBUTING.md states the rule.
  test "the development stack holds its API token to the release's rules" do
    app = ComposeFile.read!("docker-compose.dev.yml")["services"]["app"]

    # The app's principals with `token` in the .env beside the file.
    principals = fn token ->
      "docker-compose.dev.yml"
      |> compose_app(%{"PORTFOLIXIR_API_TOKEN" => token})
      |> BootConfig.source_run!()
      |> Keyword.get(:api_tokens)
    end

    assert {:required, "set PORTFOLIXIR_API_TOKEN in .env"} =
             ComposeFile.environment(app)["PORTFOLIXIR_API_TOKEN"]

    shipped = ComposeFile.dotenv(File.read!(".env.example"))

    refused!(~r/^PORTFOLIXIR_API_TOKEN is a placeholder/, [], fn ->
      principals.(shipped["PORTFOLIXIR_API_TOKEN"])
    end)

    for short <- ["x", @short] do
      refused!(~r/^PORTFOLIXIR_API_TOKEN must be at least 32 bytes/, [@short], fn ->
        principals.(short)
      end)
    end

    sound = Base.encode64(:crypto.strong_rand_bytes(48))
    assert principals.(sound) == [{"mcp", sound}]

    contributing = "CONTRIBUTING.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert contributing =~
             "Both local bearer tokens must be at least 32 bytes and not a placeholder, or " <>
               "the app and the companion refuse to start"
  end

  # User story (E25 S1, F01):
  # As a maintainer,
  # I want the MCP companion's token policy pinned to the API token's,
  # so that one credential's policy cannot silently drift from the other's.
  #
  # Acceptance criteria:
  # - The companion's length floor equals the API token's.
  # - The companion's placeholder prefixes equal the API token's, in order.
  test "the MCP companion's token policy is the API token's" do
    source = File.read!("mcp-server/src/http.ts")

    [_, floor] = Regex.run(~r/MCP_TOKEN_MIN_BYTES = (\d+);/, source)
    assert String.to_integer(floor) == RuntimeConfig.min_token_bytes()

    [_, list] = Regex.run(~r/MCP_TOKEN_PLACEHOLDER_PREFIXES = \[(.*?)\];/s, source)
    prefixes = ~r/"([^"]+)"/ |> Regex.scan(list) |> Enum.map(&List.last/1)
    assert prefixes == RuntimeConfig.token_placeholder_prefixes()
  end
end
