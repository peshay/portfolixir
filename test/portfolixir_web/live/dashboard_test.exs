defmodule PortfolixirWeb.DashboardTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [cash!: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PageHelpers

  defp seed_holding do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Main",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Giro",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{name: "ACME", currency_code: "EUR"})

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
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
        currency_code: "EUR"
      })

    {:ok, _} =
      Quotes.upsert_many(security.id, [
        %{date: Date.utc_today(), close: "120.00", source: "manual"}
      ])

    %{portfolio: portfolio, security: security}
  end

  # User story (Steve UAT #337):
  # As a brand-new user with an empty database,
  # I want the dashboard to be the onboarding wizard (workflow path + counts),
  # so that I am guided to create my first portfolio.
  #
  # Acceptance criteria:
  # - With no transactions, the dashboard shows the workflow-path wizard.
  # - The wealth overview is absent (there is nothing to value yet).
  test "the empty dashboard is the onboarding wizard", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    assert has_element?(view, "#workflow-path")
    refute has_element?(view, "#dashboard-overview")
    # The KPI strip is absent in the empty state (UX-DR2 as amended 2026-09-14).
    refute has_element?(view, "#dashboard-kpi-strip")
  end

  # User story (Steve UAT #337, reshaped by ADR-0022 and ADR-0024):
  # As a user who already has transactions,
  # I want the dashboard to answer "did anything change, does anything need
  # me?" — one view-scoped value plus change, not per-portfolio cards,
  # so that the morning glance shows the slice of wealth I steer and forensic
  # detail stays in the audit journal.
  #
  # Acceptance criteria:
  # - Once any transaction exists, the workflow-path wizard is gone.
  # - The dashboard shows ONE value card scoped to the default view —
  #   "Everything" when none is set — with the YTD TTWROR as the change signal.
  # - The recent-activity feed and the count cards are gone from the populated
  #   overview (the wizard keeps its counts).
  # User story (fix round, UAT locale):
  # As a German-speaking maintainer,
  # I want the wealth card's default-scope label to read "Alles",
  # so that the localized dashboard never shows an uppercase English
  # "EVERYTHING". (The label is translated at render time — the card data is
  # computed in an async task whose process has no user locale.)
  test "the wealth card's Everything label is localized", %{conn: conn} do
    seed_holding()
    # „Gesamtwert“ at S, whose figure names the scope, as a copy stored up
    # to Sprint 33 holds it (Sprint 34 C5 made the template's M).
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    {:ok, view, _html} = live(conn, "/?locale=de")
    html = render_async(view)

    assert has_element?(view, "#dashboard-wealth-card span", "Alles")
    refute html =~ "Everything"
  end

  test "a populated dashboard shows value and change, not an activity feed", %{conn: conn} do
    # Sprint 31 D4: the template draws this widget at S; M draws what this
    # test pins, so `/` opens „Überblick“ at M.
    Portfolixir.DashboardFixtures.overview_at_m!()

    seed_holding()

    {:ok, view, _html} = live(conn, "/")

    refute has_element?(view, "#workflow-path")
    assert has_element?(view, "#dashboard-overview")

    html = render_async(view)

    # One wealth card, scoped to Everything (no default view set): 10 shares
    # @ 120 = 1200 securities, less the 1000 the buy took from cash = 200
    # total incl. cash.
    expected = Format.money(Valuation.for_view(nil, base_currency: "EUR").total_with_cash)
    assert html =~ "Everything"
    # Wealth on the widget's period, 1J, Wealth's own default (Sprint 31
    # closing act, C2/MO1).
    assert has_element?(view, "a#dashboard-wealth-card[href='/portfolio']")
    # The value sits in its own count-up digits span beside the currency.
    assert html =~ ">#{expected}</span>"
    assert html =~ "EUR"

    # The change signal: the card carries the TTWROR over the widget's
    # period, labelled with it — 1J, the default (#1090, board 08 ③;
    # Sprint 31 closing act, F1).
    assert has_element?(view, "[data-role='card-period-change']", "TTWROR · 1Y")

    # No per-portfolio cards (ADR-0024: portfolios are no longer the
    # user-facing grouping), no activity feed, no count cards.
    refute has_element?(view, "[id^='dashboard-portfolio-']")
    refute has_element?(view, "#dashboard-recent")
    refute has_element?(view, "#dashboard-securities-count")
  end

  # User story:
  # As a user opening the Overview while the wealth card computes,
  # I want pending sections to show a value-sized placeholder with the
  # "computing" cue instead of a "Loading…" verb,
  # so that loading indication is consistent and survives reduced motion as
  # a static cue (UX-DR20; the stale-TTWROR line keeps its "Recomputing."
  # sentence and loses only the loading heading).
  #
  # Acceptance criteria:
  # - No "Loading…" string renders on the Overview.
  # - Pending sections carry the value skeleton, aria-busy and the cue word.
  test "overview pending sections use the computing cue, not a loading verb", %{conn: conn} do
    seed_holding()

    {:ok, _view, html} = live(conn, "/")

    refute html =~ "Loading…"
    assert html =~ "value-skeleton"
    assert html =~ ~s(aria-busy="true")
    assert html =~ "computing"
  end

  # User story:
  # As a user glancing at the Overview wealth card,
  # I want the YTD change signal coloured by its sign,
  # so that a losing year is recognisable without reading the digits
  # (UX-DR7, issue 637 — semantic colour at every level, not only totals).
  #
  # Acceptance criteria:
  # - The card's TTWROR fragment carries is-positive/is-negative by sign.
  test "the wealth card's YTD change carries its sign class (#637)", %{conn: conn} do
    # Sprint 31 D4: the template draws this widget at S; M draws what this
    # test pins, so `/` opens „Überblick“ at M.
    Portfolixir.DashboardFixtures.overview_at_m!()

    %{security: security, portfolio: portfolio} = seed_holding()

    # Give the YTD window a real opening value: the position already exists
    # at the year boundary (a second buy dated last year) and is quoted 100
    # then, 120 today — a positive YTD change.
    last_year = %{Date.utc_today() | month: 1, day: 2} |> Date.add(-10)
    [depot] = Portfolios.list_securities_accounts_for_portfolio(portfolio.id)

    # The deposit funds both buys, so the year opens with a real value
    # instead of cash and securities netting to zero.
    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: depot.cash_account_id,
        type: "deposit",
        date: Date.add(last_year, -1),
        gross_amount: "2000",
        currency_code: "EUR"
      })

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: depot.cash_account_id,
        security_id: security.id,
        type: "buy",
        date: last_year,
        quantity: Decimal.new("5"),
        price: Decimal.new("100.00"),
        fees: Decimal.new("0"),
        taxes: Decimal.new("0"),
        currency_code: "EUR"
      })

    {:ok, _} =
      Quotes.upsert_many(security.id, [
        %{date: last_year, close: "100.00", source: "manual"},
        %{date: %{Date.utc_today() | month: 1, day: 2}, close: "100.00", source: "manual"}
      ])

    {:ok, view, _html} = live(conn, "/?period=ytd")
    render_async(view)

    # 10 @ 100 bought, quoted 120 today: a positive YTD change, on the
    # widget's period line since Sprint 31's closing act (F1).
    assert view |> element("[data-role='card-period-change']") |> render() =~ "is-positive"
  end

  # User story (ADR-0024):
  # As a local portfolio maintainer with a default view,
  # I want the dashboard value card scoped to that view,
  # so that my daily check-in opens on the slice of wealth I steer.
  #
  # Acceptance criteria:
  # - With a default view set, the card carries the view's name and the
  #   view-scoped total (here: the depot's securities only — the untagged cash
  #   account is out of the view's scope).
  # - Under it the total says nothing of a dollar account outside the view,
  #   which that total never held.
  # - „Tops und Flops“ ranks the default view too and names it; with
  #   nothing remembered it says nothing of Wealth, which then opens on the
  #   same view. Where Wealth remembers an explicit Everything, the card
  #   stays on the default view and one sentence names both.
  test "the value card and the movers card read the default view", %{conn: conn} do
    %{portfolio: portfolio} = seed_holding()

    # Outside the view, and no rate to EUR is stored.
    {:ok, _} =
      Ledger.set_cash_balance(Actor.owner_ui(), cash!(portfolio, "USD Settlement", "USD"), %{
        date: ~D[2026-01-11],
        amount: "1850"
      })

    # „Gesamtwert“ at S, whose figure names the scope, as a copy stored up
    # to Sprint 33 holds it (Sprint 34 C5 made the template's M).
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    depot = Portfolios.list_securities_accounts() |> hd()
    {:ok, bucket} = Portfolixir.Buckets.create_bucket(Actor.owner_ui(), %{name: "mine"})
    :ok = Portfolixir.Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [bucket.id])

    {:ok, mine} =
      Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Mine", include_all: false})

    :ok = Portfolixir.Buckets.set_view_buckets(Actor.owner_ui(), mine, [bucket.id], [])
    :ok = Portfolixir.Settings.set_default_view(Portfolixir.Actor.owner_ui(), mine.id)

    {:ok, view, _html} = live(conn, "/")
    html = render_async(view)

    expected = Format.money(Valuation.for_view(mine.id, base_currency: "EUR").total_with_cash)
    assert has_element?(view, "#dashboard-wealth-card", "Mine")
    # The value sits in its own count-up digits span beside the currency.
    assert html =~ ">#{expected}</span>"
    assert html =~ "EUR"

    # The scope actually narrows: 1200 securities in scope, while Everything
    # also counts the untagged cash account's -1000 balance.
    everything = Valuation.for_view(nil, base_currency: "EUR")
    refute expected == Format.money(everything.total_with_cash)

    assert everything.unvalued_cash_count == 1
    refute has_element?(view, "#dashboard-wealth [data-role='wealth-card-excluded-short']")

    card = "#dashboard-movers "
    assert PageHelpers.text(view, card <> "[data-role='movers-basis']") =~ ~r/^View Mine · /
    refute has_element?(view, card <> "[data-role='movers-wealth-view']")

    view =
      conn |> put_preference_cookie("portfolixir_view", "total") |> PageHelpers.open("/")

    assert PageHelpers.text(view, card <> "[data-role='movers-basis']") =~ ~r/^View Mine · /

    assert PageHelpers.text(view, card <> "[data-role='movers-wealth-view']", sep: "") ==
             "Wealth is currently scoped to the view “Everything”; this card shows “Mine”."
  end
end
