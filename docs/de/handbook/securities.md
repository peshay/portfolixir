---
layout: docs
title: Wertpapiere und Kurse
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Wertpapiere und Kurse."
lang: de
lang_en: /handbook/securities.html
lang_de: /de/handbook/securities.html
kind: lookup
order: 4
---

## Was du hier siehst

„Wertpapiere“, im Menü unter „Entdecken“, ist der Katalog aller
Wertpapiere, die du verfolgst. Die Liste zeigt jedes mit seinen Kennungen,
seiner Anlageklasse und seinem letzten Kurs. Die Chips darüber grenzen sie
ein — „Im Bestand“, „Ohne Bestand“, „Ohne Anlageklasse“, „Kurs veraltet“,
„Kein Kurs“, „Kein Wechselkurs“ und „Währung abweichend“, dann je ein Chip
für jede verwendete Währung und Anlageklasse —, und „Weitere Filter“ hält
den Rest bereit. Der Knopf + legt ein neues Wertpapier an, „Kurse
aktualisieren“ holt die neuesten Kurse.

Ein Klick auf eine Zeile öffnet das Wertpapier unter der Liste, zuerst auf
„Übersicht“: letzter Kurs, Tagesänderung, Kursrendite über ein Jahr, die
Stückzahl in deinem Bestand, der Wert der Position und ihr unrealisiertes
Ergebnis. Die weiteren Tabs heißen Diagramm, Transaktionen, Trades, Kurse,
Bestände, Klassifizierungen, Research, Nachrichten, Prognosen und Termine.

{% include screenshot.html name="lookup-securities" alt="Die Wertpapierliste mit ihren Filter-Chips, darunter ein Wertpapier, geöffnet auf dem Tab „Übersicht“ mit seinen sechs Zahlen und einem kleinen Kursdiagramm" caption="Die Chips über der Liste grenzen sie ein; eine Zeile öffnet ihr Wertpapier darunter." %}

## Was du tun kannst

