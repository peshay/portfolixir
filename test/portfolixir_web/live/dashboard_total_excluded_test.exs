defmodule PortfolixirWeb.DashboardTotalExcludedTest do
  # What „Gesamtwert“ says its total leaves out: where the note stands, at
  # which size it says how much, and Wealth's view beside it. How the note
  # names, groups, counts and shortens is
  # test/portfolixir_web/valuation_notes_test.exs; a total over the default
  # view dashboard_test.exs.
  # group: :dashboards -- every test stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_quote!: 3,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, node!: 2, open: 2, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger

  @tile "#dashboard-wealth"
  @line "[data-role='wealth-card-excluded-short']"

  # The widgets this file reads, alone on the dashboard `/` opens.
  setup do
    dashboard!("Overview", stacked([{"total_value", "L"}, {"data_quality", "L"}, {"due", "S"}]))
    :ok
  end

  # A EUR world with one valued fund: its total leaves nothing out.
  defp world do
    world = base_world(name: "Board", cash_name: "Girokonto", depot_name: "Depot")
    fund = create_security!(name: "Lumen Index Fonds", ticker: "LMN", asset_class: "etf")
    deposit!(world, "2000", days_ago(40))
    buy!(world, fund, quantity: "10", price: "100", date: days_ago(30))
    put_quote!(fund, Clock.today(), "120")
    world
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # A dollar account; no rate to EUR is stored.
  defp usd_account!(world, name, balance) do
    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), cash!(world.portfolio, name, "USD"), %{
        date: days_ago(5),
        amount: balance
      })
  end

  # A holding delivered in, never quoted: it has no price.
  defp unpriced!(world, name, attrs \\ []) do
    security = create_security!([name: name, ticker: nil] ++ attrs)
    deliver_untraded!(world, security, "10", date: days_ago(5))
    security
  end

  # The whole note as a screen reader hears it, which the line's tooltip
  # repeats word for word.
  defp whole_note(view) do
    note = text(view, "#{@tile} [data-role='wealth-card-excluded']", sep: "")
    assert attribute(view, "#{@tile} #{@line}", "title") == note
    note
  end

  # User story (#1081, D-3, board 01 pick J1 A; UX-DR25; #1351 closing act,
  # pick Q1):
  # As a stranger reading the Overview's total for the first time,
  # I want the total to say, beside the figure, which cash accounts and held
  # positions it leaves out, with each account's own balance,
  # so that a figure that is right by its own rules is not wrong by mine.
  #
  # Acceptance criteria:
  # - The note stands in the total's own widget, in its status region, and
  #   reads the board sentence word for word in German: with two groups their
  #   counts first, then the groups separated by " · ".
  # - An account with no rate and a zero balance is not named.
  # - The note holds no control and no link; the total opens Wealth.
  test "the note under the total reads the board sentence", %{conn: conn} do
    world = world()
    usd_account!(world, "USD Settlement", "1850")
    usd_account!(world, "US Broker", "60")
    cash!(world.portfolio, "Leer USD", "USD")
    unpriced!(world, "Placeholder Anleihe 2031 3,25%")

    view = conn |> german() |> open("/")
    counts = "Nicht in der Summe: 2 Verrechnungskonten, 1 Position ohne Preis."

    assert whole_note(view) ==
             counts <>
               " 2 Verrechnungskonten ohne Wechselkurs zu EUR — " <>
               "USD Settlement (1.850,00 USD), US Broker (60,00 USD) · " <>
               "1 gehaltene Position ohne Preis — Placeholder Anleihe 2031 3,25%."

    note = "section#{@tile} [role='status'] #{@line} .visually-hidden"

    assert text(view, note <> " > :first-child[data-role='wealth-card-excluded-counts']") ==
             counts

    refute has_element?(view, "#{@line} button")
    refute has_element?(view, "#{@line} a")
    assert has_element?(view, "#{@tile} a#dashboard-wealth-card[href='/portfolio']")
    refute has_element?(view, "#{@tile} .widget__foot > a")
    refute has_element?(view, "section.grid #dashboard-wealth-card")
  end

  # User story (#1081, D-3; UX-DR2 — no all-clear; UX-DR17 — one status
  # region that exists before the read lands):
  # As a reader of the Overview,
  # I want nothing under the total when it leaves nothing out, and the note
  # announced once when it arrives,
  # so that silence means complete and an arriving note is heard.
  #
  # Acceptance criteria:
  # - The card's section holds one role="status" region before the async
  #   read lands.
  # - With every balance and position valued, the region is present and
  #   empty, and no note renders.
  test "with everything valued no note renders, and the status region is there and empty",
       %{conn: conn} do
    world = world()
    cash!(world.portfolio, "Leer USD", "USD")

    # The dead render: nothing, not even whitespace, inside the region, so
    # `.wealth-card-status:empty` holds and the region takes no room.
    # LiveViewTest's render drops whitespace, so this is where it is seen.
    html = conn |> get("/") |> html_response(200)
    assert html =~ ~s(role="status" class="wealth-card-status"></div>)

    region = "section#{@tile} #dashboard-wealth-card-status[role='status']"
    assert Floki.children(node!(html, region)) == []

    view = open(conn, "/")
    assert has_element?(view, "#dashboard-wealth-card")
    assert Floki.children(node!(view, region)) == []
  end

  # User story (Sprint 31 D4, board ①; ADR-0062's amendment of 2026-12-08,
  # point 2):
  # As the operator reading „Gesamtwert“ at any size,
  # I want its footer to say in a few words that the total leaves something
  # out, and the rest in the tooltip and for a screen reader,
  # so that the tile warns without the note pressing its figures out.
  #
  # Acceptance criteria:
  # - S, M and L show the same brief words, with no link of their own and no
  #   note box; the total opens Wealth.
  # - Behind them S and M say how many of what are out and name none; L says
  #   the whole note, every name with its native balance.
  test "every size says the note in brief, L the whole of it behind", %{conn: conn} do
    usd_account!(world(), "USD Settlement", "1850")

    dashboard =
      dashboard!(
        "Sizes",
        stacked([{"total_value", "S"}, {"total_value", "M"}, {"total_value", "L"}])
      )

    view = open(conn, "/dashboards/#{dashboard.id}")
    counted = "Not in the total: 1 cash account."

    whole =
      "Not in the total: 1 cash account with no exchange rate to EUR — " <>
        "USD Settlement (1,850.00 USD)."

    for {size, uid, behind} <- [{"S", "", counted}, {"M", "-2", counted}, {"L", "-3", whole}] do
      tile = @tile <> uid

      said =
        for part <- ["", " .visually-hidden", " [data-role='wealth-card-excluded-brief']"],
            do: texts(view, "#{tile} #{@line}#{part}")

      assert {size, said} ==
               {size, [[behind <> " Not all in the total"], [behind], ["Not all in the total"]]}

      assert {size, attribute(view, "#{tile} #{@line}", "title")} == {size, behind}

      assert {size, attribute(view, "#{tile} #dashboard-wealth-card#{uid}", "href")} ==
               {size, "/portfolio"}

      for extra <- ["#{@line} a", ".data-note", ".widget__foot a"],
          do: refute(has_element?(view, "#{tile} #{extra}"), "#{size}: #{extra}")
    end

    refute text(view, @tile) =~ "USD Settlement"
    refute text(view, @tile <> "-2") =~ "USD Settlement"
  end

  # User story (#1122, board 01 ④; #1222):
  # As the operator who follows the total to Wealth while Wealth remembers
  # another view,
  # I want the widget to say so, whether or not its total leaves something
  # out,
  # so that I do not land on another scope's figure and wonder where the
  # rest went.
  #
  # Acceptance criteria:
  # - With nothing left out, the status region holds that one sentence and no
  #   note; both views' names stand in `<bdi>`.
  # - With something left out the sentence follows the note, which ends once
  #   where its last name ends in a full stop, with one group and with two.
  # - The total's link carries the widget's period and never the view.
  test "the total names Wealth's other view, beside a note and alone", %{conn: conn} do
    world = world()
    bucket = bucket!("neu")
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [bucket.id])
    other = view!("Nur Neuzugang", [bucket])
    conn = put_preference_cookie(conn, "portfolixir_view", "#{other.id}")

    sentence =
      "Vermögen ist gerade auf die Ansicht „#{other.name}“ eingegrenzt; " <>
        "diese Summe zählt „Alles“."

    view = conn |> german() |> open("/")
    refute has_element?(view, "#{@tile} #{@line}")
    alone = "#dashboard-wealth-card-status > [data-role='wealth-card-view']"
    assert text(view, alone, sep: "") == sentence
    assert texts(view, alone <> " bdi") == [other.name, "Alles"]

    unpriced!(world, "Harborline Freight Inc.")
    view = conn |> german() |> open("/")

    assert whole_note(view) ==
             "Nicht in der Summe: 1 gehaltene Position ohne Preis — " <>
               "Harborline Freight Inc. " <> sentence

    assert texts(view, "#{@line} [data-role='wealth-card-view'] bdi") == [other.name, "Alles"]
    refute has_element?(view, alone)

    usd_account!(world, "USD Settlement", "1850")
    view = open(conn, "/?period=ytd")

    assert whole_note(view) ==
             "Not in the total: 1 cash account, 1 position with no price. " <>
               "1 cash account with no exchange rate to EUR — USD Settlement (1,850.00 USD) · " <>
               "1 held position with no price — Harborline Freight Inc. " <>
               "Wealth is currently scoped to the view “#{other.name}”; " <>
               "this total counts “Everything”."

    assert has_element?(view, "a#dashboard-wealth-card[href='/portfolio?period=ytd']")
    refute has_element?(view, "a[href*='view=']")
  end

  # User story (#1320; #1081, review round):
  # As the operator reading the note under „Gesamtwert“,
  # I want two held positions of one name told apart, and one position in two
  # depots named once as itself,
  # so that the note does not name one position for two, or two for one.
  test "the note tells twins apart by what the catalog knows of them", %{conn: conn} do
    world = world()

    for isin <- ~w(DE0000000201 DE0000000202),
        do: unpriced!(world, "Twin Fonds", isin: isin)

    bond = unpriced!(world, "Placeholder Anleihe 2031 3,25%")
    second = add_depot(world.portfolio, cash_name: "Zweitkonto", depot_name: "Zweitdepot")
    deliver_untraded!(Map.merge(world, second), bond, "5", date: days_ago(5))

    assert conn |> open("/") |> whole_note() ==
             "Not in the total: 3 held positions with no price — " <>
               "Twin Fonds · ISIN DE0000000201, Twin Fonds · ISIN DE0000000202, " <>
               "Placeholder Anleihe 2031 3,25%."
  end

  # User story (#1081, D-3; since issue 1417, board
  # ux-design-2026-11-12-sprint29/04 ② A, the reverse of pick J1.2 A):
  # As a reader of the strip, whose basis line speaks of held positions,
  # I want the stale count to count the held securities and say so, the
  # catalogue's count beside it on the line,
  # so that the cell and its basis line speak of one set.
  #
  # Acceptance criteria (the quotes cell went with the strip in Sprint 32
  # E4, board ux-design-2026-11-25-sprint32/01 ④):
  # - The data-quality line reads "%{count} gehaltene Wertpapiere ohne Kurs
  #   seit 7 Tagen (im Katalog n)".
  # - The parenthesis wraps with its clause, never inside it ("(im Katalog"
  #   and "47)" on two lines at 390 px; board 04 ④, PR 2's closing act).
  test "the stale count says it counts the held, on the line",
       %{conn: conn} do
    world = world()

    for {name, ticker} <- [{"Watch One", "WO1"}, {"Watch Two", "WO2"}] do
      security = create_security!(name: name, ticker: ticker)
      buy!(world, security, quantity: "1", price: "10", date: days_ago(20))
    end

    create_security!(name: "Watch Three", ticker: "WO3")

    view = conn |> german() |> open("/")

    assert text(view, "[data-role='dq-quotes']") ==
             "2 gehaltene Wertpapiere ohne Kurs seit 7 Tagen"

    assert text(view, "[data-catalog-of='dq-quotes']", sep: "") == "(im Katalog 3)"

    assert File.read!("priv/static/app.css") =~ ~r/\n\.dq-catalog \{[^}]*white-space:\s*nowrap;/
  end

  # User story (#1081, board 01 "found while drawing" 3):
  # As a reader of the data-quality line,
  # I want its first finding to carry its noun,
  # so that a line with no stale quote does not open "4 ohne Anlageklasse".
  #
  # Acceptance criteria:
  # - With no stale quote, the class finding that opens the line reads
  #   "%{count} gehaltene Wertpapiere ohne Anlageklasse", and the logo
  #   finding after it keeps its short form.
  # - With neither a stale quote nor a missing class, the logo finding opens
  #   the line with its noun.
  test "the line's first finding carries its noun", %{conn: conn} do
    world = world()

    unclassed =
      for n <- 1..4 do
        security = create_security!(name: "Lumen #{n}", ticker: "LM#{n}", asset_class: nil)
        buy!(world, security, quantity: "1", price: "10", date: days_ago(20))
        put_quote!(security, Clock.today(), "10")
        security
      end

    view = conn |> german() |> open("/")

    # Every quote is fresh; no security carries a logo, the fund included.
    refute has_element?(view, "[data-role='dq-quotes']")

    assert text(view, "[data-role='dq-class']") ==
             "4 gehaltene Wertpapiere ohne Anlageklasse"

    assert text(view, "[data-role='dq-logo']") == "5 ohne Logo"

    for security <- unclassed do
      {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{asset_class: "equity"})
    end

    view = conn |> german() |> open("/")

    refute has_element?(view, "[data-role='dq-class']")

    assert text(view, "[data-role='dq-logo']") ==
             "5 gehaltene Wertpapiere ohne Logo"
  end

  # User story (#1081, D-3; PR #1102 built the agreement):
  # As a reader following a count on the Overview,
  # I want the list it opens to hold as many rows as the count says,
  # so that a benchmark or a retired security never makes the two differ.
  #
  # Acceptance criteria:
  # - With a benchmark and a retired security among the unquoted, logo-less,
  #   unclassed held securities, each Overview count equals the rows of the
  #   list its link opens: stale quotes and logos leave both out, the
  #   asset-class finding leaves out the retired one and keeps the
  #   benchmark. Since issue 1417 the counts are the held ones' and the
  #   links carry the Held chip.
  test "the Overview's counts equal the rows of the lists they link to", %{conn: conn} do
    world = world()
    watch = create_security!(name: "Watch One", ticker: "WO1", asset_class: nil)
    retired = create_security!(name: "Closed Two", ticker: "CL2", asset_class: nil)
    bench = create_security!(name: "Index Three", ticker: "IX3", asset_class: nil)

    for security <- [watch, retired, bench] do
      buy!(world, security, quantity: "1", price: "10", date: days_ago(20))
    end

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired, %{is_retired: true})
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), bench, %{is_benchmark: true})

    view = open(conn, "/")

    # Watch One is stale; the fund and Watch One have no logo; Watch One and
    # the benchmark have no class.
    for {role, expected} <- [{"dq-quotes", 1}, {"dq-logo", 2}, {"dq-class", 2}] do
      finding = "[data-role='#{role}']"

      {count, _rest} =
        view |> text(finding) |> String.replace_prefix("one ", "1 ") |> Integer.parse()

      assert count == expected, role

      {:ok, list, _html} = live(conn, attribute(view, finding, "href"))
      assert length(texts(list, "tr[id^='security-row-']")) == count, role
    end
  end

  # User story (#1087's Overview half, board 01):
  # As a German reader of "Fällig",
  # I want its dates in the house format,
  # so that the card reads like the rest of the page.
  #
  # Acceptance criteria:
  # - An upcoming event's date renders through Format.date: DD.MM.YYYY in DE,
  #   at S (the template's) the next date, the S's figure since Sprint 34
  #   C2 (until then a dated row, `upcoming-event`).
  test "the Due dates read in the house format", %{conn: conn} do
    world()
    candidate = create_security!(name: "Nordwind Industrie", ticker: "NWI")
    date = Date.add(Clock.today(), 9)

    {:ok, _} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: candidate.id,
        kind: "earnings",
        timing: "exact",
        source_quality: "primary",
        date: date
      })

    view = conn |> german() |> open("/")

    assert has_element?(
             view,
             "#dashboard-upcoming [data-slot='figure'] [data-role='upcoming-next-link']",
             Calendar.strftime(date, "%d.%m.%Y")
           )

    refute has_element?(view, "#dashboard-upcoming", Date.to_iso8601(date))
  end
end
