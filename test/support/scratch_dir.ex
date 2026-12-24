defmodule Portfolixir.ScratchDir do
  @moduledoc """
  A folder of the test's own, for what it writes to disk: outside the checkout,
  so nothing there looks like a change, and gone with the test. `rm` removes
  it: file by file from here, a repository of thousands waits for its turn on a
  busy machine.
  """

  @doc "A new, empty folder whose name starts with `name`."
  @spec scratch_dir!(String.t()) :: Path.t()
  def scratch_dir!(name) do
    name = "#{name}-#{System.pid()}-#{System.unique_integer([:positive])}"
    dir = Path.join(System.tmp_dir!(), name)
    File.mkdir_p!(dir)
    ExUnit.Callbacks.on_exit(fn -> {_, 0} = System.cmd("rm", ["-rf", dir]) end)
    dir
  end
end
