# Test Review Plan — 2026-12-15

Source: idea row I39, "Put the tests and their stories on trial", lens 3 of
the audit of 2026-11. Lens 1 (security,
`security-review-triage-2026-11-11.md`) and lens 2 (architecture,
`architecture-review-triage-2026-11-24.md`) have run; both name tests that
pin less than they claim, and lens 2's limits end with "Lens 3 measures the
suite". This is the plan for that run: what it asks, how a finding is
confirmed, who reads what, and what it may cost. It is a plan for a
read-only review. The review edits, deletes and files nothing; its output is
a triage like the other two.

**Status: PROPOSED** — adopted by the merge of the planning PR that carries
this file (ADR-0026 step 1: the merge is the signature). A decision in
section 8 that the owner rejects is changed on the PR before the merge.

## What you need to do

1. **Merge to adopt stages 0 and 1** (measurement, calibration and a
   pilot). Both are bounded by counts in section 6 and change nothing in the
   repository but one report.
2. **Say go, or name a ceiling, after the pilot.** Stage 1 ends with one
   table: per lane the measured tokens per unit, the confirmed findings per
   unit, and the projected cost of the full pass. Stage 2 does not start
   before your answer to that table. This is the open question of I41 (the
   cost ceiling for one review run), asked once there is a measured figure
   to answer it with.

Everything else is decided below with its reason and flips by a comment.

## 1. What lenses 1 and 2 already say about the tests

Neither lens looked for test defects. They met them on the way, and the same
five shapes came back:

| Shape | Met as |
|---|---|
| A gate narrower than its claim: a source-reading test that reads a subset, or one spelling, of what its name says it guards | N-78 to N-90 (13 rows); R-139 to R-153 (15 rows), among them a docs gate that read 40 of 166 tool declarations (R-144) and a disposition map whose 23 values could be exchanged with the suite unchanged (R-139) |
| A test that drives a path the product does not take | 27 test calls to a writer entry with no caller in `lib/` (R-030); six test pushes of two events no template sends (R-149); five test files applying an import under a hand copy of the page's prefill, which books what the page refuses (R-055) |
| Two implementations of one rule and no test that compares them | R-035, R-043, R-145; R-048, which Sprint 40's twin gate answers for page figures |
| A test that restates the implementation | a 2,040-line test of 543 substring assertions that repeats the manifest's prose (R-150) |
| A test that depends on the machine | 12 of 6,435 tests failed in the audit's containers for a missing `python3`, `kill` or `git` (lens 2, section 13); the `render_async` flakes #1273, #1587 and #1606 |

Lens 3 looks for these five on purpose, in every area, and adds the two
questions the lenses could not ask: what the suite costs, and which tests
say the same thing twice.

## 2. The suite today, counted

At `f4ce542`, the head of `main` on 2026-12-15. Counts are by `find`, `wc`
and `grep` over `test/`; stage 0 replaces the pattern counts with counts
over the syntax tree.

