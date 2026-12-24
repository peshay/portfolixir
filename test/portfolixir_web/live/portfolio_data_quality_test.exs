defmodule PortfolixirWeb.PortfolioDataQualityTest do
  # The section "Data quality" on Wealth → Holdings (/portfolio), on a world
  # that has every finding a page can show at once. Which holdings a finding
  # names is test/portfolixir_web/dashboard/widgets/data_notes_test.exs; the
  # bonds on two scales, the quotes that contradict their bookings and the
  # days before 1970 are bond_master_data_live_test.exs,
  # implausible_quote_live_test.exs and displayed_dates_live_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      delivery!: 5,
      deposit!: 3,
      deposit!: 4,
      depot!: 3,
      put_quote!: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [classes: 2, controls: 1, document: 1, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock

  @notes "#portfolio-data-quality [role='status'][data-role='dq-notes']"

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  defp security!(name, opts \\ []), do: create_security!([name: name, ticker: nil] ++ opts)

  # User story (#406, #561, #570, #703, #779, #792; UX-DR17; #1351, board 01
  # ③ ④ ⑤ and pick Q1):
  # As a local portfolio maintainer looking at a total that may be wrong,
  # I want each finding as a note at its own severity that says what it does to
  # the total, names what it found and holds its remedy: the problems first,
  # then what the totals leave out, and what only qualifies them folded into
  # one line,
  # so that I read what is wrong or missing at once, and a count is a path to
  # act.
  #
  # Acceptance criteria:
  # - A negative holding is a problem: each depot's quantity, the total across
  #   the depots, and a link to the security's transactions, outside the
  #   clamped text. No repair is offered (ADR-0028).
  # - A position without any price and one whose price has no rate to EUR are
  #   told apart; the second and a cash account without a rate say the amount
  #   in their own currency, nothing converted (UX-DR25). They clamp and never
  #   fold.
  # - The rates are fetched from the note that needs them, from no other place.
  # - A position valued at its last trade price and one at an old quote are
  #   named, the second with the day of its price.
  # - The cash table marks the account it leaves out in its own row.
  test "every finding is a note at its severity, with what it names and its remedy", %{conn: conn} do
    world = base_world()
    second = %{world | depot: depot!(world.portfolio, world.cash, "Second Depot")}
    deposit!(world, "5000", days_ago(60))

    fresh = security!("World ETF")
    buy!(world, fresh, quantity: "8", price: "100")
    put_quote!(fresh, Clock.today(), "110")

    doomed = security!("Doomed Co.")
    delivery!(world, "outbound_delivery", doomed, "400", days_ago(2))
    delivery!(second, "inbound_delivery", doomed, "100", days_ago(5))

    deliver_untraded!(world, security!("Delivered Co."), "3", date: days_ago(5))
    foreign = security!("Space Exploration Co.", currency: "USD")
    deliver_untraded!(world, foreign, "5", date: days_ago(5))
    put_quote!(foreign, days_ago(1), "120")
    dollars = %{world | cash: cash!(world.portfolio, "USD Cash", "USD")}
    deposit!(dollars, "500", days_ago(2), currency: "USD")

    buy!(world, security!("Traded Co."), quantity: "2", price: "30")
    old = security!("Old Quote Co.")
    buy!(world, old, quantity: "3", price: "20")
    put_quote!(old, days_ago(40), "21")

    page = open(conn, "/portfolio")
    assert text(page, "#portfolio-data-quality h2") =~ "Data quality"

    assert notes(page, "#{@notes} > .data-note") == [
             {"dq-negative-holdings", "problem",
              "One security has an impossible negative holding quantity — likely an unmodeled corporate action from an imported history. Repair the transaction history:",
              []},
             {"dq-no-price", "attention",
              "2 held positions have no price at all and are missing from the totals: Doomed Co., Delivered Co.",
              ["/securities?dq=missing_quote&holding=held"]},
             {"dq-missing-fx", "attention",
              "One held position has a price but no exchange rate to EUR stored, so it is missing from the totals: Space Exploration Co. (120.00 USD).",
              []},
             {"dq-unvalued-cash", "attention",
              "One cash account is not counted in the totals because there is no exchange rate to EUR: USD Cash (500.00 USD).",
              []}
           ]

    fold = "#{@notes} > details[data-role='folded-notes']:last-child"
    assert "data-note-group--attention" in classes(page, fold)
    assert text(page, "#{fold} > summary") =~ ~r/1 Attention.*1 Note/

    assert notes(page, "#{fold} .data-note") == [
             {"dq-trade-priced", "note",
              "One held position is valued at its last trade price, so the total is not current: Traded Co.",
              ["/securities?dq=stale_quote"]},
             {"dq-stale-priced", "attention",
              "One held position is valued at a quote older than 7 days, so the totals may be stale — mark it retired if its listing ended, or sync its quotes: Old Quote Co. (#{days_ago(40)})",
              ["/securities?dq=stale_quote&holding=held"]}
           ]

    actions = &element(page, "#{@notes} [data-role='#{&1}'] .data-note__actions")

    assert text(actions.("dq-negative-holdings")) ==
             "Doomed Co. (Main Depot: -400.00 · total across depots -300.00)"

    assert controls(actions.("dq-negative-holdings")) ==
             [{"a", ["/securities/#{doomed.id}?tab=transactions"]}]

    assert text(actions.("dq-missing-fx")) == "Sync exchange rates"
    assert [_once] = page |> document() |> Floki.find("[phx-click='sync_rates']")

    unvalued = "#portfolio-cash table.cash-table tr:has([data-role='cash-unvalued'])"
    assert texts(page, unvalued) == ["USD Cash 500.00 USD ⚠ no exchange rate"]
  end

  # Each note `selector` finds: what it is, its severity, what it says, and
  # where the text itself links to. Every note clamps under an id of its own.
  defp notes(page, selector) do
    for note <- page |> document() |> Floki.find(selector) do
      assert ["data-note", "data-note--" <> severity, "data-note--clamped"] =
               classes(note, ".data-note")

      [role] = Floki.attribute(note, "data-role")
      assert [_id] = Floki.attribute(note, "id"), role
      said = Floki.find(note, ".data-note__text")

      {role, severity, text(said), said |> Floki.find("a") |> Floki.attribute("href")}
    end
  end

  # User story (#1055, board J2; UX-DR25 clause 2):
  # As a local portfolio maintainer reading German, with a cash account the
  # totals leave out for want of a rate,
  # I want the note to say how much money that is, in the account's own
  # currency and the house format,
  # so that I know what the total leaves out, not only which account.
  #
  # Acceptance criteria:
  # - A balance is written "1.850,00 USD"; one below a cent keeps its digits.
  # - An empty account holds nothing the total leaves out and is not named.
  # - Where no position misses a rate, this note holds the control that
  #   fetches them.
  test "the note on cash without a rate names each balance, in German", %{conn: conn} do
    world = base_world()

    for {name, balance} <- [{"USD Cash", "1850"}, {"Cent USD", "0.004"}, {"Leer USD", nil}] do
      account = cash!(world.portfolio, name, "USD")
      if balance, do: deposit!(%{world | cash: account}, balance, days_ago(2), currency: "USD")
    end

    page = open(german(conn), "/portfolio")
    note = "#{@notes} > [data-role='dq-unvalued-cash']"

    said = text(page, "#{note} .data-note__text")
    assert said =~ "2 Verrechnungskonten zählen nicht in die Summen"
    assert said =~ "USD Cash (1.850,00 USD)"
    assert said =~ "Cent USD (0,004 USD)"
    refute said =~ "Leer USD"

    assert text(page, "#{note} .data-note__actions") == "Wechselkurse synchronisieren"
  end

  # User story (#1366, Sprint 29 PR 2's fixer on #1461):
  # As the operator reading the note "no price at all",
  # I want its link to open the securities it counts,
  # so that the list I land on holds the positions the note named, not every
  # unquoted security of the catalogue.
  #
  # Acceptance criteria:
  # - That list shows the held security without a quote and leaves out a
  #   watch-list security without one.
  test "the no-price note links the held securities without a price", %{conn: conn} do
    world = base_world()
    deliver_untraded!(world, security!("Held Unpriced AG"), "3", date: days_ago(10))
    security!("Watched Unpriced AG")

    page = open(conn, "/portfolio")

    [href] =
      page
      |> document()
      |> Floki.find("#{@notes} [data-role='dq-no-price'] a")
      |> Floki.attribute("href")

    list = open(conn, href)
    assert has_element?(list, "td", "Held Unpriced AG")
    refute has_element?(list, "td", "Watched Unpriced AG")
  end
end
