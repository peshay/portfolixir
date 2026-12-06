---
layout: docs
title: Ziele setzen und die Abweichung lesen
description: Deine Wertpapiere in einen Baum aus Kategorien sortieren, ihnen Zielgewichte geben und lesen, wie weit das Portfolio davon entfernt ist.
lang: de
lang_en: /guides/targets.html
lang_de: /de/guides/targets.html
kind: guide
---

Diese Anleitung ist für dich, wenn du eine Mischung im Kopf hast, etwa ein
Drittel in einem weltweiten Kern, einiges in Einzelaktien und eine
Cash-Reserve, und sehen willst, wie weit deine Bestände davon entfernt sind.
Du baust einen Baum aus Kategorien, gibst jeder ein Zielgewicht und liest die
Abweichung auf der Vermögensseite. Am Ende weißt du auch, was die kleinen
Zahlen unter jeder Abweichung bedeuten: Rechnung, keine Empfehlung.

## Was du brauchst

- **Bestände in Portfolixir.** Ohne Buchungen gibt es nichts zu
  vergleichen. Hast du noch keine, [importiere deinen ersten
  Export](/de/guides/first-import.html).
- **Eine Vorstellung deiner Kategorien**, für den Anfang zwei bis fünf. Du
  kannst Kategorien jederzeit umbenennen, verschieben und ergänzen; die
  Zahlen folgen.

## So geht's

1. **Leg einen eigenen Baum an.** Wähle in der Seitenleiste unter „Pflege“
   den Eintrag „Klassifizierungen“. Die Seite listet jeden Baum mit seinen
   Kategorien, seinen zugeordneten Wertpapieren und seinem Plan. Zwei Bäume
   sind immer da, Anlageklasse und Währung, abgeleitet aus jedem
   Wertpapier; ein Soll-Plan gehört zu einem eigenen Baum. Wähle den
   Plus-Knopf in der Überschrift („Neue Klassifizierung“), tippe einen
   „Name“ ein und wähle „Klassifizierung anlegen“. Der Baum öffnet sich.
2. **Leg die Kategorien an.** Tippe den Namen der Kategorie unter
   „Neue Kategorie“ ein, lass „Übergeordnet“ auf „— Oberste Ebene —“ für
   eine Hauptkategorie, oder wähl eine Kategorie, um die neue darunter zu
   setzen. Wähl eine „Farbe“, wenn du magst, ergänz eine „Beschreibung“,
   wenn sie hilft, und wähle „Hinzufügen“. Wiederhole das für jede
   Kategorie. Eine Unterkategorie zählt zu ihrer übergeordneten: Hat Growth
   die Unterkategorien Platforms und Global Core, ist das Gewicht von Growth
   ihre Summe.

   {% include screenshot.html name="guide-targets-tree" alt="Ein Baum der Demo-Instanz: das Formular für eine neue Kategorie über drei Kategorien mit ihren Positionen, ihrem Wert, ihren Kosten und ihrem Ergebnis." caption="Jede Kategorie sagt, wie viele Positionen sie hält und was sie wert sind. Ein Hinweis darüber zählt die Wertpapiere, die noch in keiner Kategorie sind." width="1220" height="716" %}
3. **Sortier deine Wertpapiere ein.** Wertpapiere, die in keiner Kategorie
   dieses Baums sitzen, stehen unter „Nicht zugeordnet“ am Fuß des Baums,
   und ein Hinweis oben zählt sie: Sie zählen nicht zur Soll-Ist-Allokation.
   Klapp „Nicht zugeordnet“ auf und zieh jedes Wertpapier auf seine
   Kategorie. Auf dem Handy, oder um mehrere auf einmal einzusortieren,
   tipp stattdessen die Zeilen der Wertpapiere an: Eine Leiste erscheint mit
   der Zahl der ausgewählten und einer Liste der Kategorien; wähl die
   Kategorie und dann „In Kategorie verschieben“. Ist „Nur aktuelle Positionen“ angehakt, zeigt der Baum nur,
   was du noch hältst. Jede Kategorie nennt dann Positionen, Wert, Kosten
   und Ergebnis dessen, was heute in ihr liegt.
