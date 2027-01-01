---
layout: docs
title: Vermögen
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Vermögen."
lang: de
lang_en: /handbook/wealth.html
lang_de: /de/handbook/wealth.html
kind: lookup
order: 11
---

## Was du hier siehst

„Vermögen“, im Menü unter „Entdecken“, ist die ganze Sicht auf das, was du
besitzt. Seine Tabs heißen Bestände, Allokation & Ziele, Cashflow,
Snapshots, Steuern, Risiko und Prognosen. „Bestände“ beginnt mit den
Kennzahlen — dem Gesamtwert mit Cash, der zeitgewichteten Rendite (TTWROR)
mit dem Ergebnis des Zeitraums und dem geldgewichteten IRR —, darunter
folgen das Performance-Diagramm, die Tabelle „Beitrag je Position“, die
Positionen und die Verrechnungskonten. Über dem Diagramm erscheint ein
Hinweis zur Datenqualität, sobald etwas die Zahlen sonst verzerren würde,
etwa eine Position ohne Kurs.

Jede Zahl folgt der Ansicht, die du oben in der Ansichtsauswahl wählst
(von Haus aus „Alles“), und dem Zeitraum: YTD, 1J, 3J, 5J, Max oder ein
Jahr oder eine Spanne unter „Benutzerdefinierter Zeitraum …“. „Allokation
& Ziele“ stellt die tatsächlichen Gewichte deinem Soll-Plan gegenüber, als
Sunburst und als Drift-Tabelle; „Cashflow“ zeigt die Dividenden, die Zinsen
und die abgeschlossenen Trades.

{% include screenshot.html name="lookup-wealth" alt="Der Tab „Bestände“ von Vermögen: die Kennzahlen über dem Performance-Diagramm, darüber die Ansichtsauswahl und die Zeitraumwahl" caption="Die drei großen Zahlen oben sind Gesamtwert, TTWROR und IRR für den gewählten Zeitraum." %}

## Was du tun kannst

