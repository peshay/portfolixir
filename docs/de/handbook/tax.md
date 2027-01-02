---
layout: docs
title: Steuern
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Steuern."
lang: de
lang_en: /handbook/tax.html
lang_de: /de/handbook/tax.html
kind: lookup
order: 15
---

## Was du hier siehst

Die Seite **Steuern** hält den Steuerteil der
Jahresabrechnung deiner Bank fest — die Verlustverrechnungstöpfe und den
Freistellungsauftrag — und liest daraus den **steuerfreien
Verkaufsspielraum** ab: wie viel realisierter Aktiengewinn bei dieser Bank
noch frei von Kapitalertragsteuer ist. Die Zahlen werden aus der Abrechnung
übernommen und nie aus deinen Buchungen berechnet; maßgeblich bleibt die
Abrechnung, und nichts davon ist Steuerberatung.

Das Dashboard **Steuern**, im Menü unter Dashboards, zeigt den Spielraum und
die erfassten Abrechnungen als zwei Widgets, jedes
mit seiner eigenen Person und seinem eigenen Steuerjahr. Diese Seite
bleibt das Zuhause der Formulare: der Link eines Widgets öffnet sie mit
dem Formular bereit zum Ausfüllen.

Oben wählst du die steuerpflichtige Person und das Steuerjahr. Der
Spielraum erscheint als Füllstandsanzeige mit dem verbleibenden Betrag,
seinem Stichtag und den erfassten Instituten, daneben seine
Zusammensetzung; ein Hinweis sagt dir, wenn er veraltet oder unvollständig
ist. Darunter stehen die erfassten Abrechnungen, jeder Prüfbefund an seiner
Zeile, und die Formulare, mit denen du eine Abrechnung erfasst oder einen
Freistellungsauftrag hinterlegst.

{% include screenshot.html name="lookup-tax" alt="Der Reiter Steuern mit der Anzeige des Verkaufsspielraums für eine Person und ein Jahr über der Liste der erfassten Abrechnungen." caption="Der verbleibende Betrag ist der Wert der Anzeige; Stichtag und Institute stehen auf ihrer Basiszeile." %}

## Was du tun kannst

