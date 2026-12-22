defmodule Portfolixir.DevBootConfig do
  @moduledoc """
  The configuration a server run from source boots with (`mix phx.server`,
  `MIX_ENV=dev`): `config/config.exs` with the `dev.exs` it imports, and
  `config/runtime.exs` merged over both, as the boot merges them.

  For a module with `async: false`: the environment, the Mix environment and
  the working directory are the whole VM's, set for the read and put back.
  """

  @doc """
  The application's configuration, with the environment variables of `env` set
  (nil unsets one) and the others as the test run has them.

  It is read in `checkout`, where a server without `SECRET_KEY_BASE` keeps the
  signing key it generates: a fresh folder unless the caller names one. Give
  `SECRET_KEY_BASE` in `env` to have none generated.
  """
  @spec read!(%{optional(String.t()) => String.t() | nil}, Path.t() | nil) :: keyword()
  def read!(env \\ %{}, checkout \\ nil)

  def read!(env, nil) do
    folder = Path.join(System.tmp_dir!(), "dev-checkout-#{System.unique_integer([:positive])}")
    File.mkdir_p!(folder)

    try do
      read!(env, folder)
    after
      File.rm_rf!(folder)
    end
  end

  def read!(env, checkout) do
    [build, runtime] = Enum.map(["config/config.exs", "config/runtime.exs"], &Path.expand/1)

    with_env(Map.put_new(env, "SECRET_KEY_BASE", nil), fn ->
      File.cd!(checkout, fn ->
        build
        |> evaluate()
        |> Config.Reader.merge(evaluate(runtime))
        |> Keyword.fetch!(:portfolixir)
      end)
    end)
  end

  # config.exs imports the file its Mix environment names.
  defp evaluate(path) do
    mix_env = Mix.env()
    Mix.env(:dev)

    try do
      Config.Reader.read!(path, env: :dev, target: :host)
    after
      Mix.env(mix_env)
    end
  end

  defp with_env(env, fun) do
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
