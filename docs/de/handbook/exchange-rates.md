---
layout: docs
title: Wechselkurse und Bewertung
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Wechselkurse und Bewertung."
lang: de
lang_en: /handbook/exchange-rates.html
lang_de: /de/handbook/exchange-rates.html
kind: lookup
order: 8
---

## Was du hier siehst

Hier steht, wie die Werte auf den Dashboards, unter Wertpapiere und Konten & Depots zustande kommen; was von jeder Währung gespeichert ist und die Schaltflächen, die mehr holen, stehen unter Konten & Depots, Abschnitt Wechselkurse. Jede Position wird zu ihrem neuesten Preis bewertet, einem gespeicherten Schlusskurs oder deinem letzten eigenen Kauf oder Verkauf, und zu Kursen, die gegen den Euro gespeichert sind, in die Basiswährung des Portfolios umgerechnet; die Kurse für eine importierte Historie kommen von selbst im Hintergrund. Ein Kurs, der älter ist als die Datenqualitäts-Schwelle, steht als „veraltet“ mit seinem Datum da. Eine Position ohne Preis oder ohne Wechselkurs wird als nicht bewertet genannt, statt als null zu zählen. Cash gehört zum Portfolio: das gesamte Cash, der Gesamtwert inklusive Cash und die Cash-Quote, Cash als Anteil am Ganzen. Den Saldo eines externen Kontos setzt du direkt mit „Saldo setzen“, und seine Liquiditätsrolle entscheidet, ob es als verfügbares Cash zählt.

{% include screenshot.html name="lookup-exchange-rates" alt="Die Datenhinweise des Dashboards Bestände: die Positionen und Verrechnungskonten ohne Wechselkurs, jedes mit seinem Betrag in der eigenen Währung, und Wechselkurse nachladen" caption="Was kein gespeicherter Wechselkurs bewertet, fehlt in den Summen und wird hier genannt." %}

## Was du tun kannst

