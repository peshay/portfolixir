---
layout: docs
title: Den ersten Export importieren
description: Deine Buchungen aus Portfolio Performance nach Portfolixir bringen, prüfen, was der Import bucht, und ihn bestätigen.
lang: de
lang_en: /guides/first-import.html
lang_de: /de/guides/first-import.html
kind: guide
---

Du hast deine Buchungen in Portfolio Performance? Dann bringst du sie in
einem Schritt mit. Portfolixir zeigt dir vorher, was es bucht, bucht nichts,
bevor du bestätigst, und bucht nichts doppelt, auch wenn du dieselbe Datei
später noch einmal importierst.

## Was du brauchst

- **Ein laufendes Portfolixir, in dem du angemeldet bist.** Hast du noch
  keins, [installiere es zuerst](/de/guides/install.html).
- **Einen Export aus Portfolio Performance als CSV oder JSON.** Wie du ihn
  erzeugst, steht in Schritt 1. Willst du den Import ausprobieren, bevor du
  deine eigenen Daten nimmst: Das Repository bringt einen synthetischen
  Demo-Export mit, `priv/demo/portfolio_performance_demo.json`; seine
  Konten, Wertpapiere und Beträge sind erfunden.

## So geht's

1. **Exportiere deine Buchungen aus Portfolio Performance.** Wähle das
   Format danach, was deine Buchungen enthalten:

   - **CSV** liest den deutschen Export von Portfolio Performance: deutsche
     Spaltennamen und Typbezeichnungen, Zahlen in deutscher Schreibweise
     (1.234,56). Stell Portfolio Performance vor dem Export auf Deutsch und
     nimm den Export *Alle Buchungen*, der jede Umbuchung einmal schreibt.
     Die CSV hat keine Währungsspalte und keine ISIN: Jede Zeile wird als
     Euro gelesen, und ein Wertpapier wird nur über seinen Namen gefunden.
   - **JSON v1** trägt eine Währung je Zeile und für jedes Wertpapier ISIN,
     WKN und Ticker. Nimm es für Buchungen in anderen Währungen oder wenn
     Wertpapiere über die ISIN zugeordnet werden sollen.

   Speichere die Datei und leg sie so ab, wie sie ist. Öffnest du sie in
   einer Tabellenkalkulation und speicherst sie neu, ändert sich oft ihre
   Kodierung, und der Import lehnt sie ab.
2. **Öffne die Importseite.** Wähle in der Seitenleiste unter „Pflege“ den
   Eintrag „Transaktionen“ und dann den Reiter „Import“. Die Seite heißt
   „Importe“; ihr anderer Reiter, „Historie“, listet die Buchungen.

   {% include screenshot.html name="guide-import-drop" alt="Die Importseite mit dem leeren Ablagefeld und dem Knopf zum Auswählen einer Datei." caption="Das Ablagefeld nimmt CSV oder JSON v1 bis 20 MB. Vor der Bestätigung wird nichts gespeichert." %}
3. **Zieh die Datei in das Feld**, oder wähle „Datei auswählen“ und such
   sie aus. Portfolixir liest die Datei in eine Vorschau und speichert noch
   nichts. Eine Datei, die es nicht sicher halten kann, wird als Ganzes
   abgelehnt, mit dem Grund über dem Feld (und der Abhilfe, wo die App
   eine nennt; die Liste am Ende dieser Anleitung nennt jede), und das Feld
   nimmt sofort die nächste Datei.
4. **Lies die Zahlen.** Die „Vorschau“ nennt das Format der Datei und
   zählt, was sie enthält: „Einträge“, „Wertpapiere“, „Verrechnungskonten“
   und „Depots“. Auf einer leeren Instanz sagt eine Zeile unter dem Format,
   dass der Import den Portfoliodatensatz *Default* (EUR) anlegt und darin
   bucht; das ist so gewollt. Können einzelne Zeilen nicht gebucht werden,
   zählt eine Karte „Warnungen“ sie, und ein Hinweis unter der Tabelle des
   nächsten Schritts listet jede mit ihrer Zeilennummer und dem Grund. Der
   Rest der Datei wird trotzdem importiert.
