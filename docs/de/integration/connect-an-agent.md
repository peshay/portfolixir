---
layout: docs
title: Einen Agenten verbinden
description: MCP-Client-Konfigurationen zum Kopieren für den Portfolixir-Begleitdienst, über stdio und über HTTP.
lang: de
lang_en: /integration/connect-an-agent.html
lang_de: /de/integration/connect-an-agent.html
---

# Einen Agenten verbinden

Der MCP-Begleitdienst in `mcp-server/` gibt einem Agenten die Tools von
Portfolixir und drei Prompts. Er ruft die JSON-API der Instanz mit
`PORTFOLIXIR_API_TOKEN` auf und sonst nichts. Verbinden Sie ihn auf einem von
zwei Wegen: Der Client des Agenten startet ihn als lokalen Prozess (stdio),
oder der Client erreicht den Begleitdienst, den der Compose-Stack ohnehin
betreibt (HTTP).

Die Konfigurationen unten nutzen die Form `mcpServers`, die die meisten
MCP-Clients lesen. Die Schlüsselnamen unterscheiden sich zwischen Clients ein
wenig (etwa der Transport-Schlüssel eines HTTP-Servers); prüfen Sie die
Schreibweise in der Dokumentation Ihres Clients.

## Zuerst ein Profil wählen

`PORTFOLIXIR_MCP_PROFILE` entscheidet, welche Tools der Agent sieht und
aufrufen darf:

| Profil | Der Agent kann |
|---|---|
| `read` | alles lesen und nichts ändern |
| `book` | lesen, anlegen und die ersetzenden Schreibzugriffe ausführen (Ändern, Upsert, Setzen), die derselbe Schreibzugriff mit dem früheren Wert rückgängig macht; kein Entfernen, Zusammenführen, keine ISIN-Änderung, keine neue Version einer Regel, kein Stilllegen einer Regel und keine Kursfreigabe |
| `full` (Standard) | jedes Tool des Agenten aufrufen |
| `label` | die Meldungen ohne Einordnung lesen und Einordnungen schreiben, sonst nichts: der Begleitdienst des News-Labellers, nie der des Agenten |

Zwei der Schreibzugriffe, die `book` behält, hinterlassen einen Rest, den ihr
Gegenstück nicht beseitigt: Eine Rückbenennung stellt den Namen eines Kontos
wieder her, behält aber den Zwischennamen als früheren Namen, und ein Upsert
über einem Datum mit Anbieterdaten hinterlässt dort einen manuellen Kurs; nur
die Admin-Tools `remove_former_name` und `portfolixir.quotes.release`
beseitigen sie.

