defmodule Portfolixir.RepositoryFiles do
  @moduledoc """
  The files of the checkout as git lists them, for a test that reads every file
  the repository holds. A path starts at the root and stands as it is on the
  disk, whatever characters its name has.
  """

  @doc "Every file git tracks."
  @spec tracked() :: [Path.t()]
  def tracked, do: listed(["--cached"])

  @doc "The tracked files and the new ones git does not ignore."
  @spec known() :: [Path.t()]
  def known, do: listed(~w(--cached --others --exclude-standard))

  defp listed(options) do
    # -z: the names as they are, not quoted and escaped for a terminal.
    {names, 0} = System.cmd("git", ["ls-files", "-z" | options])
    names |> String.split(<<0>>, trim: true) |> Enum.uniq()
  end
end
