---
layout: docs
title: Nachrichten
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Nachrichten."
lang: de
lang_en: /handbook/news.html
lang_de: /de/handbook/news.html
kind: lookup
order: 18
---

## Was du hier siehst

**Nachrichten**, in der Hauptnavigation nach Wertpapiere, zeigt, was die
News-Feeds gebracht haben, die du oder dein Agent registriert habt — als
kurze Einträge, nie als Artikel. Der Reiter **Meldungen** listet unter
**Zuzuordnen** die Such-Einträge, die noch einem Wertpapier zuzuordnen
sind, und unter **Neu je Wertpapier**, was in den letzten 24 Stunden kam.
**Feeds** zeigt Zustand und Ertrag jedes Feeds, **Quellen** jede bewertete
Domain mit ihrer Stufe; eine Zeile oben auf jedem Reiter fasst den Zustand
der Feeds zusammen. Feeds und Quellen bearbeitet die Seite nicht: Die
registriert dein Agent, oder du über die API.

Jedes Wertpapier hat außerdem einen Reiter **Nachrichten**, nach Research,
mit seinen Meldungen, die neueste zuerst. Eine Meldung, die du dort
übernimmst, wird ein Eintrag im Research-Log und erscheint als Pin im
Diagramm des Wertpapiers.

{% include screenshot.html name="lookup-news" alt="Die Seite Nachrichten im Reiter Meldungen, mit den zuzuordnenden Einträgen über den neuen Meldungen je Wertpapier." caption="Die Zeile oben fasst auf jedem Reiter den Zustand der Feeds zusammen." %}

## Was du tun kannst

