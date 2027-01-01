---
layout: docs
title: Bedienung
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Bedienung."
lang: de
lang_en: /handbook/interface.html
lang_de: /de/handbook/interface.html
kind: lookup
order: 21
---

## Was du hier siehst

Hier geht es um den Rahmen, den jede Seite teilt. Auf einem breiten Fenster hat das Menü an der Seite drei Gruppen: Dashboards, mit deinen Dashboards und „Neues Dashboard“; Entdecken, mit Vermögen, Wertpapiere, Nachrichten und „Alle Widgets“; und am Fuß, leiser, die Pflege. Auf einem hochkant gehaltenen Telefon wird es zur Tab-Leiste mit Dashboards, Wertpapiere, Nachrichten und Mehr. Die Kopfleiste trägt den Titel der Seite, das Auge, das alle Beträge verbirgt, die Menüs für Erscheinungsbild und Akzentfarbe sowie EN und DE für die Sprache. Das Ergebnis einer Aktion erscheint in der Seite neben ihrem Bedienelement und bleibt stehen, bis du weitergehst. Hinweise sind auf zwei Zeilen gekürzt, mit „mehr“ für den Rest, und das ⓘ neben einer Überschrift sagt, wie ihre Zahlen berechnet werden.

{% include screenshot.html name="dashboard" width="1440" height="2160" alt="Ein Dashboard mit dem Menü an der Seite und der Kopfleiste darüber." caption="Links die drei Gruppen des Menüs; oben rechts das Auge, Erscheinungsbild, Akzentfarbe und Sprache." %}

## Was du tun kannst

