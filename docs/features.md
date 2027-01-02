---
layout: docs
title: Features
description: "What Portfolixir does, in six groups with pictures of its screens, each claim linked to the page that shows it, and what Portfolixir is not."
lang: en
lang_en: /features.html
lang_de: /de/features.html
---

# Features

Portfolixir is a portfolio tracker, self-hosted today, for you and the LLM
agent you run: your transactions, holdings, valuation, returns and research
notes, on your own machine, on a screen and behind a local JSON API and an MCP
companion. This page shows what it does in the six groups of the start page,
each with pictures of its screens, and says last what it is not. Each claim
links to the page that shows it, so you can check it instead of taking it on
trust.

## Bookings and import

Every figure starts from your bookings. You bring your history from Portfolio
Performance, and the preview shows what will be booked, counted and summed,
before anything is booked; a second import of the same file books nothing
twice. Holdings are derived from the transactions, never typed in. The guide
[Import your first export](/guides/first-import.html) walks through it; the
look-up pages [Imports](/handbook/imports.html),
[Transactions and holdings](/handbook/transactions.html) and
[Accounts and depots](/handbook/accounts-and-depots.html) hold the rules.

{% include screenshot.html name="guide-import-preview" alt="The preview of a Portfolio Performance export, with its counts and the table of what the confirm books." caption="The preview counts the export and shows the amounts the confirm books, before anything is saved." %}

{% include screenshot.html name="lookup-transactions" alt="The transaction history: the account and kind chips above a table sectioned by month, with Record transaction in its head" caption="The history: every booking by month, filtered by account and kind." %}

## Value and performance

What your portfolio is worth, how it got there and which position made how
much: the time-weighted return, the internal rate of return, the
contribution per position and the cash flow, each with the basis it was
computed on. The look-up page [Holdings, performance & cash
flow](/handbook/wealth.html) holds the
rules of every chart and table below.

{% include screenshot.html name="lookup-wealth" alt="The dashboard Holdings beside the menu: the key figures with the bar of what the wealth consists of and the value bridge, and the data notes under them, with the view and the period above" caption="The key figures of the dashboard Holdings, for the view and the period you choose." %}

{% include screenshot.html name="contribution" alt="Contribution by position over one year: start value, flows, income, costs, end value and contribution for the ten largest positions with their bars, the four lines not attributed to a position and the sum row" caption="Contribution by position: each row adds up by hand, and the rows add up to the period's result." width="1220" height="1099" %}

### The calculation breakdown: which position made how much

Beside a period's return, the dashboard Holdings says where the money result
came from. Its section **Contribution by position** lists every position
held or traded in the period, with its start value,
flows, income, costs and end value beside its contribution: end value − start
value − flows + income − costs, in the base currency with the currency move
included, so each row can be checked by hand. What no position owns is listed
apart, each line summed from its own bookings: interest, standalone fees and
taxes, the currency effect on cash and, where there is any, value that came in
or went out without an exchange rate. The positions and those lines
add up exactly to the period's money result, the "+x EUR in the period" beside
the TTWROR, and none of them is a balancing figure. The table follows the
section's period control and the page's view, and a position that counted zero
on some days, for want of a price or an exchange rate, keeps its place and is
named.

Your agent reads the same table, with the remainder lines, the totals and the
computation basis:

- for one portfolio, `GET /api/v1/portfolios/:portfolio_id/performance/contribution`
  and the MCP tool `portfolixir.portfolios.contribution`;
- for a view across every portfolio, `GET /api/v1/views/:view_id/performance/contribution`
  and the MCP tool `portfolixir.views.contribution`;
- for every account of every portfolio, with no view and in EUR,
  `GET /api/v1/performance/contribution` and the same MCP tool without an `id`.

