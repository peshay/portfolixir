# Test Review, Stages 0 and 1: Measurement and Pilot — 2026-12-21

Source: `test-review-plan-2026-12-15.md` (idea row I39, lens 3 of the audit of
2026-11). This is the output that plan names for its stages 0 (measure) and 1
(calibrate and pilot), with the cost table its section 5 owes the owner. Every
stage read one commit, `b099553`, the head of `main` on 2026-12-21. Nothing in
`lib/` or `test/` was changed, no test was removed and no issue was filed.

## What you need to do

**Say go for stage 2 in the reduced form of section 6, or name a ceiling.**
Stage 2 does not start before your answer. The pilot argues for less than the
plan allowed: two lanes in full, two on 136 files instead of all, two cut.

## 1. The answer in short

- **The suite is not swollen by duplicates.** Two readers went through 257
  cases in 36 files and named 13 that could go. A run confirmed 7, refuted 2
  and could not decide 4. That is about 3 of 100 cases.
- **It is swollen by repetition across layers and by one file per story.**
  511 of 1,162 test files hold one to three cases. The domain tests execute
  92 % of the domain's lines themselves, and the LiveView tests walk through
  73 % of the same lines again, in 55 % of the test time.
- **The figures are well pinned.** Of 91 deliberate defects in the money
  modules, 71 turned a test red, 52 of them in the first file run. Of the 20
  that did not, 7 are real gaps, and none of the 7 changes a money figure.
- **The gates are the weak spot.** All 7 gates of the pilot let at least one
  violation of their own rule pass. The tree breaks none of these rules today.
- **What drives the growth is a missing rule.** The story workflow has
  thirteen rules that add tests to a story. None says at which layer a rule
  is pinned, or that a story extends the file its subject already has.
- **What to expect.** On a sample of 30 files the reference reader would keep
  134 of 171 cases, about a fifth fewer. Carried over to the whole suite that
  is roughly 6,100 of 7,818. This is a judgement on a small sample, not a
  measurement. The suite stays in the thousands; the time can fall further
  than the count, because 60 files take 56 % of it.

## 2. The measurement

| | 2026-12-15 (plan) | 2026-12-21 |
|---|---|---|
| ExUnit test files | 1,149 | 1,162 |
| `test` and `property` cases | 7,726 | 7,818 |
| Lines in test files | about 376,000 | about 384,600 |

Below, 1,119 files without the browser walks, 8,185 cases as run (a loop that
defines cases counts each), one case at a time on four copies in parallel.

| Area | Files | Cases run | Case time | Of it serial |
|---|---|---|---|---|
| LiveView pages | 308 | 2,376 | 691 s | 464 s |
| Domain, docs and CI gates | 515 | 4,122 | 389 s | 160 s |
| Invariants | 74 | 407 | 77 s | 10 s |
| API controllers | 162 | 971 | 69 s | 39 s |
| Web, the rest | 60 | 309 | 32 s | 31 s |
| **Sum** | **1,119** | **8,185** | **1,259 s** | **704 s** |

- **The dashboard is the hot spot**: 56 files, 357 cases, 281 seconds, 0.8
  seconds a case. The median LiveView case takes 0.13 seconds, the median
  domain case 0.02.
- **60 files take 56 % of the time**, 100 take 67 %. 204 cases take more than
  a second each and 583 seconds together.
- **Lines of the domain**: 21,721 can be executed; domain tests execute
  19,877, and 645 are executed by web tests alone. Those 645 are the only
  place where a page or API test is the sole pin of domain code; the News
  reads and writes hold most of them.
- **Copies are rare as text**: 6 cases repeat another word for word. Helpers
  are not: 311 private helpers or setups exist more than once, 723 copies in
  all, `text/1` in 51 files.
- **98 public functions have no caller in `lib/` and are called by tests**,
  `Ledger.holdings_for_security/1` by 12 test files. By name search; a caller
  that builds the name at run time would be missed. One event,
  `assign_security` on the tree page, still has no sender (R-149).
- **Trace**: 83 files name no ADR, requirement, issue or sprint. 41 of the 81
  requirement numbers in `epics.md` are named by no test.
- **79 web test files read CSS, script or source text** instead of the page's
  behaviour, at least in part. One pilot case shows the shape: a browser walk
  measures that a click outside closes a panel, and a page test checks the
  same rule by matching the script's source.
- **`main` is stable**: one failure of CI's `test` job since 2026-11-04. The
  other seven red runs were advisories.
