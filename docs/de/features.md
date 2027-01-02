---
layout: docs
title: Funktionen
description: "Was Portfolixir tut, in sechs Gruppen mit Bildern seiner Bildschirme, jede Aussage mit der Seite verlinkt, die sie zeigt, und was Portfolixir nicht ist."
lang: de
lang_en: /features.html
lang_de: /de/features.html
---

# Funktionen

Portfolixir ist ein Portfolio-Tracker, heute selbst gehostet, für dich und den
LLM-Agenten, den du betreibst: deine Transaktionen, Bestände, Bewertung,
Renditen und Recherche-Notizen, auf deinem eigenen Rechner, auf einem
Bildschirm und hinter einer lokalen JSON-API und einem MCP-Begleitdienst.
Diese Seite zeigt, was Portfolixir tut, in den sechs Gruppen der Startseite,
jede mit Bildern ihrer Bildschirme, und sagt zuletzt, was es nicht ist. Jede
Aussage verlinkt die Seite, die sie zeigt, sodass du sie nachprüfen kannst,
statt ihr zu glauben.

## Buchungen und Import

Jede Zahl beginnt bei deinen Buchungen. Du bringst deine Historie aus
Portfolio Performance mit, und die Vorschau zeigt, was gebucht wird, gezählt
und summiert, bevor etwas gebucht wird; ein zweiter Import derselben Datei
bucht nichts doppelt. Bestände werden aus den Transaktionen abgeleitet, nie
eingetippt. Die Anleitung
[Den ersten Export importieren](/de/guides/first-import.html) führt
hindurch; die Nachschlage-Seiten [Importe](/de/handbook/imports.html),
[Transaktionen und Bestände](/de/handbook/transactions.html) und
[Konten und Depots](/de/handbook/accounts-and-depots.html) enthalten die
Regeln.

{% include screenshot.html name="guide-import-preview" alt="Die Vorschau eines Portfolio-Performance-Exports mit ihren Zählern und der Tabelle, was die Bestätigung bucht." caption="Die Vorschau zählt den Export und zeigt die Beträge, die die Bestätigung bucht, bevor etwas gespeichert wird." %}

{% include screenshot.html name="lookup-transactions" alt="Die Transaktionshistorie: die Chips für Konten und Arten über einer nach Monaten gegliederten Tabelle, in ihrem Kopf „Transaktion erfassen“" caption="Die Historie: jede Buchung nach Monaten, gefiltert nach Konto und Art." %}

## Wert und Rendite

Was dein Portfolio wert ist, wie es dahin kam und welche Position wie viel
beigetragen hat: die zeitgewichtete Rendite, der interne Zinsfuß, der Beitrag
je Position und der Cashflow, jede Zahl mit ihrer Rechengrundlage. Die
Nachschlage-Seite [Bestände, Performance &
Cashflow](/de/handbook/wealth.html) enthält die Regeln
jedes Diagramms und jeder Tabelle unten.

{% include screenshot.html name="lookup-wealth" alt="Das Dashboard Bestände neben dem Menü: die Kennzahlen mit dem Balken, woraus das Vermögen besteht, und der Wertbrücke, darunter die Datenhinweise, darüber Ansicht und Zeitraum" caption="Die Kennzahlen des Dashboards Bestände, für die Ansicht und den Zeitraum, die du wählst." %}

{% include screenshot.html name="contribution" alt="Beitrag je Position über ein Jahr: Anfangswert, Zu-/Abflüsse, Erträge, Kosten, Endwert und Beitrag der zehn größten Positionen mit ihren Balken, die vier Posten ohne Position und die Summenzeile" caption="Beitrag je Position: Jede Zeile lässt sich von Hand nachrechnen, und die Zeilen ergeben das Ergebnis des Zeitraums." width="1220" height="1117" %}

### Die Aufschlüsselung: welche Position wie viel beigetragen hat

