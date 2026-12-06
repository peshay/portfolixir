---
layout: docs
title: Set targets and read the drift
description: Sort your securities into a tree of categories, give them target weights, and read how far the portfolio is from them.
lang: en
lang_en: /guides/targets.html
lang_de: /de/guides/targets.html
kind: guide
---

This guide is for you if you have a mix in mind, say a third in a global
core, some in single stocks and a cash reserve, and want to see how far
your holdings are from it. You build a tree of categories, give each a
target weight, and read the drift on Wealth. At the end you also know what
the small figures under each drift mean: arithmetic, not a recommendation.

## What you need

- **Holdings in Portfolixir.** Without bookings there is nothing to
  compare. If you have none yet, [import your first
  export](/guides/first-import.html).
- **An idea of your categories**, two to five to start with. You can
  rename, move and add categories at any time; the figures follow.

## Steps

1. **Create a tree of your own.** In the sidebar, under "Maintenance",
   choose "Classifications". The page lists every tree with its categories,
   its assigned securities and its plan. Two trees are always there, asset
   class and currency, derived from each security; a target plan lives on a
   tree of your own. Choose the plus button in the heading
   ("New classification"), type a "Name" and choose
   "Create classification". The tree opens.
2. **Add the categories.** Type the category's name under "New category",
   leave "Parent" on "— Top level —" for a main category, or pick a
   category to put the new one under it. Choose a "Color" if you like, add
   a "Description" if it helps, and choose "Add". Repeat for every
   category. A sub-category counts toward its parent: if Growth has the
   sub-categories Platforms and Global Core, Growth's weight is their sum.

   {% include screenshot.html name="guide-targets-tree" alt="A tree of the demo instance: the form for a new category above three categories with their positions, value, cost and result." caption="Each category says how many positions it holds and what they are worth. A note above counts the securities in no category yet." width="1220" height="716" %}
3. **File your securities.** Securities that sit in no category of this
   tree are listed under "Unsorted" at the foot of the tree, and a note at
   the top counts them: they do not count toward the target and actual
   allocation. Open "Unsorted" and drag each security onto its category.
   On a phone, or to file several at once, tap the securities' rows instead:
   a bar appears with the number selected and a list of the categories; pick
   the category and choose "Move to category". With
   "Current positions only" ticked, the tree shows only what you still
   hold. Each category then states its positions, value, cost and result
   for what is filed in it today.
4. **Create the target plan.** Back at the top of the page, above the tree,
   find "Target plan". Its head says which
   view the plan is for: a plan belongs to a view, and with the chip
   "Everything" picked under the tree's name it is the plan for all your
   holdings. Choose "Create plan". Each category gets a "Target %" field.
   Type the weights as percentages, for example 35 for 35 %. A category
   with sub-categories that you leave empty counts with the sum of its
   sub-categories' targets (Growth 30 when Platforms has 20 and Global Core
   10); type a weight of its own only where that weight should count
   instead of the sum. The share you want to keep as cash has a row of its
   own above the plan, "Cash target of the view": it belongs to the view,
   not to this tree's plan. Type it there and choose "Save cash target".

   {% include screenshot.html name="guide-targets-plan" alt="The target plan of the demo tree: the row for the view's cash target with its field and its own save above the plan, then one Target % field per category, sub-category and position." caption="The view's cash target has a row of its own above the plan, and the plan has one field per category. Platforms follows its three positions, so its field shows their sum." %}
5. **Check the sum and save.** The Σ line at the foot adds the category
   weights as you type and the view's saved cash target, and names both
   parts. Exactly 100 % gets a check
   mark. Less than 100 % is allowed: a "Not allocated" line shows the part
   you deliberately do not steer. More than 100 % is marked as a mismatch:
   a plan cannot hand out more than the whole. Choose
   "Save plan"; the page confirms it at the top. If you want to steer
   single securities, a category with securities lets you open its
   positions and give each its own target; the category then follows their
   sum.
6. **Open the allocation on Wealth.** In the sidebar, under "Discover",
   choose "Wealth", then the tab "Allocation & targets": it opens the
   dashboard of that name, which "Dashboards" in the sidebar lists too.
   Pick your tree in
   the selector at the right of "Allocation". The sunburst shows your
   categories as rings, the positions outermost, and the line under the
   heading names the plan, the sum of its top-level targets, the view and
   the date. With "Tree" chosen, open "Data as table" under the chart: it
   lists every category with its "Value", its "Actual" weight, its
   "Target" and its "Drift", sub-categories indented under their parent.
