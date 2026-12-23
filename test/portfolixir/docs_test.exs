defmodule Portfolixir.DocsTest do
  # What the documentation says, by subject, in English and in German. The
  # home deployment guide has deployment_docs_test.exs, the site around the
  # pages docs_site_test.exs.
  use ExUnit.Case, async: true

  # The API reference is held against every route the server has.
  @moduletag :sweep

  alias Portfolixir.Catalog.Security
  alias Portfolixir.DocsHandbook
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @targets "docs/handbook/classifications-and-targets.md"
  @targets_de "docs/de/handbook/classifications-and-targets.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @deployment "docs/home-deployment.md"
  @deployment_de "docs/de/home-deployment.md"
  @design "_bmad-output/planning-artifacts/design-language/"

  # User story:
  # As a newcomer landing on the repository, or the agent reading it for them,
  # I want the badges, one intro that says what Portfolixir is and how my data
  # gets in, and then what it does in six groups, each with a picture,
  # so that I can tell in one screen whether it fits, and see it.
  test "the README opens with an intro and how data gets in, then shows the six groups" do
    readme = DocsHandbook.read!("README.md")

    assert ~r/^\[!\[CI\]|logo-wordmark\.svg|^## .+$/m
           |> Regex.scan(readme)
           |> List.flatten()
           |> Enum.take(7) == [
             "logo-wordmark.svg",
             "[![CI]",
             "## What is Portfolixir",
             "## How your data gets in",
             "## Why it exists",
             "## What Portfolixir can do",
             "## See it in action"
           ]

    [_badges, intro, data, _why, groups | _rest] = String.split(readme, "\n## ")
    refute intro <> data =~ ~r/<picture>|!\[/, "a picture in the intro"

    shown =
      for group <- groups |> String.split("\n### ") |> tl() do
        [title | _text] = String.split(group, "\n", parts: 2)
        pictures = group |> String.split("<picture>") |> length() |> Kernel.-(1)
        link = Regex.run(~r{\(https://portfolixir\.app/features\.html#(.+?)\)}, group)
        {title, pictures, link && List.last(link)}
      end

    assert shown == [
             {"Bookings and import", 1, "bookings-and-import"},
             {"Value and performance", 1, "value-and-performance"},
             {"Allocation and targets", 1, "allocation-and-targets"},
             {"Dashboards", 1, "dashboards"},
             {"Research and your agent", 1, "research-and-your-agent"},
             {"Data quality and journal", 1, "data-quality-and-journal"}
           ]

    DocsHandbook.states!([
      {"README.md",
       under: "## What is Portfolixir",
       says: ["self-hosted", "the LLM agent you run", "no broker connection", "no advice"]},
      {"README.md",
       under: "## How your data gets in",
       says: [
         "Portfolio Performance",
         "CSV or JSON v1",
         "Imports page",
         "`import_converter`",
         "**By hand.**",
         "**Broker PDFs: decided, not built.**",
         "There is no bank or broker sync",
         "https://portfolixir.app/llms.txt"
       ]},
      {"README.md",
       under: "## Quick start",
       says: [
         "Docker Engine 28.3.3 or newer",
         "(docs/home-deployment.md#prerequisites)",
         "docker compose up --build",
         "mix deps.get",
         "mix ecto.setup",
         "mix phx.server"
       ]},
      {"README.md",
       says: [
         "github/license",
         "Support-bunq",
         "Elixir-Phoenix",
         "[CONTRIBUTING.md](CONTRIBUTING.md)",
         "[AGENTS.md](AGENTS.md)",
         "[docs](docs/index.md)",
         "[Home Deployment](docs/home-deployment.md)",
         "[LICENSE](LICENSE)",
         "mcp-server/",
         "/api/v1",
         "(https://portfolixir.app/features.html)",
         "written with LLM coding agents, and every commit is owned by an accountable human"
       ],
       gone: [
         "## What works today",
         "reboot",
         "foundation reset",
         "not a finished MVP",
         "Product backlog",
         "Planka",
         "story cards",
         "human-reviewed Epics",
         "Use the app in light or dark mode"
       ]}
    ])
  end

  # User story:
  # As a public reader of the entry pages,
  # I want them to describe the software as it is, at its own address,
  # so that I read no claim of a feature that does not exist, and nothing about
  # how the project is run.
  test "the entry pages claim nothing the app does not do" do
    claims =
      ["Yahoo Finance", "Portfolio Performance import", "PDF import", "CSV import"] ++
        ["broker sync", "bank sync", "trading", "payment", "order placement", "rebalancing"]

    gone =
      Enum.map(claims, &(&1 <> " exists")) ++
        ["LLM features exist", "portfilixir.app", "staging review"] ++
        ["human-reviewed Epics on staging", "GHCR", "LXC", "Scotty", "Judy"]

    DocsHandbook.states!(
      for page <- ~w(README.md CONTRIBUTING.md AGENTS.md docs/index.md) ++ [@deployment],
          do: {page, gone: gone}
    )
  end

  # User story:
  # As an integrator, or the agent connected over MCP, reading the reference in
  # English or in German,
  # I want every route the server has and every tool the companion offers in it,
  # and no name that neither has,
  # so that no page trails the code or the other language.
  test "both API references name the routes and the tools there are" do
    routes =
      for %{path: "/api/v1" <> _ = path, verb: verb} <- PortfolixirWeb.Router.__routes__(),
          do: "#{verb |> to_string() |> String.upcase()} #{path}"

    tools =
      ~r/\btool\(\s*"([^"]+)"/
      |> Regex.scan(DocsHandbook.read!("mcp-server/src/tools.ts"), capture: :all_but_first)
      |> List.flatten()

    assert length(routes) > 200 and length(tools) > 180

    for page <- [@api, @api_de] do
      text = DocsHandbook.text!(page)

      # A route is its verb and its path, a tool its whole name: a longer one
      # that starts alike does not stand in for it.
      named =
        for pattern <- [
              ~r"\b(?:GET|POST|PUT|PATCH|DELETE) `?/api/v1/[\w:/-]*\w",
              ~r/\bportfolixir(?:\.[a-z_]+)+/
            ],
            [name] <- Regex.scan(pattern, text),
            do: String.replace(name, "`", "")

      missing = (routes ++ tools) -- named
      assert missing == [], "#{page} lacks #{Enum.join(missing, ", ")}"

      # The reference also writes a route with its id by another name or as a
      # number, and names a family of tools, a template's address and a Mix task.
      shape = &String.replace(&1, ~r{/(:\w+|\d+)}, "/:")
      families = Enum.map(tools, &hd(Regex.run(~r/\A\w+\.\w+/, &1)))
      others = ["GET /api/v1/dashboards/template", "portfolixir.backfill_settlement_legs"]
      known = MapSet.new(routes ++ tools ++ families ++ others, shape)

      stale = for name <- Enum.uniq(named), shape.(name) not in known, do: name

      assert stale == [], "#{page} names what is not there: #{Enum.join(stale, ", ")}"
    end
  end

  # User story:
  # As the operator's agent reading the API reference in either language,
  # I want each list read that can grow to name its bound where it is described,
  # so that I never take a cut list for the whole one.
  test "each growing list read names its limit where it is described" do
    reads = ~w(
      securities/:security_id/notes notes/unreviewed notes/uncorroborated notes/expiring
      securities/:security_id/quotes transactions realized_gains external_flows costs snapshots
      securities/:security_id/trades exchange_rates
    )

    unbounded =
      for page <- [@api, @api_de],
          bullets = page |> DocsHandbook.read!() |> String.split("\n- "),
          read <- reads,
          bullet = Enum.find(bullets, "", &String.starts_with?(&1, "`GET /api/v1/#{read}")),
          not (bullet =~ "`limit`"),
          do: "#{page}: #{read}"

    assert unbounded == []
  end

  # User story:
  # As the agent that calls the API from its reference,
  # I want the reference to say how I get in, what an answer holds and what it
  # leaves out, who is recorded as an entry's author, and what a delete would
  # take along,
  # so that I page the right read to its end and am refused nothing it promised.
  test "the API reference states the contract every call relies on" do
    DocsHandbook.states!([
      # How a caller gets in, and what an answer holds.
      {@api,
       says: [
         "Authorization: Bearer <PORTFOLIXIR_API_TOKEN>",
         "`PORTFOLIXIR_API_TOKEN`",
         "`PORTFOLIXIR_MCP_TOKEN` is required for HTTP transport",
         "Financial decimals are serialized as strings",
         "`DELETE /api/v1/securities/:id` is the success exception: it returns `204 No Content` with an empty body",
         "holding_status (`all`, `held`, or `not_held`)",
         "MCP tools call the JSON API only"
       ]},
      {@handbook,
       says: ["[API and MCP](/integration/api-and-mcp.html)"], gone: ["## API and MCP"]},
      # The paged delta read.
      {@api,
       says: [
         "when more rows matched than the page holds, also carries `has_more: true`",
         "A cursor belongs to the read that answered it",
         "With `since`, page by `as_of`, never by `offset`",
         "in a delta read, the oldest after `since`"
       ],
       gone: ["whose page is full also carries"]},
      {@api_de,
       says: [
         "Passten mehr Zeilen, als die Seite enthält, trägt ein Delta-Read zusätzlich `has_more: true`",
         "Ein Cursor gehört zu dem Read, der ihn geliefert hat",
         "Mit `since` nach `as_of` blättern, nie mit `offset`",
         "in einem Delta-Read die ältesten nach `since`"
       ],
       gone: ["mit voller Seite trägt zusätzlich"]},
      # A capped list says so (#1254).
      {@api,
       says: [
         "**A capped list read says when it was cut (#1254).**",
         "Every list read that bounds its rows with `limit` — the five delta reads below, the journal, the merge records, the exchange rates, a security's quotes and its manual-quote stretches, the snapshots, the three cash-flow roll-ups (whose `limit` counts the years of the annual matrix) and the note and event queues (unreviewed, uncorroborated, expiring, upcoming, unconfirmed, stale) — echoes the `limit` it applied, the default when none was sent, and `truncated`: `true` when more rows matched than the answer holds",
         "Both sit beside `data` when `data` is the list, inside `data` when it is an object"
       ]},
      {@api_de,
       says: [
         "**Ein begrenzter Listen-Read sagt, wenn er gekürzt wurde (#1254).**",
         "die fünf Delta-Reads unten, das Journal, die Merge-Einträge, die Wechselkurse, die Kurse eines Wertpapiers und seine Strecken manueller Kurse, die Snapshots",
         "(unreviewed, uncorroborated, expiring, upcoming, unconfirmed, stale) — spiegelt das angewandte `limit`, den Standard, wenn keines gesendet wurde, und `truncated`: `true`, wenn mehr Zeilen passten, als die Antwort enthält",
         "Beide stehen neben `data`, wenn `data` die Liste ist, in `data`, wenn es ein Objekt ist"
       ]},
      # The journal covers every write of financial data (#952).
      {@api,
       says: ["Every financial write context journals"],
       gone: ["covers the Catalog/Fx contexts", "armed in sequence"]},
      {@api_de,
       says: ["Jeder Schreibkontext mit Finanzdaten journalisiert"],
       gone: ["deckt derzeit die Kontexte Catalog/Fx ab", "nacheinander scharfgeschaltet"]},
      {@api_de,
       under: "### Erfasste Steuerbescheinigungen (ADR-0031)",
       says: ["Die Quelle einer erfassten Steuerbescheinigung setzt das System (`manual`)"]},
      {@api_de,
       under: "## Audit-Journal",
       gone: ["Die Quelle einer erfassten Steuerbescheinigung setzt das System (`manual`)"]},
      {@handbook,
       says: ["It covers every area that writes financial data"],
       gone: ["currently covers security master-data writes", "covered in sequence"]},
      {@handbook_de,
       says: ["Es deckt jeden Bereich ab, der Finanzdaten schreibt"],
       gone: ["deckt derzeit Wertpapier-Stammdaten ab", "folgen nacheinander"]},
      # Who wrote an entry, and the bounds of a list.
      {@api,
       says: [
         "`author` (`operator` or `agent`) is derived from the credential that writes the entry",
         "`machine_generated` is reserved for a local-model path that does not exist yet",
         "both are ignored in a body, so a body can claim neither",
         "(`limit` a positive integer, default 5000, max 20000; `offset` non-negative)"
       ],
       gone: ["for pagination (both non-negative integers)"]},
      {@api_de,
       says: [
         "`author` (`operator` oder `agent`) wird aus dem Zugang abgeleitet, der den Eintrag schreibt",
         "`machine_generated` ist einem Pfad mit lokalem Modell vorbehalten, den es noch nicht gibt",
         "beide werden in einem Body ignoriert, ein Body kann also keines von beiden beanspruchen",
         "die nächsten zuerst, mit `limit` (Standard 1000, max. 10000)",
         "älter als `N` Tage (Standard 90) ist",
         "`security_id` kommt aus dem Pfad, nie aus dem Body; `machine_generated` ist reserviert und wird im Body ignoriert",
         "Das Wertpapier, zu dem ein Termin gehört, lässt sich nicht ändern"
       ]},
      # The dry run of the three cascading deletes (#894).
      {@api,
       says: [
         ~s({"data": {"dry_run": true, "would_remove": {"categories": {"count": 2, "ids": [12, 13]}),
         "`view_include_buckets`",
         "`depot_snapshots`",
         ~s(`{"errors": {"dry_run": ["is invalid"]}}`),
         ~s(`{"errors": {"dryRun": ["is unknown: this delete takes only dry_run"]}}`),
         "`REPEATABLE READ`",
         ~s({"errors": {"code": "concurrent_change", "detail": "..."}}),
         "`?dry_run=true` on the three cascading deletes",
         "runs in a transaction that always rolls back",
         "with the same status and body",
         "`dry_run: true` deletes nothing",
         "Absent or `false` is the delete itself; any other value, an empty `dry_run=` included"
       ]},
      {@api_de,
       says: [
         ~s({"data": {"dry_run": true, "would_remove": {"categories": {"count": 2, "ids": [12, 13]}),
         "`view_include_buckets`",
         "`depot_snapshots`",
         ~s(`{"errors": {"dry_run": ["is invalid"]}}`),
         ~s(`{"errors": {"dryRun": ["is unknown: this delete takes only dry_run"]}}`),
         "`REPEATABLE READ`",
         ~s({"errors": {"code": "concurrent_change", "detail": "..."}}),
         "`?dry_run=true` an den drei kaskadierenden Löschungen",
         "in einer Transaktion, die immer zurückgerollt wird",
         "mit demselben Status und Body",
         "`dry_run: true` löscht nichts",
         "Fehlt der Wert oder ist er `false`, ist es die Löschung selbst; jeder andere Wert, auch ein leeres `dry_run=`"
       ]}
    ])
  end

  # User story:
  # As an operator checking a figure against the broker's statement, or the agent
  # that reads it for me,
  # I want each figure's currency, rate, cost and period stated where it is
  # described,
  # so that a difference is found, not guessed at.
  test "the docs state how income, returns, costs and contributions are computed" do
    DocsHandbook.states!([
      # The money-weighted return (ADR-0034 §2).
      {@api,
       says: [
         "money-weighted return",
         "Decimal strings, or `null` when the solver settles on no rate",
         "`mwr` is the same rate over the window's own days",
         "`irr` alone is `null` when the year's rate lies above 1000"
       ]},
      # The income report: dividends and interest alike (#1309).
      {@api,
       says: [
         "retrospective income report",
         "the withheld tax stored on the transaction, a dividend's or an interest booking's",
         "converted via the EUR hub"
       ],
       gone: ["interest carries no withholding"]},
      {@handbook,
       says: ["## Income (dividends and interest)", "`portfolixir.portfolios.income`"],
       gone: ["**Watchlist**, **Dividends**, and **Returns & risk**"]},
      # Every held security's value in EUR.
      {@api,
       says: [
         "returns the **global per-security valuation** across **all** portfolios",
         "converted to the **EUR hub**, plus a `valued` flag"
       ]},
      {@api_de,
       says: [
         "liefert die **globale Bewertung je Wertpapier** über **alle** Portfolios hinweg",
         "umgerechnet in den **EUR-Hub**, plus ein `valued`-Flag"
       ]},
      # The comparison with a list from outside writes nothing (ADR-0029 §6).
      {@api,
       says: [
         "with the `matched_via` tier",
         "`missing_from_list` (held ledger positions the external list does not cover)",
         "`unmatched` with reason `currency_required`",
         "never persisted or logged",
         "canonical dot-decimal string",
         "resolve a difference by booking the missing transaction of the correct kind",
         "balance snapshots and unpriced deliveries are last resorts",
         "confirm the security before booking"
       ]},
      {@api_de, says: ["`matched_via`", "`missing_from_list`", "`currency_required`"]},
      # The contribution of each position and the sum below it (ADR-0051 §12, #928).
      {@handbook,
       says: [
         "### Contribution by position",
         "end value − start value − flows + income − costs",
         "plus the dividends and the bond coupons that name it, as credited",
         "interest that names no security (account interest, and a coupon stored without its bond",
         "standalone fees and taxes, and the currency effect on cash",
         "the sum row equals the money figure in the badge",
         "the ten largest by absolute amount",
         "counted zero",
         ~s("not held at the start"),
         ~s("no longer held at the end"),
         ~s("held at neither end"),
         "bought and sold inside the period"
       ]},
      {@handbook_de,
       says: [
         "### Beitrag je Position",
         "Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten",
         "Dividenden und der Anleihekupons, die die Position nennen",
         "Zinsen ohne Wertpapier (Kontozinsen und ein Kupon, der ohne seine Anleihe gebucht ist",
         "einzelne Gebühren und Steuern sowie der Währungseffekt auf Bargeld",
         "die Summenzeile ist genau der Betrag im Abzeichen",
         "die zehn mit dem größten Betrag",
         "null gezählt"
       ]},
      {@api,
       says: [
         "where `income` is the dividends and the interest bookings that name the position's security (a bond's coupon)",
         "`interest` (the interest bookings that name no security: account interest, and every coupon stored without its bond)"
       ]},
      {@api_de,
       says: [
         "wobei `income` die Dividenden und die Zinsbuchungen sind, die das Wertpapier der Position nennen (der Kupon einer Anleihe)",
         "`interest` (die Zinsbuchungen ohne Wertpapier: Kontozinsen und jeder Kupon, der ohne seine Anleihe gebucht ist)"
       ]},
      # What tells two positions of one name apart (#1154).
      {@handbook,
       under: "#### Contribution by position",
       says: [
         "the ISIN where both have one and they differ, else the WKN on the same terms, else the record's number"
       ],
       gone: ["the ISIN where both have one and they differ, else the record's number"]},
      {@handbook_de,
       under: "#### Beitrag je Position",
       says: [
         "die ISIN, wo beide eine haben und sie sich unterscheiden, sonst ebenso die WKN, sonst die Nummer des Datensatzes"
       ],
       gone: ["unterscheiden, sonst die Nummer des Datensatzes"]},
      # The rows of Wealth's positions (#1124).
      {@handbook,
       says: [
         "The rows follow the page's scope, as every figure on the page does (issue #1124)",
         "under **Everything** they are the holdings of every portfolio, under a view the positions that view holds"
       ]},
      {@handbook_de,
       says: [
         "Die Zeilen folgen dem Geltungsbereich der Seite, wie jede Zahl auf ihr (Issue #1124)",
         "unter **Alles** sind es die Bestände aller Portfolios, unter einer Ansicht die Positionen, die diese Ansicht hält"
       ]},
      # The currency and the rate fees and taxes are read at (ADR-0015, #1107, #1108,
      # #1198, #1199).
      {@handbook,
       says: [
         "**A trade across currencies is in one currency**",
         "at the trade's own rate",
         "never at the day's hub rate",
         "cost 1,007.50 USD, bring 1,196.25 USD and realise 188.75 USD",
         "151.00 EUR, the 957.00 EUR received less the 806.00 EUR paid",
         "in the trade's currency, a trade across currencies converting them at its own rate",
         "Each fee and tax is read in the currency of the cash account it was charged to",
         "an unconvertible cost is named by that currency",
         "A payment is read in the currency of the account it was credited to",
         "**A closed trade is in its sale's currency, whatever booked its lots**",
         "realise 188.75 USD — 151.00 EUR, the cash the two bookings moved",
         "its trade is **not convertible**",
         "apart from a sale with no rate on its close date",
         "is refused (issue #1199)"
       ]},
      {@handbook_de,
       says: [
         "**Ein Trade über Währungen hinweg steht in einer Währung**",
         "zum eigenen Kurs des Trades",
         "nie zum Hub-Kurs des Tages",
         "kosten 1.007,50 USD, bringen 1.196,25 USD und realisieren 188,75 USD",
         "151,00 EUR, die erhaltenen 957,00 EUR abzüglich der gezahlten 806,00 EUR",
         "in der Währung des Trades, bei einem Trade über Währungen hinweg zu seinem eigenen Kurs umgerechnet",
         "Jede Gebühr und jede Steuer wird in der Währung des Verrechnungskontos gelesen, dem sie belastet wurde",
         "unkonvertierbare Kosten werden nach dieser Währung benannt",
         "Eine Zahlung wird in der Währung des Kontos gelesen, dem sie gutgeschrieben wurde",
         "**Ein geschlossener Trade steht in der Währung seines Verkaufs, gleich wie seine Lots gebucht wurden**",
         "realisieren 188,75 USD — 151,00 EUR, das Geld, das die beiden Buchungen bewegt haben",
         "sein Trade steht **ohne Umrechnung**",
         "getrennt von einem Verkauf ohne Kurs an seinem Schlussdatum",
         "wird abgelehnt (Issue #1199)"
       ]},
      {@api,
       says: [
         "`computation_basis.fees_and_taxes`",
         "at its own stored `settlement_fx_rate` (fee ÷ rate, account units per one security unit)",
         "named by the cash account's currency",
         "a closed trade is in its sell's `currency_code` whatever booked its lots",
         "through its own stored legs, never a rate looked up",
         ~s(`unavailable_reason` `"missing_settlement_leg"`),
         "whose `by_reason` tells `missing_settlement_leg` from `no_rate`",
         "answers 422 on `currency_code`, naming both (issue #1199)"
       ]},
      {@api_de,
       says: [
         "`computation_basis.fees_and_taxes`",
         "zu seinem eigenen gespeicherten `settlement_fx_rate` (Gebühr ÷ Kurs, Kontoeinheiten je einer Wertpapiereinheit)",
         "nach der Währung des Verrechnungskontos benannt",
         "in der Währung ihres Verrechnungskontos gelesen",
         "steht ein geschlossener Trade im `currency_code` seines Verkaufs, gleich wie seine Lots gebucht wurden",
         "über seine eigenen gespeicherten Beine in diese Währung ein, nie über einen nachgeschlagenen Kurs",
         ~s(`unavailable_reason` `"missing_settlement_leg"`),
         "dessen `by_reason` `missing_settlement_leg` von `no_rate`",
         "antwortet 422 auf `currency_code` und nennt beide (Issue #1199)"
       ]},
      # The currency a deposit or a removal is read in (#1107).
      {@handbook, says: ["A flow is read in the currency of the cash account it was booked to"]},
      {@handbook_de,
       says: [
         "Ein Fluss wird in der Währung des Verrechnungskontos gelesen, auf das er gebucht wurde"
       ]},
      {@api,
       says: [
         "Each flow is read in its cash account's currency, never the booking's",
         "the cash the account was credited, and `computation_basis.currency` states the rule"
       ]},
      {@api_de,
       says: [
         "Jeder Fluss wird in der Währung seines Verrechnungskontos gelesen, nie in der der Buchung",
         "`computation_basis.currency` nennt die Regel (Issue #1107)"
       ]},
      # A return on no cost is undefined, not 0 (#1142).
      {@api,
       says: [
         ~s(reads `unrealized_pnl_pct` `null`, never `"0"`: a return on no cost is undefined),
         "`computation_basis.unrealized_pnl_pct` states the rule",
         ~s(**`annualized_return_reason`** `no_cost_basis` when the trade's `basis` is `"0"`),
         ~s(`realized_pnl_pct` `null`, never `"0"`: its `realized_pnl_abs`),
         "`computation_basis.realized_pnl_pct` and `computation_basis.unrealized_pnl_pct` state the rules",
         ~s(a holding whose `base_cost` is `"0"` reads `price_return_pct`, `currency_return_pct` and `total_return_base_pct` `null`),
         ~s(an open lot whose `base_cost` is `"0"` reads the decomposition's three percentages `null` too),
         "`computation_basis.decomposition_pct` states the rule"
       ]},
      {@api_de,
       says: [
         ~s(liest `unrealized_pnl_pct` `null`, nie `"0"`: Eine Rendite auf keine Kosten ist unbestimmt),
         "`computation_basis.unrealized_pnl_pct` der Antwort nennt die Regel",
         ~s(**`annualized_return_reason`** `no_cost_basis`, wenn `basis` des Trades `"0"` ist),
         ~s(`realized_pnl_pct` `null`, nie `"0"`: `realized_pnl_abs`),
         "`computation_basis.realized_pnl_pct` und `computation_basis.unrealized_pnl_pct` nennen die Regeln",
         ~s(liest ein Bestand mit `base_cost` `"0"` `price_return_pct`, `currency_return_pct` und `total_return_base_pct` `null`),
         ~s(liest ein offener Lot mit `base_cost` `"0"` die drei Prozentwerte der Zerlegung ebenfalls `null`),
         "`computation_basis.decomposition_pct` nennt die Regel"
       ]},
      {@handbook,
       says: [
         "**A trade on no cost has no return** (issue #1142)",
         ~s(the reason "No return: no cost basis" as its tooltip),
         ~s(reads "— no cost basis" where the percent stood),
         "Wealth's optional **P&L %** column for shares delivered in at no cost",
         "a holding with no price keeps the plain dash"
       ]},
      {@handbook_de,
       says: [
         "**Ein Trade ohne Kosten hat keine Rendite** (Issue #1142)",
         "Grund „Keine Rendite: keine Kostenbasis“ als Tooltip",
         "„— keine Kostenbasis“, wo die Prozentzahl stand",
         "die optionale Spalte **G&V %** im Vermögen für Stücke, die ohne Kosten eingeliefert wurden",
         "ein Bestand ohne Kurs behält den einfachen Strich"
       ]},
      # Returns, averages and totals over what is stored.
      {@handbook,
       says: [
         ~s(a security whose newest close is older shows "—" there),
         "sorts it last in either direction",
         "computed over the security's whole stored history",
         ~s("Not drawn: 200 closes needed, 120 closes stored."),
         "the same total on both tabs",
         ~s("1 of 2 depots, without Depot South"),
         "a security has one price for all its depots",
         "the benchmark's return over that row's slice",
         ~s("from 2026-11-28"),
         ~s("since 2026-11-28"),
         ~s("The selected view no longer exists — showing Everything.")
       ]},
      {@handbook_de,
       says: [
         "ein Wertpapier, dessen neuester Schlusskurs älter ist, zeigt dort „—“",
         "steht es in beiden Richtungen zuletzt",
         "über die ganze gespeicherte Historie berechnet",
         "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“",
         "auf beiden Reitern dieselbe Summe",
         "„1 von 2 Depots, ohne Depot Süd“",
         "ein Wertpapier hat einen Preis für alle seine Depots",
         "die Rendite der Benchmark über den Abschnitt dieser Zeile",
         "„ab 28.11.2026“",
         "„seit 28.11.2026“",
         "„Die gewählte Ansicht existiert nicht mehr — es wird Alles angezeigt.“"
       ]},
      # The history's sums, the cost line in the chart and where Wealth's table starts.
      {@handbook,
       says: [
         "*1 transfer across two currencies not summed*",
         "the average cost the security's **Holdings** tab states",
         "starts at the *Opening value* card's figure",
         "booked in one currency — the trade's, its cash account's and its security's"
       ]},
      {@handbook_de,
       says: [
         "*1 Umbuchung über zwei Währungen nicht summiert*",
         "die Durchschnittskosten, die der Reiter **Bestände** des Wertpapiers nennt",
         "die erste Zeile beginnt also beim Betrag der Karte *Anfangswert*",
         "in einer Währung gebucht ist — der des Trades, seines Verrechnungskontos und seines Wertpapiers"
       ]},
      {@api, says: ["a `settlement_amount` exempts only a cross-currency trade"]},
      {@api_de, says: ["nimmt ein `settlement_amount` nur einen Trade über Währungen hinweg aus"]}
    ])
  end

  # User story:
  # As the operator and the agent asking why a security is named as a problem,
  # or why it has no price,
  # I want the sources, the bond figures and each data-quality rule described with
  # its bounds and what clears it,
  # so that I correct the booking, the quote or the class that is wrong.
  test "the docs state what a quote, a bond and a data-quality finding rest on" do
    DocsHandbook.states!([
      # Which source serves which security, and where a logo comes from.
      {@handbook,
       says: [
         "Portfolio Performance search can provide symbols for some bonds and leveraged products",
         "Yahoo remains usable when a suitable symbol exists",
         "Ariva is not used as a quote adapter",
         "Bundesbank is relevant for German federal securities and yield data, not a general ISIN quote provider",
         "No API-key-based providers",
         "No new bond or leveraged-product quote adapter is implemented in this batch",
         "Logo discovery runs through a single background queue",
         "logo candidates on startup",
         "triggered after imports",
         "ETF logo discovery tries known issuer names before the individual fund name",
         "Government bonds use the `government_bond` asset class for ISIN country flag fallbacks"
       ]},
      # The sync stops at a manual feed and refuses another currency (#1410, #1411, #1415).
      {@handbook,
       says: [
         "|implausible_quote|currency_mismatch|asset_class_outside_set`",
         "A quote feed of *Manual* or *None* stops the sync",
         "An answer in another currency is refused",
         "(`GBp`) is refused for a security in pounds (`GBP`)",
         "Missing FX · Currency mismatch",
         "2 held securities whose provider reports another currency than their own"
       ]},
      {@handbook_de,
       says: [
         "|implausible_quote|currency_mismatch|asset_class_outside_set`",
         "Eine Kursquelle *Manuell* oder *Keine* hält die Synchronisierung an",
         "Eine Antwort in einer anderen Währung wird abgelehnt",
         "Kein Wechselkurs · Währung abweichend",
         "2 gehaltene Wertpapiere, deren Anbieter eine andere Währung meldet als ihre eigene"
       ]},
      {@api,
       says: [
         "skipped with `manual_feed`",
         "`reason` `currency_mismatch`",
         "`currency_mismatch` — issue #1415",
         "`provider_currency_at` (ISO 8601"
       ]},
      {@api_de,
       says: [
         "mit `manual_feed` übersprungen",
         "`reason` `currency_mismatch`",
         "`currency_mismatch` — Issue #1415"
       ]},
      {@deployment, says: ["**The quote sync stops at a Manual feed** (#1410"]},
      {@deployment_de,
       says: ["**Die Kurssynchronisierung hält bei einer manuellen Kursquelle an** (#1410"]},
      # Bonds: master data, both yields and the two scales (ADR-0052).
      {@handbook,
       says: [
         "### Bonds: master data and key metrics (ADR-0052)",
         "a hundredth of its face amount",
         "the nominal held is quantity × 100",
         "current yield** = coupon ÷ price",
         "(coupon + (100 − price) ÷ remaining term in years) ÷ price",
         "in years of 365 days",
         "Accrued interest, fees and taxes are not included",
         "20 to 500 times a booked price per unit",
         "bonds **priced on two scales**",
         "**No yield from a price per unit.**"
       ]},
      {@handbook_de,
       says: [
         "### Anleihen: Stammdaten und Kennzahlen (ADR-0052)",
         "ein Hundertstel des Nominals",
         "das Nominal im Bestand ist Stück × 100",
         "laufende Rendite** = Kupon ÷ Kurs",
         "(Kupon + (100 − Kurs) ÷ Restlaufzeit in Jahren) ÷ Kurs",
         "in Jahren zu 365 Tagen",
         "Stückzinsen, Gebühren und Steuern sind nicht enthalten",
         "20- bis 500-Fache eines gebuchten Preises je Stück",
         "**auf zwei Skalen bepreist**",
         "**Keine Rendite aus einem Preis je Stück.**"
       ]},
      {@api,
       says: [
         "### Bonds: master data and the bond reading (ADR-0052)",
         "`coupon_frequency`",
         "`face_value_currency_code`",
         "**quantity × 100**",
         "Every metric carries its own `computation_basis`",
         "a latest quote 20 to 500 times a booked price per unit",
         "`null` with `price_on_unit_scale: true`",
         "each a ratio rounded half up at scale 6",
         "`coupon_rate` and `face_value` keep 6 decimal places",
         "a bond's `coupon_rate` and `face_value` (6)"
       ]},
      {@api_de,
       says: [
         "### Anleihen: Stammdaten und Anleihe-Lesung (ADR-0052)",
         "`coupon_frequency`",
         "`face_value_currency_code`",
         "**Stück × 100**",
         "Jede Kennzahl trägt ihre eigene `computation_basis`",
         "ein letzter Kurs vom 20- bis 500-Fachen eines gebuchten Preises je Stück",
         "`null` mit `price_on_unit_scale: true`",
         "jeweils eine Verhältniszahl, kaufmännisch auf sechs Nachkommastellen gerundet",
         "`coupon_rate` und `face_value` halten 6 Nachkommastellen",
         "`coupon_rate` und `face_value` einer Anleihe (6)"
       ]},
      # The two scales the other way round, and which securities are read (#1068).
      {@handbook,
       says: [
         "The **reverse case** is named too (issue #1068)",
         "a latest quote 1/500 to 1/20 of a booked price per unit",
         "**Which securities the guard reads.**",
         "shows **no** asset class (none set, none inferred) and carries bond master data: a maturity or a coupon",
         "set its class to Bond (or Government bond)",
         "The security's own Overview names it too",
         "marked *no asset class*",
         "one held bond priced on two scales",
         "is catalog-wide on purpose",
         ~s("TurboCall" or "CallOS", is not recognised)
       ]},
      {@handbook_de,
       says: [
         "Auch der **umgekehrte Fall** wird genannt (Issue #1068)",
         "ein letzter Kurs von 1/500 bis 1/20 eines gebuchten Preises je Stück",
         "**Welche Wertpapiere der Wächter liest.**",
         "wenn es **keine** Anlageklasse zeigt (keine gesetzte, keine abgeleitete) und Anleihe-Stammdaten trägt",
         "muss auf Anleihe (oder Staatsanleihe) gesetzt werden",
         "Wertpapiers nennt ihn ebenfalls",
         "*ohne Anlageklasse* markiert",
         "eine Anleihe auf zwei Skalen bepreist",
         "umfasst mit Absicht den ganzen Katalog",
         "„TurboCall“ oder „CallOS“, wird nicht erkannt"
       ]},
      {@api,
       says: [
         "`two_scales` — issue #1068",
         ~s(`direction: "forward"`),
         ~s[`direction: "reverse"` (issue #1068) — a latest quote 1/500 to 1/20],
         "has **no** asset class, stored or inferred",
         "and itself at most 5"
       ]},
      {@api_de,
       says: [
         "`two_scales` — Issue #1068",
         ~s(`direction: "forward"`),
         ~s[`direction: "reverse"` (Issue #1068) — ein letzter Kurs von 1/500 bis 1/20],
         "**keine** Anlageklasse hat, weder gespeichert noch abgeleitet",
         "und selbst höchstens 5"
       ]},
      # A quote that does not match the bookings (#1101), held or not (#1414).
      {@handbook,
       says: [
         "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
         "#### A quote that does not match the bookings (issue #1101)",
         "or the latest within 7 days before it",
         "below half or above twice the booking's price per unit",
         "A booking at a price of 0",
         "record the split",
         "booked per piece",
         "is not counted again",
         "2 held securities whose quotes do not match their bookings",
         "a problem for negative holdings, for two scales and for quotes that do not match their bookings",
         "What clears it."
       ]},
      {@handbook_de,
       says: [
         "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
         "#### Ein Kurs, der nicht zu den Buchungen passt (Issue #1101)",
         "oder der letzte innerhalb von 7 Tagen davor",
         "unter der Hälfte oder über dem Doppelten des Preises je Stück der Buchung",
         "Eine Buchung zum Preis 0",
         "den Split erfassen",
         "je Stück gebucht",
         "wird hier nicht noch einmal gezählt",
         "2 gehaltene Wertpapiere, deren Kurse nicht zu ihren Buchungen passen",
         "Problem für negative Bestände, für zwei Skalen und für Kurse, die nicht zu ihren Buchungen passen",
         "Was ihn aufhebt."
       ]},
      {@api, says: ["`implausible_quote` — issue #1101", "the envelope adds `findings`"]},
      {@api_de, says: ["`implausible_quote` — Issue #1101", "ergänzt der Umschlag `findings`"]},
      {@handbook,
       says: [
         "compared with its own bookings, held or not (issue #1414)",
         "split-adjusted backwards after the sale",
         "A benchmark is left out, and a retired security unless it is held",
         "`?dq=implausible_quote&holding=held`"
       ]},
      {@handbook_de,
       says: [
         "mit seinen eigenen Buchungen verglichen, gehalten oder nicht (Issue #1414)",
         "nach dem Verkauf rückwirkend um einen Split bereinigt",
         "Eine Benchmark bleibt außen vor, ein stillgelegtes Wertpapier, solange es nicht gehalten ist",
         "`?dq=implausible_quote&holding=held`"
       ]},
      {@api,
       says: [
         "every security, **held or not** (issue #1414)",
         "`held` (`true` or `false`",
         "`holding_status=held`"
       ]},
      {@api_de,
       says: [
         "jedes Wertpapier, **gehalten oder nicht** (Issue #1414)",
         "`held` (`true` oder `false`",
         "`holding_status=held`"
       ]},
      # An asset class that is none of the classes (#1494).
      {@handbook,
       says: [
         "*Asset class outside the set* (issue #1494)",
         "one held security whose stored asset class is none of the classes — the allocation by asset class files it under no class"
       ]},
      {@handbook_de,
       says: [
         "*Anlageklasse außerhalb der Liste* (Issue #1494)",
         "ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine der Klassen ist — die Aufteilung nach Anlageklasse ordnet es keiner Klasse zu"
       ]},
      {@api,
       says: ["`asset_class_outside_set` — issue #1494", "the envelope adds `note` and `remedy`"]},
      {@api_de,
       says: [
         "`asset_class_outside_set` — Issue #1494",
         "ergänzt der Umschlag `note` und `remedy`"
       ]}
    ])
  end

  # User story:
  # As an operator steering by targets, and the agent that writes them,
  # I want to read what a plan sums to, what a save writes, whose the cash target
  # is and what an upgrade moved,
  # so that a drift on the screen is one I can work out by hand.
  test "the docs state what a target plan, its cash and its drift mean" do
    DocsHandbook.states!([
      # What a cash account is for.
      {@api,
       says: [
         "The optional `liquidity_role` (default `free_cash`) classifies the account",
         "Only `free_cash` accounts with a non-negative balance contribute to the valuation's deployable cash and its `cash_quote`"
       ]},
      {@api_de,
       says: ["Das optionale `liquidity_role` (Standard `free_cash`) klassifiziert das Konto"]},
      {@handbook,
       says: [
         "the labeled per-account **liquidity role** selector (free cash, credit line, reserve)"
       ],
       gone: ["Still planned: a per-account flag"]},
      # The cash target and the allocation's cash row.
      {@api,
       says: [
         "A body without `cash_target_weight`, a misspelt key included, clears nothing",
         "The response carries a `cash` object",
         "**plus the deployable cash** (`free_cash` accounts with a non-negative balance)"
       ]},
      {@api_de,
       says: [
         "Ein Body ohne `cash_target_weight`, auch mit falsch geschriebenem Schlüssel, löscht nichts"
       ]},
      # The cash target is the view's own (#1531).
      {@targets,
       says: [
         "**Cash target of the view** (*Cash-Ziel der Ansicht*)",
         "its own **Save cash target**",
         "**Save plan** writes the category and position targets and never the cash target",
         "The view's cash target stays and keeps steering: the Wealth page then shows the cash row with its target and drift and no category targets",
         "falls back to actual-only only when the view has no cash target either",
         "the scope loses its category targets, and the view's cash target stays",
         "Set the cash target in the row **Cash target of the view**"
       ],
       gone: ["is locked while a version is edited"]},
      {@targets_de,
       says: [
         "mit eigenem **Cash-Ziel speichern**",
         "**Plan speichern** schreibt die Kategorie- und Positionsziele und nie das Cash-Ziel",
         "Das Cash-Ziel der Ansicht bleibt und steuert weiter: Die Vermögensseite zeigt dann die Cash-Zeile mit Soll und Drift und keine Kategorieziele",
         "fällt sie nur dann auf nur IST zurück, wenn die Ansicht auch kein Cash-Ziel hat",
         "der Geltungsbereich verliert seine Kategorieziele, und das Cash-Ziel der Ansicht bleibt",
         "Setze das Cash-Ziel in der Zeile **Cash-Ziel der Ansicht**"
       ],
       gone: ["ist aber gesperrt, solange eine Version bearbeitet wird"]},
      # What a copy and a delete take along (#1135).
      {@handbook,
       under: "#### Plan versions: duplicate, draft, activate",
       says: [
         "copies the current plan (its category and position target weights; the cash target is the view's and is not copied)",
         "removes just that version, with its category and position targets"
       ]},
      {@handbook_de,
       under: "#### Plan-Versionen: duplizieren, Entwurf, aktivieren",
       says: [
         "kopiert den aktuellen Plan (seine Kategorie- und Positionsgewichte; das Cash-Ziel gehört der Ansicht und wird nicht kopiert)",
         "entfernt bei einem Entwurf oder archivierten Plan nur diese Version samt ihrer Kategorie- und Positionsziele"
       ]},
      # What a plan sums to, and what a save writes and clears (ADR-0030, ADR-0040).
      {@targets,
       says: [
         "#### What a plan sums to",
         "else its own weight, where one is stored, an explicit 0 % included",
         "else the sum of its children's targets, where at least one child has one",
         "The plan's sum is the sum of the top-level categories' targets plus the view's cash target",
         "t × (1 − c) / (S − c)",
         "a position target on a security filed in no category is compared as stored",
         "| Core 60, Satellite blank over 25 and 15 |",
         "#### What a save writes and clears",
         "A blank category field that the form carried clears its stored row",
         ~s("No changes to save."),
         ~s("Saving replaces this plan with the copy: 3 stored rows are removed."),
         "deletes the version the screen shows",
         "A built-in tree has no plan editor"
       ],
       gone: ["resolved by saving here", "highlighted when Z is not 100%"]},
      {@targets_de,
       says: [
         "#### Worauf ein Plan summiert",
         "sonst ihr eigenes Gewicht, wo eines gespeichert ist, ein ausdrückliches 0 % eingeschlossen",
         "sonst die Summe der Ziele ihrer Unterkategorien, wo mindestens eine davon eines hat",
         "Die Summe des Plans ist die Summe der Ziele der Kategorien der obersten Ebene plus das Cash-Ziel der Ansicht",
         "t × (1 − c) / (S − c)",
         "ein Positionsziel auf einem Wertpapier, das in keiner Kategorie liegt, wird wie gespeichert verglichen",
         "| Core 60, Satellite leer über 25 und 15 |",
         "#### Was ein Speichern schreibt und löscht",
         "Ein leeres Kategoriefeld, das das Formular trug, löscht seine gespeicherte Zeile",
         "„Keine Änderungen zu speichern.“",
         "„Speichern ersetzt diesen Plan durch die Kopie: 3 gespeicherte Zeilen werden entfernt.“",
         "löscht die Version, die der Bildschirm zeigt",
         "Ein vordefinierter Baum hat keinen Plan-Editor"
       ],
       gone: ["durch das Speichern hier erledigt", "hervorgehoben, wenn Z nicht 100 %"]},
      {"docs/handbook/wealth.md",
       says: [
         "*subcategories Σ 40% (no own weight)*",
         "A view with a cash target is never actual-only",
         ~s["A target plan on a built-in tree is written over the API or by the agent (portfolixir.targets.set)."],
         "target × (1 − cash target) / (sum − cash target)"
       ],
       gone: ["targets deeper in the tree"]},
      {"docs/de/handbook/wealth.md",
       says: [
         "*Unterkategorien Σ 40% (kein eigenes Gewicht)*",
         "Eine Ansicht mit Cash-Ziel ist nie nur IST",
         "„Ein Soll-Plan auf einem vordefinierten Baum wird über die API oder vom Agenten geschrieben (portfolixir.targets.set).“",
         "Ziel × (1 − Cash-Ziel) / (Summe − Cash-Ziel)"
       ],
       gone: ["Ziele tiefer im Baum"]},
      {"docs/handbook/overview-and-dashboards.md",
       says: ["allocation drift is at least **±5 percentage points**"], gone: ["drift exceeds"]},
      {"docs/de/handbook/overview-and-dashboards.md",
       says: ["mindestens **±5 Prozentpunkte** beträgt"],
       gone: ["**±5 Prozentpunkte** überschreitet"]},
      {@api,
       says: [
         ~s[`target_source` (`"positions"`, `"own"`, `"children"` or `null`)],
         "`has_target` (boolean)",
         "`drift_weight` and `drift_value` are `null` where `has_target` is `false`",
         "`target_weight × (1 − cash target) / (top_level_target_sum − cash target)`",
         ~s(`target_weight` `"0.3"`, `drift_target_weight` `"0.48"` and `drift_weight` `"-0.18"`),
         "**The two doors (ADR-0030, amendment of 2026-12-05).**",
         "An entry write applies none of the plan editor's save rules",
         "`DELETE /api/v1/portfolios/:portfolio_id/targets/:category_id`"
       ],
       gone: [
         "which explains a `0` `top_level_target_sum`",
         "or `0` when unset; see the cash-target"
       ]},
      {@api_de,
       says: [
         ~s[`target_source` (`"positions"`, `"own"`, `"children"` oder `null`)],
         "`has_target` (Boolean)",
         "`drift_weight` und `drift_value` sind `null`, wo `has_target` `false` ist",
         "`target_weight × (1 − Cash-Ziel) / (top_level_target_sum − Cash-Ziel)`",
         ~s(`target_weight` `"0.3"`, `drift_target_weight` `"0.48"` und `drift_weight` `"-0.18"`),
         "**Die zwei Türen (ADR-0030, Ergänzung vom 2026-12-05).**",
         "Ein Eintrag wendet keine der Speicherregeln des Plan-Editors an",
         "`unallocated_remainder`"
       ],
       gone: ["die eine `top_level_target_sum` von `0` über"]},
      {@deployment,
       says: [
         "**The plan editor's save follows stated rules** (#1520, #1521, #1533, #1532",
         "`child_target_sum` counts a blank child over targeted grandchildren",
         "applies none of these rules"
       ]},
      {@deployment_de,
       says: [
         "**Das Speichern im Plan-Editor folgt festen Regeln** (Issues #1520, #1521, #1533 und #1532",
         "`child_target_sum` zählt eine leere Unterkategorie über Enkeln mit Ziel mit",
         "wendet keine dieser Regeln an"
       ]},
      # Cash in the allocation by currency (#407).
      {@handbook,
       says: [
         "**Currency allocation: cash by currency.**",
         "each cash account's balance is attributed to its own currency bucket",
         "The asset-class view is unaffected"
       ]},
      {@api,
       says: [
         "In that case `cash.distributed` is `true` and consumers should omit the separate cash row",
         "(except for the currency classification, where cash is distributed into categories and the cash target is not added)"
       ]},
      {@handbook_de,
       says: [
         "**Währungsallokation: Cash nach Währung.**",
         "wird das Cash jedes Geldkontos seiner eigenen Währungskategorie zugeordnet"
       ]},
      {@api_de,
       says: [
         "in diesem Fall ist `cash.distributed` `true` und Konsumenten sollten die separate Cash-Zeile weglassen"
       ]},
      # Which edits of the tree compute the figures again (#1110).
      {@handbook,
       says: [
         "The figures follow the tree as you edit it (issue #1110)",
         "creating or deleting a category, assigning, unassigning or moving a security, or moving a category under another parent computes them again",
         "Searching the tree or switching **Current positions only** narrows the rows and computes nothing"
       ]},
      {@handbook_de,
       says: [
         "Die Zahlen folgen dem Baum, während Sie ihn bearbeiten (Issue #1110)",
         "eine Kategorie anlegen oder löschen, ein Wertpapier zuordnen, die Zuordnung aufheben oder es verschieben, oder eine Kategorie unter eine andere verschieben, berechnet sie neu",
         "Die Suche im Baum und der Schalter **Nur aktuelle Positionen** grenzen die Zeilen ein und berechnen nichts"
       ]},
      {@handbook,
       says: [
         "Not moved: “Leverage products” groups asset classes and is none itself. Pick one of its classes: Warrant, Knock-out product, Factor certificate."
       ]},
      {@handbook_de,
       says: [
         "Nicht verschoben: „Hebelprodukte“ fasst Anlageklassen zusammen und ist selbst keine. Eine ihrer Klassen wählen: Optionsschein, Knock-out-Produkt, Faktor-Zertifikat."
       ]},
      # The upgrade notes: the plan figures that move with one sum (#1484).
      {@deployment,
       says: [
         "**A target plan has one sum, and the cash target is a share of the whole** (#1484, from the release that carries Sprint 37 on)",
         "there is no migration",
         "**A blank parent over targeted children.**",
         "where it read 60 % with drifts of −40.0, −16.7 and −10.0 pp",
         "**A plan short of 100 % with a cash target.**",
         "target × (1 − cash target) / (sum − cash target)",
         "where it read +3.3 pp on Core and −3.3 pp on cash",
         "**A cash target alone.**",
         "8 % held against 5 % reads +3.0 pp, where it read −92.0 pp",
         "A category at any level without a weight of its own counts with the sum of its children's targets",
         "Below the top level the plan's sum stays as it was, and the category itself gains a target, a drift and rebalancing hints",
         "`drift_basis` reads `full_plan` for such a plan, where it read `allocated_portion`",
         "A plan in which no category without a weight of its own has a targeted child reads as before where it sums to 100 %, and where it is short of 100 % without a cash target",
         "The position targets read with `min_drift=` (`portfolixir.targets.list_positions`) serves the same `drift_target_weight` beside each row's `drift_weight`",
         "`target_source`",
         "computed again under version 6 (`policy_findings`)"
       ],
       gone: [
         "A top-level category without a weight of its own counts",
         "Eine Kategorie der obersten Ebene ohne eigenes Gewicht zählt"
       ]},
      {@deployment_de,
       says: [
         "**Ein SOLL-Plan hat eine Summe, und das Cash-Ziel ist ein Anteil am Ganzen** (#1484, ab dem Release mit Sprint 37)",
         "es gibt keine Migration",
         "**Eine leere Oberkategorie über Kategorien mit Ziel.**",
         "wo es 60 % mit Abweichungen von −40,0, −16,7 und −10,0 pp zeigte",
         "**Ein Plan unter 100 % mit Cash-Ziel.**",
         "Ziel × (1 − Cash-Ziel) / (Summe − Cash-Ziel)",
         "wo es +3,3 pp bei Core und −3,3 pp bei Cash zeigte",
         "**Ein Cash-Ziel allein.**",
         "8 % gehalten gegen 5 % zeigt +3,0 pp, wo es −92,0 pp zeigte",
         "Eine Kategorie auf jeder Ebene ohne eigenes Gewicht zählt mit der Summe der Ziele ihrer Unterkategorien",
         "Unterhalb der obersten Ebene bleibt die Summe des Plans, wie sie war, und die Kategorie selbst erhält ein Ziel, eine Abweichung und Rebalancing-Hinweise",
         "`drift_basis` zeigt für einen solchen Plan `full_plan`, wo es `allocated_portion` zeigte",
         "Ein Plan, in dem keine Kategorie ohne eigenes Gewicht eine Unterkategorie mit Ziel hat, liest sich wie zuvor, wo er 100 % ergibt und wo er unter 100 % ohne Cash-Ziel liegt",
         "Die Positionsziele mit `min_drift=` (`portfolixir.targets.list_positions`) liefern dasselbe `drift_target_weight` neben dem `drift_weight` jeder Zeile",
         "`target_source`",
         "werden unter Version 6 neu berechnet (`policy_findings`)"
       ],
       gone: [
         "A top-level category without a weight of its own counts",
         "Eine Kategorie der obersten Ebene ohne eigenes Gewicht zählt"
       ]},
      # The upgrade notes: no target, no drift, and 0 % is a target (#1518, #1519).
      {@deployment,
       says: [
         "**A row without a target has no drift, and a target of 0 % is a target** (#1518, #1519; ADR-0023, amendment of 2026-12-05",
         "`has_target` on every category row and on the cash row",
         "`drift_weight` and `drift_value` are null",
         "An agent that summed drifts over all rows reads null where it read the row's weight",
         "no `rebalance_quantity`",
         "prints a dash for its target and its drift",
         "8 % held against a stored 0 % reads +8.0 pp"
       ]},
      {@deployment_de,
       says: [
         "**Eine Zeile ohne Ziel hat keine Abweichung, und ein Ziel von 0 % ist ein Ziel** (#1518, #1519; ADR-0023, Ergänzung vom 2026-12-05",
         "`has_target` auf jeder Kategoriezeile und auf der Cash-Zeile",
         "sind `drift_weight` und `drift_value` null",
         "Ein Agent, der Abweichungen über alle Zeilen summiert hat, liest null, wo er das Gewicht der Zeile las",
         "kein `rebalance_quantity`",
         "einen Strich für ihr Ziel und ihre Abweichung",
         "8 % gehalten gegen gespeicherte 0 % zeigt +8,0 pp"
       ]},
      # The upgrade notes: the cash target is the view's (#1531).
      {@deployment,
       says: [
         "**The cash target is the view's, not a plan version's** (#1531; ADR-0027, note of 2026-12-05",
         "no longer carry `cash_target_weight`",
         "`GET /api/v1/portfolios/:portfolio_id/cash_target`",
         "A copy of a plan carries no cash target",
         ~s("Cash target of the view"),
         ~s("Save plan" no longer writes it),
         ~s("Delete plan" leaves the view's cash target, which keeps steering),
         "Nothing stored changes"
       ]},
      {@deployment_de,
       says: [
         "**Das Cash-Ziel gehört der Ansicht, nicht einer Planversion** (#1531; ADR-0027, Notiz vom 2026-12-05",
         "tragen kein `cash_target_weight` mehr",
         "`GET /api/v1/portfolios/:portfolio_id/cash_target`",
         "Eine Kopie eines Plans trägt kein Cash-Ziel",
         "„Cash-Ziel der Ansicht“",
         "„Plan speichern“ schreibt es nicht mehr",
         "„Plan löschen“ lässt das Cash-Ziel der Ansicht stehen, und es steuert weiter",
         "Nichts Gespeichertes ändert sich"
       ]}
    ])
  end

  # User story:
  # As the operator who renamed or merged an account or a security,
  # I want the docs to say what freezes, which names still find it and what a
  # merge keeps,
  # so that a refusal or a changed figure is expected, not a surprise.
  test "the docs state what a rename, a freeze and a merge do" do
    DocsHandbook.states!([
      # What freezes once it is referenced (ADR-0050 §11).
      {@api,
       says: [
         "`currency_code` **freezes** once it has a transaction or a quote",
         "`currency_code` **freezes** once a transaction references the account",
         "is frozen once referenced (1 securities account, 12 transactions)"
       ]},
      {@api_de,
       says: [
         "**friert ein**, sobald es eine Transaktion oder einen Kurs hat",
         "**friert ein**, sobald eine Transaktion über eines ihrer beiden Konten",
         "is frozen once referenced (1 securities account, 12 transactions)"
       ]},
      {@handbook,
       says: [
         "### Identity fields that freeze (ADR-0050 §11)",
         "**Merge online fields** and **Update existing**",
         "**Currency and binding freeze once referenced**"
       ]},
      {@handbook_de,
       says: [
         "### Identitätsfelder, die einfrieren (ADR-0050 §11)",
         "**Online-Felder übernehmen** und **Vorhandenes aktualisieren**",
         "**Währung und Bindung frieren ein, sobald verwiesen**"
       ]},
      # Names, former names and the remembered mapping (ADR-0050 §4, §10).
      {@handbook,
       says: [
         "**Names and former names** (ADR-0050 §4)",
         "keeps its previous name as a **former name**",
         "**Accounts are found by name, then by former name.**",
         "a re-export that changed inside Portfolio Performance",
         "A name two accounts carry is prefilled with nothing",
         "**remembers** the mapping by default",
         "the name becomes a former name of that account, which an import maps by itself once a booking under the name has been imported",
         "A prefill you leave as it is remembers nothing",
         "remembering **moves** it",
         "the choice holds for this import only",
         "merged or deleted before you confirm",
         "the upgrade replays the renames the audit journal holds"
       ]},
      {@handbook_de,
       says: [
         "**Namen und frühere Namen** (ADR-0050 §4)",
         "behält seinen bisherigen Namen als **früheren Namen**",
         "**Konten werden über den Namen gefunden, dann über einen früheren Namen.**",
         "ein Export, der sich in Portfolio Performance verändert hat",
         "Ein Name, den zwei Konten tragen, wird mit nichts vorbelegt",
         "wird die Zuordnung standardmäßig **gemerkt**",
         "Der Name wird früherer Name dieses Kontos, den ein Import selbst zuordnet, sobald eine Buchung unter dem Namen importiert ist",
         "Eine unveränderte Vorbelegung merkt nichts",
         "**verschiebt** das Merken ihn",
         "gilt die Wahl nur für diesen Import",
         "vor dem Bestätigen zusammengeführt oder gelöscht",
         "das Update spielt die Umbenennungen nach, die das Audit-Journal hält"
       ]},
      {@api,
       says: [
         "`former_names`",
         "`DELETE /api/v1/cash_accounts/:id/former_names?name=`",
         "`DELETE /api/v1/securities_accounts/:id/former_names?name=`",
         "An import that still names '\\<name>' will then create a new account.",
         "the previous name is not kept: an import naming it books to that other account",
         "answers `422` with `errors.name`",
         "resolves a file's account name by the live name first, then by the former names"
       ]},
      {@api_de,
       says: [
         "`former_names`",
         "`DELETE /api/v1/cash_accounts/:id/former_names?name=`",
         "`DELETE /api/v1/securities_accounts/:id/former_names?name=`",
         "Ein Import, der '\\<name>' noch nennt, legt dann ein neues Konto an.",
         "wird der bisherige Name nicht behalten: Ein Import, der ihn nennt, bucht auf jenes andere Konto",
         "antwortet `422` mit `errors.name`",
         "löst den Kontonamen einer Datei zuerst über den aktuellen Namen auf, dann über die früheren Namen"
       ]},
      # The security merge, and what the import preview's rows say.
      {@handbook,
       says: [
         "**Merge into…** in the duplicate's row menu",
         "the first step searches the security to keep",
         "neither is preselected",
         "stays disabled, with the missing choice named beside it",
         "**Merge the other way**",
         "its overview line names the former ISIN and the merge",
         "**already imported**",
         "*nothing to create*",
         "**Remember this mapping**",
         "Two accounts of the same name are told apart",
         "stays in the list, disabled, with the reason",
         "grouped by the check that skipped it",
         "that balance absorbs its amount"
       ],
       gone: ["the dialog on the securities page follows"]},
      {@handbook_de,
       says: [
         "**Zusammenführen in…** im Zeilenmenü des Duplikats",
         "sucht der erste Schritt das Wertpapier, das bleibt",
         "keine ist vorausgewählt",
         "bleibt gesperrt, die fehlende Wahl daneben genannt",
         "**Andersherum zusammenführen**",
         "seine Übersichtszeile nennt die frühere ISIN und die Zusammenführung",
         "**bereits importiert**",
         "*nichts anzulegen*",
         "**Zuordnung merken**",
         "Zwei Konten gleichen Namens werden in der Liste durch das unterschieden",
         "bleibt in der Liste, gesperrt, mit dem Grund",
         "gruppiert nach der Prüfung, die ihn übersprungen hat",
         "dieser Stand nimmt ihren Betrag auf"
       ],
       gone: ["der Dialog auf der Wertpapierseite folgt"]},
      {@api,
       gone: ["merge dialog on the securities page follows", "The import page never moves"]},
      {@api_de,
       gone: ["auf der Wertpapierseite folgt im selben Batch", "Vorschau kann das noch nicht"]},
      # What a merge's preview counts.
      {@handbook,
       says: [
         "shares transferred in from a third depot carry the cost they had there",
         "a booking dated after today is not in the figure until its date",
         "changes the position by -6 shares, not -3"
       ]},
      {@handbook_de,
       says: [
         "Anteile, die aus einem dritten Depot umgebucht wurden, tragen den Einstand, den sie dort hatten",
         "eine Buchung mit Datum nach heute steht erst ab ihrem Datum in der Zahl",
         "ändert die Position um -6 Stück, nicht um -3"
       ]},
      {@api,
       says: [
         "every booking of the security in the portfolio, in every depot",
         "a third depot's booking of an affected security",
         "`quantity_change` is what `GET /api/v1/portfolios/:id/holdings` moves by",
         "`boundary_removed` — a collapsed buy, sell or cash transfer with exactly one leg in the view `view_id`",
         "every `removed` and `boundary_removed` entry first, then every `absorbed` one"
       ]},
      {@api_de,
       says: [
         "jede Buchung des Wertpapiers im Portfolio, in jedem Depot",
         "eine Buchung eines dritten Depots an einem betroffenen Wertpapier",
         "`quantity_change`, um wie viel sich `GET /api/v1/portfolios/:id/holdings` bewegt",
         "`boundary_removed` — ein entfernter Kauf, Verkauf oder eine entfernte Umbuchung mit genau einem Bein in der Sicht `view_id`",
         "jeder Eintrag `removed` und `boundary_removed` zuerst, dann jeder `absorbed`"
       ]},
      # What a merge record holds (#1159).
      {@api,
       says: [
         "`identity_choice` and `isin_changed_on` only where the merge made that choice, both securities carrying an ISIN, and `null` otherwise, whatever the request sent",
         "a security merge's `identity_choice` and `isin_changed_on` only where it made that choice (a record written by an earlier version may hold them as sent)"
       ]},
      {@api_de,
       says: [
         "`identity_choice` und `isin_changed_on` nur, wo die Zusammenführung diese Wahl getroffen hat, weil beide Wertpapiere eine ISIN trugen, sonst `null`, was die Anfrage auch schickte",
         "bei einer Wertpapier-Zusammenführung `identity_choice` und `isin_changed_on` nur, wo sie diese Wahl getroffen hat (ein Protokoll einer früheren Version kann sie tragen, wie sie geschickt wurden)"
       ]},
      {@api,
       says: [
         "the names appended, the choice, `null` where the preview listed no `key_equal_pairs` —",
         "the rounding differences and the choice, `null` where the preview listed no `key_equal_pairs`)",
         "and the choices — `collapse_key_equal` only where the preview listed `key_equal_pairs`, `identity_choice`",
         "operator's choices as given — `collapse_key_equal` only where the merge had key-equal pairs, a security merge's"
       ]},
      {@api_de,
       says: [
         "die angehängten Namen, die Wahl, `null`, wo die Vorschau keine `key_equal_pairs` nannte —",
         "die Rundungsdifferenzen und die Wahl, `null`, wo die Vorschau keine `key_equal_pairs` nannte)",
         "und die Wahlen — `collapse_key_equal` nur, wo die Vorschau `key_equal_pairs` nannte, `identity_choice`",
         "Wahl des Operators, wie gegeben — `collapse_key_equal` nur, wo die Zusammenführung gleiche Buchungspaare hatte, bei einer Wertpapier-Zusammenführung"
       ]},
      # The rounding of a split has no bound (ADR-0050, amendment of 2026-10-08).
      {@api,
       says: [
         "`rounding_differences` lists, per position and split date, each split of an affected security where the combined position rounded once differs, at the end of the split's day, from the two positions rounded apart, with both quantities and their difference — expected and never a refusal, and held to no bound per split: where splits compound, a difference one split leaves is scaled by the next (ADR-0050, amendment of 2026-10-08);"
       ],
       gone: ["by a unit of the volume scale"]},
      {@api_de,
       says: [
         "`rounding_differences` nennt je Position und Split-Datum jeden Split eines betroffenen Wertpapiers, bei dem die gemeinsam einmal gerundete Position am Ende des Split-Tags von den zwei getrennt gerundeten abweicht, mit beiden Stückzahlen und ihrer Differenz — erwartet und nie eine Ablehnung, und an keine Schranke je Split gebunden: Wo Splits aufeinander aufbauen, skaliert der nächste die Differenz, die einer hinterlässt (ADR-0050, Ergänzung vom 2026-10-08);"
       ],
       gone: ["um eine Einheit der Stückzahl-Genauigkeit je Split"]}
    ])
  end

  # User story:
  # As the operator dropping a Portfolio Performance export, the first time or
  # again,
  # I want the handbook to say what the file must be, what the preview shows, when
  # it waits for me and what it refuses,
  # so that nothing is booked twice and nothing is left out unseen.
  test "the handbook states what an import reads, asks, books and refuses" do
    DocsHandbook.states!([
      # What a CSV must be, and what the import assumes of it.
      {@handbook,
       says: [
         "### What a Portfolio Performance CSV requires",
         "**German column names and type labels only.**",
         "*CSV missing columns: Datum, Typ, …*",
         "**Every row in EUR.** The CSV has no currency column",
         "**Securities by name only.** The CSV carries no ISIN",
         "For other currencies and for matching by ISIN, export **JSON v1**",
         "**Numbers in German notation only** (issue #1491).",
         "a file that imported before may therefore now show row errors, which is the point"
       ]},
      {@handbook_de,
       says: [
         "### Was eine Portfolio-Performance-CSV voraussetzt",
         "**Nur deutsche Spaltennamen und Typ-Bezeichnungen.**",
         "*CSV-Spalten fehlen: Datum, Typ, …*",
         "**Jede Zeile in EUR.** Die CSV hat keine Währungsspalte",
         "**Wertpapiere nur über den Namen.** Die CSV enthält keine ISIN",
         "Für andere Währungen und die Zuordnung über die ISIN exportiere **JSON v1**",
         "**Zahlen nur in deutscher Schreibweise** (Issue #1491).",
         "eine Datei, die vorher importiert wurde, kann deshalb jetzt Zeilenfehler zeigen"
       ]},
      {"mcp-server/src/prompts.ts",
       says: [
         "The CSV books every row in EUR: it has no currency column.",
         "The CSV carries no ISIN, so the importer matches a security by its name",
         "A number in any other notation, such as 1.5, 12.34 or 1,234.56, is refused"
       ]},
      # What a re-import checks first (ADR-0050 §3 to §6).
      {@handbook,
       says: [
         "### What a re-import checks first (ADR-0050)",
         "**before anything is resolved or created**",
         "**retired content hash**",
         "created **with their first imported booking**, never up front",
         "the bucket tag lands on exactly the accounts the import created",
         "creates no empty account under the old name",
         "**transfer whose two sides lead to the same account or depot**",
         "Only rows of the same Portfolio Performance account collapse"
       ]},
      {@handbook_de,
       says: [
         "### Was ein erneuter Import zuerst prüft (ADR-0050)",
         "**bevor irgendetwas aufgelöst oder angelegt wird**",
         "**stillgelegter Inhalts-Hash**",
         "entstehen **mit ihrer ersten importierten Buchung**, nie vorab",
         "der Bucket-Tag landet auf genau den Konten, die der Import angelegt hat",
         "legt kein leeres Konto unter dem alten Namen an",
         "**Umbuchung, deren beide Seiten auf dasselbe Konto oder Depot führen**",
         "Zusammengefasst werden nur Zeilen desselben Portfolio-Performance-Kontos"
       ]},
      {@api,
       says: [
         "The hash is checked before anything resolves",
         "a cash account or depot is created only with its first new booking",
         "leaves no empty account under the old name"
       ]},
      {@api_de,
       says: [
         "Der Hash wird geprüft, bevor irgendetwas aufgelöst wird",
         "ein Verrechnungskonto oder Depot entsteht erst mit seiner ersten neuen Buchung",
         "kein leeres Konto unter dem alten Namen hinterlässt"
       ]},
      # Why a renamed account waits for a choice (ADR-0050 §2, #1195).
      {@handbook,
       says: [
         "**A name no booking was imported under.**",
         "while the file's other names do",
         "its select reads *Decide…*, whatever the name would have been prefilled with",
         "*No booking under this name has been imported yet, though the file's other names have. If the account was renamed in Portfolio Performance, choose the existing account here; otherwise “+ Create new”.*",
         "**Confirm import** waits until you choose",
         "nothing is booked twice",
         "keeps the new name as a former name of that account",
         "which an import maps by itself once a booking under the new name has been imported",
         "*+ Create new* books the rows on a new account",
         "is prefilled as before",
         "its count reads *provisional · recomputing*",
         "is prefilled with that account once the counts are refined, unless you have chosen already",
         "a later file that brings a new booking under the new name asks once more",
         "If the counting stops",
         "or because a rename, a merge or another import in the portfolio is under way"
       ],
       gone: ["so the next import prefills it by itself", "until then the row asks again, and"]},
      {@handbook_de,
       says: [
         "**Ein Name, unter dem nichts importiert ist.**",
         "während die anderen Namen der Datei es tun",
         "Die Auswahl zeigt *Entscheiden…*, gleich womit der Name sonst vorbelegt worden wäre",
         "*Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen dieser Datei schon. Wurde das Konto in Portfolio Performance umbenannt, hier das bestehende Konto wählen, sonst „+ Neu anlegen“.*",
         "**Import bestätigen** wartet, bis Sie wählen",
         "nichts wird doppelt gebucht",
         "behält den neuen Namen als früheren Namen dieses Kontos",
         "den ein Import selbst zuordnet, sobald eine Buchung unter dem neuen Namen importiert ist",
         "*+ Neu anlegen* bucht die Zeilen auf ein neues Konto",
         "wird wie bisher vorbelegt",
         "ihre Zahl lautet *vorläufig · wird neu berechnet*",
         "wird die Zeile mit diesem Konto vorbelegt, sobald die Zählung verfeinert ist, sofern Sie nicht schon gewählt haben",
         "eine spätere Datei, die unter dem neuen Namen eine neue Buchung bringt, fragt noch einmal",
         "Bricht die Zählung ab",
         "oder weil im Portfolio gerade eine Umbenennung, eine Zusammenführung oder ein anderer Import läuft"
       ],
       gone: [
         "sodass der nächste Import ihn selbst vorbelegt",
         "bis dahin fragt die Zeile erneut, und"
       ]},
      # The table of what the confirm books.
      {@handbook,
       says: [
         "**What the confirm books**",
         "one row per kind and currency",
         "never added across currencies",
         "*Balance moves by +1,499,195.00 EUR*",
         "the privacy mode hides every amount",
         "**Discard** is disabled while a confirmed import runs"
       ]},
      {@handbook_de,
       says: [
         "**Was die Bestätigung bucht**",
         "eine Zeile je Art und Währung",
         "nie über Währungen hinweg addiert",
         "*Saldo bewegt sich um +1.499.195,00 EUR*",
         "verbirgt der Privatsphäre-Modus jeden Betrag",
         "**Verwerfen** ist deaktiviert, solange ein bestätigter Import läuft"
       ]},
      # Bookings already imported, with a different amount (ADR-0053 §6).
      {@handbook,
       says: [
         "### Bookings already imported, with a different amount",
         "**Already imported, with a different amount**",
         "**a step of its own**, apart from **Confirm import**",
         "for a JSON purchase or sale also its price",
         "its settlement amount, security amount and rate",
         "not the booking's id, its content hash, its fees or taxes, nor a CSV row's price",
         "audit journal under the operator, labelled *import correction*",
         "dropping the same file again books nothing and shows no section",
         "finds a booking by the content hash its row still carries",
         "no API route and no MCP tool",
         "(#bookings-already-imported-with-a-different-amount)"
       ],
       gone: ["the import has no correction for them yet"]},
      {@handbook_de,
       says: [
         "### Bereits importiert, mit anderem Betrag",
         "**Bereits importiert, mit anderem Betrag**",
         "**ein eigener Schritt**, unabhängig von **Import bestätigen**",
         "bei einem JSON-Kauf oder -Verkauf auch seinen Kurs",
         "seinen Abrechnungsbetrag, seinen Betrag in Wertpapierwährung und den Kurs der Abrechnung",
         "nicht die ID der Buchung, ihr Inhalts-Hash, ihre Gebühren oder Steuern, auch nicht der Kurs einer CSV-Zeile",
         "im Audit-Journal unter dem Betreiber festgehalten, gekennzeichnet als *import correction*",
         "Dieselbe Datei erneut abzulegen, bucht nichts und zeigt keinen Abschnitt",
         "findet eine Buchung über den Inhalts-Hash, den ihre Zeile noch trägt",
         "ohne API-Route und ohne MCP-Tool",
         "(#bereits-importiert-mit-anderem-betrag)"
       ],
       gone: ["noch keine Korrektur"]},
      {@handbook,
       says: [
         "its cash **as booked**, **corrected** (what the correction writes, the cash the row books today) and the **difference**"
       ],
       gone: ["**per the file**"]},
      {@handbook_de,
       says: [
         "ihr Geld **gebucht**, **korrigiert** (was die Korrektur schreibt, das Geld, das die Zeile heute bucht) und die **Differenz**"
       ],
       gone: ["**laut Datei**"]},
      # A refused sale booked by hand (#1118).
      {@handbook,
       says: [
         "book the sale by hand, and the refund as a tax refund of its own.",
         ~s(A sale's own cash must be above zero, so "by hand" means three bookings: the sale at its `Betrag`, without fees or taxes; its `Gebühren` as a fee booking; and the refund as a tax refund. Together they move the row's `Gesamtpreis`.),
         "Betrag 7,50, Gebühren 9,90, Steuern -12,40 and Gesamtpreis 10,00, that is the sale credited 7,50, the fee debited 9,90 and the refund credited 12,40: 7,50 - 9,90 + 12,40 = 10,00.",
         "No screen books a fee or a tax refund yet (issue #1206). Book them as rows of a CSV in the export's German shape, one row each, or over the API (`POST /api/v1/transactions` with the types `sell`, `fee` and `tax_refund`) or the MCP companion (`portfolixir.transactions.create`):"
       ]},
      {@handbook_de,
       says: [
         "den Verkauf von Hand buchen, die Erstattung als eigene Steuererstattung.",
         "Das eigene Geld eines Verkaufs muss über null liegen, also heißt „von Hand“ drei Buchungen: der Verkauf zu seinem `Betrag`, ohne Gebühren und Steuern; seine `Gebühren` als Gebührenbuchung; und die Erstattung als Steuererstattung. Zusammen bewegen sie den `Gesamtpreis` der Zeile.",
         "Betrag 7,50, Gebühren 9,90, Steuern -12,40 und Gesamtpreis 10,00 heißt das: der Verkauf mit 7,50 gutgeschrieben, die Gebühr mit 9,90 belastet und die Erstattung mit 12,40 gutgeschrieben, 7,50 - 9,90 + 12,40 = 10,00.",
         "Noch bucht keine Maske eine Gebühr oder eine Steuererstattung (Issue #1206). Buche sie als Zeilen einer CSV in der deutschen Form des Exports, je eine Zeile, oder über die API (`POST /api/v1/transactions` mit den Typen `sell`, `fee` und `tax_refund`) oder den MCP-Begleiter (`portfolixir.transactions.create`):"
       ]},
      {@handbook,
       says: [
         ~s[If such a row was imported before Portfolixir refused it, its warning says instead that it is already imported and points to its line under "Already imported, with a different amount", where its figures and the remedy by hand stand (see below): do not enter it again.]
       ]},
      {@handbook_de,
       says: [
         "Wurde eine solche Zeile importiert, bevor Portfolixir sie zurückwies, sagt ihre Warnung stattdessen, dass sie bereits importiert ist, und verweist auf ihre Zeile unter „Bereits importiert, mit anderem Betrag“, wo ihre Beträge und die Abhilfe von Hand stehen (siehe unten): nicht noch einmal erfassen."
       ]},
      # The refused row, quoted; its sentence is compared with the screen's below.
      {@handbook,
       says: [
         "*sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for the sale — row not imported. Book the sale by hand, and the refund as a tax refund of its own.*",
         "*sell with Gesamtpreis -4,90: nothing would remain for the sale — row not imported. Book the sale by hand.*",
         "Any other credit reads *booking* where a sale reads *sale*",
         "a JSON row names its `amount` as the Gesamtpreis, its figures in the page's notation"
       ],
       gone: ["to credit —"]},
      {@handbook_de,
       says: [
         "*Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 — Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als eigene Steuererstattung.*",
         "*Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts — Zeile nicht übernommen. Den Verkauf von Hand buchen.*",
         "Jede andere Gutschrift heißt *Buchung*, wo ein Verkauf *Verkauf* heißt",
         "eine JSON-Zeile nennt ihren `amount` als Gesamtpreis, ihre Zahlen in der Schreibweise der Seite"
       ],
       gone: ["zur Gutschrift —"]}
    ])
  end

  # User story:
  # As the operator whose sale the preview refused,
  # I want the handbook to quote the refusal as my screen shows it, and its rows
  # for booking the sale by hand to add up,
  # so that I recognise my case and the account ends where Portfolio Performance
  # shows it.
  test "the handbook quotes the refused sale and its rows book the sale's cash" do
    header =
      "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle"

    refused = """
    #{header}
    2024-06-14 15:30:00;Verkauf;Muster AG;1;5,10;5,10;10,00;-25,00;20,10;Depot;Konto;;
    2024-06-14 15:30:00;Verkauf;Muster AG;1;5,10;5,10;10,00;;-4,90;Depot;Konto;;
    """

    for {locale, page} <- [{"en", @handbook}, {"de", @handbook_de}] do
      assert {:ok, %{errors: errors}} = in_locale(locale, fn -> CsvParser.parse(refused) end)
      assert length(errors) == 2
      DocsHandbook.states!([{page, says: Enum.map(errors, &"*#{&1.message}*")}])

      [example] =
        Regex.run(
          ~r/^#{header}\n2024-06-14 15:30:00;Verkauf;.*?(?=```)/ms,
          DocsHandbook.read!(page)
        )

      assert {:ok, %{errors: [], entries: rows}} = CsvParser.parse(example)
      assert Enum.map(rows, & &1.kind) == ["sell", "fee", "tax_refund"]

      cash =
        for row <- rows, reduce: Decimal.new(0) do
          sum ->
            case PortfolioPerformance.direction(row.kind, nil) do
              :credit -> Decimal.add(sum, row.gross_amount)
              :debit -> Decimal.sub(sum, row.gross_amount)
            end
        end

      # Its Gesamtpreis: 7,50 - 9,90 + 12,40.
      assert Decimal.equal?(cash, "10.00"), "#{page}: #{cash}"
    end
  end

  # User story:
  # As the operator who groups accounts into buckets and views, or keeps a limit as
  # a rule of my own,
  # I want a guide in my language that explains the model and leads to the
  # reference and the decision behind it,
  # so that I set it up without working the model out from the screens.
  test "the guides to buckets, views and own rules explain them and lead on" do
    DocsHandbook.states!([
      {"docs/guides/buckets-and-views.md",
       says: [
         "Which do I need — a bucket or a view?",
         "every account is counted exactly once",
         "**for view Retirement**",
         "Type a name such as `PP Import` to find the imported accounts later",
         "/decisions/0024-buckets-and-views-replace-portfolios-in-the-ui.html",
         "/handbook/accounts-and-depots.html",
         "<!-- screenshot:"
       ],
       gone: ["**View:** switcher"]},
      {"docs/de/guides/buckets-and-views.md",
       says: [
         "Brauche ich einen Bucket oder eine Ansicht?",
         "wird jedes Konto genau einmal gezählt",
         "**für Ansicht Altersvorsorge**",
         "`PP Import`",
         "/decisions/0024-buckets-and-views-replace-portfolios-in-the-ui.html",
         "/de/handbook/accounts-and-depots.html",
         "<!-- screenshot:"
       ],
       gone: ["Umschalter **Ansicht:**"]},
      {"docs/guides/own-rules.md",
       says: [
         "strictly above",
         "strictly below",
         "a new version",
         "creates no version",
         "never counted as met",
         "links to Risk in the view the rule applies in",
         "ends its words with “· Agent”",
         "/decisions/0049-policy-rules-as-first-class-objects.html",
         "/integration/api-and-mcp.html#policy-rules-adr-0049",
         "/handbook/risk.html#risk-concentration-and-movement"
       ]},
      {"docs/de/guides/own-rules.md",
       says: [
         "echt darüber",
         "echt darunter",
         "eine neue Version",
         "entsteht keine Version",
         "nie als eingehalten gezählt",
         "führt auf „Risiko“ in der Ansicht, in der die Regel gilt",
         "endet ihre Wortzeile mit „· Agent“",
         "/decisions/0049-policy-rules-as-first-class-objects.html",
         "/de/integration/api-and-mcp.html#eigene-regeln-adr-0049",
         "/de/handbook/risk.html#risiko-konzentration-und-schwankung"
       ]},
      # The handbook leads to both guides, and to a rule from the delete it refuses.
      {@handbook,
       says: [
         "(/guides/buckets-and-views.html",
         "(/guides/own-rules.html",
         "Long names (for example a long bucket tag set at an import) are truncated"
       ],
       gone: ["date-stamped import tags"]},
      {@handbook_de,
       says: [
         "(/de/guides/buckets-and-views.html",
         "(/de/guides/own-rules.html",
         "Lange Namen (etwa ein langer Bucket-Tag, beim Import vergeben) werden gekürzt"
       ],
       gone: ["datumsgestempelte Import-Tags"]},
      # A refused delete leads to the rule (#871).
      {@handbook, says: ["each name links to Risk in the view the rule applies in"]},
      {@handbook_de,
       says: ["jeder Name führt auf „Risiko“ in der Ansicht, in der die Regel gilt"]},
      # A rename is no new version (#872).
      {@handbook,
       says: [
         "A rule's **name is a link** that opens its dialog",
         "A rename changes only the label: it creates no version"
       ]},
      {@handbook_de,
       says: [
         "Der **Name einer Regel ist ein Link** und öffnet ihren Dialog",
         "Umbenennen ändert nur die Bezeichnung: Es entsteht keine Version"
       ]},
      {@api,
       says: [
         ~s(`PATCH /api/v1/policy_rules/:id` — body `{"name": "…"}`),
         "a rule-level edit **outside the versioning**",
         "a `422` naming each such field, and nothing is written",
         "`portfolixir.policy_rules.rename`"
       ]},
      {@api_de,
       says: [
         ~s(`PATCH /api/v1/policy_rules/:id` — Rumpf `{"name": "…"}`),
         "**außerhalb der Versionen**",
         "ein `422`, das jedes solche Feld nennt, und nichts wird geschrieben",
         "`portfolixir.policy_rules.rename`"
       ]}
    ])
  end

  # User story:
  # As a reader following one of these guides beside the app,
  # I want every name it uses to be the one on my screen, in my language,
  # so that I find the button, the field or the state it means.
  test "the guides name the screen's labels in each language" do
    buckets =
      ["*Overlapping buckets — accounts counted once*", "**Set as default**", "**Views**"] ++
        ["**Everything**", "**Save plan**", "**Portfolio records (compatibility)**"] ++
        ["*Optional: a bucket tag for the accounts this import creates.*", "**Exclude buckets**"] ++
        ["*Composition as of today*"]

    rules =
      ["Own rules", "New rule", "Measure", "Subject", "Plan of the classification", "Window"] ++
        ["Kind", "Severity", "In force from", "Weight", "Drift", "Concentration (HHI)"] ++
        ["Volatility", "Maximum drawdown", "Whole basis", "Cap", "Floor", "Band", "Warning"] ++
        ["Hard", "Line", "breached", "undetermined", "met", "Save rule", "Save new version"] ++
        ["Save name", "Retire rule", "Delete rule", "Scheduled rules", "Versions", "Agent"] ++
        ["Operator", "Cannot delete"]

    DocsHandbook.states!(
      for {locale, folder} <- [{"en", "docs/guides"}, {"de", "docs/de/guides"}],
          {guide, labels} <- [
            {"buckets-and-views", buckets},
            {"own-rules", Enum.map(rules, &"**#{&1}**")}
          ] do
        {"#{folder}/#{guide}.md", says: Enum.map(labels, &shown_in(locale, &1))}
      end
    )
  end

  # User story:
  # As the operator reading what the contribution table marks,
  # I want the handbook to use the screen's own words for the three marks,
  # so that a position sold inside the period is found under the mark it carries.
  test "the handbook names the contribution table's marks as the screen does" do
    marks = ["not held at the start", "no longer held at the end", "held at neither end"]

    DocsHandbook.states!([
      {@handbook, under: "#### Contribution by position", says: Enum.map(marks, &~s("#{&1}"))},
      {@handbook_de,
       under: "#### Beitrag je Position", says: Enum.map(marks, &"„#{shown_in("de", &1)}“")}
    ])
  end

  # User story:
  # As the operator wondering why a security shows the class it shows,
  # I want the handbook to list the rules in the order they decide, as the app
  # runs them,
  # so that I can predict a class, and know which one I set by hand.
  test "the handbook lists the asset-class rules in the order they decide" do
    # Each name but the last also meets the next row's rule, so the class it
    # gets shows which of the two decides.
    rules = [
      {"government_bond", "Treasury Bond UCITS ETF", nil},
      {"etf", "Bitcoin ETP", "BTC-EUR"},
      {"crypto", "Gold", "BTC"},
      {"commodity", "Xetra-Gold Faktor", nil},
      {"factor_certificate", "Muster Faktor Anleihe", nil},
      {"bond", "Muster SE Anleihe 2030", nil},
      {"equity", "Vanguard Muster SE", nil},
      {"fund", "Vanguard Muster", nil}
    ]

    for {class, name, ticker} <- rules do
      security = %Security{
        name: name,
        ticker_symbol: ticker,
        isin: "DE000MUSTER1",
        attributes: %{"logo_path" => "muster.png"}
      }

      assert Security.effective_asset_class(security) == class, name
    end

    listed =
      for {{class, _name, _ticker}, number} <- Enum.with_index(rules, 1),
          class != "factor_certificate",
          do: "#{number}. **#{class}**"

    # Rule 5 is one rule for the products that are each a class of their own.
    products =
      for class <-
            ~w(knock_out discount_certificate warrant factor_certificate reverse_convertible
               bonus_certificate express_certificate),
          do: "- **#{class}** —"

    gone = ["IE00", "**derivative**", "GmbH", ", NV,", "country-code prefix", "Länderpräfix"]

    DocsHandbook.states!([
      {@handbook,
       under: "#### Asset class inference",
       says:
         listed ++
           products ++
           [
             "5. A **structured or leverage product**",
             "6. **bond** (#1127) — the name says it is a bond: Anleihe, Schuldverschreibung or Pfandbrief",
             "9. **equity, from the logo** (#408)"
           ],
       gone: ["retroactively reclassifies all matching securities" | gone]},
      {@handbook_de,
       under: "#### Inferenz der Anlageklasse",
       says:
         listed ++
           products ++
           [
             "5. Ein **strukturiertes oder Hebelprodukt**",
             "6. **bond** (#1127) — der Name sagt, dass es eine Anleihe ist: Anleihe, Schuldverschreibung oder Pfandbrief",
             "9. **equity, aus dem Logo** (#408)"
           ],
       gone: ["klassifiziert eine verbesserte Heuristik im Code alle passenden" | gone]},
      {@handbook,
       says: [
         "and so is one with a bond word created before issue #1127, whose stored class is kept"
       ]},
      {@handbook_de,
       says: [
         "ebenso eine mit Anleihe-Wort, die vor Issue #1127 angelegt wurde und ihre gespeicherte Klasse behält"
       ]},
      # The decision record's notes say the same of its own summary.
      {"docs/decisions/0012-asset-class-inference-at-read-time.md",
       says: [
         "the note of 2026-10-08 adds the bond step (#1127)",
         "**Note 2026-10-03 (#929, the summary reconciled with the code):**",
         "`infer_asset_class_code/3` ignores it (`_isin`)",
         "returns a leaf class: `knock_out`, `discount_certificate`, `warrant`, `factor_certificate`, `reverse_convertible`, `bonus_certificate` or `express_certificate`",
         "**A logo fallback follows `fund_or_nil`** (#408",
         "`changeset/2` stores the class the name rules give whenever a write leaves the class empty",
         "**The `is_nil` filter is keyed on the stored class** (#700)",
         "**Note 2026-10-08 (#1127, the Sprint 20 plan's D-4):**",
         "government_bond → etf → crypto → commodity → derivative leaf class → bond → equity_or_nil → fund_or_nil → logo fallback (equity) → nil",
         ~s(Not "Bond", which company names use),
         "It reaches new securities only"
       ]}
    ])
  end

  # User story:
  # As the maintainer reading a decision record or the design language after the
  # build,
  # I want each to say what was built, by the note that says so,
  # so that the record, the reference and the code agree.
  test "the decision records and the design language say what was built" do
    DocsHandbook.states!([
      # The bond record's own standing, and the two false positives it knows.
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Status:** Accepted: a story-level decision, recorded by #330's story (Sprint 18 PR γ, U7, as rescoped by the Sprint 17 plan's D-13) and adopted by the merge of Sprint 18's PR γ (#1054). Not risk-tier",
         "Both rules read a price, not the intent behind it, and each has a known false positive. A distressed bond legitimately booked at about 3 % of par and quoted at 65",
         "its own trade price is at most 5, so both yields read *not computable*"
       ],
       gone: ["#780"]},
      # Its three notes: the reverse case, the quote beside the booking, held or not.
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-10-06 (#1068, Sprint 19 plan D-15):** the merge of the Sprint 19 planning PR adopted D-15, which reverses two statements of the Consequences above",
         "A bond whose latest stored quote is 1/500 to 1/20 of a booked price per unit",
         "The quote itself must be on the unit scale, at most 5",
         "The security's own Overview does not name it yet (#1112)",
         "**or** when it has no asset class as shown",
         "a maturity date or a coupon rate, under a name the inference does not read as a structured product's",
         "the Overview's data-quality line now counts the bonds priced on two scales",
         "**catalog-wide on purpose**"
       ]},
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-10-09 (#1101, Sprint 20 plan D-7):**",
         "what is added sits beside §4 and, like it, names and converts nothing",
         "**`implausible_quote`.**",
         "the latest within 7 days before it",
         "outside [1/2, 2] of the price",
         "A security `two_scales` names is not counted again",
         "A bond of a 1,000 denomination booked per piece"
       ]},
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-11-12 (#1414, Sprint 29 D1):**",
         "to every security with a priced booking, **held or not**",
         "the set leaves out a benchmark, and a retired security unless it is held"
       ]},
      # What the merges built: the dialog, the refusals by name, a split without a bound.
      {"docs/decisions/0029-stable-identities-and-reimport-survival.md",
       says: [
         "It shipped in Sprint 16",
         "(`POST /api/v1/securities/:id/merge`,",
         "`portfolixir.securities.merge`) and, for the operator, as",
         "**Merge into…** in the securities row menu"
       ],
       gone: ["follows in the same batch"]},
      {"docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md",
       says: [
         "- **Amended:** 2026-10-08: §7 keeps by name the three refusals the Sprint 16 build added, and its compound-split sentence is corrected (#972)",
         "## Amendment (2026-10-08): the build's three refusals by name",
         "**`legacy_hashed_anchor` and `legacy_hashed_split`.**",
         "**`unstorable_anchor`.**",
         "the three are kept as refusals by name",
         "**lists the difference between the combined and the separate positions** per position and split date",
         "and enforces no bound per split",
         "*(Corrected by the amendment of 2026-10-08: one unit per split holds for a single split, not for splits that compound"
       ]},
      {"mcp-server/src/tools.ts",
       says: [
         "position and split date, the combined position rounded once less the two rounded apart — expected,",
         "never a refusal, no bound per split)"
       ],
       gone: ["by a unit of the"]},
      # The two languages of the site.
      {"docs/decisions/0014-bilingual-docs-site.md",
       says: ["# ADR-0014: Bilingual docs site", "**Status:** Accepted"]},
      {"docs/decisions/index.md", says: ["| [0014](0014-bilingual-docs-site.html) |"]},
      # The design language: the sign, the twin rule, and what a figure says it lacks.
      {@design <> "EXPERIENCE.md",
       says: [
         "**Colour independence (binding):** gain/loss, SOLL/IST over/underweight, buy/sell",
         "signed values render an explicit sign (the house hyphen-minus) or ▲/▼",
         "| Gain / loss | an explicit sign (the house hyphen-minus) on the value |"
       ],
       gone: ["\u2212"]},
      {@design <> "DESIGN.md",
       says: [
         "the engine's contribution row carries the WKN",
         "`data-role=\"holdings-no-cost\"`",
         "„1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand in USD herleitbar: Depot Süd.“",
         "`data-role=\"holdings-total-pct\"`",
         "„1 von 2 Depots, ohne Depot Süd“",
         "„Depot A, Depot B, Depot C und 2 weitere“",
         "No depot sub-line stands under „Wert“",
         "`.perf-cell-since`",
         "„seit 28.11.2026“",
         "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“"
       ],
       gone: ["The contribution payload carries no WKN"]}
    ])
  end

  # A label as the screen shows it, the mark around it in the guide kept.
  defp shown_in(locale, label) do
    [_all, mark, msgid] = Regex.run(~r/^(\**)(.*?)\**$/, label)

    in_locale(locale, fn ->
      mark <> Gettext.gettext(PortfolixirWeb.Gettext, msgid) <> mark
    end)
  end

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)
end
