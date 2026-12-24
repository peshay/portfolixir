defmodule PortfolixirWeb.ReviewSeedBoardTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.ReviewSeedBoard

  # User story:
  # As the session whose test run crosses midnight,
  # I want the review seed loaded on the day its boards are drawn,
  # so that a board does not measure yesterday's quotes from today.
  #
  # Acceptance criteria:
  # - In a day's last thirty seconds the load waits for the next day, and at
  #   any other time it does not wait.
  test "the seed is not loaded in a day's last seconds" do
    for {time, wait} <- [
          {{0, 0, 0}, 0},
          {{12, 0, 0}, 0},
          {{23, 59, 29}, 0},
          {{23, 59, 30}, 30_000},
          {{23, 59, 59}, 1_000}
        ] do
      assert ReviewSeedBoard.wait_for_the_day(time) == wait, inspect(time)
    end
  end
end
