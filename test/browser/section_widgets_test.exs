defmodule PortfolixirWeb.Browser.SectionWidgetsTest do
  # The widgets of „Bestände“ and „Allokation & Ziele“, the section
  # „Performance“ and „Gesamtwert“'s total in a real browser: where their boxes land, how their
  # tables, notes and marks are drawn, and what a tap or a period switch
  # leaves on the screen (#1366; board
  # `mockups/ux-design-2026-11-15-sprint30/02-wealth-polish`). LiveViewTest
  # renders the server's markup and applies no CSS and runs no client script,
  # so this test boots the endpoint on a free loopback port and drives
  # Chromium through `section_widgets.js` with Playwright, on the review seed
  # (priv/demo/finding_surfaces_seed.exs) the board measured.
  #
  # No other walk measures the contributions' rows on a phone or the heads the
  # flat list is sorted by: a case that goes takes neither along.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network: the
  # browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, item: 4, section_path!: 2, starter_path!: 1]

  import PortfolixirWeb.BrowserWalk, only: [locales: 0, run!: 2, serve!: 0]
  import PortfolixirWeb.ReviewSeedBoard, only: [load_seed!: 0]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("section_widgets.js", __DIR__)

  setup do
    %{base_url: serve!()}
  end

  # Walks one case of the script over the review seed, on the dashboard whose
  # address `stored` answers.
  defp walk!(name, base_url, stored) do
    load_seed!()
    args = %{base_url: base_url, case: name, path: stored.(), locales: locales()}
    assert run!(@script, args) == %{"ok" => true}
  end

  # User story (#1366; board 02 ①, plan D-7 answer A; Sprint 24's design
  # critic on #1388):
  # As the operator reading „Positionen“ as a table at 1200 px,
  # I want a figure's note under it on one line, each depot on one line and a
  # long name wrapped in its own column,
  # so that a noted row is as tall as the others and P&L stays in view.
  #
  # Acceptance criteria (the review seed, „Bestände“ at 1200 px, six columns,
  # the most it draws as a table there, German and English, in Inter and in
  # DejaVu Sans):
  # - A note's first phrase („ohne Wechselkurs“, „kein Preis“,
  #   „Handelspreis“) never breaks, and every note is one line: a row with
  #   a note is at most one note line (17 px) taller than the plainest row,
  #   unless its name alone, wrapping in its column, asks for more.
  # - Every depot cell is one line, a name past 7rem cut with an ellipsis
  #   and whole in its title.
  # - No figure breaks, so a quantity keeps every digit in sight; the name
  #   column keeps 8rem where the columns do not fit (#1322; the floor of
  #   Sprint 32 W5).
  # - In Inter the table fits its scroller (no sideways scroll) with a
  #   scrollbar's width to spare, also where a name is one long word or a
  #   note a whole sentence; in DejaVu Sans, the fallback, the scroller stays
  #   the fallback it always was.
  #
  # And (#1366 line 2; the owner's report of 2026-11-04; board
  # ux-design-2026-11-05-sprint24-p1), read on the same page:
  # As the operator reading „Beitrag je Position“ on a phone held upright or
  # in a narrow window,
  # I want its two-line rows wherever the table's columns do not fit,
  # so that „Beitrag“ is never scrolled out of view with no cue.
  #
  # Acceptance criteria:
  # - From 858 px of the dashboard, 856 px of the tile, the section draws its
  #   table, at 857 px its rows, in a window of 1200 px both times; in Inter
  #   neither scrolls sideways.
  #
  # And (FR-41, board fr41-2026-09-25/01 pick A; its repairs R2 and R4 on
  # board ux-review-2026-10-03/01; #1055), on the same table:
  # As the operator reading „Beitrag je Position“ on a desktop,
  # I want its bars, the band of the remainder and the sum row drawn as
  # picked, and names that wrap between words,
  # so that the table reads as one, and „Fremdwährungskonten“ never as
  # „Fremdwährungsko“ over „nten“.
  #
  # Acceptance criteria:
  # - The bar stands 110 px wide under its figure, right edge on right edge.
  # - The remainder's head and its lines stand on one muted band,
  #   whatever stripe the row above has; the sum row is bold under a strong
  #   2 px rule.
  # - The mark of days counted zero is a dashed pill in the warning colour,
  #   on a position's row and on a line of the remainder alike.
  # - In a scroller too narrow for the table no figure and no word of a name
  #   breaks, and the name column keeps 14ch; the page hyphenates in its own
  #   language.
  #
  # And (#411; ADR-0022), on the same page:
  # As a maintainer who picked another accent than violet,
  # I want the performance line to follow it,
  # so that the chart matches the rest of the app.
  #
  # Acceptance criteria:
  # - Under each of the three accents the line is that accent's colour.
  #
  # And (Sprint 18 PR β, R1; #1149), in the badge above the chart:
  # As a maintainer whose return and money result point different ways,
  # I want a money figure of zero muted,
  # so that it never reads as the gain or the loss beside it.
  #
  # Acceptance criteria:
  # - It is muted in a badge in the gain's colour and in one in the loss's.
  #
  # And (#1055, board J2; I1, #1351), in „Datenqualität“:
  # As a maintainer whose total has more than one finding,
  # I want the notes not to touch,
  # so that each reads as one finding.
  #
  # Acceptance criteria:
  # - They stand one step of the spacing scale (--space-2) apart.
  # - The folded notes' line has no marker of the browser's and reads
  #   „Details anzeigen“, open „Details ausblenden“.
  test "at 1200 px positions, contributions, chart line, badge and notes are drawn as picked", %{
    base_url: base_url
  } do
    walk!("holdings", base_url, &holdings/0)
  end

  # User story (FR-41, UX-DR27; board ux-review-2026-10-03/01, R3 and R5;
  # UX-DR6):
  # As the operator reading „Beitrag je Position“ on a phone,
  # I want the figures as one right-aligned column down to the sum and
  # „Alle … anzeigen“ as a target I can hit and a focus I can see,
  # so that the remainder does not stand out of line and the hidden positions
  # are one tap away.
  #
  # Acceptance criteria (the review seed, „Bestände“ at 390 px, touch, in
  # Inter and in DejaVu Sans):
  # - Each name stands on one left and each figure on one right edge, the
  #   remainder's and the sum's too.
  # - The remainder's head, muted capitals of 12 px, and its rows stand on the
  #   muted band, no other row does; the sum's row is bold under a strong 2 px rule, as in the table.
  # - „Alle … anzeigen“ is 44 px high, a link button elsewhere is not; on
  #   focus it draws the 2 px accent ring 2 px off.
  test "a phone's contribution rows keep their edges", %{base_url: base_url} do
    walk!("contribution_rows", base_url, &holdings/0)
  end

  # User story (#875, #1339, #1366):
  # As the operator reading the allocation on a phone,
  # I want no floating tooltip left behind by a tap on the sunburst, the table
  # to stay open while I unfold a category in it, and the switch between tree
  # and positions to show which option has the focus,
  # so that the centre is the one answer to a tap, the rows I read do not fold
  # shut under me, and tabbing to „Positionen“ is not a step into nothing.
  #
  # Acceptance criteria (the review seed, „Allokation & Ziele“, 390 px, touch):
  # - A tap on a slice selects it (the centre reads it) and shows no floating
  #   tooltip; Escape clears the selection and no tooltip shows.
  # - „Daten als Tabelle“ is still open once its categories are unfolded.
  # - The option in focus wears the 2 px accent ring at 2 px, above its
  #   neighbour and cut off by nothing around it; the outer options follow the
  #   track's corners. So at 1200 px too.
  #
  # And (issue 634), in the flat list of the same widget at 1200 px:
  # As a maintainer scanning the positions to rebalance,
  # I want the heads I sort by to read as heads,
  # so that none stands as a floating button in the head's band.
  #
  # Acceptance criteria:
  # - A sort control has no ground, border or shadow of its own and its
  #   head's type.
  test "the allocation answers a tap, keeps its table open and its focus in sight",
       %{base_url: base_url} do
    walk!("allocation", base_url, &allocation/0)
  end

  # User story (I34 step 2, Sprint 31 P2; M6: every warm switch rendered
  # the skeleton first and the chart second):
  # As the operator switching the stacked chart between periods,
  # I want a period whose chart is remembered drawn at once,
  # so that the chart does not flash "computing" for a figure already known.
  #
  # Acceptance criteria (the review seed, the section „Performance“ kept at
  # „Wert“ and „Kategorien“, the derived layer on for this test only):
  # - A switch to „Max“, not yet read, shows the section's skeleton while it
  #   walks (the watch sees a skeleton when there is one).
  # - A switch back to 1 year, and to „Max“ again, both remembered, never
  #   shows the section's skeleton between the click and the chart.
  test "a warm period switch draws the stack without the skeleton", %{base_url: base_url} do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
    walk!("warm_switch", base_url, &stack/0)
  end

  # User story (#1169, Sprint 21 γ1; board 01 ①, pick N1 B):
  # As the operator opening a dashboard or reading it for another view,
  # I want „Gesamtwert“ to appear at once as the figure it is,
  # so that no frame on my screen shows a figure the ledger never produced.
  #
  # Acceptance criteria (the review seed, „Gesamtwert“ S on a dashboard without
  # a view of its own):
  # - The first total is drawn once, as the figure received, its place waiting
  #   before it.
  # - Another view chosen for the dashboard, the place waits again and the
  #   view's total is drawn once: nothing stands between the two figures.
  # - Both stand in the same ink.
  test "a total is drawn once for each figure received", %{base_url: base_url} do
    walk!("total", base_url, fn ->
      "/dashboards/#{dashboard!("Total", [item("total_value", "S", 1, 1)]).id}"
    end)
  end

  defp holdings, do: starter_path!("holdings")
  defp allocation, do: starter_path!("allocation_targets")

  defp stack,
    do: section_path!("performance", %{"mode" => "value", "level" => "category"})
end
