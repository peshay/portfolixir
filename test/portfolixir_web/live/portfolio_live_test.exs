defmodule PortfolixirWeb.PortfolioLiveTest do
  use PortfolixirWeb.ConnCase

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers, only: [controls: 1, node!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.WorldFixtures

  # An exchange-rate provider that always fails, to drive the sync error path
  # from the LiveView process (the per-process Fake can't be primed there).
  defmodule UnreachableFx do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider
    @impl true
    def id, do: :unreachable
    @impl true
    def fetch(_opts), do: {:error, :unreachable}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want one Wealth area showing value, cash quote, TTWROR on the Holdings
  # tab and the value-weighted allocation donut with drift on the
  # Allocation & targets tab (ADR-0022), plus a way to set a cash balance,
  # so that the weekly check works in the app, not only over the API.
  #
  # Acceptance criteria:
  # - The page paints immediately; the heavy figures load asynchronously and
  #   fill in (no blocking dead render, no double computation).
  # - The page shows total incl. cash, the cash quote, the period TTWROR and
  #   the money-weighted IRR, formatted for the locale (en: 1,080.00).
  # - On the Allocation & targets tab the donut renders one slice per category
  #   in the category colour, and the drift table compares actual vs. target.
  # - Switching the period re-chains the cached daily series instantly.
  # - Submitting the set-balance form records a snapshot and refreshes the
  #   shown balances.
  # - Data-quality hints expose unpriced and trade-priced positions.
  # - Without a portfolio the page points to creating one.

  defp seed_world do
    %{portfolio: portfolio} =
      world = WorldFixtures.base_world(name: "Mein Depot", cash_name: "Giro", depot_name: "Depot")

    security = WorldFixtures.create_security!(name: "World ETF", ticker: "WLD")

    today = Date.utc_today()
    start = Date.add(today, -10)

    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "8", price: "100", date: start)

    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "110"}])

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core",
        color: "#2563eb"
      })

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        core.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => core.id, "target_weight" => "0.6"}
      ])

    Map.merge(world, %{classification: classification, core: core, security: security})
  end

  test "loads the holdings figures asynchronously and shows the totals", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")

    html = render_async(view)

    # Securities 8 × 110 = 880, cash 200, total 1080, cash quote 18.5%.
    assert html =~ "1,080.00"
    assert html =~ "880.00"
    assert html =~ "18.5"
    # TTWROR: 1000 -> 1080 with the deposit neutralised = 8%.
    assert html =~ "8.0"
    # The money-weighted IRR KPI renders next to the TTWROR KPI.
    assert html =~ ~s(id="kpi-irr")
    assert html =~ "IRR"
  end

  # User story (#577):
  # As a local portfolio maintainer with more than one internal portfolio,
  # I want the TTWROR/IRR to cover exactly the accounts the header total
  # covers, so that the performance card needs no scope disclaimer and never
  # shows the first portfolio's return next to an all-accounts total.
  #
  # Acceptance criteria:
  # - With two portfolios and no view picked, the performance figures span
  #   both portfolios (the Everything scope of the header total).
  # - The scope disclaimer that existed because of the old first-portfolio
  #   walk is gone.
  test "the performance figures cover all portfolios, like the header total",
       %{conn: conn} do
    seed_world()

    second =
      WorldFixtures.base_world(name: "Zweitdepot", cash_name: "Giro 2", depot_name: "Depot 2")

    WorldFixtures.deposit!(second, "500", Date.add(Date.utc_today(), -5))

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # Header total spans both portfolios: 1,080 + 500.
    assert html =~ "1,580.00"
    # So does the TTWROR: 1000 -> 1080 with both deposits neutralised, on a
    # 1,500 base = +5.3%, not the first portfolio's +8%.
    assert html =~ "5.3"
    refute has_element?(view, "[data-role='performance-scope-hint']")
    refute html =~ "Performance covers"
  end

  # The balance snapshot itself is recorded from the per-row dialog on
  # Accounts & depots since #670 — covered in portfolio_accounts_live_test.

  # User story:
  # As a local portfolio maintainer with a foreign-currency cash account,
  # I want a button to refresh exchange rates from the portfolio page,
  # so that I can pull a missing rate and have the cash valued without leaving
  # the app or waiting for the 12 h background sync (issue #432).
  #
  # Acceptance criteria (UAT fix rounds: background run, inline status — no
  # toast; tactile button feedback because the sub-second sync made the
  # disabled state invisible):
  # - A "Sync exchange rates" button is shown in the cash section.
  # - Clicking it starts a background sync: while it runs the button is
  #   disabled and shows an inline spinner with "Syncing…".
  # - On success the button itself confirms — disabled, "✓ Up to date" — for a
  #   flash window that a :clear_fx_flash message ends, then returns to its
  #   normal label.
  # - The result line is compact: "N rates updated" plus a local HH:MM time,
  #   not a verbose sentence, and no status toast.
  # Issue 792: the sync control lives inside the missing-FX finding's note,
  # so the tests below hold a USD position with no stored rate.
  defp seed_missing_fx!(world) do
    {:ok, spacey} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Space Exploration Co.",
        ticker_symbol: "SPACE",
        currency_code: "USD",
        asset_class: "equity"
      })

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: spacey.id,
        type: "inbound_delivery",
        date: Date.add(Date.utc_today(), -5),
        quantity: "5",
        currency_code: "USD"
      })

    WorldFixtures.put_quote!(spacey, Date.add(Date.utc_today(), -1), "120")
    world
  end

  test "syncs exchange rates in the background with inline status", %{conn: conn} do
    seed_world() |> seed_missing_fx!()

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert html =~ "Sync exchange rates"

    syncing =
      view
      |> element("#portfolio-data-quality button", "Sync exchange rates")
      |> render_click()

    # While the background run is in flight: disabled button with an inline
    # spinner and label. (Asserted on the click-time render — the fake sync
    # completes instantly, so a fresh element query would race completion.)
    assert syncing =~ "Syncing exchange rates…"
    assert syncing =~ ~r/<button[^>]*phx-click="sync_rates"[^>]*\sdisabled/
    assert syncing =~ ~r/<button[^>]*phx-click="sync_rates"[^>]*>[\s\S]*?class="spinner"/
    assert syncing =~ "Syncing…"

    # Drain the sync and the figure reloads it kicks off.
    render_async(view)
    html = render_async(view)

    # During the flash window the button stays disabled and confirms inline.
    button =
      view |> element(~s(#portfolio-data-quality button[phx-click="sync_rates"])) |> render()

    assert button =~ "Up to date"
    assert button =~ "✓"
    assert button =~ ~r/<button[^>]*\sdisabled/

    # Compact inline result line instead of a toast: count + local HH:MM.
    result = view |> element(~s([data-role="fx-sync-result"])) |> render()
    assert result =~ ~r/\d+ rates updated/
    assert result =~ ~r/\d{2}:\d{2}/
    refute result =~ "Recalculating figures"
    refute html =~ "status-toast--success"

    # The flash timer clears the confirmation and re-arms the button.
    send(view.pid, :clear_fx_flash)

    cleared =
      view |> element(~s(#portfolio-data-quality button[phx-click="sync_rates"])) |> render()

    assert cleared =~ "Sync exchange rates"
    refute cleared =~ "Up to date"
    refute cleared =~ ~r/<button[^>]*\sdisabled/
    refute has_element?(view, ~s(#portfolio-data-quality button[disabled]), "Sync exchange rates")
  end

  test "shows an inline error when the exchange-rate sync fails", %{conn: conn} do
    seed_world() |> seed_missing_fx!()

    previous = Application.get_env(:portfolixir, Portfolixir.Fx.RateSync)
    Application.put_env(:portfolixir, Portfolixir.Fx.RateSync, provider: UnreachableFx)
    on_exit(fn -> Application.put_env(:portfolixir, Portfolixir.Fx.RateSync, previous) end)

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    {html, log} =
      with_log(fn ->
        view
        |> element("#portfolio-data-quality button", "Sync exchange rates")
        |> render_click()

        render_async(view)
      end)

    assert log =~ "fx rate fetch failed via #{inspect(UnreachableFx)}: :unreachable"

    result = view |> element(~s([data-role="fx-sync-result"])) |> render()
    assert result =~ "reach the exchange-rate provider"
    refute html =~ "status-toast--error"

    # No success flash on failure: the button re-arms immediately.
    button =
      view |> element(~s(#portfolio-data-quality button[phx-click="sync_rates"])) |> render()

    assert button =~ "Sync exchange rates"
    refute button =~ "Up to date"
    refute button =~ ~r/<button[^>]*\sdisabled/
  end

  # User story:
  # As a local portfolio maintainer with a reserve account,
  # I want the Portfolio page to mark cash accounts excluded from the cash
  # quote,
  # so that I see the account and its balance without it distorting my
  # deployable cash.
  #
  # Acceptance criteria:
  # - A reserve account stays listed in the cash section with its balance.
  # - The reserve account's row is marked as not counting toward the quote.
  # - The cash-quote KPI ignores the reserve account's balance.
  test "marks accounts excluded from the cash quote but keeps them listed", %{conn: conn} do
    world = seed_world()

    {:ok, business} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Business Account",
        currency_code: "EUR",
        liquidity_role: "reserve"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: business.id,
        type: "deposit",
        date: Date.add(Date.utc_today(), -5),
        gross_amount: "500",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # Totals include the business cash (880 + 200 + 500 = 1,580)...
    assert html =~ "1,580.00"
    # ...but the cash quote stays 200 / 1,080 = 18.5%.
    assert html =~ "18.5"

    assert html =~ "Business Account"
    assert html =~ "reserve"

    # #833 (closing-act design finding): the balance is a numeric column.
    assert has_element?(view, ".cash-table thead th.num")
    assert has_element?(view, ".cash-table tbody td.num", "500.00")
  end

  # User story:
  # As a local portfolio maintainer with a credit line and an overdrawn account,
  # I want each non-deployable cash row labelled with its reason,
  # so that I can tell a drawn/standing credit line and an overdrawn account
  # apart from genuine deployable cash.
  #
  # Acceptance criteria:
  # - A credit_line account is labelled "credit line" (never deployable, even
  #   when its balance is positive — type beats sign).
  # - An overdrawn free_cash account is labelled "not in cash quote".
  test "labels non-deployable cash rows by their liquidity role", %{conn: conn} do
    world = seed_world()

    {:ok, lombard} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Lombard Loan",
        currency_code: "EUR",
        liquidity_role: "credit_line"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: lombard.id,
        type: "deposit",
        date: Date.add(Date.utc_today(), -5),
        gross_amount: "100",
        currency_code: "EUR"
      })

    {:ok, overdrawn} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Overdrawn Giro",
        currency_code: "EUR",
        liquidity_role: "free_cash"
      })

    {:ok, _} =
      Ledger.set_cash_balance(Portfolixir.Actor.owner_ui(), overdrawn, %{
        date: Date.add(Date.utc_today(), -5),
        amount: "-50"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # A positive credit line is still non-deployable (type beats sign).
    assert html =~ "Lombard Loan"
    assert html =~ "credit line"
    # An overdrawn free_cash account renders the catch-all hint.
    assert html =~ "Overdrawn Giro"
    assert html =~ "not in cash quote"
  end

  test "surfaces trade-priced and unpriced positions as data-quality hints", %{conn: conn} do
    world = seed_world()

    # Bought but never quoted: valued at the trade price, flagged stale.
    {:ok, unquoted} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Quiet Co.",
        ticker_symbol: "QUIET",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: unquoted.id,
        type: "buy",
        date: Date.add(Date.utc_today(), -5),
        quantity: "2",
        price: "30",
        fees: "0",
        taxes: "0",
        currency_code: "EUR"
      })

    # Delivered without any price observation: cannot be valued at all.
    {:ok, unpriced} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Delivered Co.",
        ticker_symbol: "DLVR",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: unpriced.id,
        type: "inbound_delivery",
        date: Date.add(Date.utc_today(), -5),
        quantity: "3",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert html =~ "Data quality"
    # One affected position each — the singular plural form (issue 636).
    assert html =~ "valued at its last trade price"
    assert html =~ "no price at all"
    assert html =~ "Delivered Co."
  end

  # User story:
  # As a local portfolio maintainer with a foreign-currency cash account,
  # I want the data-quality section to name any cash account that is excluded
  # from the totals because no FX rate exists,
  # so that I know which accounts are missing and can sync exchange rates to
  # include them.
  #
  # Acceptance criteria:
  # - With a USD cash account and no EUR/USD rate, the data-quality section
  #   appears and names that account as uncounted.
  # - With a EUR/USD rate seeded, the warning is absent (the account is valued).
  test "surfaces unvalued foreign-currency cash accounts in data-quality section",
       %{conn: conn} do
    Classifications.ensure_builtins()

    %{portfolio: portfolio} =
      WorldFixtures.base_world(name: "FX Test Portfolio", cash_name: "EUR Giro")

    # Create a USD cash account — with no EUR/USD rate it will be unvalued.
    {:ok, usd_cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "USD Account",
        currency_code: "USD",
        liquidity_role: "free_cash"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: usd_cash.id,
        type: "deposit",
        date: Date.add(Date.utc_today(), -5),
        gross_amount: "1000",
        currency_code: "USD"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # The data-quality section should warn about the unvalued USD account.
    assert html =~ "Data quality"
    assert html =~ "USD Account"
    assert html =~ "USD"
    assert html =~ "exchange rate"
  end

  test "no unvalued-cash warning when EUR/USD rate is present", %{conn: conn} do
    Classifications.ensure_builtins()

    %{portfolio: portfolio} =
      WorldFixtures.base_world(name: "FX OK Portfolio", cash_name: "EUR Giro")

    {:ok, usd_cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "USD Account",
        currency_code: "USD",
        liquidity_role: "free_cash"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: usd_cash.id,
        type: "deposit",
        date: Date.add(Date.utc_today(), -5),
        gross_amount: "1000",
        currency_code: "USD"
      })

    # Seed a EUR/USD rate so the account is now valued.
    {:ok, _} =
      Portfolixir.Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: Date.add(Date.utc_today(), -10),
          rate: Decimal.new("1.1"),
          source: "manual"
        }
      ])

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # The warning must be absent — the account is now fully valued. Match the
    # warning's own phrasing, not a bare "exchange rate": the cash section's
    # sync-rates hint also contains that string.
    refute html =~ "are not counted in the totals"
  end

  # User story (ADR-0024):
  # As a new user opening the Wealth page before any bookkeeping entities
  # exist,
  # I want the empty state to point me at creating a depot and cash account,
  # so that no screen asks for a portfolio — grouping is buckets and views.
  #
  # Acceptance criteria:
  # - With an empty database the empty state links to /portfolios and asks for
  #   a depot + cash account, never a portfolio.
  # - A portfolio record without any depots/cash accounts still shows the
  #   empty state (the record is internal; the accounts are the prerequisite).
  test "points to depot and cash-account creation when no accounts exist", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/portfolio")

    assert html =~ "Create a depot and cash account"
    refute html =~ "Create one portfolio"

    # An internal compatibility record alone does not unlock the page.
    {:ok, _} =
      Portfolixir.Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Ghost",
        base_currency_code: "EUR"
      })

    {:ok, _view, html} = live(conn, "/portfolio")
    assert html =~ "Create a depot and cash account"
  end

  # User story (#568, ADR-0034):
  # As a local portfolio maintainer reading the Wealth KPI cards,
  # I want invested capital (opening value and net flows as two labeled
  # numbers), the wealth multiple and — for windows under a year — the
  # non-annualized period MWR next to TTWROR,
  # so that a cumulative TTWROR cannot read as a wealth multiple it is not.
  #
  # Acceptance criteria:
  # - A KPI card shows opening value and net period flows as two labeled
  #   numbers, never one merged figure.
  # - A KPI card shows the wealth multiple (×N.NN) with an ⓘ tooltip;
  #   net invested at or below zero renders "n/a".
  # - For a window shorter than one year the money-weighted KPI is labeled
  #   MWR and shows the non-annualized period figure.
  test "shows invested capital, wealth multiple and short-window MWR (#568)", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # Two labeled numbers: opening value (0 — everything happened inside the
    # max period) and +1,000.00 net external flows.
    invested = view |> element("#kpi-invested") |> render()
    assert invested =~ "Opening value"
    assert invested =~ "net flows"
    assert invested =~ "+1,000.00"
    assert invested =~ "ⓘ"
    assert invested =~ ~s(role="group")

    # Wealth multiple: 1,080 end value on 1,000 invested = ×1.08.
    multiple = view |> element("#kpi-multiple") |> render()
    assert multiple =~ "×1.08"
    assert multiple =~ "ⓘ"

    # The 10-day seed window is far under a year: the money-weighted KPI
    # shows the period MWR (8%), not an annualized explosion (~1500%).
    mwr_kpi = view |> element("#kpi-irr") |> render()
    assert mwr_kpi =~ "MWR ("
    assert mwr_kpi =~ "8.0"
    refute mwr_kpi =~ "IRR ("
    # The ⓘ affordance follows the visible label (review finding): a screen
    # reader must not hear "IRR info" on a card labeled MWR.
    assert mwr_kpi =~ "MWR info"
    refute mwr_kpi =~ "IRR info"
  end

  # User story:
  # As a maintainer scanning the allocation positions worklist,
  # I want the sortable column headers to read as header text,
  # so that no header renders as a floating button box overflowing the
  # header band (issue 634 — a cell is not a card; nothing inside a table
  # gets a shadow).
  #
  # Acceptance criteria:
  # - The .table-sort trigger resets the button chrome (background, border,
  #   shadow) and inherits the header typography.
  test "table sort triggers render as header text, not floating buttons" do
    css = File.read!("priv/static/app.css")

    assert css =~ ~r/th \.table-sort\s*\{[^}]*background:\s*transparent/s
    assert css =~ ~r/th \.table-sort\s*\{[^}]*border:\s*none/s
    assert css =~ ~r/th \.table-sort\s*\{[^}]*box-shadow:\s*none/s
  end

  # User story:
  # As a maintainer reading the performance chart,
  # I want one TTWROR explanation in one place — the kpi-ttwror ⓘ tooltip —
  # and only the period basis (dates) in the chart's sightline,
  # so that the methodology paragraph no longer duplicates the tooltip on
  # the same screen (UX-DR11 decided outcome: split, then delete half).
  #
  # Acceptance criteria:
  # - The chart's basis line renders the date range and nothing else.
  # - The methodology sentence does not appear outside the KPI tooltip.
  test "the chart keeps a bare basis line; the TTWROR definition lives once",
       %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    basis = view |> element(~s([data-role="performance-basis"])) |> render()
    assert basis =~ ~r/\d{4}-\d{2}-\d{2}/
    refute basis =~ "neutralised"

    # The sentence exists exactly once on the page — inside the KPI tooltip.
    assert length(String.split(html, "neutralised")) == 2
  end

  # User story:
  # As a local portfolio maintainer opening Wealth while values compute,
  # I want the KPI slots to show an honest pending state — a value-sized
  # placeholder plus a "computing" cue — instead of a bare bold ellipsis,
  # so that "still loading" is distinguishable from "cannot be computed"
  # (UX-DR20, issue 638's companion pattern).
  #
  # Acceptance criteria:
  # - Before the async valuation lands, the KPI slots render a value-sized
  #   skeleton, carry aria-busy="true", and the cue word "computing".
  # - No KPI slot renders the bare `…` placeholder any more.
  test "KPI cards render an honest pending state instead of a bare ellipsis", %{conn: conn} do
    seed_world()

    {:ok, _view, html} = live(conn, "/portfolio")

    assert html =~ "value-skeleton"
    assert html =~ ~s(aria-busy="true")
    assert html =~ "computing"
    refute html =~ ">…</strong>"
  end

  # User story:
  # As a local portfolio maintainer watching a headline value land,
  # I want the value to count up briefly while visibly not-final,
  # so that the arrival is legible without ever asserting a wrong final
  # number (owner pick 2026-08-05: settling state, count starts only once
  # the final value is known; under reduced motion it never runs).
  #
  # Acceptance criteria:
  # - The headline money KPIs carry the CountUp hook with the raw decimal
  #   value and its precision as data attributes.
  test "headline money KPIs carry the CountUp hook", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert html =~ ~s(phx-hook="CountUp")
    assert [_, raw] = Regex.run(~r/data-count-to="([0-9.]+)"/, html)
    assert Decimal.new(raw)
  end

  # User story:
  # As a local portfolio maintainer scanning the Wealth KPI cards,
  # I want signed metrics to carry gain/loss colour plus an explicit sign,
  # so that a loss never renders in the brand accent and its direction
  # survives without the hue channel (UX-DR7, issue 637).
  #
  # Acceptance criteria:
  # - A negative TTWROR and IRR/MWR render with the is-negative class and
  #   their minus sign; positive values with is-positive and a leading plus.
  # - Unsigned magnitudes (total, securities) carry no sign class — they keep
  #   the accent.
  test "KPI cards colour signed metrics by sign, never by accent (#637)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", cash_name: "Giro", depot_name: "Depot")

    security =
      WorldFixtures.create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")

    Classifications.ensure_builtins()

    today = Date.utc_today()
    start = Date.add(today, -30)

    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "10", price: "100", date: start)
    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "90"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    ttwror = view |> element("#kpi-ttwror strong") |> render()
    assert ttwror =~ "is-negative"
    assert ttwror =~ "-"

    total = view |> element("#kpi-total strong") |> render()
    refute total =~ "is-negative"
    refute total =~ "is-positive"

    # The same world in profit: the sign class flips and a plus sign appears.
    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "120"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    ttwror = view |> element("#kpi-ttwror strong") |> render()
    assert ttwror =~ "is-positive"
    assert ttwror =~ "+"
  end

  test "renders n/a for the wealth multiple when nothing is invested (#568)", %{conn: conn} do
    world = seed_world()

    # The full external deposit leaves again: net invested capital is zero.
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        type: "removal",
        date: Date.add(Date.utc_today(), -5),
        gross_amount: "1000",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    assert view |> element("#kpi-multiple") |> render() =~ "n/a"
  end

  test "labels the money-weighted KPI IRR for windows of a year or more (#568)", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Mein Depot", cash_name: "Giro", depot_name: "Depot")

    security =
      WorldFixtures.create_security!(name: "World ETF", ticker: "WLD", asset_class: "etf")

    # The built-in trees the page mounts with are seeded at boot; tests seed
    # them explicitly inside their sandbox.
    Classifications.ensure_builtins()

    today = Date.utc_today()
    start = Date.add(today, -400)

    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "10", price: "100", date: start)
    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "110"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    irr_kpi = view |> element("#kpi-irr") |> render()
    assert irr_kpi =~ "IRR ("
    refute irr_kpi =~ "MWR ("
    assert irr_kpi =~ "IRR info"
  end

  # User story:
  # As a local portfolio maintainer reading the KPI cards,
  # I want focusable ⓘ info tooltips next to TTWROR, IRR, SOLL-IST (drift) and
  # cash quote,
  # so that I can understand what each metric measures without leaving the page
  # (WCAG 1.4.13: content is dismissible, hoverable, and persistent).
  #
  # Acceptance criteria:
  # - An ⓘ affordance (summary inside a details element) is rendered next to
  #   TTWROR, IRR, the drift table heading (SOLL-IST), and cash quote.
  # - Each tooltip body carries the explanatory text describing the metric's
  #   basis (time-weighted / annualized / target vs actual / cash ratio).
  # - The details element carries role="group" so screen readers announce the
  #   association, and aria-describedby links the KPI label to the tooltip body.
  # - The IRR's tooltip says whose return it is: the base currency's, exchange
  #   rates included (ADR-0034 §3).
  # - All copy is delivered through gettext so it switches locale with the page.
  test "renders focusable info tooltips for TTWROR, IRR, SOLL-IST and cash quote",
       %{conn: conn} do
    seed_world()

    # The KPI band renders on Holdings only since #797 (the Allocation tab
    # carries a summary line instead); the drift table lives on the
    # Allocation & targets tab (ADR-0022).
    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    # TTWROR tooltip: basis must state "selected period", not annualized.
    ttwror_kpi = view |> element(~s(#kpi-ttwror)) |> render()
    assert ttwror_kpi =~ "ⓘ"
    assert ttwror_kpi =~ "selected period"
    assert ttwror_kpi =~ ~s(role="group")
    assert ttwror_kpi =~ "aria-describedby"

    # IRR tooltip: basis must state "annualized".
    irr_kpi = view |> element(~s(#kpi-irr)) |> render()
    assert irr_kpi =~ "ⓘ"
    assert irr_kpi =~ "annualized"
    assert irr_kpi =~ ~s(role="group")
    assert irr_kpi =~ "aria-describedby"

    assert text(node!(view, "#tip-irr")) =~
             "Both are the return in the base currency, exchange-rate changes included."

    {:ok, german, _html} = live(conn, "/portfolio?locale=de")
    render_async(german)

    assert text(node!(german, "#tip-irr")) =~
             "Beide sind die Rendite in der Basiswährung, Wechselkursänderungen eingeschlossen."

    # Cash-quote tooltip: formula must mention deployable cash.
    cash_kpi = view |> element(~s(#kpi-cash)) |> render()
    assert cash_kpi =~ "ⓘ"
    assert cash_kpi =~ "deployable cash"
    assert cash_kpi =~ ~s(role="group")
    assert cash_kpi =~ "aria-describedby"

    # SOLL-IST tooltip on the drift table: mentions target and actual weights.
    {:ok, allocation_view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(allocation_view)
    drift_section = allocation_view |> element(~s(#portfolio-allocation)) |> render()
    assert drift_section =~ "ⓘ"
    assert drift_section =~ "target"
    assert drift_section =~ "actual"
    assert drift_section =~ "drift"

    # Tooltip content is present in the rendered HTML (not hidden server-side).
    assert html =~ "time-weighted return"
    assert html =~ "money-weighted"
    assert html =~ "deployable cash"
  end

  # User story:
  # As a local portfolio maintainer clicking "Set balance",
  # I want the page to show stable placeholders while the overview and
  # performance sections reload, and the "Set balance" button to indicate
  # it is working immediately after I click it,
  # so that the page does not jump and I can tell my click was registered
  # (issue #402).
  #
  # Acceptance criteria:
  # - Before the async data arrives the performance section (Holdings tab)
  #   shows a skeleton placeholder (data-role="performance-skeleton") that
  #   reserves height.
  # - Before the async data arrives the allocation section (Allocation &
  #   targets tab, ADR-0022) shows a skeleton placeholder
  #   (data-role="allocation-skeleton") that reserves height.
  # - After async data arrives the skeletons are replaced by real content.
  # - The "Set balance" button carries phx-disable-with so the browser
  #   disables it and shows a working label immediately on submit.
  test "shows section skeletons while async is pending and real content after",
       %{conn: conn} do
    seed_world()

    {:ok, view, html} = live(conn, "/portfolio")

    # Dead render (not connected): the Holdings tab's performance section shows
    # a skeleton placeholder rather than content, so the initial paint has
    # stable height.
    assert html =~ ~s(data-role="performance-skeleton")

    # After async completes the skeleton is gone and real content is present.
    full_html = render_async(view)

    refute full_html =~ ~s(data-role="performance-skeleton")
    assert full_html =~ "security-chart"

    # The Allocation & targets tab (ADR-0022) shows its own skeleton while
    # pending and the drift table after async.
    {:ok, alloc_view, alloc_html} = live(conn, "/portfolio?tab=allocation")

    assert alloc_html =~ ~s(data-role="allocation-skeleton")

    alloc_full_html = render_async(alloc_view)

    refute alloc_full_html =~ ~s(data-role="allocation-skeleton")
    assert alloc_full_html =~ ~s(class="drift-table")
  end

  # User story (ADR-0022 — one shared chart component):
  # As a maintainer who picked a non-default accent (Teal or Coral),
  # I want the portfolio performance line to follow my chosen accent,
  # so that the chart matches the rest of the UI instead of always being violet.
  #
  # Acceptance criteria:
  # - The portfolio chart renders through the shared security-chart component,
  #   whose .quote-line stroke uses the switched --color-accent variable.
  # - The old bespoke .perf-line/.perf-chart CSS is gone (single chart path).
  test "performance line stroke follows the chosen accent variable (#411)" do
    app_css = File.read!("priv/static/app.css")

    assert app_css =~
             ~r/\.security-chart \.quote-line\s*\{[^}]*stroke:\s*var\(--color-accent[,)]/s

    refute app_css =~ ~r/\.perf-line\s*\{/s
  end

  # User story (Steve UAT #411):
  # As a maintainer reading the portfolio performance chart,
  # I want labeled value/date axes and the underlying data as an accessible
  # table, so that I can read the figures at the ends of the line and a screen
  # reader can reach the whole series (UX-DR10) — matching the security detail
  # charts that already set the quality bar.
  #
  # Acceptance criteria:
  # - The chart figure shows value-axis labels (percent) and the first/last
  #   date as date-axis labels.
  # - The series is reachable as a <table> with a caption and one row per point.
  # - The chart keeps role="img" and an aria-label.
  test "the performance chart has labeled axes and an accessible data table (#411)",
       %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    figure = view |> element("#performance-figure") |> render()

    # Value axis carries signed percent tick labels (the run climbs to ~+8%),
    # in the house's form: the sign and the percent glued on (Sprint 19 U3,
    # issue 1088).
    assert figure =~ ~r/>\s*\+\d+\.\d%\s*</
    # Date axis labels the most recent point with its ISO date.
    assert figure =~ Date.to_iso8601(Date.utc_today())

    # The shared chart component renders the line with accessible semantics
    # (ADR-0022: one chart path), including the TTWROR zero line.
    assert has_element?(view, "svg.security-chart[role='img'][aria-label]")
    assert figure =~ "chart-zeroline"

    # The series is reachable as a table (UX-DR10).
    assert has_element?(view, "#performance-figure table caption")
    assert has_element?(view, "#performance-figure table tbody tr")
  end

  # User story (Steve UAT #336):
  # As a maintainer reading the performance chart,
  # I want to see the selected period's result (% and €) at a glance and toggle
  # the line between the TTWROR % and the absolute € value,
  # so that the chart answers "how much am I up, in % and in money?" without a
  # mouseover, and I can read the wealth trajectory when I want it.
  #
  # Acceptance criteria:
  # - A period-performance badge shows the TTWROR % and the € gain
  #   ((end − start) − net external flows), coloured by sign.
  # - A "% (TTWROR)" ↔ "Value (€)" toggle switches the rendered series.
  # - The toggle choice survives a period switch.
  test "the performance chart has a period badge and a %/€ series toggle (#336)",
       %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # Badge: TTWROR is +8.0% and the € gain is end(1080) − start(0) − flows(1000)
    # = +80.00, both positive.
    badge = view |> element("[data-role='period-badge']") |> render()
    assert badge =~ "+8.0"
    assert badge =~ "80.00"
    assert badge =~ "EUR"
    assert has_element?(view, "[data-role='period-badge'].is-positive")

    # The toggle label reads "% (TTWROR)" — not a doubled, over-escaped "%%"
    # (Steve UAT, reconsolidation).
    assert has_element?(view, "button[phx-value-mode='ttwror']", "% (TTWROR)")
    refute render(view) =~ "%% (TTWROR)"

    # Default series is the TTWROR %.
    assert has_element?(view, "#performance-figure[data-chart-mode='ttwror']")

    # Toggling to Value switches the rendered series (money axis, no zero line);
    # its level „Kategorien“ is the default (FR-56), „Gesamt“ the single line.
    view |> element("button[phx-value-mode='value']") |> render_click()
    view |> element("[data-role='stack-level'] a[data-level='total']") |> render_click()
    assert has_element?(view, "#performance-figure[data-chart-mode='value']")
    # ADR-0024: the value series describes the wealth number, not a portfolio.
    # I43 (Sprint 30 W1): an axis that does not start at 0 adds „· axis from
    # ‹floor›, not from 0“ to the name.
    assert has_element?(view, "svg.security-chart[aria-label^='Value over time']")
    refute view |> element("#performance-figure") |> render() =~ "chart-zeroline"

    # The choice survives a period switch.
    view |> element("button[phx-value-period='ytd']") |> render_click()
    assert has_element?(view, "#performance-figure[data-chart-mode='value']")
  end

  # User story (Steve UAT #336/#411 follow-up):
  # As a maintainer hovering the performance line,
  # I want a crosshair tooltip showing the date, TTWROR % and € value of the
  # day under the pointer,
  # so that I can read the figure at any point in time without leaving the
  # chart. The hover itself is JS (manual UAT); this asserts the server wiring
  # the hook reads.
  #
  # Acceptance criteria:
  # - The chart is hooked with the shared ChartCrosshair (ADR-0022: one chart
  #   path) and carries a JSON payload whose per-point display label shows
  #   both series (% and € value), independent of the displayed line.
  test "the performance chart exposes a crosshair payload (#336/#411)", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    figure = view |> element("#performance-figure") |> render()
    assert figure =~ ~s(phx-hook="ChartCrosshair")

    payload = view |> element("#performance-figure script[data-chart-payload]") |> render()
    # The payload carries date · % · € points, incl. today's point and the
    # base currency, so the tooltip shows both series at once.
    assert payload =~ Date.to_iso8601(Date.utc_today())
    assert payload =~ "EUR"
    assert payload =~ "%"
  end

  # User story (#670, EXPERIENCE.md → Component Patterns → Cash accounts):
  # As a local portfolio maintainer reading the Wealth page,
  # I want the cash section to be read-only with a pointer to where balances
  # are set,
  # so that no entry form sits in the reading sightline (UX-DR3) and the
  # account is never re-picked in a form when the row already knows it.
  #
  # Acceptance criteria:
  # - Wealth — Holdings keeps its read-only cash table: the section holds no
  #   control but the pointer.
  # - The inline balance form is gone; a pointer links to Accounts & depots,
  #   where the per-row set-balance dialog lives.
  test "the Wealth cash section is read-only with a pointer to Accounts & depots",
       %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    assert has_element?(view, "#portfolio-cash .cash-table")
    assert view |> node!("#portfolio-cash") |> controls() == [{"a", ["/portfolios"]}]

    assert has_element?(
             view,
             ~s(#portfolio-cash [data-role="cash-edit-pointer"] a[href="/portfolios"])
           )
  end

  # User story (issue #723):
  # As a local portfolio maintainer,
  # I want the "computing" cue reserved for work in the seconds class (the
  # daily performance walks),
  # so that a sub-second figure's placeholder is the silent skeleton — at
  # that latency a spinner-and-text cue cannot be read before it is
  # replaced and only registers as flicker.
  #
  # Acceptance criteria (the measured classes are ADR-0039's 2026-08-18
  # amendment: valuation/allocation are 100–400 ms, the walk is seconds):
  # - Valuation-waiting slots and the allocation skeleton render pending
  #   with NO "computing" cue.
  # - Performance-waiting slots and the performance chart skeleton keep it.
  test "the computing cue marks the seconds class only", %{conn: conn} do
    seed_world()

    # The dead render never starts the async loads (connected? is false), so
    # every placeholder renders deterministically — no race with the result.
    pending = conn |> get("/portfolio") |> html_response(200)

    valuation_slots = Regex.scan(~r/<strong[^>]*data-waits="valuation".*?<\/strong>/s, pending)

    performance_slots =
      Regex.scan(~r/<strong[^>]*data-waits="performance".*?<\/strong>/s, pending)

    assert valuation_slots != []
    assert performance_slots != []

    for [slot] <- valuation_slots, do: refute(slot =~ "computing")
    for [slot] <- performance_slots, do: assert(slot =~ "computing")

    assert [performance_skeleton] =
             Regex.run(~r/<div[^>]*data-role="performance-skeleton".*?<\/div>/s, pending)

    assert performance_skeleton =~ "computing"

    allocation_pending =
      Phoenix.ConnTest.build_conn() |> get("/portfolio?tab=allocation") |> html_response(200)

    assert [allocation_skeleton] =
             Regex.run(
               ~r/<div[^>]*data-role="allocation-skeleton".*?<\/div>/s,
               allocation_pending
             )

    refute allocation_skeleton =~ "computing"
  end
end
