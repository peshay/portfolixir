---
layout: docs
title: Transaktionen und Bestände
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Transaktionen und Bestände."
lang: de
lang_en: /handbook/transactions.html
lang_de: /de/handbook/transactions.html
kind: lookup
order: 6
---

## Was du hier siehst

„Transaktionen“, in der Menügruppe „Pflege“, enthält jede Buchung über
deine Verrechnungskonten und Depots, jeder Art, nach Monaten gegliedert
mit der Anzahl je Monat. Chips über der Tabelle grenzen sie auf ein Konto
oder eine Buchungsart ein; „Weitere Filter“ ergänzt Wertpapier, Zeitraum
und Freitextsuche, und die Chips „Geändert seit“ zeigen, was zuletzt
erfasst oder geändert wurde. Auf genau ein Konto eingegrenzt, bekommt die
Tabelle eine Spalte „Saldo“. Der „Betrag“ einer Zeile ist das Geld, das
die Buchung bewegt hat, mit dem Vorzeichen seiner Richtung, und die
Zusammenfassung über der Tabelle summiert es je Art, mit einer Summe je
Währung. Die Liste öffnet mit deinen neuesten 100 Buchungen; „Weitere 100
laden“ darunter holt die nächsten.

Bestände tippst du nie ein: Sie ergeben sich aus diesen Buchungen.
„Transaktion erfassen“ öffnet eine Schublade für eine neue Buchung, das
Menü jeder Zeile bietet „Bearbeiten“ und „Löschen…“, und der Tab „Import“
holt einen Export aus Portfolio Performance herein.

{% include screenshot.html name="lookup-transactions" alt="Die Transaktionshistorie: die Chips für Konten und Arten über einer nach Monaten gegliederten Tabelle, in ihrem Kopf „Transaktion erfassen“" caption="Die Chips grenzen die Historie ein; die Zusammenfassung über der Tabelle summiert das Geld je Art und Währung." %}

## Was du tun kannst