4. **Leg den Soll-Plan an.** Oben auf der Seite, über dem Baum, steht
   „Soll-Plan“. Sein Kopf sagt, für welche Ansicht der Plan gilt: Ein Plan
   gehört zu einer Ansicht, und ist unter dem Namen des Baums der Chip
   „Alles“ gewählt, ist es der Plan für alle deine Bestände. Wähle
   „Plan anlegen“. Jede Kategorie bekommt ein Feld „Soll %“. Tippe die
   Gewichte als Prozent ein, etwa 35 für 35 %. Eine Kategorie mit
   Unterkategorien, die du leer lässt, zählt mit der Summe der Ziele ihrer
   Unterkategorien (Growth 30, wenn Platforms 20 und Global Core 10 hat);
   tippe ihr nur dort ein eigenes Gewicht ein, wo dieses Gewicht statt der
   Summe zählen soll. Der Anteil, den du als Cash halten willst, hat über
   dem Plan eine eigene Zeile, „Cash-Ziel der Ansicht“: Er gehört der
   Ansicht, nicht dem Plan dieses Baums. Tippe ihn dort ein und wähle
   „Cash-Ziel speichern“.

   {% include screenshot.html name="guide-targets-plan" alt="Der Soll-Plan des Demo-Baums: über dem Plan die Zeile für das Cash-Ziel der Ansicht mit ihrem Feld und eigenem Speichern, darunter ein Feld Soll % je Kategorie, Unterkategorie und Position." caption="Das Cash-Ziel der Ansicht hat eine eigene Zeile über dem Plan, und der Plan hat ein Feld je Kategorie. Platforms folgt seinen drei Positionen, darum zeigt sein Feld deren Summe." %}
5. **Prüf die Summe und speichere.** Die Σ-Zeile am Fuß zählt beim
   Tippen die Gewichte der Kategorien und das gespeicherte Cash-Ziel der
   Ansicht zusammen und nennt beide Teile. Genau
   100 % bekommt einen Haken. Weniger als 100 % ist erlaubt: Eine Zeile
   „Nicht verteilt“ zeigt den Teil, den du bewusst nicht steuerst. Mehr als
   100 % wird in der Warnfarbe markiert: Ein Plan kann nicht mehr als das
   Ganze verteilen. Wähle „Plan speichern“; die Seite
   bestätigt es oben. Willst du einzelne Wertpapiere steuern, lässt dich
   eine Kategorie mit Wertpapieren ihre Positionen aufklappen und jeder ein
   eigenes Ziel geben; die Kategorie folgt dann deren Summe.
6. **Öffne die Allokation auf der Vermögensseite.** Wähle in der
   Seitenleiste unter „Entdecken“ den Eintrag „Vermögen“ und dann den
   Reiter „Allokation & Ziele“. Er öffnet das Dashboard dieses Namens, das
   auch unter „Dashboards“ in der Seitenleiste steht. Wähl deinen Baum in der Auswahl rechts
   neben „Allokation“. Das Sunburst-Diagramm zeigt deine Kategorien als
   Ringe, die Positionen ganz außen, und die Zeile unter der Überschrift
   nennt den Plan, die Summe seiner Ziele auf oberster Ebene, die Ansicht
   und das Datum. Ist „Baum“ gewählt, klapp unter dem Diagramm
   „Daten als Tabelle“ auf: Sie listet jede Kategorie mit ihrem „Wert“,
   ihrem „Ist“-Gewicht, ihrem „Soll“ und ihrer „Drift“, Unterkategorien
   eingerückt unter der übergeordneten.
7. **Lies die Abweichung.** Die Drift ist das Ist-Gewicht minus das Ziel,
   mit dem es verglichen wird. Eine positive Drift heißt, die Kategorie
   hält mehr als ihr Ziel, eine negative weniger. Die Spalte „Drift“ zeigt
   sie als Betrag in deiner Basiswährung. In einem Plan, der 100 % ergibt,
   ist dieses Ziel das „Soll“ neben dem „Ist“-Gewicht; in einem Plan unter
   100 % wird das Ziel jeder Kategorie und jeder Position zuerst
   hochgerechnet, bis die Ziele füllen, was das Cash-Ziel übrig lässt,
   sodass der nicht verteilte Teil nicht als Drift erscheint, während Cash
   immer mit seinem eingegebenen Ziel verglichen wird. Die Chips neben
   „Abweichung ab“ engen die
   Tabelle auf die Kategorien ein, die um mindestens 1, 2 oder 5
   Prozentpunkte abweichen. Wertpapiere ohne Kategorie stehen summiert in
   einer Zeile „Nicht zugeordnet“, die keine Drift trägt.
8. **Wechsle zu den Positionen und lies die Korrekturen.** Wähle
   „Positionen“ neben „Baum“. Die Tabelle wird zu einer flachen Liste, eine
   Zeile je Wertpapier und eine für Cash, sortiert nach der Drift von am
   weitesten über dem Ziel bis am weitesten darunter. Unter jedem
   Drift-Betrag steht eine kleine Zahl: eine Bezeichnung, „Verkauf“ oder
   „Kauf“, dann ≈, eine Zahl und „Stück“. Die Bezeichnung nennt nur die
   Richtung der Rechnung. Die Zahl ist die Menge, die die Position zum Preis
   der Bewertung auf ihr Zielgewicht bringen würde; für eine Position ohne
   eigenes Ziel ist es ihr Anteil an der Lücke ihrer Kategorie. Sie ist
   eine Richtgröße, keine Order und keine Empfehlung.

   {% include screenshot.html name="guide-targets-drift" alt="Vermögen, Allokation und Ziele, als Liste der Positionen: jede Zeile mit Kategorie, Wert, Ist-Gewicht und Drift und einer Richtgröße in Stück unter der Drift." caption="Die Liste der Positionen: jede Drift mit der Richtgröße, die sie zur heutigen Bewertung schließen würde." %}
{: .doc-steps}

