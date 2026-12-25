defmodule Portfolixir.CallTrace do
  @moduledoc """
  The calls a function makes, for a rule about how often something is asked or
  with what. The trace is a session of its own over one process, so a module
  that uses it stays async and never counts another test's calls.
  """

  # How long the traced function may take; it bounds a stuck one only.
  @timeout 30_000

  @doc """
  Runs `fun` in a process of its own; answers its result and the arguments of
  every call that process made to `mfa`, in order. A call from a process `fun`
  starts is not among them.
  """
  @spec calls_of(mfa(), (-> result)) :: {result, [[term()]]} when result: term()
  def calls_of({module, _name, _arity} = mfa, fun) when is_function(fun, 0) do
    # A module that is not loaded yet has no function to trace.
    Code.ensure_loaded!(module)
    session = :trace.session_create(__MODULE__, self(), [])
    # A process cannot trace itself, and this one waits until it is traced.
    task = Task.async(fn -> receive do: (:run -> fun.()) end)

    try do
      1 = :trace.function(session, mfa, true, [:local])
      1 = :trace.process(session, task.pid, true, [:call])
      send(task.pid, :run)
      result = Task.await(task, @timeout)
      delivered = :trace.delivered(session, task.pid)

      receive do
        {:trace_delivered, _pid, ^delivered} -> {result, received(task.pid)}
      end
    after
      :trace.session_destroy(session)
    end
  end

  defp received(pid) do
    receive do
      {:trace, ^pid, :call, {_module, _name, args}} -> [args | received(pid)]
    after
      0 -> []
    end
  end
end
