defmodule Portfolixir.RegistryAssertions do
  @moduledoc """
  A gate's register compared with what its scan found: a gate that lets a thing
  pass only where it is registered fails for one that is not, for an entry
  whose thing is gone, and for an entry without a written reason.
  """

  import ExUnit.Assertions

  @doc """
  Asserts that `registry` (`entry => reason`) names each of `found` and nothing
  else, each with a reason. `label` says what is registered, in the plural.
  """
  @spec assert_registry(Enumerable.t(), %{term() => String.t()}, String.t()) :: :ok
  def assert_registry(found, registry, label) do
    for {entry, reason} <- registry do
      assert is_binary(reason) and String.length(reason) > 20,
             "#{label}: #{inspect(entry)} needs a written reason"
    end

    found = MapSet.new(found)
    registered = registry |> Map.keys() |> MapSet.new()

    assert MapSet.subset?(found, registered),
           "Unregistered #{label} — register each with its reason:\n" <>
             lines(MapSet.difference(found, registered))

    assert MapSet.subset?(registered, found),
           "Stale #{label} registry entries — remove them:\n" <>
             lines(MapSet.difference(registered, found))

    :ok
  end

  defp lines(entries), do: entries |> Enum.sort() |> Enum.map_join("\n", &inspect/1)
end
