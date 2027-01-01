defmodule PortfolixirWeb.CappedAsyncTest do
  # #941 and #1058: the one way a page hands work to a task. Every task caps
  # its heap first, as the page's own process does (E25 S4, G05), and a load
  # the page asks for again before the last one answered waits for it as the
  # latest request instead of running beside it.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.HeapCap

  # A page that starts each kind of task and reports what the task saw. A
  # walk blocks until the test lets it go, so "while one runs" is a state the
  # test holds, not a race it hopes to win.
  defmodule Probe do
    use PortfolixirWeb, :live_view

    alias PortfolixirWeb.CappedAsync
    require CappedAsync

    @impl true
    def mount(_params, %{"test" => test, "supervisor" => supervisor}, socket),
      do: {:ok, assign(socket, test: test, supervisor: supervisor, landed: [])}

    @impl true
    def render(assigns), do: ~H|<p id="landed"><%= inspect(@landed) %></p>|

    @impl true
    def handle_event("async", _params, socket) do
      test = socket.assigns.test
      {:noreply, CappedAsync.start_async(socket, :once, fn -> report(test, :async) end)}
    end

    def handle_event("task", _params, socket) do
      test = socket.assigns.test
      {:ok, _pid} = CappedAsync.start(fn -> report(test, :task) end)
      {:noreply, socket}
    end

    def handle_event("child", _params, socket) do
      test = socket.assigns.test

      {:ok, _pid} =
        CappedAsync.start_child(socket.assigns.supervisor, fn -> report(test, :child) end)

      {:noreply, socket}
    end

    def handle_event("walk", %{"n" => n}, socket) do
      test = socket.assigns.test

      {:noreply,
       CappedAsync.start_latest(socket, :walk, fn ->
         send(test, {:walking, n, self()})

         receive do
           :go -> n
         end
       end)}
    end

    # Sprint 31 closing act (security lens SE1): loads under names of their
    # own, at most two of the page's in flight.
    def handle_event("capped", %{"n" => n}, socket) do
      test = socket.assigns.test

      {:noreply,
       CappedAsync.start_latest(
         socket,
         {:capped, n},
         fn ->
           send(test, {:walking, n, self()})

           receive do
             :go -> n
           end
         end,
         max_in_flight: 2
       )}
    end

    @impl true
    def handle_async(:once, _result, socket), do: {:noreply, socket}

    def handle_async({:capped, _n} = name, result, socket) do
      {:current, socket} = CappedAsync.landed(socket, name)
      {:noreply, update(socket, :landed, &(&1 ++ [result]))}
    end

    def handle_async(:walk, result, socket) do
      case CappedAsync.landed(socket, :walk) do
        {:superseded, socket} -> {:noreply, socket}
        {:current, socket} -> {:noreply, update(socket, :landed, &(&1 ++ [result]))}
      end
    end

    defp report(test, kind), do: send(test, {:capped, kind, Process.info(self(), :max_heap_size)})
  end

  defp probe(conn) do
    supervisor = start_supervised!(Task.Supervisor)

    {:ok, view, _html} =
      live_isolated(conn, Probe, session: %{"test" => self(), "supervisor" => supervisor})

    view
  end

  # User story (#941):
  # As the operator whose pages hand their heaviest work to tasks,
  # I want each such task to run under the heap cap its page runs under,
  # so that a runaway load is killed instead of exhausting the machine: a
  # request fails alone; a load under `start_async` runs in a worker its
  # task watches and fails alone, the page receiving the failure (#1204);
  # a task started by `start` or `start_child` runs apart from the page and
  # fails alone.
  #
  # Acceptance criteria:
  # - A task started by `start_async`, by `start_latest` with and without a
  #   bound of loads in flight, by `landed` for the ask that waited, by `start`
  #   and under a supervisor by `start_child` each carries the cap, counting
  #   shared binaries and killing the task past it, before it runs anything
  #   else.
  # - The helper has no other function that starts a process: a new one is
  #   shown here with the cap its task carries.
  test "every task a page starts caps its own heap first", %{conn: conn} do
    view = probe(conn)

    render_click(view, "walk", %{"n" => "latest"})
    assert_receive {:walking, "latest", latest}, 2_000
    render_click(view, "walk", %{"n" => "landed"})
    render_click(view, "capped", %{"n" => "in flight"})
    assert_receive {:walking, "in flight", in_flight}, 2_000
    latest_cap = heap_cap(latest)
    send(latest, :go)
    assert_receive {:walking, "landed", landed}, 2_000

    caps = [
      {{:start_async, 3}, reported_cap(view, "async")},
      {{:start, 1}, reported_cap(view, "task")},
      {{:start_child, 2}, reported_cap(view, "child")},
      {{:start_latest, 3}, latest_cap},
      {{:start_latest, 4}, heap_cap(in_flight)},
      {{:landed, 2}, heap_cap(landed)},
      {{:__watch__, 1}, watched_cap(&CappedAsync.__watch__/1)},
      {{:__watch__, 2}, watched_cap(&CappedAsync.__watch__(&1, true))}
    ]

    for {start, cap} <- caps do
      assert cap.size == HeapCap.max_heap_words(), inspect(start)
      assert cap.kill == true, inspect(start)
      assert cap.include_shared_binaries == true, inspect(start)
    end

    # A waiting task asks its page for a slot here, and starts nothing.
    no_start = [{:__wait_for_slot__, 1}]
    exports = CappedAsync.__info__(:functions) ++ CappedAsync.__info__(:macros)
    assert Enum.sort(exports) == Enum.sort(no_start ++ Enum.map(caps, &elem(&1, 0)))
  end

  defp reported_cap(view, kind) do
    render_click(view, kind)
    assert_receive {:capped, _kind, {:max_heap_size, cap}}, 2_000
    cap
  end

  # `__watch__` traps the exits of the task it is the body of.
  defp watched_cap(watch),
    do: Task.await(Task.async(fn -> watch.(fn -> heap_cap(self()) end) end))

  defp heap_cap(pid), do: pid |> Process.info(:max_heap_size) |> elem(1)

  # User story (#1058):
  # As the operator switching a dashboard's period several times in a row,
  # I want one contribution walk at a time, and the walk for the period I
  # stopped on to be the one that answers,
  # so that rapid switches do not run a full walk for every period I passed.
  #
  # Acceptance criteria:
  # - A load asked for while one runs starts no second task; a later ask
  #   replaces it, so of three asks only the first and the last ever run.
  # - The running task is never killed: it ends, its result is dropped as
  #   superseded, and the latest ask starts then and is the one that lands.
  # - A load asked for when none runs starts at once.
  test "a load asked again while one runs waits as the latest, and only it lands",
       %{conn: conn} do
    view = probe(conn)

    render_click(view, "walk", %{"n" => "1"})
    assert_receive {:walking, "1", first}

    render_click(view, "walk", %{"n" => "2"})
    render_click(view, "walk", %{"n" => "3"})
    refute_receive {:walking, _n, _pid}, 100

    send(first, :go)
    assert_receive {:walking, "3", last}, 2_000
    refute_received {:walking, "2", _pid}

    send(last, :go)
    render_async(view)
    assert view |> element("#landed") |> render() == ~s(<p id="landed">[ok: &quot;3&quot;]</p>)

    render_click(view, "walk", %{"n" => "4"})
    assert_receive {:walking, "4", next}
    send(next, :go)
    render_async(view)

    assert view |> element("#landed") |> render() ==
             ~s(<p id="landed">[ok: &quot;3&quot;, ok: &quot;4&quot;]</p>)
  end

  # User story (Sprint 31 closing act, security lens SE1):
  # As the operator whose dashboard holds many widgets on many views,
  # I want the page to run only a few of its loads at once,
  # so that one layout cannot start hundreds of walks beside each other.
  #
  # Acceptance criteria:
  # - With `max_in_flight: 2`, three loads under three names start only
  #   two workers; the third waits, and starts once one of the two ends.
  # - Every load lands, and `render_async/1` waits for the waiting one
  #   too: its task exists from the ask, only its work waits.
  test "a page's loads beyond max_in_flight wait for a free slot", %{conn: conn} do
    view = probe(conn)

    for n <- ~w(1 2 3), do: render_click(view, "capped", %{"n" => n})

    assert_receive {:walking, "1", first}, 2_000
    assert_receive {:walking, "2", second}, 2_000
    refute_receive {:walking, "3", _pid}, 150

    send(first, :go)
    assert_receive {:walking, "3", third}, 2_000

    send(second, :go)
    send(third, :go)
    render_async(view)

    # Two and three end in either order; each lands.
    landed = view |> element("#landed") |> render()
    for n <- ~w(1 2 3), do: assert(landed =~ "ok: &quot;#{n}&quot;", landed)
  end
end
