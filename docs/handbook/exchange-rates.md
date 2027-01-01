---
layout: docs
title: Exchange rates and valuation
description: "Look-up page of the Portfolixir handbook: Exchange rates and valuation."
lang: en
lang_en: /handbook/exchange-rates.html
lang_de: /de/handbook/exchange-rates.html
kind: lookup
order: 8
---

## What you see here

Exchange rates and valuation explains how the values on the dashboards, Securities and Accounts & depots come about; what is stored of each currency, and the buttons that fetch more, stand on Accounts & depots, under Exchange rates. Each position is valued at its newest price, a stored close or your own last buy or sell, and converted into the portfolio's base currency at rates stored against the euro; the rates for an imported history arrive by themselves in the background. A price older than the data-quality threshold reads "stale" with its date. A position with no price, or with no exchange rate, is named as not valued instead of counting as zero. Cash is part of the portfolio: the total cash, the total including cash and the cash quote, cash as a share of the whole. An outside account's balance is set directly with Set balance, and its liquidity role decides whether it counts as deployable cash.

{% include screenshot.html name="lookup-exchange-rates" alt="The data notes of the dashboard Holdings: the positions and the cash accounts with no exchange rate, each with its amount in its own currency, and Fetch exchange rates" caption="What no stored exchange rate values is left out of the totals and named here." %}

## What you can do

