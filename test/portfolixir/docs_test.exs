defmodule Portfolixir.DocsTest do
  # What the entry pages, the guides and the decision records say, in English
  # and in German. The API reference has api_docs_test.exs, the handbook
  # figures_docs_test.exs, targets_docs_test.exs, lifecycle_docs_test.exs and
  # import_docs_test.exs, the home deployment guide deployment_docs_test.exs,
  # the site around the pages docs_site_test.exs.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @deployment "docs/home-deployment.md"
  @design "_bmad-output/planning-artifacts/design-language/"

  # User story:
  # As a newcomer landing on the repository, or the agent reading it for them,
  # I want the badges, one intro that says what Portfolixir is and how my data
  # gets in, and then what it does in six groups, each with a picture,
  # so that I can tell in one screen whether it fits, and see it.
  test "the README opens with an intro and how data gets in, then shows the six groups" do
    readme = DocsHandbook.read!("README.md")

    assert ~r/^\[!\[CI\]|logo-wordmark\.svg|^## .+$/m
           |> Regex.scan(readme)
           |> List.flatten()
           |> Enum.take(7) == [
             "logo-wordmark.svg",
             "[![CI]",
             "## What is Portfolixir",
             "## How your data gets in",
             "## Why it exists",
             "## What Portfolixir can do",
             "## See it in action"
           ]

    [_badges, intro, data, _why, groups | _rest] = String.split(readme, "\n## ")
    refute intro <> data =~ ~r/<picture>|!\[/, "a picture in the intro"

    shown =
      for group <- groups |> String.split("\n### ") |> tl() do
        [title | _text] = String.split(group, "\n", parts: 2)
        pictures = group |> String.split("<picture>") |> length() |> Kernel.-(1)
        link = Regex.run(~r{\(https://portfolixir\.app/features\.html#(.+?)\)}, group)
        {title, pictures, link && List.last(link)}
      end

    assert shown == [
             {"Bookings and import", 1, "bookings-and-import"},
             {"Value and performance", 1, "value-and-performance"},
             {"Allocation and targets", 1, "allocation-and-targets"},
             {"Dashboards", 1, "dashboards"},
             {"Research and your agent", 1, "research-and-your-agent"},
             {"Data quality and journal", 1, "data-quality-and-journal"}
           ]

    DocsHandbook.states!([
      {"README.md",
       under: "## What is Portfolixir",
       says: ["self-hosted", "the LLM agent you run", "no broker connection", "no advice"]},
      {"README.md",
       under: "## How your data gets in",
       says: [
         "Portfolio Performance",
         "CSV or JSON v1",
         "Imports page",
         "`import_converter`",
         "**By hand.**",
         "**Broker PDFs: decided, not built.**",
         "There is no bank or broker sync",
         "https://portfolixir.app/llms.txt"
       ]},
      {"README.md",
       under: "## Quick start",
       says: [
         "Docker Engine 28.3.3 or newer",
         "(docs/home-deployment.md#prerequisites)",
         "docker compose up --build",
         "mix deps.get",
         "mix ecto.setup",
         "mix phx.server"
       ]},
      {"README.md",
       says: [
         "github/license",
         "Support-bunq",
         "Elixir-Phoenix",
         "[CONTRIBUTING.md](CONTRIBUTING.md)",
         "[AGENTS.md](AGENTS.md)",
         "[docs](docs/index.md)",
         "[Home Deployment](docs/home-deployment.md)",
         "[LICENSE](LICENSE)",
         "mcp-server/",
         "/api/v1",
         "(https://portfolixir.app/features.html)",
         "written with LLM coding agents, and every commit is owned by an accountable human"
       ],
       gone: [
         "## What works today",
         "reboot",
         "foundation reset",
         "not a finished MVP",
         "Product backlog",
         "Planka",
         "story cards",
         "human-reviewed Epics",
         "Use the app in light or dark mode"
       ]}
    ])
  end

  # User story:
  # As a public reader of the entry pages,
  # I want them to describe the software as it is, at its own address,
  # so that I read no claim of a feature that does not exist, and nothing about
  # how the project is run.
  test "the entry pages claim nothing the app does not do" do
    claims =
      ["Yahoo Finance", "Portfolio Performance import", "PDF import", "CSV import"] ++
        ["broker sync", "bank sync", "trading", "payment", "order placement", "rebalancing"]

    gone =
      Enum.map(claims, &(&1 <> " exists")) ++
        ["LLM features exist", "portfilixir.app", "staging review"] ++
        ["human-reviewed Epics on staging", "GHCR", "LXC", "Scotty", "Judy"]

    DocsHandbook.states!(
      for page <- ~w(README.md CONTRIBUTING.md AGENTS.md docs/index.md) ++ [@deployment],
          do: {page, gone: gone}
    )
  end

  # User story:
  # As the operator who groups accounts into buckets and views, or keeps a limit as
  # a rule of my own,
  # I want a guide in my language that explains the model and leads to the
  # reference and the decision behind it,
  # so that I set it up without working the model out from the screens.
  test "the guides to buckets, views and own rules explain them and lead on" do
    DocsHandbook.states!([
      {"docs/guides/buckets-and-views.md",
       says: [
         "Which do I need — a bucket or a view?",
         "every account is counted exactly once",
         "**for view Retirement**",
         "Type a name such as `PP Import` to find the imported accounts later",
         "/decisions/0024-buckets-and-views-replace-portfolios-in-the-ui.html",
         "/handbook/accounts-and-depots.html",
         "<!-- screenshot:"
       ],
       gone: ["**View:** switcher"]},
      {"docs/de/guides/buckets-and-views.md",
       says: [
         "Brauche ich einen Bucket oder eine Ansicht?",
         "wird jedes Konto genau einmal gezählt",
         "**für Ansicht Altersvorsorge**",
         "`PP Import`",
         "/decisions/0024-buckets-and-views-replace-portfolios-in-the-ui.html",
         "/de/handbook/accounts-and-depots.html",
         "<!-- screenshot:"
       ],
       gone: ["Umschalter **Ansicht:**"]},
      {"docs/guides/own-rules.md",
       says: [
         "strictly above",
         "strictly below",
         "a new version",
         "creates no version",
         "never counted as met",
         "links to Risk in the view the rule applies in",
         "ends its words with “· Agent”",
         "/decisions/0049-policy-rules-as-first-class-objects.html",
         "/integration/api-and-mcp.html#policy-rules-adr-0049",
         "/handbook/risk.html#risk-concentration-and-movement"
       ]},
      {"docs/de/guides/own-rules.md",
       says: [
         "echt darüber",
         "echt darunter",
         "eine neue Version",
         "entsteht keine Version",
         "nie als eingehalten gezählt",
         "führt auf „Risiko“ in der Ansicht, in der die Regel gilt",
         "endet ihre Wortzeile mit „· Agent“",
         "/decisions/0049-policy-rules-as-first-class-objects.html",
         "/de/integration/api-and-mcp.html#eigene-regeln-adr-0049",
         "/de/handbook/risk.html#risiko-konzentration-und-schwankung"
       ]},
      # The handbook leads to both guides, and to a rule from the delete it refuses.
      {@handbook,
       says: [
         "(/guides/buckets-and-views.html",
         "(/guides/own-rules.html",
         "Long names (for example a long bucket tag set at an import) are truncated"
       ],
       gone: ["date-stamped import tags"]},
      {@handbook_de,
       says: [
         "(/de/guides/buckets-and-views.html",
         "(/de/guides/own-rules.html",
         "Lange Namen (etwa ein langer Bucket-Tag, beim Import vergeben) werden gekürzt"
       ],
       gone: ["datumsgestempelte Import-Tags"]},
      # A refused delete leads to the rule (#871).
      {@handbook, says: ["each name links to Risk in the view the rule applies in"]},
      {@handbook_de,
       says: ["jeder Name führt auf „Risiko“ in der Ansicht, in der die Regel gilt"]},
      # A rename is no new version (#872).
      {@handbook,
       says: [
         "A rule's **name is a link** that opens its dialog",
         "A rename changes only the label: it creates no version"
       ]},
      {@handbook_de,
       says: [
         "Der **Name einer Regel ist ein Link** und öffnet ihren Dialog",
         "Umbenennen ändert nur die Bezeichnung: Es entsteht keine Version"
       ]},
      {@api,
       says: [
         ~s(`PATCH /api/v1/policy_rules/:id` — body `{"name": "…"}`),
         "a rule-level edit **outside the versioning**",
         "a `422` naming each such field, and nothing is written",
         "`portfolixir.policy_rules.rename`"
       ]},
      {@api_de,
       says: [
         ~s(`PATCH /api/v1/policy_rules/:id` — Rumpf `{"name": "…"}`),
         "**außerhalb der Versionen**",
         "ein `422`, das jedes solche Feld nennt, und nichts wird geschrieben",
         "`portfolixir.policy_rules.rename`"
       ]}
    ])
  end

  # User story:
  # As a reader following one of these guides beside the app,
  # I want every name it uses to be the one on my screen, in my language,
  # so that I find the button, the field or the state it means.
  test "the guides name the screen's labels in each language" do
    buckets =
      ["*Overlapping buckets: accounts counted once*", "**Set as default**", "**Views**"] ++
        ["**Everything**", "**Save plan**", "**Portfolio records (compatibility)**"] ++
        ["*Optional: a bucket tag for the accounts this import creates.*", "**Exclude buckets**"] ++
        ["*Composition as of today*"]

    rules =
      ["Own rules", "New rule", "Measure", "Subject", "Plan of the classification", "Window"] ++
        ["Kind", "Severity", "In force from", "Weight", "Drift", "Concentration (HHI)"] ++
        ["Volatility", "Maximum drawdown", "Whole basis", "Cap", "Floor", "Band", "Warning"] ++
        ["Hard", "Line", "breached", "undetermined", "met", "Save rule", "Save new version"] ++
        ["Save name", "Retire rule", "Delete rule", "Scheduled rules", "Versions", "Agent"] ++
        ["Operator", "Cannot delete"]

    DocsHandbook.states!(
      for {locale, folder} <- [{"en", "docs/guides"}, {"de", "docs/de/guides"}],
          {guide, labels} <- [
            {"buckets-and-views", buckets},
            {"own-rules", Enum.map(rules, &"**#{&1}**")}
          ] do
        {"#{folder}/#{guide}.md", says: Enum.map(labels, &shown_in(locale, &1))}
      end
    )
  end

  # User story:
  # As the maintainer reading a decision record or the design language after the
  # build,
  # I want each to say what was built, by the note that says so,
  # so that the record, the reference and the code agree.
  test "the decision records and the design language say what was built" do
    DocsHandbook.states!([
      # The bond record's own standing, and the two false positives it knows.
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Status:** Accepted: a story-level decision, recorded by #330's story (Sprint 18 PR γ, U7, as rescoped by the Sprint 17 plan's D-13) and adopted by the merge of Sprint 18's PR γ (#1054). Not risk-tier",
         "Both rules read a price, not the intent behind it, and each has a known false positive. A distressed bond legitimately booked at about 3 % of par and quoted at 65",
         "its own trade price is at most 5, so both yields read *not computable*"
       ],
       gone: ["#780"]},
      # Its three notes: the reverse case, the quote beside the booking, held or not.
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-10-06 (#1068, Sprint 19 plan D-15):** the merge of the Sprint 19 planning PR adopted D-15, which reverses two statements of the Consequences above",
         "A bond whose latest stored quote is 1/500 to 1/20 of a booked price per unit",
         "The quote itself must be on the unit scale, at most 5",
         "The security's own Overview does not name it yet (#1112)",
         "**or** when it has no asset class as shown",
         "a maturity date or a coupon rate, under a name the inference does not read as a structured product's",
         "the Overview's data-quality line now counts the bonds priced on two scales",
         "**catalog-wide on purpose**"
       ]},
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-10-09 (#1101, Sprint 20 plan D-7):**",
         "what is added sits beside §4 and, like it, names and converts nothing",
         "**`implausible_quote`.**",
         "the latest within 7 days before it",
         "outside [1/2, 2] of the price",
         "A security `two_scales` names is not counted again",
         "A bond of a 1,000 denomination booked per piece"
       ]},
      {"docs/decisions/0052-bond-master-data-in-dedicated-columns.md",
       says: [
         "**Note 2026-11-12 (#1414, Sprint 29 D1):**",
         "to every security with a priced booking, **held or not**",
         "the set leaves out a benchmark, and a retired security unless it is held"
       ]},
      # What the merges built: the dialog, the refusals by name, a split without a bound.
      {"docs/decisions/0029-stable-identities-and-reimport-survival.md",
       says: [
         "It shipped in Sprint 16",
         "(`POST /api/v1/securities/:id/merge`,",
         "`portfolixir.securities.merge`) and, for the operator, as",
         "**Merge into…** in the securities row menu"
       ],
       gone: ["follows in the same batch"]},
      {"docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md",
       says: [
         "- **Amended:** 2026-10-08: §7 keeps by name the three refusals the Sprint 16 build added, and its compound-split sentence is corrected (#972)",
         "## Amendment (2026-10-08): the build's three refusals by name",
         "**`legacy_hashed_anchor` and `legacy_hashed_split`.**",
         "**`unstorable_anchor`.**",
         "the three are kept as refusals by name",
         "**lists the difference between the combined and the separate positions** per position and split date",
         "and enforces no bound per split",
         "*(Corrected by the amendment of 2026-10-08: one unit per split holds for a single split, not for splits that compound"
       ]},
      {"docs/integration/api-and-mcp.md",
       says: [
         "differs, at the end of the split's day, from the two positions rounded apart, with both quantities and their difference — expected and never a refusal, and held to no bound per split"
       ],
       gone: ["by a unit of the"]},
      # The two languages of the site.
      {"docs/decisions/0014-bilingual-docs-site.md",
       says: ["# ADR-0014: Bilingual docs site", "**Status:** Accepted"]},
      {"docs/decisions/index.md", says: ["| [0014](0014-bilingual-docs-site.html) |"]},
      # The design language: the sign, the twin rule, and what a figure says it lacks.
      {@design <> "EXPERIENCE.md",
       says: [
         "**Colour independence (binding):** gain/loss, SOLL/IST over/underweight, buy/sell",
         "signed values render an explicit sign (the house plus and minus) or ▲/▼",
         "| Gain / loss | an explicit sign (the house plus and minus) on the value |"
       ],
       gone: ["hyphen-minus"]},
      {@design <> "DESIGN.md",
       says: [
         "the engine's contribution row carries the WKN",
         "`data-role=\"holdings-no-cost\"`",
         "„1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand in USD herleitbar: Depot Süd.“",
         "`data-role=\"holdings-total-pct\"`",
         "„1 von 2 Depots, ohne Depot Süd“",
         "„Depot A, Depot B, Depot C und 2 weitere“",
         "No depot sub-line stands under „Wert“",
         "`.perf-cell-since`",
         "„seit 28.11.2026“",
         "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“"
       ],
       gone: ["The contribution payload carries no WKN"]}
    ])
  end

  # A label as the screen shows it, the mark around it in the guide kept.
  defp shown_in(locale, label) do
    [_all, mark, msgid] = Regex.run(~r/^(\**)(.*?)\**$/, label)

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      mark <> Gettext.gettext(PortfolixirWeb.Gettext, msgid) <> mark
    end)
  end
end