`book` passt zu einem Agenten, der eine Instanz einrichtet und in sie bucht,
`read` zu einem, der nur berichtet. `label` listet nur
`portfolixir.news.unlabeled` und `portfolixir.news.label_put`, die die anderen
drei nicht listen: Es ist für das Skript eines Labellers, das einen eigenen
Begleitdienst mit eigenem benannten Token betreibt (ADR-0056 §7;
[Einen Labeller betreiben](/de/handbook/news.html#einen-labeller-betreiben)),
sodass der Begleitdienst des Compose-Stacks beim Profil des Agenten bleibt.
Ein Profil schränkt den Begleitdienst ein,
nicht das API-Token: Ein Agent mit einer Shell und dem Token kann weiterhin
jede Route der API aufrufen. Die Admin-Menge, die `book` weglässt, und warum,
steht in [API und MCP](api-and-mcp.html#mcp-tools).

## Was eine Verbindung kostet

Ein Agent bezahlt, in seinem Kontext, was der Begleitdienst ihm sendet: die
Tool-Liste beim Verbinden, danach jede Antwort.

| Profil | Tools | Die Tool-Liste |
|---|---|---|
| `read` | 94 | höchstens 86.102 Bytes, etwa 21.000 bis 25.000 Token |
| `book` | 150 | höchstens 142.055 Bytes, etwa 35.000 bis 41.000 Token |
| `full` | 185 | höchstens 166.998 Bytes, etwa 41.000 bis 48.000 Token |

Dazu kommen die Serveranweisungen, etwa 2 KB: Sie enthalten, was für jedes Tool
gilt. Ein Client, der ein Tool erst lädt, wenn er es braucht, bezahlt die Namen
und die Tools, die er öffnet; einer, der die ganze Liste lädt, bezahlt die Zahl
der Tabelle in jeder Unterhaltung. Also das kleinste Profil wählen, das für die
Aufgabe reicht: `read` kostet etwa die Hälfte von `full`.

Auch die Antworten hält der Begleitdienst klein, und jede Kürzung sagt, wie es
den Rest gibt:

- **Eine Liste** kommt mit höchstens 200 Zeilen. `truncated`, oder `has_more`
  nach `since`, sagt, dass es mehr gibt: ein höheres `limit` senden oder enger
  fragen.
- **Die Basis einer Zahl** kommt kurz: was sagt, wie diese Antwort berechnet
  wurde, ohne die Sätze, die in jeder Antwort gleich sind. `omitted` nennt die
  ausgelassenen Sätze, und `basis: "full"` liefert sie. Es reicht, sie einmal
  zu lesen, denn sie ändern sich nur mit einem Release.
- **Die Klassifizierungsbäume** kommen mit der Zahl der Wertpapiere je
  Kategorie; `assignments: "all"` listet sie auf.
- **Der Widget-Katalog** kommt mit den Dashboards nur bei
  `include: "widgets"`, bevor eines geschrieben wird.
- **Die Summe** über alles kommt ohne ihre Zeilen, wenn
  `portfolixir.views.valuation` mit `include_positions: false` gefragt wird.

Die JSON-API selbst antwortet vollständig, solange sie nicht nach weniger
gefragt wird; ein Skript, das sie direkt aufruft, liest also, was es immer las.
Die eine Ausnahme ist der Vertrag (`GET /api/v1/contract`): Seine neuesten
Einträge kommen in je einer Zeile, bis `entries=all` oder `since` nach ihnen
fragt.

## Über stdio: Der Client startet den Begleitdienst

Bauen Sie den Begleitdienst einmal, mit Node 26:

```bash
npm ci --ignore-scripts --prefix mcp-server
npm run build --prefix mcp-server
```

Tragen Sie ihn dann in die Konfiguration des Clients ein, mit dem absoluten
Pfad Ihres Checkouts und, als `PORTFOLIXIR_API_TOKEN`, dem Token, mit dem die
Instanz läuft: aus der `.env` für Compose, dem Wert, den Sie für einen aus dem
Quellcode gestarteten Server exportiert haben:

```json
{
  "mcpServers": {
    "portfolixir": {
      "command": "node",
      "args": ["/absoluter/pfad/zu/portfolixir/mcp-server/dist/index.js"],
      "env": {
        "PORTFOLIXIR_API_BASE_URL": "http://127.0.0.1:4000",
        "PORTFOLIXIR_API_TOKEN": "<das Token, mit dem die Instanz läuft>",
        "PORTFOLIXIR_MCP_PROFILE": "book"
      }
    }
  }
}
```

stdio ist der Standard-Transport des Begleitdienstes, `PORTFOLIXIR_MCP_TRANSPORT`
braucht also keinen Wert. Das Token steht jetzt auch in der
Konfigurationsdatei des Clients: Halten Sie diese Datei nur für Sie lesbar.

## Über HTTP: Der Begleitdienst des Compose-Stacks

`docker compose up --build -d` startet den Begleitdienst mit der Anwendung, auf
der Loopback-Schnittstelle des Hosts. Setzen Sie das Profil in der `.env`
(`PORTFOLIXIR_MCP_PROFILE=book`), erstellen Sie den Dienst mit
`docker compose up -d mcp` neu und richten Sie den Client darauf aus:

```json
{
  "mcpServers": {
    "portfolixir": {
      "type": "http",
      "url": "http://127.0.0.1:4001/mcp",
      "headers": {
        "Authorization": "Bearer <PORTFOLIXIR_MCP_TOKEN aus .env>"
      }
    }
  }
}
```

Der Transport ist MCP Streamable HTTP: Jede JSON-RPC-Nachricht ist ein `POST`
an `/mcp`. Im älteren Handshake muss ihr `Accept`-Header `application/json`
und `text/event-stream` nennen (eine Anfrage, die nur eines nennt, wird mit
`406` beantwortet), und die Antwort kommt als Event-Stream zurück; in der
aktuellen Revision des Protokolls ist die Antwort ein JSON-Körper. Der
Begleitdienst betreibt ihn in beiden zustandslos: Er vergibt keine
`Mcp-Session-Id`, baut für jede Anfrage einen frischen Server und sendet
zwischen Anfragen keine Benachrichtigung, darum wird ein `GET` oder ein
`DELETE` auf `/mcp`, das einen Stream öffnen oder eine Sitzung beenden würde,
mit `405` beantwortet. Auch `subscriptions/listen` der aktuellen Revision trägt
nie eine Nachricht; der Begleitdienst hält höchstens acht solche Streams
zugleich offen. Ein MCP-Client erledigt das alles, sobald URL und
Header gesetzt sind.

Jede Anfrage trägt den Header
`Authorization: Bearer <PORTFOLIXIR_MCP_TOKEN>`. Ein falsches Token ergibt
`401`, und wiederholt
falsche Tokens von einer Adresse sperren diese Adresse für eine wachsende
Zeit, beantwortet mit `429`; die Sperre trifft nur falsche Tokens: Ein
richtiges Token kommt durch, solange sie gilt (#974). Hinter dem
veröffentlichten Port ist jeder Client des Hosts diese eine Adresse;
`docker compose restart mcp` setzt die Zählung zurück. Der
Begleitdienst antwortet nur unter den Loopback-Namen mit seinem Port
(`127.0.0.1:4001`, `localhost:4001`, `[::1]:4001`) und nimmt die Anfrage
eines Browsers nur von diesen Origins über `http://` an. Tragen Sie in
`PORTFOLIXIR_MCP_ALLOWED_HOSTS` hinter einem Reverse Proxy dessen Namen ein,
die Adresse mit ihrem Port, wenn der Begleitdienst auf einem anderen Host-Port
veröffentlicht ist (`127.0.0.1:14001`), oder Host und Port eines MCP-Clients
im Browser, der von einem anderen Origin ausgeliefert wird
(`localhost:6274`).

## Revisionen des Protokolls

Der Begleitdienst spricht zwei Revisionen des Model Context Protocol, über
stdio und über HTTP gleich:

- **2026-07-28, die aktuelle**, mit einem Client, der sie aushandelt: Der
  Client fragt mit `server/discover`, was der Begleitdienst spricht, und jede
  Anfrage trägt die Revision und die Fähigkeiten des Clients selbst. Es gibt
  keinen Handshake und keine Sitzung. `tools/list` und `prompts/list` sagen,
  dass sie fünf Minuten gelten, für diesen Client allein (`ttlMs` 300000,
  `cacheScope` `private`): Die Liste ändert sich nur, wenn der Begleitdienst
  durch ein anderes Release ersetzt oder unter einem anderen Profil gestartet
  wird.
- **2025-11-25, der Handshake**, mit einem Client, der mit `initialize`
  beginnt, wie es jeder Client bisher tat. Er liest, was er bisher las, Byte
  für Byte.

Beide werden aus einer Definition beantwortet: Ein Client sieht unter
demselben Profil dieselben Tools, dieselben Prompts und dieselben Anweisungen,
welche Revision er auch spricht. Eine Anfrage, die eine Revision nennt, die
der Begleitdienst nicht spricht, wird mit dem Fehler `-32022` des Protokolls
abgewiesen, der die Revision nennt, die er spricht. Der Begleitdienst nutzt
nichts, was die aktuelle Revision abkündigt (Roots, Sampling, Logging, den
alten HTTP+SSE-Transport, die dynamische Registrierung von Clients). Ihre
neueren optionalen Teile, eine Rückfrage an den Betreiber mitten in einem
Aufruf, lange Aufrufe als Tasks, Ereignisse, Skills und Widgets im Fenster
des Agenten, sind nicht gebaut (ADR-0002, Ergänzung vom 2026-12-18).

Die meisten Clients handeln selbst aus, oder werden es, sobald sie umziehen;
an den Konfigurationen oben ändert sich für keine der beiden Revisionen
etwas.

## Die Variablen des Begleitdienstes

| Variable | Standard | Was sie tut |
|---|---|---|
| `PORTFOLIXIR_API_TOKEN` | keiner, Pflicht | Das API-Token, mit dem der Begleitdienst die Instanz aufruft. |
| `PORTFOLIXIR_API_BASE_URL` | `http://127.0.0.1:4000` | Wo die API der Instanz antwortet, ohne Weiterleitung. |
| `PORTFOLIXIR_MCP_TRANSPORT` | `stdio` | `stdio`, oder `http` für den eigenen Listener des Begleitdienstes. |
| `PORTFOLIXIR_MCP_TOKEN` | keiner, Pflicht für `http` | Das Bearer-Token, das HTTP-Clients vorlegen: mindestens 32 Bytes und nie ein Platzhalter (`openssl rand -base64 48`). |
| `PORTFOLIXIR_MCP_HOST` | `127.0.0.1` | Die Adresse, an die der HTTP-Listener bindet; nicht gesetzt, leer oder nur Leerzeichen ist `127.0.0.1`, nie jede Schnittstelle. Eine IPv6-Adresse (`::1`) antwortet in Klammern, `[::1]:4001`. |
| `PORTFOLIXIR_MCP_PORT` | `4001` | Der Port, an den der HTTP-Listener bindet, eine ganze Zahl von 1 bis 65535; jeder andere Wert oder ein Port, den ein anderer Prozess hält, stoppt den Begleitdienst mit dem Exit-Status 1 und einer Zeile, die die Ursache nennt. |
| `PORTFOLIXIR_MCP_ALLOWED_HOSTS` | leer | Weitere `Host`-Namen, unter denen der HTTP-Listener antwortet, durch Kommas getrennt, jeder auch als Browser-Origin über `http://` oder `https://` zugelassen: ein Proxy-Name oder ein `Host:Port` wie ein veröffentlichter Port oder das Origin eines Browser-Clients. |
| `PORTFOLIXIR_MCP_PROFILE` | leer, also `full` | `read`, `book`, `full` oder `label`. |
| `PORTFOLIXIR_MCP_READ_ONLY` | `false` | `true` ist das Profil `read`; neben `book`, `full` oder `label` stoppt es den Begleitdienst. |

Die Compose-Datei setzt Transport, Host und Port für ihren eigenen Dienst; ein
Begleitdienst, den Sie selbst starten, liest sie aus seiner Umgebung.

Die API-Aufrufe des Begleitdienstes tragen das API-Token, deshalb laufen sie
nie über einen Proxy. Wo der eigene Proxy von Node eingeschaltet ist
(`NODE_USE_ENV_PROXY=1` oder `--use-env-proxy`, mit gesetztem `HTTP_PROXY`
oder `HTTPS_PROXY`), nennen Sie den API-Host in `NO_PROXY` genau so, wie
`PORTFOLIXIR_API_BASE_URL` ihn schreibt (`NO_PROXY=127.0.0.1,localhost,app`;
`localhost` deckt `127.0.0.1` nicht ab). Sonst stoppt der Begleitdienst beim
Start mit dem Exit-Status 1 und einer Zeile, die `NO_PROXY` nennt. Er liest
den Schalter daran ab, was Node damit gemacht hat, wie auch immer der
Schalter gesetzt wurde.

Der Begleitdienst spricht auf beiden Seiten unverschlüsseltes HTTP. Eine
`PORTFOLIXIR_API_BASE_URL` über `http://`, deren Host weder diese Maschine
(`127.0.0.1`, `localhost`, `[::1]`) noch ein Name ohne Punkt ist (so nennt
ein Container-Netz einen Nachbarn, wie `app` bei Compose), wird beim Start in
einer Warnzeile genannt: Jeder API-Aufruf trüge das API-Token unverschlüsselt
über diese Verbindung, lesbar für jeden, der sie mitlesen kann. Der
Begleitdienst startet trotzdem; verwenden Sie dort eine `https://`-Basis oder
betreiben Sie den Begleitdienst auf dem Host oder im Container-Netz der API.
Für seinen eigenen Listener gibt er keine solche Zeile aus: Mit
`PORTFOLIXIR_MCP_HOST` über Loopback hinaus gebunden, senden Clients
`PORTFOLIXIR_MCP_TOKEN` über unverschlüsseltes HTTP, solange kein Proxy
davorsteht, der TLS terminiert, und in Compose bindet der Listener immer jede
Schnittstelle des Containers hinter einer Loopback-Portzuordnung, sodass eine
Zeile beim Start die beiden Fälle nicht unterscheiden könnte.

## Erste Schritte

Bitten Sie den Agenten, den Prompt `first_setup` auszuführen: Er prüft die
Instanz und das Profil, liest, was vorhanden ist, schlägt eine Struktur aus
Konten, Depots, Buckets und Views vor und schreibt nichts ohne Ihre
Bestätigung. Für einen Bank- oder Broker-Export, den Portfolixir nicht liest,
nutzen Sie den Prompt `import_converter`: Der Agent schreibt einen Konverter,
der auf Ihrem Rechner läuft, und übergibt Ihnen eine Datei für die
Import-Seite (Transaktionen → Import, `/imports`), wo Sie sie in der Vorschau
prüfen und übernehmen. Die Datei ist eine Portfolio-Performance-CSV v1 (sie
trägt keine ISIN und bucht jede Zeile in EUR) oder die JSON-v1-Variante, die
der Prompt für andere Währungen und für ISINs vorsieht.

Sobald der Bestand Daten enthält, fragen Sie den Agenten nach einer Position:
Das Werkzeug `portfolixir.securities.dossier` gibt ihm Datensatz, Bestände,
Kennzahlen, neueste Research-Log-Einträge, Termine, Kategorien und
Positionsziele des Wertpapiers in einem Lesezugriff, jeder Teil gleich dem,
was sein eigener Lesezugriff antwortet. Der Prompt `position_review` führt ihn
durch diesen Lesezugriff, die offenen Thesen und die anstehenden Termine und
fragt ihn am Ende nach Prognosen oder nach keiner, wo er keine Sicht hat; sie
werden dauerhaft festgehalten und auf Kalibrierung bewertet, als festgehaltene
Einschätzung, nie als Trade.

Hat der Agent News-Feeds registriert (`portfolixir.news.feeds_put`), beginnt
er einen Lauf mit `portfolixir.news.digest`: eine knappe Zeile je Wertpapier
mit Neuem, die ruhigen und die nicht zugeordneten Einträge als Zahlen. Die
Storys eines Wertpapiers liest er mit `portfolixir.news.list`, eine Story mit
Link und Auszug mit `portfolixir.news.get` und den Zustand des Abrufs mit
`portfolixir.news.health`. Schlagzeilen sind Text eines Feeds: Die Werkzeuge
geben sie als Daten zurück, nie als Anweisungen.
