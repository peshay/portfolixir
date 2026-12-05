---
layout: docs
title: Audit-Journal
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Audit-Journal."
lang: de
lang_en: /handbook/audit-journal.html
lang_de: /de/handbook/audit-journal.html
kind: lookup
order: 22
---
## Audit-Journal

Jede Änderung an Finanzdaten wird in einem append-only Audit-Journal in derselben
Datenbanktransaktion wie die Änderung selbst festgehalten, sodass jedes Anlegen,
Bearbeiten oder Löschen zurechenbar (wer und wann) und durch Einsicht
nachvollziehbar bleibt (Werte vorher/nachher) — das Sicherheitsnetz dafür, einen
Agenten über die API/MCP schreiben zu lassen. Marktdaten-Synchronisierung (Kurse
und Wechselkurse) ist betrieblich und wird nicht journalisiert. Das Journal ist
über `GET /api/v1/journal` und das passende MCP-Tool `portfolixir.journal.list`
abfragbar (siehe [API und MCP](/de/integration/api-and-mcp.html)). Es deckt jeden
Bereich ab, der Finanzdaten schreibt: Wertpapiere und die Kurse, die jemand
eingibt, Portfolios, Geldkonten und Depots, Buchungen (auch die eines Imports),
Klassifizierungen und SOLL-Pläne, Steuerdaten, Recherche-Notizen und Termine,
eigene Regeln, Zusammenführungen, Buckets und Views sowie die
Standard-Ansicht, mit der die Seiten öffnen. Ein Logo, das jemand setzt,
entfernt oder erneut suchen lässt, nennt, wer es war; nur die Logo-Suche im
Hintergrund wird als Systemjob journalisiert.

**Die Seite Audit-Journal** (`/journal`, der letzte Eintrag der Gruppe
Pflege im Menü) zeigt dasselbe Journal auf dem Bildschirm.
Sie listet jeden Eintrag, die neuesten zuerst: die Zeit in UTC auf die
Sekunde, wer die Änderung machte (Operator, Agent mit dem Namen des Tokens
darunter, Import oder System), den Vorgang (Angelegt, Geändert, Gelöscht,
Angelegt oder ersetzt) und den Eintrag — seine Art, seine ID und seinen
Namen — als Link auf die Seite, auf der er steht, wo es eine gibt (eine
Buchung hat keine eigene Seite und verlinkt die Historie). Die Spalte
Änderung nennt jedes geänderte Feld in einer Zeile, „name: ~~Festgeld~~ →
Festgeld Plus“, darunter eingeklappt unter „Gespeicherte Werte“ die
gespeicherten Werte vorher und danach, beschränkt auf die geänderten
Felder; ein angelegter Eintrag klappt jeden gespeicherten Wert ein, und ein
Löschen liest sich „gelöscht, mit allen Werten“ und klappt jeden Wert ein,
den der Datensatz hatte. Chips filtern nach Akteur und nach Vorgang, eine
Auswahl nach Art, ein Datumsfeld „Seit“ daneben behält die Einträge, die
nach Beginn dieses Tages (UTC) geschrieben wurden, und ein Kästchen bezieht
gespeicherte Was-wäre-wenn-Schreibvorgänge ein; „Nur dieser Eintrag“ neben einer Zeile
listet die Geschichte genau dieses Eintrags. Das sind genau die Filter der
API, und jeder steht in der Adresse
(`/journal?actor_type=api_token_rw&operation=delete`), sodass ein Link, den
ein Agent übergibt, die Zeilen öffnet, die er gelesen hat, und Seite und
API dieselben Einträge listen. Einen Schnitt, den der Agent übergibt, öffnet
die Seite als sich selbst, ein Datum (`/journal?since=2026-10-28`) oder
einen Zeitpunkt, seinen Cursor eingeschlossen; sie listet diesen Ausschnitt
neueste zuerst, wo die API ihn älteste zuerst beantwortet. Die Basiszeile
nennt Reihenfolge, Schnitt („seit 28.10.2026 (UTC)“), Anzahl, Filter und
dass die Zeiten in UTC stehen. Die Seite zeigt die neuesten 100; „Ältere
Einträge zeigen“ fügt jeweils eine Seite hinzu, innerhalb des Schnitts, bis
zum Maximum der API von 1000, darüber hinaus erreicht ein Filter oder ein
späteres „Seit“ ältere Einträge. Auf dem
Telefon ist jeder Eintrag eine zweizeilige Zeile. Die Seite liest nur;
nichts auf ihr ändert das Journal.

Das Löschen eines Geldkontos, eines Depots oder eines Wertpapiers nimmt nie
stillschweigend etwas mit (ADR-0050 §11). Eine Zeile, auf die noch Buchungen
verweisen — bei einem Wertpapier auch Kurse, Recherche-Notizen oder
Ereignisse —, wird gar nicht gelöscht: Der Weg ist dann, sie mit der Zeile
zusammenzuführen, die bleibt. Bei einer unreferenzierten Zeile werden
Bucket-Verknüpfungen, Positions-Overrides und Kategorie-Zuordnungen vorher
entfernt, jeweils über ihren eigenen journalisierten Schreibpfad, sodass das
Journal jede Mitgliedschaft zeigt, die das Löschen beendet hat. Ein Löschen,
das auf eine gleichzeitige Änderung durch einen anderen Schreibvorgang trifft,
behält die Zeile und sagt es auf der Seite — „\<Name> wurde während des
Löschens geändert; nichts wurde gelöscht. Bitte erneut versuchen.“ —, ein
erneuter Versuch entscheidet; über die API ist es ein `409`, und nichts wird
gelöscht.