- [Den Steuerteil einer Bankabrechnung erfassen](#steuern-erfasste-bankabrechnungen)
- [Einen Freistellungsauftrag für eine Bank hinterlegen](#steuern-erfasste-bankabrechnungen)
- [Den Verkaufsspielraum einer Person und eines Jahres ablesen](#steuern-erfasste-bankabrechnungen)
- [Die Zahlen einer Abrechnung gegen ihre eigene Rechnung prüfen](#steuern-erfasste-bankabrechnungen)
- [Eine erfasste Abrechnung korrigieren oder löschen](#steuern-erfasste-bankabrechnungen)
- [Den Spielraum auf dem Dashboard Steuern ablesen und ein Formular von dort öffnen](#das-dashboard-steuern-und-die-adresse-eines-formulars)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Steuern (erfasste Bankabrechnungen)

Die Seite **Steuern** erfasst den Steuerblock einer
Bankabrechnung — den Abschnitt `Verlustverrechnungstöpfe` /
`Freistellungsauftrag` eines Steuerreports oder einer Erträgnisaufstellung —
und liest daraus den **steuerfreien Verkaufsspielraum** ab: wie viel
realisierter Aktiengewinn bei diesem Institut noch frei von
Kapitalertragsteuer ist.

**Diese Zahlen werden erfasst, nicht berechnet.** Portfolixir kann die
deutschen Steuertöpfe nicht aus dem Buchungsbestand herleiten und versucht es
auch nicht — aber nicht aus dem Grund, den man zuerst vermutet. Portfolixir
rechnet sehr wohl **FIFO**, also nach der Methode, die das deutsche Steuerrecht
vorschreibt: die [Trade-Liste](/de/integration/api-and-mcp.html) weist aus, welche
Stücke ein Verkauf verbraucht hat und zu welchen Kosten. (Die Bestandsbewertung
nutzt daneben einen laufenden Durchschnitt, weil „was hat meine Position im
Schnitt gekostet" eine andere Frage ist; ADR-0004/ADR-0011.)

Was FIFO liefert, ist ein **Rohgewinn** — und ein Rohgewinn ist kein Steuertopf.
Dazwischen stehen vier Dinge, von denen keines in den Transaktionsdaten steht:
Teilfreistellung (die anteilige Befreiung je Fondstyp), Vorabpauschale, die
chronologische Verrechnung des Freistellungsauftrags über *alle* Erträge bei
dieser Bank, und der bescheinigte Verlustvortrag aus Jahren vor der ersten
erfassten Buchung. Hinzu kommt: die Töpfe führt die Bank je **Institut**,
Portfolixir modelliert Depots. Ein berechneter Topf wäre deshalb falsch, und
zwar unsichtbar falsch — deshalb wird die Abrechnung übernommen. **Maßgeblich
bleibt die Abrechnung; dies ist keine Steuerberatung.**

Erfasst werden je Institut, steuerpflichtiger Person, Steuerjahr und Stichtag:
die steuerpflichtigen Kapitalerträge, der erteilte und der verbrauchte
Freistellungsauftrag, die Verlustverrechnungstöpfe Aktien und Sonstige, der
bescheinigte Verlustvortrag, der Quellensteuertopf und die angerechnete
ausländische Quellensteuer sowie die abgeführte Kapitalertragsteuer, der
Solidaritätszuschlag und die Kirchensteuer.

**Alle Beträge ohne Vorzeichen eintragen.** Ein Verlusttopf wird als
*verrechenbares Verlustvolumen* gespeichert, nicht als die negative Zahl auf
dem Papier. Eine negative Eingabe wird mit einem entsprechenden Hinweis
abgelehnt statt still gedreht — stilles Umdrehen eines Vorzeichens macht aus
einem Übertragungsfehler eine dauerhaft falsche Zahl. Die Liste der
Abrechnungen stellt die Töpfe anschließend mit dem gedruckten Vorzeichen dar,
damit eine erfasste Zeile mit dem Papier vergleichbar bleibt.

**Die Seite ist eine Budget-Anzeige plus Prüfliste.** Steuerpflichtige
Person und Steuerjahr sind segmentierte Steuerelemente (der Bereich steht
in der URL, `?holder=…&year=…`). Eine steuerpflichtige Person oder ein
Institut ist eine Identität, wie auch immer sie getippt wurde: Der Name
wird zusammengesetzt, ohne unsichtbare Zeichen und mit einfachen
Leerzeichen gespeichert und ohne Rücksicht auf Groß- und Kleinschreibung
abgeglichen. „Anna Muster" und „ANNA MUSTER" sind daher ein Eintrag im
Steuerelement mit einem Budget, und eine als „Bank Eins" und als „bank
eins" erfasste Bank ist darin ein Institut (E25 S6). Namen, die vor dieser
Regel erfasst wurden, speichert das Upgrade ebenso, jede Änderung im
Prüfprotokoll; ein Name, der danach einem anderen Eintrag desselben
Schlüssels gliche, bleibt, wie er war, und wird im Log des Upgrades
genannt, damit Sie einen der beiden auf dieser Seite korrigieren oder
entfernen. Das Budget erscheint als Füllstandsanzeige: der verbleibende
Betrag als Wert, die Ausschöpfung des Freistellungsauftrags als Füllstand
ohne Schwellenfärbung, Stichtag und erfasste Institute auf der Basiszeile,
daneben die Zusammensetzung — Verlusttopf Aktien, Verlusttopf Sonstige,
verbleibender Freistellungsauftrag, gesetzlicher Höchstbetrag — mit einem
ⓘ dazu, warum beide Töpfe zählen, und zur Regel „erfasst, nicht
berechnet". Ein veraltetes oder unvollständiges Budget ist eine Datennotiz
neben der Anzeige mit dem Mittel darin („Neue Abrechnung erfassen"). Die
erfassten Abrechnungen sind eine Liste: jedes Institut mit seinen beiden
Verlusttöpfen, der Quellensteuer, dem genutzten Freibetrag und dem
Stichtag; auf einem Telefon das Institut und sein Verlusttopf Aktien. Ein
Druck auf ein Institut klappt seine übrigen Zahlen, seinen eigenen
Spielraum, das Steuerjahr und die Quelle auf, mit dem Menü für
„Korrigieren" und „Löschen". Jeder Prüfbefund ist eine Datennotiz unter
seiner Abrechnung, ob aufgeklappt oder nicht, mit dem Prüf-Bedienelement
darin. Beide Eingabeformulare öffnen sich aus einem Aufklappen und sind
standardmäßig geschlossen; die Vorzeichenregel ist Feldhilfe an den
Betragsfeldern, und die hinterlegten Freistellungsaufträge sitzen hinter
einem Aufklappen, das ihren Zweck nennt. Was Ihr Agent mit seinem Token
geschrieben hat, trägt das Wort „Agent" (K12): Eine Abrechnung, die er
erfasst hat, liest „erfasst · Agent" statt „manuell erfasst", eine, die
Sie erfasst und er zuletzt korrigiert hat, „manuell erfasst · korrigiert ·
Agent", ein Freistellungsauftrag, den er erteilt hat, trägt „· Agent", und
die Basiszeile nennt „(Agent)" hinter jedem Institut, dessen gezählte
Abrechnung vom Agenten stammt. Ihre eigenen Einträge tragen kein Wort.

**Der Verkaufsspielraum** ist der Verlusttopf Aktien plus der Verlusttopf
Sonstige plus der verbleibende Freistellungsauftrag (`erteilt − verbraucht`).
Bei 1.000 € verbleibendem Freistellungsauftrag, 0 € im Topf Aktien und 300 €
im Topf Sonstige sind es 1.300 €. Der Topf Sonstige zählt, weil § 20 Abs. 6
EStG nur Verluste aus Aktien beschränkt: Diese mindern allein Gewinne aus
Aktien, ein Verlust aus einem Fonds oder einer Anleihe dagegen auch Gewinne
aus Aktien (ADR-0031, Änderung vom 2026-12-24). Diese Regel ist in
Kommentaren nachgelesen und nicht von einer Steuerberatung bestätigt.

Der Verkaufsspielraum wird immer **mit seinem Stichtag** gezeigt und erst dann
als **veraltet** markiert, wenn die Alterung belegt ist: wenn steuerrelevante
Buchungen nach dem Abrechnungsdatum Verlusttöpfe oder Freistellungsauftrag
verbrauchen, oder wenn die Abrechnung älter als 90 Tage ist. Der Hinweis nennt
seinen Grund — ein ruhiges Buchungsjournal hält eine ältere Abrechnung
nutzbar, statt sie dauerhaft zu markieren. Über mehrere Institute wird je
Person und Jahr summiert — mit Angabe der erfassten Institute, dem Stichtag
der **ältesten** Teilzahl und dem Hinweis **unvollständig**, wenn für ein
Institut ein Freistellungsauftrag hinterlegt, aber keine Abrechnung erfasst
ist. Die Zahl ist eine **Entscheidungsgrundlage, keine Handlungsanweisung**:
Portfolixir erteilt, speichert und überträgt keine Orders.

**Selbstprüfende Übernahme.** Die Abgeltungsteuer folgt der geschlossenen
Formel des § 32d Abs. 1 EStG, eine erfasste Abrechnung kann ihre eigene
Arithmetik also prüfen. Zwei Widersprüche **verhindern das Speichern**: ein
verbrauchter Freistellungsauftrag über dem erteilten, und Kirchensteuer bei
einem Kirchensteuersatz von null. Alles andere ist ein **Hinweis**, der nichts
blockiert — die aus der Abrechnung rekonstruierte Kapitalertragsteuer, der
Solidaritätszuschlag und die Kirchensteuer, sinkende Jahreswerte zwischen zwei
Abrechnungen desselben Jahres, ein erfasster Freistellungsauftrag, der vom
hinterlegten abweicht, und hinterlegte Aufträge über dem gesetzlichen
Höchstbetrag des Jahres. Ein Hinweis nennt beide Zahlen und die Abweichung; er
schlägt nie einen „korrigierten" Wert vor. Eine Toleranz von
`max(1,00, 0,05 %)` fängt die Cent-Beträge ab, die sich aus der Rundung je
Abrechnungsvorgang legitim ansammeln.

**Die Konfiguration dahinter.** Die gesetzlichen Sätze und die
Sparer-Pauschbeträge sind **jahresbezogene Daten**, für 2009–2026 hinterlegt —
der Pauschbetrag stieg 2023 von 801/1.602 € auf 1.000/2.000 €, eine ältere
Abrechnung wird also gegen das Recht geprüft, das für sie galt. Ein Jahr ohne
Daten wird als fehlend gemeldet und nicht aus einem Nachbarjahr geschätzt. Die
eigene Situation ist ein **zeitlich gültiges Profil** je Person:
Kirchensteuerpflicht (Voreinstellung: nicht pflichtig; ein pflichtiges Profil
nennt seinen Satz) sowie Einzel- oder Zusammenveranlagung. Eine erfasste
Abrechnung friert den zum Stichtag geltenden Kirchensteuersatz ein, ein späteres
Ändern des Profils wirkt also nur nach vorn und schreibt nie eine erfasste
Abrechnung um. Ein über API oder MCP erfasster Satz bleibt, wie er gesendet
wurde, auch ein Satz von 0: Eine Abrechnung ohne Kirchensteuer bekommt also
nicht den Satz des Profils, und daneben einbehaltene Kirchensteuer wird
abgelehnt.

Alles auf dieser Seite ist auch über
[API und MCP](/de/integration/api-and-mcp.html) verfügbar.

### Das Dashboard Steuern, und die Adresse eines Formulars

Das Start-Dashboard **Steuern** (`taxes`) ist der Weg aus dem Menü (Sprint
42), und die erste Zeile dieser Seite führt dorthin zurück. Solange keine
Buchung erfasst ist, zeigt ein Dashboard nur die ersten Schritte, und die
nennen diese Seite. Der erste Start der Version
speichert es einmal, nach „Risiko“ in der Menügruppe Dashboards, im
Journal; gelöscht, wird es nicht wieder gespeichert. Es hält zwei Widgets,
jedes eine „Zeile“, gezeichnet mit dem Code dieser Seite, sodass ihre
Zahlen die dieser Seite sind: **Steuerfreier Verkaufsspielraum**
(`tax_budget`, die Lesung `GET /api/v1/tax/trim_budget`) und **Erfasste
Abrechnungen** (`tax_statements`, `GET /api/v1/tax/statement_snapshots`).
Sie können auf jedem Dashboard stehen (siehe den
[Widget-Katalog](/de/guides/widgets.html#steuerfreier-verkaufsspielraum)).

- **Jedes Widget hat seine eigene Person und sein eigenes Steuerjahr**,
  zwei Segmentschalter in seinem Kopf, wie oben auf dieser Seite. Sie
  öffnen, wo diese Seite ohne Adresse öffnet — die erste Person mit einer
  erfassten Abrechnung, oder „Inhaber“ ohne eine, und das Vorjahr, das Jahr,
  das die Abrechnung einer Bank abdeckt, sobald sie ausgestellt ist —, und
  eine Wahl gilt, solange das Dashboard offen ist, nur für dieses Widget,
  nie gespeichert und nicht in der Adresse des Dashboards. Der Fuß nennt
  Jahr und Person („Steuerjahr 2025 · Owner“). Die Widgets nehmen weder
  Zeitraum noch Ansicht: ein Steuerjahr ist das Jahr einer Abrechnung,
  nicht der Zeitraum der oberen Leiste, der sie auf einem Jahr ohne
  Abrechnung öffnen würde.
- **Ein Dashboard hält kein Formular**, darum bleibt diese Seite: sie
  erfasst, korrigiert und löscht eine Abrechnung, hinterlegt und löscht
  einen Freistellungsauftrag und listet die hinterlegten. `/tax` und
  `/tax?holder=…&year=…` öffnen sie wie bisher.
- **Ihre Adresse öffnet ein Formular**: `/tax?form=statement` öffnet
  „Abrechnung erfassen“ und `/tax?form=order` „Freistellungsauftrag
  hinterlegen“, jeweils für `holder` und `year` der Adresse, das erste Feld
  des Formulars unter der oberen Leiste im Blick und im Fokus. Das Öffnen
  schreibt nichts; jeder andere Wert von `form` öffnet die Seite, wie sie
  ist. Ein Speichern verlässt die Adresse für die des Bereichs ohne
  `form` und ersetzt sie im Verlauf des Browsers, sodass „Zurück“
  zur Seite führt, von der der Link kam, nicht wieder zum leeren
  Formular. Das Formular „Freistellungsauftrag hinterlegen“ nennt die
  steuerpflichtige Person und das Steuerjahr, unter denen es den Auftrag
  speichert, in einer Zeile über seinen Feldern („Für Inhaber · Steuerjahr
  2025“), mit dem ersten Feld im Blick, denn auf dem Telefon liegt die
  Auswahl darüber außerhalb.
- **Die Links der Widgets nutzen sie**: „Abrechnung erfassen →“ und
  „Freistellungsauftrag hinterlegen →“ unter dem Kopf von „Erfasste
  Abrechnungen“ und „Neue Abrechnung erfassen →“ im Hinweis des veralteten
  Spielraums öffnen das Formular für Person und Jahr des Widgets;
  „Abrechnungen bearbeiten →“ in seinem Fuß öffnet diese Seite für sie, wo
  eine Abrechnung im Menü ihres aufgeklappten Eintrags korrigiert oder
  gelöscht wird. Auf dem Dashboard ist ein Prüfbefund seine Worte; sein
  Schalter ist der dieser Seite.
