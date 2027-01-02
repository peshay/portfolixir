---
layout: docs
title: Übersicht und Dashboards
description: "Nachschlage-Seite des Portfolixir-Handbuchs: Übersicht und Dashboards."
lang: de
lang_en: /handbook/overview-and-dashboards.html
lang_de: /de/handbook/overview-and-dashboards.html
kind: lookup
order: 10
---

## Was du hier siehst

Die Startseite ist ein Dashboard: eine Fläche aus Widgets, jedes eine
kleine Karte mit einer Auswertung deiner Daten — mit Titel, einem ⓘ, das
sagt, wie seine Zahlen entstehen, einer Marke für den gezeigten Zeitraum,
den Zahlen und einer Fußzeile, die die gelesene Ansicht nennt. Der
Knopf zum Vergrößern in seinem Kopf zeigt ein Widget allein in seiner
vollen Größe, und der Knopf an seiner Stelle führt zurück. Die
mitgelieferte Vorlage „Überblick“ enthält
Gesamtwert, Datenqualität, Abseits des Ziels, Wertentwicklung, Allokation
und Drift, Tops und Flops, Dips im Vergleich, Bitcoin-Zyklus,
Verkaufsrückblick, Fällig und Snapshots. Über den Widgets nennt das Menü
„Alles ▾“ die Ansicht, die das Dashboard liest, und die Zeitraum-Leiste,
deine Schnellwahl neben „Zeitraum ▾“, legt den Zeitraum fest, dem jedes
Widget folgt.

Die Menügruppe „Dashboards“ führt zuerst den Überblick und die übrigen
Start-Dashboards — Bestände, Allokation & Ziele,
Snapshots, Risiko, Steuern, Prognosen und Cashflow —, danach deine eigenen
Dashboards. Ein Widget, das
nichts zu melden hat, behält seinen Platz mit einer ruhigen Zeile.

{% include screenshot.html name="lookup-overview-and-dashboards" alt="Das Dashboard „Überblick“: die Leiste mit Ansicht und Zeitraum über einem Raster von Widgets, oben Gesamtwert, Datenqualität und Abseits des Ziels, darunter die Wertentwicklung nach Kategorien, dann Allokation und Drift und Tops und Flops" caption="Die Leiste oben legt die Ansicht und den Zeitraum fest, die jedes Widget liest." %}

## Was du tun kannst

