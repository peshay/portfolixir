defmodule Portfolixir.DashboardsDocsTest do
  # What the pages for readers and agents and the design documents say about
  # the dashboards, held to the registry, the server and the stylesheet where
  # there is something to hold them to. A sentence that must stand or be gone
  # is a row of `DocsHandbook.states!/1`, whose own test shows that a missing
  # and a stale one are each named.
  use ExUnit.Case, async: true

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.DocsHandbook
  alias Portfolixir.LibSource

  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @guide "docs/guides/widgets.md"
  @guide_de "docs/de/guides/widgets.md"

  @design "_bmad-output/planning-artifacts/design-language/DESIGN.md"
  @experience "_bmad-output/planning-artifacts/design-language/EXPERIENCE.md"
  @i63_readme "_bmad-output/planning-artifacts/design-language/mockups/ux-design-2026-12-03-sprint33-i63/README.md"

  # What both references say in the same words.
  @api_says [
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
    "\"code\": \"stale\"",
    # The arrangement on request (Sprint 32 E3).
    "`\"arrange\": \"push\"`",
    "`arrange`",
    "`arranged_index`",
    # The families, the fixed row and the reading of older layouts (E4).
    "`S` 3 × 2",
    "`M` 6 × 2",
    "`L` 6 × 4",
    "`XL` 12 × 4",
    "`row_height`",
    "`size_rule`",
    "S → S, W → M, M → L, T → L, L → XL",
    # What a widget's full size draws (Sprint 41 F1).
    "`full_form`",
    # What a widget shows, the size it opens in and what it begins with there
    # (Sprint 46 V1).
    "`description`",
    "`default_size`",
    "`begins_with`"
  ]

  # User story (Sprint 31 D2; FR-60, ADR-0062 §8; the coverage rule):
  # As the agent that reads the API reference, or the operator who reads it
  # in German,
  # I want the widget catalogue, the dashboard routes and the four tools
  # described with their payloads, every refusal and a worked example,
  # so that I can compose a dashboard without reading code, and know that a
  # dashboard holds no figure.
  #
  # Acceptance criteria:
  # - The API references (EN, DE) have a dashboards section naming the seven
  #   routes; the catalogue's keys; the template read template:<key>; in_menu
  #   and read_only; lock_version and the 409 with errors.stored; dry_run and
  #   would_remove; errors.layout_item with its reasons;
  #   too_many_dashboards; the 401, 404 and 422; and the four tools with
  #   their profiles.
  # - The reasons are those a refused layout can carry, every one of them:
  #   `Layout.message/1` has a clause for each, and a refusal goes through it.
  # - They say that a layout goes back as read: an item's title and source
  #   are ignored on write.
  # - They name `arrange` "push" and `arranged_index` on the replace and on
  #   the MCP put, and say that without them an overlap is still refused.
  # - They name the four families with their columns and rows, the fixed row,
  #   the size rule and how a Sprint 31 layout is read; W is no size any more.
  # - They name `full_form` and say that the full size opens in place, not as
  #   a page; and `description`, `default_size` and `begins_with`, by which a
  #   kind is chosen and placed.
  test "the API references describe the dashboards and widgets, in English and German" do
    api_says = @api_says ++ for(reason <- refusal_reasons(), do: "`#{reason}`")

    DocsHandbook.states!([
      {@api,
       under: "## Dashboards and widgets (ADR-0062)",
       says:
         api_says ++
           [
             "a dashboard deletes nothing else",
             "never written",
             "in every profile",
             "a write ignores an item's `title` and `source`",
             "without them an overlap is still refused with `422`",
             "`portfolixir.dashboards.put` takes `arrange` and `arranged_index`",
             "small, medium, large and extra large",
             "opened in place on its dashboard"
           ],
       gone: ["`W` 6 × 1", "a page of its own"]},
      {@api_de,
       under: "## Dashboards und Widgets (ADR-0062)",
       says:
         api_says ++
           [
             "Ein Dashboard löscht nichts anderes",
             "nie geschrieben",
             "in jedem Profil",
             "Ein Schreibzugriff übergeht `title` und `source`",
             "ohne sie wird eine Überlappung weiterhin mit `422` abgelehnt",
             "`portfolixir.dashboards.put` nimmt `arrange` und `arranged_index`",
             "klein, mittel, groß und extra groß",
             "an Ort und Stelle auf seinem Dashboard"
           ],
       gone: ["`W` 6 × 1", "eigene Seite"]}
    ])
  end

  # The reasons a refused layout can carry: the clauses of `Layout.message/1`.
  defp refusal_reasons do
    layout = "lib/portfolixir/dashboards/layout.ex" |> File.read!() |> LibSource.parse!()

    for {name, head, _body} <- LibSource.defs(layout), name == :message do
      {:message, _meta, [reason]} = head
      true = is_atom(reason)
      reason
    end
  end

  # Acceptance criteria:
  # - The worked example's body, in each language, is a layout the server
  #   accepts as it stands (no view is named, so no table is read).
  test "the worked example is a layout the server accepts" do
    for path <- [@api, @api_de] do
      [body] =
        Regex.run(
          ~r/POST \/api\/v1\/dashboards\n[^{]*(\{"dashboard".*?\]\}\})\n```/s,
          DocsHandbook.read!(path),
          capture: :all_but_first
        )

      %{"dashboard" => %{"layout" => layout}} = Jason.decode!(body)
      assert {^path, {:ok, [_, _, _]}} = {path, Dashboards.validate_layout(layout)}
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
    for path <- [@guide, @guide_de],
        do: assert({path, catalogue_gaps(DocsHandbook.read!(path))} == {path, []})

    page = DocsHandbook.read!(@guide)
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
      for path <- [@guide, @guide_de], do: {path, linked_pictures(DocsHandbook.read!(path))}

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

  # User story (Sprint 34 D1 and Sprint 38 D1; ADR-0062's amendments of
  # 2026-11-25, 2026-12-03 and 2026-12-08):
  # As the designer or the agent who builds the next widget pass,
  # I want DESIGN.md's tables to hold what the code holds,
  # so that one spec says which sizes a kind takes, how large each is and
  # which tokens draw a chart.
  #
  # Acceptance criteria:
  # - The size table states the family, the columns and the rows of every
  #   size of the grid.
  # - The amendment of 2026-12-03 has a row for every kind the registry
  #   holds, naming its key and exactly the sizes it offers (`full` left
  #   out, `row` written „Zeile“).
  # - The amendment of 2026-12-09 names every `--chart-*` token that
  #   app.css's chart-language region defines.
  # - The checks' own attacks: a row that names one size too few, and a token
  #   left out, are named.
  test "DESIGN.md's tables hold the registry's sizes and the stylesheet's chart tokens" do
    sizes = Enum.filter(Widgets.sizes(), &Widgets.family/1)
    assert sizes == ["S", "M", "L", "XL"]

    DocsHandbook.states!([
      {@design,
       says:
         for size <- sizes do
           {:ok, {columns, rows}} = Widgets.dimensions(size)
           "| **#{size}** | #{Widgets.family(size)} | #{columns} × #{rows} |"
         end}
    ])

    contents =
      DocsHandbook.section!(@design, "## Amendment 2026-12-03 — One content per size", " ## ")

    assert content_table_gaps(contents) == []

    one_size_less = String.replace(contents, "(`due`) | S · M |", "(`due`) | S |")
    assert content_table_gaps(one_size_less) == [{"due", "S · M"}]

    charts =
      DocsHandbook.section!(@design, "## Amendment 2026-12-09 — The chart language", " ## ")

    assert chart_token_gaps(charts) == []

    one_token_less = String.replace(charts, "`--chart-band`", "`--chart-gone`")
    assert chart_token_gaps(one_token_less) == ["--chart-band"]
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

  # The `--chart-*` tokens app.css's chart-language region defines that the
  # amendment does not name.
  defp chart_token_gaps(design) do
    css = File.read!("priv/static/app.css")
    [_, rest] = String.split(css, "/* --- chart language: begin", parts: 2)
    [region, _] = String.split(rest, "/* --- chart language: end --- */", parts: 2)

    ~r/(--chart-[\w-]+)\s*:/
    |> Regex.scan(region, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.reject(&String.contains?(design, "`#{&1}`"))
  end

  # An amendment of a design document: its heading's start, the date its
  # markers name, what it says, and the earlier lines it replaces.
  @amendments [
    # Sprint 34 D1: one content per size.
    {@design, "## Amendment 2026-12-03 — One content per size", "2026-12-03",
     says: [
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
     ],
     replaces: []},
    # Sprint 38 D1: how a plot is drawn, and the large tiles' cells.
    {@design, "## Amendment 2026-12-09 — The chart language, and the large tiles filled",
     "2026-12-09",
     says: [
       "`PortfolixirWeb.Components.ChartPlot.course/1`",
       "`ChartPlot.frame/1`",
       "`PlotSpanLabels`",
       "`PlotNames`",
       "`ChartAxis.plot_ticks/3`",
       "`ChartAxis.plot_log_ticks/3`",
       "`test/invariants/chart_language_css_test.exs`",
       "`test/browser/chart_language.js`",
       "`@container tile`"
     ],
     replaces: [
       "at `fill-opacity: 0.75`, a little lighter)",
       "`.stack-band` fills at `fill-opacity: 0.8`",
       "its swatches sit at `opacity: 0.8`",
       "### ② The stacked chart's gutter",
       "„Gesamtwert“ at L and „Verkaufsrückblick“ as „Zeile“ draw the whole note.",
       "| Crash-Chart (`crash_chart`) | L · XL · Zeile |",
       "| Bitcoin-Zyklus (`bitcoin_cycle`) | L · XL · Zeile |",
       "**Not built yet:**"
     ]},
    # Sprint 39 D1: board 02's six rules, the three tiles' cells, and a sized
    # tile's compact form gone.
    {@design,
     "## Amendment 2026-12-11 — A size in every width class, and the last large tiles filled",
     "2026-12-11",
     says: [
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
     ],
     replaces: [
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
     ]},
    # Sprint 41 D1: a section is one content on a phone, `full` is no page, and
    # a foot leads to no other screen.
    {@design,
     "## Amendment 2026-12-16 — A section in every width class, a widget's full size in place, a foot that leads nowhere else",
     "2026-12-16",
     says: [
       "`data-rows`",
       "`data-rows=\"wide\"`",
       "`data-lead`",
       "`data-label`",
       "`data-name`",
       "`data-none`",
       "440 px",
       "856 px",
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
     ],
     replaces: [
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
     ]},
    # Sprint 43 D1: a section per change of the sprint; a cell, a list or a
    # sentence one of them replaced says so.
    {@design, "## Amendment 2026-12-31 — „Kennzahlen“ draws what the wealth consists of",
     "2026-12-31",
     says: [
       "**S** lists four classes",
       "**M** lists seven classes",
       "„n weitere Klassen“",
       "„Anteil am Gesamtwert“",
       "`CategoryColors.asset_class/2`"
     ],
     replaces: [
       "| Kennzahlen (`wealth_key_figures`) | S · M · Zeile |",
       "**„Kennzahlen“ overlaps „Gesamtwert“** at S and M"
     ]},
    {@design, "## Amendment 2026-12-31 — A band that can still move says „vorläufig“",
     "2026-12-31",
     says: [
       "„offen · vorläufig“",
       "„ab Tief bisher ‹Monat›“",
       "„Hoch bisher,",
       "„Bänder und ihre Teile“",
       "`test/browser/cycle_card.js`"
     ],
     replaces: []},
    {@design, "## Amendment 2026-12-31 — „Ansicht merken“ beside a section's switches",
     "2026-12-31", says: ["`.widget__keep`", "`test/browser/dashboard_period.js`"], replaces: []},
    {@design, "## Amendment 2026-12-31 — „Allokation und Drift“ opens a category in place",
     "2026-12-31",
     says: [
       "„‹ Alle“",
       "„anteilig“",
       "„4 von 12 Zeilen“",
       "**`test/browser/dashboard_drift.js`**"
     ],
     replaces: []},
    # Sprint 41 D1: the address, the keys and the focus are one written rule.
    {@experience, "## Amendment 2026-12-16 — A widget's full size, opened and left", "2026-12-16",
     says: [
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
     ],
     replaces: ["each section widget's „Ganze Ansicht →“ leads there."]},
    # Sprint 43 D1: what a press keeps, opens and leaves alone.
    {@experience, "## Amendment 2026-12-31 — A section keeps its view, a category opens in place",
     "2026-12-31",
     says: [
       "**A switch alone stores nothing.**",
       "„Ansicht merken“",
       "**The focus goes to the way back**",
       "never stored, journaled or in the",
       "„Alle Zeilen anzeigen“",
       "„nur Anzeige, kein Auftrag“",
       "„vorläufig“ comes and goes with the stored closes"
     ],
     replaces: []}
  ]

  # User story (Sprints 34, 38, 39 and 41, each plan's row D1; ADR-0062's
  # amendments of 2026-11-25 to 2026-12-13):
  # As the designer or the agent who builds the next plot or the next widget
  # pass,
  # I want DESIGN.md and EXPERIENCE.md to carry each amendment as it was
  # built, with every earlier line it makes wrong marked at its place,
  # so that one spec says how a widget looks and behaves, and no older line
  # says otherwise unmarked.
  #
  # Acceptance criteria:
  # - Each amendment names what it brought: its attributes, components,
  #   rules, words and the gates and walks that hold them.
  # - Each earlier line it replaces carries „Replaced by the amendment of
  #   ‹date›“ at its place: before the next line the same amendment replaces.
  # - The check's own attack: each line is named once its own markers are gone,
  #   whatever its neighbours carry.
  test "the design documents carry each amendment, and mark the lines it replaces" do
    DocsHandbook.states!([
      # The size rule of 2026-11-25 and the line of it that did not last.
      {@design,
       says: [
         "Every row is a fixed 7rem",
         "A size that adds nothing readable is not offered.",
         "### Each size shows more of the same, never something else *(replaced by the amendment of 2026-12-03"
       ]}
    ])

    for {path, heading, date, content} <- @amendments do
      [says: terms, replaces: lines] = content
      amendment = amendment!(path, heading)
      assert {heading, Enum.reject(terms, &String.contains?(amendment, &1))} == {heading, []}

      document = DocsHandbook.text!(path)
      assert {heading, unmarked(document, lines, date)} == {heading, []}

      for line <- lines do
        own = stretch(document, line, lines)
        bare = String.replace(own, marker(date), "Amended")
        attack = String.replace(document, line <> own, line <> bare, global: false)
        assert unmarked(attack, lines, date) == [line]
      end
    end
  end

  # The amendment `heading` opens, up to the next one; the newest ends with its
  # document.
  defp amendment!(path, heading) do
    case path |> DocsHandbook.text!() |> String.split(heading, parts: 2) do
      [_before, rest] -> rest |> String.split(" ## ", parts: 2) |> hd()
      _absent -> flunk("#{path} has no section #{heading}")
    end
  end

  defp marker(date), do: "Replaced by the amendment of #{date}"

  defp unmarked(document, lines, date),
    do: Enum.reject(lines, &(stretch(document, &1, lines) =~ marker(date)))

  # What follows `line`, a few lines long and no further than the next of
  # `lines`; empty when the document does not hold it.
  defp stretch(document, line, lines) do
    case String.split(document, line, parts: 2) do
      [_before, rest] -> rest |> String.split(lines, parts: 2) |> hd() |> String.slice(0, 900)
      _absent -> ""
    end
  end

  # Acceptance criteria (Sprint 34 D1):
  # - The I63 boards' README keeps its file list and, in place of its content
  #   table, links DESIGN.md's amendment of 2026-12-03: no row of a table names
  #   a kind any more, by its key or by its German title.
  # - The check's own attack: a row that names a kind by its title alone.
  test "the I63 boards' README points at DESIGN.md's content table" do
    DocsHandbook.states!([
      {@i63_readme,
       says: [
         "`02-inhalt-je-groesse.html`",
         "`kinds.js`",
         "`build.js`",
         "`render.js`",
         "](../../DESIGN.md)",
         "One content per size, a row's shared lines"
       ]}
    ])

    readme = DocsHandbook.read!(@i63_readme)
    assert kinds_in_rows(readme) == []

    attack = readme <> "\n| Datenqualität | ● | **+** | ● |\n"
    assert kinds_in_rows(attack) == ["data_quality"]
  end

  # The kinds a row of a Markdown table names, by key or as a cell.
  defp kinds_in_rows(text) do
    rows = text |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "|"))

    for kind <- Widgets.kinds(),
        names = ["`#{kind.key}`", "| #{german_title(kind.key)} |"],
        Enum.any?(rows, &String.contains?(&1, names)),
        do: kind.key
  end

  defp german_title(key),
    do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> Widgets.title(key) end)

  # User story (Sprints 34, 38, 39 and 41, each plan's row D1):
  # As the operator who reads the handbook or the widget guide, in English or
  # German, at the desk or on a phone,
  # I want them to say what each size shows, how a chart reads, what a widget
  # does on a phone, how it opens at its full size, and how a dashboard is
  # renamed and deleted, the two languages saying the same,
  # so that the pages match the screen, and none still describes a form, a
  # link or a page the widgets no longer have.
  #
  # Acceptance criteria:
  # - The handbook says how a dashboard is renamed (the field „Name“) and
  #   deleted (the dialog, a starter not coming back), and has the section
  #   „The full size“ with „Enlarge“, „Shrink“, Esc and the links that stay.
  # - The widget guide says what each size shows; how a chart reads: the
  #   course, the parts, the marked span, the values and dates, the signed
  #   bar and the privacy mode; what the rebuilt large tiles show; and what a
  #   size shows on a phone, how to resize and move a widget there.
  # - No page says that a size shows more of the same or a compact form, that
  #   a large tile is still to come, or names a removed foot link or `full` as
  #   a page.
  test "the handbook and the widget guide say what a widget shows and does, in both languages" do
    foot_gone = [
      "\"Full view →\"",
      "\"In Wealth →\"",
      "\"All windows →\"",
      "\"All trades →\"",
      "\"Securities →\"",
      "**In Wealth →**",
      "**All trades →**",
      "compact form",
      "its own page"
    ]

    foot_gone_de = [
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

    DocsHandbook.states!([
      # Renamed and deleted, one content per size (Sprint 34).
      {"docs/product-documentation.md",
       says: [
         "**Rename and delete** (Sprint 34)",
         "**Name**",
         "1 to 60 characters",
         "**Delete dashboard …**",
         "a starter you delete does not come back",
         "**One content per size** (Sprint 34;"
       ],
       gone: ["Each size shows more of the same", "shows its short form too"]},
      {"docs/de/product-documentation.md",
       says: [
         "**Umbenennen und löschen** (Sprint 34)",
         "**Name**",
         "1 bis 60 Zeichen",
         "**Dashboard löschen …**",
         "ein gelöschtes Start-Dashboard kommt nicht wieder",
         "**Ein Inhalt je Größe** (Sprint 34;"
       ],
       gone: ["Jede Größe zeigt mehr vom Gleichen", "seine Kurzform, eine Zahl und eine Zeile"]},
      {@guide, says: ["## What each size shows"]},
      {@guide_de, says: ["## Was jede Größe zeigt"]},
      # How a chart reads, and the large tiles (Sprint 38).
      {@guide,
       says: [
         "## How a chart reads",
         "A **course** is one line in your accent colour",
         "**Parts of a whole**",
         "A **marked span**",
         "The **values** stand beside the chart",
         "A **signed bar**",
         "In the **privacy mode** an axis of amounts keeps its lines and shows no value.",
         "since Sprint 39 \"Distance to high\" L and \"Risk figures\" M do too",
         # „Dips und Crashes“ as a list of falls (Sprint 46 C2).
         "a bar in two parts on one scale for the list",
         "the dates of the high, the low and the recovery",
         "One that still runs says so and has no recovery",
         "**L** and **XL** as many as fit whole, and how many more there are",
         # Dips beside crashes (Sprint 44 C1).
         "a crash from 10 % below the last high, a dip from 5 %",
         "\"From 5% · From 10%\" leaves the dips out",
         "stacked chart by category at the tile's full height beside its legend table"
       ],
       gone: ["do not draw everything their size is planned to show yet"]},
      {@guide_de,
       says: [
         "## Wie ein Chart sich liest",
         "Ein **Verlauf** ist eine Linie in Ihrer Akzentfarbe",
         "**Teile eines Ganzen**",
         "Eine **markierte Spanne**",
         "Die **Werte** stehen neben dem Chart",
         "Ein **Balken mit Vorzeichen**",
         "Im **Privatsphäre-Modus** behält eine Achse in Beträgen ihre Linien und zeigt keinen Wert.",
         "seit Sprint 39 auch „Abstand zum Hoch“ L und „Risiko-Kennzahlen“ M",
         "als zweiteiliger Balken auf einer Skala für die Liste",
         "die Daten von Hoch, Tief und Erholung",
         "Einer, der noch läuft, sagt das und hat keine Erholung",
         "**L** und **XL** so viele, wie ganz passen, und wie viele es noch sind",
         "ab 10 % unter dem letzten Hoch ein Crash, ab 5 % ein Dip",
         "Der Schalter „Ab 5 % · Ab 10 %“ lässt die Dips weg",
         "gestapelte Chart nach Kategorien in der vollen Höhe der Kachel neben seiner Legendentabelle"
       ],
       gone: ["zeichnen noch nicht alles, was ihre Größe zeigen soll"]},
      # On a phone, and the last three large tiles (Sprint 39).
      {@guide,
       says: [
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
         # „Dips im Vergleich“ (Sprint 44 W3).
         "On a phone each security's name has a line to itself",
         "**M** the volatility as its figure",
         "\"Volatility p. a. · daily returns · 1Y\""
       ],
       gone: [
         "show their compact form",
         "follow in the next widget pass",
         "L the total and its change",
         "on a phone L draws the same",
         "On a phone, the windows as a list.",
         "keeps its section's own narrow layout"
       ]},
      {@guide_de,
       says: [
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
         # „Dips im Vergleich“ (Sprint 44 W3).
         "Auf dem Telefon hat der Name eines Wertpapiers eine Zeile für sich",
         "**M** die Volatilität als Zahl",
         "„Volatilität p. a. · tägliche Renditen · 1J“"
       ],
       gone: [
         "zeigen ihre kompakte Form",
         "folgen im nächsten Durchgang",
         "L die Summe und ihre Veränderung",
         "auf dem Telefon zeigt L denselben",
         "Auf einem Telefon die Fenster als Liste.",
         "behält die schmale Form ihres Abschnitts"
       ]},
      # The parts of the wealth, a level opened in place, a kept view and a band
      # that can still move (Sprint 43).
      {@guide,
       says: [
         "**Keep view**",
         "**A category opens in place** (Sprint 43).",
         "**A tile draws whole rows only**",
         "the next top is also reckoned from the low so far",
         "S and M do not state the total"
       ],
       gone: [
         "largest drifts one level down",
         "are the page's, never stored",
         "**S** draws the total and its split"
       ]},
      {@guide_de,
       says: [
         "**Ansicht merken**",
         "**Eine Kategorie öffnet sich an Ort und Stelle** (Sprint 43).",
         "**Eine Kachel zeichnet nur ganze Zeilen**",
         "rechnet das nächste Top auch ab dem Tief bisher",
         "S und M nennen den Gesamtwert nicht"
       ],
       gone: [
         "größten Abweichungen eine Ebene tiefer",
         "gehören der Seite und werden nie gespeichert",
         "**S** zeichnet den Gesamtwert und seine Aufteilung"
       ]},
      {"docs/handbook/overview-and-dashboards.md",
       says: [
         "**A performance section keeps its view** (Sprint 43;",
         "choose **% (TTWROR)** and **Total** and press **Keep view** again",
         "### What the wealth consists of",
         "### A category opened in place",
         "Which level is open is never stored"
       ],
       gone: ["largest drifts one level down", "for this page only; the benchmark picker"]},
      {"docs/de/handbook/overview-and-dashboards.md",
       says: [
         "**Ein Abschnitt Wertentwicklung merkt sich seine Ansicht** (Sprint 43;",
         "wähle **% (TTWROR)** und **Gesamt** und drücke **Ansicht merken** noch einmal",
         "### Woraus das Vermögen besteht",
         "### Eine Kategorie an Ort und Stelle geöffnet",
         "Welche Ebene offen ist, wird nie gespeichert"
       ],
       gone: [
         "größten Abweichungen eine Ebene tiefer",
         "nur für diese Seite; die Benchmark-Auswahl"
       ]},
      {"docs/handbook/securities.md",
       says: [
         "##### The next top's band can still move",
         "the **high so far**",
         "**On a dashboard.** The widget **Bitcoin cycle** draws the first security"
       ],
       gone: [
         "once the running cycle's low is final",
         "Every security with the view gets a card"
       ]},
      {"docs/de/handbook/securities.md",
       says: [
         "##### Das Band des nächsten Tops kann sich noch bewegen",
         "das **Hoch bisher**",
         "**Auf einem Dashboard.** Das Widget **Bitcoin-Zyklus** zeichnet das erste Wertpapier"
       ],
       gone: [
         "sobald das Tief des laufenden Zyklus endgültig ist",
         "Jedes Wertpapier mit der Ansicht bekommt in der Übersicht eine Karte"
       ]},
      # The full size, and what a foot still links (Sprint 41).
      {"docs/handbook/overview-and-dashboards.md",
       says: [
         "### The full size",
         "**Enlarge**",
         "**Shrink**",
         "Esc",
         "every row, column and figure",
         "\"Edit targets →\"",
         "\"Check securities →\""
       ],
       gone: foot_gone},
      {@guide, gone: foot_gone},
      {"docs/handbook/interface.md", gone: foot_gone},
      {"docs/de/handbook/overview-and-dashboards.md",
       says: [
         "### Die volle Größe",
         "**Vergrößern**",
         "**Verkleinern**",
         "Esc",
         "jede Zeile, jede Spalte und jede Zahl",
         "„Ziele bearbeiten →“",
         "„Wertpapiere prüfen →“"
       ],
       gone: foot_gone_de},
      {@guide_de, gone: foot_gone_de},
      {"docs/de/handbook/interface.md", gone: foot_gone_de}
    ])
  end
end
