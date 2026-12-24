defmodule Portfolixir.DocsLookupPagesTest do
  use ExUnit.Case, async: true

  @parts %{
    "en" => ["What you see here", "What you can do", "How it is calculated"],
    "de" => ["Was du hier siehst", "Was du tun kannst", "So wird gerechnet"]
  }

  # What a person reads first names no code: the agent's calls, the issue
  # trail and the decision records belong to the folded rules.
  @not_for_people [
    {~r/`|^\s*~~~|<(?:code|pre)\b|^(?: {4}|\t)\S/m, "code"},
    {~r/(?<![\w\/])#\d+/, "an issue number"},
    {~r/\bADR[- ]?\d/, "an ADR number"},
    {~r/\bPortfolixir\.[A-Z]/, "a module"},
    {~r/\b[a-z_]+[?!]?\/\d\b/, "a function"},
    {~r/\/api\/v1/, "an API route"},
    {~r/\bportfolixir\.[a-z_]+\.[a-z_]+/, "an MCP tool"},
    {~r/\bPORTFOLIXIR_[A-Z_]+/, "an environment variable"},
    {~r/\bSprint \d/, "a sprint"}
  ]

  # User story (Sprint 36 R2, board 03 A):
  # As a person who opens a look-up page to understand a screen,
  # I want every look-up page in the same three parts — what I see, what I
  # can do, how it is calculated — with the rules folded at the end,
  # so that I read the first two in a minute and open a rule only when I
  # want to check a figure.
  #
  # Acceptance criteria:
  # - Every page under docs/handbook/ and docs/de/handbook/ has exactly the
  #   three h2s of its language, in order, and no other h2.
  # - The first part shows the screen (the screenshot include); the second
  #   lists at least three tasks, each a link.
  # - The first two parts name no code, function, module, API route, MCP
  #   tool, environment variable, issue, ADR or sprint: not in a fenced
  #   block, not in a picture's caption. A link's target is no text.
  # - Every heading of the moved rules stands under the third part, one
  #   level down, and the layout loads the script that folds them.
  test "every look-up page has its three parts in order, the first two for people" do
    pages = Path.wildcard("docs/handbook/*.md") ++ Path.wildcard("docs/de/handbook/*.md")
    assert length(pages) == 28

    for path <- pages do
      language = if String.starts_with?(path, "docs/de/"), do: "de", else: "en"
      assert {path, problems(File.read!(path), language)} == {path, []}
    end

    layout = File.read!("docs/_layouts/docs.html")
    assert layout =~ "docs-fold.js"
    assert File.exists?("docs/assets/docs-fold.js")
  end

  # The check above, attacked: a sound page changed in one place (the test
  # review, G-111, G-112).
  test "a look-up page that is not for people first is refused" do
    page = """
    ---
    title: Quotes
    ---

    ## What you see here

    The closes of a security, undetermined ones first.

    {% include screenshot.html name="quotes" alt="The page" caption="The closes" %}

    ## What you can do

    - [Fetch a close](/guides/targets.html#961)
    - [Read a close](#closes)
    - [Correct a close](#closes)

    ## How it is calculated

    ### Closes

    ```bash
    ## a comment
    curl "$PORTFOLIXIR_URL/api/v1/quotes"
    ```
    """

    assert problems(page, "en") == []

    code = "the first two parts name code"
    issue = "the first two parts name an issue number"

    for {what, text, changed, problem} <- [
          {"a call in a fence", "## How it is calculated\n",
           "```bash\ncurl localhost\n```\n\n## How it is calculated\n", code},
          {"a call in a fence of tildes", "## How it is calculated\n",
           "~~~\ncurl localhost\n~~~\n\n## How it is calculated\n", code},
          {"an indented call", "## How it is calculated\n",
           "    curl localhost\n\n## How it is calculated\n", code},
          {"code in a caption", "caption=\"The closes\"", "caption=\"The `closes`\"", code},
          {"an issue in parentheses", "ones first.", "ones first (#961).", issue},
          {"an issue in a sentence", "ones first.", "ones first since #961.", issue},
          {"no picture", ~r/\{%.*%\}/, "", "the first part shows no screen"},
          {"two tasks", "- [Read a close](#closes)\n", "",
           "the second part lists fewer than three tasks"},
          {"no rule", "### Closes", "Closes", "no rule stands under the third part"},
          {"a text before the first part", "## What you see here",
           "Hello.\n\n## What you see here", "a text stands before the first part"},
          {"a part too many", "### Closes", "## Closes",
           "the h2s are not the three parts of a look-up page"}
        ] do
      changed = String.replace(page, text, changed, global: false)
      assert {what, problems(changed, "en")} == {what, [problem]}
    end
  end

  # What a page breaks of the rules above. Only the headings are read without
  # the fenced blocks, where a `## ` is no heading.
  defp problems(markdown, language) do
    [first, second, third] = Map.fetch!(@parts, language)
    unfenced = String.replace(markdown, ~r/^```.*?^```/ms, "")

    if Regex.scan(~r/^## (.+)$/m, unfenced, capture: :all_but_first) ==
         [[first], [second], [third]] do
      [front, rest] = String.split(markdown, "\n## #{first}\n", parts: 2)
      [see, rest] = String.split(rest, "\n## #{second}\n", parts: 2)
      [can_do, rules] = String.split(rest, "\n## #{third}\n", parts: 2)

      visible = String.replace(see <> "\n" <> can_do, ~r/\]\([^)\s]*\)/, "]")
      tasks = Regex.scan(~r/^- \[[^\]]+\]\([^)\s]+\)$/m, can_do)

      missing =
        for {true, problem} <- [
              {not (front =~ ~r/\A---\n.*\n---\s*\z/s), "a text stands before the first part"},
              {not (see =~ "{% include screenshot.html"), "the first part shows no screen"},
              {length(tasks) < 3, "the second part lists fewer than three tasks"},
              {not (rules =~ ~r/^### /m), "no rule stands under the third part"}
            ],
            do: problem

      named =
        for {pattern, what} <- @not_for_people,
            visible =~ pattern,
            do: "the first two parts name #{what}"

      missing ++ named
    else
      ["the h2s are not the three parts of a look-up page"]
    end
  end
end
