defmodule PortfolixirWeb.Browser.WealthTest do
  # Wealth (/portfolio) in a real browser: where its boxes land, how its
  # tables, notes and marks are drawn, and what a tap or a period switch
  # leaves on the screen (#1366; board
  # `mockups/ux-design-2026-11-15-sprint30/02-wealth-polish`). LiveViewTest
  # renders the server's markup and applies no CSS and runs no client script,
  # so this test boots the endpoint on a free loopback port and drives
  # Chromium through `wealth.js` with Playwright, on the review seed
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

  import PortfolixirWeb.BrowserWalk, only: [locales: 0, run!: 2, serve!: 0]
  import PortfolixirWeb.ReviewSeedBoard, only: [load_seed!: 0]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Fx
  alias Portfolixir.Fx.RateSync

  # Moves the franc's rate at each sync, so the totals change, and leaves the
  # dollar without one, so the note that offers the sync stays.
  defmodule MovingRates do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider

    @impl true
    def id, do: :fake

    @impl true
    def fetch(_opts) do
      %{rate: rate} = Fx.latest("EUR", "CHF")

      {:ok,
       [
         %{
           base_currency: "EUR",
           quote_currency: "CHF",
           date: Portfolixir.Clock.today(),
           rate: Decimal.mult(rate, "1.5"),
           source: "auto"
         }
       ]}
    end
  end

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("wealth.js", __DIR__)

  setup do
    %{base_url: serve!()}
  end

  # Walks one case of the script over the review seed.
  defp walk!(name, base_url) do
    load_seed!()
    assert run!(@script, %{base_url: base_url, case: name, locales: locales()}) == %{"ok" => true}
  end

  # User story (#1366; board 02 ①, plan D-7 answer A; Sprint 24's design
  # critic on #1388):
  # As the operator reading Wealth's positions at 1200 px with all eight
  # figure columns,
  # I want a figure's note under it on one line, each depot on one line and a
  # long name wrapped in its own column,
  # so that a noted row is as tall as the others and P&L stays in view.
  #
  # Acceptance criteria (the review seed, /portfolio at 1200 px, the eight
  # columns of #1322, German and English, in Inter and in DejaVu Sans):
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
  # - From 820 px of its block the section draws its table and no rows, at
  #   819 px its rows and no table, in a window of 1200 px both times.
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
  # - At 820 px the table fits its scroller in Inter. In one too narrow for
  #   it no figure and no word of a name breaks, and the name column keeps
  #   14ch; the page hyphenates in its own language.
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
  # And (#1055, board J2), in the section "Data quality":
  # As a maintainer whose total has more than one finding,
  # I want the notes not to touch,
  # so that each reads as one finding.
  #
  # Acceptance criteria:
  # - They stand one step of the spacing scale (--space-2) apart.
  test "at 1200 px positions, contributions, chart line, badge and notes are drawn as picked", %{
    base_url: base_url
  } do
    walk!("holdings", base_url)
  end

  # User story (#1366; board 02 ②; Sprint 27's closing act, UAT
  # screenshots 01 and 04; the owner on a tablet, 2026-11-11):
  # As the operator reading the stacked chart beside its legend,
  # I want the axis values beside the plot, not over its bands,
  # so that a value never sits on a solid band behind a heavy halo.
  #
  # Acceptance criteria (the review seed, /portfolio?level=category):
  # - At 1200 px the chart beside its legend keeps its values outside the
  #   plot: every value's right edge left of the plot's left edge, inside
  #   the chart's box, in Inter and DejaVu Sans.
  # - At 390 px the same (Sprint 38 K3, board
  #   ux-design-2026-12-08-sprint38/02 ② and rule 4: the chart language's
  #   gutter at every width, where the values stood inside the plot on a
  #   phone before; #1358's open line).
  #
  # And (FR-41, UX-DR27; board ux-review-2026-10-03/01, R3 and R5; UX-DR6),
  # on the phone's page:
  # As the operator reading „Beitrag je Position“ on a phone,
  # I want the figures as one right-aligned column down to the sum and
  # „Alle … anzeigen“ as a target I can hit and a focus I can see,
  # so that the remainder does not stand out of line and the hidden positions
  # are one tap away.
  #
  # Acceptance criteria:
  # - Every row has its figure beside its name; the remainder's name and
  #   figure keep the other rows' edges while its muted band reaches past
  #   them; the sum row is bold under a strong 2 px rule.
  # - „Alle … anzeigen“ is 44 px high, a link button elsewhere is not; on
  #   focus it draws the 2 px accent ring 2 px off.
  test "the stack's values stand outside its plot; a phone's contribution rows keep their edges",
       %{base_url: base_url} do
    walk!("stack_gutter", base_url)
  end

  # User story (#875, #1339, #1366):
  # As the operator reading the allocation on a phone,
  # I want no floating tooltip left behind by a tap on the sunburst, the table
  # to stay open while I unfold a category in it, and the switch between tree
  # and positions to show which option has the focus,
  # so that the centre is the one answer to a tap, the rows I read do not fold
  # shut under me, and tabbing to „Positionen“ is not a step into nothing.
  #
  # Acceptance criteria (the review seed, /portfolio?tab=allocation, 390 px,
  # touch):
  # - A tap on a slice selects it (the centre reads it) and shows no floating
  #   tooltip; Escape clears the selection and no tooltip shows.
  # - „Daten als Tabelle“ is still open once its categories are unfolded.
  # - The option in focus wears the 2 px accent ring at 2 px, above its
  #   neighbour and cut off by nothing around it; the outer options follow the
  #   track's corners. So at 1200 px too.
  #
  # And (issue 634), in the flat list of the same section:
  # As a maintainer scanning the positions to rebalance,
  # I want the heads I sort by to read as heads,
  # so that none stands as a floating button in the head's band.
  #
  # Acceptance criteria:
  # - A sort control has no ground, border or shadow of its own and its
  #   head's type.
  test "the allocation tab answers a tap, keeps its table open and its focus in sight",
       %{base_url: base_url} do
    walk!("allocation_tab", base_url)
  end

  # User story (I34 step 2, Sprint 31 P2; M6: every warm switch rendered
  # the skeleton first and the chart second):
  # As the operator switching the stacked chart between periods,
  # I want a period whose chart is remembered drawn at once,
  # so that the chart does not flash "computing" for a figure already known.
  #
  # Acceptance criteria (the review seed, /portfolio?level=category, the
  # derived layer on for this test only):
  # - A switch to 3 years, not yet read, shows the stack's skeleton while
  #   it walks (the watch sees a skeleton when there is one).
  # - A switch back to 1 year, and to 3 years again, both remembered, never
  #   shows `stack-skeleton` between the click and the chart.
  test "a warm period switch draws the stack without the skeleton", %{base_url: base_url} do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
    walk!("warm_switch", base_url)
  end

  # User story (I1, #1351; board ux-design-2026-11-01-sprint22/01-i1 ③, pick
  # Q1):
  # As the operator reading a page's data notes,
  # I want each note cut to two lines with "more" where it is cut, and what
  # fixes it still in view,
  # so that the notes do not fill the page while what they count stays
  # visible.
  #
  # Acceptance criteria (the review seed, /portfolio):
  # - A note shows at most two lines at 1200 px and three at 390 px; one that
  #   holds more says "more" in its own ink, one that does not says nothing;
  #   the lines beyond are not drawn over what stands below.
  #   What fixes it stands below the text.
  # - "more" shows the text whole and becomes "less", which cuts it again.
  # - A note is measured anew when the fold around it opens and when its box
  #   narrows; one left open stays open when the server redraws it.
  # - The folded notes' line wears its severity's ground and reads "Show
  #   details", open "Hide details".
  test "a data note is cut where it is long, and says so", %{base_url: base_url} do
    move_rates!()
    walk!("note_clamp", base_url)
  end

  # User story (#1169, Sprint 21 γ1; board 01 ①, pick N1 B):
  # As the operator opening Wealth,
  # I want the total to appear at once as the figure it is, and to count
  # only from one received figure to the next,
  # so that no frame on my screen shows a figure the ledger never produced.
  #
  # Acceptance criteria (the review seed, /portfolio, an exchange-rate sync
  # that changes the total):
  # - The first total is drawn once, as the figure received.
  # - After the sync it counts from the old figure to the new one, through
  #   nothing outside the two, and ends on the figure received.
  # - While it counts, its digits are muted over a bar that grows, so no
  #   passing figure looks final; the last one stands in full colour, the bar
  #   gone.
  # - Under reduced motion the new figure stands there at once.
  test "a total counts only between two received figures", %{base_url: base_url} do
    move_rates!()
    walk!("count_up", base_url)
  end

  defp move_rates! do
    previous = Application.fetch_env!(:portfolixir, RateSync)
    Application.put_env(:portfolixir, RateSync, Keyword.put(previous, :provider, MovingRates))
    on_exit(fn -> Application.put_env(:portfolixir, RateSync, previous) end)
  end
end
