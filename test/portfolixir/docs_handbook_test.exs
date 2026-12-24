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

  defp write(root, path, content) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end
end