| | 2026-11-10 (I39's row) | 2026-12-15 |
|---|---|---|
| ExUnit test files | 886 | 1,149 |
| `test` and `property` cases | about 6,180 | 7,726 |
| Lines in test files | about 287,000 | about 376,000 |

The suite grew by 263 files and about 1,550 cases in five weeks. Size is the
price of ADR-0036 and no defect by itself; the growth rate is why the
question is worth asking now.

| Area | Files | Lines | Cases |
|---|---|---|---|
| `test/portfolixir` (contexts, docs and CI gates) | 512 | 163,628 | 3,865 |
| `test/portfolixir_web/live` | 297 | 121,491 | 2,231 |
| `test/portfolixir_web/controllers` | 162 | 52,147 | 848 |
| `test/portfolixir_web`, the rest | 64 | 11,986 | 327 |
| `test/invariants` | 71 | 19,017 | 370 |
| `test/browser` (ExUnit side) | 40 | 7,595 | 67 |

Three more files sit in `test/mix` and at the top of `test/`. Beside them:
39 test files of the MCP companion, and 6,479 lines of support code and
fixtures.

What the first census shows, each a lead and none a finding:

- **509 files hold one to three cases**, 436 hold four to ten, 184 hold
  eleven to thirty, 20 hold more.
- **550 of the 1,149 files do not run `async: true`.**
- **13 files hold a property test.** The other money rules are pinned by
  examples.
- 1,391 assertions match a string against rendered HTML (167 files), beside
  5,749 that use a selector (265 files); 238 lines in 67 files assert on a
  `class` attribute.
- 66 sleeps in 39 files; 38 reads or writes of a process's state through
  `:sys` in 17 files.
- 47 files read `lib/` as text and 29 parse it: the gates of shape one.
- 88 files name no ADR, requirement, issue or sprint.
- The largest test files mirror the largest modules: `docs_test.exs` 5,108
  lines, `portfolio_live_test.exs` 3,692, `imports_live_test.exs` 3,499.

**Time.** On the last green run of `main` (run 49365902467) CI's `test` job
took 15 minutes and its `browser` job 25. A traced run of this commit on a
four-core container, one case at a time, took 914 seconds for 8,092 tests and 18 properties (cases written in a loop count
once above and each here): 373 seconds in the files that run `async: true`
and 540 in those that do not. **The 60 slowest of about 1,100 test modules
take 465 seconds, half of the total**, 27 of them LiveView tests; the 60
slowest cases take 231 seconds, a quarter. 141 cases take more than a second
each and 348 seconds together. Among the slowest are bounds that wait on
purpose (a header timeout of 15 seconds, a source deadline of 10), which a
review has to tell from tests that are slow by construction.

## 3. The questions

1. **What does the suite cost, and where?** Time per area, file and case;
   the serial share; the tests that fail without a defect behind them.
2. **Does every gate check what it claims?** For each test that guards a
   rule by reading source, routes, schemas or documents: what it enumerates,
   against what its name says.
3. **Would the tests notice a wrong figure?** For the money rules (Ledger,
   Fx, the performance walk, IRR, allocation and targets, tax, rounding, the
   importers' appliers, the merge figures): does a changed rule turn a test
   red?
4. **Which tests pin the implementation instead of the behaviour?** Markup
   and class names, a process's private state, a path the product does not
   take.
5. **Which tests say the same thing twice, and at which layer should a
   behaviour be pinned?** A rule that lives in a context and is pinned only
   through a page is slow and loose at once.
6. **Can each test be traced to a story, a requirement or an ADR, and each
   numbered invariant to a test?** Both directions.
7. **What should the story workflow ask for, so the suite grows better?**
   The other six answers, read as rule proposals.

## 4. Method: five rules

The first two lenses were reading work: lens 2 took 28 reader lanes, a
verifier per candidate, 52 second readings and 13 reviewers of the report.
A test's worth can be measured where an architecture's cannot, and that is
what makes this lens cheaper without making it worse.

1. **Measure before reading.** What a script can count, no model reads:
   timings, the lines of `lib/` each test file executes, test bodies and
   helpers that are copies of each other, functions only tests call, events
   no template sends, which test names which ADR. A script is written once
   and runs for nothing. Models judge only what the scripts shortlist.
2. **A finding counts when a run says so**, as in lenses 1 and 2. For this
   lens the run is objective and needs no judgement:
   - a gate is narrower than its claim when a violation written in a
     spelling it does not read leaves it green, and a control it does read
     turns it red;
   - a rule is unpinned when a mutant (a flipped sign or comparison, a
     dropped clause, a day more or less) survives every test that executes
     its line;
   - a test is redundant when every mutant it kills is killed by another
     test, which is then named beside it;
   - a test pins the implementation when a change that keeps the behaviour
     turns it red.

   This is what keeps quality independent of the reader's tier: a weaker
   reader can miss a candidate, it cannot make a false one true.
3. **The smallest tier that passes a calibration reads.** Three tiers, named
   by role because a pushed artifact names no model: *small* (classifies one
   file against a closed rubric, or applies a prescribed change and reports
   red or green), *mid* (designs a violation or judges a survivor, which
   needs the rule understood), *strong* (writes the rubric, labels the gold
   set, reads an S1 a second time, writes the synthesis). Before a tier
   reads a lane it is measured twice:
   - on a gold set of 30 test files, stratified by area, size and census
     signal, that the strong tier labelled first;
   - on the answer key the audit left behind: the gate rows of both triages
     (N-78 to N-90, R-139 to R-153) at the audited commit `e014f284`, where
     each gap is known to exist, with gates of lens 2's "What holds" as
     controls.

   A tier reads a lane when it agrees with the gold labels on nine files of
   ten and finds four known gaps of five. Below that the rubric is sharpened
   once and measured again; below it a second time, the lane goes one tier
   up. During a lane, one unit in twenty is read again one tier up, and the
   lane stops if more than one in ten of those differ.
4. **Sample, then decide.** Every lane runs on a twentieth of its units
   first. The pilot's table (tokens per unit, findings per unit, projected
   total) goes to the owner before the full pass. Each unit has a cap of
   turns; a unit over its cap is written down as a lead and not chased, as
   lens 2 listed its 261 leads. A lane also reads a tenth of the files its
   shortlist left out, so the triage can say how much the shortlist misses
   instead of assuming it misses nothing.
5. **Every number comes from the registry.** Each unit's answer is one
   record in a file, in a fixed shape, written when the unit ends. Tables
   and counts in the triage are generated from those records. Lens 2 had 13
   reviewers hold the finished report against its evidence, every
   hand-written number among it, worked in 226 remarks, and lost its working
   files twice; here a count cannot differ from its evidence, and an
   interrupted run resumes at the first unit without a record.

## 5. Stages and lanes

**Stage 0: measure.** One session, scripts only, on a throwaway copy of the
tree. Output: the measurement report, committed as tables.

| Key | Measures | How |
|---|---|---|
| M1 | Time per case, file and area; the serial share; the 60 slowest | one traced run, parsed |
| M2 | The lines of `lib/` each test file executes; from it: files with no line of their own, files contained in another, domain lines only a page test executes | one serial run under `:cover`, a snapshot per test module |
| M3 | Assertions by kind (selector, text, markup, private state), cases without an assertion, sleeps | a walk over the syntax tree of `test/` |
| M4 | Test bodies, setups and private helpers that are copies or near copies | normalised syntax trees, hashed |
| M5 | Public functions only tests call; `handle_event` clauses whose event no template or hook sends | the compiled call graph against `lib/`, templates and `assets/` |
| M6 | Test file to ADR, requirement, issue and story; each numbered invariant and requirement to the files naming it | text index over `test/`, `epics.md` and `docs/decisions/` |
| M7 | Cases that fail without a change: three runs under three seeds, and the re-run attempts in CI's history on `main` | runs; the Actions API, read only |

**Stage 1: calibrate and pilot.** The rubric, the gold set, the tiers
measured as rule 3 says, each lane on a twentieth of its units. Output: the
cost table for the owner.

**Stage 2: the lanes**, each only as far as the owner's answer allows.

| Lane | Question | Units, from | Reads | The run that confirms |
|---|---|---|---|---|
| G, gates | 2 | every guarding test: `test/invariants`, the source readers of M3, the docs and CI gates; about 120 files | mid | a violation it should catch, and a control |
| F, figures | 3 | mutants generated by script on the money modules, run against the files M2 names for the line; at most 40 mutants a module | no reader for the runs; mid judges survivors | the surviving mutant itself |
| R, redundancy | 5 | pairs from M2 and M4, largest saving in time first; at most 300 pairs | small, both test bodies in one prompt | the kill sets of rule 2 |
| I, implementation | 4 | the files M3 and M5 shortlist, about 250, and a tenth of the rest | small, one file per prompt | for those worth a fix: the behaviour-keeping change |
| T, trace | 6 | the files naming nothing; the invariants and requirements no file names | small for files; mid for an invariant | a search that finds the pin, or does not |
| C, companion and browser | 1, 5 | the companion's suite by tool family and the 40 walks with their time each; about 50 units | mid | what a walk pins that no LiveView test does, by M2 |
| D, design | 7 | the registry, per area; at most five files read per area | strong, one pass per area | none: proposals, each citing the findings it rests on |

Lane G is this lens's risk tier: the severity ladder counts "a gate silently
checks nothing" as S1, and two lenses found 28 narrow gates and pins
without looking for them. Lane F is where the lens is closest to the product's promise that
a figure can be trusted.

**Stage 3: second readings.** One skeptic per S1 and per S2, strong for an
S1 and mid for an S2, whose job is to refute it. An S3 gets none. The S1
are run again on the head of `main` before the triage is written.

**Stage 4: the triage.** `test-review-triage-<date>.md`, in the shape of the
other two: the governing finding, what holds, findings by shape, the
decisions for the owner, the order of work. Three lists are new:

- **the pruning list**: each test proposed for removal beside the test that
  still pins its behaviour and the kill set that shows it. Nothing is on the
  list without that pair (I39's row; `AGENTS.md`, "never weaken a quality
  gate");
- **the unpinned rules**: each surviving mutant that is no equivalent of
  the original, with the one-sentence statement of the missing test;
- **rule proposals** for the story workflow, each with its reason and the
  findings behind it.

## 6. What it may cost

Counted in agent runs per tier, because that is what the method fixes.
Tokens are estimates until stage 1 has measured them.

| | Stages 0 and 1 | Full pass (ceiling) |
|---|---|---|
| Strong tier | the lead; 30 gold labels | the lead; about 10 area passes; a second reading per S1 |
| Mid tier | about 80 runs: the gold set, the answer key, the pilot | about 200: 120 gates, 30 survivor lists, 50 companion and walk units, a second reading per S2 |
| Small tier | about 110 prompts: the gold set, the answer key, the pilot | at most 1,000 one-prompt units: 300 pairs, 250 shortlisted files, 90 from the sample, 88 files naming nothing, the spot checks |
| Scripts, no model | M1 to M7 | the mutants and their runs; every table |

For comparison, lens 2 as its triage records it: at least 267 agent runs (28
reader lanes, 174 candidate verifications, 52 second readings, 13 report
reviews), each of them a reading conversation; the triage records no tier
per run.

For scale: one read of every test file is about 4.3 million tokens (15 MB at
3.5 bytes a token), `lib/` another 2.4 million. No tier reads all of it; the
small tier reads under half of the test files once, in single prompts that
carry no growing conversation.

Three things hold the cost down besides the tiers: a session per stage and
per lane group, so no context grows across the whole review; units that
return a record and three lines, never their reading, to the lead; and the
pilot, after which a lane with a poor yield is cut and named as cut.

## 7. Limits

- The per-file line sets of M2 are noisy where a supervised process runs
  code for another test; they shortlist, and the kill sets decide.
- A surviving mutant can be an equivalent of the original. Telling the two
  apart is judgement, which is why the mid tier reads survivors and an S1
  among them is read twice.
- Mutants are sampled, 40 a module. "No survivor found" is a statement
  about the sample.
- The small tier's recall is measured on 30 files and 28 known gaps, not
  proven.
- Timings are one machine's; CI's are the reference where they differ.
- Findings on a gate that guards a security boundary are held as lens 1's
  "Disclosure handling" orders: named by class in the public triage, in
  full only in the owner's private evidence, until the fix has merged.

## 8. Decisions

Each stands unless flipped by a comment on the planning PR.

- **D-1. The review is read-only and proposes; it removes no test.** A
  removal is a later story with the pruning list's pair in its plan. *Why:*
  a test that failed first stands in for the owner's read (ADR-0036).
- **D-2. Stages 0 and 1 run now, beside Sprint 41; the full pass runs
  before the plan for step 4 of the architecture triage (#1540) is
  written.** *Why:* step 4 builds eight pins and a gate for the seams, and
  lane G says how a pin has to be built to check what it claims; the
  measurement changes nothing and blocks nobody. **To flip:** "after the
  seams".
- **D-3. Mutants are probed on the money modules and the gates only.**
  *Why:* that is where a wrong answer is an S1; elsewhere the redundancy and
  implementation lanes say enough for the price.
- **D-4. No new dependency for the review.** The mutant generator and the
  cover snapshots live in the throwaway copy. Whether mutation probing
  becomes a gate of the project is a finding the triage may propose, not a
  premise of this plan. *Why:* stay in scope; a dependency is a decision.
- **D-5. The companion's tests and the browser walks are in scope**, as
  lane C. *Why:* the `browser` job is CI's slowest, and a walk that pins
  what a LiveView test already pins is the dearest duplicate there is.
- **D-6. I41 is answered for this lens: the strong tier writes the rubric,
  labels the gold set, reads an S1 a second time and writes the synthesis;
  it reads no lane.** *Why:* I41 asks where a stronger model is worth its
  price, and names reading across modules; this lens replaces most of that
  reading by measurement, and a run decides a finding, not the reader.
- **D-7. One commit is fixed at the start of stage 0** and every stage
  reads that commit. *Why:* lenses 1 and 2 had to state for every row
  whether it still stood on a later `main`.

## 9. What "done" means

The triage is on a planning PR; every finding in it has its run; every count
in it is generated; the pruning list has its pairs; the S1 were run again on
the head; held rows are with the owner; and I39's row points at the triage.
