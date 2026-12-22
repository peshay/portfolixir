# Contributing to Portfolixir

Keep changes small, tested first, and aligned with the local portfolio tracking
workflow.

All repository artifacts — issues, pull requests, commit messages, ADRs, code
comments, and documentation — are written in English. Translated end-user
documentation keeps English as the source baseline.

## Active Scope

Portfolixir currently focuses on:

- securities;
- portfolios;
- cash accounts;
- securities accounts linked to cash accounts;
- manual buy and sell transactions, plus the broader Portfolio Performance
  transaction kinds needed to round-trip an imported history;
- derived holdings, including moving-average cost basis and unrealized P&L;
- stored quote history;
- security detail price chart;
- classification trees (custom, plus built-in asset-class and currency trees);
- per-category target weights and SOLL/IST allocation with drift;
- multi-currency valuation through stored exchange rates;
- Portfolio Performance CSV/JSON v1 transaction import (preview, then apply);
- JSON API access for supported app functions;
- MCP companion tools that wrap the JSON API.

Out of scope unless a reviewed story explicitly changes it:

- document intake other than the Portfolio Performance CSV/JSON v1 export
  (binary `.portfolio` workspaces, Portfolio Performance XML); broker-PDF
  intake only as ADR-0021's sandboxed, per-broker, preview-then-confirm
  importer;
- broker sync;
- bank sync;
- trading, payment, order, or rebalance behavior;
- LLM features;
- **rule backtesting against stored price history** — level (d) of the scope
  ladder in `AGENTS.md`. *This replaced a blanket "advanced reports" entry on
  2026-08-12: derived metrics, comparison and decomposition, and evaluation of
  recorded decisions are now in scope under that ladder, each shipping with its
  computation basis stated in the API and MCP payload.*
- advanced classifications (e.g. splitting one security across categories with
  partial weights) — **unchanged**; the ladder released the analytics half of
  the old rule, not this one.

## Local Setup

Docker workflow, on the development stack (source mounted, Mix present):

```bash
docker compose -f docker-compose.dev.yml up --build
```

The root `docker-compose.yml` is the production release, an operator's
instance ([Home Deployment](docs/home-deployment.md)); a contributor works on
`docker-compose.dev.yml`, a Compose project of its own, `portfolixir-dev`, with
a database volume of its own, so its reset never reaches a production database
in the same checkout ([Development Guide](docs/development/guide.md) covers a
second checkout). The development setup starts PostgreSQL, the Phoenix app, and
the MCP companion.
Both local bearer tokens must be at least 32 bytes and not a placeholder, or
the app and the companion refuse to start. In `.env`, paste the output of
`openssl rand -base64 48` as each value: Compose reads `.env` literally and
runs no command there. In the shell, export them before `docker compose`:

```bash
export PORTFOLIXIR_API_TOKEN="$(openssl rand -base64 48)"
export PORTFOLIXIR_MCP_TOKEN="$(openssl rand -base64 48)"
```

Reset the development stack's volumes when you need a clean database; this
deletes the development database only, which holds synthetic data:

```bash
docker compose -f docker-compose.dev.yml down -v
docker compose -f docker-compose.dev.yml up --build
```

Host workflow:

```bash
mix deps.get
mix ecto.setup
mix phx.server
```

MCP companion workflow (`--ignore-scripts`: no dependency's install-time
script runs, as in CI; `mcp-server/.npmrc` sets the same for an ad-hoc
`npm install` in that folder):

```bash
npm ci --ignore-scripts --prefix mcp-server
npm run build --prefix mcp-server
PORTFOLIXIR_API_BASE_URL=http://127.0.0.1:4000 \
PORTFOLIXIR_API_TOKEN=replace-me \
node mcp-server/dist/index.js
```

`node` runs the built companion directly: `npm start` prints its own banner on
stdout, where the companion speaks JSON-RPC over stdio.

## Development Workflow

Each user-visible story must move in this order:

