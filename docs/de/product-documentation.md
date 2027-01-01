---
layout: docs
title: App-Handbuch
description: "Das Portfolixir-Handbuch: eine Nachschlage-Seite je Bildschirm."
lang: de
lang_en: /product-documentation.html
lang_de: /de/product-documentation.html
---

# App-Handbuch

Das Handbuch hat eine Seite je Bildschirm der App. Jede Seite sagt,
was der Bildschirm zeigt, was du dort tun kannst und wie er rechnet.
Ein Link auf einen Abschnitt der früheren einen Seite landet auf seiner
neuen Seite.

- [Übersicht und Dashboards](/de/handbook/overview-and-dashboards.html)
- [Bestände, Performance & Cashflow](/de/handbook/wealth.html)
- [Wertpapiere und Kurse](/de/handbook/securities.html)
- [Transaktionen und Bestände](/de/handbook/transactions.html)
- [Konten und Depots](/de/handbook/accounts-and-depots.html)
- [Klassifizierungen und Ziele](/de/handbook/classifications-and-targets.html)
- [Steuern](/de/handbook/tax.html)
- [Risiko](/de/handbook/risk.html)
- [Prognosen](/de/handbook/predictions.html)
- [Nachrichten](/de/handbook/news.html)
- [Importe](/de/handbook/imports.html)
- [Wechselkurse und Bewertung](/de/handbook/exchange-rates.html)
- [Bedienung](/de/handbook/interface.html)
- [Audit-Journal](/de/handbook/audit-journal.html)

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

