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
  """

  import ExUnit.CaptureIO

  @seed "priv/demo/finding_surfaces_seed.exs"

  # Fifteen times the measured worst (0.68 s), rounded up (#1587, #1606).
  @timeout 10_000

  @doc "Loads the review seed into the test's sandbox, silently."
  @spec load_seed!() :: :ok
  def load_seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end

    :ok
  end

  @doc "Waits for every read of the board in `view` and returns its markup."
  @spec render_board(Phoenix.LiveViewTest.View.t()) :: String.t()
  def render_board(view), do: Phoenix.LiveViewTest.render_async(view, @timeout)
end
