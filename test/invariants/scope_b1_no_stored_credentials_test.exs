defmodule Portfolixir.Invariants.ScopeB1NoStoredCredentialsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.CredentialName, only: [credential?: 1]

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases
  alias Portfolixir.SourceValues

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
  # - No settings key names one, written through the store's schema or by the
  #   table's name, and every key is a literal or an attribute the scan can read:
  #   a helper's key is followed to its callers, and a public function that
  #   writes under a key it is handed is refused (a computed key could store any
  #   name).
  # - Nor does any other `@*_key` constant of lib/, any name a session or a
  #   cookie is written under, or any name a script keeps a value under in the
  #   browser's storage. A write whose name the scan cannot read is registered
  #   with its reason and the line its name comes from; where a script holds one,
  #   every quoted name of its file is read as one it may keep.
  # - The UI password and the API tokens are environment configuration, never
  #   stored; `ui_auth_test.exs` reads what a login leaves in the browser. The
  #   allowlisted session key binds a login to the UI password by a keyed HMAC
  #   of it (E25 S1, #886): not the password, and nothing a cookie reader can
  #   test guesses against.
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
        "cannot be tested against without the server's secret, and opens no bank or broker",
    {:key, "csrf-token"} =>
      "the page's meta tag that carries Phoenix's CSRF token to the live socket; the scripts " <>
        "read it and keep nothing under it, and it opens no bank or broker"
  }

  # `{path, write} => {lines, reason}`: the values a file keeps under a name the
  # scan cannot read, with the line each write has its name from.
  @unread_names %{
    {"lib/portfolixir_web/preference_cookie.ex", "put_resp_cookie"} =>
      {["def put(%Plug.Conn{} = conn, base, value)"],
       "the one writer of the preference cookies: the name is its caller's, with the " <>
         "`__Host-` prefix over HTTPS, and is read at every call of PreferenceCookie.put/3"},
    {"lib/portfolixir_web/layout_view.ex", "setItem(key"} =>
      {[
         ~s(var key = this.el.dataset.storageKey || "securities.columns";),
         ~s(var key = this.el.dataset.storageKey || "wealth.period";),
         "function store(key, value) {"
       ],
       "a table's columns, a page's period, the theme and its accent: the name is the " <>
         "element's `data-storage-key`, read where a template writes it, or quoted beside " <>
         "the write"},
    {"lib/portfolixir_web/layout_view.ex", "setItem(this.key"} =>
      {[~s(this.key = this.el.dataset.storageKey || "securities.detailSplitHeight";)],
       "the height of a split pane, under the element's `data-storage-key` or the name " <>
         "quoted beside the write"}
  }

  # The functions that keep a value under a name, and which argument the name is.
  @keepers %{put_session: 1, put_resp_cookie: 1}
  @preference_cookie [:PortfolixirWeb, :PreferenceCookie]

  # Ways to write a cookie or a session past those functions.
  @written_by_hand ["set-cookie", :resp_cookies, :plug_session]

  @settings [:Portfolixir, :Settings]
  @setting [:Portfolixir, :Settings, :Setting]

  # What takes a table by its name, in a repository, a transaction or a query.
  @table_calls ~w(insert_all update_all delete_all all one one! exists? aggregate stream from
                  join where select order_by put_source)a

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

      misfits = misfits(unread, @unread_names, &LibSource.read!/1)

      assert misfits == [],
             "Values kept under a name the scan cannot read (NFR-9 B1); write the name as a " <>
               "literal or a `@*_key` attribute:\n" <> Enum.join(misfits, "\n")

      for {entry, {_lines, reason}} <- @unread_names,
          do: assert(String.length(reason) > 20, "#{inspect(entry)} needs a written reason")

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
          @table "settings"

          def get(key) when is_binary(key),
            do: Repo.one(from(s in Setting, where: s.key == ^key, select: s.value))

          defp put(key, value) when is_binary(key),
            do: %Setting{} |> Setting.changeset(%{key: key, value: value}) |> Repo.insert!()

          defp put_journaled(actor, key, value) do
            changeset = Setting.changeset(%Setting{}, %{key: key, value: value})
            Multi.new() |> Multi.run(:lock, fn repo, _ -> lock_key(repo, key) end) |> run(actor)
          end

          defp lock_key(repo, key), do: repo.one(from(s in Setting, where: s.key == ^key))
          def theme(actor), do: {put("theme", "dark"), put_journaled(actor, "theme", "dark")}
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
            {~s|def set(v, pin?), do: put(if(pin?, do: "broker_pin", else: "theme"), v)|,
             ["broker_pin"], []},
            {"def set(name, value), do: put(name, value)", [], ["the key name"]},
            {"def set(a, name, v), do: put_journaled(a, name, v)", [], ["the key name"]},
            {~s|def set(a, n, v), do: put_journaled(a, "x_" <> n, v)|, [],
             [~s|the key "x_" <> n|]},
            {~s|defp save(n, v) do\n n = "x_" <> n\n put(n, v)\n end|, [],
             [~s|the key "x_" <> n|]},
            {"def set(rows), do: Enum.each(rows, fn {n, v} -> put(n, v) end)", [], ["the key n"]},
            {"def set(rows), do: Enum.map(rows, &put/2)", [], ["the key key"]},
            {"def all(names), do: Repo.all(from(s in Setting, where: s.key in ^names))", [],
             ["a query of the settings without its key"]},
            {"def set(attrs), do: Repo.insert!(Setting.changeset(%Setting{}, attrs))", [],
             ["Setting.changeset"]},
            {"def all, do: Repo.all(Setting)", [], ["the settings' schema"]},
            {~s|def all, do: Repo.query!("UPDATE settings SET value = $1", [1])|, [],
             ["the settings' table"]},
            {~s|def all, do: Repo.query!(~s[INSERT INTO public."settings" VALUES ($1)], [1])|, [],
             ["the settings' table"]},
            {~s|def set(v), do: Repo.insert_all("settings", [%{key: "broker_pin", value: v}])|,
             ["broker_pin"], []},
            {"def set(v), do: Repo.insert_all(@table, [[key: @pin_name, value: v]])",
             ["broker_pin"], []},
            {~s|def set(m, v), do: Multi.insert_all(m, :pin, "settings", [%{key: "broker_pin"}])|,
             ["broker_pin"], []},
            {~s|def set(v) do\n "settings"\n \|> where([s], s.key == "broker_pin")\n | <>
               "\|> Repo.update_all(set: [value: v])\n end", ["broker_pin"], []},
            {~s|def pin, do: Repo.one(from(s in "settings", where: s.key == "broker_pin"))|,
             ["broker_pin"], []},
            {"def all, do: Repo.all(from(s in @table, select: s.value))", [],
             ["a query of the settings without its key"]},
            {"defp save(name, row), do: Repo.insert_all(name, [row])\n" <>
               ~s|def set(v), do: save("settings", %{key: @pin_name, value: v})|, [],
             ["the settings' table"]},
            {~s|def set(rows), do: Repo.insert_all("settings", rows)|, [],
             ["the settings' table"]},
            {~s|def set(n), do: Repo.insert_all("settings", [%{key: n}])|, [], ["the key n"]},
            {~s|def all(q), do: join(q, :left, [r], s in "settings", on: true)|, [],
             ["the settings' table"]},
            {~s|def kept(item), do: Map.put(item, "settings", item["settings"])|, [], []}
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
            {~s|var key = "api_token"; localStorage.setItem(key, token);|, ["api_token"],
             ["setItem(key"]},
            {~s|this.key = el.dataset.storageKey \|\| "api_token"; s.setItem(this.key, t);|,
             ["api_token"], ["setItem(this.key"]},
            {~s|function store(key, v) { s.setItem(key, v); } store("api_token", t);|,
             ["api_token"], ["setItem(key"]},
            {~s|<div data-storage-key="api_token">|, ["api_token"], []},
            {~s|<.table storage_key="api_token" />|, ["api_token"], []},
            {"<div data-storage-key={@name}>", [], ["data-storage-key={@name}"]},
            {"localStorage.setItem(prefix + name, t);", [], ["setItem(prefix + name"]},
            {"items.forEach((key) => s.setItem(key, t));", [], ["setItem(key"]},
            {"var own = { setItem: function (k, v) { kept[k] = v; } };", [], []},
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

    test "a write under an unread name is registered once each, with the line it is named by" do
      write = fn line -> %{path: "a.js", line: line, what: "setItem(key"} end
      registry = %{{"a.js", "setItem(key"} => {[~s(var key = "theme";)], "a reason"}}
      source = ~s(var key = "theme"; localStorage.setItem(key, value\);)

      for {unread, read, misfits} <- [
            {[write.(1)], source, []},
            {[write.(1), write.(7)], source, ["a.js:1,7: setItem(key"]},
            {[write.(1)], "var key = payload.name;",
             [~s(a.js: setItem(key: no more named by var key = "theme";)]},
            {[], source, ["a.js: setItem(key: registered and gone"]},
            {[write.(1), %{write.(2) | what: "setItem(name"}], source, ["a.js:2: setItem(name"]}
          ] do
        assert misfits(unread, registry, fn "a.js" -> read end) == misfits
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

  # The unread writes that no entry of `registry` stands for, and the entries that
  # stand for none: an entry holds one line of the file for each of its writes.
  defp misfits(unread, registry, read) do
    found = Enum.group_by(unread, &{&1.path, &1.what}, & &1.line)

    Enum.flat_map(Enum.uniq(Map.keys(found) ++ Map.keys(registry)), fn {path, what} = entry ->
      {named_by, _reason} = Map.get(registry, entry, {[], nil})
      lines = Map.get(found, entry, [])

      cond do
        lines == [] ->
          ["#{path}: #{what}: registered and gone"]

        length(lines) != length(named_by) ->
          ["#{path}:#{Enum.join(lines, ",")}: #{what}"]

        true ->
          for text <- named_by,
              not (read.(path) =~ text),
              do: "#{path}: #{what}: no more named by #{text}"
      end
    end)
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
      for {:@, _, [{name, _, [value]}]} <- LibSource.nodes(tree),
          is_atom(name) and String.ends_with?(Atom.to_string(name), "_key"),
          {:ok, key} <- [literal(value, %{})],
          do: {:key, key}

    # A component's own name for its storage, where its caller gives none.
    defaults =
      for {:attr, _, [:storage_key, _type, options]} <- LibSource.nodes(tree),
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
      for node <- LibSource.nodes(tree),
          node in @written_by_hand,
          do: {:unread, to_string(node), nil}

    written ++ by_hand
  end

  defp keeper(@preference_cookie, :put), do: {"PreferenceCookie.put", 1}
  defp keeper(_module, function) when is_map_key(@keepers, function), do: keeper(function)
  defp keeper(_module, _function), do: nil

  defp keeper(function), do: {Atom.to_string(function), @keepers[function]}

  # --- the settings store ----------------------------------------------------

  # The settings' keys: each is read where the store's schema or its table is
  # used, followed to what it can come to in its module.
  defp setting_keys(tree, attributes) do
    named? = LibSource.found?(tree, &(&1 == "settings"))

    inside =
      for {_, _, body} = function <- LibSource.defs(tree),
          table? = &(named? and settings?(&1, function, tree)),
          {key, what, line} <- schema_uses(body, table?),
          found <- if(key, do: followed(key, line, function, tree), else: [{:unread, what, line}]),
          do: found

    outside =
      for {module, function, arguments, line} <- calls(tree),
          module == @settings and function in [:get, :put, :delete] do
        key = if is_list(arguments), do: hd(arguments)

        case literal(key, attributes) do
          {:ok, key} -> {:key, key}
          :error -> {:unread, "Settings.#{function}", line}
        end
      end

    Enum.uniq(inside) ++ outside
  end

  defp followed(key, line, function, tree) do
    for {value, taker} <- SourceValues.of(key, function, tree), not reader_key?(value, taker) do
      case literal(value, %{}) do
        {:ok, key} -> {:key, key}
        :error -> {:unread, "the key #{Macro.to_string(value)}", line_of(value) || line}
      end
    end
  end

  defp settings?({:__aliases__, _, _}, _function, _tree), do: false

  defp settings?(source, function, tree),
    do: Enum.any?(SourceValues.of(source, function, tree), &match?({"settings", _}, &1))

  # The one public function of the settings store that takes a key: `get/1`, which
  # reads.
  defp reader_key?({name, _, context}, {:get, head, _body}) when is_atom(context),
    do: match?([{^name, _, _}], parameters(head))

  defp reader_key?(_value, _function), do: false

  defp parameters({:when, _, [head | _guards]}), do: parameters(head)
  defp parameters({_name, _, parameters}), do: parameters

  defp line_of({_, meta, _}), do: meta[:line]
  defp line_of(_value), do: nil

  # `{key, what, line}` for every use of the settings' schema or table in a body:
  # a changeset's `key:`, a struct's or a row's, or the key a query compares; nil
  # for one that shows none. `table?` says whether an expression is the table's
  # name.
  defp schema_uses(body, table?) do
    {_body, uses} =
      Macro.prewalk(body, [], fn
        {{:., _, [{:__aliases__, _, @setting}, :changeset]}, meta, arguments}, uses ->
          key = arguments |> List.last() |> field()
          {arguments, [{key, "Setting.changeset", meta[:line]} | uses]}

        {:%, meta, [{:__aliases__, _, @setting}, {:%{}, _, fields}]}, uses ->
          if Keyword.has_key?(fields, :key),
            do: {fields, [{fields[:key], "%Setting{}", meta[:line]} | uses]},
            else: {fields, uses}

        {:from, meta, [{:in, _, [_row, source]} | clauses]} = node, uses ->
          if match?({:__aliases__, _, @setting}, source) or table?.(source) do
            what = "a query of the settings without its key"
            {clauses, used(compared(clauses), what, meta[:line]) ++ uses}
          else
            {node, uses}
          end

        {:in, meta, [_row, source]} = node, uses ->
          if table?.(source),
            do: {node, [{nil, "the settings' table", meta[:line]} | uses]},
            else: {node, uses}

        {:__aliases__, meta, @setting} = node, uses ->
          {node, [{nil, "the settings' schema", meta[:line]} | uses]}

        text, uses when is_binary(text) ->
          if text =~ ~r/\b(?:into|update(?:\s+only)?|copy)\s+(?:"?\w+"?\.)?"?settings\b/i,
            do: {text, [{nil, "the settings' table", nil} | uses]},
            else: {text, uses}

        {function, meta, arguments} = node, uses when is_list(arguments) ->
          if called(function) in @table_calls and Enum.any?(arguments, table?) do
            keys = for({:key, key} <- LibSource.nodes(arguments), do: key) ++ compared(arguments)
            {node, used(keys, "the settings' table", meta[:line]) ++ uses}
          else
            {node, uses}
          end

        node, uses ->
          {node, uses}
      end)

    Enum.reverse(uses)
  end

  defp used([], what, line), do: [{nil, what, line}]
  defp used(keys, what, line), do: for(key <- keys, do: {key, what, line})

  defp called({:., _, [_module, function]}), do: function
  defp called(function), do: function

  defp field({:%{}, _, fields}), do: field(fields)
  defp field(fields) when is_list(fields), do: if(Keyword.keyword?(fields), do: fields[:key])
  defp field(_computed), do: nil

  # What a query's clauses compare a row's key with.
  defp compared(clauses) do
    for {:==, _, [{{:., _, [_row, :key]}, _, _}, value]} <- LibSource.nodes(clauses) do
      case value do
        {:^, _, [pinned]} -> pinned
        value -> value
      end
    end
  end

  # --- the browser's storage -------------------------------------------------

  # Writes to the browser past `setItem`, each under a name it does not show.
  @other_browser_stores ~r/\b(?:local|session)Storage\s*\[|\b(?:local|session)Storage\.(?!getItem\b|setItem\b|removeItem\b)[\w$]+|["']setItem["']|\bdocument\s*\.\s*cookie\b|\bcookieStore\b|\bindexedDB\b|\bcaches\s*\.\s*open\b/

  # A write to the browser's storage up to the name it is given. A store a page
  # keeps for itself defines `setItem` and writes nothing.
  @browser_write ~r/\bsetItem\b(?!["']|\s*:\s*function\b)(?:\s*\(\s*[^,)]*)?/

  # The names a script, in a file of its own or inside a template, keeps a value
  # under: `setItem`'s first argument, and the `data-storage-key` a hook reads its
  # name from. Beside a write whose name is not quoted there, each quoted name of
  # the source is one it may keep.
  defp script_keys(source) do
    written =
      for [{at, length}] <- Regex.scan(@browser_write, source, return: :index) do
        write = source |> binary_part(at, length) |> String.trim()

        case Regex.run(~r/\(\s*(["'`])([^"'`$]*)\1\z/, write) do
          [_, _quote, name] -> {:key, name}
          nil -> {:unread, write, line_at(source, at)}
        end
      end

    quoted =
      for [_, _quote, name] <- Regex.scan(~r/(["'`])([\w.:-]+)\1/, source),
          Enum.any?(written, &match?({:unread, _, _}, &1)),
          do: {:key, name}

    others =
      for [{at, length}] <- Regex.scan(@other_browser_stores, source, return: :index),
          do: {:unread, binary_part(source, at, length), line_at(source, at)}

    written ++ quoted ++ declared_keys(source) ++ others
  end

  # The storage keys a template declares; a component hands its own on, which its
  # caller or its default names.
  defp declared_keys(source) do
    for [{at, length} | groups] <-
          Regex.scan(~r/\b(?:data-storage-key|storage_key)=(?:"([^"]*)"|\{([^}]*)\})/, source,
            return: :index
          ),
        {start, size} = List.last(groups),
        name = binary_part(source, start, size),
        name != "@storage_key" do
      if length(groups) == 1,
        do: {:key, name},
        else: {:unread, binary_part(source, at, length), line_at(source, at)}
    end
  end

  defp line_at(source, at),
    do: source |> binary_part(0, at) |> String.split("\n") |> length()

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

  defp reject_allowlisted(names), do: Enum.reject(names, &Map.has_key?(@allowlist, &1))
end
