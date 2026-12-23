defmodule Portfolixir.DocsHandbookTest do
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  # The pages are written outside the repository, so the test never leaves
  # a tracked-looking directory behind.
  setup do
    root = Path.join(System.tmp_dir!(), "docs-handbook-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    %{tmp_dir: root}
  end

  # User story (Sprint 36 S1):
  # As the maintainer whose docs tests pin the handbook's sentences,
  # I want the tests to read the handbook as the set of its pages,
  # so that cutting the one long page into a page per screen moves the text
  # without breaking a test that only cared what the handbook says.
  #
  # Acceptance criteria:
  # - With no page under docs/handbook/, the handbook is today's single file.
  # - With pages, the handbook is every page of its language in the order
  #   their `order:` front matter gives, so a sentence moved to a second page
  #   is still found, and found after the text that preceded it.
  # - The German handbook reads docs/de/handbook/ the same way.
  # - Any other path reads as the file itself.
  test "the handbook reads as its pages, in their order, once it is cut", %{tmp_dir: root} do
    write(root, "docs/product-documentation.md", """
    ---
    layout: docs
    ---

    ## Securities

    A security has an asset class.

    ## Imports

    A preview comes before the import.
    """)

    assert DocsHandbook.read!("docs/product-documentation.md", root) =~
             "A security has an asset class."

    write(root, "docs/handbook/imports.md", """
    ---
    layout: docs
    order: 2
    ---

    ## Imports

    A preview comes before the import.
    """)

    write(root, "docs/handbook/securities.md", """
    ---
    layout: docs
    order: 1
    ---

    ## Securities

    A security has an asset class.
    """)

    write(root, "docs/product-documentation.md", "an index of the pages\n")

    handbook = DocsHandbook.read!("docs/product-documentation.md", root)

    assert handbook =~ "A security has an asset class."
    assert handbook =~ "A preview comes before the import."
    refute handbook =~ "an index of the pages"

    {securities, _} = :binary.match(handbook, "## Securities")
    {imports, _} = :binary.match(handbook, "## Imports")
    assert securities < imports

    write(root, "docs/de/handbook/importe.md", "---\norder: 1\n---\n\n## Importe\n")
    assert DocsHandbook.read!("docs/de/product-documentation.md", root) =~ "## Importe"

    write(root, "docs/features.md", "the features\n")
    assert DocsHandbook.read!("docs/features.md", root) == "the features\n"
  end

  # A page without its order would land wherever the file system lists it,
  # and a section test that reads "from this heading to the next" would then
  # pass or fail by chance.
  test "a handbook page without its order is refused", %{tmp_dir: root} do
    write(root, "docs/product-documentation.md", "an index\n")
    write(root, "docs/handbook/news.md", "---\nlayout: docs\n---\n\n## News\n")

    assert_raise ArgumentError, ~r/news\.md.*order/, fn ->
      DocsHandbook.read!("docs/product-documentation.md", root)
    end
  end

  # User story:
  # As the author of a table of statements the documentation must make,
  # I want the table read against the pages and every sentence that fails
  # named by its page and its section,
  # so that one run says everything a rewritten page lost.
  test "a table of statements names every sentence that does not hold" do
    page = "docs/features.md"
    section = "### Non-goals today"

    assert DocsHandbook.states!([
             {page,
              says: ["no order-placing broker connection"], gone: [~r/a hosted (?!service)/]},
             {page, under: section, says: ["No automatic trading"]}
           ]) == :ok

    error =
      assert_raise ExUnit.AssertionError, fn ->
        DocsHandbook.states!([
          {page, says: ["trades by itself", ~r/no \d+ apps/], gone: ["no advice"]},
          {page, under: section, says: ["`first_setup`"]},
          {page, under: "### Prices", says: ["free"]}
        ])
      end

    assert String.split(error.message, "\n") == [
             "docs/features.md does not say: trades by itself",
             "docs/features.md does not say: ~r/no \\d+ apps/",
             "docs/features.md still says: no advice",
             "docs/features.md, ### Non-goals today, does not say: `first_setup`",
             "docs/features.md has no heading ### Prices"
           ]
  end

  # User story (Sprint 29 H9, #1450; FR-58, ADR-0059 §11, ADR-0060 §11):
  # As the operator who reads the handbook after the halving cycles were
  # built,
  # I want it to describe binding a chain, the health line, the chart, the
  # band, the dashboard card and the privacy mode as the screen names them,
  # in English and German,
  # so that I can bind a security and read the band for what it is, an analog
  # band with its n and both ends, never a forecast, without reading code.
  #
  # Acceptance criteria:
  # - The handbooks describe the cycles on the chart with each label as the
  #   screen spells it in that language, the own URL's rules, what rebinding
  #   deletes, the dashboard card and the privacy mode, and link the API
  #   section.
  test "the handbooks describe the halving cycles as the screen names them" do
    labels = [
      "Edit",
      "Halving chain",
      "None",
      "Read now",
      "Cycles",
      {"halving cycles", "Timeline"},
      {"halving cycles", "Aligned"},
      "Segments",
      "Top ↔ low",
      "Top – top",
      "Low – low",
      {"chart range", "Cycle"},
      "both ways",
      "Bands and their parts",
      "Where the ways agree",
      "Next low",
      "Next top",
      {"halving cycles", "open"},
      {"halving cycles", "running"},
      {"halving cycles", "reached"},
      {"halving cycles", "missed"},
      {"halving cycles", "provisional"},
      "Open in chart →",
      "Halving"
    ]

    en =
      DocsHandbook.section!(
        "docs/product-documentation.md",
        "### Halving cycles on the chart (ADR-0059, ADR-0060)",
        "### Bonds: master data"
      )

    de =
      DocsHandbook.section!(
        "docs/de/product-documentation.md",
        "### Halving-Zyklen im Chart (ADR-0059, ADR-0060)",
        "### Anleihen: Stammdaten"
      )

    assert missing(en, Enum.map(labels, &label("en", &1))) == []
    assert missing(de, Enum.map(labels, &label("de", &1))) == []

    assert missing(en, [
             "`PORTFOLIXIR_BITCOIN_ESPLORA_URL`",
             "`https`",
             "replaces both",
             "home network",
             "deletes its halving events",
             "The journal keeps every deleted row",
             "once per 10 minutes",
             "24 hours",
             "maximum drawdown",
             "not a forecast",
             "never a single date or price",
             "n and both ends",
             "‹Name› cycle",
             "**Privacy mode**",
             "integration/api-and-mcp.html#halving-cycles-and-the-chain-source-fr-58-adr-0059-adr-0060",
             "gives no advice"
           ]) == []

    assert missing(de, [
             "`PORTFOLIXIR_BITCOIN_ESPLORA_URL`",
             "`https`",
             "ersetzt sie beide",
             "Heimnetz",
             "löscht seine Halving-Termine",
             "Das Journal behält jede gelöschte Zeile",
             "einmal je 10 Minuten",
             "24 Stunden",
             "maximalen Drawdowns",
             "keine Prognose",
             "nie ein einzelnes Datum oder ein einzelner Kurs",
             "n und beiden Enden",
             "‹Name›-Zyklus",
             "**Privatsphäre-Modus**",
             "integration/api-and-mcp.html#halving-zyklen-und-die-kettenquelle-fr-58-adr-0059-adr-0060",
             "gibt keinen Rat"
           ]) == []
  end

  # User story (Sprint 29 H9, #1450):
  # As the operator who hides the amounts before showing the screen,
  # I want the handbook's privacy-mode passage to name every surface that
  # keeps its figures,
  # so that I know what a guest still reads.
  test "the privacy-mode passage names what the mode covers" do
    names = %{en: ["halving cycles"], de: ["Halving-Zyklen"]}

    en =
      DocsHandbook.section!(
        "docs/product-documentation.md",
        "### Privacy mode",
        "## Audit Journal"
      )

    de =
      DocsHandbook.section!(
        "docs/de/product-documentation.md",
        "### Privatsphäre-Modus",
        "## Audit-Journal"
      )

    assert missing(en, names.en) == []
    assert missing(de, names.de) == []
  end

  defp missing(text, sentences), do: Enum.reject(sentences, &String.contains?(text, &1))

  # A label as the screen spells it in `locale`, set in bold.
  defp label(locale, label) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      text =
        case label do
          {context, msgid} -> Gettext.pgettext(PortfolixirWeb.Gettext, context, msgid)
          msgid -> Gettext.gettext(PortfolixirWeb.Gettext, msgid)
        end

      "**#{String.trim_trailing(text, " →")}**"
    end)
  end

  defp write(root, path, content) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end
end
