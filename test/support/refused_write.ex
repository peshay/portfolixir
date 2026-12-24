defmodule Portfolixir.RefusedWrite do
  @moduledoc """
  A write the database refuses whatever its values, for the tests of what a
  writer answers then: no row of today's rules fails in the database itself.

  The trigger is created inside the test's sandbox transaction and rolled
  back with it. Creating it locks the table against every concurrent writer
  until the test ends, so a module that installs one runs with
  `async: false`.
  """

  alias Portfolixir.Repo

  @doc """
  Refuses, for the rest of the test, every insert into `table` whose row
  meets the SQL `condition` (`"NEW.quote_currency = 'GBP'"`), with the
  database error `P0001 (raise_exception) synthetic persistence failure`.
  """
  @spec install!(String.t(), String.t()) :: :ok
  def install!(table, condition) when is_binary(table) and is_binary(condition) do
    Repo.query!("""
    CREATE FUNCTION refuse_synthetic_insert() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN RAISE EXCEPTION 'synthetic persistence failure'; END $$
    """)

    Repo.query!("""
    CREATE TRIGGER refuse_synthetic_insert BEFORE INSERT ON #{table}
    FOR EACH ROW WHEN (#{condition}) EXECUTE FUNCTION refuse_synthetic_insert()
    """)

    :ok
  end
end
