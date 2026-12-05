defmodule Portfolixir.DocsLookupPagesTest do
  use ExUnit.Case, async: true

  @parts %{
    "en" => ["What you see here", "What you can do", "How it is calculated"],
    "de" => ["Was du hier siehst", "Was du tun kannst", "So wird gerechnet"]
  }

  # What a person reads first names no code: the agent's calls, the issue
  # trail and the decision records belong to the folded rules.
  @not_for_people [
    {~r/`/, "code"},
    {~r/(?<![\w\/(])#\d+/, "an issue number"},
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
  #   tool, environment variable, issue, ADR or sprint (link targets aside).
  # - Every heading of the moved rules stands under the third part, one
  #   level down, and the layout loads the script that folds them.
  test "every look-up page has its three parts in order, the first two for people" do
    pages = Path.wildcard("docs/handbook/*.md") ++ Path.wildcard("docs/de/handbook/*.md")
    assert length(pages) == 28

    for path <- pages do
      lang = if String.starts_with?(path, "docs/de/"), do: "de", else: "en"
      [first, second, third] = Map.fetch!(@parts, lang)
      text = path |> File.read!() |> prose()

      assert Regex.scan(~r/^## (.+)$/m, text, capture: :all_but_first) ==
               [[first], [second], [third]],
             "#{path}: the h2s are not the three parts of a look-up page"

      [before_rules, rules] = String.split(text, "\n## #{third}\n", parts: 2)
      [_front, for_people] = String.split(before_rules, "\n## #{first}\n", parts: 2)
      [see, can_do] = String.split(for_people, "\n## #{second}\n", parts: 2)

      assert see =~ "{% include screenshot.html", "#{path}: the first part shows no screen"

      tasks = Regex.scan(~r/^- \[[^\]]+\]\([^)\s]+\)$/m, can_do)
      assert length(tasks) >= 3, "#{path}: the second part lists fewer than three tasks"

      visible =
        for_people
        |> String.replace(~r/\]\([^)\s]*\)/, "]")
        |> String.replace(~r/\{%.*?%\}/s, "")

      for {pattern, what} <- @not_for_people do
        refute visible =~ pattern, "#{path}: the first two parts name #{what}"
      end

      assert rules =~ ~r/^### /m, "#{path}: no rule stands under the third part"
    end

    layout = File.read!("docs/_layouts/docs.html")
    assert layout =~ "docs-fold.js"
    assert File.exists?("docs/assets/docs-fold.js")
  end

  # The page's text with fenced code taken out, so a `## ` inside code is no
  # heading.
  defp prose(markdown), do: String.replace(markdown, ~r/```.*?```/s, "")
end
