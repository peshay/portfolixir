defmodule Portfolixir.ApiDocsTest do
  # What the API reference says, in English and in German, held against the
  # routes and the tools there are.
  use ExUnit.Case, async: true

  # It walks every route of the server.
  @moduletag :sweep

  alias Portfolixir.DocsHandbook

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"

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
      securities/:security_id/quotes transactions realized_gains income external_flows costs snapshots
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
  # leaves out,
  # so that I page the right read to its end and take no cut list for the whole.
  test "the API reference states how a caller gets in and what a list leaves out" do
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
       ]}
    ])
  end

  # User story (#952):
  # As the operator, or the agent, asking who wrote an entry,
  # I want the reference to say which writes the journal holds and who is
  # recorded as their author,
  # so that I trust neither a missing entry nor a claimed author.
  test "the docs state what the journal covers and who is recorded as an author" do
    DocsHandbook.states!([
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
       ]}
    ])
  end

  # User story (#894):
  # As the agent about to delete something that takes other rows along,
  # I want the reference to say how a delete is tried out first,
  # so that I know what it would remove before anything is gone.
  test "the API reference states how a cascading delete is tried out first" do
    DocsHandbook.states!([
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
end
