# Portfolixir

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="priv/static/images/logo-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="priv/static/images/logo-light.svg">
    <img alt="Portfolixir logo" src="priv/static/images/logo-wordmark.svg" width="420">
  </picture>
</p>

[![CI](https://github.com/peshay/portfolixir/actions/workflows/ci.yml/badge.svg)](https://github.com/peshay/portfolixir/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/peshay/portfolixir/branch/main/graph/badge.svg)](https://codecov.io/gh/peshay/portfolixir)
[![Elixir](https://img.shields.io/badge/Elixir-Phoenix-4B275F?logo=elixir&logoColor=white)](https://elixir-lang.org/)
[![License](https://img.shields.io/github/license/peshay/portfolixir)](LICENSE)
[![BMad Method](https://img.shields.io/badge/BMad_Method-6.11.0-7c3aed)](https://bmad-method.org)

[![Support via bunq](https://img.shields.io/badge/Support-bunq-00A1E0?style=flat-square&logo=bunq&logoColor=white)](https://bunq.me/ahuservices?description=portfolixir-maintenance-support)

## What is Portfolixir

**A portfolio tracker for you and the LLM agent you run — with far more in
it, always on, and reachable by your agent.**
Portfolixir is an Elixir/Phoenix application that runs self-hosted today, with
two first-class users: you, who own the portfolio, and the LLM agent you run.
It keeps your transactions, holdings, valuation, returns and research notes on
your own machine, and everything it knows is on a screen and behind a local
JSON API and an MCP companion, so your agent reads and books the same figures
you look at. One dataset, one instance, one operator: no tenancy, no cloud, no
broker connection, no advice. It prepares decisions, and you make them.
[Features](https://portfolixir.app/features.html) shows what it does, each
claim with the page that shows it.

## How your data gets in

- **A Portfolio Performance export.** Export your transactions from Portfolio
  Performance as CSV or JSON v1 (a CSV with the German column names the
  importer reads, `Datum;Typ;Wertpapier;…`), drop the file on the Imports page
  (Transactions → Import, `/imports`), read the preview and apply it. The apply
  is atomic, and dropping the same file again books nothing twice.
- **Your bank's or broker's own export, through your agent.** The MCP
  companion's `import_converter` prompt has your agent write a converter that
  runs on your machine and turns the export into a file for the Imports page:
  a Portfolio Performance CSV v1 in the shape above, which carries no ISIN and
  books every row in EUR, or the JSON v1 variant, which the prompt keeps for
  other currencies and for ISINs. Nothing connects to your bank, and the
  converter makes no network call.
- **By hand.** Record a transaction on the Transactions page, or have your
  agent book one at a time over the API or the MCP companion.
- **Broker PDFs: decided, not built.** Reading broker statements in the app is
  decided ([ADR-0021](docs/decisions/0021-pdf-transaction-intake.md)) but not
  built yet.

There is no bank or broker sync, by design. Agents: start at
[https://portfolixir.app/llms.txt](https://portfolixir.app/llms.txt), written
for you. Operators: [Connect an agent](docs/integration/connect-an-agent.md)
has the client configurations to copy.

## Why it exists

It exists because portfolio facts that live *next to* a system rot. Target
weights kept in three places, a note keyed to a taxonomy that died a month ago,
a date that exists only in the text of a scheduled prompt — a stale fact and a
current one look identical there, and only a contradiction downstream reveals
which was which. Giving every such fact a home with an identity, a source and
an age is the goal the project is built toward; the records, classifications
and targets below are the part of it that exists today.

Concretely, it is the place to answer questions like these:

- *Which categories drifted away from their targets, and what would it take to
  correct them?* — the target/actual breakdown with per-category drift and an
  indicative corrective quantity, computed once on the server instead of
  reassembled by hand.
- *How did this position actually do, and what did it cost?* — moving-average
  cost basis, unrealized P&L, and a price chart from local quote history.
- *What did my agent base that on?* — the same figures the agent read over the
  API and MCP, on a page a person can look at, rather than a second pipeline
  that could disagree.

It is not a broker, bank, trading, payment, order, or rebalance platform, and
it never calls an LLM itself: agents call Portfolixir, not the other way round.

Portfolixir is written with LLM coding agents, and every commit is owned by an
accountable human under their own name (see [AGENTS.md](AGENTS.md)).

**Before you run it:** the web UI is open by default and locked by one
variable. Set `PORTFOLIXIR_UI_PASSWORD` for a Compose install: the Compose port
mapping keeps the instance on the host's loopback, but every process on that
host and the stack's other containers reach the web UI. The instance refuses
requests under a foreign `Host` and expects your own reverse proxy in front of
it for anything beyond this machine. There is no upgrade guarantee and no
claim of production readiness. See [home deployment](docs/home-deployment.md)
for what that means in practice.

## What Portfolixir can do

The [features](https://portfolixir.app/features.html) page shows each group
with more pictures and the pages that hold its rules.

### Bookings and import

Bring your history from Portfolio Performance. The preview shows what will be
booked, counted and summed, before anything is booked, and a second import of
the same file books nothing twice. Holdings are derived from the
transactions, never typed in.
[More →](https://portfolixir.app/features.html#bookings-and-import)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/guide-import-preview.en.dark.png"><img src="docs/screenshots/guide-import-preview.en.light.png" alt="The import preview: the counts of a Portfolio Performance export and the table of what the confirm books"></picture>

### Value and performance

Time-weighted return, internal rate of return, contribution per position and
cash flow, per portfolio and per view, every figure with the basis it was
computed on.
[More →](https://portfolixir.app/features.html#value-and-performance)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/contribution.en.dark.png"><img src="docs/screenshots/contribution.en.light.png" alt="Contribution by position: what each position added to the period's result, with the lines no position owns"></picture>

### Allocation and targets

Sort your securities into trees of your own, set target weights and read the
drift, with the indicative quantity that would close it: arithmetic on your
targets, never an order.
[More →](https://portfolixir.app/features.html#allocation-and-targets)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/guide-targets-drift.en.dark.png"><img src="docs/screenshots/guide-targets-drift.en.light.png" alt="Allocation and targets as a list of positions: each with its actual weight, its drift and an indicative quantity under the drift"></picture>

### Dashboards

Put together your own overviews from widgets, or take one of the starters.
Every dashboard follows the view and the period you choose.
[More →](https://portfolixir.app/features.html#dashboards)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/lookup-overview-and-dashboards.en.dark.png"><img src="docs/screenshots/lookup-overview-and-dashboards.en.light.png" alt="The Overview dashboard: the view and period bar above a grid of widgets"></picture>

### Research and your agent

A research log per security that never overwrites, and the MCP companion that
lets your own agent read and book the same figures, under a profile you
choose.
[More →](https://portfolixir.app/features.html#research-and-your-agent)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/lookup-securities.en.dark.png"><img src="docs/screenshots/lookup-securities.en.light.png" alt="The securities list with its filter chips, and one security open on its Overview tab"></picture>

### Data quality and journal

What does not add up is shown, with the way to correct it. Every change to
your financial data stands in the audit journal: who made it, when, and what
stood before.
[More →](https://portfolixir.app/features.html#data-quality-and-journal)

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/lookup-audit-journal.en.dark.png"><img src="docs/screenshots/lookup-audit-journal.en.light.png" alt="The audit journal: every change to the financial data, the newest first, with its filters"></picture>

## See it in action

A quick tour of two dashboards: "Holdings" in each accent colour (violet, teal,
coral) and in dark mode, then "Allocation & targets" with a custom strategy
classification, its actual and target weights and the drift of each category:

![Portfolixir tour: accent colours, dark mode, and target-vs-actual rebalancing](docs/screenshots/tour.gif)

_All screenshots use the synthetic demo dataset in
[`priv/demo/`](priv/demo/) — no real financial data — and show the English
interface in your system's light or dark theme;
[`priv/demo/screenshots.mjs`](priv/demo/screenshots.mjs) regenerates them._

## Quick start

### Prerequisites

- For Docker Compose: Docker Engine 28.3.3 or newer, with Docker Compose. On
  an older engine the loopback-only port mappings do not keep the instance on
  your machine; the home deployment guide's
  [prerequisites](docs/home-deployment.md#prerequisites) say why.
- From source: Elixir 1.18 or newer, which [mix.exs](mix.exs) requires (CI
  runs 1.19.7 on Erlang/OTP 27), and PostgreSQL 15 or newer, with its contrib
  modules (btree_gist): the migrations use `NULLS NOT DISTINCT` and create the
  `btree_gist` extension.
- For the MCP companion run on its own: Node 26.

The first build pulls the pinned base images and downloads Debian packages, Hex
packages from hex.pm and npm packages from the npm registry. Behind a proxy, pass
it into the build with Docker's predefined proxy build arguments (`HTTP_PROXY`,
`HTTPS_PROXY`, `NO_PROXY`; for example
`docker compose build --build-arg HTTPS_PROXY=http://proxy.example:3128`) or the
Docker client's proxy configuration; behind a proxy that intercepts TLS, pass
its CA to the build as the build secret `build_ca`
([Home Deployment](docs/home-deployment.md#prerequisites) shows how, and the
route for a proxy on the host's loopback, for a host that cannot reach
`deb.debian.org`, and for one that reaches no Debian mirror at all).

### Run with Docker Compose

Create `.env` from `.env.example`, readable by you only
(`install -m 600 .env.example .env`), and set the secrets:
`PORTFOLIXIR_API_TOKEN`, `PORTFOLIXIR_MCP_TOKEN` and `SECRET_KEY_BASE` each from
`openssl rand -base64 48`, `POSTGRES_PASSWORD` from `openssl rand -hex 32`, and
`PORTFOLIXIR_UI_PASSWORD`, the web UI's login, from `openssl rand -base64 24` or
a passphrase of at least 12 characters you choose, in single quotes in `.env`
because Compose reads a `$` in an unquoted value as a variable (such a
passphrase holds no single quote, which ends the quoted value, and does not end
in a backslash, which escapes the closing quote): left empty, the web UI is
open and asks for no login. Then build and start the stack in the background;
the command returns once the stack is up (without `-d` it stays attached to the
logs until you stop it):

```sh
docker compose up --build -d
```

Open the app and MCP companion at:

```text
http://127.0.0.1:4000
http://127.0.0.1:4001/mcp
```

The login, at `/login`, asks only for `PORTFOLIXIR_UI_PASSWORD`: there is no
user name. A Portfolio Performance file goes onto the Imports page, at
`/imports`, which the sidebar reaches as Transactions → Import: Import is a
tab of the Transactions area, not an entry of its own.

The development stack (source mounted, Mix present) is
`docker compose -f docker-compose.dev.yml up --build`.

Stop the instance with `docker compose down`; its data stays in its volumes.
`docker compose down -v` deletes them: the database volume
`portfolixir-postgres-data` with every record, and the logo volume
`portfolixir-logos`. Back both up first, while the instance runs, into
`~/portfolixir-backups` outside the checkout
([Backup and restore](docs/home-deployment.md#backup-and-restore) restores
them):

```sh
umask 077
mkdir -p ~/portfolixir-backups
docker compose exec -T db \
  pg_dump -U portfolixir -d portfolixir_prod --format=custom \
  > ~/portfolixir-backups/portfolixir-$(date +%F).dump
docker compose exec -T app tar -C /var/lib/portfolixir/logos -cf - . \
  > ~/portfolixir-backups/portfolixir-logos-$(date +%F).tar
docker compose exec -T db \
  pg_restore --list < ~/portfolixir-backups/portfolixir-$(date +%F).dump \
  > /dev/null && echo "backup reads"
```

Only after it printed `backup reads`, delete:

```sh
docker compose down -v
```

### Run from source

The route for a machine without Docker, or a host where the Compose build
cannot run, for example one that reaches no Debian mirror: a development
server (`MIX_ENV=dev`), not a release, on Elixir 1.18 or newer and a database
you run: PostgreSQL 15 or newer, with its contrib modules (btree_gist).

`mix` reads no `.env`: export what the server needs in the shell you run the
commands below from. Set them before `mix ecto.setup`, which creates and
migrates the database they name; `mix phx.server` reads the rest. The database
is named by `DATABASE_NAME`, `DATABASE_HOST` and `DATABASE_PORT` (default
`portfolixir_dev` on `127.0.0.1:5432`), and the server connects to it as
user `postgres` with password `postgres`, which `config/dev.exs` fixes: no
variable changes them. Only a release reads `DATABASE_URL`. The server listens
on loopback, on `PORT` (default `4000`), and its web UI asks for a login only
when `PORTFOLIXIR_UI_PASSWORD` is exported before `mix phx.server`. This route
requires it: without it the UI is open to every process on the machine
(`SECURITY.md`). The server signs sessions with a key of its own, which no
file in the repository holds: `SECRET_KEY_BASE` when you export one (at least
64 bytes, as a release asks), otherwise a key it generates on its first start
into `_build/dev_secret_key_base`, a file git does not track and only you can
read. It serves no debug pages unless it was compiled and started with
`PORTFOLIXIR_DEV_DEBUG_ERRORS=on`, which is for a developer at work, not for
an instance.
The `read` below sets it: type a password of at least 12 characters at its
prompt (bash or zsh), which neither shows it nor keeps it in the shell's
history. `/api/v1` and the MCP companion share one bearer token,
`PORTFOLIXIR_API_TOKEN`; keep its value for the companion.

```sh
export DATABASE_NAME=portfolixir_dev DATABASE_HOST=127.0.0.1 DATABASE_PORT=5432
export PORT=4000
read -rs PORTFOLIXIR_UI_PASSWORD && export PORTFOLIXIR_UI_PASSWORD
export PORTFOLIXIR_API_TOKEN="$(openssl rand -base64 48)"
```

Where nobody types at a prompt, as in a script or an agent's shell, replace
the `read` line: generate the password once into a file only you can read,
outside the checkout, and export it from there. Neither line holds the
password, and the file is where you read it for the login:

```sh
(umask 077 && openssl rand -base64 24 > ~/portfolixir-ui-password)
export PORTFOLIXIR_UI_PASSWORD="$(cat ~/portfolixir-ui-password)"
```

Then, in the same shell:

```sh
mix deps.get
mix ecto.setup
mix phx.server
```

Open the URL the server prints, `http://localhost:4000` at the default
`PORT`; the login is at `/login`. With another `PORT`, give the companion's
`PORTFOLIXIR_API_BASE_URL` the same port.

`mix phx.server` keeps the shell; Ctrl+C twice stops it. To keep the shell
instead, start the server in the background in place of that last line, with
its output and its process id in files outside the checkout:

```sh
nohup mix phx.server > ~/portfolixir.log 2>&1 < /dev/null &
echo $! > ~/portfolixir.pid
```

The log shows `Running PortfolixirWeb.Endpoint` once it listens, and
`kill "$(cat ~/portfolixir.pid)"` stops it.

### API and MCP

`/api/v1` and the MCP companion share one bearer token: for Compose,
`PORTFOLIXIR_API_TOKEN` in `.env`; from source, the one you exported above
before `mix phx.server`.

Run the MCP companion separately when you do not use Docker Compose.
`npm ci` installs exactly the versions in `package-lock.json`, and
`--ignore-scripts` keeps every dependency's install-time script from running,
as CI's install does. It speaks MCP over stdin and stdout, so an MCP client
usually starts it itself (see "Connect your agent" below):

```sh
npm ci --ignore-scripts --prefix mcp-server
npm run build --prefix mcp-server
PORTFOLIXIR_API_BASE_URL=http://127.0.0.1:4000 \
PORTFOLIXIR_API_TOKEN="<the same token>" \
node mcp-server/dist/index.js
```

`node` runs the built companion directly: `npm start` would print its own
banner on stdout before the companion's first JSON-RPC message. In a shell
where Node's proxy is on (`NODE_USE_ENV_PROXY=1` or `--use-env-proxy`), also
set `NO_PROXY=127.0.0.1,localhost`: the companion refuses to send its API
calls, and the token with them, through a proxy, and stops naming `NO_PROXY`.

### Connect your agent

[Connect an agent](docs/integration/connect-an-agent.md) has the MCP client
configurations to copy, for stdio and for the Compose stack's HTTP companion,
and the companion's variables. Pick a profile with `PORTFOLIXIR_MCP_PROFILE`:
`read`, `book` or `full` (the default); a profile narrows the companion, not
the API token. For the Compose stack's companion, put
`PORTFOLIXIR_MCP_PROFILE=book` in `.env` and recreate the service with
`docker compose up -d mcp`. Then ask the agent to run the `first_setup`
prompt.

## Development

Common local checks:

```sh
mix format
mix test
pre-commit run --all-files
npm test --prefix mcp-server
npm run build --prefix mcp-server
```

Install pre-commit once per checkout:

```sh
pre-commit install --install-hooks
```

## Documentation

- [docs](docs/index.md)

- Product documentation
  - [Product docs home](docs/index.md)
  - [Features](docs/features.md): what it does, in six groups with pictures,
    and what it is not
  - [Product feature documentation](docs/product-documentation.md)
  - [Home Deployment](docs/home-deployment.md)
- Integration documentation
  - [API and MCP](docs/integration/api-and-mcp.md)
  - [Connect an agent](docs/integration/connect-an-agent.md)
  - [llms.txt](docs/llms.txt), the entry written for agents
- Architecture documentation
  - [Architecture overview](docs/architecture.md)
  - [Architecture decisions (ADRs)](docs/decisions/index.md)
- Development documentation
  - [Story workflow](docs/development/story-workflow.md)
  - [Developer guide](docs/development/guide.md)
- [CONTRIBUTING.md](CONTRIBUTING.md)
- [AGENTS.md](AGENTS.md)

## Safety

Use synthetic data for development and tests. Do not commit real account
numbers, broker statements, wallet addresses, personal names, or private
portfolio files.

Tests must not make external network calls.

## Governance

- Contribution guide: [CONTRIBUTING.md](CONTRIBUTING.md)
- Security policy: [SECURITY.md](SECURITY.md)
- Code of conduct: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- AI-agent guide: [AGENTS.md](AGENTS.md)
- License: [LICENSE](LICENSE)

## Support

If this app is useful to you, you can [support its ongoing maintenance via bunq](https://bunq.me/ahuservices?description=portfolixir-maintenance-support). Support is voluntary and appreciated, but does not create any entitlement to support, features, consulting, an SLA, or invoice-based work.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).

### Third-party notices

- **Inter**, the typeface the web UI draws in, ships with the app as
  variable woff2 files in `priv/static/fonts/` (from
  `@fontsource-variable/inter` 5.3.0). Copyright 2016 The Inter Project
  Authors (<https://github.com/rsms/inter>), licensed under the SIL Open Font
  License 1.1: see [priv/static/fonts/OFL.txt](priv/static/fonts/OFL.txt),
  which the instance also serves beside the fonts at `/fonts/OFL.txt`.
