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

Der Reiter **Steuern** unter Vermögen hält den Steuerteil der
Jahresabrechnung deiner Bank fest — die Verlustverrechnungstöpfe und den
Freistellungsauftrag — und liest daraus den **steuerfreien
Verkaufsspielraum** ab: wie viel realisierter Aktiengewinn bei dieser Bank
noch frei von Kapitalertragsteuer ist. Die Zahlen werden aus der Abrechnung
übernommen und nie aus deinen Buchungen berechnet; maßgeblich bleibt die
Abrechnung, und nichts davon ist Steuerberatung.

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

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Steuern (erfasste Bankabrechnungen)

Der Reiter **Steuern** im Vermögens-Bereich erfasst den Steuerblock einer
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

**Die Seite ist eine Budget-Anzeige plus Prüfliste.** Steuerpflichtige Person
und Steuerjahr sind segmentierte Steuerelemente (der Bereich steht in der
URL, `?holder=…&year=…`). Eine steuerpflichtige Person oder ein Institut ist
eine Identität, wie auch immer sie getippt wurde: Der Name wird
zusammengesetzt, ohne unsichtbare Zeichen und mit einfachen Leerzeichen
gespeichert und ohne Rücksicht auf Groß- und Kleinschreibung abgeglichen.
„Anna Muster" und „ANNA MUSTER" sind daher ein Eintrag im Steuerelement mit
einem Budget, und eine als „Bank Eins" und als „bank eins" erfasste Bank ist
darin ein Institut (E25 S6). Namen, die vor dieser Regel erfasst wurden,
speichert das Upgrade ebenso, jede Änderung im Prüfprotokoll; ein Name, der
danach einem anderen Eintrag desselben Schlüssels gliche, bleibt, wie er war,
und wird im Log des Upgrades genannt, damit Sie einen der beiden auf dieser
Seite korrigieren oder entfernen. Das Budget erscheint als Füllstandsanzeige: der
verbleibende Betrag als Wert, die Ausschöpfung des Freistellungsauftrags als
Füllstand ohne Schwellenfärbung, Stichtag und erfasste Institute auf der
Basiszeile, daneben die Zusammensetzung — Verlusttopf Aktien, verbleibender
Freistellungsauftrag, gesetzlicher Höchstbetrag — mit einem ⓘ zur Regel
„erfasst, nicht berechnet". Ein veraltetes oder unvollständiges Budget ist
eine Datennotiz neben der Anzeige mit dem Mittel darin („Neue Abrechnung
erfassen"). Die erfassten Abrechnungen sind eine Liste; jeder Prüfbefund ist
eine Datennotiz an seiner Zeile mit dem Prüf-Bedienelement darin, und
„Korrigieren" und „Löschen" sitzen im Zeilenmenü. Beide Eingabeformulare
öffnen sich aus einem Aufklappen und sind standardmäßig geschlossen; die
Vorzeichenregel ist Feldhilfe an den Betragsfeldern, und die hinterlegten
Freistellungsaufträge sitzen hinter einem Aufklappen, das ihren Zweck nennt.
Was Ihr Agent mit seinem Token geschrieben hat, trägt das Wort „Agent" (K12):
Eine Abrechnung, die er erfasst hat, liest „erfasst · Agent" statt „manuell
erfasst", eine, die Sie erfasst und er zuletzt korrigiert hat, „manuell
erfasst · korrigiert · Agent", ein Freistellungsauftrag, den er erteilt hat,
trägt „· Agent", und die Basiszeile nennt „(Agent)" hinter jedem Institut,
dessen gezählte Abrechnung vom Agenten stammt. Ihre eigenen Einträge tragen
kein Wort.

**Der Verkaufsspielraum** ist der Verlusttopf Aktien plus der verbleibende
Freistellungsauftrag (`erteilt − verbraucht`). Er wird immer **mit seinem
Stichtag** gezeigt und erst dann als **veraltet** markiert, wenn die
Alterung belegt ist: wenn steuerrelevante Buchungen nach dem
Abrechnungsdatum Verlusttöpfe oder Freistellungsauftrag verbrauchen, oder
wenn die Abrechnung älter als 90 Tage ist. Der Hinweis nennt seinen Grund —
ein ruhiges Buchungsjournal hält eine ältere Abrechnung nutzbar, statt sie
dauerhaft zu markieren. Über mehrere Institute
wird je Person und Jahr summiert — mit Angabe der erfassten Institute, dem
Stichtag der **ältesten** Teilzahl und dem Hinweis **unvollständig**, wenn für
ein Institut ein Freistellungsauftrag hinterlegt, aber keine Abrechnung erfasst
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
Kirchensteuerpflicht (Voreinstellung: nicht pflichtig) sowie Einzel- oder
Zusammenveranlagung. Eine erfasste Abrechnung friert den zum Stichtag geltenden
Kirchensteuersatz ein, ein späteres Ändern des Profils wirkt also nur nach vorn
und schreibt nie eine erfasste Abrechnung um. Ein über API oder MCP erfasster
Satz bleibt, wie er gesendet wurde, auch ein Satz von 0: Eine Abrechnung ohne
Kirchensteuer bekommt also nicht den Satz des Profils, und daneben einbehaltene
Kirchensteuer wird abgelehnt.

Alles auf dieser Seite ist auch über
[API und MCP](/de/integration/api-and-mcp.html) verfügbar.
