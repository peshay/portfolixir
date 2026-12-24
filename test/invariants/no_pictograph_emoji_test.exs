defmodule Portfolixir.Invariants.NoPictographEmojiTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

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
  # - No source, catalog or stylesheet holds a character a system draws as a
  #   colour emoji, nor one the emoji selector turns into one, whether it stands
  #   there or is written by its number. The typographic marks (✓ ★ ⚠ ⓘ) are
  #   drawn by the font and stay.
  # - The scan reads every file it polices, and finds the pin emoji in a line.

  @files [
    "lib/**/*.{ex,heex,exs}",
    "priv/gettext/**/*.{po,pot}",
    "priv/static/*.{css,js,svg}"
  ]

  # Unicode 17's Emoji_Presentation; from U+1F300 on the blocks of pictographs
  # whole; and any character before the emoji selector U+FE0F.
  @characters ~w(
    231A 231B 23E9-23EC 23F0 23F3 25FD 25FE 2614 2615 2648-2653 267F 2693 26A1 26AA 26AB 26BD
    26BE 26C4 26C5 26CE 26D4 26EA 26F2 26F3 26F5 26FA 26FD 2705 270A 270B 2728 274C 274E
    2753-2755 2757 2795-2797 27B0 27BF 2B1B 2B1C 2B50 2B55 1F004 1F0CF 1F18E 1F191-1F19A
    1F1E6-1F1FF 1F201 1F21A 1F22F 1F232-1F236 1F238-1F23A 1F250 1F251 1F300-1FAFF FE0F
  )
  @emoji ~r/[#{Enum.map_join(@characters, &String.replace(&1, ~r"\w+", "\\x{\\0}"))}]/u

  # Texts that hold one today, each to be reworded.
  @open %{
    "➕ New category…" => "the option that adds a category; to be said with a plain “+”",
    "➕ Neue Kategorie…" => "the same option in German; to be said with a plain “+”"
  }

  test "no source, catalog or stylesheet holds a pictograph emoji" do
    files = Enum.map(@files, &Path.wildcard/1)
    assert [sources, [_ | _], [_ | _]] = files
    assert length(sources) > 100, "the scan read only #{length(sources)} sources"

    found =
      for path <- List.flatten(files),
          text = File.read!(path),
          pictograph?(text),
          {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
          pictograph?(line),
          emoji <- open_or_place(line, "#{path}:#{n}: #{String.trim(line)}"),
          do: emoji

    assert_registry(found, @open, "pictograph emoji (draw the glyph with AppShell.icon/1)")
  end

  test "an emoji is found by any spelling, the typographic marks are none" do
    for line <- [
          ~s(<span aria-hidden="true">📌 </span>),
          "# „📌 Max“",
          "✅ Fertig",
          "❌ ⭐ ➕",
          "✎\u{FE0F} Umbenennen",
          ~S|gettext("\u2705 Done")|,
          ~S("\u{1F4CC}"),
          ~S(this.el.textContent = "\uD83D\uDCCC";),
          "<span>&#x2705;</span>",
          "<span>&#9989;</span>",
          ~S(content: "\2b50";)
        ] do
      assert pictograph?(line), line
    end

    refute pictograph?("„→ 1J“ · ⓘ ⋯ × ✓ ✗ ★ ☆ ⚠ ▲ ▾ ✎ ↔ &#8230; \\u00A0")
    assert open_or_place("➕ New category… ✅", "place") == ["➕ New category…", "place"]
  end

  # The open texts a line holds, and the line's place where an emoji is left.
  defp open_or_place(line, place) do
    open = @open |> Map.keys() |> Enum.filter(&String.contains?(line, &1))
    if pictograph?(String.replace(line, open, "")), do: open ++ [place], else: open
  end

  defp pictograph?(text), do: Regex.match?(@emoji, text <> numbered(text))

  # The characters a text writes by number: in a string of Elixir or a script,
  # in markup, in a stylesheet. A script's pair starts with U+D83C to U+D83E.
  defp numbered(text) do
    for [_ | digits] <- Regex.scan(~r/(?:\\u?\{?|#x)([0-9a-f]{4,6})|&#(\d{4,6});/i, text),
        into: "" do
      case digits do
        [hex] -> hex |> String.to_integer(16) |> character()
        ["", decimal] -> decimal |> String.to_integer() |> character()
      end
    end
  end

  defp character(pair) when pair in 0xD83C..0xD83E, do: "\u{1F300}"
  defp character(point) when point in 0xD800..0xDFFF or point > 0x10FFFF, do: ""
  defp character(point), do: <<point::utf8>>
end
