---
layout: docs
title: Tax
description: "Look-up page of the Portfolixir handbook: Tax."
lang: en
lang_en: /handbook/tax.html
lang_de: /de/handbook/tax.html
kind: lookup
order: 15
---

## What you see here

The **Tax** page holds the tax section of your bank's annual
statement — the loss pots and the allowance order — and reads off it the
**tax-free trim budget**: how much realised equity gain is still free of
capital-gains tax at that bank. The figures are copied from the statement,
never worked out from your transactions; the statement stays the authority,
and none of this is tax advice.

The dashboard **Taxes**, in the menu under Dashboards, shows the budget
and the recorded statements as two widgets, each with its own taxpayer
and tax year. This page stays as the home of the forms: a widget's link
opens it with the form ready to fill in.

At the top you choose the taxpayer and the tax year. The budget is a meter
with the remaining amount, its as-of date and the banks it covers, and its
composition beside it; a note says when it is stale or incomplete. Below it
are the recorded statements, each check finding on its row, and the forms to
record a statement or an allowance order.

{% include screenshot.html name="lookup-tax" alt="The Tax page with the trim-budget meter for one taxpayer and year above the list of recorded statements." caption="The remaining amount is the meter's value; its as-of date and the banks it covers are on its basis line." %}

## What you can do

