defmodule PortfolixirWeb.Api.V1.ListLimit do
  @moduledoc """
  The `limit` parameter of the list reads (#771): a generous default, a hard
  maximum, and one parser so every read spells it the same way.

  The defaults are sized so a realistic instance (hundreds of securities,
  tens of thousands of transactions, NFR-8) never sees them; they bound what
  one call can ask the instance to materialise, not what an operator can
  read. The quote upsert has a row cap for the same reason.

  Every capped read echoes the `limit` it applied and `truncated`, true when
  more rows matched than the answer holds (K17 for the five delta reads,
  #1254 for the rest): at the top level beside `data` when `data` is the
  list, inside `data` when `data` is an object.

  A read whose rows come with figures made from all of them (a security's
  trades, a portfolio's income, the realized gains) answers every row unless it
  is asked for fewer (`optional/3`), and then says how many there are
  (ADR-0054, amendment of 2027-01-01, point 3).
  """

  @quote_upsert_max_rows 10_000

  @doc "Rows one quote upsert may carry."
  @spec quote_upsert_max_rows() :: pos_integer()
  def quote_upsert_max_rows, do: @quote_upsert_max_rows

  @doc """
  `{:ok, limit}` — the default when absent or blank, else the value capped at
  `max` — or `{:error, :limit}` for zero, negative or non-numeric input.
  """
  @spec parse(map(), pos_integer(), pos_integer()) :: {:ok, pos_integer()} | {:error, :limit}
  def parse(params, default, max) when is_map(params) do
    case Map.get(params, "limit") do
      value when value in [nil, ""] -> {:ok, default}
      value when is_integer(value) and value > 0 -> {:ok, min(value, max)}
      value when is_binary(value) -> parse_binary(value, max)
      _ -> {:error, :limit}
    end
  end

  @doc """
  As `parse/3` for a read without a default: `{:ok, nil}`, every row, when
  `key` is absent or blank.
  """
  @spec optional(map(), atom(), pos_integer()) :: {:ok, pos_integer() | nil} | {:error, atom()}
  def optional(params, key, max) when is_map(params) and is_atom(key) do
    case Map.get(params, Atom.to_string(key)) do
      absent when absent in [nil, ""] ->
        {:ok, nil}

      value ->
        with {:error, :limit} <- parse(%{"limit" => value}, max, max), do: {:error, key}
    end
  end

  @doc """
  The rows a capped read fetches for a page of `limit`: one more, so the read
  knows whether rows were left out (K17).
  """
  @spec fetch(pos_integer()) :: pos_integer()
  def fetch(limit) when is_integer(limit) and limit > 0, do: limit + 1

  @doc """
  Splits rows fetched with `fetch/1` into the page and its `truncated` flag:
  true when more rows matched than the page holds.
  """
  @spec page([term()], pos_integer() | nil) :: {[term()], boolean()}
  def page(rows, nil) when is_list(rows), do: {rows, false}

  def page(rows, limit) when is_list(rows) and is_integer(limit) and limit > 0 do
    {page, rest} = Enum.split(rows, limit)
    {page, rest != []}
  end

  @doc """
  `page/2` for a read whose limit keeps the NEWEST rows and answers them
  ascending (the quote history, #771): of the rows fetched with `fetch/1`,
  the oldest is the one left out (#1254).
  """
  @spec page_newest([term()], pos_integer() | nil) :: {[term()], boolean()}
  def page_newest(rows, nil) when is_list(rows), do: {rows, false}

  def page_newest(rows, limit) when is_list(rows) and is_integer(limit) and limit > 0 do
    {cut, page} = Enum.split(rows, -limit)
    {page, cut != []}
  end

  defp parse_binary(value, max) do
    case Integer.parse(value) do
      {int, ""} when int > 0 -> {:ok, min(int, max)}
      _ -> {:error, :limit}
    end
  end
end