1. User Story documented.
2. Functional test written directly below the User Story comment.
3. Test failure confirmed for the expected reason.
4. Smallest implementation code written.
5. API coverage reviewed and updated, or explicitly marked not applicable.
6. MCP coverage reviewed and updated, or explicitly marked not applicable.
7. User documentation reviewed and updated when visible behavior changed.
8. Security audit performed.
9. Required gates run.

Open a PR with a short summary, story-comment evidence, test-first evidence,
API/MCP coverage notes, documentation review note, security audit note, coverage
evidence, and commands run.

## Commit Authorship And Accountability

Every commit is attributed to an accountable human under their own Git identity,
even when an LLM or coding agent produced the change. The agent is a tool; a
person owns the result and takes responsibility for it.

- Configure `git config user.name` / `user.email` to your own GitHub-verified
  identity (for example your `name@users.noreply.github.com` address).
- Do not commit under a bot/agent identity, and do not add `Co-authored-by:`
  lines, or `Model:` / `Thinking level:` / `Claude-Session:` /
  `claude.ai/code/session` footers that credit an AI agent. Record the model and
  reasoning level in the PR description if useful.
- Accountable identities are listed in
  [.github/commit-authorship-allowlist.txt](.github/commit-authorship-allowlist.txt);
  add a contributor by appending their GitHub-verified email.

A `commit-msg` hook (`scripts/check-commit-authorship.sh`) and the "Commit
authorship" CI workflow enforce this. CI re-checks every commit, so the rule
holds even if local hooks are skipped with `--no-verify`.

Use short, scoped branch names. Agent-assisted work may still use a provider
hint, but the commits themselves are authored by the human:

- `agent/<provider>/<topic-slug>`
- `fix/<topic-slug>`, `chore/<topic-slug>`

## Story And Test Format

