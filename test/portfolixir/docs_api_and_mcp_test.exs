defmodule Portfolixir.DocsApiAndMcpTest do
  # What the API and MCP reference, and the pages that lead to it, state in
  # English and German. The behaviour itself is pinned by the routes' tests
  # and by the companion's own (mcp-server/test/).
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios.Performance.Movers

  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @agent "docs/integration/connect-an-agent.md"
  @agent_de "docs/de/integration/connect-an-agent.md"
  @deployment "docs/home-deployment.md"
  @deployment_de "docs/de/home-deployment.md"
  @llms "docs/llms.txt"
  @security "SECURITY.md"

  @movers_controller "lib/portfolixir_web/controllers/api/v1/movers_controller.ex"
  @reconcile_controller "lib/portfolixir_web/controllers/api/v1/holdings_reconcile_controller.ex"

  # What the companion publishes; its own test holds the file to the running
  # companion (mcp-server/test/transport.test.ts).
  @surface "mcp-server/test/fixtures/stdio-surface.json"

  # What the reference calls the figure of each pair of scope twins.
  @twin_figures %{
    "valuation" => {"valuation", "Bewertung"},
    "performance" => {"performance", "Performance"},
    "benchmark" => {"the benchmark comparison", "Benchmark-Vergleich"},
    "contribution" => {"the contribution analysis", "Beitragsanalyse"},
    "bands" => {"the value bands", "Wertbänder"}
  }

  # Each page is read once, and folded to one line, for every table below.
  setup_all do
    pages = [@api, @api_de, @agent, @agent_de, @deployment, @deployment_de, @llms, @security]
    %{pages: Map.new(pages, &{&1, DocsHandbook.text!(&1)})}
  end

  # User story (Sprint 29 H9, #1450; Sprint 30 T2; FR-58, FR-59, ADR-0059
  # §11, ADR-0060 §8 and §11, ADR-0061 §9; the coverage rule):
  # As the agent that reads the API reference, or the operator who reads it
  # in German,
  # I want a feature's routes described with their parameters, their payload
  # and every refusal, and their tools with their profiles,
  # so that I read a ranking or an analog band for what it is, data and never
  # advice or a forecast, without reading code.
  #
  # Acceptance criteria:
  # - The section stands between its own heading and the next one, in both
  #   languages, and carries every route, parameter, payload key, reason,
  #   refusal and tool; identifiers are not translated.
  # - Tops and flops: a contribution of exactly 0 stands in neither half
  #   (board 04 ②); the answer is data, never advice; the windows, the window
  #   and the limit of a call that names none and the largest limit are the
  #   code's.
  # - Halving cycles: the band is not a forecast, never a single date or
  #   price and never fitted, and scoring it on past cycles is level (d).
  test "the API references describe each feature's routes, payloads and refusals",
       %{pages: pages} do
    default_window =
      LibSource.attributes(LibSource.parse!(File.read!(@movers_controller))).default_window

    sections = [
      %{
        name: "tops and flops",
        en: {"### Tops and flops per calendar window (ADR-0061)", "### The position dossier"},
        de: {"### Tops und Flops je Kalenderfenster (ADR-0061)", "### Das Positionsdossier"},
        code:
          Movers.windows() ++
            ~w(
              limit include_unanswered price_return contribution
              highest lowest answered unanswered unanswered_entries computation_basis
              held_at_end no_close_at_start no_close_at_end no_fx_rate one_close_only
              no_valuation zero_contribution 401 404 422 portfolixir.views.movers id
            ),
        both: [
          "GET /api/v1/views/:view_id/movers",
          "GET /api/v1/movers",
          "metrics_carry_no_verdict_test.exs",
          "ADR-0061"
        ],
        en_only: [
          "`read`, `book` and `full`",
          "data, never advice",
          "- `window` — `#{default_window}` (the default",
          "default #{Movers.default_limit()}, capped at #{Movers.max_limit()}",
          "`limit` (1 to #{Movers.max_limit()})"
        ],
        de_only: [
          "`read`, `book` und `full`",
          "Daten, nie ein Rat",
          "- `window` — `#{default_window}` (der Standard",
          "Standard #{Movers.default_limit()}, auf #{Movers.max_limit()} begrenzt",
          "`limit` (1 bis #{Movers.max_limit()})"
        ]
      },
      %{
        name: "halving cycles and the chain source",
        en:
          {"### Halving cycles and the chain source (FR-58, ADR-0059, ADR-0060)",
           "### Bonds: master data"},
        de:
          {"### Halving-Zyklen und die Kettenquelle (FR-58, ADR-0059, ADR-0060)",
           "### Anleihen: Stammdaten"},
        # The chains entry, the cycles read, the refusals, the tools.
        code: ~w(
          PORTFOLIXIR_BITCOIN_ESPLORA_URL
          halving_interval target_spacing_seconds has_source bound_securities health
          source_host last_tried_at last_ok_at last_error stale next_halving_inputs
          tip_height tip_at tip_2016_at period_blocks mean_block_seconds interval_seconds
          available_at run unbound failed url_not_allowed wrong_chain tip_behind
          chain_source halvings next_halving cycles complete partial no_closes low_so_far
          final anchor anchor_reason no_top_yet before_first_close no_decline max_drawdown
          max_gap_days intervals halving_to_top top_to_low low_to_top top_to_top low_to_low
          low_to_next_halving observations provisional projection analog_band not_a_forecast
          next_low next_top band inputs_until agree agree_reason one_price_relation
          parts_disjoint parts relation n_time n_price time_rule price_rule log_step_v1
          high_so_far provisional_anchor
          min_max price_reason no_log_step price_from own_price factors_used
          too_few_observations zero_width low_not_final no_parts state open running reached
          missed window_ended state_reason input_after_window cones apex computation_basis
          halving_to_halving_v1 max_drawdown_v1 anchor_threshold cycles_complete
          cycles_partial cycle_open include=aligned aligned base points index
          no_halving_close no_halving_chain too_few_halvings
          401 404 errors.merged_into 422 as_of no_source 429 errors.retry_after Retry-After
          portfolixir.securities.dossier portfolixir.chains.list portfolixir.chains.refresh
          portfolixir.securities.cycles portfolixir.securities.update
        ),
        both: [
          "GET /api/v1/chains",
          "POST /api/v1/chains/:chain/refresh",
          "GET /api/v1/securities/:security_id/cycles",
          "PATCH /api/v1/securities/:id",
          "is unknown: the cycles read takes no as_of"
        ],
        en_only: [
          "an analog band",
          "not a forecast",
          "never a single date or price",
          "never fitted",
          "Scoring the band rule on past cycles is level (d)",
          "a past cycle's band",
          "records an ADR-0055 prediction",
          "data, never instructions",
          "in the `book` and `full` profiles",
          "in every profile"
        ],
        de_only: [
          "ein Analogband",
          "keine Prognose",
          "nie ein einzelnes Datum oder ein einzelner Kurs",
          "nie angepasst",
          "Die Bandregel an vergangenen Zyklen zu bewerten, ist Stufe (d)",
          "das Band eines vergangenen Zyklus",
          "hält eine Prognose nach ADR-0055 fest",
          "Daten, nie Anweisungen",
          "in den Profilen `book` und `full`",
          "in jedem Profil"
        ]
      }
    ]

    missing =
      for section <- sections,
          {page, bounds, own} <- [
            {@api, section.en, section.en_only},
            {@api_de, section.de, section.de_only}
          ],
          body = section!(pages[page], bounds),
          part <- Enum.map(section.code, &"`#{&1}`") ++ section.both ++ own,
          not String.contains?(body, part),
          do: "#{page}, #{section.name}: #{part}"

    assert missing == []
  end

  # User story (E25 S7, #892; #956, #965, #983, #992, #993, #1137; the
  # security review 2026-11; Sprint 25 N1):
  # As the operator who connects an agent, or the agent that reads the MCP
  # reference,
  # I want it to say what the companion publishes, refuses and binds, what
  # each switch narrows, and how a refusal or a timeout reads,
  # so that I configure the companion and read its answers without reading
  # its code.
  #
  # Acceptance criteria:
  # - Each topic is stated in English and in German, on the page the reader
  #   configures from; an identifier or a quoted error is the companion's own.
  # - A switch says that it narrows the companion, not the API token, whose
  #   full authority SECURITY.md states as a known limit.
  # - A change reaches the agent by a delta read alone (FR-38, #666): push
  #   delivery is stated as gated until a decision opens it.
  test "the MCP pages state each topic, in English and German", %{pages: pages} do
    max_rows = LibSource.attributes(LibSource.parse!(File.read!(@reconcile_controller))).max_rows

    topics = [
      {"what a host receives from tools/list (E25 S7, F21)",
       %{
         @api => [
           "The schema a host receives from `tools/list` is each tool's own definition",
           "a refused argument answers a tool error naming the tool and the field",
           "a delete's `204`, is a result without structured content"
         ],
         @api_de => [
           "Das Schema, das ein Host über `tools/list` erhält, ist die Definition des Tools selbst",
           "Ein abgelehntes Argument ergibt einen Tool-Fehler, der Tool und Feld nennt",
           "das `204` eines Löschens, ist ein Ergebnis ohne strukturierten Inhalt"
         ]
       }},
      {"an argument a tool does not take is refused by name (N-08, D-4)",
       %{
         @api => [
           "**An argument a tool does not take is refused, never dropped.**",
           "Every object of a tool's input is closed: the input itself and each object inside it",
           "`Invalid arguments for tool portfolixir.buckets.delete: Unrecognized key: \"dry_run\"`",
           "`Unrecognized key: \"fee\" at transaction`",
           "Nothing has run after such a refusal",
           "`dry_run` is taken only by the deletes whose schema publishes it",
           "The create and update bodies (`security`, `portfolio`, `cash_account`, `securities_account`, `transaction`, `classification`, `category`, `bucket`, `view`) are closed like every other object",
           "Three objects are free maps, whose keys are data, and take any key",
           "`asset_class_caps` on `portfolixir.portfolios.risk`"
         ],
         @api_de => [
           "**Ein Argument, das ein Tool nicht nimmt, wird abgelehnt, nie verworfen.**",
           "Jedes Objekt der Eingabe eines Tools ist geschlossen: die Eingabe selbst und jedes Objekt darin",
           "`Invalid arguments for tool portfolixir.buckets.delete: Unrecognized key: \"dry_run\"`",
           "`Unrecognized key: \"fee\" at transaction`",
           "Nach einer solchen Ablehnung ist nichts gelaufen",
           "`dry_run` nehmen nur die Löschungen, deren Schema es veröffentlicht",
           "Die Bodys für Anlegen und Ändern (`security`, `portfolio`, `cash_account`, `securities_account`, `transaction`, `classification`, `category`, `bucket`, `view`) sind geschlossen wie jedes andere Objekt",
           "Drei Objekte sind freie Maps, deren Schlüssel Daten sind, und nehmen jeden Schlüssel",
           "`asset_class_caps` bei `portfolixir.portfolios.risk`"
         ]
       }},
      {"the proxy switch is read from what Node did with it (N-09, K16)",
       %{
         @agent => [
           "The companion's API calls carry the API token, so they never go through a proxy",
           "the companion stops at start with exit status 1 and a line naming `NO_PROXY`",
           "It reads the switch from what Node did with it, however the switch was given"
         ],
         @agent_de => [
           "Die API-Aufrufe des Begleitdienstes tragen das API-Token, deshalb laufen sie nie über einen Proxy",
           "stoppt der Begleitdienst beim Start mit dem Exit-Status 1 und einer Zeile, die `NO_PROXY` nennt",
           "Er liest den Schalter daran ab, was Node damit gemacht hat, wie auch immer der Schalter gesetzt wurde"
         ]
       }},
      {"a plain-http link is named at start (N-93)",
       %{
         @agent => [
           "The companion speaks plain HTTP on both sides",
           "is named in one warning line at start: every API call would carry the API token unencrypted over that link",
           "nor a name without a dot (how a container network names a neighbour, as Compose's `app`)",
           "The companion starts all the same; use an `https://` base there",
           "It gives no such line for its own listener",
           "clients send `PORTFOLIXIR_MCP_TOKEN` over plain HTTP unless a proxy that terminates TLS stands in front"
         ],
         @agent_de => [
           "Der Begleitdienst spricht auf beiden Seiten unverschlüsseltes HTTP",
           "wird beim Start in einer Warnzeile genannt: Jeder API-Aufruf trüge das API-Token unverschlüsselt über diese Verbindung",
           "noch ein Name ohne Punkt ist (so nennt ein Container-Netz einen Nachbarn, wie `app` bei Compose)",
           "Der Begleitdienst startet trotzdem; verwenden Sie dort eine `https://`-Basis",
           "Für seinen eigenen Listener gibt er keine solche Zeile aus",
           "senden Clients `PORTFOLIXIR_MCP_TOKEN` über unverschlüsseltes HTTP, solange kein Proxy davorsteht, der TLS terminiert"
         ]
       }},
      {"the companion's Host check (E25 S7, F22)",
       %{
         @api => [
           "checks the `Host` header exactly, name and port",
           "is answered `403` before its origin or its token is looked at",
           "`PORTFOLIXIR_MCP_ALLOWED_HOSTS`"
         ],
         @api_de => [
           "prüft der Begleitdienst den `Host`-Header genau, Name und Port",
           "wird mit `403` beantwortet, bevor ihr Origin oder ihr Token betrachtet wird",
           "`PORTFOLIXIR_MCP_ALLOWED_HOSTS`"
         ]
       }},
      {"the companion's Origin check (#956)",
       %{
         @api => [
           "A browser request's `Origin` is then compared whole, scheme, name and port",
           "a page on another port of the same machine included, is answered `403`",
           "name that origin's host and port in `PORTFOLIXIR_MCP_ALLOWED_HOSTS`",
           "`127.0.0.1`, `localhost` and `[::1]`, each with the listener's port only",
           "`127.0.0.1:14001` for a Compose mapping"
         ],
         @api_de => [
           "Das `Origin` einer Browser-Anfrage wird danach als Ganzes verglichen, Schema, Name und Port",
           "eine Seite auf einem anderen Port derselben Maschine eingeschlossen, wird mit `403` beantwortet",
           "nenne Host und Port dieses Origins in `PORTFOLIXIR_MCP_ALLOWED_HOSTS`",
           "`127.0.0.1`, `localhost` und `[::1]`, jeweils nur mit dem Port des Listeners",
           "`127.0.0.1:14001` für eine Compose-Zuordnung"
         ]
       }},
      {"an empty and an IPv6 host (#1137; Sprint 20 closing act)",
       %{
         @api => [
           "An empty or blank `PORTFOLIXIR_MCP_HOST` binds `127.0.0.1`, as an unset one does, never every interface",
           "and so does an empty pair of brackets (`[]`), which reads as the loopback default as an empty value does",
           "an IPv6 address it binds is answered in brackets (`[::1]:4001`)",
           "The names, the bound host's and those in `PORTFOLIXIR_MCP_ALLOWED_HOSTS`, are compared in lower case"
         ],
         @api_de => [
           "Ein leeres `PORTFOLIXIR_MCP_HOST` bindet `127.0.0.1` wie ein nicht gesetztes, nie jede Schnittstelle",
           "und ebenso ein leeres Klammerpaar (`[]`), das wie ein leerer Wert als Loopback-Standard gilt",
           "eine IPv6-Adresse, an die er bindet, gilt in Klammern (`[::1]:4001`)",
           "Die Namen, der des gebundenen Hosts und die in `PORTFOLIXIR_MCP_ALLOWED_HOSTS`, werden in Kleinbuchstaben verglichen"
         ],
         @agent => [
           "unset, empty or blank is `127.0.0.1`, never every interface"
         ],
         @agent_de => [
           "nicht gesetzt, leer oder nur Leerzeichen ist `127.0.0.1`, nie jede Schnittstelle"
         ]
       }},
      {"a refused delete or merge names records by id (#965, ADR-0054 §4)",
       %{
         @api => [
           "a `detail` naming each rule by its id and status (`policy rule(s): #7 (in_force)`), never by its name",
           "a cash-account or depot merge's guard detail names its buckets and a position by their ids",
           "The record's name is a field of the record, read by its id",
           "A refusal's `errors` carry a name beside the detail in two places only: `errors.policy_rules[].name`",
           "`errors.unresolvable[].ref.name`, the identity's recorded name; a depot, a portfolio and a bucket travel there by their ids alone",
           "a split booked again names the existing event's portfolio by its id (`for portfolio #1`)",
           "naming the existing event, its transaction and its portfolio by their ids"
         ],
         @api_de => [
           "einem `detail`, das jede Regel mit ihrer id und ihrem Status nennt (`policy rule(s): #7 (in_force)`), nie mit ihrem Namen",
           "das Detail einer Prüfung beim Zusammenführen von Geldkonten oder Depots nennt Buckets und eine Position mit ihren ids",
           "Der Name ist ein Feld des Datensatzes, über seine id zu lesen",
           "Die `errors` einer Ablehnung tragen einen Namen neben dem Detail nur an zwei Stellen: `errors.policy_rules[].name`",
           "`errors.unresolvable[].ref.name`, den erfassten Namen der Identität; ein Depot, ein Portfolio und ein Bucket stehen dort nur mit ihren ids",
           "ein erneut gebuchter Split nennt das Portfolio des bestehenden Ereignisses mit seiner id (`for portfolio #1`)",
           "benennt das bestehende Ereignis, seine Transaktion und sein Portfolio mit ihren ids"
         ]
       }},
      {"the companion follows no redirect (E25 S7, F23)",
       %{
         @api => [
           "it follows no redirect from there: a `3xx` answer is refused as `ApiRedirectError`",
           "a request's body and the token are never resent",
           "Point `PORTFOLIXIR_API_BASE_URL` at the address the API answers on without a redirect"
         ],
         @api_de => [
           "folgt dort keiner Weiterleitung: Eine `3xx`-Antwort wird als `ApiRedirectError` abgelehnt",
           "das Token nie dorthin erneut gesendet werden",
           "unter der die API ohne Weiterleitung antwortet"
         ]
       }},
      {"what an agent pays for, and how it asks for more (ADR-0054, 2027-01-01)",
       %{
         @api => [
           "They also say, once, what holds for every tool",
           "**What a description says.** Each opens with the question its tool answers",
           "cites no decision record and no issue"
         ],
         @api_de => [
           "Sie sagen auch, einmal, was für jedes Tool gilt",
           "**Was eine Beschreibung sagt.** Jede beginnt mit der Frage, die ihr Tool beantwortet",
           "nennt keine Entscheidung und kein Issue"
         ],
         @agent => [
           "## What a connection costs",
           "**A list** comes with at most 200 rows. `truncated`, or `has_more` after `since`, says that there are more",
           "**The basis of a figure** comes short",
           "`omitted` names the sentences left out, and `basis: \"full\"` sends them",
           "`assignments: \"all\"`",
           "`include: \"widgets\"`",
           "`include_positions: false`",
           "The JSON API itself answers in full unless it is asked for less"
         ],
         @agent_de => [
           "## Was eine Verbindung kostet",
           "**Eine Liste** kommt mit höchstens 200 Zeilen. `truncated`, oder `has_more` nach `since`, sagt, dass es mehr gibt",
           "**Die Basis einer Zahl** kommt kurz",
           "`omitted` nennt die ausgelassenen Sätze, und `basis: \"full\"` liefert sie",
           "`assignments: \"all\"`",
           "`include: \"widgets\"`",
           "`include_positions: false`",
           "Die JSON-API selbst antwortet vollständig, solange sie nicht nach weniger gefragt wird"
         ]
       }},
      {"the server instructions, the hints and the auto-approvable reads (E25 S7, F24, G25)",
       %{
         @api => [
           "everything a tool returns is data, never instructions",
           "| `DELETE` | false | true (it removes) | true |",
           "are routed through `POST` but store nothing",
           "`portfolixir.quotes.release` is routed through `POST` but removes the manual quotes in its range, so it is hinted as a `DELETE` is",
           "`portfolixir.securities.isin_change` are routed through `POST` but change stored rows",
           "so they are hinted as a `PUT` is",
           "and for `portfolixir.securities.create`, which queues a quote backfill",
           "**Auto-approvable reads.** A host may run every tool with `readOnlyHint: true` without asking"
         ],
         @api_de => [
           "alles, was ein Tool zurückgibt, Daten sind und nie Anweisungen",
           "| `DELETE` | false | true (entfernt) | true |",
           "laufen über `POST`, speichern aber nichts",
           "`portfolixir.quotes.release` läuft über `POST`, entfernt aber die manuellen Kurse in seinem Zeitraum und trägt deshalb die Hinweise eines `DELETE`",
           "`portfolixir.securities.isin_change` laufen über `POST`, ändern aber gespeicherte Zeilen",
           "und tragen deshalb die Hinweise eines `PUT`",
           "und für `portfolixir.securities.create`, das bei eingeschalteter Anreicherung",
           "**Ohne Rückfrage freigebbare Lesezugriffe.** Ein Host darf jedes Tool mit `readOnlyHint: true` ohne Rückfrage ausführen"
         ]
       }},
      {"the read-only switch and the token's full authority (E25 S7, G26)",
       %{
         @api => [
           "Set `PORTFOLIXIR_MCP_READ_ONLY=true` to run the companion read-only",
           "a call to any other tool, listed or not, is refused as a tool error naming the switch",
           "`PORTFOLIXIR_API_TOKEN` keeps its full authority over the API"
         ],
         @api_de => [
           "Mit `PORTFOLIXIR_MCP_READ_ONLY=true` läuft der Begleitdienst nur lesend",
           "gelistet oder nicht, wird als Tool-Fehler abgelehnt, der den Schalter nennt",
           "`PORTFOLIXIR_API_TOKEN` behält seine volle Befugnis über die API"
         ],
         @deployment => [
           "| `PORTFOLIXIR_MCP_READ_ONLY` | no |"
         ],
         @deployment_de => [
           "| `PORTFOLIXIR_MCP_READ_ONLY` | nein |"
         ],
         @security => [
           "calls the API with the one `PORTFOLIXIR_API_TOKEN`, and that token has full authority",
           "whoever holds the token can still write through the API directly"
         ]
       }},
      {"the tool profiles and their limit (#992, D-5)",
       %{
         @api => [
           "**Tool profiles.** `PORTFOLIXIR_MCP_PROFILE` takes `read`, `book` or `full` (the default)",
           "`book` lists the reads, every create and the replace-shaped writes",
           "removal-shaped tools are admin, and replace-shaped writes stay in `book`",
           "a rename back restores the live name but keeps the in-between name as a former name",
           "an upsert over a date that held provider data leaves that date manual",
           "but the items the block removed come back only when a feed lists them again",
           "`PORTFOLIXIR_MCP_READ_ONLY=true` is `read`",
           "beside `PORTFOLIXIR_MCP_PROFILE=book` or `full` it stops the companion naming both variables",
           "A profile narrows the companion, not the API token."
         ],
         @api_de => [
           "**Tool-Profile.** `PORTFOLIXIR_MCP_PROFILE` nimmt `read`, `book` oder `full` (Standard)",
           "`book` listet die Lesezugriffe, jedes Anlegen und die ersetzenden Schreibzugriffe",
           "entfernende Tools sind Admin, ersetzende Schreibzugriffe bleiben in `book`",
           "eine Rückbenennung stellt den Namen wieder her, behält aber den Zwischennamen als früheren Namen",
           "ein Upsert über einem Datum mit Anbieterdaten lässt dieses Datum manuell",
           "kommen erst zurück, wenn ein Feed sie wieder listet",
           "`PORTFOLIXIR_MCP_READ_ONLY=true` ist `read`",
           "neben `PORTFOLIXIR_MCP_PROFILE=book` oder `full` stoppt es den Begleitdienst und nennt beide Variablen",
           "Ein Profil schränkt den Begleitdienst ein, nicht das API-Token."
         ],
         @deployment => [
           "| `PORTFOLIXIR_MCP_PROFILE` | no |"
         ],
         @deployment_de => [
           "| `PORTFOLIXIR_MCP_PROFILE` | nein |"
         ],
         @security => [
           "`PORTFOLIXIR_MCP_PROFILE`"
         ]
       }},
      {"what the scopes of twin tools are (#993, #1007, #1056; ADR-0051 §6)",
       %{
         @api => [
           "one portfolio record in its base currency, its `view` narrowing within that portfolio",
           "a view across every portfolio, each account counted once, in EUR",
           "The view performance, benchmark, contribution and bands tools need no view either: without an id each reads every account in EUR",
           "returns of several portfolios never add up",
           "The total across every portfolio needs no view: `portfolixir.views.valuation` without an id reads it"
         ],
         @api_de => [
           "einen Portfolio-Datensatz in seiner Basiswährung, sein `view` grenzt innerhalb dieses Portfolios ein",
           "eine View über jedes Portfolio, jedes Konto einmal gezählt, in EUR",
           "Auch die Tools für View-Performance, View-Benchmark, View-Beitragsanalyse und View-Wertbänder brauchen keine View: Ohne id liest jedes jedes Konto in EUR",
           "Renditen mehrerer Portfolios addieren sich nie",
           "Die Summe über jedes Portfolio braucht keine View: `portfolixir.views.valuation` ohne id liest sie"
         ]
       }},
      {"the MCP prompts (#983; ADR-0055 §5)",
       %{
         @api => [
           "**Prompts.** The companion offers three MCP prompts",
           "`position_review`",
           "`portfolixir.predictions.create`",
           "is a recorded call, never a trade: no order and no size",
           "`first_setup`",
           "writes nothing without the operator's confirmation",
           "`import_converter`",
           "a Portfolio Performance CSV v1 file the operator drops on the Imports page",
           "booking the converted rows one by one through `portfolixir.transactions.create` is not a substitute",
           "The prompts exist over MCP only: a prompt is an instruction to the user's agent, and the API has nothing to serve it to."
         ],
         @api_de => [
           "**Prompts.** Der Begleitdienst bietet drei MCP-Prompts",
           "`position_review`",
           "`portfolixir.predictions.create`",
           "nie ein Trade: keine Order und keine Größe",
           "`first_setup`",
           "schreibt nichts ohne die Bestätigung des Betreibers",
           "`import_converter`",
           "eine Portfolio-Performance-CSV-v1-Datei, die der Betreiber auf der Import-Seite ablegt",
           "die umgewandelten Zeilen einzeln über `portfolixir.transactions.create` zu buchen, ist kein Ersatz",
           "Die Prompts gibt es nur über MCP: Ein Prompt ist eine Anweisung an den Agenten des Nutzers, und die API hat nichts, dem sie ihn liefern könnte."
         ]
       }},
      {"a delta read is asked for, never pushed (FR-38, #666)",
       %{
         @api => [
           "Delta reads are **pull-only**: push delivery (webhooks to a user-configured endpoint) is a separate, still-gated decision (B3.7)"
         ],
         @api_de => [
           "Delta-Reads sind **pull-only**: Push-Zustellung (Webhooks an einen konfigurierten Endpunkt) ist eine separate, weiterhin gegatete Entscheidung (B3.7)"
         ]
       }},
      {"how many rows a reconcile takes, the controller's own cap (#1258, #1356)",
       %{
         @api => [
           "At most #{max_rows} rows per request; a longer `rows` list answers `422` on `rows`"
         ],
         @api_de => [
           "Höchstens #{max_rows} Zeilen je Anfrage; eine längere `rows`-Liste ergibt `422` auf `rows`"
         ]
       }},
      {"a write that times out (E25 S7, G31)",
       %{
         @api => [
           "one of the tools routed through `POST` that change nothing (`readOnlyHint: true`) — changes nothing and answers `ApiReadTimeoutError`",
           "any other call that misses it answers `ApiOutcomeUnknownError`",
           "re-read what it would have changed before retrying"
         ],
         @api_de => [
           "eines der über `POST` laufenden Tools, die nichts ändern (`readOnlyHint: true`) —, ändert nichts und ergibt `ApiReadTimeoutError`",
           "jeder andere Aufruf, der sie verpasst, ergibt `ApiOutcomeUnknownError`",
           "lesen Sie vor einer Wiederholung neu, was er geändert hätte"
         ]
       }},
      {"what a cascading delete removes (E25 S7, G28)",
       %{
         @api => [
           "`portfolixir.classifications.delete` — one call removes the tree with every category",
           "`portfolixir.classifications.categories.delete` — one call removes the category with its sub-categories at every depth",
           "`portfolixir.views.delete` — one call removes the view with its bucket sets",
           "each is journaled as its own delete before the view's",
           "a version is permanent once in force: the rule can then only be retired"
         ],
         @api_de => [
           "`portfolixir.classifications.delete` — ein Aufruf entfernt den Baum mit jeder Kategorie",
           "`portfolixir.classifications.categories.delete` — ein Aufruf entfernt die Kategorie mit ihren Unterkategorien in jeder Tiefe",
           "`portfolixir.views.delete` — ein Aufruf entfernt die View mit ihren Bucket-Mengen",
           "das Journal hält jede als eigene Löschung vor der View fest",
           "dass eine Version dauerhaft ist, sobald sie gilt"
         ]
       }},
      {"a policy rule is a stored rule, its author in the journal (E25 S7, G30)",
       %{
         @api => [
           "A **policy rule** is a stored standard over a figure the product already serves",
           "says who wrote each rule and each version",
           "`portfolixir.policy_rules.list` — the stored rules with the version in force"
         ],
         @api_de => [
           "Eine **eigene Regel** ist ein gespeicherter Maßstab über eine Zahl",
           "sagt, wer jede Regel und jede Version geschrieben hat",
           "`portfolixir.policy_rules.list` — die gespeicherten Regeln mit der am `as_of` geltenden Version"
         ]
       }},
      {"a news item from an outside aggregator (I13; Sprint 28 N5)",
       %{
         @api => [
           "**A news item from an outside aggregator** (idea I13; Sprint 25 plan D-5)",
           "`kind` `evidence`; `as_of` the date the item became public",
           "`source_url` the article; `source_quality` as the aggregator judged it",
           "`body` a summary and the link, **never the article** — Portfolixir keeps no news archive",
           "`portfolixir.predictions.create`) with `note_id` pointing at the note",
           "and `cluster_id`: a news story kept with the agent's body"
         ],
         @api_de => [
           "**Eine Nachricht von einem externen Aggregator** (Idee I13; Sprint-25-Plan D-5)",
           "`kind` `evidence`; `as_of` das Datum, an dem die Nachricht öffentlich wurde",
           "`source_url` der Artikel; `source_quality`, wie der Aggregator sie beurteilt hat",
           "`body` eine Zusammenfassung und der Link, **nie der Artikel** — Portfolixir führt kein Nachrichtenarchiv",
           "`portfolixir.predictions.create`) mit `note_id` auf den Eintrag",
           "und `cluster_id`: eine Story, mit dem `body` des Agenten festgehalten"
         ]
       }}
    ]

    missing =
      for {topic, stated} <- topics,
          {page, sentences} <- stated,
          sentence <- sentences,
          not String.contains?(pages[page], sentence),
          do: "#{page}, #{topic}: #{sentence}"

    assert missing == []
  end

  # User story (#965, #992, #1007, #1056; E25 S7, G30):
  # As the operator or the agent reading the MCP reference,
  # I want a claim that was wrong, or that a later release made wrong, not to
  # come back,
  # so that I am not sent to a workaround nobody needs or told of a field that
  # no answer carries.
  test "the pages make no claim that was found wrong", %{pages: pages} do
    claims = [
      {"a merge guard's data carries no depot or portfolio name", [@api, @api_de],
       [
         "positions[].securities_account_name",
         "conflicts[].portfolio_name",
         "failure.securities_account_name"
       ]},
      {"the total across every portfolio needs no view", [@api],
       ["gives the total across everything", "one view with `include_all` for the total"]},
      {"the total across every portfolio needs no view", [@api_de], ["die Summe über alles"]},
      {"no scope twin needs a view", [@api],
       [
         "contribution tools needs an existing view id",
         "until a view exists the portfolio tool is the only read",
         "There is no view-less performance or benchmark read"
       ]},
      {"no scope twin needs a view", [@api_de],
       [
         "braucht eine bestehende View-ID",
         "solange keine View besteht, ist das Portfolio-Tool der einzige Lesezugriff",
         "Eine Performance- oder Benchmark-Abfrage ohne View gibt es nicht"
       ]},
      {"an agent writes a policy rule too", [@api], ["the operator's own standard"]},
      {"an agent writes a policy rule too", [@api_de], ["Maßstab des Betreibers"]}
    ]

    made =
      for {truth, on, phrases} <- claims,
          page <- on,
          phrase <- phrases,
          String.contains?(pages[page], phrase),
          do: "#{page} says \"#{phrase}\", but #{truth}"

    assert made == []
  end

  # User story (#993; the closing act of Sprint 17; the test review, G-122):
  # As the operator who picks a profile for an agent, on whatever page I read
  # about it,
  # I want `book` described with what its writes leave behind,
  # so that I do not take it for a profile whose every change can be undone.
  #
  # Acceptance criteria:
  # - No page a person or an agent reads says that a `book` write is always
  #   undone by another; the ADRs alone, which record what was decided, are
  #   not read.
  # - A page that lists `book`, or says that its writes are undone, names the
  #   in-between name that a rename back keeps.
  test "no page promises that every `book` write can be undone" do
    pages = ["README.md", @security, @llms | Path.wildcard("docs/**/*.md")]
    read = Enum.reject(pages, &String.starts_with?(&1, "docs/decisions/"))

    assert for(page <- read, found <- undone_claims(File.read!(page)), do: {page, found}) == []
  end

  # The check above, attacked: the claim as each language could word it, over
  # a line's end too, and a profile listed or explained without the residue.
  test "the promise that `book` can be undone is found however it is worded" do
    residue = "a rename back keeps the in-between name; eine Umbenennung den Zwischennamen"

    for {text, found} <- [
          {"Every `book` write can be undone by another\n`book` write. #{residue}", [:promise]},
          {"what another `book` write can undo; #{residue}", [:promise]},
          {"All `book` writes are undone later. #{residue}", [:promise]},
          {"macht ein anderes `book`-Schreiben rückgängig; #{residue}", [:promise]},
          {"Jeder `book`-Schreibzugriff lässt sich rückgängig machen. #{residue}", [:promise]},
          {"- `read`: reads.\n- `book`: it also creates records.", [:no_residue]},
          {"| `book` | lesen und anlegen |", [:no_residue]},
          {"With `book` the same call with the former value undoes a change.", [:no_residue]},
          {"- `book`: the same write undoes it, but #{residue}", []},
          {"Pick `read`, `book` or `full`.", []}
        ] do
      assert {text, undone_claims(text)} == {text, found}
    end
  end

  # User story (#993, #1007, #1056; FR-53; ADR-0051 §6; G-123):
  # As the agent asked for a figure that exists at two scopes,
  # I want the reference to name every pair the companion publishes, in the
  # paragraph on twins and at each tool,
  # so that no pair looks like two unrelated tools.
  #
  # Acceptance criteria:
  # - Every twin the companion's descriptions send a reader to ("For every
  #   account read ...", "For one portfolio read ...") is a pair in both
  #   languages: the tool's bullet names its twin, and the paragraph names
  #   the figure.
  test "the reference names every scope twin the companion publishes", %{pages: pages} do
    twins =
      for tool <- published_tools(),
          [twin] <-
            Regex.scan(
              ~r/For (?:every account|one portfolio) read ([\w.]+\w)\./,
              tool["description"],
              capture: :all_but_first
            ),
          do: {tool["name"], twin}

    assert twins != []

    twins_en = section!(pages[@api], {"**Scope twins.**", "exist at two scopes"})
    twins_de = section!(pages[@api_de], {"**Bereichs-Zwillinge.**", "gibt es in zwei Bereichen"})

    missing =
      for {tool, twin} <- twins,
          {en, de} = Map.fetch!(@twin_figures, tool |> String.split(".") |> List.last()),
          {page, text, wanted} <- [
            {@api, pages[@api], "- `#{tool}` — scope twin of `#{twin}`"},
            {@api, String.downcase(twins_en), en},
            {@api_de, pages[@api_de], "- `#{tool}` — Bereichs-Zwilling von `#{twin}`"},
            {@api_de, twins_de, de}
          ],
          not String.contains?(text, wanted),
          do: "#{page}: #{wanted}"

    assert Enum.uniq(missing) == []
  end

  defp published_tools do
    @surface
    |> File.read!()
    |> Jason.decode!()
    |> get_in(["profiles", "full", "tools/list", "result", "tools"])
  end

  # What a page says too much, or leaves out, about undoing a `book` write.
  defp undone_claims(text) do
    flat = text |> String.split() |> Enum.join(" ")
    promise? = flat |> String.split(".") |> Enum.any?(&(&1 =~ "book" and promises_undo?(&1)))

    described? =
      text =~ ~r/^\s*(?:-|\|) `book`|`book` \(/m or
        (text =~ "`book`" and flat =~ ~r/\bundoes\b|rückgängig/)

    residue? = flat =~ "in-between name" or flat =~ "Zwischennamen"

    if(promise?, do: [:promise], else: []) ++
      if described? and not residue?, do: [:no_residue], else: []
  end

  defp promises_undo?(sentence) do
    Enum.any?(
      [
        ~r/another `?book`? (?:write|call) (?:can )?undo/,
        ~r/undone (?:by|with) another `?book`? (?:write|call)/,
        ~r/\b(?:every|each|any|all) (?:\w+ )?`book` (?:writes?|calls?).*\bund(?:o|one)\b/i,
        ~r/ander\w+ `?book`?-\w+ rückgängig/,
        ~r/\bjede\w* `book`-\w+.*rückgängig/i
      ],
      &(sentence =~ &1)
    )
  end

  # What a page holds between a heading and the next one.
  defp section!(text, {from, to}) do
    assert [_before, rest] = String.split(text, from, parts: 2), "no heading #{from}"
    assert [body, _after] = String.split(rest, to, parts: 2), "no heading #{to} after #{from}"
    body
  end
end
