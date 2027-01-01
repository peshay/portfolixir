defmodule PortfolixirWeb.Dashboard.Widgets.PredictionRead do
  @moduledoc """
  What the predictions page and its two widgets draw (issue 1505; N-28 of the
  security review of 2026-11-11).

  Resolving a call reads up to four stored closes and their rates, and a
  prediction is permanent (ADR-0055 §2), so a record of years is work for
  seconds. A load therefore resolves each call **once**, in a background task,
  and answers from that one pass: the calibration report, which calls each
  status keeps, and the newest hundred calls of each status. So a status
  switch resolves nothing.

  The answer holds every call's id but only the rows that are drawn first. The
  rows a "Load more" asks for are resolved when it is pressed (`more/3`) and
  join the answer (`add/2`).
  """

  alias Portfolixir.Clock
  alias Portfolixir.Predictions
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList
  alias PortfolixirWeb.LoadMore

  @type status :: String.t() | nil

  @typedoc "`ids` by the status that keeps them, newest first; `calls` by their id."
  @type answer :: %{
          state: :ok,
          report: map(),
          models: [String.t()],
          ids: %{status() => [integer()]},
          calls: %{integer() => Predictions.resolved_entry()},
          today: Date.t()
        }

  @doc """
  The answer for the filters' author and model; `%{state: :empty}` while no
  prediction is recorded.
  """
  @spec read(map()) :: answer() | %{state: :empty}
  def read(filters) do
    if Predictions.list_predictions(limit: 1) == [] do
      %{state: :empty}
    else
      today = Clock.today()

      entries =
        filters
        |> PredictionCalibration.context_filters()
        |> Predictions.list_with_resolution(today: today)

      kept =
        for status <- [nil | PredictionList.statuses()],
            do: {status, PredictionList.select(entries, status, today)}

      %{
        state: :ok,
        report: Predictions.calibration_of(entries),
        models: Predictions.list_models(),
        ids: Map.new(kept, fn {status, calls} -> {status, Enum.map(calls, &id/1)} end),
        calls:
          kept |> Enum.flat_map(&Enum.take(elem(&1, 1), LoadMore.step())) |> Map.new(&by_id/1),
        today: today
      }
    end
  end

  @doc """
  The newest `count` calls the status keeps, as far as they are loaded without
  a gap: a call may be loaded for another status before those above it are.
  """
  @spec rows(answer(), status(), pos_integer()) :: [Predictions.resolved_entry()]
  def rows(answer, status, count) do
    answer.ids[status]
    |> Enum.take(count)
    |> Enum.map(&answer.calls[&1])
    |> Enum.take_while(& &1)
  end

  @doc "How many calls the status keeps."
  @spec total(answer(), status()) :: non_neg_integer()
  def total(answer, status), do: length(answer.ids[status])

  @doc """
  The step after the list that may show the status's newest `count` calls: how
  many it then may show, and the read for a background task, which answers the
  id of the first new call and those of the new ones that are not loaded yet.
  """
  @spec more(answer(), status(), pos_integer()) ::
          {pos_integer(), (-> {integer() | nil, [Predictions.resolved_entry()]})}
  def more(%{today: today} = answer, status, count) do
    drawn = answer |> rows(status, count) |> length()
    new = answer.ids[status] |> Enum.drop(drawn) |> Enum.take(LoadMore.step())
    missing = Enum.reject(new, &is_map_key(answer.calls, &1))
    first = List.first(new)

    {drawn + LoadMore.step(),
     fn -> {first, Predictions.list_with_resolution([ids: missing], today: today)} end}
  end

  @doc "The answer with `entries` among its loaded calls."
  @spec add(answer(), [Predictions.resolved_entry()]) :: answer()
  def add(answer, entries),
    do: %{answer | calls: Map.merge(answer.calls, Map.new(entries, &by_id/1))}

  defp by_id(entry), do: {id(entry), entry}
  defp id(entry), do: entry.prediction.id
end
