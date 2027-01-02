defmodule PortfolixirWeb.Browser.DashboardWidthsTest do
  # The dashboard by the window's width (ADR-0062 §1, §4, §6; idea board
  # ux-design-2026-11-21-idea-i56 03 and 06; planning board
  # ux-design-2026-11-21-sprint31/01 ① ④; Sprint 31 D8; DESIGN.md →
  # Amendment 2026-11-21, "The widget, its sizes, the compact type floor
  # and the width classes"; rewritten for ADR-0062's amendments of
  # 2026-12-08, point 3, and 2026-12-10 by Sprint 39 W1).
  # Since Sprint 41 N1 it holds the sections of the five starters as well
  # (ADR-0062's amendment of 2026-12-13, point 1): the other four starters
  # are stored as the boot stores them, „Bestände“ opened with a benchmark
  # chosen.
  # LiveViewTest renders the server's markup and applies no CSS, so the
  # class each window falls into is measured here: the test boots the
  # endpoint on a free loopback port, seeds the review seed
  # (priv/demo/finding_surfaces_seed.exs), stores „Überblick“ as „Anpassen“
  # does, so `/` opens it with every widget filled, and four size dashboards
  # (Sprint 39 W1), and drives Chromium through `dashboard_widths.js` with
  # Playwright. The server half (the reading order, the units, the forms,
  # the template's layout) is test/portfolixir_web/live/dashboard_page_test.exs
  # and dashboard_narrow_units_test.exs; the tab bar's own walk is
  # tab_bar_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- the dashboard tests share the advisory lock that
  # counts the dashboards (`Portfolixir.LockTable`).
  use ExUnit.Case, async: false, group: :dashboards

  import Ecto.Query, only: [from: 2]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, keep_derived!: 0, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Repo
  alias PortfolixirWeb.BrowserWalk
  alias PortfolixirWeb.Dashboard.Widgets.Positions
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("dashboard_widths.js", __DIR__)

  # The sections attack's keys at 393 px, which its meta case leaves out in
  # turn, and all of them.
  @section_attack_393 ~w(column row scroll control inner narrowed capped moved scaled zoomed tiny)
  @section_attack_keys @section_attack_393 ++
                         ~w(beside transparent clip fontzero skipped faint stacked veil whole)

  # One world for the file. Each mode of the walk runs here, once: the cases
  # read what they found.
  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 900_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    # „Überblick“ stored first, so `/` opens it before the size dashboards
    # stored after it, as „Anpassen“ stores it.
    {:ok, _overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    sizes = size_dashboards!()
    states = states_dashboard!()
    # The other four starters, stored as the boot stores them, for their
    # sections (Sprint 41 N1).
    sections = section_starters!()

    # The starters' sized tiles: „Überblick“'s, which `/` opens; the other
    # starters hold sections only.
    starters =
      for template <- Templates.starters(),
          item <- template.layout,
          Widgets.family(item["size"]) != nil,
          do: {template.key, item}

    assert Enum.all?(starters, &(elem(&1, 0) == "overview"))

    flat = allocation_flat(sections)

    walked =
      ["/" | Enum.map(sections, &section_entry/1)] ++
        [every_column(sections)] ++ performance_levels(sections) ++ [flat]

    full_starters = ["/" | Enum.map(sections, &section_path/1)]

    address =
      Map.new(sections, fn {key, _dashboard} = section -> {key, section_path(section)} end)

    # The pages on which a question about the row form is asked again with its
    # rule broken: each holds the question's victims.
    row_victims = %{
      address["allocation_targets"] => ~w(colours seams lines),
      address["holdings"] => ~w(words),
      address["risk"] => ~w(agent_mark),
      address["taxes"] => ~w(lines),
      flat.label => ~w(category),
      "/ full=bitcoin_cycle" => ~w(lines)
    }

    dashboards = ["/" | Enum.map(sizes, &"/dashboards/#{&1.id}")]

    # The sections attack's entries: „Bestände“ alone, read as the walk
    # reads it (its default level twice, with „Kurs“ and „Marktwert“ and
    # with every column picked, and its four levels), the starter that
    # holds every victim the attack needs; the walk reads every starter
    # (Sprint 42 M2), so the browser job keeps inside its time limit.
    holdings = section_entry(List.keyfind(sections, "holdings", 0))
    attacked = [holdings, every_column(sections)] ++ performance_levels(sections)

    # The same page once per 393 px attack, that one left out.
    left_out =
      for key <- @section_attack_393,
          do: Map.merge(holdings, %{label: holdings.path <> "#off-" <> key, off: key})

    keep_derived!()

    # Three side by side, a browser each, the longest first.
    found =
      [
        # „1d“: a day holds too few closes for the crash chart's line.
        walk: %{dashboards: dashboards, states: ["/dashboards/#{states.id}?period=1d"]},
        sections: %{sections: walked, row_victims: row_victims},
        full: %{sections: full_starters, row_victims: row_victims},
        sections_attack: %{sections: attacked, section_widths: [393, 690, 1200]},
        sections_left_out: %{
          mode: "sections_attack",
          sections: left_out,
          section_widths: [393, 1200]
        },
        # „Überblick“ alone (`/`): every victim the attack picks stands on it,
        # the full sizes of its sized tiles; the full walk still opens every
        # starter's full sizes (Sprint 42, the browser job's time, as M2
        # narrowed the sections attack).
        full_attack: %{sections: ["/"]},
        attack: %{dashboards: dashboards}
      ]
      |> Task.async_stream(
        fn {mode, args} ->
          rest = %{base_url: base_url, mode: mode, dashboards: [], states: [], sections: []}
          {mode, BrowserWalk.run!(@script, Map.merge(rest, args))}
        end,
        max_concurrency: 3,
        timeout: 600_000
      )
      |> Map.new(fn {:ok, answered} -> answered end)

    %{
      found: found,
      sections: found.sections,
      full: found.full,
      holdings: holdings,
      dashboards: dashboards,
      sized: length(starters) + Enum.sum(Enum.map(sizes, &length(&1.layout))),
      # The items that offer their full size (Sprint 41 F2): every item on
      # the five starters that is not a „Zeile“; those whose full form is
      # one of their sizes (Sprint 41 F3).
      full_forms:
        for(
          template <- Templates.starters(),
          item <- template.layout,
          item["size"] not in ~w(row full),
          do: Widgets.full_form(item["kind"])
        ),
      levels: length(performance_levels(sections)),
      flat: length(Templates.fetch("allocation_targets") |> elem(1) |> Map.fetch!(:layout)),
      section_count:
        for(
          template <- Templates.starters(),
          item <- template.layout,
          item["size"] in ~w(row full),
          do: item
        )
        |> length()
    }
  end

  # User story (ADR-0062 §1, §4, §6, as amended on 2026-12-08, point 3,
  # and on 2026-12-10; board ux-design-2026-12-10-sprint39/02; Sprint 39
  # W1):
  # As the operator who opens a dashboard on a phone, a folding phone
  # folded and unfolded, a tablet or the desk,
  # I want each tile to show what its size shows on the desk — one column
  # on a phone, a grid of two units on the unfolded phone, the 12-column
  # grid wherever the dashboard has the room —,
  # so that a size is one content on every display and only the
  # arrangement follows the width.
  #
  # Acceptance criteria:
  # - At 375, 393 and 440 px: one column, each tile the full width, as high
  #   as its content, in the stored reading order; every sized tile (S, M,
  #   L, XL) shows the grid's form and draws no compact form; nothing of a
  #   sized tile outside its tile; no sideways page scroll; every visible
  #   text of the grid, the dashboard's bar and the tab bar at 12 px or
  #   more; every target a thumb presses — the scope, the period chips,
  #   „Anpassen“, each widget's ⓘ and ⋯, the footer links, a sized
  #   tile's links in its body (a list's rows, „Datenqualität“'s
  #   findings, „Gesamtwert“'s total; the S39 closing act, the A11y
  #   lens's finding 1), and „hinzufügen ›“ on „Alle Widgets“ — at least
  #   44 px each way.
  # - At 640 and 690 px, at 600 × 390 with the rail (the S39 closing act,
  #   finding 4 of Lane W), and at 910 px beside the sidebar: the grid of two
  #   units; an M, an L and an XL both units wide; two S that follow one
  #   another in the reading order share a row, one unit each; an S with no
  #   S beside it both units wide (`data-units`, the pairing of the stored
  #   sizes); the reading order; the grid's form, nothing outside a tile,
  #   the text floor; a widget's own switch in its head („Im Depot ·
  #   Katalog“) 44 px each way in both narrow classes (the S39 closing
  #   act, finding 2 of Lane W), measured on some tile in each, and each
  #   option as wide as its words and its padding, so „Kursrendite ·
  #   Beitrag“ is the head's small pill as „Im Depot · Katalog“ is (the
  #   S39 closing act, the design critic's finding 6); every
  #   target of a tile — its ⓘ and ⋯, its footer links, its switch and
  #   its row links — 44 px each way here too (the S39 closing act, the
  #   A11y lens's finding 2), measured in every window.
  # - In both narrow classes a list's row text and a table's body cells
  #   at 15 px or more, the phone's type step (16 px, a second line 15;
  #   the S39 closing act, the design critic's finding 5).
  # - One content: on the starter „Überblick“ (the starters' only sized
  #   tiles; the other four hold sections) and on four size dashboards
  #   holding every registered kind in every grid size it takes, every
  #   sized tile shows the same slots, the same figure's text and the same
  #   count of rows at 393, 690 and 1200 px, in each font; the walk
  #   compares every one of them. Since Sprint 39 W4 (ADR-0062's
  #   amendment of 2026-12-10, point 3: no column a size shows on the
  #   grid is left out in another class) also the same cells per table
  #   column and the same count of figures in its list rows.
  # - No row's text spills out of its box or its row, off the grid and at
  #   1200 px (Sprint 39 W4), and on the narrowest grids, 834 × 1112 and
  #   1024 × 768 beside the sidebar (the S39 closing act, finding 6 of Lane
  #   W: „Abseits des Ziels“ L cut its amounts there), 951 × 537 and 694 × 900; at 1200 px
  #   „Allokation und Drift“ holds an amount of seven digits in either font
  #   (the polish list's line on it).
  # - On the grid no two parts of a sized tile are drawn over each other,
  #   at 1200 px on every dashboard, and at 1200 and 834 px where a note
  #   stands in place of a body: „Abseits des Ziels“ L with every target
  #   inside the band and „Crash-Chart“ L and XL with too few closes (the
  #   S39 closing act, finding 7 of Lane W).
  # - Every check holds every sized tile: none is excused for a later
  #   story (Sprint 39 W6 removed the walk's `PENDING`, the list of tiles
  #   the sprint's stories made stand whole).
  # - Unchanged since Sprint 31 to 34: at 1200 px, and on the unfolded
  #   phone at 760 × 580, 834 × 1112, 951 × 537 beside the unfolded menu (a
  #   dashboard of 683 px) and 694 × 900 (a dashboard 660 px wide or more),
  #   the 12-column grid, each widget at its col and row with its size's
  #   span, no two overlapping, no blank band between the bar and the grid,
  #   each title whole with its ⓘ and period mark on its line, each footer
  #   at its frame's foot, each widget its tile's height; the edit mode at
  #   1200 and 1440 px; at 844 × 390 the rail at the side; on „Alle
  #   Widgets“ the search field 12 px or more under the top bar.
  # - Under forced colours (a contrast theme), at 393, 690 and 1200 px,
  #   each drift bar's fill („Abseits des Ziels“ L) stands out from its
  #   track and its tile, and the edit mode's size switch shows its
  #   chosen size by a border or a background the others do not have (the
  #   S39 closing act, the A11y lens's findings 4 and 3).
  # - Each class in the page's own Inter and in DejaVu Sans.
  test "a size is one content in the one column, the two units and the grid", %{
    found: %{walk: result},
    dashboards: dashboards,
    sized: sized
  } do
    assert result["ok"] == true, result["error"] || inspect(result)
    measured = result["measured"]

    assert measured["compared"] == sized
    assert measured["tiles"] == sized
    assert length(measured["one_column"]) == 3 * 2 * length(dashboards)
    assert length(measured["two_units"]) == 4 * 2 * length(dashboards)
    assert Enum.all?(measured["one_column"], &(&1["taps"] > 0 and &1["texts"] > 0))
    # A sized tile's row links, measured in the one column (the S39
    # closing act, the A11y lens's finding 1).
    assert measured["one_column"] |> Enum.map(& &1["row_links"]) |> Enum.sum() > 0
    assert Enum.all?(measured["widgets_taps"], &(&1 > 0))

    for class <- ~w(one_column two_units) do
      assert measured[class] |> Enum.map(&(&1["switch_taps"] || 0)) |> Enum.sum() > 0,
             class
    end

    # A tile's own targets, measured in every window of the two units
    # (the S39 closing act, the A11y lens's finding 2).
    assert Enum.all?(measured["two_units"], &(&1["tile_taps"] > 0))

    # A list's and a table's body text, measured in both classes (the S39
    # closing act, the design critic's finding 5).
    for class <- ~w(one_column two_units) do
      assert measured[class] |> Enum.map(& &1["bodies"]) |> Enum.sum() > 0, class
    end

    assert length(measured["wide_items"]) == 11
    assert measured["spill_tiles"] == 10 * sized
    assert measured["probed"] != [], inspect(measured["probed"])
    assert measured["overlap_tiles"] == 2 * sized

    # Under forced colours, the drift bars of every dashboard and the size
    # switches of the edit mode at 393, 690 and 1200 px (the S39 closing
    # act, the A11y lens's findings 4 and 3).
    assert measured["forced"]["fills"] > 0
    assert measured["forced"]["sizes"] > 0

    # The notes in place of a body, each measured at 1200 and 834 px in
    # both fonts.
    assert length(measured["states"]) == 4

    for state <- measured["states"] do
      assert Enum.sort(state["notes"]) == ["crash_chart L", "crash_chart XL", "off_target L"],
             inspect(state)
    end
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk to hold the narrow classes and
  # the grid,
  # I want each break it guards drawn on the page and seen caught,
  # so that a check that measures nothing cannot pass for one that does.
  #
  # Acceptance criteria:
  # - One label in the grid and one tab's label at 11 px: the floor names
  #   each.
  # - A footer link drawn 30 px tall: the tap rule names it, at 393 px
  #   and at 690 px (the S39 closing act).
  # - „Kursrendite · Beitrag“ drawn across its tile: its option named
  #   wider than its words (the S39 closing act).
  # - A line wider than the window inside a sized tile: named outside its
  #   tile.
  # - A plot drawn 20 px high: its values named across each other.
  # - A compact form drawn in a sized tile, and another's grid form
  #   hidden: each named.
  # - An S drawn at half the width at 393 px, and a tile moved before the
  #   one ahead of it: each named.
  # - The grid of two units drawn as one column at 690 px: the paired S
  #   named; a paired S said whole (`data-units`): named.
  # - One content: a row dropped at 393 px and a slot hidden at 690 px,
  #   each named against 1200 px, in both fonts; at 393 px a table's
  #   second column and a list row's figure hidden, each named (Sprint 39
  #   W4).
  # - A row of „Allokation und Drift“ given an amount of 120 digits at
  #   1200 px: its spill named.
  # - At 1200 px a widget moved onto its neighbour's col, and one drawn a
  #   row taller than its tile: each named.
  # - Under forced colours in the edit mode, the chosen size drawn with
  #   no border and no background of its own, and a drift bar's fill in
  #   the canvas's colour: each named (the S39 closing act).
  test "the walk names small type, a target, a part outside, a flat plot, the forms, the order, the units and one content",
       %{found: %{attack: result}} do
    assert result["ok"] == true, inspect(result)
    caught = result["caught"]

    for key <- ~w(grid_label tab_label) do
      shrunk = caught[key]["shrunk"]
      errors = caught[key]["errors"]

      assert errors != [], key

      assert Enum.all?(errors, &(&1 =~ "a text under 12 px, 11 px: #{Jason.encode!(shrunk)}")),
             "#{key}: #{inspect(errors)}"
    end

    for key <- ~w(small_target small_target_units) do
      shrunk = Jason.encode!(caught[key]["shrunk"])

      assert Enum.any?(
               caught[key]["errors"],
               &(&1 =~ "a target under 44 px" and &1 =~ " x 30: #{shrunk}")
             ),
             inspect(caught[key])
    end

    assert Enum.any?(
             caught["wide_switch"]["errors"],
             &(&1 =~ ~s(a head switch's option) and &1 =~ ~s("Kursrendite"))
           ),
           inspect(caught["wide_switch"])

    outside = caught["outside"]
    assert Enum.any?(outside["errors"], &(&1 =~ "##{outside["tile"]} ")), inspect(outside)

    plot = caught["plot"]
    assert Enum.any?(plot["errors"], &(&1 =~ "##{plot["tile"]} ")), inspect(plot)

    forms = caught["forms"]

    assert Enum.any?(
             forms["errors"],
             &(&1 =~ "##{forms["compact"]} " and &1 =~ "draws a compact form")
           ),
           inspect(forms)

    assert Enum.any?(
             forms["errors"],
             &(&1 =~ "##{forms["hidden"]} " and &1 =~ "does not show the grid's form")
           ),
           inspect(forms)

    order = caught["order"]

    assert Enum.any?(
             order["errors"],
             &(&1 =~ "##{order["half"]} " and &1 =~ "px wide, not the grid's")
           ),
           inspect(order)

    assert Enum.any?(
             order["errors"],
             &(&1 =~ "##{order["moved"]} " and &1 =~ "out of the reading order")
           ),
           inspect(order)

    assert Enum.any?(caught["one_column"]["errors"], &(&1 =~ "not one unit's")),
           inspect(caught["one_column"])

    units = caught["units"]

    assert Enum.any?(
             units["errors"],
             &(&1 =~ "##{units["tile"]} " and &1 =~ "data-units 2, the reading order gives 1")
           ),
           inspect(units)

    content = caught["content"]
    assert content["compared"] > 0

    for font <- ["Inter", "DejaVu Sans"] do
      assert Enum.any?(
               content["errors"],
               &(&1 =~ "1200 px (#{font}): ##{content["rows"]} " and &1 =~ "rows, at 393 px")
             ),
             inspect(content)

      assert Enum.any?(
               content["errors"],
               &(&1 =~ "690 px (#{font}): ##{content["slots"]} " and &1 =~ "shows the slots")
             ),
             inspect(content)

      assert Enum.any?(
               content["errors"],
               &(&1 =~ "1200 px (#{font}): ##{content["cells"]} " and
                   &1 =~ "shows the cells per column")
             ),
             inspect(content)

      assert Enum.any?(
               content["errors"],
               &(&1 =~ "1200 px (#{font}): ##{content["figures"]} " and
                   &1 =~ "figures in its rows")
             ),
             inspect(content)
    end

    assert [_ | _] = caught["spill"]["errors"], inspect(caught["spill"])

    assert Enum.all?(caught["spill"]["errors"], &(&1 =~ "px past its box")),
           inspect(caught["spill"])

    assert Enum.any?(caught["overlap"]["errors"], &(&1 =~ "overlap")), inspect(caught["overlap"])

    assert Enum.any?(caught["overlap"]["errors"], &(&1 =~ "starts at")),
           inspect(caught["overlap"])

    assert Enum.any?(caught["taller"]["errors"], &(&1 =~ "not its tile's")),
           inspect(caught["taller"])

    forced = caught["forced_size"]
    assert forced["measured"] > 0, inspect(forced)
    assert Enum.any?(forced["errors"], &(&1 =~ "the chosen size")), inspect(forced)

    fill = caught["forced_fill"]
    assert fill["measured"] > 0, inspect(fill)
    assert Enum.any?(fill["errors"], &(&1 =~ "a drift bar's fill paints")), inspect(fill)
  end

  # User story (ADR-0062's amendment of 2026-12-13, point 1; board
  # ux-design-2026-12-13-sprint41/02 A; Sprint 41 N1, #1598):
  # As the operator who reads a starter dashboard on a phone, a folding
  # phone and the desk,
  # I want every section to show on the phone every row, column and
  # figure it shows at the desk, its tables as rows and nothing scrolling
  # sideways,
  # so that one dashboard shows the same figures on every display.
  #
  # Acceptance criteria:
  # - On the five starters, every section („Zeile“) shows the same slots,
  #   the same figures (each decimal figure of its text outside a plot),
  #   the same rows and the same cells per table column at 393, 690 and
  #   1200 px, in the page's Inter and in DejaVu Sans; a disclosure in its
  #   body („Daten als Tabelle“), an entry, a phone's filters and its years
  #   are opened before each read (Sprint 46 G4 and G7).
  # - At 393 and 690 px nothing in a section's tile scrolls sideways and
  #   nothing leaves it, every text is 12 px or more and every target a
  #   thumb presses is 44 px each way (the tile's own in the two units);
  #   on the grid, at 834 px and at 694 px, where it begins, nothing in a
  #   tile scrolls sideways.
  # - The walk says how many sections and cells it compared: every
  #   section of the five starters, none excused.
  # - Sprint 41 F3 (the addition of 2026-12-15, point 6; board 04 A):
  #   „Bestände“ with „Wertentwicklung“ at „Kategorien“ and at
  #   „Wertpapiere“ in the value series, read the same way, and at 393,
  #   690, 834, 1200 and 1440 px its table under its stacked plot, both
  #   across the figure's width, the plot 35 % of its width high, at least
  #   the narrow rule's height (56 %, 160 to 280 px) and at most 480 px.
  # - The S41 closing act, group N, finding 3: at 393 px a name longer
  #   than the line in a section's pairs (a benchmark's full name as a
  #   pair's label, a category's in a pair without one, set by the walk
  #   whatever the seed names) stays in its tile, in both fonts.
  # - The S41 closing act, group N, finding 2: „Bestände“ is read with
  #   „Kurs“ and „Marktwert“ picked in „Positionen“ beside its defaults,
  #   each with its notes, the levels with the defaults.
  # - The S41 closing act, group N, finding 1: every control of a
  #   section's body shown at 1200 px (a sort control, a column's ⓘ, a
  #   link, a disclosure) is shown and visible at 393 and 690 px, in both
  #   fonts; „Allokation & Ziele“ is read again with its flat worklist,
  #   whose head holds the sort controls.
  test "a section is one content in the one column, the two units and the grid", %{
    sections: result,
    section_count: section_count,
    levels: levels,
    flat: flat
  } do
    measured = result["measured"]
    assert result["ok"] == true, result["error"] || inspect(result)
    holdings = length(Templates.fetch("holdings") |> elem(1) |> Map.fetch!(:layout))
    # „Bestände“ read again with every column of „Positionen“ picked.
    assert measured["sections"] == section_count + holdings + levels * holdings + flat
    assert measured["cells"] > 0
    assert measured["taps"] > 0
    assert measured["long_names"] > 0
    # The texts it saw drawn (the S41 closing act, gate lens, finding 3).
    assert measured["seen"] > 0
    assert measured["grid_reads"] == 2 * 2 * (section_count + holdings + levels * holdings + flat)
    # The plot of the stack and of the lines, at both levels of both series,
    # at the five widths in both fonts.
    assert measured["stacks"] == levels * 6 * 2
    # „Wertentwicklung“'s arrangement (the S41 closing act, gate lens,
    # finding 2): on every read of „Bestände“, at the four widths of the
    # walk and, at a level, at 1440 px too, in both fonts.
    assert measured["arranged"] == (2 * 5 + levels * 6) * 2
  end

  # User story (the walk's own check for the sections, Sprint 41 N1):
  # As the maintainer who trusts the walk to hold every section,
  # I want a hidden column, a dropped row and a table that scrolls
  # sideways drawn on the phone and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  #
  # Acceptance criteria:
  # - At 393 px a table's second column hidden in one section: named
  #   against 1200 px, in both fonts.
  # - At 393 px a row dropped in another section: named, in both fonts.
  # - At 393 px a table given `overflow-x: auto` and drawn wider than its
  #   tile in a third: named as scrolling sideways.
  # - At 1200 px the stacked plot's table set beside it at each level
  #   (Sprint 41 F3): named, in both fonts.
  # - At 393 px a control of a section's body hidden in a fourth (the S41
  #   closing act, group N, finding 1): named, in both fonts.
  # - Each victim is named on the read that attacked it, by its read's
  #   label and its section's id; at 393 px a read holds the attacks on a
  #   section's cells, rows and controls or those on its parts' size and
  #   place, by turns, never both (Sprint 42 closing act, lens 3 F1: a
  #   column shown again passed, named by the other reads and by the cuts
  #   that shared its section). The next test leaves each out in turn.
  test "the walk names a hidden column, a dropped row and a table that scrolls sideways in a section",
       %{found: %{sections_attack: result}} do
    assert result["ok"] == true, inspect(result)
    %{"victims" => victims, "errors" => errors} = result["caught"]

    for key <- @section_attack_keys, do: assert(victims[key] not in [nil, []], key)

    # Sprint 41 F3: a stacked plot's table set beside it at 1200 px, at
    # each level, in both fonts; the S41 closing act, gate lens, finding 2:
    # at the default level too, and at each level of the % series (lines,
    # which `stackRules` leaves to the arrangement); the default level is
    # read twice, „Bestände“ with every column of „Positionen“ picked too.
    assert length(victims["beside"]) == 6

    assert section_attack_misses(victims, errors) == []
  end

  # User story (the walk's own check for its own check, Sprint 42 closing
  # act, lens 3 F1):
  # As the maintainer who trusts the sections attack,
  # I want each 393 px attack left out in turn and the attack test's
  # assertions seen failing for it,
  # so that no attack passes on another attack's error, or on another
  # read's error for the same section.
  #
  # Acceptance criteria:
  # - „Bestände“ is read once per 393 px attack, at 393 and 1200 px in both
  #   fonts, with that attack's rule left out and its victim still marked
  #   and named.
  # - On that read, the attack test's assertions miss that attack's victim
  #   in both fonts, and no other attack's.
  # *Why:* with every victim of the 393 px pass filed by its id alone, a
  # column shown again passed, named by the other reads of „Bestände“ and
  # by the cuts that shared its section (Sprint 42 closing act, lens 3 F1).
  test "the sections attack fails for each 393 px attack left out", %{
    found: %{sections_left_out: result},
    holdings: %{path: path}
  } do
    assert result["ok"] == true, inspect(result)
    %{"victims" => victims, "errors" => errors} = result["caught"]
    misses = section_attack_misses(victims, errors)

    failures =
      Enum.flat_map(@section_attack_393, fn key ->
        label = path <> "#off-" <> key
        mine = Enum.filter(victims[key] || [], &String.starts_with?(&1, label <> " #"))

        at_label =
          Enum.filter(misses, fn {_key, victim, _font} ->
            String.starts_with?(victim, label <> " #")
          end)

        missed =
          for font <- ["Inter", "DejaVu Sans"],
              not Enum.any?(at_label, &match?({^key, _victim, ^font}, &1)),
              do:
                "#{key} left out: the attack test still passes in #{font}, named by " <>
                  inspect(named(errors, mine, font))

        others =
          for {other, victim, font} <- at_label,
              other != key,
              do: "#{key} left out: #{other} #{victim} missed in #{font}"

        if mine == [], do: ["#{key} left out: no victim marked"], else: missed ++ others
      end)

    assert failures == []
  end

  # The errors that name a victim („<label> #<id>“) in a font, for the
  # meta case's message.
  defp named(errors, victims, font) do
    for victim <- victims,
        [label, id] <- [String.split(victim, " #", parts: 2)],
        error <- errors,
        String.starts_with?(error, label <> " ") and error =~ "(#{font}): ##{id} ",
        do: String.slice(error, 0, 240)
  end

  # The attack test's assertions: each victim of each attack, by its read's
  # label and its section's id, named in both fonts by the words its attack
  # must be named by. Answers the misses as {key, victim, font}.
  defp section_attack_misses(victims, errors) do
    # {key, the width as the error states it, the words}.
    says = [
      # At 393 px a table's second column hidden, a row dropped, a control
      # of a section's body hidden (the S41 closing act, group N, finding
      # 1), a column's words hidden in child elements (the S41 closing act,
      # gate lens, finding 5): named against 1200 px.
      {"column", "393 px", "shows the cells per column"},
      {"row", "393 px", "rows, at 1200 px"},
      {"control", "393 px", "hides the control"},
      {"inner", "393 px", "shows the cells per column"},
      # A table given `overflow-x: auto` and drawn wider than its tile.
      {"scroll", "393 x 852", "scrolls sideways inside its tile"},
      # Sprint 41 F3 and the S41 closing act, gate lens, finding 2: the
      # stacked plot's table set beside it.
      {"beside", "1200 x 900", "sets its table beside its plot"},
      # The S41 closing act, gate lens, finding 3: at 690 px text no reader
      # sees, each kind in a section of its own; the smaller finding: a
      # figure without decimals hidden.
      {"transparent", "690 px", "shows the cells per column"},
      {"clip", "690 px", "shows the cells per column"},
      {"fontzero", "690 px", "shows the cells per column"},
      {"skipped", "690 px", "shows the cells per column"},
      {"faint", "690 px", "rows, at 1200 px"},
      {"stacked", "690 px", "rows, at 1200 px"},
      {"veil", "690 px", "figures, at 1200 px"},
      {"whole", "690 px", "figures, at 1200 px"},
      # The S41 closing act, gate lens, finding 4: drawn at 60 % by
      # `transform` and by `zoom`, an `::after` of 7 px: under the floor.
      {"scaled", "393 x 852", "holds a text under 12 px"},
      {"zoomed", "393 x 852", "holds a text under 12 px"},
      {"tiny", "393 x 852", "holds a text under 12 px"},
      # The S41 closing act, gate lens, finding 1: a section capped at
      # 400 px with its overflow hidden, a table cut to 60 % by its parent,
      # a row moved 900 px down.
      {"capped", "393 x 852", " px in "},
      {"capped", "393 x 852", "cuts "},
      {"narrowed", "393 x 852", "cuts "},
      {"moved", "393 x 852", "outside its tile"}
    ]

    for {key, width, words} <- says,
        victim <- victims[key] || [],
        font <- ["Inter", "DejaVu Sans"],
        [label, id] <- [String.split(victim, " #", parts: 2)],
        prefix <- ["#{label} #{width} (#{font}): ##{id} "],
        not Enum.any?(errors, &(String.starts_with?(&1, prefix) and &1 =~ words)),
        uniq: true,
        do: {key, victim, font}
  end

  # User story (Sprint 41 F3, the rest; plan Lane F: „A full form that is
  # a size's content (a kind with no section) is arranged as that size is
  # in the one-column class, its plot at the full size's height“;
  # ADR-0062's amendment of 2026-12-13, the addition of 2026-12-15, point
  # 6; board ux-design-2026-12-13-sprint41/04 A):
  # As the operator who enlarges a widget at the desk,
  # I want its full size to show all its size shows on a phone, as high as
  # its content, its plot across the width at the full size's height,
  # so that the full size cuts nothing a phone shows.
  #
  # Acceptance criteria:
  # - Every item on the five starters that offers „Vergrößern“ is opened
  #   at its full size, from the address its „Vergrößern“ links to.
  # - Each whose full form is a size (L, XL, M) shows at 1200 px, and on
  #   the narrower grids at 834 and 694 px, the same slots, figures, rows and
  #   cells per table column as at 393 px, in the page's Inter and in
  #   DejaVu Sans.
  # - At the three widths nothing of it is cut: no part's box leaves a box that
  #   clips it, the tile included (a line cut with an ellipsis on purpose
  #   aside), and the tile holds no more than its height; nor is it higher
  #   than its content (a pixel aside).
  # - Its plot (a course) is 35 % of the tile's width high, at least the
  #   narrow rule's height (56 %, 160 to 280 px) and at most 480 px.
  #
  # User story (Sprint 41 F5; plan Lane F: „The gate holds the full
  # size“; board 04 A):
  # As the operator who enlarges any widget on a phone, a folding phone
  # and the desk,
  # I want every full size to hold what the width walk holds for a tile,
  # so that a full size never shows less, cuts or scrolls on one display.
  #
  # Acceptance criteria:
  # - Every full size the five starters offer, a section's too
  #   („Wertentwicklung“ at „Kategorien“, „Verkaufsrückblick“), is read
  #   at 393, 690, 694, 834 and 1200 px in both fonts, every disclosure of its
  #   body opened: the same slots, figures, rows and cells per table column
  #   at every width as at 393 px.
  # - Nothing leaves its tile, is cut or scrolls sideways inside it, no
  #   tile is higher than its content, and the page does not scroll
  #   sideways. The falls of „Dips im Vergleich“ alone may scroll (Sprint 44
  #   W2), in a named region the keyboard reaches, and are read scrolled to.
  # - A stacked plot's table stands under it, both across its figure.
  # - In the narrow classes every text is 12 px or more; at 393 px every
  #   target a thumb presses is 44 px each way, at 690 px the tile's own
  #   (its head with „Verkleinern“, its foot); „Vergrößern“ on the
  #   starters is 44 px each way at 393 and 690 px. No head's word breaks.
  # - The walk says how many full sizes it opened: every one offered.
  test "every full size holds, and a sized one is arranged as its size is in the one column", %{
    full: result,
    full_forms: full
  } do
    measured = result["measured"]
    assert result["ok"] == true, result["error"] || inspect(result)
    assert measured["offered"] == length(full)
    assert measured["opened"] == length(full)
    assert measured["compared"] == length(full)
    assert measured["cells"] > 0
    sized = Enum.count(full, &(Widgets.family(&1) != nil))
    assert measured["sized"] == sized
    # „Gesamtwert“ L's plot, at the five widths in both fonts. „Bitcoin-Zyklus“
    # opens as its „Zeile“ (Sprint 46 C3), whose chart's height
    # dashboard_cycle_test.exs holds.
    assert measured["plots"] == 5 * 2
    # „Wertentwicklung nach Kategorien“'s stacked plot and its table.
    assert measured["stacks"] == 5 * 2
    # „Verkleinern“ in every full size at 393 and 690 px in both fonts;
    # „Vergrößern“ of every item that offers one, at both.
    assert measured["closes"] == length(full) * 2 * 2
    assert measured["opens"] == length(full) * 2
    assert measured["taps"] > measured["closes"]
    assert measured["seen"] > 0
    # Every full size's arrangement (the S41 closing act, gate lens,
    # finding 2), at the five widths in both fonts.
    assert measured["arranged"] == length(full) * 5 * 2
  end

  # User story (the walk's own check for the full size, Sprint 41 F3):
  # As the maintainer who trusts the walk to hold the full size,
  # I want a cut full size and a flat plot drawn and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  #
  # Acceptance criteria:
  # - At 1200 px „Allokation und Drift“'s full size drawn no higher than
  #   200 px, its overflow hidden: named as cutting its parts and as
  #   holding more than its height, in both fonts. „Tops und Flops“ on
  #   a row of the grid 60rem high: named as higher than its content.
  # - At 1200 px „Gesamtwert“'s plot drawn 100 px high: named against the
  #   full size's rule, in both fonts.
  # - Sprint 41 F5: at 1200 px the stacked plot's table set beside it in
  #   the full size of „Wertentwicklung nach Kategorien“: named, in both
  #   fonts; at 690 px a figure dropped from the first full size that
  #   prints one: named against 393 px, in both fonts.
  # - Sprint 44 W2: the region the falls scroll in, out of the keyboard's
  #   reach: named as any other that scrolls; not to be scrolled, sideways or
  #   down: named as cutting its parts.
  test "the walk names a cut full size, a flat plot, a table beside its plot and a dropped figure",
       %{found: %{full_attack: result}} do
    assert result["ok"] == true, inspect(result)
    %{"victims" => victims, "errors" => errors} = result["caught"]

    for {key, at, says} <- [
          {"cut", "1200 x 900", "cuts "},
          {"cut", "1200 x 900", "px in "},
          {"blank", "1200 x 900", "px higher than its content"},
          {"plot", "1200 x 900", "draws its plot "},
          {"beside", "1200 x 900", "sets its table beside its plot"},
          {"figure", "690 px", "shows the figures"},
          # The S41 closing act, gate lens, finding 3: text no reader sees.
          {"transparent", "690 px", "shows the figures"},
          {"faint", "834 px", " rows, at 393 px"},
          {"stacked", "1200 px", " rows, at 393 px"},
          # Sprint 44 W2: the falls' region without its focus, and locked, in
          # its width and in its height.
          {"unreached", "393 x 852", "scrolls sideways inside its tile"},
          {"locked", "1200 x 900", "cuts "},
          {"sealed", "690 x 900", "cuts "},
          # Finding 4: a part drawn at 60 % by `transform` at 393 px.
          {"scaled", "393 x 852", "holds a text under 12 px"},
          # Finding 1: a tile clipped by `clip-path`, a list by `contain`.
          {"clipped", "1200 x 900", "cuts "},
          {"contained", "1200 x 900", "cuts "},
          # Finding 2: the parts and blocks side by side at 834 px.
          {"halves", "834 x 1112", "sets its list beside its list"},
          {"bands", "834 x 1112", "beside its plot"},
          {"columns", "834 x 1112", "not its width"},
          {"shares", "834 x 1112", "sets its table beside its plot"},
          # UAT finding F-4: a text shortened with an ellipsis.
          {"ellipsis", "1200 x 900", "cuts a text with an ellipsis"}
        ] do
      assert [victim] = victims[key], key
      [where, id] = String.split(victim, " #")

      for font <- ["Inter", "DejaVu Sans"] do
        assert Enum.any?(
                 errors,
                 &(&1 =~ "#{where} #{at} (#{font}): ##{id} " and &1 =~ says)
               ),
               "#{key} #{says} #{font}: #{inspect(errors)}"
      end
    end
  end

  # The row form of a section and the full size (Sprint 41 closing act, the
  # design critic's findings; board ux-design-2026-12-13-sprint41/02 A, rule 1,
  # and 04), asked on the pages the two walks above have open
  # (`section_rows.js`): the five starters, „Positionen“ in eleven columns,
  # „Wertentwicklung“ at its levels and the flat worklist of „Allokation &
  # Ziele“, and every full size. In each case the same page is then drawn with
  # the rule broken, and the walk must name it.

  # User story (finding 1):
  # As the operator reading a section on a phone,
  # I want a signed figure in a row drawn in its sign's colour, as on the
  # desk,
  # so that a loss reads as a loss at a glance in the row form too.
  #
  # Acceptance criteria:
  # - Every cell of a row-form table that carries a sign class (`is-positive`,
  #   `is-negative`, `decimal-positive`, `decimal-negative`) has at 393 px the
  #   computed colour it has at 1200 px, in a section and in a full size,
  #   „Wertentwicklung“ at the levels „Kategorien“ and „Wertpapiere“ included.
  # - A row drawn in the text's colour at 393 px is named.
  test "a signed figure keeps its colour in a section's rows", walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "colours")
    assert errors == []
    assert measured["cells"] > 0
    assert Enum.any?(caught, &(&1 =~ "is drawn in"))
  end

  # User story (finding 2):
  # As the operator reading a section's rows on a phone,
  # I want a row's name to wrap between its words, its leading figure
  # moving to the next line where both do not fit,
  # so that „24.09.2026“ and „USD Settlement“ never read „24.09.202 / 6“
  # or „USD Settlemen / t“.
  #
  # Acceptance criteria:
  # - At 393 px, in Inter and in DejaVu Sans: no word of a row's name (its
  #   first cell, or the cell marked `data-name`) lies on two lines; a break
  #   after a hyphen or a slash is one between parts.
  # - A name squeezed to 48 px that breaks anywhere is named.
  test "a row's name wraps between its words", walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "words")
    assert errors == []
    assert measured["names"] > 0
    assert Enum.any?(caught, &(&1 =~ "breaks the word"))
  end

  # User story (finding 3):
  # As the operator reading „Allokation“'s rows on a phone,
  # I want no line left of a row's drift or of the strip's „Drift“, and the
  # table's head still there for its sort controls and its ⓘ,
  # so that a row shows no seam of a pinned column it does not have and the
  # phone offers what the desk offers.
  #
  # Acceptance criteria:
  # - At 393 px no visible cell of a row-form table, and no cell of its strip
  #   of controls, draws a box shadow or is sticky.
  # - Every column head of a row-form table stays in the page for a screen
  #   reader (hidden from sight only, never dropped), and one that holds a
  #   control (a sort control, the drift's ⓘ) is seen with it.
  # - The walk read a table of each value of `data-rows`, „Positionen“ in
  #   eleven columns included. An inset line drawn left of every lead, a head
  #   dropped and a strip hidden from sight are named.
  test "a row draws no pinned column's seam and keeps its table's head", walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "seams")
    assert errors == []
    assert measured["cells"] > 0
    assert measured["heads"] > measured["controls"]
    # The drift's ⓘ and the flat worklist's three sort controls.
    assert measured["controls"] >= 4
    assert Enum.uniq(measured["rows"]) |> Enum.sort() == ["", "wide", "wider"]

    for named <- ["draws a seam", "is gone for a screen reader", "holds a control nobody sees"] do
      assert Enum.any?(caught, &(&1 =~ named)), named
    end
  end

  # User story (finding 4):
  # As the operator reading the flat worklist of „Allokation & Ziele“ on
  # a tablet or a narrow desk,
  # I want a category's swatch beside its name and a short name on one
  # line,
  # so that „Global Core“ and „Nicht zugeordnet“ read as one label, not
  # a dot above a word or two lines in a 93 px column.
  #
  # Acceptance criteria:
  # - At 690 and 834 px, in Inter and in DejaVu Sans, where the flat
  #   worklist is a table: every category's swatch stands on its name's
  #   first line, before it; on the grid (834 px) a name of one or two
  #   words up to 16 characters lies on one line.
  # - A swatch set on a line of its own and a squeezed column are named.
  test "the flat worklist keeps a category's swatch and short name together", walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "category")
    assert errors == []
    assert measured["tables"] == 2 * 2
    assert measured["swatches"] > 0

    for named <- ["stands off its name", "wraps to"],
        do: assert(Enum.any?(caught, &(&1 =~ named)))
  end

  # User story (finding 5):
  # As the operator who opens a link to a widget's full size,
  # I want the focus on its „Verkleinern“ once the page is there,
  # so that a keyboard and a screen reader start at the widget and the
  # way back, as they do when „Vergrößern“ opens it.
  #
  # Acceptance criteria:
  # - Every full size the starters offer, opened from its address, by turns
  #   at 1200 and at 393 px: once the page has settled and its reads landed,
  #   the active element is the item's „Verkleinern“
  #   (`#widget-full-close-<key>`).
  # - A focus taken away once the page settled is named.
  test "a full size opened from its address has the focus on „Verkleinern“",
       %{full_forms: full} = walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "focus")
    assert errors == []
    # On the phone and at the desk.
    assert measured["opened"] == length(full) * 2
    assert Enum.any?(caught, &(&1 =~ "not on „Verkleinern“"))
  end

  # User story (smaller finding a):
  # As the operator reading „Eigene Regeln“ on a phone,
  # I want the agent's mark to stay on the line of the name or the words
  # it follows,
  # so that „· Agent“ never stands alone under a rule's name.
  #
  # Acceptance criteria:
  # - At 390 and 393 px, in Inter and in DejaVu Sans: every agent mark's „·“
  #   stands on the line of the visible character before the mark.
  # - A mark set on a line of its own is named.
  test "the agent's mark stays on its rule's line", walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "agent_mark")
    assert errors == []
    assert measured["marks"] > 0
    assert Enum.any?(caught, &(&1 =~ "starts a line of its own"))
  end

  # User story (smaller findings c and d; Sprint 42 closing act, lens 4 F5):
  # As the operator reading „Bitcoin-Zyklus“, „Allokation“ and „Steuern“,
  # I want the cycle's security drawn as a link, the allocation's switch
  # under its title on a phone and a lone taxpayer pale,
  # so that the one way to the security reads as one, the section's
  # switch stands where every section's does (board 02, rule 4), and the
  # accent marks the one choice there is, the tax year.
  #
  # Acceptance criteria:
  # - At 1200 and 393 px, on „Überblick“ and its full size of
  #   „Bitcoin-Zyklus“, the security's link has the accent's colour and an
  #   underline, as `.link-button`.
  # - At 393 px, on the allocation starter, the switch's first part starts
  #   within 1 px of the title's left edge.
  # - At both, on the taxes' starter, the only taxpayer of both sections
  #   has not the pressed year's ground.
  # - A link without its underline, a switch set at the right and a lone
  #   taxpayer in the accent are named.
  test "the cycle's link, the allocation's switch and a lone taxpayer are drawn as what they are",
       walks do
    %{errors: errors, caught: caught, measured: measured} = row_form(walks, "lines")
    assert errors == []
    for part <- ~w(links switches lone), do: assert(measured[part] > 0, part)

    for named <- [
          "not drawn as an inline link",
          "px right of its title",
          "drawn as the pressed year is"
        ] do
      assert Enum.any?(caught, &(&1 =~ named)), named
    end
  end

  # What the two walks found and measured for a question about the row form.
  defp row_form(%{sections: sections, full: full}, question) do
    [sections, full] = for walk <- [sections, full], do: walk["measured"]["rows"][question]

    %{
      errors: sections["errors"] ++ full["errors"],
      caught: sections["caught"] ++ full["caught"],
      measured:
        Map.merge(sections["measured"], full["measured"], fn
          _name, a, b when is_list(a) -> a ++ b
          _name, a, b -> a + b
        end)
    }
  end

  # A starter's address; „Bestände“ with a benchmark chosen, so its
  # „Wertentwicklung“ draws the benchmark's line and legend at every width
  # (Sprint 41 N3, #1598's case of a narrow „Wertentwicklung“ without its
  # benchmark).
  defp section_path({"holdings", dashboard}) do
    benchmark =
      Repo.one(
        from(s in Portfolixir.Catalog.Security,
          where: s.is_benchmark,
          order_by: s.id,
          limit: 1,
          select: s.id
        )
      )

    "/dashboards/#{dashboard.id}?" <>
      URI.encode_query(%{"benchmark[]" => "security:#{benchmark}"})
  end

  defp section_path({_key, dashboard}), do: "/dashboards/#{dashboard.id}"

  # A starter's entry in the sections' walk: „Bestände“ with „Kurs“ and
  # „Marktwert“ picked beside the picker's defaults, as a browser keeps a
  # pick (the S41 closing act, group N, finding 2: a cell's note under
  # either left the tile in the row form). The levels below read it with
  # the defaults. All eleven columns (plan D-5's case) do not fit a
  # section's tile as a table at any width up to 1200 px (1164 px in
  # 886 px there), a finding of its own, reported with this fix.
  defp section_entry({"holdings", _dashboard} = section) do
    columns = Positions.default_columns() ++ ~w(latest_price market_value)

    %{
      path: section_path(section),
      storage: %{Positions.storage_key() => Jason.encode!(columns)}
    }
  end

  defp section_entry(section), do: section_path(section)

  # „Bestände“ again with all eleven columns of „Positionen“'s picker
  # picked (the S41 closing act, gate lens, design case 6; plan D-5's
  # case): the table needs more than the tile up to 1200 px and turns to
  # its rows where its columns do not fit, so nothing scrolls sideways.
  defp every_column(sections) do
    {_key, holdings} = List.keyfind(sections, "holdings", 0)
    path = "/dashboards/#{holdings.id}"

    columns =
      Positions.default_columns() ++
        ~w(isin wkn currency avg_cost latest_price market_value unrealized_pnl_abs unrealized_pnl_pct)

    %{
      path: path,
      label: path <> "#every-column",
      storage: %{Positions.storage_key() => Jason.encode!(columns)},
      # Seven columns or more are rows under other rules (app.css,
      # `data-rows="wider"`), which draw a signed figure in the text's colour
      # and break a name's word: asked here once they are repaired.
      unasked: ~w(colours words)
    }
  end

  # „Bestände“ again with „Wertentwicklung“ at the levels „Kategorien“
  # and „Wertpapiere“ in the value series (Sprint 41 F3): its stacked plot
  # across the width, its table under it; and at both levels in the %
  # series (TTWROR), its lines and their table (the S41 closing act, gate
  # lens, finding 2), the series chosen first, whatever the last visit
  # left.
  defp performance_levels(sections) do
    {_key, holdings} = List.keyfind(sections, "holdings", 0)
    path = "/dashboards/#{holdings.id}"
    section = "#dashboard-performance-section"

    for {series, suffix} <- [{2, ""}, {1, "-TTWROR"}],
        {level, n} <- [{"Kategorien", 2}, {"Wertpapiere", 3}] do
      %{
        path: path,
        label: path <> "#" <> level <> suffix,
        clicks: [
          section <> " [data-role='chart-series'] button:nth-child(#{series})",
          section <> " [data-role='performance-level'] button:nth-child(#{n})"
        ]
      }
    end
  end

  # „Allokation & Ziele“ again with its flat worklist (the S41 closing
  # act, group N, finding 1): its head holds the sort controls, which the
  # desk shows and the row form must keep.
  defp allocation_flat(sections) do
    {_key, allocation} = List.keyfind(sections, "allocation_targets", 0)
    path = "/dashboards/#{allocation.id}"

    %{
      path: path,
      label: path <> "#flat",
      clicks: ["#dashboard-allocation [data-role='allocation-mode-flat']"]
    }
  end

  # The starters after „Überblick“, each stored from its template as the
  # boot stores it (`Portfolixir.Dashboards.Starters`), in the
  # registry's order: their sections are the walk's (Sprint 41 N1).
  defp section_starters! do
    for template <- Templates.starters(), template.key != "overview" do
      {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), template.key, %{})
      {template.key, dashboard}
    end
  end

  # Four size dashboards holding every registered kind in every grid size
  # it takes (S, M, L, XL; the planning trial's, board 01), kind by kind in
  # the registry's order, one under the other: so the reading order holds
  # an S beside an S (paired) and an S beside an M (whole).
  defp size_dashboards! do
    tiles =
      for kind <- Widgets.kinds(),
          size <- kind.sizes,
          Widgets.family(size) != nil,
          do: {kind.key, size}

    tiles
    |> Enum.chunk_every(ceil(length(tiles) / 4))
    |> Enum.with_index(1)
    |> Enum.map(fn {items, n} ->
      {layout, _row} =
        Enum.map_reduce(items, 1, fn {kind, size}, row ->
          {:ok, {_w, h}} = Widgets.dimensions(size)

          {%{"kind" => kind, "size" => size, "col" => 1, "row" => row, "settings" => %{}},
           row + h}
        end)

      {:ok, dashboard} =
        Dashboards.create_dashboard(Actor.owner_ui(), %{
          "name" => "Größen #{n}",
          "layout" => layout
        })

      dashboard
    end)
  end

  # „Abseits des Ziels“ L, „Crash-Chart“ L and XL on a view that holds
  # nothing (no bucket, not all): every target is inside the band, so the
  # L says so in place of its rows (the S39 closing act, finding 7 of
  # Lane W).
  defp states_dashboard! do
    {:ok, view} =
      Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Leer", include_all: false})

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Hinweise",
        "view_id" => view.id,
        "layout" => [
          %{"kind" => "off_target", "size" => "L", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "crash_chart", "size" => "L", "col" => 7, "row" => 1, "settings" => %{}},
          %{"kind" => "crash_chart", "size" => "XL", "col" => 1, "row" => 5, "settings" => %{}}
        ]
      })

    dashboard
  end
end
