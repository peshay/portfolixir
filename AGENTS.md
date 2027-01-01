# AGENTS.md

The rules for every coding agent working on Portfolixir, and their single
source of truth. Claude Code, Codex, Copilot, Cursor and Gemini CLI read it
directly. **Do not add a `CLAUDE.md` or `CLAUDE.local.md`** (`/init` creates
one). *Why:* Claude Code reads `AGENTS.md` only while neither exists in the
working directory or above it, and a second file is a second copy to drift
(Claude Code docs, "How Claude remembers your project" → AGENTS.md).

**Every rule carries its reason** (*Why*) and its source. Justify an action by
the reason, not by the rule. When a reason no longer holds, propose changing
the rule in a PR with the new reason; do not follow it blindly or quietly
ignore it. A new rule lands only with its reason; *(inferred)* marks a reason
not yet recorded. *Why:* a rule whose reason is known can be questioned and
waived correctly, and a model follows an instruction better when it knows the
goal (the owner's restructuring of this file on 2026-10-08, commit
`ba2187a2`, the day of ADR-0026's amendment, which does not record it). **A
fact in a rule found wrong** — a count, a source, a path — is corrected by the
sprint's maintenance lane with its evidence; what a rule asks changes only
through a reviewed plan or PR. *Why:* in Sprint 13 an agent knew the check
list was short and left it for three batches, because it read the list as
not its to edit (Sprint 13 retrospective; the rule review of 2026-11-12).

**This file stays short; procedures are read when they apply.** *Why:* it loads
into every session, long instruction files are followed less well, and Codex
reads only the first 32 KiB, which once cut off the security and authorship
sections. Procedures: [sprint workflow](docs/development/sprint-workflow.md)
(planning, the sprint PR, closing act, close-out, owning a PR, UI boards, the
fix lane, risk tier, issues) and [story workflow](docs/development/story-workflow.md) (the
nine test-first steps); also the [development
guide](docs/development/guide.md), [CONTRIBUTING.md](CONTRIBUTING.md) and
[SECURITY.md](SECURITY.md).

**Sources:** `ADR-NNNN` is `docs/decisions/NNNN-*.md`; "brief" and "addendum"
are `_bmad-output/planning-artifacts/briefs/brief-portfolixir-2026-08-12/`;
"PRD" is
`_bmad-output/planning-artifacts/prds/prd-portfolixir-2026-06-12/prd.md`;
plans, retrospectives and the close-out log (`sprint-status.yaml`) are in
`_bmad-output/implementation-artifacts/`; the requirement registry is
`_bmad-output/planning-artifacts/epics.md`.

## What Portfolixir is

A portfolio tracker with **two first-class users: the operator, and the LLM
agent the operator runs.** Everything it knows is reachable through the JSON
API and the MCP companion, and visible on a screen. One dataset, one instance,
one operator: no tenancy, no broker; always on, and reachable by the
operator's agent. It runs self-hosted today; that is how it runs, not what it
is. *Why:* figures kept next to the system drifted within days, and the agent
recomputed what the server could have handed over (product brief 2026-08-12;
PRD §1–2); "self-hosted" was stated as identity too hard, and a hosted
instance per operator stays possible without tenancy (I46, the owner,
2026-11-19; I19).

Its scope is auditable local records: securities, portfolios, depots linked to
cash accounts, the Portfolio Performance transaction kinds and their import,
holdings derived from transactions, quotes and charts, classification trees,
multi-currency valuation through stored EUR-hub rates, target weights with
drift, and a per-security research log that is never rewritten (ADR-0044).
Stories and commits stay small; a sprint PR is large and briefed. *Why:* the
figures can be trusted only because they reproduce from the ledger (ADR-0004);
verification, not code, is the bottleneck (ADR-0026).

## Hard Rules

- **Test first.** Write the test, see it fail for the expected reason, then
  write the smallest code that passes, as the [story
  workflow](docs/development/story-workflow.md) orders it. *Why:* the owner
  does not read code, so a test that failed first stands in for that read (PRD
  §1 "Stakes and quality bar"; ADR-0036).
- **Stay in scope.** Work only on the requested story, sprint or fix and add
  no adjacent feature. Record a defect found on the way at once, by its
  severity: an S1 (money, ledger, security, a gate that checks nothing) or
  an S2 in code the diff reaches as a new issue, anything else as a line on
  its screen's polish list; a new idea goes into the idea list. None of
  them is solved opportunistically. *Why:* every change stays reviewable
  against a decision, and a session's memory ends with it while an issue or
  a list row does not; filing every finding as its own issue made each
  sprint's reviews grow the backlog faster than the sprint closed it
  (ADR-0022, Context; E17–E19 retrospective §5; ADR-0042, amendment of
  2026-10-27; ADR-0026, amendment of 2026-11-01).
- **Do not silently change architecture decisions**; amend the ADR. *Why:* the
  owner reviews decisions, not diffs, so a decision changed in code is changed
  unreviewed (ADR-0026 step 1).
- **Use `Decimal` for money, quantities, prices, fees, taxes and FX rates;
  never persist a float.** *Why:* binary floats cannot represent decimal
  amounts, and the drift is unacceptable in auditable records (ADR-0003).
- **Make no external network call in a test; use synthetic fixtures and fake
  providers.** *Why (inferred):* tests stay deterministic and offline, and no
  token or data leaves the machine (ADR-0005, Consequences).
- **Never create atoms from external input with `String.to_atom/1`.** *Why
  (inferred):* atoms are never garbage-collected, so input-made atoms can fill
  the atom table and stop the VM (Sobelow flags it).
- Do not implement document intake (binary `.portfolio`, PP XML), broker sync,
  bank sync, trading, payment, order, rebalance, or LLM behavior unless a
  reviewed story explicitly changes scope. The Portfolio Performance CSV/JSON
  v1 import flow is an in-scope exception. Broker-PDF transaction intake is
  also an in-scope exception per ADR-0021, constrained to a sandboxed,
  text-extraction-only, per-broker, preview-then-confirm importer (binary
  `.portfolio` intake stays out of scope). Display-only rebalancing hints are
  an in-scope exception per ADR-0023: computing and showing indicative
  corrective quantities next to the allocation drift is allowed, but anything
  that creates, stores, or transmits an order remains forbidden. *Why:* each
  needs a decision not yet taken — sync stores bank credentials, PDFs are
  hostile input, an order or an in-app model would make the system act instead
  of prepare (PRD §4 gate table; ADR-0021; ADR-0023). Why the binary
  `.portfolio` format stays out is not recorded.
- Analytics scope follows the **scope ladder** (ADR reference: identity gate
  B3.1), which replaced the blanket "no advanced reports" rule:
  - **(a) derived metrics** per security and per view — moving averages,
    volatility, drawdown, momentum, distance to extremes: **allowed**;
  - **(b) comparison and decomposition** — benchmark, contribution analysis,
    factor/sector/region exposure: **allowed**;
  - **(c) evaluation of decisions** — prediction calibration, rule evaluation,
    signal quality: **allowed**;
  - **(d) backtesting rules against stored price history: forbidden**, behind
    its own decision gate;
  - **an analog band** for a coming event — the range that the stored past
    cycles' intervals and factors give when applied to the current anchors,
    with n and both ends shown, never a single date or price and never
    fitted: **allowed** (ADR-0060). A caller who wants a single figure
    records an ADR-0055 prediction.
  Level (c) scores what was recorded before its outcome was known; level (d)
  replays a counterfactual. If an analytic needs a history in which the rule
  was already there, it is (d). Scoring an analog band's rule on past cycles
  is such a replay, so it is (d). *Why:* the blanket rule was drawn before
  anyone knew where the line was; a replay manufactures a history the rule
  never ran against; the analog band has its own entry because a projection
  is none of (a)–(d), and a band that shows its n and both ends says how
  little two or three cycles support, where a single figure would hide it
  (PRD §4 "Scope ladder"; ADR-0049 §4; ADR-0060 §8).
- Every metric in (a)–(c), and every analog band, must state its **computation basis** in its API and
  MCP payload: input series, window, reference series or benchmark where one
  exists, and the treatment of gaps. Review-blocking; a doc page does not
  satisfy it. An MCP answer may carry the short basis: every fact of this
  answer stays (window, series, reference, counts of gaps), the sentences
  that are the same in every answer are named, and `basis: "full"` brings
  them. *Why:* a metric whose basis is unstated cannot be checked by
  anyone, human or agent (brief addendum, "Every metric documents its
  computation basis"); the sentences were 80 to 90 % of a performance answer
  and were sent again with every call (ADR-0054, amendment of 2027-01-01).
- **Advanced classifications stay out of scope** — stored partial-weight
  assignments of one security to several categories (`CONTRIBUTING.md`). Level
  (b) may *report* a factor, sector or region breakdown from data the catalog
  already holds; a decomposition that needs such weights needs its own
  decision. *Why:* partial weights change the data model, not a report, and no
  decision has opened them (PRD §4).
- Gated, and none of them openable by citing the ladder: rule backtesting
  (level (d)); data acquisition beyond quotes, FX, ADR-0056's news feeds and
  ADR-0059's chain source (B3.3); push delivery to external endpoints
  (B3.7); a local model beyond ADR-0021's PDF-intake path (B3.8). *Why:*
  B3.3 needs a design for sources, failures and retention, which ADR-0056
  gave news feeds and ADR-0059 one chain source, B3.7 brings request
  forgery and stored secrets, and B3.8 should stay rare because
  deterministic code comes first (brief addendum, "Parked, with reasons").
- **Permanent non-goals — identity, not backlog**, and no capacity argument
  reopens them: no **order-placing** broker connection, no order creation or
  transmission, no automated trading or payment, no advice, no raw news
  archive, no external LLM calls from the app. The system prepares decisions;
  the operator executes them. Two precisions that narrow ambiguity without
  permitting anything new: the ban is on a connection that can *act* — place,
  modify or transmit an order, or move money, so **read-only** acquisition
  stays permitted in principle and gated in practice (Phase 3, still forbidden
  here until its ADR lands); and "no advice" does not retract ADR-0023's
  display-only rebalancing hints, which are arithmetic beside a drift figure.
  **Advice** is an output that tells the operator what to do — buy, sell,
  hold, wait, or a rating that stands for one; a figure with its computation
  basis stated is not advice, and `metrics_carry_no_verdict_test.exs` keeps
  verdict words out of every metric payload (the rule review of 2026-11-12;
  ideas I6 and I8).
  *Why:* they are what the product is: intelligence stays outside and
  replaceable, and the operator stays the one who acts (product brief, "Scope";
  PRD §1 "Cornerstone principle").
- **Machine-extracted data is a proposal until confirmed.** Anything extracted
  from an unstructured source carries its source link and a `machine_generated`
  marker and lands only after a human or an agent confirms it — the
  preview-then-apply shape the Portfolio Performance import uses. Independent
  of whether a local model is ever adopted. *Why:* an extractor can invent, and
  nothing it produces may land silently (PRD NFR-10).
- **Do not claim production readiness.** *Why:* there is no upgrade guarantee
  and one maintainer (launch readiness, Sprint 19).
- **Public files are normal, readable multiline files.** *Why (inferred):* a
  one-line or generated-looking file hides its changes from review; the
  pre-commit hooks guard line endings and invisible Unicode.
- **Write every repository artifact in English** — issues, PRs, commit
  messages, ADRs, code comments, documentation; the German docs translate the
  English source. *Why (inferred):* a public repository with one working
  language for agents and reviewers (PRD NFR-7; ADR-0014).

## Privacy And Disclosure

This repository is public. **Never commit anything that describes a real
person's private life or finances**, in any artifact: code, tests, fixtures,
docs, ADRs, commit messages, and above all agent output (`_bmad-output/` plans,
session notes, reviews). That means:

- no real portfolio data — balances, net worth, invested capital, performance
  figures, credit lines, positions, transactions; synthetic data stays
  synthetic all the way down, including its description;
- no names of household members, partners, children or pets; use placeholders
  such as `Family` or `Guest`;
- no personal banking relationships or private tooling (naming a provider as a
  generic integration target is fine);
- no local machine details: home paths, usernames, hostnames, internal IPs;
- no personal agent state: `_bmad/config.user.toml`, `_bmad/memory/**`
  (gitignored; never force-add).

Scrub session artifacts before committing; when in doubt, leave it out. *Why:*
agent sessions routinely surface real data, and Git history cannot be cleaned
afterwards — a rewrite breaks every clone and never reaches copies already
fetched; five committed records had to be scrubbed in Sprint 16 (Sprint 16 plan
D-11; [SECURITY.md](SECURITY.md)).

## Commit Authorship

Every commit is authored by the accountable human under their own GitHub
identity (`user.name`/`user.email`, ideally the `…@users.noreply.github.com`
address listed in `.github/commit-authorship-allowlist.txt`), even when an
agent wrote it. Never a bot or agent identity, never a `Co-authored-by:` that
credits an AI, never `Model:`, `Thinking level:`, `Claude-Session:` or
session-URL footers. A `commit-msg` hook and the "Commit authorship" CI
workflow enforce it; do not work around them. The PR description names the
agent that wrote it, and its model where the agent's environment allows (Claude
Code on the web forbids a model name in a PR body). *Why:* a person owns the result
and answers for it; the rule was re-examined and kept (Sprint 17 plan D-10;
`scripts/check-commit-authorship.sh`), and CI re-checks because a local hook
can be skipped. Honesty about how the code is written rests on the
README's line and the PR's (Sprint 17 plan D-10); the model is optional, as
`CONTRIBUTING.md` already said ("if useful"), because a mandatory one
contradicted an environment the owner runs (owner, 2026-11-07).

## Security Boundaries

- **No secrets in source**; the API and the MCP companion authenticate with
  local bearer tokens from the environment. *Why:* the repository is public, so
  a committed key is a leaked key ([SECURITY.md](SECURITY.md);
  `test/invariants/scope_b1_no_stored_credentials_test.exs`).
- **No `.env` writing from the web UI.** *Why (inferred):* the UI runs without
  a login unless one is configured (ADR-0045), so a UI that writes `.env` would
  let anyone who reaches it change the secrets.
- No external LLM calls, orders, payments or trading: see Hard Rules.

## Architecture

- **A modular Phoenix monolith**: one context per domain under
  `lib/portfolixir/` (Catalog, Portfolios, Ledger, Imports, Knowledge,
  Lifecycle, Tax and the rest), the web layer in `lib/portfolixir_web/`, and
  `mcp-server/`, a TypeScript MCP companion. Contexts never depend on the web
  layer, except the exceptions `test/invariants/context_web_boundary_test.exs`
  registers with their reasons: the one Gettext backend, and the OTP boot in
  `Portfolixir.Application` and `Portfolixir.Release`. *Why:* a single-user
  tool gains nothing from services but overhead, and clear seams keep the
  domain testable (ADR-0001); the rule review of 2026-11-12 found the text
  contradicted by those references, with no check on this direction, so the
  test now holds it.
- **MCP tools call the public JSON API only** — never the database or the
  Elixir contexts. *Why:* one integration contract and no second data path
  around the API's validation and auth (ADR-0002;
  `test/invariants/scope_b2_companion_egress_test.exs` reads the
  companion's source, `mcp_dependency_allowlist_test.exs` its manifest).

## API And MCP Coverage

- **Coverage runs both ways.** A new user-visible function gets API and MCP
  coverage, or the PR says why not. A new agent-visible capability may ship
  over API and MCP alone, with the reason stated, when its human view lands in
  the same or the next sprint; a missing view after that is a close-out
  finding. *Why:* both users are first-class, and without the deadline the rule
  decays into "agent only, forever" (brief addendum, "API and MCP Coverage
  becomes symmetric").
- **Endpoints live under `/api/v1`; financial decimals are strings** in API
  responses and in MCP tool schemas. *Why:* JSON numbers become binary floats
  in most clients and lose cents (ADR-0003).
- **The MCP companion also installs and runs on its own, outside Docker
  Compose**; the Compose file's `mcp` service is one way to run it, and CI's
  compose smoke test calls a tool through it. *Why (inferred):* MCP clients
  start it themselves as a local process (connect an agent).

## How Work Is Done

- **A sprint is a plan the owner signed and one sprint PR.** The signature
  is the merge of a planning PR, or the owner's order in the session ("build
  it"); on an order the plan and its ADRs are the sprint PR's first commits,
  and no planning PR waits. Each story is built by an agent with a fresh
  context; the lanes are commit groups, and a one-page retrospective is the
  last commit. A sprint has about 80 commits at most; a plan that expects
  more is cut in two. *Why:* two owner touchpoints per sprint instead of five
  (ADR-0026, amendment of 2026-10-08; [sprint
  workflow](docs/development/sprint-workflow.md)); GitHub refuses to
  rebase-merge more than 100 commits, and the cap of 40 had spread one area
  over four sprints (the owner, 2027-01-01; ADR-0026, amendment of that day,
  which withdraws the cap of 2026-11-30).
- **A correction goes on the fix lane, not into a sprint**: a defect or a
  surface that behaves wrongly, named to a free session, becomes one small
  PR with the failing test first, the checks below once before the push and
  before/after screenshots; no plan, board, retrospective or registry
  entry. Never a new feature, a migration or risk-tier work; see the sprint
  workflow's "The fix lane". *Why:* no path existed for a correction, so a
  one-rule repair owed a sprint's whole procedure and waited for one; the
  lane keeps the test and the gates, which stand in for the human read
  (owner, 2026-11-30; ADR-0026, amendment of 2026-11-30).
- **An idea is recorded, not built**: it goes into the idea list with a
  status, an agent triages it, and it is built only once worked out; see the
  sprint workflow's "Ideas". *Why:* ideas built as first read were built
  worse than after one conversation (ADR-0042, amendment of 2026-10-27).
- **A new surface or layout is mocked on a board before it is built and
  shown running after its first slice; a correction shows before and after
  as screenshots.** Risk-tier work gets its own commit group and
  verification pass, and issues are thin pointers: see the sprint workflow
  for each rule and its reason.
- **A PR you open is yours until it is merged or closed**: subscribe to its
  events as soon as it exists (never offer to and wait for a yes), drive CI to
  green, keep it current with `main`. Never weaken a quality gate (a time
  bound only after its cause is found, see the sprint workflow), never fix
  outside the PR's scope, and **merge only on the owner's word** for that PR
  or sprint, with every check green. *Why:* an offer declined by silence
  leaves the PR unwatched, and a lapsed watch makes no noise (Sprint 10
  retrospective); the gates stand in for the human read (ADR-0026,
  "Compensating controls"; ADR-0036), and the merge is the owner's acceptance
  (ADR-0026 step 4), which the owner can also say in the session, as for
  Sprints 42 to 44.
- **On your own branch and its PR, rebase onto `main`
  and push with `git push --force-with-lease` without asking**, for the
  rebase and for the history cleanup before promotion; never on `main` or on
  a branch someone else pushed to. *Why:* `main` requires a linear, current
  branch, so a sprint PR cannot be promoted without it, and Sprint 25's PR
  sat conflicting and without CI for hours while the session asked; the
  owner granted it standing on 2026-11-06 (Sprint 25 retrospective).
- **Ask the owner only what only the owner knows**: a fact on the owner's own
  instance, a change to how stored money data is booked or corrected, scope and
  non-goals. Decide everything else with its reason, flippable by a comment,
  and open every plan and PR body with "What you need to do". *Why:* the
  owner's attention is the scarcest resource (ADR-0038; ADR-0026, amendment of
  2026-10-08).
- **Branches** are `agent/<provider>/<topic>`, a sprint
  `agent/<provider>/sprint-<N>`; `codex/<topic>` is legacy. A branch the
  agent's environment assigns to the session (Claude Code on the web:
  `claude/<name>`) is used as assigned and is the agent's own branch. *Why
  (inferred):* the name shows which agent made a branch; *why the
  exception:* an environment that pushes only to its assigned branch would
  otherwise break the rule on every session (owner, 2026-11-07). **For a
  stacked sprint, the session may push branches named `<its branch>-<lane
  group>`** (for example `claude/<name>-pr2`), each the base of the next,
  as a standing grant (owner, 2026-11-12). *Why:* without it an environment
  that pushes only to its assigned branch cannot stack, and Sprint 28's PR
  reached 102 commits.
