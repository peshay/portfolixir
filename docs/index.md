---
layout: docs
shell: home
title: Your portfolio, reproducible
description: Portfolixir recomputes every figure of your portfolio from your own bookings, on a screen for you and through an interface for your AI agent.
lang: en
lang_en: /index.html
lang_de: /de/index.html
---

<section class="home-hero">
  <div>
    <h1>Your portfolio, reproducible. For you and your agent.</h1>
    <p>Portfolixir recomputes every figure from your bookings: holdings, returns, allocation and targets. You see it on a screen, and your AI agent reads the same figures through an interface. You run it yourself, and your data stays with you.</p>
    <div class="home-cta">
      <a class="is-primary" href="{{ '/guides/install.html' | relative_url }}">Get started in 10 minutes</a>
      <a class="is-secondary" href="{{ '/features.html' | relative_url }}">See the features</a>
    </div>
  </div>
  <div class="home-shot">
    {% include screenshot.html name="dashboard" alt="The overview with its widgets" width="1440" height="2160" %}
  </div>
</section>

<h2 class="home-section-title">What Portfolixir can do</h2>

<div class="home-groups">
  <article class="home-group">
    {% include screenshot.html name="guide-import-preview" alt="" %}
    <div class="home-group-body">
      <h3>Bookings and import</h3>
      <p>Bring your history from Portfolio Performance. The preview shows what will be booked before anything is booked.</p>
      <a href="{{ '/handbook/imports.html' | relative_url }}">To imports →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-wealth" alt="" %}
    <div class="home-group-body">
      <h3>Value and performance</h3>
      <p>Time-weighted return, internal rate of return, contribution per position and cash flow, every figure with the basis it was computed on.</p>
      <a href="{{ '/handbook/wealth.html' | relative_url }}">To performance →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-classifications-and-targets" alt="" %}
    <div class="home-group-body">
      <h3>Allocation and targets</h3>
      <p>Sort your securities into your own trees, set target weights and read the drift, without Portfolixir telling you what to do.</p>
      <a href="{{ '/handbook/classifications-and-targets.html' | relative_url }}">To targets →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="widgets" alt="" width="1440" height="1771" %}
    <div class="home-group-body">
      <h3>Dashboards</h3>
      <p>Put together your own overviews from widgets, or take one of the starters.</p>
      <a href="{{ '/handbook/overview-and-dashboards.html' | relative_url }}">To dashboards →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-securities" alt="" %}
    <div class="home-group-body">
      <h3>Research and your agent</h3>
      <p>A research log per security that never overwrites, and a connection for your own AI agent.</p>
      <a href="{{ '/guides/connect-agent.html' | relative_url }}">Connect your agent →</a>
    </div>
  </article>
  <article class="home-group">
    {% include screenshot.html name="lookup-audit-journal" alt="" %}
    <div class="home-group-body">
      <h3>Data quality and journal</h3>
      <p>What does not add up is shown, with the way to correct it. Every change to your bookings stands in the journal.</p>
      <a href="{{ '/handbook/audit-journal.html' | relative_url }}">To the journal →</a>
    </div>
  </article>
</div>

<p class="home-not"><strong>What Portfolixir is not:</strong> no broker and no trading; it places no order and moves no money. It gives no investment advice and runs no language model of its own. It prepares decisions, and you make them. <a href="{{ '/features.html#what-portfolixir-is-not' | relative_url }}">More about it →</a></p>
