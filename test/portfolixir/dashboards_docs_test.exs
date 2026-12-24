defmodule Portfolixir.DashboardsDocsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.DocsHandbook

  # User story (Sprint 31 D2; FR-60, ADR-0062 §8; the coverage rule):
  # As the agent that reads the API reference, or the operator who reads it
  # in German,
  # I want the widget catalogue, the dashboard routes and the four tools
  # described with their payloads, every refusal and a worked example,
  # so that I can compose a dashboard without reading code, and know that a
  # dashboard holds no figure.
  #
  # Acceptance criteria:
  # - The API references (EN, DE) have a dashboards section, between the
  #   settings and the imports, naming the seven routes; the catalogue's
  #   keys (widgets, groups, grid, periods, title_key, source, period,
  #   scope, compact); the template read template:<key>; type, in_menu and
  #   read_only; lock_version and the 409 with errors.stored; dry_run and
  #   would_remove; errors.layout_item with index, field and reason, every
  #   reason named (no_view among them); too_many_dashboards; the 401, 404
  #   and 422.
  # - Both name the four tools, put's three routes, the profiles (read in
  #   every profile, book, admin) and a worked example: a put for short-term
  #   movements with a pinned period, and the 409's body.

  @design "_bmad-output/planning-artifacts/design-language/DESIGN.md"
  @i63_readme "_bmad-output/planning-artifacts/design-language/mockups/ux-design-2026-12-03-sprint33-i63/README.md"

  @catalogues [{"docs/guides/widgets.md", "en"}, {"docs/de/guides/widgets.md", "de"}]

  defp normalized(path), do: path |> DocsHandbook.read!() |> String.replace(~r/\s+/, " ")

  defp section(path, from, to) do
    text = normalized(path)
    assert text =~ from, "#{path} has no #{from}"
    [_, rest] = String.split(text, from, parts: 2)
    [body | _] = String.split(rest, to, parts: 2)
    body
  end

  @shared [
    "GET /api/v1/widgets",
    "GET /api/v1/dashboards",
    "GET /api/v1/dashboards/:id",
    "GET /api/v1/dashboards/template:<key>",
    "POST /api/v1/dashboards",
    "PUT /api/v1/dashboards/:id",
    "PATCH /api/v1/dashboards/:id",
    "DELETE /api/v1/dashboards/:id",
    "`widgets`",
    "`groups`",
    "`grid`",
    "`periods`",
    "`title_key`",
    "`source`",
    "`scope`",
    "`compact`",
    "`in_menu`",
    "`read_only`",
    "`lock_version`",
    "`409`",
    "\"stored\"",
    "`dry_run=true`",
    "\"would_remove\"",
    "\"layout_item\"",
    "`unknown_kind`",
    "`unsupported_size`",
    "`off_grid`",
    "`overlap`",
    "`unknown_view`",
    "`no_view`",
    "`no_period`",
    "`unsupported_period`",
    "`unknown_key`",
    "`too_many_items`",
    "\"too_many_dashboards\"",
    "`401`",
    "`404`",
    "`422`",
    "`portfolixir.dashboards.list`",
    "`portfolixir.dashboards.get`",
    "`portfolixir.dashboards.put`",
    "`portfolixir.dashboards.delete`",
    "`book`",
    "metrics_carry_no_verdict_test.exs",
    "ADR-0062",
    # The worked example: a put for short-term movements.
    "\"kind\": \"movers\"",
    "\"period\": \"1w\"",
    "\"code\": \"stale\""
  ]

  test "the API references describe the dashboards and widgets, in English and German" do
    en =
      section(
        "docs/integration/api-and-mcp.md",
        "## Dashboards and widgets (ADR-0062)",
        "## Imports"
      )

    de =
      section(
        "docs/de/integration/api-and-mcp.md",
        "## Dashboards und Widgets (ADR-0062)",
        "## Importe"
      )

    for {text, lang} <- [{en, "en"}, {de, "de"}], expected <- @shared do
      assert text =~ expected, "#{lang} dashboards section lacks #{expected}"
    end

    # An item's title and source are read-only and ignored on write, so a
    # layout goes back as read (Sprint 31 closing act, C3/A2).
    for expected <- [
          "a dashboard deletes nothing else",
          "never written",
          "in every profile",
          "a write ignores an item's `title` and `source`"
        ],
        do: assert(en =~ expected, expected)

    for expected <- [
          "Ein Dashboard löscht nichts anderes",
          "nie geschrieben",
          "in jedem Profil",
          "Ein Schreibzugriff übergeht `title` und `source`"
        ],
        do: assert(de =~ expected, expected)
  end

  # User story (Sprint 32 E3; ADR-0062's amendment of 2026-11-25, point 2):
  # As the agent that reads the API reference, or the operator who reads it
  # in German,
  # I want the arrangement on request described where the replace is,
  # so that I know how to make room for one widget and that the server
  # never moves one I did not ask it to.
  #
  # Acceptance criteria:
  # - Both references name `arrange` "push" and `arranged_index` on the
  #   replace and on the MCP put, say that without them an overlap is still
  #   refused, and name the refusal `no_room`.
  test "the API references describe arrange: push on the replace" do
    en =
      section(
        "docs/integration/api-and-mcp.md",
        "## Dashboards and widgets (ADR-0062)",
        "## Imports"
      )

    de =
      section(
        "docs/de/integration/api-and-mcp.md",
        "## Dashboards und Widgets (ADR-0062)",
        "## Importe"
      )

    for {text, lang} <- [{en, "en"}, {de, "de"}],
        expected <- ["`\"arrange\": \"push\"`", "`arranged_index`", "`no_room`", "`arrange`"] do
      assert text =~ expected, "#{lang} dashboards section lacks #{expected}"
    end

    assert en =~ "without them an overlap is still refused with `422`"
    assert en =~ "`portfolixir.dashboards.put` takes `arrange` and `arranged_index`"
    assert de =~ "ohne sie wird eine Überlappung weiterhin mit `422` abgelehnt"
    assert de =~ "`portfolixir.dashboards.put` nimmt `arrange` und `arranged_index`"
  end

  # User story (Sprint 32 E4; ADR-0062's amendment of 2026-11-25, point 3):
  # As the agent that reads the API reference, or the operator who reads it
  # in German,
  # I want the sizes named as Apple's widget families with their columns
  # and rows, the fixed row and the rule each kind's sizes follow,
  # so that a layout I compose uses the sizes the server takes, and I know
  # a stored layout of Sprint 31 is read on them.
  #
  # Acceptance criteria:
  # - Both references name S 3 × 2, M 6 × 2, L 6 × 4 and XL 12 × 4 with
  #   their families, `row_height` and `size_rule`, that W and T are no
  #   size any more, and how a Sprint 31 layout is read (S → S, W → M,
  #   M → L, T → L, L → XL, the rows doubled).
  test "the API references name the families, the fixed row and the reading of Sprint 31's sizes" do
    en =
      section(
        "docs/integration/api-and-mcp.md",
        "## Dashboards and widgets (ADR-0062)",
        "## Imports"
      )

    de =
      section(
        "docs/de/integration/api-and-mcp.md",
        "## Dashboards und Widgets (ADR-0062)",
        "## Importe"
      )

    for {text, lang} <- [{en, "en"}, {de, "de"}],
        expected <- [
          "`S` 3 × 2",
          "`M` 6 × 2",
          "`L` 6 × 4",
          "`XL` 12 × 4",
          "`row_height`",
          "`size_rule`",
          "S → S, W → M, M → L, T → L, L → XL"
        ] do
      assert text =~ expected, "#{lang} dashboards section lacks #{expected}"
    end

    assert en =~ "small, medium, large and extra large"
    assert de =~ "klein, mittel, groß und extra groß"
    refute en =~ "`W` 6 × 1"
    refute de =~ "`W` 6 × 1"
  end

  # Acceptance criteria:
  # - The worked example's body, in each language, is a layout the server
  #   accepts as it stands (no view is named, so no table is read).
  test "the worked example is a layout the server accepts" do
    for path <- ["docs/integration/api-and-mcp.md", "docs/de/integration/api-and-mcp.md"] do
      [body] =
        Regex.run(
          ~r/POST \/api\/v1\/dashboards\n[^{]*(\{"dashboard".*?\]\}\})\n```/s,
          DocsHandbook.read!(path),
          capture: :all_but_first
        )

      %{"dashboard" => %{"layout" => layout}} = Jason.decode!(body)
      assert {:ok, [_, _, _]} = Portfolixir.Dashboards.validate_layout(layout), path
    end
  end

  # User story (Sprint 32 L4; plan D-13; the owner on 2026-11-25: „das
  # brauchen wir auch für die Doku“):
  # As the reader of the docs choosing widgets, in English or German,
  # I want one catalogue page naming every widget with its sizes, what it
  # draws and its source route, with its pictures,
  # so that no widget is missing from the docs when one is added.
  #
  # Acceptance criteria:
  # - docs/guides/widgets.md and docs/de/guides/widgets.md carry the docs
  #   layout and the language switcher's front matter, and the navigation
  #   lists the page.
  # - For every kind the registry holds (`Portfolixir.Dashboards.Widgets`),
  #   each page names its key, the sizes it takes and every source route,
  #   and it holds no section of a kind the registry does not.
  # - The pictures a page links, the files under docs/assets/widgets/
  #   (written by test/browser/widget_gallery_test.exs) and the registry's
  #   grid sizes in light and dark are the same list: a kind or a size that
  #   goes takes its pictures and its links with it.
  # - The check's own attack: a page with one kind's section left out, one
  #   with a kind or a size too many, and a picture too many are named.
  test "the widget catalogue holds the registered kinds, sizes and routes, and no other" do
    navigation = DocsHandbook.read!("docs/_data/navigation.yml")
    assert navigation =~ "url: /guides/widgets.html"

    for {path, lang} <- @catalogues do
      page = DocsHandbook.read!(path)
      assert page =~ ~r/\A---\nlayout: docs\n/
      assert page =~ "lang: #{lang}"
      assert page =~ "lang_en: /guides/widgets.html"
      assert page =~ "lang_de: /de/guides/widgets.html"
      assert catalogue_gaps(page) == [], "#{path}: #{inspect(catalogue_gaps(page))}"
    end

    page = DocsHandbook.read!("docs/guides/widgets.md")
    [first | _] = Widgets.kinds()
    line = "`#{first.key}` · sizes "

    attacks = [
      {String.replace(page, "`#{first.key}`", "`gone`"), {first.key, :missing}},
      {String.replace(page, line, "`retired` · sizes S\n\n" <> line), {"retired", ["S"]}},
      {String.replace(page, line, line <> "XL, "), {first.key, ["XL" | sizes(first)]}}
    ]

    for {attack, gap} <- attacks do
      assert attack != page
      assert gap in catalogue_gaps(attack), "not named: #{inspect(gap)}"
    end
  end

  test "both catalogue pages and the pictures' folder hold one picture per grid size and theme" do
    pictures =
      for kind <- Widgets.kinds(),
          size <- kind.sizes,
          match?({:ok, _}, Widgets.dimensions(size)),
          theme <- ~w(light dark),
          do: "#{kind.key}-#{String.downcase(size)}-#{theme}.png"

    linked =
      for {path, _lang} <- @catalogues, do: {path, linked_pictures(DocsHandbook.read!(path))}

    files = "docs/assets/widgets/*" |> Path.wildcard() |> Enum.map(&Path.basename/1)

    wrong =
      for {where, held} <- [{"docs/assets/widgets", files} | linked],
          gap = picture_gap(held, pictures),
          gap != [],
          do: {where, gap}

    assert wrong == [],
           "not the registry's sizes, light and dark: #{inspect(wrong, pretty: true)}"

    # The check's own attack: one picture too many, one too few.
    attack = ~s(<img src="/assets/widgets/retired-s-light.png">)
    assert ["retired-s-light.png"] = too_many = linked_pictures(attack)
    [lost | kept] = pictures
    assert picture_gap(too_many ++ kept, pictures) == [left_over: too_many, missing: [lost]]
  end

  # User story (Sprint 34 D1; ADR-0062's amendment of 2026-12-03, points
  # 1, 2, 3 and 5; the Sprint 34 plan's row D1):
  # As the designer or the agent who builds the next widget pass,
  # I want DESIGN.md to carry the content table, the slots, the shared
  # lines, „left out, never cut“ and the edit bar's name field and delete,
  # with the sentences the amendment made wrong marked as replaced,
  # so that one spec, not a planning board's README, says what each size
  # of each kind shows.
  #
  # Acceptance criteria:
  # - DESIGN.md's amendment of 2026-12-03 has a row for every kind the
  #   registry holds, naming its key and exactly the sizes it offers
  #   (`full` left out, `row` written „Zeile“).
  # - It names the six slots by their `data-slot`, the shared lines, the
  #   rule „left out, never cut“ with `data-name-slot`, the name field's
  #   1 to 60 characters and „Dashboard löschen …“ with the delete dialog.
  # - The 2026-11-25 rule „Each size shows more of the same“ is marked as
  #   replaced by it.
  # - The check's own attack: a row that names one size too few is named.
  test "DESIGN.md carries the content table for every kind, the slots and rename and delete" do
    design = content_amendment()

    assert content_table_gaps(design) == [], inspect(content_table_gaps(design))

    for expected <- [
          "`title`",
          "`figure`",
          "`line`",
          "`companions`",
          "`body`",
          "`footer`",
          "subgrid",
          "Left out, never cut",
          "`data-name-slot`",
          "1 to 60 characters",
          "„Dashboard löschen …“",
          "`PortfolixirWeb.DeletePreviewDialog`",
          "„Zeile“ keeps its content's height"
        ] do
      assert design =~ expected, "DESIGN.md's amendment of 2026-12-03 lacks #{expected}"
    end

    assert normalized(@design) =~
             "### Each size shows more of the same, never something else *(replaced by the amendment of 2026-12-03"

    attack = String.replace(design, "(`due`) | S · M |", "(`due`) | S |")
    assert {"due", "S · M"} in content_table_gaps(attack)
  end

  # Acceptance criteria:
  # - The I63 boards' README keeps its file list and, in place of its
  #   content table, points at DESIGN.md's amendment of 2026-12-03.
  test "the I63 boards' README points at DESIGN.md's content table" do
    readme = DocsHandbook.read!(@i63_readme)

    for file <- ["`02-inhalt-je-groesse.html`", "`kinds.js`", "`build.js`", "`render.js`"],
        do: assert(readme =~ file, file)

    assert readme =~ "../../DESIGN.md"
    assert readme =~ "One content per size, a row's shared lines"
    refute readme =~ "| Gesamtwert (`total_value`) |"
    refute readme =~ "| Datenqualität | ● | **+** | ● |"
  end

  # Acceptance criteria:
  # - The handbook, in English and German, says how a dashboard is renamed
  #   (the field „Name“ in the edit mode, stored with „Fertig“) and deleted
  #   („Dashboard löschen …“, the dialog, a starter not coming back, „Neues
  #   Dashboard“), and no longer says „each size shows more of the same“ or
  #   that an S draws its short form only on the narrower grid.
  # - The widget guide, in English and German, says what each size shows.
  test "the handbook and the widget guide say what each size shows and how a dashboard is renamed and deleted" do
    en = normalized("docs/product-documentation.md")
    de = normalized("docs/de/product-documentation.md")

    for expected <- [
          "**Rename and delete** (Sprint 34)",
          "**Name**",
          "1 to 60 characters",
          "**Delete dashboard …**",
          "a starter you delete does not come back",
          "**One content per size** (Sprint 34;"
        ],
        do: assert(en =~ expected, "en: #{expected}")

    for expected <- [
          "**Umbenennen und löschen** (Sprint 34)",
          "**Name**",
          "1 bis 60 Zeichen",
          "**Dashboard löschen …**",
          "ein gelöschtes Start-Dashboard kommt nicht wieder",
          "**Ein Inhalt je Größe** (Sprint 34;"
        ],
        do: assert(de =~ expected, "de: #{expected}")

    refute en =~ "Each size shows more of the same"
    refute en =~ "shows its short form too"
    refute de =~ "Jede Größe zeigt mehr vom Gleichen"
    refute de =~ "seine Kurzform, eine Zahl und eine Zeile"

    assert normalized("docs/guides/widgets.md") =~ "## What each size shows"
    assert normalized("docs/de/guides/widgets.md") =~ "## Was jede Größe zeigt"
  end

  # User story (Sprint 38 D1; ADR-0062's amendment of 2026-12-08, points 1
  # and 2; the Sprint 38 plan's row D1):
  # As the designer or the agent who builds the next plot or the next
  # widget pass,
  # I want DESIGN.md to carry the chart language as Sprint 38 built it,
  # every `--chart-*` token app.css defines with its role, the plot's
  # anatomy, the large tiles' new cells and the gates that hold them, with
  # the earlier lines they replace marked at their place,
  # so that one spec says how a plot is drawn, and no older line says
  # otherwise unmarked.
  #
  # Acceptance criteria:
  # - DESIGN.md has the amendment of 2026-12-09, „The chart language, and
  #   the large tiles filled“, naming every `--chart-*` token that
  #   app.css's chart-language region defines, the plot's two components,
  #   its two hooks, the tick functions and both gates.
  # - The lines it replaces carry „Replaced by the amendment of
  #   2026-12-09“ at their place: the stack's opacities, its gutter of
  #   2026-11-19, the content table's cells, the list of what was not
  #   built yet and the note „Gesamtwert“ L drew whole.
  # - The check's own attack: a token left out of the amendment is named.
  test "DESIGN.md carries the chart language, its tokens and its gates, and marks what it replaces" do
    design = chart_amendment(normalized(@design))

    assert chart_token_gaps(design) == [], inspect(chart_token_gaps(design))

    for expected <- [
          "`PortfolixirWeb.Components.ChartPlot.course/1`",
          "`ChartPlot.frame/1`",
          "`PlotSpanLabels`",
          "`PlotBoxLabels`",
          "`ChartAxis.plot_ticks/3`",
          "`ChartAxis.plot_log_ticks/3`",
          "`test/invariants/chart_language_css_test.exs`",
          "`test/browser/chart_language.js`",
          "`@container tile`"
        ] do
      assert design =~ expected, "DESIGN.md's amendment of 2026-12-09 lacks #{expected}"
    end

    whole = normalized(@design)

    for anchor <- [
          "at `fill-opacity: 0.75`, a little lighter)",
          "`.stack-band` fills at `fill-opacity: 0.8`",
          "its swatches sit at `opacity: 0.8`",
          "### ② The stacked chart's gutter",
          "„Gesamtwert“ at L and „Verkaufsrückblick“ as „Zeile“ draw the whole note.",
          "| Crash-Chart (`crash_chart`) | L · XL |",
          "| Bitcoin-Zyklus (`bitcoin_cycle`) | L · XL |",
          "**Not built yet:**"
        ] do
      assert replaced_after?(whole, anchor),
             "no „Replaced by the amendment of 2026-12-09“ after #{anchor}"
    end

    attack = String.replace(design, "`--chart-band`", "`--chart-gone`")
    assert "--chart-band" in chart_token_gaps(attack)
  end

  # User story (Sprint 38 D1; the Sprint 38 plan's row D1):
  # As the reader of the widget guide, in English or German,
  # I want the guide to say how a chart reads since Sprint 38 and what
  # each rebuilt large tile shows at its size, the two languages saying
  # the same,
  # so that the page matches the tiles and no sentence still says the
  # large tiles draw less than their size.
  #
  # Acceptance criteria:
  # - Both guides have the section „How a chart reads“ / „Wie ein Chart
  #   sich liest“ naming the course, the parts, the marked span, the
  #   values and dates, the signed bar and the privacy mode.
  # - The sentence that the L and XL widgets do not draw everything yet
  #   is gone from both; the three tiles Sprint 39 filled are named as
  #   filled (Sprint 39 D1: they no longer „follow“).
  # - The crash chart's L and XL, Performance's XL and Crashes
  #   compared's L say what Sprint 38 built, in both languages.
  # - The check's own attack: a guide with its section left out is named.
  test "the widget guide says how a chart reads and what each rebuilt tile shows, in both languages" do
    en = normalized("docs/guides/widgets.md")
    de = normalized("docs/de/guides/widgets.md")

    assert chart_guide_gaps(en, :en) == [], inspect(chart_guide_gaps(en, :en))
    assert chart_guide_gaps(de, :de) == [], inspect(chart_guide_gaps(de, :de))

    refute en =~ "do not draw everything their size is planned to show yet"
    refute de =~ "zeichnen noch nicht alles, was ihre Größe zeigen soll"

    attack = String.replace(en, "## How a chart reads", "## Charts")
    assert "## How a chart reads" in chart_guide_gaps(attack, :en)
  end

  @chart_guide %{
    en: [
      "## How a chart reads",
      "A **course** is one line in your accent colour",
      "**Parts of a whole**",
      "A **marked span**",
      "The **values** stand beside the chart",
      "A **signed bar**",
      "In the **privacy mode** an axis of amounts keeps its lines and shows no value.",
      "since Sprint 39 \"Distance to high\" L, \"Rebounders after crashes\" L and XL and \"Portfolio metrics\" M do too",
      "the period's last close as the figure",
      "the lines under the chart name the newest four windows",
      "one more line counts the older ones",
      "stacked chart by category at the tile's full height beside its legend table",
      "a table of the four newest windows, two lines a row"
    ],
    de: [
      "## Wie ein Chart sich liest",
      "Ein **Verlauf** ist eine Linie in Ihrer Akzentfarbe",
      "**Teile eines Ganzen**",
      "Eine **markierte Spanne**",
      "Die **Werte** stehen neben dem Chart",
      "Ein **Balken mit Vorzeichen**",
      "Im **Privatsphäre-Modus** behält eine Achse in Beträgen ihre Linien und zeigt keinen Wert.",
      "seit Sprint 39 auch „Abstand zum Hoch“ L, „Erholer nach Crashes“ L und XL und „Kennzahlen des Portfolios“ M",
      "der letzte Schlusskurs des Zeitraums als Zahl",
      "die Zeilen unter dem Chart nennen die neuesten vier Fenster",
      "eine Zeile mehr zählt die älteren",
      "gestapelte Chart von Vermögen nach Kategorien in der vollen Höhe der Kachel neben seiner Legendentabelle",
      "eine Tabelle der vier neuesten Fenster, zwei Zeilen je Fenster"
    ]
  }

  defp chart_guide_gaps(text, lang),
    do: Enum.reject(@chart_guide[lang], &String.contains?(text, &1))

  # User story (Sprint 39 D1; ADR-0062's amendments of 2026-12-08, point 3,
  # and of 2026-12-10; the Sprint 39 plan's row D1):
  # As the reader of the widget guide, in English or German, who keeps a
  # dashboard on a phone,
  # I want the guide to say what a size shows there, how to resize and
  # move a widget there, and what the three tiles Sprint 39 filled show,
  # the two languages saying the same,
  # so that I know a large widget is large on the phone too, and no
  # sentence still says it shows a compact form or that the three tiles
  # are still to come.
  #
  # Acceptance criteria:
  # - Both guides have the section „On a phone“ / „Auf einem Telefon“:
  #   the same content at every width, longer tiles, one column under a
  #   600 px window and two units up to a 720 px dashboard, a lone S the
  #   full width, a section's every row, column and figure (Sprint 41 D1:
  #   it had its own narrow layout until then); the size switch under
  #   the footer in the edit mode, ↑ and ↓, the handle on the wide grid
  #   only.
  # - „Distance to high“, „Rebounders after crashes“ and „Portfolio
  #   metrics“ say what Sprint 39 built, in both languages.
  # - No sentence says that a large widget shows its compact form off the
  #   grid, or that the three tiles follow in the next pass; the phone
  #   notes of „Total value“, „Performance“ and „Crash chart“ no longer
  #   name another content.
  # - The check's own attack: the section's heading changed, and the old
  #   compact-form sentence put back, are each named.
  test "the widget guide says what a size shows on a phone, how to resize there, and the three tiles, in both languages" do
    en = normalized("docs/guides/widgets.md")
    de = normalized("docs/de/guides/widgets.md")

    assert phone_guide_gaps(en, :en) == [], inspect(phone_guide_gaps(en, :en))
    assert phone_guide_gaps(de, :de) == [], inspect(phone_guide_gaps(de, :de))
    assert phone_guide_stale(en, :en) == [], inspect(phone_guide_stale(en, :en))
    assert phone_guide_stale(de, :de) == [], inspect(phone_guide_stale(de, :de))

    attack = String.replace(en, "## On a phone", "## Phones")
    assert "## On a phone" in phone_guide_gaps(attack, :en)

    stale = en <> " show their compact form, a name and a figure per row."
    assert "show their compact form" in phone_guide_stale(stale, :en)
  end

  @phone_guide %{
    en: [
      "## On a phone",
      "each widget draws what its size draws on the grid",
      "so its tile is longer there",
      "Under a 600 px window the widgets stand in one column",
      "on a grid of two units",
      "an S alone and every M, L and XL take the full width",
      "A \"Row\" shows every row, column and figure it shows on the grid",
      "shows its size switch under its footer",
      "**↑** and **↓** move a widget by one place in the order",
      "the handle that drags a widget stands on the wide grid only",
      "**L** nine rows: each name on one line",
      "the distance with a bar drawn from zero",
      "\"26 more in the list · prices in EUR\"",
      "**L** and **XL** a column per window that has an answer",
      "up to seven rows a column, three where an L holds three windows",
      "On a narrow tile the columns stand one under the other.",
      "**M** the volatility as its figure",
      "\"Volatility p. a. · daily returns · 1Y\""
    ],
    de: [
      "## Auf einem Telefon",
      "zeichnet jedes Widget, was seine Größe im Raster zeichnet",
      "darum ist seine Kachel dort länger",
      "Unter einem 600 px breiten Fenster stehen die Widgets in einer Spalte",
      "in einem Raster aus zwei Einheiten",
      "ein einzelnes S und jedes M, L und XL nehmen die ganze Breite",
      "Eine „Zeile“ zeigt jede Zeile, jede Spalte und jede Zahl, die sie im Raster zeigt",
      "zeigt seinen Größenschalter unter seinem Fuß",
      "**↑** und **↓** verschieben ein Widget um einen Platz in der Reihenfolge",
      "der Griff, der ein Widget zieht, steht nur im breiten Raster",
      "**L** neun Zeilen: jeder Name auf einer Zeile",
      "der Abstand mit einem Balken ab null",
      "„26 weitere in der Liste · Kurse in EUR“",
      "**L** und **XL** eine Spalte je Fenster, das eine Antwort hat",
      "bis zu sieben Zeilen je Spalte, drei, wo ein L drei Fenster hält",
      "Auf einer schmalen Kachel stehen die Spalten untereinander.",
      "**M** die Volatilität als Zahl",
      "„Volatilität p. a. · tägliche Renditen · 1J“"
    ]
  }

  @phone_stale %{
    en: [
      "show their compact form",
      "follow in the next widget pass",
      "L the total and its change",
      "on a phone L draws the same",
      "On a phone, the windows as a list.",
      "keeps its section's own narrow layout"
    ],
    de: [
      "zeigen ihre kompakte Form",
      "folgen im nächsten Durchgang",
      "L die Summe und ihre Veränderung",
      "auf dem Telefon zeigt L denselben",
      "Auf einem Telefon die Fenster als Liste.",
      "behält die schmale Form ihres Abschnitts"
    ]
  }

  defp phone_guide_gaps(text, lang),
    do: Enum.reject(@phone_guide[lang], &String.contains?(text, &1))

  defp phone_guide_stale(text, lang),
    do: Enum.filter(@phone_stale[lang], &String.contains?(text, &1))

  defp chart_amendment(text) do
    from = "## Amendment 2026-12-09 — The chart language, and the large tiles filled"
    assert text =~ from, "DESIGN.md has no #{from}"
    [_, rest] = String.split(text, from, parts: 2)
    rest
  end

  # The `--chart-*` tokens app.css's chart-language region defines that the
  # amendment does not name.
  defp chart_token_gaps(design) do
    css = File.read!("priv/static/app.css")
    [_, rest] = String.split(css, "/* --- chart language: begin", parts: 2)
    [region, _] = String.split(rest, "/* --- chart language: end --- */", parts: 2)

    ~r/(--chart-[a-z-]+)\s*:/
    |> Regex.scan(region, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.reject(&String.contains?(design, "`#{&1}`"))
  end

  # The marker stands within a few lines after the replaced line.
  defp replaced_after?(text, anchor, date \\ "2026-12-09") do
    case String.split(text, anchor, parts: 2) do
      [_, rest] ->
        rest
        |> String.slice(0, 900)
        |> String.contains?("Replaced by the amendment of #{date}")

      _absent ->
        false
    end
  end

  @narrow_expected [
    "`Widget.units/1`",
    "`data-units`",
    "`@container dashboard (width < 720px)`",
    "`@media (width >= 600px)`",
    "`@container tile (width < 404px)`",
    "`--plot-off-grid`",
    "`Widget.size_switch/1`",
    "`SecurityChart`",
    "`axis: :gutter`",
    "`test/browser/dashboard_widths.js`",
    "`test/browser/dashboard_lists.js`",
    "`test/browser/dashboard_edit.js`",
    "`test/browser/chart_language.js`",
    "1. **A list's count is its size's",
    "2. **A plot off the grid is 56 % of its tile's width high",
    "3. **A table under 440 px of tile is rows",
    "4. **What stands side by side stands one under the other under 440 px of tile",
    "5. **A lone S takes both units",
    "6. **The phone's type",
    "| Abstand zum Hoch (`distance_to_high`) | L |",
    "| Abstand zum Hoch (`distance_to_high`) | XL |",
    "| Erholer nach Crashes (`rebounders`) | L · XL |",
    "| Kennzahlen des Portfolios (`key_figures`) | M |",
    "„52W-Hoch“",
    "„Kurse in EUR“",
    "„bis 3 Monate nach dem Tief des Fensters“",
    "„Volatilität p. a. · tägliche Renditen · 1J“",
    "„Max. Rückgang“",
    "„Risikoadjustierte Rendite“",
    "a section („Zeile“, „Ganz“) keeps its narrow form"
  ]

  @narrow_anchors [
    "The width class picks which one shows; the page never draws both.",
    "### The compact type floor *(ADR-0062 §6; board 06)*",
    "### The three width classes *(ADR-0062 §6; board 06; CSS px stand for the ADR's pt)*",
    "**The compact class sets the families as a phone's home screen**",
    "a hairline between the compact forms.",
    "**In the compact forms** (compact and medium class, 44 px targets)",
    "the ⓘ names the window. The compact forms draw them.",
    "| **Erholer nach Crashes** | the switch in the head (9);",
    "narrower the widgets stand in two columns from a 600 px window and in one column under it.",
    "an L and an XL in the kind's compact form where it has one.",
    "| Abstand zum Hoch (`distance_to_high`) | L · XL |",
    "| Erholer nach Crashes (`rebounders`) | L · XL |",
    "| Kennzahlen des Portfolios (`key_figures`) | M · Zeile |"
  ]

  # User story (Sprint 39 D1; ADR-0062's amendments of 2026-12-08, point 3,
  # and of 2026-12-10; board 02 of ux-design-2026-12-10-sprint39; the
  # Sprint 39 plan's row D1):
  # As the designer or the agent who builds the next widget pass,
  # I want DESIGN.md to carry the three width classes as Sprint 39 built
  # them, board 02's six rules, the size switch in every class, the three
  # tiles' cells and the page sections' axes, with every earlier line that
  # gives a sized tile a compact form marked at its place,
  # so that one spec says how a size arranges itself on a phone, and no
  # older line says a sized tile draws another content there.
  #
  # Acceptance criteria:
  # - DESIGN.md has the amendment of 2026-12-11, „A size in every width
  #   class, and the last large tiles filled“, naming the pairing
  #   (`Widget.units/1`, `data-units`), the class queries, the plot's
  #   off-grid length, the tile query of 404 px, the size switch, the six
  #   rules, the three tiles' cells with their German words, the gutter
  #   axis and the walks that hold them, and saying that a section keeps
  #   its narrow form.
  # - Each earlier line that gives a sized tile a compact form, or the
  #   middle class two columns of them, carries „Replaced by the amendment
  #   of 2026-12-11“ at its place, and so do the content table's three
  #   cells it replaces.
  # - The check's own attack: the tile query written as 440 px, and the
  #   markers taken out, are each named.
  test "DESIGN.md carries the narrow classes, board 02's six rules and the three tiles, and marks the compact forms it replaces" do
    whole = normalized(@design)
    design = narrow_amendment(whole)

    assert narrow_gaps(design) == [], inspect(narrow_gaps(design))
    assert narrow_marker_gaps(whole) == [], inspect(narrow_marker_gaps(whole))

    attack =
      String.replace(
        design,
        "`@container tile (width < 404px)`",
        "`@container tile (width < 440px)`"
      )

    assert "`@container tile (width < 404px)`" in narrow_gaps(attack)

    unmarked = String.replace(whole, "Replaced by the amendment of 2026-12-11", "Amended")
    assert narrow_marker_gaps(unmarked) == @narrow_anchors
  end

  defp narrow_amendment(text) do
    from =
      "## Amendment 2026-12-11 — A size in every width class, and the last large tiles filled"

    assert text =~ from, "DESIGN.md has no #{from}"
    [_, rest] = String.split(text, from, parts: 2)
    rest
  end

  defp narrow_gaps(design), do: Enum.reject(@narrow_expected, &String.contains?(design, &1))

  defp narrow_marker_gaps(whole),
    do: Enum.reject(@narrow_anchors, &replaced_after?(whole, &1, "2026-12-11"))

  @experience "_bmad-output/planning-artifacts/design-language/EXPERIENCE.md"

  @in_place_expected [
    "`data-rows`",
    "`data-rows=\"wide\"`",
    "`data-lead`",
    "`data-label`",
    "`data-name`",
    "`data-none`",
    "440 px",
    "820 px",
    "„Vergrößern“",
    "„Verkleinern“",
    "`:maximize`",
    "`:minimize`",
    "`Widgets.full_form/1`",
    "`Widget.full_item/1`",
    "`?full=<kind><n>`",
    "`max(clamp(160px, 56%, 280px), min(35%, 480px))`",
    "„Ziele bearbeiten →“",
    "„Regeln bearbeiten →“",
    "„Neuer Snapshot →“",
    "„Vergleichen →“",
    "„Wertpapiere prüfen →“",
    "`test/invariants/widget_foot_links_test.exs`",
    "`test/invariants/widget_one_form_own_ids_test.exs`",
    "`test/browser/dashboard_widths.js`",
    "`test/portfolixir_web/live/dashboard_full_size_test.exs`"
  ]

  @in_place_anchors [
    "frame draws a compact form for a section („Zeile“, „Ganz“) only.*",
    "In the compact class each footer link is a 44 px target.",
    "a section's compact form keeps it.*",
    "| **full** | — | its own page |",
    "7. **The footer, one line**",
    "| **Gesamtwert** | S and L the anatomy's figure",
    "**Its compact form is the section's own narrow layout**",
    "the footer's „Ganze Ansicht →“ to the screen.",
    "The sizes are the registry's; `full` (a page of its own) is left out.",
    "| Verrechnungskonten (`cash_accounts`) | S · Zeile |",
    "| Bitcoin-Zyklus (`bitcoin_cycle`) | XL | as L, and the last close",
    "**What stays: a section („Zeile“, „Ganz“) keeps its narrow form**",
    "| Kennzahlen des Portfolios (`key_figures`) | M | **the volatility**"
  ]

  # User story (Sprint 41 D1; ADR-0062's amendment of 2026-12-13, point 1,
  # and its additions of 2026-12-15, points 6 to 8; boards 02 A and 04 A
  # of ux-design-2026-12-13-sprint41; the Sprint 41 plan's row D1):
  # As the designer or the agent who builds the next widget pass,
  # I want DESIGN.md to say how a section arranges itself in the narrow
  # classes, how a widget's full size is drawn and what it draws, how a
  # plot and its table stand, and which link a foot keeps, with every
  # earlier line this makes wrong marked at its place,
  # so that one spec says a section is one content on a phone and a widget
  # stands for itself, and no older line says a section keeps a short form,
  # `full` is a page or a foot leads to another screen.
  #
  # Acceptance criteria:
  # - DESIGN.md has the amendment of 2026-12-16, „A section in every width
  #   class, a widget's full size in place, a foot that leads nowhere
  #   else“, naming the row form's cell attributes and its two tile
  #   widths, the head's control with its icons, the full form and the
  #   full item, the address, the plot's height rule, the five links that
  #   stay, the invariants and the walks that hold them.
  # - Each earlier line that gives a section a compact form, calls `full`
  #   a page, or gives a foot a link to another screen carries „Replaced
  #   by the amendment of 2026-12-16“ at its place.
  # - The check's own attack: a cell attribute left out, and the markers
  #   taken out, are each named.
  test "DESIGN.md carries the section on a phone, the full size in place and the foot's links, and marks what it replaces" do
    whole = normalized(@design)
    design = in_place_amendment(whole)

    assert in_place_gaps(design) == [], inspect(in_place_gaps(design))
    assert in_place_marker_gaps(whole) == [], inspect(in_place_marker_gaps(whole))

    attack = String.replace(design, "`data-none`", "`data-empty`")
    assert "`data-none`" in in_place_gaps(attack)

    unmarked = String.replace(whole, "Replaced by the amendment of 2026-12-16", "Amended")
    assert in_place_marker_gaps(unmarked) == @in_place_anchors
  end

  # User story (Sprint 41 D1; ADR-0062's additions of 2026-12-15, points 6
  # and 7; board 04 A):
  # As the designer or the agent who changes how a dashboard behaves,
  # I want EXPERIENCE.md to say how a widget's full size is opened and left
  # and where a link to a form stays,
  # so that the address, the keys and the focus are one written rule.
  #
  # Acceptance criteria:
  # - EXPERIENCE.md has the amendment of 2026-12-16 naming the address,
  #   „Vergrößern“, „Verkleinern“, Esc, the browser's back, the focus's
  #   way back, that nothing is stored or journaled, the edit mode, an
  #   unknown item, a template, and the links to forms.
  # - The line of 2026-11-26 that leads each section widget's „Ganze
  #   Ansicht →“ to Wealth carries „Replaced by the amendment of
  #   2026-12-16“.
  test "EXPERIENCE.md says how the full size is opened and left, and marks the foot's old way" do
    whole = normalized(@experience)
    from = "## Amendment 2026-12-16 — A widget's full size, opened and left"
    assert whole =~ from, "EXPERIENCE.md has no #{from}"
    [_, amendment] = String.split(whole, from, parts: 2)

    for expected <- [
          "`?full=<kind><n>`",
          "„Vergrößern“",
          "„Verkleinern“",
          "Esc",
          "the browser's back",
          "the focus goes back to its „Vergrößern“",
          "Nothing is stored and nothing is journaled",
          "never shown while the edit mode is open",
          "opens the dashboard as it is",
          "A template's read-only dashboard opens a full size too",
          "„Ziele bearbeiten →“",
          "„Wertpapiere prüfen →“"
        ] do
      assert amendment =~ expected, "EXPERIENCE.md's amendment of 2026-12-16 lacks #{expected}"
    end

    assert replaced_after?(
             whole,
             "each section widget's „Ganze Ansicht →“ leads there.",
             "2026-12-16"
           )
  end

  @foot_gone %{
    en: [
      "\"Full view →\"",
      "\"In Wealth →\"",
      "\"All windows →\"",
      "\"All trades →\"",
      "\"Securities →\"",
      "**In Wealth →**",
      "**All trades →**",
      "compact form",
      "its own page"
    ],
    de: [
      "„Ganze Ansicht →“",
      "„In Vermögen →“",
      "„Alle Fenster →“",
      "„Alle Trades →“",
      "„Wertpapiere →“",
      "**In Vermögen →**",
      "**Alle Trades →**",
      "kompakte Form",
      "eigene Seite"
    ]
  }

  @full_size_said %{
    en: [
      "### The full size",
      "**Enlarge**",
      "**Shrink**",
      "Esc",
      "every row, column and figure",
      "\"Edit targets →\"",
      "\"Check securities →\""
    ],
    de: [
      "### Die volle Größe",
      "**Vergrößern**",
      "**Verkleinern**",
      "Esc",
      "jede Zeile, jede Spalte und jede Zahl",
      "„Ziele bearbeiten →“",
      "„Wertpapiere prüfen →“"
    ]
  }

  # User story (Sprint 41 D1; the Sprint 41 plan's row D1 and D-6):
  # As the operator who reads the handbook or the widget guide, in English
  # or German,
  # I want them to say that a section shows on a phone every row, column
  # and figure it shows at the desk, how a widget opens at its full size
  # and back, and that its foot leads only to a form,
  # so that no page still sends me to a „Ganze Ansicht →“ the widget no
  # longer has.
  #
  # Acceptance criteria:
  # - The handbook's dashboards page has the section „The full size“ /
  #   „Die volle Größe“ with „Enlarge“, „Shrink“ and Esc, and says what a
  #   section shows on a phone and which links stay.
  # - No handbook page of the dashboards, interface page or widget guide
  #   names a removed foot link, a compact form or `full` as a page.
  # - The check's own attack: „Full view →“ put back is named.
  test "the handbook and the widget guide say the full size and the foot, in both languages" do
    pages = %{
      en:
        ~w(docs/handbook/overview-and-dashboards.md docs/guides/widgets.md docs/handbook/interface.md),
      de:
        ~w(docs/de/handbook/overview-and-dashboards.md docs/de/guides/widgets.md docs/de/handbook/interface.md)
    }

    for {lang, paths} <- pages do
      [handbook | _] = paths
      text = normalized(handbook)

      for expected <- @full_size_said[lang],
          do: assert(text =~ expected, "#{handbook} lacks #{expected}")

      for path <- paths, stale <- @foot_gone[lang] do
        refute normalized(path) =~ stale, "#{path} still says #{stale}"
      end
    end

    attack = normalized("docs/handbook/overview-and-dashboards.md") <> " \"Full view →\""
    assert Enum.any?(@foot_gone.en, &String.contains?(attack, &1))
  end

  # User story (Sprint 41 F1 and D1; the contract's entry 39):
  # As the agent that reads the API reference, or the operator who reads
  # it in German,
  # I want the catalogue's `full_form` described and `grid.full` said to
  # open in place,
  # so that I know what a widget's full size draws without reading code.
  test "the API references name full_form and the full size in place" do
    en =
      section(
        "docs/integration/api-and-mcp.md",
        "## Dashboards and widgets (ADR-0062)",
        "## Imports"
      )

    de =
      section(
        "docs/de/integration/api-and-mcp.md",
        "## Dashboards und Widgets (ADR-0062)",
        "## Importe"
      )

    for text <- [en, de], do: assert(text =~ "`full_form`")
    assert en =~ "opened in place on its dashboard"
    assert de =~ "an Ort und Stelle auf seinem Dashboard"
    refute en =~ "a page of its own"
    refute de =~ "eigene Seite"
  end

  defp in_place_amendment(text) do
    from =
      "## Amendment 2026-12-16 — A section in every width class, a widget's full size in place, a foot that leads nowhere else"

    assert text =~ from, "DESIGN.md has no #{from}"
    [_, rest] = String.split(text, from, parts: 2)
    rest
  end

  defp in_place_gaps(design), do: Enum.reject(@in_place_expected, &String.contains?(design, &1))

  defp in_place_marker_gaps(whole),
    do: Enum.reject(@in_place_anchors, &replaced_after?(whole, &1, "2026-12-16"))

  defp content_amendment do
    text = normalized(@design)
    from = "## Amendment 2026-12-03 — One content per size"
    assert text =~ from, "DESIGN.md has no #{from}"
    [_, rest] = String.split(text, from, parts: 2)
    rest
  end

  # What the content table leaves out of the registry: a kind's row with
  # its key and exactly the sizes it offers, `full` left out.
  defp content_table_gaps(text) do
    for kind <- Widgets.kinds(),
        sizes =
          kind.sizes
          |> Enum.reject(&(&1 == "full"))
          |> Enum.map_join(" · ", &if(&1 == "row", do: "Zeile", else: &1)),
        not String.contains?(text, "(`#{kind.key}`) | #{sizes} |"),
        do: {kind.key, sizes}
  end

  # Where a catalogue page and the registry differ: a kind the page has no
  # section of, one the registry does not hold or whose sizes are others,
  # and a source route the page does not name.
  defp catalogue_gaps(page) do
    sections = sections(page)
    registered = Map.new(Widgets.kinds(), &{&1.key, sizes(&1)})

    for({key, _sizes} <- registered, not is_map_key(sections, key), do: {key, :missing}) ++
      for({key, sizes} <- sections, registered[key] != sizes, do: {key, sizes}) ++
      for(
        kind <- Widgets.kinds(),
        route <- kind.source.routes,
        not String.contains?(page, route),
        do: {kind.key, route}
      )
  end

  # Each section's kind and the sizes it says the kind takes, from the line
  # under its heading: "`total_value` · sizes S, M, L".
  defp sections(page) do
    for [_, key, sizes] <- Regex.scan(~r/^`(\w+)` · (?:sizes|Größen) (.+)$/mu, page), into: %{} do
      {key,
       sizes |> String.split(", ") |> Enum.map(&if(&1 in ~w(Row Zeile), do: "row", else: &1))}
    end
  end

  # The full size opens in place and stands in no layout.
  defp sizes(kind), do: Enum.reject(kind.sizes, &(&1 == "full"))

  defp linked_pictures(page) do
    ~r{/assets/widgets/([^\s"')]+)} |> Regex.scan(page, capture: :all_but_first) |> List.flatten()
  end

  defp picture_gap(held, pictures) do
    held = Enum.uniq(held)
    gap = [left_over: Enum.sort(held -- pictures), missing: pictures -- held]
    for {what, [_ | _] = names} <- gap, do: {what, names}
  end
end
