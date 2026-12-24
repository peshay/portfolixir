defmodule PortfolixirWeb.PortfolioDataQualityTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.WorldFixtures

  defp seed_world do
    world = WorldFixtures.base_world(name: "Mein Depot", cash_name: "Giro", depot_name: "Depot")

    {:ok, _} = Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    security = WorldFixtures.create_security!(name: "World ETF", ticker: "WLD")
    WorldFixtures.deposit!(world, "1000", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(world, security, quantity: "8", price: "100")
    WorldFixtures.put_quote!(security, Date.utc_today(), "110")

    Map.put(world, :security, security)
  end

  defp deliver!(world, security, quantity, currency) do
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: Date.add(Date.utc_today(), -5),
        quantity: quantity,
        currency_code: currency
      })
  end

  # User story (#406):
  # As a local portfolio maintainer,
  # I want the data-quality warning to distinguish "no price at all" from
  # "price known, but no exchange rate to EUR stored",
  # so that the warning tells the truth: a priced USD position is not claimed
  # to have "no price at all" while its detail page shows one.
  #
  # Acceptance criteria:
  # - A position with no resolvable price is listed under "no price at all".
  # - A position with a native price but no FX path is listed separately,
  #   showing the price with its currency (owner decision 2026-07-31).
  # - Neither position appears in the other list.
  test "distinguishes no-price from missing-FX positions in the data-quality warning",
       %{conn: conn} do
    world = seed_world()

    # No price at all: delivered, never quoted, never traded.
    {:ok, dark} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Delivered Co.",
        ticker_symbol: "DLVR",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, dark, "3", "EUR")

    # Priced (quote) but no USD->EUR rate stored.
    {:ok, spacey} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Space Exploration Co.",
        ticker_symbol: "SPACE",
        currency_code: "USD",
        asset_class: "equity"
      })

    deliver!(world, spacey, "5", "USD")
    WorldFixtures.put_quote!(spacey, Date.add(Date.utc_today(), -1), "120")

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    no_price = view |> element(~s([data-role="dq-no-price"])) |> render()
    assert no_price =~ "no price at all"
    assert no_price =~ "Delivered Co."
    refute no_price =~ "Space Exploration Co."

    missing_fx = view |> element(~s([data-role="dq-missing-fx"])) |> render()
    assert missing_fx =~ "Space Exploration Co."
    assert missing_fx =~ "120.00"
    assert missing_fx =~ "USD"
    assert missing_fx =~ "no exchange rate to EUR"
    refute missing_fx =~ "Delivered Co."
  end

  # User story (#792, UX-DR17 — the Wealth list; Component Patterns → Data
  # quality — Wealth):
  # As a local portfolio maintainer reading the Wealth data-quality block,
  # I want each finding as a data note at its own severity with its remedy
  # inside the note,
  # so that the exchange-rate sync sits next to the finding that needs it and
  # not 900 px lower under a tutorial sentence.
  #
  # Acceptance criteria:
  # - One role="status" region holds the notes; each condition is a data note
  #   at its inventory severity (no price, missing FX and unvalued cash at
  #   attention), glyph and word included.
  # - The FX-sync control lives inside the missing-FX note; the standalone
  #   button and the helper paragraph under the cash table are gone.
  # - The cash table marks the unvalued account in its own row, and the
  #   balances pointer is a plain link.
  # - The unvalued-cash note names each account with its native balance and
  #   currency, "USD Cash (500.00 USD)", the shape the missing-FX note
  #   prints a native price in — nothing converted (UX-DR25 clause 2, board
  #   J2's before/after, #1055).
  test "the findings are data notes at their severity with the remedy inside", %{conn: conn} do
    world = seed_world()

    {:ok, dark} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Delivered Co.",
        ticker_symbol: "DLVR",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, dark, "3", "EUR")

    {:ok, spacey} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Space Exploration Co.",
        ticker_symbol: "SPACE",
        currency_code: "USD",
        asset_class: "equity"
      })

    deliver!(world, spacey, "5", "USD")
    WorldFixtures.put_quote!(spacey, Date.add(Date.utc_today(), -1), "120")

    {:ok, usd_cash} =
      Portfolixir.Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "USD Cash",
        currency_code: "USD"
      })

    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), usd_cash, %{
        date: Date.add(Date.utc_today(), -2),
        amount: "500"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    region = "#portfolio-data-quality [role='status']"

    assert has_element?(
             view,
             "#{region} .data-note--attention[data-role='dq-no-price'] a[href='/securities?dq=missing_quote&holding=held']"
           )

    assert has_element?(
             view,
             "#{region} .data-note--attention[data-role='dq-missing-fx'] button[phx-click='sync_rates']",
             "Sync exchange rates"
           )

    assert has_element?(
             view,
             "#{region} .data-note--attention[data-role='dq-unvalued-cash']",
             "USD Cash (500.00 USD)"
           )

    assert has_element?(view, "#{region} .data-note .data-note__word", "Attention")
    refute has_element?(view, "#portfolio-cash button[phx-click='sync_rates']")
    refute html =~ "Fetch the latest exchange rates"

    assert has_element?(
             view,
             "#portfolio-cash table.cash-table [data-role='cash-unvalued']",
             "no exchange rate"
           )

    assert has_element?(
             view,
             "#portfolio-cash [data-role='cash-edit-pointer'] a[href='/portfolios']"
           )

    refute has_element?(view, "#portfolio-cash p.hint[data-role='cash-edit-pointer']")
  end

  # User story (#1055, board J2's before/after; UX-DR25 clause 2):
  # As a local portfolio maintainer reading German, with a cash account the
  # totals leave out for want of a rate,
  # I want the note to say how much money that is, in the account's own
  # currency and the house format, and the stacked notes not to touch,
  # so that I know what the total leaves out, not only which account.
  #
  # Acceptance criteria:
  # - The unvalued-cash note reads "USD Cash (1.850,00 USD)", and a balance
  #   below a cent keeps its digits, "Cent USD (0,004 USD)".
  # - An empty account in a currency without a rate holds nothing the total
  #   leaves out: the note does not name it, as the walk does not.
  # - The data-quality status region stacks its notes with the comparison
  #   notes' gap: a flex column, --space-2 apart.
  test "the unvalued-cash note prints the native balance, and the notes keep their gap",
       %{conn: conn} do
    world = seed_world()

    {:ok, usd_cash} =
      Portfolixir.Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "USD Cash",
        currency_code: "USD"
      })

    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), usd_cash, %{
        date: Date.add(Date.utc_today(), -2),
        amount: "1850"
      })

    {:ok, cent_cash} =
      Portfolixir.Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Cent USD",
        currency_code: "USD"
      })

    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), cent_cash, %{
        date: Date.add(Date.utc_today(), -2),
        amount: "0.004"
      })

    {:ok, _empty} =
      Portfolixir.Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Leer USD",
        currency_code: "USD"
      })

    conn = get(conn, "/portfolio?locale=de")
    {:ok, view, _html} = live(conn, "/portfolio?locale=de")
    render_async(view)

    note = "#portfolio-data-quality [data-role='dq-unvalued-cash']"

    assert has_element?(view, note, "2 Verrechnungskonten zählen nicht in die Summen")
    assert has_element?(view, note, "USD Cash (1.850,00 USD)")
    assert has_element?(view, note, "Cent USD (0,004 USD)")
    refute has_element?(view, note, "Leer USD")

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\[data-role="dq-notes"\]\s*\{\s*display:\s*flex;\s*flex-direction:\s*column;\s*gap:\s*var\(--space-2\);/
  end

  # User story (#561):
  # As a local portfolio maintainer reading the Wealth data-quality list,
  # I want each finding to link to the surface where it can be fixed,
  # so that a count is a path to act, not just a fact.
  #
  # Acceptance criteria:
  # - The "no price at all" finding links to the securities list pre-filtered
  #   to held securities without any quote (#1366: `holding=held`).
  # - The "valued at last trade price" finding links to the securities list
  #   pre-filtered to stale quotes.
  test "data-quality findings link to the pre-filtered securities list", %{conn: conn} do
    world = seed_world()

    {:ok, dark} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Delivered Co.",
        ticker_symbol: "DLVR",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, dark, "3", "EUR")

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    assert has_element?(
             view,
             ~s([data-role="dq-no-price"] a[href="/securities?dq=missing_quote&holding=held"])
           )
  end

  # User story (#406):
  # As a local portfolio maintainer,
  # I want a position that is priced only by a trade in another portfolio to
  # be valued in the totals instead of being warned about,
  # so that the totals and the security detail agree on the global
  # trade-price fallback (owner decision 2026-07-31).
  #
  # Acceptance criteria:
  # - A quote-less security delivered into one portfolio but traded in
  #   another is valued (trade-priced hint), not listed as unpriced.
  test "values a position priced only by another portfolio's trade", %{conn: conn} do
    world = seed_world()

    other = WorldFixtures.base_world(name: "Zweitdepot", cash_name: "Z Cash", depot_name: "Z")
    ghost = WorldFixtures.create_security!(name: "Ghost Co.", ticker: "GHST")
    WorldFixtures.deposit!(other, "500", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(other, ghost, quantity: "2", price: "30")

    deliver!(world, ghost, "7", "EUR")

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # Wording updated by #703: the row now states the consequence for the total,
    # and its count is the number of distinct securities named beneath it (the
    # rule its siblings already follow), so this one-security fixture reads in
    # the singular. Asserted count-independently -- the claim under test is that
    # the position is trade-priced rather than reported as unpriced.
    assert html =~ "last trade price"
    assert html =~ "the total is not current"
    refute html =~ "no price at all"
  end

  # User story (#570):
  # As a local portfolio maintainer with an imported history,
  # I want the data-quality report to list securities whose derived holding
  # quantity is negative — per depot and in total — with a link to the
  # security's transactions,
  # so that import debris from unmodeled corporate actions is surfaced for
  # repair instead of flowing silently into holdings and valuation.
  #
  # Acceptance criteria:
  # - The data-quality section lists the negative position with its depot
  #   name, the negative quantity and the security's total across depots.
  # - The entry links to the security's transactions
  #   (/securities/:id?tab=transactions). No repair wizard is offered
  #   (rescope 2026-07-31; wizards beyond splits stay gated by ADR-0028).
  test "lists negative holdings per depot with totals, linking to the transactions",
       %{conn: conn} do
    world = seed_world()

    {:ok, doomed} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Doomed Co.",
        ticker_symbol: "DOOM",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, doomed, "100", "EUR")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: doomed.id,
        type: "outbound_delivery",
        date: Date.add(Date.utc_today(), -2),
        quantity: "500",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    negative = view |> element(~s([data-role="dq-negative-holdings"])) |> render()
    assert negative =~ "Doomed Co."
    assert negative =~ "Depot"
    assert negative =~ "-400"
    assert negative =~ ~s(href="/securities/#{doomed.id}?tab=transactions")
    refute negative =~ "wizard"
  end

  # User story (#570):
  # As a local portfolio maintainer,
  # I want negative-quantity positions visibly marked on the allocation
  # surfaces instead of blending in,
  # so that a valued-but-impossible position is recognisable as import
  # debris wherever its value shows up.
  #
  # Acceptance criteria:
  # - The flat allocation worklist marks the negative position with a
  #   text chip (no colour-only signal, UX-DR7).
  test "marks negative-quantity positions in the allocation worklist", %{conn: conn} do
    world = seed_world()

    {:ok, doomed} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Doomed Co.",
        ticker_symbol: "DOOM",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, doomed, "100", "EUR")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: doomed.id,
        type: "outbound_delivery",
        date: Date.add(Date.utc_today(), -2),
        quantity: "500",
        currency_code: "EUR"
      })

    # A quote makes the negative position valued, so it reaches allocation.
    WorldFixtures.put_quote!(doomed, Date.utc_today(), "10")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()
    flat = view |> element(~s([data-role="flat-positions"])) |> render()

    assert flat =~ "Doomed Co."
    assert flat =~ ~s(data-role="negative-holding")
    assert flat =~ "negative quantity"
  end

  # User story (#703; feedback triage 2026-08-15 F4):
  # As a local portfolio maintainer looking at a distorted total,
  # I want the "no current quote" finding to say what it does to the total and
  # to name the positions doing it,
  # so that the one row I have to act on stops being the one row that does not
  # say what to act on.
  #
  # Two defects in one row, with different fixes:
  #   * NAMING -- every other row in this list joins its entries (`no_price`,
  #     `missing_fx`, `unvalued_cash` all name their securities). `trade_priced`
  #     stated a count and stopped, which is a one-line inconsistency against
  #     its own siblings.
  #   * DUPLICATION -- the Overview and the Wealth page rendered the same
  #     sentence linking to the same filtered list. That is not automatically
  #     wrong: the Overview is the "does anything need me?" surface and Wealth
  #     is where the number is distorted. So they are split by role rather than
  #     de-duplicated by deletion -- the Overview keeps the count as the ALARM,
  #     Wealth states the CONSEQUENCE and names the positions.
  #
  # Acceptance criteria:
  # - The Wealth row names the trade-priced positions.
  # - The Wealth row states the consequence for the total, not just the fact.
  # - The Overview keeps its terse count and its link (since issue 1417 to
  #   the held list).
  test "the trade-priced finding names its positions and states the consequence",
       %{conn: conn} do
    world = seed_world()

    other = WorldFixtures.base_world(name: "Zweitdepot", cash_name: "Z Cash", depot_name: "Z")
    ghost = WorldFixtures.create_security!(name: "Ghost Co.", ticker: "GHST")
    WorldFixtures.deposit!(other, "500", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(other, ghost, quantity: "2", price: "30")

    deliver!(world, ghost, "7", "EUR")

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert has_element?(view, "#portfolio-data-quality h2", "Data quality")

    # It names the position -- the whole point of the row.
    assert has_element?(
             view,
             ~s([data-role="dq-trade-priced"]),
             "valued at its last trade price"
           )

    assert html =~ "Ghost Co."

    # It states what this does to the total, rather than restating the alarm.
    assert html =~ "not current"

    # ...and still links to where it is fixed.
    assert has_element?(
             view,
             ~s([data-role="dq-trade-priced"] a[href="/securities?dq=stale_quote"])
           )
  end

  test "the Overview keeps the terse alarm and its link", %{conn: conn} do
    world = seed_world()

    other = WorldFixtures.base_world(name: "Drittdepot", cash_name: "D Cash", depot_name: "D")
    ghost = WorldFixtures.create_security!(name: "Ghost Co.", ticker: "GHST")
    WorldFixtures.deposit!(other, "500", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(other, ghost, quantity: "2", price: "30")

    deliver!(world, ghost, "7", "EUR")

    {:ok, view, _html} = live(conn, "/")
    html = render_async(view)

    assert has_element?(
             view,
             ~s(a[data-role="dq-quotes"][href="/securities?dq=stale_quote&holding=held"])
           )

    # The alarm stays a count: the Overview does not name positions.
    refute html =~ "not current"
  end

  # User story (#779 and #610, Lane X step 3 — the human half):
  # As a local portfolio maintainer,
  # I want the Wealth page's data-quality section to name the held positions
  # whose quote is older than the staleness threshold, with the date each
  # price is from and the remedy,
  # so that I learn which holdings to mark retired — the flag the walk keys
  # on — instead of reading a stale close as today's value.
  #
  # Acceptance criteria:
  # - A held position with a quote older than the threshold is listed under
  #   its own row, named with the date of its price.
  # - The row names the remedy (retire, or sync quotes) and links to the
  #   securities list pre-filtered to held, stale-quoted securities.
  # - A freshly quoted position is not listed.
  test "the stale-quote finding names held positions with the date of their price",
       %{conn: conn} do
    world = seed_world()
    old = WorldFixtures.create_security!(name: "Old Quote Co.", ticker: "OLDQ")
    old_day = Date.add(Date.utc_today(), -40)
    WorldFixtures.buy!(world, old, quantity: "3", price: "20")
    WorldFixtures.put_quote!(old, old_day, "21")

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert has_element?(view, ~s([data-role="dq-stale-priced"]))
    assert html =~ "Old Quote Co."
    assert html =~ Date.to_iso8601(old_day)
    assert html =~ "retired"
    # Scoped to the note: a document-wide regex would bridge the note to any
    # later mention of the security elsewhere on the page (the #814 positions
    # table lists every holding, including the fresh one).
    refute view |> element(~s([data-role="dq-stale-priced"])) |> render() =~ "World ETF"

    assert has_element?(
             view,
             ~s([data-role="dq-stale-priced"] a[href="/securities?dq=stale_quote&holding=held"])
           )
  end

  # Closing-act finding (UAT persona, Sprint 11): the remedy the finding
  # names must clear it — a retired holding's stale quote is expected.
  test "retiring the stale-quoted holding clears the finding", %{conn: conn} do
    world = seed_world()
    old = WorldFixtures.create_security!(name: "Old Quote Co.", ticker: "OLDQ")
    WorldFixtures.buy!(world, old, quantity: "3", price: "20")
    WorldFixtures.put_quote!(old, Date.add(Date.utc_today(), -40), "21")

    {:ok, _retired} =
      Portfolixir.Catalog.update_security(Portfolixir.Actor.owner_ui(), old, %{is_retired: true})

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    refute has_element?(view, ~s([data-role="dq-stale-priced"]))
  end

  # User story (PR #1102, review finding 4):
  # As a maintainer following a Wealth data-quality row to the securities
  # list it links to,
  # I want the no-price and the trade-priced rows to name only what that
  # list holds,
  # so that retiring a holding clears the row as it clears the list.
  #
  # Acceptance criteria:
  # - A held never-priced holding and a held trade-priced one are named in
  #   their rows, and each is in the set its row links to (missing_quote,
  #   stale_quote).
  # - Retired, neither row names them, and neither set lists them.
  test "retiring a no-price and a trade-priced holding clears both rows with their linked sets",
       %{conn: conn} do
    world = seed_world()

    {:ok, dark} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Dark Retired Co.",
        ticker_symbol: "DRKR",
        currency_code: "EUR",
        asset_class: "equity"
      })

    deliver!(world, dark, "3", "EUR")

    traded = WorldFixtures.create_security!(name: "Traded Retired Co.", ticker: "TRDR")
    WorldFixtures.buy!(world, traded, quantity: "2", price: "30")

    set = fn id -> Enum.map(DataQuality.list(id), & &1.security.name) end

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    assert view |> element(~s([data-role="dq-no-price"])) |> render() =~ "Dark Retired Co."
    assert "Dark Retired Co." in set.("missing_quote")

    assert view |> element(~s([data-role="dq-trade-priced"])) |> render() =~
             "Traded Retired Co."

    assert "Traded Retired Co." in set.("stale_quote")

    for security <- [dark, traded] do
      {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})
    end

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    refute has_element?(view, ~s([data-role="dq-no-price"]))
    refute has_element?(view, ~s([data-role="dq-trade-priced"]))
    refute "Dark Retired Co." in set.("missing_quote")
    refute "Traded Retired Co." in set.("stale_quote")
  end
end
