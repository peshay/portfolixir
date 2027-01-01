---
layout: docs
title: Konten und Depots
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Konten und Depots."
lang: de
lang_en: /handbook/accounts-and-depots.html
lang_de: /de/handbook/accounts-and-depots.html
kind: lookup
order: 5
---

## Was du hier siehst

„Konten & Depots“, in der Menügruppe „Pflege“, ist der Ort deiner
Verrechnungskonten und Depots. Eine Tabelle zeigt je Zeile eines davon:
jedes Depot mit seinem verknüpften Verrechnungskonto eingerückt darunter,
der Währung des Kontos, seinem Saldo mit dem Datum der letzten Buchung und
seiner Liquiditätsrolle — „Verfügbares Cash“, „Kreditlinie“ oder
„Reserve“. Ein Verrechnungskonto, mit dem kein Depot verknüpft ist, hat
eine eigene Zeile. Die Spalte „Buckets“ zeigt die Buckets jeder Zeile als
Chips: die Markierungen, mit denen eine Ansicht jede Zahl auf ihre Konten
eingrenzt.

„Depot & Konto anlegen“ legt ein Depot und sein Verrechnungskonto in einem
Schritt an, und das Menü ⋮ jeder Zeile bietet „Umbenennen“,
„Zusammenführen in…“ und „Löschen“. Unter der Tabelle sagt „Wechselkurse“,
was von jeder genutzten Währung gespeichert ist, und holt mehr;
„Zusammenführungen“ listet jede bisherige Zusammenführung. Auf schmalem
Bildschirm stapeln sich Depot und Verrechnungskonto zu einer Karte.

{% include screenshot.html name="lookup-accounts-and-depots" alt="Die Tabelle „Konten & Depots“: Depots mit ihren Verrechnungskonten eingerückt darunter, jedes mit Währung, Saldo, Liquiditätsrolle und Bucket-Chips" caption="Ein Verrechnungskonto steht eingerückt unter dem Depot, mit dem es verknüpft ist." %}

## Was du tun kannst