- [Ein Wertpapier suchen und anlegen](#kurshistorie)
- [Deine Wertpapiere aus Portfolio Performance importieren](/de/guides/first-import.html)
- [Die Liste nach Bestand, Währung, Anlageklasse oder Datenqualität filtern](#verlinkbare-filter)
- [Wertpapiere ohne Anlageklasse finden und ihnen eine geben](#nicht-klassifizierte-wertpapiere-finden-und-korrigieren)
- [Das Kursdiagramm mit deinen Käufen, Verkäufen und dem Einstandspreis lesen](#wertpapier-detailchart)
- [Einen Aktiensplit erfassen](#wertpapier-detailchart)
- [Ein doppelt angelegtes Wertpapier zusammenführen](#ein-doppeltes-wertpapier-zusammenführen-adr-0050-9)
- [Ein Research-Log zu einem Wertpapier führen](#tab-research-das-research-log-des-wertpapiers)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Wertpapiere

Jedes Wertpapier ist ein erstklassiges Objekt mit stabilen Identitätsfeldern und
Markt-Metadaten. Sie bilden die Basis für alle Transaktions- und
Bestandsberechnungen.

#### Inferenz der Anlageklasse

Jedes Wertpapier hat eine **Anlageklasse** (asset class). Eine am Wertpapier
gespeicherte Klasse gewinnt immer: `Security.effective_asset_class/1` gibt sie
unverändert zurück. Nur bei einem Wertpapier ohne gespeicherte Klasse wird
eine beim Lesen abgeleitet, aus seinem **Namen** und, für Krypto, seinem
**Ticker**. Die ISIN gehört nicht zu den Signalen: Ihr Aufbau allein sagt
nicht, um welche Art Instrument es sich handelt (#408), deshalb übergeht die
Inferenz sie bis auf die letzte Regel unten. Die Regeln laufen in dieser
Reihenfolge, und die erste, die greift, entscheidet:

1. **government_bond** — der Name sagt, dass es eine Staatsanleihe ist:
   Bundesrepublik, Bundesanleihe, Bundesobligation, Bundesschatz,
   Staatsanleihe, Treasury Note, Treasury Bond, Treasury Bill, Government
   Bond, Sovereign Bond, „Republic of“, „Kingdom of“ oder „Anleihe“ am Anfang,
   gefolgt von einem Land (Australien, Belgien, Deutschland, Frankreich,
   Italien, Kanada, Niederlande, Norwegen, Österreich, Singapur, Spanien, USA,
   Vereinigte Staaten, United States).
2. **etf** — der Name trägt ETF, UCITS ETF, U.ETF, UETF, ETC, ETN oder ETP als
   Wort.
3. **crypto** — der ganze Name ist ein bekannter Coin (Bitcoin, Ethereum,
   Ether, Solana, Cardano, Polkadot, Litecoin, Chainlink, Ripple, XRP,
   Dogecoin, Avalanche, Tron), oder der Ticker ist ein bekanntes Symbol (BTC,
   ETH, SOL, ADA, DOT, LTC, LINK, XRP, DOGE, AVAX, TRX), allein oder mit einer
   Währung nach Bindestrich oder Punkt (`BTC-EUR`).
4. **commodity** — ein physisch hinterlegtes Edelmetallprodukt (EUWAX Gold,
   Xetra-Gold, Physical Gold, Physical Silver, Physical Platinum, Physical
   Palladium, Gold Bullion) oder ein Name, der nur ein Metall ist: Gold,
   Silber, Silver, Platin oder Platinum. Ein Unternehmen mit einem Metall im
   Namen („Muster Gold Corp“) greift hier nicht und geht weiter zur
   Aktien-Regel.
5. Ein **strukturiertes oder Hebelprodukt**, jeweils als eigene Klasse. Diese
   Regeln kommen vor den Aktien, weil solche Namen oft auch die Rechtsform
   eines Emittenten tragen:
   - **knock_out** — Turbo, allein oder mit einem Buchstaben dahinter
     (TurboC, TurboP), Knock-Out, KO, Mini Future, O.End, Open End Turbo,
     WAVE, Unlimited Turbo;
   - **discount_certificate** — DiscC, DiscP, Discount-Zertifikat, Discount
     Cap;
   - **warrant** — Optionsschein, Warrant;
   - **factor_certificate** — Faktor;
   - **reverse_convertible** — Aktienanleihe, Reverse Convertible;
   - **bonus_certificate** — Bonus-Zertifikat, Bonus Cap;
   - **express_certificate** — Express-Zertifikat;
   - und zuletzt ein bloßes Call oder Put, das Broker als Kürzel für einen
     Optionsschein verwenden, also ebenfalls ein **warrant** („Turbo Call“
     bleibt ein Knock-out).

   Eine allgemeine Derivate-Klasse gibt es nicht: Ein Zertifikat, auf das
   keines dieser Wörter passt (etwa ein Indexzertifikat), bleibt ohne Klasse.
6. **bond** (#1127) — der Name sagt, dass es eine Anleihe ist: Anleihe,
   Schuldverschreibung oder Pfandbrief, auch als letzter Teil eines
   zusammengesetzten Worts (Unternehmensanleihe, Inhaberschuldverschreibung,
   Hypothekenpfandbrief, nicht aber Anleihenfonds), oder Notes, Obligation
   oder Obligationen als Wort — **und** kein Wort eines strukturierten
   Produkts (die Ausschlüsse der Regel 7; ein Zertifikat ist rechtlich
   ebenfalls eine Schuldverschreibung). Sie kommt vor den Aktien, weil der
   Name einer Anleihe oft die Rechtsform ihres Emittenten trägt („Muster SE
   Anleihe 2030“). „Bond“ gehört nicht zu den Wörtern, weil Firmennamen es
   tragen, ebenso wenig ein bloßer Kupon mit Jahr („Muster AG 4,10%
   2028/2033“), den auch Aktien und Fonds tragen; Aktienanleihe,
   Bundesanleihe und einen Namen mit ETF-Kennung entscheiden die Regeln
   davor.
7. **equity** — der Name trägt eine Aktien- oder Rechtsform-Markierung —
   Registered Shares, Reg. Shares, Registered Part. Shares, Inhaber-Aktien,
   Namens-Aktien, Vorzugsaktien, Actions, Aandelen, Common Stock, Inc., Corp.,
   Corporation, Company, Co., Ltd., AG, SE, PLC, S.p.A., S.A. oder SA, S.A.S.
   oder SAS, SA/NV,
   Aktiengesellschaft, A/S, ASA, KGaA, Azioni, Acciones, Aktier — oder eine
   Hinterlegungsschein-Markierung (ADR, Sp.ADR, GDR, Depos. Receipts) oder
   INH.ON, **und** kein Wort eines strukturierten Produkts (Turbo, Disc,
   Discount, Call, Put, Optionsschein, Zertifikat, O.End,
   Em.-u.Handelsg.mbH).
8. **fund** — der Name trägt einen Fondsanbieter (iShares, Vanguard, Lyxor,
   Amundi, AIS-AM, Xtrackers, SPDR, Invesco, WisdomTree, VanEck, Fidelity,
   Deka), und keine Regel oben griff; ein Name, der zusätzlich eine
   Rechtsform trägt, ist nach Regel 7, die vorher läuft, eine Aktie.
9. **equity, aus dem Logo** (#408) — ein Wertpapier, das keine Regel
   aufgelöst hat und das eine ISIN **und** ein gespeichertes Firmen-Logo hat,
   gilt als Aktie: Die Logo-Suche hat schon entschieden, dass es ein
   Unternehmen ist, und die ISIN kennzeichnet ein börsennotiertes Instrument.
10. Sonst hat das Wertpapier keine Klasse: Es ist nicht klassifiziert.

Die Regeln unterscheiden nicht zwischen Groß- und Kleinschreibung, und die
meisten passen nur auf ganze Wörter. Seit Issue #1078 gilt das auch für die
Rechtsformen „S.A.“, „SA“, „S.A.S.“, „SAS“, „Actions“ und „Aandelen“, ein
Name, der bloß die Buchstaben „sa“, „actions“ oder „aandelen“ enthält
(„Global Transactions Group“, „Muster Aandelenfonds“), gilt also nicht als
Aktie; und für die kurzen Ausschlusswörter (Turbo, Disc, Discount, Call oder
Calls, Put oder Puts, O.End, Em.-u.Handelsg.mbH), ein Unternehmen, dessen
Name bloß „put“ oder „disc“ enthält („Muster Computer Corp“), gilt also als
Aktie. Einige Markierungen passen weiterhin so, wie sie geschrieben sind,
auch innerhalb eines längeren Tokens: die Aktien-Markierungen Registered
Shares, Reg. Shares, Registered Part. Shares, Inhaber-Aktien, Namens-Aktien,
Vorzugsaktien, Common Stock, S.p.A., SA/NV und Depos. Receipts sowie die
Ausschlüsse Optionsschein und Zertifikat, ein „Indexzertifikat“ oder
„Optionsscheine“ bleiben also ausgeschlossen. Eine Kurzform, die ein
Produktwort mit einem anderen verschmilzt, etwa „TurboCall“ oder „CallOS“,
wird nicht erkannt: Ein solcher Name wird nach seinen übrigen Wörtern
gelesen, und eine Rechtsform darin macht ihn zur Aktie. Die Klasse von Hand
zu setzen, klärt jeden Fall, den die Regeln verfehlen.

**Wann eine Klasse gespeichert wird.** Die Klasse wird nicht nur beim Lesen
abgeleitet. Jedes Anlegen oder Ändern der Stammdaten eines Wertpapiers — in
der App, über die API oder MCP oder durch einen Import — speichert die
Klasse, die die Regeln 1–8 ergeben, solange noch keine gespeichert ist (die
Logo-Regel läuft nur beim Lesen), und das Speichern des Formulars eines
Wertpapiers speichert die Klasse, die das Formular zeigt, ob abgeleitet oder
nicht. Eine gespeicherte Klasse, gleich wer sie gespeichert hat, wird
unverändert zurückgegeben; eine spätere Verbesserung einer Regel erreicht
dieses Wertpapier also **nicht**. Eine verbesserte Regel erreicht nur die
Wertpapiere ohne gespeicherte Klasse: die, auf die beim letzten Schreiben
keine Namensregel passte (die Logo-Regel kann sie beim Lesen noch auflösen),
und die, die mit **Zuordnung entfernen** im eingebauten Anlageklassen-Baum
(Klassifizierungen) auf automatisch zurückgesetzt wurden — das leert die
gespeicherte Klasse, ohne eine abzuleiten.

##### Nicht klassifizierte Wertpapiere finden und korrigieren

Eine Suche oder Filterkombination ohne Treffer zeigt einen
*Keine-Treffer*-Zustand, der die Suche bzw. die aktiven Filter benennt — die
Bedienelemente bleiben sichtbar; der Onboarding-Hinweis „noch keine
Wertpapiere" erscheint nur bei leerer Datenbank.

Die Wertpapierliste akzeptiert einen Filter **„ist nicht klassifiziert“** auf
der Anlageklasse-Spalte (`operator: :is_nil`), dieselbe Bedingung wie der Chip
**Ohne Anlageklasse**: Er trifft jedes Wertpapier **ohne gespeicherte
Klasse**, ob eine Regel eine ableitet oder nicht, denn eine abgeleitete Klasse
ist eine Vermutung und keine erklärte Tatsache (#700). Eine solche Zeile zeigt
ihre abgeleitete Klasse, als abgeleitet markiert (≈), oder nichts, wenn keine
Regel griff, und in beiden Fällen ein eingebettetes
**Schnellzuweisungs-Dropdown**, sodass sich die Klasse direkt aus der Liste
setzen lässt, ohne die Wertpapier-Detailseite zu öffnen. Eine Zeile mit
gespeicherter Klasse zeigt sie als einfaches Badge.

Eine gespeicherte Klasse ist eine dauerhafte Überschreibung: einmal gesetzt, wird
sie von `effective_asset_class` zurückgegeben, unabhängig davon, was die
Heuristiken erzeugen würden, sodass die Schnellzuweisung künftige
Heuristik-Änderungen überlebt.

##### Buchstaben-getrennte Namen aus Portfolio Performance

Portfolio Performance exportiert Namen manchmal mit einem Leerzeichen zwischen
jedem Zeichen — z. B. `I b e r d r o l a S . A . A c c i o n e s`. Der
JSON-Parser erkennt dieses Muster (jedes durch Leerzeichen getrennte Token ist
ein einzelnes Zeichen, mindestens vier Tokens) und führt die Tokens zusammen,
bevor die Heuristiken laufen, sodass Rechtsform-Suffixe auch aus solchen
Exporten zuverlässig erkannt werden. Ein Name mit einem längeren Wort bleibt,
wie die Datei ihn schreibt, egal wie viele Initialen und Zeichen er enthält:
`V + S AG` behält seine Leerzeichen und wird über sein `AG` als Aktie erkannt.

Eine frühere Version führte auch einen solchen Namen zusammen, wenn mehr als
die Hälfte seiner Tokens einzelne Zeichen waren; ein JSON-Import kann `V + S AG`
deshalb als `V+SAG` gespeichert haben. Von selbst wird nichts umbenannt; benenne
das Wertpapier um. Jeder Import behandelt beide Formen als einen Namen, also
bucht er weder unter dem alten noch unter dem berichtigten Namen etwas doppelt
und legt kein zweites Wertpapier an. Haben ein CSV- und ein JSON-Import je ein
Wertpapier pro Form hinterlassen, führe das eine in das andere zusammen (siehe
[Ein doppeltes Wertpapier zusammenführen](#ein-doppeltes-wertpapier-zusammenführen-adr-0050-9)).

#### Verlinkbare Filter

Der Filterzustand der Wertpapierliste liegt in der URL; jede gefilterte
Ansicht lässt sich als Lesezeichen speichern oder verlinken:

- `?q=…` — der Suchbegriff.
- `?holding=held|not_held` — der Bestandsstatus (die Chips *Im Bestand* /
  *Ohne Bestand*).
- `?filter[]=spalte:operator[:wert]` — ein oder mehrere Spaltenfilter, z. B.
  `?filter[]=asset_class:is_nil` (unklassifizierte Wertpapiere) oder
  `?filter[]=currency_code:eq:USD`. Die Operatoren entsprechen dem
  Filter-Popover; unbekannte Spalten oder Operatoren werden verworfen.
- `?cur[]=EUR&cur[]=USD` — die Währungs-Chips; mehrere kombinieren als
  Entweder-oder.
- `?class[]=etf` — die Anlageklassen-Chips, geschlüsselt auf die
  **effektive** Klasse (gespeichert oder abgeleitet), sie wählen also, was
  die Liste anzeigt.
- `?since=<ISO8601>` — der **Geändert-seit**-Schnitt (siehe unten); die Chips
  *Heute / 7 Tage / 30 Tage* schreiben hier ein konkretes ISO-Datum, sodass
  der Link bedeutet, was er beim Teilen bedeutete.
- `?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote|currency_mismatch|asset_class_outside_set`
  — die Datenqualitäts-Schnellfilter: kein Kurs in den letzten 7 Tagen
  (inklusive „gar kein Kurs"); gar kein Kurs; kein hinterlegtes Logo; *Kein
  Wechselkurs* (Issue #717): bepreist, aber ohne gespeicherten Kurs von
  seiner Währung zur Basiswährung, das Speichern des Kurses leert also die
  Menge; *Auf zwei Skalen bepreist* (Issue #1068): die Anleihen, die der
  Zwei-Skalen-Wächter nennt, in beiden Richtungen (siehe *Anleihen* unten),
  die Liste, die der Zwei-Skalen-Zähler der Übersicht öffnet; und *Kurs
  passt nicht zu Buchungen* (Issue #1101): die Wertpapiere, gehalten oder
  nicht, deren gespeicherte Kurse ihren eigenen Buchungen widersprechen
  (siehe *Ein Kurs,
  der nicht zu den Buchungen passt* unter Kurse und Charts), die Liste, die
  der Zähler der Übersicht für sie öffnet; und *Währung abweichend* (Issue
  #1415): die Wertpapiere, deren Kursanbieter bei der Synchronisierung, die
  sie gespeichert hat, eine andere Währung nannte als ihre eigene (siehe
  *Eine Antwort in einer anderen Währung wird abgelehnt* unter Kurse und
  Charts), die Liste, die der Zähler der Übersicht für sie öffnet. Die
  ersten drei und *Währung abweichend* lassen eine Benchmark und ein
  stillgelegtes Wertpapier in Ruhe: Ein ausverkauftes oder delistetes
  Wertpapier, das Sie stilllegen, verlässt sie, und die Katalogzahlen der
  Übersicht sinken mit ihm; reaktiviert, steht es wieder in denen, auf die es passt.
  *Währung abweichend* behält ein stillgelegtes Wertpapier, das Sie noch
  halten, wie *Kurs passt nicht zu Buchungen*: Sein Wert in der Summe ist so
  falsch wie zuvor. *Anlageklasse außerhalb der Liste* (Issue #1494) nennt
  die Wertpapiere, deren gespeicherte Anlageklasse keine der Klassen ist:
  den Schlüssel einer Gruppe des Anlageklassen-Baums (*Hebelprodukte*,
  *Anlageprodukte*), den eine Verschiebung speicherte, bevor eine solche
  Verschiebung abgelehnt wurde (siehe *Klassifizierungen* unten), oder
  einen anderen Code. Die Aufteilung nach Anlageklasse ordnet ein solches
  Wertpapier keiner Klasse zu. Die Liste sagt das über ihren Zeilen, mit der
  Abhilfe: Die Klasse jedes Wertpapiers selbst setzen, unter
  **Bearbeiten** oder per Verschieben im Baum *Anlageklasse*; nichts wird
  automatisch geändert. Sie behält eine Benchmark und ein stillgelegtes
  Wertpapier, und der Zähler der Übersicht für die gehaltenen öffnet sie.
  Dieselben Bedingungen sind im Filter-Bedienelement unter **Datenqualität**
  direkt wählbar — der Link von der Übersicht ist eine Abkürzung dorthin,
  nicht der einzige Weg. Die Zahlen der Übersicht öffnen jede Liste mit
  `holding=held` (dem Chip *Im Bestand*), ihr „(im Katalog n)" öffnet sie
  ohne (Issue #1417). Der Agent fragt genau dieselben Mengen über
  `GET /api/v1/securities?data_quality=…` und das Werkzeug
  `portfolixir.securities.list` ab; alle beruhen auf einer Definition, sodass
  eine Zahl N immer eine Liste von N adressiert.

**Die häufigen Filter sind One-Tap-Chips** (Issue #717): eine feste, benannte
Zeile über der Tabelle — *Im Bestand · Ohne Bestand · Ohne Anlageklasse ·
Kurs veraltet · Kein Kurs · Kein Wechselkurs · Währung abweichend*, dazu je
ein Chip pro genutzter
Währung und Anlageklasse. Chips sind Schalter; verschiedene Familien
kombinieren als UND, mehrere Chips der Währungs- oder Klassenfamilie als
Entweder-oder. Zwei davon tragen eine bewusste Unterscheidung: **Ohne
Anlageklasse** ist auf die *gespeicherte* Klasse geschlüsselt (eine nur
abgeleitete Klasse zählt weiter als unklassifiziert, denn eine Ableitung ist
eine Vermutung, kein festgehaltener Fakt), während die
**Anlageklassen-Chips** auf die *effektive* Klasse geschlüsselt sind — sie
wählen genau, was die Liste anzeigt. Der generische
Spalte/Operator/Wert-Baukasten ist hinter **Weitere Filter** am Ende der
Zeile zurückgestuft; er kann weiterhin alles ausdrücken, was er vorher
konnte, und trägt eine Anzahl, sobald er Bedingungen hält, die die Chips
nicht ausdrücken können — ein zurückgestuftes Bedienelement verbirgt nie
aktiven Zustand.

Suchen, einen Chip schalten oder Filter anwenden aktualisiert die URL;
die Auswahl eines Wertpapiers behält die aktiven Filter bei. Die
Datenqualitätszeile der Übersicht verlinkt mit vorangewendetem Filter
hierher.

**Geändert seit** (Issue #731) beantwortet „was hat sich zuletzt bewegt?"
aus demselben Schnitt, mit dem der Agent pollt: die Chips verengen die Liste
auf Wertpapiere, die strikt nach dem Schnitt angelegt oder geändert wurden —
nach dem Änderungszeitpunkt des Datensatzes. Die Seite nennt die Eigenschaft,
die so ein Delta ehrlich macht: **Löschungen werden nicht angezeigt**; Filter
entfernen für die vollständige Liste. Der URL-Parameter ist das `?since=` der
API mit denselben akzeptierten Formen, ein Agenten-Link öffnet also genau die
gelesene Scheibe; ein unlesbarer Wert degradiert zur ungefilterten Liste,
statt sie stillschweigend zu verengen.

**Auf dem Telefon** (Issue #799, UX-DR27; Issue #800): unter 560 px weicht
die Tabelle zweizeiligen Zeilen — der Name über Ticker, ISIN und
Anlageklasse (das Zuordnen-Steuerelement, wo die Klasse fehlt), rechts der
letzte Kurs über der Tagesänderung, die Veraltet-Markierung unter dem Kurs,
„kein Kurs", wo nichts die Zeile bepreist — sodass nichts seitwärts scrollt;
die Zeile öffnet weiterhin das Detail, ihr Kebab weiterhin das Zeilenmenü,
und die Spaltenauswahl behält oberhalb von 560 px ihre Bedeutung. Die
Chip-Familien wandern hinter ein **Filter (n)**-Steuerelement, das die Zahl
der aktiven Chips trägt und ein Bottom Sheet öffnet — einen Dialog mit den
Familien untereinander unter ihren Namen, dem Weitere-Filter-Builder,
**Zurücksetzen** und **Fertig**; ein Chip im Sheet wirkt sofort, genau wie
in der Zeile.

**Eine Zeile, deren Wertpapier anderswo verschwand.** Hat der Agent, die API
oder ein anderer Tab ein Wertpapier gelöscht oder zusammengeführt, nachdem die
Liste geladen wurde, lädt eine Zeilenaktion auf dieser Zeile oder eine darin
gewählte Anlageklasse die Liste neu, statt nichts zu tun, schließt ein darauf
geöffnetes Detail und sagt, warum die Zeile ging: „„…“ wurde inzwischen
gelöscht; die Liste ist neu geladen.“ oder „„…“ wurde inzwischen in …
zusammengeführt; die Liste ist neu geladen.“, das Wertpapier, das die Historie
jetzt trägt, verlinkt. Eine gewählte Klasse geht nicht auf dieses Wertpapier
über. Der Hinweis rückt an den oberen Fensterrand und erhält den
Tastaturfokus, denn das Menü oder die Auswahl, die ihn hatte, ging mit der
Zeile. Der Dialog für ein neues Wertpapier antwortet genauso (Issue #1072):
Wurde das Wertpapier, das seine Suche gefunden hat („Dieses Wertpapier
existiert bereits“), gelöscht oder zusammengeführt, bevor **Online-Felder
übernehmen** oder **Vorhandenes aktualisieren** gedrückt wurde, schließt sich
der Dialog, die Liste lädt neu, und derselbe Hinweis nennt den Treffer.

#### Klassifikations-Spalten

Neben den Attribut- und Kursspalten bietet die Spaltenauswahl der
Wertpapierliste einen Eintrag pro Klassifikationsbaum **und Ebene** — für
eigene Bäume ebenso wie für die eingebauten Anlageklassen- und
Währungsbäume, analog zu den Klassifikations-Spalten von Portfolio
Performance. Eine aktivierte Spalte zeigt je Wertpapier die zugeordnete
Kategorie auf dieser Ebene: Ein tiefer einsortiertes Wertpapier zeigt seinen
Vorfahren auf der gewählten Ebene, ein oberhalb der Ebene (oder gar nicht)
einsortiertes bleibt leer. Klassifikations-Spalten sortieren wie jede andere
Spalte — nicht einsortierte Wertpapiere stets zuletzt — und werden zusammen
mit der übrigen Spaltenauswahl im Browser gespeichert. Es sind reine
Anzeige-Spalten; Filter bleiben auf den Attributspalten.

#### ISIN-Wechsel (Früher-ISIN-Aliasse)

Wenn eine Kapitalmaßnahme einem Wertpapier eine neue ISIN gibt (eine
Fusions-Umbenennung, ein Sitzwechsel), den Wechsel aufzeichnen, statt die ISIN
direkt zu editieren: `POST /api/v1/securities/:security_id/isin-change` (oder
das MCP-Tool `portfolixir.securities.isin_change`) verschiebt die aktuelle
ISIN in einen journalisierten **Früher-ISIN-Alias** und schreibt die neue ISIN
auf dasselbe Wertpapier. Importe treffen danach in beide Richtungen weiter:
Ein alter Export mit der früheren ISIN löst über den Alias auf, ein neuer
Export mit der neuen ISIN über die aktuelle ISIN — kein dupliziertes
Wertpapier, keine duplizierten Buchungen (der Import markiert solche Zeilen
als „über frühere ISIN zugeordnet"). Aliasse sind korrigierbar: sie werden im
Wertpapier-Detail (`GET /api/v1/securities/:id`) gelistet und können
(journalisiert) gelöscht werden, wenn sie versehentlich aufgezeichnet wurden.
Eine bloße Umbenennung braucht keinen ISIN-Wechsel — sie ist nur eine
Namensänderung. Die neue ISIN muss eine gültige ISIN sein, Prüfziffer
eingeschlossen, ebenso eine ISIN, eine WKN (sechs Buchstaben oder Ziffern)
oder ein Ticker (druckbares ASCII), die an einem bestehenden Wertpapier
geändert werden: Ein Doppelgänger ersetzt nie das Kennzeichen, das die
Exporte tragen. Der Name eines Wertpapiers wird ohne unsichtbare
Formatzeichen gespeichert.

#### Ein doppeltes Wertpapier zusammenführen (ADR-0050 §9)

Wenn ein Instrument zweimal existiert — ein Export mit neuerer ISIN wurde
importiert, bevor der ISIN-Wechsel erfasst war, und legte eine zweite Kopie
mit einer zweiten Kopie der Historie an, oder ein von Hand angelegtes
Wertpapier wurde vom nächsten Import noch einmal angelegt —, führt man das
Duplikat in das Wertpapier zusammen, das bleibt: **Zusammenführen in…** im
Zeilenmenü des Duplikats auf der Wertpapierseite, oder derselbe Knopf im
Dialog *Kann nicht gelöscht werden*, wenn Buchungen, Kurse oder Termine das
Löschen verhindern. Dieser Dialog zählt, was noch auf das Wertpapier verweist
(„„…“ hat noch 12 Buchungen, 840 Kurse und 3 Research-Einträge.“), und sagt,
warum der Ausweg der ist, der er ist: Research-Einträge werden nie entfernt
und ziehen bei keiner Zusammenführung mit, ein Wertpapier mit
Research-Einträgen wird darum stattdessen stillgelegt. Ihr Agent hat dieselbe
Zusammenführung
(`GET /api/v1/securities/:id/merge_preview` und
`POST /api/v1/securities/:id/merge` oder die MCP-Tools
`portfolixir.securities.merge_preview` und `portfolixir.securities.merge`),
und beide lesen dieselbe Vorschau.

Die Vorschau zeigt alles, was die Zusammenführung tut, bevor etwas
geschrieben wird: die Position beider Wertpapiere in jedem Depot vorher und
nachher, gezählt, wie der Abschnitt **Positionen** sie zählt (seit Sprint
35,
Issue #1584: eine Buchung mit Datum nach heute steht erst ab ihrem Datum in
der Zahl), die realisierten Gewinne (FIFO) je Abschlussjahr und den noch
offenen Einstand vorher und nachher, die Buchungen, die bei beiden stehen (Sie entscheiden, ob es
Duplikate sind — nichts ist vorausgewählt), die Splits, die zusammenfallen,
die Kurse, die Klassifizierungs- und Planzeilen, die Termine und die
Kennzeichen. Was die Zusammenführung tut:

- **Buchungen** gehen in jedem Depot auf das Wertpapier über, das bleibt;
  eine Buchung, die Sie als Duplikat bestätigen, wird gelöscht, und ein
  Split, den beide am selben Tag tragen, bleibt einmal erhalten. Die
  Stückzahl jedes Tages in jedem Depot wird gegen beide Historien geprüft.
- **Realisierte Gewinne** werden first-in, first-out über eine Reihe je
  Wertpapier über alle Depots zugeordnet. Sind die beiden Wertpapiere eines,
  kann ein Verkauf den älteren Posten des anderen schließen; die
  realisierten Gewinne eines Abschlussjahres und der noch offene Einstand
  können sich also ändern. Der Block *Realisierte Gewinne (FIFO)* der
  Vorschau nennt sie je Abschlussjahr oder sagt in einer Zeile, dass sich
  kein realisierter Betrag und kein offener Einstand ändert (welchen Posten
  ein Verkauf schließt, und mit ihm Haltedauern und annualisierte Renditen,
  kann sich dennoch ändern).
- **Externe Zu- und Abflüsse**: Gleiche Buchungen als Duplikate zu
  entfernen kann einen Fluss entfallen lassen, den die zeitgewichtete
  Rendite liest; die Vorschau nennt ihn unter *Externe Zu- und Abflüsse —
  bei „als Duplikate entfernen“*, genau wie bei Depots (unten).
- **Kurse** füllen die Lücken des Wertpapiers, das bleibt; an einem Tag, an
  dem beide einen Kurs haben, gewinnt der des bleibenden. Ein von Hand
  erfasster Schlusskurs, der so entfiele, wird vorher aufgeführt. Die
  verworfenen Schlusskurse bleiben im Protokoll der Zusammenführung.
- **Klassifizierung und Pläne**: Eine Zuordnung wandert, wo das bleibende
  Wertpapier in dieser Klassifizierung keine hat, sonst bleibt seine; ein
  Positionsziel wandert, außer der Plan hat schon eines für das bleibende
  Wertpapier oder es läge nicht mehr unter dessen Kategorie — dann wird es
  entfernt, und die Vorschau sagt, warum.
- **Termine** wandern; zwei gleicher Art am selben Tag werden als mögliches
  Duplikat aufgeführt, das Sie selbst bereinigen.
- **Kennzeichen**: Tragen beide eine ISIN, wählen Sie ohne Vorgabe, auf
  welche das bleibende Wertpapier hört — seine eigene behalten (die ISIN des
  Duplikats wird eine frühere ISIN) oder die des Duplikats übernehmen (seine
  eigene wird die frühere ISIN; das repariert das Duplikat, das ein Export
  mit der neueren ISIN angelegt hat, bevor der Wechsel erfasst war),
  wahlweise mit dem Tag des ISIN-Wechsels. Eine
  WKN, einen Ticker oder eine Kursquelle, die dem bleibenden Wertpapier
  fehlen, übernimmt es — außer sie verletzen die Regel, die ein geändertes
  Kennzeichen erfüllen muss (eine WKN aus sechs Buchstaben oder Ziffern, ein
  Ticker aus einfachen ASCII-Zeichen); die Stammdaten zeigen sie dann als
  nicht übernommen. Name, Anlageklasse und Logo bleiben seine. Die Währung,
  die der Kursanbieter des Duplikats nannte (siehe *Eine Antwort in einer
  anderen Währung wird abgelehnt*), geht mit seinen Kursen auf ein
  bleibendes Wertpapier über, das keine hat, sodass eine abweichende Währung
  beim Zusammenführen nicht verloren geht; die Stammdaten zeigen sie, wann
  immer sie von der Währung des bleibenden Wertpapiers abweicht oder von
  der, die sein eigener Anbieter nannte, die es behält.

**Im Dialog** sucht der erste Schritt das Wertpapier, das bleibt, nach Name,
ISIN, WKN oder Ticker. Ein Treffer, der die Historie des Duplikats nicht
aufnehmen kann, bleibt in der Liste, gesperrt, mit seinem Grund: andere
Währung, nur eines der beiden ein Benchmark, stillgelegt oder eine andere
Kursbasis. Aufgeführt werden höchstens 25 Treffer, die ersten nach Name; passen
mehr, sagt der Schritt das und wählt keinen vor, und eine engere Suche findet
die übrigen. Der zweite Schritt zeigt genau dieses Paar als Vorschau, zuerst als
zwei Karten — die Namen sind oft gleich, deshalb zeigt jede ihre ISIN, ihre
Buchungen und den Tag, an dem sie angelegt wurde. Dann folgt die Wahl der ISIN
als zwei Optionen, jede mit dem Satz, welche ISIN die frühere wird; keine ist
vorausgewählt, und *übernehmen* fragt nach dem Tag des Wechsels. Danach der
Bestand in Stück vorher und nachher (und nach dem Entfernen der gleichen
Buchungen), die Zahlen, die gleichen Buchungen mit ihrer eigenen Wahl, je mit dem
Brutto, das der Reiter *Transaktionen* ihres Wertpapiers zeigt (seit Sprint
45, Issue #1607: Stück × Kurs, bei einer Dividende die Gutschrift plus
Steuer), die von
Hand erfassten Schlusskurse, die die Kurse des bleibenden Wertpapiers
ersetzen, die Einstellungen, die wandern oder entfallen, die Termine, die bei
beiden stehen, und die Stammdaten, die sich unterscheiden. **In … zusammenführen**
bleibt gesperrt, die fehlende Wahl daneben genannt, bis jede Wahl getroffen
ist, die das Paar braucht. Nach der Zusammenführung öffnet sich das
Wertpapier, das bleibt, mit dem Ergebnis über der Tabelle, und seine
Übersichtszeile nennt die frühere ISIN und die Zusammenführung
(*zusammengeführt am 2026-09-26 aus „…“ (damals …)*).

Die Zusammenführung wird mit Grund abgelehnt, wo sie nicht alles exakt
erhalten kann: verschiedene Währungen, eines ein Benchmark und das andere
nicht, Recherche-Notizen oder eine eigene Regel am Duplikat (in die andere
Richtung zusammenführen, wenn das gelingt, oder beide behalten), Positionen in
verschiedenen Ansichten, Splits, die sich widersprechen (zwei Verhältnisse an
einem Tag: den Split mit dem falschen Verhältnis löschen), ein Split des
Duplikats, der noch einen Import-Hash aus der Zeit vor der
Import-Hash-Prüfung trägt (der Dialog nennt ihn: seine Art zurücksetzen oder
ihn löschen), eine ISIN des Duplikats mit falscher Prüfziffer (zuerst in
seinen Stammdaten korrigieren oder leeren), oder ein Kennzeichen eines der
beiden Wertpapiere —
gespeichert, wie sein Portfolio-Performance-Import es aufgezeichnet hat, eine
frühere ISIN oder das eines zuvor in eines der beiden zusammengeführten
Wertpapiers —, das das bleibende Wertpapier nicht mehr fände. Der Dialog nennt jeden Grund
auf einmal, jede Regel beim Namen, und bietet **Andersherum zusammenführen**
an, wo diese Richtung gelingt; wird auch sie abgelehnt, stehen beide Gründe da,
und nichts anderes wird angeboten. Diese letzte Prüfung macht den
nächsten Import sicher: Nach einer Zusammenführung legt ein erneut
importierter, schon angewendeter Export nichts an, welche ISIN er auch trägt,
und neue Zeilen unter den Kennzeichen des Duplikats werden einmal gebucht,
auf das Wertpapier, das bleibt. Ein Lesen der ID des Duplikats antwortet
danach mit dem Wertpapier, auf dem es jetzt liegt, und der Bildschirm ebenso:
Ein Link oder Lesezeichen auf die Seite des Duplikats öffnet das Wertpapier,
in das es zusammengeführt wurde, mit einem Hinweis darauf und dem Tag der
Zusammenführung, und ein Benchmark, der das Duplikat nannte, stellt den
Vergleich der **Wertentwicklung** auf dieses Wertpapier um, mit demselben
Hinweis in diesem Abschnitt. Ein Rückgängigmachen gibt es nicht; das
Protokoll der Zusammenführung und das Audit-Journal zeigen, was sie getan hat.

#### Identitätsfelder, die einfrieren (ADR-0050 §11)

Die **Währung eines Wertpapiers friert ein, sobald es eine Transaktion oder
einen Kurs hat**: Buchungen und Kurshistorie sind in dieser Währung
angegeben, eine Änderung würde sie stillschweigend umdenominieren. Jeder Weg
lehnt die Änderung mit einem Feldfehler ab, der zählt, was sie einfriert —
*is frozen once referenced (120 quotes, 3 transactions)* — und schreibt
nichts: das Bearbeiten-Formular (unter der Währungsauswahl), im Suchdialog
**Online-Felder übernehmen** und **Vorhandenes aktualisieren**, wenn das
gewählte Listing in einer anderen Währung handelt (ein Xetra-Listing in EUR
eines in USD gebuchten Wertpapiers ist eine andere Kursreihe, keine
Korrektur), sowie `PATCH /api/v1/securities/:id` mit dem MCP-Tool darüber
(`422`). Die übrigen Felder bleiben änderbar, und ein Wertpapier ohne
Buchungen und Kurse wechselt die Währung weiterhin. Dieselbe Regel gilt für
Konten, siehe *Konten und Depots* unten.

#### Abgeleitete Kennzahlen im Chart-Tab (ADR-0047)

Der **Chart**-Tab des Detailbereichs trägt die abgeleiteten Kennzahlen des
Wertpapiers unter der Kurshistorie, die sie beschreiben: **SMA-50** und
**SMA-200** mit dem Abstand des letzten Schlusskurses zu beiden — als zweite
und dritte Serie im Chart gezeichnet, damit eine Kreuzung sichtbar ist —
sowie **Volatilität**, **maximaler Drawdown**, **Momentum** und der Abstand
zum **52-Wochen**-Hoch und -Tief.

**Die gleitenden Durchschnitte in jedem Bereich** (seit Sprint 40, Issue
#1529). Die Schalter **MA30**, **MA50** und **MA200** über dem Chart zeichnen
an jedem gezeichneten Tag den Durchschnitt der neuesten 30, 50 oder 200
gespeicherten Schlusskurse bis zu diesem Tag, über die ganze gespeicherte
Historie berechnet und erst dann auf den gezeigten Bereich geschnitten, sodass
auch ein Chart über **1M** den MA200 trägt und sein letzter Punkt die Zahl der
Zelle SMA-200 ist, die auch dein Agent liest. Beginnt die gespeicherte
Historie innerhalb des Bereichs, beginnt eine Linie bei ihrem 30., 50. oder
200. Schlusskurs. Ein Wertpapier mit weniger gespeicherten Schlusskursen, als
ein Fenster braucht, hat diese Linie in keinem Bereich: sein Schalter ist
nicht gedrückt, lässt sich nicht drücken, und sein Tooltip sagt, warum
(„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“).

Ein Zeitraum-Steuerelement: die Kennzahlen folgen den Bereichs-Buttons des
Charts. Die gespeicherten Fenster sind 30, 90 und 365 Tage; ein Bereich
rastet auf das nächstkleinere, und **jede Zelle nennt das verwendete Fenster**
samt **Beobachtungszahl**. Unterhalb ihres Minimums liest sich eine Kennzahl
als *nicht berechenbar* und zeigt trotzdem, wie viele Beobachtungen vorlagen.

Die Zahlen stehen über den **eigenen** splitbereinigten Schlusskursen in der
**eigenen** Währung, nie umgerechnet. Ein Tag ohne gespeicherten Schlusskurs
erzeugt keine Renditebeobachtung. **Der Block berichtet, er bewertet nicht** —
es gibt kein Signal, kein Rating und keine Empfehlung darin.

#### Halving-Zyklen im Chart (ADR-0059, ADR-0060)

Eine Münze, deren Blockbelohnung sich bei festen Blockhöhen halbiert —
Bitcoin, Bitcoin Cash, Litecoin —, hat einen Zyklus von einem Halving zum
nächsten. Sobald ein Wertpapier an seine Kette gebunden ist und zwei
bestätigte Halvings hat, kann sein Chart diese Zyklen zeigen: Top und Tief
jedes Zyklus, die Tage und die Veränderung dazwischen und wohin die
gespeicherten Zyklen das nächste Tief und das nächste Top legen, als Band
mit seinem n und beiden Enden.

**Eine Kette binden.** Der Dialog **Bearbeiten** des Wertpapiers hat unter
den Stammdaten die Auswahl **Halving-Kette**: **Keine**, Bitcoin, Bitcoin
Cash oder Litecoin. Wählen Sie die Kette, für die das Wertpapier steht: das
eigene Listing der Münze in USD oder EUR oder ein Produkt, das sie abbildet.
Nichts bindet ein Wertpapier von selbst, denn ein börsengehandeltes
Produkt, ein Wrapped Token und eine Münze mit „bit“ im Namen sehen alle wie
Bitcoin aus. Mehrere Wertpapiere dürfen an eine Kette gebunden sein; jedes
bekommt seine eigenen Halvings.

- **Bitcoin** wird aus der Kette selbst gelesen. Nach dem Speichern der
  Bindung schreibt das nächste Lesen (alle 6 Stunden oder **Jetzt lesen**)
  die vergangenen Halvings als bestätigte Termine der Art **Halving** in den
  Reiter **Termine**, jedes mit dem Datum seines Blocks in UTC, und das
  nächste Halving als Schätzung: ein Fenster von „so schnell, wie die Blöcke
  zuletzt kamen“ bis „bei den zehn Minuten je Block des Protokolls“, einmal
  am Tag erneuert.
- **Bitcoin Cash** und **Litecoin** werden nicht gelesen: Ihre Halvings
  werden als Termine der Art **Halving** über die API geschrieben, von einem
  Agenten oder von Ihnen (`POST /api/v1/securities/:security_id/events`),
  und die App prüft jede Blockhöhe gegen das Intervall der Kette.

Unter der Auswahl nennt das Formular, wie viele bestätigte Halvings das
Wertpapier hat („1 von 2 bestätigten Halvings · Zyklen erscheinen im Chart
ab dem zweiten“), und sobald eine Bitcoin-Bindung gespeichert ist, die
Statuszeile der Kettenquelle mit **Jetzt lesen**.

**Eine neue Bindung löscht.** Ein Halving-Termin ist eine Tatsache über das
Wertpapier *als an diese Kette gebunden*. Wer für ein Wertpapier mit
Halving-Terminen **Keine** oder eine andere Kette wählt, löscht seine
Halving-Termine deshalb mit dem Speichern: Das Formular nennt, wie viele und
welche („Ohne Halving-Kette werden 5 Halving-Ereignisse gelöscht. Sie
gelten nur für dieses Wertpapier als Bitcoin: 4 bestätigte Halvings (2012,
2016, 2020, 2024) · 1 Schätzung …“), sagt „Das Journal behält jede gelöschte
Zeile. Die Zyklen verschwinden aus dem Chart.“, und die Schaltfläche wird
zu **Speichern und 5 Ereignisse löschen**, sodass ein Klick bestätigt. Die
Meldung nach dem Speichern wiederholt die Zahl. Wird dieselbe Kette wieder
gebunden, schreibt das nächste Lesen die Halvings von Bitcoin neu.

**Die Statuszeile der Kettenquelle** steht im Bearbeiten-Dialog und in der
Zyklen-Leiste des Charts. Sie nennt den Host, der zuletzt geantwortet hat,
und wie lange das her ist („Kettenquelle: mempool.space · gelesen vor
2 Std.“), den Ersatz als solchen („blockstream.info (Ersatz)“), einen
gescheiterten letzten Versuch mit seinem Grund und für eine Quelle, die
seit 24 Stunden nicht geantwortet hat, „Kettenquelle seit 30 Std. ohne
Antwort · zuletzt mempool.space, … · Halving-Schätzung von dann“, sodass
eine ruhige Kette und eine tote Quelle verschieden aussehen. Für Bitcoin
Cash und Litecoin lautet sie „Halvings von Hand · keine Kettenquelle für
Litecoin“. **Jetzt lesen** liest die Kette sofort, statt auf das nächste
geplante Lesen zu warten, und ist einmal je 10 Minuten und Kette möglich,
die geplanten Lesungen mitgezählt: Bis dahin ist die Schaltfläche
ausgegraut mit „vor weniger als 10 Min. gelesen · wieder in 7 Min.“. Ein
Agent hat dasselbe Lesen (`portfolixir.chains.refresh`).

**Ihre eigene Instanz.** Standardmäßig fragt die App `mempool.space` und
`blockstream.info` nur, wenn die erste ausfällt. Setzen Sie
`PORTFOLIXIR_BITCOIN_ESPLORA_URL` auf die Basis-URL Ihrer eigenen mempool-
oder Esplora-Instanz (`https://node.example.com/api`), ersetzt sie beide,
ohne Ersatz ([Home-Deployment](/de/home-deployment.html)). Sie muss `https`
verwenden, darf weder Benutzername, Passwort, Query noch Fragment tragen
und muss einen Host nennen, der nur auf öffentliche Adressen auflöst. Sie
wird beim Start der Anwendung gelesen und nie von der App oder ihren
Seiten geschrieben. Eine URL, die diese Regeln verletzt, fragt keinen Host:
Die Statuszeile lautet „Eigene Kettenquelle abgelehnt: node.example.com löst
auf eine private Adresse auf · noch nichts gelesen“, und der
Bearbeiten-Dialog ergänzt „Es werden keine Halvings geschrieben.“ mit den
Regeln. **Eine Instanz im Heimnetz oder auf Loopback wird daher
abgelehnt**: Die Adressregel schützt jede ausgehende Anfrage der App, und
sie für eine Variable zu öffnen, bräuchte eine eigene Entscheidung. Die App
liest nur die Höhe des Tips und die Zeiten einzelner Blöcke, nie
Transaktionen, Gebühren, Adressen oder Kurse, und sie liest nichts, solange
kein Wertpapier an Bitcoin gebunden ist.

**Die Zyklen einschalten.** Im Chart-Tab erscheint neben den Schaltern des
Charts ein Schalter **Zyklen**, wo die Ansicht existiert: Das Wertpapier ist
gebunden, hat zwei bestätigte Halvings und gespeicherte Schlusskurse in
einem Zyklus. Gedrückt zeigt er unter der Werkzeugleiste die Zyklen-Leiste
mit zwei Modi:

- **Zeitachse** zeichnet die Zyklen in den Kurschart: jedes Halving als
  senkrechte Linie, das nächste als gestricheltes Fenster („Halving ≈ ‹von›
  – ‹bis› (Schätzung)“, ein Datum, wenn beide Enden auf einen Tag fallen;
  seine Beschriftung steht, wo sie keine andere verdeckt, im Diagramm), Top
  und Tief jedes Zyklus mit Monat und Schlusskurs an einem kleinen Dreieck,
  das darauf zeigt, und die beiden Bänder. Das Tief bisher des laufenden
  Zyklus hat ein hohles Dreieck und das Wort „vorläufig“. Auch ein neues
  Hoch über seinem Top hat ein hohles Dreieck, „Hoch bisher, Tag 723“; es ist
  noch kein Top. **Strecken** schaltet die Linien
  dazwischen: **Top ↔ Tief** ist an, **Top – Top** und **Tief – Tief**
  lassen sich dazuschalten. Jede Strecke trägt ihre Tage und ihre
  Veränderung; eine Linie läuft nie über das letzte Top oder Tief hinaus,
  sie geht von dort als Kegel in ihren Teil des Bandes weiter.
- **Ausgerichtet** legt die Zyklen ab ihrem Halving übereinander, jeden auf
  den Schlusskurs seines Halving-Tages indexiert, auf logarithmischer
  Skala, den laufenden Zyklus kräftig gezeichnet, mit dem Band des nächsten
  Tiefs in Zyklustagen und dem Tief bisher und dem Hoch bisher des laufenden
  Zyklus an ihrem Tag.

Solange die Zyklen an sind, kommt zu **1M** bis **Max** der Bereich
**Zyklus** hinzu. Er reicht von drei Monaten vor dem letzten bestätigten
Halving bis vier Monate nach dem späteren Ende der beiden Bänder, also über
heute hinaus: Rechts der Linie **heute** hält die Achse nur das Fenster des
nächsten Halvings, die Bänder und die Kegel hinein, und die Kurslinie wird
nicht fortgesetzt. Wer **Zyklus** wählt, schaltet die **logarithmische
Skala** ein, denn das Tief-Band liegt bei einem Bruchteil des Top-Kurses;
der Schalter schaltet sie wieder aus. Solange die Bänder auf der Zeitachse
gezeichnet sind, nennt eine Zeile unter dem Chart ihre Grundlage in einem
Satz (die gespeicherten Schlusskurse in der Währung des Wertpapiers, die
Fenster, woher die Bänder kommen), der mit „keine Prognose“ endet; ihr ⓘ
hält die Methode: auf **Zyklus** die Daten des Bereichs, die Lücken, wie
ein Top und ein Tief gewählt und verankert werden, und die Regel des
Bands.

**Top und Tief eines Zyklus.** Zwischen zwei Halvings sind Top und Tief
Gipfel und Tal des **maximalen Drawdowns** des Zyklus, das Hoch, von dem
sein Fall begann, und wo der Fall endete, nicht sein höchster und tiefster
Schlusskurs: 2020–2024 schloss eine Rally im März 2024 über dem Top vom
November 2021, nach dem Tief des Zyklus, und der höchste Schlusskurs hätte
sie gewählt. Das Top des laufenden Zyklus ist **vorläufig** und zählt als
Anker, sobald ein Schlusskurs danach 20 % darunter lag; ein höheres Top,
das tiefer fällt, ersetzt es. Bis dahin heißt ein Schlusskurs über dem Top,
was er ist, das **Hoch bisher**, mit seinem Tag im Zyklus: Es wird zum Top,
sobald ihm ein Rückgang um 20 % folgt und dieser der tiefste des Zyklus ist.
Es bewegt kein Band. Das Tief des laufenden Zyklus ist nur „bisher“, bis der
Zyklus beim nächsten Halving schließt. Unter dem Chart zählt eine Zeile die
Zyklen („Zyklen: 2 vollständig, 1 unvollständig, 1 offen · Kurse ab
09/2014“): Gespeicherte Bitcoin-Kurse vom üblichen Kursanbieter beginnen im
September 2014, deshalb ist der Zyklus 2012 unvollständig, mit seinem Tief
und ohne Top. Die Abstandstabelle darunter nennt je Beziehung (**Halving →
Top**, **Top → Tief**, **Tief → Top**, **Top → Top**, **Tief → Tief**,
**Tief → nächstes Halving**) die Tage und die Veränderung oder den Faktor
jedes Zyklus, ihr n und ihre Kennzeichen (vorläufig, aus dem
unvollständigen Zyklus).

**Das Band lesen.** Jedes kommende Ereignis, das **Nächstes Tief** und das
**Nächstes Top**, hat ein Band. Es setzt sich aus Teilen zusammen, einem je
Beziehung, die auf das Ereignis zielt (das nächste Tief vom Top davor und
vom letzten Tief; das nächste Top vom nächsten Halving, vom letzten Top
und vom Tief des laufenden Zyklus, [zunächst
vorläufig](#das-band-des-nächsten-tops-kann-sich-noch-bewegen)).
Die Zeit eines Teils reicht von seinem Ausgangspunkt plus dem kürzesten bis
plus dem längsten solchen Abstand in den gespeicherten Zyklen. Sein Kurs
reicht vom Faktor des letzten Zyklus („das Schrumpfen hört auf“) bis zu
diesem Faktor, noch einmal im selben Maß geschrumpft („es geht weiter wie
zuletzt“). Das Band ist die **Hülle** seiner Teile, und wo sich die
Kursbereiche der Teile überlappen, schattiert der Chart **beide Wege**. Ein
Teil braucht mindestens zwei vergangene Beobachtungen; mit nur einer wäre
ein Band ein Punkt. Der aufklappbare Abschnitt **Bänder und ihre Teile**
nennt jedes Band und jeden Teil mit seiner Herkunft, seinem n, seinem
Zeitfenster, seinem Kursbereich, **Wo die Wege übereinstimmen** und seinem
Stand, oder warum ein Teil fehlt („wartet, bis das Top des offenen Fensters
verankert ist (ein Rückgang um 20 %)“). Zwei Zeilen an seinem Ende nennen
das **Tief bisher** des laufenden Zyklus, mit seinem Rückgang vom Top und
seinen Tagen danach, und, wo es eines gibt, sein **Hoch bisher**. Ein Stand
wird aus den
gespeicherten Schlusskursen gelesen: **offen** vor Beginn des Fensters,
**läuft**, solange es begonnen hat und kein Schlusskurs ins Band kam,
**erreicht**, sobald einer kam, **verfehlt**, wenn das Fenster ohne einen
endete. „kein Stand: eine Eingabe liegt nach dem Fenster“ steht, wo ein
Schlusskurs, aus dem das Band gebaut ist, nicht älter ist als sein Fenster:
Ein solches Band lässt sich an diesen Schlusskursen nicht ablesen.

##### Das Band des nächsten Tops kann sich noch bewegen

Das Band des nächsten Tiefs hat ein Ende. Solange die gespeicherten
Schlusskurse nicht darüber hinausreichen, kann das Tief des laufenden Zyklus
noch kommen, und der Teil **Tief → Top** „wartet auf das Ende des Bands des
nächsten Tiefs und beginnt dann am Tief bisher“. Ab dem ersten gespeicherten
Schlusskurs danach beginnt der Teil am Tief bisher, und alles, was darauf
beruht, sagt **vorläufig**: der Stand des nächsten Tops („offen ·
vorläufig“), die Beschriftung seines Bands im Chart, das Tief selbst und der
Teil, „ab Tief bisher 08.2026“. Auf der Zeitachse geht der Kegel von **Top ↔
Tief** von diesem Tief aus in den Teil weiter.

- **Was sich ändern kann.** Ein tieferer Schlusskurs wird zum Tief bisher und
  bewegt den Teil und mit ihm das Band des nächsten Tops, die
  Übereinstimmung der Wege und den Stand. Der Stand fehlt, sobald das neue
  Tief nicht älter ist als das Fenster des Bands. Beim nächsten
  Halving ist das Tief endgültig, und die Kennzeichnung geht.
- **Was sich nicht ändert.** Der Teil ist ein weiterer Weg zum selben
  Ereignis; er kann das Band des nächsten Tops nur weiter machen, nie enger.
  Das Band des nächsten Tiefs bewegt sich durch ein tieferes Tief nicht, und
  die Abstandstabelle nimmt nichts davon auf: Ein Tief, das nicht endgültig
  ist, ist keine Beobachtung.

Das Band ist **keine Prognose**. Es ist Arithmetik über zwei oder drei
gespeicherten Zyklen, angewandt auf die heutigen Ausgangspunkte, mit seinem
n und beiden Enden: **nie ein einzelnes Datum oder ein einzelner Kurs**,
nichts angepasst und nichts gemittelt. Bei so wenigen Zyklen wäre jede
einzelne Zahl eine Kurve durch zwei oder drei Punkte; das Band zeigt, wie
wenig sie tragen. Es gibt keinen Rat, und nichts auf dem Bildschirm sagt
kaufen, verkaufen, halten oder warten. Wer hinter einem Datum stehen will,
hält es als Prognose im Reiter **Prognosen** des Wertpapiers fest, wo sie
bewertet wird. Was ein Band gestern sagte, wird nicht aufbewahrt, und die
App berechnet nie, was ein Band in einem früheren Zyklus gesagt hätte: Das
spielte die Regel auf einer Geschichte nach, in der es sie nicht gab
(Stufe (d) der Leiter).

**Auf einem Dashboard.** Das Widget **Bitcoin-Zyklus** zeichnet das erste
Wertpapier mit der Ansicht, nach Namen: den Tag im Zyklus, **Nächstes Tief**
und **Nächstes Top** mit ihren Zeitfenstern, Kursbereichen, Ständen und dem
n ihrer Teile, das Tief bisher und die Schlusskurse seit dem letzten Halving
unter beiden Bändern. Sein „vorläufig“ ist das des Charts ([der
Widget-Guide](/de/guides/widgets.html#bitcoin-zyklus)). Vor der ersten
Buchung, solange die Übersicht noch die ersten Schritte zeigt, hat dort
stattdessen jedes Wertpapier mit der Ansicht eine Karte „‹Name›-Zyklus“, nach
Namen geordnet, mit denselben beiden Bändern; **Im Chart öffnen** öffnet den
Chart des Wertpapiers mit eingeschalteten Zyklen und dem Bereich **Zyklus**
mit einem Klick.

Der **Privatsphäre-Modus** verbirgt die Kurse, denn ein Kurs ist ein
Betrag: Der Chart bleibt in seiner Prozentansicht wie jeder
Wertpapier-Chart, die Beschriftung eines Tops oder Tiefs nennt seinen Monat
und keinen Schlusskurs, die eines Bandes seine Art, Daten, Übereinstimmung
und Stand, und die Kursbereiche im aufklappbaren Abschnitt, im Widget und
auf der Karte sind Balken. Tage, Veränderungen, Faktoren, n und Stände
bleiben, und **Ausgerichtet** behält seine Indexachse.

Dieselben Zyklen erreichen einen Agenten über API und MCP
([API und MCP](/de/integration/api-and-mcp.html#halving-zyklen-und-die-kettenquelle-fr-58-adr-0059-adr-0060)):
`GET /api/v1/securities/:security_id/cycles` und
`portfolixir.securities.cycles`, mit jeder Regel im Payload.

#### Anleihen: Stammdaten und Kennzahlen (ADR-0052)

Ein Wertpapier der Anlageklasse **Anleihe** oder **Staatsanleihe** — gesetzt
oder aus dem Namen abgeleitet — trägt seine Stammdaten im Wertpapierdialog
hinter **Bearbeiten**: Der Abschnitt *Anleihedaten* erscheint, solange die
Anlageklasse eine der beiden ist, beim Anlegen wie beim Bearbeiten. Seine
Felder sind der **Kupon p. a. in Prozent** (2,5, nicht 0,025), die
**Zinszahlung** (jährlich oder halbjährlich), die **Fälligkeit** und ein
optionaler **Emissionstag** (ISO-Datum, die Fälligkeit nach dem
Emissionstag) sowie die **Stückelung** (Nennwert) mit ihrer **Währung**, die
auf der Währung des Wertpapiers beginnt und nur mit einer Stückelung
gespeichert wird: Ein Speichern ohne Stückelung speichert keine Währung, und
das Nominal steht dann in der Währung des Wertpapiers. Pflicht ist nichts; beim
Bearbeiten löscht ein geleertes Feld seinen Wert, und die Werte bleiben
erhalten, wenn die Anlageklasse von einer Anleihe weg wechselt. Findet eine
Suche ein Wertpapier, das der Katalog schon führt, schreiben **Vorhandenes
aktualisieren** und **Online-Felder übernehmen** nur die ausgefüllten
Anleihefelder: Ein leeres Feld lässt den gespeicherten Wert stehen. Ein
Wert, den keine Anleihe trägt — ein Kupon über 100 %, eine Fälligkeit am
Emissionstag, eine gruppierte Zahl —, wird an seinem eigenen Feld
abgelehnt, und alle Ablehnungen eines Speicherns stehen zugleich da.

**Die Mengenkonvention.** Ein Portfolio-Performance-Export bucht die
Stückzahl einer prozentnotierten Anleihe als **ein Hundertstel des
Nominals**: 100 Stück sind 10.000 Nominal, und ein Kurs von 97,25 ist
zugleich 97,25 % vom Nennwert und der Preis je Stück. Stück × Kurs ist also
schon der Marktwert, und **das Nominal im Bestand ist Stück × 100**. Jede
Stelle, die das Nominal ableitet, sagt das.

Die **Übersicht** der Anleihe zeigt unter den sechs Werten einen Block mehr,
überschrieben mit *Anleihe*: die Fälligkeit mit dem Emissionstag, den Kupon
mit seiner Zahlung und das **Nominal im Bestand** („100 Stück × 100 EUR“,
die Stückelung daneben), darunter, was daraus folgt —

- **Restlaufzeit**: Kalendertage von heute bis zur Fälligkeit, in Jahren zu
  365 Tagen und in ganzen Jahren und Monaten; *fällig* ab dem
  Fälligkeitstag;
- **laufende Rendite** = Kupon ÷ Kurs;
- **Rendite bis Fälligkeit**, linear angenähert: (Kupon + (100 − Kurs) ÷
  Restlaufzeit in Jahren) ÷ Kurs, ohne Zinseszins.

Der Kurs ist der, mit dem die Bewertung rechnet, ihr Preis von heute: der
letzte gespeicherte Kurs oder ein eigener Buchungspreis, der neuer ist oder
wo es keinen Kurs gibt, und die Zahl sagt, welcher. Stückzinsen, Gebühren und Steuern sind nicht enthalten;
die Zahlen werden **berichtet, nicht bewertet**. Eine Zahl, der ein Eingang
fehlt, liest sich *nicht erfasst* oder *nicht berechenbar* mit dem Grund,
nie als Zahl. Ganz ohne Stammdaten sagt ein Satz, was fehlt, und
**Anleihedaten erfassen…** öffnet den Dialog.

**Keine Rendite aus einem Preis je Stück.** Solange der Preis von heute ein
eigener Buchungspreis von **höchstens 5** ist, lesen sich beide Renditen
*nicht berechenbar* mit dem Grund „Handelspreis … je Stück, keine
Prozentnotiz“: Eine zu 0,984 je Stück gekaufte Anleihe wurde mit dem
Nominal als Stückzahl gebucht, und 2,5 ÷ 0,984 läse sich als Rendite von
254 %. Die Grenze ist das Zwei-Skalen-Band unten gespiegelt, 100 ÷ 20. Ein
gespeicherter Kurs ist in jeder Höhe ein Prozentkurs: Solange er der Preis
von heute ist, wird er immer verwendet.

**Auf zwei Skalen bepreist.** Hat ein Export das Nominal einer Anleihe als
Stückzahl gebucht, ist ab dem ersten Kurs jeder Geldbetrag der Anleihe —
Wert, Gewinn, Gewicht — hundertfach zu hoch, und die TTWROR kann es nicht
zeigen. Eine Anleihe, deren letzter gespeicherter Kurs das 20- bis 500-Fache
eines gebuchten Preises je Stück beträgt — eines Kaufs oder einer mit Preis
erfassten Einlieferung — (Kurse um 100, Buchungen um 1), wird deshalb in
einem **Problem**-Hinweis oben in ihrer Übersicht genannt, mit dem Kurs, der
Buchung und einem Link auf ihren Tab **Transaktionen**, wo
die Stückzahl gegen das Nominal der Abrechnung geprüft wird, und im
Abschnitt **Datenhinweise** des Dashboards Bestände, wo die Summe gelesen
wird, die sie aufbläht. Beide nennen sie auch dann, wenn eine Buchung nach
diesem Kurs den Preis von heute stellt. Umgerechnet wird nichts: Die Zahlen
bleiben wie gebucht, bis die Buchungen korrigiert sind.

Auch der **umgekehrte Fall** wird genannt (Issue #1068): gespeicherte Kurse
um 1 neben Buchungen um 100 — ein letzter Kurs von 1/500 bis 1/20 eines
gebuchten Preises je Stück und selbst höchstens 5. Die Kurse sind dann kein
Prozent vom Nennwert, und die Anleihe zählt hundertfach **zu niedrig** in
jeder Summe. **Datenhinweise** nennt sie in einem eigenen Problem-Hinweis,
jeder Name
verlinkt auf den Tab **Kurse** des Wertpapiers, wo die gespeicherten Kurse
geprüft werden; auch hier wird nichts umgerechnet. Die eigene Übersicht des
Wertpapiers nennt ihn ebenfalls, in einem Problem-Hinweis oben mit dem
letzten Kurs, der Buchung und einem Link auf ihren Tab **Kurse** (#1112).

**Ein Kurs, der nicht zu den Buchungen passt.** Ein gehaltenes Wertpapier,
dessen gespeicherter Kurs am Tag einer Buchung — oder der letzte bis zu
sieben Tage davor — unter der Hälfte oder über dem Doppelten des gebuchten
Preises je Stück liegt, wird in einem Problem-Hinweis oben in seiner
Übersicht genannt (#1112): die Buchung, der Kurs ihres Tages und das
Verhältnis („Verkauf 03.04.2026 zu 61,4 USD · Kurs 02.04.2026: 618,9 USD,
das 10,08-Fache“; bei mehreren, wie viele und die letzte), dass Wert oder
Einstand der Position daher falsch ist, und Links auf seine Tabs **Kurse**
und **Transaktionen** — erst die Kursquelle, dann die Buchung. Eine Anleihe
auf zwei Skalen trägt nur ihren Zwei-Skalen-Hinweis.

**Welche Wertpapiere der Wächter liest.** Ein Wertpapier gilt als Anleihe —
seine Übersicht zeigt den Anleiheblock, und der Wächter liest es —, wenn
seine Anlageklasse Anleihe oder Staatsanleihe ist — gesetzt oder aus dem
Namen abgeleitet — **oder** wenn es **keine** Anlageklasse zeigt (keine
gesetzte, keine abgeleitete) und Anleihe-Stammdaten trägt: eine Fälligkeit
oder einen Kupon. Die Namensinferenz erkennt Namen von Staatsanleihen und,
seit Issue #1127, die ausdrücklichen Anleihe-Wörter der Regel 6 (Anleihe,
Schuldverschreibung, Pfandbrief, Notes, Obligation); eine
Unternehmensanleihe ohne Klasse, deren Name keines davon trägt, kommt also
unter den Wächter, sobald ihre Fälligkeit oder ihr Kupon erfasst ist (oder
ihre Klasse gesetzt); der Dialog zeigt ihre *Anleihedaten*, solange die
Klasse leer ist, sodass sie dort korrigiert werden können. Eine Anleihe,
deren Name die Rechtsform ihres Emittenten, aber kein Anleihe-Wort trägt
(„Muster AG 4,10% 2028/2033“), wird beim Anlegen als Aktie gespeichert,
ebenso eine mit Anleihe-Wort, die vor Issue #1127 angelegt wurde und ihre
gespeicherte Klasse behält; die Stammdaten allein ändern daran nichts: Ihre
Klasse muss auf Anleihe (oder Staatsanleihe) gesetzt werden. Ein Wertpapier ohne
Klasse und ohne Stammdaten — etwa eine nicht klassifizierte Aktie, die sich
verzwanzigfacht hat — wird nie genannt; ebenso wenig ein Name, den die
Inferenz als strukturiertes Produkt liest, dessen Laufzeitende als
Fälligkeit gespeichert sein kann; und ein Wertpapier, das eine andere Klasse
zeigt, ist keine Anleihe, welche Stammdaten es auch noch trägt. Eine ohne
Anlageklasse genannte Anleihe ist im Hinweis mit *ohne Anlageklasse*
markiert. Die Datenqualitätszeile der Übersicht zählt jede gehaltene auf
zwei Skalen bepreiste Anleihe, in beiden Richtungen („eine gehaltene
Anleihe auf zwei Skalen bepreist"), und verlinkt auf die Liste genau
dieser; wo der Katalog mehr enthält, verkaufte oder nie gehaltene Anleihen
eingeschlossen, folgt deren Zahl in Klammern mit Link auf die katalogweite
Liste.
Diese Liste öffnet mit einem Problem-Hinweis je Richtung (Issue #1121):
die Anleihen, die hundertfach zu hoch zählen, jede mit einem Link auf ihren
Tab **Transaktionen**, dann die, die hundertfach zu niedrig zählen, jede mit
einem Link auf ihren Tab **Kurse**, neben jedem Namen der Kurs und der
gebuchte Preis je Stück. Weil die Liste den ganzen Katalog umfasst, sagen
die Hinweise, dass die Anleihe falsch zählt, *wo immer sie bewertet wird* —
in der Summe einer gehaltenen, den früheren Werten einer verkauften, dem
Vergleich einer Benchmark —, und sie nennen genau die Zeilen darunter.

#### Tab „Termine" (der Kalender des Wertpapiers, ADR-0048)

Der Tab **Termine** listet die datierten Kalenderfakten des Wertpapiers —
Geschäftszahlen, Ex-Dividenden- und Zahltag, Ende einer Haltefrist,
Indexüberprüfung, Hauptversammlung, Behördenentscheidung, Prognoseanpassung —
in der Form der Research-Zeitleiste. Jede Zeile sagt, wie gut das Datum
bekannt ist (*angekündigt*, *geschätzt*, *innerhalb eines Zeitraums*, *Monat
bekannt, Tag nicht*), woher es stammt (mit dem Quellenqualitäts-Vokabular des
Research-Logs), ob es *stattgefunden hat* und wann es zuletzt geprüft wurde.

Die letzten beiden sind verschiedene Aussagen, und die Beschriftungen halten
sie bewusst auseinander. *Angekündigt* heißt: eine Quelle hat diesen Tag
gesetzt. *Hat stattgefunden* heißt: das Ereignis ist tatsächlich eingetreten.
Ein Termin kann Monate im Voraus angekündigt sein und trotzdem noch
ausstehen, und ein nie angekündigter Termin kann genauso vergehen — deshalb
zeigt der Tab „Termine“ eine Zeile mit *Angekündigt* ohne Kennzeichen *Hat
stattgefunden*, und das ist kein Widerspruch.

Ein Termin **bucht nichts**: wird eine Dividende tatsächlich gezahlt, läuft
die Buchung wie immer über das Ledger und der Termin wird als stattgefunden
markiert.

Was im **gesamten Katalog** ansteht — gehaltene Wertpapiere und Kandidaten
gleichermaßen — erscheint als Karte **Fällig** auf der Übersicht, neben
*Abweichung vom Ziel* und der Datenqualität. Ein Wertpapier ohne Position
wird mit *ohne Bestand* markiert statt herausgefiltert.

#### Tab „Research“ (das Research-Log des Wertpapiers)

Der Tab **Research** im Detailbereich ist die menschliche Sicht auf das
Research-Log des Wertpapiers (ADR-0044): was Betreiber oder Agent über ein
Wertpapier wissen, als datierte, belegte Einträge, die **nie geändert und nie
entfernt** werden. Oben steht der abgeleitete **Thesenstand** — Status
(*Keine*, *Intakt*, *Zurückgezogen*), der aktuelle Thesentext, die
Überzeugungsstufe, die Invalidierungsbedingung, der Zeitstopp, wann und von
wem zuletzt geprüft wurde und aus welchem Eintrag er abgeleitet ist —,
darunter die Zeitleiste **neueste zuerst**. Jeder Eintrag zeigt seine Art
(These, Beleg, Invalidierungsprüfung, Ereignisergebnis, Risiko, Widerruf,
Entscheidung), seine Quellenqualität (Primärquelle, mehrere Sekundärquellen,
Wahrnehmung, ungeprüft), sein Stichdatum und seinen Autor (Betreiber, Agent
oder lokales Modell; ein maschinell erzeugter Vorschlag ist als solcher
markiert).

**Überschrift, Ereignisart und Tonalität.** Ein Beleg oder ein
Ereignisergebnis mit Überschrift — aus einer Meldung übernommen oder vom
Agenten mit Überschrift geschrieben — beginnt mit dieser Überschrift in
Fett, hinter dem Zeichen, das sein Pin im Diagramm trägt (Plus für positiv,
Minus für negativ, keins für neutral oder ohne Tonalität). Darunter stehen
Ereignisart und Tonalität in Worten (*Zahlen · positiv*), die zweite Zeile
des Tooltips am Pin. *maschinell* folgt, wo Ereignisart und Tonalität aus
der Einordnung eines Modells für die übernommene Meldung stammen
(`news_label_id` des Eintrags in der API); ein Eintrag, den ein lokales
Modell vorgeschlagen hat, behält seine eigene Markierung, *maschinell
erzeugter Vorschlag*. Ein Eintrag mit Überschrift, den ein späterer ersetzt,
ergänzt *nicht im Diagramm, weil ersetzt*, denn das Diagramm zeichnet nur
Einträge, die kein späterer ersetzt. Ein Eintrag ohne Überschrift,
Ereignisart und Tonalität sieht aus wie bisher. Der Privatsphäre-Modus
behält diese Zeilen: Sie nennen keinen Betrag.

**Der Quellenlink** zeigt nur die Domain des Links (`ir.example`) und
öffnet den vollständigen Link in einem neuen Tab: Der Link eines
Aggregators mit mehreren hundert Zeichen wird nie vollständig ausgegeben
(ADR-0056 E2). Ein Link, dessen Domain ein Browser anders schreiben würde,
etwa mit `%2E` oder einem Umlaut statt der `xn--`-Form, heißt „Link“.

Ein falscher Befund wird zurückgezogen, indem ein **Widerruf** angehängt
wird, der ihn ersetzt: Der Widerruf liest sich als „Widerruft #n“ mit der
Begründung, der ersetzte Eintrag bleibt in der Liste mit „Ersetzt durch #n“
markiert, und eine zurückgezogene These wird über der Zeitleiste mit dem
Grund des Widerrufs hervorgehoben. Nichts auf der Oberfläche ändert oder
löscht einen Eintrag — absichtlich, denn die Aufzeichnung des Irrtums ist der
Zweck des Logs.

Das Formular **Eintrag anhängen** schreibt einen Eintrag als Betreiber: Art
wählen, Quellenqualität angeben (sie wird gesetzt, nie geraten), das
Stichdatum eintragen (den Stand der Aussage, nicht das heutige Datum, wenn
beide auseinanderfallen) und optional den Quellenlink, ein „Gültig bis“ für
eine datierte Sperre und den Eintrag, den dieser ersetzt. Die Art *These*
blendet die Thesenfelder ein (Überzeugung, Invalidierungsbedingung,
Zeitstopp). Ein *Beleg* oder ein *Ereignisergebnis* nimmt außerdem eine
optionale **Überschrift** (höchstens 80 Zeichen, eine Zeile), eine
**Ereignisart** und eine **Tonalität** (positiv, neutral, negativ), wie der
Agent sie mit `notes.append` schreiben kann; nur ein Eintrag mit Überschrift
steht als Nadel im Diagramm. Jede andere Art zeigt keines der drei Felder.
Eine zu lange Überschrift, oder eine mit Zeilenumbruch oder unsichtbarem
Zeichen, wird in der Fehlerliste des Formulars abgelehnt („Überschrift: darf
höchstens 80 Zeichen lang sein“), das Feld markiert, das Getippte bleibt
stehen. Dasselbe Log ist über API und MCP lesbar und beschreibbar
(`/api/v1/securities/:id/notes` und die `portfolixir.notes.*`-Tools),
einschließlich der drei Hygiene-Reads — gehaltene Positionen ohne Eintrag
seit N Tagen, Einträge, die noch bestätigt werden müssen, und datierte
Sperren, die in N Tagen ablaufen.

**Unsichtbare Zeichen** (E25). Kein Text wird mehr mit einem Zeichen
gespeichert, das als nichts dargestellt wird — ein Leerzeichen der Breite
null, ein Steuerzeichen der Schreibrichtung, ein Tag-Zeichen, ein
Hangul-Füller, ein Variantenselektor ohne etwas zu variieren: Jedes Formular,
die API, MCP und der Import lehnen es ab
und nennen es (`U+200B`). Ein Emoji aus mehreren, verbunden durch einen
Verbinder der Breite null (eine Person am Laptop, die Regenbogenflagge), wird
gespeichert, denn der Verbinder erscheint als das Emoji; die Flaggen von
England, Schottland und Wales, aus Tag-Zeichen gebaut, und der
Nicht-Verbinder der Breite null mancher Schriften werden abgelehnt. Ein zuvor gespeicherter Text trägt dort, wo er
steht, eine Notiz **Achtung** — „Der Text enthält 2 unsichtbare Zeichen.“ (ein
Name: „Der Name enthält …“) — mit der Abhilfe und, hinter *Text mit sichtbar
gemachten Zeichen*, dem Text in der Schreibweise, die der Agent bekommt
(`Auftrags[U+200B]bestand`). Im Research-Log ist die Abhilfe **Eintrag
anhängen, der #n ersetzt**, das den Eintrag im Formular vorwählt; der Name
eines Wertpapiers wird mit **Stammdaten bearbeiten** korrigiert; die Notizen
einer Buchung, Name und Notiz einer Regel sowie die Namen von Ansichten,
Buckets, Kategorien, Verrechnungskonten und Depots tragen die Notiz dort, wo
sie bearbeitet werden, und eine saubere Neueingabe entfernt sie. Weil der neu
eingegebene Name die alte Schreibweise als früheren Namen behält, markiert der
Umbenennen-Dialog eines Verrechnungskontos oder Depots auch dessen frühere
Namen — „Ein früherer Name enthält 1 unsichtbares Zeichen. Ein Import, der
ihn genau so schreibt, bucht weiter auf dieses Depot.“ —, sodass das
Entfernen dieses Eintrags eine Wahl ist, die man sieht.

**Benchmark-Wertpapiere.** Ein Wertpapier lässt sich aus seinem Zeilenmenü
als Benchmark markieren („Als Benchmark markieren“): eine Referenzreihe, mit
der das Portfolio verglichen wird — ein Index über einen ETF, Gold über einen
ETC —, gespeist aus der gewöhnlichen Kurssynchronisation, es gibt also keine
zweite Kursquelle. Eine Benchmark wird in keinem Buchungsformular angeboten,
und die Datenqualitäts-Hinweise des Katalogs (veralteter oder fehlender
Kurs, fehlendes Logo) lassen sie in Ruhe; sie kann trotzdem gehalten werden
und ist dann einfach beides. Die API listet Benchmarks mit
`is_benchmark=true`. Für einen Vergleich braucht ein Wertpapier die
Markierung nicht: Jedes Wertpapier mit einem gespeicherten Kurs kann die
Benchmark eines Vergleichs, des Rückblicks nach dem Verkauf oder einer
Prognose sein, sodass ein gehaltener Fonds buchbar und geprüft bleibt,
während er Ihre Referenz ist, und die Basis des Vergleichs sagt, ob sie ein
markiertes, ein gehaltenes oder ein nicht gehaltenes Wertpapier gelesen hat.
Auf dem Bildschirm bieten die beiden Benchmark-Auswahlen die markierten
Wertpapiere unter **Benchmarks** an und danach die heute gehaltenen unter
**Im Bestand**; über API und MCP wird jedes Wertpapier mit Kurs
angenommen. Was der Vergleich zeigt, steht unter Performance.
Das Entfernen der Markierung (**Benchmark-Markierung entfernen**) ändert
keine festgehaltene Prognose: Messen festgehaltene Prognosen an ihm, sagt
der Hinweis, wie viele es weiter tun.

**Stillgelegte Wertpapiere.** Ein Wertpapier, das Sie nicht mehr halten und
dessen Notierung endete — ausverkauft oder delistet —, bleibt im Katalog,
weil seine Buchungen bleiben. **Stilllegen** in seinem Zeilenmenü markiert
es so: Es verlässt die Datenqualitäts-Hinweise des Katalogs (veralteter oder
fehlender Kurs, fehlendes Logo) und die Katalogzahlen, die die Übersicht in
Klammern zeigt (ein Wertpapier, das Sie nicht mehr halten, öffnet die Zeile
der Übersicht gar nicht, Issue #1417), und eine
stillgelegte Position verlässt die Datenhinweise zu veraltetem Kurs,
Handelspreis und fehlendem Kurs, weil ihr versiegter
Kurs erwartet ist. Der Hinweis *Kein Wechselkurs* behält es, weil ein
fehlender Wechselkurs die Bewertung weiter verhindert. Die Performance-Zahl
wertet seinen veralteten Kurs nicht mehr als Marktbeobachtung, eine spätere
Buchung stellt also die Basis neu fest, statt die Lücke als Rendite zu
melden — das kann frühere TTWROR-Werte ändern (#610). **Reaktivieren** im
selben Menü hebt es auf. Ihr Agent legt ein Wertpapier mit
`portfolixir.securities.update` und `is_retired` still.

#### Tab „Prognosen“ (die festgehaltenen Aussagen zum Wertpapier, ADR-0055)

Der Tab **Prognosen**, nach Research, listet die zum Wertpapier
festgehaltenen Prognosen — die Aussage, dass es eine Benchmark bis zu
einem Datum übertrifft oder hinter ihr zurückbleibt, mit einer angegebenen
Wahrscheinlichkeit — **die neueste zuerst**. Jeder Eintrag zeigt seinen
Stand, seine Nummer, den Tag der Abgabe, den Urheber (*Operator* oder
*Agent* mit dem Modell, das der Agent genannt hat) und die Aussage in
einem Satz neben ihrer Wahrscheinlichkeit: „Übertrifft *Index* bis
31.03.2027“, „Steigt bis …“ für eine absolute Aussage (`rate:0`),
„Übertrifft 2,0 % p. a. bis …“ für einen festen Satz. Der Stand ist einer
von:

- **offen · noch *n* Tage**, oder **offen · wartet auf den Schlusskurs**,
  sobald der Auflösungstag vorbei ist und der Schlusskurs, der sie
  entscheidet, noch fehlt (höchstens 7 Tage; die Zeile unter der Aussage
  nennt den letzten Tag);
- **getroffen** oder **verfehlt**, sobald aufgelöst, mit den Zahlen: die
  Rendite des Wertpapiers, die Rendite der Benchmark, die **Überrendite**
  in Prozentpunkten (jede mit zwei Nachkommastellen, damit die drei
  aufgehen) und die Daten der beiden verwendeten Schlusskurse.
  „verfehlt“ ist gedämpft, nicht rot: ein erwartbarer Ausgang, kein
  Fehler. Die Überrendite trägt keine Gewinn- oder Verlustfarbe: Das
  Badge sagt den Ausgang, das Vorzeichen die Richtung;
- **nicht aufgelöst**, mit dem Grund als Wort und als Satz (kein
  Startkurs, kein Endkurs, kein Benchmark-Kurs, kein Wechselkurs). Sie
  wird nie geschätzt.

Es folgen die Begründung und der Research-Eintrag, zu dem die Aussage
gehört (ein Link in den Tab Research). Das **ⓘ** der Zeile sagt, wie
gewertet wird: beim Lesen aus gespeicherten Schlusskursen, beide Seiten in
EUR, nur Kursrendite, mit der Grenze von 7 Tagen für einen veralteten
Kurs. **Nichts im Tab schreibt**: Eine Prognose wird über die API oder MCP
festgehalten (`POST /api/v1/predictions`,
`portfolixir.predictions.create`) und nie geändert, zurückgezogen oder
gelöscht; eine korrigierte Aussage ist eine neue, und beide zählen. Der
Tab zeigt dieselben Zahlen, die `GET /api/v1/predictions?security_id=`
antwortet. Ein Wertpapier mit Prognosen lässt sich nicht löschen, und die
Lösch-Bestätigung nennt sie unter dem, was blockiert. Wie alle Aussagen
zusammen getroffen haben, zeigt das Dashboard **Prognosen**.

### Kurse und Charts

#### Kurshistorie

Jeder Kurseintrag erfasst ein Datum und einen Decimal-Schlusskurs. Die
Preishistorie wird persistiert, sodass Wertpapier-Detailcharts aus lokalen
Datensätzen gebaut werden.

Zwei Wege, auf denen Kurse ins System gelangen:

- **Automatische Synchronisierung**: ein Hintergrund-Scheduler tickt alle sechs
  Stunden (konfigurierbar in
  `config :portfolixir, Portfolixir.Catalog.QuoteSync`) und zieht tägliche
  Schlusskurse vom konfigurierten Anbieter jedes Wertpapiers.
- **Jetzt synchronisieren**: der Button *Sync prices* in der Toolbar (und der
  Button je Wertpapier auf der Detailseite) löst eine sofortige Synchronisierung
  aus, ohne auf den nächsten Tick zu warten.

Kursquellen in dieser Iteration:

- Der Suchschritt (aus welchem Katalog das Wertpapier stammt) nutzt Portfolio
  Performance für Aktien/ETFs/Fonds und CoinGecko für Krypto. Der
  Anlage-Dialog bietet zusätzlich **Manuelle Eingabe** (auch aus dem
  Suchschritt verlinkt) für Instrumente, die kein Anbieter kennt — direkt
  zum Detailformular, gespeichert mit dem Provider-Marker `manual`. Handelt
  ein gefundenes Wertpapier an mehreren Märkten, wird der **empfohlene
  Markt** (XETR, sonst der erste EUR-Markt) zuerst mit seinem
  Börsen-Klarnamen angeboten; die übrigen Märkte liegen hinter einer
  Aufklappung *Weitere Märkte*.
- Neue Wertpapiere starten bei Konfiguration eine Hintergrund-Kurs-/Logo-
  Anreicherung. Die Logo-Erkennung läuft über eine einzelne Hintergrund-
  Warteschlange, scannt beim Start fehlende Logo-Kandidaten und wird auch nach
  Importen ausgelöst. Die ETF-Logo-Erkennung probiert bekannte Emittentennamen
  vor dem einzelnen Fondsnamen (zum Beispiel iShares, Vanguard, Lyxor, Amundi,
  Xtrackers, SPDR, Invesco). Staatsanleihen nutzen die Anlageklasse
  `government_bond` für ISIN-Länderflaggen-Fallbacks.
- Der Kurshistorien-Abruf nutzt Yahoo Finance für beide. Zwei Gründe:
  - PPs eigene API bietet nur Suche, keine Preishistorie.
  - CoinGeckos kostenlose öffentliche API begrenzt die Historie auf 365 Tage
    (`error_code 10012`); Yahoo liefert die volle tägliche Reihe für Krypto über
    die Symbolform `<TICKER>-<CURRENCY>` (z. B. `BTC-USD`).
- Portfolio Performance search can provide symbols for some bonds and leveraged
  products. Yahoo remains usable when a suitable symbol exists und auf dem
  Wertpapier gespeichert ist.
- Ariva is not used as a quote adapter. Sein historischer Endpunkt für
  Hebelprodukte ist derzeit für diesen lokalen Standard-Anwendungsfall blockiert.
- Bundesbank is relevant for German federal securities and yield data, not a
  general ISIN quote provider.
- No API-key-based providers und keine inoffizielle Scraping-Abhängigkeit werden
  als Standard-Kursquellen verwendet.
- No new bond or leveraged-product quote adapter is implemented in this batch.

Yahoo wird mit `period1=0` und `period2=<now>` abgefragt, sodass es die volle
verfügbare tägliche Historie liefert — `range=max` rechnet bei Tickern mit langer
Historie still auf monatlich herunter.

**Eine Antwort in einer anderen Währung wird abgelehnt** (#1411). Yahoo nennt
die Währung der Notierung, für die es antwortet; ist das nicht die eigene
Währung des Wertpapiers — ein Ticker, der auf eine Dollar-Notierung einer
Euro-Aktie oder auf ihr ADR zeigt —, speichert die Synchronisierung keinen
ihrer Schlusskurse und meldet dieses Wertpapier als fehlgeschlagen
(`currency_mismatch` über die API), während die übrigen synchronisiert
werden. Verglichen wird wie geschrieben: Eine Londoner Notierung in Pence
(`GBp`) wird für ein Wertpapier in Pfund (`GBP`) abgelehnt, ebenso die
anderen Untereinheiten, die Yahoo nutzt (`ZAc`, `ILA`). Eine Antwort ohne
Währung wird gespeichert wie bisher. Ticker (oder Börse) korrigieren und neu
synchronisieren. Ein genannter Wert, der gar kein Währungscode ist (nicht
drei Buchstaben), wird ebenso abgelehnt, als `invalid_currency`, und die
Anbieterwährung, die eine frühere Synchronisierung festgehalten hat, bleibt
stehen.

Jede Synchronisierung, die die Währung des Anbieters liest, hält sie am
Wertpapier fest, auch eine abgelehnte (#1415), zusammen mit der Zeit des
Lesens; geschrieben wird sie nur, wenn sie sich ändert, und das
Prüfprotokoll hält jede Änderung unter dem Systemjob `quote_sync` fest. Ein
Wertpapier, dessen gespeicherte Anbieterwährung von seiner eigenen abweicht,
steht in der Datenqualitätsmenge *Währung abweichend*, gezählt auf der
Übersicht und einen Chip entfernt auf der Wertpapierseite: Das schließt eine
Reihe ein, die vor dieser Prüfung gespeichert wurde und die die
Synchronisierung nie neu schreibt. Ein Wertpapier, das vor dem Upgrade mit
der neuen Spalte synchronisiert wurde, ist bis zu seiner nächsten
Synchronisierung noch unbekannt, nie abweichend. Was zu tun ist, bleibt bei
Ihnen: Ticker korrigieren, neu synchronisieren, dann die alten Kurse freigeben
oder korrigieren.

Wertpapiere, deren Anbieter keinen Kurs-Adapter hat oder deren Adapter nicht
laufen kann, weil Pflichtfelder wie der Ticker fehlen, werden mit einem Grund als
übersprungen gemeldet. Fehlgeschlagene Adapter-Aufrufe werden getrennt von
erfolgreichen Synchronisierungen gemeldet.

**Eine Kursquelle *Manuell* oder *Keine* hält die Synchronisierung an**
(#1410). In den Stammdaten des Wertpapiers gesetzt (*Kursquelle*), hält sie
jede Synchronisierung vom Wertpapier fern: der sechsstündliche Lauf, *Kurse
aktualisieren* in der Werkzeugleiste und *Kurse aktualisieren* im Zeilenmenü
überspringen es und fragen keinen Anbieter, und die Antwort des Zeilenmenüs
lautet „Für dieses Wertpapier gibt es keinen Kursanbieter.“ So bekommt es nur
die Kurse, die Sie von Hand pflegen. **Ein stillgelegtes Wertpapier**
überspringen der sechsstündliche Lauf und *Kurse aktualisieren* in der
Werkzeugleiste ebenfalls; *Kurse aktualisieren* im Zeilenmenü holt es
weiterhin, wenn Sie seine Historie auffüllen wollen. Beides zählt in der
Antwort der Synchronisierung als übersprungen.

Von Hand eingetragene Kurse gewinnen gegen synchronisierte: Die
Synchronisierung überschreibt nie eine gespeicherte Zeile mit der Quelle
`manual`, auch wenn die Anbieter-Historie dasselbe Datum abdeckt. Jede
Synchronisierung meldet, wie viele manuelle Zeilen sie unangetastet gelassen
hat, und protokolliert eine Warnung, wenn diese Zahl größer als null ist.
Wer einen Kurs von Hand bearbeitet, überschreibt weiterhin den gespeicherten
Wert — auch zuvor synchronisierte.

##### Ein Kurs, der nicht zu den Buchungen passt (Issue #1101)

Ein Ticker oder eine Online-ID, die auf eine andere Notierung zeigt, speichert
frische Kurse des falschen Instruments. Der Bestand wird mit ihnen bewertet,
und weil der Kurs aktuell ist, markiert ihn sonst nichts. Deshalb werden die
gespeicherten Kurse jedes Wertpapiers mit seinen eigenen Buchungen
verglichen, gehalten oder nicht (Issue #1414): Für jeden Kauf, Verkauf
und jede bepreiste Einlieferung wird der gespeicherte Kurs am Tag der
Buchung, oder der letzte innerhalb von 7 Tagen davor, mit dem Preis je
Stück der Buchung in der Währung des Wertpapiers verglichen (eine Buchung
in anderer Währung mit ihrem Bein in der Wertpapierwährung). Das
Wertpapier wird genannt, wenn
dieser Kurs bei mindestens einer Buchung unter der Hälfte oder über dem
Doppelten des Preises je Stück der Buchung liegt. Eine Aktie, die auf das
Zwanzigfache gestiegen ist, wird nie genannt, weil jede ihrer Buchungen zum
Kurs ihres eigenen Tages passte; ein vom ersten Tag an falsch zugeordneter
Ticker wird genannt, ebenso ein Pence-/Pfund-Fehler. Auch ein verkauftes
Wertpapier wird verglichen: Seine gespeicherten Kurse speisen weiter den
Snapshot-Vergleich, die Rückschau auf Verkäufe und jedes TTWROR-Fenster
über seine Haltedauer, also wird eine Anbieterreihe, die nach dem Verkauf
rückwirkend um einen Split bereinigt wurde, gegen Buchungen in den alten
Einheiten genannt. Eine Benchmark bleibt außen vor, ein stillgelegtes
Wertpapier, solange es nicht gehalten ist, wie bei den anderen Mengen.

- Eine Buchung zum Preis 0 — Gratisaktien, eine Einlieferung ohne Kosten —
  hat kein Verhältnis und wird übersprungen, und eine Buchung ohne Kurs in
  ihrem Fenster wird nicht verglichen.
- Kurse und Preise werden auf einer Split-Basis verglichen: Die
  rückwirkend bereinigten Kurse eines Anbieters werden so gelesen, wie am
  Tag der Buchung gehandelt wurde, ein erfasster Split wird also nicht
  genannt. Ein nicht erfasster Split wird genannt: den Split erfassen (der
  Split-Assistent auf der Seite des Wertpapiers), dann verschwindet der
  Befund.
- Eine Anleihe, die der Zwei-Skalen-Wächter nennt (siehe *Anleihen*), wird
  hier nicht noch einmal gezählt. Eine Anleihe mit 1.000er Stückelung, je
  Stück gebucht neben Prozentkursen, etwa ein Zehntel ihres gebuchten
  Preises, liegt außerhalb beider Zwei-Skalen-Bänder und wird hier genannt;
  ihre Korrektur ist die gebuchte Stückzahl.

Der Befund ist ein **Problem**: Gebuchter Preis und Kurs sind zwei
gespeicherte Fakten über einen Tag, mehr als einen Faktor zwei auseinander,
also ist entweder der Wert (ein falscher Kurs) oder Einstand und Ergebnis
(eine falsche Buchung) in den Summen falsch. Die Datenqualitätszeile der
Übersicht zählt die gehaltenen Wertpapiere, die er nennt („2 gehaltene
Wertpapiere, deren Kurse nicht zu ihren Buchungen passen"), und verlinkt auf
`?dq=implausible_quote&holding=held`, wo sie unter dem entfernbaren Chip
*Kurs passt nicht zu Buchungen* stehen; ohne den Chip *Im Bestand* hält
die Liste auch die verkauften — dorthin verlinkt das „(im Katalog n)" der
Zeile, wo beide Zahlen abweichen (Issue #1417) —, und die Seite eines
verkauften trägt den Hinweis ebenso: Er sagt, dass der Vergleich nach dem
Verkauf und die Renditen über die Haltedauer falsch sind, wo der eines
gehaltenen Wert oder Einstand nennt. Der Abschnitt **Datenhinweise** nennt
jede Position seiner Ansicht mit der Buchung und dem Kurs ihres Tages und
verlinkt auf den Tab **Kurse** des Wertpapiers. Der Agent liest dieselbe
Menge, mit der Buchung, der jedes Wertpapier widerspricht, ob es gehalten
ist, und der Regel, über
`GET /api/v1/securities?data_quality=implausible_quote`. Nichts wird
umgerechnet.

**Was ihn aufhebt.** Zuerst die Kursquelle prüfen (Ticker, Börse), dann die
Buchung. Der Yahoo-Adapter holt bei jeder Synchronisierung die ganze Reihe,
die erste Synchronisierung nach korrigierter Zuordnung schreibt also die
Kurse an den Buchungstagen neu. Ein Tag, an dem die neue Notierung nicht
handelt, behält den alten Kurs, und ein manueller Kurs wird nicht
überschrieben, bis er freigegeben (siehe *Manuelle Kurse freigeben* unten)
oder von Hand korrigiert wird.

##### Manuelle Kurse freigeben (T-9)

Jeder Kurs, den die API oder Ihr Agent schreibt, wird als **manuell**
gespeichert, und ein manueller Kurs gewinnt gegen den des Anbieters. Um Tage
an den Anbieter zurückzugeben, öffnen Sie den Tab **Kurse** des Wertpapiers.
Hat das Wertpapier manuelle Kurse, zählt eine Notiz über der Tabelle sie über
die **ganze gespeicherte Historie** — nicht nur über den Zeitraum der
Tabelle — mit dem ersten und letzten Datum (*7 manuelle Kurse in der
gespeicherten Historie, vom 2026-06-30 bis 2026-09-16.*; *alle gespeicherten
Kurse sind manuell*, wenn das so ist). Ihr **Freigeben…** öffnet einen Dialog
mit dem Wertpapier im Titel:

- **Von** und **Bis** sind mit dem ersten und letzten manuellen Datum
  vorbelegt; beide sind eingeschlossen. Chips darunter füllen das Paar:
  **Alle** und jeder Abschnitt manueller Kurse (eine Folge ohne Kurs des
  Anbieters dazwischen, die fünf jüngsten), jeweils mit seiner Zahl; sind es
  mehr als fünf, sagt eine Zeile unter den Chips, wie viele es sind, und
  **Alle** umfasst jeden.
- Ein Satz sagt, was geschieht: Die manuellen Schlusskurse im Zeitraum werden
  entfernt und mit ihren Werten im Audit-Journal festgehalten, die Kurse des
  Anbieters im Zeitraum bleiben, und die nächste Kursaktualisierung speichert
  für diese Tage den Schlusskurs des Anbieters — bis dahin haben sie keinen
  Kurs. Kann die Kursaktualisierung das Wertpapier nicht abfragen — kein
  Adapter für seinen Anbieter, oder ein Anbieter, der einen Ticker braucht,
  den das Wertpapier nicht hat —, sagt eine Achtung-Notiz, dass die
  freigegebenen Tage ohne Kurs bleiben.
- Die Bestätigung nennt, wie viele manuelle Kurse der Zeitraum enthält
  (*7 manuelle Kurse freigeben*), und nur sie gibt frei: Enter in einem
  Datumsfeld zählt neu und prüft das Paar, mehr nicht. Ein Zeitraum ohne
  manuellen Kurs lässt die Bestätigung deaktiviert, mit dem Grund daneben;
  ein *Bis* vor seinem *Von* oder ein Feld, das kein Datum ist, wird am Feld
  genannt, und nichts wird geschrieben. Enthält der Zeitraum beim Bestätigen
  inzwischen eine andere Zahl manueller Kurse (Ihr Agent hat einen
  geschrieben oder freigegeben), wird ebenfalls nichts geschrieben: Der
  Dialog nennt die neue Zahl und bittet, erneut zu bestätigen.

{% include screenshot.html name="quote-release" alt="Der Dialog Manuelle Kurse freigeben über dem Kurse-Tab eines Wertpapiers: Von und Bis, der Chip Alle und die fünf jüngsten Abschnitte mit ihrer Zahl, die Zeile, dass es sieben Abschnitte sind, der Satz, was geschieht, und die Bestätigung, die 13 manuelle Kurse nennt" %}

*Manuelle Kurse freigeben, auf dem synthetischen Demo-Datensatz.*

Nach der Freigabe sagt der Tab, wie viele Kurse von wann bis wann freigegeben
wurden, mit **Kurse aktualisieren** als nächstem Schritt, wo eine
Aktualisierung helfen kann — sie aktualisiert nur dieses Wertpapier —, bis Sie
die Meldung schließen oder weitergehen. Nichts auf der Seite stellt einen
freigegebenen Kurs wieder her; das Journal hält ihn fest. Auf dem Telefon
öffnet sich der Dialog als Blatt von unten.

Das Ergebnis einer Kursaktualisierung sagt, wie viele manuelle Kurse stehen
blieben, wo der Anbieter für denselben Tag einen Schlusskurs lieferte (*2
manuelle Kurse blieben stehen, wo der Anbieter einen Schlusskurs lieferte.*);
eine Aktualisierung, die ein Wertpapier übersprungen hat, sagt in Worten,
warum. Auf dem Telefon zeigt der Kurse-Tab jeden Kurs als zweizeilige Zeile —
das Datum über seiner Quelle, rechts der Schlusskurs und darunter der
gespeicherte Wert, wo ein Split den Kurs angepasst hat —, sodass die Quelle
jedes Kurses ohne Wischen durch die Tabelle lesbar ist. Die Kursbasis-Zeile
über der Tabelle oder den Zeilen nennt die Basis einmal; das ⓘ an ihrem Ende
sagt, was die Spalte Gespeichert der Tabelle und die Zeile unter dem
Schlusskurs einer Telefonzeile zeigen.
Ihr Agent liest dieselbe Zusammenfassung mit
`GET /api/v1/securities/:security_id/quotes/manual` (MCP
`portfolixir.quotes.manual`) und gibt mit `portfolixir.quotes.release` frei.

#### Wertpapier-Detailchart

Ohne ausgewähltes Wertpapier füllt die Wertpapierliste den Arbeitsbereich der
Seite. Ein Klick auf eine Zeile öffnet `/securities/:id` in einem vertikal
geteilten Arbeitsbereich: die Liste bleibt im oberen scrollbaren Bereich und der
gewählte Detailbereich öffnet sich darunter. Der horizontale Trenner kann am
Desktop gezogen oder per Tastatur angepasst werden; mobil wird ein gestapeltes
Layout genutzt.

Die Reiterzeile des Detailbereichs ist ein einziger Tastaturstopp: **Tab**
landet auf dem gewählten Reiter, **Pfeil links/rechts** wechseln zum vorigen
oder nächsten Reiter (am Ende geht es von vorn weiter), **Pos1** und **Ende**
springen zum ersten und letzten, und der Reiter, der den Fokus erhält, öffnet
seinen Bereich. Öffnet die Seite auf einem Reiter — über einen Link, ein
Neuladen, Zurück oder Vor oder eine geteilte Adresse —, rollt die Zeile diesen
Reiter ins Bild; das zählt auf dem Telefon, wo die elf Reiter nicht
hineinpassen.

Der Detailbereich zeigt einen serverseitig gerenderten SVG-Preischart mit:

- Zeitraum-Buttons (1M / 3M / 6M / YTD / 1J / 3J / 5J / Max). Der Kurse-Tab
  nennt denselben Zeitraum. **Benutzerdefinierter Zeitraum …** daneben nimmt
  ein Von- und ein Bis-Datum (`JJJJ-MM-TT`) in einem kleinen Popover am
  Bedienelement: Eine verdrehte oder unlesbare Eingabe wird am Feld
  abgelehnt, das sie beheben kann, und der angewendete Zeitraum steht als
  Chip mit seinen Daten neben den Buttons, bis einer von ihnen ihn ersetzt.
- Einem Schalter *Log scale* (logarithmische Y-Achse).
- Einem Schalter *Show transactions*, der Kauf-/Verkauf-Marker aus dem Ledger
  überlagert — formcodierte Dreiecke (▲ Kauf, ▼ Verkauf), die Richtung ist
  also ohne Farbe erkennbar.
- Einem Schalter „Notizen anzeigen“, der die Research-Log-Einträge mit
  Überschrift als Pins am oberen Rand des Diagramms zeichnet (siehe
  [Notizen im Diagramm](/de/handbook/news.html#notizen-im-diagramm)).
- Einem Schalter **Einstandspreis**, der die Durchschnittskosten, die der
  Reiter **Bestände** des Wertpapiers nennt, Tag für Tag zeichnet (seit
  Sprint 35, Issue #1515): den gleitenden Durchschnitt der Kosten über
  alle Depots,
  den Ein- und Auslieferungen und Umbuchungen bewegen, wie sie den Bestand
  bewegen, auf der Split-Basis des Diagramms. Eine Buchung mit Datum nach
  heute bleibt bis zu ihrem Datum draußen, und die Linie endet beim letzten
  Kurs auf dem Betrag, den der Reiter Bestände zeigt. Solange nichts
  gehalten wird, gibt es keine Durchschnittskosten, darum endet die Linie
  am Tag, an dem eine Position schließt, und beginnt beim nächsten Kauf neu.
  Die Linie deckt den gezeigten Zeitraum: Eine Position, die vor ihm
  gekauft wurde, beginnt am ersten Tag des Zeitraums mit den
  Durchschnittskosten, die an dem Tag gelten. Sie springt an dem Tag, an
  dem eine Buchung die Durchschnittskosten ändert, und die Kursachse wird
  so weit, dass ein Einstand unter oder über jedem Kurs im Diagramm
  bleibt.
- Einem Button *Sync prices for this security*.

**Aktiensplits und die Kursbasis (ADR-0028).** Nach dem Buchen eines Splits
zeigen Chart und Kurse-Tab eine **split-bereinigte** Serie, die zur Lesezeit
abgeleitet wird: manuell erfasste (rohe, wie gehandelte) Schlusskurse vor dem
Wirksamkeitsdatum werden durch das kumulierte Verhältnis aller späteren
Splits geteilt, während anbieter-synchronisierte Zeilen — vom Anbieter
bereits rückwirkend angepasst — unverändert durchlaufen; nichts wird doppelt
angepasst. Die wirksame Basis („split-bereinigt“, „anbieterbereinigt“ oder
gemischt) steht unter dem Chart und auf dem Kurse-Tab, dessen Tabelle eine
Spalte *Gespeichert* mit den unveränderten Werten behält — gespeicherte
Kurshistorie wird nie verändert, und das Löschen eines versehentlich
gebuchten Splits stellt jeden Chart und jede Kennzahl exakt wieder her.
Bestände, Bewertungen, Performance-Serien, Snapshot-Vergleiche und die
Kennzahlen der Wertpapierliste preisen über dieselbe basisbewusste Engine,
sodass ein alter Vor-Split-Kurs (oder der Rückgriff auf den letzten eigenen
Handelspreis) eine Nach-Split-Position nie zum unbereinigten Preis bewertet.
Für Anbieter, die ihre Historie nie rückwirkend anpassen, bieten die
Stammdaten des Wertpapiers (hinter **Bearbeiten** in der Kopfzeile der
Detailansicht) den Schalter **Synchronisierte Kurse als roh behandeln**, der
die Roh-Basis für dessen synchronisierte Zeilen erzwingt. Die Splits eines
Wertpapiers, jeder mit seinem eigenen Betrag gezählt (2:1 und 1:2 zählen
beide 2), multiplizieren sich auf höchstens 10^12: Der Split-Assistent lehnt
ein Verhältnis darüber ab und bucht nichts, denn keine echte Aktienhistorie
kommt in die Nähe.

**Der Reiter Übersicht liest, Bearbeiten schreibt.** Die Detailansicht
öffnet auf **Übersicht**, einer Lesefläche (Issue #804): sechs Kennzahlen —
letzter Kurs mit Datum oder Veraltet-Marker, Tagesänderung, die
Ein-Jahres-Kursrendite, die gehaltene Stückzahl mit dem Depot, der Wert der
Position und das unrealisierte Ergebnis mit seinem Prozentsatz gegen den
Durchschnittseinstand — darunter der Kursverlauf als kleiner Chart und eine
Basiszeile mit Kursquelle, Anlageklasse, der zugeordneten Kategorie eines
eigenen Klassifizierungsbaums sowie WKN und Börse, die die Kopfzeile nicht
trägt. Der aus dem Research-Log abgeleitete Thesenstand (ADR-0044) und die
persönliche Notiz stehen als Karten daneben; die Thesenkarte führt zum
Reiter Research, und die Notiz zeigt erst nach **Hinzufügen** oder
**Bearbeiten** ein Feld. Vorher rendert der Reiter kein Eingabefeld. Die
Stammdaten — Name, Identifikatoren, Währung, Börse, Anlageklasse,
Kursquelle und deren URL, der Roh-Kurse-Schalter und die Notiz — liegen im
Dialog, den **Bearbeiten** in der Kopfzeile öffnet; es ist derselbe Dialog
wie im Zeilenmenü der Liste.

**Keine Rendite ohne aktuellen Schlusskurs** (seit Sprint 40, Issue #1525).
Die Ein-Jahres-Kursrendite der Übersicht und die Spalten **Performance 1M**
und **Performance 1J** der Liste (in der Spaltenauswahl) brauchen einen
Schlusskurs nach dem Beginn des Zeitraums, 30 oder 365 Tage zurück: ein
Wertpapier, dessen neuester Schlusskurs älter ist, zeigt dort „—“, nie
0,0 %, denselben Strich, den ein Wertpapier mit weniger als einem Jahr
Schlusskursen zeigt. Bei einer Sortierung nach einer der beiden Spalten
steht es in beiden Richtungen zuletzt, unter den Wertpapieren ohne die
Kennzahl, in der Liste und für deinen Agenten. Ein Wertpapier mit aktuellem
Schlusskurs behält seine Zahl wie bisher.

**Die Summe einer Position, und ein Depot, das sie auslässt** (seit Sprint
40, Issue #1528). **Bestand**, **Wert** und **Unrealisiert** der Übersicht
und die Zeile **Gesamt** des Reiters **Bestände** lesen eine Summe für das
Wertpapier und zeigen damit auf beiden Reitern dieselbe Summe. Der Wert zählt
die Depots mit einem Preis; das unrealisierte Ergebnis und sein Prozentsatz
zählen die Depots mit einem Preis und einem Einstand in der Währung des
Wertpapiers. Ein Depot, dessen Einstand sich in dieser Währung nicht angeben
lässt — Stücke eines Dollar-Wertpapiers, über ein Euro-Konto gekauft, ohne
Dollarbetrag in der Buchung und ohne gespeicherten Kurs für ihren Tag —
behält seine Zeile mit „—“ für Einstand und Ergebnis, und die Summe lässt es
aus und sagt das: unter der Tabelle **Bestände** nennt ein Hinweis das Depot
(„1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand in
USD herleitbar: Depot Süd.“), und unter der Zahl der Übersicht sagt eine
Zeile nach dem Prozentsatz, statt „gegen den Durchschnittseinstand“, was die
Zahl zählt: „1 von 2 Depots, ohne Depot Süd“. Unter **Wert** steht keine
solche Zeile: ein Wertpapier hat einen Preis für alle seine Depots, also
zählt der Wert jedes Depot oder liest, ist kein Preis bekannt, „—“. Ohne
Preis liest auch das unrealisierte Ergebnis „—“, ohne Depot-Zeile, und der
Hinweis des Reiters **Bestände** sagt, dass für das Wertpapier kein Preis
bekannt ist. Mehr als drei Depots werden als drei genannt und gezählt („Depot A, Depot B, Depot C und 2 weitere“). Die
Zeile **Gesamt** zeigt jetzt auch den Prozentsatz der Summe in ihrer Spalte
„%“, oder den Strich „Keine Rendite: keine Kostenbasis“, wo das Ergebnis auf
keinem Einstand steht. Ohne ein Depot mit Einstand liest das Ergebnis „—“,
und der Hinweis nennt die Depots trotzdem.

**Einen Split erfassen.** Der Button **Split erfassen** in der Detailansicht
öffnet einen geführten Assistenten: Verhältnis als neu:alt eingeben (2:1
verdoppelt die Stückzahl, 1:10 ist ein Reverse Split) und den Stichtag
wählen — der Dialog zeigt die Wirkung live als Vorschau: Stückzahl vor und
nach dem Stichtag plus die resultierende aktuelle Position (ein Kauf oder
Verkauf mit Datum nach heute zählt ab seinem Tag), eine Zeile je betroffenem
Portfolio — zusammen mit jeder Warnung, bevor irgendetwas
geschrieben wird: ein Stichtag vor der importierten Historie (die
Stückzahlen können bereits nach-Split sein) und die Kursbasis-Prüfung der
gespeicherten Schlusskurse rund um den Stichtag (Widerspruch oder zu wenige
Kurse zur Prüfung). Das Bestätigen bucht dasselbe erstklassige
Split-Ledger-Ereignis, das auch API und MCP-Werkzeuge anlegen — eine
journalisierte Transaktion je positioniertem Portfolio, atomar — und Chart,
Bestände und Transaktionen aktualisieren sich sofort. Ungültige Eingaben
(ein 1:1-Verhältnis, ein Datum in der Zukunft, keine gehaltene Position oder
ein zweiter Split am selben Tag, der unter Nennung des bereits gebuchten
Ereignisses abgelehnt wird) bleiben inline im Dialog.
