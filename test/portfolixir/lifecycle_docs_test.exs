defmodule Portfolixir.LifecycleDocsTest do
  # What the documentation says of a rename, a freeze and a merge, in English
  # and in German.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"

  # User story (ADR-0050 §4, §10, §11):
  # As the operator who renames an account or a security, or corrects one,
  # I want the docs to say what freezes, and which names still find it,
  # so that a refusal or a later import is expected, not a surprise.
  test "the docs state what freezes and which former names an import still finds" do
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
       ]}
    ])
  end

  # User story (ADR-0050):
  # As the operator merging two securities or accounts, and the agent that does,
  # I want the docs to say what the preview counts, what the record holds and
  # where a split rounds,
  # so that a changed figure is one the preview named.
  test "the docs state what a merge previews, records and rounds" do
    DocsHandbook.states!([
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
end
