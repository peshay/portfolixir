---
layout: docs
title: Klassifizierungen und Ziele
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Klassifizierungen und Ziele."
lang: de
lang_en: /handbook/classifications-and-targets.html
lang_de: /de/handbook/classifications-and-targets.html
kind: lookup
order: 7
---

## Was du hier siehst

Unter Klassifizierungen ordnest du deine Wertpapiere in Bäume aus Kategorien: die eingebauten Bäume Anlageklasse und Währung, die jedes Wertpapier von selbst füllt, und eigene Bäume mit Namen und Farben, die du wählst. Die Übersicht hat eine Zeile je Baum mit seinen Kategorien und Ebenen, wie viele Wertpapiere zugeordnet sind und wie viele nicht, und dem Soll-Plan, den er trägt; + legt einen neuen Baum an. Ein geöffneter Baum zeigt jede Kategorie mit „Positionen“, „Wert“, „Einstand“ und „Ergebnis“, in Euro, für die Positionen, die heute in ihr stehen. Die Ansichtswahl unter dem Namen des Baums, „Alles“ oder eine deiner Ansichten, legt fest, welche Positionen jede Zahl zählt. Unter einem eigenen Baum hält der Bereich „Soll-Plan“ das Zielgewicht je Kategorie und das Cash-Ziel dieser Ansicht. Die Abweichung vom Plan liest du auf der Seite Vermögen.

{% include screenshot.html name="lookup-classifications-and-targets" alt="Ein Klassifizierungsbaum mit seinen Kategorien und ihren Zahlen, darunter der Soll-Plan." caption="Jede Kategoriezeile zeigt „Positionen“, „Wert“, „Einstand“ und „Ergebnis“ für das, was heute in ihr steht." %}

## Was du tun kannst