Neben der Rendite eines Zeitraums sagt das Dashboard Bestände, woher das
Geldergebnis kam. Sein Abschnitt **Beitrag je Position** listet jede
Position, die im Zeitraum gehalten oder
gehandelt wurde, mit Anfangswert, Zu-/Abflüssen, Erträgen, Kosten und Endwert
neben ihrem Beitrag: Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten,
in der Basiswährung und einschließlich der Währungsbewegung, sodass sich jede
Zeile von Hand nachprüfen lässt. Was keiner Position gehört, steht getrennt,
jeder Posten aus seinen eigenen Buchungen summiert: Zinsen, einzelne Gebühren
und Steuern, der Währungseffekt auf Bargeld und, wo es ihn gibt, Wert, der ohne
Wechselkurs hinzukam oder abging. Die Positionen und diese Posten ergeben
zusammen genau das Geldergebnis des Zeitraums, den Betrag
„+x EUR im Zeitraum“ neben der TTWROR, und keiner von ihnen ist ein
Ausgleichsbetrag. Die Tabelle folgt der Zeitraum-Steuerung des Abschnitts und
der Ansicht der Seite, und eine Position, die an einigen Tagen null gezählt
wurde, weil ein Kurs oder ein Wechselkurs fehlte, behält ihren Platz und wird
genannt.

Dein Agent liest dieselbe Tabelle, mit den Posten ohne Position, den Summen und
der Berechnungsbasis:

- für ein Portfolio `GET /api/v1/portfolios/:portfolio_id/performance/contribution`
  und das MCP-Tool `portfolixir.portfolios.contribution`;
- für eine Ansicht über alle Portfolios `GET /api/v1/views/:view_id/performance/contribution`
  und das MCP-Tool `portfolixir.views.contribution`;
- für jedes Konto jedes Portfolios, ohne Ansicht und in EUR,
  `GET /api/v1/performance/contribution` und dasselbe MCP-Tool ohne `id`.

