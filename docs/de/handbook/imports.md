---
layout: docs
title: Importe
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Importe."
lang: de
lang_en: /handbook/imports.html
lang_de: /de/handbook/imports.html
kind: lookup
order: 19
---

## Was du hier siehst

Unter Importe, dem Reiter „Import“ der Transaktionen, holst du deine Buchungen aus Portfolio Performance herüber. Du legst einen Export, CSV oder JSON v1, auf „Portfolio-Performance-Export hier ablegen“ oder wählst ihn mit „Datei auswählen“, und noch wird nichts gespeichert: Die Seite zeigt zuerst eine Vorschau. Sie zählt Einträge, Wertpapiere, Verrechnungskonten und Depots, und die Tabelle „Was die Bestätigung bucht“ nennt Anzahl und Beträge je Art und Währung, sodass du eine falsch gelesene Zahl siehst, bevor sie gebucht ist. Darunter wird jedes Konto, jedes Depot und jedes Wertpapier aus dem Export einem vorhandenen zugeordnet oder neu angelegt; was der Import nicht allein entscheiden kann, wartet auf deine Wahl. „Import bestätigen“ bucht die Datei, „Verwerfen“ lässt sie liegen. Legst du denselben Export noch einmal ab, wird nichts doppelt gebucht.

{% include screenshot.html name="guide-import-preview" alt="Die Vorschau eines Portfolio-Performance-Exports mit ihren Zählern und der Tabelle, was die Bestätigung bucht." caption="Die Tabelle zeigt die Beträge, die die Bestätigung bucht, je Art und Währung, bevor etwas gespeichert ist." %}

## Was du tun kannst

