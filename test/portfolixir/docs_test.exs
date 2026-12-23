defmodule Portfolixir.DocsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser
  alias Portfolixir.Imports.Preview

  @doc_files [
    "README.md",
    "CONTRIBUTING.md",
    "AGENTS.md",
    "docs/index.md",
    "docs/home-deployment.md"
  ]

  @public_doc_files [
    "docs/index.md",
    "docs/features.md",
    "docs/de/features.md",
    "docs/product-documentation.md",
    "docs/guides/buckets-and-views.md",
    "docs/guides/own-rules.md",
    "docs/guides/widgets.md",
    "docs/home-deployment.md",
    "docs/integration/api-and-mcp.md",
    "docs/development/story-workflow.md",
    "docs/development/sprint-workflow.md",
    "docs/development/guide.md"
  ]

  @process_claims [
    "staging review",
    "human-reviewed " <> "Epics on staging",
    "GHCR",
    "LXC",
    "Scotty",
    "Judy"
  ]

  @deferred_claims [
    "Yahoo Finance exists",
    "Portfolio Performance import exists",
    "PDF import exists",
    "CSV import exists",
    "broker sync exists",
    "bank sync exists",
    "LLM features exist",
    "trading exists",
    "payment exists",
    "order placement exists",
    "rebalancing exists"
  ]

  # User story:
  # As a public reader evaluating Portfolixir,
  # I want the README to act as the project entry page,
  # so that I see the logo, status badges, purpose, startup steps, contribution links, and license.
  #
  # Acceptance criteria:
  # - The README shows the logo and CI, Elixir/Phoenix, license, and maintenance support badges.
  # - The README explains what Portfolixir is without stale process language.
  # - It shows what Portfolixir does in the six groups, not in the flat list
  #   "What works today" it had before Sprint 36 F3.
  # - The README documents how to start the app from source.
  # - The README links to CONTRIBUTING.md, AGENTS.md, docs, support, and LICENSE.
  test "readme is a concise project entry page without stale process context" do
    assert DocsHandbook.read!("docs/CNAME") == "portfolixir.app\n"

    readme = DocsHandbook.read!("README.md")

    for expected <- [
          "priv/static/images/logo-wordmark.svg",
          "actions/workflows/ci.yml/badge.svg",
          "Elixir-Phoenix",
          "github/license",
          "Support-bunq",
          "What is Portfolixir",
          "Quick start",
          "mix deps.get",
          "mix ecto.setup",
          "mix phx.server",
          "[CONTRIBUTING.md](CONTRIBUTING.md)",
          "[AGENTS.md](AGENTS.md)",
          "[docs](docs/index.md)",
          "[LICENSE](LICENSE)"
        ] do
      assert readme =~ expected
    end

    refute readme =~ "## What works today",
           "the flat list of what works gave way to the six groups (Sprint 36 F3)"

    for rejected <- [
          "re" <> "boot",
          "found" <> "ation reset",
          "not a finished " <> "M" <> "VP",
          "Product backlog",
          "Planka",
          "story cards",
          "human-reviewed " <> "Epics",
          "Use the app in light or dark mode"
        ] do
      refute readme =~ rejected
    end
  end

  # User story (Sprint 17 A6, #981; reordered by Sprint 36 F3, the owner's
  # intake of 2026-11-18, O4 and O5):
  # As a newcomer landing on the repository, or the agent reading it for them,
  # I want the badges where a repository has them, then one intro that says
  # what Portfolixir is and how my existing data gets in, before philosophy,
  # and then what it does in the six groups of the docs site, each with a
  # picture,
  # so that I can tell in one screen whether it fits, and see it.
  #
  # Acceptance criteria:
  # - The badges stand right under the logo, before any section.
  # - Then one intro: "What is Portfolixir" states what it is (self-hosted,
  #   for the operator and their agent, no broker connection, no advice), and
  #   "How your data gets in" follows it: a Portfolio Performance CSV or JSON
  #   export on the Imports page, the import_converter prompt, booking by
  #   hand; that there is no bank or broker sync; and that broker-PDF intake
  #   is decided but not built. Neither shows a picture, and they point an
  #   agent to llms.txt.
  # - "Why it exists" comes after them, and "What Portfolixir can do" after
  #   that: the six groups of the start page, each with one picture in the
  #   reader's theme and a link to its group on the features page.
  # - One line says how the project is built: with LLM coding agents, every
  #   commit owned by an accountable human.
  #
  # (Before F3 the intro and "How your data gets in" stood above the badges
  # and a second intro followed them; "What works today" listed some forty
  # lines in place of the six groups.)
  test "the README opens with its badges, one intro and how data gets in, then the six groups" do
    readme = DocsHandbook.read!("README.md")

    order =
      Enum.map(
        [
          "priv/static/images/logo-wordmark.svg",
          "[![CI]",
          "## What is Portfolixir",
          "## How your data gets in",
          "## Why it exists",
          "## What Portfolixir can do",
          "## Quick start"
        ],
        fn marker ->
          assert {at, _} = :binary.match(readme, marker), marker
          at
        end
      )

    assert order == Enum.sort(order), "the README's opening is out of order"

    [_before, first_screen] = String.split(readme, "## What is Portfolixir", parts: 2)
    [first_screen, _rest] = String.split(first_screen, "## Why it exists", parts: 2)
    flat = String.replace(first_screen, ~r/\s+/, " ")

    for fragment <- [
          "self-hosted",
          "the LLM agent you run",
          "no broker connection",
          "no advice",
          "## How your data gets in",
          "Portfolio Performance",
          "CSV or JSON v1",
          "Imports page",
          "`import_converter`",
          "By hand",
          "There is no bank or broker sync",
          "Broker PDFs",
          "not built",
          "https://portfolixir.app/llms.txt"
        ] do
      assert flat =~ fragment, fragment
    end

    refute first_screen =~ "<picture>", "a picture in the intro"
    refute first_screen =~ "![", "a picture in the intro"

    [_before, groups] = String.split(readme, "## What Portfolixir can do", parts: 2)
    [groups, _rest] = String.split(groups, "\n## ", parts: 2)

    for {title, anchor} <- [
          {"Bookings and import", "bookings-and-import"},
          {"Value and performance", "value-and-performance"},
          {"Allocation and targets", "allocation-and-targets"},
          {"Dashboards", "dashboards"},
          {"Research and your agent", "research-and-your-agent"},
          {"Data quality and journal", "data-quality-and-journal"}
        ] do
      assert [_, group] = String.split(groups, "\n### #{title}\n", parts: 2), title
      [group | _] = String.split(group, "\n### ")
      assert group =~ "https://portfolixir.app/features.html##{anchor})", title
      assert length(Regex.scan(~r/<picture>/, group)) == 1, "#{title} shows not one picture"
    end

    assert String.replace(readme, ~r/\s+/, " ") =~
             "written with LLM coding agents, and every commit is owned by an accountable human"
  end

  # User story (#935, F76's follow-up):
  # As someone who runs `docker compose up --build` straight from the README,
  # I want the README's prerequisites to name the minimum Docker Engine and
  # point to why,
  # so that the loopback-only reach the guide promises holds on my engine.
  #
  # Acceptance criteria:
  # - The README's prerequisites name Docker Engine 28.3.3 or newer and link
  #   the home deployment guide's prerequisites for the reason.
  test "the README names the Docker Engine minimum and points to the reason" do
    readme = DocsHandbook.read!("README.md") |> String.replace(~r/\s+/, " ")

    assert readme =~ "Docker Engine 28.3.3 or newer"
    assert readme =~ "(docs/home-deployment.md#prerequisites)"
  end

  # User story:
  # As a public reader of the project docs,
  # I want the Pages domain and public docs to stay accurate and modest,
  # so that the documentation describes the current local self-hosted scope without process claims.
  #
  # Acceptance criteria:
  # - docs/CNAME contains exactly portfolixir.app.
  # - Public docs contain the GitHub Pages landing page and home deployment guide.
  # - Public docs avoid deployment process and deferred capability claims.
  test "public docs use the correct Pages domain and avoid stale capability claims" do
    assert DocsHandbook.read!("docs/CNAME") == "portfolixir.app\n"

    docs_text =
      @doc_files
      |> Enum.map(&DocsHandbook.read!/1)
      |> Enum.join("\n")

    refute docs_text =~ "portfilixir.app"
    assert docs_text =~ "portfolixir.app"
    assert docs_text =~ "Home Deployment"
    assert docs_text =~ "docker compose up --build"
    assert docs_text =~ "mcp-server/"
    assert docs_text =~ "/api/v1"

    for claim <- @deferred_claims do
      refute docs_text =~ claim
    end

    for claim <- @process_claims do
      refute docs_text =~ claim
    end
  end

  # User story:
  # As a public reader using portfolixir.app,
  # I want every public documentation page to render inside one handbook layout with HTML navigation,
  # so that I can move between app, operations, and development docs without landing on raw Markdown.
  #
  # Acceptance criteria:
  # - Public docs pages use the shared Jekyll docs layout.
  # - The docs navigation is data-driven and groups app, operations, and development pages
  #   (since Sprint 36 S2 in board 01 A's areas; docs_site_test.exs holds every page in it).
  # - Public docs content links to rendered .html pages instead of raw .md files.
  # - The docs stylesheet defines the responsive sidebar layout and Portfolixir accent tokens.
  test "public docs use a shared handbook layout with rendered html navigation" do
    layout = DocsHandbook.read!("docs/_layouts/docs.html")
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    docs_css = DocsHandbook.read!("docs/styles.css")

    for doc_file <- @public_doc_files do
      assert DocsHandbook.read!(doc_file) =~ ~r/\A---\nlayout: docs\n/
    end

    assert layout =~ "site.data.navigation"
    assert layout =~ "docs-sidebar"
    assert layout =~ "docs-mobile-nav"
    assert layout =~ "{{ content }}"

    for expected <- [
          "title: Discover",
          "title: Start",
          "title: Look up",
          "title: Securities and quotes",
          "title: Accounts and depots",
          "title: Transactions and holdings",
          "title: Operate",
          "title: Home deployment",
          "title: Agent and API",
          "title: API and MCP",
          "title: Contribute",
          "title: Sprint workflow",
          "title: Story workflow",
          "title: Development guide"
        ] do
      assert navigation =~ expected
    end

    for expected <- [
          "url: /index.html",
          "url: /handbook/securities.html",
          "url: /home-deployment.html",
          "url: /integration/api-and-mcp.html",
          "url: /development/sprint-workflow.html",
          "url: /development/story-workflow.html",
          "url: /development/guide.html"
        ] do
      assert navigation =~ expected
    end

    docs_text =
      @public_doc_files
      |> Enum.map(&DocsHandbook.read!/1)
      |> Enum.join("\n")

    refute docs_text =~ ~r/\]\([^)\n]+\.md(?:#[^)\n]+)?\)/
    refute docs_text =~ ~r/href=["'][^"']+\.md(?:#[^"']*)?["']/

    for selector <- [
          ".docs-layout",
          ".docs-sidebar",
          ".docs-mobile-nav",
          ".docs-main",
          ".docs-content"
        ] do
      assert docs_css =~ selector
    end

    for token <- [
          "--color-accent-violet: #7c3aed",
          "--color-accent-teal: #0f766e",
          "--color-accent-coral: #ce1b42"
        ] do
      assert docs_css =~ token
    end
  end

  # User story:
  # As a local integrator using Portfolixir from another tool,
  # I want API and MCP documentation in its own section with the current routes and tools,
  # so that integrations can use the supported local contract without reading source files.
  #
  # Acceptance criteria:
  # - The docs layout serves light and dark logo assets through a theme-aware picture element.
  # - The navigation exposes API and MCP in its own section (Agent and API since
  #   Sprint 36 S2).
  # - The API and MCP page documents authentication, string decimals, every current /api/v1 route,
  #   and every current MCP tool.
  # - The product handbook links to the Integration page instead of embedding the endpoint reference.
  test "integration docs document api routes, mcp tools, and theme-aware logos" do
    layout = DocsHandbook.read!("docs/_layouts/docs.html")
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    normalized_api_docs = String.replace(api_docs, ~r/\s+/, " ")
    product_docs = DocsHandbook.read!("docs/product-documentation.md")

    assert File.exists?("docs/assets/logo-light.svg")
    assert File.exists?("docs/assets/logo-dark.svg")
    assert layout =~ "<picture"
    assert layout =~ "prefers-color-scheme: dark"
    assert layout =~ "logo-dark.svg"
    assert layout =~ "logo-light.svg"

    assert navigation =~ "title: Agent and API"
    assert navigation =~ "title: API and MCP"
    assert navigation =~ "url: /integration/api-and-mcp.html"

    assert product_docs =~ "[API and MCP](/integration/api-and-mcp.html)"
    refute product_docs =~ "## API and MCP"

    for expected <- [
          "Authorization: Bearer <PORTFOLIXIR_API_TOKEN>",
          "`PORTFOLIXIR_API_TOKEN`",
          "`PORTFOLIXIR_MCP_TOKEN`",
          "`PORTFOLIXIR_MCP_TOKEN` is required for HTTP transport",
          "Financial decimals are serialized as strings",
          "`DELETE /api/v1/securities/:id` is the success exception: it returns `204 No Content` with an empty body",
          "holding_status (`all`, `held`, or `not_held`)",
          "MCP tools call the JSON API only"
        ] do
      assert normalized_api_docs =~ expected
    end

    for route <- api_routes_from_router() do
      assert api_docs =~ route
    end

    for tool <- mcp_tools_from_source() do
      assert api_docs =~ tool
    end
  end

  # User story (#1077):
  # As a German-speaking integrator, or the agent I connect over MCP, reading
  # the German API reference,
  # I want it to document every route and every tool the English reference
  # documents,
  # so that the German page never silently trails the English one.
  #
  # Acceptance criteria:
  # - Every `METHOD /api/v1/...` route and every `portfolixir.<family>.<tool>`
  #   name in either reference also appears in the other.
  # - A failure names each difference and the file that lacks it.
  #
  # A lower bound: a route or a tool counts as documented wherever it is
  # named, so a passing mention satisfies it, and parameters, answers and
  # errors are not compared. The base of #1077 shows the gap — the German
  # page named GET .../position_targets in passing and had no section for
  # it. Keeping the sections level stays a reviewer's read; this test only
  # stops a name from going missing.
  test "the English and German API references document the same routes and tools (#1077)" do
    en_path = "docs/integration/api-and-mcp.md"
    de_path = "docs/de/integration/api-and-mcp.md"
    en = DocsHandbook.read!(en_path)
    de = DocsHandbook.read!(de_path)

    differences =
      for extract <- [&documented_routes/1, &documented_tools/1],
          {lacking, present, absent} <- [
            {de_path, extract.(en), extract.(de)},
            {en_path, extract.(de), extract.(en)}
          ],
          item <- present |> MapSet.difference(absent) |> Enum.sort() do
        "#{lacking} lacks #{item}"
      end

    assert differences == [],
           "the English and German API references differ:\n" <> Enum.join(differences, "\n")
  end

  # User story:
  # As an API or MCP client,
  # I want the integration docs to document the money-weighted IRR field on the
  # performance endpoint,
  # so that I can read and interpret it without inspecting source.
  #
  # Acceptance criteria:
  # - The API and MCP page documents the irr field, its money-weighted meaning,
  #   that it is a Decimal string or null, and when the solver gives none.
  # - It documents mwr beside it, which a short window has where irr is null
  #   for a year's rate above 1000 (ADR-0034 §2).
  test "docs document the money-weighted IRR on the performance endpoint" do
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    normalized_api_docs = String.replace(api_docs, ~r/\s+/, " ")

    assert api_docs =~ "`irr`"
    assert normalized_api_docs =~ "money-weighted return"
    assert normalized_api_docs =~ "Decimal strings, or `null` when the solver settles on no rate"
    assert normalized_api_docs =~ "`mwr` is the same rate over the window's own days"
    assert normalized_api_docs =~ "`irr` alone is `null` when the year's rate lies above 1000"
  end

  # User story:
  # As a local portfolio maintainer configuring quote history,
  # I want the docs to state the researched boundaries for bonds and leveraged products,
  # so that I know which existing providers may help without expecting new adapters or API keys.
  #
  # Acceptance criteria:
  # - The product docs document Portfolio Performance search and Yahoo symbol reuse.
  # - The docs explicitly exclude Ariva, generic Bundesbank ISIN coverage, and API-key defaults.
  # - The docs do not claim a new quote adapter was implemented.
  test "product docs document quote-provider research boundaries" do
    product_docs = DocsHandbook.read!("docs/product-documentation.md")

    for expected <- [
          "Portfolio Performance search can provide symbols for some bonds and leveraged products",
          "Yahoo remains usable when a suitable symbol exists",
          "Ariva is not used as a quote adapter",
          "Bundesbank is relevant for German federal securities and yield data, not a general ISIN quote provider",
          "No API-key-based providers",
          "No new bond or leveraged-product quote adapter is implemented in this batch",
          "Logo discovery runs through a single background queue",
          "logo candidates on startup",
          "triggered after imports",
          "ETF logo discovery tries known issuer names before the individual fund name",
          "Government bonds use the `government_bond` asset class for ISIN country flag fallbacks"
        ] do
      assert product_docs =~ expected
    end
  end

  # User story:
  # As a local integrator with overdraft/reserve accounts,
  # I want the docs to document the cash-account liquidity_role,
  # so that I can classify an account (free cash, credit line, reserve) over the
  # API or MCP without reading source files.
  #
  # Acceptance criteria:
  # - The API and MCP page documents liquidity_role on cash accounts and its
  #   effect on the valuation's deployable cash and cash_quote.
  # - The product handbook describes the role instead of listing it as planned.
  test "docs document the cash-account liquidity_role" do
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    product_docs = DocsHandbook.read!("docs/product-documentation.md")

    assert api_docs =~ "liquidity_role"
    assert api_docs =~ "cash_quote"

    assert product_docs =~ "liquidity role"
    refute product_docs =~ "Still planned: a per-account flag"
  end

  # User story (#1135):
  # As the operator restructuring a plan from the handbook,
  # I want its plan-version section to say that duplicating and deleting a
  # version take its position targets with its category targets,
  # so that I read what Targets.targets_of_plan/1 does: copy or delete them
  # all.
  #
  # Acceptance criteria:
  # - The handbook's "Plan versions" section (EN, DE) names category and
  #   position targets on the duplicate and on the delete of a version.
  test "the handbook's plan versions name position targets on duplicate and delete" do
    for {path, heading, duplicate, delete} <- [
          {"docs/product-documentation.md", "### Plan versions: duplicate, draft, activate",
           "copies the current plan (its category and position target weights; the cash target is the view's and is not copied)",
           "removes just that version, with its category and position targets"},
          {"docs/de/product-documentation.md",
           "### Plan-Versionen: duplizieren, Entwurf, aktivieren",
           "kopiert den aktuellen Plan (seine Kategorie- und Positionsgewichte; das Cash-Ziel gehört der Ansicht und wird nicht kopiert)",
           "entfernt bei einem Entwurf oder archivierten Plan nur diese Version samt ihrer Kategorie- und Positionsziele"}
        ] do
      [_, section] = path |> DocsHandbook.read!() |> String.split(heading, parts: 2)
      section = section |> String.split(~r/^#/m, parts: 2) |> hd() |> String.replace(~r/\s+/, " ")

      assert section =~ duplicate, path
      assert section =~ delete, path
    end
  end

  # User story:
  # As a local integrator who steers a cash quote,
  # I want the docs to document the cash target weight and the allocation cash
  # row, so that I can set the cash target and read its drift over the API or
  # MCP without reading source files.
  #
  # Acceptance criteria:
  # - The API and MCP page documents cash_target_weight on the portfolio and the
  #   allocation's cash row (actual/target/drift over the securities + counting
  #   cash basis).
  # - The product handbook describes the cash target as part of the allocation.
  test "docs document the cash target weight and allocation cash row" do
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    normalized_api_docs = String.replace(api_docs, ~r/\s+/, " ")
    product_docs = DocsHandbook.read!("docs/product-documentation.md")

    assert api_docs =~ "cash_target_weight"
    assert normalized_api_docs =~ "carries a `cash` object"
    assert normalized_api_docs =~ "plus the deployable cash"

    assert product_docs =~ "cash target"
  end

  # User story:
  # As a public reader of the Portfolixir docs,
  # I want the documentation page to use the same Portfolixir theme accents as the app,
  # so that the project identity is consistent across app and docs.
  #
  # Acceptance criteria:
  # - The docs landing page links a readable stylesheet.
  # - The docs stylesheet defines the same violet, teal, and coral accent tokens as the app stylesheet.
  # - The docs stylesheet includes light and dark theme rules.
  # - The docs landing page keeps the visible scope focused on portfolio
  #   tracking; since Sprint 36 S5 it is a start page for people, and the
  #   theme, accent and language facts it carried are the interface
  #   look-up page's.
  test "public docs landing page uses the shared light and dark design palette" do
    docs_index = DocsHandbook.read!("docs/index.md")
    docs_layout = DocsHandbook.read!("docs/_layouts/docs.html")
    docs_css = DocsHandbook.read!("docs/styles.css")
    app_css = DocsHandbook.read!("priv/static/app.css")
    interface = normalized_text("docs/handbook/interface.md")

    assert docs_layout =~ "styles.css"
    assert docs_index =~ "Portfolixir"
    assert docs_index =~ "Your portfolio, reproducible"
    assert interface =~ "Theme: system, light, and dark modes are supported"
    assert interface =~ "Accent: violet, teal, and coral logo accent choices are supported"
    assert interface =~ "first load follows the browser language when it is English or German"

    for token <- [
          "--color-accent-violet: #7c3aed",
          "--color-accent-teal: #0f766e",
          "--color-accent-coral: #ce1b42"
        ] do
      assert docs_css =~ token
      assert app_css =~ token
    end

    assert docs_css =~ "@media (prefers-color-scheme: dark)"
    assert docs_css =~ ".docs-shell"
  end

  # User story:
  # As a local integrator reviewing received income,
  # I want the docs to document the income report endpoint and tool,
  # so that I can read the dividends and interest aggregation over the API or
  # MCP without reading source files.
  #
  # Acceptance criteria:
  # - The API and MCP page documents the income endpoint, its annual matrix,
  #   per-position rows (gross, withheld tax, net), and the EUR-hub conversion.
  # - The product handbook describes the Income report (dividends and interest)
  #   and no longer lists Dividends as a planned "Soon" entry.
  test "docs document the income report endpoint and tool" do
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    normalized_api_docs = String.replace(api_docs, ~r/\s+/, " ")
    product_docs = DocsHandbook.read!("docs/product-documentation.md")

    assert api_docs =~ "GET /api/v1/portfolios/:portfolio_id/income"
    assert api_docs =~ "portfolixir.portfolios.income"
    assert normalized_api_docs =~ "retrospective income report"

    assert normalized_api_docs =~
             "the withheld tax stored on the transaction, a dividend's or an interest booking's"

    # #1309 (the Sprint 22 plan's D-5): interest is read as a dividend is.
    refute normalized_api_docs =~ "interest carries no withholding"
    assert normalized_api_docs =~ "converted via the EUR hub"

    assert product_docs =~ "## Income (dividends and interest)"
    assert product_docs =~ "`portfolixir.portfolios.income`"
    refute product_docs =~ "**Watchlist**, **Dividends**, and **Returns & risk**"
  end

  # User story:
  # As a local integrator (and the LLM I connect over MCP),
  # I want the docs to document the global per-security EUR valuation endpoint
  # and tool, so that I can read every held security's hub value over the API or
  # MCP without reading source files.
  #
  # Acceptance criteria:
  # - The API and MCP page documents the by_security endpoint and tool, the EUR
  #   hub currency, the as_of read date, the note and the valued flag.
  # - The documented surface appears in both the English and German pages.
  test "docs document the global per-security EUR valuation endpoint and tool" do
    en_api = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    de_api = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    for page <- [en_api, de_api] do
      assert page =~ "GET /api/v1/holdings/by_security"
      assert page =~ "portfolixir.holdings.by_security"
      assert page =~ "EUR"
      assert page =~ "as_of"
      assert page =~ "valued"
    end

    en_normalized = String.replace(en_api, ~r/\s+/, " ")
    assert en_normalized =~ "global per-security"
    assert en_normalized =~ "EUR hub"
  end

  # User story:
  # As an API or MCP client reconciling an external position list,
  # I want the docs to document the read-only reconcile endpoint and tool,
  # so that I know the request contract, the ladder matching, the boundary
  # (nothing persisted or logged) and the booking guidance without reading
  # source (ADR-0029 6, FR-35).
  #
  # Acceptance criteria:
  # - EN and DE pages document the endpoint, the tool, matched_via, the
  #   dot-decimal 422 contract and the read-only boundary.
  # - The EN page carries the resolution guidance and the weak-match caveat.
  test "docs document the read-only holdings reconcile endpoint and tool" do
    en_api = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    de_api = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    for page <- [en_api, de_api] do
      assert page =~ "POST /api/v1/holdings/reconcile"
      assert page =~ "portfolixir.holdings.reconcile"
      assert page =~ "matched_via"
      assert page =~ "missing_from_list"
      assert page =~ "currency_required"
    end

    en_normalized = String.replace(en_api, ~r/\s+/, " ")
    assert en_normalized =~ "never persisted or logged"
    assert en_normalized =~ "canonical dot-decimal string"

    assert en_normalized =~
             "resolve a difference by booking the missing transaction of the correct kind"

    assert en_normalized =~ "balance snapshots and unpriced deliveries are last resorts"
    assert en_normalized =~ "confirm the security before booking"
  end

  # User story:
  # As a German-speaking reader of the Portfolixir docs,
  # I want the core product handbook and the API/MCP reference available in
  # German alongside English with a language switcher,
  # so that I can read the documented surface in my own language and switch back
  # to the English baseline at will.
  #
  # Acceptance criteria:
  # - The English baseline pages stay in place and carry the EN/DE counterpart
  #   front matter used by the switcher.
  # - German counterparts exist under docs/de/ with the docs layout and DE
  #   front matter, and document the key surface (income endpoint/tool, the
  #   cash/allocation flags) in German.
  # - The shared layout renders a dependency-free language switcher that defaults
  #   to the browser language and persists the choice.
  # - The decision is recorded in ADR-0014 and listed in the ADR index.
  test "core docs are available in English and German with a language switcher" do
    en_product = DocsHandbook.read!("docs/product-documentation.md")
    en_api = DocsHandbook.read!("docs/integration/api-and-mcp.md")

    for baseline <- [en_product, en_api] do
      assert baseline =~ ~r/\A---\nlayout: docs\n/
      assert baseline =~ "lang: en"
      assert baseline =~ "lang_en:"
      assert baseline =~ "lang_de:"
    end

    assert File.exists?("docs/de/product-documentation.md")
    assert File.exists?("docs/de/integration/api-and-mcp.md")

    de_product = DocsHandbook.read!("docs/de/product-documentation.md")
    de_api = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    for page <- [de_product, de_api] do
      assert page =~ ~r/\A---\nlayout: docs\n/
      assert page =~ "lang: de"
      assert page =~ "lang_en:"
      assert page =~ "lang_de:"
    end

    # The documented API/MCP surface stays identical (untranslated identifiers).
    for surface <- [
          "GET /api/v1/portfolios/:portfolio_id/income",
          "portfolixir.portfolios.income",
          "GET /api/v1/holdings/by_security",
          "portfolixir.holdings.by_security",
          "liquidity_role",
          "cash_target_weight"
        ] do
      assert en_api =~ surface
      assert de_api =~ surface
    end

    # German prose is actually present (not an English copy).
    assert de_product =~ "Wertpapiere und Kurse"
    assert de_product =~ "Bestände"
    assert de_api =~ "Authentifizierung"
    assert de_api =~ "Wertpapiere"

    # The shared layout carries the dependency-free switcher and its behavior.
    layout = DocsHandbook.read!("docs/_layouts/docs.html")
    assert layout =~ "docs-lang-switch"
    assert layout =~ "data-lang=\"en\""
    assert layout =~ "data-lang=\"de\""
    assert layout =~ "localStorage"
    assert layout =~ "navigator.language"
    assert layout =~ "portfolixir-docs-lang"

    # The decision is recorded.
    adr = DocsHandbook.read!("docs/decisions/0014-bilingual-docs-site.md")
    assert adr =~ "ADR-0014"
    assert adr =~ "Status:** Accepted"
    assert DocsHandbook.read!("docs/decisions/index.md") =~ "0014-bilingual-docs-site.html"
  end

  # User story:
  # As a local portfolio maintainer tracking currency exposure,
  # I want the docs to document that the Currency allocation view attributes
  # cash to its currency bucket (EUR cash → EUR, USD cash → USD),
  # so that I understand the behaviour without reading source code (issue #407).
  #
  # Acceptance criteria:
  # - The product handbook describes that cash is attributed to currency
  #   buckets in the Currency classification view.
  # - The API/MCP page documents the `distributed` field on the cash object.
  # - The German product handbook also carries the description.
  test "docs document currency allocation cash attribution (issue #407)" do
    product_docs = DocsHandbook.read!("docs/product-documentation.md")
    api_docs = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    de_product = DocsHandbook.read!("docs/de/product-documentation.md")
    de_api = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    assert product_docs =~ "Currency allocation: cash by currency"
    assert product_docs =~ "currency bucket"
    assert product_docs =~ "asset-class view is unaffected"

    assert api_docs =~ "distributed"
    assert api_docs =~ "currency classification"

    assert de_product =~ "Währungsallokation"
    assert de_api =~ "distributed"
  end

  # User story:
  # As a Portfolixir user mapping real grouping needs onto buckets and views,
  # I want a worked use-case guide in English and German,
  # so that I can set up a household split, strategy views, my old Portfolio
  # Performance habits, and steering exclusions without reverse-engineering
  # the model (issue #573, ADR-0024).
  #
  # Acceptance criteria:
  # - The guide exists as an EN baseline with a DE counterpart, carries the
  #   docs layout and language-switcher front matter, and is in the navigation.
  # - It covers the household split (counts-once guarantee and overlap badge),
  #   a strategy view with a view-bound target plan, the PP-migrator habit
  #   (import tag, seeded buckets/views, compatibility panel), and the
  #   count-but-don't-steer exclusion.
  # - It offers a "bucket or view?" decision paragraph, warns that re-tagging
  #   changes historical series ("Composition as of today"), and links
  #   ADR-0024. Screenshot placeholders mark where images belong.
  # - The product handbook and the guide cross-link in both languages.
  test "docs provide a worked bucket/view use-case guide in English and German (#573)" do
    en = DocsHandbook.read!("docs/guides/buckets-and-views.md")
    de = DocsHandbook.read!("docs/de/guides/buckets-and-views.md")
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    en_product = DocsHandbook.read!("docs/product-documentation.md")
    de_product = DocsHandbook.read!("docs/de/product-documentation.md")

    for page <- [en, de] do
      assert page =~ ~r/\A---\nlayout: docs\n/
      assert page =~ "lang_en: /guides/buckets-and-views.html"
      assert page =~ "lang_de: /de/guides/buckets-and-views.html"
      assert page =~ "0024-buckets-and-views-replace-portfolios-in-the-ui.html"
      assert page =~ "<!-- screenshot:"
    end

    assert en =~ "lang: en"
    assert de =~ "lang: de"

    assert navigation =~ "title: Buckets and views"
    assert navigation =~ "url: /guides/buckets-and-views.html"

    # The four worked use cases, the decision help, and the retroactivity
    # warning use the exact UI labels of each language.
    en_normalized = String.replace(en, ~r/\s+/, " ")

    # The switcher has carried no visible "View:" prefix since #720; the
    # guide names the row of view chips as the screen shows it.
    refute en =~ "**View:** switcher"
    refute de =~ "Umschalter **Ansicht:**"

    for expected <- [
          "Which do I need — a bucket or a view?",
          "counted exactly once",
          "Overlapping buckets — accounts counted once",
          "Set as default",
          "Views",
          "Everything",
          "for view Retirement",
          "Save plan",
          "PP Import",
          "Portfolio records (compatibility)",
          "Optional: a bucket tag for the accounts this import creates.",
          "Exclude buckets",
          "Composition as of today"
        ] do
      assert en_normalized =~ expected
    end

    de_normalized = String.replace(de, ~r/\s+/, " ")

    for expected <- [
          "Brauche ich einen Bucket oder eine Ansicht?",
          "genau einmal gezählt",
          "Überlappende Buckets – Konten nur einmal gezählt",
          "Als Standard festlegen",
          "Ansichten",
          "Alles",
          "für Ansicht Altersvorsorge",
          "Plan speichern",
          "PP Import",
          "Portfoliodatensätze (Kompatibilität)",
          "Optional: ein Bucket-Tag für die Konten, die dieser Import anlegt.",
          "Buckets ausschließen",
          "Zusammensetzung per heute"
        ] do
      assert de_normalized =~ expected
    end

    # The handbook and the guide cross-link in both languages.
    assert en_product =~ "guides/buckets-and-views.html"
    assert de_product =~ "guides/buckets-and-views.html"
    assert en =~ "/handbook/accounts-and-depots.html"
    assert de =~ "/de/handbook/accounts-and-depots.html"

    # #1174: an import tags nothing by itself any more, so the handbook's
    # example of a long chip is no date-stamped import tag (the α closing
    # act).
    en_product = String.replace(en_product, ~r/\s+/, " ")
    de_product = String.replace(de_product, ~r/\s+/, " ")
    refute en_product =~ "date-stamped import tags"
    refute de_product =~ "datumsgestempelte Import-Tags"

    assert en_product =~
             "Long names (for example a long bucket tag set at an import) are truncated"

    assert de_product =~
             "Lange Namen (etwa ein langer Bucket-Tag, beim Import vergeben) werden gekürzt"
  end

  # Only the `/api/v1` scope, not every verb macro in the file. The browser
  # scopes carry routes that are not API surface at all -- the `/income` ->
  # `/cashflow` rename redirect (#672) is one -- and scanning the whole router
  # asserted they were undocumented endpoints. `/health` lives outside the
  # scope and is documented separately, so it keeps its own case.
  defp api_routes_from_router do
    router = DocsHandbook.read!("lib/portfolixir_web/router.ex")

    ~r/\b(get|post|put|patch|delete)\("([^"]+)"/
    |> Regex.scan(api_v1_scope(router))
    |> Enum.map(fn [_, verb, path] -> "#{String.upcase(verb)} /api/v1#{path}" end)
  end

  # The body of `scope "/api/v1", ... do ... end`, to the end of the file --
  # it is the last scope in the router, and a new scope after it would show up
  # here as an obvious over-match rather than as a silent under-match.
  defp api_v1_scope(router) do
    case String.split(router, ~s|scope "/api/v1"|, parts: 2) do
      [_before, scope] -> scope
      [_only] -> ""
    end
  end

  defp mcp_tools_from_source do
    tools = DocsHandbook.read!("mcp-server/src/tools.ts")

    ~r/tool\("([^"]+)"/
    |> Regex.scan(tools)
    |> Enum.map(fn [_, tool] -> tool end)
  end

  # The extraction rule of #1077. A route is a verb, whitespace (a line break
  # included) and an optional opening backtick, then the `/api/v1` path up to
  # the first character a path does not carry.
  defp documented_routes(markdown) do
    ~r"\b(GET|POST|PUT|PATCH|DELETE)\s+`?(/api/v1/[A-Za-z0-9_:/\-.{}]+)"
    |> Regex.scan(markdown, capture: :all_but_first)
    |> MapSet.new(fn [verb, path] -> "#{verb} #{path}" end)
  end

  # A tool is `portfolixir.<family>.<tool>`, read to its last segment: #1077's
  # rule, `portfolixir.[a-z_]+.[a-z_]+`, cuts the three category tools
  # (`portfolixir.classifications.categories.create`, `.update`, `.delete`) to
  # one `portfolixir.classifications.categories`, so a reference naming one of
  # them would hide the other two missing. A segment needs a name character
  # after its dot, so a sentence's closing full stop is never read as part of a
  # name.
  defp documented_tools(markdown) do
    ~r/\bportfolixir(?:\.[a-z_]+){2,}/
    |> Regex.scan(markdown)
    |> MapSet.new(fn [tool] -> tool end)
  end

  # User story (#776 — Sprint 11 Lane W):
  # As the operator's agent reading the API reference in either language,
  # I want every collection read of the limit family to name its bound,
  # so that the surface check of the close-out can point at the sentence
  # instead of at a promise.
  #
  # Acceptance criteria:
  # - Each of the twelve reads (the four #771 reads, the four research-log
  #   reads, the snapshot list, the three roll-ups, the trades read) has a
  #   bullet in the English and the German reference that mentions `limit`
  #   — as its bound, or as the bound it deliberately does not carry.
  test "every collection read of the limit family names its bound, in English and German" do
    en = DocsHandbook.read!("docs/integration/api-and-mcp.md")
    de = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    endpoints = [
      "GET /api/v1/securities/:security_id/notes",
      "GET /api/v1/notes/unreviewed",
      "GET /api/v1/notes/uncorroborated",
      "GET /api/v1/notes/expiring",
      "GET /api/v1/securities/:security_id/quotes",
      "GET /api/v1/transactions",
      "GET /api/v1/realized_gains",
      "GET /api/v1/external_flows",
      "GET /api/v1/costs",
      "GET /api/v1/snapshots",
      "GET /api/v1/securities/:security_id/trades",
      "GET /api/v1/exchange_rates"
    ]

    for endpoint <- endpoints, {language, text} <- [{"en", en}, {"de", de}] do
      bullet =
        text
        |> String.split("\n- ")
        |> Enum.find(&String.starts_with?(&1, "`" <> endpoint))

      assert bullet, "#{language}: no bullet for #{endpoint}"
      assert bullet =~ "`limit`", "#{language}: #{endpoint} does not name its bound"
    end
  end

  # User story (security review 2026-10-12, K17):
  # As the agent paging a delta read from the API reference,
  # I want the reference to say what the server answers,
  # so that I follow the cursor of the right read and stop at the right page.
  #
  # Acceptance criteria:
  # - `has_more` is true when more rows matched than the page holds, not
  #   whenever the page is full.
  # - A cursor belongs to the read that answered it; with `since`, paging is
  #   by `as_of`, never by `offset`.
  # - The research log's `limit` keeps, in a delta read, the oldest entries
  #   after `since`.
  test "the API reference describes the paged delta read as the server answers it (K17)" do
    flat = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end
    en = flat.("docs/integration/api-and-mcp.md")
    de = flat.("docs/de/integration/api-and-mcp.md")

    refute en =~ "whose page is full also carries"
    assert en =~ "when more rows matched than the page holds, also carries `has_more: true`"
    assert en =~ "A cursor belongs to the read that answered it"
    assert en =~ "With `since`, page by `as_of`, never by `offset`"
    assert en =~ "in a delta read, the oldest after `since`"

    refute de =~ "mit voller Seite trägt zusätzlich"

    assert de =~
             "Passten mehr Zeilen, als die Seite enthält, trägt ein Delta-Read zusätzlich `has_more: true`"

    assert de =~ "Ein Cursor gehört zu dem Read, der ihn geliefert hat"
    assert de =~ "Mit `since` nach `as_of` blättern, nie mit `offset`"
    assert de =~ "in einem Delta-Read die ältesten nach `since`"
  end

  # User story (#1254, Sprint 22 A1):
  # As the agent reading a capped list from the API reference,
  # I want the reference to state once, for the whole family, that a capped
  # read echoes its limit and says when it was cut,
  # so that I never take a full answer for the whole one.
  #
  # Acceptance criteria:
  # - Both languages state the rule once, name every capped read outside the
  #   delta reads, and say where the fields sit.
  test "the API reference states once that a capped list read says when it was cut (#1254)" do
    flat = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end
    en = flat.("docs/integration/api-and-mcp.md")
    de = flat.("docs/de/integration/api-and-mcp.md")

    assert en =~ "**A capped list read says when it was cut (#1254).**"

    assert en =~
             "echoes the `limit` it applied, the default when none was sent, and `truncated`: " <>
               "`true` when more rows matched than the answer holds"

    assert en =~
             "Both sit beside `data` when `data` is the list, inside `data` when it is an object"

    for read <- [
          "the journal",
          "the merge records",
          "the exchange rates",
          "manual-quote",
          "the snapshots",
          "cash-flow roll-ups",
          "unreviewed, uncorroborated, expiring, upcoming, unconfirmed, stale"
        ] do
      assert en =~ read, read
    end

    assert de =~ "**Ein begrenzter Listen-Read sagt, wenn er gekürzt wurde (#1254).**"

    assert de =~
             "spiegelt das angewandte `limit`, den Standard, wenn keines gesendet wurde, und `truncated`"

    assert de =~
             "Beide stehen neben `data`, wenn `data` die Liste ist, in `data`, wenn es ein Objekt ist"
  end

  # User story (#844):
  # As a reader of the published documentation site,
  # I want every page's front matter to parse,
  # so that no page is published as an unstyled fragment without its layout,
  # title and description.
  #
  # Acceptance criteria:
  # - No front-matter value in `docs/**/*.md` is an unquoted (plain) scalar
  #   that YAML cannot parse: a plain value may not contain ": " or " #", nor
  #   end in ":". Such a value makes Psych — the parser Jekyll uses — raise
  #   "mapping values are not allowed in this context"; without
  #   `strict_front_matter` Jekyll then drops the whole front matter and
  #   publishes the page with no layout, no <title> and no meta description.
  #
  # The check is deliberately narrower than a full YAML parse: `yaml_elixir`
  # is only a transitive dependency (of `mix_audit`, dev/test, runtime: false),
  # and making it a direct one is a dependency change outside this story. The
  # front matter in `docs/` is flat `key: value` lines, and the three rules
  # above are the plain-scalar restrictions such a line can break.
  test "every docs page's front matter is flat key: value lines YAML can parse" do
    pages = Path.wildcard("docs/**/*.md")
    refute pages == []

    offenders =
      for path <- pages,
          [_, front_matter] <- [
            Regex.run(~r/\A---\r?\n(.*?)\r?\n---\r?\n/s, DocsHandbook.read!(path))
          ],
          line <- String.split(front_matter, ~r/\r?\n/),
          [_, key, value] <- [Regex.run(~r/\A([A-Za-z_][\w-]*):[ \t]+(\S.*)\z/, line)],
          not String.starts_with?(value, ["\"", "'", "|", ">", "[", "{"]),
          String.contains?(value, [": ", " #"]) or String.ends_with?(value, ":") do
        "#{path}: #{key}"
      end

    assert offenders == [], """
    these front-matter values are unquoted but contain ": " or " #" (or end
    in ":"), so YAML cannot parse them and Jekyll publishes the page without
    its front matter. Quote the value:

    #{Enum.join(offenders, "\n")}
    """
  end

  # User story (#354, FR-29 rescoped 2026-07-22):
  # As a self-hoster without PostgreSQL knowledge,
  # I want the deployment guide to carry the backup, the restore and the
  # check that the restore lost nothing,
  # so that retiring my external copies is safe.
  #
  # Acceptance criteria:
  # - EN and DE both carry the pg_dump backup and the pg_restore restore as
  #   `docker compose exec` invocations for the shipped Compose file, with the
  #   application stopped before the restore (it migrates on start).
  # - Both name the verification: total value, holdings count, one position.
  # - Both state that the dump holds all data, strategy configuration and the
  #   audit journal included, and that `.env` is not in it.
  test "the deployment guide documents backup, restore and the restore check" do
    for path <- ["docs/home-deployment.md", "docs/de/home-deployment.md"] do
      doc = DocsHandbook.read!(path)

      assert doc =~ "pg_dump -U portfolixir -d portfolixir_prod --format=custom", path
      assert doc =~ "docker compose stop app mcp", path

      assert doc =~
               "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error",
             path

      assert doc =~ "/portfolios/1/valuation", path
      assert doc =~ "/portfolios/1/holdings", path
      assert doc =~ "`.env`", path
    end

    # Prose wraps at any word; compare it with the line breaks folded.
    en = "docs/home-deployment.md" |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")
    assert en =~ "total value, the number of holdings, and one position"
    assert en =~ "target plans"
    assert en =~ "audit journal"

    de = "docs/de/home-deployment.md" |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")
    assert de =~ "Gesamtwert, die Anzahl der Bestände und eine bekannte Position"
    assert de =~ "SOLL-Pläne"
    assert de =~ "Audit-Journal"
  end

  # User story (E25 S1, F05; T-4 of the 2026-09-24 triage):
  # As an operator deciding how to end a login,
  # I want SECURITY.md and the deployment guide to say what a logout and a
  # zero session lifetime actually do,
  # so that I reach for the lever that also ends a copied session cookie.
  #
  # Acceptance criteria:
  # - SECURITY.md and the EN and DE deployment pages say that a logout clears
  #   the login in that browser only, and that a copy of the cookie stays valid.
  # - All three say that a lifetime of 0 turns the server-side expiry off.
  # - All three name the two levers that end every session: changing the UI
  #   password and rotating SECRET_KEY_BASE.
  # - The former wording (a logout ends the session; 0 ends the login when the
  #   browser closes) is gone; .env.example carries the corrected lifetime line.
  test "the revocation and lifetime wording says what the code does" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    security = read.("SECURITY.md")
    assert security =~ "a logout clears the login in that browser only"
    assert security =~ "a copy of the session cookie taken earlier stays valid"
    assert security =~ "`PORTFOLIXIR_SESSION_DAYS=0` turns the server-side expiry off"
    assert security =~ "changing `PORTFOLIXIR_UI_PASSWORD`"
    assert security =~ "rotating `SECRET_KEY_BASE` ends every session everywhere"
    refute security =~ "a logout ends that session"

    en = read.("docs/home-deployment.md")
    assert en =~ "A logout clears the login in that browser only"
    assert en =~ "a copy of the session cookie taken earlier stays valid"
    assert en =~ "`0` turns the server-side expiry off"
    assert en =~ "change `PORTFOLIXIR_UI_PASSWORD` or rotate `SECRET_KEY_BASE`"
    refute en =~ "`0` ends the login when the browser closes."

    de = read.("docs/de/home-deployment.md")
    assert de =~ "Eine Abmeldung beendet die Anmeldung nur in diesem Browser"
    assert de =~ "eine vorher genommene Kopie des Sitzungs-Cookies bleibt gültig"
    assert de =~ "`0` schaltet den serverseitigen Ablauf ab"
    assert de =~ "ändere `PORTFOLIXIR_UI_PASSWORD` oder rotiere `SECRET_KEY_BASE`"
    refute de =~ "`0` beendet die Anmeldung mit dem Schließen des Browsers."

    env_example = read.(".env.example")
    assert env_example =~ "0 turns the server-side expiry off"
    refute env_example =~ "0 means the login ends when the browser closes"
  end

  # User story (#1264, the Shell polish list #1357; Sprint 30 plan, F2):
  # As an operator who works on one page for a long time,
  # I want the handbook to say that only a page load renews the login,
  # so that being sent to the login from a page I never reloaded is expected,
  # and I know a reload renews it.
  #
  # Acceptance criteria:
  # - The EN and DE deployment pages say, beside PORTFOLIXIR_SESSION_DAYS,
  #   that a page load renews the login, that a page used only through its
  #   controls does not, and that a reload renews it.
  # - The former "using the instance renews it" wording is gone.
  test "the handbook says only a page load renews the login, in English and German" do
    en = normalized_text("docs/home-deployment.md")
    assert en =~ "The window slides: every page load renews it"
    assert en =~ "a page used only through its controls, never reloaded, does not renew it"
    assert en =~ "reload the page to renew the login"
    refute en =~ "using the instance renews it"

    de = normalized_text("docs/de/home-deployment.md")
    assert de =~ "Das Fenster wandert: jeder Seitenaufruf verlängert es"
    assert de =~ "eine Seite, die nur über ihre Bedienelemente genutzt und nie neu geladen wird"
    assert de =~ "lade die Seite neu, um die Anmeldung zu verlängern"
    refute de =~ "die Nutzung der Instanz verlängert es"
  end

  # User story (#1319, the Shell polish list #1357; Sprint 30 plan, F2; the
  # owner's recommended answer of 2026-11-01):
  # As a designer reading the accessibility floor,
  # I want it to name the sign the app prints, the house hyphen-minus,
  # so that the floor, DESIGN.md and Format agree.
  #
  # Acceptance criteria:
  # - EXPERIENCE.md's colour-independence rule and its carriers table say
  #   "an explicit sign (the house hyphen-minus)"; no U+2212 minus remains
  #   in either line.
  test "the accessibility floor names the house hyphen-minus as the explicit sign" do
    experience = "_bmad-output/planning-artifacts/design-language/EXPERIENCE.md"
    lines = experience |> DocsHandbook.read!() |> String.split("\n")

    floor = Enum.find(lines, &String.starts_with?(&1, "- **Colour independence (binding):**"))
    carrier = Enum.find(lines, &String.starts_with?(&1, "| Gain / loss |"))

    for line <- [floor, carrier] do
      assert line =~ "an explicit sign (the house hyphen-minus)", line
      refute line =~ "\u2212", line
    end
  end

  # User story (E25 S1, F57):
  # As an operator configuring the reverse proxy,
  # I want the proxy contract to have the proxy set or append the forwarding
  # headers itself, and to name one exact proxy address,
  # so that no client can hand the throttle a source of its own choosing.
  #
  # Acceptance criteria:
  # - EN and DE say the proxy appends the connecting address to X-Forwarded-For
  #   or overwrites it, sets X-Forwarded-Proto itself, and never passes a value
  #   the client sent through; the "forwarded unchanged" wording is gone.
  # - Both give the nginx and the HAProxy directives.
  # - Both recommend a single trusted-proxy address and no longer suggest a
  #   broad private block.
  # - SECURITY.md states the same contract.
  test "the reverse-proxy contract has the proxy set or append the forwarding headers" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, append, never, unchanged} <- [
          {"docs/home-deployment.md",
           "appends the connecting address to `X-Forwarded-For` or overwrites it",
           "never passes a value the client sent through", "`X-Forwarded-For` unchanged"},
          {"docs/de/home-deployment.md",
           "hängt die verbindende Adresse an `X-Forwarded-For` an oder überschreibt den Header",
           "reicht nie einen Wert durch, den der Client geschickt hat",
           "`X-Forwarded-For` unverändert"}
        ] do
      doc = read.(path)
      assert doc =~ append, path
      assert doc =~ never, path
      refute doc =~ unchanged, path

      assert doc =~ "proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;", path
      assert doc =~ "proxy_set_header X-Forwarded-Proto $scheme;", path
      assert doc =~ "option forwardfor", path
      assert doc =~ "http-request set-header X-Forwarded-Proto https if { ssl_fc }", path

      assert doc =~ "PORTFOLIXIR_TRUSTED_PROXIES=172.18.0.1", path
      refute doc =~ "172.16.0.0/12", path
    end

    security = read.("SECURITY.md")
    assert security =~ "appends the connecting address to `X-Forwarded-For` or overwrites it"
    assert security =~ "never passes a value the client sent through"
    refute security =~ "`X-Forwarded-For` unchanged"
  end

  # User story (closing-act findings SR-3 and SR-4):
  # As an operator who publishes the application and the MCP companion on the
  # host's loopback, as the Compose file does,
  # I want the guide to say that every client on the host reaches them from
  # the one Docker bridge gateway address,
  # so that I know naming that address trusts every local process's
  # forwarding headers, and that a local process sending wrong tokens to the
  # companion locks that one address, which my agent shares.
  #
  # Acceptance criteria:
  # - The Reverse proxy section (EN, DE) says every client on the host arrives
  #   from the gateway address, so naming it trusts their forwarding headers
  #   too, and names the way to trust the proxy alone: attach it to the
  #   stack's network and name its container address.
  # - The companion's section (EN, DE) says the companion counts failed tokens
  #   per connecting address, that a local process sending wrong tokens locks
  #   that address, and that restarting the companion clears the counts.
  #   Since #974 the lock answers wrong tokens only, so it no longer says the
  #   agent is locked out with it (pinned below).
  # - SECURITY.md says both.
  test "the guide says every host client shares the bridge gateway address" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, shared, network, lockout, restart} <- [
          {"docs/home-deployment.md", "every client on the host arrives from that same address",
           "attach the proxy to the stack's network and name its container address",
           "a process on the host that sends wrong tokens locks that address",
           "`docker compose restart mcp`"},
          {"docs/de/home-deployment.md", "jeder Client auf dem Host kommt von derselben Adresse",
           "hänge den Proxy an das Netzwerk des Stacks und nenne seine Container-Adresse",
           "ein Prozess auf dem Host, der falsche Tokens schickt, sperrt diese Adresse",
           "`docker compose restart mcp`"}
        ] do
      doc = read.(path)

      for fragment <- [shared, network, lockout, restart] do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    security = read.("SECURITY.md")

    assert security =~
             "every client on the host reaches the published ports from that one address"

    assert security =~ "the MCP companion counts failed tokens per connecting address"
  end

  # User story (#974, the Sprint 20 plan's D-11):
  # As an operator whose host clients all share one address to the published
  # ports,
  # I want every page that describes the token lockout to say that a correct
  # token passes a locked address and a wrong one still counts,
  # so that a stale client is recognised as harmless to my agent, and the
  # cost of that order is stated where the decision lives.
  #
  # Acceptance criteria:
  # - The deployment guide (EN, DE), SECURITY.md, the API and MCP reference
  #   (EN, DE) and the agent guide (EN, DE) say the token is compared first:
  #   a correct token passes while its address is locked, a wrong one counts
  #   and keeps the lock.
  # - SECURITY.md and ADR-0045 §1's dated note state the cost and that the
  #   UI password stays lock-first; what makes the cost acceptable is pinned
  #   by the next test (H20, #1202).
  test "the guides say a correct token passes a locked source and a wrong one still counts" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, fragments} <- [
          {"docs/home-deployment.md",
           [
             "the lock answers only wrong tokens: your agent's correct token passes while it lasts",
             "a stale client that still sends an old token after a rotation"
           ]},
          {"docs/de/home-deployment.md",
           [
             "trifft die Sperre nur falsche Tokens: Das richtige Token deines Agenten kommt durch, solange sie gilt",
             "ein veralteter Client, der nach einem Tausch noch ein altes Token schickt"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "The token is compared first: a correct token passes while its address is locked (#974)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "Das Token wird zuerst verglichen: Ein richtiges Token kommt durch, solange seine Adresse gesperrt ist (#974)"
           ]},
          {"docs/integration/connect-an-agent.md",
           ["the lock answers only wrong tokens: a correct token passes while it lasts (#974)"]},
          {"docs/de/integration/connect-an-agent.md",
           [
             "die Sperre trifft nur falsche Tokens: Ein richtiges Token kommt durch, solange sie gilt (#974)"
           ]},
          {"SECURITY.md",
           [
             "a bearer token is compared before its source's lock is consulted",
             "the lock labels wrong tokens and slows nothing",
             "a locked guesser who guesses right is let in",
             "the UI password, which a person chooses, meets the lock first",
             "the lock answers only wrong tokens, so the operator's agent, whose token is correct, keeps working"
           ]},
          {"docs/decisions/0045-optional-built-in-authentication.md",
           [
             "Note (2026-10-08, Sprint 20, #974): the bearer tokens compare first",
             "A locked guesser who guesses right is let in",
             "The UI password stays lock-first"
           ]}
        ] do
      doc = read.(path)

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (security review 2026-10-12, H20; #1202, answer (a); T-17):
  # As the operator who generates the tokens,
  # I want the records to say that a random token, not the length floor,
  # makes a guess infeasible, and how to generate one,
  # so that I do not take the 32-byte check for a guarantee it does not give.
  #
  # Acceptance criteria:
  # - SECURITY.md, .env.example, the deployment guide (EN, DE) and llms.txt
  #   say "a random token from `openssl rand -base64 48`" (DE: "ein
  #   zufälliges Token aus").
  # - SECURITY.md says the floor checks length only and no longer credits it
  #   with making a right guess infeasible.
  # - ADR-0045's note of 2026-10-08 carries a dated correction of 2026-10-28.
  test "the records say a random token, not the length floor, makes guessing infeasible" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end
    env_example = ".env.example" |> DocsHandbook.read!() |> String.replace(~r/^# ?/m, "")

    for {path, doc} <- [
          {"SECURITY.md", read.("SECURITY.md")},
          {".env.example", String.replace(env_example, ~r/\s+/, " ")},
          {"docs/home-deployment.md", read.("docs/home-deployment.md")},
          {"docs/llms.txt", read.("docs/llms.txt")}
        ] do
      assert doc =~ "a random token from `openssl rand -base64 48`", path
    end

    assert read.("docs/de/home-deployment.md") =~
             "ein zufälliges Token aus `openssl rand -base64 48`"

    security = read.("SECURITY.md")
    assert security =~ "checks length only"
    refute security =~ "which the 32-byte floor makes infeasible"

    assert read.("docs/decisions/0045-optional-built-in-authentication.md") =~
             "Correction (2026-10-28"
  end

  # User story (#974, Sprint 20 γ closing act, the security lens):
  # As an operator who runs the server from source,
  # I want the records of the token-first order to say where the 32-byte
  # floor that makes it safe holds, and what happens where it does not,
  # so that a short PORTFOLIXIR_API_TOKEN is not read as protected by a
  # floor it was never held to.
  #
  # Acceptance criteria:
  # - ADR-0045's note, SECURITY.md, the deployment guide (EN, DE) and the API
  #   reference (EN, DE) say the floor holds for a release's tokens and the
  #   companion's, and that a from-source server reading PORTFOLIXIR_API_TOKEN
  #   alone holds it to none, so a shorter token meets the lock first.
  # - None of them says any longer that every token meets the floor at boot.
  test "the records say where the token floor holds" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, fragments} <- [
          {"docs/decisions/0045-optional-built-in-authentication.md",
           [
             "The floor holds where a token is checked at boot",
             "the API compares first only while every configured token meets the floor"
           ]},
          {"SECURITY.md",
           [
             "the floor holds for every token a release boots with and for the companion's",
             "while any configured token is shorter, the API consults the lock first, as before"
           ]},
          {"docs/home-deployment.md",
           [
             "a server run from source that reads `PORTFOLIXIR_API_TOKEN` alone holds it to no length floor",
             "a locked address is refused before its token is compared, the correct one too"
           ]},
          {"docs/de/home-deployment.md",
           [
             "ein aus dem Quellcode gestarteter Server, der nur `PORTFOLIXIR_API_TOKEN` liest, hält es an keine Mindestlänge",
             "wird eine gesperrte Adresse abgewiesen, bevor ihr Token verglichen wird, auch das richtige"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "while every token it is configured with meets the 32-byte floor",
             "with a shorter token it consults the lock first"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "solange jedes konfigurierte Token die Mindestlänge von 32 Bytes erreicht",
             "mit einem kürzeren Token prüft sie zuerst die Sperre"
           ]}
        ] do
      doc = read.(path)

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      refute doc =~ "every token meets at boot", "#{path}: every token meets at boot"
    end
  end

  # User story (#941, Sprint 20 γ closing act, the correctness hunter;
  # #1204, Sprint 21 D-4 answer (b)):
  # As an operator reading what the heap cap does,
  # I want the guide to say what fails when a page's load grows past it,
  # so that a page's failure note after a killed load is recognised, and not
  # taken for a page that drops and reconnects.
  #
  # Acceptance criteria:
  # - The guide (EN, DE) says a request past the cap fails alone, and a
  #   page's load, a quote sync and a logo lookup each run apart from the
  #   page, fail alone, and the page answers with its failure note.
  # - It no longer says a page's load takes the page down with it.
  # - HeapCap's moduledoc and the capped-tasks invariant's user story say
  #   the same: a request's process or a page's own process fails alone; a
  #   page's `start_async` load fails alone too, and the page shows its own
  #   failure state (#1204).
  test "the guide says a page's load past the heap cap fails alone and the page shows its failure" do
    # A test file's user story is read without its comment markers.
    read = fn path ->
      text = DocsHandbook.read!(path)

      text =
        if String.ends_with?(path, ".exs"),
          do: String.replace(text, ~r/^\s*# ?/m, ""),
          else: text

      String.replace(text, ~r/\s+/, " ")
    end

    for {path, fragments, refuted} <- [
          {"docs/home-deployment.md",
           [
             "a request that grows past it fails alone, logged, instead of exhausting the machine's memory",
             "A page's load, a quote sync and a logo lookup each run apart from the page, so one that grows past it fails alone, logged, and the page answers with its failure note"
           ], "takes the page down with it"},
          {"docs/de/home-deployment.md",
           [
             "Eine Anfrage, die darüber wächst, scheitert allein und wird protokolliert, statt den Speicher der Maschine zu erschöpfen",
             "Der Ladevorgang einer Seite, eine Kurssynchronisation und eine Logo-Suche laufen jeweils getrennt von der Seite: Wächst einer davon darüber, scheitert er allein, es wird protokolliert, und die Seite antwortet mit ihrem Fehlerhinweis"
           ], "reißt er die Seite mit"},
          {"lib/portfolixir_web/heap_cap.ex",
           [
             "a request's process or a page's own process past it is killed and fails alone",
             "A page's `start_async` load runs in a worker its task watches, so the cap's kill reaches the page as a failed load, and the page shows its own failure state (#1204)"
           ], "takes the page down with it"},
          {"test/invariants/web_tasks_capped_test.exs",
           [
             "a request's process or a page's own process fails alone",
             "a page's `start_async` load fails alone too, and the page shows its own failure state (#1204)"
           ], "takes the page down with it"}
        ] do
      doc = read.(path)

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      refute doc =~ refuted, "#{path}: #{refuted}"
    end
  end

  # User story (security review 2026-10-12, K08):
  # As an operator sizing the instance's memory,
  # I want the guide to name the background walks the heap cap covers and
  # the size of ledger at which a walk reaches it,
  # so that a skipped warm-up in the log is recognised, and the cap is not
  # taken for a bound no read comes near.
  #
  # Acceptance criteria:
  # - The guide (EN, DE) names the warm-up at boot and after each local
  #   midnight and the refresh after a write as walks under the same cap,
  #   each failing alone and logged, its scope skipped.
  # - It states the walk's cost per held security and day and, as measured
  #   on the default cap, the security-days at which a walk reaches it, and
  #   names the cap's configuration under `Portfolixir.HeapCap`.
  # - Neither figure is derived from the other ("so", "daher").
  # - It no longer says no ordinary read or write comes near the cap.
  test "the guide names the background walks under the heap cap and the size that reaches it" do
    for {path, fragments, refuted} <- [
          {"docs/home-deployment.md",
           [
             "The background walks run under the same cap, each in a process of its own: the performance warm-up at boot and after each local midnight, and the refresh after a write",
             "A walk grown past it is killed and logged, its scope is skipped, and the next read computes it",
             "roughly 300 bytes per held security and day, and on the default cap a walk was measured to reach it at roughly 600,000 held security-days",
             "`max_heap_bytes` under `Portfolixir.HeapCap`"
           ], ~r/No ordinary read or write comes near it|day, so a walk reaches the cap/},
          {"docs/de/home-deployment.md",
           [
             "Die Hintergrundberechnungen laufen unter derselben Grenze, jede in einem eigenen Prozess: das Vorwärmen der Performance beim Start und nach jeder lokalen Mitternacht und die Aktualisierung nach einer Schreiboperation",
             "Eine Berechnung, die darüber wächst, wird beendet und protokolliert, ihr Bereich wird übersprungen",
             "rund 300 Bytes je gehaltenem Wertpapier und Tag, und gemessen erreicht eine Berechnung die Standardgrenze bei rund 600.000 gehaltenen Wertpapier-Tagen",
             "`max_heap_bytes` unter `Portfolixir.HeapCap`"
           ],
           ~r/Kein gewöhnliches Lesen oder Schreiben kommt in ihre Nähe|erreicht die Grenze daher/u}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      refute doc =~ refuted, "#{path}: #{inspect(refuted)}"
    end
  end

  # User story (E25 S2, F54):
  # As an operator restoring a backup,
  # I want the restore to be all or nothing, the instance started only after
  # it succeeded, and a check that the database's guards came back,
  # so that a failed restore can never leave a database without its
  # append-only and journal triggers behind a running instance.
  #
  # Acceptance criteria:
  # - The restore step (EN, DE) runs pg_restore with --exit-on-error and
  #   --single-transaction.
  # - Both say to start the instance only once the restore ended without error.
  # - Both compare the number of database triggers before the backup and
  #   after the restore.
  test "the restore is one transaction, and its check counts the triggers" do
    trigger_count = "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal"

    for {path, start_only} <- [
          {"docs/home-deployment.md", "Only if step 3 ended without an error"},
          {"docs/de/home-deployment.md", "Nur wenn Schritt 3 ohne Fehler endete"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s*\\\n\s*/, " ")

      assert doc =~
               "pg_restore -U portfolixir -d portfolixir_prod --no-owner --exit-on-error --single-transaction",
             path

      assert doc =~ start_only, path
      assert doc =~ trigger_count, path
    end
  end

  # User story (E25 S2, F50; T-6 of the 2026-09-24 triage: documented, not
  # migrated):
  # As an operator setting up a new instance,
  # I want the deployment guide to give me a table-owner role that is not a
  # superuser and a runtime role without TRUNCATE, with the SQL,
  # so that the append-only and journal triggers bind the credential the
  # application holds, not only its code.
  #
  # Acceptance criteria:
  # - EN and DE carry the SQL: the two roles, the database handed to the owner,
  #   and the runtime role's grants by default privileges.
  # - Both wire it: the application connects as the runtime role, the
  #   migrations run as the owner in a one-off service, and a restore runs as
  #   the owner.
  # - Both say it is for a new install; an existing instance's move is its
  #   own procedure since #898 (the next test). SECURITY.md names the shipped
  #   default as a known limit.
  test "the deployment guide recommends an owner role and a runtime role without TRUNCATE" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, owner_words, runtime_words, new_install} <- [
          {"docs/home-deployment.md", "not a superuser", "holds no `TRUNCATE`",
           "This is for a new install, before its first start"},
          {"docs/de/home-deployment.md", "kein Superuser", "hat kein `TRUNCATE`",
           "Das gilt für eine neue Installation, vor ihrem ersten Start"}
        ] do
      doc = read.(path)

      for fragment <- [
            "CREATE ROLE portfolixir_owner LOGIN",
            "CREATE ROLE portfolixir_app LOGIN",
            "ALTER DATABASE portfolixir_prod OWNER TO portfolixir_owner;",
            "GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO portfolixir_app;",
            "GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;",
            "DATABASE_URL: postgres://portfolixir_app:",
            "DATABASE_URL: postgres://portfolixir_owner:",
            "docker compose run --rm --build migrate",
            "--role=portfolixir_owner",
            owner_words,
            runtime_words,
            new_install
          ] do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    security = read.("SECURITY.md")
    assert security =~ "connects as the database's bootstrap superuser"
  end

  # User story (E25 S2, F13; #898):
  # As an operator who runs the application as the runtime role,
  # I want every statement the documentation gives me to leave that role able
  # to read and write rows and nothing more,
  # so that the append-only and journal triggers bind the application's
  # credential too: a role with TRUNCATE, ownership or another role's
  # membership goes around them.
  #
  # Acceptance criteria:
  # - On every page, a statement that names the runtime role creates it with a
  #   login and a password, revokes from it, or grants it CONNECT, USAGE,
  #   SELECT, INSERT, UPDATE or DELETE, one by one and not to hand on. PUBLIC,
  #   of which every role is a member, is granted nothing.
  # - The deployment guide's three procedures give it the same statements in
  #   English and German.
  test "the documentation gives the runtime role rows to read and write, and nothing more" do
    statements = fn path -> path |> File.read!() |> runtime_role_statements() end

    for path <- documents(), statement <- statements.(path) do
      assert rows_only?(statement), "#{path}: #{statement}"
    end

    guide = statements.("docs/home-deployment.md")
    assert Enum.count(guide, &(&1 =~ "GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES")) == 2
    assert Enum.count(guide, &(&1 =~ "GRANT CONNECT ON DATABASE")) == 3
    assert guide == statements.("docs/de/home-deployment.md")
  end

  test "a statement that gives the runtime role more is found, wherever a page writes it" do
    for {sql, rows_only} <- [
          {"GRANT ALL ON ALL TABLES IN SCHEMA public TO portfolixir_app;", false},
          {"grant all privileges on tables to portfolixir_app;", false},
          {"GRANT SELECT, TRUNCATE ON transactions TO portfolixir_app;", false},
          {"ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner\n  GRANT SELECT,\n  TRIGGER ON TABLES TO portfolixir_app;",
           false},
          {"GRANT SELECT ON transactions TO portfolixir_app WITH GRANT OPTION;", false},
          {"GRANT portfolixir_owner TO portfolixir_app;", false},
          {"GRANT TRUNCATE ON transactions TO reader, portfolixir_app;", false},
          {"GRANT INSERT ON transactions TO PUBLIC;", false},
          {"CREATE ROLE portfolixir_app LOGIN SUPERUSER PASSWORD 'x';", false},
          {"ALTER ROLE portfolixir_app BYPASSRLS;", false},
          {"ALTER TABLE transactions OWNER TO portfolixir_app;", false},
          {~s(psql -c "GRANT ALL ON transactions TO portfolixir_app"), false},
          {"CREATE ROLE portfolixir_app LOGIN PASSWORD '$APP_PW';", true},
          {"GRANT USAGE, SELECT ON SEQUENCES TO portfolixir_app;", true},
          {"REVOKE TRUNCATE ON transactions FROM portfolixir_app;", true}
        ] do
      page = "Text.\n\n```bash\npsql <<SQL\nSELECT 1;\n#{sql}\nSQL\n```\n"
      assert [statement] = runtime_role_statements(page), sql
      assert rows_only?(statement) == rows_only, sql
    end

    for page <- [
          "Run `GRANT TRUNCATE ON transactions TO portfolixir_app;` as the owner.",
          "Run `grant truncate on transactions\nto portfolixir_app` as the owner.",
          "Then GRANT TRUNCATE ON transactions TO portfolixir_app as the owner.",
          "As the owner:\n\n    GRANT TRUNCATE ON transactions TO portfolixir_app;\n",
          "~~~sql\nGRANT TRUNCATE ON transactions TO portfolixir_app;\n~~~",
          "```sql\nBEGIN; GRANT TRUNCATE ON transactions TO portfolixir_app; COMMIT;\n```",
          "<code>GRANT TRUNCATE ON transactions TO portfolixir_app;</code>"
        ] do
      assert [statement] = runtime_role_statements(page), page
      refute rows_only?(statement), page
    end

    prose = "The owner creates `portfolixir_app`,\ngrants it rows; `portfolixir_app` signs in."
    assert runtime_role_statements(prose) == []
    assert [inline] = runtime_role_statements("`GRANT USAGE ON SCHEMA x TO portfolixir_app`")
    assert rows_only?(inline)
  end

  # Every page of the documentation and every document at the root.
  defp documents, do: Path.wildcard("docs/**/*.md") ++ Path.wildcard("*.md")

  # The SQL statements of a page that name the runtime role, or PUBLIC as who gets
  # something, each on one line: a statement begins a line, a code or a quote in
  # any case, and anywhere else in capitals, and ends at its semicolon or its code.
  defp runtime_role_statements(page) do
    ~r/(?:(?:^\s*|[;`"'>]\s*)\K(?i:grant|revoke|create|alter|reassign)|\b(?:GRANT|REVOKE|CREATE|ALTER|REASSIGN))\b[^;`]*/m
    |> Regex.scan(page)
    |> List.flatten()
    |> Enum.filter(&(&1 =~ ~r/\bportfolixir_app\b|\bTO PUBLIC\b/i))
    |> Enum.map(&(&1 |> String.replace(~r/\s+/, " ") |> String.trim()))
  end

  @row_privileges ~w(CONNECT USAGE SELECT INSERT UPDATE DELETE)

  defp rows_only?(statement) do
    granted =
      Regex.run(
        ~r/\A(?:ALTER DEFAULT PRIVILEGES (?:(?!GRANT).)*)?GRANT ([A-Z, ]+) ON (?:(?! TO ).)+ TO portfolixir_app\z/i,
        statement,
        capture: :all_but_first
      )

    cond do
      granted ->
        hd(granted)
        |> String.upcase()
        |> String.split(~r/, */)
        |> Enum.all?(&(&1 in @row_privileges))

      statement =~ ~r/\ACREATE ROLE portfolixir_app LOGIN PASSWORD '[^']*'\z/i ->
        true

      true ->
        statement =~ ~r/\AREVOKE .* FROM portfolixir_app\z/i
    end
  end

  # User story (#898, answered by the Sprint 20 decision pass):
  # As an operator whose instance already runs as the database's bootstrap
  # superuser,
  # I want the deployment guide to move it onto the owner role and the
  # runtime role, step by step,
  # so that the append-only and journal triggers bind my running instance's
  # credential too, without a new install and without losing a record.
  #
  # Acceptance criteria:
  # - EN and DE carry the move as its own procedure, in this order: stop the
  #   application, back up and check that the backup reads, create the two
  #   roles, replace the database with an empty one the owner owns with the
  #   runtime role's grants and default privileges, restore the backup as the
  #   owner in one transaction, compare the trigger count, migrate as the
  #   owner, start.
  # - Neither says any longer that an existing instance's move is not
  #   described.
  # - Both say that, with the roles, only the runtime role writes while the
  #   application runs, because a delta read's as_of sees only its own role's
  #   transactions (DeltaCursor), and an upgrade therefore stops the
  #   application before it migrates as the owner. SECURITY.md points to the
  #   move.
  test "the deployment guide moves an existing instance onto the owner and runtime roles" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s*\\\n\s*/, " ") end

    for {path, heading, gone, one_role, upgrade} <- [
          {"docs/home-deployment.md", "### Moving an existing instance onto the roles",
           "is not described here", "only the runtime role writes while the application runs",
           "An upgrade stops the application and the companion"},
          {"docs/de/home-deployment.md", "### Eine bestehende Instanz auf die Rollen umstellen",
           "wird hier nicht beschrieben",
           "schreibt nur die Laufzeitrolle, solange die Anwendung läuft",
           "Ein Upgrade hält die Anwendung und den Begleiter an"}
        ] do
      doc = read.(path)
      assert doc =~ heading, path
      refute doc =~ gone, path

      flat = String.replace(doc, ~r/\s+/, " ")
      assert flat =~ one_role, path
      assert flat =~ upgrade, path
      assert flat =~ "`as_of`", path

      [_, move] = String.split(doc, heading, parts: 2)
      [move | _] = String.split(move, ~r/^## /m, parts: 2)

      steps = [
        "docker compose stop app mcp",
        "pg_dump -U portfolixir -d portfolixir_prod --format=custom",
        ~s(echo "backup reads"),
        "SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal",
        "CREATE ROLE portfolixir_owner LOGIN",
        "CREATE ROLE portfolixir_app LOGIN",
        "dropdb -U portfolixir portfolixir_prod",
        "createdb -U portfolixir -O portfolixir_owner portfolixir_prod",
        "GRANT CONNECT ON DATABASE portfolixir_prod TO portfolixir_app;",
        "ALTER DEFAULT PRIVILEGES FOR ROLE portfolixir_owner IN SCHEMA public",
        "pg_restore -U portfolixir -d portfolixir_prod --no-owner --role=portfolixir_owner " <>
          "--exit-on-error --single-transaction",
        "docker compose run --rm --build migrate",
        "docker compose up --build -d"
      ]

      positions =
        for step <- steps do
          case :binary.match(move, step) do
            {at, _length} -> at
            :nomatch -> flunk("#{path}: the move lacks #{step}")
          end
        end

      assert positions == Enum.sort(positions), "#{path}: the move's steps are out of order"
    end

    assert "SECURITY.md" |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") =~
             "and moves an existing instance onto them"
  end

  # User story (#898, Sprint 20 γ closing act, the install lens):
  # As an operator moving an instance onto the roles,
  # I want to note the three figures "Check the restore" compares while the
  # instance still runs,
  # so that I can read them at all: the Wealth page and the API answer only
  # while the application runs, and step 2 stops it.
  #
  # Acceptance criteria:
  # - Step 2 (EN, DE) notes the three figures while the instance runs, then
  #   stops the application and the companion, backs up, and notes the
  #   trigger count.
  # - It no longer notes the three figures after stopping the application.
  test "the move notes the three figures while the instance runs" do
    for {path, heading, running, then_stop, gone} <- [
          {"docs/home-deployment.md", "### Moving an existing instance onto the roles",
           "2. While the instance still runs, note the three figures \"Check the restore\" below compares",
           "Then stop the application and the companion, back up the database, which keeps running, and note its trigger count",
           "and note its trigger count and the three figures"},
          {"docs/de/home-deployment.md", "### Eine bestehende Instanz auf die Rollen umstellen",
           "2. Solange die Instanz noch läuft, die drei Zahlen notieren, die „Wiederherstellung prüfen“ unten vergleicht",
           "Dann die Anwendung und den Begleiter anhalten, die Datenbank, die weiterläuft, sichern und ihre Trigger-Zahl notieren",
           "und ihre Trigger-Zahl und die drei Zahlen notieren"}
        ] do
      [_, move] = path |> DocsHandbook.read!() |> String.split(heading, parts: 2)
      [move | _] = String.split(move, ~r/^## /m, parts: 2)
      move = String.replace(move, ~r/\s+/, " ")

      assert move =~ running, path
      assert move =~ then_stop, path
      refute move =~ gone, path

      {noted, _} = :binary.match(move, running)
      {stopped, _} = :binary.match(move, "docker compose stop app mcp")
      assert noted < stopped, "#{path}: the figures are noted after the stop"
    end
  end

  # User story (E25 S2, F76):
  # As an operator running the Compose deployment,
  # I want the guide to say what actually keeps the instance on my machine,
  # which Docker Engine that needs, and why the startup warning appears,
  # so that I rely on the loopback reach only where it holds, and set a UI
  # password where it does not.
  #
  # Acceptance criteria:
  # - EN and DE name Docker Engine 28.3.3 or newer as a prerequisite, with why.
  # - Both qualify the reach: in Compose the port mapping, not the application,
  #   keeps it on the host's loopback; the unqualified "binds loopback" claim
  #   for the Compose instance is gone.
  # - Both recommend a UI password for a Compose install and explain why the
  #   warning appears there.
  # - ADR-0045 records the qualification as an amendment.
  test "the Compose reach is qualified and the engine prerequisite named" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    for {path, engine, reach, password, gone} <- [
          {"docs/home-deployment.md", "Docker Engine 28.3.3 or newer",
           "the port mapping, not the application, keeps it on the host's loopback",
           "Set `PORTFOLIXIR_UI_PASSWORD` for a Compose install",
           "the instance binds loopback and refuses"},
          {"docs/de/home-deployment.md", "Docker Engine 28.3.3 oder neuer",
           "die Port-Zuordnung, nicht die Anwendung, hält sie auf dem Loopback des Hosts",
           "Setze für eine Compose-Installation `PORTFOLIXIR_UI_PASSWORD`",
           "die Instanz bindet Loopback und weist"}
        ] do
      doc = read.(path)
      assert doc =~ engine, path
      assert doc =~ "CVE-2025-54388", path
      assert doc =~ reach, path
      assert doc =~ password, path
      refute doc =~ gone, path
    end

    adr = read.("docs/decisions/0045-optional-built-in-authentication.md")
    assert adr =~ "Amendment, 2026-09-24 (E25 S2, #887): the loopback-only reach, qualified."
    assert adr =~ "Docker Engine 28.3.3"
  end

  # User story (E25 S1 and S2, review round):
  # As an operator upgrading an instance that already runs,
  # I want the upgrade steps to name what this security pass changes for it,
  # and the guide to say how the login comes back when the ceiling holds it,
  # so that the upgrade brings no redirect loop, no cookie silently without
  # Secure, no refused start and no login I cannot reach.
  #
  # Acceptance criteria:
  # - The Upgrade section (EN, DE) says to name a proxy that reaches the
  #   container through the Docker bridge in PORTFOLIXIR_TRUSTED_PROXIES before
  #   upgrading, or PHX_FORCE_SSL loops and the cookie loses Secure; that every
  #   browser logs in once; and that the MCP token and SECRET_KEY_BASE must meet
  #   their floors.
  # - EN, DE and SECURITY.md say that restarting the application lifts the
  #   login ceiling, and that sessions already logged in keep working.
  # - EN and DE say to check the bridge gateway's address again when the
  #   stack's network is recreated.
  test "the upgrade names the security pass's changes and the ceiling its way out" do
    read = fn path -> path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ") end

    upgrade_section = fn doc ->
      [_, rest] = String.split(doc, "## Upgrade ", parts: 2)
      rest |> String.split(" ## ", parts: 2) |> hd()
    end

    for {path, from, login, restart, recheck} <- [
          {"docs/home-deployment.md", "Upgrading from 0.15.x or earlier",
           "every browser logs in once after the upgrade",
           "Restarting the application clears the counts, the ceiling's included",
           "check it again whenever the stack's network is recreated"},
          {"docs/de/home-deployment.md", "Beim Upgrade von 0.15.x oder älter",
           "jeder Browser meldet sich nach dem Upgrade einmal neu an",
           "Ein Neustart der Anwendung löscht die Zählungen, die der Obergrenze eingeschlossen",
           "prüfe sie erneut, wann immer das Netzwerk des Stacks neu angelegt wird"}
        ] do
      doc = read.(path)
      upgrade = upgrade_section.(doc)

      for fragment <- [
            from,
            login,
            "PORTFOLIXIR_TRUSTED_PROXIES",
            "PHX_FORCE_SSL=true",
            "`Secure`",
            "PORTFOLIXIR_MCP_TOKEN",
            "SECRET_KEY_BASE"
          ] do
        assert upgrade =~ fragment, "#{path} (Upgrade): #{fragment}"
      end

      assert doc =~ restart, path
      assert doc =~ recheck, path
    end

    security = read.("SECURITY.md")
    assert security =~ "restarting the application clears it"
  end

  # User story (E25 S2, F56):
  # As an operator keeping the instance's secrets and backups,
  # I want the guide's commands to create them readable by me only, outside
  # the checkout, and to keep the token off every command line,
  # so that another local user cannot read my secrets file, a full backup of
  # my data, or the token in the process list.
  #
  # Acceptance criteria:
  # - EN and DE create .env with mode 600 and take backups under umask 077 into
  #   a directory outside the checkout, and say to encrypt a copy that leaves
  #   the machine.
  # - The restore check passes the token to curl on standard input; no page
  #   and no document at the root gives a command a token as an argument.
  # - .gitignore covers dump files and the logo archives.
  test "secrets and backups are created private and the token stays off the command line" do
    for {path, encrypt} <- [
          {"docs/home-deployment.md", "encrypt it first"},
          {"docs/de/home-deployment.md", "vorher verschlüsseln"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- [
            "install -m 600 .env.example .env",
            "umask 077",
            "> ~/portfolixir-backups/portfolixir-$(date +%F).dump",
            "< ~/portfolixir-backups/portfolixir-2026-09-23.dump",
            "curl -s -H @-",
            encrypt
          ] do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    for path <- documents() do
      assert {path, []} == {path, path |> File.read!() |> tokens_as_arguments()}
    end

    assert DocsHandbook.read!("README.md") =~ "install -m 600 .env.example .env"

    gitignore = DocsHandbook.read!(".gitignore")
    assert gitignore =~ ~r/^\*\.dump$/m
    assert gitignore =~ ~r/^portfolixir-logos-\*\.tar$/m
  end

  test "a token given to a command as an argument is found, however it is written" do
    for command <- [
          ~S[curl -s -H "Authorization: Bearer $TOKEN" "$API/portfolios"],
          ~S[curl -s -H "Authorization: Bearer ${TOKEN}" "$API/portfolios"],
          ~S[curl -H 'Authorization: Bearer <token>' http://127.0.0.1:4000/api/v1/portfolios],
          ~S[curl --header="authorization: bearer $PORTFOLIXIR_API_TOKEN" "$API/portfolios"],
          "curl -s \\\n  -H \"Authorization: Bearer $KEY\" \\\n  \"$API/portfolios\"",
          ~S[curl --oauth2-bearer "$KEY" "$API/portfolios"],
          ~S[curl "$API/portfolios?token=$TOKEN"],
          ~S[wget --header "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[PAGE=$(curl -sH"Authorization: Bearer $KEY" "$API/portfolios")],
          ~S[get -H "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[get "$API/portfolios?token=$TOKEN"],
          ~S[AUTH="Authorization: Bearer $KEY"; curl -s -H "$AUTH" "$API/portfolios"],
          ~S[AUTH='Authorization: Bearer <token>'],
          ~S[curl -H "Accept: a; q=1" -H "Authorization: Bearer $KEY" "$API/portfolios"],
          ~S[curl -s "$API/health" && curl -s -H "Authorization: Bearer $KEY" "$API/a" | jq .],
          ~S[echo "$(curl -s -H "Authorization: Bearer $KEY" "$API/a")" | jq .],
          ~S[jq . <(curl -s -H "Authorization: Bearer $KEY" "$API/portfolios")],
          ~S[docker compose run -e PORTFOLIXIR_API_TOKEN=$TOKEN app],
          ~S(healthcheck: [ "CMD", "curl", "-H", "Authorization: Bearer $KEY", "$API/a" ])
        ] do
      assert [_] = tokens_as_arguments("Text.\n\n```bash\n#{command}\n```\n"), command
    end

    for command <- [
          ~S[printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -s -H @- "$API$1"],
          ~S[curl -s -H @- "$API$1" <<< "Authorization: Bearer $TOKEN"],
          ~S[curl -s -H @<(printf 'Authorization: Bearer %s\n' "$TOKEN") "$API$1"],
          ~S[curl -s -H @token-header.txt -H "Accept: application/json" "$API$1"],
          ~S[TOKEN=$(grep '^PORTFOLIXIR_API_TOKEN=' .env); curl -s "$API/health"],
          ~S[TOKEN="$PORTFOLIXIR_API_TOKEN"],
          ~S([ -n "$TOKEN" ] || exit 1),
          ~S[printf 'Authorization: Bearer %s\n' "$TOKEN" > token-header.txt],
          ~S[- PORTFOLIXIR_API_TOKEN=${PORTFOLIXIR_API_TOKEN:?set it in .env}],
          "      PORTFOLIXIR_API_TOKEN: ${PORTFOLIXIR_API_TOKEN:?set it in .env}",
          ~S(  "Authorization": "Bearer <PORTFOLIXIR_MCP_TOKEN from .env>"),
          "Authorization: Bearer <PORTFOLIXIR_API_TOKEN>"
        ] do
      assert tokens_as_arguments("Text.\n\n```bash\n#{command}\n```\n") == [], command
    end

    inline = "Example: `curl -H \"Authorization: Bearer $KEY\" $API/portfolios`."
    assert [^inline] = tokens_as_arguments(inline)
    assert tokens_as_arguments("Send `Authorization: Bearer <PORTFOLIXIR_MCP_TOKEN>`.") == []
  end

  # What keeps a token off a command line: `printf` and `echo` run in the shell
  # and hand it on by a pipe or a file, a here-string is a command's input, and a
  # test for an empty one, an assignment and a setting start no command.
  @kept_off [
    ~r/\b(?:printf|echo)\b(?:(?!\$\()[^|>;&`])*(?=[|>])/,
    ~r/<\(\s*(?:printf|echo)\b[^()]*\)/,
    ~r/<<<\s*(?:"[^"]*"|'[^']*'|\S+)/,
    ~r/\[\s+-[nz]\s[^\]]*\]/,
    ~r/^\s*(?:export\s+|-\s+)?\w+=(["']?)\$(?:\w+|\{[^}]*\})\1\s*$/,
    ~r/^\s*(["']?)(?:authorization|\w*TOKENS?)\1:\s.*/i
  ]

  # A token's variable, a header made of a variable, and the header as an option
  # or kept for one.
  @token_text ~r/\$\{?\w*TOKEN|(?:authorization|bearer)\b.*\$|(?:-\w*H|--header|=)[=\s]*["']?authorization|--oauth2-bearer/i

  # The lines of a page that put a token among a command's arguments, where every
  # local user reads it in the process list.
  defp tokens_as_arguments(page) do
    for line <- page |> String.replace(~r/\\\n\s*/, " ") |> String.split("\n"),
        Enum.reduce(@kept_off, line, &String.replace(&2, &1, "")) =~ @token_text,
        do: line
  end

  # User story:
  # As the operator or the agent correcting an account or a security,
  # I want the handbook and the API page to say, in English and German, when
  # a currency or a portfolio binding freezes and what a frozen change
  # answers,
  # so that a refused edit is expected, not a surprise (ADR-0050 §11).
  #
  # Acceptance criteria:
  # - The API page, both languages, states the currency freeze on the
  #   security and the cash-account PATCH with its 422 and its counted error.
  # - The handbook, both languages, states the security freeze on every path
  #   including the search dialog's merge, and the accounts' currency and
  #   binding freeze.
  test "the docs state the identity-field freezes in English and German" do
    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "`currency_code` **freezes** once it has a transaction or a quote",
             "`currency_code` **freezes** once a transaction references the account",
             "is frozen once referenced (1 securities account, 12 transactions)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "**friert ein**, sobald es eine Transaktion oder einen Kurs hat",
             "**friert ein**, sobald eine Transaktion über eines ihrer beiden Konten",
             "is frozen once referenced (1 securities account, 12 transactions)"
           ]},
          {"docs/product-documentation.md",
           [
             "### Identity fields that freeze (ADR-0050 §11)",
             "**Merge online fields** and **Update existing**",
             "**Currency and binding freeze once referenced**"
           ]},
          {"docs/de/product-documentation.md",
           [
             "### Identitätsfelder, die einfrieren (ADR-0050 §11)",
             "**Online-Felder übernehmen** und **Vorhandenes aktualisieren**",
             "**Währung und Bindung frieren ein, sobald verwiesen**"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story:
  # As the operator re-importing an export, or the agent that renamed an
  # imported account,
  # I want the handbook and the API page to say, in English and German, what
  # the import checks before it creates anything, when an account is created,
  # what happens to an internal transfer and which rows collapse,
  # so that a skipped row or an account that was not created is expected
  # (ADR-0050 §3–§6, L2, #884).
  #
  # Acceptance criteria:
  # - The handbook, both languages, states the hash-first check with the
  #   retired hash, the lazy account creation with the bucket tag and the
  #   rename case, the internal-transfer skip, and the collapse scoped by the
  #   file's accounts.
  # - The API page, both languages, states the rename case for the two
  #   account update routes and tools.
  test "the docs state the re-import contract's importer half in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "### What a re-import checks first (ADR-0050)",
             "**before anything is resolved or created**",
             "**retired content hash**",
             "created **with their first imported booking**, never up front",
             "the bucket tag lands on exactly the accounts the import created",
             "creates no empty account under the old name",
             "**transfer whose two sides lead to the same account or depot**",
             "Only rows of the same Portfolio Performance account collapse"
           ]},
          {"docs/de/product-documentation.md",
           [
             "### Was ein erneuter Import zuerst prüft (ADR-0050)",
             "**bevor irgendetwas aufgelöst oder angelegt wird**",
             "**stillgelegter Inhalts-Hash**",
             "entstehen **mit ihrer ersten importierten Buchung**, nie vorab",
             "der Bucket-Tag landet auf genau den Konten, die der Import angelegt hat",
             "legt kein leeres Konto unter dem alten Namen an",
             "**Umbuchung, deren beide Seiten auf dasselbe Konto oder Depot führen**",
             "Zusammengefasst werden nur Zeilen desselben Portfolio-Performance-Kontos"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "The hash is checked before anything resolves",
             "a cash account or depot is created only with its first new booking",
             "leaves no empty account under the old name"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "Der Hash wird geprüft, bevor irgendetwas aufgelöst wird",
             "ein Verrechnungskonto oder Depot entsteht erst mit seiner ersten neuen Buchung",
             "kein leeres Konto unter dem alten Namen hinterlässt"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1024):
  # As an operator about to drop a Portfolio Performance CSV,
  # I want the handbook to say, in English and German, what the CSV path
  # requires and what it assumes,
  # so that an English export, an account in another currency or a renamed
  # security does not surprise me in the preview, and I know when to export
  # JSON v1 instead.
  #
  # Acceptance criteria:
  # - The handbook, both languages, states that the CSV path takes German
  #   column names and type labels only and refuses an English export with
  #   the columns it lacks, reads every row as EUR (no currency column), and
  #   matches a security by its name only (no ISIN), and points to JSON v1 for
  #   other currencies and for ISINs.
  # - The import_converter prompt states the same two assumptions, so the
  #   handbook and the agent's instructions do not drift apart.
  # - Both languages state that a number is read in German notation only and
  #   any other is a row error, so a file that imported before may now show
  #   row errors (#1491, N-03); the prompt says such a number is refused.
  test "the handbook states what the CSV path requires and assumes, in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "### What a Portfolio Performance CSV requires",
             "**German column names and type labels only.**",
             "*CSV missing columns: Datum, Typ, …*",
             "**Every row in EUR.** The CSV has no currency column",
             "**Securities by name only.** The CSV carries no ISIN",
             "For other currencies and for matching by ISIN, export **JSON v1**",
             # #1491 (N-03): a number in another notation is refused.
             "**Numbers in German notation only** (issue #1491).",
             "a file that imported before may therefore now show row errors, which is the point"
           ]},
          {"docs/de/product-documentation.md",
           [
             "### Was eine Portfolio-Performance-CSV voraussetzt",
             "**Nur deutsche Spaltennamen und Typ-Bezeichnungen.**",
             "*CSV-Spalten fehlen: Datum, Typ, …*",
             "**Jede Zeile in EUR.** Die CSV hat keine Währungsspalte",
             "**Wertpapiere nur über den Namen.** Die CSV enthält keine ISIN",
             "Für andere Währungen und die Zuordnung über die ISIN exportiere **JSON v1**",
             "**Zahlen nur in deutscher Schreibweise** (Issue #1491).",
             "eine Datei, die vorher importiert wurde, kann deshalb jetzt Zeilenfehler zeigen"
           ]},
          {"mcp-server/src/prompts.ts",
           [
             "The CSV books every row in EUR: it has no currency column.",
             "The CSV carries no ISIN, so the importer matches a security by its name",
             "A number in any other notation, such as 1.5, 12.34 or 1,234.56, is refused"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (ADR-0053 §6, A6):
  # As the operator whose history was imported under an older reading of
  # its rows,
  # I want the handbook, in English and German, to say how the preview lists
  # the bookings whose stored cash differs from the file and what its own
  # confirm changes,
  # so that I know how to correct them and what stays as it was.
  #
  # Acceptance criteria:
  # - The import handbook has a section on the correction: its heading as the
  #   preview names it, that it is a step of its own apart from the import's
  #   confirm, what it writes and never writes, the journal, that a second
  #   drop shows nothing, that it finds a booking by its content hash, and
  #   that it has no API route and no MCP tool.
  # - The CSV paragraph no longer says the import has no correction, and the
  #   CSV and negative-tax paragraphs point at the section.
  test "the handbook describes the correction of bookings imported under an older reading" do
    for {path, fragments, stale} <- [
          {"docs/product-documentation.md",
           [
             "### Bookings already imported, with a different amount",
             "**Already imported, with a different amount**",
             "**a step of its own**, apart from **Confirm import**",
             "for a JSON purchase or sale also its price",
             "its settlement amount, security amount and rate",
             "not the booking's id, its content hash, its fees or taxes, nor a CSV row's price",
             "audit journal under the operator, labelled *import correction*",
             "dropping the same file again books nothing and shows no section",
             "finds a booking by the content hash its row still carries",
             "no API route and no MCP tool",
             "(#bookings-already-imported-with-a-different-amount)"
           ], "the import has no correction for them yet"},
          {"docs/de/product-documentation.md",
           [
             "### Bereits importiert, mit anderem Betrag",
             "**Bereits importiert, mit anderem Betrag**",
             "**ein eigener Schritt**, unabhängig von **Import bestätigen**",
             "bei einem JSON-Kauf oder -Verkauf auch seinen Kurs",
             "seinen Abrechnungsbetrag, seinen Betrag in Wertpapierwährung und den Kurs der Abrechnung",
             "nicht die ID der Buchung, ihr Inhalts-Hash, ihre Gebühren oder Steuern, auch nicht der Kurs einer CSV-Zeile",
             "im Audit-Journal unter dem Betreiber festgehalten, gekennzeichnet als *import correction*",
             "Dieselbe Datei erneut abzulegen, bucht nichts und zeigt keinen Abschnitt",
             "findet eine Buchung über den Inhalts-Hash, den ihre Zeile noch trägt",
             "ohne API-Route und ohne MCP-Tool",
             "(#bereits-importiert-mit-anderem-betrag)"
           ], "noch keine Korrektur"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      refute doc =~ stale, "#{path}: #{stale}"
    end
  end

  # User story (ADR-0053 §6; found by the α closing act, UAT persona):
  # As the operator reading the handbook beside the correction section,
  # I want it to name the table's figure columns as the page names them,
  # so that "per the file" does not promise a figure the file does not hold.
  #
  # Acceptance criteria:
  # - The section names the cash "as booked", "corrected" — what the
  #   correction writes, the cash the row books today — and the
  #   "difference" (board ux-design-2026-10-07/03-correction-sentence ④),
  #   in German "gebucht", "korrigiert" und die "Differenz"; the retired
  #   column word is gone from that sentence.
  test "the handbook names the correction table's columns as the page does" do
    for {path, fragment, stale} <- [
          {"docs/product-documentation.md",
           "its cash **as booked**, **corrected** (what the correction writes, the cash " <>
             "the row books today) and the **difference**", "**per the file**"},
          {"docs/de/product-documentation.md",
           "ihr Geld **gebucht**, **korrigiert** (was die Korrektur schreibt, das Geld, " <>
             "das die Zeile heute bucht) und die **Differenz**", "**laut Datei**"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")
      assert doc =~ fragment, "#{path}: #{fragment}"
      refute doc =~ stale, "#{path}: #{stale}"
    end
  end

  # User story (#1118, #1193; found by the α closing act):
  # As the operator whose nominal sale with a tax refund was imported
  # before the preview refused such a row,
  # I want the handbook, in English and German, to say what the row's
  # warning then says,
  # so that I do not enter the sale by hand a second time.
  #
  # Acceptance criteria:
  # - Beside the refusal's remedy, the negative-tax section says that such a
  #   row imported before says it is already imported and points to its
  #   line under "Already imported, with a different amount" (#1193, Sprint
  #   21 α7, board ux-design-2026-10-09/07-imports ①), and not to enter it
  #   again.
  test "the handbook says a refused row already imported is not entered again" do
    for {path, fragment} <- [
          {"docs/product-documentation.md",
           "If such a row was imported before Portfolixir refused it, its warning says " <>
             "instead that it is already imported and points to its line under \"Already " <>
             "imported, with a different amount\", where its figures and the remedy by hand " <>
             "stand (see below): do not enter it again."},
          {"docs/de/product-documentation.md",
           "Wurde eine solche Zeile importiert, bevor Portfolixir sie zurückwies, sagt ihre " <>
             "Warnung stattdessen, dass sie bereits importiert ist, und verweist auf ihre " <>
             "Zeile unter „Bereits importiert, mit anderem Betrag“, wo ihre Beträge und die " <>
             "Abhilfe von Hand stehen (siehe unten): nicht noch einmal erfassen."}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")
      assert doc =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (#1118; found by the α closing act, UAT persona; board
  # ux-design-2026-10-07/01-import-preview ③, "What 'by hand' means"):
  # As the operator whose sale the preview refused with "Book the sale by
  # hand, and the refund as a tax refund of its own",
  # I want the handbook to say what "by hand" means and how I book each
  # part today,
  # so that I am not left looking for a screen that does not book one, and
  # the account ends where Portfolio Performance shows it.
  #
  # Acceptance criteria:
  # - The negative-tax section repeats the remedy in the warning's words and
  #   gives the board's recipe: the sale at its `Betrag`, its `Gebühren` as
  #   a fee booking, the refund as a tax refund; together they move the
  #   row's `Gesamtpreis`.
  # - A synthetic worked example whose figures add up to the Gesamtpreis
  #   (7,50 - 9,90 + 12,40 = 10,00), as CSV rows that the import reads to
  #   exactly that cash.
  # - It says no screen books a fee or a tax refund yet (#1206) and names
  #   the routes that work: one CSV row each, or the API (`POST
  #   /api/v1/transactions`, types `sell`, `fee`, `tax_refund`) and the MCP
  #   companion (`portfolixir.transactions.create`).
  # - In German alike, the remedy with "Steuererstattung".
  test "the handbook says what booking a refused sale by hand means, and how" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "book the sale by hand, and the refund as a tax refund of its own.",
             "A sale's own cash must be above zero, so \"by hand\" means three bookings: " <>
               "the sale at its `Betrag`, without fees or taxes; its `Gebühren` as a fee " <>
               "booking; and the refund as a tax refund. Together they move the row's " <>
               "`Gesamtpreis`.",
             "Betrag 7,50, Gebühren 9,90, Steuern -12,40 and Gesamtpreis 10,00, that is " <>
               "the sale credited 7,50, the fee debited 9,90 and the refund credited " <>
               "12,40: 7,50 - 9,90 + 12,40 = 10,00.",
             "No screen books a fee or a tax refund yet (issue #1206). Book them as rows " <>
               "of a CSV in the export's German shape, one row each, or over the API " <>
               "(`POST /api/v1/transactions` with the types `sell`, `fee` and " <>
               "`tax_refund`) or the MCP companion (`portfolixir.transactions.create`):"
           ]},
          {"docs/de/product-documentation.md",
           [
             "den Verkauf von Hand buchen, die Erstattung als eigene Steuererstattung.",
             "Das eigene Geld eines Verkaufs muss über null liegen, also heißt „von Hand“ " <>
               "drei Buchungen: der Verkauf zu seinem `Betrag`, ohne Gebühren und Steuern; " <>
               "seine `Gebühren` als Gebührenbuchung; und die Erstattung als " <>
               "Steuererstattung. Zusammen bewegen sie den `Gesamtpreis` der Zeile.",
             "Betrag 7,50, Gebühren 9,90, Steuern -12,40 und Gesamtpreis 10,00 heißt das: " <>
               "der Verkauf mit 7,50 gutgeschrieben, die Gebühr mit 9,90 belastet und die " <>
               "Erstattung mit 12,40 gutgeschrieben, 7,50 - 9,90 + 12,40 = 10,00.",
             "Noch bucht keine Maske eine Gebühr oder eine Steuererstattung (Issue #1206). " <>
               "Buche sie als Zeilen einer CSV in der deutschen Form des Exports, je eine " <>
               "Zeile, oder über die API (`POST /api/v1/transactions` mit den Typen " <>
               "`sell`, `fee` und `tax_refund`) oder den MCP-Begleiter " <>
               "(`portfolixir.transactions.create`):"
           ]}
        ] do
      raw = DocsHandbook.read!(path)
      doc = String.replace(raw, ~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      # The worked example's rows, read by the import, move the Gesamtpreis.
      [example] =
        Regex.scan(~r/```text\n(Datum;Typ;[^`]*Steuerrückerstattung;;;;12,40[^`]*)```/u, raw,
          capture: :all_but_first
        )
        |> List.flatten()

      assert {:ok, %Preview{errors: [], entries: entries}} =
               CsvParser.parse(example)

      assert Enum.map(entries, & &1.kind) == ["sell", "fee", "tax_refund"]

      moved =
        Enum.reduce(entries, Decimal.new(0), fn entry, sum ->
          case PortfolioPerformance.direction(entry.kind, nil) do
            :credit -> Decimal.add(sum, entry.gross_amount)
            :debit -> Decimal.sub(sum, entry.gross_amount)
          end
        end)

      assert Decimal.equal?(moved, Decimal.new("10.00")), "#{path}: #{moved}"
    end
  end

  # User story (#1118; found by the α closing act, UAT persona and design
  # critic):
  # As the operator reading the handbook's list of rows the preview refuses,
  # I want it to quote the refused credit row as the page now shows it,
  # so that I recognise the warning I see and nothing quotes a retired
  # sentence.
  #
  # Acceptance criteria:
  # - The list quotes the sale's warning in the sentence of board
  #   ux-design-2026-10-07/01-import-preview ③, with and without a refund,
  #   and says that another credit kind reads "booking" and that a JSON row
  #   names its `amount` as the Gesamtpreis, in the page's notation.
  # - German as the board writes it, "Steuererstattung" in the sentence.
  # - The retired "… leaves -4,90 to credit" / "… lässt -4,90 zur
  #   Gutschrift" is quoted nowhere.
  test "the handbook quotes the refused credit row as the page shows it" do
    for {path, fragments, stale} <- [
          {"docs/product-documentation.md",
           [
             "*sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain " <>
               "for the sale — row not imported. Book the sale by hand, and the refund as a " <>
               "tax refund of its own.*",
             "*sell with Gesamtpreis -4,90: nothing would remain for the sale — row not " <>
               "imported. Book the sale by hand.*",
             "Any other credit reads *booking* where a sale reads *sale*",
             "a JSON row names its `amount` as the Gesamtpreis, its figures in the page's " <>
               "notation"
           ], "to credit —"},
          {"docs/de/product-documentation.md",
           [
             "*Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf " <>
               "blieben -4,90 — Zeile nicht übernommen. Den Verkauf von Hand buchen, die " <>
               "Erstattung als eigene Steuererstattung.*",
             "*Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts — Zeile nicht " <>
               "übernommen. Den Verkauf von Hand buchen.*",
             "Jede andere Gutschrift heißt *Buchung*, wo ein Verkauf *Verkauf* heißt",
             "eine JSON-Zeile nennt ihren `amount` als Gesamtpreis, ihre Zahlen in der " <>
               "Schreibweise der Seite"
           ], "zur Gutschrift —"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      refute doc =~ stale, "#{path}: #{stale}"
    end
  end

  # User story (ADR-0050 §2 as amended on 2026-10-07, #904):
  # As the operator who renamed an account or a depot in Portfolio
  # Performance and dropped its export again,
  # I want the handbook, in English and German, to say why that row is not
  # prefilled and what to choose,
  # so that I map it onto the account it was renamed from instead of booking
  # its history a second time.
  #
  # Acceptance criteria:
  # - The import handbook says when a name gets no prefill (no booking under
  #   it, while the file's other names have), that it holds whatever the name
  #   resolves to, the row's sentence as the page shows it, that the import
  #   waits for a choice, what choosing the old account does (nothing booked
  #   twice, the name remembered) and what "+ Create new" does, and that a
  #   first import and a file whose every name is known are prefilled as
  #   before.
  # - #1195 (Sprint 21 α8; ADR-0050 as amended on 2026-10-09): that such a
  #   row is withheld with a provisional count until the counts are
  #   refined, that a name whose bookings are all booked is then prefilled
  #   unless a choice was made, that a remembered former name asks once
  #   more for a new booking, and that a counting that stops releases
  #   nothing, a writer in the portfolio under way among its causes (H53).
  test "the handbook says why a renamed account's row waits for a choice" do
    for {path, fragments, stale} <- [
          {"docs/product-documentation.md",
           [
             "**A name no booking was imported under.**",
             "while the file's other names do",
             "its select reads *Decide…*, whatever the name would have been prefilled with",
             "*No booking under this name has been imported yet, though the file's other names have. If the account was renamed in Portfolio Performance, choose the existing account here; otherwise “+ Create new”.*",
             "**Confirm import** waits until you choose",
             "nothing is booked twice",
             "keeps the new name as a former name of that account",
             # The α closing act (EC-F2): the name maps by itself only once
             # a booking under it has been imported.
             "which an import maps by itself once a booking under the new name has been imported",
             "*+ Create new* books the rows on a new account",
             "is prefilled as before",
             # #1195 (ADR-0050 as amended on 2026-10-09): the dry run's
             # answer releases a name whose bookings are all booked, and a
             # remembered former name asks again only for a new booking.
             "its count reads *provisional · recomputing*",
             "is prefilled with that account once the counts are refined, unless you have chosen already",
             "a later file that brings a new booking under the new name asks once more",
             "If the counting stops",
             "or because a rename, a merge or another import in the portfolio is under way"
           ], ["so the next import prefills it by itself", "until then the row asks again, and"]},
          {"docs/de/product-documentation.md",
           [
             "**Ein Name, unter dem nichts importiert ist.**",
             "während die anderen Namen der Datei es tun",
             "Die Auswahl zeigt *Entscheiden…*, gleich womit der Name sonst vorbelegt worden wäre",
             "*Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen dieser Datei schon. Wurde das Konto in Portfolio Performance umbenannt, hier das bestehende Konto wählen, sonst „+ Neu anlegen“.*",
             "**Import bestätigen** wartet, bis Sie wählen",
             "nichts wird doppelt gebucht",
             "behält den neuen Namen als früheren Namen dieses Kontos",
             "den ein Import selbst zuordnet, sobald eine Buchung unter dem neuen Namen importiert ist",
             "*+ Neu anlegen* bucht die Zeilen auf ein neues Konto",
             "wird wie bisher vorbelegt",
             "ihre Zahl lautet *vorläufig · wird neu berechnet*",
             "wird die Zeile mit diesem Konto vorbelegt, sobald die Zählung verfeinert ist, sofern Sie nicht schon gewählt haben",
             "eine spätere Datei, die unter dem neuen Namen eine neue Buchung bringt, fragt noch einmal",
             "Bricht die Zählung ab",
             "oder weil im Portfolio gerade eine Umbenennung, eine Zusammenführung oder ein anderer Import läuft"
           ],
           [
             "sodass der nächste Import ihn selbst vorbelegt",
             "bis dahin fragt die Zeile erneut, und"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      for stale <- stale do
        refute doc =~ stale, "#{path}: #{stale}"
      end
    end
  end

  # User story:
  # As the operator or the agent renaming an imported account, or mapping an
  # export's account onto one of another name,
  # I want the handbook and the API page to say, in English and German, that
  # the old name is kept as a former name, how the import resolves a name,
  # what remembering a remap does and what removing a former name costs,
  # so that a routed row is expected and a refused name is understood
  # (ADR-0050 §4, §10; L2, #884).
  #
  # Acceptance criteria:
  # - The handbook, both languages, states the name rule on Accounts &
  #   depots, and on the import the live-then-former resolution, the drifted
  #   re-export, the undecided ambiguous name, the remembered remap (a
  #   changed prefill only; a move said in the row before the confirm, L5b)
  #   and its limit, the refreshed stale mapping and the upgrade's backfill.
  # - The API page, both languages, states former_names on the payloads, the
  #   rename cases, the guard's 422 and the removal route with its cost.
  test "the docs state former names, the name guard and the remembered remap in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "**Names and former names** (ADR-0050 §4)",
             "keeps its previous name as a **former name**",
             "**Accounts are found by name, then by former name.**",
             "a re-export that changed inside Portfolio Performance",
             "A name two accounts carry is prefilled with nothing",
             "**remembers** the mapping by default",
             # The α fix round (EC-F2's caveat, #1195 holds the behaviour):
             # the name maps by itself only once a booking under it is
             # imported.
             "the name becomes a former name of that account, which an import maps by itself once a booking under the name has been imported",
             "A prefill you leave as it is remembers nothing",
             "remembering **moves** it",
             "the choice holds for this import only",
             "merged or deleted before you confirm",
             "the upgrade replays the renames the audit journal holds"
           ]},
          {"docs/de/product-documentation.md",
           [
             "**Namen und frühere Namen** (ADR-0050 §4)",
             "behält seinen bisherigen Namen als **früheren Namen**",
             "**Konten werden über den Namen gefunden, dann über einen früheren Namen.**",
             "ein Export, der sich in Portfolio Performance verändert hat",
             "Ein Name, den zwei Konten tragen, wird mit nichts vorbelegt",
             "wird die Zuordnung standardmäßig **gemerkt**",
             "Der Name wird früherer Name dieses Kontos, den ein Import selbst zuordnet, sobald eine Buchung unter dem Namen importiert ist",
             "Eine unveränderte Vorbelegung merkt nichts",
             "**verschiebt** das Merken ihn",
             "gilt die Wahl nur für diesen Import",
             "vor dem Bestätigen zusammengeführt oder gelöscht",
             "das Update spielt die Umbenennungen nach, die das Audit-Journal hält"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`former_names`",
             "`DELETE /api/v1/cash_accounts/:id/former_names?name=`",
             "`DELETE /api/v1/securities_accounts/:id/former_names?name=`",
             "An import that still names '\\<name>' will then create a new account.",
             "the previous name is not kept: an import naming it books to that other account",
             "answers `422` with `errors.name`",
             "resolves a file's account name by the live name first, then by the former names"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`former_names`",
             "`DELETE /api/v1/cash_accounts/:id/former_names?name=`",
             "`DELETE /api/v1/securities_accounts/:id/former_names?name=`",
             "Ein Import, der '\\<name>' noch nennt, legt dann ein neues Konto an.",
             "wird der bisherige Name nicht behalten: Ein Import, der ihn nennt, bucht auf jenes andere Konto",
             "antwortet `422` mit `errors.name`",
             "löst den Kontonamen einer Datei zuerst über den aktuellen Namen auf, dann über die früheren Namen"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (L5b, #608, #884):
  # As the operator merging a duplicate security on the securities page, or
  # reading what an import preview's account rows now say,
  # I want the handbook, in English and German, to describe the security
  # merge dialog and the import preview's per-row states, and the API page
  # to stop announcing both as "to follow",
  # so that the screen and the handbook say the same thing.
  #
  # Acceptance criteria:
  # - The handbook, both languages, names the row menu's Merge into…, the
  #   searched target, the ISIN choice without a default, the disabled
  #   confirm, "Merge the other way" and the survivor's overview line.
  # - The handbook, both languages, names the per-row counts, "Remember this
  #   mapping", the told-apart same-named accounts, the disabled "+ Create
  #   new", and the result's remembered names, grouped duplicates and the
  #   bookings a restated set balance absorbs.
  # - Neither API page says the security merge dialog still follows or that
  #   the import page never moves a former name.
  test "the docs describe the security merge dialog and the import preview's row states" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "**Merge into…** in the duplicate's row menu",
             "the first step searches the security to keep",
             "neither is preselected",
             "stays disabled, with the missing choice named beside it",
             "**Merge the other way**",
             "its overview line names the former ISIN and the merge",
             "**already imported**",
             "*nothing to create*",
             "**Remember this mapping**",
             "Two accounts of the same name are told apart",
             "stays in the list, disabled, with the reason",
             "grouped by the check that skipped it",
             "that balance absorbs its amount"
           ]},
          {"docs/de/product-documentation.md",
           [
             "**Zusammenführen in…** im Zeilenmenü des Duplikats",
             "sucht der erste Schritt das Wertpapier, das bleibt",
             "keine ist vorausgewählt",
             "bleibt gesperrt, die fehlende Wahl daneben genannt",
             "**Andersherum zusammenführen**",
             "seine Übersichtszeile nennt die frühere ISIN und die Zusammenführung",
             "**bereits importiert**",
             "*nichts anzulegen*",
             "**Zuordnung merken**",
             "Zwei Konten gleichen Namens werden in der Liste durch das unterschieden",
             "bleibt in der Liste, gesperrt, mit dem Grund",
             "gruppiert nach der Prüfung, die ihn übersprungen hat",
             "dieser Stand nimmt ihren Betrag auf"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    for {path, stale} <- [
          {"docs/integration/api-and-mcp.md",
           ["merge dialog on the securities page follows", "The import page never moves"]},
          {"docs/de/integration/api-and-mcp.md",
           ["auf der Wertpapierseite folgt im selben Batch", "Vorschau kann das noch nicht"]},
          {"docs/product-documentation.md", ["the dialog on the securities page follows"]},
          {"docs/de/product-documentation.md", ["der Dialog auf der Wertpapierseite folgt"]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- stale do
        refute doc =~ fragment, "#{path} still says: #{fragment}"
      end
    end
  end

  # User story (#871, pick G6-A):
  # As the operator whose delete was refused because rules read the object,
  # I want the handbook to say where the named rules are,
  # so that I know the names take me to the rule in the view it applies in.
  test "the docs state that a refusal links each rule to Risk in its view" do
    for {path, fragment} <- [
          {"docs/product-documentation.md",
           "each name links to Risk in the view the rule applies in"},
          {"docs/de/product-documentation.md",
           "jeder Name führt auf „Risiko“ in der Ansicht, in der die Regel gilt"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")
      assert doc =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (#872, ADR-0049 §4 and §8 as amended by the Sprint 16 plan D-6):
  # As the operator, or the operator's agent, reading the handbook,
  # I want a policy rule's rename stated where the rules are described,
  # so that a rename is not mistaken for a new version, nor replaced by a
  # retire-and-recreate that splits the rule's history.
  #
  # Acceptance criteria:
  # - The product docs, in English and German, say the rule's name opens its
  #   dialog and that a rename creates no version.
  # - The integration docs, in English and German, document the PATCH route,
  #   that it is outside the versioning, what it refuses, and the MCP tool.
  test "the docs state a policy rule's rename in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "A rule's **name is a link** that opens its dialog",
             "A rename changes only the label: it creates no version"
           ]},
          {"docs/de/product-documentation.md",
           [
             "Der **Name einer Regel ist ein Link** und öffnet ihren Dialog",
             "Umbenennen ändert nur die Bezeichnung: Es entsteht keine Version"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`PATCH /api/v1/policy_rules/:id` — body `{\"name\": \"…\"}`",
             "a rule-level edit **outside the versioning**",
             "a `422` naming each such field, and nothing is written",
             "`portfolixir.policy_rules.rename`"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`PATCH /api/v1/policy_rules/:id` — Rumpf `{\"name\": \"…\"}`",
             "**außerhalb der Versionen**",
             "ein `422`, das jedes solche Feld nennt, und nichts wird geschrieben",
             "`portfolixir.policy_rules.rename`"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # E25 S3, F32 (#888), the S3/S4 review round (R3): the local-use NAT64
  # prefix is a special-purpose block the outbound policy refuses; an
  # IPv6-only operator reads which prefix works before a logo download fails.
  test "the docs state which NAT64 prefix the outbound policy accepts" do
    for {path, fragments} <- [
          {"docs/home-deployment.md",
           ["well-known NAT64 prefix `64:ff9b::/96`", "`64:ff9b:1::/48` is a special-purpose"]},
          {"docs/de/home-deployment.md",
           ["bekannte NAT64-Präfix `64:ff9b::/96`", "`64:ff9b:1::/48` ist wie die privaten"]},
          {"SECURITY.md", ["local-use IPv4/IPv6 translation prefix (`64:ff9b:1::/48`)"]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1154):
  # As the operator reading the contribution table's handbook section,
  # I want it to name the identifier chain the table now uses, the WKN
  # included,
  # so that two same-named securities without an ISIN read as the Positions
  # table reads them, and DESIGN.md says the same.
  #
  # Acceptance criteria:
  # - The contribution section (EN, DE) names the ISIN, then the WKN, then
  #   the record's number, and no longer falls from the ISIN straight to the
  #   number.
  # - DESIGN.md's twin rule says the engine's contribution row carries the
  #   WKN and the API payload does not.
  test "the handbook's contribution twins name the WKN before the number" do
    for {path, heading, chain, gone} <- [
          {"docs/product-documentation.md", "### Contribution by position",
           "the ISIN where both have one and they differ, else the WKN on the same terms, else the record's number",
           "the ISIN where both have one and they differ, else the record's number"},
          {"docs/de/product-documentation.md", "### Beitrag je Position",
           "die ISIN, wo beide eine haben und sie sich unterscheiden, sonst ebenso die WKN, sonst die Nummer des Datensatzes",
           "unterscheiden, sonst die Nummer des Datensatzes"}
        ] do
      [_, section] = path |> DocsHandbook.read!() |> String.split(heading, parts: 2)

      section =
        section |> String.split(~r/^### /m, parts: 2) |> hd() |> String.replace(~r/\s+/, " ")

      assert section =~ chain, path
      refute section =~ gone, path
    end

    design =
      "_bmad-output/planning-artifacts/design-language/DESIGN.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s+/, " ")

    refute design =~ "The contribution payload carries no WKN"
    assert design =~ "the engine's contribution row carries the WKN"
  end

  # User story (FR-41, ADR-0051 §12, board pick A):
  # As a local portfolio maintainer reading the handbook's performance
  # section,
  # I want it to say what the contribution table under the chart shows and
  # that it adds up to the period's money result,
  # so that I can read the table without reverse-engineering it.
  #
  # Acceptance criteria:
  # - The English and German handbooks name the table, its formula, the three
  #   remainder lines, the ten-largest limit with "show all", the unvalued
  #   note, and that the sum row equals the money figure beside the TTWROR.
  # - Since #928 (Sprint 21 α4): the handbooks and the API references say a
  #   coupon naming its bond is that position's income, and the interest
  #   line holds the interest bookings that name no security.
  test "the docs describe the contribution table and its sum in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "### Contribution by position",
             "end value − start value − flows + income − costs",
             # #928 (ADR-0051's amendment of 2026-10-09): a coupon naming its
             # bond is that position's income; the line keeps the rest.
             "plus the dividends and the bond coupons that name it, as credited",
             "interest that names no security (account interest, and a coupon stored without its bond",
             "standalone fees and taxes, and the currency effect on cash",
             "the sum row equals the money figure in the badge",
             "the ten largest by absolute amount",
             "counted zero"
           ]},
          {"docs/de/product-documentation.md",
           [
             "### Beitrag je Position",
             "Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten",
             "Dividenden und der Anleihekupons, die die Position nennen",
             "Zinsen ohne Wertpapier (Kontozinsen und ein Kupon, der ohne seine Anleihe gebucht ist",
             "einzelne Gebühren und Steuern sowie der Währungseffekt auf Bargeld",
             "die Summenzeile ist genau der Betrag im Abzeichen",
             "die zehn mit dem größten Betrag",
             "null gezählt"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "where `income` is the dividends and the interest bookings that name the position's security (a bond's coupon)",
             "`interest` (the interest bookings that name no security: account interest, and every coupon stored without its bond)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "wobei `income` die Dividenden und die Zinsbuchungen sind, die das Wertpapier der Position nennen (der Kupon einer Anleihe)",
             "`interest` (die Zinsbuchungen ohne Wertpapier: Kontozinsen und jeder Kupon, der ohne seine Anleihe gebucht ist)"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#330, ADR-0052; pick H3 = A):
  # As a local portfolio maintainer holding bonds,
  # I want the handbook and the API reference, in English and German, to say
  # what a bond's master data is, the quantity convention, how the remaining
  # term and both yields are computed, and what "priced on two scales" means,
  # so that I can read the figures and check a bond against its statement.
  #
  # Acceptance criteria:
  # - The handbooks name the section, the hundredth convention (the nominal
  #   is quantity × 100), both formulas, the 365-day year, what is excluded,
  #   and the two-scales note with its place in the Wealth data quality.
  # - The API references name the six fields, the bond block with each
  #   metric's computation basis, and the two-scales rule.
  test "the docs describe bond master data, its metrics and the two scales in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "### Bonds: master data and key metrics (ADR-0052)",
             "a hundredth of its face amount",
             "the nominal held is quantity × 100",
             "current yield** = coupon ÷ price",
             "(coupon + (100 − price) ÷ remaining term in years) ÷ price",
             "in years of 365 days",
             "Accrued interest, fees and taxes are not included",
             "20 to 500 times a booked price per unit",
             "bonds **priced on two scales**",
             "**No yield from a price per unit.**"
           ]},
          {"docs/de/product-documentation.md",
           [
             "### Anleihen: Stammdaten und Kennzahlen (ADR-0052)",
             "ein Hundertstel des Nominals",
             "das Nominal im Bestand ist Stück × 100",
             "laufende Rendite** = Kupon ÷ Kurs",
             "(Kupon + (100 − Kurs) ÷ Restlaufzeit in Jahren) ÷ Kurs",
             "in Jahren zu 365 Tagen",
             "Stückzinsen, Gebühren und Steuern sind nicht enthalten",
             "20- bis 500-Fache eines gebuchten Preises je Stück",
             "**auf zwei Skalen bepreist**",
             "**Keine Rendite aus einem Preis je Stück.**"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "### Bonds: master data and the bond reading (ADR-0052)",
             "`coupon_rate`",
             "`coupon_frequency`",
             "`face_value_currency_code`",
             "**quantity × 100**",
             "Every metric carries its own `computation_basis`",
             "a latest quote 20 to 500 times a booked price per unit",
             "`null` with `price_on_unit_scale: true`",
             "each a ratio rounded half up at scale 6",
             "`coupon_rate` and `face_value` keep 6 decimal places",
             "a bond's `coupon_rate` and `face_value` (6)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "### Anleihen: Stammdaten und Anleihe-Lesung (ADR-0052)",
             "`coupon_rate`",
             "`coupon_frequency`",
             "`face_value_currency_code`",
             "**Stück × 100**",
             "Jede Kennzahl trägt ihre eigene `computation_basis`",
             "ein letzter Kurs vom 20- bis 500-Fachen eines gebuchten Preises je Stück",
             "`null` mit `price_on_unit_scale: true`",
             "jeweils eine Verhältniszahl, kaufmännisch auf sechs Nachkommastellen gerundet",
             "`coupon_rate` und `face_value` halten 6 Nachkommastellen",
             "`coupon_rate` und `face_value` einer Anleihe (6)"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#330, closing act on U7, finding 6):
  # As the maintainer reading ADR-0052 after the merge,
  # I want its status to say plainly what kind of decision it is and which
  # merge adopted it, and its consequences to name the cases its two rules
  # get wrong,
  # so that the record does not borrow a planning PR's adoption rule, and a
  # distressed bond named by the guard is a known case, not a surprise.
  #
  # Acceptance criteria:
  # - The status names a story-level decision recorded by #330's story and
  #   adopted by the merge of Sprint 18's PR γ (#1054); it no longer cites
  #   ADR-0026 step 1 or PR #780, which concern planning PRs.
  # - The consequences name the guard's known false positive (a distressed
  #   bond legitimately booked at about 3 % of par and quoted at 65) and the
  #   price-at-most-5 rule's.
  test "ADR-0052 states its adoption plainly and names its known false positives" do
    adr =
      "docs/decisions/0052-bond-master-data-in-dedicated-columns.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s+/, " ")

    [status] = Regex.run(~r/\*\*Status:\*\*[^*]*/, adr)

    assert status =~ "a story-level decision, recorded by #330's story"
    assert status =~ "adopted by the merge of Sprint 18's PR γ (#1054)"
    refute status =~ "ADR-0026"
    refute status =~ "#780"

    [consequences] = Regex.run(~r/## Consequences.*/s, adr)
    assert consequences =~ "a known false positive"
    assert consequences =~ "about 3 % of par and quoted at 65"
    assert consequences =~ "at most 5"
  end

  # User story (#1068, Sprint 19 plan D-15):
  # As the operator and the agent reading why a bond is or is not named as
  # priced on two scales,
  # I want the handbooks and the API references, in English and German, to
  # say that a bond class or bond master data brings a security under the
  # guard, to describe the reverse case and the data_quality value, and
  # ADR-0052 to carry the dated note that reverses its two Consequences
  # statements,
  # so that the record, the docs and the code say the same thing.
  #
  # Acceptance criteria:
  # - The handbooks describe the reverse case (quotes near 1 beside bookings
  #   near 100, 1/500 to 1/20) and, since #1112 (Sprint 21 γ2), that the
  #   security's own Overview names it too, the master-data signal on a security showing no
  #   class, that a bond stored as Equity needs its class set, the "no asset
  #   class" badge, the Overview line's two-scales count in the line's
  #   singular (since issue 1417 over the held bonds, the catalog-wide set
  #   in parentheses), and the inference's whole-word rule with its
  #   unrecognised shorthands.
  # - The API references name data_quality two_scales and the reading's
  #   direction, forward and reverse.
  # - ADR-0052 carries a note dated 2026-10-06 citing D-15 that names both
  #   reversed statements; the decision's four sections stay as taken.
  test "the docs and ADR-0052 describe the reverse case and the bond signal (#1068)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "The **reverse case** is named too (issue #1068)",
             "a latest quote 1/500 to 1/20 of a booked price per unit",
             "**Which securities the guard reads.**",
             "shows **no** asset class (none set, none inferred) and carries bond master data: a maturity or a coupon",
             "set its class to Bond (or Government bond)",
             "The security's own Overview names it too",
             "marked *no asset class*",
             "one held bond priced on two scales",
             "is catalog-wide on purpose",
             "\"TurboCall\" or \"CallOS\", is not recognised"
           ]},
          {"docs/de/product-documentation.md",
           [
             "Auch der **umgekehrte Fall** wird genannt (Issue #1068)",
             "ein letzter Kurs von 1/500 bis 1/20 eines gebuchten Preises je Stück",
             "**Welche Wertpapiere der Wächter liest.**",
             "wenn es **keine** Anlageklasse zeigt (keine gesetzte, keine abgeleitete) und Anleihe-Stammdaten trägt",
             "muss auf Anleihe (oder Staatsanleihe) gesetzt werden",
             "Wertpapiers nennt ihn ebenfalls",
             "*ohne Anlageklasse* markiert",
             "eine Anleihe auf zwei Skalen bepreist",
             "umfasst mit Absicht den ganzen Katalog",
             "„TurboCall“ oder „CallOS“, wird nicht erkannt"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`two_scales` — issue #1068",
             "`direction: \"forward\"`",
             "`direction: \"reverse\"` (issue #1068) — a latest quote 1/500 to 1/20",
             "has **no** asset class, stored or inferred",
             "and itself at most 5"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`two_scales` — Issue #1068",
             "`direction: \"forward\"`",
             "`direction: \"reverse\"` (Issue #1068) — ein letzter Kurs von 1/500 bis 1/20",
             "**keine** Anlageklasse hat, weder gespeichert noch abgeleitet",
             "und selbst höchstens 5"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    adr =
      "docs/decisions/0052-bond-master-data-in-dedicated-columns.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s*\n\s*>?\s*/, " ")

    [note] = Regex.run(~r/\*\*Note 2026-10-06 \(#1068, Sprint 19 plan D-15\).*/, adr)
    assert note =~ "reverse case"
    assert note =~ "1/500 to 1/20"
    assert note =~ "a maturity date or a coupon rate"
    assert note =~ "no asset class as shown"
    assert note =~ "structured product"
    assert note =~ "at most 5"
    assert note =~ "#1112"
    assert note =~ "data-quality line"
    assert note =~ "catalog-wide on purpose"
    assert note =~ "reverses"
  end

  # User story (#1101, Sprint 20 plan D-7; board 02, pick L2 A):
  # As the operator and the agent reading why a held security is named as
  # having quotes that do not match its bookings,
  # I want the handbooks and the API references, in English and German, to
  # state the rule, its basis, where it shows and what clears it, and
  # ADR-0052 §4 to carry a dated note on its sibling,
  # so that the record, the docs and the code say the same thing.
  #
  # Acceptance criteria:
  # - The handbooks name dq=implausible_quote, the rule (the quote of the
  #   booking's day or the latest within 7 days before it, outside [1/2, 2]
  #   of the price per unit), what is skipped (a price of 0, no quote in the
  #   window), the one split basis and the unrecorded split, the bond booked
  #   per piece, the overlap with two scales, the problem severity, the
  #   Overview's finding with its scope word, Wealth's note, and what clears
  #   it.
  # - The API references name data_quality implausible_quote with its
  #   envelope's findings and computation_basis.
  # - ADR-0052 carries a note dated 2026-10-09 citing D-7 on §4's sibling.
  # --- Sprint 28 Q begin ---
  # User story (#1410, #1411, #1415; Sprint 28 Lane Q):
  # As the operator and the agent reading the handbooks,
  # I want the quote sync's stop at a Manual feed, its refusal of another
  # currency and the currency_mismatch set described where the sync and the
  # sets are,
  # so that the docs and the code say the same thing.
  #
  # Acceptance criteria:
  # - The handbooks name the Manual/None stop, the refusal (GBp against
  #   GBP), the stored provider currency, the set's chip and the Overview's
  #   clause, in English and German; the API references name manual_feed,
  #   currency_mismatch as a sync reason and as a data_quality set with its
  #   findings; the upgrade notes carry the release note.
  test "the docs describe the quote sync's stops and the currency_mismatch set (Lane Q)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "|implausible_quote|currency_mismatch|asset_class_outside_set`",
             "A quote feed of *Manual* or *None* stops the sync",
             "An answer in another currency is refused",
             "(`GBp`) is refused for a security in pounds (`GBP`)",
             "Missing FX · Currency mismatch",
             # Since issue 1417 (Sprint 29 D2) the Overview counts the held ones.
             "2 held securities whose provider reports another currency than their own"
           ]},
          {"docs/de/product-documentation.md",
           [
             "|implausible_quote|currency_mismatch|asset_class_outside_set`",
             "Eine Kursquelle *Manuell* oder *Keine* hält die Synchronisierung an",
             "Eine Antwort in einer anderen Währung wird abgelehnt",
             "Kein Wechselkurs · Währung abweichend",
             "2 gehaltene Wertpapiere, deren Anbieter eine andere Währung meldet als ihre eigene"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "skipped with `manual_feed`",
             "`reason` `currency_mismatch`",
             "`currency_mismatch` — issue #1415",
             "`provider_currency_at` (ISO 8601"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "mit `manual_feed` übersprungen",
             "`reason` `currency_mismatch`",
             "`currency_mismatch` — Issue #1415"
           ]},
          {"docs/home-deployment.md", ["**The quote sync stops at a Manual feed** (#1410"]},
          {"docs/de/home-deployment.md",
           ["**Die Kurssynchronisierung hält bei einer manuellen Kursquelle an** (#1410"]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # --- Sprint 28 Q end ---

  # --- S37 A2 begin ---
  # User story (Sprint 37 A1 and A2, #1484; plan D-6):
  # As an operator upgrading an instance whose plans are steered by a blank
  # parent or a cash target, and the agent that reads its drifts,
  # I want the upgrade notes to name every served figure that moves and the
  # fields the allocation read gains,
  # so that a drift that changes with the upgrade is read as the new rule
  # and not as a move of the portfolio.
  #
  # Acceptance criteria:
  # - The English and the German upgrade notes carry one bold paragraph
  #   for the sprint, naming the three shapes of plan whose figures move
  #   (a blank parent over targeted children, a plan short of 100 % with a
  #   cash target, a cash target alone) with a worked figure each.
  # - Both name target_source and drift_target_weight, and that the policy
  #   findings are computed again under version 6.
  test "the upgrade notes name the plan figures Sprint 37 moves (S37 A2)" do
    for {path, fragments} <- [
          {"docs/home-deployment.md",
           [
             "**A target plan has one sum, and the cash target is a share of the whole** " <>
               "(#1484, from the release that carries Sprint 37 on)",
             "there is no migration",
             "**A blank parent over targeted children.**",
             "where it read 60 % with drifts of −40.0, −16.7 and −10.0 pp",
             "**A plan short of 100 % with a cash target.**",
             "target × (1 − cash target) / (sum − cash target)",
             "where it read +3.3 pp on Core and −3.3 pp on cash",
             "**A cash target alone.**",
             "8 % held against 5 % reads +3.0 pp, where it read −92.0 pp",
             # Closing act, A: the roll-up holds at every level, and a
             # cash target alone flips drift_basis.
             "A category at any level without a weight of its own counts with the sum of its children's targets",
             "Below the top level the plan's sum stays as it was, and the category itself gains a target, a drift and rebalancing hints",
             "`drift_basis` reads `full_plan` for such a plan, where it read `allocated_portion`",
             "A plan in which no category without a weight of its own has a targeted child reads as before where it sums to 100 %, and where it is short of 100 % without a cash target",
             "The position targets read with `min_drift=` (`portfolixir.targets.list_positions`) serves the same `drift_target_weight` beside each row's `drift_weight`",
             "`target_source`",
             "`drift_target_weight`",
             "computed again under version 6 (`policy_findings`)"
           ]},
          {"docs/de/home-deployment.md",
           [
             "**Ein SOLL-Plan hat eine Summe, und das Cash-Ziel ist ein Anteil am Ganzen** " <>
               "(#1484, ab dem Release mit Sprint 37)",
             "es gibt keine Migration",
             "**Eine leere Oberkategorie über Kategorien mit Ziel.**",
             "wo es 60 % mit Abweichungen von −40,0, −16,7 und −10,0 pp zeigte",
             "**Ein Plan unter 100 % mit Cash-Ziel.**",
             "Ziel × (1 − Cash-Ziel) / (Summe − Cash-Ziel)",
             "wo es +3,3 pp bei Core und −3,3 pp bei Cash zeigte",
             "**Ein Cash-Ziel allein.**",
             "8 % gehalten gegen 5 % zeigt +3,0 pp, wo es −92,0 pp zeigte",
             "Eine Kategorie auf jeder Ebene ohne eigenes Gewicht zählt mit der Summe der Ziele ihrer Unterkategorien",
             "Unterhalb der obersten Ebene bleibt die Summe des Plans, wie sie war, und die Kategorie selbst erhält ein Ziel, eine Abweichung und Rebalancing-Hinweise",
             "`drift_basis` zeigt für einen solchen Plan `full_plan`, wo es `allocated_portion` zeigte",
             "Ein Plan, in dem keine Kategorie ohne eigenes Gewicht eine Unterkategorie mit Ziel hat, liest sich wie zuvor, wo er 100 % ergibt und wo er unter 100 % ohne Cash-Ziel liegt",
             "Die Positionsziele mit `min_drift=` (`portfolixir.targets.list_positions`) liefern dasselbe `drift_target_weight` neben dem `drift_weight` jeder Zeile",
             "`target_source`",
             "`drift_target_weight`",
             "werden unter Version 6 neu berechnet (`policy_findings`)"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      # The old sentences said "top level" and "sums to 100 %" without the
      # condition (closing act, A).
      refute doc =~ "A top-level category without a weight of its own counts"
      refute doc =~ "Eine Kategorie der obersten Ebene ohne eigenes Gewicht zählt"
    end
  end

  # --- S37 A2 end ---

  # --- S37 A3 begin ---
  # User story (Sprint 37 A3, #1518 and #1519; plan D-6; ADR-0023,
  # amendment of 2026-12-05, "Consequences"):
  # As an operator upgrading an instance that holds a category its plan
  # does not name, and the agent that sums its drifts,
  # I want the upgrade notes to say that such a row has no drift any more
  # and that a target of 0 % is a target,
  # so that a null where a number stood is read as the new rule.
  #
  # Acceptance criteria:
  # - The English and the German Sprint 37 paragraph name `has_target` on
  #   category rows and the cash row, the two nullable drift fields, what an
  #   agent that summed drifts over all rows reads, and the stored 0 %.
  test "the upgrade notes name has_target and the nullable drift (S37 A3)" do
    for {path, fragments} <- [
          {"docs/home-deployment.md",
           [
             "**A row without a target has no drift, and a target of 0 % is a target** " <>
               "(#1518, #1519; ADR-0023, amendment of 2026-12-05",
             "`has_target` on every category row and on the cash row",
             "`drift_weight` and `drift_value` are null",
             "An agent that summed drifts over all rows reads null where it read the row's weight",
             "no `rebalance_quantity`",
             "prints a dash for its target and its drift",
             "8 % held against a stored 0 % reads +8.0 pp"
           ]},
          {"docs/de/home-deployment.md",
           [
             "**Eine Zeile ohne Ziel hat keine Abweichung, und ein Ziel von 0 % ist ein Ziel** " <>
               "(#1518, #1519; ADR-0023, Ergänzung vom 2026-12-05",
             "`has_target` auf jeder Kategoriezeile und auf der Cash-Zeile",
             "sind `drift_weight` und `drift_value` null",
             "Ein Agent, der Abweichungen über alle Zeilen summiert hat, liest null, wo er das Gewicht der Zeile las",
             "kein `rebalance_quantity`",
             "einen Strich für ihr Ziel und ihre Abweichung",
             "8 % gehalten gegen gespeicherte 0 % zeigt +8,0 pp"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # --- S37 A3 end ---

  # --- S37 L1 begin ---
  # User story (Sprint 37 L1, #1531 and R-136; plan D-6; ADR-0027, note of
  # 2026-12-05):
  # As an operator upgrading an instance, and the agent that reads its plans,
  # I want the upgrade notes to say that a plan version serves no cash
  # target any more, where the cash target is read instead, and what
  # "Delete plan" leaves,
  # so that a field that is gone is read as the rule and not as a loss.
  #
  # Acceptance criteria:
  # - The English and the German Sprint 37 paragraph name the removed field,
  #   the endpoint that serves the cash target, the copy that carries none,
  #   the row of its own on Classifications, and what the delete leaves.
  test "the upgrade notes say the cash target is the view's (S37 L1)" do
    for {path, fragments} <- [
          {"docs/home-deployment.md",
           [
             "**The cash target is the view's, not a plan version's** (#1531; ADR-0027, " <>
               "note of 2026-12-05",
             "no longer carry `cash_target_weight`",
             "`GET /api/v1/portfolios/:portfolio_id/cash_target`",
             "A copy of a plan carries no cash target",
             "\"Cash target of the view\"",
             "\"Save plan\" no longer writes it",
             "\"Delete plan\" leaves the view's cash target, which keeps steering",
             "Nothing stored changes"
           ]},
          {"docs/de/home-deployment.md",
           [
             "**Das Cash-Ziel gehört der Ansicht, nicht einer Planversion** (#1531; ADR-0027, " <>
               "Notiz vom 2026-12-05",
             "tragen kein `cash_target_weight` mehr",
             "`GET /api/v1/portfolios/:portfolio_id/cash_target`",
             "Eine Kopie eines Plans trägt kein Cash-Ziel",
             "„Cash-Ziel der Ansicht“",
             "„Plan speichern“ schreibt es nicht mehr",
             "„Plan löschen“ lässt das Cash-Ziel der Ansicht stehen, und es steuert weiter",
             "Nichts Gespeichertes ändert sich"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (Sprint 37 L1, #1531; plan D-6):
  # As the operator reading the handbook's target plan section,
  # I want it to describe the cash target as the view's own row, saved on
  # its own, and to say what deleting a plan leaves,
  # so that the handbook no longer promises "actual-only" for a view whose
  # cash target keeps steering.
  #
  # Acceptance criteria:
  # - The English and the German page name the row and its own save, the
  #   table's row without a field, what "Delete plan" leaves in both places
  #   that describe it, and where the cash target is set.
  # - Neither page says the cash row is locked while a version is edited.
  test "the handbook says the cash target is the view's, and what a delete leaves (S37 L1)" do
    for {path, fragments, gone} <- [
          {"docs/handbook/classifications-and-targets.md",
           [
             "**Cash target of the view** (*Cash-Ziel der Ansicht*)",
             "its own **Save cash target**",
             "**Save plan** writes the category and position targets and never the cash target",
             "The view's cash target stays and keeps steering: the Wealth page then shows " <>
               "the cash row with its target and drift and no category targets",
             "falls back to actual-only only when the view has no cash target either",
             "the scope loses its category targets, and the view's cash target stays",
             "Set the cash target in the row **Cash target of the view**"
           ], "is locked while a version is edited"},
          {"docs/de/handbook/classifications-and-targets.md",
           [
             "**Cash-Ziel der Ansicht**",
             "mit eigenem **Cash-Ziel speichern**",
             "**Plan speichern** schreibt die Kategorie- und Positionsziele und nie das Cash-Ziel",
             "Das Cash-Ziel der Ansicht bleibt und steuert weiter: Die Vermögensseite zeigt " <>
               "dann die Cash-Zeile mit Soll und Drift und keine Kategorieziele",
             "fällt sie nur dann auf nur IST zurück, wenn die Ansicht auch kein Cash-Ziel hat",
             "der Geltungsbereich verliert seine Kategorieziele, und das Cash-Ziel der Ansicht bleibt",
             "Setze das Cash-Ziel in der Zeile **Cash-Ziel der Ansicht**"
           ], "ist aber gesperrt, solange eine Version bearbeitet wird"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path} misses: #{fragment}"
      end

      refute doc =~ gone, path
    end
  end

  # --- S37 L1 end ---

  # --- S37 D1 begin ---
  # User story (Sprint 37 D1; plan D-6; ADR-0040, ADR-0030 and ADR-0023,
  # amendments of 2026-12-05):
  # As the operator who steers by a target plan, and the agent that reads
  # and writes it,
  # I want the handbook and the API reference to say what a plan sums to,
  # what a save writes and clears, what "Delete plan" leaves and which
  # fields name a row's target and the target its drift was measured
  # against,
  # so that a figure on Wealth or in a payload can be worked out from the
  # documentation, and no page describes the rules the sprint replaced.
  #
  # Acceptance criteria:
  # - The look-up page for plans has a section on the plan's sum (the three
  #   sources of a category's target at any level, the sum with the view's
  #   cash target, the scaling beside the cash target with its two
  #   exceptions) and one on the save's rules, in English and German.
  # - Wealth's page says a blank parent counts with its children, when the
  #   no-plan hint links and when it names the API, and that a view with a
  #   cash target is not actual-only.
  # - The Off-target card counts a drift of at least 5 pp.
  # - The API reference names target_source, has_target, drift_target_weight
  #   and the nullable drifts on the allocation read, the min_drift example
  #   of the position targets read, and how an entry write differs from the
  #   editor's save.
  # - The upgrade notes name the blank parent's row figures and what the
  #   plan editor's save now stores.
  # - The sentences of the replaced rules are gone.
  test "the handbook and the API reference describe a plan as Sprint 37 built it (S37 D1)" do
    for {path, fragments, gone} <- [
          {"docs/handbook/classifications-and-targets.md",
           [
             "#### What a plan sums to",
             "else its own weight, where one is stored, an explicit 0 % included",
             "else the sum of its children's targets, where at least one child has one",
             "The plan's sum is the sum of the top-level categories' targets plus the view's cash target",
             "t × (1 − c) / (S − c)",
             "a position target on a security filed in no category is compared as stored",
             "| Core 60, Satellite blank over 25 and 15 |",
             "#### What a save writes and clears",
             "A blank category field that the form carried clears its stored row",
             "\"No changes to save.\"",
             "\"Saving replaces this plan with the copy: 3 stored rows are removed.\"",
             "deletes the version the screen shows",
             "A built-in tree has no plan editor"
           ], ["resolved by saving here", "highlighted when Z is not 100%"]},
          {"docs/de/handbook/classifications-and-targets.md",
           [
             "#### Worauf ein Plan summiert",
             "sonst ihr eigenes Gewicht, wo eines gespeichert ist, ein ausdrückliches 0 % eingeschlossen",
             "sonst die Summe der Ziele ihrer Unterkategorien, wo mindestens eine davon eines hat",
             "Die Summe des Plans ist die Summe der Ziele der Kategorien der obersten Ebene plus das Cash-Ziel der Ansicht",
             "t × (1 − c) / (S − c)",
             "ein Positionsziel auf einem Wertpapier, das in keiner Kategorie liegt, wird wie gespeichert verglichen",
             "| Core 60, Satellite leer über 25 und 15 |",
             "#### Was ein Speichern schreibt und löscht",
             "Ein leeres Kategoriefeld, das das Formular trug, löscht seine gespeicherte Zeile",
             "„Keine Änderungen zu speichern.“",
             "„Speichern ersetzt diesen Plan durch die Kopie: 3 gespeicherte Zeilen werden entfernt.“",
             "löscht die Version, die der Bildschirm zeigt",
             "Ein vordefinierter Baum hat keinen Plan-Editor"
           ], ["durch das Speichern hier erledigt", "hervorgehoben, wenn Z nicht 100 %"]},
          {"docs/handbook/wealth.md",
           [
             "*subcategories Σ 40% (no own weight)*",
             "A view with a cash target is never actual-only",
             "\"A target plan on a built-in tree is written over the API or by the agent (portfolixir.targets.set).\"",
             "target × (1 − cash target) / (sum − cash target)"
           ], ["targets deeper in the tree"]},
          {"docs/de/handbook/wealth.md",
           [
             "*Unterkategorien Σ 40% (kein eigenes Gewicht)*",
             "Eine Ansicht mit Cash-Ziel ist nie nur IST",
             "„Ein Soll-Plan auf einem vordefinierten Baum wird über die API oder vom Agenten geschrieben (portfolixir.targets.set).“",
             "Ziel × (1 − Cash-Ziel) / (Summe − Cash-Ziel)"
           ], ["Ziele tiefer im Baum"]},
          {"docs/handbook/overview-and-dashboards.md",
           ["allocation drift is at least **±5 percentage points**"], ["drift exceeds"]},
          {"docs/de/handbook/overview-and-dashboards.md",
           ["mindestens **±5 Prozentpunkte** beträgt"], ["**±5 Prozentpunkte** überschreitet"]},
          {"docs/integration/api-and-mcp.md",
           [
             "`target_source` (`\"positions\"`, `\"own\"`, `\"children\"` or `null`)",
             "`has_target` (boolean)",
             "`drift_weight` and `drift_value` are `null` where `has_target` is `false`",
             "`target_weight × (1 − cash target) / (top_level_target_sum − cash target)`",
             "`target_weight` `\"0.3\"`, `drift_target_weight` `\"0.48\"` and `drift_weight` `\"-0.18\"`",
             "**The two doors (ADR-0030, amendment of 2026-12-05).**",
             "An entry write applies none of the plan editor's save rules",
             "`DELETE /api/v1/portfolios/:portfolio_id/targets/:category_id`"
           ],
           [
             "which explains a `0` `top_level_target_sum`",
             "or `0` when unset; see the cash-target"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`target_source` (`\"positions\"`, `\"own\"`, `\"children\"` oder `null`)",
             "`has_target` (Boolean)",
             "`drift_weight` und `drift_value` sind `null`, wo `has_target` `false` ist",
             "`target_weight × (1 − Cash-Ziel) / (top_level_target_sum − Cash-Ziel)`",
             "`target_weight` `\"0.3\"`, `drift_target_weight` `\"0.48\"` und `drift_weight` `\"-0.18\"`",
             "**Die zwei Türen (ADR-0030, Ergänzung vom 2026-12-05).**",
             "Ein Eintrag wendet keine der Speicherregeln des Plan-Editors an",
             "`unallocated_remainder`"
           ], ["die eine `top_level_target_sum` von `0` über"]},
          {"docs/home-deployment.md",
           [
             "**The plan editor's save follows stated rules** (#1520, #1521, #1533, #1532",
             "`child_target_sum` counts a blank child over targeted grandchildren",
             "applies none of these rules"
           ], []},
          {"docs/de/home-deployment.md",
           [
             "**Das Speichern im Plan-Editor folgt festen Regeln** (Issues #1520, #1521, #1533 und #1532",
             "`child_target_sum` zählt eine leere Unterkategorie über Enkeln mit Ziel mit",
             "wendet keine dieser Regeln an"
           ], []}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path} misses: #{fragment}"
      end

      for sentence <- gone do
        refute doc =~ sentence, "#{path} still says: #{sentence}"
      end
    end
  end

  # --- S37 D1 end ---

  # --- S29 D1 begin ---
  # User story (#1414, Sprint 29 D1; the owner's answer of 2026-11-07 to
  # OQ-1):
  # As the operator and the agent reading why a security is named as having
  # quotes that do not match its bookings,
  # I want the handbooks, the API references and ADR-0052 to say the set is
  # held or not, what it leaves out, that each finding says held, and that
  # the Overview counts the held ones,
  # so that the record, the docs and the code say the same thing.
  #
  # Acceptance criteria:
  # - The handbooks (English, then German) say the guard covers every
  #   security, held or not (issue #1414), name the sold security's series
  #   split-adjusted backwards, the benchmark and retired-unless-held
  #   exclusions, and the Overview's link with holding=held.
  # - The API references name held or not, the findings' held, and the
  #   holding_status narrowing.
  # - ADR-0052 carries a note dated 2026-11-12 citing #1414.
  test "the docs and ADR-0052 describe implausible_quote held or not (#1414)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "compared with its own bookings, held or not (issue #1414)",
             "split-adjusted backwards after the sale",
             "A benchmark is left out, and a retired security unless it is held",
             "`?dq=implausible_quote&holding=held`"
           ]},
          {"docs/de/product-documentation.md",
           [
             "mit seinen eigenen Buchungen verglichen, gehalten oder nicht (Issue #1414)",
             "nach dem Verkauf rückwirkend um einen Split bereinigt",
             "Eine Benchmark bleibt außen vor, ein stillgelegtes Wertpapier, solange es nicht gehalten ist",
             "`?dq=implausible_quote&holding=held`"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "every security, **held or not** (issue #1414)",
             "`held` (`true` or `false`",
             "`holding_status=held`"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "jedes Wertpapier, **gehalten oder nicht** (Issue #1414)",
             "`held` (`true` oder `false`",
             "`holding_status=held`"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    adr =
      "docs/decisions/0052-bond-master-data-in-dedicated-columns.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s*\n\s*>?\s*/, " ")

    [note] = Regex.run(~r/\*\*Note 2026-11-12 \(#1414, Sprint 29 D1\).*/, adr)
    assert note =~ "held or not"
    assert note =~ "benchmark"
    assert note =~ "retired"
  end

  # --- S29 D1 end ---

  test "the docs and ADR-0052 describe implausible_quote (#1101)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
             "#### A quote that does not match the bookings (issue #1101)",
             "or the latest within 7 days before it",
             "below half or above twice the booking's price per unit",
             "A booking at a price of 0",
             "record the split",
             "booked per piece",
             "is not counted again",
             "2 held securities whose quotes do not match their bookings",
             "a problem for negative holdings, for two scales and for quotes that do not match their bookings",
             "What clears it."
           ]},
          {"docs/de/product-documentation.md",
           [
             "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
             "#### Ein Kurs, der nicht zu den Buchungen passt (Issue #1101)",
             "oder der letzte innerhalb von 7 Tagen davor",
             "unter der Hälfte oder über dem Doppelten des Preises je Stück der Buchung",
             "Eine Buchung zum Preis 0",
             "den Split erfassen",
             "je Stück gebucht",
             "wird hier nicht noch einmal gezählt",
             "2 gehaltene Wertpapiere, deren Kurse nicht zu ihren Buchungen passen",
             "Problem für negative Bestände, für zwei Skalen und für Kurse, die nicht zu ihren Buchungen passen",
             "Was ihn aufhebt."
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`implausible_quote` — issue #1101",
             "the envelope adds `findings`",
             "`computation_basis`"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`implausible_quote` — Issue #1101",
             "ergänzt der Umschlag `findings`",
             "`computation_basis`"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end

    adr =
      "docs/decisions/0052-bond-master-data-in-dedicated-columns.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s*\n\s*>?\s*/, " ")

    [note] = Regex.run(~r/\*\*Note 2026-10-09 \(#1101, Sprint 20 plan D-7\).*/, adr)
    assert note =~ "implausible_quote"
    assert note =~ "[1/2, 2]"
    assert note =~ "7 days before"
    assert note =~ "two_scales"
    assert note =~ "per piece"
    assert note =~ "names and converts nothing"
  end

  # User story (#1124, Sprint 20 plan D-8; ADR-0024):
  # As a local portfolio maintainer reading what Wealth's positions table
  # covers,
  # I want the handbook, in English and German, to say that its rows follow
  # the page's scope,
  # so that the table, its totals and its notes are read as one scope.
  #
  # Acceptance criteria:
  # - The Positions paragraph says the rows follow the page's scope: every
  #   portfolio's holdings under Everything, the view's positions under a
  #   view.
  test "the handbooks say Wealth's positions follow the page's scope (#1124)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "The rows follow the page's scope, as every figure on the page does (issue #1124)",
             "under **Everything** they are the holdings of every portfolio, under a view the positions that view holds"
           ]},
          {"docs/de/product-documentation.md",
           [
             "Die Zeilen folgen dem Geltungsbereich der Seite, wie jede Zahl auf ihr (Issue #1124)",
             "unter **Alles** sind es die Bestände aller Portfolios, unter einer Ansicht die Positionen, die diese Ansicht hält"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1110; ADR-0041 §1):
  # As a local portfolio maintainer editing a classification tree,
  # I want the handbook, in English and German, to say which edits compute
  # the category figures again and which only narrow the rows,
  # so that I know the figures beside the tree are the tree I see.
  #
  # Acceptance criteria:
  # - The category-result paragraphs say that a create, a delete, an
  #   assignment, an unassignment or a move computes the figures again, and
  #   that the search and the "Current positions only" toggle do not.
  test "the handbooks say a tree edit computes the category figures again (#1110)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "The figures follow the tree as you edit it (issue #1110)",
             "creating or deleting a category, assigning, unassigning or moving a security, or moving a category under another parent computes them again",
             "Searching the tree or switching **Current positions only** narrows the rows and computes nothing"
           ]},
          {"docs/de/product-documentation.md",
           [
             "Die Zahlen folgen dem Baum, während Sie ihn bearbeiten (Issue #1110)",
             "eine Kategorie anlegen oder löschen, ein Wertpapier zuordnen, die Zuordnung aufheben oder es verschieben, oder eine Kategorie unter eine andere verschieben, berechnet sie neu",
             "Die Suche im Baum und der Schalter **Nur aktuelle Positionen** grenzen die Zeilen ein und berechnen nichts"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  @features_en "docs/features.md"
  @features_de "docs/de/features.md"

  # Board 02 A's six groups (Sprint 36 F2), each with the claims of the
  # former page that belong to it (the 2026-09-30 research's four
  # open-ground claims, the calculation breakdown of FR-41 and the value
  # chart by category), then what Portfolixir is not -- in this order, per
  # language. What the handbook's single page opened with, its overview and
  # core workflow, went back to the handbook's index (the closing act's
  # design critic, finding D4).
  @features_groups %{
    @features_en => [
      {"## Bookings and import", []},
      {"## Value and performance",
       [
         "### The calculation breakdown: which position made how much",
         "### The value chart by category"
       ]},
      {"## Allocation and targets", []},
      {"## Dashboards", []},
      {"## Research and your agent",
       [
         "### The app never calls a language model; your agent does",
         "### A research log your agent reads and writes, on the record",
         "### Prompts that carry the no-advice stance"
       ]},
      {"## Data quality and journal", ["### Figures that say how they were computed"]},
      {"## What Portfolixir is not", ["### Non-goals today"]}
    ],
    @features_de => [
      {"## Buchungen und Import", []},
      {"## Wert und Rendite",
       [
         "### Die Aufschlüsselung: welche Position wie viel beigetragen hat",
         "### Das Wertdiagramm nach Kategorien"
       ]},
      {"## Aufteilung und Ziele", []},
      {"## Dashboards", []},
      {"## Recherche und dein Agent",
       [
         "### Die App ruft nie ein Sprachmodell auf; dein Agent tut es",
         "### Ein Research-Log, das dein Agent liest und schreibt, nachvollziehbar",
         "### Prompts, die die Haltung ohne Beratung mittragen"
       ]},
      {"## Datenqualität und Journal", ["### Zahlen, die sagen, wie sie berechnet wurden"]},
      {"## Was Portfolixir nicht ist", ["### Heutige Nicht-Ziele"]}
    ]
  }

  # User story (Sprint 18 plan, PR δ, D1 "what is better here"; regrouped
  # by Sprint 36 F2, board 02 A):
  # As a stranger deciding whether Portfolixir fits -- or the agent reading
  # the documentation for them --
  # I want one page, in English and German, that shows what Portfolixir does
  # in the six groups the start page names, each with pictures of its
  # screens and each claim with the page that shows it, and then what
  # Portfolixir is not,
  # so that I see what it does and can check every claim instead of
  # believing it.
  #
  # Acceptance criteria:
  # - docs/features.md and docs/de/features.md exist with the docs layout and
  #   the language-switcher front matter, and the navigation lists the page
  #   under Discover.
  # - Each page's h2s are board 02's six groups, in the start page's order,
  #   then "What Portfolixir is not"; each group opens with two or three
  #   pictures of the app and a link to at least one look-up page.
  # - Every claim of the page before F2 stays, an h3 under its group, in its
  #   former order within it, and every section links a page that shows it.
  #   (Before F2 the page led with the four open-ground claims as h2s, then
  #   the calculation breakdown, then what it is not, and the README's first
  #   screen was held to carry no picture but the logo; F3 gives the README
  #   its pictures and its own test.)
  # - Every link is a page of the docs site that exists in docs/ (or the
  #   repository), and every #anchor is a heading id Jekyll gives its target.
  # - The "not" section names the non-goals llms.txt and AGENTS.md name and
  #   claims no production readiness; no other product is named.
  # - The start pages and the README link the page.
  test "a features page shows the six groups with pictures, links what it shows, and says what it is not" do
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    assert navigation =~ "title: Features"
    assert navigation =~ "url: /features.html"

    for {path, lang} <- [{@features_en, "en"}, {@features_de, "de"}] do
      page = DocsHandbook.read!(path)

      assert page =~ ~r/\A---\nlayout: docs\n/, path
      assert page =~ "lang: #{lang}", path
      assert page =~ "lang_en: /features.html", path
      assert page =~ "lang_de: /de/features.html", path

      groups = Map.fetch!(@features_groups, path)

      assert Regex.scan(~r/^## .+$/m, page) |> List.flatten() == Enum.map(groups, &elem(&1, 0)),
             "#{path}: the h2s are not the six groups and what it is not"

      headings = Enum.flat_map(groups, fn {group, claims} -> [group | claims] end)
      positions = Enum.map(headings, &position_of(page, &1, path))
      assert positions == Enum.sort(positions), "#{path}: the sections are out of order"

      [_lead | sections] = String.split(page, "\n## ")

      for group <- Enum.take(sections, 6) do
        [title | _] = String.split(group, "\n")
        [opening | _claims] = String.split(group, "\n### ")
        pictures = length(Regex.scan(~r/\{% include screenshot\.html /, opening))
        assert pictures in 2..3, "#{path}: #{title} shows #{pictures} pictures"
        assert opening =~ ~r{\]\((/de)?/handbook/}, "#{path}: #{title} links no look-up page"
      end

      for section <- page |> String.split(~r/\n##+ /) |> Enum.drop(1) do
        assert section =~ "](",
               "#{path}: section without a link: #{hd(String.split(section, "\n"))}"
      end

      for target <- links_of(page) do
        assert_link_resolves(path, target)
      end

      refute page =~ ~r/Ghostfolio|Wealthfolio|Parqet|getquin|Finanzfluss|rotki|unlike /i, path
    end

    en = normalized_text(@features_en)
    de = normalized_text(@features_de)

    for fragment <- [
          "never calls a language model",
          "`computation_basis`",
          "`portfolixir.notes.append`",
          "`first_setup`",
          "`import_converter`",
          "`position_review`",
          "Do not recommend buying, selling or weighting anything; describe what is recorded.",
          "`portfolixir.portfolios.contribution`",
          "`portfolixir.views.contribution`",
          "**Wealth → Holdings**",
          "no order-placing broker connection",
          "no bank or broker sync",
          "no advice",
          "no hosted service",
          "no phone app",
          "There is no upgrade guarantee and no claim of production readiness."
        ] do
      assert en =~ fragment, "#{@features_en}: #{fragment}"
    end

    for fragment <- [
          "nie ein Sprachmodell auf",
          "`computation_basis`",
          "`portfolixir.notes.append`",
          "`first_setup`",
          "`import_converter`",
          "`position_review`",
          "Do not recommend buying, selling or weighting anything; describe what is recorded.",
          "`portfolixir.portfolios.contribution`",
          "`portfolixir.views.contribution`",
          "**Vermögen → Bestände**",
          "keine Broker-Anbindung, die Orders platziert",
          "keine Bank- oder Broker-Synchronisierung",
          "keine Beratung",
          "keinen gehosteten Dienst",
          "keine Telefon-App",
          "Es gibt keine Upgrade-Garantie und keinen Anspruch auf Produktionsreife."
        ] do
      assert de =~ fragment, "#{@features_de}: #{fragment}"
    end

    for {start, features} <- [
          {"docs/index.md", "/features.html"},
          {"docs/de/index.md", "/de/features.html"}
        ] do
      assert DocsHandbook.read!(start) =~ ~s(href="{{ '#{features}' | relative_url }}"),
             "#{start} does not link the features page"
    end

    assert DocsHandbook.read!("README.md") =~ "(https://portfolixir.app/features.html)"
  end

  defp normalized_text(path), do: path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

  defp position_of(page, heading, path) do
    case :binary.match(page, "\n" <> heading <> "\n") do
      {position, _length} -> position
      :nomatch -> flunk("#{path}: no heading #{heading}")
    end
  end

  # User story (Sprint 18 PR δ closing act):
  # As a newcomer opening the handbook from the site's navigation,
  # I want every navigation entry to land on the section it names,
  # so that the sidebar is not where the documentation first misleads me.
  #
  # Acceptance criteria:
  # - Every url in docs/_data/navigation.yml and its German twin
  #   navigation_de.yml (Sprint 36 S2) is a page of the docs site that exists
  #   in docs/, and its #anchor, if any, is a heading id of that page.
  # - An entry's title names the page it lands on (since Sprint 36 R1 a
  #   look-up page per screen, so an entry needs no anchor).
  test "every navigation entry lands on an existing page and heading" do
    for path <- ["docs/_data/navigation.yml", "docs/_data/navigation_de.yml"] do
      navigation = DocsHandbook.read!(path)

      urls =
        ~r/^\s+url: (\S+)$/m
        |> Regex.scan(navigation, capture: :all_but_first)
        |> List.flatten()

      assert length(urls) > 10

      for url <- urls do
        assert_link_resolves(path, url)
      end
    end

    assert DocsHandbook.read!("docs/_data/navigation.yml") =~
             "title: Accounts and depots\n      url: /handbook/accounts-and-depots.html\n"

    assert DocsHandbook.read!("docs/_data/navigation.yml") =~
             "title: Wealth\n      url: /handbook/wealth.html\n"

    assert DocsHandbook.read!("docs/_data/navigation_de.yml") =~
             "title: Vermögen\n      url: /de/handbook/wealth.html\n"
  end

  # User story (Sprint 18 PR δ closing act):
  # As a reader checking the contribution table against the handbook,
  # I want the handbook to name the three markers a row can carry, in the
  # screen's own words,
  # so that a position sold inside the period is not described as a state the
  # screen does not show it in.
  #
  # Acceptance criteria:
  # - The English handbook's "Contribution by position" names "not held at the
  #   start", "no longer held at the end" and "held at neither end", each for
  #   the case the table uses it for.
  # - The German handbook names the same three markers as the German screen
  #   shows them.
  test "the handbook names the contribution table's three held markers as the screen does" do
    en = DocsHandbook.read!("docs/product-documentation.md")
    de = DocsHandbook.read!("docs/de/product-documentation.md")

    [_, en_section] = String.split(en, "\n#### Contribution by position\n", parts: 2)
    [en_section, _] = String.split(en_section, ~r/\n\#{2,3} /, parts: 2)
    en_section = String.replace(en_section, ~r/\s+/, " ")

    for marker <- ["not held at the start", "no longer held at the end", "held at neither end"] do
      assert en_section =~ ~s("#{marker}"), marker
    end

    assert en_section =~ "bought and sold inside the period"

    [_, de_section] = String.split(de, "\n#### Beitrag je Position\n", parts: 2)
    [de_section, _] = String.split(de_section, ~r/\n\#{2,3} /, parts: 2)
    de_section = String.replace(de_section, ~r/\s+/, " ")

    for marker <- [
          "zu Beginn nicht im Bestand",
          "am Ende nicht mehr im Bestand",
          "weder zu Beginn noch am Ende im Bestand"
        ] do
      assert de_section =~ "„#{marker}“", marker
    end
  end

  defp links_of(page) do
    ~r/\]\(([^)\s]+)\)/
    |> Regex.scan(page, capture: :all_but_first)
    |> List.flatten()
  end

  # A link from a docs page resolves when it is the repository, or a page of
  # the site whose source exists in docs/ -- a .html page from its .md, any
  # other file as itself -- and its #anchor, if any, is a heading id of that
  # source.
  defp assert_link_resolves(page_path, target) do
    if String.starts_with?(target, "https://github.com/peshay/portfolixir") do
      :ok
    else
      refute target =~ ~r/\A[a-z]+:/, "#{page_path}: #{target} leaves the docs site"

      [path | anchor] = String.split(target, "#", parts: 2)

      source =
        cond do
          path == "" -> page_path
          String.starts_with?(path, "/") -> "docs" <> path
          true -> path |> Path.expand("/" <> Path.dirname(page_path)) |> String.trim_leading("/")
        end
        |> String.replace_suffix(".html", ".md")

      assert File.exists?(source), "#{page_path}: #{target} has no page (#{source})"

      for id <- anchor do
        # kramdown's own id scheme drops non-ASCII letters and leading digits
        # where its GFM scheme keeps them; an anchor both agree on survives a
        # change of the site's Markdown input.
        assert id =~ ~r/\A[a-z][a-z0-9-]*\z/,
               "#{page_path}: #{target} needs an ASCII anchor that starts with a letter"

        assert id in heading_ids(DocsHandbook.read!(source)),
               "#{page_path}: #{target} names no heading of #{source}"
      end
    end
  end

  # The ids Jekyll's kramdown gives headings under GitHub Pages' default GFM
  # input: the raw heading text lowercased, every character that is neither a
  # word character, a hyphen nor a space dropped, each space a hyphen, and a
  # repeat numbered -1, -2 and so on. A line inside fenced code is no heading.
  defp heading_ids(markdown) do
    {_fenced, headings} =
      markdown
      |> String.split("\n")
      |> Enum.reduce({false, []}, fn line, {fenced, headings} ->
        cond do
          String.starts_with?(String.trim_leading(line), "```") ->
            {not fenced, headings}

          fenced ->
            {fenced, headings}

          match = Regex.run(~r/\A#+[ \t]+(.+?)[ \t]*\z/, line) ->
            {fenced, [List.last(match) | headings]}

          true ->
            {fenced, headings}
        end
      end)

    {ids, _seen} =
      headings
      |> Enum.reverse()
      |> Enum.map(fn text ->
        text
        |> String.downcase()
        |> String.replace(~r/[^\w\- \t]/u, "")
        |> String.replace(~r/[ \t]/, "-")
      end)
      |> Enum.map_reduce(%{}, fn id, seen ->
        case Map.fetch(seen, id) do
          :error -> {id, Map.put(seen, id, 0)}
          {:ok, count} -> {"#{id}-#{count + 1}", Map.put(seen, id, count + 1)}
        end
      end)

    ids
  end

  # User story (#952):
  # As the operator's agent relying on the audit journal, or a German-speaking
  # reader of the API reference,
  # I want the journal's coverage stated as the code has it, and the German
  # reference to carry the recorded tax statements and their tools,
  # so that neither language understates the guarantee agent writes rely on,
  # and the tax surface is not documented in English alone.
  #
  # Acceptance criteria:
  # - No API or product page, in English or German, still says the journal
  #   covers only security master data with the rest to follow; each says
  #   that every financial write context journals.
  # - The German reference has the recorded-tax-statements section with each
  #   of its routes, and its MCP list names each tax tool.
  # - The German sentence on a recorded statement's system-set `source` sits
  #   with the statement's POST, not in the Audit-Journal section.
  test "the docs state the journal's coverage and the German tax reference (#952)" do
    for {path, stale, current} <- [
          {"docs/integration/api-and-mcp.md",
           ["covers the Catalog/Fx contexts", "armed in sequence"],
           "Every financial write context journals"},
          {"docs/de/integration/api-and-mcp.md",
           ["deckt derzeit die Kontexte Catalog/Fx ab", "nacheinander scharfgeschaltet"],
           "Jeder Schreibkontext mit Finanzdaten journalisiert"},
          {"docs/product-documentation.md",
           ["currently covers security master-data writes", "covered in sequence"],
           "It covers every area that writes financial data"},
          {"docs/de/product-documentation.md",
           ["deckt derzeit Wertpapier-Stammdaten ab", "folgen nacheinander"],
           "Es deckt jeden Bereich ab, der Finanzdaten schreibt"}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- stale do
        refute doc =~ fragment, "#{path} still says: #{fragment}"
      end

      assert doc =~ current, "#{path}: #{current}"
    end

    de_api = DocsHandbook.read!("docs/de/integration/api-and-mcp.md")

    [_, tax_section] =
      String.split(de_api, "### Erfasste Steuerbescheinigungen (ADR-0031)\n", parts: 2)

    [tax_section, _] = String.split(tax_section, "\n## ", parts: 2)

    for route <- [
          "GET /api/v1/tax/parameters",
          "PUT /api/v1/tax/parameters",
          "GET /api/v1/tax/profiles",
          "POST /api/v1/tax/profiles",
          "PATCH /api/v1/tax/profiles/:id",
          "DELETE /api/v1/tax/profiles/:id",
          "GET /api/v1/tax/allowance_orders",
          "PUT /api/v1/tax/allowance_orders",
          "DELETE /api/v1/tax/allowance_orders/:id",
          "GET /api/v1/tax/statement_snapshots",
          "POST /api/v1/tax/statement_snapshots",
          "GET /api/v1/tax/trim_budget",
          "GET /api/v1/tax/statement_snapshots/:id",
          "PATCH /api/v1/tax/statement_snapshots/:id",
          "DELETE /api/v1/tax/statement_snapshots/:id"
        ] do
      assert tax_section =~ "`#{route}", "German tax section lacks #{route}"
    end

    [_, mcp_list] = String.split(de_api, "\n## MCP-Tools\n", parts: 2)

    for tool <- [
          "tax_parameters.list",
          "tax_parameters.upsert",
          "tax_profiles.list",
          "tax_profiles.create",
          "tax_profiles.update",
          "tax_profiles.delete",
          "allowance_orders.list",
          "allowance_orders.put",
          "allowance_orders.delete",
          "tax_snapshots.list",
          "tax_snapshots.get",
          "tax_snapshots.create",
          "tax_snapshots.update",
          "tax_snapshots.delete",
          "tax_snapshots.trim_budget"
        ] do
      assert mcp_list =~ "- `portfolixir.#{tool}`", "German MCP list lacks #{tool}"
    end

    [_, journal_section] = String.split(de_api, "\n## Audit-Journal\n", parts: 2)
    [journal_section, _] = String.split(journal_section, "\n## ", parts: 2)
    source_rule = "Die Quelle einer erfassten Steuerbescheinigung setzt das System (`manual`)"

    refute String.replace(journal_section, ~r/\s+/, " ") =~ source_rule
    assert String.replace(tax_section, ~r/\s+/, " ") =~ source_rule
  end

  # User story (#960):
  # As a reader of ADR-0029 after Sprint 16,
  # I want its ADR-0050 §9 note to name the security merge dialog as shipped,
  # so that the one record still written in the future tense agrees with the
  # API reference and the handbook, which describe the dialog as built.
  #
  # Acceptance criteria:
  # - The note no longer says the operator's dialog follows.
  # - It names **Merge into…** in the securities row menu beside the API
  #   route and the MCP tool.
  test "ADR-0029's ADR-0050 §9 note names the shipped security merge dialog (#960)" do
    adr =
      "docs/decisions/0029-stable-identities-and-reimport-survival.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s*\n\s*>?\s*/, " ")

    [note] = Regex.run(~r/\*\*Amended by \[ADR-0050\]\([^)]*\) §9 .*?\*\*Rejected/, adr)

    refute note =~ "follows in the same batch"
    assert note =~ "**Merge into…** in the securities row menu"
    assert note =~ "`POST /api/v1/securities/:id/merge`"
    assert note =~ "`portfolixir.securities.merge`"
  end

  # User story (#929):
  # As the operator wondering why a security shows the asset class it shows,
  # I want the handbook's inference section, in English and German, and
  # ADR-0012's pipeline to describe what `Security.effective_asset_class/1`
  # runs,
  # so that I can predict a class instead of reading the code.
  #
  # Acceptance criteria:
  # - Each section names the classes the inference returns in the code's
  #   order, every leaf class `derivative_class/1` returns among them, and the
  #   company-logo equity fallback (#408) after the fund rule.
  # - Neither section claims an ISIN prefix (or `IE00`) as a signal, a generic
  #   `derivative` class, GmbH or NV as a legal form, or that a better
  #   heuristic reclassifies every security retroactively.
  # - ADR-0012 carries a dated note that corrects its pipeline summary the
  #   same way, leaving the decision as it was taken.
  test "the asset-class inference docs and ADR-0012 match the code (#929)" do
    source = DocsHandbook.read!("lib/portfolixir/catalog/security.ex")

    [_, cond_body] =
      Regex.run(
        ~r/defp infer_asset_class_code\(name, _isin, ticker_symbol\) do(.*?)\n  end/s,
        source
      )

    [_, derivative_body] =
      Regex.run(~r/defp derivative_class\(name\) when is_binary\(name\) do(.*?)\n  end/s, source)

    classes_of = fn body ->
      ~r/-> "([a-z_]+)"/ |> Regex.scan(body) |> Enum.map(fn [_, class] -> class end)
    end

    leaf_classes = Enum.uniq(classes_of.(derivative_body))
    ordered = classes_of.(cond_body) ++ [hd(leaf_classes), "equity", "fund"]

    assert ordered == [
             "government_bond",
             "etf",
             "crypto",
             "commodity",
             "knock_out",
             "equity",
             "fund"
           ]

    for {path, heading, logo} <- [
          {"docs/product-documentation.md", "### Asset class inference\n", "logo"},
          {"docs/de/product-documentation.md", "### Inferenz der Anlageklasse\n", "Logo"}
        ] do
      [_, section] = path |> DocsHandbook.read!() |> String.split(heading, parts: 2)
      [section, _] = String.split(section, "\n### ", parts: 2)
      section = String.replace(section, ~r/\s+/, " ")

      positions = Enum.map(ordered, fn class -> :binary.match(section, "**#{class}**") end)

      refute :nomatch in positions, "#{path}: a class of #{inspect(ordered)} is missing"
      assert positions == Enum.sort(positions), "#{path}: classes out of the code's order"

      for class <- leaf_classes do
        assert section =~ "**#{class}**", "#{path}: #{class}"
      end

      assert section =~ "#408"
      assert section =~ logo

      for stale <- [
            "IE00",
            "**derivative**",
            "GmbH",
            ", NV,",
            "country-code prefix",
            "Länderpräfix"
          ] do
        refute section =~ stale, "#{path} still says: #{stale}"
      end

      refute section =~ "retroactively reclassifies all matching securities"
      refute section =~ "klassifiziert eine verbesserte Heuristik im Code alle passenden"
    end

    adr =
      "docs/decisions/0012-asset-class-inference-at-read-time.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s*\n\s*>?\s*/, " ")

    [note] = Regex.run(~r/\*\*Note 2026-10-03 \(#929.*/, adr)

    for fragment <- ["`_isin`", "#408", "`changeset/2`", "`is_nil`" | leaf_classes] do
      assert note =~ fragment, "ADR-0012's note: #{fragment}"
    end
  end

  # User story (#943):
  # As the operator who keeps a limit on Wealth → Risk,
  # I want a guide to the Own rules section in English and German, beside
  # the Buckets & Views Guide,
  # so that I can write, change and read a rule without the agent's API page.
  #
  # Acceptance criteria:
  # - The guide exists as an EN baseline with a DE counterpart, carries the
  #   docs layout and the language-switcher front matter, links ADR-0049 and
  #   the API's policy-rule section with .html links only, and sits in the
  #   navigation right after the Buckets & Views Guide (since Sprint 36 S2 in
  #   Guides, as "Own rules" after "Buckets and views").
  # - Each page names the section's controls, kinds, measures, severities and
  #   states as the screen does: the English label, and in German the
  #   catalogue's translation of it.
  # - It covers cap, floor and band; effective-dated versions; the rename
  #   that creates no version; why undetermined is never met; the refusal's
  #   link to Risk in the rule's view; and the agent's "Agent" word.
  # - The handbook's Risk section links the guide in both languages, and the
  #   guide links back.
  test "docs provide an own-rules guide for the Risk page in English and German (#943)" do
    en = DocsHandbook.read!("docs/guides/own-rules.md")
    de = DocsHandbook.read!("docs/de/guides/own-rules.md")
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    en_product = DocsHandbook.read!("docs/product-documentation.md")
    de_product = DocsHandbook.read!("docs/de/product-documentation.md")

    for page <- [en, de] do
      assert page =~ ~r/\A---\nlayout: docs\n/
      assert page =~ "lang_en: /guides/own-rules.html"
      assert page =~ "lang_de: /de/guides/own-rules.html"
      assert page =~ "/decisions/0049-policy-rules-as-first-class-objects.html"
      refute page =~ ~r/\]\([^)\n]+\.md(?:#[^)\n]+)?\)/
    end

    assert en =~ "lang: en"
    assert de =~ "lang: de"
    assert en =~ "/integration/api-and-mcp.html#policy-rules-adr-0049"
    assert de =~ "/de/integration/api-and-mcp.html#eigene-regeln-adr-0049"

    assert navigation =~
             "    - title: Buckets and views\n      url: /guides/buckets-and-views.html\n" <>
               "    - title: Own rules\n      url: /guides/own-rules.html\n"

    en_normalized = String.replace(en, ~r/\s+/, " ")
    de_normalized = String.replace(de, ~r/\s+/, " ")

    labels = [
      "Own rules",
      "New rule",
      "Measure",
      "Subject",
      "Plan of the classification",
      "Window",
      "Kind",
      "Severity",
      "In force from",
      "Weight",
      "Drift",
      "Concentration (HHI)",
      "Volatility",
      "Maximum drawdown",
      "Whole basis",
      "Cap",
      "Floor",
      "Band",
      "Warning",
      "Hard",
      "Line",
      "breached",
      "undetermined",
      "met",
      "Save rule",
      "Save new version",
      "Save name",
      "Retire rule",
      "Delete rule",
      "Scheduled rules",
      "Versions",
      "Agent",
      "Operator",
      "Cannot delete"
    ]

    for label <- labels do
      german =
        Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
          Gettext.gettext(PortfolixirWeb.Gettext, label)
        end)

      assert en_normalized =~ "**#{label}**", "EN guide lacks **#{label}**"
      assert de_normalized =~ "**#{german}**", "DE guide lacks **#{german}** (#{label})"
    end

    for {page, fragments} <- [
          {en_normalized,
           [
             "strictly above",
             "strictly below",
             "a new version",
             "creates no version",
             "never counted as met",
             "links to Risk in the view the rule applies in",
             "ends its words with “· Agent”"
           ]},
          {de_normalized,
           [
             "echt darüber",
             "echt darunter",
             "eine neue Version",
             "entsteht keine Version",
             "nie als eingehalten gezählt",
             "führt auf „Risiko“ in der Ansicht, in der die Regel gilt",
             "endet ihre Wortzeile mit „· Agent“"
           ]}
        ] do
      for fragment <- fragments do
        assert page =~ fragment, fragment
      end
    end

    assert en_product =~ "guides/own-rules.html"
    assert de_product =~ "guides/own-rules.html"
    assert en =~ "/handbook/risk.html#risk-concentration-and-movement"
    assert de =~ "/de/handbook/risk.html#risiko-konzentration-und-schwankung"
  end

  # User story (the ADR-0015 amendment of 2026-10-07, #1108, #1107):
  # As an operator who trades a foreign security through an account in
  # another currency, and the agent that reads the reports for me,
  # I want the handbook and the API reference, in English and German, to say
  # which currency a booking's fees and taxes are read in and at which rate
  # each report converts them,
  # so that a closed trade, the Costs facet and the income report can be
  # checked against the cash the broker moved.
  #
  # Acceptance criteria:
  # - The handbook's Trades facet states that a trade across currencies is
  #   in one currency, its fees converted at the trade's own rate and never
  #   at the hub rate, with identity 1's figures; the Trades tab's rules say
  #   so too; Costs reads each cost in its cash account's currency and names
  #   an unconvertible one by it; Income reads a payment in the currency of
  #   the account it was credited to.
  # - The API reference names computation_basis.fees_and_taxes on the trades
  #   and realized-gains reads, computation_basis.currency on the Costs read,
  #   and the income read's currency rule.
  # - It names the closed trade whose lots are booked in another currency
  #   than its sell (closing act, BCH-1), since #1198 (Sprint 21 α3, the
  #   ADR-0015 amendment of 2026-10-09) as decided: the trade is in its
  #   sell's currency, each lot through its own legs, and a lot without one
  #   makes it unavailable, named apart in excluded; the handbook says so in
  #   both languages, and the refusal of a third currency (#1199).
  test "the docs state the currency a booking's fees and taxes are read in, in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "**A trade across currencies is in one currency**",
             "at the trade's own rate",
             "never at the day's hub rate",
             "cost 1,007.50 USD, bring 1,196.25 USD and realise 188.75 USD",
             "151.00 EUR, the 957.00 EUR received less the 806.00 EUR paid",
             "in the trade's currency, a trade across currencies converting them at its own rate",
             "Each fee and tax is read in the currency of the cash account it was charged to",
             "an unconvertible cost is named by that currency",
             "A payment is read in the currency of the account it was credited to",
             "**A closed trade is in its sale's currency, whatever booked its lots**",
             "realise 188.75 USD — 151.00 EUR, the cash the two bookings moved",
             "its trade is **not convertible**",
             "apart from a sale with no rate on its close date",
             "is refused (issue #1199)"
           ]},
          {"docs/de/product-documentation.md",
           [
             "**Ein Trade über Währungen hinweg steht in einer Währung**",
             "zum eigenen Kurs des Trades",
             "nie zum Hub-Kurs des Tages",
             "kosten 1.007,50 USD, bringen 1.196,25 USD und realisieren 188,75 USD",
             "151,00 EUR, die erhaltenen 957,00 EUR abzüglich der gezahlten 806,00 EUR",
             "in der Währung des Trades, bei einem Trade über Währungen hinweg zu seinem eigenen Kurs umgerechnet",
             "Jede Gebühr und jede Steuer wird in der Währung des Verrechnungskontos gelesen, dem sie belastet wurde",
             "unkonvertierbare Kosten werden nach dieser Währung benannt",
             "Eine Zahlung wird in der Währung des Kontos gelesen, dem sie gutgeschrieben wurde",
             "**Ein geschlossener Trade steht in der Währung seines Verkaufs, gleich wie seine Lots gebucht wurden**",
             "realisieren 188,75 USD — 151,00 EUR, das Geld, das die beiden Buchungen bewegt haben",
             "sein Trade steht **ohne Umrechnung**",
             "getrennt von einem Verkauf ohne Kurs an seinem Schlussdatum",
             "wird abgelehnt (Issue #1199)"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`computation_basis.fees_and_taxes`",
             "at its own stored `settlement_fx_rate` (fee ÷ rate, account units per one security unit)",
             "`computation_basis.currency`",
             "named by the cash account's currency",
             "read in its cash account's currency",
             "a closed trade is in its sell's `currency_code` whatever booked its lots",
             "through its own stored legs, never a rate looked up",
             "`unavailable_reason` `\"missing_settlement_leg\"`",
             "whose `by_reason` tells `missing_settlement_leg` from `no_rate`",
             "answers 422 on `currency_code`, naming both (issue #1199)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`computation_basis.fees_and_taxes`",
             "zu seinem eigenen gespeicherten `settlement_fx_rate` (Gebühr ÷ Kurs, Kontoeinheiten je einer Wertpapiereinheit)",
             "`computation_basis.currency`",
             "nach der Währung des Verrechnungskontos benannt",
             "in der Währung ihres Verrechnungskontos gelesen",
             "steht ein geschlossener Trade im `currency_code` seines Verkaufs, gleich wie " <>
               "seine Lots gebucht wurden",
             "über seine eigenen gespeicherten Beine in diese Währung ein, nie über einen " <>
               "nachgeschlagenen Kurs",
             "`unavailable_reason` `\"missing_settlement_leg\"`",
             "dessen `by_reason` `missing_settlement_leg` von `no_rate`",
             "antwortet 422 auf `currency_code` und nennt beide (Issue #1199)"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (the ADR-0015 amendment of 2026-10-07, point 1, #1107):
  # As an operator who books a deposit in another currency than its account's,
  # and the agent that reads the report for me,
  # I want the handbook and the API reference, in English and German, to say
  # that a deposit or removal is read in its cash account's currency,
  # so that the Deposits & withdrawals figure can be checked against the cash
  # that arrived.
  test "the docs state the currency a deposit or removal is read in, in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           ["A flow is read in the currency of the cash account it was booked to"]},
          {"docs/de/product-documentation.md",
           [
             "Ein Fluss wird in der Währung des Verrechnungskontos gelesen, auf das er gebucht wurde"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "Each flow is read in its cash account's currency, never the booking's",
             "the cash the account was credited, and `computation_basis.currency` states the rule"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "Jeder Fluss wird in der Währung seines Verrechnungskontos gelesen, nie in der der Buchung",
             "`computation_basis.currency` nennt die Regel (Issue #1107)"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1142, Sprint 20 β B3, plan D-6):
  # As the agent that reads the API reference, and the operator who reads it
  # in German,
  # I want it to say which reads answer a return on no cost basis with null,
  # and where the rule is stated,
  # so that a null percentage is read as undefined, never as a missing 0.
  test "the API reference states the null return on a zero cost basis, in English and German" do
    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "reads `unrealized_pnl_pct` `null`, never `\"0\"`: a return on no cost is undefined",
             "`computation_basis.unrealized_pnl_pct` states the rule",
             "**`annualized_return_reason`** `no_cost_basis` when the trade's `basis` is `\"0\"`",
             "`realized_pnl_pct` `null`, never `\"0\"`: its `realized_pnl_abs`",
             "`computation_basis.realized_pnl_pct` and `computation_basis.unrealized_pnl_pct` state the rules",
             # #1142's last sibling: the decomposition's percentages, on a
             # holding and on an open lot.
             "a holding whose `base_cost` is `\"0\"` reads `price_return_pct`, `currency_return_pct` and `total_return_base_pct` `null`",
             "an open lot whose `base_cost` is `\"0\"` reads the decomposition's three percentages `null` too",
             "`computation_basis.decomposition_pct` states the rule"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "liest `unrealized_pnl_pct` `null`, nie `\"0\"`: Eine Rendite auf keine Kosten ist unbestimmt",
             "`computation_basis.unrealized_pnl_pct` der Antwort nennt die Regel",
             "**`annualized_return_reason`** `no_cost_basis`, wenn `basis` des Trades `\"0\"` ist",
             "`realized_pnl_pct` `null`, nie `\"0\"`: `realized_pnl_abs`",
             "`computation_basis.realized_pnl_pct` und `computation_basis.unrealized_pnl_pct` nennen die Regeln",
             "liest ein Bestand mit `base_cost` `\"0\"` `price_return_pct`, `currency_return_pct` und `total_return_base_pct` `null`",
             "liest ein offener Lot mit `base_cost` `\"0\"` die drei Prozentwerte der Zerlegung ebenfalls `null`",
             "`computation_basis.decomposition_pct` nennt die Regel"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1142, Sprint 20 β B3; board ux-design-2026-10-07/02-money-findings):
  # As an operator who booked bonus shares at 0 or received shares in a
  # spin-off,
  # I want the handbook, in English and German, to say why their percent is a
  # dash and what its reason reads,
  # so that the dash is understood as "no cost to measure against", not as a
  # missing figure.
  test "the handbook explains the dash on a return on no cost, in English and German" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "**A trade on no cost has no return** (issue #1142)",
             "the reason \"No return: no cost basis\" as its tooltip",
             "reads \"— no cost basis\" where the percent stood",
             "Wealth's optional **P&L %** column for shares delivered in at no cost",
             "a holding with no price keeps the plain dash"
           ]},
          {"docs/de/product-documentation.md",
           [
             "**Ein Trade ohne Kosten hat keine Rendite** (Issue #1142)",
             "Grund „Keine Rendite: keine Kostenbasis“ als Tooltip",
             "„— keine Kostenbasis“, wo die Prozentzahl stand",
             "die optionale Spalte **G&V %** im Vermögen für Stücke, die ohne Kosten eingeliefert wurden",
             "ein Bestand ohne Kurs behält den einfachen Strich"
           ]}
        ] do
      doc = path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  # User story (#1159):
  # As the agent reading back a security merge it applied,
  # I want the reference to say when the record holds an ISIN choice and its
  # date,
  # so that a null there reads as "no choice was needed", and a choice in an
  # older record is not taken for a decision the merge made.
  #
  # Acceptance criteria:
  # - The EN and DE API pages say the merge record's identity_choice and
  #   isin_changed_on are recorded only where the merge made that choice,
  #   null otherwise whatever the request sent, and that a record written by
  #   an earlier version may hold them as sent.
  test "the API pages say a merge record holds an ISIN choice only where one was made" do
    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "`identity_choice` and `isin_changed_on` only where the merge made that choice, both securities carrying an ISIN, and `null` otherwise, whatever the request sent",
             "a security merge's `identity_choice` and `isin_changed_on` only where it made that choice (a record written by an earlier version may hold them as sent)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`identity_choice` und `isin_changed_on` nur, wo die Zusammenführung diese Wahl getroffen hat, weil beide Wertpapiere eine ISIN trugen, sonst `null`, was die Anfrage auch schickte",
             "bei einer Wertpapier-Zusammenführung `identity_choice` und `isin_changed_on` nur, wo sie diese Wahl getroffen hat (ein Protokoll einer früheren Version kann sie tragen, wie sie geschickt wurden)"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (#972; the Sprint 20 plan's D-4):
  # As the maintainer reading ADR-0050 after the Sprint 16 build,
  # I want the record to name the three refusals the build added and to say
  # what the depot merge does with a split's rounding,
  # so that the decision and the code agree, and no reader trusts a bound
  # per split that splits which compound do not keep.
  #
  # Acceptance criteria:
  # - A dated amendment (2026-10-08) keeps `legacy_hashed_anchor`,
  #   `legacy_hashed_split` and `unstorable_anchor` as refusals by name, each
  #   with its reason, and names the alternatives it does not take.
  # - It corrects §7's compound-split sentence: the build lists the difference
  #   between the combined and the separate positions per position and split
  #   date, and enforces no bound per split; §7 points at the correction.
  # - The status header names the amendment.
  test "ADR-0050 records the three refusals and corrects the split rounding bound" do
    adr =
      "docs/decisions/0050-lifecycle-merges-under-a-reimport-contract.md"
      |> DocsHandbook.read!()
      |> String.replace(~r/\s+/, " ")

    [header] = Regex.run(~r/- \*\*Amended:\*\* 2026-10-08:[^*]*/, adr)
    assert header =~ "#972"

    [amendment] = Regex.run(~r/## Amendment \(2026-10-08\).*?(?=## References)/s, adr)

    for code <- ~w(legacy_hashed_anchor legacy_hashed_split unstorable_anchor),
        do: assert(amendment =~ "`#{code}`", code)

    assert amendment =~ "are kept as refusals by name"
    assert amendment =~ "lists the difference between the combined and the separate positions"
    assert amendment =~ "enforces no bound per split"

    [section7] = Regex.run(~r/### 7\. Cash-account and depot merge.*?(?=### 8\.)/s, adr)
    assert section7 =~ "*(Corrected by the amendment of 2026-10-08:"
  end

  # User story (#1159's rule on the collapse choice; the Sprint 20 plan's
  # D-14):
  # As the agent reading back a merge it applied,
  # I want the reference to say when a merge record holds the collapse
  # choice,
  # so that a null there reads as "there was nothing to choose", and a
  # choice in an older record is not taken for one the merge made.
  #
  # Acceptance criteria:
  # - The EN and DE API pages say the three merge records hold
  #   collapse_key_equal only where the preview listed key-equal pairs,
  #   null otherwise, and the merges list says so beside the ISIN choice.
  test "the API pages say a merge record holds the collapse choice only where it had one" do
    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "the names appended, the choice, `null` where the preview listed no `key_equal_pairs` —",
             "the rounding differences and the choice, `null` where the preview listed no `key_equal_pairs`)",
             "and the choices — `collapse_key_equal` only where the preview listed `key_equal_pairs`, `identity_choice`",
             "operator's choices as given — `collapse_key_equal` only where the merge had key-equal pairs, a security merge's"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "die angehängten Namen, die Wahl, `null`, wo die Vorschau keine `key_equal_pairs` nannte —",
             "die Rundungsdifferenzen und die Wahl, `null`, wo die Vorschau keine `key_equal_pairs` nannte)",
             "und die Wahlen — `collapse_key_equal` nur, wo die Vorschau `key_equal_pairs` nannte, `identity_choice`",
             "Wahl des Operators, wie gegeben — `collapse_key_equal` nur, wo die Zusammenführung gleiche Buchungspaare hatte, bei einer Wertpapier-Zusammenführung"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (#972; ADR-0050's amendment of 2026-10-08):
  # As the agent or maintainer reading what a depot or security merge does
  # with a split's rounding,
  # I want the API pages, the MCP description and the merge modules to say
  # what ADR-0050 now says,
  # so that nobody trusts a bound of one unit per split that splits which
  # compound do not keep.
  #
  # Acceptance criteria:
  # - The EN and DE API pages, securities_accounts.merge_preview's
  #   description and the moduledocs of DepotMerge and SecurityMerge no
  #   longer bound the difference by a unit of the volume scale per split.
  # - Each says the difference is listed per position and split date and
  #   held to no bound per split.
  test "the merge references list the split rounding with no bound per split" do
    for {path, stale, fragment} <- [
          {"docs/integration/api-and-mcp.md", "by a unit of the volume scale",
           "`rounding_differences` lists, per position and split date, each split of an affected security where the combined position rounded once differs, at the end of the split's day, from the two positions rounded apart, with both quantities and their difference — expected and never a refusal, and held to no bound per split: where splits compound, a difference one split leaves is scaled by the next (ADR-0050, amendment of 2026-10-08);"},
          {"docs/de/integration/api-and-mcp.md",
           "um eine Einheit der Stückzahl-Genauigkeit je Split",
           "`rounding_differences` nennt je Position und Split-Datum jeden Split eines betroffenen Wertpapiers, bei dem die gemeinsam einmal gerundete Position am Ende des Split-Tags von den zwei getrennt gerundeten abweicht, mit beiden Stückzahlen und ihrer Differenz — erwartet und nie eine Ablehnung, und an keine Schranke je Split gebunden: Wo Splits aufeinander aufbauen, skaliert der nächste die Differenz, die einer hinterlässt (ADR-0050, Ergänzung vom 2026-10-08);"},
          {"mcp-server/src/tools.ts", "by a unit of the",
           ~S|rounding_differences (per " + "position and split date, the combined position rounded once less the two rounded apart — expected, " + "never a refusal, no bound per split)|},
          {"lib/portfolixir/lifecycle/depot_merge.ex", "by a unit of the",
           "the preview lists that difference per position and split date (`rounding_differences`) and no bound per split is enforced, since splits that compound scale an earlier difference (ADR-0050, amendment of 2026-10-08)"},
          {"lib/portfolixir/lifecycle/security_merge.ex", "by a unit per",
           "the difference listed in the preview per position and split date (`rounding_differences`) and held to no bound per split, since splits that compound scale an earlier difference (ADR-0050, amendment of 2026-10-08)"}
        ] do
      text = normalized_text(path)
      refute text =~ stale, "#{path} still bounds the difference: #{stale}"
      assert text =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (#1127; the Sprint 20 plan's D-4):
  # As the operator reading why a bond named with its issuer's legal form
  # is classed as it is,
  # I want ADR-0012 and the handbook to name the bond words, the words that
  # are not, and that a class stored before stays,
  # so that I know which bonds I still class by hand.
  #
  # Acceptance criteria:
  # - ADR-0012 carries a dated note (2026-10-08) naming the bond step, its
  #   place in the pipeline, the words left out and "new securities only";
  #   its status names the note.
  # - The handbook (EN, DE) lists the bond rule as rule 6, before equity,
  #   and says a bond created before #1127 keeps its stored class.
  test "ADR-0012 and the handbook name the bond words of the inference" do
    adr =
      normalized_text("docs/decisions/0012-asset-class-inference-at-read-time.md")

    assert adr =~ "the note of 2026-10-08 adds the bond step (#1127)"
    [note] = Regex.run(~r/> \*\*Note 2026-10-08 \(#1127.*?(?=## Consequences)/s, adr)
    assert note =~ "derivative leaf class → bond → equity_or_nil"
    assert note =~ "Not \"Bond\", which company names"
    assert note =~ "It reaches new securities only"

    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "6. **bond** (#1127) — the name says it is a bond: Anleihe, Schuldverschreibung or Pfandbrief",
             "7. **equity** — the name carries",
             "and so is one with a bond word created before issue #1127, whose stored class is kept"
           ]},
          {"docs/de/product-documentation.md",
           [
             "6. **bond** (#1127) — der Name sagt, dass es eine Anleihe ist: Anleihe, Schuldverschreibung oder Pfandbrief",
             "7. **equity** — der Name trägt",
             "ebenso eine mit Anleihe-Wort, die vor Issue #1127 angelegt wurde und ihre gespeicherte Klasse behält"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end
  end

  # User story (security review 2026-10-12, K19):
  # As an agent recording provenance or paging the catalog from the API
  # reference,
  # I want the reference to say what the API does with the research log's
  # provenance fields, the event writes' reserved keys and the list bounds,
  # in both languages,
  # so that I never believe a marker I sent was stored, or send a limit the
  # API refuses.
  #
  # Acceptance criteria:
  # - Both languages say a research-log entry's author is derived from the
  #   credential and machine_generated is reserved, both ignored in a body.
  # - The German events section names the path's security_id, the reserved
  #   machine_generated, the fixed security and the bounds the English one
  #   names (limit default 1000, max 10000; stale default 90 days).
  # - The English securities list names limit a positive integer, default
  #   5000, max 20000, and offset non-negative.
  test "the API reference states the research log's provenance, the event keys and the list bounds" do
    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "`author` (`operator` or `agent`) is derived from the credential that writes the entry",
             "`machine_generated` is reserved for a local-model path that does not exist yet",
             "both are ignored in a body, so a body can claim neither",
             "(`limit` a positive integer, default 5000, max 20000; `offset` non-negative)"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`author` (`operator` oder `agent`) wird aus dem Zugang abgeleitet, der den Eintrag schreibt",
             "`machine_generated` ist einem Pfad mit lokalem Modell vorbehalten, den es noch nicht gibt",
             "beide werden in einem Body ignoriert, ein Body kann also keines von beiden beanspruchen",
             "die nächsten zuerst, mit `limit` (Standard 1000, max. 10000)",
             "älter als `N` Tage (Standard 90) ist",
             "`security_id` kommt aus dem Pfad, nie aus dem Body; `machine_generated` ist reserviert und wird im Body ignoriert",
             "Das Wertpapier, zu dem ein Termin gehört, lässt sich nicht ändern"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end

    refute normalized_text("docs/integration/api-and-mcp.md") =~
             "for pagination (both non-negative integers)"
  end

  # User story (Sprint 25 X1, #894; plan D-4):
  # As the operator's agent, or its author reading the API reference,
  # I want the three cascading deletes' dry run described where the deletes
  # are, in English and German,
  # so that I know it deletes nothing, what it answers and that a refusal
  # reads the same.
  #
  # Acceptance criteria:
  # - Both references name dry_run=true on the three DELETE routes, the
  #   rollback, the would_remove answer with its kinds, the same refusal and
  #   the 422 on a value that is not a boolean, an empty one included, and
  #   on any other parameter, naming it, and the REPEATABLE READ snapshot
  #   with its 409 concurrent_change (the Sprint 25 closing act).
  # - Both name dry_run true on each of the three MCP delete tools.
  test "the API reference documents the cascading deletes' dry run in English and German" do
    shared = [
      ~s({"data": {"dry_run": true, "would_remove": {"categories": {"count": 2, "ids": [12, 13]}),
      "`view_include_buckets`",
      "`depot_snapshots`",
      ~s(`{"errors": {"dry_run": ["is invalid"]}}`),
      # The closing act: a misspelled key answers 422 naming it.
      ~s(`{"errors": {"dryRun": ["is unknown: this delete takes only dry_run"]}}`),
      "`REPEATABLE READ`",
      ~s({"errors": {"code": "concurrent_change", "detail": "..."}})
    ]

    for {path, fragments} <- [
          {"docs/integration/api-and-mcp.md",
           [
             "`?dry_run=true` on the three cascading deletes",
             "runs in a transaction that always rolls back",
             "with the same status and body",
             "`dry_run: true` deletes nothing",
             "Absent or `false` is the delete itself; any other value, an empty `dry_run=` included"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`?dry_run=true` an den drei kaskadierenden Löschungen",
             "in einer Transaktion, die immer zurückgerollt wird",
             "mit demselben Status und Body",
             "`dry_run: true` löscht nichts",
             "Fehlt der Wert oder ist er `false`, ist es die Löschung selbst; jeder andere Wert, auch ein leeres `dry_run=`"
           ]}
        ] do
      doc = normalized_text(path)

      for fragment <- shared ++ fragments do
        assert doc =~ fragment, "#{path}: #{fragment}"
      end

      assert length(String.split(doc, "`dry_run: true` ")) == 4,
             "#{path}: each of the three delete tools names dry_run"
    end
  end

  # --- Sprint 35 D1 begin ---
  # User story (Sprint 35 D1; plan row D1, D-6):
  # As the operator reading the handbook, and the agent reading the API
  # reference,
  # I want what the sprint's previews, the import table and the new write
  # rules show described where they are, in English and German,
  # so that the docs say what the screens and the payloads say.
  #
  # Acceptance criteria:
  # - The handbooks say that the merge previews read every depot of the
  #   portfolio and count a booking from its date, what the import
  #   preview's table and account line show (its states included), that
  #   Discard waits for a running import, that the history's summary leaves
  #   a transfer across two currencies out of its sums, what the chart's
  #   cost-basis line draws, where Wealth's table starts, the refused move
  #   onto a group node and the set asset_class_outside_set.
  # - The API references name the depot and cash merge previews' changed
  #   figures and fields, the stated-cash rule's scope on PATCH and on the
  #   cash_mismatch check, and the data_quality value
  #   asset_class_outside_set with its note and remedy.
  test "the handbook and the API reference say what Sprint 35 changed, in English and German (S35 D1)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "*Asset class outside the set* (issue #1494)",
             "Not moved: “Leverage products” groups asset classes and is none itself. " <>
               "Pick one of its classes: Warrant, Knock-out product, Factor certificate.",
             "one held security whose stored asset class is none of the classes — the " <>
               "allocation by asset class files it under no class",
             "shares transferred in from a third depot carry the cost they had there",
             "a booking dated after today is not in the figure until its date",
             "changes the position by -6 shares, not -3",
             "**What the confirm books**",
             "one row per kind and currency",
             "never added across currencies",
             "*Balance moves by +1,499,195.00 EUR*",
             "the privacy mode hides every amount",
             "**Discard** is disabled while a confirmed import runs",
             "*1 transfer across two currencies not summed*",
             "the average cost the security's **Holdings** tab states",
             "starts at the *Opening value* card's figure",
             "booked in one currency — the trade's, its cash account's and its security's"
           ]},
          {"docs/de/product-documentation.md",
           [
             "*Anlageklasse außerhalb der Liste* (Issue #1494)",
             "Nicht verschoben: „Hebelprodukte“ fasst Anlageklassen zusammen und ist selbst " <>
               "keine. Eine ihrer Klassen wählen: Optionsschein, Knock-out-Produkt, " <>
               "Faktor-Zertifikat.",
             "ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine der Klassen " <>
               "ist — die Aufteilung nach Anlageklasse ordnet es keiner Klasse zu",
             "Anteile, die aus einem dritten Depot umgebucht wurden, tragen den Einstand, " <>
               "den sie dort hatten",
             "eine Buchung mit Datum nach heute steht erst ab ihrem Datum in der Zahl",
             "ändert die Position um -6 Stück, nicht um -3",
             "**Was die Bestätigung bucht**",
             "eine Zeile je Art und Währung",
             "nie über Währungen hinweg addiert",
             "*Saldo bewegt sich um +1.499.195,00 EUR*",
             "verbirgt der Privatsphäre-Modus jeden Betrag",
             "**Verwerfen** ist deaktiviert, solange ein bestätigter Import läuft",
             "*1 Umbuchung über zwei Währungen nicht summiert*",
             "die Durchschnittskosten, die der Reiter **Bestände** des Wertpapiers nennt",
             "die erste Zeile beginnt also beim Betrag der Karte *Anfangswert*",
             "in einer Währung gebucht ist — der des Trades, seines Verrechnungskontos und " <>
               "seines Wertpapiers"
           ]},
          {"docs/integration/api-and-mcp.md",
           [
             "`asset_class_outside_set` — issue #1494",
             "the envelope adds `note` and `remedy`",
             "every booking of the security in the portfolio, in every depot",
             "a third depot's booking of an affected security",
             "`quantity_change` is what `GET /api/v1/portfolios/:id/holdings` moves by",
             "`boundary_removed` — a collapsed buy, sell or cash transfer with exactly one " <>
               "leg in the view `view_id`",
             "every `removed` and `boundary_removed` entry first, then every `absorbed` one",
             "a `settlement_amount` exempts only a cross-currency trade"
           ]},
          {"docs/de/integration/api-and-mcp.md",
           [
             "`asset_class_outside_set` — Issue #1494",
             "ergänzt der Umschlag `note` und `remedy`",
             "jede Buchung des Wertpapiers im Portfolio, in jedem Depot",
             "eine Buchung eines dritten Depots an einem betroffenen Wertpapier",
             "`quantity_change`, um wie viel sich `GET /api/v1/portfolios/:id/holdings` " <>
               "bewegt",
             "`boundary_removed` — ein entfernter Kauf, Verkauf oder eine entfernte " <>
               "Umbuchung mit genau einem Bein in der Sicht `view_id`",
             "jeder Eintrag `removed` und `boundary_removed` zuerst, dann jeder `absorbed`",
             "nimmt ein `settlement_amount` nur einen Trade über Währungen hinweg aus"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end
  end

  # --- Sprint 35 D1 end ---

  # --- Sprint 40 D1 begin ---

  # User story (Sprint 40 D1; the plan's D-6, "What a reader sees move"):
  # As the operator reading the handbook, and the designer reading
  # DESIGN.md,
  # I want each figure Sprint 40 moved described where its screen is, in
  # English and German, and the security page's and the performance
  # section's new anatomy in DESIGN.md,
  # so that the docs say what the screens print.
  #
  # Acceptance criteria:
  # - The handbooks say that a security without a close after the window's
  #   start shows no 1M or 1Y return and sorts last; that the moving
  #   averages are drawn on every range from the whole stored history, a
  #   pill disabled with its reason where too few closes are stored; that a
  #   security's total is the same on both tabs and names a depot it leaves
  #   out; what the benchmark's column and tooltip state; and that Wealth
  #   falls back to Everything once its view is deleted.
  # - DESIGN.md carries the „Bestände“ tab's row without a cost, its note
  #   and the footer's percent, the Overview tile's partial form, the
  #   performance table's cell and tooltip of board 01 A, and the disabled
  #   average pill.
  test "the handbooks and DESIGN.md describe what Sprint 40 moved, in English and German (S40 D1)" do
    for {path, fragments} <- [
          {"docs/product-documentation.md",
           [
             "a security whose newest close is older shows \"—\" there",
             "sorts it last in either direction",
             "computed over the security's whole stored history",
             "\"Not drawn: 200 closes needed, 120 closes stored.\"",
             "the same total on both tabs",
             "\"1 of 2 depots, without Depot South\"",
             "a security has one price for all its depots",
             "the benchmark's return over that row's slice",
             "\"from 2026-11-28\"",
             "\"since 2026-11-28\"",
             "\"The selected view no longer exists — showing Everything.\""
           ]},
          {"docs/de/product-documentation.md",
           [
             "ein Wertpapier, dessen neuester Schlusskurs älter ist, zeigt dort „—“",
             "steht es in beiden Richtungen zuletzt",
             "über die ganze gespeicherte Historie berechnet",
             "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“",
             "auf beiden Reitern dieselbe Summe",
             "„1 von 2 Depots, ohne Depot Süd“",
             "ein Wertpapier hat einen Preis für alle seine Depots",
             "die Rendite der Benchmark über den Abschnitt dieser Zeile",
             "„ab 28.11.2026“",
             "„seit 28.11.2026“",
             "„Die gewählte Ansicht existiert nicht mehr — es wird Alles angezeigt.“"
           ]},
          {"_bmad-output/planning-artifacts/design-language/DESIGN.md",
           [
             "`data-role=\"holdings-no-cost\"`",
             "„1 Position fehlt im unrealisierten Ergebnis — für sie ist kein Einstand " <>
               "in USD herleitbar: Depot Süd.“",
             "`data-role=\"holdings-total-pct\"`",
             "„1 von 2 Depots, ohne Depot Süd“",
             "„Depot A, Depot B, Depot C und 2 weitere“",
             "No depot sub-line stands under „Wert“",
             "`.perf-cell-since`",
             "„seit 28.11.2026“",
             "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“"
           ]}
        ],
        fragment <- fragments do
      assert normalized_text(path) =~ fragment, "#{path}: #{fragment}"
    end
  end

  # --- Sprint 40 D1 end ---

  # User story (Sprint 36 R1, found while cutting the handbook):
  # As a reader of the docs site,
  # I want a placeholder such as <date> or <name> shown as the words it is,
  # so that a sentence keeps its words and the rest of the page is not shown
  # as raw Markdown.
  #
  # Acceptance criteria:
  # - Outside code, no docs page writes a bare <word> that is not one of the
  #   HTML elements the pages use: kramdown reads it as an element, drops it
  #   from the sentence, and one at the start of a line opens an HTML block
  #   that swallows the rest of the page. A placeholder is written \<date>.
  # - That holds inside a code span too when the span wraps and its next
  #   line starts with the placeholder: the line opens an HTML block before
  #   the span is read (the reference page for connecting an agent lost its
  #   last two sections to `Bearer\n<PORTFOLIXIR_MCP_TOKEN>`).
  # - The rule refuses the cases that broke the handbook and that page (attack
  #   cases).
  test "no docs page writes a placeholder kramdown reads as an HTML element" do
    offenders =
      for path <- Path.wildcard("docs/**/*.md"),
          text = File.read!(path),
          placeholder <- bare_placeholders(text) ++ line_start_placeholders(text) do
        "#{path}: #{placeholder}"
      end

    assert offenders == [], """
    these placeholders are read as HTML elements, so the rendered page drops
    them (and one at the start of a line hides the rest of the page); write
    them as \\<word>:

    #{Enum.join(offenders, "\n")}
    """

    assert bare_placeholders("why: *Of that, the set balance of\n<date> absorbs it.*") ==
             ["<date>"]

    assert bare_placeholders("a `GET /dashboards/<id>` and \\<date> and <details markdown=\"1\">") ==
             []

    assert line_start_placeholders("the header `Authorization: Bearer\n<TOKEN>`, then") ==
             ["<TOKEN>"]

    assert line_start_placeholders("```\n<id>\n```\n<details markdown=\"1\">") == []
  end

  # User story (Sprint 36 F1, found while folding the look-up pages):
  # As a reader of an English page,
  # I want what a picture's caption says about it to be true,
  # so that I can trust the caption beside the screen I see.
  #
  # Acceptance criteria:
  # - A picture comes in the page's language (F1), so no English caption
  #   says it shows the German interface.
  test "no English caption says its picture shows the German interface" do
    offenders =
      for path <- Path.wildcard("docs/**/*.md"),
          not String.starts_with?(path, "docs/de/"),
          text = path |> File.read!() |> String.replace(~r/\s+/, " "),
          text =~ ~r/in the German interface/i do
        path
      end

    assert offenders == [],
           "these pages call their English pictures German: #{inspect(offenders)}"
  end

  # User story (Sprint 36 W1):
  # As the next agent or contributor who documents a change,
  # I want one page that says who reads which part of the documentation,
  # what a page looks like, how pictures are made and where a new rule goes,
  # and the story workflow to send me there,
  # so that the site keeps the shape this sprint gave it.
  #
  # Acceptance criteria:
  # - docs/development/writing-docs.md exists with the docs layout and both
  #   navigations list it under the contributors' area.
  # - It names the readers of each part (a person: the start page, the
  #   features, the guides and a look-up page's first two parts; the agent
  #   and the reviewer: "How it is calculated" and the API reference), the
  #   two kinds of page and the look-up page's three parts, the guide's steps
  #   and labels, the picture rule (synthetic demo data, four variants, 256
  #   colours, the include), and that a story writes a new rule under "How
  #   it is calculated" of its screen's page.
  # - The story workflow's documentation step links it.
  test "a page says how the documentation is written, and the story workflow points to it" do
    page = DocsHandbook.read!("docs/development/writing-docs.md")
    assert page =~ ~r/\A---\nlayout: docs\n/

    for nav <- ["docs/_data/navigation.yml", "docs/_data/navigation_de.yml"] do
      assert DocsHandbook.read!(nav) =~ "url: /development/writing-docs.html", nav
    end

    flat = String.replace(page, ~r/\s+/, " ")

    for fragment <- [
          "## Who reads which part",
          "What you see here",
          "What you can do",
          "How it is calculated",
          "So wird gerechnet",
          "the agent and a reviewer",
          "`kind: guide`",
          "`kind: lookup`",
          "`{: .doc-steps}`",
          "docs_guides_test.exs",
          "docs_lookup_pages_test.exs",
          "synthetic demo dataset",
          "`<name>.<lang>.<theme>.png`",
          "256 colours",
          "include screenshot.html",
          "## Where a story writes what it changes",
          "writes the new rule under \"How it is calculated\" of that screen's look-up page"
        ] do
      assert flat =~ fragment, fragment
    end

    workflow = DocsHandbook.read!("docs/development/story-workflow.md")

    assert workflow =~
             ~r/7\. User documentation reviewed and updated when visible behavior changed[^\n]*\n?[^\n]*\(writing-docs\.html\)/
  end

  # The start pages (Sprint 36 S5) are written in HTML: their hero is a
  # section, each feature group an article with an h3.
  @docs_html_elements ~w(a article br code details div em figcaption figure h1 h2 h3 img
                         kbd li ol p picture script section source span strong sub summary
                         sup table tbody td th thead tr ul)

  # A line outside fenced code that starts with a tag of no element the pages
  # use, wherever it stands: kramdown opens an HTML block there.
  defp line_start_placeholders(markdown) do
    ~r/^ {0,3}(<\/?([[:alpha:]][\w-]*)[^>\n]*>)/mu
    |> Regex.scan(String.replace(markdown, ~r/```.*?```/s, ""))
    |> Enum.reject(fn [_line, _tag, name] -> String.downcase(name) in @docs_html_elements end)
    |> Enum.map(fn [_line, tag, _name] -> tag end)
  end

  defp bare_placeholders(markdown) do
    prose =
      markdown
      |> String.replace(~r/```.*?```/s, "")
      |> String.replace(~r/(`+)(?:(?!\1).)+?\1/s, "")

    ~r/(?<!\\)<\/?([[:alpha:]][\w-]*)[^>\n]*>/u
    |> Regex.scan(prose)
    |> Enum.reject(fn [_tag, name] -> String.downcase(name) in @docs_html_elements end)
    |> Enum.map(fn [tag, _name] -> tag end)
  end
end
