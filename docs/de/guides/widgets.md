---
layout: docs
title: Widget-Katalog
description: Jedes Dashboard-Widget in jeder Größe, hell und dunkel, mit dem, was es zeigt, und seiner Quell-Route.
lang: de
lang_en: /guides/widgets.html
lang_de: /de/guides/widgets.html
kind: guide
---

Jedes Widget, das ein Dashboard halten kann, in jeder Größe, die es im
Raster annimmt — Apples Familien S, M, L und XL und „Zeile“ —, so wie die
App es mit den synthetischen Daten des Review-Seeds zeichnet, hell und
dunkel (das Bild folgt dem Farbschema Ihres Systems). Jedes Widget zeigt
genau die Lesung, die seine Quell-Route antwortet, also liest Ihr Agent
über API und MCP dieselben Zahlen für dieselbe Ansicht und denselben
Zeitraum. Wie ein Dashboard angeordnet wird und wie Zeitraum und Ansicht
ein Widget erreichen, steht im
[Handbuch](/de/product-documentation.html).

## Was jede Größe zeigt

Eine Größe zeigt in jeder Breite dasselbe (Sprint 34; Ergänzung von
ADR-0062 vom 03.12.2026). Jedes Widget füllt dieselben Teile, in dieser
Reihenfolge: seine Titelzeile, seine Zahl, die Zeile der Zahl, seine
Begleiter (den Verlauf im Kleinen oder zwei, drei Zahlen nebeneinander),
seinen Inhalt (einen Verlauf oder eine Liste) und seinen Fuß, mit seinem
Umfang und einem Link nur dort, wo das Widget zu einem Formular oder einer
Arbeitsliste führt (Sprint 41). Im Raster setzen die Widgets, die in einer Reihe beginnen, ihren
Titel, ihre Zahl und deren Zeile auf dieselben Linien, und die Widgets,
die in einer Reihe enden, ihren Fuß auf eine Linie.

- **S** ist die Kurzform: eine Zahl, ihre Zeile, der Verlauf im Kleinen
  oder ein Begleiter. Ein S zeichnet nie eine Liste. „Kennzahlen“ hat an
  der Stelle der Zahl einen Balken mit seiner Legende: Seine Antwort ist,
  woraus das Vermögen besteht (Sprint 43).
- **M** ist das S mit seinen Begleitern oder mit einer kurzen Liste
  darunter: die drei schwersten Befunde, die nächsten drei Termine, die
  drei größten Abweichungen, die drei höchsten und niedrigsten Renditen.
- **L** und **XL** zeichnen den Verlauf, die Tabelle oder die längere
  Liste; ein XL in voller Breite.
- **„Zeile“** zeichnet den Abschnitt, wie seine Seite ihn zeichnet, so hoch
  wie er ist.

