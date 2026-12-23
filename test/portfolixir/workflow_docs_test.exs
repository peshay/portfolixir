defmodule Portfolixir.WorkflowDocsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook
  alias Portfolixir.RepositoryFiles

  @workflow_docs [
    "README.md",
    "CONTRIBUTING.md",
    "AGENTS.md",
    "docs/development/story-workflow.md",
    "docs/development/sprint-workflow.md"
  ]

  # User story:
  # As a contributor preparing Portfolixir stories,
  # I want the story, test, implementation, API, MCP, and documentation workflow documented,
  # so that visible changes stay small, reviewed, and test-first.
  #
  # Acceptance criteria:
  # - Public docs state the required story -> test -> failure -> code -> API/MCP -> docs -> security -> gates order.
  # - The user story template includes problem, behavior, surface, severity, acceptance, non-goals,
  #   required evidence, and done condition fields.
  # - The pull request template requires story-comment, test-first, API/MCP, docs-review, coverage, and gate evidence.
  # - Public docs state that new functionality updates user documentation, API/MCP coverage, and coverage gates.
  test "public workflow docs require story comments, failing tests, gates, and docs review" do
    workflow_text =
      @workflow_docs
      |> Enum.map(&File.read!/1)
      |> Enum.join("\n")

    for step <- [
          "1. User Story documented.",
          "2. Functional test written directly below the User Story comment.",
          "3. Test failure confirmed for the expected reason.",
          "4. Smallest implementation code written.",
          "5. API coverage reviewed and updated, or explicitly marked not applicable.",
          "6. MCP coverage reviewed and updated, or explicitly marked not applicable.",
          "7. User documentation reviewed and updated when visible behavior changed.",
          "8. Security audit performed.",
          "9. Required gates run."
        ] do
      assert workflow_text =~ step
    end

    assert workflow_text =~ "Every user-visible change updates user documentation"

    assert workflow_text =~
             "Every new user-visible function must include JSON API and MCP companion coverage"

    assert workflow_text =~ "mix coveralls"
    assert workflow_text =~ "npm test --prefix mcp-server"

    story_template = File.read!(".github/ISSUE_TEMPLATE/user_story.md")

    for field <- [
          "## User-visible problem",
          "## Expected behavior",
          "## Affected screen/route/surface",
          "## Severity",
          "## Acceptance criteria",
          "## Non-goals",
          "## Required evidence",
          "## Done condition"
        ] do
      assert story_template =~ field
    end

    pr_template = File.read!(".github/pull_request_template.md")

    for evidence <- [
          "Story text and acceptance criteria",
          "User story test evidence",
          "Security audit evidence",
          "API and MCP evidence",
          "Tests and Gates",
          "## Documentation",
          "mix coveralls",
          "npm test --prefix mcp-server",
          "Agent branch"
        ] do
      assert pr_template =~ evidence
    end

    public_text = workflow_text <> story_template <> pr_template

    for private_marker <- ["private board", "raw logs", "secret token"] do
      refute public_text =~ private_marker
    end
  end

  # User story:
  # As the operator whose agents commit to a public repository,
  # I want no tracked file to name a user, a machine or an address of a
  # private network,
  # so that a page, a plan or a pasted log never says who works on which
  # computer.
  #
  # Acceptance criteria:
  # - In every tracked text file, a home folder of Linux, macOS or Windows
  #   belongs to a user of @example_users or is a placeholder.
  # - An address of a private, shared or link-local IPv4 block is one of
  #   @example_addresses; one of a private IPv6 block carries no network of its
  #   own (`fd00::7`).
  # - No prompt or copy target names a user at a machine with a path.
  test "no tracked file names a user, a machine or a private address" do
    found =
      for {file, text} <- RepositoryFiles.texts(),
          detail <- machine_details(text),
          do: "#{file}: #{detail}"

    assert found == [], """
    AGENTS.md, "Privacy And Disclosure": no local machine details. Write
    /home/user, or an address of @example_addresses:

    #{Enum.join(found, "\n")}
    """
  end

  # Each example is written in two parts, because this file is one of those read.
  test "a user, a machine and a private address are found, however they are written" do
    for {before, detail} <- [
          {"The checkout is /home/", "alex/portfolixir"},
          {"cd /var/home/", "alex"},
          {"[log](file:///home/", "alex/build.log)"},
          {"The checkout is /Users/", "alex/portfolixir"},
          {"HOME=/home/", "alex.smith"},
          {"The checkout is C:\\Users\\", "alex\\portfolixir"},
          {~S({"cwd": "C:\\Users\\), ~S(alex\\portfolixir"})},
          {"cd /mnt/c/Users/", "alex"},
          {"alex@workshop", ":~/portfolixir$ mix test"},
          {"scp backup.dump alex@workshop", ":/srv"},
          {"http://192.168.", "178.31:4000"},
          {"10.", "24.7.3"},
          {"172.", "22.5.9/16"},
          {"100.", "101.102.103"},
          {"169.254.", "12.13"},
          {"fd4b:", "7c1e:90a2::15"},
          {"fe80::", "1c2b:3aff:fe4d:5e6f"}
        ] do
      assert [_] = machine_details("A line.\n#{before}#{detail}\n"), before <> detail
    end

    for text <- [
          "/home/user/portfolixir",
          "/home/<name>/portfolixir",
          "/Users/$USER/portfolixir",
          "https://example.org/en/home/markets",
          "~/portfolixir-backups",
          "http://192.168.1.20:4000",
          "172.18.0.1",
          "http://[fd00::7]:4000",
          "110.24.7.3 and 1.10.24.7.3",
          "maintainer@example.org: a report",
          "git@github.com:owner/repository.git"
        ] do
      assert machine_details(text) == [], text
    end
  end

  # A home folder that is nobody's: the container image's and two examples.
  @example_users ~w(evaluator me user)

  # Addresses that every network of their kind has: the first of 10.0.0.0/8,
  # Docker's bridges, the Android emulator's host, the cloud's metadata
  # service, the examples and the ends of each block in the URL policy's tests.
  @example_addresses ~r/\A(?:10\.0\.0\.\d{1,3}|10\.0\.2\.2|10\.255\.0\.1|100\.64\.0\.[01]|100\.127\.255\.254|169\.254\.(?:0\.[01]|169\.254)|172\.16\.0\.[01]|172\.18\.0\.1|172\.20\.0\.2|172\.31\.255\.254|192\.168\.(?:0\.[01]|1\.20|255\.254))\z/

  # Each pattern begins with its literal: the test reads every tracked file.
  @linux_home ~r{/home/(?:(?<![\w.]/home/)|(?<=/(?:var|mnt)/home/)|(?<=/export/home/))([\w<$\{%\[][^\s/\\"'`),;:|]*)}
  @other_home ~r{(?<=[/\\])Users[/\\]+([\w<$\{%\[][^\s/\\"'`),;:|]*)}
  @private_ipv4 ~r/(?<![\d.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01])|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])|169\.254)\.\d{1,3}\.\d{1,3}(?![\d.]*\d)/
  @private_ipv6 ~r/(?<![\w:])(?:f[cd][0-9a-f]{2}|fe[89ab][0-9a-f]):[0-9a-f:]*[0-9a-f](?!\w)/i
  @at_a_machine ~r{(?<=[\w-])@[a-z0-9][\w.-]*:[~/]\S*}i

  defp machine_details(text) do
    homes =
      for pattern <- [@linux_home, @other_home],
          [path, user] <- Regex.scan(pattern, text),
          user not in @example_users and not (user =~ ~r/\A[<$\{%\[]/),
          do: path

    ipv4 = for [address] <- Regex.scan(@private_ipv4, text), do: address
    ipv6 = for [address] <- Regex.scan(@private_ipv6, text), do: address
    machines = for [target] <- Regex.scan(@at_a_machine, text), do: target

    homes ++
      Enum.reject(ipv4, &(&1 =~ @example_addresses)) ++
      Enum.reject(ipv6, &(&1 =~ ~r/\A[0-9a-f]{4}::[0-9a-f]{0,2}\z/i)) ++ machines
  end

  # User story:
  # As the maintainer of a repository whose backlog is kept by agents,
  # I want the batch close-out and the pull-request body to carry the maintenance
  # lane and the issue-closing duty in writing,
  # so that a dependency review is never skipped for lack of an owner and a
  # merged pull request closes the issues it finished without me asking.
  #
  # Acceptance criteria:
  # - The sprint workflow binds the maintenance lane to the sprint close-out,
  #   including the duty to report what was deliberately not updated (issue
  #   #675).
  # - The sprint workflow requires every PR body to name the issues its diff
  #   closes using a GitHub closing keyword, or to say why none applies.
  # - The sprint workflow keeps the carve-out for an issue a diff invalidates
  #   rather than implements: it is closed with a written reason, not by a
  #   keyword.
  # - The procedures moved out of AGENTS.md on 2026-10-08 (ADR-0026, two-PR
  #   amendment), which keeps the rules and points at the procedure.
  # - The pull-request template offers a working closing-keyword line — one that
  #   references a GitHub issue number, not the non-resolving `PFX-...` form it
  #   carried until 2026-08-12.
  test "docs bind the maintenance lane and make a merged PR close its issues" do
    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert File.read!("AGENTS.md") =~ "docs/development/sprint-workflow.md"

    for maintenance_lane <- [
          "Maintenance lane",
          "reviews available updates for Hex, npm, Elixir/OTP",
          "reports what it deliberately did not update"
        ] do
      assert workflow =~ maintenance_lane
    end

    for issue_closing <- [
          "closing keyword",
          "Closes #",
          "invalidates rather than implements",
          "say so in one clause and why"
        ] do
      assert workflow =~ issue_closing
    end

    pr_template = File.read!(".github/pull_request_template.md")

    # `Closes #` and not `Closes`: the template read `- Closes PFX-...` until
    # 2026-08-12, which contains "Closes" and could never close anything. An
    # assertion that survives the defect it was written for guards nothing.
    assert pr_template =~ "Closes #"
    refute pr_template =~ "Closes PFX"
  end

  # User story:
  # As the maintainer of a repository whose design reviews are run by agents,
  # I want the design-critic and UAT walkthroughs bound to the conditions the
  # defects they exist to catch are actually visible under,
  # so that a review cannot pass a phone-clipping tab row or an untranslated
  # header simply because it ran at desktop width in English.
  #
  # Acceptance criteria:
  # - The agent-runnable review rubric records the three binding walkthrough
  #   conditions from issue #706: DE locale, a pass at 390 px or narrower, and
  #   seed data that triggers the finding surfaces on the touched screens.
  # - The rubric names the finding surfaces concretely (unclassified security,
  #   stale quote, a plan above 100 % — under 100 % is a choice, not a
  #   finding, since #969), so "triggering data" is checkable rather than
  #   aspirational.
  # - The conditions are binding on the walkthroughs, not advisory: a
  #   user-visible batch whose review skipped one of them is a finding.
  test "the review rubric binds the design-critic and UAT walkthrough conditions" do
    rubric = File.read!("docs/development/pr-review-checklist.md")

    for condition <- [
          "DE locale",
          "390 px",
          "unclassified security",
          "stale quote",
          "a plan above 100 %"
        ] do
      assert rubric =~ condition
    end

    # Binding, not advisory. The triage that produced #706 diagnosed the Sprint 6
    # misses as review *conditions* rather than a missing gate, so the rubric has
    # to state the consequence of skipping one or it reads as a suggestion.
    assert rubric =~ "Walkthrough conditions"
    assert rubric =~ "skipped condition is itself a finding"
  end

  # User story:
  # As the maintainer of a project that carried two competing planning structures
  # since June,
  # I want the requirement registry and the work ledger to stop overlapping,
  # so that a reconciliation is one act of reading rather than a translation
  # between two documents that drift apart between sprints.
  #
  # Acceptance criteria (ADR-0042, Accepted 2026-08-17):
  # - `epics.md` keeps the Requirements Inventory and the FR Coverage Map, which
  #   are the sections every review actually reads.
  # - `epics.md` loses the Epic Detail sections and every `##### Story` row, and
  #   gains a tracker index carrying each epic's name, tracker and intent.
  # - `sprint-status.yaml` loses only the story rows; the `epic-N` and
  #   `epic-N-retrospective` keys stay, because `development_status` is required,
  #   the status view fails without it, and it is the retrospective ledger
  #   ADR-0026 step 5 depends on.
  # - #321's working agreement survives: the issue convention in the sprint
  #   workflow, the duty to file a new idea at once in `AGENTS.md`.
  test "the planning structure is the requirement registry, not a work breakdown" do
    epics = File.read!("_bmad-output/planning-artifacts/epics.md")

    # Kept -- the parts ADR-0042 found demonstrably useful.
    assert epics =~ "## Requirements Inventory"
    assert epics =~ "### FR Coverage Map"

    # Removed -- the work breakdown that competed with the tracker set. Matched
    # as headings rather than as substrings: the migration note in this same
    # document has to be able to *name* what it removed.
    epic_headings =
      epics
      |> String.split("\n")
      |> Enum.filter(
        &(String.starts_with?(&1, "## Epic Detail") or String.starts_with?(&1, "##### Story"))
      )

    assert epic_headings == [],
           "epics.md still carries a work breakdown: #{inspect(epic_headings)}"

    # Replaced by one line per epic: name, tracker where one exists, intent.
    assert epics =~ "## Tracker Index"

    for epic <- 1..19 do
      assert epics =~ "**E#{epic} —", "tracker index is missing epic E#{epic}"
    end

    status = File.read!("_bmad-output/implementation-artifacts/sprint-status.yaml")

    [_preamble, development_status] = String.split(status, "\ndevelopment_status:", parts: 2)

    story_keys =
      development_status
      |> String.split("\n")
      |> Enum.map(&Regex.run(~r/^  (\S+):/, &1, capture: :all_but_first))
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&hd/1)
      |> Enum.reject(&String.starts_with?(&1, "epic-"))

    assert story_keys == [],
           "development_status still carries story rows: #{inspect(story_keys)}"

    # ...and the two key shapes ADR-0042 §4 keeps are still there.
    assert development_status =~ "epic-19: "
    assert development_status =~ "epic-19-retrospective: "

    # #321's working agreement, preserved before the issue is closed by hand.
    assert File.read!("docs/development/sprint-workflow.md") =~ "One topic = one issue"
    # The duty to record at once survives ADR-0026's amendment of 2026-11-01,
    # which decides by severity where a finding is recorded, never whether.
    assert File.read!("AGENTS.md") =~ "Record a defect found on the way at once"
  end

  # User story (idea I14, the Sprint 22 planning PR):
  # As the owner, I want every review finding to carry a severity and a
  # closing act to review its diff, so that a sprint's own reviews stop
  # growing the backlog faster than the sprint closes it, while no defect
  # that matters goes unrecorded.
  #
  # Acceptance criteria (ADR-0026, amendment of 2026-11-01):
  # - ADR-0026 carries the dated amendment, and the decision index names it;
  # - the sprint workflow defines S1, S2 and S3, bounds a lens to five
  #   findings, keeps "Nothing is withheld" and names the per-screen polish
  #   list as a `tracking` issue;
  # - AGENTS.md's "Stay in scope" records a finding by its severity and
  #   cites the amendment.
  test "a finding carries a severity, and a closing act reviews its diff" do
    adr = File.read!("docs/decisions/0026-epic-batch-workflow.md")

    assert adr =~
             "## Amendment: a closing act reviews its diff, and every finding carries a severity (2026-11-01"

    assert File.read!("docs/decisions/index.md") =~ "severity amendment 2026-11-01"

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    for phrase <- [
          "A closing act reviews its diff and what the diff changes.",
          "reports at most five findings, ranked by severity",
          "**S1** (a figure, booking, stored record or derivation can be wrong;",
          "**S2** (a defect the operator or the agent meets in normal use:",
          "**S3** (polish:",
          "Nothing is withheld to make a count.",
          "A polish list is one `tracking` issue per screen",
          "The close-out counts the regressions the sprint introduced"
        ] do
      assert workflow =~ phrase, "the sprint workflow does not say: #{phrase}"
    end

    agents = "AGENTS.md" |> File.read!() |> String.replace(~r/\s+/, " ")
    assert agents =~ "by its severity"
    assert agents =~ "polish list"
    assert agents =~ "ADR-0026, amendment of 2026-11-01"
  end

  # User story (owner, 2026-11-30):
  # As the owner, I want a small correction to reach me as one small PR from
  # a free session, and a sprint to stay small enough to review itself,
  # so that a repair no longer costs a sprint's procedure and no quality
  # gate is given up for it.
  #
  # Acceptance criteria (ADR-0026, amendment of 2026-11-30):
  # - ADR-0026 carries the dated amendment, and the decision index names it;
  # - the sprint workflow has a section for the fix lane, and that section
  #   names what the lane keeps (the failing test, the gates) and what it
  #   may not carry (a migration, risk-tier work);
  # - AGENTS.md points a fix at the lane and cites the amendment;
  # - the close-out log is a short file again: its history lives in the
  #   archive beside it.
  #
  # Structure only, no sentence pinned: the amendment's wording may be
  # improved without touching this test.
  test "a fix has a lane of its own, and the sprint rules cite its amendment" do
    adr = File.read!("docs/decisions/0026-epic-batch-workflow.md")
    assert adr =~ "## Amendment: a fix lane, smaller sprints, the gates once per push (2026-11-30"
    assert File.read!("docs/decisions/index.md") =~ "fix-lane amendment 2026-11-30"

    workflow = File.read!("docs/development/sprint-workflow.md")
    assert [_, fix_lane] = String.split(workflow, "\n## The fix lane\n", parts: 2)
    [fix_lane | _] = String.split(fix_lane, "\n## ", parts: 2)
    fix_lane = String.replace(fix_lane, ~r/\s+/, " ")

    for kept_or_refused <- ["failing", "Required Local Checks", "migration", "risk-tier"] do
      assert fix_lane =~ kept_or_refused,
             "the fix lane's section does not mention: #{kept_or_refused}"
    end

    agents = "AGENTS.md" |> File.read!() |> String.replace(~r/\s+/, " ")
    assert agents =~ "fix lane"
    assert agents =~ "ADR-0026, amendment of 2026-11-30"

    artifacts = "_bmad-output/implementation-artifacts"
    assert File.exists?(Path.join(artifacts, "sprint-status-archive.yaml"))

    status_lines =
      artifacts |> Path.join("sprint-status.yaml") |> File.read!() |> String.split("\n")

    assert length(status_lines) < 600,
           "sprint-status.yaml is #{length(status_lines)} lines; move older entries to the archive"
  end

  # User story (owner, 2026-12-05):
  # As the owner, I want a sprint's first slice shown to me as a look that
  # asks nothing,
  # so that a finished sprint PR never waits on an answer the planning
  # could have settled.
  #
  # Acceptance criteria (ADR-0026, amendment of 2026-12-05):
  # - ADR-0026 carries the dated amendment, and the decision index names it;
  # - the sprint workflow's implementation section cites the amendment
  #   where it speaks of the first slice, and says the slice is no question;
  # - the story workflow carries the two rules Sprint 35's retrospective
  #   asks for, with that retrospective as their source.
  #
  # Structure only, no sentence pinned: the amendment's wording may be
  # improved without touching this test.
  test "a first slice is a look that asks nothing, and the rules cite the amendment" do
    adr = File.read!("docs/decisions/0026-epic-batch-workflow.md")
    assert adr =~ "## Amendment: the first slice is a look, not a question (2026-12-05"
    assert File.read!("docs/decisions/index.md") =~ "first-slice amendment 2026-12-05"

    workflow = File.read!("docs/development/sprint-workflow.md")

    assert [_, implementation] =
             String.split(workflow, "\n## 2. Implementation: one fresh session, one sprint PR\n",
               parts: 2
             )

    [implementation | _] = String.split(implementation, "\n## ", parts: 2)
    implementation = String.replace(implementation, ~r/\s+/, " ")

    for named <- ["first slice", "question", "ADR-0026, amendment of 2026-12-05"] do
      assert implementation =~ named,
             "the implementation section does not mention: #{named}"
    end

    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")
    assert story =~ "Sprint 35 retrospective, process finding 2"
    assert story =~ "Sprint 35 retrospective, process finding 3"
  end

  # Acceptance criteria (the Sprint 38 plan, D-8; Sprint 37 retrospective,
  # process findings 1 to 3, and the polish list a commit closed by a
  # keyword on 2026-12-04):
  # - the story workflow has a rule for a story that adds a control to a
  #   screen: it runs the browser walks that measure that screen;
  # - the sprint workflow says a first slice is photographed from a commit
  #   the checks have passed, and that a closing-act agent that runs the
  #   app runs it from a worktree of its own;
  # - the sprint workflow says a polish list's line is fixed without a
  #   closing keyword before the list's number.
  test "the rules Sprint 37's retrospective asked for are written with their reasons" do
    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert story =~ "runs the browser walks that measure that screen"
    assert story =~ "Sprint 37 retrospective, process finding 1"

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~ "from a commit the required checks have passed"
    assert workflow =~ "Sprint 37 retrospective, process finding 2"
    assert workflow =~ "from a worktree of its own"
    assert workflow =~ "Sprint 37 retrospective, process finding 3"
    assert workflow =~ "without a closing keyword"
    assert workflow =~ "#1358"
  end

  # User story (Sprint 39 plan, D-8):
  # As the session that builds a sprint,
  # I want the three changes Sprint 38's retrospective asked for written
  # into the story workflow with their reasons,
  # so that a walk I change is proven before its commit, measures
  # something, and has its time on record before the job reaches its limit.
  #
  # Acceptance criteria:
  # - the story workflow says a commit that changes a browser walk runs
  #   that walk green first, and that a red run is read for the assertion
  #   it fails on;
  # - it says a walk's check names how many elements it measured and fails
  #   on none;
  # - it says a story that adds or widens a walk records the walk's time
  #   in its commit body;
  # - each names its process finding of the Sprint 38 retrospective.
  test "the rules Sprint 38's retrospective asked for are written with their reasons" do
    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert story =~ "runs that walk green before it commits"
    assert story =~ "read for the assertion it fails on"
    assert story =~ "Sprint 38 retrospective, process finding 1"
    assert story =~ "names how many elements it measured"
    assert story =~ "Sprint 38 retrospective, process finding 2"
    assert story =~ "records the walk's time in its commit body"
    assert story =~ "Sprint 38 retrospective, process finding 3"
  end

  # User story (Sprint 40 plan, D-8):
  # As the session that builds a sprint,
  # I want the three changes Sprint 39's retrospective asked for written
  # into the workflows with their reasons,
  # so that a reworded comment does not turn the gettext check red two
  # commits later, a rule keyed on a tile's width is measured where the
  # grid is narrowest, and a lens's server does not outlive its lens.
  #
  # Acceptance criteria:
  # - the story workflow says an edit to a file that holds `gettext` calls
  #   runs the gettext check before its commit, a docs-only edit too;
  # - it says a rule keyed on a tile's own width is measured on the grid
  #   at its narrowest as well as off it, and a rule stated for both
  #   narrow classes in both;
  # - the sprint workflow says the session checks after each lens that no
  #   server is left from that lens's worktree, and stops one by its
  #   process id;
  # - each names its process finding of the Sprint 39 retrospective.
  test "the rules Sprint 39's retrospective asked for are written with their reasons" do
    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert story =~ "rules for the story's own run"
    assert story =~ "An edit to a file that holds `gettext` calls runs"
    assert story =~ "a docs-only edit too"
    assert story =~ "Sprint 39 retrospective, process finding 1"
    assert story =~ "measured on the grid at its narrowest"
    assert story =~ "is checked in both"
    assert story =~ "Sprint 39 retrospective, process finding 2"

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~ "no server is left from that lens's worktree"
    assert workflow =~ "by its process id"
    assert workflow =~ "Sprint 39 retrospective, process finding 3"
  end

  # User story (Sprint 41 plan, D-8):
  # As the session that builds a sprint,
  # I want the three changes Sprint 40's retrospective asked for written
  # into the workflows with their reasons,
  # so that cherry-picks do not cost a gettext fixup each, a seed change
  # does not move a pinned figure unseen, and a flake is fixed as a class
  # instead of rerun.
  #
  # Acceptance criteria:
  # - the sprint workflow says the session runs the gettext merge once
  #   after a lane's cherry-picks, not after each pick;
  # - the story workflow, twelve rules with this one, says a change to the
  #   review seed runs every test that loads it before its commit;
  # - the sprint workflow says a flaky test that cost a gate run has its
  #   fix named in its issue before the next plan, which schedules the fix
  #   for the whole class;
  # - each names its process finding of the Sprint 40 retrospective.
  test "the rules Sprint 40's retrospective asked for are written with their reasons" do
    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert story =~ "rules for the story's own run"
    assert story =~ "runs every test that loads it before its commit"
    assert story =~ "grep -l finding_surfaces_seed test/"
    assert story =~ "Sprint 40 retrospective, process finding 2"

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~
             "After a lane's cherry-picks, the session runs `mix gettext.extract --merge` once"

    assert workflow =~ "not after each pick"
    assert workflow =~ "Sprint 40 retrospective, process finding 1"
    assert workflow =~ "has its fix named in its issue before the next plan is written"
    assert workflow =~ "for the whole class of the flake"
    assert workflow =~ "Sprint 40 retrospective, process finding 3"
  end

  # User story (Sprint 42 plan, D-8):
  # As the session that plans and builds a sprint,
  # I want the three changes Sprint 41's retrospective asked for written
  # into the workflows with their reasons,
  # so that a failed gate step does not run into its own rerun on the
  # shared test database, a walk that counts what is shown is attacked
  # with a hidden element as well as a removed one, and a plan counts its
  # closing act by the lenses it runs.
  #
  # Acceptance criteria:
  # - the sprint workflow says the local gate run stops at its first
  #   failing step, and a rerun starts only when no run of the session's
  #   still uses the shared test database;
  # - the story workflow, now thirteen rules, says a walk that counts what
  #   is shown is attacked with an element that is hidden but present,
  #   beside one that is removed;
  # - the sprint workflow says the plan counts the closing act by its
  #   lenses, one commit per expected finding and about five a lens, and
  #   names them in their order, a gate lens before the design critic and
  #   the UAT persona;
  # - each names its process finding of the Sprint 41 retrospective.
  test "the rules Sprint 41's retrospective asked for are written with their reasons" do
    story = "docs/development/story-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert story =~ "Thirteen rules for the story's own run"
    assert story =~ "is attacked with an element that is hidden but present"
    assert story =~ "beside one that is removed"
    assert story =~ "Sprint 41 retrospective, process finding 2"

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~ "The local gate run stops at its first failing step"
    assert workflow =~ "no run of the session's still uses the shared test database"
    assert workflow =~ "Sprint 41 retrospective, process finding 1"
    assert workflow =~ "The plan counts the closing act by its lenses"
    assert workflow =~ "one commit per expected finding, about five a lens"
    assert workflow =~ "a gate lens before the design critic and the UAT persona"
    assert workflow =~ "Sprint 41 retrospective, process finding 3"
  end

  # User story (test review of 2026-12, decisions D-1, D-3 and D-5):
  # As the session that writes a story's test,
  # I want the workflow to say in which file and at which layer it goes,
  # so that a rule has one place and the next story finds it.
  #
  # Acceptance criteria:
  # - the story workflow has a section on where a test goes, with a table of
  #   the layers and the rules on the file, the layer, the file's name and a
  #   look that is measured;
  # - a table of rows carries one story comment and a name per row;
  # - a test that goes shows the test that holds its rule turning red;
  # - CONTRIBUTING.md and the review checklist point there.
  test "the workflow says where a test goes and what lets one go" do
    [_, section] =
      String.split(File.read!("docs/development/story-workflow.md"), "## Where a test goes",
        parts: 2
      )

    [section | _] = String.split(section, "\n## ", parts: 2)

    for layer <- ~w(Domain Component API Page Browser Gate) do
      assert section =~ ~r/^\| #{layer} \|/m, "the layer table has no row for: #{layer}"
    end

    section = String.replace(section, ~r/\s+/, " ")

    for rule <- [
          "A story names the test file it extends",
          "A rule is varied once, at the lowest layer that can show it",
          "No test file is named after a story, a sprint, an issue or a review",
          "A look is measured in the browser",
          "one story comment, and each row a name",
          "A test that goes shows its rule held"
        ] do
      assert section =~ rule, "the section does not state: #{rule}"
    end

    rules = Regex.scan(~r/- \*\*/, section)
    reasons = Regex.scan(~r/\*Why:\*/, section)
    assert length(rules) == length(reasons), "a rule of the section stands without its reason"

    for page <- ["CONTRIBUTING.md", "docs/development/pr-review-checklist.md"] do
      assert page |> File.read!() |> String.replace(~r/\s+/, " ") =~ "Where a test goes",
             "#{page} does not point at the section"
    end
  end

  # Acceptance criteria (ADR-0042, amendment of 2026-10-27):
  # - the idea list exists as a planning artifact, before the registry;
  # - its statuses are the amendment's closed list;
  # - the sprint workflow carries the "Ideas" rule and `AGENTS.md` points an
  #   idea to the list rather than to an issue.
  test "an idea goes into the idea list, the stage before the registry" do
    ideas = File.read!("_bmad-output/planning-artifacts/ideas.md")

    for status <-
          ~w(captured triaged discussing worked-out planned built dropped gated no-brainer) do
      assert ideas =~ "`#{status}`", "the idea list does not define the status #{status}"
    end

    assert File.read!("docs/development/sprint-workflow.md") =~ "## Ideas"
    assert File.read!("AGENTS.md") =~ "a new idea goes into the idea list"

    assert File.read!("docs/decisions/0042-one-planning-structure.md") =~
             "## Amendment (2026-10-27): the idea list"
  end

  # User story (Sprint 36 W1):
  # As the next agent or contributor who documents a change,
  # I want one page that says who reads which part of the documentation,
  # what a page looks like, how pictures are made and where a new rule goes,
  # and the story workflow to send me there,
  # so that the site keeps its shape.
  test "a page says how the documentation is written, and the story workflow points to it" do
    DocsHandbook.states!([
      {"docs/development/writing-docs.md",
       says: [
         "## Who reads which part",
         "What you see here",
         "What you can do",
         "How it is calculated",
         "So wird gerechnet",
         "the agent and a reviewer",
         "`kind: guide`",
         "`kind: lookup`",
         "`{: .doc-steps}`",
         "docs_guides_test.exs",
         "docs_lookup_pages_test.exs",
         "synthetic demo dataset",
         "`<name>.<lang>.<theme>.png`",
         "256 colours",
         "include screenshot.html",
         "## Where a story writes what it changes",
         "writes the new rule under \"How it is calculated\" of that screen's look-up page"
       ]},
      {"docs/development/story-workflow.md",
       says: [
         ~r/7\. User documentation reviewed and updated when visible behavior changed[^.]*\(writing-docs\.html\)/
       ]}
    ])
  end
end