<script>
  // A section of the former single page has moved to its own page
  // (Sprint 36): an old link's #anchor goes on to where its text stands.
  (function () {
    var moved = {
  "abgeleitete-kennzahlen-im-chart-tab-adr-0047": "/de/handbook/securities.html#abgeleitete-kennzahlen-im-chart-tab-adr-0047",
  "anleihen-stammdaten-und-kennzahlen-adr-0052": "/de/handbook/securities.html#anleihen-stammdaten-und-kennzahlen-adr-0052",
  "audit-journal": "/de/handbook/audit-journal.html#audit-journal",
  "beitrag-je-position": "/de/handbook/wealth.html#beitrag-je-position",
  "bereits-importiert-mit-anderem-betrag": "/de/handbook/imports.html#bereits-importiert-mit-anderem-betrag",
  "bestandsberechnung": "/de/handbook/transactions.html#bestandsberechnung",
  "buchstaben-getrennte-namen-aus-portfolio-performance": "/de/handbook/securities.html#buchstaben-getrennte-namen-aus-portfolio-performance",
  "cash-und-cash-quote": "/de/handbook/exchange-rates.html#cash-und-cash-quote",
  "cashflow": "/de/handbook/wealth.html#cashflow",
  "crashes": "/de/handbook/risk.html#crashes",
  "das-wertdiagramm-nach-kategorien": "/de/handbook/wealth.html#das-wertdiagramm-nach-kategorien",
  "dateien-und-zeilen-die-die-vorschau-ablehnt": "/de/handbook/imports.html#dateien-und-zeilen-die-die-vorschau-ablehnt",
  "der-reiter-nachrichten-des-wertpapiers": "/de/handbook/news.html#der-reiter-nachrichten-des-wertpapiers",
  "die-historie-lesen": "/de/handbook/transactions.html#die-historie-lesen",
  "die-seite-nachrichten": "/de/handbook/news.html#die-seite-nachrichten",
  "ein-doppeltes-wertpapier-zusammenführen-adr-0050-9": "/de/handbook/securities.html#ein-doppeltes-wertpapier-zusammenführen-adr-0050-9",
  "ein-kurs-der-nicht-zu-den-buchungen-passt-issue-1101": "/de/handbook/securities.html#ein-kurs-der-nicht-zu-den-buchungen-passt-issue-1101",
  "eine-negative-steuer-in-einer-zeile": "/de/handbook/imports.html#eine-negative-steuer-in-einer-zeile",
  "einen-labeller-betreiben": "/de/handbook/news.html#einen-labeller-betreiben",
  "einen-soll-plan-auf-der-klassifizierungsseite-bearbeiten": "/de/handbook/classifications-and-targets.html#einen-soll-plan-auf-der-klassifizierungsseite-bearbeiten",
  "halving-zyklen-im-chart-adr-0059-adr-0060": "/de/handbook/securities.html#halving-zyklen-im-chart-adr-0059-adr-0060",
  "heutige-nicht-ziele": "/de/features.html#heutige-nicht-ziele",
  "identitätsfelder-die-einfrieren-adr-0050-11": "/de/handbook/securities.html#identitätsfelder-die-einfrieren-adr-0050-11",
  "imports": "/de/handbook/imports.html#importe",
  "income-dividenden-und-zinsen": "/de/handbook/wealth.html#income-dividenden-und-zinsen",
  "inferenz-der-anlageklasse": "/de/handbook/securities.html#inferenz-der-anlageklasse",
  "isin-wechsel-früher-isin-aliasse": "/de/handbook/securities.html#isin-wechsel-früher-isin-aliasse",
  "klassifikations-spalten": "/de/handbook/securities.html#klassifikations-spalten",
  "klassifizierungen-ziele-und-allokation": "/de/handbook/classifications-and-targets.html#klassifizierungen-ziele-und-allokation",
  "konten-und-depots": "/de/handbook/accounts-and-depots.html#konten-und-depots",
  "kurse-und-charts": "/de/handbook/securities.html#kurse-und-charts",
  "kurshistorie": "/de/handbook/securities.html#kurshistorie",
  "manuelle-kurse-freigeben-t-9": "/de/handbook/securities.html#manuelle-kurse-freigeben-t-9",
  "manuelle-transaktionen": "/de/handbook/transactions.html#manuelle-transaktionen",
  "nachrichten": "/de/handbook/news.html#nachrichten",
  "nicht-klassifizierte-wertpapiere-finden-und-korrigieren": "/de/handbook/securities.html#nicht-klassifizierte-wertpapiere-finden-und-korrigieren",
  "notizen-im-diagramm": "/de/handbook/news.html#notizen-im-diagramm",
  "performance-ttwror": "/de/handbook/wealth.html#performance-ttwror",
  "plan-versionen-duplizieren-entwurf-aktivieren": "/de/handbook/classifications-and-targets.html#plan-versionen-duplizieren-entwurf-aktivieren",
  "portfoliodatensätze-kompatibilität": "/de/handbook/accounts-and-depots.html#portfoliodatensätze-kompatibilität",
  "privatsphäre-modus": "/de/handbook/interface.html#privatsphäre-modus",
  "produktmodule": "/architecture.html#product-modules",
  "prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben": "/de/handbook/predictions.html#prognosen-wie-die-festgehaltenen-aussagen-getroffen-haben",
  "risiko-konzentration-und-schwankung": "/de/handbook/risk.html#risiko-konzentration-und-schwankung",
  "snapshots-was-wäre-wenn-ich-es-behalten-hätte": "/de/handbook/wealth.html#snapshots-was-wäre-wenn-ich-es-behalten-hätte",
  "steuern-erfasste-bankabrechnungen": "/de/handbook/tax.html#steuern-erfasste-bankabrechnungen",
  "tab-prognosen-die-festgehaltenen-aussagen-zum-wertpapier-adr-0055": "/de/handbook/securities.html#tab-prognosen-die-festgehaltenen-aussagen-zum-wertpapier-adr-0055",
  "tab-research-das-research-log-des-wertpapiers": "/de/handbook/securities.html#tab-research-das-research-log-des-wertpapiers",
  "tab-termine-der-kalender-des-wertpapiers-adr-0048": "/de/handbook/securities.html#tab-termine-der-kalender-des-wertpapiers-adr-0048",
  "transaktionen-und-bestände": "/de/handbook/transactions.html#transaktionen-und-bestände",
  "umbenennen-zusammenführen-und-löschen-adr-0050-4-7-8-10": "/de/handbook/accounts-and-depots.html#umbenennen-zusammenführen-und-löschen-adr-0050-4-7-8-10",
  "umbuchungen-in-einer-portfolio-performance-csv": "/de/handbook/imports.html#umbuchungen-in-einer-portfolio-performance-csv",
  "verhalten-der-oberfläche": "/de/handbook/interface.html#verhalten-der-oberfläche",
  "verlinkbare-filter": "/de/handbook/securities.html#verlinkbare-filter",
  "vermögens-seite": "/de/handbook/wealth.html#bestände-und-allokation",
  "was-ein-erneuter-import-bewahrt": "/de/handbook/imports.html#was-ein-erneuter-import-bewahrt",
  "was-ein-erneuter-import-zuerst-prüft-adr-0050": "/de/handbook/imports.html#was-ein-erneuter-import-zuerst-prüft-adr-0050",
  "was-eine-portfolio-performance-csv-voraussetzt": "/de/handbook/imports.html#was-eine-portfolio-performance-csv-voraussetzt",
  "wechselkurse-und-bewertung": "/de/handbook/exchange-rates.html#wechselkurse-und-bewertung",
  "wertpapier-detailchart": "/de/handbook/securities.html#wertpapier-detailchart",
  "wertpapier-matching-und-der-zuordnungsschritt": "/de/handbook/imports.html#wertpapier-matching-und-der-zuordnungsschritt",
  "wertpapiere": "/de/handbook/securities.html#wertpapiere",
  "während-eine-kurve-neu-berechnet-wird": "/de/handbook/wealth.html#während-eine-kurve-neu-berechnet-wird",
  "zusammenführungen-adr-0050-12": "/de/handbook/accounts-and-depots.html#zusammenführungen-adr-0050-12",
  "übersichts-seite": "/de/handbook/overview-and-dashboards.html#übersichts-seite"
};
    var anchor = decodeURIComponent(window.location.hash.slice(1));
    if (moved[anchor]) {
      window.location.replace(moved[anchor]);
    }
  })();
</script>