Außerhalb des Rasters, auf einem Telefon oder wo das Dashboard schmaler
als 660 px ist, zeigt eine Größe dasselbe wie im Raster; wie sie sich dort
anordnet, steht unter [Auf einem Telefon](#auf-einem-telefon).

Ein Widget schneidet keinen Text ab. Was nicht in seine Kachel passt, fällt
ganz weg: zuerst der Umfang im Fuß, dann ein Begleiter, die letzten Zeilen
einer Liste, die letzte Spalte einer Tabelle, nie eine halbe. Ein Hinweis
bricht zwischen seinen Wörtern um. Nur ein Name (eines Wertpapiers, einer
Kategorie, eines Crash-Fensters) darf auf „…“ enden, und sein Tooltip oder
sein Link hält ihn ganz.

Seit Sprint 38 zeichnen die großen Widgets mit einem Chart und die der
Vorlage „Überblick“ ihre ganze Größe: eine Zahl und ihre Begleiter über dem
Verlauf, der Tabelle oder der Liste, die die Kachel füllt; seit Sprint 39
auch „Abstand zum Hoch“ L und „Risiko-Kennzahlen“ M.

## Auf einem Telefon

Eine Größe ist in jeder Breite ein Inhalt (Sprint 39; Ergänzungen von
ADR-0062 vom 08.12.2026 und vom 10.12.2026). Auf einem Telefon, oder
überall, wo das Dashboard schmaler als 660 px ist, zeichnet jedes Widget,
was seine Größe im Raster zeichnet – dieselben Zahlen, dieselben Zeilen,
jede Spalte –, und nur die Anordnung folgt der Breite; darum ist seine
Kachel dort länger:

- Unter einem 600 px breiten Fenster stehen die Widgets in einer Spalte,
  in der Reihenfolge des Dashboards, jedes so hoch wie sein Inhalt.
- Ab einem 600 px breiten Fenster, bis das Dashboard 660 px breit ist,
  stehen sie in einem Raster aus zwei Einheiten, in derselben
  Reihenfolge: Zwei S, die aufeinander folgen, teilen sich eine Reihe;
  ein einzelnes S und jedes M, L und XL nehmen die ganze Breite.
- Eine Liste zeigt die Zeilen ihrer Größe. Ein Chart ist etwas mehr als
  halb so hoch, wie seine Kachel breit ist (160 bis 280 px). Auf einer
  Kachel unter 440 px nimmt die Zeile einer Tabelle zwei Zeilen und
  behält jede Zahl, und was nebeneinander steht, steht untereinander, in
  der Reihenfolge, in der man es liest: zwei Hälften, eine Spalte je
  Fenster, ein Chart und seine Legende. Ein Schalter im Kopf eines
  Widgets wählt in jeder Breite eine Liste.
- Die Schrift ist die des Telefons: Text in 15 bis 17 px, nichts unter
  12 px, jedes Bedienelement mindestens 44 px.
- Eine „Zeile“ zeigt jede Zeile, jede Spalte und jede Zahl, die sie im
  Raster zeigt (Sprint 41). Auf einer Kachel unter 440 px wird ihre
  Tabelle zu Zeilen: der Name jeder Zeile und ihre führende Zahl (oder
  ihre Statusmarke) auf einer Linie, jede andere Spalte als Paar mit dem
  Namen der Spalte auf den Linien darunter, der Tabellenkopf weggelassen.
  Nichts in ihrer Kachel scrollt seitwärts.

Um ein Widget auf einem Telefon in der Größe zu ändern, öffnen Sie
**Bearbeiten**: Jedes Widget, dessen Art mehr als eine Größe kennt, zeigt
seinen Größenschalter unter seinem Fuß. Tippen Sie eine Größe an, und das
Widget ändert sich an Ort und Stelle; **Rückgängig** nimmt es zurück.
**↑** und **↓** verschieben ein Widget um einen Platz in der
Reihenfolge; der Griff, der ein Widget zieht, steht nur im breiten
Raster, ab einem 660 px breiten Dashboard. **Fertig** speichert die
Reihenfolge und die Größen, und das breite Raster zeichnet sie.

## Die volle Größe

**Vergrößern**, der Knopf aus vier Ecken im Kopf eines Widgets vor seinem
⋯, zeigt das Widget allein im Dashboard in seiner vollen Größe (Sprint
41): über die ganze Breite, im Zeitraum und in der Ansicht des Dashboards.
Wo der Kopf keinen Platz dafür hat (ein S im breiten Raster, ein Kopf mit
Schalter auf einem Touchscreen), ist **Vergrößern** der erste Eintrag des
Menüs ⋯. Eine „Zeile“ ist schon ihre volle Größe.

- Die volle Größe zeichnet die **volle Form** des Widgets: seine „Zeile“,
  wo es eine hat, sonst seine größte Größe; der Abschnitt jedes Widgets
  unten nennt seine Größen, und `full_form` im Katalog nennt die Form.
  „Wertentwicklung nach Kategorien“ öffnet ihren Abschnitt auf der Ebene
  der Kategorien, wie ihre Kachel ihn zeichnet.
- In „Wertentwicklung“ auf den Ebenen der Kategorien und der Wertpapiere
  läuft das Chart über die Breite, auf einem breiten Bildschirm ein Drittel
  so hoch wie breit und auf einem Telefon etwas mehr als halb so hoch (160
  bis 480 px), und seine Tabelle steht darunter, in jeder Breite; die
  XL-Kachel im breiten Raster behält ihre Tabelle neben ihrem Chart.
- Eine Kategorie, die du in „Allokation und Drift“ geöffnet hast, bleibt in
  der vollen Größe und danach offen; dort steht jede Zeile (Sprint 43).
- **Verkleinern**, Esc oder das Zurück des Browsers führen zum Dashboard
  zurück. Nichts wird gespeichert und nichts ins Audit-Journal
  geschrieben.
- Ein Fuß führt nur zu einem Formular oder einer Arbeitsliste: „Ziele
  bearbeiten →“, „Regeln bearbeiten →“, „Neuer Snapshot →“, „Vergleichen
  →“, „Wertpapiere prüfen →“, „Abrechnungen bearbeiten →“, „Buchungen
  bearbeiten →“ und „Wechselkurse nachladen →“. Ein Link zu
  einem Formular öffnet dessen Seite mit dem Formular offen (Sprint 42):
  „Neuer Snapshot →“ das Formular der Seite Snapshots, „Ziele bearbeiten
  →“ den Plan-Editor der Klassifizierung, „Abrechnung erfassen →“ und
  „Freistellungsauftrag hinterlegen →“ die Formulare der Seite Steuern.
  Die Regeln stehen im
  [Handbuch](/de/handbook/overview-and-dashboards.html#die-volle-größe).

## Wie ein Chart sich liest

Jedes Chart, das ein Widget zeichnet, spricht eine Sprache (Sprint 38;
Ergänzung von ADR-0062 vom 08.12.2026):

- Ein **Verlauf** ist eine Linie in Ihrer Akzentfarbe über einer Fläche,
  die zu ihrem Fuß hin verblasst, mit einem Punkt auf ihrem letzten Wert;
  ein S zeichnet dieselbe Linie kleiner, ohne Achse und ohne Punkt. Ihre
  Farbe folgt nie dem Vorzeichen des Zeitraums: Das Vorzeichen trägt die
  Zahl.
- **Teile eines Ganzen** (die Kategorien über die Zeit, der Ring der
  Allokation) sind ein heller Schleier der Farbe jedes Teils mit einer
  Kante in voller Farbe; ein Farbfeld oder ein Anteilsbalken trägt die
  volle Farbe, und jeder Teil hat seine Zeile in einer Legende.
- Eine **markierte Spanne** (ein Rückgang, ein Analog-Band) ist ein
  Schleier zwischen einer Kante an ihrem Anfang und einer an ihrem Ende; was
  geschätzt ist, ist gestrichelt. Der Rückgang, den Sie in der Liste gewählt
  haben, ist der stärkste und der eine, dessen Name über dem Chart steht; ein
  Analog-Band ist stärker, solange es läuft.
- Die **Werte** stehen neben dem Chart in runden Schritten und die
  **Daten** darunter, in 12 px in der Schrift der Oberfläche. Ein Chart
  füllt seine Kachel in jeder Breite, und seine Schrift skaliert nie.
- Ein **Balken mit Vorzeichen** unter den Zeilen einer Liste wächst von
  seiner Nullmarke aus, nach rechts für ein Plus, nach links für ein
  Minus.
- **Balken je Monat** („Handelsaktivität“) stehen auf einer Nulllinie, ein
  Betrag nach oben und einer nach unten auf derselben Skala. Violett ist
  ein Kauf und Grau ein Verkauf, gleich welche Akzentfarbe gewählt ist;
  keiner von beiden ist ein Gewinn oder ein Verlust.
- Im **Privatsphäre-Modus** behält eine Achse in Beträgen ihre Linien und
  zeigt keinen Wert.

Die Charts haben geändert, wie sie aussehen, nicht, was sie zeigen: Jede
Zahl ist die, die ihre Route antwortet.

## Die Bilder

Die Bilder zeigen die englische Oberfläche in doppelter Pixeldichte, jedes
auf seine Kachel zugeschnitten. Ändert sich ein Widget, entstehen sie neu
(Sprint 32, Plan D-13) mit

```bash
mix test test/browser/widget_gallery_test.exs --only gallery
```

## Gesamtwert

`total_value` · Größen S, M, L

Die Summe der Ansicht des Widgets mit ihrer Währung. **S** die Summe, die
TTWROR des Zeitraums darunter und den Verlauf des Werts im Kleinen; **M**
die Summe und die TTWROR des Zeitraums, darunter in drei gleichen Spalten
das Ergebnis des Zeitraums, seinen IRR (unter einem Jahr den MWR des
Zeitraums) und die Cashquote; **L** die Zahlen von M und, den Körper
füllend, den Verlauf des Werts im Zeitraum mit seiner Achse, sein letzter
Punkt der Endwert des Zeitraums. Was die Summe auslässt, steht im Fuß in
kurzen Worten, der ganze Satz in ihrem Tooltip; bei L hält der Tooltip
den ganzen Hinweis mit den Namen; die Summe selbst öffnet das Dashboard
Bestände. Beträge stehen ohne Cent, der genaue im Tooltip des Betrags. Auf
einem Telefon zeigt jede Größe dasselbe.

**Quelle:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-s-light.png 2x" src="/assets/widgets/total_value-s-light.png" alt="Gesamtwert in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-m-light.png 2x" src="/assets/widgets/total_value-m-light.png" alt="Gesamtwert in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/total_value-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/total_value-l-light.png 2x" src="/assets/widgets/total_value-l-light.png" alt="Gesamtwert in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Datenqualität

`data_quality` · Größen S, M, L

Die Datenbefunde über die gehaltenen Wertpapiere und die Prüfungen des
Hauptbuchs. **S** wie viele Befunde es gibt und die kurze Zeile des
schwersten; **M** die Anzahl, die drei schwersten als gezählte Zeilen,
jede mit dem Link auf die Liste, die sie öffnet, und wie viele die volle
Größe mehr hat; **L** jeder Befund als Zeile mit seinem ganzen Satz, darunter,
was er an der Summe ändert, und die Schweregrade in Worten im Kopf. Jede
Zahl ist die Länge der Liste, die ihr Link öffnet; „Wertpapiere prüfen →“
im Fuß.

**Quelle:**

- `GET /api/v1/securities`
- `GET /api/v1/transactions/cash_mismatch`
- `GET /api/v1/transactions/rate_only`
- `GET /api/v1/splits/incomplete`
- `GET /api/v1/transactions/cross_currency_transfer`
- `GET /api/v1/transactions/dated_ahead`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-s-light.png 2x" src="/assets/widgets/data_quality-s-light.png" alt="Datenqualität in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-m-light.png 2x" src="/assets/widgets/data_quality-m-light.png" alt="Datenqualität in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_quality-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_quality-l-light.png 2x" src="/assets/widgets/data_quality-l-light.png" alt="Datenqualität in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Fällig

`due` · Größen S, M

Die datierten Fakten zu jedem Wertpapier im Katalog, gehalten oder nicht, in
den nächsten 30 Tagen. **S** der nächste Termin und sein Wertpapier, wie
viele weitere im Fuß; **M** der nächste Termin, sein Wertpapier und die
Art des Termins, die nächsten drei Termine danach mit ihren Wertpapieren
und wie viele weitere im Fuß.

**Quelle:**

- `GET /api/v1/events/upcoming`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/due-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/due-s-light.png 2x" src="/assets/widgets/due-s-light.png" alt="Fällig in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/due-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/due-m-light.png 2x" src="/assets/widgets/due-m-light.png" alt="Fällig in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

## Abseits des Ziels

`off_target` · Größen S, M, L

Die Kategorien, die ±5 pp oder mehr von ihrem Sollgewicht abweichen, auf
jeder Ebene des Steuerungsbaums. **S** ihre Anzahl und die Schwelle; **M**
ihre Anzahl, die Schwelle und der Plan sowie die drei größten Abweichungen
in Prozentpunkten; **L** die Liste, die größte Abweichung zuerst: jede mit
einem Balken für das Ist-Gewicht, einem Strich für das Soll und der Drift
heller dazwischen, dazu die Drift in Prozentpunkten und in Geld, ein Plus
über dem Soll.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-s-light.png 2x" src="/assets/widgets/off_target-s-light.png" alt="Abseits des Ziels in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-m-light.png 2x" src="/assets/widgets/off_target-m-light.png" alt="Abseits des Ziels in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/off_target-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/off_target-l-light.png 2x" src="/assets/widgets/off_target-l-light.png" alt="Abseits des Ziels in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Wertentwicklung

`performance` · Größen S, L, XL, Zeile

Die zeitgewichtete Rendite der Ansicht im Zeitraum. **S** („Rendite“) die
TTWROR, ihre Grundlage und den Verlauf der Rendite im Kleinen, der auf ihr
endet; **L** die TTWROR mit den Daten
ihres Zeitraums, daneben den IRR (unter einem Jahr den MWR des Zeitraums), die
Zuflüsse netto und den Endwert, und den Verlauf der Rendite in Prozent ab null, der
den Körper füllt, sein letzter Punkt die TTWROR („Gesamtwert“ in L zeigt den Verlauf
des Werts); **XL**
(„Wertentwicklung nach Kategorien“) in seiner Zeile, was sein Chart zeigt, in
welcher Einheit, und die TTWROR, und das gestapelte Chart nach Kategorien in
der vollen Höhe der Kachel neben seiner Legendentabelle (darunter auf einer schmalen
Kachel), die Grundlage darunter; **Zeile** der ganze
Abschnitt: die TTWROR und neben ihr das Ergebnis in Geld, das Chart und
darunter „Daten als Tabelle“.

Über dem Chart der **Zeile** sagt eine Zeile, was es zeigt und in welcher
Einheit seine Achse zählt, „Mio. EUR“ bei großen Schritten, und daneben steht
der eine Schalter, der in Sicht bleibt: der Wert oder die Rendite. Die Ebene
(Gesamt, Kategorien, Wertpapiere) steht im ⋯-Menü des Widgets, und was man nur
ab und zu wählt, die Benchmarks, die Klassifizierung, die Reihenfolge und die
Achse des Werts, liegt unter dem Chart hinter „Benchmark und Darstellung“
(Sprint 46).

Auf den Ebenen der Kategorien und der Wertpapiere läuft das Chart über die
Breite, und seine Legende darunter ist eine Tabelle: jeder Teil mit Betrag,
Anteil und Veränderung, die Einheiten im Kopf. Ab 600 px steht dort auch der
Verlauf jedes Teils, jeder auf eigener Skala, denn im Stapel ist der Verlauf
eines kleinen Teils nur eine gerade Kante.

Mit einer gewählten Benchmark vergleicht die **Zeile** auch (#1620): die
Linien im Chart und darunter eine Karte, die für jede von bis zu zwei sagt, wie
weit du vor dem Sparplan liegst, und deine Rendite neben die der Benchmark
stellt, einmalig gekauft und als Sparplan, und darunter die im Zeitraum
gezahlten Gebühren und Steuern.
Die Auswahl bleibt für den nächsten Besuch und gilt in jedem solchen
Abschnitt. Eine Benchmark, die in ein anderes Wertpapier zusammengeführt
wurde, wird als dieses verglichen, und der Abschnitt sagt es. In der Reihe
Wert und auf einer Ebene wird keine Benchmark gezeichnet, was der Abschnitt
dort sagt, wo man sie suchen würde.

Unter dem Chart stehen die Tage des Zeitraums und wann die Kurve berechnet
wurde, bei einer Ansicht auch, dass ihre heutigen Buckets für die ganze Historie
gelten. Direkt nach einer Buchung zeigt der Abschnitt die letzte bekannte
Kurve, als überholt benannt und mit den Buchungen, die sie enthält, bis die
neue da ist. Scheitert die neue, bleibt die alte unter einem Hinweis, der das
sagt.

Auf der Ebene der Kategorien filtert ein Druck auf ein Band, eine Linie oder
einen Namen in der Tabelle unter dem Chart die **Zeile** auf diese Kategorie
oder auf das nicht Zugeordnete (#1620): ihre Unterkategorien, auf der Ebene der
Wertpapiere ihre Wertpapiere, bei Gesamt ihre eigene Linie. Der Pfad über dem
Chart führt wieder hinauf. Rendite und Ergebnis über dem Chart bleiben die der
ganzen Ansicht, die eine Zeile dann nennt („Ansicht Alles“), ebenso der
Vergleich mit einer Benchmark; die eigene
Rendite der Kategorie ist die fette Zeile der Tabelle. Die Reihe Wert hat bei Gesamt einen Schalter für ihre Achse: der Ausschnitt des
Zeitraums, von dem das Zeichen an seinem Fuß sagt, dass er nicht bei 0
beginnt, oder ab 0, auf derselben Achse wie der Stapel.

Ein Druck auf einen Schalter der **Zeile** ändert nur diese Seite und
speichert nichts. Soll sich der Abschnitt von nun an so öffnen, drücke
**Ansicht merken** im ⋯-Menü (Sprint 43): Der Knopf steht dort,
solange die Ansicht von dem abweicht, womit der Abschnitt sich öffnet, und
die nächste Seite öffnet sich auf jedem Gerät mit der gemerkten Ansicht. Das
sind die Reihe und die Ebene; der Filter, die Klassifizierung, die Reihenfolge
und die Achse gelten für diesen Blick. Die
Regeln stehen im
[Handbuch](/de/handbook/overview-and-dashboards.html#übersichts-seite).

**Quelle:**

- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`
- `GET /api/v1/performance/bands`
- `GET /api/v1/performance/benchmark`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-s-light.png 2x" src="/assets/widgets/performance-s-light.png" alt="Wertentwicklung in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-l-light.png 2x" src="/assets/widgets/performance-l-light.png" alt="Wertentwicklung in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-xl-light.png 2x" src="/assets/widgets/performance-xl-light.png" alt="Wertentwicklung in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/performance-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/performance-row-light.png 2x" src="/assets/widgets/performance-row-light.png" alt="Wertentwicklung in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Tops und Flops

`movers` · Größen S, M, L

Welche Namen die Ansicht im Fenster des Zeitraums bewegt haben. **S** die
höchste Kursrendite, ihren Namen und die niedrigste als eine Zeile;
**M** keine Zahl: die drei höchsten und die drei niedrigsten
Kursrenditen; **L** die höchsten und niedrigsten der Kursrendite oder des
Beitrags (der Schalter darüber), sieben je Hälfte oder weniger bei **Tag**,
wo eine Zeile ihre zwei Daten unter dem Namen behält, und eine Zeile für den
Rest: „6 weitere mit Kursrendite · 2 ohne Kursrendite: …“. Jeder Name hat
seinen Balken unter sich, vom linken Rand an, alle auf einem Maßstab: die
größte Zahl beider Hälften füllt die Zeile. Die Hälften stehen nebeneinander,
in einer Kachel unter 440 px untereinander.

**Quelle:**

- `GET /api/v1/movers`
- `GET /api/v1/views/:view_id/movers`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-s-light.png 2x" src="/assets/widgets/movers-s-light.png" alt="Tops und Flops in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-m-light.png 2x" src="/assets/widgets/movers-m-light.png" alt="Tops und Flops in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/movers-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/movers-l-light.png 2x" src="/assets/widgets/movers-l-light.png" alt="Tops und Flops in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Rendite je Monat

`monthly_returns` · Größen L, Zeile

Die Rendite jedes Kalendermonats und Jahres, je Jahr eine Zeile, das
neueste zuerst. Der Schalter über der Tabelle, „% · €“, zeigt die Monate
als zeitgewichtete Rendite oder als Ergebnis in Geld; gespeichert wird
davon nichts. Die Farbstufe folgt in beiden Einheiten der Monatsrendite,
in festen Schritten bis 1, 2, 4, 6 und 10 % und darüber. Die Rendite des
Jahres ist das Produkt seiner Monate, in Geld ist es ihre Summe.

Ein Monat steht unter der Tabelle ausgeschrieben, sein Betrag auf den
Cent: der neueste ganze, bis du einen anderen antippst oder mit den
Pfeiltasten zu ihm gehst. In einer Kachel unter 600 px passen zwölf
Zahlen nicht nebeneinander; dort zeigen die Monate nur ihre Farbe, und
die Zahl steht in der Zeile darunter. Ein Screenreader liest in beiden
Formen jeden Monat.

Die Jahre sind ganze Jahre, gleich welcher Zeitraum über dem Dashboard
steht. Ein Monat, in dem nichts gehalten wurde, zeigt „–“ und ist keine
0 %; einer vor der ersten Buchung oder nach heute ist leer. Eine Zeile
unter der Tabelle nennt die angebrochenen Monate, den ersten und den
laufenden. Hat der Betrag eines Monats vier oder mehr Stellen, stehen
alle Beträge in Tausend oder Millionen, so nennt sie dann der Schalter,
und der Tooltip einer Zelle hat sie auf den Cent. Im Privatsphäre-Modus
ist das Geld verborgen, die Prozente bleiben.

Wert, der mit dem ersten Wechselkurs einer Währung in die Summe kam oder
sie ohne einen verließ, steckt im Geld eines Monats und in keiner Rendite;
beide können dann entgegengesetzte Vorzeichen haben. Der Fuß warnt dann
mit „Nicht alles enthalten“.

**L** zeigt die neuesten sechs Jahre und zählt die übrigen; **Zeile** und
die volle Größe zeigen jedes Jahr.

**Quelle:**

- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

Mit `calendar=true` antworten beide mit den Monaten und Jahren, die das
Widget zeigt.

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/monthly_returns-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/monthly_returns-l-light.png 2x" src="/assets/widgets/monthly_returns-l-light.png" alt="Rendite je Monat in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/monthly_returns-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/monthly_returns-row-light.png 2x" src="/assets/widgets/monthly_returns-row-light.png" alt="Rendite je Monat in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Handelsaktivität

`trading_activity` · Größen M, L, Zeile

Was in jedem Monat des Zeitraums über dem Dashboard gekauft und verkauft
wurde: die Käufe nach oben, die Verkäufe nach unten, auf einer Skala,
beide Summen darüber in den Farben der Balken. Der Schalter „Volumen ·
Anzahl“ zeigt Balken und Summen als Stückzahl mal Kurs oder als Zahl der
Buchungen; gespeichert wird davon nichts. Der Tooltip eines Balkens hat
beide Zahlen seines Monats.

Eine Buchung in anderer Währung zählt zum Wechselkurs ihres Tags. Eine
ohne Wechselkurs für diesen Tag ist in der Anzahl und in keiner Summe, und
eine Zeile sagt, wie viele es sind und in welcher Währung. Gebühren und
Steuern sind in keiner der beiden Summen. Ein- und Auslieferungen sind
eigens gezählt; ein Split und ein Übertrag zwischen zwei Depots kommen
nicht vor.

**M** zeigt die beiden Summen in einer Zeile und die Balken. **L** hat
die Summen als Kennzahlen mit Gebühren und Steuern, und mit den
Lieferungen, wenn es welche gab; eine Zeile über den Balken sagt neben dem
Schalter, worin die Achse zählt: in der Währung, in Tausend oder in
Millionen. Beträge stehen in ganzen Einheiten, ihr Tooltip hat sie auf den
Cent. **Zeile** und die volle Größe haben die Monate auch in einer Tabelle
auf den Cent, unter „Daten als Tabelle“: jeden mit einem Kauf oder
Verkauf, und eine Zeile sagt, wie viele fehlen. „Buchungen bearbeiten →“
führt zur Liste, in der eine Buchung korrigiert wird.

**Quelle:**

- `GET /api/v1/trading_activity`
- `GET /api/v1/views/:view_id/trading_activity`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-m-light.png 2x" src="/assets/widgets/trading_activity-m-light.png" alt="Handelsaktivität in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-l-light.png 2x" src="/assets/widgets/trading_activity-l-light.png" alt="Handelsaktivität in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/trading_activity-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/trading_activity-row-light.png 2x" src="/assets/widgets/trading_activity-row-light.png" alt="Handelsaktivität in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Snapshots

`snapshots` · Größen S, M

Das Datum des letzten Snapshots, wie viele es gibt und die echte TTWROR
seitdem: **S** beginnt mit der TTWROR seitdem, darunter Datum und Anzahl,
daneben ihre Tageslinie; **M** beginnt ebenso, nennt den Snapshot neben
dem Datum und setzt darunter in drei gleichen Spalten, was der
eingefrorene Bestand erzielt hat, die seitdem gebuchten Handelskosten und
wie viele Wertpapiere der Vergleich nicht bewerten konnte und auslässt.

**Quelle:**

- `GET /api/v1/snapshots`
- `GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshots-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshots-s-light.png 2x" src="/assets/widgets/snapshots-s-light.png" alt="Snapshots in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshots-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshots-m-light.png 2x" src="/assets/widgets/snapshots-m-light.png" alt="Snapshots in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

## Allokation und Drift

`allocation_drift` · Größen L

Jede Kategorie der obersten Ebene des Steuerungsbaums und Cash, die weiteste
Drift zuerst, gleich in welche Richtung: Ist- und Sollgewicht, die Drift, ab
±5 Pp fett, und in der Spalte „≈ zum Soll“ der Betrag, der die Lücke
schlösse, ohne Cent, der genaue im Tooltip — Rechnung zur Anzeige, nie ein
Auftrag. Unter jeder Zeile ist ein Balken das Ist, der Strich darauf das Soll
und der hellere Teil dazwischen die Drift. Die Notiz unter den Zeilen nennt
die eine Skala, die sie teilen, „Skala 0 bis 50 %“. Ohne aktiven Plan stehen
die Ist-Gewichte mit ihren Balken allein.

**Eine Kategorie öffnet sich an Ort und Stelle** (Sprint 43). Ein Name mit
„›“ hat etwas unter sich: Drücke ihn, und die Tabelle zeigt seine
Unterkategorien und die Wertpapiere, die direkt in ihm stehen, bis zur
letzten Ebene. Die Zeile über der Tabelle nennt die Kategorie mit ihrem
Ist-Gewicht und ihrem Soll und führt zurück, eine Ebene nach der anderen.

**Die Zeile eines Wertpapiers** nennt seinen Betrag zum Soll wie die einer
Kategorie und in einer Zeile darunter, wie viele Stücke das sind und worauf
sie beruhen: den Kurs eines Stücks und dessen Datum. „anteilig“ davor
kennzeichnet ein Wertpapier ohne eigenes Ziel: Sein Betrag ist sein Anteil,
nach Wert, an der Drift der Kategorie. Ohne Kurs sagt die Zeile „kein Kurs“,
ohne den Wechselkurs dazu „kein Wechselkurs“, und sie nennt keine Stücke.

**Eine Kategorie weit abseits des Ziels, die keine Zeile zeigt,** wird unter
der Tabelle genannt, ab ±5 pp, die weiteste zuerst, mit der Zahl der anderen:
„Hier nicht zu sehen, ab ±5 pp: Plattformen -9,0 pp · 2 weitere“.

**Ein Plan, dessen Ziele mehr als 100 % ergeben,** sagt das in der Warnung im
Fuß, „Σ Soll oberste Ebene 105,0 % – über 100 %“: Kein Portfolio kann ihn
erreichen.

**Eine Kachel zeichnet nur ganze Zeilen**, auf jeder Ebene: bis zu sechs
Kategorien oder vier Wertpapiere mit ihrer Zeile. Was sie auslässt, zählt
sie, „4 von 12 Zeilen“, und **Alle Zeilen anzeigen** daneben führt zur
[vollen Größe](#die-volle-größe), die alle zeichnet. Cash behält seine Zeile.
Welche Ebene offen ist, gehört der Seite: Es wird nie gespeichert, und eine
neu geöffnete Seite beginnt auf der obersten Ebene.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/allocation_drift-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/allocation_drift-l-light.png 2x" src="/assets/widgets/allocation_drift-l-light.png" alt="Allokation und Drift in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

## Bitcoin-Zyklus

`bitcoin_cycle` · Größen L, XL, Zeile

Der Bereich, den die gespeicherten Zyklen von den heutigen Ankern aus
ergeben, für das erste Wertpapier mit der Zyklus-Ansicht: der Tag im Zyklus
als Kennzahl, das Wertpapier und sein letztes bestätigtes Halving in der
Zeile und ein Bild der Schlusskurse seit diesem Halving auf logarithmischer
Achse, der letzte mit **heute** oder seinem Tag benannt, das nächste Halving
als gestrichelte Linie, eine Schätzung, und die Analog-Bänder des nächsten Tiefs
und des nächsten Tops als Kästen, ein Zeitraum mal eine Preisspanne. Jedes ist
benannt, wo es steht, ein Band mit beiden Enden seines Kurses, wo Platz dafür
ist; die Zeile über dem Bild nennt die Währung und ob sie in Tausend steht. Die
Kennzahlen sind der letzte Kurs, das **Tief
bisher** des laufenden Zyklus, sein Fall vom Top des Zyklus mit den Tagen
dazwischen und das nächste Halving, eine Schätzung; **L** hat die beiden des
Tiefs. Das Tief bisher steht erst mit dem nächsten Halving fest, und es zählt
auch, wenn es nach dem Zeitraum des Bands kam.

**L** und **XL** nennen jedes Band in Kürze: beide Enden seines Kurses und
seines Zeitraums, die Zahl der Zyklen dahinter und seinen Stand; das ⓘ nennt
jeden Weg in ein Band mit seinem eigenen n. **XL** gibt dem Bild die ganze
Breite; **L** hat es neben den Zahlen, in einem schmalen Widget darunter.

**Zeile** gibt dem Bild die ganze Breite und mehr Höhe. Darunter stehen die
beiden Bänder als Tabelle: **Kurs von** und **Kurs bis**, auf drei Stellen gerundet, der genaue Kurs im Tooltip,
**Zeit von** und **Zeit bis**, **Zyklen (n)**, die Zahl der Zyklen dahinter, und
der Stand. Ein Band fasst mehrere Wege zusammen, jeder mit eigenem n; die
Tabelle nennt das kleinste und das größte, und **Die Wege der Bänder** öffnet
jeden einzelnen. Auf einem Telefon dreht sich die Tabelle, je Band eine Spalte.

Sobald die gespeicherten Schlusskurse über den Zeitraum des nächsten Tiefs
hinausreichen, rechnet das nächste Top auch ab dem Tief bisher (Sprint 43).
Sein Stand trägt dann das Zeichen „vorläufig“, auch sein Name im Bild, wo er
Platz hat: Ein tieferer Schlusskurs verschiebt das Tief bisher
und mit ihm einen der Wege in dieses Band. Bis der Zeitraum des nächsten
Tiefs vorbei ist, und sobald das Halving das Tief festgelegt hat, steht das
Zeichen nicht da. Das Band des nächsten Tiefs bewegt sich mit dem Tief
bisher nicht. Keine Prognose, kein Kursziel.

**Quelle:**

- `GET /api/v1/securities/:security_id/cycles`
- `GET /api/v1/securities/:security_id/quotes`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-l-light.png 2x" src="/assets/widgets/bitcoin_cycle-l-light.png" alt="Bitcoin-Zyklus in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-xl-light.png 2x" src="/assets/widgets/bitcoin_cycle-xl-light.png" alt="Bitcoin-Zyklus in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/bitcoin_cycle-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/bitcoin_cycle-row-light.png 2x" src="/assets/widgets/bitcoin_cycle-row-light.png" alt="Bitcoin-Zyklus in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Verkaufsrückblick

`sale_review` · Größen L, Zeile

Die fünf zuletzt abgeschlossenen Trades, FIFO über alle Depots: jeder mit
seinem Verkaufstag und den Tagen, die er gehalten wurde, seinem Gewinn in EUR
und in Prozent und seiner Rendite pro Jahr (**p. a.**), die erst ab 365 Tagen
Haltedauer dasteht. Ein Trade führt zum Tab Trades seines Wertpapiers. Was
die Liste auslässt, steht als eine Zeile im Fuß: bei
**L** in kurzen Worten, die Anzahl je Grund in ihrem Tooltip und der ganze
Hinweis für einen Screenreader, der nennt, wo fehlende Wechselkurse
nachgeladen werden: unter Konten & Depots, „Wechselkurse“. **Zeile** zeichnet
dieselbe Liste über die ganze Breite, mit dem ganzen Hinweis im Fuß.

**Quelle:**

- `GET /api/v1/realized_gains`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_review-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_review-l-light.png 2x" src="/assets/widgets/sale_review-l-light.png" alt="Verkaufsrückblick in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_review-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_review-row-light.png 2x" src="/assets/widgets/sale_review-row-light.png" alt="Verkaufsrückblick in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Abstand zum Hoch

`distance_to_high` · Größen L, XL

Die gehaltenen Wertpapiere nach ihrem Abstand zum 52-Wochen-Hoch, die
am weitesten darunter zuerst. **L** neun Zeilen: jeder Name auf einer
Zeile (ganz in seinem Tooltip), der Abstand mit einem Balken ab null,
das 52-Wochen-Hoch und der größte Rückgang; ein Wertpapier ohne
52-Wochen-Hoch steht zuletzt, mit „—“. Der Fuß zählt den Rest und nennt
die Währung, wo jedes gelistete Hoch in einer ist: „26 weitere in der
Liste · Kurse in EUR“. **XL** acht Zeilen mit denselben Spalten, ihre
Balken länger. L lässt die Balken weg, wo sie den Namen den Platz nähmen.
Auf einer schmalen Kachel nimmt jede Zeile zwei Zeilen: der Name und der
Abstand, dann das Hoch und der Rückgang.

**Quelle:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/securities/:security_id/metrics`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/distance_to_high-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/distance_to_high-l-light.png 2x" src="/assets/widgets/distance_to_high-l-light.png" alt="Abstand zum Hoch in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/distance_to_high-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/distance_to_high-xl-light.png 2x" src="/assets/widgets/distance_to_high-xl-light.png" alt="Abstand zum Hoch in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

## Dips und Crashes

`crash_chart` · Größen L, XL, Zeile

Die Rückgänge des Crash-Benchmarks im Zeitraum, der neueste zuerst: ab 10 %
unter dem letzten Hoch ein Crash, ab 5 % ein Dip. Jeder sagt, wie er heißt,
wie tief er ging, wie lange er vom Hoch bis zum Tief und von dort zurück zum
alten Hoch brauchte, als zweiteiliger Balken auf einer Skala für die Liste,
und die Daten von Hoch, Tief und Erholung. Einer, der noch läuft, sagt das und
hat keine Erholung. Darüber, wie weit der Benchmark heute unter seinem Hoch
liegt, wie viele Rückgänge es gibt, der tiefste und der längste, und die
Schlusskurse als Verlauf, jeder Rückgang markiert; ein Druck auf einen
Rückgang markiert und benennt ihn dort. Einer ohne Namen heißt „Dip ab
03.2026“, und **Namen geben** öffnet sein Formular auf der Seite Risiko. Der
Schalter „Ab 5 % · Ab 10 %“ lässt die Dips weg. **Zeile** die neuesten fünf
über die ganze Breite, die älteren einen Druck entfernt; **L** und **XL** so
viele, wie ganz passen, und wie viele es noch sind. Auf einem Telefon
dasselbe, die drei Daten eines Rückgangs nebeneinander unter seinem Balken.

**Quelle:**

- `GET /api/v1/crashes`
- `GET /api/v1/securities/:security_id/quotes`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-l-light.png 2x" src="/assets/widgets/crash_chart-l-light.png" alt="Dips und Crashes in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-xl-light.png 2x" src="/assets/widgets/crash_chart-xl-light.png" alt="Dips und Crashes in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_chart-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_chart-row-light.png 2x" src="/assets/widgets/crash_chart-row-light.png" alt="Dips und Crashes in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Dips im Vergleich

`dips` · Größen L, XL

Die neuesten Rückgänge der Crash-Benchmark nebeneinander: eine Spalte je
Rückgang, eine Zeile je Wertpapier, die der Benchmark zuerst. „Gefallen“
zeigt die Kursrendite in EUR vom Hoch bis zum Tief eines Rückgangs,
„Erholt“ den Anstieg vom eigenen Tief des Wertpapiers über drei Monate und
darunter die Tage, bis sein alter Kurs zurück war, oder „noch nicht“. Die
letzte Spalte zählt, in wie vielen abgeschlossenen Rückgängen das
Wertpapier weniger fiel als die Benchmark oder vor ihr zurück war: „4 von
5“. Der Farbton einer Zelle folgt ihrer Zahl. Ein Spaltenkopf sortiert.
**XL** zeigt die sechs neuesten Rückgänge, **L** die drei neuesten; beide
zählen über dieselben sechs. Die Schalter: gefallen oder erholt, Rückgänge
ab 5 % oder ab 10 %, heute gehalten oder der ganze Katalog; ein L hat die
letzten beiden im ⋯-Menü. Auf dem Telefon hat der Name eines Wertpapiers
eine Zeile für sich, darunter seine Zahlen und seine Zählung, und die
Rückgänge stehen zu dritt unter einem Kopf: **Neuere** und **Ältere** oder
ein Wischen zur Seite blättern zu den anderen drei eines XL. Wie oft etwas in vergangenen Rückgängen zutraf, sagt
nichts über den nächsten; die Überlebensverzerrung steht hinter ⓘ.

**Quelle:**

- `GET /api/v1/crashes/comparison`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/dips-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/dips-l-light.png 2x" src="/assets/widgets/dips-l-light.png" alt="Dips im Vergleich in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/dips-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/dips-xl-light.png 2x" src="/assets/widgets/dips-xl-light.png" alt="Dips im Vergleich in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

## Allokation

`allocation` · Größen Zeile

Die Ist-Gewichte neben dem Soll-Plan: Baum oder Positionen, das Sunburst mit
seiner Legende (eine Tabelle der obersten Kategorien nach Größe, jede mit
Anteil und Betrag, und ihre Summe), die Drift-Tabelle (je
Kategorie Wert, Ist- und Sollgewicht und die Drift, eine Kategorie öffnet
ihre Wertpapiere), die Drift-Chips und die Wahl des Baums. Die Hinweise
neben einer Drift („Verkauf ≈ 3,20 Stück“) sind Rechnung zum Kurs der
Bewertung, nur zur Anzeige, nie ein Auftrag (ADR-0023). Die Bedienelemente
ändern nur dieses Widget, solange die Seite offen ist; gespeichert wird
nichts. Die Sollwerte werden auf der Seite Klassifikationen bearbeitet, die
die Plan-Zeile verlinkt. **Zeile** zeichnet den Abschnitt über die ganze
Breite; auf dem Handy zeigt er dasselbe, seine Tabellen als Zeilen.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/allocation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/allocation-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/allocation-row-light.png 2x" src="/assets/widgets/allocation-row-light.png" alt="Allokation in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

<!-- S32 W2 end -->

<!-- S32 W3 begin -->

## Vergleich gegen einen Snapshot

`snapshot_comparison` · Größen Zeile

Der Vergleich mit einem eingefrorenen Snapshot (ADR-0027): die echte
TTWROR seit dem Stichtag gegen das Halten der eingefrorenen Bestände, die
Rendite vor Transaktionskosten und die Kosten seither und ob sie wieder
verdient sind (nur wenn Trades etwas kosteten), die ausgelassenen
Positionen, beide Verläufe als Diagramm mit seiner Tabelle und was der
eingefrorene Bestand am Stichtag wert war und heute ist. Die Zahlen stehen
in gleichen Spalten, auf dem Handy zwei mal zwei. Er vergleicht den neuesten Snapshot, bis ein
Name in der „Snapshot-Liste“ einen anderen wählt; der Fuß nennt den
Snapshot, seinen Umfang und sein Datum. **Zeile** zeichnet den Abschnitt
über die ganze Breite; auf dem Handy zeigt er dasselbe, seine Tabelle als
Zeilen.

**Quelle:**

- `GET /api/v1/snapshots`
- `GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshot_comparison-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshot_comparison-row-light.png 2x" src="/assets/widgets/snapshot_comparison-row-light.png" alt="Vergleich gegen einen Snapshot in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Snapshot-Liste

`snapshot_list` · Größen Zeile

Jeder Snapshot, der neueste Stichtag zuerst, mit Umfang und Stichtag; der
verglichene ist „Im Vergleich“ markiert, und ein Name wählt den, den das
Dashboard vergleicht, solange die Seite offen ist, gespeichert wird nichts.
Angelegt und gelöscht wird ein Snapshot auf der Seite Snapshots: **Neuer
Snapshot →** im Fuß öffnet sie mit diesem Formular offen und seinem ersten
Feld im Fokus.

**Quelle:**

- `GET /api/v1/snapshots`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/snapshot_list-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/snapshot_list-row-light.png 2x" src="/assets/widgets/snapshot_list-row-light.png" alt="Snapshot-Liste in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

<!-- S32 W3 end -->

<!-- S32 W4 begin -->

## Eigene Regeln

`own_rules` · Größen Zeile

Ihre eigenen Regeln und ihre Befunde für die Ansicht
des Widgets: verletzte und unbestimmte zuerst, jede mit dem gemessenen Wert
und ihrer Grenze in zwei Spalten und als Balken mit Strich; die Zählung
steht oben;
geplante Regeln, die beendeten hinter einer Aufklappung. Ein Befund sagt,
auf welcher Seite der Linie eine Zahl liegt, nicht was zu tun ist. Regeln
werden im Dialog der Seite Risiko angelegt und geändert: **Regeln bearbeiten
→** führt dorthin.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/policy_findings`
- `GET /api/v1/portfolios/:portfolio_id/policy_rules`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/own_rules-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/own_rules-row-light.png 2x" src="/assets/widgets/own_rules-row-light.png" alt="Eigene Regeln in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Risiko-Kennzahlen

`key_figures` · Größen M, Zeile

Die Risiko-Kennzahlen über ein Jahr: die
annualisierte Volatilität, der größte Rückgang mit seinen Daten, die
risikobereinigte Rendite und die höchste Korrelation der größten
Positionen; unter ihrem Minimum sagt eine Kennzahl, was sie hatte und
brauchte, nie eine Zahl. **M** die Volatilität als Zahl, ihre Grundlage in
der Zeile („Volatilität p. a. · tägliche Renditen · 1J“), und darunter
nebeneinander den größten Rückgang und die risikobereinigte Rendite;
**Zeile** alle vier mit der Basis-Zeile.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/key_figures-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/key_figures-m-light.png 2x" src="/assets/widgets/key_figures-m-light.png" alt="Risiko-Kennzahlen in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/key_figures-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/key_figures-row-light.png 2x" src="/assets/widgets/key_figures-row-light.png" alt="Risiko-Kennzahlen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Crashes

`crash_section` · Größen Zeile

Der ganze Abschnitt „Crashes“ der Seite Risiko: das Fenster (das
neueste, bis Sie ein anderes wählen), die Liste — Verlierer, Gewinner oder
Erholer — und die Wertpapiere, im Depot oder der ganze Katalog, die
Fenster-Zeile und die Rangliste, jede wie die Ranglisten-Lesung sie
liefert. Das Fenster ist die eine Wahl im Widget; die Liste und die
Wertpapiere stehen im ⋯-Menü, und der Kopf der Liste nennt sie: „Verlierer
im Depot“. Ihre Wahl bleibt im Widget, solange die Seite offen ist. Der
Crash-Benchmark und die Fenster werden auf der Seite Risiko gesetzt,
verlinkt.
„Dips im Vergleich“ (`dips`) ist sein kompakter Verwandter.

**Quelle:**

- `GET /api/v1/crashes`
- `GET /api/v1/crashes/:key/rankings`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/crash_section-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/crash_section-row-light.png 2x" src="/assets/widgets/crash_section-row-light.png" alt="Crashes in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Größte Einzelpositionen

`top_holdings` · Größen Zeile

Die größten Einzelwerte der Linse auf der steuerbaren Basis: jeder mit
Anlageklasse, Wert und Gewicht, das Gewicht als Balken mit einem Strich an
der allgemeinen Schwelle, über oder unter der er liegt — allgemeine
Schwellen, nicht Ihre eigenen Regeln.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/top_holdings-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/top_holdings-row-light.png 2x" src="/assets/widgets/top_holdings-row-light.png" alt="Größte Einzelpositionen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Klumpenrisiko

`concentration` · Größen S, Zeile

Der Herfindahl-Index der Gewichte der Einzelwerte, 0 bis 10.000, mit
seinem Band (tief, mäßig, konzentriert) auf seiner Skala. **S** die
Zahl, ihr Band und die Skala; **Zeile** mit der Skalen-Zeile.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/concentration-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/concentration-s-light.png 2x" src="/assets/widgets/concentration-s-light.png" alt="Klumpenrisiko in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/concentration-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/concentration-row-light.png 2x" src="/assets/widgets/concentration-row-light.png" alt="Klumpenrisiko in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Anlageklassen-Obergrenzen

`asset_class_limits` · Größen Zeile

Die Obergrenzen je Anlageklasse — der Bildschirm setzt keine, also gibt
es nichts zu überschreiten: Obergrenzen werden je Anfrage über die API
gesetzt, und eine eigene Grenze ist eine Regel, zu der **Regeln bearbeiten
→** führt — und die Korrelationen der größten Positionen hinter einer
Aufklappung.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/risk`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/asset_class_limits-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/asset_class_limits-row-light.png 2x" src="/assets/widgets/asset_class_limits-row-light.png" alt="Anlageklassen-Obergrenzen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

<!-- S32 W4 end -->

## Kennzahlen

`wealth_key_figures` · Größen S, M, Zeile

Woraus das Vermögen besteht und was der Zeitraum daraus gemacht hat. Jede
Größe zeichnet einen Balken: ein Teil je Anlageklasse, die größte zuerst,
und am Ende das Cash, jeder in der Farbe, die seine Klasse in „Allokation“
hat, mit einer Legende der Anteile darunter (Sprint 43).

- **S** zeichnet den Balken und seine Legende: vier Klassen, oder die drei
  größten und eine Zeile für die übrigen zusammen, und das Cash.
- **M** nennt bis zu sieben Klassen, oder sechs und den Rest, und darunter
  nebeneinander Ergebnis, TTWROR und IRR des Zeitraums.
- **Zeile** zeigt den Gesamtwert inkl. Cash, darunter Ergebnis, TTWROR und
  IRR des Zeitraums und den Weg vom Anfang bis heute als kleinen Wasserfall:
  Anfang + Nettoflüsse + Ergebnis = heute, dann der Multiplikator. Daneben,
  auf dem Telefon darunter, steht der Balken über einer Tabelle jeder Klasse
  mit Betrag und Anteil, den Wertpapieren als Summe und dem Cash; darunter
  die Cashquote, die nur das verfügbare Cash zählt (Sprint 46).

**Eine Zeile.** Im Menü ⋯ nimmt eine Zeile auch die Form „Eine Zeile“ an: den
Gesamtwert inkl. Cash, die Cashquote und die TTWROR des Zeitraums, dazu den
Weg zu allen Kennzahlen unter Bestände. „Ansicht merken“ im selben Menü
speichert die Form. Mit ihr beginnt das Dashboard „Allokation & Ziele“, dessen
Klassen die Allokation ohnehin zeigt, und sie ersetzt das Widget
„Kennzahlen-Zeile“ (`summary_line`, bis Sprint 46).

Beträge stehen ohne Cent, der genaue ist der Tooltip des Betrags. Bei einem
abgelaufenen Zeitraum endet der Wasserfall an dessen letztem Tag, mit dem
Datum benannt, und wird nicht mit dem heutigen Gesamtwert verglichen. Seine
Zahlen sind die der Wertentwicklung selbst auf den Cent; wo die gerundeten
Cents nicht aufgehen, steht die Differenz darunter, nie in eine Zahl
verschoben.

S und M nennen den Gesamtwert nicht: Das tut „Gesamtwert“. Ein Anteil ist ein
Teil des Gesamtwerts inkl. Cash. Wertpapiere ohne Anlageklasse sind der Teil
„Ohne Anlageklasse“; Positionen ohne Wert stecken in keinem Anteil, und der
Fuß zählt sie als Warnung. Ein Teil unter null, ein überzogenes Konto zum
Beispiel, hat seine Zeile in der Legende und keinen Teil im Balken, und wo
der Gesamtwert nicht über null liegt, stehen keine Anteile.

**Quelle:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/views/:view_id/performance`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-s-light.png 2x" src="/assets/widgets/wealth_key_figures-s-light.png" alt="Kennzahlen in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-m-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-m-light.png 2x" src="/assets/widgets/wealth_key_figures-m-light.png" alt="Kennzahlen in M" loading="lazy">
</picture>
<figcaption>M</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/wealth_key_figures-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/wealth_key_figures-row-light.png 2x" src="/assets/widgets/wealth_key_figures-row-light.png" alt="Kennzahlen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Datenhinweise

`data_notes` · Größen Zeile

Warum eine Summe von dem abweichen kann,
was erwartet wird — Positionen ohne Kurs oder Wechselkurs, zum
Handelspreis oder zu einem alten Kurs, Cash ohne Wechselkurs, negative
Bestände,
Anleihen auf zwei Skalen, Kurse, die ihren Buchungen widersprechen,
Buchungen vor 1970. Steht nur, solange ein Hinweis besteht; ein fehlender
Wechselkurs führt zu **Wechselkurse** unter Konten & Depots, wo er geholt
wird. Nur **Zeile**.

**Quelle:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`
- `GET /api/v1/performance`
- `GET /api/v1/holdings/negative`
- `GET /api/v1/securities`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/data_notes-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/data_notes-row-light.png 2x" src="/assets/widgets/data_notes-row-light.png" alt="Datenhinweise in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Beitrag je Position

`contribution` · Größen L, XL, Zeile

Welche Position wie viel zum Ergebnis des Zeitraums beigetragen hat
(Endwert − Anfangswert − Flüsse + Erträge − Kosten). **Zeile** ist die ganze
Liste: die zehn größten, erst der Beitrag und dann, woraus er besteht, „Alle
anzeigen“, der keiner Position zugeordnete Rest und die Summe, die das
Ergebnis des Zeitraums ist. Sie ist eine Tabelle, wo ihre Spalten passen,
frühestens ab einer Kachel von 600 px; auf einer schmaleren und auf dem
Telefon ist eine Position ihr Name und ihr Beitrag, und **ein Tipp darauf
öffnet den Rest**. **L** zeigt das Ergebnis des Zeitraums als Zahl, darunter
„Ergebnis der Periode · Summe aller Beiträge“, und die sechs größten
Beiträge mit ihrem Balken, eine Zeile zählt den Rest; **XL** die acht
größten in zwei Spalten, mit Anfangs- und Endwert. Beträge stehen ohne
Cent; der genaue steht im Hinweis des Betrags und im geöffneten Eintrag.

**Quelle:**

- `GET /api/v1/performance/contribution`
- `GET /api/v1/views/:view_id/performance/contribution`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-l-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-l-light.png 2x" src="/assets/widgets/contribution-l-light.png" alt="Beitrag je Position in L" loading="lazy">
</picture>
<figcaption>L</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-xl-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-xl-light.png 2x" src="/assets/widgets/contribution-xl-light.png" alt="Beitrag je Position in XL" loading="lazy">
</picture>
<figcaption>XL</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/contribution-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/contribution-row-light.png 2x" src="/assets/widgets/contribution-row-light.png" alt="Beitrag je Position in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Positionen

`positions` · Größen Zeile

Jede Position, eine je Depot und Wertpapier, die größte zuerst: ihr Wert in
der Basiswährung, wie die Summe ihn zählt, ihr Anteil, dann die Stückzahl und
das Ergebnis. Die Spaltenauswahl fügt die übrigen Felder der
Bestandsprojektion hinzu; die einmal gewählten Spalten gelten für jedes
Dashboard. Sie ist eine Tabelle, wo ihre Spalten passen, frühestens ab einer
Kachel von 600 px; auf einer schmaleren und auf dem Telefon ist eine Position
ihr Name und ihr Wert, und **ein Tipp darauf öffnet den Rest**. Nur **Zeile**.

**Quelle:**

- `GET /api/v1/portfolios/:portfolio_id/holdings`
- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/positions-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/positions-row-light.png 2x" src="/assets/widgets/positions-row-light.png" alt="Positionen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Verrechnungskonten

`cash_accounts` · Größen S, Zeile

Jedes Verrechnungskonto der Ansicht mit seinem Saldo in seiner eigenen
Währung; eine Reserve oder ein Kreditrahmen gedämpft, außerhalb der
Cashquote. Salden setzen bleibt bei Konten & Depots, verlinkt. **S**
zeichnet das Cash der Bewertung, jedes bewertete Konto samt Reserven und
Kreditrahmen, und je eine Zeile für die Zahl der bewerteten Konten, die es
summiert, und für die Cashquote (die nur den verfügbaren Teil zählt);
**Zeile** die Tabelle, ihr Kopf nennt die Währung, wo jedes Konto in einer
ist.

**Quelle:**

- `GET /api/v1/valuation`
- `GET /api/v1/views/:view_id/valuation`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/cash_accounts-s-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/cash_accounts-s-light.png 2x" src="/assets/widgets/cash_accounts-s-light.png" alt="Verrechnungskonten in S" loading="lazy">
</picture>
<figcaption>S</figcaption>
</figure>

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/cash_accounts-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/cash_accounts-row-light.png 2x" src="/assets/widgets/cash_accounts-row-light.png" alt="Verrechnungskonten in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

<!-- S42 begin -->

## Steuerfreier Verkaufsspielraum

`tax_budget` · Größen Zeile

Der Abschnitt der Seite Steuern zum Spielraum: wie viel Gewinn sich in
diesem Steuerjahr steuerfrei realisieren ließe, gelesen aus den erfassten
Abrechnungen einer steuerpflichtigen Person und eines Steuerjahrs — der
Spielraum als Messbalken mit dem verbrauchten Teil des
Freistellungsauftrags, dem Stand und den Instituten, die er umfasst, und
daneben seine Zusammensetzung: die Verlustverrechnungstöpfe Aktien und
Sonstige, der verbleibende Freistellungsauftrag, der Spielraum und der
gesetzliche Höchstbetrag. Er ist aus der Abrechnung einer Bank erfasst, nicht
abgeleitet, und er ist eine Zahl mit ihren Bestandteilen, keine
Empfehlung zu verkaufen. **Die steuerpflichtige Person und das Steuerjahr
sind die eigenen Schalter des Widgets** in seinem Kopf: es öffnet, wo die
Seite Steuern öffnet (die erste Person mit einer Abrechnung und das
Vorjahr), eine Wahl gilt, solange die Seite offen ist, und wird nie
gespeichert, und der Fuß nennt Jahr und Person. Es nimmt weder Zeitraum
noch Ansicht. Ein veralteter Spielraum sagt es in einem Hinweis, dessen
**Neue Abrechnung erfassen →** die Seite Steuern mit dem
Abrechnungsformular offen öffnet. Nur **Zeile**; auf einem Telefon steht
der Messbalken über seiner Zusammensetzung.

**Quelle:**

- `GET /api/v1/tax/trim_budget`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/tax_budget-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/tax_budget-row-light.png 2x" src="/assets/widgets/tax_budget-row-light.png" alt="Steuerfreier Verkaufsspielraum in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Erfasste Abrechnungen

`tax_statements` · Größen Zeile

Die Abrechnungen, die für die Person und das Steuerjahr erfasst sind, die
seine eigenen Schalter wählen, wie bei „Steuerfreier Verkaufsspielraum“,
der neueste Stichtag zuerst: das Institut, der Verlusttopf Aktien und der
für den Rest, die Quellensteuer und der genutzte Freibetrag, alle auf den
Cent mit dem Vorzeichen, das die Abrechnung druckt, und der Stichtag. Eine
Abrechnung klappt ihre übrigen Zahlen auf, den eigenen Spielraum des
Instituts, das Steuerjahr und die Quelle; was nicht aufgeht, steht als
Hinweis unter ihr, ob aufgeklappt oder nicht. **Abrechnung erfassen →**
und **Freistellungsauftrag hinterlegen →** unter seinem Kopf öffnen die
Seite Steuern mit diesem Formular offen, für dieselbe Person und dasselbe
Jahr; **Abrechnungen bearbeiten →** im Fuß führt zur Seite Steuern, wo
eine Abrechnung korrigiert und gelöscht wird und die hinterlegten
Freistellungsaufträge stehen. Es nimmt weder Zeitraum noch Ansicht. Nur
**Zeile**; auf einem Telefon ist eine Abrechnung ihr Institut und der
Verlusttopf Aktien und klappt den Rest auf.

**Quelle:**

- `GET /api/v1/tax/statement_snapshots`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/tax_statements-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/tax_statements-row-light.png 2x" src="/assets/widgets/tax_statements-row-light.png" alt="Erfasste Abrechnungen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Kalibrierung

`prediction_calibration` · Größen Zeile

Wie die erfassten Prognosen abgeschnitten haben, über alle Wertpapiere:
der Brier-Score mit seinem Standardfehler, die Schärfe, die Trefferquote
mit ihrem Standardfehler, darunter die mittlere angegebene
Wahrscheinlichkeit, und wie viele aufgelöst sind; dann die Bänder nach
angegebener Wahrscheinlichkeit und ein Eintrag je Urheber und Modell, der
seine Standardfehler aufklappt. Sein ⓘ sagt, was jede Zahl ist und woran
sie gemessen wird, auch die Referenz „immer 50 %“; die Zeile unter den
Zahlen nennt die Grundlage. **Urheber** und **Modell** sind die eigenen
Filter des Widgets, gültig, solange die Seite offen ist, und nie
gespeichert. Eine Prognose gehört zu keiner Ansicht, und der Bericht liest
keinen Zeitraum, wie der Fuß sagt. Ein Score sagt, wie Aussagen
abgeschnitten haben, nicht, welcher zu folgen ist. Nur **Zeile**; auf
einem Telefon stehen die vier Zahlen zu zweit nebeneinander, und ein Band
und ein Modell sind je eine Zahl, die den Rest aufklappt. Das Bild zeigt
Striche: der Review-Seed hält zwei offene Prognosen und keine aufgelöste.

**Quelle:**

- `GET /api/v1/predictions/calibration`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/prediction_calibration-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/prediction_calibration-row-light.png 2x" src="/assets/widgets/prediction_calibration-row-light.png" alt="Kalibrierung in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Alle Prognosen

`prediction_list` · Größen Zeile

Jede Prognose, die neueste zuerst: das Wertpapier (ein Link zu seinem Tab
Prognosen), darunter die Aussage und ihr Urheber, die Wahrscheinlichkeit,
der Stand, die Überrendite in Prozentpunkten, sobald sie aufgelöst ist,
und der Tag, an dem sie abgegeben wurde. Die Liste öffnet mit ihren
neuesten hundert; **Weitere 100 laden** fügt die nächsten an. Die
Stand-Chips zählen Alle, Offen, Fällig, Aufgelöst und Nicht aufgelöst;
**Urheber** und **Modell** grenzen die Liste ein wie auf der Seite
Prognosen. Alle drei sind die eigenen Filter des Widgets, gültig, solange
die Seite offen ist, und nie gespeichert. Es nimmt weder Zeitraum noch
Ansicht. Nur **Zeile**; auf einem Telefon stehen die Filter hinter einer
Schaltfläche, die sagt, wie viele gesetzt sind, und jede Prognose ist ihr
Wertpapier, ihre Aussage und ihre Wahrscheinlichkeit und klappt den Rest
auf.

**Quelle:**

- `GET /api/v1/predictions`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/prediction_list-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/prediction_list-row-light.png 2x" src="/assets/widgets/prediction_list-row-light.png" alt="Alle Prognosen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

<!-- S42 end -->

## Erträge

`income` · Größen Zeile

Jede Dividende und jede Zinszahlung aller Portfolios, eine Zeile je Jahr,
das neueste zuerst: Dividenden, Zinsen und ihre Summe, vor einbehaltener
Steuer. Auf einem Telefon ist ein Jahr nur seine Summe. Die Beträge stehen
ohne Cent; ein aufgeklapptes Jahr zeigt sie auf den Cent. **Ein Jahr
klappt seine zwölf Monate auf**; ein Monat ohne Zahlung zeigt einen
Strich, keine Null. Der Chart zeichnet dieselben Zeilen, Dividenden und
Zinsen als einen Balken je Jahr, und die Monate, solange ein Jahr
aufgeklappt ist. Unter den Jahren steht eine Liste dessen, was jedes
Wertpapier über alle Jahre gezahlt hat, das mit der höchsten Summe zuerst:
Brutto, einbehaltene Steuer, Netto, die Zahl der Zahlungen und der Tag der
letzten, zehn Zeilen, dann **Alle anzeigen**. Ein Wertpapier, das in einer
anderen Währung gezahlt hat, klappt auf, was es in jeder gezahlt hat. Die
Beträge stehen in der Basiswährung, umgerechnet zum gespeicherten Kurs am
Tag der Zahlung oder dem letzten davor. Eine Zahlung ohne einen solchen
Kurs steht in keiner Zahl; der Fuß nennt sie, und **Wechselkurse nachladen
→** führt dorthin, wo Kurse geholt werden. Es nimmt weder Zeitraum noch
Ansicht: Jedes Jahr steht da, wie der Fuß sagt. Nur **Zeile**; auf einem
Telefon steht der Chart über den Jahren, und ein Wertpapier ist sein Name
und sein Brutto und klappt den Rest auf.

**Quelle:**

- `GET /api/v1/income`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/income-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/income-row-light.png 2x" src="/assets/widgets/income-row-light.png" alt="Erträge in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Ein- & Auszahlungen

`external_flows` · Größen Zeile

Was in die Portfolios eingezahlt und aus ihnen entnommen wurde, eine Zeile
je Jahr: Einzahlungen, Auszahlungen und das Netto aus beiden. Nur Geld:
Ein- und ausgelieferte Wertpapiere stehen in keinem von beiden, und eine
Umbuchung zwischen zwei eigenen Konten ist keines von beiden. Im Chart
steigen Einzahlungen von der Nulllinie auf, Auszahlungen fallen darunter,
und eine Marke zeigt das Netto. Auf einem Telefon behält ein Jahr seine
drei Zahlen. **Ein Jahr klappt seine zwölf Monate auf.** Beträge, fehlende
Kurse, Zeitraum und Ansicht sind wie bei „Erträge“. Nur **Zeile**; auf
einem Telefon steht der Chart über den Jahren.

**Quelle:**

- `GET /api/v1/external_flows`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/external_flows-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/external_flows-row-light.png 2x" src="/assets/widgets/external_flows-row-light.png" alt="Ein- & Auszahlungen in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Kosten

`costs` · Größen Zeile

Die Gebühren und Steuern in jeder Buchung und die eigenen Gebühren- und
Steuerbuchungen, eine Zeile je Jahr: Gebühren, Steuern und ihre Summe.
Eine Steuererstattung ist von den Steuern abgezogen, ein Monat kann also
unter null liegen. Auf einem Telefon behält ein Jahr seine drei Zahlen.
**Ein Jahr klappt seine zwölf Monate auf.** Beträge, fehlende Kurse,
Zeitraum und Ansicht sind wie bei „Erträge“. Nur **Zeile**; auf einem
Telefon steht der Chart über den Jahren.

**Quelle:**

- `GET /api/v1/costs`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/costs-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/costs-row-light.png 2x" src="/assets/widgets/costs-row-light.png" alt="Kosten in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Trades

`realized_gains` · Größen Zeile

Was die abgeschlossenen Trades aller Depots ergeben haben: die realisierte
Summe, die Trefferquote mit der Zahl der Trades, über die sie geht, und
die durchschnittliche Haltedauer; das realisierte Ergebnis je Jahr, wobei
**ein Jahr seine zwölf Monate aufklappt**; und die Trades, der neueste
zuerst, je mit Verkaufstag, Gewinn in der Basiswährung und in Prozent,
Rendite pro Jahr und Tagen. **Ein Druck auf einen Trade öffnet ihn**:
Kauftag, Stückzahl, Einstand und Erlös in der Währung des Trades und der
Link auf den Tab Trades des Wertpapiers. Eine Rendite pro Jahr steht erst
ab 365 Tagen Haltedauer da, sonst ein Strich mit seinem Grund. Zehn
Trades, dann **Alle anzeigen**. Ein Verkauf, den
kein Kurs umrechnet, steht in keiner Zahl, und der Fuß nennt sein
Wertpapier und den Grund; **Wechselkurse nachladen →** steht dort nur, wo
ein Kurs hilft. Eine Stückzahl, die ohne zugeordneten Kauf verkauft wurde,
ist darüber benannt. Es nimmt weder Zeitraum noch Ansicht. Nur **Zeile**;
auf einem Telefon ist ein Trade sein Name und sein Gewinn, bis er
geöffnet wird. Die fünf neuesten Trades allein sind der „Verkaufsrückblick“.

**Quelle:**

- `GET /api/v1/realized_gains`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/realized_gains-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/realized_gains-row-light.png 2x" src="/assets/widgets/realized_gains-row-light.png" alt="Trades in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>

## Nach dem Verkauf

`sale_hindsight` · Größen Zeile

Wie sich jedes verkaufte Wertpapier nach seinem Verkauf bewegt hat, ein
Eintrag je Verkauf aller Portfolios, der neueste zuerst: die Bewegung nach 1,
3 und 12 Monaten und bis heute und der Verkaufstag.
**Womit die Bewegungen verglichen werden, wählt das Widget selbst**: mit
nichts, mit einem festen Zins pro Jahr, mit einem Wertpapier oder mit dem
Anschlusskauf, also den Käufen, in die das Geld ging. Unter einem
Vergleich ist jede Spanne die Differenz, bei zwei Renditen in Prozentpunkten
(Pp), und jeder Betrag steht in EUR. **Ein Druck auf einen Verkauf öffnet
ihn**: die Stückzahl, den gebuchten Preis, den Schlusskurs, mit dem er
beginnt, und die beiden Bewegungen hinter jeder Differenz.
Die Wahl gilt, solange die Seite offen ist, wird nie gespeichert und steht
nicht in der Adresse, und zwei Widgets nebeneinander können mit zweierlei
vergleichen. Es öffnet mit dem ersten als Benchmark markierten Wertpapier
oder ohne Vergleich. Zehn Verkäufe, dann **Alle anzeigen**. Eine noch nicht
beendete Spanne ist ein Strich, und der geöffnete Verkauf sagt, bis wann sie
läuft; ohne Kurs am Tag des Verkaufs oder in den 7 Tagen davor sagt er
stattdessen „kein Startkurs“. Keine Summe
und keine Rangliste: Eine Bewegung nach einem Verkauf ist eine Zahl, kein
Urteil. Es nimmt weder Zeitraum noch Ansicht. Nur **Zeile**; auf einem
Telefon ist ein Verkauf sein Name und die Bewegung nach 3 Monaten, bis er
geöffnet wird.

**Quelle:**

- `GET /api/v1/sales/hindsight`

<figure class="widget-gallery">
<picture>
<source srcset="/assets/widgets/sale_hindsight-row-dark.png 2x" media="(prefers-color-scheme: dark)">
<img srcset="/assets/widgets/sale_hindsight-row-light.png 2x" src="/assets/widgets/sale_hindsight-row-light.png" alt="Nach dem Verkauf in Zeile" loading="lazy">
</picture>
<figcaption>Zeile</figcaption>
</figure>