- [Sich im Menü zurechtfinden, auf einem breiten Fenster und auf dem Telefon](#verhalten-der-oberfläche)
- [Erscheinungsbild, Akzentfarbe und Sprache wählen](#verhalten-der-oberfläche)
- [Alle Beträge auf dem Bildschirm verbergen](#privatsphäre-modus)
- [Hinter dem ⓘ nachlesen, wie eine Zahl berechnet wird](#verhalten-der-oberfläche)
- [Daten und Zahlen so eingeben, wie deine Sprache sie schreibt](#verhalten-der-oberfläche)
- [Ein Widget auf ein Dashboard legen oder ein neues anlegen](/de/guides/widgets.html)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Verhalten der Oberfläche

- Der aktive Seitentitel und eine kurze Kontextzeile leben in der oberen Leiste.
  Der Seiteninhalt beginnt direkt mit einem Arbeitsbereich über die volle Breite,
  sodass jede aktive Menü-Route den verfügbaren Platz ohne wiederholte
  Seitenüberschrift oder äußere Seitenränder nutzt.
- Die Wertpapierliste nutzt einen Arbeitsbereich über die volle Breite statt
  generischer Panel-Optik; die Toolbar bleibt am oberen Rand des Arbeitsbereichs
  fixiert, und die Tabelle nutzt darunter die volle horizontale Breite.
- Aktions-Feedback erscheint **im Seitenfluss, nicht als schwebender Toast**:
  Während eine Hintergrund-Aktion läuft (Kurs-Sync, Logo-Suche), zeigt das
  auslösende Bedienelement einen Beschäftigt-Zustand, und das Ergebnis
  erscheint im Seitenfluss nahe den Bedienelementen — Erfolg als Hinweis, ein
  Fehlschlag als Problem-Hinweis mit Begründung. Ein Ergebnis bleibt sichtbar
  bis zur nächsten Aktion, einer Navigation oder dem expliziten
  Schließen-Knopf; nichts verschwindet über einen Timer.
- Eine Seite lädt ihre Zahlen über eine laufende Verbindung zum Server. Steht
  sie nach etwa fünf Sekunden noch nicht, oder ging sie verloren und kam nicht
  wieder, sagt das eine Zeile unter der oberen Leiste: „Keine Verbindung zum
  Server. Die Zahlen laden, sobald sie wieder steht.“ Sie bleibt beim Scrollen
  im Blick und verschwindet von selbst, sobald die Seite wieder verbunden ist;
  bis dahin bewirken die Bedienelemente der Seite nichts.
- In einem Klassifizierungsbaum sind Kategorien standardmäßig eingeklappt (klicke
  eine Kategorie, um sie aufzuklappen); die Suche klappt die passenden Kategorien
  auf. Lange Wertpapiernamen werden auf eine Zeile gekürzt, mit dem vollen Namen
  beim Überfahren, und der Ticker wird neben dem Namen gezeigt.
- Jedes zugeordnete Wertpapier zeigt seine **aktuelle Menge** (über jedes
  Wertpapierkonto jedes Portfolios summiert) und seinen **aktuellen Marktwert** im
  EUR-Hub, bewertet aus dem letzten Kurs (mit Rückfall auf den zuletzt eigenen
  Handelspreis, wie die Portfoliobewertung). Bestände und Werte werden **einmal**
  für den ganzen Baum geladen, nachdem die Seite verbunden ist, sodass ein großer
  Baum nie eine Abfrage je Zeile auslöst.
- Ein Schalter **Current positions only** ist standardmäßig an. Er verbirgt
  Wertpapiere, die nicht mehr gehalten werden (aktuelle Menge null), sodass alte oder
  vollständig verkaufte Zuordnungen den Baum nicht überladen. Nichts wird still
  verworfen: jede Kategorie zeigt einen Zähler **+N without holdings** für die
  verborgenen Wertpapiere, und das Ausschalten des Schalters zeigt sie wieder.
- Jede Kategoriezeile aggregiert den **Wert** und die **Positionsanzahl** der
  aktuell in ihr und ihren Unterkategorien sichtbaren Wertpapiere, sodass die
  Summen dem Schalter folgen. Seit Issue #805 (C8 des Reviews vom 2026-09-12,
  Variante A) stehen die Zahlen in benannten, rechtsbündigen Spalten unter
  einem Kopf — **Positionen · Wert · Einstand · Ergebnis** — eine leere
  Kategorie zeigt 0 Positionen und für Wert, Einstand und Ergebnis ein
  gedämpftes „—" statt einer Reihe Nullen (eine Anzahl ist immer eine Zahl;
  der Strich sagt, dass es keine Zahl zu nennen gibt), der Prozentwert des
  Ergebnisses lautet „+13,7%", der Zähler
  der verborgenen Positionen ist ein gedämpftes Suffix des Kategorienamens,
  und die Basis des Ergebnisses („heutige Zusammensetzung, keine
  Periodenrendite") ist eine Basiszeile mit ⓘ; auf dem Telefon behält die
  Zeile Wert und Ergebnis, auf zwei Zeilen: der Kategoriename (umbrochen statt
  abgeschnitten) mit dem Zähler der verborgenen Positionen oben, Wert und
  Ergebnis darunter unter ihren Spaltenköpfen.
- **Das Menü hat drei Gruppen** (Amendment von ADR-0022 vom 2026-11-21,
  ADR-0062 §9, Sprint 31):
  - **Dashboards**: Ihre Dashboards in der Reihenfolge, die Sie ihnen
    gaben (**Platz im Menü**, im Bearbeitungsmodus eines Dashboards), jedes öffnet `/dashboards/<id>`; ohne gespeichertes Dashboard die
    mitgelieferte Vorlage **Überblick**, markiert als **Vorlage**, die `/`
    öffnet. Zuletzt kommt **Neues Dashboard**.
  - **Entdecken**: **Vermögen** (mit seinen Reitern, bis seine Abschnitte
    Widgets werden), **Wertpapiere**, **Nachrichten** und **Alle Widgets**.
  - **Pflege**, ruhiger, am Fuß: **Transaktionen** (mit dem Reiter Import),
    **Konten & Depots**, **Ansichten**, **Klassifizierungen** und das
    **Audit-Journal**.

  Der Eintrag der Seite, auf der man steht, ist markiert, wie bisher. Das
  Menü listet nur, was existiert — keine deaktivierten
  Roadmap-Platzhalter. Der Import ist ein Reiter von
  Transaktionen, kein eigener Menüeintrag. Buckets haben
  keinen Menüeintrag (ADR-0024): Sie werden als Chips auf den Zeilen von
  Konten & Depots und auf der Ansichten-Seite verwaltet, die der Link
  **Ansichten** des Sicht-Umschalters öffnet. **Jede Adresse des früheren
  Menüs antwortet weiter** (`/snapshots`, `/tax`, `/risk`, `/predictions`,
  `/securities`, `/news`, `/transactions`, `/imports`, `/portfolios`,
  `/buckets`, `/classifications`, `/journal`), damit ein Lesezeichen oder ein
  Link in diesem Handbuch funktioniert; `/portfolio`, `/cashflow` und
  `/income`, deren Seiten es nicht mehr gibt, führen zu dem Dashboard, das
  zeichnet, was die Seite gezeichnet hat
  ([Cashflow](/de/handbook/wealth.html#cashflow) nennt, wohin jede Adresse
  der beiden letzten führt).
- **Alle Widgets** (`/widgets`, ADR-0062 §1) ist der Katalog als Seite:
  jedes Widget der App, nach Thema (Überblick, Performance, Allokation,
  Risiko, Analysen, Steuern), jedes mit den Größen, die es annimmt, als Chips (S, M,
  L, XL und **Voll**, die volle Größe des Widgets, die sich an Ort und
  Stelle auf seinem Dashboard öffnet) und **hinzufügen ›**.
  **Suchen …** behält die Widgets, deren Name den eingegebenen Text
  enthält. **hinzufügen ›** fragt, auf welches Ihrer Dashboards: Das
  Widget kommt dort in seiner kleinsten Größe an den ersten freien Platz
  des Rasters (Zeile für Zeile, von links nach rechts), als ein
  Schreibvorgang im Audit-Journal; die Seite sagt dann, wohin es kam, und
  verlinkt das Dashboard. Wurde dieses Dashboard geändert, seit die Liste
  gelesen wurde (ein anderer Tab, Ihr Agent), wird nichts hinzugefügt: Die
  Liste zeigt die Dashboards, wie sie jetzt sind, und Sie wählen erneut.
  Ein Dashboard mit 40 Widgets, mehr nimmt es nicht, wird abgelehnt. Ist
  noch kein Dashboard gespeichert, bietet die Wahl an, die Vorlage
  **Überblick** mit dem Widget zu kopieren oder ein **Neues Dashboard**
  anzulegen. Die Widgets, die der Umbau der weiteren Screens bringt, stehen
  **gestrichelt** da, mit „kommt mit dem Umbau seines Screens“ (seit Sprint
  45 Prognosen als Kachel und, unter **Einkommen und Steuer**, Freibetrag):
  Sie stehen dort, damit man weiß, dass sie kommen, und lassen sich noch
  nicht hinzufügen; auch die API lehnt sie in einem Layout als unbekannte
  Art ab.
- **Neues Dashboard** (`/dashboards/new`, Sprint 32) öffnet eine Galerie:
  **Leer beginnen**, dann **Wie die bisherigen Seiten · die
  Start-Dashboards** (Überblick, und jede Seite von Vermögen, sobald ihr
  Durchgang kommt), dann **Themen**: **Performance** (die
  Rendite auf 1M, YTD, 3J und Max festgepinnt, ihr Verlauf über den
  Zeitraum des Dashboards, die Rendite je Monat, Tops und Flops und der
  Beitrag je Position), **Krypto Lover** (Bitcoin-Zyklus,
  Wertentwicklung, Tops und Flops, Abstand zum Hoch und Dips im
  Vergleich; es fragt nach Ihrer Krypto-Ansicht), **Rücksetzer** (Dips
  und Crashes über das Jahr und auf 1M festgepinnt, Dips im Vergleich,
  Tops und Flops auf 1W und auf 1M festgepinnt und noch einmal Dips im
  Vergleich, nach den Erholungen) und **Einkommen & Steuer** (Erträge,
  Kosten, der steuerfreie Verkaufsspielraum und die Handelsaktivität).
  Jede Karte zeigt ihr Raster im
  Kleinen, wie viele Widgets sie hält und welche; eine Vorlage, deren
  Widgets nicht alle gebaut sind, erscheint nicht. Ein Klick öffnet einen
  Dialog mit dem Namen, vorgeschlagen aus dem Titel der Vorlage und, wo
  eines Ihrer Dashboards ihn schon trägt, als „… (2)“; ein Thema, das
  danach fragt, fragt auch nach seiner **Ansicht**, der eigenen des
  Dashboards (keine folgt der in der Leiste). **Anlegen** speichert es, ein
  Schreibvorgang im Audit-Journal, und öffnet es (Leer beginnen im
  Bearbeitungsmodus mit offenem Katalog); es steht am Ende des Menüs. Ein Name, der
  leer ist, länger als 60 Zeichen oder ein Steuerzeichen trägt, wird am
  Feld abgelehnt; mit 50 gespeicherten Dashboards, mehr hält eine Instanz
  nicht, wird ein neues mit diesem Grund abgelehnt. Eine Adresse kann eine
  Vorlage nennen (`/dashboards/new?template=risk`) und öffnet deren Dialog,
  ohne etwas zu speichern.
- **Auf einem schmalen Fenster** (unter 600 px, ein Telefon hochkant) ist
  das Menü eine **Tab-Leiste am Fuß**: **Dashboards**, **Wertpapiere**,
  **Nachrichten** und **Mehr**. **Mehr** öffnet ein Blatt mit dem Rest von
  Entdecken (Vermögen, Alle Widgets) und der ganzen Pflege; Esc oder ein
  Tipp daneben schließt es. Auf einem Dashboard ist der Titel der
  **Dashboard-Wechsler**: „Überblick ▾“ listet Ihre Dashboards und **Neues
  Dashboard**. **Auf einem niedrigen Fenster, breiter als hoch** (ein
  Telefon quer, unter 900 px breit) stehen dieselben vier Einträge als
  **Seitenleiste am Rand**, damit die Seite ihre Höhe behält. Ab 900 px ist
  die Seitenleiste das Menü, wie bisher auf ihre Schiene einklappbar.
  Welches Layout erscheint, hängt nur von Breite und Höhe des Fensters ab,
  nie vom Gerät. Jeder Tab und jede Zeile eines Blatts ist mindestens 44 px
  hoch.

{% include screenshot.html name="dashboard" alt="Das Menü auf einem breiten Fenster: Dashboards mit der Vorlage Überblick, Entdecken mit Vermögen, Wertpapiere, Nachrichten und Alle Widgets, Pflege am Fuß, neben dem Dashboard Überblick" width="1440" height="2160" %}

{% include screenshot.html name="widgets" alt="Alle Widgets: die Widgets nach Thema mit ihren Größen-Chips und hinzufügen, die späteren gestrichelt" width="1440" height="1808" %}

{% include screenshot.html name="new-dashboard" alt="Neues Dashboard: Leer beginnen neben den Vorlagen, wie die heutigen Seiten und nach Themen, darüber der Dialog Leeres Dashboard mit dem Namen und Anlegen" %}

| Ein Telefon hochkant: die Tab-Leiste | Mehr geöffnet | Ein Telefon quer: die Seitenleiste |
|---|---|---|
| {% include screenshot.html name="phone-tabbar" alt="Der Überblick bei 393 px mit der Tab-Leiste Dashboards, Wertpapiere, Nachrichten, Mehr am Fuß" width="393" height="852" %} | {% include screenshot.html name="phone-more" alt="Das Blatt Mehr über der Tab-Leiste: Vermögen und Alle Widgets unter Entdecken, die fünf Seiten der Pflege" width="393" height="852" %} | {% include screenshot.html name="phone-rail" alt="Der Überblick bei 844 × 390 mit den vier Einträgen als Leiste am Rand" width="844" height="390" %} |

*Die Screens auf dem synthetischen Demo-Datensatz (`priv/demo`), in der
deutschen Oberfläche.*

- Auf dem Telefon scrollt die Reiterzeile eines Bereichs (Vermögen,
  Transaktionen) seitlich, statt umzubrechen: Der Reiter, auf dem man steht,
  ist beim Öffnen einer Seite sichtbar, ein Verlauf markiert jede Seite, hinter
  der weitere Reiter liegen, und die Zeile kommt immer mit einem ganzen Reiter
  am linken Rand zur Ruhe — auch an ihrem Ende, wo nach dem letzten Reiter ein
  wenig Leerraum folgt.
- **Auf dem Home-Bildschirm eines iPhones** („Zum Home-Bildschirm“ im
  Teilen-Menü von Safari) zeigt die Verknüpfung das Portfolixir-Logo auf
  seinem hellen Hintergrund, beschriftet mit dem Seitentitel. iOS speichert
  das Symbol, wenn die Verknüpfung angelegt wird, und lädt es nie wieder
  nach: Nach einem Upgrade, das das Symbol ändert — und einmal nach dem
  Upgrade, das es gebracht hat, falls die Verknüpfung noch ein „P“ zeigt —
  die Verknüpfung vom Home-Bildschirm entfernen und neu hinzufügen.
- Theme: System-, hell- und dunkel-Modus werden unterstützt (das Menü heißt
  *Erscheinungsbild*).
- Akzent: violette, türkise und korallenfarbene Logo-Akzentwahlen werden
  unterstützt. Der Akzent markiert Bedienelemente — Links, Tabs, Schaltflächen,
  die Auswahl und den Fokusring —, nie eine Zahl: ein Gewinn ist immer
  türkis und ein Verlust immer korallenrot, welcher Akzent auch gesetzt ist.
- Sprache: der erste Aufruf folgt der Browsersprache, wenn sie Englisch oder
  Deutsch ist. Explizite EN/DE-Links überschreiben die Browsersprache und sichern
  diese Wahl.
- Theme, Akzent und Sprache sind Nutzerpräferenzen und beeinflussen gespeicherte
  Finanzwerte nicht.
- Datumsfelder nehmen ISO-Daten (`YYYY-MM-DD`) entgegen und zeigen sie auch so
  an; der lokalisierte Browser-Datumswähler kommt nicht zum Einsatz. Jedes
  Datum, das die Seite nur anzeigt, folgt ihrer Sprache: `TT.MM.JJJJ` auf
  einer deutschen Seite, ISO auf einer englischen; ein Monat allein liest sich
  `10.2026` bzw. `2026-10`. API, MCP und jede Datei, die die App liest oder
  schreibt, bleiben bei ISO.
- Die Achsen der Diagramme folgen ihr ebenso: das erste und das letzte Datum,
  die Werte mit den Trennzeichen der Seite (`12.500` bzw. `12,500`) und ein
  Prozentwert als `+10,4%` bzw. `+10.4%`. Die Achsenbeschriftung behält bei
  jeder Diagrammbreite eine Größe, 9 px; in einem schmalen Diagramm (bis
  etwa 760 px, wie auf dem Telefon) oder wo ein Wert breiter ist als der
  Platz neben dem Diagramm, stehen die Werte im Diagramm auf ihren
  Gitterlinien. Auch die Anzeige beim Überfahren des Diagramms und seine
  Handelsmarker folgen der Sprache der Seite: das Datum, der Kurs mit seiner
  Währung und ein Handel als „Kauf 12 zu 41,12 USD“ (#1163).
- Zahlenfelder (Stückzahl, Preis, Gebühren und Steuern, Abrechnungsbetrag und
  Kurs, die Grenze einer Regel, die Zahlen unter Steuern, ein Kontosaldo)
  zeigen und lesen Zahlen in der Sprache der Seite: auf einer deutschen Seite
  mit Dezimalkomma (`1664,40`), auf einer englischen mit Punkt. Sie zeigen nie
  einen Tausenderpunkt und stehen rechtsbündig in Tabellenziffern. Das
  Trennzeichen der anderen Sprache wird ebenfalls gelesen (`45.60` auf einer
  deutschen, `45,60` auf einer englischen Seite) — außer wenn die Zahl eine
  Tausendergruppe sein könnte (`1.664` auf einer deutschen, `1,664` auf einer
  englischen Seite): Eine solche Zahl ist mehrdeutig und wird am Feld mit der
  Bitte abgelehnt, sie ohne Tausendertrennzeichen einzugeben, ebenso eine Zahl
  mit zwei Trennzeichen (`1.664,40`) oder eine mit Leerzeichen oder Apostroph
  gruppierte (`1 664,40`, `1'664.40`, wie Bankseiten und PDFs Zahlen drucken).
  Eine abgelehnte Zahl speichert nichts, und das Getippte bleibt, wie es
  getippt wurde.
- Während Werte berechnet werden, zeigt der betroffene Platz einen
  Platzhalter plus den Hinweis „wird berechnet" statt eines Ladetexts. Eine
  berechnete Kopfzahl erscheint sofort als die Zahl, die sie ist; sie zählt
  nur kurz von einer Zahl zur nächsten, wenn ein schon gezeigter Wert an
  seiner Stelle neu bewertet wird (in Vermögen nach „Wechselkurse
  synchronisieren“). Bei reduzierter Bewegung als Systemeinstellung entfällt
  alle dekorative Bewegung und Endwerte erscheinen sofort.
- Aufwändige Kennzahlen werden von der Buchung neu berechnet, die sie
  ungültig gemacht hat, nicht von der nächsten Seite, die Sie öffnen: nach
  einer Buchung, einem Import oder einer Kursaktualisierung werden sie im
  Hintergrund aufgefrischt, sodass der obige Hinweis normalerweise einmal
  erscheint statt nach jeder Änderung. Ein Schwung von Schreibvorgängen — der
  Import eines ganzen Exports — kostet eine Auffrischung, nicht eine pro
  Zeile. Bis sie eintrifft, wird der vorherige Wert gezeigt, beschriftet mit
  dem Zeitpunkt seiner Berechnung.
- Vorzeichenbehaftete Kennzahlen (TTWROR, IRR/MWR, Nettoflüsse, das
  Veränderungssignal der Übersicht) tragen ein explizites Vorzeichen und
  Gewinn-/Verlustfarbe auf jeder Ebene — türkis für einen Gewinn,
  korallenrot für einen Verlust, unabhängig vom Akzent; vorzeichenlose
  Beträge stehen in der Textfarbe.
- **Erklärungen treten zurück** (#1351; auf dem Tab Bestände unter
  Vermögen, in der Übersicht und im Cashflow, die übrigen Seiten folgen).
  Unter einer Zahl behält die Seite ihre **Basis**: die Ansicht, den
  Zeitraum, die Währung, den Stand, brutto oder netto, die Menge der Zeilen
  und eine Schwelle. Wie eine Zahl berechnet wird, steht hinter dem **ⓘ neben
  der Abschnittsüberschrift**: die
  Formel des Beitrags, die p.-a.-Regel der abgeschlossenen Trades, die
  Regel, nach der ein Termin als Zeitraum fällig wird. Jedes ⓘ öffnet sich
  dort, wo es lesbar ist — unter seinem Zeichen, wenn darüber kein Platz
  ist, und nie über den Rand des Bildschirms hinaus, auch auf dem Handy —,
  und **Escape** schließt es und kehrt zu ihm zurück (#1336, #1342). Das ⓘ
  der Ansichtsauswahl ist ebenfalls ein solches Feld (#1350). **Es ist
  immer nur ein ⓘ offen:** Wer ein anderes öffnet, schließt es, und ein
  Klick oder Tippen irgendwo außerhalb seines Felds schließt es ebenfalls,
  ohne dass der Klick dabei seine Wirkung verliert (Sprint 23).
- **Datenhinweise sind auf zwei Zeilen gekürzt** (auf dem Handy drei), mit
  **mehr**, wo der Text gekürzt ist, und **weniger**, um ihn wieder zu
  kürzen. Die Abhilfe eines Hinweises — eine Schaltfläche zum
  Synchronisieren oder Nachladen, ein Link, eine Liste von Zeilen — bleibt
  unter der Kürzung sichtbar. Ein **Problem** steht immer zuerst. Ein
  Hinweis, der sagt, was eine Summe **auslässt**, behält jede Anzahl in
  seiner ersten Zeile — bei zwei oder mehr Gruppen nennt ein Vorspann
  zuerst alle Anzahlen — und wird nie eingeklappt. Zwei oder mehr der übrigen
  Hinweise eines Blocks klappen zu einer Zeile mit ihren Anzahlen zusammen,
  etwa „1 Achtung · 1 Hinweis — Details anzeigen“; geöffnet steht dort
  „Details ausblenden“.
- Die Wertpapierauswahl des Imports sagt einem Screenreader, wie viele
  Wertpapiere eine Suche gefunden hat oder dass keines passt (#1342).

#### Privatsphäre-Modus

Das Auge in der Kopfleiste, neben dem Darstellungsmenü, verbirgt alle
Beträge („Beträge verbergen“). Solange es gedrückt ist, erscheint jede Zahl
in einer Währung und jede Stückzahl — Werte, Bargeld, Kosten, Gewinne in
einer Währung, Nettoflüsse, Kurse und Einstandskurse, Stückzahlen — als ein
weicher Balken fester Breite in der Farbe der Zahl. Es bleiben: Prozente
(Renditen, Anteile, Allokation, Abweichung), Daten, Tageszahlen, Anzahlen von
Positionen und Verhältnisse wie der Vermögensmultiplikator.

- **Die Zahl erreicht die Seite nie.** Der Server ersetzt sie, bevor die
  Seite gesendet wird; sie steht weder im Seitenquelltext noch in einer
  kopierten Auswahl noch in der Ausgabe eines Screenreaders (der „verborgen“
  liest), und jeder Balken ist gleich breit, wie lang die Zahl auch ist.
- **Charts:** Eine Achse in einer Währung wechselt auf Prozent vom
  Fensterbeginn; beginnt das Fenster bei null oder darunter (ein Kauf vor
  dem Geld, das ihn bezahlt), vom ersten Tag über null, und liegt kein Tag
  darüber, trägt die Achse keine Beschriftung, wie die Zeile unter der
  Wertreihe unter Vermögen dann sagt. Die Wertreihe unter Vermögen heißt „Wert (%)“, und eine
  Zeile darunter sagt, dass Ein- und Auszahlungen darin zählen, sie also
  keine Rendite ist (die Rendite zeigt TTWROR). Ihr gestapelter Chart behält
  seine Form, seine Achse in Prozent der Summe der Bänder am ersten Tag des
  Zeitraums. Der Chart eines Wertpapiers
  bleibt in seiner Ansicht „Prozent“, gedrückt und gesperrt; der Tooltip
  eines Trades behält seine Art und verbirgt Stückzahl und Kurs. Die Balken
  unter Cashflow behalten ihre Höhe und verlieren ihre Beträge; ihre
  Tooltips behalten Jahr und Reihe.
- **Je Browser.** Die Wahl liegt in einem Cookie dieses Browsers und übersteht
  ein Neuladen; ein anderer Browser oder ein anderes Gerät hat seine eigene.
  Auf dem Server wird nichts davon gespeichert, und ein Link einer anderen
  Website kann auf der Seite, die er öffnet, Zahlen verbergen, aber nie
  zeigen.
- **Das Audit-Journal** verbirgt die gespeicherten Zahlen ebenso: In einer
  Änderungszeile und unter „Gespeicherte Werte“ sind ein Kurs, eine
  Stückzahl, Gebühren, Steuern, ein Betrag und eine gespeicherte Steuerzahl
  Balken, auch in einer gespeicherten Liste (die Schlusskurse einer
  Kurseingabe). IDs, Daten, Arten und Texte des Eintrags bleiben, ebenso
  seine gespeicherten Verhältnisse (eine Wahrscheinlichkeit, ein
  Zielgewicht, ein Wechselkurs, ein Steuersatz), wie gespeichert. Die Seite
  bietet keinen Download an; das Journal über die API ist nicht betroffen.
- **Die Importvorschau** verbirgt die Zahlen der Datei in ihren
  Parser-Warnungen („Zeile 5: Gesamtpreis [Balken] passt nicht zu Betrag
  [Balken] …“) und in einer Zeile „bereits gebucht“. Die Kopieren-Schaltfläche
  kopiert die Warnungen mit jeder verborgenen Zahl als „••••“: Die
  Zwischenablage hält nur Text, und die eingefügte Warnung nennt weiter die
  Zeile und die Spalte, die zu korrigieren sind.
- **Der Abschnitt „Crashes“** unter Risiko bleibt, wie er ist: Er hält nur
  Prozente, Daten und Tageszahlen.
- **Die Halving-Zyklen** im Chart eines Wertpapiers behalten ihre Form: Die
  Beschriftung eines Tops oder Tiefs nennt seinen Monat und keinen
  Schlusskurs, die eines Bandes seine Art, Daten, Übereinstimmung und
  Stand, und die Kurse der Bänder in **Bänder und ihre Teile** und im Widget
  **Bitcoin-Zyklus** sind Balken; Tage, Veränderungen, Faktoren und
  n bleiben, und **Ausgerichtet** behält seine Indexachse.
- **Formulare behalten ihre Werte.** Ein Formular, das eine gespeicherte Zahl
  bearbeitet (die Buchungsleiste, eine Abrechnung, ein manueller Kurs),
  öffnet mit dem echten Wert, weil eine blind getippte Korrektur einen
  falschen Betrag buchen könnte.
- **Kein Schloss.** Wer an der Tastatur sitzt, schaltet ihn ab; er hält Zahlen
  von einem Bildschirm fern, den andere sehen. Die JSON-API und der
  MCP-Begleiter sind nicht betroffen: Ein Darstellungsmodus ist keine
  Fähigkeit der Daten.
