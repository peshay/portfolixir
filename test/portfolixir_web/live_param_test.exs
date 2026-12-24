defmodule PortfolixirWeb.LiveParamTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.LiveParam

  @max_int8 9_223_372_036_854_775_807

  test "an id is a positive integer within the bigint range, or nil" do
    assert LiveParam.id("42") == 42
    assert LiveParam.id(42) == 42
    assert LiveParam.id(Integer.to_string(@max_int8)) == @max_int8

    for value <- [
          Integer.to_string(@max_int8 + 1),
          @max_int8 + 1,
          "0",
          "-1",
          "4x",
          " 4",
          "",
          "total",
          nil,
          4.0,
          ["4"],
          %{"id" => "4"}
        ] do
      assert LiveParam.id(value) == nil, "#{inspect(value)} read as an id"
      assert LiveParam.fetch_id(value) == :error
    end

    assert LiveParam.fetch_id("7") == {:ok, 7}
  end

  test "ids keep what is an id and drop the rest" do
    assert LiveParam.ids(["1", 2, "x", "99999999999999999999999", nil]) == [1, 2]
    assert LiveParam.ids("3, 4,,x") == [3, 4]
    assert LiveParam.ids(%{"a" => "1"}) == []
    assert LiveParam.ids(nil) == []
  end

  test "a year is one a calendar names and an int4 column holds" do
    assert LiveParam.year("2025") == 2025
    assert LiveParam.year(1) == 1
    assert LiveParam.year("9999") == 9999

    for value <- ["0", "10000", "2147483648", "99999999999999999999999", "20x5", nil, ["2025"]] do
      assert LiveParam.year(value) == nil, "#{inspect(value)} read as a year"
    end
  end

  test "a bounded integer is inside its range or nil" do
    assert LiveParam.integer("3", 0..5) == 3
    assert LiveParam.integer(0, 0..5) == 0
    assert LiveParam.integer("6", 0..5) == nil
    assert LiveParam.integer("-1", 0..5) == nil
    assert LiveParam.integer(%{}, 0..5) == nil
  end

  test "a string and a form map are what they say or nothing" do
    assert LiveParam.string("a") == "a"
    assert LiveParam.string(1) == nil
    assert LiveParam.map(%{"a" => 1}) == %{"a" => 1}
    assert LiveParam.map("a") == %{}
    assert LiveParam.map(["a"]) == %{}
    assert LiveParam.map(~D[2026-01-01]) == %{}
  end

  # User story (security review 2026-10-12, H16):
  # As the operator following an old link to a security a merge took away,
  # I want the redirect to keep what the link asked for,
  # so that a bookmark of a filtered list never ends on an error page,
  # whatever its query holds.
  test "carried/1 keeps what a query can write and drops the rest" do
    for {row, params, pairs} <- [
          {"a string", %{"tab" => "chart"}, [{"tab", "chart"}]},
          {"a list, one pair per string", %{"cur" => ["EUR", "USD"]},
           [{"cur[]", "EUR"}, {"cur[]", "USD"}]},
          {"a list's strings alone", %{"cur" => [1, "EUR", %{"a" => "1"}]}, [{"cur[]", "EUR"}]},
          {"a map", %{"f" => %{"a" => "1"}}, []},
          {"a number", %{"page" => 2}, []},
          {"several, by key", %{"tab" => "chart", "f" => %{}, "cur" => ["EUR"]},
           [{"cur[]", "EUR"}, {"tab", "chart"}]},
          {"no parameters", :not_mounted_at_router, []}
        ] do
      assert LiveParam.carried(params) == pairs, row
    end
  end
end
