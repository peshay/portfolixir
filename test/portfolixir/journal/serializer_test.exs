defmodule Portfolixir.Journal.SerializerTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Journal.Serializer
  alias Portfolixir.LazyLoad

  defmodule PlainStruct do
    defstruct [:a, :b]
  end

  # User story:
  # As the operator reading an old journal entry,
  # I want each stored value kept as it was written,
  # so that the entry shows the amount and the day it recorded: a Decimal as
  # its own digits and never as a float, a date in ISO 8601 (ADR-0017).
  test "each type of value has one JSON-safe encoding" do
    not_loaded = %Ecto.Association.NotLoaded{
      __field__: :x,
      __owner__: nil,
      __cardinality__: :one
    }

    values = [
      {"a decimal keeps its trailing zeros", Decimal.new("12.340"), "12.340"},
      {"a decimal below one", Decimal.new("0.1"), "0.1"},
      {"a decimal with an exponent", Decimal.new("1E+3"), "1000"},
      {"a date", ~D[2026-06-14], "2026-06-14"},
      {"a datetime", ~U[2026-06-14 10:00:00Z], "2026-06-14T10:00:00Z"},
      {"a naive datetime", ~N[2026-06-14 10:00:00], "2026-06-14T10:00:00"},
      {"a time", ~T[10:00:00], "10:00:00"},
      {"a list, element by element", [Decimal.new("1.5"), ~D[2026-06-14], :etf],
       ["1.5", "2026-06-14", "etf"]},
      {"a map, value by value", %{share: Decimal.new("1.5")}, %{"share" => "1.5"}},
      {"a nested record as its own snapshot", %LazyLoad.SnapshotRow{id: 7, name: "X"},
       %{"id" => 7, "name" => "X"}},
      {"an association that was not loaded", not_loaded, nil},
      {"a string", "x", "x"},
      {"an integer", 7, 7},
      {"a float", 1.5, 1.5},
      {"a boolean", true, true},
      {"nil", nil, nil},
      {"an atom", :etf, "etf"}
    ]

    for {name, value, encoded} <- values do
      assert Serializer.encode_value(value) === encoded, "#{name}: #{inspect(value)}"
    end
  end

  test "a value without a mapping raises instead of being left out" do
    assert_raise ArgumentError, ~r/no mapping for/, fn ->
      Serializer.encode_value(self())
    end
  end

  # Acceptance criteria (#936):
  # - A schema struct's snapshot is its persisted fields whether or not
  #   anything loaded its schema module first: never its `__meta__`.
  test "snapshot/1 reads a schema's own fields even when nothing has loaded it yet" do
    LazyLoad.unload!(LazyLoad.SnapshotRow)

    assert Serializer.snapshot(%LazyLoad.SnapshotRow{id: 7, name: "Lazy"}) == %{
             "id" => 7,
             "name" => "Lazy"
           }
  end

  test "snapshot/1 takes what has no schema as well" do
    inputs = [
      {"a plain struct, by its fields", %PlainStruct{a: 1, b: Decimal.new("2.5")},
       %{"a" => 1, "b" => "2.5"}},
      {"a map, its association that was not loaded as nil",
       %{id: 1, name: "X", count: %Ecto.Association.NotLoaded{}},
       %{"id" => 1, "name" => "X", "count" => nil}},
      {"nothing", nil, nil}
    ]

    for {name, input, snapshot} <- inputs do
      assert Serializer.snapshot(input) == snapshot, name
    end
  end
end
