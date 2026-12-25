defmodule Portfolixir.Chains.ReaderProcessTest do
  # ADR-0059 §10: the supervised chain reader. Not async: the reader's own
  # task reads the database, so the sandbox is shared, and one case switches
  # the quote sync on. Every answer is synthetic (Portfolixir.EsploraFixtures);
  # no test touches the network.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.CycleFixtures, only: [chain_coin!: 0]
  import Portfolixir.EsploraFixtures, only: [reading: 1, serve: 1]

  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Chains.Reader
  alias Portfolixir.Knowledge.Events

  defp start_reader!(opts) do
    reader = start_supervised!({Reader, [name: nil] ++ opts})
    Req.Test.allow(Portfolixir.Chains.Esplora, self(), reader)
    reader
  end

  # User story:
  # As the operator,
  # I want the chain reader to run exactly where the quote sync runs, every
  # 6 hours, and a security bound to Bitcoin to be its only opt-in,
  # so that there is no second switch to forget and a chain nobody bound
  # reaches no host (ADR-0059 §10).
  #
  # Acceptance criteria:
  # - The supervision tree starts the reader with the quote sync's
  #   `enabled?`: on in production, in development with
  #   PORTFOLIXIR_BACKGROUND_FETCH, off in tests; no config gives it a
  #   switch of its own.
  # - The interval is 6 hours.
  # - An enabled reader's tick reads the chain and writes a bound security's
  #   halvings; a disabled reader never ticks. (That a run with nothing bound
  #   asks no host is reader_test.exs.)
  # - An enabled reader ticks by itself, first and then again after every
  #   interval, also when the last run was still going at a tick.
  test "it is enabled exactly where the quote sync is, every 6 hours" do
    saved = Application.get_env(:portfolixir, QuoteSync, [])
    assert saved[:enabled?] == false
    on_exit(fn -> Application.put_env(:portfolixir, QuoteSync, saved) end)

    for enabled? <- [true, false] do
      Application.put_env(:portfolixir, QuoteSync, Keyword.put(saved, :enabled?, enabled?))
      children = Portfolixir.Application.children()

      assert {{QuoteSync, sync_opts}, {Reader, opts}} =
               {List.keyfind(children, QuoteSync, 0), List.keyfind(children, Reader, 0)}

      assert {sync_opts[:enabled?], opts} == {enabled?, [enabled?: enabled?]}
      assert {Task.Supervisor, name: Portfolixir.Chains.Tasks} in children
    end

    assert Reader.interval_ms() == 6 * 60 * 60 * 1000

    for path <- ~w(config/config.exs config/dev.exs config/prod.exs config/runtime.exs) do
      refute File.read!(path) =~ "Chains.Reader",
             "#{path} gives the chain reader a switch of its own"
    end
  end

  test "an enabled reader's tick writes a bound security's halvings" do
    security = chain_coin!()
    serve(%{"mempool.space" => {:chain, 870_000}})

    # The timer's first tick is an hour away and this one sent by hand, so the
    # run is the test's to wait for and none outlives its sandbox.
    reader = start_reader!(enabled?: true, first_tick_ms: :timer.hours(1))
    send(reader, :tick)
    assert_receive {:esplora, "mempool.space", _path}, 2_000
    wait_until(fn -> :sys.get_state(reader).running == nil end)

    assert length(Events.list_for_security(security.id)) == 5
  end

  test "a disabled reader never ticks" do
    chain_coin!()
    serve(%{"mempool.space" => {:chain, 870_000}})
    start_reader!(enabled?: false, first_tick_ms: 0)

    refute_receive {:esplora, _host, _path}, 100
  end

  test "an enabled reader starts its first run and every later one by itself" do
    chain_coin!()
    test = self()

    read = fn heights_for, opts ->
      send(test, :asked)
      reading(870_000).(heights_for, opts)
    end

    # A run takes longer than a millisecond, so ticks find it going and skip.
    opts = [enabled?: true, first_tick_ms: 0, interval_ms: 1, run_opts: [read: read]]
    start_supervised!({Reader, [name: nil] ++ opts})
    for _run <- 1..3, do: assert_receive(:asked, 5_000)

    # The run going on when the reader stops ends inside the test's sandbox.
    :ok = stop_supervised(Reader)
    wait_until(fn -> Task.Supervisor.children(Portfolixir.Chains.Tasks) == [] end)
  end
end
