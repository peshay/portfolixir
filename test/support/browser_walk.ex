defmodule PortfolixirWeb.BrowserWalk do
  @moduledoc """
  Serves the app to a real browser and runs the Node script that drives it,
  for the walks of `test/browser` (`async: false`, tagged `:browser`).
  """

  import ExUnit.Assertions
  import ExUnit.Callbacks, only: [on_exit: 1]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.DataCase
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias PortfolixirWeb.PreferenceCookieHelpers
  alias PortfolixirWeb.TestListener

  @doc """
  Starts the app on a free loopback port for this test and answers its base
  URL, on "localhost", the endpoint's configured host, so the LiveView
  socket's origin check passes.
  """
  @spec serve!() :: String.t()
  def serve! do
    server =
      TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    "http://localhost:#{port}"
  end

  @doc """
  Replaces `owner`, the case's `:sandbox_owner`, with one that may hold the
  shared connection for `ownership_timeout` milliseconds: a seed and a walk
  take longer than the sandbox's two minutes.
  """
  @spec hold_sandbox!(pid(), pos_integer()) :: :ok
  def hold_sandbox!(owner, ownership_timeout) do
    DataCase.stop_sandbox(owner)

    long_owner =
      Sandbox.start_owner!(Portfolixir.Repo, shared: true, ownership_timeout: ownership_timeout)

    on_exit(fn -> DataCase.stop_sandbox(long_owner) end)
  end

  @doc """
  Keeps every figure derived from the books in memory from here on, as a
  running instance does; the tests' configuration computes each one anew for
  every page that shows it. For a walk whose books stand still, called once
  they are seeded.
  """
  @spec keep_derived!() :: :ok
  def keep_derived! do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
  end

  @doc """
  The value of the language cookie for each language, signed as the app signs
  it, for the script to set in the browser.
  """
  @spec locales() :: %{String.t() => String.t()}
  def locales do
    Map.new(["en", "de"], fn locale ->
      {locale,
       "portfolixir_locale"
       |> PreferenceCookieHelpers.cookie_pair(locale)
       |> String.split("=", parts: 2)
       |> List.last()}
    end)
  end

  @doc """
  Runs `script` with Node and answers the JSON on the last line it prints.
  `args` is a map, handed over as one JSON argument, or a list of arguments.
  Fails with everything the script printed when it exits with an error or its
  last line is no JSON.
  """
  @spec run!(Path.t(), map() | [String.t()]) :: term()
  def run!(script, args) when is_map(args), do: run!(script, [Jason.encode!(args)])

  def run!(script, args) when is_list(args) do
    {output, status} = System.cmd("node", [script | args], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    case output |> String.split("\n", trim: true) |> List.last("") |> Jason.decode() do
      {:ok, result} -> result
      {:error, _reason} -> flunk("the browser run printed no result:\n" <> output)
    end
  end

  @doc """
  Asserts that nothing measured for `question` is wrong, and that something was
  measured: `found` is what a walk prints, its findings by question and under
  `"rows"` how many rows each question asked. How many is no rule, as a new tab
  or page adds one; a row that must not go is asked for by its name in the walk.
  """
  @spec assert_answers(map(), String.t()) :: :ok
  def assert_answers(found, question) do
    assert found[question] == []
    assert found["rows"][question] > 0, "the walk measured nothing for „#{question}“"
    :ok
  end
end
