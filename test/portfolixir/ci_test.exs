defmodule Portfolixir.CITest do
  use ExUnit.Case, async: true

  alias Portfolixir.ComposeFile

  @migration_gate "Reject any change to an existing migration"

  # A scratch repository's git reads neither the user's nor the system's
  # configuration (no rename default, hook or signing setting of the machine
  # running the suite), and commits under a synthetic identity.
  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_NOSYSTEM", "1"},
    {"GIT_AUTHOR_NAME", "Synthetic Author"},
    {"GIT_AUTHOR_EMAIL", "author@example.invalid"},
    {"GIT_COMMITTER_NAME", "Synthetic Author"},
    {"GIT_COMMITTER_EMAIL", "author@example.invalid"}
  ]

  # Every command of ci.yml whose failure must turn the run red, with the job
  # that holds it and the `if:` its step carries (nil: none). A gate is the
  # whole of its step's `run`, so the text here is the whole script: nothing
  # before, after or beside the command decides the step's exit status.
  @runs_after_a_red_step "${{ !cancelled() }}"
  @gates [
    {"pre-commit", "pre-commit run --all-files", nil},
    {"test", "mix format --check-formatted", nil},
    {"test", "set -o pipefail\nMIX_ENV=test mix coveralls.json 2>&1 | tee test-output.log", nil},
    {"quality", "mix deps.unlock --check-unused", nil},
    {"quality", "mix compile --force --warnings-as-errors", nil},
    {"quality", "mix gettext.extract --check-up-to-date", nil},
    {"quality", "npm test --prefix mcp-server", nil},
    {"quality", "npm run build --prefix mcp-server", nil},
    {"quality", "mix credo --strict", nil},
    {"quality", "mix sobelow --skip --exit --no-config", nil},
    {"quality", "mix dialyzer --format short", nil},
    {"advisories", "mix hex.audit", nil},
    {"advisories", "mix deps.audit", @runs_after_a_red_step},
    {"advisories", "npm audit --audit-level=high --prefix mcp-server", @runs_after_a_red_step},
    {"advisories", "npm audit --audit-level=high --prefix test/browser", @runs_after_a_red_step},
    {"browser", "mix test test/browser --only browser --partitions 2", nil},
    {"migration-roundtrip",
     "MIX_ENV=test mix ecto.migrate\nMIX_ENV=test mix ecto.rollback\nMIX_ENV=test mix ecto.migrate",
     nil},
    {"migration-roundtrip", "MIX_ENV=test mix test --only seeded_upgrade", nil},
    {"docs-site", "bundle exec jekyll build -s docs -d _site", nil},
    {"docs-site", "python3 scripts/check_docs_links.py _site", nil},
    {"docs-site", "node test/docs_site/walk.js _site", nil}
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
          "strategy" => %{"fail-fast" => false, "matrix" => %{"part" => [1, 2]}},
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

  # A run script that discards a command's exit status: `|| true`, `|| :`,
  # `set +e` in any of its spellings.
  @discards_exit_status ~r/\|\|\s*(?:true|:)(?:[\s;)]|$)|\bset\s+\+[a-z]*e|\bset\s+\+o\s+errexit/

  # Long enough that an edit keeps it above git's 50% rename-similarity
  # threshold, so a renamed-and-edited copy is reported as a rename.
  @migration """
  defmodule Portfolixir.Repo.Migrations.CreateWidgets do
    use Ecto.Migration

    def change do
      create table(:widgets) do
        add :name, :string, null: false
        add :size, :integer
        add :colour, :string
        timestamps()
      end

      create index(:widgets, [:name])
    end
  end
  """

  # User story:
  # As a maintainer keeping CI focused,
  # I want CI to run code coverage without deployment workflows,
  # so that the base branch proves quality without carrying staging or
  # deploy machinery. (The notes-only Release workflow is sanctioned
  # separately — issue 659; it builds nothing and deploys nothing.)
  #
  # Acceptance criteria:
  # - CI runs mix coveralls.
  # - mix coveralls is configured to run in the test environment by default.
  # - The test dependencies include excoveralls.
  # - No image build or deploy workflow remains.
  # - Runtime-deploy automation files are absent; the local release image
  #   exists per ADR-0045 §2.
  test "ci keeps coverage while deployment automation stays out" do
    ci_workflow = File.read!(".github/workflows/ci.yml")
    mix_file = File.read!("mix.exs")

    assert ci_workflow =~ "mix coveralls"
    assert mix_file =~ ":excoveralls"
    assert mix_file =~ "preferred_envs:"
    assert mix_file =~ ~s(coveralls: :test)

    refute File.exists?(".github/workflows/build-image.yml")
    refute File.exists?(".github/workflows/deploy.yml")
    refute File.exists?("deploy")
    refute File.exists?("docs/deployment.md")
    refute File.exists?(".github/CODEOWNERS")

    # ADR-0045 §2 (D-2, signed 2026-09-05): the documented home deployment is a
    # production configuration built from a release. The release image and the
    # migration entrypoint are the operator's local build, never a published
    # artifact; the deploy-automation refutes above are unchanged.
    assert File.exists?("Dockerfile.release")
    assert File.exists?("lib/portfolixir/release.ex")
  end

  # User story:
  # As a maintainer guarding the dependency tree,
  # I want CI to fail on known Hex security advisories,
  # so that vulnerable dependencies cannot land on the base branch unnoticed.
  #
  # Acceptance criteria:
  # - The advisories job runs `mix deps.audit` (H63 moved it there from the
  #   quality job).
  # - The mix_audit dependency stays declared.
  # - The historical "intentionally NOT wired" placeholder is gone.
  test "ci audits hex dependencies for security advisories" do
    ci_workflow = File.read!(".github/workflows/ci.yml")
    mix_file = File.read!("mix.exs")

    assert gate_step!("advisories", "mix deps.audit")
    assert mix_file =~ ":mix_audit"
    refute ci_workflow =~ "intentionally NOT wired"
  end

  # User story:
  # As a self-hosted operator upgrading between sprints,
  # I want every sprint merge to produce a version tag and a GitHub release
  # with generated notes,
  # so that a rollback point and a communicable changelog exist
  # without any manual release work (issue 659, ADR-0026 step 5).
  #
  # Acceptance criteria:
  # - A Release workflow triggers on version-tag pushes — the bare-number
  #   scheme the owner's first release (0.5.0) established, with v* kept
  #   for compatibility — and creates the release with generated notes
  #   from a verified tag.
  # - It builds no installable artifacts and needs only contents: write.
  # - A hand-pushed tag stays the owner's fallback: the sprint workflow's
  #   close-out names it for the case the calendar job below fails (Sprint 17
  #   plan D-11 replaced the owner-run tag of PR #780 with that job).
  test "a tag push creates the GitHub release with generated notes" do
    release = File.read!(".github/workflows/release.yml")

    assert release =~ ~s(tags: ["v*", "[0-9]*.[0-9]*.[0-9]*"])
    assert release =~ "--generate-notes"
    assert release =~ "--verify-tag"
    assert release =~ "contents: write"
    refute release =~ "upload-artifact"

    # Prose wraps freely; the assertions read it as one line.
    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~ "the owner's fallback"
    assert workflow =~ "an annotated tag the owner creates by hand"
  end

  # User story:
  # As a self-hosted operator upgrading between merges,
  # I want every merge that changes shipped code to produce a calendar-
  # versioned release by itself,
  # so that a rollback point exists for every lane PR without waiting for a
  # tag only the owner can push (Sprint 17 plan D-11, issue #997).
  #
  # Acceptance criteria:
  # - The Release workflow also runs on pushes to `main`, but only when the
  #   push touches shipped paths (the release image's and the companion
  #   image's inputs, the two build contexts' .dockerignore files (#1189),
  #   the operator's Compose file); docs, tests, planning artifacts and CI
  #   files make no release.
  # - One job computes the next `YYYY.M.N` (N counts up within the month and
  #   starts at 1), creates an ANNOTATED tag through the API (a tag object,
  #   then the ref), and creates the release in the same job, because a tag
  #   the workflow token pushes triggers no other workflow.
  # - The release carries generated notes from the previous release and names
  #   the API contract version the merge ships.
  # - A re-run on a commit that already carries a calendar tag creates no
  #   second tag, but makes the release if the earlier run made only the tag;
  #   two pushes in a row never compute the same number (one at a time), and
  #   a run whose commit main has moved past tags nothing (the next release's
  #   notes cover it).
  # - No run script contains a context expression (F61): refs and SHAs reach
  #   the script through the environment.
  # - The sprint workflow's close-out and ADR-0026 record the amendment.
  test "a push to main that changes shipped code creates a calendar release" do
    release = File.read!(".github/workflows/release.yml")

    assert release =~ ~s(branches: ["main"])

    for shipped <- ["lib/**", "priv/**", "config/**", "mix.exs", "mix.lock", "mcp-server/src/**"] do
      assert release =~ ~s("#{shipped}"), "#{shipped} is shipped and must trigger a release"
    end

    # The two build contexts' .dockerignore files decide what enters the
    # images, so a change to either is a change to what ships (#1189).
    for context <- [".dockerignore", "mcp-server/.dockerignore"] do
      assert release =~ ~s(      - "#{context}"\n), "#{context} decides what ships"
    end

    for unshipped <- ["docs/**", "test/**", "_bmad-output/**", ".github/**"] do
      refute release =~ ~s("#{unshipped}"), "#{unshipped} is not shipped"
    end

    assert release =~ "startsWith(github.ref, 'refs/tags/')"
    assert release =~ "github.ref == 'refs/heads/main'"
    assert release =~ "git/tags"
    assert release =~ "git/refs"
    assert release =~ "--notes-start-tag"
    assert release =~ "API contract version"
    assert release =~ "concurrency:"
    assert release =~ "cancel-in-progress: false"

    # A re-run after a partial failure (the tag made, the release not) makes
    # the missing release instead of ending green with none, and a run whose
    # commit is no longer main's head tags nothing (PR alpha's closing act, S1).
    assert release =~ ~s(gh release view "$VERSION")
    assert release =~ "git/ref/heads/main"

    # F61: no `${{ ... }}` inside a run block.
    run_blocks =
      Regex.scan(~r/^([ \t]*)run: \|\n((?:\1  .*\n|[ \t]*\n)*)/m, release)
      |> Enum.map(&List.last/1)

    assert run_blocks != []

    for block <- run_blocks do
      refute block =~ "${{", "a run script carries a context expression:\n#{block}"
    end

    workflow =
      "docs/development/sprint-workflow.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert workflow =~ "`YYYY.M.N`"
    assert workflow =~ "Sprint 17 plan D-11"

    adr = File.read!("docs/decisions/0026-epic-batch-workflow.md")
    assert adr =~ "Amendment: calendar versions made by the Release workflow"
  end

  # User story (security review 2026-10-12, H66):
  # As a self-hosted operator pinning or rolling back to a release,
  # I want the deployment guide to say what a release is: a merged point, cut
  # on the push to `main` while CI runs on the same commit, not after it,
  # so that I check the commit's CI run before I rely on it instead of
  # trusting a label no gate stands behind.
  #
  # Acceptance criteria:
  # - While the calendar release runs on the push itself (no CI result is
  #   read before the tag is made), the guide, in English and in German,
  #   calls a release a merged point, not a known-good one, and says to check
  #   the CI run on the release's commit first.
  test "the deployment guide calls a release what the workflow makes it" do
    release = File.read!(".github/workflows/release.yml")

    # The release is cut on the push, beside CI, with nothing that reads CI.
    assert release =~ ~r/^on:\n  push:\n/m
    refute release =~ "check-runs"
    refute release =~ "workflow_run"

    for {path, merged, known_good, check_ci} <- [
          {"docs/home-deployment.md", "a merged point", ~r/known.good/i,
           "check that the CI run on its commit passed"},
          {"docs/de/home-deployment.md", "ein gemergter Stand", ~r/bekannt gute/i,
           "prüfe, ob der CI-Lauf auf seinem Commit grün war"}
        ] do
      guide = path |> File.read!() |> String.replace(~r/\s+/, " ")

      assert guide =~ merged, "#{path}: a release is not called a merged point"
      refute guide =~ known_good, "#{path}: a release is still called known-good"
      assert guide =~ check_ci, "#{path}: no word on checking the release's CI run"
    end
  end

  # The version arithmetic of the calendar job, run as the job runs it: the
  # script is extracted from the workflow and fed fixed inputs, so the test
  # pins the behaviour, not a copy of it.
  test "the calendar job counts up within a month and skips a tagged commit" do
    release = File.read!(".github/workflows/release.yml")

    [script] =
      Regex.run(~r/# calendar-version-begin\n(.*?)# calendar-version-end/s, release,
        capture: :all_but_first
      )

    script = String.replace(script, ~r/^ {10}/m, "")

    run = fn tags, sha ->
      {out, 0} =
        System.cmd("bash", ["-c", script],
          env: [
            {"CALVER_PREFIX", "2026.10."},
            {"CALVER_TAGS", tags},
            {"GITHUB_SHA", sha}
          ]
        )

      String.trim(out)
    end

    assert run.("", "abc") == "next=2026.10.1"
    assert run.("0.14.0\tfff\n2026.10.1\taaa\n2026.10.2\tbbb\n", "abc") == "next=2026.10.3"
    # 2026.1.x and 2026.10x never count toward 2026.10.
    assert run.("2026.1.9\taaa\n2026.10.10\tbbb\n2026.100.1\tccc\n", "abc") == "next=2026.10.11"
    assert run.("2026.10.1\tabc\n", "abc") == "skip=2026.10.1"
  end

  # User story:
  # As a maintainer diagnosing a red CI run,
  # I want the test job's full output preserved as an artifact,
  # so that failures that scroll out of the 5000-line log window stay
  # recoverable (issue 654 — run 31043767212 lost all twenty failure
  # blocks), and I want the warning flood that pushed them out fixed at the
  # source: a phx-change form without an id fails the build (issue 653).
  #
  # Acceptance criteria:
  # - The test step tees its output to a file with pipefail intact.
  # - The artifact uploads on every outcome (if: always()).
  # - config/test.exs raises on LiveView's missing-form-id warning.
  test "test failures survive the log window and form-id warnings are fatal" do
    ci_workflow = File.read!(".github/workflows/ci.yml")

    assert ci_workflow =~ "set -o pipefail"
    assert ci_workflow =~ "tee test-output.log"
    assert ci_workflow =~ "if: always()"
    assert ci_workflow =~ "actions/upload-artifact"

    assert File.read!("config/test.exs") =~ "missing_form_id: :raise"
  end

  # User story:
  # As a maintainer starting the local Docker app,
  # I want the container image to install the expected Hex version during build,
  # so that runtime startup does not print package-manager update warnings.
  #
  # Acceptance criteria:
  # - The Dockerfile pins Hex to the currently expected version.
  # - The pinned Hex version is installed before dependencies are fetched.
  test "docker image pins hex before fetching dependencies" do
    dockerfile = File.read!("Dockerfile")

    assert dockerfile =~ "HEX_VERSION=2.4.2"
    assert dockerfile =~ "mix local.hex ${HEX_VERSION} --force"

    assert String.split(dockerfile, "mix local.hex ${HEX_VERSION} --force")
           |> Enum.at(1)
           |> String.contains?("mix deps.get")
  end

  # User story (#728):
  # As a maintainer whose MCP gates decide whether an MCP change may land,
  # I want the Node version those gates run under pinned, and pinned in the
  # SAME place local runs, the container and the type definitions read,
  # so that the runtime cannot change under the project with no commit, no PR
  # and no failing check -- which is why `@types/node` had nothing to agree
  # with and stayed parked in Sprint 7.
  #
  # Acceptance criteria:
  # - The job running the MCP gates sets up Node explicitly.
  # - `mcp-server/package.json` declares the same major in `engines.node`.
  # - The MCP container image names the same major.
  # - `@types/node` follows that major rather than the registry's latest.
  test "the MCP gates, the container and the type definitions name one Node major" do
    ci_workflow = File.read!(".github/workflows/ci.yml")
    package_json = File.read!("mcp-server/package.json")
    dockerfile = File.read!("mcp-server/Dockerfile")

    assert ci_workflow =~ "actions/setup-node",
           "the MCP gates would otherwise run on whatever Node ubuntu-latest ships"

    # The quality job's MCP gates and the advisories job's npm audit (H63)
    # each set Node up; both name the one major.
    assert [[_, ci_major]] =
             ~r/node-version: ['"](\d+)['"]/ |> Regex.scan(ci_workflow) |> Enum.uniq()

    # The pinned line is an Active LTS major, not the newest release: type
    # definitions describe the runtime, and the runtime is the one the
    # container ships.
    assert package_json =~ ~s("node": ">=#{ci_major} <#{String.to_integer(ci_major) + 1}")
    # An exact tag (24.x.y-alpine, #761) or the floating major both name the
    # same major; the invariant is the major, not the tag shape.
    assert dockerfile =~ ~r/FROM node:#{ci_major}[.-]/
    assert package_json =~ ~s("@types/node": "^#{ci_major}.)
  end

  # User story (the 2026-09-24 runtime hotfix, Sprint 16 plan D-2):
  # As an operator who runs the image the documented deployment builds,
  # I want that image to ship exactly the Elixir and Erlang/OTP patch CI tests,
  # pinned in the same places the agent's toolchain and the dialyzer cache read,
  # so that the runtime cannot fall behind the tested one without a commit --
  # which is how every instance came to run an OTP whose TLS client had
  # published certificate-verification bypasses while CI tested a patched one.
  #
  # Acceptance criteria:
  # - Every CI job names one exact Elixir version and one exact OTP patch.
  # - The dialyzer cache key names the same versions.
  # - The development image and the release build stage are the Hex team's
  #   image for exactly those versions, pinned by tag and digest.
  # - The release runtime stage is the Debian release the build stage was
  #   built on, pinned by tag and digest.
  # - The agent install script defaults to the same versions.
  test "CI, both images, the PLT key and the install script name one Elixir and one OTP" do
    ci_workflow = File.read!(".github/workflows/ci.yml")
    dev_dockerfile = File.read!("Dockerfile")
    release_dockerfile = File.read!("Dockerfile.release")
    install_script = File.read!(".claude/scripts/install-elixir-toolchain.sh")

    elixir_versions =
      Regex.scan(~r/elixir-version: ['"]?([^'"\s]+)['"]?/, ci_workflow, capture: :all_but_first)

    otp_versions =
      Regex.scan(~r/otp-version: ['"]?([^'"\s]+)['"]?/, ci_workflow, capture: :all_but_first)

    assert [[elixir] | _] = elixir_versions
    assert [[otp] | _] = otp_versions
    assert Enum.uniq(elixir_versions) == [[elixir]], "CI jobs disagree on the Elixir version"
    assert Enum.uniq(otp_versions) == [[otp]], "CI jobs disagree on the OTP version"

    # A bare major ("27") lets setup-beam float to whatever patch is newest;
    # the image cannot follow a float, so both sides name an exact version.
    assert elixir =~ ~r/^\d+\.\d+\.\d+$/, "CI's Elixir version is not exact: #{elixir}"
    assert otp =~ ~r/^\d+\.\d+(\.\d+)+$/, "CI's OTP version is not an exact patch: #{otp}"

    plt = "${{ runner.os }}-plt-otp#{otp}-elixir#{elixir}-"

    assert ci_workflow =~ "key: #{plt}${{ hashFiles",
           "the PLT cache key would reuse a PLT built on another toolchain"

    assert ci_workflow =~ ~r/restore-keys: \|\s+#{Regex.escape(plt)}$/m,
           "the PLT restore key would fall back to a PLT built on another toolchain"

    # One FROM per stage, so a stale extra stage cannot hide beside a match.
    assert length(Regex.scan(~r/^FROM /m, dev_dockerfile)) == 1
    assert length(Regex.scan(~r/^FROM /m, release_dockerfile)) == 2

    image = ~r/hexpm\/elixir:#{Regex.escape("#{elixir}-erlang-#{otp}")}-debian-([a-z]+-\d{8})/

    assert [_, dev_debian] =
             Regex.run(~r/^FROM #{image.source}@sha256:[0-9a-f]{64}$/m, dev_dockerfile)

    assert [_, build_debian] =
             Regex.run(
               ~r/^FROM #{image.source}-slim@sha256:[0-9a-f]{64} AS build$/m,
               release_dockerfile
             )

    assert dev_debian == build_debian, "the development and release images differ in Debian"

    # The release carries the build stage's ERTS, linked against that Debian
    # release's libraries, so the runtime stage is the same release.
    assert release_dockerfile =~
             ~r/^FROM debian:#{build_debian}-slim@sha256:[0-9a-f]{64}$/m

    assert install_script =~ ~s(ELIXIR_VERSION="${ELIXIR_VERSION:-#{elixir}}")
    assert install_script =~ ~s(OTP_VERSION="${OTP_VERSION:-#{otp}}")
  end

  # User story (#1132):
  # As a stranger building Portfolixir from source,
  # I want mix.exs to refuse an Elixir the code, the test suite and the
  # development tooling cannot run on,
  # so that an older Elixir stops at once with the version named, instead of
  # failing in a compile step, in a dependency, or in a suite whose grouped
  # async modules run unserialised and bring back the lock waits #1047
  # removed.
  #
  # Acceptance criteria:
  # - mix.exs requires Elixir 1.18 or newer: ExUnit's `group:`, which the
  #   suite's async modules use, exists from 1.18 on; `Date.shift/2` in the
  #   code and yaml_elixir under mix_audit need 1.17. 1.17 is refused.
  # - The floor satisfies every dependency's own Elixir requirement, and
  #   CI's Elixir satisfies the floor.
  # - The development guide names the floor.
  test "mix.exs refuses an Elixir older than the code, the suite and the tooling need" do
    requirement = Mix.Project.config()[:elixir]
    floor = "1.18.0"

    grouped =
      for path <- Path.wildcard("test/**/*_test.exs"),
          File.read!(path) =~ ~r/use [\w.]+, async: true, group: :/,
          do: path

    assert grouped != [], "the floor's reason, ExUnit groups, is no longer used"
    assert File.read!("lib/portfolixir/engines/price_metrics.ex") =~ "Date.shift("

    assert Version.match?(floor, requirement), "mix.exs refuses #{floor}: #{requirement}"

    for older <- ["1.16.3", "1.17.3"] do
      refute Version.match?(older, requirement),
             "mix.exs accepts Elixir #{older}, which has no ExUnit groups: #{requirement}"
    end

    # Every dependency's own floor, where its mix.exs states one literally or
    # through a module attribute, admits ours.
    stated =
      for {app, path} <- Mix.Project.deps_paths(),
          source = Path.join(path, "mix.exs"),
          File.exists?(source),
          [_, dep_requirement] <-
            [Regex.run(~r/(?:elixir:|@elixir_requirement) "([^"]+)"/, File.read!(source))],
          do: {app, dep_requirement}

    assert {:yaml_elixir, "~> 1.17"} in stated

    for {app, dep_requirement} <- stated do
      assert Version.match?(floor, dep_requirement),
             "#{app} needs #{dep_requirement}, which Elixir #{floor} does not meet"
    end

    [[ci_elixir] | _] =
      Regex.scan(~r/elixir-version: ['"]?([^'"\s]+)['"]?/, File.read!(".github/workflows/ci.yml"),
        capture: :all_but_first
      )

    assert Version.match?(ci_elixir, requirement)

    assert File.read!("docs/development/guide.md") =~ "Elixir 1.18 or newer"
  end

  # User story (the 2026-09-24 runtime hotfix):
  # As an operator upgrading my instance,
  # I want the documented upgrade to fetch the current base images,
  # so that a runtime fix shipped in a base image actually reaches me -- a
  # plain `docker compose up --build` reuses the base image already cached.
  #
  # Acceptance criteria:
  # - The deployment guide, in English and German, rebuilds with --pull.
  # - The version report prints the OTP inside the release's base image,
  #   because reading the tag is exactly what hid the frozen runtime.
  test "the upgrade pulls the base images and the version report reads the OTP inside them" do
    for guide <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      assert File.read!(guide) =~ "docker compose build --pull",
             "#{guide} does not rebuild with --pull"
    end

    report = File.read!("scripts/version-report.sh")
    assert report =~ ~s(awk '/^FROM .* AS build$/ {print $2; exit}' Dockerfile.release)
    assert report =~ ~s(docker run --rm --entrypoint sh "${build_image}")
    assert report =~ "/releases/*/OTP_VERSION"
  end

  # --- Sprint 28 V1 begin ---
  # User story (FR-55, #1429; Sprint 28 plan D-7):
  # As the operator who builds the release image with Docker Compose,
  # I want the version the image is built from to enter as build arguments
  # the upgrade command sets from my checkout,
  # so that the instance names its release although the image never sees
  # `.git`, and reads "unknown" rather than a guess when I build without them.
  #
  # Acceptance criteria:
  # - Dockerfile.release's build stage declares PORTFOLIXIR_VERSION,
  #   PORTFOLIXIR_COMMIT and PORTFOLIXIR_BUILD_DATE, each empty by default,
  #   sets them as environment for its compile step, after the dependency
  #   steps; the runtime stage names none of them.
  # - docker-compose.yml passes each to the app's build from the environment,
  #   empty when unset (`${NAME:-}`), so a missing one never stops a build.
  # - .dockerignore still leaves `.git` out (D-7: the version does not need it).
  # - The home deployment guide's upgrade command (EN, DE) sets all three
  #   from the checkout on the line that builds.
  test "the release image takes its version as build arguments the upgrade sets (FR-55)" do
    assert [_header, build, runtime] =
             "Dockerfile.release" |> File.read!() |> String.split(~r/^FROM /m)

    names = ~w(PORTFOLIXIR_VERSION PORTFOLIXIR_COMMIT PORTFOLIXIR_BUILD_DATE)
    {deps, compile} = build |> String.split("mix deps.compile", parts: 2) |> List.to_tuple()

    for name <- names do
      assert compile =~ ~s(ARG #{name}=""\n), name
      assert compile =~ ~r/#{name}=\$\{#{name}\}/, name
      refute deps =~ name, "#{name} is declared before the dependency steps"
      refute runtime =~ name, "#{name} reaches the runtime stage"
    end

    [env_step, compile_step] = String.split(compile, "RUN mix compile", parts: 2)
    assert env_step =~ ~r/^ENV PORTFOLIXIR_VERSION=/m
    assert compile_step =~ "mix release"

    compose = YamlElixir.read_from_file!("docker-compose.yml")
    args = get_in(compose, ["services", "app", "build", "args"])
    assert args == Map.new(names, &{&1, "${#{&1}:-}"})

    assert ".git" in String.split(File.read!(".dockerignore"), "\n")

    command = """
    PORTFOLIXIR_VERSION="$(git describe --tags --exact-match --match '[0-9][0-9][0-9][0-9].*' 2>/dev/null || git rev-parse --abbrev-ref HEAD)" \\
    PORTFOLIXIR_COMMIT="$(git rev-parse HEAD)" \\
    PORTFOLIXIR_BUILD_DATE="$(git log -1 --format=%cs)" \\
    docker compose build --pull
    """

    for guide <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      assert File.read!(guide) =~ command, guide
    end
  end

  # --- Sprint 28 V1 end ---

  # User story:
  # As a maintainer whose test suite is the mechanical guard behind money math,
  # I want async LiveView assertions to have a wall-clock budget that survives
  # coverage instrumentation,
  # so that a red CI run means a real defect instead of a timing coincidence,
  # and the next red run is not assumed to be the flake.
  #
  # Context (#682 follow-on): #682 shipped the instrumentation -- the persisted
  # test-output artifact and the recorded seed -- and said explicitly that
  # hunting the cause was only worth doing once a burst could be inspected. The
  # artifact caught one: `render_async/1` defaults its timeout to
  # `:ex_unit, :assert_receive_timeout`, which is 100 ms, and the async work
  # behind a LiveView mount regularly exceeds that under `mix coveralls`
  # instrumentation. 129 call sites relied on that default; 11 had already been
  # hand-patched with explicit timeouts, which is symptom-patching that left the
  # other 118 exposed.
  #
  # Acceptance criteria:
  # - The suite raises `assert_receive_timeout` centrally, so every
  #   `render_async/1` call site inherits the budget rather than 11 of them.
  # - The budget stays a *timeout*, not a delay: a passing assertion returns as
  #   soon as the async work completes, so the suite does not get slower.
  # - `refute_receive_timeout` is NOT raised -- negative assertions must stay
  #   fast, and raising both would trade the flake for a slow suite.
  test "async assertions have a coverage-proof wall-clock budget (#682 follow-on)" do
    assert Application.fetch_env!(:ex_unit, :assert_receive_timeout) >= 1_000,
           "render_async/1 inherits this value; under coverage instrumentation " <>
             "100ms is not enough and the suite goes intermittently red."

    # The negative-assertion budget is deliberately left alone.
    assert Application.fetch_env!(:ex_unit, :refute_receive_timeout) <= 200

    # Set centrally, so a new async test does not have to know about this.
    assert File.read!("test/test_helper.exs") =~ "assert_receive_timeout"
  end

  # User story (ADR-0045 §2, closing-act findings):
  # As an operator starting the documented Compose deployment,
  # I want the companion to reach the app under its Compose name, the socket
  # handshake to accept every allowed Host, the release to find its static
  # manifest, and the throttle's proxy list to be settable,
  # so that the first `docker compose up` works instead of answering 421.
  test "the Compose deployment agrees with the runtime perimeter" do
    compose = File.read!("docker-compose.yml")
    dev_compose = File.read!("docker-compose.dev.yml")
    runtime = File.read!("config/runtime.exs")
    env_example = File.read!(".env.example")

    assert compose =~ ~s(PORTFOLIXIR_ALLOWED_HOSTS: app,)
    assert dev_compose =~ ~s(PORTFOLIXIR_ALLOWED_HOSTS: app)
    assert compose =~ "PORTFOLIXIR_TRUSTED_PROXIES:"
    assert compose =~ "PORTFOLIXIR_MCP_ALLOWED_HOSTS:"
    assert compose =~ "openssl rand -hex 32"

    assert runtime =~ ~s(cache_static_manifest: "priv/static/cache_manifest.json")
    refute runtime =~ "/opt/app/priv"
    assert runtime =~ "check_origin: Enum.map(Portfolixir.RuntimeConfig.allowed_hosts()"
    assert runtime =~ "Portfolixir.RuntimeConfig.trusted_proxies()"

    # E25 S7, F23: with PHX_FORCE_SSL on, the companion's plain-HTTP calls
    # under the Compose name are left unredirected; runtime.exs reads the
    # variable through force_ssl_opts/0, which takes it as its second input.
    assert compose =~ ~s(PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS: app)
    assert compose =~ "PORTFOLIXIR_API_BASE_URL: http://app:4000"
    assert runtime =~ "Portfolixir.RuntimeConfig.force_ssl_opts()"

    assert File.read!("lib/portfolixir/runtime_config.ex") =~
             ~s[System.get_env("PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS")]

    # E25 S7, G26 and its review round (S7E-5): the app takes the
    # companion's token whole through PORTFOLIXIR_API_TOKEN and names it
    # "mcp", so the journal names the companion; the operator's further
    # entries come from PORTFOLIXIR_API_TOKENS.
    [app_service] = Regex.run(~r/^  app:\n(?:    .*\n|\n)*/m, compose)

    assert app_service =~
             "PORTFOLIXIR_API_TOKEN: ${PORTFOLIXIR_API_TOKEN:?set PORTFOLIXIR_API_TOKEN in .env}"

    assert app_service =~ "PORTFOLIXIR_API_PRINCIPAL: mcp"
    assert app_service =~ "PORTFOLIXIR_API_TOKENS: ${PORTFOLIXIR_API_TOKENS:-}"

    for variable <-
          ~w(PORTFOLIXIR_TRUSTED_PROXIES PORTFOLIXIR_MCP_ALLOWED_HOSTS POSTGRES_PASSWORD) do
      assert env_example =~ variable <> "="
    end

    # H18 (security review 2026-10-12): the database password ships empty,
    # so Compose refuses to start until it is set, with how to generate it.
    assert env_example =~ ~r/^POSTGRES_PASSWORD=$/m
    assert env_example =~ "openssl rand -hex 32"
  end

  # User story (E25 S2, F08):
  # As an operator who starts the development stack on a machine in a network,
  # I want both Compose files to publish every port on loopback only,
  # so that the development app and its database, which run on public
  # development secrets, are never reachable from the rest of the network.
  #
  # Acceptance criteria, read from the parsed files:
  # - Every entry of every service's `ports:` names 127.0.0.1, in the short
  #   form or the long one; no service shares the host's network or stands in
  #   one that gives it an address of its own; no part of a service is taken
  #   from another file. The two files are the repository's only ones.
  # - The deployment publishes no database port.
  # - SECURITY.md names the development stack's public secrets.
  # - The deployment guide (EN, DE) moves an instance off the development
  #   stack, the documented deployment before #760, by a backup and a restore.
  test "every published port in both Compose files is on loopback" do
    for path <- ComposeFile.paths() do
      compose = ComposeFile.read!(path)

      assert for({name, %{"ports" => _}} <- compose["services"], do: name) != [],
             "#{path} publishes no port at all"

      assert {path, beyond_loopback(compose)} == {path, []}
    end

    refute Map.has_key?(ComposeFile.read!("docker-compose.yml")["services"]["db"], "ports")

    compose_files =
      Enum.filter(tracked_files(), &(&1 =~ ~r/(^|\/)(docker-)?compose(\.[\w.-]+)?\.ya?ml$/))

    assert Enum.sort(compose_files) == Enum.sort(ComposeFile.paths())

    security = "SECURITY.md" |> File.read!() |> String.replace(~r/\s+/, " ")
    assert security =~ "`docker-compose.dev.yml`"
    assert security =~ "a public database password"

    for {path, heading} <- [
          {"docs/home-deployment.md", "### Moving off the development stack"},
          {"docs/de/home-deployment.md", "### Umzug vom Entwicklungs-Stack"}
        ] do
      guide = File.read!(path)
      assert guide =~ heading, path
      assert guide =~ "pg_dump -U postgres -d portfolixir_dev --format=custom", path
    end
  end

  test "a port published beyond loopback is found in every form Compose reads" do
    for {name, service} <- [
          {"a comment line before the entry",
           """
           ports:
             # the application
             - "4000:4000"
           """},
          {"a second entry",
           """
           ports:
             - "127.0.0.1:4000:4000"
             - "4001:4001"
           """},
          {"the one-line form", ~s(ports: ["5432:5432"])},
          {"every interface by name", ~s(ports: ["0.0.0.0:4000:4000"])},
          {"every IPv6 interface", ~s(ports: ["[::]:4000:4000"])},
          {"a port alone", "ports: [4000]"},
          {"an address the operator's shell names", ~S(ports: ["${BIND:-127.0.0.1}:4000:4000"])},
          {"the long form without an address",
           """
           ports:
             - target: 4000
               published: "4000"
           """},
          {"the long form on every interface",
           """
           ports:
             - {target: 4000, published: "4000", host_ip: 0.0.0.0}
           """},
          {"the host's network", "network_mode: host"},
          {"an address in the local network", "networks: [lan]"},
          {"a part of another file", "extends: {file: other.yml, service: app}"}
        ] do
      compose =
        ComposeFile.parse!("""
        networks:
          lan: {driver: macvlan}
        services:
          app:
        #{indent(service, 4)}
        """)

      problems = beyond_loopback(compose)
      assert Enum.any?(problems, &(&1 =~ "app")), "#{name}: #{inspect(problems)}"
    end

    merged = """
    x-open: &open
      ports: ["4000:4000"]
    services:
      app:
        <<: *open
    """

    assert [_] = merged |> ComposeFile.parse!() |> beyond_loopback()
    assert [_] = beyond_loopback(%{"include" => ["other.yml"], "services" => %{}})

    loopback = """
    services:
      app:
        ports:
          # this machine only
          - "127.0.0.1:4000:4000"
          - "127.0.0.1:4001-4002:4001-4002/tcp"
          - {target: 4003, published: "4003", host_ip: 127.0.0.1}
      db:
        expose: [5432]
    """

    assert loopback |> ComposeFile.parse!() |> beyond_loopback() == []
  end

  # User story (PRD NFR-5):
  # As an operator who runs the documented deployment always on,
  # I want the database, the application and the companion to come back by
  # themselves after a crash or a reboot of the host, with PostgreSQL as the
  # one store among them,
  # so that the instance is there when I or my agent ask for it.
  #
  # Acceptance criteria:
  # - docker-compose.yml has exactly these three services, each restarted
  #   unless it was stopped by hand; the database is PostgreSQL's image.
  test "the deployment's three services restart by themselves" do
    services = ComposeFile.read!("docker-compose.yml")["services"]

    assert Map.new(services, fn {name, service} -> {name, service["restart"]} end) ==
             Map.new(~w(app db mcp), &{&1, "unless-stopped"})

    assert services["db"]["image"] =~ ~r/^postgres:/
  end

  # Where a parsed Compose file makes a service reachable from other machines,
  # or leaves it to another file.
  defp beyond_loopback(compose) do
    own_address =
      for {name, network} <- compose["networks"] || %{},
          (network["driver"] || "bridge") != "bridge" or network["driver_opts"] != nil,
          do: name

    published =
      for {name, service} <- compose["services"],
          problem <- reachable(service, own_address),
          do: "#{name}: #{problem}"

    published ++ for(other <- List.wrap(compose["include"]), do: "includes #{inspect(other)}")
  end

  defp reachable(service, own_address) do
    ports =
      for port <- service["ports"] || [], not loopback?(port), do: "publishes #{inspect(port)}"

    networks = service["networks"] || []
    networks = if is_map(networks), do: Map.keys(networks), else: networks

    ports ++
      for(name <- networks, name in own_address, do: "has its own address in #{name}") ++
      if(service["network_mode"] == "host", do: ["shares the host's network"], else: []) ++
      if(service["extends"], do: ["extends #{inspect(service["extends"])}"], else: [])
  end

  defp loopback?(%{} = port), do: port["host_ip"] == "127.0.0.1"
  defp loopback?(port), do: is_binary(port) and String.starts_with?(port, "127.0.0.1:")

  defp indent(text, columns) do
    text
    |> String.split("\n", trim: true)
    |> Enum.map_join("\n", &(String.duplicate(" ", columns) <> &1))
  end

  # User story (#932):
  # As an operator or contributor who runs the production stack and the
  # development stack from one checkout,
  # I want the development stack to be a Compose project of its own, with a
  # database volume of its own,
  # so that the documented development reset never deletes the production
  # database, and neither stack replaces the other's containers.
  #
  # Acceptance criteria:
  # - docker-compose.dev.yml names its own project, and declares no volume
  #   docker-compose.yml declares, so the data stays apart even when one
  #   project name is forced on both (COMPOSE_PROJECT_NAME, -p).
  # - docker-compose.yml names no project and keeps the database volume
  #   `portfolixir-postgres-data`, the one existing deployments hold: a
  #   renamed one would come up empty on the next upgrade.
  # - The deployment guide (EN, DE) and the development guide name the
  #   development project, and the development reset is the development
  #   file's `down -v`.
  # - The move off the development stack (EN, DE) reaches an instance from
  #   before #760 through the production stack's project, where its database
  #   still lives, and never through the development file, whose project no
  #   longer holds it.
  test "the development stack's project and database volume are its own" do
    compose = File.read!("docker-compose.yml")
    dev_compose = File.read!("docker-compose.dev.yml")

    refute compose =~ ~r/^name:/m, "a project name would rename every deployed volume"
    assert "portfolixir-postgres-data" in top_level_volumes(compose)
    assert compose =~ "- portfolixir-postgres-data:/var/lib/postgresql"

    assert dev_compose =~ ~r/^name: portfolixir-dev$/m

    shared = MapSet.intersection(top_level_volumes(compose), top_level_volumes(dev_compose))
    assert MapSet.size(shared) == 0, "both stacks declare #{inspect(MapSet.to_list(shared))}"

    for path <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      guide = File.read!(path)
      assert guide =~ "`portfolixir-dev`", path
      assert guide =~ "docker compose -f docker-compose.dev.yml down -v", path

      move =
        section(guide, ~r/^### (Moving off the development stack|Umzug vom Entwicklungs-Stack)$/m)

      assert move =~ "docker compose exec -T db \\\n  pg_dump -U postgres -d portfolixir_dev",
             path

      assert move =~ ~r/^docker compose down -v$/m, path
      refute move =~ "docker-compose.dev.yml", path
    end

    dev_guide = File.read!("docs/development/guide.md")
    assert dev_guide =~ "`portfolixir-dev`"
    assert dev_guide =~ "`docker compose -f docker-compose.dev.yml down -v`"
  end

  # User story (#1017):
  # As a stranger following the README or the deployment guide to a reset,
  # I want every command that deletes the production stack's volumes to come
  # after a warning and a backup, and the contributor workflow to run and reset
  # the development stack,
  # so that no documented step deletes an instance's data without a copy.
  #
  # Acceptance criteria:
  # - In every Markdown document at the root and under docs/, and in
  #   llms.txt, each production `docker compose down -v` (the development
  #   reset names its file) comes after a `pg_dump` and a `pg_restore --list`
  #   of the file it wrote, in its own section.
  # - The README's Compose section and the deployment guide's reset (EN, DE)
  #   name the two volumes `down -v` deletes, and back both up with the
  #   documented commands: the `pg_dump` of the production database and the
  #   logos' `tar`.
  # - CONTRIBUTING.md's Docker workflow starts and resets the development
  #   stack, `portfolixir-dev`, and names no production `up` or `down`.
  test "every production reset in the docs comes after a backup; contributors reset the development stack" do
    production_reset = ~r/^docker compose down -v$/m
    documents = Path.wildcard("*.md") ++ Path.wildcard("docs/**/*.md") ++ ["docs/llms.txt"]

    for path <- documents,
        part <- markdown_sections(File.read!(path)),
        part =~ production_reset do
      [before | _] = String.split(part, production_reset, parts: 2)
      assert before =~ "pg_dump -U", "#{path}: a `down -v` with no backup before it"
      assert before =~ "pg_restore --list <", "#{path}: a `down -v` before the backup is read"
    end

    for {path, heading} <- [
          {"README.md", "### Run with Docker Compose"},
          {"docs/home-deployment.md", "## Reset"},
          {"docs/de/home-deployment.md", "## Zurücksetzen"}
        ] do
      [before, _after] =
        path |> File.read!() |> section(heading) |> String.split(production_reset)

      assert before =~ "pg_dump -U portfolixir -d portfolixir_prod --format=custom", path
      assert before =~ "tar -C /var/lib/portfolixir/logos -cf - .", path
      assert before =~ "`portfolixir-postgres-data`", path
      assert before =~ "`portfolixir-logos`", path
    end

    contributing = File.read!("CONTRIBUTING.md")
    assert contributing =~ "docker compose -f docker-compose.dev.yml up --build"
    assert contributing =~ "docker compose -f docker-compose.dev.yml down -v"
    assert contributing =~ "`portfolixir-dev`"
    refute contributing =~ ~r/^docker compose (up|down)\b/m
  end

  # User story (E25 S2, F62):
  # As an operator running the release image beside a database and a
  # companion container,
  # I want the release to start without Erlang distribution,
  # so that no distribution listener is open to the sibling containers.
  #
  # Acceptance criteria:
  # - The runtime stage of Dockerfile.release sets RELEASE_DISTRIBUTION=none.
  test "the release starts without Erlang distribution" do
    # The header comment, the build stage, the runtime stage.
    assert [_header, _build_stage, runtime_stage] =
             "Dockerfile.release" |> File.read!() |> String.split(~r/^FROM /m)

    assert runtime_stage =~ ~r/^(?:ENV)?\s+RELEASE_DISTRIBUTION=none\b/m,
           "the runtime stage does not switch Erlang distribution off"
  end

  # User story (E25 S2, F59):
  # As an operator running the release image,
  # I want the release tree owned by root and not writable by the user it runs
  # as, with the stored logos on a named volume of their own,
  # so that the running application cannot change its own code, and the logos
  # survive a rebuild and are part of the backup.
  #
  # Acceptance criteria:
  # - No COPY in the runtime stage carries --chown.
  # - The runtime stage creates the logo directory for the runtime user, names
  #   it in PORTFOLIXIR_LOGO_DIR, and keeps the release's temporary files
  #   outside the release tree (RELEASE_TMP).
  # - docker-compose.yml mounts a named volume at that directory and declares it.
  # - The deployment guide's backup section (EN, DE) covers the volume.
  test "the release tree is read-only for its user and the logos live on a volume" do
    assert [_header, _build_stage, runtime_stage] =
             "Dockerfile.release" |> File.read!() |> String.split(~r/^FROM /m)

    copies = Regex.scan(~r/^COPY .*$/m, runtime_stage) |> List.flatten()
    assert copies != []

    for copy <- copies do
      refute copy =~ "--chown", "the runtime user would own what this copies: #{copy}"
    end

    logo_dir = "/var/lib/portfolixir/logos"
    assert runtime_stage =~ "install -d -o portfolixir -g portfolixir -m 0750 #{logo_dir}"
    assert runtime_stage =~ ~r/^(?:ENV)?\s+PORTFOLIXIR_LOGO_DIR=#{Regex.escape(logo_dir)}\b/m
    assert [_, release_tmp] = Regex.run(~r/^(?:ENV)?\s+RELEASE_TMP=(\S+)/m, runtime_stage)
    refute String.starts_with?(release_tmp, "/opt/app")

    compose = File.read!("docker-compose.yml")
    assert compose =~ "- portfolixir-logos:#{logo_dir}"
    assert compose =~ ~r/^volumes:\n(?:  .*\n)*  portfolixir-logos:$/m

    for path <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      guide = File.read!(path)
      assert guide =~ "portfolixir-logos", path
      assert guide =~ "tar -C #{logo_dir} -cf -", path
    end
  end

  # User story (E25 S2, F25; ADR-0045 §2 "digest-pinned images"):
  # As an operator building and running the documented images,
  # I want every base image and every Compose image pinned by tag and digest,
  # and each kept current by Dependabot,
  # so that what I run is exactly what the repository names, and an OS or
  # database fix arrives as a reviewed digest move rather than never.
  #
  # Acceptance criteria:
  # - Every FROM line of the three Dockerfiles carries @sha256 and 64 hex digits.
  # - Every image line of both Compose files does too.
  # - Dependabot watches the Compose files (the docker-compose ecosystem) as
  #   well as the Dockerfiles, and never proposes a PostgreSQL major, which
  #   needs a dump and restore rather than a bump.
  test "every base image and Compose image is pinned by digest" do
    digest = ~r/@sha256:[0-9a-f]{64}(\s+AS\s+\w+)?$/

    for path <- ["Dockerfile", "Dockerfile.release", "mcp-server/Dockerfile"],
        line <- Regex.scan(~r/^FROM .*$/m, File.read!(path)) |> List.flatten() do
      assert line =~ digest, "#{path}: not pinned by digest: #{line}"
    end

    for path <- ["docker-compose.yml", "docker-compose.dev.yml"] do
      images = Regex.scan(~r/^\s+image: .*$/m, File.read!(path)) |> List.flatten()
      assert images != [], "#{path} names no image"

      for line <- images do
        assert String.trim(line) =~ ~r/^image: [\w.\/-]+:[\w.-]+@sha256:[0-9a-f]{64}$/,
               "#{path}: not pinned by tag and digest: #{String.trim(line)}"
      end
    end

    dependabot = File.read!(".github/dependabot.yml")
    assert dependabot =~ ~s(package-ecosystem: "docker-compose")

    [_, compose_entry] = String.split(dependabot, ~s(package-ecosystem: "docker-compose"))
    compose_entry = compose_entry |> String.split("- package-ecosystem:") |> hd()
    assert compose_entry =~ ~s(dependency-name: "postgres")
    assert compose_entry =~ ~s(update-types: ["version-update:semver-major"])
  end

  # User story (E25 S2, F65):
  # As an operator building the images from my own checkout,
  # I want the build context to leave out everything git leaves out,
  # so that my agent memory, local settings, secrets, stored logos and
  # generated files never end up inside an image.
  #
  # Acceptance criteria:
  # - Every pattern of every tracked .gitignore appears in .dockerignore, one
  #   in a folder's own .gitignore with that folder before it.
  # - A pattern git matches at any depth (no slash but a trailing one) appears
  #   in its any-depth form, `**/<pattern>`, because .dockerignore anchors
  #   every pattern at the context root; a negation keeps its `!`.
  # - .dockerignore takes nothing back that git leaves out: each `!` line
  #   mirrors one of a .gitignore.
  # - No Dockerfile has an ignore file of its own, which Docker would read
  #   instead.
  test "the build context leaves out everything git leaves out" do
    ignores = for path <- tracked_files(), Path.basename(path) == ".gitignore", do: path
    assert ".gitignore" in ignores and "_bmad/custom/.gitignore" in ignores

    gitignores = Map.new(ignores, &{&1, File.read!(&1)})

    assert build_context_problems(gitignores, File.read!(".dockerignore")) == []

    assert Enum.filter(tracked_files(), &String.ends_with?(&1, ".dockerignore")) ==
             [".dockerignore", "mcp-server/.dockerignore"]
  end

  test "a pattern the build context lacks, or takes back, is found" do
    gitignores = %{
      ".gitignore" => "# local\n/_build/\n.env\n!.env.example\n",
      "tool/own/.gitignore" => "*.user.toml\n/state/\nnested/cache\n"
    }

    complete = [
      "/_build/",
      "**/.env",
      "!**/.env.example",
      "/tool/own/**/*.user.toml",
      "/tool/own/state/",
      "/tool/own/nested/cache",
      "# the build's own",
      "**/*.log"
    ]

    assert build_context_problems(gitignores, Enum.join(complete, "\n")) == []

    for line <- Enum.take(complete, 6) do
      lacking = Enum.join(complete -- [line], "\n")
      assert [problem] = build_context_problems(gitignores, lacking)
      assert problem =~ line
    end

    for back <- ["!tool/own/mine.user.toml", "!.env", "!**/.env"] do
      assert [problem] =
               build_context_problems(gitignores, Enum.join(complete ++ [back], "\n"))

      assert problem =~ back
    end
  end

  # What `dockerignore` lacks of the `.gitignore` files (`path => text`), and
  # what it takes back that none of them does.
  defp build_context_problems(gitignores, dockerignore) do
    docker = patterns(dockerignore)

    expected =
      for {path, text} <- gitignores, pattern <- patterns(text) do
        {path, pattern, dockerignore_form(Path.dirname(path), pattern)}
      end

    lacking =
      for {path, pattern, form} <- expected,
          form not in docker,
          do: "lacks #{pattern} of #{path}, as #{form}"

    mirrored = for {_path, _pattern, form} <- expected, do: form
    taken_back = for "!" <> _ = line <- docker, line not in mirrored, do: "takes back #{line}"

    lacking ++ taken_back
  end

  defp patterns(text) do
    text
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
  end

  defp dockerignore_form(folder, "!" <> pattern), do: "!" <> dockerignore_form(folder, pattern)

  defp dockerignore_form(folder, pattern) do
    anchored? = pattern |> String.trim_trailing("/") |> String.contains?("/")

    case {folder, anchored?} do
      {".", true} -> pattern
      {".", false} -> "**/" <> pattern
      {folder, true} -> "/#{folder}/" <> String.trim_leading(pattern, "/")
      {folder, false} -> "/#{folder}/**/" <> pattern
    end
  end

  # Every path git holds.
  defp tracked_files do
    {tracked, 0} = System.cmd("git", ["ls-files"])
    String.split(tracked, "\n", trim: true)
  end

  # User story (#772 — Sprint 11 Lane D; D-3 of the 2026-09-05 security triage):
  # As a maintainer whose dependency tree carried three cowlib advisories
  # with no fixed release,
  # I want the HTTP server to be Bandit, Phoenix 1.8's default,
  # so that cowlib leaves the tree and the advisory gates run on the current
  # Hex with no pin and no ignore list.
  #
  # Acceptance criteria:
  # - mix.exs declares bandit and no plug_cowboy; the endpoint's adapter is
  #   Bandit.PhoenixAdapter.
  # - mix.lock carries no cowboy, cowlib, plug_cowboy, cowboy_telemetry or
  #   ranch entry.
  # - ci.yml no longer pins Hex ahead of `mix hex.audit`, and `mix deps.audit`
  #   runs with no --ignore-advisory-ids.
  test "the HTTP server is Bandit and the advisory gates run unpinned" do
    mix_file = File.read!("mix.exs")
    lock = File.read!("mix.lock")
    ci_workflow = File.read!(".github/workflows/ci.yml")

    assert mix_file =~ "{:bandit,"
    refute mix_file =~ ":plug_cowboy"

    assert Application.get_env(:portfolixir, PortfolixirWeb.Endpoint)[:adapter] ==
             Bandit.PhoenixAdapter

    for package <- ~w(cowboy cowlib plug_cowboy cowboy_telemetry ranch) do
      refute lock =~ ~s("#{package}":), "#{package} is still in mix.lock"
    end

    refute ci_workflow =~ "mix local.hex"
    assert gate_step!("advisories", "mix hex.audit")
    assert gate_step!("advisories", "mix deps.audit")
    refute ci_workflow =~ "--ignore-advisory-ids"
  end

  # User story (#772 — the triage's L11, same lane):
  # As a maintainer whose CI runs third-party actions,
  # I want every action pinned to a commit SHA with its version tag in a
  # comment,
  # so that a moved or compromised tag cannot change what runs on the runner,
  # and Dependabot's github-actions ecosystem still sees the version to bump.
  #
  # Acceptance criteria:
  # - Every `uses` of every workflow, read as a YAML parser reads the file
  #   (N-81), names an action by a 40-hex-digit commit. That holds for a
  #   step's `uses` and for a job's, which would call a reusable workflow.
  # - Each stands on a line of its own that reads `uses: <action>@<commit>
  #   # vX.Y.Z`, once for every time the workflow uses the action: the
  #   comment is the one thing a parser drops, so the lines are read as text.
  test "every GitHub Actions step is pinned to a commit SHA" do
    used =
      for {path, workflow} <- parsed_workflows(),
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

  # User story (#382 — Sprint 11 Lane C; D-2 of the Sprint 11 plan):
  # As a maintainer whose security gate used to ignore two of its own findings,
  # I want Sobelow to run with no --ignore,
  # so that the CSP and the HTTPS posture are checked rather than waived.
  #
  # Acceptance criteria:
  # - The Sobelow step is `mix sobelow --skip --exit --no-config`, in full:
  #   no --ignore, and no configuration file read (N-80, the test below).
  # - config/prod.exs states the HTTPS posture: the force_ssl key is present
  #   and off by default, the runtime opt-in PHX_FORCE_SSL switching it on.
  # - The agents' project context says the same (the Sprint 20 γ closing
  #   act): Sobelow runs as `mix sobelow --skip --exit --no-config` with no
  #   --ignore, and the two findings no annotation can carry are skipped in
  #   .sobelow-skips.
  test "sobelow runs with no ignore and prod.exs states the HTTPS posture" do
    prod_config = File.read!("config/prod.exs")

    project_context =
      "_bmad-output/project-context.md" |> File.read!() |> String.replace(~r/\s+/, " ")

    assert gate_step!("quality", "mix sobelow --skip --exit --no-config")
    refute ci_workflow() =~ ~r/sobelow.*--ignore/
    assert prod_config =~ "force_ssl: false"
    assert prod_config =~ "PHX_FORCE_SSL"

    assert project_context =~
             "Sobelow runs as `mix sobelow --skip --exit --no-config`, with no `--ignore`"

    assert project_context =~ "`.sobelow-skips`"
    refute project_context =~ "--ignore Config.CSP,Config.HTTPS"
  end

  # User story (#1006, Sprint 18 Lane M):
  # As a maintainer taking sobelow 0.16,
  # I want its two findings that no annotation can carry recorded by
  # fingerprint with their reasons, and nothing else,
  # so that the skip file never turns into a list of waived findings.
  #
  # Acceptance criteria:
  # - .sobelow-skips holds exactly two entries: the Config.HTTPS finding on
  #   config/prod.exs and the Config.CSWH finding on the endpoint's socket,
  #   which have no function or pipeline to annotate. A fingerprint names the
  #   finding's type, file and line only, so an entry added, moved or
  #   replaced is a change to this test, not a quiet line in the skip file.
  # - Each skipped finding's type heads a comment in the file giving its
  #   reason and the test that pins what the waiver relies on.
  test "the sobelow skip file holds only findings no annotation can carry, with reasons" do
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
    end
  end

  # User story (security review 2026-11, N-80):
  # As the owner whose merge rests on green gates instead of a read of the
  # code,
  # I want Sobelow and Dialyzer to waive a finding only where a reviewed line
  # says so -- an annotation with its reason, or an entry of the skip file
  # the test above pins,
  # so that no file either tool reads without being told to can switch a
  # finding off while the workflow and the skip file stay as they are.
  #
  # Acceptance criteria:
  # - CI runs Sobelow with `--no-config`: its configuration file is not
  #   read, and none exists at the root.
  # - Dialyzer has no ignore list: no `.dialyzer_ignore.exs` exists, which
  #   dialyxir reads when it is there, and mix.exs configures the PLT and
  #   nothing else, so no key names an ignore file or drops a warning class.
  # - Every copy of the local gate list (AGENTS.md, CONTRIBUTING.md and the
  #   pull request template's two) carries the two commands as CI runs them.
  test "Sobelow and Dialyzer read no configuration or ignore file" do
    sobelow = "mix sobelow --skip --exit --no-config"
    dialyzer = "mix dialyzer --format short"

    assert gate_step!("quality", sobelow)
    assert gate_step!("quality", dialyzer)

    refute File.exists?(".sobelow-conf"),
           ".sobelow-conf can ignore findings, files and confidence levels for a local run"

    refute File.exists?(".dialyzer_ignore.exs"),
           "dialyxir reads .dialyzer_ignore.exs when it exists, and drops the warnings it lists"

    assert Mix.Project.config()[:dialyzer] |> Keyword.keys() |> Enum.sort() ==
             [:plt_add_apps, :plt_core_path, :plt_local_path],
           "mix.exs configures more of Dialyzer than its PLT"

    for file <- ["AGENTS.md", "CONTRIBUTING.md", ".github/pull_request_template.md"] do
      assert File.read!(file) =~ "mix credo --strict\n#{sobelow}\n#{dialyzer}\n",
             "#{file}'s gate list must run Sobelow and Dialyzer as CI does"
    end

    assert File.read!(".github/pull_request_template.md") =~ "- `#{sobelow}`:"
  end

  # User story (#924, Sprint 17 Lane D):
  # As a German-speaking operator,
  # I want the translation catalogs to be exactly what the source extracts,
  # so that a label added without its catalog entry fails the build instead
  # of reaching my screen in English, and a hand-edited catalog cannot drift
  # from the code again.
  #
  # Acceptance criteria:
  # - CI's quality job runs `mix gettext.extract --check-up-to-date` after
  #   the compile.
  # - Every copy of the local gate list (AGENTS.md, CONTRIBUTING.md and the
  #   pull request template's two) carries the same command, so a branch that
  #   passes locally passes CI.
  test "the gettext catalogs are checked against the source in CI and locally" do
    ci_workflow = File.read!(".github/workflows/ci.yml")
    command = "mix gettext.extract --check-up-to-date"

    assert ci_workflow =~ "run: #{command}\n"

    [quality_job] =
      Regex.run(~r/^  quality:\n(.*?)(?=^  [a-z-]+:\n)/ms, ci_workflow, capture: :all_but_first)

    assert quality_job =~ command

    [before_check, _] = String.split(quality_job, command, parts: 2)
    assert before_check =~ "mix compile --force --warnings-as-errors"

    for file <- ["AGENTS.md", "CONTRIBUTING.md", ".github/pull_request_template.md"] do
      text = File.read!(file)

      assert text =~ "mix compile --force --warnings-as-errors\n#{command}\n",
             "#{file}'s gate list must run the extraction check right after the compile"
    end

    assert File.read!(".github/pull_request_template.md") =~ "- `#{command}`:"
  end

  # User story (E25 S2, F66):
  # As an operator reading my container's log,
  # I want the production release to log at info,
  # so that database query parameters, request and page-event parameters and
  # session contents -- my financial figures among them -- never reach the log.
  #
  # Acceptance criteria:
  # - Reading config/prod.exs yields the logger level :info.
  test "the production release logs at info, not debug" do
    prod = Config.Reader.read!("config/prod.exs", env: :prod)

    assert get_in(prod, [:logger, :level]) == :info
  end

  # User story (Sprint 15 plan D-7):
  # As the maintainer relying on the npm audit gate,
  # I want it to run on the pinned Node toolchain,
  # so that it goes red for an advisory, not because the runner image's npm
  # called an audit endpoint the registry is retiring.
  #
  # Acceptance criteria:
  # - In the advisories job (H63 moved it there from the quality job) the
  #   npm audit step runs after the Setup Node step
  #   (Node 26, the pinned line) — CI 1558 ran it before, on the image's npm,
  #   and failed on the retiring quick-audit endpoint's 400.
  # - The gate is unchanged: `--audit-level=high`, no `|| true`, no
  #   `continue-on-error`. The step is its command, its name and
  #   `if: ${{ !cancelled() }}`, and nothing else.
  test "the npm audit runs on the pinned Node and keeps its level" do
    steps = ci_jobs()["advisories"]["steps"]
    audit_step = gate_step!("advisories", "npm audit --audit-level=high --prefix mcp-server")

    setup_node =
      Enum.find_index(steps, &String.starts_with?(&1["uses"] || "", "actions/setup-node@"))

    audit = Enum.find_index(steps, &(&1 == audit_step))

    assert setup_node < audit, "the npm audit runs before the pinned Node is set up"
    assert get_in(Enum.at(steps, setup_node), ["with", "node-version"]) == "26"

    assert Enum.sort(Map.keys(audit_step)) == ["if", "name", "run"]
    assert audit_step["if"] == @runs_after_a_red_step
  end

  # User story (security review 2026-11, N-79):
  # As the owner whose merge rests on green gates instead of a read of the
  # workflows,
  # I want every gate pinned as the whole of a step that fails its job, and
  # no job or step allowed to fail without failing the run,
  # so that a workflow change that makes a gate optional fails a test instead
  # of passing every one.
  #
  # Acceptance criteria, read from the workflows as a YAML parser reads them:
  # - Each gate of the list above is a step of its job whose `run` is the
  #   gate's text and nothing else, with no key beside its name and, where
  #   the list says so, `if: ${{ !cancelled() }}`. The job that holds it has
  #   no `if:` of its own.
  # - No job and no step of any workflow carries `continue-on-error`.
  # - No run script of any workflow discards a command's exit status
  #   (`|| true`, `|| :`, `set +e`), and no workflow or job replaces the
  #   shell: the runner's default for a `run:` script is `bash -e`.
  test "every gate is the whole of a step that can fail the run" do
    jobs = ci_jobs()

    for {job, command, condition} <- @gates do
      step = gate_step!(job, command)

      assert Enum.sort(Map.keys(step)) == if(condition, do: ~w(if name run), else: ~w(name run)),
             "job #{job}: the step `#{step["name"]}` carries more than its gate: " <>
               inspect(Map.drop(step, ["name", "run"]))

      assert step["if"] == condition, "job #{job}: `#{step["name"]}` runs on `#{step["if"]}`"

      refute Map.has_key?(jobs[job], "if"),
             "job #{job} holds a gate and runs on a condition: #{inspect(jobs[job]["if"])}"
    end

    for {path, workflow} <- parsed_workflows() do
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
  test "every pull request runs every gate, in the environment the workflow states" do
    for {path, jobs} <- @jobs do
      assert {path, terms_problems(YamlElixir.read_from_file!(path), jobs)} == {path, []}
    end

    for {path, job, name, env} <- [
          {".github/workflows/ci.yml", "migration-immutability", @migration_gate,
           %{"BASE_SHA" => "${{ github.event.pull_request.base.sha }}"}},
          {".github/workflows/commit-authorship.yml", "human-accountability",
           "Verify every commit is authored by an accountable human",
           %{
             "PR_BASE_SHA" => "${{ github.event.pull_request.base.sha }}",
             "PR_HEAD_SHA" => "${{ github.event.pull_request.head.sha }}",
             "PUSH_BEFORE_SHA" => "${{ github.event.before }}"
           }}
        ] do
      steps = YamlElixir.read_from_file!(path)["jobs"][job]["steps"]
      assert [step] = Enum.filter(steps, &(&1["name"] == name))
      assert Map.delete(step, "run") == %{"name" => name, "env" => env}
    end
  end

  test "a filter, a condition or an environment around the gates is found" do
    path = ".github/workflows/ci.yml"
    ci = YamlElixir.read_from_file!(path)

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

  # User story (E25 S8, F61 -- #893):
  # As a maintainer whose workflows run on pull requests from anyone,
  # I want every run script to read refs and SHAs from its environment, and
  # every checkout that never pushes to drop the job token once it is done,
  # so that a crafted ref name reaches a script as data rather than as shell
  # text, and no later step -- a dependency's install script, a hook -- finds
  # the token in .git/config.
  #
  # Acceptance criteria, read from the workflows as a YAML parser reads them
  # (N-81):
  # - No step's `run` script in any workflow contains a `${{ }}` context
  #   expression; the values reach the script through the step's `env:`.
  # - Every actions/checkout step sets `with.persist-credentials` to `false`:
  #   no workflow here pushes.
  # - The migration gate diffs against the pull request's immutable base SHA,
  #   passed through env, instead of a branch name fetched at run time.
  test "run scripts read no context expressions and checkouts keep no token" do
    checked =
      for {path, workflow} <- parsed_workflows() do
        steps = for {_job, spec} <- workflow["jobs"], step <- spec["steps"] || [], do: step
        scripts = for step <- steps, Map.has_key?(step, "run"), do: step["run"]

        for script <- scripts do
          assert is_binary(script), "#{path}: a `run` that is no script: #{inspect(script)}"

          refute script =~ "${{",
                 "#{path}: a run script interpolates a context expression:\n#{script}"
        end

        checkouts =
          for step <- steps, to_string(step["uses"]) =~ ~r/^actions\/checkout(@|$)/, do: step

        for checkout <- checkouts do
          assert get_in(checkout, ["with", "persist-credentials"]) == false,
                 "#{path}: a checkout leaves the job token in .git/config: #{inspect(checkout)}"
        end

        {length(scripts), length(checkouts)}
      end

    # The walk found what it polices, so a passing run is not a vacuous one.
    assert Enum.sum(for {scripts, _} <- checked, do: scripts) > 0
    assert Enum.sum(for {_, checkouts} <- checked, do: checkouts) > 0

    gate = step!(ci_workflow(), @migration_gate)
    assert gate =~ ~r/^\s+BASE_SHA: \$\{\{ github\.event\.pull_request\.base\.sha \}\}$/m
    assert gate =~ ~s("$BASE_SHA"...HEAD)
  end

  # User story (E25 S8, F55 -- #893):
  # As a maintainer relying on applied migrations being immutable,
  # I want the migration gate to see every way an existing migration file can
  # change, not only the two statuses it used to list,
  # so that renaming a migration while editing it -- which git reports as a
  # rename, neither a modification nor a deletion -- cannot carry an edited
  # migration past the gate.
  #
  # Acceptance criteria:
  # - The gate diffs with rename detection off (`--no-renames`), so a moved
  #   file is a deletion plus an addition.
  # - It lists every status except an addition (`--diff-filter=a`): the only
  #   change it lets through under priv/repo/migrations/ is a new file.
  # - Run against a scratch repository, the gate's own script passes a new
  #   migration and fails an edit, a deletion, a rename, a rename with an
  #   edit, a mode change and a type change.
  test "the migration gate turns rename detection off and permits only additions" do
    [script] = ci_workflow() |> step!(@migration_gate) |> run_scripts()

    assert {"No existing migration was changed.\n", 0} = run_migration_gate(script, :add)

    for change <- [:edit, :delete, :rename, :rename_and_edit, :mode, :type] do
      {output, status} = run_migration_gate(script, change)
      assert status != 0, "the gate let an existing migration's #{change} through:\n#{output}"
      # Refused by the gate itself, naming the file, not by a script error.
      assert output =~ "Applied migrations are immutable"
      assert output =~ "20260101000000_create_widgets.exs"
    end

    # The flags that make it so, pinned where the behaviour above would only
    # show a symptom.
    assert [diff] = Regex.run(~r/git diff [^\n]* -- priv\/repo\/migrations\//, script)
    assert diff =~ " --no-renames "
    assert diff =~ " --diff-filter=a "
    refute script =~ "--diff-filter=MD"
  end

  # User story (Sprint 17, Lane G-1 -- #995):
  # As the operator upgrading a self-hosted instance,
  # I want CI to replay the upgrade over seeded legacy rows on every change,
  # so that a migration that would stop my instance at boot is red before it
  # merges, not found by a reviewer or by my instance.
  #
  # Acceptance criteria:
  # - The migration-roundtrip job keeps its round trip and, after it, runs
  #   the seeded-upgrade cases on their own (`mix test --only
  #   seeded_upgrade`), which include the rule requiring a case for every
  #   new risky migration.
  # - The cases exist under that tag, so the step cannot pass by running
  #   nothing.
  test "the migration-roundtrip job replays the seeded upgrades after its round trip" do
    job = job!(ci_workflow(), "migration-roundtrip")

    [roundtrip] = job |> step!("Migrate, roll back latest, migrate again") |> run_scripts()
    assert roundtrip =~ "MIX_ENV=test mix ecto.rollback"

    assert [seeded] = job |> step!("Seeded upgrades over legacy rows") |> run_scripts()
    assert String.trim(seeded) == "MIX_ENV=test mix test --only seeded_upgrade"

    {roundtrip_at, _} = :binary.match(job, "- name: Migrate, roll back latest, migrate again")
    {seeded_at, _} = :binary.match(job, "- name: Seeded upgrades over legacy rows")
    assert roundtrip_at < seeded_at

    for file <- [
          "test/portfolixir/seeded_upgrade/sprint16_test.exs",
          "test/portfolixir/seeded_upgrade/rule_test.exs"
        ] do
      assert File.read!(file) =~ "@moduletag :seeded_upgrade"
    end
  end

  # User story (Sprint 20, D-3 as noted on 2026-10-08):
  # As the owner who signs off the build route,
  # I want CI to build the Compose deployment from the checkout, start it on
  # secrets it generates and read the page, the API and the companion,
  # on every change to what the images ship,
  # so that the build half of the launch test is proven where a build can
  # run, and my own run is only my instance's upgrade.
  #
  # Acceptance criteria:
  # - A `compose-smoke` job on ubuntu-latest, with a timeout, its own
  #   concurrency group and a token that reads the repository only, builds
  #   and starts the stack with `docker compose up --build -d`.
  # - Its .env holds a secret from `openssl rand` for every variable
  #   docker-compose.yml requires (`${VAR:?…}`), and nothing else secret.
  # - It waits, bounded, for the app's health check and the companion's
  #   listener, then reads the page, an API read with the generated token and
  #   a companion tool call with the companion's token. A token reaches curl
  #   on its standard input, never on its command line.
  # - Before the build, the runner's Docker daemon pulls Docker Hub images
  #   through Google's mirror (#1218): the base images are named by digest,
  #   so the mirror serves the same bytes, and Docker Hub's unauthenticated
  #   quota, which a shared runner's neighbours can spend, is not involved.
  # - On a failure it prints `docker compose ps` and `docker compose logs`;
  #   it always ends with `docker compose down -v`. It pushes and publishes
  #   nothing.
  # - It builds when the change touches a path release.yml cuts a release
  #   for (a .dockerignore file among them) or ci.yml, and skips the build
  #   otherwise: its own filter, run against a scratch repository, says so.
  test "the compose-smoke job builds, starts and reads the Compose deployment" do
    job = job!(ci_workflow(), "compose-smoke")

    assert job =~ ~r/^    runs-on: ubuntu-latest$/m
    assert job =~ ~r/^    timeout-minutes: \d+$/m
    assert job =~ ~r/^    permissions:\n      contents: read$/m
    assert job =~ ~r/^    concurrency:\n      group: compose-smoke-/m
    assert job =~ "uses: actions/checkout@"
    refute job =~ ~r/docker (?:compose )?(?:push|login|tag)\b/

    up = job |> step!("Build and start the Compose stack") |> run_scripts() |> Enum.join("\n")
    assert String.trim(up) == "docker compose up --build -d"

    [mirror] =
      job |> step!("Pull Docker Hub images through Google's mirror") |> run_scripts()

    assert mirror =~ ~s("registry-mirrors": ["https://mirror.gcr.io"])
    assert mirror =~ "/etc/docker/daemon.json"
    assert mirror =~ "systemctl restart docker"

    {mirrored, _} = :binary.match(job, "- name: Pull Docker Hub images through Google's mirror")
    {built, _} = :binary.match(job, "- name: Build and start the Compose stack")
    assert mirrored < built, "the daemon is pointed at the mirror after the build pulled"

    # Every secret docker-compose.yml requires, and only those, generated here.
    required =
      ~r/\$\{([A-Z0-9_]+):\?/
      |> Regex.scan(File.read!("docker-compose.yml"), capture: :all_but_first)
      |> List.flatten()
      |> MapSet.new()

    [env] = job |> step!("Write a .env of generated secrets") |> run_scripts()
    [_, names] = Regex.run(~r/^for name in ([A-Z0-9_ ]+); do$/m, env)
    assert MapSet.new(String.split(names)) == required
    assert env =~ "openssl rand -hex 32"
    assert env =~ "openssl rand -base64 48"
    assert env =~ "umask 077"

    [wait] =
      job |> step!("Wait for the app's health and the companion's listener") |> run_scripts()

    assert wait =~ ~r/deadline=\$\(\(SECONDS \+ \d+\)\)/
    assert wait =~ "{{.State.Health.Status}}"
    assert wait =~ "healthy"

    [page] = job |> step!("The page answers") |> run_scripts()
    assert page =~ "http://127.0.0.1:4000/"
    assert page =~ "<title>Portfolixir</title>"

    [api] = job |> step!("An API read answers with the generated token") |> run_scripts()
    assert api =~ "http://127.0.0.1:4000/api/v1/contract"

    [companion] =
      job |> step!("The companion answers a tool call through the app") |> run_scripts()

    assert companion =~ "http://127.0.0.1:4001/mcp"
    assert companion =~ "portfolixir.contract.get"

    for line <- String.split(api <> "\n" <> companion, "\n"), line =~ "Bearer" do
      assert line =~ ~r/printf 'Authorization: Bearer %s\\n' "\$\w+" \| curl .*-H @-/,
             "a token reaches curl other than on its standard input: #{line}"
    end

    diagnostics = step!(job, "Print the stack's state and logs")
    assert diagnostics =~ ~r/^\s+if: failure\(\)/m
    assert diagnostics =~ "docker compose ps"
    assert diagnostics =~ "docker compose logs"

    teardown = step!(job, "Tear the stack down")
    assert teardown =~ ~r/^\s+if: always\(\)/m
    assert teardown =~ "docker compose down -v"

    # The filter builds on the paths release.yml ships (the build contexts'
    # .dockerignore files among them since #1189) and this workflow, and on
    # nothing else.
    [filter] = job |> step!("Decide whether the change touches the build") |> run_scripts()

    [release_paths] =
      Regex.run(
        ~r/^    paths:\n((?:      - ".*"\n)+)/m,
        File.read!(".github/workflows/release.yml"),
        capture: :all_but_first
      )

    shipped = ~r/- "(.*)"/ |> Regex.scan(release_paths, capture: :all_but_first) |> List.flatten()

    pathspecs =
      ~r/':\(glob\)([^']+)'/ |> Regex.scan(filter, capture: :all_but_first) |> List.flatten()

    assert ".dockerignore" in shipped and "mcp-server/.dockerignore" in shipped
    assert pathspecs == shipped ++ [".github/workflows/ci.yml"]

    for step <- steps(job),
        not (step =~ ~r/^\s+- name: (Checkout|Decide whether the change touches the build)$/m) do
      assert step =~ ~r/^\s+if: (?:\w+\(\) && )?steps\.changes\.outputs\.build == 'true'$/m,
             "a step runs without the filter's answer:\n#{step}"
    end

    for {path, build} <- [
          {"lib/portfolixir/widget.ex", "true"},
          {"mcp-server/src/widget.ts", "true"},
          {"docker-compose.yml", "true"},
          {".dockerignore", "true"},
          {".github/workflows/ci.yml", "true"},
          {"docs/widget.md", "false"},
          {"test/portfolixir/widget_test.exs", "false"},
          {"mcp-server/test/widget.test.ts", "false"},
          {"docker-compose.dev.yml", "false"}
        ] do
      assert {output, 0} = run_compose_filter(filter, path, :pull_request)
      assert output == "build=#{build}\n", "#{path}: #{output}"
    end

    assert {"build=false\n", 0} = run_compose_filter(filter, "docs/widget.md", :push)
    assert {"build=true\n", 0} = run_compose_filter(filter, "lib/widget.ex", :push)
    assert {"build=true\n", 0} = run_compose_filter(filter, "docs/widget.md", :new_branch)
  end

  # User story (E25 S8, F58 -- #893):
  # As an operator building the MCP companion's image, or installing the
  # companion on its own,
  # I want the dependency install to run no dependency lifecycle script, as
  # CI's install already runs none,
  # so that a compromised package in the tree cannot execute code in the image
  # build or on my machine merely by being installed.
  #
  # Acceptance criteria:
  # - Every npm install in mcp-server/Dockerfile is `npm ci --ignore-scripts`.
  # - The image is built in two stages, and the runtime stage copies only the
  #   package manifest, the production modules and dist/ from the build: no
  #   source, no compiler, no dev dependency, no install of its own.
  # - mcp-server/.npmrc sets ignore-scripts=true, so an ad-hoc `npm install`
  #   in the companion's folder runs none either.
  # - The documented standalone install (README, CONTRIBUTING, the home
  #   deployment guide in English and German) is
  #   `npm ci --ignore-scripts --prefix mcp-server`.
  test "the MCP image and the documented install run no dependency lifecycle scripts" do
    dockerfile = File.read!("mcp-server/Dockerfile")

    installs = Regex.scan(~r/\bnpm (?:ci|install|i|add)\b[^\n]*/, dockerfile)
    assert installs != []

    for [install] <- installs do
      assert install =~ ~r/^npm ci --ignore-scripts\b/, "mcp-server/Dockerfile: #{install}"
    end

    assert [build, runtime] = String.split(dockerfile, ~r/^FROM /m) |> tl()
    assert build =~ ~r/ AS build\n/
    assert build =~ "npm run build"

    copied = Regex.scan(~r/^COPY (.*)$/m, runtime, capture: :all_but_first)

    assert copied == [
             ["--from=build /app/package.json ./"],
             ["--from=build /app/node_modules ./node_modules"],
             ["--from=build /app/dist ./dist"]
           ]

    refute runtime =~ ~r/^RUN /m, "the runtime stage installs or builds on its own"

    assert File.read!("mcp-server/.npmrc") =~ ~r/^ignore-scripts=true$/m

    for doc <- ~w(README.md CONTRIBUTING.md docs/home-deployment.md docs/de/home-deployment.md) do
      text = File.read!(doc)

      assert text =~ "npm ci --ignore-scripts --prefix mcp-server",
             "#{doc}: no script-free install"

      refute text =~ "npm install --prefix mcp-server", "#{doc}: still runs install scripts"
    end
  end

  # User story (E25 S8, F60 -- #893):
  # As a maintainer whose pre-commit gate runs third-party code on every CI run,
  # I want pre-commit installed from a hash-pinned requirements file and every
  # hook repository frozen to a commit,
  # so that neither a new upload to the package index nor a moved tag in a
  # hook repository changes what the gate runs without a commit here.
  #
  # Acceptance criteria:
  # - Every remote hook repository's `rev:` is a 40-hex commit SHA, with the
  #   tag it was resolved from in a `# frozen: vX.Y.Z` comment. (Since H65
  #   no remote hook repository remains: the hygiene hooks are local and run
  #   on the hash-pinned pre-commit-hooks, pre_commit_hooks_test.exs.)
  # - CI installs pre-commit with `--require-hashes`, wheels only, from
  #   .github/pre-commit/requirements.txt; `pip install --upgrade
  #   pre-commit` is gone.
  # - Every requirement in that file, pre-commit's own dependencies included,
  #   is pinned with `==` and carries at least one sha256 hash.
  test "pre-commit is hash-pinned and its hook repositories are frozen to commits" do
    config = File.read!(".pre-commit-config.yaml")
    remote_repos = Regex.scan(~r/^\s*- repo: https:\/\//m, config)
    revs = Regex.scan(~r/^\s+rev: (.*)$/m, config, capture: :all_but_first)

    assert length(revs) == length(remote_repos), "a remote hook repository has no rev"

    for [rev] <- revs do
      assert rev =~ ~r/^[0-9a-f]{40}\s+# frozen: v\d+(\.\d+)*$/,
             ".pre-commit-config.yaml: rev is not frozen to a commit: #{rev}"
    end

    [install] = ci_workflow() |> step!("Install pre-commit") |> run_scripts()
    assert install =~ "python3 -m pip install --require-hashes --only-binary :all:"
    assert install =~ "-r .github/pre-commit/requirements.txt"
    refute install =~ "--upgrade"

    requirements =
      ".github/pre-commit/requirements.txt"
      |> File.read!()
      |> String.replace("\\\n", " ")
      |> String.split("\n")
      |> Enum.map(&(&1 |> String.split() |> Enum.join(" ")))
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))

    assert Enum.any?(requirements, &String.starts_with?(&1, "pre-commit=="))

    for requirement <- requirements do
      assert requirement =~ ~r/^[A-Za-z0-9._-]+==\S+( --hash=sha256:[0-9a-f]{64})+$/,
             "not pinned by version and hash: #{requirement}"
    end
  end

  # User story (E25 S8 review round, F60 -- #893):
  # As a contributor whose system Python is externally managed (PEP 668, as
  # on current Debian, Ubuntu and Homebrew),
  # I want the documented local pre-commit install to go into a virtual
  # environment,
  # so that the hash-pinned install CI runs works on my machine as well
  # instead of being refused.
  #
  # Acceptance criteria:
  # - CONTRIBUTING creates a virtual environment outside the checkout, so
  #   neither git nor the image build context ever sees it.
  # - The hash-pinned requirements file is installed with that environment's
  #   pip, and no documented command installs into the global interpreter
  #   with `python3 -m pip install`.
  test "the documented local pre-commit install goes into a virtual environment" do
    contributing = File.read!("CONTRIBUTING.md")

    assert [[venv]] =
             Regex.scan(~r/^python3 -m venv (\S+)$/m, contributing, capture: :all_but_first)

    assert venv =~ ~r/^(~|\$HOME)\//, "the virtual environment lies in the checkout: #{venv}"

    assert contributing =~
             """
             python3 -m venv #{venv}
             . #{venv}/bin/activate
             python -m pip install --require-hashes --only-binary :all: -r .github/pre-commit/requirements.txt
             pre-commit install --install-hooks
             """

    refute contributing =~ "python3 -m pip install", "installs into the global interpreter"
  end

  # User story (E25 S8, F60 -- #893):
  # As a maintainer, and an agent whose toolchain the install script fetches,
  # I want CI's database service and the companion's base image pinned by
  # digest, and every toolchain archive the install script downloads checked
  # against a SHA-256 written in this repository,
  # so that a re-pushed tag or a tampered download cannot change what the
  # gates and the agent run on without a commit here.
  #
  # Acceptance criteria:
  # - Every CI service container names an exact PostgreSQL tag and a sha256
  #   digest, the same in every job, and pulls it through Google's Docker Hub
  #   mirror, so no unauthenticated Docker Hub quota a shared runner can spend
  #   turns a job red (#1218); the digest keeps the image byte-identical.
  # - Both stages of the MCP image name one Node tag with a sha256 digest.
  # - The agent install script hard-codes a SHA-256 for the OTP and the
  #   Elixir archive; a version override without its own checksum is refused.
  # - Its one download helper removes and refuses an archive whose SHA-256
  #   differs, and every download goes through it, before the installed
  #   toolchain is removed.
  test "service and base images are pinned by digest and toolchain downloads by SHA-256" do
    images = Regex.scan(~r/^\s+image: (.*)$/m, ci_workflow(), capture: :all_but_first)
    assert images != []
    assert [[image]] = Enum.uniq(images), "CI jobs disagree on the database image"
    assert image =~ ~r/^mirror\.gcr\.io\/library\/postgres:\d+\.\d+@sha256:[0-9a-f]{64}$/

    froms = Regex.scan(~r/^FROM (\S+)/m, File.read!("mcp-server/Dockerfile"))
    assert [[_, build], [_, runtime]] = froms
    assert build == runtime, "the MCP image's two stages differ in base"
    assert build =~ ~r/^node:[\w.-]+@sha256:[0-9a-f]{64}$/

    script = File.read!(".claude/scripts/install-elixir-toolchain.sh")
    assert script =~ ~r/^OTP_SHA256="\$\{OTP_SHA256:-[0-9a-f]{64}\}"$/m
    assert script =~ ~r/^ELIXIR_SHA256="\$\{ELIXIR_SHA256:-[0-9a-f]{64}\}"$/m

    # Every download goes through the helper, and each archive is fetched and
    # verified before the toolchain it replaces is removed.
    assert [_] = Regex.scan(~r/^\s*curl /m, script)

    for {download, dir} <- [
          {~s(fetch_verified "https://builds.hex.pm/builds/otp/), ~s(rm -rf "${OTP_DIR}")},
          {~s(fetch_verified "https://github.com/elixir-lang/elixir/), ~s(rm -rf "${ELIXIR_DIR}")}
        ] do
      assert {fetched, _} = :binary.match(script, download)
      assert {removed, _} = :binary.match(script, dir)
      assert fetched < removed, "#{dir} runs before its archive is verified"
    end

    assert [helper] = Regex.run(~r/^fetch_verified\(\) \{\n.*?^\}$/ms, script)
    assert {"", 0} = run_fetch_verified(helper, :match)
    assert {output, status} = run_fetch_verified(helper, :mismatch)
    assert status != 0
    assert output =~ "refusing"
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
  test "every workflow pins its token and refuses the triggers that run foreign changes with it" do
    expected = %{
      ".github/workflows/ci.yml" => %{"contents" => "read"},
      ".github/workflows/commit-authorship.yml" => %{"contents" => "read"},
      ".github/workflows/release.yml" => %{"contents" => "write"}
    }

    paths = Path.wildcard(".github/workflows/*.{yml,yaml}")
    assert Enum.sort(paths) == Enum.sort(Map.keys(expected)), "a workflow has no entry here"

    for path <- paths do
      workflow = YamlElixir.read_from_file!(path)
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

      triggers =
        case workflow["on"] do
          on when is_map(on) -> Map.keys(on)
          on -> List.wrap(on)
        end

      assert triggers != [], "#{path}: no trigger read"

      for trigger <- ~w(pull_request_target workflow_run issue_comment) do
        refute trigger in triggers, "#{path}: triggered by #{trigger}"
      end
    end
  end

  # User story (security review 2026-11, N-78):
  # As the owner who counts on the server-side authorship check where a local
  # hook was skipped,
  # I want the check to answer OK only for commits it has read,
  # so that a run that could read no commit ends red instead of passing.
  #
  # Acceptance criteria:
  # - The workflow's own step, run with `bash -e` in a scratch checkout as
  #   the runner runs it, passes a push and a pull request of accountable
  #   commits and fails one that holds a commit by another identity.
  # - It ends red, without the OK line, when the event's range does not
  #   resolve in the checkout, and when the range holds no commit.
  # - scripts/test_check_commit_authorship.py, which the pre-commit job
  #   runs, holds the same for the script on its own.
  test "the commit-authorship step answers OK only for commits it has read" do
    script = authorship_step_script()
    unknown = String.duplicate("1", 40)

    for event <- [:push, :pull_request] do
      assert {log, 0} = run_authorship_step(script, event, "author@example.invalid", :seed)
      assert log =~ "commit-authorship: OK"

      assert {log, 1} = run_authorship_step(script, event, "other@example.invalid", :seed)
      assert log =~ "change: author is not an accountable human"
      refute log =~ "commit-authorship: OK"

      for {email, base} <- [
            {"other@example.invalid", unknown},
            {"author@example.invalid", unknown},
            {"author@example.invalid", :head}
          ] do
        {log, status} = run_authorship_step(script, event, email, base)

        assert status != 0,
               "the #{event} step passed a range it could not read (#{inspect(base)}):\n#{log}"

        refute log =~ "commit-authorship: OK"
      end
    end

    assert File.exists?("scripts/test_check_commit_authorship.py")
  end

  defp permission_rank("write"), do: 2
  defp permission_rank("read"), do: 1
  defp permission_rank(_none), do: 0

  defp authorship_step_script do
    workflow = YamlElixir.read_from_file!(".github/workflows/commit-authorship.yml")

    [script] =
      for {_job, spec} <- workflow["jobs"],
          step <- spec["steps"],
          is_binary(step["run"]),
          step["run"] =~ "check-commit-authorship.sh",
          do: step["run"]

    script
  end

  # Runs the commit-authorship workflow's step in a scratch checkout that
  # holds the script as it stands here, an allowlist of one synthetic address
  # and two commits: a seed by that address and a change by `email`. The
  # event's range runs from `base` (the seed, the head itself, or a commit the
  # checkout does not hold) to the head, handed over as the runner hands it:
  # the event's commits in the environment, `bash -e`.
  defp run_authorship_step(script, event, email, base) do
    dir = Path.join(System.tmp_dir!(), "authorship-step-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(dir, "scripts"))
    File.mkdir_p!(Path.join(dir, ".github"))

    try do
      File.cp!(
        "scripts/check-commit-authorship.sh",
        Path.join(dir, "scripts/check-commit-authorship.sh")
      )

      File.write!(
        Path.join(dir, ".github/commit-authorship-allowlist.txt"),
        "author@example.invalid\n"
      )

      git!(dir, ["init", "--quiet"])
      git!(dir, ["add", "--all"])
      git!(dir, ["commit", "--quiet", "--message", "seed"])
      seed = dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

      identity = [
        {"GIT_AUTHOR_EMAIL", email},
        {"GIT_COMMITTER_EMAIL", email}
      ]

      {_, 0} =
        System.cmd("git", ["commit", "--quiet", "--allow-empty", "--message", "change"],
          cd: dir,
          env: Enum.reject(@git_env, fn {name, _} -> name =~ "_EMAIL" end) ++ identity,
          stderr_to_stdout: true
        )

      head = dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

      base =
        case base do
          :seed -> seed
          :head -> head
          sha -> sha
        end

      commits =
        case event do
          :push ->
            [{"GITHUB_EVENT_NAME", "push"}, {"PUSH_BEFORE_SHA", base}, {"GITHUB_SHA", head}] ++
              [{"PR_BASE_SHA", ""}, {"PR_HEAD_SHA", ""}]

          :pull_request ->
            [{"GITHUB_EVENT_NAME", "pull_request"}, {"PR_BASE_SHA", base}] ++
              [{"PR_HEAD_SHA", head}, {"PUSH_BEFORE_SHA", ""}, {"GITHUB_SHA", head}]
        end

      System.cmd("bash", ["-e", "-c", script],
        cd: dir,
        env: commits ++ @git_env,
        stderr_to_stdout: true
      )
    after
      File.rm_rf!(dir)
    end
  end

  defp ci_workflow, do: File.read!(".github/workflows/ci.yml")

  # Every workflow as a YAML parser reads it, which is how the runner reads
  # it: how a key is quoted or spaced, and where in its step it stands, makes
  # no difference to what a test finds.
  defp parsed_workflows do
    for path <- Path.wildcard(".github/workflows/*.{yml,yaml}") do
      {path, YamlElixir.read_from_file!(path)}
    end
  end

  defp ci_jobs, do: YamlElixir.read_from_file!(".github/workflows/ci.yml")["jobs"]

  # The one step of `job` whose whole run script is `command`.
  defp gate_step!(job, command) do
    steps =
      for step <- Map.fetch!(ci_jobs(), job)["steps"],
          is_binary(step["run"]),
          String.trim(step["run"]) == command,
          do: step

    assert length(steps) == 1,
           "job #{job} must hold exactly one step whose `run` is, in full:\n#{command}\n" <>
             "found #{length(steps)}"

    hd(steps)
  end

  # One job of a workflow: its `  name:` line under `jobs:` and every
  # following line up to the next job's.
  defp job!(yaml, name) do
    [job] = Regex.run(~r/^  #{Regex.escape(name)}:\n(?:(?:    .*| *)\n)*/m, yaml)
    job
  end

  # The script under every `run:` key: the inline scalar, or a block scalar's
  # lines -- every following line indented deeper than the key, blank lines
  # included, which is where YAML ends a block scalar -- with the block's
  # indentation removed, as the runner hands it to bash.
  defp run_scripts(yaml) do
    lines = String.split(yaml, "\n")

    for {line, index} <- Enum.with_index(lines),
        [_, indent, dash, value] <- [Regex.run(~r/^(\s*)(- )?run:(.*)$/, line)] do
      key_column = String.length(indent) + String.length(dash)
      body = block_after(lines, index, key_column)

      if String.trim(value) =~ ~r/^[|>][-+]?$/ do
        dedent(body)
      else
        Enum.join([String.trim(value) | body], "\n")
      end
    end
  end

  defp dedent(lines) do
    column =
      lines |> Enum.reject(&(String.trim(&1) == "")) |> Enum.map(&indentation/1) |> Enum.min()

    Enum.map_join(lines, "\n", &String.slice(&1, column..-1//1))
  end

  # The names under a Compose file's top-level `volumes:` key.
  defp top_level_volumes(compose) do
    [block] = Regex.run(~r/^volumes:\n((?:  .*\n?|\n)*)/m, compose, capture: :all_but_first)

    ~r/^  ([\w.-]+):/m
    |> Regex.scan(block, capture: :all_but_first)
    |> List.flatten()
    |> MapSet.new()
  end

  # A Markdown document's sections: a new one starts at every heading outside
  # a code fence, where a line opening with `# ` is a shell comment.
  defp markdown_sections(markdown) do
    markdown
    |> String.split("\n")
    |> Enum.reduce({[[]], false}, fn line, {[current | done], fenced} ->
      cond do
        String.starts_with?(line, "```") -> {[[line | current] | done], not fenced}
        not fenced and line =~ ~r/^\#{1,6} / -> {[[line], current | done], fenced}
        true -> {[[line | current] | done], fenced}
      end
    end)
    |> elem(0)
    |> Enum.map(&(&1 |> Enum.reverse() |> Enum.join("\n")))
  end

  # A Markdown section: from its heading up to the next `##` or `###`
  # heading (a `#` line inside a code block is a shell comment).
  defp section(markdown, heading) do
    [_before, rest] = String.split(markdown, heading, parts: 2)
    rest |> String.split(~r/^\#{2,3} /m, parts: 2) |> hd()
  end

  # Every step of every job: its `- ` line plus every following line indented
  # deeper than the dash, which is where YAML ends a block sequence item.
  defp steps(yaml) do
    lines = String.split(yaml, "\n")

    for {line, index} <- Enum.with_index(lines),
        [_, indent] <- [Regex.run(~r/^(\s*)- (?:name|uses|run):/, line)] do
      Enum.join([line | block_after(lines, index, String.length(indent))], "\n")
    end
  end

  defp step!(yaml, name) do
    [step] = for step <- steps(yaml), step =~ ~r/^\s*- name: #{Regex.escape(name)}$/m, do: step
    step
  end

  defp block_after(lines, index, column) do
    lines
    |> Enum.drop(index + 1)
    |> Enum.take_while(&(String.trim(&1) == "" or indentation(&1) > column))
  end

  defp indentation(line), do: String.length(line) - String.length(String.trim_leading(line, " "))

  # Runs the gate's script in a scratch repository whose base commit holds one
  # migration and whose HEAD applies `change` to it, as the pull_request event
  # would: BASE_SHA in the environment, the change checked out, `bash -e` as
  # the runner invokes a `run:` script.
  defp run_migration_gate(script, change) do
    dir = Path.join(System.tmp_dir!(), "migration-gate-#{System.unique_integer([:positive])}")
    migrations = Path.join(dir, "priv/repo/migrations")
    File.mkdir_p!(migrations)

    try do
      git!(dir, ["init", "--quiet"])
      File.write!(Path.join(migrations, "20260101000000_create_widgets.exs"), @migration)
      git!(dir, ["add", "--all"])
      git!(dir, ["commit", "--quiet", "--message", "base"])
      base = dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

      change_migration(change, Path.join(migrations, "20260101000000_create_widgets.exs"))
      git!(dir, ["add", "--all"])
      git!(dir, ["commit", "--quiet", "--message", "#{change}"])

      System.cmd("bash", ["-e", "-c", script],
        cd: dir,
        env: [{"BASE_SHA", base} | @git_env],
        stderr_to_stdout: true
      )
    after
      File.rm_rf!(dir)
    end
  end

  # Runs the compose-smoke filter's script in a scratch repository whose HEAD
  # changes one file against its base, as the runner would: the event's
  # commits in the environment, `bash -e`, and GITHUB_OUTPUT a file whose
  # contents are returned. `:new_branch` is a push with no commit before it.
  defp run_compose_filter(script, path, event) do
    dir = Path.join(System.tmp_dir!(), "compose-filter-#{System.unique_integer([:positive])}")
    repo = Path.join(dir, "repo")
    output = Path.join(dir, "github-output")
    File.mkdir_p!(repo)

    try do
      git!(repo, ["init", "--quiet"])
      File.write!(Path.join(repo, "README.md"), "synthetic\n")
      git!(repo, ["add", "--all"])
      git!(repo, ["commit", "--quiet", "--message", "base"])
      base = repo |> git!(["rev-parse", "HEAD"]) |> String.trim()

      File.mkdir_p!(Path.join(repo, Path.dirname(path)))
      File.write!(Path.join(repo, path), "synthetic change\n")
      git!(repo, ["add", "--all"])
      git!(repo, ["commit", "--quiet", "--message", "change"])

      commits =
        case event do
          :pull_request ->
            [{"EVENT", "pull_request"}, {"BASE_SHA", base}, {"BEFORE", ""}]

          :push ->
            [{"EVENT", "push"}, {"BASE_SHA", ""}, {"BEFORE", base}]

          :new_branch ->
            [{"EVENT", "push"}, {"BASE_SHA", ""}, {"BEFORE", String.duplicate("0", 40)}]
        end

      {_log, status} =
        System.cmd("bash", ["-e", "-c", script],
          cd: repo,
          env: [{"GITHUB_OUTPUT", output} | commits ++ @git_env],
          stderr_to_stdout: true
        )

      {File.read!(output), status}
    after
      File.rm_rf!(dir)
    end
  end

  defp change_migration(:add, path) do
    File.write!(Path.join(Path.dirname(path), "20260102000000_create_gadgets.exs"), @migration)
  end

  defp change_migration(:edit, path),
    do: File.write!(path, String.replace(@migration, ":integer", ":bigint"))

  defp change_migration(:delete, path), do: File.rm!(path)

  defp change_migration(:rename, path),
    do: File.rename!(path, String.replace(path, "create_widgets", "make_widgets"))

  defp change_migration(:rename_and_edit, path) do
    change_migration(:rename, path)

    File.write!(
      String.replace(path, "create_widgets", "make_widgets"),
      String.replace(@migration, ":integer", ":bigint")
    )
  end

  defp change_migration(:mode, path), do: File.chmod!(path, 0o755)

  defp change_migration(:type, path) do
    File.rm!(path)
    File.ln_s!("20260102000000_elsewhere.exs", path)
  end

  # Runs the install script's download helper on a local file:// archive --
  # no network -- once with its real SHA-256 and once with another, and
  # checks that a refused download leaves no file behind.
  defp run_fetch_verified(helper, outcome) do
    dir = Path.join(System.tmp_dir!(), "fetch-verified-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    source = Path.join(dir, "toolchain.tar.gz")
    dest = Path.join(dir, "downloaded.tar.gz")
    File.write!(source, "synthetic toolchain archive\n")

    sha256 =
      case outcome do
        :match -> :crypto.hash(:sha256, File.read!(source)) |> Base.encode16(case: :lower)
        :mismatch -> String.duplicate("0", 64)
      end

    try do
      result =
        System.cmd(
          "bash",
          ["-c", "set -euo pipefail\n#{helper}\nfetch_verified \"$1\" \"$2\" \"$3\"", "_"] ++
            ["file://#{source}", dest, sha256],
          stderr_to_stdout: true
        )

      assert File.exists?(dest) == (outcome == :match)
      result
    after
      File.rm_rf!(dir)
    end
  end

  # User story (#1026, Sprint 18 C5, decided by the plan's D-7):
  # As an operator building behind a proxy that re-signs TLS,
  # I want to hand the image builds my proxy's CA without editing a
  # Dockerfile,
  # so that the first package download does not stop the build.
  #
  # Acceptance criteria:
  # - Every step of Dockerfile.release's build stage that downloads (Hex,
  #   then the dependencies) mounts an optional build secret `build_ca` and
  #   trusts it first, itself: BuildKit keeps no secret in its cache key, so
  #   a step cached from a build without the secret would otherwise go on
  #   without the CA. The step sources the script, so with the secret its Hex
  #   reads the system store the CA lands in. Without the secret nothing
  #   changes: no CA is added, and Hex keeps its own bundle.
  # - The companion's npm install runs with the secret as an extra CA, in the
  #   same instruction.
  # - No runtime stage trusts the secret: the companion's names it nowhere, and
  #   the release's names it on its apt step alone (#1092), which reads it
  #   where it is mounted and copies it nowhere. The CA never reaches an image
  #   that ships.
  # - The deployment guide (EN, DE) names the secret and how to pass it.
  test "a build can trust a proxy's CA, passed as an optional build secret" do
    mount = "--mount=type=secret,id=build_ca"

    assert [_header, release_build, release_runtime] =
             "Dockerfile.release" |> File.read!() |> String.split(~r/^FROM /m)

    steps = release_build |> String.replace("\\\n", " ") |> String.split("\n")

    for download <- ["mix local.hex", "mix deps.get"] do
      assert [step] = Enum.filter(steps, &(&1 =~ download)), download
      assert step =~ ~r/^RUN #{mount}\s+\. \/usr\/local\/bin\/trust-build-ca && /, step
    end

    assert release_build =~
             "COPY --chmod=0755 docker/trust-build-ca.sh /usr/local/bin/trust-build-ca"

    # Hex is pointed at the system store inside the secret's branch only.
    assert [_before, with_secret] =
             "docker/trust-build-ca.sh"
             |> File.read!()
             |> String.split("if [ -s /run/secrets/build_ca ]; then")

    assert with_secret =~ "update-ca-certificates"
    assert with_secret =~ "export HEX_CACERTS_PATH=/etc/ssl/certs/ca-certificates.crt"
    refute release_build =~ "HEX_CACERTS_PATH"

    runtime_steps =
      release_runtime
      |> String.replace("\\\n", " ")
      |> String.split("\n")
      |> Enum.reject(&String.starts_with?(&1, "#"))

    assert [apt_step] = Enum.filter(runtime_steps, &(&1 =~ "build_ca"))
    assert apt_step =~ "sh /run/apt-install.sh ", apt_step
    refute release_runtime =~ "trust-build-ca"

    assert [_header, mcp_build, mcp_runtime] =
             "mcp-server/Dockerfile" |> File.read!() |> String.split(~r/^FROM /m)

    assert mcp_build =~
             ~r/^RUN #{mount}[^\n]*(?:\\\n[^\n]*)*NODE_EXTRA_CA_CERTS[^\n]*(?:\\\n[^\n]*)*npm ci --ignore-scripts/m

    refute mcp_runtime =~ "build_ca"

    for guide <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      text = File.read!(guide)
      assert text =~ "--secret id=build_ca,src=", guide
      assert text =~ "docker-compose.override.yml", guide
    end
  end

  # User story (#1136, Sprint 20 Lane M):
  # As an operator building the release image behind a proxy that re-signs
  # TLS,
  # I want the build CA trusted in the step that sources the script and in
  # no other,
  # so that no later step of the build stage trusts it, and no layer, build
  # cache entry or `--target build` image carries it.
  #
  # Acceptance criteria:
  # - With the secret, docker/trust-build-ca.sh adds the CA to the stage's
  #   store and points Hex at that store, so the step's downloads trust it
  #   (#1026).
  # - When the step's shell exits, the CA is taken out again and the store is
  #   rebuilt fresh, so no file holds the CA when the step's layer is written.
  # - The step keeps its own exit status. A CA that cannot be taken out fails
  #   a step that would have passed, with one line that says so.
  # - Without the secret the script adds nothing and arms nothing.
  test "the build CA is trusted for the step that sources the script and taken out when it ends" do
    for {step, status} <- [{"true", 0}, {"false", 1}, {"exit 3", 3}] do
      trusted = run_trust_build_ca(ca: true, step: step)
      assert trusted.status == status, trusted.output
      assert trusted.output == ""
      assert trusted.during == "hex=<dir>/certs/ca-certificates.crt store_has_ca=1"
      assert trusted.calls == ["update-ca-certificates", "update-ca-certificates --fresh"]
      assert trusted.local == []
      assert trusted.store == "synthetic system store\n"
      assert trusted.ca_elsewhere == []

      plain = run_trust_build_ca(ca: false, step: step)
      assert plain.status == status, plain.output
      assert plain.during == "hex= store_has_ca=0"
      assert plain.calls == []
      assert plain.store == "synthetic system store\n"
    end

    stuck = run_trust_build_ca(ca: true, step: "true", fail_fresh: true)
    assert stuck.status != 0
    assert [line] = String.split(stuck.output, "\n", trim: true)
    assert line =~ "trust-build-ca"
    assert line =~ "build CA"

    assert run_trust_build_ca(ca: true, step: "exit 3", fail_fresh: true).status == 3
  end

  # Sources docker/trust-build-ca.sh as a step of Dockerfile.release does,
  # from a copy whose secret, local CA directory and system store point into
  # a directory of the test's own, with an update-ca-certificates stub ahead
  # on PATH. The stub records its arguments and rebuilds the store from a
  # synthetic system bundle and every local .crt, as Debian's does; told to,
  # it fails on --fresh. The step records what it sees, then runs `step`.
  defp run_trust_build_ca(opts) do
    dir = Path.join(System.tmp_dir!(), "trust-build-ca-#{System.unique_integer([:positive])}")
    bin = Path.join(dir, "bin")
    local = Path.join(dir, "local")
    store = Path.join(dir, "certs/ca-certificates.crt")
    secret = Path.join(dir, "build_ca")
    log = Path.join(dir, "calls.log")
    seen = Path.join(dir, "seen")
    script = Path.join(dir, "trust-build-ca")

    try do
      for path <- [bin, local, Path.dirname(store)], do: File.mkdir_p!(path)
      File.write!(store, "synthetic system store\n")
      if opts[:ca], do: File.write!(secret, "synthetic CA\n")

      File.write!(
        script,
        "docker/trust-build-ca.sh"
        |> File.read!()
        |> String.replace("/run/secrets/build_ca", secret)
        |> String.replace("/usr/local/share/ca-certificates/", local <> "/")
        |> String.replace("/etc/ssl/certs/ca-certificates.crt", store)
      )

      stub = Path.join(bin, "update-ca-certificates")

      File.write!(stub, ~S"""
      #!/bin/sh
      echo "update-ca-certificates $*" >>"$STUB_LOG"
      if [ "$*" = "--fresh" ] && [ -n "${STUB_FAIL_FRESH:-}" ]; then
        exit 1
      fi
      {
        echo "synthetic system store"
        for crt in "$STUB_LOCAL"/*.crt; do
          if [ -f "$crt" ]; then cat "$crt"; fi
        done
      } >"$STUB_STORE"
      """)

      File.chmod!(stub, 0o755)

      record =
        ~S[echo "hex=${HEX_CACERTS_PATH:-} store_has_ca=$(grep -c 'synthetic CA' "$STUB_STORE")" >"$STUB_SEEN"]

      env = [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"STUB_LOG", log},
        {"STUB_LOCAL", local},
        {"STUB_STORE", store},
        {"STUB_SEEN", seen},
        {"STUB_FAIL_FRESH", if(opts[:fail_fresh], do: "1")},
        {"HEX_CACERTS_PATH", nil}
      ]

      {output, status} =
        System.cmd("sh", ["-c", ". #{script} && #{record} && #{opts[:step]}"],
          env: env,
          stderr_to_stdout: true
        )

      read_if_there = fn path -> if File.exists?(path), do: File.read!(path), else: "" end

      ca_elsewhere =
        for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
            path != secret,
            File.regular?(path),
            File.read!(path) =~ "synthetic CA",
            do: path

      %{
        status: status,
        output: output,
        during: seen |> read_if_there.() |> String.replace(dir, "<dir>") |> String.trim(),
        calls:
          log |> read_if_there.() |> String.split("\n", trim: true) |> Enum.map(&String.trim/1),
        local: File.ls!(local),
        store: File.read!(store),
        ca_elsewhere: ca_elsewhere
      }
    after
      File.rm_rf!(dir)
    end
  end

  # User story (#1092, Sprint 19 B2a):
  # As an operator building the release image behind a proxy that only
  # tunnels HTTPS, or on a host whose egress blocks deb.debian.org,
  # I want the image's Debian downloads to take the build CA and mirrors of
  # my choosing, and the guide to give the route,
  # so that the first `apt-get` does not stop the build.
  #
  # Acceptance criteria:
  # - Both stages of Dockerfile.release declare the build arguments
  #   DEBIAN_MIRROR and DEBIAN_SECURITY_MIRROR before their apt step, and
  #   install their Debian packages through one script,
  #   docker/apt-install.sh, in a step that mounts the optional `build_ca`
  #   secret readable by apt's unprivileged downloader and mounts the script
  #   rather than copying it. No other step runs apt-get.
  # - The script reads both mirrors, points apt's HTTPS at the mounted secret,
  #   and keeps --no-install-recommends and the package-list cleanup. No line
  #   of it that names the secret copies, concatenates, installs or redirects
  #   it: the CA never reaches a layer.
  # - The deployment guide (EN, DE) gives the route: both mirrors and the
  #   paths each serves, a CA bundle for a proxy that does not re-sign every
  #   host, the host's network for a proxy on the host's loopback, and the
  #   move with docker save and docker load for the host's platform.
  test "the release image's apt steps take the build CA and a Debian mirror" do
    assert [_header | stages] =
             "Dockerfile.release" |> File.read!() |> String.split(~r/^FROM /m)

    assert length(stages) == 2

    apt_step =
      ~r/^RUN --mount=type=secret,id=build_ca,mode=0444\s+--mount=type=bind,source=docker\/apt-install\.sh,target=\/run\/apt-install\.sh\s+sh \/run\/apt-install\.sh\s+\w/

    for stage <- stages do
      steps =
        stage
        |> String.replace("\\\n", " ")
        |> String.split("\n")
        |> Enum.reject(&String.starts_with?(&1, "#"))

      assert [step] = Enum.filter(steps, &(&1 =~ "apt-install")), stage
      assert step =~ apt_step, step
      assert Enum.filter(steps, &(&1 =~ "apt-get")) == [], "an apt-get outside the script"

      before = Enum.take_while(steps, &(&1 != step))

      for arg <- ["ARG DEBIAN_MIRROR", "ARG DEBIAN_SECURITY_MIRROR"] do
        assert arg in before, "#{arg} is not declared before: #{step}"
      end
    end

    script = File.read!("docker/apt-install.sh")
    assert script =~ "${DEBIAN_MIRROR:-}"
    assert script =~ "${DEBIAN_SECURITY_MIRROR:-"
    assert script =~ "Acquire::https::CAInfo"
    assert script =~ ~s(apt-get install -y --no-install-recommends "$@")
    assert script =~ "rm -rf /var/lib/apt/lists/*"

    secret_lines =
      script
      |> String.split("\n")
      |> Enum.reject(&String.starts_with?(String.trim_leading(&1), "#"))
      |> Enum.filter(&(&1 =~ ~r/\$\{?ca\b|\/run\/secrets\/build_ca/))

    assert secret_lines != []

    for line <- secret_lines do
      refute line =~ ~r/\b(cp|cat|install|tee|dd|mv|ln|update-ca-certificates)\b|[<>]/,
             "the secret is copied or redirected: #{line}"
    end

    for guide <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      text = guide |> File.read!() |> String.replace(~r/\s+/, " ")

      # #1092 review round: the bundle is written outside the checkout, and
      # the secret and Compose examples read it there; the guide names what
      # the script refuses, credentials in the authority, and no more.
      for fragment <- [
            "--build-arg DEBIAN_MIRROR=http://mirror.example/",
            "DEBIAN_SECURITY_MIRROR",
            "`debian-security`",
            "cat proxy-ca.crt /etc/ssl/certs/ca-certificates.crt > $HOME/build-ca.pem",
            "--secret id=build_ca,src=$HOME/build-ca.pem",
            "file: $HOME/build-ca.pem",
            "`user:password@`",
            "--network host",
            "network: host",
            "--platform linux/",
            "docker save -o",
            "docker load -i"
          ] do
        assert text =~ fragment, "#{guide}: #{fragment}"
      end

      refute text =~ "> build-ca.pem", "#{guide}: the bundle is written into the checkout"

      refute text =~ ~r{/(path/to|pfad/zu)/build-ca\.pem},
             "#{guide}: the bundle under a placeholder path, not where it was written"
    end

    # A CA bundle that does land in the checkout never enters the build
    # context, and so never an image through the development Dockerfile's
    # `COPY . .`.
    assert "**/*.pem" in String.split(File.read!(".dockerignore"), "\n")
  end

  # The sources a Debian bookworm image ships, in deb822 form, and the same
  # two archives in the one-line form of sources.list.
  @debian_sources """
  Types: deb
  URIs: http://deb.debian.org/debian
  Suites: bookworm bookworm-updates
  Components: main
  Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

  Types: deb
  URIs: http://deb.debian.org/debian-security
  Suites: bookworm-security
  Components: main
  Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
  """

  @debian_list """
  deb http://deb.debian.org/debian bookworm main
  deb http://deb.debian.org/debian-security bookworm-security main
  """

  # User story (#1092, Sprint 19 B2a): the spec's matrix, run on the apt
  # script itself with apt-get and rm stubbed and every path it touches moved
  # into the test's own directory -- no network, nothing installed and
  # nothing removed outside that directory.
  #
  # Acceptance criteria:
  # - No input, or empty ones: apt-get update, then apt-get install -y
  #   --no-install-recommends, then the lists are removed, with no APT_CONFIG
  #   and no proxy variable added, on the image's own sources.
  # - A mirror: apt reads, through APT_CONFIG, copies of both source forms in
  #   which DEBIAN_MIRROR's base replaces http://deb.debian.org for debian and
  #   DEBIAN_SECURITY_MIRROR's (DEBIAN_MIRROR's when empty) for
  #   debian-security, each in the scheme written.
  # - The secret: the sources that name deb.debian.org move to https, and apt
  #   verifies against the secret where it is mounted; nothing else holds its
  #   content.
  # - With any input, HTTP_PROXY, HTTPS_PROXY and NO_PROXY reach apt in lower
  #   case, the only spelling apt reads, and a lower-case value already set is
  #   kept.
  # - A mirror that is not an http(s) base URL, that names its archive path,
  #   or that carries credentials stops the step before apt with one line;
  #   so does an https mirror with neither the secret nor a CA store.
  # - The image's own sources are never changed, and the copy is gone after.
  test "the apt script follows the build's CA and mirror inputs" do
    proxies = "http_proxy=http://proxy.example:3128 https_proxy=http://proxy.example:3128"

    plain = run_apt_install(proxy: true)
    assert plain.status == 0, plain.output
    assert plain.apt_config == nil
    assert plain.lists == []

    assert plain.calls == [
             "apt-get update",
             "APT_CONFIG=",
             "http_proxy= https_proxy= no_proxy=",
             "apt-get install -y --no-install-recommends pkg-a pkg-b",
             "APT_CONFIG=",
             "http_proxy= https_proxy= no_proxy=",
             "rm -rf <dir>/lists/marker"
           ]

    assert run_apt_install(mirror: "", security: "", proxy: true).calls == plain.calls

    mirror = run_apt_install(mirror: "http://mirror.example/", proxy: true)
    assert mirror.status == 0, mirror.output
    assert "#{proxies} no_proxy=mirror.lan" in mirror.calls
    assert mirror.lists == []
    refute mirror.apt_config =~ "CAInfo"

    for form <- [mirror.one_line, mirror.deb822] do
      assert form =~ ~r{http://mirror\.example/debian\s}
      assert form =~ ~r{http://mirror\.example/debian-security\s}
      refute form =~ "deb.debian.org"
    end

    preset = run_apt_install(mirror: "http://mirror.example/", proxy: true, preset: true)
    assert preset.status == 0, preset.output

    assert ("http_proxy=http://preset.example:8080 https_proxy=http://preset.example:8080 " <>
              "no_proxy=preset.lan") in preset.calls

    https_store = run_apt_install(mirror: "https://mirror.example/", system_ca: true)
    assert https_store.status == 0, https_store.output
    assert https_store.deb822 =~ "URIs: https://mirror.example/debian-security\n"

    https_bare = run_apt_install(mirror: "https://mirror.example/")
    assert https_bare.status == 2
    assert https_bare.calls == []
    assert [line] = String.split(https_bare.output, "\n", trim: true)
    assert line =~ "build_ca"

    ca = run_apt_install(ca: true, proxy: true)
    assert ca.status == 0, ca.output
    assert "#{proxies} no_proxy=mirror.lan" in ca.calls
    assert ca.apt_config =~ ~s(Acquire::https::CAInfo "#{ca.secret}";)

    for form <- [ca.one_line, ca.deb822] do
      assert form =~ ~r{https://deb\.debian\.org/debian\s}
      assert form =~ ~r{https://deb\.debian\.org/debian-security\s}
      refute form =~ "http://"
    end

    kept = run_apt_install(ca: true, mirror: "http://mirror.example/pub//")
    assert kept.status == 0, kept.output
    assert kept.deb822 =~ "URIs: http://mirror.example/pub/debian\n"
    assert kept.deb822 =~ "URIs: http://mirror.example/pub/debian-security\n"
    assert kept.apt_config =~ ~s(Acquire::https::CAInfo "#{kept.secret}";)

    split =
      run_apt_install(
        ca: true,
        mirror: "http://mirror.example/",
        security: "https://security.example/"
      )

    assert split.status == 0, split.output
    assert split.one_line =~ "deb http://mirror.example/debian bookworm main\n"
    assert split.one_line =~ "deb https://security.example/debian-security bookworm-security"

    security_only = run_apt_install(ca: true, security: "http://security.example/")
    assert security_only.status == 0, security_only.output
    assert security_only.deb822 =~ "URIs: https://deb.debian.org/debian\n"
    assert security_only.deb822 =~ "URIs: http://security.example/debian-security\n"

    for {variable, value, says} <- [
          {:mirror, "ftp://mirror.example/", "http:// or https://"},
          {:mirror, "mirror.example", "http:// or https://"},
          {:mirror, "https://", "http:// or https://"},
          {:mirror, "https://a|b/", "character"},
          {:mirror, "https://user:token@mirror.example/", "credentials"},
          {:mirror, "http://ftp.example.org/debian/", "http://ftp.example.org/"},
          {:mirror, "http://ftp.example.org/debian", "http://ftp.example.org/"},
          {:mirror, "http://ftp.example.org/debian-security/", "http://ftp.example.org/"},
          {:security, "http://ftp.example.org/debian-security", "http://ftp.example.org/"},
          {:security, "http://user@security.example/", "credentials"}
        ] do
      result = run_apt_install([{variable, value}])
      name = if variable == :mirror, do: "DEBIAN_MIRROR", else: "DEBIAN_SECURITY_MIRROR"
      assert result.status == 2, value
      assert result.calls == [], value
      assert [line] = String.split(result.output, "\n", trim: true), value
      assert line =~ name, value
      assert line =~ says, value
    end

    for result <- [plain, mirror, preset, https_store, ca, kept, split, security_only] do
      assert result.left_behind == []
      assert result.own == {@debian_list, @debian_sources}
      assert result.secret_elsewhere == []
    end
  end

  # Runs docker/apt-install.sh from a copy whose apt directory, secret, CA
  # store and package lists point into a directory of the test's own, with two
  # stubs ahead on PATH. apt-get records its arguments, APT_CONFIG and the
  # lower-case proxy variables, and copies exactly the source list and the
  # source parts APT_CONFIG names; rm records its arguments and removes only
  # inside that directory.
  defp run_apt_install(inputs) do
    dir = Path.join(System.tmp_dir!(), "apt-install-#{System.unique_integer([:positive])}")
    etc = Path.join(dir, "etc/apt")
    bin = Path.join(dir, "bin")
    tmp = Path.join(dir, "tmp")
    seen = Path.join(dir, "seen")
    lists = Path.join(dir, "lists")
    log = Path.join(dir, "calls.log")
    secret = Path.join(dir, "build_ca")
    system_ca = Path.join(dir, "system-ca.crt")
    script = Path.join(dir, "apt-install.sh")

    try do
      for path <- [Path.join(etc, "sources.list.d"), bin, tmp, seen, lists],
          do: File.mkdir_p!(path)

      File.write!(Path.join(etc, "sources.list"), @debian_list)
      File.write!(Path.join(etc, "sources.list.d/debian.sources"), @debian_sources)
      File.write!(Path.join(lists, "marker"), "")
      if inputs[:ca], do: File.write!(secret, "synthetic CA\n")
      if inputs[:system_ca], do: File.write!(system_ca, "synthetic store\n")

      File.write!(
        script,
        "docker/apt-install.sh"
        |> File.read!()
        |> String.replace("/etc/apt/", etc <> "/")
        |> String.replace("/run/secrets/build_ca", secret)
        |> String.replace("/etc/ssl/certs/ca-certificates.crt", system_ca)
        |> String.replace("/var/lib/apt/lists/", lists <> "/")
      )

      File.write!(Path.join(bin, "apt-get"), ~S"""
      #!/bin/sh
      set -eu
      {
        echo "apt-get $*"
        echo "APT_CONFIG=${APT_CONFIG:-}"
        echo "http_proxy=${http_proxy:-} https_proxy=${https_proxy:-} no_proxy=${no_proxy:-}"
      } >>"$STUB_LOG"
      if [ -n "${APT_CONFIG:-}" ]; then
        cp "$APT_CONFIG" "$STUB_SEEN/apt.conf"
        list=$(sed -n 's/^Dir::Etc::SourceList "\(.*\)";$/\1/p' "$APT_CONFIG")
        parts=$(sed -n 's/^Dir::Etc::SourceParts "\(.*\)";$/\1/p' "$APT_CONFIG")
        cp "$list" "$STUB_SEEN/sources.list"
        cat "$parts"/*.sources >"$STUB_SEEN/parts"
      fi
      """)

      File.write!(Path.join(bin, "rm"), ~S"""
      #!/bin/sh
      echo "rm $*" >>"$STUB_LOG"
      for arg in "$@"; do
        case "$arg" in
          "$STUB_DIR"/*) command -p rm -rf -- "$arg" ;;
        esac
      done
      """)

      for stub <- ["apt-get", "rm"], do: File.chmod!(Path.join(bin, stub), 0o755)

      proxy = fn value -> if inputs[:proxy], do: value end
      preset = fn value -> if inputs[:preset], do: value end

      env = [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"TMPDIR", tmp},
        {"STUB_DIR", dir},
        {"STUB_LOG", log},
        {"STUB_SEEN", seen},
        {"DEBIAN_MIRROR", inputs[:mirror]},
        {"DEBIAN_SECURITY_MIRROR", inputs[:security]},
        {"HTTP_PROXY", proxy.("http://proxy.example:3128")},
        {"HTTPS_PROXY", proxy.("http://proxy.example:3128")},
        {"NO_PROXY", proxy.("mirror.lan")},
        {"http_proxy", preset.("http://preset.example:8080")},
        {"https_proxy", preset.("http://preset.example:8080")},
        {"no_proxy", preset.("preset.lan")},
        {"APT_CONFIG", nil}
      ]

      {output, status} =
        System.cmd("sh", [script, "pkg-a", "pkg-b"], env: env, stderr_to_stdout: true)

      read_if_there = fn path -> if File.exists?(path), do: File.read!(path) end
      apt_config = read_if_there.(Path.join(seen, "apt.conf"))

      # The source list and parts APT_CONFIG names are the step's own copies.
      if apt_config do
        work = Regex.escape(tmp) <> "/[^/]+"
        assert apt_config =~ ~r/^Dir::Etc::SourceList "#{work}\/sources\.list";$/m
        assert apt_config =~ ~r/^Dir::Etc::SourceParts "#{work}\/sources\.list\.d";$/m
      end

      secret_elsewhere =
        for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
            path != secret,
            File.regular?(path),
            File.read!(path) =~ "synthetic CA",
            do: path

      %{
        status: status,
        output: output,
        secret: secret,
        calls:
          (read_if_there.(log) || "")
          |> String.replace(dir, "<dir>")
          |> String.split("\n", trim: true),
        apt_config: apt_config,
        one_line: read_if_there.(Path.join(seen, "sources.list")),
        deb822: read_if_there.(Path.join(seen, "parts")),
        lists: File.ls!(lists),
        left_behind: File.ls!(tmp),
        own:
          {File.read!(Path.join(etc, "sources.list")),
           File.read!(Path.join(etc, "sources.list.d/debian.sources"))},
        secret_elsewhere: secret_elsewhere
      }
    after
      File.rm_rf!(dir)
    end
  end

  # User story:
  # As a maintainer starting a BMAD skill in a Claude Code web session,
  # I want the committed `_bmad/config.toml` to carry the user-scope defaults
  # that BMAD 6.12.1's installer writes there,
  # so that a fresh cloud clone renders `bmad-build` without the gitignored
  # `_bmad/config.user.toml` and without a seeding step of our own (#1099).
  #
  # Acceptance criteria:
  # - `_bmad/config.toml` holds `user_name` and `communication_language`
  #   under `[core]` and `user_skill_level` under `[modules.bmm]`.
  # - The web session hook no longer seeds `_bmad/config.user.toml`.
  # - `_bmad/config.user.toml` stays gitignored.
  test "the committed BMAD config carries the user-scope defaults a fresh clone renders with" do
    config = File.read!("_bmad/config.toml")

    assert config =~ ~r/^\[core\]\nuser_name = "[^"]+"\ncommunication_language = "[^"]+"\n/m
    assert config =~ ~r/^\[modules\.bmm\]\nuser_skill_level = "[^"]+"\n/m

    refute File.read!(".claude/hooks/session-start.sh") =~ "seed-bmad-user-config"
    refute File.exists?(".claude/scripts/seed-bmad-user-config.sh")

    assert {"_bmad/config.user.toml\n", 0} =
             System.cmd("git", ["check-ignore", "_bmad/config.user.toml"])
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
  #   to one exact version in both.
  # - A CI job `browser` installs that lockfile with `npm ci`, installs the
  #   pinned version's Chromium, prepares the database and runs
  #   `mix test test/browser --only browser`, on the pinned Node and Elixir.
  # - The job runs once per part of the split its command names, each under its
  #   own number: a part left out would leave its walks unrun and CI green.
  # - It installs DejaVu Sans, the fallback the layout walks measure in, and
  #   not Inter, which the app ships (Sprint 30 F1, #1221).
  # - The advisories job audits test/browser at the companion's level, and
  #   AGENTS.md's Required Local Checks name the same audit.
  # - Dependabot watches the lockfile.
  # - Every browser script launches Chromium through one helper that takes an
  #   optional PLAYWRIGHT_CHROMIUM_EXECUTABLE.
  test "the browser tests run in CI on the Playwright version their lockfile pins" do
    package = "test/browser/package.json" |> File.read!() |> Jason.decode!()
    lock = "test/browser/package-lock.json" |> File.read!() |> Jason.decode!()

    pinned = get_in(package, ["devDependencies", "playwright"])
    assert pinned =~ ~r/^\d+\.\d+\.\d+$/, "playwright is pinned exactly, not by a range"
    assert get_in(lock, ["packages", "node_modules/playwright", "version"]) == pinned

    ci = File.read!(".github/workflows/ci.yml")
    assert [_before, browser] = String.split(ci, ~r/^  browser:$/m, parts: 2)
    browser = browser |> String.split(~r/^  [a-z-]+:$/m) |> hd()

    assert browser =~ "needs: pre-commit"
    assert browser =~ "image: mirror.gcr.io/library/postgres:"
    assert browser =~ ~s(node-version: "26")
    assert browser =~ "elixir-version: '"

    steps =
      for command <- [
            "npm ci --ignore-scripts --prefix test/browser",
            "npx --prefix test/browser playwright install --with-deps chromium",
            # The fallback font the layout walks measure every bar in
            # (test/browser/fonts.js; Sprint 29 PR 2's closing act); Inter
            # the app ships since Sprint 30 F1 (#1221), so the job installs
            # none and the walks prove the page loads its own.
            "apt-get install -y --no-install-recommends fonts-dejavu-core",
            "MIX_ENV=test mix ecto.migrate",
            "mix test test/browser --only browser"
          ] do
        assert {at, _} = :binary.match(browser, command), "the browser job lacks `#{command}`"
        at
      end

    assert steps == Enum.sort(steps), "the browser job's steps run out of order"

    job = ci_jobs()["browser"]
    {_name, command, _if} = List.keyfind(@gates, "browser", 0)
    [_, parts] = Regex.run(~r/ --partitions (\d+)$/, command)

    assert job["strategy"] == %{
             "fail-fast" => false,
             "matrix" => %{"part" => Enum.to_list(1..String.to_integer(parts))}
           }

    assert job["env"] == %{"MIX_TEST_PARTITION" => "${{ matrix.part }}"}
    refute browser =~ "continue-on-error"

    refute browser =~ "fonts-inter",
           "the browser job installs Inter, so no walk proves the app ships it"

    [_before, advisories] = String.split(ci, ~r/^  advisories:$/m, parts: 2)
    advisories = advisories |> String.split(~r/^  [a-z-]+:$/m) |> hd()
    assert advisories =~ "run: npm audit --audit-level=high --prefix test/browser"
    assert File.read!("AGENTS.md") =~ "npm audit --audit-level=high --prefix test/browser"

    assert File.read!(".github/dependabot.yml") =~ ~s(directory: "/test/browser")

    # launch.js, settle.js and fonts.js are the walks' helpers, not walks:
    # launch.js starts Chromium, settle.js (Sprint 29 M2) waits for a page's
    # loads and fonts.js (PR 2's closing act) draws a page in a font; neither
    # of the last two launches a browser of its own.
    helpers = ["test/browser/launch.js", "test/browser/settle.js", "test/browser/fonts.js"]
    scripts = Path.wildcard("test/browser/*.js") -- helpers
    assert Enum.all?(helpers, &File.exists?/1)
    assert scripts != []

    for script <- scripts do
      source = File.read!(script)
      assert source =~ ~s{require("./launch")}, "#{script} launches Chromium on its own"
      refute source =~ "chromium.launch(", "#{script} launches Chromium on its own"
    end

    assert File.read!("test/browser/launch.js") =~ "PLAYWRIGHT_CHROMIUM_EXECUTABLE"
  end

  # User story (Sprint 36 S6):
  # As the owner whose merge rests on green gates instead of a read of the
  # documentation site,
  # I want CI to build the site as GitHub Pages does, check every internal
  # link of the build and walk its pages in a browser on every push,
  # so that a broken link, a lost anchor or a page template that no longer
  # draws turns a check red before the site is published.
  #
  # Acceptance criteria:
  # - .github/docs-site/Gemfile pins the `github-pages` gem at 233 in the
  #   `:jekyll_plugins` group, so its GitHub Pages defaults apply as on
  #   Pages, and its lockfile pins that version and Jekyll 3.10.0.
  # - A `docs-site` job, after pre-commit, reads that Gemfile through the
  #   job's BUNDLE_GEMFILE and installs it frozen to the lockfile; it sets
  #   up the pinned Node and installs test/browser's pinned Playwright and
  #   its Chromium.
  # - It builds the site from docs/ into _site, checks the build's links
  #   (scripts/check_docs_links.py, whose own tests the pre-commit job's
  #   `scripts-self-tests` hook runs) and walks it
  #   (test/docs_site/walk.js, which launches Chromium through
  #   test/browser/launch.js), in that order; each is a gate of the list
  #   above.
  test "the docs-site job builds the site as GitHub Pages does, checks its links and walks it" do
    gemfile = File.read!(".github/docs-site/Gemfile")
    lock = File.read!(".github/docs-site/Gemfile.lock")

    assert gemfile =~ ~r/group :jekyll_plugins do\n\s+gem "github-pages", "= 233"\n\s*end/
    assert lock =~ "    github-pages (233)\n"
    assert lock =~ "    jekyll (3.10.0)\n"

    job = Map.fetch!(ci_jobs(), "docs-site")
    assert job["needs"] == "pre-commit"
    assert job["env"]["BUNDLE_GEMFILE"] == ".github/docs-site/Gemfile"
    assert job["env"]["BUNDLE_FROZEN"] == "true"

    steps = job["steps"]
    setup_node = Enum.find(steps, &String.starts_with?(&1["uses"] || "", "actions/setup-node@"))
    assert get_in(setup_node, ["with", "node-version"]) == "26"

    order =
      for command <- [
            "npm ci --ignore-scripts --prefix test/browser",
            "npx --prefix test/browser playwright install --with-deps chromium",
            "bundle install",
            "bundle exec jekyll build -s docs -d _site",
            "python3 scripts/check_docs_links.py _site",
            "node test/docs_site/walk.js _site"
          ] do
        index = Enum.find_index(steps, &(String.trim(&1["run"] || "") == command))
        assert index, "the docs-site job lacks a step that runs `#{command}`"
        index
      end

    assert order == Enum.sort(order), "the docs-site job's steps run out of order"

    assert File.exists?("scripts/test_check_docs_links.py")
    assert File.read!("test/docs_site/walk.js") =~ ~s{require("../browser/launch")}
    refute File.read!("test/docs_site/walk.js") =~ "chromium.launch("
  end

  defp git!(dir, args) do
    {output, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    output
  end
end
