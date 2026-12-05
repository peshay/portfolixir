defmodule Portfolixir.DocsScreenshotsTest do
  # User story (Sprint 36 F1, idea I37; the plan's D-1 item 5, "Every page
  # shows its pictures in the reader's theme and language"):
  # As a reader of the docs, I want each picture of the app in the theme my
  # system shows and in the language of the page I read, so that a German
  # page shows the German screen and a dark page no white glare.
  #
  # Acceptance criteria:
  # - Every screenshot comes in four variants, `<name>.<lang>.<theme>.png`:
  #   German and English, light and dark.
  # - Every variant is a palette PNG (colour type 3, 256 colours at most),
  #   read from its IHDR chunk, so the four variants cost about what one
  #   full-colour picture did.
  use ExUnit.Case, async: true

  @shots "docs/screenshots"
  @themes ~w(light dark)
  @variant ~r/\A[a-z0-9-]+\.(de|en)\.(light|dark)\.png\z/

  test "every screenshot variant is a palette PNG, and each comes in its four variants" do
    files = File.ls!(@shots)
    pngs = Enum.filter(files, &(&1 =~ @variant))
    assert pngs != [], "no screenshot is named <name>.<lang>.<theme>.png"

    for png <- pngs do
      <<137, "PNG", 13, 10, 26, 10, _length::32, "IHDR", _width::32, _height::32, _depth, type,
        _rest::binary>> = File.read!(Path.join(@shots, png))

      assert type == 3, "#{png} is colour type #{type}, not a palette (3)"
    end

    names = pngs |> Enum.map(&(&1 |> String.split(".") |> hd())) |> Enum.uniq()

    for name <- names, lang <- ~w(de en), theme <- @themes do
      assert "#{name}.#{lang}.#{theme}.png" in files, "#{name} lacks its #{lang} #{theme} variant"
    end
  end
end
