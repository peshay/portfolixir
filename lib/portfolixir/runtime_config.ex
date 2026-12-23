defmodule Portfolixir.RuntimeConfig do
  @moduledoc """
  Small deterministic helpers for runtime configuration parsing.

  Everything here is a pure function over the raw environment strings so the
  release-time decisions in `config/runtime.exs` can be pinned by unit tests
  instead of by a deployment (ADR-0045 §2, #758).
  """

  @true_values ~w(1 true yes on)
  @false_values ~w(0 false no off)
  @loopback {127, 0, 0, 1}
  @any {0, 0, 0, 0}
  @always_allowed_hosts ["localhost", "127.0.0.1"]

  @doc """
  The words `switch/2` reads. `config/dev.exs` writes them out again, because
  it is read before the application is compiled.
  """
  @spec switch_words() :: %{on: [String.t()], off: [String.t()]}
  def switch_words, do: %{on: @true_values, off: @false_values}

  @doc """
  One boolean switch as the environment holds it (security review
  2026-10-12, H06): `1`, `true`, `yes` and `on` are true, `0`, `false`, `no`
  and `off` are false, trimmed and in any case; unset or blank is `default`.
  Anything else is `{:error, value}`, which the callers read as `default`
  and `switch_warning/3` names at boot.
  """
  @spec switch(String.t() | nil, default) :: {:ok, boolean() | default} | {:error, String.t()}
        when default: boolean() | nil
  def switch(value, default) when is_binary(value) do
    case value |> String.trim() |> String.downcase() do
      "" -> {:ok, default}
      word when word in @true_values -> {:ok, true}
      word when word in @false_values -> {:ok, false}
      _unrecognised -> {:error, value}
    end
  end

  def switch(_unset, default), do: {:ok, default}

  # The switches whose unreadable value leaves the instance less protected
  # than the operator meant, each with the state it is then read as.
  @protective_switches [
    {"PHX_FORCE_SSL", false},
    {"DATABASE_SSL", false},
    {"PORTFOLIXIR_BACKGROUND_FETCH", true}
  ]

  @doc """
  The startup check behind H06 (security review 2026-10-12): a switch whose
  value `switch/2` cannot read is named, with the value and the state it is
  read as. A warning, never a refusal. Pure; `Portfolixir.Application` logs it.
  """
  @spec switch_warning(String.t(), String.t() | nil, boolean()) :: :ok | {:warn, String.t()}
  def switch_warning(variable, value, default) do
    case switch(value, default) do
      {:ok, _bool} ->
        :ok

      {:error, value} ->
        {:warn,
         "#{variable} is #{inspect(value)}, which is not a switch value, so it is read as " <>
           "#{if default, do: "on", else: "off"}. Write 1, true, yes or on, or 0, false, no " <>
           "or off."}
    end
  end

  @doc """
  `switch_warning/3` over every protective switch (`PHX_FORCE_SSL`,
  `DATABASE_SSL`, `PORTFOLIXIR_BACKGROUND_FETCH`), read through `get_env`.
  """
  @spec protective_switch_warnings((String.t() -> String.t() | nil)) ::
          [:ok | {:warn, String.t()}]
  def protective_switch_warnings(get_env \\ &protective_switch_value/1) do
    for {variable, default} <- @protective_switches,
        do: switch_warning(variable, get_env.(variable), default)
  end

  # Each name literal, so the environment scan of the outbound invariant can
  # read them (NFR-9 B2).
  defp protective_switch_value("PHX_FORCE_SSL"), do: System.get_env("PHX_FORCE_SSL")
  defp protective_switch_value("DATABASE_SSL"), do: System.get_env("DATABASE_SSL")

  defp protective_switch_value("PORTFOLIXIR_BACKGROUND_FETCH"),
    do: System.get_env("PORTFOLIXIR_BACKGROUND_FETCH")

  def database_ssl?(value \\ System.get_env("DATABASE_SSL", "false"))

  def database_ssl?(value) when is_binary(value), do: truthy?(value)
  def database_ssl?(_value), do: false

  @doc """
  The address the HTTP listener binds. Loopback unless `PHX_BIND_ALL` is one of
  the accepted true values — the same switch and default `config/dev.exs` has
  had all along; production gets it here.
  """
  @spec bind_ip(String.t() | nil) :: :inet.ip4_address()
  def bind_ip(value \\ System.get_env("PHX_BIND_ALL"))
  def bind_ip(value) when is_binary(value), do: if(truthy?(value), do: @any, else: @loopback)
  def bind_ip(_value), do: @loopback

  @doc """
  The Host names a request may carry (`PortfolixirWeb.HostGuard`): `PHX_HOST`,
  the two loopback names, and whatever `PORTFOLIXIR_ALLOWED_HOSTS` adds
  (comma-separated; a reverse-proxy name, a LAN address). Lower-cased, trimmed,
  blanks dropped, duplicates removed, order kept.
  """
  @spec allowed_hosts(String.t() | nil, String.t() | nil) :: [String.t()]
  def allowed_hosts(
        phx_host \\ System.get_env("PHX_HOST"),
        extra \\ System.get_env("PORTFOLIXIR_ALLOWED_HOSTS")
      )

  def allowed_hosts(phx_host, extra) do
    ([phx_host | @always_allowed_hosts] ++ split_hosts(extra))
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&normalize_host/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
  end

  @doc """
  The startup check behind ADR-0045 §2: bound beyond loopback with no UI
  password is a state the operator must have chosen knowingly, so it is named
  in the log rather than left silent. Pure; `Portfolixir.Application` logs it.
  """
  @spec exposure_warning(:inet.ip_address(), String.t() | nil) :: :ok | {:warn, String.t()}
  def exposure_warning(@loopback, _password), do: :ok
  def exposure_warning({0, 0, 0, 0, 0, 0, 0, 1}, _password), do: :ok

  def exposure_warning(_ip, password) when is_binary(password) and password != "", do: :ok

  def exposure_warning(_ip, _password) do
    {:warn,
     "The web UI is bound beyond loopback and PORTFOLIXIR_UI_PASSWORD is not set: " <>
       "every page and every write is reachable by anyone who can reach this port. " <>
       "Set PORTFOLIXIR_UI_PASSWORD, or put reverse-proxy authentication in front " <>
       "(ADR-0045)."}
  end

  @min_ui_password_length 12

  @doc "The UI password length below which a network-bound instance warns at boot (T-2)."
  @spec min_ui_password_length() :: pos_integer()
  def min_ui_password_length, do: @min_ui_password_length

  @doc """
  The startup check behind T-2 of the 2026-09-24 triage (E25 S1, F67): bound
  beyond loopback with a UI password shorter than `min_ui_password_length/0`
  is named in the log. A warning, never a refusal: an instance that already
  runs keeps booting (ADR-0045 §1). No password at all is
  `exposure_warning/2`'s case. Pure; `Portfolixir.Application` logs it.
  """
  @spec password_warning(:inet.ip_address(), String.t() | nil) :: :ok | {:warn, String.t()}
  def password_warning(@loopback, _password), do: :ok
  def password_warning({0, 0, 0, 0, 0, 0, 0, 1}, _password), do: :ok

  def password_warning(_ip, password) when is_binary(password) and password != "" do
    if String.length(password) < @min_ui_password_length do
      {:warn,
       "The web UI is bound beyond loopback and PORTFOLIXIR_UI_PASSWORD is shorter " <>
         "than #{@min_ui_password_length} characters: the login throttle slows guessing, " <>
         "it does not stop it. Choose a longer password (ADR-0045)."}
    else
      :ok
    end
  end

  def password_warning(_ip, _password), do: :ok

  @doc """
  A signing salt derived from `SECRET_KEY_BASE` for one named purpose (#759):
  no installation shares a salt printed in the repository, and the two salts
  (session, LiveView) never coincide. URL-safe base64 of an HMAC, 43 bytes.
  """
  @spec derived_salt(String.t(), String.t()) :: String.t()
  def derived_salt(secret_key_base, purpose)
      when is_binary(secret_key_base) and is_binary(purpose) do
    :hmac
    |> :crypto.mac(:sha256, secret_key_base, "portfolixir." <> purpose <> ".signing_salt")
    |> Base.url_encode64(padding: false)
  end

  @doc """
  The `Plug.SSL` options behind `PHX_FORCE_SSL` (#759): off unless asked for;
  on, plain HTTP is redirected and HSTS is set, with the scheme read from the
  proxy's `x-forwarded-proto`, which `PortfolixirWeb.TrustedProxy` keeps only
  from loopback or a trusted proxy (E25 S1, F09).

  The two loopback names, `localhost` and `127.0.0.1`, are always left on
  plain HTTP — `Plug.SSL`'s own default, which any `:exclude` replaces: the
  container's own health check, and the standalone MCP companion's default
  base URL (E25 S7 review round). So is every host
  `PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS` names, comma-separated (E25 S7,
  F23): the internal name the MCP companion calls the app under on the
  Compose network, where there is no TLS to redirect to. Names are
  normalised like `allowed_hosts/2` (trimmed, lower-cased, a port dropped);
  an excluded host gets neither the redirect nor HSTS.
  """
  @spec force_ssl_opts(String.t() | nil, String.t() | nil) :: false | keyword()
  def force_ssl_opts(
        value \\ System.get_env("PHX_FORCE_SSL"),
        excluded \\ System.get_env("PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS")
      )

  def force_ssl_opts(value, excluded) when is_binary(value) do
    if truthy?(value) do
      hosts =
        (@always_allowed_hosts ++ split_hosts(excluded))
        |> Enum.map(&normalize_host/1)
        |> Enum.reject(&(&1 == ""))
        |> Enum.uniq()

      [rewrite_on: [:x_forwarded_proto], hsts: true, exclude: hosts]
    else
      false
    end
  end

  def force_ssl_opts(_value, _excluded), do: false

  @doc """
  The startup check behind #930: with `PHX_FORCE_SSL` on, the listener bound
  beyond loopback and no trusted proxy beyond loopback, a reverse proxy that
  reaches the instance through the Docker bridge is believed by nobody when it
  says HTTPS (`PortfolixirWeb.TrustedProxy`), so every request it forwards is
  redirected again: a loop. A list that parsed to nothing counts as none, and
  so does a list of loopback entries only, which trusts nothing loopback is
  not believed for already (review pass 1). Only entries of the listener's
  address family count, since `TrustedProxy` never matches a peer against a
  block of the other family (review pass 2). A warning, never a refusal;
  `force_ssl` is `force_ssl_opts/2`'s result, `proxies` `trusted_proxies/1`'s.
  Pure; `Portfolixir.Application` logs it.
  """
  @spec trusted_proxies_warning(
          false | keyword() | nil,
          :inet.ip_address(),
          [{:inet.ip_address(), non_neg_integer()}] | nil
        ) :: :ok | {:warn, String.t()}
  def trusted_proxies_warning(_force_ssl, @loopback, _proxies), do: :ok
  def trusted_proxies_warning(_force_ssl, {0, 0, 0, 0, 0, 0, 0, 1}, _proxies), do: :ok

  def trusted_proxies_warning([_ | _], ip, proxies) do
    proxies = proxies || []

    same_family =
      Enum.filter(proxies, fn {network, _bits} -> tuple_size(network) == tuple_size(ip) end)

    if Enum.all?(same_family, &loopback_block?/1) do
      {:warn,
       "PHX_FORCE_SSL is on, the web UI is bound beyond loopback and " <>
         "PORTFOLIXIR_TRUSTED_PROXIES #{trusted_state(proxies, same_family, ip)}: a reverse " <>
         "proxy reaching this port from another address, such as the Docker bridge " <>
         "gateway, is not believed when it says HTTPS, so every request it forwards " <>
         "is redirected again, in a loop. Name the proxy's address in that variable " <>
         "(docs/home-deployment.md, \"The TLS contract\")."}
    else
      :ok
    end
  end

  def trusted_proxies_warning(_force_ssl, _ip, _proxies), do: :ok

  defp trusted_state([], _same_family, _ip), do: "is not set or not readable"

  defp trusted_state(_proxies, [], ip),
    do: "names no #{family(ip)} address, the family the web UI listens on"

  defp trusted_state(proxies, _loopback_only, ip) do
    if Enum.all?(proxies, &loopback_block?/1),
      do: "names loopback only, which is believed anyway",
      else: "names no #{family(ip)} address beyond loopback, the family the web UI listens on"
  end

  defp family(ip) when tuple_size(ip) == 4, do: "IPv4"
  defp family(_ip), do: "IPv6"

  # A block inside loopback trusts nothing `PortfolixirWeb.TrustedProxy` does
  # not believe already: 127.0.0.0/8 or narrower, or ::1 alone.
  defp loopback_block?({{127, _, _, _}, bits}) when bits >= 8, do: true
  defp loopback_block?({{0, 0, 0, 0, 0, 0, 0, 1}, 128}), do: true
  defp loopback_block?(_block), do: false

  @doc """
  The startup check behind #930's review pass 2: the entries of
  `PORTFOLIXIR_TRUSTED_PROXIES` that did not parse
  (`unreadable_trusted_proxies/1`) are named in a warning of their own,
  whatever `PHX_FORCE_SSL` and the bind say, so a typo is shown rather than
  dropped in silence. Pure; `Portfolixir.Application` logs it.
  """
  @spec unreadable_proxies_warning([String.t()]) :: :ok | {:warn, String.t()}
  def unreadable_proxies_warning([]), do: :ok

  def unreadable_proxies_warning(entries) when is_list(entries) do
    {:warn,
     "PORTFOLIXIR_TRUSTED_PROXIES holds entries that are not an address or a CIDR " <>
       "block, and no proxy is trusted for them: " <>
       Enum.map_join(entries, ", ", &inspect/1) <> "."}
  end

  @doc """
  The startup check behind H04 (security review 2026-10-12): the entries of
  `PORTFOLIXIR_TRUSTED_PROXIES` too wide to name a proxy
  (`overbroad_trusted_proxies/1`) are named in a warning of their own,
  whatever `PHX_FORCE_SSL` and the bind say, with what such a block would
  do. Pure; `Portfolixir.Application` logs it.
  """
  @spec overbroad_proxies_warning([String.t()]) :: :ok | {:warn, String.t()}
  def overbroad_proxies_warning([]), do: :ok

  def overbroad_proxies_warning(entries) when is_list(entries) do
    {:warn,
     "PORTFOLIXIR_TRUSTED_PROXIES holds blocks wider than " <>
       "/#{min_trusted_proxy_prefix(:ipv4)} (IPv4) or /#{min_trusted_proxy_prefix(:ipv6)} " <>
       "(IPv6), which would believe the X-Forwarded-For and X-Forwarded-Proto of nearly " <>
       "every client, letting each choose its throttle source and its scheme; they are " <>
       "ignored, and no proxy is trusted for them: " <>
       Enum.map_join(entries, ", ", &inspect/1) <>
       ". Name the proxy's exact address (docs/home-deployment.md, \"Reverse proxy\")."}
  end

  @min_token_bytes 32
  @placeholder_prefixes ~w(dev-api-token dev-mcp-token test-api-token replace change secret token password example)

  # Fewer distinct characters than this, and a token is plainly not random:
  # `openssl rand -base64 48` prints about forty (H20, T-17).
  @min_token_distinct_chars 12

  @doc """
  The startup check behind H20 (security review 2026-10-12; #1202; T-17):
  the 32-byte floor checks length only, and since #974 the lock slows no
  guess, so a configured token with fewer than
  #{@min_token_distinct_chars} distinct characters is named, by its variable
  or its name and never by its value, in a warning. A name of
  #{@min_token_bytes} characters, the longest a name may be, could be a token
  written `token=name` (Sprint 30 closing act, security lens, finding 2), so
  that token is named by its place among the configured tokens
  (`PORTFOLIXIR_API_TOKENS`' entries in order, then `PORTFOLIXIR_API_TOKEN`)
  instead. A warning, never a refusal: an entropy floor would refuse tokens
  that work today. Pure; `Portfolixir.Application` logs it.
  """
  @spec weak_tokens_warning([{String.t() | nil, String.t()}] | nil) :: :ok | {:warn, String.t()}
  def weak_tokens_warning(principals) when is_list(principals) do
    weak =
      for {{name, token}, place} <- Enum.with_index(principals, 1),
          few_distinct?(token),
          do: describe_principal(name, place)

    case weak do
      [] ->
        :ok

      weak ->
        {:warn,
         "API tokens with fewer than #{@min_token_distinct_chars} distinct characters: " <>
           Enum.join(weak, ", ") <>
           ". The 32-byte floor checks length only and the lock slows no guess, so " <>
           "only a random token keeps the API unguessable: replace each with a random " <>
           "token from `openssl rand -base64 48`."}
    end
  end

  def weak_tokens_warning(_unset), do: :ok

  defp few_distinct?(token) when is_binary(token),
    do: token |> String.graphemes() |> Enum.uniq() |> length() < @min_token_distinct_chars

  defp few_distinct?(_token), do: false

  @doc "The bearer tokens' length floor; the MCP companion holds its token to it too (F01)."
  @spec min_token_bytes() :: pos_integer()
  def min_token_bytes, do: @min_token_bytes

  @doc "The placeholder prefixes a bearer token may not start with; mirrored by the companion."
  @spec token_placeholder_prefixes() :: [String.t()]
  def token_placeholder_prefixes, do: @placeholder_prefixes

  @doc """
  The bearer token a production instance boots with (#761): at least 32 bytes
  and not one of the placeholders the example files ship. Raises with the
  variable's name so the fix is obvious from the log.
  """
  @spec validate_api_token!(String.t() | nil) :: String.t()
  def validate_api_token!(token) when is_binary(token) do
    cond do
      byte_size(token) < @min_token_bytes ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKEN must be at least #{@min_token_bytes} bytes " <>
                "(got #{byte_size(token)}); generate one with `openssl rand -base64 48`"

      placeholder?(token) ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKEN is a placeholder value; generate a real token " <>
                "with `openssl rand -base64 48`"

      true ->
        token
    end
  end

  def validate_api_token!(_missing) do
    raise ArgumentError,
          "PORTFOLIXIR_API_TOKEN is required; generate one with `openssl rand -base64 48`"
  end

  # A token's name is written into the journal's actor label and read back by
  # agents, so it is a short identifier, never free text.
  @principal_name ~r/\A[a-z0-9][a-z0-9_-]{0,31}\z/
  # What a refusal may quote of a value that fails the name rule (H22): a run
  # of identifier characters shorter than the token floor (`min_token_bytes/0`),
  # so nothing that could pass as a token is ever quoted.
  @name_shaped ~r/\A[A-Za-z0-9_-]{1,31}\z/

  @doc """
  The API's principals (E25 S7, G26; the architecture's FU-6, named
  principals): `{name, token}` pairs, the name becoming the journal's actor
  label for every write made with that token.

  `named` is `PORTFOLIXIR_API_TOKENS`, comma-separated `name=token` entries
  (the token is everything after the first `=`; blank entries are skipped); a
  name is 1 to 32 characters of `a-z`, `0-9`, `_` and `-`, starting with a
  letter or a digit. `single` is `PORTFOLIXIR_API_TOKEN`, kept as the
  **unnamed default** (`{nil, token}`, no label, as before names existed) so
  an upgrade changes nothing; it comes last. `single_name` is
  `PORTFOLIXIR_API_PRINCIPAL` (E25 S7 review round, S7E-5): set, it names
  the default (`{name, token}`) under the same name rule, while the token
  itself is taken whole, as before, rather than spliced into
  `PORTFOLIXIR_API_TOKENS`, where a comma or an edge space would split or
  trim it. Compose names the companion's token `mcp` this way. Every token
  meets `validate_api_token!/1`'s rules. Raises at boot, naming the variable
  and the entry but never a token, for a malformed entry, a name used twice
  (across both variables too), a name with no `PORTFOLIXIR_API_TOKEN` to
  name, a token given twice (in either variable: one credential, two names,
  would make the label a guess), and when neither variable holds a token.
  """
  @spec api_tokens!(String.t() | nil, String.t() | nil, String.t() | nil) ::
          [{String.t() | nil, String.t()}]
  def api_tokens!(single, named, single_name \\ nil) do
    named = named |> named_entries() |> Enum.map(&named_principal!/1)
    reject_repeated_names!(named)

    default =
      case single do
        value when is_binary(value) and value != "" ->
          [{default_name!(single_name, named), validate_api_token!(value)}]

        _unset ->
          reject_orphan_name!(single_name)
          []
      end

    principals = named ++ default
    reject_repeated_tokens!(principals)

    if principals == [] do
      raise ArgumentError,
            "PORTFOLIXIR_API_TOKEN or PORTFOLIXIR_API_TOKENS is required; generate a token " <>
              "with `openssl rand -base64 48`"
    end

    principals
  end

  @doc """
  The principals a development instance (`mix phx.server`) uses (E25 S7
  review round, S7E-7): `nil` — the API's fallback to
  `PORTFOLIXIR_API_TOKEN` alone, unchecked, as before — unless
  `PORTFOLIXIR_API_TOKENS` or `PORTFOLIXIR_API_PRINCIPAL` is set; then
  `api_tokens!/3`, under the rules a release boots with.
  """
  @spec dev_api_tokens(String.t() | nil, String.t() | nil, String.t() | nil) ::
          [{String.t() | nil, String.t()}] | nil
  def dev_api_tokens(single, named, principal) do
    if blank?(named) and blank?(principal), do: nil, else: api_tokens!(single, named, principal)
  end

  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_unset), do: true

  # The default token's name, when PORTFOLIXIR_API_PRINCIPAL gives one.
  defp default_name!(name, named) when is_binary(name) do
    case String.trim(name) do
      "" ->
        nil

      name ->
        unless Regex.match?(@principal_name, name) do
          raise ArgumentError,
                "PORTFOLIXIR_API_PRINCIPAL: #{describe_bad_name(name)} must be 1 to 32 " <>
                  "characters of a-z, 0-9, _ and -, starting with a letter or a digit; " <>
                  "the token itself goes into PORTFOLIXIR_API_TOKEN"
        end

        if List.keymember?(named, name, 0) do
          raise ArgumentError,
                "PORTFOLIXIR_API_PRINCIPAL and PORTFOLIXIR_API_TOKENS both name " <>
                  "#{quote_name(name)}; each name is one token"
        end

        name
    end
  end

  defp default_name!(_unset, _named), do: nil

  defp reject_orphan_name!(name) when is_binary(name) do
    if String.trim(name) != "" do
      raise ArgumentError,
            "PORTFOLIXIR_API_PRINCIPAL names PORTFOLIXIR_API_TOKEN, which is not set; set " <>
              "the token or remove the name"
    end
  end

  defp reject_orphan_name!(_unset), do: :ok

  # A refused name is quoted only when it is name-shaped; anything else may
  # be a token written in the wrong place, so only its length is told.
  defp describe_bad_name(name) do
    if Regex.match?(@name_shaped, name),
      do: "the name #{inspect(name)}",
      else: "a name of #{String.length(name)} characters (not shown: it may be a token)"
  end

  defp named_entries(value) when is_binary(value) do
    value
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.with_index(1)
    |> Enum.reject(fn {entry, _position} -> entry == "" end)
  end

  defp named_entries(_unset), do: []

  defp named_principal!({entry, position}) do
    case String.split(entry, "=", parts: 2) do
      [name, token] ->
        name = String.trim(name)

        unless Regex.match?(@principal_name, name) do
          raise ArgumentError,
                "PORTFOLIXIR_API_TOKENS entry #{position}: #{describe_bad_name(name)} must " <>
                  "be 1 to 32 characters of a-z, 0-9, _ and -, starting with a letter or a " <>
                  "digit; if this entry is a bare token, write it as name=token"
        end

        # Spaces around the "=" belong to neither side: a token kept with
        # them would pass every check and match no bearer a client sends.
        {name, named_token!(name, String.trim(token), position)}

      [_no_separator] ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKENS entry #{position} is not name=token; write each entry " <>
                "as name=token, comma-separated (a token there cannot contain a comma)"
    end
  end

  # A refused token is told by its entry's position and the length of its
  # name, never by the name: a pair written token=name whose token passes the
  # name rule (32 lowercase hex characters, say) would print the token as the
  # name (#1262), below the floor or, with a 32-character name that starts
  # like a placeholder, above it (Sprint 30 closing act, security lens,
  # finding 2).
  defp named_token!(name, token, position) do
    cond do
      byte_size(token) < @min_token_bytes ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKENS entry #{position}: the token must be at least " <>
                "#{@min_token_bytes} bytes (got #{byte_size(token)}), and its name has " <>
                "#{String.length(name)} characters (not shown: it may be a token); if the " <>
                "pair is written token=name, write it as name=token, otherwise generate a " <>
                "token with `openssl rand -base64 48`"

      placeholder?(token) ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKENS entry #{position}: the token is a placeholder value, " <>
                "and its name has #{String.length(name)} characters (not shown: it may be a " <>
                "token); if the pair is written token=name, write it as name=token, " <>
                "otherwise generate a real token with `openssl rand -base64 48`"

      true ->
        token
    end
  end

  defp reject_repeated_names!(named) do
    named
    |> Enum.map(&elem(&1, 0))
    |> Enum.frequencies()
    |> Enum.find(fn {_name, count} -> count > 1 end)
    |> case do
      nil ->
        :ok

      {name, _count} ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKENS names #{quote_name(name)} twice; each name is one token"
    end
  end

  # The same credential under two entries would make the journal's label a
  # guess, so it is refused rather than resolved by order.
  defp reject_repeated_tokens!(principals) do
    principals
    |> Enum.with_index(1)
    |> Enum.reduce_while(%{}, fn {{name, token}, place}, seen ->
      case Map.fetch(seen, token) do
        {:ok, first} -> {:halt, {:repeated, first, {name, place}}}
        :error -> {:cont, Map.put(seen, token, {name, place})}
      end
    end)
    |> case do
      {:repeated, {first, first_place}, {second, second_place}} ->
        raise ArgumentError,
              "PORTFOLIXIR_API_TOKENS gives #{describe_principal(second, second_place)} the " <>
                "same token as #{describe_principal(first, first_place)}; each token has one name"

      _distinct ->
        :ok
    end
  end

  # A principal by its variable or its name; a name that could be a token (as
  # long as the token floor) by its place among the configured tokens instead.
  defp describe_principal(nil, _place), do: "PORTFOLIXIR_API_TOKEN"

  defp describe_principal(name, place) do
    if Regex.match?(@name_shaped, name),
      do: inspect(name),
      else:
        "configured token #{place} (PORTFOLIXIR_API_TOKENS' entries in order, then " <>
          "PORTFOLIXIR_API_TOKEN; its name of #{String.length(name)} characters is not " <>
          "shown: it may be a token)"
  end

  # A valid name, quoted only when it is shorter than a token can be.
  defp quote_name(name) do
    if Regex.match?(@name_shaped, name),
      do: inspect(name),
      else: "a name of #{String.length(name)} characters (not shown: it may be a token)"
  end

  defp placeholder?(token, prefixes \\ @placeholder_prefixes) do
    lowered = String.downcase(token)
    Enum.any?(prefixes, &String.starts_with?(lowered, &1))
  end

  # What the cookie store needs, and what `openssl rand -base64 48` prints.
  @min_secret_key_base_bytes 64
  # The placeholders, plus the prefixes of the literal committed in
  # config/test.exs and of the one config/dev.exs held until N-01, which
  # anyone can read.
  @secret_key_base_placeholders @placeholder_prefixes ++
                                  ~w(dev_secret_key_base test_secret_key_base)

  @doc """
  The `SECRET_KEY_BASE` a production instance boots with (E25 S1, F67): at
  least #{@min_secret_key_base_bytes} bytes, not a placeholder the example
  files ship, and not a literal committed in this repository. Raises with the
  variable's name, mirroring `validate_api_token!/1`.
  """
  @spec validate_secret_key_base!(String.t() | nil) :: String.t()
  def validate_secret_key_base!(secret) when is_binary(secret) do
    cond do
      byte_size(secret) < @min_secret_key_base_bytes ->
        raise ArgumentError,
              "SECRET_KEY_BASE must be at least #{@min_secret_key_base_bytes} bytes " <>
                "(got #{byte_size(secret)}); generate one with `openssl rand -base64 48`"

      placeholder?(secret, @secret_key_base_placeholders) ->
        raise ArgumentError,
              "SECRET_KEY_BASE is a placeholder or a value committed in the repository; " <>
                "generate a real one with `openssl rand -base64 48`"

      true ->
        secret
    end
  end

  def validate_secret_key_base!(_missing) do
    raise ArgumentError,
          "SECRET_KEY_BASE is required; generate one with `openssl rand -base64 48`"
  end

  @dev_secret_key_base_path "_build/dev_secret_key_base"

  @doc """
  Where a development server keeps the signing key it generated: under the
  build directory, which git and the image build leave out, relative to the
  project root Mix runs in.
  """
  @spec dev_secret_key_base_path() :: String.t()
  def dev_secret_key_base_path, do: @dev_secret_key_base_path

  @doc """
  The signing key a development server boots with (`MIX_ENV=dev`: `mix
  phx.server`, the README's "Run from source", the development stack; N-01).
  No configuration file holds one. An exported `SECRET_KEY_BASE` is taken by
  the release's rules (`validate_secret_key_base!/1`); without one the key is
  generated once per checkout into `path`, readable by its owner only, and
  read from there on every later start, so a restart ends no session.
  """
  @spec dev_secret_key_base!(String.t() | nil, Path.t()) :: String.t()
  def dev_secret_key_base!(exported, path \\ @dev_secret_key_base_path) do
    if is_binary(exported) and String.trim(exported) != "",
      do: validate_secret_key_base!(exported),
      else: stored_dev_secret_key_base!(path)
  end

  # `path` is the constant above, or a test's own directory: these two
  # functions run while the configuration is read, before the application
  # serves, and no request reaches them.
  # sobelow_skip ["Traversal.FileModule"]
  defp stored_dev_secret_key_base!(path) do
    case File.read(path) do
      {:ok, stored} ->
        check_stored_dev_secret_key_base!(stored, path)

      {:error, :enoent} ->
        generate_dev_secret_key_base!(path)
        path |> File.read!() |> check_stored_dev_secret_key_base!(path)

      {:error, reason} ->
        raise ArgumentError,
              "the development signing key in #{path} cannot be read " <>
                "(#{:file.format_error(reason)}); fix the file or export SECRET_KEY_BASE"
    end
  end

  defp check_stored_dev_secret_key_base!(stored, path) do
    key = String.trim(stored)

    if byte_size(key) < @min_secret_key_base_bytes do
      raise ArgumentError,
            "the development signing key in #{path} is shorter than " <>
              "#{@min_secret_key_base_bytes} bytes; delete the file to have a new one " <>
              "generated, or export SECRET_KEY_BASE"
    end

    key
  end

  # Written beside its final name and linked into place: the link is atomic
  # and refuses a name that exists, so of two servers started at once one
  # key is stored, whole, and both read that one.
  # sobelow_skip ["Traversal.FileModule"]
  defp generate_dev_secret_key_base!(path) do
    key = Base.encode64(:crypto.strong_rand_bytes(48))
    draft = path <> "." <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)

    try do
      File.mkdir_p!(Path.dirname(path))
      File.write!(draft, "", [:exclusive])
      File.chmod!(draft, 0o600)
      File.write!(draft, key <> "\n")

      case File.ln(draft, path) do
        :ok -> :ok
        {:error, :eexist} -> :ok
        # A file system without hard links: the rename is atomic as well.
        {:error, _no_link} -> File.rename!(draft, path)
      end
    rescue
      error in File.Error ->
        reraise ArgumentError,
                [
                  message:
                    "the development signing key could not be stored in #{path} " <>
                      "(#{Exception.message(error)}); make the directory writable or " <>
                      "export SECRET_KEY_BASE"
                ],
                __STACKTRACE__
    after
      File.rm(draft)
    end
  end

  # What `openssl rand -hex 32` prints is twice this.
  @min_database_password_bytes 32

  @doc """
  The `DATABASE_URL` a release boots with (security review 2026-10-12, H18;
  T-14): its password, which the Compose deployment takes from
  `POSTGRES_PASSWORD`, is present, at least #{@min_database_password_bytes}
  bytes and not a placeholder the example files ship. Raises naming the
  variables, never the value; the URL is returned unchanged.
  """
  @spec validate_database_url!(String.t()) :: String.t()
  def validate_database_url!(url) when is_binary(url) do
    password = database_password(url)

    cond do
      password == "" ->
        database_password_error!("is empty")

      byte_size(password) < @min_database_password_bytes ->
        database_password_error!(
          "is shorter than #{@min_database_password_bytes} bytes (got #{byte_size(password)})"
        )

      placeholder?(password) ->
        database_password_error!("is a placeholder")

      true ->
        url
    end
  end

  defp database_password(url) do
    case URI.parse(url).userinfo do
      nil ->
        ""

      userinfo ->
        case String.split(userinfo, ":", parts: 2) do
          [_user, password] -> URI.decode(password)
          [_user] -> ""
        end
    end
  end

  defp database_password_error!(what) do
    raise ArgumentError,
          "the database password in DATABASE_URL (POSTGRES_PASSWORD in the Compose " <>
            "deployment) #{what}; generate one with `openssl rand -hex 32`"
  end

  @database_url_shape "postgres://user:password@host:port/database"

  @doc """
  The `DATABASE_URL` a production instance boots with (security review
  2026-10-12, H72): read as the Repo reads it, it names a host and a single
  database name, carries no fragment, and every `%` in its user and password
  starts a two-digit escape.
  Raises naming the variable and what is wrong, never its value: the Repo's
  own error would print the whole URL, password included, into the log.
  """
  @spec database_url!(String.t() | nil) :: String.t()
  def database_url!(url) when is_binary(url) and url != "" do
    case database_url_problem(url) do
      nil ->
        url

      problem ->
        raise ArgumentError,
              "DATABASE_URL #{problem}; write it as #{@database_url_shape}, with a " <>
                "password of letters and digits (`openssl rand -hex 32`) or one whose " <>
                "/, # and ? are percent-encoded, and whose % starts a two-digit escape"
    end
  end

  def database_url!(_missing) do
    raise ArgumentError, "DATABASE_URL is required (#{@database_url_shape})"
  end

  # What is wrong with the URL, in words that hold none of its parts. Read
  # with `URI.parse/1`, as the Repo reads it, so every URL the Repo accepted
  # still boots and only the ones it would stop on are refused here.
  defp database_url_problem(url) do
    uri = URI.parse(url)

    cond do
      uri.host in [nil, ""] -> "names no host"
      not (is_binary(uri.path) and uri.path =~ ~r"\A/[^/]+\z") -> "names no single database"
      uri.fragment != nil -> "holds a # that ends it early"
      not decodable?(uri.userinfo) -> "holds a user or password that is not percent-encoded"
      true -> nil
    end
  end

  # A % that does not start a two-digit hex escape would be read as
  # something else than the operator wrote, silently.
  defp decodable?(nil), do: true
  defp decodable?(userinfo), do: not Regex.match?(~r/%(?![0-9A-Fa-f]{2})/, userinfo)

  # The query keys the Repo is handed through the URL, all integers; the TLS
  # keys are read here and taken out of it, so nothing in the URL overrides
  # the decision below (Ecto merges the URL's options over the Repo's).
  @kept_query_keys ~w(pool_size timeout idle_interval)
  @verifying_tls_modes ~w(require verify-ca verify-full)
  @permissive_tls_modes ~w(disable allow prefer)

  @doc """
  The Repo's `url` and `ssl` options (security review 2026-10-12, K03), from
  `DATABASE_URL` (checked by `database_url!/1`), `DATABASE_SSL` and
  `DATABASE_SSL_CA_FILE`.

  The URL's query is read here: libpq's `sslmode=require`, `verify-ca` and
  `verify-full`, and `ssl=true`, turn TLS on, always verifying the server's
  certificate and name (Postgrex's defaults over the operating system's
  trust store); `ssl=false` turns it off. `sslmode=disable`, `allow` and
  `prefer`, which let a connection run without TLS, any other `ssl` or
  `sslmode` value, and any key other than those and `pool_size`, `timeout`
  and `idle_interval` are refused. A URL setting that contradicts an
  explicit `DATABASE_SSL` is refused naming both; when one of them is silent
  the other decides, and with both silent TLS is off. The TLS keys are taken
  out of the URL the Repo reads.

  `DATABASE_SSL_CA_FILE`, an absolute path to a readable PEM file, names the
  CA that signed the database's certificate (a private CA) in place of the
  trust store, keeping the verification; it needs TLS on. Every refusal
  names the variable, never a value from the URL.
  """
  @spec database_options!(String.t() | nil, String.t() | nil, String.t() | nil) :: keyword()
  def database_options!(url, ssl, ca_file) do
    url = database_url!(url)
    {base, query} = split_query(url)
    {kept, url_tls} = database_query!(query)
    tls = database_tls!(url_tls, database_ssl_switch(ssl))

    [url: rebuild_query(base, kept), ssl: database_ssl_option!(tls, ca_file)]
  end

  defp split_query(url) do
    case String.split(url, "?", parts: 2) do
      [base, query] -> {base, query}
      [base] -> {base, ""}
    end
  end

  defp rebuild_query(base, []), do: base
  defp rebuild_query(base, kept), do: base <> "?" <> URI.encode_query(kept)

  defp database_query!(query) do
    query
    |> decode_query!()
    |> Enum.reduce({[], []}, fn {key, value}, {kept, tls} ->
      case database_query_key!(key, value) do
        {:keep, pair} -> {[pair | kept], tls}
        {:tls, on?} -> {kept, [on? | tls]}
      end
    end)
    |> then(fn {kept, tls} -> {Enum.reverse(kept), url_tls!(Enum.uniq(tls))} end)
  end

  defp decode_query!(query) do
    Enum.to_list(URI.query_decoder(query))
  rescue
    ArgumentError ->
      reraise ArgumentError,
              [message: "DATABASE_URL holds a query that is not percent-encoded"],
              __STACKTRACE__
  end

  defp database_query_key!("ssl", "true"), do: {:tls, true}
  defp database_query_key!("ssl", "false"), do: {:tls, false}

  defp database_query_key!("ssl", _value),
    do: raise(ArgumentError, "DATABASE_URL holds an ssl= other than true or false")

  defp database_query_key!("sslmode", mode) when mode in @verifying_tls_modes, do: {:tls, true}

  defp database_query_key!("sslmode", mode) when mode in @permissive_tls_modes do
    raise ArgumentError,
          "DATABASE_URL asks for sslmode=#{mode}, which lets the connection run without " <>
            "TLS; use sslmode=verify-full, or remove it and leave TLS to DATABASE_SSL"
  end

  defp database_query_key!("sslmode", _mode) do
    raise ArgumentError,
          "DATABASE_URL holds an sslmode the application does not read; use " <>
            "sslmode=verify-full or require"
  end

  defp database_query_key!(key, value) when key in @kept_query_keys do
    case Integer.parse(value) do
      {_int, ""} ->
        {:keep, {key, value}}

      _ ->
        raise ArgumentError, "DATABASE_URL holds a #{key} that is not a whole number"
    end
  end

  defp database_query_key!(key, _value) do
    raise ArgumentError,
          "DATABASE_URL holds the query key #{inspect(key)}, which the application does " <>
            "not read; it reads ssl, sslmode, pool_size, timeout and idle_interval"
  end

  defp url_tls!([]), do: nil
  defp url_tls!([on?]), do: on?

  defp url_tls!(_both) do
    raise ArgumentError,
          "DATABASE_URL turns TLS both on and off in its query; keep one setting"
  end

  # DATABASE_SSL as `switch/2` reads it; an unreadable value is silent here,
  # as it is off everywhere else, and named at boot (H06).
  defp database_ssl_switch(value) do
    case switch(value, nil) do
      {:ok, setting} -> setting
      {:error, _value} -> nil
    end
  end

  defp database_tls!(nil, nil), do: false
  defp database_tls!(nil, env), do: env
  defp database_tls!(url, nil), do: url
  defp database_tls!(same, same), do: same

  defp database_tls!(url, env) do
    raise ArgumentError,
          "DATABASE_URL turns TLS to the database #{on_off(url)} while DATABASE_SSL turns " <>
            "it #{on_off(env)}; remove one of the two settings or make them agree"
  end

  defp on_off(true), do: "on"
  defp on_off(false), do: "off"

  defp database_ssl_option!(tls, ca_file) do
    case ca_file && String.trim(ca_file) do
      blank when blank in [nil, ""] -> tls
      path -> [cacertfile: ca_file!(tls, path)]
    end
  end

  defp ca_file!(false, _path) do
    raise ArgumentError,
          "DATABASE_SSL_CA_FILE is set but TLS to the database is off; set " <>
            "DATABASE_SSL=true or add sslmode=verify-full to DATABASE_URL"
  end

  defp ca_file!(true, path) do
    cond do
      Path.type(path) != :absolute ->
        raise ArgumentError, "DATABASE_SSL_CA_FILE must be an absolute path, got a relative one"

      not File.regular?(path) ->
        raise ArgumentError, "DATABASE_SSL_CA_FILE names no readable file"

      true ->
        path
    end
  end

  defp truthy?(value), do: switch(value, false) == {:ok, true}

  defp split_hosts(nil), do: []
  defp split_hosts(extra) when is_binary(extra), do: String.split(extra, ",")

  # A Host header carries no port by the time Plug hands it over, and an IPv6
  # literal carries its brackets; the operator writes `example.com:8443` or
  # `::1` and both must match. Port stripped, a bare IPv6 literal bracketed.
  defp normalize_host(host) do
    host = host |> String.trim() |> String.downcase()

    cond do
      host == "" ->
        ""

      String.starts_with?(host, "[") ->
        host |> String.split("]:") |> hd() |> ensure_bracket()

      match?({:ok, {_, _, _, _, _, _, _, _}}, :inet.parse_strict_address(to_charlist(host))) ->
        "[" <> host <> "]"

      true ->
        host |> String.split(":") |> hd()
    end
  end

  defp ensure_bracket(host), do: if(String.ends_with?(host, "]"), do: host, else: host <> "]")

  @doc """
  The directory stored logos are written to and served from, from
  `PORTFOLIXIR_LOGO_DIR` (E25 S2, F59). Unset or blank leaves the default, the
  release's own `priv/static/security_logos` (`nil` here); the release image
  names a directory of its own, on a volume outside the read-only release
  tree. A relative path is refused, naming the variable: a release would
  resolve it against that read-only tree.
  """
  @spec logo_dir(String.t() | nil) :: Path.t() | nil
  def logo_dir(value \\ System.get_env("PORTFOLIXIR_LOGO_DIR"))

  def logo_dir(value) when is_binary(value) do
    case String.trim(value) do
      "" ->
        nil

      dir ->
        if Path.type(dir) == :absolute do
          dir
        else
          raise ArgumentError,
                "PORTFOLIXIR_LOGO_DIR must be an absolute path, got a relative one"
        end
    end
  end

  def logo_dir(_value), do: nil

  @doc """
  The news fetcher's user agent, from `PORTFOLIXIR_NEWS_USER_AGENT`
  (ADR-0056 §5, B8): the operator's own, with the contact the SEC's
  fair-access policy asks for. Unset or blank is none (`nil`): a feed on
  `sec.gov` then makes no request (`user_agent_missing`). Set or not, it
  is sent to `sec.gov` and its subdomains only; every other feed is sent
  the app's own (ADR-0056 C6). A value is taken trimmed; one with a control
  character is refused, naming the variable and not the value, because it
  becomes a request header.
  """
  @spec news_user_agent(String.t() | nil) :: String.t() | nil
  def news_user_agent(value \\ System.get_env("PORTFOLIXIR_NEWS_USER_AGENT"))

  def news_user_agent(value) when is_binary(value) do
    case String.trim(value) do
      "" ->
        nil

      agent ->
        if String.match?(agent, ~r/[\x00-\x1f\x7f]/) do
          raise ArgumentError,
                "PORTFOLIXIR_NEWS_USER_AGENT must not contain control characters " <>
                  "(it is sent as a request header)"
        else
          agent
        end
    end
  end

  def news_user_agent(_value), do: nil

  @doc """
  The chain source's own base URL, from `PORTFOLIXIR_BITCOIN_ESPLORA_URL`
  (ADR-0059 §3): the operator's own mempool or Esplora instance, which
  replaces mempool.space and blockstream.info. Unset or blank is none
  (`nil`); a value is taken trimmed. It is not judged here: the adapter
  (`Portfolixir.Chains.Esplora.check_own_url/1`) checks it with name
  resolution before every run, and a refused URL becomes a reason on the
  chain's health read rather than a boot that fails.
  """
  @spec bitcoin_esplora_url(String.t() | nil) :: String.t() | nil
  def bitcoin_esplora_url(value \\ System.get_env("PORTFOLIXIR_BITCOIN_ESPLORA_URL"))

  def bitcoin_esplora_url(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      url -> url
    end
  end

  def bitcoin_esplora_url(_value), do: nil

  @doc """
  Whether the release fetches from public hosts by itself, from
  `PORTFOLIXIR_BACKGROUND_FETCH` (#1026): logo discovery and the scheduled
  quote and FX sync. The words development reads turn it off (`0`, `false`,
  `no`, `off`, in any case; `config/dev.exs`, #963), and the release also
  reads them around a blank (`switch/2`); anything else, or nothing, leaves
  the release as `config/prod.exs` sets it, and a value that is not a switch
  value is named at boot (H06). The switch can only turn fetching off, and only
  what the release does by itself: a sync, logo update or search someone
  starts still calls out.
  """
  @spec background_fetch?(String.t() | nil) :: boolean()
  def background_fetch?(value \\ System.get_env("PORTFOLIXIR_BACKGROUND_FETCH"))

  def background_fetch?(value) when is_binary(value), do: switch(value, true) != {:ok, false}

  def background_fetch?(_value), do: true

  @default_session_days 30

  @doc """
  How long a UI login stays valid, in seconds, from `PORTFOLIXIR_SESSION_DAYS`
  (#777, ADR-0045 §1). A positive number of days becomes seconds; `0` means no
  lifetime at all, the browser-session cookie of before; anything absent or
  unreadable falls back to #{@default_session_days} days rather than to a
  surprise.
  """
  @spec session_max_age(String.t() | integer() | nil) :: pos_integer() | nil
  def session_max_age(0), do: nil
  def session_max_age(days) when is_integer(days) and days > 0, do: days * 86_400

  def session_max_age(value) when is_binary(value) do
    case value |> String.trim() |> Integer.parse() do
      {0, ""} -> nil
      {days, ""} when days > 0 -> days * 86_400
      _ -> @default_session_days * 86_400
    end
  end

  def session_max_age(_value), do: @default_session_days * 86_400

  @doc """
  The startup check behind `session_max_age/1` (security review 2026-10-12,
  H19): a `PORTFOLIXIR_SESSION_DAYS` that is set but not a whole number of
  days — a fraction, a unit suffix, a negative number, a typo — falls back to
  the #{@default_session_days}-day default, and the warning names the value so
  the fallback is not silent. Unset, blank, `0` and a positive whole number
  pass. Pure; `Portfolixir.Application` logs it.
  """
  @spec session_days_warning(String.t() | integer() | nil) :: :ok | {:warn, String.t()}
  def session_days_warning(value) when is_binary(value) do
    trimmed = String.trim(value)

    case Integer.parse(trimmed) do
      _blank when trimmed == "" -> :ok
      {days, ""} when days >= 0 -> :ok
      _unreadable -> unreadable_session_days(value)
    end
  end

  def session_days_warning(_value), do: :ok

  defp unreadable_session_days(value) do
    {:warn,
     "PORTFOLIXIR_SESSION_DAYS is #{inspect(value)}, not a whole number of days; a UI " <>
       "login lasts the default #{@default_session_days} days instead. Set a whole " <>
       "number of days, or 0 for a login that ends when the browser closes."}
  end

  @doc """
  The proxies whose forwarding headers the application believes (#771, E25 S1
  F09): their `x-forwarded-for` names the throttle's source, and their
  `x-forwarded-proto` the scheme, which loopback may also set.
  `PORTFOLIXIR_TRUSTED_PROXIES`, comma-separated addresses or CIDR blocks
  (`127.0.0.1`, `172.18.0.1`, `::1`, a block such as `192.0.2.0/29`). Empty
  by default: a header nobody vouches for is never a source. Entries that do
  not parse are dropped, and so is a block wider than
  `min_trusted_proxy_prefix/1` (security review 2026-10-12, H04), which would
  believe nearly every client; `overbroad_trusted_proxies/1` lists those.
  """
  @spec trusted_proxies(String.t() | nil) :: [{:inet.ip_address(), non_neg_integer()}]
  def trusted_proxies(value \\ System.get_env("PORTFOLIXIR_TRUSTED_PROXIES"))

  def trusted_proxies(value) when is_binary(value) do
    for entry <- proxy_entries(value), {:ok, block} <- [parse_cidr(entry)], do: block
  end

  def trusted_proxies(_value), do: []

  @doc """
  The shortest prefix a trusted-proxy block may have, per address family: a
  shorter one covers the clients as well as any proxy (H04).
  """
  @spec min_trusted_proxy_prefix(:ipv4 | :ipv6) :: pos_integer()
  def min_trusted_proxy_prefix(:ipv4), do: 8
  def min_trusted_proxy_prefix(:ipv6), do: 32

  @doc """
  The entries of `PORTFOLIXIR_TRUSTED_PROXIES` that parse but are wider than
  `min_trusted_proxy_prefix/1`, and that `trusted_proxies/1` therefore drops,
  trimmed and in order: the startup warning names them (H04).
  """
  @spec overbroad_trusted_proxies(String.t() | nil) :: [String.t()]
  def overbroad_trusted_proxies(value \\ System.get_env("PORTFOLIXIR_TRUSTED_PROXIES"))

  def overbroad_trusted_proxies(value) when is_binary(value),
    do: value |> proxy_entries() |> Enum.filter(&(parse_cidr(&1) == :overbroad))

  def overbroad_trusted_proxies(_value), do: []

  @doc """
  The entries of `PORTFOLIXIR_TRUSTED_PROXIES` that do not parse, and that
  `trusted_proxies/1` therefore drops, trimmed and in order: the startup
  warning names them (#930, review pass 1).
  """
  @spec unreadable_trusted_proxies(String.t() | nil) :: [String.t()]
  def unreadable_trusted_proxies(value \\ System.get_env("PORTFOLIXIR_TRUSTED_PROXIES"))

  def unreadable_trusted_proxies(value) when is_binary(value),
    do: value |> proxy_entries() |> Enum.filter(&(parse_cidr(&1) == :error))

  def unreadable_trusted_proxies(_value), do: []

  defp proxy_entries(value) do
    value
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  @doc "Whether `ip` lies inside one of the trusted blocks."
  @spec trusted_proxy?(:inet.ip_address(), [{:inet.ip_address(), non_neg_integer()}]) :: boolean()
  def trusted_proxy?(ip, blocks) when is_tuple(ip) and is_list(blocks) do
    Enum.any?(blocks, fn {network, prefix} -> in_block?(ip, network, prefix) end)
  end

  defp parse_cidr(entry) do
    {address, prefix} =
      case String.split(entry, "/", parts: 2) do
        [address, prefix] -> {address, Integer.parse(prefix)}
        [address] -> {address, :whole}
      end

    with {:ok, ip} <- :inet.parse_strict_address(to_charlist(address)),
         {:ok, bits} <- prefix_for(ip, prefix) do
      if bits < min_trusted_proxy_prefix(ip_family(ip)), do: :overbroad, else: {:ok, {ip, bits}}
    else
      _ -> :error
    end
  end

  defp ip_family(ip) when tuple_size(ip) == 4, do: :ipv4
  defp ip_family(_ip), do: :ipv6

  defp prefix_for({_, _, _, _}, :whole), do: {:ok, 32}
  defp prefix_for({_, _, _, _, _, _, _, _}, :whole), do: {:ok, 128}
  defp prefix_for({_, _, _, _}, {bits, ""}) when bits in 0..32, do: {:ok, bits}
  defp prefix_for({_, _, _, _, _, _, _, _}, {bits, ""}) when bits in 0..128, do: {:ok, bits}
  defp prefix_for(_ip, _prefix), do: :error

  defp in_block?(ip, network, prefix) when tuple_size(ip) == tuple_size(network) do
    width = if tuple_size(ip) == 4, do: 8, else: 16
    total = width * tuple_size(ip)
    shift = total - prefix

    Bitwise.bsr(to_integer(ip, width), shift) == Bitwise.bsr(to_integer(network, width), shift)
  end

  defp in_block?(_ip, _network, _prefix), do: false

  defp to_integer(address, width) do
    address
    |> Tuple.to_list()
    |> Enum.reduce(0, fn part, acc -> Bitwise.bsl(acc, width) + part end)
  end
end