- **Stop the moment the owner says stop.**

## Required Local Checks

Run these before a PR is opened for review and before every push to one that
is; `scripts/gates.sh` runs them all at once, in parallel parts. A **draft**
may be pushed once the suite and the hooks are green, and CI runs the list on
it while the work goes on. Between pushes, a commit runs the tests its change
touches. *Why the draft:* the sprint PR opens as one with its first commit, and
while lanes build on the same machine a full run slows them and trips the
walks' time bounds, where CI has machines of its own (Sprint 45). The list is CI's
`pre-commit`, `test`, `quality`, `advisories` and `browser` jobs, so a branch
that passes here passes there. *Why:* a shorter list omitted eight of CI's checks, and a
batch that skipped two of them cost a round (Sprint 13 retrospective); one
run takes most of half an hour, so a run per commit was a rule no sprint
kept (ADR-0026, amendment of 2026-11-30).

```bash
mix format
mix compile --force --warnings-as-errors
mix gettext.extract --check-up-to-date
mix test
mix coveralls
mix credo --strict
mix sobelow --skip --exit --no-config
mix dialyzer --format short
mix deps.unlock --check-unused
mix hex.audit
mix deps.audit
pre-commit run --all-files
npm test --prefix mcp-server
npm run build --prefix mcp-server
npm audit --audit-level=high --prefix mcp-server
npm audit --audit-level=high --prefix test/browser
mix test test/browser --only browser
```

`mix dialyzer` builds its PLT once, slowly. `mix hex.audit` and `mix
deps.audit` read a live advisory database, so a gate can turn red with nobody
pushing: that is a new advisory, not a regression. The browser tests need
`npm ci --prefix test/browser` and that Playwright's Chromium (`npx --prefix
test/browser playwright install chromium`); the walks launch its
`chromium-headless-shell`, as CI does, and log which browser they launched.
A machine with a Chromium of its own names it in
`PLAYWRIGHT_CHROMIUM_EXECUTABLE`, and then measures in that browser, not
CI's. The layout walks measure
every bar in Inter, which the app ships, and in DejaVu Sans, which the
machine needs (`fonts-dejavu-core` on Debian or Ubuntu, as CI installs it;
`test/browser/fonts.js` fails a walk without it, or when the page did not
load its own Inter). Install the hooks with
`pre-commit install --install-hooks`.
