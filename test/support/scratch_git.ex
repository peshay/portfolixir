defmodule Portfolixir.ScratchGit do
  @moduledoc """
  Git repositories a test makes for itself, for the scripts that read one.

  Each lies in a folder of its own that goes with the test. Its git reads
  neither the user's nor the system's configuration (no rename default, hook or
  signing setting of the machine that runs the suite) and commits under a
  synthetic identity.
  """

  @env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_NOSYSTEM", "1"},
    {"GIT_AUTHOR_NAME", "Synthetic Author"},
    {"GIT_AUTHOR_EMAIL", "author@example.invalid"},
    {"GIT_COMMITTER_NAME", "Synthetic Author"},
    {"GIT_COMMITTER_EMAIL", "author@example.invalid"}
  ]

  @doc "The environment a script that calls git in such a repository runs with."
  @spec env() :: [{String.t(), String.t()}]
  def env, do: @env

  @doc """
  A new repository whose branch `main` holds `files` (path => content) in one
  commit. Git takes them in one stream and writes them itself: written one by
  one from here, thousands of files each wait for their turn on a busy machine.
  """
  @spec repository!(%{Path.t() => iodata()}) :: Path.t()
  def repository!(files) do
    name = "scratch-git-#{System.pid()}-#{System.unique_integer([:positive])}"
    dir = Path.join(System.tmp_dir!(), name)
    File.mkdir_p!(dir)
    ExUnit.Callbacks.on_exit(fn -> {_, 0} = System.cmd("rm", ["-rf", dir]) end)

    git!(dir, ["init", "--quiet", "--initial-branch=main"])

    stream = Path.join(dir, ".git/synthetic")
    File.write!(stream, first_commit(files))

    case System.cmd("sh", ["-c", "git fast-import --quiet < .git/synthetic"],
           cd: dir,
           env: @env,
           stderr_to_stdout: true
         ) do
      {_output, 0} -> File.rm!(stream)
      {output, _status} -> raise "git fast-import failed: #{output}"
    end

    git!(dir, ["reset", "--quiet", "--hard"])
    dir
  end

  defp first_commit(files) do
    env = Map.new(@env)
    committer = "#{env["GIT_COMMITTER_NAME"]} <#{env["GIT_COMMITTER_EMAIL"]}>"

    [
      "commit refs/heads/main\n",
      "committer #{committer} #{System.os_time(:second)} +0000\n",
      "data 9\nsynthetic\n"
      | for {path, content} <- files do
          ["M 100644 inline #{path}\ndata #{IO.iodata_length(content)}\n", content, "\n"]
        end
    ]
  end

  @doc """
  Writes `files` and commits whatever then differs, an empty commit included;
  `env` goes over the synthetic identity. Answers the commit's SHA.
  """
  @spec commit!(Path.t(), %{Path.t() => iodata()}, [{String.t(), String.t()}]) :: String.t()
  def commit!(dir, files \\ %{}, env \\ []) do
    for {path, content} <- files do
      path = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, content)
    end

    git!(dir, ["add", "--all"])
    git!(dir, ["commit", "--quiet", "--allow-empty", "--message", "synthetic"], env)
    dir |> git!(["rev-parse", "HEAD"]) |> String.trim()
  end

  @doc "What a git command prints in `dir`; a failing one raises with it."
  @spec git!(Path.t(), [String.t()], [{String.t(), String.t()}]) :: String.t()
  def git!(dir, args, env \\ []) do
    case System.cmd("git", args, cd: dir, env: @env ++ env, stderr_to_stdout: true) do
      {output, 0} -> output
      {output, _status} -> raise "git #{Enum.join(args, " ")} failed: #{output}"
    end
  end
end
