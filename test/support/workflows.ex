defmodule Portfolixir.Workflows do
  @moduledoc """
  The workflows under `.github/workflows`, read as the runner reads them: as
  YAML, so how a key is quoted or spaced makes no difference to a test, and a
  step's script run by `bash -e`.
  """

  @doc "Every workflow, by its path."
  @spec all() :: %{Path.t() => map()}
  def all do
    Map.new(
      Path.wildcard(".github/workflows/*.{yml,yaml}"),
      &{&1, YamlElixir.read_from_file!(&1)}
    )
  end

  @doc "The jobs of `.github/workflows/<file>`, by name."
  @spec jobs(String.t()) :: %{String.t() => map()}
  def jobs(file), do: YamlElixir.read_from_file!(".github/workflows/#{file}")["jobs"]

  @doc "The step of `job` called `name`."
  @spec step!(map(), String.t()) :: map()
  def step!(job, name) do
    case Enum.filter(job["steps"], &(&1["name"] == name)) do
      [step] -> step
      steps -> raise ArgumentError, "the job holds #{length(steps)} steps called #{name}"
    end
  end

  @doc """
  What the script of `step` prints and its exit status, run in the folder `dir`
  with `env`: the step's own `env:` is the caller's to give, as its values are
  the runner's.
  """
  @spec run(map(), Path.t(), [{String.t(), String.t() | nil}]) :: {String.t(), non_neg_integer()}
  def run(step, dir, env) do
    System.cmd("bash", ["-e", "-c", step["run"]], cd: dir, env: env, stderr_to_stdout: true)
  end
end
