---
layout: docs
title: Prognosen
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Prognosen."
lang: de
lang_en: /handbook/predictions.html
lang_de: /de/handbook/predictions.html
kind: lookup
order: 17
---

## Was du hier siehst

Die Seite **Prognosen** zeigt, wie gut die festgehaltenen
Prognosen — die deines Agenten und deine eigenen — getroffen haben, über
alle Wertpapiere und unabhängig von der aktiven Ansicht. Er misst, wie viel
Gewicht eine Aussage verdient; er empfiehlt nichts. Festgehalten werden
Prognosen über die API oder MCP, nicht auf dieser Seite.

Chips oben schränken die ganze Seite nach Urheber und Modell ein.
**Kalibrierung** nennt den Brier-Score neben der Referenz 0,25, die Schärfe
und die Trefferquote neben der mittleren angegebenen Wahrscheinlichkeit.
**Nach Wahrscheinlichkeit** teilt die Aussagen in fünf Bänder, **Nach
Urheber und Modell** stellt Operator, Agent und jedes Modell nebeneinander,
und **Alle Prognosen** listet jede Aussage, die neueste zuerst, mit Chips
für ihren Stand.

Das Dashboard **Prognosen**, im Menü unter Dashboards, zeigt die
Kalibrierung und die Liste als zwei Widgets, jedes mit
seinen eigenen Filtern. Diese Seite bleibt, damit ein Link auf einen
gefilterten Bericht weiter funktioniert.

{% include screenshot.html name="lookup-predictions" alt="Der Reiter Prognosen mit den Chips für Urheber und Modell über den Zahlen der Kalibrierung und der Liste aller Prognosen." caption="Der Brier-Score steht neben der Referenz 0,25; niedriger ist besser." %}

## Was du tun kannst

