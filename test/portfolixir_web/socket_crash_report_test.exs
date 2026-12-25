defmodule PortfolixirWeb.SocketCrashReportTest do
  # What a crash writes to the log: which part of a crash's reason carries a
  # value of the process that crashed, and is withheld. First the filter as a
  # function, then one crash of a real page where a page can crash, in an
  # event, in a task it started and in its mount, because the runtime writes
  # those reports itself.
  #
  # Not async: the pages' cases add a :logger primary filter and set the flag
  # that installs it, both global to the VM.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.SocketCrashReport

  @value "synthetic-typed-value"
  @frame {Date, :add, [@value, 1], []}

  defmodule CrashingLive do
    @moduledoc false
    # A page that crashes where a page can crash: in mount, in an event, and
    # in a task it started.
    use Phoenix.LiveView

    @impl true
    def mount(_params, session, socket) do
      # The connected mount, the one that runs in the page's own process.
      if connected?(socket) and session["crash_on_mount"], do: raise("synthetic mount crash")
      {:ok, socket}
    end

    @impl true
    def render(assigns), do: ~H"<p>synthetic</p>"

    @impl true
    def handle_event("save", _params, _socket), do: raise("synthetic event crash")

    # What the operator types is kept in the page's assigns, which every
    # handler receives.
    def handle_event("validate", %{"note" => note}, socket),
      do: {:noreply, Phoenix.Component.assign(socket, :typed, note)}

    # Work started from an event, in a task of its own, on what was typed; the
    # task names itself to the test, which waits for its end.
    def handle_event("work", _params, socket) do
      typed = socket.assigns[:typed]

      {:noreply,
       start_async(socket, :work, fn ->
         send(PortfolixirWeb.SocketCrashReportTest, {:task, self()})
         classify(typed)
       end)}
    end

    # A handler with no clause for what the page sends: the runtime's
    # FunctionClauseError carries the handler's arguments in its stack frame.
    def handle_event("pick", %{"kind" => "known"}, socket), do: {:noreply, socket}

    @impl true
    def handle_async(:work, _result, socket), do: {:noreply, socket}

    defp classify("known"), do: :known
  end

  # What stands in the log for `reason`: the reason the filter answers, as the
  # runtime turns it into text.
  defp logged(reason) do
    {:synthetic, kept} = filtered(:synthetic, reason)
    Exception.format_exit(kept)
  end

  # The last message and the reason the filter leaves in a process's report.
  defp filtered(last, reason) do
    details = %{label: {:gen_server, :terminate}, last_message: last, reason: reason}
    event = %{level: :error, meta: %{}, msg: {:report, details}}

    assert %{msg: {:report, kept}} = SocketCrashReport.filter(event, []), inspect(reason)
    {kept.last_message, kept.reason}
  end

  # User story (#1256):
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
  # - A failed match, case, with, try or key error, and an error for a value
  #   that is no map, boolean, struct or function, keeps its kind and names
  #   the value as withheld.
  # - The stack stays, each frame by its arity, also under an error that was
  #   raised with a call's arguments and beside a frame that has none.
  # - A page's event is logged by topic and event; any other last message,
  #   and a bare exit reason, stay as they are.
  # - A task's report holds neither the arguments it was given nor the value
  #   it failed on.
  # - A report that is no crash passes unread.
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

      {:synthetic, {kept, _stack}} = filtered(:synthetic, {error, [@frame]})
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

    test "a failed match, case, with, try, key, map, boolean, struct or function keeps its kind" do
      map = %{"note" => @value}

      for error <- [
            %MatchError{term: @value},
            %CaseClauseError{term: @value},
            %WithClauseError{term: @value},
            %TryClauseError{term: @value},
            %KeyError{key: "kind", term: map},
            %BadMapError{term: @value},
            %BadBooleanError{term: @value, operator: :and},
            %BadStructError{struct: URI, term: map},
            %BadFunctionError{term: @value},
            # As the runtime raises them, before Elixir names them.
            {:badmatch, @value},
            {:case_clause, @value},
            {:try_clause, @value},
            {:badmap, @value},
            {:badfun, @value},
            {:badkey, "kind", map}
          ] do
        assert {:synthetic, {redacted, []}} = filtered(:synthetic, {error, []})

        kind = Exception.normalize(:error, error, []).__struct__
        assert %{__struct__: ^kind} = named = Exception.normalize(:error, redacted, [])
        assert Exception.message(named) =~ "#Withheld<not logged>", inspect(kind)
        refute Exception.message(named) =~ @value, inspect(kind)
      end
    end

    test "a call's arguments and a page's event, whatever the reason holds" do
      map = %{"note" => @value}
      place = [file: ~c"synthetic.ex", line: 1]
      called = {CrashingLive, :handle_info, [:unexpected, map], place}
      named = {CrashingLive, :handle_info, 2, place}
      clause = %FunctionClauseError{module: CrashingLive, function: :handle_info, arity: 2}
      event = %Phoenix.Socket.Message{topic: "lv:synthetic", event: "event", payload: map}

      for {what, {last, reason}, expected} <- [
            {"a call's arguments", {:unexpected, {%{clause | args: [map]}, [called, named]}},
             {:unexpected, {clause, [named, named]}}},
            {"the arguments under a raised error", {:unexpected, {:badarg, [called]}},
             {:unexpected, {:badarg, [named]}}},
            {"a frame that names its arity", {:unexpected, {:synthetic_exit, [named]}},
             {:unexpected, {:synthetic_exit, [named]}}},
            {"a page's event and a bare reason", {event, :synthetic_exit},
             {[topic: "lv:synthetic", event: "event"], :synthetic_exit}}
          ] do
        assert filtered(last, reason) == expected, what
      end
    end

    test "what a task was given and what it failed on" do
      task = %{
        label: {Task.Supervisor, :terminating},
        report: %{args: [@value, %{"note" => @value}], reason: {{:badmatch, @value}, [@frame]}}
      }

      assert %{msg: {:report, %{report: %{args: args, reason: {{:badmatch, value}, [frame]}}}}} =
               SocketCrashReport.filter(%{level: :error, meta: %{}, msg: {:report, task}}, [])

      assert Enum.map(args ++ [value], &inspect/1) == List.duplicate("#Withheld<not logged>", 3)
      assert frame == {Date, :add, 2, []}
    end

    test "a report that is no crash passes unread" do
      event = %{level: :info, meta: %{}, msg: {:string, "synthetic"}}
      assert SocketCrashReport.filter(event, []) == :ignore
    end
  end

  # A page that holds what the operator typed in its assigns.
  defp open_and_type(conn) do
    {:ok, view, _html} = live_isolated(conn, CrashingLive)
    render_change(view, "validate", %{"note" => @value})
    view
  end

  # The crashing process writes its report before it ends, so the log holds
  # it once the process is down.
  defp await_end(pid) do
    monitor = Process.monitor(pid)
    assert_receive {:DOWN, ^monitor, :process, _pid, _reason}, 5_000
  end

  # User story (security review 2026-10-12, H71; #1256):
  # As the operator whose deployment guide says form values and session
  # contents stay out of the log,
  # I want a page's crash logged by what broke and where,
  # so that the log helps me without holding what I typed.
  describe "a page that crashes on a server that installed the filter" do
    setup do
      previous = Application.get_env(:portfolixir, :redact_socket_crash_reports)
      Application.put_env(:portfolixir, :redact_socket_crash_reports, true)

      # after_start/0 also logs the startup warnings, which depend on how the
      # suite is configured: captured, not asserted.
      capture_log(fn -> assert Portfolixir.Application.after_start() == :ok end)

      on_exit(fn ->
        :logger.remove_primary_filter(SocketCrashReport)
        Application.put_env(:portfolixir, :redact_socket_crash_reports, previous)
      end)

      Process.flag(:trap_exit, true)
      :ok
    end

    # Acceptance criteria (H71; #1256):
    # - A page that crashes in an event is logged as that crash, naming its
    #   topic and the event, and the handler, without the event's values or
    #   the page's assigns: also where no clause of the handler matches and
    #   the runtime's stack frame carries them.
    test "a page crashing in an event is logged without the event's values or its assigns",
         %{conn: conn} do
      for {event, error, frame} <- [
            {"save", "synthetic event crash", "handle_event/3"},
            {"pick", "FunctionClauseError", "handle_event/3"}
          ] do
        view = open_and_type(conn)

        log =
          capture_log(fn ->
            catch_exit(render_click(view, event, %{"kind" => "other", "note" => @value}))
            await_end(view.pid)
          end)

        assert log =~ error, event
        assert log =~ frame, event
        assert log =~ ~r/Last message: \[topic: "lv:[\w-]+", event: "event"\]\n/, event

        for held <- [@value, "Phoenix.Socket.Message", "Phoenix.LiveView.Socket"],
            do: refute(log =~ held, "#{event}: #{held}")
      end
    end

    # Acceptance criteria (#1256):
    # - A page whose async task fails a clause is logged as that crash without
    #   the value the task was given; the page itself lives on.
    test "a page's crashing task is logged without the task's values", %{conn: conn} do
      Process.register(self(), __MODULE__)
      view = open_and_type(conn)

      log =
        capture_log(fn ->
          render_click(view, "work", %{})
          assert_receive {:task, task}, 5_000
          await_end(task)
        end)

      assert render(view) =~ "synthetic"

      assert log =~ "FunctionClauseError"
      assert log =~ "classify/1"
      refute log =~ @value
    end

    # Acceptance criteria (H71):
    # - A page that crashes in mount is logged as a crash, naming the join,
    #   without the session's contents or the join's parameters.
    test "a page crashing in mount is logged without the session or the join's parameters",
         %{conn: conn} do
      conn = Plug.Test.init_test_session(conn, %{"synthetic_marker" => @value})

      log =
        capture_log(fn ->
          catch_exit(live_isolated(conn, CrashingLive, session: %{"crash_on_mount" => true}))
        end)

      assert log =~ "synthetic mount crash"
      assert log =~ ~r/Last message: \[topic: "lv:[\w-]+", event: "phx_join"\]\n/
      for held <- [@value, "connect_info", "session"], do: refute(log =~ held, held)
    end

    # Acceptance criteria (H71):
    # - The release turns the filter on at boot; development and the test
    #   suite keep the full report.
    test "the release turns the filter on at boot, development and tests do not" do
      for {env, expected} <- [prod: true, dev: nil, test: nil] do
        config = Config.Reader.read!("config/#{env}.exs", env: env, target: :host)
        assert get_in(config, [:portfolixir, :redact_socket_crash_reports]) == expected, "#{env}"
      end

      ids = Enum.map(:logger.get_primary_config().filters, &elem(&1, 0))
      assert SocketCrashReport in ids
    end
  end
end