- [Einen Baum anlegen und seine Kategorien hinzufügen, verschieben oder löschen](#klassifizierungen-ziele-und-allokation)
- [Ein Wertpapier einer anderen Kategorie zuordnen](#klassifizierungen-ziele-und-allokation)
- [Zielgewichte und ein Cash-Ziel setzen und die Abweichung lesen](/de/guides/targets.html)
- [Einer einzelnen Position ein eigenes Ziel geben](#einen-soll-plan-auf-der-klassifizierungsseite-bearbeiten)
- [Einen Plan duplizieren, den Entwurf bearbeiten und aktivieren](#plan-versionen-duplizieren-entwurf-aktivieren)
- [Eine Position mit einer Ansicht aus der Steuerung nehmen](/de/guides/buckets-and-views.html)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Klassifizierungen, Ziele und Allokation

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
(siehe [API und MCP](/de/integration/api-and-mcp.html)).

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
Positions- und Kategoriegewicht. Was in die Summe zählt und als was ein Ziel
in einem Plan unter 100 % verglichen wird, steht unter
[Worauf ein Plan summiert](#worauf-ein-plan-summiert).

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
listet es jedes nicht zugeordnete Wertpapier. Sein **Wert** folgt in jedem
Bereich der Regel der Kategorien: Er ist die Summe der bewerteten Positionen,
darunter steht, wie viele er auslässt, und „—“ steht nur da, wenn keine
bewertet ist. Eine Ansicht, deren Buckets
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

#### Einen SOLL-Plan auf der Klassifizierungsseite bearbeiten

Zielgewichte sind nicht global: ein **SOLL-Plan gehört zu einer Ansicht**
(siehe ADR-0020). Ein Plan wird auf der **Klassifizierungsseite** bearbeitet, im
Bereich **Soll-Plan** der Detailansicht eines eigenen Baums. Er bearbeitet den
Plan der Ansicht, die die Seite liest — der im Ansichten-Umschalter unter dem
Baumnamen gewählten —, und sein Kopf sagt, welche („für Ansicht Langfrist“
neben **Soll-Plan**; „für Ansicht Alles“, wenn keine gewählt ist: der
portfolioweite Plan, der sich wie ein einziges globales Zielset verhält). Seit
#1091 hat der Bereich keinen eigenen Selektor mehr: Ein anderer Chip lädt die
gespeicherten Gewichte dieses `(Ansicht, Klassifizierung)`-Plans und das
Cash-Ziel dieser Ansicht — Alles und jede benannte Ansicht tragen
**unabhängige** Pläne, sodass derselbe Baum je Ansicht einen anderen
100 %-Plan oder gar keinen halten kann.

Die Zustände sind:

- **Noch kein Plan.** Der Bereich zeigt einen Leerzustand mit **Plan anlegen**
  und, wenn eine andere Ansicht bereits einen Plan für diesen Baum hat, einen
  Selektor **Aus anderer Ansicht übernehmen…**, der den Editor aus diesem
  Quellplan vorbefüllt; der Plan ohne Ansicht heißt dort **Alles**. Bis zum
  Speichern wird nichts geschrieben.
- **In jedem Zustand** trägt der Kopf des Abschnitts die Zeile **Cash-Ziel der
  Ansicht** mit eigenem **Cash-Ziel speichern**: Das Cash-Ziel gehört der
  Ansicht, nicht einem Baum oder einer Plan-Version. Darum steht die Zeile mit
  Plan, ohne Plan und auf einer archivierten Version da, und ein leeres Feld
  löscht es (#1531). Gemessen wird es am ganzen Portfolio.
- **Ein Plan existiert.** Jede Kategorie erhält ein **Soll %**-Feld; das
  Cash-Ziel der Ansicht steht darunter als Zeile ohne Feld („oben geändert,
  zählt hier mit“). **Plan speichern** schreibt die Kategorie- und
  Positionsziele und nie das Cash-Ziel. Eine Live-**Σ**-Fußzeile nennt beide
  Teile („Σ Kategorien 95 % + Cash-Ziel 5 %“) und zeigt die Summe des Plans,
  die eine Zahl, die auch Vermögen, die Übersicht und die API lesen (siehe
  [Worauf ein Plan summiert](#worauf-ein-plan-summiert)); sie aktualisiert
  sich beim Tippen:
  bei genau 100 % ein ✓, über 100 % ein ✗ mit dem gelben Abweichungshinweis.
  Ein Plan unter 100 % ist eine Wahl, kein Fehler (ADR-0040): Die Σ trägt kein
  Zeichen, und eine gedämpfte letzte Zeile **Nicht verteilt** zeigt, was der
  Plan nicht verteilt.
  Eine Elternkategorie, deren Kinder Ziele tragen, zeigt deren Summe neben
  ihrem Namen (**Kinder Σ**). Eine Elternkategorie mit leerem eigenem Feld
  zählt mit dieser Summe; eine mit eigenem Gewicht zählt mit ihrem Gewicht,
  und die Kinder Σ steht in der Abweichungsfarbe, wenn beide voneinander
  abweichen. Sie folgt jeder Eingabe wie die
  Σ-Fußzeile (ein Kind, das seinen Positionszielen folgt, zählt mit deren
  Summe) und blockiert das Speichern nie.
- **Plan löschen** löscht die Version, die der Bildschirm zeigt, mit ihren
  Kategorie- und Positionszielen. Die Seite nennt dabei diese Version und den
  Status, mit dem sie sie geladen hat: Hat ein anderer Tab oder der Agent sie
  inzwischen aktiviert oder archiviert, wird nichts gelöscht, die Antwort
  oben auf der Seite sagt, was von beidem geschah („Nicht gelöscht: „…“ wurde
  inzwischen aktiviert und steuert diese Ansicht. Der Plan wird im jetzigen
  Stand gezeigt; erneut löschen, wenn er weg soll.“), und der Editor zeigt die
  Version im jetzigen Stand. Das
  Cash-Ziel der Ansicht bleibt und steuert weiter: Die Vermögensseite zeigt
  dann die Cash-Zeile mit Soll und Drift und keine Kategorieziele, und die
  Rückfrage und der leere Zustand sagen das („Die Kategorien haben kein Ziel.
  Cash wird am Cash-Ziel der Ansicht gemessen: 5 %.“). Für diese Ansicht
  fällt sie nur
  dann auf nur IST zurück, wenn die Ansicht auch kein Cash-Ziel hat (kein
  SOLL, keine Drift).

**Ein vordefinierter Baum hat keinen Plan-Editor.** Anlageklasse und Währung
können trotzdem einen Plan tragen: Er wird über die API oder vom Agenten geschrieben
(`portfolixir.targets.set`), und die Seite des Baums sagt das dort, wo der
Editor stünde. Der Hinweis der Vermögensseite auf einen fehlenden Plan sagt
denselben Satz, statt auf eine Seite ohne Editor zu verlinken. Die Zeile
**Cash-Ziel der Ansicht** steht nur im Bereich Soll-Plan, auf der Seite eines
vordefinierten Baums gibt es sie also nicht; das Cash-Ziel der Ansicht setzt
du auf der Seite eines eigenen Baums oder über die API.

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
zählt diese Summe an ihrer Stelle. **Ein leeres Positionsfeld bedeutet „kein Positionsziel“** — nie null: Wer
das Feld einer gespeicherten Position leert und speichert, löscht dieses Ziel und
gibt die Steuerung an die Kategorie zurück; `0` ist ein Ziel von null und bleibt
erhalten. Das Zuklappen der Positionen einer Kategorie blendet die Zeilen nur
aus; ihre Werte werden weiter gespeichert.

#### Worauf ein Plan summiert

Eine Regel sagt, was das Ziel einer Kategorie ist und worauf ein Plan
summiert, und der Plan-Editor, Vermögen, die Übersicht, die eigenen Regeln, die
API und die MCP-Werkzeuge lesen alle diese eine Antwort (ADR-0040, Ergänzung
vom 2026-12-05; vor Sprint 37 rollte der Editor eine leere Elternkategorie
aus ihren Kindern auf, und jede andere Oberfläche zählte sie als 0).

**Das Ziel einer Kategorie hat drei Quellen, in dieser Reihenfolge, auf jeder
Ebene des Baums:**

1. die Summe ihrer Positionsziele, wo sie welche hat;
2. sonst ihr eigenes Gewicht, wo eines gespeichert ist, ein ausdrückliches
   0 % eingeschlossen;
3. sonst die Summe der Ziele ihrer Unterkategorien, wo mindestens eine davon
   eines hat.

Eine Kategorie mit keiner der drei hat kein Ziel. Eine **leere
Elternkategorie** — eine Kategorie ohne eigenes Gewicht über Unterkategorien
mit Ziel — zählt also mit deren Summe, und eine leere Unterkategorie über
Enkeln mit Ziel zählt genauso in ihre Elternkategorie. Eine Elternkategorie,
deren eigenes Gewicht und deren Kinder-Summe voneinander abweichen, zählt mit
ihrem eigenen Gewicht, und die Kinder Σ zeigt die andere Zahl daneben.

**Die Summe des Plans ist die Summe der Ziele der Kategorien der obersten
Ebene plus das Cash-Ziel der Ansicht.** Der Rest ist 100 % minus diese Summe:
die Zeile **Nicht verteilt**, bei jedem Lesen berechnet und nie gespeichert.
Eine Summe unter 100 % ist eine Wahl, eine Summe darüber wird als Fehler
markiert. Im vordefinierten Baum Währung liegt Cash in den
Währungskategorien, darum zählt das Cash-Ziel dort nicht in die Summe.

**Das Cash-Ziel zählt als Anteil am ganzen Portfolio und wird nie
hochgerechnet.** Die Drift der Cash-Zeile ist ihr Ist-Gewicht minus das Ziel
wie eingegeben, in jedem Plan.

**In einem Plan unter 100 % füllen die Kategorien mit Ziel, was das Cash-Ziel
übrig lässt.** Wo die Summe S über 0 und unter 100 % liegt und c das
Cash-Ziel ist, wird das Ziel t einer Kategorie oder einer Position als
t × (1 − c) / (S − c) verglichen. Ohne Cash-Ziel ist das t / S. Bei einer
Summe von 100 % ist es t, und über 100 % wird nichts hochgerechnet. Zwei
Ausnahmen: Im Baum Währung zählt das Cash-Ziel in dieser Formel als 0, weil
es dort kein Teil der Summe ist; und ein Positionsziel auf einem Wertpapier,
das in keiner Kategorie liegt, wird wie gespeichert verglichen. Eine Ansicht,
die allein mit einem Cash-Ziel steuert, rechnet nichts hoch: Ihre Cash-Zeile
driftet gegen das Ziel, und ihre Kategorien haben kein Ziel.

**Kein Ziel, keine Drift.** Eine Kategorie, der der Plan kein Ziel gibt, und
die Cash-Zeile ohne gespeichertes Cash-Ziel zeigen einen Strich für Soll und
für Drift, und eine Kategorie ohne Ziel gibt ihren Wertpapieren keinen
Rebalancing-Hinweis und wird von keiner Abweichungsschwelle ausgewählt. Ein
Wertpapier mit eigenem Positionsziel behält seine eigene Drift und seinen
Hinweis. Gespeicherte 0 % sind ein Ziel: Die Zeile driftet um ihr ganzes
Ist-Gewicht (ADR-0023, Ergänzung vom 2026-12-05).

Durchgerechnete Beispiele, in Prozent des ganzen Portfolios:

| Plan | Gehalten | Summe, Rest | Drift |
| --- | --- | --- | --- |
| Core 60, Satellite leer über 25 und 15 | 60 / 25 / 15 | 100, 0 | Satellites Ziel ist 40, aus seinen Kindern; jede Drift ist 0 |
| Eine leere Elternkategorie über Core 50 und Satellite 10; Cash-Ziel 40 | 50 / 10 / Cash 40 | 100, 0 | das Ziel der Elternkategorie ist 60; jede Drift ist 0 |
| Cash-Ziel 5, kein Kategorieziel | eine Kategorie 92, Cash 8 | 5, 95 | Cash +3,0 pp; die Kategorie hat keine Drift |
| Core 55, Cash-Ziel 5 | Core 95, Cash 5 | 60, 40 | Core wird als 55 × 0,95 / 0,55 = 95 verglichen, Drift 0; Cash 5 gegen 5, Drift 0 |
| A 30, B 30, kein Cash-Ziel | 50 / 50 | 60, 40 | jede wird als 30 / 0,6 = 50 verglichen, Drift 0 |

#### Was ein Speichern schreibt und löscht

**Plan speichern** schickt zurück, was das Formular trug, und ein Satz Regeln
entscheidet, was geschrieben und was gelöscht wird. Die Regeln gehören dem
Speicher, nicht der Seite (ADR-0030, Ergänzung vom 2026-12-05):

- **Ein leeres Kategoriefeld, das das Formular trug, löscht seine
  gespeicherte Zeile.** Ein leeres Feld ohne gespeicherte Zeile schreibt
  nichts, eine leere Elternkategorie bleibt also leer; `0` ist ein Ziel von
  null und wird gespeichert. Ein Feld, das mit dem gespeicherten Gewicht
  zurückkommt, wird nicht erneut geschrieben.
- **Ein leeres Positionsfeld löscht das Ziel dieser Position**; eines, das
  mit dem gespeicherten Gewicht zurückkommt, bleibt, wie es ist.
- **Eine Kategorie mit Positionszielen nimmt kein Gewicht aus dem Formular.**
  Schreibt oder löscht das Speichern eines ihrer Positionsziele, folgt die
  eigene gespeicherte Zeile der Kategorie deren Summe. Ändert das Speichern
  keines davon, bleibt die Zeile unberührt, auch wo sie von der Summe
  abweicht, weil ein anderer Schreiber (die API, der Agent) sie neben den
  Positionen gespeichert hat. Der Hinweis der Vermögensseite „In … steuern
  die Positionsziele: ihre Summe übersteuert das gespeicherte
  Kategoriegewicht.“ bleibt dann stehen, bis ein Speichern hier eines der
  Positionsziele dieser Kategorie ändert oder die Zeile der Kategorie über
  die API gelöscht oder auf die Summe gesetzt wird.
- Leert ein Speichern das **letzte** Positionsziel einer Kategorie und ist
  für die Kategorie kein Gewicht eingetragen, fällt das Gewicht der
  Kategorie, das nur der Summe folgte, mit weg: Die Kategorie steht dann ohne
  Ziel da statt mit einer Zahl, die niemand eingetragen hat.
- Eine **veraltete** Positionszeile (ihr Wertpapier wurde inzwischen einer
  anderen Kategorie zugeordnet) erscheint weiter dort, wo sie abgelegt wurde;
  unverändert zurückgeschickt bleibt sie, wie sie ist, eine Änderung wird mit
  dem Grund abgelehnt — leere sie stattdessen dort.
- **Ein Speichern, das nichts ändert, schreibt nichts**: keine Zeile, keinen
  Journaleintrag und keinen Plan, und die Seite antwortet „Keine Änderungen
  zu speichern.“, wo sie sonst „Plan gespeichert“ antwortet. Ein Speichern
  ist die Ausnahme: Eine Kopie, die auf einer Ansicht ohne Plan gespeichert
  wird und kein Gewicht trägt (der Quellplan ist leer), legt den leeren Plan
  der Ansicht an, wie **Plan anlegen**, und antwortet „Plan gespeichert“.

**Aus anderer Ansicht übernehmen… ersetzt den Plan.** Der Selektor befüllt
den Editor mit den Kategorie- und Positionsgewichten des Quellplans und nie
mit einem Cash-Ziel; geschrieben wird erst mit **Plan speichern**. Über einem
bestehenden Plan speichert dieses Speichern die übernommenen Zeilen und
löscht jede gespeicherte Zeile, die die Kopie nicht hat, in derselben
Transaktion, und ein Hinweis unter dem Formular sagt vor dem Speichern, wie
viele Zeilen gehen: „Speichern ersetzt diesen Plan durch die Kopie: 3
gespeicherte Zeilen werden entfernt.“ Die Zahl ist die des Speicherns selbst
und folgt dem, was nach dem Übernehmen getippt wird. Eine Kopie in eine
Ansicht ohne Plan hat nichts zu ersetzen und zeigt keinen Hinweis.

**Der Editor folgt dem Baum.** Wer im Baum über dem Editor eine Kategorie
anlegt, verschiebt oder löscht oder ein Wertpapier zuordnet oder die
Zuordnung entfernt, lädt den Plan mit dem Baum neu: Die Σ zählt den Baum, wie
er jetzt ist, das Ziel einer gelöschten Kategorie verlässt die Summe, eine
verschobene Kategorie wird dort summiert, wo sie jetzt liegt, und ein eben
zugeordnetes Wertpapier wird als Positionszeile angeboten. Was getippt und
noch nicht gespeichert ist, bleibt, wo seine Zeile noch existiert, auch ein
geleertes Feld; ein Feld, dessen Zeile weg ist, geht mit ihr; eine neue Zeile
zeigt, was für sie gespeichert ist. Eine anstehende Kopie bleibt anstehend,
und ihr Hinweis wird gegen den Baum, wie er jetzt ist, neu gezählt.
Umbenennen oder Umfärben einer Kategorie ändert am Plan nichts.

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
Seite springt. Die eigene Zeile des Cash-Ziels antwortet genauso: „Cash-Ziel
der Ansicht gespeichert: 5 %.“ oder, bei leerem Feld, „Cash-Ziel der Ansicht
gelöscht.“

#### Plan-Versionen: duplizieren, Entwurf, aktivieren

Seit ADR-0027 ist ein Plan eine **benannte Version** mit Status — *aktiv*,
*Entwurf* oder *archiviert* — und je Geltungsbereich gibt es höchstens einen
aktiven Plan. So wird eine Strategie umgebaut, ohne den alten Plan zu verlieren:

- **Plan duplizieren** kopiert den aktuellen Plan (seine Kategorie- und
  Positionsgewichte; das Cash-Ziel gehört der Ansicht und wird nicht kopiert)
  in einen **Entwurf**; der Editor wechselt
  dorthin, und sobald ein
  Geltungsbereich mehr als eine Version hat, tritt in der Versionszeile des
  Editors, neben **Plan duplizieren**, ein **Plan-Versions-Selektor** an die
  Stelle des Plannamens.
- Einen **Entwurf** zu bearbeiten und zu speichern berührt den aktiven Plan
  nie — die Vermögensseite folgt weiter dem aktiven Plan, und ein Hinweis im
  Editor sagt das auch. Das Cash-Ziel der Ansicht ist kein Teil einer
  Version: Seine Zeile im Kopf des Abschnitts bleibt auf einem Entwurf und
  auf einer archivierten Version offen, und die Σ des Entwurfs zählt den
  gespeicherten Wert.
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
  die ADR-0020-Bedeutung: der Geltungsbereich verliert seine Kategorieziele,
  und das Cash-Ziel der Ansicht bleibt (siehe **Plan löschen** oben).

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
  *Unterkategorien: X% von Y%*, wobei X die Summe der direkten Kind-Ziele und Y das
  eigene Ziel der Elternkategorie ist. Sie wird **gelb**, wenn X und Y abweichen.
  Unter einer Elternkategorie ohne eigenes Gewicht lautet sie
  *Unterkategorien Σ X% (kein eigenes Gewicht)*: Das Ziel der Elternkategorie
  ist diese Summe, es gibt also nichts, wovon sie abweichen könnte.
- Der Allokations-Header zeigt *Σ Soll oberste Ebene: Z%* — die Summe des
  Plans, die Ziele der obersten Kategorien **plus das Cash-Ziel** — in der
  Warnfarbe nur, wenn Z über 100 % liegt; unter 100 % ergänzt er „— Abweichung
  gegen den verteilten Anteil“, wo ein Ziel hochgerechnet wurde.

Gleichheit wird exakt geprüft (auf die gespeicherte Gewichts-Präzision), sodass
ein Hinweis nur dann hervorhebt, wenn die Zahlen wirklich abweichen. Die Hinweise
sind reine Orientierung; der Speicherpfad der Ziele lehnt frei
gewählte Gewichte nie ab.

**Cash ist Teil der Allokation.** Eine Ansicht kann ein **Cash-Ziel** speichern
(`cash_target_weight`, z. B. 5 %) — den SOLL-Anteil von Cash innerhalb derselben
100 %-Basis wie die Kategorien, gemessen am ganzen Portfolio und nie
hochgerechnet. Mit gesetztem Cash-Ziel ist die 100 %-Basis der
Allokation **Wertpapiere (innerhalb der aktiven Ansicht) + das Cash, das zur
Cash-Quote zählt** (die als *counts toward the cash quote* markierten Konten). Die
Drift-Tabelle zeigt dann eine eigene **Cash**-Zeile in eigener neutraler Farbe mit
Cash-Ist, -Ziel und -Drift, der Sunburst erhält ein Cash-Segment, und jeder
Kategorie-Prozentsatz schrumpft entsprechend, sobald Cash zur Basis hinzukommt.
Setze das Cash-Ziel in der Zeile **Cash-Ziel der Ansicht** des
Soll-Plan-Abschnitts auf der Klassifizierungsseite (je Ansicht), über die API (`PATCH /api/v1/portfolios/:id`)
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
