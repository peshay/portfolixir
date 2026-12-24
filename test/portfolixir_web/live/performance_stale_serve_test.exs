defmodule PortfolixirWeb.PerformanceStaleServeTest do
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import PortfolixirWeb.PageHelpers, only: [settle: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Repo

  # User story (2026-07-29, ADR-0032 §6, issue #562):
  # As a local portfolio maintainer,
  # I want the last known series shown immediately while a fresh one computes,
  # so that a recomputation never puts a skeleton where a number could be.
  #
  # Acceptance criteria:
  # - The superseded series renders IMMEDIATELY, labelled with the data it
  #   contains (booking count, newest booking, as-of) and a recomputing
  #   marker — never as a bare number (owner requirement).
  # - When the fresh series lands, the banner disappears in the same update.
  # - Wealth's other tab, whose summary line has no room for that label,
  #   holds the figure's place with the app's busy placeholder.
  # - The dashboard tile serves the last known YTD figure the same way.
  # - Without a superseded generation, the skeleton renders as before.

  setup do
    Memo.reset()
    # `lifetimes: []` keeps the registry defaults this file was written
    # against, independent of what config.exs activates.
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  defp seeded_world! do
    Classifications.ensure_builtins()

    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Stale", base_currency_code: "EUR"})

    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Stale Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Stale Depot"
      })

    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Stale AG",
        currency_code: "EUR",
        isin: "DE000STALE01"
      })

    %{portfolio: portfolio, cash: cash, depot: depot, security: security}
  end

  defp buy!(world, date, price) do
    {:ok, _tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: world.security.id,
        type: "buy",
        date: date,
        quantity: Decimal.new("10"),
        price: Decimal.new(price),
        gross_amount: Decimal.mult(Decimal.new("10"), Decimal.new(price)),
        currency_code: "EUR"
      })
  end

  # Compute once, then supersede the memo with a booking: the previous
  # generation is now what §6 serves. The surfaces read the cross-portfolio
  # view walk (#577), so that is the scope superseded here; the per-portfolio
  # memo keeps its own §6 coverage in the memo integration test.
  defp supersede!(world) do
    base_currency = world.portfolio.base_currency_code
    Performance.view_analysis(nil, base_currency: base_currency)
    buy!(world, ~D[2024-04-02], "110")

    assert %{daily: [_ | _]} =
             Performance.previous_view_analysis(nil, base_currency: base_currency)
  end

  test "the Wealth chart serves the superseded series labelled, then swaps", %{conn: conn} do
    world = seeded_world!()
    buy!(world, ~D[2024-01-02], "100")
    supersede!(world)

    {:ok, view, html} = live(conn, "/portfolio")

    # Immediately: the superseded series, with its provenance, marked.
    assert html =~ "data-role=\"performance-stale\""
    assert html =~ "Superseded series"
    # Singular with one seeded booking (ngettext, issue 636).
    assert html =~ "booking through"
    assert html =~ "Recomputing"
    # The series itself renders — a number, not a skeleton.
    assert html =~ "data-role=\"period-badge\""

    # When the fresh walk lands, the banner leaves in the same update.
    html = render_async(view)
    refute html =~ "data-role=\"performance-stale\""
    assert html =~ "data-role=\"period-badge\""
  end

  # #1366: the busy-marker rule of busy_placeholders_test, found by the browser
  # privacy walk on #1436.
  test "the Allocation tab marks its return busy while a fresh walk computes", %{conn: conn} do
    world = seeded_world!()
    buy!(world, ~D[2024-01-02], "100")
    supersede!(world)

    {:ok, view, html} = live(conn, "/portfolio?tab=allocation")

    waiting = ".value-slot-pending[aria-busy='true'][data-waits='performance']"
    summary = html |> Floki.parse_document!() |> Floki.find("[data-role='kpi-summary']")
    assert Floki.attribute(summary, "aria-busy") == ["true"]
    assert [_slot] = Floki.find(summary, waiting)

    render_async(view)
    assert has_element?(view, "[data-role='kpi-summary']:not([aria-busy]) strong", "%")
    refute has_element?(view, "[data-role='kpi-summary'] .value-slot-pending")
  end

  test "without a superseded generation the chart loads as before", %{conn: conn} do
    world = seeded_world!()
    buy!(world, ~D[2024-01-02], "100")

    {:ok, view, html} = live(conn, "/portfolio")

    refute html =~ "data-role=\"performance-stale\""
    html = render_async(view)
    assert html =~ "data-role=\"period-badge\""
    refute html =~ "Superseded series"
  end

  # ADR-0039 C4 (FR-1 property 3): a served series is never silent about its
  # freshness even when it is fresh — the chart's basis line names the
  # compute instant, which for a durable value can be older than the mount.
  test "the fresh series names its as_of in the chart basis line", %{conn: conn} do
    world = seeded_world!()
    buy!(world, ~D[2024-01-02], "100")

    {:ok, view, _html} = live(conn, "/portfolio")
    html = render_async(view)

    assert html =~ "data-role=\"performance-as-of\""
    refute html =~ "data-role=\"performance-stale\""
  end

  # User story (Sprint 19 PR γ U3; board 05, found while drawing 3 — the
  # superseded-series sentence, and #1087's basis line):
  # As a German-speaking operator reading a series that is being recomputed,
  # and then the fresh one,
  # I want the sentence that says what the shown series holds, and the line
  # under the chart, to give their days and their compute instant as
  # DD.MM.YYYY,
  # so that the sentence no longer mixes "02.01.2024" with "2026-10-04 00:09
  # UTC".
  #
  # Acceptance criteria:
  # - The superseded series names its last booking "02.01.2024", its compute
  #   instant "DD.MM.YYYY HH:MM UTC" and its as-of day DD.MM.YYYY.
  # - The fresh series' basis line reads "<from> – <to> · berechnet
  #   DD.MM.YYYY HH:MM UTC".
  test "the German series sentence and basis line read their dates as DD.MM.YYYY", %{
    conn: conn
  } do
    world = seeded_world!()
    buy!(world, ~D[2024-01-02], "100")
    supersede!(world)

    {:ok, view, html} = live(conn, "/portfolio?locale=de")

    [stale] =
      html |> Floki.parse_document!() |> Floki.find(~s([data-role="performance-stale"]))

    sentence = stale |> Floki.text() |> String.replace(~r/\s+/, " ")
    assert sentence =~ "02.01.2024"
    assert sentence =~ ~r/\d{2}\.\d{2}\.\d{4} \d{2}:\d{2} UTC/
    refute sentence =~ ~r/\b\d{4}-\d{2}-\d{2}\b/

    render_async(view)

    basis =
      view
      |> element(~s([data-role="performance-basis"]))
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()
      |> String.replace(~r/\s+/, " ")
      |> String.trim()

    assert basis =~
             ~r/^\d{2}\.\d{2}\.\d{4} – \d{2}\.\d{2}\.\d{4} · berechnet \d{2}\.\d{2}\.\d{4} \d{2}:\d{2} UTC$/
  end

  test "the dashboard tile serves the last known YTD figure labelled, then swaps", %{conn: conn} do
    world = seeded_world!()
    # A booking this year so the YTD summary carries a TTWROR.
    buy!(world, Date.add(Date.utc_today(), -30), "100")
    supersede!(world)
    # „Gesamtwert“ at S, which draws the last known figure while it
    # recomputes, as a copy stored up to Sprint 33 holds it (Sprint 34 C5
    # made the template's M).
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    {:ok, view, html} = live(conn, "/")

    assert html =~ "data-role=\"overview-stale\""
    assert html =~ "Last known:"
    # Singular with one seeded booking (ngettext, issue 636).
    assert html =~ "booking through"
    assert html =~ "Recomputing"

    html = render_async(view)
    refute html =~ "data-role=\"overview-stale\""
    assert html =~ "dashboard-wealth-card"
  end

  # Sprint 34 C4 (the orchestrator's finding on C5's „Überblick“, which
  # places „Gesamtwert“ at M on `/`): the M serves the last known figure as
  # S and L do (#1090, UX-DR20), never a bare skeleton.
  test "„Gesamtwert“ at M serves the last known YTD figure labelled, then swaps", %{conn: conn} do
    world = seeded_world!()
    buy!(world, Date.add(Date.utc_today(), -30), "100")
    supersede!(world)

    {:ok, dashboard} =
      Portfolixir.Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Mittel",
        "layout" => [%{"kind" => "total_value", "size" => "M", "col" => 1, "row" => 1}]
      })

    {:ok, view, html} = live(conn, "/dashboards/#{dashboard.id}")
    tile = html |> Floki.parse_document!() |> Floki.find("#dashboard-wealth")

    assert [_] = Floki.find(tile, "[data-role='overview-stale']")
    assert Floki.text(tile) =~ "Last known:"
    assert Floki.text(tile) =~ "Recomputing"

    tile = view |> render_async() |> Floki.parse_document!() |> Floki.find("#dashboard-wealth")
    assert Floki.find(tile, "[data-role='overview-stale']") == []
    assert [_] = Floki.find(tile, "[data-slot='figure'] #dashboard-wealth-card")
  end

  test "without a superseded generation the dashboard shows the plain skeleton", %{conn: conn} do
    world = seeded_world!()
    buy!(world, Date.add(Date.utc_today(), -30), "100")

    {:ok, view, html} = live(conn, "/")

    refute html =~ "data-role=\"overview-stale\""
    render_async(view)
    assert render(view) =~ "dashboard-wealth-card"
  end

  # User story (ADR-0032 §6 and §7, point 5):
  # As a local portfolio maintainer whose series is being recomputed,
  # I want a recomputation that fails to say so where the mark stood,
  # so that a superseded number is never left standing as if it had been
  # confirmed, and no figure waits for an answer that will not come.
  #
  # Acceptance criteria:
  # - Wealth keeps the superseded series under an alert that it is superseded
  #   and which data it holds; the mark "Recomputing" is gone, and so is the
  #   contribution's table, which would answer a figure the badge does not show.
  # - Without an earlier series Wealth says that the computation failed, and
  #   no figure of the performance is busy: each is a dash.
  # - The dashboard drops the last known figure and says that its figures
  #   could not be loaded; „Performance“ says it in its own tile.
  describe "a recomputation that fails" do
    # The failed walk's own report.
    @describetag :capture_log

    test "is an alert on Wealth, with an earlier series and without", %{conn: conn} do
      world = seeded_world!()
      buy!(world, ~D[2024-01-02], "100")
      supersede!(world)
      refuse_fresh_walks!()
      alert = "[data-role='performance-failed'][role='alert']"

      {:ok, page, marked} = live(conn, "/portfolio")
      assert [_mark] = texts(marked, "[data-role='performance-stale']")
      settle(page)

      assert text(page, alert) =~
               ~r/^Recomputation failed\. The shown series is superseded: One booking through 2024-01-02, computed .+\. Reload retries\.$/

      refute has_element?(page, "[data-role='performance-stale']")
      assert text(page, "[data-role='period-badge']") =~ "(1Y)"
      assert has_element?(page, "[data-role='contribution-failed']")
      assert texts(page, "[aria-busy='true']") == []

      Memo.reset()

      {:ok, page, marked} = live(conn, "/portfolio")
      assert texts(marked, "[data-role='performance-stale']") == []
      settle(page)

      assert text(page, alert) == "Computation failed. Reload retries."
      refute has_element?(page, "[data-role='period-badge']")
      assert texts(page, "#portfolio-kpis strong.stat-empty") == ["—", "—", "—", "—"]
      assert texts(page, "[data-waits='performance']") == []
    end

    test "takes the last known figure off the dashboard", %{conn: conn} do
      world = seeded_world!()
      buy!(world, Date.add(Date.utc_today(), -30), "100")
      supersede!(world)
      dashboard = dashboard!("Failed", stacked([{"total_value", "M"}, {"performance", "L"}]))
      # Two reads walk here, and one would find the other's walk in the memo:
      # without the closes no walk comes to an end.
      Repo.query!("ALTER TABLE security_quotes RENAME COLUMN close TO close_unreadable")

      {:ok, page, marked} = live(conn, "/dashboards/#{dashboard.id}")
      assert [_mark] = texts(marked, "#dashboard-wealth [data-role='overview-stale']")
      settle(page)

      assert text(page, "#dashboard-load-error") ==
               "Problem Couldn't load the dashboard figures."

      refute has_element?(page, "[data-role='overview-stale']")

      assert text(page, "#dashboard-performance [data-role='performance-failed']") ==
               "Computation failed. Reload retries."

      assert texts(page, "#dashboard-overview [aria-busy='true']") == []
    end
  end

  # The walk is stored in `derived_values`, as the application configures it.
  # A table that takes no further row ends Wealth's walk, and none of its
  # other reads, in an error; the sandbox takes the constraint back.
  defp refuse_fresh_walks! do
    DerivedConfig.enable!(lifetimes: [performance_view_analysis: :durable])
    Repo.query!("ALTER TABLE derived_values ADD CONSTRAINT refused CHECK (false) NOT VALID")
  end
end