- [Record the tax section of a broker statement](#tax-recorded-broker-statements)
- [Record an allowance order for a bank](#tax-recorded-broker-statements)
- [Read the trim budget of one taxpayer and year](#tax-recorded-broker-statements)
- [Check a statement's figures against its own arithmetic](#tax-recorded-broker-statements)
- [Correct or delete a recorded statement](#tax-recorded-broker-statements)
- [Read the budget on the dashboard Taxes and open a form from it](#the-dashboard-taxes-and-a-forms-address)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Tax (recorded broker statements)

The page **Tax** records the tax block of a broker statement
— the `Verlustverrechnungstöpfe` / `Freistellungsauftrag` section of an annual
`Steuerreport` or `Erträgnisaufstellung` — and reads the **tax-free trim
budget** off it: how much realised equity gain is still free of
Kapitalertragsteuer at that institution.

**These numbers are recorded, never derived.** Portfolixir cannot compute the
German tax pots from the ledger, and does not try — but not for the obvious
reason. Portfolixir *does* match lots **FIFO**, the method German
capital-gains taxation mandates: the [trade
list](/integration/api-and-mcp.html) reports which stock each sale consumed and
at what cost. (Holdings valuation separately uses a running average, because
"what did my position cost on average" is a different question; ADR-0004 /
ADR-0011.)

What FIFO yields is a **gross gain** — and a gross gain is not a tax pot.
Four things stand between them, and none is in the transaction data:
Teilfreistellung (the partial exemption by fund type), Vorabpauschale, the
chronological order in which the allowance was consumed across *all* income at
that bank, and certified loss carry-forward from years before the first
recorded booking. On top of that, the pots are kept by the bank per
**tax-reporting institution**, and Portfolixir models depots, not institutions.
A derived pot would therefore be wrong, and invisibly so — so the statement is
transcribed instead. **The recorded statement remains the authority, and none
of this is tax advice.**

What is recorded, per institution, taxpayer, tax year and statement date: the
taxable investment income, the allowance granted and used, the equity and other
loss pots, the certified loss carry-forward, the foreign-withholding pot and
the amount credited, and the withheld Kapitalertragsteuer, Solidaritätszuschlag
and Kirchensteuer.

**Enter every amount without its sign.** A loss pot is stored as the *volume of
loss available for offsetting*, not as the negative number the statement
prints. A negative input is rejected with a message saying so rather than
silently flipped — silent sign normalisation is how a transcription error
becomes a permanently wrong number. The statement list then renders the pots
with the statement's printed sign, so a recorded row stays visually comparable
to the paper.

**The page is a budget dashboard plus a check list.** Taxpayer and tax
year are segmented controls (the scope is in the URL, `?holder=…&year=…`).
A taxpayer or institution is one identity however it was typed: the name
is stored composed, without invisible characters and with single spaces,
and matched without regard to case, so "Anna Muster" and "ANNA MUSTER" are
one entry in the taxpayer control with one budget, and a bank recorded as
"Bank Eins" and as "bank eins" is one institution in it (E25 S6). Names
recorded before that rule are stored the same way by the upgrade, each
change in the audit journal; a name that would then equal another record
of the same key is left as it was and named in the upgrade's log, for you
to correct or remove one of the two on this page. The budget renders as a
meter: the remaining amount as the value, the allowance utilisation as a
fill level with no threshold colouring, the as-of date and the covered
institutions on the basis line, and the composition — equity loss pot,
general loss pot ("Loss pot, other"), remaining allowance, the statutory
ceiling — beside it with an ⓘ for why both pots count and for the
recorded-not-derived rule. A stale or incomplete budget is a data note
beside the meter with its remedy inside ("Record a new statement"). The
recorded statements are a list: each institution with its two loss pots,
the withholding tax, the allowance used and the statement's date; on a
phone the institution and its loss pot for equities. Press an institution
and its other figures, its own budget, the tax year and the source open
under it, with the menu that holds "Correct" and "Delete". Each
consistency finding is a data note under its statement, open or not, with
the check control inside. Both entry forms open from a disclosure and are
closed by default; the sign convention is field help on the amount inputs,
and the configured Freistellungsaufträge sit behind a disclosure that
states their purpose. What your agent wrote with its token is marked with
the word "Agent" (K12): a statement it recorded reads "recorded · Agent"
instead of "recorded manually", one you recorded and it corrected last
reads "recorded manually · corrected · Agent", an allowance order it put
carries "· Agent", and the basis line names "(Agent)" after each
institution whose counted statement is the agent's. Your own entries carry
no word.

**The trim budget** is the equity loss pot plus the general loss pot plus the
remaining allowance (`granted − used`). With 1,000 of allowance left, 0 in the
equity pot and 300 in the general pot it is 1,300. The general pot counts
because section 20(6) EStG restricts only losses from shares: they offset
nothing but gains from shares, while a loss from a fund or a bond offsets a
gain from shares too (ADR-0031, amendment of 2026-12-24). This rule was read
in commentaries and has not been confirmed by a tax adviser.

The trim budget is always shown **with its as-of date** and warns **stale**
only when the staleness is substantiated: when tax-relevant bookings dated
after the statement consume pots or allowance, or when the statement is more
than 90 days old. The badge names its reason — a quiet ledger keeps an older
statement usable instead of permanently flagged. Across institutions it rolls
up per taxpayer and year — always naming which institutions it covers, quoting
the as-of of its **oldest** component, and marking itself **incomplete** when
an institution has a configured Freistellungsauftrag but no recorded statement
for the year. It is a **decision input, never an instruction**: Portfolixir
does not place, store or transmit orders.

**Self-checking transcription.** Withholding follows the closed formula of
§ 32d Abs. 1 EStG, so a recorded statement can check its own arithmetic. Two
contradictions **block the save**: allowance used above allowance granted, and
church tax withheld while the church-tax rate is zero. Everything else is an
**advisory** that never blocks anything — the withheld tax, surcharge and
church tax reconstructed from the statement, year-to-date figures that fall
between two statements of the same year, a recorded allowance that disagrees
with the configured Freistellungsauftrag, and configured orders exceeding the
year's statutory ceiling. An advisory names the two numbers and the gap; it
never proposes a "corrected" value. A tolerance band of `max(1.00, 0.05 %)`
absorbs the cents that legitimately accumulate from per-settlement rounding.

**Configuration behind it.** The statutory rates and Sparer-Pauschbetrag
ceilings are **year-scoped data**, seeded for 2009–2026 — the allowance changed
from 801/1.602 € to 1.000/2.000 € in 2023, so an older statement is checked
against the law that actually applied to it. A year with no data is reported as
missing rather than approximated from a neighbouring year. The personal
situation is an **effective-dated profile** per taxpayer: church-tax liability (defaulting
to *not liable*; a liable profile names its rate) and single or joint assessment.
A snapshot freezes the church-tax rate in force at its statement date, so editing
the profile later changes future entries and never rewrites a recorded one. A
rate recorded over the API or MCP is kept as sent, a rate of 0 included, so a
statement that prints no church tax is not given the profile's rate, and church
tax withheld beside a rate of 0 is refused.

Everything on this page is available over the
[API and MCP](/integration/api-and-mcp.html).

### The dashboard Taxes, and a form's address

The starter dashboard **Taxes** (`taxes`) is the way in from the menu
(Sprint 42), and this page's first line leads back to it. While no booking
is recorded a dashboard shows only the first steps, which name this page.
The first start of the release stores it once, after
"Risk" in the menu's Dashboards group, journaled; deleted, it is not
stored again. It holds two widgets, each a "Row" drawn with this page's
own code, so their figures are this page's: **Tax-free trim budget**
(`tax_budget`, the read `GET /api/v1/tax/trim_budget`) and **Recorded
statements** (`tax_statements`, `GET /api/v1/tax/statement_snapshots`).
They can stand on any dashboard (see the [widget
catalogue](/guides/widgets.html#tax-free-trim-budget)).

- **Each widget has its own taxpayer and tax year**, two segmented
  controls in its head, as at the top of this page. They open where this
  page opens without an address — the first taxpayer with a recorded
  statement, or "Owner" without one, and last year, the year a bank's
  statement covers once it is issued — and a choice is kept while the
  dashboard is open, for that widget alone, never stored and not in the
  dashboard's address. The footer names the year and the taxpayer ("Tax
  year 2025 · Owner"). The widgets take no period and no view: a tax year
  is the year of a statement, not the top bar's period, which would open
  them on a year with no statement yet.
- **A dashboard holds no form**, so this page stays: it records,
  corrects and deletes a statement, stores and deletes an allowance
  order and lists the stored orders. `/tax` and `/tax?holder=…&year=…`
  open it as before.
- **Its address opens a form**: `/tax?form=statement` opens "Record a
  statement" and `/tax?form=order` opens "Record an allowance order",
  each for the `holder` and `year` the address names, with the form's
  first field brought into view below the top bar and focused. Opening
  writes nothing; any other value of `form` opens the page as it is. A
  save leaves the address for the scope's without `form`, replacing it
  in the browser's history, so back leads where the link was followed
  from, not to the empty form again. The allowance-order form names the taxpayer and the tax year it stores the
  order under in a line above its fields ("For Owner · tax year 2025"),
  in the window with the first field, since on a phone the switch above
  lies out of it.
- **The widgets' links use it**: "Record a statement →" and "Record an
  allowance order →" under the head of "Recorded statements", and "Record
  a new statement →" in the budget's stale note, open the form for the
  widget's taxpayer and year; "Edit statements →" in its footer opens this
  page for them, where a statement is corrected or deleted from the menu
  in its opened entry. On the dashboard a check finding is its words; its
  control is this page's.
