defmodule Portfolixir.Invariants.QuoteSyncReasonsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceValues

  @sync "lib/portfolixir/catalog/quote_sync.ex"
  @page "lib/portfolixir_web/live/securities_live.ex"

  # User story (#1033, #1410):
  # As the operator who synced one security,
  # I want every reason that stores nothing to have a sentence,
  # so that a reason added later does not reach me as the code's term, which
  # the page prints for one it does not know.
  #
  # Acceptance criteria:
  # - Every reason QuoteSync's source skips a security for has a clause of its
  #   own in the page's `sync_reason/1`. The retired security is the one
  #   exception: only the full run leaves it out, and that one counts.
  # - A reason without a clause is named, and so is one the reading does not
  #   follow.
  # - What each sentence says is securities_quote_sync_test.exs.
  test "every reason a sync skips a security for has a sentence" do
    assert without_sentence(LibSource.read!(@sync), LibSource.read!(@page)) == [:retired]

    sync = """
    defmodule Sync do
      @skip_reasons [:missing_ticker, :market_closed]

      def sync(security) do
        case stop_reason(security) do
          nil -> fetch(security)
          reason -> result(security, :skipped, reason)
        end
      end

      defp stop_reason(security) do
        cond do
          security.feed == "MANUAL" -> :manual_feed
          security.is_retired -> :retired
          true -> nil
        end
      end

      defp fetch(security) do
        case Provider.fetch(security) do
          {:error, reason} when reason in @skip_reasons -> result(security, :skipped, reason)
          {:error, other} -> result(security, :error, other)
        end
      end

      defp store(security, {:error, any}), do: result(security, :skipped, any)
    end
    """

    page = """
    defmodule Page do
      defp sync_reason(reason) when reason in [:manual_feed, :retired], do: "By hand."
      defp sync_reason(:missing_ticker), do: "No ticker."
      defp sync_reason(reason), do: inspect(reason)
    end
    """

    assert without_sentence(sync, page) == [:market_closed, "any"]
  end

  defp without_sentence(sync, page), do: skip_reasons(sync) -- sentences(page)

  # What the source hands to `result(security, :skipped, reason)`. A reason a
  # clause takes from a closed list (`when reason in @list`) stands for each
  # of that list; one the reading does not follow stands as it is written.
  defp skip_reasons(source) do
    tree = LibSource.parse!(source)

    for {_name, _head, body} = function <- LibSource.defs(tree),
        {:result, _, [_security, :skipped, reason | _]} <- LibSource.nodes(body),
        {value, _function} <- SourceValues.of(reason, function, tree),
        reason <- listed(value, function, tree),
        reason != nil,
        uniq: true,
        do: reason
  end

  defp listed({name, _, context} = variable, {_, _, body} = function, tree)
       when is_atom(context) do
    lists =
      for {:in, _, [{^name, _, _}, list]} <- LibSource.nodes(body),
          {reasons, _function} <- SourceValues.of(list, function, tree),
          do: reasons

    if lists == [], do: [Macro.to_string(variable)], else: Enum.concat(lists)
  end

  defp listed(reason, _function, _tree), do: [reason]

  # The reasons the clauses of `sync_reason/1` name, alone or in a list.
  defp sentences(source) do
    for {:sync_reason, head, _body} <- source |> LibSource.parse!() |> LibSource.defs(),
        reason <- named(head),
        do: reason
  end

  defp named({:when, _, [_head, {:in, _, [_reason, reasons]}]}) when is_list(reasons), do: reasons
  defp named({:sync_reason, _, [reason]}) when is_atom(reason), do: [reason]
  defp named(_head), do: []
end
