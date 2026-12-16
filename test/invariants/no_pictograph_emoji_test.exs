defmodule Portfolixir.Invariants.NoPictographEmojiTest do
  use ExUnit.Case, async: true

  @moduletag :sweep

  # User story (Sprint 41 plan K1; the owner, 2026-12-15: „Das Pin-Emoji am
  # Widget ist hässlich und passt nicht zum Design“; ADR-0062's amendment
  # of 2026-12-13, the addition of 2026-12-15):
  # As the operator reading the app's glyphs,
  # I want every pictograph drawn in the app's own stroke set
  # (`PortfolixirWeb.AppShell.icon/1`), never as an emoji,
  # so that a mark looks the same on every system and matches the design.
  #
  # Acceptance criteria:
  # - No file under `lib/portfolixir_web/` holds a pictograph emoji
  #   (U+1F300 to U+1FAFF), in markup, in a string or in a comment.
  # - The scan reads every file it polices, and an attack case (the pin
  #   emoji in a line) is refused.

  @range ~r/[\x{1F300}-\x{1FAFF}]/u

  test "no file of the web layer holds a pictograph emoji" do
    files = Path.wildcard("lib/portfolixir_web/**/*.{ex,heex,exs}")

    found =
      for path <- files,
          {line, n} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          pictograph?(line),
          do: "#{path}:#{n}: #{String.trim(line)}"

    assert found == [],
           "pictograph emoji in the web layer; draw the glyph with AppShell.icon/1:\n" <>
             Enum.join(found, "\n")

    assert length(files) > 100, "the scan read only #{length(files)} files"
  end

  test "the scan refuses the pin emoji and passes the stroke set's typography" do
    assert pictograph?("<span aria-hidden=\"true\">📌 </span>")
    assert pictograph?("# „📌 Max“")
    refute pictograph?("„→ 1J“ · ⓘ ⋯ ×")
  end

  defp pictograph?(line), do: Regex.match?(@range, line)
end
