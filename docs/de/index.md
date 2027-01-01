---
layout: docs
shell: home
title: Dein Depot, nachvollziehbar
description: Portfolixir rechnet jeden Wert deines Depots aus deinen eigenen Buchungen nach, am Bildschirm für dich und über eine Schnittstelle für deinen KI-Agenten.
lang: de
lang_en: /index.html
lang_de: /de/index.html
---

<section class="home-hero">
  <div>
    <h1>Dein Depot, nachvollziehbar. Für dich und deinen Agenten.</h1>
    <p>Portfolixir rechnet jeden Wert aus deinen Buchungen nach: Bestand, Rendite, Aufteilung und Ziele. Du siehst es am Bildschirm, dein KI-Agent liest dieselben Zahlen über eine Schnittstelle. Du betreibst es selbst, und deine Daten bleiben bei dir.</p>
    <div class="home-cta">
      <a class="is-primary" href="{{ '/de/guides/install.html' | relative_url }}">In 10 Minuten loslegen</a>
      <a class="is-secondary" href="{{ '/de/features.html' | relative_url }}">Funktionen ansehen</a>
    </div>
  </div>
  <div class="home-shot">
    {% include screenshot.html name="dashboard" alt="Die Übersicht mit ihren Widgets" width="1440" height="2160" %}
  </div>
</section>

<h2 class="home-section-title">Was Portfolixir kann</h2>

<div class="home-groups">
  <article class="home-group">
    {% include screenshot.html name="guide-import-preview" alt="" %}
    <div class="home-group-body">
      <h3>Buchungen und Import</h3>
      <p>Bring deine Historie aus Portfolio Performance mit. Die Vorschau zeigt, was gebucht wird, bevor etwas gebucht wird.</p>
      <a href="{{ '/de/handbook/imports.html' | relative_url }}">Zum Import →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-wealth" alt="" %}
    <div class="home-group-body">
      <h3>Wert und Rendite</h3>
      <p>Zeitgewichtete Rendite, interner Zinsfuß, Beitrag je Position und Cashflow, jede Zahl mit ihrer Rechengrundlage.</p>
      <a href="{{ '/de/handbook/wealth.html' | relative_url }}">Zur Performance →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-classifications-and-targets" alt="" %}
    <div class="home-group-body">
      <h3>Aufteilung und Ziele</h3>
      <p>Ordne Wertpapiere in eigene Bäume, setze Zielgewichte und lies die Abweichung, ohne dass Portfolixir dir rät.</p>
      <a href="{{ '/de/handbook/classifications-and-targets.html' | relative_url }}">Zu den Zielen →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="widgets" alt="" width="1440" height="2371" %}
    <div class="home-group-body">
      <h3>Dashboards</h3>
      <p>Stell dir eigene Übersichten aus Widgets zusammen, oder nimm eine der Vorlagen.</p>
      <a href="{{ '/de/handbook/overview-and-dashboards.html' | relative_url }}">Zu den Dashboards →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-securities" alt="" %}
    <div class="home-group-body">
      <h3>Recherche und dein Agent</h3>
      <p>Ein Recherche-Log je Wertpapier, das nichts überschreibt, und eine Anbindung für deinen eigenen KI-Agenten.</p>
      <a href="{{ '/de/guides/connect-agent.html' | relative_url }}">Agent verbinden →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-audit-journal" alt="" %}
    <div class="home-group-body">
      <h3>Datenqualität und Journal</h3>
      <p>Was nicht stimmt, steht da, mit dem Weg zur Korrektur. Jede Änderung an deinen Buchungen steht im Journal.</p>
      <a href="{{ '/de/handbook/audit-journal.html' | relative_url }}">Zum Journal →</a>
    </div>
  </article>
</div>

<p class="home-not"><strong>Was Portfolixir nicht ist:</strong> kein Broker und kein Handel; es platziert keine Order und bewegt kein Geld. Es gibt keine Anlageberatung und betreibt kein eigenes Sprachmodell. Es bereitet Entscheidungen vor, treffen tust du sie. <a href="{{ '/de/features.html#was-portfolixir-nicht-ist' | relative_url }}">Mehr dazu →</a></p>
