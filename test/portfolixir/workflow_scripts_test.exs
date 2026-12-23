defmodule Portfolixir.WorkflowScriptsTest do
  # The scripts of CI's and the release workflow's steps, run here as the
  # runner runs them: each step's own `run:` under `bash -e`, its `env:` given
  # by the test, in a scratch repository or folder, with gh, docker, curl and
  # sudo replaced. No container, no host, no network. What the workflows
  # declare around the scripts is ci_test.exs's subject.
  use ExUnit.Case, async: true

  alias Portfolixir.ScratchGit
  alias Portfolixir.StubCommands
  alias Portfolixir.Workflows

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

  setup do
    name = "workflow-scripts-#{System.pid()}-#{System.unique_integer([:positive])}"
    dir = Path.join(System.tmp_dir!(), name)
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    %{dir: dir}
  end

  # User story (issue 659, ADR-0026 step 5):
  # As the owner, whose fallback is a version tag pushed by hand,
  # I want the tag to become a GitHub release with generated notes from the
  # verified tag, and a lightweight tag to say what it lacks,
  # so that a rollback point and a changelog exist without manual release
  # work, and the miss is loud.
  test "a hand-pushed tag becomes a release with generated notes", %{dir: dir} do
    step =
      "release.yml"
      |> Workflows.jobs()
      |> Map.fetch!("release")
      |> Workflows.step!("Create GitHub release with generated notes")

    create =
      "gh release create 2026.10.3 --repo example/portfolixir --verify-tag --generate-notes"

    assert [_asked, ^create] = release_step(step, dir, [{"git/ref/tags/2026.10.3", "tag"}])
    refute File.read!(Path.join(dir, "printed")) =~ "::warning"

    assert [_asked, created] = release_step(step, dir, [{"git/ref/tags/2026.10.3", "commit"}])

    assert created =~
             create <> " --notes > **Note:** this release was created from a *lightweight*"

    assert File.read!(Path.join(dir, "printed")) =~ "::warning title=Lightweight tag::2026.10.3"
  end

  # User story (Sprint 17 plan D-11, issue #997):
  # As a self-hosted operator upgrading between merges,
  # I want every merge that changes shipped code to produce a calendar-
  # versioned release by itself,
  # so that a rollback point exists for every lane PR without waiting for a
  # tag only the owner can push.
  #
  # Acceptance criteria:
  # - The version is `YYYY.M.N`: N counts up within the month from 1. A commit
  #   that already carries a calendar tag gets no second one.
  # - The tag is ANNOTATED, made through the API (a tag object, then the ref),
  #   and names the API contract version the merge ships.
  # - The release carries generated notes from the previous release. A re-run
  #   after a run that made only the tag makes the release; one that finds the
  #   release makes nothing.
  # - A run whose commit main has moved past makes neither.
  test "the calendar version counts up within a month and skips a tagged commit", %{dir: dir} do
    step = calendar_step!("Compute the calendar version")

    for {month, tags, version} <- [
          {"10", "", "next=2026.10.1"},
          {"10", "0.14.0\tfff\n2026.10.1\taaa\n2026.10.2\tbbb", "next=2026.10.3"},
          # The tags come in the order of their names, 10 before 9.
          {"10", "2026.10.1\taaa\n2026.10.10\tbbb\n2026.10.9\tccc", "next=2026.10.11"},
          # 2026.1.x and 2026.100.x do not count toward 2026.10.
          {"10", "2026.1.9\taaa\n2026.10.10\tbbb\n2026.100.1\tccc", "next=2026.10.11"},
          {"1", "2026.1.9\taaa\n2026.10.10\tbbb", "next=2026.1.10"},
          {"10", "2026.10.1\thead\n2026.10.2\tbbb", "skip=2026.10.1"}
        ] do
      release_step(step, dir, [{"/tags --jq", tags}], date: [{"+%Y", "2026"}, {"+%-m", month}])
      assert outputs(dir) == version <> "\n", "#{month}: #{inspect(tags)}"
    end
  end

  test "a push to main makes one annotated tag and its release, a re-run what is missing",
       %{dir: dir} do
    head = calendar_step!("Check that the commit is still main's head")

    for {main_is_at, current} <- [{"head", "true"}, {"newer", "false"}] do
      release_step(head, dir, [{"git/ref/heads/main", main_is_at}])
      assert outputs(dir) == "current=#{current}\n"
    end

    # Reads the manifest of this checkout: the entry the API serves.
    release_step(calendar_step!("Read the API contract version"), dir, [], cwd: ".")
    assert outputs(dir) == "version=#{PortfolixirWeb.Api.V1.Contract.version()}\n"

    tag = calendar_step!("Create the annotated tag")

    assert release_step(tag, dir, [{"git/tags", "tag-object"}]) == [
             "gh api repos/example/portfolixir/git/tags -f tag=2026.10.3 " <>
               "-f message=Portfolixir 2026.10.3 (API contract version 7) " <>
               "-f object=head -f type=commit --jq .sha",
             "gh api repos/example/portfolixir/git/refs " <>
               "-f ref=refs/tags/2026.10.3 -f sha=tag-object"
           ]

    release = calendar_step!("Create the release")
    view = "gh release view 2026.10.3 --repo example/portfolixir"
    before = [{"releases/latest", "2026.10.2"}]

    assert [^view, _latest, created] =
             release_step(release, dir, [{"release view", 1} | before])

    assert created ==
             "gh release create 2026.10.3 --repo example/portfolixir --verify-tag " <>
               "--title 2026.10.3 --generate-notes --notes-start-tag 2026.10.2 " <>
               "--notes API contract version 7 (`GET /api/v1/contract`, `portfolixir.contract.get`)."

    assert [^view] = release_step(release, dir, before)

    # When each step runs, and which version the last two are handed.
    assert tag["if"] == "steps.head.outputs.current == 'true' && steps.version.outputs.next != ''"
    assert tag["env"]["VERSION"] == "${{ steps.version.outputs.next }}"
    assert release["if"] == "steps.head.outputs.current == 'true'"

    assert release["env"]["VERSION"] ==
             "${{ steps.version.outputs.next || steps.version.outputs.skip }}"
  end

  # User story (security review 2026-10-12, H66; Sprint 17 plan D-11):
  # As a self-hosted operator pinning or rolling back to a release,
  # I want the documents to say what a release is: a merged point, cut on the
  # push to `main` while CI runs on the same commit, not after it,
  # so that I check the commit's CI run before I rely on it instead of
  # trusting a label no gate stands behind, and the owner finds the fallback.
  test "the documents call a release what the workflow makes it" do
    for {path, says, never} <- [
          {"docs/home-deployment.md",
           ["a merged point", "check that the CI run on its commit passed"], ~r/known.good/i},
          {"docs/de/home-deployment.md",
           ["ein gemergter Stand", "prüfe, ob der CI-Lauf auf seinem Commit grün war"],
           ~r/bekannt gute/i},
          {"docs/development/sprint-workflow.md",
           [
             "`YYYY.M.N`",
             "Sprint 17 plan D-11",
             "the owner's fallback",
             "an annotated tag the owner creates by hand"
           ], nil},
          {"docs/decisions/0026-epic-batch-workflow.md",
           ["Amendment: calendar versions made by the Release workflow"], nil}
        ] do
      text = Portfolixir.DocsHandbook.text!(path)
      assert Enum.reject(says, &String.contains?(text, &1)) == [], path
      if never, do: refute(text =~ never, path)
    end
  end

  # User story (E25 S8, F55 -- #893):
  # As a maintainer relying on applied migrations being immutable,
  # I want the migration gate to see every way an existing migration file can
  # change,
  # so that renaming a migration while editing it -- which git reports as a
  # rename, neither a modification nor a deletion -- cannot carry an edited
  # migration past the gate.
  #
  # Acceptance criteria:
  # - The gate compares with the pull request's base commit, an immutable SHA
  #   handed over through the environment.
  # - A new migration passes; an edit, a deletion, a rename, a rename with an
  #   edit, a mode change and a type change of an existing one do not.
  test "the migration gate permits a new migration and no change to an existing one" do
    step =
      "ci.yml"
      |> Workflows.jobs()
      |> Map.fetch!("migration-immutability")
      |> Workflows.step!("Reject any change to an existing migration")

    assert step["env"] == %{"BASE_SHA" => "${{ github.event.pull_request.base.sha }}"}

    existing = "priv/repo/migrations/20260101000000_create_widgets.exs"
    renamed = "priv/repo/migrations/20260101000000_make_widgets.exs"
    edited = String.replace(@migration, ":integer", ":bigint")

    dir = ScratchGit.repository!(%{existing => @migration})
    base = dir |> ScratchGit.git!(["rev-parse", "HEAD"]) |> String.trim()
    file = Path.join(dir, existing)

    for {change, make, status} <- [
          {"a new migration",
           fn -> File.write!(Path.join(dir, "#{renamed}.new.exs"), @migration) end, 0},
          {"an edit", fn -> File.write!(file, edited) end, 1},
          {"a deletion", fn -> File.rm!(file) end, 1},
          {"a rename", fn -> File.rename!(file, Path.join(dir, renamed)) end, 1},
          {"a rename with an edit",
           fn ->
             File.rm!(file)
             File.write!(Path.join(dir, renamed), edited)
           end, 1},
          {"a mode change", fn -> File.chmod!(file, 0o755) end, 1},
          {"a type change",
           fn ->
             File.rm!(file)
             File.ln_s!("elsewhere.exs", file)
           end, 1}
        ] do
      ScratchGit.git!(dir, ["reset", "--quiet", "--hard", base])
      make.()
      ScratchGit.commit!(dir)

      {output, ended} = Workflows.run(step, dir, [{"BASE_SHA", base} | ScratchGit.env()])
      assert ended == status, "#{change}: #{output}"

      # Refused by the gate itself, naming the file, not by a script error.
      if status == 1 do
        assert output =~ "Applied migrations are immutable", change
        assert output =~ existing, change
      end
    end
  end

  # User story (Sprint 20, D-3 as noted on 2026-10-08; #1189):
  # As the owner who signs off the build route,
  # I want CI to build the Compose deployment on every change to what the
  # images ship, and on no other,
  # so that the build is proven whenever it can have changed, and a change to
  # the documents does not wait for it.
  #
  # Acceptance criteria:
  # - The build runs when a change touches a path release.yml cuts a release
  #   for (the build contexts' .dockerignore files among them) or ci.yml, and
  #   whenever there is no commit to compare with.
  # - Every later step of the job waits for that answer.
  test "the Compose smoke test builds when the change touches what the images ship", %{dir: dir} do
    job = Workflows.jobs("ci.yml")["compose-smoke"]
    filter = Workflows.step!(job, "Decide whether the change touches the build")
    shipped = Workflows.all()[".github/workflows/release.yml"]["on"]["push"]["paths"]

    pathspecs =
      ~r/':\(glob\)([^']+)'/
      |> Regex.scan(filter["run"], capture: :all_but_first)
      |> List.flatten()

    assert pathspecs == shipped ++ [".github/workflows/ci.yml"]

    assert [_checkout, _filter | later] = job["steps"]

    for step <- later do
      assert step["if"] =~ ~r/^(?:\w+\(\) && )?steps\.changes\.outputs\.build == 'true'$/,
             "#{step["name"]} runs without the filter's answer"
    end

    repository = ScratchGit.repository!(%{"README.md" => "synthetic\n"})
    output = Path.join(dir, "github-output")

    build = fn env ->
      File.rm_rf!(output)
      env = Map.merge(%{"EVENT" => "push", "BASE_SHA" => "", "BEFORE" => ""}, env)
      env = [{"GITHUB_OUTPUT", output} | Map.to_list(env)] ++ ScratchGit.env()
      assert {_log, 0} = Workflows.run(filter, repository, env)
      File.read!(output)
    end

    for {path, touches} <- [
          {"lib/portfolixir/widget.ex", true},
          {"priv/static/widget.svg", true},
          {"config/widget.exs", true},
          {"mix.exs", true},
          {"mix.lock", true},
          {"mcp-server/src/widget.ts", true},
          {"docker-compose.yml", true},
          {".dockerignore", true},
          {"mcp-server/.dockerignore", true},
          {".github/workflows/ci.yml", true},
          {"docs/widget.md", false},
          {"test/portfolixir/widget_test.exs", false},
          {"mcp-server/test/widget.test.ts", false},
          {"docker-compose.dev.yml", false},
          {"_bmad-output/widget.md", false},
          {".github/workflows/release.yml", false}
        ] do
      base = repository |> ScratchGit.git!(["rev-parse", "HEAD"]) |> String.trim()
      ScratchGit.commit!(repository, %{path => "synthetic change\n"})

      pull_request = %{"EVENT" => "pull_request", "BASE_SHA" => base}
      assert build.(pull_request) == "build=#{touches}\n", path

      if path in ["mix.lock", "docs/widget.md"] do
        assert build.(%{"BEFORE" => base}) == "build=#{touches}\n", "a push of #{path}"
      end
    end

    # A branch pushed for the first time: no commit before it.
    assert build.(%{"BEFORE" => String.duplicate("0", 40)}) == "build=true\n"
  end

  # User story (Sprint 20, D-3 as noted on 2026-10-08; #1218):
  # As the owner who signs off the build route,
  # I want CI to start the Compose deployment on secrets it generates and to
  # read the page, the API and the companion,
  # so that my own run is only my instance's upgrade.
  #
  # Acceptance criteria:
  # - Its .env holds a secret for every variable docker-compose.yml requires
  #   (`${VAR:?…}`) and no other, for nobody else to read, each masked in the
  #   log before a step could print it.
  # - The runner's Docker daemon pulls Docker Hub images through Google's
  #   mirror, its other settings kept: a mirror that is not set up shows
  #   nowhere, because the daemon then asks Docker Hub.
  # - The wait for the app's health and the companion's listener ends.
  # - The page, the API and the companion have to answer with what only the
  #   app writes. A token reaches curl on its standard input, never on its
  #   command line.
  # - The stack is taken down with its volumes, and the secrets go.
  test "the Compose smoke test starts on secrets of its own", %{dir: dir} do
    printed = smoke!("Write a .env of generated secrets", dir).printed
    lines = dir |> Path.join(".env") |> File.read!() |> String.split("\n", trim: true)

    assert {["PORTFOLIXIR_BACKGROUND_FETCH=off"], secrets} =
             Enum.split_with(lines, &(&1 =~ "=off"))

    secrets = Map.new(secrets, &(&1 |> String.split("=", parts: 2) |> List.to_tuple()))

    required = Regex.scan(~r/\$\{([A-Z0-9_]+):\?/, File.read!("docker-compose.yml"))

    assert secrets |> Map.keys() |> Enum.sort() ==
             required |> Enum.map(&List.last/1) |> Enum.uniq() |> Enum.sort()

    # In hex, because it stands in a URL.
    assert secrets["POSTGRES_PASSWORD"] =~ ~r/^[0-9a-f]{64}$/
    assert secrets |> Map.values() |> Enum.uniq() |> length() == map_size(secrets)

    for {name, secret} <- secrets do
      assert String.length(secret) == 64, name
      assert "::add-mask::#{secret}" in String.split(printed, "\n"), name
    end

    assert Bitwise.band(File.stat!(Path.join(dir, ".env")).mode, 0o777) == 0o600

    # The teardown takes the stack, its volumes and the secrets.
    assert smoke!("Tear the stack down", dir).calls == ["docker compose down -v"]
    refute File.exists?(Path.join(dir, ".env"))
    assert smoke!("Tear the stack down", dir).calls == []

    assert ["docker compose ps" <> _, "docker compose logs" <> _] =
             smoke!("Print the stack's state and logs", dir).calls
  end

  test "the Compose smoke test points the daemon at the mirror and keeps its settings",
       %{dir: dir} do
    config = Path.join(dir, "daemon.json")

    for {existing, mirrored} <- [
          {nil, %{"registry-mirrors" => ["https://mirror.gcr.io"]}},
          {~s({"log-driver": "local"}),
           %{"log-driver" => "local", "registry-mirrors" => ["https://mirror.gcr.io"]}}
        ] do
      if existing, do: File.write!(config, existing)

      ran =
        smoke!("Pull Docker Hub images through Google's mirror", dir,
          rewrite: {"/etc/docker/daemon.json", config}
        )

      assert ran.status == 0, ran.printed
      assert config |> File.read!() |> Jason.decode!() == mirrored
      assert "systemctl restart docker" in ran.calls
    end
  end

  test "the Compose smoke test waits for the app and the companion, and not for ever",
       %{dir: dir} do
    listening = {"compose logs mcp", "MCP server listening on 0.0.0.0:4001"}

    for {state, answers, status} <- [
          {"both up", [{"docker inspect", "healthy"}, listening], 0},
          {"the app starting", [{"docker inspect", "starting"}, listening], 1},
          {"the companion silent", [{"docker inspect", "healthy"}], 1}
        ] do
      ran =
        smoke!("Wait for the app's health and the companion's listener", dir,
          docker: answers,
          rewrite: {"SECONDS + 300", "SECONDS + 0"}
        )

      assert ran.status == status, "#{state}: #{ran.printed}"
    end
  end

  test "the Compose smoke test reads the page, the API and the companion", %{dir: dir} do
    File.write!(Path.join(dir, ".env"), """
    PORTFOLIXIR_API_TOKEN=synthetic-api-token
    PORTFOLIXIR_MCP_TOKEN=synthetic/mcp+token=
    """)

    api = "An API read answers with the generated token"
    companion = "The companion answers a tool call through the app"
    contract = ~s({"data":{"contract_note":"synthetic"}})

    for {step, url, answer, status} <- [
          {"The page answers", "http://127.0.0.1:4000/", "<title>Portfolixir</title>", 0},
          {"The page answers", "http://127.0.0.1:4000/", "<title>Something else</title>", 1},
          {api, "http://127.0.0.1:4000/api/v1/contract", contract, 0},
          {api, "http://127.0.0.1:4000/api/v1/contract", ~s({"errors":{}}), 1},
          {companion, "http://127.0.0.1:4001/mcp", ~s({"result":{"contract_note":"synthetic"}}),
           0},
          {companion, "http://127.0.0.1:4001/mcp", ~s({"result":{}}), 1},
          {companion, "http://127.0.0.1:4001/mcp",
           ~s({"result":{"contract_note":"synthetic","isError":true}}), 1}
        ] do
      ran = smoke!(step, dir, curl: answer)
      assert ran.status == status, "#{step} on #{answer}: #{ran.printed}"
      assert [call] = ran.calls
      assert String.ends_with?(call, " " <> url), call

      # The token on standard input, and nowhere in the call.
      token = %{api => "synthetic-api-token", companion => "synthetic/mcp+token="}[step]
      assert ran.stdin == if(token, do: "Authorization: Bearer #{token}\n", else: "")
      refute call =~ "synthetic", call
      if step == companion, do: assert(call =~ ~s("name":"portfolixir.contract.get"))
    end
  end

  # User story (security review 2026-11, N-78):
  # As the owner who counts on the server-side authorship check where a local
  # hook was skipped,
  # I want the check to read every commit of the event, whatever the event,
  # so that a commit by another identity ends the run red.
  #
  # Acceptance criteria:
  # - The workflow's own step passes a push, a branch's first push and a pull
  #   request of accountable commits, and fails each on another identity.
  # - scripts/test_check_commit_authorship.py, which the pre-commit job runs,
  #   holds that the script refuses a range it cannot read or that is empty.
  test "the commit-authorship step reads every commit of the event" do
    step =
      "commit-authorship.yml"
      |> Workflows.jobs()
      |> Map.fetch!("human-accountability")
      |> Workflows.step!("Verify every commit is authored by an accountable human")

    for {email, status, says} <- [
          {"author@example.invalid", 0, "commit-authorship: OK"},
          {"other@example.invalid", 1, "synthetic: author is not an accountable human"}
        ] do
      dir =
        ScratchGit.repository!(%{
          "scripts/check-commit-authorship.sh" =>
            File.read!("scripts/check-commit-authorship.sh"),
          ".github/commit-authorship-allowlist.txt" => "author@example.invalid\n"
        })

      base = dir |> ScratchGit.git!(["rev-parse", "HEAD"]) |> String.trim()
      identity = [{"GIT_AUTHOR_EMAIL", email}, {"GIT_COMMITTER_EMAIL", email}]
      head = ScratchGit.commit!(dir, %{"widget.txt" => "synthetic\n"}, identity)

      for {event, commits} <- [
            {"push", %{"PUSH_BEFORE_SHA" => base}},
            {"push", %{"PUSH_BEFORE_SHA" => String.duplicate("0", 40)}},
            {"pull_request", %{"PR_BASE_SHA" => base, "PR_HEAD_SHA" => head}}
          ] do
        env =
          %{"PUSH_BEFORE_SHA" => "", "PR_BASE_SHA" => "", "PR_HEAD_SHA" => ""}
          |> Map.merge(commits)
          |> Map.merge(%{"GITHUB_EVENT_NAME" => event, "GITHUB_SHA" => head})

        {log, ended} = Workflows.run(step, dir, Map.to_list(env) ++ ScratchGit.env())
        assert ended == status, "#{event} by #{email}, #{inspect(commits)}:\n#{log}"
        assert log =~ says, log
        assert log =~ "commit-authorship: OK" == (status == 0), log
      end
    end
  end

  # -- running the steps ------------------------------------------------------

  defp calendar_step!(name),
    do:
      "release.yml" |> Workflows.jobs() |> Map.fetch!("calendar-release") |> Workflows.step!(name)

  # The calls to gh that a step of the release workflow makes for the commit
  # `head`, gh and date answering as told. What the step prints and what it
  # hands on lie in `dir`.
  defp release_step(step, dir, gh, opts \\ []) do
    log = Path.join(dir, "calls.log")
    for file <- [log, Path.join(dir, "github-output")], do: File.write!(file, "")
    stubs = %{"gh" => gh, "date" => opts[:date] || []}

    {printed, status} =
      Workflows.run(step, opts[:cwd] || dir, [
        {"PATH", StubCommands.path!(dir, answering(stubs))},
        {"STUB_LOG", log},
        {"GITHUB_OUTPUT", Path.join(dir, "github-output")},
        {"GITHUB_REPOSITORY", "example/portfolixir"},
        {"GITHUB_SHA", "head"},
        {"GITHUB_REF_NAME", "2026.10.3"},
        {"VERSION", "2026.10.3"},
        {"CONTRACT", "7"}
      ])

    assert status == 0, printed
    File.write!(Path.join(dir, "printed"), printed)
    Enum.filter(StubCommands.calls(log), &String.starts_with?(&1, "gh "))
  end

  defp outputs(dir), do: File.read!(Path.join(dir, "github-output"))

  # Runs a step of the compose-smoke job in `dir`: docker answers as told, curl
  # with one answer, and sudo runs what it is given as this user. `rewrite`
  # puts a path or a figure of the test's own into the script.
  defp smoke!(name, dir, opts \\ []) do
    step = Workflows.step!(Workflows.jobs("ci.yml")["compose-smoke"], name)
    {from, to} = opts[:rewrite] || {"", ""}
    assert step["run"] =~ from
    step = Map.update!(step, "run", &String.replace(&1, from, to, global: from != ""))

    log = Path.join(dir, "calls.log")
    stdin = Path.join(dir, "stdin")
    for file <- [log, stdin], do: File.write!(file, "")

    curl = ~S"""
    echo "curl $*" >>"$STUB_LOG"
    case " $* " in *" -H @- "*) cat >"$STUB_STDIN" ;; esac
    printf '%s' "$STUB_ANSWER"
    """

    stubs =
      %{"docker" => opts[:docker] || [], "systemctl" => []}
      |> answering()
      |> Map.merge(%{"curl" => curl, "sudo" => ~s(exec "$@"\n), "sleep" => ""})

    {printed, status} =
      Workflows.run(step, dir, [
        {"PATH", StubCommands.path!(dir, stubs)},
        {"STUB_LOG", log},
        {"STUB_STDIN", stdin},
        {"STUB_ANSWER", opts[:curl]}
      ])

    %{printed: printed, status: status, calls: StubCommands.calls(log), stdin: File.read!(stdin)}
  end

  defp answering(stubs),
    do: Map.new(stubs, fn {name, rows} -> {name, StubCommands.answers(rows)} end)
end
