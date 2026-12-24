defmodule Portfolixir.Catalog.SecurityFieldsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecurityFields

  # User story:
  # As a local portfolio maintainer opening the securities list,
  # I want a security's name, identifiers, class and price shown before I pick
  # a column,
  # so that the list reads without setting it up.
  test "the default columns" do
    assert SecurityFields.visible_default() == [
             :name,
             :ticker_symbol,
             :isin,
             :currency_code,
             :asset_class,
             :latest_price,
             :day_change_pct
           ]
  end

  test "a field reads its value from the column or the attribute it names" do
    for {key, security, value} <- [
          {:name, %Security{name: "Arbolia Inc."}, "Arbolia Inc."},
          # An import leaves the class open; the name gives it (its own test:
          # security_asset_class_inference_test.exs).
          {:asset_class, %Security{name: "Anleihe USA 21/47", asset_class: nil},
           "government_bond"},
          {:asset_class, %Security{name: "Anleihe USA 21/47", asset_class: "bond"}, "bond"},
          {:attr_exchange_name, %Security{attributes: %{"exchange_name" => "NASDAQ"}}, "NASDAQ"},
          {:attr_exchange_name, %Security{attributes: %{}}, nil},
          {:latest_price, %Security{}, nil}
        ] do
      field = SecurityFields.get!(key)
      assert {key, SecurityFields.value(field, security)} == {key, value}
    end
  end

  # Filters mirror what Portfolio Performance offers: none on an attribute, or
  # on a figure computed after the read.
  test "each field is filtered by the operators of its type only" do
    for {key, allowed} <- [
          {:name, [:eq, :neq, :contains, :starts_with]},
          {:currency_code, [:eq, :neq]},
          {:asset_class, [:eq, :neq, :is_nil]},
          {:is_retired, [:is_true, :is_false]},
          {:latest_price, []},
          {:attr_exchange_name, []},
          {:attr_market_cap_rank, []},
          {:nope, []}
        ] do
      operators = [:eq, :neq, :contains, :starts_with, :gt, :lt, :is_true, :is_false, :is_nil]
      valid = Enum.filter(operators, &SecurityFields.valid_filter?(key, &1, "x"))
      assert {key, Enum.sort(valid)} == {key, Enum.sort(allowed)}
    end
  end

  test "the pickers offer the filterable and the sortable fields, and hold back the others" do
    filterable = Enum.map(SecurityFields.filterable(), & &1.key)
    sortable = Enum.map(SecurityFields.sortable(), & &1.key)

    for {key, filter?, sort?} <- [
          {:name, true, true},
          {:latest_price, false, true},
          {:note, false, false}
        ] do
      assert {key, key in filterable, key in sortable, SecurityFields.valid_sort?(key)} ==
               {key, filter?, sort?, sort?}
    end
  end
end
