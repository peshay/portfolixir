defmodule Portfolixir.MemoProbe do
  @moduledoc """
  Tells an answer the derived layer's memo gave from one computed for the
  read: `mark!/0` marks what the memo holds, `marked?/1` finds the mark on
  the answer. The memo is one table for the whole run, so a test that reads
  it is `async: false` and starts with `Memo.reset/0`.
  """

  alias Portfolixir.Derived.Memo

  @doc "How many entries the memo holds, by analytic."
  @spec entries() :: %{atom() => pos_integer()}
  def entries, do: Enum.frequencies_by(:ets.tab2list(Memo), &elem(elem(&1, 0), 0))

  @doc """
  Marks every answer the memo holds; a benchmark comparison stands there
  beside the instant of its walk, so its mark goes on the comparison.
  """
  @spec mark!() :: :ok
  def mark! do
    for {key, answer, as_of, _stored} <- :ets.tab2list(Memo),
        do: Memo.put(key, marked(answer), as_of)

    :ok
  end

  defp marked(%{walk: _instant, comparison: comparison} = kept),
    do: %{kept | comparison: marked(comparison)}

  defp marked(answer), do: Map.put(answer, __MODULE__, true)

  @doc "Whether `answer` is one `mark!/0` marked."
  @spec marked?(map()) :: boolean()
  def marked?(answer), do: Map.has_key?(answer, __MODULE__)

  @doc "`answer` without its mark."
  @spec unmarked(map()) :: map()
  def unmarked(answer), do: Map.delete(answer, __MODULE__)

  @doc """
  `answer` without what tells how it was served: its mark, the instant it was
  computed at and its `stale` flag. Two reads of the same records agree on it
  exactly, one from the memo and one computed with the layer off alike.
  """
  @spec figures(map()) :: map()
  def figures(answer) do
    case Map.drop(answer, [__MODULE__, :as_of, :stale]) do
      %{basis: %{computed_at: _instant} = basis} = walk ->
        %{walk | basis: Map.delete(basis, :computed_at)}

      other ->
        other
    end
  end
end
