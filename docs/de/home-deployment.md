---
layout: docs
title: Home-Deployment
description: Lokales Docker-Compose-Setup, um Portfolixir zu Hause zu betreiben.
lang: de
lang_en: /home-deployment.html
lang_de: /de/home-deployment.html
---

# Home-Deployment

Portfolixir ist eine lokale, selbst gehostete Anwendung. Für einen kleinen
Betrieb zu Hause baust du das Produktions-Release mit Docker Compose und
stellst deinen eigenen Reverse-Proxy davor. Die Compose-Datei veröffentlicht
die Anwendung und den MCP-Begleitdienst nur auf der Loopback-Schnittstelle
des Hosts und die Datenbank nie. In ihren Containern lauschen beide auf jeder
Schnittstelle; in Compose hält deshalb die Port-Zuordnung, nicht die
Anwendung, sie auf dem Loopback des Hosts („Erreichbarkeit“ unten).

## Voraussetzungen

- Docker Engine 28.3.3 oder neuer, mit Docker Compose. Ab 28.0 verhindert die
  Engine, dass andere Rechner im Netz einen auf `127.0.0.1` veröffentlichten
  Port direkt erreichen, und 28.3.3 schließt den Fall, in dem ein Neuladen der
  Firewall diesen Weg wieder öffnete (CVE-2025-54388). Mit einer älteren
  Engine halten die Loopback-Port-Zuordnungen die Instanz nicht auf diesem
  Rechner;
- ein Checkout dieses Repositories;
- eine `.env`-Datei mit den Geheimnissen (siehe unten);
- keine echten Portfolio-, Bank-, Broker-, Wallet- oder Abrechnungsdaten in
  Fixtures.

Der erste Build zieht die festgelegten Basis-Images und lädt Debian-Pakete,
Hex-Pakete von hex.pm und npm-Pakete aus der npm-Registry. Hinter einem Proxy
gib ihn mit Dockers vordefinierten Proxy-Build-Argumenten in den Build
(`HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`; etwa
`docker compose build --build-arg HTTPS_PROXY=http://proxy.example:3128`) oder
über die Proxy-Konfiguration des Docker-Clients. Hinter einem Proxy, der TLS
aufbricht, gib seine CA als Build-Secret `build_ca` in den Build: Beide
Dockerfiles vertrauen ihr in den Schritten, die herunterladen, die Debian-Pakete
eingeschlossen, und in keinem anderen Schritt. Keine Schicht behält sie, also
tragen sie weder die Images, die sie ausliefern, noch Dockers Build-Cache; ein
Cache, den eine frühere Version mit dem Secret gebaut hat, kann sie noch in
einer Schicht der Build-Stage halten, und `docker builder prune` räumt das ab.
Ohne das Secret bleiben die Builds unverändert. Docker rechnet ein Secret nicht
in seinen Build-Cache ein: Baue nach einem Wechsel oder Wegfall der CA einmal
mit `--no-cache`.

```bash
docker build --secret id=build_ca,src=/pfad/zu/proxy-ca.crt -f Dockerfile.release .
docker build --secret id=build_ca,src=/pfad/zu/proxy-ca.crt mcp-server
```

Mit Compose nenne das Secret in einer `docker-compose.override.yml` neben der
`docker-compose.yml`, die Compose von selbst liest, und baue wie gewohnt:

```yaml
services:
  app:
    build:
      secrets: [build_ca]
  mcp:
    build:
      secrets: [build_ca]
secrets:
  build_ca:
    file: /pfad/zu/proxy-ca.crt
```

### Debian-Pakete: ein Proxy auf Loopback, ein gesperrter Mirror

`Dockerfile.release` installiert in beiden Stages vor allem anderen
Debian-Pakete, über `docker/apt-install.sh`. Mit dem Secret `build_ca` holt apt
die Quellen, die `deb.debian.org` nennen, über HTTPS und prüft sie gegen diese
CA, die es dort liest, wo Docker sie einhängt; so trägt auch ein Proxy, der nur
HTTPS tunnelt, diese Downloads. Dann vertraut apt allein dieser CA, und
`build_ca` darf deshalb ein Bündel sein: für einen Proxy, der nur tunnelt, das
CA-Bündel des Systems; für einen, der manche Hosts neu signiert und den Rest
tunnelt, seine CA und das Bündel des Systems zusammen, geschrieben außerhalb
des Checkouts, damit es nie committet und nie vom `COPY . .` des
Entwicklungs-`Dockerfile` in ein Image kopiert wird:
`cat proxy-ca.crt /etc/ssl/certs/ca-certificates.crt > $HOME/build-ca.pem`.
Ohne das Secret lädt apt wie bisher von `http://deb.debian.org`. Drei Fälle
brauchen mehr:

- **Ein Proxy auf dem Loopback des Hosts.** Ein Build läuft in einem eigenen
  Netz, ein Proxy, der auf `127.0.0.1` lauscht, ist für ihn nicht erreichbar.
  Baue mit dem Netz des Hosts, `--network host` (unter Compose
  `network: host` im `build:` des Dienstes), und gib den Proxy als
  Build-Argument mit. Das Netz des Hosts gilt dann für den ganzen Build, für
  jeden seiner Schritte und im Compose-Beispiel unten für beide Dienste; Code,
  der beim Build läuft, etwa das Kompilieren der Abhängigkeiten, erreicht so
  jeden Dienst auf dem Loopback des Hosts, bei einem Neubau auch eine laufende
  Instanz: Nimm lieber einen Proxy, den das eigene Netz des Builds erreicht,
  oder halte die Instanz vor dem Neubau an.
- **Ein Host, dessen ausgehender Verkehr `deb.debian.org` sperrt.** Nenne die
  Debian-Mirrors, die er erreicht, in zwei Build-Argumenten, jedes eine
  Basis-URL wie `http://mirror.example/`. Unter `DEBIAN_MIRROR` liefert der
  Mirror das Debian-Archiv unter `debian` (die Suites `bookworm` und
  `bookworm-updates`), unter `DEBIAN_SECURITY_MIRROR` das Sicherheitsarchiv
  unter `debian-security` (`bookworm-security`). Viele öffentliche Mirrors
  führen kein `debian-security`; das zweite Argument nennt deshalb einen, der
  es führt, und ist es leer, gilt `DEBIAN_MIRROR`. Gib die Basis an, nicht den
  Archivpfad: `http://ftp.example.org/`, nicht `http://ftp.example.org/debian/`,
  das der Build ablehnt. Jeder Mirror behält das Schema, das du schreibst, auch
  mit dem Secret, und apt prüft jedes Paket gegen Debians Archivschlüssel,
  gleich welcher Mirror es liefert. Ein `https://`-Mirror wird gegen
  `build_ca` geprüft, ohne das Secret gegen den CA-Speicher der Stage; die
  Runtime-Stage hat keinen, bevor sie `ca-certificates` installiert, und dort
  hält der Build vor apt mit einer Zeile an. Gib ein CA-Bündel als Secret mit,
  oder nenne den Mirror mit `http://`. Eine Mirror-URL steht in der
  Build-Historie des Images und darf deshalb keine Zugangsdaten tragen. Der
  Build lehnt eine mit Zugangsdaten im Authority-Teil (`user:password@`) ab,
  ein Token an anderer Stelle hält aber nichts auf: Setze nie ein Token
  irgendwo in die URL, auch nicht in ihren Pfad. Leer ändern beide Argumente
  nichts.
- **Ein Host, der gar keinen Debian-Mirror erreicht.** Baue das Image der
  Anwendung auf einem Rechner, der einen erreicht, und bring es mit
  `docker save` und `docker load` hinüber. Portfolixir veröffentlicht kein
  Image: Ein Release ist ein Tag dieses Repositories, nie ein installierbares
  Artefakt, und das Image, das du hinüberbringst, ist dein eigener Build.
  Ohne zweiten Rechner startet „Run from source“ im README Portfolixir
  stattdessen als Entwicklungsserver (`MIX_ENV=dev`), nicht als Release.

Ein Build über einen Proxy auf dem Loopback des Hosts, aus Mirrors:

```bash
docker build --network host --secret id=build_ca,src=$HOME/build-ca.pem \
  --build-arg HTTPS_PROXY=http://127.0.0.1:3128 \
  --build-arg DEBIAN_MIRROR=http://mirror.example/ \
  --build-arg DEBIAN_SECURITY_MIRROR=http://security.example/ \
  -f Dockerfile.release .
```

Dasselbe unter Compose, in der `docker-compose.override.yml`:

```yaml
services:
  app:
    build:
      network: host
      secrets: [build_ca]
      args:
        HTTPS_PROXY: http://127.0.0.1:3128
        DEBIAN_MIRROR: http://mirror.example/
        DEBIAN_SECURITY_MIRROR: http://security.example/
  mcp:
    build:
      network: host
      secrets: [build_ca]
      args:
        HTTPS_PROXY: http://127.0.0.1:3128
secrets:
  build_ca:
    file: $HOME/build-ca.pem
```

