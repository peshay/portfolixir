defmodule PortfolixirWeb.Transactions.HistoryFiltersTest do
  # What the page asks the ledger for, from what the operator set. Which
  # bookings that keeps is history_test.exs's.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Transactions.HistoryFilters

  # User story (#1517; E25 S4, F17):
  # As the operator filtering the history,
  # I want what I set to reach the ledger as it is meant,
  # so that a field I left open, or a day I have not finished typing, hides
  # nothing.
  #
  # Acceptance criteria:
  # - A filter nobody set narrows nothing; a day that is none neither.
  # - A kind, an account or a security the ledger cannot hold keeps nothing,
  #   and none of them reaches the query.
  # - The changed-since cut and a ledger check's rows go along.
  test "a filter asks the ledger for what was set and no more" do
    asked = fn set, since, check ->
      HistoryFilters.default_filters()
      |> Map.merge(set)
      |> HistoryFilters.selection(since, check)
      |> Map.reject(fn {_key, value} -> value in [nil, ""] end)
    end

    assert asked.(%{}, nil, nil) == %{}
    assert asked.(%{"from" => "2026-02-30", "to" => "2026-"}, nil, nil) == %{}

    cut = ~N[2026-04-01 08:00:00]
    ids = MapSet.new([7])

    assert asked.(
             %{
               "types" => ["buy", "sell"],
               "account_ids" => ["3", "4"],
               "security_id" => "5",
               "from" => "2026-02-01",
               "to" => "2026-02-28",
               "query" => "fund"
             },
             %{cut: cut},
             %{ids: ids}
           ) == %{
             types: ["buy", "sell"],
             cash_account_ids: [3, 4],
             security_ids: [5],
             from: ~D[2026-02-01],
             to: ~D[2026-02-28],
             updated_since: cut,
             ids: ids,
             text: "fund"
           }

    assert asked.(
             %{
               "types" => ["bu\0y"],
               "account_ids" => ["x", "99999999999999999999"],
               "security_id" => "-1"
             },
             nil,
             nil
           ) == %{types: [], cash_account_ids: [], security_ids: []}
  end
end