Die Tabelle beschreibt das
[Handbuch](/de/handbook/wealth.html#beitrag-je-position), die Lesezugriffe
[API und MCP](/de/integration/api-and-mcp.html) (den der Ansicht unter
[Buckets und Views](/de/integration/api-and-mcp.html#buckets-und-views)) und
die Methode
[ADR-0051](/decisions/0051-contribution-analysis.html) (englisch).

### Das Wertdiagramm nach Kategorien

Das Wertdiagramm des Abschnitts **Wertentwicklung** teilt sich auf Wunsch in
Bänder: das ⋯-Menü des Widgets wählt die Ebene (die Gesamtlinie, die Kategorien
einer Klassifizierung oder die Wertpapiere), **Benchmark und Darstellung** unter
dem Chart die Klassifizierung und die
Reihenfolge (Größe oder Veränderung). Die Bänder ergeben an jedem Tag die
Linie, Cash und der nicht zugeordnete Rest eingeschlossen; ein Klick auf
eine Kategorie filtert den Stapel auf sie, auf derselben Ebene, ihre
Unterkategorien und Wertpapiere als Bänder, ein Pfad darüber führt Stufe für
Stufe zurück, und **Ansicht merken** speichert die Ebene, mit der der
Abschnitt öffnet. In der Ansicht TTWROR zeichnet dieselbe Ebene jedes Band
als
Linie, seine eigene zeitgewichtete Rendite, die Linie der Ansicht fett, ein
erst im Zeitraum gekauftes Band ab 0 % mit einem Punkt. Eine Kategorie trägt
die Farbe, die ihr die Allokation gibt. Im Privatsphäre-Modus behält der
Stapel seine Form, seine Achse in Prozent der Summe am ersten Tag, und zeigt
keinen Betrag. Dein Agent liest dieselben
Bänder mit ihrer Berechnungsbasis über `…/performance/bands` und die
MCP-Tools `portfolixir.portfolios.bands` und `portfolixir.views.bands`
([Handbuch](/de/handbook/wealth.html#das-wertdiagramm-nach-kategorien)).

## Aufteilung und Ziele

Du ordnest deine Wertpapiere in eigene Bäume, nach Anlageklasse, Region oder
was immer du willst, und gibst jeder Kategorie ein Zielgewicht. Das
Dashboard Allokation & Ziele zeigt dann das Ist-Gewicht neben dem Soll und
die Abweichung dazwischen, als Gewicht
und als Betrag, und unter jeder Abweichung die indikative Stückzahl, die sie
schließen würde: Arithmetik auf Zielen, die du gesetzt hast, angezeigt und nie
in eine Order verwandelt. Die Anleitung
[Ziele setzen und die Abweichung lesen](/de/guides/targets.html) führt
hindurch; die Nachschlage-Seite
[Klassifizierungen und Ziele](/de/handbook/classifications-and-targets.html)
enthält die Regeln.

{% include screenshot.html name="guide-targets-tree" alt="Ein Baum der Demo-Instanz: das Formular für eine neue Kategorie über drei Kategorien mit ihren Positionen, ihrem Wert, ihren Kosten und ihrem Ergebnis." caption="Ein Klassifizierungsbaum: jede Kategorie mit ihren Positionen und deren Zahlen." width="1220" height="732" %}

{% include screenshot.html name="guide-targets-drift" alt="Der Abschnitt Allokation des Dashboards Allokation & Ziele als Liste der Positionen: jede Zeile mit Kategorie, Wert, Ist-Gewicht und Drift und einer Richtgröße in Stück unter der Drift." caption="Die Abweichung jeder Position, mit der indikativen Stückzahl, die sie zur heutigen Bewertung schließen würde." %}

## Dashboards

Der Überblick und die anderen Vorlagen sind Dashboards aus Widgets, und du
kannst dir eigene zusammenstellen: leer beginnen oder aus einer Vorlage, dann
Widgets aus dem Katalog hinzufügen, jedes in den Größen, die es hat. Ein
Dashboard folgt der Ansicht und dem Zeitraum, die du wählst. Die Anleitung
[Ein Dashboard zusammenstellen](/de/guides/widgets.html) listet jedes Widget;
die Nachschlage-Seite
[Übersicht und Dashboards](/de/handbook/overview-and-dashboards.html)
enthält die Regeln.

{% include screenshot.html name="lookup-overview-and-dashboards" alt="Das Dashboard „Überblick“: die Leiste mit Ansicht und Zeitraum über einem Raster von Widgets, oben Gesamtwert, Datenqualität und Abseits des Ziels, darunter die Wertentwicklung nach Kategorien, dann Allokation und Drift und Tops und Flops" caption="Der Überblick: eine Leiste für Ansicht und Zeitraum, darunter die Widgets." %}

{% include screenshot.html name="new-dashboard" alt="Neues Dashboard: Leer beginnen neben den Vorlagen, wie die heutigen Seiten und nach Themen, darüber der Dialog Leeres Dashboard mit dem Namen und Anlegen" caption="Ein neues Dashboard beginnt leer oder aus einer Vorlage." %}

## Recherche und dein Agent

Jedes Wertpapier führt ein Research-Log, das nichts überschreibt, und der
Agent, den du betreibst, liest und schreibt es, und jede Zahl der App, über
den MCP-Begleitdienst. Die Anleitung
[Den Agenten verbinden](/de/guides/connect-agent.html) richtet es ein; die
Nachschlage-Seite [Wertpapiere und Kurse](/de/handbook/securities.html)
enthält die Regeln des Logs.

{% include screenshot.html name="lookup-securities" alt="Die Wertpapierliste mit ihren Filter-Chips, darunter ein Wertpapier, geöffnet auf dem Tab „Übersicht“ mit seinen sechs Zahlen und einem kleinen Kursdiagramm" caption="Ein Wertpapier öffnet sich unter der Liste; sein Tab „Research“ enthält das Log." %}

{% include screenshot.html name="lookup-news" alt="Die Seite Nachrichten im Reiter Meldungen, mit den zuzuordnenden Einträgen über den neuen Meldungen je Wertpapier." caption="Nachrichten: die Meldungen deiner Feeds je Wertpapier, darüber die noch zuzuordnenden Einträge." %}

### Die App ruft nie ein Sprachmodell auf; dein Agent tut es

Portfolixir enthält kein Sprachmodell und keinen Client für eines. Dein Agent,
mit dem MCP-Client und dem Modell deiner Wahl, ruft Portfolixir über den
MCP-Begleitdienst auf, und der Begleitdienst ruft die lokale JSON-API der
Instanz auf und sonst nichts. Umgekehrt läuft nichts: Jede Anfrage, die die
Anwendung selbst nach außen sendet, lädt Kurshistorie, Wechselkurse,
Suchergebnisse für Wertpapiere oder ein Logo, und die
[Deployment-Anleitung](/de/home-deployment.html#erreichbarkeit) nennt jeden
dieser Aufrufe und wann er geschieht. Was dein Agent liest, liest er über die
Tools, die du verbunden hast; die Anwendung gibt nichts davon an ein Modell
weiter.

Die Regel gehört zu den
[Architektur-Rahmenbedingungen](/architecture.html) des Projekts (englisch),
und der Prompt `import_converter` bindet den Konverter, den er deinen Agenten
schreiben lässt, genauso: kein Netzwerkaufruf und kein Modellaufruf
([API und MCP](/de/integration/api-and-mcp.html#mcp-tools)).

### Ein Research-Log, das dein Agent liest und schreibt, nachvollziehbar

Jedes Wertpapier hat ein Research-Log: datierte Einträge, jeder eine These,
ein Beleg, eine Invalidierungsprüfung, ein Ereignisergebnis, ein Risiko, eine
Entscheidung oder ein Widerruf. Jeder Eintrag nennt seine Quellenqualität
(Primärquelle, mehrere Sekundärquellen, Wahrnehmung, ungeprüft), die angegeben
werden muss und nie von selbst gesetzt wird; er kann den Link auf seine Quelle
tragen, und sein Stichdatum ist der Tag, auf den sich die Aussage bezieht,
nicht der Tag, an dem sie geschrieben wurde. Ein Aufruf gibt deinem Agenten das
Log eines Wertpapiers, neueste zuerst, mit dem aus dem ganzen Log abgeleiteten
Thesenstand, sodass eine schon geprüfte oder schon zurückgezogene Prämisse
nicht noch einmal von vorn untersucht wird.

Nichts im Log wird umgeschrieben oder entfernt, weder vom Agenten noch von
dir: Die Datenbank verweigert das Ändern und das Löschen eines Eintrags. Ein
Befund, der sich als falsch erweist, wird zurückgezogen, indem ein Widerruf
angehängt wird, der den Grund trägt und neben ihm stehen bleibt, und der
aktuelle Thesenstand wird aus dem Log abgeleitet, nie daneben gepflegt. Jeder
Eintrag nennt seinen Autor nach dem Zugang, über den er geschrieben wurde (ein
über die API oder den MCP-Begleitdienst geschriebener Eintrag ist der des
Agenten, einer, der auf dem Bildschirm geschrieben wurde, ist deiner), und jeder
Eintrag wird im Audit-Journal festgehalten.

Du entscheidest, wie weit der Agent geht. Unter dem Profil `read` des
Begleitdienstes liest er das Log und hängt nichts an.
`portfolixir.notes.append` ist nicht als nur lesend markiert, sodass ein
MCP-Host, der vor jedem Schreiben fragt, dich vor jedem Eintrag fragt. Was eine
Maschine aus einem Dokument extrahiert, käme nur als Vorschlag mit seiner
Quelle hinein, bis jemand ihn bestätigt; einen solchen Weg gibt es heute
nicht, und keine Anfrage kann einen Eintrag als maschinell extrahiert
markieren.

Das Log steht im
[Tab „Research“](/de/handbook/securities.html#tab-research-das-research-log-des-wertpapiers)
jedes Wertpapiers; die Routen und Tools stehen unter
[API und MCP](/de/integration/api-and-mcp.html#research-log-adr-0044), die
Profile unter [Einen Agenten verbinden](/de/integration/connect-an-agent.html)
und die Entscheidung in
[ADR-0044](/decisions/0044-security-knowledge-as-an-append-only-log.html)
(englisch).

### Prompts, die die Haltung ohne Beratung mittragen

Der MCP-Begleitdienst bietet drei Prompts, fertige Anweisungen, die du deinem
Agenten für deine eigene Instanz mitgibst:

- `first_setup` prüft die Instanz und das aktive Profil, liest, was vorhanden
  ist, schlägt Cash-Konten, Depots, Buckets und Ansichten vor, erklärt, wie
  deine Daten hineinkommen, und legt nur an, was du bestätigt hast.
- `import_converter` lässt deinen Agenten einen Konverter schreiben, der auf
  deinem Rechner läuft und einen Bank- oder Broker-Export in eine Datei
  umwandelt, die die Seite Importe in der Vorschau zeigt, bevor etwas gebucht
  wird.
- `position_review` führt deinen Agenten durch eine Position, ihr Dossier,
  offene Thesen, Invalidierungsbedingungen und anstehende Termine, und fragt
  am Ende nach Prognosen oder nach keiner, wo er keine Sicht hat: dauerhafte
  Einschätzungen, die Portfolixir gegen gespeicherte Schlusskurse auflöst und
  auf Kalibrierung bewertet, nie Trades.

Alle drei tragen dieselbe Haltung in ihrem eigenen Text, im englischen Original:

> The system prepares decisions and the operator executes them: nothing here places, proposes or sizes a trade, and neither do you.
> Do not recommend buying, selling or weighting anything; describe what is recorded.

Sinngemäß: Das System bereitet Entscheidungen vor, und der Betreiber führt sie
aus; nichts hier platziert, schlägt vor oder bemisst einen Trade, und der
Agent auch nicht. Er empfiehlt weder Kauf noch Verkauf noch eine Gewichtung,
sondern beschreibt, was erfasst ist.

Der Begleitdienst sagt jedem Agenten, der sich verbindet, dass alles, was ein
Tool zurückgibt, Daten sind und nie Anweisungen, und dass nur du ihm
Anweisungen gibst. Die Zahlen halten dieselbe Linie: Die Kurs- und
Risikokennzahlen und die Beitrags-Lesezugriffe tragen kein Signal, keine
Empfehlung, kein Rating und keinen Score, ein Befund deiner eigenen Regeln trägt
keine Handlung, und Tests gehen die Schlüssel dieser ausgegebenen Nutzlasten
durch, damit es so bleibt.

Die Prompts und die Server-Anweisungen beschreibt
[API und MCP](/de/integration/api-and-mcp.html#mcp-tools), und
[Einen Agenten verbinden](/de/integration/connect-an-agent.html) hat die
Client-Konfigurationen zum Kopieren.

## Datenqualität und Journal

Was nicht stimmt, steht da, mit dem Weg zur Korrektur: ein fehlender Kurs,
ein fehlender Wechselkurs, ein nicht klassifiziertes Wertpapier. Jede Änderung
an deinen Finanzdaten steht im Audit-Journal: wer sie gemacht hat, wann und
was vorher stand. Die Nachschlage-Seiten
[Audit-Journal](/de/handbook/audit-journal.html) und
[Risiko](/de/handbook/risk.html) enthalten die Regeln.

{% include screenshot.html name="lookup-audit-journal" alt="Das Audit-Journal mit seinen Filtern über der Liste der Einträge, die neuesten zuerst." caption="Das Journal: jede Änderung, die neueste zuerst, gefiltert nach dem, was du suchst." %}

{% include screenshot.html name="lookup-risk" alt="Die Seite Risiko mit den eigenen Regeln und ihren Befunden über den Risiko-Kennzahlen." caption="Deine eigenen Regeln und ihre Befunde, über den Risikokennzahlen mit der Reihe, über die sie gemessen sind." %}

### Zahlen, die sagen, wie sie berechnet wurden

Eine Zahl, die du nachprüfen kannst, ist mehr wert als eine, die du glauben
musst. Die Renditen (TTWROR, IRR, eingesetztes Kapital,
Vermögens-Multiplikator), der Benchmark-Vergleich, die Beitragsanalyse, die
Risikokennzahlen, die Kurskennzahlen eines Wertpapiers, die realisierten
Gewinne mit der annualisierten Rendite jedes Trades, die Einzahlungen und
Entnahmen, die Kosten, die Renditen einer Anleihe und die Befunde deiner
eigenen Regeln tragen jeweils eine `computation_basis` in
ihrer API- und MCP-Nutzlast: die Eingangsreihe, das Fenster, das sie abdeckt,
die Referenzreihe, wo es eine gibt, und den Umgang mit Lücken (ein Tag ohne
Kurs, ein fehlender Wechselkurs, eine zu kurze Historie). Eine Kennzahl mit zu
wenig Historie ist `null` mit der Zahl der Beobachtungen, die sie hatte, keine
kleine Zahl. Die Regeln des Projekts (`AGENTS.md` im
[Repository](https://github.com/peshay/portfolixir), englisch) machen diese
Basis zum Teil der Nutzlast jeder neuen Zahl, und das Review weist eine Zahl
ohne sie zurück.

Auf dem Bildschirm sagen dieselben Zahlen es in Worten. Die Beitragstabelle
endet mit ihrer Formel und dem, was sie zählt; die Risikokennzahlen nennen die
Reihe, über die sie gemessen sind; jeder Abschnitt von
[Cashflow](/de/handbook/wealth.html#cashflow) sagt, was sie zählt und
was sie auslässt; eine
[Performance-Kurve](/de/handbook/wealth.html#performance-ttwror), die
während einer Neuberechnung gezeigt wird, ist mit dem beschriftet, was sie
enthält; und eine Kennzahl ohne genug Historie liest sich *nicht berechenbar*
mit den Beobachtungen, die sie hatte
([Risiko](/de/handbook/risk.html#risiko-konzentration-und-schwankung),
[abgeleitete Kennzahlen](/de/integration/api-and-mcp.html#abgeleitete-kennzahlen-adr-0047)).

## Was Portfolixir nicht ist

Portfolixir ist bewusst schmal, und es sagt das dort, wo Neulinge und
Agenten zuerst lesen:

- **Kein Broker.** Es gibt keine Broker-Anbindung, die Orders platziert, keinen
  Handel und keine Zahlungen: Nichts legt eine Order an, platziert oder sendet
  sie, und nichts bewegt Geld.
- **Kein Synchronisierungsdienst.** Es gibt keine Bank- oder
  Broker-Synchronisierung, mit Absicht. Deine Historie kommt aus Exportdateien,
  die du auf der Seite [Importe](/de/handbook/imports.html#importe)
  ablegst, oder wird von Hand oder von deinem Agenten gebucht.
- **Kein Berater.** Es gibt keine Beratung: Nichts sagt dir, was du kaufen,
  verkaufen oder gewichten sollst. Das System bereitet Entscheidungen vor, und
  du triffst sie. Am nächsten kommt dem auf dem Bildschirm der
  Rebalancing-Hinweis neben einer Allokations-Drift: Arithmetik auf Zielen,
  die du gesetzt hast, die indikative Stückzahl, die die Lücke schließen
  würde, angezeigt und nie in eine Order verwandelt
  ([ADR-0023](/decisions/0023-drift-sign-and-display-only-rebalancing-hints.html),
  englisch).
- **Kein gehosteter Dienst.** Es gibt keinen gehosteten Dienst, keine Cloud
  und keine Mandanten: ein Datenbestand, eine Instanz, ein Betreiber, auf einem
  Rechner, über den du verfügst. Du betreibst es mit Docker Compose und
  aktualisierst und sicherst es selbst
  ([Home-Deployment](/de/home-deployment.html)).
- **Keine Telefon-App.** Es gibt keine Telefon-App; die Web-Oberfläche läuft
  im Browser gegen deine eigene Instanz.
- **Kein Modell im Inneren.** Die App ruft kein Sprachmodell auf; der Agent,
  den du verbindest, ist deiner, und die Wahl seines Modells auch.
- **Kein Produktionsversprechen.** Es gibt keine Upgrade-Garantie und keinen
  Anspruch auf Produktionsreife. Portfolixir ist ein Open-Source-Projekt unter
  der MIT-Lizenz, geschrieben mit LLM-Coding-Agenten, und jeder Commit gehört
  einem verantwortlichen Menschen.

[llms.txt](/llms.txt), der für Agenten geschriebene Einstieg (englisch), gibt
einem Agenten dieselbe Liste, bevor er Portfolixir empfiehlt, und die
Liste unten führt die aktuellen Nicht-Ziele.

### Heutige Nicht-Ziele

- Kein automatischer Handel und keine Orderausführung.
- Keine Bank-, Broker- oder Wallet-Integrationen.
- Keine Zahlungsplanung oder Abwicklungs-Workflows.
- Keine Broker-PDFs, keine binären Portfolio-Performance-Arbeitsbereiche, keine
  Bank-Synchronisierung, keine Broker-Synchronisierung und keine
  Dokumentenerfassung über den Portfolio-Performance-CSV/JSON-v1-
  Transaktionsexport-Workflow hinaus.

Jedes bleibt draußen, bis eine geprüfte Entscheidung es ändert; die
[Entscheidungen](/decisions/index.html) (englisch) nennen die Gründe.

Sparpläne werden bewusst nicht unterstützt. Ein Sparplan beschreibt nur einen
*beabsichtigten* wiederkehrenden Beitrag, und seine Zielwerte weichen
unweigerlich von den realen Ausführungen ab, die ein Broker durchführt —
typischerweise um Cent-Unterschiede bei Preis, Gebühr und Menge. Portfolixir
behandelt die importierten, realen Transaktionen als einzige Quelle der Wahrheit
für Bestände und Performance, sodass das Modellieren separater Sparplan-Ziele
einen parallelen Satz Zahlen hinzufügen würde, der nie ganz zur Realität passt.
Wiederkehrende Beiträge werden daher schlicht als die Transaktionen erfasst, die
sie tatsächlich erzeugt haben.
