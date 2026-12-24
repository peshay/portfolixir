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
  # - `docs/_includes/screenshot.html` writes a `<figure class="doc-figure">`
  #   with a `<picture>`: a `<source>` of the dark variant for
  #   `prefers-color-scheme: dark` and an `<img>` of the light one, lazy, with
  #   its size and its alt text; the language defaults to the page's.
  # - Every picture a docs page shows through it exists in both themes in the
  #   page's language, and the size the page states is the picture's.
  # - A German page shows the German pictures, an English page the English
  #   ones, and no English caption says its picture shows the German screen.
  # - No docs page and not the README links a single-variant screenshot,
  #   and none is left in `docs/screenshots/`; the tour GIF is the one file
  #   that stays single.
  # - The README (GitHub renders no Liquid) shows each picture as a
  #   `<picture>` with the English pair: a dark `<source>` and a light `<img>`.
  use ExUnit.Case, async: true

  @docs "docs"
  @shots "docs/screenshots"
  @include "docs/_includes/screenshot.html"
  @themes ~w(light dark)
  @variant ~r/\A[a-z0-9-]+\.(de|en)\.(light|dark)\.png\z/
  @singles ~w(tour.gif)

  # Every docs page a reader opens: Markdown and HTML, the built site and the
  # pictures left out, and the include itself (its paths are Liquid).
  defp pages do
    Path.join(@docs, "**/*.{md,html}")
    |> Path.wildcard()
    |> Enum.reject(&String.starts_with?(&1, ["docs/_site/", "docs/screenshots/"]))
    |> Enum.reject(&(&1 == @include))
  end

  defp lang(text) do
    with [_, front] <- Regex.run(~r/\A---\r?\n(.*?)\r?\n---/s, text),
         [_, lang] <- Regex.run(~r/^lang:[ \t]*"?([a-z]{2})"?[ \t]*$/m, front) do
      lang
    else
      _ -> "en"
    end
  end

  defp param(call, key) do
    case Regex.run(~r/\b#{key}="([^"]*)"/, call) do
      [_, value] -> value
      nil -> nil
    end
  end

  # Every `{% include screenshot.html … %}` of every page, with the language
  # it shows.
  defp uses do
    for page <- pages(),
        text = File.read!(page),
        [call] <- Regex.scan(~r/\{%-?\s*include\s+screenshot\.html\b.*?-?%\}/s, text) do
      %{
        page: page,
        name: param(call, "name"),
        lang: param(call, "lang") || lang(text),
        width: param(call, "width"),
        height: param(call, "height"),
        alt: param(call, "alt")
      }
    end
  end

  defp ihdr(path) do
    <<137, "PNG", 13, 10, 26, 10, _length::32, "IHDR", width::32, height::32, _depth, type,
      _rest::binary>> = File.read!(path)

    %{width: width, height: height, type: type}
  end

  test "every screenshot variant is a palette PNG, and each comes in its four variants" do
    files = File.ls!(@shots)
    pngs = Enum.filter(files, &(&1 =~ @variant))
    assert pngs != [], "no screenshot is named <name>.<lang>.<theme>.png"

    for png <- pngs do
      type = ihdr(Path.join(@shots, png)).type
      assert type == 3, "#{png} is colour type #{type}, not a palette (3)"
    end

    names = pngs |> Enum.map(&(&1 |> String.split(".") |> hd())) |> Enum.uniq()

    for name <- names, lang <- ~w(de en), theme <- @themes do
      assert "#{name}.#{lang}.#{theme}.png" in files, "#{name} lacks its #{lang} #{theme} variant"
    end
  end

  test "the include writes a picture with a dark source, a light img, its size and the page's language" do
    include = File.read!(@include)

    assert include =~ ~s(<figure class="doc-figure">)
    assert include =~ "<picture>"
    assert include =~ ~s{media="(prefers-color-scheme: dark)"}
    assert include =~ ~r/<source[^>]*srcset="[^"]*\.dark\.png/s
    assert include =~ ~r/<img[^>]*src="[^"]*\.light\.png/s
    assert include =~ ~s(loading="lazy")
    assert include =~ ~s(alt="{{ include.alt | escape }}")
    assert include =~ ~s(width="{{ shot_width }}" height="{{ shot_height }}")
    assert include =~ "<figcaption>{{ include.caption }}</figcaption>"
    assert include =~ "page.lang | default: 'en'"
  end

  test "every picture a docs page shows exists in both themes in the page's language, at the size it states" do
    uses = uses()
    assert length(uses) >= 20, "the docs pages show their pictures through the include"

    for use <- uses do
      assert use.name =~ ~r/\A[a-z0-9-]+\z/, "#{use.page}: a picture needs its name"
      # An empty alt marks a decorative picture, one the text beside it says.
      assert use.alt != nil, "#{use.page}: #{use.name} needs its alt text, or alt=\"\""

      sizes =
        for theme <- @themes do
          file = Path.join(@shots, "#{use.name}.#{use.lang}.#{theme}.png")
          assert File.exists?(file), "#{use.page} shows #{file}, which does not exist"
          %{width: width, height: height} = ihdr(file)
          {width, height}
        end

      stated = {String.to_integer(use.width || "1440"), String.to_integer(use.height || "900")}

      assert Enum.uniq(sizes) == [stated],
             "#{use.page}: #{use.name}.#{use.lang} is #{inspect(sizes)}, the page states #{inspect(stated)}"
    end
  end

  test "a German page shows the German pictures, an English page the English ones" do
    for use <- uses() do
      expected = if String.starts_with?(use.page, "docs/de/"), do: "de", else: "en"
      assert use.lang == expected, "#{use.page} shows #{use.name} in #{use.lang}"
    end

    for page <- pages(), not String.starts_with?(page, "docs/de/") do
      refute File.read!(page) =~ ~r/in\s+the\s+German\s+interface/i,
             "#{page} calls its English pictures German"
    end
  end

  test "no docs page and not the README links a single-variant screenshot; the tour GIF stays one file" do
    linked =
      for file <- ["README.md" | pages()],
          [_, shot] <-
            Regex.scan(
              ~r{screenshots/([A-Za-z0-9._-]+\.(?:png|gif|jpe?g|webp))},
              File.read!(file)
            ) do
        {file, shot}
      end

    for {file, shot} <- linked do
      assert shot in @singles or shot =~ @variant, "#{file} links the single picture #{shot}"
    end

    assert Enum.reject(File.ls!(@shots), &(&1 =~ @variant)) == @singles
  end

  test "the README shows each picture as a picture with its dark source, in English" do
    readme = File.read!("README.md")
    # The screenshots' pictures; the logo's picture above the badges is the
    # README's own.
    pictures =
      ~r{<picture>.*?</picture>}s
      |> Regex.scan(readme)
      |> List.flatten()
      |> Enum.filter(&(&1 =~ "docs/screenshots/"))

    assert length(pictures) >= 5

    for picture <- pictures do
      assert [_, name] =
               Regex.run(
                 ~r{<img src="docs/screenshots/([a-z0-9-]+)\.en\.light\.png" alt="[^"]+">},
                 picture
               )

      assert picture =~
               ~s{<source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/#{name}.en.dark.png">}

      for theme <- @themes, do: assert(File.exists?(Path.join(@shots, "#{name}.en.#{theme}.png")))
    end
  end

  # The closing act of Sprint 36 (the design critic's finding D1): the
  # Imports look-up page, the features and the start pages showed the demo
  # export dropped a second time, "nothing to book", under captions about
  # the amounts the confirm books; and F3's README no longer showed the
  # Wealth picture its gallery had.
  #
  # Acceptance criteria:
  # - Every screenshot in `docs/screenshots/` is shown by a docs page or the
  #   README; a picture nothing shows is not kept (or taken again).
  # - The Imports look-up page shows the preview the first-import guide
  #   shows: a first import, with the amounts its caption names.
  test "every screenshot is shown somewhere, and the Imports page shows a first import" do
    readme = File.read!("README.md")
    shown = MapSet.new(uses(), & &1.name)

    for file <- File.ls!(@shots), Regex.match?(@variant, file) do
      [name | _] = String.split(file, ".")

      assert MapSet.member?(shown, name) or readme =~ "docs/screenshots/#{name}.",
             "#{file} is shown by no docs page and not by the README"
    end

    guide = uses() |> Enum.filter(&(&1.page == "docs/guides/first-import.md"))
    preview = Enum.find(guide, &(&1.name =~ "preview"))
    assert preview, "the first-import guide shows no preview"

    for page <- ["docs/handbook/imports.md", "docs/de/handbook/imports.md"] do
      [first | _] = Enum.filter(uses(), &(&1.page == page))
      assert first.name == preview.name, "#{page} shows #{first.name}, not the first import"
    end
  end
end
