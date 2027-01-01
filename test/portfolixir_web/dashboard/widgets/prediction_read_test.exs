defmodule PortfolixirWeb.Dashboard.Widgets.PredictionReadTest do
  # The one read the predictions page and its two widgets draw from. That a load
  # resolves each call once, and what it answers, is
  # test/portfolixir_web/live/predictions_live_test.exs.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Dashboard.Widgets.PredictionRead

  # User story (#1505):
  # As the operator who loads more resolved calls and then looks at all of them,
  # I want the list of all to end where the first call is missing that is not
  # loaded yet,
  # so that it never leaves a call out between two others without a word.
  test "a list ends at the first call that is not loaded" do
    answer = %{
      ids: %{nil => [9, 8, 7, 6, 5], "resolved" => [8, 6, 5], "due" => []},
      calls: %{9 => :nine, 8 => :eight, 6 => :six, 5 => :five}
    }

    for {status, count, rows, total} <- [
          {nil, 1, [:nine], 5},
          {nil, 5, [:nine, :eight], 5},
          {"resolved", 2, [:eight, :six], 3},
          {"resolved", 100, [:eight, :six, :five], 3},
          {"due", 100, [], 0}
        ] do
      assert {status, count, PredictionRead.rows(answer, status, count)} == {status, count, rows}
      assert {status, PredictionRead.total(answer, status)} == {status, total}
    end
  end
end