- **No case is unstable under three seeds** (M7): `mix test` with the seeds 1, 2
  and 3 ended with 8,167 tests, 18 properties and no failure each time (90
  excluded, the browser walks among them). Three runs find a case that fails
  often, not one that fails once in a hundred.

## 3. Calibration

| Reader | Lowest layer | What it pins | Verdict (keep, compress, move down) | Known gate gaps found |
|---|---|---|---|---|
| Mid | 27 of 30 | 28 of 30 | 23 of 30 | 14 of 17 |
| Small | 27 of 30 | 23 of 30 | 22 of 30 | 14 of 17 |
| Both together | | | | 15 of 17 |

- The bar was nine of ten labels and four of five gaps. Both tiers pass on
  the layer and on the gates; **neither passes on the verdict**.
- So the rubric was sharpened once, as rule 3 of the plan orders: a reader now
  names one case and the one twin that covers it, and a run decides. This
  replaces agreement with a label by a test of the claim.
- The answer key is 17 gaps, not the plan's 28: rows with no gate file to read
  (N-85, N-87, N-90, R-140 to R-143, R-145, R-147, R-149, R-150, R-153) test
  no reader of gates, and for N-88 the wrong file was handed out.
- The scoring of the gaps against the triages was done by the lead, by hand.

## 4. The pilot, lane by lane

**F, figures.** 91 mutants in the money modules: 71 killed, 20 survived, all
20 judged.

| Class | Count | Meaning |
|---|---|---|
| Equivalent | 6 | no input makes a difference |
| Defensive | 7 | only an input no caller passes today |
| Unpinned | 7 | a reachable input answers differently, proven by a scratch test: green on the code, red on the mutant |

The seven missing tests:

| Where | Severity | The case the suite lacks |
|---|---|---|
| `portfolios/targets.ex:1447` | S2 | a target changed exactly at `since` is not returned ("strictly after") |
| `tax/author_backfill.ex:101` | S2 | after two corrections by different actors, `corrected_by` is the last one |
| `lifecycle/cash_merge.ex:360` | S3 | a merge onto an id that never existed does not say "merged into" |
| `tax/profile.ex:90` | S3 | the exact message for a church-tax rate on a profile that is not liable |
| `fx/rate_sync.ex:281` | S3 | a backfill that meets only zero amounts still logs its summary |
| `portfolios/performance/warmup.ex:404` | S3 | the rollover timer counts the seconds of the minute |
| `portfolios/performance.ex:2866` | S3 | "1y" on a 29 February starts on 28 February; no test executes the branch, and a slip there stops the figures for that one day |

The code is right in all seven today; what is missing is the test that would
notice a change.

**G, gates.** 7 gates, two readers each, 17 claimed gaps after merging, each
run with a violation and a control: 16 confirmed, 1 refuted. Both readers found
6 of the 16, the mid tier alone 5, the small tier alone 5, so the second reader
earns its price here.

| Gate | Confirmed | What it lets pass |
|---|---|---|
| `invariants/decimal_persistence_test.exs` | 2 | an array of floats, in a schema and in a migration; the column type `real`; a float added with `add_if_not_exists`; raw SQL |
| `invariants/findings_carry_no_action_test.exs` | 3 | an order quantity on a drift or a floor finding, because its fixture has neither rule; action words its list lacks, such as `trim_by` |
| `invariants/csp_inline_script_test.exs` | 3 | its check is narrower than its claim (a security boundary: the forms are with the owner until the fix has merged) |
| `invariants/css_floor_second_pass_test.exs` | 2 | a later rule that undoes the first; the same size in another spelling |
| `period_result_one_owner_test.exs` | 2 | a second owner of the figure written without a pipe, or in a file the test does not list |
| `compose_log_rotation_test.exs` | 3 | a service whose header line carries a comment; a service in an override file; a guide without its rotation sentence |
| `pre_commit_hooks_test.exs` | 1 | a `language: system` hook that downloads when it runs |

The first two matter most: they stand for "never persist a float" and for "no
order from the app". Each violation ran against the gate's own file; one of the
three on the security boundary is caught by another test, the others were not
tried against the whole suite.

**R, redundancy.** 36 files, 257 cases, 13 claims: 7 confirmed, 2 refuted, 4
undecided because no mutant reached the case. The mid tier made all 13, the
small tier 3 of them. A confirmed claim rests on 3 to 9 mutants, so it is a
candidate for the pruning list and not yet an entry. Two of the seven pair a
domain case with an API or another domain file; there the higher one goes, not
the one the reader named.

