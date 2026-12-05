---
layout: docs
title: Produktdokumentation
description: Portfolixir-Handbuch zum aktuellen Verhalten der lokalen Portfolioverwaltung.
lang: de
lang_en: /product-documentation.html
lang_de: /de/product-documentation.html
---

# Produktdokumentation

## Überblick

Portfolixir ist eine selbst gehostete, lokal-first Phoenix-Anwendung für die
Verwaltung eines einzelnen Portfolio-Workflows. Sie ist bewusst eng gefasst:

- Manuelles Anlegen von Wertpapieren, Portfolio, Konten und Transaktionen.
- Massenimport von Portfolio-Performance-Transaktionsexporten im Format
  CSV/JSON v1 über einen Vorschau-und-Anwenden-Workflow.
- Bestände werden aus der Transaktionshistorie abgeleitet, mit Einstandswert und
  nicht realisiertem Gewinn/Verlust.
- Klassifizierungsbäume ordnen Wertpapiere; Zielgewichte je Kategorie treiben
  eine SOLL/IST-Allokationsaufschlüsselung mit Drift.
- Mehrwährungs-Portfolios werden über gespeicherte Wechselkurse bewertet.
- Wertpapierpreise werden als Kurshistorie gespeichert und in einem
  Wertpapier-Detailchart angezeigt.
- Unterstützte Funktionen sind über die UI, die JSON-API und den
  MCP-Begleitdienst verfügbar.
- Keine Broker-Synchronisierung, keine Bank-Synchronisierung, keine
  Handels-Engine, kein Zahlungs-Flow, kein Order-Flow, kein Rebalancing, keine
  Dokumentenerfassung und kein KI-gestütztes Verhalten.

## Produktmodule

Die Codebasis ist in lokale Domänenmodule plus die Web-Schicht aufgeteilt:

- `Portfolixir.Catalog`
  - Wertpapiere und Kurs-Entitäten
  - Wertpapier-Metadaten und Kurssätze
- `Portfolixir.Portfolios`
  - Portfolios
  - Geldkonten
  - Depots
  - Zielgewichte und SOLL/IST-Allokation
- `Portfolixir.Ledger`
  - Manuelle Kauf-/Verkauftransaktionen
  - Bestandsberechnung aus unveränderlicher Historie
- `Portfolixir.Classifications`
  - Eigene und integrierte Klassifizierungsbäume und Zuordnungen
- `Portfolixir.Fx`
  - Wechselkurse und Mehrwährungsumrechnung
- `PortfolixirWeb`
  - Routen, Seiten, LiveViews und JSON-API
- `mcp-server/`
  - TypeScript-MCP-Begleitdienst, der die JSON-API kapselt

Integrationsdetails für `/api/v1` und `mcp-server/` sind separat unter
[API und MCP](integration/api-and-mcp.html) dokumentiert.

## Kern-Workflow

1. Lege ein oder mehrere Wertpapiere mit grundlegenden Identifikationsdaten an.
2. Lege ein Geldkonto und ein Depot an und verknüpfe sie (nirgendwo eine
   Portfolio-Entscheidung — siehe unten).
3. Erfasse manuelle Kauf- und Verkauftransaktionen mit Decimal-basierten Mengen-
   und Preiswerten.
4. Importiere optional einen Portfolio-Performance-Transaktionsexport über
   Imports, prüfe die Vorschau, ordne fehlende Konten zu und wende dann atomar an
   (das interne Default-Portfolio, das ein erster Import anlegt, bleibt auch
   dann bestehen, wenn der Import fehlschlägt).
5. Öffne die Bestandsansicht, um die aktuelle Position je Wertpapier zu prüfen.
6. Erfasse Wertpapierkurse im Zeitverlauf und behalte die Historie für
   reproduzierbare Charts.
7. Prüfe aktuelle Bestände und das Verhalten der Kurscharts direkt in der App.

## Wertpapiere

Jedes Wertpapier ist ein erstklassiges Objekt mit stabilen Identitätsfeldern und
Markt-Metadaten. Sie bilden die Basis für alle Transaktions- und
Bestandsberechnungen.

### Inferenz der Anlageklasse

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

#### Nicht klassifizierte Wertpapiere finden und korrigieren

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

#### Buchstaben-getrennte Namen aus Portfolio Performance

Portfolio Performance exportiert Namen manchmal mit einem Leerzeichen zwischen
jedem Zeichen — z. B. `I b e r d r o l a S . A . A c c i o n e s`. Der
JSON-Parser erkennt dieses Muster (die Mehrheit der durch Leerzeichen getrennten
Tokens sind einzelne Zeichen, mindestens vier Tokens) und führt die Tokens
zusammen, bevor die Heuristiken laufen, sodass Rechtsform-Suffixe auch aus
solchen Exporten zuverlässig erkannt werden.

### Verlinkbare Filter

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
Liste geladen wurde, lädt eine Zeilenaktion auf dieser Zeile die Liste neu,
statt nichts zu tun, schließt ein darauf geöffnetes Detail und sagt, warum
die Zeile ging: „„…“ wurde inzwischen gelöscht; die Liste ist neu geladen.“
oder „„…“ wurde inzwischen in … zusammengeführt; die Liste ist neu geladen.“,
das Wertpapier, das die Historie jetzt trägt, verlinkt. Der Hinweis rückt an
den oberen Fensterrand und erhält den Tastaturfokus, denn das Menü, das ihn
hatte, ging mit der Zeile. Der Dialog für ein neues Wertpapier antwortet
genauso (Issue #1072): Wurde das Wertpapier, das seine Suche gefunden hat
(„Dieses Wertpapier existiert bereits“), gelöscht oder zusammengeführt, bevor
**Online-Felder übernehmen** oder **Vorhandenes aktualisieren** gedrückt
wurde, schließt sich der Dialog, die Liste lädt neu, und derselbe Hinweis
nennt den Treffer.

### Klassifikations-Spalten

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

### ISIN-Wechsel (Früher-ISIN-Aliasse)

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

### Ein doppeltes Wertpapier zusammenführen (ADR-0050 §9)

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
nachher, gezählt, wie die Bestände des Vermögens sie zählen (seit Sprint 35,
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
Kursbasis. Der zweite Schritt zeigt genau dieses Paar als Vorschau, zuerst als
zwei Karten — die Namen sind oft gleich, deshalb zeigt jede ihre ISIN, ihre
Buchungen und den Tag, an dem sie angelegt wurde. Dann folgt die Wahl der ISIN
als zwei Optionen, jede mit dem Satz, welche ISIN die frühere wird; keine ist
vorausgewählt, und *übernehmen* fragt nach dem Tag des Wechsels. Danach der
Bestand in Stück vorher und nachher (und nach dem Entfernen der gleichen
Buchungen), die Zahlen, die gleichen Buchungen mit ihrer eigenen Wahl, die von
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
Vergleich der Vermögens-Seite auf dieses Wertpapier um, mit demselben Hinweis
unter der Performance-Überschrift. Ein Rückgängigmachen gibt es nicht; das
Protokoll der Zusammenführung und das Audit-Journal zeigen, was sie getan hat.

### Identitätsfelder, die einfrieren (ADR-0050 §11)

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

### Abgeleitete Kennzahlen im Chart-Tab (ADR-0047)

Der **Chart**-Tab des Detailbereichs trägt die abgeleiteten Kennzahlen des
Wertpapiers unter der Kurshistorie, die sie beschreiben: **SMA-50** und
**SMA-200** mit dem Abstand des letzten Schlusskurses zu beiden — als zweite
und dritte Serie im Chart gezeichnet, damit eine Kreuzung sichtbar ist —
sowie **Volatilität**, **maximaler Drawdown**, **Momentum** und der Abstand
zum **52-Wochen**-Hoch und -Tief.

Ein Zeitraum-Steuerelement: die Kennzahlen folgen den Bereichs-Buttons des
Charts. Die gespeicherten Fenster sind 30, 90 und 365 Tage; ein Bereich
rastet auf das nächstkleinere, und **jede Zelle nennt das verwendete Fenster**
samt **Beobachtungszahl**. Unterhalb ihres Minimums liest sich eine Kennzahl
als *nicht berechenbar* und zeigt trotzdem, wie viele Beobachtungen vorlagen.

Die Zahlen stehen über den **eigenen** splitbereinigten Schlusskursen in der
**eigenen** Währung, nie umgerechnet. Ein Tag ohne gespeicherten Schlusskurs
erzeugt keine Renditebeobachtung. **Der Block berichtet, er bewertet nicht** —
es gibt kein Signal, kein Rating und keine Empfehlung darin.

### Halving-Zyklen im Chart (ADR-0059, ADR-0060)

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
ohne Ersatz ([Home-Deployment](home-deployment.html)). Sie muss `https`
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
  seine Beschriftung steht, wo sie keine andere verdeckt, im Diagramm), Top ▲ und Tief ▼ jedes Zyklus mit Datum und
  Schlusskurs und die beiden Bänder. **Strecken** schaltet die Linien
  dazwischen: **Top ↔ Tief** ist an, **Top – Top** und **Tief – Tief**
  lassen sich dazuschalten. Jede Strecke trägt ihre Tage und ihre
  Veränderung; eine Linie läuft nie über das letzte Top oder Tief hinaus,
  sie geht von dort als Kegel in ihren Teil des Bandes weiter.
- **Ausgerichtet** legt die Zyklen ab ihrem Halving übereinander, jeden auf
  den Schlusskurs seines Halving-Tages indexiert, auf logarithmischer
  Skala, den laufenden Zyklus kräftig gezeichnet, mit dem Band des nächsten
  Tiefs in Zyklustagen.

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
das tiefer fällt, ersetzt es. Sein Tief ist nur „bisher“, bis der Zyklus
beim nächsten Halving schließt. Unter dem Chart zählt eine Zeile die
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
und, sobald das Tief des laufenden Zyklus endgültig ist, von diesem Tief).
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
verankert ist (ein Rückgang um 20 %)“). Ein Stand wird aus den
gespeicherten Schlusskursen gelesen: **offen** vor Beginn des Fensters,
**läuft**, solange es begonnen hat und kein Schlusskurs ins Band kam,
**erreicht**, sobald einer kam, **verfehlt**, wenn das Fenster ohne einen
endete.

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

**Die Zyklus-Karte in der Übersicht.** Jedes Wertpapier mit der Ansicht
bekommt in der Übersicht eine Karte „‹Name›-Zyklus“ (zum Beispiel
**Bitcoin-Zyklus**), nach Namen geordnet: **Nächstes Tief** und **Nächstes
Top** mit ihren Zeitfenstern, Kursbereichen, Ständen und dem n ihrer Teile,
unter dem Satz, dass der Bereich keine Prognose ist. **Im Chart öffnen**
öffnet den Chart des Wertpapiers mit eingeschalteten Zyklen und dem Bereich
**Zyklus** mit einem Klick.

Der **Privatsphäre-Modus** verbirgt die Kurse, denn ein Kurs ist ein
Betrag: Der Chart bleibt in seiner Prozentansicht wie jeder
Wertpapier-Chart, die Beschriftung eines Tops oder Tiefs nennt seinen Monat
und keinen Schlusskurs, die eines Bandes seine Art, Daten, Übereinstimmung
und Stand, und die Kursbereiche im aufklappbaren Abschnitt und auf der
Karte der Übersicht sind Balken. Tage, Veränderungen, Faktoren, n und Stände
bleiben, und **Ausgerichtet** behält seine Indexachse.

Dieselben Zyklen erreichen einen Agenten über API und MCP
([API und MCP](integration/api-and-mcp.html#halving-zyklen-und-die-kettenquelle-fr-58-adr-0059-adr-0060)):
`GET /api/v1/securities/:security_id/cycles` und
`portfolixir.securities.cycles`, mit jeder Regel im Payload.

### Anleihen: Stammdaten und Kennzahlen (ADR-0052)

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

**Keine Rendite aus einem Preis je Stück.** Solange kein Kurs gespeichert
ist und der letzte eigene Handelspreis **höchstens 5** beträgt, lesen sich
beide Renditen *nicht berechenbar* mit dem Grund „Handelspreis … je Stück,
keine Prozentnotiz“: Eine zu 0,984 je Stück gekaufte Anleihe wurde mit dem
Nominal als Stückzahl gebucht, und 2,5 ÷ 0,984 läse sich als Rendite von
254 %. Die Grenze ist das Zwei-Skalen-Band unten gespiegelt, 100 ÷ 20. Ein
gespeicherter Kurs ist in jeder Höhe ein Prozentkurs und wird immer
verwendet.

**Auf zwei Skalen bepreist.** Hat ein Export das Nominal einer Anleihe als
Stückzahl gebucht, ist ab dem ersten Kurs jeder Geldbetrag der Anleihe —
Wert, Gewinn, Gewicht — hundertfach zu hoch, und die TTWROR kann es nicht
zeigen. Eine Anleihe, deren letzter gespeicherter Kurs das 20- bis 500-Fache
eines gebuchten Preises je Stück beträgt — eines Kaufs oder einer mit Preis
erfassten Einlieferung — (Kurse um 100, Buchungen um 1), wird deshalb in
einem **Problem**-Hinweis oben in ihrer Übersicht genannt, mit dem Kurs, der
Buchung und einem Link auf ihren Tab **Transaktionen**, wo
die Stückzahl gegen das Nominal der Abrechnung geprüft wird, und im
**Datenqualitäts**-Panel unter Vermögen → Bestände, wo die Summe gelesen
wird, die sie aufbläht. Umgerechnet wird nichts: Die Zahlen bleiben wie
gebucht, bis die Buchungen korrigiert sind.

Auch der **umgekehrte Fall** wird genannt (Issue #1068): gespeicherte Kurse
um 1 neben Buchungen um 100 — ein letzter Kurs von 1/500 bis 1/20 eines
gebuchten Preises je Stück und selbst höchstens 5. Die Kurse sind dann kein
Prozent vom Nennwert, und die Anleihe zählt hundertfach **zu niedrig** in
jeder Summe. Vermögen nennt sie in einem eigenen Problem-Hinweis, jeder Name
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

### Tab „Termine" (der Kalender des Wertpapiers, ADR-0048)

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

### Tab „Research“ (das Research-Log des Wertpapiers)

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
(ADR-0056 E2).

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
stillgelegte Position verlässt die Datenqualitäts-Zeilen der Vermögensseite
zu veraltetem Kurs, Handelspreis und fehlendem Kurs, weil ihr versiegter
Kurs erwartet ist. Der Hinweis *Kein Wechselkurs* behält es, weil ein
fehlender Wechselkurs die Bewertung weiter verhindert. Die Performance-Zahl
wertet seinen veralteten Kurs nicht mehr als Marktbeobachtung, eine spätere
Buchung stellt also die Basis neu fest, statt die Lücke als Rendite zu
melden — das kann frühere TTWROR-Werte ändern (#610). **Reaktivieren** im
selben Menü hebt es auf. Ihr Agent legt ein Wertpapier mit
`portfolixir.securities.update` und `is_retired` still.

### Tab „Prognosen“ (die festgehaltenen Aussagen zum Wertpapier, ADR-0055)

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
zusammen getroffen haben, zeigt **Vermögen → Prognosen**.

## Konten und Depots

Die Buchhaltungs-Entitäten sind Geldkonten und Depots:

- Geldkonto: verfolgt den Kontext der verfügbaren Liquidität
- Depot/Konto: speichert Wertpapierpositionen, verknüpft mit diesem Geldkonto

Die Seite **Konten & Depots** (Gruppe Pflege) zeigt beide in **einer
Tabelle, ein Eintrag je Zeile**: jedes Depot bildet eine Zeile, sein
verknüpftes Verrechnungskonto sitzt eingerückt direkt darunter — mit der
Kontowährung und dem **Liquiditätsrollen**-Selektor je Konto (freies Cash,
Kreditlinie, Reserve) — die Spaltenüberschrift beschriftet ihn einmal für die
ganze Tabelle, statt in jeder Zeile daneben zu stehen (Issue #806); ein Geldkonto ohne verknüpftes Depot
bekommt eine eigene Zeile. Ein von mehreren Depots geteiltes Konto trägt
seine Bedienelemente nur unter seinem ersten Depot — spätere Zeilen zeigen
*geteilt — oben verwaltet*. Wo die Tabelle nicht in ihre Spalte passt — auf
dem Telefon, auf dem Tablet oder in einem schmalen Fenster mit geöffneter
Seitenleiste —, stapeln sich jedes Depot und sein Verrechnungskonto zu einer
Karte, sodass keine Spalte abgeschnitten wird (#1145); der Saldo und *Saldo
setzen* bleiben je auf einer Zeile.

Kontonamen sind innerhalb eines Portfolios eindeutig, nicht über Portfolios
hinweg: Nachdem eine Datei in zwei Portfolios importiert wurde, können beide
ein „Coupon-Cash“ und ein „Coupon-Depot“ führen. Wo ein anderes Portfolio ein
Konto derselben Art und desselben Namens hat, zeigt das Konto nach seinem
Namen den Namen seines Portfolios, kleiner und gedämpft — auf dieser Seite,
in den Konto-Chips der Transaktionshistorie, in den Depot- und Kontolisten
der Buchungsleiste („Coupon-Depot · Anleihen (Coupon-Cash)“) und in der
Cash-Tabelle von Vermögen. Ein Konto, dessen Namen kein anderes Portfolio
verwendet, bleibt ohne Zusatz (#1333).

**Bucket-Chips (#559).** Jede Zeile zeigt ihre Bucket-Zugehörigkeiten als
Chips — den exklusiven **Scope**-Bucket als gefüllten Chip, freie **Tags**
als Umriss-Chips, eingefärbt mit der Bucket-Farbe, wenn eine gesetzt ist.
Seit Issue #806 nennt jede Gruppe ihren **Geltungsbereich** als Unterzeile
unter den Chips — *Gilt für Depot und Verrechnungskonto*, *Gilt für das
Depot*, *Gilt für das Verrechnungskonto* —, sodass eine Zelle gelesen werden
kann, ohne sie anzufassen; eine leere Menge liest sich als *Kein Bucket*
statt als leere Zelle. Der Spaltenkopf **Buckets** trägt ein ⓘ, das sagt,
was ein Bucket ist — ein Tag für Depots und Verrechnungskonten, den eine
Ansicht auswählt, um jede Kennzahl auf seine Konten einzugrenzen —; überall,
wo die Tabelle als Karten erscheint (siehe oben) und der Kopf verborgen ist,
beginnt jede Chip-Gruppe mit dem Wort **Buckets** und demselben ⓘ daneben
(Issues #1090, #1162). **Getrennt taggen** ist aus der Zelle in das
**Kebab-Menü** der Zeile gewandert.
Tragen Depot und Verrechnungskonto dieselben Buckets, zeigt das Paar **eine
zusammengeführte Chip-Gruppe mit der Marke „Beide"** über beide Zeilen; der
Link **Getrennt taggen** daneben teilt die Gruppe, sodass jede Seite eigene
Tags bekommt (unterschiedliche Mengen erscheinen immer getrennt). Je Gruppe
sind höchstens vier Chips sichtbar — weitere klappen in ein Bedienelement
**+2 anzeigen**; ein Druck darauf klappt die Zelle an Ort und Stelle auf und
zeigt alle Buckets, **weniger** klappt sie wieder zu. Auch der Picker führt die
vollständige Menge. Lange Namen (etwa ein langer
Bucket-Tag, beim Import vergeben) werden gekürzt; der volle Name erscheint beim
Überfahren des Chips. Die Chips sind die Gruppierungs-UI: das **+** öffnet
ein kleines Picker-Popover mit den übrigen Buckets plus einem Inline-Feld
**Neuer Bucket**, das einen Bucket in einem Schritt anlegt und zuweist, und das
**×** auf einem Chip entfernt die Zugehörigkeit. Auf einem Touchscreen
sind **×** und **+** 44-Pixel-Ziele (#1085). Änderungen an einer
zusammengeführten Gruppe gelten für Depot und Verrechnungskonto gemeinsam.
Jede Änderung läuft durch den audit-journalisierten Bucket-Kontext; der
Versuch, einen zweiten Scope-Bucket zuzuweisen, wird mit einer Inline-Meldung
abgelehnt, denn die Scope-Dimension bleibt exklusiv (ADR-0024).

**Ein Anlage-Dialog (#491).** Der Knopf **Depot & Konto anlegen** öffnet
einen Dialog, der ein Depot zusammen mit seinem verknüpften
Verrechnungskonto in einem Fluss anlegt — oder ein Geldkonto allein, oder
ein Depot verknüpft mit einem bestehenden Konto. Optional vergibt der Dialog
**anfängliche Buckets**: bestehende Buckets ankreuzen und/oder einen neuen
Tag eintippen, und jeder vom Dialog angelegte Datensatz startet mit dieser
Zugehörigkeit.

**Nirgendwo ist eine Portfolio-Entscheidung nötig** (ADR-0024): Gruppierung
passiert ausschließlich über Buckets und Ansichten. Wird ein Depot oder
Geldkonto angelegt — im Dialog oder über API/MCP — löst sich die interne
Bindung deterministisch auf ein Standard-Portfolio auf (den ältesten
Datensatz, sonst ein frisch angelegtes „Default“), ohne nachzufragen.

**Währung und Bindung frieren ein, sobald verwiesen** (ADR-0050 §11). Die
Währung eines Geldkontos und seine interne Portfolio-Bindung frieren ein,
sobald eine Transaktion über eines ihrer beiden Konten auf das Konto
verweist oder ein Depot es verknüpft; die Bindung eines Depots friert ein,
sobald eine Transaktion darauf verweist. Eine Änderung wird mit einem
Feldfehler abgelehnt, der die Verweise zählt, und schreibt nichts —
gebuchte Historie wird nie umdenominiert oder verschoben. Name, Notizen und
Liquiditätsrolle bleiben änderbar. Die API verschiebt ein Konto oder Depot
ohnehin nie in ein anderes Portfolio.

**Namen und frühere Namen** (ADR-0050 §4). Zwei Verrechnungskonten teilen nie
einen Namen, und zwei Depots auch nicht: Ein Name, den ein anderes Konto der
Art als Namen oder als einen seiner früheren Namen trägt, wird beim Anlegen
und Umbenennen abgelehnt, weil ein Portfolio-Performance-Import, der ihn nennt,
schon auf jenes Konto bucht. Ein umbenanntes Konto behält seinen bisherigen
Namen als **früheren Namen**, sodass ein Export, der noch das alte Konto
nennt, auf das umbenannte bucht; die Rückbenennung auf einen früheren Namen
nimmt ihn zurück. Solange ein anderes Konto der Art den alten Namen noch als
Namen trägt, wird der alte Name nicht behalten, und ein Import, der ihn nennt,
bucht auf jenes andere Konto. Konten, die sich schon vor dieser Regel einen
Namen teilten, bleiben, wie sie sind; eines davon umzubenennen beendet die
Mehrdeutigkeit. Die früheren Namen stehen in den API- und MCP-Nutzlasten
(`former_names`) und lassen sich dort entfernen; ein Import, der einen
entfernten Namen noch nennt, legt dann ein neues Konto an. Auf dieser Seite
liegen beide im Zeilenmenü, siehe *Umbenennen, zusammenführen und löschen*
unten.

Durchgearbeitete Beispiele — Haushalts-Aufteilung, Strategie-Ansichten mit
eigenen SOLL-Plänen, Übersetzen von Portfolio-Performance-Gewohnheiten und
das Ausschließen einer Position aus der Steuerung — stehen im Leitfaden
[Buckets & Ansichten](guides/buckets-and-views.html).

### Umbenennen, zusammenführen und löschen (ADR-0050 §4, §7, §8, §10)

Jede Zeile — ein Depot, das Verrechnungskonto darunter, ein Geldkonto für
sich — hat ihr eigenes **⋮**-Menü, benannt nach ihrer Zeile (*Aktionen für
Tagesgeld*): **Umbenennen**, **Getrennt taggen** (an einem Depot, das
gemeinsam mit seinem Verrechnungskonto getaggt ist), **Zusammenführen in…**
und **Löschen**, in dieser Reihenfolge. Auf einem schmalen Bildschirm öffnet
sich das Menü als Blatt von unten und nennt oben seine Zeile.

**Umbenennen** ändert nur den Namen; Währung und Portfolio-Bindung frieren
wie oben beschrieben ein, Rolle und Buckets bleiben in der Zeile. Vor dem
Speichern sagt der Dialog, was mit dem aktuellen Namen geschieht: Er bleibt
ein **früherer Name** des Kontos, sodass ein Import, der ihn noch nennt,
weiter hierher bucht — oder, solange ein anderes Konto der Art noch so heißt,
wird er nicht behalten, und ein solcher Import bucht auf jenes andere Konto.
Ein Name, auf den ein anderes Konto hört, als Namen oder als früheren Namen,
wird am Feld abgelehnt, zusammen mit dem Konto, das ihn trägt, und nichts
wird geschrieben. Dass sich die Zeile ändert, ist die Bestätigung.

Derselbe Dialog listet die **früheren Namen** des Kontos; ein Name, der mit
einer Zusammenführung kam, sagt, an welchem Tag. **Entfernen** nimmt einen
nach einer Rückfrage weg, die sagt, was das kostet: *Ein Import, der noch
„Tagesgeld 2019“ nennt, legt dann ein neues Konto an.* Unter dem Namen des
Kontos zeigt die Zeile den neuesten früheren Namen (*früher: …*) und, an
einem Konto, in das andere zusammengeführt wurden, die neueste
Zusammenführung (*zusammengeführt aus Tagesgeld (alt) · Datum*), jeweils mit
*+N*, wenn es mehr gibt. Das Datum der Zusammenführung führt als Link zu
ihrem Eintrag unter **Zusammenführungen** am Ende der Seite.

**Zusammenführen in…** vereint zwei Konten, die eigentlich eines sind —
typischerweise ein Konto, das ein Import unter anderem Namen ein zweites Mal
angelegt hat. Das Konto, das Sie zusammenführen (die Quelle), verschwindet;
das Konto, das Sie wählen (das Ziel), behält alles. Es sind zwei Schritte in
einem Dialog:

1. **Ziel.** Die Quelle steht mit Währung, Liquiditätsrolle, Buckets,
   Buchungen und Saldo da, und jedes andere Konto der Art ist aufgeführt.
   Wählbar ist nur ein Konto mit derselben Währung, derselben
   Liquiditätsrolle und denselben Buckets — bei einem Depot mit denselben
   Standard-Buckets. Die übrigen stehen unter *Nicht wählbar*, jedes mit
   seinem Grund, sodass klar ist, was zuerst anzugleichen ist. Zwei Konten
   gleichen Namens sind unterscheidbar wie beim Import: ein
   Verrechnungskonto an seinen verknüpften Depots („· bei Depot 1“), ein
   Depot an seinem Verrechnungskonto („· mit Giro“).
2. **Vorschau.** Noch ist nichts geschrieben. Für Geldkonten zeigt die
   Vorschau beide Salden und ihre Summe, die Buchungen, die umziehen, die
   Umbuchungen zwischen den beiden, die entfallen (sie heben sich auf,
   sobald die beiden eines sind), die verknüpften Depots, die umziehen, und
   die gesetzten Salden, die angepasst werden — jeder mit seinem Datum und
   seinem Wert danach — oder entfallen. Für Depots zeigt sie je betroffener
   Position Stückzahl, Durchschnittskosten und *Realisiert (gleit. Ø)* — das
   Ergebnis des Depots nach gleitendem Durchschnitt — vorher und nachher
   sowie einen Split, dessen Rundung sich unterscheidet, sobald beide
   Historien vereint sind. Diese Zahlen falten jede Buchung des Wertpapiers
   in jedem Depot des Portfolios, wie die Bestände des Vermögens (seit
   Sprint 35, Issue #1511): Anteile, die aus einem dritten Depot umgebucht
   wurden, tragen den Einstand, den sie dort hatten, wo sie früher mit einem
   Einstand von 0 standen, und eine Buchung mit Datum nach heute steht erst
   ab ihrem Datum in der Zahl. Jedes andere Depot, dessen Position die
   Zusammenführung ändert, steht ebenfalls da, *Wertpapier in Depot* mit
   Stückzahl und Durchschnittskosten vorher und nachher: Anteile, die ein
   drittes Depot per Umbuchung aus einem der beiden erhielt, tragen dessen
   Durchschnittskosten, die die Zusammenführung neu rechnet, und das
   Entfernen einer doppelten Umbuchung ändert den Bestand des dritten
   Depots. Ändert sich eine Buchung eines solchen
   Wertpapiers in irgendeinem Depot, während die Vorschau offen ist, hält
   das die Zusammenführung an, wie eine Änderung an den beiden Konten
   (unten). Die realisierten Gewinne nach FIFO (Cashflow →
   Trades, der Trades-Tab eines Wertpapiers) ändern sich nicht, außer gleiche
   Buchungen werden als Duplikate entfernt, was sie aus der Reihe nimmt: Ihre
   Reihe gehört dem Wertpapier, nicht dem Depot. **Buchungen, die in beiden Konten
   gleich sind** — gleicher Tag, gleiche Art, gleiche Beträge, typischerweise
   ein Import, der zweimal ankam — stehen mit zwei Wahlmöglichkeiten da,
   *als Duplikate entfernen* oder *beide behalten*, jede mit dem Saldo, zu
   dem sie führt (bei Geldkonten); *als Duplikate entfernen* nennt außerdem,
   was es außerhalb der beiden ändert, etwa den Saldo eines anderen Kontos
   oder die Stückzahl einer Position. Die Änderung einer Position ist die,
   die die Bestände zeigen werden (seit Sprint 35, Issue #1512), durch die
   Splits des Portfolios: Das Entfernen eines Kaufs von 3 Stück, gebucht vor
   einem Split 2:1, ändert die Position um -6 Stück, nicht um -3, und ein
   Kauf mit Datum nach heute ändert heute nichts und steht darum nicht da.
   Keine
   ist vorausgewählt, und der Knopf
   **In … zusammenführen** bleibt deaktiviert, mit dem Grund daneben, bis
   Sie wählen. Bei jeder Zusammenführung — Depots, Geldkonten und
   Wertpapiere — folgt auf die Wahl der
   Abschnitt **Externe Zu- und Abflüsse — bei „als Duplikate entfernen“**:
   je Zeile ein externer Fluss der zeitgewichteten Rendite, der beim
   Entfernen der Duplikate entfällt oder wandert, mit Datum, Wirkung,
   Buchung, wo er steht, Stück und Betrag samt dem, wozu er bewertet ist.
   Eine entfernte Ein- oder Auslieferung *entfällt* (zum gebuchten Preis,
   ohne Preis zum Tageskurs); eine Umbuchung, ein Kauf oder Verkauf mit
   genau einem Bein in einer Ansicht *entfällt an der Ansichtsgrenze* dieser
   Ansicht (zum gebuchten Wert, eine Umbuchung zum Tageskurs); den
   Geldbetrag, den ein späterer gesetzter Saldo aufnimmt, nennt die Zeile
   *vom gesetzten Saldo aufgenommen*. Das ⓘ neben der Überschrift erklärt
   jede Wirkung und warum die Vorschau die Flüsse nennt und keine neu
   gerechnete Rendite; auf dem Telefon ist jeder Fluss eine zweizeilige
   Zeile. Ändert sich nichts, sagt das eine Zeile: *Externe Zu- und
   Abflüsse: Keiner entfällt oder wandert; die Rendite liest dieselben
   Flüsse.* Die API liefert dieselbe Liste als `flow_changes` mit ihrem
   `flow_basis`. Bei Geldkonten *entfällt* eine entfernte Einlage oder
   Entnahme, genannt mit ihrem Geldkonto, und nach derselben Regel wie bei
   den anderen Zusammenführungen (seit Sprint 35, Issue #1522) ein
   entfernter Kauf, Verkauf oder eine entfernte Umbuchung mit genau einem
   Bein in einer Ansicht *an der Ansichtsgrenze* dieser Ansicht.

Die Bestätigung wendet genau den Plan an, den die Vorschau zeigte: Die
Buchungen, die verknüpften Depots und die angepassten gesetzten Salden ziehen
zum Ziel, die Namen der Quelle werden frühere Namen des Ziels — sodass der
nächste Import unter dem alten Namen auf das Ziel bucht —, und die Quelle
wird gelöscht. Das Ergebnis steht über der Tabelle (*Tagesgeld (alt) in
Tagesgeld zusammengeführt: 151 Buchungen verschoben, 2 entfernt.*). Hat sich
eines der Konten geändert, während die Vorschau offen war, wird nichts
zusammengeführt: Der Dialog zeigt die neue Vorschau, sagt, was sich geändert
hat, und fragt die Wahl erneut ab. Eine Zusammenführung, die nicht jede
Position in ihren Ansichten halten kann — zwei Depots, die ein Wertpapier in
verschiedenen Buckets halten, etwa —, wird schon in der Vorschau mit Grund
und Abhilfe abgelehnt; **Erneut prüfen** liest sie nach dem Angleichen neu.
Ebenso eine Geldkonto-Zusammenführung, die einen gesetzten Saldo mit mehr
Nachkommastellen speichern müsste, als ein Betrag hält — ein Kauf oder
Verkauf ohne Betrag, dessen Geld Stückzahl × Kurs ist, kann das auslösen —,
und eine, deren gesetzter Saldo noch einen Import-Hash aus der Zeit vor der
Import-Hash-Prüfung trägt: Der Dialog nennt jeden gesetzten Saldo und jede
Buchung mit Konto, Datum und Nummer und sagt, was zu ändern ist.
Ein Rückgängigmachen gibt es nicht; das Protokoll der Zusammenführung und das
Audit-Journal zeigen, was sie getan hat, und **Zusammenführungen** weiter
unten listet jede Zusammenführung.

**Löschen** entfernt ein Konto nur, wenn nichts darauf verweist — keine
Buchung und bei einem Geldkonto kein verknüpftes Depot — und fragt einmal
nach, mit dem Namen des Kontos. Ein Konto mit Buchungen wird nicht gelöscht:
*Kann nicht gelöscht werden* sagt, was es noch hat, und bietet stattdessen
**Zusammenführen in…** an — so verschwindet ein Konto mit Historie. Ein
Löschen, das auf eine gleichzeitige Änderung trifft, löscht nichts und sagt
es; dann erneut versuchen.

### Zusammenführungen (ADR-0050 §12)

Nach der Tabelle der Depots und Verrechnungskonten listet
**Zusammenführungen** jede Zusammenführung, die diese Instanz festgehalten
hat — von Verrechnungskonten, von Depots und von Wertpapieren —, die neueste
zuerst. Die Liste ist zunächst zugeklappt unter einer Zeile, die sie zählt
(*5 Einträge · zuletzt 30.09.2026*); bei mehr als hundert Zusammenführungen
heißt es *die neuesten 100*. Jede Zeile nennt:

- **Datum** und **Art** (Verrechnungskonto, Depot oder Wertpapier);
- **Quelle → Ziel**: die Quelle grau, weil es sie nicht mehr gibt — ihr Name
  lebt als früherer Name des Ziels weiter —, das Ziel als Link zu seiner
  Zeile auf dieser Seite oder zur Seite des Wertpapiers. Ein Ziel, das eine
  spätere Zusammenführung aufgenommen hat, liest *jetzt in …* mit einem Link
  dorthin, wo die Buchungen heute stehen; ein inzwischen gelöschtes Ziel liest
  *ein inzwischen gelöschtes Depot (Verrechnungskonto, Wertpapier)*;
- das **Ergebnis** in den Worten der Bestätigung (*142 Buchungen verschoben,
  6 entfernt*; bei einem Wertpapier auch die entfernten Duplikate, die mit
  denen des Ziels zusammengelegten Splits, die ergänzten Kurse und die
  entfallenen Einstellungen). Aufgeklappt zeigt es
  eine Zeile je Tabelle, die die Zusammenführung geändert hat — verschobene
  und entfernte Buchungen, jede Entfernung mit ihrem Grund (*Duplikat
  entfernt*, *interne Umbuchung entfallen*, *gesetzter Saldo desselben Tages
  entfallen*, *Split zusammengelegt*), gesetzte Salden, frühere Namen, Kurse,
  Klassifizierungen, Buckets der Position und Ähnliches —, dann Ihre Wahl für
  gleiche Buchungen und bei einem Wertpapier die ISIN, wo die Quelle eine
  trug (#1067), und die bestandene
  Prüfung (*Saldo an 211 Tagen bestätigt*; *nichts zu prüfen* für eine
  Zusammenführung, deren Quelle nichts bewegt hat, gleich welcher Art);
- **Von**: *Operator* für eine Zusammenführung auf diesen Seiten, *Agent* für
  eine, die ein API- oder MCP-Token ausgeführt hat.

[![Die aufgeklappte Liste der Zusammenführungen: sechs Zusammenführungen von Depots, Verrechnungskonten und einem Wertpapier, ein inzwischen gelöschtes Ziel und ein Ziel, das jetzt in einem späteren Überlebenden steht, und das aufgeklappte Ergebnis einer Wertpapier-Zusammenführung mit Buchungen, ISIN, Wahl und Prüfung](../screenshots/merges.png)](../screenshots/merges.png)

*Zusammenführungen auf dem synthetischen Demo-Datensatz.*

Das Datum in der Zeile *zusammengeführt aus … · Datum* eines Überlebenden und
in der Grundlagenzeile *zusammengeführt am … aus …* eines Wertpapiers öffnet
die Liste beim Ergebnis dieser Zusammenführung; eine, die älter ist als die
neuesten 100, wird als außerhalb der Liste genannt. Die Liste ist nur zum
Lesen:
Ein Rückgängigmachen gibt es nicht, und nichts in ihr schreibt. Solange es
keine Zusammenführung gibt, sagt sie, wo eine beginnt — **Zusammenführen in…**
im Zeilenmenü jedes Kontos, Depots und Wertpapiers. Auf dem Telefon ist jede
Zusammenführung zwei Zeilen, *Quelle → Ziel* über *Datum · Art · Von*, das
Ergebnis darunter.

Ihr Agent liest dieselben Protokolle mit `GET /api/v1/merges` (MCP
`portfolixir.merges.list`), auch die entfernten Buchungen je Grund.

### Portfoliodatensätze (Kompatibilität)

Portfolios bleiben als **interne Kompatibilitätsdatensätze** im Schema, in der
JSON-API und im Importpfad erhalten. Die Seite **Konten & Depots** in der
Gruppe Pflege trägt ein eingeklapptes, schreibgeschütztes Panel
**Portfoliodatensätze (Kompatibilität)**, das jeden Datensatz auflistet —
Name, Basiswährung, Anlagedatum, Quelle (UI, API, Import oder Seed, abgeleitet
aus dem Audit-Journal) sowie die Zahl der gebundenen Depots und Geldkonten —
damit über API/MCP angelegte Datensätze nie unsichtbar werden. Es gibt keine
Anlage- oder Bearbeitungs-UI; die API-Schreibendpunkte sind veraltet (siehe
[API und MCP](integration/api-and-mcp.html)), und eine Folge-Story
verschmilzt die Datensätze nach zwei Releases ohne externe Portfolio-Writes
in Buckets und Ansichten.

## Transaktionen und Bestände

### Manuelle Transaktionen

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
#1074). Das ist die menschliche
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
Kontobuchung, die in einer anderen Währung als der ihres Kontos gespeichert
ist (über die API mit ihrem Kurs gebucht, den das Formular nicht trägt),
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

[![Die Rückfrage zum Löschen eines Kaufs über der Transaktionshistorie: Datum, Art, Wertpapier, Depot und Betrag der Buchung, der Satz, dass das Depot 10 Stück weniger hält und das Verrechnungskonto 240,00 EUR mehr hat, der Satz zum Journal, Abbrechen und Transaktion löschen](../screenshots/booking-delete.png)](../screenshots/booking-delete.png)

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
Strich, wenn sie nicht ableitbar ist. Eine eingegebene Menge über den
offenen Lots wird mit dem ungedeckten Fehlbetrag markiert.

### Die Historie lesen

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
Betrag speichert und entweder keinen Abrechnungsbetrag trägt oder in einer
Währung gebucht ist — der des Trades, seines Verrechnungskontos und seines
Wertpapiers —, und dessen Betrag nicht zu Menge × Preis mit seinen Gebühren
und Steuern passt. Seit Sprint 35 (Issue #1493) nimmt ein Abrechnungsbetrag
einen solchen Trade in einer Währung weder von der Liste noch an der Regel
vorbei, wenn er korrigiert wird: Er nimmt nur einen Trade über Währungen
hinweg aus, den *Geldbetrag und Abrechnung stimmen überein* (unten) prüft.
Wird ein Trade über Währungen hinweg so bearbeitet, dass er in einer
Währung gebucht ist — ein anderes Wertpapier oder Verrechnungskonto —,
zeigt das Formular das Betragsfeld mit seinem gespeicherten Betrag; das
Speichern prüft ihn gegen die Zahlen und lässt die Abrechnungszahlen des
Trades fallen. Der Betrag jeder Zeile bekommt eine zweite Zeile mit der Zahl,
die die Prüfung vergleicht: *aus den Zahlen: 816,00* (Menge × Preis mit
Gebühren und Steuern, neben gespeicherten 806,00) oder *Abrechnungsbetrag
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

### Bestandsberechnung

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
Eine ohne Preis erfasste Lieferung bewegt die Menge zum Einstand null, da für
sie kein eigener Anschaffungswert bekannt ist.

**Eine Buchung zählt ab ihrem Datum** (#1509; ADR-0004, Ergänzung vom
2026-12-03). Eine Buchung mit Datum nach heute — eine valutierte Einlage,
ein Kauf, der nächste Woche abgerechnet wird, oder ein vertipptes Jahr —
wird wie bisher gespeichert und importiert, aber kein Saldo, kein Bestand,
kein Einstand und keine Summe zeigt sie vor ihrem Tag, genau wie die
Performance-Grafik sie erst an ihrem Tag anwendet. So nennen der Gesamtwert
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
wartet auf den Betrag der Abrechnung. Der Preis wird in der Wertpapierwährung
eingegeben, Gebühren und Steuern in der Kontowährung. Gespeichert ist die
Buchung in der Wertpapierwährung, und ihr Geldbetrag wird aus Abrechnung,
Gebühren und Steuern berechnet — das Formular erzeugt also nie eine Buchung, die
die folgende Regel ablehnt. Ein Handel ohne Wert (eine Gratiszuteilung zum Preis
0) wird ohne Geldbetrag gebucht. Wird eine solche Buchung auf ein Wertpapier in
der Kontowährung geändert, entfallen ihre Abrechnungsangaben, und der Geldbetrag
folgt der neuen Stückzahl, dem Preis und den Gebühren. Vor Sprint 15 buchte das Formular einen solchen
Handel in der Kontowährung und las den Preis des Wertpapiers, als wäre er in
Euro.

**Eine Buchung ohne Abrechnungsangaben korrigieren** (Issue #1335). Ein
Import, der vor der Ableitung der Abrechnungsangaben durch das Nachladen der
Wechselkurse lief, kann einen Kauf oder Verkauf eines USD-Wertpapiers von einem
EUR-Konto in EUR und ohne Abrechnungsangaben gespeichert haben. Die
Buchungsleiste öffnet eine solche Zeile in der Währung, in der sie gespeichert
ist: „Preis (EUR)“, kein Abrechnungsblock, „Währung: EUR“ und ein Hinweis, dass
die Buchung noch keinen Gegenwert in der Wertpapierwährung hat. Speichern
korrigiert Stückzahl, Preis, Gebühren, Steuern, Datum und Notiz in EUR und bucht
die Zeile nie als USD um. Kann das Nachladen den Gegenwert ableiten, nennt der
Hinweis den Weg: **Historische Wechselkurse nachladen** unter Cashflow →
*Trades*. Sind die Abrechnungsangaben gespeichert, öffnet die Zeile wie jeder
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

## Klassifizierungen, Ziele und Allokation

Die **Klassifizierungs-Übersicht** (`/classifications`, Issue #808) ist eine
Zeile je Baum, und jede Zeile sagt, was dieser Baum enthält: wie viele
Kategorien und Ebenen er nutzt, wie viele Wertpapiere in ihm zugeordnet sind —
mit der Zahl der nicht zugeordneten daneben — und den Zielplan, den er trägt:
dessen Name steht unter dem Namen des Baums, dessen Status als kurzes Wort in
der rechten Spalte. Die Zeile selbst öffnet den Baum; das Kebab-Menü am Ende
trägt Öffnen und, bei eigenen Bäumen, Löschen; **+** in der Überschrift legt
einen neuen an. Gibt es gar keine Bäume, sagt die Übersicht das, statt eine
leere Liste zu zeigen.

**Das Löschen einer Klassifizierung, einer Kategorie oder einer Ansicht sagt,
was mitgeht** (Issue #894). **Klassifizierung löschen** im Kopf des Baums (oder
**Löschen** im Zeilenmenü der Übersicht), das **×** in der Zeile einer
Kategorie und **Löschen** im Zeilenmenü einer Ansicht auf der Seite Ansichten
öffnen je einen Dialog, den des Buchungs-Löschens, statt der Rückfrage des
Browsers. Der Dialog nennt, was gewählt wurde — einen Baum mit Kategorien und
Ebenen, eine Kategorie mit ihrer Klassifizierung und ihren Positionen, eine
Ansicht mit ihrer Regel, Positionen und Konten — und listet, was das Löschen
entfernt, gelesen aus dem Probelauf des Löschens selbst, eine Zeile je Art mit
ihrer Zahl: *Das Löschen entfernt: 6 Kategorien, 9 Wertpapierzuordnungen, 2
Soll-Pläne, 18 Zielgewichte* (eine Kategorie zählt die darunter: *„Stability“
und 1 Kategorie darunter*; eine Ansicht ihre Pläne, Ziele und Snapshots). Eine
Art ohne Zeilen bekommt keine Zeile, und ein Löschen, das sonst nichts
mitnimmt, sagt *Sonst wird nichts mit gelöscht.* Darunter steht, was bleibt
(die Wertpapiere, ihre Buchungen und Kurse), und dass das Audit-Journal jede
Löschung mit allen Werten festhält und sich nichts davon wiederherstellen
lässt. **Abbrechen** (oder Escape) schließt ihn; der rote Knopf löscht. Er
löscht nur, was der Dialog gelistet hat: Hat sich etwas geändert, während der
Dialog offen war — ein inzwischen zugeordnetes Wertpapier, ein neuer Plan oder
Snapshot —, wird nichts gelöscht, ein Hinweis sagt es, und der Dialog zeigt
die neue Liste zur erneuten Bestätigung. Liest eine eigene Regel, was gewählt
wurde, sagt der Dialog das, bevor etwas geklickt ist: Er heißt **Kann nicht
gelöscht werden**, nennt jede Regel mit Stand und Ansicht und bietet nur
**Schließen**. Der Agent stellt dieselbe Frage mit `dry_run=true` am Löschen
(siehe [API und MCP](integration/api-and-mcp.html)).

Wertpapiere können in **Klassifizierungsbäume** geordnet werden. Eigene Bäume
sind frei gestaltbare Ordner mit Farben; integrierte Bäume für **Anlageklasse**
und **Währung** werden aus jedem Wertpapier abgeleitet und sind immer vorhanden.
Die Namen der integrierten Bäume werden über die Locale angezeigt (Issue #729 —
englisch *Asset class* / *Currency*), geschlüsselt auf den stabilen Key des
Baums; eigene Bäume behalten in jeder Sprache den Namen, den du ihnen gegeben
hast.
Der Anlageklassen-Baum ist eine editierbare Taxonomie: die Klasse eines
Wertpapiers wird aus einem inferierten Standard vorbelegt und durch Ziehen
zwischen Kategorien korrigiert. Ein Wertpapier wandert nur auf eine Klasse,
nie auf eine Gruppe von Klassen (Issue #1494): *Hebelprodukte* und
*Anlageprodukte* fassen Klassen zusammen und sind selbst keine, darum wird
eine Verschiebung auf eine von ihnen abgelehnt, nichts wird gespeichert,
und die Seite sagt den Grund in ihrer Ergebniszeile, die den Fokus erhält:
*Nicht verschoben: „Hebelprodukte“ fasst Anlageklassen zusammen und ist
selbst keine. Eine ihrer Klassen wählen: Optionsschein, Knock-out-Produkt,
Faktor-Zertifikat.* Ein Wertpapier, das eine Verschiebung vor dieser
Ablehnung mit dem Schlüssel einer Gruppe gespeichert hat, nennt die
Datenqualitäts-Menge *Anlageklasse außerhalb der Liste* (siehe *Verlinkbare
Filter*), ohne es umzuschreiben.

Ein Baum hat höchstens 32 Ebenen. **Hinzufügen** unter einer Kategorie auf
Ebene 32 wird oben auf der Seite abgelehnt, mit der gewählten Oberkategorie,
der Ebene, die die neue Kategorie bekommen hätte, und der Grenze; das Formular
behält, was du eingegeben hast (Issue #940). Die API lehnt dasselbe für eine
Kategorie ab, die sie unter Ebene 32 anlegen oder verschieben würde.

Um eine Kategorie zu **verschieben**, öffne ihr Bearbeitungsformular (✎) und
wähle eine andere Kategorie unter **Übergeordnet** oder „— Oberste Ebene —";
die Kategorie nimmt ihre Unterkategorien und Zuordnungen mit (Issue #1211). Die
Liste lässt die Kategorie selbst und alles darunter aus. Die Seite sagt, wo die
Kategorie jetzt liegt, und öffnet den Zweig der neuen Oberkategorie; eine
Verschiebung, deren Teilbaum unter Ebene 32 reichen würde, wird abgelehnt wie
**Hinzufügen**.

Jedes Portfolio kann ein **Zielgewicht** je Kategorie speichern (ein Anteil am
Portfolio, zum Beispiel 25 %). Die **Allokations**-Aufschlüsselung vergleicht dann
je Kategorie das tatsächliche Gewicht (seinen Anteil an den bewerteten Positionen)
mit dem gespeicherten Ziel und meldet die **Drift** — Ist minus Soll (positiv =
übergewichtet, negativ = untergewichtet; ADR-0023), sowohl als Gewicht als auch
als Betrag in Basiswährung, d. h. wie viel zu verkaufen (positiv) oder zu kaufen
(negativ) ist, um das Ziel zu erreichen. Gehaltene, aber im gewählten Baum nicht
zugeordnete
Wertpapiere werden in einem Topf für nicht Zugeordnetes summiert. Nur die Ziele
werden gespeichert; die Ist-Seite wird beim Lesen aus der Live-Bewertung
abgeleitet.

Ein Plan muss **nicht** 100 % ergeben. Ihn bewusst kürzer zu lassen — etwa weil
eine Satelliten-Kategorie absichtlich nicht voll genutzt wird — ist ein
legitimer Plan, und die Lücke wird als **nicht zugeteilter Rest** ausgewiesen:
ein benannter Teil des Plans mit der Bedeutung „dieser Anteil wird bewusst nicht
gesteuert“, kein Fehler. Die Abweichung wird dann gegen den tatsächlich
gesteuerten Anteil gemessen, damit der nicht zugeteilte Rest nicht als
Abweichung auf die Kategorien mit Ziel verteilt wird, mit der man nichts
anfangen kann. Eine Warnung bleibt den beiden Zuständen vorbehalten, die
wirklich falsch sind: einer Summe **über** 100 % und einem Konflikt zwischen
Positions- und Kategoriegewicht.

Jede Kategorie auf der Seite **Klassifikationen** weist außerdem aus, was sie
**gekostet** hat, was sie heute **wert** ist und was sie **erwirtschaftet** hat —
in Euro und in Prozent. Der Prozentwert ist geldgewichtet: die Summe der
Ergebnisse geteilt durch die Summe des investierten Kapitals, nie der Mittelwert
der Einzelprozente. Sonst würde eine winzige Position mit +300 % eine Kategorie
dominieren, die in Euro unverändert ist.

Die Basis steht einmal über dem Baum: Diese Zahlen umfassen **die heute in der
Kategorie eingeordneten Positionen**. Es ist eine Aussage über die aktuelle
Zusammensetzung, keine Periodenrendite — verschiebt man ein Wertpapier in eine
andere Kategorie, wandert sein gesamtes Ergebnis mit. Eine Position, deren
Ergebnis sich nicht ableiten lässt (kein brauchbarer Kurs oder kein Wechselkurs
zur Basiswährung), bleibt auf **beiden** Seiten der Summe außen vor und wird in
der Markierung „abgedeckt von gesamt" mitgezählt, statt als Null zu gelten, was
die Kategorie still kleinrechnen würde. Der **Einstand** ist, was die Anteile
ohne Gebühren und Steuern der Käufe gekostet haben, das Ergebnis also vor
ihnen; der Einstand eines abgeschlossenen Trades im Reiter Trades eines
Wertpapiers enthält sie (Issue #1212). Das ⓘ der Basiszeile sagt es.

Eine Position wird so bewertet, wie **Vermögen** sie bewertet: zum neueren
aus ihrem neuesten Kurs und ihrem letzten eigenen Buchungspreis (Issue #1368;
#1508). Eine Wertpapierzeile, die zum Handelspreis bewertet ist, sagt „zum
Handelspreis“ neben ihrem Wert, und die Basiszeile endet auf der Regel
(„Kurse: der neuere aus letztem Kurs und letztem eigenen Buchungspreis“). So ergeben Einstand, Wert und
Ergebnis einer Kategorie, was Vermögen für dieselben Positionen zeigt. Keinen
brauchbaren Kurs hat nur eine Position ohne Kurs und ohne eigenen Handel. Eine
solche Position bleibt aus dem **Wert** der Kategorie heraus und zählt nicht
als null: Der Wert ist die Summe der bewerteten Positionen, darunter steht, wie
viele er auslässt („ohne 1 Position“), so wie das Lesen des
Kategorie-Ergebnisses sie aus seinem `current_value` herauslässt (#1362). Nur
eine Kategorie ohne bewertete Position zeigt „—“.

Die Zahlen folgen dem Baum, während Sie ihn bearbeiten (Issue #1110): eine
Kategorie anlegen oder löschen, ein Wertpapier zuordnen, die Zuordnung aufheben
oder es verschieben, oder eine Kategorie unter eine andere verschieben,
berechnet sie neu. Die Wertpapiere einer gelöschten Kategorie zählen dann nicht
mehr in ihrer Elternkategorie, und der Hinweis auf ausgelassene Positionen
nennt kein Wertpapier mehr, das dort nicht mehr eingeordnet ist. Die Suche im
Baum und der Schalter **Nur aktuelle Positionen** grenzen die Zeilen ein und
berechnen nichts; ebenso wenig das Umbenennen oder Umfärben einer Kategorie.

Die Zahlen sind **in EUR**, und die Basiszeile sagt das zuerst („in EUR ·
Ergebnis: heutige Zusammensetzung, …"). Eine Position in einem Portfolio, dessen
Basiswährung nicht EUR ist, wurde nicht in EUR bezahlt und hat deshalb keinen
EUR-Einstand, den man addieren könnte: Sie bleibt aus **Einstand** und
**Ergebnis** heraus, und ihr Einstand wird nie umgerechnet — das wäre ein
Einstand, den niemand bezahlt hat. Ein Hinweis zwischen Basiszeile und Baum
nennt sie mit der Kategorie, in der sie eingeordnet ist, und dem Einstand in
der Währung, in der er bezahlt wurde: „1 Position ist in „Einstand“ und
„Ergebnis“ nicht enthalten, weil ihr Einstand nicht in EUR bezahlt wurde:
Harborline Freight Inc (Plattformen), Einstand 1.500,00 USD. Im „Wert“ ist sie
enthalten." Den letzten Satz gibt es nur, wenn die Spalte **Wert** die
Position bewerten kann. Ein Wertpapier, das in einem EUR-Portfolio und in einem
anderen liegt, bleibt ganz heraus, mit beiden Einständen („Einstand 1.000,00 EUR
+ 1.500,00 USD"). Derselbe Hinweis nennt jede andere Position, die die Zahlen
auslassen, mit ihrem Grund in Worten; ab zwei Positionen nennt er die Anzahl
und listet sie in einer Aufklappliste. Fehlt nichts, gibt es keinen Hinweis.
Über die API ist das Lesen über alle Portfolios, das der Bildschirm nutzt,
`GET /api/v1/category-results`, und das Lesen einer Ansicht (`GET
/api/v1/views/:view_id/category-results`) wendet dieselbe EUR-Regel an
(#1091). Jede Form listet jede ausgelassene Position je Kategorie mit ihrem
Grund, und einmal je Baum in `excluded_members`, mit der Kategorie, in der sie
eingeordnet ist, und, wenn nur ihre Währung sie draußen hält, dem Einstand in
der Währung, in der er bezahlt wurde — die Liste, die dieser Hinweis zeigt.

**Die Zahlen folgen der gewählten Ansicht** (#1091). Unter dem Namen des
Baums steht der Ansichten-Umschalter der Vermögensseite — **Alles**, ein Chip
je Ansicht und **Ansichten** —, und er ist der eine Bereich dieser Seite.
Wählt man eine Ansicht, liest jede Zahl einer Kategorie-Zeile sie:
**Positionen** und **Wert** zählen nur die Positionen, die die Ansicht hält,
und **Einstand** und **Ergebnis** sind das Ergebnis dieser Ansicht über alle
Portfolios, in EUR, nach derselben Regel — das Lesen, das `GET
/api/v1/views/:view_id/category-results` beantwortet, sodass Bildschirm und
Agent nie auseinanderlaufen. Die Basiszeile nennt zuerst die Ansicht
(„Ansicht Langfrist · in EUR · Ergebnis: …“; „Ansicht Alles“, wenn keine
gewählt ist), der Hinweis darüber nennt nur, was die Zahlen dieser Ansicht
auslassen, und der Plan-Editor darunter bearbeitet den Plan dieser Ansicht.
Ein Mitglied einer Kategorie, von dem die Ansicht nichts hält — in einem Konto
außerhalb der Ansicht oder gar nicht mehr gehalten —, wird mit dem Schalter
„Nur aktuelle Positionen“ ausgeblendet und neben dem Kategorienamen als
**+N nicht in der Ansicht** gezählt, wo Alles **+N ohne Bestand** zählt.
**Nicht zugeordnet** folgt der Ansicht genauso: Es zählt und bewertet die
nicht zugeordneten Positionen, die die Ansicht hält, und zählt den Rest
neben seinem Namen. Wie die Kategorien folgt es in jedem Bereich dem
Schalter „Nur aktuelle Positionen“: Unter Alles zählt und bewertet es die
nicht zugeordneten Positionen, die noch gehalten werden, und zählt die
übrigen neben seinem Namen als **+N ohne Bestand**; ist der Schalter aus,
listet es jedes nicht zugeordnete Wertpapier. Eine Ansicht, deren Buckets
kein Konto treffen, sagt das über dem
Baum, mit den Worten der Vermögensseite, statt jede Zeile bei „—“ zu lassen.
Ein Chip ist eine Navigation wie auf der Vermögensseite: Die hier gewählte
Ansicht ist auch dort die aktive, und umgekehrt. Ein Punkt auf einem Chip
markiert eine Ansicht, die einen Plan für diesen Baum trägt — den Plan, den
der Editor darunter zeigt, aktiv oder Entwurf; ein Cash-Ziel allein ist kein
Plan dieses Baums (die Chips der Vermögensseite behalten ihre eigene Regel,
siehe unten). Wird die Ansicht gelöscht, während die Seite offen ist (in
einem anderen Tab oder über die API), schreibt Speichern, Anlegen oder
Löschen eines Plans nichts: Die Seite fällt auf Alles zurück und sagt es, und
die Antwort oben auf der Seite nennt die Ansicht und sagt, dass nichts
gespeichert (angelegt, gelöscht) wurde.

> **Ziele je Position (ADR-0030, #481).** Zielgewichte lassen sich nun bis auf
> eine **einzelne Position** setzen (ein Wertpapier unter einer Kategorie), nicht
> mehr nur je Kategorie. Positionen sind die Quelle der Wahrheit: das *effektive*
> Ziel einer Kategorie rollt aus ihren Positionen auf (deren Summe); trägt eine
> Kategorie zusätzlich ein eigenes explizites Gewicht, wird die Abweichung
> sichtbar gemacht statt stillschweigend verworfen. Der erste Schritt liefert
> das Datenmodell und die **API/MCP**-Oberfläche: ein Positionsziel setzt man,
> indem man einem Zieleintrag eine `security_id` hinzufügt; die Positionszeilen
> und die Kategorie-Aufrollung liest man über den Positions-Ziel-Endpunkt bzw.
> das entsprechende Werkzeug (siehe Integrationsleitfaden). Wird ein Wertpapier
> später umklassifiziert oder die Zuordnung entfernt, zählt sein Positionsziel
> weiter unter der Kategorie, unter der es abgelegt wurde, und wird beim Lesen
> der Positionsziele als *stale* (veraltet) markiert — zum Verschieben des
> Gewichts legt man es neu ab. Seit Schritt 2a **zeigt die Allokationsansicht**
> die Positions-Soll/Drift an — auch für noch nicht gehaltene Positionen (IST 0,
> Marker *ohne Bestand*) — und die Kategorie-Zeilen steuern nach der effektiven
> Aufrollung. Seit Sprint 15 nimmt der Plan-Editor auf der Klassifizierungsseite
> auch Positionsziele entgegen (siehe „Positionsziele im Plan-Editor“ unten);
> eine gleichmäßige Auto-Verteilung ist nicht geplant.

### Einen SOLL-Plan auf der Klassifizierungsseite bearbeiten

Zielgewichte sind nicht global: ein **SOLL-Plan gehört zu einer Ansicht**
(siehe ADR-0020). Ein Plan wird auf der **Klassifizierungsseite** bearbeitet, im
Bereich **Soll-Plan** der Detailansicht eines eigenen Baums. Er bearbeitet den
Plan der Ansicht, die die Seite liest — der im Ansichten-Umschalter unter dem
Baumnamen gewählten —, und sein Kopf sagt, welche („für Ansicht Langfrist“
neben **Soll-Plan**; „für Ansicht Alles“, wenn keine gewählt ist: der
portfolioweite Plan, der sich wie ein einziges globales Zielset verhält). Seit
#1091 hat der Bereich keinen eigenen Selektor mehr: Ein anderer Chip lädt die
gespeicherten Gewichte und das Cash-Ziel dieses `(Ansicht,
Klassifizierung)`-Plans — Alles und jede benannte Ansicht tragen
**unabhängige** Pläne, sodass derselbe Baum je Ansicht einen anderen
100 %-Plan oder gar keinen halten kann.

Die Zustände sind:

- **Noch kein Plan.** Der Bereich zeigt einen Leerzustand mit **Plan anlegen**
  und, wenn eine andere Ansicht bereits einen Plan für diesen Baum hat, einen
  Selektor **Aus anderer Ansicht übernehmen…**, der den Editor aus diesem
  Quellplan vorbefüllt; der Plan ohne Ansicht heißt dort **Alles**. Bis zum
  Speichern wird nichts geschrieben.
- **Ein Plan existiert.** Jede Kategorie erhält ein **Soll %**-Feld, und darunter
  steht ein **Cash**-Zielfeld; **Plan speichern** schreibt den gesamten
  `(Ansicht, Klassifizierung)`-Plan auf einmal. Eine Live-**Σ**-Fußzeile summiert
  die Kategoriegewichte plus das Cash-Ziel und aktualisiert sich beim Tippen:
  bei genau 100 % ein ✓, über 100 % ein ✗ mit dem gelben Abweichungshinweis.
  Ein Plan unter 100 % ist eine Wahl, kein Fehler (ADR-0040): Die Σ trägt kein
  Zeichen, und eine gedämpfte letzte Zeile **Nicht verteilt** zeigt, was der
  Plan nicht verteilt.
  Eine Elternkategorie, deren Kinder Gewichte tragen, zeigt deren Summe neben
  ihrem Namen (**Kinder Σ**), in der Abweichungsfarbe, wenn sie vom eigenen
  Gewicht der Elternkategorie abweicht; sie folgt jeder Eingabe wie die
  Σ-Fußzeile (ein Kind, das seinen Positionszielen folgt, zählt mit deren
  Summe) und blockiert das Speichern nie.
- **Plan löschen** entfernt den Plan der Ansicht; die Vermögensseite fällt
  für diese Ansicht dann auf **nur IST** zurück (kein SOLL, keine Drift).

Gewichte werden als **Prozentsätze** eingegeben und angezeigt (z. B. `60`) und als
Brüche in `[0, 1]` gespeichert. Die Felder sind beschriftet und per Tastatur
fokussierbar, und derselbe Plan ist über die API/MCP-Ziel-Endpunkte mit einem
`view`-Parameter gleichermaßen erreichbar.

**Positionsziele im Plan-Editor** (Issue #481, Sprint 15). Jede Kategorie mit
zugeordneten Wertpapieren bietet neben ihrem Namen **Positionen (n)** an; das
öffnet ihre Wertpapiere als Zeilen derselben Tabelle, jede mit eigenem
**Soll %**-Feld — dasselbe Formular, ein **Plan speichern**, eine Live-**Σ**.
Eine Kategorie öffnet sich von selbst, sobald eine ihrer Positionen ein Ziel
trägt. Trägt eine Position unter einer Kategorie ein Ziel, wird das Feld der
Kategorie zur gestrichelten, schreibgeschützten Anzeige **Σ Positionen**: Die
Kategorie *ist* die Summe ihrer Positionen (ADR-0030 §2), und die Σ-Fußzeile
zählt diese Summe an ihrer Stelle. Beim Speichern wird auch das eigene Gewicht
der Kategorie auf diese Summe gesetzt, sodass der Hinweis der Vermögensseite
„Positionsziele und Kategoriegewicht weichen ab“ durch das Speichern hier erledigt
ist. **Ein leeres Positionsfeld bedeutet „kein Positionsziel“** — nie null: Wer
das Feld einer gespeicherten Position leert und speichert, löscht dieses Ziel und
gibt die Steuerung an die Kategorie zurück; `0` ist ein Ziel von null und bleibt
erhalten. Das Zuklappen der Positionen einer Kategorie blendet die Zeilen nur
aus; ihre Werte werden weiter gespeichert.

Ein Speichern ist **eine Transaktion**: Ein abgelehntes Speichern — ein Ziel über
100 %, ein Wertpapier unter einer Kategorie, in der es nicht mehr liegt — ändert
nichts, auch nicht die Leerungen. Ein Ziel mit mehr als vier Nachkommastellen
in Prozent oder außerhalb von 0–100 % wird mit seiner Zeile vorweg abgelehnt —
„Positionsziel von „…“ unter „…“: höchstens vier Nachkommastellen in
Prozent“, „Soll von „…“: muss zwischen 0 und 100 % liegen“, „Cash-Ziel: …“
(Issue #945) —, und die Eingaben setzen weder Bereich noch Schrittweite
selbst: Es entscheidet der Speicher, nicht der Browser, und auf dem Schirm
steht die Ablehnung, die die Zeile nennt. Die Antwort auf ein Speichern
steht oben auf der Seite. Bei einer Ablehnung holt die Seite sie ins Bild und
setzt den Fokus darauf, und die Eingabe, die sie nennt, ist bis zur nächsten
Antwort als ungültig markiert; schließt man die Ablehnung, kehrt der Fokus
zu dieser Eingabe zurück. „Plan gespeichert“ erscheint dort, ohne dass die
Seite springt. Leert ein Speichern das **letzte** Positionsziel
einer Kategorie und ist für die Kategorie kein Gewicht eingetragen, fällt das
Gewicht der Kategorie, das nur der Summe folgte, mit weg: Die Kategorie steht
dann ohne Ziel da statt mit einer Zahl, die niemand eingetragen hat. Eine
**veraltete** Positionszeile (ihr Wertpapier wurde inzwischen einer anderen
Kategorie zugeordnet) erscheint weiter dort, wo sie abgelegt wurde; unverändert
zurückgeschickt bleibt sie, wie sie ist, eine Änderung wird mit dem Grund
abgelehnt — leere sie stattdessen dort. **Das Übernehmen eines Plans aus einer
anderen Ansicht** übernimmt auch dessen Positionsziele.

### Plan-Versionen: duplizieren, Entwurf, aktivieren

Seit ADR-0027 ist ein Plan eine **benannte Version** mit Status — *aktiv*,
*Entwurf* oder *archiviert* — und je Geltungsbereich gibt es höchstens einen
aktiven Plan. So wird eine Strategie umgebaut, ohne den alten Plan zu verlieren:

- **Plan duplizieren** kopiert den aktuellen Plan (Kategorie- und
  Positionsgewichte und Cash-Ziel) in einen **Entwurf**; der Editor wechselt
  dorthin, und sobald ein
  Geltungsbereich mehr als eine Version hat, tritt in der Versionszeile des
  Editors, neben **Plan duplizieren**, ein **Plan-Versions-Selektor** an die
  Stelle des Plannamens.
- Einen **Entwurf** zu bearbeiten und zu speichern berührt den aktiven Plan
  nie — die Vermögensseite folgt weiter dem aktiven Plan, und ein Hinweis im
  Editor sagt das auch. Die **Cash-Ziel**-Zeile zeigt den aktiven
  Steuerungswert (er zählt in die Σ-Prüfung), ist aber gesperrt, solange eine
  Version bearbeitet wird — mit sichtbarem Hinweis: die Cash-Quote bleibt bis
  zum Wechsel bei der aktiven Steuerung (v1).
- **Diesen Plan aktivieren** schaltet den Entwurf scharf; der zuvor aktive
  Plan wird in derselben Transaktion archiviert — alter und neuer Plan bleiben
  nebeneinander einsehbar.
- Eine **archivierte** Version ist **nur lesbar**: Sie steuert nichts, darum
  sind ihre Zielfelder gesperrt, und **Plan speichern** und **Aus anderer
  Ansicht übernehmen…** werden nicht angeboten. Ein Hinweis sagt das und nennt
  die zwei Wege zurück: **Aktivieren** macht sie wieder zum aktiven Plan,
  **Als Entwurf duplizieren** kopiert sie in einen Entwurf zum Bearbeiten. Die
  API verweigert denselben Schreibzugriff („is archived: activate it, or
  duplicate it into a draft") nach derselben Regel.
- **Umbenennen** benennt die ausgewählte Version um — z. B. um nach der
  Aktivierung ein „(Entwurf)"-Suffix loszuwerden.
- **Plan löschen** entfernt bei einem Entwurf oder archivierten Plan nur diese
  Version samt ihrer Kategorie- und Positionsziele; beim aktiven Plan behält es
  die ADR-0020-Bedeutung (der
  Geltungsbereich fällt auf nur IST zurück).

Jede Plan-Änderung wird im Audit-Journal festgehalten.

> **Migrationshinweis (ADR-0020).** Der Wechsel zu Plänen je Ansicht ist
> **verlustfrei**: alle bereits vorhandenen Zielgewichte und das frühere
> portfolioweite Cash-Ziel werden zum Plan ohne Ansicht (`view = null`), den
> die Seiten damals **Gesamt** nannten. Am Verhalten ändert sich nichts — das
> bestehende Setup erscheint einfach unter diesem Plan, und die Vermögensseite
> liest es unter der Ansicht, die damals **Total** hieß, genau wie zuvor.
> Benannte Ansichten starten **ohne Plan**, bis einer angelegt oder kopiert
> wird. *(Seit #1091 heißt dieser Bereich auf jeder Seite **Alles**.)*

Um eine Position **aus der Allokations-Steuerbasis** herauszuhalten, während sie
weiterhin zum Gesamtvermögen zählt — zum Beispiel ein als langfristiger
Wertspeicher gehaltener Bitcoin statt Teil des gesteuerten Mix — das
Wertpapier mit einem **Bucket** versehen und **diesen Bucket aus der
Strategie-Ansicht ausschließen**; die Allokation dann unter dieser Ansicht lesen. Die
Position fällt dann aus dem Geltungsbereich der Ansicht: sie verschwindet aus den
100 % und der Drift-Tabelle und hebt den Ist-Prozentsatz jeder anderen Kategorie
konsistent an, während Gesamtwert, Bestände und Performance (ohne die Ansicht
gelesen) unverändert bleiben. (Dies ersetzt den früheren wertpapierbezogenen
Schalter „von Allokationszielen ausgeschlossen“; siehe ADR-0013/ADR-0018.)

Klassifizierungsbäume sind **hierarchisch**, und die Allokation rollt sie auf:
eine einer Unterkategorie zugeordnete Position zählt zu dieser Unterkategorie
**und jeder übergeordneten Kategorie darüber**. Hält *Growth* also ein Ziel von
50 % und sind Bestände nur seinen Unterkategorien zugeordnet (*Tech*, *Emerging*,
…), ist das Ist-Gewicht von *Growth* deren Summe — nicht 0 % — und seine Drift
wird gegen diese Summe gemessen. Die Drift-Tabelle listet Kategorien in
Baumreihenfolge mit unter ihren Eltern eingerückten Unterkategorien; da jede
übergeordnete Kategorie ihre Kinder bereits enthält, summieren sich die
angezeigten Ist-Prozentsätze nur über die Blätter (plus nicht Zugeordnetes) zu
100 %, nicht über jede Ebene.

Ziele bleiben **bewusst locker**: ein Gewicht kann auf oberster Ebene und auf
Unterebenen gesetzt werden, ohne dass die App sie zur Summe 100 % zwingt. Um diese
Freiheit zu bewahren und zugleich Abweichungen sichtbar zu machen, zeigt die
Vermögensseite zwei **beratende Konsistenzhinweise** — schreibgeschützt, ein
Speichern nie blockierend:

- Eine dezente Zeile unter jeder übergeordneten Kategorie mit Kind-Zielen lautet
  *subcategories: X% of Y%*, wobei X die Summe der direkten Kind-Ziele und Y das
  eigene Ziel der Elternkategorie ist. Sie wird **gelb**, wenn X und Y abweichen.
- Der Allokations-Header zeigt *Σ target top level: Z%* — die Summe der Ziele der
  obersten Kategorien **plus das Cash-Ziel** — hervorgehoben, wenn Z nicht 100 %
  ist.

Gleichheit wird exakt geprüft (auf die gespeicherte Gewichts-Präzision), sodass
ein Hinweis nur dann hervorhebt, wenn die Zahlen wirklich abweichen. Die Hinweise
sind reine Orientierung; der Speicherpfad der Ziele ist unverändert und lehnt frei
gewählte Gewichte nie ab.

**Cash ist Teil der Allokation.** Ein Portfolio kann ein **Cash-Ziel** speichern
(`cash_target_weight`, z. B. 5 %) — den SOLL-Anteil von Cash innerhalb derselben
100 %-Basis wie die Kategorien. Mit gesetztem Cash-Ziel ist die 100 %-Basis der
Allokation **Wertpapiere (innerhalb der aktiven Ansicht) + das Cash, das zur
Cash-Quote zählt** (die als *counts toward the cash quote* markierten Konten). Die
Drift-Tabelle zeigt dann eine eigene **Cash**-Zeile in eigener neutraler Farbe mit
Cash-Ist, -Ziel und -Drift, der Sunburst erhält ein Cash-Segment, und jeder
Kategorie-Prozentsatz schrumpft entsprechend, sobald Cash zur Basis hinzukommt.
Setze das Cash-Ziel im **Cash**-Feld des Plan-Editors auf der
Klassifizierungsseite (je Ansicht), über die API (`PATCH /api/v1/portfolios/:id`)
oder MCP (`portfolixir.portfolios.set_cash_target`), oder lösche es mit `null`, um
die Steuerung einer Cash-Quote zu beenden.

**Währungsallokation: Cash nach Währung.** Ist die aktive Klassifizierung der
eingebaute **Währungs**-Baum, wird das Cash jedes Geldkontos seiner eigenen
Währungskategorie zugeordnet statt als separate „Cash"-Zeile zu erscheinen: EUR-Cash
fließt in die EUR-Kategorie, USD-Cash in USD usw. Fremdwährungs-Salden werden vor
der Addition über den EUR-Hub in die Basiswährung umgerechnet, sodass die Prozentsätze
in der Portfolio-Basiswährung bleiben. Die Gesamtbasis (Wertpapiere + verfügbares Cash)
bleibt unverändert — nur die *Zuordnung* von Cash zu einer Währungskategorie ändert sich.
Die Asset-Klassen-Ansicht ist davon unberührt: sie behält eine eigene **Cash**-Steuerzeile.

## Wechselkurse und Bewertung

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
Historie ab ihrem ersten Tag bewertet, und kein erster Kurs landet als
Sprung im Ergebnis. Das geht nicht ohne Netzwerk, nicht bei abgeschalteten
Hintergrund-Downloads (`PORTFOLIXIR_BACKGROUND_FETCH=off`), nicht für eine
Währung, die die EZB nicht veröffentlicht, und nicht für eine Buchung vor
1999, wo die Reihe der EZB beginnt. Ein solcher Saldo zählt dann bis zum
ersten Kurs seiner Währung null und wird unter der Beitragstabelle genannt
(siehe *Beitrag je Position*). Für eine Währung, die die EZB nicht
veröffentlicht, und eine Buchung vor 1999 wird einmal geholt; die Instanz
versucht es nicht bei jedem Start erneut. Ohne Netzwerk versucht sie es beim
nächsten Start oder Import wieder. Von Hand holt **Historische Wechselkurse
nachladen** in den Ausschluss-Hinweisen unter Cashflow oder `scope=history`
am Wechselkurs-Sync-Endpunkt und MCP-Tool dieselbe Reihe.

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
Performance-Kurve dieselbe Regel lesen, stimmen die Summe auf Vermögen und
der Wert der Kurve für heute überein. Positionen, die eine Buchung bepreist,
tragen `price_source: "trade"` in der API und werden in `trade_priced_count`
gezählt; die Vermögensseite markiert sie als Datenqualitäts-Hinweis und die
Detailansicht nennt den Preis, mit dem bewertet wird.

Eine bepreiste Position, deren Kursquelle versiegt ist, ist der leisere
Fall: ihr letzter Schlusskurs bewertet sie weiter, als wäre er von heute.
Jede Position trägt deshalb das Datum, von dem ihr Preis stammt
(`price_date` in der API), die Bewertung zählt die gehaltenen Positionen,
deren Kurs älter ist als die Datenqualitäts-Schwelle (`stale_priced_count`),
und der Datenqualitäts-Abschnitt der Vermögensseite nennt sie mit diesem
Datum und dem Mittel: das Wertpapier als **eingestellt** markieren, wenn
seine Notierung endete, oder seine Kurse synchronisieren — und einmal
eingestellt, verlässt die Position Zählung und Befund, weil ihr alter
Schlusskurs dann erwartet ist. Dieselbe Schwelle markiert den Kurs überall
dort, wo er gelesen wird: ein älterer Kurs zeigt „veraltet · Datum" unter
dem Kurs in der Zeile der Wertpapierliste und im Kopf des Wertpapiers sowie
neben dem Wert in der Positionstabelle der Vermögensseite, in Achtung-Ton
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

## Cash und Cash-Quote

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
berechnet und meldet nie Schein-Liquidität. Die Vermögensseite dämpft nicht
verfügbare Zeilen und beschriftet sie mit ihrer Rolle.

## Übersichts-Seite

Der erste Eintrag der Menügruppe **Dashboards** (die Startseite, `/`) ist
ein **Dashboard** (ADR-0062, Sprint 31): Seine Karten sind **Widgets**, jedes ein vorhandener
Lesezugriff in einem Rahmen — sein Titel, ein ⓘ mit der Rechengrundlage
des Lesezugriffs, seine Zeitraum-Marke, ein Menü ⋯ (der eigene Zeitraum
des Widgets), die Zahlen und eine Fußzeile, die die gelesene Ansicht
nennt und zum ganzen Screen führt. Der [Widget-Katalog](/de/guides/widgets.html)
zeigt jedes Widget in jeder Größe, hell und dunkel, mit dem, was es zeigt,
und seiner Quell-Route. Seit Sprint 32 ist das Dashboard
**eine Fläche**: ein gerundeter Rahmen, die Widgets durch feine Linien
statt durch Abstände getrennt, und jedes Widget gleich gebaut — sein
Kopf auf breitem Bildschirm in einer Zeile (Titel, ⓘ, Zeitraum-Marke, der
eigene Schalter des Widgets, ⋯), seine Hauptzahl als kleines Label über
der Zahl, farbig nur für Gewinn oder Verlust, eine Warnung als eine
Zeile statt als Kasten und eine Fußzeile aus einer Zeile.

- **Die Start-Dashboards werden einmal gespeichert** (Sprint 32). Beim
  ersten Start einer Version, die ein Start-Dashboard mitbringt, speichert
  die Instanz es einmal als Ihr Dashboard, im Journal unter dem System
  („dashboard_starters“) festgehalten: Diese Version bringt **Überblick**,
  **Allokation & Ziele**, **Snapshots** und **Risiko**, die Tabs aus
  Vermögen (jedes
  gespeichert unter
  seinem englischen Namen, etwa „Overview“, umbenennbar). Danach
  gehört es Ihnen zum Umbenennen, Ändern, Umsortieren oder Löschen, und
  ein gelöschtes wird nie wieder gespeichert. Eine Instanz, die schon ein
  eigenes Dashboard speichert, bekommt keinen zweiten Überblick: Er gilt
  als gespeichert; die übrigen Start-Dashboards kommen neben Ihre.
- **Lesen schreibt nie.** Ohne eigenes Dashboard (alle gelöscht) zeigt
  `/` die mitgelieferte Vorlage **Überblick** nur lesend, unter dem Hinweis
  „Vorlage · mitgeliefert, nur lesend“ mit **Anpassen**: Das kopiert die
  Vorlage in ein eigenes Dashboard (ein Schreibvorgang im Journal) und
  öffnet es unter `/dashboards/<id>`. Das Lesen der Seite schreibt nie. Mit
  eigenen Dashboards öffnet `/` das erste in der Reihenfolge des Menüs und
  `/dashboards/<id>` das genannte; eine unbekannte Nummer öffnet `/`.
- **Der Umfang.** Über den Widgets nennt **Alles ▾** die Ansicht, die das
  Dashboard liest: Ihre Standard-Ansicht, sonst Alles, wie die Übersicht
  sie immer las. Eine andere Wahl steht nur in der Adresse
  (`/?scope=<Ansicht>`, `/?scope=total`); Ihre Standard-Ansicht und die
  Ansicht, die Vermögen sich merkt, bleiben, wie sie sind. Ein Widget eines
  gespeicherten Dashboards kann eine eigene Ansicht lesen; ist sie
  inzwischen gelöscht, liest es den Umfang des Dashboards, und seine
  Fußzeile sagt „Seine Ansicht gibt es nicht mehr · liest …“.
- **Die eigene Ansicht eines Dashboards** (Sprint 32). Ein Dashboard kann
  eine eigene Ansicht halten, gewählt beim Anlegen aus einer Vorlage, die
  danach fragt (oder von Ihrem Agenten gesetzt): Dann liest jedes Widget
  darauf diese Ansicht, wo immer Sie es öffnen, die Leiste nennt sie mit
  „Ansicht dieses Dashboards“ und bietet kein Menü für den Umfang, und ein
  Widget mit eigener Ansicht liest weiter seine. Ist diese Ansicht
  inzwischen gelöscht, liest das Dashboard Ihre Standard-Ansicht, die Leiste
  sagt „Die eigene Ansicht dieses Dashboards gibt es nicht mehr · liest …“
  und bietet das Menü wieder, und das nächste Speichern des Dashboards
  vergisst sie.
- **Ein Zeitraum über jedem Dashboard** (ADR-0062 §5, ergänzt am
  2026-11-25). Neben dem Umfang steht Ihre **Schnellwahl** — **1W · lfd.
  Monat · YTD · 1J · Max**, bis Sie sie ändern — und ein Knopf,
  **Zeitraum ▾**, der das Menü mit allen Zeiträumen öffnet: **rollierend
  bis heute** (1T, 1W, 1M, 3M, 6M, 1J, 3J, 5J, Max), **Kalender** (lfd.
  Monat, Vormonat, lfd. Quartal, Vorquartal, Q1 bis Q4 dieses Jahres, YTD,
  Vorjahr), Ihre **eigenen Zeiträume** und die **Jahre** (dieses und die
  fünf davor). Ein Quartal, das noch nicht begonnen hat, steht da, ist aber
  nicht wählbar. Der gewählte Zeitraum ist der, den jedes Widget mit
  Zeitraum liest; **1J** ist der Standard, wie auf Vermögen. Der Knopf
  nennt den aktiven Zeitraum, wo kein Chip der Schnellwahl ihn zeigt, und
  einen eigenen Zeitraum immer, mit seinen Daten daneben. **★** neben einem
  Zeitraum im Menü nimmt ihn in die Schnellwahl oder heraus (bis zu sechs);
  die Schnellwahl steht auf dem Server, so zeigt jedes Gerät dieselbe
  Leiste. **Eigenen Zeitraum anlegen …** öffnet einen Dialog: ein Name (bis
  40 Zeichen), ein erster Tag und der letzte Tag oder „heute“, das jeden
  Tag mitwächst; **Speichern und anwenden** speichert und wendet ihn an,
  sein ⋯ im Menü ändert oder löscht ihn. Eigene Zeiträume stehen auf dem
  Server und im Audit-Journal (bis zu 50), und Ihr Agent liest und
  schreibt sie auch (`/api/v1/periods`). Escape oder eine Wahl schließt das
  Menü; unter 600 px ist es ein Blatt vom unteren Rand. Die Adresse trägt
  den aktiven Zeitraum, wenn er nicht 1J ist (`/?period=3m`), und nimmt
  jeden Schlüssel des Zeitraum-Vokabulars, auch die des Kalenders
  (`/?period=prev_quarter`, „Vorquartal“; siehe „Das Zeitraum-Vokabular“ in
  der API-Referenz), so öffnet ein Link ein Dashboard auf seinem Zeitraum;
  ein Wert, der kein Zeitraum ist, oder ein Quartal oder Jahr, das noch
  nicht begonnen hat, öffnet 1J. Ihre Wahl merkt sich dieser Browser (wie
  den Zeitraum von Vermögen und das Thema; der aktive Zeitraum steht nicht
  auf dem Server, so können Telefon und Schreibtisch verschiedene zeigen),
  und sie bleibt, wenn Sie ein anderes Dashboard öffnen. Unter 600 px ist
  die Schnellwahl eine eigene Leiste, die Sie seitwärts wischen.
- **Jedes Widget sagt, welchen Zeitraum es zeigt**, als kleine Marke in
  der Zeile seines Titels: **3M**, solange es der Leiste folgt (ein
  Screenreader und der Tooltip der Marke sagen **folgt · 3M**); keine
  Marke für ein Widget, dessen Lesezugriff keinen hat (Datenqualität,
  Fällig, Abseits des Ziels, Crashes im Vergleich, Bitcoin-Zyklus,
  Verkaufsrückblick, Snapshots), dessen Menü ⋯ das sagt; auch
  **Gesamtwert** folgt ihr, die Zeile unter dem Wert der
  kleinen Größe gilt dem Zeitraum; und wo das Widget stattdessen sein
  nächstes eigenes Fenster liest, beides: **Tops und Flops** liest 1T als
  Tag, 1W als Woche, 1M als Monat, 3M und 6M als Quartal, YTD als YTD und
  1J, 3J, 5J und Max als 1J; lfd. Monat und Vormonat als Monat, lfd.
  Quartal, Vorquartal und Q1 bis Q4 als Quartal, Vorjahr und ein Jahr als
  1J — bei 3M steht also **3M → Quartal**.
- **Ein Widget kann seinen eigenen Zeitraum festlegen.** Sein Menü ⋯ bietet
  **Zeitraum festpinnen …**, das dasselbe Zeitraum-Menü wie die Leiste
  öffnet, für dieses Widget; der Zeitraum, den Sie dort wählen, ist die
  Festlegung. Ein eigener Zeitraum wird per Verweis festgepinnt, so
  erreicht eine Änderung an ihm jedes Widget, das auf ihn gepinnt ist; ist
  er gelöscht, liest das Widget den Zeitraum der Leiste, seine Fußzeile
  sagt **eigener Zeitraum gelöscht · folgt 1J**, und das nächste Speichern
  des Dashboards lässt den Pin los. Die Festlegung steht im Eintrag des
  Widgets im Layout
  (`settings.period`, ein Schreibvorgang im Journal, wie ihn ein Agent mit
  `PUT /api/v1/dashboards/<id>` speichern würde) und erscheint in der
  Akzentfarbe, **📌 Max**, damit eine festgelegte Zahl nie als die
  der Leiste gelesen wird. **Folgt dem Dashboard (…)** im selben Menü hebt
  sie auf. Die Vorlage ist nur lesend: Ihr Menü bietet stattdessen
  **Anpassen**. Wurde das Dashboard anderswo geändert, seit die Seite es
  las (ein anderer Tab, Ihr Agent), wird die Festlegung nicht geschrieben:
  Die Seite zeigt das Dashboard, wie es gespeichert ist, und sagt es.
- **Bearbeiten** (ADR-0062 §7) schaltet ein eigenes Dashboard in den
  Bearbeitungsmodus; die Vorlage hat keinen (**Anpassen** kopiert sie
  zuerst). Jedes Widget erhält einen Griff, einen Größenschalter mit den
  Größen seiner Art und **×**, und neben dem Raster öffnet sich der Katalog
  **Widget hinzufügen**: Antippen fügt das Widget am ersten freien Platz in
  seiner kleinsten Größe hinzu. Ein Griff lässt sich im breiten Raster
  ziehen oder fokussieren und mit den Pfeiltasten (eine Spalte oder Zeile
  je Druck) und Entf bedienen. **Die anderen rücken nach** (Sprint 32):
  Eine Größenänderung, ein Verschieben oder ein Hinzufügen landet dort, wo
  Sie es hinsetzen; jedes Widget, das es überdecken würde, rückt auf den
  nächsten freien Platz nach seinem eigenen, in Lesereihenfolge, und
  danach rutscht jedes Widget nach oben, bis keine Lücke bleibt (auch ein
  Entfernen schließt seine Lücke). Die Widgets, die sich bewegt haben,
  sind bis zum nächsten Schritt umrandet. Jeder Schritt wird unter dem
  Widget angesagt, an dem Sie ihn getan haben, auch einem Screenreader,
  mit der Zahl der nachgerückten („Gesamtwert auf Größe M gestellt,
  Spalte 1, Zeile 1 · 7 Widgets sind nachgerückt“) und **Rückgängig**
  daneben, das genau diesen Schritt zurücknimmt, wie **Strg+Z** (⌘Z).
  Abgelehnt werden nur ein Schritt aus dem Raster, das 41. Widget und ein
  Widget ohne Platz bis Zeile 200, angesagt am Widget (ein Hinzufügen am
  Katalog). Wo das Dashboard kein Raster zeichnet (ein Telefon, ein
  Fenster, dessen Dashboard schmaler als 720 px ist), bietet der Modus nur
  **nach oben**, **nach unten** und **×**, weil ein Griff oder eine Größe
  dort nichts sichtbar ändern würde; die Größen werden gesetzt, wo das
  Raster sie zeigt: Eine Umstellung tauscht den Platz des Widgets mit dem
  seines Nachbarn oder ordnet das Raster in der neuen Reihenfolge neu, wo
  ihre Größen verschieden sind. **Zurücksetzen** verwirft die ungespeicherte
  Bearbeitung; **Fertig** speichert sie als einen Schreibvorgang, einen
  Journaleintrag, wie viele Schritte es auch waren. Wurde das Dashboard
  inzwischen anderswo geändert (ein anderer Tab, das `PUT` Ihres Agenten),
  schreibt **Fertig** nichts und zeigt das gespeicherte Layout mit
  **Gespeicherte Fassung laden** und **Weiter bearbeiten** (das nächste
  **Fertig** ersetzt dann die gespeicherte Fassung).
- **Umbenennen und löschen** (Sprint 34). Im Bearbeitungsmodus eines
  eigenen Dashboards trägt die Leiste das Feld **Name**, gefüllt mit dem
  Namen des Dashboards: Tippen Sie einen anderen, speichert **Fertig** ihn
  mit dem Layout, als einen Schreibvorgang und einen Journaleintrag;
  **Zurücksetzen** holt den gespeicherten Namen mit dem Layout zurück. Ein
  Name hat 1 bis 60 Zeichen, ohne Steuerzeichen; ein abgelehnter Name wird
  unter dem Feld gesagt, und nichts wird gespeichert. Die obere Leiste und
  das Menü zeigen danach den neuen Namen. **Dashboard löschen …**, der
  letzte Knopf der Leiste, öffnet den Löschdialog, den die App für eine
  Ansicht oder eine Klassifizierung nutzt. Er nennt das Dashboard, die
  Zahl seiner Widgets und, bei einer Kopie, die Vorlage oder das
  Start-Dashboard, aus dem es stammt; er sagt, dass sonst nichts gelöscht
  wird (Buchungen, Kurse, Ansichten, Snapshots und gespeicherte Zeiträume
  bleiben) und dass das Audit-Journal die Löschung festhält. **Dashboard
  löschen** darin löscht genau, was er zeigte: Wurde das Dashboard
  inzwischen geändert (ein anderer Tab, Ihr Agent), wird nichts gelöscht,
  und der Dialog zeigt es, wie es gespeichert ist. Danach öffnet die Seite
  das erste Dashboard im Menü oder die Vorlage **Überblick**, wenn keines
  mehr da ist; ein gelöschtes Start-Dashboard kommt nicht wieder von
  selbst, und **Neues Dashboard** legt aus der Galerie ein neues an. Die
  Vorlage hat keines von beiden. Ihr Agent benennt um und löscht über
  `PUT` oder `PATCH` und `DELETE /api/v1/dashboards/<id>` (zuerst
  `?dry_run=true`) und die Werkzeuge `portfolixir.dashboards.put` und
  `portfolixir.dashboards.delete` des Begleiters.
- **Die Breite entscheidet das Layout, nie das Gerät.** Sobald das
  Dashboard selbst 720 px breit ist (ein aufgeklapptes Telefon oder ein
  Tablet, und ab etwa 1000 px neben der Seitenleiste), stehen die Widgets
  in einem Raster aus 12 Spalten an den Plätzen und in den Größen, die das
  Layout ihnen gibt; schmaler, ab 600 px Fensterbreite, in zwei Spalten,
  in der Lesereihenfolge des Layouts (Zeile, dann Spalte); unter 600 px in
  einer, jedes in voller Breite. Außerhalb des Rasters zeigen ein **S**
  und ein **M**, was sie im Raster zeigen, ihre Teile untereinander; ein
  **L**, ein **XL** und eine „Zeile“ zeigen ihre **kompakte Form**:
  Telefonschrift, ein Name und eine Zahl je Zeile, Zeilen mindestens 44 px
  hoch zum Antippen.
- **Die Widgets der Vorlage**, in ihrer Lesereihenfolge: **Gesamtwert**,
  **Datenqualität**, **Abseits des Ziels**, **Wertentwicklung**,
  **Allokation und Drift**, **Tops und Flops**, **Crashes im Vergleich**,
  **Bitcoin-Zyklus**, **Verkaufsrückblick**, **Fällig** und
  **Snapshots**. Die erste Reihe ist **Gesamtwert** in M neben
  **Datenqualität** und **Abseits des Ziels** in S; **Fällig** und
  **Snapshots** stehen in M übereinander neben dem
  **Verkaufsrückblick**, sodass keine Zelle leer bleibt (Sprint 34). Ein
  vorher gespeicherter **Überblick** behält die Anordnung, mit der er
  gespeichert wurde; **Neues Dashboard** gibt diese. Ein Widget, das nichts zu sagen hat — kein Befund, kein
  fälliger Termin, kein abgeschlossener Trade, kein Wertpapier mit der
  Zyklus-Ansicht, kein Snapshot —, behält seinen Platz mit einer ruhigen
  Zeile („Keine offenen Punkte.“, „Nichts fällig in den nächsten 30
  Tagen.“, „Noch keine abgeschlossenen Verkäufe gebucht.“).
- **Abstand zum Hoch** (Sprint 32, L und XL; für das Thema Krypto Lover)
  listet die Wertpapiere, die die Ansicht des Dashboards heute hält, mit
  ihrem Abstand zum 52-Wochen-Hoch, ihrem 52-Wochen-Hoch und ihrem größten
  Rückgang über 365 Tage, das am weitesten unter seinem Hoch zuerst; eines,
  dessen Schlusskurse nicht weit genug zurückreichen, zeigt „—“ und steht
  zuletzt. Seine Zahlen sind die Kennzahlen-Lesung je Wertpapier (`GET
  /api/v1/securities/<id>/metrics`), in der eigenen Währung des
  Wertpapiers, und sein ⓘ sagt, wie sie gemessen sind. Es sagt, wo ein
  Kurs steht, und nichts darüber, was zu tun ist.
- **Crash-Chart** (Sprint 32, L und XL; für das Thema Rücksetzer)
  zeichnet die gespeicherten Schlusskurse der Crash-Benchmark über den
  Zeitraum des Widgets, jedes Crash-Fenster darin rot hinterlegt und mit
  seinem Rückgang benannt, das laufende kräftiger („läuft −11,2 %“);
  darunter der erste und der letzte Schlusskurs des Zeitraums, sein Tief
  und sein Hoch. Es folgt dem Zeitraum des Dashboards, eine auf 1M
  festgepinnte Kopie ist also der Zoom. Seine Fenster sind die von `GET
  /api/v1/crashes`, seine Linie die bereinigten Schlusskurse der
  Kurs-Route.
- **Erholer nach Crashes** (Sprint 32, L und XL; für das Thema
  Rücksetzer) zeigt die Erholer-Listen der letzten drei Crash-Fenster,
  deren Fall beendet ist, nebeneinander, über die Bestände des Dashboards
  („Im Depot“, die seiner Ansicht) oder den ganzen Katalog: der Anstieg
  jedes Wertpapiers von seinem eigenen Tief im Fenster bis drei Monate nach
  dem Tief des Fensters, der höchste zuerst, wie `GET
  /api/v1/crashes/<key>/rankings?list=rebounders` ihn liefert. Ein Name in
  mehr als einer Liste ist nur nach seinem Namen „mehrfach“ markiert: Über
  die Crashes hinweg wird nichts addiert oder gereiht. Sein ⓘ nennt
  Survivorship: Was scheiterte und entfernt wurde, steht in keiner Liste.
- **Die Abschnitte des Vermögens-Tabs Allokation & Ziele als Widgets**
  (Sprint 32 W2), jeder mit dem Code gezeichnet, mit dem Vermögen ihn
  zeichnet, aus derselben Lesung, in der Größe „Zeile“: **Kennzahlen-Zeile**
  ist die Zeile über dem Tab — Gesamt inkl. Cash, die Cashquote und die
  TTWROR des Zeitraums, mit dem Weg zu allen Kennzahlen unter Bestände; sie
  folgt dem Zeitraum des Dashboards. **Allokation** ist der Abschnitt des
  Tabs: Baum oder Positionen, das Sunburst, die Drift-Tabelle mit ihren
  Hinweisen nur zur Anzeige („Verkauf ≈ 3,20 Stück“, Rechnung, nie ein
  Auftrag), die Drift-Chips und die Wahl des Baums. Seine Bedienelemente
  ändern nur dieses Widget, solange die Seite offen ist, gespeichert wird
  nichts; die Sollwerte werden auf der Seite Klassifikationen bearbeitet,
  verlinkt aus der Plan-Zeile. Das Start-Dashboard **Allokation & Ziele**
  hält die beiden, in der Reihenfolge des Tabs.
- **Die Abschnitte des Vermögens-Tabs Snapshots als Widgets** (Sprint 32
  W3), in der Größe „Zeile“: **Vergleich gegen einen Snapshot** ist der
  Vergleich des Tabs — die echte TTWROR seit dem Stichtag gegen das
  Halten der eingefrorenen Bestände, die Transaktionskosten, wo Trades
  etwas kosteten, das Diagramm und seine Tabelle — für den neuesten
  Snapshot, bis die Liste einen anderen wählt. **Snapshot-Liste** zeigt
  jeden Snapshot mit Umfang und Stichtag; ein Name wählt den, den das
  Dashboard vergleicht, solange die Seite offen ist, gespeichert wird
  nichts. Angelegt und gelöscht wird ein Snapshot auf der Seite
  Snapshots: **Neuer Snapshot →** führt dorthin. Das Start-Dashboard
  **Snapshots** hält die beiden, in der Reihenfolge des Tabs.
- **Die Abschnitte des Vermögens-Tabs Risiko als Widgets** (Sprint 32 W4),
  jeder mit dem Code gezeichnet, mit dem der Tab ihn zeichnet, in der
  Größe „Zeile“: **Eigene Regeln** (die Befunde, verletzte und unbestimmte
  zuerst; Regeln werden im Dialog des Tabs angelegt und geändert, **Regeln
  bearbeiten →**), **Kennzahlen des Portfolios** (auch M, Volatilität,
  Rückgang und risikobereinigte Rendite), **Crashes** (der ganze Abschnitt
  des Tabs, Fenster, Liste und Wertpapiere im Widget gewählt; Crash-Benchmark
  und Fenster im Tab gesetzt), **Größte Einzelpositionen**,
  **Klumpenrisiko** (auch S, der HHI und seine Skala) und
  **Anlageklassen-Obergrenzen** mit den Korrelationen. Eine Schwelle oder
  ein Band ist Rechnung der Linse, nie ein Rat. Das Start-Dashboard
  **Risiko** hält die sechs, in der Reihenfolge des Tabs.
- **Das Start-Dashboard „Bestände“** (Sprint 32 W1) ist der Tab
  Bestände von Vermögen als Dashboard: seine sechs Abschnitte als Widgets
  der Größe „Zeile“, in der Reihenfolge des Tabs — Kennzahlen,
  Datenhinweise, Performance, Beitrag je Position, Positionen,
  Verrechnungskonten. Es wird einmal gespeichert, beim ersten Start des
  Releases, neben „Überblick“ (auch auf einer Instanz, die schon
  Dashboards hat), und gehört danach dir; gelöscht, wird es nicht wieder
  gespeichert. **Im Menü folgen die Start-Dashboards auf „Überblick“**:
  Überblick, Bestände, Allokation & Ziele, Snapshots, Risiko, dann die
  Dashboards, die du angelegt hast (Sprint 32 W5). **Die Tab-Leiste von
  Vermögen** führt Bestände, Allokation & Ziele, Snapshots und Risiko zu
  ihren Dashboards, sobald sie gespeichert sind; Cashflow, Steuer und
  Prognosen behalten ihre Seiten, und Vermögen bleibt unter „Entdecken“ die
  ganze Ansicht, die „Ganze Ansicht →“ jedes Abschnitts-Widgets öffnet.

  [![Das Start-Dashboard Bestände neben dem Menü: Überblick, Bestände, Allokation & Ziele, Snapshots und Risiko unter Dashboards; die Kennzahlen mit der Wertbrücke und die Datenhinweise](../screenshots/starters-de.png)](../screenshots/starters-de.png)
- **Die Abschnitte des Vermögens-Tabs Bestände als Widgets** (Sprint 32
  W1): Jedes zeichnet seinen Abschnitt mit dem Code, mit dem Vermögen ihn
  zeichnet, aus derselben Abfrage, in der Größe „Zeile“ (volle Breite, so
  hoch wie sein Inhalt). **Kennzahlen** zeigt den Gesamtwert mit seiner
  Aufteilung in Wertpapiere und Cash, Ergebnis, TTWROR und IZF des
  Zeitraums in einer Zeile und die Wertbrücke Anfang + Nettoflüsse +
  Ergebnis = heute mit dem Multiplikator; die Zahlen der Brücke sind die
  der Wertentwicklung selbst, und wo ihre gerundeten Cents nicht aufgehen,
  steht die Differenz daneben, nie in eine Zahl verschoben (auch S und M).
  **Wertentwicklung** als Zeile ist der Abschnitt von Vermögen: Reihe (%
  oder Wert) und Ebene wechseln am Widget, nur für diese Seite; die
  Benchmark-Auswahl setzt dieselben Benchmarks, die Vermögen nutzt.
  **Datenhinweise** steht nur, solange ein Hinweis besteht; Wechselkurse
  abrufen bleibt auf Vermögen, verlinkt. **Beitrag je Position** ist die
  Tabelle von Vermögen (auch L und XL, die größten Beiträge mit ihrem
  Balken). **Positionen** behält seine Spaltenauswahl, die einmal
  gewählten Spalten für Vermögen und jedes Dashboard. **Verrechnungskonten**
  listet jeden Saldo (auch S, das Cash). Jedes folgt dem Zeitraum des
  Dashboards, wo es einen hat; ein eigener Zeitraum steht da, wo Vermögen
  seinen benutzerdefinierten Bereich anbot.
- **Crashes im Vergleich** zeigt den laufenden Fall zuerst, dann die
  anderen, neueste zuerst, und sagt seit Sprint 32 für jedes erholte
  Fenster, nach wie vielen Tagen ab seinem Tief die Benchmark wieder auf
  ihrem Hoch stand („Erholt: nach 94 Tagen“); ein laufendes oder ein
  manuelles Fenster zeigt „—“.
- **Die Größen sind Apples Widget-Familien** (Sprint 32; Ergänzung von
  ADR-0062 vom 25.11.2026, Punkt 3): **S** (3 Spalten mal 2 Zeilen),
  **M** (6 × 2), **L** (6 × 4) und **XL** (12 × 4, die volle Breite), jede
  ein Vielfaches von S. Im Raster ist jede Zeile fest 7rem hoch: Keine
  Zeile wächst mit ihrem Inhalt, ein Widget zeigt also, was in seine Kachel
  passt, und das Raster liest sich in ruhigen Reihen. Wo das Dashboard
  schmaler als 900 px ist (ein aufgeklapptes Telefon, ein Tablet, ein
  kleineres Fenster neben der Seitenleiste), wachsen die Zeilen stattdessen
  ab 7rem mit ihrem Inhalt, sodass in einer schmaleren Kachel nichts
  abgeschnitten wird. Unter 600 px nimmt
  jede Größe die volle Breite (zwei S nebeneinander waren auf einem
  zugeklappten Telefon zu schmal; 02.12.2026). Ein Dashboard, das vor Sprint 32
  gespeichert wurde, wird auf den Familien gelesen (S bleibt S, W wird M,
  M und T werden L, L wird XL, die Zeilen verdoppelt), geordnet wie im
  Bearbeitungsmodus und beim nächsten Speichern so gespeichert.
- **„Zeile“** (Sprint 32) ist eine weitere Größe, für einen Abschnitt
  einer Seite als Widget: die volle Breite und so hoch wie sein Inhalt,
  jedes Widget danach beginnt darunter; im schmalen Fenster zeichnet es
  seine kompakte Form, über beide Spalten, wo das Dashboard zwei hat.
  **Verkaufsrückblick** nimmt sie als Erstes; die Abschnitte von Vermögen
  folgen.
- **Ein Inhalt je Größe** (Sprint 34; Ergänzung von ADR-0062 vom
  03.12.2026). Eine Größe zeigt in jeder Breite dasselbe: Die Breite
  entscheidet nicht mehr, was ein Widget zeigt. Jedes Widget füllt
  dieselben Teile in derselben Reihenfolge — seine Titelzeile, seine Zahl,
  die Zeile der Zahl, seine Begleiter (den Verlauf im Kleinen oder Zahlen
  nebeneinander), seinen Inhalt (einen Verlauf oder eine Liste) und seinen
  Fuß —, und im Raster setzen die Widgets, die in einer Reihe beginnen,
  ihren Titel, ihre Zahl und deren Zeile auf dieselben Linien, so wie die
  Widgets, die in einer Reihe enden, ihren Fuß. **S** ist die Kurzform:
  eine Zahl, ihre Zeile, der Verlauf im Kleinen oder ein Begleiter und ein
  Link, nie eine Liste. **M** fügt seine Begleiter oder eine kurze Liste
  hinzu: **Gesamtwert** das Ergebnis des Zeitraums, den IRR und die
  Cashquote; **Datenqualität**, **Fällig**, **Abseits des Ziels** und
  **Tops und Flops**, jedes seit Sprint 34 mit einem M, die drei
  schwersten Befunde, die nächsten drei Termine, die drei größten
  Abweichungen und die drei höchsten und drei niedrigsten Kursrenditen;
  **Snapshots** die Rendite des eingefrorenen Bestands, die Handelskosten
  seitdem und was es ausließ; **Kennzahlen** das Ergebnis des Zeitraums,
  TTWROR und IRR. **L** und **XL** zeichnen den Verlauf, die Tabelle oder
  die längere Liste. Was nicht in eine Kachel passt, fällt ganz weg —
  zuerst der Umfang im Fuß, dann ein Begleiter, die letzten Zeilen einer
  Liste, die letzte Spalte einer Tabelle —, ein Hinweis bricht zwischen
  seinen Wörtern um, und nur ein Name darf auf „…“ enden. Was jedes Widget
  in jeder Größe zeigt, mit seinen Bildern, steht im
  [Widget-Katalog](/de/guides/widgets.html).
- **Die vier Widgets aus den Abschnitten von Vermögen.**
  **Wertentwicklung** zeigt in S die TTWROR des Zeitraums und eine Linie
  seines Tageswerts, in L die Wertlinie mit ihrem niedrigsten und höchsten
  Wert und ihren Daten, in XL (so in der Vorlage) das gestapelte Chart von
  Vermögen nach Kategorien; „Ganze Ansicht →“ öffnet das Chart in Vermögen
  im selben Zeitraum. **Allokation und Drift** zeigt jede Kategorie der
  obersten Ebene des Steuerungsbaums und Cash mit Ist- und Sollgewicht,
  Drift mit Balken und, für die Kategorien jenseits von ±5 pp, in der
  Spalte „≈ zum Soll“ den Betrag, der jede Lücke schlösse (tiefere Ebenen
  in der Zeile unter der Tabelle, „nur Anzeige, kein Auftrag“): die Drift
  in Geld mit umgekehrtem Vorzeichen (ADR-0023), nie ein Auftrag; der
  Plan, gegen den sie misst, steht im Fuß; „Ziele bearbeiten →“ öffnet
  den Allokations-Tab in Vermögen. **Snapshots** zeigt das Datum des letzten Snapshots, wie viele
  es gibt und die echte TTWROR seit diesem Datum, mit ihrer Tageslinie;
  „Vergleichen →“ öffnet seinen Vergleich. **Crashes im Vergleich** zeigt
  die Crash-Fenster, das neueste zuerst (acht, in L, seiner einen Größe), jedes mit
  der Rendite des Crash-Benchmarks darüber und der niedrigsten Rendite
  unter den heute gehaltenen Wertpapieren („Im Depot“) oder im ganzen
  Katalog („Katalog“), die Zahlen, die die Ranglisten der Fenster
  antworten (`GET /api/v1/crashes/:key/rankings`); „Alle Fenster →“ öffnet
  den Risiko-Tab.

Jedes Widget zeichnet genau die Zahlen, die sein Lesezugriff antwortet und
die Ihr Agent über die API für denselben Umfang und Zeitraum liest. Die
Widgets der bisherigen Übersicht lesen sich wie folgt.

Sie beantworten „Hat sich etwas
geändert, braucht etwas meine Aufmerksamkeit?" (ADR-0022). Bei leerer
Datenbank ist die Seite der Onboarding-Assistent (der geordnete
Workflow-Pfad, gezeigt, bis das erste Depot mit seinem Verrechnungskonto
existiert, plus Zähler). Sobald Transaktionen existieren, zeigt
**Gesamtwert** eine **Wert-Karte, eingegrenzt auf die Ansicht des
Dashboards** — **Alles**, wenn keine gesetzt ist
(ADR-0024: Ansichten, nicht Portfolios, sind das, worüber die Übersicht
aggregiert) — mit dem Gesamtwert inkl. Cash und der TTWROR seit
Jahresbeginn als Änderungssignal, auf der Karte in Worten („seit
Jahresbeginn“), denn die Karte ist ein Link und hat keinen Platz für ein ⓘ. Die
Summe zählt nur, was sich bewerten lässt, und **unter
der Karte nennt ein Hinweis, was sie auslässt** (Issue #1081, UX-DR25): die
Verrechnungskonten, deren Währung keinen Wechselkurs zur Basiswährung hat,
je mit ihrem Saldo in der eigenen Währung, die gehaltenen Positionen ohne
Preis und die gehaltenen Positionen mit Preis, aber ohne Wechselkurs, je mit
ihrem Preis in der eigenen Währung, als Kurs bezeichnet („Harborline Freight
(Kurs 12,40 USD)“) — „Nicht in der Summe: 2
Verrechnungskonten ohne Wechselkurs zu EUR — USD Settlement (1.850,00 USD),
US Broker (60,00 USD) · 1 gehaltene Position ohne Preis — Placeholder
Anleihe 2031 3,25%. Details in Vermögen →". Jede Gruppe nennt höchstens
sechs Namen, dann „+N"; ein Konto mit Saldo null lässt nichts aus und wird
nicht genannt; der Link öffnet das Vermögen, dessen Datenqualitäts-Abschnitt
„Wechselkurse synchronisieren" anbietet. Der Link und die Karte selbst
öffnen das Vermögen im Zeitraum der Karte, seit Jahresbeginn
(`/portfolio?period=ytd`, beim Ankommen gelesen; ein gewöhnlicher Besuch
öffnet im Zeitraum, den Sie in diesem Browser zuletzt gewählt haben, sonst bei
1J), und in der Ansicht, die
Sie dort zuletzt gewählt haben: Ist sie nicht die, die die Karte zählt,
sagt der Hinweis das vor dem Link („Vermögen ist gerade auf die Ansicht „Nur
Neuzugang“ eingegrenzt; diese Summe zählt „Alles“."), und nichts wird für
Sie gewählt (Issue #1122). Lässt die Summe nichts aus, gibt es
keinen Hinweis; merkt sich Vermögen trotzdem eine andere Ansicht, sagt
das eine ruhige Zeile unter der Summe (Issue #1222). Zwei Wertpapiere
gleichen Namens im Hinweis werden je mit dem genannt, was sie
unterscheidet, „Twin Fonds · ISIN DE0000000201“ (Issue #1320). Das breite Widget trägt die
**Kennzahlenleiste** aus Issue #798 (TTWROR mit IRR, Cashquote, letzte
Buchung, Kursaktualität) nicht mehr: Seit Sprint 32 zeigt jede Größe mehr
von der Summe, nicht vier andere Antworten in ihrem Rahmen (Board
ux-design-2026-11-25-sprint32/01 ④); die kompakte Form auf dem Telefon
behält ihre Zeilen vorerst —
das Widget **Verkaufsrückblick**, die bisherige Karte **Abgeschlossene
Trades** (UX-DR2 in der Fassung vom 2026-10-01, Issue #984): die fünf zuletzt abgeschlossenen
Rundläufe, neueste zuerst, je mit Verkaufsdatum und Haltedauer, dem
realisierten Ergebnis in der Basiswährung in seiner Vorzeichenfarbe und
darunter der Rendite — **pro Jahr** („p. a.") ab 365 Tagen Haltedauer und
wo ein Zinssatz die Zahlungen löst, **über die ganze Haltedauer** („gesamt")
sonst, wie die Basiszeile sagt —, jede Zeile verlinkt auf
den Trades-Tab ihres Wertpapiers, und **Alle Trades →** in der Fußzeile des Widgets
führt zur Facette Trades. Ihre Basiszeile sagt, dass sie **alle Depots
unabhängig von der Ansicht** abdeckt: der Rest der Übersicht folgt der
gewählten Ansicht, die Trades nicht. Sie zeigt Ergebnisse, keine Aktivität,
und fehlt, solange kein Trade abgeschlossen ist; ein Verkauf ohne
gespeicherten Kurs an seinem Schlussdatum wird auf der Karte genannt, das
Nachladen steht unter Alle Trades, und dieser Hinweis beschließt die Notiz,
gleich nach den Sätzen, denen er hilft; zwei Wertpapiere gleichen Namens
werden je mit ihrer ISIN genannt (Issue #1320) — eine Liste
**Ziel-Abweichungen** (Issue #718 — die Karte ist nach ihrem Inhalt benannt,
gemäß UX-DR21) — jede Kategorie mit Ziel, deren Allokations-Drift
**±5 Prozentpunkte** überschreitet (ADR-0023-Vorzeichen: positiv =
übergewichtet), schlimmste zuerst, jede Zeile mit einem dekorativen
Drift-Balken um die Null neben ihrem Text und verlinkt in den Tab
„Allokation & Ziele" des Vermögens-Bereichs, unter einer Basiszeile, die Ansicht,
Klassifikationsbaum und aktiven Plan nennt, gegen den die Drift gerechnet
wird (oder dass mehrere Pläne aktiv sind oder keiner) — und die
**Datenqualitätszeile**: ein Hinweis,
der die **gehaltenen** Wertpapiere ohne aktuellen Kurs, Anlageklasse oder
Logo, die gehaltenen auf zwei Skalen bepreisten Anleihen und die gehaltenen
Wertpapiere, deren Kurse nicht zu ihren eigenen Buchungen passen, aufzählt
(„19 gehaltene Wertpapiere ohne Kurs seit 7 Tagen (im Katalog 26) · 4 ohne
Anlageklasse · 35 ohne Logo (im Katalog 47) · eine gehaltene Anleihe auf
zwei Skalen bepreist · 2 gehaltene Wertpapiere, deren Kurse nicht zu ihren
Buchungen passen"). **Jede Menge von Wertpapieren zählt zuerst die
gehaltenen** (Issue #1417, kehrt die katalogweite Zahl aus Issue #1081
um): Ihr Zähler verlinkt auf die exakt darauf vorgefilterte
Wertpapierliste mit gesetztem Chip *Im Bestand* (`holding=held`), und wo
der ganze Katalog mehr enthält, folgt „(im Katalog n)" als eigener Link
auf die Liste ohne den Chip; ein verkauftes Wertpapier, das Sie nicht
stillgelegt haben, hält die Zeile so nicht mehr offen. Ein Zähler N öffnet
eine Liste von N: Die Zähler für veraltete Kurse und fehlende Logos und
ihre Listen lassen Benchmarks und stillgelegte Wertpapiere aus, der Zähler
für fehlende Anlageklassen und seine Liste lassen stillgelegte Wertpapiere
aus und behalten Benchmarks, und die Menge für zwei Skalen (Issue #1068)
umfasst mit Absicht den ganzen Katalog und behält beide, verkaufte Anleihen
eingeschlossen, denn die gebuchte Geschichte einer solchen Anleihe — ihre
früheren Werte und ihr realisiertes Ergebnis — liegt hundertfach daneben,
ob sie gehalten wird oder nicht; die Zeile zählt ihre gehaltenen Anleihen,
die Zahl des Katalogs in Klammern. Die Menge der Wertpapiere, deren Kurse
nicht zu ihren Buchungen passen (Issue #1101), enthält auch verkaufte
Wertpapiere (Issue #1414), lässt Benchmarks aus und behält ein gehaltenes
stillgelegtes Wertpapier. Diese beiden Befunde sagen nach ihrem Link auch,
was sie mit der Summe darüber machen (Issue #1121): „— sie zählt in der
Summe oben hundertfach zu hoch oder zu niedrig" und „— ihr Wert in der
Summe oben oder ihr Einstand ist daher falsch"; jedes gezählte Wertpapier
wird gehalten, steht also in der Summe. Die Wertkarte selbst schweigt, denn
eine solche Zeile steht in der Summe, nicht außerhalb. Nach ihnen (Issue
#1415) zählt die Zeile die gehaltenen Wertpapiere, deren Kursanbieter eine
andere Währung meldet als ihre eigene („2 gehaltene Wertpapiere, deren
Anbieter eine andere Währung meldet als ihre eigene — ihre Kurse sind
womöglich in der falschen Währung gespeichert; ihr Wert in der Summe oben
ist daher falsch"), mit Link auf `?dq=currency_mismatch&holding=held`; die
Menge lässt Benchmarks und stillgelegte Wertpapiere aus, außer einem noch
gehaltenen stillgelegten, und ein Wertpapier, für das noch keine
Synchronisierung eine Währung gelesen hat, ist noch unbekannt und wird nie
gezählt. Seit Sprint 35 (Issue #1494) zählt sie danach die gehaltenen
Wertpapiere, die mit einer Anlageklasse außerhalb der Liste gespeichert
sind („ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine
der Klassen ist — die Aufteilung nach Anlageklasse ordnet es keiner Klasse
zu“), mit Link auf `?dq=asset_class_outside_set&holding=held` und der Zahl
des Katalogs daneben. Ein Befund erscheint nur, solange seine gehaltene
Zahl größer als
null ist: Ist jede gehaltene Zahl 0, nennt die Zeile kein Wertpapier, auch
wenn der Katalog noch verkaufte oder nie gehaltene enthält; diese bleiben
unter **Wertpapiere** über die Chips der Datenqualität (*Kurs veraltet*,
*Kein Kurs*, *Kein Wechselkurs*, *Währung abweichend*, *Ohne
Anlageklasse*) und `?dq=missing_logo`, `?dq=two_scales`,
`?dq=implausible_quote` oder `?dq=asset_class_outside_set` erreichbar, und
für Ihren Agenten über
`GET /api/v1/securities?data_quality=…` (`holding_status=held` liefert die
Zahl der Übersicht). Fünf Befunde aus dem Hauptbuch
schließen die Zeile (Sprint 23), jeder nur, wenn sein Zähler größer als null
ist, und jeder verlinkt auf die Transaktionshistorie, gefiltert auf genau
seine Zeilen (`?dq=`, beschrieben bei der Historie): „eine Buchung, deren
Betrag nicht zu Menge × Preis, Gebühren und Steuern passt — Kontostand und
Einstand lesen daher verschiedene Beträge", „ein Kauf oder Verkauf in
Fremdwährung mit Wechselkurs, aber ohne Betrag — er bucht Menge × Preis
ohne Umrechnung aufs Konto", „ein Split, dem ein Portfolio fehlt, das
das Wertpapier hielt — dort sind die Lots geteilt, der Bestand nicht",
seit #1490 „eine Umbuchung zwischen Konten zweier Währungen — sie bewegt
einen Betrag in zwei Währungen" und, seit #1509, „eine Buchung mit Datum
nach heute — sie zählt ab ihrem Datum". Jeder
Zähler ist die Zahl der Zeilen, die der passende API-Read liefert
(`GET /api/v1/transactions/cash_mismatch`, `…/rate_only`,
`GET /api/v1/splits/incomplete`, `…/cross_currency_transfer`,
`…/dated_ahead`); sie zählen Buchungen, nicht Wertpapiere,
und werden nicht auf die gehaltenen eingeschränkt. Der Befund,
der die Zeile eröffnet, trägt das Substantiv („4 gehaltene Wertpapiere ohne
Anlageklasse"). Der Hinweis nimmt die höchste vorhandene Stufe an: Problem,
solange eine Anleihe auf zwei Skalen bepreist ist, die Kurse eines
gehaltenen Wertpapiers nicht zu seinen Buchungen passen, ein Anbieter eine
andere Währung meldet oder einer der vier Hauptbuch-Befunde außer einer
Buchung mit Datum nach heute steht, Achtung, solange ein Kurs veraltet ist,
die Anlageklasse eines gehaltenen Wertpapiers außerhalb der Liste liegt
oder eine Buchung nach heute datiert ist, sonst
Hinweis, jeweils nach den gehaltenen Zahlen.
Die Zeile erscheint nur, wenn mindestens ein Zähler größer als null ist;
saubere Bestände und ein sauberes Hauptbuch zeigen nichts (kein grünes
„alles in Ordnung"). Die Daten
der Karte **Fällig** folgen der Oberflächensprache (15.10.2026 auf
Deutsch). Es gibt bewusst keinen Aktivitäts-Feed: die forensischen Details
gehören dem Audit-Journal, und die Karte Abgeschlossene Trades zeigt, was
ein Verkauf realisiert hat, nie die Buchung selbst.

Das Widget **Tops und Flops** (FR-59, ADR-0061) beantwortet „was hat sich
bewegt, und was hieß das für mich?“ für denselben Umfang wie die Wert-Karte — die
Standard-Ansicht, sonst **Alles**. Sein Fenster — **Tag**, **Woche**,
**Monat**, **Quartal**, **YTD** oder **1J**, jeweils bis heute — ist der
Zeitraum des Dashboards (oder die Festlegung des Widgets) nach der Regel
oben: 1T ist Tag, 1W Woche, 1M Monat, 3M und 6M Quartal, YTD YTD, und 1J,
3J, 5J und Max sind 1J, ein Kalenderzeitraum sein Monat, Quartal oder Jahr;
eigene Zeitraum-Chips hat das Widget nicht mehr (Sprint 31,
ADR-0062 §5). Zwei Spalten stehen nebeneinander, wo
das Widget breit genug ist (sonst untereinander), je mit **Höchste** über
**Niedrigste**, je fünf (unter zehn teilt sich die Liste, kein Name steht in
beiden Hälften, und zwei in jedem Merkmal gleiche Wertpapiere stehen in
derselben Hälfte): **Kursrendite**, jedes heute im
Umfang gehaltene Wertpapier mit seiner Rendite in EUR aus den gespeicherten
Schlusskursen — bei **Tag** seit dem vorigen Schlusskurs jedes Wertpapiers,
höchstens 7 Tage vor seinem letzten,
die beiden Daten unter dem Namen („Do 12.11.2026 → Fr 13.11.2026“), sonst
„letzter Kurs …“, wo dieser Schlusskurs vor heute liegt — und **Beitrag**,
jede Position mit dem, was sie über das Fenster in EUR beigetragen oder
gekostet hat, gezählt wie **Beitrag je Position** in Vermögen, eine im
Fenster verkaufte Position eingeschlossen und als **verkauft** markiert.
Unter jeder Liste steht, was keine Zahl hat: „2 ohne Kursrendite: 1 ohne
Kurs zu Beginn, 1 ohne Wechselkurs“, „1 Position an keinem Tag des
Zeitraums bewertet“ und „1 Position ohne Beitrag im Zeitraum“ (bei **Tag**
„an ihrem Tag“): Ein Beitrag von genau 0,00, etwa der eines Fonds
ohne gespeicherten Kurs, der an jedem Tag zu seinem Handelspreis bewertet
ist, steht in keiner Hälfte, sonst füllen solche Fonds die **Niedrigsten**;
nichts wird mit einer Null gerankt, die es nicht hat. Eine Position, die an
manchen Tagen des Fensters keinen Preis hatte, zählt an diesen Tagen null,
wie in Vermögen, und bleibt gerankt, mit der Marke „3 Tage mit 0 bewertet“ —
ein Gewinn aus solchen Tagen kann unter **Höchste** stehen, markiert.
Das ⓘ nennt Ansicht, Fenster und Daten und die Methode. Der Schalter
**Kursrendite · Beitrag** steht im Kopf des Widgets, und jede Zeile beider
Ranglisten trägt einen Balken, um null zentriert, so skaliert, dass die
größte gelistete Zahl 45 % füllt; in S zeigt das Widget die zwei höchsten
und die zwei niedrigsten Kursrenditen mit ihren Balken. Jeder Name öffnet
sein Wertpapier; **In Vermögen →** öffnet
Vermögen mit dem Fenster des Beitrags als benutzerdefiniertem Zeitraum
(`/portfolio?from=…&to=…`), in der Ansicht, die Vermögen zuletzt zeigte:
der Link ändert sie nicht. Ist diese Ansicht nicht die der Karte, nennt ein
Satz im ⓘ beide („Vermögen ist gerade auf die Ansicht „…“
eingegrenzt; diese Karte zeigt „Alles“.“), wie der Hinweis unter der
Vermögenskarte. In der kompakten Form zeigt ein Schalter **Höchste** oder
**Niedrigste**, die Kursrenditen über den Beiträgen. Im Privatsphäre-Modus ist jeder Beitrag verborgen,
Vorzeichenfarbe, Reihenfolge und Balken bleiben; die Prozente bleiben. Die
Karte lädt im Hintergrund, mit ihrem Platzhalter, solange sie lädt; eine
Ansicht ohne Bestände behält die Leiste und sagt „Keine Bestände in dieser
Ansicht.“. Ihr Agent liest dieselben Ranglisten über
[API und MCP](integration/api-and-mcp.html#tops-und-flops-je-kalenderfenster-adr-0061)
(`GET /api/v1/views/:view_id/movers`, `GET /api/v1/movers`,
`portfolixir.views.movers`); die Zahlen der Karte sind deren Zahlen für
dasselbe Fenster. Eine Rangliste ordnet Zahlen; sie sagt nicht, was zu
kaufen oder zu verkaufen ist.

[![Die Übersicht: die Wert-Karte, die Kennzahlenleiste, die Karte Abgeschlossene Trades mit vier Rundläufen, die Ziel-Abweichungen, die fälligen Termine und die Datenqualitätszeile](../screenshots/dashboard.png)](../screenshots/dashboard.png)

*Die Übersicht auf dem synthetischen Demo-Datensatz. Jeder Screenshot in
diesem Handbuch stammt aus diesem Datensatz (`priv/demo`), nie von einer
echten Instanz.*

## Vermögens-Seite

Der Eintrag **Vermögen** in der Navigation öffnet die Vermögensübersicht,
organisiert in Tabs (ADR-0022): **Bestände** (Wert, Performance, Positionen,
Datenqualität, Cash), **Allokation & Ziele** (Sunburst und Drift-Tabelle) und **Cashflow**
(der Bericht über erhaltene Dividenden und Zinsen); es folgen **Snapshots**,
**Steuern**, **Risiko** und **Prognosen**, jeder in einem eigenen Abschnitt
unten beschrieben. Der Bestände-Tab beginnt
mit dem **Kennzahlen-Band in zwei Ebenen** (Issue #797): drei Leitkennzahlen
in voller Größe — der Gesamtwert inklusive Cash mit seiner Zusammensetzung
aus Wertpapieren und Cash, die TTWROR mit dem absoluten Ergebnis des
Zeitraums und der geldgewichtete **IRR** mit seiner Basiszeile — über vier
Nebenkennzahlen in halber Höhe: Wertpapierwert, Cashquote mit dem
Cash-Betrag, Anfangswert mit den Nettoflüssen und Vermögens-Multiplikator.
Die Währung steht als kleines Suffix hinter den Ziffern, sodass keine Zahl
umbricht. Die Renditen gelten für einen wählbaren Zeitraum (laufendes Jahr,
ein/drei/fünf Jahre oder seit der ersten Transaktion; ein Jahr ist die
Voreinstellung) mit dem kumulativen Performance-Chart. Der Tab „Allokation &
Ziele" wiederholt das Band nicht: er trägt eine Zeile — Gesamt, Cashquote,
TTWROR — mit Link zurück zu Bestände. Unter den Nebenkennzahlen stehen das
**eingesetzte Kapital** — immer zwei beschriftete Zahlen, der Wert zum Periodenbeginn und
die externen Nettoflüsse (Einzahlungen minus Entnahmen, Einlieferungen zum
Transaktionswert), nie eine zusammengelegte Zahl — und der
**Vermögens-Multiplikator**: Endwert ÷ eingesetztes Kapital, das ehrliche
„was aus dem eingezahlten Geld geworden ist". Bei eingesetztem Kapital von
null oder darunter zeigt der Multiplikator `n/a` — nie einen negativen
Multiplikator. Für Zeiträume unter einem Jahr trägt die geldgewichtete
Kennzahl das Label **MWR** und zeigt die Periodenzahl statt einer
annualisierten, die ein kurzes Fenster aufblähen würde (ADR-0034).

**Positionen** (Issue #814) listet die Bestandsprojektion, die diese Instanz
über die API ausliefert — eine Zeile je Depot und Wertpapier, bewertet zum
neueren aus zuletzt gespeichertem Kurs und letztem eigenen Buchungspreis, wie
die Zeile unter der Überschrift sagt (Issue #1332; #1508) — mit
einer **Spalten**-Auswahl über die Felder
genau dieser Projektion: neben den Vorgaben Depot, Wertpapier und Stückzahl
ISIN, WKN, Währung, durchschnittlicher Einstand, letzter Preis, Marktwert und
das unrealisierte Ergebnis in Geld und Prozent. Die Zeilen folgen dem
Geltungsbereich der Seite, wie jede Zahl auf ihr (Issue #1124): unter
**Alles** sind es die Bestände aller Portfolios, unter einer Ansicht die
Positionen, die diese Ansicht hält — eine Position, die die Summen und die
Hinweise zählen, ist hier eine Zeile. Es sind dieselben Felder, die
ein Agent über `fields=` der Bestands-API auswählt, aus derselben Projektion
gelesen — mit den Trennzeichen Ihrer Sprache und mit der Währung der Zeile
hinter jedem Geldbetrag, damit ein Marktwert seine Währung nennt, auch wenn
die Spalte Währung abgeschaltet ist. Die Zahlen lesen sich wie im Rest der
App (Issue #1125): Marktwert und G&V als Geldbetrag mit zwei Stellen
(„2.569,68 EUR“), die G&V mit Vorzeichen und in ihrer Gewinn- oder
Verlustfarbe; Ø Kosten und letzter Kurs, wie die Historie einen gespeicherten
Preis zeigt, jede Stelle bis zu vier Nachkommastellen („128,4838 EUR“, ein
Durchschnitt von 100 ÷ 3 als „33,3333“); die Stückzahl mit ihren eigenen
Stellen. API und MCP liefern jede Stelle. Eine Position, die zum letzten
Handelspreis bewertet ist, zeigt diesen Preis mit „Handelspreis · Datum“
darunter, ihren Marktwert und ihre G&V; eine Position ganz ohne Preis liest
„kein Preis · nicht in der Summe“, eine mit Preis, aber ohne Wechselkurs
zur Basiswährung unter ihrem Marktwert „ohne Wechselkurs · nicht in der
Summe“. Der **Marktwert** steht in der
Basiswährung des Portfolios, die Zahl, die die Summe zählt — eine
USD-Position zum zuletzt gespeicherten Kurs umgerechnet —, damit die Zeilen
die Summe darüber ergeben; Preis, Ø Kosten und G&V bleiben in der Währung
des Wertpapiers, jeweils mit ihrem Zusatz. Die Auswahl liegt im Browser und
übersteht ein Neuladen; alle Haken zu entfernen fällt auf die Vorgaben
zurück. Die Auswahl steht über der Tabelle und erscheint nur, wenn es eine
Tabelle zu konfigurieren gibt. Auf dem Telefon (unter 560 px) stehen die
Positionen statt der Tabelle als zweizeilige Einträge da: der Name des
Wertpapiers über seinem Depot, rechts die Stückzahl („18 Stück“), sodass
nichts seitlich gewischt werden muss; die Einträge zeigen die Vorgabefelder,
und die **Spalten**-Auswahl ist dort ausgeblendet, weil sie nichts ändern
würde. Tragen zwei verschiedene Wertpapiere denselben Namen — etwa ein
Duplikat, das auf eine Zusammenführung wartet —, zeigt jede Zeile hinter dem
Namen in kleinerer, gedämpfter Schrift, was sie unterscheidet: die ISIN, wo
beide eine haben und sie sich unterscheiden, sonst ebenso die WKN, sonst die
Nummer des Datensatzes („Nr. 42“). Das gilt in einem Depot wie über zwei
Depots hinweg, denn zwei Depotnamen können gleich aussehen, und die Spalte
Depot lässt sich abschalten. Ein Name, der nur einmal vorkommt, bleibt ohne
Zusatz, ebenso ein Wertpapier, das in zwei Depots liegt. Dieselbe Regel
kennzeichnet einen Zwilling in der Transaktionshistorie (in der Tabelle und
in ihren Zeilen auf dem Telefon, entschieden über die ganze Historie, sodass
ein Filter keinen Zusatz hinzufügt oder entfernt), unter Cashflow →
abgeschlossene Trades, in den Positionszeilen der Allokation und in den
flachen Positionen sowie in der Karte „Abgeschlossene Trades“ der Übersicht
(#1155).

Neben den festen Buttons verkettet ein Jahres-Dropdown jedes einzelne
Kalenderjahr mit Daten, und ein Von/Bis-Datumsbereich verkettet eine eigene
Spanne — beides sind reine Neuverkettungen der bereits berechneten Reihe,
ehrlich auf die vorhandene Historie begrenzt (ein rückwärts gerichteter Bereich
wird mit kurzem Hinweis abgelehnt).
Auf dem Tab **Allokation & Ziele** zeigt der **Allokations-Sunburst** die Klassifizierung als
konzentrische Ringe — der innere Ring sind die obersten Kategorien, jeder äußere
Ring bricht eine Ebene weiter herunter mit in ihren Eltern verschachtelten
Unterkategorie-Bögen, und der **äußerste Ring zeigt die einzelnen Positionen** als
schattierte Bögen in der Farbe ihrer Kategorie (der Portfolio-Performance-Stil) —
mit einem grauen Segment für nicht zugeordnete Bestände. Kategorien ohne
gewählte Farbe erhalten automatisch unterscheidbare Palettenfarben, sodass
auch ein ungestylter Baum lesbar bleibt. Wie bei PP tragen die
Segmente keinen Text im Chart: die **Mitte** des Charts trägt den Bezugswert
(die allokierte Summe) oder, beim Überfahren oder Antippen, Name, Wert und
Ist-Anteil gegen Soll des berührten Segments — der Tooltip des
Touch-Geräts — während ein Zeiger zusätzlich einen **sofortigen, eigenen
Tooltip** erhält, der ihm folgt (keine Browser-Hover-Verzögerung). Die
Legende zeigt zu jedem Anteil seinen Wert, und die Basiszeile des Charts
nennt den Plan, die Σ seiner obersten Soll-Ebene, die Ansicht und den
Stichtag. Die Drift-Tabelle darunter sitzt hinter dem Aufklappen **Daten als
Tabelle**, das jedes Chart trägt. Mit
deaktiviertem JavaScript fallen die Segmente auf den nativen Browser-Tooltip
zurück. Der Chart skaliert auf die verfügbare Breite. Wähle einen beliebigen
Klassifizierungsbaum aus dem Selektor. Die Drift-Tabelle darunter listet jede
Kategorie in Baumreihenfolge mit **eingerückten Unterkategorien** unter ihren
Eltern und vergleicht das aufgerollte Ist-Gewicht mit dem gespeicherten Ziel,
wobei die Drift in der Basiswährung neu ausgewiesen wird. Der Baum startet eingeklappt auf der obersten Ebene; jede Zeile mit Kindern
trägt einen **Aufklapp-Pfeil (▸)** — die ganze Namenszelle ist klickbar —, der
ihre direkten Kinder zeigt — Unterkategorien wie Positionen (auch der graue
Eimer *Nicht zugeordnet* klappt so in seine Wertpapiere auf) —, und ein
einzelner Umschalter **Alles aus-/einklappen** über der Tabelle öffnet oder
faltet den ganzen Baum bis zur Einzelposition. Daneben stehen die
**Abweichungs-Chips** — *Abweichung ab ≥ 1 pp / ≥ 2 pp / ≥ 5 pp*: Ein Klick
verengt die Tabelle auf die Kategorien, die tatsächlich um mindestens so viel
abweichen — in beide Richtungen —, ein erneuter Klick auf den aktiven Chip hebt
die Auswahl wieder auf. Drei Dinge sind wissenswert. Die Stufe 5 pp ist
dieselbe Schwelle, die die Aufmerksamkeitsliste des Dashboards verwendet;
Warnungen und Tabelle sind sich also einig, was Aufmerksamkeit braucht. Eine
gefilterte Tabelle ist **flach** — eine erhaltene Kategorie erscheint auch
dann, wenn ihr Elternteil unter der Schwelle liegt und damit fehlt — und sie
behält immer die Zeilen *Cash* und *Nicht zugeordnet*; die Zeile über der
Tabelle sagt das zusammen mit „wie viele von wie vielen Kategorien" an.
Schließlich steht die Schwelle in der URL (`?drift=5`), ein gemerkter oder
geteilter Link öffnet also wieder dieselbe gefilterte Ansicht; es ist derselbe
Filter, den API und MCP als `min_drift=` anbieten (dort ein Gewichtsanteil:
5 pp sind `min_drift=0.05`).

Worauf sich die Prozentpunkte beziehen, ist wichtig, wenn ein Plan bewusst
nicht auf 100 % summiert: Die Chips nutzen **dieselbe Drift** wie die
Drift-Spalte und die Aufmerksamkeitsliste des Dashboards — und die wird nach
ADR-0040 gegen den auf den zugeordneten Anteil normierten Plan gemessen, nicht
gegen die rohe Soll-Spalte. Bei einem Plan mit 83 % Summe ist eine Kategorie
mit 21,2 % Ist gegen 55 % gespeichertes Soll also 45 pp entfernt, nicht 34 —
und Chips, Drift-Spalte, Dashboard und `min_drift=` sind sich über diese Zahl
einig. Die Grundlagenzeile sagt das dort, wo die Zahl gelesen wird: Hinter der
Σ der obersten Ebene steht **„— Abweichung gegen den verteilten Anteil"**,
sobald der Plan weniger als 100 % verteilt, und die Σ steht nur dann in der
Warnfarbe, wenn der Plan **mehr** als 100 % verteilt — ein Plan mit bewusstem
Rest ist kein Fehler (Issue #875). Das ⓘ der Drift-Spalte sagt es ebenfalls und
rechnet eine Zahl vor: In einem Plan, der 80 % verteilt, zählen 40 % Soll als
50 % (Issue #911). Ein Umschalter **Baum |
Positionen** — ein Segment-Schalter, dessen aktive Option gefüllt ist —
tauscht die Hierarchie gegen eine flache Rebalancing-Arbeitsliste:
eine Zeile je Wertpapier (inkl. Cash) mit der Kategorie als Kontext,
standardmäßig nach vorzeichenbehafteter Drift sortiert (stärkstes Übergewicht
zuerst, stärkstes Untergewicht zuletzt) und über die Spaltenköpfe (Wert, Drift
oder Kategorie) umsortierbar. Unter der Drift jeder Zeile steht ihr
Rebalancing-Hinweis, in einer Zelle, die am rechten Rand der Tabelle angeheftet
bleibt, wenn die Liste auf einem schmalen Bildschirm seitlich scrollt (Issue
#911). Die Kategorie der Cash-Zeile lautet „—": Cash hat
ein eigenes Soll und ist nie „Nicht zugeordnet". Eine Kategorie mit direkt zugeordneten Wertpapieren klappt in
ihre Wertpapiere auf — jedes mit Wert, Gewicht, seinem Anteil an der
Kategorie-Drift und einem reinen **Anzeige-Rebalancing-Hinweis**: die indikative
Stückzahl, die zum Bewertungskurs zu verkaufen (positive Drift) oder zu kaufen
(negative) wäre, um die Lücke zu schließen (ADR-0023). Ein Hinweis, der auf
zwei Stellen gerundet null Stück ergibt, wird nicht gezeigt; die Drift
bleibt. Der Hinweis modelliert
keine Gebühren oder Steuern, und hinter ihm steht bewusst kein Order-Knopf —
das Handeln bleibt vollständig manuell.

**Positions-Ziele erscheinen im Plan (ADR-0030 Schritt 2a).** Trägt der aktive
Plan Soll-Gewichte je Position, zeigt jede solche Positions-Zeile ihr eigenes
Ziel und ihre eigene Drift (Ist-Gewicht minus ihr Ziel) — und eine Position
mit gesetztem Soll, aber **noch ohne Bestand**, erscheint
trotzdem: mit IST 0, dem Marker *ohne Bestand* (in einer benannten Ansicht
*ohne Bestand in dieser Ansicht*, denn die Ansicht sagt nichts über das ganze
Depot), der vollen Untergewichts-Drift und einem Kauf-Hinweis zum letzten
gespeicherten Kurs — der Tooltip des Hinweises nennt das Kursdatum, zu dem er
gepreist ist. Ganz ohne Kurs erklärt ein Chip *kein Kurs* den fehlenden
Stück-Hinweis (Kurs hinterlegen, um einen zu bekommen). „Im Bestand" heißt:
die Position wird überhaupt gehalten — ein gehaltenes Wertpapier, dessen Preis
sich nicht ermitteln lässt, behält seine Datenqualitäts-Hinweise und wird nie
als *ohne Bestand* umetikettiert. Ausgeblendet wird eine Positions-Zeile nur,
wenn ihr Soll 0 oder nicht gesetzt ist **und** ihr Bestand null ist. Die
Ziel-Spalte der Kategorie zeigt dann das **effektive** Ziel — die Summe ihrer
Positions-Ziele (Positionen sind die Quelle der Wahrheit); weicht das
gespeicherte Kategorien-Gewicht ab oder ist ein Positions-Ziel veraltet (sein
Wertpapier wurde verschoben oder die Zuordnung entfernt), nennt eine
**Datennotiz über der Tabelle** den Befund und die betroffenen Kategorien
(Issue #719 — Befunde erscheinen als Notizen, nie als Pillen in Datenzellen;
ein Konflikt mit Schweregrad Problem, ein veraltetes Ziel mit Achtung), und
die betroffene Positions-Zeile selbst trägt einen Chip *veraltetes Soll*. Ein gehaltenes, aber nicht
zugeordnetes Wertpapier mit einem (veralteten) Positions-Ziel zeigt dieses
Ziel auch an seiner Zeile im Bereich *Nicht zugeordnet*. Trägt keine
Top-Level-Kategorie ein Ziel, wohl aber tiefere Kategorien, ergänzt die
Σ-Kopfzeile die Summe der tieferen Ziele („Ziele tiefer im Baum") statt ein
nacktes 0 % zu zeigen. Der Cash-Abschnitt
listet den Saldo jedes Kontos nur lesend und verlinkt auf **Konten & Depots**:
dort zeigt jede Geldkonto-Zeile ihren Saldo mit dem Datum seiner letzten
Buchung (*letzte Buchung 31.03.2026*: der Saldo ist der heutige, das Datum
sagt, wann eine Buchung ihn zuletzt bewegt hat, #1085) und öffnet einen
kleinen Dialog **Saldo setzen**, in dem das Konto bereits gewählt ist — den
Saldo eingeben, den die Bank zeigt, und der Snapshot wird ohne Buchung
einzelner Transaktionen erfasst.

**Die Seite ist auf eine Ansicht eingegrenzt (ADR-0024).** Die Kopf-Summen und
der Cash-Abschnitt folgen der **aktiven Ansicht über alle Portfolios hinweg** —
**Alles** (englisch *Everything*) ist die eingebaute Voreinstellung und zeigt
jede Position, jedes Konto genau einmal gezählt. Wähle eine Ansicht im
**Sicht-Umschalter** oben auf der Seite — sein Link **Ansichten** (Issue
#720: umbenannt von „Verwalten…", die Auslassungspunkte entfallen, weil er
navigiert statt einen Dialog zu öffnen) öffnet die
Ansichten-Seite, auf der Ansichten und ihre Buckets bearbeitet werden. Diese
Seite liest sich listenorientiert: jede Ansichten-Zeile sagt, was sie tut
(ihre Ein-/Ausschluss-Buckets als Chips) und was sie umfasst (Summe,
Positionen und Konten im Geltungsbereich), die eingebaute Zeile **Alles**
ist als Standard markiert; jede Bucket-Zeile trägt ihre Farbe und ihre
Verwendung (die Konten, auf denen sie Standard ist, die erbenden
Positionen, die direkt getaggten Positionen). Zeilenaktionen sitzen im
Zeilenmenü, die Anlegen-Formulare öffnen sich über **+**, die Zwei-Schritte-
Erklärung ist das ⓘ an jeder Überschrift, und Standard-Buckets werden an der
Kontozeile von Konten & Depots gesetzt, auf die die Basiszeile des
Bucket-Abschnitts verlinkt.
**Als Standard festlegen** merkt sich
die Wahl serverseitig, sodass Vermögensseite und Übersicht mit dieser Ansicht
öffnen, solange keine andere ausdrücklich gewählt ist (eine ausdrückliche
Wahl — auch von „Alles" — gewinnt immer). Eine Ansicht, eine Benchmark oder
eine Sprache, die mit einem Link von einer anderen Website kommt, gilt für die
Seite, die dieser Link öffnet, und wird nicht gemerkt (E25): Nur eine Wahl auf
der Instanz selbst oder eine in die Adresszeile getippte ändert, was die
nächste Seite zeigt. Über einfaches HTTP unter einem LAN-Namen oder einer
LAN-Adresse, wo der Browser nicht sagt, woher eine Anfrage kommt, merkt sich
die Instanz nur eine Wahl auf ihren eigenen Seiten, und eine getippte gilt für
diese Seite (H41). Die eigenen Links dieser Seite (Sprachwechsel, Reiter)
geben die fremde Ansicht nicht weiter, und eine Anmeldung dazwischen entfernt
Ansicht, Benchmark und Sprache aus der Adresse, zu der sie zurückführt. Teilen sich die Buckets der aktiven
Ansicht ein Konto, erinnert ein Badge neben der Summe — *Überlappende Buckets –
Konten nur einmal gezählt* — daran, dass sich Werte je Bucket überschneiden und
nicht summiert werden dürfen; die Summe selbst ist bereits dedupliziert.
Ansicht-bezogene Performance-Reihen tragen das Label *Zusammensetzung per
heute*: die aktuelle Bucket-Zuordnung der Ansicht gilt rückwirkend für die
gesamte Historie, und Bucket-Änderungen stehen im Audit-Journal. Nach der
einmaligen ADR-0024-Migration, die aus jedem Portfolio einen Bucket und eine
gleichnamige Ansicht gemacht hat, zeigt die Seite einen **schließbaren
Hinweis** mit den angelegten Ansichten; das Schließen wird gemerkt. (Leere
Datenbank migriert und Daten erst danach eingespielt? Einmal
`mix portfolixir.seed_scope_buckets` ausführen, um die fehlenden
Bucket/Ansicht-Paare anzulegen — der Befehl ist idempotent.) Die
Standard-Ansicht ist auch über die API (`GET`/`PUT
/api/v1/settings/default_view`) und die MCP-Tools
`portfolixir.settings.get_default_view` / `set_default_view` les- und setzbar.
Durchgearbeitete Klick-für-Klick-Setups (Haushalts-Aufteilung,
Strategie-Ansichten, PP-Migrationsgewohnheiten) stehen im Leitfaden
[Buckets & Ansichten](guides/buckets-and-views.html).

**Die SOLL-Seite folgt der aktiven Sicht (ADR-0020).** Die Spalten Ziel, Drift
und *Σ target top level* der Drift-Tabelle spiegeln den **Plan der aktiven
Sicht** für die gewählte Klassifizierung wider — IST und SOLL bewegen sich immer
zusammen. Beim Wechsel des **Sicht-Umschalters** oben auf der Seite springen
beide Seiten gleichzeitig auf den Plan dieser Sicht, sodass nie zwei Pläne zu
einer Σ über 100 % oder einer Geisterzeile vermischt werden. Die eingebaute
Ansicht **Alles** (früher *Total*) liest den portfolioweiten Plan ohne Ansicht. Ein dezenter Punkt auf einem
Sicht-Chip markiert die Sichten, die bereits einen Plan für die aktuelle
Klassifizierung tragen, sodass gesteuerte und reine IST-Sichten auf einen
Blick unterscheidbar sind.

**Kein Plan für die aktive Ansicht?** Hat die aktive Ansicht keinen Plan für die
gewählte Klassifizierung, bleibt die Allokation **nur IST**: Sunburst und die
Spalten Wert/Ist zeigen weiter die tatsächliche Aufteilung, aber es gibt keine
Spalten Ziel, Drift oder Σ. An ihrer Stelle erklärt ein Hinweis — *Kein Soll-Plan
für diese Ansicht* — die leere SOLL-Seite und **verlinkt direkt in den
Klassifizierungs-Plan-Editor, mit dieser Ansicht und Klassifizierung bereits
vorausgewählt** (`/classifications/<id>?view=<Ansicht>`, der eigene Parameter
des Ansichten-Umschalters), sodass sich der Plan anlegen lässt, ohne beides
erneut zu wählen.
Auch das Ziel der Cash-Zeile stammt aus dem Cash-Ziel des Plans der aktiven Ansicht
(oder zeigt einen Strich, wenn keines gesetzt ist).

Die Seite zeichnet sich sofort und berechnet ihre Zahlen **asynchron**; jeder
Abschnitt füllt sich, sobald seine Daten bereit sind. Der teure tägliche
Performance-Lauf läuft einmal und wird auf der Seite zwischengespeichert — ein
Zeitraumwechsel verkettet die zwischengespeicherte Reihe neu, sodass die
Zeitraumauswahl sofort reagiert. Die Zeitraum-Tokens (YTD, 1J, 3J, 5J, Max)
und der %/Wert-Umschalter sind segmentierte Controls; ein Von/Bis-Zeitraum
(ISO-Daten, `YYYY-MM-DD`) und die durchlaufenen Kalenderjahre liegen hinter
dem Bedienelement **Benutzerdefinierter Zeitraum …** daneben. Es öffnet ein
kleines Popover am Bedienelement selbst (Issue #801): das Von/Bis-Paar in
einer Zeile, je ein Chip pro Jahr mit Daten, **Abbrechen** und **Anwenden**
— die Abschnittsüberschrift und der Chart bleiben, wo sie sind. Ein
Jahres-Chip wendet beim Klick an; Esc oder Abbrechen schließt das Popover und
gibt den Fokus an das Bedienelement zurück. Das Von/Bis-Paar ist beschriftet
und validiert als Zeitraum (Issue #721): eine verdrehte oder unlesbare
Eingabe wird mit der Meldung am korrigierbaren Feld abgelehnt, und das
Popover bleibt offen, bis sie korrigiert ist; ein angewendeter Zeitraum oder
ein Jahr schließt es und zeigt sich als aktiver Chip mit den aufgelösten
Daten (oder dem Jahr) in der Zeitraumauswahl — das Bedienelement beantwortet
immer „was sehe ich gerade". Der Custom-Zeitraum des Wertpapier-Detailcharts
verhält sich genauso. Der gewählte Zeitraum steht in der Adresse der Seite
(Issue #1432): `period=` für ein Token, `year=` für ein Kalenderjahr, `from=`
und `to=` für einen eigenen Zeitraum. So behalten ihn der Datenschutz- und der
Sprachschalter, ein Ansichts-Chip, die Reiter Bestände und Allokation & Ziele,
die Links des gestapelten Charts und ein Neuladen, und ein weitergegebener
Link öffnet ihn. Ein Zeitraum in der Adresse, der keiner ist oder außerhalb
der durchlaufenen Historie liegt (ein Jahr ohne Daten, ein Zeitraum vor der
ersten Buchung), öffnet bei 1J, und eine Zeile sagt das. Ihre letzte Wahl
merkt sich außerdem dieser Browser, nie der Server, sodass die Rückkehr zum
Vermögen über die Seitenleiste sie wieder öffnet; wo der Browser nichts
aufbewahrt, öffnet das Vermögen bei 1J. Der Chart wird auf
eine begrenzte Punktzahl
heruntergerechnet, sodass ein Jahrzehnt täglicher Historie im Browser leicht
bleibt. Die Aufklappung **Daten als Tabelle** unter dem Chart enthält
zusammenfassende Zeilen — eine je Jahr, bei Zeiträumen bis zu einem Jahr je
Monat — mit Start- und Endwert, der TTWROR des Abschnitts und seinen
externen Nettoflüssen, statt eines täglichen Dumps. Jede Zeile beginnt beim
Schlusswert des Tages vor ihr, die erste Zeile beginnt also beim Betrag der
Karte *Anfangswert* (seit Sprint 35, Issue #1516): Eine Einzahlung am
ersten Tag des Zeitraums erscheint einmal, unter den Nettoflüssen der
ersten Zeile, und nicht zusätzlich in ihrem Startwert. Geld und Prozente
folgen der gewählten Sprache (Deutsch `1.234.567,89`,
Englisch `1,234,567.89`; Geld immer mit zwei Nachkommastellen).

Ein **Datenqualitäts-Panel** erscheint über dem Chart, wenn etwas die Zahlen
sonst still verzerren würde: Positionen, die mit ihrem letzten Handelspreis
bewertet werden, weil noch kein Kurs existiert, Positionen ganz ohne Preis (aus
den Summen ausgenommen, namentlich gelistet), Positionen mit bekanntem Preis,
aber ohne Wechselkurs zur Basiswährung (aus den Summen ausgenommen; mit ihrem
nativen Preis gelistet, damit sichtbar ist, was eine Kurssynchronisierung
einbringen würde), Wertpapiere mit **negativer** abgeleiteter Bestandsmenge —
für einen echten Bestand unmöglich, meist Import-Altlasten aus einer nicht
modellierten Kapitalmaßnahme — je Depot gelistet mit der Gesamtmenge des
Wertpapiers über alle Depots und verlinkt auf die Transaktionen des
Wertpapiers, damit sich die Historie reparieren lässt (nichts wird
automatisch repariert; der Split-Assistent bleibt die einzige geführte
Reparatur), Buchungen mit unplausiblen Daten (vor 1970), die
stattdessen am ersten plausiblen Tag angewendet wurden, sowie Anleihen, die
**auf zwei Skalen bepreist** sind — Kurse um 100 neben gebuchten
Stückpreisen um 1, sodass sie hundertfach zu hoch zählen, jede verlinkt auf
ihre Transaktionen; und in einem eigenen Hinweis Kurse um 1 neben gebuchten
Stückpreisen um 100, sodass sie hundertfach zu niedrig zählen, jede
verlinkt auf ihre Kurse (siehe *Anleihen* unter Wertpapiere); und
Positionen, deren Kurse nicht zu ihren eigenen Buchungen passen — der Kurs
am Tag einer Buchung unter der Hälfte oder über dem Doppelten ihres Preises
je Stück —, jede mit dieser Buchung und dem Kurs ihres Tages genannt,
„Wrenfield Gardens AG (Kauf 12.05.2026 zu 48,2 EUR · Kurs 12.05.2026: 4,87
EUR, das 0,10-Fache)“, und auf ihre Kurse verlinkt (siehe *Ein Kurs, der
nicht zu den Buchungen passt* unter Kurse und Charts). Eine dort ohne
Anlageklasse genannte Anleihe — durch ihre Fälligkeit oder ihren Kupon unter
den Wächter gekommen — ist mit *ohne Anlageklasse* markiert. Jeder Befund
ist eine Notiz in seiner eigenen Stufe — Hinweis für den
Handelspreis-Rückfall, Achtung für ausgenommene und veraltete Positionen,
Problem für negative Bestände, für zwei Skalen und für Kurse, die nicht zu
ihren Buchungen passen — und trägt sein Mittel in der Notiz: das Bedienelement
**Wechselkurse synchronisieren** steht im Befund zum fehlenden Wechselkurs,
und ein Verrechnungskonto, das mangels Kurs ausgenommen ist, wird mit seinem
Saldo in der eigenen Währung genannt — „USD Settlement (1.850,00 USD)“ — und
ist auch in der Cash-Tabelle mit *kein Wechselkurs* markiert. Positionen mit
negativer Menge sind zusätzlich überall dort mit einem Chip „negative
Menge" markiert, wo sie auftauchen: in der Allokationstabelle, im
Klassifikationsbaum und im Bestände-Tab des Wertpapiers.

## Performance (TTWROR)

Portfolixir meldet die **echte zeitgewichtete Rendite** so, wie es Portfolio
Performance tut: das Portfolio wird ab der ersten Transaktion jeden Tag bewertet,
ein- oder ausgezahltes Geld (Einzahlungen, Entnahmen, Lieferungen und
Saldo-Snapshot-Sprünge), wird neutralisiert, und die täglichen Renditen werden
verkettet. Das Ergebnis misst, wie gut die **Investitionen** abgeschnitten haben,
unabhängig davon, wann Geld bewegt wurde — Dividenden, Zinsen, Gebühren und
Steuern zählen als Teil der Rendite.

**Positionen ohne Kurshistorie** werden mit ihrem eigenen letzten Handelspreis
bewertet (derselbe Rückfall, den die Datenqualitäts-Karte auflistet). Eine
solche Position liegt zwischen zwei Trades flach, und an dem Tag, an dem ein
neuer Trade einen anderen Preis setzt, würde die gesamte bereits gehaltene
Stückzahl in einem Schritt neu bewertet. Dieser Schritt ist ein Wechsel der
Bewertungsbasis, keine Marktbewegung, und wird deshalb genauso neutralisiert
wie eine Einzahlung — sonst verketten sich diese Sprünge zu einem Prozentsatz,
den kein Markt je hergegeben hat. Was weiter zählt: der **Verkauf**. Ein Verkauf
macht die Position zu echtem Geld, deshalb bleibt sein Gewinn gegenüber dem
Preis, zu dem die Position geführt wurde, in der Rendite und wird nie
verschluckt. Alles andere, was der Tag neu bewertet — die weiter gehaltene, die
gekaufte, die ausgelieferte Stückzahl — ist Basis. Das gilt für eine Position
**ganz ohne Kurs**. Sobald ein Kurs vorliegt, ist die Position gemessen: spätere
Lücken in der Kursreihe sind nur Lücken, und die Trades darin zählen wieder als
Rendite. Der **erste** Kurs zu einer bis dahin kurslosen Position ist selbst ein
Basis-Schritt und kein Tagessprung — sonst meldete eine Kurshistorie, die nur
die jüngste Zeit abdeckt, den über Jahre aufgelaufenen Versatz als Rendite eines
einzigen Tages. Wert, Netto-Zahlungsströme und
der €-Gewinn neben dem Prozentwert bleiben unberührt — sie melden das Geld
weiterhin so, wie es gebucht wurde. Ein rein handelspreisbewertetes Portfolio
kann daher einen deutlichen €-Gewinn neben einer TTWROR nahe null zeigen.

Daneben zeigt Portfolixir die **geldgewichtete Rendite (IRR)** — die einzelne
annualisierte Rate, die die datierten Einzahlungen, Auszahlungen und den Endwert
des Zeitraums auf null abzinst, die Zahl, die Portfolio Performance neben TTWROR
zeigt. Wo TTWROR das Timing der Geldflüsse ignoriert, spiegelt der IRR es wider,
sodass die beiden unterschiedlich ausfallen, wenn Geld zu guten oder schlechten
Zeitpunkten bewegt wurde. Der IRR zeigt `—`, wenn es keine Rate zu berechnen gibt
(keine Flüsse beider Vorzeichen oder der Solver konvergiert nicht).

Weil eine Max-Zeitraum-TTWROR in den Tausenden *kein* Vermögens-Multiplikator
ist (sie sagt, was aus einer Einheit vom ersten Tag geworden wäre, nicht, was
das tatsächliche Geld getan hat), trägt dieselbe Auswertung auch die
geldgewichteten Begleiter
([ADR-0034](/decisions/0034-money-weighted-metrics.html)): das **eingesetzte
Kapital** (Wert zum Periodenbeginn plus externe Nettoflüsse), den
**Vermögens-Multiplikator** (Endwert ÷ eingesetztes Kapital; `n/a` bei
eingesetztem Kapital von null oder darunter — nie ein negativer
Multiplikator) und die **Perioden-MWR**, die nicht annualisierte Form des
IRR, die kurze Fenster anzeigen. Genau vier Buchungsarten zählen als externe
Flüsse — Einzahlung, Entnahme, Ein- und Auslieferung (zum vollen
Transaktionswert) — plus der Sprung einer Saldo-Anpassung; alles andere
(Dividenden, Zinsen, Gebühren, Steuern, Käufe/Verkäufe, interne
Überträge) ist Performance, kein Fluss. Fremdwährungsflüsse werden zum
gespeicherten Kurs des Flussdatums über den EUR-Hub umgerechnet; das
Ergebnis ist die Rendite des EUR-Anlegers inklusive Währungseffekt. Die
API-Antwort und beide Performance-MCP-Tools liefern `invested_capital`,
`wealth_multiple` und `mwr` als Decimal-Strings neben `ttwror` und `irr`.

Die Performance wird auf der Vermögensseite gezeigt und ist je Zeitraum
verfügbar — laufendes Jahr, ein, drei oder fünf Jahre, seit der ersten
Transaktion, ein einzelnes Kalenderjahr (`year=YYYY`) oder ein eigener
`from`/`to`-Datumsbereich — über die API
(`GET /api/v1/portfolios/:id/performance`) und das
MCP-Tool `portfolixir.portfolios.performance`, optional mit der vollständigen
täglichen Bewertungsreihe zum Charting. Die Methode und ihre Abwägungen sind in
[ADR-0010](/decisions/0010-ttwror-performance-series.html) festgehalten.

### Während eine Kurve neu berechnet wird

Die tägliche Performance-Kurve wird zwischen Seitenaufrufen gemerkt und bei
Datenänderungen (Buchung, Kurs, Wechselkurs) neu berechnet. Während die
Neuberechnung läuft, zeigt die Seite die **zuletzt berechnete Kurve** statt
einer Ladeanzeige — immer beschriftet mit dem, was sie enthält: wie viele
Buchungen, bis zu welchem Datum, wann berechnet, mit welchem Stand. Die
Beschriftung ist der Vertrag: eine überholte Zahl erscheint nie ohne sie, der
Wechsel zur frischen Kurve passiert in einem Schritt, und schlägt die
Neuberechnung fehl, wird die Beschriftung zum Fehler statt die alte Zahl stehen
zu lassen. Die Vermögens-Kachel der Übersicht zeigt ihre zuletzt bekannte
Zahl „seit Jahresbeginn“ auf dieselbe Weise. (ADR-0032.)

**Benchmark-Vergleich**
([ADR-0046](/decisions/0046-benchmark-comparison.html), FR-9) — *war der
Aufwand das wert?* Unter **Benchmark…** im Performance-Abschnitt lassen
sich bis zu zwei Benchmarks wählen: ein Wertpapier aus den zwei Gruppen
der Auswahl — **Benchmarks**, die auf der Wertpapierseite als Benchmark
markierten Wertpapiere (ein Index über einen ETF, Gold über einen ETC, per
gewöhnlichem Kurs-Sync), danach **Im Bestand**, die heute in einem
beliebigen Depot gehaltenen, jeweils nach Name und nur mit gespeichertem
Kurs; ein markiertes Wertpapier, das auch gehalten wird, steht einmal,
unter Benchmarks — oder ein fester Jahreszins als Prozentwert (die
Tagesgeld-Alternative; in dieser Version auch die Ausdrucksform der
Inflation). Ein Link darf jedes andere Wertpapier mit gespeichertem Kurs
nennen, wie die API es annimmt; es steht dann angekreuzt unter
**Weitere**. Die Wahl steht in der URL und wird wie die aktive View gemerkt;
ein Zins wird nur behalten, wenn der Vergleich ihn exakt verwenden kann
(zwischen −99,9999 % und 1000 % p. a., als Bruch mit höchstens 15
Nachkommastellen), und ein gemerkter Zins, der das nicht mehr erfüllt,
fällt beim nächsten Aufruf weg. Zwei Vergleiche erscheinen, beide so, wie Portfolio Performance sie zeigt.
**Einmal gekauft** — die auf den Periodenbeginn rebasierte Benchmark als
gestrichelte Linie über dem TTWROR-Chart, mit eigener Legende und im
Chart-Tooltip — beantwortet, ob die Auswahl den Index geschlagen hat.
**Sparplan** — Eröffnungswert des Zeitraums und jede Einzahlung oder Entnahme
am selben Tag zum Kurs jenes Tages in die Benchmark investiert, ohne Gebühren
und Steuern — ergibt einen Endwert; der Vergleichsblock neben TTWROR/IRR
zeigt den realen Endwert minus diesem Wert als Kennzahl, daneben das
Einmal-gekauft-Paar und die beiden IRRs auf identischen Flüssen. Ein Fluss
vor dem ersten Kurs der Benchmark bleibt außen vor, und der Block nennt das
abgedeckte Fenster. Das synthetische Portfolio ist reibungsfrei, was den
Vergleich gegen das reale Portfolio verzerrt — die konservative Richtung.
Eine Zeile unter den Zeilen nennt, wie groß diese Verzerrung war: „Im
Zeitraum gezahlt: Gebühren … · Steuern … — die Benchmark zahlt keine.“ —
die Gebühren und Steuern, die das Portfolio (oder die View) im selben
Zeitraum gebucht hat, nach der Regel des Kostenberichts und in der
Basiswährung, dieselben Zahlen wie `costs_paid` im Payload. Ein
Kostenposten ohne gespeicherten Kurs an seinem Buchungstag steht in keiner
der beiden Summen, und die Zeile nennt ihn („1 Kostenposten in USD ohne
gespeicherten Kurs am Buchungstag ist nicht enthalten.“). Die Summen werden
nicht von der Kennzahl abgezogen, und kein Rest wird benannt: eine früh
gezahlte Gebühr hätte bis zum Ende des Zeitraums weiter Ertrag gebracht,
den der gebuchte Betrag nicht enthält (die Ergänzung vom 2026-11-04).
Nichts wird gespeichert: beide Vergleiche werden beim Lesen abgeleitet, je
Zeitraum und je View, und stehen über die API (`…/performance/benchmark`)
und die MCP-Tools `portfolixir.portfolios.benchmark` und
`portfolixir.views.benchmark` bereit.

### Das Wertdiagramm nach Kategorien

In der Ansicht **Wert** des Performance-Diagramms unter **Vermögen →
Bestände** stapelt eine Leiste über dem Diagramm den Wert nach dem, woraus
er besteht (I23, FR-53):

- **Ebene**: *Gesamt* ist die eine Wertlinie, unverändert; *Kategorien*,
  die Vorgabe (FR-56), stapelt ein Band je oberster Kategorie der
  Klassifizierung, dazu Cash und
  den nicht zugeordneten Rest als eigene Bänder; *Wertpapiere* ein Band je
  Wertpapier, dazu Cash.
- **Klassifizierung**: der Baum, aus dem die Kategorien kommen. Vorgabe ist
  der Baum Ihrer Sollgewichte, sonst Ihr erster eigener Baum, sonst die
  Anlageklassen.
- **Sortieren**: *Größe* legt das am letzten Tag des Zeitraums größte Band
  nach unten; *Veränderung* das Band mit der größten Veränderung ohne Ein-
  und Auszahlungen.
- **Achse** (bei *Gesamt* ohne Filter; I43): *Ausschnitt*, die Vorgabe,
  spannt die Achse vom kleinsten bis zum größten Wert des Zeitraums, sodass
  schon eine kleine Delle das Diagramm füllt; *ab 0* zeichnet die Linie ab 0
  auf der Achse des Stapels, in dessen runden Schritten, sodass sie genau
  auf der Oberkante des Stapels bei *Kategorien* für denselben Zeitraum
  verläuft. Reicht ein Band des Stapels unter 0 (ein überzogenes
  Bargeldkonto), reicht die Achse wie die des Stapels eine runde Stufe
  unter 0, und an diesen Tagen verläuft die Linie um die Tiefe dieses
  Bands unter der Oberkante, denn die Summe sind die Bänder über 0 weniger
  das darunter. Die schattierte Fläche unter der Linie steht auf 0, nicht
  auf dem Fuß der Achse, und ist so nur dort unter 0 schattiert, wo die
  Linie es ist. Die Wahl steht in der Adresse (`axis=zero`), die Links der
  Leiste und der Zeitraum behalten sie; die Reihe % (TTWROR) und der
  Privatsphäre-Modus haben keinen solchen Schalter.

Wo eine Achse in einem Betrag nicht bei 0 beginnt (die Wertlinie bei
*Ausschnitt*, der Kurschart eines Wertpapiers, die Prozentachse des
Privatsphäre-Modus), sagt es eine kleine doppelte Zickzacklinie (≈) am Fuß
der Achse, und der gesprochene Name des Diagramms ergänzt „Achse ab
‹kleinster Wert›, nicht ab 0“. Eine Achse, die bei 0 oder darunter beginnt,
die logarithmische Skala und eine Renditereihe tragen keine. Die Achse ist
die Art, wie eine Zahl gezeichnet wird, keine Zahl; die API und die
MCP-Werkzeuge bleiben daher unverändert.

Die Legende neben dem Diagramm ist eine Tabelle, die sich wie der Stapel
liest, oberstes Band zuerst: Wert jedes Bands am letzten Tag des Zeitraums,
Anteil und Veränderung. Ein Klick auf das Band einer Kategorie oder auf
ihren Namen in der Legende **filtert** den Stapel auf diese Kategorie und
behält die Ebene (FR-56): bei *Kategorien* werden ihre direkten
Unterkategorien die Bänder, jede über ihren ganzen Teilbaum, dazu
„‹Name› (direkt)“ für die Wertpapiere, die in der Kategorie selbst stehen;
bei *Wertpapiere* die Wertpapiere ihres ganzen Teilbaums; bei *Gesamt* ihre
eigene Linie. Cash und der nicht zugeordnete Rest verlassen das Diagramm,
und die Bänder ergeben zusammen das Band der Kategorie eine Ebene höher.
Auch „Nicht zugeordnet“ ist ein Filter, so sehen Sie, welchen Wertpapieren
noch eine Kategorie fehlt; Cash und „Sonstige“ sind keiner. Der Pfad über
dem Diagramm („Alle Kategorien › Aktien › Welt“) führt Stufe für Stufe
zurück, und eine mit Filter gewählte Ebene behält ihn. Mehr
als acht Bänder fasst das Diagramm zu „Sonstige“ zusammen; dieses Band liegt
immer oben im Stapel. Eine Kategorie
trägt die Farbe, die ihr das Allokations-Sunburst gibt; mit Filter nehmen
die Unterkategorien und die Wertpapiere die Farben der Palette der Größe
nach, „‹Name› (direkt)“ die nächste nach ihnen, Cash sein eigenes Blau, der
nicht zugeordnete Rest Grau, „Sonstige“ ein neutrales Grau. Ein Band, das an
einigen Tagen negativ ist, etwa ein für ein, zwei Tage überzogenes Konto,
wird als zwei Flächen gezeichnet, über und unter der Nulllinie, die untere
etwas heller; ein Band, das das Vorzeichen wechselt, liegt direkt an der
Nulllinie und kreuzt so kein anderes Band. Die Achse reicht dann einen
runden Schritt unter null, beschriftet, sodass auch eine Delle, flacher als
ein Schritt, an einem Wert abzulesen ist. Eine Zeile unter dem Diagramm
sagt, was es zeigt, den Zeitraum und wann es berechnet wurde; ihr ⓘ sagt,
wie es berechnet ist.

Jede Wahl steht in der Adresse, der Filter eingeschlossen, ein Link öffnet also denselben Stapel. Die
Bänder ergeben an jedem Tag die Wertlinie, und ein Kauf erscheint als Stufe
in seinem Band, denn die Bänder sind Marktwerte. Ein Wertpapier, das die
Kategorie gewechselt hat, steht für den ganzen Zeitraum in seiner heutigen
Kategorie: eine Klassifizierung ist so gespeichert, wie sie jetzt ist. Im
**Privatsphäre-Modus** behält der Stapel seine Form, dasselbe Bild wie ohne
den Modus (Issue #1433): Die Achse liest in Prozent der Summe der Bänder am
ersten Tag des Zeitraums (100 %; mit Filter die Summe der gefilterten Bänder),
wie jede Achse in einer Währung im Modus. Ist diese Summe nicht über null (ein
Kauf, gebucht vor dem Geld, das ihn bezahlt), liest die Achse in Prozent des
ersten Tages, an dem sie es ist, und das ⓘ nennt diesen Tag; ist sie an keinem
Tag über null, trägt die Achse keine Beschriftung. Die Legende behält Anteil
(den Nettoanteil der API) und Veränderung, aber keinen Wert, und kein Tooltip
nennt einen Betrag. Ihr Agent liest dieselben Bänder über
`…/performance/bands` und die MCP-Tools `portfolixir.portfolios.bands` und
`portfolixir.views.bands`
([API und MCP](/de/integration/api-and-mcp.html)).

In der Ansicht **% (TTWROR)** steht dieselbe Leiste über dem Diagramm und
behält Ebene, Filter, Klassifizierung und Sortierung, wenn Sie die Ansicht
wechseln (FR-57). Bei *Gesamt* ohne Filter ist das Diagramm die bekannte
TTWROR-Linie mit ihren Benchmarks; dort öffnet Vermögen. Auf jeder anderen
Ebene ist jedes Band eine **Linie**, seine eigene zeitgewichtete Rendite über
den Zeitraum, nicht gestapelt, weil sich Renditen nicht addieren: Seine Zu-
und Abflüsse sind seine Käufe, Verkäufe, Ein- und Auslieferungen (ein Zufluss
zählt zu Tagesbeginn, ein Abfluss am Tagesende), und Dividenden und Zinsen
sind kein Fluss und in keiner Linie, eine Linie ist also die Rendite des
Marktwerts ihres Bandes. Die **fette** Linie ist die TTWROR der Ansicht
selbst, die Zahl über dem Diagramm, oder mit Filter die Linie der
gefilterten Kategorie. Die Linie der Ansicht zählt jeden Fluss zu
Tagesbeginn, die Bänder einen Verkauf am Tagesende, sodass ein Band, das
die ganze Ansicht hält, an einem Tag mit einem Verkauf von der fetten Linie
abweichen kann. Ein Band, das erst im Zeitraum Wert bekommt, etwa
durch den ersten Kauf in einer neuen Kategorie, beginnt an diesem Tag bei
0 %, markiert durch einen Punkt, und seine Legendenzeile sagt, ab wann. Ein
Tag, an dem ein Band bei null oder darunter beginnt, etwa ein im Zeitraum
eröffneter Leerverkauf, trägt keine Rendite bei: seine Linie wartet, bis das
Band wieder über null liegt, sodass das Eindecken nie auslöscht, was das
Band zuvor verdient hat. Es
stehen höchstens acht Linien da, die größten nach Wert am Ende des
Zeitraums; Cash und der nicht zugeordnete Rest haben keine. Die Legende
nennt die fette Linie zuerst, dann die TTWROR jeder Linie und keinen
Betrag, der Privatsphäre-Modus lässt sie also, wie sie ist. Ein Klick auf
eine Linie oder eine Legendenzeile filtert wie in der Ansicht Wert. Auch die
Ansicht steht in der Adresse (`scale=ttwror`), und Ihr Agent liest dieselben
Linien mit `scale=ttwror` über den Bänder-Abruf und die Tools.

### Beitrag je Position

Direkt unter dem Performance-Diagramm unter **Vermögen → Bestände**
beantwortet eine Tabelle, welche Position wie viel zum Ergebnis des Zeitraums
beigetragen hat ([ADR-0051](/decisions/0051-contribution-analysis.html),
FR-41). Sie folgt der Zeitraum-Steuerung des Abschnitts und der Ansicht der
Seite, wie das Abzeichen darüber. Je Position, in der Basiswährung und
einschließlich der Währungsbewegung, gilt: Beitrag = Endwert − Anfangswert −
Zu-/Abflüsse + Erträge − Kosten. Das ist der Wert am Ende des Zeitraums,
abzüglich des Werts zum Schluss des Vortags, abzüglich der Käufe und zuzüglich
der Verkäufe (jeweils zum Kurs des Buchungstags), zuzüglich der gutgeschriebenen
Dividenden und der Anleihekupons, die die Position nennen, und abzüglich der
Gebühren und Steuern der eigenen Käufe und Verkäufe der Position. Bei einem
währungsübergreifenden Handel zählen Gebühren und Steuern in der Währung
seines Verrechnungskontos, in der der Broker sie berechnet. Jede Zeile zeigt
diese fünf Zahlen neben dem Beitrag,
sodass sich jede Zahl von Hand nachprüfen lässt. Die Zeilen sind nach Beitrag
sortiert, der größte zuerst, und ein Balken unter jeder Zahl zeigt ihre Größe
im Vergleich zur größten. Auch eine Position, die nur einen Teil des
Zeitraums im Bestand war, hat ihre Zeile, mit einem Vermerk unter ihrem Namen:
„zu Beginn nicht im Bestand“, wenn sie im Zeitraum gekauft wurde, „am Ende
nicht mehr im Bestand“, wenn sie im Zeitraum verkauft wurde, und „weder zu
Beginn noch am Ende im Bestand“, wenn sie im Zeitraum gekauft und verkauft
wurde.

Was keiner Position gehört, steht getrennt unter „Keiner Position
zugeordnet“: Zinsen ohne Wertpapier (Kontozinsen und ein Kupon, der ohne
seine Anleihe gebucht ist, wie der Hinweis darunter sagt), einzelne Gebühren
und Steuern sowie der Währungseffekt
auf Bargeld (die Neubewertung von Fremdwährungskonten und die
Abrechnungsdifferenzen von Käufen und Verkäufen). Jeder Posten wird aus seinen
eigenen Buchungen summiert, und keiner ist ein Ausgleichsbetrag. Die Positionen
und diese drei Posten ergeben zusammen genau das Geldergebnis des Zeitraums:
die Summenzeile ist genau der Betrag im Abzeichen („+x EUR im Zeitraum“) neben
der TTWROR. Einzahlungen und Entnahmen sind kein Ergebnis und stehen
deshalb nirgends.

Bei mehr als zehn Positionen zeigt die Tabelle die zehn mit dem größten Betrag
(nach Absolutwert) und **Alle N anzeigen**; die Summenzeile umfasst immer alle
Positionen. Eine Position, die an einigen Tagen des Zeitraums null gezählt
wurde, weil kein Kurs oder kein Wechselkurs gespeichert war, behält ihren Platz
in der Tabelle und in der Summe, trägt die Zahl dieser Tage in ihrer Zeile und
wird in einem Hinweis unter der Tabelle genannt. Der Tag vor dem Zeitraum zählt
zu diesen Tagen, weil sein Schlusswert der Anfangswert ist: Eine Position,
deren erster Kurs oder Wechselkurs am ersten Tag des Zeitraums kam, beginnt bei
null, und ihr ganzer Wert ist ihr Beitrag, also sagt ihre Zeile es. Ein Zeitraum ohne Inhalt zeigt
einen Satz statt einer Tabelle voller Nullen, und auf dem Telefon, oder wo das
Fenster der Tabelle zu wenig Platz für ihre Spalten lässt, wird die Tabelle zu
zweizeiligen Einträgen. Dort nennt ein Eintrag die Richtung seines
Flusses — „Zufluss in die Position 2.000,00“, „Abfluss aus der Position
1.420,00“ —, denn der Fluss gehört der Position: Geld, das ein Kauf in sie
hineinträgt oder ein Verkauf aus ihr herausholt, nicht Geld, das das
Portfolio verlässt. Der Eintrag nennt auch die Kosten der Position, wo sie
nicht null sind, „Kosten 10,00“, die Zahl der Spalte Kosten am Desktop, damit
ein Eintrag aufgeht wie die Tabelle (Issue #1123). Zwei verschiedene Wertpapiere mit demselben
Namen zeigen hinter dem Namen, was sie unterscheidet, in der Tabelle wie in
den Einträgen auf dem Telefon: die ISIN, wo beide eine haben und sie sich
unterscheiden, sonst ebenso die WKN, sonst die Nummer des Datensatzes
(„Nr. 42“), wie in der Positionstabelle. Die Tabelle hat
eine Zeile je Wertpapier, gleich in welchem Depot es liegt, deshalb werden
solche Wertpapiere hier auch dann unterschieden, wenn sie in verschiedenen
Depots liegen; und die Prüfung umfasst alle Positionen, auch die hinter
**Alle N anzeigen**.

Auch ein Verrechnungskonto in einer Fremdwährung zählt an jedem Tag null, an
dem es Geld hält, während für seine Währung noch kein Wechselkurs zur
Basiswährung gespeichert ist. Am Tag des ersten Wechselkurses kommt sein
ganzer Saldo auf einmal ins Ergebnis des Zeitraums und in den Währungseffekt
auf Bargeld: Geld, das sichtbar wurde, kein Währungsgewinn (bei einem
überzogenen Konto kein Währungsverlust). Der Hinweis unter der Tabelle nennt
ein solches Konto wie eine Position — mit seinem Saldo in der eigenen
Währung, den Tagen, an denen es null zählte (der Tag vor dem Zeitraum, dessen
Schluss der Anfangswert ist, eingeschlossen), und dem Grund — und sagt, wenn
der erste Wechselkurs im Zeitraum kam, während das Konto noch Geld hielt, an
welchem Tag der Saldo in den Währungseffekt kam; diese Zeile trägt den
Vermerk des Kontos („Tagesgeld CHF: 18 Tage mit 0 bewertet“). Ein Konto, das
am letzten Tag des Zeitraums noch keinen Wechselkurs hat, „zählt bis zum Ende
des Zeitraums null“. Bei einem Zeitraum, der nach dem Tag des ersten
Wechselkurses beginnt, verschwindet das Konto wie der Sprung aus Tabelle und
Hinweis. Weil die historischen Wechselkurse von selbst kommen (siehe
*Wechselkurse und Bewertung*), bleibt ein solches Konto nur, wo sie es nicht
konnten: bei einer Währung, die die EZB nicht veröffentlicht, bei Geld vor
1999 oder auf einer Instanz, die sie noch nicht geholt hat (kein Netzwerk,
Hintergrund-Downloads abgeschaltet).

[![Beitrag je Position über ein Jahr: Anfangswert, Zu-/Abflüsse, Erträge, Kosten, Endwert und Beitrag der zehn größten Positionen mit ihren Balken, Alle 34 anzeigen, die drei Posten ohne Position, die Summenzeile und ein Hinweis auf die Positionen, die an einigen Tagen null zählten](../screenshots/contribution.png)](../screenshots/contribution.png)

*Beitrag je Position auf dem synthetischen Demo-Datensatz.*

## Cashflow

Der Bereich **Cashflow** (`/cashflow`) ist der Ort, an dem Geldbewegungen
rückblickend gelesen werden. Er ist ein Bereich und keine einzelne
„Erträge"-Seite, weil drei der hier gehörenden Auswertungen gar keine Erträge
sind — realisierte Gewinne aus Verkäufen, Ein- und Auszahlungen sowie Kosten —
und sie unter ein Label zu stellen genau die Mehrdeutigkeit reproduziert, die
diese Anwendung vermeiden soll. Jede Auswertung ist ein eigener benannter
Bereich, und ein Bereich erscheint erst, wenn seine Daten existieren; nichts
wird als leere Hülle gezeigt. **Income** ist der Standard-Bereich, und
`/income` funktioniert weiterhin — die Adresse leitet hierher weiter, sodass
ältere Links und Lesezeichen erhalten bleiben. Seit Issue #724 trägt der
Bereich einen zweistufigen Facetten-Umschalter.

**Trades** (`/cashflow?tab=realized`, Issues #724, #807 und #984)
beantwortet „was hat Verkaufen tatsächlich gebracht — und hat sich der Trade
gelohnt". Seit Issue #807 ist die Facette **die Trades-Ansicht**, und seit
Issue #984 sagt ihr Schalter das auch (die Adresse bleibt, Links und
Lesezeichen halten). Seit Issue #1082 heißt die Kopfzeile **Trades**, solange
die Facette offen ist — auch auf dem Telefon, wo der Untertitel fehlt —, und
auf den drei anderen Facetten **Cashflow**. Die Facette öffnet mit drei
Zahlen — der realisierten Summe, mit Vorzeichen und in ihrer Gewinn- oder
Verlustfarbe, der **Trefferquote** (dem Anteil der abgeschlossenen Trades mit Gewinn;
ein Nullergebnis zählt nicht als Treffer) und der **durchschnittlichen
Haltedauer** — gefolgt von den abgeschlossenen Rundläufen selbst, neuester
Schluss zuerst, je Zeile das Wertpapier (verlinkt auf seinen Trades-Tab),
gekauft → verkauft, die Haltedauer, die Stückzahl, die Kosten, der Erlös und
die Spalte **p. a.** und das Ergebnis in Geld und Prozent. Jedes Ergebnis,
jede Prozentzahl und jede p.-a.-Zahl der Liste, in der Tabelle wie in ihren
Telefonzeilen, trägt ihr Vorzeichen und dazu ihre Farbe — ein Gewinn liest
sich „+420,00 EUR“, „+42,0%“, „+17,8%“ —, sodass ein Gewinn nicht davon
abhängt, Grün von Rot zu unterscheiden (Issue #1089); eine Zahl, die sich
als null liest („0,00“, „0,0%“), trägt keins von beiden.
**p. a.** (Issue #984) ist die annualisierte Rendite
des Trades: die geldgewichtete Rendite pro Jahr seines eigenen Geldes — jedes
gekaufte Lot zu seinem Kaufdatum, der Verkauf zu seinem Verkaufsdatum — in
der Währung des Trades, wie die Prozentzahl unter dem Ergebnis. Sie steht
**ab 365 Tagen Haltedauer** (die Zelle Haltedauer derselben Zeile); darunter
zeigt die Zelle einen gedämpften Strich, dessen Grund ihr Tooltip nennt
(„Unter einem Jahr Haltedauer nicht annualisiert"), denn ein kurzer Trade
liest sich annualisiert absurd — 5 % in 14 Tagen wären rund 257 % im Jahr —
und seine Prozentzahl über die Haltedauer sagt bereits, was er gebracht hat.
Eine Zeile unter der Liste nennt die Regeln: Einlieferungen eröffnen keinen
Lot, Gebühren und Steuern stecken in Einstand und Erlös, Erträge während der
Haltedauer sind nicht enthalten, und p. a. erst ab 365 Tagen Haltedauer und
nur, wo ein Zinssatz die Zahlungen löst. Der
Umfang des Matchers — FIFO je Wertpapier über alle Depots — steht in der
ersten Zeile der Facette. Auf dem Telefon weicht die Tabelle zweizeiligen
Zeilen: der Name über gekauft → verkauft und den Tagen, das Ergebnis über
seiner Prozentzahl und, ab einem Jahr Haltedauer, der p.-a.-Zahl; ein Trade
ohne sie — unter einem Jahr gehalten oder ein Totalverlust, den kein Zinssatz
löst — schließt seine Prozentzahl mit **gesamt** („-38,9% gesamt“), dem Wort
der Übersichtskarte. **Ein Trade ohne Kosten hat keine Rendite** (Issue
#1142): Bonusaktien, als Kauf zu 0 gebucht und später verkauft, haben
„+330,00 EUR“ auf nichts verdient, und ein Prozentsatz von nichts ist nicht
0 %, sondern unbestimmt. Seine Prozentzahl ist der gedämpfte Strich mit dem
Grund „Keine Rendite: keine Kostenbasis“ als Tooltip, sein p.-a.-Strich
nennt denselben Grund vor jedem anderen, und auf dem Telefon liest die
Zeile, wie die Übersichtskarte, „— keine Kostenbasis“, wo die Prozentzahl
stand. Die
Jahres-/Monatsmatrix, mit der die Facette früher öffnete, behält jede Zahl —
jetzt unter **Realisiert je Periode** hinter der Aufklappung **Matrix nach
Jahr und Monat** unter der Liste. Konnte ein Verkauf nicht konvertiert
werden, führt der Hinweis, wie viele und welche, den Abschnitt an — über den
drei Zahlen, die er einschränkt, samt seiner Nachlade-Schaltfläche — statt
unter den Zahlen zu stehen, um die es geht.

Ohne abgeschlossene Trades lesen sich Trefferquote und Haltedauer als
abwesend statt als 0 % und 0 Tage. Alle drei Zahlen stammen aus
FIFO-gematchter realisierter G&V über alle Wertpapiere, gruppiert nach dem
**Schlussdatum** jedes Verkaufs. Die FX-Basis steht auf der Oberfläche und reist in der
API-Payload mit (Entscheidung D-1): jeder Verkauf konvertiert über den
EUR-Hub zum Wechselkurs **seines eigenen Schlusstags** —
die Basis des Income-Bereichs, denn eine realisierte Zahl ist ein historischer
Fakt an ihrem Datum. Ein Verkauf **ohne** gespeicherten Wechselkurs zu diesem Datum
wird **aus jeder Summe ausgeschlossen und benannt** (Achtung-Notiz mit Anzahl
und Wertpapieren) — nie zum Kurs eines Nachbardatums konvertiert, nie still
verworfen. Die tägliche Synchronisation der Wechselkurse holt *aktuelle*
Wechselkurse und kann einen vergangenen Tag nicht nachtragen; die Notiz trägt
daher die Abhilfe, die es kann: **Historische Wechselkurse nachladen** holt
die historische EZB-Reihe
einmalig, speichert jeden veröffentlichten Tag, leitet daraus die Gegenwerte
ab, die importierten Käufen und Verkäufen fehlen (Issue #1196), und liest die
Facette neu — der
ausgeschlossene Verkauf konvertiert zum Kurs seines eigenen Schlusstags,
sobald dieses Datum einen hat (Issue #737). Die verbleibende Grenze steht
neben der Schaltfläche: Ein Tag, den die EZB nicht veröffentlicht hat (ein
Wochenende, eine nicht gelistete Währung), bleibt ausgeschlossen und benannt.
Dasselbe Backfill ist `scope=history` am Wechselkurs-Sync-Endpunkt und
MCP-Tool; die Facetten Ein- & Auszahlungen und Kosten tragen dieselbe
Schaltfläche in ihren Ausschluss-Hinweisen.

**Ein Trade über Währungen hinweg steht in einer Währung** (Issue #1108, die
Ergänzung von ADR-0015 vom 07.10.2026). Ein USD-Wertpapier, über ein
EUR-Konto gekauft und verkauft, hat seinen Kurs in Dollar und seine
Gebühren und Steuern in Euro, der Währung des Geldes, dem sie belastet
wurden. Bevor sie in Einstand und Erlös eingehen, werden sie zum eigenen
Kurs des Trades in Dollar umgerechnet — dem Kurs, den seine Abrechnung
festhält, dem Kurs, den der Broker auf diesen Trade angewandt hat —, nie zum
Hub-Kurs des Tages, der dieselben Euro ein zweites, anderes Mal umrechnen
würde. Einstand, Erlös und Ergebnis eines solchen Trades stehen also alle in
Dollar, und sein Ergebnis in Euro ist das Geld, das die Runde bewegt hat,
wann immer Broker- und Hub-Kurs übereinstimmen: 10 Stück, gekauft zu
100 USD für 800,00 EUR zuzüglich 6,00 EUR Gebühren und Steuern und verkauft
zu 120 USD für 960,00 EUR abzüglich 3,00 EUR Gebühren, kosten 1.007,50 USD,
bringen 1.196,25 USD und realisieren 188,75 USD — 151,00 EUR, die erhaltenen
957,00 EUR abzüglich der gezahlten 806,00 EUR. Ein aus Portfolio Performance
importierter Trade ist in der Kontowährung gebucht, seine Gebühren mit ihm,
und braucht keine Umrechnung.

**Ein geschlossener Trade steht in der Währung seines Verkaufs, gleich wie
seine Lots gebucht wurden** (Issue #1198, die Ergänzung von ADR-0015 vom
09.10.2026). Ein aus Portfolio Performance importierter Kauf ist in Euro
gebucht, sein Dollar-Gegenwert daneben gespeichert; über das
Buchungsformular in Dollar verkauft, geht er mit diesem Dollar-Gegenwert in
den Trade ein, seine Gebühren und Steuern zu seinem eigenen Kurs
umgerechnet: Dieselben 10 Stück, importiert für 806,00 EUR und verkauft für
957,00 EUR, realisieren 188,75 USD — 151,00 EUR, das Geld, das die beiden
Buchungen bewegt haben. Das umgekehrte Paar geht den anderen Weg: Ein
Dollar-Kauf, über einen Euro-Import verkauft, geht mit den Euro ein, die er
gekostet hat. Ein Kauf ohne Dollar-Gegenwert — importiert, bevor für seinen
Tag ein Kurs gespeichert war — lässt sich nicht umrechnen, sein Trade steht
**ohne Umrechnung**: Der Trades-Tab des Wertpapiers behält die Zeile mit
einem Begründungsstrich, wo Einstand und Ergebnis stünden, und ein Hinweis
nennt den Kauf und die Abhilfe (ein Wechselkurs für seinen Tag, den das
Nachladen der Wechselkurse speichert und aus dem es den Gegenwert ableitet,
oder der Gegenwert an der Buchung); die Trades-Facette und die Karte der
Übersicht lassen ihn aus jeder Summe und nennen ihn in ihrem
Ausschluss-Hinweis, getrennt von einem Verkauf ohne Kurs an seinem
Schlussdatum. Ein Kauf oder Verkauf in weder der Währung seines Wertpapiers
noch der seines Kontos wird abgelehnt (Issue #1199).

**Verkäufe ohne zugeordneten Kauf** werden ebenfalls benannt (Issue #984).
Der Matcher ordnet jeden Verkauf früheren **Käufen** desselben Wertpapiers
zu, zuerst gekauft, zuerst verkauft, in einer Warteschlange über alle Depots,
und eine Einlieferung eröffnet keinen Lot — wer Stücke aus einer Einlieferung
verkauft, typisch für eine importierte Historie, hinterlässt also einen
Verkauf ohne Gegenstück, und ein Verkauf über die gekauften Stücke hinaus
hinterlässt seinen Rest. Diese Stückzahl ohne Gegenstück ist kein
abgeschlossener Trade und steht in keiner der drei Kennzahlen, keiner Zeile
und nicht in der Matrix; der zugeordnete Teil desselben Verkaufs ist ein
Trade wie jeder andere. Eine Achtung-Notiz nach dem Kurs-Hinweis nennt, wie
viele Verkäufe eine solche Stückzahl haben, ihre Aufklappliste jeden als
Wertpapier · Datum · Stückzahl ohne Gegenstück („15,0000 Stück“). Sie trägt
keine Schaltfläche, denn nichts auf der Seite kann den fehlenden Kauf
liefern.

[![Die Facette Trades im Cashflow: der Hinweis auf einen Verkauf ohne Wechselkurs an seinem Schlussdatum mit der Nachlade-Schaltfläche, der Hinweis auf Verkäufe ohne zugeordneten Kauf, realisierte Summe, Trefferquote und durchschnittliche Haltedauer und vier abgeschlossene Rundläufe mit ihrer Spalte p. a.](../screenshots/income.png)](../screenshots/income.png)

*Cashflow → Trades auf dem synthetischen Demo-Datensatz.*

**Nach dem Verkauf** (Sprint 26, FR-50) folgt der Trade-Liste: wie sich jedes
verkaufte Wertpapier danach bewegt hat, eine Zeile je **Verkaufsbuchung** — nicht je
FIFO-Rundlauf, ein Verkauf eingelieferter Stücke oder einer, der zwei Lots
schließt, ist also eine Zeile. Jede Zeile zeigt den Verkauf (Datum, Stück ×
gebuchter Kurs), den Startkurs in EUR (den Schlusskurs des Verkaufstags
oder den letzten davor, höchstens 7 Tage älter; der gebuchte Kurs geht in
keine Zahl ein) und vier Spannen ab dem Verkaufstag: **1M**, **3M**,
**12M** und **Bis heute** (bis zum letzten Schlusskurs). Die Auswahl
**Vergleich** legt fest, womit eine Spanne verglichen wird: **Ohne** zeigt
die eigene Kursrendite des verkauften Wertpapiers; **Fester Zins** nimmt
einen Zins in % p. a. (mit Komma oder Punkt, von -99,9999 bis 1000; alles
andere wird unter dem Feld genannt und nicht gerechnet) und zeigt die
Differenz dazu; **Wertpapier** vergleicht mit einem in der Auswahl
gewählten Wertpapier — unter **Benchmarks** die auf der Seite Wertpapiere
als Benchmark markierten, das erste davon vorgewählt, danach unter **Im
Bestand** die heute gehaltenen, jeweils mit gespeichertem Kurs (ein Link,
der ein anderes Wertpapier mit Kurs nennt, zeigt es unter **Weitere**) —
und zeigt die Differenz, darunter „Wertpapier ggü. Benchmark“. Eine Spanne, die nach heute endet,
lautet „läuft“ mit ihrem Enddatum; einer Spanne ohne Kurs oder Wechselkurs
steht ihr Grund („kein Startkurs“, „kein Wechselkurs“, …), sie wird nie
geschätzt. Die Auswahl gehört zur Adresse, ein Link öffnet also denselben
Vergleich. Die Zahlen sind die von `GET /api/v1/sales/hindsight` und des
MCP-Werkzeugs `portfolixir.sales.hindsight` für denselben Vergleich; das ⓘ
nennt ihre Basis. Es sind Kursrenditen: Ausschüttungen nach dem Verkauf
sind nicht enthalten. Der Abschnitt sagt nichts darüber, ob ein Verkauf
richtig war — er zeigt, was der Kurs getan hat.

Die vierte Wahl der Auswahl, **Anschlusskauf** (Sprint 26, ADR-0057), stellt
jeden Verkauf den Käufen gegenüber, in die sein Geld ging. Niemand wählt
sie aus: Die Käufe vom Verrechnungskonto des Verkaufs, am Verkaufstag oder
bis zu 30 Tage danach, verbrauchen den Erlös in Datumsfolge, der letzte
anteilig. Die dritte Spalte heißt dann **Angelegt** — was diese Käufe
genommen haben, und sein Anteil am Erlös —, und jede Spanne zeigt die
Differenz **gewechselt − behalten** in EUR, darunter **behalten** (die
verkaufte Position, auf den angelegten Teil skaliert) und **gewechselt**
(die gekaufte Position; noch nicht ausgegebenes Geld zählt als Cash). Die
gebuchten Gebühren des Verkaufs und der Käufe stecken in der Differenz; die
Steuern des Verkaufs werden der gewechselten Seite zugerechnet und als
„Steuern zugerechnet“ gezeigt, weil die Steuer, die die behaltene Position
einmal schulden würde, unbekannt ist: Beide Seiten stehen vor Steuern. Unter
jedem Verkauf nennt eine Zeile die Käufe (Datum, Tage nach dem Verkauf,
Betrag, „anteilig“ für einen Kauf, den der Verkauf nur zum Teil bezahlt
hat) und die Kosten seiner letzten gemessenen Spanne: die Gebühren in der
Differenz, die Steuern des Verkaufs und die Erträge der gekauften
Positionen, die genannt, aber nicht addiert werden. Ein Verkauf ohne
Anschlusskauf sagt, warum („kein Kauf vom Verrechnungskonto des Verkaufs
binnen 30 Tagen ab dem Verkaufstag“, „bezahlte der Erlös eines früheren
Verkaufs“, „kein Verrechnungskonto“). Fehlt ein Kurs, steht dabei, auf
welcher Seite. Die Zahlen sind die von `GET /api/v1/sales/hindsight` mit
`include=reinvestment`; die Adresse trägt `hindsight=reinvestment`. Es gibt
kein Urteil und keine Summe über alle Wechsel.

**Der Trades-Tab des Wertpapiers** (Issue #1029) ist das Ziel jeder Zeile
der Facette und der Übersichtskarte, und seit Sprint 18 zeigt er dieselbe
Zahl: Seine Tabelle **Abgeschlossene Trades (FIFO)** trägt die Spalte
**p. a.** zwischen **Tage** und **Realisierter G/V** — die annualisierte
Rendite des Trades, mit Vorzeichen, ab 365 Tagen Haltedauer, darunter
derselbe gedämpfte Strich mit seinem Grund als Tooltip. Ein länger
gehaltener Trade, dessen Zahlungen kein Zinssatz löst (ein Totalverlust),
trägt den Strich ebenfalls, mit diesem Grund. Verkäufe eingelieferter
Stücke nennt dieselbe Achtung-Notiz am Kopf des Abschnitts, jeden als
Datum · Stückzahl ohne Gegenstück — das Wertpapier ist das der Seite —
statt der früheren Warnung „möglicherweise fehlen Daten“; gibt es nur
solche Verkäufe, steht die Notiz allein, ohne Tabelle. Eine Zeile unter der
Liste nennt ihre Basis: über alle Depots, Gebühren und Steuern stehen im
realisierten G/V, nicht in Ø Kauf und Ø Verkauf, und Erträge während der
Haltedauer sind nicht enthalten. Das ⓘ neben *Abgeschlossene Trades (FIFO)*
hält die Regeln: Einlieferungen eröffnen keinen Lot, und p. a. erst ab 365
Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst. Unter den
abgeschlossenen Trades trägt der Tab **Nach dem Verkauf** für die Verkäufe
dieses Wertpapiers allein, mit derselben Auswahl und denselben Spannen wie
unter Cashflow → Trades.
Der realisierte G/V und seine Gebühren und Steuern stehen in der Währung des
Trades, bei einem Trade über Währungen hinweg zu seinem eigenen Kurs
umgerechnet, wie in der Facette (Issue #1108), und **Realisierter G/V**
nennt diese Währung in jeder Breite („+188,75 USD“, Issue #1213). Im Reiter
**Transaktionen** nennt eine Zeile, die in einer anderen Währung als ihr
Verrechnungskonto gebucht ist, die Währung jeder Zahl: Gebühren und Steuern
stehen in der des Kontos („5,00 EUR“), Preis und Brutto in der der Buchung
(„1.000,00 USD“), außer einem ohne Preis gespeicherten Brutto, das Geld ist
und in der des Kontos steht; eine fehlende Zahl ist ein bloßer Strich, und
eine Zeile in einer Währung bleibt, wie sie ist. Das **Brutto** einer
Dividende oder einer Zinszahlung ist dort das Brutto, das die Facette
Erträge liest, das gutgeschriebene Geld plus die einbehaltene Steuer: 7,50
gutgeschrieben bei 1,98 einbehaltenen liest 9,48 (Issue #1331). Der Tab
**Bestände** des Wertpapiers bewertet eine Position wie die Summe des
Portfolios (Issue #1316): zum letzten Kurs oder, ohne Kurs, zum letzten
eigenen Handelspreis, mit „zum Handelspreis“ unter der Zahl, damit die
Zeilen ihr **Gesamt** ergeben. Eine Position ganz ohne Preis liest „—“ mit
„kein Preis“, das Gesamt liest „—“ statt 0,00, und ein Hinweis unter der
Tabelle nennt die Zeilen, die in der Summe fehlen. Die **Offenen Positionen
(FIFO)** des Trades-Tabs nehmen denselben Preis (Issue #1369): ein Lot
eines Wertpapiers ohne Kurs liest unter **Letzter** seinen letzten eigenen
Handelspreis mit „Handelspreis · 14.03.2025“ darunter, und sein
unrealisierter G/V und seine Beiträge werden gegen ihn gerechnet. Ein offener Lot oder ein
abgeschlossener Trade ohne Kosten zeigt in seiner Spalte „%“ den Strich mit
„Keine Rendite: keine Kostenbasis“, ebenso der Tab **Bestände** des
Wertpapiers und die optionale Spalte **G&V %** im Vermögen für Stücke, die
ohne Kosten eingeliefert wurden, etwa aus einem Spin-off (Issue #1142); ein
Bestand ohne Kurs behält den einfachen Strich.
Auf dem Telefon wird die Tabelle zu
zweizeiligen Zeilen: Eröffnet → Geschlossen über der Stückzahl und den
Tagen, das Ergebnis über seiner Rendite und, ab einem Jahr Haltedauer, der
p.-a.-Zahl. Seit Issue #1060 stehen die Daten des Tabs — der offenen Lots,
der abgeschlossenen Trades, der Verkäufe ohne Gegenstück und der
Telefonzeilen — im Format der Oberflächensprache (14.03.2024), und beide
Spalten **%** lesen sich mit einer Nachkommastelle, mit Vorzeichen und
direkt angefügtem Prozentzeichen („+27,1%“), wie die Spalte p. a. daneben.
Auf einem Touchscreen zeigt die Pille **ⓘ Kurs- & Währungsbeitrag** über den
offenen Lots ihre ganze Beschriftung (Issue #1059).

[![Der Trades-Tab eines Wertpapiers unter der Wertpapierliste: ein abgeschlossener Trade über 780 Tage mit Ø Kauf und Ø Verkauf, seiner Rendite p. a. und seinem realisierten G/V, darunter die Regelzeile](../screenshots/trades-tab.png)](../screenshots/trades-tab.png)

*Der Trades-Tab eines Wertpapiers auf dem synthetischen Demo-Datensatz.*

**Ein- & Auszahlungen** (`/cashflow?tab=flows`, Issue #725) ist die
„Ersparnis": was eingezahlt und entnommen wurde, je Periode, als zwei Serien
mit Jahresnetto — getrennt von dem, was das Portfolio erwirtschaftet hat.
Gezählt werden nur die **gebuchten** Ein- und Auszahlungen, und das steht
dort: ein-/ausgelieferte Wertpapiere und Saldo-Snapshot-Sprünge stecken nicht
in dieser Zahl, wohl aber im investierten Kapital der Performance — die
Oberfläche nennt den Unterschied, statt zwei widersprechende Zahlen zum
Entdecken zu lassen. Gleiche FX-Basis und gleiche
Ausschluss-und-Benennungs-Regel wie die Schwester-Facetten; unkonvertierbare
Flüsse werden nach Verrechnungskonto benannt. Ein Fluss wird in der Währung
des Verrechnungskontos gelesen, auf das er gebucht wurde: eine in Dollar
erfasste Einzahlung auf ein EUR-Konto, ihr Kurs gespeichert, sind die Euro,
die ankamen (Issue #1107).

**Kosten** (`/cashflow?tab=costs`, Issue #726) ist, was das Portfolio im
Betrieb gekostet hat: Gebühren und Steuern je Periode, als zwei Serien mit
einer Gesamt-Zeile, die die Gebühren plus Steuern jedes Monats und die
Jahressumme zeigt (Issue #1210) — **nur auf Übersichtsebene**, bewusst kein Kosten-Journal je
Transaktion. Summiert werden die Gebühren- und Steuer-**Nebenbeträge** jeder
Transaktion plus die eigenständigen Gebühren- und Steuerbuchungen;
Steuererstattungen werden gegen die Steuern verrechnet. Bruttobeträge werden
nie summiert — beim Kauf enthält das Brutto die Nebenbeträge, beim Verkauf
ist es um sie gemindert — und die Oberfläche nennt diese Regel in ihrer
Zusammensetzungszeile. Gleiche FX-Basis und gleiche
Ausschluss-und-Benennungs-Regel wie die Schwester-Facetten. Jede Gebühr und
jede Steuer wird in der Währung des Verrechnungskontos gelesen, dem sie
belastet wurde — in Euro bei einem USD-Wertpapier, das über ein EUR-Konto
gekauft wurde — und von ihr zum Kurs ihres Buchungsdatums umgerechnet, wie
die Handelskosten der Performance, sodass beide eine Zahl lesen (Issue
#1107); unkonvertierbare Kosten werden nach dieser Währung benannt.

Ein Monat, dessen Summe null ergibt, ist in jeder Matrix des Bereichs ein
ruhiges „–“ — Income, Trades, Ein- & Auszahlungen und Kosten —, die Summen
bleiben Zahlen; und eine Zahl, die auf null rundet, trägt nirgends in der App
ein Vorzeichen oder eine Gewinn- oder Verlustfarbe: „0,00“, nie „-0,00“
(Issue #1149).

Jede Kennzahl des Bereichs nennt, was sie enthält: der Income-Bereich schreibt,
dass er *Dividenden und Zinsen* abdeckt und realisierte Gewinne, Ein- und
Auszahlungen sowie Kosten **ausschließt**. Das ist keine Dekoration — genau
diese Auslassungen sind der Grund, warum es die anderen Bereiche gibt, und wer
sie nicht kennt, liest die Seite als „alles Geld, das hereinkam".

### Income (Dividenden und Zinsen)

Der **Income**-Bereich ist der retrospektive Ertragsbericht: die bereits im
Ledger gebuchten Dividenden und Zinsen, ohne externe Daten oder Prognose. Sie
zeigt einen **Jahresüberblick** — eine Jahr-×-Monat-Matrix, aufgeteilt in eine
*Dividends*- und eine *Interest*-Reihe, jedes Jahr mit einer Summenspalte — und
eine **Pro-Position-Tabelle** mit, für jedes Wertpapier und jede
Zahlungswährung, dem Brutto-Gezahlten, der einbehaltenen Steuer und dem
Netto in dieser Währung, dem Netto in der Basiswährung, der Anzahl der
Zahlungen und dem Datum der letzten. Ein Wertpapier, das auf Konten in zwei
Währungen gezahlt hat, hat eine Zeile je Währung. Das **Brutto** einer Dividende ist das gutgeschriebene Netto-Cash plus
die auf der Transaktion erfasste einbehaltene Steuer. Zinsen
(Portfolio-Performance INTEREST: Kontozinsen oder Anleihekupons) werden
genauso gelesen — eine mit einbehaltener Steuer gebuchte Zinszahlung zeigt
Brutto = Netto + Steuer, eine ohne Steuer gebuchte Brutto gleich Netto — und
werden als eigene Reihe neben Dividenden geführt. Ein Kupon,
der seine Anleihe nennt, wie ihn ein Import einer Portfolio-Performance-Datei
jetzt speichert, ist die Zeile dieser Anleihe in der Pro-Position-Tabelle und
in „Top-Beiträge“ (das jedes Wertpapier einmal führt, seine Währungen in
der Basiswährung summiert); Zinsen ohne Wertpapier teilen sich die Zeile „Zinsen“.
Matrix, Balken und Summen trennen nach Art und bleiben gleich. Ein Klick auf
ein Jahr öffnet das Detail je Transaktion für dieses Jahr.

Die Jahresbalken über der Matrix sind **gestapelt**, nicht summiert:
Dividenden und Zinsen sind zwei Segmente, sodass Chart und Tabelle sich nie
darüber uneinig sein können, was die Zahl ist. Eine Legende benennt die
beiden Reihen, ein ausreichend hohes Segment trägt seinen Wert als Text;
jedes Jahr zwischen der ersten und der letzten Buchung hat seinen Platz, ein
leeres als Grundlinien-Strich mit „–"; Null-Zellen der Matrix lesen sich als
stilles „–", damit die Zellen mit Werten das sind, was das Auge findet; und
sowohl die Matrix als auch die Zahlungen eines aufgeklappten Jahres sitzen
hinter dem Aufklappen **Daten als Tabelle**, das jedes Chart trägt. Beim Aufklappen eines Jahres
kommt eine **kumulierte** Reihe über dessen Monate hinzu — der laufende
Gesamtstand, sodass ein ruhiger Monat als Plateau statt als Lücke gelesen wird
und die Kurve „wo stand das Jahr im April" beantwortet statt „was kam im April
herein".

Summen, Matrix und Balken stehen in der Basiswährung des Portfolios. Eine
Zahlung wird in der Währung des Kontos gelesen, dem sie gutgeschrieben
wurde: Die Dividende eines USD-Wertpapiers, einem EUR-Konto gutgeschrieben,
sind die Euro, die angekommen sind (die Ergänzung von ADR-0015 vom
07.10.2026). Die Zahlungen eines aufgeklappten Jahres und die Zeilen je
Position zeigen **Brutto**, **Steuern** und **Netto** in dieser
Zahlungswährung, der, die die Spalte **Währung** nennt, und daneben das
umgerechnete Netto unter **Netto (EUR)** (der Code der Basiswährung), die
Zahl, die die Summen addieren (#1274): Eine USD-Dividende von 100,00 netto
und 25,00 Steuer liest 125,00 / 25,00 / 100,00 USD und, bei 1 EUR = 1,25 USD
an ihrem Tag, 80,00 EUR. Die Umrechnungsmethodik
(EUR-Hub zum letzten gespeicherten Wechselkurs an oder vor dem jeweiligen
Buchungsdatum — dieselbe Umrechnung wie die Bewertung) steht hinter dem ⓘ
neben der Währungszeile. Eine Zahlung ohne solchen Wechselkurs — eine
Währung, die die Quelle nicht veröffentlicht, oder ein Datum vor dem ersten
gespeicherten Wechselkurs — steht in keiner Zahl: Ein Achtung-Hinweis über
der Jahresübersicht nennt, wie viele, ihre Währung und ihr Wertpapier, und
bietet das Nachladen der historischen Wechselkurse an; die Zahlungen des aufgeklappten
Jahres listen sie weiter in ihrer eigenen Währung, mit „—“ und „ohne
Umrechnung“ unter dem umgerechneten Netto. Ein Jahr, dessen Zahlungen alle
keinen Wechselkurs haben, behält sein Jahr, beschriftet mit „—“ und der
Zahl seiner nicht umgerechneten Zahlungen, und lässt sich aufklappen
(#1293), und „Je Position“ sagt dann, dass die Zahlungen nicht umgerechnet
werden konnten, statt „noch nichts gebucht“; der Hinweis nennt eine Zinszahlung ohne Wertpapier
„Zinsen“.
Der Bericht ist auch über die API (`GET /api/v1/portfolios/:id/income`) und das
MCP-Tool `portfolixir.portfolios.income` verfügbar.

## Snapshots (was wäre, wenn ich es behalten hätte?)

Der Reiter **Snapshots** im Vermögensbereich friert „die Bestände, die ich
gerade habe" als benannten Marker ein und beantwortet später: **wäre ich besser
gefahren, wenn ich genau diese Bestände behalten hätte?** Lege einen Snapshot
an, bevor eine Strategie umgebaut wird, handle weiter, und komm zum Vergleich
zurück.

Ein Snapshot ist ein reiner **Ledger-Marker** — ein Name, ein Geltungsbereich
(eine Bucket-Sicht oder *Alles*) und ein Stichtag. Er kopiert **keine**
Transaktionen, Stückzahlen oder Kurse: der Zustand, den er repräsentiert, wird
bei Bedarf aus dem Transaktions-Ledger abgeleitet. Ein Snapshot kann also nie
von den Daten abweichen, und ihn zu löschen berührt nie eine Transaktion.
Namen sind je Geltungsbereich eindeutig; der Stichtag darf nicht in der
Zukunft liegen.

**Der Vergleich ist die Oberfläche.** Mit mindestens einem Snapshot öffnet
die Seite auf dem Vergleich des neuesten; die Liste darunter wählt, welcher
Snapshot verglichen wird (die verglichene Zeile ist markiert, die URL trägt
`?snapshot=`). Der Vergleich zeigt das Kontrafaktual:

- **Real (TTWROR seit Stichtag)** gegen **Eingefroren (Halten)** — die echte
  zeitgewichtete Performance seit dem Stichtag gegen die Kursrendite des
  eingefrorenen Bestands; die eingefrorene Kennzahl trägt die Positionen des
  Snapshots zum Stichtag und heute bewertet, buy-and-hold über die echte
  gespeicherte Kurshistorie (tägliche Schlusskurse, EUR-Hub-Wechselkurse des
  jeweiligen Tags). TTWROR neutralisiert Ein- und Auszahlungen, frisches
  Geld verzerrt den Vergleich also nicht.
- Das gemeinsame Chart mit beiden Serien als **prozentuale Veränderung seit
  dem Stichtag** (durchgezogen = eingefroren, gestrichelt = real) mit
  Legende, einer Basiszeile, die nennt, was auf welcher Basis verglichen
  wird, und denselben Daten hinter dem Aufklappen **Daten als Tabelle**.

**Die beiden Seiten werden nicht auf derselben Basis gemessen, und die Seite
sagt das.** Die eingefrorene Seite handelt nicht und hat keine Flüsse: sie
zahlt nie etwas. Die echte Seite ist TTWROR, und dort gehören Gebühren und
Steuern zur Rendite — jede Handelskosten seit dem Stichtag drücken sie also,
und die eingefrorene Seite gewinnt automatisch, solange diese Kosten nicht
wieder eingespielt sind. Genau in diesem Zeitfenster wird der Vergleich
üblicherweise gelesen.

Wenn Handelsgeschäfte tatsächlich etwas gekostet haben, erscheinen daher drei
weitere Kennzahlen gemeinsam:

- **Echte TTWROR vor Transaktionskosten** — derselbe Tageslauf, bei dem die
  Handelsgebühren und -steuern des Zeitfensters als abfließendes Geld statt
  als Verlust gewertet werden;
- **Transaktionskosten** — deren Summe in der Basiswährung;
- **Wieder eingespielt?** — *Ja*, wenn die echte Rendite bereits vor der
  eingefrorenen liegt; *Noch nicht*, mit dem verbleibenden Abstand, wenn sie
  vor Kosten vorne liegt und nach Kosten nicht; und *Auch vor Kosten zurück*,
  wenn die Kosten nicht der Grund sind und sich die Änderungen aus eigener
  Kraft nicht ausgezahlt haben.

Sie werden immer zusammen gezeigt und nie die Vor-Kosten-Zahl allein — für
sich genommen ist sie eine Zahl, die schmeichelt. **Transaktionskosten** sind
die *auf einem Handelsgeschäft* gebuchten Gebühren und Steuern; bei einem
währungsübergreifenden Handel zählen sie in der Währung seines
Verrechnungskontos, in der der Broker sie berechnet. Für einen an eine Sicht
gebundenen Snapshot zählen die Gebühren und Steuern eines Handels, wenn die
gekauften oder verkauften Anteile in der Sicht liegen, gleich wo das
zahlende Verrechnungskonto liegt: Genau dann haben sie die Rendite der Sicht
gemindert. Ein Zukauf einer Position der Sicht von einem Konto außerhalb
kostet die Sicht die Gebühr; ein Kauf vom Konto der Sicht in ein Depot
außerhalb nicht, denn die Gebühr hat die Sicht mit dem Geld verlassen. Die
Zeile „Im Zeitraum gezahlt“ des Benchmark-Vergleichs folgt dagegen dem
Verrechnungskonto, bei einem solchen Handel können die beiden also
verschieden sein. Eigenständige
Gebühren- und Steuerbuchungen bleiben auf beiden Seiten in der Rendite, denn
eine Depotgebühr wird nicht von einem Handel verursacht und der eingefrorene
Halter hätte sie ebenso gezahlt; die Quellensteuer auf Dividenden bleibt
ebenfalls drin, sie gehört zur Dividendenlücke unten und nicht hierher.

Der Vergleich erscheint zuerst und groß, die Snapshot-Liste darunter mit
**Löschen** im Zeilenmenü jeder Zeile, das Anlegen-Formular hinter dem
geschlossenen Aufklappen **Neuer Snapshot** und die Erklärung hinter dem ⓘ
an der Überschrift. Der Vergleich ist in v1 **brutto und nur
Kursentwicklung** — Ausschüttungen, die die eingefrorenen Positionen gezahlt
hätten, sind noch nicht enthalten; die Seite sagt das, und welche Kosten als
Transaktionskosten zählen, hinter dem ⓘ neben der Überschrift des Vergleichs.
Wertpapiere ohne verwendbaren Kurs oder Wechselkurs zum Stichtag werden in
einem Achtung-Hinweis, der mit ihrer Anzahl beginnt, **ausgeschlossen und
aufgeführt**, statt still mit null bewertet zu werden. Derselbe Vergleich steht über die
[API und MCP](../integration/api-and-mcp.html) bereit.

## Steuern (erfasste Bankabrechnungen)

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
vorschreibt: die [Trade-Liste](integration/api-and-mcp.html) weist aus, welche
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
[API und MCP](integration/api-and-mcp.html) verfügbar.

## Risiko (Konzentration und Schwankung)

Der Reiter **Risiko** im Bereich Vermögen zeigt zwei Dinge, die eine Frage
beantworten — wie konzentriert ist das Portfolio, und wie stark schwankt es —
über der **steuerbaren Basis** der aktiven Ansicht (die Ansicht steht im Kopf).

- **Eigene Regeln** ganz oben: die Obergrenzen, Untergrenzen und Bänder des
  Betreibers (ADR-0049) mit ihren Befunden, verletzte und nicht bestimmbare
  zuerst. Der **Name einer Regel ist ein Link** und öffnet ihren Dialog, den
  einen Ort, an dem die Regel geändert (eine neue Version ab einem Datum; die
  bisherige bleibt lesbar), **umbenannt** oder beendet wird. Umbenennen ändert
  nur die Bezeichnung: Es entsteht keine Version, der neue Name gilt für die
  Regel mit allen Versionen, und das Audit-Journal behält den bisherigen
  Namen. Eine beendete Regel wird genauso aus der Liste der beendeten Regeln
  umbenannt. Eine Regel auf ein inzwischen stillgelegtes Wertpapier nennt es
  weiter in ihren Worten (Issue #944); trägt ein aktives Wertpapier
  denselben Namen, unterscheiden die Worte jeder Regel beide an ihrer ISIN.
  Eine neue Regel kann kein stillgelegtes Wertpapier wählen. „Risiko“ zeigt die Regeln der aktiven
  Ansicht; eine Regel, die in
  einer anderen Ansicht gilt, steht in jener Ansicht. Wird das Löschen einer
  Ansicht, einer Kategorie, einer Klassifizierung oder eines Wertpapiers
  abgelehnt, weil Regeln es lesen, nennt die Ablehnung die Regeln mit Stand und
  Ansicht, und jeder Name führt auf „Risiko“ in der Ansicht, in der die Regel
  gilt; bei einer Ansicht, einer Kategorie oder einer Klassifizierung zeigt der
  Lösch-Dialog diese Ablehnung schon beim Öffnen, bevor gelöscht wird. Eine Regel, deren gültige Linie der Agent mit seinem API-Token gezogen
  hat, endet in ihrer Wortzeile mit **„Agent“** — geplante und beendete Regeln
  ebenso —, und die Versionsliste im Dialog nennt bei jeder Version den Autor,
  „Operator“ oder „Agent“ (E25). Eine Regel, die zuletzt der Agent benannt
  hat, trägt „Agent“ auch hinter ihrem Namen (H14). Eigene Regeln tragen kein
  Wort. Die Regeln
  des Agenten gelten wie die eigenen; das Wort sagt nur, wer die Linie gezogen
  hat. Wie man eine Regel Schritt für Schritt anlegt, liest, ändert und
  beendet, steht im [Leitfaden Eigene Regeln](guides/own-rules.html).
- **Kennzahlen des Portfolios**, ein Jahr: die annualisierte **Volatilität**,
  der **maximale Rückgang** mit Beginn, Tiefpunkt und Erholung, die
  **risikoadjustierte Rendite** (bei einem risikofreien Satz von 0 ist sie
  Rendite je Risikoeinheit) und die höchste **Korrelation** unter den größten
  Positionen. Gemessen wird über die um Zahlungen bereinigten Tagesrenditen der
  TTWROR-Kette: eine Einzahlung oder Entnahme zählt nie als Schwankung, wer
  spart, liest bei gleichen Kursen dasselbe Risiko wie wer nur hält. Eine Zahl
  ohne ausreichende Historie sagt **„nicht berechenbar“** mit der Zahl der
  vorhandenen und der nötigen Beobachtungen, statt eine Zahl zu zeigen.
- **Crashes**, nach den Kennzahlen des Portfolios: die Marktcrashes, die ein
  Benchmark Ihrer Wahl durchlaufen hat, und je Crash die Wertpapiere, die am
  tiefsten fielen, stiegen und sich am besten erholten; beschrieben unter
  [Crashes](#crashes) unten.
- **Größte Einzelpositionen** mit Gewicht und der Schwelle, über oder unter der
  sie liegen — über 10 % für eine Einzelaktie (7 % ist die erste Linie), über
  25 % für einen ETF. Die Schwelle wird genannt, nicht bewertet.
- **Klumpenrisiko (HHI)** auf der Skala 0–10.000 mit Band (niedrig unter
  1.500, konzentriert ab 2.500).
- **Anlageklassen-Obergrenzen**, sofern über die API gesetzt.
- **Korrelationen** der größten Positionen hinter einer Aufklappfläche, zuerst
  in die Basiswährung umgerechnet und nur über Tage mit Kurs für beide. Die
  Grundlagenzeile und die Zeile über den Paaren nennen, über wie viele der
  größten Positionen sie laufen: die Matrix erfasst höchstens die 20 größten,
  wie lang die Liste auch ist.

Die Seite berichtet, sie empfiehlt nicht. Dieselben Zahlen liefert
`GET /api/v1/portfolios/:portfolio_id/risk` und das MCP-Werkzeug
`portfolixir.portfolios.risk`, mit allen drei Fenstern.

### Crashes

Der Abschnitt **Crashes** beantwortet für einen Marktcrash, welche
Wertpapiere am tiefsten fielen, welche stiegen und welche sich danach am
besten erholten, jedes neben der eigenen Linie des Marktes (FR-54,
[ADR-0058](decisions/0058-crash-windows-detected-by-rule-ranked-by-price.html)).
Er vergleicht Kurse und gibt keinen Rat: Keine Liste sagt, was im nächsten
Crash zu kaufen ist.

**Wie ein Fenster gefunden wird.** Ein Crash-Fenster wird aus den
Schlusskursen eines Wertpapiers gelesen, das Sie wählen, dem
**Crash-Benchmark** (etwa einem Index-ETF). Ein Fenster öffnet, sobald der
Crash-Benchmark 10 % oder mehr unter seinem bisherigen Hoch schließt; es
beginnt am letzten Tag am Hoch, und sein Tief ist der niedrigste Kurs, bevor
der Benchmark wieder auf diesem Hoch steht, unter gleichen Tiefs das
früheste. Es hat sich mit dem ersten Kurs auf oder über dem Hoch erholt, und
das nächste Fenster kann erst danach beginnen, sodass ein Fall in mehreren
Schüben ohne Erholung dazwischen ein Fenster ist. Die Regel liest den
Benchmark in seiner eigenen Währung und splitbereinigt, ein Split ist also
kein Fall, und sie überspringt einen Tag ohne Kurs. Vom Fenster wird nichts
gespeichert: Es wird bei jedem Lesen der Seite oder eines Agenten neu
gefunden, sodass beide immer dieselben Fenster sehen, und ein korrigierter
Kurs kann ein Fenster verschieben oder verschwinden lassen. Ein Fenster, das
sich noch nicht erholt hat, ist **vorläufig**: Sein Tief ist der niedrigste
Kurs bisher und wandert mit jeder Liste, solange der Benchmark weiter fällt.

**Was angezeigt wird.** Eine Leiste mit Bedienelementen steht oben im
Abschnitt:

- **Fenster**, jedes Fenster, das neueste zuerst, je mit seinem Namen, seinen
  Daten (oder „läuft“) und „manuell“, wo eine Person es gezogen hat;
- **Liste**: **Verlierer**, **Gewinner** oder **Erholer**;
- **Wertpapiere**: **Im Depot**, die Wertpapiere, die die aktive Ansicht
  heute hält (ohne gewählte Ansicht, Alles: die Wertpapiere, die heute in
  irgendeinem Depot liegen), oder **Ganzer Katalog**, jedes Wertpapier im
  Katalog. Wertpapiere, die als Benchmark markiert sind, stehen in keiner
  Liste, und der Crash-Benchmark selbst auch nicht.

Der Abschnitt öffnet mit dem neuesten Fenster, den Verlierern und **Im
Depot**. Die Wahl steht in der Adresse, sodass ein Link dieselbe Liste wieder
öffnet.

**Die Fensterzeile** nennt das Fenster (oder „Ohne Namen“), ob es
**erkannt** oder **manuell** ist, sein Hoch und sein Tief, den Fall des
Crash-Benchmarks in seiner eigenen Währung und den Tag seiner Erholung. **Im
Depot ansehen** öffnet die Bestände unter Vermögen mit dem Fenster als
eigenem Zeitraum, vom Hoch bis zum Tief (bis heute, solange es läuft), in
der Ansicht, die die Adresse der Seite nennt. Ein
Fenster, das vor der ersten Buchung dieser Ansicht endet, zeigt keinen Link,
sondern eine Zeile: „Die Ansicht beginnt am …: in diesem Fenster gab es kein
Depot“, weil die Bestände einen anderen Zeitraum öffnen würden, als der Link
nennt; eine Ansicht ohne jede Buchung sagt es.

**Die Liste** zeigt acht Wertpapiere, jedes als Balken seiner Zahl in EUR
gegen eine gestrichelte Linie, den Crash-Benchmark auf dieselbe Weise
gemessen, mit der Zahl in Prozent und ihrem Abstand zum Benchmark in
Prozentpunkten:

- **Verlierer** und **Gewinner**: die Kursrendite jedes Wertpapiers in EUR
  vom Hoch des Fensters bis zu seinem Tief, niedrigste oder höchste zuerst.
  Wenn wenige Wertpapiere stiegen, behalten die Gewinner ihr Minuszeichen.
- **Erholer**: der Anstieg jedes Wertpapiers von seinem eigenen Tief (seinem
  niedrigsten Kurs zwischen Hoch und Tief des Fensters) bis drei
  Kalendermonate nach dem Tief des Fensters, höchster zuerst. **Tage bis
  Vorkrisenkurs** zählt die Kalendertage von seinem eigenen Tief, bis es
  erstmals wieder auf oder über seinem Kurs am Tag des Hochs schloss, oder
  zeigt **noch nicht**. Solange die drei Monate nicht vorbei sind, ist die
  Liste bis zum letzten Kurs gemessen, als vorläufig markiert, mit dem Tag,
  an dem sie vollständig ist.

Im ganzen Katalog trägt ein Wertpapier, das heute ein Depot hält, **im
Depot**. Der Kurs eines Tages ist der letzte Schlusskurs an oder vor ihm,
höchstens 7 Tage alt, zum Wechselkurs dieses Tages in EUR umgerechnet. Ein
Wertpapier ohne Kurs am Start oder Ende des Fensters oder ohne Wechselkurs
hat keine Antwort: Es wird nie als Null gezeigt, die Zeile unter der Liste
zählt es je Grund, und „anzeigen“ listet es. Gleiche Zahlen werden nach
Namen, dann ISIN geordnet. Die Grundlagenzeile unter der Liste sagt, was
gemessen wurde, nennt die gestrichelte Linie „Crash-Benchmark“ (sein Name
steht über der Spalte der Abstände) und endet mit den Wertpapieren, die sie
liest: „nur Wertpapiere im Katalog“ bei *Ganzer Katalog*, „nur heute
gehaltene Wertpapiere“ bei *Im Depot* oder „nur heute gehaltene Wertpapiere
der Ansicht“ bei *Im Depot* in einer Ansicht. Ein Wertpapier, das scheiterte
und entfernt wurde, steht in keiner Liste, bei *Im Depot* auch keines, das
vor heute verkauft wurde, sodass die Listen, und die Erholer am meisten,
besser aussehen, als der Markt war.

**Crash-Fenster**, die Aufklappfläche unter der Liste, hält alles, was die
Fenster ändert:

- **Die Regel und der Crash-Benchmark**, daneben **Ändern**. Ohne einen sagt
  ein Hinweis oben im Abschnitt „Kein Crash-Benchmark gewählt: die Regel
  erkennt keine Fenster, manuelle gelten weiter“, mit **Crash-Benchmark
  wählen**. Die Wahl ist eine Auswahl mit den Gruppen **Benchmarks** und
  **Im Bestand**, wie die Benchmark-Auswahl im Performance-Abschnitt, und
  wird dort gespeichert, im Abschnitt; eine Einstellungsseite gibt es nicht.
  Sie gilt für diese Seite und jeden Agenten gleich, und die Änderung steht
  im Audit-Journal. Die vergebenen Namen bleiben beim früheren
  Crash-Benchmark und kehren zurück, wenn er wieder gewählt wird.
- **Jedes Fenster** mit Namen, Hoch, Tief, Rückgang, Erholung, der längsten
  Lücke zwischen zwei Kursen in Tagen und seiner Art. Ein erkanntes Fenster
  wird mit **Benennen** benannt, mit **Umbenennen** umbenannt, und sein Name
  mit **Name löschen** entfernt; ein Name verschiebt nie seine Daten, die
  bleiben die der Regel.
- **Fenster anlegen** zieht ein **manuelles** Fenster: ein Name (höchstens
  80 Zeichen), ein Hoch und ein Tief, das Tief nach dem Hoch, keines in der
  Zukunft. Es darf ein erkanntes oder ein anderes manuelles Fenster
  überlappen, etwa die ersten Wochen eines Krieges in einem längeren
  Bärenmarkt, den die Regel als ein Fenster liest. Seine Daten hat eine
  Person gewählt, die gewusst haben kann, was danach kam, deshalb steht
  „manuell“ überall, wo es gezeigt wird. Es wird mit **Bearbeiten** geändert
  und mit **Löschen** entfernt. Ohne Crash-Benchmark tragen seine Listen
  keine gestrichelte Linie und keinen Abstand; die Reihenfolge ist dieselbe.
- **Namen ohne Fenster**: Ändern sich die Kurse (ein erneuter Abgleich, ein
  manueller Kurs, ein später gebuchter Split), kann ein erkanntes Fenster an
  einem anderen Tag beginnen oder verschwinden. Sein Name wird dann nie
  geraten einem anderen Fenster zugeordnet: Er steht hier mit dem Benchmark,
  für den er vergeben wurde. Ein Name, der vergeben wurde, als ein anderer
  Crash-Benchmark gewählt war, steht ebenfalls hier, in einer eigenen
  Tabelle unter dem Satz, dass er ausgeblendet ist und zurückkehrt, sobald
  sein Benchmark wieder Crash-Benchmark ist. **Als manuelles Fenster
  anlegen …** behält seinen Start und fragt nach dem Tief, das nie
  gespeichert wurde; **Löschen** entfernt den Namen.

Auf dem Telefon sind die Fenster Zeilen: der Name über Hoch und Tief, Art
und Aktionen darunter, Rückgang und Erholung rechts.

**Ohne Portfolio** hat die Seite Risiko keine Bestände zu messen, aber der
Abschnitt Crashes steht unter ihrer Leerzeile trotzdem, über den ganzen
Katalog: die Fenster, ihre Listen und die Wahl des Crash-Benchmarks, ohne
die Wahl „Wertpapiere“ und ohne „Im Depot ansehen“.

Der **Privatsphäre-Modus** ändert in diesem Abschnitt nichts: Er hält nur
Prozente, Daten und Tageszahlen.

Dieselben Fenster und Listen liefern `GET /api/v1/crashes` und
`GET /api/v1/crashes/:key/rankings` und die MCP-Werkzeuge
`portfolixir.crashes.list` und `portfolixir.crashes.rankings`; Namen,
manuelle Fenster und der Crash-Benchmark werden ebenso über die API und den
Begleitdienst geschrieben, unter dem Namen des Tokens, wie beschrieben in
[API und MCP](integration/api-and-mcp.html#crash-fenster-adr-0058).

## Prognosen (wie die festgehaltenen Aussagen getroffen haben)

Der Tab **Prognosen** im Vermögens-Bereich (`/predictions`) ist der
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
  neben der Referenz 0,25 (der Score von „immer 50 %“; niedriger ist
  besser), die **Schärfe** (wie weit von 50 % die Aussagen angegeben sind:
  wer immer 50 % sagt, ist perfekt kalibriert und sagt nichts), die
  **Trefferquote** mit ihrem Standardfehler neben der mittleren
  angegebenen Wahrscheinlichkeit, der eine kalibrierte Quote entspricht,
  und die Zahl der aufgelösten. Offene und nicht aufgelöste Prognosen
  zählen in keinem Score; sie werden gezählt. Das **ⓘ** nennt jede Formel.
- **Nach Wahrscheinlichkeit**, die fünf Bänder 0,50–0,59 bis 0,90–0,99.
  Ein Band zeigt seine Trefferquote erst ab **20 aufgelösten Prognosen
  darin**; bis eines sie erreicht, sagt ein Satz warum, eine Zeile zählt
  die Prognosen je Band, und der Brier-Score mit seinem Standardfehler
  trägt die Aussage. Das bleibt lange so: Es ist die ehrliche Antwort
  einer kleinen Stichprobe.
- **Nach Urheber und Modell**: dieselben Zahlen für den Operator, den
  Agenten über alle Modelle und jedes Modell, sodass ein Modellwechsel
  sichtbar wird.
- **Alle Prognosen** über alle Wertpapiere, die neueste zuerst: Tag der
  Abgabe und Urheber, das Wertpapier (ein Link in seinen Tab Prognosen)
  und die Aussage, die Wahrscheinlichkeit, der Stand (eine nicht
  aufgelöste nennt ihren Grund) und die Überrendite, sobald aufgelöst. Die
  Chips *Alle*, *Offen*, *Fällig*, *Aufgelöst* und *Nicht aufgelöst*
  tragen ihre Zahl; **Fällig** zeigt die offenen Prognosen, deren
  Auflösungstag gekommen ist, die Abfrage `due_before` der API. Auf dem
  Telefon sind die Gruppen und die Liste zweizeilige Zeilen.

Derselbe Bericht ist `GET /api/v1/predictions/calibration` (mit
`author`, `model`, `from` und `to`) und das MCP-Werkzeug
`portfolixir.predictions.calibration`; die Liste ist
`GET /api/v1/predictions` und `portfolixir.predictions.list`. Die Seite
zeigt die Zahlen, die diese Lesezugriffe antworten.

## Nachrichten

Portfolixir ruft News-Feeds ab, die Sie oder Ihr Agent registrieren, und
behält, was sie bringen, als kurze Einträge, nie als Artikel (ADR-0056). Der
Agent liest alles über seine Werkzeuge; Sie lesen dasselbe auf der Seite
**Nachrichten** und im Reiter **Nachrichten** jedes Wertpapiers, und was Sie
behalten wollen, wird ein Eintrag im Research-Log, der im Diagramm des
Wertpapiers erscheint.

- **Feeds und Quellen registriert der Agent** (oder Sie über die API): den
  Newsroom eines Emittenten oder einen Meldungs-Feed, an ein Wertpapier
  gebunden, einen Themen-Feed, an eine Kategorie gebunden, oder einen
  News-Such-Feed, an nichts gebunden, und eine Stufe für die Domain einer
  Quelle. Sie werden über die API und den Begleitdienst angelegt, geändert
  und entfernt; die Seite zeigt sie und bearbeitet keins von beiden. Die
  News-Identität eines Wertpapiers — die Namen und Kürzel, die für es
  stehen — wird am Wertpapier gesetzt, und ein Wertpapier, das Sie nicht
  halten, lässt sich beobachten.
- **Abgerufen** im Intervall jedes Feeds, jeder Feed für sich: Ein Feed, der
  scheitert, hält keinen anderen auf, und die URL eines Feeds wird vor jedem
  Abruf geprüft, damit sie nie eine private Adresse erreicht.
- **Zugeordnet**: Ein Eintrag eines Emittenten oder einer Aufsicht gehört
  durch seinen Feed zu seinem Wertpapier; ein Eintrag aus einer News-Suche
  landet bei dem einen Wertpapier, das er nennt, und einer, der keins oder
  mehrere nennt, wartet als nicht zugeordnet oder mehrdeutig, bis Sie oder
  der Agent ihn zuordnen. Nichts wird geraten.
- **Entdoppelt** zu Meldungen: dieselbe Meldung von mehreren Seiten, in einer
  Sprache, ist eine. Ihr Repräsentant wird nach der Stufe der Quelle
  gewählt und ist innerhalb einer Stufe der Eintrag, den der Server zuerst
  gesehen hat: nie nach einem Veröffentlichungsdatum, das ein Eintrag angibt.
- **Von außen eingeordnet, wenn Sie wollen:** Ein Modell, das Sie außerhalb
  der App betreiben, kann einer Meldung eine Ereignisart, eine Materialität
  von 0 bis 3 und eine Tonalität geben (siehe „Einen Labeller betreiben“
  unten). Eine Einordnung ist der Vorschlag einer Maschine: Sie sortiert
  die Meldungen und lässt Such- und Themenmeldungen unter der Schwelle des
  Agenten weg, und sie verbirgt nie, was ein Emittent oder eine Aufsicht
  gesagt hat. Ohne Labeller funktioniert alles; nur die Zahl der Meldungen
  ohne Einordnung wächst.
- **Zustand**: je Feed der letzte erfolgreiche Abruf, seine Fehler, sein
  Ertrag (die ins Research-Log übernommenen Meldungen über seine Einträge
  von 30 Tagen) und `stale`, sobald er 24 Stunden keinen Erfolg hatte,
  sodass ein toter Feed anders aussieht als ein ruhiges Wertpapier.

Einträge werden 90 Tage behalten, Auszüge höchstens 600 Zeichen; eine ins
Research-Log übernommene Meldung behält ihre Einträge. Die Werkzeuge des
Agenten — der Digest dessen, was je Wertpapier neu ist, die Meldungen eines
Wertpapiers, eine Meldung mit ihrem Link, der Zustand, das Verzeichnis der
Feeds und Quellen, die Zuordnung — sind beschrieben in
[API und MCP](integration/api-and-mcp.html#news-lesezugriffe-adr-0056).

Ein Meldungs-Feed auf `sec.gov` braucht Ihre Kontaktadresse im User-Agent,
den der Abruf sendet, wie die SEC es verlangt: Setzen Sie
`PORTFOLIXIR_NEWS_USER_AGENT`, wie es
[Home-Deployment](home-deployment.html#geheimnisse-und-einstellungen) beschreibt.
Bis dahin stellt ein solcher Feed keine Anfrage und zeigt
`user_agent_missing`. Gesendet wird er nur an `sec.gov` und seine
Subdomains; jeder andere Feed-Host erhält den eigenen User-Agent der
Anwendung.

### Die Seite Nachrichten

**Nachrichten**, in der Hauptnavigation nach Wertpapiere, beantwortet zwei
Fragen auf einmal: Was ist neu, und lebt der Abruf? Sie hat keine eigene
Logik: Jeder Teil liest, was das Werkzeug des Agenten für dieselbe Anfrage
liest, mit dessen Voreinstellungen, sodass beide nie auseinanderlaufen. Eine
Zeile oben auf jedem Reiter fasst den Zustand der Feeds zusammen: wie viele
Feeds, wie viele veraltet oder mit wenig Ertrag, die Fehler von heute und
gestern, die Einträge von 24 Stunden, die heute nicht zugeordneten und
mehrdeutigen Einträge und was verworfen wurde.

- **Meldungen** (`/news`) hat zwei Teile. **Zuzuordnen** listet die
  Such-Einträge, die kein Wertpapier oder mehrere beanspruchen —
  mehrdeutige zuerst, jeder mit seinen Kandidaten — und eine Auswahl mit
  den Kandidaten zuerst und danach jedem Wertpapier des
  Nachrichten-Universums. **Zuordnen** ordnet den Eintrag dem gewählten
  Wertpapier zu, wie `news.assign` des Agenten: Seine Meldungen werden
  sofort neu gruppiert, und das Audit-Journal nennt Sie als Urheber. Es ist
  der einzige Schreibzugriff der Seite. **Neu je Wertpapier** ist der Digest
  des Agenten über die letzten 24 Stunden, eine Zeile je Wertpapier mit
  seinen neuen Meldungen, seiner wichtigsten Meldung und ihrer Einordnung,
  danach, was der Digest wegließ (Wertpapiere ohne Neues, Such- und
  Themenmeldungen unter der Schwelle). Er wird ohne eigenen Leser gelesen,
  das Öffnen der Seite verschiebt keine Leseposition eines Agenten, und er
  liest das ganze Nachrichten-Universum, nicht die gewählte Sicht.
- **Feeds** (`/news?tab=feeds`) listet jeden Feed in der Reihenfolge seiner
  Anlage: seine URL mit dem letzten Fehler, seine Klasse, woran er gebunden
  ist, und seine Sprache, den letzten erfolgreichen Abruf, die Zahlen von
  24 Stunden und 30 Tagen, wie viele Meldungen übernommen wurden, seinen
  Ertrag und seinen Zustand — *ok*, *pausiert*, *veraltet*, *wenig Ertrag*
  (mindestens 50 Einträge in 30 Tagen und keine übernommen) oder *letzter
  Abruf fehlgeschlagen*. Nichts schaltet einen Feed von selbst ab: Sie
  entscheiden, über den Agenten oder die API.
- **Quellen** (`/news?tab=sources`) listet jede bewertete Domain mit ihrer
  Stufe und ob sie von Hand gesetzt oder eine Voreinstellung ist; eine
  Domain ohne Eintrag gilt als `awareness`, und die Einträge einer
  gesperrten werden beim Abruf verworfen. Eine Bewertung erreicht auch,
  was schon gespeichert ist: Ändert sich die Stufe einer Domain, werden
  ihre gespeicherten Einträge sofort neu eingestuft, und der Repräsentant
  jeder Meldung folgt; wird sie gesperrt, werden ihre gespeicherten
  Einträge entfernt. Ein Eintrag, der schon in einen Eintrag des
  Research-Logs übernommen wurde, behält die Stufe, mit der er übernommen
  wurde (ADR-0056 E1).

Titel, Domains und Links sind Text eines Feeds, gezeigt mit jedem
unsichtbaren Zeichen als `[U+XXXX]`. Die Ereignisart einer Einordnung steht
in Worten, und die Einordnung trägt den Chip **maschinell**; eine Meldung
ohne sie zeigt **ohne Einordnung**. Auf dem Telefon wird jede Tabelle zu
zweizeiligen Zeilen. Der Privatsphäre-Modus ändert hier nichts: Die Seite
zeigt keinen Betrag.

### Der Reiter Nachrichten des Wertpapiers

Der Reiter **Nachrichten** eines Wertpapiers, nach Research, listet die
Meldungen, die die Nachrichtenschicht zu diesem Wertpapier hält, neueste
zuerst, so wie `news.list` des Agenten sie liest: den Titel (und wie viele
Quellen dieselbe Meldung brachten), Domain und Stufe der Quelle, die Zeit
und die Einordnung, darüber die Zahl der Meldungen der Woche, der primären
und die höchste Materialität. Eine Meldung, die schon im Research-Log
steht, zeigt **übernommen**.

**Ins Research-Log** öffnet das Eintragsformular, vorausgefüllt aus der
Meldung, genau wie `notes.append` des Agenten mit der Meldung es füllt: die
Art (Beleg oder Ereignisergebnis), die Überschrift, aus dem Titel auf 80
Zeichen gekürzt, Ereignisart und Tonalität aus der Einordnung der Meldung,
und, gezeigt, aber nicht angeboten, Datum, Quellenlink und
Quellenqualität, die der Meldung gehören. Sie schreiben den Text des
Eintrags und können Art, Überschrift, Ereignisart und Tonalität ändern. Das
Öffnen des Formulars schreibt nichts; erst **Ins Research-Log speichern**
schreibt, als Sie, und die Meldung zeigt danach **übernommen**. Gespeichert
wird, was das Formular zeigt: Ein Feld, das Sie geleert haben, bleibt leer,
und eine Einordnung, die das externe Modell schreibt, während das
Formular offen ist, wird nicht übernommen. Ändern sich inzwischen Datum,
Quellenlink oder Quellenqualität der Meldung, wird nichts geschrieben, und
das Formular zeigt die Meldung neu, mit einer Zeile, die das sagt. Ein
Titel mit einem unsichtbaren Zeichen kann keine Überschrift sein: Das
Formular zeigt das Zeichen ausgeschrieben, etwa `[U+202E]`, sagt es, und
Sie schreiben eine eigene. Dieselbe Meldung ein zweites Mal zu
übernehmen, bleibt der API vorbehalten. Die Zeiten des Reiters sind in
UTC.

### Notizen im Diagramm

Ein Research-Log-Eintrag mit Überschrift — aus einer Meldung übernommen
oder vom Agenten mit Überschrift geschrieben — erscheint im Diagramm des
Wertpapiers als Pin am oberen Rand, an seinem Stichtag, über einer
gestrichelten Linie zum Schlusskurs des Tages. Farbe und Zeichen sind die
Tonalität: Plus für positiv, Minus für negativ, keins für neutral oder ohne
Tonalität. Mehrere Einträge an einem Tag sind ein Pin mit ihrer Zahl. Der
Tooltip zeigt jede Überschrift über Ereignisart, Tonalität und Datum. Ein
Eintrag, den ein späterer ersetzt, erscheint nicht, ebenso wenig eine
Meldung, die nie übernommen wurde. **Notizen anzeigen**, neben
**Transaktionen anzeigen** im Reiter Diagramm, schaltet die Pins aus und
ein; das kleine Diagramm der Übersicht hat denselben Schalter darunter,
sobald es eine Notiz zu zeichnen gibt. Der Privatsphäre-Modus behält die
Pins: Sie nennen keinen Betrag. Der Tab Research zeigt jeden Eintrag mit
denselben zwei Zeilen, seine Überschrift über Ereignisart und Tonalität.

### Einen Labeller betreiben

Ein Labeller ist ein kleines eigenes Skript, das die Meldungen ohne
Einordnung einem Modell gibt und zurückschreibt, was das Modell liefert,
auf Ihrem Rechner. Es hält sein eigenes benanntes Token, und das Modell
hält das Token nie: Das Modell gibt dem Skript JSON zurück, und das Skript
schreibt Einordnungen und sonst nichts (ADR-0056 §7).

1. Geben Sie dem Labeller ein eigenes Token: Ergänzen Sie
   `PORTFOLIXIR_API_TOKENS` um einen Eintrag wie `labeller=<token>`
   (erzeugt mit `openssl rand -base64 48`) und starten Sie die Anwendung
   neu. Jede Einordnung, die er schreibt, steht unter diesem Namen im
   Journal.
2. Das Skript liest die Meldungen ohne Einordnung seiner Prompt-Version
   (`GET /api/v1/news/unlabeled?prompt_version=…`), gibt sie dem Modell als
   Daten und schreibt jede Einordnung, die es zurückbekommt
   (`PUT /api/v1/news/labels`). Der Schreibzugriff ist geschlossen: Jedes
   Feld außerhalb des Schemas einer Einordnung wird abgelehnt, sodass eine
   Einordnung nichts zuordnen, verbergen oder sonst ändern kann.
3. Oder Sie betreiben dafür den MCP-Begleitdienst über stdio mit
   `PORTFOLIXIR_MCP_PROFILE=label` und diesem Token als
   `PORTFOLIXIR_API_TOKEN`: Das Profil `label` listet nur diese beiden
   Tools. Lassen Sie den Begleitdienst Ihres Agenten auf `read`, `book` oder
   `full`, die sie nicht listen.
4. Ändern Sie den Prompt, ändern Sie `prompt_version`: Die Lesezugriffe
   folgen der Version der zuletzt angelegten Einordnung, und die Meldungen
   der neuen Version kommen ohne Einordnung zurück, bis sie eingeordnet
   sind. Betreiben Sie eine Prompt-Version zur Zeit: Zwei Labeller mit
   verschiedenen Versionen lassen jeden Lesezugriff dem folgen, der zuletzt
   schrieb (eine offene Frage der Ergänzung von ADR-0056 vom 2026-11-09,
   D10).

Die Einzelheiten beider Aufrufe stehen in
[API und MCP](integration/api-and-mcp.html#news-labels-adr-0056-7).

## Imports

Die Imports-Seite akzeptiert Portfolio-Performance-Transaktionsexporte im Format
CSV oder JSON v1. Dateien werden in eine Vorschau geparst, bevor Datensätze
gespeichert werden. Die Vorschau zeigt übersetzte Transaktionsart-Labels, die
Datensätze, die angelegt würden, und Konto-/Depotzuordnungen für fehlende Ziele.

Statt nach einem Zielportfolio zu fragen, bietet die Vorschau einen optionalen
**Bucket-Tag** für die Konten an, die der Import anlegen wird: *Optional: ein
Bucket-Tag für die Konten, die dieser Import anlegt.* Das Feld beginnt leer,
und bleibt es leer, bleiben die neuen Konten ohne Tag, und es entsteht kein
Bucket. Gib einen Namen wie `PP Import` ein, um die importierten Konten
später wiederzufinden, oder den Namen eines bestehenden Buckets, um ihn
wiederzuverwenden. Konten, die bestehenden Einträgen zugeordnet sind,
behalten ihre aktuellen Tags, und ein Import, der keine neuen Konten anlegt,
erzeugt keinen Bucket; eine Datei ohne Neues zeigt das Feld gar nicht. Die
interne Portfolio-Bindung geschieht automatisch und erfordert nie eine Auswahl
(siehe den Abschnitt Portfolios). Auf einer Instanz, die noch keinen
Portfoliodatensatz hält, sagt die Vorschau das unter dem Quellformat: *Noch
kein Portfoliodatensatz: Der Import legt „Default“ (EUR) an und bucht darin.*
Der Datensatz erscheint danach unter **Portfoliodatensätze (Kompatibilität)**
auf Konten & Depots, und das Ergebnis nach dem Import nennt ihn noch einmal:
*Der Import hat den Portfoliodatensatz „Default“ (EUR) angelegt und darin
gebucht.*

**Was die Bestätigung bucht** (seit Sprint 35, Issue #1491): Unter den
Zahlen der Einträge, Wertpapiere, Konten und Depots nennt die Vorschau, was
**Import bestätigen** buchen wird, sodass eine falsch gelesene Zahl zu
sehen ist, bevor sie ankommt: Eine Einzahlung, die die Datei mit
1.500.000,00 angibt, wo 1.500,00 gemeint war, steht in Summe und größtem
Betrag ihrer Zeile. Die Tabelle hat eine Zeile je Art und Währung, mit den
Spalten *Art*, *Anzahl*, *Summe* und *Größter Betrag*. Jeder Betrag trägt
das Vorzeichen, mit dem die Buchung ihr Konto bewegt — eine Einzahlung oder
ein Verkauf bringt Geld herein, ein Kauf oder eine Entnahme nimmt es
heraus —, und eine Umbuchung steht mit ihrem sendenden Bein. Eine Art, die
kein Geld bewegt, etwa eine Einlieferung oder eine Wertpapierumbuchung, hat ihre
Anzahl und „—“ für ihre Beträge. Beträge werden nie über Währungen hinweg
addiert: Eine Art in zwei Währungen hat zwei Zeilen, die zweite mit leerer
Art-Zelle auf dem Bildschirm (ein Screenreader nennt die Art trotzdem). Die
Zeile unter der Tabelle sagt, was gezählt ist: *Nur die neuen Buchungen,
unter der aktuellen Zuordnung. Bereits importierte, zurückgehaltene und
interne Umbuchungen sind nicht dabei. Beträge so, wie sie das Konto
bewegen.* Die Zahlen kommen aus demselben Probelauf, der die
Zuordnungszeilen zählt, und folgen also der Zuordnung: Eine geänderte Wahl
zählt sie neu, die Tabelle und jede Kontozeile werden dabei blass, und nach
einer halben Sekunde trägt die Tabelle *vor der Wahl gezählt · wird neu
berechnet*. Bevor die erste Zählung geantwortet hat, steht nur *Beträge
werden gezählt · wird neu berechnet*; ein angehaltener Probelauf (ein
Konto ist noch zu entscheiden, oder eine andere Änderung läuft) zeigt keinen
Betrag und sagt das; eine Datei ohne Neues lautet *Nichts: Die Bestätigung
bucht keine neue Buchung.* Wie überall verbirgt der Privatsphäre-Modus jeden
Betrag; die Arten und die Anzahlen bleiben. Auf dem Telefon rollt die
Tabelle in ihrem eigenen Rahmen, und ihre Art-Spalte bleibt am linken Rand.

Parser-Warnungen erscheinen in einer Notiz **Achtung** unter der Tabelle
*Was die Bestätigung bucht*, mit einer scrollbaren Liste der Zeilen und
einem Kopier-Button. Der
kopierte Text nutzt stabile `Zeile N: Meldung`-Zeilen, sodass die Diagnose
beim Quell-Export verbleiben kann. In einer CSV-Datei ist *Zeile N* die Zeile,
die eine Tabellenkalkulation zeigt, die Kopfzeile als Zeile 1, die erste
Buchung also Zeile 2; jede Liste der Vorschau und des Ergebnisses nennt eine
CSV-Zeile genauso. Ein JSON-Export hat keine Zeilen, die eine
Tabellenkalkulation zeigt: Er nummeriert seine Buchungen nach ihrem Platz in
seiner `transactions`-Liste, darum sagen eine JSON-Vorschau und ihr Ergebnis
stattdessen *Eintrag N* (*Eintrag N: Meldung*, *— Eintrag nicht übernommen*).
Das Anwenden des Imports ist atomar und
nutzt Inhalts-Hashes, um Duplikate bei erneutem Lauf zu überspringen. Ein
Datensatz ist die Ausnahme: Auf einer frischen Instanz legt der erste Import
das interne Default-Portfolio an und schreibt es fest, bevor er die Datei
bucht, damit jeder andere Schreibvorgang, der das Default-Portfolio
inzwischen auflöst, dasselbe findet; dieser Datensatz bleibt auch dann
bestehen, wenn der Import fehlschlägt. **Verwerfen** verlässt die Vorschau,
ohne zu importieren. **Verwerfen** ist deaktiviert, solange ein bestätigter
Import läuft (seit Sprint 35, Issue #1495): Es kann den Import weder
anhalten noch verbergen, darum wartet die Seite und zeigt dann das Ergebnis
des Imports.

### Was eine Portfolio-Performance-CSV voraussetzt

Der CSV-Weg liest den deutschen Export von Portfolio Performance. Er hat zwei
Voraussetzungen und zwei Annahmen, die für das stehen, was die CSV nicht sagen
kann:

- **Nur deutsche Spaltennamen und Typ-Bezeichnungen.** Die Kopfzeile nennt die
  Spalten auf Deutsch (`Datum`, `Typ`, `Wertpapier`, `Stück`, `Kurs`, `Betrag`,
  `Gebühren`, `Steuern`, `Konto`), jede Zeile trägt eine deutsche
  Typ-Bezeichnung (`Kauf`, `Verkauf`, `Dividende` und so weiter), und Zahlen
  stehen im deutschen Format (`1.234,56`). Ein Export aus einem englisch
  eingestellten Portfolio Performance nennt seine Spalten auf Englisch und wird
  als Ganzes abgelehnt, mit den fehlenden Spalten benannt (*CSV-Spalten fehlen:
  Datum, Typ, …*): Portfolio Performance auf Deutsch umstellen und erneut
  exportieren.
- **Zahlen nur in deutscher Schreibweise** (Issue #1491). Eine Zahlenzelle
  (`Stück`, `Kurs`, `Betrag`, `Gebühren`, `Steuern`, `Gesamtpreis`) wird
  gelesen, wenn sie aus Ziffern mit einem Punkt zwischen je drei Ziffern
  (`1.234.567`) oder ganz ohne Punkt (`1234567`) besteht, danach wahlweise ein
  Komma und die Nachkommastellen (`1.234,56`, `0,40`), mit einem wahlweisen
  Minus davor; eine mit Punkten gruppierte Zahl beginnt nie mit einer
  Nullgruppe, denn die deutsche Schreibweise schreibt keine. Jede andere Zelle
  wird abgelehnt, nie geraten: `1,234.56`, `1.5`, `12.34` und `0.125` machen
  ihre Zeile jeweils zu einem Zeilenfehler, *Zahl 1,234.56
  ist nicht lesbar oder außerhalb des Bereichs*, der die Zelle so nennt, wie die
  Datei sie schreibt, und der Rest der Datei erscheint in der Vorschau. Bis
  Sprint 33 löschte der Import jeden Punkt und las jedes Komma als
  Dezimalzeichen, sodass diese drei als 1,23456, 15 und 1234 gebucht wurden
  (und `0.125` als 125);
  eine Datei, die vorher importiert wurde, kann deshalb jetzt Zeilenfehler
  zeigen, und genau das ist gewollt: die Datei in deutscher Schreibweise
  schreiben und erneut ablegen. Eine Zelle, die in beiden Schreibweisen gültig
  ist, etwa `1.500`, wird deutsch gelesen, als eintausendfünfhundert.
- **Jede Zeile in EUR.** Die CSV hat keine Währungsspalte: Jeder Betrag wird
  als Euro gelesen, und die Geldkonten und Wertpapiere, die der Import aus ihr
  anlegt, sind EUR.
- **Wertpapiere nur über den Namen.** Die CSV enthält keine ISIN, WKN und
  kein Tickersymbol, also ordnet der Import ein Wertpapier allein über seinen
  Namen zu, die letzte Stufe der Zuordnungsleiter (siehe „Wertpapier-Matching
  und der Zuordnungsschritt“ unten). Ein in Portfolio Performance umbenanntes
  Wertpapier wird nicht gefunden und als neues angeboten, das du in der
  Vorschau umordnen kannst; zwei Wertpapiere mit einem Namen sind eine
  Entscheidung, nach der die Vorschau fragt.

**Betrag ist der Bruttowert, Gesamtpreis das Geld.** Portfolio Performance
schreibt in den `Betrag` einer Zeile den Wert vor Gebühren und Steuern und in
den `Gesamtpreis` das Geld, das geflossen ist. Bei den Typen, die Geld vom
Konto abziehen (*Kauf*, *Entnahme*, *Gebühren*, *Steuern*, *Umbuchung
(Ausgang)*), ist der Gesamtpreis der Betrag zuzüglich `Gebühren` und
`Steuern`; bei den Typen, die Geld gutschreiben (*Verkauf*, *Dividende*,
*Zinsen*, *Einlage*, *Steuerrückerstattung*, *Umbuchung (Eingang)*), ist er
der Betrag abzüglich beider. Negative Steuern zählen mit ihrem Vorzeichen.
Der Import bucht den Gesamtpreis und prüft ihn auf den Cent gegen Betrag,
Gebühren und Steuern. Eine Zeile, in der sie nicht zusammenpassen, bleibt mit
einer Parser-Warnung draußen, die die Zellen so zitiert, wie die Datei sie
schreibt, und den Gesamtpreis nennt, den sie ergeben, in der Schreibweise der
Datei — bei einem *Kauf*: *Gesamtpreis 1.510,00 passt nicht zu Betrag
1.502,50 und Gebühren 2,50 (erwartet 1.505,00) — Zeile nicht übernommen*; der
Import rät nicht, welche Zelle falsch ist. Eine Zeile mit leerem Gesamtpreis, und jede Zeile einer Datei ohne diese
Spalte, wird als von einem Konverter geschriebene Datei gelesen und bucht
ihren Betrag als Geld: So lehrt es der Prompt `import_converter`. Eine
Steuererstattung, die ein negativer Wert in `Steuern` abspaltet, wird neben
ihrer Zeile gebucht, und beide zusammen bewegen den Gesamtpreis, in einer
Konverter-Zeile den Betrag (siehe „Eine negative Steuer in einer Zeile“
unten).

Ein Export, der importiert wurde, bevor Portfolixir den Gesamtpreis las,
behält seine Inhalts-Hashes, also bucht ihn erneut abzulegen nichts. Seine
Zeilen behalten den Bruttowert aus Portfolio Performance als Geld: Jede Zeile
mit Gebühren oder Steuern liegt um genau diese daneben, und ihr Geldkonto mit
ihr. Dieselbe Datei erneut abzulegen, listet diese Zeilen in der Vorschau
auf, und diese Liste zu bestätigen, korrigiert sie (siehe
[Bereits importiert, mit anderem Betrag](#bereits-importiert-mit-anderem-betrag)
unten).

Für andere Währungen und die Zuordnung über die ISIN exportiere **JSON v1**:
Es trägt eine Währung je Zeile und je Wertpapier ISIN, WKN und Tickersymbol.

### Eine negative Steuer in einer Zeile

Portfolio Performance kann eine Steuererstattung innerhalb einer Buchung
festhalten, als negative Steuer: ein Verkauf, dessen Verlust Steuer erstattet,
oder eine Dividende, deren einbehaltene Steuer korrigiert wurde. Der Import
bucht sie in jedem Format als **Steuererstattung neben ihrer Buchung**. Das
Geld der Zeile enthält die Erstattung schon (der `amount` einer JSON-Zeile,
der `Gesamtpreis` einer CSV-Zeile, der `Betrag` einer von einem Konverter
geschriebenen Zeile), also wird der Buchung selbst dieses Geld abzüglich der
Erstattung gutgeschrieben, bei einem Kauf zuzüglich der Erstattung belastet.
Beide zusammen bewegen genau das Geld der Zeile, und jedes Konto endet auf
dem Saldo, den Portfolio Performance zeigt. Ein JSON-Handel erhält seinen
Kurs aus dem Bruttowert, wie Portfolio Performance ihn bildet, also lässt das
realisierte Ergebnis eines Verkaufs die Erstattung draußen: Die Erstattung ist
ein eigener Ertrag.

Eine Gutschrift, die nach Abzug der Erstattung nichts oder weniger buchen
würde (eine wertlose Position, zu einem symbolischen Kurs verkauft, deren
Verlust Steuer erstattet), bleibt mit einer Parser-Warnung draußen, wie unten
beschrieben, deren Abhilfe lautet: den Verkauf von Hand buchen, die
Erstattung als eigene Steuererstattung. Das eigene Geld eines Verkaufs muss
über null liegen, also heißt „von Hand“ drei Buchungen: der Verkauf zu seinem
`Betrag`, ohne Gebühren und Steuern; seine `Gebühren` als Gebührenbuchung;
und die Erstattung als Steuererstattung. Zusammen bewegen sie den
`Gesamtpreis` der Zeile. Für eine Zeile mit Betrag 7,50, Gebühren 9,90,
Steuern -12,40 und Gesamtpreis 10,00 heißt das: der Verkauf mit 7,50
gutgeschrieben, die Gebühr mit 9,90 belastet und die Erstattung mit 12,40
gutgeschrieben, 7,50 - 9,90 + 12,40 = 10,00.

Noch bucht keine Maske eine Gebühr oder eine Steuererstattung (Issue #1206).
Buche sie als Zeilen einer CSV in der deutschen Form des Exports, je eine
Zeile, oder über die API (`POST /api/v1/transactions` mit den Typen `sell`,
`fee` und `tax_refund`) oder den MCP-Begleiter
(`portfolixir.transactions.create`):

```text
Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
2024-06-14 15:30:00;Verkauf;Arbolia Inc.;750;0,01;7,50;;;7,50;Test-Depot;Test-Cash;;
2024-06-14 15:30:00;Gebühren;;;;9,90;;;9,90;Test-Cash;;;
2024-06-14 15:30:00;Steuerrückerstattung;;;;12,40;;;12,40;Test-Cash;;;
```

Gib den Zeilen Datum, Wertpapier, Stückzahl und Konten der zurückgewiesenen
Zeile, lege die Datei wie einen Export ab und ordne ihr Depot und ihr
Verrechnungskonto denen zu, auf denen der Verkauf bucht. Wurde eine solche
Zeile importiert, bevor Portfolixir sie zurückwies, sagt ihre Warnung
stattdessen, dass sie bereits importiert ist, und verweist auf ihre Zeile
unter „Bereits importiert, mit anderem Betrag“, wo ihre Beträge und die
Abhilfe von Hand stehen (siehe unten): nicht noch einmal erfassen.

**Eine Lieferung oder Umbuchung mit Steuererstattung.** Eine negative Steuer
auf einer Ein- oder Auslieferung, einer Wertpapierumbuchung oder einer
Umbuchung wird mit einer Parser-Warnung ausgelassen, in jedem Format, und der
Rest der Datei wird importiert. Eine Lieferung oder Wertpapierumbuchung bewegt
kein Geld, die Erstattung hätte also kein Konto; eine Umbuchung bewegt ihr
Geld zwischen zwei Konten, und eine von ihr abgespaltene Erstattung landete
nur auf einer Seite, das empfangende Konto um die Erstattung zu hoch.
Portfolio Performance bewegt für eine Lieferung kein Geld und für eine
Umbuchung nur ihren Betrag. Die Warnung nennt die Zeile und was zu tun ist:
die Lieferung oder Umbuchung ohne die Erstattung von Hand buchen (eine
Umbuchung mit dem Betrag, den Portfolio Performance als bewegt zeigt, dem
`Gesamtpreis` einer CSV-Zeile oder dem `amount` einer JSON-Zeile) und, nur
wenn Geld geflossen ist, das als eigene Steuererstattung. Bisher ließ eine
solche Lieferung die ganze Datei beim Bestätigen scheitern. Eine so früher
importierte Umbuchung sagt stattdessen, dass sie bereits importiert ist, und
verweist auf ihre Zeile unter „Bereits importiert, mit anderem Betrag“: nicht
noch einmal buchen.

**Eine Gebührenerstattung.** Eine JSON-Zeile mit einer negativen Gebühr wird
mit einer Parser-Warnung ausgelassen, bis Portfolixir eine Art für eine
erstattete Gebühr hat (Issue #1177). Die Warnung nennt die erstattete Gebühr
und die Gebühren abzüglich der Erstattung, die Nettogebühr, die Portfolio
Performance zeigt: die Zeile mit dieser Nettogebühr von Hand buchen, mit dem
Geldbetrag, den Portfolio Performance zeigt. Ist die Erstattung größer als die
Gebühren, läge die Nettogebühr unter null, was das Hauptbuch ablehnt: die
Warnung sagt dann, was einzugeben ist, um den `amount`, den Gesamtpreis, ohne
Gebühr zu buchen. Die Buchungsmaske bucht einen Kauf oder Verkauf in der
Währung seines Wertpapiers als Stück × Kurs, die Warnung nennt also den Kurs,
den Gesamtpreis geteilt durch die Stückzahl (1.003,00 für 10 Stück: der Kurs
100,30); ein Kauf oder Verkauf über Währungen hinweg nimmt den Gesamtpreis als
Abrechnungsbetrag; jede andere Buchung als ihren Geldbetrag. Bisher zählte der Import die erstattete Gebühr zu den Gebühren: ein
solcher Kauf buchte seinen Geldbetrag richtig, aber eine zu hohe Gebühr und
einen zu niedrigen Kurs. Eine so früher importierte Zeile sagt, dass sie
bereits importiert ist, und nennt ihre gespeicherten Gebühren, die vorerst
bleiben, wie sie sind. Nur wenn dieselbe Zeile auch eine negative Steuer
trägt, weicht ein gespeicherter Kontobetrag ab: Die Zeile steht dann unter
„Bereits importiert, mit anderem Betrag“, ihre Warnung verweist dorthin, und
ihre Abhilfe setzt den Betrag der Buchung von Hand und lässt ihre Gebühren.
Eine CSV ist nicht betroffen: die `Gebühren` von Portfolio Performance
verrechnen die Gebührenposten, eine Zeile, deren Posten unter null fallen,
scheitert also an der `Gesamtpreis`-Prüfung oben, und eine negative `Gebühren`
eines Konverters gilt als ihre Gebühr.

**Eine abgelehnte Zeile, die schon gebucht ist** (Issue #1219). Wurde die
Abhilfe einer Warnung befolgt und die Lieferung, die Umbuchung oder die Zeile
mit Gebührenerstattung von Hand gebucht, findet ein erneutes Ablegen
desselben Exports diese Buchung an ihren Zahlen: Datum, Art, Wertpapier,
Konten, Stückzahl und der Geldbetrag, den Portfolio Performance zeigt. Die
Warnung behält ihren Grund und sagt anstelle der Abhilfe *— bereits gebucht:
Kauf vom 03.03.2026, Arbolia Inc., 10 Stück, -1.003,00 EUR auf Test-Cash,
von Hand erfasst. Die Buchung nicht noch einmal erfassen.* Eine Buchung aus
einem früheren Export, der sich seither verschoben hat (eine Uhrzeit, eine
hinzugekommene ISIN), wird ebenso gefunden und heißt *importiert*. Zwei
Buchungen mit denselben Zahlen werden beide genannt, keine wird gewählt:
prüfen, welche die der Zeile ist. Eine Gutschrift, die nichts oder weniger
buchen würde, behält ihre Abhilfe, weil ihre Buchung von Hand einen
Geldbetrag bewegt, den die Datei nicht nennt.

Eine Historie, die importiert wurde, bevor Portfolixir die Erstattung aus
ihrer Buchung nahm, hat eine solche Erstattung doppelt gezählt, neben einer
Buchung, die sie schon enthielt, und einen JSON-Verkauf mit ihr bewertet.
Denselben Export erneut abzulegen, bucht nichts doppelt. Um diese Buchungen
zu korrigieren, lege den Export erneut ab, oder einen frischen Export
derselben Historie aus Portfolio Performance, und bestätige den
Korrekturabschnitt, den seine Vorschau zeigt (siehe
[Bereits importiert, mit anderem Betrag](#bereits-importiert-mit-anderem-betrag)
unten).

### Dateien und Zeilen, die die Vorschau ablehnt

Eine Datei, die die Vorschau nicht sicher halten kann, wird als Ganzes
abgelehnt, bevor etwas für den nächsten Besuch aufbewahrt wird. Der Grund steht
mit seiner Abhilfe im Meldungsband über dem Ablagefeld, und das Ablagefeld
nimmt sofort die nächste Datei:

- **Eine Datei, die nicht in UTF-8 kodiert ist**, wie sie oft entsteht, wenn
  eine Tabellenkalkulation einen Export neu gespeichert hat: in Portfolio
  Performance neu exportieren und die Datei ablegen, ohne sie vorher in einer
  Tabellenkalkulation zu öffnen.
- **Eine Datei mit zu vielen unterschiedlichen Konto-, Depot- oder
  Wertpapiernamen** für eine Vorschau, weit mehr, als ein gewöhnlicher Export
  enthält: in Portfolio Performance kleinere Exporte anlegen, etwa je Konto
  oder Depot, und nacheinander importieren.
- **Eine Datei, die mehr Einträge ergibt, als der Import fasst**, gezählt
  jede Zeile und jede Steuererstattung, die eine Zeile abspaltet: den Export in
  Portfolio Performance teilen, etwa nach Jahren.

Eine einzelne Zeile, die der Import nie buchen könnte, ist stattdessen eine
Parser-Warnung: Sie steht mit ihrer Zeilennummer in der Notiz, zählt nicht
zu den Einträgen, und der Rest der Datei wird angezeigt und importiert. Ein
Wertpapiereintrag, der nichts benennt (kein Name, keine ISIN, WKN oder kein
Ticker), ist eine solche Zeile: *Wertpapier ohne Name und ohne ISIN — Zeile
nicht übernommen*. Ebenso eine Zeile mit einem Wert, den keine Spalte des
Ledgers hält (ein Betrag, eine Gebühr, eine Steuer, eine abgespaltene
Steuererstattung oder ein abgeleiteter Kurs mit mehr Stellen vor dem Komma,
als die Spalte nach dem Runden auf ihre Nachkommastellen fasst), eine Zahl, die
der Parser nicht lesen kann, eine CSV-Zeile, deren Gesamtpreis nicht zu Betrag,
Gebühren und Steuern passt (siehe oben), und eine Transaktion mit mehr
Gebühren- und Steuerpositionen, als eine Buchung trägt: Jede wird mit Feld und
Zeile benannt und lässt den Import nach dem Bestätigen nie scheitern. Diese
Zeilen bleiben ebenso draußen, jede mit ihrer Zeile benannt:

- **Eine Zeile, deren ISIN keine gültige ISIN ist** (Form oder Prüfziffer,
  auch ein Buchstabe aus einer anderen Schrift), damit ein Doppelgänger nie zu
  einem zweiten Wertpapier wird. Ein Eintrag nur mit WKN oder nur mit Ticker
  ist ein Wertpapier wie jedes andere und wird über die Zuordnungsleiter unten
  aufgelöst.
- **Eine Umbuchung, die kein Konto nennt, auf das sie buchen könnte.** In
  einer CSV braucht eine Umbuchungszeile `Konto` und `Gegenkonto`, für Geld
  oder Stücke, auf jeder Seite: *Umbuchung ohne Gegenkonto — Zeile nicht
  übernommen*, *Umbuchung ohne Konto — Zeile nicht übernommen*. In JSON v1
  ist ein `CASH_TRANSFER` ohne `otherAccount` oder ein `SECURITY_TRANSFER`
  ohne `otherPortfolio` der erste dieser Fälle. Eine Umbuchung, die auf
  beiden Seiten dasselbe Konto nennt, gehört nicht hierher: Sie ist eine
  interne Umbuchung und wird übersprungen und aufgeführt, wie unten
  beschrieben.
- **Ein CSV-*Kauf* oder -*Verkauf* mit leerem `Gegenkonto`**, dem
  Verrechnungskonto, gegen das der Handel abgerechnet wird: *Kauf ohne
  Gegenkonto — Zeile nicht übernommen* oder *Verkauf …*.
- **Eine Gutschrift, die nichts oder weniger buchen würde**: ein Verkauf, eine
  Dividende, Zinsen, eine Einlage oder eine Steuerrückerstattung, deren Geld
  nach Abzug der abgespaltenen Steuererstattung (siehe „Eine negative Steuer
  in einer Zeile“ oben) oder schon für sich 0 oder weniger ist. Der Import
  bucht nur einen positiven Betrag, würde die Zeile also sonst überspringen,
  und die Position eines Verkaufs bliebe im Bestand: *Verkauf mit
  Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 —
  Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als
  eigene Steuererstattung.*, ohne Erstattung *Verkauf mit Gesamtpreis -4,90:
  Dem Verkauf bliebe nichts — Zeile nicht übernommen. Den Verkauf von Hand
  buchen.* Jede andere Gutschrift heißt *Buchung*, wo ein Verkauf *Verkauf*
  heißt (*Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile
  nicht übernommen. Die Buchung von Hand erfassen.*). Eine Konverter-Zeile
  nennt ihren `Betrag`; eine JSON-Zeile nennt ihren `amount` als
  Gesamtpreis, ihre Zahlen in der Schreibweise der Seite (*20,10*, auf
  Englisch *20.10*), die einer CSV-Zeile so, wie die Datei sie schreibt.
- **Eine Lieferung oder Umbuchung mit Steuererstattung** (siehe „Eine
  negative Steuer in einer Zeile“ oben), in jedem Format: *Einlieferung mit
  Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, die Erstattung
  hätte kein Konto — Zeile nicht übernommen. Die Einlieferung ohne sie von
  Hand buchen; ist Geld geflossen, das als eigene Steuererstattung.* Eine
  Auslieferung und eine Wertpapierumbuchung lauten ebenso in ihren eigenen
  Worten; eine Umbuchung, gleich welche Seite, lautet *Umbuchung mit
  Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei Konten,
  eine abgespaltene Erstattung landete nur auf einer Seite — Zeile nicht
  übernommen. Die Umbuchung ohne sie von Hand buchen; ist Geld geflossen,
  das als eigene Steuererstattung.*
- **Eine JSON-Zeile mit einer negativen Gebühr**, eine Gebührenerstattung:
  *Buchung mit einer negativen Gebühr (-2,00): Eine Gebührenerstattung bucht
  der Import noch nicht — Zeile nicht übernommen. Die Buchung von Hand
  erfassen, mit den Gebühren abzüglich der Erstattung (3,00).* Ein Verkauf
  lautet *Verkauf … Den Verkauf von Hand buchen, …*. Sie wird vor den
  Gründen oben genannt.
- **Eine JSON-Zeile einer Art, die auf ein Wertpapier bucht, ohne eines**
  (Issue #1305): ein `DIVIDEND`, `PURCHASE`, `SALE`, `INBOUND_DELIVERY`,
  `OUTBOUND_DELIVERY` oder `SECURITY_TRANSFER` ohne `security`, *Dividende
  ohne Wertpapier — Zeile nicht übernommen*, jede Art in ihren eigenen
  Worten. Bisher sah eine solche Zeile in der Vorschau unauffällig aus, und
  das Bestätigen lehnte dann die ganze Datei ab. Zinsen, Gebühren und
  Steuern buchen mit oder ohne Wertpapier.
- **Eine JSON-Zeile, die Geld bewegt, mit negativem `amount`** (Issue
  #1307): Portfolio Performance schreibt den Betrag ohne Vorzeichen, die Art
  trägt es. *Entnahme mit negativem Betrag (-10,00): den Betrag ohne
  Vorzeichen angeben, die Art trägt es — Zeile nicht übernommen*, jede Art
  in ihren eigenen Worten. `10.00` schreiben und die Datei erneut ablegen.
  Sie wird vor den Gründen oben genannt.
- **Eine JSON-Zeile, deren `time` der Parser nicht lesen kann** (Issue
  #1306): *Uhrzeit „9:15 AM“ nicht lesbar: HH:MM oder HH:MM:SS angeben —
  Zeile nicht übernommen*. Die Uhrzeit gehört zu dem, was zwei Buchungen
  unterscheidet; als keine Uhrzeit gelesen, zählten zwei Zeilen desselben
  Tages, die sich nur darin unterscheiden, als eine Buchung. Sie als `09:15`
  oder `09:15:00` schreiben und die Datei erneut ablegen; eine Zeile ohne
  Uhrzeit oder mit leerer wird wie bisher importiert.
- **Eine CSV-Zeile, deren Uhrzeit in `Datum` der Parser nicht lesen kann**
  (Issue #1370): *Uhrzeit „9:15 AM“ nicht lesbar: HH:MM:SS angeben — Zeile
  nicht übernommen*, aus demselben Grund. `Datum` so schreiben, wie
  Portfolio Performance es schreibt, `2025-03-03 09:15:00`, und die Datei
  erneut ablegen; ein `Datum` ohne Uhrzeit oder mit leerer wird wie bisher
  importiert, ebenso jede Uhrzeit, die der Import bisher gelesen hat. Eine
  Uhrzeit ohne Sekunden, `09:15`, wird ebenfalls abgelehnt: Der Import las
  sie bisher als keine Uhrzeit, eine früher daraus importierte Zeile ist
  also ohne gespeichert, und sie jetzt zu lesen, buchte diese Zeile ein
  zweites Mal.
- **Eine JSON-Zeile, deren Währung Portfolixir nicht unterstützt**, benannt so,
  wie die Datei sie schreibt, in Großbuchstaben: *Währung „EURO“ wird nicht
  unterstützt — Zeile nicht übernommen* für die Währung der Buchung und
  *Wertpapierwährung „XEU“ wird nicht unterstützt — Zeile nicht übernommen*
  auf jeder Zeile, die ein Wertpapier in einer solchen Währung nennt.
  Portfolixir unterstützt die Währungen, die der Wertpapier-Dialog unter
  *Währung* anbietet (EUR, USD, GBP, CHF, die übrigen dort gelisteten
  ISO-Codes und GBX für Pence). Ein echter Code außerhalb dieser Liste, etwa
  THB, wird wie ein falsch geschriebener abgelehnt, weil nichts in der Instanz
  ihn bewerten könnte: den Code mit dieser Liste abgleichen und damit rechnen,
  dass solche Zeilen draußen bleiben, während der Rest der Datei importiert
  wird. Eine Zeile ohne Währung oder mit leerer bucht weiter in der Vorgabe,
  EUR; ein klein geschriebener Code wie `usd` wird als `USD` gelesen. Eine
  CSV-Zeile bucht in EUR und wird nie wegen ihrer Währung abgelehnt.

Ein JSON-Wertpapier, dessen Ticker der Katalog ablehnen würde (ein
Leerzeichen, `/`, `?`, `#`, `%`, nur Punkte oder mehr als 64 Zeichen), wird
ohne ihn importiert: Eine Parser-Warnung nennt das Wertpapier, jede Zeile der
Datei wird importiert, und der Ticker lässt sich danach am Wertpapier
erfassen.

Eine Vorschau wird für den nächsten Besuch (Sprachwechsel, Neuladen) erst
aufbewahrt, wenn sie einmal angezeigt wurde, und nur, solange sie dafür nicht
zu groß ist: Die Vorschau einer sehr großen Datei wird nicht aufbewahrt, und
der nächste Besuch zeigt wieder das Ablagefeld. Eine aufbewahrte Vorschau
kehrt so zurück, wie sie beim Ablegen der Datei berechnet wurde, mit den
seither vorgenommenen Korrekturen; das Bestätigen prüft sie erneut gegen den
aktuellen Datenbestand.

### Umbuchungen in einer Portfolio-Performance-CSV

Portfolio Performance benennt eine Umbuchung nach ihrer Seite: *Umbuchung
(Ausgang)* ist die Seite, die das Geld oder die Stücke verlassen, *Umbuchung
(Eingang)* die Seite, die sie erreichen. `Konto` ist immer das eigene Konto
oder Depot der Zeile, `Gegenkonto` die andere Seite. Eine Umbuchungszeile, die
ein Wertpapier nennt, bewegt Stücke zwischen zwei Depots; eine ohne Wertpapier
bewegt Geld zwischen zwei Verrechnungskonten. Der Import bucht jede Umbuchung
einmal, in der Richtung, in die sie ging:

- Der Export **Alle Buchungen** von Portfolio Performance schreibt nur die
  Ausgangsseite, eine Zeile je Umbuchung. Er ist der Export der Wahl.
- Die eigene Buchungsliste eines Kontos oder eines Wertpapiers in Portfolio
  Performance schreibt auch die Eingangsseite. Eine Datei, die nur diese Seite
  trägt, bucht die Umbuchung von `Gegenkonto` nach `Konto`.
- Eine Datei mit **beiden Seiten** einer Umbuchung, etwa aus den Listen zweier
  Konten zusammengesetzt, bucht sie einmal, aus der Ausgangszeile. Die
  Eingangszeile steht unter den Parser-Warnungen, mit der Zeile, aus der
  gebucht wurde. Zwei Seiten gehören nur zusammen, wenn Datum, Uhrzeit,
  Wertpapier, Stückzahl, Betrag und beide Namen übereinstimmen; zwei
  verschiedene Umbuchungen werden also nie eins. Eine Umbuchung zwischen
  Konten in zwei Währungen trägt zwei verschiedene Beträge und wird nicht
  gepaart; der CSV-Import bucht ohnehin nur in EUR, JSON v1 ist das Format für
  andere Währungen.

**Importe mit Release 2026.10.3 oder früher haben Umbuchungen anders
gelesen.** Drei Arten von Buchungen daraus sind falsch:

1. **Eine Umbuchung zwischen zwei Depots** aus dem Export Alle Buchungen
   wurde als Geldumbuchung zwischen zwei Verrechnungskonten mit den Namen der
   Depots gebucht, und die Stücke blieben im abgebenden Depot. Das Zeichen
   dafür ist ein Verrechnungskonto mit dem Namen eines Depots auf der Seite
   Konten.
2. **Eine Eingangsseite allein** wurde in der Gegenrichtung gebucht.
3. **Beide Seiten einer Umbuchung** wurden zweimal gebucht, je einmal in jede
   Richtung. Die beiden heben sich auf, also zeigt kein Saldo die Umbuchung.
   In der Buchungshistorie nach dem Typ *Umbuchung* filtern: Zwei Umbuchungen
   an einem Datum, mit einem Betrag, zwischen denselben zwei Konten in
   Gegenrichtung sind ein solches Paar.

Um eine früher importierte Datei zu prüfen, diese auf der Seite Importe erneut
ablegen. Eine bereits importierte Datei zeigt in der Vorschau *nichts
anzulegen*; eine Zeile, die die Vorschau jetzt als neu zählt, ist eine
Umbuchung, die der frühere Import anders gelesen hat (Fälle 1 und 2 und Fall 3
zwischen zwei Depots). Die
falsche Buchung vor dem Übernehmen entfernen: mit **Löschen…** in ihrem
Zeilenmenü in der Historie oder über die API oder den MCP-Begleiter löschen
(`DELETE /api/v1/transactions/:id`, `portfolixir.transactions.delete`), dann
die Datei übernehmen, die die
Umbuchung so bucht, wie sie ging. Ein Verrechnungskonto mit dem Namen eines
Depots hält danach nichts mehr und kann gelöscht werden. Fall 3 zwischen zwei
Verrechnungskonten braucht keinen erneuten Import: die Buchung in der falschen
Richtung löschen; die Ausgangszeile der Datei bleibt die bereits importierte.
Fall 3 zwischen zwei Depots hat beide Seiten als Umbuchungen der Art gebucht,
die Fall 1 beschreibt: beide löschen, dann die Datei übernehmen, die eine
Wertpapierumbuchung bucht. Ob eine Instanz solche
Buchungen hat, sagt Portfolixir nicht von selbst; die Prüfung oben ist Sache
des Betreibers.

### Was ein erneuter Import bewahrt

Das erneute Anwenden **desselben** Portfolio-Performance-Exports ist ein
**No-op per Inhalts-Hash**: Jede bereits vorhandene Transaktionszeile wird
als Duplikat übersprungen, kein Wertpapier wird doppelt angelegt, und nichts,
was nach dem ersten Import in Portfolixir gepflegt wurde, wird angefasst.
Auf synthetischen Fixtures verifiziert und als dauerhafter Regressionstest
festgehalten, überstehen die folgenden Dinge einen erneuten Import
unverändert, mit denselben ids und exakten Werten:

- Klassifizierungs-Zuordnungen (eigene Bäume und die Kategorien, in denen ein
  Wertpapier sitzt);
- jede Zielplan-Version mit ihren Kategorie- und Positionszielgewichten sowie
  das Cash-Ziel;
- die Notiz und die Attribute jedes Wertpapiers, einschließlich eigener
  Attributschlüssel;
- das Research-Log des Wertpapiers (die Einträge des Tabs „Research“ und der
  daraus abgeleitete Thesenstand);
- Wertpapier-ids und ihr `updated_at` — nichts wird stillschweigend
  überschrieben.

Ein **veränderter** erneuter Import (ein umbenanntes Wertpapier, ein erfasster
ISIN-Wechsel) hält dieselbe Garantie für die zugeordneten Wertpapiere; die eine
wirklich neue Buchung landet, sonst ändert sich nichts. Was diese Garantie
**nicht** abdeckt, ist eine in der Quelle geänderte Buchung: Eine bearbeitete
Transaktion hasht anders und wird als neue Zeile neben der alten importiert —
die alte Buchung von Hand entfernen oder korrigieren. Dieselbe Aussage steht
in der [API- und MCP-Referenz](integration/api-and-mcp.html), damit ein Agent
sie dort liest, wo er die Endpunkte liest.

### Was ein erneuter Import zuerst prüft (ADR-0050)

Der Inhalts-Hash jeder Zeile wird geprüft, **bevor irgendetwas aufgelöst oder
angelegt wird**. Eine Zeile, die die Datenbank schon hält, steht bei den bereits
gebuchten Datensätzen und legt nichts an: kein Wertpapier, kein Konto, keine
Transaktion. Dasselbe gilt für eine Zeile, die eine Zusammenführung entfernt
hat: Ihr Hash bleibt als **stillgelegter Inhalts-Hash** erhalten, und das
Ergebnis nennt ihn so.

Verrechnungskonten und Depots entstehen **mit ihrer ersten importierten
Buchung**, nie vorab. Ein Konto, das auf *+ Neu anlegen* zugeordnet ist und
dessen Zeilen alle schon gebucht oder aus einem anderen Grund übersprungen
sind, wird nicht angelegt, und der Bucket-Tag landet auf genau den Konten, die
der Import angelegt hat. Ein importiertes Konto umzubenennen und denselben
Export erneut abzulegen, legt kein leeres Konto unter dem alten Namen an.

**Konten werden über den Namen gefunden, dann über einen früheren Namen.** Die
Vorschau belegt jedes Verrechnungskonto und Depot der Datei mit dem Konto
genau dieses Namens vor, sonst mit dem Konto, das ihn als früheren Namen trägt
(siehe [Konten und Depots](#konten-und-depots)). Eine Umbenennung behält den
bisherigen Namen, sodass auch ein Export, der sich in Portfolio Performance
verändert hat (eine andere Nachkommagenauigkeit, eine bearbeitete Buchung),
das umbenannte Konto findet und nichts doppelt bucht. Ein Name, den zwei
Konten tragen, wird mit nichts vorbelegt: Die Auswahl zeigt *Entscheiden…*,
und der Import wartet, bis das Konto gewählt ist; er rät nie. Wird eine
Vorbelegung auf ein Konto anderen Namens geändert, wird die Zuordnung
standardmäßig **gemerkt**: Der Name wird früherer Name dieses Kontos, den ein
Import selbst zuordnet, sobald eine Buchung unter dem Namen importiert ist
(siehe *Ein Name, unter dem nichts importiert ist* unten). Eine unveränderte
Vorbelegung merkt nichts. Ist der Name der Name eines anderen Kontos, gilt die Wahl nur für
diesen Import. Ist er früherer Name eines anderen Kontos, **verschiebt** das
Merken ihn, und die Zeile sagt das vor dem Bestätigen (*„X“ wird früherer Name
von A und ist dann kein früherer Name von B mehr*). Das Kästchen **Zuordnung
merken** der Zeile — angehakt und nur dort gezeigt, wo Sie eine Vorbelegung
geändert haben — lässt die Zuordnung für diesen Import allein gelten, wenn Sie
es abwählen. Wird ein in der Vorschau zugeordnetes Konto vor dem
Bestätigen zusammengeführt oder gelöscht, hält der Import an, bevor er etwas
schreibt, und die Kontenzuordnung wird neu vorbelegt.

**Ein Name, unter dem nichts importiert ist.** Konto- und Depotnamen gehen in
den Inhalts-Hash jeder Zeile ein; wird ein Konto oder ein Depot in Portfolio
Performance umbenannt und erneut exportiert, gleicht daher keine Zeile unter
dem neuen Namen einer gespeicherten Buchung. Gleicht keine Zeile eines Namens
einer gespeicherten Buchung, während die anderen Namen der Datei es tun, rät
die Vorschau nicht, wohin der Name gehört: Die Auswahl zeigt *Entscheiden…*,
gleich womit der Name sonst vorbelegt worden wäre — *+ Neu anlegen* oder ein
Konto, das ihn als Namen oder als früheren Namen trägt —, und die Zeile sagt
*Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen
dieser Datei schon. Wurde das Konto in Portfolio Performance umbenannt, hier
das bestehende Konto wählen, sonst „+ Neu anlegen“.* (bei einem Depot *das
bestehende Depot*). **Import bestätigen** wartet, bis Sie wählen, und der
Hinweis „Vor dem Import noch zuzuordnen“ darüber nennt die Zeile. Wählen Sie
das bestehende Konto, das umbenannt wurde: Seine früheren Buchungen werden als
bereits gebucht erkannt, nichts wird doppelt gebucht, und **Zuordnung merken**
(angehakt) behält den neuen Namen als früheren Namen dieses Kontos, den ein
Import selbst zuordnet, sobald eine Buchung unter dem neuen Namen importiert
ist. Ein früherer Name allein bürgt für nichts: eine spätere Datei, die unter
dem neuen Namen eine neue Buchung bringt, fragt noch einmal, und dasselbe
Konto erneut zu wählen, bucht weiterhin nichts doppelt. *+ Neu anlegen* bucht
die Zeilen auf ein neues Konto; wählen Sie es nur für ein Konto, das wirklich
neu ist. Ein erster Import und eine Datei, in der kein Name oder jeder Name
gespeicherten Buchungen gleicht, wird wie bisher vorbelegt.

Die Vorschau zählt zuerst nach Inhalts-Hash, dann im Hintergrund so, wie der
Import laufen wird. Bis diese Antwort da ist, bleibt eine solche Zeile
zurückgehalten, und ihre Zahl lautet *vorläufig · wird neu berechnet*. Ist
jede Buchung unter dem Namen bereits auf dem Konto gebucht, zu dem der Name
führt (ein erneuter Export mit verschobenen Uhrzeiten, ein Konto, das in
Portfolixir und in Portfolio Performance gleich umbenannt wurde, oder dieselbe
Datei noch einmal, nachdem Sie die Zuordnung gemerkt haben), wird die Zeile
mit diesem Konto vorbelegt, sobald die Zählung verfeinert ist, sofern Sie
nicht schon gewählt haben. Bricht die Zählung ab, etwa an einem Namen, den
zwei Konten tragen, oder weil im Portfolio gerade eine Umbenennung, eine
Zusammenführung oder ein anderer Import läuft, bleibt jede solche Zeile
zurückgehalten.

**Eine Datei, die bereits in ein anderes Portfolio importiert ist.** Die
Import-Seite bucht in Ihr Standardportfolio, und der Import erkennt eine
Buchung an ihrem Inhalt innerhalb eines Portfolios. Eine Datei, deren
Buchungen ein anderes Portfolio schon enthält — dort von einem Agenten, einem
Skript oder vor einem Wechsel des Standards importiert —, würde deshalb ein
zweites Mal buchen. Die Vorschau liest jedes Portfolio und hält solche
Buchungen zurück: An ihrem Kopf steht je Portfolio ein Hinweis, etwa
*Bereits im Portfolio „Anleihen“ importiert: 4 Einträge — nicht übernommen*,
der sich öffnet und sie auflistet (Datum, Art, Konto und Wertpapier,
Betrag). Die Zeilen der Zuordnung zählen sie als *4 Buchungen in „Anleihen“
importiert*, und eine Zeile ohne weitere Buchungen verlangt keine Wahl.
**Import bestätigen** bucht keine davon, und die Abschlussseite nennt sie
noch einmal. Führen Sie die Historie mit Absicht in beiden Portfolios,
schalten Sie unter dem Hinweis *Trotzdem übernehmen* ein: Das bucht die
ganze Gruppe ein zweites Mal, in Ihr Standardportfolio, und das andere
Portfolio behält seine. Jede Buchung wird dort trotzdem nur einmal gebucht;
ein erneutes Ablegen der Datei findet sie bereits importiert.

**Was jede Zeile des Zuordnungsschritts sagt.** Jedes Verrechnungskonto und
Depot der Datei zählt seine Buchungen: wie viele **bereits importiert** sind,
wie viele **interne Umbuchungen entfallen** und wie viele neu sind, oder
*nichts anzulegen*, wenn keine neu ist. Die Zählung ist das, was der Import
unter der Vorbelegung tun wird: Eine Buchung ist bereits importiert, wenn ihr
Inhalt einer früher gespeicherten gleicht oder wenn auf dem Konto, zu dem der
Name führt, schon eine Buchung mit demselben Tag, derselben Art und denselben
Beträgen steht — der Fall eines erneut gespeicherten Exports, nachdem Sie
zwei seiner Konten zusammengeführt haben —, und eine Umbuchung zwischen zwei
Namen, die jetzt zu einem Konto führen, entfällt. Ändern Sie eine Wahl (ein
anderes Konto, das Verrechnungskonto eines Depots, ein Wertpapier), zählt die
Vorschau unter Ihrer Wahl neu, sodass die Zeile sagt, was der Import dann
überspringt und bucht: Ein umbenanntes Konto, dem Konto zugeordnet, aus dem
es kam, lautet etwa *12 Buchungen bereits importiert · 1 neu*. Während diese
Zählung läuft, wird die Zahl der Zeile blass, und nach einer halben Sekunde
lautet sie *vor der Wahl gezählt · wird neu berechnet*. Unter seiner
Zählung sagt jedes Verrechnungskonto, auf dem die Bestätigung bucht, um wie
viel sich sein heutiger Saldo mit der Bestätigung bewegt, eine Zahl je
Währung (seit Sprint 35, Issue #1491): *Saldo bewegt sich um +1.499.195,00
EUR*. Das ist der Saldo, den die Seite Konten heute nach der Bestätigung
liest, weniger dem davor, eine Umbuchung auf ihren beiden Konten gezählt;
die Zahl wird mit der Tabelle blass, solange neu gezählt wird, und ein
Depot zeigt keinen Betrag. Weicht sie vom Geld ab, das die neuen Buchungen
bewegen, sagt eine zweite Zeile warum: *Die neuen Buchungen bewegen
+100,00 EUR. Davon nimmt der gesetzte Saldo vom \<Datum> +100,00 EUR auf.*
— ein gesetzter Saldo am oder nach dem Datum einer Buchung nimmt sie auf —
oder *Davon sind +250,00 EUR nach heute datiert und zählen erst ab ihrem
Datum.* Die Tabelle darüber summiert weiter das Geld der Buchungen selbst.
Eine Zeile, die Sie
geändert haben, behält ihre Wahl auch dann, wenn auf ihr nichts neu ist. Eine
Vorbelegung über einen früheren Namen sagt das unter der Auswahl. Eine Zeile,
von deren Buchungen keine neu ist, zeigt gar keine Auswahl: Sie sagt *Keine
Zuordnung nötig: Der Import bucht unter diesem Namen nichts*, behält das
Konto, dem sie zugeordnet wurde, und hält **Import bestätigen** nie auf. Zwei
Zeilen behalten ihre Auswahl trotzdem: ein Name, den die gespeicherte
Historie nie gesehen hat (oben), und ein Verrechnungskonto, mit dem ein Depot
mit neuen Buchungen abrechnet. Eine Datei ganz ohne Neues sagt das am Kopf
der Vorschau, zeigt keinen Bucket-Tag, und ihre Bestätigung bucht nichts. Zwei
Konten gleichen Namens werden in der Liste durch das unterschieden, was
abweicht — bei einem Verrechnungskonto seine verknüpften Depots, sonst seine
Währung, sonst der Tag, an dem es angelegt wurde; bei einem Depot sein
Verrechnungskonto —, und eine mehrdeutige Zeile nennt ihre Kandidaten ebenso.
Namen, die gleich gedruckt werden, gelten dort als ein Name, etwa einer mit
doppeltem Leerzeichen, obwohl der Import die Namen einer Datei exakt
vergleicht. *+ Neu anlegen* für einen Namen, den der Import nicht anlegen darf (der Name
eines anderen Kontos, ein früherer Name eines anderen Kontos oder der Name
mehrerer Konten), bleibt in der Liste, gesperrt, mit dem Grund, sodass nichts,
was Sie wählen, den Import am Ende scheitern lässt.

Umbenennungen von vor diesem Release werden ebenfalls gemerkt: das Update
spielt die Umbenennungen nach, die das Audit-Journal hält. Einen Namen, den
ein neueres Konto schon trägt (etwa ein leeres Konto, das ein früherer Import
unter dem alten Namen angelegt hat), protokolliert das Update und lässt ihn,
wo er ist; dieses Konto in das umbenannte zusammenzuführen, behebt das. Eine
Umbenennung, die älter ist als das Audit-Journal der Konten, hat keine Spur
hinterlassen; ihr alter Name wird einmal von Hand zugeordnet.

Eine **Umbuchung, deren beide Seiten auf dasselbe Konto oder Depot führen**
(etwa zwei Portfolio-Performance-Konten, die auf ein Portfolixir-Konto
zugeordnet sind), ist nichtig. Sie wird übersprungen und bei den internen
Umbuchungen mit Zeile, Art, Datum und beiden Namen aus der Datei aufgeführt,
und der Rest der Datei wird importiert; sie lässt nicht mehr den ganzen Import
scheitern.

Eine Datei, die nichts Neues bucht, deren Buchungen aber der
Korrekturabschnitt darunter korrigiert, sagt das am Ende der Notiz am Kopf der
Vorschau, mit einem Link zu diesem Abschnitt, damit *der Import legt nichts
an* nicht als *nichts zu tun* gelesen wird. Nach dem Import **stehen die
Zeilen, die die Vorschau abgelehnt hat, zuerst im Ergebnis**, jede mit ihrer
Abhilfe, wie die Parser-Warnungen sie sagten, damit eine abgelehnte Buchung,
die Sie noch von Hand erfassen müssen, nicht vergessen wird. Neben den
Datensätzen, die über eine frühere ISIN zugeordnet wurden, zählt das Ergebnis
die Buchungen, die ein Konto oder Depot über einen seiner früheren Namen
erreicht haben, je Name (*„Tagesgeld Extra“, jetzt Tagesgeld · 1 Buchung*).

Das Ergebnis listet jeden übersprungenen Datensatz, gruppiert nach der
Prüfung, die ihn übersprungen hat: eine identische, schon importierte Zeile
(gespeicherter Inhalts-Hash; die erwartete Masse eines erneuten Imports,
deshalb bleibt ihre Gruppe zugeklappt), eine Zeile, die eine Zusammenführung
entfernt hat (stillgelegter Inhalts-Hash), oder eine bestehende Buchung mit
demselben Datum, Wertpapier, derselben Stückzahl und demselben Betrag. Es
listet außerdem die gemerkten Namen (und bei einem verschobenen Namen das
Konto, das ihn abgab) und jede Buchung, die am oder vor einem gesetzten Stand
liegt, den eine Zusammenführung angepasst hat: Diese Buchung wird importiert,
und dieser Stand nimmt ihren Betrag auf, sodass der Saldo des Kontos bleibt,
wo der gesetzte Stand ihn festlegt.

Eine **von einer Zeile abgespaltene Steuererstattung** (etwa eine negative
Steuer auf einen Verkauf) wird mit dieser Zeile gehasht und für sich geprüft:
Zwei gleiche Erstattungen zweier verschiedener Verkäufe werden beide gebucht,
und ein erneuter Import der Datei bucht keine doppelt. Ein von Hand gelöschter
Verkauf wird wieder gebucht, ohne dass seine Erstattung ein zweites Mal
gebucht wird, und eine Erstattung, die in Portfolio Performance zu einem schon
importierten Verkauf hinzukam, wird beim nächsten Import gebucht. Eine
Erstattung, deren Zeile nicht importiert wird, wird mit ihr übersprungen.
Innerhalb einer Datei wird eine Zeile, die eine frühere genau wiederholt,
einmal gebucht, und die Wiederholung steht bei den bereits gebuchten.

### Bereits importiert, mit anderem Betrag

Eine Buchung behält den Inhalts-Hash, mit dem sie importiert wurde: Denselben
Export erneut abzulegen, bucht nichts, und der Hash findet diese Buchung auch
wieder. Zwei Lesarten einer Portfolio-Performance-Zeile haben sich nach
den ersten Versionen geändert (ADR-0053 und seine Ergänzung vom 07.10.2026):

- eine CSV-Zeile bucht ihren `Gesamtpreis`, wo sie früher den Bruttowert aus
  Portfolio Performance buchte, den `Betrag`;
- eine Zeile mit negativer Steuer bucht ihr Geld abzüglich der daneben
  gebuchten Erstattung, wo sie früher ihr ganzes Geld buchte und die
  Erstattung noch einmal dazu (der `amount` einer JSON-Zeile, der `Betrag`
  einer von einem Konverter geschriebenen Zeile), und ein JSON-Kauf oder
  -Verkauf erhält seinen Kurs aus dem Bruttowert.

Enthält eine abgelegte Datei (eine Portfolio-Performance-CSV, eine von einem
Konverter geschriebene CSV oder ein JSON-v1-Export) Zeilen, deren
Inhalts-Hash eine gespeicherte Buchung trägt, und weicht das Geld dieser
Buchung von dem ab, was die Zeile heute bucht, listet die Vorschau sie in
einem eigenen Abschnitt auf, **Bereits importiert, mit anderem Betrag**, vor
der Kontenzuordnung. Jede Zeile nennt die Zeilennummer, das Datum und die
Buchung (ihre Art, ihr Wertpapier und ihr Konto) sowie ihr Geld **gebucht**,
**korrigiert** (was die Korrektur schreibt, das Geld, das die Zeile heute
bucht) und die **Differenz**, mit Vorzeichen, wie das Konto sie sieht (eine
Belastung ist negativ). Ein Handel in fremder Währung zeigt zusätzlich
seine Abrechnung vorher und nachher, ein JSON-Handel seinen Kurs. Unter der
Liste stehen die Summe je Konto und **N Buchungen korrigieren…**.

Die Korrektur ist **ein eigener Schritt**, unabhängig von **Import
bestätigen**: Den Import zu bestätigen, ändert nie eine Buchung, die er als
bereits importiert findet, ob der Abschnitt gezeigt wird oder nicht. **N
Buchungen korrigieren…** öffnet einen Dialog, der sagt, wie sich jedes Konto
ändert und was sich mit einem Handel ändert. Seine Bestätigung schreibt dann
für jede aufgelistete Buchung ihr Geld neu; bei einem JSON-Kauf oder -Verkauf
auch seinen Kurs; und bei einem Handel in fremder Währung auch seinen
Abrechnungsbetrag, seinen Betrag in Wertpapierwährung und den Kurs der
Abrechnung, im selben Schreibvorgang. Sonst ändert sich nichts: nicht die ID
der Buchung, ihr Inhalts-Hash, ihre Gebühren oder Steuern, auch nicht der
Kurs einer CSV-Zeile (ihr `Kurs`). Jede Änderung wird mit den Werten, die sie
ersetzt, im Audit-Journal unter dem Betreiber festgehalten, gekennzeichnet
als *import correction*; Kontostände, Bewertung, Renditen und Erträge werden
aus den korrigierten Buchungen neu berechnet. Eine Zeile an der Stelle des
Abschnitts sagt danach, wie viele Buchungen korrigiert wurden und was sich
auf jedem Konto bewegt hat.

Die Inhalts-Hashes bleiben, wie sie sind: Dieselbe Datei erneut abzulegen,
bucht nichts und zeigt keinen Abschnitt, denn es bleibt nichts zu
korrigieren.
Stimmt jede gespeicherte Buchung mit der Datei überein, gibt es keinen
Abschnitt. Bestätigst du zuerst den Import, sagt sein Ergebnis, wie viele
Buchungen unkorrigiert geblieben sind; lege dieselbe Datei erneut ab, um sie
zu korrigieren.

Die Korrektur braucht die Datei, weil keine gespeicherte Buchung festhält,
aus welchem Format sie stammt. Sie findet eine Buchung über den Inhalts-Hash,
den ihre Zeile noch trägt, und seit Sprint 21 auch über ihre Zahlen: Eine
Zeile, die sich seither in Portfolio Performance geändert hat (eine
verschobene Uhrzeit, eine ergänzte ISIN, ein umbenanntes Konto), trifft keinen
gespeicherten Hash, doch eine unter der alten Lesart gespeicherte Buchung mit
demselben Datum, Wertpapier, derselben Stückzahl und denselben Beträgen wird
trotzdem gefunden. Wie der Import ist die Korrektur eine Handlung des
Betreibers, ohne API-Route und ohne MCP-Tool; ein Agent liest die
korrigierten Buchungen über jeden bestehenden Lesezugriff.

**Zeilen, die die Korrektur lässt, wie sie sind** (Nachtrag zu ADR-0053 vom
2026-10-09, #1193, #1194, #1205). Jede aufgeführte Buchung ist eine Zeile der
einen Tabelle, in der Reihenfolge der Datei. Eine Zeile, die der Schritt nicht
schreibt, liest **bleibt** in der Spalte *Korrigiert* und sagt unter ihrer
Buchung, warum:

- **Nicht automatisch korrigierbar** — eine gespeicherte Buchung, deren Zeile
  die Vorschau jetzt ablehnt (ein Verkauf, dem nach der abgespaltenen
  Steuererstattung nichts bliebe, eine Umbuchung oder Einlieferung mit
  Steuererstattung, eine Gebührenerstattung neben einer Steuererstattung):
  Die Zeile zeigt je Verrechnungskonto die Buchung und die Erstattung
  daneben, wie gespeichert, gegen das, was die Datei bewegt, und die Abhilfe
  von Hand in der Historie, die zum Grund der Ablehnung passt (die einer
  Gebührenerstattung lässt die Gebühren wie gespeichert). Was die Zeile
  buchen würde, kann das Ledger nicht speichern, und die Korrektur löscht nie
  eine Buchung. Eine abgelehnte Buchung, deren gespeicherter Betrag auf jedem
  Konto mit der Datei übereinstimmt, steht nicht in der Liste.
- **Seit dem Import von Hand geändert** (mit dem Datum) — eine Buchung, deren
  Betrag, Kurs, Stückzahl, Gebühren oder Steuern du oder ein Agent nach dem
  Import geändert habt, wie das Audit-Journal es festhält: Sie bleibt, wie du
  sie gemacht hast, und die Zeile nennt, was die Datei sagt. Die
  Abrechnungsbeine aus dem Backfill, die Umhängung bei einer Zusammenführung
  und eine Notiz sind keine solche Änderung. Eine Buchung, die du oder ein
  Agent von Hand erfasst habt und zu der die Beträge einer Zeile passen, gilt
  ebenso als von Hand gemacht, mit dem Datum ihrer Erfassung.
- **N gespeicherte Buchungen passen** — eine über ihre Zahlen gefundene Zeile,
  zu der zwei gespeicherte Buchungen passen (zwei gleiche Verkäufe an einem
  Tag): die richtige von Hand korrigieren. Eine Zeile, deren Buchung eine
  andere Zeile der Datei beansprucht, sagt das ebenso.

Eine über ihre Zahlen gefundene Zeile, zu der genau eine Buchung passt,
behält ihre Bestätigung und sagt „Über Datum und Beträge gefunden“. Ein
JSON-Kauf oder -Verkauf wird aufgeführt, wenn sein Betrag oder sein Kurs
abweicht; ein Verkauf mit passendem Betrag, aber anderem Kurs wird also nur
im Kurs korrigiert. Die Summe, **N Buchungen korrigieren…** und der Dialog
zählen nur die Zeilen, die der Schritt schreibt; bleibt jede Zeile, hat der
Abschnitt keine Bestätigung. Hat ein Konto einen gesetzten Saldo am oder nach
dem Datum einer korrigierten Buchung, sagt der Dialog, dass dieser Saldo die
Änderung aufnimmt (oder welchen Teil davon), und das Ergebnis nennt ihn.

Eine über ihre Zahlen gefundene Zeile braucht den eigenen Probelauf des
Imports, den die Seite einmal im Hintergrund macht, für ihre Zählungen und
für diesen Abschnitt. Bis er antwortet, zeigt der Abschnitt, was der
Import-Hash gefunden hat, sagt „Abgleich über Datum und Beträge läuft“ und
bietet keine Bestätigung an; danach erscheint der Rest der Liste. Die
Bestätigung liest die Zahlen unter der Sperre des Imports noch einmal, ein
inzwischen umbenanntes Konto wird also abgewartet, nicht übergangen. Sie
schreibt nur die Einträge, die ihr Dialog angeboten hat: Einen Eintrag, den
sie erst dann als korrigierbar findet (eine über ihre Zahlen gefundene Zeile,
nachdem der Abgleich angehalten hat, oder einen Zwilling, dessen anderer
Zwilling inzwischen gelöscht wurde), schreibt sie nicht, und das Ergebnis
nennt ihn; dieselbe Datei erneut ablegen, um ihn zu korrigieren.

### Wertpapier-Matching und der Zuordnungsschritt

Wertpapiere in der Datei werden über eine deterministische **Leiter stabiler
Identitäten** (ADR-0029) gegen die bestehenden Einträge aufgelöst: zuerst
ISIN — aktuelle ISINs, dann erfasste Alt-ISIN-Aliase —, dann WKN, dann
Ticker+Währung, dann Name+Währung. Jede Stufe greift nur, wenn der
Identifikator auf beiden Seiten vorhanden ist und genau einen Kandidaten
auswählt. Das Matching verändert die Stammdaten des getroffenen Wertpapiers
nie: eine Umbenennung im Export ändert implizit nichts. Ein Wertpapier, das
der Import für eine frühere Zeile der Datei anlegt, wird von den späteren
Zeilen getroffen wie ein gespeichertes: Die Vorschau löst jede Zeile in der
Reihenfolge der Datei auf und zählt dabei die Wertpapiere mit, die der Import
in den Zeilen davor anlegen wird. So zeigt sie eine spätere Zeile so, wie der
Import sie bucht (diesem neuen Wertpapier zugeordnet, oder als Entscheidung,
wenn ihre Identifikatoren woandershin zeigen). Ein Wertpapier, das Sie in
einer Entscheidungszeile anlegen lassen, zählt erst mit der Bestätigung.

Das Vorschau-Panel **Wertpapiere aus dem Export** zeigt das Ergebnis:

- **Treffer** werden als aufklappbare Liste zusammengefasst, jeder mit der
  Stufe beschriftet, die ihn getroffen hat (zum Beispiel *über frühere ISIN
  zugeordnet* nach einem erfassten ISIN-Wechsel).
- **Einfache neue Wertpapiere** bleiben als Zusammenfassung eingeklappt;
  die Liste aufklappen, um einzelne stattdessen auf ein bestehendes
  Wertpapier umzumappen. Jede Zeile lautet *Wird neu angelegt: \<Name>*;
  **Anders zuordnen…** öffnet in der Zeile eine Suche (Name, ISIN, WKN oder
  Ticker; vor einer Suche wird nichts vorgeschlagen), und die Treffer sind
  Karten mit Währung, ISIN, Anlagedatum und Buchungen des Wertpapiers. Eine
  Wahl lautet *Zugeordnet: \<Name>* mit **Ändern…**, und die Zusammenfassung
  zählt nur die Wertpapiere, die noch angelegt werden.
- **Entscheidungen** werden prominent angezeigt und blockieren den Import,
  bis sie aufgelöst sind: ein mehrdeutiger Identifikator (zwei Wertpapiere
  teilen eine WKN oder Name+Währung) oder ein Kandidat, der einem stärkeren
  Identifikator widerspricht — die typische Form eines noch nicht erfassten
  ISIN-Wechsels. Der Import wählt in diesen Fällen nie stillschweigend aus.
  Die Kandidaten sind die Wahlmöglichkeiten der Zeile, *+ Neu anlegen*
  daneben, nichts vorausgewählt; **Anderes Wertpapier suchen…** öffnet
  dieselbe Suche für den seltenen Fall, dass es keines davon ist.
- **Konfigurations-Warnungen**: Wenn ein anzulegendes Wertpapier einem
  bestehenden ähnelt, das Kategorie-Zuordnungen oder Positionsziele trägt,
  verlangt die Zeile eine eigene ausdrückliche Bestätigung — ein Duplikat
  würde diese Konfiguration auf einer bestandslosen Zeile stranden lassen.
  Ein Name, der einem gespeicherten nur ähnlich sieht (unsichtbare Zeichen,
  Doppelgänger-Buchstaben aus einer anderen Schrift, andere Groß- und
  Kleinschreibung oder Leerzeichen), gilt als solche Ähnlichkeit, und die
  Zuordnung selbst übergeht unsichtbare Zeichen in Namen.
- **Keine Entscheidung, wo nichts gebucht würde**: Ist jede Buchung eines
  Wertpapiers, das eine Entscheidung oder Bestätigung verlangt, bereits
  importiert — ihr Inhalt gleicht einer gespeicherten Buchung, einer, die
  eine Zusammenführung entfernt hat, oder einer früheren Zeile derselben
  Datei — oder eine Zeile, die der Import ohnehin überspringt (ein Betrag
  von null), zeigt die Zeile *N Buchungen bereits importiert · nichts
  anzulegen* und dass keine Entscheidung nötig ist, und sie blockiert den
  Import nicht mehr; auch unter den neuen Wertpapieren zählt ein solches
  nicht mit. Der Import prüft den Inhalt einer Buchung, bevor er ihr
  Wertpapier zuordnet, eine Wahl dort würde also nie verwendet: Nur ein
  ISIN-Wechsel, den Sie auf der Zeile erfassen, wird trotzdem wirksam. Ein
  Wertpapier mit einer neuen Buchung braucht weiter seine Entscheidung, und
  zwei Wertpapiere der Datei, die sich nicht unterscheiden lassen, lassen
  den Import weiter scheitern.

Wird ein Eintrag ummappt, dessen ISIN von der aktuellen ISIN des
gewählten Wertpapiers abweicht, bietet die Vorschau an, die Differenz im
selben Schritt **als ISIN-Wechsel zu erfassen**, sodass die Entscheidung für
künftige Importe erhalten bleibt statt jedes Mal wiederholt zu werden.

Ein zweites Panel listet jedes **konfigurierte Wertpapier, das der Import
nicht berührt**: Wertpapiere mit Zuordnungen oder Positionszielen, die zu
keinem Eintrag der Datei passen — vermutlich eine Umbenennung oder ein
ISIN-Wechsel in Portfolio Performance. Abhilfe: den ISIN-Wechsel am
Wertpapier erfassen (oder, ohne ISIN, das Wertpapier in der App passend
umbenennen bzw. in der Vorschau neu zuordnen), dann den Import erneut
starten.

Zwei weitere Sicherungen greifen beim Anwenden: Das Matching wird **in der
Import-Transaktion erneut geprüft**, und das Anwenden bricht zur Vorschau
ab, wenn sich etwas anders auflöst als im bestätigten Stand (Vorschauen können
länger offen stehen); und Zeilen, die sich zur **selben Buchung auf
demselben Wertpapier** auflösen — ein Export, der ein Papier unter alter
und neuer ISIN führt — werden zu einer Transaktion zusammengefasst und
ausgewiesen, nie doppelt importiert. Zusammengefasst werden nur Zeilen
desselben Portfolio-Performance-Kontos: Zwei gleiche Buchungen aus zwei
verschiedenen Konten der Datei, die auf ein Konto zugeordnet sind (etwa zwei
gleiche Gebühren), werden beide importiert.

**Ein-/Auslieferungszeilen** behalten ihren geparsten Stückpreis (die
CSV-Spalte `Kurs`), sodass eine Einlieferung mit Preis mit ihrem echten
Einstand in den Einstandswert der Bestände eingeht. Eine Lieferzeile ohne
Preis wird weiterhin importiert und bewegt die Menge zum Einstand null, wie
unter Bestandsberechnung beschrieben.

Zeilen mit **unplausiblen Daten** (vor 1900, z. B. ein `0219-03-07`-Tippfehler für
2019) werden je Zeile mit einer klaren Meldung abgelehnt, statt jede abgeleitete
Kennzahl zu vergiften — korrigiere die Buchung in der Quelle und importiere
erneut; die Inhalts-Hashes halten den Wiederholungslauf frei von Duplikaten. Nach
einem Import läuft die Kurs- und Logo-Anreicherung für die angelegten Wertpapiere
als ein gedrosselter Hintergrund-Job, sodass die App reaktionsschnell bleibt,
während Hunderte Wertpapiere synchronisiert werden.

## Kurse und Charts

### Kurshistorie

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

#### Ein Kurs, der nicht zu den Buchungen passt (Issue #1101)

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
gehaltenen Wert oder Einstand nennt. Vermögen → Bestände nennt jede
Position seines Bereichs mit der Buchung und dem Kurs ihres Tages und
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

#### Manuelle Kurse freigeben (T-9)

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

[![Der Dialog Manuelle Kurse freigeben über dem Kurse-Tab eines Wertpapiers: Von und Bis, der Chip Alle und die fünf jüngsten Abschnitte mit ihrer Zahl, die Zeile, dass es sieben Abschnitte sind, der Satz, was geschieht, und die Bestätigung, die 13 manuelle Kurse nennt](../screenshots/quote-release.png)](../screenshots/quote-release.png)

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

### Wertpapier-Detailchart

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
  nennt denselben Zeitraum.
- Einem Schalter *Log scale* (logarithmische Y-Achse).
- Einem Schalter *Show transactions*, der Kauf-/Verkauf-Marker aus dem Ledger
  überlagert — formcodierte Dreiecke (▲ Kauf, ▼ Verkauf), die Richtung ist
  also ohne Farbe erkennbar.
- Einem Schalter „Notizen anzeigen“, der die Research-Log-Einträge mit
  Überschrift als Pins am oberen Rand des Diagramms zeichnet (siehe
  [Notizen im Diagramm](#notizen-im-diagramm)).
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

**Einen Split erfassen.** Der Button **Split erfassen** in der Detailansicht
öffnet einen geführten Assistenten: Verhältnis als neu:alt eingeben (2:1
verdoppelt die Stückzahl, 1:10 ist ein Reverse Split) und den Stichtag
wählen — der Dialog zeigt die Wirkung live als Vorschau: Stückzahl vor und
nach dem Stichtag plus die resultierende aktuelle Position, eine Zeile je
betroffenem Portfolio — zusammen mit jeder Warnung, bevor irgendetwas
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

## Verhalten der Oberfläche

- Der aktive Seitentitel und eine kurze Kontextzeile leben in der oberen Leiste.
  Der Seiteninhalt beginnt direkt mit einem Arbeitsbereich über die volle Breite,
  sodass jede aktive Menü-Route den verfügbaren Platz ohne wiederholte
  Seitenüberschrift oder äußere Seitenränder nutzt.
- Die Wertpapierliste nutzt einen Arbeitsbereich über die volle Breite statt
  generischer Panel-Optik; die Toolbar bleibt am oberen Rand des Arbeitsbereichs
  fixiert, und die Tabelle nutzt darunter die volle horizontale Breite.
- Aktions-Feedback erscheint **im Seitenfluss, nicht als schwebender Toast**:
  Während eine Hintergrund-Aktion läuft (Kurs-Sync, Logo-Suche), zeigt das
  auslösende Bedienelement einen Beschäftigt-Zustand, und das Ergebnis
  erscheint im Seitenfluss nahe den Bedienelementen — Erfolg als Hinweis, ein
  Fehlschlag als Problem-Hinweis mit Begründung. Ein Ergebnis bleibt sichtbar
  bis zur nächsten Aktion, einer Navigation oder dem expliziten
  Schließen-Knopf; nichts verschwindet über einen Timer.
- In einem Klassifizierungsbaum sind Kategorien standardmäßig eingeklappt (klicke
  eine Kategorie, um sie aufzuklappen); die Suche klappt die passenden Kategorien
  auf. Lange Wertpapiernamen werden auf eine Zeile gekürzt, mit dem vollen Namen
  beim Überfahren, und der Ticker wird neben dem Namen gezeigt.
- Jedes zugeordnete Wertpapier zeigt seine **aktuelle Menge** (über jedes
  Wertpapierkonto jedes Portfolios summiert) und seinen **aktuellen Marktwert** im
  EUR-Hub, bewertet aus dem letzten Kurs (mit Rückfall auf den zuletzt eigenen
  Handelspreis, wie die Portfoliobewertung). Bestände und Werte werden **einmal**
  für den ganzen Baum geladen, nachdem die Seite verbunden ist, sodass ein großer
  Baum nie eine Abfrage je Zeile auslöst.
- Ein Schalter **Current positions only** ist standardmäßig an. Er verbirgt
  Wertpapiere, die nicht mehr gehalten werden (aktuelle Menge null), sodass alte oder
  vollständig verkaufte Zuordnungen den Baum nicht überladen. Nichts wird still
  verworfen: jede Kategorie zeigt einen Zähler **+N without holdings** für die
  verborgenen Wertpapiere, und das Ausschalten des Schalters zeigt sie wieder.
- Jede Kategoriezeile aggregiert den **Wert** und die **Positionsanzahl** der
  aktuell in ihr und ihren Unterkategorien sichtbaren Wertpapiere, sodass die
  Summen dem Schalter folgen. Seit Issue #805 (C8 des Reviews vom 2026-09-12,
  Variante A) stehen die Zahlen in benannten, rechtsbündigen Spalten unter
  einem Kopf — **Positionen · Wert · Einstand · Ergebnis** — eine leere
  Kategorie zeigt 0 Positionen und für Wert, Einstand und Ergebnis ein
  gedämpftes „—" statt einer Reihe Nullen (eine Anzahl ist immer eine Zahl;
  der Strich sagt, dass es keine Zahl zu nennen gibt), der Prozentwert des
  Ergebnisses lautet „+13,7%", der Zähler
  der verborgenen Positionen ist ein gedämpftes Suffix des Kategorienamens,
  und die Basis des Ergebnisses („heutige Zusammensetzung, keine
  Periodenrendite") ist eine Basiszeile mit ⓘ; auf dem Telefon behält die
  Zeile Wert und Ergebnis, auf zwei Zeilen: der Kategoriename (umbrochen statt
  abgeschnitten) mit dem Zähler der verborgenen Positionen oben, Wert und
  Ergebnis darunter unter ihren Spaltenköpfen.
- **Das Menü hat drei Gruppen** (Amendment von ADR-0022 vom 2026-11-21,
  ADR-0062 §9, Sprint 31):
  - **Dashboards**: Ihre Dashboards in der Reihenfolge, die Sie ihnen
    gaben, jedes öffnet `/dashboards/<id>`; ohne gespeichertes Dashboard die
    mitgelieferte Vorlage **Überblick**, markiert als **Vorlage**, die `/`
    öffnet. Zuletzt kommt **Neues Dashboard**.
  - **Entdecken**: **Vermögen** (mit seinen Reitern, bis seine Abschnitte
    Widgets werden), **Wertpapiere**, **Nachrichten** und **Alle Widgets**.
  - **Pflege**, ruhiger, am Fuß: **Transaktionen** (mit dem Reiter Import),
    **Konten & Depots**, **Ansichten**, **Klassifizierungen** und das
    **Audit-Journal**.

  Der Eintrag der Seite, auf der man steht, ist markiert, wie bisher. Das
  Menü listet nur, was existiert — keine deaktivierten
  Roadmap-Platzhalter. Erträge sind ein Reiter von Vermögen und der Import
  ein Reiter von Transaktionen, keine eigenen Menüeinträge. Buckets haben
  keinen Menüeintrag (ADR-0024): Sie werden als Chips auf den Zeilen von
  Konten & Depots und auf der Ansichten-Seite verwaltet, die der Link
  **Ansichten** des Sicht-Umschalters öffnet. **Jede Adresse des früheren
  Menüs antwortet weiter** (`/portfolio`, `/cashflow`, `/snapshots`, `/tax`,
  `/risk`, `/predictions`, `/securities`, `/news`, `/transactions`,
  `/imports`, `/portfolios`, `/buckets`, `/classifications`, `/journal`;
  `/income` führt weiter zu `/cashflow`), damit ein Lesezeichen oder ein
  Link in diesem Handbuch funktioniert.
- **Alle Widgets** (`/widgets`, ADR-0062 §1) ist der Katalog als Seite:
  jedes Widget der App, nach Thema (Überblick, Performance, Allokation,
  Risiko, Analysen), jedes mit den Größen, die es annimmt, als Chips (S, M,
  L, XL und **Voll** für seine eigene Seite) und **hinzufügen ›**.
  **Suchen …** behält die Widgets, deren Name den eingegebenen Text
  enthält. **hinzufügen ›** fragt, auf welches Ihrer Dashboards: Das
  Widget kommt dort in seiner kleinsten Größe an den ersten freien Platz
  des Rasters (Zeile für Zeile, von links nach rechts), als ein
  Schreibvorgang im Audit-Journal; die Seite sagt dann, wohin es kam, und
  verlinkt das Dashboard. Wurde dieses Dashboard geändert, seit die Liste
  gelesen wurde (ein anderer Tab, Ihr Agent), wird nichts hinzugefügt: Die
  Liste zeigt die Dashboards, wie sie jetzt sind, und Sie wählen erneut.
  Ein Dashboard mit 40 Widgets, mehr nimmt es nicht, wird abgelehnt. Ist
  noch kein Dashboard gespeichert, bietet die Wahl an, die Vorlage
  **Überblick** mit dem Widget zu kopieren oder ein **Neues Dashboard**
  anzulegen. Die Widgets, die der Umbau der weiteren Screens bringt, stehen
  **gestrichelt** da, mit „kommt mit dem Umbau seines Screens“ (Beiträge je
  Position, Prognosen und unter **Einkommen und Steuer** Einkommen, Gebühren und
  Steuern, Freibetrag): Sie stehen dort, damit man weiß, dass sie kommen,
  und lassen sich noch nicht hinzufügen — auch die API lehnt sie in einem
  Layout als unbekannte Art ab.
- **Neues Dashboard** (`/dashboards/new`, Sprint 32) öffnet eine Galerie:
  **Leer beginnen**, dann **Wie die bisherigen Seiten · die
  Start-Dashboards** (Überblick, und jede Seite von Vermögen, sobald ihr
  Durchgang kommt), dann **Themen**: **Krypto Lover** (Bitcoin-Zyklus,
  Wertentwicklung, Tops und Flops, Abstand zum Hoch und Crashes im
  Vergleich; es fragt nach Ihrer Krypto-Ansicht) und **Rücksetzer** (der
  Crash-Chart über das Jahr und auf 1M festgepinnt, Crashes im Vergleich,
  Tops und Flops auf 1W und auf 1M festgepinnt und die Erholer nach den
  letzten Crashes). Jede Karte zeigt ihr Raster im
  Kleinen, wie viele Widgets sie hält und welche; eine Vorlage, deren
  Widgets nicht alle gebaut sind, erscheint nicht. Ein Klick öffnet einen
  Dialog mit dem Namen, vorgeschlagen aus dem Titel der Vorlage und, wo
  eines Ihrer Dashboards ihn schon trägt, als „… (2)“; ein Thema, das
  danach fragt, fragt auch nach seiner **Ansicht**, der eigenen des
  Dashboards (keine folgt der in der Leiste). **Anlegen** speichert es, ein
  Schreibvorgang im Audit-Journal, und öffnet es (Leer beginnen im
  Bearbeitungsmodus mit offenem Katalog); es steht am Ende des Menüs. Ein Name, der
  leer ist, länger als 60 Zeichen oder ein Steuerzeichen trägt, wird am
  Feld abgelehnt; mit 50 gespeicherten Dashboards, mehr hält eine Instanz
  nicht, wird ein neues mit diesem Grund abgelehnt.
- **Auf einem schmalen Fenster** (unter 600 px, ein Telefon hochkant) ist
  das Menü eine **Tab-Leiste am Fuß**: **Dashboards**, **Wertpapiere**,
  **Nachrichten** und **Mehr**. **Mehr** öffnet ein Blatt mit dem Rest von
  Entdecken (Vermögen, Alle Widgets) und der ganzen Pflege; Esc oder ein
  Tipp daneben schließt es. Auf einem Dashboard ist der Titel der
  **Dashboard-Wechsler**: „Überblick ▾“ listet Ihre Dashboards und **Neues
  Dashboard**. **Auf einem niedrigen Fenster, breiter als hoch** (ein
  Telefon quer, unter 900 px breit) stehen dieselben vier Einträge als
  **Seitenleiste am Rand**, damit die Seite ihre Höhe behält. Ab 900 px ist
  die Seitenleiste das Menü, wie bisher auf ihre Schiene einklappbar.
  Welches Layout erscheint, hängt nur von Breite und Höhe des Fensters ab,
  nie vom Gerät. Jeder Tab und jede Zeile eines Blatts ist mindestens 44 px
  hoch.

[![Das Menü auf einem breiten Fenster: Dashboards mit der Vorlage Überblick, Entdecken mit Vermögen, Wertpapiere, Nachrichten und Alle Widgets, Pflege am Fuß, neben dem Dashboard Überblick](../screenshots/dashboard.png)](../screenshots/dashboard.png)

[![Alle Widgets: die Widgets nach Thema mit ihren Größen-Chips und hinzufügen, die späteren gestrichelt](../screenshots/widgets.png)](../screenshots/widgets.png)

[![Neues Dashboard: der Name, Leer beginnen oder Aus Vorlage, und Anlegen](../screenshots/new-dashboard.png)](../screenshots/new-dashboard.png)

| Ein Telefon hochkant: die Tab-Leiste | Mehr geöffnet | Ein Telefon quer: die Seitenleiste |
|---|---|---|
| [![Der Überblick bei 393 px mit der Tab-Leiste Dashboards, Wertpapiere, Nachrichten, Mehr am Fuß](../screenshots/phone-tabbar.png)](../screenshots/phone-tabbar.png) | [![Das Blatt Mehr über der Tab-Leiste: Vermögen und Alle Widgets unter Entdecken, die fünf Seiten der Pflege](../screenshots/phone-more.png)](../screenshots/phone-more.png) | [![Der Überblick bei 844 × 390 mit den vier Einträgen als Leiste am Rand](../screenshots/phone-rail.png)](../screenshots/phone-rail.png) |

*Die Screens auf dem synthetischen Demo-Datensatz (`priv/demo`), in der
deutschen Oberfläche.*

- Auf dem Telefon scrollt die Reiterzeile eines Bereichs (Vermögen,
  Transaktionen) seitlich, statt umzubrechen: Der Reiter, auf dem man steht,
  ist beim Öffnen einer Seite sichtbar, ein Verlauf markiert jede Seite, hinter
  der weitere Reiter liegen, und die Zeile kommt immer mit einem ganzen Reiter
  am linken Rand zur Ruhe — auch an ihrem Ende, wo nach dem letzten Reiter ein
  wenig Leerraum folgt.
- **Auf dem Home-Bildschirm eines iPhones** („Zum Home-Bildschirm“ im
  Teilen-Menü von Safari) zeigt die Verknüpfung das Portfolixir-Logo auf
  seinem hellen Hintergrund, beschriftet mit dem Seitentitel. iOS speichert
  das Symbol, wenn die Verknüpfung angelegt wird, und lädt es nie wieder
  nach: Nach einem Upgrade, das das Symbol ändert — und einmal nach dem
  Upgrade, das es gebracht hat, falls die Verknüpfung noch ein „P“ zeigt —
  die Verknüpfung vom Home-Bildschirm entfernen und neu hinzufügen.
- Theme: System-, hell- und dunkel-Modus werden unterstützt (das Menü heißt
  *Erscheinungsbild*).
- Akzent: violette, türkise und korallenfarbene Logo-Akzentwahlen werden
  unterstützt. Der Akzent markiert Bedienelemente — Links, Tabs, Schaltflächen,
  die Auswahl und den Fokusring —, nie eine Zahl: ein Gewinn ist immer
  türkis und ein Verlust immer korallenrot, welcher Akzent auch gesetzt ist.
- Sprache: der erste Aufruf folgt der Browsersprache, wenn sie Englisch oder
  Deutsch ist. Explizite EN/DE-Links überschreiben die Browsersprache und sichern
  diese Wahl.
- Theme, Akzent und Sprache sind Nutzerpräferenzen und beeinflussen gespeicherte
  Finanzwerte nicht.
- Datumsfelder nehmen ISO-Daten (`YYYY-MM-DD`) entgegen und zeigen sie auch so
  an; der lokalisierte Browser-Datumswähler kommt nicht zum Einsatz. Jedes
  Datum, das die Seite nur anzeigt, folgt ihrer Sprache: `TT.MM.JJJJ` auf
  einer deutschen Seite, ISO auf einer englischen; ein Monat allein liest sich
  `10.2026` bzw. `2026-10`. API, MCP und jede Datei, die die App liest oder
  schreibt, bleiben bei ISO.
- Die Achsen der Diagramme folgen ihr ebenso: das erste und das letzte Datum,
  die Werte mit den Trennzeichen der Seite (`12.500` bzw. `12,500`) und ein
  Prozentwert als `+10,4%` bzw. `+10.4%`. Die Achsenbeschriftung behält bei
  jeder Diagrammbreite eine Größe, 9 px; in einem schmalen Diagramm (bis
  etwa 760 px, wie auf dem Telefon) oder wo ein Wert breiter ist als der
  Platz neben dem Diagramm, stehen die Werte im Diagramm auf ihren
  Gitterlinien. Auch die Anzeige beim Überfahren des Diagramms und seine
  Handelsmarker folgen der Sprache der Seite: das Datum, der Kurs mit seiner
  Währung und ein Handel als „Kauf 12 zu 41,12 USD“ (#1163).
- Zahlenfelder (Stückzahl, Preis, Gebühren und Steuern, Abrechnungsbetrag und
  Kurs, die Grenze einer Regel, die Zahlen unter Steuern, ein Kontosaldo)
  zeigen und lesen Zahlen in der Sprache der Seite: auf einer deutschen Seite
  mit Dezimalkomma (`1664,40`), auf einer englischen mit Punkt. Sie zeigen nie
  einen Tausenderpunkt und stehen rechtsbündig in Tabellenziffern. Das
  Trennzeichen der anderen Sprache wird ebenfalls gelesen (`45.60` auf einer
  deutschen, `45,60` auf einer englischen Seite) — außer wenn die Zahl eine
  Tausendergruppe sein könnte (`1.664` auf einer deutschen, `1,664` auf einer
  englischen Seite): Eine solche Zahl ist mehrdeutig und wird am Feld mit der
  Bitte abgelehnt, sie ohne Tausendertrennzeichen einzugeben, ebenso eine Zahl
  mit zwei Trennzeichen (`1.664,40`) oder eine mit Leerzeichen oder Apostroph
  gruppierte (`1 664,40`, `1'664.40`, wie Bankseiten und PDFs Zahlen drucken).
  Eine abgelehnte Zahl speichert nichts, und das Getippte bleibt, wie es
  getippt wurde.
- Während Werte berechnet werden, zeigt der betroffene Platz einen
  Platzhalter plus den Hinweis „wird berechnet" statt eines Ladetexts. Eine
  berechnete Kopfzahl erscheint sofort als die Zahl, die sie ist; sie zählt
  nur kurz von einer Zahl zur nächsten, wenn ein schon gezeigter Wert an
  seiner Stelle neu bewertet wird (in Vermögen nach „Wechselkurse
  synchronisieren“). Bei reduzierter Bewegung als Systemeinstellung entfällt
  alle dekorative Bewegung und Endwerte erscheinen sofort.
- Aufwändige Kennzahlen werden von der Buchung neu berechnet, die sie
  ungültig gemacht hat, nicht von der nächsten Seite, die Sie öffnen: nach
  einer Buchung, einem Import oder einer Kursaktualisierung werden sie im
  Hintergrund aufgefrischt, sodass der obige Hinweis normalerweise einmal
  erscheint statt nach jeder Änderung. Ein Schwung von Schreibvorgängen — der
  Import eines ganzen Exports — kostet eine Auffrischung, nicht eine pro
  Zeile. Bis sie eintrifft, wird der vorherige Wert gezeigt, beschriftet mit
  dem Zeitpunkt seiner Berechnung.
- Vorzeichenbehaftete Kennzahlen (TTWROR, IRR/MWR, Nettoflüsse, das
  Veränderungssignal der Übersicht) tragen ein explizites Vorzeichen und
  Gewinn-/Verlustfarbe auf jeder Ebene — türkis für einen Gewinn,
  korallenrot für einen Verlust, unabhängig vom Akzent; vorzeichenlose
  Beträge stehen in der Textfarbe.
- **Erklärungen treten zurück** (#1351; auf dem Tab Bestände unter
  Vermögen, in der Übersicht und im Cashflow, die übrigen Seiten folgen).
  Unter einer Zahl behält die Seite ihre **Basis**: die Ansicht, den
  Zeitraum, die Währung, den Stand, brutto oder netto, die Menge der Zeilen
  und eine Schwelle. Wie eine Zahl berechnet wird, steht hinter dem **ⓘ neben
  der Abschnittsüberschrift** (im Cashflow hinter dem ⓘ der Facette): die
  Formel des Beitrags, die p.-a.-Regel der abgeschlossenen Trades, die
  Regel, nach der ein Termin als Zeitraum fällig wird. Jedes ⓘ öffnet sich
  dort, wo es lesbar ist — unter seinem Zeichen, wenn darüber kein Platz
  ist, und nie über den Rand des Bildschirms hinaus, auch auf dem Handy —,
  und **Escape** schließt es und kehrt zu ihm zurück (#1336, #1342). Das ⓘ
  der Ansichtsauswahl ist ebenfalls ein solches Feld (#1350). **Es ist
  immer nur ein ⓘ offen:** Wer ein anderes öffnet, schließt es, und ein
  Klick oder Tippen irgendwo außerhalb seines Felds schließt es ebenfalls,
  ohne dass der Klick dabei seine Wirkung verliert (Sprint 23).
- **Datenhinweise sind auf zwei Zeilen gekürzt** (auf dem Handy drei), mit
  **mehr**, wo der Text gekürzt ist, und **weniger**, um ihn wieder zu
  kürzen. Die Abhilfe eines Hinweises — eine Schaltfläche zum
  Synchronisieren oder Nachladen, ein Link, eine Liste von Zeilen — bleibt
  unter der Kürzung sichtbar. Ein **Problem** steht immer zuerst. Ein
  Hinweis, der sagt, was eine Summe **auslässt**, behält jede Anzahl in
  seiner ersten Zeile — bei zwei oder mehr Gruppen nennt ein Vorspann
  zuerst alle Anzahlen — und wird nie eingeklappt. Zwei oder mehr der übrigen
  Hinweise eines Blocks klappen zu einer Zeile mit ihren Anzahlen zusammen,
  etwa „1 Achtung · 1 Hinweis — Details anzeigen“; geöffnet steht dort
  „Details ausblenden“.
- Die Wertpapierauswahl des Imports sagt einem Screenreader, wie viele
  Wertpapiere eine Suche gefunden hat oder dass keines passt (#1342).

### Privatsphäre-Modus

Das Auge in der Kopfleiste, neben dem Darstellungsmenü, verbirgt alle
Beträge („Beträge verbergen“). Solange es gedrückt ist, erscheint jede Zahl
in einer Währung und jede Stückzahl — Werte, Bargeld, Kosten, Gewinne in
einer Währung, Nettoflüsse, Kurse und Einstandskurse, Stückzahlen — als ein
weicher Balken fester Breite in der Farbe der Zahl. Es bleiben: Prozente
(Renditen, Anteile, Allokation, Abweichung), Daten, Tageszahlen, Anzahlen von
Positionen und Verhältnisse wie der Vermögensmultiplikator.

- **Die Zahl erreicht die Seite nie.** Der Server ersetzt sie, bevor die
  Seite gesendet wird; sie steht weder im Seitenquelltext noch in einer
  kopierten Auswahl noch in der Ausgabe eines Screenreaders (der „verborgen“
  liest), und jeder Balken ist gleich breit, wie lang die Zahl auch ist.
- **Charts:** Eine Achse in einer Währung wechselt auf Prozent vom
  Fensterbeginn; beginnt das Fenster bei null oder darunter (ein Kauf vor
  dem Geld, das ihn bezahlt), vom ersten Tag über null, und liegt kein Tag
  darüber, trägt die Achse keine Beschriftung, wie die Zeile unter der
  Wertreihe unter Vermögen dann sagt. Die Wertreihe unter Vermögen heißt „Wert (%)“, und eine
  Zeile darunter sagt, dass Ein- und Auszahlungen darin zählen, sie also
  keine Rendite ist (die Rendite zeigt TTWROR). Ihr gestapelter Chart behält
  seine Form, seine Achse in Prozent der Summe der Bänder am ersten Tag des
  Zeitraums. Der Chart eines Wertpapiers
  bleibt in seiner Ansicht „Prozent“, gedrückt und gesperrt; der Tooltip
  eines Trades behält seine Art und verbirgt Stückzahl und Kurs. Die Balken
  unter Cashflow behalten ihre Höhe und verlieren ihre Beträge; ihre
  Tooltips behalten Jahr und Reihe.
- **Je Browser.** Die Wahl liegt in einem Cookie dieses Browsers und übersteht
  ein Neuladen; ein anderer Browser oder ein anderes Gerät hat seine eigene.
  Auf dem Server wird nichts davon gespeichert, und ein Link einer anderen
  Website kann auf der Seite, die er öffnet, Zahlen verbergen, aber nie
  zeigen.
- **Das Audit-Journal** verbirgt die gespeicherten Zahlen ebenso: In einer
  Änderungszeile und unter „Gespeicherte Werte“ sind ein Kurs, eine
  Stückzahl, Gebühren, Steuern, ein Betrag und eine gespeicherte Steuerzahl
  Balken, auch in einer gespeicherten Liste (die Schlusskurse einer
  Kurseingabe). IDs, Daten, Arten und Texte des Eintrags bleiben, ebenso
  seine gespeicherten Verhältnisse (eine Wahrscheinlichkeit, ein
  Zielgewicht, ein Wechselkurs, ein Steuersatz), wie gespeichert. Die Seite
  bietet keinen Download an; das Journal über die API ist nicht betroffen.
- **Die Importvorschau** verbirgt die Zahlen der Datei in ihren
  Parser-Warnungen („Zeile 5: Gesamtpreis [Balken] passt nicht zu Betrag
  [Balken] …“) und in einer Zeile „bereits gebucht“. Die Kopieren-Schaltfläche
  kopiert die Warnungen mit jeder verborgenen Zahl als „••••“: Die
  Zwischenablage hält nur Text, und die eingefügte Warnung nennt weiter die
  Zeile und die Spalte, die zu korrigieren sind.
- **Der Abschnitt „Crashes“** unter Risiko bleibt, wie er ist: Er hält nur
  Prozente, Daten und Tageszahlen.
- **Die Halving-Zyklen** im Chart eines Wertpapiers behalten ihre Form: Die
  Beschriftung eines Tops oder Tiefs nennt seinen Monat und keinen
  Schlusskurs, die eines Bandes seine Art, Daten, Übereinstimmung und
  Stand, und die Kurse der Bänder in **Bänder und ihre Teile** und auf der
  Zyklus-Karte der Übersicht sind Balken; Tage, Veränderungen, Faktoren und
  n bleiben, und **Ausgerichtet** behält seine Indexachse.
- **Formulare behalten ihre Werte.** Ein Formular, das eine gespeicherte Zahl
  bearbeitet (die Buchungsleiste, eine Abrechnung, ein manueller Kurs),
  öffnet mit dem echten Wert, weil eine blind getippte Korrektur einen
  falschen Betrag buchen könnte.
- **Kein Schloss.** Wer an der Tastatur sitzt, schaltet ihn ab; er hält Zahlen
  von einem Bildschirm fern, den andere sehen. Die JSON-API und der
  MCP-Begleiter sind nicht betroffen: Ein Darstellungsmodus ist keine
  Fähigkeit der Daten.

## Audit-Journal

Jede Änderung an Finanzdaten wird in einem append-only Audit-Journal in derselben
Datenbanktransaktion wie die Änderung selbst festgehalten, sodass jedes Anlegen,
Bearbeiten oder Löschen zurechenbar (wer und wann) und durch Einsicht
nachvollziehbar bleibt (Werte vorher/nachher) — das Sicherheitsnetz dafür, einen
Agenten über die API/MCP schreiben zu lassen. Marktdaten-Synchronisierung (Kurse
und Wechselkurse) ist betrieblich und wird nicht journalisiert. Das Journal ist
über `GET /api/v1/journal` und das passende MCP-Tool `portfolixir.journal.list`
abfragbar (siehe [API und MCP](integration/api-and-mcp.html)). Es deckt jeden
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

## Heutige Nicht-Ziele

- Kein automatischer Handel und keine Orderausführung.
- Keine Bank-, Broker- oder Wallet-Integrationen.
- Keine Zahlungsplanung oder Abwicklungs-Workflows.
- Keine Broker-PDFs, keine binären Portfolio-Performance-Arbeitsbereiche, keine
  Bank-Synchronisierung, keine Broker-Synchronisierung und keine
  Dokumentenerfassung über den Portfolio-Performance-CSV/JSON-v1-
  Transaktionsexport-Workflow hinaus.

Sparpläne werden bewusst nicht unterstützt. Ein Sparplan beschreibt nur einen
*beabsichtigten* wiederkehrenden Beitrag, und seine Zielwerte weichen
unweigerlich von den realen Ausführungen ab, die ein Broker durchführt —
typischerweise um Cent-Unterschiede bei Preis, Gebühr und Menge. Portfolixir
behandelt die importierten, realen Transaktionen als einzige Quelle der Wahrheit
für Bestände und Performance, sodass das Modellieren separater Sparplan-Ziele
einen parallelen Satz Zahlen hinzufügen würde, der nie ganz zur Realität passt.
Wiederkehrende Beiträge werden daher schlicht als die Transaktionen erfasst, die
sie tatsächlich erzeugt haben.
