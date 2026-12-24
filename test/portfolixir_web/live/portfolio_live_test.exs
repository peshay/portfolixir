defmodule PortfolixirWeb.PortfolioLiveTest do
  use PortfolixirWeb.ConnCase

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers, only: [node!: 2, open: 2, text: 1, texts: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Classifications
  alias Portfolixir.Fx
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

  # ADR-0040 (#709): drift renormalises to the allocated portion only where a
  # plan is deliberately short. Tests whose subject is the DRIFT REPORT opt into
  # a full plan with this helper, so their figures are unchanged; tests whose
  # subject is the Sigma HINT keep the short plan they were written against.
  defp complete_plan!(portfolio, remainder) do
    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), portfolio, Decimal.new(remainder))
    :ok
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

  # User story (Sprint 7 closing act, two-way coverage for FR-37 #665):
  # As a local portfolio maintainer with a many-category plan,
  # I want the drift threshold my agent already has as `min_drift=` available
  # on the allocation table itself,
  # so that "what actually needs attention" is one click on the page rather
  # than a read I have to ask the agent for.
  #
  # Acceptance criteria:
  # - The drift table carries threshold chips; without one every category
  #   shows, exactly as before.
  # - Picking a threshold keeps only the categories whose ABSOLUTE drift meets
  #   it, and hides the rest along with their position rows.
  # - The active chip is marked by more than colour (UX-DR7) and by
  #   aria-pressed, and the table says how many of how many categories it is
  #   showing (UX-DR21) so a filtered read is never mistaken for the whole
  #   tree.
  # - The threshold rides the URL, so a reconnect (or a shared link) restores
  #   the filtered table instead of snapping back to everything.
  # - A garbled threshold degrades to "all" rather than crashing.
  describe "the allocation drift threshold" do
    # Core 50% vs 49% target (+1 pp), Satellite 40% vs 30% (+10 pp), cash 10%
    # vs the 21% remainder (-11 pp). Two targeted categories, one clearly over
    # any sane threshold and one clearly under it.
    defp drift_world do
      %{portfolio: portfolio} =
        world = WorldFixtures.base_world(name: "Drift", cash_name: "Giro", depot_name: "Depot")

      core_security = WorldFixtures.create_security!(name: "Core ETF", ticker: "COR")
      satellite_security = WorldFixtures.create_security!(name: "Satellite ETF", ticker: "SAT")

      today = Date.utc_today()

      WorldFixtures.deposit!(world, "1000", Date.add(today, -10))

      WorldFixtures.buy!(world, core_security,
        quantity: "5",
        price: "100",
        date: Date.add(today, -9)
      )

      WorldFixtures.buy!(world, satellite_security,
        quantity: "4",
        price: "100",
        date: Date.add(today, -9)
      )

      WorldFixtures.put_quote!(core_security, today, "100")
      WorldFixtures.put_quote!(satellite_security, today, "100")

      {:ok, classification} =
        Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

      {:ok, core} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: "Core",
          color: "#2563eb"
        })

      {:ok, satellite} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: "Satellite",
          color: "#f97316"
        })

      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          core_security.id,
          classification.id,
          core.id
        )

      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          satellite_security.id,
          classification.id,
          satellite.id
        )

      {:ok, _} =
        Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
          %{"category_id" => core.id, "target_weight" => "0.49"},
          %{"category_id" => satellite.id, "target_weight" => "0.30"}
        ])

      complete_plan!(portfolio, "0.21")

      Map.merge(world, %{classification: classification, core: core, satellite: satellite})
    end

    # User story (#788, UX-DR15 — the tail of the inventory):
    # As a local portfolio maintainer reading the drift table on a phone,
    # I want the table to scroll inside its own wrapper,
    # so that its value columns are readable instead of clipped ("7.(").
    #
    # Acceptance criteria:
    # - The drift table sits in the shared `.data-table-wrapper`.
    test "the drift table owns its scroller", %{conn: conn} do
      _world = drift_world()

      {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
      render_async(view)

      assert has_element?(view, ".data-table-wrapper > table.drift-table")
    end

    test "a threshold keeps only the categories that deviate by at least that much",
         %{conn: conn} do
      world = drift_world()

      {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
      render_async(view)

      # Rows are identified by their category id, not by their name: the name
      # also appears in the donut legend and in the position rows, so a name
      # match cannot tell "the row is gone" from "the row is collapsed".
      row? = fn category ->
        has_element?(
          view,
          ~s(.drift-table tr [phx-value-category-id="#{category.id}"])
        )
      end

      # Unfiltered: both categories, and the surface says so.
      assert row?.(world.core)
      assert row?.(world.satellite)
      assert view |> element(~s([data-role="drift-filter-summary"])) |> render() =~ "2"

      # 5 pp keeps Satellite (+10 pp) and drops Core (+1 pp).
      view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()

      assert row?.(world.satellite)
      refute row?.(world.core)

      summary = view |> element(~s([data-role="drift-filter-summary"])) |> render()
      assert summary =~ "1"
      assert summary =~ "2"

      # A hidden category takes its position rows with it: expanding Core
      # before filtering must not leave "Core ETF" behind under a threshold
      # its category does not meet.
      view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()
      view |> element(~s([data-role="toggle-all-categories"])) |> render_click()
      assert view |> element(".drift-table") |> render() =~ "Core ETF"

      view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()
      refute view |> element(".drift-table") |> render() =~ "Core ETF"
      assert view |> element(".drift-table") |> render() =~ "Satellite ETF"

      # 1 pp keeps both again: Core's +1 pp meets the threshold exactly.
      view |> element(~s([data-role="drift-chip"][phx-value-pp="1"])) |> render_click()

      assert row?.(world.core)
      assert row?.(world.satellite)
    end

    test "the active threshold is marked beyond colour and rides the URL", %{conn: conn} do
      world = drift_world()

      {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
      render_async(view)

      view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render_click()
      patched = assert_patch(view)

      active = view |> element(~s([data-role="drift-chip"][phx-value-pp="5"])) |> render()
      assert active =~ ~s(aria-pressed="true")
      assert active =~ "is-active"

      idle = view |> element(~s([data-role="drift-chip"][phx-value-pp="1"])) |> render()
      assert idle =~ ~s(aria-pressed="false")

      assert patched =~ "tab=allocation"
      assert patched =~ "drift=5"

      # A reconnect remounts at that URL and finds the table still filtered.
      {:ok, remounted, _html} = live(conn, patched)
      render_async(remounted)

      assert has_element?(
               remounted,
               ~s(.drift-table tr [phx-value-category-id="#{world.satellite.id}"])
             )

      refute has_element?(
               remounted,
               ~s(.drift-table tr [phx-value-category-id="#{world.core.id}"])
             )
    end

    test "a garbled threshold degrades to showing everything", %{conn: conn} do
      world = drift_world()

      {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&drift=lots")
      render_async(view)

      assert has_element?(view, ~s(.drift-table tr [phx-value-category-id="#{world.core.id}"]))

      assert has_element?(
               view,
               ~s(.drift-table tr [phx-value-category-id="#{world.satellite.id}"])
             )

      assert view |> element(~s([data-role="drift-filter-summary"])) |> render() =~ "2"
    end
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

  test "the Allocation & targets tab shows the donut and drift (ADR-0022)", %{conn: conn} do
    world = seed_world()
    complete_plan!(world.portfolio, "0.4")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")

    html = render_async(view)

    # Sunburst slice in the category colour, legend and drift row.
    assert html =~ ~s(fill="#2563eb")
    assert html =~ "Core"
    # Cash now joins the allocation's 100% basis (securities 880 + counting cash
    # 200 = 1080), so Core's actual share is 880/1080 = 81.5%, not 100%, and the
    # cash row reports the 200 EUR / 18.5% share (issue #335).
    assert html =~ "81.5"
    assert html =~ "60.0"
    # Drift (actual - target, ADR-0023): 880 - 0.6 * 1080 = +232 (overweight).
    assert html =~ "232.00"
    # The dedicated cash row in the drift table.
    assert html =~ ~s(data-role="allocation-cash")
    assert html =~ "Cash"
  end

  # User story:
  # As a local portfolio maintainer who steers a cash quote (issue #335),
  # I want the cash row to show its SOLL target and drift (not a dash) when a
  # cash target is set, and the sunburst to carry a neutral cash segment,
  # so that I can read how far the actual cash share is from my target.
  #
  # Acceptance criteria:
  # - With a cash target set, the cash row renders the target percent and a
  #   drift amount in the base currency (the non-zero-target branch), not "—".
  # - The sunburst carries the neutral cash colour for the cash segment.
  test "renders the cash row target and drift when a cash target is set", %{conn: conn} do
    world = seed_world()

    # Steer a 10% cash quote: actual cash 200/1080 = 18.5% vs. 10% target.
    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.10"))

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    cash_row = view |> element(~s([data-role="allocation-cash"])) |> render()
    # The non-zero-target branch: the target percent renders instead of a dash.
    assert cash_row =~ "10.0"
    # The drift cell renders an amount in the base currency, not a dash.
    assert cash_row =~ "EUR"
    refute cash_row =~ "—"

    # The neutral cash colour is used for the cash segment / swatch.
    assert html =~ "#0ea5e9"
  end

  # User story:
  # As a local portfolio maintainer with no spare cash counting toward the quote,
  # I want the allocation to omit the cash sunburst segment (and legend entry)
  # while still showing the cash row at zero,
  # so that an empty cash quote does not draw a phantom slice (issue #335).
  #
  # Acceptance criteria:
  # - With zero counting cash, the cash row still renders at a 0 value.
  # - The cash row shows the dash for target and drift (the zero-target branch).
  test "omits the cash sunburst segment when there is no counting cash", %{conn: conn} do
    %{portfolio: portfolio} =
      world = WorldFixtures.base_world(name: "No Cash Depot")

    security = WorldFixtures.create_security!(name: "Solo ETF", ticker: "SOLO")

    today = Date.utc_today()
    start = Date.add(today, -10)

    # Deposit exactly the buy cost so the cash account ends at zero: counting
    # cash is 0, so the sunburst carries no cash segment.
    WorldFixtures.deposit!(world, "800", start)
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
        %{"category_id" => core.id, "target_weight" => "1.0"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # The cash row still renders, at zero value and with the dash (zero-target
    # branch); there is no counting cash to steer.
    cash_row = view |> element(~s([data-role="allocation-cash"])) |> render()
    assert cash_row =~ "0.00"
    assert cash_row =~ "—"
  end

  test "renders a nested sunburst and an indented, rolled-up child row", %{conn: conn} do
    world = seed_world()

    # Add a sub-category under Core and assign a second holding to it; Core's
    # IST must roll the child up, and the child row must render indented.
    {:ok, sub} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Core Tech",
        color: "#10b981",
        parent_id: world.core.id
      })

    {:ok, second} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Tech ETF",
        ticker_symbol: "TEC",
        currency_code: "EUR",
        asset_class: "etf"
      })

    {:ok, _} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: second.id,
        type: "buy",
        date: Date.add(Date.utc_today(), -10),
        quantity: "2",
        price: "50",
        fees: "0",
        taxes: "0",
        currency_code: "EUR"
      })

    {:ok, _} =
      Quotes.upsert_many(second.id, [%{date: Date.utc_today(), close: "50", source: "manual"}])

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        second.id,
        world.classification.id,
        sub.id
      )

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # Two rings: the parent ring and the child ring at different radii.
    assert html =~ ~s(class="donut sunburst")
    assert html =~ ~s(fill="#10b981")
    # The outermost ring carries the individual positions (PP style): no
    # in-chart text, the security name is the tooltip title. Since Sprint 38
    # K3 (board 02 ②, the chart language's rule 2) every piece is one wash
    # with its outer edge in the full colour, no position shaded lighter.
    refute html =~ ~s(fill-opacity)
    assert html =~ ~s(class="sunburst-seg__edge")
    assert html =~ "Tech ETF"
    assert html =~ "World ETF"

    # The tree starts at the top level (owner request); expanding reveals the
    # child row with its nested class and sub-category name.
    view |> element(~s([data-role="toggle-all-categories"])) |> render_click()
    expanded = view |> element(".drift-table") |> render()
    assert expanded =~ "is-child"
    assert expanded =~ "Core Tech"
  end

  test "tapping a slice echoes its details below the chart (mobile hover)", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # Nothing selected: the centre carries the reference value (issue 793),
    # no detail line and no coaching sentence (UX-DR11, #791).
    refute html =~ ~s(class="sunburst-detail")
    centre = view |> element(~s([data-role="sunburst-centre"])) |> render()
    refute centre =~ "Core"
    assert centre =~ "100"

    html =
      render_click(view, "select_segment", %{
        "name" => "Core",
        "percent" => "100.0",
        "amount" => "880.00",
        "color" => "#2563eb",
        "target" => "60.0"
      })

    refute html =~ ~s(class="sunburst-detail")
    centre = view |> element(~s([data-role="sunburst-centre"])) |> render()
    assert centre =~ "Core"
    assert centre =~ "880.00"
    assert centre =~ "60.0"

    # A non-hex colour cannot reach the style attribute.
    html =
      render_click(view, "select_segment", %{
        "name" => "X",
        "percent" => "1.0",
        "amount" => "1.00",
        "color" => "red;background:url(x)"
      })

    refute html =~ "url(x)"
  end

  # User story:
  # As a local portfolio maintainer hovering the allocation sunburst,
  # I want an instant custom tooltip with the slice's name, value and
  # percentage,
  # so that I see the details immediately rather than after the browser's
  # native <title> delay.
  #
  # Acceptance criteria:
  # - The sunburst container carries the SunburstTooltip JS hook so the client
  #   can render an instant tooltip on hover.
  # - Each slice is server-rendered with stable data-label, data-value and
  #   data-percent attributes the hook reads, and keeps a native <title> as a
  #   no-JS fallback.
  test "the sunburst carries the tooltip hook and per-slice data attributes", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # The container opts into the instant-tooltip hook.
    assert html =~ ~s(phx-hook="SunburstTooltip")
    # Slices carry the data the hook reads, plus the native <title> fallback.
    assert html =~ ~s(data-label="Core")
    assert html =~ ~s(data-percent=)
    assert html =~ ~s(data-value=)
    assert html =~ "<title>"
  end

  # User story:
  # As a local portfolio maintainer setting target weights across a
  # hierarchical classification tree,
  # I want subtle consistency hints showing whether my sub-category targets add
  # up to their parent's target and whether the top-level targets add up to
  # 100%,
  # so that I can spot diverging targets at a glance without the app blocking me
  # from saving freely chosen weights.
  #
  # Acceptance criteria:
  # - The allocation header shows "Σ target top level: Z%", highlighted only
  #   when Z > 100% (amended by #875: ADR-0040 §3, DESIGN.md D3 — under 100 %
  #   is a choice, and the header names the drift's basis instead).
  # - A parent category with child targets shows "subcategories: X% of Y%",
  #   shown yellow when X ≠ Y.
  # - The hints are advisory only; the target save path stays unchanged.
  test "shows top-level and parent target consistency hints when targets diverge",
       %{conn: conn} do
    world = seed_world()

    # Core has a 60% target (top level sum = 60% ≠ 100% → header highlighted).
    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Core Tech",
        color: "#10b981",
        parent_id: world.core.id
      })

    {:ok, bonds} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Core Bonds",
        color: "#f59e0b",
        parent_id: world.core.id
      })

    # Children target 0.3 + 0.2 = 0.5 ≠ Core's 0.6 → parent hint yellow.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => tech.id, "target_weight" => "0.3"},
        %{"category_id" => bonds.id, "target_weight" => "0.2"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # Top-level Σ hint: 60 % is a plan with a remainder, not a mismatch — no
    # warning colour, and the drift's basis named (#875).
    top = view |> element(~s([data-role="target-sum-top-level"])) |> render()
    assert top =~ "60.0"
    refute top =~ "is-target-mismatch"
    assert top =~ "drift against the allocated portion"

    # Parent hint under Core: subcategories 50% of 60%, yellow.
    parent = view |> element(~s([data-role="target-consistency-hint"])) |> render()
    assert parent =~ "50.0"
    assert parent =~ "60.0"
    assert parent =~ "is-target-mismatch"
    assert html =~ "subcategories"
  end

  # User story (consistency, continued):
  # When the targets are consistent (children sum to the parent and the top
  # level sums to 100%) the hints carry no highlight.
  #
  # Acceptance criteria:
  # - With consistent targets the header hint shows 100% without the mismatch
  #   class.
  # - A parent whose children sum to its target shows the hint without the
  #   mismatch class.
  test "shows consistent target hints without highlight when targets add up",
       %{conn: conn} do
    world = seed_world()

    # Reset Core to a full 100% target so the top level sums to 100%.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "target_weight" => "1.0"}
      ])

    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Core Tech",
        color: "#10b981",
        parent_id: world.core.id
      })

    {:ok, bonds} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Core Bonds",
        color: "#f59e0b",
        parent_id: world.core.id
      })

    # Children target 0.6 + 0.4 = 1.0 = Core's 1.0 → consistent.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => tech.id, "target_weight" => "0.6"},
        %{"category_id" => bonds.id, "target_weight" => "0.4"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    top = view |> element(~s([data-role="target-sum-top-level"])) |> render()
    assert top =~ "100.0"
    refute top =~ "is-target-mismatch"

    parent = view |> element(~s([data-role="target-consistency-hint"])) |> render()
    assert parent =~ "100.0"
    refute parent =~ "is-target-mismatch"
  end

  test "switches the performance period from the cached analysis", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # The default period is 1y (UAT fix round) — "max" grows unreadable as
    # the history accumulates.
    assert view |> element(~s(button[phx-value-period="1y"])) |> render() =~ "is-active"

    html = view |> element(~s(button[phx-value-period="max"])) |> render_click()

    # No new async round needed — the cached daily series is re-chained.
    assert view |> element(~s(button[phx-value-period="max"])) |> render() =~ "is-active"
    assert html =~ "8.0"
  end

  # User story (#1122, Sprint 21 γ1; board 01 ④, option 3): As the operator
  # arriving on Wealth from the Overview's year-to-date total, I want Wealth
  # to open on that period, read from the address and stored nowhere on the
  # server, so that the figures I land on are the card's period. (#1432,
  # plan amendment D-A1, reverses "stored nowhere" for the browser: a pick
  # is remembered there, test/browser/period_memory_test.exs; an arrival
  # by link is not.)
  #
  # Acceptance criteria:
  # - `/portfolio?period=ytd` opens with the YTD token pressed and active.
  # - A token Wealth does not offer (`?period=bogus`, a range) opens at 1J.
  # - A later `/portfolio` opens at 1J: the server stored nothing.
  # - The view switcher's accessible name reads „Aktive Ansicht“ in German,
  #   the word the Overview's view sentence uses (board 01, found while
  #   drawing 4).
  test "Wealth reads ?period= on arrival and stores nothing", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?period=ytd")
    render_async(view)

    assert has_element?(view, ~s(button[phx-value-period="ytd"][aria-pressed="true"]))
    assert has_element?(view, ~s(button[phx-value-period="1y"][aria-pressed="false"]))

    for bogus <- ["bogus", "2026-01-01..2026-02-01", ""] do
      {:ok, view, _html} = live(conn, "/portfolio?" <> URI.encode_query(%{"period" => bogus}))
      assert has_element?(view, ~s(button[phx-value-period="1y"][aria-pressed="true"]))
    end

    {:ok, view, _html} = live(conn, "/portfolio")
    assert has_element?(view, ~s(button[phx-value-period="1y"][aria-pressed="true"]))

    {:ok, view, _html} = live(conn, "/portfolio?locale=de")
    assert has_element?(view, ~s(.view-switcher[aria-label="Aktive Ansicht"]))
    assert has_element?(view, ~s(.view-switcher__options[aria-label="Aktive Ansicht"]))
  end

  # User story (#563):
  # As a local portfolio maintainer,
  # I want a previous-year picker and a custom from/to range next to the
  # fixed period buttons,
  # so that I can answer "how was last year?" without reading it off the max
  # chart.
  #
  # Acceptance criteria:
  # - A year dropdown offers every year with data; picking one re-chains the
  #   cached analysis over that calendar year (no new walk).
  # - A from/to date range re-chains the same way, clamped to the history.
  # - from > to is rejected with a terse inline note; the period keeps.
  test "re-chains a previous year and a custom range from the period picker", %{conn: conn} do
    Classifications.ensure_builtins()

    world =
      WorldFixtures.base_world(name: "Jahres Depot", cash_name: "Giro J", depot_name: "Depot J")

    security = WorldFixtures.create_security!(name: "Year ETF", ticker: "YRE")

    today = Date.utc_today()
    last_year = today.year - 1
    start = Date.new!(last_year, 1, 10)
    year_end = Date.new!(last_year, 12, 31)

    # Last year: 1000 in at 100, closing at 110 (+10%). This year: 121 (+10%).
    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "10", price: "100", date: start)
    WorldFixtures.put_quotes!(security, [{start, "100"}, {year_end, "110"}, {today, "121"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # The year dropdown offers exactly the years with data.
    # #801: the walked years are chips in the custom-range popover.
    assert has_element?(view, "#period-custom button[phx-value-year='#{last_year}']")
    assert has_element?(view, "#period-custom button[phx-value-year='#{today.year}']")
    refute has_element?(view, "#period-custom button[phx-value-year='#{last_year - 1}']")

    # Picking last year re-chains that calendar year: +10%.
    html = render_change(view, "select_year", %{"year" => Integer.to_string(last_year)})
    assert html =~ "+10.0"
    assert html =~ "(#{last_year})"

    # A custom range from last year's close to today: 1100 -> 1210 on a 1000
    # base at the range start = +21%.
    html =
      render_submit(view, "select_range", %{"from" => "#{year_end}", "to" => "#{today}"})

    assert html =~ "+21.0"
    refute html =~ ~s(data-role="range-error")

    # Backwards range: terse note, the shown period stays.
    html = render_submit(view, "select_range", %{"from" => "#{today}", "to" => "#{year_end}"})
    assert html =~ ~s(data-role="range-error")
    assert html =~ "+21.0"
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
  # As a local portfolio maintainer reading the allocation/drift table,
  # I want numeric columns right-aligned with tabular figures,
  # so that digit places, decimal separators and signs align vertically,
  # and I want negative drift values coloured red while keeping the − sign,
  # so that underweight categories (actual - target < 0, ADR-0023) are
  # visually distinct without relying on colour alone (UX-DR7 / WCAG 1.4.1).
  #
  # Acceptance criteria:
  # - Numeric cells (value, actual %, target %, drift) carry the "num" class.
  # - A drift cell with a negative value carries the "is-negative" class.
  # - The − sign character is still present in a negative drift cell (not
  #   stripped or replaced), so the information is available without colour.
  test "drift table numeric cells are right-aligned and negative drift is coloured red",
       %{conn: conn} do
    world = seed_world()

    # Raise Core's target to 90% so the row is underweight under ADR-0023:
    # drift = 880 − 0.9 × 1080 = −92.00 → negative. The plan is completed to
    # Sigma = 1.0 (ADR-0040, #709) so that figure is the real drift rather than
    # one measured against a short plan.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "target_weight" => "0.9"}
      ])

    complete_plan!(world.portfolio, "0.1")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # The first body row is Core; select the whole drift table to inspect it.
    drift_table = view |> element(".drift-table") |> render()

    # Numeric header cells carry the "num" class for right-align/tabular-nums.
    assert drift_table =~ ~s(th class="num")

    # Numeric data cells carry the "num" class.
    assert drift_table =~ ~s(td class="num")

    # The negative drift cell carries both "num" and "is-negative".
    assert drift_table =~ ~s(is-negative)

    # The − sign character is present in the rendered output (colour is not
    # the only indicator — UX-DR7).
    assert drift_table =~ "-92.00"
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

  # User story (#793):
  # As a local portfolio maintainer reading the allocation sunburst,
  # I want the chart to carry its basis line, a centre that reads, values in
  # the legend and the "Data as table" disclosure the other charts have,
  # so that the sunburst is a chart of record, not a picture with prose.
  #
  # Acceptance criteria:
  # - The basis line carries the plan (classification), the Σ of the top
  #   level, the view and the as-of date. Amended by #875 (board 09, ADR-0040
  #   §2/§3, DESIGN.md D3): a plan under 100 % carries no warning colour; the
  #   Σ names the drift's basis, the allocated portion, instead.
  # - The centre is a polite live region carrying the reference value, or the
  #   touched segment's name, value and actual against target.
  # - The legend shows the value next to the share.
  # - "Data as table" renders under the sunburst with the same control and
  #   label as the performance chart's; opening it reveals the drift table.
  test "the sunburst carries basis line, centre, legend values and the disclosure (#793)", %{
    conn: conn
  } do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    basis = view |> element(~s([data-role="allocation-basis"])) |> render()
    assert basis =~ "Strategy"
    assert basis =~ "Σ"
    assert basis =~ "60.0"
    assert basis =~ "Everything"
    assert basis =~ Date.to_iso8601(Date.utc_today())
    assert basis =~ ~s(data-role="target-sum-top-level")
    refute basis =~ "is-target-mismatch"
    assert basis =~ "drift against the allocated portion"

    centre = view |> element(~s([data-role="sunburst-centre"])) |> render()
    assert centre =~ ~s(aria-live="polite")
    assert centre =~ "EUR"
    assert centre =~ "100"

    legend = view |> element(".donut-legend") |> render()
    assert legend =~ "880.00"

    disclosure = view |> element(~s(details[data-role="allocation-disclosure"])) |> render()
    assert disclosure =~ "disclosure-summary"
    assert disclosure =~ "Data as table"
    assert disclosure =~ ~s(data-role="allocation-table-purpose")
    assert disclosure =~ ~s(class="drift-table")
    refute has_element?(view, ".sunburst-detail")
  end

  # User story:
  # As a local portfolio maintainer with reduced-motion enabled or not,
  # I want the allocation sunburst to build with a decorative sequential
  # sweep that never distorts geometry,
  # so that the finished proportions are correct from the first frame
  # (owner pick F1, 2026-08-05 — opacity-only, staggered per segment).
  #
  # Acceptance criteria:
  # - Every sunburst segment carries a --seg-delay custom property for the
  #   CSS sweep; the sweep itself lives behind the no-preference gate in
  #   app.css (pinned by the motion invariant test).
  test "sunburst segments carry their reveal delay", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    assert html =~ "--seg-delay:"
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

  # User story:
  # As a local portfolio maintainer tracking currency exposure,
  # I want the Currency classification view to show EUR cash inside the EUR
  # bucket and USD cash inside the USD bucket (not as a separate currency-less
  # "Cash" lump),
  # so that the sunburst and drift table reflect my actual currency exposure.
  #
  # Acceptance criteria:
  # - Switching to the Currency classification shows EUR cash in the EUR row.
  # - USD cash (after FX conversion) appears in the USD row.
  # - No currency-less "Cash" row is shown in the Currency view.
  # - The asset-class view still shows a separate Cash row (issue #335).
  # - The total basis (total_value) is identical for both classification views.
  test "currency allocation view attributes cash to its currency bucket (issue #407)",
       %{conn: conn} do
    %{portfolio: portfolio} =
      world = WorldFixtures.base_world(name: "FX Portfolio", cash_name: "EUR Giro")

    # Seed EUR/USD rate so the USD account can be valued.
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          rate: "1.1",
          date: Date.utc_today(),
          source: "manual"
        }
      ])

    {:ok, usd_cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "USD Giro",
        currency_code: "USD"
      })

    # Deposit 200 EUR into EUR account and set 110 USD (= 100 EUR) in USD account.
    WorldFixtures.deposit!(world, "200", Date.utc_today())

    {:ok, _} =
      Ledger.set_cash_balance(Portfolixir.Actor.owner_ui(), usd_cash, %{
        date: Date.utc_today(),
        amount: "110"
      })

    Classifications.ensure_builtins()
    classifications = Classifications.list_classifications()
    currency_cl = Enum.find(classifications, &(&1.key == "currency"))
    asset_cl = Enum.find(classifications, &(&1.key == "asset_class"))

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Switch to the Currency classification.
    view
    |> form("#portfolio-allocation form", %{"classification_id" => to_string(currency_cl.id)})
    |> render_change()

    html = render_async(view)

    # EUR cash (200 EUR) attributed to the EUR category row in the drift table.
    assert html =~ "EUR"
    # No currency-less cash row with data-role="allocation-cash" in currency view.
    refute has_element?(view, ~s([data-role="allocation-cash"]))

    # Switch back to the asset-class classification.
    view
    |> form("#portfolio-allocation form", %{"classification_id" => to_string(asset_cl.id)})
    |> render_change()

    asset_html = render_async(view)

    # In the asset-class view the separate Cash row is still present (issue #335).
    assert asset_html =~ ~s(data-role="allocation-cash")
    assert asset_html =~ "Cash"
  end

  # -- Story 5 (#468): per-view SOLL/drift viewer on the portfolio page --------

  # A custom Strategy tree on the base world with one Core category holding the
  # only security, plus a named view, so the viewer can read a per-view plan.
  defp viewer_world do
    %{portfolio: portfolio} =
      world = WorldFixtures.base_world(name: "Plan Depot", cash_name: "Giro", depot_name: "Depot")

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

    {:ok, scoped_view} = Buckets.create_view(Actor.owner_ui(), %{name: "Strategie"})

    Map.merge(world, %{
      classification: classification,
      core: core,
      security: security,
      scoped_view: scoped_view,
      portfolio: portfolio
    })
  end

  # User story:
  # As a local portfolio maintainer rebalancing against my plan (ADR-0023),
  # I want to expand a drift-table category into its member securities, each
  # with its share of the category drift and an indicative buy/sell quantity
  # at the valuation price,
  # so that I can read what a corrective trade would look like — while the app
  # never creates, stores, or transmits an order.
  #
  # Acceptance criteria:
  # - A category with positions carries a toggle; the positions are hidden
  #   until it is expanded.
  # - An expanded category lists each security with value, weight, its share
  #   of the drift, and a sell (positive drift) / buy (negative) hint with the
  #   indicative quantity, rounded only at display (ADR-0016).
  # - There is no order button, form, or persisted state behind the hint.
  test "expands a drift category into member securities with rebalancing hints",
       %{conn: conn} do
    world = seed_world()
    complete_plan!(world.portfolio, "0.4")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Collapsed by default: no position rows in the drift table.
    refute has_element?(view, ~s([data-role="allocation-position"]))

    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    drift_table = view |> element(".drift-table") |> render()

    # The member security with its value and weight (880 of 1080 = 81.5%).
    assert drift_table =~ "World ETF"
    assert drift_table =~ "880.00"

    # Its share of Core's drift (the only position: the full +232.00) and the
    # sell hint at the implied unit price: 232 × 8 / 880 ≈ 2.11 units.
    position_row = view |> element(~s([data-role="allocation-position"])) |> render()
    assert position_row =~ "232.00"
    # The hint names the unit so the quantity cannot be misread as an amount
    # (Steve UAT, reconsolidation).
    assert position_row =~ "Sell"
    assert position_row =~ "2.11"
    assert position_row =~ "units"
    # The hint renders in aligned parts (verb / ≈ / quantity / unit) so the
    # quantities line up across rows (UAT fix round).
    assert position_row =~ ~s(class="rebalance-verb")
    assert position_row =~ ~s(class="rebalance-qty")

    # Collapse again: the position rows disappear.
    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    refute has_element?(view, ~s([data-role="allocation-position"]))
  end

  # User story (ADR-0023, point 3):
  # As the operator reading what a corrective trade would look like,
  # I want nothing beside the hint that could carry it out,
  # so that a quantity I read never becomes a booking or an order.
  #
  # Acceptance criteria:
  # - With every row shown, a held position's hint, one not yet held and an
  #   unassigned position among them, the section's controls are those that
  #   choose what is shown: the tree, the mode, the threshold, the rows, their
  #   order and a note's length, and the way to the Classifications page. No
  #   other button, link, field or event stands in it, in the tree and in the
  #   flat list.
  test "no control of the allocation section acts on a rebalancing hint", %{conn: conn} do
    world = seed_world()
    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")
    WorldFixtures.put_quote!(moon, Date.utc_today(), "50")
    loose = WorldFixtures.create_security!(name: "Loose ETF", ticker: "LOOSE")
    WorldFixtures.buy!(world, loose, quantity: "1", price: "50", date: Date.utc_today())

    {:ok, _} =
      Classifications.assign_security(
        Actor.owner_ui(),
        moon.id,
        world.classification.id,
        world.core.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{
          "category_id" => world.core.id,
          "security_id" => world.security.id,
          "target_weight" => "0.5"
        },
        %{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0.2"}
      ])

    tree = open(conn, "/portfolio?tab=allocation")
    tree |> element(~s([data-role="toggle-all-categories"])) |> render_click()
    flat = open(conn, "/portfolio?tab=allocation&alloc=positions")

    shown = [
      {"button", ["click:set_allocation_mode", "button"]},
      {"form", ["change:select_classification"]},
      {"select", []},
      {"option", []},
      {"a", ["/classifications"]},
      {"a", ["/classifications/#{world.classification.id}"]},
      # A clamped note and the button that opens it, in the browser alone.
      {"div", ["hook:NoteClamp"]},
      {"button", ["button"]}
    ]

    rows = [
      {"svg", ["hook:SunburstTooltip"]},
      {"path", ["click:select_segment"]},
      {"details", ["hook:DisclosureState"]},
      {"button", ["click:toggle_all_categories", "button"]},
      {"button", ["click:set_drift_threshold", "button"]},
      {"button", ["click:toggle_category_positions", "button"]},
      {"td", ["click:toggle_category_positions"]}
    ]

    order = [{"button", ["click:sort_flat_positions", "button"]}]

    for {view, allowed} <- [{tree, shown ++ rows}, {flat, shown ++ order}] do
      section = node!(view, "#portfolio-allocation")
      assert text(section) =~ "Loose ETF"
      assert length(texts(section, "[data-role='rebalance-hint']", [])) == 2
      assert controls(section) -- allowed == []
    end
  end

  # What a reader can set off inside `node`: each control and each element with
  # an event, as `{tag, what it sends or opens}`.
  defp controls(node) do
    for {tag, attributes, _children} <- Floki.find(node, "*"),
        events = for({"phx-" <> name, event} <- attributes, acting?(name), do: "#{name}:#{event}"),
        targets = for({name, to} <- attributes, name in ~w(href action type), do: to),
        tag in ~w(a button form input select textarea option object iframe) or events != [],
        uniq: true,
        do: {tag, events ++ targets}
  end

  # `phx-value-*` says what an event carries, not that there is one.
  defp acting?(name), do: not String.starts_with?(name, "value-")

  # User story (#481 slice 2a, ADR-0030 — the owner's own words):
  # As the portfolio owner steering per position,
  # I set SOLL on positions I do not own yet — that is the point of
  # position-level SOLL — and those positions must be visible in the
  # allocation view's plan, with IST 0 and their full underweight drift,
  # so the plan tells me what needs buying.
  #
  # Acceptance criteria (binding display rule):
  # - A position row is shown when it has holdings in scope OR a position SOLL
  #   target > 0 in the active view's plan; the not-yet-held row renders with
  #   IST 0, its drift, a buy hint at the latest quote, and a text "not held"
  #   marker (never hue alone, UX-DR7) in the tree AND the flat table.
  # - The category row shows the EFFECTIVE target (position sum wins) and
  #   badges an explicit/position conflict with focusable microcopy (UX-DR11).
  # - A position is hidden ONLY when SOLL is 0/absent AND holdings are zero.
  test "renders a not-yet-held position SOLL row with IST 0 and a not-held marker",
       %{conn: conn} do
    world = seed_world()

    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")
    WorldFixtures.put_quote!(moon, Date.utc_today(), "50")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        moon.id,
        world.classification.id,
        world.core.id
      )

    # Position SOLL: held World ETF 0.5, unheld Moon ETF 0.2. The explicit
    # Core weight (0.6, from seed_world) stays stored — the position sum (0.7)
    # steers and the mismatch is badged (ADR-0030).
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{
          "category_id" => world.core.id,
          "security_id" => world.security.id,
          "target_weight" => "0.5"
        },
        %{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0.2"}
      ])

    # Completed to Sigma = 1.0 (ADR-0040, #709): the position sum is 0.7, and
    # without the remaining 0.3 the drift below would be measured against a
    # short plan. With a full plan the figures are the ones this test was
    # written for.
    complete_plan!(world.portfolio, "0.3")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # The category row shows the effective target (70%); the conflict is a
    # data note above the table (#719, D3) — the pill in the data cell is
    # retired.
    drift_table = view |> element(".drift-table") |> render()
    assert drift_table =~ "70.0"
    refute has_element?(view, ~s([data-role="category-target-badge"]))
    note = view |> element(~s([data-role="target-conflict-note"])) |> render()
    assert note =~ "position targets"
    assert note =~ "Core"
    assert note =~ "data-note--problem"

    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    drift_table = view |> element(".drift-table") |> render()

    # The not-yet-held row: IST 0, the "not held" text marker, the full
    # underweight drift (-0.2 × 1080 = -216) and a buy hint at the latest
    # quote (216 / 50 = 4.32 units).
    assert drift_table =~ "Moon ETF"
    assert has_element?(view, ~s([data-role="not-held"]))
    moon_row = view |> element(~s(tr[data-role="allocation-position"]), "Moon ETF") |> render()
    assert moon_row =~ "Moon ETF"
    assert moon_row =~ "not held"
    assert moon_row =~ "216.00"
    assert moon_row =~ "Buy"
    assert moon_row =~ "4.32"

    # The held row carries its own SOLL drift: 880 - 0.5 × 1080 = +340,
    # sell 340 × 8 / 880 ≈ 3.09 units.
    world_row = view |> element(~s(tr[data-role="allocation-position"]), "World ETF") |> render()
    assert world_row =~ "World ETF"
    assert world_row =~ "50.0"
    assert world_row =~ "340.00"
    assert world_row =~ "Sell"
    assert world_row =~ "3.09"
    refute world_row =~ "not held"

    # The flat positions table shows the same row with the marker and hint.
    {:ok, flat_view, _html} = live(conn, "/portfolio?tab=allocation&alloc=positions")
    render_async(flat_view)

    flat_table = flat_view |> element(~s([data-role="flat-positions"])) |> render()
    assert flat_table =~ "Moon ETF"
    assert flat_table =~ "not held"
    assert flat_table =~ "216.00"
    assert flat_table =~ "4.32"
  end

  # User story (issue #730, Sprint 7 UAT walkthrough at 390 px):
  # As a phone user who just summoned a column,
  # I want that column on screen at the moment I asked for it,
  # so that the drift table's Drift — and the history's Saldo — never sit
  # 300 px of sideways scrolling away.
  #
  # Acceptance criteria:
  # - The Drift header and cells carry `col-subject`, whose stylesheet rule
  #   pins them to the right edge of the table's own scroller.
  test "the drift column is the pinned subject column (col-subject)", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    table = view |> element(".drift-table") |> render()
    assert table =~ ~s(class="num col-subject")
    assert table =~ "col-subject"

    app_css = File.read!("priv/static/app.css")
    rule = Regex.run(~r/\.col-subject \{[^}]*\}/s, app_css) |> hd()
    assert rule =~ "position: sticky"
    assert rule =~ "right: 0"
    assert rule =~ "background"
  end

  # User story (issue #719, D3):
  # As the portfolio owner reading the drift table,
  # I want findings rendered as data notes above the table, not as pills
  # inside data cells,
  # so that a finding reads as a finding (UX-DR17) and the "Σ-Konflikt"
  # jargon dies with the pill.
  #
  # Acceptance criteria:
  # - A stale position target renders an attention-severity note naming the
  #   category; the category-cell pill is gone.
  # - An over-100 % plan renders an attention-severity note stating the sum.
  # - No surface says "Σ conflict" any more.
  test "stale targets and over-100% plans render as data notes, not pills", %{conn: conn} do
    world = seed_world()

    {:ok, edge} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Edge",
        color: "#dc2626"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{
          "category_id" => world.core.id,
          "security_id" => world.security.id,
          "target_weight" => "0.5"
        }
      ])

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        world.security.id,
        world.classification.id,
        edge.id
      )

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    refute has_element?(view, ~s([data-role="category-target-badge"]))
    refute html =~ "Σ conflict"

    note = view |> element(~s([data-role="stale-target-note"])) |> render()
    assert note =~ "Core"
    assert note =~ "data-note--attention"

    # An over-100 % plan: explicit category weights summing to 130 %.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "target_weight" => "0.7"},
        %{"category_id" => edge.id, "target_weight" => "0.6"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    overshoot = view |> element(~s([data-role="plan-overshoot-note"])) |> render()
    assert overshoot =~ "more than 100"
    assert overshoot =~ "data-note--attention"
  end

  test "hides a position only when its SOLL is zero and it is not held", %{conn: conn} do
    world = seed_world()

    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        moon.id,
        world.classification.id,
        world.core.id
      )

    # SOLL 0 and zero holdings: the owner's hide rule drops the row.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    drift_table = view |> element(".drift-table") |> render()
    # The held position still renders; the zero-SOLL unheld one does not.
    assert drift_table =~ "World ETF"
    refute drift_table =~ "Moon ETF"
  end

  # User story (#481 slice 2a fix round — UAT):
  # As the portfolio owner reading the drift table,
  # I want the affected position row itself to say when its SOLL row is stale,
  # so that I can spot the row to re-file without hunting through category
  # badges.
  #
  # Acceptance criteria:
  # - A position row whose SOLL row is stale (its security was reassigned)
  #   carries a "stale target" chip on the row itself.
  test "marks the position row itself when its SOLL row is stale", %{conn: conn} do
    world = seed_world()

    {:ok, edge} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Edge",
        color: "#dc2626"
      })

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{
          "category_id" => world.core.id,
          "security_id" => world.security.id,
          "target_weight" => "0.5"
        }
      ])

    # Reassigning the security to Edge leaves the SOLL row stale under Core.
    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        world.security.id,
        world.classification.id,
        edge.id
      )

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Two category rows render (Core keeps the stale target, Edge the value):
    # expand everything at once.
    view
    |> element(~s([data-role="toggle-all-categories"]))
    |> render_click()

    # The row itself carries the stale chip, not only the category badge.
    row = view |> element(~s(tr[data-role="allocation-position"]), "World ETF") |> render()
    assert row =~ ~s(data-role="stale-target")
    assert row =~ "stale target"
  end

  # User story (#481 slice 2a fix round — UAT):
  # As the portfolio owner planning a position that has no quote yet,
  # I want the row to explain WHY there is no unit hint,
  # so that a blank hint cell reads as "add a price", not as a bug.
  #
  # Acceptance criteria:
  # - A SOLL-only row without any stored quote carries a "no quote" marker
  #   with the explanation as its tooltip.
  # - A SOLL-only row WITH a quote states the quote date its hint is priced at.
  test "explains a missing quote and states the hint's quote date", %{conn: conn} do
    world = seed_world()

    quoteless = WorldFixtures.create_security!(name: "Quoteless Co", ticker: "QLES")
    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")
    WorldFixtures.put_quote!(moon, ~D[2026-07-18], "50")

    for security <- [quoteless, moon] do
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          world.classification.id,
          world.core.id
        )
    end

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{
          "category_id" => world.core.id,
          "security_id" => quoteless.id,
          "target_weight" => "0.1"
        },
        %{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0.2"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    # No quote: the marker renders with the actionable explanation.
    quoteless_row =
      view |> element(~s(tr[data-role="allocation-position"]), "Quoteless Co") |> render()

    assert quoteless_row =~ ~s(data-role="no-quote")
    assert quoteless_row =~ "no quote"
    assert quoteless_row =~ "add a price to get a unit hint"

    # With a quote: the buy hint names the quote date it is priced at.
    moon_row = view |> element(~s(tr[data-role="allocation-position"]), "Moon ETF") |> render()
    assert moon_row =~ "at quote from 2026-07-18"
  end

  # User story (Sprint 19 PR γ U3, the sweep):
  # As a German-speaking owner planning a position I do not hold yet,
  # I want the hint's tooltip to name its quote's day as DD.MM.YYYY,
  # so that the one date the row carries reads the way the page's do.
  #
  # Acceptance criteria:
  # - The unit hint's title reads "zum Kurs vom 18.07.2026".
  test "the hint's quote date reads German in its title", %{conn: conn} do
    world = seed_world()
    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")
    WorldFixtures.put_quote!(moon, ~D[2026-07-18], "50")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        moon.id,
        world.classification.id,
        world.core.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0.2"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&locale=de")
    render_async(view)

    view
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    moon_row = view |> element(~s(tr[data-role="allocation-position"]), "Moon ETF") |> render()

    assert moon_row
           |> Floki.parse_fragment!()
           |> Floki.find(~s([data-role="rebalance-hint"]))
           |> Floki.attribute("title") == ["zum Kurs vom 18.07.2026"]
  end

  # User story (#481 slice 2a fix round — UAT; rewritten in Sprint 37 A1,
  # ADR-0040's amendment of 2026-12-05, points 2 and 3):
  # As the portfolio owner steering positions deep in a category tree,
  # I want the Σ header to read the plan's sum when the top level carries no
  # own weight, and the parent-row hint to stay coherent,
  # so that an 80% position plan reads "Σ target top level: 80.0%", the sum
  # the plan editor shows, and not 0.0% with an explanation beside it.
  #
  # Acceptance criteria:
  # - With no root weight but deeper effective targets, the header reads the
  #   rolled-up sum, 80.0%, and says the drift is measured within it; the
  #   line "targets deeper in the tree" is gone.
  # - The header's figure is the allocation read's top_level_target_sum.
  # - A parent without an own weight hints "subcategories Σ 80.0% (no own
  #   weight)" instead of "subcategories: 80.0% of 80.0%", and carries the
  #   children's sum as its target.
  test "the Σ header reads a plan that lives deeper in the tree, and the parent hint names no own weight",
       %{conn: conn} do
    %{portfolio: portfolio} =
      world = WorldFixtures.base_world(name: "Deep Depot", cash_name: "Giro", depot_name: "Depot")

    security = WorldFixtures.create_security!(name: "Deep ETF", ticker: "DEEP")
    WorldFixtures.deposit!(world, "1000", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(world, security, quantity: "10", price: "100")
    WorldFixtures.put_quote!(security, Date.utc_today(), "100")

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, parent} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Top"
      })

    {:ok, child} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Sub",
        parent_id: parent.id
      })

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        child.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => child.id, "security_id" => security.id, "target_weight" => "0.8"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # The header reads the plan's sum, the figure the allocation read serves.
    {:ok, allocation} = Portfolios.Allocation.for_portfolio(portfolio.id, classification.id)
    assert Decimal.equal?(allocation.top_level_target_sum, Decimal.new("0.8"))

    header = view |> element(~s([data-role="target-sum-top-level"])) |> render()

    header_text =
      header |> Floki.parse_fragment!() |> Floki.text() |> String.replace(~r/\s+/, " ")

    assert header_text =~
             "Σ target top level: #{PortfolixirWeb.Format.percent(allocation.top_level_target_sum)}%"

    assert header_text =~ "Σ target top level: 80.0%"
    refute header =~ "targets deeper in the tree"
    assert header =~ "drift against the allocated portion"

    # The parent row carries its child's sum as its target and names no own
    # weight to compare it with.
    assert html =~ "subcategories Σ"
    assert html =~ "(no own weight)"
    refute html =~ "of 0.0%"
    refute html =~ "of 80.0%"
  end

  # User story (#481 slice 2a fix round — correctness F3 + UAT copy):
  # As the portfolio owner reading a view-scoped allocation,
  # I want the not-held chip and the no-plan hint to name their scope honestly,
  # so that "not held" in a view never reads as "not held at all", and the
  # Gesamt scope never talks about "this view".
  #
  # Acceptance criteria:
  # - In an active view, the chip reads "not held in this view"; in the Gesamt
  #   scope it stays the plain "not held".
  # - In the Gesamt scope with no plan, the hint does not say "for this view".
  test "the not-held chip and no-plan hint are scope-aware", %{conn: conn} do
    world = viewer_world()

    moon = WorldFixtures.create_security!(name: "Moon ETF", ticker: "MOON")
    WorldFixtures.put_quote!(moon, Date.utc_today(), "50")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        moon.id,
        world.classification.id,
        world.core.id
      )

    # The same unheld SOLL row in the view's plan AND the Gesamt plan.
    for view_opt <- [world.scoped_view.id, nil] do
      {:ok, _} =
        Targets.set_targets(
          Actor.owner_ui(),
          world.portfolio.id,
          world.classification.id,
          [%{"category_id" => world.core.id, "security_id" => moon.id, "target_weight" => "0.2"}],
          view: view_opt
        )
    end

    # Active view: the chip names the scope.
    conn_view = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")

    {:ok, scoped, _html} =
      live(conn_view, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")

    render_async(scoped)

    scoped
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    chip = scoped |> element(~s([data-role="not-held"])) |> render()
    assert chip =~ "not held in this view"

    # Gesamt: the plain chip, no view talk.
    {:ok, gesamt, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(gesamt)

    gesamt
    |> element(~s(.drift-table [data-role="toggle-positions"]))
    |> render_click()

    chip = gesamt |> element(~s([data-role="not-held"])) |> render()
    assert chip =~ "not held"
    refute chip =~ "in this view"
  end

  test "the Gesamt no-plan hint does not talk about a view", %{conn: conn} do
    # A world with a classification but no plan at all, in the Gesamt scope.
    %{portfolio: _portfolio} =
      world =
      WorldFixtures.base_world(name: "Planless", cash_name: "Giro", depot_name: "Depot")

    security = WorldFixtures.create_security!(name: "World ETF", ticker: "WLD")
    WorldFixtures.deposit!(world, "1000", Date.add(Date.utc_today(), -10))
    WorldFixtures.buy!(world, security, quantity: "8", price: "100")
    WorldFixtures.put_quote!(security, Date.utc_today(), "110")

    {:ok, _classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    hint = view |> element(~s([data-role="no-plan-hint"])) |> render()
    assert hint =~ "No target plan yet"
    refute hint =~ "for this view"
    refute hint =~ "in this view"
  end

  # User story:
  # As a local portfolio maintainer steering a named view,
  # I want the SOLL/Target/Drift columns and the Σ check to reflect that
  # active view's plan for the active classification,
  # so that IST and SOLL move together with the view I am looking at.
  #
  # Acceptance criteria:
  # - With a plan for (active view, classification), the drift table shows the
  #   Target and Drift columns and the "Σ target top level" check.
  # - The shown target is the active view's plan target, not another view's.
  test "shows the active view's SOLL plan target and drift on the drift table",
       %{conn: conn} do
    world = viewer_world()

    # The Strategie view's plan steers Core to 50%.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        world.portfolio.id,
        world.classification.id,
        [%{category_id: world.core.id, target_weight: "0.5"}],
        view: world.scoped_view.id
      )

    # Completed to Sigma = 1.0 on the SAME plan (ADR-0040, #709): the cash target
    # belongs to the view's plan, so it is set with the same `view:` scope. This
    # test is about which plan steers, not about a short one.
    :ok =
      Targets.set_cash_target(
        Actor.owner_ui(),
        world.portfolio.id,
        Decimal.new("0.5"),
        view: world.scoped_view.id
      )

    conn = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    html = render_async(view)

    # The plan-present table carries the Target/Drift columns and the Σ check.
    assert html =~ ~s(data-role="target-sum-top-level")
    assert has_element?(view, ".drift-table")

    # Core's target is the Strategie view's 50%, not a dash and not Gesamt's.
    drift_table = view |> element(".drift-table") |> render()
    assert drift_table =~ "50.0"
    # Drift (actual - target, ADR-0023): 880 - 0.5 * 1080 = +340 (overweight).
    assert drift_table =~ "340.00"
    # No "no plan" hint when a plan exists.
    refute html =~ "No target plan for this view"
  end

  # User story:
  # As a local portfolio maintainer looking at a view that has no SOLL plan for
  # the active classification,
  # I want the allocation to stay IST-only with a clear hint and a deep-link
  # into the editor (pre-selecting the view + classification),
  # so that a missing plan is explained, not blank, and easy to create.
  #
  # Acceptance criteria:
  # - The drift table renders IST-only: no Target/Drift columns, no Σ check.
  # - A hint ("No target plan for this view") is shown.
  # - The hint deep-links to /classifications/<id>?view=<view_id>: the view
  #   switcher's parameter, the classification screen's one scope (#1091,
  #   pick J10 A).
  test "shows an IST-only table with a deep-link hint when the view has no plan",
       %{conn: conn} do
    world = viewer_world()

    # Gesamt carries a plan, but the Strategie view does NOT — the active view's
    # absence is what matters (no Gesamt leak).
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        world.portfolio.id,
        world.classification.id,
        [%{category_id: world.core.id, target_weight: "0.6"}],
        view: nil
      )

    conn = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    html = render_async(view)

    # IST-only: the Target/Drift Σ check is absent, the actual share is still shown.
    refute has_element?(view, ~s([data-role="target-sum-top-level"]))
    assert html =~ "81.5"

    # The no-plan hint explains the empty SOLL side and links into the editor with
    # the view + classification pre-selected.
    hint = view |> element(~s([data-role="no-plan-hint"])) |> render()
    assert hint =~ "No target plan for this view"

    href = "/classifications/#{world.classification.id}?view=#{world.scoped_view.id}"
    assert has_element?(view, ~s([data-role="no-plan-hint"] a[href="#{href}"]))
  end

  # User story:
  # As a local portfolio maintainer with several views,
  # I want switching the view switcher to swap IST and SOLL together,
  # so that I never see a 200% / ghost-row mix of two plans.
  #
  # Acceptance criteria:
  # - View A (plan) shows its target; navigating to view B (no plan) drops to
  #   IST-only, and back to A restores the target — IST and SOLL move together.
  test "switching the active view swaps IST and SOLL together (no ghost rows)",
       %{conn: conn} do
    world = viewer_world()

    {:ok, other} = Buckets.create_view(Actor.owner_ui(), %{name: "Crypto"})

    # Strategie view: Core 50%. Crypto view: no plan at all.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        world.portfolio.id,
        world.classification.id,
        [%{category_id: world.core.id, target_weight: "0.5"}],
        view: world.scoped_view.id
      )

    # Under Strategie the SOLL is shown.
    conn = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    {:ok, view_a, _html} = live(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    html_a = render_async(view_a)
    assert html_a =~ ~s(data-role="target-sum-top-level")
    assert view_a |> element(".drift-table") |> render() =~ "50.0"

    # Switching to Crypto (no plan) drops to IST-only — SOLL moves with IST.
    conn = get(conn, "/portfolio?tab=allocation&view=#{other.id}")
    {:ok, view_b, _html} = live(conn, "/portfolio?tab=allocation&view=#{other.id}")
    html_b = render_async(view_b)
    refute has_element?(view_b, ~s([data-role="target-sum-top-level"]))
    assert html_b =~ "No target plan for this view"
  end

  # User story:
  # As a local portfolio maintainer steering a cash quote inside a view,
  # I want the Cash row to read that view's plan cash target,
  # so that the cash drift follows the active view's plan, not a global value.
  #
  # Acceptance criteria:
  # - With the active view's plan carrying a cash target, the cash row shows it.
  test "the cash row reads the active view's plan cash target", %{conn: conn} do
    world = viewer_world()

    # The Strategie plan steers Core 50% and cash 10%.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        world.portfolio.id,
        world.classification.id,
        [%{category_id: world.core.id, target_weight: "0.5"}],
        view: world.scoped_view.id
      )

    :ok =
      Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, "0.1",
        view: world.scoped_view.id
      )

    conn = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}")
    html = render_async(view)

    cash_row = view |> element(~s([data-role="allocation-cash"])) |> render()
    # The Strategie view's 10% cash target renders (not a dash, not Gesamt's).
    assert cash_row =~ "10.0"
    assert cash_row =~ "EUR"
    refute html =~ "No target plan for this view"
  end

  # User story (#468, optional chip marker):
  # As a local portfolio maintainer scanning the view switcher,
  # I want a subtle marker on the chips of views that already have a SOLL plan
  # for the active classification,
  # so that I can tell at a glance which views are steered and which are IST-only.
  #
  # Acceptance criteria:
  # - A view with a plan for the active classification carries data-has-plan on
  #   its chip; a view without one does not.
  test "marks view-switcher chips that have a plan for the active classification",
       %{conn: conn} do
    world = viewer_world()

    {:ok, unplanned} = Buckets.create_view(Actor.owner_ui(), %{name: "Crypto"})

    # Only the Strategie view has a plan for this classification.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        world.portfolio.id,
        world.classification.id,
        [%{category_id: world.core.id, target_weight: "0.5"}],
        view: world.scoped_view.id
      )

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    # The planned view's chip is marked; the unplanned view's chip is not.
    assert has_element?(view, "#view-switch-#{world.scoped_view.id}[data-has-plan]")
    refute has_element?(view, "#view-switch-#{unplanned.id}[data-has-plan]")
  end

  # User story (#468, German copy):
  # As a German-speaking maintainer on a view with no plan,
  # I want the no-plan hint in German,
  # so the bridge into the editor reads in my language.
  #
  # Acceptance criteria:
  # - With locale=de the no-plan hint reads "Kein Soll-Plan für diese
  #   Ansicht": the view switcher's word, which the plan editor it links to
  #   speaks too since #1091 (pick J10 A).
  test "renders the no-plan hint in German", %{conn: conn} do
    world = viewer_world()

    conn = get(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}&locale=de")

    {:ok, view, _html} =
      live(conn, "/portfolio?tab=allocation&view=#{world.scoped_view.id}&locale=de")

    html = render_async(view)

    assert html =~ "Kein Soll-Plan für diese Ansicht"
    assert html =~ "Plan für diese Ansicht anlegen"
  end

  # User story:
  # As a user whose holdings are not assigned to a custom classification's
  # categories, I want the allocation to point me to where I assign them (#499),
  # so the large "Unassigned" share is actionable, not a dead end.
  test "allocation hints to assign unassigned holdings on a custom classification (#499)",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Depot", cash_name: "Giro", depot_name: "Depot")
    security = WorldFixtures.create_security!(name: "World ETF", ticker: "WLD")
    today = Date.utc_today()
    start = Date.add(today, -5)
    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "8", price: "100", date: start)
    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "110"}])

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, _core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    # security intentionally NOT assigned -> unassigned in this classification

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => to_string(classification.id)})

    render_async(view)

    assert has_element?(view, "[data-role='unassigned-hint']")

    assert has_element?(
             view,
             "[data-role='unassigned-hint'] a[href='/classifications/#{classification.id}']"
           )
  end

  # User story:
  # As a user reading the allocation, I want the not-in-a-category bucket to use
  # one name across the donut and the table (#500), so the same thing isn't
  # called both "Unsorted" and "Unassigned" on one screen.
  test "allocation labels the not-in-a-category bucket 'Unassigned' consistently (#500)",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Depot", cash_name: "Giro", depot_name: "Depot")
    security = WorldFixtures.create_security!(name: "World ETF", ticker: "WLD")
    today = Date.utc_today()
    start = Date.add(today, -5)
    WorldFixtures.deposit!(world, "1000", start)
    WorldFixtures.buy!(world, security, quantity: "8", price: "100", date: start)
    WorldFixtures.put_quotes!(security, [{start, "100"}, {today, "110"}])

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    # no category assignment -> the holding is the unassigned remainder

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => to_string(classification.id)})

    render_async(view)
    allocation = view |> element("#portfolio-allocation") |> render()

    # Both the donut data and the table row use "Unassigned"; "Unsorted" is gone.
    assert allocation =~ "Unassigned"
    refute allocation =~ "Unsorted"
  end

  # User story (Steve UAT, reconsolidation):
  # As a maintainer whose categories have no chosen colours,
  # I want the sunburst, legend and drift table to assign distinct palette
  # colours automatically,
  # so that the allocation stays readable instead of rendering every
  # category in the same fallback grey.
  test "colourless categories get distinct palette colours", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Palette Depot")

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    sec_a = WorldFixtures.create_security!(name: "Aaa Co", ticker: "AAA")
    sec_b = WorldFixtures.create_security!(name: "Bbb Co", ticker: "BBB")

    for {name, security} <- [{"First", sec_a}, {"Second", sec_b}] do
      {:ok, category} =
        Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
          classification_id: classification.id,
          name: name
        })

      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          classification.id,
          category.id
        )
    end

    WorldFixtures.deposit!(world, "300", ~D[2026-01-01])
    WorldFixtures.buy!(world, sec_a, quantity: "1", price: "100", date: ~D[2026-01-02])
    WorldFixtures.buy!(world, sec_b, quantity: "1", price: "200", date: ~D[2026-01-02])
    WorldFixtures.put_quote!(sec_a, Date.utc_today(), "100")
    WorldFixtures.put_quote!(sec_b, Date.utc_today(), "200")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    html = render_async(view)

    # No category renders in the fallback grey, and the two categories get
    # two different colours.
    refute html =~ "#6b7280"

    fills =
      ~r/fill="(#[0-9a-fA-F]{6})"/
      |> Regex.scan(html)
      |> Enum.map(fn [_, color] -> color end)
      |> Enum.uniq()

    assert length(fills) >= 2
  end

  # User story (owner request, reconsolidation follow-up + UAT fix round):
  # As a local portfolio maintainer reading the allocation tree,
  # I want every category row to expand/collapse its direct children —
  # subcategories and positions alike — plus ONE expand/collapse-all toggle
  # directly above the drift table,
  # so that the first look is the top-level bird's view and I can drill down
  # to any single position without scrolling through the whole tree.
  #
  # Acceptance criteria:
  # - By default only top-level categories are visible (collapsed).
  # - A row's chevron reveals its direct children (subcategory rows and/or
  #   its own positions); collapsing an ancestor hides the whole subtree.
  # - A single toggle button reads "Expand all" while anything is collapsed;
  #   clicking it reveals every level down to the positions and flips the
  #   label to "Collapse all"; clicking again returns to the top-level view.
  test "allocation tree collapses to top level and expands down to positions",
       %{conn: conn} do
    world = seed_world()

    # Give Core a subcategory with its own security.
    {:ok, sub} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Subcore",
        parent_id: world.core.id
      })

    sub_security = WorldFixtures.create_security!(name: "Sub ETF", ticker: "SUB")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        sub_security.id,
        world.classification.id,
        sub.id
      )

    WorldFixtures.buy!(world, sub_security, quantity: "2", price: "50", date: ~D[2026-01-02])
    WorldFixtures.put_quote!(sub_security, Date.utc_today(), "50")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    drift_table = fn -> view |> element(".drift-table") |> render() end

    # Default: the top-level category is visible, its subcategory and
    # positions are not.
    assert drift_table.() =~ "Core"
    refute drift_table.() =~ "Subcore"
    refute has_element?(view, ~s([data-role="allocation-position"]))

    # Expanding Core reveals its direct children: the subcategory row and
    # Core's own positions.
    view
    |> element(
      ~s(.drift-table [data-role="toggle-positions"][phx-value-category-id="#{world.core.id}"])
    )
    |> render_click()

    assert drift_table.() =~ "Subcore"
    assert drift_table.() =~ "World ETF"

    # The subcategory's own position stays hidden until Subcore expands too.
    refute drift_table.() =~ "Sub ETF"

    # One toggle above the table: it reads "Expand all" while collapsed,
    # expands every level down to the positions, then flips its label.
    toggle = fn -> view |> element(~s([data-role="toggle-all-categories"])) end
    assert toggle.() |> render() =~ "Expand all"

    toggle.() |> render_click()
    assert drift_table.() =~ "Sub ETF"
    assert toggle.() |> render() =~ "Collapse all"

    # Clicking again: back to the top-level bird's view, label flips back.
    toggle.() |> render_click()
    refute drift_table.() =~ "Subcore"
    refute has_element?(view, ~s([data-role="allocation-position"]))
    assert toggle.() |> render() =~ "Expand all"

    # The two separate header buttons are gone.
    refute has_element?(view, ~s([data-role="expand-all-categories"]))
    refute has_element?(view, ~s([data-role="collapse-all-categories"]))
  end

  # User story (UAT fix round):
  # As a local portfolio maintainer with unassigned holdings,
  # I want the "Unassigned" tree row to expand like a category row,
  # so that I can see WHICH securities are unassigned without leaving the
  # allocation view.
  #
  # Acceptance criteria:
  # - The Unassigned row carries a chevron toggle; expanding it lists the
  #   unassigned positions with name, market value and actual weight
  #   (target/drift stay em-dashes).
  # - The assign-hint link stays in place.
  test "the Unassigned tree row expands into its positions", %{conn: conn} do
    world = seed_world()

    # A holding that is NOT assigned in the active classification.
    loose_security = WorldFixtures.create_security!(name: "Loose ETF", ticker: "LSE")
    WorldFixtures.buy!(world, loose_security, quantity: "2", price: "50", date: ~D[2026-01-02])
    WorldFixtures.put_quote!(loose_security, Date.utc_today(), "50")

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Collapsed: the unassigned security's name is not listed.
    refute view |> element(".drift-table") |> render() =~ "Loose ETF"

    view
    |> element(
      ~s(.drift-table [data-role="toggle-positions"][phx-value-category-id="unassigned"])
    )
    |> render_click()

    drift_table = view |> element(".drift-table") |> render()
    assert drift_table =~ "Loose ETF"
    assert drift_table =~ "100.00"

    # The assign-hint link stays.
    assert has_element?(view, ~s([data-role="unassigned-hint"] a))
  end

  # User story (UAT fix round):
  # As a local portfolio maintainer drilling into the allocation tree,
  # I want the whole category-name cell to toggle the row (not only the tiny
  # chevron),
  # so that expanding a category doesn't demand pixel-precise clicking.
  #
  # Acceptance criteria:
  # - Clicking the category name cell of a row with a subtree expands it;
  #   clicking again collapses it.
  test "clicking the category name cell toggles the row's positions", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    refute has_element?(view, ~s([data-role="allocation-position"]))

    view
    |> element(~s(.drift-table td[phx-click="toggle_category_positions"]))
    |> render_click()

    assert has_element?(view, ~s([data-role="allocation-position"]))

    view
    |> element(~s(.drift-table td[phx-click="toggle_category_positions"]))
    |> render_click()

    refute has_element?(view, ~s([data-role="allocation-position"]))
  end

  # User story (owner request, reconsolidation follow-up + UAT fix round):
  # As a local portfolio maintainer rebalancing,
  # I want a flat positions view of the allocation, sorted by SIGNED drift,
  # so that the most-overweight positions sit on top, the most-underweight at
  # the bottom, and the list never interleaves buys and sells.
  #
  # Acceptance criteria:
  # - A "Tree | Positions" switch on the Allocation & targets tab.
  # - The positions mode lists one row per security with its category as
  #   context, plus the cash row, sorted by signed drift descending
  #   (overweight first, underweight last; no sign interleaving).
  # - Column headers re-sort (e.g. by value, and by category label
  #   case-insensitively with unassigned rows last).
  test "the flat positions view ranks by signed drift and re-sorts on demand",
       %{conn: conn} do
    world = seed_world()

    # A second, small position in a second category with a small NEGATIVE
    # drift, and a third (lowercase-named) category with an even smaller
    # POSITIVE drift — signed ordering must group the positive above the
    # negative, where absolute ordering would interleave them.
    {:ok, minor} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "Minor"
      })

    minor_security = WorldFixtures.create_security!(name: "Minor ETF", ticker: "MIN")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        minor_security.id,
        world.classification.id,
        minor.id
      )

    WorldFixtures.buy!(world, minor_security, quantity: "1", price: "100", date: ~D[2026-01-02])
    WorldFixtures.put_quote!(minor_security, Date.utc_today(), "100")

    {:ok, aggressive} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: world.classification.id,
        name: "aggressive"
      })

    small_security = WorldFixtures.create_security!(name: "Small ETF", ticker: "SML")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        small_security.id,
        world.classification.id,
        aggressive.id
      )

    WorldFixtures.buy!(world, small_security, quantity: "1", price: "50", date: Date.utc_today())
    WorldFixtures.put_quote!(small_security, Date.utc_today(), "50")

    # Basis 1080 (880 World + 100 Minor + 50 Small + 50 cash):
    # Core   drift = 880 − 0.60 × 1080 = +232.00 (overweight)
    # Minor  drift = 100 − 0.10 × 1080 =   −8.00 (underweight)
    # Small  drift =  50 − 0.04 × 1080 =   +6.80 (overweight, |drift| < 8)
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, world.classification.id, [
        %{"category_id" => world.core.id, "target_weight" => "0.6"},
        %{"category_id" => minor.id, "target_weight" => "0.1"},
        %{"category_id" => aggressive.id, "target_weight" => "0.04"}
      ])

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Switch to the flat positions view.
    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    flat = view |> element(~s([data-role="flat-positions"])) |> render()

    # One row per security with its category as context, plus cash.
    assert flat =~ "World ETF"
    assert flat =~ "Minor ETF"
    assert flat =~ "Small ETF"
    assert flat =~ "Core"
    assert flat =~ "Minor"
    assert flat =~ ~s(data-role="flat-cash")

    # Default order: signed drift descending — every overweight position
    # (+232, +6.8) above every underweight one (−8). Absolute ordering
    # would wrongly slot −8 above +6.8.
    world_at = :binary.match(flat, "World ETF") |> elem(0)
    small_at = :binary.match(flat, "Small ETF") |> elem(0)
    minor_at = :binary.match(flat, "Minor ETF") |> elem(0)
    assert world_at < small_at
    assert small_at < minor_at

    # Re-sorting by value ascending puts the small position first.
    view |> element(~s([data-role="flat-sort-value"])) |> render_click()
    view |> element(~s([data-role="flat-sort-value"])) |> render_click()

    resorted = view |> element(~s([data-role="flat-positions"])) |> render()
    world_at = :binary.match(resorted, "World ETF") |> elem(0)
    minor_at = :binary.match(resorted, "Minor ETF") |> elem(0)
    assert minor_at < world_at

    # Sorting by category orders the labels case-insensitively ascending
    # ("aggressive" < "Core" < "Minor" — a case-sensitive sort would put the
    # lowercase name last); the category-less cash row sinks to the end.
    view |> element(~s([data-role="flat-sort-category"])) |> render_click()

    by_category = view |> element(~s([data-role="flat-positions"])) |> render()
    small_at = :binary.match(by_category, "Small ETF") |> elem(0)
    world_at = :binary.match(by_category, "World ETF") |> elem(0)
    minor_at = :binary.match(by_category, "Minor ETF") |> elem(0)
    cash_at = :binary.match(by_category, ~s(data-role="flat-cash")) |> elem(0)
    assert small_at < world_at
    assert world_at < minor_at
    assert minor_at < cash_at

    # Back to the tree.
    view |> element(~s([data-role="allocation-mode-tree"])) |> render_click()
    assert has_element?(view, ".drift-table")
  end

  # -- Allocation view state survives a LiveView reconnect ---------------------

  # User story:
  # As a local portfolio maintainer checking my allocation on mobile Safari,
  # I want the selected classification tree and the tree/positions mode to ride
  # in the URL,
  # so that when Safari backgrounds the tab and the LiveView socket reconnects —
  # remounting at the current URL — my Allocation view comes back exactly as I
  # left it instead of snapping back to the default tree and Tree mode.
  #
  # Acceptance criteria:
  # - Selecting a non-default classification and switching to Positions patches
  #   the URL to carry ?classification=<id> and ?alloc=positions (with
  #   ?tab=allocation).
  # - A fresh mount at that patched URL (the reconnect equivalent) comes up on
  #   the SAME classification and in Positions mode, not the mount defaults.
  test "persists the classification and allocation mode across a reconnect",
       %{conn: conn} do
    world = seed_world()

    {:ok, other_classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Alternative"})

    # A category name unique to the Alternative tree, with the security
    # assigned to it: the reconnect assertion below checks the loaded
    # allocation DATA belongs to the chosen tree, not just the selector
    # attribute (adversarial-review hardening).
    {:ok, alt_bucket} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: other_classification.id,
        name: "Alt Satellites",
        color: "#0d9488"
      })

    {:ok, _} =
      Classifications.assign_security(
        Actor.owner_ui(),
        world.security.id,
        other_classification.id,
        alt_bucket.id
      )

    # "Strategy" (the first custom tree) is the default, so "Alternative" is a
    # genuinely non-default choice.
    assert Classifications.default_classification().id == world.classification.id
    refute other_classification.id == world.classification.id

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Pick the non-default classification: the choice round-trips through the URL.
    view
    |> form("#portfolio-allocation form", %{
      "classification_id" => to_string(other_classification.id)
    })
    |> render_change()

    assert_patched(
      view,
      "/portfolio?tab=allocation&classification=#{other_classification.id}&alloc=tree"
    )

    render_async(view)

    # Switch to the flat positions mode: it round-trips too.
    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    reconnect_path =
      "/portfolio?tab=allocation&classification=#{other_classification.id}&alloc=positions"

    assert_patched(view, reconnect_path)

    # Simulate the mobile-Safari reconnect: a brand-new mount at the patched URL.
    {:ok, reconnected, _html} = live(conn, reconnect_path)
    reconnected_html = render_async(reconnected)

    # The loaded allocation DATA belongs to the Alternative tree: its unique
    # category name shows in the flat positions worklist.
    assert reconnected_html =~ "Alt Satellites"

    # The classification select comes up on "Alternative", not the default tree.
    assert has_element?(
             reconnected,
             ~s(#allocation-classification option[value="#{other_classification.id}"][selected])
           )

    refute has_element?(
             reconnected,
             ~s(#allocation-classification option[value="#{world.classification.id}"][selected])
           )

    # And the flat positions view is showing, not the tree/sunburst.
    assert has_element?(reconnected, ~s([data-role="allocation-mode-flat"][aria-pressed="true"]))
    assert has_element?(reconnected, ~s([data-role="flat-positions"]))
    refute has_element?(reconnected, "#allocation-sunburst")
  end

  # User story:
  # As a maintainer whose URL names a classification tree that was since deleted,
  # I want the allocation to open on the default tree instead of crashing,
  # so a stale reconnect URL degrades gracefully.
  #
  # Acceptance criteria:
  # - ?classification=<unknown id> falls back to the default tree, no crash.
  test "falls back to the default classification when the URL names an unknown tree",
       %{conn: conn} do
    world = seed_world()
    missing_id = world.classification.id + 99_999

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&classification=#{missing_id}")
    render_async(view)

    assert has_element?(
             view,
             ~s(#allocation-classification option[value="#{world.classification.id}"][selected])
           )
  end

  # User story:
  # As a maintainer arriving with a garbled ?alloc= value,
  # I want the allocation to open in the default Tree mode,
  # so an invalid URL never leaves the page in an unknown mode.
  #
  # Acceptance criteria:
  # - An invalid ?alloc= value falls back to Tree mode (never String.to_atom on
  #   raw input).
  test "falls back to tree mode when the URL alloc value is invalid", %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation&alloc=bogus")
    render_async(view)

    assert has_element?(view, ~s([data-role="allocation-mode-tree"][aria-pressed="true"]))
    assert has_element?(view, "#allocation-sunburst")
    refute has_element?(view, ~s([data-role="flat-positions"]))
  end

  # User story:
  # As a maintainer on a scoped view in the positions mode,
  # I want the allocation tab and my active view to resolve alongside the new
  # persistence params,
  # so the reconnect fix does not regress the existing ?tab= and ?view= state.
  #
  # Acceptance criteria:
  # - ?tab=allocation, an active ?view=, ?classification= and ?alloc=positions
  #   resolve together.
  # - The view-switcher hrefs carry the tab, classification and alloc params so a
  #   view switch keeps them.
  test "keeps the tab and active view alongside the persisted allocation params",
       %{conn: conn} do
    world = viewer_world()

    path =
      "/portfolio?tab=allocation&view=#{world.scoped_view.id}" <>
        "&classification=#{world.classification.id}&alloc=positions"

    conn = get(conn, path)
    {:ok, view, _html} = live(conn, path)
    render_async(view)

    # The active view resolved and the positions mode applied.
    assert has_element?(view, ~s([data-role="active-view"]))
    assert has_element?(view, ~s([data-role="allocation-mode-flat"][aria-pressed="true"]))
    assert has_element?(view, ~s([data-role="flat-positions"]))

    # The view-switcher chips carry every relevant param, so switching the view
    # does not drop the tab, classification, or mode.
    assert has_element?(view, ~s(#view-switch-total[href*="tab=allocation"]))
    assert has_element?(view, ~s(#view-switch-total[href*="alloc=positions"]))

    assert has_element?(
             view,
             ~s(#view-switch-total[href*="classification=#{world.classification.id}"])
           )
  end

  # -- Async and URL hardening (adversarial review follow-up) ------------------

  # User story:
  # As a maintainer who switches the classification tree while the page is
  # still loading,
  # I want a stale mount-era :overview result to leave the newer tree's
  # allocation alone,
  # so the page never shows the default tree's allocation while the URL and
  # selector say the tree I picked.
  #
  # Acceptance criteria:
  # - An :overview result computed for another classification updates the
  #   valuation (classification-independent) but NOT the allocation.
  # - An :overview result computed for the current classification updates both.
  test "a stale :overview result does not overwrite a newer tree's allocation" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        classification_id: 2,
        allocation: :allocation_for_tree_2,
        valuation: nil
      }
    }

    valuation = %{total_with_cash: Decimal.new("1")}
    stale_allocation = %{categories: []}

    {:noreply, updated} =
      PortfolixirWeb.PortfolioLive.handle_async(
        :overview,
        {:ok, {valuation, 1, stale_allocation, nil, [], [], %{cash: %{}, depot: %{}}}},
        socket
      )

    # The classification-independent valuation lands; the stale allocation is
    # dropped in favour of tree 2's (already loaded or still in flight).
    assert updated.assigns.valuation == valuation
    assert updated.assigns.allocation == :allocation_for_tree_2
  end

  test "a matching :overview result assigns valuation and allocation" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        classification_id: 1,
        allocation: nil,
        valuation: nil
      }
    }

    valuation = %{total_with_cash: Decimal.new("1")}

    {:noreply, updated} =
      PortfolixirWeb.PortfolioLive.handle_async(
        :overview,
        {:ok, {valuation, 1, %{categories: []}, nil, [], [], %{cash: %{}, depot: %{}}}},
        socket
      )

    assert updated.assigns.valuation == valuation
    assert %{categories: []} = updated.assigns.allocation
  end

  # User story:
  # As a maintainer who deleted a classification tree in another tab,
  # I want selecting that tree here to degrade to the default tree with a
  # small notice,
  # so a cross-tab deletion never crashes the async read or shows the generic
  # error toast.
  #
  # Acceptance criteria:
  # - The allocation read's {:error, :not_found} degrades: the tree list is
  #   refreshed, the selection falls back to the default tree, and the
  #   allocation reloads.
  # - A notice explains the fallback; no generic "Couldn't load" toast shows.
  test "selecting a tree deleted in another tab degrades to the default with a notice",
       %{conn: conn} do
    world = seed_world()

    {:ok, doomed} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Doomed"})

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Deleted "in another tab": this LiveView's classification list still
    # offers the tree.
    {:ok, _} = Classifications.delete_classification(Actor.owner_ui(), doomed)

    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => to_string(doomed.id)})

    render_async(view)
    html = render_async(view)

    assert has_element?(view, ~s([data-role="classification-gone-notice"]))

    # Degraded to the default tree; the deleted tree is no longer offered.
    assert has_element?(
             view,
             ~s(#allocation-classification option[value="#{world.classification.id}"][selected])
           )

    refute has_element?(view, ~s(#allocation-classification option[value="#{doomed.id}"]))

    # The allocation reloaded for the default tree; no generic error toast.
    assert html =~ "Core"
    refute html =~ "Couldn&#39;t load the wealth figures."
  end

  # User story:
  # As a maintainer whose selector event carries an id that is not a loaded
  # tree,
  # I want the event to be a no-op,
  # so the address bar can never end up on ?classification=<unknown> while the
  # page shows the default tree.
  #
  # Acceptance criteria:
  # - An unknown classification id produces no patch (validated BEFORE
  #   push_patch); the next valid selection produces the first patch.
  test "an unknown classification id in the selector never patches the URL",
       %{conn: conn} do
    seed_world()

    {:ok, other} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Alternative"})

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => "999999"})

    # No patch happened for the unknown id (validated before push_patch).
    assert_raise ArgumentError, ~r/but got none/, fn -> assert_patch(view, 50) end

    # Positive control: a valid selection still patches.
    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => to_string(other.id)})

    assert_patched(view, "/portfolio?tab=allocation&classification=#{other.id}&alloc=tree")
  end

  # User story:
  # As a maintainer clicking the already-active tree or mode button,
  # I want the click to be a no-op,
  # so re-selecting the current state does not pile up duplicate history
  # entries.
  #
  # Acceptance criteria:
  # - Re-selecting the active classification patches nothing.
  # - Clicking the active mode button patches nothing.
  # - The next real change is the first patch observed.
  test "re-selecting the active tree or mode adds no history entry", %{conn: conn} do
    world = seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # Re-select the already-active default tree: no patch.
    view
    |> element("form[phx-change='select_classification']")
    |> render_change(%{"classification_id" => to_string(world.classification.id)})

    assert_raise ArgumentError, ~r/but got none/, fn -> assert_patch(view, 50) end

    # Click the already-active Tree mode: no patch either.
    view |> element(~s([data-role="allocation-mode-tree"])) |> render_click()

    assert_raise ArgumentError, ~r/but got none/, fn -> assert_patch(view, 50) end

    # Positive control: the real mode switch still patches.
    view |> element(~s([data-role="allocation-mode-flat"])) |> render_click()

    assert_patched(
      view,
      "/portfolio?tab=allocation&classification=#{world.classification.id}&alloc=positions"
    )
  end

  # User story:
  # As a maintainer opening a stale URL whose params fell back to defaults,
  # I want the URL rewritten once (replacing the history entry) to the
  # canonical state,
  # so the address bar and the page never disagree after a stale reconnect.
  #
  # Acceptance criteria:
  # - Present-but-invalid ?classification=/?alloc= params trigger exactly one
  #   replace patch to the canonical path.
  # - The canonical params round-trip cleanly (no patch loop).
  test "canonicalizes a stale URL once with a replace patch", %{conn: conn} do
    world = seed_world()
    missing_id = world.classification.id + 99_999

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    # A stale URL arrives over the live socket (back/forward navigation to a
    # since-deleted tree, plus a garbled mode value).
    stale_path = "/portfolio?tab=allocation&classification=#{missing_id}&alloc=bogus"
    render_patch(view, stale_path)

    # render_patch echoes the browser-side URL change first; the server's
    # canonicalizing replace patch follows.
    assert assert_patch(view, 100) == stale_path

    assert_patched(
      view,
      "/portfolio?tab=allocation&classification=#{world.classification.id}&alloc=tree"
    )

    render_async(view)

    # Exactly once: the canonical params produce no further patch.
    assert_raise ArgumentError, ~r/but got none/, fn -> assert_patch(view, 100) end

    assert has_element?(
             view,
             ~s(#allocation-classification option[value="#{world.classification.id}"][selected])
           )
  end

  # User story:
  # As a maintainer whose websocket receives a forged allocation event payload,
  # I want the LiveView to ignore it,
  # so a malformed event degrades instead of crashing the process (parity with
  # the set_chart_mode fallback).
  #
  # Acceptance criteria:
  # - set_allocation_mode with an unknown mode or missing key is a no-op.
  # - select_classification with a missing key is a no-op.
  test "forged allocation events degrade instead of crashing the LiveView",
       %{conn: conn} do
    seed_world()

    {:ok, view, _html} = live(conn, "/portfolio?tab=allocation")
    render_async(view)

    render_click(view, "set_allocation_mode", %{"mode" => "evil"})
    render_click(view, "set_allocation_mode", %{})
    render_change(view, "select_classification", %{"unexpected" => "payload"})

    assert Process.alive?(view.pid)
    assert has_element?(view, "#portfolio-allocation")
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
