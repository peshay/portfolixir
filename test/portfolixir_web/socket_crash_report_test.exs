defmodule PortfolixirWeb.SocketCrashReportTest do
  # The crash filter as a function: which part of a crash's reason carries a
  # value of the process that crashed, and is withheld. That a real page's
  # crash passes the filter is live_crash_report_test.exs. Nothing is
  # installed here, so the cases run beside others.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.SocketCrashReport

  @value "synthetic-typed-value"
  @frame {Date, :add, [@value, 1], []}

  # What stands in the log for `reason`: the reason the filter answers, as the
  # runtime turns it into text.
  defp logged(reason) do
    %{msg: {:report, %{reason: kept}}} = SocketCrashReport.filter(report(reason), [])
    Exception.format_exit(kept)
  end

  defp report(reason) do
    %{
      level: :error,
      meta: %{},
      msg:
        {:report, %{label: {:gen_server, :terminate}, last_message: :synthetic, reason: reason}}
    }
  end

  # User story:
  # As the operator whose deployment guide says form values stay out of the log,
  # I want every error of the runtime that carries the value it failed on
  # logged without that value,
  # so that what I typed does not reach the log through a kind of failure
  # nobody listed.
  #
  # Acceptance criteria:
  # - An error the runtime raises as a tuple names its kind, and the operator
  #   or the struct it expected, and withholds the value: also a kind this
  #   application has never met.
  # - A protocol called for a value it has no implementation for, a function
  #   called with the wrong number of arguments and a map without the key it
  #   was asked for are named without the value, the arguments and a typed
  #   key; a key the code names stays.
  # - A call to another process that ends in an exit names the called
  #   function, the process by its name, and why it ended, without the
  #   request.
  # - The stack stays, each frame by its arity.
  describe "a value the process held stays out of the log" do
    for {name, error, named} <- [
          {"a `with` without an else for it", {:else_clause, @value}, "WithClauseError"},
          {"an operator that takes a boolean", {:badbool, :and, @value}, "BadBooleanError"},
          {"an update of another struct", {:badstruct, Date, @value}, "BadStructError"},
          {"a throw nobody caught", {:nocatch, @value}, ":nocatch"},
          {"a comprehension over it", {:bad_generator, @value}, "bad_generator"},
          {"a function called with other arguments", {:badarity, {&Date.day_of_week/1, [@value]}},
           "BadArityError"},
          {"a kind of a later runtime", {:synthetic_kind, :synthetic_operator, @value},
           ":synthetic_kind"}
        ] do
      test name do
        text = logged({unquote(Macro.escape(error)), [@frame]})

        refute text =~ @value
        assert text =~ unquote(named)
        assert text =~ "Date.add/2"
      end
    end

    test "a map asked for it as a key" do
      for error <- [%KeyError{key: @value, term: %{}}, {:badkey, @value, %{}}, {:badkey, @value}] do
        text = logged({error, [@frame]})

        refute text =~ @value
        assert text =~ "KeyError"
      end

      assert logged({%KeyError{key: :expected, term: %{typed: @value}}, [@frame]}) =~
               "key :expected not found"
    end

    test "a protocol without an implementation for it" do
      error = %Protocol.UndefinedError{protocol: Enumerable, value: @value, description: ""}
      text = logged({error, [@frame]})

      refute text =~ @value
      assert text =~ "protocol Enumerable not implemented"
    end

    test "a function called with the wrong number of arguments" do
      error = %BadArityError{function: &Date.day_of_week/1, args: [@value, @value]}
      text = logged({error, [@frame]})

      refute text =~ @value
      assert text =~ "with arity 1 called with 2 arguments"
    end

    test "a call no clause takes, with the arguments the error was given" do
      error = %FunctionClauseError{module: Date, function: :add, arity: 2, args: [@value, 1]}

      %{msg: {:report, %{reason: {kept, _stack}}}} =
        SocketCrashReport.filter(report({error, [@frame]}), [])

      assert kept == %{error | args: nil}
    end

    test "a request to a process that did not answer it" do
      call = {GenServer, :call, [:synthetic_server, {:save, @value}, 5000]}

      for {why, named} <- [
            {:timeout, ":timeout"},
            {{{:badmatch, @value}, [@frame]}, ":badmatch"},
            {{%MatchError{term: @value}, [@frame]}, "%MatchError{"}
          ] do
        text = logged({{why, call}, [@frame]})

        refute text =~ @value
        assert text =~ named
        assert text =~ "{GenServer, :call, [:synthetic_server, "
      end

      # The exit alone, without a stack: as a process that only exits reports it.
      text = logged({:timeout, call})
      refute text =~ @value
      assert text =~ "exited in: GenServer.call(:synthetic_server, #Withheld<not logged>, "
    end
  end
end