- [Einen Portfolio-Performance-Export importieren](/de/guides/first-import.html)
- [Die Konten, Depots und Wertpapiere des Exports deinen zuordnen](#wertpapier-matching-und-der-zuordnungsschritt)
- [Herausfinden, warum eine Datei oder eine Zeile abgelehnt wurde](#dateien-und-zeilen-die-die-vorschau-ablehnt)
- [Denselben Export erneut importieren, ohne doppelt zu buchen](#was-ein-erneuter-import-bewahrt)
- [Buchungen korrigieren, die mit anderem Betrag importiert wurden](#bereits-importiert-mit-anderem-betrag)
- [Nachlesen, wie eine Portfolio-Performance-CSV aussehen muss](#was-eine-portfolio-performance-csv-voraussetzt)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Importe

Die Imports-Seite akzeptiert Portfolio-Performance-Transaktionsexporte im Format
CSV oder JSON v1. Dateien werden in eine Vorschau geparst, bevor Datensätze
gespeichert werden. Die Vorschau zeigt übersetzte Transaktionsart-Labels, die
Datensätze, die angelegt würden, und Konto-/Depotzuordnungen für fehlende Ziele.

Statt nach einem Zielportfolio zu fragen, bietet die Vorschau einen optionalen
**Bucket-Tag** für die Konten an, die der Import anlegen wird: *Optional: ein
Bucket-Tag für die Konten, die dieser Import anlegt.* Das Feld beginnt leer,
und bleibt es leer, bleiben die neuen Konten ohne Tag, und es entsteht kein
Bucket. Gib einen Namen wie `PP Import` ein, um die importierten Konten
später wiederzufinden, oder den Namen eines bestehenden Buckets, um ihn
wiederzuverwenden. Konten, die bestehenden Einträgen zugeordnet sind,
behalten ihre aktuellen Tags, und ein Import, der keine neuen Konten anlegt,
erzeugt keinen Bucket; eine Datei ohne Neues zeigt das Feld gar nicht. Die
interne Portfolio-Bindung geschieht automatisch und erfordert nie eine Auswahl
(siehe den Abschnitt Portfolios). Auf einer Instanz, die noch keinen
Portfoliodatensatz hält, sagt die Vorschau das unter dem Quellformat: *Noch
kein Portfoliodatensatz: Der Import legt „Default“ (EUR) an und bucht darin.*
Der Datensatz erscheint danach unter **Portfoliodatensätze (Kompatibilität)**
auf Konten & Depots, und das Ergebnis nach dem Import nennt ihn noch einmal:
*Der Import hat den Portfoliodatensatz „Default“ (EUR) angelegt und darin
gebucht.*

**Was die Bestätigung bucht** (seit Sprint 35, Issue #1491): Unter den
Zahlen der Einträge, Wertpapiere, Konten und Depots nennt die Vorschau, was
**Import bestätigen** buchen wird, sodass eine falsch gelesene Zahl zu
sehen ist, bevor sie ankommt: Eine Einzahlung, die die Datei mit
1.500.000,00 angibt, wo 1.500,00 gemeint war, steht in Summe und größtem
Betrag ihrer Zeile. Die Tabelle hat eine Zeile je Art und Währung, mit den
Spalten *Art*, *Anzahl*, *Summe* und *Größter Betrag*. Jeder Betrag trägt
das Vorzeichen, mit dem die Buchung ihr Konto bewegt — eine Einzahlung oder
ein Verkauf bringt Geld herein, ein Kauf oder eine Entnahme nimmt es
heraus —, und eine Umbuchung steht mit ihrem sendenden Bein. Eine Art, die
kein Geld bewegt, etwa eine Einlieferung oder eine Wertpapierumbuchung, hat ihre
Anzahl und „—“ für ihre Beträge. Beträge werden nie über Währungen hinweg
addiert: Eine Art in zwei Währungen hat zwei Zeilen, die zweite mit leerer
Art-Zelle auf dem Bildschirm (ein Screenreader nennt die Art trotzdem). Die
Zeile unter der Tabelle sagt, was gezählt ist: *Nur die neuen Buchungen,
unter der aktuellen Zuordnung. Bereits importierte, zurückgehaltene und
interne Umbuchungen sind nicht dabei. Beträge so, wie sie das Konto
bewegen.* Die Zahlen kommen aus demselben Probelauf, der die
Zuordnungszeilen zählt, und folgen also der Zuordnung: Eine geänderte Wahl
zählt sie neu, die Tabelle und jede Kontozeile werden dabei blass, und nach
einer halben Sekunde trägt die Tabelle *vor der Wahl gezählt · wird neu
berechnet*. Bevor die erste Zählung geantwortet hat, steht nur *Beträge
werden gezählt · wird neu berechnet*; ein angehaltener Probelauf (ein
Konto ist noch zu entscheiden, oder eine andere Änderung läuft) zeigt keinen
Betrag und sagt das; eine Datei ohne Neues lautet *Nichts: Die Bestätigung
bucht keine neue Buchung.* Wie überall verbirgt der Privatsphäre-Modus jeden
Betrag; die Arten und die Anzahlen bleiben. Auf dem Telefon rollt die
Tabelle in ihrem eigenen Rahmen, und ihre Art-Spalte bleibt am linken Rand.

Parser-Warnungen erscheinen in einer Notiz **Achtung** unter der Tabelle
*Was die Bestätigung bucht*, mit einer scrollbaren Liste der Zeilen und
einem Kopier-Button. Der
kopierte Text nutzt stabile `Zeile N: Meldung`-Zeilen, sodass die Diagnose
beim Quell-Export verbleiben kann. In einer CSV-Datei ist *Zeile N* die Zeile,
die eine Tabellenkalkulation zeigt, die Kopfzeile als Zeile 1, die erste
Buchung also Zeile 2; jede Liste der Vorschau und des Ergebnisses nennt eine
CSV-Zeile genauso. Ein JSON-Export hat keine Zeilen, die eine
Tabellenkalkulation zeigt: Er nummeriert seine Buchungen nach ihrem Platz in
seiner `transactions`-Liste, darum sagen eine JSON-Vorschau und ihr Ergebnis
stattdessen *Eintrag N* (*Eintrag N: Meldung*, *— Eintrag nicht übernommen*).
Das Anwenden des Imports ist atomar und
nutzt Inhalts-Hashes, um Duplikate bei erneutem Lauf zu überspringen. Ein
Datensatz ist die Ausnahme: Auf einer frischen Instanz legt der erste Import
das interne Default-Portfolio an und schreibt es fest, bevor er die Datei
bucht, damit jeder andere Schreibvorgang, der das Default-Portfolio
inzwischen auflöst, dasselbe findet; dieser Datensatz bleibt auch dann
bestehen, wenn der Import fehlschlägt. **Verwerfen** verlässt die Vorschau,
ohne zu importieren. **Verwerfen** ist deaktiviert, solange ein bestätigter
Import läuft (seit Sprint 35, Issue #1495): Es kann den Import weder
anhalten noch verbergen, darum wartet die Seite und zeigt dann das Ergebnis
des Imports.

#### Was eine Portfolio-Performance-CSV voraussetzt

Der CSV-Weg liest den deutschen Export von Portfolio Performance. Er hat zwei
Voraussetzungen und zwei Annahmen, die für das stehen, was die CSV nicht sagen
kann:

- **Nur deutsche Spaltennamen und Typ-Bezeichnungen.** Die Kopfzeile nennt die
  Spalten auf Deutsch (`Datum`, `Typ`, `Wertpapier`, `Stück`, `Kurs`, `Betrag`,
  `Gebühren`, `Steuern`, `Konto`), jede Zeile trägt eine deutsche
  Typ-Bezeichnung (`Kauf`, `Verkauf`, `Dividende` und so weiter), und Zahlen
  stehen im deutschen Format (`1.234,56`). Ein Export aus einem englisch
  eingestellten Portfolio Performance nennt seine Spalten auf Englisch und wird
  als Ganzes abgelehnt, mit den fehlenden Spalten benannt (*CSV-Spalten fehlen:
  Datum, Typ, …*): Portfolio Performance auf Deutsch umstellen und erneut
  exportieren.
- **Zahlen nur in deutscher Schreibweise** (Issue #1491). Eine Zahlenzelle
  (`Stück`, `Kurs`, `Betrag`, `Gebühren`, `Steuern`, `Gesamtpreis`) wird
  gelesen, wenn sie aus Ziffern mit einem Punkt zwischen je drei Ziffern
  (`1.234.567`) oder ganz ohne Punkt (`1234567`) besteht, danach wahlweise ein
  Komma und die Nachkommastellen (`1.234,56`, `0,40`), mit einem wahlweisen
  Minus davor; eine mit Punkten gruppierte Zahl beginnt nie mit einer
  Nullgruppe, denn die deutsche Schreibweise schreibt keine. Jede andere Zelle
  wird abgelehnt, nie geraten: `1,234.56`, `1.5`, `12.34` und `0.125` machen
  ihre Zeile jeweils zu einem Zeilenfehler, *Zahl 1,234.56
  ist nicht lesbar oder außerhalb des Bereichs*, der die Zelle so nennt, wie die
  Datei sie schreibt, und der Rest der Datei erscheint in der Vorschau. Bis
  Sprint 33 löschte der Import jeden Punkt und las jedes Komma als
  Dezimalzeichen, sodass diese drei als 1,23456, 15 und 1234 gebucht wurden
  (und `0.125` als 125);
  eine Datei, die vorher importiert wurde, kann deshalb jetzt Zeilenfehler
  zeigen, und genau das ist gewollt: die Datei in deutscher Schreibweise
  schreiben und erneut ablegen. Eine Zelle, die in beiden Schreibweisen gültig
  ist, etwa `1.500`, wird deutsch gelesen, als eintausendfünfhundert.
- **Jede Zeile in EUR.** Die CSV hat keine Währungsspalte: Jeder Betrag wird
  als Euro gelesen, und die Geldkonten und Wertpapiere, die der Import aus ihr
  anlegt, sind EUR.
- **Wertpapiere nur über den Namen.** Die CSV enthält keine ISIN, WKN und
  kein Tickersymbol, also ordnet der Import ein Wertpapier allein über seinen
  Namen zu, die letzte Stufe der Zuordnungsleiter (siehe „Wertpapier-Matching
  und der Zuordnungsschritt“ unten). Ein in Portfolio Performance umbenanntes
  Wertpapier wird nicht gefunden und als neues angeboten, das du in der
  Vorschau umordnen kannst; zwei Wertpapiere mit einem Namen sind eine
  Entscheidung, nach der die Vorschau fragt.

**Betrag ist der Bruttowert, Gesamtpreis das Geld.** Portfolio Performance
schreibt in den `Betrag` einer Zeile den Wert vor Gebühren und Steuern und in
den `Gesamtpreis` das Geld, das geflossen ist. Bei den Typen, die Geld vom
Konto abziehen (*Kauf*, *Entnahme*, *Gebühren*, *Steuern*, *Umbuchung
(Ausgang)*), ist der Gesamtpreis der Betrag zuzüglich `Gebühren` und
`Steuern`; bei den Typen, die Geld gutschreiben (*Verkauf*, *Dividende*,
*Zinsen*, *Einlage*, *Steuerrückerstattung*, *Umbuchung (Eingang)*), ist er
der Betrag abzüglich beider. Negative Steuern zählen mit ihrem Vorzeichen.
Der Import bucht den Gesamtpreis und prüft ihn auf den Cent gegen Betrag,
Gebühren und Steuern. Eine Zeile, in der sie nicht zusammenpassen, bleibt mit
einer Parser-Warnung draußen, die die Zellen so zitiert, wie die Datei sie
schreibt, und den Gesamtpreis nennt, den sie ergeben, in der Schreibweise der
Datei — bei einem *Kauf*: *Gesamtpreis 1.510,00 passt nicht zu Betrag
1.502,50 und Gebühren 2,50 (erwartet 1.505,00) — Zeile nicht übernommen*; der
Import rät nicht, welche Zelle falsch ist. Eine Zeile mit leerem Gesamtpreis, und jede Zeile einer Datei ohne diese
Spalte, wird als von einem Konverter geschriebene Datei gelesen und bucht
ihren Betrag als Geld: So lehrt es der Prompt `import_converter`. Eine
Steuererstattung, die ein negativer Wert in `Steuern` abspaltet, wird neben
ihrer Zeile gebucht, und beide zusammen bewegen den Gesamtpreis, in einer
Konverter-Zeile den Betrag (siehe „Eine negative Steuer in einer Zeile“
unten).

Ein Export, der importiert wurde, bevor Portfolixir den Gesamtpreis las,
behält seine Inhalts-Hashes, also bucht ihn erneut abzulegen nichts. Seine
Zeilen behalten den Bruttowert aus Portfolio Performance als Geld: Jede Zeile
mit Gebühren oder Steuern liegt um genau diese daneben, und ihr Geldkonto mit
ihr. Dieselbe Datei erneut abzulegen, listet diese Zeilen in der Vorschau
auf, und diese Liste zu bestätigen, korrigiert sie (siehe
[Bereits importiert, mit anderem Betrag](#bereits-importiert-mit-anderem-betrag)
unten).

Für andere Währungen und die Zuordnung über die ISIN exportiere **JSON v1**:
Es trägt eine Währung je Zeile und je Wertpapier ISIN, WKN und Tickersymbol.

#### Eine negative Steuer in einer Zeile

Portfolio Performance kann eine Steuererstattung innerhalb einer Buchung
festhalten, als negative Steuer: ein Verkauf, dessen Verlust Steuer erstattet,
oder eine Dividende, deren einbehaltene Steuer korrigiert wurde. Der Import
bucht sie in jedem Format als **Steuererstattung neben ihrer Buchung**. Das
Geld der Zeile enthält die Erstattung schon (der `amount` einer JSON-Zeile,
der `Gesamtpreis` einer CSV-Zeile, der `Betrag` einer von einem Konverter
geschriebenen Zeile), also wird der Buchung selbst dieses Geld abzüglich der
Erstattung gutgeschrieben, bei einem Kauf zuzüglich der Erstattung belastet.
Beide zusammen bewegen genau das Geld der Zeile, und jedes Konto endet auf
dem Saldo, den Portfolio Performance zeigt. Ein JSON-Handel erhält seinen
Kurs aus dem Bruttowert, wie Portfolio Performance ihn bildet, also lässt das
realisierte Ergebnis eines Verkaufs die Erstattung draußen: Die Erstattung ist
ein eigener Ertrag.

Eine Gutschrift, die nach Abzug der Erstattung nichts oder weniger buchen
würde (eine wertlose Position, zu einem symbolischen Kurs verkauft, deren
Verlust Steuer erstattet), bleibt mit einer Parser-Warnung draußen, wie unten
beschrieben, deren Abhilfe lautet: den Verkauf von Hand buchen, die
Erstattung als eigene Steuererstattung. Das eigene Geld eines Verkaufs muss
über null liegen, also heißt „von Hand“ drei Buchungen: der Verkauf zu seinem
`Betrag`, ohne Gebühren und Steuern; seine `Gebühren` als Gebührenbuchung;
und die Erstattung als Steuererstattung. Zusammen bewegen sie den
`Gesamtpreis` der Zeile. Für eine Zeile mit Betrag 7,50, Gebühren 9,90,
Steuern -12,40 und Gesamtpreis 10,00 heißt das: der Verkauf mit 7,50
gutgeschrieben, die Gebühr mit 9,90 belastet und die Erstattung mit 12,40
gutgeschrieben, 7,50 - 9,90 + 12,40 = 10,00.

Noch bucht keine Maske eine Gebühr oder eine Steuererstattung (Issue #1206).
Buche sie als Zeilen einer CSV in der deutschen Form des Exports, je eine
Zeile, oder über die API (`POST /api/v1/transactions` mit den Typen `sell`,
`fee` und `tax_refund`) oder den MCP-Begleiter
(`portfolixir.transactions.create`):

```text
Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
2024-06-14 15:30:00;Verkauf;Arbolia Inc.;750;0,01;7,50;;;7,50;Test-Depot;Test-Cash;;
2024-06-14 15:30:00;Gebühren;;;;9,90;;;9,90;Test-Cash;;;
2024-06-14 15:30:00;Steuerrückerstattung;;;;12,40;;;12,40;Test-Cash;;;
```

Gib den Zeilen Datum, Wertpapier, Stückzahl und Konten der zurückgewiesenen
Zeile, lege die Datei wie einen Export ab und ordne ihr Depot und ihr
Verrechnungskonto denen zu, auf denen der Verkauf bucht. Wurde eine solche
Zeile importiert, bevor Portfolixir sie zurückwies, sagt ihre Warnung
stattdessen, dass sie bereits importiert ist, und verweist auf ihre Zeile
unter „Bereits importiert, mit anderem Betrag“, wo ihre Beträge und die
Abhilfe von Hand stehen (siehe unten): nicht noch einmal erfassen.

**Eine Lieferung oder Umbuchung mit Steuererstattung.** Eine negative Steuer
auf einer Ein- oder Auslieferung, einer Wertpapierumbuchung oder einer
Umbuchung wird mit einer Parser-Warnung ausgelassen, in jedem Format, und der
Rest der Datei wird importiert. Eine Lieferung oder Wertpapierumbuchung bewegt
kein Geld, die Erstattung hätte also kein Konto; eine Umbuchung bewegt ihr
Geld zwischen zwei Konten, und eine von ihr abgespaltene Erstattung landete
nur auf einer Seite, das empfangende Konto um die Erstattung zu hoch.
Portfolio Performance bewegt für eine Lieferung kein Geld und für eine
Umbuchung nur ihren Betrag. Die Warnung nennt die Zeile und was zu tun ist:
die Lieferung oder Umbuchung ohne die Erstattung von Hand buchen (eine
Umbuchung mit dem Betrag, den Portfolio Performance als bewegt zeigt, dem
`Gesamtpreis` einer CSV-Zeile oder dem `amount` einer JSON-Zeile) und, nur
wenn Geld geflossen ist, das als eigene Steuererstattung. Bisher ließ eine
solche Lieferung die ganze Datei beim Bestätigen scheitern. Eine so früher
importierte Umbuchung sagt stattdessen, dass sie bereits importiert ist, und
verweist auf ihre Zeile unter „Bereits importiert, mit anderem Betrag“: nicht
noch einmal buchen.

**Eine Gebührenerstattung.** Eine JSON-Zeile mit einer negativen Gebühr wird
mit einer Parser-Warnung ausgelassen, bis Portfolixir eine Art für eine
erstattete Gebühr hat (Issue #1177). Die Warnung nennt die erstattete Gebühr
und die Gebühren abzüglich der Erstattung, die Nettogebühr, die Portfolio
Performance zeigt: die Zeile mit dieser Nettogebühr von Hand buchen, mit dem
Geldbetrag, den Portfolio Performance zeigt. Ist die Erstattung größer als die
Gebühren, läge die Nettogebühr unter null, was das Hauptbuch ablehnt: die
Warnung sagt dann, was einzugeben ist, um den `amount`, den Gesamtpreis, ohne
Gebühr zu buchen. Die Buchungsmaske bucht einen Kauf oder Verkauf in der
Währung seines Wertpapiers als Stück × Kurs, die Warnung nennt also den Kurs,
den Gesamtpreis geteilt durch die Stückzahl (1.003,00 für 10 Stück: der Kurs
100,30); ein Kauf oder Verkauf über Währungen hinweg, wobei eine Zeile ohne
`currency` als EUR zählt, nimmt den Gesamtpreis als Abrechnungsbetrag; jede
andere Buchung als ihren Geldbetrag. Bisher zählte der Import die erstattete
Gebühr zu den Gebühren: ein solcher Kauf buchte seinen Geldbetrag richtig, aber eine zu hohe Gebühr und
einen zu niedrigen Kurs. Eine so früher importierte Zeile sagt, dass sie
bereits importiert ist, und nennt ihre gespeicherten Gebühren, die vorerst
bleiben, wie sie sind. Nur wenn dieselbe Zeile auch eine negative Steuer
trägt, weicht ein gespeicherter Kontobetrag ab: Die Zeile steht dann unter
„Bereits importiert, mit anderem Betrag“, ihre Warnung verweist dorthin, und
ihre Abhilfe setzt den Betrag der Buchung von Hand und lässt ihre Gebühren.
Eine CSV ist nicht betroffen: die `Gebühren` von Portfolio Performance
verrechnen die Gebührenposten, eine Zeile, deren Posten unter null fallen,
scheitert also an der `Gesamtpreis`-Prüfung oben, und eine negative `Gebühren`
eines Konverters gilt als ihre Gebühr.

**Eine Zahl, die auf 0 rundet.** Das Hauptbuch führt Geld auf sechs
Nachkommastellen, und der Import liest jede Zahl so, wie das Hauptbuch sie
führt. Der Rest, den die binären Gleitkommazahlen eines Konverters in einer
Steuer oder einer Gebühr lassen (`-2.2e-16`), ist deshalb keine Erstattung,
und ein Betrag, der auf 0 rundet, ist ein Betrag von 0: ein Kauf, eine
Entnahme, eine Gebühr, eine Steuer oder eine Umbuchung mit einem solchen
Betrag wird übersprungen und im Ergebnis aufgeführt, und jede andere Zeile,
die Geld bewegt, wird ausgelassen wie eine Gutschrift, die nichts buchen würde
(siehe unten). Vorher war eine solche Zeile in der Vorschau fehlerfrei, und
die Bestätigung lehnte dann die ganze Datei ab.

**Eine abgelehnte Zeile, die schon gebucht ist** (Issue #1219). Wurde die
Abhilfe einer Warnung befolgt und die Lieferung, die Umbuchung oder die Zeile
mit Gebührenerstattung von Hand gebucht, findet ein erneutes Ablegen
desselben Exports diese Buchung an ihren Zahlen: Datum, Art, Wertpapier,
Konten, Stückzahl und der Geldbetrag, den Portfolio Performance zeigt. Die
Warnung behält ihren Grund und sagt anstelle der Abhilfe *— bereits gebucht:
Kauf vom 03.03.2026, Arbolia Inc., 10 Stück, -1.003,00 EUR auf Test-Cash,
von Hand erfasst. Die Buchung nicht noch einmal erfassen.* Eine Buchung aus
einem früheren Export, der sich seither verschoben hat (eine Uhrzeit, eine
hinzugekommene ISIN), wird ebenso gefunden und heißt *importiert*. Zwei
Buchungen mit denselben Zahlen werden beide genannt, keine wird gewählt:
prüfen, welche die der Zeile ist. Eine Gutschrift, die nichts oder weniger
buchen würde, behält ihre Abhilfe, weil ihre Buchung von Hand einen
Geldbetrag bewegt, den die Datei nicht nennt.

Eine Historie, die importiert wurde, bevor Portfolixir die Erstattung aus
ihrer Buchung nahm, hat eine solche Erstattung doppelt gezählt, neben einer
Buchung, die sie schon enthielt, und einen JSON-Verkauf mit ihr bewertet.
Denselben Export erneut abzulegen, bucht nichts doppelt. Um diese Buchungen
zu korrigieren, lege den Export erneut ab, oder einen frischen Export
derselben Historie aus Portfolio Performance, und bestätige den
Korrekturabschnitt, den seine Vorschau zeigt (siehe
[Bereits importiert, mit anderem Betrag](#bereits-importiert-mit-anderem-betrag)
unten).

#### Dateien und Zeilen, die die Vorschau ablehnt

Eine Datei, die die Vorschau nicht sicher halten kann, wird als Ganzes
abgelehnt, bevor etwas für den nächsten Besuch aufbewahrt wird. Der Grund steht
mit seiner Abhilfe im Meldungsband über dem Ablagefeld, und das Ablagefeld
nimmt sofort die nächste Datei:

- **Eine Datei, die nicht in UTF-8 kodiert ist**, wie sie oft entsteht, wenn
  eine Tabellenkalkulation einen Export neu gespeichert hat: in Portfolio
  Performance neu exportieren und die Datei ablegen, ohne sie vorher in einer
  Tabellenkalkulation zu öffnen.
- **Eine Datei mit zu vielen unterschiedlichen Konto-, Depot- oder
  Wertpapiernamen** für eine Vorschau, weit mehr, als ein gewöhnlicher Export
  enthält: in Portfolio Performance kleinere Exporte anlegen, etwa je Konto
  oder Depot, und nacheinander importieren.
- **Eine Datei, die mehr Einträge ergibt, als der Import fasst**, gezählt
  jede Zeile und jede Steuererstattung, die eine Zeile abspaltet: den Export in
  Portfolio Performance teilen, etwa nach Jahren.

Eine einzelne Zeile, die der Import nie buchen könnte, ist stattdessen eine
Parser-Warnung: Sie steht mit ihrer Zeilennummer in der Notiz, zählt nicht
zu den Einträgen, und der Rest der Datei wird angezeigt und importiert. Ein
Wertpapiereintrag, der nichts benennt (kein Name, keine ISIN, WKN oder kein
Ticker), ist eine solche Zeile: *Wertpapier ohne Name und ohne ISIN — Zeile
nicht übernommen*. Ebenso eine Zeile mit einem Wert, den keine Spalte des
Ledgers hält (ein Betrag, eine Gebühr, eine Steuer, eine abgespaltene
Steuererstattung oder ein abgeleiteter Kurs mit mehr Stellen vor dem Komma,
als die Spalte nach dem Runden auf ihre Nachkommastellen fasst), eine Zahl, die
der Parser nicht lesen kann, eine CSV-Zeile, deren Gesamtpreis nicht zu Betrag,
Gebühren und Steuern passt (siehe oben), und eine Transaktion mit mehr
Gebühren- und Steuerpositionen, als eine Buchung trägt: Jede wird mit Feld und
Zeile benannt und lässt den Import nach dem Bestätigen nie scheitern. Diese
Zeilen bleiben ebenso draußen, jede mit ihrer Zeile benannt:

- **Eine Zeile, deren ISIN keine gültige ISIN ist** (Form oder Prüfziffer,
  auch ein Buchstabe aus einer anderen Schrift), damit ein Doppelgänger nie zu
  einem zweiten Wertpapier wird. Ein Eintrag nur mit WKN oder nur mit Ticker
  ist ein Wertpapier wie jedes andere und wird über die Zuordnungsleiter unten
  aufgelöst.
- **Eine Umbuchung, die kein Konto nennt, auf das sie buchen könnte.** In
  einer CSV braucht eine Umbuchungszeile `Konto` und `Gegenkonto`, für Geld
  oder Stücke, auf jeder Seite: *Umbuchung ohne Gegenkonto — Zeile nicht
  übernommen*, *Umbuchung ohne Konto — Zeile nicht übernommen*. In JSON v1
  ist ein `CASH_TRANSFER` ohne `otherAccount` oder ein `SECURITY_TRANSFER`
  ohne `otherPortfolio` der erste dieser Fälle. Eine Umbuchung, die auf
  beiden Seiten dasselbe Konto nennt, gehört nicht hierher: Sie ist eine
  interne Umbuchung und wird übersprungen und aufgeführt, wie unten
  beschrieben.
- **Ein CSV-*Kauf* oder -*Verkauf* mit leerem `Gegenkonto`**, dem
  Verrechnungskonto, gegen das der Handel abgerechnet wird: *Kauf ohne
  Gegenkonto — Zeile nicht übernommen* oder *Verkauf …*.
- **Jede andere Zeile, die das Konto oder das Depot weglässt, auf das sie
  bucht.** Eine CSV-Zeile jeder Art braucht ihr `Konto`: bei *Kauf*,
  *Verkauf*, *Einlieferung* und *Auslieferung* das Depot, bei jeder anderen
  Zeile das Verrechnungskonto: *Einlage ohne Konto — Zeile nicht
  übernommen*, jede Art in ihren eigenen Worten. In JSON v1 braucht eine
  Zeile, die Geld bewegt, ihr `account` und liest sich ebenso; `PURCHASE`,
  `SALE` und eine Lieferung brauchen ihr `portfolio`, das Depot: *Kauf ohne
  Depot — Zeile nicht übernommen*. Ein `CASH_TRANSFER` ohne sein `account`
  oder ein `SECURITY_TRANSFER` ohne sein `portfolio` ist eine *Umbuchung ohne
  Konto*. Ein Name, den die Buchung nicht braucht, etwa das `portfolio` einer
  Dividende oder das `account` einer Lieferung, darf fehlen. Bisher sah eine
  solche Zeile in der Vorschau unauffällig aus, und das Bestätigen lehnte
  dann die ganze Datei ab.
- **Eine Gutschrift, die nichts oder weniger buchen würde**: ein Verkauf, eine
  Dividende, Zinsen, eine Einlage oder eine Steuerrückerstattung, deren Geld
  nach Abzug der abgespaltenen Steuererstattung (siehe „Eine negative Steuer
  in einer Zeile“ oben) oder schon für sich 0 oder weniger ist. Der Import
  bucht nur einen positiven Betrag, würde die Zeile also sonst überspringen,
  und die Position eines Verkaufs bliebe im Bestand: *Verkauf mit
  Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 —
  Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als
  eigene Steuererstattung.*, ohne Erstattung *Verkauf mit Gesamtpreis -4,90:
  Dem Verkauf bliebe nichts — Zeile nicht übernommen. Den Verkauf von Hand
  buchen.* Jede andere Gutschrift heißt *Buchung*, wo ein Verkauf *Verkauf*
  heißt (*Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile
  nicht übernommen. Die Buchung von Hand erfassen.*). Eine Konverter-Zeile
  nennt ihren `Betrag`; eine JSON-Zeile nennt ihren `amount` als
  Gesamtpreis, ihre Zahlen in der Schreibweise der Seite (*20,10*, auf
  Englisch *20.10*), die einer CSV-Zeile so, wie die Datei sie schreibt.
- **Eine Lieferung oder Umbuchung mit Steuererstattung** (siehe „Eine
  negative Steuer in einer Zeile“ oben), in jedem Format: *Einlieferung mit
  Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, die Erstattung
  hätte kein Konto — Zeile nicht übernommen. Die Einlieferung ohne sie von
  Hand buchen; ist Geld geflossen, das als eigene Steuererstattung.* Eine
  Auslieferung und eine Wertpapierumbuchung lauten ebenso in ihren eigenen
  Worten; eine Umbuchung, gleich welche Seite, lautet *Umbuchung mit
  Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei Konten,
  eine abgespaltene Erstattung landete nur auf einer Seite — Zeile nicht
  übernommen. Die Umbuchung ohne sie von Hand buchen; ist Geld geflossen,
  das als eigene Steuererstattung.*
- **Eine JSON-Zeile mit einer negativen Gebühr**, eine Gebührenerstattung:
  *Buchung mit einer negativen Gebühr (-2,00): Eine Gebührenerstattung bucht
  der Import noch nicht — Zeile nicht übernommen. Die Buchung von Hand
  erfassen, mit den Gebühren abzüglich der Erstattung (3,00).* Ein Verkauf
  lautet *Verkauf … Den Verkauf von Hand buchen, …*. Sie wird vor den
  Gründen oben genannt.
- **Eine Zeile einer Art, die auf ein Wertpapier bucht, ohne eines** (Issue
  #1305): eine *Dividende*, ein *Kauf*, ein *Verkauf*, eine Lieferung oder
  eine *Umbuchung (Wertpapier)* mit leerem `Wertpapier`, in JSON v1 ein
  `DIVIDEND`, `PURCHASE`, `SALE`, `INBOUND_DELIVERY`, `OUTBOUND_DELIVERY`
  oder `SECURITY_TRANSFER` ohne `security`: *Dividende ohne Wertpapier —
  Zeile nicht übernommen*, jede Art in ihren eigenen Worten. Bisher sah eine
  solche Zeile in der Vorschau unauffällig aus, und das Bestätigen lehnte
  dann die ganze Datei ab. Zinsen, Gebühren und Steuern buchen mit oder ohne
  Wertpapier.
- **Eine JSON-Zeile, die Geld bewegt, mit negativem `amount`** (Issue
  #1307): Portfolio Performance schreibt den Betrag ohne Vorzeichen, die Art
  trägt es. *Entnahme mit negativem Betrag (-10,00): den Betrag ohne
  Vorzeichen angeben, die Art trägt es — Zeile nicht übernommen*, jede Art
  in ihren eigenen Worten. `10.00` schreiben und die Datei erneut ablegen.
  Sie wird vor den Gründen oben genannt.
- **Eine Zeile, die Stücke bewegt, aber keine positive Zahl davon.** Ein
  *Kauf*, ein *Verkauf*, eine Lieferung und eine Umbuchung eines Wertpapiers
  brauchen ein `Stück` über 0, in JSON v1 `shares` über 0: *Kauf ohne
  Stückzahl über 0 — Zeile nicht übernommen*, jede Art in ihren eigenen
  Worten. Eine Dividende darf ihre Stückzahl weglassen.
- **Ein Handel, dessen Kurs fehlt oder unter 0 läge.** In einer CSV braucht
  ein *Kauf* oder *Verkauf* seinen `Kurs`: *Kauf ohne Kurs von mindestens 0 —
  Zeile nicht übernommen*; eine Lieferung darf ihn weglassen, und einer unter
  0 ist *Einlieferung mit einem Kurs unter 0 — Zeile nicht übernommen*. In
  JSON v1 ergibt sich der Kurs eines Kaufs aus seinem `amount`, dem gezahlten
  Geld samt Gebühren und Steuern; ein `amount` darunter wird also abgelehnt:
  *Kauf mit einem Betrag von 5,00, weniger als seine Gebühren und Steuern von
  9,90: Der Betrag ist das gezahlte Geld einschließlich Gebühren und Steuern —
  Zeile nicht übernommen*. Ein Kurs von 0, eine Gratiszuteilung oder eine
  wertlose Ausbuchung, wird importiert. Bisher sah eine Zeile mit einem der
  beiden Fehler in der Vorschau unauffällig aus, und das Bestätigen lehnte
  dann die ganze Datei ab.
- **Eine JSON-Zeile, deren `time` der Parser nicht lesen kann** (Issue
  #1306): *Uhrzeit „9:15 AM“ nicht lesbar: HH:MM oder HH:MM:SS angeben —
  Zeile nicht übernommen*. Die Uhrzeit gehört zu dem, was zwei Buchungen
  unterscheidet; als keine Uhrzeit gelesen, zählten zwei Zeilen desselben
  Tages, die sich nur darin unterscheiden, als eine Buchung. Sie als `09:15`
  oder `09:15:00` schreiben und die Datei erneut ablegen; eine Zeile ohne
  Uhrzeit oder mit leerer wird wie bisher importiert.
- **Eine CSV-Zeile, deren Uhrzeit in `Datum` der Parser nicht lesen kann**
  (Issue #1370): *Uhrzeit „9:15 AM“ nicht lesbar: HH:MM:SS angeben — Zeile
  nicht übernommen*, aus demselben Grund. `Datum` so schreiben, wie
  Portfolio Performance es schreibt, `2025-03-03 09:15:00`, und die Datei
  erneut ablegen; ein `Datum` ohne Uhrzeit oder mit leerer wird wie bisher
  importiert, ebenso jede Uhrzeit, die der Import bisher gelesen hat. Eine
  Uhrzeit ohne Sekunden, `09:15`, wird ebenfalls abgelehnt: Der Import las
  sie bisher als keine Uhrzeit, eine früher daraus importierte Zeile ist
  also ohne gespeichert, und sie jetzt zu lesen, buchte diese Zeile ein
  zweites Mal.
- **Eine JSON-Zeile, deren Währung Portfolixir nicht unterstützt**, benannt so,
  wie die Datei sie schreibt, in Großbuchstaben: *Währung „EURO“ wird nicht
  unterstützt — Zeile nicht übernommen* für die Währung der Buchung und
  *Wertpapierwährung „XEU“ wird nicht unterstützt — Zeile nicht übernommen*
  auf jeder Zeile, die ein Wertpapier in einer solchen Währung nennt.
  Portfolixir unterstützt die Währungen, die der Wertpapier-Dialog unter
  *Währung* anbietet (EUR, USD, GBP, CHF, die übrigen dort gelisteten
  ISO-Codes und GBX für Pence). Ein echter Code außerhalb dieser Liste, etwa
  THB, wird wie ein falsch geschriebener abgelehnt, weil nichts in der Instanz
  ihn bewerten könnte: den Code mit dieser Liste abgleichen und damit rechnen,
  dass solche Zeilen draußen bleiben, während der Rest der Datei importiert
  wird. Eine Zeile ohne Währung oder mit leerer bucht weiter in der Vorgabe,
  EUR; ein klein geschriebener Code wie `usd` wird als `USD` gelesen. Eine
  CSV-Zeile bucht in EUR und wird nie wegen ihrer Währung abgelehnt.

Ein JSON-Wertpapier, dessen Ticker der Katalog ablehnen würde (ein
Leerzeichen, `/`, `?`, `#`, `%`, nur Punkte oder mehr als 64 Zeichen), wird
ohne ihn importiert: Eine Parser-Warnung nennt das Wertpapier, jede Zeile der
Datei wird importiert, und der Ticker lässt sich danach am Wertpapier
erfassen.

Eine Vorschau wird für den nächsten Besuch (Sprachwechsel, Neuladen) erst
aufbewahrt, wenn sie einmal angezeigt wurde, und nur, solange sie dafür nicht
zu groß ist: Die Vorschau einer sehr großen Datei wird nicht aufbewahrt, und
der nächste Besuch zeigt wieder das Ablagefeld. Eine aufbewahrte Vorschau
kehrt so zurück, wie sie beim Ablegen der Datei berechnet wurde, mit den
seither vorgenommenen Korrekturen; das Bestätigen prüft sie erneut gegen den
aktuellen Datenbestand.

#### Umbuchungen in einer Portfolio-Performance-CSV

Portfolio Performance benennt eine Umbuchung nach ihrer Seite: *Umbuchung
(Ausgang)* ist die Seite, die das Geld oder die Stücke verlassen, *Umbuchung
(Eingang)* die Seite, die sie erreichen. `Konto` ist immer das eigene Konto
oder Depot der Zeile, `Gegenkonto` die andere Seite. Eine Umbuchungszeile, die
ein Wertpapier nennt, bewegt Stücke zwischen zwei Depots; eine ohne Wertpapier
bewegt Geld zwischen zwei Verrechnungskonten. Der Import bucht jede Umbuchung
einmal, in der Richtung, in die sie ging:

- Der Export **Alle Buchungen** von Portfolio Performance schreibt nur die
  Ausgangsseite, eine Zeile je Umbuchung. Er ist der Export der Wahl.
- Die eigene Buchungsliste eines Kontos oder eines Wertpapiers in Portfolio
  Performance schreibt auch die Eingangsseite. Eine Datei, die nur diese Seite
  trägt, bucht die Umbuchung von `Gegenkonto` nach `Konto`.
- Eine Datei mit **beiden Seiten** einer Umbuchung, etwa aus den Listen zweier
  Konten zusammengesetzt, bucht sie einmal, aus der Ausgangszeile. Die
  Eingangszeile steht unter den Parser-Warnungen, mit der Zeile, aus der
  gebucht wurde. Zwei Seiten gehören nur zusammen, wenn Datum, Uhrzeit,
  Wertpapier, Stückzahl, Betrag und beide Namen übereinstimmen; zwei
  verschiedene Umbuchungen werden also nie eins. Eine Umbuchung zwischen
  Konten in zwei Währungen trägt zwei verschiedene Beträge und wird nicht
  gepaart; der CSV-Import bucht ohnehin nur in EUR, JSON v1 ist das Format für
  andere Währungen.

**Importe mit Release 2026.10.3 oder früher haben Umbuchungen anders
gelesen.** Drei Arten von Buchungen daraus sind falsch:

1. **Eine Umbuchung zwischen zwei Depots** aus dem Export Alle Buchungen
   wurde als Geldumbuchung zwischen zwei Verrechnungskonten mit den Namen der
   Depots gebucht, und die Stücke blieben im abgebenden Depot. Das Zeichen
   dafür ist ein Verrechnungskonto mit dem Namen eines Depots auf der Seite
   Konten.
2. **Eine Eingangsseite allein** wurde in der Gegenrichtung gebucht.
3. **Beide Seiten einer Umbuchung** wurden zweimal gebucht, je einmal in jede
   Richtung. Die beiden heben sich auf, also zeigt kein Saldo die Umbuchung.
   In der Buchungshistorie nach dem Typ *Umbuchung* filtern: Zwei Umbuchungen
   an einem Datum, mit einem Betrag, zwischen denselben zwei Konten in
   Gegenrichtung sind ein solches Paar.

Um eine früher importierte Datei zu prüfen, diese auf der Seite Importe erneut
ablegen. Eine bereits importierte Datei zeigt in der Vorschau *nichts
anzulegen*; eine Zeile, die die Vorschau jetzt als neu zählt, ist eine
Umbuchung, die der frühere Import anders gelesen hat (Fälle 1 und 2 und Fall 3
zwischen zwei Depots). Die
falsche Buchung vor dem Übernehmen entfernen: mit **Löschen…** in ihrem
Zeilenmenü in der Historie oder über die API oder den MCP-Begleiter löschen
(`DELETE /api/v1/transactions/:id`, `portfolixir.transactions.delete`), dann
die Datei übernehmen, die die
Umbuchung so bucht, wie sie ging. Ein Verrechnungskonto mit dem Namen eines
Depots hält danach nichts mehr und kann gelöscht werden. Fall 3 zwischen zwei
Verrechnungskonten braucht keinen erneuten Import: die Buchung in der falschen
Richtung löschen; die Ausgangszeile der Datei bleibt die bereits importierte.
Fall 3 zwischen zwei Depots hat beide Seiten als Umbuchungen der Art gebucht,
die Fall 1 beschreibt: beide löschen, dann die Datei übernehmen, die eine
Wertpapierumbuchung bucht. Ob eine Instanz solche
Buchungen hat, sagt Portfolixir nicht von selbst; die Prüfung oben ist Sache
des Betreibers.

#### Was ein erneuter Import bewahrt

Das erneute Anwenden **desselben** Portfolio-Performance-Exports ist ein
**No-op per Inhalts-Hash**: Jede bereits vorhandene Transaktionszeile wird
als Duplikat übersprungen, kein Wertpapier wird doppelt angelegt, und nichts,
was nach dem ersten Import in Portfolixir gepflegt wurde, wird angefasst.
Auf synthetischen Fixtures verifiziert und als dauerhafter Regressionstest
festgehalten, überstehen die folgenden Dinge einen erneuten Import
unverändert, mit denselben ids und exakten Werten:

- Klassifizierungs-Zuordnungen (eigene Bäume und die Kategorien, in denen ein
  Wertpapier sitzt);
- jede Zielplan-Version mit ihren Kategorie- und Positionszielgewichten sowie
  das Cash-Ziel;
- die Notiz und die Attribute jedes Wertpapiers, einschließlich eigener
  Attributschlüssel;
- das Research-Log des Wertpapiers (die Einträge des Tabs „Research“ und der
  daraus abgeleitete Thesenstand);
- Wertpapier-ids und ihr `updated_at` — nichts wird stillschweigend
  überschrieben.

Ein **veränderter** erneuter Import (ein umbenanntes Wertpapier, ein erfasster
ISIN-Wechsel) hält dieselbe Garantie für die zugeordneten Wertpapiere; die eine
wirklich neue Buchung landet, sonst ändert sich nichts. Was diese Garantie
**nicht** abdeckt, ist eine in der Quelle geänderte Buchung: Eine bearbeitete
Transaktion hasht anders und wird als neue Zeile neben der alten importiert —
die alte Buchung von Hand entfernen oder korrigieren. Dieselbe Aussage steht
in der [API- und MCP-Referenz](/de/integration/api-and-mcp.html), damit ein Agent
sie dort liest, wo er die Endpunkte liest.

#### Was ein erneuter Import zuerst prüft (ADR-0050)

Der Inhalts-Hash jeder Zeile wird geprüft, **bevor irgendetwas aufgelöst oder
angelegt wird**. Eine Zeile, die die Datenbank schon hält, steht bei den bereits
gebuchten Datensätzen und legt nichts an: kein Wertpapier, kein Konto, keine
Transaktion. Dasselbe gilt für eine Zeile, die eine Zusammenführung entfernt
hat: Ihr Hash bleibt als **stillgelegter Inhalts-Hash** erhalten, und das
Ergebnis nennt ihn so.

Verrechnungskonten und Depots entstehen **mit ihrer ersten importierten
Buchung**, nie vorab. Ein Konto, das auf *+ Neu anlegen* zugeordnet ist und
dessen Zeilen alle schon gebucht oder aus einem anderen Grund übersprungen
sind, wird nicht angelegt, und der Bucket-Tag landet auf genau den Konten, die
der Import angelegt hat. Ein importiertes Konto umzubenennen und denselben
Export erneut abzulegen, legt kein leeres Konto unter dem alten Namen an.

**Konten werden über den Namen gefunden, dann über einen früheren Namen.** Die
Vorschau belegt jedes Verrechnungskonto und Depot der Datei mit dem Konto
genau dieses Namens vor, sonst mit dem Konto, das ihn als früheren Namen trägt
(siehe [Konten und Depots](/de/handbook/accounts-and-depots.html#konten-und-depots)). Eine Umbenennung behält den
bisherigen Namen, sodass auch ein Export, der sich in Portfolio Performance
verändert hat (eine andere Nachkommagenauigkeit, eine bearbeitete Buchung),
das umbenannte Konto findet und nichts doppelt bucht. Ein Name, den zwei
Konten tragen, wird mit nichts vorbelegt: Die Auswahl zeigt *Entscheiden…*,
und der Import wartet, bis das Konto gewählt ist; er rät nie. Wird eine
Vorbelegung auf ein Konto anderen Namens geändert, wird die Zuordnung
standardmäßig **gemerkt**: Der Name wird früherer Name dieses Kontos, den ein
Import selbst zuordnet, sobald eine Buchung unter dem Namen importiert ist
(siehe *Ein Name, unter dem nichts importiert ist* unten). Eine unveränderte
Vorbelegung merkt nichts. Ist der Name der Name eines anderen Kontos, gilt die Wahl nur für
diesen Import. Ist er früherer Name eines anderen Kontos, **verschiebt** das
Merken ihn, und die Zeile sagt das vor dem Bestätigen (*„X“ wird früherer Name
von A und ist dann kein früherer Name von B mehr*). Das Kästchen **Zuordnung
merken** der Zeile — angehakt und nur dort gezeigt, wo Sie eine Vorbelegung
geändert haben — lässt die Zuordnung für diesen Import allein gelten, wenn Sie
es abwählen. Wird ein in der Vorschau zugeordnetes Konto vor dem
Bestätigen zusammengeführt oder gelöscht, hält der Import an, bevor er etwas
schreibt, und die Kontenzuordnung wird neu vorbelegt.

**Ein Name, unter dem nichts importiert ist.** Konto- und Depotnamen gehen in
den Inhalts-Hash jeder Zeile ein; wird ein Konto oder ein Depot in Portfolio
Performance umbenannt und erneut exportiert, gleicht daher keine Zeile unter
dem neuen Namen einer gespeicherten Buchung. Gleicht keine Zeile eines Namens
einer gespeicherten Buchung, während die anderen Namen der Datei es tun, rät
die Vorschau nicht, wohin der Name gehört: Die Auswahl zeigt *Entscheiden…*,
gleich womit der Name sonst vorbelegt worden wäre — *+ Neu anlegen* oder ein
Konto, das ihn als Namen oder als früheren Namen trägt —, und die Zeile sagt
*Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen
dieser Datei schon. Wurde das Konto in Portfolio Performance umbenannt, hier
das bestehende Konto wählen, sonst „+ Neu anlegen“.* (bei einem Depot *das
bestehende Depot*). **Import bestätigen** wartet, bis Sie wählen, und der
Hinweis „Vor dem Import noch zuzuordnen“ darüber nennt die Zeile. Wählen Sie
das bestehende Konto, das umbenannt wurde: Seine früheren Buchungen werden als
bereits gebucht erkannt, nichts wird doppelt gebucht, und **Zuordnung merken**
(angehakt) behält den neuen Namen als früheren Namen dieses Kontos, den ein
Import selbst zuordnet, sobald eine Buchung unter dem neuen Namen importiert
ist. Ein früherer Name allein bürgt für nichts: eine spätere Datei, die unter
dem neuen Namen eine neue Buchung bringt, fragt noch einmal, und dasselbe
Konto erneut zu wählen, bucht weiterhin nichts doppelt. *+ Neu anlegen* bucht
die Zeilen auf ein neues Konto; wählen Sie es nur für ein Konto, das wirklich
neu ist. Ein erster Import und eine Datei, in der kein Name oder jeder Name
gespeicherten Buchungen gleicht, wird wie bisher vorbelegt.

Die Vorschau zählt zuerst nach Inhalts-Hash, dann im Hintergrund so, wie der
Import laufen wird. Bis diese Antwort da ist, bleibt eine solche Zeile
zurückgehalten, und ihre Zahl lautet *vorläufig · wird neu berechnet*. Ist
jede Buchung unter dem Namen bereits auf dem Konto gebucht, zu dem der Name
führt (ein erneuter Export mit verschobenen Uhrzeiten, ein Konto, das in
Portfolixir und in Portfolio Performance gleich umbenannt wurde, oder dieselbe
Datei noch einmal, nachdem Sie die Zuordnung gemerkt haben), wird die Zeile
mit diesem Konto vorbelegt, sobald die Zählung verfeinert ist, sofern Sie
nicht schon gewählt haben. Bricht die Zählung ab, etwa an einem Namen, den
zwei Konten tragen, oder weil im Portfolio gerade eine Umbenennung, eine
Zusammenführung oder ein anderer Import läuft, bleibt jede solche Zeile
zurückgehalten.

**Eine Datei, die bereits in ein anderes Portfolio importiert ist.** Die
Import-Seite bucht in Ihr Standardportfolio, und der Import erkennt eine
Buchung an ihrem Inhalt innerhalb eines Portfolios. Eine Datei, deren
Buchungen ein anderes Portfolio schon enthält — dort von einem Agenten, einem
Skript oder vor einem Wechsel des Standards importiert —, würde deshalb ein
zweites Mal buchen. Die Vorschau liest jedes Portfolio und hält solche
Buchungen zurück: An ihrem Kopf steht je Portfolio ein Hinweis, etwa
*Bereits im Portfolio „Anleihen“ importiert: 4 Einträge — nicht übernommen*,
der sich öffnet und sie auflistet (Datum, Art, Konto und Wertpapier,
Betrag). Die Zeilen der Zuordnung zählen sie als *4 Buchungen in „Anleihen“
importiert*, und eine Zeile ohne weitere Buchungen verlangt keine Wahl.
**Import bestätigen** bucht keine davon, und die Abschlussseite nennt sie
noch einmal. Führen Sie die Historie mit Absicht in beiden Portfolios,
schalten Sie unter dem Hinweis *Trotzdem übernehmen* ein: Das bucht die
ganze Gruppe ein zweites Mal, in Ihr Standardportfolio, und das andere
Portfolio behält seine. Jede Buchung wird dort trotzdem nur einmal gebucht;
ein erneutes Ablegen der Datei findet sie bereits importiert.

**Was jede Zeile des Zuordnungsschritts sagt.** Jedes Verrechnungskonto und
Depot der Datei zählt seine Buchungen: wie viele **bereits importiert** sind,
wie viele **interne Umbuchungen entfallen** und wie viele neu sind, oder
*nichts anzulegen*, wenn keine neu ist. Die Zählung ist das, was der Import
unter der Vorbelegung tun wird: Eine Buchung ist bereits importiert, wenn ihr
Inhalt einer früher gespeicherten gleicht oder wenn auf dem Konto, zu dem der
Name führt, schon eine Buchung mit demselben Tag, derselben Art und denselben
Beträgen steht — der Fall eines erneut gespeicherten Exports, nachdem Sie
zwei seiner Konten zusammengeführt haben —, und eine Umbuchung zwischen zwei
Namen, die jetzt zu einem Konto führen, entfällt. Ändern Sie eine Wahl (ein
anderes Konto, das Verrechnungskonto eines Depots, ein Wertpapier), zählt die
Vorschau unter Ihrer Wahl neu, sodass die Zeile sagt, was der Import dann
überspringt und bucht: Ein umbenanntes Konto, dem Konto zugeordnet, aus dem
es kam, lautet etwa *12 Buchungen bereits importiert · 1 neu*. Während diese
Zählung läuft, wird die Zahl der Zeile blass, und nach einer halben Sekunde
lautet sie *vor der Wahl gezählt · wird neu berechnet*. Unter seiner
Zählung sagt jedes Verrechnungskonto, auf dem die Bestätigung bucht, um wie
viel sich sein heutiger Saldo mit der Bestätigung bewegt, eine Zahl je
Währung (seit Sprint 35, Issue #1491): *Saldo bewegt sich um +1.499.195,00
EUR*. Das ist der Saldo, den die Seite Konten heute nach der Bestätigung
liest, weniger dem davor, eine Umbuchung auf ihren beiden Konten gezählt;
die Zahl wird mit der Tabelle blass, solange neu gezählt wird, und ein
Depot zeigt keinen Betrag. Weicht sie vom Geld ab, das die neuen Buchungen
bewegen, sagt eine zweite Zeile warum: *Die neuen Buchungen bewegen
+100,00 EUR. Davon nimmt der gesetzte Saldo vom \<Datum> +100,00 EUR auf.*
— ein gesetzter Saldo am oder nach dem Datum einer Buchung nimmt sie auf —
oder *Davon sind +250,00 EUR nach heute datiert und zählen erst ab ihrem
Datum.* Die Tabelle darüber summiert weiter das Geld der Buchungen selbst.
Eine Zeile, die Sie
geändert haben, behält ihre Wahl auch dann, wenn auf ihr nichts neu ist. Eine
Vorbelegung über einen früheren Namen sagt das unter der Auswahl. Eine Zeile,
von deren Buchungen keine neu ist, zeigt gar keine Auswahl: Sie sagt *Keine
Zuordnung nötig: Der Import bucht unter diesem Namen nichts*, behält das
Konto, dem sie zugeordnet wurde, und hält **Import bestätigen** nie auf. Zwei
Zeilen behalten ihre Auswahl trotzdem: ein Name, den die gespeicherte
Historie nie gesehen hat (oben), und ein Verrechnungskonto, mit dem ein Depot
mit neuen Buchungen abrechnet. Eine Datei ganz ohne Neues sagt das am Kopf
der Vorschau, zeigt keinen Bucket-Tag, und ihre Bestätigung bucht nichts. Zwei
Konten gleichen Namens werden in der Liste durch das unterschieden, was
abweicht — bei einem Verrechnungskonto seine verknüpften Depots, sonst seine
Währung, sonst der Tag, an dem es angelegt wurde; bei einem Depot sein
Verrechnungskonto —, und eine mehrdeutige Zeile nennt ihre Kandidaten ebenso.
Namen, die gleich gedruckt werden, gelten dort als ein Name, etwa einer mit
doppeltem Leerzeichen, obwohl der Import die Namen einer Datei exakt
vergleicht. *+ Neu anlegen* für einen Namen, den der Import nicht anlegen darf (der Name
eines anderen Kontos, ein früherer Name eines anderen Kontos oder der Name
mehrerer Konten), bleibt in der Liste, gesperrt, mit dem Grund, sodass nichts,
was Sie wählen, den Import am Ende scheitern lässt.

Umbenennungen von vor diesem Release werden ebenfalls gemerkt: das Update
spielt die Umbenennungen nach, die das Audit-Journal hält. Einen Namen, den
ein neueres Konto schon trägt (etwa ein leeres Konto, das ein früherer Import
unter dem alten Namen angelegt hat), protokolliert das Update und lässt ihn,
wo er ist; dieses Konto in das umbenannte zusammenzuführen, behebt das. Eine
Umbenennung, die älter ist als das Audit-Journal der Konten, hat keine Spur
hinterlassen; ihr alter Name wird einmal von Hand zugeordnet.

Eine **Umbuchung, deren beide Seiten auf dasselbe Konto oder Depot führen**
(etwa zwei Portfolio-Performance-Konten, die auf ein Portfolixir-Konto
zugeordnet sind), ist nichtig. Sie wird übersprungen und bei den internen
Umbuchungen mit Zeile, Art, Datum und beiden Namen aus der Datei aufgeführt,
und der Rest der Datei wird importiert; sie lässt nicht mehr den ganzen Import
scheitern.

Eine Datei, die nichts Neues bucht, deren Buchungen aber der
Korrekturabschnitt darunter korrigiert, sagt das am Ende der Notiz am Kopf der
Vorschau, mit einem Link zu diesem Abschnitt, damit *der Import legt nichts
an* nicht als *nichts zu tun* gelesen wird. Nach dem Import **stehen die
Zeilen, die die Vorschau abgelehnt hat, zuerst im Ergebnis**, jede mit ihrer
Abhilfe, wie die Parser-Warnungen sie sagten, damit eine abgelehnte Buchung,
die Sie noch von Hand erfassen müssen, nicht vergessen wird. Neben den
Datensätzen, die über eine frühere ISIN zugeordnet wurden, zählt das Ergebnis
die Buchungen, die ein Konto oder Depot über einen seiner früheren Namen
erreicht haben, je Name (*„Tagesgeld Extra“, jetzt Tagesgeld · 1 Buchung*).

Das Ergebnis listet jeden übersprungenen Datensatz, gruppiert nach der
Prüfung, die ihn übersprungen hat: eine identische, schon importierte Zeile
(gespeicherter Inhalts-Hash; die erwartete Masse eines erneuten Imports,
deshalb bleibt ihre Gruppe zugeklappt), eine Zeile, die eine Zusammenführung
entfernt hat (stillgelegter Inhalts-Hash), oder eine bestehende Buchung mit
demselben Datum, Wertpapier, derselben Stückzahl und demselben Betrag. Es
listet außerdem die gemerkten Namen (und bei einem verschobenen Namen das
Konto, das ihn abgab) und jede Buchung, die am oder vor einem gesetzten Stand
liegt, den eine Zusammenführung angepasst hat: Diese Buchung wird importiert,
und dieser Stand nimmt ihren Betrag auf, sodass der Saldo des Kontos bleibt,
wo der gesetzte Stand ihn festlegt.

Eine **von einer Zeile abgespaltene Steuererstattung** (etwa eine negative
Steuer auf einen Verkauf) wird mit dieser Zeile gehasht und für sich geprüft:
Zwei gleiche Erstattungen zweier verschiedener Verkäufe werden beide gebucht,
und ein erneuter Import der Datei bucht keine doppelt. Ein von Hand gelöschter
Verkauf wird wieder gebucht, ohne dass seine Erstattung ein zweites Mal
gebucht wird, und eine Erstattung, die in Portfolio Performance zu einem schon
importierten Verkauf hinzukam, wird beim nächsten Import gebucht. Eine
Erstattung, deren Zeile nicht importiert wird, wird mit ihr übersprungen.
Innerhalb einer Datei wird eine Zeile, die eine frühere genau wiederholt,
einmal gebucht, und die Wiederholung steht bei den bereits gebuchten.

#### Bereits importiert, mit anderem Betrag

Eine Buchung behält den Inhalts-Hash, mit dem sie importiert wurde: Denselben
Export erneut abzulegen, bucht nichts, und der Hash findet diese Buchung auch
wieder. Zwei Lesarten einer Portfolio-Performance-Zeile haben sich nach
den ersten Versionen geändert (ADR-0053 und seine Ergänzung vom 07.10.2026):

- eine CSV-Zeile bucht ihren `Gesamtpreis`, wo sie früher den Bruttowert aus
  Portfolio Performance buchte, den `Betrag`;
- eine Zeile mit negativer Steuer bucht ihr Geld abzüglich der daneben
  gebuchten Erstattung, wo sie früher ihr ganzes Geld buchte und die
  Erstattung noch einmal dazu (der `amount` einer JSON-Zeile, der `Betrag`
  einer von einem Konverter geschriebenen Zeile), und ein JSON-Kauf oder
  -Verkauf erhält seinen Kurs aus dem Bruttowert.

Enthält eine abgelegte Datei (eine Portfolio-Performance-CSV, eine von einem
Konverter geschriebene CSV oder ein JSON-v1-Export) Zeilen, deren
Inhalts-Hash eine gespeicherte Buchung trägt, und weicht das Geld dieser
Buchung von dem ab, was die Zeile heute bucht, listet die Vorschau sie in
einem eigenen Abschnitt auf, **Bereits importiert, mit anderem Betrag**, vor
der Kontenzuordnung. Jede Zeile nennt die Zeilennummer, das Datum und die
Buchung (ihre Art, ihr Wertpapier und ihr Konto) sowie ihr Geld **gebucht**,
**korrigiert** (was die Korrektur schreibt, das Geld, das die Zeile heute
bucht) und die **Differenz**, mit Vorzeichen, wie das Konto sie sieht (eine
Belastung ist negativ). Ein Handel in fremder Währung zeigt zusätzlich
seine Abrechnung vorher und nachher, ein JSON-Handel seinen Kurs. Unter der
Liste stehen die Summe je Konto und **N Buchungen korrigieren…**.

Die Korrektur ist **ein eigener Schritt**, unabhängig von **Import
bestätigen**: Den Import zu bestätigen, ändert nie eine Buchung, die er als
bereits importiert findet, ob der Abschnitt gezeigt wird oder nicht. **N
Buchungen korrigieren…** öffnet einen Dialog, der sagt, wie sich jedes Konto
ändert und was sich mit einem Handel ändert. Seine Bestätigung schreibt dann
für jede aufgelistete Buchung ihr Geld neu; bei einem JSON-Kauf oder -Verkauf
auch seinen Kurs; und bei einem Handel in fremder Währung auch seinen
Abrechnungsbetrag, seinen Betrag in Wertpapierwährung und den Kurs der
Abrechnung, im selben Schreibvorgang. Sonst ändert sich nichts: nicht die ID
der Buchung, ihr Inhalts-Hash, ihre Gebühren oder Steuern, auch nicht der
Kurs einer CSV-Zeile (ihr `Kurs`). Jede Änderung wird mit den Werten, die sie
ersetzt, im Audit-Journal unter dem Betreiber festgehalten, gekennzeichnet
als *import correction*; Kontostände, Bewertung, Renditen und Erträge werden
aus den korrigierten Buchungen neu berechnet. Eine Zeile an der Stelle des
Abschnitts sagt danach, wie viele Buchungen korrigiert wurden und was sich
auf jedem Konto bewegt hat.

Die Inhalts-Hashes bleiben, wie sie sind: Dieselbe Datei erneut abzulegen,
bucht nichts und zeigt keinen Abschnitt, denn es bleibt nichts zu
korrigieren.
Stimmt jede gespeicherte Buchung mit der Datei überein, gibt es keinen
Abschnitt. Bestätigst du zuerst den Import, sagt sein Ergebnis, wie viele
Buchungen unkorrigiert geblieben sind; lege dieselbe Datei erneut ab, um sie
zu korrigieren.

Die Korrektur braucht die Datei, weil keine gespeicherte Buchung festhält,
aus welchem Format sie stammt. Sie findet eine Buchung über den Inhalts-Hash,
den ihre Zeile noch trägt, und seit Sprint 21 auch über ihre Zahlen: Eine
Zeile, die sich seither in Portfolio Performance geändert hat (eine
verschobene Uhrzeit, eine ergänzte ISIN, ein umbenanntes Konto), trifft keinen
gespeicherten Hash, doch eine unter der alten Lesart gespeicherte Buchung mit
demselben Datum, Wertpapier, derselben Stückzahl und denselben Beträgen wird
trotzdem gefunden. Das gilt auch für den Kupon einer Anleihe, den ein früherer
Import ohne die Anleihe gespeichert hat (er behielt an einer Zinsbuchung kein
Wertpapier), wenn keine Buchung passt, die die Anleihe nennt: Korrigiert wird
nur das Geld; die Buchung nennt die Anleihe auch danach nicht. Wie der
Import ist die Korrektur eine Handlung des Betreibers, ohne API-Route und ohne
MCP-Tool; ein Agent liest die korrigierten Buchungen über jeden bestehenden
Lesezugriff.

**Zeilen, die die Korrektur lässt, wie sie sind** (Nachtrag zu ADR-0053 vom
2026-10-09, #1193, #1194, #1205). Jede aufgeführte Buchung ist eine Zeile der
einen Tabelle, in der Reihenfolge der Datei. Eine Zeile, die der Schritt nicht
schreibt, liest **bleibt** in der Spalte *Korrigiert* und sagt unter ihrer
Buchung, warum:

- **Nicht automatisch korrigierbar** — eine gespeicherte Buchung, deren Zeile
  die Vorschau jetzt ablehnt (ein Verkauf, dem nach der abgespaltenen
  Steuererstattung nichts bliebe, eine Umbuchung oder Einlieferung mit
  Steuererstattung, eine Gebührenerstattung neben einer Steuererstattung):
  Die Zeile zeigt je Verrechnungskonto die Buchung und die Erstattung
  daneben, wie gespeichert, gegen das, was die Datei bewegt, und die Abhilfe
  von Hand in der Historie, die zum Grund der Ablehnung passt (die einer
  Gebührenerstattung lässt die Gebühren wie gespeichert). Was die Zeile
  buchen würde, kann das Ledger nicht speichern, und die Korrektur löscht nie
  eine Buchung. Eine abgelehnte Buchung, deren gespeicherter Betrag auf jedem
  Konto mit der Datei übereinstimmt, steht nicht in der Liste.
- **Seit dem Import von Hand geändert** (mit dem Datum) — eine Buchung, deren
  Betrag, Kurs, Stückzahl, Gebühren, Steuern oder Abrechnung
  (Abrechnungsbetrag, Betrag in Wertpapierwährung, Kurs der Abrechnung oder
  Währung) du oder ein Agent nach dem Import geändert habt, wie das
  Audit-Journal es festhält: Sie bleibt, wie du sie gemacht hast, und die
  Zeile nennt, was die Datei sagt, und bei einem Handel über Währungen hinweg
  beide Abrechnungen. Ein Kurs aus der Abrechnung deines Brokers weicht also
  nie einem gespeicherten Wechselkurs. Die Abrechnungsbeine aus dem Backfill,
  die Umhängung bei einer Zusammenführung und eine Notiz sind keine solche
  Änderung. Eine Buchung, die du oder ein Agent von Hand erfasst habt und zu
  der die Beträge einer Zeile passen, gilt ebenso als von Hand gemacht, mit
  dem Datum ihrer Erfassung.
- **N gespeicherte Buchungen passen** — eine über ihre Zahlen gefundene Zeile,
  zu der zwei gespeicherte Buchungen passen (zwei gleiche Verkäufe an einem
  Tag oder gleiche Kupons zweier Anleihen, ohne ihre Anleihen gespeichert):
  die richtige von Hand korrigieren. Eine Zeile, deren Buchung eine andere
  Zeile der Datei beansprucht, sagt das ebenso.

Eine über ihre Zahlen gefundene Zeile, zu der genau eine Buchung passt,
behält ihre Bestätigung und sagt „Über Datum und Beträge gefunden“. Ein
JSON-Kauf oder -Verkauf wird aufgeführt, wenn sein Betrag oder sein Kurs
abweicht; ein Verkauf mit passendem Betrag, aber anderem Kurs wird also nur
im Kurs korrigiert. Die Summe, **N Buchungen korrigieren…** und der Dialog
zählen nur die Zeilen, die der Schritt schreibt; bleibt jede Zeile, hat der
Abschnitt keine Bestätigung. Hat ein Konto einen gesetzten Saldo am oder nach
dem Datum einer korrigierten Buchung, sagt der Dialog, dass dieser Saldo die
Änderung aufnimmt (oder welchen Teil davon), und das Ergebnis nennt ihn.

Eine über ihre Zahlen gefundene Zeile braucht den eigenen Probelauf des
Imports, den die Seite einmal im Hintergrund macht, für ihre Zählungen und
für diesen Abschnitt. Bis er antwortet, zeigt der Abschnitt, was der
Import-Hash gefunden hat, sagt „Abgleich über Datum und Beträge läuft“ und
bietet keine Bestätigung an; danach erscheint der Rest der Liste. Die
Bestätigung liest die Zahlen unter der Sperre des Imports noch einmal, ein
inzwischen umbenanntes Konto wird also abgewartet, nicht übergangen. Sie
schreibt nur die Einträge, die ihr Dialog angeboten hat: Einen Eintrag, den
sie erst dann als korrigierbar findet (eine über ihre Zahlen gefundene Zeile,
nachdem der Abgleich angehalten hat, oder einen Zwilling, dessen anderer
Zwilling inzwischen gelöscht wurde), schreibt sie nicht, und das Ergebnis
nennt ihn; dieselbe Datei erneut ablegen, um ihn zu korrigieren.

#### Wertpapier-Matching und der Zuordnungsschritt

Wertpapiere in der Datei werden über eine deterministische **Leiter stabiler
Identitäten** (ADR-0029) gegen die bestehenden Einträge aufgelöst: zuerst
ISIN — aktuelle ISINs, dann erfasste Alt-ISIN-Aliase —, dann WKN, dann
Ticker+Währung, dann Name+Währung. Jede Stufe greift nur, wenn der
Identifikator auf beiden Seiten vorhanden ist und genau einen Kandidaten
auswählt. Ein Name, dessen Wörter überwiegend aus einem Zeichen bestehen, und
derselbe Name ohne Leerzeichen (`V + S AG`, `V+SAG`) gelten als ein Name, weil
ein JSON-Import beide Formen gespeichert haben kann (siehe
[Buchstaben-getrennte Namen](/de/handbook/securities.html#buchstaben-getrennte-namen-aus-portfolio-performance)).
Das Matching verändert die Stammdaten des getroffenen Wertpapiers nie: eine
Umbenennung im Export ändert implizit nichts. Ein Wertpapier, das der Import
für eine frühere Zeile der Datei anlegt, wird von den späteren Zeilen getroffen
wie ein gespeichertes: Die Vorschau löst jede Zeile in der Reihenfolge der
Datei auf und zählt dabei die Wertpapiere mit, die der Import in den Zeilen
davor anlegen wird. So zeigt sie eine spätere Zeile so, wie der Import sie
bucht (diesem neuen Wertpapier zugeordnet, oder als Entscheidung, wenn ihre
Identifikatoren woandershin zeigen). Ein Wertpapier, das Sie in einer
Entscheidungszeile anlegen lassen, zählt erst mit der Bestätigung.

Das Vorschau-Panel **Wertpapiere aus dem Export** zeigt das Ergebnis:

- **Treffer** werden als aufklappbare Liste zusammengefasst, jeder mit der
  Stufe beschriftet, die ihn getroffen hat (zum Beispiel *über frühere ISIN
  zugeordnet* nach einem erfassten ISIN-Wechsel).
- **Einfache neue Wertpapiere** bleiben als Zusammenfassung eingeklappt;
  die Liste aufklappen, um einzelne stattdessen auf ein bestehendes
  Wertpapier umzumappen. Jede Zeile lautet *Wird neu angelegt: \<Name>*;
  **Anders zuordnen…** öffnet in der Zeile eine Suche (Name, ISIN, WKN oder
  Ticker; vor einer Suche wird nichts vorgeschlagen), und die Treffer sind
  Karten mit Währung, ISIN, Anlagedatum und Buchungen des Wertpapiers.
  Gezeigt werden höchstens 25, die ersten nach Name; passen mehr, sagt die
  Suche das, und eine engere findet die übrigen. Eine Wahl lautet
  *Zugeordnet: \<Name>* mit **Ändern…**, und die Zusammenfassung zählt nur
  die Wertpapiere, die noch angelegt werden.
- **Entscheidungen** werden prominent angezeigt und blockieren den Import,
  bis sie aufgelöst sind: ein mehrdeutiger Identifikator (zwei Wertpapiere
  teilen eine WKN oder Name+Währung) oder ein Kandidat, der einem stärkeren
  Identifikator widerspricht — die typische Form eines noch nicht erfassten
  ISIN-Wechsels. Der Import wählt in diesen Fällen nie stillschweigend aus.
  Die Kandidaten sind die Wahlmöglichkeiten der Zeile, *+ Neu anlegen*
  daneben, nichts vorausgewählt; **Anderes Wertpapier suchen…** öffnet
  dieselbe Suche für den seltenen Fall, dass es keines davon ist.
- **Konfigurations-Warnungen**: Wenn ein anzulegendes Wertpapier einem
  bestehenden ähnelt, das Kategorie-Zuordnungen oder Positionsziele trägt,
  verlangt die Zeile eine eigene ausdrückliche Bestätigung — ein Duplikat
  würde diese Konfiguration auf einer bestandslosen Zeile stranden lassen.
  Ein Name, der einem gespeicherten nur ähnlich sieht (unsichtbare Zeichen,
  Doppelgänger-Buchstaben aus einer anderen Schrift, andere Groß- und
  Kleinschreibung oder Leerzeichen), gilt als solche Ähnlichkeit, und die
  Zuordnung selbst übergeht unsichtbare Zeichen in Namen.
- **Keine Entscheidung, wo nichts gebucht würde**: Ist jede Buchung eines
  Wertpapiers, das eine Entscheidung oder Bestätigung verlangt, bereits
  importiert — ihr Inhalt gleicht einer gespeicherten Buchung, einer, die
  eine Zusammenführung entfernt hat, oder einer früheren Zeile derselben
  Datei — oder eine Zeile, die der Import ohnehin überspringt (ein Betrag
  von null), zeigt die Zeile *N Buchungen bereits importiert · nichts
  anzulegen* und dass keine Entscheidung nötig ist, und sie blockiert den
  Import nicht mehr; auch unter den neuen Wertpapieren zählt ein solches
  nicht mit. Der Import prüft den Inhalt einer Buchung, bevor er ihr
  Wertpapier zuordnet, eine Wahl dort würde also nie verwendet: Nur ein
  ISIN-Wechsel, den Sie auf der Zeile erfassen, wird trotzdem wirksam. Ein
  Wertpapier mit einer neuen Buchung braucht weiter seine Entscheidung, und
  zwei Wertpapiere der Datei, die sich nicht unterscheiden lassen, lassen
  den Import weiter scheitern.

Wird ein Eintrag ummappt, dessen ISIN von der aktuellen ISIN des
gewählten Wertpapiers abweicht, bietet die Vorschau an, die Differenz im
selben Schritt **als ISIN-Wechsel zu erfassen**, sodass die Entscheidung für
künftige Importe erhalten bleibt statt jedes Mal wiederholt zu werden.

Ein zweites Panel listet jedes **konfigurierte Wertpapier, das der Import
nicht berührt**: Wertpapiere mit Zuordnungen oder Positionszielen, die zu
keinem Eintrag der Datei passen — vermutlich eine Umbenennung oder ein
ISIN-Wechsel in Portfolio Performance. Abhilfe: den ISIN-Wechsel am
Wertpapier erfassen (oder, ohne ISIN, das Wertpapier in der App passend
umbenennen bzw. in der Vorschau neu zuordnen), dann den Import erneut
starten.

Zwei weitere Sicherungen greifen beim Anwenden: Das Matching wird **in der
Import-Transaktion erneut geprüft**, und das Anwenden bricht zur Vorschau
ab, wenn sich etwas anders auflöst als im bestätigten Stand (Vorschauen können
länger offen stehen); und Zeilen, die sich zur **selben Buchung auf
demselben Wertpapier** auflösen — ein Export, der ein Papier unter alter
und neuer ISIN führt — werden zu einer Transaktion zusammengefasst und
ausgewiesen, nie doppelt importiert. Zusammengefasst werden nur Zeilen
desselben Portfolio-Performance-Kontos: Zwei gleiche Buchungen aus zwei
verschiedenen Konten der Datei, die auf ein Konto zugeordnet sind (etwa zwei
gleiche Gebühren), werden beide importiert.

**Ein-/Auslieferungszeilen** behalten ihren geparsten Stückpreis (die
CSV-Spalte `Kurs`), sodass eine Einlieferung mit Preis mit ihrem echten
Einstand in den Einstandswert der Bestände eingeht. Eine Lieferzeile ohne
Preis wird weiterhin importiert und bewegt die Menge zum Einstand null, wie
unter Bestandsberechnung beschrieben.

Zeilen mit **unplausiblen Daten** (vor 1900, z. B. ein `0219-03-07`-Tippfehler für
2019) werden je Zeile mit einer klaren Meldung abgelehnt, statt jede abgeleitete
Kennzahl zu vergiften — korrigiere die Buchung in der Quelle und importiere
erneut; die Inhalts-Hashes halten den Wiederholungslauf frei von Duplikaten. Nach
einem Import läuft die Kurs- und Logo-Anreicherung für die angelegten Wertpapiere
als ein gedrosselter Hintergrund-Job, sodass die App reaktionsschnell bleibt,
während Hunderte Wertpapiere synchronisiert werden.