5. **Prüf die Beträge, die die Bestätigung bucht.** Unter
   „Was die Bestätigung bucht“ steht eine Tabelle mit einer Zeile je
   Buchungsart und Währung und den Spalten „Art“, „Anzahl“, „Summe“ und
   „Größter Betrag“. Jeder Betrag trägt das Vorzeichen, mit dem er sein
   Konto bewegt: Eine Einlage oder ein Verkauf bringt Geld herein (+), ein
   Kauf oder eine Entnahme nimmt es heraus (−). Eine Art, die kein Geld
   bewegt, etwa eine Einlieferung, zeigt ihre Anzahl und einen Strich.
   Gezählt sind nur die neuen Buchungen unter der aktuellen Zuordnung, und
   Beträge in zwei Währungen werden nie zusammengezählt. Hier fängst du eine
   falsch gelesene Zahl ab: Eine Einlage von 1.500.000,00, wo 1.500,00
   gemeint war, fällt in Summe und größtem Betrag ihrer Zeile auf.

   {% include screenshot.html name="guide-import-preview" alt="Die Vorschau des Demo-Exports: vier Zählkarten und die Tabelle der Beträge je Buchungsart." caption="Die Vorschau zählt, was neu ist, und zeigt die Beträge, die die Bestätigung bucht, je Art und Währung." %}
6. **Ordne die Konten und Depots zu.** Wenn du magst, gib den Konten, die
   dieser Import anlegt, zuerst unter „Bucket-Tag für neue Konten“ einen
   Tag, damit du sie später wiederfindest; lass „Bucket-Tag“ leer, wenn du
   keinen brauchst. Darunter hat unter „Verrechnungskonten aus dem Export“
   und „Depots aus dem Export“ jeder Name aus der Datei eine Zeile mit der
   Zahl seiner Buchungen: wie viele neu sind und wie viele schon importiert.
   Ein Verrechnungskonto sagt außerdem, um wie viel sich sein Saldo mit der
   Bestätigung bewegt („Saldo bewegt sich um“). Auf einer leeren Instanz
   bietet jede Zeile schon ein neues Konto unter dem Namen aus der Datei an;
   behalte es. Auf einer Instanz mit Konten wird ein Name dem Konto gleichen
   Namens zugeordnet oder dem, das ihn vor einer Umbenennung trug. Eine
   Zeile, deren Auswahl „Entscheiden…“ zeigt, wartet auf dich: Wähl das
   Konto, zu dem sie gehört, oder ein neues. Eine Depotzeile nennt außerdem
   das Verrechnungskonto, über das ihre Käufe und Verkäufe laufen; zeigt sie
   „Verrechnungskonto wählen…“, wähl eins. Änderst du eine vorbelegte
   Wahl, erscheint ein angehaktes „Zuordnung merken“, damit spätere Importe
   den Namen von selbst diesem Konto zuordnen; nimm den Haken heraus, wenn
   die Wahl nur für diesen Import gelten soll. Jede Änderung zählt die
   Vorschau neu, sodass die Tabelle oben und die Zeilen immer sagen, was
   der Import dann tut.
7. **Prüf die Wertpapiere.** „Wertpapiere aus dem Export“ zeigt, wie jedes
   Wertpapier der Datei gefunden wurde. Treffer sind zusammengefasst und
   sagen, über welches Kennzeichen sie gefunden wurden. Wertpapiere, die der
   Import neu anlegt, bleiben zugeklappt; klapp die Liste auf und nimm
   „Anders zuordnen…“ an einer Zeile, um sie einem Wertpapier zuzuordnen,
   das du schon hast. Eine Entscheidung (zwei Wertpapiere teilen einen
   Namen, oder ein Kennzeichen zeigt woandershin) hält den Import an, bis du
   wählst: Der Import wählt nie für dich.
8. **Bestätige den Import.** Wähle „Import bestätigen“. Solange er läuft,
   zeigt der Knopf „Wird importiert…“, und der Import bucht alles oder
   nichts. „Import abgeschlossen“ zählt danach die angelegten Transaktionen
   und die übersprungenen Duplikate und listet zuerst jede Zeile, die er
   abgelehnt hat, mit dem, was du dafür tun kannst.
   „Transaktionen ansehen“ öffnet die Historie,
   „Weitere Datei importieren“ bringt das Ablagefeld zurück. Überlegst du
   es dir vor der Bestätigung anders, verlässt „Verwerfen“ die Vorschau und
   bucht nichts.
