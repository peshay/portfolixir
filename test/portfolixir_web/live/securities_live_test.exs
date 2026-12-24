defmodule PortfolixirWeb.SecuritiesLiveTest do
  # The securities list itself: its shell, search, columns and what a row
  # can be given. Its filters are securities_filter_chips_test.exs, its cells
  # securities_render_cell_test.exs, a row's menu
  # securities_context_menu_test.exs.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.SecuritiesPage,
    only: [listed: 1, open_row_menu: 2, row_cells: 2, show_columns: 2]

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  # User story:
  # As a local portfolio maintainer opening Securities,
  # I want the list under its title at the page's full width, with its
  # search and its controls,
  # so that the table has the room, and an empty catalog tells me where to
  # start.
  #
  # Acceptance criteria:
  # - The page's title stands in the top bar; the list is a workspace, not a
  #   padded panel.
  # - The toolbar has the search field and the named controls; a header sorts
  #   by a button.
  # - With no security stored the list says so and names the way to add one.
  test "an empty catalog opens the list with its controls and says how to start", %{conn: conn} do
    view = open(conn, "/securities")

    assert text(view, "#app-topbar-title") == "Securities"
    assert has_element?(view, "main.app-main--workspace > #securities-panel.workspace-panel")
    refute has_element?(view, "#securities-panel.panel")

    assert attribute(view, "#securities-search-form input[name='query']", "aria-label") ==
             "Search securities"

    assert view |> document() |> Floki.attribute(".toolbar .toolbar-actions button", "aria-label") ==
             ["Add new", "Sync prices", "Columns"]

    assert text(view, "#more-filters-toggle") == "More filters"
    assert has_element?(view, "#securities-table thead button.sort-toggle", "Name")

    assert text(view, "#securities-table [data-role='empty-surface']") ==
             "No securities yet — click + to add one."
  end

  # User story (#450):
  # As a local portfolio maintainer,
  # I want the app dense without the browser's zoom, and a table's sort
  # buttons to look like headers,
  # so that more records fit the screen and sorting is part of the table.
  #
  # Acceptance criteria:
  # - Font size, bar height and paddings are the stylesheet's; nothing is
  #   zoomed or scaled.
  # - A sort button has no fill and no shadow of its own.
  test "the stylesheet sets the list's density and its sort headers" do
    app_css = File.read!("priv/static/app.css")

    for rule <- [
          "--density-font-size: 13px;",
          "--topbar-height: 52px;",
          "font-size: var(--density-font-size);",
          ".data-table tbody td {\n  padding: 7px 9px;",
          ".detail-pane {\n  margin-top: var(--space-3);\n  padding: var(--space-3);",
          ".sort-toggle::after"
        ],
        do: assert(app_css =~ rule, rule)

    refute app_css =~ ~r/\bzoom\s*:/
    refute app_css =~ ~r/transform:\s*scale\(/i

    [_, sort_toggle] = Regex.run(~r/\n\.sort-toggle \{([^}]*)\}/, app_css)
    assert sort_toggle =~ "background: transparent;"
    assert sort_toggle =~ "box-shadow: none;"
  end

  # User story (UX-DR13, #649, #651):
  # As a local portfolio maintainer,
  # I want the search to narrow the list as I type, and a search or a filter
  # without a hit to say so,
  # so that I find a security quickly and the page never tells me my catalog
  # is empty when my filter is merely narrow.
  #
  # Acceptance criteria:
  # - The search stands in the address, so the view can be linked.
  # - Without a hit the list names the search, or the active filters; the
  #   search field stays.
  test "typing narrows the list, and nothing found is not an empty catalog", %{conn: conn} do
    create_security!(name: "Arbolia Inc.")
    create_security!(name: "Bitcoin", asset_class: "crypto")

    view = open(conn, "/securities")
    assert listed(view) == ["Arbolia Inc.", "Bitcoin"]
    search = form(view, "#securities-search-form")

    render_change(search, %{"query" => "Arbolia"})
    assert_patch(view, "/securities?q=Arbolia")
    assert listed(view) == ["Arbolia Inc."]

    render_change(search, %{"query" => "zzz-no-match"})
    assert text(view, "#securities-table tbody") == ~s(No matches for "zzz-no-match".)
    assert attribute(view, "#securities-search", "value") == "zzz-no-match"

    render_change(search, %{"query" => ""})
    view |> element("#sec-chip-held") |> render_click()
    assert text(view, "#securities-table tbody") == "No matches for the active filters."
  end

  # User story (closing act, EH-3):
  # As the operator following a crafted link or typing a control character
  # into a search,
  # I want the page to find nothing rather than crash,
  # so that no search text can take the securities page down.
  #
  # Acceptance criteria:
  # - The address, the search field and the filter builder each answer a NUL
  #   with no match; the merge dialog's search stays open and offers none.
  test "a NUL in any securities search matches nothing and never crashes", %{conn: conn} do
    security = create_security!(name: "Arbolia Inc.")
    create_security!(name: "Arbor AG")
    nul = <<0>>

    assert conn |> open("/securities?q=%00") |> listed() == []

    view = open(conn, "/securities")
    view |> form("#securities-search-form", %{"query" => "Arb#{nul}olia"}) |> render_change()
    assert listed(view) == []

    view = open(conn, "/securities")
    view |> element("#more-filters-toggle") |> render_click()

    view
    |> element("#securities-filter-form")
    |> render_submit(%{"field" => "name", "operator" => "contains", "value" => "a#{nul}"})

    assert listed(view) == []

    view = open(conn, "/securities")
    open_row_menu(view, security)
    view |> element("#row-menu-#{security.id} [data-role='menu-merge']") |> render_click()
    merge_search = element(view, "#security-merge-dialog form[data-role='merge-search']")
    render_change(merge_search, %{merge: %{q: "Arbor"}})
    assert text(view, "#security-merge-dialog") =~ "Arbor AG"
    render_change(merge_search, %{merge: %{q: "Arbor#{nul}"}})
    refute text(view, "#security-merge-dialog") =~ "Arbor AG"
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to choose the columns of the list,
  # so that it shows what I work with and nothing else.
  #
  # Acceptance criteria:
  # - The picker's ticks are the columns shown; unticking one takes it out of
  #   the header.
  test "the picker's ticks are the columns of the list", %{conn: conn} do
    view = open(conn, "/securities")
    view |> element("#toggle-column-popover") |> render_click()

    ticked =
      for label <- view |> document() |> Floki.find("#column-picker label"),
          Floki.attribute(label, "input", "checked") != [],
          do: text(label)

    assert "Name" in ticked
    assert Enum.sort(ticked) == Enum.sort(header(view))

    view
    |> element("#column-picker form")
    |> render_change(%{"columns" => ["ticker_symbol", "isin"]})

    assert header(view) == ["Ticker", "ISIN"]
  end

  # The list's header cells, without the marker of the sorted one.
  defp header(view) do
    [_row_menu | titles] = texts(view, "#securities-table thead th")
    Enum.map(titles, &String.replace(&1, ~r/ [↑↓]$/u, ""))
  end

  # User story (#833, DESIGN.md → data-table):
  # As a local portfolio maintainer,
  # I want the latest price and the day's change in the list without choosing
  # a column, and the figures aligned by their decimal places,
  # so that I scan the prices down the column.
  #
  # Acceptance criteria:
  # - The columns shown unasked are the seven below; a close of 126.00 after
  #   120.00 reads 126.00 and +5.0%.
  # - Those two columns are marked numeric, header and cell; no text column
  #   is.
  test "the list opens on its default columns, the figures marked numeric", %{conn: conn} do
    security =
      create_security!(
        name: "Amberfell AG",
        ticker: "AMBF",
        isin: "XS0000900216",
        asset_class: "equity"
      )

    today = Portfolixir.Clock.today()
    put_quotes!(security, [{Date.add(today, -2), "120.00"}, {Date.add(today, -1), "126.00"}])

    view = open(conn, "/securities")

    assert header(view) ==
             ["Name", "Ticker", "ISIN", "Currency", "Asset class", "Latest price", "Day change %"]

    assert row_cells(view, security) ==
             ["AMBF", "XS0000900216", "EUR", "Equity", "126.00", "+5.0%"]

    assert texts(view, "#securities-table thead th.num") == ["Latest price", "Day change %"]
    assert texts(view, "#security-row-#{security.id} td.num") == ["126.00", "+5.0%"]
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to give a security its asset class in its row,
  # so that I close the gaps of my classification without leaving the list.
  #
  # Acceptance criteria:
  # - The class chosen is stored, and the row shows it in place of the
  #   control.
  # - The empty choice, and a choice for no security there is, change
  #   nothing.
  test "a class chosen in the row is stored; the empty choice changes nothing", %{conn: conn} do
    security = create_security!(name: "Amblewick", asset_class: nil)
    view = open(conn, "/securities")
    choice = "#security-row-#{security.id} form.quick-assign-form"

    for ignored <- [%{"asset_class" => ""}, %{"asset_class" => "equity", "id" => "0"}] do
      view |> element(choice) |> render_change(ignored)
      assert has_element?(view, choice), inspect(ignored)
      assert Catalog.get_security(security.id).asset_class == nil, inspect(ignored)
    end

    view |> element(choice) |> render_change(%{"asset_class" => "equity"})
    refute has_element?(view, choice)
    assert text(view, "#security-row-#{security.id} .badge") == "Equity"
    assert Catalog.get_security(security.id).asset_class == "equity"
  end

  # User story (#701):
  # As a local portfolio maintainer running the German instance,
  # I want the list's column headers in German like its cells,
  # so that I stop reading German values under English headers.
  #
  # Acceptance criteria:
  # - The header and the column picker, which read one registry, are German.
  test "the headers and the column picker are German on a German page", %{conn: conn} do
    view = conn |> german() |> open("/securities")

    german =
      ["Name", "Ticker", "ISIN", "Währung", "Anlageklasse", "Letzter Kurs", "Tagesänderung %"]

    assert header(view) == german

    view |> element("#toggle-column-popover") |> render_click()
    assert german -- texts(view, "#column-picker label") == []
  end

  # User story (#836):
  # As a local portfolio maintainer using a screen reader,
  # I want every control that opens something to announce its state,
  # so that I hear "collapsed" instead of nothing at all.
  #
  # Acceptance criteria:
  # - The row's kebab, the columns button and "More filters" carry
  #   `aria-expanded` as "false", and as "true" once opened.
  test "each control of the list that opens something says whether it is open", %{conn: conn} do
    security = create_security!(name: "Nordic Timber Holdings AB")
    view = open(conn, "/securities")

    for control <- [
          "#row-kebab-#{security.id}",
          "#toggle-column-popover",
          "#more-filters-toggle"
        ] do
      assert attribute(view, control, "aria-expanded") == "false", control
      view |> element(control) |> render_click()
      assert attribute(view, control, "aria-expanded") == "true", control
    end
  end

  # User story (security review 2026-10-12, H37):
  # As the operator sorting securities by market cap rank,
  # I want a click on the header to sort whatever is stored,
  # so that one value a provider once sent never takes the page down.
  #
  # Acceptance criteria:
  # - The first click sorts 5 before 12, by number, the second the other way;
  #   a rank stored as a word stands with the securities without one: behind
  #   the ranked, then before them.
  # - The third click is the list's own order again.
  test "a click on the rank's header sorts by number, and by the name again", %{conn: conn} do
    for {name, rank} <- [{"Caldbeck Coin", 12}, {"Easton Coin", 5}, {"Dulwich Coin", "unranked"}],
        do: overwrite!(create_security!(name: name), attributes: %{"market_cap_rank" => rank})

    view = open(conn, "/securities")
    show_columns(view, ["name", "attr_market_cap_rank"])

    for {names, marker} <- [
          {["Easton Coin", "Caldbeck Coin", "Dulwich Coin"], " ↑"},
          {["Dulwich Coin", "Caldbeck Coin", "Easton Coin"], " ↓"},
          {["Caldbeck Coin", "Dulwich Coin", "Easton Coin"], ""}
        ] do
      header = "#securities-table button[phx-value-key='attr_market_cap_rank']"
      view |> element(header) |> render_click()
      assert listed(view) == names, marker
      assert text(view, header) == "Market cap rank" <> marker
    end
  end

  describe "detail pane — transactions tab" do
    # User story:
    # As a local portfolio maintainer,
    # I want to see all ledger transactions that touched this security,
    # so that I can audit my buys and sells without scanning every portfolio.
    #
    # Acceptance criteria:
    # - When the security has no transactions a localized empty state shows.
    # - Each transaction renders date, type, quantity, price, fees, taxes,
    #   portfolio and depot names, and notes.
    # - Transactions are listed newest first.
    # - Decimal values format identically to the rest of the app (via the
    #   existing format helpers — no float drift).

    alias Portfolixir.Ledger
    alias Portfolixir.Portfolios

    setup do
      {:ok, security} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Arbolia Inc.",
          ticker_symbol: "ARBL",
          isin: "USEXMPL10014",
          currency_code: "USD",
          asset_class: "equity"
        })

      {:ok, portfolio} =
        Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
          name: "Local Portfolio",
          base_currency_code: "EUR"
        })

      {:ok, cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: "Local Cash",
          # The security trades in USD and every booking below is USD, so the
          # linked cash account is USD to keep the booking currency and the
          # cash account consistent (issue #343).
          currency_code: "USD"
        })

      {:ok, depot} =
        Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: "Main Depot"
        })

      {:ok, security: security, portfolio: portfolio, cash: cash, depot: depot}
    end

    # User story:
    # As a local portfolio maintainer with Portfolio Performance history,
    # I want the transactions detail tab to render dividend rows with no
    # quantity or unit price,
    # so that non-trade bookkeeping entries do not crash the security page.
    #
    # Acceptance criteria:
    # - A dividend transaction with nil quantity and price renders in the
    #   security transactions tab.
    # - Missing quantity and price display as a dash instead of raising.
    # - The dividend gross amount remains visible.
    # - The LiveView stays mounted on the transactions tab.
    test "transactions tab renders non-trade rows with missing quantity and price",
         %{conn: conn, security: security, portfolio: portfolio, cash: cash} do
      {:ok, _dividend} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "dividend",
          date: ~D[2026-03-15],
          gross_amount: Decimal.new("12.34"),
          fees: Decimal.new("0"),
          taxes: Decimal.new("0"),
          currency_code: "USD",
          notes: "Quarterly dividend"
        })

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=transactions")

      panel = element(view, "#detail-tab-panel-transactions") |> render()
      assert panel =~ "dividend"
      assert panel =~ "Quarterly dividend"
      assert panel =~ "12.34"
      assert panel =~ "—"
      assert has_element?(view, "#detail-tab-transactions[aria-selected='true']")
    end

    test "quotes tab lists the price history newest-first",
         %{conn: conn, security: security} do
      today = Date.utc_today()

      {:ok, _} =
        Quotes.upsert_many(security.id, [
          %{date: today, close: "150.00", source: "manual"},
          %{date: Date.add(today, -3), close: "148.00", source: "manual"},
          %{date: Date.add(today, -10), close: "120.00", source: "manual"}
        ])

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=quotes")

      panel = element(view, "#detail-tab-panel-quotes") |> render()
      assert panel =~ "150.00"
      assert panel =~ "120.00"
      assert panel =~ Date.to_iso8601(today)

      # Newest first: today's quote appears before the older one. Read in
      # the table: since Sprint 17 V2 the panel's head also names the first
      # and last manual date in its note.
      table = element(view, "#detail-tab-panel-quotes .detail-quotes-table") |> render()
      [_, today_idx | _] = String.split(table, Date.to_iso8601(today), parts: 2)

      [_, older_idx | _] =
        String.split(table, Date.to_iso8601(Date.add(today, -10)), parts: 2)

      assert String.length(today_idx) > String.length(older_idx)
    end

    test "holdings tab renders per-portfolio rows with current value",
         %{conn: conn, security: security, portfolio: portfolio, cash: cash, depot: depot} do
      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-01-10],
          quantity: Decimal.new("10"),
          price: Decimal.new("100.00"),
          fees: Decimal.new("0"),
          taxes: Decimal.new("0"),
          currency_code: "USD"
        })

      {:ok, _} =
        Quotes.upsert_many(security.id, [
          %{date: Date.utc_today(), close: "150.00", source: "manual"}
        ])

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=holdings")

      panel = element(view, "#detail-tab-panel-holdings") |> render()
      # ADR-0024: the internal portfolio is not surfaced as a grouping column.
      refute panel =~ "Local Portfolio"
      assert panel =~ "Main Depot"
      assert panel =~ "1,500.00"
      # 10 * (150 - 100) = +500 unrealised P&L
      assert panel =~ "+500"
    end

    test "lists transactions newest-first with type, qty, price, portfolio and depot",
         %{conn: conn, security: security, portfolio: portfolio, cash: cash, depot: depot} do
      {:ok, _earlier} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-01-10],
          quantity: Decimal.new("5"),
          price: Decimal.new("150.00"),
          fees: Decimal.new("1.50"),
          taxes: Decimal.new("0"),
          currency_code: "USD",
          notes: "Initial entry"
        })

      {:ok, _later} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "sell",
          date: ~D[2026-04-22],
          quantity: Decimal.new("2"),
          price: Decimal.new("180.00"),
          fees: Decimal.new("1.20"),
          taxes: Decimal.new("0.50"),
          currency_code: "USD"
        })

      {:ok, view, _html} =
        live(conn, "/securities/#{security.id}?tab=transactions")

      panel = element(view, "#detail-tab-panel-transactions") |> render()

      # Both transactions show
      assert panel =~ "2026-04-22"
      assert panel =~ "2026-01-10"
      assert panel =~ "Buy"
      assert panel =~ "Sell"

      # Quantities + prices + fees rendered as decimals
      assert panel =~ "150.00"
      assert panel =~ "180.00"
      assert panel =~ "Main Depot"
      # ADR-0024: the internal portfolio is not surfaced as a grouping column.
      refute panel =~ "Local Portfolio"
      assert panel =~ "Initial entry"

      # Newest first: the April row appears before the January row
      [_, april_idx | _] = String.split(panel, "2026-04-22", parts: 2)
      [_, january_idx | _] = String.split(panel, "2026-01-10", parts: 2)
      assert String.length(april_idx) > String.length(january_idx)
    end
  end

  describe "holdings tab — per-position bucket override (issue #446)" do
    setup do
      {:ok, security} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "ACME",
          currency_code: "USD"
        })

      {:ok, portfolio} =
        Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
          name: "Main",
          base_currency_code: "EUR"
        })

      {:ok, cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: "Cash",
          currency_code: "USD"
        })

      {:ok, depot} =
        Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: "Main Depot"
        })

      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          security_id: security.id,
          type: "buy",
          date: ~D[2026-01-10],
          quantity: Decimal.new("10"),
          price: Decimal.new("100.00"),
          fees: Decimal.new("0"),
          taxes: Decimal.new("0"),
          currency_code: "USD"
        })

      {:ok, security: security, portfolio: portfolio, cash: cash, depot: depot}
    end

    # User story:
    # As a local portfolio maintainer,
    # I want to override the buckets on one position, including a deliberate
    # explicit-empty choice that is distinct from inheriting the depot default,
    # so that a single holding can be scoped precisely.
    #
    # Acceptance criteria:
    # - The holdings tab shows the per-position override control with the three
    #   modes (inherit, explicit-empty, explicit list).
    # - Choosing a specific bucket records an explicit override.
    # - Choosing "no buckets (excluded)" records the explicit-empty state, which
    #   the context reports as :explicit_empty (not :inherit).
    test "records an explicit override and an explicit-empty override distinctly",
         %{conn: conn, security: security, depot: depot} do
      {:ok, core} = Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{name: "Core"})

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=holdings")

      # The override control and the inherit-vs-explicit-empty distinction render.
      assert has_element?(view, "#position-buckets-#{depot.id}")
      assert render(view) =~ "No buckets (excluded)"
      assert render(view) =~ "Inherit from depot"

      # An explicit set: pick Core.
      view
      |> form("#position-buckets-#{depot.id} form", %{
        "mode" => "explicit",
        "bucket_ids" => ["#{core.id}"]
      })
      |> render_submit()

      assert Buckets.position_override(depot.id, security.id) == {:explicit, [core.id]}

      # Explicit-empty: deliberately no buckets, distinct from inherit.
      view
      |> form("#position-buckets-#{depot.id} form", %{"mode" => "empty"})
      |> render_submit()

      assert Buckets.position_override(depot.id, security.id) == :explicit_empty

      # Back to inherit clears the override.
      view
      |> form("#position-buckets-#{depot.id} form", %{"mode" => "inherit"})
      |> render_submit()

      assert Buckets.position_override(depot.id, security.id) == :inherit
    end

    # User story:
    # As a local portfolio maintainer,
    # I want the inherit option to name the depot's default buckets,
    # so that I can see what "inherit" will actually apply before choosing it.
    #
    # Acceptance criteria:
    # - The inherit label lists the depot's default bucket names.
    test "the inherit option shows the depot's default bucket names",
         %{conn: conn, security: security, depot: depot} do
      {:ok, core} = Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{name: "Core"})
      :ok = Buckets.set_depot_default_buckets(Portfolixir.Actor.owner_ui(), depot, [core.id])

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=holdings")

      assert has_element?(view, "[data-role='inherited-buckets']", "Core")
    end

    # User story:
    # As a local portfolio maintainer,
    # I want a stale bucket id on a position override to fail cleanly,
    # so that a concurrent delete produces a friendly error, not a crash.
    #
    # Acceptance criteria:
    # - Submitting an explicit override with a non-existent bucket id shows the
    #   "bucket no longer exists" error and records no override.
    test "an explicit override with a stale bucket id surfaces a friendly error",
         %{conn: conn, security: security, depot: depot} do
      {:ok, core} = Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{name: "Core"})

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=holdings")

      # Deleting the bucket behind the rendered form makes the submitted id stale.
      {:ok, _} = Buckets.delete_bucket(Portfolixir.Actor.owner_ui(), core)

      html =
        view
        |> form("#position-buckets-#{depot.id} form", %{
          "mode" => "explicit",
          "bucket_ids" => ["#{core.id}"]
        })
        |> render_submit()

      assert html =~ "That bucket no longer exists"
      assert Buckets.position_override(depot.id, security.id) == :inherit
    end
  end
end
