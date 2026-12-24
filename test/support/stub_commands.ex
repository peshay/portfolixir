defmodule Portfolixir.StubCommands do
  @moduledoc """
  Commands a script under test calls, replaced by stand-ins of the test's own:
  the script then starts no container, asks no host and changes nothing outside
  the test's folder.
  """

  @doc """
  Writes a stand-in for each of `commands` (name => the body of a shell script)
  into `dir` and answers the `PATH` on which they stand before the machine's own.
  """
  @spec path!(Path.t(), %{String.t() => String.t()}) :: String.t()
  def path!(dir, commands) do
    bin = Path.join(dir, "stub-commands")
    File.mkdir_p!(bin)

    for {name, body} <- commands do
      File.write!(Path.join(bin, name), "#!/bin/sh\n" <> body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    bin <> ":" <> System.get_env("PATH")
  end

  @doc """
  The body of a stand-in that adds its call to the file `STUB_LOG` names, one
  line each, and answers as the first of `rows` whose text the call holds:
  `{text, printed}` or `{text, exit_status}`. It prints nothing for any other
  call.
  """
  @spec answers([{String.t(), String.t() | non_neg_integer()}]) :: String.t()
  def answers(rows) do
    cases =
      Enum.map_join(rows, "\n", fn
        {text, status} when is_integer(status) -> "  *#{quoted(text)}*) exit #{status} ;;"
        {text, printed} -> "  *#{quoted(text)}*) printf '%s\\n' #{quoted(printed)} ;;"
      end)

    ~s|echo "${0##*/} $*" >>"$STUB_LOG"\ncase "${0##*/} $*" in\n#{cases}\nesac\n|
  end

  @doc "The calls in the file `STUB_LOG` named, in their order."
  @spec calls(Path.t()) :: [String.t()]
  def calls(log) do
    case File.read(log) do
      {:ok, calls} -> String.split(calls, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  defp quoted(text), do: "'" <> String.replace(text, "'", ~S('\'')) <> "'"
end
