defmodule Portfolixir.InvisibleText do
  @moduledoc """
  The characters the text rule refuses because nobody sees them, as
  `mcp-server/test/fixtures/invisible-text.json` lists them for the
  application's tests and for the companion's.
  """

  @fixture "mcp-server/test/fixtures/invisible-text.json"

  @doc "Every code point that is refused between two letters."
  @spec refused() :: [char()]
  def refused do
    for [first, last] <- read!("refused"),
        code_point <- code_point(first)..code_point(last)//1,
        do: code_point
  end

  @doc ~s(The texts with their count and their spelling: `"input"`, `"count"`, `"escaped"`.)
  @spec cases() :: [map()]
  def cases, do: read!("cases")

  defp read!(key), do: @fixture |> File.read!() |> Jason.decode!() |> Map.fetch!(key)

  defp code_point("U+" <> hex), do: String.to_integer(hex, 16)
end
