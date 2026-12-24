---
layout: docs
title: "ADR-0012: Asset class inference at read time"
description: "A stored asset class always wins. A security without one gets a class when it is read, mostly from its name, so a better rule needs no migration and rewrites nothing that is stored."
---

# ADR-0012: Asset class inference at read time

- **Status:** Accepted; the note of 2026-10-03 corrects its summary to the
  code (#929), and the note of 2026-10-08 adds the bond step (#1127)
- **Date:** 2026-06-11
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0012-asset-class-inference-at-read-time.md)

## Context

Portfolio Performance exports do not always carry an asset class, and a
security may have been stored before classes existed. The class then has to be
guessed, mostly from the name. A migration that fills the gaps once would
freeze the rules of that day: every better rule would need another one.

## Decision

### 1. A stored class wins, and only a gap is inferred

A class that is stored on the security is returned as it is, so a class that
the operator set is never silently overwritten. Only a security without one
gets a class from the rules of §2. This happens each time it is read, and the
read stores nothing. *Why:* the operator's choice is a statement and an
inferred class only a guess, and a better rule takes effect at the next read
without a migration (§3 names the limit).

### 2. The order of the rules

The first step that matches decides. `equity_or_nil` is the step for shares,
`fund_or_nil` the one for funds, and `nil` means unclassified:

```
stored class → government_bond → etf → crypto → commodity →
  derivative leaf class → bond → equity_or_nil → fund_or_nil →
  logo fallback (equity) → nil
```

- **The signals are the name and, for crypto, the ticker.** The ISIN counts
  only in the logo fallback; `infer_asset_class_code/3` ignores it (`_isin`).
  *Why:* the structure of an ISIN alone does not say what kind of security it
  is.
- **Certificates and leverage products come before shares.** There is no
  general class for them. Each kind has its own, and the step returns a leaf
  class: `knock_out`, `discount_certificate`, `warrant`, `factor_certificate`,
  `reverse_convertible`, `bonus_certificate` or `express_certificate`. The
  name of such a product never makes it a bond or a share, even when no leaf
  class fits. *Why:* it often carries the issuing bank's legal form, and a
  certificate is legally a Schuldverschreibung, a debt security, too.
- **A bond is recognized only by an explicit word for one**, such as Anleihe
  or Pfandbrief. Not "Bond", which company names use, and not a bare coupon
  and year, which shares and funds carry too. The step comes before shares,
  because a bond's name often carries its issuer's legal form.
- **A fund issuer's name makes a fund only where no earlier step decides.**
  The issuers are iShares, Vanguard, Lyxor, Amundi (also written AIS-AM),
  Xtrackers, SPDR, Invesco, WisdomTree, VanEck, Fidelity and Deka.
- **A logo fallback follows `fund_or_nil`** (#408): a security that no name
  rule resolves is `equity` if it has both an ISIN and a stored company logo.
  *Why:* the search for the logo has already found a company, and the ISIN
  marks a listed security.

### 3. A write stores the class that the name gives

`changeset/2` stores the class the name rules give whenever a write leaves the
class empty, and the security form saves the class it shows. Such a class
counts as stored (§1) and is kept when the rules improve. *Why:* a stored
class does not say whether a person or a rule chose it.

Of the securities that are already stored, a better rule therefore reaches
only two kinds: those that no name rule matched at their last write, and those
that were reset to automatic in the asset-class tree. The reset clears the
stored class and stores no inferred one.

### 4. The unclassified list reads the stored class

**The `is_nil` filter is keyed on the stored class** (#700). It lists every
security without a stored class, also one whose class is inferred and shown as
derived. *Why:* an inferred class is a guess and not a stated fact.

## Consequences

- A wrong guess that was stored stays until someone changes or resets it.
- A name that a Portfolio Performance JSON export writes with a space between
  every character is joined before it is stored, so that the rules find the
  legal form in it.
- Every read computes the missing classes again, a negligible cost for a few
  thousand securities.

## Amendments

**Note 2026-10-03 (#929, the summary reconciled with the code):** the decision
stands. The note corrected the signals and the steps (§2), and said what a
write stores (§3) and what the filter reads (§4).

**Note 2026-10-08 (#1127, the Sprint 20 plan's D-4):** the bond step was added
(§2). It reaches new securities only, apart from the two cases of §3. A bond
stored as `equity` before it keeps that class.
