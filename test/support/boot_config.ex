defmodule Portfolixir.BootConfig do
  @moduledoc """
  The configuration a server boots with: `config/config.exs` with the file it
  imports for its environment, and `config/runtime.exs` merged over both, as
  the boot merges them. What a later line of the three sets over an earlier
  one is what is read.

  `source_run!/2` is a server run from source (`mix phx.server`,
  `MIX_ENV=dev`), `release!/1` a release.

  For a module with `async: false`: the environment, the Mix environment and
  the working directory are the whole VM's, set for the read and put back.
  """

  # What a release refuses to boot without, each a synthetic value its own
  # check accepts.
  @release_env %{
    "SECRET_KEY_BASE" => String.duplicate("k7Qm", 16),
    "PHX_HOST" => "portfolixir.example",
    "DATABASE_URL" =>
      "ecto://portfolixir:#{String.duplicate("d8Wq", 16)}@db.example/portfolixir_prod",
    "PORTFOLIXIR_API_TOKEN" => String.duplicate("t3Zx", 12)
  }

  @type env :: %{optional(String.t()) => String.t() | nil}

  @doc """
  The application's configuration of a server run from source, with the
  environment variables of `env` set (nil unsets one) and the others as the
  test run has them.

  It is read in `checkout`, where a server without `SECRET_KEY_BASE` keeps the
  signing key it generates: a fresh folder unless the caller names one. Give
  `SECRET_KEY_BASE` in `env` to have none generated.
  """
  @spec source_run!(env(), Path.t() | nil) :: keyword()
  def source_run!(env \\ %{}, checkout \\ nil)

  def source_run!(env, nil) do
    folder = Path.join(System.tmp_dir!(), "dev-checkout-#{System.unique_integer([:positive])}")
    File.mkdir_p!(folder)

    try do
      source_run!(env, folder)
    after
      File.rm_rf!(folder)
    end
  end

  def source_run!(env, checkout),
    do: read!(:dev, Map.put_new(env, "SECRET_KEY_BASE", nil), checkout)

  @doc """
  The application's configuration of a release, with the environment variables
  of `env` set (nil unsets one) over `release_env/0`, and the others as the
  test run has them. Raises what the release would refuse to boot with.
  """
  @spec release!(env()) :: keyword()
  def release!(env \\ %{}), do: read!(:prod, Map.merge(@release_env, env), ".")

  @doc "The variables `release!/1` sets by itself: what a release refuses to boot without."
  @spec release_env() :: %{String.t() => String.t()}
  def release_env, do: @release_env

  defp read!(mix_env, env, folder) do
    [build, runtime] = Enum.map(["config/config.exs", "config/runtime.exs"], &Path.expand/1)

    with_env(env, fn ->
      File.cd!(folder, fn ->
        build
        |> evaluate(mix_env)
        |> Config.Reader.merge(evaluate(runtime, mix_env))
        |> Keyword.fetch!(:portfolixir)
      end)
    end)
  end

  # config.exs imports the file its Mix environment names.
  defp evaluate(path, mix_env) do
    saved = Mix.env()
    Mix.env(mix_env)

    try do
      Config.Reader.read!(path, env: mix_env, target: :host)
    after
      Mix.env(saved)
    end
  end

  @doc "What `fun` returns with the environment variables of `env` set; nil unsets one."
  @spec with_env(env(), (-> result)) :: result when result: term()
  def with_env(env, fun) do
    saved = Map.new(env, fn {name, _value} -> {name, System.get_env(name)} end)

    try do
      put_env(env)
      fun.()
    after
      put_env(saved)
    end
  end

  defp put_env(env) do
    for {name, value} <- env do
      if value, do: System.put_env(name, value), else: System.delete_env(name)
    end
  end
end