9. **Leg dieselbe Datei noch einmal ab, wenn du magst.** Jede Buchung wird
   an ihrem Inhalt erkannt, darum bucht ein zweiter Import derselben Datei
   nichts: Die Vorschau sagt, dass alle Einträge schon importiert sind, die
   Tabelle sagt, dass die Bestätigung keine neue Buchung bucht, und jede
   Kontozeile trägt *nichts anzulegen*. Was du nach dem ersten Import
   eingerichtet hast, etwa Kategorien, Ziele, Notizen und das Recherche-Log,
   bleibt, wie es ist. Ein neuerer Export derselben Historie bucht nur die
   Buchungen, die darin neu sind.
{: .doc-steps}

{% include callout.html text="Eine Zahl in englischer Schreibweise in einer CSV, etwa 1,234.56 oder 12.34, lehnt der Import als Zeilenfehler ab, statt sie falsch zu lesen. Schreib die Datei in deutscher Schreibweise und leg sie noch einmal ab." %}

## Wenn etwas nicht passt

- **Die ganze CSV wird mit fehlenden Spalten abgelehnt.** Portfolio
  Performance lief beim Export auf Englisch. Stell es auf Deutsch und
  exportiere noch einmal.
- **Die Datei wird abgelehnt, weil sie nicht UTF-8 ist.** Eine
  Tabellenkalkulation hat sie neu gespeichert. Exportiere sie noch einmal
  und leg die neue Datei ab, ohne sie vorher zu öffnen.
- **Die Datei ist zu groß oder nennt zu viele Konten.** Erzeuge in
  Portfolio Performance kleinere Exporte, einen je Konto oder Depot oder
  einen je Jahr, und importiere sie nacheinander.
- **Einzelne Zeilen stehen als Warnungen da.** Jede sagt, was mit der Zeile
  nicht stimmt und wie du sie stattdessen buchst;
  „Parser-Warnungen kopieren“ kopiert die Liste, damit du sie beim Export
  aufheben kannst. Der Rest der Datei wird importiert.
- **„Import bestätigen“ wartet.** Eine Zeile zeigt noch „Entscheiden…“,
  oder ein Wertpapier verlangt eine Entscheidung; die Zeile über dem Knopf
  nennt, was noch zuzuordnen ist.
- **Du hast eine Buchung in Portfolio Performance nach dem Import
  geändert.** Die geänderte Buchung gilt als neu und landet neben der
  alten. Entferne oder korrigiere die alte Buchung von Hand.
- **Du hast ein Konto in Portfolio Performance umbenannt.** Seine Zeilen
  passen zu keiner gespeicherten Buchung. Haben die anderen Namen der Datei
  importierte Buchungen, zeigt die Zeile des Kontos „Entscheiden…“; trägt
  jede Zeile den neuen Namen, bietet sie „+ Neu anlegen“ mit diesem Namen
  an, und die Tabelle zählt die ganze Historie noch einmal. Wähl in beiden
  Fällen das Konto, von dem es umbenannt wurde: Die Zeilen gelten dann als
  schon importiert, und nichts wird doppelt gebucht.

Jede Regel des Imports, von abgelehnten Zeilen bis zu Umbuchungen und
Korrekturen, steht auf der Seite [Importe](/de/handbook/imports.html):
siehe [was eine Portfolio-Performance-CSV
voraussetzt](/de/handbook/imports.html#was-eine-portfolio-performance-csv-voraussetzt),
[Dateien und Zeilen, die die Vorschau
ablehnt](/de/handbook/imports.html#dateien-und-zeilen-die-die-vorschau-ablehnt),
[was ein erneuter Import
bewahrt](/de/handbook/imports.html#was-ein-erneuter-import-bewahrt) und
[Wertpapier-Matching und der
Zuordnungsschritt](/de/handbook/imports.html#wertpapier-matching-und-der-zuordnungsschritt).

## Was danach kommt

- [Ziele setzen und die Abweichung lesen](/de/guides/targets.html): Sortier
  deine Wertpapiere in Kategorien, gib ihnen Zielgewichte und sieh, wie weit
  das Portfolio davon entfernt ist.
- [Den Agenten verbinden](/de/guides/connect-agent.html), damit dein Agent
  die Daten liest, die du eben importiert hast.
- Die Seite [Bestände, Performance & Cashflow](/de/handbook/wealth.html)
  erklärt jede Zahl, die der
  Import füllt.
