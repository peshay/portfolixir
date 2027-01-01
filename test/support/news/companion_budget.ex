defmodule PortfolixirWeb.CompanionBudget do
  @moduledoc """
  What a news read costs the agent that asks for it (ADR-0056 §9 and the
  amendment of 2026-11-08, C5): characters / 4 of the answer as the companion
  hands it on, counted in code points, every invisible character spelled
  `[U+XXXX]` (ADR-0054 §4) and every id, count and tier at its widest (closing
  act of Sprint 28, AG1), so that no budget holds only while the ids are small.

  The worst cases are also files under `mcp-server/test/fixtures/news-budget/`,
  which the companion's own tests run through `callTool` and count again.
  """

  import ExUnit.Assertions, only: [assert: 2]

  alias Portfolixir.Input.Text

  @fixtures Path.expand("../../../mcp-server/test/fixtures/news-budget", __DIR__)

  # The widest an id (a bigint) and a count (an integer column) are, and the
  # widest tier's name.
  @id "9223372036854775807"
  @count "2147483647"
  @tier "secondary"
  @time "2026-11-08T09:00:00Z"
  @tag "AAAAAAAAAAAAAAAAAAAAAA"

  # What is replaced keeps the JSON's shape, and the width of what is signed: a
  # digest's cursor (position and tag) and its page token (two positions, a
  # row's place, the prompt version's mark and tag).
  @widest [
    {~r/\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z/, @time},
    {~r/"(count|quiet|hidden|unlabeled|unassigned|ambiguous|more)":\d+/, ~s("\\1":#{@count})},
    {~r/"tier":"\w+"/, ~s("tier":"#{@tier}")},
    {~r/~\d+"/, ~s(~#{@id}")},
    {~r/"cursor":"\d{10}~[A-Za-z0-9_-]{22}"/, ~s("cursor":"1762592400~#{@tag}")},
    {~r/"next_page":"\d{10}~\d{10}~\d\.\d\.\d{16}\.\d+~(-|[0-9.]+)~[\w-]{4}~[\w-]{22}"/,
     ~s("next_page":"1762592400~1762592400~3.3.1762592400000000.#{@id}~-~AAAA~#{@tag}")}
  ]

  @doc """
  The tokens the JSON text `json` costs the agent at its widest, every id
  reading as `id`: the widest a bigint is, unless the caller names another.
  """
  @spec tokens(String.t(), String.t()) :: float()
  def tokens(json, id \\ @id) when is_binary(json) and is_binary(id),
    do: (json |> widest(id) |> Text.escape_invisible() |> String.length()) / 4

  @doc """
  The JSON text `json` as `tokens/2` counts it is the file `name` the
  companion's tests measure. `PORTFOLIXIR_WRITE_NEWS_BUDGET=1` writes the file
  instead: in ASCII, so that it holds no raw invisible character, which the
  pre-commit hooks refuse.
  """
  @spec fixture!(String.t(), String.t(), String.t()) :: true
  def fixture!(name, json, id \\ @id) when is_binary(name) and is_binary(json) do
    path = Path.join(@fixtures, name <> ".json")

    text =
      json
      |> widest(id)
      |> Jason.decode!()
      |> Jason.encode!(pretty: true, escape: :unicode_safe)
      |> Kernel.<>("\n")

    if System.get_env("PORTFOLIXIR_WRITE_NEWS_BUDGET") == "1", do: File.write!(path, text)

    assert File.read!(path) == text,
           "#{path} no longer matches the server's answer: regenerate it with " <>
             "PORTFOLIXIR_WRITE_NEWS_BUDGET=1 and rerun the companion's tests"
  end

  @doc """
  The `n`th host of 253 characters, the most a name holds, spelled with
  `letter`. A test holds the tier lock of a host it rates until it ends, so no
  file rates a host another file uses: each file that rates one takes a letter
  of its own.
  """
  @spec long_host(String.t(), pos_integer()) :: String.t()
  def long_host(<<_letter>> = letter, n) do
    label = String.duplicate(letter, 63)

    Enum.join(
      [label, label, label, String.pad_trailing("#{letter}#{n}", 53, "x"), "example"],
      "."
    )
  end

  defp widest(json, id) do
    json = String.replace(json, ~r/"(\w*id)":\d+/, ~s("\\1":#{id}))

    Enum.reduce(@widest, json, fn {pattern, replacement}, text ->
      String.replace(text, pattern, replacement)
    end)
  end
end