User-visible stories should start in the test file: the file of the module, page
or route the story changes ([Where a test goes](docs/development/story-workflow.md#where-a-test-goes)).
Keep the story comment close to the test that proves it:

```elixir
# User story:
# As a local portfolio maintainer,
# I want to record a manual sell transaction,
# so that my current holdings reflect the sale.
#
# Acceptance criteria:
# - The sell transaction is stored with Decimal quantity and price values.
# - The holdings calculation subtracts the sold quantity.
test "records a manual sell transaction and updates holdings" do
  ...
end
```

Use `ConnCase` and `Phoenix.LiveViewTest` for visible workflows. Use `ConnCase`
for JSON API routes. Use `DataCase` for schema and context behavior. Use
TypeScript tests in `mcp-server/test` for MCP tools. The first test for a story
should fail before implementation begins.

## API And MCP Coverage

Every new user-visible function must include JSON API and MCP companion coverage,
or the PR must explain why coverage is not applicable.

Since 2026-08-12 the rule also runs the other way: a new **agent-visible**
capability may ship over the API and MCP alone, with no human view, provided the
PR states why — and the human view then lands in the same or the next epic
batch, its absence after that being a close-out finding. Either direction may
lead; neither may be silently skipped. `AGENTS.md` carries the binding wording.

- API routes live under `/api/v1`.
- MCP tools live in `mcp-server/` and wrap the API only.
- Financial values are represented as strings in API and MCP payloads.
- API and MCP auth use local bearer tokens from environment configuration.

## User Documentation

User documentation moves with user-visible behavior. For each story:

- check [README.md](README.md) and any future user-facing docs for consistency;
- update docs when routes, workflows, labels, setup, API/MCP usage, or visible
  behavior change;
- leave docs unchanged for internal-only changes only after explicitly reviewing
  them.

The detailed story workflow lives in
[docs/development/story-workflow.md](docs/development/story-workflow.md).

## UI Changes Are Mocked First

If a story adds a surface, changes a layout or puts a genuine choice of design
before the owner, a **mockup board comes before the code**, and it carries
**comparison options**: at least two argued variants, one of them marked
recommended. A correction to a surface that exists — a fix, a polish line, a
conformance repair — shows **before and after as screenshots of the running
app** on its PR instead.

Boards are HTML artboards under
`_bmad-output/planning-artifacts/design-language/mockups/`, they link the real
`priv/static/app.css` so they show shipped tokens rather than an
approximation, they are rendered to PNG, and they use **synthetic data only**.
The recommendation is the default pick; a comment naming another option changes
it; the story writes the picked anatomy into `design-language/DESIGN.md`.

A change with no rendered difference needs neither. "Too small to show" is not
that case; "the picture is identical" is. `docs/development/sprint-workflow.md`
→ "UI changes are mocked first" carries the full rule and its reason.

## Required Local Checks

The list is CI's `pre-commit`, `test`, `quality` and `advisories` jobs, so a
branch that passes here passes there.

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
```

Two of these behave differently from the rest. `mix dialyzer` builds a PLT on
its first run, so it is slow once rather than every time. `mix hex.audit` and
`mix deps.audit` read a live advisory database, so a green run does not stay
green — a gate that turns red with nobody pushing anything is an advisory
published since, not a regression. CI runs them and the companion's
`npm audit` in a job of their own, `advisories`, so a red feed hides no other
gate.

Install pre-commit itself from the hash-pinned file CI installs from, then the
hooks, once. The install goes into a virtual environment, because the system
Python on current Debian, Ubuntu and Homebrew is externally managed (PEP 668)
and refuses a global `pip install`; on Debian and Ubuntu, `python3 -m venv`
needs the `python3-venv` package. The environment lives outside the checkout,
so neither git nor the image build context ever sees it:

```bash
python3 -m venv ~/.venvs/portfolixir-pre-commit
. ~/.venvs/portfolixir-pre-commit/bin/activate
python -m pip install --require-hashes --only-binary :all: -r .github/pre-commit/requirements.txt
pre-commit install --install-hooks
```

Activate that environment in every shell you commit from or run `pre-commit
run --all-files` in: the hooks run the tools it installed.

The pre-commit setup uses standard hygiene hooks and `mix format --check-formatted`.
Every hook is local and builds no environment of its own: the hygiene hooks
run on `pre-commit-hooks` as the same hash-pinned file pins it, so a new
upload to the package index changes nothing a hook runs (H65). Dependabot
proposes its updates with the rest of that file.

## Test Rules

- Use synthetic data only.
- Do not add real financial data.
- Do not make external network calls in tests.
- Use `Decimal` for financial values.
- Avoid floats for persisted financial values.
- Never use `String.to_atom/1` on external input.

## Branch Naming

Use short, scoped names:

```text
agent/codex/api-mcp-wrapper
fix/security-quote-validation
chore/pre-commit
```

## PR Checklist

- [ ] The user story is written as a comment in the relevant test file.
- [ ] The functional test sits directly below the user story comment.
- [ ] Tests were written before implementation.
- [ ] The new or changed test failed for the expected reason before implementation.
- [ ] API coverage was reviewed and updated, or marked not applicable.
- [ ] MCP coverage was reviewed and updated, or marked not applicable.
- [ ] A mockup board was made before the code for a new surface or layout, a
      correction shows before/after screenshots, or the change has no rendered
      difference.
- [ ] User documentation was reviewed for consistency.
- [ ] User documentation was updated, or the PR explains why no user docs changed.
- [ ] Security audit was performed.
- [ ] `mix format` was run.
- [ ] `mix test` was run.
- [ ] `mix coveralls` was run.
- [ ] `pre-commit run --all-files` was run.
- [ ] `npm test --prefix mcp-server` was run when MCP code or contracts changed.
- [ ] `npm run build --prefix mcp-server` was run when MCP code or contracts changed.
- [ ] No real financial data was added.
- [ ] No external network calls are used in tests.
- [ ] Financial values use `Decimal` where relevant.
- [ ] No external input is converted with `String.to_atom/1`.
- [ ] No import, trading, payment, order, rebalance, or LLM behavior was added.
- [ ] Scope stayed inside the story.

## Commit Style

Use conventional commits:

```text
feat(api): expose security quote history
feat(ledger): record manual trades
fix(portfolios): validate linked cash account
chore(repo): simplify pre-commit hooks
```
