---
layout: docs
title: Installieren und das erste Mal öffnen
description: Portfolixir zu Hause mit Docker Compose installieren, dich anmelden und dich auf dem ersten Bildschirm zurechtfinden.
lang: de
lang_en: /guides/install.html
lang_de: /de/guides/install.html
kind: guide
---

Diese Anleitung ist für dich, wenn du Portfolixir auf deinem eigenen Rechner
betreiben willst und es noch nie eingerichtet hast. Sie nimmt den kürzesten
Weg: Docker Compose auf einem Rechner, erreichbar nur von diesem Rechner aus.
Am Ende bist du angemeldet und siehst den leeren Überblick, bereit für deinen
ersten Import.

## Was du brauchst

- **Einen Rechner mit Docker Engine 28.3.3 oder neuer, mit Docker Compose.**
  Auf einer älteren Engine halten die Port-Freigaben nicht, die Portfolixir
  auf diesem Rechner halten; warum, steht in den
  [Voraussetzungen](/de/home-deployment.html#voraussetzungen) der
  Heiminstallation.
- **Git und OpenSSL** auf der Kommandozeile: Git holt die Dateien, OpenSSL
  erzeugt die Passwörter.
- **Etwas Zeit für den ersten Start.** Der erste Build lädt die Basis-Images
  und Pakete aus dem Internet. Hinter einem Proxy liest du zuerst die
  [Voraussetzungen](/de/home-deployment.html#voraussetzungen): Dort steht,
  wie du den Proxy an den Build weitergibst.

Portfoliodaten brauchst du noch nicht. Alles, was du in dieser Anleitung
siehst, stammt aus einer leeren Instanz.

## So geht's

1. **Hol dir die Dateien.** Klone das Repository und wechsle in seinen
   Ordner:

   ```bash
   git clone https://github.com/peshay/portfolixir.git
   cd portfolixir
   ```

   Jeder Befehl unten läuft in diesem Ordner.
2. **Leg die Einstellungsdatei an.** Portfolixir liest seine Geheimnisse aus
   einer Datei namens `.env`. Leg sie aus dem mitgelieferten Beispiel an, so,
   dass nur du sie lesen kannst:

   ```bash
   install -m 600 .env.example .env
   ```

   Die Datei enthält Passwörter und Tokens. Committe sie nie und gib sie
   nicht weiter.
3. **Setz die Passwörter in `.env`.** Öffne `.env` in einem Texteditor und
   gib jedem dieser fünf Einträge einen eigenen Wert. Führe den Befehl neben
   dem Eintrag aus und füge ein, was er ausgibt:

   | Eintrag | Befehl | Wofür |
   |---|---|---|
   | `SECRET_KEY_BASE` | `openssl rand -base64 48` | signiert dein Anmelde-Cookie |
   | `POSTGRES_PASSWORD` | `openssl rand -hex 32` | das Passwort der Datenbank |
   | `PORTFOLIXIR_API_TOKEN` | `openssl rand -base64 48` | das Token der JSON-API, das der Begleitdienst deines Agenten nutzt |
   | `PORTFOLIXIR_MCP_TOKEN` | `openssl rand -base64 48` | das Token, das ein MCP-Client dem Begleitdienst zeigt |
   | `PORTFOLIXIR_UI_PASSWORD` | `openssl rand -base64 24` | das Passwort der Weboberfläche |

   Das Datenbankpasswort nutzt mit Absicht `-hex`: Es landet in einer
   Verbindungszeichenkette, die manche Zeichen der anderen Form zerbrechen
   würden. Willst du für `PORTFOLIXIR_UI_PASSWORD` lieber eine eigene
   Passphrase tippen, mach sie mindestens 12 Zeichen lang und setz sie in
   einfache Anführungszeichen, etwa
   `PORTFOLIXIR_UI_PASSWORD='meine lange Passphrase'`. Ohne sie liest
   Compose ein Dollarzeichen darin als Variable. So eine Passphrase darf
   kein einfaches Anführungszeichen enthalten und nicht auf einen Backslash
   enden. Alle anderen Einträge in `.env` lässt du vorerst, wie sie sind.
4. **Starte Portfolixir.** Bau und starte den Stack im Hintergrund:

   ```bash
   docker compose up --build -d
   ```

   Der erste Start baut das Release, richtet die Datenbank ein und startet
   drei Dienste: die Datenbank, die Anwendung und den MCP-Begleitdienst für
   deinen Agenten. Der Befehl kehrt zurück, sobald der Stack läuft. Fehlt
   ein Geheimnis oder ist es zu kurz, startet der Stack nicht und nennt es;
   korrigiere den Eintrag in `.env` und führe den Befehl noch einmal aus.
5. **Öffne die Adresse.** Öffne in einem Browser auf demselben Rechner
   `http://127.0.0.1:4000`. Portfolixir antwortet nur auf diesem Rechner:
   Andere Geräte in deinem Netz erreichen es nicht. Der Begleitdienst für
   deinen Agenten lauscht daneben unter `http://127.0.0.1:4001/mcp`; diese
   Adresse brauchst du, wenn du [den Agenten
   verbindest](/de/guides/connect-agent.html).
6. **Melde dich mit dem Passwort der Weboberfläche an.** Die Anmeldung
   fragt nur nach einem Passwort, einen Benutzernamen gibt es nicht. Tippe
   den Wert von `PORTFOLIXIR_UI_PASSWORD` in „Passwort“ und wähle
   „Anmelden“. Die zwei Buchstaben unter dem Knopf schalten die Sprache
   zwischen Englisch und Deutsch um.

   {% include screenshot.html name="guide-install-login" alt="Die Anmeldung von Portfolixir: ein Passwortfeld, der Knopf zum Anmelden und die Sprachumschaltung." caption="Die Anmeldung fragt nach dem Passwort aus .env, nach sonst nichts." %}

   Ein falsches Passwort wird mit einem kurzen Hinweis abgelehnt, und nach
   mehreren Fehlversuchen bittet dich die Seite, ein paar Sekunden zu
   warten, bevor du es noch einmal versuchst. Eine Anmeldung gilt 30 Tage
   und verlängert sich jedes Mal, wenn du eine Seite lädst.
7. **Schau dich auf dem ersten Bildschirm um.** Nach der Anmeldung landest
   du im „Überblick“, einem Dashboard. Auf einer leeren Instanz zeigen
   seine vier Karten, „Wertpapiere“, „Verrechnungskonten“, „Depots“ und
   „Transaktionen“, alle 0. Die Seitenleiste links hat drei Gruppen:

   - „Dashboards“: der „Überblick“ und die anderen vorbereiteten
     Dashboards, etwa „Bestände“ und „Allokation & Ziele“, und
     „Neues Dashboard“ für ein eigenes.
   - „Entdecken“: „Vermögen“ mit Wert, Performance und Allokation,
     „Wertpapiere“, „Nachrichten“ und „Alle Widgets“.
   - „Pflege“: „Transaktionen“, wo der Import wohnt, „Konten & Depots“,
     „Ansichten“, „Klassifizierungen“ und das „Audit-Journal“, das jede
     Änderung festhält.

   Auf dem Handy wird die Seitenleiste zu einer Leiste am unteren Rand:
   „Dashboards“, „Wertpapiere“, „Nachrichten“ und „Mehr“, das die übrigen
   Seiten öffnet, darunter die Gruppe „Pflege“.

   „Abmelden“ steht am Fuß der Seitenleiste. Die Knöpfe oben rechts
   verbergen jeden Betrag (praktisch, wenn dir jemand über die Schulter
   schaut), wählen ein helles oder dunkles Design, eine Akzentfarbe und die
   Sprache.

   {% include screenshot.html name="guide-install-first" alt="Der leere Überblick nach der ersten Anmeldung: vier Karten mit 0 und die Seitenleiste mit ihren drei Gruppen." caption="Der erste Bildschirm: ein leerer Überblick. Der Import füllt ihn." %}
{: .doc-steps}

{% include callout.html text="Bleibt `PORTFOLIXIR_UI_PASSWORD` leer, ist die Weboberfläche für jeden offen, der sie erreicht, ganz ohne Anmeldung. Lass es gesetzt. Änderst du es später, endet jede Anmeldung mit dem alten Passwort." %}

## Wenn etwas nicht passt

- **Der Stack startet nicht.** Die Anwendung verweigert den Start mit einem
  Token unter 32 Bytes, mit einem Wert, der noch `replace-with-…` aus dem
  Beispiel lautet, oder mit einem leeren oder kurzen Datenbankpasswort. Lies
  den Grund mit `docker compose logs app`, korrigiere den Eintrag in `.env`
  und starte neu mit `docker compose up -d`.
- **Der erste Build scheitert beim Herunterladen.** Dein Netz braucht
  vermutlich einen Proxy. Die
  [Voraussetzungen](/de/home-deployment.html#voraussetzungen) zeigen, wie du
  ihn an den Build gibst, auch für einen Proxy, der TLS aufbricht.
- **Der Browser erreicht `http://127.0.0.1:4000` nicht.** Nimm einen
  Browser auf demselben Rechner: Die Adresse ist die des Rechners selbst.
  Willst du Portfolixir von einem anderen Gerät erreichen, stell einen
  Reverse-Proxy davor, wie es unter
  [Reverse-Proxy](/de/home-deployment.html#reverse-proxy) steht, statt den
  Port zu öffnen.
- **Die Anmeldung erscheint nie, und der Überblick öffnet sich sofort.**
  `PORTFOLIXIR_UI_PASSWORD` ist leer. Setz es in `.env` und erzeuge die
  Anwendung neu mit `docker compose up -d`.
- **Du willst es anhalten.** `docker compose down` hält Portfolixir an und
  behält deine Daten in ihren Volumes; `docker compose up -d` startet es
  wieder. Häng kein `-v` an, wenn du es nicht so meinst:
  `docker compose down -v` löscht die Datenbank mit jedem Datensatz.
- **Du kannst auf diesem Rechner kein Docker betreiben.** Der Abschnitt
  [Run from source](https://github.com/peshay/portfolixir#run-from-source)
  der README (auf Englisch) startet Portfolixir mit Elixir und einem
  PostgreSQL, das du selbst betreibst, ohne Compose. Es ist ein
  Entwicklungsserver, kein Release; das Passwort und den Token, die diese
  Anleitung in die `.env` schreibt, exportierst du dort in der Shell.

Die [Heiminstallation](/de/home-deployment.html) bleibt das vollständige
Nachschlagewerk für alles, was diese Anleitung auslässt: jede Einstellung
von `.env` unter [Geheimnisse und
Einstellungen](/de/home-deployment.html#geheimnisse-und-einstellungen), die
[Datenbankrollen](/de/home-deployment.html#datenbankrollen-empfohlen-für-eine-neue-installation)
für eine neue Installation, [Sicherung und
Wiederherstellung](/de/home-deployment.html#sicherung-und-wiederherstellung)
und das [Upgrade](/de/home-deployment.html#upgrade).

## Was danach kommt

- [Den ersten Export importieren](/de/guides/first-import.html) bringt
  deine Buchungen aus Portfolio Performance herein, damit sich der
  Überblick füllt.
- [Den Agenten verbinden](/de/guides/connect-agent.html) nutzt die beiden
  Tokens, die du eben gesetzt hast, damit dein Agent dieselben Daten sieht
  wie du.
- Bevor du echte Daten in Portfolixir hältst, richte die
  [Sicherung](/de/home-deployment.html#sicherung-und-wiederherstellung) ein.
