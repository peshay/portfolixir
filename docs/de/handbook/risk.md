---
layout: docs
title: Risiko
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Risiko."
lang: de
lang_en: /handbook/risk.html
lang_de: /de/handbook/risk.html
kind: lookup
order: 16
---

## Was du hier siehst

Der Reiter **Risiko** unter Vermögen beantwortet eine Frage: Wie
konzentriert ist das Portfolio, und wie stark schwankt es? Er misst die
aktive Ansicht, die im Kopf steht, und berichtet, ohne zu empfehlen.

Ganz oben steht **Eigene Regeln**: die Ober- und Untergrenzen und Bänder,
die du selbst setzt, mit ihren Befunden, verletzte und nicht bestimmbare
zuerst. Darunter folgen die **Kennzahlen des Portfolios** über ein Jahr
(Volatilität, maximaler Rückgang, risikoadjustierte Rendite, höchste
Korrelation), dann **Crashes**: die Rückgänge des Marktes nebeneinander mit
deinen Wertpapieren darin, und für einen davon die Wertpapiere, die am
tiefsten fielen, stiegen oder sich am besten erholten, neben einem
Crash-Benchmark deiner Wahl. Danach kommen **Größte Einzelpositionen** mit
ihren Schwellen, **Klumpenrisiko (HHI)** mit seinem Band,
**Anlageklassen-Obergrenzen**, sofern gesetzt, und hinter einer
Aufklappfläche die **Korrelationen** der größten Positionen.

{% include screenshot.html name="lookup-risk" alt="Der Reiter Risiko mit den eigenen Regeln und ihren Befunden über den Kennzahlen des Portfolios und dem Abschnitt Crashes." caption="Verletzte und nicht bestimmbare Regeln stehen zuerst; der Name einer Regel öffnet ihren Dialog." %}

## Was du tun kannst

