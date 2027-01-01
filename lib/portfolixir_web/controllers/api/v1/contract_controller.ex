defmodule PortfolixirWeb.Api.V1.ContractController do
  # How many entries the read without since names, one line each.
  @newest 10

  @moduledoc """
  `GET /api/v1/contract` (ADR-0044 §8, issue #752): the contract-version read.

  Answers `version`, `last_changed_at`, the current endpoint and tool counts
  and, unless it is asked for more, the newest #{@newest} entries in one line
  each (ADR-0054, amendment of 2027-01-01, point 4): the whole manifest is
  hundreds of thousands of characters and grows with every sprint.
  `?entries=all` answers every entry in full.

  `?since=YYYY-MM-DD` narrows the entries to those dated strictly after that
  day, in full, and answers `changed` — the `?since=` idea applied to the
  contract instead of the rows, so an agent that cached its tool descriptions
  at connect time can notice a change with one cheap poll.
  """
  use PortfolixirWeb, :controller

  alias PortfolixirWeb.Api.V1.Contract
  alias PortfolixirWeb.Api.V1.JSON

  def show(conn, params) do
    with {:ok, since} <- since_param(params),
         {:ok, form} <- entries_param(params, since) do
      json(conn, %{data: payload(since, form)})
    else
      {:error, errors} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: errors})
    end
  end

  defp payload(since, form) do
    entries = if since, do: Contract.entries_since(since), else: Contract.entries()

    %{
      version: Contract.version(),
      last_changed_at: JSON.date(Contract.last_changed_at()),
      since: JSON.date(since),
      changed: entries != [],
      endpoints_total: MapSet.size(Contract.endpoints()),
      tools_total: MapSet.size(Contract.tools()),
      entries_total: length(entries),
      entries: served(entries, form),
      contract_note:
        "What the API and MCP surface offers and when it last changed. Store last_changed_at and " <>
          "poll with since=<last_changed_at you stored>: it answers every later entry in full, " <>
          "with the endpoints, tools and parameters it touched, and changed true means read the " <>
          "tool list again. Without since, entries are the newest #{@newest} in one line each, " <>
          "of entries_total; entries=all answers all of them in full."
    }
  end

  defp served(entries, :all), do: Enum.map(entries, &entry/1)

  defp served(entries, :summary) do
    for entry <- Enum.take(entries, @newest) do
      %{
        version: entry.version,
        date: JSON.date(entry.date),
        summary: Contract.line(entry.summary)
      }
    end
  end

  defp entry(entry) do
    %{
      version: entry.version,
      date: JSON.date(entry.date),
      summary: entry.summary,
      endpoints: entry.endpoints,
      tools: entry.tools,
      parameters: entry.parameters,
      removed_endpoints: entry.removed_endpoints,
      removed_tools: entry.removed_tools
    }
  end

  defp since_param(params) do
    case Map.get(params, "since") do
      absent when absent in [nil, ""] -> {:ok, nil}
      value when is_binary(value) -> parse_date(value)
      _ -> {:error, %{since: ["is invalid"]}}
    end
  end

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> {:ok, date}
      _ -> {:error, %{since: ["is invalid"]}}
    end
  end

  # A poll asks what it has to read again, so since= answers whole entries.
  defp entries_param(params, since) do
    case Map.get(params, "entries") do
      absent when absent in [nil, ""] -> {:ok, if(since, do: :all, else: :summary)}
      "summary" -> {:ok, :summary}
      "all" -> {:ok, :all}
      _ -> {:error, %{entries: ["must be summary or all"]}}
    end
  end
end
