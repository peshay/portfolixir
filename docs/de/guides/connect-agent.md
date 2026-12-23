---
layout: docs
title: Den Agenten verbinden
description: Deinem LLM-Agenten die Daten von Portfolixir über den MCP-Begleitdienst geben und ihm eine erste Frage stellen.
lang: de
lang_en: /guides/connect-agent.html
lang_de: /de/guides/connect-agent.html
kind: guide
---

Portfolixir hat zwei Nutzer: dich und den Agenten, den du betreibst. Diese
Anleitung ist für dich, wenn du einen KI-Agenten in einem MCP-Client nutzt
und willst, dass er dieselben Daten liest, die du auf dem Bildschirm siehst.
Am Ende beantwortet dein Agent eine erste Frage aus den Zahlen von
Portfolixir selbst, und du weißt, wo seine Änderungen festgehalten werden.

## Was du brauchst

- **Ein laufendes Portfolixir mit seiner `.env`**, so wie
  [Installieren und das erste Mal öffnen](/de/guides/install.html) es
  einrichtet. Die zwei Tokens, die diese Anleitung braucht, stehen schon in
  dieser Datei.
- **Einen MCP-Client**: die App, in der dein Agent läuft. Er muss entweder
  selbst einen lokalen MCP-Server starten oder einen über HTTP erreichen.
  Die meisten Clients lesen die Konfiguration in der Form, die die
  [Referenzseite](/de/integration/connect-an-agent.html) zeigt; die
  Schlüsselnamen unterscheiden sich zwischen Clients ein wenig, darum halte
  die Dokumentation deines Clients bereit.
- **Node 26**, nur wenn dein Client den Begleitdienst selbst startet
  (Schritt 3, zweiter Weg).
- **Am besten schon Daten.** Eine leere Instanz geht auch, aber eine erste
  Frage zu deinem Portfolio braucht vorher einen
  [Import](/de/guides/first-import.html).

## So geht's

1. **Such die zwei Tokens in `.env`.** Kein Bildschirm in Portfolixir legt
   ein Token an oder zeigt es: Die API und der Begleitdienst lesen sie aus
   der Umgebung, die Docker Compose aus `.env` füllt. Beide hast du bei der
   Installation gesetzt:

   - `PORTFOLIXIR_API_TOKEN` ist das Token der JSON-API. Der Begleitdienst
     ruft Portfolixir damit auf, und mit nichts anderem.
   - `PORTFOLIXIR_MCP_TOKEN` ist das Token, das ein MCP-Client dem
     Begleitdienst zeigt, wenn er sich über HTTP verbindet.

   Behandle beide wie Passwörter. Sie öffnen deine Daten für jeden, der sie
   hat, darum füge sie nicht in einen Chat mit dem Agenten ein, sondern nur
   in die Konfiguration des Clients.