- [Eine eigene Ober- oder Untergrenze oder ein Band anlegen](/de/guides/own-rules.html#eine-regel-anlegen)
- [Sehen, welche Regeln verletzt oder nicht bestimmbar sind](/de/guides/own-rules.html#die-befunde-lesen)
- [Eine Regel ändern, umbenennen oder beenden](/de/guides/own-rules.html#eine-regel-ändern-eine-neue-version-ab-einem-datum)
- [Ablesen, wie stark das Portfolio schwankt und wie konzentriert es ist](#risiko-konzentration-und-schwankung)
- [Die Rückgänge des Marktes vergleichen: welche Wertpapiere weniger fielen und welche früher zurück waren](#crashes)
- [Einen Marktcrash oder Dip wählen und sehen, welche Wertpapiere fielen, stiegen oder sich am besten erholten](#crashes)
- [Den Crash-Benchmark wählen, ein Fenster benennen oder eines von Hand anlegen](#crashes)
- [Ein Crash-Fenster in den Beständen öffnen](#crashes)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Risiko (Konzentration und Schwankung)

Der Reiter **Risiko** im Bereich Vermögen zeigt zwei Dinge, die eine Frage
beantworten — wie konzentriert ist das Portfolio, und wie stark schwankt es —
über der **steuerbaren Basis** der aktiven Ansicht (die Ansicht steht im Kopf).

- **Eigene Regeln** ganz oben: die Obergrenzen, Untergrenzen und Bänder des
  Betreibers (ADR-0049) mit ihren Befunden, verletzte und nicht bestimmbare
  zuerst. Der **Name einer Regel ist ein Link** und öffnet ihren Dialog, den
  einen Ort, an dem die Regel geändert (eine neue Version ab einem Datum; die
  bisherige bleibt lesbar), **umbenannt** oder beendet wird. Umbenennen ändert
  nur die Bezeichnung: Es entsteht keine Version, der neue Name gilt für die
  Regel mit allen Versionen, und das Audit-Journal behält den bisherigen
  Namen. Eine beendete Regel wird genauso aus der Liste der beendeten Regeln
  umbenannt. Eine Regel auf ein inzwischen stillgelegtes Wertpapier nennt es
  weiter in ihren Worten (Issue #944); trägt ein aktives Wertpapier
  denselben Namen, unterscheiden die Worte jeder Regel beide an ihrer ISIN.
  Eine neue Regel kann kein stillgelegtes Wertpapier wählen. „Risiko“ zeigt die Regeln der aktiven
  Ansicht; eine Regel, die in
  einer anderen Ansicht gilt, steht in jener Ansicht. Wird das Löschen einer
  Ansicht, einer Kategorie, einer Klassifizierung oder eines Wertpapiers
  abgelehnt, weil Regeln es lesen, nennt die Ablehnung die Regeln mit Stand und
  Ansicht, und jeder Name führt auf „Risiko“ in der Ansicht, in der die Regel
  gilt; bei einer Ansicht, einer Kategorie oder einer Klassifizierung zeigt der
  Lösch-Dialog diese Ablehnung schon beim Öffnen, bevor gelöscht wird. Eine Regel, deren gültige Linie der Agent mit seinem API-Token gezogen
  hat, endet in ihrer Wortzeile mit **„Agent“** — geplante und beendete Regeln
  ebenso —, und die Versionsliste im Dialog nennt bei jeder Version den Autor,
  „Operator“ oder „Agent“ (E25). Eine Regel, die zuletzt der Agent benannt
  hat, trägt „Agent“ auch hinter ihrem Namen (H14). Eigene Regeln tragen kein
  Wort. Die Regeln
  des Agenten gelten wie die eigenen; das Wort sagt nur, wer die Linie gezogen
  hat. Wie man eine Regel Schritt für Schritt anlegt, liest, ändert und
  beendet, steht im [Leitfaden Eigene Regeln](/de/guides/own-rules.html).
- **Kennzahlen des Portfolios**, ein Jahr: die annualisierte **Volatilität**,
  der **maximale Rückgang** mit Beginn, Tiefpunkt und Erholung, die
  **risikoadjustierte Rendite** (bei einem risikofreien Satz von 0 ist sie
  Rendite je Risikoeinheit) und die höchste **Korrelation** unter den größten
  Positionen. Gemessen wird über die um Zahlungen bereinigten Tagesrenditen der
  TTWROR-Kette: eine Einzahlung oder Entnahme zählt nie als Schwankung, wer
  spart, liest bei gleichen Kursen dasselbe Risiko wie wer nur hält. Eine Zahl
  ohne ausreichende Historie sagt **„nicht berechenbar“** mit der Zahl der
  vorhandenen und der nötigen Beobachtungen, statt eine Zahl zu zeigen.
- **Crashes**, nach den Kennzahlen des Portfolios: die Dips und Crashes, die
  ein Benchmark Ihrer Wahl durchlaufen hat, in einer Tabelle verglichen, und
  je Fenster die Wertpapiere, die am tiefsten fielen, stiegen und sich am
  besten erholten; beschrieben unter [Crashes](#crashes) unten.
- **Größte Einzelpositionen** mit Gewicht und der Schwelle, über oder unter der
  sie liegen — über 10 % für eine Einzelaktie (7 % ist die erste Linie), über
  25 % für einen ETF. Die Schwelle wird genannt, nicht bewertet.
- **Klumpenrisiko (HHI)** auf der Skala 0–10.000 mit Band (niedrig unter
  1.500, konzentriert ab 2.500).
- **Anlageklassen-Obergrenzen**, sofern über die API gesetzt.
- **Korrelationen** der größten Positionen hinter einer Aufklappfläche, zuerst
  in die Basiswährung umgerechnet und nur über Tage mit Kurs für beide. Die
  Grundlagenzeile und die Zeile über den Paaren nennen, über wie viele der
  größten Positionen sie laufen: die Matrix erfasst höchstens die 20 größten,
  wie lang die Liste auch ist.

Die Seite berichtet, sie empfiehlt nicht. Dieselben Zahlen liefert
`GET /api/v1/portfolios/:portfolio_id/risk` und das MCP-Werkzeug
`portfolixir.portfolios.risk`, mit allen drei Fenstern.

#### Crashes

Der Abschnitt **Crashes** beantwortet, wie Ihre Wertpapiere durch die
Rückgänge des Marktes kamen: erst über alle zugleich, dann für einen davon,
welche Wertpapiere am tiefsten fielen, welche stiegen und welche sich danach
am besten erholten, jedes neben der eigenen Linie des Marktes (FR-54,
[ADR-0058](/decisions/0058-crash-windows-detected-by-rule-ranked-by-price.html)).
Er vergleicht Kurse und gibt keinen Rat: Keine Liste und keine Zählung sagt,
was im nächsten Rückgang zu kaufen ist.

**Wie ein Fenster gefunden wird.** Ein Fenster wird aus den Schlusskursen
eines Wertpapiers gelesen, das Sie wählen, dem **Crash-Benchmark** (etwa
einem Index-ETF). Es öffnet, sobald der Crash-Benchmark 5 % oder mehr unter
seinem bisherigen Hoch schließt: ein **Dip**, und bei 10 % oder mehr ein
**Crash** (Sprint 44; vorher waren nur Crashes zu sehen). Ein Dip, der weiter fällt,
wird zum Crash und bleibt dasselbe Fenster, mit dem Namen, den Sie ihm
gegeben haben. Ein Fenster beginnt am letzten Tag am Hoch, und sein Tief ist
der niedrigste Kurs, bevor der Benchmark wieder auf diesem Hoch steht, unter
gleichen Tiefs das früheste. Es hat sich mit dem ersten Kurs auf oder über
dem Hoch erholt, und das nächste Fenster kann erst danach beginnen, sodass
ein Fall in mehreren Schüben ohne Erholung dazwischen ein Fenster ist, und
ein Dip innerhalb eines Crashs, der noch nicht erholt ist, kein eigenes. Die Regel liest den
Benchmark in seiner eigenen Währung und splitbereinigt, ein Split ist also
kein Fall, und sie überspringt einen Tag ohne Kurs. Vom Fenster wird nichts
gespeichert: Es wird bei jedem Lesen der Seite oder eines Agenten neu
gefunden, sodass beide immer dieselben Fenster sehen, und ein korrigierter
Kurs kann ein Fenster verschieben oder verschwinden lassen. Ein Fenster, das
sich noch nicht erholt hat, ist **vorläufig**: Sein Tief ist der niedrigste
Kurs bisher und wandert mit jeder Liste, solange der Benchmark weiter fällt.

**Dips im Vergleich** (Sprint 44) steht oben im Abschnitt: eine Spalte je
Rückgang des Crash-Benchmarks, der neueste zuerst, bis zu zwanzig, und eine
Zeile je Wertpapier, die des Benchmarks zuoberst. Es ist die Tabelle des
gleichnamigen [Widgets](/de/guides/widgets.html#dips-im-vergleich) in dessen
voller Größe.

- **Gefallen** zeigt die Kursrendite jedes Wertpapiers in EUR vom Hoch des
  Rückgangs bis zu dessen Tief. **Erholt** zeigt den Anstieg vom eigenen Tief
  über drei Monate und darunter die Tage von diesem Tief, bis der alte Kurs
  wieder erreicht war, oder **noch nicht**. Ein Minus dort ist kein Fehler: Am
  Ende der drei Monate, oder heute, steht das Wertpapier unter diesem Tief,
  auch wenn sein alter Kurs zwischendurch zurück war. **0 Tage** hat eines,
  das nie unter seinen alten Kurs fiel.
- **Ab 5 %** nimmt Dips und Crashes, **Ab 10 %** nur Crashes; **Im Depot**
  und **Katalog** wählen die Wertpapiere.
- **Die letzte Spalte zählt.** „Weniger gefallen“ sagt, in wie vielen
  Rückgängen das Wertpapier weniger fiel als der Benchmark, „Früher zurück“,
  in wie vielen es vor dem Benchmark wieder auf seinem alten Kurs stand,
  beides mit der Zahl der gezählten Rückgänge: „4 von 5“. Ein laufender
  Rückgang zählt nicht mit, weil er noch tiefer gehen kann; ein Rückgang, in
  dem einem von beiden der Kurs fehlt, steht in keiner der beiden Zahlen;
  ein gleicher Wert ist nicht besser.
- **Eine Zelle ohne Zahl sagt, warum**: **zu jung**, wo das Wertpapier zu
  Beginn des Rückgangs noch keinen Kurs hatte, **läuft**, wo der letzte Tag
  des Rückgangs noch keinen Kurs hat, **kein Kurs** oder **kein EUR-Kurs**.
  Die Tönung einer Zelle folgt ihrer Zahl, die immer darin steht.
- **Ein Spaltenkopf sortiert**: ein Rückgang nach seiner Rendite, die höchste
  zuerst, in „Erholt“ nach dem Anstieg und, noch einmal gedrückt, nach den
  Tagen bis zurück; die letzte Spalte nach ihrer Zählung, die erste nach
  Namen. Der Benchmark bleibt oben.

Die Tabelle zeigt zehn Wertpapiere; **Alle … Wertpapiere zeigen** öffnet den
Rest. Wo sie breiter ist als die Seite, läuft sie seitlich unter den Namen.
Ihre Wahl gehört der Seite und beginnt beim nächsten Laden neu. Eine Zählung
vergangener Rückgänge sagt nichts über den nächsten, und sie liest sich
besser, als die Vergangenheit war: Ein Wertpapier, das scheiterte und
entfernt wurde, steht in keiner Zeile.

**Einen Rückgang wählen.** Unter der Tabelle wählt eine Leiste mit
Bedienelementen, was der Rest des Abschnitts zeigt:

- **Fenster**, jeder Crash und jedes manuelle Fenster, das neueste zuerst, je
  mit seinem Namen, seinen Daten (oder „läuft“) und „manuell“, wo eine Person
  es gezogen hat, und darunter die Dips in einer eigenen Gruppe;
- **Liste**: **Verlierer**, **Gewinner** oder **Erholer**;
- **Wertpapiere**: **Im Depot**, die Wertpapiere, die die aktive Ansicht
  heute hält (ohne gewählte Ansicht, Alles: die Wertpapiere, die heute in
  irgendeinem Depot liegen), oder **Ganzer Katalog**, jedes Wertpapier im
  Katalog. Wertpapiere, die als Benchmark markiert sind, stehen in keiner
  Liste, und der Crash-Benchmark selbst auch nicht.

Diese Listen öffnen mit dem neuesten Fenster, das kein Dip ist, den
Verlierern und **Im Depot**. Diese Wahl steht in der Adresse, sodass ein Link
dieselbe Liste wieder öffnet.

**Die Fensterzeile** nennt das Fenster (oder „Ohne Namen“), ob es
**erkannt** oder **manuell** ist, und **Dip**, wo es einer ist, sein Hoch
und sein Tief, den Fall des
Crash-Benchmarks in seiner eigenen Währung und den Tag seiner Erholung. **Im
Depot ansehen** öffnet die Bestände unter Vermögen mit dem Fenster als
eigenem Zeitraum, vom Hoch bis zum Tief (bis heute, solange es läuft), in
der Ansicht, die die Adresse der Seite nennt. Ein
Fenster, das vor der ersten Buchung dieser Ansicht endet, zeigt keinen Link,
sondern eine Zeile: „Die Ansicht beginnt am …: in diesem Fenster gab es kein
Depot“, weil die Bestände einen anderen Zeitraum öffnen würden, als der Link
nennt; eine Ansicht ohne jede Buchung sagt es.

**Die Liste** zeigt acht Wertpapiere, jedes als Balken seiner Zahl in EUR
gegen eine gestrichelte Linie, den Crash-Benchmark auf dieselbe Weise
gemessen, mit der Zahl in Prozent und ihrem Abstand zum Benchmark in
Prozentpunkten:

- **Verlierer** und **Gewinner**: die Kursrendite jedes Wertpapiers in EUR
  vom Hoch des Fensters bis zu seinem Tief, niedrigste oder höchste zuerst.
  Wenn wenige Wertpapiere stiegen, behalten die Gewinner ihr Minuszeichen.
- **Erholer**: der Anstieg jedes Wertpapiers von seinem eigenen Tief (seinem
  niedrigsten Kurs zwischen Hoch und Tief des Fensters) bis drei
  Kalendermonate nach dem Tief des Fensters, höchster zuerst. **Tage bis
  Vorkrisenkurs** zählt die Kalendertage von seinem eigenen Tief, bis es
  erstmals wieder auf oder über seinem Kurs am Tag des Hochs schloss, oder
  zeigt **noch nicht**. Solange die drei Monate nicht vorbei sind, ist die
  Liste bis zum letzten Kurs gemessen, als vorläufig markiert, mit dem Tag,
  an dem sie vollständig ist.

Im ganzen Katalog trägt ein Wertpapier, das heute ein Depot hält, **im
Depot**. Der Kurs eines Tages ist der letzte Schlusskurs an oder vor ihm,
höchstens 7 Tage alt, zum Wechselkurs dieses Tages in EUR umgerechnet. Ein
Wertpapier ohne Kurs am Start oder Ende des Fensters oder ohne Wechselkurs
hat keine Antwort: Es wird nie als Null gezeigt, die Zeile unter der Liste
zählt es je Grund, und „anzeigen“ listet es. Gleiche Zahlen werden nach
Namen, dann ISIN geordnet. Die Grundlagenzeile unter der Liste sagt, was
gemessen wurde, nennt die gestrichelte Linie „Crash-Benchmark“ (sein Name
steht über der Spalte der Abstände) und endet mit den Wertpapieren, die sie
liest: „nur Wertpapiere im Katalog“ bei *Ganzer Katalog*, „nur heute
gehaltene Wertpapiere“ bei *Im Depot* oder „nur heute gehaltene Wertpapiere
der Ansicht“ bei *Im Depot* in einer Ansicht. Ein Wertpapier, das scheiterte
und entfernt wurde, steht in keiner Liste, bei *Im Depot* auch keines, das
vor heute verkauft wurde, sodass die Listen, und die Erholer am meisten,
besser aussehen, als der Markt war.

**Crash-Fenster**, die Aufklappfläche unter der Liste, hält alles, was die
Fenster ändert:

- **Die Regel und der Crash-Benchmark**, daneben **Ändern**. Ohne einen sagt
  ein Hinweis oben im Abschnitt „Kein Crash-Benchmark gewählt: die Regel
  erkennt keine Fenster, manuelle gelten weiter“, mit **Crash-Benchmark
  wählen**. Die Wahl ist eine Auswahl mit den Gruppen **Benchmarks** und
  **Im Bestand**, wie die Benchmark-Auswahl im Performance-Abschnitt, und
  wird dort gespeichert, im Abschnitt; eine Einstellungsseite gibt es nicht.
  Sie gilt für diese Seite und jeden Agenten gleich, und die Änderung steht
  im Audit-Journal. Die vergebenen Namen bleiben beim früheren
  Crash-Benchmark und kehren zurück, wenn er wieder gewählt wird.
- **Jedes Fenster** mit Namen, Hoch, Tief, Rückgang, Erholung, der längsten
  Lücke zwischen zwei Kursen in Tagen und seiner Art. Ein erkanntes Fenster
  wird mit **Benennen** benannt, mit **Umbenennen** umbenannt, und sein Name
  mit **Name löschen** entfernt; ein Name verschiebt nie seine Daten, die
  bleiben die der Regel. Das Formular öffnet sich über der Liste, mit dem
  Cursor im Feld, und sagt, für welches Fenster es ist, etwa „Name für den
  Rückgang ab 07.03.2026“; nach **Speichern** oder **Abbrechen** geht es am
  Knopf des Fensters weiter.
- **Fenster anlegen** zieht ein **manuelles** Fenster: ein Name (höchstens
  80 Zeichen), ein Hoch und ein Tief, das Tief nach dem Hoch, keines in der
  Zukunft. Es darf ein erkanntes oder ein anderes manuelles Fenster
  überlappen, etwa die ersten Wochen eines Krieges in einem längeren
  Bärenmarkt, den die Regel als ein Fenster liest. Seine Daten hat eine
  Person gewählt, die gewusst haben kann, was danach kam, deshalb steht
  „manuell“ überall, wo es gezeigt wird. Es wird mit **Bearbeiten** geändert
  und mit **Löschen** entfernt. Ohne Crash-Benchmark tragen seine Listen
  keine gestrichelte Linie und keinen Abstand; die Reihenfolge ist dieselbe.
- **Namen ohne Fenster**: Ändern sich die Kurse (ein erneuter Abgleich, ein
  manueller Kurs, ein später gebuchter Split), kann ein erkanntes Fenster an
  einem anderen Tag beginnen oder verschwinden. Sein Name wird dann nie
  geraten einem anderen Fenster zugeordnet: Er steht hier mit dem Benchmark,
  für den er vergeben wurde. Ein Name, der vergeben wurde, als ein anderer
  Crash-Benchmark gewählt war, steht ebenfalls hier, in einer eigenen
  Tabelle unter dem Satz, dass er ausgeblendet ist und zurückkehrt, sobald
  sein Benchmark wieder Crash-Benchmark ist. **Als manuelles Fenster
  anlegen …** behält seinen Start und fragt nach dem Tief, das nie
  gespeichert wurde; **Löschen** entfernt den Namen.

Auf dem Telefon sind die Fenster Zeilen: der Name über Hoch und Tief, Art
und Aktionen darunter, Rückgang und Erholung rechts.

**Ohne Portfolio** hat die Seite Risiko keine Bestände zu messen, aber der
Abschnitt Crashes steht unter ihrer Leerzeile trotzdem, über den ganzen
Katalog: die Fenster, ihre Listen und die Wahl des Crash-Benchmarks, ohne
die Wahl „Wertpapiere“ und ohne „Im Depot ansehen“.

Der **Privatsphäre-Modus** ändert in diesem Abschnitt nichts: Er hält nur
Prozente, Daten und Tageszahlen.

Dieselben Fenster, dieselbe Tabelle und dieselben Listen liefern
`GET /api/v1/crashes` (mit `min_depth=dip` auch die Dips),
`GET /api/v1/crashes/comparison` und `GET /api/v1/crashes/:key/rankings` und
die MCP-Werkzeuge `portfolixir.crashes.list`,
`portfolixir.crashes.comparison` und `portfolixir.crashes.rankings`; Namen,
manuelle Fenster und der Crash-Benchmark werden ebenso über die API und den
Begleitdienst geschrieben, unter dem Namen des Tokens, wie beschrieben in
[API und MCP](/de/integration/api-and-mcp.html#crash-fenster-adr-0058).
