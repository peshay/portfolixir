defmodule Portfolixir.DatabaseProbe do
  @moduledoc """
  What a call did to the database: the queries it sent, the journal entries
  it left, and whether any table changed.
  """

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Journal
  alias Portfolixir.Repo

  @type query :: %{
          query: String.t(),
          params: list(),
          rows: non_neg_integer() | nil,
          pid: pid()
        }

  @doc """
  Runs `fun` and answers `{its result, the queries this process sent}`, in
  order: each query's SQL, its parameters and the number of rows it returned
  or wrote. A query of another process (a task, a LiveView) is not in it.
  """
  @spec capture_queries((-> result)) :: {result, [query()]} when result: term()
  def capture_queries(fun) when is_function(fun, 0) do
    test_pid = self()
    capture(fun, fn -> self() == test_pid end)
  end

  @doc """
  As `capture_queries/1`, with the queries of the processes `fun` starts too:
  a task, a LiveView and its reads; a query's `:pid` says which of them sent
  it. What two of them send at the same time has no order. A page has sent all
  of its own once it is settled (`PortfolixirWeb.PageHelpers.open/2`).
  """
  @spec capture_all_queries((-> result)) :: {result, [query()]} when result: term()
  def capture_all_queries(fun) when is_function(fun, 0) do
    test_pid = self()
    capture(fun, fn -> self() == test_pid or test_pid in Process.get(:"$callers", []) end)
  end

  # The handler runs in the process that sent the query.
  defp capture(fun, mine?) do
    test_pid = self()
    ref = make_ref()
    handler = {__MODULE__, ref}

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, metadata, _config ->
          if mine?.(), do: send(test_pid, {ref, query(metadata)})
        end,
        nil
      )

    result =
      try do
        fun.()
      after
        :telemetry.detach(handler)
      end

    {result, collect(ref, [])}
  end

  @doc "Where the journal stands: the id of its last entry, `0` for an empty one."
  @spec journal_mark() :: non_neg_integer()
  def journal_mark, do: Repo.one(from(e in Journal.Entry, select: max(e.id))) || 0

  @doc "The journal entries written after `mark`, oldest first."
  @spec entries_since(non_neg_integer()) :: [Journal.Entry.t()]
  def entries_since(mark),
    do: Repo.all(from(e in Journal.Entry, where: e.id > ^mark, order_by: e.id))

  @doc "`entries_since/1` in short: what kind of record each entry wrote, and how."
  @spec written(non_neg_integer()) :: [{String.t(), atom()}]
  def written(mark), do: Enum.map(entries_since(mark), &{&1.resource_type, &1.operation})

  @doc """
  The ids of the rows the journal names as deleted after `mark`, ascending,
  by the entries' resource type; a type without one is not in the answer.
  """
  @spec deletes_since(non_neg_integer()) :: %{String.t() => [integer()]}
  def deletes_since(mark) do
    mark
    |> entries_since()
    |> Enum.filter(&(&1.operation == :delete))
    |> Enum.group_by(& &1.resource_type, &String.to_integer(&1.resource_id))
    |> Map.new(fn {type, ids} -> {type, Enum.sort(ids)} end)
  end

  @doc """
  A digest of the rows of every table, by table name: equal before and after
  a call that wrote nothing.
  """
  @spec fingerprint() :: %{String.t() => String.t()}
  def fingerprint do
    %{rows: tables} =
      Repo.query!("""
      SELECT tablename FROM pg_tables
      WHERE schemaname = 'public' AND tablename <> 'schema_migrations'
      ORDER BY tablename
      """)

    Map.new(tables, fn [table] ->
      %{rows: [[digest]]} =
        Repo.query!(
          "SELECT md5(coalesce(string_agg(t::text, '|' ORDER BY t::text), '')) " <>
            ~s(FROM "#{table}" t)
        )

      {table, digest}
    end)
  end

  defp query(%{query: query, params: params, result: result}) do
    rows =
      case result do
        {:ok, %{num_rows: rows}} -> rows
        _other -> nil
      end

    %{query: query, params: params, rows: rows, pid: self()}
  end

  defp collect(ref, queries) do
    receive do
      {^ref, query} -> collect(ref, [query | queries])
    after
      0 -> Enum.reverse(queries)
    end
  end
end