- [Die Ansicht und den Zeitraum eines Dashboards wählen](#übersichts-seite)
- [Die mitgelieferte Vorlage in ein eigenes Dashboard kopieren, eines umbenennen, umsortieren oder löschen](#übersichts-seite)
- [Widgets hinzufügen, verschieben, in der Größe ändern und entfernen](/de/guides/widgets.html)
- [Einen Zeitraum für ein einzelnes Widget festpinnen, die Ansicht eines Abschnitts Wertentwicklung merken oder einen eigenen Zeitraum anlegen](#übersichts-seite)
- [Ein Widget in seiner vollen Größe zeigen oder das Formular öffnen, zu dem es führt, und zurück](#die-volle-größe)
- [Einer Zahl der Datenqualität zu den Wertpapieren oder Buchungen folgen, die sie meint](#übersichts-seite)
- [Deinen Agenten nach denselben Zahlen fragen](/de/guides/connect-agent.html)

## So wird gerechnet

Die vollständigen Regeln dieses Bildschirms, so wie dein Agent und ein Prüfer sie lesen. Öffne einen Abschnitt, um ihn zu lesen.

### Übersichts-Seite

Der erste Eintrag der Menügruppe **Dashboards** (die Startseite, `/`) ist
ein **Dashboard** (ADR-0062, Sprint 31): Seine Karten sind **Widgets**, jedes ein vorhandener
Lesezugriff in einem Rahmen — sein Titel, ein ⓘ mit der Rechengrundlage
des Lesezugriffs, seine Zeitraum-Marke, **Vergrößern** (seine [volle
Größe](#die-volle-größe)), ein Menü ⋯ (der eigene Zeitraum des Widgets),
die Zahlen und eine Fußzeile, die die gelesene Ansicht nennt, mit einem
Link nur dort, wo das Widget zu einem Formular führt (Sprint 41). Der [Widget-Katalog](/de/guides/widgets.html)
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
  **Allokation & Ziele**, **Snapshots** und **Risiko** (jedes gespeichert
  unter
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
  (`/?scope=<Ansicht>`, `/?scope=total`); Ihre Standard-Ansicht bleibt, wie
  sie ist. Ist die Ansicht,
  die die Adresse nennt, inzwischen gelöscht (in einem anderen Tab, oder ehe
  ein Link auf sie geöffnet wurde), liest jedes Widget stattdessen Ihre
  Standard-Ansicht, und die Leiste sagt „Die gewählte Ansicht gibt es nicht
  mehr · liest …“. Trifft die Ansicht kein Konto, weil ihre Buckets gelöscht
  sind oder an keinem mehr hängen, steht überall 0, und die Leiste sagt
  warum, mit einem Link zu den Ansichten. Ein Widget eines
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
  Zeitraum liest; **1J** ist der Standard. Der Knopf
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
  das Thema; der aktive Zeitraum steht nicht
  auf dem Server, so können Telefon und Schreibtisch verschiedene zeigen),
  und sie bleibt, wenn Sie ein anderes Dashboard öffnen. Unter 600 px ist
  die Schnellwahl eine eigene Leiste, die Sie seitwärts wischen.
- **Jedes Widget sagt, welchen Zeitraum es zeigt**, als kleine Marke in
  der Zeile seines Titels: **3M**, solange es der Leiste folgt (ein
  Screenreader und der Tooltip der Marke sagen **folgt · 3M**); keine
  Marke für ein Widget, dessen Lesezugriff keinen hat (Datenqualität,
  Fällig, Abseits des Ziels, Dips im Vergleich, Bitcoin-Zyklus,
  Verkaufsrückblick, Snapshots), dessen Menü ⋯ das sagt; auch
  **Gesamtwert** folgt ihr, die Zeile unter dem Wert der
  kleinen Größe gilt dem Zeitraum; und wo das Widget stattdessen sein
  nächstes eigenes Fenster liest, beides: **Tops und Flops** liest 1T als
  Tag, 1W als Woche, 1M als Monat, 3M und 6M als Quartal, YTD als YTD und
  1J, 3J, 5J und Max als 1J; lfd. Monat und Vormonat als Monat, lfd.
  Quartal, Vorquartal und Q1 bis Q4 als Quartal, Vorjahr und ein Jahr als
  1J — bei 3M steht dort also **Quartal** und im Tooltip **3M, gelesen als
  Quartal**.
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
  Akzentfarbe, **Max** hinter einer kleinen Stecknadel, damit eine festgelegte Zahl nie als die
  der Leiste gelesen wird. **Folgt dem Dashboard (…)** im selben Menü hebt
  sie auf. Die Vorlage ist nur lesend: Ihr Menü bietet stattdessen
  **Anpassen**. Wurde das Dashboard anderswo geändert, seit die Seite es
  las (ein anderer Tab, Ihr Agent), wird die Festlegung nicht geschrieben:
  Die Seite zeigt das Dashboard, wie es gespeichert ist, und sagt es.
- **Ein Abschnitt Wertentwicklung merkt sich seine Ansicht** (Sprint 43;
  Ergänzung von ADR-0062 vom 31.12.2026, Punkt 3), und seit Sprint 44 **Dips
  im Vergleich** auf dieselbe Weise seine Tabelle und seine Tiefe. Was die
  **Wertentwicklung** als „Zeile“ zeigt, Wert oder Rendite über den Schalter
  neben ihrem Chart und die Ebene über ihr ⋯-Menü, ändert nur
  diese Seite: Ein Blick auf den Wert speichert nichts. Solange es von dem
  abweicht, womit der Abschnitt sich öffnet, steht **Ansicht merken** im selben
  Menü. Drücke ihn, und der Abschnitt öffnet sich von nun an so, auf jedem
  Gerät; der Knopf geht, denn es gibt nichts mehr zu merken. Zwei Abschnitte
  auf einem Dashboard merken sich je eine Ansicht, so kann sich einer mit
  der Rendite öffnen und der andere mit dem Wert nach Kategorien. Um eine
  gemerkte Ansicht wieder loszulassen, wähle **% (TTWROR)** und **Gesamt**
  und drücke **Ansicht merken** noch einmal. Es ist ein Schreibvorgang und
  ein Eintrag im Journal, im Eintrag des Widgets im Layout (`settings.mode`
  und `settings.level`), den auch dein Agent setzen kann. Eine Vorlage
  bietet **Ansicht merken** nicht an, ebenso wenig der Bearbeitungsmodus und
  die volle Größe einer Kachel, die keine Ansicht zu merken hat. Eine neue
  Größe im Bearbeitungsmodus lässt die gemerkte Ansicht fallen, denn nur
  eine „Zeile“ hat eine, und **Rückgängig** bringt sie zurück. Wurde das
  Dashboard anderswo geändert, seit die Seite es las, wird nichts
  geschrieben: Die Seite zeigt das Dashboard, wie es gespeichert ist, und
  sagt, dass die Ansicht nicht gemerkt wurde.
- **Bearbeiten** (ADR-0062 §7) schaltet ein eigenes Dashboard in den
  Bearbeitungsmodus; die Vorlage hat keinen (**Anpassen** kopiert sie
  zuerst). Jedes Widget erhält einen Griff, einen Größenschalter mit den
  Größen seiner Art und **×**. Eine Leiste am Fuß des Fensters, auch auf dem
  Telefon, hält **Widget hinzufügen** und **Fertig** bereit, wohin Sie auch
  gescrollt haben. **Widget hinzufügen** öffnet einen Dialog, in dem Sie ein
  Widget sehen, bevor Sie es hinzufügen: jede Art mit dem, was sie zeigt, nach
  Themen, und das Widget selbst mit Ihren eigenen Zahlen, in der Ansicht und
  im Zeitraum des Dashboards, in jeder seiner Größen, so breit, wie es auf dem
  Dashboard stünde (ein Streifen aus zwölf Feldern zeigt, wie viel davon die
  Größe einnimmt). **Dips und Crashes** beginnt als Zeile und in XL mit einem
  eigenen Zeitraum, **Max**, und listet so jeden Rückgang; der Dialog sagt das
  neben der Größe. Ansehen speichert nichts. **Hinzufügen** setzt das Widget
  in der Größe, die Sie sehen, an den ersten freien Platz, sagt, wohin, und
  bietet **Rückgängig** an; der Dialog bleibt für das nächste offen. Ein Griff
  lässt sich im breiten Raster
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
  Widget ohne Platz bis Zeile 200, angesagt am Widget (ein Hinzufügen in
  seinem Dialog). Wo das Dashboard kein Raster aus zwölf Spalten zeichnet (ein
  Telefon, ein Fenster, dessen Dashboard schmaler als 660 px ist), bietet
  der Modus **nach oben**, **nach unten**, den Größenschalter unter der
  Fußzeile jedes Widgets und **×**, aber keinen Griff, der nur im Raster
  zieht. Eine Größe ändert das Widget auch dort an Ort und Stelle, weil
  eine Größe in jeder Breite denselben Inhalt zeigt, und lässt jedes
  andere Widget in der Reihenfolge, die Sie sehen (Sprint 39). Wo diese
  Reihenfolge Lücken im Raster ließe, rückt das Widget vor das, das es
  überdeckt, wie im Raster. Eine Umstellung tauscht den Platz des Widgets
  mit dem seines Nachbarn oder ordnet das Raster in der neuen Reihenfolge
  neu, wo ihre Größen verschieden sind; danach schließen sich die Lücken.
  **Zurücksetzen** verwirft die ungespeicherte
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
- **Die Reihenfolge im Menü.** Sind zwei oder mehr Dashboards gespeichert,
  trägt die Leiste des Bearbeitungsmodus neben dem Namen **Platz im
  Menü**: eine Liste von 1 bis zur Zahl Ihrer Dashboards, die zeigt, wo
  dieses steht. Wählen Sie einen anderen Platz, speichert **Fertig** ihn
  mit dem Namen und dem Layout, alles oder nichts; die Dashboards zwischen
  den beiden Plätzen rücken um einen auf oder ab, und das Menü zeigt die
  neue Reihenfolge sofort. Das erste Dashboard im Menü ist das, das `/`
  öffnet. **Zurücksetzen** holt den gespeicherten Platz zurück. Das Journal
  bekommt einen Eintrag für dieses Dashboard und einen für jedes andere,
  dessen gespeicherte Position sich änderte. Wurde das Dashboard inzwischen
  anderswo geändert, verschiebt **Fertig** nichts, wie es auch sonst nichts
  speichert, und **Weiter bearbeiten** behält den gewählten Platz. Auch ein
  Dashboard, das Platz gemacht hat, gilt als geändert: Eine Bearbeitung,
  die in einem anderen Tab noch offen ist, erfährt es bei ihrem **Fertig**.
  Ein Start-Dashboard, das eine spätere Version mitbringt, steht direkt
  nach dem Überblick.
- **Die Breite entscheidet das Layout, nie das Gerät.** Sobald das
  Dashboard selbst 660 px breit ist (ein aufgeklapptes Telefon oder ein
  Tablet, und ab etwa 930 px neben der Seitenleiste), stehen die Widgets
  in einem Raster aus 12 Spalten an den Plätzen und in den Größen, die das
  Layout ihnen gibt; schmaler, ab 600 px Fensterbreite, in einem Raster
  aus zwei Einheiten, in der Lesereihenfolge des Layouts (Zeile, dann
  Spalte), zwei S, die aufeinander folgen, nebeneinander und jedes andere
  Widget über beide; unter 600 px in einer Spalte, jedes in voller Breite.
  **Außerhalb des Rasters zeigt jedes Widget, was es im Raster zeigt** —
  jede Größe seit Sprint 39, jede „Zeile“ seit Sprint 41: jede Zeile, jede
  Spalte und jede Zahl, in Telefonschrift, jedes Bedienelement mindestens
  44 px zum Antippen, und nichts in einer Kachel scrollt seitwärts. Die
  Tabelle eines Abschnitts wird auf einer Kachel unter 440 px zu Zeilen:
  der Name jeder Zeile und ihre führende Zahl (oder ihre Statusmarke) auf
  einer Linie, jede andere Spalte als Paar mit dem Namen der Spalte auf
  den Linien darunter, der Tabellenkopf weggelassen, da jedes Paar seine
  Spalte selbst nennt; **Beitrag je Position**, dessen sechs Spalten mehr
  Platz brauchen, wird unter 856 px zu Zeilen. Ein Strich, wo eine Zeile
  nichts hat, entfällt. **Wertentwicklung** setzt auf den Ebenen
  Kategorien und Wertpapiere ihre Tabelle in jeder Breite unter ihr
  Chart.
- **Die Widgets der Vorlage**, in ihrer Lesereihenfolge: **Gesamtwert**,
  **Datenqualität**, **Abseits des Ziels**, **Wertentwicklung**,
  **Allokation und Drift**, **Tops und Flops**, **Dips im Vergleich**,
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
  Tagen.“, „Noch keine abgeschlossenen Verkäufe gebucht.“). Wird das
  Fehlende auf einer Seite eingetragen, führt ein Link dorthin (Sprint 46):
  **Transaktion erfassen →**, **Crash-Benchmark wählen →**, **Ziele
  bearbeiten →** bei **Abseits des Ziels** ohne Plan. Die Vorschau in
  **Widget hinzufügen** sagt dasselbe, und vor der ersten Buchung, solange
  ein Dashboard statt Widgets die ersten Schritte zeigt, sagt sie das und
  verlinkt den Import.
- **Abstand zum Hoch** (Sprint 32, L und XL; für das Thema Krypto Lover)
  listet die Wertpapiere, die die Ansicht des Dashboards heute hält, mit
  ihrem Abstand zum 52-Wochen-Hoch, ihrem 52-Wochen-Hoch und ihrem größten
  Rückgang über 365 Tage, das am weitesten unter seinem Hoch zuerst; eines,
  dessen Schlusskurse nicht weit genug zurückreichen, zeigt „—“ und steht
  zuletzt. Seine Zahlen sind die Kennzahlen-Lesung je Wertpapier (`GET
  /api/v1/securities/<id>/metrics`), in der eigenen Währung des
  Wertpapiers, und sein ⓘ sagt, wie sie gemessen sind. Es sagt, wo ein
  Kurs steht, und nichts darüber, was zu tun ist.
- **Dips und Crashes** (Sprint 32, L, XL und Zeile; für das Thema
  Rücksetzer; bis Sprint 44 „Crash-Chart“) listet die Rückgänge des
  Crash-Benchmarks im Zeitraum des Widgets, den neuesten zuerst: ab 10 % unter
  dem letzten Hoch ein Crash, ab 5 % ein Dip. Jeder sagt, wie tief er ging,
  wie lange er vom Hoch bis zum Tief und vom Tief zurück zum alten Hoch
  brauchte und an welchen Tagen das war; die Balken einer Liste haben eine
  Skala. Ein Rückgang, der noch läuft, sagt das und hat noch keine Erholung;
  ein von Hand gezeichnetes Fenster sagt „manuell“. Über der Liste stehen der
  Abstand zum Hoch heute, die Zahl der Rückgänge, der tiefste und der längste
  und die gespeicherten Schlusskurse, jeder Rückgang rot hinterlegt, ein Dip
  blasser. **Ein Druck auf einen Rückgang** hebt ihn im Chart am stärksten
  hervor und nennt dort seinen Namen. Ein Rückgang ohne Namen heißt „Dip ab
  03.2026“ oder „Crash ab 03.2026“; sein Link **Namen geben** öffnet das
  Formular auf der [Seite Risiko](/de/handbook/risk.html#crashes) mit genau
  diesem Rückgang, und gespeichert wird erst dort. Die Dauern zählen
  Kalendertage zwischen den gespeicherten Daten, ab zwei Monaten in Monaten zu
  30,44 Tagen. Der Schalter „Ab 5 % · Ab 10 %“ lässt die Dips weg; er gilt bis
  zum nächsten Laden der Seite. Ein Dip innerhalb
  eines Crashs, der noch nicht erholt ist, ist kein eigenes Fenster, denn
  das Hoch ist dasselbe. Über **Widget hinzufügen** als Zeile oder in XL
  hinzugefügt, beginnt es auf **Max** festgepinnt und listet jeden
  gespeicherten Rückgang; **Folgt dem Dashboard** in seinem Menü ⋯ löst den
  Pin. Sonst folgt es dem Zeitraum des Dashboards, und eine auf 1M
  festgepinnte Kopie ist der Zoom. Seine Fenster sind die von
  `GET /api/v1/crashes?min_depth=dip`, seine Linie die bereinigten
  Schlusskurse der Kurs-Route.
- **Dips im Vergleich** (Sprint 44, L und XL) stellt die Rückgänge des
  Crash-Benchmarks nebeneinander, je eine Spalte, der neueste zuerst, und
  eine Zeile je Wertpapier, die des Benchmarks zuoberst. „Gefallen“ zeichnet
  die Kursrendite in EUR vom Hoch eines Rückgangs bis zu seinem Tief,
  „Erholt“ den Anstieg vom eigenen Tief des Wertpapiers über drei Monate und
  die Tage, bis sein alter Kurs wieder erreicht war. Die letzte Spalte
  zählt, in wie vielen beendeten Rückgängen das Wertpapier weniger fiel als
  der Benchmark oder vor ihm zurück war: „4 von 5“. **XL** zeichnet die sechs
  neuesten Rückgänge, **L** die drei neuesten, und beide zählen über
  dieselben sechs; die volle Größe zeichnet jedes Wertpapier und bis zu
  zwanzig Rückgänge und zählt über diese. Seine Schalter wählen die Tabelle,
  die Rückgänge ab 5 % oder ab 10 % und die Wertpapiere, heute gehaltene (die
  der Ansicht des Dashboards) oder den ganzen Katalog; in L stehen die beiden
  letzten im Menü ⋯, und die Fußzeile beginnt mit dem, was du dort gewählt
  hast. **Ansicht merken** speichert die Tabelle und die Tiefe.
  Ein Spaltenkopf sortiert. Dieselbe Tabelle steht auf der [Seite
  Risiko](/de/handbook/risk.html#crashes), dort steht auch, was jede
  Zelle und die Zählung sagen; ein Agent liest sie mit
  `GET /api/v1/crashes/comparison`. Das Widget ersetzt **Crashes im
  Vergleich** und **Erholer nach Crashes**: Ein Dashboard, das eines davon
  enthielt, enthält seit dem Update dieses Widget am selben Platz in
  derselben Größe, das zweite öffnet mit „Erholt“. Die Listen eines einzelnen
  Rückgangs stehen wie zuvor auf der Seite Risiko.
- **Die Abschnitte von „Allokation & Ziele“** (Sprint 32 W2), in der Größe
  „Zeile“: Mit den **Kennzahlen** in ihrer Form **Eine Zeile** beginnt das
  Dashboard — Gesamtwert inkl. Cash, die Cashquote und die
  TTWROR des Zeitraums, mit dem Weg zu allen Kennzahlen unter Bestände; sie
  folgen dem Zeitraum des Dashboards. Das Menü ⋯ des Widgets bietet beide
  Formen an, **Ganz** und **Eine Zeile**, und **Ansicht merken** speichert
  dort die gewählte. Bis Sprint 46 war die Zeile ein eigenes Widget, die
  **Kennzahlen-Zeile**; das Update hat jede gespeicherte an ihrem Platz in
  diese Form verwandelt. **Allokation** zeigt Baum oder
  Positionen, das Sunburst, die Drift-Tabelle mit ihren
  Hinweisen nur zur Anzeige („Verkauf ≈ 3,20 Stück“, Rechnung, nie ein
  Auftrag), die Drift-Chips und die Wahl des Baums. Seine Bedienelemente
  ändern nur dieses Widget, solange die Seite offen ist, gespeichert wird
  nichts; die Sollwerte werden auf der Seite Klassifikationen bearbeitet,
  verlinkt aus der Plan-Zeile. Das Start-Dashboard **Allokation & Ziele**
  hält die beiden.
- **Die Abschnitte von „Snapshots“** (Sprint 32 W3), in der Größe „Zeile“:
  **Vergleich gegen einen Snapshot** ist die echte TTWROR seit dem Stichtag
  gegen das
  Halten der eingefrorenen Bestände, die Transaktionskosten, wo Trades
  etwas kosteten, das Diagramm und seine Tabelle, für den neuesten Snapshot,
  bis die Liste einen anderen wählt. **Snapshot-Liste** zeigt
  jeden Snapshot mit Umfang und Stichtag; ein Name wählt den, den das
  Dashboard vergleicht, solange die Seite offen ist, gespeichert wird
  nichts. Angelegt und gelöscht wird ein Snapshot auf der Seite
  Snapshots: **Neuer Snapshot →** öffnet sie mit diesem Formular offen
  und seinem ersten Feld im Fokus (`/snapshots?form=new`). Das Start-Dashboard
  **Snapshots** hält die beiden.
- **Die Abschnitte von „Risiko“** (Sprint 32 W4), jeder mit dem Code
  gezeichnet, mit dem die Seite Risiko ihn zeichnet, in der
  Größe „Zeile“: **Eigene Regeln** (die Befunde, verletzte und unbestimmte
  zuerst; Regeln werden im Dialog dieser Seite angelegt und geändert,
  **Regeln
  bearbeiten →**), **Risiko-Kennzahlen** (auch M, Volatilität,
  Rückgang und risikobereinigte Rendite), **Crashes** (der ganze Abschnitt
  dieser Seite, Fenster, Liste und Wertpapiere im Widget gewählt;
  Crash-Benchmark und Fenster auf der Seite gesetzt), **Größte
  Einzelpositionen**,
  **Klumpenrisiko** (auch S, der HHI und seine Skala) und
  **Anlageklassen-Obergrenzen** mit den Korrelationen. Eine Schwelle oder
  ein Band ist Rechnung der Linse, nie ein Rat. Das Start-Dashboard
  **Risiko** hält die sechs, in der Reihenfolge der Seite.
- **Das Start-Dashboard „Bestände“** (Sprint 32 W1) hält sechs Abschnitte
  als Widgets der Größe „Zeile“: Kennzahlen, Datenhinweise, Wertentwicklung,
  Beitrag je Position, Positionen, Verrechnungskonten. Es wird einmal
  gespeichert, beim ersten Start des
  Releases, neben „Überblick“ (auch auf einer Instanz, die schon
  Dashboards hat), und gehört danach dir; gelöscht, wird es nicht wieder
  gespeichert. **Im Menü folgen die Start-Dashboards auf „Überblick“**:
  Überblick, Bestände, Allokation & Ziele, Snapshots, Risiko, Steuern,
  Prognosen (Sprint 42), Cashflow (Sprint 45), dann die Dashboards, die du
  angelegt hast (Sprint 32 W5). Die Seiten **Snapshots**, **Risiko**,
  **Steuern** und **Prognosen** bleiben für ihre Formulare und ihre
  Adressen; jede führt in ihrer ersten Zeile zum Dashboard ihres Namens
  zurück. Die Seiten Vermögen und Cashflow gibt es seit Sprint 45 nicht
  mehr, und ihre Adressen öffnen die Dashboards ([die von
  Vermögen](/de/handbook/wealth.html#bestände-und-allokation), [die von
  Cashflow](/de/handbook/wealth.html#cashflow)).

  {% include screenshot.html name="lookup-wealth" alt="Das Start-Dashboard Bestände neben dem Menü: unter Dashboards die acht, mit denen eine Instanz beginnt; die Kennzahlen mit der Wertbrücke und die Datenhinweise" %}
- **Die Abschnitte von „Bestände“** (Sprint 32 W1), in der Größe „Zeile“
  (volle Breite, so hoch wie ihr Inhalt). **Kennzahlen** zeigt den
  Gesamtwert über einem
  Balken dessen, woraus er besteht, ein Teil je Anlageklasse und das Cash,
  darunter die Wertpapiere, das Cash und die Cashquote; teilen sich die
  Buckets der Ansicht ein Konto, sagt eine Zeile, dass jedes Konto nur
  einmal zählt; daneben Ergebnis,
  TTWROR und IRR des Zeitraums; und die Wertbrücke Anfang + Nettoflüsse +
  Ergebnis = heute mit dem Multiplikator. Die Zahlen der Brücke sind die
  der Wertentwicklung selbst, und wo ihre gerundeten Cents nicht aufgehen,
  steht die Differenz daneben, nie in eine Zahl verschoben. In S und M ist
  es der Balken mit seinen Anteilen ohne den Gesamtwert
  ([unten](#woraus-das-vermögen-besteht)).
  **Wertentwicklung** als Zeile ist der ganze Abschnitt: Wert oder Rendite
  wechselst du neben dem Chart, die Ebene im ⋯-Menü, nur für diese Seite, bis du
  dort **Ansicht merken** drückst; **Benchmark und Darstellung** unter dem Chart
  setzt dieselben Benchmarks für jedes Dashboard.
  **Datenhinweise** steht nur, solange ein Hinweis besteht; ein fehlender
  Wechselkurs führt zu Konten & Depots, wo **Wechselkurse** ihn holt.
  **Beitrag je Position** ist die Tabelle aller Positionen (auch L und XL,
  die größten Beiträge mit ihrem
  Balken). **Positionen** behält seine Spaltenauswahl, die einmal gewählten
  Spalten für jedes Dashboard. **Verrechnungskonten**
  listet jeden Saldo (auch S, das Cash). Jedes folgt dem Zeitraum des
  Dashboards, wo es einen hat; einen Bereich von Tagen trägt ein eigener
  Zeitraum.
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
  denselben Inhalt über die ganze Breite des Dashboards (Sprint 41).
  **Verkaufsrückblick** nahm sie als Erstes; jeder Abschnitt hat sie.
- **Ein Inhalt je Größe** (Sprint 34; Ergänzung von ADR-0062 vom
  03.12.2026). Eine Größe zeigt in jeder Breite dasselbe: Die Breite
  entscheidet nicht mehr, was ein Widget zeigt. Jedes Widget füllt
  dieselben Teile in derselben Reihenfolge — seine Titelzeile, seine Zahl,
  die Zeile der Zahl, seine Begleiter (den Verlauf im Kleinen oder Zahlen
  nebeneinander), seinen Inhalt (einen Verlauf oder eine Liste) und seinen
  Fuß —, und im Raster setzen die Widgets, die in einer Reihe beginnen,
  ihren Titel, ihre Zahl und deren Zeile auf dieselben Linien, so wie die
  Widgets, die in einer Reihe enden, ihren Fuß. **S** ist die Kurzform:
  eine Zahl, ihre Zeile, der Verlauf im Kleinen oder ein Begleiter, nie
  eine Liste. **M** fügt seine Begleiter oder eine kurze Liste
  hinzu: **Gesamtwert** das Ergebnis des Zeitraums, den IRR und die
  Cashquote; **Datenqualität**, **Fällig**, **Abseits des Ziels** und
  **Tops und Flops**, jedes seit Sprint 34 mit einem M, die drei
  schwersten Befunde, die nächsten drei Termine, die drei größten
  Abweichungen und die drei höchsten und drei niedrigsten Kursrenditen;
  **Snapshots** die Rendite des eingefrorenen Bestands, die Handelskosten
  seitdem und was es ausließ; **Kennzahlen**, dessen S ein Balken mit
  Legende an der Stelle einer Zahl ist, das Ergebnis des Zeitraums,
  TTWROR und IRR. **L** und **XL** zeichnen den Verlauf, die Tabelle oder
  die längere Liste. Was nicht in eine Kachel passt, fällt ganz weg —
  zuerst der Umfang im Fuß, dann ein Begleiter, die letzten Zeilen einer
  Liste, die letzte Spalte einer Tabelle —, ein Hinweis bricht zwischen
  seinen Wörtern um, und nur ein Name darf auf „…“ enden. Was jedes Widget
  in jeder Größe zeigt, mit seinen Bildern, steht im
  [Widget-Katalog](/de/guides/widgets.html).
- **Wertentwicklung, Allokation und Drift und Snapshots in ihren kleineren
  Größen.** **Wertentwicklung** zeigt in S die TTWROR des Zeitraums und den
  Verlauf
  der Rendite im Kleinen, in L die TTWROR, daneben den IRR, die Zuflüsse
  netto und den Endwert und darunter den Verlauf der Rendite in Prozent, in
  XL (so in der Vorlage) das gestapelte Chart nach Kategorien, dessen volle
  Größe den Abschnitt auf der Ebene
  Kategorien im Wert öffnet. **Allokation und Drift** listet jede
  Kategorie der obersten Ebene des Steuerungsbaums und Cash, die weiteste
  Drift zuerst, mit Ist- und Sollgewicht, der Drift, ab ±5 Pp fett, und in
  der Spalte „≈ zum Soll“ dem Betrag, der die Lücke schlösse („Nur Anzeige,
  kein Auftrag.“): die Drift in Geld mit umgekehrtem Vorzeichen (ADR-0023),
  nie ein Auftrag; unter jeder ein Balken für das Ist, mit einem Strich beim
  Soll und der Drift als hellerem Teil dazwischen; eine
  Kategorie öffnet sich an Ort und Stelle bis zu ihren Wertpapieren
  ([unten](#eine-kategorie-an-ort-und-stelle-geöffnet)); der
  Plan, gegen den sie misst, steht im Fuß; „Ziele bearbeiten →“ öffnet
  den Plan-Editor auf der Seite der Klassifizierung, für den Baum und die
  Ansicht, die das Widget misst, wo auch der erste Plan entsteht. **Snapshots** zeigt das Datum des letzten Snapshots, wie viele
  es gibt und die echte TTWROR seit diesem Datum, mit ihrer Tageslinie;
  „Vergleichen →“ öffnet seinen Vergleich.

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
Anleihe 2031 3,25%.“ Jede Gruppe nennt höchstens
sechs Namen, dann „+N"; ein Konto mit Saldo null lässt nichts aus und wird
nicht genannt; der Abschnitt **Datenhinweise** von Bestände führt dorthin,
wo die Wechselkurse geholt werden. Die Karte selbst öffnet das Dashboard
**Bestände** in der Ansicht und im Zeitraum der Karte (Issue #1122). Lässt
die Summe nichts aus, gibt es keinen Hinweis. Zwei Wertpapiere
gleichen Namens im Hinweis werden je mit dem genannt, was sie
unterscheidet, „Twin Fonds · ISIN DE0000000201“ (Issue #1320). Seit
Sprint 38 sagt jede Größe den Hinweis kurz in der Zeile des Fußes, „Nicht
alles enthalten“; der ganze Hinweis, wie oben zitiert, ist ihr Tooltip
und das, was ein Bildschirmleser liest (ADR-0062, Ergänzung vom
2026-12-08, Punkt 2); seit Sprint 41 trägt der Fuß keinen Link, und die
Summe selbst öffnet das Dashboard Bestände in der Ansicht und im Zeitraum
des Widgets. Das breite Widget trägt die
**Kennzahlenleiste** aus Issue #798 (TTWROR mit IRR, Cashquote, letzte
Buchung, Kursaktualität) nicht mehr: Seit Sprint 32 zeigt jede Größe mehr
von der Summe, nicht vier andere Antworten in ihrem Rahmen (Board
ux-design-2026-11-25-sprint32/01 ④), auch auf dem Telefon nicht, wo jede
Größe zeigt, was sie im Raster zeigt —
das Widget **Verkaufsrückblick**, die bisherige Karte **Abgeschlossene
Trades** (UX-DR2 in der Fassung vom 2026-10-01, Issue #984): die fünf zuletzt abgeschlossenen
Rundläufe, neueste zuerst, je mit Verkaufsdatum und Haltedauer und in Spalten
dem Gewinn in der Basiswährung und in Prozent, in seiner Vorzeichenfarbe, und
der Rendite **pro Jahr** („p. a.“) ab 365 Tagen Haltedauer und wo ein
Zinssatz die Zahlungen löst, sonst einem Strich mit seinem Grund —, jede Zeile verlinkt auf
den Trades-Tab ihres Wertpapiers; seit Sprint 41 führt ihr Fuß zu keinem
anderen Bildschirm; jeder abgeschlossene Trade steht im Abschnitt Trades des
Dashboards Cashflow. Ihre Basiszeile sagt, dass sie **alle Depots
unabhängig von der Ansicht** abdeckt: der Rest der Übersicht folgt der
gewählten Ansicht, die Trades nicht. Sie zeigt Ergebnisse, keine Aktivität,
und fehlt, solange kein Trade abgeschlossen ist; ein Verkauf ohne
gespeicherten Wechselkurs an seinem Schlussdatum wird auf der Karte genannt, und
die Notiz endet damit, wo historische Wechselkurse nachgeladen werden, „unter
Konten & Depots → „Wechselkurse““, gleich nach den Sätzen, denen es hilft; zwei Wertpapiere gleichen Namens
werden je mit ihrer ISIN genannt (Issue #1320) — eine Liste
**Ziel-Abweichungen** (Issue #718 — die Karte ist nach ihrem Inhalt benannt,
gemäß UX-DR21) — jede Kategorie mit Ziel und die Cash-Zeile, wo die
Ansicht ein Cash-Ziel hat, deren Allokations-Drift
mindestens **±5 Prozentpunkte** beträgt (ADR-0023-Vorzeichen: positiv =
übergewichtet), schlimmste zuerst, jede Zeile mit einem dekorativen
Drift-Balken um die Null neben ihrem Text und verlinkt auf das Dashboard
„Allokation & Ziele“, unter einer Basiszeile, die Ansicht,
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
gehören dem Audit-Journal, und der **Verkaufsrückblick** zeigt, was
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
**Niedrigste**, je bis zu sieben (unter vierzehn teilt sich die Liste, kein
Name steht in beiden Hälften, und zwei in jedem Merkmal gleiche Wertpapiere
stehen in derselben Hälfte; in L zeigt der Schalter eine Rangliste, ihre
**Höchste** neben ihren **Niedrigsten**, so viele Zeilen, wie ganz in die
Kachel passen, und eine Zeile darunter zählt den Rest, „6 weitere mit
Kursrendite“): **Kursrendite**, jedes heute im
Umfang gehaltene Wertpapier mit seiner Rendite in EUR aus den gespeicherten
Schlusskursen — bei **Tag** seit dem vorigen Schlusskurs jedes Wertpapiers,
höchstens 7 Tage vor seinem letzten,
die beiden Daten unter dem Namen („Do 12.11.2026 → Fr 13.11.2026“; in L
ohne Wochentage, „12.11. → 13.11.2026“), sonst
„letzter Kurs …“, wo dieser Schlusskurs vor heute liegt — und **Beitrag**,
jede Position mit dem, was sie über das Fenster in EUR beigetragen oder
gekostet hat, gezählt wie in **Beitrag je Position**, eine im
Fenster verkaufte Position eingeschlossen und als **verkauft** markiert.
Unter jeder Liste steht, was keine Zahl hat: „2 ohne Kursrendite: 1 ohne
Kurs zu Beginn, 1 ohne Wechselkurs“, „1 Position an keinem Tag des
Zeitraums bewertet“ und „1 Position ohne Beitrag im Zeitraum“ (bei **Tag**
„an ihrem Tag“): Ein Beitrag von genau 0,00, etwa der eines Fonds
ohne gespeicherten Kurs, der an jedem Tag zu seinem Handelspreis bewertet
ist, steht in keiner Hälfte, sonst füllen solche Fonds die **Niedrigsten**;
nichts wird mit einer Null gerankt, die es nicht hat. Eine Position, die an
manchen Tagen des Fensters keinen Preis hatte, zählt an diesen Tagen null,
wie in jener Tabelle, und bleibt gerankt, mit der Marke „3 Tage mit 0
bewertet“ —
ein Gewinn aus solchen Tagen kann unter **Höchste** stehen, markiert.
Das ⓘ nennt Ansicht, Fenster und Daten und die Methode. Der Schalter
**Kursrendite · Beitrag** steht im Kopf des Widgets, und jede Zeile beider
Ranglisten trägt einen Balken, um null zentriert, so skaliert, dass die
größte gelistete Zahl 45 % füllt; in S zeigt das Widget die zwei höchsten
und die zwei niedrigsten Kursrenditen mit ihren Balken. Jeder Name öffnet
sein Wertpapier; seit Sprint 41 führt sein Fuß zu keinem anderen
Bildschirm, und seine volle Größe zeigt das L über das ganze Dashboard.
Auf dem Telefon zeigt es, was seine Größe im
Raster zeigt, seine zwei Hälften untereinander. Im Privatsphäre-Modus ist jeder Beitrag verborgen,
Vorzeichenfarbe, Reihenfolge und Balken bleiben; die Prozente bleiben. Die
Karte lädt im Hintergrund, mit ihrem Platzhalter, solange sie lädt; eine
Ansicht ohne Bestände behält die Leiste und sagt „Keine Bestände in dieser
Ansicht.“. Ihr Agent liest dieselben Ranglisten über
[API und MCP](/de/integration/api-and-mcp.html#tops-und-flops-je-kalenderfenster-adr-0061)
(`GET /api/v1/views/:view_id/movers`, `GET /api/v1/movers`,
`portfolixir.views.movers`); die Zahlen der Karte sind deren Zahlen für
dasselbe Fenster. Eine Rangliste ordnet Zahlen; sie sagt nicht, was zu
kaufen oder zu verkaufen ist.

{% include screenshot.html name="dashboard" alt="Der Überblick in voller Länge: Gesamtwert, Datenqualität, Abseits des Ziels, Wertentwicklung nach Kategorien, Allokation und Drift, Tops und Flops, Dips im Vergleich, Bitcoin-Zyklus, Verkaufsrückblick, Fällig und Snapshots" width="1440" height="2160" %}

*Die Übersicht auf dem synthetischen Demo-Datensatz. Jeder Screenshot in
diesem Handbuch stammt aus diesem Datensatz (`priv/demo`), nie von einer
echten Instanz.*

### Woraus das Vermögen besteht

**Kennzahlen** (Sprint 43; Ergänzung von ADR-0062 vom 31.12.2026) sagt,
woraus dein Vermögen besteht: ein Balken, ein Teil je Anlageklasse und einer
für alles Cash, und darunter eine Legende mit dem Anteil jedes Teils. Die
größte Klasse steht zuerst, das Cash zuletzt, jeder Teil in der Farbe, die
er in **Allokation** hat.

- **S** nennt vier Klassen, oder die drei größten und eine Zeile für die
  übrigen zusammen. **M** nennt sieben, oder die sechs größten und eine
  Zeile für die übrigen, und darunter Ergebnis, TTWROR und IRR des
  Zeitraums. Keine der beiden wiederholt den Gesamtwert, den **Gesamtwert**
  zeigt. Die „Zeile“ nennt jede Klasse und hat den Gesamtwert über dem
  Balken, denn ihre Wertbrücke geht in ihm auf.
- **Ein Anteil** ist der Wert des Teils geteilt durch den Gesamtwert inkl.
  Cash, zur heutigen Bewertung; die Anteile ergeben zusammen 100 %, bis auf die letzte
  gerundete Stelle. Ein Wertpapier hat die Klasse, die es im Baum
  **Anlageklasse** hat; die ohne eine sind der Teil **Ohne Anlageklasse**.
  Ein Haus, oder was sonst weder Wertpapier noch Verrechnungskonto hier ist,
  ist kein Teil.
- **Eine Position ohne Wert** oder ein Verrechnungskonto ohne Wechselkurs
  steckt in keinem Anteil. Der Fuß zählt sie in seiner Warnung,
  „4 Positionen, 1 Verrechnungskonto ohne Wert“; so sagt ein Balken, der
  etwas auslässt, dass er es tut. Das S sagt „Nicht alles enthalten“, wie
  **Gesamtwert**, mit den Zahlen im Tooltip.
- **Ein Teil unter null**, ein überzogenes Verrechnungskonto zum Beispiel,
  hat seine Zeile mit seinem Vorzeichen und kein Stück vom Balken. Wo der
  Gesamtwert selbst nicht über null liegt, sagt das Widget „Keine Anteile:
  Der Gesamtwert liegt nicht über null.“
- Der **Privatsphäre-Modus** lässt die Anteile stehen; sie sind keine
  Beträge.

Dein Agent liest dieselben Teile als `by_asset_class` in
`GET /api/v1/valuation` und `GET /api/v1/views/:view_id/valuation`.

### Eine Kategorie an Ort und Stelle geöffnet

**Allokation und Drift** beantwortet, woraus eine Drift besteht, ohne dass
du das Dashboard verlässt (Sprint 43; Ergänzung von ADR-0062 vom
31.12.2026, Punkt 4).

- **Öffnen.** Der Name einer Kategorie mit „›“ hat etwas unter sich. Drücke
  ihn, und die Tabelle zeigt ihre Unterkategorien, dann die Wertpapiere, die
  direkt in ihr stehen; eine Unterkategorie öffnet sich ebenso. Die Zeile
  über der Tabelle nennt die offene Kategorie mit Ist- und Sollgewicht.
- **Zurück.** „‹ Alle“, oder „‹“ mit der Kategorie darüber, führt eine Ebene
  hinauf. Die Seite steht, wo sie stand, und der Fokus auf der Kategorie,
  die du verlassen hast.
- **Die Zeile eines Wertpapiers** nennt in „≈ zum Soll“ den Betrag, der die
  Lücke schlösse, und darunter, wie viele Stücke das sind und worauf sie
  beruhen: den Kurs eines Stücks in der Basiswährung und das Datum dieses
  Kurses. Ein Plus
  liegt unter dem Ziel, ein Minus darüber. Stücke × Kurs ergibt den Betrag,
  bis auf die Rundung. Mit **anteilig** davor hat das Wertpapier kein
  eigenes Ziel, und der Betrag ist sein Anteil, nach Wert, an der Drift der
  Kategorie. Ohne Kurs sagt die Zeile „kein Kurs“, mit einem Kurs, den kein
  Wechselkurs bewertet, „kein Wechselkurs“, und keine Stücke werden
  genannt; eine Zeile, der der Plan keine Drift gibt, nennt beides nicht.
  Eine Ebene, in der der Plan kein Soll setzt, etwa unter einem Plan nur für
  die oberste Ebene, sagt das in einer eigenen Zeile.
- **Ein Wertpapier ohne Wert** hat keine Zeile, denn von ihm lässt sich kein
  Gewicht sagen. Die Warnung im Fuß zählt die in der offenen Kategorie und
  darunter, „1 Position ohne Wert“.
- **Was abseits des Ziels liegt und nicht in der Tabelle steht, wird
  genannt.** Zwei Kategorien unter einem Namen können sich aufheben. Deshalb
  nennt eine Zeile unter der Tabelle die Kategorie, die ab ±5 pp am weitesten
  abseits liegt und in keiner Zeile der offenen Ebene steht, und wie viele es
  noch gibt: „Hier nicht zu sehen, ab ±5 pp: Plattformen -9,0 pp · 2 weitere“.
  Der Tooltip nennt alle.
- **Ziele, die nicht aufgehen, werden genannt.** Ergeben die Ziele der
  Unterkategorien einer offenen Kategorie zusammen etwas anderes als ihr
  eigenes, nennt eine Zeile beides: „Im Plan ergeben die Ziele der
  Unterkategorien 43,0%, nicht 33,0%“. Ihre Beträge können dann anders herum zeigen als der
  der Kategorie; aufgelöst wird das im Editor des Plans.
- **Es bleibt eine Anzeige** (ADR-0023). Jede Ebene mit einer Drift sagt
  „nur Anzeige, kein Auftrag“. Nichts daran erzeugt, speichert oder sendet
  einen, und Gebühren oder Steuern sind nicht enthalten.
- **Was eine Kachel nicht fasst, wird gezählt.** Eine Kachel zeichnet nur
  ganze Zeilen, bis zu sechs Kategorien oder vier Wertpapiere mit ihrer
  Zeile: „4 von 12 Zeilen“, und **Alle Zeilen anzeigen** öffnet die [volle
  Größe](#die-volle-größe) mit jeder Zeile. Auf der obersten Ebene behält
  Cash immer seine Zeile. Der Fuß zählt die Zeilen ab
  ±5 pp auf jeder Ebene des Baums, welche auch offen ist.
- **Nichts wird gemerkt.** Welche Ebene offen ist, wird nie gespeichert:
  Eine neu geöffnete Seite beginnt auf der obersten, und zwei der Widgets
  auf einem Dashboard öffnen sich jedes für sich.
- Der **Privatsphäre-Modus** verbirgt Stücke, Beträge und Kurse; Gewichte und
  Drift bleiben.

Dein Agent liest `rebalance_quantity`, `unit_price`, `price_date` und
`hint_basis` jeder Position in
`GET /api/v1/portfolios/:portfolio_id/allocation`. **Das Vorzeichen ist dort
umgekehrt**: `rebalance_quantity` trägt das der Drift, „+5 Stück“ hier ist
dort also `-5`, und über 0 heißt: Stücke zu verkaufen.

### Die volle Größe

**Vergrößern**, der Knopf aus vier Ecken im Kopf eines Widgets direkt vor
seinem ⋯, zeigt dieses Widget allein im Dashboard in seiner vollen Größe
(Sprint 41; Ergänzung von ADR-0062 vom 2026-12-15, Punkt 6): über die
ganze Breite des Rasters, im Zeitraum und in der Ansicht des Dashboards,
ein festgepinnter Zeitraum bleibt festgepinnt. Wo der Kopf keinen Platz
für den Knopf hat — ein kleines Widget (S) im breiten Raster und ein Kopf
mit Schalter auf einem Touchscreen —, ist **Vergrößern** stattdessen der
erste Eintrag des Menüs ⋯. Eine „Zeile“ hat keinen: Sie ist schon ihre
volle Größe.

- **Was sie zeigt**, ist die volle Form des Widgets, die der Katalog für
  jedes Widget nennt (`full_form` in `GET /api/v1/widgets`): seine
  „Zeile“, wo es eine hat, sonst seine größte Größe. **Wertentwicklung**,
  **Verkaufsrückblick**, **Beitrag je Position**, **Kennzahlen des
  Portfolios**, **Klumpenrisiko**, **Kennzahlen**, **Verrechnungskonten**,
  **Dips und Crashes** und **Bitcoin-Zyklus** öffnen ihren Abschnitt; **Gesamtwert**,
  **Datenqualität**, **Abseits des Ziels**, **Tops und Flops** und
  **Allokation und Drift** ihr L; **Abstand zum Hoch**
  und **Dips im Vergleich** ihr XL; **Fällig** und **Snapshots** ihr M.
  **Wertentwicklung nach Kategorien** aus der Vorlage (Wertentwicklung in
  XL) öffnet ihren Abschnitt auf der Ebene Kategorien im Wert, wie ihre
  Kachel ihn zeichnet; eine Ebene oder Reihe, die du dort wählst, bleibt,
  solange sie offen ist, und wird nie gespeichert. Eine Kategorie, die du in
  **Allokation und Drift** geöffnet hast, bleibt dort und nach der Rückkehr
  offen, und jede ihrer Zeilen ist gezeichnet.
- **Ein Chart läuft über die Breite, seine Tabelle darunter.**
  **Wertentwicklung** auf den Ebenen Kategorien und Wertpapiere, in ihrer
  vollen Größe und als „Zeile“ auf jedem Dashboard, zeichnet ihr Chart
  über die Breite — auf einem breiten Bildschirm ein Drittel so hoch wie
  breit, auf einem Telefon etwas mehr als halb so hoch, mindestens 160 px
  und höchstens 480 px — und ihre Tabelle darunter, in jeder Breite; auf einer Kachel
  unter 440 px wird die Tabelle zu Zeilen. Die XL-Kachel im Raster behält
  ihre Tabelle neben ihrem Chart.
- **Zurück.** **Verkleinern**, der Knopf an derselben Stelle, Esc oder das
  Zurück des Browsers führen zum Dashboard zurück, und der Fokus geht
  zurück auf **Vergrößern** des Widgets. Die Adresse trägt die volle
  Größe (`?full=performance`, `?full=performance-2` für ein zweites), so
  öffnet ein Link oder ein Lesezeichen sie. Nennt sie eine **Zeile**, die
  schon ihre volle Größe ist, öffnet sie das Dashboard an diesem Abschnitt
  (#1620); nennt sie ein Widget, das das Dashboard nicht hält, öffnet sie das
  Dashboard, wie es ist.
- **Nichts wird gespeichert.** Öffnen und Verlassen der vollen Größe
  schreiben nichts und fügen dem Audit-Journal keinen Eintrag hinzu. Im
  Bearbeitungsmodus wird sie nicht angeboten, und **Bearbeiten** in der
  vollen Größe öffnet den Bearbeitungsmodus über allen Widgets. Auch die
  schreibgeschützte Vorlage öffnet eine volle Größe.
- **Ein Fuß führt nur zu einem Formular.** Seit Sprint 41 führt der Fuß
  keines Widgets zur Ansicht eines anderen Bildschirms auf das, was das
  Widget zeigt: Die Links zur ganzen Ansicht, zu den Fenstern der Seite
  Risiko, zu den Trades und zu den Wertpapieren sind
  weg. Ein Link bleibt, wo er zu dem führt, was ein Widget nicht kann,
  benannt nach dem, was dort getan wird: „Ziele bearbeiten →“ (Allokation
  und Drift), „Regeln bearbeiten →“ (Eigene Regeln), „Neuer Snapshot →“
  (Snapshot-Liste, und Snapshots, solange keiner existiert),
  „Vergleichen →“ (Snapshots), „Wertpapiere prüfen →“ (Datenqualität),
  „Abrechnungen bearbeiten →“ (Erfasste Abrechnungen), „Buchungen
  bearbeiten →“ (Handelsaktivität) und „Wechselkurse
  nachladen →“ (die vier Abschnitte von Cashflow, in denen ein fehlender
  Kurs etwas auslässt). Seit Sprint 42
  öffnet ein Link zu einem Formular dieses Formular auf seiner Seite,
  bereit zum Ausfüllen ([unten](#die-dashboards-steuern-und-prognosen-und-ein-link-zu-einem-formular)).
  Der Name einer Zeile öffnet weiter sein Wertpapier,
  die Zeile von Bitcoin-Zyklus nennt ihr Wertpapier als Link zu seinem
  Chart, und jedes Dashboard steht im Menü.

### Das Dashboard Cashflow

Sprint 45 liefert ein Start-Dashboard mehr (zweite Ergänzung von ADR-0062
vom 01.01.2027): was hereinkam, was ein- und ausgezahlt wurde, was es
gekostet hat und was die Verkäufe ergeben haben, ein Abschnitt unter dem
anderen. Der erste Start der Version speichert es einmal, nach „Prognosen“
im Menü, im Journal unter dem Systemakteur; gelöscht, wird es nicht wieder
gespeichert.

- **Fünf Abschnitte**, jeder eine „Zeile“ und jeder ein Widget, das jedes
  Dashboard halten kann: **Erträge**, **Ein- & Auszahlungen**, **Kosten**,
  **Trades** und **Nach dem Verkauf**. Der
  [Widget-Katalog](/de/guides/widgets.html#erträge) zeigt sie und sagt, was
  jeder zählt.
- **Eine Zeile je Jahr, und ein Jahr klappt auf.** Erträge, Einzahlungen,
  Kosten und das realisierte Ergebnis stehen als eine Zeile je Jahr, das
  neueste zuerst; ein Druck auf ein Jahr klappt seine zwölf Monate darunter
  auf, und der Chart neben der Tabelle zeigt die Monate dieses Jahres statt
  der Jahre. Ein Jahr ist auf einmal offen. Ein Monat ohne Buchung zeigt
  einen Strich, nicht 0,00. Im Privatsphäre-Modus sind die Beträge
  verborgen, und die Achse des Charts zeigt keinen Wert.
- **Jedes Jahr, jedes Portfolio.** Keiner der fünf folgt dem Zeitraum oder
  der Ansicht des Dashboards, und der Fuß sagt es: „Alle Jahre · alle
  Portfolios · EUR“.
- **Nach dem Verkauf wählt seinen Vergleich selbst**, in seinem Kopf: ohne,
  ein fester Zins, ein Wertpapier oder der Anschlusskauf. Die Wahl gilt nur
  für dieses Widget, solange das Dashboard offen ist, wird nie gespeichert
  und steht nicht in der Adresse.
- **Ein fehlender Wechselkurs** lässt eine Buchung aus jeder Zahl ihres
  Abschnitts aus, und der Fuß nennt, was fehlt. **Wechselkurse nachladen →**
  daneben führt zum Abschnitt „Wechselkurse“ von Konten & Depots; es steht
  nur, wo ein Kurs etwas hinzubringt.
- **Ein Agent** liest dieselben Zahlen unter `GET /api/v1/income`,
  `GET /api/v1/external_flows`, `GET /api/v1/costs`,
  `GET /api/v1/realized_gains` und `GET /api/v1/sales/hindsight` und die
  Vorlage unter dem Schlüssel `cashflow`; siehe [API und
  MCP](/de/integration/api-and-mcp.html#dashboards-und-widgets-adr-0062).

### Die Dashboards Steuern und Prognosen, und ein Link zu einem Formular

Sprint 42 liefert zwei Start-Dashboards mehr (Ergänzungen von ADR-0062
vom 13.12.2026, Punkt 2, und vom 17.12.2026): die Seiten Steuern und
Prognosen als Dashboards. Der erste Start der Version speichert jedes
einmal, nach „Risiko“ im Menü (Überblick, Bestände, Allokation & Ziele,
Snapshots, Risiko, Steuern, Prognosen, dann deine), im Journal unter dem
Systemakteur; gelöscht, wird es nicht wieder gespeichert. Solange keine
Buchung erfasst ist, zeigt ein Dashboard nur die ersten Schritte, und die
nennen die Seiten. Ein Dashboard hält
keine Zahl: mit ihnen ändert sich nichts Gespeichertes, keine Buchung und
keine Lesung.

- **Steuern** hält **Steuerfreier Verkaufsspielraum** und **Erfasste
  Abrechnungen**, **Prognosen** hält **Kalibrierung** und **Alle
  Prognosen**, jedes eine „Zeile“ in der Reihenfolge der Seite, gezeichnet
  mit dem eigenen Code der Seite aus derselben Lesung, sodass seine Zahlen
  die der Seite sind. Jedes kann auf jedem Dashboard stehen; der
  [Widget-Katalog](/de/guides/widgets.html#steuerfreier-verkaufsspielraum)
  zeigt sie.
- **Die eigenen Schalter und Filter eines Widgets.** Die beiden
  Steuer-Widgets tragen in ihrem Kopf je eine steuerpflichtige Person und
  ein Steuerjahr und öffnen, wo die Seite Steuern öffnet; die
  Prognose-Widgets tragen ihre Filter — **Urheber** und **Modell** in
  Kalibrierung, die Stand-Chips, **Urheber** und **Modell** in Alle
  Prognosen. Eine Wahl ändert nur dieses Widget, gilt, solange das
  Dashboard offen ist, und wird nie gespeichert und steht nicht in der
  Adresse des Dashboards. Keines der vier folgt dem Zeitraum oder der
  Ansicht des Dashboards: ein Steuerjahr ist das Jahr einer Abrechnung,
  und eine Prognose gehört zu keiner Ansicht; der Fuß sagt es. Die Regeln
  stehen unter [Steuern](/de/handbook/tax.html#das-dashboard-steuern-und-die-adresse-eines-formulars)
  und [Prognosen](/de/handbook/predictions.html#das-dashboard-prognosen-und-die-adresse-der-seite).
- **Keine Seite geht.** Die Seite Steuern bleibt für ihre Formulare und
  die hinterlegten Freistellungsaufträge, die Seite Snapshots für ihr
  Formular und die Seite Prognosen für ihre Adresse: der Link
  `/predictions?author=agent&model=…` öffnet den Bericht weiter gefiltert,
  was die Adresse eines Dashboards nicht tragen kann. `/tax` und
  `/predictions` antworten wie bisher.
- **Ein Link zu einem Formular öffnet es.** Ein Dashboard ist ein
  Lesebildschirm und hält kein Formular, darum öffnet der Link des
  Widgets die Seite des Formulars mit diesem Formular offen:

  | Link | Widget | Öffnet |
  |---|---|---|
  | „Neuer Snapshot →“ | Snapshot-Liste; Snapshots, solange es keinen Snapshot gibt | `/snapshots?form=new`: „Neuer Snapshot“ aufgeklappt, das Namensfeld im Fokus |
  | „Ziele bearbeiten →“ | Allokation und Drift | `/classifications/<baum>?view=<ansicht>&form=plan` (`view=total` für Alles): den Editor „Soll-Plan“ für Baum und Ansicht des Widgets, seine Überschrift im Fokus; ohne Plan bietet er „Plan anlegen“; auf einem eingebauten Baum, der keinen Editor hat, den Hinweis, dass ein Plan darauf über die API oder vom Agenten geschrieben wird, im Fokus |
  | „Abrechnung erfassen →“, „Neue Abrechnung erfassen →“ | Erfasste Abrechnungen; der Hinweis des veralteten Verkaufsspielraums | `/tax?form=statement&holder=…&year=…`: „Abrechnung erfassen“ aufgeklappt für Person und Jahr des Widgets, sein erstes Feld im Fokus |
  | „Freistellungsauftrag hinterlegen →“ | Erfasste Abrechnungen | `/tax?form=order&holder=…&year=…`: „Freistellungsauftrag hinterlegen“ aufgeklappt, sein erstes Feld im Fokus |
  | „Abrechnungen bearbeiten →“ | Erfasste Abrechnungen | `/tax?holder=…&year=…`, wo eine Abrechnung im Menü ihrer Zeile korrigiert oder gelöscht wird |

  Beim Ankommen bringt die Seite das Feld, oder die Überschrift des
  Editors, unter der oberen Leiste an den oberen Rand des Fensters und
  setzt den Fokus darauf, sodass die Tastatur im Formular beginnt. Das
  Öffnen schreibt nichts; jeder andere Wert von `form` öffnet die Seite,
  wie sie ist.
- **Zurück.** Das Zurück des Browsers führt zum Dashboard, das neu liest,
  sodass das gerade Gespeicherte erscheint; der eigene Schalter oder
  Filter eines Widgets beginnt wieder, wo er beginnt, ein Abschnitt
  Wertentwicklung mit der gemerkten Ansicht. Nach dem Speichern
  bleibt die Seite, wo das Formular ist, wie bisher: eine gespeicherte
  Abrechnung zeigt ihre Liste (das erste Zurück öffnet dann das leere
  Formular wieder, das nächste führt zum Dashboard), und ein angelegter
  Snapshot öffnet seinen Vergleich. Das Menü führt auch zurück.
- **Dein Agent** liest dasselbe: der Katalog (`GET /api/v1/widgets`, und
  in `portfolixir.dashboards.list`) listet die vier Arten `tax_budget`,
  `tax_statements` (Gruppe `tax`), `prediction_calibration` und
  `prediction_list` (Gruppe `analyses`) und die Vorlagen `taxes` und
  `predictions`; siehe [API und MCP](/de/integration/api-and-mcp.html#dashboards-und-widgets-adr-0062).
