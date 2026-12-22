defmodule Portfolixir.ApiTokenPolicyTest do
  use ExUnit.Case, async: true

  alias Portfolixir.ComposeFile
  alias Portfolixir.RuntimeConfig

  # User story:
  # As an operator starting a production instance (#761),
  # I want a short or placeholder API token refused at boot with the variable named,
  # so that the agent's credential is never the string a public example file shipped.
  #
  # Acceptance criteria:
  # - A token shorter than 32 bytes raises with PORTFOLIXIR_API_TOKEN in the message.
  # - The placeholders from .env.example and the Compose file are refused whatever their length.
  # - A missing token raises the same way; a 32-byte random token is returned unchanged.
  test "refuses short, placeholder and missing tokens and returns a sound one" do
    sound = String.duplicate("k", 32)

    assert RuntimeConfig.validate_api_token!(sound) == sound

    assert_raise ArgumentError, ~r/PORTFOLIXIR_API_TOKEN/, fn ->
      RuntimeConfig.validate_api_token!(String.duplicate("k", 31))
    end

    assert_raise ArgumentError, ~r/PORTFOLIXIR_API_TOKEN/, fn ->
      RuntimeConfig.validate_api_token!(nil)
    end

    for placeholder <- ["dev-api-token", "replace-with-local-api-token", "replace-me", "changeme"] do
      assert_raise ArgumentError, ~r/placeholder/, fn ->
        RuntimeConfig.validate_api_token!(String.pad_trailing(placeholder, 32, "x"))
      end
    end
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
  # - Refused at boot, naming PORTFOLIXIR_API_TOKENS and the entry: an entry
  #   without "=", a name that is not 1 to 32 of a-z, 0-9, "_" and "-"
  #   starting with a letter or digit, a name used twice, a short or
  #   placeholder token; a token given twice, across both variables too.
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
      {"mcp=short", ~r/PORTFOLIXIR_API_TOKENS entry 1.*32 bytes.*3 characters.*name=token/},
      {"mcp=" <> String.pad_trailing("replace-me", 40, "x"),
       ~r/entry 1: the token is a placeholder/},
      {"mcp=#{mcp},scripts=#{mcp}", ~r/PORTFOLIXIR_API_TOKENS.*"scripts".*same token/}
    ]

    for {value, message} <- refusals do
      error = assert_raise ArgumentError, fn -> RuntimeConfig.api_tokens!(nil, value) end
      assert error.message =~ message, value
      refute error.message =~ mcp
    end

    assert_raise ArgumentError, ~r/PORTFOLIXIR_API_TOKEN the same token as "mcp"/, fn ->
      RuntimeConfig.api_tokens!(mcp, "mcp=#{mcp}")
    end

    assert_raise ArgumentError, ~r/PORTFOLIXIR_API_TOKEN or PORTFOLIXIR_API_TOKENS/, fn ->
      RuntimeConfig.api_tokens!(nil, " , ")
    end

    # The single token keeps its own refusals and its own variable's name.
    assert_raise ArgumentError, ~r/^PORTFOLIXIR_API_TOKEN must be/, fn ->
      RuntimeConfig.api_tokens!("short", "mcp=#{mcp}")
    end

    runtime = File.read!("config/runtime.exs")

    assert runtime =~
             ~r/config :portfolixir,\s+:api_tokens,\s+Portfolixir.RuntimeConfig.api_tokens!\(/

    assert runtime =~ ~s[System.get_env("PORTFOLIXIR_API_TOKENS")]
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
  # - Compose passes the token through PORTFOLIXIR_API_TOKEN and names it
  #   "mcp" through PORTFOLIXIR_API_PRINCIPAL; runtime.exs reads all three.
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
      {{"short", nil, "mcp"}, ~r/^PORTFOLIXIR_API_TOKEN must be/}
    ]

    for {{single, named, name}, message} <- refusals do
      error =
        assert_raise ArgumentError, fn -> RuntimeConfig.api_tokens!(single, named, name) end

      assert error.message =~ message
      refute error.message =~ comma
      refute error.message =~ scripts
    end

    runtime = File.read!("config/runtime.exs")
    assert runtime =~ ~s[System.get_env("PORTFOLIXIR_API_PRINCIPAL")]

    compose = File.read!("docker-compose.yml")
    [app_service] = Regex.run(~r/^  app:\n(?:    .*\n|\n)*/m, compose)

    assert app_service =~
             "PORTFOLIXIR_API_TOKEN: ${PORTFOLIXIR_API_TOKEN:?set PORTFOLIXIR_API_TOKEN in .env}"

    assert app_service =~ ~r/^      PORTFOLIXIR_API_PRINCIPAL: mcp$/m
    assert app_service =~ "PORTFOLIXIR_API_TOKENS: ${PORTFOLIXIR_API_TOKENS:-}"
    refute app_service =~ "mcp=${PORTFOLIXIR_API_TOKEN"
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
  # - runtime.exs configures them for the development environment only.
  test "development takes named tokens when they are set" do
    mcp = String.duplicate("m", 40)
    scripts = String.duplicate("s", 40)

    assert RuntimeConfig.dev_api_tokens("dev-api-token", nil, nil) == nil
    assert RuntimeConfig.dev_api_tokens(nil, " ", "") == nil

    assert RuntimeConfig.dev_api_tokens(mcp, "scripts=#{scripts}", nil) ==
             [{"scripts", scripts}, {nil, mcp}]

    assert RuntimeConfig.dev_api_tokens(mcp, nil, "mcp") == [{"mcp", mcp}]

    assert_raise ArgumentError, ~r/^PORTFOLIXIR_API_TOKEN is a placeholder/, fn ->
      RuntimeConfig.dev_api_tokens("dev-api-token-" <> mcp, "scripts=#{scripts}", nil)
    end

    runtime = File.read!("config/runtime.exs")

    assert runtime =~
             ~r/if config_env\(\) == :dev do\n(?:  .*\n|\n)*?.*RuntimeConfig\.dev_api_tokens\(/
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
  # - A named token of PORTFOLIXIR_API_TOKENS in `.env` is a principal beside
  #   `mcp`, as in the deployment.
  # - CONTRIBUTING.md states the rule.
  test "the development stack holds its API token to the release's rules" do
    app = ComposeFile.read!("docker-compose.dev.yml")["services"]["app"]

    # The app's principals with `dotenv` as the .env beside the file.
    principals = fn dotenv ->
      env = ComposeFile.environment(app, dotenv)

      RuntimeConfig.dev_api_tokens(
        env["PORTFOLIXIR_API_TOKEN"],
        env["PORTFOLIXIR_API_TOKENS"],
        env["PORTFOLIXIR_API_PRINCIPAL"]
      )
    end

    assert {:required, "set PORTFOLIXIR_API_TOKEN in .env"} =
             ComposeFile.environment(app)["PORTFOLIXIR_API_TOKEN"]

    [_, placeholder] =
      Regex.run(~r/^PORTFOLIXIR_API_TOKEN=(\S+)$/m, File.read!(".env.example"))

    assert_raise ArgumentError, ~r/^PORTFOLIXIR_API_TOKEN is a placeholder/, fn ->
      principals.(%{"PORTFOLIXIR_API_TOKEN" => placeholder})
    end

    for short <- ["x", String.duplicate("k7Qm", 7) <> "abc"] do
      assert_raise ArgumentError, ~r/^PORTFOLIXIR_API_TOKEN must be at least 32 bytes/, fn ->
        principals.(%{"PORTFOLIXIR_API_TOKEN" => short})
      end
    end

    sound = Base.encode64(:crypto.strong_rand_bytes(48))
    script = Base.encode64(:crypto.strong_rand_bytes(48))
    assert principals.(%{"PORTFOLIXIR_API_TOKEN" => sound}) == [{"mcp", sound}]

    assert principals.(%{
             "PORTFOLIXIR_API_TOKEN" => sound,
             "PORTFOLIXIR_API_TOKENS" => "script=#{script}"
           }) == [{"script", script}, {"mcp", sound}]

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
