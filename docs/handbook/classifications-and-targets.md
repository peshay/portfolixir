---
layout: docs
title: Classifications and targets
description: "Look-up page of the Portfolixir handbook: Classifications and targets."
lang: en
lang_en: /handbook/classifications-and-targets.html
lang_de: /de/handbook/classifications-and-targets.html
kind: lookup
order: 7
---

## What you see here

Classifications sorts your securities into trees of categories: the built-in trees Asset class and Currency, which every security fills by itself, and any tree of your own, with names and colours you choose. The index has one row per tree with its categories and levels, how many securities are assigned and how many are not, and the target plan it carries; + creates a new tree. An open tree shows each category with its Positions, Value, Cost and Result, in euro, for the positions filed there today. The view switcher under the tree's name, Everything or one of your views, decides which positions every figure counts. Under a tree of your own, the Target plan section holds that view's target weight per category and its cash target. The drift against the plan is read on the dashboard Allocation & targets.

{% include screenshot.html name="lookup-classifications-and-targets" alt="A classification tree: the form for a new category above the categories, each with its positions, value, cost and result." caption="Each category row shows Positions, Value, Cost and Result for what is filed in it today." %}

## What you can do

- [Create a tree and add, move or delete its categories](#classifications-targets-and-allocation)
- [File a security under another category](#classifications-targets-and-allocation)
- [Set target weights and a cash target, and read the drift](/guides/targets.html)
- [Give a single position its own target](#editing-a-target-plan-on-the-classifications-page)
- [Duplicate a plan, edit the draft and activate it](#plan-versions-duplicate-draft-activate)
- [Keep a position out of the steered mix with a view](/guides/buckets-and-views.html)

## How it is calculated

The full rules of this screen, as your agent and a reviewer read them. Open a section to read it.

### Classifications, Targets, and Allocation

The **Classifications index** (`/classifications`, issue #808) is one row
per tree, and each row says what that tree holds: how many categories and how
many levels it uses, how many of your securities are assigned in it — with the
unassigned count called out beside it — and the target plan it carries, whose
name reads under the tree's name and whose status is the short word in the
row's right-hand slot. The row itself opens the tree; the kebab at its end
carries Open and, for a custom tree, Delete; **+** in the heading creates a
new one. With no trees at all the index says so rather than rendering an
empty list.

**Deleting a classification, a category or a view says what goes with it**
(issue #894). **Delete classification** in the tree's head (or **Delete** in
the index row's menu), the **×** on a category's row, and **Delete** in a
view's row menu on the Views page each open one dialog, the booking delete's,
instead of the browser's own question. The dialog names what you chose — a
tree with its categories and levels, a category with its classification and
positions, a view with its rule, positions and accounts — and lists what the
delete removes, read from the delete's own dry run, one line per kind with its
count: *The delete removes: 6 categories, 9 security assignments, 2 target
plans, 18 target weights* (a category counts the ones below it: *“Stability”
and 1 category below it*; a view its plans, targets and snapshots). A kind
with nothing in it gets no line, and a delete that takes nothing else says
*Nothing else is removed with it.* Below that: what stays (the securities, and
their bookings and quotes) and that the audit journal records each deletion
with every value, none of which can be restored. **Cancel** (or Escape) closes
it; the red button deletes. The button deletes only what the dialog listed:
if something changed while the dialog was open — a security assigned in the
meantime, a plan or a snapshot added — nothing is deleted, a note says so,
and the dialog shows the new list to confirm again. When a policy rule reads
what you chose, the dialog says so before you click anything: it is titled
**Cannot delete**, names each rule with its status and view, and offers only
**Close**. Your agent asks the same question with `dry_run=true` on the
delete (see [API and MCP](/integration/api-and-mcp.html)).

Securities can be organised into **classification trees**. Custom trees are
free-form folders with colours; built-in trees for **asset class** and
**currency** are derived from each security and always present. Built-in
tree names display through the locale (issue #729 — DE *Anlageklasse* /
*Währung*), keyed on the tree's stable key; your own trees keep the name you
gave them in every language. The asset-class
tree is an editable taxonomy: a security's class is seeded from an inferred
default and corrected by dragging it between categories. A security moves
only onto a class, never onto a group of classes (issue #1494): *Leverage
products* and *Investment products* group classes and are none themselves,
so a move onto one is refused, nothing is stored, and the page says why in
its result line, which takes the focus: "Not moved: “Leverage products”
groups asset classes and is none itself. Pick one of its classes: Warrant,
Knock-out product, Factor certificate." A security a move stored with a
group's key before this refusal is listed, never rewritten, by the
data-quality set *Asset class outside the set* (see *Deep-linkable
filters*).

A tree has at most 32 levels. **Add** under a category on level 32 is
refused at the top of the page, naming the parent you picked, the level the
new category would have taken and the bound; the form keeps what you typed
(issue #940). The API refuses the same for a category it would create or move
below level 32.

To **move** a category, open its edit form (✎) and pick another **Parent**
(*Übergeordnet*), or "— Top level —"; the category takes its sub-categories
and assignments with it (issue #1211). The list leaves out the category itself
and everything below it. The page answers where the category now sits and
opens the new parent's branch; a move whose sub-tree would reach past level 32
is refused the same way **Add** is.

Each portfolio can store a **target weight** per category (a fraction of the
portfolio, for example 25%). The **allocation** breakdown then compares, per
category, the actual weight (its share of the valued positions) against the
stored target and reports the **drift** — actual minus target (positive =
overweight, negative = underweight; ADR-0023), both as a weight and as a
base-currency amount, i.e. how much to sell (positive) or buy (negative) to
reach the target. Securities held but not
assigned in the chosen tree are summed into an unassigned bucket. Only the
targets are stored; the actual side is derived from the live valuation on read.

A plan does **not** have to add up to 100%. Leaving it short on purpose — say,
because one satellite category is deliberately not fully used — is a legitimate
plan, and the gap is shown as an **unallocated remainder**: a named part of the
plan meaning "this share is deliberately not steered", not a mistake. Drift is
then measured against the portion you actually steer, so the unallocated share
is not spread across the categories that do carry a target as deviations you
cannot act on. A warning is reserved for the two states that really are wrong:
a plan summing to **more** than 100%, and a position-vs-category conflict.
What counts into the sum, and what a target is compared as in a plan short of
100%, is under [What a plan sums to](#what-a-plan-sums-to).

Each category on the **Classifications** page also states what it **cost**, what
it is **worth** now and what it has **made** — in euro and as a percentage. The
percentage is money-weighted: the sum of the results divided by the sum
invested, never the average of the members' own percentages, which would let a
tiny position at +300 % dominate a category that is flat in money.

Read the basis, stated once above the tree: these figures cover **the positions
filed in the category today**. They are a statement about the current
composition, not a period return — moving a security between categories moves
its whole result with it. A position whose result cannot be derived (no usable
price, or no exchange rate to your base currency) is left out of **both** sides
of the sum and counted in the "covered of total" marker, rather than counted as
zero, which would quietly understate the category. **Cost** is what the shares
cost without the buys' fees and taxes, so the result is before them; a closed
trade's cost on a security's Trades tab includes them (issue #1212). The
basis line's ⓘ says so.

A position is valued the way the dashboards value it: at the newer of its
latest quote and its last own booked price (issue #1368; #1508). A security
row valued at its trade price says "at trade price" beside its value, and the
basis line ends on the rule ("prices: the newer of the latest quote and the
last own booked price"), so a category's cost, value and result add up to
what the section **Positions** shows for the same positions. Only a position
with neither a quote nor a trade of
its own has no usable price. Such a position is left out of the category's
**Value**, not counted as zero: the value is the sum of the priced positions,
with how many it leaves out beneath ("without 1 position"), as the category
result's read leaves it out of its `current_value` (#1362). Only a category
with no priced position shows "—".

The figures follow the tree as you edit it (issue #1110): creating or deleting
a category, assigning, unassigning or moving a security, or moving a category
under another parent computes them again, so a deleted category's securities
no longer count in its parent and the note on left-out positions no longer
names a security that is no longer filed. Searching the tree or switching **Current positions
only** narrows the rows and computes nothing; neither does renaming or
recolouring a category.

The figures are **in EUR**, and the basis line says so first ("in EUR · Result:
today's composition, …"). A position held in a portfolio whose base currency is
not EUR was not paid for in EUR, so it has no EUR cost to add: it is left out of
**Cost** and **Result**, and its cost is never converted, which would state a
cost nobody paid. A note between the basis line and the tree names it with the
category it is filed under and the cost it was paid, in its own currency — "1
position is not included in “Cost” and “Result” because its cost was not paid
in EUR: Harborline Freight Inc (Platforms), cost 1,500.00 USD. It is included in
“Value”." The last sentence appears only when the **Value** column can value
the position. A security held in a EUR portfolio and in one outside EUR is left
out whole, with both costs ("cost 1,000.00 EUR + 1,500.00 USD"). The same note
names every other position the figures leave out, with its reason in words; past
one position it gives the count and lists them behind a disclosure. When nothing
is left out there is no note. Over the API, the screen's read across every
portfolio is `GET /api/v1/category-results`, and the view read (`GET
/api/v1/views/:view_id/category-results`) applies the same EUR rule (#1091).
Every form of the read lists each excluded position per category with its
reason, and once per tree in `excluded_members`, with the category it is filed
under and, when only its currency keeps it out, its cost in the currency it
was paid in — the list this note shows.

**The figures follow the view you pick** (#1091). Under the tree's name sits
the view switcher — **Everything**, one chip per view, and **Views** — and
it is the screen's one scope. Pick a view and every figure of
a category row reads it: **Positions** and **Value** count only the positions
the view holds, and **Cost** and **Result** are that view's result across
every portfolio, in EUR, under the same rule — the read `GET
/api/v1/views/:view_id/category-results` answers, so the screen and the agent
never disagree. The basis line names the view first ("View Long-term · in EUR
· Result: …"; "View Everything" with no view picked), the note above names
only what the view's figures leave out, and the plan editor below edits that
view's plan. A member of a category that the view holds none of — held in an
account outside the view, or no longer held at all — is hidden with the
"current positions only" toggle and counted beside the category's name as
**+N not in the view**, where Everything counts **+N without holdings**.
**Unsorted** follows the view the same way: it counts and values the unsorted
positions the view holds and counts the rest beside its name. Like the
categories, it follows the "current positions only" toggle in every scope:
under Everything it counts and values the unsorted positions still held and
counts the others beside its name as **+N without holdings**; with the
toggle off it lists every unsorted security. Its **Value** follows the
categories' rule in every scope: the sum of the priced positions, with how
many it leaves out beneath, and "—" only when none is priced. A view whose
buckets match no account says so above the tree instead of
leaving every row at "—". A chip is a navigation, and the view you pick here
is remembered in this browser, for this page and Risk; a dashboard reads the
view its own menu names. A dot on
a chip marks a view that carries a plan for this tree — the plan the editor
below shows, active or draft; a cash target alone is not a plan of this
tree. If the view is deleted while the
page is open (in another tab, or over the API), saving, creating or deleting
a plan writes nothing: the page falls back to Everything and says so, and the
answer at the top of the page names the view and says that nothing was saved
(created, deleted).

> **Per-position targets (ADR-0030, #481).** Target weights can now be set down
> to an **individual position** (a security under a category), not just per
> category. Positions are the source of truth: a category's *effective* target
> rolls up from its positions (their sum), and if a category also carries its own
> explicit weight the mismatch is surfaced rather than silently dropped. This
> first slice ships the data model and the **API/MCP** surface — set a
> position target by adding a `security_id` to a target entry, read the position
> rows and category roll-up via the position-targets endpoint/tool (see the
> integration guide). If a security is later reclassified or unassigned, its
> position target keeps counting under the category it was filed under and is
> flagged as *stale* in the position-targets read — re-file it to move the
> weight. Since slice 2a the **allocation view displays** position SOLL/drift —
> including positions not yet held (IST 0, *not held* marker) — and the
> category rows steer by the effective roll-up. Since Sprint 15 the plan editor
> on the Classifications page takes position targets as well (see "Position
> targets in the plan editor" below); an even-split auto-distribution is not
> planned.

#### Editing a target plan on the Classifications page

Target weights are not global: a **target plan belongs to a view** (see ADR-0020).
A plan is edited on the **Classifications page**, in the **Target plan**
section of a custom tree's detail pane. It edits the plan of the view the
screen reads — the one picked in the view switcher under the tree's name —
and its head says which ("for view Long-term" beside **Target plan** / German *für
Ansicht Langfrist*; "for view Everything" with no view picked, the
portfolio-wide plan that behaves like a single global target set). Since
#1091 the section has no selector of its own: picking another chip loads that
`(view, classification)` plan's stored weights and that view's cash target —
Everything and each named view carry **independent** plans, so the same tree
can hold a different 100% plan per view, or none.

The states are:

- **No plan yet.** The section shows an empty state with **Create plan**
  (*Plan anlegen*) and, when another view already has a plan for this tree, a
  **Copy from another view…** (*Aus anderer Ansicht übernehmen…*) picker that
  prefills the editor from that source plan; the no-view plan is listed as
  **Everything**. Nothing is written until the plan is saved.
- **In every state** the section's head carries the row **Cash target of the
  view** (*Cash-Ziel der Ansicht*) with its own **Save cash target** (*Cash-Ziel
  speichern*): the cash target belongs to the view, not to a tree or a plan
  version, so the row is there with a plan, without one and on an archived
  version, and a blank field clears it (#1531). It is measured against the
  whole portfolio.
- **A plan exists.** Each category gets a **Target %** input; the view's cash
  target stands below them as a row without a field ("changed above, counts
  here"). **Save plan** writes the category and position targets and never the
  cash target. A live **Σ** footer names both parts ("Σ Categories 95 % + cash
  target 5 %") and shows the plan's sum, the one figure the dashboards and
  the API read as well (see [What a plan sums to](#what-a-plan-sums-to)),
  updating on input: a ✓ at exactly 100%, a ✗
  with the yellow mismatch cue above 100%. A plan under 100% is a choice, not
  an error (ADR-0040): the Σ carries no mark, and a muted last row **Not
  allocated** (*Nicht verteilt*) shows what the plan leaves unallocated. A
  parent category whose
  children carry targets shows their sum beside its name (**children Σ**).
  A parent whose own field is blank counts with that sum; one with a weight
  of its own counts with its weight, and the children Σ stands in the
  mismatch colour when the two disagree. It
  follows every input as the Σ footer does (a child that follows its position
  targets counts with their sum), and it never blocks saving.
- **Delete plan** (*Plan löschen*) deletes the version the screen shows, with
  its category and position targets. The page names that version and the
  status it loaded it with: if another tab or the agent activated or archived
  it in the meantime, nothing is deleted, the answer at the top of the page
  says which of the two happened ("Not deleted: “…” was activated in the
  meantime and steers this view. It is shown as it is now; delete it again if
  it should go."), and the editor shows the version as it is now. The
  view's cash target stays and keeps steering: the allocation then shows the
  cash row with its target and drift and no category targets, and the
  confirmation and the empty state say so ("The categories have no target.
  Cash is measured against the view's cash target: 5 %."). The allocation
  falls back to actual-only only when the view has no cash target either (no
  target, no drift).

**A built-in tree has no plan editor.** Asset class and Currency can carry
a plan all the same: it is written over the API or by the agent
(`portfolixir.targets.set`), and the tree's page says so where the editor
would stand. The allocation's no-plan hint says the same sentence instead of
linking
to a page without an editor. The row **Cash target of the view** stands only
in the Target plan section, so on a built-in tree's page there is none; the
view's cash target is set on the page of a tree of your own, or over the
API.

Weights are entered and shown as **percentages** (e.g. `60`), stored as
fractions in `[0, 1]`. Inputs are labelled and keyboard-focusable, and the same
plan is equally reachable over the API/MCP target endpoints with a `view`
parameter.

**Position targets in the plan editor** (issue #481, Sprint 15). Each category
with assigned securities offers **Positions (n)** beside its name; it opens the
category's securities as rows of the same table, each with its own **Target %**
input — the same form, one **Save plan**, one live **Σ**. A category opens by
itself when any of its positions carries a target. Once a position under a
category carries a target, the category's own field turns into a dashed,
read-only **Σ positions** figure: the category *is* the sum of its positions
(ADR-0030 §2), and the Σ footer counts that sum in its place. **An empty
position field means "no position target"** — never zero: clearing a stored
position's field and saving deletes that target and hands the steering back to
the category, while `0` is a target of zero and is kept. Closing a category's
positions only hides the rows; their values still save.

#### What a plan sums to

One rule says what a category's target is and what a plan sums to, and the
plan editor, the dashboards, your own rules, the API and the MCP
tools all read that one answer (ADR-0040, amendment of 2026-12-05; before
Sprint 37 the editor rolled a blank parent up from its children, and every
other surface counted it as 0).

**A category's target has three sources, in this order, at any level of the
tree:**

1. the sum of its position targets, where it has any;
2. else its own weight, where one is stored, an explicit 0 % included;
3. else the sum of its children's targets, where at least one child has one.

A category with none of the three has no target. A **blank parent** — a
category without a weight of its own over children that carry targets —
therefore counts with their sum, and a blank child over targeted
grandchildren counts into its parent the same way. A parent whose own weight
and whose children's sum disagree counts with its own weight, and the
children Σ shows the other figure beside it.

**The plan's sum is the sum of the top-level categories' targets plus the
view's cash target.** The remainder is 100 % minus that sum: the row **Not
allocated**, computed on every read and never stored. A sum below 100 % is a
choice, a sum above it is marked as a mistake. On the built-in Currency tree
cash sits inside the currency categories, so the cash target is not added
to the sum there.

**The cash target counts as a share of the whole portfolio and is never
scaled.** The cash row's drift is its actual weight minus the target as
entered, in every plan.

**In a plan short of 100 % the targeted categories fill what the cash target
leaves.** Where the sum S is above 0 and below 100 % and c is the cash
target, a category's or a position's target t is compared as
t × (1 − c) / (S − c). Without a cash target that is t / S. At a sum of
100 % it is t, and above 100 % nothing is scaled. Two exceptions: on the
Currency tree the cash target counts as 0 in this formula, since it is no
part of the sum there; and a position target on a security filed in no
category is compared as stored. A view that steers by a cash target alone
scales nothing: its cash row drifts against the target, and its categories
have no target.

**No target, no drift.** A category the plan gives no target, and the cash
row without a stored cash target, show a dash for target and for drift, and
a category without a target passes no rebalancing hint to its securities
and is never selected by a drift threshold. A security with a position
target of its own keeps its own drift and hint. A stored 0 % is a target: the row drifts by its whole actual
weight (ADR-0023, amendment of 2026-12-05).

Worked examples, in percent of the whole portfolio:

| Plan | Held | Sum, remainder | Drift |
| --- | --- | --- | --- |
| Core 60, Satellite blank over 25 and 15 | 60 / 25 / 15 | 100, 0 | Satellite's target is 40, from its children; every drift is 0 |
| A blank parent over Core 50 and Satellite 10; cash target 40 | 50 / 10 / cash 40 | 100, 0 | the parent's target is 60; every drift is 0 |
| Cash target 5, no category target | one category 92, cash 8 | 5, 95 | cash +3.0 pp; the category has no drift |
| Core 55, cash target 5 | Core 95, cash 5 | 60, 40 | Core is compared as 55 × 0.95 / 0.55 = 95, drift 0; cash 5 against 5, drift 0 |
| A 30, B 30, no cash target | 50 / 50 | 60, 40 | each is compared as 30 / 0.6 = 50, drift 0 |

#### What a save writes and clears

**Save plan** sends back what the form carried, and one set of rules decides
what is written and what is cleared. The rules are the store's, not the
page's (ADR-0030, amendment of 2026-12-05):

- **A blank category field that the form carried clears its stored row.** A
  blank field without a stored row writes nothing, so a blank parent stays
  blank; `0` is a target of zero and is stored. A field sent back with the
  stored weight is not written again.
- **A blank position field clears that position's target**; one sent back
  with the stored weight is left as it is.
- **A category with position targets takes no weight from the form.** When
  the save writes or clears one of its position targets, the category's own
  stored row follows their sum. When the save changes none of them, the row
  is left alone, also where it disagrees with the sum because another writer
  (the API, the agent) stored it beside the positions. The allocation's note
  "The position targets steer in …: their sum overrides the stored
  category weight." then stays until a save here changes one of that
  category's position targets, or the category's row is deleted, or set to
  the sum, over the API.
- When a save clears a category's **last** position target and no weight is
  typed for the category, the category's weight that only followed their sum
  is removed with them, so the category is left without a target rather than
  holding a figure nobody typed.
- A **stale** position row (its security was moved to another category
  since) still shows where it was filed; sent back unchanged it is left as
  it is, and changing it is refused with the reason — clear it there
  instead.
- **A save that changes nothing writes nothing**: no row, no journal entry
  and no plan, and the page answers "No changes to save." where it otherwise
  answers "Plan saved". One save is the exception: a copy saved onto a view
  without a plan that carries no weight (the source plan is empty) creates
  the view's empty plan, as **Create plan** does, and answers "Plan saved".

**Copy from another view… replaces the plan.** The picker prefills the
editor with the source plan's category and position weights, and never a
cash target; nothing is written until **Save plan**. Over an existing plan
that save stores the copied rows and clears every stored row the copy does
not have, in the same transaction, and a note under the form says before the
save how many rows go: "Saving replaces this plan with the copy: 3 stored
rows are removed." The figure is the save's own count and follows what is
typed after the copy. A copy into a view without a plan has nothing to
replace and shows no note.

**The editor follows the tree.** Creating, moving or deleting a category,
or assigning or unassigning a security, in the tree above the editor loads
the plan again with the tree: the Σ counts the tree as it is now, a deleted
category's target leaves the sum, a moved category is summed where it now
sits, and a security just assigned is offered as a position row. What was
typed and not yet saved is kept where its row still exists, a blank
included; a field whose row is gone goes with it; a row that is new shows
what is stored for it. A pending copy stays pending, and its note is counted
again against the tree as it is now. Renaming or recolouring a category
changes nothing in the plan.

A save is **one transaction**: a refused save — a target above 100 %, a
security filed under a category it no longer sits in — changes nothing, the
clears included. A target more precise than four decimal places in percent,
or outside 0–100 %, is refused with its row named first — "Position target of
“…” under “…”: at most four decimal places in percent", "Target of “…”: must
lie between 0 and 100 %", "Cash target: …" (issue #945) — and the inputs set
no range or step of their own: the store, not the browser, decides, so the
refusal on screen is the one that names the row. The answer to a save
stands at the top of the page. A refusal is brought into view and takes the
focus, and the input it names is marked as invalid until the next answer;
dismissing the refusal returns the focus to that input. "Plan saved" shows
there without moving the page. The cash target's own row answers the same
way: "Cash target of the view saved: 5 %.", or "Cash target of the view
cleared." for a blank field.

#### Plan versions: duplicate, draft, activate

Since ADR-0027 a plan is a **named version** with a status — *active*, *draft*
or *archived* — and a scope carries at most one active plan. This is how a
strategy is restructured without losing the old plan:

- **Duplicate plan** (*Plan duplizieren*) copies the current plan (its
  category and position target weights; the cash target is the view's and is
  not copied) into a **draft**; the editor
  switches to it and a
  **plan version picker** takes the plan's name's place in the editor's
  version row, beside **Duplicate plan**, once a scope has more than one
  version.
- Editing and saving a **draft** never touches the active plan — the
  allocation keeps following the active plan, and a hint in the editor says
  so. The
  view's cash target is no part of a version: its row in the section's head
  stays open on a draft and on an archived version, and the draft's Σ counts
  the stored figure.
- **Activate this plan** (*Diesen Plan aktivieren*) swaps the draft in; the
  previously active plan is archived in the same transaction, so old and new
  plan stay side by side for reference.
- An **archived** version is **read-only**: it steers nothing, so its target
  inputs are disabled and **Save plan** and **Copy from another view…** are not
  offered. A note says so and carries the two ways back: **Activate**
  (*Aktivieren*) makes it the active plan again, **Duplicate as draft** (*Als
  Entwurf duplizieren*) copies it into a draft to edit. The API refuses the
  same write ("is archived: activate it, or duplicate it into a draft"), by
  the same rule.
- **Rename** (*Umbenennen*) renames the selected version — e.g. to drop a
  "(Entwurf)" suffix after activation.
- **Delete plan** on a draft or archived version removes just that version,
  with its category and position targets; on the active plan it keeps its
  ADR-0020 meaning: the scope loses its category targets, and the view's
  cash target stays (see **Delete plan** above).

Every plan write is recorded in the audit journal.

> **Migration note (ADR-0020).** The move to per-view plans is **loss-free**:
> any pre-existing target weights and the former portfolio-wide cash target
> become the **Gesamt** plan (`view = null`). Nothing changes in behaviour —
> the existing setup simply appears under *Gesamt*, and the allocation reads
> it under the **Total** view exactly as before. Named views start with **no
> plan** until one is created or copied. *(Since #1091 every screen calls
> this no-view scope **Everything**, German **Alles**.)*

To keep a position **out of the allocation steering basis** while it still counts
toward total wealth — for example a Bitcoin held as a long-term store of
value rather than part of the steered mix — tag the security with a **bucket** and
**exclude that bucket from the strategy view**, then read allocation under
that view. The position then falls outside the view's scope: it disappears from
the 100% and the drift table, raising every other category's actual percentage
consistently, while total value, holdings, and performance (read without the
view) are unchanged. (This replaces the former per-security "excluded from
allocation targets" flag; see ADR-0013/ADR-0018.)

Classification trees are **hierarchical**, and the allocation rolls them up: a
position assigned to a sub-category counts toward that sub-category **and every
parent above it**. So if *Growth* holds a 50% target and holdings are assigned
only to its sub-categories (*Tech*, *Emerging*, …), *Growth*'s actual
weight is their sum — not 0% — and its drift is measured against that sum. The
drift table lists categories in tree order with sub-categories indented under
their parent; because each parent already includes its children, the displayed
actual percentages add up to 100% only across the leaves (plus unassigned),
not across every level.

Targets stay **loose on purpose**: a weight can be set at the top level and at
sub-levels without the app forcing them to add up. To keep that freedom while
making divergence visible, the allocation shows two **advisory consistency
hints** — read-only, never blocking a save:

- A subtle line under each parent that has child targets reads
  *subcategories: X% of Y%*, where X is the sum of the direct children's
  targets and Y is the parent's own target. It turns **yellow** when X and Y
  differ. Under a parent without a weight of its own it reads
  *subcategories Σ X% (no own weight)*: the parent's target is that sum, so
  there is nothing to disagree with.
- The allocation header shows *Σ target top level: Z%* — the plan's sum, the
  top-level categories' targets **plus the cash target** — in the warning
  colour only when Z is above 100 %; below 100 % it adds "— drift against
  the allocated portion" where a target was scaled.

Equality is checked exactly (to the stored weight precision), so a hint only
highlights when the numbers genuinely differ. The hints are guidance only; the
target save path never rejects freely chosen weights.

**Cash is part of the allocation.** A view can store a **cash target**
(`cash_target_weight`, e.g. 5%) — the target share of cash inside the same 100%
basis as the categories, measured against the whole portfolio and never
scaled. With a cash target set, the allocation's 100% basis is
**securities (within the active view) + the deployable cash** (free-cash accounts
with a non-negative balance). The drift table then shows
a dedicated **Cash** row in its own neutral colour with the cash actual, target
and drift, the sunburst gains a cash segment, and every category percentage
shrinks accordingly once cash joins the basis. Set the cash target in the row
**Cash target of the view** of the target plan section on the Classifications
page (per view), or over the API
(`PATCH /api/v1/portfolios/:id`) or MCP (`portfolixir.portfolios.set_cash_target`),
or clear it with `null` to stop steering a cash quote.

**Currency allocation: cash by currency.** When the active classification is
the built-in **Currency** tree, each cash account's balance is attributed to its
own currency bucket instead of appearing as a separate "Cash" lump: EUR cash
flows into the EUR category, USD cash into USD, and so on. Foreign-currency
balances are converted to the base currency via the EUR hub before being added,
so the percentages stay in the portfolio base currency. The total basis
(securities + deployable cash) is unchanged — only the *attribution* of cash to
a currency category changes. This gives a complete view of currency exposure
including cash without a separate row. The asset-class view is unaffected:
it keeps cash as its own **Cash** steering row.
