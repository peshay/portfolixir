---
layout: docs
title: App handbook
description: "The Portfolixir app handbook: a look-up page per screen."
lang: en
lang_en: /product-documentation.html
lang_de: /de/product-documentation.html
---

# App handbook

The handbook has a page per screen of the app. Each page says what
the screen shows, what you can do there and how it calculates.
A link to a section of the former single page lands on its new page.

- [Overview and dashboards](/handbook/overview-and-dashboards.html)
- [Holdings, performance & cash flow](/handbook/wealth.html)
- [Securities and quotes](/handbook/securities.html)
- [Transactions and holdings](/handbook/transactions.html)
- [Accounts and depots](/handbook/accounts-and-depots.html)
- [Classifications and targets](/handbook/classifications-and-targets.html)
- [Tax](/handbook/tax.html)
- [Risk](/handbook/risk.html)
- [Predictions](/handbook/predictions.html)
- [News](/handbook/news.html)
- [Imports](/handbook/imports.html)
- [Exchange rates and valuation](/handbook/exchange-rates.html)
- [Using the interface](/handbook/interface.html)
- [Audit journal](/handbook/audit-journal.html)

## Overview

Portfolixir is a self-hosted, local-first Phoenix application for managing a
single portfolio workflow. It is intentionally narrow:

- Manual creation of securities, portfolio, accounts, and transactions.
- Bulk import of Portfolio Performance CSV/JSON v1 transaction exports through
  a preview-and-apply workflow.
- Holdings are derived from transaction history, with cost basis and unrealized
  profit/loss.
- Classification trees organise securities; per-category target weights drive a
  target/actual allocation breakdown with drift.
- Multi-currency portfolios are valued through stored exchange rates.
- Security prices are stored as quote history and shown in a security detail chart.
- Supported functions are available through the UI, JSON API, and MCP companion.
- No broker sync, bank sync, trading engine, payment flow, order flow, rebalancing,
  document ingestion, or AI-assisted behavior.

## Core Workflow

1. Create one or more securities with basic identifying data.
2. Create one cash account and one depot, and link them (no portfolio
   decision anywhere — see below).
3. Record manual buy and sell transactions with Decimal-based quantity and price values.
4. Optionally import a Portfolio Performance transaction export through
   Imports, review the preview, map missing accounts, then apply atomically
   (the internal Default portfolio a first import creates stays even when the
   import fails).
5. Open the holdings view to verify current position per security.
6. Record security quotes over time and keep history for reproducible charts.
7. Review current holdings and quote chart behavior directly in the app.

