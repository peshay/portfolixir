defmodule PortfolixirWeb.ReviewSeedBoard do
  @moduledoc """
  Loads the review seed and waits for a board rendered over it (#1606).

  A board drawn over the review seed (`priv/demo/finding_surfaces_seed.exs`)
  runs the reads of up to nine kinds over the whole seed. Measured on
  2026-12-09 with nothing else running, `render_async` waited 0.42 to
  0.68 s per board on a four-core machine (#1587); CI's runner took boards
  past the suite's default wait (`:assert_receive_timeout`, two seconds)
  when four ran at once (runs 47454354725 and Sprint 40's two gate runs).
  The cause is the fixture's size, not a slow read, so the wait is sized
  to the fixture: fifteen times the measured worst, ten seconds.

  It stays a timeout, not a delay: `render_async/2` returns as soon as the
  reads have landed. `test/invariants/review_seed_render_async_test.exs`
  refuses a test file that loads the seed and calls `render_async` itself.

  The seed dates its quotes and bookings back from the day it is loaded, and a
  page measures them from the day it is drawn. A run that loaded it at
  23:59:55 and drew at 00:00:02 read a price return of another week
  (2026-12-24). So the load waits out a day's last thirty seconds, which is
  twice what loading the seed and drawing its boards takes.
  """

  import ExUnit.CaptureIO

  @seed "priv/demo/finding_surfaces_seed.exs"

  # Fifteen times the measured worst (0.68 s), rounded up (#1587, #1606).
  @timeout 10_000

  # Loading the seed and drawing three boards took 14 s (2026-12-24).
  @last_seconds 30

  @doc """
  Loads the review seed into the test's sandbox, silently, as a run on `day`
  would, by default today.
  """
  @spec load_seed!(Date.t() | nil) :: :ok
  def load_seed!(day \\ nil) do
    seed_output!(day)
    :ok
  end

  @doc """
  Loads the review seed into the test's sandbox as a run on `day` would, by
  default today, and answers what it printed.
  """
  @spec seed_output!(Date.t() | nil) :: String.t()
  def seed_output!(day \\ nil) do
    {_day, time} = :calendar.local_time()
    time |> wait_for_the_day() |> Process.sleep()
    # Read after the wait, which can end on the next day.
    day = day || Portfolixir.Clock.today()

    # The seed defines a module; a second run redefines it, as a second
    # `mix run` would in a fresh VM without the warning.
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn ->
        Code.eval_string(File.read!(@seed), [today: day], file: Path.expand(@seed))
      end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end

  @doc "The milliseconds `load_seed!/1` waits at `time`, the host's: 0 but in a day's last seconds."
  @spec wait_for_the_day(:calendar.time()) :: non_neg_integer()
  def wait_for_the_day(time) do
    left = 86_400 - :calendar.time_to_seconds(time)
    if left <= @last_seconds, do: left * 1_000, else: 0
  end

  @doc "Waits for every read of the board in `view` and returns its markup."
  @spec render_board(Phoenix.LiveViewTest.View.t()) :: String.t()
  def render_board(view), do: Phoenix.LiveViewTest.render_async(view, @timeout)
end
