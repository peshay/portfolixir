defmodule Portfolixir.ForeignKeyCatalog do
  @moduledoc """
  The foreign keys the database holds, for the gates that keep a declared list
  of them (`Portfolixir.Journal.Cascades`, `Portfolixir.Lifecycle.ForeignKeys`)
  equal to it.
  """

  import ExUnit.Assertions

  alias Portfolixir.Repo

  @type key :: %{
          table: String.t(),
          columns: [String.t()],
          references: String.t(),
          on_delete: String.t()
        }

  @doc """
  Every foreign key onto a table of the application, by its name, read from
  `pg_constraint`, a composite one with its columns in order. `on_delete` is
  PostgreSQL's letter: `a` no action, `r` restrict, `c` cascade, `n` set null,
  `d` set default.
  """
  @spec all() :: %{String.t() => key()}
  def all do
    %{rows: rows} =
      Repo.query!("""
      SELECT c.conname,
             cl.relname,
             ref.relname,
             ARRAY(
               SELECT a.attname::text
               FROM unnest(c.conkey) WITH ORDINALITY AS k(attnum, ord)
               JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.attnum
               ORDER BY k.ord
             ),
             c.confdeltype::text
      FROM pg_constraint c
      JOIN pg_class cl ON cl.oid = c.conrelid
      JOIN pg_class ref ON ref.oid = c.confrelid
      JOIN pg_namespace n ON n.oid = ref.relnamespace
      WHERE c.contype = 'f' AND n.nspname = 'public'
      """)

    Map.new(rows, fn [name, table, references, columns, on_delete] ->
      {name, %{table: table, references: references, columns: columns, on_delete: on_delete}}
    end)
  end

  @doc """
  Asserts that `declared`, entries with `:constraint`, `:table`, `:columns` and
  `:references`, names each of `keys` once, in its own shape, and no other.
  `undeclared` says what a key missing from it lacks.
  """
  @spec assert_declared(%{String.t() => key()}, [map()], String.t()) :: :ok
  def assert_declared(keys, declared, undeclared) do
    names = Enum.map(declared, & &1.constraint)

    missing = Map.keys(keys) -- names
    assert missing == [], "#{undeclared}:\n#{Enum.join(missing, "\n")}"

    twice = Enum.uniq(names -- Enum.uniq(names))
    assert twice == [], "foreign keys listed more than once:\n#{Enum.join(twice, "\n")}"

    gone = Enum.reject(names, &Map.has_key?(keys, &1))

    assert gone == [],
           "listed foreign keys the database no longer has, or no longer with an ON DELETE " <>
             "action the list is about:\n#{Enum.join(gone, "\n")}"

    reshaped =
      for entry <- declared, key = keys[entry.constraint], shape(entry) != shape(key) do
        "#{entry.constraint}: listed as #{shape(entry)}, the database has #{shape(key)}"
      end

    assert reshaped == [],
           "listed foreign keys with another shape:\n#{Enum.join(reshaped, "\n")}"

    :ok
  end

  defp shape(key), do: "#{key.table}(#{Enum.join(key.columns, ", ")}) -> #{key.references}"
end