**I, implementation.** The script shortlists 50 files, not 250. Only one of
them was among the 36 files of lane R, and no behaviour-keeping change was run
against a test, so this lane's yield is not measured; its price below is
lane R's.

**T, trace.** Four of four files that name nothing pin a rule that stands in
an ADR or in the documentation. The gap is a missing reference, not a missing
reason.

**C, companion and browser.** Two walks and one companion file: every check of
the walks needs a real browser. Nothing to cut there; the page test that
matches the script's source for the same rule is the weaker copy.

## 5. The layers, as a proposal

Not a rule yet; it becomes one only through a reviewed plan or PR.

| Layer | Pins | Does not pin |
|---|---|---|
| Domain | every rule with its edges, as a table where only input and result differ | – |
| API | per route: the shape, the refusals, who may call it | the variants of the rule behind it |
| Page | per page: events, navigation, what shows and hides; each figure once against its route | the variants of a figure |
| Browser | what needs layout, focus or a pointer | what the page's HTML already shows |
| Gate | one rule each, with a violation it must refuse in its own test | the wording of a source file whose effect a walk can measure |

With two sentences for the story workflow: **a story extends the test file of
its subject and opens a new one only for a new subject**, and **a rule is
varied at the lowest layer that can show it; the layers above prove once that
they are wired to it.** *Why:* sections 1 and 2.

## 6. What stage 2 costs, and what I would run

Tokens are input not served from a cache plus output, per unit as measured,
reading, repeats and confirmation included. The mutants themselves cost machine
time and no tokens.

| Lane | Pilot | Confirmed | Tokens per unit | Full pass would cost | Proposal |
|---|---|---|---|---|---|
| G, gates | 7 of 194 | 16 gaps | 57,000 a gate | 187 gates: 10.7 million | **in full** |
| F, figures | 91 of 1,709 mutants | 7 gaps | 8,800 a survivor | about 355 survivors: 3.1 million, 2 to 2.5 hours of runs | **in full** |
| R and I, redundancy and implementation | 36 of 1,162 files | 7 duplicates | 17,600 a file | all files: 20.4 million | **136 files: 2.4 million** |
| T, trace | 4 of 124 | 0 | about 27,000 | 3.3 million | **cut** |
| C, companion and browser | 3 of 50 | 1 weaker copy | about 27,000 | 1.3 million | **cut** |

- **The proposal costs about 16 million tokens**, against about 39 million for
  every lane in full. The design pass, the second readings and the triage come
  on top; the pilot did not measure them.
- **The 136 files** are the 60 slowest, the 40 page tests whose web lines
  another page test executes to 93 % or more, and the script's 50 for the
  implementation lane, without their overlap: 12 % of the files, 1,944 cases as
  run, 63 % of the test time. The rest yields 3 duplicates in 100 cases at the
  same price per file.
- **For R the mid tier alone is enough**: the small tier found 3 of its 13
  claims and cost more tokens. For G both tiers read.
- **A smaller answer** is F, the 136 files, and G on the 70 invariants the
  pilot did not read: about 9.5 million.

**What it brings.** If the 136 files behave like the sample, about a fifth of
their cases, some 400, can be merged or dropped, and the gates learn to refuse
what they claim to refuse. The review only proposes; merging the tests is work
of later stories, each case with the twin that keeps its rule.

**What does not wait for stage 2**: the two sentences of section 5, which stop
the growth, and the array gap of the decimal gate, a small correction.

## 7. Limits

- Timings are one machine's, with four processes side by side. They rank
  files; they are not CI's figures.
- Executed lines are not pinned behaviour. The 92 % says where a rule is
  reached, the mutants say whether a change is noticed.
- Mutants were tried against at most 120 test files each. 18 of the 20
  survivors had run against every file that executes their line. The other two
  have no such file on record: `performance.ex:2866` is executed by no test and
  survived the 29 files of its subject, `sale_reinvestment.ex:332` is a query
  line without a counter of its own and survived the 6 files of its subject.
- Three cases failed only in the measuring harness, which runs one file after
  another in one process, and pass in a normal run
  (`coupon_reimport_test.exs`, `api_v1_read_ergonomics_test.exs`): a lead on
  state the cases depend on, not chased.
- The scripts and the records of every unit are with the owner, not in the
  repository, as for lenses 1 and 2.
