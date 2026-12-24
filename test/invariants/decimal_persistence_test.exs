defmodule Portfolixir.Invariants.DecimalPersistenceTest do
  use Portfolixir.DataCase, async: true

  # User story (ADR-0003):
  # As the operator whose figures reproduce from the records,
  # I want no column of the database and no field of a schema to be a binary
  # float,
  # so that an amount reads back to the last digit it was recorded with.
  #
  # Acceptance criteria:
  # - The migrated database is asked, so a column counts however its migration
  #   made it: a float of either width, `money`, which keeps cents only, or an
  #   array of one fails.
  # - The compiled schemas are asked, so a field counts whatever wrote it, in a
  #   stored or an embedded schema, virtual ones and types of our own included.
  # - How a value is computed on the way is `float_island_test.exs`'s.

  @binary_columns ~w(float4 float8 money _float4 _float8 _money)

  test "no column of the migrated database is a binary float" do
    %{rows: columns} =
      Repo.query!("""
      SELECT table_name || '.' || column_name, udt_name
      FROM information_schema.columns
      WHERE table_schema = current_schema()
      """)

    assert ["transactions.gross_amount", "numeric"] in columns, "the scan saw no amount"

    floats = Enum.filter(columns, fn [_column, type] -> type in @binary_columns end)
    assert floats == [], "a persisted figure is `numeric` (ADR-0003): #{inspect(floats)}"
  end

  test "no field of a schema is a float" do
    fields = for schema <- schemas(), {name, type} <- fields(schema), do: {schema, name, type}

    assert {Portfolixir.Ledger.Transaction, :gross_amount, :decimal} in fields,
           "the scan saw no amount"

    floats = Enum.filter(fields, fn {_schema, _name, type} -> float?(type) end)
    assert floats == [], "a field with a figure is a `:decimal` (ADR-0003): #{inspect(floats)}"
  end

  test "a float is known in a list, in a map and behind a type of our own" do
    for {type, float?} <- [
          {:float, true},
          {{:array, :float}, true},
          {{:array, {:array, :float}}, true},
          {{:map, :float}, true},
          {__MODULE__.Rounded, true},
          {{:array, __MODULE__.Rounded}, true},
          {:decimal, false},
          {{:array, :decimal}, false},
          {:map, false}
        ] do
      assert float?(type) == float?, inspect(type)
    end
  end

  defmodule Rounded do
    @moduledoc false
    use Ecto.Type
    def type, do: :float
    def cast(value), do: {:ok, value}
    def load(value), do: {:ok, value}
    def dump(value), do: {:ok, value}
  end

  defp schemas do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    Enum.filter(
      modules,
      &(Code.ensure_loaded?(&1) and function_exported?(&1, :__schema__, 1))
    )
  end

  defp fields(schema) do
    for {names, type} <- [fields: :type, virtual_fields: :virtual_type],
        name <- schema.__schema__(names),
        do: {name, schema.__schema__(type, name)}
  end

  # What Ecto stores a type as, a list's and a map's by what they hold.
  defp float?(type), do: type |> Ecto.Type.type() |> holds_a_float?()

  defp holds_a_float?({_list_or_map, type}), do: holds_a_float?(type)
  defp holds_a_float?(type), do: type == :float
end
