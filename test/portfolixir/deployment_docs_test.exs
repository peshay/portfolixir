defmodule Portfolixir.DeploymentDocsTest do
  # What the home deployment guide promises an operator, in English and in
  # German, the records that say the same, and what every page holds to about
  # the operator's token and the database's runtime role.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  @guide "docs/home-deployment.md"
  @guide_de "docs/de/home-deployment.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"

  # User story:
  # As a self-hoster without PostgreSQL knowledge,
  # I want the guide to carry a backup and a restore I can copy, private to me,
  # with a check that nothing is missing afterwards,
  # so that a failed restore never runs unseen, and no other user of the machine
  # reads my data or my token.
  test "a backup is private, a restore is all or nothing and is checked" do
    DocsHandbook.states!([
      # The backup, the restore and what to compare afterwards (#354).
      {@guide,
       says: [
         "pg_dump -U portfolixir -d portfolixir_prod --format=custom",
         "docker compose stop app mcp",
         "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error",
         "/portfolios/1/valuation",
         "/portfolios/1/holdings",
         "`.env`",
         "total value, the number of holdings, and one position",
         "target plans",
         "audit journal"
       ]},
      {@guide_de,
       says: [
         "pg_dump -U portfolixir -d portfolixir_prod --format=custom",
         "docker compose stop app mcp",
         "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error",
         "/portfolios/1/valuation",
         "/portfolios/1/holdings",
         "`.env`",
         "Gesamtwert, die Anzahl der Bestände und eine bekannte Position",
         "SOLL-Pläne",
         "Audit-Journal"
       ]},
      # The restore is one transaction, and the triggers are counted.
      {@guide,
       under: "### Restore",
       says: [
         "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error --single-transaction",
         "Only if step 3 ended without an error",
         # Rows loaded into tables that stand meet the journal's guard (ADR-0017).
         "session_replication_role = replica"
       ]},
      {@guide,
       under: "### Check the restore",
       says: ["SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"]},
      {@guide_de,
       under: "### Wiederherstellen",
       says: [
         "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error --single-transaction",
         "Nur wenn Schritt 3 ohne Fehler endete",
         "session_replication_role = replica"
       ]},
      {@guide_de,
       under: "### Wiederherstellung prüfen",
       says: ["SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"]},
      # Secrets and backups are private, and the token is on no command line.
      {@guide,
       says: [
         "install -m 600 .env.example .env",
         "umask 077",
         "> ~/portfolixir-backups/portfolixir-$(date +%F).dump",
         "< ~/portfolixir-backups/portfolixir-2026-09-23.dump",
         "curl -s -H @-",
         "encrypt it first"
       ]},
      {@guide_de,
       says: [
         "install -m 600 .env.example .env",
         "umask 077",
         "> ~/portfolixir-backups/portfolixir-$(date +%F).dump",
         "< ~/portfolixir-backups/portfolixir-2026-09-23.dump",
         "curl -s -H @-",
         "vorher verschlüsseln"
       ]},
      {"README.md", says: ["install -m 600 .env.example .env"]}
    ])

    ignored = ".gitignore" |> File.read!() |> String.split("\n")
    assert ["*.dump", "portfolixir-logos-*.tar"] -- ignored == []
  end

  # User story:
  # As the operator keeping the instance's token,
  # I want no page to give a command my token as an argument,
  # so that no other user of the machine reads it in the process list.
  #
  # Acceptance criteria:
  # - No page and no document at the root puts a token, or a header that
  #   carries one, among a command's arguments; the check finds one however it
  #   is written, and leaves a token handed on by a pipe, a file or a
  #   here-string.
  test "no page gives a command a token as an argument" do
    for path <- documents() do
      assert {path, []} == {path, path |> File.read!() |> tokens_as_arguments()}
    end
  end

  test "a token given to a command as an argument is found, however it is written" do
    for command <- [
          ~S[curl -s -H "Authorization: Bearer $TOKEN" "$API/portfolios"],
          ~S[curl -s -H "Authorization: Bearer ${TOKEN}" "$API/portfolios"],
          ~S[curl -H 'Authorization: Bearer <token>' http://127.0.0.1:4000/api/v1/portfolios],
          ~S[curl --header="authorization: bearer $PORTFOLIXIR_API_TOKEN" "$API/portfolios"],
          "curl -s \\\n  -H \"Authorization: Bearer $KEY\" \\\n  \"$API/portfolios\"",
          ~S[curl --oauth2-bearer "$KEY" "$API/portfolios"],
          ~S[curl "$API/portfolios?token=$TOKEN"],
          ~S[wget --header "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[PAGE=$(curl -sH"Authorization: Bearer $KEY" "$API/portfolios")],
          ~S[get -H "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[get "$API/portfolios?token=$TOKEN"],
          ~S[AUTH="Authorization: Bearer $KEY"; curl -s -H "$AUTH" "$API/portfolios"],
          ~S[AUTH='Authorization: Bearer <token>'],
          ~S[curl -H "Accept: a; q=1" -H "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[curl -s "$API/health" && curl -s -H "Authorization: Bearer $KEY" "$API/a" | jq .],
          ~S[echo "$(curl -s -H "Authorization: Bearer $KEY" "$API/a")" | jq .],
          ~S[jq . <(curl -s -H "Authorization: Bearer $KEY" "$API/portfolios")],
          ~S[docker compose run -e PORTFOLIXIR_API_TOKEN=$TOKEN app],
          ~S(healthcheck: [ "CMD", "curl", "-H", "Authorization: Bearer $KEY", "$API/a" ])
        ] do
      assert [_] = tokens_as_arguments("Text.\n\n```bash\n#{command}\n```\n"), command
    end

    for command <- [
          ~S[printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -s -H @- "$API$1"],
          ~S[curl -s -H @- "$API$1" <<< "Authorization: Bearer $TOKEN"],
          ~S[curl -s -H @<(printf 'Authorization: Bearer %s\n' "$TOKEN") "$API$1"],
          ~S[curl -s -H @token-header.txt -H "Accept: application/json" "$API$1"],
          ~S[TOKEN=$(grep '^PORTFOLIXIR_API_TOKEN=' .env); curl -s "$API/health"],
          ~S[TOKEN="$PORTFOLIXIR_API_TOKEN"],
          ~S([ -n "$TOKEN" ] || exit 1),
          ~S[printf 'Authorization: Bearer %s\n' "$TOKEN" > token-header.txt],
          ~S[- PORTFOLIXIR_API_TOKEN=${PORTFOLIXIR_API_TOKEN:?set it in .env}],
          "      PORTFOLIXIR_API_TOKEN: ${PORTFOLIXIR_API_TOKEN:?set it in .env}",
          ~S(  "Authorization": "Bearer <PORTFOLIXIR_MCP_TOKEN from .env>"),
          "Authorization: Bearer <PORTFOLIXIR_API_TOKEN>"
        ] do
      assert tokens_as_arguments("Text.\n\n```bash\n#{command}\n```\n") == [], command
    end

    inline = "Example: `curl -H \"Authorization: Bearer $KEY\" $API/portfolios`."
    assert [^inline] = tokens_as_arguments(inline)
    assert tokens_as_arguments("Send `Authorization: Bearer <PORTFOLIXIR_MCP_TOKEN>`.") == []
  end

  # Every page of the documentation and every document at the root.
  defp documents, do: Path.wildcard("docs/**/*.md") ++ Path.wildcard("*.md")

  # What keeps a token off a command line: `printf` and `echo` run in the shell
  # and hand it on by a pipe or a file, a here-string is a command's input, and a
  # test for an empty one, an assignment and a setting start no command.
  @kept_off [
    ~r/\b(?:printf|echo)\b(?:(?!\$\()[^|>;&`])*(?=[|>])/,
    ~r/<\(\s*(?:printf|echo)\b[^()]*\)/,
    ~r/<<<\s*(?:"[^"]*"|'[^']*'|\S+)/,
    ~r/\[\s+-[nz]\s[^\]]*\]/,
    ~r/^\s*(?:export\s+|-\s+)?\w+=(["']?)\$(?:\w+|\{[^}]*\})\1\s*$/,
    ~r/^\s*(["']?)(?:authorization|\w*TOKENS?)\1:\s.*/i
  ]

  # A token's variable, a header made of a variable, and the header as an option
  # or kept for one.
  @token_text ~r/\$\{?\w*TOKEN|(?:authorization|bearer)\b.*\$|(?:-\w*H|--header|=)[=\s]*["']?authorization|--oauth2-bearer/i

  # The lines of a page that put a token among a command's arguments, where every
  # local user reads it in the process list.
  defp tokens_as_arguments(page) do
    for line <- page |> String.replace(~r/\\\n\s*/, " ") |> String.split("\n"),
        Enum.reduce(@kept_off, line, &String.replace(&2, &1, "")) =~ @token_text,
        do: line
  end

  # User story:
  # As an operator who opens the instance to more than one browser,
  # I want the guide, SECURITY.md and the login's decision record to say the same
  # about sessions, the proxy, the lock on wrong tokens and what an upgrade
  # changes,
  # so that I rely on no protection that is not there and am not locked out.
  test "the records agree on the login, the proxy, the tokens and the reach" do
    DocsHandbook.states!([
      # What a logout and a lifetime of 0 end, and what ends every session.
      {"SECURITY.md",
       says: [
         "a logout clears the login in that browser only",
         "a copy of the session cookie taken earlier stays valid",
         "`PORTFOLIXIR_SESSION_DAYS=0` turns the server-side expiry off",
         "changing `PORTFOLIXIR_UI_PASSWORD`",
         "rotating `SECRET_KEY_BASE` ends every session everywhere"
       ],
       gone: ["a logout ends that session"]},
      {@guide,
       says: [
         "A logout clears the login in that browser only",
         "a copy of the session cookie taken earlier stays valid",
         "`0` turns the server-side expiry off",
         "change `PORTFOLIXIR_UI_PASSWORD` or rotate `SECRET_KEY_BASE`"
       ],
       gone: ["`0` ends the login when the browser closes."]},
      {@guide_de,
       says: [
         "Eine Abmeldung beendet die Anmeldung nur in diesem Browser",
         "eine vorher genommene Kopie des Sitzungs-Cookies bleibt gültig",
         "`0` schaltet den serverseitigen Ablauf ab",
         "ändere `PORTFOLIXIR_UI_PASSWORD` oder rotiere `SECRET_KEY_BASE`"
       ],
       gone: ["`0` beendet die Anmeldung mit dem Schließen des Browsers."]},
      {".env.example",
       says: ["0 turns the server-side expiry off"],
       gone: ["0 means the login ends when the browser closes"]},
      # Only a page load renews the login (#1264).
      {@guide,
       says: [
         "The window slides: every page load renews it",
         "a page used only through its controls, never reloaded, does not renew it",
         "reload the page to renew the login"
       ],
       gone: ["using the instance renews it"]},
      {@guide_de,
       says: [
         "Das Fenster wandert: jeder Seitenaufruf verlängert es",
         "eine Seite, die nur über ihre Bedienelemente genutzt und nie neu geladen wird",
         "lade die Seite neu, um die Anmeldung zu verlängern"
       ],
       gone: ["die Nutzung der Instanz verlängert es"]},
      # The proxy sets the forwarding headers itself.
      {@guide,
       says: [
         "appends the connecting address to `X-Forwarded-For` or overwrites it",
         "never passes a value the client sent through",
         "proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;",
         "proxy_set_header X-Forwarded-Proto $scheme;",
         "option forwardfor",
         "http-request set-header X-Forwarded-Proto https if { ssl_fc }",
         "PORTFOLIXIR_TRUSTED_PROXIES=172.18.0.1"
       ],
       gone: ["`X-Forwarded-For` unchanged", "172.16.0.0/12"]},
      {@guide_de,
       says: [
         "hängt die verbindende Adresse an `X-Forwarded-For` an oder überschreibt den Header",
         "reicht nie einen Wert durch, den der Client geschickt hat",
         "proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;",
         "proxy_set_header X-Forwarded-Proto $scheme;",
         "option forwardfor",
         "http-request set-header X-Forwarded-Proto https if { ssl_fc }",
         "PORTFOLIXIR_TRUSTED_PROXIES=172.18.0.1"
       ],
       gone: ["`X-Forwarded-For` unverändert", "172.16.0.0/12"]},
      {"SECURITY.md",
       says: [
         "appends the connecting address to `X-Forwarded-For` or overwrites it",
         "never passes a value the client sent through"
       ],
       gone: ["`X-Forwarded-For` unchanged"]},
      # Every client on the host has one address.
      {@guide,
       says: [
         "every client on the host arrives from that same address",
         "attach the proxy to the stack's network and name its container address",
         "a process on the host that sends wrong tokens locks that address",
         "`docker compose restart mcp`"
       ]},
      {@guide_de,
       says: [
         "jeder Client auf dem Host kommt von derselben Adresse",
         "hänge den Proxy an das Netzwerk des Stacks und nenne seine Container-Adresse",
         "ein Prozess auf dem Host, der falsche Tokens schickt, sperrt diese Adresse",
         "`docker compose restart mcp`"
       ]},
      {"SECURITY.md",
       says: [
         "every client on the host reaches the published ports from that one address",
         "the MCP companion counts failed tokens per connecting address"
       ]},
      # The token is compared before the lock (#974).
      {@guide,
       says: [
         "the lock answers only wrong tokens: your agent's correct token passes while it lasts",
         "a stale client that still sends an old token after a rotation"
       ]},
      {@guide_de,
       says: [
         "trifft die Sperre nur falsche Tokens: Das richtige Token deines Agenten kommt durch, solange sie gilt",
         "ein veralteter Client, der nach einem Tausch noch ein altes Token schickt"
       ]},
      {@api,
       says: [
         "The token is compared first: a correct token passes while its address is locked (#974)"
       ]},
      {@api_de,
       says: [
         "Das Token wird zuerst verglichen: Ein richtiges Token kommt durch, solange seine Adresse gesperrt ist (#974)"
       ]},
      {"docs/integration/connect-an-agent.md",
       says: ["the lock answers only wrong tokens: a correct token passes while it lasts (#974)"]},
      {"docs/de/integration/connect-an-agent.md",
       says: [
         "die Sperre trifft nur falsche Tokens: Ein richtiges Token kommt durch, solange sie gilt (#974)"
       ]},
      {"SECURITY.md",
       says: [
         "a bearer token is compared before its source's lock is consulted",
         "the lock labels wrong tokens and slows nothing",
         "a locked guesser who guesses right is let in",
         "the UI password, which a person chooses, meets the lock first",
         "the lock answers only wrong tokens, so the operator's agent, whose token is correct, keeps working"
       ]},
      {"docs/decisions/0045-optional-built-in-authentication.md",
       says: [
         "Note (2026-10-08, Sprint 20, #974): the bearer tokens compare first",
         "A locked guesser who guesses right is let in",
         "The UI password stays lock-first"
       ]},
      # Where the length floor holds (#974).
      {"docs/decisions/0045-optional-built-in-authentication.md",
       says: [
         "The floor holds where a token is checked at boot",
         "the API compares first only while every configured token meets the floor"
       ],
       gone: ["every token meets at boot"]},
      {"SECURITY.md",
       says: [
         "the floor holds for every token a release boots with and for the companion's",
         "while any configured token is shorter, the API consults the lock first, as before"
       ],
       gone: ["every token meets at boot"]},
      {@guide,
       says: [
         "a server run from source that reads `PORTFOLIXIR_API_TOKEN` alone holds it to no length floor",
         "a locked address is refused before its token is compared, the correct one too"
       ],
       gone: ["every token meets at boot"]},
      {@guide_de,
       says: [
         "ein aus dem Quellcode gestarteter Server, der nur `PORTFOLIXIR_API_TOKEN` liest, hält es an keine Mindestlänge",
         "wird eine gesperrte Adresse abgewiesen, bevor ihr Token verglichen wird, auch das richtige"
       ],
       gone: ["every token meets at boot"]},
      {@api,
       says: [
         "while every token it is configured with meets the 32-byte floor",
         "with a shorter token it consults the lock first"
       ],
       gone: ["every token meets at boot"]},
      {@api_de,
       says: [
         "solange jedes konfigurierte Token die Mindestlänge von 32 Bytes erreicht",
         "mit einem kürzeren Token prüft sie zuerst die Sperre"
       ],
       gone: ["every token meets at boot"]},
      # Randomness, not length, protects a token (#1202).
      {"SECURITY.md",
       says: ["a random token from `openssl rand -base64 48`", "checks length only"],
       gone: ["which the 32-byte floor makes infeasible"]},
      {".env.example", says: ["Both tokens: a random token from `openssl rand -base64 48` each"]},
      {@guide, says: ["a random token from `openssl rand -base64 48`"]},
      {"docs/llms.txt", says: ["a random token from `openssl rand -base64 48`"]},
      {@guide_de, says: ["ein zufälliges Token aus `openssl rand -base64 48`"]},
      {"docs/decisions/0045-optional-built-in-authentication.md",
       says: ["Correction (2026-10-28"]},
      # The port mapping keeps the instance on the host, and the engine it needs.
      {@guide,
       says: [
         "Docker Engine 28.3.3 or newer",
         "CVE-2025-54388",
         "the port mapping, not the application, keeps it on the host's loopback",
         "Set `PORTFOLIXIR_UI_PASSWORD` for a Compose install"
       ],
       gone: ["the instance binds loopback and refuses"]},
      {@guide_de,
       says: [
         "Docker Engine 28.3.3 oder neuer",
         "CVE-2025-54388",
         "die Port-Zuordnung, nicht die Anwendung, hält sie auf dem Loopback des Hosts",
         "Setze für eine Compose-Installation `PORTFOLIXIR_UI_PASSWORD`"
       ],
       gone: ["die Instanz bindet Loopback und weist"]},
      {"docs/decisions/0045-optional-built-in-authentication.md",
       says: [
         "Amendment, 2026-09-24 (E25 S2, #887): the loopback-only reach, qualified.",
         "Docker Engine 28.3.3"
       ]},
      # What an upgrade changes, and how the login comes back.
      {@guide,
       under: "## Upgrade",
       says: [
         "Upgrading from 0.15.x or earlier",
         "every browser logs in once after the upgrade",
         "PORTFOLIXIR_TRUSTED_PROXIES",
         "SECRET_KEY_BASE",
         "PHX_FORCE_SSL=true",
         "`Secure`",
         "PORTFOLIXIR_MCP_TOKEN"
       ]},
      {@guide,
       says: [
         "Restarting the application clears the counts, the ceiling's included",
         "check it again whenever the stack's network is recreated"
       ]},
      {@guide_de,
       under: "## Upgrade",
       says: [
         "Beim Upgrade von 0.15.x oder älter",
         "jeder Browser meldet sich nach dem Upgrade einmal neu an",
         "PORTFOLIXIR_TRUSTED_PROXIES",
         "SECRET_KEY_BASE",
         "PHX_FORCE_SSL=true",
         "`Secure`",
         "PORTFOLIXIR_MCP_TOKEN"
       ]},
      {@guide_de,
       says: [
         "Ein Neustart der Anwendung löscht die Zählungen, die der Obergrenze eingeschlossen",
         "prüfe sie erneut, wann immer das Netzwerk des Stacks neu angelegt wird"
       ]},
      {"SECURITY.md", says: ["restarting the application clears it"]},
      # Which NAT64 prefix a download may use (#888).
      {@guide,
       says: ["well-known NAT64 prefix `64:ff9b::/96`", "`64:ff9b:1::/48` is a special-purpose"]},
      {@guide_de,
       says: ["bekannte NAT64-Präfix `64:ff9b::/96`", "`64:ff9b:1::/48` ist wie die privaten"]},
      {"SECURITY.md", says: ["local-use IPv4/IPv6 translation prefix (`64:ff9b:1::/48`)"]}
    ])
  end

  # User story:
  # As an operator sizing the machine,
  # I want the guide to say what fails when a load or a background walk outgrows
  # the memory cap, and at what size of ledger that happens,
  # so that I recognise the failure note and the skipped walk in the log.
  test "the guide says what the memory cap ends and what reaches it" do
    DocsHandbook.states!([
      # A page's load.
      {@guide,
       says: [
         "a request that grows past it fails alone, logged, instead of exhausting the machine's memory",
         "A page's load, a quote sync and a logo lookup each run apart from the page, so one that grows past it fails alone, logged, and the page answers with its failure note"
       ],
       gone: ["takes the page down with it"]},
      {@guide_de,
       says: [
         "Eine Anfrage, die darüber wächst, scheitert allein und wird protokolliert, statt den Speicher der Maschine zu erschöpfen",
         "Der Ladevorgang einer Seite, eine Kurssynchronisation und eine Logo-Suche laufen jeweils getrennt von der Seite: Wächst einer davon darüber, scheitert er allein, es wird protokolliert, und die Seite antwortet mit ihrem Fehlerhinweis"
       ],
       gone: ["reißt er die Seite mit"]},
      # The walks in the background, and the size of ledger that reaches the cap.
      {@guide,
       says: [
         "The background walks run under the same cap, each in a process of its own: the performance warm-up at boot and after each local midnight, and the refresh after a write",
         "A walk grown past it is killed and logged, its scope is skipped, and the next read computes it",
         "roughly 300 bytes per held security and day, and on the default cap a walk was measured to reach it at roughly 600,000 held security-days",
         "`max_heap_bytes` under `Portfolixir.HeapCap`"
       ],
       gone: [~r/No ordinary read or write comes near it|day, so a walk reaches the cap/]},
      {@guide_de,
       says: [
         "Die Hintergrundberechnungen laufen unter derselben Grenze, jede in einem eigenen Prozess: das Vorwärmen der Performance beim Start und nach jeder lokalen Mitternacht und die Aktualisierung nach einer Schreiboperation",
         "Eine Berechnung, die darüber wächst, wird beendet und protokolliert, ihr Bereich wird übersprungen",
         "rund 300 Bytes je gehaltenem Wertpapier und Tag, und gemessen erreicht eine Berechnung die Standardgrenze bei rund 600.000 gehaltenen Wertpapier-Tagen",
         "`max_heap_bytes` unter `Portfolixir.HeapCap`"
       ],
       gone: [
         ~r/Kein gewöhnliches Lesen oder Schreiben kommt in ihre Nähe|erreicht die Grenze daher/u
       ]}
    ])
  end

  # User story:
  # As an operator who wants the database to refuse what the application may not
  # do,
  # I want the guide to give me an owner role and a runtime role without TRUNCATE,
  # for a new install and for one that already runs,
  # so that the append-only and journal triggers bind the credential the
  # application holds, and the move loses no record.
  test "the guide sets up the database roles, and moves an existing instance onto them" do
    DocsHandbook.states!([
      # A new install.
      {@guide,
       says: [
         "CREATE ROLE portfolixir_owner LOGIN",
         "CREATE ROLE portfolixir_app LOGIN",
         "ALTER DATABASE portfolixir_prod OWNER TO portfolixir_owner;",
         "GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO portfolixir_app;",
         "GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;",
         "DATABASE_URL: postgres://portfolixir_app:",
         "DATABASE_URL: postgres://portfolixir_owner:",
         "docker compose run --rm --build migrate",
         "--role=portfolixir_owner",
         "not a superuser",
         "holds no `TRUNCATE`",
         "This is for a new install, before its first start"
       ]},
      {@guide_de,
       says: [
         "CREATE ROLE portfolixir_owner LOGIN",
         "CREATE ROLE portfolixir_app LOGIN",
         "ALTER DATABASE portfolixir_prod OWNER TO portfolixir_owner;",
         "GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO portfolixir_app;",
         "GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;",
         "DATABASE_URL: postgres://portfolixir_app:",
         "DATABASE_URL: postgres://portfolixir_owner:",
         "docker compose run --rm --build migrate",
         "--role=portfolixir_owner",
         "kein Superuser",
         "hat kein `TRUNCATE`",
         "Das gilt für eine neue Installation, vor ihrem ersten Start"
       ]},
      {"SECURITY.md", says: ["connects as the database's bootstrap superuser"]},
      # An existing instance (#898).
      {@guide,
       under: "### Moving an existing instance onto the roles",
       says: [
         "2. While the instance still runs, note the three figures \"Check the restore\" below compares",
         "Then stop the application and the companion, back up the database, which keeps running, and note its trigger count"
       ],
       gone: ["and note its trigger count and the three figures"]},
      {@guide_de,
       under: "### Eine bestehende Instanz auf die Rollen umstellen",
       says: [
         "2. Solange die Instanz noch läuft, die drei Zahlen notieren, die „Wiederherstellung prüfen“ unten vergleicht",
         "Dann die Anwendung und den Begleiter anhalten, die Datenbank, die weiterläuft, sichern und ihre Trigger-Zahl notieren"
       ],
       gone: ["und ihre Trigger-Zahl und die drei Zahlen notieren"]},
      {@guide,
       says: [
         "only the runtime role writes while the application runs",
         "An upgrade stops the application and the companion",
         "`as_of`"
       ],
       gone: ["is not described here"]},
      {@guide_de,
       says: [
         "schreibt nur die Laufzeitrolle, solange die Anwendung läuft",
         "Ein Upgrade hält die Anwendung und den Begleiter an",
         "`as_of`"
       ],
       gone: ["wird hier nicht beschrieben"]},
      {"SECURITY.md", says: ["and moves an existing instance onto them"]}
    ])

    # The move reads its backup before it drops anything, and notes the
    # figures while the application still answers.
    steps = [
      "docker compose stop app mcp",
      "pg_dump -U portfolixir -d portfolixir_prod --format=custom",
      ~s(echo "backup reads"),
      "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal",
      "CREATE ROLE portfolixir_owner LOGIN",
      "CREATE ROLE portfolixir_app LOGIN",
      "dropdb -U portfolixir portfolixir_prod",
      "createdb -U portfolixir -O portfolixir_owner portfolixir_prod",
      "GRANT CONNECT ON DATABASE portfolixir_prod TO portfolixir_app;",
      "ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public",
      "pg_restore -U portfolixir -d portfolixir_prod --no-owner --role=portfolixir_owner --exit-on-error --single-transaction",
      "docker compose run --rm --build migrate",
      "docker compose up --build -d"
    ]

    for {page, heading, noted} <- [
          {@guide, "### Moving an existing instance onto the roles", "note the three figures"},
          {@guide_de, "### Eine bestehende Instanz auf die Rollen umstellen",
           "die drei Zahlen notieren"}
        ] do
      section = DocsHandbook.section!(page, heading)
      steps = [noted | steps]

      assert Enum.reject(steps, &(section =~ &1)) == [], "#{page} lacks these steps"

      assert Enum.sort_by(steps, &(section |> String.split(&1) |> hd() |> byte_size())) == steps,
             "#{page}: the steps are out of order"
    end
  end

  # User story (E25 S2, F13; #898):
  # As an operator who runs the application as the runtime role,
  # I want every statement the documentation gives me to leave that role able
  # to read and write rows and nothing more,
  # so that the append-only and journal triggers bind the application's
  # credential too: a role with TRUNCATE, ownership or another role's
  # membership goes around them.
  #
  # Acceptance criteria:
  # - On every page, a statement that names the runtime role creates it with a
  #   login and a password, revokes from it, or grants it CONNECT, USAGE,
  #   SELECT, INSERT, UPDATE or DELETE, one by one and not to hand on. PUBLIC,
  #   of which every role is a member, is granted nothing.
  # - The deployment guide's three procedures give it the same statements in
  #   English and German.
  test "the documentation gives the runtime role rows to read and write, and nothing more" do
    statements = fn path -> path |> File.read!() |> runtime_role_statements() end

    for path <- documents(), statement <- statements.(path) do
      assert rows_only?(statement), "#{path}: #{statement}"
    end

    guide = statements.("docs/home-deployment.md")
    assert Enum.count(guide, &(&1 =~ "GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES")) == 2
    assert Enum.count(guide, &(&1 =~ "GRANT CONNECT ON DATABASE")) == 3
    assert guide == statements.("docs/de/home-deployment.md")
  end

  test "a statement that gives the runtime role more is found, wherever a page writes it" do
    for {sql, rows_only} <- [
          {"GRANT ALL ON ALL TABLES IN SCHEMA public TO portfolixir_app;", false},
          {"grant all privileges on tables to portfolixir_app;", false},
          {"GRANT SELECT, TRUNCATE ON transactions TO portfolixir_app;", false},
          {"ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner\n  GRANT SELECT,\n  TRIGGER ON TABLES TO portfolixir_app;",
           false},
          {"GRANT SELECT ON transactions TO portfolixir_app WITH GRANT OPTION;", false},
          {"GRANT portfolixir_owner TO portfolixir_app;", false},
          {"GRANT TRUNCATE ON transactions TO reader, portfolixir_app;", false},
          {"GRANT INSERT ON transactions TO PUBLIC;", false},
          {"CREATE ROLE portfolixir_app LOGIN SUPERUSER PASSWORD 'x';", false},
          {"ALTER ROLE portfolixir_app BYPASSRLS;", false},
          {"ALTER TABLE transactions OWNER TO portfolixir_app;", false},
          {~s(psql -c "GRANT ALL ON transactions TO portfolixir_app"), false},
          {"CREATE ROLE portfolixir_app LOGIN PASSWORD '$APP_PW';", true},
          {"GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;", true},
          {"REVOKE TRUNCATE ON transactions FROM portfolixir_app;", true}
        ] do
      page = "Text.\n\n```bash\npsql <<SQL\nSELECT 1;\n#{sql}\nSQL\n```\n"
      assert [statement] = runtime_role_statements(page), sql
      assert rows_only?(statement) == rows_only, sql
    end

    for page <- [
          "Run `GRANT TRUNCATE ON transactions TO portfolixir_app;` as the owner.",
          "Run `grant truncate on transactions\nto portfolixir_app` as the owner.",
          "Then GRANT TRUNCATE ON transactions TO portfolixir_app as the owner.",
          "As the owner:\n\n    GRANT TRUNCATE ON transactions TO portfolixir_app;\n",
          "~~~sql\nGRANT TRUNCATE ON transactions TO portfolixir_app;\n~~~",
          "```sql\nBEGIN; GRANT TRUNCATE ON transactions TO portfolixir_app; COMMIT;\n```",
          "<code>GRANT TRUNCATE ON transactions TO portfolixir_app;</code>"
        ] do
      assert [statement] = runtime_role_statements(page), page
      refute rows_only?(statement), page
    end

    prose = "The owner creates `portfolixir_app`,\ngrants it rows; `portfolixir_app` signs in."
    assert runtime_role_statements(prose) == []
    assert [inline] = runtime_role_statements("`GRANT USAGE ON SCHEMA x TO portfolixir_app`")
    assert rows_only?(inline)
  end

  # The SQL statements of a page that name the runtime role, or PUBLIC as who gets
  # something, each on one line: a statement begins a line, a code or a quote in
  # any case, and anywhere else in capitals, and ends at its semicolon or its code.
  defp runtime_role_statements(page) do
    ~r/(?:(?:^\s*|[;`"'>]\s*)\K(?i:grant|revoke|create|alter|reassign)|\b(?:GRANT|REVOKE|CREATE|ALTER|REASSIGN))\b[^;`]*/m
    |> Regex.scan(page)
    |> List.flatten()
    |> Enum.filter(&(&1 =~ ~r/\bportfolixir_app\b|\bTO PUBLIC\b/i))
    |> Enum.map(&(&1 |> String.replace(~r/\s+/, " ") |> String.trim()))
  end

  @row_privileges ~w(CONNECT USAGE SELECT INSERT UPDATE DELETE)

  defp rows_only?(statement) do
    granted =
      Regex.run(
        ~r/\A(?:ALTER DEFAULT PRIVILEGES (?:(?!GRANT).)*)?GRANT ([A-Z, ]+) ON (?:(?! TO ).)+ TO portfolixir_app\z/i,
        statement,
        capture: :all_but_first
      )

    cond do
      granted ->
        hd(granted)
        |> String.upcase()
        |> String.split(~r/, */)
        |> Enum.all?(&(&1 in @row_privileges))

      statement =~ ~r/\ACREATE ROLE portfolixir_app LOGIN PASSWORD '[^']*'\z/i ->
        true

      true ->
        statement =~ ~r/\AREVOKE .* FROM portfolixir_app\z/i
    end
  end
end