7. **Read the drift.** The drift is the actual weight minus the target it
   is compared with. A positive drift means the category holds more than
   its target, a negative one less. The "Drift" column shows it as an
   amount in your base currency. In a plan that adds up to 100 % that
   target is the "Target" beside the "Actual" weight; in a plan short of
   100 % each category's and position's target is first scaled up until
   the targets fill what the cash target leaves, so the part you left
   unallocated does not show as drift, while cash is always compared with
   its target as entered. The chips beside "Deviating by" narrow the
   table to the categories that are off by at least 1, 2 or 5 percentage
   points. Securities filed in no category are summed in an "Unassigned"
   row, which carries no drift.
8. **Switch to the positions and read the corrections.** Choose
   "Positions" beside "Tree". The table turns into a flat list, one row per
   security and one for cash, sorted by drift from the most above target to
   the most below. Under each drift amount stands a small figure: a label,
   "Sell" or "Buy", then ≈, a number and "units". That label only names the
   direction of the arithmetic. The number is the quantity that, at the
   price the valuation uses, would bring the position to its target
   weight; for a position without a target of its own, it is the
   position's share of its category's gap. It is an indicative figure, not
   an order and not advice.

   {% include screenshot.html name="guide-targets-drift" alt="Wealth, Allocation and targets, as a list of positions: each row with its category, value, actual weight and drift, and an indicative quantity under the drift." caption="The positions list: each drift with the indicative quantity that would close it at today's valuation." %}
{: .doc-steps}

{% include callout.html text="The quantities under the drift are arithmetic. They model no fees and no taxes, a figure that rounds to zero units is left out, and there is no order button behind them. Whether and how you act on a drift is your decision, outside Portfolixir." %}

## If something does not fit

- **Wealth shows no Target and no Drift columns**, with the note *No target
  plan for this view — showing actual allocation only.* The view you have
  picked carries no plan for this tree. Its link opens the plan editor with
  the view and the tree already chosen; create the plan there, or pick the
  view whose plan you want to read.
- **Only the Cash row has a target, and the categories read "—".** The view
  carries a cash target, which belongs to the view and not to a tree, but
  no plan for the tree you picked. Cash is then measured against the
  view's cash target, as a share of the whole portfolio, and the categories
  have no target and so no drift. Pick the tree your plan is on, or create
  a plan for this tree on the Classifications page.
- **A category shows a dash for its target and its drift.** The plan gives
  it no target: its own field is empty and none of its sub-categories has
  one. A target typed as 0 is a target, and its row then drifts by its
  whole weight.
- **A security is missing from the drift.** It is filed in no category of
  this tree. Drag it from "Unsorted" onto a category on the
  Classifications page.
- **The sum is marked in the warning colour.** The plan adds up to more
  than 100 %. Lower some weights until the sum is 100 % or less.
- **A row shows a drift but no quantity.** The quantity rounds to zero
  units, or, for a position you do not hold yet, no price is stored; a
  *no quote* chip says so.
- **A position reads *not held*.** You gave a security a target before
  holding it. Its drift is the whole target, and its quantity is priced at
  the latest stored quote, whose date its tooltip names.
- **A target is refused when you save.** A target lies between 0 and
  100 % and has at most four decimal places; the message names the row,
  and nothing of the plan is saved until it is fixed.
- **The drift changed when you picked another chip.** Everything and each
  view carry their own plan for the same tree. A dot on a chip marks a view
  with a plan.

Every rule behind these figures is on the look-up pages: [Classifications
and targets](/handbook/classifications-and-targets.html#classifications-targets-and-allocation)
for trees and plans, with
[editing a target plan](/handbook/classifications-and-targets.html#editing-a-target-plan-on-the-classifications-page)
and [plan versions](/handbook/classifications-and-targets.html#plan-versions-duplicate-draft-activate),
and [Wealth](/handbook/wealth.html#wealth-page) for the sunburst, the drift
table and the positions list.

## What comes next

- [Buckets and views](/guides/buckets-and-views.html): give a view a plan of
  its own, or keep a long-term holding out of the steered mix.
- [Connect your agent](/guides/connect-agent.html): your agent reads the
  same allocation and drift over the API, with the indicative quantities
  and the basis they are computed on.
- [Own rules](/guides/own-rules.html): write down the limits you want
  Portfolixir to check for you.