Der Umzug: Compose startet die Anwendung aus dem Image `<projekt>-app`, in den
Befehlen unten `portfolixir-app`; `docker compose config --images`, auf dem
Host ausgeführt, nennt den Namen, den es erwartet. Baue das Image unter diesem
Namen auf dem anderen Rechner, aus einem Checkout desselben Release und für die
Plattform des Hosts: `--platform linux/amd64` oder `linux/arm64`, je nachdem,
was `docker version` auf dem Host unter `OS/Arch` nennt, denn ein Image für eine
andere Plattform läuft dort nicht. Lade es auf dem Host, baue dort nur den
Begleitdienst, der keine Debian-Pakete installiert, und starte den Stack ohne
Build. Wiederhole den Umzug für jedes Release: Auf diesem Weg greift das
`docker compose build --pull` aus [Upgrade](#upgrade) nicht.

```bash
# Auf dem Rechner, der einen Mirror erreicht, für die Plattform des Hosts:
docker build --platform linux/amd64 -t portfolixir-app -f Dockerfile.release .
docker save -o portfolixir-app.tar portfolixir-app
# Auf dem Host, mit der hinüberkopierten portfolixir-app.tar:
docker load -i portfolixir-app.tar
docker compose build mcp
docker compose up -d --no-build
```

Das Entwicklungs-Image (`Dockerfile`) behält sein schlichtes `apt-get` von
`http://deb.debian.org`: `--network host` und der Umzug erreichen es;
`build_ca`, `DEBIAN_MIRROR` und `DEBIAN_SECURITY_MIRROR` nicht.

## Geheimnisse und Einstellungen

Lege die `.env` aus `.env.example` an, nur für dich lesbar, und lass es dabei:

```bash
install -m 600 .env.example .env
```

Der Stack startet nicht, solange ein Geheimnis fehlt, die Anwendung und der
MCP-Begleitdienst verweigern den Start mit einem Token, das kürzer als 32 Bytes
oder ein Platzhalter ist, und die Anwendung verweigert einen
`SECRET_KEY_BASE`, der kürzer als 64 Bytes, ein Platzhalter oder ein in diesem
Repository veröffentlichter Wert ist, sowie ein Datenbankpasswort, das leer,
kürzer als 32 Bytes oder ein Platzhalter ist. Jedes Token muss ein
zufälliges Token aus `openssl rand -base64 48` sein: Die 32-Byte-Grenze prüft
nur die Länge, und die Sperre nach falschen Tokens bremst kein Raten, also hält
erst der Zufall das Token unerratbar (eine Warnung beim Start nennt ein Token
mit wenigen verschiedenen Zeichen). Erzeuge auch `SECRET_KEY_BASE` mit
`openssl rand -base64 48` und `POSTGRES_PASSWORD` mit
`openssl rand -hex 32`:
die Compose-Datei setzt es in die Datenbank-URL ein, wo ein `/` oder `#` aus
Base64 die Verbindungszeichenkette zerlegen würde; die Anwendung verweigert
dann den Start und nennt `DATABASE_URL`, ohne sie auszugeben. Erzeuge
`PORTFOLIXIR_UI_PASSWORD`, die Anmeldung der Web-Oberfläche, mit
`openssl rand -base64 24`, oder wähle eine Passphrase und setze sie in der
`.env` in einfache Anführungszeichen (`PORTFOLIXIR_UI_PASSWORD='…'`), denn
Compose liest ein `$` in einem Wert ohne Anführungszeichen als Variable. Eine
solche Passphrase enthält kein einfaches Anführungszeichen, das den Wert
beendet, und endet nicht auf einen Backslash, der das schließende
Anführungszeichen maskiert; `openssl rand -base64 24` erzeugt keins von beiden
und braucht keine Anführungszeichen. Leer ist die Web-Oberfläche offen.

| Variable | Pflicht | Wirkung |
|---|---|---|
| `SECRET_KEY_BASE` | ja | Signiert das Sitzungs-Cookie; die Signatur-Salze werden daraus abgeleitet. |
| `POSTGRES_PASSWORD` | ja | Das Datenbankpasswort; die Anwendung baut ihre Verbindungszeichenkette daraus. |
| `PORTFOLIXIR_API_TOKEN` | ja | Das Bearer-Token der JSON-API und der Upstream-Aufrufe des MCP-Begleitdienstes. Die Compose-Datei gibt es der Anwendung unverändert und nennt es über `PORTFOLIXIR_API_PRINCIPAL` `mcp`, das Audit-Journal nennt also `mcp` für jeden Schreibzugriff des Begleitdienstes. |
| `PORTFOLIXIR_API_PRINCIPAL` | nein | Der Name, den das Audit-Journal für einen Schreibzugriff mit `PORTFOLIXIR_API_TOKEN` verbucht (1 bis 32 Zeichen aus `a-z`, `0-9`, `_` und `-`, beginnend mit einem Buchstaben oder einer Ziffer). Die Compose-Datei setzt ihn auf `mcp`; lass ihn dort unverändert. Ohne ihn tragen die Schreibzugriffe dieses Tokens keinen Namen. Ein Name, den auch `PORTFOLIXIR_API_TOKENS` verwendet, stoppt die Anwendung beim Start. |
| `PORTFOLIXIR_API_TOKENS` | nein | Weitere API-Tokens als `name=token`-Einträge, durch Kommas getrennt (`scripts=<token>`; ein Name hat 1 bis 32 Zeichen aus `a-z`, `0-9`, `_` und `-`, beginnend mit einem Buchstaben oder einer Ziffer; ein Token hier kann kein Komma enthalten, das `openssl rand -base64 48` nie ausgibt; Leerzeichen um einen Namen, ein Token und ein Komma werden ignoriert). Ein Schreibzugriff mit einem davon wird unter seinem Namen im Journal verbucht. Jedes Token folgt denselben Regeln, und ein Name oder ein Token darf nur einmal vorkommen, `PORTFOLIXIR_API_TOKEN` eingeschlossen, sonst startet die Anwendung nicht und nennt den Eintrag. Jedes Token hat dieselbe volle Befugnis; der Name ordnet zu, er beschränkt nicht. |
| `PORTFOLIXIR_MCP_TOKEN` | ja | Das Bearer-Token, das ein MCP-Client dem Begleitdienst vorlegt. |
| `PORTFOLIXIR_UI_PASSWORD` | nein | Gesetzt verlangt die Web-Oberfläche eine Anmeldung (ADR-0045); erzeuge es mit `openssl rand -base64 24`. Ungesetzt oder leer ist die Oberfläche offen — vertretbar nur hinter einer Authentifizierung des Reverse-Proxys. Eine Änderung beendet jede Anmeldung, die mit dem alten Passwort erfolgt ist. |
| `PORTFOLIXIR_SESSION_DAYS` | nein | Wie viele Tage eine Anmeldung gilt (Standard 30), als ganze Zahl: alles andere fällt auf 30 zurück, und das Startprotokoll nennt den Wert. Eine offene Seite wird zur Anmeldung geschickt, sobald die Anmeldung abläuft. Das Fenster wandert: jeder Seitenaufruf verlängert es, gefragt wird also erst nach einer vollen Periode ohne einen. Nur eine Anfrage verlängert es, nie die Live-Verbindung der Seite: eine Seite, die nur über ihre Bedienelemente genutzt und nie neu geladen wird, verlängert es nicht und wird zur Anmeldung geschickt, sobald die Anmeldung abläuft; lade die Seite neu, um die Anmeldung zu verlängern. `0` schaltet den serverseitigen Ablauf ab: der Browser vergisst die Anmeldung beim Schließen, eine Kopie des Sitzungs-Cookies läuft aber nie ab; wähle deshalb lieber eine Zahl von Tagen. Eine Abmeldung beendet die Anmeldung nur in diesem Browser, eine vorher genommene Kopie des Sitzungs-Cookies bleibt gültig; um jede Anmeldung zu beenden, ändere `PORTFOLIXIR_UI_PASSWORD` oder rotiere `SECRET_KEY_BASE`. |
| `PHX_HOST` | nein | Der Name, unter dem der Reverse-Proxy ausliefert (Standard `localhost`). Anfragen unter einem anderen `Host` werden mit 421 abgewiesen. |
| `PORTFOLIXIR_ALLOWED_HOSTS` | nein | Weitere Namen, kommagetrennt (eine LAN-Adresse, ein zweiter Proxy-Name). Die Compose-Datei ergänzt `app`, den Namen, unter dem der MCP-Begleitdienst die Anwendung erreicht. |
| `PHX_FORCE_SSL` | nein | `true` leitet unverschlüsseltes HTTP auf HTTPS um und setzt HSTS. Setze es, sobald der Reverse-Proxy TLS terminiert und `X-Forwarded-Proto` von Loopback oder von einer in `PORTFOLIXIR_TRUSTED_PROXIES` genannten Adresse sendet; standardmäßig aus, weil eine Loopback-Instanz kein TLS hat, auf das sie umleiten könnte, und die Anwendung TLS nie selbst terminiert. `localhost` und `127.0.0.1` werden nie umgeleitet: der Health-Check des Containers und ein MCP-Begleitdienst außerhalb von Compose unter seiner Standard-Basis-URL `http://127.0.0.1:4000`. |
| `PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS` | nein | Host-Namen, durch Kommas getrennt, die `PHX_FORCE_SSL` bei unverschlüsseltem HTTP belässt: keine Umleitung und kein HSTS für eine Anfrage unter ihnen. Die Compose-Datei setzt sie auf `app`, den Namen, unter dem der MCP-Begleitdienst die Anwendung im Compose-Netz ohne TLS aufruft; lass sie in Compose unverändert. Nenne hier nur interne Namen, nie den, den der Reverse-Proxy ausliefert. |
| `PORTFOLIXIR_TRUSTED_PROXIES` | nein | Adressen oder CIDR-Blöcke, kommagetrennt, deren `X-Forwarded-For` (die Quelle der Anmelde- und Token-Drossel) und `X-Forwarded-Proto` (das Schema) die Anwendung glaubt. Leer zählt die Drossel die verbindende Adresse, hinter einem Proxy also den Proxy, und nur ein Proxy auf Loopback kann eine Anfrage als HTTPS kennzeichnen. |
| `PORTFOLIXIR_MCP_ALLOWED_HOSTS` | nein | Weitere `Host`-Namen, unter denen der MCP-Begleitdienst antwortet, kommagetrennt, jeder auch als Browser-Origin zugelassen: ein Proxy-Name, `127.0.0.1:<Port>`, wenn die Zuordnung den Begleitdienst auf einem anderen Host-Port als `4001` veröffentlicht, oder `Host:Port` eines MCP-Clients im Browser. |
| `PORTFOLIXIR_MCP_READ_ONLY` | nein | `true` macht den MCP-Begleitdienst nur lesend: Er listet und ruft nur die Tools auf, die nichts ändern (standardmäßig aus; jeder andere Wert als `true`, `false`, `1`, `0` oder leer stoppt ihn mit dem Namen der Variable). Er schränkt den Begleitdienst ein, nicht `PORTFOLIXIR_API_TOKEN`, das über die API weiterhin schreiben kann. Er ist dasselbe wie `PORTFOLIXIR_MCP_PROFILE=read`. |
| `PORTFOLIXIR_MCP_PROFILE` | nein | Das Tool-Profil des MCP-Begleitdienstes: `read` (nur die Tools, die nichts ändern), `book` (die Lesezugriffe, das Anlegen und die ersetzenden Schreibzugriffe, die derselbe Schreibzugriff mit dem früheren Wert rückgängig macht, außer dass eine Rückbenennung den Zwischennamen als früheren Namen behält und ein Upsert über einem Anbieterdatum bis zur Admin-Kursfreigabe manuell bleibt; kein Entfernen, Zusammenführen, keine ISIN-Änderung, keine neue Version einer Regel und kein Stilllegen einer Regel), `full` (jedes Tool des Agenten) oder `label` (die zwei Tools des News-Labellers und sonst nichts, für den eigenen Begleitdienst eines Labellers mit eigenem benannten Token aus `PORTFOLIXIR_API_TOKENS`, nie für den des Compose-Stacks; siehe [Einen Labeller betreiben](/de/handbook/news.html#einen-labeller-betreiben)). Leer ist `full`, oder `read` bei `PORTFOLIXIR_MCP_READ_ONLY=true`; neben diesem Schalter stoppen `book`, `full` oder `label` den Begleitdienst mit beiden Variablennamen, ebenso jeder andere Wert. Es schränkt den Begleitdienst ein, nicht `PORTFOLIXIR_API_TOKEN`. Siehe [API und MCP](integration/api-and-mcp.html). |
| `TZ` | nein | Die Zeitzone, die entscheidet, welcher Tag „heute“ ist, als tz-Name (`Europe/Berlin`); leer ist UTC. Jede Datumsprüfung — eine Abrechnung oder ein Kurs nicht in der Zukunft, eine Regelversion nicht rückdatiert — liest den Kalendertag der Anwendung in dieser Zone, und jede Datenbanksitzung übernimmt beim Verbinden dieselbe Zone, sodass die Datumsprüfungen der Datenbank mit ihr übereinstimmen; die Einstellung `timezone` des Datenbankservers spielt dann keine Rolle. Ein Wert, den die Datenbank nicht als Zonennamen kennt, wird beim Start einmal protokolliert, und die Sitzung behält die Zone des Servers. |
| `PORTFOLIXIR_BACKGROUND_FETCH` | nein | `off` (oder `0`, `false`, `no`) lässt die Logo-Suche, die geplanten Kurs- und Devisen-Downloads, das geplante Laden registrierter Nachrichten-Feeds und das geplante Lesen der Bitcoin-Halvings für ein daran gebundenes Wertpapier ab dem Start aus, sodass die Instanz nur nach außen verbindet, wenn jemand sie darum bittet. Nicht gesetzt oder jeder andere Wert lässt sie an; der Schalter kann das Laden nur abschalten. |
| `PORTFOLIXIR_NEWS_USER_AGENT` | nein | Der User-Agent, den der Nachrichtenabruf an `sec.gov` und seine Subdomains sendet, mit Ihrer Kontaktadresse, wie es die Fair-Access-Regeln der SEC verlangen (`Example Operator ops@example.com`). Kein anderer Feed-Host erhält ihn: Jeder andere Feed bekommt den eigenen User-Agent der Anwendung, sodass ein Aggregator oder ein Newsroom nicht erfährt, wer Sie sind. Nicht gesetzt oder leer, stellt ein Feed auf `sec.gov` keine Anfrage und zeigt `user_agent_missing`. Ein Steuerzeichen darin stoppt die Anwendung beim Start und nennt die Variable. |
| `PORTFOLIXIR_BITCOIN_ESPLORA_URL` | nein | Die Basis-URL Ihrer eigenen mempool- oder Esplora-Instanz (`https://node.example.com/api`) für die Kettenquelle, die Blockhöhen und Blockzeiten von Bitcoin für seine Halvings liest (ADR-0059). Gesetzt, ersetzt sie beide öffentlichen Quellen, `mempool.space` und `blockstream.info`, und hat keinen Ersatz. Sie muss `https` verwenden, darf weder Benutzername, Passwort, Query noch Fragment tragen und muss einen Host nennen, der nur auf öffentliche Adressen auflöst. Sie wird vor jedem Lesen geprüft: Eine abgelehnte URL stellt keine Anfrage und zeigt ihren Grund (`url_not_allowed:scheme`, `url_not_allowed:private_address`) in der Statuszeile der Kette, eine Instanz im Heimnetz oder auf Loopback wird also abgelehnt. Ein Schlüssel in ihrem Pfad wird nie gespeichert: Ein von ihr gelesenes Halving verweist auf `https://<Host>/block/<Hash>`, nur den Host (mit seinem Port, wenn er nicht 443 ist, eine IPv6-Adresse in eckigen Klammern). Nicht gesetzt oder leer, werden die öffentlichen Quellen verwendet. |
| `PORTFOLIXIR_LOGO_DIR` | nein | Das absolute Verzeichnis, in dem gespeicherte Logos liegen. Das Release-Image setzt es auf `/var/lib/portfolixir/logos`, das Volume `portfolixir-logos`, weil das Release selbst für den Benutzer, unter dem es läuft, schreibgeschützt ist; in Compose nicht ändern. |
| `DATABASE_SSL` | nein | Für ein Release, das eine Datenbank außerhalb des Compose-Netzes nutzt: `true` schaltet TLS für die Datenbankverbindung ein und prüft Zertifikat und Namen des Servers gegen den Zertifikatsspeicher des Systems; standardmäßig aus, weil der Compose-Stack seine Datenbank im eigenen Netz hält. `DATABASE_URL` kann dasselbe mit `?sslmode=require`, `verify-ca` oder `verify-full` (jede davon prüft vollständig) oder `?ssl=true` sagen. `sslmode=disable`, `allow` oder `prefer`, ein anderer Abfrageschlüssel als diese und `pool_size`, `timeout` und `idle_interval` sowie eine Angabe in der URL, die `DATABASE_SSL` widerspricht, beenden den Start der Anwendung und nennen Variable und Schlüssel. Der häufigste solche Schlüssel in der URL einer verwalteten Datenbank ist `sslrootcert`: Nenne diese CA-Datei stattdessen in `DATABASE_SSL_CA_FILE`. `sslmode=require` prüft das Zertifikat des Servers jetzt gegen den Zertifikatsspeicher des Systems, wo die Anwendung den Schlüssel früher ignorierte und ohne TLS verband; eine Datenbank, deren Zertifikat eine private Zertifizierungsstelle signiert hat, braucht daher `DATABASE_SSL_CA_FILE`. Eine URL über einen Unix-Socket (`socket_dir` oder `socket` in der Abfrage) wird daher nicht mehr angenommen; verbinde dich über TCP. |
| `DATABASE_SSL_CA_FILE` | nein | Der absolute Pfad einer PEM-Datei mit der Zertifizierungsstelle, die das Zertifikat der Datenbank signiert hat, für eine Datenbank mit privater Zertifizierungsstelle; Zertifikat und Name werden weiter geprüft. Sie setzt eingeschaltetes TLS voraus; bei ausgeschaltetem TLS oder ohne lesbare Datei beendet sie den Start der Anwendung. |

Ohne UI-Passwort und mit einem über Loopback hinaus geöffneten Port
protokolliert die Anwendung beim Start eine Warnung, die diese Tabelle nennt;
bei einem UI-Passwort unter 12 Zeichen warnt sie ebenfalls und startet
trotzdem.

Die Schalter der Anwendung (`PHX_FORCE_SSL`, `PHX_BIND_ALL`, `DATABASE_SSL`,
`PORTFOLIXIR_BACKGROUND_FETCH`) lesen `1`, `true`, `yes` oder `on` als an und
`0`, `false`, `no` oder `off` als aus, in beliebiger Schreibung. Jeder andere
Wert gilt als Voreinstellung des Schalters, und für alle außer `PHX_BIND_ALL`
nennt das Startprotokoll Variable und Wert.

Ein aus dem Quellcode gestarteter Server („Run from source“ im README,
`mix phx.server` unter `MIX_ENV=dev`) liest keine `.env`, kein
`POSTGRES_PASSWORD` und keine `DATABASE_URL`: Port und Datenbank nimmt er aus
der Umgebung der Shell, unter den Namen, die `config/dev.exs` liest.

| Variable | Standard | Wirkung |
|---|---|---|
| `PORT` | `4000` | Der Port, auf dem der Server lauscht. |
| `DATABASE_NAME` | `portfolixir_dev` | Die Datenbank, die `mix ecto.setup` anlegt und migriert und die der Server nutzt. |
| `DATABASE_HOST` | `127.0.0.1` | Der Host des PostgreSQL-Servers. |
| `DATABASE_PORT` | `5432` | Der Port des PostgreSQL-Servers. |

Er verbindet sich als Benutzer `postgres` mit dem Passwort `postgres`, die
`config/dev.exs` festlegt: keine Variable ändert sie.

### Erreichbarkeit

Ein allein gestartetes Release lauscht auf Loopback, solange `PHX_BIND_ALL`
nichts anderes sagt. Im Compose-Deployment lauscht die Anwendung in ihrem
Container auf jeder Schnittstelle, weil eine Port-Zuordnung an die
Netzwerkschnittstelle des Containers weiterleitet, nie an dessen Loopback, und
die Port-Zuordnung, nicht die Anwendung, hält sie auf dem Loopback des Hosts.
Erreichbar ist sie dort von diesem Host, über die Loopback-Zuordnung und über
die eigene Adresse des Containers, und von den anderen Containern des Stacks;
von nichts sonst im Netz, mit Docker Engine 28.3.3 oder neuer. Die Anwendung
kann das nicht von einem ins Netz geöffneten Port unterscheiden, ohne
UI-Passwort erscheint die Startwarnung deshalb in jeder Compose-Installation.
Setze für eine Compose-Installation `PORTFOLIXIR_UI_PASSWORD`: es sperrt die
Web-Oberfläche auch gegenüber den anderen Containern und gegenüber allem
anderen, was auf diesem Host läuft.

Nach außen lädt die Anwendung Logos und folgt Weiterleitungen eines Anbieters
nur zu öffentlichen Adressen (`SECURITY.md`). Nach eigenem Zeitplan lädt das
Release außerdem die Euro-Referenzkurse der EZB
(`https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml`), fünf
Sekunden nach dem Start und dann alle 12 Stunden, und alle 6 Stunden die
Kurshistorie jedes Wertpapiers, das einen Kursanbieter hat. Einmal, nach
diesem ersten Devisenabgleich oder nach einem Import, lädt es außerdem die
historische Reihe der EZB
(`https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist.xml`, Issue
#1120), wenn eine Buchung in einer Nicht-EUR-Währung (ihrer eigenen, der
ihres Verrechnungskontos oder der ihres Wertpapiers) vor dem frühesten
gespeicherten Kurs dieser Währung liegt. Beide Zeitpläne
und die Logo-Suche sind in einem Release eingeschaltet (`config/prod.exs`).
Jeder registrierte und eingeschaltete Nachrichten-Feed (ADR-0056) wird in
seinem eigenen Intervall von seinem eigenen Host geladen, überall dort, wo
der Kurs-Zeitplan läuft; ohne registrierten Feed wird nichts geladen.
`PORTFOLIXIR_BACKGROUND_FETCH=off` lässt all das ab dem Start aus, die
historische Reihe eingeschlossen: Die schon
gespeicherten Kurse und Devisenkurse bleiben, wie sie sind, und jede Zahl wird
aus ihnen berechnet. Der Schalter stoppt, was die Instanz von sich aus tut,
nicht, worum jemand sie bittet. Ein Kurs- oder Devisenabgleich, den jemand auf
einer Seite oder über den Agenten startet, eine Logo-Aktualisierung und die
Wertpapiersuche erreichen ihre Anbieter weiterhin. Ein Host, der sie gar nicht
erreichen darf, braucht deshalb weiterhin eine Sperre für ausgehende
Verbindungen. Nutze auf einem
reinen IPv6-Host hinter DNS64 das bekannte NAT64-Präfix `64:ff9b::/96`: Eine Adresse
darin wird nach der IPv4-Adresse beurteilt, die sie trägt. Das Präfix für
lokale Übersetzung `64:ff9b:1::/48` ist wie die privaten Bereiche ein Block für
besondere Zwecke; jede Adresse, die ein DNS64 darin bildet, wird deshalb
abgelehnt, und Logo-Downloads und weitergeleitete Anbieteranfragen scheitern.

## Datenbankrollen (empfohlen für eine neue Installation)

Im Auslieferungszustand verbindet sich die Anwendung als Bootstrap-Superuser
der Datenbank, die Rolle, die das `db`-Image aus `POSTGRES_USER` anlegt und der
auch jede Tabelle gehört. Die Append-only- und Audit-Journal-Trigger binden dann
den Code der Anwendung, nicht ihre Zugangsdaten: ein Superuser oder der
Eigentümer einer Tabelle kann einen Trigger abschalten oder löschen. Die
empfohlene Einrichtung gibt der Datenbank drei Rollen mit je einer Aufgabe:

- den Bootstrap-Superuser, nur für die Verwaltung: Sicherungen,
  Wiederherstellungen und die Rechte unten;
- `portfolixir_owner`, kein Superuser, dem die Tabellen gehören und der die
  Migrationen ausführt;
- `portfolixir_app`, als die sich die Anwendung verbindet: sie liest und
  schreibt Zeilen, besitzt nichts und hat kein `TRUNCATE`, kann also weder eine
  Tabelle ändern noch einen Trigger abschalten oder löschen.

Das gilt für eine neue Installation, vor ihrem ersten Start. Eine Instanz, die
schon läuft, kommt durch eine Sicherung und eine Wiederherstellung als
Eigentümer auf die Rollen: siehe „Eine bestehende Instanz auf die Rollen
umstellen“ unten.

1. Zwei Passwörter in die `.env` eintragen, jedes aus `openssl rand -hex 32`:
   `PORTFOLIXIR_OWNER_DB_PASSWORD` und `PORTFOLIXIR_APP_DB_PASSWORD`.
2. Nur die Datenbank starten und die Rollen anlegen. Die Passwörter erreichen
   `psql` über die Standardeingabe, nie über eine Befehlszeile:

   ```bash
   docker compose up -d db
   OWNER_PW=$(grep '^PORTFOLIXIR_OWNER_DB_PASSWORD=' .env | cut -d= -f2-)
   APP_PW=$(grep '^PORTFOLIXIR_APP_DB_PASSWORD=' .env | cut -d= -f2-)
   docker compose exec -T db psql -v ON_ERROR_STOP=1 -U portfolixir -d portfolixir_prod <<SQL
   CREATE ROLE portfolixir_owner LOGIN PASSWORD '$OWNER_PW';
   CREATE ROLE portfolixir_app LOGIN PASSWORD '$APP_PW';
   ALTER DATABASE portfolixir_prod OWNER TO portfolixir_owner;
   REVOKE ALL ON DATABASE portfolixir_prod FROM PUBLIC;
   GRANT CONNECT ON DATABASE portfolixir_prod TO portfolixir_app;
   REVOKE CREATE ON SCHEMA public FROM PUBLIC;
   GRANT USAGE ON SCHEMA public TO portfolixir_app;
   ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public
     GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO portfolixir_app;
   ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public
     GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;
   SQL
   ```

   Die beiden Default-Privilege-Zeilen erreichen jede Tabelle, die eine
   Migration jetzt oder später anlegt: jede wird der Laufzeitrolle beim
   Anlegen durch den Eigentümer freigegeben, `TRUNCATE` nie.
3. Neben der `docker-compose.yml` eine `docker-compose.override.yml` anlegen;
   Compose liest sie bei jedem Befehl mit. Sie verbindet die Anwendung als
   Laufzeitrolle, startet das Release ohne den Migrationsschritt, den die
   Laufzeitrolle nicht ausführen kann, und ergänzt einen einmaligen
   `migrate`-Dienst, der die Migrationen als Eigentümer ausführt:

   ```yaml
   services:
     app:
       entrypoint: ["/opt/app/bin/portfolixir"]
       command: ["start"]
       environment:
         DATABASE_URL: postgres://portfolixir_app:${PORTFOLIXIR_APP_DB_PASSWORD:?set it in .env}@db:5432/portfolixir_prod

     migrate:
       build:
         context: .
         dockerfile: Dockerfile.release
       profiles: ["migrate"]
       depends_on:
         db:
           condition: service_healthy
       entrypoint: ["/opt/app/bin/portfolixir", "eval", "Portfolixir.Release.migrate()"]
       environment:
         DATABASE_URL: postgres://portfolixir_owner:${PORTFOLIXIR_OWNER_DB_PASSWORD:?set it in .env}@db:5432/portfolixir_prod
         SECRET_KEY_BASE: ${SECRET_KEY_BASE:?set SECRET_KEY_BASE in .env}
         PORTFOLIXIR_API_TOKEN: ${PORTFOLIXIR_API_TOKEN:?set PORTFOLIXIR_API_TOKEN in .env}
         PHX_HOST: ${PHX_HOST:-localhost}
   ```

4. Als Eigentümer migrieren, dann starten:

   ```bash
   docker compose run --rm --build migrate
   docker compose up --build -d
   ```

Mit diesen Rollen schreibt nur die Laufzeitrolle, solange die Anwendung läuft.
Das `as_of` eines Delta-Lesens (`since=`) ist durch die laufenden Transaktionen
begrenzt, die die eigene Rolle der Anwendung sieht; ein Schreiben unter einer
anderen Rolle, während die Anwendung liest, könnte deshalb an einer Abfrage
vorbeigehen. Der Eigentümer migriert darum nur, solange die Anwendung
angehalten ist, und der Bootstrap-Superuser sichert und stellt nur wieder her.
Zwei Abläufe weiter unten ändern sich. Ein Upgrade hält die Anwendung und den
Begleiter an (`docker compose stop app mcp`) und führt nach dem Bauen und vor
`docker compose up -d` `docker compose run --rm --build migrate` aus, weil die
Anwendung beim Start nicht mehr migriert. Eine
Wiederherstellung gibt die neue Datenbank nach ihrem Schritt 2 an den
Eigentümer zurück, stellt in Schritt 3 als Eigentümer wieder her, indem
`pg_restore` `--role=portfolixir_owner` erhält, damit die Tabellen ihren
Eigentümer und ihre Rechte behalten, und migriert vor Schritt 5 wie beim
Upgrade:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U portfolixir -d portfolixir_prod <<'SQL'
ALTER DATABASE portfolixir_prod OWNER TO portfolixir_owner;
REVOKE ALL ON DATABASE portfolixir_prod FROM PUBLIC;
GRANT CONNECT ON DATABASE portfolixir_prod TO portfolixir_app;
SQL
```

Das Rezept wurde mit den PostgreSQL-Werkzeugen und dem Release außerhalb von
Compose geprüft: die Laufzeitrolle schreibt journalisierte Datensätze und wird
bei `TRUNCATE`, beim Abschalten und Löschen eines Triggers und beim Anlegen
einer Tabelle abgewiesen; eine als Eigentümer wiederhergestellte Sicherung
behält jeden Trigger und jedes Recht.

### Eine bestehende Instanz auf die Rollen umstellen

Eine Instanz, die schon als Bootstrap-Superuser läuft, kommt durch eine
Sicherung und eine Wiederherstellung als Eigentümer auf die beiden Rollen.
Compose legt Rollen nur auf einem leeren Datenbank-Volume an, und erst eine
Wiederherstellung als Eigentümer übergibt ihm jede Tabelle, jede Sequenz und
jeden Trigger; die Datensätze selbst ändern sich nicht. Die Instanz steht von
Schritt 2 an still, bis Schritt 6 sie startet.

1. Zwei Passwörter in die `.env` eintragen, jedes aus `openssl rand -hex 32`:
   `PORTFOLIXIR_OWNER_DB_PASSWORD` und `PORTFOLIXIR_APP_DB_PASSWORD`.
2. Solange die Instanz noch läuft, die drei Zahlen notieren, die
   „Wiederherstellung prüfen“ unten vergleicht: Die Dashboards und die API
   lesen sie nur aus einer laufenden Anwendung. Dann die Anwendung und den
   Begleiter anhalten, die Datenbank, die weiterläuft, sichern und ihre
   Trigger-Zahl notieren:

   ```bash
   docker compose stop app mcp
   umask 077
   mkdir -p ~/portfolixir-backups
   docker compose exec -T db \
     pg_dump -U portfolixir -d portfolixir_prod --format=custom \
     > ~/portfolixir-backups/portfolixir-before-roles.dump
   docker compose exec -T db \
     pg_restore --list < ~/portfolixir-backups/portfolixir-before-roles.dump \
     > /dev/null && echo "backup reads"
   docker compose exec -T db psql -U portfolixir -d portfolixir_prod -tAc \
     "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"
   ```

   Erst weitermachen, wenn `backup reads` ausgegeben wurde: Schritt 4 entfernt
   die Datenbank, und die Sicherung ist dann ihre einzige Kopie.
3. Die beiden Rollen anlegen. Die Passwörter erreichen `psql` über die
   Standardeingabe, nie über eine Befehlszeile:

   ```bash
   OWNER_PW=$(grep '^PORTFOLIXIR_OWNER_DB_PASSWORD=' .env | cut -d= -f2-)
   APP_PW=$(grep '^PORTFOLIXIR_APP_DB_PASSWORD=' .env | cut -d= -f2-)
   docker compose exec -T db psql -v ON_ERROR_STOP=1 -U portfolixir -d portfolixir_prod <<SQL
   CREATE ROLE portfolixir_owner LOGIN PASSWORD '$OWNER_PW';
   CREATE ROLE portfolixir_app LOGIN PASSWORD '$APP_PW';
   SQL
   ```

4. Die Datenbank durch eine leere ersetzen, die dem Eigentümer gehört und die
   Rechte der Laufzeitrolle trägt, dazu die Default Privileges, die jede
   Tabelle der Wiederherstellung erhält:

   ```bash
   docker compose exec -T db dropdb -U portfolixir portfolixir_prod
   docker compose exec -T db createdb -U portfolixir -O portfolixir_owner portfolixir_prod
   docker compose exec -T db psql -v ON_ERROR_STOP=1 -U portfolixir -d portfolixir_prod <<'SQL'
   REVOKE ALL ON DATABASE portfolixir_prod FROM PUBLIC;
   GRANT CONNECT ON DATABASE portfolixir_prod TO portfolixir_app;
   REVOKE CREATE ON SCHEMA public FROM PUBLIC;
   GRANT USAGE ON SCHEMA public TO portfolixir_app;
   ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public
     GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO portfolixir_app;
   ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public
     GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;
   SQL
   ```

5. Die Sicherung als Eigentümer wiederherstellen, in einer Transaktion: Jede
   Tabelle und Sequenz, die sie anlegt, gehört dem Eigentümer, und die
   Laufzeitrolle darf sie über die Default Privileges lesen und schreiben, ohne
   `TRUNCATE`. Danach die Trigger erneut zählen; die Zahl gleicht der aus
   Schritt 2:

   ```bash
   docker compose exec -T db \
     pg_restore -U portfolixir -d portfolixir_prod --no-owner \
     --role=portfolixir_owner --exit-on-error --single-transaction \
     < ~/portfolixir-backups/portfolixir-before-roles.dump \
     && echo "restore complete"
   docker compose exec -T db psql -U portfolixir -d portfolixir_prod -tAc \
     "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"
   ```

   Eine Wiederherstellung, die mit einem Fehler endet, hinterlässt die
   Datenbank leer: die Ursache finden und die Schritte 4 und 5 wiederholen.
   Nichts starten, bevor `restore complete` ausgegeben wurde.
6. `docker-compose.override.yml` wie in Schritt 3 der neuen Installation oben
   anlegen, dann als Eigentümer migrieren und die Instanz als Laufzeitrolle
   starten:

   ```bash
   docker compose run --rm --build migrate
   docker compose up --build -d
   ```

Die drei Zahlen vergleichen, wie „Wiederherstellung prüfen“ unten beschreibt.
Solange nichts Neues geschrieben ist, führt der Weg zurück zur alten Form:
`docker-compose.override.yml` entfernen und die Sicherung aus Schritt 2 wie
unter „Wiederherstellen“ beschrieben zurückspielen; die Instanz verbindet sich
dann wieder als Bootstrap-Superuser. Der Umzug wurde mit den Werkzeugen von
PostgreSQL 16 außerhalb von Compose geprüft, an einer Kopie einer migrierten
Datenbank: Die Wiederherstellung als Eigentümer behielt jeden Trigger und die
Zeilen des Journals, jede Tabelle und Sequenz gehörte dem Eigentümer und war
der Laufzeitrolle freigegeben, und die Laufzeitrolle wurde bei `TRUNCATE`,
beim Abschalten und Löschen eines Triggers und beim Anlegen einer Tabelle
abgewiesen.

## Start

```bash
docker compose up --build
```

Der erste Start baut das Release-Image, führt die Migrationen aus und startet
die Anwendung. Öffne die App über deinen Reverse-Proxy oder direkt auf dem
Host unter:

```text
http://127.0.0.1:4000
```

Der MCP-Begleitdienst ist nur auf localhost erreichbar:

```text
http://127.0.0.1:4001/mcp
```

Über einen veröffentlichten Port erreicht jeder Client auf dem Host einen
Container von der einen Gateway-Adresse der Docker-Bridge aus (siehe
„Reverse-Proxy“ unten). Der MCP-Begleitdienst zählt fehlgeschlagene Tokens je
verbindender Adresse, so wie die Anwendung fehlgeschlagene Anmeldungen zählt;
für ihn ist also jeder Client auf dem Host eine Quelle: ein Prozess auf dem
Host, der falsche Tokens schickt, sperrt diese Adresse nach wiederholten
Fehlschlägen, mit jedem weiteren länger bis zu einer Obergrenze. Seit Sprint
20 (#974) trifft die Sperre nur falsche Tokens: Das richtige Token deines
Agenten kommt durch, solange sie gilt, sodass ein veralteter Client, der nach
einem Tausch noch ein altes Token schickt, abgewiesen wird, ohne deinen
Agenten auszusperren. Die API der Anwendung prüft ihre Tokens genauso, weil
ein Release jedes Token beim Start an 32 Bytes hält; ein aus dem Quellcode
gestarteter Server, der nur `PORTFOLIXIR_API_TOKEN` liest, hält es an keine
Mindestlänge: Solange dieses Token kürzer als 32 Bytes ist, wird eine
gesperrte Adresse abgewiesen, bevor ihr Token verglichen wird, auch das
richtige. Die Zählungen liegen nur im Speicher:
`docker compose restart mcp` löscht sie sofort.

CI fährt diesen Weg bei jeder Änderung an dem, was er baut: Der Job
`compose-smoke` führt `docker compose up --build -d` mit erzeugten Geheimnissen
auf einer leeren Datenbank aus und prüft, dass die Seite, ein API-Lesezugriff
und der MCP-Begleitdienst antworten.

## Reverse-Proxy

Die Anwendung ist auf dem Loopback des Hosts erreichbar; ein Reverse-Proxy auf
demselben Host (Caddy, nginx, Traefik) terminiert TLS und leitet an
`127.0.0.1:4000` weiter.
Er reicht den ursprünglichen `Host`-Header durch (setze `PHX_HOST` auf diesen
Namen) und setzt die beiden Weiterleitungs-Header selbst: Er setzt
`X-Forwarded-Proto` auf das Schema, das der Browser benutzt hat — das markiert
das Sitzungs-Cookie als `Secure` und wird von `PHX_FORCE_SSL` gelesen —, und er
hängt die verbindende Adresse an `X-Forwarded-For` an oder überschreibt den
Header mit dieser Adresse. Er reicht nie einen Wert durch, den der Client
geschickt hat: ein Weiterleitungs-Header, der die Anwendung so erreicht, wie
der Client ihn geschrieben hat, lässt den Client die Quelle der Drossel wählen.

Der Port der Anwendung ist dafür gedacht, hinter einem solchen Proxy zu
stehen, der den ganzen Header einer Anfrage unter seinen eigenen
Header-Timeouts liest, bevor er sich mit der Anwendung verbindet (bei nginx
`client_header_timeout`, bei Caddy `read_header_timeout`). Die Anwendung
begrenzt ihren Listener für
einen Betreiber und den Begleiter: höchstens 500 Verbindungen zugleich, eine
Verbindung wird geschlossen, sobald ihr Client 15 Sekunden lang nichts
geschickt hat, und nur HTTP/1.1, kein HTTP/2 ohne TLS. Sie misst jedes Lesen,
nicht den ganzen Header; einen Client, der einen Header Byte für Byte
tröpfeln lässt, hält der Proxy auf.

Nenne die genaue Adresse, von der aus der Proxy verbindet, in
`PORTFOLIXIR_TRUSTED_PROXIES`. Über den veröffentlichten Port ist das das
Gateway der Docker-Bridge, das `docker network inspect` zeigt, zum Beispiel
`PORTFOLIXIR_TRUSTED_PROXIES=172.18.0.1`. Docker wählt diese Adresse, wenn es
das Netzwerk des Stacks anlegt; prüfe sie erneut, wann immer das Netzwerk des
Stacks neu angelegt wird, etwa nach einem `docker compose down`: Eine Adresse,
die nicht mehr passt, ist so gut wie keine. Nenne die eine Adresse statt eines
privaten Blocks: jede Adresse in einem genannten Block wird geglaubt, ein Block
vertraut also auch allem anderen in diesem Netz. Ein Block, der weiter ist als
`/8` (IPv4) oder `/32` (IPv6), etwa `0.0.0.0/0`, würde fast jedem Client
glauben; die Anwendung ignoriert ihn deshalb und nennt ihn in einer Warnung
beim Start. Auch die eine Adresse wird
geteilt: über einen veröffentlichten Port kommt nicht nur der Proxy, sondern
jeder Client auf dem Host kommt von derselben Adresse, und wer sie nennt,
glaubt den Weiterleitungs-Headern jedes Prozesses auf dem Host. Ein solcher
Prozess kann dann die Adresse wählen, unter der die Drossel seine
fehlgeschlagenen Anmeldungen zählt, oder das Schema setzen. Um allein dem
Proxy zu glauben, hänge den Proxy an das Netzwerk des Stacks und nenne seine
Container-Adresse (`docker network inspect` zeigt sie; auch sie wird erneut
geprüft, wenn das Netzwerk neu angelegt wird); sonst nenne das Gateway im
Wissen, dass damit jeder Prozess auf dem Host vertraut wird. Mit der genannten Adresse
zählt die Drossel den Client hinter dem Proxy und nicht den Proxy: ohne sie
sperren zehn falsche Passwörter von irgendwem, den der Proxy durchlässt, die
Anmeldung für alle dahinter, den Betreiber eingeschlossen. Dieselbe
Einstellung entscheidet, wessen
`X-Forwarded-Proto` geglaubt wird: nur Loopback und die genannten Adressen.
Ein Proxy, der den Container über die Docker-Bridge erreicht, muss dort also
genannt sein, damit das Cookie `Secure` ist und `PHX_FORCE_SSL` HTTPS sieht.
Fehlgeschlagene Anmeldungen zählen außerdem über alle Quellen zusammen in einem
gleitenden Zeitfenster, damit auf viele Adressen verteilte Versuche sich nicht
vervielfachen; über dieser Obergrenze lässt die Anmeldung alle warten, den
Betreiber eingeschlossen, während bereits angemeldete Sitzungen weiterlaufen.
Die Zählungen sind in ihrer Zahl begrenzt, nicht nur in der Zeit: ein
IPv6-Client zählt als sein /64, und falsche Token von Adressen, die die API
noch nicht kennt, treffen auf eine eigene gleitende Obergrenze, über der eine
solche Adresse warten muss und nicht gespeichert wird.
Ein Neustart der Anwendung löscht die Zählungen, die der Obergrenze
eingeschlossen, weil sie nur im Speicher liegen: `docker compose restart app`
gibt die Anmeldung sofort wieder frei. `PORTFOLIXIR_UI_PASSWORD` in `.env` zu
ändern und `docker compose up -d` auszuführen, legt den Container neu an und
löscht sie ebenso.
Authentifizierung am Reverse-Proxy und das eingebaute UI-Passwort ergänzen
sich: behalte eines oder beides.

Gib der Instanz einen eigenen Hostnamen. Browser trennen Cookies nicht nach
Port, und ein Nachbarname unter derselben übergeordneten Domain kann Cookies
für diese Domain setzen; eine andere Web-Anwendung unter demselben Namen oder
daneben teilt sich daher im Browser die Cookies der Instanz. Die Instanz liest
nur die Ansichts-, Benchmark-, Sprach- und Seitenleistenwahl (eingeklappt
oder nicht), die sie selbst geschrieben hat:
Sie ist signiert, ein Name, den der Browser doppelt schickt, wird nicht
gelesen, und über HTTPS tragen die Cookies das Präfix `__Host-`, sodass ein
Nachbarname keines setzen kann. Die Signatur belegt, dass die Instanz einen
Wert geschrieben hat, nicht, dass du ihn gewählt hast: Eine Anwendung auf
einem anderen Port desselben Namens teilt sich die Cookies und kann daher
weiterhin einen Wert setzen, den die Instanz signiert hat (mit UI-Passwort
signiert sie einen nur für einen angemeldeten Client), und sie kann die
Instanz eine Wahl vergessen lassen. Nach dem Upgrade,
das die Signatur eingeführt hat, werden die Wahlen, die sich der Browser von
vorher gemerkt hat, nicht gelesen: Die Seiten öffnen mit der Standardansicht,
ohne Benchmark und in der Sprache des Browsers, bis wieder gewählt wird.

### Der TLS-Vertrag

TLS ist ganz die Aufgabe des Proxys. Die Anwendung terminiert nie selbst TLS
und leitet nie von sich aus auf HTTPS um, weil ihr sicherer Standard eine
Loopback-Instanz ohne Zertifikat ist; was sie bietet, ist das Opt-in. Der
Vertrag in vier Zeilen:

1. Der Proxy terminiert TLS und leitet unverschlüsseltes HTTP an
   `127.0.0.1:4000` weiter.
2. Er reicht `Host` durch, setzt `X-Forwarded-Proto` selbst und hängt die
   verbindende Adresse an `X-Forwarded-For` an oder überschreibt den Header;
   er reicht nie einen Wert durch, den der Client geschickt hat. Außerdem
   leitet er WebSocket-Upgrades auf `/live/websocket` weiter — die Live-Seiten
   laufen über diesen Socket. Caddys `reverse_proxy` tut all das von sich aus.
   nginx braucht:

   ```nginx
   proxy_http_version 1.1;
   proxy_set_header Host $host;
   proxy_set_header X-Forwarded-Proto $scheme;
   proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
   proxy_set_header Upgrade $http_upgrade;
   proxy_set_header Connection "upgrade";
   ```

   HAProxy braucht die Zeilen unten, `option forwardfor` ohne `if-none`, das
   einen vom Client geschickten Header behalten würde:

   ```text
   option forwardfor
   http-request set-header X-Forwarded-Proto https if { ssl_fc }
   http-request set-header X-Forwarded-Proto http if !{ ssl_fc }
   ```

3. Sobald das steht, lässt `PHX_FORCE_SSL=true` die Anwendung jede
   unverschlüsselte Anfrage, die sie noch sieht, auf HTTPS umleiten und auf
   den HTTPS-Antworten `Strict-Transport-Security` senden. Ohne die Variable
   liefert die Anwendung aus, was sie bekommt; mit ihr erzeugt ein Proxy, der
   `X-Forwarded-Proto` vergisst oder dessen Adresse weder Loopback ist noch in
   `PORTFOLIXIR_TRUSTED_PROXIES` steht, eine Umleitungsschleife — so sagt dir
   die Variable, dass der Header fehlt oder nicht geglaubt wird. Den einen
   Fall, den die Anwendung selbst sehen kann, nennt eine Warnung beim Start:
   `PHX_FORCE_SSL` an, der Listener über Loopback hinaus gebunden
   (`PHX_BIND_ALL`, wie in Compose) und `PORTFOLIXIR_TRUSTED_PROXIES` nicht
   gesetzt, nicht lesbar oder ohne Adresse jenseits von Loopback in der
   IP-Familie des Listeners (eine Adresse der anderen Familie passt nie).
   Eine zweite Warnung zitiert
   jeden Eintrag der Variable, den sie nicht lesen konnte, gleich wie der Rest
   eingestellt ist; die Anwendung startet trotzdem. Der
   MCP-Begleitdienst ruft die Anwendung im Compose-Netz unverschlüsselt unter
   `app` auf, das `PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS` ausnimmt; seine Aufrufe
   werden also nie umgeleitet. Ein Begleitdienst außerhalb von Compose ruft
   `127.0.0.1` auf, das ebenfalls nie umgeleitet wird. Eine Umleitung lehnt
   der Begleitdienst mit Namen ab, statt ihr zu folgen (E25).
4. Der Proxy reicht die Antwort-Header der Anwendung unverändert durch und
   fügt den Seiten nichts hinzu. Jede Seite trägt eine Content-Security-Policy
   (nächster Abschnitt); ein Proxy, der ein Skript oder ein Stylesheet
   einfügt — ein Banner, ein Analytics-Tag —, sieht es im Browser blockiert,
   und einer, der den Header umschreibt, schaltet den Schutz ab.

## Content-Security-Policy

Jede Browser-Seite wird mit einem `Content-Security-Policy`-Header
ausgeliefert, der je Anfrage gebaut wird. Skripte laufen nur von der Instanz
selbst und aus den drei Boot-Skripten im `<head>` und `<body>` der Seite,
jedes zugelassen durch eine für diese Anfrage erzeugte Nonce; es gibt nirgends
einen Inline-Event-Handler, kein `eval` und kein Skript von einem anderen
Ursprung. Stile kommen aus dem Stylesheet der Instanz plus inline
`style`-Attributen (die Seiten färben Farbfelder und rücken Baumzeilen damit
ein); Bilder von der Instanz plus `data:`-URLs, die der Chart-Export zum
Zeichnen seines Bildes nutzt; Verbindungen gehen an die Instanz und an ihren
eigenen WebSocket-Ursprung unter dem Namen, unter dem der Browser sie
angesprochen hat; nichts wird eingebettet, keine fremde Seite rahmt die
Seiten ein, und Formulare senden nur an die Instanz.

Zu konfigurieren ist nichts. Zwei Dinge folgen daraus für den Betreiber: der
Proxy muss den `Host`-Header durchreichen, den der Browser gesendet hat (der
Socket-Ursprung in der Policy ist dieser Name, ein Proxy, der `Host`
umschreibt, lässt die Live-Seiten also nicht verbinden), und eine Seite, die
zwar rendert, sich aber nicht aktualisiert, mit
`Content-Security-Policy`-Fehlern in der Browser-Konsole, bedeutet, dass ein
Proxy oder eine Browser-Erweiterung Skript in sie eingefügt hat — die Policy
hat ihre Arbeit getan.

## Entwicklungs-Stack

Die Entwicklungskonfiguration — Quelltext eingebunden, Mix vorhanden, ein
öffentliches Datenbankpasswort, der Datenbank-Port für lokale Werkzeuge
veröffentlicht — liegt in `docker-compose.dev.yml` und ist nie das
dokumentierte Deployment:

```bash
docker compose -f docker-compose.dev.yml up --build
```

Sein Datenbankpasswort, `postgres`, ist öffentlich, deshalb sind seine beiden
Ports, der der Anwendung und der der Datenbank, nur auf der
Loopback-Schnittstelle des Hosts veröffentlicht, und er enthält nur
synthetische Daten. Sitzungen signiert er mit einem Schlüssel, den er einmal
nach `_build/dev_secret_key_base` erzeugt; die Datei liegt im Build-Volume des
Stacks und in keiner Datei des Repositorys. Debug-Seiten liefert er nur aus,
wenn `PORTFOLIXIR_DEV_DEBUG_ERRORS=on` für ihn gesetzt ist, in `.env` oder in
der Shell, die ihn startet, und die Anwendung mit diesem Wert kompiliert
wurde (die Befehle stehen im
[Development Guide](../development/guide.html)).

Er ist ein eigenes Compose-Projekt, `portfolixir-dev`, mit einem eigenen
Datenbank-Volume (#932): Seine Container und sein Zurücksetzen berühren nie
einen Produktions-Stack, der aus demselben Checkout gestartet wurde. Beide
veröffentlichen dieselben Ports auf dem Host, es läuft also immer nur einer.
Das Zurücksetzen der Entwicklung entfernt nur die Entwicklungsdatenbank:

```bash
docker compose -f docker-compose.dev.yml down -v
```

### Umzug vom Entwicklungs-Stack

Vor dem Produktions-Release (Sprint 10, #760) war das dokumentierte Deployment
dieser Entwicklungs-Stack, damals `docker-compose.yml` genannt, mit auf jeder
Schnittstelle offenen Ports. Eine Instanz, die noch so läuft, zieht per
Sicherung und Wiederherstellung auf den Produktions-Stack um, nicht an Ort und
Stelle: die Produktionsdatenbank wird nur auf einem leeren Volume angelegt, und
das alte Volume behält den Entwicklungsbenutzer.

Eine solche Instanz, wie auch ein Entwicklungs-Stack, der in einem Checkout vor
#932 gestartet wurde, läuft unter dem Compose-Projekt des Checkout-Verzeichnisses,
demselben, das der Produktions-Stack verwendet, und hält ihre Datenbank in dem
Volume, das der Produktions-Stack `portfolixir-postgres-data` nennt. Die
Entwicklungsdatei benennt seit #932 ein eigenes Projekt und erreicht dieses
Volume nicht mehr; die Befehle unten sprechen die alte Instanz deshalb über
`docker-compose.yml` an. Im Checkout, nachdem die aktuelle Version geholt und
`.env` geschrieben ist (siehe „Geheimnisse und Einstellungen“ oben):

```bash
# 1. Eine Sicherung der Datenbank der alten Instanz, solange sie noch läuft.
umask 077
mkdir -p ~/portfolixir-backups
docker compose exec -T db \
  pg_dump -U postgres -d portfolixir_dev --format=custom \
  > ~/portfolixir-backups/portfolixir-dev.dump

# 2. Die Datei zeigt ihr Inhaltsverzeichnis; erst dann die alten Container
#    samt ihrem Datenbank-Volume entfernen, womit die Sicherung die einzige
#    Kopie ist.
docker compose exec -T db \
  pg_restore --list < ~/portfolixir-backups/portfolixir-dev.dump | head
docker compose down -v

# 3. Die Produktionsdatenbank, auf einem neuen Volume.
docker compose up -d db
```

Dann diese Datei ab Schritt 3 von „Wiederherstellen“ unten zurückspielen und
die Wiederherstellung prüfen. Die beiden Build-Caches des alten Stacks,
`app-deps` und `app-build`, bleiben als Volumes unter dem Projektnamen des
Checkouts zurück: `docker volume ls` listet sie, `docker volume rm` entfernt
sie.

## Sicherung und Wiederherstellung

Die ganze Instanz ist eine PostgreSQL-Datenbank, eine Sicherung ist also eine
`pg_dump`-Datei. Sie enthält **alle** Daten der Instanz: Wertpapiere, Kurse und
Wechselkurse, Portfolios, Depots und Geldkonten, jede Transaktion, die
Klassifizierungen mit ihren Zuordnungen, die SOLL-Pläne mit Kategorie- und
Positionszielen und die Cash-Ziele, die eigenen Regeln, Recherche-Log und
Termine, Steuerdaten und das Audit-Journal. Sie enthält **nicht** die `.env` —
diese Datei gehört ebenfalls an einen sicheren Ort: Ohne `POSTGRES_PASSWORD` und
die Tokens ist eine wiederhergestellte Datenbank zwar vollständig, die Instanz
muss aber neu konfiguriert werden. Sie enthält auch nicht die gespeicherten
Logos: Die sind Dateien im Volume `portfolixir-logos`, außerhalb der Datenbank
und des Release, und ein hochgeladenes oder von Hand gewähltes Logo gibt es nur
dort; das Volume wird deshalb neben dem Dump gesichert.

Die Befehle unten laufen in dem Verzeichnis, das `docker-compose.yml` und `.env`
enthält. PostgreSQL-Werkzeuge auf dem Host sind nicht nötig: Sie laufen im
`db`-Container. Sie schreiben die Sicherungen nach `~/portfolixir-backups`,
außerhalb des Checkouts, unter `umask 077`, damit nur du sie lesen kannst: ein
Dump enthält alle Daten der Instanz. `umask 077` gilt für den Rest dieser
Shell-Sitzung. Eine Kopie, die diesen Rechner verlässt, auf einer Platte oder
in einem Cloud-Ordner: vorher verschlüsseln, zum Beispiel mit `age -p` oder
`gpg --symmetric`.

### Sicherung anlegen

Vor der Sicherung die drei Zahlen und die Zahl der Trigger notieren, gegen die
die Wiederherstellung geprüft wird (siehe „Wiederherstellung prüfen“ unten).
Dann:

```bash
umask 077
mkdir -p ~/portfolixir-backups
docker compose exec -T db \
  pg_dump -U portfolixir -d portfolixir_prod --format=custom \
  > ~/portfolixir-backups/portfolixir-$(date +%F).dump
```

Die Instanz läuft währenddessen weiter; die Datei ist ein konsistenter Stand
eines Zeitpunkts. Ob die Datei lesbar ist, zeigt ihr Inhaltsverzeichnis:

```bash
docker compose exec -T db \
  pg_restore --list < ~/portfolixir-backups/portfolixir-2026-09-23.dump | head
```

Die gespeicherten Logos, aus dem laufenden Anwendungs-Container:

```bash
docker compose exec -T app tar -C /var/lib/portfolixir/logos -cf - . \
  > ~/portfolixir-backups/portfolixir-logos-$(date +%F).tar
```

Vor jedem Upgrade eine Sicherung anlegen: Migrationen sind additiv, und ein
Rollback über ein Release hinweg stellt die davor angelegte Sicherung wieder
her.

### Wiederherstellen

Eine Wiederherstellung ersetzt die Datenbank durch die Sicherung. Die Anwendung
migriert die Datenbank beim Start, deshalb wird sie vorher angehalten und erst
nach der vollständigen Wiederherstellung gestartet — auf einem neuen Host aus
demselben Grund nur die Datenbank starten:

```bash
# 1. Nur die Datenbank (auf einem neuen Host: `docker compose up -d db`).
docker compose stop app mcp

# 2. Eine leere Datenbank unter demselben Namen.
docker compose exec -T db dropdb -U portfolixir --if-exists portfolixir_prod
docker compose exec -T db createdb -U portfolixir portfolixir_prod

# 3. Die Sicherung, in einer Transaktion: ganz oder gar nicht.
docker compose exec -T db \
  pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error \
  --single-transaction < ~/portfolixir-backups/portfolixir-2026-09-23.dump \
  && echo "restore complete"

# 4. Die gespeicherten Logos, in das Logo-Volume, solange die Anwendung
#    noch gestoppt ist: Sie prüft beim Start jedes gespeicherte Logo gegen
#    dieses Verzeichnis.
docker compose run --rm --no-deps -T --entrypoint tar app \
  -C /var/lib/portfolixir/logos -xf - \
  < ~/portfolixir-backups/portfolixir-logos-2026-09-23.tar

# 5. Nur wenn Schritt 3 ohne Fehler endete („restore complete“): die Instanz;
#    sie migriert die wiederhergestellte Datenbank nach vorn, wenn die
#    Sicherung aus einem älteren Release stammt.
docker compose up -d
```

Die Logos kommen vor dem Start zurück, weil die Anwendung beim Start die
gespeicherten Logos mit dem Logo-Verzeichnis vergleicht. Zuerst gestartet,
markierte sie jedes Logo, dessen Datei noch nicht zurück ist, als fehlend und
stellte, wenn das Laden im Hintergrund an ist, jedes gefundene zum erneuten
Herunterladen ein. Kamen die Logos erst nach dem Start zurück, starte die
Anwendung neu, sobald sie da sind (`docker compose restart app`): Dieser Start
findet die Dateien und nimmt die Markierungen weg.

`--single-transaction` macht die Wiederherstellung zu einem Ganz-oder-gar-nicht:
beim ersten Fehler (`--exit-on-error`) wird alles zurückgerollt, was sie getan
hat, und die Datenbank bleibt leer statt halb gefüllt — einer halb gefüllten
können die Append-only- und Audit-Journal-Trigger fehlen, die die Daten
schützen und mit den Tabellen zurückkommen. Starte die Instanz erst nach einer
Wiederherstellung, die ohne Fehler endete: auf einer leeren Datenbank würde sie
die Migrationen ausführen und ohne Daten starten. Suche die Ursache und
wiederhole ab Schritt 2. Eine Sicherung lässt sich in dieselbe oder eine
neuere PostgreSQL-Hauptversion zurückspielen; das `db`-Image aus
`docker-compose.yml` ist das richtige.

Diese Schritte stellen in eine leere Datenbank wieder her: Die Sicherung bringt
die Zeilen vor den Triggern, der Schutz des Audit-Journals hat also nichts
abzulehnen. Zeilen, die in schon bestehende Tabellen geladen werden (eine
Wiederherstellung nur der Daten), lehnt er ab wie jedes Schreiben am Journal
vorbei: Sie brauchen eine Superuser-Sitzung mit
`SET session_replication_role = replica`; das schaltet jeden Trigger ab, auch
die der Fremdschlüssel, deshalb diese Sitzung danach beenden und den Vergleich
unten machen.

### Wiederherstellung prüfen

Drei Zahlen vor der Sicherung und nach der Wiederherstellung vergleichen: den
Gesamtwert, die Anzahl der Bestände und eine bekannte Position. Auf dem
Dashboard Bestände sind das der Gesamtwert der Kennzahlen, die Zeilen der
Positionen und eine beliebige Zeile daraus. Vergleiche auch die Zahl der
Trigger der Datenbank,
darunter die Append-only- und Audit-Journal-Wächter; eine Wiederherstellung,
die keinen verloren hat, zeigt dieselbe Zahl:

```bash
docker compose exec -T db psql -U portfolixir -d portfolixir_prod -tAc \
  "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"
```

Über die API (das Token ist `PORTFOLIXIR_API_TOKEN` aus
der `.env`; `1` ist die Portfolio-ID, die der erste Aufruf liefert):

```bash
TOKEN=$(grep '^PORTFOLIXIR_API_TOKEN=' .env | cut -d= -f2-)
API=http://127.0.0.1:4000/api/v1
# Das Token erreicht curl über die Standardeingabe, nie über die Befehlszeile,
# wo jeder lokale Benutzer es in der Prozessliste lesen könnte.
api() { printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -s -H @- "$API$1"; }

api /portfolios
api /portfolios/1/valuation   # "total_value"
api /portfolios/1/holdings    # ein Eintrag je Bestand
```

Die Zahlen sind Dezimal-Strings in voller Genauigkeit; eine Wiederherstellung,
die nichts verloren hat, zeigt sie Zeichen für Zeichen gleich. Der Ablauf wurde
am 2026-09-23 vollständig gegen den synthetischen Review-Datensatz mit der
mitgelieferten `docker-compose.yml` durchgespielt: Sicherung, ein neues
Datenbank-Volume, Wiederherstellung, und die drei Zahlen, die Zeilenzahl des
Audit-Journals und die eigenen Regeln stimmten überein. Die eine Transaktion
und die Trigger-Zahl kamen später hinzu (2026-09-24) und wurden mit denselben
PostgreSQL-Werkzeugen außerhalb von Compose geprüft, an einer
Wiederherstellung, die gelingt, und an einer, die abgewiesen wird.

## Zurücksetzen

Ein Zurücksetzen löscht die Daten der Instanz: `docker compose down -v`
entfernt die Volumes des Stacks, das Datenbank-Volume
`portfolixir-postgres-data` mit allen Einträgen und das Logo-Volume
`portfolixir-logos`, und der nächste Start legt eine leere Datenbank an. Lege
vorher eine Sicherung an, wie unter „Sicherung anlegen“ oben, solange die
Instanz noch läuft:

```bash
umask 077
mkdir -p ~/portfolixir-backups
docker compose exec -T db \
  pg_dump -U portfolixir -d portfolixir_prod --format=custom \
  > ~/portfolixir-backups/portfolixir-$(date +%F).dump
docker compose exec -T app tar -C /var/lib/portfolixir/logos -cf - . \
  > ~/portfolixir-backups/portfolixir-logos-$(date +%F).tar
docker compose exec -T db \
  pg_restore --list < ~/portfolixir-backups/portfolixir-$(date +%F).dump \
  > /dev/null && echo "backup reads"
```

Erst wenn der letzte Befehl `backup reads` ausgegeben hat, zurücksetzen. Die
Sicherung ist danach die einzige Kopie der Daten, und „Wiederherstellen“ oben
spielt sie zurück:

```bash
docker compose down -v
docker compose up --build
```

## Upgrade

Sichere die Datenbank vor einem Upgrade: Migrationen sind additiv, und ein
Rollback über ein Release hinweg spielt diese Sicherung zurück.

Nachdem du eine neue Version des Repositorys geholt hast, hole die Images,
baue neu und starte:

```bash
docker compose pull db
PORTFOLIXIR_VERSION="$(git describe --tags --exact-match --match '[0-9][0-9][0-9][0-9].*' 2>/dev/null || git rev-parse --abbrev-ref HEAD)" \
PORTFOLIXIR_COMMIT="$(git rev-parse HEAD)" \
PORTFOLIXIR_BUILD_DATE="$(git log -1 --format=%cs)" \
docker compose build --pull
docker compose up -d
```

Die drei Variablen vor dem Build-Befehl sagen dem Image, aus welcher Version
es gebaut wird (FR-55): das Kalender-Tag, auf dem der Checkout genau steht,
sonst sein Branch, dazu der Commit und dessen Datum. Das Image sieht `.git`
nie, deshalb erreicht die Version es nur so. Die Instanz zeigt sie am Fuß des
Menüs, verlinkt auf die Versionshinweise oder auf den Commit, und nennt sie in
`GET /api/v1/version`. Ein Build ohne sie, etwa der erste
`docker compose up --build` unter „Start“, zeigt „unbekannt“: Die Instanz rät
nie. Aus dem Quellcode gestartet, liest die Anwendung den Checkout selbst.

Jedes Image, auf dem der Stack läuft, ist im Repository per Tag und Digest
gepinnt — die Erlang/OTP- und Debian-Basis-Images der Anwendung, die Node-Basis
des MCP-Begleiters und das Datenbank-Image —; eine Korrektur darin kommt also
mit der Version, die ihren Digest bewegt, und die Release-Notes sagen, wann ein
Upgrade eine solche Korrektur enthält. `docker compose pull db` und `--pull`
holen genau die Images, die die neue Version nennt.

Bei jedem Start vergleicht die Anwendung die gespeicherten Logos mit dem
Logo-Verzeichnis. Fehlt dort die Datei eines Logos, nach einem Upgrade über
den Umzug der Logos in das Volume `portfolixir-logos` hinweg oder mit einem
verlorenen oder nicht eingehängten Volume, markiert sie das Logo und hält jede
Markierung im Prüfprotokoll fest. Sonst ändert die Markierung nichts am Logo:
Sein Wertpapier zeigt seine Initiale oder Flagge statt eines kaputten Bildes
und zählt in der Übersicht und auf der Wertpapierseite als ohne Logo. Ein
gefundenes Logo wird erneut geholt, wenn das Laden im Hintergrund an ist
(`PORTFOLIXIR_BACKGROUND_FETCH`); ein manuelles bleibt gesperrt, die
Logo-Suche ersetzt es also nie, und es wartet darauf, dass du es erneut
hochlädst. Ein späterer Start, der die Datei wieder findet, nimmt die
Markierung weg. Fehlt das Logo-Verzeichnis oder ist es nicht lesbar, markiert
die Anwendung nichts und schreibt stattdessen eine Warnung ins Log; sonst
nennt das Log, wie viele Logos markiert wurden.

**Die Kurssynchronisierung hält bei einer manuellen Kursquelle an** (#1410,
ab dem Release mit Sprint 28). Ein Wertpapier mit der Kursquelle *Manuell*
oder *Keine* wird gar nicht mehr synchronisiert, ein stillgelegtes nicht mehr
vom sechsstündlichen Lauf und nicht mehr von *Kurse aktualisieren* in der
Werkzeugleiste (*Kurse aktualisieren* im Zeilenmenü holt ein stillgelegtes
weiterhin). Ein Wertpapier mit der Kursquelle *Manuell* — etwa eines aus
Portfolio Performance, wo seine Kursquelle *Manuell* war — das weiter
synchronisiert werden soll, braucht in seinen Stammdaten eine
synchronisierte Kursquelle (*Portfolio Performance* oder *CoinGecko*), oder
über die API `feed`; seine gespeicherten Kurse bleiben in beiden Fällen, wie
sie sind.

**Steuern sind nie negativ, auch in der Datenbank** (#1356, ab dem Release
mit Sprint 30). Das Upgrade fügt eine Datenbankprüfung hinzu, dass die Steuern
einer Buchung null oder mehr betragen, wie es jedes Formular, die API und der
Import bereits verlangen (eine erstattete Steuer ist eine eigene
Buchung *Steuererstattung*). Bevor es die Prüfung hinzufügt, sucht es nach
einer Buchung, deren Steuern schon negativ sind; kein Schreibweg der Anwendung
kann eine solche speichern, eine Instanz hält sie also nur, wenn etwas an ihr
vorbei geschrieben hat. Findet es eine, hält das Upgrade mit einem Fehler an,
der jede solche Buchung mit ihrer ID nennt, und ändert keine Zeile. Spiele die
vor dem Upgrade genommene Sicherung zurück, starte darauf das vorige Release,
setze die Steuern jeder genannten Buchung auf null oder auf ihren positiven
Betrag (und buche eine Erstattung als *Steuererstattung*) auf der
Buchungsseite oder mit `PATCH /api/v1/transactions/:id`, nimm eine neue
Sicherung und führe das Upgrade erneut aus.

**Ein SOLL-Plan hat eine Summe, und das Cash-Ziel ist ein Anteil am Ganzen**
(#1484, ab dem Release mit Sprint 37). Nichts Gespeichertes ändert sich, und
es gibt keine Migration: Die Zeilen eines Plans werden nach einer anderen
Regel gelesen (ADR-0040, Ergänzung vom 2026-12-05). Ausgelieferte Zahlen
ändern sich für drei Formen von Plänen, auf Vermögen, der Übersicht und den
Dashboards, über die API und in den MCP-Werkzeugen:

- **Eine leere Oberkategorie über Kategorien mit Ziel.** Eine Kategorie auf
  jeder Ebene ohne eigenes Gewicht zählt mit der Summe der Ziele ihrer
  Unterkategorien, wo sie als 0 zählte. Auf der obersten Ebene ändern sich
  die Summe des Plans (`top_level_target_sum`), sein Rest
  (`unallocated_remainder`), jede Abweichung und jeder Rebalancing-Hinweis
  unter einem solchen Plan. „Core 60 %, Satellite leer über 25 % und 15 %“,
  genau so gehalten, zeigt eine Summe von 100 % und keine Abweichung, wo es
  60 % mit Abweichungen von −40,0, −16,7 und −10,0 pp zeigte. Unterhalb der
  obersten Ebene bleibt die Summe des Plans, wie sie war, und die Kategorie
  selbst erhält ein Ziel, eine Abweichung und Rebalancing-Hinweise: Sie kann
  in „Abseits des Ziels“ der Übersicht erscheinen, und eine Drift-Regel auf
  ihr wird ausgewertet, wo sie kein Ziel zum Messen hatte.
- **Ein Plan unter 100 % mit Cash-Ziel.** Das Cash-Ziel wird nicht mehr
  hochgerechnet: Die Cash-Zeile weicht vom Ziel ab, wie es eingegeben ist,
  und jedes Kategorie- und Positionsziel wird als Ziel × (1 − Cash-Ziel) /
  (Summe − Cash-Ziel) verglichen, sodass die Kategorien mit Ziel füllen, was
  das Cash-Ziel übrig lässt. „Core 55 %, Cash 5 %“, gehalten 95 / 5, zeigt
  keine Abweichung, wo es +3,3 pp bei Core und −3,3 pp bei Cash zeigte.
- **Ein Cash-Ziel allein.** Die Cash-Zeile weicht vom Ziel ab, wie es
  eingegeben ist: 8 % gehalten gegen 5 % zeigt +3,0 pp, wo es −92,0 pp
  zeigte. In der Allokation gilt: `drift_basis` zeigt für einen solchen Plan
  `full_plan`, wo es `allocated_portion` zeigte, denn kein Kategorie- oder
  Positionsziel wird hochgerechnet.

Ein Plan, in dem keine Kategorie ohne eigenes Gewicht eine Unterkategorie
mit Ziel hat, liest sich wie zuvor, wo er 100 % ergibt und wo er unter 100 %
ohne Cash-Ziel liegt. Für einen Agenten erhält die Allokation
(`GET /api/v1/portfolios/:portfolio_id/allocation`,
`portfolixir.portfolios.allocation`) zwei Felder: `target_source` auf jeder
Kategoriezeile, das sagt, woher ihr Ziel kommt (`positions`, `own`,
`children` oder null), und `drift_target_weight` auf jeder Kategoriezeile,
der Cash-Zeile und jeder Position mit Ziel, das Ziel, gegen das ihre
Abweichung gemessen wurde. Auf der Zeile einer Kategorie, die über
Unterkategorien mit Ziel leer blieb, ist `target_weight` deren Summe, wo es
0 war, und `child_target_sum` zählt eine leere Unterkategorie über Enkeln mit
Ziel mit, wo es sie ausließ; `deep_target_sum` bleibt und ist
`top_level_target_sum` minus das Cash-Ziel. Die Positionsziele mit `min_drift=`
(`portfolixir.targets.list_positions`) liefern dasselbe `drift_target_weight`
neben dem `drift_weight` jeder Zeile. Die Regel-Befunde lesen diese
Abweichungen und
werden unter Version 6 neu berechnet (`policy_findings`), sodass eine
Drift-Regel unter einer der drei Formen mit dem Upgrade ihren Zustand ändern
kann.

**Eine Zeile ohne Ziel hat keine Abweichung, und ein Ziel von 0 % ist ein Ziel**
(#1518, #1519; ADR-0023, Ergänzung vom 2026-12-05; dasselbe Release). Eine
gehaltene Kategorie, die der Plan nicht nennt, und die Cash-Zeile ohne
gespeichertes Cash-Ziel wurden mit einem Ziel von 0 verglichen: Die Zeile
trug ihr ganzes Gewicht als Abweichung und jedes ihrer Wertpapiere den
Hinweis, alles zu verkaufen. Jetzt liefert die Allokation `has_target` auf
jeder Kategoriezeile und auf der Cash-Zeile, und wo es false ist, sind
`drift_weight` und `drift_value` null, und die Positionen der Zeile
tragen kein `rebalance_quantity` aus der Kategorie (eine Position mit eigenem
Ziel behält ihre Abweichung und ihren Hinweis). Ein Agent, der Abweichungen
über alle Zeilen summiert hat, liest null, wo er das Gewicht der Zeile las,
und `min_drift=` liefert eine solche Zeile nicht mehr. Ein als 0 %
eingegebenes Ziel ist ein Ziel: `has_target` ist true, und 8 % gehalten gegen
gespeicherte 0 % zeigt +8,0 pp auf Vermögen, in „Abseits des Ziels“ der
Übersicht und über die API, wo Vermögen einen Strich zeigte und die Übersicht
die Kategorie ausließ. Auf den Bildschirmen zeigt eine Zeile ohne Ziel einen
Strich für ihr Ziel und ihre Abweichung. Die Regel-Befunde antworten wie
zuvor.

**Das Cash-Ziel gehört der Ansicht, nicht einer Planversion** (#1531; ADR-0027,
Notiz vom 2026-12-05; dasselbe Release). Es ist einmal je Ansicht gespeichert
und gilt für jeden Baum und jede Planversion dieser Ansicht, so wie es immer
gesteuert hat. Nichts Gespeichertes ändert sich, und es gibt keine Migration.
Auf Klassifizierungen hat das Cash-Feld das Planformular verlassen: Die Zeile
„Cash-Ziel der Ansicht“ steht im Kopf des Abschnitts Soll-Plan mit eigenem
Knopf, mit Plan, ohne Plan und auf einer archivierten Version, und ein leeres
Feld löscht es. „Plan speichern“ schreibt es nicht mehr; die Tabelle des
Plans zeigt es als Zeile ohne Feld und zählt es in der Σ mit. „Plan löschen“
lässt das Cash-Ziel der Ansicht stehen, und es steuert weiter: Die Rückfrage
und der leere Zustand sagen das jetzt, wo sie „nur noch IST“ versprachen. Für
einen Agenten: Die Plan-Objekte von
`GET /api/v1/portfolios/:portfolio_id/plans` (`portfolixir.plans.list`) und
der Antworten auf Duplizieren, Aktivieren, Umbenennen und Löschen tragen kein
`cash_target_weight` mehr; es war auf jeder Version null. Das Cash-Ziel liest
`GET /api/v1/portfolios/:portfolio_id/cash_target`
(`portfolixir.portfolios.cash_target`), ein `PUT` mit `null` löscht es. Eine
Kopie eines Plans trägt kein Cash-Ziel. Die Zeile des Plan-Lesezugriffs, deren
`classification_id` `null` ist, ist der Speicherort des Cash-Ziels einer
Ansicht und keine Version: Die Endpunkte zum Duplizieren, Aktivieren,
Umbenennen und Löschen und ihre Werkzeuge antworten für ihre id jetzt mit
`404`, wo sie mit 200 oder 201 antworteten und ein Löschen oder eine
aktivierte Kopie das Cash-Ziel der Ansicht mitnahm.

**Das Speichern im Plan-Editor folgt festen Regeln**
(Issues #1520, #1521, #1533 und #1532; ADR-0030, Ergänzung vom 2026-12-05;
dasselbe Release). Keine
ausgelieferte Zahl ändert sich dadurch, wohl aber, was ein Klick speichert.
Ein leer gelassenes Kategoriefeld löscht jetzt sein gespeichertes Gewicht, wo
die Zeile stehen blieb. Eine Kategorie mit Positionszielen folgt deren Summe
nur, wenn das Speichern eine ihrer Positionen ändert; ein Speichern schreibt
also kein Gewicht mehr um, das die API daneben gespeichert hat, und ein
Speichern ohne Änderung schreibt nichts und antwortet „Keine Änderungen zu
speichern.“ „Aus anderer Ansicht übernehmen…“ über einem bestehenden Plan
ersetzt ihn, wo es die Zeilen beider Pläne zusammen speicherte, und sagt vor
dem Speichern, wie viele Zeilen gehen. Der Editor folgt dem Baum, wenn sich
darüber eine Kategorie oder eine Zuordnung ändert, und behält, was getippt
wurde. „Plan löschen“ löscht die Version auf dem Bildschirm und lehnt ab,
wenn diese Version inzwischen aktiviert oder archiviert wurde. Auf einem
vordefinierten Baum, dessen Seite keinen Plan-Editor hat, nennt der Hinweis
der Vermögensseite auf einen fehlenden Plan die API und den Agenten
(`portfolixir.targets.set`), statt dorthin zu verlinken.
`PUT /api/v1/portfolios/:portfolio_id/targets` ist unverändert: Es speichert
die Einträge, die es bekommt, und wendet keine dieser Regeln an.

**Das Band des nächsten Hochs eines Zyklus kann sich bewegen** (ADR-0060,
Ergänzung vom 2026-12-31). Sobald die gespeicherten Schlusskurse über den
letzten Tag des Bands des nächsten Tiefs hinausreichen, wird das Band des
nächsten Hochs auch vom bisher tiefsten Schlusskurs aus gelesen. Sein Fenster
und seine Preisspanne können also breiter sein als vor dem Upgrade, und ein
tieferer Schlusskurs bewegt sie erneut. Bis zum nächsten bestätigten Halving
ist es auf jeder Seite und in `GET /api/v1/securities/:security_id/cycles`
(`projection.next_top.provisional_anchor`) als vorläufig markiert.
Gespeichertes ändert sich nicht.

**Aus zwei Dashboard-Widgets wird eines** (ADR-0062, Ergänzung vom
2027-01-01). Eine Migration macht aus jedem gespeicherten „Crashes im
Vergleich“ und „Erholer nach Crashes“ ein „Dips im Vergleich“, am selben
Platz, in derselben Größe und mit derselben Ansicht; das zweite öffnet mit
„Erholt“. Jedes Dashboard, das sie ändert, bekommt einen Eintrag im
Audit-Journal, `dips_replace_crashes`. Zwei Dinge lesen sich danach anders:
Das Widget zählt auch die Rückgänge ab 5 %, bis du „Ab 10 %“ und „Ansicht
merken“ drückst, und ein früheres „Crashes im Vergleich“ folgt jetzt der
Ansicht des Dashboards, die es bisher überging. Ein Agent, der ein Layout mit
`crashes` oder `rebounders` schreibt, wird abgelehnt, und die Meldung nennt
`dips`. Zurück zum Release davor führt wie immer die Sicherung.

**Die Seiten Vermögen und Cashflow gibt es nicht mehr** (#1620, ab dem
Release mit Sprint 45). Dashboards zeigen alles, was dort stand, und ihre
Adressen führen dorthin, ein Lesezeichen funktioniert also weiter:
`/portfolio` öffnet Bestände, `/portfolio?tab=allocation` öffnet Allokation
& Ziele, und `/cashflow`, jeder seiner Tabs und `/income` öffnen Cashflow
oder dessen Abschnitt. Eine Ansicht, ein Zeitraum, ein Jahr und die
Benchmarks in einem Link gehen mit. Eine Spanne von Tagen (`from=`, `to=`)
und die Schalter eines Abschnitts (Reihe und Ebene des Diagramms, die
Klassifizierung, Baum oder Positionen) gehen nicht mit. Eine Spanne behältst
du als eigenen Zeitraum, die Schalter des Diagramms mit „Ansicht merken“;
die Klassifizierung und die Positionen wählst du bei jedem Öffnen neu. Das
Dashboard **Cashflow** kommt einmal ins Menü, beim ersten Start, nach den
übrigen Start-Dashboards. Deine gespeicherten Dashboards bleiben, wie sie
sind, und ein gelöschtes Start-Dashboard kommt nicht wieder: Seine Adresse
öffnet dann die Seite, die die Vorlage anbietet. Sonst ändert sich nichts
Gespeichertes, und die API liefert dieselben Zahlen.

**Die Kennzahlen-Zeile wird eine Form der Kennzahlen** (ADR-0062, dritte
Ergänzung vom 2027-01-01, ab dem Release mit Sprint 46). Eine Migration macht
aus jeder gespeicherten „Kennzahlen-Zeile“ „Kennzahlen“ in der Form „Eine
Zeile“, am selben Platz, in derselben Größe und mit derselben Ansicht und
demselben Zeitraum. Jedes Dashboard, das sie ändert, bekommt einen Eintrag im
Audit-Journal, `key_figures_replace_summary_line`. Dein Dashboard „Allokation &
Ziele“ sieht aus wie zuvor; das Menü ⋯ des Widgets bietet jetzt auch die ganze
Form an. Ein Agent, der ein Layout mit `summary_line` schreibt, wird abgelehnt,
und die Meldung nennt `wealth_key_figures` mit `settings.form` `line`. Zurück
zum Release davor führt wie immer die Sicherung.

Beim Upgrade von 0.15.x oder älter erreichen vier Änderungen des
Sicherheitsdurchgangs eine Instanz, die schon läuft. Prüfe sie vor dem `up`:

- **Die Adresse des Proxys.** `X-Forwarded-Proto` wird jetzt nur noch von
  Loopback und von den in `PORTFOLIXIR_TRUSTED_PROXIES` genannten Adressen
  geglaubt. Ein Reverse-Proxy, der den Container über die Docker-Bridge
  erreicht, wie es jeder Proxy über den veröffentlichten Port tut, ist keins
  von beidem, bis er genannt ist. Ohne ihn leitet `PHX_FORCE_SSL=true` jede
  Anfrage in einer Schleife um, und ohne `PHX_FORCE_SSL` verliert das
  Sitzungs-Cookie `Secure`, ohne dass etwas darauf hinweist. Nenne das
  Bridge-Gateway oder die eigene Adresse des Proxys im Netzwerk des Stacks vor
  dem Upgrade („Reverse-Proxy“ oben).
- **Eine Anmeldung.** Eine Sitzung ist jetzt an das UI-Passwort gebunden, und
  eine Sitzung aus einem früheren Release trägt keine Bindung; jeder Browser
  meldet sich nach dem Upgrade einmal neu an.
- **Die Untergrenze des MCP-Tokens.** Der Begleitdienst weist jetzt ein
  `PORTFOLIXIR_MCP_TOKEN` ab, das kürzer als 32 Bytes oder ein Platzhalter
  ist, wie die Anwendung ein solches API-Token schon abwies, und hält mit dem
  Namen der Variable an.
- **Die Untergrenze des geheimen Schlüssels.** Die Anwendung weist einen
  `SECRET_KEY_BASE` ab, der kürzer als 64 Bytes, ein Platzhalter oder ein in
  diesem Repository committeter Wert ist, und hält mit dem Namen der Variable
  an. Ein neuer `SECRET_KEY_BASE` beendet jede Sitzung.

Ersetze einen abgewiesenen Wert durch die Ausgabe von
`openssl rand -base64 48`, wie „Geheimnisse und Einstellungen“ oben
beschreibt.

Zwei Migrationen desselben Durchgangs prüfen die Daten, die eine Instanz schon
hält. Das Release migriert, bevor es startet; eine Migration, die anhält,
verhindert also den Start des neuen Release:

- **Eine Positionszeile je Wertpapier in einem Plan.** Ein Plan, der ein
  Wertpapier unter zwei Kategorien führt, hält das Upgrade mit einem Fehler
  an, der jeden Plan, jedes Wertpapier und jede `portfolio_targets`-Zeile
  nennt; welche Zeile bleibt, entscheidest du. Spiele die vor dem Upgrade
  genommene Sicherung zurück, starte darauf das vorige Release (seinen Tag
  auschecken, bauen, `up`), entferne in dessen Plan-Editor alle Zeilen jedes
  genannten Paars bis auf eine, nimm eine neue Sicherung und führe das Upgrade
  erneut aus. Wer vor dem Upgrade jeden Plan auf ein doppelt geführtes
  Wertpapier prüft, spart sich den Umweg.
- **Schreibweisen von Steuerpflichtigen und Banken.** Namen von Inhabern und
  Instituten, die mit einem geschützten Leerzeichen, einem unsichtbaren
  Zeichen oder einem zerlegten Buchstaben erfasst wurden, werden so
  gespeichert, wie ein neuer Schreibvorgang sie speichert, jede Änderung im
  Prüfprotokoll. Ein Name, der danach einem anderen Eintrag desselben
  Schlüssels gliche, bleibt, wie er war, und wird im Log genannt
  (`tax identity backfill`); das Upgrade läuft weiter, und du korrigierst oder
  entfernst einen der beiden Einträge auf der Steuerseite. Ebenso bleibt ein
  Name, der so gespeichert seine Spalte sprengen würde oder den die Datenbank
  nicht speichern will: Das Log nennt Tabelle und ID, und du korrigierst ihn
  dort.

## Abgeleitete Werte neu aufbauen

Teure Auswertungen (derzeit der tägliche Performance-Lauf) werden als
dauerhafte abgeleitete Werte gehalten (ADR-0039): reine, jederzeit neu
berechenbare Materialisierungen des Buchungsjournals, versioniert gegen jede
Schreiboperation. Sie lassen sich mit einem Befehl verwerfen und aus dem
Journal neu aufbauen; der Befehl meldet seine eigene Laufzeit:

```bash
mix portfolixir.derived.rebuild
# im Release-Container:
docker compose exec app bin/portfolixir eval "Portfolixir.Release.rebuild_derived()"
```

Der Release-Befehl läuft in einer zweiten VM im laufenden Container: Er
startet die Anwendung ohne ihren Web-Listener, ohne ihre geplanten Downloads
und ohne ihre Startschritte, verwirft die abgeleiteten Werte, berechnet sie
neu, gibt den Bericht aus und beendet sich, während die Instanz weiter
antwortet.

Das berührt nie Finanzdaten — das Journal wird gelesen, nie geschrieben. Es
ist der Wiederherstellungsschritt, falls ein abgeleiteter Wert je als veraltet
oder beschädigt gilt; im Normalbetrieb ist die Invalidierung automatisch.
Die Aktualität ist immer sichtbar: die Basiszeile des Performance-Charts und
jede Performance-Antwort von API und MCP tragen `as_of` und ein
`stale`-Kennzeichen.

### Aktualisierung im Hintergrund

Eine Schreiboperation markiert die betroffenen Zahlen nicht nur als veraltet —
sie plant ihre Neuberechnung. Kurz nach einer Buchung, einem Import oder
einer Kursaktualisierung werden die betroffenen Werte im Hintergrund neu
materialisiert, sodass die nächste geöffnete Seite eine Zahl zeigt statt eines
„wird berechnet“-Hinweises. Buchungen werden gesammelt und gemeinsam
abgearbeitet: ein großer Export kostet eine Aktualisierung, nicht eine je
Zeile.

Zwei Einstellungen steuern das, beide in `config/config.exs`:

| Einstellung | Standard | Wirkung |
|---|---|---|
| `quiet_ms` | `500` | Wie lange der Refresher auf das Ende des Schreibens wartet, bevor er neu berechnet. |
| `max_delay_ms` | `10_000` | Die längste Wartezeit, damit auch ein durchgehender Strom von Schreiboperationen abgearbeitet wird. |

Die Aktualisierung optimiert *wann* die Arbeit stattfindet, nie ob die Zahl
stimmt: ein veralteter Wert wird beim Lesen trotzdem neu berechnet, ein
langsamer, fehlschlagender oder abgeschalteter Refresher kostet also Latenz
und nie Aktualität.

## Separate MCP-Installation

Der MCP-Server wird in diesem Repository entwickelt, lässt sich aber getrennt
installieren und starten. `npm ci` installiert genau die Versionen aus
`package-lock.json`, und `--ignore-scripts` verhindert, dass beim Installieren
Skripte der Abhängigkeiten auf Ihrem Rechner laufen — dieselbe Installation,
die CI und das Image des Begleitdienstes ausführen:

```bash
npm ci --ignore-scripts --prefix mcp-server
npm run build --prefix mcp-server
```

Über stdio startet der MCP-Client den Begleitdienst, nicht eine Shell: Der
Client führt `node mcp-server/dist/index.js` mit der Adresse und dem Token der
API in seiner Umgebung aus. [Einen Agenten verbinden](integration/connect-an-agent.html)
gibt die Client-Konfiguration für jeden Transport.

## Versionen und Rollback

Jeder Merge, der ausgelieferten Code ändert, wird mit einer
Kalenderversion getaggt (`YYYY.M.N`, das `N`-te Release des Monats; bis
September 2026 lautete das Schema `X.Y.Z` und endet bei `0.14.0`) und
automatisch als GitHub-Release mit generierten Notizen und der ausgelieferten
API-Vertragsversion veröffentlicht. Ein
Release ist ein gemergter Stand, auf den sich eine selbst gehostete Instanz
festlegen oder zurücksetzen lässt (vor dem Bauen das Tag auschecken), plus
ein lesbares Änderungsprotokoll — nie ein installierbares Artefakt. Es
entsteht, sobald der Merge ankommt, während CI auf demselben Commit läuft,
nicht erst nach bestandener CI: Bevor du eine Instanz auf ein Release
festlegst oder zurücksetzt, prüfe, ob der CI-Lauf auf seinem Commit grün war
(die Prüfzeichen neben dem Commit auf GitHub). Migrationen sind additiv; beim Rollback über ein Release hinweg, das
Migrationen hinzugefügt hat, spielst du die vor diesem Upgrade angelegte
Datenbanksicherung zurück.

## Hinweise

- Dieses Setup nutzt die `docker-compose.yml` im Wurzelverzeichnis (ein
  Produktions-Release aus `Dockerfile.release`); `docker-compose.dev.yml` ist
  der Entwicklungs-Stack.
- Die Web-Oberfläche ist standardmäßig offen und wird mit einer Variablen
  (`PORTFOLIXIR_UI_PASSWORD`) gesperrt. Ein allein gestartetes Release bindet
  Loopback; in Compose hält die Port-Zuordnung es auf dem Loopback des Hosts
  („Erreichbarkeit“ oben). In beiden Fällen weist es fremde `Host`-Namen ab
  (ADR-0045).
- Der MCP-Begleitdienst kapselt die lokale JSON-API und greift nicht direkt
  auf die Datenbank zu.
- Das Release protokolliert auf der Stufe `info`: die Anfragezeilen, den
  Socket-Verbindungsaufbau jeder Live-Seite mit herausgefiltertem CSRF-Token,
  Warnungen und Fehler. Die Datenbankabfragen, die Parameter jeder Anfrage
  und jedes Seitenereignisses und die Sitzungsinhalte, die die Stufe `debug`
  schreibt, bleiben aus dem Log; eine Seite, die abstürzt, wird mit Grund,
  Stack und dem Namen des Ereignisses protokolliert, das sie gerade
  verarbeitete, ohne die Werte der letzten Nachricht, die Argumente, mit
  denen ihr Handler aufgerufen wurde, oder den Wert, an dem ein Abgleich
  scheiterte. Ein
  Steuerzeichen in einem Log-Eintrag wird
  als sichtbare Escape-Folge geschrieben (`\x1B` für ESC), sodass nichts, was
  eine Anfrage mitbringt, eine Log-Zeile fälschen oder das Terminal erreichen
  kann, das das Log liest. In Compose schreibt jeder Container über Dockers
  `local`-Log-Treiber, der je Container höchstens fünf Dateien zu 10 MB
  behält. Ein Release, das außerhalb von Compose läuft, schreibt sein Log auf
  die Standardausgabe; rotiere es dort, wo es aufbewahrt wird (journald oder
  eine Datei unter logrotate): ein Log ohne Rotation wächst mit jeder Anfrage.
- Jede Anfrage und jede offene Seite läuft in einem eigenen Prozess unter
  einer Heap-Grenze von 512 MiB, die die großen Binärdaten des Prozesses
  mitzählt, und ebenso jeder Task, dem eine Seite ihre Arbeit übergibt (die
  Performance-Berechnung, die Bewertungen, das Anwenden eines Imports, eine
  Kurssynchronisation): Eine Anfrage, die darüber wächst, scheitert allein
  und wird protokolliert, statt den Speicher der Maschine zu erschöpfen. Der
  Ladevorgang einer Seite, eine Kurssynchronisation und eine Logo-Suche
  laufen jeweils getrennt von der Seite: Wächst einer davon darüber,
  scheitert er allein, es wird protokolliert, und die Seite antwortet mit
  ihrem Fehlerhinweis. Die Hintergrundberechnungen laufen unter derselben
  Grenze, jede in einem eigenen Prozess: das Vorwärmen der Performance beim
  Start und nach jeder lokalen Mitternacht und die Aktualisierung nach einer
  Schreiboperation. Eine Berechnung, die darüber wächst, wird beendet und
  protokolliert, ihr Bereich wird übersprungen, und das nächste Lesen
  berechnet ihn. Auch der Abruf jedes Nachrichten-Feeds läuft unter der
  Grenze, in einem eigenen Task: Wächst einer darüber, wird er beendet, am
  Feed als `fetch_failed` vermerkt, und kein anderer Feed wird aufgehalten.
  Ebenso der tägliche Aufräumlauf der Nachrichten: Wächst er darüber, wird
  er beendet, protokolliert und eine Stunde später erneut gestartet.
  Die Performance-Berechnung hält rund 300 Bytes je
  gehaltenem Wertpapier und Tag, und gemessen erreicht eine Berechnung die
  Standardgrenze bei rund 600.000 gehaltenen Wertpapier-Tagen (etwa 160
  Wertpapiere, zehn Jahre lang mit Tageskursen gehalten); eine
  Beitragsauswertung berechnet nur ihr Zeitfenster. `max_heap_bytes` unter `Portfolixir.HeapCap` in
  `config/config.exs` ändert sie. Der Arbeitsspeicher-Cache abgeleiteter
  Kennzahlen hält sein eigenes Budget ein (5000 Einträge, 128 MiB).
- Das Release startet ohne Erlang-Distribution und öffnet deshalb keinen
  Listener zu den anderen Containern: `bin/portfolixir eval` funktioniert im
  Container, `remote` und `rpc` nicht.
- Dieses Setup konfiguriert keine Broker-Synchronisation, keine
  Bank-Synchronisation, keine Dokumentenaufnahme (über den Portfolio-
  Performance-CSV/JSON-Import hinaus), kein Trading, keine Zahlungen, keine
  Orders, kein Rebalancing und keine LLM-Funktionen.
- Die öffentliche Dokumentation wird mit GitHub Pages unter `portfolixir.app`
  veröffentlicht.
