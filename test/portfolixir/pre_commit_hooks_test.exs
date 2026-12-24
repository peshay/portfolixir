defmodule Portfolixir.PreCommitHooksTest do
  # The pre-commit hooks and what they run on: .pre-commit-config.yaml, the
  # hashed requirements file and CI's install of it. Reads repository files
  # only.
  use ExUnit.Case, async: true

  alias Portfolixir.Workflows

  # Languages for which pre-commit builds no environment: the hook runs what
  # is already on PATH or in the repository. (pre-commit 4.3 renamed system
  # and script to unsupported and unsupported_script; both spellings count.)
  @installs_nothing ~w(system unsupported script unsupported_script pygrep fail)

  # pre-commit and what it runs on; then what the hygiene hooks run on: the
  # package pre-commit-hooks, and ruamel.yaml, which its check-yaml parses
  # with (its setup.cfg install_requires `ruamel.yaml>=0.15`).
  @runs_the_hooks ~w(pre-commit virtualenv pyyaml identify cfgv nodeenv) ++
                    ~w(pre-commit-hooks ruamel.yaml)

  # The gates that read the whole repository, by the hook that runs each, with
  # its entry. No other job of CI runs these scripts. Beside its name such a
  # hook states what `terms/1` lists and nothing else.
  @whole_repository_gates %{
    "check-invisible-unicode" => "python3 scripts/check_invisible_unicode.py",
    "no-symlinks" => "python3 -B scripts/check_no_symlinks.py",
    "scripts-self-tests" =>
      ~s(python3 -B -m unittest discover --start-directory scripts --pattern "test_*.py")
  }

  defp terms(entry) do
    %{
      "entry" => entry,
      "language" => "system",
      "pass_filenames" => false,
      "always_run" => true
    }
  end

  defp config, do: YamlElixir.read_from_file!(".pre-commit-config.yaml")

  # User story (security review 2026-10-12, H65; E25 S8, F60):
  # As the maintainer, and an agent, whose machines and CI run the pre-commit
  # hooks,
  # I want every hook to run code this repository pins by version and sha256,
  # with no hook environment built from the package index,
  # so that a new upload to the index cannot change what a hook runs without
  # a commit here.
  #
  # Acceptance criteria:
  # - Every hook is local, with a language that installs nothing (system,
  #   script, pygrep, fail); no remote hook repository and no
  #   additional_dependencies remain.
  # - pre-commit, its dependencies and the packages the hygiene hooks run on
  #   are pinned by version and sha256 in the requirements file CI installs
  #   with --require-hashes, wheels only.
  # - CI restores no hook environment from a cache.
  test "no hook builds its environment from the package index" do
    repos = config()["repos"]

    # A remote hook repository takes its language from its own manifest
    # (pre-commit-hooks: python), so pre-commit runs `pip install .` for it in
    # a fresh virtualenv and resolves its dependencies unpinned.
    remote = for %{"repo" => repo} <- repos, repo not in ["local", "meta"], do: repo
    assert remote == [], "remote hook repositories: #{inspect(remote)}"

    hooks = for %{"repo" => "local", "hooks" => hooks} <- repos, hook <- hooks, do: hook
    assert hooks != []

    for hook <- hooks do
      assert hook["language"] in @installs_nothing,
             "#{hook["id"]}: language #{inspect(hook["language"])} builds an environment"

      refute Map.has_key?(hook, "additional_dependencies"),
             "#{hook["id"]}: additional_dependencies are installed without hashes"
    end
  end

  test "what runs the hooks installs in CI by version and sha256, wheels only" do
    # Every line of the file, continuations joined: the option --require-hashes
    # refuses a distribution pre-commit pulls in and the file does not name.
    requirements =
      ".github/pre-commit/requirements.txt"
      |> File.read!()
      |> String.replace("\\\n", " ")
      |> String.split("\n")
      |> Enum.map(&(&1 |> String.split() |> Enum.join(" ")))
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))

    pinned =
      for requirement <- requirements do
        assert [_, name] =
                 Regex.run(
                   ~r/^([A-Za-z0-9._-]+)==\S+(?: --hash=sha256:[0-9a-f]{64})+$/,
                   requirement
                 ),
               "not pinned by version and sha256: #{requirement}"

        canonical(name)
      end

    assert Enum.map(@runs_the_hooks, &canonical/1) -- pinned == []

    install = Workflows.step!(Workflows.jobs("ci.yml")["pre-commit"], "Install pre-commit")

    assert String.trim(install["run"]) ==
             "python3 -m pip install --require-hashes --only-binary :all: -r .github/pre-commit/requirements.txt"
  end

  test "CI restores no pre-commit hook environment from a cache" do
    # The only cache in the workflows is dialyzer's PLT; pre-commit's own cache
    # (~/.cache/pre-commit, where hook environments live) is not restored,
    # so nothing a cache holds runs as a hook.
    steps =
      for {_path, workflow} <- Workflows.all(),
          {job, spec} <- workflow["jobs"],
          step <- spec["steps"],
          do: {job, step}

    cached =
      for {job, %{"uses" => "actions/cache" <> _} = step} <- steps,
          do: {job, step["with"]["path"]}

    assert cached == [{"quality", "priv/plts"}]

    # setup-python and setup-node cache too when they are told to.
    for {job, step} <- steps, do: refute(Map.has_key?(step["with"] || %{}, "cache"), job)
    refute File.read!(".github/workflows/ci.yml") =~ "PRE_COMMIT_HOME"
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
  test "the documented local install goes into a virtual environment outside the checkout" do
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

  # User story:
  # As the owner whose merge rests on green gates instead of a read of the code,
  # I want each gate that reads the whole repository run on every commit and in
  # CI, over everything and on the terms stated here,
  # so that hidden text, a tracked symlink or a broken gate script never
  # arrives unread.
  #
  # Acceptance criteria:
  # - .pre-commit-config.yaml, read as a YAML parser reads it, names each of
  #   these gates once, as a local hook with its exact entry, always run and
  #   given no file names. No stage, file pattern, exclusion or argument
  #   stands beside them.
  # - `default_stages`, which holds for a hook without stages, names the
  #   commit when it is set: `pre-commit run --all-files` runs that stage.
  # - The scripts the gates run have unit tests of their own, which the hook
  #   `scripts-self-tests` finds.
  test "each gate that reads the whole repository runs once, always, and over everything" do
    assert gate_problems(config()) == []
  end

  test "a gate that is missing, narrowed or run at another stage is found" do
    hooks =
      for {id, entry} <- @whole_repository_gates,
          do: Map.merge(terms(entry), %{"id" => id, "name" => "A gate"})

    config = %{"repos" => [%{"repo" => "local", "hooks" => hooks}]}
    assert gate_problems(config) == []

    for id <- Map.keys(@whole_repository_gates),
        hook = &update_hook(config, id, &1),
        {name, changed} <- [
          {"no hook", update_hooks(config, &Enum.reject(&1, fn h -> h["id"] == id end))},
          {"another hook under its id", update_hooks(config, &[%{"id" => id} | &1])},
          {"on demand only", hook.(&Map.put(&1, "stages", ["manual"]))},
          {"every hook on demand only", Map.put(config, "default_stages", ["manual"])},
          {"some files", hook.(&Map.put(&1, "files", "^lib/"))},
          {"a folder left out", hook.(&Map.put(&1, "exclude", "^docs/"))},
          {"a file type", hook.(&Map.put(&1, "types", ["python"]))},
          {"an argument", hook.(&Map.put(&1, "args", ["README.md"]))},
          {"an entry with a file",
           hook.(&Map.update!(&1, "entry", fn e -> e <> " README.md" end))},
          {"another entry", hook.(&Map.put(&1, "entry", "true"))},
          {"only the files of a commit", hook.(&Map.delete(&1, "pass_filenames"))},
          {"only when a file matches", hook.(&Map.delete(&1, "always_run"))},
          {"a pattern instead of a command", hook.(&Map.put(&1, "language", "pygrep"))},
          {"another repository's hook",
           put_in(config, ["repos", Access.all(), "repo"], "https://example.invalid/hooks")}
        ] do
      assert [_ | _] = gate_problems(changed), "#{id}: #{name}"
    end

    for {name, changed} <- [
          {"another name", update_hook(config, "no-symlinks", &Map.put(&1, "name", "Links"))},
          {"stages with the commit's",
           Map.put(config, "default_stages", ["pre-commit", "pre-push"])},
          {"a hook more", update_hooks(config, &[%{"id" => "another"} | &1])}
        ] do
      assert gate_problems(changed) == [], name
    end
  end

  test "each script those gates run has unit tests of its own" do
    scripts =
      for {_id, entry} <- @whole_repository_gates,
          [script] <- Regex.scan(~r{scripts/\K\w+\.py}, entry),
          do: script

    assert Enum.sort(scripts) == ["check_invisible_unicode.py", "check_no_symlinks.py"]

    for script <- scripts do
      assert File.exists?("scripts/test_#{script}"), "scripts/#{script} has no unit tests"
    end
  end

  # What in the parsed configuration keeps one of the gates from running, or
  # from reading everything. `fail_fast` and a file pattern for all hooks are
  # no such thing: a run cut short has failed, and a hook that always runs
  # and is given no names reads no pattern.
  defp gate_problems(config) do
    hooks = for repo <- config["repos"], hook <- repo["hooks"], do: {repo["repo"], hook}

    gates =
      for {id, entry} <- @whole_repository_gates,
          stated = for({repo, %{"id" => ^id} = hook} <- hooks, do: {repo, hook}),
          problem = gate_problem(stated, terms(entry)),
          do: "#{id}: #{problem}"

    stages = Map.get(config, "default_stages", ["pre-commit"])

    if "pre-commit" in stages,
      do: gates,
      else: ["default_stages leaves out the commit: #{inspect(stages)}" | gates]
  end

  defp gate_problem([{"local", hook}], terms) do
    stated = Map.drop(hook, ["id", "name"])
    if stated != terms, do: "states #{inspect(stated)}, not #{inspect(terms)}"
  end

  defp gate_problem(stated, _terms), do: "is no single local hook: #{inspect(stated)}"

  defp update_hooks(config, change),
    do: update_in(config, ["repos", Access.at(0), "hooks"], change)

  defp update_hook(config, id, change) do
    update_hooks(config, fn hooks ->
      Enum.map(hooks, &if(&1["id"] == id, do: change.(&1), else: &1))
    end)
  end

  # PEP 503: ruamel.yaml, ruamel_yaml and ruamel-yaml name one distribution.
  defp canonical(name), do: name |> String.downcase() |> String.replace(~r/[-_.]+/, "-")
end
