defmodule Portfolixir.CIGateOrderTest do
  # The CI workflow parsed and run through a model of GitHub Actions' status
  # rules: a step without a status function in its `if:` runs only while no
  # earlier step of its job failed (an implicit `success() &&`); `always()`
  # and `!cancelled()` run regardless; `failure()` runs only after a failure;
  # `continue-on-error: true` on a step keeps the job green, and on a job
  # keeps the run green; a job runs only when every job it `needs:`
  # succeeded. Non-status operands (`steps.x.outputs.y == 'true'`,
  # `github.event_name == ...`) are taken as true, the worst case for the
  # claim being tested. The model does not read a script's shell: that a
  # gate's step is its command and nothing else, in a job without a condition,
  # is ci_test's "every gate is the whole of a step that can fail the run".
  use ExUnit.Case, async: true

  defp workflow_path, do: ".github/workflows/ci.yml"

  # Red with nobody pushing: they read a live advisory or retirement feed.
  # Each is named in full, so that a probe fails one step and no other.
  @live_feed_audits [
    "mix hex.audit",
    "mix deps.audit",
    "npm audit --audit-level=high --prefix mcp-server",
    "npm audit --audit-level=high --prefix test/browser"
  ]

  # Red only for something a change did.
  @deterministic_gates [
    "mix credo --strict",
    "mix sobelow --skip --exit --no-config",
    "mix dialyzer --format short",
    "npm test --prefix mcp-server",
    "npm run build --prefix mcp-server",
    "bundle exec jekyll build -s docs -d _site",
    "python3 scripts/check_docs_links.py _site",
    "node test/docs_site/walk.js _site"
  ]

  # The model checked against this workflow's own `if: always()`,
  # `if: failure()` and `needs:` before it is trusted: with the command of the
  # first column red, a job or one of its steps ends as the last says.
  test "a red step skips the later default steps and the jobs that need its job" do
    wf = workflow()

    for {red, part, outcome} <- [
          {"mix coveralls.json", "test", :failure},
          {"mix coveralls.json", "test / Upload test output artifact", :ran},
          {"mix coveralls.json", "test / Upload coverage to Codecov", :skipped},
          {"docker compose up --build -d", "compose-smoke", :failure},
          {"docker compose up --build -d", "compose-smoke / Print the stack's state and logs",
           :ran},
          {"docker compose up --build -d", "compose-smoke / Tear the stack down", :ran},
          {"docker compose up --build -d", "compose-smoke / The page answers", :skipped},
          {"pre-commit run --all-files", "pre-commit", :failure},
          {"pre-commit run --all-files", "quality", :skipped},
          {"pre-commit run --all-files", "test", :skipped}
        ] do
      ended = wf |> simulate(red) |> outcomes()
      assert ended[part] == outcome, "#{red} red: #{part} is #{inspect(ended[part])}"
    end
  end

  # User story (security review 2026-10-12, H63):
  # As the owner whose merge rests on green gates instead of a read of the code,
  # I want a new advisory or retirement in a live feed to turn one check red
  # while every deterministic gate keeps running,
  # so that Credo, Sobelow, Dialyzer and the companion's tests and build still
  # judge every change while the feed is red.
  #
  # Acceptance criteria:
  # - With any one live-feed audit (`mix hex.audit`, `mix deps.audit`, the
  #   companion's `npm audit`, the browser tests' `npm audit`) red, every
  #   deterministic gate and every other audit still runs.
  # - The red audit still fails the run: no `continue-on-error`, on its
  #   step or on its job (N-79).
  test "with any one live-feed audit red, every gate and every other audit still runs" do
    wf = workflow()

    silent =
      for audit <- @live_feed_audits,
          jobs = simulate(wf, audit),
          ran = ran_scripts(jobs),
          command <- @deterministic_gates ++ (@live_feed_audits -- [audit]),
          not Enum.any?(ran, &String.contains?(&1, command)),
          do: "#{audit} red: #{command} does not run"

    assert silent == []

    for audit <- @live_feed_audits do
      results = for {_name, job} <- simulate(wf, audit), do: job.result
      assert :failure in results, "#{audit} red does not fail the run, or no step runs it"
    end
  end

  # --- the model --------------------------------------------------------------

  defp workflow, do: YamlElixir.read_from_file!(workflow_path())

  defp ran_scripts(jobs) do
    for {_name, job} <- jobs, {_step_name, script} <- job.ran, is_binary(script), do: script
  end

  # How each job (`"test"`) and each named step (`"test / The step"`) ended.
  defp outcomes(jobs) do
    for {name, job} <- jobs,
        entry <- [{name, job.result} | step_outcomes(name, job)],
        into: %{} do
      entry
    end
  end

  defp step_outcomes(name, job) do
    ran = Enum.map(job.ran, &elem(&1, 0))

    for step <- job.steps,
        do: {"#{name} / #{step["name"]}", if(step["name"] in ran, do: :ran, else: :skipped)}
  end

  # Every job of the workflow under GitHub Actions' status rules, with every
  # step green except those whose run script contains `failing`.
  defp simulate(wf, failing) do
    jobs = wf["jobs"]
    Enum.reduce(Map.keys(jobs), %{}, &run_job(&1, jobs, failing, &2))
  end

  defp run_job(name, jobs, failing, acc) do
    if Map.has_key?(acc, name) do
      acc
    else
      job = jobs[name]
      steps = job["steps"] || []
      needs = List.wrap(job["needs"])
      acc = Enum.reduce(needs, acc, &run_job(&1, jobs, failing, &2))
      needs_failed? = not Enum.all?(needs, &(acc[&1].result == :success))

      if holds?(job["if"], needs_failed?) do
        {ran, failed?} = run_steps(steps, failing)
        # A job that may fail (`continue-on-error: true`) does not fail the
        # run, and the jobs that need it go on.
        result = if failed? and not continues?(job), do: :failure, else: :success
        Map.put(acc, name, %{steps: steps, ran: ran, result: result})
      else
        Map.put(acc, name, %{steps: steps, ran: [], result: :skipped})
      end
    end
  end

  defp run_steps(steps, failing) do
    {ran, failed?} =
      Enum.reduce(steps, {[], false}, fn step, {ran, failed?} ->
        if holds?(step["if"], failed?) do
          script = step["run"]
          fails? = is_binary(script) and String.contains?(script, failing)
          {[{step["name"], script} | ran], failed? or (fails? and not continues?(step))}
        else
          {ran, failed?}
        end
      end)

    {Enum.reverse(ran), failed?}
  end

  # `continue-on-error`, on a step or on a job. Anything but an absent key or
  # a plain `false` counts: an expression is taken as true, the worst case.
  defp continues?(step_or_job), do: step_or_job["continue-on-error"] not in [nil, false, "false"]

  # An `if:` without a status function is `success() && (...)`.
  defp holds?(nil, failed?), do: not failed?
  defp holds?(expr, failed?) when is_boolean(expr), do: expr and not failed?

  defp holds?(expr, failed?) do
    e = expr |> to_string() |> String.replace(["${{", "}}", " "], "")

    cond do
      String.contains?(e, "always()") -> true
      String.contains?(e, "!cancelled()") -> true
      String.contains?(e, "cancelled()") -> false
      String.contains?(e, "failure()") -> failed?
      true -> not failed?
    end
  end
end
