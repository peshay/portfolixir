defmodule Portfolixir.NewsDocsTest do
  # What the handbook, the agent pages and the configuration say of the news
  # layer (ADR-0056 §7, §10, A2). Each page is read once.
  use ExUnit.Case, async: true

  import Portfolixir.DocsHandbook, only: [text!: 1]

  # User story (#1420; ADR-0056 §7, §10, A2):
  # As the operator who reads the handbook, or the agent that reads the API
  # reference,
  # I want the handbook to describe the news page, the security's tab, the
  # pins and the labeller as the screen names them, in English and German,
  # and the configuration I copy to name the labeller's profile,
  # so that I can find, use and set up the news layer without reading code.
  #
  # Acceptance criteria:
  # - The EN and DE news pages name the page, its three tabs, „Zuordnen“,
  #   „Ins Research-Log“ and its save, the label's „maschinell“ and „ohne
  #   Einordnung“, „übernommen“ and „Notizen anzeigen“, each as the screen
  #   spells it in that language.
  # - Both say that feeds and sources are registered through the API and the
  #   companion and only shown on the page, and how a labeller runs: its own
  #   named token in PORTFOLIXIR_API_TOKENS, the label profile, and that the
  #   model never holds the token (ADR-0056 §7).
  # - The securities pages count the detail pane's eleven tabs.
  # - "Connect an agent" and the deployment guide (EN, DE) list the label
  #   profile; .env.example and both Compose files name it in their comment.
  # - The API references (EN, DE) describe news.registry among the MCP
  #   tools and the label profile beside the three agent profiles.
  test "the handbooks describe the news page, the tab, the pins and the labeller, EN and DE" do
    labels = [
      "News",
      "Reports",
      "Feeds",
      "Sources",
      "Assign",
      "To the research log",
      "Save to the research log",
      "machine-made",
      "no label",
      {"news story", "kept"},
      "Show notes",
      "Show transactions"
    ]

    assert missing([
             {"docs/handbook/news.md",
              Enum.map(labels, &label("en", &1)) ++
                [
                  "registered, changed and removed through the API and the companion",
                  "the page shows them and edits neither",
                  "`PORTFOLIXIR_API_TOKENS`",
                  "`PORTFOLIXIR_MCP_PROFILE=label`",
                  "the model never holds the token",
                  "opening the page moves no agent's position"
                ]},
             {"docs/de/handbook/news.md",
              Enum.map(labels, &label("de", &1)) ++
                [
                  "über die API und den Begleitdienst angelegt, geändert und entfernt",
                  "die Seite zeigt sie und bearbeitet keins von beiden",
                  "`PORTFOLIXIR_API_TOKENS`",
                  "`PORTFOLIXIR_MCP_PROFILE=label`",
                  "das Modell hält das Token nie",
                  "das Öffnen der Seite verschiebt keine Leseposition eines Agenten"
                ]},
             {"docs/handbook/securities.md", ["the eleven tabs"]},
             {"docs/de/handbook/securities.md", ["die elf Reiter"]}
           ]) == []
  end

  test "the configuration and the agent pages name the labeller's profile" do
    assert missing([
             {"docs/integration/connect-an-agent.md",
              ["| `label` |", "`read`, `book`, `full` or `label`"]},
             {"docs/de/integration/connect-an-agent.md",
              ["| `label` |", "`read`, `book`, `full` oder `label`"]},
             {"docs/home-deployment.md", ["`label` (the news labeller's two tools"]},
             {"docs/de/home-deployment.md", ["`label` (die zwei Tools des News-Labellers"]},
             {".env.example", ["read, book, full or label"]},
             {"docker-compose.yml", ["read, book, full or label"]},
             {"docker-compose.dev.yml", ["read, book, full or label"]},
             {"docs/integration/api-and-mcp.md",
              ["A fourth profile, `label`", "- `portfolixir.news.registry` —"]},
             {"docs/de/integration/api-and-mcp.md",
              ["Ein viertes Profil, `label`", "- `portfolixir.news.registry` —"]}
           ]) == []
  end

  # The fragments a page lacks, each with its page.
  defp missing(pages) do
    for {page, fragments} <- pages,
        text = text!(page),
        fragment <- fragments,
        not String.contains?(text, fragment),
        do: {page, fragment}
  end

  # A name as the screen spells it in `locale`, in the handbook's bold type.
  defp label(locale, name) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      case name do
        {context, msgid} -> "**#{Gettext.pgettext(PortfolixirWeb.Gettext, context, msgid)}**"
        msgid -> "**#{Gettext.gettext(PortfolixirWeb.Gettext, msgid)}**"
      end
    end)
  end
end
