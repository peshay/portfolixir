defmodule PortfolixirWeb.PredictionsFailedLoadTest do
  # The Predictions page whose background read fails. What it shows when the
  # read answers is predictions_live_test.exs; the two widgets' failure is a row
  # each of dashboard_section_failure_test.exs, whose way to make a read fail
  # this takes: a renamed column, rolled back with the test.
  #
  # async: false -- the rename locks the table until the test ends.
  use PortfolixirWeb.ConnCase, async: false

  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]

  alias Portfolixir.Repo

  # User story (#1505):
  # As the operator opening the page while its read fails,
  # I want it to say that the predictions could not be loaded,
  # so that I take a failed read neither for an empty record nor for one that is
  # still loading.
  @tag :capture_log
  test "a read that fails says so, and the page stays up", %{conn: conn} do
    Repo.query!("ALTER TABLE predictions RENAME COLUMN resolves_on TO resolves_on_unreadable")
    view = open(conn, "/predictions")

    assert text(view, "[data-role='predictions-failed']") == "Couldn't load the predictions."
    assert texts(view, "[aria-busy='true']") == []
    assert texts(view, "[data-role='predictions-empty']") == []
  end
end