- [Einen Kauf, einen Verkauf oder eine Geldbuchung erfassen](#manuelle-transaktionen)
- [Eine Buchung korrigieren oder löschen](#manuelle-transaktionen)
- [Sehen, welche Kauf-Lots ein Verkauf verbrauchen würde](#manuelle-transaktionen)
- [Die Historie filtern und den Saldo eines Kontos verfolgen](#die-historie-lesen)
- [Einen Export aus Portfolio Performance importieren](/de/guides/first-import.html)
- [Sehen, wie sich deine Bestände aus den Buchungen ergeben](#bestandsberechnung)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Transaktionen und Bestände

#### Manuelle Transaktionen

Transaktionen sind explizit und nachvollziehbar. Eine Transaktion definiert:

- Datum
- Wertpapier
- Richtung (Kauf/Verkauf)
- Menge (Decimal)
- Stückpreis (Decimal)
- optionale Steuern, Gebühren und Notizen

Eine Transaktion wird in der Währung ihres verknüpften Geldkontos gebucht. Ihre
Währung muss der dieses Geldkontos entsprechen (und bei einer Geldübertragung
auch der des Gegen-Geldkontos); eine Buchung mit Währungs-Konflikt wird abgelehnt
statt stillschweigend umgerechnet. Buche gegen ein Geldkonto in derselben Währung
oder lege eines an. Hier findet keine Wechselkursumrechnung gespeicherter Beträge
statt — Wechselkurse werden nur angewendet, wenn ein Portfolio in seiner
Basiswährung bewertet wird.

Eine **Umbuchung** bewegt einen Betrag zwischen zwei Konten **einer**
Währung (#1490). Eine zwischen einem USD- und einem EUR-Konto wird
abgelehnt, über die API, durch Ihren Agenten und im Import aus Portfolio
Performance gleichermaßen, auch wenn sie einen Wechselkurs trägt: Das
Hauptbuch würde den einen Betrag in Dollar ab- und in Euro gutbuchen, und
der Gesamtwert änderte sich, ohne dass etwas ein- oder ausgezahlt wurde.
Getauschtes Geld lässt sich als Entnahme vom einen und Einlage aufs andere
Konto erfassen, jede in der Währung ihres Kontos (beide zählen als ein- oder
ausgezahltes Geld). Eine solche Umbuchung, die vor der Ablehnung gespeichert
wurde, listet die Datenqualitätsprüfung *Umbuchungen über zwei Währungen*
(unten, beim `?dq=` der Historie), und sie bleibt, wie sie ist, bis Sie sie
korrigieren; ihre Notiz lässt sich weiter bearbeiten.

**Eine Buchung erfassen** (Issue #803; C6 des Reviews vom 2026-09-12,
Variante C): die Seite öffnet auf der Historie, und **Transaktion erfassen**
im Kopf der Historie öffnet eine seitliche Schublade in der Form des
Wertpapier-Detailbereichs — Art, Datum, das Depot, auf das die Buchung
**bucht** (sein Geldkonto setzt die Währung), Wertpapier, Stückzahl und
Preis, Kosten und Notiz hinter einer Aufklappung, darunter die
Lot-Vorschau — auf dem Telefon ein Bottom Sheet. Das Erfassen schließt die
Schublade und zeigt das Ergebnis über der Historie; Abbrechen oder Esc
verwirft den Entwurf und gibt den Fokus an das Steuerelement zurück.

**Eine Buchung korrigieren** (Issue #809): jede Zeile der Historie trägt ein
Kebab-Menü, und **Bearbeiten** darin öffnet dieselbe Schublade, vorbefüllt
mit der Buchung — dieselben Felder, dieselbe Prüfung, dieselbe Lot-Vorschau.
Das Speichern korrigiert die Zeile **an Ort und Stelle**: es entsteht keine
zweite Buchung, die abgeleiteten Bestände folgen, und die Änderung wird mit
den vorherigen Werten im Audit-Journal festgehalten — die Schublade sagt es
unter ihrem Titel: „Korrigiert die Buchung an Ort und Stelle; die
abgeleiteten Bestände folgen, und das Journal hält die Änderung fest.“ (Issue
#1074). Ein Kauf oder Verkauf, der unter **Bucht auf Depot** auf ein anderes
Depot umzieht, nimmt dessen Verrechnungskonto mit, wie eine neue Buchung,
beide Salden folgen also; bleibt das Depot, bleibt auch das Verrechnungskonto,
mit dem die Buchung gespeichert ist, selbst eines, das ein Import mit einem
anderen Depot verbunden hat. Das ist die menschliche
Sicht auf eine Fähigkeit, die API und MCP-Begleiter schon vor der
Zwei-Wege-Regel hatten; an beiden wurde nichts ergänzt.

**Die Kontobuchungen** (Issues #1052 und #1206, Sprint 21): Die Schublade
bucht und korrigiert auch die sieben Kontobuchungen mit einem Betrag —
Dividende, Zinsen, Einlage, Entnahme, Gebühren, Steuern und
Steuererstattung. Wer eine davon als Typ wählt, bekommt das Formular für
Kontobuchungen: Datum, **Verrechnungskonto** (es setzt die Währung, wie ein
Depot bei einem Kauf), ein Wertpapier, wo die Art eines kennt (Pflicht bei
einer Dividende; „Kein Wertpapier“ bei Zinsen, Gebühren, Steuern und einer
Steuererstattung; keines bei Einlage und Entnahme), den **Betrag** in der
Währung des Kontos — bei einer Dividende oder Zinsen neben den
einbehaltenen **Steuern** — und die Notiz. Ein Vorzeichen wird nie
getippt: Eine Zeile unter dem Betrag sagt, wohin das Geld geht („Wird
Test-Cash gutgeschrieben.“ oder „Wird von Test-Cash abgebucht.“). Damit
lässt sich die Abhilfe einer abgelehnten Importzeile auf dem Bildschirm
erledigen: Verkauf, Gebühren und Steuererstattung werden drei Buchungen in
der Schublade. Die Schublade schreibt über dieselben Ledger-Funktionen wie
die API, eine Buchung oder Korrektur hier ist also derselbe Schreibvorgang
wie über die API. **Bearbeiten** an einer solchen Buchung öffnet dasselbe
Formular, vorbefüllt; **Art und Verrechnungskonto stehen fest** — eine
Buchung der falschen Art oder auf dem falschen Konto wird gelöscht und neu
erfasst —, Datum, Betrag, Steuern, Wertpapier und Notiz werden an Ort und
Stelle korrigiert; der Kontostand bewegt sich um die Differenz, und das
Audit-Journal hält die Änderung fest. Eine Buchung aus einem Import sagt das
im Formular: Dieselbe Datei bucht sie nicht noch einmal, und sind Betrag
oder Steuern hier geändert, nennt die Import-Korrektur sie als von Hand
bearbeitet, statt sie zu überschreiben (ein geändertes Datum, Wertpapier
oder eine Notiz ist keine solche Änderung). Auf dem Telefon ist das Formular höher als das Sheet; **Änderungen
speichern** und **Abbrechen** bleiben deshalb an seiner Unterkante, während
die Felder darüber scrollen.

**Ohne Depot** (Issue #1299, Sprint 22): **Transaktion erfassen** erscheint,
sobald ein Verrechnungskonto existiert, nicht erst mit einem Depot. Auf
einer Instanz mit Verrechnungskonten und ohne Depot öffnet die Schublade
auf dem Formular für Kontobuchungen mit **Einlage** gewählt, und ihre
Typ-Liste hält nur, was ein Verrechnungskonto allein bucht — Zinsen,
Einlage, Entnahme, Gebühren, Steuern und Steuererstattung; Käufe, Verkäufe
und Dividenden brauchen ein Depot und ein Wertpapier und fehlen deshalb.
Die Zeile über der Historie sagt es: „Käufe und Verkäufe brauchen ein
Depot. Einlagen, Entnahmen, Zinsen, Gebühren, Steuern und
Steuererstattungen bucht ein Verrechnungskonto allein.“

**Die Arten, die die Schublade nicht bucht** (Issue #912): Die Schublade
erfasst und korrigiert Käufe, Verkäufe und die Kontobuchungen oben.
**Bearbeiten** an jeder anderen Buchung — einer Umbuchung, einer
Einlieferung, einem gesetzten Saldo, einem Split — und an einer
Kontobuchung, die in einer anderen Währung als der ihres Kontos oder mit einem
Betrag in der Währung ihres Wertpapiers gespeichert ist (über die API gebucht;
das Formular trägt weder den Kurs noch diesen Betrag),
öffnet die Schublade **nur für die Notiz**: Die Angaben der Buchung stehen fest da (Typ, Datum und
was die Art speichert — das Wertpapier, das Verrechnungskonto oder beide
Konten einer Umbuchung, das Depot, den Betrag, die Steuern, Stückzahl und
Preis, jede Zahl mit den Stellen, mit denen sie gespeichert ist), und nur
die **Notiz** ist änderbar (**Notiz speichern**; das Audit-Journal hält die
Änderung fest wie jede andere). Eine Hilfezeile sagt, wie eine solche
Buchung korrigiert wird: an Ort und Stelle über die API oder den
MCP-Begleiter, oder indem sie gelöscht und neu importiert wird — bei einer
Buchung aus einem Import; eine über API oder MCP gebuchte wird gelöscht und
dort neu gebucht, ein gesetzter Saldo unter **Konten & Depots** neu
gesetzt —, und trägt **Löschen…**, das die Schublade schließt und die
Rückfrage unten öffnet. Wer die Schublade schließt — **Abbrechen**, Esc,
die Schließen-Schaltfläche oder **Notiz speichern** —, findet den Fokus
wieder auf der Menü-Schaltfläche der Zeile, „Notiz gespeichert“ im Blick.

**Ein gebuchter Split** öffnet ebenfalls nur die Notiz (E25 S6): Ein Split
ist eine Tatsache am Wertpapier, gebucht über **Split erfassen** am
Wertpapier, dessen Prüfungen (der Stichtag, die Bestände, ein anderes
Verhältnis am selben Tag) eine gewöhnliche Änderung umgehen würde. Seine
Schublade zeigt Typ, Stichtag, Wertpapier und Verhältnis des Splits, fest.
Ein falscher Split wird nicht an Ort und Stelle korrigiert: Er wird gelöscht
— **Split löschen…** in dieser Hilfezeile — und mit **Split erfassen** neu
erfasst. API und MCP antworten auf eine Änderung an etwas anderem als der
Notiz einer Split-Zeile mit `422`.

**Eine Buchung löschen** (Issue #912): Das Kebab-Menü jeder Zeile trägt nach
**Bearbeiten** den Eintrag **Löschen…**, in Rot. Er öffnet eine Rückfrage,
die die Buchung so nennt, wie die Telefonzeile der Historie sie zeigt —
Datum und Art über Wertpapier und Depot (oder Konto), der Betrag mit
Vorzeichen über seiner Größe — und sagt, was sich ändert: zum Beispiel
„Danach hält Depot 1 40 Stück Global Aktien ETF weniger, und Girokonto hat
2.504,90 EUR mehr.“, dass Bestände, Kontostände, Rendite und Trades ohne die
Buchung neu berechnet werden und dass das Audit-Journal die Löschung mit allen
Werten festhält, sich die Buchung selbst aber nicht wiederherstellen lässt
(Issue #1090). Die Rückfrage
entsteht aus der Buchung, wie sie beim Wählen von **Löschen…** gespeichert
ist. Eine Stückzahl nennt sie zum heutigen Stand: Ein Kauf von 10 Stück vor
einem 2:1-Split liest „20 Stück weniger“, so viel verlieren die Bestände. Wo
ein später gesetzter Saldo dieses Verrechnungskonto verankert, sagt der
Satz, bis wann sich das Konto ändert, und der nächste, ab wann es bleibt,
wie gesetzt: „… und Girokonto hat bis zum 30.09.2026 2.504,90 EUR mehr. Ab
dem am 01.10.2026 gesetzten Saldo bleibt der Stand von Girokonto
unverändert.“; ein am Tag der Buchung gesetzter Saldo heißt, der Stand des
Kontos bleibt, wie er gesetzt wurde. Ein Wertpapier, dessen Namen ein
anderes auch trägt, wird mit seiner ISIN genannt, wie das Zeilenmenü es
nennt. **Transaktion löschen** löscht sie; **Abbrechen**, Esc oder die
Schließen-Schaltfläche ändern nichts und geben den Fokus an die
Menü-Schaltfläche der Zeile zurück. Die Zeile verschwindet, die Anzahl im
Monatskopf folgt, und das Ergebnis über der Historie lautet, als *Hinweis*,
„Transaktion gelöscht: Kauf · Global Aktien ETF · 22.09.2026.“; eine
inzwischen gelöschte Buchung (vom Agenten oder in einem anderen Tab) liest,
als *Problem*, „Diese Transaktion existiert nicht mehr.“ — die eine
Ablehnung, die die API kennt. Jedes Ergebnis trägt sein Wort und sein
Zeichen, nicht nur eine Farbe, und sein × blendet es aus (#1064). Konten &
Depots, Ansichten, Klassifizierungen und Risiko antworten auf ihre Aktionen
ebenso. Das × gibt den Fokus an das Bedienelement zurück, das das Ergebnis
ausgelöst hat, oder, wenn es nicht mehr da ist, an die Überschrift des
Abschnitts (#1166). Darüber
hinaus wird nichts geprüft, wie über die API: Wird ein Kauf gelöscht, dessen
Stücke ein späterer Verkauf verbraucht hat, fehlt diesem Verkauf danach sein
Kauf.

{% include screenshot.html name="booking-delete" alt="Die Rückfrage zum Löschen eines Kaufs über der Transaktionshistorie: Datum, Art, Wertpapier, Depot und Betrag der Buchung, der Satz, dass das Depot 10 Stück weniger hält und das Verrechnungskonto 240,00 EUR mehr hat, der Satz zum Journal, Abbrechen und Transaktion löschen" %}

*Eine Buchung löschen, auf dem synthetischen Demo-Datensatz.*

- **Eine importierte Buchung** sagt es: Gelöscht, kennt der Import sie nicht
  mehr, ein erneuter Import derselben Datei bucht sie also wieder. Diesen
  Vermerk legt nur das Zusammenführen eines Kontos, Depots oder Wertpapiers
  still.
- **Ein Split** wird so gelöscht, wie er gebucht wurde, als eine Tatsache:
  **Löschen…** an einer beliebigen seiner Zeilen öffnet **Split löschen**
  mit dem Verhältnis, der Zahl der Zeilen und den Portfolios, deren Zeilen
  mitgehen — „Split löschen (2 Zeilen)“ löscht sie alle in einem Schritt,
  und das Audit-Journal hält die Löschung fest; ein Split in einem Portfolio
  wird ohne Zeilenzahl genannt. Die Bestätigung löscht die Zeilen, die die
  Rückfrage
  aufgezählt hat: Ist eine davon inzwischen gelöscht, gehen die übrigen
  trotzdem; ist inzwischen eine hinzugekommen (ein erneutes Buchen in einem
  weiteren Portfolio), wird nichts gelöscht, und die Rückfrage zeigt den
  Split, wie er jetzt ist — „Der Split hat sich geändert, während dieser
  Dialog offen war. Nichts wurde gelöscht; der Dialog zeigt jetzt den neuen
  Stand.“ —, zum erneuten Bestätigen. Danach zählen die Bestände ab seinem
  Stichtag ohne den Split, das Diagramm rechnet die Kursreihe ohne ihn, und
  gespeicherte Kurse bleiben, wie sie sind; **Split erfassen** nimmt danach
  das korrigierte Verhältnis an. **Split erfassen** selbst führt hierher: Ist am Tag schon
  ein Split mit anderem Verhältnis gebucht, nennt seine Warnung dieses
  Verhältnis und trägt **Gebuchten Split löschen…**, das dieselbe Rückfrage
  auf der Seite des Wertpapiers öffnet. Solange dieser Split steht, zeigen
  **Stückzahl danach (zum Stichtag)** und **Resultierende Position (heute)**
  in der Vorschau „—“ (ein Screenreader liest stattdessen „keine Stückzahl
  danach: an diesem Tag ist ein anderes Verhältnis gebucht“), und die
  Warnung sagt, dass die Vorschau keine
  Stückzahl danach zeigt (Issue #1066): Die Buchung wird abgelehnt, bis der
  gebuchte Split gelöscht ist, also träte keine Zahl danach ein.

API und MCP-Begleiter haben dieselben zwei Löschwege:
`DELETE /api/v1/transactions/:id` (`portfolixir.transactions.delete`) für eine
Buchung und `DELETE /api/v1/splits/:transaction_id` (`portfolixir.splits.delete`,
ein Admin-Werkzeug) für einen Split als Ganzes.

Während ein **Verkauf** erfasst wird, zeigt das Formular eine Vorschau,
welche FIFO-Kauftranchen (Lots) der Verkauf verbrauchen würde und den
**Bruttogewinn** je Tranche und in Summe — Verkaufserlös minus
FIFO-Anschaffungskosten der verbrauchten Lots, vor Gebühren, zum
eingegebenen Preis (oder, bis einer getippt ist, zu dem Preis, mit dem die
Bestände rechnen: dem zuletzt gespeicherten Preis oder, ohne ihn, dem
letzten eigenen Handelspreis, den die Vorschau nennt, „Bepreist zum letzten
eigenen Handelspreis: 19,20 (14.03.2025).“, Issue #1369). Die Zahl ist indikativ und keine Netto-Größe; das Buchen des Verkaufs
ändert nichts daran, wie der Einstand gespeichert wird (Bestände behalten
ihren gleitenden Durchschnitt, der Trades-Tab das FIFO-Matching). Lots
werden first-in, first-out über alle Depots gematcht, wie in der
Trades-Ansicht split-skaliert, und währungsübergreifende Tranchen tragen
dieselbe Kurs-/Währungszerlegung wie die Bestände — oder einen ehrlichen
Strich, wenn sie nicht ableitbar ist. Ihr Wechselkurs ist der des Verkaufs:
der Abrechnungsbetrag geteilt durch den Verkaufswert in der Währung des
Wertpapiers oder, solange keine der beiden Angaben getippt ist, der am
Verkaufsdatum oder zuletzt davor gespeicherte Kurs. Ein Kurs, der sich seit
dem Verkauf bewegt hat, ändert nichts. Es zählen die Lots, die **am Datum
des Verkaufs** offen sind (heute, solange kein Datum getippt ist), nach den
Buchungen davor: Ein nachgetragener Verkauf vor einem schon gespeicherten
nimmt das ältere Lot. Beim Korrigieren eines gespeicherten Verkaufs bleibt
dieser aus seinem eigenen Matching heraus, sodass die Vorschau die Lots
nennt, die sein geschlossener Trade nach dem Speichern im Trades-Tab hat,
und in der Währung dieses Trades: Ein importierter, in Euro gebuchter
Verkauf eines Dollar-Wertpapiers zeigt die Kaufpreise seiner Lots und seinen
Gewinn in Euro. Ein Lot ohne Betrag in der Währung des Verkaufs zeigt einen
Strich, der den Grund nennt, und die Summe ebenso.
Ein Verkauf mit Datum vor einem Split erscheint in den Stücken seines Tages:
seine Lots und, solange kein Preis getippt ist, der gespeicherte Preis, was
die Zeile über den Lots dann sagt („Bepreist zum zuletzt gespeicherten
Preis, in den Stücken des Verkaufstags: 110,00.“). Eine
eingegebene Menge über den offenen Lots wird mit dem ungedeckten Fehlbetrag
markiert, auch wenn am Datum kein Lot offen ist.

#### Die Historie lesen

Die Historie enthält alle Buchungen über alle Konten und Depots, jeder Art,
wie der Untertitel der Seite sagt. Sie wird über **Chips** oberhalb der Tabelle gefiltert:
einer je Geldkonto und einer je Transaktionsart, die tatsächlich vorkommt.
Chips sind Schalter. Zwei Chips derselben Familie bedeuten „eines von beiden"
— zwei Konten zeigen die Buchungen beider Konten; je ein Chip aus zwei
Familien schränkt auf die Schnittmenge ein. Die selteneren Bedingungen —
Wertpapier, Zeitraum, Freitextsuche — liegen hinter **Weitere Filter**, das
eine Anzahl trägt, sobald dort eine Bedingung aktiv ist. So verbirgt ein
zurückgestuftes Bedienelement nie, was die Liste gerade filtert.

Die Einschränkung auf **genau ein Konto** blendet eine Spalte **Saldo** ein:
den Stand des Kontos nach jeder Buchung, in der Währung des Kontos. Zwei
Eigenschaften dieser Spalte sind wichtig:

- sie rechnet genauso wie der Kontosaldo selbst, die jüngste Zeile entspricht
  also dem Wert auf der Kontenseite;
- sie wird über die **gesamte** Historie des Kontos gebildet, nicht über die
  angezeigten Zeilen. Ein Datumsfilter ändert, welche Zeilen Sie sehen, nie
  den damaligen Saldo.

Eine Zeile, die das gewählte Konto nicht bewegt — eine Einlieferung, ein Split
— zeigt einen Gedankenstrich statt den Wert der Vorzeile zu wiederholen.

Der **Betrag** jeder Zeile ist das Geld, das die Buchung auf ihrem
Verrechnungskonto bewegt hat, in dessen Währung (Issue #1209): Gebühren und
Steuern eines Kaufs sind darin enthalten, die eines Verkaufs abgezogen, wie
auch immer die Buchung erfasst wurde, sodass die Beträge eines Kontos sich
zur Änderung seines Saldos addieren. Was das Konto verlässt, trägt ein „-“,
was ankommt, ein ausdrückliches „+“ („+12,40“ eine Steuererstattung, „-4,90“
Gebühren; Issue #1147), und keines von beiden ist eingefärbt: Das
Vorzeichen ist eine Richtung, kein Gewinn oder Verlust. Eine Null trägt kein
Vorzeichen, und ein gesetzter Saldo zeigt den Stand, den er setzt, mit
seinem gespeicherten Vorzeichen: ohne Vorzeichen, wenn er positiv ist,
„-12,50“ bei einer Überziehung. Eine Buchung, die kein Geld bewegt — eine
Einlieferung, eine Wertpapierumbuchung —, zeigt Stückzahl × Preis in der
Währung der Buchung, ohne Vorzeichen. Eine **Umbuchung** bewegt zwei
Konten, also trägt sie das Vorzeichen des Kontos im Blick: Solange die Chips
ihr Empfängerkonto auswählen und nicht ihr Senderkonto, liest sie sich als
ankommendes Geld („+200,00“, wie der Saldo daneben um 200 steigt); sonst aus
Sicht des Senders („-200,00“).

Die Zusammenfassung über der Tabelle nennt Anzahl und bewegtes Geld je Art,
dieselbe Zahl wie die Spalte Betrag, mit **einer Summe je Währung**. Jede
Art wird in ihrer eigenen Richtung summiert — bei einem Kauf das abfließende
Geld, bei einem Verkauf das zufließende —, sodass ein Verkauf, dessen
Gebühren und Steuern seinen Erlös übersteigen, etwa eine wertlose
Ausbuchung, die Summe der Verkäufe mindert und sie unter null bringen kann.
Die Beträge werden nie umgerechnet oder über Währungen hinweg addiert — eine
Umrechnung wäre eine andere Kennzahl und bräuchte ihre eigene Kursbasis. Die
Zeilen sind nach Monaten gegliedert, und jeder Monatskopf trägt den Monat und
allein seine **Anzahl** — *September 2026*, *6 Transaktionen* (Issue #1083):
Eine Summe über Käufe, Einlagen, Verkäufe und einen gesetzten Saldo wäre
weder ein Geldfluss noch ein Umsatz, also bleiben die Summen in der
Zusammenfassung, deren Grundlagenzeile sagt, was sie addieren. Eine
Umbuchung zwischen Konten zweier Währungen, gespeichert, bevor eine solche
Umbuchung abgelehnt wurde (#1490), hat einen Betrag in zwei Währungen
bewegt, darum kann keine Summe einer Währung sie fassen (seit Sprint 35,
Issue #1577): Die Zusammenfassung zählt sie bei ihrer Art, lässt sie aus
jeder Summe heraus und sagt, wie viele sie für den aktuellen Filter
herausgelassen hat, „*1 Umbuchung über zwei Währungen nicht summiert*“, mit
Link auf `?dq=cross_currency_transfer`, wo jede mit ihrer Abhilfe steht.
Eine Art, deren Buchungen alle herausgelassen sind, zeigt „—“ für ihre
Summen.

Die Historie öffnet mit den neuesten 100 Buchungen, die der Filter behält
(seit Sprint 45, Issue #1517). Unter einer längeren Liste steht, wie viel
davon Sie sehen — *100 von 1.302 Transaktionen* —, mit der Schaltfläche
**Weitere 100 laden**: Sie hängt die nächsten unten an und setzt den Fokus
auf die erste davon. Seitenzahlen gibt es nicht: Eine alte Buchung erreicht
ein Filter direkt, im ganzen Hauptbuch und nicht nur in den geladenen
Zeilen. Sonst hängt nichts daran, wie viel geladen ist: Die Anzahl, die
Zusammenfassung, die Anzahl je Monat und die Spalte **Saldo** stehen immer
auf allen Buchungen, und nach dem Speichern oder Löschen einer Buchung sind
die geladenen Zeilen noch da. Ein anderer Filter beginnt mit seinen eigenen
neuesten 100.

Neben den Konto- und Art-Chips sitzen die **Geändert-seit**-Chips (*Heute /
7 Tage / 30 Tage*, Issue #731): sie verengen die Historie auf Transaktionen,
die strikt nach dem Schnitt angelegt oder geändert wurden — **nach
Datensatzänderung, nicht nach Buchungsdatum**: eine bearbeitete alte Buchung
taucht auf, eine unberührte junge fällt heraus. Die Notiz unter den Chips
nennt den Schnitt und die Eigenschaft, die ein Delta ehrlich macht:
**Löschungen werden nicht angezeigt**. Der Schnitt liegt in der URL als
`?since=<ISO8601>` — Parameter, Formen und Semantik des API-Delta-Reads, ein
vom Agenten weitergegebener Link öffnet also genau die gelesene Scheibe; ein
unlesbarer Wert degradiert zur vollständigen Historie. Die Spalte **Saldo**
bleibt von diesem Filter wie von jedem anderen unberührt: sie wird immer über
die gesamte Historie des Kontos gebildet.

Der zweite URL-Filter der Historie ist **`?dq=`**, auf den die
Datenqualitätszeile der Übersicht verlinkt (Sprint 23): `?dq=cash_mismatch`,
`?dq=rate_only`, `?dq=incomplete_split`, seit #1490
`?dq=cross_currency_transfer` und, seit #1509, `?dq=dated_ahead` zeigen
genau die Zeilen der fünf Hauptbuch-Prüfungen der API —
`GET /api/v1/transactions/cash_mismatch`,
`GET /api/v1/transactions/rate_only`, `GET /api/v1/splits/incomplete`
(bei einem Split die gebuchten Zeilen des Ereignisses),
`GET /api/v1/transactions/cross_currency_transfer` und
`GET /api/v1/transactions/dated_ahead` —, gelesen von
denselben Funktionen, sodass der Zähler der Übersicht, die Zeilen hier und
der Read des Agenten eine Menge sind; jeder andere Wert wird ignoriert. Über
den Zeilen sagt ein **Problem**-Hinweis, was die Prüfung findet, was es mit
den Zahlen macht und was hilft, in wenigen Zeilen mit *mehr* („Gefiltert: 1
Kauf oder Verkauf, dessen Betrag nicht zu Menge × Preis, Gebühren und Steuern
passt — Kontostand und Einstand lesen daher verschiedene Beträge. Den Betrag
im Buchungsformular angeben (Bearbeiten): …. Nichts wird automatisch
geändert."); in seinen Aktionen stehen **Alle Buchungen zeigen** und, bei
Splits eines Wertpapiers, **Split erfassen** bei diesem Wertpapier. Der
Split-Hinweis nennt jedes fehlende Portfolio und die Stücke, die es vor dem
Datum hielt. `?dq=cash_mismatch` nennt jeden Kauf oder Verkauf, der seinen
Betrag speichert und entweder keinen Abrechnungsbetrag trägt oder in der
Währung seines Verrechnungskontos gebucht ist, und dessen Betrag nicht zu
Menge × Preis mit seinen Gebühren und Steuern passt. Ein Trade in der Währung
seines Kontos steht auch dann darin, wenn sein Wertpapier eine andere hat,
etwa ein importierter, dessen Stückzahl einmal ohne seinen Betrag korrigiert
wurde (Issue #1669). Ein Abrechnungsbetrag nimmt nur den Geldbetrag eines
Trades aus, der den Preis in der Währung seines Wertpapiers führt; ihn prüft
*Geldbetrag und Abrechnung stimmen überein* (unten). Ein solcher Trade steht
in der Liste, wenn sein Abrechnungsbetrag in der Wertpapierwährung nicht zu
Menge × Preis passt (Issue #1698), etwa nach einer Stückzahl, die einmal allein
korrigiert wurde. Einer, der seinen Betrag und seinen Kurs speichert und dem
ein Abrechnungsbetrag oder beide fehlen, wie es über die API gebucht vorkommt,
wird zu diesem Kurs verglichen (Issue #1700): 10 zu 200,00 USD zu 0,90909 sind
1.818,18 EUR. Keine Buchung steht wegen der Rundung einer Abrechnung in der
Liste, die einen gerundeten Preis, gerundete Anteile und in Yen einen ganzen
Betrag ausweist: Ein Fondskauf für 100,00 USD mit 0,533 Anteilen zu 187,54 ist
richtig, obwohl die beiden 99,96 ergeben.
Wird ein Trade über Währungen hinweg so bearbeitet, dass er in einer
Währung gebucht ist — ein anderes Wertpapier oder Verrechnungskonto —,
zeigt das Formular das Betragsfeld mit seinem gespeicherten Betrag; das
Speichern prüft ihn gegen die Zahlen und lässt die Abrechnungszahlen des
Trades fallen. Der Betrag jeder Zeile bekommt eine zweite Zeile mit der Zahl,
die die Prüfung vergleicht: *aus den Zahlen: 816,00* (Menge × Preis mit
Gebühren und Steuern, neben gespeicherten 806,00; zum eigenen Kurs des Handels
mit der Währung des Kontos, *909,09 EUR*), *Abrechnungsbetrag aus den
Zahlen: 1.000,00 USD* (5 × 200,00 USD, neben gespeicherten 2.000,00) oder
*Abrechnungsbetrag
zum eigenen Kurs 0,93: 1.860,00 EUR* (der Abrechnungsbetrag, den der eigene
Kurs der Buchung in der Währung des Kontos ergibt, vor Gebühren und Steuern,
neben dem unumgerechneten Betrag, den das Hauptbuch bucht). Diese Zahl gehört
in das Feld **Abrechnungsbetrag** des Buchungsformulars, das mit dem
gespeicherten Kurs öffnet; das Formular rechnet bei einem Kauf Gebühren und
Steuern hinzu (zieht sie bei einem Verkauf ab) und bucht das Bargeld. Eine
Umbuchung über zwei Währungen liest *abgebucht in USD, gutgeschrieben in
EUR*; ihr Hinweis sagt, sie zu löschen und zu erfassen, was geschah, etwa
eine Entnahme und eine Einlage, jede in der Währung ihres Kontos. Eine
Buchung mit Datum nach heute liest *zählt ab 08.12.2026*; ihr Hinweis, in
der Stufe **Achtung** statt Problem, sagt, dass sie ab ihrem Datum zählt,
dass eine valutierte Buchung so richtig ist und dass ein vertipptes Datum
im Buchungsformular (Bearbeiten) korrigiert wird; steht ein Split in der
Liste, ergänzt er, dass ein Split die Bearbeitung ablehnt und ganz gelöscht
(Split löschen) und mit seinem Datum neu erfasst wird (Split erfassen). Eine korrigierte Buchung verlässt die Liste; eine Prüfung
ohne verbleibende Zeilen sagt das in einem schlichten Hinweis. Ein
**Geändert-seit**-Chip behält den `dq`-Filter, **Zurücksetzen** hebt ihn auf.

Die Standardspalten sind **Datum, Typ, Wertpapier, Konto, Stückzahl, Preis
und Betrag**. **Konto** (Issue #1084) nennt das Verrechnungskonto, über das
der Betrag lief — das Konto, aus dessen Sicht der Betrag steht, mit dem
Namen, den auch sein Chip trägt; eine Umbuchung nennt beide, den Sender
zuerst („Girokonto → Tagesgeld“), und eine Wertpapierumbuchung nennt ebenso
ihre beiden Depots („Depot 1 → Depot 2“); eine Buchung ohne
Verrechnungskonto, etwa eine Einlieferung, nennt ihr Depot; ein Split nennt
keines. **Preis** nennt die eigene Währung des Preises, die der Buchung
(„100,00 USD“ neben einem Betrag von „-806,00 EUR“ für ein Dollar-Wertpapier,
über ein Euro-Konto gekauft; Issue #1148), und eine Buchung ohne Preis zeigt
einen bloßen Gedankenstrich. Er zeigt einen Preis mit den Stellen, mit denen er
gespeichert wurde, bis zu vier Nachkommastellen: 41,1234 bleibt 41,1234, 24
liest sich 24,00, und ein Preis, den ein Import als Betrag ÷ Stückzahl
abgeleitet und als 72,621176 gespeichert hat, liest sich 72,6212 — wie im
Tab **Transaktionen** des Wertpapiers (Issue #1073). Ein Preis unter 1
behält mindestens drei signifikante Stellen und liest sich so nie als null:
0,000045 bleibt 0,000045, und 0,001234 liest sich 0,00123. Die Namen von
Wertpapier und Konto brechen zwischen Wörtern um, statt die Tabelle zu
verbreitern, sodass bei Desktop-Breite die ganze Zeile im Blick bleibt,
Preis und Betrag eingeschlossen; Datumsangaben und Zahlen brechen nie um.

**Spalten** (Issue #732) öffnet die Spaltenwahl der Historie — die
menschliche Hälfte der schlanken `fields=`-Feldauswahl der API. Jenseits des
Standardsatzes bietet sie die Felder an, die jede Buchung schon trägt, die
die Tabelle aber nie zeigte: Währung, Gebühren, Steuern und Notizen. Eine
Spaltenwahl von vor der Spalte Konto bleibt erhalten; Konto ist dann einen
Haken entfernt, in der Gruppe *Buchung* der Auswahl. Die Wahl wird im Browser
gespeichert und übersteht ein Neuladen. Die Spalte **Saldo** steht bewusst
nicht in der Auswahl: sie folgt weiter ihrer eigenen Regel — sie erscheint
genau dann, wenn die Chips auf ein Konto verengen —, denn eine Auswahl, die
sie außerhalb dieser Verengung herbeiholen könnte, zeigte eine bedeutungslose
Zahl. Das frühere Panel **Aktuelle Bestände** hat diese Seite mit Issue #803
verlassen: es doppelte Vermögen → Bestände, und die Bewertungsfelder der
Bestände-Projektion bleiben über die schlanke `fields=`-Feldauswahl der
Bestände-API lesbar.

**Auf dem Telefon** (Issue #799, UX-DR27): unter 560 px weicht die Historie
zweizeiligen Zeilen unter denselben Monatsköpfen — Datum und Art über dem
Wertpapier oder Konto, das die Buchung berührt hat (bei einer Umbuchung beide
Konten, den Sender zuerst, wie die Spalte Konto sie nennt), rechts der Betrag mit
Vorzeichen und Währung über der Größe (Stückzahl × Preis, der Preis mit
seinen gespeicherten Stellen und seiner Währung, „8 × 100,00 USD“; die
Stückzahl allein; das Verhältnis eines Splits), darunter der laufende Saldo,
solange die Chips auf ein Konto eingrenzen — sodass nichts seitwärts scrollt
und ein langer Name ohne Leerzeichen in seiner Zeile umbricht (Issue #1073);
die Spaltenauswahl behält oberhalb von 560 px ihre Bedeutung.

#### Bestandsberechnung

Aktuelle Bestände werden nicht manuell erfasst. Sie werden aus allen
Transaktionen im Zeitverlauf abgeleitet, sodass der Zustand reproduzierbar und
nachvollziehbar ist. Gehaltene Mengen bewegen sich mit Käufen und Verkäufen, mit
ein-/ausgehenden **Lieferungen** (Anteile, die ohne Geld-Bein ein- oder
austreten, z. B. ein Depotübertrag von einer anderen Bank) und mit
**Wertpapierübertragungen** zwischen eigenen Depots. Jeder Bestand trägt
außerdem einen gleitenden Durchschnitts-Einstandswert und den nicht realisierten
Gewinn/Verlust (absolut und prozentual) gegen den zuletzt gespeicherten Preis, in
der eigenen Währung des Wertpapiers. Der Einstandswert wandert mit den Anteilen:
Käufe (und mit Preis erfasste Einlieferungen) fügen Einstand hinzu, Verkäufe und
Auslieferungen entnehmen ihn zum laufenden Durchschnitt, und eine
Wertpapierübertragung nimmt den Einstand der bewegten Anteile mit ins Zieldepot.
Eine ohne Preis erfasste Lieferung bewegt die Menge zum Einstand null, gleich in
welcher Währung sie gebucht ist, da für sie kein eigener Anschaffungswert bekannt
ist.

**Eine Buchung zählt ab ihrem Datum** (#1509; ADR-0004, Ergänzungen vom
2026-12-03 und vom 2026-12-24). Eine Buchung mit Datum nach heute — eine valutierte Einlage,
ein Kauf, der nächste Woche abgerechnet wird, oder ein vertipptes Jahr —
wird wie bisher gespeichert und importiert, aber kein Saldo, kein Bestand,
kein Einstand und keine Summe zeigt sie vor ihrem Tag, genau wie die
Performance-Grafik sie erst an ihrem Tag anwendet; seit Issue #1689 auch
keiner der Cashflow-Berichte und keiner der Salden, die die Vorschau einer
Kontozusammenführung nennt. So nennen der Gesamtwert
mit Cash auf der Vermögensseite und der letzte Wert der Grafik einen Betrag
für heute. „Heute“ ist der Tag des Servers in seiner Zeitzone (`TZ`); mit
leerem `TZ` ist das UTC, östlich von UTC zählt eine kurz nach lokaler
Mitternacht mit dem lokalen Datum erfasste Buchung also erst ab Mitternacht
UTC. Ein auf Ihre Zeitzone gesetztes `TZ` beseitigt diesen Fall. Ein Split
mit Datum nach heute ändert vor seinem Tag weder die Stückzahl noch den
Preis, und ein für morgen gespeicherter Wechselkurs rechnet keinen Wert von
heute um. Die
Datenqualitätsprüfung *Buchungen mit Datum nach heute* (unten, beim `?dq=`
der Historie) nennt jede solche Buchung.

Für ein Wertpapier, das in einer anderen Währung notiert als das Geld, das es
bezahlt hat, zerlegt jeder Bestand seinen Gewinn oder Verlust in Basiswährung
zusätzlich in zwei benannte Teile (ADR-0033): den **Kursbeitrag** — die
Veränderung des eigenen Kurses des Wertpapiers, zum heutigen Wechselkurs
umgerechnet — und den **Währungsbeitrag** — die Wirkung des Wechselkurses auf
den ursprünglich investierten Betrag. Zusammen ergeben sie exakt den gesamten
Gewinn oder Verlust der Position in Basiswährung. Für Positionen in der
Basiswährung ist der Währungsbeitrag exakt null. Eine Position, deren
Zerlegung sich nicht aus den erfassten Buchungen ableiten lässt (etwa ein
importierter währungsübergreifender Handel ohne gespeicherten Kurs am
Buchungstag), zeigt einen Strich statt einer geratenen Zahl. Das Nachladen
der historischen Kurse leitet die fehlenden Beine ab, sobald es die Kurse für
die Buchungstage gespeichert hat (siehe *Wechselkurse und Bewertung*), und
die Aufgabe `mix portfolixir.backfill_settlement_legs` tut dasselbe von Hand.

**Im Formular buchen** (Issue #395). Weicht die Währung des Wertpapiers von
der des Geldkontos am gewählten Depot ab, zeigt die Buchungsleiste einen Block
„Abrechnung in EUR“ (benannt nach der Kontowährung) mit zwei verbundenen
Feldern: dem Abrechnungsbetrag in Kontowährung und dem Kurs — Einheiten der
Kontowährung je einer Einheit der Wertpapierwährung. Wer eines einträgt, sieht
das andere abgeleitet, und das zuletzt eingetragene bleibt, wie es ist: Nach dem
Betrag aus der Abrechnung passt eine geänderte Stückzahl oder ein geänderter
Preis den Kurs an, nie den Betrag; eine Notiz, eine Gebühr oder ein Datum ändert
keines von beiden. Beide sind aus den gespeicherten Wechselkursen
am oder vor dem Buchungstag vorbelegt und sagen das — ein Vorschlag, die
Abrechnung des Brokers gilt; ohne gespeicherten Kurs sagt der Block auch das und
wartet auf den Betrag der Abrechnung. Der vorgeschlagene Betrag wird mit dem
ungerundeten Kurs berechnet und einmal gerundet, auf den Cent (seit Sprint 45,
Issue #1608): 100.000 USD bei 1,10 USD je Euro sind 90.909,09 EUR, während das
Kursfeld sechs Nachkommastellen zeigt. Der Kurs selbst wird nicht aus seinem
Feld gespeichert: Er ergibt sich aus den beiden Beträgen, wie der Hinweis unter
den Feldern sagt. Der Preis wird in der Wertpapierwährung
eingegeben, Gebühren und Steuern in der Kontowährung. Wer ein Depot mit einem
Konto in anderer Währung wählt, dem leert das Formular die Abrechnung und
schlägt sie in dieser Währung neu vor, denn ein in Euro abgerechneter Betrag ist
keiner in Pfund; Gebühren und Steuern bleiben, wie sie eingetragen sind, und
sind an der Abrechnung des Brokers zu prüfen. Gespeichert ist die
Buchung in der Wertpapierwährung, und ihr Geldbetrag wird aus Abrechnung,
Gebühren und Steuern berechnet — das Formular erzeugt also nie eine Buchung, die
die folgende Regel ablehnt. Ein Handel ohne Wert (eine Gratiszuteilung zum Preis
0) wird ohne Geldbetrag gebucht. Wird eine solche Buchung auf ein Wertpapier in
der Kontowährung geändert, entfallen ihre Abrechnungsangaben, und der Geldbetrag
folgt der neuen Stückzahl, dem Preis und den Gebühren. Vor Sprint 15 buchte das Formular einen solchen
Handel in der Kontowährung und las den Preis des Wertpapiers, als wäre er in
Euro.

**Einen Handel mit Preis in der Wertpapierwährung korrigieren** (Issue #1698).
Die Buchungsleiste öffnet eine solche Buchung mit beiden Seiten ihrer
Abrechnung, **Abrechnungsbetrag (EUR)** und **Abrechnungsbetrag (USD)**, und
ihrem Kurs. Eine geänderte Stückzahl oder ein geänderter Preis trägt beide
Beträge zum Kurs dieser Buchung ein, den der Hinweis darunter nennt, nicht zum
Wechselkurs des Tages. Zurückgeändert, stehen die gespeicherten Beträge wieder
da. Beispiel: 10 Stück zu 200,00 USD, 1.818,18 EUR für 2.000,00 USD. Auf 5
Stück korrigiert, trägt die Buchungsleiste 909,09 EUR und 1.000,00 USD zum Kurs
0,90909 ein. Sie nennt neben jedem Betrag, den sie geändert hat, den
gespeicherten: *Gespeichert: 1.818,18 EUR.* Steht dieser so auf der Abrechnung
des Brokers, trage ihn wieder ein.

Weicht die Abrechnung des Brokers ab, gelten ihre Zahlen: Trage sie darüber
ein, Stückzahl und Preis zuerst.

- Eingetippte Euro bleiben, auch wenn sich danach eine Zahl ändert, und der
  Kurs folgt ihnen.
- Eingetippte Dollar bewegen den Kurs, oder die Euro, wenn du einen Kurs
  eingetippt hast. Sobald sich Stückzahl oder Preis ändert, werden sie neu aus
  Menge × Preis berechnet und die Euro mit ihnen: 2.000,04 USD eingetippt und
  danach 5 Stück ergibt 1.000,00 USD und 909,09 EUR. In einer Buchung, deren
  gespeicherte Dollar nicht zu Menge × Preis passen, wie die Prüfung *cash
  mismatch* sie nennt, bewegen sie auch die Euro: 5 Stück zu 200,00 USD neben
  2.000,00 USD und 1.818,18 EUR, mit 1.000,00 USD berichtigt, bekommen 909,09
  EUR.
- Ein eingetippter Kurs bewegt die Euro und bleibt; auch einer, der nur den
  Kurs neben richtigen Beträgen berichtigt, wird gespeichert. Geleert, gilt
  wieder der Kurs dieser Buchung, und eingetippte Euro bleiben, wie sie sind.

Der Betrag in USD muss zu Menge × Preis passen, innerhalb der Rundung von Preis
und Anteilen auf der Abrechnung, sonst wird das Speichern auf diesem Feld
abgelehnt. Stückzinsen einer Anleihe stehen unter **Gebühren** oder als eigene
Buchung, nie im Betrag in USD. Wer nur eine Notiz speichert, ändert keinen Betrag. Ein Handel, der
seinen Betrag und seinen Kurs speichert und dem ein Abrechnungsbetrag fehlt
(Issue #1700), öffnet genauso: Sein Abrechnungsbetrag ist der Geldbetrag vor
Gebühren und Steuern, und eine geänderte Stückzahl oder ein geänderter Preis
folgt dem Kurs, den er speichert. Dasselbe gilt für einen Handel, der zum Preis
0 gebucht ist und dessen Preis du korrigierst. Einer ohne Kurs, oder mit dem
Kurs 0, öffnet mit dem Kurs, den seine Beträge ergeben, und jedes Speichern
speichert ihn. Passt der gespeicherte Geldbetrag nicht zur Abrechnung, nennt das
Formular beide: *Geldbetrag: 1.823,18 EUR. Gespeichert: 1.900,00 EUR.* Ein
anderes Depot, ein anderes Wertpapier oder ein eingetippter Betrag, auch
derselbe noch einmal, speichert den ersten; eine Notiz oder ein Datum lässt den
gespeicherten stehen. Ein Wertpapier in einer anderen
Währung bekommt eine neue Abrechnung, vorgeschlagen wie bei einer neuen
Buchung. Ein Handel behält das Verrechnungskonto, von dem er bezahlt wurde, und
seine Abrechnung dessen Währung, wenn sein Depot später ein anderes Konto
bekommt.

Vor dieser Regel (ADR-0053) behielt eine solche Korrektur die Euro aller 10
Stück und verschob den Kurs: Prüfe die Abrechnung eines Handels, dessen
Stückzahl oder Preis du vorher in der Buchungsleiste korrigiert hast. Die
Datenqualitätsprüfung *cash mismatch* nennt einen Handel nur, wenn sich seine
drei Zahlen widersprechen.

**Einen importierten Handel über zwei Währungen korrigieren.** Der Import aus
Portfolio Performance bucht ein USD-Wertpapier, das von einem EUR-Konto gekauft
wurde, in EUR und die Abrechnungsangaben daneben. Die Buchungsleiste lässt einer
solchen Buchung ihre Währung („Währung: EUR“) und kann sie auf ein anderes
EUR-Depot umziehen. Ein Depot mit einem Konto in anderer Währung wird abgelehnt,
und die Meldung nennt die Währungen, in denen der Handel gebucht sein könnte,
denn Preis und Geldbetrag würden unverändert zu Pfund oder Dollar: die Buchung
löschen und auf jenem Depot mit den Zahlen der Abrechnung neu erfassen.

Neben dem Geldbetrag, **Betrag (EUR)**, zeigt die Buchungsleiste beide Seiten
der Abrechnung: **Abrechnungsbetrag (EUR)**, den Handel vor Gebühren und
Steuern, und **Abrechnungsbetrag (USD)**, denselben Handel in der
Wertpapierwährung. Eine geänderte Stückzahl, ein geänderter Preis, eine Gebühr,
eine Steuer oder ein geänderter Typ trägt in alle drei ein, was die neuen
Zahlen zum Kurs dieser Buchung ergeben, und ein Hinweis nennt diesen Kurs. Ein
geänderter Betrag trägt die beiden anderen ein. Speichern übernimmt, was in den
Feldern steht: weicht die Abrechnung des Brokers ab, gelten ihre Zahlen.
Beispiel: 10 Stück zu 181,818 EUR, 1.818,18 EUR für 2.000,00 USD. Auf 5 Stück
korrigiert, trägt die Buchungsleiste 909,09 EUR, 909,09 EUR und 1.000,00 USD
ein. Bleibt eines davon leer, wird das Speichern auf diesem Feld abgelehnt,
ebenso bei einem Betrag, der nicht zu den Zahlen passt. Eine Buchung, die ein
älterer Import ohne ihren Geldbetrag gespeichert hat, zeigt neben den beiden
einen leeren **Betrag (EUR)**; eine geänderte Zahl trägt alle drei ein. Ein
Wertpapier in einer dritten Währung, etwa GBP, lässt **Abrechnungsbetrag
(GBP)** leer: Der gespeicherte Betrag ist in USD, also die Zahl der Abrechnung
eintragen. Vor dieser Regel (Issue #1669, ADR-0053) behielt eine solche
Korrektur das Geld aller 10 Stück; die Datenqualitätsprüfung *cash mismatch*
nennt diese Buchungen.

**Eine Buchung ohne Abrechnungsangaben korrigieren** (Issue #1335). Ein
Import, der vor der Ableitung der Abrechnungsangaben durch das Nachladen der
Wechselkurse lief, kann einen Kauf oder Verkauf eines USD-Wertpapiers von einem
EUR-Konto in EUR und ohne Abrechnungsangaben gespeichert haben. Die
Buchungsleiste öffnet eine solche Zeile in der Währung, in der sie gespeichert
ist: „Preis (EUR)“, kein Abrechnungsblock, „Währung: EUR“ und ein Hinweis, dass
die Buchung noch keinen Gegenwert in der Wertpapierwährung hat. Speichern
korrigiert Stückzahl, Preis, Gebühren, Steuern, Datum und Notiz in EUR und bucht
die Zeile nie als USD um. Kann das Nachladen den Gegenwert ableiten, nennt der
Hinweis den Weg: **Historische Wechselkurse nachladen** unter Konten &
Depots → [*Wechselkurse*](/de/handbook/accounts-and-depots.html#wechselkurse-1620). Sind die Abrechnungsangaben gespeichert, öffnet die Zeile wie jeder
andere importierte Handel über zwei Währungen (ADR-0015, Ergänzung vom
01.11.2026).

**Geldbetrag und Abrechnung stimmen überein** (Issue #395). Ein
währungsübergreifender Kauf hält den bewegten Geldbetrag fest (`gross_amount`,
einschließlich Gebühren und Steuern) und daneben den Handelswert in der
Kontowährung (`settlement_amount`); ein Verkauf den zugeflossenen Betrag, nach
Gebühren und Steuern. Seit Sprint 15 wird eine Buchung abgelehnt, wenn beide um
mehr als einen Cent auseinanderliegen — beim Kauf muss der Geldbetrag die
Abrechnung plus Gebühren und Steuern sein, beim Verkauf die Abrechnung abzüglich
dieser — und die Meldung nennt den Betrag, den die Abrechnung ergibt. Die Prüfung
läuft beim Erfassen einer Buchung und bei einer Änderung, die einen dieser
Beträge oder die Art ändert; das Bearbeiten der Notiz oder des Datums einer
älteren Buchung wird deswegen nie abgelehnt. Ältere Buchungen, die die Regel
verfehlen, listet diese Abfrage auf — nur lesend, nichts wird geändert:

```bash
docker compose exec db psql -U portfolixir portfolixir_prod -c "
SELECT id, date, type, gross_amount, settlement_amount, fees, taxes
FROM transactions
WHERE type IN ('buy', 'sell')
  AND settlement_amount IS NOT NULL AND gross_amount IS NOT NULL
  AND abs(gross_amount - CASE type
        WHEN 'buy' THEN settlement_amount + coalesce(fees, 0) + coalesce(taxes, 0)
        ELSE settlement_amount - coalesce(fees, 0) - coalesce(taxes, 0)
      END) > 0.01
ORDER BY date, id;"
```

Eine aufgelistete Buchung zu korrigieren ist eine Entscheidung über die eigenen
Aufzeichnungen: ihre Beträge in der Transaktionshistorie oder über die API
bearbeiten.
