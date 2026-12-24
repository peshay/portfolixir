defmodule Portfolixir.ApiTokenRefusalRedactionTest do
  # A token written in the wrong place is refused without being echoed
  # (security review 2026-10-12, H22; ADR-0054 §3: "naming the variable, never
  # the token"). Credentials are synthetic and deterministic. What a release
  # then prints is release_config_test.exs's subject.
  use ExUnit.Case, async: true

  alias Portfolixir.RuntimeConfig

  # 32 bytes -> 44 base64 characters ending in one "=", the shape of
  # `openssl rand -base64 32`. Padding follows from the length alone, so a
  # reader of the log who has the rest has the whole token.
  @padded Base.encode64(for i <- 1..32, into: <<>>, do: <<rem(i * 37 + 11, 256)>>)
  @padded_body String.trim_trailing(@padded, "=")
  # 48 bytes -> 64 base64 characters, no "=", the shape of the documented
  # generator `openssl rand -base64 48`.
  @unpadded Base.encode64(for i <- 1..48, into: <<>>, do: <<rem(i * 53 + 7, 256)>>)
  # 32 lowercase hex characters, what `openssl rand -hex 16` prints: as long as
  # a token must be, and a valid name.
  @hex "3f9a1c0b7e2d4a6f8b1c3e5d7f9a0b2c"
  # As long, URL-safe (what `secrets.token_urlsafe(24)` prints): shaped like a
  # name, but no valid one.
  @url_safe "AbCdEfGhIjKlMnOpQrStUvWxYz012345"
  # PORTFOLIXIR_API_TOKEN as Compose passes it (named "mcp"), sound, unrelated.
  @default String.duplicate("t3Zx", 12)

  # User story (security review 2026-10-12, H22; #1262, the Shell polish list
  # #1357; Sprint 30 closing act, security lens, finding 2):
  # As the operator whose boot log is kept and may be shared,
  # I want a token written in the wrong place refused by its variable, its
  # entry's place and the length of its name, never by its value,
  # so that a swapped pair or a forgotten name never puts my token into the
  # log.
  #
  # Acceptance criteria:
  # - A value is quoted as a name only when it is shorter than a token can be.
  # - The same tokens, written name=token, boot as named principals.
  test "a refusal tells a misplaced token by its place, never by its value" do
    assert byte_size(@hex) == RuntimeConfig.min_token_bytes()
    assert byte_size(@url_safe) == RuntimeConfig.min_token_bytes()

    rows = [
      # {what was written, PORTFOLIXIR_API_TOKENS, PORTFOLIXIR_API_PRINCIPAL,
      #  what the refusal says, what it never does}
      {"a token without a name", @padded, "mcp", ["PORTFOLIXIR_API_TOKENS entry 1", "name=token"],
       @padded_body},
      {"a second entry without a name", "scripts=#{@unpadded}, #{@padded}", "mcp",
       ["PORTFOLIXIR_API_TOKENS entry 2"], @padded_body},
      {"token=name", "#{@unpadded}=scripts", "mcp", ["PORTFOLIXIR_API_TOKENS entry 1"],
       @unpadded},
      {"token=name, the token a valid name", "scripts=#{@unpadded}, #{@hex}=scripts", "mcp",
       ["PORTFOLIXIR_API_TOKENS entry 2", "32 characters", "name=token"], @hex},
      {"token=name, the name like a placeholder", "#{@hex}=secret-reader-agent-workstation1", nil,
       ["PORTFOLIXIR_API_TOKENS entry 1", "placeholder", "32 characters"], @hex},
      {"token=name, the token shaped like a name", "#{@url_safe}=scripts", "mcp",
       ["PORTFOLIXIR_API_TOKENS entry 1"], @url_safe},
      {"a long name twice", "#{@hex}=#{@unpadded}, #{@hex}=#{@padded}", nil, ["twice"], @hex},
      {"one token under a long name and a second", "#{@hex}=#{@unpadded}, scripts=#{@unpadded}",
       nil, [~s("scripts" the same token)], @hex},
      {"one token under a name and a long one", "scripts=#{@unpadded}, #{@hex}=#{@unpadded}", nil,
       ["the same token as", ~s("scripts")], @hex},
      {"a long name in both variables", "#{@hex}=#{@unpadded}", @hex,
       ["PORTFOLIXIR_API_PRINCIPAL and PORTFOLIXIR_API_TOKENS both name"], @hex},
      {"a token as the principal", nil, @unpadded, ["PORTFOLIXIR_API_PRINCIPAL"], @unpadded},
      {"a token shaped like a name as the principal", nil, @url_safe,
       ["PORTFOLIXIR_API_PRINCIPAL"], @url_safe}
    ]

    for {written, named, principal, says, secret} <- rows do
      error =
        assert_raise ArgumentError, fn ->
          RuntimeConfig.api_tokens!(@default, named, principal)
        end

      for part <- says, do: assert(error.message =~ part, "#{written}: #{error.message}")
      refute error.message =~ secret, "#{written}: #{error.message}"
    end

    for token <- [@padded, @unpadded] do
      assert RuntimeConfig.api_tokens!(@default, "scripts=#{token}", "mcp") ==
               [{"scripts", token}, {"mcp", @default}]
    end
  end

  # A pair written token=name whose name is as long as a token must be passes
  # the length floor, so the boot accepts it.
  test "a swapped pair the boot accepts is warned about by its place, never by its name" do
    weak_name = "reader-reader-reader-reader-read"
    assert byte_size(weak_name) == RuntimeConfig.min_token_bytes()

    principals = RuntimeConfig.api_tokens!(@default, "scripts=#{@unpadded}, #{@hex}=#{weak_name}")
    assert principals == [{"scripts", @unpadded}, {@hex, weak_name}, {nil, @default}]

    assert {:warn, message} = RuntimeConfig.weak_tokens_warning(principals)
    assert message =~ "configured token 2"
    refute message =~ @hex
    refute message =~ weak_name
  end
end