- [Eine Position ohne Wechselkurs in die Summen holen](/de/handbook/accounts-and-depots.html#wechselkurse-1620)
- [Die historischen Kurse für eine importierte Historie nachladen](/de/handbook/accounts-and-depots.html#wechselkurse-1620)
- [Die Positionen finden, deren Kurs veraltet ist](#wechselkurse-und-bewertung)
- [Den Saldo eines externen Kontos aus der Banking-App übernehmen](#cash-und-cash-quote)
- [Festlegen, ob ein Konto als freies Cash, Kreditlinie oder Reserve zählt](#cash-und-cash-quote)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Wechselkurse und Bewertung

Portfolios können Wertpapiere und Cash in mehreren Währungen halten. Wechselkurse
werden gegen einen EUR-Hub gespeichert (mit Synchronisierung der Europäischen
Zentralbank), und andere Paare werden darüber trianguliert. Die Live-Bewertung des
Portfolios rechnet den Marktwert jeder Position und jeden Cash-Saldo in die
Basiswährung des Portfolios um.

**Die historischen Wechselkurse kommen von selbst** (Issue #1120). Die
geplante Synchronisierung holt nur die Kurse des Tages. Ist eine Buchung, ein
Verrechnungskonto oder ein gehaltenes Wertpapier in einer anderen Währung vor
dem frühesten gespeicherten Kurs dieser Währung datiert — typischerweise bei
einer aus Portfolio Performance importierten Historie, auch bei einer von
einem Euro-Konto gekauften Dollar-Aktie —, holt die Instanz die
historische EZB-Reihe von selbst, einmal, im Hintergrund: nach dem Start
(direkt nach den Kursen des Tages) und nach einem Import. Niemand muss etwas
drücken, und der Import wartet nicht darauf. Ist sie gelaufen, wird die
Historie ab ihrem ersten Tag bewertet, und nichts bleibt bis zu einem ersten
Kurs außerhalb der Rendite (siehe *Performance (TTWROR)*). Das geht nicht ohne
Netzwerk, nicht bei abgeschalteten
Hintergrund-Downloads (`PORTFOLIXIR_BACKGROUND_FETCH=off`), nicht für eine
Währung, die die EZB nicht veröffentlicht, und nicht für eine Buchung vor
1999, wo die Reihe der EZB beginnt. Ein solcher Saldo zählt dann bis zum
ersten Kurs seiner Währung null und wird unter der Beitragstabelle genannt
(siehe *Beitrag je Position*). Für eine Währung, die die EZB nicht
veröffentlicht, und eine Buchung vor 1999 wird einmal geholt; die Instanz
versucht es nicht bei jedem Start erneut. Ohne Netzwerk versucht sie es beim
nächsten Start oder Import wieder. Von Hand holt **Historische Wechselkurse
nachladen** im Abschnitt
[Wechselkurse](/de/handbook/accounts-and-depots.html#wechselkurse-1620) von
Konten & Depots oder `scope=history` am Wechselkurs-Sync-Endpunkt und MCP-Tool
dieselbe Reihe.

**Die Trades eines ersten Imports bekommen ihre Abrechnungsbeine aus
demselben Lauf** (Issue #1196, ADR-0015). Ein Import speichert die beiden
Beine einer von einem Euro-Konto gekauften Dollar-Aktie (800,00 EUR und
1.000,00 USD bei 1 EUR = 1,25 USD, Kurs 0,800000) nur, wenn der Kurs ihres
Tages schon gespeichert ist; auf einer frischen Instanz ist er es noch
nicht. Hat das Nachladen der historischen Kurse, von selbst oder von Hand,
Kurse gespeichert, leitet derselbe Lauf die Beine jedes Kaufs und Verkaufs
ab, der in der Währung seines Kontos gebucht ist und keines davon
gespeichert hat. Der Handelsbetrag wird am Geld abgelesen, das die Buchung
bewegt hat (bei einem Kauf abzüglich Gebühren und Steuern, bei einem
Verkauf zuzüglich), oder ist Stückzahl × Preis, wo kein Geldbetrag erfasst
ist, und wird zum gespeicherten Kurs ihres Tages umgerechnet: genau das,
was der Import speichert, wenn der Kurs schon da ist. Jede abgeleitete
Buchung wird unter dem Systemakteur `settlement_backfill` im Journal
festgehalten. Eine Buchung, die schon ein Bein trägt oder in einer dritten
Währung bepreist ist, bleibt unberührt, ebenso eine, die während des Laufs
ein Bein bekommt oder gelöscht wird; eine Buchung, deren Tag noch keinen
Kurs hat, bekommt keines und wird gezählt. Zwei Fälle lassen einen Trade
bis zum nächsten Nachladen von Hand oder zur Aufgabe ohne Beine: ein
Import, der angewendet wird, während das Nachladen seine Kurse speichert,
und Kurse aus der täglichen Synchronisierung, die keine Beine ableitet.
Eine Buchung, die das Hauptbuch ablehnt, hält die Ableitung an; die Kurse
bleiben gespeichert. Nach einem angehaltenen automatischen Lauf versucht es
die Instanz nicht von selbst erneut (seine Währungen gelten als geholt),
also leitet ein Nachladen von Hand oder
`mix portfolixir.backfill_settlement_legs` den Rest ab. Ein solcher Trade
gilt dann als nicht verfügbar, nie als falsch.

Jede gehaltene Position wird zu ihrem **Preis von heute** bewertet, der einen
Regel, die auch die Performance-Kurve für jeden Tag liest (ADR-0010,
Ergänzung vom 2026-12-03; Issue #1508): die **neueste Beobachtung** bis heute
gewinnt — ein gespeicherter Schlusskurs, ein eigener Kauf oder Verkauf zu
seinem Preis **in irgendeinem Portfolio** oder eine zu einem Preis gebuchte
Einlieferung, wo nichts das Wertpapier vorher bepreist hat — und an einem Tag
gewinnt ein Schlusskurs vor dem Preis einer Buchung. Ein Kauf oder eine
Einlieferung zum Preis 0 — eine Gratisaktie, eine Abspaltung — ist kein
Preis, wie ein Schlusskurs von 0 keiner ist: die Position behält ihren
Schlusskurs oder bleibt ohne einen unbewertet. Ein Verkauf oder eine
Auslieferung zu 0, eine Ausbuchung, bepreist den Rest weiterhin. Ein Kauf
oder Verkauf ist eine Preisbeobachtung, genau so, wie Portfolio Performance Preise aus
Buchungen ableitet, sodass ein frisch importiertes Portfolio nicht mit null
bewertet wird, während Kurse noch geholt werden, und eine Position, die nach
ihrem letzten Schlusskurs gekauft oder verkauft wurde, bis zum nächsten
Schlusskurs zum Preis dieses Handels bewertet wird. Die Buchungen sind bewusst
die aller Portfolios: die Portfoliosummen und die Wertpapier-Detailansicht
lösen Preise mit derselben Logik auf, sodass die beiden Ansichten nie uneinig
sein können, ob ein Preis existiert. Weil die Bewertung und die
Performance-Kurve dieselbe Regel lesen, stimmen der Gesamtwert der
**Kennzahlen** und der Wert der Kurve für heute überein. Positionen, die
eine Buchung bepreist,
tragen `price_source: "trade"` in der API und werden in `trade_priced_count`
gezählt; der Abschnitt **Datenhinweise** nennt sie in einem Hinweis und die
Detailansicht nennt den Preis, mit dem bewertet wird.

Eine bepreiste Position, deren Kursquelle versiegt ist, ist der leisere
Fall: ihr letzter Schlusskurs bewertet sie weiter, als wäre er von heute.
Jede Position trägt deshalb das Datum, von dem ihr Preis stammt
(`price_date` in der API), die Bewertung zählt die gehaltenen Positionen,
deren Kurs älter ist als die Datenqualitäts-Schwelle (`stale_priced_count`),
und der Abschnitt **Datenhinweise** nennt sie mit diesem
Datum und dem Mittel: das Wertpapier als **eingestellt** markieren, wenn
seine Notierung endete, oder seine Kurse synchronisieren — und einmal
eingestellt, verlässt die Position Zählung und Befund, weil ihr alter
Schlusskurs dann erwartet ist. Dieselbe Schwelle markiert den Kurs überall
dort, wo er gelesen wird: ein älterer Kurs zeigt „veraltet · Datum" unter
dem Kurs in der Zeile der Wertpapierliste und im Kopf des Wertpapiers sowie
neben dem Wert im Abschnitt **Positionen**, in Achtung-Ton
mit Glyphe und Wort, und die Tagesänderung zeigt „—" statt einer aus einem
veralteten Schlusskurs berechneten Änderung. Das
Eingestellt-Kennzeichen ist zugleich das, worauf die Performance-Zahl
reagiert — der veraltete Kurs einer eingestellten Position gilt nicht mehr
als Marktbeobachtung, eine spätere Buchung stellt also die Basis neu fest,
statt die Lücke als Rendite zu melden (ADR-0010, Ergänzung vom 2026-09-15).
Eine Einlieferung oder Auslieferung mit gebuchtem Preis wird im
Performance-Lauf zu diesem Preis bewertet, sodass ein Totalverlust, der zu 0
ausgebucht wurde, als der Verlust erscheint, der er ist.

Eine Position mit weder Kurs noch Handelspreis oder ohne Kurspfad zur
Basiswährung wird als unbewertet gemeldet, sodass ein fehlender Preis oder
Kurs nie still den Gesamtwert oder die Gewichte verzerrt. Die beiden Fälle
werden ehrlich getrennt gemeldet (`unvalued_reason` in der API): **gar kein
Preis** (nichts auflösbar — kein Kurs und kein eigener Handel) oder **Preis
bekannt, aber kein Wechselkurs gespeichert** — der native Preis wird
weiterhin mit seiner Währung angezeigt, und eine Wechselkurs-Synchronisierung
holt die Position in die Summen. Eine Position mit Preis, aber ohne
Wechselkurs zählt in den Basiswährungs-Summen als *nicht bewertet*. Die
Detailansicht zeigt die passende Statuszeile ("Nicht in den Summen
berücksichtigt — …"), sodass beide Ansichten einen fehlenden Wert gleich
erklären.

### Cash und Cash-Quote

Cash ist Teil des Portfolios, kein Nachgedanke. Jedes Portfolio hat ein oder
mehrere Geldkonten, und die Live-Bewertung meldet das **gesamte Cash**, den
**Gesamtwert inklusive Cash** und die **Cash-Quote** — Cash als Anteil am
Gesamtportfolio — Liquidität und trockenes Pulver auf einen Blick,
umgerechnet in die Basiswährung des Portfolios.

Das Verrechnungs-Cash eines Depots bleibt von selbst aktuell: Käufe, Verkäufe,
Dividenden, Zinsen, Gebühren und Steuern bewegen es, sobald diese
Transaktionen erfasst werden, sodass das zum Investieren gehörende Cash keine
separate Pflege braucht.

Für externe Konten (ein Girokonto, Sparkonto, ein Geschäftskonto) ist das Ziel
Sichtbarkeit ohne Buchhaltung. Statt jede Buchung zu spiegeln, wird der
**Saldo eines Kontos direkt gesetzt** — die Zahl, die die Banking-App zeigt,
erfasst als datierter **Snapshot** (der Dialog **Saldo setzen** an der
Kontozeile auf Konten & Depots, `POST /api/v1/cash_accounts/:id/balance`
oder das MCP-Tool `cash_accounts.set_balance`). Der Saldo verankert sich dann an diesem Betrag, und
nur Buchungen mit einem Datum strikt nach dem Snapshot verändern ihn; so braucht
Geld zwischen eigenen Konten zu verschieben keine Übertragungsbuchung — jeder
Saldo wird nur ab und zu neu angegeben. Der Betrag darf negativ sein (ein
Überziehungskredit), und derselbe Snapshot kann später automatisch über die API
befüllt werden (ein Skript oder ein nur lesender Bankexport) — ohne Portfolixir in
eine Banking-App zu verwandeln. Dies folgt dem in
[ADR-0009](/decisions/0009-cash-as-balance-snapshots.html) festgehaltenen Entwurf.

Jedes Geldkonto trägt eine **Liquiditätsrolle** (`liquidity_role`; der Selektor
sitzt neben dem Konto auf der Seite Konten & Depots, und das ⓘ an ihrem
Spaltenkopf — in der Kartenansicht, wo der Kopf verborgen ist, steht die
Beschriftung *Liquiditätsrolle* neben dem Selektor und das ⓘ daneben
(#1085, #1145) — sagt in einem Satz, wie jede Rolle zählt). Sie ist einer von drei Werten:
**free cash** (Standard — echtes verfügbares Cash), **credit line** (eine
Überziehungs- oder Lombard-Linie, deren negativer Saldo eine Verbindlichkeit ist
und deren ungenutzter Rahmen nie Liquidität ist) oder **reserve** (ein
sichtbarer, aber ausgeschlossener Topf, z. B. ein Geschäftskonto). Nur
free-cash-Konten mit nicht-negativem Saldo zählen als verfügbares Cash und gehen
in die Cash-Quote ein; eine Kreditlinie zählt nie (auch bei positivem Saldo —
der Typ schlägt das Vorzeichen), und eine Reserve ist immer ausgeschlossen. Jedes
Konto bleibt im gesamten Cash, sodass eine gezogene Kreditlinie das
Nettovermögen korrekt mindert, aber die Quote wird nur über das verfügbare Cash
berechnet und meldet nie Schein-Liquidität. Der Abschnitt
**Verrechnungskonten** dämpft nicht verfügbare Zeilen und beschriftet sie
mit ihrer Rolle.