<script>
  // A section of the former single page has moved to its own page
  // (Sprint 36): an old link's #anchor goes on to where its text stands.
  (function () {
    var moved = {
  "a-negative-tax-inside-a-row": "/handbook/imports.html#a-negative-tax-inside-a-row",
  "a-quote-that-does-not-match-the-bookings-issue-1101": "/handbook/securities.html#a-quote-that-does-not-match-the-bookings-issue-1101",
  "accounts-and-depots": "/handbook/accounts-and-depots.html#accounts-and-depots",
  "asset-class-inference": "/handbook/securities.html#asset-class-inference",
  "audit-journal": "/handbook/audit-journal.html#audit-journal",
  "bonds-master-data-and-key-metrics-adr-0052": "/handbook/securities.html#bonds-master-data-and-key-metrics-adr-0052",
  "bookings-already-imported-with-a-different-amount": "/handbook/imports.html#bookings-already-imported-with-a-different-amount",
  "cash-and-cash-quote": "/handbook/exchange-rates.html#cash-and-cash-quote",
  "cash-flow": "/handbook/wealth.html#cash-flow",
  "classification-columns": "/handbook/securities.html#classification-columns",
  "classifications-targets-and-allocation": "/handbook/classifications-and-targets.html#classifications-targets-and-allocation",
  "contribution-by-position": "/handbook/wealth.html#contribution-by-position",
  "crashes": "/handbook/risk.html#crashes",
  "dates-tab-the-securitys-calendar-adr-0048": "/handbook/securities.html#dates-tab-the-securitys-calendar-adr-0048",
  "deep-linkable-filters": "/handbook/securities.html#deep-linkable-filters",
  "derived-metrics-on-the-chart-tab-issue-814s-sibling-adr-0047": "/handbook/securities.html#derived-metrics-on-the-chart-tab-issue-814s-sibling-adr-0047",
  "editing-a-target-plan-on-the-classifications-page": "/handbook/classifications-and-targets.html#editing-a-target-plan-on-the-classifications-page",
  "exchange-rates-and-valuation": "/handbook/exchange-rates.html#exchange-rates-and-valuation",
  "files-and-rows-the-preview-refuses": "/handbook/imports.html#files-and-rows-the-preview-refuses",
  "finding-and-fixing-unclassified-securities": "/handbook/securities.html#finding-and-fixing-unclassified-securities",
  "halving-cycles-on-the-chart-adr-0059-adr-0060": "/handbook/securities.html#halving-cycles-on-the-chart-adr-0059-adr-0060",
  "holdings-calculation": "/handbook/transactions.html#holdings-calculation",
  "identity-fields-that-freeze-adr-0050-11": "/handbook/securities.html#identity-fields-that-freeze-adr-0050-11",
  "imports": "/handbook/imports.html#imports",
  "income-dividends-and-interest": "/handbook/wealth.html#income-dividends-and-interest",
  "interface-behavior": "/handbook/interface.html#interface-behavior",
  "isin-changes-former-isin-aliases": "/handbook/securities.html#isin-changes-former-isin-aliases",
  "letter-spaced-names-from-portfolio-performance": "/handbook/securities.html#letter-spaced-names-from-portfolio-performance",
  "manual-transactions": "/handbook/transactions.html#manual-transactions",
  "merges-adr-0050-12": "/handbook/accounts-and-depots.html#merges-adr-0050-12",
  "merging-a-duplicate-security-adr-0050-9": "/handbook/securities.html#merging-a-duplicate-security-adr-0050-9",
  "news": "/handbook/news.html#news",
  "non-goals-today": "/features.html#non-goals-today",
  "notes-on-the-chart": "/handbook/news.html#notes-on-the-chart",
  "overview-page": "/handbook/overview-and-dashboards.html#overview-page",
  "performance-ttwror": "/handbook/wealth.html#performance-ttwror",
  "plan-versions-duplicate-draft-activate": "/handbook/classifications-and-targets.html#plan-versions-duplicate-draft-activate",
  "portfolio-records-compatibility": "/handbook/accounts-and-depots.html#portfolio-records-compatibility",
  "predictions-how-the-recorded-calls-have-scored": "/handbook/predictions.html#predictions-how-the-recorded-calls-have-scored",
  "predictions-tab-the-securitys-recorded-calls-adr-0055": "/handbook/securities.html#predictions-tab-the-securitys-recorded-calls-adr-0055",
  "privacy-mode": "/handbook/interface.html#privacy-mode",
  "product-modules": "/architecture.html#product-modules",
  "quote-history": "/handbook/securities.html#quote-history",
  "quotes-and-charts": "/handbook/securities.html#quotes-and-charts",
  "reading-the-history": "/handbook/transactions.html#reading-the-history",
  "releasing-manual-quotes-t-9": "/handbook/securities.html#releasing-manual-quotes-t-9",
  "rename-merge-and-delete-adr-0050-4-7-8-10": "/handbook/accounts-and-depots.html#rename-merge-and-delete-adr-0050-4-7-8-10",
  "research-tab-the-security-research-log": "/handbook/securities.html#research-tab-the-security-research-log",
  "risk-concentration-and-movement": "/handbook/risk.html#risk-concentration-and-movement",
  "running-a-labeller": "/handbook/news.html#running-a-labeller",
  "securities": "/handbook/securities.html#securities",
  "security-detail-chart": "/handbook/securities.html#security-detail-chart",
  "security-matching-and-the-mapping-step": "/handbook/imports.html#security-matching-and-the-mapping-step",
  "snapshots-what-if-i-had-kept-it": "/handbook/wealth.html#snapshots-what-if-i-had-kept-it",
  "tax-recorded-broker-statements": "/handbook/tax.html#tax-recorded-broker-statements",
  "the-news-page": "/handbook/news.html#the-news-page",
  "the-securitys-news-tab": "/handbook/news.html#the-securitys-news-tab",
  "the-value-chart-by-category": "/handbook/wealth.html#the-value-chart-by-category",
  "transactions-and-holdings": "/handbook/transactions.html#transactions-and-holdings",
  "transfers-in-a-portfolio-performance-csv": "/handbook/imports.html#transfers-in-a-portfolio-performance-csv",
  "wealth-page": "/handbook/wealth.html#holdings-and-allocation",
  "what-a-portfolio-performance-csv-requires": "/handbook/imports.html#what-a-portfolio-performance-csv-requires",
  "what-a-re-import-checks-first-adr-0050": "/handbook/imports.html#what-a-re-import-checks-first-adr-0050",
  "what-a-re-import-preserves": "/handbook/imports.html#what-a-re-import-preserves",
  "while-a-series-recomputes": "/handbook/wealth.html#while-a-series-recomputes"
};
    var anchor = decodeURIComponent(window.location.hash.slice(1));
    if (moved[anchor]) {
      window.location.replace(moved[anchor]);
    }
  })();
</script>
