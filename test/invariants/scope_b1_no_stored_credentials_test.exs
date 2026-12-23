defmodule Portfolixir.Invariants.ScopeB1NoStoredCredentialsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.CredentialName, only: [credential?: 1]

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # NFR-9 backstop B1 (Sprint 16 Lane N, #885). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator whose instance holds no bank or broker access at all,
  # I want a meta-test that fails the moment any stored structure could hold a
  # credential — a schema field, a virtual field, a table, a column, a settings
  # key, or a name a session, a cookie or the browser's storage keeps a value
  # under —
  # so that neither the order-placing broker connection (a permanent non-goal)
  # nor Phase 3's read-only sync (gated behind its ADR and built-in auth) can
  # arrive through a migration that quietly adds a PIN column.
  #
  # Acceptance criteria:
  # - No Ecto schema field, virtual field or redacted field names a credential.
  # - No table or column of the application's database schema names one.
  # - No settings key names one, and every key is a literal or an attribute the
  #   scan can read: a helper's key is followed to its callers, and a public
  #   function that writes under a key it is handed is refused (a computed key
  #   could store any name).
  # - Nor does any other `@*_key` constant of lib/, any name a session or a
  #   cookie is written under, or any name a script keeps a value under in the
  #   browser's storage; one the scan cannot read is registered with its reason.
  # - The UI password and the API tokens are environment configuration, never
  #   stored; `ui_auth_test.exs` reads what a login leaves in the browser. The
  #   one allowlisted name is the session key that binds a login to the UI
  #   password by a keyed HMAC of it (E25 S1, #886): not the password, and
  #   nothing a cookie reader can test guesses against.
  # - The matcher (`Portfolixir.CredentialName`, shared with B2) catches
  #   synthetic violations of each kind, so a clean tree cannot pass vacuously.
  # - An allowlist entry carries a reason and still excuses something real.
  #
  # The limit, stated rather than hidden: B1 reads names, not values. A
  # free-form value — a security's `attributes` map, a `notes` text — can hold
  # anything a caller writes into it, a credential included; what keeps one
  # out is that nothing in the app asks for one, and review, not this test.

  # `{kind, name} => reason`. Nothing stored in Portfolixir is a credential. An
  # entry needs a written reason and must still excuse a real name; the UI
  # password and the API tokens live in the environment and never need one.
  @allowlist %{
    # ADR-0056 §2 (Sprint 27, N2).
    {:field, "Portfolixir.News.Alias", "token"} =>
      "a name or symbol the news matcher looks up as a word in a feed's text (ADR-0056 " <>
        "§2: an alias `{token, context, case}` of a security's news identity), stored in " <>
        "securities.news_aliases; it authenticates nothing and opens no bank or broker",
    {:key, "ui_password_fingerprint"} =>
      "a signed session-cookie key, not a settings row: it holds a keyed HMAC of the " <>
        "environment's UI password (key derived from SECRET_KEY_BASE) so that changing " <>
        "the password ends every session (E25 S1 F02, #886); it is not the password, " <>
        "cannot be tested against without the server's secret, and opens no bank or broker"
  }

  # `{path, function} => reason`: a value kept under a name the scan cannot read.
  @unread_names %{
    {"lib/portfolixir_web/preference_cookie.ex", "put_resp_cookie"} =>
      "the one writer of the preference cookies: the name is its caller's, with the " <>
        "`__Host-` prefix over HTTPS, and is read at every call of PreferenceCookie.put/3"
  }

  # The functions that keep a value under a name, and which argument the name is.
  @keepers %{put_session: 1, put_resp_cookie: 1}
  @preference_cookie [:PortfolixirWeb, :PreferenceCookie]

  # Ways to write a cookie or a session past those functions.
  @written_by_hand ["set-cookie", :resp_cookies, :plug_session]

  @settings [:Portfolixir, :Settings]
  @setting [:Portfolixir, :Settings, :Setting]

  # The one public function of the settings store that takes a key: it reads.
  @public_reader {:get, 1}

  setup_all do
    {keys, unread} = lib_keys()
    {:ok, keys: keys, unread: unread}
  end

  describe "the stored structure" do
    test "no Ecto schema field, virtual field or redacted field names a credential" do
      schemas = app_schemas()

      assert length(schemas) > 10, "the schema scan found too few schemas to be meaningful"

      offenders = schemas |> Enum.flat_map(&schema_names/1) |> reject_allowlisted()

      assert offenders == [],
             "Credential-bearing schema fields (NFR-9 B1; Phase 3 is gated behind " <>
               "its ADR and built-in auth):\n" <> Enum.map_join(offenders, "\n", &inspect/1)
    end

    test "no table or column of the database schema names a credential" do
      rows = database_rows()

      assert Enum.any?(rows, &match?({"transactions", _}, &1)),
             "the structure scan did not see the transactions table"

      offenders = rows |> structure_names() |> reject_allowlisted()

      assert offenders == [],
             "Credential-bearing tables or columns (NFR-9 B1):\n" <>
               Enum.map_join(offenders, "\n", &inspect/1)
    end

    test "every name lib/ keeps a value under is read, and none names a credential",
         %{keys: keys, unread: unread} do
      for key <- ~w(default_view_id live_socket_id portfolixir_locale portfolixir-theme
                    wealth.period wealth.holdings.columns) do
        assert key in keys, "the scan did not see #{key}; the extraction is broken"
      end

      unregistered = Enum.reject(unread, &Map.has_key?(@unread_names, {&1.path, &1.what}))

      assert unregistered == [],
             "Values kept under a name the scan cannot read (NFR-9 B1); write the name as a " <>
               "literal or a `@*_key` attribute:\n" <>
               Enum.map_join(unregistered, "\n", &"#{&1.path}:#{&1.line || "?"}: #{&1.what}")

      for {entry, reason} <- @unread_names do
        assert String.length(reason) > 20, "#{inspect(entry)} needs a written reason"

        assert Enum.any?(unread, &({&1.path, &1.what} == entry)),
               "stale entry #{inspect(entry)}: remove it"
      end

      offenders =
        keys |> Enum.filter(&credential?/1) |> Enum.map(&{:key, &1}) |> reject_allowlisted()

      assert offenders == [],
             "Values kept under a credential's name (NFR-9 B1): #{inspect(offenders)}"
    end
  end

  describe "the matcher (self-test: a clean tree cannot pass vacuously)" do
    test "credential names match, innocent neighbours do not" do
      for name <- ~w(password_hash api_token broker_pin tan_list client_secret api_key
                     online_banking_login seed_phrase BrokerCredential totp_secret
                     api_keys access_keys private_keys signing_keys auth_codes passcode
                     pincode broker_creds APIToken OTPSecret session_cookie bearer jwt
                     encryption_key oauth_state client_certificate keystore refreshtoken
                     bank_passwords authorization session_id user_name) do
        assert credential?(name), "#{name} should read as a credential"
      end

      for name <- ~w(key online_id import_hash pinned_at tangent isin settlement_amount
                     classification_key TokenizerLabel credit credits PolicyJSON
                     SessionHTML sort_keys template_key trading_session user_agent author
                     secretary certain) do
        refute credential?(name), "#{name} should not read as a credential"
      end
    end

    test "a synthetic schema with credential fields is caught" do
      offenders = schema_names(__MODULE__.SyntheticVault)

      assert {:field, "vault_entries", "broker_pin"} in offenders
      assert {:virtual_field, "vault_entries", "api_token"} in offenders
      assert {:redacted_field, "vault_entries", "note"} in offenders
      refute Enum.any?(offenders, &match?({:field, _, "label"}, &1))
    end

    test "synthetic credential tables and columns are caught" do
      rows = [
        {"bank_logins", "id"},
        {"api_keys", "key_hash"},
        {"accounts", "online_banking_pin"},
        {"accounts", "name"}
      ]

      assert structure_names(rows) == [
               {:table, "bank_logins"},
               {:table, "api_keys"},
               {:column, "accounts", "online_banking_pin"}
             ]
    end

    # What `keys/2` reads out of a source, as `{names, what it cannot read}`.
    test "the settings store's keys are read, and one computed on the way is caught" do
      store = fn functions ->
        """
        defmodule Portfolixir.Settings do
          import Ecto.Query
          alias Portfolixir.Settings.Setting
          @view_key "default_view_id"
          @pin_name "broker_pin"

          def get(key) when is_binary(key),
            do: Repo.one(from(s in Setting, where: s.key == ^key, select: s.value))

          defp put(key, value) when is_binary(key),
            do: %Setting{} |> Setting.changeset(%{key: key, value: value}) |> Repo.insert!()

          defp put_journaled(actor, key, value) do
            changeset = Setting.changeset(%Setting{}, %{key: key, value: value})
            Multi.new() |> Multi.run(:lock, fn repo, _ -> lock_key(repo, key) end) |> run(actor)
          end

          defp lock_key(repo, key), do: repo.one(from(s in Setting, where: s.key == ^key))
          #{functions}
        end
        """
      end

      for {functions, names, unread} <- [
            {"def view, do: get(@view_key)", [], []},
            {~s|def set(v), do: put("bank_password", v)|, ["bank_password"], []},
            {~s|def set(v), do: "bank_password" \|> put(v)|, ["bank_password"], []},
            {~s|def set(a, v), do: put_journaled(a, "broker_pin", v)|, ["broker_pin"], []},
            {"def set(a, v), do: put_journaled(a, @pin_name, v)", ["broker_pin"], []},
            {~s|def lock(repo), do: lock_key(repo, "broker_pin")|, ["broker_pin"], []},
            {~s|def set(v), do: Repo.insert!(%Setting{key: "broker_pin", value: v})|,
             ["broker_pin"], []},
            {~s|def pin, do: Repo.one(from(s in Setting, where: s.key == "broker_pin"))|,
             ["broker_pin"], []},
            {~s|defp save(n, v), do: put(n, v)\n def a(v), do: save("broker_pin", v)|,
             ["broker_pin"], []},
            {"def set(name, value), do: put(name, value)", [], ["put"]},
            {"def set(a, name, v), do: put_journaled(a, name, v)", [], ["put_journaled"]},
            {~s|def set(a, n, v), do: put_journaled(a, "x_" <> n, v)|, [], ["put_journaled"]},
            {~s|defp save(n, v) do\n n = "x_" <> n\n put(n, v)\n end|, [], ["put"]},
            {"def set(rows), do: Enum.each(rows, fn {n, v} -> put(n, v) end)", [], ["put"]},
            {"def set(rows), do: Enum.map(rows, &put/2)", [], ["put"]},
            {"def all(names), do: Repo.all(from(s in Setting, where: s.key in ^names))", [],
             ["a query of the settings without its key"]},
            {"def set(attrs), do: Repo.insert!(Setting.changeset(%Setting{}, attrs))", [],
             ["Setting.changeset"]},
            {"def all, do: Repo.all(Setting)", [], ["the settings' schema"]},
            {~s|def all, do: Repo.query!("UPDATE settings SET value = $1", [1])|, [],
             ["the settings' table"]}
          ] do
        {keys, computed} = keys(store.(functions), "settings.ex")

        assert "default_view_id" in keys, functions
        assert Enum.filter(keys, &credential?/1) == names, functions
        assert Enum.map(computed, & &1.what) == unread, functions
      end
    end

    test "a key handed to the settings store from another module is read" do
      for {call, names, unread} <- [
            {~s|"bank_password" \|> Portfolixir.Settings.get()|, ["bank_password"], []},
            {~s|Prefs.get("bank_password")|, ["bank_password"], []},
            {"Prefs.get(name)", [], ["Settings.get"]},
            {~s|Repo.insert!(%Prefs.Setting{key: "bank_password"})|, ["bank_password"], []},
            {"Repo.insert!(struct(Prefs.Setting, attrs))", [], ["the settings' schema"]}
          ] do
        source = """
        defmodule Portfolixir.SyntheticCaller do
          alias Portfolixir.Settings, as: Prefs
          @cache_key :broker_api_token
          def load(name, attrs), do: {#{call}, name, attrs}
        end
        """

        {keys, computed} = keys(source, "synthetic.ex")

        assert Enum.sort(keys) == Enum.sort(["broker_api_token" | names]), call
        assert Enum.map(computed, & &1.what) == unread, call
      end
    end

    test "a name a session or a cookie is written under is read, however it is written" do
      for {code, names, unread} <- [
            {~s|put_session(conn, "api_token", value)|, ["api_token"], []},
            {~s|conn \|> Plug.Conn.put_session("api_token", value)|, ["api_token"], []},
            {"Conn.put_session(conn, :api_token, value)", ["api_token"], []},
            {"put_session(conn, @remembered, value)", ["ui_password"], []},
            {~s|Enum.reduce(value, conn, &put_session(&2, "api_token", &1))|, ["api_token"], []},
            {~s|put_resp_cookie(conn, "ui_password", value, sign: true)|, ["ui_password"], []},
            {~s|Cookies.put(conn, "ui_password", value)|, ["ui_password"], []},
            {"put_session(conn, name, value)", [], ["put_session"]},
            {"Cookies.put(conn, name, value)", [], ["PreferenceCookie.put"]},
            {~s|put_session(conn, "x" <> name, value)|, [], ["put_session"]},
            {"Enum.reduce(value, conn, &put_session/3)", [], ["put_session"]},
            {"apply(Plug.Conn, :put_session, [conn, name, value])", [], ["put_session"]},
            {~s|put_resp_header(conn, "set-cookie", value)|, [], ["set-cookie"]},
            {"%{conn \| resp_cookies: value}", [], ["resp_cookies"]},
            {~s|get_session(conn, "locale")|, [], []}
          ] do
        source = """
        defmodule PortfolixirWeb.SyntheticScope do
          import Plug.Conn, only: [put_session: 3, put_resp_cookie: 4]
          alias Plug.Conn
          alias PortfolixirWeb.PreferenceCookie, as: Cookies
          @remembered "ui_password"
          def remember(conn, name, value), do: #{code}
        end
        """

        {keys, computed} = keys(source, "synthetic.ex")

        assert keys == names, code
        assert Enum.map(computed, & &1.what) == unread, code
      end
    end

    test "a name a script keeps a value under in the browser is read" do
      for {script, names, unread} <- [
            {~s|localStorage.setItem("api_token", token);|, ["api_token"], []},
            {~s|window.sessionStorage.setItem('api_token', token);|, ["api_token"], []},
            {~s|var key = "api_token"; localStorage.setItem(key, token);|, ["api_token"], []},
            {~s|this.key = el.dataset.storageKey \|\| "api_token"; s.setItem(this.key, t);|,
             ["api_token"], []},
            {~s|function store(key, v) { s.setItem(key, v); } store("api_token", t);|,
             ["api_token"], []},
            {~s|<div data-storage-key="api_token">|, ["api_token"], []},
            {~s|<.table storage_key="api_token" />|, ["api_token"], []},
            {"<div data-storage-key={@name}>", [], ["data-storage-key={@name}"]},
            {"var key = el.dataset.storageKey; s.setItem(key, t);", [], []},
            {"var key = payload.name; s.setItem(key, t);", [], ["setItem(key"]},
            {"localStorage.setItem(prefix + name, t);", [], ["setItem(prefix + name"]},
            {"items.forEach(function (key) { s.setItem(key, t); });", [], ["setItem(key"]},
            {"items.forEach((key) => s.setItem(key, t));", [], ["setItem(key"]},
            {"var keep = localStorage.setItem.bind(localStorage);", [], ["setItem"]},
            {~s|localStorage["api_token"] = t;|, [], ["localStorage["]},
            {"localStorage.api_token = t;", [], ["localStorage.api_token"]},
            {~s|document.cookie = "api_token=" + t;|, [], ["document.cookie"]},
            {~s|localStorage.getItem("portfolixir-theme");|, [], []}
          ] do
        {keys, computed} = keys(script, "synthetic.js")

        assert keys == names, script
        assert Enum.map(computed, & &1.what) == unread, script
      end
    end
  end

  test "every allowlist entry carries a reason and still excuses a real name", %{keys: keys} do
    live =
      (Enum.flat_map(app_schemas(), &schema_names/1) ++
         structure_names(database_rows()) ++
         for(key <- keys, credential?(key), do: {:key, key}))
      |> MapSet.new()

    for {entry, reason} <- @allowlist do
      assert is_binary(reason) and String.length(reason) > 20,
             "allowlist entry #{inspect(entry)} needs a written reason"

      assert entry in live, "stale allowlist entry #{inspect(entry)}: remove it"
    end
  end

  # The reflection surface of an Ecto schema, spelled out by hand: a real
  # `use Ecto.Schema` with `redact: true` derives an Inspect implementation,
  # which the consolidated test build rejects with a warning.
  defmodule SyntheticVault do
    @moduledoc false
    def __schema__(:source), do: "vault_entries"
    def __schema__(:fields), do: [:id, :label, :broker_pin, :note]
    def __schema__(:virtual_fields), do: [:api_token]
    def __schema__(:redact_fields), do: [:note]
  end

  # --- sources -------------------------------------------------------------

  defp app_schemas do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    Enum.filter(modules, fn module ->
      Code.ensure_loaded?(module) and function_exported?(module, :__schema__, 1)
    end)
  end

  # Every stored or virtual name of one schema, plus every field Ecto is told
  # to redact — `redact: true` is Ecto's own marker for a secret, so any use of
  # it is reported whatever the field is called.
  defp schema_names(schema) do
    source = schema.__schema__(:source) || inspect(schema)
    redacted = schema.__schema__(:redact_fields)

    fields =
      for field <- schema.__schema__(:fields),
          credential?(Atom.to_string(field)),
          do: {:field, source, Atom.to_string(field)}

    virtual =
      for field <- schema.__schema__(:virtual_fields),
          credential?(Atom.to_string(field)),
          do: {:virtual_field, source, Atom.to_string(field)}

    redact = for field <- redacted, do: {:redacted_field, source, Atom.to_string(field)}

    Enum.uniq(fields ++ virtual ++ redact)
  end

  defp database_rows do
    %{rows: rows} =
      Repo.query!("""
      SELECT table_name, column_name
      FROM information_schema.columns
      WHERE table_schema = current_schema()
      ORDER BY table_name, column_name
      """)

    Enum.map(rows, fn [table, column] -> {table, column} end)
  end

  defp structure_names(rows) do
    tables =
      rows
      |> Enum.map(&elem(&1, 0))
      |> Enum.uniq()
      |> Enum.filter(&credential?/1)
      |> Enum.map(&{:table, &1})

    columns = for {table, column} <- rows, credential?(column), do: {:column, table, column}

    tables ++ columns
  end

  # --- the names a value is kept under ---------------------------------------

  # `{keys, unread}` over lib/ and the scripts the app serves.
  defp lib_keys do
    (Path.wildcard("lib/**/*.ex") ++ Path.wildcard("priv/static/**/*.js"))
    |> Enum.map(&keys(LibSource.read!(&1), &1))
    |> Enum.reduce({[], []}, fn {k, u}, {keys, unread} -> {keys ++ k, unread ++ u} end)
  end

  # `{keys, unread}` of one source: the names it keeps a value under, and as
  # `%{path, line, what}` each place that keeps one under a name not readable.
  defp keys(source, path) do
    found =
      if String.ends_with?(path, ".js"),
        do: script_keys(source),
        else: module_keys(source) ++ script_keys(source)

    keys = for {:key, key} <- found, uniq: true, do: key
    unread = for {:unread, what, line} <- found, do: %{path: path, line: line, what: what}

    {keys, unread}
  end

  defp module_keys(source) do
    tree = source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)
    attributes = LibSource.attributes(tree)

    named =
      for {:@, _, [{name, _, [value]}]} <- nodes(tree),
          is_atom(name) and String.ends_with?(Atom.to_string(name), "_key"),
          {:ok, key} <- [literal(value, %{})],
          do: {:key, key}

    # A component's own name for its storage, where its caller gives none.
    defaults =
      for {:attr, _, [:storage_key, _type, options]} <- nodes(tree),
          {:ok, key} <- [literal(options[:default], attributes)],
          do: {:key, key}

    named ++ defaults ++ kept_keys(tree, attributes) ++ setting_keys(tree, attributes)
  end

  # A name written as a string or an atom, or an attribute that holds one.
  defp literal(name, _attributes) when is_binary(name), do: {:ok, name}
  defp literal(nil, _attributes), do: :error
  defp literal(name, _attributes) when is_atom(name), do: {:ok, Atom.to_string(name)}

  defp literal({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: attributes |> Map.get(name) |> literal(%{})

  defp literal(_computed, _attributes), do: :error

  # The session's and the cookies' names.
  defp kept_keys(tree, attributes) do
    written =
      for {module, function, arguments, line} <- calls(tree),
          {what, position} <- [keeper(module, function)] do
        case is_list(arguments) and literal(Enum.at(arguments, position), attributes) do
          {:ok, key} -> {:key, key}
          _unread -> {:unread, what, line}
        end
      end

    by_hand =
      for node <- nodes(tree), node in @written_by_hand, do: {:unread, to_string(node), nil}

    written ++ by_hand
  end

  defp keeper(@preference_cookie, :put), do: {"PreferenceCookie.put", 1}
  defp keeper(_module, function) when is_map_key(@keepers, function), do: keeper(function)
  defp keeper(_module, _function), do: nil

  defp keeper(function), do: {Atom.to_string(function), @keepers[function]}

  # --- the settings store ----------------------------------------------------

  # The settings' keys: each is read where the store's schema is used, and a
  # function that takes the key from its caller hands the question on to its own
  # calls. Only a private function may; a public one could store any name.
  defp setting_keys(tree, attributes) do
    functions =
      for {kind, _, [head, body]} <- nodes(tree), kind in [:def, :defp] do
        {name, parameters} = signature(head)
        {kind, name, parameters, body}
      end

    used =
      for {_, _, _, body} = function <- functions, use <- schema_uses(body), do: {function, use}

    outside =
      for {module, function, arguments, line} <- calls(tree),
          module == @settings and function in [:get, :put, :delete] do
        key = if is_list(arguments), do: hd(arguments)

        case literal(key, attributes) do
          {:ok, key} -> {:key, key}
          :error -> {:unread, "Settings.#{function}", line}
        end
      end

    follow(used, functions, attributes, MapSet.new()) ++ outside
  end

  defp signature({:when, _, [head | _guards]}), do: signature(head)
  defp signature({name, _, parameters}) when is_list(parameters), do: {name, parameters}
  defp signature({name, _, _none}), do: {name, []}

  # Reads the key of each use; a key that is its function's own parameter is read
  # at that function's calls, once for each function and parameter.
  defp follow([], _functions, _attributes, _seen), do: []

  defp follow([{function, {key, what, line}} | rest], functions, attributes, seen) do
    {_kind, name, parameters, _body} = function

    case {literal(key, attributes), parameter(key, function)} do
      {{:ok, key}, _} ->
        [{:key, key} | follow(rest, functions, attributes, seen)]

      {:error, nil} ->
        [{:unread, what, line} | follow(rest, functions, attributes, seen)]

      {:error, position} ->
        taker = {name, length(parameters), position}

        if taker in seen,
          do: follow(rest, functions, attributes, seen),
          else:
            follow(rest ++ hand(taker, functions), functions, attributes, MapSet.put(seen, taker))
    end
  end

  # Every use of the parameter at `position` of `name`: its value at each call.
  defp hand({name, arity, position}, functions) do
    for {_, _, _, body} = function <- functions,
        {module, ^name, arguments, line} <- calls(body),
        module in [nil, @settings],
        arguments == :named or (is_list(arguments) and length(arguments) == arity) do
      key = if is_list(arguments), do: Enum.at(arguments, position)
      {function, {key, Atom.to_string(name), line}}
    end
  end

  # Which parameter of `function` the key is, when it is one nothing in the body
  # binds anew, and the function may take it from its caller.
  defp parameter({name, _, context}, {kind, function, parameters, body}) when is_atom(context) do
    private? = kind == :defp or {function, length(parameters)} == @public_reader

    if private? and not rebound?(body, name),
      do: Enum.find_index(parameters, &match?({^name, _, _}, &1))
  end

  defp parameter(_key, _function), do: nil

  defp rebound?(body, name) do
    LibSource.found?(body, fn
      {bind, _, [left, _right]} when bind in [:=, :<-, :->] ->
        LibSource.found?(left, &match?({^name, _, context} when is_atom(context), &1))

      _node ->
        false
    end)
  end

  # `{key, what, line}` for every use of the settings' schema or table in a body:
  # a changeset's `key:`, a struct's, or the key a query compares.
  defp schema_uses(body) do
    {_body, uses} =
      Macro.prewalk(body, [], fn
        {{:., _, [{:__aliases__, _, @setting}, :changeset]}, meta, arguments}, uses ->
          key = arguments |> List.last() |> field()
          {arguments, [{key, "Setting.changeset", meta[:line]} | uses]}

        {:%, meta, [{:__aliases__, _, @setting}, {:%{}, _, fields}]}, uses ->
          if Keyword.has_key?(fields, :key),
            do: {fields, [{fields[:key], "%Setting{}", meta[:line]} | uses]},
            else: {fields, uses}

        {:from, meta, [{:in, _, [_row, source]} | clauses]}, uses
        when source == "settings" or (is_tuple(source) and elem(source, 2) == @setting) ->
          what = "a query of the settings without its key"

          case compared(clauses) do
            [] -> {clauses, [{nil, what, meta[:line]} | uses]}
            keys -> {clauses, for(key <- keys, do: {key, what, meta[:line]}) ++ uses}
          end

        {:__aliases__, meta, @setting} = node, uses ->
          {node, [{nil, "the settings' schema", meta[:line]} | uses]}

        text, uses when is_binary(text) ->
          if text =~ ~r/\b(?:into|update)\s+"?settings\b/i,
            do: {text, [{nil, "the settings' table", nil} | uses]},
            else: {text, uses}

        node, uses ->
          {node, uses}
      end)

    Enum.reverse(uses)
  end

  defp field({:%{}, _, fields}), do: field(fields)
  defp field(fields) when is_list(fields), do: if(Keyword.keyword?(fields), do: fields[:key])
  defp field(_computed), do: nil

  # What a query's clauses compare a row's key with.
  defp compared(clauses) do
    for {:==, _, [{{:., _, [_row, :key]}, _, _}, value]} <- nodes(clauses) do
      case value do
        {:^, _, [pinned]} -> pinned
        value -> value
      end
    end
  end

  # --- the browser's storage -------------------------------------------------

  # Writes to the browser past `setItem`, each under a name it does not show.
  @other_browser_stores ~r/\b(?:local|session)Storage\s*\[|\b(?:local|session)Storage\.(?!getItem\b|setItem\b|removeItem\b)[\w$]+|["']setItem["']|\bdocument\s*\.\s*cookie\b|\bcookieStore\b|\bindexedDB\b|\bcaches\s*\.\s*open\b/

  # The names a script, in a file of its own or inside a template, keeps a value
  # under: `setItem`'s first argument, followed to what the variable holds, and
  # the `data-storage-key` a hook reads its name from.
  defp script_keys(source) do
    calls =
      for [{at, length} | rest] <-
            Regex.scan(~r/\bsetItem\b(?!["'])(?:\s*\(\s*([^,)]*)|(\s*:\s*function\b))?/, source,
              return: :index
            ),
          # A store a page keeps for itself defines `setItem`; it writes nothing.
          not match?([_, {start, _}] when start >= 0, rest) do
        name =
          case rest do
            [{start, size} | _] -> source |> binary_part(start, size) |> String.trim()
            [] -> nil
          end

        {held(name, source, at), source |> binary_part(at, length) |> String.trim(), at}
      end

    declared =
      for [{at, length} | rest] <-
            Regex.scan(~r/\b(?:data-storage-key|storage_key)=(?:"([^"]*)"|\{([^}]*)\})/, source,
              return: :index
            ) do
        {start, size} = List.last(rest)
        name = binary_part(source, start, size)

        names =
          case rest do
            [_literal] -> [name]
            # A component hands its own on: its caller's, or its default.
            [_none, _expression] when name == "@storage_key" -> []
            [_none, _expression] -> [:unread]
          end

        {names, binary_part(source, at, length), at}
      end

    others =
      for [{at, length}] <- Regex.scan(@other_browser_stores, source, return: :index),
          do: {[:unread], binary_part(source, at, length), at}

    for {names, what, at} <- calls ++ declared ++ others, name <- names do
      if name == :unread,
        do: {:unread, what, source |> binary_part(0, at) |> String.split("\n") |> length()},
        else: {:key, name}
    end
  end

  # The names a script's expression may stand for at `at`.
  defp held(nil, _source, _at), do: [:unread]

  defp held(expression, source, at) do
    cond do
      name = quoted(expression) -> [name]
      expression =~ ~r/\A[\w$.]+\z/ -> assigned(expression, source, binary_part(source, 0, at))
      true -> [:unread]
    end
  end

  # What a variable is assigned from its last declaration on; a function's
  # parameter is what the calls of the function hand in.
  defp assigned(variable, source, before) do
    name = Regex.escape(variable)

    declared =
      ~r/\b(?:var|let|const)\s+#{name}\b|\bfunction\s*([\w$]*)\s*\(([^)]*)\)|\(([^()]*)\)\s*=>|(?<![\w$.])#{name}\s*=>/
      |> Regex.scan(before, return: :index)
      |> Enum.map(fn [{at, length} | groups] ->
        groups = for {start, size} <- groups, start >= 0, do: binary_part(before, start, size)
        {at, binary_part(before, at, length), groups}
      end)
      |> Enum.filter(fn {_at, text, groups} ->
        position(groups, variable) != nil or not (text =~ "function" or text =~ ~r/\)\s*=>/)
      end)
      |> List.last()

    case declared do
      {_at, "function" <> _, [function, _parameters] = groups} when function != "" ->
        handed_in(function, position(groups, variable), source)

      {at, "var" <> _, _} ->
        values(name, before, at)

      {at, text, _} ->
        if text =~ ~r/\A(?:let|const)\b/, do: values(name, before, at), else: [:unread]

      nil ->
        values(name, before, 0)
    end
  end

  defp position([], _variable), do: nil

  defp position(groups, variable) do
    groups
    |> List.last()
    |> String.split(",")
    |> Enum.find_index(&(String.trim(&1) == variable))
  end

  defp handed_in(function, position, source) do
    ~r/(?<!function )\b#{Regex.escape(function)}\s*\(([^()]*)/
    |> Regex.scan(source, capture: :all_but_first)
    |> Enum.map(fn [arguments] ->
      arguments |> String.split(",") |> Enum.at(position, "") |> quoted() || :unread
    end)
    |> case do
      [] -> [:unread]
      names -> names
    end
  end

  defp values(name, before, from) do
    ~r/(?<![\w$.])#{name}\s*=(?![=>])\s*([^;\n]+)/
    |> Regex.scan(binary_part(before, from, byte_size(before) - from), capture: :all_but_first)
    |> Enum.flat_map(fn [value] -> String.split(value, ~r/\|\||\?\?/) end)
    |> Enum.map(&String.trim/1)
    |> case do
      [] ->
        [:unread]

      values ->
        # The element's `data-storage-key` is read where a template writes it.
        for value <- values,
            not (value =~ ~r/\A[\w$.]+\.dataset\.storageKey\z/),
            do: quoted(value) || :unread
    end
  end

  defp quoted(expression) do
    case Regex.run(~r/\A(["'`])([^"'`$]*)\1\z/, expression) do
      [_, _quote, name] -> name
      nil -> nil
    end
  end

  # --- syntax ----------------------------------------------------------------

  # `{module, function, arguments, line}` for every call in a tree, the module nil
  # for a local one. A function captured by its arity has `:named` for its
  # arguments, and so has any atom that stands as a value (`apply/3`'s function)
  # `:atom`.
  defp calls(tree, line \\ nil)

  defp calls({kind, _, [_head, body]}, line) when kind in [:def, :defp], do: calls(body, line)
  defp calls({:import, _, _}, _line), do: []
  defp calls({:@, _, [{kind, _, _}]}, _line) when kind in [:spec, :type, :typep], do: []

  defp calls({:&, meta, [{:/, _, [{function, _, context}, arity]}]}, _line)
       when is_integer(arity) and is_atom(function) and is_atom(context),
       do: [{nil, function, :named, meta[:line]}]

  defp calls({:&, meta, [{:/, _, [{{:., _, [module, function]}, _, []}, arity]}]}, _line)
       when is_integer(arity),
       do: [{segments(module), function, :named, meta[:line]}]

  defp calls({{:., _, [module, function]}, meta, arguments}, line)
       when is_atom(function) and is_list(arguments) do
    line = meta[:line] || line
    call = {segments(module), function, arguments, line}
    [call | calls(module, line) ++ calls(arguments, line)]
  end

  defp calls({_variable, _, context}, _line) when is_atom(context), do: []

  defp calls({function, meta, arguments}, line) when is_atom(function) do
    line = meta[:line] || line
    [{nil, function, arguments, line} | calls(arguments, line)]
  end

  defp calls({form, _, arguments}, line), do: calls(form, line) ++ calls(arguments, line)
  defp calls({key, value}, line) when is_atom(key), do: calls(value, line)
  defp calls({left, right}, line), do: calls(left, line) ++ calls(right, line)
  defp calls(list, line) when is_list(list), do: Enum.flat_map(list, &calls(&1, line))
  defp calls(name, line) when is_atom(name), do: [{nil, name, :atom, line}]
  defp calls(_leaf, _line), do: []

  defp segments({:__aliases__, _, segments}), do: segments
  defp segments(_computed), do: :computed

  defp nodes(tree) do
    {_tree, nodes} = Macro.prewalk(tree, [], fn node, nodes -> {node, [node | nodes]} end)
    Enum.reverse(nodes)
  end

  defp reject_allowlisted(names), do: Enum.reject(names, &Map.has_key?(@allowlist, &1))
end