- [Einen nicht zugeordneten oder mehrdeutigen Eintrag seinem Wertpapier zuordnen](#die-seite-nachrichten)
- [Sehen, was es je Wertpapier in den letzten 24 Stunden Neues gibt](#die-seite-nachrichten)
- [Zustand und Ertrag jedes Feeds und die Stufe jeder Quelle prüfen](#die-seite-nachrichten)
- [Eine Meldung ins Research-Log eines Wertpapiers übernehmen](#der-reiter-nachrichten-des-wertpapiers)
- [Die Notizen im Diagramm aus- und einblenden](#notizen-im-diagramm)
- [Einen eigenen Labeller betreiben, der die Meldungen einordnet](#einen-labeller-betreiben)
- [Den Agenten verbinden, der Feeds und Quellen registriert](/de/integration/connect-an-agent.html)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Nachrichten

Portfolixir ruft News-Feeds ab, die Sie oder Ihr Agent registrieren, und
behält, was sie bringen, als kurze Einträge, nie als Artikel (ADR-0056). Der
Agent liest alles über seine Werkzeuge; Sie lesen dasselbe auf der Seite
**Nachrichten** und im Reiter **Nachrichten** jedes Wertpapiers, und was Sie
behalten wollen, wird ein Eintrag im Research-Log, der im Diagramm des
Wertpapiers erscheint.

- **Feeds und Quellen registriert der Agent** (oder Sie über die API): den
  Newsroom eines Emittenten oder einen Meldungs-Feed, an ein Wertpapier
  gebunden, einen Themen-Feed, an eine Kategorie gebunden, oder einen
  News-Such-Feed, an nichts gebunden, und eine Stufe für die Domain einer
  Quelle. Sie werden über die API und den Begleitdienst angelegt, geändert
  und entfernt; die Seite zeigt sie und bearbeitet keins von beiden. Die
  News-Identität eines Wertpapiers — die Namen und Kürzel, die für es
  stehen — wird am Wertpapier gesetzt, und ein Wertpapier, das Sie nicht
  halten, lässt sich beobachten.
- **Abgerufen** im Intervall jedes Feeds, jeder Feed für sich: Ein Feed, der
  scheitert, hält keinen anderen auf, und die URL eines Feeds wird vor jedem
  Abruf geprüft, damit sie nie eine private Adresse erreicht.
- **Zugeordnet**: Ein Eintrag eines Emittenten oder einer Aufsicht gehört
  durch seinen Feed zu seinem Wertpapier; ein Eintrag aus einer News-Suche
  landet bei dem einen Wertpapier, das er nennt, und einer, der keins oder
  mehrere nennt, wartet als nicht zugeordnet oder mehrdeutig, bis Sie oder
  der Agent ihn zuordnen. Nichts wird geraten.
- **Entdoppelt** zu Meldungen: dieselbe Meldung von mehreren Seiten, in einer
  Sprache, ist eine. Ihr Repräsentant wird nach der Stufe der Quelle
  gewählt und ist innerhalb einer Stufe der Eintrag, den der Server zuerst
  gesehen hat: nie nach einem Veröffentlichungsdatum, das ein Eintrag angibt.
- **Von außen eingeordnet, wenn Sie wollen:** Ein Modell, das Sie außerhalb
  der App betreiben, kann einer Meldung eine Ereignisart, eine Materialität
  von 0 bis 3 und eine Tonalität geben (siehe „Einen Labeller betreiben“
  unten). Eine Einordnung ist der Vorschlag einer Maschine: Sie sortiert
  die Meldungen und lässt Such- und Themenmeldungen unter der Schwelle des
  Agenten weg, und sie verbirgt nie, was ein Emittent oder eine Aufsicht
  gesagt hat. Ohne Labeller funktioniert alles; nur die Zahl der Meldungen
  ohne Einordnung wächst.
- **Zustand**: je Feed der letzte erfolgreiche Abruf, seine Fehler, sein
  Ertrag (die ins Research-Log übernommenen Meldungen über seine Einträge
  von 30 Tagen) und `stale`, sobald er 24 Stunden keinen Erfolg hatte,
  sodass ein toter Feed anders aussieht als ein ruhiges Wertpapier.

Einträge werden 90 Tage behalten, Auszüge höchstens 600 Zeichen; eine ins
Research-Log übernommene Meldung behält ihre Einträge. Die Werkzeuge des
Agenten — der Digest dessen, was je Wertpapier neu ist, die Meldungen eines
Wertpapiers, eine Meldung mit ihrem Link, der Zustand, das Verzeichnis der
Feeds und Quellen, die Zuordnung — sind beschrieben in
[API und MCP](/de/integration/api-and-mcp.html#news-lesezugriffe-adr-0056).

Ein Meldungs-Feed auf `sec.gov` braucht Ihre Kontaktadresse im User-Agent,
den der Abruf sendet, wie die SEC es verlangt: Setzen Sie
`PORTFOLIXIR_NEWS_USER_AGENT`, wie es
[Home-Deployment](/de/home-deployment.html#geheimnisse-und-einstellungen) beschreibt.
Bis dahin stellt ein solcher Feed keine Anfrage und zeigt
`user_agent_missing`. Gesendet wird er nur an `sec.gov` und seine
Subdomains; jeder andere Feed-Host erhält den eigenen User-Agent der
Anwendung.

#### Die Seite Nachrichten

**Nachrichten**, in der Hauptnavigation nach Wertpapiere, beantwortet zwei
Fragen auf einmal: Was ist neu, und lebt der Abruf? Sie hat keine eigene
Logik: Jeder Teil liest, was das Werkzeug des Agenten für dieselbe Anfrage
liest, mit dessen Voreinstellungen, sodass beide nie auseinanderlaufen. Eine
Zeile oben auf jedem Reiter fasst den Zustand der Feeds zusammen: wie viele
Feeds, wie viele veraltet oder mit wenig Ertrag, die Fehler von heute und
gestern, die Einträge von 24 Stunden, die heute nicht zugeordneten und
mehrdeutigen Einträge und was verworfen wurde.

- **Meldungen** (`/news`) hat zwei Teile. **Zuzuordnen** listet die
  Such-Einträge, die kein Wertpapier oder mehrere beanspruchen —
  mehrdeutige zuerst, jeder mit seinen Kandidaten — und eine Auswahl mit
  den Kandidaten zuerst und danach jedem Wertpapier des
  Nachrichten-Universums. **Zuordnen** ordnet den Eintrag dem gewählten
  Wertpapier zu, wie `news.assign` des Agenten: Seine Meldungen werden
  sofort neu gruppiert, und das Audit-Journal nennt Sie als Urheber. Es ist
  der einzige Schreibzugriff der Seite. **Neu je Wertpapier** ist der Digest
  des Agenten über die letzten 24 Stunden, eine Zeile je Wertpapier mit
  seinen neuen Meldungen, seiner wichtigsten Meldung und ihrer Einordnung,
  danach, was der Digest wegließ (Wertpapiere ohne Neues, Such- und
  Themenmeldungen unter der Schwelle). Er wird ohne eigenen Leser gelesen,
  das Öffnen der Seite verschiebt keine Leseposition eines Agenten, und er
  liest das ganze Nachrichten-Universum, nicht die gewählte Sicht.
- **Feeds** (`/news?tab=feeds`) listet jeden Feed in der Reihenfolge seiner
  Anlage: seine URL mit dem letzten Fehler, seine Klasse, woran er gebunden
  ist, und seine Sprache, den letzten erfolgreichen Abruf, die Zahlen von
  24 Stunden und 30 Tagen, wie viele Meldungen übernommen wurden, seinen
  Ertrag und seinen Zustand — *ok*, *pausiert*, *veraltet*, *wenig Ertrag*
  (mindestens 50 Einträge in 30 Tagen und keine übernommen) oder *letzter
  Abruf fehlgeschlagen*. Nichts schaltet einen Feed von selbst ab: Sie
  entscheiden, über den Agenten oder die API.
- **Quellen** (`/news?tab=sources`) listet jede bewertete Domain mit ihrer
  Stufe und ob sie von Hand gesetzt oder eine Voreinstellung ist; eine
  Domain ohne Eintrag gilt als `awareness`, und die Einträge einer
  gesperrten werden beim Abruf verworfen. Eine Bewertung erreicht auch,
  was schon gespeichert ist: Ändert sich die Stufe einer Domain, werden
  ihre gespeicherten Einträge sofort neu eingestuft, und der Repräsentant
  jeder Meldung folgt; wird sie gesperrt, werden ihre gespeicherten
  Einträge entfernt. Ein Eintrag, der schon in einen Eintrag des
  Research-Logs übernommen wurde, behält die Stufe, mit der er übernommen
  wurde (ADR-0056 E1).

Titel, Domains und Links sind Text eines Feeds, gezeigt mit jedem
unsichtbaren Zeichen als `[U+XXXX]`. Die Ereignisart einer Einordnung steht
in Worten, und die Einordnung trägt den Chip **maschinell**; eine Meldung
ohne sie zeigt **ohne Einordnung**. Auf dem Telefon wird jede Tabelle zu
zweizeiligen Zeilen. Der Privatsphäre-Modus ändert hier nichts: Die Seite
zeigt keinen Betrag.

#### Der Reiter Nachrichten des Wertpapiers

Der Reiter **Nachrichten** eines Wertpapiers, nach Research, listet die
Meldungen, die die Nachrichtenschicht zu diesem Wertpapier hält, neueste
zuerst, so wie `news.list` des Agenten sie liest: den Titel (und wie viele
Quellen dieselbe Meldung brachten), Domain und Stufe der Quelle, die Zeit
und die Einordnung, darüber die Zahl der Meldungen der Woche, der primären
und die höchste Materialität. Eine Meldung, die schon im Research-Log
steht, zeigt **übernommen**.

**Ins Research-Log** öffnet das Eintragsformular, vorausgefüllt aus der
Meldung, genau wie `notes.append` des Agenten mit der Meldung es füllt: die
Art (Beleg oder Ereignisergebnis), die Überschrift, aus dem Titel auf 80
Zeichen gekürzt, Ereignisart und Tonalität aus der Einordnung der Meldung,
und, gezeigt, aber nicht angeboten, Datum, Quellenlink und
Quellenqualität, die der Meldung gehören. Sie schreiben den Text des
Eintrags und können Art, Überschrift, Ereignisart und Tonalität ändern. Das
Öffnen des Formulars schreibt nichts; erst **Ins Research-Log speichern**
schreibt, als Sie, und die Meldung zeigt danach **übernommen**. Gespeichert
wird, was das Formular zeigt: Ein Feld, das Sie geleert haben, bleibt leer,
und eine Einordnung, die das externe Modell schreibt, während das
Formular offen ist, wird nicht übernommen. Ändern sich inzwischen Datum,
Quellenlink oder Quellenqualität der Meldung, wird nichts geschrieben, und
das Formular zeigt die Meldung neu, mit einer Zeile, die das sagt. Ein
Titel mit einem unsichtbaren Zeichen kann keine Überschrift sein: Das
Formular zeigt das Zeichen ausgeschrieben, etwa `[U+202E]`, sagt es, und
Sie schreiben eine eigene. Dieselbe Meldung ein zweites Mal zu
übernehmen, bleibt der API vorbehalten. Die Zeiten des Reiters sind in
UTC.

#### Notizen im Diagramm

Ein Research-Log-Eintrag mit Überschrift — aus einer Meldung übernommen
oder vom Agenten mit Überschrift geschrieben — erscheint im Diagramm des
Wertpapiers als Pin am oberen Rand, an seinem Stichtag, über einer
gestrichelten Linie zum Schlusskurs des Tages. Farbe und Zeichen sind die
Tonalität: Plus für positiv, Minus für negativ, keins für neutral oder ohne
Tonalität. Mehrere Einträge an einem Tag sind ein Pin mit ihrer Zahl. Der
Tooltip zeigt jede Überschrift über Ereignisart, Tonalität und Datum. Ein
Eintrag, den ein späterer ersetzt, erscheint nicht, ebenso wenig eine
Meldung, die nie übernommen wurde. **Notizen anzeigen**, neben
**Transaktionen anzeigen** im Reiter Diagramm, schaltet die Pins aus und
ein; das kleine Diagramm der Übersicht hat denselben Schalter darunter,
sobald es eine Notiz zu zeichnen gibt. Der Privatsphäre-Modus behält die
Pins: Sie nennen keinen Betrag. Der Tab Research zeigt jeden Eintrag mit
denselben zwei Zeilen, seine Überschrift über Ereignisart und Tonalität.

#### Einen Labeller betreiben

Ein Labeller ist ein kleines eigenes Skript, das die Meldungen ohne
Einordnung einem Modell gibt und zurückschreibt, was das Modell liefert,
auf Ihrem Rechner. Es hält sein eigenes benanntes Token, und das Modell
hält das Token nie: Das Modell gibt dem Skript JSON zurück, und das Skript
schreibt Einordnungen und sonst nichts (ADR-0056 §7).

1. Geben Sie dem Labeller ein eigenes Token: Ergänzen Sie
   `PORTFOLIXIR_API_TOKENS` um einen Eintrag wie `labeller=<token>`
   (erzeugt mit `openssl rand -base64 48`) und starten Sie die Anwendung
   neu. Jede Einordnung, die er schreibt, steht unter diesem Namen im
   Journal.
2. Das Skript liest die Meldungen ohne Einordnung seiner Prompt-Version
   (`GET /api/v1/news/unlabeled?prompt_version=…`), gibt sie dem Modell als
   Daten und schreibt jede Einordnung, die es zurückbekommt
   (`PUT /api/v1/news/labels`). Der Schreibzugriff ist geschlossen: Jedes
   Feld außerhalb des Schemas einer Einordnung wird abgelehnt, sodass eine
   Einordnung nichts zuordnen, verbergen oder sonst ändern kann.
3. Oder Sie betreiben dafür den MCP-Begleitdienst über stdio mit
   `PORTFOLIXIR_MCP_PROFILE=label` und diesem Token als
   `PORTFOLIXIR_API_TOKEN`: Das Profil `label` listet nur diese beiden
   Tools. Lassen Sie den Begleitdienst Ihres Agenten auf `read`, `book` oder
   `full`, die sie nicht listen.
4. Ändern Sie den Prompt, ändern Sie `prompt_version`: Die Lesezugriffe
   folgen der Version der zuletzt angelegten Einordnung, und die Meldungen
   der neuen Version kommen ohne Einordnung zurück, bis sie eingeordnet
   sind. Betreiben Sie eine Prompt-Version zur Zeit: Zwei Labeller mit
   verschiedenen Versionen lassen jeden Lesezugriff dem folgen, der zuletzt
   schrieb (eine offene Frage der Ergänzung von ADR-0056 vom 2026-11-09,
   D10).

Die Einzelheiten beider Aufrufe stehen in
[API und MCP](/de/integration/api-and-mcp.html#news-labels-adr-0056-7).