{% include callout.html text="Die Stückzahlen unter der Drift sind Rechnung. Sie berücksichtigen keine Gebühren und keine Steuern, eine Zahl, die auf null Stück rundet, entfällt, und hinter ihnen gibt es keinen Order-Knopf. Ob und wie du auf eine Abweichung reagierst, entscheidest du, außerhalb von Portfolixir." %}

## Wenn etwas nicht passt

- **Die Vermögensseite zeigt keine Spalten Soll und Drift**, sondern den
  Hinweis *Kein Soll-Plan für diese Ansicht — es wird nur die
  Ist-Aufteilung gezeigt.* Die gewählte Ansicht hat für diesen Baum
  keinen Plan. Sein Link öffnet den Plan-Editor mit Ansicht und Baum schon
  gewählt; leg den Plan dort an, oder wähl die Ansicht, deren Plan du lesen
  willst.
- **Nur die Zeile Cash hat ein Soll, und die Kategorien zeigen „—“.** Die
  Ansicht hat ein Cash-Ziel, das zur Ansicht gehört und nicht zu einem
  Baum, aber keinen Plan für den gewählten Baum. Cash wird dann am
  Cash-Ziel der Ansicht gemessen, als Anteil am ganzen Portfolio, und die
  Kategorien haben kein Ziel und damit keine Drift. Wähl den Baum, auf dem
  dein Plan liegt, oder leg auf der Klassifizierungsseite einen Plan für
  diesen Baum an.
- **Eine Kategorie zeigt einen Strich für Soll und Drift.** Der Plan gibt
  ihr kein Ziel: Ihr eigenes Feld ist leer, und keine ihrer Unterkategorien
  hat eines. Ein als 0 eingetipptes Ziel ist ein Ziel, und seine Zeile
  driftet dann um ihr ganzes Gewicht.
- **Ein Wertpapier fehlt in der Drift.** Es liegt in keiner Kategorie
  dieses Baums. Zieh es auf der Klassifizierungsseite aus
  „Nicht zugeordnet“ auf eine Kategorie.
- **Die Summe steht in der Warnfarbe.** Der Plan ergibt mehr als 100 %.
  Senk einige Gewichte, bis die Summe 100 % oder weniger ist.
- **Eine Zeile zeigt eine Drift, aber keine Stückzahl.** Die Stückzahl
  rundet auf null, oder für eine Position, die du noch nicht hältst, ist
  kein Kurs gespeichert; ein Chip *kein Kurs* sagt das.
- **Eine Position trägt *ohne Bestand*.** Du hast einem Wertpapier ein
  Ziel gegeben, bevor du es hältst. Seine Drift ist das ganze Ziel, und
  seine Stückzahl ist zum letzten gespeicherten Kurs gerechnet, dessen
  Datum ihr Tooltip nennt.
- **Ein Ziel wird beim Speichern abgelehnt.** Ein Ziel liegt zwischen 0 und
  100 % und hat höchstens vier Nachkommastellen; die Meldung nennt die
  Zeile, und vom Plan wird nichts gespeichert, bis sie behoben ist.
- **Die Drift hat sich geändert, als du einen anderen Chip gewählt hast.**
  „Alles“ und jede Ansicht haben ihren eigenen Plan für denselben Baum. Ein
  Punkt auf einem Chip zeigt eine Ansicht mit Plan.

Jede Regel hinter diesen Zahlen steht auf den Nachschlage-Seiten:
[Klassifizierungen und
Ziele](/de/handbook/classifications-and-targets.html#klassifizierungen-ziele-und-allokation)
für Bäume und Pläne, mit [einen Soll-Plan
bearbeiten](/de/handbook/classifications-and-targets.html#einen-soll-plan-auf-der-klassifizierungsseite-bearbeiten)
und
[Plan-Versionen](/de/handbook/classifications-and-targets.html#plan-versionen-duplizieren-entwurf-aktivieren),
und [Vermögen](/de/handbook/wealth.html#vermögens-seite) für das
Sunburst-Diagramm, die Drift-Tabelle und die Liste der Positionen.

## Was danach kommt

- [Buckets und Ansichten](/de/guides/buckets-and-views.html): Gib einer
  Ansicht einen eigenen Plan, oder halte eine langfristige Position aus der
  gesteuerten Mischung heraus.
- [Den Agenten verbinden](/de/guides/connect-agent.html): Dein Agent liest
  dieselbe Allokation und Drift über die API, mit den Richtgrößen und der
  Grundlage, auf der sie gerechnet sind.
- [Eigene Regeln](/de/guides/own-rules.html): Schreib die Grenzen auf, die
  Portfolixir für dich prüfen soll.
