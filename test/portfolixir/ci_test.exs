defmodule Portfolixir.CITest do
  # What CI and the release workflow declare, read as the runner reads them: as
  # YAML; and the repository's settings the gates rest on. What the workflows'
  # scripts do is workflow_scripts_test.exs's subject, the images are
  # images_test.exs's and the versions toolchain_test.exs's.
  use ExUnit.Case, async: true

  alias Portfolixir.Workflows

  # Every command of ci.yml whose failure must turn the run red, with the job
  # that holds it. A gate is the whole of its step's `run`, so the text here is
  # the whole script: nothing before, after or beside the command decides the
  # step's exit status.
  @gates [
    {"pre-commit", "pre-commit run --all-files"},
    {"test", "mix format --check-formatted"},
    {"test", "set -o pipefail\nMIX_ENV=test mix coveralls.json 2>&1 | tee test-output.log"},
    {"quality", "mix deps.unlock --check-unused"},
    {"quality", "mix compile --force --warnings-as-errors"},
    {"quality", "mix gettext.extract --check-up-to-date"},
    {"quality", "npm test --prefix mcp-server"},
    {"quality", "npm run build --prefix mcp-server"},
    {"quality", "mix credo --strict"},
    {"quality", "mix sobelow --skip --exit --no-config"},
    {"quality", "mix dialyzer --format short"},
    {"advisories", "mix hex.audit"},
    {"advisories", "mix deps.audit"},
    {"advisories", "npm audit --audit-level=high --prefix mcp-server"},
    {"advisories", "npm audit --audit-level=high --prefix test/browser"},
    {"browser", "mix test test/browser --only browser --partitions 3"},
    {"migration-roundtrip",
     "MIX_ENV=test mix ecto.migrate\nMIX_ENV=test mix ecto.rollback\nMIX_ENV=test mix ecto.migrate"},
    {"migration-roundtrip", "MIX_ENV=test mix test --only seeded_upgrade"},
    {"docs-site", "bundle exec jekyll build -s docs -d _site"},
    {"docs-site", "python3 scripts/check_docs_links.py _site"},
    {"docs-site", "node test/docs_site/walk.js _site"}
  ]

  # What every job of the two workflows a pull request must pass states beside
  # its steps. A key that only sizes a job (@sizes_a_job) is free; any other
  # one decides whether, where or with what environment its gates run.
  @after_pre_commit %{"runs-on" => "ubuntu-latest", "needs" => "pre-commit"}
  @jobs %{
    ".github/workflows/ci.yml" => %{
      "pre-commit" => %{"runs-on" => "ubuntu-latest"},
      "test" => @after_pre_commit,
      "quality" => @after_pre_commit,
      "advisories" => @after_pre_commit,
      "browser" =>
        Map.merge(@after_pre_commit, %{
          "strategy" => %{"fail-fast" => false, "matrix" => %{"part" => [1, 2, 3]}},
          "env" => %{"MIX_TEST_PARTITION" => "${{ matrix.part }}"}
        }),
      "docs-site" =>
        Map.put(@after_pre_commit, "env", %{
          "BUNDLE_GEMFILE" => ".github/docs-site/Gemfile",
          "BUNDLE_FROZEN" => "true",
          "BUNDLE_PATH" => "vendor/bundle"
        }),
      "migration-immutability" => %{
        "runs-on" => "ubuntu-latest",
        "if" => "github.event_name == 'pull_request'"
      },
      "migration-roundtrip" => @after_pre_commit,
      "compose-smoke" => %{"runs-on" => "ubuntu-latest"}
    },
    ".github/workflows/commit-authorship.yml" => %{
      "human-accountability" => %{"runs-on" => "ubuntu-latest"}
    }
  }
  @sizes_a_job ~w(name timeout-minutes concurrency permissions services)

  # The jobs whose gate is a script of the step's own, or of the repository.
  # workflow_scripts_test.exs runs each, over what it passes and refuses.
  @scripted %{
    ".github/workflows/ci.yml" => ~w(compose-smoke migration-immutability),
    ".github/workflows/commit-authorship.yml" => ~w(human-accountability),
    ".github/workflows/release.yml" => ~w(calendar-release release)
  }

  # Every job and every step that does not run on each event, on a green job:
  # what it runs on, and why that hides no red.
  @conditions %{
    # A red feed hides no other audit (ci_gate_order_test.exs).
    "${{ !cancelled() }}" => [
      "ci.yml advisories: Audit Hex dependencies",
      "ci.yml advisories: Setup Node",
      "ci.yml advisories: Audit MCP server dependencies (npm)",
      "ci.yml advisories: Audit browser test dependencies (npm)"
    ],
    # The log of a red run.
    "always()" => ["ci.yml test: Upload test output artifact"],
    # The PLT is built once and cached.
    "steps.plt-cache.outputs.cache-hit != 'true'" => ["ci.yml quality: Build PLT"],
    # The gate compares with a pull request's base; a push to main has none,
    # and a draft is a pull request like any other.
    "github.event_name == 'pull_request'" => ["ci.yml migration-immutability"],
    # Where nothing the stack is built from changed, it is not built; the
    # script that decides so is run by workflow_scripts_test.exs.
    "steps.changes.outputs.build == 'true'" => [
      "ci.yml compose-smoke: Write a .env of generated secrets",
      "ci.yml compose-smoke: Pull Docker Hub images through Google's mirror",
      "ci.yml compose-smoke: Build and start the Compose stack",
      "ci.yml compose-smoke: Wait for the app's health and the companion's listener",
      "ci.yml compose-smoke: The page answers",
      "ci.yml compose-smoke: An API read answers with the generated token",
      "ci.yml compose-smoke: The companion answers a tool call through the app"
    ],
    "failure() && steps.changes.outputs.build == 'true'" => [
      "ci.yml compose-smoke: Print the stack's state and logs"
    ],
    "always() && steps.changes.outputs.build == 'true'" => [
      "ci.yml compose-smoke: Tear the stack down"
    ],
    # A push to main makes a calendar version, a tag pushed by hand a release,
    # each once.
    "github.ref == 'refs/heads/main'" => ["release.yml calendar-release"],
    "startsWith(github.ref, 'refs/tags/')" => ["release.yml release"],
    "steps.head.outputs.current == 'true'" => [
      "release.yml calendar-release: Read the API contract version",
      "release.yml calendar-release: Create the release"
    ],
    "steps.head.outputs.current == 'true' && steps.version.outputs.next != ''" => [
      "release.yml calendar-release: Create the annotated tag"
    ]
  }

  # A run script that discards a command's exit status: `|| true`, `|| :`,
  # `set +e` in any of its spellings.
  @discards_exit_status ~r/\|\|\s*(?:true|:)(?:[\s;)]|$)|\bset\s+\+[a-z]*e|\bset\s+\+o\s+errexit/

  setup_all do
    workflows = Workflows.all()
    %{workflows: workflows, jobs: workflows[".github/workflows/ci.yml"]["jobs"]}
  end

  # User story (security review 2026-11, N-79):
  # As the owner whose merge rests on green gates instead of a read of the
  # workflows,
  # I want every gate pinned as the whole of a step that fails its job, and
  # no job or step allowed to fail without failing the run,
  # so that a workflow change that makes a gate optional fails a test instead
  # of passing every one.
  #
  # Acceptance criteria:
  # - Each gate of the list above is one step of its job whose `run` is the
  #   gate's text and nothing else, with no key beside its name but an `if:`.
  # - The jobs and the steps that carry an `if:` are the ones listed with it
  #   above, in every workflow; when the checks run is the next case's.
  # - Every job of a workflow holds a gate of the list, or its script is run
  #   by workflow_scripts_test.exs; a new job is entered in one of the two.
  # - No job and no step of any workflow carries `continue-on-error`.
  # - No run script of any workflow discards a command's exit status
  #   (`|| true`, `|| :`, `set +e`), and no workflow or job replaces the
  #   shell: the runner's default for a `run:` script is `bash -e`.
  test "every gate is the whole of a step that can fail the run", %{jobs: jobs} = context do
    for {job, command} <- @gates do
      steps = Enum.filter(jobs[job]["steps"], &(String.trim(&1["run"] || "") == command))

      assert [step] = steps,
             "job #{job} must hold exactly one step whose `run` is, in full:\n#{command}"

      assert Map.keys(step) -- ["if"] == ~w(name run),
             "job #{job}: the step `#{step["name"]}` carries more than its gate: " <>
               inspect(Map.drop(step, ["name", "run"]))
    end

    assert conditions(context.workflows) == @conditions

    gated = @gates |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
    listed = Map.update!(@scripted, ".github/workflows/ci.yml", &Enum.sort(&1 ++ gated))

    assert Map.new(context.workflows, fn {path, workflow} ->
             {path, Map.keys(workflow["jobs"])}
           end) ==
             listed

    for {path, workflow} <- context.workflows do
      refute Map.has_key?(workflow, "defaults"), "#{path} replaces the default shell"

      for {job, spec} <- workflow["jobs"] do
        for key <- ~w(continue-on-error defaults) do
          refute Map.has_key?(spec, key), "#{path}: job #{job} carries `#{key}`"
        end

        for step <- spec["steps"] || [] do
          refute Map.has_key?(step, "continue-on-error"),
                 "#{path}: job #{job}, step `#{step["name"]}` carries `continue-on-error`"

          refute to_string(step["run"]) =~ @discards_exit_status,
                 "#{path}: job #{job}, step `#{step["name"]}` discards an exit status:\n" <>
                   to_string(step["run"])
        end
      end
    end
  end

  # User story (security review 2026-11, N-79):
  # As the owner whose merge rests on green gates instead of a read of the
  # workflows,
  # I want what stands around the gates pinned as well: when the two
  # workflows run, and with which environment and on what terms each job does,
  # so that every pull request runs every gate as a contributor runs it.
  #
  # Acceptance criteria, read from the parsed ci.yml and
  # commit-authorship.yml:
  # - Each runs for a push to main and for every pull request: no filter by
  #   path, branch or type.
  # - No environment, default or other setting stands on the workflow. Each
  #   job states what @jobs lists for it and nothing else beside its steps
  #   and the keys that only size it (@sizes_a_job).
  # - No step sets a variable or a path for the steps after it
  #   (GITHUB_ENV, GITHUB_PATH).
  # - The two gates whose script reads the event take the event's SHAs from
  #   their environment and nothing else, on no condition of their own.
  test "every pull request runs every gate, in the environment the workflow states",
       %{workflows: workflows} do
    for {path, jobs} <- @jobs do
      assert {path, terms_problems(workflows[path], jobs)} == {path, []}
    end

    for {path, job, name, env} <- [
          {".github/workflows/ci.yml", "migration-immutability",
           "Reject any change to an existing migration",
           %{"BASE_SHA" => "${{ github.event.pull_request.base.sha }}"}},
          {".github/workflows/commit-authorship.yml", "human-accountability",
           "Verify every commit is authored by an accountable human",
           %{
             "PR_BASE_SHA" => "${{ github.event.pull_request.base.sha }}",
             "PR_HEAD_SHA" => "${{ github.event.pull_request.head.sha }}",
             "PUSH_BEFORE_SHA" => "${{ github.event.before }}"
           }}
        ] do
      step = Workflows.step!(workflows[path]["jobs"][job], name)
      assert Map.delete(step, "run") == %{"name" => name, "env" => env}
    end
  end

  test "a filter, a condition or an environment around the gates is found",
       %{workflows: workflows} do
    path = ".github/workflows/ci.yml"
    ci = workflows[path]

    changed = fn keys, value -> put_in(ci, keys, value) end
    job = fn key, value -> changed.(["jobs", "pre-commit", key], value) end
    skip = %{"SKIP" => "check-invisible-unicode"}
    sets_env = %{"run" => ~s(echo "SKIP=check-invisible-unicode" >> "$GITHUB_ENV")}

    for {name, workflow} <- [
          {"paths a pull request is not read for",
           changed.(["on", "pull_request"], %{"paths-ignore" => ["docs/**", "**/*.md"]})},
          {"paths alone", changed.(["on", "pull_request"], %{"paths" => ["lib/**"]})},
          {"the first push only", changed.(["on", "pull_request"], %{"types" => ["opened"]})},
          {"no pull request", changed.(["on"], %{"push" => %{"branches" => ["main"]}})},
          {"a filtered push", changed.(["on", "push", "paths"], ["lib/**"])},
          {"the job's environment", job.("env", skip)},
          {"the workflow's environment", changed.(["env"], skip)},
          {"an environment set by a step before the gate",
           update_in(ci, ["jobs", "pre-commit", "steps"], &[sets_env | &1])},
          {"a condition", job.("if", "github.actor != 'someone'")},
          {"an empty matrix", job.("strategy", %{"matrix" => %{"part" => []}})},
          {"another machine", job.("runs-on", "self-hosted")},
          {"an image of its own", job.("container", "example.invalid/gates:latest")},
          {"a job that may not run before it", job.("needs", "compose-smoke")},
          {"no job", update_in(ci, ["jobs"], &Map.delete(&1, "pre-commit"))}
        ] do
      assert [_ | _] = terms_problems(workflow, @jobs[path]), name
    end

    assert terms_problems(job.("timeout-minutes", 10), @jobs[path]) == []
  end

  # What in a parsed workflow keeps a gate of `jobs` (its keys beside the
  # steps, by job) from running for a pull request, or runs it on other terms.
  defp terms_problems(workflow, jobs) do
    every_change = %{"push" => %{"branches" => ["main"]}, "pull_request" => nil}

    on =
      if workflow["on"] == every_change, do: [], else: ["runs on #{inspect(workflow["on"])}"]

    around =
      for key <- Map.keys(workflow) -- ~w(name on permissions concurrency jobs),
          do: "the workflow carries `#{key}`"

    stated =
      Map.new(workflow["jobs"], fn {job, spec} ->
        {job, Map.drop(spec, ["steps" | @sizes_a_job])}
      end)

    terms =
      for job <- Enum.uniq(Map.keys(jobs) ++ Map.keys(stated)),
          stated[job] != jobs[job],
          do: "job #{job} states #{inspect(stated[job])}, not #{inspect(jobs[job])}"

    handed_on =
      for {job, spec} <- workflow["jobs"],
          step <- spec["steps"] || [],
          to_string(step["run"]) =~ ~r/GITHUB_(ENV|PATH)\b/,
          do: "job #{job}, step `#{step["name"]}` sets the environment of the steps after it"

    on ++ around ++ terms ++ handed_on
  end

  # User story (Sprint 15 plan D-7; #924; #995; #1218; Sprint 24 M1;
  # Sprint 36 S6):
  # As the owner whose merge rests on green gates,
  # I want each gate to run after what it judges by is set up,
  # so that it goes red for a defect and not for the runner's own npm, and
  # never passes over a browser, a build or a database it did not prepare.
  test "a step runs after the steps it builds on", %{jobs: jobs} do
    for {job, in_this_order} <- [
          {"quality",
           [
             "mix compile --force --warnings-as-errors",
             "mix gettext.extract --check-up-to-date"
           ]},
          # The runner image's npm asks an audit endpoint the registry retires.
          {"quality", ["actions/setup-node@", "npm ci --ignore-scripts --prefix mcp-server"]},
          {"advisories",
           [
             "actions/setup-node@",
             "npm audit --audit-level=high --prefix mcp-server",
             "npm audit --audit-level=high --prefix test/browser"
           ]},
          {"browser",
           [
             "actions/setup-node@",
             "npm ci --ignore-scripts --prefix test/browser",
             "npx --prefix test/browser playwright install --with-deps chromium",
             # The fallback font the layout walks measure every bar in
             # (test/browser/fonts.js).
             "apt-get install -y --no-install-recommends fonts-dejavu-core",
             "MIX_ENV=test mix ecto.migrate",
             "mix test test/browser --only browser"
           ]},
          {"docs-site",
           [
             "actions/setup-node@",
             "npm ci --ignore-scripts --prefix test/browser",
             "npx --prefix test/browser playwright install --with-deps chromium",
             "bundle install",
             "bundle exec jekyll build -s docs -d _site",
             "python3 scripts/check_docs_links.py _site",
             "node test/docs_site/walk.js _site"
           ]},
          {"migration-roundtrip", ["mix ecto.rollback", "mix test --only seeded_upgrade"]},
          # The daemon takes Google's mirror before the build pulls (#1218).
          {"compose-smoke", ["registry-mirrors", "docker compose up --build -d"]}
        ] do
      steps = Enum.map(jobs[job]["steps"], &(to_string(&1["uses"]) <> to_string(&1["run"])))
      places = Enum.map(in_this_order, fn text -> Enum.find_index(steps, &(&1 =~ text)) end)

      refute nil in places, "job #{job} lacks a step of #{inspect(in_this_order)}"

      assert places == Enum.sort(places),
             "job #{job}: #{inspect(in_this_order)} at #{inspect(places)}"
    end

    # Each seeded case carries the tag its step runs, so none is left out.
    for file <- Path.wildcard("test/portfolixir/seeded_upgrade/*_test.exs") do
      assert File.read!(file) =~ "@moduletag :seeded_upgrade", file
    end
  end

  # User story (security review 2026-10-12, H68):
  # As the owner whose merge rests on green gates instead of a read of the
  # workflows,
  # I want the workflows' pull-request trust model pinned: least-privilege
  # tokens declared for each whole workflow, and no trigger that runs with a
  # write token or secrets on behalf of someone else's change,
  # so that a change that widens a token or adds such a trigger fails a gate
  # instead of passing every one.
  #
  # Acceptance criteria:
  # - Every workflow declares workflow-level `permissions:`: ci.yml and
  #   commit-authorship.yml exactly `contents: read`, release.yml exactly
  #   `contents: write`; a new workflow needs its own entry here.
  # - No job widens its workflow's token: a job-level `permissions:` names
  #   only scopes the workflow grants, at the same or a lower level.
  # - No workflow is triggered by pull_request_target, workflow_run or
  #   issue_comment.
  test "every workflow pins its token and refuses the triggers that run foreign changes with it",
       %{workflows: workflows} do
    expected = %{
      ".github/workflows/ci.yml" => %{"contents" => "read"},
      ".github/workflows/commit-authorship.yml" => %{"contents" => "read"},
      ".github/workflows/release.yml" => %{"contents" => "write"}
    }

    assert Map.keys(workflows) == Map.keys(expected), "a workflow has no entry here"

    for {path, workflow} <- workflows do
      granted = workflow["permissions"]

      assert granted == expected[path],
             "#{path}: workflow-level permissions are #{inspect(granted)}, " <>
               "not #{inspect(expected[path])}"

      for {job, spec} <- workflow["jobs"], Map.has_key?(spec, "permissions") do
        assert is_map(spec["permissions"]),
               "#{path}: job #{job} grants #{inspect(spec["permissions"])}"

        for {scope, level} <- spec["permissions"] do
          assert permission_rank(level) <= permission_rank(granted[scope]),
                 "#{path}: job #{job} widens #{scope} to #{level}"
        end
      end

      triggers = triggers(workflow)
      assert triggers != [], "#{path}: no trigger read"

      for trigger <- ~w(pull_request_target workflow_run issue_comment) do
        refute trigger in triggers, "#{path}: triggered by #{trigger}"
      end
    end
  end

  # User story (#772, the triage's L11; N-81):
  # As a maintainer whose CI runs third-party actions,
  # I want every action pinned to a commit SHA with its version tag in a
  # comment,
  # so that a moved or compromised tag cannot change what runs on the runner,
  # and Dependabot's github-actions ecosystem still sees the version to bump.
  #
  # Acceptance criteria:
  # - Every `uses` of every workflow names an action by a 40-hex-digit commit.
  #   That holds for a step's `uses` and for a job's, which would call a
  #   reusable workflow.
  # - Each stands on a line of its own that reads `uses: <action>@<commit>
  #   # vX.Y.Z`, once for every time the workflow uses the action: the
  #   comment is the one thing a parser drops, so the lines are read as text.
  test "every GitHub Actions step is pinned to a commit SHA", %{workflows: workflows} do
    used =
      for {path, workflow} <- workflows,
          {job, spec} <- workflow["jobs"],
          holder <- [spec | spec["steps"] || []],
          Map.has_key?(holder, "uses"),
          do: {path, job, holder["uses"]}

    assert used != []

    for {path, job, action} <- used do
      assert is_binary(action) and action =~ ~r|^[\w.-]+/[\w.-]+@[0-9a-f]{40}$|,
             "#{path}: job #{job} uses an action that is not pinned to a commit SHA: " <>
               inspect(action)
    end

    for {{path, action}, uses} <-
          Enum.frequencies_by(used, fn {path, _job, action} -> {path, action} end) do
      commented =
        path
        |> File.read!()
        |> String.split("\n")
        |> Enum.count(
          &(String.trim(&1) =~ ~r/^(- )?uses: #{Regex.escape(action)} # v\d+(\.\d+)*$/)
        )

      assert commented == uses,
             "#{path} uses #{action} #{uses} time(s) and has #{commented} line(s) " <>
               "`uses: #{action} # vX.Y.Z`"
    end
  end

  # User story (E25 S8, F61 -- #893):
  # As a maintainer whose workflows run on pull requests from anyone,
  # I want every run script to read refs and SHAs from its environment, and
  # every checkout that never pushes to drop the job token once it is done,
  # so that a crafted ref name reaches a script as data rather than as shell
  # text, and no later step -- a dependency's install script, a hook -- finds
  # the token in .git/config.
  #
  # Acceptance criteria:
  # - No step's `run` script in any workflow contains a `${{ }}` context
  #   expression; the values reach the script through the step's `env:`.
  # - Every actions/checkout step sets `with.persist-credentials` to `false`:
  #   no workflow here pushes.
  test "run scripts read no context expressions and checkouts keep no token",
       %{workflows: workflows} do
    steps =
      for {path, workflow} <- workflows,
          {_job, spec} <- workflow["jobs"],
          step <- spec["steps"] || [],
          do: {path, step}

    scripts = for {path, %{"run" => script}} <- steps, do: {path, script}
    checkouts = for {_, %{"uses" => "actions/checkout" <> _}} = step <- steps, do: step

    # The walk found what it polices, so a passing run is not a vacuous one.
    assert scripts != []
    assert checkouts != []

    for {path, script} <- scripts do
      assert is_binary(script), "#{path}: a `run` that is no script: #{inspect(script)}"

      refute script =~ "${{",
             "#{path}: a run script interpolates a context expression:\n#{script}"
    end

    for {path, checkout} <- checkouts do
      assert get_in(checkout, ["with", "persist-credentials"]) == false,
             "#{path}: a checkout leaves the job token in .git/config: #{inspect(checkout)}"
    end
  end

  # User story (issue 659, ADR-0026 step 5; Sprint 17 plan D-11, #997; #1189):
  # As a self-hosted operator upgrading between merges,
  # I want a release on every push to main that changes shipped code and on
  # every version tag pushed by hand, and nothing else in that workflow,
  # so that each merge that reaches my images has a rollback point, and none
  # is an artifact someone installs.
  #
  # Acceptance criteria:
  # - Tags `v*` and `X.Y.Z` make a release, and so does a push to main whose
  #   change is one of the shipped paths; workflow_scripts_test.exs holds that
  #   list equal to the one the Compose smoke test builds on, and runs it.
  #   Which job answers which is in the list of conditions above.
  # - One calendar release at a time, and none is cancelled half made.
  # - The jobs use no action but the checkout: nothing is uploaded.
  test "the release workflow runs on version tags and on pushes of shipped code",
       %{workflows: workflows} do
    release = workflows[".github/workflows/release.yml"]
    assert triggers(release) == ["push"]
    assert release["on"]["push"]["tags"] == ["v*", "[0-9]*.[0-9]*.[0-9]*"]
    assert release["on"]["push"]["branches"] == ["main"]

    assert Map.keys(release["jobs"]) == ["calendar-release", "release"]
    calendar = release["jobs"]["calendar-release"]

    assert calendar["concurrency"] ==
             %{"group" => "calendar-release", "cancel-in-progress" => false}

    for {_job, spec} <- release["jobs"], %{"uses" => action} <- spec["steps"] do
      assert action =~ ~r|^actions/checkout@|
    end
  end

  # User story (Sprint 20, D-3 as noted on 2026-10-08):
  # As the owner who signs off the build route,
  # I want the job that builds the Compose deployment bounded, on a token that
  # reads the repository only, and unable to publish what it built,
  # so that a change to it cannot hold a runner for hours or ship an image.
  # What its steps do is workflow_scripts_test.exs's subject.
  test "the compose-smoke job is bounded, reads only and publishes nothing", %{jobs: jobs} do
    job = jobs["compose-smoke"]
    assert job["runs-on"] == "ubuntu-latest"
    assert job["timeout-minutes"] in 1..60
    assert job["permissions"] == %{"contents" => "read"}
    assert job["concurrency"]["group"] =~ ~r/^compose-smoke-/

    for step <- job["steps"] do
      refute to_string(step["run"]) =~ ~r/docker (?:compose )?(?:push|login|tag)\b/, step["name"]
    end
  end

  # User story (Sprint 24 M1, plan D-5; Sprint 23 retrospective,
  # carry-forward 5):
  # As the owner whose merge rests on green gates,
  # I want the browser tests to run in CI on a Playwright version the
  # repository pins,
  # so that a browser behaviour pinned by a test is checked on every push,
  # not only when someone remembers to run it.
  #
  # Acceptance criteria:
  # - test/browser has its own package.json and lockfile, `playwright` pinned
  #   to one exact version in both, and Dependabot watches them.
  # - The job runs once per part of the split its command names, each under its
  #   own number: a part left out would leave its walks unrun and CI green.
  # - It does not install Inter, which the app ships, so the walks prove the
  #   page brings it (Sprint 30 F1, #1221).
  # - Every browser script launches Chromium through one helper that takes an
  #   optional PLAYWRIGHT_CHROMIUM_EXECUTABLE.
  test "the browser tests run in CI on the Playwright version their lockfile pins",
       %{jobs: jobs} do
    package = "test/browser/package.json" |> File.read!() |> Jason.decode!()
    lock = "test/browser/package-lock.json" |> File.read!() |> Jason.decode!()

    pinned = get_in(package, ["devDependencies", "playwright"])
    assert pinned =~ ~r/^\d+\.\d+\.\d+$/, "playwright is pinned exactly, not by a range"
    assert get_in(lock, ["packages", "node_modules/playwright", "version"]) == pinned

    dependabot = YamlElixir.read_from_file!(".github/dependabot.yml")["updates"]

    assert Enum.any?(
             dependabot,
             &(&1["package-ecosystem"] == "npm" and &1["directory"] == "/test/browser")
           )

    job = jobs["browser"]
    assert job["needs"] == "pre-commit"
    {_name, command} = List.keyfind(@gates, "browser", 0)
    [_, parts] = Regex.run(~r/ --partitions (\d+)$/, command)

    assert job["strategy"] == %{
             "fail-fast" => false,
             "matrix" => %{"part" => Enum.to_list(1..String.to_integer(parts))}
           }

    assert job["env"] == %{"MIX_TEST_PARTITION" => "${{ matrix.part }}"}

    for step <- job["steps"], do: refute(to_string(step["run"]) =~ "fonts-inter", step["name"])

    # launch.js alone starts Chromium; settle.js, fonts.js and walk.js help the
    # walks, section_rows.js asks on dashboard_widths.js's pages, and none of
    # them starts one. A walk that measures how the app is drawn launches
    # through measure.js, which requires launch.js itself.
    scripts = Path.wildcard("test/browser/*.js") -- ["test/browser/launch.js"]
    helpers = for name <- ~w(settle fonts walk section_rows), do: "test/browser/#{name}.js"
    assert scripts -- helpers != []

    for script <- scripts do
      source = File.read!(script)
      refute source =~ "chromium.launch(", "#{script} launches Chromium on its own"

      assert script in helpers or source =~ ~r{require\("\./(?:launch|measure)"\)},
             "#{script} launches Chromium on its own"
    end

    assert File.read!("test/browser/launch.js") =~ "PLAYWRIGHT_CHROMIUM_EXECUTABLE"
  end

  # User story (Sprint 36 S6):
  # As the owner whose merge rests on green gates instead of a read of the
  # documentation site,
  # I want CI to build the site with the gems GitHub Pages builds it with,
  # so that a broken link, a lost anchor or a page template that no longer
  # draws turns a check red before the site is published.
  #
  # Acceptance criteria:
  # - .github/docs-site/Gemfile pins the `github-pages` gem at 233 in the
  #   `:jekyll_plugins` group, so its GitHub Pages defaults apply as on
  #   Pages, and its lockfile pins that version and Jekyll 3.10.0.
  # - The job, after pre-commit, reads that Gemfile through its BUNDLE_GEMFILE
  #   and installs it frozen to the lockfile.
  # - The walk launches Chromium through test/browser/launch.js.
  test "the docs-site job builds with the gems GitHub Pages builds with", %{jobs: jobs} do
    gemfile = File.read!(".github/docs-site/Gemfile")
    lock = File.read!(".github/docs-site/Gemfile.lock")

    assert gemfile =~ ~r/group :jekyll_plugins do\n\s+gem "github-pages", "= 233"\n\s*end/
    assert lock =~ "    github-pages (233)\n"
    assert lock =~ "    jekyll (3.10.0)\n"

    job = jobs["docs-site"]
    assert job["needs"] == "pre-commit"
    assert job["env"]["BUNDLE_GEMFILE"] == ".github/docs-site/Gemfile"
    assert job["env"]["BUNDLE_FROZEN"] == "true"

    walk = File.read!("test/docs_site/walk.js")
    assert walk =~ ~s{require("../browser/launch")}
    refute walk =~ "chromium.launch("
  end

  # User story (issue 654; #682 follow-on; issue 653):
  # As a maintainer whose test suite is the mechanical guard behind money
  # math,
  # I want a red run to mean a defect and to keep its evidence,
  # so that the next red run is not assumed to be the flake, and a failure
  # that scrolled out of the log window stays recoverable.
  #
  # Acceptance criteria:
  # - The test job uploads the log its gate tees, whatever the outcome.
  # - Async assertions wait at least a second for a condition that coverage
  #   instrumentation slows down: a timeout, not a delay, set for the whole
  #   suite. `refute_receive_timeout` stays short, because a negative
  #   assertion always waits it out.
  # - A phx-change form without an id, whose warnings once flooded the log,
  #   fails the test that renders it.
  test "a red test run is a defect and keeps its log", %{jobs: jobs} do
    upload = Workflows.step!(jobs["test"], "Upload test output artifact")
    assert upload["uses"] =~ ~r|^actions/upload-artifact@|
    assert upload["if"] == "always()"
    assert upload["with"]["path"] == "test-output.log"

    assert Application.fetch_env!(:ex_unit, :assert_receive_timeout) >= 1_000
    assert Application.fetch_env!(:ex_unit, :refute_receive_timeout) <= 200
    assert Application.fetch_env!(:phoenix_live_view, :test_warnings)[:missing_form_id] == :raise
  end

  # User story (#924, Sprint 17 Lane D; N-80):
  # As a contributor who runs the documented checks before a push,
  # I want every copy of the local gate list to run the catalogue check right
  # after the compile, and Sobelow and Dialyzer as CI runs them,
  # so that a branch that passes on my machine passes CI, and a label added
  # without its catalogue entry stops before it reaches a screen in English.
  test "each local gate list runs the catalogue check, Sobelow and Dialyzer as CI does" do
    catalogues = "mix gettext.extract --check-up-to-date"
    sobelow = "mix sobelow --skip --exit --no-config"

    for file <- ["AGENTS.md", "CONTRIBUTING.md", ".github/pull_request_template.md"] do
      list = File.read!(file)
      assert list =~ "mix compile --force --warnings-as-errors\n#{catalogues}\n", file
      assert list =~ "mix credo --strict\n#{sobelow}\nmix dialyzer --format short\n", file
    end

    template = File.read!(".github/pull_request_template.md")
    assert template =~ "- `#{catalogues}`:"
    assert template =~ "- `#{sobelow}`:"
    assert File.read!("AGENTS.md") =~ "npm audit --audit-level=high --prefix test/browser"
  end

  # User story (#382, Sprint 11 plan D-2; #1006, Sprint 18 Lane M; security
  # review 2026-11, N-80):
  # As the owner whose merge rests on green gates instead of a read of the
  # code,
  # I want Sobelow and Dialyzer to waive a finding only where a reviewed line
  # says so -- an annotation with its reason, or an entry of the skip file,
  # so that no file either tool reads without being told to can switch a
  # finding off while the workflow and the skip file stay as they are.
  #
  # Acceptance criteria:
  # - .sobelow-skips holds exactly two entries: the Config.HTTPS finding on
  #   config/prod.exs and the Config.CSWH finding on the endpoint's socket,
  #   which have no function or pipeline to annotate. A fingerprint names the
  #   finding's type, file and line only, so an entry added, moved or
  #   replaced is a change to this test, not a quiet line in the skip file.
  # - Each skipped finding's type heads a comment in the file giving its
  #   reason and the test that pins what the waiver relies on.
  # - No configuration file of either tool exists: Sobelow's can ignore
  #   findings, files and confidence levels in a local run, and dialyxir reads
  #   .dialyzer_ignore.exs when it is there. mix.exs configures Dialyzer's PLT
  #   and nothing else, so no key names an ignore file or drops a class.
  # - The agents' project context says the same.
  test "no file waives a Sobelow or Dialyzer finding but the two reasoned skips" do
    lines = ".sobelow-skips" |> File.read!() |> String.split("\n", trim: true)
    {comments, entries} = Enum.split_with(lines, &String.starts_with?(&1, "#"))

    assert entries == [
             "Config.CSWH: Cross-Site Websocket Hijacking,lib/portfolixir_web/endpoint.ex:20,3F5BF3D",
             "Config.HTTPS: HTTPS Not Enabled,config/prod.exs:0,2B5C077"
           ]

    for {type, test_file} <- [
          {"Config.HTTPS", "session_hardening_test.exs"},
          {"Config.CSWH", "live_socket_origin_test.exs"}
        ] do
      assert Enum.any?(comments, &String.starts_with?(&1, "# #{type} (")),
             "#{type} has no reason in .sobelow-skips"

      assert Enum.any?(comments, &String.contains?(&1, test_file)),
             "#{type}'s reason names no test that pins it"

      assert [_ | _] = Path.wildcard("test/portfolixir_web/**/#{test_file}"),
             "#{test_file} is gone"
    end

    for file <- [".sobelow-conf", ".dialyzer_ignore.exs"], do: refute(File.exists?(file), file)

    assert Mix.Project.config()[:dialyzer] |> Keyword.keys() |> Enum.sort() ==
             [:plt_add_apps, :plt_core_path, :plt_local_path],
           "mix.exs configures more of Dialyzer than its PLT"

    project_context =
      "_bmad-output/project-context.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert project_context =~
             "Sobelow runs as `mix sobelow --skip --exit --no-config`, with no `--ignore`"

    assert project_context =~ "`.sobelow-skips`"
    refute project_context =~ "--ignore Config.CSP,Config.HTTPS"
  end

  # User story (#772 -- Sprint 11 Lane D; D-3 of the 2026-09-05 security triage;
  # issue 659):
  # As a maintainer whose dependency tree carried three cowlib advisories
  # with no fixed release,
  # I want the HTTP server to be Bandit, Phoenix 1.8's default, CI to pin no
  # Hex, and nothing here to deploy,
  # so that cowlib stays out of the tree, the advisory gates run on the
  # current Hex, and `mix coveralls` runs without a word about the environment.
  test "the app serves on Bandit, coverage runs in the test environment, nothing deploys",
       %{jobs: jobs} do
    assert Application.get_env(:portfolixir, PortfolixirWeb.Endpoint)[:adapter] ==
             Bandit.PhoenixAdapter

    lock = File.read!("mix.lock")

    for package <- ~w(cowboy cowlib plug_cowboy cowboy_telemetry ranch) do
      refute lock =~ ~s("#{package}":), "#{package} is in mix.lock"
    end

    for {job, spec} <- jobs, step <- spec["steps"] do
      refute to_string(step["run"]) =~ "mix local.hex", "job #{job} pins Hex"
    end

    assert Portfolixir.MixProject.cli()[:preferred_envs][:coveralls] == :test
    refute File.exists?("deploy")
  end

  # User story (#1099):
  # As a maintainer starting a BMAD skill in a Claude Code web session,
  # I want the committed `_bmad/config.toml` to carry the user-scope defaults
  # that BMAD 6.12.1's installer writes there,
  # so that a fresh cloud clone renders `bmad-build` without the gitignored
  # `_bmad/config.user.toml` and without a seeding step of our own.
  #
  # Acceptance criteria:
  # - `_bmad/config.toml` holds `user_name` and `communication_language`
  #   under `[core]` and `user_skill_level` under `[modules.bmm]`.
  # - The web session hook seeds no `_bmad/config.user.toml`, which stays
  #   gitignored.
  test "the committed BMAD config carries the user-scope defaults a fresh clone renders with" do
    config = File.read!("_bmad/config.toml")

    assert config =~ ~r/^\[core\]\nuser_name = "[^"]+"\ncommunication_language = "[^"]+"\n/m
    assert config =~ ~r/^\[modules\.bmm\]\nuser_skill_level = "[^"]+"\n/m

    refute File.read!(".claude/hooks/session-start.sh") =~ "seed-bmad-user-config"

    assert {"_bmad/config.user.toml\n", 0} =
             System.cmd("git", ["check-ignore", "_bmad/config.user.toml"])
  end

  # The jobs and the steps that carry an `if:`, by the condition, in the
  # file's order.
  defp conditions(workflows) do
    carriers =
      for {path, workflow} <- workflows,
          {job, spec} <- workflow["jobs"],
          name = "#{Path.basename(path)} #{job}",
          {name, holder} <- [
            {name, spec} | Enum.map(spec["steps"] || [], &{"#{name}: #{&1["name"]}", &1})
          ],
          Map.has_key?(holder, "if"),
          do: {holder["if"], name}

    Enum.group_by(carriers, &elem(&1, 0), &elem(&1, 1))
  end

  defp permission_rank("write"), do: 2
  defp permission_rank("read"), do: 1
  defp permission_rank(_none), do: 0

  defp triggers(%{"on" => on}) when is_map(on), do: Map.keys(on)
  defp triggers(%{"on" => on}), do: List.wrap(on)
end
