defmodule Portfolixir.Portfolios.Performance.WalkMemoryBoundTest do
  # What the daily walk holds follows the security-days that are held
  # (security review 2026-10-12, K08): a security's closes from its first
  # booking to its last held day, and for a contribution only the window's.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, sell!: 3]

  alias Portfolixir.HeapCap
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-06-30]

  # A close a day for each security, as a provider sync stores them, in one
  # statement: `security_quotes` has no trigger, so the rows are the ones
  # `Quotes.upsert_many/2` would store.
  defp put_daily_closes!(securities, from, to) do
    Repo.query!(
      """
      INSERT INTO security_quotes (security_id, date, close, source, inserted_at, updated_at)
      SELECT s.id, d::date, 50 + (s.id % 50) + ((d::date - $2::date) % 17), 'auto',
             now()::timestamp(0), now()::timestamp(0)
      FROM unnest($1::bigint[]) AS s(id),
           generate_series($2::date, $3::date, interval '1 day') AS d
      """,
      [Enum.map(securities, & &1.id), from, to],
      timeout: :infinity
    )

    # The connection remembers its plans from tests that read the table empty,
    # "scan it whole" among them. With a million rows in it, and nothing
    # committed that would make the database plan anew, every read would scan
    # them all.
    Repo.query!("DISCARD PLANS")
  end

  # The closes the queries of `read` hand to this process.
  defp closes_loaded(read) do
    handler = {__MODULE__, make_ref()}
    counter = :counters.new(1, [])
    config = {self(), counter}
    :ok = :telemetry.attach(handler, [:portfolixir, :repo, :query], &__MODULE__.count/4, config)
    read.()
    :telemetry.detach(handler)
    :counters.get(counter, 1)
  end

  @doc false
  def count(_event, _measures, %{source: "security_quotes", result: {:ok, result}}, {reader, sum})
      when reader == self(),
      do: :counters.add(sum, 1, result.num_rows)

  def count(_event, _measures, _query, _config), do: :ok

  # How many positions `read` answers in a process under the cap a request
  # runs under, or what ended that process.
  defp under_cap(read) do
    test = self()

    {pid, ref} =
      spawn_monitor(fn ->
        Process.put(:"$callers", [test])
        HeapCap.cap!()
        {:ok, %{positions: positions}} = read.()
        send(test, {:answered, self(), length(positions)})
      end)

    receive do
      {:answered, ^pid, count} -> {:answered, count}
      {:DOWN, ^ref, :process, ^pid, reason} -> {:died, reason}
    end
  end

  # User story (security review 2026-10-12, K08):
  # As the operator whose ledger holds one booking far older than any
  # position,
  # I want the walk to load each security's closes for the days it was held,
  # so that an old cash booking does not make every read hold years of
  # closes no position was held for.
  #
  # Acceptance criteria:
  # - With a deposit six years before the first buy and a close a day since,
  #   a share bought on 1 June and held loads June's 30 closes and the one
  #   that carries its price in; one bought on 1 June and sold on 10 June
  #   loads 10 and the one before.
  test "a walk loads a security's closes for its held days, however old the first booking is" do
    world = base_world()
    held = create_security!(name: "Held", ticker: nil)
    sold = create_security!(name: "Sold", ticker: nil)
    put_daily_closes!([held, sold], ~D[2020-01-02], @today)
    deposit!(world, "1000", ~D[2020-01-02])
    buy!(world, held, date: ~D[2026-06-01], quantity: "1", price: "60")
    buy!(world, sold, date: ~D[2026-06-01], quantity: "1", price: "60")
    sell!(world, sold, date: ~D[2026-06-10], quantity: "1", price: "60")

    assert closes_loaded(fn -> Performance.analysis(world.portfolio.id, today: @today) end) ==
             30 + 1 + 10 + 1
  end

  # User story (security review 2026-10-12, K08):
  # As the operator with a large but ordinary history,
  # I want a contribution read over a short window to walk that window,
  # so that it answers under the heap cap a request runs under instead of
  # being killed every time.
  #
  # Acceptance criteria:
  # - A 30-day contribution range over 300 securities with ten years of
  #   daily closes completes in a process under the request heap cap.
  @tag timeout: 300_000
  test "a 30-day contribution range over 300 securities x 10 years completes under the request heap cap" do
    first = Date.add(@today, -3652)
    window = {:range, Date.add(@today, -29), @today}
    world = base_world()
    deposit!(world, "1000000", first)
    securities = for i <- 1..300, do: create_security!(name: "Walk #{i}", ticker: nil)
    for security <- securities, do: buy!(world, security, date: first, quantity: "1", price: "60")
    put_daily_closes!(securities, first, @today)

    {outcome, log} =
      with_log(fn ->
        outcome =
          under_cap(fn ->
            Contribution.for_portfolio(world.portfolio.id, period: window, today: @today)
          end)

        # Other processes report a kill after it: only then is there a line
        # to wait for.
        if match?({:died, _reason}, outcome), do: Process.sleep(1_500)
        outcome
      end)

    assert outcome == {:answered, 300},
           "#{inspect(outcome)} under a cap of #{HeapCap.max_heap_words()} words\n#{log}"
  end
end
