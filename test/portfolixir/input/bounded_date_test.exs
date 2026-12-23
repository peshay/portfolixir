defmodule Portfolixir.Input.BoundedDateTest do
  # E25 S4, F70 (#889): a cast date field accepted any year the cast could
  # build, and a year the database cannot hold faithfully reached storage
  # altered, so the stored row, the response and the journal disagreed. One
  # bounded date rule is shared by every writer: an ISO 8601 calendar date
  # string or a `Date`, inside one fixed range of years.
  use ExUnit.Case, async: true

  import Ecto.Changeset

  alias Portfolixir.Input.BoundedDate

  # User story:
  # As an operator or agent writing a dated record,
  # I want every date the product stores to be a plain calendar date inside a
  # sane range of years,
  # so that the date I sent is the date that is stored, answered and journaled.
  #
  # Acceptance criteria:
  # - An ISO date string or a `Date` inside the range is accepted unchanged.
  # - A date outside the range, a date given as a map or a date-time, and a
  #   non-ISO string are field errors; the error names the accepted range.
  # - The range's first and last day are accepted.
  # - An absent date, or a stored one that is cleared, is left to
  #   validate_required.
  test "a changeset takes only an ISO date or a Date inside the bounded years" do
    # A record that holds a date already, so an empty one clears it.
    on = fn attrs ->
      {%{on: ~D[2020-01-31]}, %{on: :date, until: :date}}
      |> cast(attrs, [:on, :until])
      |> BoundedDate.validate([:on, :until])
    end

    for {given, stored} <- [
          {"2024-02-29", ~D[2024-02-29]},
          {~D[2024-02-29], ~D[2024-02-29]},
          {"1900-01-01", ~D[1900-01-01]},
          {"2999-12-31", ~D[2999-12-31]},
          {nil, nil},
          {"", nil}
        ] do
      changeset = on.(%{"on" => given})
      assert {changeset.errors, changeset.changes} == {[], %{on: stored}}, inspect(given)
    end

    assert {on.(%{}).errors, on.(%{}).changes} == {[], %{}}

    range = "must be a date between 1900-01-01 and 2999-12-31"

    for {given, message} <- [
          {~D[1899-12-31], range},
          {~D[3000-01-01], range},
          {Date.new!(-1, 1, 1), range},
          {"0001-01-01", range},
          {%{"year" => 2024, "month" => 1, "day" => 1}, range},
          {%{"year" => 6_000_000, "month" => 1, "day" => 1}, range},
          {"2024-01-01T00:00:00Z", range},
          {~N[2024-01-01 00:00:00], range},
          {"20240101", "is invalid"}
        ] do
      assert [on: {^message, _keys}] = on.(%{"on" => given}).errors, inspect(given)
    end
  end

  test "parse/1 applies the same rule to a date that does not travel in a changeset" do
    assert BoundedDate.parse("2024-02-29") == {:ok, ~D[2024-02-29]}
    assert BoundedDate.parse(~D[2024-02-29]) == {:ok, ~D[2024-02-29]}
    assert BoundedDate.parse("9999-12-31") == {:error, :out_of_range}
    assert BoundedDate.parse(Date.new!(6_000_000, 1, 1)) == {:error, :out_of_range}
    assert BoundedDate.parse(%{"year" => 2024, "month" => 1, "day" => 1}) == {:error, :invalid}
    assert BoundedDate.parse("not a date") == {:error, :invalid}
    assert BoundedDate.parse(nil) == {:error, :invalid}
  end
end
