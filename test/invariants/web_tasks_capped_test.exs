defmodule Portfolixir.Invariants.WebTasksCappedTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # User story (#941, E25 S4's G05 follow-up):
  # As the operator whose pages hand their heaviest reads and writes to
  # background tasks,
  # I want every task the web layer starts to run under the heap cap its page
  # runs under, and a new one unable to start any other way,
  # so that one runaway load is killed instead of taking the node's memory,
  # whichever process it runs in: a request's process or a page's own
  # process fails alone; a page's `start_async` load fails alone too, and
  # the page shows its own failure state (#1204); a task started apart from
  # the page fails alone.
  #
  # Acceptance criteria:
  # - No module under lib/portfolixir_web/ starts a process itself: a function
  #   that starts one (LiveView's start_async/assign_async/stream_async, the
  #   starts of Task, Agent, GenServer, a supervisor and Erlang's own modules,
  #   the spawn family) is called on no module but `PortfolixirWeb.CappedAsync`,
  #   whose functions have the task cap its heap as its first act
  #   (`capped_async_test.exs` shows it of each). A module is read by what the
  #   file's aliases make of its name.
  # - A function of the app that only bears such a name is registered with its
  #   reason, and the register holds nothing the web layer no longer calls.
  # - The scan sees the call sites it polices (the pages' CappedAsync calls),
  #   and catches each way of starting a process, so a clean tree cannot pass
  #   vacuously.
  @helper "lib/portfolixir_web/capped_async.ex"
  @helper_path [:PortfolixirWeb, :CappedAsync]

  @live_starts ~w(start_async assign_async stream_async)a
  @spawns ~w(spawn spawn_link spawn_monitor spawn_opt spawn_request)a
  @local_starts @live_starts ++ @spawns
  @starts @local_starts ++
            ~w(start start_link start_monitor start_child restart_child
               async async_nolink async_stream async_stream_nolink
               apply_after apply_interval apply_repeatedly)a

  # Erlang's calls on a node, this one included, run in a process of their own;
  # and a start that is imported has lost the module it is read by.
  @remote_calls ~w(rpc erpc)a
  @unimported [
    [:Agent],
    [:DynamicSupervisor],
    [:GenServer],
    [:Node],
    [:PartitionSupervisor],
    [:Process],
    [:Supervisor],
    [:Task],
    [:Task, :Supervisor],
    :erlang,
    :erpc,
    :gen_event,
    :gen_server,
    :gen_statem,
    :proc_lib,
    :rpc,
    :supervisor,
    :timer
  ]

  @no_process %{
    {[:PortfolixirWeb, :Dashboard, :Edit], :start} =>
      "answers the state of a layout being edited, a struct"
  }

  test "no task in the web layer starts past the capped helper" do
    paths = ["lib/portfolixir_web.ex" | Path.wildcard("lib/portfolixir_web/**/*.ex")]

    starts =
      for path <- paths, path != @helper, start <- starts(LibSource.read!(path), path), do: start

    {capped, others} = Enum.split_with(starts, &(&1.module == @helper_path))
    {registered, offenders} = Enum.split_with(others, &(key(&1) in Map.keys(@no_process)))

    assert offenders == [],
           "Tasks started past PortfolixirWeb.CappedAsync, which caps their heap (#941):\n" <>
             Enum.map_join(offenders, "\n", & &1.text)

    assert length(capped) >= 15,
           "the scan saw #{length(capped)} capped starts; the pages have more"

    assert Enum.sort(Enum.uniq(Enum.map(registered, &key/1))) == Enum.sort(Map.keys(@no_process)),
           "a registered function the web layer no longer calls: take it out of the register"
  end

  @process_starts [
    "start_async(socket, :a, fun)",
    "assign_async(socket, :a, fun)",
    "socket |> stream_async(:a, fun)",
    "Phoenix.LiveView.assign_async(socket, :a, fun)",
    "LiveView.start_async(socket, :a, fun)",
    "View.start_async(socket, :a, fun)",
    "Task.start(fun)",
    "Task.start_link(fun)",
    "fun |> Task.async() |> Task.await()",
    "Task.async_stream(rows, fun)",
    "Enum.map(funs, &Task.async/1)",
    "Task.Supervisor.start_child(Runner, fun)",
    "Tasks.async_nolink(Runner, fun)",
    "Supervisor.start_child(Runner, {Task, fun})",
    "DynamicSupervisor.start_child(Runner, {Task, fun})",
    "Agent.start(fun)",
    "GenServer.start_link(Runner, fun)",
    "Runner.start_link(fun)",
    "runner.start(fun)",
    "apply(Task, :start, [fun])",
    "spawn(fun)",
    "Enum.each(funs, &spawn/1)",
    "Kernel.spawn(fun)",
    "Process.spawn(fun, [])",
    "Node.spawn(node(), fun)",
    ":erlang.spawn(fun)",
    ":proc_lib.spawn_link(fun)",
    ":gen_server.start(Runner, fun, [])",
    ":timer.apply_after(0, Runner, :run, [])",
    ":erpc.cast(node(), fun)",
    "import Task",
    "import Task.Supervisor, only: [start_child: 2]",
    "import :proc_lib"
  ]

  @no_starts [
    "CappedAsync.start_async(socket, :a, fun)",
    "fun |> CappedAsync.start()",
    "Task.await(task)",
    "row.start",
    "import Phoenix.LiveView",
    "start(socket, fun)",
    "Process.send_after(self(), :tick, 100)",
    "Date.add(window.start, 1)"
  ]

  test "each way of starting a process is caught, and nothing else" do
    for call <- @process_starts,
        do: assert([_start] = uncapped(call), "not caught: #{call}")

    for call <- @no_starts, do: assert(uncapped(call) == [], "caught: #{call}")
  end

  defp uncapped(call) do
    """
    defmodule PortfolixirWeb.SyntheticLive do
      alias Phoenix.LiveView
      alias Phoenix.LiveView, as: View
      alias Portfolixir.Runner
      alias PortfolixirWeb.CappedAsync
      alias Task.Supervisor, as: Tasks

      def run(socket, task, runner, row, window, rows, funs, fun) do
        #{call}
      end
    end
    """
    |> starts("synthetic.ex")
    |> Enum.reject(&(&1.module == @helper_path))
  end

  defp key(%{module: module, function: function}), do: {module, function}

  # Every start of a process `source` holds: its module (`nil` for a function
  # called by its bare name, the expression where a value stands for one), the
  # function, and the place in words.
  defp starts(source, path) do
    {_tree, starts} =
      source
      |> SourceAliases.resolve()
      |> Macro.prewalk([], fn node, found ->
        case start(node) do
          nil ->
            {node, found}

          {module, function} ->
            text = "#{path}:#{line(node)}: #{Macro.to_string(node)}"
            {node, [%{module: module, function: function, text: text} | found]}
        end
      end)

    Enum.reverse(starts)
  end

  # A read of a field (`row.start`) has no parentheses and no module before it.
  defp start({{:., _, [target, name]}, meta, args}) when is_atom(name) and is_list(args) do
    module = module(target)

    if (name in @starts or module in @remote_calls) and
         (is_list(module) or is_atom(target) or meta[:no_parens] != true),
       do: {module, name}
  end

  defp start({:&, _, [{:/, _, [{name, _, context}, _arity]}]})
       when is_atom(context) and name in @local_starts,
       do: {nil, name}

  defp start({name, _, args}) when is_list(args) and name in @local_starts,
    do: {nil, name}

  defp start({:apply, _, [module, name, _args]}) when name in @starts, do: {module(module), name}

  defp start({:import, _, [target | _]}) do
    module = module(target)
    if module in @unimported, do: {module, :import}
  end

  defp start(_node), do: nil

  defp module({:__aliases__, _, path}), do: path
  defp module(target), do: target

  defp line({_form, meta, _args}), do: meta[:line]
end
