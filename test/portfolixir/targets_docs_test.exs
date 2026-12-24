defmodule Portfolixir.TargetsDocsTest do
  # What the documentation says of a target plan, its cash target and its
  # drift, in English and in German.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @targets "docs/handbook/classifications-and-targets.md"
  @targets_de "docs/de/handbook/classifications-and-targets.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @deployment "docs/home-deployment.md"
  @deployment_de "docs/de/home-deployment.md"

  # User story:
  # As an operator who keeps a share in cash, and the agent that sets it,
  # I want to read which cash counts and whose the cash target is,
  # so that saving or deleting a plan never moves it unseen.
  test "the docs state which cash counts and that the cash target is the view's" do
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
       gone: ["ist aber gesperrt, solange eine Version bearbeitet wird"]}
    ])
  end

  # User story (ADR-0030, ADR-0040):
  # As an operator steering by targets, and the agent that writes them,
  # I want to read what a plan sums to, and what a copy, a save and a delete
  # take along,
  # so that a drift on the screen is one I can work out by hand.
  test "the docs state what a target plan sums to, and what a copy, a save and a delete change" do
    DocsHandbook.states!([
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
       ]}
    ])
  end

  # User story:
  # As the operator reading the allocation by currency, or editing the tree
  # under it,
  # I want to read where the cash stands and which edit computes again,
  # so that no row is counted twice and no wait surprises me.
  test "the docs state where cash stands by currency and which edits compute the figures again" do
    DocsHandbook.states!([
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
       ]}
    ])
  end

  # User story:
  # As the operator upgrading an instance that has a target plan,
  # I want the upgrade notes to say which of its figures move, and to what,
  # so that a changed drift after the upgrade is expected.
  test "the upgrade notes state which figures of a target plan move" do
    DocsHandbook.states!([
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
end