- [Den Bericht auf einen Urheber oder ein Modell einschränken](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Ablesen, wie gut die Aussagen kalibriert sind](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Die Aussagen Band für Band nach angegebener Wahrscheinlichkeit vergleichen](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Operator, Agent und jedes Modell vergleichen](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Die offenen Prognosen finden, deren Auflösungstag gekommen ist](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Das Wertpapier einer Prognose in seinem Reiter Prognosen öffnen](#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben)
- [Kalibrierung und Liste auf dem Dashboard Prognosen behalten](#das-dashboard-prognosen-und-die-adresse-der-seite)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Prognosen (wie die festgehaltenen Aussagen getroffen haben)

Die Seite **Prognosen** (`/predictions`) ist der
Kalibrierungsbericht aus ADR-0055: wie gut die festgehaltenen Prognosen —
die des Agenten und Ihre eigenen — getroffen haben, **über alle
Wertpapiere und unabhängig von der aktiven Ansicht**, was die Kopfzeile
sagt. Er misst, wie viel Gewicht eine Aussage verdient; er empfiehlt
nichts.

- **Urheber und Modell** als Chips oben schränken die ganze Seite ein:
  *Alle*, *Operator* oder *Agent*, und jedes Modell, das ein Agent genannt
  hat (ein zweiter Klick auf ein Modell hebt es auf). Die Filter stehen in
  der Adresse, ein gefilterter Bericht lässt sich also verlinken:
  `/predictions?author=agent&model=…`.
- **Kalibrierung**, mit der Zahl der aufgelösten, offenen und nicht
  aufgelösten Prognosen: der **Brier-Score** mit seinem Standardfehler
  (niedriger ist besser; „immer 50 %“ ergibt 0,25), die **Schärfe** (wie
  weit von 50 % die Aussagen angegeben sind: wer immer 50 % sagt, ist
  perfekt kalibriert und sagt nichts), die **Trefferquote** mit ihrem
  Standardfehler und darunter die mittlere angegebene Wahrscheinlichkeit,
  der eine kalibrierte Quote entspricht, und die Zahl der aufgelösten.
  Offene und nicht aufgelöste Prognosen zählen in keinem Score; sie werden
  gezählt. Das **ⓘ** nennt jede Formel und sagt, woran jede Zahl gemessen
  wird.
- **Nach Wahrscheinlichkeit**, die fünf Bänder 0,50–0,59 bis 0,90–0,99.
  Ein Band zeigt seine Trefferquote erst ab **20 aufgelösten Prognosen
  darin**; bis eines sie erreicht, sagt ein Satz warum, die Bänder zeigen
  ihre Zahl an Prognosen und deren mittlere angegebene Wahrscheinlichkeit,
  und der Brier-Score mit seinem Standardfehler trägt die Aussage. Das
  bleibt lange so: Es ist die ehrliche Antwort einer kleinen Stichprobe.
- **Nach Urheber und Modell**: dieselben Zahlen für den Operator, den
  Agenten über alle Modelle und jedes Modell, sodass ein Modellwechsel
  sichtbar wird. Ein Eintrag klappt die Standardfehler seines Brier-Scores
  und seiner Trefferquote auf.
- **Alle Prognosen** über alle Wertpapiere, die neueste zuerst: das
  Wertpapier (ein Link in seinen Tab Prognosen), darunter die Aussage und
  ihr Urheber, bei einer nicht aufgelösten auch der Grund, die
  Wahrscheinlichkeit, der Stand, die Überrendite, sobald aufgelöst, und
  der Tag der Abgabe. Die Chips *Alle*, *Offen*, *Fällig*, *Aufgelöst* und
  *Nicht aufgelöst* tragen ihre Zahl; **Fällig** zeigt die offenen
  Prognosen, deren Auflösungstag gekommen ist, die Abfrage `due_before`
  der API. Die Liste öffnet mit ihren neuesten hundert (seit Sprint 45,
  Issue #1505). Unter einer längeren Liste steht, wie viel davon zu sehen
  ist, *100 von 1.302 Prognosen*, gezählt für die gedrückten Chips, mit
  der Schaltfläche **Weitere 100 laden**. Auf dem Telefon ist eine
  Prognose ihr Wertpapier, ihre Aussage und ihre Wahrscheinlichkeit und
  klappt den Rest auf; auf einem Dashboard stehen die Chips hinter der
  Schaltfläche **Filter**, die sagt, wie viele gesetzt sind.

Die Seite öffnet sofort und liest die Prognosen neben ihrem Rahmen, jede
einmal aufgelöst für beide Abschnitte. Nach einem Druck auf einen anderen
Urheber oder ein anderes Modell bleiben die Zahlen des vorigen Filters
stehen, als solche markiert, bis die neuen gelesen sind.

Derselbe Bericht ist `GET /api/v1/predictions/calibration` (mit
`author`, `model`, `from` und `to`) und das MCP-Werkzeug
`portfolixir.predictions.calibration`; die Liste ist
`GET /api/v1/predictions` und `portfolixir.predictions.list`. Die Seite
zeigt die Zahlen, die diese Lesezugriffe antworten.

### Das Dashboard Prognosen, und die Adresse der Seite

Das Start-Dashboard **Prognosen** (`predictions`) ist der Weg aus dem Menü
(Sprint 42), und die erste Zeile dieser Seite führt dorthin zurück. Solange
keine Buchung erfasst ist, zeigt ein Dashboard nur die ersten Schritte, und
die nennen diese Seite. Der erste Start der Version
speichert es einmal, nach „Steuern“ in der Menügruppe Dashboards, im
Journal; gelöscht, wird es nicht wieder gespeichert. Es hält zwei Widgets,
jedes eine „Zeile“, gezeichnet mit dem Code dieser Seite, sodass ihre
Zahlen die dieser Seite sind: **Kalibrierung**
(`prediction_calibration`, die Lesung
`GET /api/v1/predictions/calibration`, ihr ⓘ und ihre Basiszeile die der
Seite) und **Alle Prognosen** (`prediction_list`,
`GET /api/v1/predictions`). Sie können auf jedem Dashboard stehen (siehe
den [Widget-Katalog](/de/guides/widgets.html#kalibrierung)).

- **Jedes Widget hat seine eigenen Filter**, wo diese Seite eine Leiste
  über beiden Abschnitten hat: **Kalibrierung** trägt **Urheber** und
  **Modell**, **Alle Prognosen** seine Stand-Chips, **Urheber** und
  **Modell**. Eine Wahl ändert nur dieses Widget, gilt, solange das
  Dashboard offen ist, und wird nie gespeichert und steht nicht in der
  Adresse des Dashboards; das Dashboard öffnet jedes Widget auf allen
  Urhebern, Modellen und Ständen. Beide nehmen weder Zeitraum noch
  Ansicht, wie diese Seite; ihr Fuß sagt „alle Wertpapiere · unabhängig
  von der Ansicht“. `from` und `to` der Lesungen bleiben die Verfeinerung
  des Agenten.
- **Diese Seite bleibt**, mit ihrer einen Leiste und ihrer Adresse. Die
  Filter stehen in der Adresse, darum öffnet der Link
  `/predictions?author=agent&model=…` (für die Liste mit `status=open`,
  `due`, `resolved` oder `unresolved`) den Bericht weiter gefiltert; die
  Adresse eines Dashboards kann den Filter eines Widgets nicht tragen. Die
  Seite schreibt nichts, wie bisher.
