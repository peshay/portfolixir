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

  # Prints each text file as "<bytes of the path> <bytes of the text>\n<path><text>".
  @texts """
  import subprocess, sys
  listed = subprocess.run(["git", "ls-files", "-z"], check=True, capture_output=True).stdout
  for path in listed.split(b"\\0"):
      try:
          text = open(path, "rb").read()
          text.decode()
      except (OSError, UnicodeDecodeError):
          continue
      if b"\\0" not in text:
          sys.stdout.buffer.write(b"%d %d\\n%b%b" % (len(path), len(text), path, text))
  """

  @doc """
  Every tracked text file with what it holds: valid UTF-8 without a NUL.

  They are read in one go, outside the VM. On a busy machine each file a test
  opens itself waits some milliseconds for its turn, and the repository has
  thousands of them.
  """
  @spec texts() :: %{Path.t() => String.t()}
  def texts do
    {printed, 0} = System.cmd("python3", ["-c", @texts])
    printed |> parts([]) |> Map.new()
  end

  defp parts("", read), do: read

  defp parts(printed, read) do
    [sizes, rest] = :binary.split(printed, "\n")
    [path, text] = sizes |> String.split(" ") |> Enum.map(&String.to_integer/1)
    <<path::binary-size(^path), text::binary-size(^text), rest::binary>> = rest
    parts(rest, [{path, text} | read])
  end

  defp listed(options) do
    # -z: the names as they are, not quoted and escaped for a terminal.
    {names, 0} = System.cmd("git", ["ls-files", "-z" | options])
    names |> String.split(<<0>>, trim: true) |> Enum.uniq()
  end
end