- [Die Zahlen oben für einen Zeitraum ablesen: Gesamtwert, Rendite, IRR, Cashquote, eingesetztes Kapital und Vermögens-Multiplikator](#vermögens-seite)
- [Jede Zahl auf eine Ansicht eingrenzen](/de/guides/buckets-and-views.html)
- [Die Wertentwicklung mit einer Benchmark vergleichen](#performance-ttwror)
- [Sehen, welche Position wie viel zum Ergebnis beigetragen hat](#beitrag-je-position)
- [Die Allokation und ihre Abweichung vom Ziel lesen](/de/guides/targets.html)
- [Dividenden, Zinsen und abgeschlossene Trades ansehen](#cashflow)
- [Einen Snapshot festhalten und später dagegen vergleichen](#snapshots-was-wäre-wenn-ich-es-behalten-hätte)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Vermögens-Seite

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
Transaktionswert), nie eine zusammengelegte Zahl, und eine dritte, „ohne
Wechselkurs“, wo Geld mit dem ersten Kurs einer Währung hinzukam — und der
**Vermögens-Multiplikator**: Endwert ÷ eingesetztes Kapital, das ehrliche
„was aus dem eingezahlten Geld geworden ist". Bei eingesetztem Kapital von
null oder darunter zeigt der Multiplikator `n/a` — nie einen negativen
Multiplikator. Für Zeiträume unter einem Jahr trägt die geldgewichtete
Kennzahl das Label **MWR** und zeigt die Periodenzahl statt einer
annualisierten, die ein kurzes Fenster aufblähen würde (ADR-0034). Hatte der
Zeitraum Tage ohne Geld, zeigt sie `—` und sagt es; die Regel nennt die
Auswertung unten.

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
Bögen in der Farbe ihrer Kategorie (der Portfolio-Performance-Stil) —
mit einem grauen Segment für nicht zugeordnete Bestände. Jedes Stück ist eine
zarte Tönung seiner Farbe mit der Außenkante in voller Farbe, und eine schmale
Fuge trennt zwei Nachbarn; die Farbpunkte der Legende tragen die volle Farbe. Kategorien ohne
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
wobei die Drift in der Basiswährung neu ausgewiesen wird. Eine Kategorie ohne
Bestand und ohne Ziel fehlt. Eine, deren Wert Positionen mit negativer Menge
auf null oder darunter drücken, bleibt mit allen ihren Positionen stehen; im
Sunburst ist sie kein Segment und in der Legende kein Eintrag. Der Baum startet eingeklappt auf der obersten Ebene; jede Zeile mit Kindern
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
ADR-0040 gegen den verteilten Anteil gemessen: Jedes Kategorie- und
Positionsziel wird zuerst hochgerechnet, verglichen wird nicht mit der rohen
Soll-Spalte. Bei einem Plan mit 83 % Summe und ohne Cash-Ziel ist eine
Kategorie
mit 21,2 % Ist gegen 55 % gespeichertes Soll also 45 pp entfernt, nicht 34 —
und Chips, Drift-Spalte, Dashboard und `min_drift=` sind sich über diese Zahl
einig. Trägt der Plan ein Cash-Ziel, füllen die Kategorien mit Ziel, was es
übrig lässt: Ein Ziel wird als
Ziel × (1 − Cash-Ziel) / (Summe − Cash-Ziel) verglichen, und die Cash-Zeile
wird mit ihrem Ziel wie eingegeben verglichen, nie hochgerechnet (die Regel,
ihre zwei Ausnahmen und durchgerechnete Beispiele stehen unter
[Worauf ein Plan summiert](/de/handbook/classifications-and-targets.html#worauf-ein-plan-summiert)).
Die Grundlagenzeile sagt das dort, wo die Zahl gelesen wird: Hinter der
Σ der obersten Ebene steht **„— Abweichung gegen den verteilten Anteil"**,
sobald ein Kategorie- oder Positionsziel hochgerechnet wurde — ein Plan, der
weniger als 100 % verteilt und einer Kategorie ein Ziel gibt; eine Ansicht,
die allein mit einem Cash-Ziel steuert, rechnet nichts hoch —, und die Σ
steht nur dann in der
Warnfarbe, wenn der Plan **mehr** als 100 % verteilt — ein Plan mit bewusstem
Rest ist kein Fehler (Issue #875). Das ⓘ der Drift-Spalte sagt es ebenfalls und
rechnet eine Zahl vor: In einem Plan, der 80 % verteilt, zählen 40 % Soll als
50 % (Issue #911); neben einem Cash-Ziel ergänzt der Satz, dass die
Kategorien füllen, was das Cash-Ziel übrig lässt, und dass das Cash-Ziel wie
eingegeben verglichen wird. Ein Umschalter **Baum |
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
(negative) wäre, um die Lücke zu schließen (ADR-0023). Eine Kategorie, der
der Plan kein Ziel gibt, hat keine Drift — ihre Zellen Soll und Drift zeigen
einen Strich, wie die der Cash-Zeile ohne Cash-Ziel — und damit keine Drift
zu verteilen: Ihre Wertpapiere tragen keinen Hinweis, außer eines hat ein
eigenes Positionsziel. Ein als 0 % gespeichertes Ziel ist ein Ziel, und
seine Zeile driftet um ihr ganzes Gewicht. Ein Hinweis, der auf
zwei Stellen gerundet null Stück ergibt, wird nicht gezeigt; die Drift
bleibt. Der Hinweis modelliert
keine Gebühren oder Steuern, und hinter ihm steht bewusst kein Order-Knopf —
das Handeln bleibt vollständig manuell. Auf einem Dashboard öffnet das
Widget **Allokation und Drift** [dieselben Kategorien an Ort und
Stelle](/de/handbook/overview-and-dashboards.html#eine-kategorie-an-ort-und-stelle-geöffnet)
und nennt unter den Stücken jedes Wertpapiers den Kurs und sein Datum, auf
denen sie beruhen.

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
Ziel auch an seiner Zeile im Bereich *Nicht zugeordnet*. Eine
Elternkategorie ohne eigenes Gewicht zählt mit der Summe der Ziele ihrer
Unterkategorien, auf jeder Ebene: Ihre Soll-Spalte zeigt diese Summe, die
Zeile unter ihrem Namen lautet
*Unterkategorien Σ 40% (kein eigenes Gewicht)*, und die Σ-Kopfzeile zählt
sie mit, sodass kein Plan oben 0 % zeigt, während er darunter steuert. Der
Cash-Abschnitt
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
**Als Standard festlegen** im Zeilenmenü einer Ansicht merkt sich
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
Ansicht, Benchmark und Sprache aus der Adresse, zu der sie zurückführt.
**Eine anderswo gelöschte Ansicht** (seit Sprint 40, Issue #1530): Wird die
aktive Ansicht gelöscht, während die Seite offen ist — in einem anderen Tab
oder von deinem Agenten —, fällt beim nächsten Lesen der Zahlen (etwa beim
Wechsel des Zeitraums) jede Zahl auf einmal auf Alles zurück: die Summe im
Kopf, Wertpapiere und Cash, die Aufteilung, die Performance mit ihren
Vergleichen, der Beitrag, das Wertdiagramm und die Positionen, auf beiden
Reitern. Ein Hinweis sagt das: „Die gewählte Ansicht existiert nicht mehr —
es wird Alles angezeigt.“ Ein Dashboard tut dasselbe, siehe
[Übersicht und Dashboards](/de/handbook/overview-and-dashboards.html).
Teilen sich die Buckets der aktiven
Ansicht ein Konto, erinnert ein Badge neben der Summe — *Überlappende Buckets –
Konten nur einmal gezählt* — daran, dass sich Werte je Bucket überschneiden und
nicht summiert werden dürfen; die Summe selbst ist bereits dedupliziert.
Ansicht-bezogene Performance-Reihen tragen das Label *Zusammensetzung per
heute*: die aktuelle Bucket-Zuordnung der Ansicht gilt rückwirkend für die
gesamte Historie, und Bucket-Änderungen stehen im Audit-Journal. Nach der
einmaligen ADR-0024-Migration, die aus jedem Portfolio einen Bucket und eine
gleichnamige Ansicht gemacht hat, zeigt die Ansichten-Seite einen **schließbaren
Hinweis** mit den angelegten Ansichten; das Schließen wird gemerkt. (Leere
Datenbank migriert und Daten erst danach eingespielt? Einmal
`mix portfolixir.seed_scope_buckets` ausführen, um die fehlenden
Bucket/Ansicht-Paare anzulegen — der Befehl ist idempotent.) Die
Standard-Ansicht ist auch über die API (`GET`/`PUT
/api/v1/settings/default_view`) und die MCP-Tools
`portfolixir.settings.get_default_view` / `set_default_view` les- und setzbar.
Durchgearbeitete Klick-für-Klick-Setups (Haushalts-Aufteilung,
Strategie-Ansichten, PP-Migrationsgewohnheiten) stehen im Leitfaden
[Buckets & Ansichten](/de/guides/buckets-and-views.html).

**Die SOLL-Seite folgt der aktiven Sicht (ADR-0020).** Die Spalten Ziel, Drift
und *Σ Soll oberste Ebene* der Drift-Tabelle spiegeln den **Plan der aktiven
Sicht** für die gewählte Klassifizierung wider — IST und SOLL bewegen sich immer
zusammen. Beim Wechsel des **Sicht-Umschalters** oben auf der Seite springen
beide Seiten gleichzeitig auf den Plan dieser Sicht, sodass nie zwei Pläne zu
einer Σ über 100 % oder einer Geisterzeile vermischt werden. Die eingebaute
Ansicht **Alles** (früher *Total*) liest den portfolioweiten Plan ohne Ansicht. Ein dezenter Punkt auf einem
Sicht-Chip markiert die Sichten, die bereits einen Plan für die aktuelle
Klassifizierung oder ein Cash-Ziel tragen, sodass gesteuerte und reine
IST-Sichten auf einen Blick unterscheidbar sind.

**Kein Plan für die aktive Ansicht?** Hat die aktive Ansicht weder einen Plan
für die gewählte Klassifizierung noch ein Cash-Ziel, bleibt die Allokation
**nur IST**: Sunburst und die
Spalten Wert/Ist zeigen weiter die tatsächliche Aufteilung, aber es gibt keine
Spalten Ziel, Drift oder Σ. An ihrer Stelle erklärt ein Hinweis — *Kein Soll-Plan
für diese Ansicht* — die leere SOLL-Seite. Auf einem eigenen Baum **verlinkt
er direkt in den
Klassifizierungs-Plan-Editor, mit dieser Ansicht und Klassifizierung bereits
vorausgewählt** (`/classifications/<id>?view=<Ansicht>`, der eigene Parameter
des Ansichten-Umschalters), sodass sich der Plan anlegen lässt, ohne beides
erneut zu wählen. Auf einem vordefinierten Baum (Anlageklasse, Währung),
dessen Seite keinen Plan-Editor hat, trägt der Hinweis keinen Link und sagt
stattdessen, wo ein solcher Plan geschrieben wird: „Ein Soll-Plan auf einem
vordefinierten Baum wird über die API oder vom Agenten geschrieben
(portfolixir.targets.set).“

**Eine Ansicht mit Cash-Ziel ist nie nur IST.** Das Cash-Ziel gehört der
Ansicht und gilt für jeden Baum. Ohne Plan für den gewählten Baum bleiben
darum die Spalten Ziel und Drift und die Σ: Die Cash-Zeile zeigt das
Cash-Ziel der Ansicht und ihre Drift dagegen, und jede Kategorie zeigt für
beides einen Strich, weil eine Zeile ohne Ziel keine Drift hat. Das Ziel der
Cash-Zeile ist immer das Cash-Ziel der aktiven Ansicht, oder ein Strich,
wenn keines gesetzt ist.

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
ersten Zeile, und nicht zusätzlich in ihrem Startwert. Ist eine Benchmark
gewählt, hat die Tabelle eine Spalte je Benchmark, hier und im
Performance-Abschnitt eines Dashboards (seit Sprint 40, Issue #1527): jede
Zeile zeigt die Rendite der Benchmark über den Abschnitt dieser Zeile, einmal
gekauft und nach derselben Regel verkettet wie die eigene TTWROR der Zeile,
sodass beide Spalten denselben Monat oder dasselbe Jahr vergleichen. Eine
Zeile, die vor dem ersten Kurs der Benchmark endet, zeigt „—“. Beginnen die
Kurse der Benchmark innerhalb des Zeitraums, zählt die erste Zeile, die sie
erreicht, ab ihrem ersten Kurs und nennt ihn unter der Zahl („ab
28.11.2026“). Geld und Prozente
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

### Performance (TTWROR)

Portfolixir meldet die **echte zeitgewichtete Rendite** so, wie es Portfolio
Performance tut: das Portfolio wird ab der ersten Transaktion jeden Tag bewertet,
ein- oder ausgezahltes Geld (Einzahlungen, Entnahmen, Lieferungen und
Saldo-Snapshot-Sprünge), wird neutralisiert, und die täglichen Renditen werden
verkettet. Das Ergebnis misst, wie gut die **Investitionen** abgeschnitten haben,
unabhängig davon, wann Geld bewegt wurde — Dividenden, Zinsen, Gebühren und
Steuern zählen als Teil der Rendite.

**Geld, das hereinkommt, zählt zu Beginn des Tages, Geld, das hinausgeht, an
seinem Ende** (Issue #1706). Was hinausgeht, war da, während sich die Kurse
bewegten. In einer Ansicht mit einem Depot ohne sein Verrechnungskonto ist ein
Verkauf Geld, das hinausgeht, und ein Kauf Geld, das hereinkommt. Zehn Aktien,
gehalten zu 100,00 und alle zu 90,00 verkauft, zeigen dort -10 %, wie in einem
Portfolio, das sonst nichts hält. Die Flüsse eines Tages werden zuerst
verrechnet: Kauft die Ansicht von diesem Erlös am selben Tag andere Aktien, kam
kein Geld herein und keines ging hinaus. Aktien, die am selben Tag gekauft und
wieder verkauft werden, können keinen Kauf dieses Tages bezahlt haben. Sie
zählen als Geld, das hereinkam und hinausging: Für 1.000,00 gekaufte und für
900,00 verkaufte Aktien zeigen -10 % in einer Ansicht, die sonst nichts hält,
auch wenn sie dazwischen in ein anderes Depot der Ansicht übertragen wurden.
Hielt das Depot schon vorher welche, gelten diese als zuerst verkauft.

**Ein Tag, der unter null beginnt, hat keine Rendite** (Issue #1710): ein
überzogenes Konto oder leer verkaufte Aktien in einer Ansicht, die nur das Depot
umfasst. Was an diesem Tag hereinkommt, bezahlt zuerst die Schuld, und der Rest
sagt nichts darüber, was gearbeitet hat. Ein Minus von 900,00, das mit 905,00
ausgeglichen wird, davon 5,00 Gebühr, trägt darum nichts zur Rendite bei. Sie
geht mit dem nächsten Tag weiter, der nicht unter null beginnt.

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

**Was keinen Wechselkurs hat, steht außerhalb der Rendite** (Issue #1690).
Solange für eine Währung kein Kurs zur Basiswährung gespeichert ist, zählt
null, was in ihr gehalten wird. Kommt der erste Kurs, kommen die Wertpapiere
und das Bargeld in dieser Währung zu Preis und Kurs dieses Tages hinzu, und
ihre Rendite beginnt dort. Was ein Kauf oder ein Übertrag in eine solche
Währung bewegt, geht zum gebuchten Betrag ab. Beides ist weder Gewinn noch
Verlust. 1.000,00 USD, eingezahlt und für zehn Aktien ausgegeben, zeigen am Tag
des ersten Dollarkurses neun Tage später eine TTWROR von 0 %, gleich, was die
Aktien wert sind. Das Geldergebnis enthält, was hinzukam, denn die Summe ist um
diesen Betrag gestiegen. Die Seite nennt ihn neben den Nettoflüssen, „ohne
Wechselkurs“, und IRR, Vermögens-Multiplikator und Sparplan lesen ihn als
eingezahltes Geld. Was die Aktien zwischen dem Kauf und dem ersten Kurs
verdient haben, steht in keiner Rendite. Eine Lücke nach dem ersten Kurs ist
etwas anderes: Über sie gilt der letzte Kurs weiter.

Daneben zeigt Portfolixir die **geldgewichtete Rendite (IRR)** — die einzelne
annualisierte Rate, die die datierten Einzahlungen, Auszahlungen und den Endwert
des Zeitraums auf null abzinst, die Zahl, die Portfolio Performance neben TTWROR
zeigt. Wo TTWROR das Timing der Geldflüsse ignoriert, spiegelt der IRR es wider,
sodass die beiden unterschiedlich ausfallen, wenn Geld zu guten oder schlechten
Zeitpunkten bewegt wurde. Der IRR zeigt `—`, wenn es keine Rate zu berechnen gibt
(keine Flüsse beider Vorzeichen oder der Solver findet keine) und wenn sie über
100.000 % im Jahr liegt.

Weil eine Max-Zeitraum-TTWROR in den Tausenden *kein* Vermögens-Multiplikator
ist (sie sagt, was aus einer Einheit vom ersten Tag geworden wäre, nicht, was
das tatsächliche Geld getan hat), trägt dieselbe Auswertung auch die
geldgewichteten Begleiter
([ADR-0034](/decisions/0034-money-weighted-metrics.html)): das **eingesetzte
Kapital** (Wert zum Periodenbeginn plus externe Nettoflüsse, plus was ohne
Wechselkurs hinzukam, abzüglich dessen, was so abging), den
**Vermögens-Multiplikator** (Endwert ÷ eingesetztes Kapital; `n/a` bei
eingesetztem Kapital von null oder darunter — nie ein negativer
Multiplikator) und die **Perioden-MWR**, die nicht annualisierte Form des
IRR, die kurze Fenster anzeigen. Auch ein Fenster von wenigen Tagen hat sie,
wie groß die Rate eines ganzen Jahres auch wäre, solange Geld darin
lag: ein Portfolio ohne Flüsse, das bis zum 2. Januar 2,5 % gewinnt, zeigt für
das laufende Jahr eine MWR von 2,5 %. In einem Fenster unter einem Jahr zeigt
die MWR `—` mit den Worten „keine Angabe, Tage ohne Geld", wenn mehr als einer
von zwanzig seiner Tage, den letzten nicht mitgezählt, ohne Geld endete: vor der
ersten Einzahlung oder zwischen einem Verkauf und dem nächsten Kauf. Die MWR ist
die Rate eines Jahres über das ganze Fenster; die Rate der Tage mit Geld würde
sonst auf die Tage ohne Geld hochgerechnet. Eine Ansicht, deren 1.000,00 am
19. Dezember eingingen und am 22. bei 1.010,00 stehen, zeigt für das laufende
Jahr ein Ergebnis von 10,00 und eine TTWROR von 1 %, aber keine MWR: Sie läse
sich als +224,6 %. Ein einzelner Tag, etwa das laufende Jahr am 1. Januar, hat
keine Jahresrate: Die MWR zeigt `—` mit „keine Angabe, nur ein Tag“. Jede
Kachel eines Dashboards, die die MWR zeigt, sagt dieselben Worte neben ihrem
Strich. Ein Zeitraum, der unter null beginnt, mit einem überzogenen
Konto, zählt diese Schuld als Geld, das am ersten Tag empfangen wurde (Issue
#1710). Er hat weder IRR noch MWR, wenn mehr als einer von zwanzig dieser Tage
ohne Geld endete, wie lang er auch ist, denn die Rate dieser Tage ist die Rate
der Schuld. Genau vier
Buchungsarten zählen als externe
Flüsse — Einzahlung, Entnahme, Ein- und Auslieferung (zum vollen
Transaktionswert) — plus der Sprung einer Saldo-Anpassung; alles andere
(Dividenden, Zinsen, Gebühren, Steuern, Käufe/Verkäufe, interne
Überträge) ist Performance, kein Fluss. Fremdwährungsflüsse werden zum
gespeicherten Kurs des Flussdatums über den EUR-Hub umgerechnet; das
Ergebnis ist die Rendite des EUR-Anlegers inklusive Währungseffekt. Die
API-Antwort und beide Performance-MCP-Tools liefern `invested_capital`,
`unrated_value`, `wealth_multiple` und `mwr` als Decimal-Strings neben
`ttwror` und `irr`.

Die Performance wird auf der Vermögensseite gezeigt und ist je Zeitraum
verfügbar — laufendes Jahr, ein, drei oder fünf Jahre, seit der ersten
Transaktion, ein einzelnes Kalenderjahr (`year=YYYY`) oder ein eigener
`from`/`to`-Datumsbereich — über die API
(`GET /api/v1/portfolios/:id/performance`) und das
MCP-Tool `portfolixir.portfolios.performance`, optional mit der vollständigen
täglichen Bewertungsreihe zum Charting. Die Methode und ihre Abwägungen sind in
[ADR-0010](/decisions/0010-ttwror-performance-series.html) festgehalten.

#### Während eine Kurve neu berechnet wird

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
Chart-Tooltip — beantwortet, ob die Auswahl den Index geschlagen hat. Der
Tooltip nennt die eigene Rendite der Benchmark am gezeigten Tag, die Zahl,
auf der der Vergleichsblock und die Abfrage deines Agenten enden (seit Sprint
40, Issue #1526). Eine Benchmark, deren Kurse innerhalb des Zeitraums
beginnen, wird einmal zu ihrem ersten Kurs gekauft: ihre Linie beginnt dort
auf der Höhe des Portfolios, sodass beide ab diesem Tag vergleichbar sind,
der Tooltip nennt den Tag nach der Zahl, „seit 28.11.2026“, und das ⓘ des
Abschnitts sagt, dass die Benchmark zu ihrem ersten Kurs gekauft wird,
später als der Beginn des Zeitraums. Eine Benchmark, die den Zeitraum
abdeckt, nennt kein Datum.
**Sparplan** — Eröffnungswert des Zeitraums und jede Einzahlung oder Entnahme
am selben Tag zum Kurs jenes Tages in die Benchmark investiert, ohne Gebühren
und Steuern, ebenso was ohne Wechselkurs hinzukam oder abging — ergibt einen
Endwert; der Vergleichsblock neben TTWROR/IRR
zeigt den realen Endwert minus diesem Wert als Kennzahl, daneben das
Einmal-gekauft-Paar und die beiden IRRs auf identischen Flüssen, unter einem
Jahr die beiden MWRs. Jede Seite wird nach ihren eigenen Tagen ohne Geld
gefragt: Ein Portfolio, das am zehnten Tag all sein Geld verloren hat, zeigt
`—` neben der eigenen MWR der Benchmark. Wurde das Geld des Portfolios
ausgezahlt, sagt die Zeile für beide „keine Angabe, Tage ohne Geld“.
Beginnen die Kurse der Benchmark später als der Zeitraum, nennt der Block
ihren ersten Kurs: „ab dem ersten Kurs am 28.11.2026: 2 Flüsse bis dahin gehen
über den Anfangswert ein“. Ein Fluss davor wird nicht an seinem Tag angelegt,
er steckt im Wert, mit dem der Vergleich beginnt. Das synthetische Portfolio ist reibungsfrei, was den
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

#### Das Wertdiagramm nach Kategorien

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
nicht zugeordnete Rest Grau, „Sonstige“ ein neutrales Grau. Jedes Band ist
eine zarte Tönung seiner Farbe mit der Oberkante in voller Farbe, und der
Farbpunkt der Legende trägt die volle Farbe; die Werte der Achse stehen bei
jeder Breite in einer Spalte links neben dem Diagramm, nie auf einem Band.
Ein Band, das an einigen Tagen negativ ist, etwa ein für ein, zwei Tage
überzogenes Konto, wird als zwei Flächen gezeichnet, über und unter der
Nulllinie, die untere mit ihrer Kante unten; ein Band, das das Vorzeichen
wechselt, liegt direkt an der Nulllinie und kreuzt so kein anderes Band. Die Achse reicht dann einen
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
gefilterten Kategorie. Die Linie der Ansicht zählt ihre Flüsse ebenso. Ein
Band, das die ganze Ansicht hält, kann trotzdem von der fetten Linie
abweichen, aus zwei Gründen: In ihr stehen auch die Gebühren und Steuern von
Trades, die in keiner Linie eines Bandes stehen, und sie hat eine Rendite an
einem Tag, der bei null beginnt, wenn nach einem vollständigen Verkauf wieder
gekauft wird. Ein Band, das erst im Zeitraum Wert bekommt, etwa
durch den ersten Kauf in einer neuen Kategorie, beginnt an diesem Tag bei
0 %, markiert durch einen Punkt, und seine Legendenzeile sagt, ab wann. Ein
Tag, an dem ein Band bei null oder darunter beginnt, weil alles verkauft ist
oder im Zeitraum leer verkauft wurde, trägt keine Rendite bei: seine Linie
wartet, bis das
Band wieder über null liegt, sodass das Eindecken nie auslöscht, was das
Band zuvor verdient hat. Es
stehen höchstens acht Linien da, die größten nach Wert am Ende des
Zeitraums; Cash und der nicht zugeordnete Rest haben keine. Die Legende
nennt die fette Linie zuerst, dann die TTWROR jeder Linie und keinen
Betrag, der Privatsphäre-Modus lässt sie also, wie sie ist. Ein Klick auf
eine Linie oder eine Legendenzeile filtert wie in der Ansicht Wert. Auch die
Ansicht steht in der Adresse (`scale=ttwror`), und Ihr Agent liest dieselben
Linien mit `scale=ttwror` über den Bänder-Abruf und die Tools.

#### Beitrag je Position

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
Abrechnungsdifferenzen von Käufen und Verkäufen). Kam Geld mit dem ersten
Wechselkurs einer Währung in die Summe oder verließ es sie in eine Währung ohne
Kurs, steht es in einem vierten Posten, „Wert ohne Wechselkurs“: Keine Position
hat es verdient, und es steht in keiner Rendite. Jeder Posten wird aus seinen
eigenen Buchungen summiert, und keiner ist ein Ausgleichsbetrag. Die Positionen
und diese Posten ergeben zusammen genau das Geldergebnis des Zeitraums:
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
deren erster Kurs am ersten Tag des Zeitraums kam, beginnt bei
null, und ihr ganzer Wert ist ihr Beitrag, also sagt ihre Zeile es. Eine
Position, deren Währung noch keinen Wechselkurs hatte, beginnt mit dem ersten:
Ihr Wert dieses Tages ist ein Fluss in sie hinein, und ihr Beitrag ist, was sie
von da an verdient hat, abzüglich der Gebühren ihres Kaufs. Ein Zeitraum ohne
Inhalt zeigt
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
ganzer Saldo auf einmal ins Ergebnis des Zeitraums und in den Posten „Wert ohne
Wechselkurs“: Geld, das sichtbar wurde, kein Währungsgewinn (bei einem
überzogenen Konto kein Währungsverlust). Der Währungseffekt auf Bargeld beginnt
am Tag danach. Der Hinweis unter der Tabelle nennt
ein solches Konto wie eine Position — mit seinem Saldo in der eigenen
Währung, den Tagen, an denen es null zählte (der Tag vor dem Zeitraum, dessen
Schluss der Anfangswert ist, eingeschlossen), und dem Grund — und sagt, wenn
der erste Wechselkurs im Zeitraum kam, während das Konto noch Geld hielt, an
welchem Tag der Saldo in diesen Posten kam; seine Zeile trägt den
Vermerk des Kontos („Tagesgeld CHF: 18 Tage mit 0 bewertet“). Ein Konto, das
am letzten Tag des Zeitraums noch keinen Wechselkurs hat, „zählt bis zum Ende
des Zeitraums null“. Bei einem Zeitraum, der nach dem Tag des ersten
Wechselkurses beginnt, verschwindet das Konto samt seinem Posten aus Tabelle und
Hinweis. Weil die historischen Wechselkurse von selbst kommen (siehe
*Wechselkurse und Bewertung*), bleibt ein solches Konto nur, wo sie es nicht
konnten: bei einer Währung, die die EZB nicht veröffentlicht, bei Geld vor
1999 oder auf einer Instanz, die sie noch nicht geholt hat (kein Netzwerk,
Hintergrund-Downloads abgeschaltet).

{% include screenshot.html name="contribution" alt="Beitrag je Position über ein Jahr: Anfangswert, Zu-/Abflüsse, Erträge, Kosten, Endwert und Beitrag der zehn größten Positionen mit ihren Balken, Alle 34 anzeigen, die drei Posten ohne Position, die Summenzeile und ein Hinweis auf die Positionen, die an einigen Tagen null zählten" width="1220" height="934" %}

*Beitrag je Position auf dem synthetischen Demo-Datensatz.*

### Cashflow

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
Trade wie jeder andere, und er trägt die Gebühren und Steuern des Verkaufs
nur für seine eigenen Stücke: Bei 20 mit 40,00 EUR Gebühren und Steuern
verkauften Stücken, 5 davon gekauft, trägt der Trade der 5 davon
10,00 EUR. Eine Achtung-Notiz nach dem Kurs-Hinweis nennt, wie
viele Verkäufe eine solche Stückzahl haben, ihre Aufklappliste jeden als
Wertpapier · Datum · Stückzahl ohne Gegenstück („15,0000 Stück“). Sie trägt
keine Schaltfläche, denn nichts auf der Seite kann den fehlenden Kauf
liefern.

{% include screenshot.html name="income" alt="Die Facette Trades im Cashflow: der Hinweis auf einen Verkauf ohne Wechselkurs an seinem Schlussdatum mit der Nachlade-Schaltfläche, der Hinweis auf Verkäufe ohne zugeordneten Kauf, realisierte Summe, Trefferquote und durchschnittliche Haltedauer und vier abgeschlossene Rundläufe mit ihrer Spalte p. a." width="1440" height="1862" %}

*Cashflow → Trades auf dem synthetischen Demo-Datensatz.*

**Nach dem Verkauf** (Sprint 26, FR-50) folgt der Trade-Liste: wie sich jedes
verkaufte Wertpapier danach bewegt hat, eine Zeile je **Verkaufsbuchung** — nicht je
FIFO-Rundlauf, ein Verkauf eingelieferter Stücke oder einer, der zwei Lots
schließt, ist also eine Zeile. Ein Verkauf mit Datum nach heute steht ab
seinem Tag hier
([eine Buchung zählt ab ihrem Datum](/de/handbook/transactions.html)).
Jede Zeile zeigt den Verkauf (Datum, Stück ×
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
anteilig. Ein Kauf mit Datum nach heute nimmt den Erlös erst ab seinem Tag;
bis dahin ist das Geld nicht gewechselt. Die dritte Spalte heißt dann
**Angelegt** — was diese Käufe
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
Tabelle nennt die Zeilen, die in der Summe fehlen. Die Zeile **Gesamt** des Tabs
ist die Summe, die die **Übersicht** des Wertpapiers zeigt, und ein Depot ohne
Einstand in der Währung des Wertpapiers fehlt im unrealisierten Ergebnis und
wird genannt (siehe [Wertpapiere](/de/handbook/securities.html#wertpapier-detailchart)). Die **Offenen Positionen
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

{% include screenshot.html name="trades-tab" alt="Der Trades-Tab eines Wertpapiers unter der Wertpapierliste: ein abgeschlossener Trade über 780 Tage mit Ø Kauf und Ø Verkauf, seiner Rendite p. a. und seinem realisierten G/V, darunter die Regelzeile" %}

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

Alle vier zählen eine Buchung ab ihrem Datum (Issue #1689), wie die Salden und
der Gesamtwert auf der Vermögensseite: Eine Einzahlung, eine Zahlung oder eine
Gebühr mit Datum nach heute steht hier bis zu ihrem Tag in keinem Jahr, keinem
Monat, keiner Zeile und keiner Summe
([eine Buchung zählt ab ihrem Datum](/de/handbook/transactions.html)).

Jede Kennzahl des Bereichs nennt, was sie enthält: der Income-Bereich schreibt,
dass er *Dividenden und Zinsen* abdeckt und realisierte Gewinne, Ein- und
Auszahlungen sowie Kosten **ausschließt**. Das ist keine Dekoration — genau
diese Auslassungen sind der Grund, warum es die anderen Bereiche gibt, und wer
sie nicht kennt, liest die Seite als „alles Geld, das hereinkam".

#### Income (Dividenden und Zinsen)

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
Der Bericht ist auch über die API (`GET /api/v1/portfolios/:id/income`, über
alle Portfolios `GET /api/v1/income`) und das MCP-Tool
`portfolixir.portfolios.income` verfügbar.

### Snapshots (was wäre, wenn ich es behalten hätte?)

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
  Handelsgebühren und -steuern des Zeitfensters als Geld, das am Ende des
  Tages hinausgeht, statt als Verlust gewertet werden;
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
[API und MCP](/integration/api-and-mcp.html) bereit.

**Das Formular hat eine Adresse** (Sprint 42): `/snapshots?form=new`
öffnet die Seite mit dem Aufklappen **Neuer Snapshot** offen und seinem
Namensfeld im Blick und im Fokus, der Vergleich weiter auf dem neuesten
Snapshot. Das Öffnen schreibt nichts; jeder andere Wert von `form` öffnet
die Seite, wie sie ist. Ein Speichern verlässt diese Adresse für die des
neuen Snapshots und ersetzt sie im Verlauf des Browsers, sodass „Zurück“
zur Seite führt, von der der Link kam, nicht wieder zum leeren
Formular. **Neuer Snapshot →** in den Widgets
**Snapshot-Liste** und, solange es keinen Snapshot gibt, **Snapshots**
führt dorthin. Die Tab-Leiste von Vermögen öffnet das Dashboard
**Snapshots**, das den Vergleich und die Liste als Widgets hält; diese
Seite bleibt, als Seite des Formulars (siehe
[Überblick und Dashboards](/de/handbook/overview-and-dashboards.html#die-dashboards-steuern-und-prognosen-und-ein-link-zu-einem-formular)).