- [Bring a position without an exchange rate into the totals](/handbook/accounts-and-depots.html#exchange-rates-1620)
- [Load the historical rates for an imported history](/handbook/accounts-and-depots.html#exchange-rates-1620)
- [Find the positions whose price is stale](#exchange-rates-and-valuation)
- [Set an outside account's balance from your banking app](#cash-and-cash-quote)
- [Choose whether an account counts as free cash, credit line or reserve](#cash-and-cash-quote)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Exchange Rates and Valuation

Portfolios can hold securities and cash in several currencies. Exchange rates are
stored against a EUR hub (with European Central Bank sync), and other pairs are
triangulated through it. The live portfolio valuation converts each position's
market value and each cash balance into the portfolio base currency.

**The historical rates arrive by themselves** (issue #1120). The scheduled
sync fetches the day's rates only. When a booking, a cash account or a
held security in another currency is dated before that currency's earliest
stored rate — typically a history imported from Portfolio Performance,
including a dollar share bought from a euro account — the instance
fetches the ECB's historical series by itself, once, in the background:
after it starts (right after the day's rates) and after an import. Nothing
has to be pressed, and the import does not wait for it. Once it has run, the
history is valued from its first day, and nothing is left out of the return
until a first rate comes (see *Performance (TTWROR)*). It cannot when there is
no network, when background fetches are
off (`PORTFOLIXIR_BACKGROUND_FETCH=off`), for a currency the ECB does not
publish, or for a booking before 1999, where the ECB's series begins. Such a
balance then counts zero until its currency's first rate and is named under
the contribution table (see *Contribution by position*). A currency the ECB
does not publish, and a booking before 1999, are fetched for once; the
instance does not try again on every start. Without a network it tries
again at the next start or import. By hand, **Fetch historical rates** in the
section [Exchange rates](/handbook/accounts-and-depots.html#exchange-rates-1620)
of Accounts & depots, or `scope=history` on the exchange-rate sync endpoint and
MCP tool, fetches the same series.

**A first import's trades get their settlement legs from the same run**
(issue #1196, ADR-0015). An import stores the two legs of a dollar share
bought from a euro account (800.00 EUR and 1,000.00 USD at 1 EUR = 1.25 USD,
rate 0.800000) only when the rate for its date is already stored; on a fresh
instance it is not yet. Once the history backfill, by itself or by hand, has
stored rates, the same run derives the legs of every buy and sell booked in
its account's currency with none of them stored. The trade amount is read
off the cash the booking moved (for a buy, that cash less its fees and
taxes; for a sale, plus them), or is quantity × price where no cash amount
is recorded, and is converted at the stored rate of its date: exactly what
the import stores when the rate is there. Each derived booking is journaled
under the system actor `settlement_backfill`. A booking that already
carries a leg, or is priced in a third currency, is not touched, and
neither is one that gains a leg or is deleted while the run works; a
booking whose date still has no rate keeps none and is counted. Two cases
keep a trade without its legs until the next backfill by hand or the task:
an import applied while the backfill is storing its rates, and rates that
arrive through the daily sync, which derives no legs. A booking the ledger
refuses stops the derivation; the rates stay stored. After the automatic
run has stopped, it does not try again by itself (its currencies count as
fetched), so the rest is derived by a backfill by hand or by
`mix portfolixir.backfill_settlement_legs`. Such a trade then reads
unavailable, never wrong.

Every held position is valued at its **price on today**, the one rule the
performance chart also reads for each day (ADR-0010, amendment of
2026-12-03; issue #1508): the **newest observation** dated up to today wins
— a stored close, an own buy or sell at its price **in any portfolio**, or a
delivery booked at a price where nothing priced the security before it —
and on one day a close wins over a booking's price. A buy or an inbound
delivery booked at 0 — a free allotment, a spin-off — is no price, as a close
of 0 is none: the position keeps its close, or stays unvalued without one. A
sale or an outbound delivery at 0, a write-off, still prices what is left. A
buy or sell is a price
observation, exactly how Portfolio Performance seeds prices from bookings,
so a freshly imported portfolio is not valued at zero while quotes are still
being fetched, and a position bought or sold after its last close is valued
at that trade's price until the next close. The bookings are deliberately
those of every portfolio: the portfolio totals and the security detail
resolve prices with the same semantics, so the two screens can never
disagree about whether a price exists. Because the valuation and the
performance chart read the same rule, the total of **Key figures** and the
chart's value for today agree. Positions priced by a booking carry
`price_source: "trade"`
in the API and are counted in `trade_priced_count`; the section **Data
notes** flags them as a hint and the security detail states the price it is
valued at.

A quoted position whose feed has stopped is the quieter case: its last close
keeps valuing it as if it were today's. Every position therefore carries the
date its price is from (`price_date` in the API), the valuation counts the
held positions whose quote is older than the data-quality threshold
(`stale_priced_count`), and the section **Data notes** names them with that
date and the remedy: mark the security **retired** if its
listing ended, or sync its quotes — and once retired, the holding leaves the
count and the finding, because its stale close is then expected. The same
threshold marks the price wherever it is read: a quote older than it renders
"stale · date" under the price in the securities list row and in the
security's header, and beside the value in the section **Positions**, in
attention tone with the glyph and the word, and the day change reads "—"
rather than a change computed from a stale close. The retired flag is also what the
performance figure keys on — a retired position's stale quote no longer
counts as a market observation, so a later booking restates the basis
instead of reporting the gap as return (ADR-0010, amendment of 2026-09-15).
A delivery that carries a booked price is valued at that price in the
performance walk, so a total loss booked out at 0 shows as the loss it is.

A position with neither a quote nor a trade price, or with no rate path to
the base currency, is reported as unvalued, so a missing price or rate never
silently distorts the total or the weights. The two cases are reported
honestly and separately (`unvalued_reason` in the API): **no price at all**
(nothing resolves — no quote and no own trade), or **price known but no
exchange rate stored** — the native price is still shown with its currency,
and syncing exchange rates brings the position into the totals. A position
with a price but no exchange rate counts as *not valued* in base-currency
totals. The security detail shows the matching status line ("Not counted in
the portfolio totals — …"), so both surfaces explain a missing value the
same way.

### Cash and cash quote

Cash is part of the portfolio, not an afterthought. Each portfolio has one or
more cash accounts, and the live valuation reports the **total cash**, the
**total including cash**, and the **cash quote** — cash as a share of the whole
portfolio — liquidity and dry powder at a glance, converted
into the portfolio base currency.

A depot's settlement cash stays up to date on its own: buys, sells, dividends,
interest, fees and taxes move it as those transactions are recorded, so the
cash that belongs to investing needs no separate upkeep.

For external accounts (a current account, savings, a business account), the goal
is visibility without bookkeeping. Instead of mirroring every booking, an
account's **balance is set directly** — the figure the banking app shows,
entered as a dated **snapshot** (the per-row **Set balance** dialog on
Accounts & depots, `POST /api/v1/cash_accounts/:id/balance`, or the
`cash_accounts.set_balance` MCP tool). The balance then anchors to that amount,
and only bookings dated strictly after the snapshot change it; so moving money
between own accounts needs no transfer entry — each balance is simply restated
now and then. The amount may be negative (an overdraft), and the same
snapshot can later be filled automatically over the API (a script or a read-only
bank export) — without turning Portfolixir into a banking app. This follows the
design recorded in
[ADR-0009](/decisions/0009-cash-as-balance-snapshots.html).

Each cash account carries a **liquidity role** (the selector sits next to the
account on the Accounts & depots page, and the ⓘ on its column head — in
the card layout, where the head is hidden, the label *Liquidity role* stands
beside the selector with the ⓘ next to it (#1085, #1145) — says in one sentence how each role
counts; the API/MCP field is `liquidity_role`). It is
one of three values: **free cash** (the default — genuine deployable cash),
**credit line** (an overdraft or Lombard facility, whose negative balance is a
liability and whose unused headroom is never liquidity), or **reserve** (a
visible but excluded bucket, e.g. a business account). Only free-cash accounts
with a non-negative balance count as deployable cash and enter the cash quote;
a credit line never counts (even when its balance is positive — type beats
sign), and a reserve is always excluded. Every account still shows in the total
cash, so a drawn credit line correctly reduces net worth, but the quote is
computed over deployable cash only and never reports fake liquidity. The
section **Cash accounts** mutes non-deployable rows and labels them with
their role.
