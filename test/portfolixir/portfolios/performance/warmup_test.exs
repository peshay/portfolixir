defmodule Portfolixir.Portfolios.Performance.WarmupTest do
  # The warm-up with the derived layer ON: the test config keeps the layer,
  # the warm-up and the refresher off (ADR-0032 §7.3), so only this file's
  # tests start them, each under its own supervisor. The memo table and the
  # heap cap are global, hence async: false.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.Assertions, only: [wait_until: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Derived
  alias Portfolixir.Derived.Memo
  alias Portfolixir.Derived.Refresher
  alias Portfolixir.DerivedConfig
  alias Portfolixir.LoweredHeapCap
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Contribution
  alias Portfolixir.Portfolios.Performance.Warmup
  alias Portfolixir.Settings

  @event [:portfolixir, :performance, :warmup, :default_period]

  setup do
    Memo.reset()
    on_exit(&Memo.reset/0)
    # `lifetimes: []` keeps the registry defaults this file was written
    # against, independent of what config.exs activates.
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  # One portfolio with one buy and two closes.
  defp booked_world!(opts \\ []) do
    world = base_world(opts)
    security = create_security!(ticker: nil)
    deposit!(world, "1000", ~D[2025-01-02])
    buy!(world, security, date: ~D[2025-01-02], price: "10")
    put_quotes!(security, [{~D[2025-01-02], "10"}, {~D[2025-06-02], "12"}])
    world
  end

  defp everything, do: Performance.view_analysis(nil, base_currency: "EUR")

  # A read the warm-up is for: the memo answers it, with exactly the figures
  # the same read computes with the derived layer off.
  defp assert_warmed(read, label) do
    answer = read.()
    assert MemoProbe.marked?(answer), "#{label}: not warmed"

    assert MemoProbe.figures(answer) === MemoProbe.figures(DerivedConfig.with_layer_off(read)),
           "#{label}: the warmed entry differs from a read"

    answer
  end

  describe "the full walks" do
    # User story (2026-07-29, ADR-0032 §5, issue #562; #710, ADR-0039
    # amendment §1):
    # As a local portfolio maintainer,
    # I want the performance memo warmed at boot and after a write,
    # so that the first page of the day opens without paying for the daily walk.
    #
    # Acceptance criteria:
    # - The warm-up goes through the request path, so a warmed entry is exactly
    #   what a request would have computed: every portfolio, and the walk
    #   across portfolios, each as a whole and in the default view.
    # - `warm_basis/1` warms the scopes of one basis alone. A basis this module
    #   has nothing to warm for is a no-op, not an error.
    # - With the derived layer disabled the warm-up is a no-op — one "off" state.
    test "warm/0 fills the memo for every scope a page opens, the default view's included" do
      portfolio = booked_world!().portfolio
      view = view!("Warm view", :all)
      :ok = Settings.set_default_view(Actor.owner_ui(), view.id)

      assert Warmup.warm() == :ok
      MemoProbe.mark!()

      for {scope, read} <- [
            {"the portfolio", fn -> Performance.analysis(portfolio.id) end},
            {"the portfolio in the default view",
             fn -> Performance.analysis(portfolio.id, view: view.id) end},
            {"every portfolio", &everything/0},
            {"every portfolio in the default view",
             fn -> Performance.view_analysis(view.id, base_currency: "EUR") end}
          ] do
        assert [_ | _] = assert_warmed(read, scope).daily, scope
      end
    end

    test "warm_basis/1 warms the scopes of the basis it is asked for, and no other" do
      portfolio = booked_world!().portfolio
      other = booked_world!(name: "Other").portfolio

      for {basis, warmed} <- [
            {Derived.portfolio_basis(portfolio.id), [portfolio: true, other: false, all: false]},
            {Derived.global_basis(), [portfolio: false, other: false, all: true]},
            {"portfolio:not-a-number", [portfolio: false, other: false, all: false]},
            {"something:else", [portfolio: false, other: false, all: false]}
          ] do
        Memo.reset()
        assert Warmup.warm_basis(basis) == :ok, basis
        MemoProbe.mark!()

        assert [
                 portfolio: MemoProbe.marked?(Performance.analysis(portfolio.id)),
                 other: MemoProbe.marked?(Performance.analysis(other.id)),
                 all: MemoProbe.marked?(everything())
               ] == warmed,
               basis
      end
    end

    test "with the derived layer off nothing is warmed" do
      portfolio = booked_world!().portfolio

      for {warm_up, warm} <- [
            {"warm/0", &Warmup.warm/0},
            {"warm_basis/1", fn -> Warmup.warm_basis(Derived.portfolio_basis(portfolio.id)) end}
          ] do
        assert DerivedConfig.with_layer_off(warm) == :ok, warm_up
        assert MemoProbe.entries() == %{}, warm_up
      end
    end

    # The process around it: it warms once it is up, never before, and again
    # when the day rolls over; it does not start when it is switched off, by
    # its own option or with the derived layer.
    test "the process warms at its start and at each rollover, and does not start when off" do
      booked_world!()

      assert Warmup.start_link(enabled?: false) == :ignore

      DerivedConfig.with_layer_off(fn ->
        assert Warmup.start_link(enabled?: true) == :ignore
      end)

      # The default period's reads are the next group's.
      warmup = start_supervised!({Warmup, period_reads: fn _view_id, _base -> :ok end})

      for warm_up <- ["the start", "a rollover"] do
        if warm_up == "a rollover", do: send(warmup, :rollover)
        # The process answers only after the warm it is in.
        _state = :sys.get_state(warmup, 60_000)
        MemoProbe.mark!()
        assert MemoProbe.marked?(everything()), "#{warm_up} did not warm"
        Memo.reset()
      end
    end
  end

  # The default period warmed in the background (I34 step 2, Sprint 31 P1,
  # plan D-12).
  describe "the default period" do
    setup do
      test_pid = self()
      handler = "default-period-warmup-#{inspect(test_pid)}"

      :ok =
        :telemetry.attach(
          handler,
          @event,
          fn _event, measurements, metadata, _config ->
            send(test_pid, {:default_period, measurements, metadata})
          end,
          nil
        )

      on_exit(fn -> :telemetry.detach(handler) end)

      # Dated from today, so the default period (one year) holds them: one
      # EUR portfolio, two securities, and one view beside Everything.
      today = Date.utc_today()
      world = base_world()
      alpha = create_security!(name: "Alpha", ticker: nil)
      beta = create_security!(name: "Beta", ticker: nil)
      deposit!(world, "5000", Date.add(today, -300))
      buy!(world, alpha, quantity: "10", price: "100", date: Date.add(today, -300))
      buy!(world, beta, quantity: "20", price: "50", date: Date.add(today, -120))
      put_quotes!(alpha, [{Date.add(today, -300), "100"}, {Date.add(today, -30), "120"}])
      put_quotes!(beta, [{Date.add(today, -120), "50"}, {Date.add(today, -10), "45"}])

      %{world: world, alpha: alpha, view: view!("Warm view", []), today: today}
    end

    # The requests each screen opens with, for Everything and for the view:
    # the stack at „Kategorien €“ (the value series' default, and the axis
    # „ab 0“ reads) and the table, one year, in the first portfolio's base
    # currency.
    defp opening_reads(view) do
      for view_id <- [nil, view.id],
          {read, module, opts} <- [
            {"bands", Bands, [level: :category]},
            {"table", Contribution, []}
          ] do
        {"the #{read} of view #{inspect(view_id)}",
         fn ->
           {:ok, answer} = module.for_view(view_id, [period: "1y", base_currency: "EUR"] ++ opts)
           answer
         end}
      end
    end

    defp start_warmup!(opts \\ []), do: start_supervised!({Warmup, opts})

    # User story (I34 step 2, Sprint 31 P1; plan D-12):
    # As the operator opening a dashboard after a restart,
    # I want the chart and the table under it for one year, the period every
    # screen opens with, already computed for the Everything scope and for
    # each view,
    # so that the first paint does not wait for two windowed walks.
    #
    # Acceptance criteria:
    # - After boot, the warm-up fills the default period's bands (the stack at
    #   „Kategorien €“) and its contribution table for the Everything scope
    #   and every view, through the request path: each read is answered by the
    #   memo, equal to a read with the derived layer off.
    # - It warms nothing else of those analytics: no other period, level or
    #   scale (plan D-12, the memo's budget).
    # - It runs in the background: the warm-up process answers while it runs.
    test "after boot, its bands and table are in the memo for every scope", %{view: view} do
      start_warmup!()
      assert_receive {:default_period, %{duration_ms: _}, %{outcome: :done, scopes: 2}}, 30_000

      assert %{performance_view_bands: 2, performance_view_contribution: 2} = MemoProbe.entries()

      MemoProbe.mark!()
      for {label, read} <- opening_reads(view), do: assert_warmed(read, label)
    end

    # User story (I34 step 2, Sprint 31 P1; ADR-0039 §4, amendment §1):
    # As the operator who just booked something,
    # I want the warmed chart never to outlive my booking, and the default
    # period warmed again from the new books,
    # so that the next first paint is quick and shows the booking.
    #
    # Acceptance criteria:
    # - After a booking the warmed bands and table are no longer served.
    # - The refresher's re-warm of the global basis warms the default period
    #   again: the memo answers the reads, with the books after the write.
    test "a booking ends what was warmed, and the refresher warms it again", w do
      start_warmup!()
      assert_receive {:default_period, _measurements, %{outcome: :done}}, 30_000

      MemoProbe.mark!()
      buy!(w.world, w.alpha, quantity: "5", price: "110", date: Date.add(w.today, -20))

      before =
        for {label, read} <- opening_reads(w.view) do
          answer = read.()
          refute MemoProbe.marked?(answer), "#{label}: the warmed one outlived the booking"
          MemoProbe.figures(answer)
        end

      start_supervised!({Refresher, quiet_ms: 10, refresh: &Warmup.warm_basis/1})
      buy!(w.world, w.alpha, quantity: "5", price: "110", date: Date.add(w.today, -15))
      assert_receive {:default_period, _measurements, %{outcome: :done, scopes: 2}}, 30_000

      MemoProbe.mark!()
      warmed = for {label, read} <- opening_reads(w.view), do: assert_warmed(read, label)
      refute Enum.map(warmed, &MemoProbe.figures/1) == before
    end

    # User story (I34 step 2, Sprint 31 P1; ADR-0032 §5):
    # As the operator whose page is waiting for a walk,
    # I want the warm-up to yield to my requests and stop when its work is
    # superseded,
    # so that it never stands between me and a figure.
    #
    # Acceptance criteria:
    # - Each read runs at low priority, in a worker under the heap cap.
    # - A second ask while a warm runs cancels it after its current read (no
    #   walk is killed mid-query) and starts one fresh warm, never two at once.
    # - A read that raises is skipped and the warm goes on.
    test "it runs at low priority, a newer ask cancels it, and a failing read is skipped", w do
      test_pid = self()

      reads = fn view_id, _base_currency ->
        send(test_pid, {:reading, view_id, self(), Process.info(self(), :priority)})

        receive do
          :go -> :ok
        end

        if view_id == w.view.id, do: raise("a synthetic failure")
      end

      start_warmup!(period_reads: reads)

      assert_receive {:reading, nil, first, {:priority, :low}}, 30_000
      Warmup.warm_default_period()
      # The ask is served before the read is let go: the cancel is in the
      # warm's mailbox when its first scope ends.
      _state = :sys.get_state(Warmup)
      send(first, :go)

      assert_receive {:default_period, _measurements, %{outcome: :cancelled, scopes: 1}}, 30_000

      # The fresh warm reads every scope; the failing one is logged and skipped.
      assert_receive {:reading, nil, second, {:priority, :low}}, 30_000
      refute second == first
      send(second, :go)
      assert_receive {:reading, view_id, third, {:priority, :low}}, 30_000
      assert view_id == w.view.id

      capture_log(fn ->
        send(third, :go)
        assert_receive {:default_period, _measurements, %{outcome: :done, scopes: 2}}, 30_000
      end)

      refute_received {:reading, _view, _pid, _priority}
    end

    # User story (I34 step 2, Sprint 31 P1; PortfolixirWeb.CappedAsync's rule):
    # As the operator restarting the instance while it warms,
    # I want the warm to stop after the read it is in,
    # so that a shutdown never kills a walk in the middle of a query.
    #
    # Acceptance criteria:
    # - Stopping the warm-up while a read runs waits for that read, then the
    #   warm ends as cancelled, without reading the next scope.
    test "a shutdown lets the running read end, then stops the warm" do
      test_pid = self()

      reads = fn view_id, _base_currency ->
        send(test_pid, {:reading, view_id, self()})

        receive do
          :go -> :ok
        end
      end

      # Started outside the test's supervisor, so another process can stop it.
      {:ok, warmup} =
        GenServer.start(Warmup, [enabled?: true, period_reads: reads], name: Warmup)

      on_exit(fn -> if Process.alive?(warmup), do: GenServer.stop(warmup) end)
      assert_receive {:reading, nil, worker}, 30_000
      %{period_task: %Task{pid: warm}} = :sys.get_state(warmup)

      stopping = Task.async(fn -> GenServer.stop(warmup, :shutdown) end)
      # The shutdown has reached the warm, and waits for the read.
      wait_until(fn -> :cancel in elem(Process.info(warm, :messages), 1) end)
      refute Task.yield(stopping, 0), "the shutdown did not wait for the running read"
      send(worker, :go)

      assert Task.await(stopping) == :ok
      assert_receive {:default_period, _measurements, %{outcome: :cancelled, scopes: 1}}, 5_000
      refute_received {:reading, _view, _pid}
    end

    # User story (I34 step 2, plan D-12):
    # As the maintainer,
    # I want the default period's warm-up bounded by the memo's budget,
    # so that warming never empties the memo a request filled.
    #
    # Acceptance criteria:
    # - With the memo past half its budget, no scope is read.
    # - An ask while no warm-up process runs is a no-op.
    test "it stops at half the memo's budget, and an ask without the process is a no-op" do
      test_pid = self()
      reads = fn view_id, _base -> send(test_pid, {:reading, view_id}) end
      DerivedConfig.enable!(memo_max_entries: 2)
      Memo.put({:test_filler, "global", "a", 1, 1}, :filler, DateTime.utc_now())

      start_warmup!(period_reads: reads)
      assert_receive {:default_period, _measurements, %{outcome: outcome, scopes: 0}}, 30_000
      assert outcome == :over_budget

      stop_supervised!(Warmup)
      assert Warmup.warm_default_period() == :ok
      refute_received {:reading, _view}
    end
  end

  # K08 (security review 2026-10-12): the warm-up at boot and the refresher
  # after a write run the same performance walk a request runs, so they run it
  # under the same heap cap, each walk in a task of its own that fails alone.
  describe "the heap cap" do
    @describetag timeout: 120_000

    # User story (security review 2026-10-12, K08):
    # As the operator whose instance computes its performance figures at boot
    # and again after a write,
    # I want those walks to run under the heap cap a request runs under, each
    # in a task of its own,
    # so that a walk grown past the cap is killed and logged while the process
    # that asked for it goes on, instead of holding the node's memory.
    #
    # Acceptance criteria:
    # - A walk past the cap is killed with the runtime's heap-cap reason, in a
    #   process other than the warm-up's or the refresher's own.
    # - That process survives it, and the skipped scope is logged.
    test "the boot warm-up walks under the heap cap, and a walk past it fails alone" do
      booked_world!()
      assert_walk_fails_alone(fn -> start_supervised!({Warmup, []}) end)
    end

    test "the refresher walks under the heap cap after a write, and a walk past it fails alone" do
      portfolio = booked_world!().portfolio
      opts = [refresh: &Warmup.warm_basis/1, quiet_ms: 10, max_delay_ms: 50]

      assert_walk_fails_alone(fn ->
        refresher = start_supervised!({Refresher, opts})
        Refresher.notify([Derived.portfolio_basis(portfolio.id)])
        refresher
      end)
    end

    # Every process created from here on reports how it ends. The cap every
    # walk takes as its first act is lowered to 2 KiB, below what any walk
    # holds, so the runtime kills the walk at its first collection; for the
    # call only, which returns once every kill's report is logged, inside the
    # capture (#1440).
    defp assert_walk_fails_alone(start) do
      :erlang.trace(:new_processes, true, [:procs, {:tracer, self()}])
      on_exit(fn -> :erlang.trace(:all, false, [:procs]) end)

      log =
        capture_log(fn ->
          LoweredHeapCap.run(2_048, fn ->
            process = start.()
            assert_receive {:trace, walker, :exit, :killed}, 10_000
            assert walker != process

            # The walks run inside a callback, and a system message is served
            # only after it returns: this waits for the whole warm.
            _state = :sys.get_state(process, 60_000)
            assert Process.alive?(process)
          end)
        end)

      assert log =~ "performance warm-up skipped"
    end
  end
end
