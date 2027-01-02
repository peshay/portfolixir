---
layout: docs
title: Development Guide
description: Local development guide for Portfolixir contributors.
---

# Development documentation

## Purpose

This guide contains the minimum local context needed for contributors. It keeps
the branch changes small and aligned with the project reset scope.

## Local runbook

Start the project with either:

- Docker Compose:

  - `docker compose -f docker-compose.dev.yml up --build` (the development
    stack; the root `docker-compose.yml` is the production release)
  - `docker compose -f docker-compose.dev.yml down -v` to reset local data

  The development stack is a Compose project of its own, `portfolixir-dev`,
  with a database volume of its own (#932), so its reset never reaches the
  database of a production stack in the same checkout. The name is fixed, so
  a second checkout or git worktree on the same host shares that project and
  its volume: give it a project of its own with `-p` (for example
  `docker compose -p portfolixir-dev-2 -f docker-compose.dev.yml up --build`,
  and the same `-p` on its `down -v`), or the second `up` replaces the first
  checkout's containers and its reset deletes the first checkout's data. A development stack
  started before #932 runs under the checkout directory's project instead and
  holds the ports: stop it once before the first start
  (`docker compose -p <project> -f docker-compose.dev.yml down`, where
  `docker compose ls` names the project). Its database stays in that
  project's `portfolixir-postgres-data` volume, the one a production stack in
  this checkout would start on; "Moving off the development stack" in
  [Home Deployment](../home-deployment.html) removes it.

- Phoenix from source, on Elixir 1.18 or newer (CI and both images pin
  1.19.7 on Erlang/OTP 27): `mix.exs` refuses an older Elixir, because the
  suite's async modules share ExUnit groups (`group:`), which exist from 1.18
  on, and the code and the audit tooling need 1.17 (#1132). The database is
  PostgreSQL 15 or newer, with its contrib modules (btree_gist): the
  migrations use `NULLS NOT DISTINCT` and create the `btree_gist` extension.

  - `mix deps.get`
  - `mix ecto.setup`
  - `mix phx.server`

  The development configuration reads `DATABASE_NAME`, `DATABASE_HOST` and
  `DATABASE_PORT` (default `portfolixir_dev` on `127.0.0.1:5432`), `PORT`
  (default `4000`), `PHX_HOST`, `PHX_BIND_ALL`, `PORTFOLIXIR_ALLOWED_HOSTS`,
  `PORTFOLIXIR_BACKGROUND_FETCH` and `PORTFOLIXIR_DEV_DEBUG_ERRORS`; prefix
  every command of a recipe with the same values. Logo discovery, the quote and FX sync, the news feeds'
  fetch and the chain read (Bitcoin's halvings, ADR-0059) run in development
  as they do in production; `PORTFOLIXIR_BACKGROUND_FETCH=off` leaves logo
  discovery, the quote and FX sync, the news feeds' fetch and the chain read
  off, and every demo seed command in `priv/demo/README.md` sets it, as every
  seed demands, so a seed run makes no outbound call. A release reads the same
  switch ([Home Deployment](../home-deployment.html)).

  Debug pages are off: an error is answered by the application's own error
  page, as in a release. `PORTFOLIXIR_DEV_DEBUG_ERRORS=on` compiles Phoenix's
  debug pages into the endpoint for a debugging session; leave it unset on a
  server that runs as an instance. The switch is read when the endpoint is
  compiled, so changing it takes a forced compile with the new value, and a
  server started with another value than it was compiled with refuses to
  boot and names the difference:

  ```bash
  PORTFOLIXIR_DEV_DEBUG_ERRORS=on mix compile --force
  PORTFOLIXIR_DEV_DEBUG_ERRORS=on mix phx.server
  ```

  `mix compile --force` without the variable switches the pages off again.
  The server signs sessions with `SECRET_KEY_BASE` when it is exported, and
  otherwise with a key it generates once into `_build/dev_secret_key_base`;
  no file in the repository holds one.

- The test suite on a database of its own, for a second checkout or git
  worktree running it at the same time: `mix test` neither creates nor
  migrates a database, so create and migrate it once, then run the suite with
  the same name.

  ```bash
  DATABASE_NAME=portfolixir_test_2 MIX_ENV=test mix ecto.create
  DATABASE_NAME=portfolixir_test_2 MIX_ENV=test mix ecto.migrate
  DATABASE_NAME=portfolixir_test_2 mix test
  ```

  `mix ecto.create` under `MIX_ENV=test` creates every test database in
  the libc collation `C.UTF-8`, from `template0` (`config/test.exs`), on
  every machine and in CI, so no test passes in one collation's name order
  and fails in another's (#1475);
  `test/invariants/test_database_collation_test.exs` fails on a test database
  created otherwise. Recreate one with `MIX_ENV=test mix ecto.drop`, then the
  two commands above.

- An async test writes exchange rates no other async test writes: its own
  quote currency (or dates no other test writes for that pair). *Why:* in
  the SQL sandbox a second insert on the same rate key (base, quote, date)
  waits for the first test's transaction to end, and a test that waited
  15 s was cancelled in CI (`57014 query_canceled`, Sprint 23's sprint PR).

- A linked git worktree is created with
  `scripts/worktree.sh add <path> <base-ref> [branch] [--db <name>]`: it
  starts from the base you name, links
  the main checkout's `deps` and `mcp-server/node_modules` (or copies one
  when the worktree's `mix.lock` or `mcp-server/package-lock.json` differs
  from the main checkout's), keeps `_build` its own, writes `/deps`,
  `/_build` and `node_modules` into the shared exclude file, registers the
  gettext merge driver (see "Integrating gettext catalogues" below), and
  prints (or with `--db` runs) the test-database commands above.
  *Why:* in Sprint 22 a worktree commit tracked the `deps` symlink, which
  the `.gitignore` line `/deps/` does not match, and cherry-picking it
  replaced the main checkout's `deps` (Sprint 22 retrospective). The
  pre-commit hook `no-symlinks` refuses any commit that tracks a symlink, and
  CI runs it with every other hook.
  A link is never written through: `mix deps.get`, `deps.update` and
  `deps.clean` first run `scripts/worktree.sh own deps` (`mix.exs`), which
  replaces a linked `deps` with a copy of its own, so a lock changed in the
  worktree is fetched there and not into the main checkout's. npm has no
  such hook: run `scripts/worktree.sh own mcp-server/node_modules` before
  `npm ci` or `npm install` in a worktree.
  *Why:* in Sprint 30 one lane's fetch changed every lane's dependencies
  through the link (Sprint 30 retrospective, carry-forward 9).

## Required local checks

Run the list in `AGENTS.md` at the repository root ("Required Local Checks")
before a PR is opened for review; a draft may be pushed earlier, as that
section says. It is CI's `pre-commit`, `test`,
`quality`, `advisories` and `browser` jobs, so a branch that passes it locally passes them; it is not
copied here, because a copy is what fell behind before (#1022).

The `npm` checks need **Node 26** (the Active LTS line). That version is
pinned in three places that must agree: `actions/setup-node` in CI,
`engines.node` in `mcp-server/package.json`, and the Node 26 base image in
`mcp-server/Dockerfile` (an exact tag pinned by digest) —
`test/portfolixir/toolchain_test.exs` asserts that they do, and that `@types/node`
describes the same major. Running the checks on another
major produces an `EBADENGINE` warning rather than an error; CI is the
authority.

If pre-commit is not installed:

- `pre-commit install --install-hooks`

## Integrating gettext catalogues

- **Every catalogue integration goes through `scripts/merge_gettext.py`**:
  merging or cherry-picking several stories' changes to `priv/gettext`
  (`default.pot`, `errors.pot` and the German `.po` files), never by hand.
  *Why:* Sprint 22 integrated the stories' German catalogues by hand; a
  fuzzy-matched msgid kept an old German text and the merge dropped the
  file's final newline, the sprint's one red CI run (Sprint 22
  retrospective).

  ```bash
  python3 scripts/merge_gettext.py BASE OURS THEIRS        # writes into OURS
  python3 scripts/merge_gettext.py BASE OURS THEIRS -o OUT
  ```

  `BASE` is the common ancestor. The tool unites both sides' msgids, keeps
  every msgstr either side changed, and ends the file with one newline. It
  refuses, exits 1 and writes nothing when both sides changed one msgstr
  differently, when one side deleted an entry the other re-translated, or
  when any entry of the result is flagged `fuzzy`; resolve the named msgid
  and run it again. *Why:* a refusal that names the msgid is cheaper than
  an old translation found on screen.
- **Register it as a git merge driver** in your own checkout, so `git merge`,
  `git cherry-pick` and `git rebase` call it for the catalogues. Both lines
  are local and not committed; a linked worktree shares them.
  `scripts/worktree.sh add` registers them in the common git directory when
  they are absent, so every worktree the helper starts, and the checkout it
  starts from, has the driver; an existing value is kept. By hand, in a
  checkout the helper has not touched:

  ```bash
  git config merge.gettext.name "gettext catalogue merge"
  git config merge.gettext.driver "python3 scripts/merge_gettext.py %O %A %B"
  printf '%s\n' 'priv/gettext/**/*.po merge=gettext' 'priv/gettext/*.pot merge=gettext' \
    >> "$(git rev-parse --git-common-dir)/info/attributes"
  ```

  *Why:* a driver needs a command on the machine, so a committed
  `.gitattributes` line would name a driver that most clones lack; and a
  driver nothing registered was not used: a Sprint 29 session wrote a
  second resolver because the first was not registered (Sprint 29
  retrospective, carry-forward 3).
- **When the driver refuses, merge again from the three stages; never
  `git add` the file as git left it.** Git marks the catalogue conflicted,
  but the working file is exactly ours: theirs' entries are not in it and
  there is no conflict marker to edit. With `PATH` the conflicted
  catalogue, from the repository root:

  ```bash
  git show :1:PATH > base.po     # the common ancestor
  git show :2:PATH > ours.po     # HEAD (in a rebase, the branch rebased onto)
  git show :3:PATH > theirs.po   # the commit being merged, picked or replayed
  # In ours.po or theirs.po, resolve each entry the refusal named: one
  # msgstr on both sides, no fuzzy flag, a deleted entry deleted on both.
  python3 scripts/merge_gettext.py base.po ours.po theirs.po -o PATH
  git add PATH
  rm base.po ours.po theirs.po
  ```

  The refusal prints these steps too. *Why:* the driver writes nothing when
  it refuses, so git keeps ours in place, and "fix the named msgid, then
  `git add`" dropped every entry theirs added (Sprint 30 closing act,
  correctness lens, finding 3).
- **After merging, run `mix gettext.extract --merge`, then
  `mix gettext.extract --check-up-to-date`**, and read its exit status
  directly. *Why:* the tool unites the `#:` references both sides moved, and
  only the extractor knows which of them still point at the code; the check
  is the gate CI runs.

## Measuring before activating a derived value

Which analytics run the `:durable` lifetime is a configuration decision
informed by measurement, never an architectural one
([ADR-0039](../decisions/0039-durable-derived-values.html) §2). The command
that produces the measurement seeds a deterministic synthetic ledger and times
every figure a surface waits on, twice, with the derived layer off:

```bash
DATABASE_NAME=portfolixir_bench mix ecto.create
DATABASE_NAME=portfolixir_bench mix ecto.migrate
DATABASE_NAME=portfolixir_bench mix portfolixir.derived.measure
```

It **writes synthetic transactions**, so point it at a throwaway database as
above — the same convention `priv/demo` uses — and it refuses to run in `:prod`.
It also refuses to seed a database that already holds a portfolio unless
`--write-synthetic` is given, and journals its writes under the system job
`derived_measure`. `--securities`, `--bookings` and `--years` size the ledger;
`--skip-seed` measures whatever is already there.

An analytic that turns out cheap enough not to need a lifetime is a finding and
is printed as one. Record the run in ADR-0039 next to the existing measurement
rather than in a commit message, so the next activation decision has something
to be compared against.

## Upgrade migrations over legacy rows

Tests and CI migrate an empty database; a release migrates the database an
instance already holds, at boot. A migration that adds a CHECK, a NOT NULL, a
backfill, a UNIQUE index, a foreign key or an exclusion constraint to a table
that already exists, or changes the type of a column in it, can therefore pass
every test and still stop an upgrade on a row only an older instance has: a
value the check refuses, a duplicate the index refuses, an orphan the foreign
key refuses, a text longer than the new type holds. So every new migration
that does one of the seven needs a **seeded case**: a test that inserts, with
plain SQL, the rows an instance on an earlier release can hold, migrates to
head and asserts the migrated shape. An index built `CONCURRENTLY` or behind a
cleanup step is no exception, because the cleanup is what the case proves.
`test/portfolixir/seeded_upgrade/rule_test.exs` fails, naming the migration,
until the case exists.

A case uses `Portfolixir.SeededUpgrade`. `from:` is the version the scratch
database is migrated to before the seed (the last migration of the release
whose rows you seed), the seed runs in one transaction with a journal actor
set, and the tag names the migration the case covers. The case takes the tag
from its context and asserts that the upgrade ran that migration, so one that
seeds at the migration's own version fails, and the rule counts no case
without the assertion and none that is skipped:

```elixir
@moduletag :seeded_upgrade

@tag seeded_upgrade: 20_261_002_120_000
test "the new check does not stop the upgrade over a legacy row",
     %{seeded_upgrade: migration} do
  upgrade =
    SeededUpgrade.upgrade!(
      from: 20_260_926_121_500,
      seed: fn db ->
        %{rows: [[id]]} = SeededUpgrade.query!(db, "INSERT INTO ... RETURNING id", [])
        id
      end
    )

  assert migration in upgrade.migrated

  assert %{rows: [[_value]]} =
           SeededUpgrade.query!(upgrade, "SELECT ... WHERE id = $1", [upgrade.seeded])
end
```

Each case gets a scratch database of its own, dropped when the test exits,
so the cases run in the default `mix test` and, on their own, in CI's
`migration-roundtrip` job (`mix test --only seeded_upgrade`). Cases that start
at the same version may share one upgrade in a `setup_all`, when each reads
only its own rows. Prove a new case once by putting the defect back locally
and watching it fail; `test/portfolixir/seeded_upgrade/sprint16_test.exs`
holds the first two.

**A migration that calls application code** runs today's code against the
schema of its own version. A column a later migration adds to a table that
code reads or writes (the journal's `audit_journal` is the usual one) then
stops every upgrade from before that version, and every fresh install too if
the call runs on an empty database. So a new migration does not call
application code: write it with plain SQL, naming only the columns its
version has. A migration that calls it anyway needs one of two answers
(#1015):

- **freeze it**: the migration file itself is immutable (CI rejects any
  change to it), so freeze the code it calls instead, in a module that names
  only the columns of the migration's version and no schema, as
  `Portfolixir.Tax.BuiltinSeed` does for `20260725140000` with the statutory
  data, its columns and its journal write; or
- **pin it**: keep the call and give the migration a seeded case over the
  rows that reach the call, so the later schema change turns that case red
  in the pull request that makes it. The policy-rule author backfill
  (`20260926121500`) is pinned this way, by `sprint16_test.exs`.

The five older migrations that call application code have their answer too
(#1042). The portfolio scope seed of `20260712130000` is frozen in
`Portfolixir.Buckets.ScopeSeed`: it read depots and cash accounts through
today's schemas, and stopped an upgrade from `20260712120000` or earlier over
an instance holding either on `column s0.former_names does not exist`. The
other four are pinned by
`test/portfolixir/seeded_upgrade/app_code_migrations_test.exs`: the
former-name backfill (`20260925150100`), the tax identity normalisation
(`20260925230000`) and the two runs of the asset-class backfill
(`20260523120000` and `20260608120000`). The asset-class backfill is pinned,
not frozen, on purpose: the second run exists to apply newer inference rules,
so an upgrade writes the classes the inference of its own release gives.

## Browser tests

LiveViewTest renders the server's markup and runs no client script, so what
only the browser does (the ⓘ panels closing one another and on a click
elsewhere, Sprint 23 C1) is checked in a real Chromium. A browser test lives
in `test/browser/`, carries `@moduletag :browser`, boots the endpoint on a
free loopback port with Bandit, seeds its world in the shared sandbox and runs
a Playwright script beside it with `node`, which prints one JSON result. The
script leaves every page through the shared wait in `test/browser/settle.js`
(`visit`, `draw`, `follow`, `leave`), which lets a page go only once its loads
have landed: a page left mid-load kills its load's task mid-query, and that
takes the test's shared database connection with it.
`test/invariants/browser_walks_settle_test.exs` refuses a script that
navigates or closes a page without it, and a walk that leaves a live page by a
click or a key outside `follow` fails when it ends. The preview in the dialog
„Widget hinzufügen“ is a live page of its own: a walk waits with `settle`
between two choices there, and before it closes the dialog, for the same reason
(Sprint 46 retrospective, process finding 4). It needs Node, the `playwright` package on Node's module path (`NODE_PATH`) and
its Chromium (`npx playwright install chromium`). Every walk launches through
`test/browser/launch.js`, which starts the `chromium-headless-shell` of the
Playwright release `test/browser/package-lock.json` pins, the browser CI's
`browser` job runs the walks in: a full Chrome lays the shipped Inter out
differently, and a walk that passed there by 3 px failed in CI (Sprint 30
retrospective). A machine that brings its own browser names it in
`PLAYWRIGHT_CHROMIUM_EXECUTABLE`; the walks then measure in that browser,
not in CI's. The first launch of a walk logs which one it was, for example
`launch.js: launched chromium-headless-shell of Playwright 1.65.0, Chromium
158.0.8127.18`. A walk that asks how the app is drawn takes `measuring` from
`test/browser/measure.js`: it opens each page once and files every row under
the question it answers. The layout walks measure
every bar in Inter, the app's font, and in DejaVu Sans, the fallback a device
draws in when the font file cannot load (`test/browser/fonts.js`). The app
ships Inter (`priv/static/fonts/`), and a walk fails unless the page loaded
it from there; DejaVu Sans must be installed on the machine: on Debian or
Ubuntu, `apt-get install fonts-dejavu-core`, as CI's `browser` job does. The tag is excluded by
default (`test/test_helper.exs`), so `mix test`, `mix coveralls` and CI's
`test` job skip it; CI's `browser` job runs only it, as three jobs side by side
that take a third of the files each. Run all of it locally with:

```bash
mix test test/browser --only browser
```

## Scope guardrails

- Use synthetic fixture data only.
- Keep tests free from external network calls.
- Keep financial values in Decimal-backed fields.
- Keep architecture decisions local and explicit to the three domain modules plus web.

## Cross-links

- [Home Deployment](../home-deployment.html)
- [Story Workflow](story-workflow.html)
