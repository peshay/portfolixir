defmodule PortfolixirWeb.Browser.PageLayoutTest do
  # How the pages lie at 390 px and at 1200 px, and at the widths between
  # where a layout changes, measured in a real browser. LiveViewTest applies
  # no CSS, so the file boots the endpoint once on the review seed and opens
  # each page once in Chromium through `page_layout.js` with Playwright, in
  # German, whose words are the longest. Each case is one question asked of
  # every page that has an answer, and reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4, starter_path!: 1]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import Portfolixir.NewsFixtures, only: [page_world!: 1]
  import Portfolixir.PPExport, only: [csv: 1, old_reading: 1, parse!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      put_quotes!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, keep_derived!: 0, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Dashboards
  alias Portfolixir.Imports
  alias Portfolixir.Portfolios
  alias Portfolixir.Predictions
  alias PortfolixirWeb.ReviewSeedBoard
  alias PortfolixirWeb.TemplateTree

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("page_layout.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()

    empty =
      run!(@script, %{base_url: base_url, locale: locales()["de"], before_seed: true})

    ReviewSeedBoard.load_seed!()
    keep_derived!()
    ids = world!()

    args = %{
      base_url: base_url,
      locale: locales()["de"],
      ids: ids,
      lists: phone_lists(),
      routes: routes(),
      export: statement()
    }

    %{found: Map.merge(empty, run!(@script, args), &both/3)}
  end

  defp both("rows", empty, seeded), do: Map.merge(empty, seeded, fn _, a, b -> a + b end)
  defp both(_question, empty, seeded), do: empty ++ seeded

  # User story (#790, #873, #1064, #1139; EXPERIENCE.md → App shell, "nothing
  # is flush with the screen edge"):
  # As the operator reading a page on any screen,
  # I want its sections, rows and answers to keep the page's gutter,
  # so that nothing starts at the window's edge.
  #
  # Acceptance criteria:
  # - At 390 px each block that stands directly in a page keeps 16 px on both
  #   sides, on every page walked: a section, a row of controls and a form
  #   alike. A classification's own parts and a page's result keep 28 px at
  #   1200 px, and nothing between; a security's row on the phone keeps 16 px
  #   of its own.
  # - On an instance without a booking, what the first steps hold keeps
  #   them too, the line under the counts 28 px at 1200 px.
  # - A classification's first and last block keep the band's space above
  #   and below; a row of controls takes none; a result stands 12 px under
  #   what is above it.
  test "every page keeps its gutter", %{found: found} do
    assert_answers(found, "gutters")
  end

  # User story (#796, #1063, #1084; EXPERIENCE.md → UX-DR15):
  # As the operator reading a page at any width,
  # I want it as wide as the window,
  # so that it scrolls down and never sideways.
  #
  # Acceptance criteria:
  # - At 390 px every page walked is as wide as the window, and at 768, 1024
  #   and 1200 px a security with a name of one long word, on its overview
  #   and on its chart, with its buttons in view.
  # - The history's table takes its box and no more than its words need at
  #   561, 768, 1024, 1100 and 1200 px, and the dialog that deletes a booking
  #   of that security its own at 390 px; the hidden words of a table's head
  #   stay inside the table's scroller.
  test "no page is wider than its window", %{found: found} do
    assert_answers(found, "width")
  end

  # User story (UX-DR27; #799, #800, #816, #984, #1012, #1029, #1065, #1145,
  # #1151, #1366):
  # As the operator on a phone,
  # I want a list as rows with one Filter control, and on a desktop as a
  # table with its chips and columns,
  # so that no control offers what the layout before me does not have.
  #
  # Acceptance criteria:
  # - At 390 px every list a template draws for a phone is rows and the table
  #   beside it is gone; at 1200 px it is the other way round. A list no page
  #   of the walk shows is named.
  # - The securities' and the history's chips and column pickers, one left
  #   open included, go with their tables; the securities change between 560
  #   and 561 px.
  # - An account's role is named once at every width: by the table's head or
  #   by the field's own label.
  test "each width shows one form of a list", %{found: found} do
    assert_answers(found, "shown")
  end

  # User story (H7.1, H7.6 and J6 of the phone boards):
  # As the operator reading a list on a phone,
  # I want a row's figures and its menu at the row's end,
  # so that they do not drop under it and read as the next row's.
  #
  # Acceptance criteria:
  # - A booking's row has three parts on one line, a quote's two; the last
  #   ends at the row's edge.
  test "a phone row keeps its parts on one line", %{found: found} do
    assert_answers(found, "phone_rows")
  end

  # User story (#909, #912, #1063, #1073, #1155; the closing act of Sprint
  # 16, UAT-10):
  # As the operator holding a security or an account with a long name,
  # I want the name to wrap where it stands,
  # so that it neither runs over the figures beside it nor off the screen.
  #
  # Acceptance criteria:
  # - A name of one long word wraps in a security's head, a booking's row on
  #   the phone, the dialog that deletes it and an import's summary card.
  # - In the history's table a name wraps between its words, never inside
  #   one, at every width from 561 to 1200 px.
  # - In the allocation's tree and in its list a position's name takes at
  #   most half of a window of 500 px, and at 390 px, where the row is lines,
  #   it stays in its row.
  test "a long name wraps in its place", %{found: found} do
    assert_answers(found, "names")
  end

  # User story (#790, #875, #912, #1084, #1085, #1086):
  # As the operator reading a figure, a date or a label,
  # I want it on one line inside its box,
  # so that a currency does not drop under its digits.
  #
  # Acceptance criteria:
  # - A balance's date at 1200 px, a booking's day, kind and figures, a key
  #   figure at 390 px and a labelled tip stand on one line and inside
  #   their boxes.
  # - A hint's „Verkauf“ ends before its ≈; a menu's caption keeps the
  #   separator with the kind.
  test "a figure and a label stand on one line", %{found: found} do
    assert_answers(found, "one_line")
  end

  # User story (#790, #817, #857, #876, #1033; DESIGN.md → D6):
  # As the operator reading the news or a security on a phone,
  # I want the row of tabs to say where more of them are,
  # so that I find the last one.
  #
  # Acceptance criteria (a security's row at 390 px, the news' at 320 px):
  # - Too narrow for its tabs, a row scrolls sideways alone, shows no
  #   scrollbar, cuts no tab and comes to rest on a tab's start, at its end
  #   as well. It fades to the right at its start, to the left at its end and
  #   on both sides between, where it has a tab there.
  # - Wide enough, it fades nowhere. The line under it is drawn inside it.
  test "a row of tabs fades where more tabs are", %{found: found} do
    assert_answers(found, "tabs")
  end

  # User story (#873, #1165; board 08, pick G8 = A):
  # As the operator reading a classification,
  # I want a category's name whole and its figures under their heads,
  # so that „Growth“ is not cut to „Gr…“ to make room for two amounts.
  #
  # Acceptance criteria (1200, 920, 700 and 390 px; the open menu leaves the
  # page under 720 px at 920):
  # - Up to 720 px of the page a category lies on two lines, its name and its
  #   actions on the first, value and result under their heads on the
  #   second, positions and cost gone; above it lies on one.
  # - The name is never cut, the colour never squeezed, and a name that wraps
  #   leaves no room beside it for the count of what is not held.
  test "a category keeps its name at every width", %{found: found} do
    assert_answers(found, "category")
  end

  # User story (#803, #1052, #1206; DESIGN.md → Booking drawer):
  # As the operator recording a booking,
  # I want the form beside the history on a desktop and as a sheet on a
  # phone, its buttons in reach,
  # so that I see what I booked last, and never scroll for "Save".
  #
  # Acceptance criteria:
  # - At 1200 px it stands beside the history and stays in view while the
  #   history scrolls.
  # - At 390 px it is a sheet at the window's foot, over the whole width of
  #   the history, wherever the page is scrolled to; its form scrolls over
  #   its buttons, which stand on the sheet's edge and ground. A lone amount
  #   takes the whole row.
  test "the booking drawer stands beside the history or is a sheet", %{found: found} do
    assert_answers(found, "drawer")
  end

  # User story (#790, #801, #1050, #1211):
  # As the operator opening a range, moving a category or dropping a file,
  # I want what opens to stand at its place and nothing else to move,
  # so that I keep my eyes where I was.
  #
  # Acceptance criteria:
  # - The popover of a range of one's own opens under its trigger, at a
  #   security's chart, and the page under it stays.
  # - The import's button stands in the middle of its zone; a security's
  #   figures in three columns, in two on the phone; a category's parent
  #   takes 16 rem at most and never leaves its form; the two entries of the
  #   legend of a snapshot's comparison on one line.
  test "a box stands where it was placed", %{found: found} do
    assert_answers(found, "placed")
  end

  # User story (UX-DR14; #1057, #1086, #1333):
  # As the operator reading small type,
  # I want each at its size,
  # so that a tag reads as a tag and a figure fits its card.
  #
  # Acceptance criteria:
  # - A language's link is 11 px at least, at both widths.
  # - A risk card's figure stays at 22 px on the phone, where 16 px is the size
  #   of "not computable".
  # - A twin's identifier is 12 px, muted, in the figures' font, 2 px from
  #   the name's space and unbroken; a twin account's portfolio is a word in
  #   the text's font.
  # - A link in the small line of the first steps is underlined.
  test "small type has its size", %{found: found} do
    assert_answers(found, "small")
  end

  # User story (#784, #1086; DESIGN.md → Top bar title):
  # As the operator reading a page's title on a phone,
  # I want it cut with an ellipsis and its umlauts whole,
  # so that "Übersicht" keeps its dots and a long title reads as cut short.
  #
  # Acceptance criteria (a title too long for its bar):
  # - At 480 px it stays on one line inside the bar and ends in an ellipsis;
  #   its line is 1.3 of its size.
  # - Up to 420 px it takes a second line, and neither line is cut.
  # - Nothing cuts a line above or below.
  test "a long title ends in an ellipsis", %{found: found} do
    assert_answers(found, "title")
  end

  # User story (UX-DR19; #641, #1061):
  # As the operator reading a page in German,
  # I want each date it shows as 24.12.2026,
  # so that a page nobody looked at does not write 2026-12-24 beside the others.
  #
  # Acceptance criteria:
  # - Every page of the router is opened, one that is not is a finding, a
  #   security on each of its tabs, the dialogs of a rule and of a booking to
  #   delete; no text, tooltip or spoken name there holds a
  #   date as YYYY-MM-DD, drawn or in a part that is still closed. A field's
  #   value in the journal is shown as it is stored.
  test "a German page writes no date as ISO", %{found: found} do
    assert_answers(found, "dates")
  end

  # User story (#1009, #1010, #1011; board 04-tables-conformance; DESIGN.md →
  # Colors, "at every level of a table"):
  # As the operator moving from page to page,
  # I want a gain, a loss, the column a table is read for and a summary drawn
  # as on the page before,
  # so that a loss is red and a summary quiet wherever it stands.
  #
  # Acceptance criteria (every page and tab, at 1200 px and, where the walk goes
  # there, at 390 px, a part that is still closed included):
  # - Each gain is green and each loss red, and so would any figure of a table
  #   be that turned into one.
  # - A table in its frame does not scroll by itself, so the column it is read
  #   for sticks to the frame's right edge, where the table has columns.
  # - A summary is 12 px at 500, spaced 0.04 em and muted.
  test "a table and a summary look alike on every page", %{found: found} do
    assert_answers(found, "alike")
  end

  # What the seed does not hold: a name of one long word on a security that
  # was bought, sold and quoted, and on its account; two accounts of one name
  # in two portfolios, two securities of one name; a category with a long
  # name that holds one security held and one not; that security's news and a
  # news item to file; and a booking an earlier release imported.
  @word "Donaudampfschifffahrtselektrizitaetenhauptbetriebswerkbauunterbeamtengesellschaft"

  defp world! do
    today = Date.utc_today()

    world =
      base_world(name: "Langfristig", cash_name: "Tagesgeld", depot_name: "Depot Langfristig")

    long =
      add_depot(world.portfolio,
        cash_name: "Verrechnungskontensammelbuchungsstellenverwaltungsgemeinschaft",
        depot_name: "Wertpapiersammelverwahrungsstelle"
      )

    security = create_security!(name: @word)

    put_quotes!(
      security,
      for(day <- 0..400, do: {Date.add(today, -day), "#{100 + rem(day, 30)}"})
    )

    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))
    sell!(world, security, quantity: "4", price: "120", date: Date.add(today, -5))
    booking = buy!(Map.merge(world, long), security, quantity: "2", price: "104", date: today)

    for ticker <- ["NLW", "NLWX"] do
      twin = create_security!(name: "Nordlicht Werke AG", ticker: ticker)
      buy!(world, twin, date: Date.add(today, -30))
    end

    tree = tree!("Regionen und Versorgung")
    category = category!(tree, "Infrastruktur und Versorgungsunternehmen in Nordeuropa")
    category!(tree, "Beteiligungsgesellschaften mit einem sehr langen Namen, zweite Gruppe")
    assign!(security, category)
    assign!(create_security!(name: "Suedwind Energie AG"), category)
    page_world!(security)

    # The same file as the import booked it before ADR-0053: dropped again, it
    # shows what it would correct.
    {:ok, _booked} =
      statement()
      |> parse!("export.csv")
      |> old_reading()
      |> Imports.apply(%{portfolio_id: Portfolios.first_portfolio().id})

    # What the walk reads for its dates: the seed's bond with the day it was
    # issued, its security with notes and dates to come, and one with a forecast.
    held = &Enum.find(Catalog.list_securities(), fn security -> security.name =~ &1 end)

    {:ok, bond} =
      Catalog.update_security(Actor.owner_ui(), held.("Placeholder Anleihe"), %{
        issue_date: ~D[2021-06-15],
        maturity_date: ~D[2031-06-15]
      })

    {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    {:ok, cashflow} = Dashboards.copy_template(Actor.owner_ui(), "cashflow", %{})

    # Gains, losses, a column a table is read for and a summary on one page.
    every_part =
      dashboard!("Trades and targets", [
        item("realized_gains", "row", 1, 1),
        item("allocation", "row", 1, 2)
      ])

    %{
      long_security: security.id,
      booking: booking.id,
      tree: tree.id,
      category: category.id,
      dashboard: dashboard.id,
      cashflow: cashflow.id,
      every_part: every_part.id,
      holdings: starter_path!("holdings"),
      allocation: starter_path!("allocation_targets"),
      bond: bond.id,
      noted: held.("Apple").id,
      predicted: hd(Predictions.list_predictions()).security_id
    }
  end

  defp statement, do: csv(["2026-01-05;Zinsen;;;;5,75;;1,20;4,55;Tagesgeld;;;"])

  # The pages of the router.
  defp routes do
    for %{plug: Phoenix.LiveView.Plug, path: path} <- PortfolixirWeb.Router.__routes__(),
        uniq: true,
        do: path
  end

  # The lists a template draws for a phone, each by its id or, where it has
  # none, by the class it does not share.
  defp phone_lists do
    for file <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
        {_function, tags} <- TemplateTree.templates(File.read!(file)),
        {_id, tag} <- tags,
        classes = TemplateTree.classes(tag),
        "phone-rows" in classes,
        uniq: true do
      own = classes -- ~w(phone-rows news-rows)

      case {tag.attrs["id"], own} do
        {"{" <> _expression = id, []} ->
          [_, ending] = Regex.run(~r/"([\w-]+)"\}$/, id)
          "[id$='#{ending}']"

        {id, []} ->
          "#" <> id

        {_id, [class | _]} ->
          "." <> class
      end
    end
  end
end