- [Ein Depot mit seinem Verrechnungskonto anlegen](#konten-und-depots)
- [Ein Depot oder ein Verrechnungskonto mit Buckets markieren](/de/guides/buckets-and-views.html)
- [Den Saldo eines Verrechnungskontos auf den Stand der Bank setzen](/de/handbook/wealth.html#bestände-und-allokation)
- [Ein Konto umbenennen und seinen früheren Namen behalten](#umbenennen-zusammenführen-und-löschen-adr-0050-4-7-8-10)
- [Zwei Konten zusammenführen, die eigentlich eines sind, oder ein ungenutztes löschen](#umbenennen-zusammenführen-und-löschen-adr-0050-4-7-8-10)
- [Die heutigen oder die historischen Wechselkurse holen](#wechselkurse-1620)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Konten und Depots

Die Buchhaltungs-Entitäten sind Geldkonten und Depots:

- Geldkonto: verfolgt den Kontext der verfügbaren Liquidität
- Depot/Konto: speichert Wertpapierpositionen, verknüpft mit diesem Geldkonto

Die Seite **Konten & Depots** (Gruppe Pflege) zeigt beide in **einer
Tabelle, ein Eintrag je Zeile**: jedes Depot bildet eine Zeile, sein
verknüpftes Verrechnungskonto sitzt eingerückt direkt darunter — mit der
Kontowährung und dem **Liquiditätsrollen**-Selektor je Konto (freies Cash,
Kreditlinie, Reserve) — die Spaltenüberschrift beschriftet ihn einmal für die
ganze Tabelle, statt in jeder Zeile daneben zu stehen (Issue #806); ein Geldkonto ohne verknüpftes Depot
bekommt eine eigene Zeile. Ein von mehreren Depots geteiltes Konto trägt
seine Bedienelemente nur unter seinem ersten Depot — spätere Zeilen zeigen
*geteilt — oben verwaltet*. Wo die Tabelle nicht in ihre Spalte passt — auf
dem Telefon, auf dem Tablet oder in einem schmalen Fenster mit geöffneter
Seitenleiste —, stapeln sich jedes Depot und sein Verrechnungskonto zu einer
Karte, sodass keine Spalte abgeschnitten wird (#1145); der Saldo und *Saldo
setzen* bleiben je auf einer Zeile.

Kontonamen sind innerhalb eines Portfolios eindeutig, nicht über Portfolios
hinweg: Nachdem eine Datei in zwei Portfolios importiert wurde, können beide
ein „Coupon-Cash“ und ein „Coupon-Depot“ führen. Wo ein anderes Portfolio ein
Konto derselben Art und desselben Namens hat, zeigt das Konto nach seinem
Namen den Namen seines Portfolios, kleiner und gedämpft — auf dieser Seite,
in den Konto-Chips der Transaktionshistorie, in den Depot- und Kontolisten
der Buchungsleiste („Coupon-Depot · Anleihen (Coupon-Cash)“) und im
Abschnitt **Verrechnungskonten** eines Dashboards. Ein Konto, dessen Namen
kein anderes Portfolio
verwendet, bleibt ohne Zusatz (#1333).

**Bucket-Chips (#559).** Jede Zeile zeigt ihre Bucket-Zugehörigkeiten als
Chips — den exklusiven **Scope**-Bucket als gefüllten Chip, freie **Tags**
als Umriss-Chips, eingefärbt mit der Bucket-Farbe, wenn eine gesetzt ist.
Seit Issue #806 nennt jede Gruppe ihren **Geltungsbereich** als Unterzeile
unter den Chips — *Gilt für Depot und Verrechnungskonto*, *Gilt für das
Depot*, *Gilt für das Verrechnungskonto* —, sodass eine Zelle gelesen werden
kann, ohne sie anzufassen; eine leere Menge liest sich als *Kein Bucket*
statt als leere Zelle. Der Spaltenkopf **Buckets** trägt ein ⓘ, das sagt,
was ein Bucket ist — ein Tag für Depots und Verrechnungskonten, den eine
Ansicht auswählt, um jede Kennzahl auf seine Konten einzugrenzen —; überall,
wo die Tabelle als Karten erscheint (siehe oben) und der Kopf verborgen ist,
beginnt jede Chip-Gruppe mit dem Wort **Buckets** und demselben ⓘ daneben
(Issues #1090, #1162). **Getrennt taggen** ist aus der Zelle in das
**Kebab-Menü** der Zeile gewandert.
Tragen Depot und Verrechnungskonto dieselben Buckets, zeigt das Paar **eine
zusammengeführte Chip-Gruppe mit der Marke „Beide"** über beide Zeilen; der
Link **Getrennt taggen** daneben teilt die Gruppe, sodass jede Seite eigene
Tags bekommt (unterschiedliche Mengen erscheinen immer getrennt). Je Gruppe
sind höchstens vier Chips sichtbar — weitere klappen in ein Bedienelement
**+2 anzeigen**; ein Druck darauf klappt die Zelle an Ort und Stelle auf und
zeigt alle Buckets, **weniger** klappt sie wieder zu. Auch der Picker führt die
vollständige Menge. Lange Namen (etwa ein langer
Bucket-Tag, beim Import vergeben) werden gekürzt; der volle Name erscheint beim
Überfahren des Chips. Die Chips sind die Gruppierungs-UI: das **+** öffnet
ein kleines Picker-Popover mit den übrigen Buckets plus einem Inline-Feld
**Neuer Bucket**, das einen Bucket in einem Schritt anlegt und zuweist, und das
**×** auf einem Chip entfernt die Zugehörigkeit. Auf einem Touchscreen
sind **×** und **+** 44-Pixel-Ziele (#1085). Änderungen an einer
zusammengeführten Gruppe gelten für Depot und Verrechnungskonto gemeinsam: Der
eine Bucket kommt zu den Buckets hinzu, die jedes der beiden in diesem Moment
gespeichert hat, oder wird von ihnen weggenommen, oder keines ändert sich. Ein
Bucket, den dein Agent einem der beiden gegeben hat, seit die Seite gezeichnet
wurde, bleibt dort, und die beiden Gruppen erscheinen dann getrennt (seit
Sprint 45, Issue #1694). Jede Änderung läuft durch den audit-journalisierten Bucket-Kontext; der
Versuch, einen zweiten Scope-Bucket zuzuweisen, wird mit einer Inline-Meldung
abgelehnt, denn die Scope-Dimension bleibt exklusiv (ADR-0024).

**Ein Anlage-Dialog (#491).** Der Knopf **Depot & Konto anlegen** öffnet
einen Dialog, der ein Depot zusammen mit seinem verknüpften
Verrechnungskonto in einem Fluss anlegt — oder ein Geldkonto allein, oder
ein Depot verknüpft mit einem bestehenden Konto. Optional vergibt der Dialog
**anfängliche Buckets**: bestehende Buckets ankreuzen und/oder einen neuen
Tag eintippen, und jeder vom Dialog angelegte Datensatz startet mit dieser
Zugehörigkeit.

**Nirgendwo ist eine Portfolio-Entscheidung nötig** (ADR-0024): Gruppierung
passiert ausschließlich über Buckets und Ansichten. Wird ein Depot oder
Geldkonto angelegt — im Dialog oder über API/MCP — löst sich die interne
Bindung deterministisch auf ein Standard-Portfolio auf (den ältesten
Datensatz, sonst ein frisch angelegtes „Default“), ohne nachzufragen.

**Währung und Bindung frieren ein, sobald verwiesen** (ADR-0050 §11). Die
Währung eines Geldkontos und seine interne Portfolio-Bindung frieren ein,
sobald eine Transaktion über eines ihrer beiden Konten auf das Konto
verweist oder ein Depot es verknüpft; die Bindung eines Depots friert ein,
sobald eine Transaktion darauf verweist. Eine Änderung wird mit einem
Feldfehler abgelehnt, der die Verweise zählt, und schreibt nichts —
gebuchte Historie wird nie umdenominiert oder verschoben. Name, Notizen und
Liquiditätsrolle bleiben änderbar. Die API verschiebt ein Konto oder Depot
ohnehin nie in ein anderes Portfolio.

**Namen und frühere Namen** (ADR-0050 §4). Zwei Verrechnungskonten teilen nie
einen Namen, und zwei Depots auch nicht: Ein Name, den ein anderes Konto der
Art als Namen oder als einen seiner früheren Namen trägt, wird beim Anlegen
und Umbenennen abgelehnt, weil ein Portfolio-Performance-Import, der ihn nennt,
schon auf jenes Konto bucht. Ein umbenanntes Konto behält seinen bisherigen
Namen als **früheren Namen**, sodass ein Export, der noch das alte Konto
nennt, auf das umbenannte bucht; die Rückbenennung auf einen früheren Namen
nimmt ihn zurück. Solange ein anderes Konto der Art den alten Namen noch als
Namen trägt, wird der alte Name nicht behalten, und ein Import, der ihn nennt,
bucht auf jenes andere Konto. Konten, die sich schon vor dieser Regel einen
Namen teilten, bleiben, wie sie sind; eines davon umzubenennen beendet die
Mehrdeutigkeit. Die früheren Namen stehen in den API- und MCP-Nutzlasten
(`former_names`) und lassen sich dort entfernen; ein Import, der einen
entfernten Namen noch nennt, legt dann ein neues Konto an. Auf dieser Seite
liegen beide im Zeilenmenü, siehe *Umbenennen, zusammenführen und löschen*
unten.

Durchgearbeitete Beispiele — Haushalts-Aufteilung, Strategie-Ansichten mit
eigenen SOLL-Plänen, Übersetzen von Portfolio-Performance-Gewohnheiten und
das Ausschließen einer Position aus der Steuerung — stehen im Leitfaden
[Buckets & Ansichten](/de/guides/buckets-and-views.html).

#### Umbenennen, zusammenführen und löschen (ADR-0050 §4, §7, §8, §10)

Jede Zeile — ein Depot, das Verrechnungskonto darunter, ein Geldkonto für
sich — hat ihr eigenes **⋮**-Menü, benannt nach ihrer Zeile (*Aktionen für
Tagesgeld*): **Umbenennen**, **Getrennt taggen** (an einem Depot, das
gemeinsam mit seinem Verrechnungskonto getaggt ist), **Zusammenführen in…**
und **Löschen**, in dieser Reihenfolge. Auf einem schmalen Bildschirm öffnet
sich das Menü als Blatt von unten und nennt oben seine Zeile.

**Umbenennen** ändert nur den Namen; Währung und Portfolio-Bindung frieren
wie oben beschrieben ein, Rolle und Buckets bleiben in der Zeile. Vor dem
Speichern sagt der Dialog, was mit dem aktuellen Namen geschieht: Er bleibt
ein **früherer Name** des Kontos, sodass ein Import, der ihn noch nennt,
weiter hierher bucht — oder, solange ein anderes Konto der Art noch so heißt,
wird er nicht behalten, und ein solcher Import bucht auf jenes andere Konto.
Ein Name, auf den ein anderes Konto hört, als Namen oder als früheren Namen,
wird am Feld abgelehnt, zusammen mit dem Konto, das ihn trägt, und nichts
wird geschrieben. Dass sich die Zeile ändert, ist die Bestätigung.

Derselbe Dialog listet die **früheren Namen** des Kontos; ein Name, der mit
einer Zusammenführung kam, sagt, an welchem Tag. **Entfernen** nimmt einen
nach einer Rückfrage weg, die sagt, was das kostet: *Ein Import, der noch
„Tagesgeld 2019“ nennt, legt dann ein neues Konto an.* Unter dem Namen des
Kontos zeigt die Zeile den neuesten früheren Namen (*früher: …*) und, an
einem Konto, in das andere zusammengeführt wurden, die neueste
Zusammenführung (*zusammengeführt aus Tagesgeld (alt) · Datum*), jeweils mit
*+N*, wenn es mehr gibt. Das Datum der Zusammenführung führt als Link zu
ihrem Eintrag unter **Zusammenführungen** am Ende der Seite.

**Zusammenführen in…** vereint zwei Konten, die eigentlich eines sind —
typischerweise ein Konto, das ein Import unter anderem Namen ein zweites Mal
angelegt hat. Das Konto, das Sie zusammenführen (die Quelle), verschwindet;
das Konto, das Sie wählen (das Ziel), behält alles. Es sind zwei Schritte in
einem Dialog:

1. **Ziel.** Die Quelle steht mit Währung, Liquiditätsrolle, Buckets,
   Buchungen und Saldo da, und jedes andere Konto der Art ist aufgeführt.
   Wählbar ist nur ein Konto mit derselben Währung, derselben
   Liquiditätsrolle und denselben Buckets — bei einem Depot mit denselben
   Standard-Buckets. Die übrigen stehen unter *Nicht wählbar*, jedes mit
   seinem Grund, sodass klar ist, was zuerst anzugleichen ist. Zwei Konten
   gleichen Namens sind unterscheidbar wie beim Import: ein
   Verrechnungskonto an seinen verknüpften Depots („· bei Depot 1“), ein
   Depot an seinem Verrechnungskonto („· mit Giro“).
2. **Vorschau.** Noch ist nichts geschrieben. Für Geldkonten zeigt die
   Vorschau beide Salden und ihre Summe, jeden so, wie die Seite ihn zeigt
   (eine Buchung mit Datum nach heute steht bis zu ihrem Datum in keinem,
   Issue #1689), die Buchungen, die umziehen, die
   Umbuchungen zwischen den beiden, die entfallen (sie heben sich auf,
   sobald die beiden eines sind), die verknüpften Depots, die umziehen, und
   die gesetzten Salden, die angepasst werden — jeder mit seinem Datum und
   seinem Wert danach — oder entfallen. Eine entfallende Umbuchung, die eine
   Gebühr oder Steuer gekostet hat, steht mit beiden in der Liste, bei
   Geldkonten wie bei Depots, darunter ihre Summe: Sie entfallen mit der
   Umbuchung im Abschnitt *Kosten* des Dashboards Cashflow, und an ihrer Stelle wird nichts
   gebucht (seit Sprint 45, Issue #1506). Kein Saldo ändert sich dadurch,
   denn eine Umbuchung bewegt nur ihren Betrag. Für Depots zeigt die
   Vorschau je betroffener Position Stückzahl, Durchschnittskosten und *Realisiert (gleit. Ø)* — das
   Ergebnis des Depots nach gleitendem Durchschnitt — vorher und nachher
   sowie einen Split, dessen Rundung sich unterscheidet, sobald beide
   Historien vereint sind. Diese Zahlen falten jede Buchung des Wertpapiers
   in jedem Depot des Portfolios, wie der Abschnitt **Positionen** (seit
   Sprint 35, Issue #1511): Anteile, die aus einem dritten Depot umgebucht
   wurden, tragen den Einstand, den sie dort hatten, wo sie früher mit einem
   Einstand von 0 standen, und eine Buchung mit Datum nach heute steht erst
   ab ihrem Datum in der Zahl. Das realisierte Ergebnis zeigt einen Strich,
   wo ein Verkauf mehr Anteile entnahm, als das Depot zu dem Zeitpunkt
   hielt, oder Anteile, die eine Umbuchung brachte und das abgebende Depot
   nicht hielt (etwa eine Umbuchung mit Datum vor dem Kauf), denn diese
   Anteile haben keinen Einstand. Jedes andere Depot,
   dessen Position die Zusammenführung ändert, steht ebenfalls da,
   *Wertpapier in Depot* mit Stückzahl und Durchschnittskosten vorher und
   nachher: Anteile, die ein drittes Depot per Umbuchung aus einem der beiden
   erhielt, tragen dessen Durchschnittskosten, die die Zusammenführung neu
   rechnet, und das Entfernen einer doppelten Umbuchung ändert den Bestand
   des dritten Depots. Ändert sich eine Buchung eines solchen
   Wertpapiers in irgendeinem Depot, während die Vorschau offen ist, hält
   das die Zusammenführung an, wie eine Änderung an den beiden Konten
   (unten). Die realisierten Gewinne nach FIFO (der Abschnitt
   *Trades*, der Trades-Tab eines Wertpapiers) ändern sich nicht, außer gleiche
   Buchungen werden als Duplikate entfernt, was sie aus der Reihe nimmt: Ihre
   Reihe gehört dem Wertpapier, nicht dem Depot. **Buchungen, die in beiden Konten
   gleich sind** — gleicher Tag, gleiche Art, gleiche Beträge, typischerweise
   ein Import, der zweimal ankam — stehen mit zwei Wahlmöglichkeiten da,
   *als Duplikate entfernen* oder *beide behalten*, jede mit dem Saldo, zu
   dem sie führt (bei Geldkonten); *als Duplikate entfernen* nennt außerdem,
   was es außerhalb der beiden ändert, etwa den Saldo eines anderen Kontos
   oder die Stückzahl einer Position. Die Änderung einer Position ist die,
   die die Bestände zeigen werden (seit Sprint 35, Issue #1512), durch die
   Splits des Portfolios: Das Entfernen eines Kaufs von 3 Stück, gebucht vor
   einem Split 2:1, ändert die Position um -6 Stück, nicht um -3, und ein
   Kauf mit Datum nach heute ändert heute nichts und steht darum nicht da.
   Keine
   ist vorausgewählt, und der Knopf
   **In … zusammenführen** bleibt deaktiviert, mit dem Grund daneben, bis
   Sie wählen. Bei jeder Zusammenführung — Depots, Geldkonten und
   Wertpapiere — folgt auf die Wahl der
   Abschnitt **Externe Zu- und Abflüsse — bei „als Duplikate entfernen“**:
   je Zeile ein externer Fluss der zeitgewichteten Rendite, der beim
   Entfernen der Duplikate entfällt oder wandert, mit Datum, Wirkung,
   Buchung, wo er steht, Stück und Betrag samt dem, wozu er bewertet ist.
   Eine entfernte Ein- oder Auslieferung *entfällt* (zum gebuchten Preis,
   ohne Preis zum Tageskurs); eine Umbuchung, ein Kauf oder Verkauf mit
   genau einem Bein in einer Ansicht *entfällt an der Ansichtsgrenze* dieser
   Ansicht (zum gebuchten Wert, eine Umbuchung zum Tageskurs); den
   Geldbetrag, den ein späterer gesetzter Saldo aufnimmt, nennt die Zeile
   *vom gesetzten Saldo aufgenommen*. Das ⓘ neben der Überschrift erklärt
   jede Wirkung und warum die Vorschau die Flüsse nennt und keine neu
   gerechnete Rendite; auf dem Telefon ist jeder Fluss eine zweizeilige
   Zeile. Ändert sich nichts, sagt das eine Zeile: *Externe Zu- und
   Abflüsse: Keiner entfällt oder wandert; die Rendite liest dieselben
   Flüsse.* Die API liefert dieselbe Liste als `flow_changes` mit ihrem
   `flow_basis`. Bei Geldkonten *entfällt* eine entfernte Einlage oder
   Entnahme, genannt mit ihrem Geldkonto, und nach derselben Regel wie bei
   den anderen Zusammenführungen (seit Sprint 35, Issue #1522) ein
   entfernter Kauf, Verkauf oder eine entfernte Umbuchung mit genau einem
   Bein in einer Ansicht *an der Ansichtsgrenze* dieser Ansicht.

Die Bestätigung wendet genau den Plan an, den die Vorschau zeigte: Die
Buchungen, die verknüpften Depots und die angepassten gesetzten Salden ziehen
zum Ziel, die Namen der Quelle werden frühere Namen des Ziels — sodass der
nächste Import unter dem alten Namen auf das Ziel bucht —, und die Quelle
wird gelöscht. Das Ergebnis steht über der Tabelle (*Tagesgeld (alt) in
Tagesgeld zusammengeführt: 151 Buchungen verschoben, 2 entfernt.*). Hat sich
eines der Konten geändert, während die Vorschau offen war, wird nichts
zusammengeführt: Der Dialog zeigt die neue Vorschau, sagt, was sich geändert
hat, und fragt die Wahl erneut ab. Eine Zusammenführung, die nicht jede
Position in ihren Ansichten halten kann — zwei Depots, die ein Wertpapier in
verschiedenen Buckets halten, etwa —, wird schon in der Vorschau mit Grund
und Abhilfe abgelehnt; **Erneut prüfen** liest sie nach dem Angleichen neu.
Ebenso eine Geldkonto-Zusammenführung, die einen gesetzten Saldo mit mehr
Nachkommastellen speichern müsste, als ein Betrag hält — ein Kauf oder
Verkauf ohne Betrag, dessen Geld Stückzahl × Kurs ist, kann das auslösen —
oder mit mehr als 14 Stellen vor dem Komma, weil sich die beiden Salden
addieren, und eine, deren gesetzter Saldo noch einen Import-Hash aus der Zeit
vor der Import-Hash-Prüfung trägt: Der Dialog nennt jeden gesetzten Saldo und
jede Buchung, deren Bruchteil er aufnähme, mit Konto, Datum und Nummer und
sagt, was zu ändern ist.
Ein Rückgängigmachen gibt es nicht; das Protokoll der Zusammenführung und das
Audit-Journal zeigen, was sie getan hat, und **Zusammenführungen** weiter
unten listet jede Zusammenführung.

**Löschen** entfernt ein Konto nur, wenn nichts darauf verweist — keine
Buchung und bei einem Geldkonto kein verknüpftes Depot — und fragt einmal
nach, mit dem Namen des Kontos. Ein Konto mit Buchungen wird nicht gelöscht:
*Kann nicht gelöscht werden* sagt, was es noch hat, und bietet stattdessen
**Zusammenführen in…** an — so verschwindet ein Konto mit Historie. Ein
Löschen, das auf eine gleichzeitige Änderung trifft, löscht nichts und sagt
es; dann erneut versuchen.

#### Wechselkurse (#1620)

**Wechselkurse** hat eine Zeile für jede Währung eines Kontos, einer Buchung
oder eines gebuchten Wertpapiers; der Euro hat keine, weil jeder Wechselkurs
gegen ihn gespeichert ist, und Preise in Pence lesen den des Pfunds. Eine Zeile
nennt den **neuesten Tag**, für den ein Wechselkurs gespeichert ist, diesen
Wechselkurs und den Tag, **ab** dem gespeichert ist. Ist eine Buchung älter als
dieser Tag, nennt die Zeile auch die **erste Buchung**: Zahlen, die zum Tag der
Buchung umrechnen, lassen sie aus, bis die historischen Wechselkurse da sind.
Eine Währung, für die nichts gespeichert ist, liest *kein Wechselkurs
gespeichert*.

Zwei Schaltflächen holen mehr; jede sagt, solange sie läuft, und danach, wie
viele Wechselkurse wann gekommen sind oder dass der Anbieter nicht geantwortet
hat, dann ist nichts gespeichert:

- **Heutige Wechselkurse nachladen** fragt nach dem neuesten Tag. Sie kommen auch
  zweimal am Tag von selbst, außer bei abgeschalteten Hintergrund-Downloads.
- **Historische Wechselkurse nachladen** fragt einmal nach jedem Tag, den die EZB
  seit 1999 veröffentlicht hat. Ein importierter Kauf oder Verkauf ohne seinen
  Gegenwert bekommt ihn daraus. Nach einem Import, der sie braucht, holt die
  Instanz sie von selbst; solange sie das tut, sagt die Schaltfläche das, statt
  ein zweites Mal zu fragen. Ein Tag oder eine Währung, die die EZB nicht
  veröffentlicht hat, bleibt ohne Wechselkurs.

Ein Widget, das mangels Wechselkurs etwas auslässt, nennt es und führt hierher
(*Wechselkurse nachladen →*, `/portfolios#exchange-rates`).

Ihr Agent liest dieselben Zeilen als `coverage` von `GET
/api/v1/exchange_rates` (MCP `portfolixir.exchange_rates.list`) und holt mit
`POST /api/v1/exchange_rates/sync`, `scope=latest` oder `scope=history`. Wie ein
Wechselkurs gebraucht wird, steht unter
[Wechselkurse und Bewertung](/de/handbook/exchange-rates.html).

#### Zusammenführungen (ADR-0050 §12)

Nach den Wechselkursen listet
**Zusammenführungen** jede Zusammenführung, die diese Instanz festgehalten
hat — von Verrechnungskonten, von Depots und von Wertpapieren —, die neueste
zuerst. Die Liste ist zunächst zugeklappt unter einer Zeile, die sie zählt
(*5 Einträge · zuletzt 30.09.2026*); bei mehr als hundert Zusammenführungen
heißt es *die neuesten 100*. Jede Zeile nennt:

- **Datum** und **Art** (Verrechnungskonto, Depot oder Wertpapier);
- **Quelle → Ziel**: die Quelle grau, weil es sie nicht mehr gibt — ihr Name
  lebt als früherer Name des Ziels weiter —, das Ziel als Link zu seiner
  Zeile auf dieser Seite oder zur Seite des Wertpapiers. Ein Ziel, das eine
  spätere Zusammenführung aufgenommen hat, liest *jetzt in …* mit einem Link
  dorthin, wo die Buchungen heute stehen; ein inzwischen gelöschtes Ziel liest
  *ein inzwischen gelöschtes Depot (Verrechnungskonto, Wertpapier)*;
- das **Ergebnis** in den Worten der Bestätigung (*142 Buchungen verschoben,
  6 entfernt*; bei einem Wertpapier auch die entfernten Duplikate, die mit
  denen des Ziels zusammengelegten Splits, die ergänzten Kurse und die
  entfallenen Einstellungen). Aufgeklappt zeigt es
  eine Zeile je Tabelle, die die Zusammenführung geändert hat — verschobene
  und entfernte Buchungen, jede Entfernung mit ihrem Grund (*Duplikat
  entfernt*, *interne Umbuchung entfallen*, *gesetzter Saldo desselben Tages
  entfallen*, *Split zusammengelegt*), die Gebühren und Steuern, die mit
  entfallenen Umbuchungen aus den Kosten fielen (*nicht festgehalten* bei
  einer Zusammenführung vor Sprint 45), gesetzte Salden, frühere Namen, Kurse,
  Klassifizierungen, Buckets der Position und Ähnliches —, dann Ihre Wahl für
  gleiche Buchungen und bei einem Wertpapier die ISIN, wo die Quelle eine
  trug (#1067), und die bestandene
  Prüfung (*Saldo an 211 Tagen bestätigt*; *nichts zu prüfen* für eine
  Zusammenführung, deren Quelle nichts bewegt hat, gleich welcher Art);
- **Von**: *Operator* für eine Zusammenführung auf diesen Seiten, *Agent* für
  eine, die ein API- oder MCP-Token ausgeführt hat.

{% include screenshot.html name="merges" alt="Die aufgeklappte Liste der Zusammenführungen: sechs Zusammenführungen von Depots, Verrechnungskonten und einem Wertpapier, ein inzwischen gelöschtes Ziel und ein Ziel, das jetzt in einem späteren Überlebenden steht, und das aufgeklappte Ergebnis einer Wertpapier-Zusammenführung mit Buchungen, ISIN, Wahl und Prüfung" width="1220" height="572" %}

*Zusammenführungen auf dem synthetischen Demo-Datensatz.*

Das Datum in der Zeile *zusammengeführt aus … · Datum* eines Überlebenden und
in der Grundlagenzeile *zusammengeführt am … aus …* eines Wertpapiers öffnet
die Liste beim Ergebnis dieser Zusammenführung; eine, die älter ist als die
neuesten 100, wird als außerhalb der Liste genannt. Die Liste ist nur zum
Lesen:
Ein Rückgängigmachen gibt es nicht, und nichts in ihr schreibt. Solange es
keine Zusammenführung gibt, sagt sie, wo eine beginnt — **Zusammenführen in…**
im Zeilenmenü jedes Kontos, Depots und Wertpapiers. Auf dem Telefon ist jede
Zusammenführung zwei Zeilen, *Quelle → Ziel* über *Datum · Art · Von*, das
Ergebnis darunter.

Ihr Agent liest dieselben Protokolle mit `GET /api/v1/merges` (MCP
`portfolixir.merges.list`), auch die entfernten Buchungen je Grund.

#### Portfoliodatensätze (Kompatibilität)

Portfolios bleiben als **interne Kompatibilitätsdatensätze** im Schema, in der
JSON-API und im Importpfad erhalten. Die Seite **Konten & Depots** in der
Gruppe Pflege trägt ein eingeklapptes, schreibgeschütztes Panel
**Portfoliodatensätze (Kompatibilität)**, das jeden Datensatz auflistet —
Name, Basiswährung, Anlagedatum, Quelle (UI, API, Import oder Seed, abgeleitet
aus dem Audit-Journal) sowie die Zahl der gebundenen Depots und Geldkonten —
damit über API/MCP angelegte Datensätze nie unsichtbar werden. Es gibt keine
Anlage- oder Bearbeitungs-UI; die API-Schreibendpunkte sind veraltet (siehe
[API und MCP](/de/integration/api-and-mcp.html)), und eine Folge-Story
verschmilzt die Datensätze nach zwei Releases ohne externe Portfolio-Writes
in Buckets und Ansichten.
