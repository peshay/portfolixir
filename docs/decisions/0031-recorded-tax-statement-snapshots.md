---
layout: docs
title: "ADR-0031: recorded tax-statement snapshots — capture the broker's tax pots, never derive them"
description: "The German tax figures on a bank's statement are recorded by hand and never computed from the bookings. The app checks them against the law of their year and states how much equity gain is still tax-free."
---

# ADR-0031: recorded tax-statement snapshots — capture the broker's tax pots, never derive them

- **Status:** Accepted on 2026-07-25 (epic E19), corrected on 2026-07-29,
  amended on 2026-12-24.
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/0ec6b4ceccd26c421be36aa92b70d6f0b6ee220a/docs/decisions/0031-recorded-tax-statement-snapshots.md)

## Context

Before selling part of a position (a trim), the operator asks how much equity
gain is still free of German capital gains tax this year. The answer is on the
bank's tax statement: the losses not yet offset, in one loss pot for shares
and a general one for everything else (*Verlustverrechnungstöpfe*), and the
tax-free allowance the taxpayer granted that bank (*Freistellungsauftrag*).

### Why Portfolixir cannot derive the tax pots

1. **A gross gain is not a tax pot** (correction 1, of 2026-07-29).
   Portfolixir matches sales to purchases first in, first out, as German tax
   law demands. That gives only the gross gain of a sale. Neither this gain
   nor one over the average cost of a holding is a tax figure.
2. **Four inputs are not in the bookings:** the partial exemption of funds
   (*Teilfreistellung*), the advance lump sum on funds (*Vorabpauschale*), the
   order in which all income used up the allowance, and losses carried forward
   from earlier years.
3. **A bank keeps the pots per taxpayer,** while Portfolixir knows depots and
   cash accounts, not banks.

Points 2 and 3 rule the computation out, however exact the matching is.

## Decision

The figures of the tax statement are recorded as a dated snapshot, and no pot
is computed from the bookings. *Why:* a computed pot would look right and be
wrong, and nobody would see it. The recorded figures are checked against the
formula of the law, and the app reports a disagreement.

### 1. A context of its own

Statements, their configuration and their checks live in `Portfolixir.Tax`. A
statement is a copy of an outside document and not a ledger event, so it is
never booked and never enters a balance or a holding. Its name avoids the word
ledger for the same reason.

### 2. What a statement holds

**Identity.** A statement is identified by bank, taxpayer, tax year and date.
Recording the same one again is refused, and a corrected statement for the
same date changes the stored one. The date is never in the future. The system
sets the source, not the caller: today always entry by hand, with a source for
a PDF import (ADR-0021) reserved.

**Figures.** Recorded are the taxable income before the allowance, the
allowance granted and used, the loss pot for shares and the general one, the
certified loss from earlier years, the foreign tax still creditable and
already credited, and the capital gains tax, solidarity surcharge and church
tax withheld. All are exact decimals, and a figure left out of a new statement
is 0. No security, position or booking is named.

**Sign.** Every figure is stored without a sign, so a loss pot is the volume
of loss that can still be offset. A negative figure is refused with a message
that names this rule. *Why:* a sign turned around in silence makes a typing
error permanent. The screen shows the pots with the sign the paper prints.

**Church tax rate.** A statement takes the rate from the taxpayer's profile in
force on its date, unless one is sent with it, and keeps it when the profile
changes later. A rate of 0 means not liable. Any rate from 0 to below 100 % is
accepted, not only the two of today, because the law can change them.

### 3. Configuration that changes over time

**The law's figures** are stored per country and year and not written into the
code: the tax rates, and the ceilings of the saver's allowance
(*Sparer-Pauschbetrag*) for single and joint assessment. *Why:* the allowance
rose in 2023, and a constant would report correct older statements as wrong.

- The app brings the German history. The operator can edit it, and seeding it
  again overwrites no edit.
- A year without figures is an error and never takes those of another year.
- A change of the law is entered for the year it concerns, and the figures of
  a closed tax year are left alone. The app does not enforce this.
- The church tax rates of a year are stored too. They are meant to prefill the
  profile and to feed an advisory. Neither is built.

**The taxpayer's profile** holds the liability for church tax with its rate,
and single or joint assessment. There is one per taxpayer and starting date,
and it applies until the next one begins. *Why:* a move or a marriage happens
on a date and must not change what an earlier statement is checked against. By
default, and without any profile, a taxpayer is not liable and assessed as
single. Only a liable taxpayer has a rate, and it is above 0.

**The allowance orders** record how much of the saver's allowance the taxpayer
instructed each bank to apply: one order per taxpayer, bank and year, never
negative. They are kept apart from the allowance the bank reports. *Why:* only
then can an instruction that never reached the bank be noticed.

**Names** of taxpayers and banks are free text, because a list of banks would
be heavier than this feature. If such a list is ever added, the names refer to
it. Names are matched without regard to case or extra spaces. *Why:* one bank
written in two ways would cause false findings.

