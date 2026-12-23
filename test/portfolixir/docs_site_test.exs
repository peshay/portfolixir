defmodule Portfolixir.DocsSiteTest do
  # The documentation site around its sentences: one navigation per language
  # in board 01 A's order, the layout and the stylesheet that draw it, the
  # start and the features page, and what every page must be for the site to
  # show it. What the pages say about the app is in docs_test.exs and the
  # files it names.
  use ExUnit.Case, async: true

  alias Portfolixir.DocsHandbook

  @navigation_en "docs/_data/navigation.yml"
  @navigation_de "docs/_data/navigation_de.yml"

  # Board 01 A's areas, in its order.
  @groups_en [
    "Discover",
    "Get started",
    "Guides",
    "Look up",
    "Operate",
    "Agent and API",
    "Contribute"
  ]
  @groups_de [
    "Entdecken",
    "Loslegen",
    "Anleitungen",
    "Nachschlagen",
    "Betrieb",
    "Agent und API",
    "Mitwirken"
  ]

  # Board 01 A, column 3: a look-up page per screen, then the widget
  # catalogue.
  @guides ~w(targets widgets buckets-and-views own-rules)
  @look_up ~w(overview-and-dashboards wealth securities transactions accounts-and-depots
              classifications-and-targets tax risk predictions news imports exchange-rates
              interface audit-journal)

  # Board 02 A's six groups, in the start page's order, then what Portfolixir
  # is not: on the features page an h2 each, with the claims it makes.
  @features_groups %{
    "docs/features.md" => [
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
    "docs/de/features.md" => [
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

  # A German label may equal its English one only when it is the same word
  # in both languages.
  @same_words ["Start"]

  # The entries a document sends its reader to by name.
  @named %{
    "Start" => "/index.html",
    "Features" => "/features.html",
    "Buckets and views" => "/guides/buckets-and-views.html",
    "Own rules" => "/guides/own-rules.html",
    "Home deployment" => "/home-deployment.html",
    "API and MCP" => "/integration/api-and-mcp.html",
    "Sprint workflow" => "/development/sprint-workflow.html",
    "Story workflow" => "/development/story-workflow.html",
    "Writing the documentation" => "/development/writing-docs.html",
    "Development guide" => "/development/guide.html"
  }

  # Pages no navigation lists, each with its reason. The ADRs and the
  # development pages are English only and reached from „Mitwirken“ through
  # their index pages.
  @not_in_navigation %{
    "docs/product-documentation.md" =>
      "the old single handbook's address, kept so that a link to one of its anchors " <>
        "lands on the look-up page that holds the text now (Sprint 36 D-1, item 6)",
    "docs/de/product-documentation.md" =>
      "the German twin of the old handbook's address, kept for the same old links"
  }

  # User story (Sprint 36 S2):
  # As a reader of the documentation in English or in German,
  # I want one navigation in my language that lists every page of the site
  # in board 01's three ways in and its areas for operators, agents and
  # contributors,
  # so that no page is in no menu and the German site does not send me
  # through English menus.
  #
  # Acceptance criteria:
  # - docs/_data/navigation.yml (English) and docs/_data/navigation_de.yml
  #   (German) carry the seven areas in board 01 A's order, item for item
  #   the same pages: a German item points at the German page where one
  #   exists, else at the English one; an English item never points under
  #   /de/.
  # - Every page of a language (docs/**/*.md, the ADRs and the development
  #   pages aside, which are English only and reached from their index
  #   pages) is in its language's navigation, or registered with its reason.
  # - „Nachschlagen“ lists the fourteen look-up pages in board 01's order,
  #   then the widget catalogue.
  # - Every entry is a page of the site, and a #anchor in it a heading of
  #   that page. A look-up page's label is the page's own title, and the
  #   other pages carry the names the documents call them by.
  test "every page of a language is in its navigation, in the board's areas" do
    en = navigation(@navigation_en)
    de = navigation(@navigation_de)

    assert Enum.map(en, & &1["title"]) == @groups_en
    assert Enum.map(de, & &1["title"]) == @groups_de

    for {en_group, de_group} <- Enum.zip(en, de) do
      assert length(en_group["items"]) == length(de_group["items"]),
             "#{en_group["title"]} and #{de_group["title"]} list different pages"

      for {en_item, de_item} <- Enum.zip(en_group["items"], de_group["items"]) do
        assert de_item["url"] == german_twin(en_item["url"]),
               "#{de_item["title"]}: #{de_item["url"]} is not the German twin of #{en_item["url"]}"
      end
    end

    for {path, items} <- [{@navigation_en, items(en)}, {@navigation_de, items(de)}],
        item <- items do
      assert_link_resolves(path, item["url"])
      page = DocsHandbook.read!(source_of(item["url"]), ".")

      if page =~ ~r/^kind: lookup$/m do
        assert page =~ ~r/^title: #{item["title"]}$/m,
               "#{path}: #{item["title"]} is not what #{item["url"]} calls itself"
      end
    end

    titles = Map.new(items(en), &{&1["title"], &1["url"]})

    assert Map.take(titles, Map.keys(@named)) == @named

    refute Enum.any?(items(en), &String.starts_with?(&1["url"], "/de/")),
           "the English navigation points at a German page"

    for {lang, nav, path} <- [{:en, en, @navigation_en}, {:de, de, @navigation_de}] do
      listed = nav |> items() |> Enum.map(&source_of(&1["url"])) |> MapSet.new()

      missing =
        for page <- pages(lang),
            not Map.has_key?(@not_in_navigation, page),
            not MapSet.member?(listed, page),
            do: page

      assert missing == [], "#{path} does not list: #{Enum.join(missing, ", ")}"
    end

    assert urls(Enum.at(en, 2)) == Enum.map(@guides, &"/guides/#{&1}.html")

    assert urls(Enum.at(en, 3)) ==
             Enum.map(@look_up, &"/handbook/#{&1}.html") ++ ["/guides/widgets.html"]

    for {page, reason} <- @not_in_navigation do
      assert File.exists?(page), "a registered page no longer exists: #{page}"
      assert String.length(reason) > 40
    end
  end

  # User story (Sprint 36 S2):
  # As a German reader,
  # I want every menu label in German,
  # so that the German site reads as one language (Sprint 36 D-1, item 3).
  #
  # Acceptance criteria:
  # - Every German group and item label differs from its English twin,
  #   unless it is listed as a word both languages share.
  # - The list of shared words names only words the navigation uses.
  test "every German label differs from its English one or is a shared word" do
    en = navigation(@navigation_en)
    de = navigation(@navigation_de)

    pairs =
      Enum.zip(en, de)
      |> Enum.flat_map(fn {en_group, de_group} ->
        [{en_group["title"], de_group["title"]}] ++
          Enum.zip(
            Enum.map(en_group["items"], & &1["title"]),
            Enum.map(de_group["items"], & &1["title"])
          )
      end)

    same =
      for {en_label, de_label} <- pairs,
          en_label == de_label,
          en_label not in @same_words,
          do: en_label

    assert same == [], "German labels left in English: #{Enum.join(same, ", ")}"

    used = for {label, label} <- pairs, do: label

    assert Enum.sort(@same_words) == Enum.sort(Enum.uniq(used)),
           "a shared word the navigation no longer uses"
  end

  # User story (Sprint 36 S2):
  # As a German reader,
  # I want the page around the text in German too -- the menu, its button,
  # the labels a screen reader reads, the footer,
  # so that nothing of the site's chrome stays English on a German page.
  #
  # Acceptance criteria:
  # - The layout picks the navigation by `page.lang`, for the sidebar and
  #   the phone's menu alike.
  # - Every word of the chrome comes from docs/_data/ui.yml, which has the
  #   same keys in English and German, each German text its own, and the
  #   layout or one of its includes uses every key.
  # - The layout carries no English chrome text of its own.
  test "the layout draws the navigation and its chrome in the page's language" do
    layout = File.read!("docs/_layouts/docs.html")
    ui = YamlElixir.read_from_file!("docs/_data/ui.yml")

    chrome =
      Enum.map_join(
        ["docs/_layouts/docs.html" | Path.wildcard("docs/_includes/*.html")],
        "\n",
        &File.read!/1
      )

    assert layout =~ "site.data.navigation_de"
    assert layout =~ "site.data.navigation"
    refute layout =~ "for group in site.data.navigation"
    assert length(Regex.scan(~r/for group in nav\b/, layout)) >= 2

    assert Map.keys(ui["en"]) |> Enum.sort() == Map.keys(ui["de"]) |> Enum.sort()

    for key <- Map.keys(ui["en"]) do
      refute ui["en"][key] == ui["de"][key] and ui["en"][key] not in @same_words,
             "ui.yml: #{key} is the same in both languages"

      assert chrome =~ ~r/ui\.#{key}\b/, "neither the layout nor an include uses ui.#{key}"
    end

    for english <- [
          ~s(aria-label="Documentation),
          "<summary>Documentation</summary>",
          "Portfolixir is local-first documentation",
          ~s(aria-label="Documentation language")
        ] do
      refute layout =~ english, "the layout carries English chrome: #{english}"
    end
  end

  # User story:
  # As a reader on a wide or a small screen, in a light or a dark theme,
  # I want the site in the app's own colours and logo, its parts laid out,
  # so that it reads as one product with the app.
  #
  # Acceptance criteria:
  # - The site's violet, teal and coral are the app's, in both themes.
  # - The layout loads the stylesheet, which lays out the shell, the sidebar,
  #   the phone's menu and the page, and shows the logo of the theme.
  # - The switcher offers both languages, keeps the choice made and follows
  #   the browser's language until there is one.
  test "the site wears the app's accents in both themes and offers both languages" do
    layout = File.read!("docs/_layouts/docs.html")
    site = File.read!("docs/styles.css")

    assert accents(site) == accents(File.read!("priv/static/app.css"))
    assert %{light: light, dark: dark} = accents(site)
    assert length(light) == 3 and length(dark) == 3 and light != dark

    assert layout =~ ~s(<link rel="stylesheet" href="{{ '/styles.css' | relative_url }}">)
    assert layout =~ "{{ content }}"

    for part <- ~w(docs-shell docs-layout docs-sidebar docs-mobile-nav docs-main docs-content) do
      assert layout =~ ~r/class="[^"]*\b#{part}\b/, "the layout has no #{part}"
      assert site =~ ~r/^\.#{part} \{$/m, "the stylesheet does not lay out #{part}"
    end

    pictures = Regex.scan(~r{<picture>.*?</picture>}s, layout)
    assert pictures != []

    for [picture] <- pictures do
      assert picture =~ ~s{media="(prefers-color-scheme: dark)"}
      assert picture =~ ~s(srcset="{{ '/assets/logo-dark.svg' | relative_url }}")
      assert picture =~ ~s(<img src="{{ '/assets/logo-light.svg' | relative_url }}")
    end

    for theme <- ~w(light dark), do: assert(File.exists?("docs/assets/logo-#{theme}.svg"))

    for switcher <- [
          ~s(data-lang="en"),
          ~s(data-lang="de"),
          ~s(STORAGE_KEY = "portfolixir-docs-lang"),
          "window.localStorage.setItem(STORAGE_KEY, value)",
          "navigator.language"
        ] do
      assert layout =~ switcher, "the language switcher lacks #{switcher}"
    end
  end

  # User story:
  # As a reader of the documentation site,
  # I want every page drawn in the site's layout, whole, with links to pages
  # and a counterpart in the other language where there is one,
  # so that I never land on a bare text, a raw file or a cut sentence.
  #
  # Acceptance criteria:
  # - Every page's front matter is YAML the site's parser reads, and no
  #   unquoted value holds " #", which would cut it there; it names the
  #   layout. The one page without it is registered.
  # - A page under docs/de/ and its English twin each name their language and
  #   both addresses, which is what the switcher follows; an English page
  #   without a twin is one of the areas that have none.
  # - No page links a page of the site as .md: the site serves .html.
  test "every page has the layout, its twin and links the site serves" do
    assert front_matter("title: a: b") == :unreadable
    assert front_matter("title: a page #1") == :unreadable
    assert front_matter(~s(title: "ADR 1: a page #1")) == %{"title" => "ADR 1: a page #1"}

    pages = Path.wildcard("docs/**/*.md")

    fronts =
      Map.new(pages, fn page ->
        case Regex.run(~r/\A---\r?\n(.*?)\r?\n---\r?\n/s, File.read!(page)) do
          [_all, front] -> {page, front_matter(front)}
          nil -> {page, :missing}
        end
      end)

    # The review checklist is a tool's input, read in the repository. The site
    # publishes it all the same, bare, which is an open finding (C-40 in
    # _bmad-output/planning-artifacts/test-review-findings-2026-12-22.md): this
    # list empties with it.
    assert for({page, front} <- fronts, not match?(%{"layout" => "docs"}, front), do: page) ==
             ["docs/development/pr-review-checklist.md"]

    without_twin = ~r{\Adocs/(architecture\.md|decisions/|development/)}

    for page <- pages, not (page =~ without_twin) do
      lang = if String.starts_with?(page, "docs/de/"), do: "de", else: "en"

      address =
        page |> String.replace(~r{\Adocs(/de)?}, "") |> String.replace_suffix(".md", ".html")

      assert %{"lang" => ^lang, "lang_en" => ^address, "lang_de" => "/de" <> ^address} =
               fronts[page],
             page

      assert File.exists?(source_of(address)) and File.exists?(source_of("/de" <> address)),
             "#{page} has no twin"
    end

    linked =
      for page <- pages,
          [link] <-
            Regex.scan(
              ~r/\]\((?!https:)[^)\n]+\.md(?:#[^)\n]+)?\)|href=["'](?!https:)[^"']+\.md(?:#[^"']*)?["']/,
              File.read!(page)
            ),
          do: "#{page}: #{link}"

    assert linked == []
  end

  # User story (Sprint 36 S5):
  # As a person who opens portfolixir.app for the first time, in English or
  # in German,
  # I want a start page that says in one sentence what Portfolixir is, shows
  # it, and leads me to install it or to see what it can do, in my words,
  # so that I am not met by a decision record, a variable or a module name
  # before I know what the product is for.
  #
  # Acceptance criteria:
  # - The site answers at portfolixir.app.
  # - docs/index.md and docs/de/index.md are the start page in English and
  #   German, drawn wide without the sidebar (`shell: home`).
  # - Neither names an ADR, an environment variable, a module or Phoenix.
  # - Each leads to the install guide and to the features page by its two
  #   buttons, shows the six feature groups of board 02, each with a picture
  #   and a link, and says what Portfolixir is not, with a link to the
  #   features page's section on it.
  # - The technical facts the start page held before Sprint 36 stand in the
  #   home deployment guide in both languages: the UI password variable, the
  #   loopback bind, the refusal of a foreign Host, ADR-0045.
  test "the start page is written for people, in both languages" do
    assert File.read!("docs/CNAME") == "portfolixir.app\n"

    pages = [
      {"docs/index.md", "/guides/install.html", "/features.html",
       "/features.html#what-portfolixir-is-not"},
      {"docs/de/index.md", "/de/guides/install.html", "/de/features.html",
       "/de/features.html#was-portfolixir-nicht-ist"}
    ]

    for {path, install, features, not_section} <- pages do
      assert File.exists?(path), "#{path} does not exist"
      page = File.read!(path)

      for {word, pattern} <- [
            {"an ADR", ~r/ADR-?\d/},
            {"an environment variable", ~r/PORTFOLIXIR_\w+|PHX_\w+/},
            {"a module", ~r/Portfolixir\.[A-Z]\w+/},
            {"Phoenix", ~r/Phoenix/}
          ] do
        refute page =~ pattern, "#{path} names #{word}: #{inspect(Regex.run(pattern, page))}"
      end

      assert page =~ ~r/^shell: home$/m, "#{path} is not drawn as the start page"

      assert page =~ ~s(class="home-cta")
      assert page =~ ~s(href="{{ '#{install}' | relative_url }}")
      assert page =~ ~s(href="{{ '#{features}' | relative_url }}")
      assert page =~ ~s(href="{{ '#{not_section}' | relative_url }}")

      groups = Regex.scan(~r/<article class="home-group">.*?<\/article>/s, page)
      assert length(groups) == 6, "#{path} shows #{length(groups)} feature groups, not six"

      for [group] <- groups do
        assert group =~ "include screenshot.html", "#{path}: a group without its picture"
        assert group =~ "href=", "#{path}: a group without its link"
      end
    end

    DocsHandbook.states!([
      {"docs/index.md", says: ["Your portfolio, reproducible"]},
      {"docs/home-deployment.md",
       says: [
         "`PORTFOLIXIR_UI_PASSWORD`",
         "loopback",
         "refuses foreign `Host` names",
         "ADR-0045"
       ]},
      {"docs/de/home-deployment.md",
       says: [
         "`PORTFOLIXIR_UI_PASSWORD`",
         "Loopback",
         "weist es fremde `Host`-Namen ab",
         "ADR-0045"
       ]},
      # So do the interface's own facts, on its look-up page.
      {"docs/handbook/interface.md",
       says: [
         "Theme: system, light, and dark modes are supported",
         "Accent: violet, teal, and coral logo accent choices are supported",
         "first load follows the browser language when it is English or German"
       ]}
    ])
  end

  # User story (Sprint 18 PR δ; regrouped by Sprint 36 F2, board 02 A):
  # As a stranger deciding whether Portfolixir fits, or the agent reading
  # the documentation for them,
  # I want one page, in English and German, that shows what it does in the
  # start page's six groups, each claim with the page that shows it, and then
  # what it is not,
  # so that I can check every claim instead of believing it.
  #
  # Acceptance criteria:
  # - Its h2s are the six groups in the start page's order, then "What
  #   Portfolixir is not"; its h3s are the claims, in their order.
  # - Each group opens with two or three pictures of the app and a link to a
  #   look-up page, and every section links a page that shows it.
  # - Every link is a page of the site or the repository, and every #anchor a
  #   heading id the site gives its target.
  # - It names the non-goals llms.txt and AGENTS.md name, claims no
  #   production readiness and names no other product.
  test "the features page shows the six groups, links what it shows and says what it is not" do
    for {path, groups} <- @features_groups do
      page = File.read!(path)

      headings = for [heading] <- Regex.scan(~r/^\#{2,3} .+$/m, page), do: heading

      assert Enum.filter(headings, &String.starts_with?(&1, "## ")) ==
               Enum.map(groups, &elem(&1, 0)),
             "#{path}: the h2s are not the six groups and what it is not"

      claims = Enum.flat_map(groups, fn {group, claims} -> [group | claims] end)

      assert Enum.filter(headings, &(&1 in claims)) == claims,
             "#{path}: a claim is missing or moved"

      for group <- page |> String.split("\n## ") |> Enum.slice(1, 6) do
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

      for target <- links_of(page), do: assert_link_resolves(path, target)
    end

    said_in_both = [
      "`computation_basis`",
      "`portfolixir.notes.append`",
      "`first_setup`",
      "`import_converter`",
      "`position_review`",
      "Do not recommend buying, selling or weighting anything; describe what is recorded.",
      "`portfolixir.portfolios.contribution`",
      "`portfolixir.views.contribution`"
    ]

    others = [~r/Ghostfolio|Wealthfolio|Parqet|getquin|Finanzfluss|rotki|unlike /i]

    DocsHandbook.states!([
      {"docs/features.md",
       says: [
         "never calls a language model",
         "**Wealth → Holdings**",
         "no order-placing broker connection",
         "no bank or broker sync",
         "no advice",
         "no hosted service",
         "no phone app",
         "There is no upgrade guarantee and no claim of production readiness."
         | said_in_both
       ],
       gone: others},
      {"docs/de/features.md",
       says: [
         "nie ein Sprachmodell auf",
         "**Vermögen → Bestände**",
         "keine Broker-Anbindung, die Orders platziert",
         "keine Bank- oder Broker-Synchronisierung",
         "keine Beratung",
         "keinen gehosteten Dienst",
         "keine Telefon-App",
         "Es gibt keine Upgrade-Garantie und keinen Anspruch auf Produktionsreife."
         | said_in_both
       ],
       gone: others}
    ])
  end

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

  # --- helpers ---------------------------------------------------------------

  defp navigation(path), do: YamlElixir.read_from_file!(path)

  defp items(navigation), do: Enum.flat_map(navigation, & &1["items"])

  defp urls(group), do: Enum.map(group["items"], & &1["url"])

  # The German twin of an English page's url: under /de/ where a German page
  # exists, else the English page.
  defp german_twin(url) do
    german = "/de" <> url
    if File.exists?(source_of(german)), do: german, else: url
  end

  defp source_of(url) do
    path = url |> String.split("#") |> hd()
    "docs" <> String.replace_suffix(path, ".html", ".md")
  end

  # Every page of a language: docs/**/*.md with `lang: de` for German, every
  # other for English; the ADRs and the development pages are English only.
  defp pages(lang) do
    for page <- Path.wildcard("docs/**/*.md"),
        not String.starts_with?(page, ["docs/decisions/", "docs/development/"]),
        german?(page) == (lang == :de),
        do: page
  end

  # A page's front matter as the site's parser reads it.
  defp front_matter(yaml) do
    with {:ok, %{} = front} <- YamlElixir.read_from_string(yaml),
         false <- yaml =~ ~r/^[\w-]+:[ \t]+[^"'\s].*[ \t]#/m do
      front
    else
      _cut_or_error -> :unreadable
    end
  end

  # The three accents of a stylesheet, in each theme's block of tokens.
  defp accents(css) do
    [light, dark] =
      String.split(css, "@media (prefers-color-scheme: dark) {", parts: 3) |> Enum.take(2)

    for {theme, block} <- [light: light, dark: dark], into: %{} do
      [tokens | _rules] = String.split(block, "\n}\n", parts: 2)
      {theme, Regex.scan(~r/--color-accent-(?:violet|teal|coral): #[0-9a-f]{6}\b/, tokens)}
    end
  end

  defp german?(page) do
    case Regex.run(~r/\A---\n(.*?)\n---\n/s, File.read!(page)) do
      [_, front_matter] -> front_matter =~ ~r/^lang: de$/m
      nil -> false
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

        assert id in heading_ids(File.read!(source)),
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