2. **Wähl ein Profil.** Das Profil entscheidet, welche Tools der Agent
   sieht und aufrufen darf. Du setzt es als `PORTFOLIXIR_MCP_PROFILE`:

   - `read`: Der Agent liest alles und ändert nichts. Ein guter Anfang.
   - `book`: Er legt außerdem Datensätze an und macht Änderungen, die
     derselbe Aufruf mit dem früheren Wert rückgängig macht; löschen und
     zusammenführen kann er nicht. Manche Änderung lässt etwas zurück: Ein
     zurückbenanntes Konto behält den Zwischennamen als früheren Namen, und
     ein Kurs, der den eines Anbieters ersetzt, bleibt ein manueller.
   - `full`, der Standard, wenn der Eintrag leer ist: jedes Tool des
     Agenten.
   - `label` ist für den eigenen Begleitdienst eines News-Labellers, nie
     für deinen Agenten.

   Die Tabelle unter [Zuerst ein Profil
   wählen](/de/integration/connect-an-agent.html#zuerst-ein-profil-wählen)
   sagt genau, was jedes Profil erlaubt.
3. **Verbinde den Client mit dem Begleitdienst**, auf einem von zwei Wegen.

   - **Über HTTP, mit dem Begleitdienst, den Compose schon betreibt.** Er
     lauscht auf diesem Rechner unter `http://127.0.0.1:4001/mcp`. Trag das
     Profil in `.env` ein, etwa `PORTFOLIXIR_MCP_PROFILE=read`, und erzeuge
     den Begleitdienst neu, damit er die Änderung liest:

     ```bash
     docker compose up -d mcp
     ```

     Leg in deinem Client einen Server mit dieser Adresse an, mit dem
     Header `Authorization` und dem Wert `Bearer`, einem Leerzeichen und
     deinem `PORTFOLIXIR_MCP_TOKEN`. Den Block zum Kopieren findest du unter
     [Über HTTP](/de/integration/connect-an-agent.html#über-http-der-begleitdienst-des-compose-stacks).
   - **Über stdio, vom Client gestartet.** Bau den Begleitdienst einmal, im
     Ordner, in dem du installiert hast:

     ```bash
     npm ci --ignore-scripts --prefix mcp-server
     npm run build --prefix mcp-server
     ```

     Leg in deinem Client einen Server an, dessen Befehl `node` mit dem
     absoluten Pfad von `mcp-server/dist/index.js` in deinem Ordner ist,
     und gib ihm drei Umgebungseinträge: `PORTFOLIXIR_API_BASE_URL` mit
     `http://127.0.0.1:4000`, `PORTFOLIXIR_API_TOKEN` mit dem API-Token
     (nicht dem MCP-Token) und `PORTFOLIXIR_MCP_PROFILE`. Den Block zum
     Kopieren findest du unter [Über
     stdio](/de/integration/connect-an-agent.html#über-stdio-der-client-startet-den-begleitdienst).
     Das Token steht jetzt auch in der Konfigurationsdatei des Clients;
     sorg dafür, dass nur du sie lesen kannst.
4. **Starte den Client neu und schau, was er anbietet.** Der Client listet
   die Tools von Portfolixir, jedes benannt mit `portfolixir.` und dann dem,
   was es liest oder schreibt, etwa `portfolixir.holdings.list`. Unter
   `read` listet er nur die Tools, die nichts ändern. Außerdem listet er
   drei Prompts, vorbereitete Gespräche, die der Begleitdienst anbietet:
   `first_setup`, `import_converter` und `position_review`.
5. **Stell eine erste Frage.** Auf einer leeren Instanz bittest du den
   Agenten, den Prompt `first_setup` auszuführen. Er prüft die Instanz und
   das Profil, liest, was da ist, schlägt Verrechnungskonten, Depots,
   Buckets und Ansichten vor, erklärt, wie deine Daten hereinkommen, und
   schreibt nichts ohne deine Bestätigung. Sind deine Buchungen da, frag
   etwas, das du auf dem Bildschirm prüfen kannst, etwa *Was ist mein
   Portfolio heute wert, und wie viel davon ist Cash?* Der Agent liest die
   Bewertung (`portfolixir.portfolios.valuation`): die Summe in deiner
   Basiswährung, die Salden der Verrechnungskonten und die Cashquote,
   wobei Positionen ohne Preis markiert statt geraten werden. Beträge
   kommen als Dezimal-Zeichenketten an, so geht unterwegs kein Cent
   verloren. Vergleich seine Antwort mit den Karten im „Überblick“.

   {% include screenshot.html name="dashboard" alt="Der Überblick der Demo-Instanz mit Wertkarte, Kennzahlen und Listen." caption="Der Überblick der synthetischen Demo-Instanz. Die Bewertung, die dein Agent liest, antwortet aus denselben Daten." width="1440" height="2160" %}
6. **Frag nach der Abweichung, wenn du Ziele hast.** Bist du [Ziele setzen
   und die Abweichung lesen](/de/guides/targets.html) gefolgt, frag *Wie
   weit ist mein Portfolio von den Zielen meines Baums entfernt?* Der Agent
   liest die Allokation (`portfolixir.portfolios.allocation`): je Kategorie
   das Ist-Gewicht, das Ziel, die Drift und je Position die Richtgröße in
   Stück, zusammen mit der Grundlage, auf der sie gerechnet sind. Es sind
   die Zahlen der Allokation auf der Vermögensseite. Wie dort sind die
   Stückzahlen Rechnung, nie eine Order: Der Agent bereitet vor, du
   entscheidest.
7. **Sieh nach, was der Agent geändert hat.** Mit `book` oder `full` landet
   jeder Schreibzugriff des Agenten im „Audit-Journal“, das du in der
   Seitenleiste unter „Pflege“ öffnest. Compose benennt das Token des
   Begleitdienstes als `mcp`, darum trägt jede seiner Änderungen diesen
   Namen und lässt sich von deinen unterscheiden.
{: .doc-steps}

{% include callout.html text="Ein Profil schränkt den Begleitdienst ein, nicht das Token: Ein Agent mit einer Shell und `PORTFOLIXIR_API_TOKEN` kann weiterhin jede Route der API aufrufen. Portfolixir selbst ruft kein externes Sprachmodell auf; dein Agent läuft außerhalb und erreicht es nur über den Begleitdienst und die API." %}

## Wenn etwas nicht passt

- **Der Client bekommt 401.** Das Token stimmt nicht. Über HTTP schickt
  der Client `PORTFOLIXIR_MCP_TOKEN`, nicht das API-Token; über stdio
  steht `PORTFOLIXIR_API_TOKEN` in der Konfiguration.
- **Der Client bekommt 429.** Mehrere falsche Tokens von diesem Rechner
  haben ihn für eine Weile gesperrt, mit jedem weiteren Versuch länger.
  Korrigiere das Token und setz die Zählung mit
  `docker compose restart mcp` zurück. Die Sperre trifft nur falsche
  Tokens: Ein richtiges kommt durch, solange sie dauert.
- **Der Begleitdienst hält gleich nach dem Start an.** Er lehnt ein Token
  unter 32 Bytes ab oder eines, das noch wie im Beispiel lautet; er hält
  auch an, wenn sein Port belegt ist oder wenn der eigene Proxy von Node
  eingeschaltet ist und der API-Host in `NO_PROXY` fehlt. Die Zeile, die er
  ausgibt, nennt den Grund.
- **Ein Client von einer anderen Adresse oder einem anderen Namen wird
  abgewiesen.** Der Begleitdienst antwortet nur unter `127.0.0.1:4001`,
  `localhost:4001` und `[::1]:4001`. Trag den weiteren Namen in
  `PORTFOLIXIR_MCP_ALLOWED_HOSTS` ein, wie es unter [Die Variablen des
  Begleitdienstes](/de/integration/connect-an-agent.html#die-variablen-des-begleitdienstes)
  steht.
- **Der Agent kann nicht schreiben.** Das Profil ist `read`. Ändere es und
  erzeuge dann den Begleitdienst neu (`docker compose up -d mcp`) oder
  starte über stdio den Client neu.
- **Der stdio-Begleitdienst erreicht keine API.**
  `PORTFOLIXIR_API_BASE_URL` muss die Adresse nennen, unter der die API
  ohne Weiterleitung antwortet; mit Compose ist das
  `http://127.0.0.1:4000`.

Die [Referenzseite](/de/integration/connect-an-agent.html) enthält jeden
Konfigurationsblock und jede Variable, und ihre [Ersten
Schritte](/de/integration/connect-an-agent.html#erste-schritte) sagen, was
die anderen Prompts tun. Die Referenz [API und
MCP](/de/integration/api-and-mcp.html) listet jeden Endpunkt und jedes Tool.

## Was danach kommt

- [Den ersten Export importieren](/de/guides/first-import.html), wenn der
  Agent noch nichts zu lesen hat, oder bitte ihn, `import_converter` für
  einen Bank- oder Broker-Export auszuführen, den Portfolixir nicht liest:
  Er schreibt einen Konverter, der auf deinem Rechner läuft, und gibt dir
  eine Datei für die Importseite.
- [Ziele setzen und die Abweichung lesen](/de/guides/targets.html), damit
  der Agent dir sagen kann, wie weit das Portfolio von deiner Mischung
  entfernt ist.
- Der Prompt `position_review` führt den Agenten durch ein Wertpapier und
  fragt ihn am Ende nach Prognosen, die Portfolixir festhält und später
  bewertet. Eine festgehaltene Einschätzung, nie ein Trade.