### 4. Consistency checks

Two contradictions block the save:

- **C1:** more allowance used than granted.
- **C2:** church tax withheld at a church tax rate of 0 (not liable).

All other checks are advisory. They report and block nothing:

- **C3:** the capital gains tax against the formula of § 32d (1) EStG below.
- **C4:** the solidarity surcharge against the recorded capital gains tax
  times the rate of the year.
- **C5:** the church tax against the recorded capital gains tax, not the
  expected one, times the statement's own rate.
- **C6:** less capital gains tax withheld or less allowance used than in an
  earlier statement of the same bank, taxpayer and year.
- **C7:** the allowance the bank reports differs from the order given to that
  bank.
- **C8:** a taxpayer's orders for a year add up to more than the ceiling of
  that year. The profile in force on the statement's date selects the single
  or the joint ceiling.

```text
expected tax = (taxable income − allowance used − 4 × foreign tax credited)
               / (4 + church tax rate)
```

The expected tax is never below 0. The 4 is the law's own algebra for a tax
rate of 25 %, so the stored rate does not enter the formula. If that rate
changes, a decision record adds a new formula for the years concerned.

**Tolerance.** For C3 to C5, a gap is a finding only when it is larger than
1.00 in the statement's currency or 0.05 % of the expected value, whichever is
greater. A gap exactly on that limit is no finding. *Why:* a bank rounds every
settlement to the cent, and over a year these differences add up.

**Why advisories do not block:** a correct statement can break the simple
formula, for example after a correction by the bank, and orders can exceed the
ceiling for a while when allowance is moved between banks. A finding names the
two figures and their gap, and never proposes a corrected value. Findings are
computed at every read and not stored. A check that needs the law's figures is
skipped for a year without them, not guessed.

### 5. The tax-free trim budget

```text
allowance left  = allowance granted − allowance used
tax-free budget = loss pot for shares + general loss pot + allowance left
```

The budget is the equity gain that can still be realized at that bank without
capital gains tax. *Why both pots:* of the losses in the two pots, section
20(6) EStG restricts only those from shares, which offset nothing but gains
from shares. A loss in the general pot offsets those gains too. This reading
comes from commentaries, and no tax adviser confirmed it. The Tax page says so
beside the figure, and the API states it with the formula. If the reading is
wrong, the budget is too high by the general pot. Wherever the parts of the
budget are shown, both pots are among them. The certified loss from earlier
years stays outside the budget.

- **Always with the date of its statement,** and with a warning when later
  bookings can have changed it or the statement is more than 90 days old.
  *Why:* dividends, interest and gains on funds use up the allowance and the
  general pot without any sale of shares. The API also flags every statement
  as stale from the day after its date.
- **Never an instruction.** Nothing here creates, stores or transmits an order
  (ADR-0023).
- **Across banks,** both pots and the allowance left are summed per taxpayer
  and year, from the latest statement of each bank. The sum names the banks it
  covers and carries the date of its oldest statement. It is marked incomplete
  when a bank has an allowance order but no statement for the year. The
  taxpayer's ceiling stands beside the sum and does not enter it. The profile
  in force on the date of the latest statement selects it.

### 6. Write path, API and MCP

Every write to statements, orders, profiles and the law's figures is
journaled, and a write around the journal fails (ADR-0017). *Why the law's
figures too:* an edited rate or ceiling changes the findings of that year.

The API and the MCP companion cover all four, behind the access token, with
amounts and rates as decimal strings. An order and a year's figures of the law
are recorded or replaced under their own key in one call, and nothing deletes
the law's figures. The MCP tools say that the pots are
recorded and why, so that an agent does not compute them from the holdings.

### 7. Put off: a forward projection

The app does not project the pots from the last statement to today, because
that would put a computed figure back beside the recorded ones. It would also
need a new attribute on each security that says how its gains are taxed, which
the asset class cannot tell. A decision record of its own reopens it. Two
rules then hold: the result is never called a pot balance, and it always reads
as an estimate that names the statement it starts from.

### 8. What stays out

This feature tracks no tax lots and computes no tax liability, partial
exemption or advance lump sum. It sends nothing to an authority or a bank and
makes no network call. It is no tax advice, and the bank's statement remains
the authority.

## Consequences

- The records age between two statements. The date and the stale mark are the
  only protection, and the operator has to record the next statement.
- Only C6 can notice a statement copied correctly for the wrong period.
- **Trade-off:** these tables encode one country's tax law. That is accepted,
  because generic tax attributes could not be checked against any law. A
  second country gets its own table and its own checks, never optional columns
  in these.

## Amendment (2026-12-24): the tax-free trim budget counts both loss pots

The general loss pot is part of the budget (§5). *Why:* without it the budget
contradicted its own definition, and a note on the page would not have cured
that. No recorded figure and no check of §4 changed. The meter on the Tax page
still shows the allowance used of the allowance granted.
