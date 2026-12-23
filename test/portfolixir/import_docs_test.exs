defmodule Portfolixir.ImportDocsTest do
  # What the documentation says of a Portfolio Performance import, in English
  # and in German.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"

  # User story (ADR-0050 §3 to §6, #1491):
  # As the operator dropping a Portfolio Performance export, the first time or
  # again,
  # I want the docs to say what the file must be and what is checked first,
  # so that nothing is guessed from a cell and nothing is booked twice.
  test "the docs state what a CSV must be and what a re-import checks first" do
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
       ]}
    ])
  end

  # User story (ADR-0050 §2, #1195):
  # As the operator whose preview waits,
  # I want the handbook to say why a renamed account asks me, and what the
  # confirm then books,
  # so that I choose before anything is written.
  test "the handbook states when the preview waits for a choice and what the confirm books" do
    DocsHandbook.states!([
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
       ]}
    ])
  end

  # User story (ADR-0053 §6, #1118):
  # As the operator whose stored booking disagrees with the file, or whose sale
  # the preview refuses,
  # I want the handbook to say what the correction writes, and how I book the
  # sale by hand,
  # so that the account ends where Portfolio Performance shows it.
  test "the handbook states how a stored amount is corrected and a refused sale booked by hand" do
    DocsHandbook.states!([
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
      assert {:ok, %{errors: errors}} =
               Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
                 CsvParser.parse(refused)
               end)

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
end