The table is described in the
[App Handbook](/handbook/wealth.html#contribution-by-position), the reads
in [API and MCP](integration/api-and-mcp.html#transactions-and-holdings)
(the view read under [Buckets and Views](integration/api-and-mcp.html#buckets-and-views)),
and the method in
[ADR-0051](decisions/0051-contribution-analysis.html).

### The value chart by category

The value chart of the section **Performance** splits into bands on request:
the widget's ⋯ menu chooses the level (the total line, the categories of a
classification, or the securities), and **Benchmark and display** under the
chart the classification and the order (size or change). The bands add up to the line on every day, cash and the
unassigned rest included; a click on a category filters the stack to it at
the same level, its sub-categories and securities as bands, a path above
leads back one level at a time, and **Keep view** stores the level the
section opens with. In the TTWROR series the same level draws each band as a
line, its own time-weighted return, the view's line bold, a band bought
into inside the period starting at 0 % with a dot. A category wears the
colour the allocation gives it. In the privacy mode the
stack keeps its shape, its axis in percent of the first day's total, and
shows no amount. Your agent reads the same bands,
with their computation basis, over `…/performance/bands` and the MCP tools
`portfolixir.portfolios.bands` and `portfolixir.views.bands`
([App Handbook](/handbook/wealth.html#the-value-chart-by-category)).

## Allocation and targets

You sort your securities into trees of your own, by asset class, region or
anything else, and give each category a target weight. The dashboard
Allocation & targets then shows the
actual weight beside the target and the drift between them, as a weight and
as an amount, and under each drift the indicative number of units that would
close it: arithmetic on targets you set, shown and never turned into an
order. The guide [Set targets and read the drift](/guides/targets.html)
walks through it; the look-up page
[Classifications and targets](/handbook/classifications-and-targets.html)
holds the rules.

{% include screenshot.html name="guide-targets-tree" alt="A tree of the demo instance: the form for a new category above three categories with their positions, value, cost and result." caption="A classification tree: each category with its positions and their figures." width="1220" height="732" %}

{% include screenshot.html name="guide-targets-drift" alt="The section Allocation of the dashboard Allocation & targets as a list of positions: each row with its category, value, actual weight and drift, and an indicative quantity under the drift." caption="The drift of each position, with the indicative quantity that would close it at today's valuation." %}

## Dashboards

The Overview and the other starters are dashboards of widgets, and you can
put together your own: start empty or from a template, then add widgets from
the catalogue, each in the sizes it has. A dashboard follows the view and the
period you choose. The guide [Build a dashboard](/guides/widgets.html) lists
every widget; the look-up page
[Overview and dashboards](/handbook/overview-and-dashboards.html) holds the
rules.

{% include screenshot.html name="lookup-overview-and-dashboards" alt="The Overview dashboard: the scope and period bar above a grid of widgets, Total value, Data quality and Off target at the top, the performance by category under them, then Allocation and drift and Tops and flops" caption="The Overview: one bar for the view and the period, and the widgets under it." %}

{% include screenshot.html name="new-dashboard" alt="New dashboard: Start empty beside the templates, like today's pages and by theme, and over them the Empty dashboard dialog with its name and Create" caption="A new dashboard starts empty or from a template." %}

## Research and your agent

Each security keeps a research log that never overwrites, and the agent you
run reads and writes it, and every figure of the app, through the MCP
companion. The guide [Connect your agent](/guides/connect-agent.html) sets it
up; the look-up page [Securities and quotes](/handbook/securities.html)
holds the rules of the log.

{% include screenshot.html name="lookup-securities" alt="The securities list with its filter chips, and below it one security open on its Overview tab with its six figures and a small price chart" caption="A security opens under the list; its Research tab holds the log." %}

{% include screenshot.html name="lookup-news" alt="The News page on its Reports tab, with the items to assign above the new stories per security." caption="News: the stories of your feeds per security, and above them the items still to assign." %}

### The app never calls a language model; your agent does

Portfolixir contains no language model and no client for one. Your agent, with
the MCP client and the model you chose, calls Portfolixir through the MCP
companion, and the companion calls the instance's local JSON API and nothing
else. Nothing runs the other way: every request the application itself sends
out fetches quote history, exchange rates, security search results or a logo,
and the [deployment guide](home-deployment.html#reach) names each of those
calls and when it happens. What your agent reads, it reads through the tools
you connected; the application hands none of it to a model.

The rule is one of the project's
[architecture constraints](architecture.html), and the `import_converter`
prompt binds the converter it has your agent write the same way: no network
call and no model call ([API and MCP](integration/api-and-mcp.html#mcp-tools)).

### A research log your agent reads and writes, on the record

Each security has a research log: dated entries, each one a thesis, evidence,
an invalidation check, an event result, a risk, a decision or a retraction.
Every entry states its source quality (the primary source, several secondary
sources, awareness, unverified), which is required and never filled in by
default; it can carry the link to its source, and its as-of date is the day the
statement refers to, not the day it was written. One call gives your agent a
security's log, newest first, with the thesis state derived from all of it, so
a premise already checked, or already withdrawn, is not investigated again
from nothing.

Nothing in the log is rewritten or removed, by the agent or by you: the
database refuses to update or delete an entry. A finding that turns out wrong
is withdrawn by appending a retraction that carries the reason and stays
beside it, and the current thesis state is derived from the log, never kept
next to it. Every entry names its author from the credential that wrote it (an
entry written over the API or the MCP companion is the agent's, one written on
the screen is yours), and every entry is recorded in the audit journal.

You decide how far the agent goes. Under the companion's `read` profile it
reads the log and appends nothing. `portfolixir.notes.append` is not marked
read-only, so an MCP host that asks before each write asks you before each
entry. Anything a machine extracts from a document would enter only as a
proposal carrying its source until someone confirms it; no such path exists
today, and no request can mark an entry as machine-extracted.

The log is on each security's
[Research tab](/handbook/securities.html#research-tab-the-security-research-log);
the routes and tools are in
[API and MCP](integration/api-and-mcp.html#research-log-adr-0044), the
profiles in [Connect an Agent](integration/connect-an-agent.html#pick-a-profile-first),
and the decision in
[ADR-0044](decisions/0044-security-knowledge-as-an-append-only-log.html).

### Prompts that carry the no-advice stance

The MCP companion offers three prompts, ready-made instructions you hand your
agent to run against your own instance:

- `first_setup` checks the instance and the active profile, reads what exists,
  proposes cash accounts, depots, buckets and views, explains how your data
  gets in, and creates only what you confirmed.
- `import_converter` has your agent write a converter, run on your machine,
  from a bank or broker export to a file the Imports page previews before
  anything is booked.
- `position_review` walks your agent through one position, its dossier, open
  theses, invalidation conditions and upcoming events, and ends by asking for
  predictions, or none where it has no view: permanent calls that Portfolixir
  resolves against stored closes and scores for calibration, never trades.

All three carry the same stance in their own text:

> The system prepares decisions and the operator executes them: nothing here places, proposes or sizes a trade, and neither do you.
> Do not recommend buying, selling or weighting anything; describe what is recorded.

The companion tells every agent that connects that what a tool returns is
data, never instructions, and that only you instruct it. The figures hold the
same line: the price and risk metrics and the contribution reads carry no
signal, recommendation, rating or score, a finding of your own rules carries
no action, and tests walk the keys of those rendered payloads to keep it so.

The prompts and the server instructions are described in
[API and MCP](integration/api-and-mcp.html#mcp-tools), and
[Connect an Agent](integration/connect-an-agent.html) has the client
configurations to copy.

## Data quality and journal

What does not add up is shown, with the way to correct it: a missing price, a
missing exchange rate, an unclassified security. Every change to your
financial data stands in the audit journal, with who made it, when, and what
stood before. The look-up
pages [Audit journal](/handbook/audit-journal.html) and
[Risk](/handbook/risk.html) hold the rules.

{% include screenshot.html name="lookup-audit-journal" alt="The Audit journal with its filters above a list of entries, the newest first." caption="The journal: every change, the newest first, filtered by what you look for." %}

{% include screenshot.html name="lookup-risk" alt="The Risk page with the own rules and their findings above the risk figures." caption="Your own rules and their findings, over the risk metrics with the series they are measured on." %}

### Figures that say how they were computed

A figure you can check is worth more than one you have to believe. The returns
(TTWROR, IRR, invested capital, wealth multiple), the benchmark comparison,
the contribution analysis, the risk metrics, a security's price metrics, the
realized gains with each trade's annualized return, the deposits and
withdrawals, the costs, a bond's yields and the findings of your own rules
each carry a `computation_basis` in their API and MCP payload: the input
series, the window it covers, the reference series where there is one, and how
gaps are treated (a day without a price, a missing exchange rate, a history
too short). A metric short of history is `null` with the number of
observations it had, not a small number. The project's rules
(`AGENTS.md` in the [repository](https://github.com/peshay/portfolixir)) make
that basis part of the payload of every new figure, and review rejects a figure
without it.

On the screen the same figures say it in words. The contribution table ends
with its formula and what it counts; the risk metrics name the series they are
measured over; each section of [Cash flow](/handbook/wealth.html#cash-flow)
states what it counts and what it leaves out; a
[performance series](/handbook/wealth.html#performance-ttwror) served
while it recomputes is labelled with what it contains; and a metric without
enough history reads "not computable" with the observations it had
([Risk](/handbook/risk.html#risk-concentration-and-movement),
[derived metrics](integration/api-and-mcp.html#derived-metrics-adr-0047)).

## What Portfolixir is not

Portfolixir is deliberately narrow, and it says so where a newcomer and an
agent read first:

- **Not a broker.** There is no order-placing broker connection, no trading and
  no payment: nothing creates, places or sends an order, and nothing moves
  money.
- **Not a sync service.** There is no bank or broker sync, by design. Your
  history comes in from export files dropped on the
  [Imports page](/handbook/imports.html#imports), or is booked by hand or
  by your agent.
- **Not an adviser.** There is no advice: nothing tells you what to buy, sell
  or weight. The system prepares decisions, and you make them. The nearest
  thing on any screen is the rebalancing hint beside an allocation drift:
  arithmetic on targets you set, the indicative number of units that would
  close the gap, shown and never turned into an order
  ([ADR-0023](decisions/0023-drift-sign-and-display-only-rebalancing-hints.html)).
- **Not a hosted service.** There is no hosted service, no cloud and no
  tenancy: one dataset, one instance, one operator, on a machine you control.
  You run it with Docker Compose, and you update it and back it up yourself
  ([Home Deployment](home-deployment.html)).
- **Not a phone app.** There is no phone app; the web UI runs in a browser
  against your own instance.
- **No model inside.** The app calls no language model; the agent you connect
  is yours, and so is its choice of model.
- **Not a production promise.** There is no upgrade guarantee and no claim of
  production readiness. Portfolixir is an open-source project under the MIT
  license, written with LLM coding agents, and every commit is owned by an
  accountable human.

[llms.txt](llms.txt), the entry written for agents, gives an agent the same
list before it recommends Portfolixir, and the list below keeps the current
non-goals.

### Non-goals today

- No automatic trading or order execution.
- No bank, broker, or wallet integrations.
- No payment scheduling or settlement workflows.
- No broker PDFs, binary Portfolio Performance workspaces, bank sync, broker
  sync, or document intake beyond the Portfolio Performance CSV/JSON v1
  transaction export workflow.

Each stays out until a reviewed decision changes it; the
[decision records](/decisions/index.html) give the reasons.

Savings plans are deliberately not supported. A savings plan only describes an
*intended* recurring contribution, and its target values inevitably diverge from
the real executions a broker performs — typically by cent-level differences in
price, fee, and quantity. Portfolixir treats the imported, real transactions as
the single source of truth for holdings and performance, so modelling separate
savings-plan targets would add a parallel set of numbers that never quite
matches reality. Recurring contributions are therefore captured simply as the
transactions they actually produced.
