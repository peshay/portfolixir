defmodule PortfolixirWeb.DashboardTest do
  # The Overview at `/`: the wizard and the page that replaces it, and what
  # holds across its widgets: waiting, nothing to say, the default view, the
  # privacy mode, the language. What one widget draws is the widget's own
  # test; the page's frame, its order and its address dashboard_page_test.exs.
  # group: :dashboards -- a test here stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.ConnTest, only: [get: 2, html_response: 2]
  import Phoenix.LiveViewTest, only: [has_element?: 2, has_element?: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      cash!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      sell!: 3,
      tree!: 1,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [node!: 2, open: 2, text: 2, text: 3, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Settings
  alias PortfolixirWeb.Format

  # Ten shares bought for 1000 and worth 1200 today, the account 1000 under.
  defp seed do
    world = base_world()
    security = create_security!(name: "ACME", ticker: nil)
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Clock.today(), "120")
    Map.put(world, :security, security)
  end

  # User story (#337):
  # As a new user with an empty database,
  # I want the Overview to lead me to my first portfolio,
  # so that I am not met by a dashboard of nothing.
  #
  # Acceptance criteria:
  # - With no transaction the wizard stands alone, no widget.
  # - One transaction, and the Overview stands alone.
  test "the wizard stands until something is booked, then the Overview", %{conn: conn} do
    view = open(conn, "/")
    assert has_element?(view, "#workflow-path")
    refute has_element?(view, "#dashboard-overview")

    deposit!(base_world(), "1000", ~D[2026-01-10])
    view = open(conn, "/")
    assert has_element?(view, "#dashboard-overview")
    refute has_element?(view, "#workflow-path")
  end

  # User story (UAT, the page in German):
  # As a German-speaking operator,
  # I want the total's scope to read „Alles“,
  # so that the page is in one language.
  #
  # Acceptance criteria:
  # - The scope is named when it is drawn, in the page's language: the read
  #   runs in a process that has none.
  test "the total's Everything is named in the page's language", %{conn: conn} do
    seed()
    view = conn |> german() |> open("/")
    assert text(view, "#dashboard-wealth-card .visually-hidden") == "Alles"
    refute has_element?(view, "[data-role='dashboard-grid']", "Everything")
  end

  # User story (UX-DR20):
  # As the operator opening the Overview while its figures are computed,
  # I want each widget to hold its place and say that it is busy,
  # so that nothing jumps when they land, and nothing reads as finished.
  #
  # Acceptance criteria:
  # - On the first paint every widget that reads in the background shows a
  #   placeholder marked busy; the total's says "computing".
  # - Once the reads have landed no placeholder is left.
  test "a widget holds its place until its read lands", %{conn: conn} do
    world = seed()
    sell!(world, world.security, quantity: "2", price: "130", date: ~D[2026-02-10])
    painted = conn |> get("/") |> html_response(200)
    landed = open(conn, "/")

    for {widget, placeholder} <- [
          {"dashboard-wealth", "overview-skeleton"},
          {"dashboard-data-quality", "data-quality-skeleton"},
          {"dashboard-attention", "attention-skeleton"},
          {"dashboard-performance", "stack-skeleton"},
          {"dashboard-allocation-drift", "allocation-drift-skeleton"},
          {"dashboard-movers", "movers-skeleton"},
          {"dashboard-crashes", "crashes-skeleton"},
          {"dashboard-trades", "trades-card-skeleton"},
          {"dashboard-snapshots", "snapshots-skeleton"}
        ] do
      place = "##{widget} [data-role='#{placeholder}']"
      assert node!(painted, place <> "[aria-busy='true']"), widget
      refute has_element?(landed, place), widget
    end

    assert text(painted, "#dashboard-wealth [data-role='overview-skeleton']") =~ "computing"
  end

  # User story (ADR-0024):
  # As the operator with a default view,
  # I want the Overview's widgets on that view, and told where Wealth is not,
  # so that the morning's glance is at the slice of wealth I steer.
  #
  # Acceptance criteria:
  # - The total is the view's, named with it, and says nothing of a dollar
  #   account outside the view, which it never held.
  # - „Tops und Flops“ ranks the view and names it. With nothing remembered
  #   it says nothing of Wealth, which opens on the same view; where Wealth
  #   remembers Everything the card stays on the view and names both.
  test "the total and the movers read the default view", %{conn: conn} do
    world = seed()

    # No rate to EUR is stored.
    {:ok, _} =
      Ledger.set_cash_balance(
        Actor.owner_ui(),
        cash!(world.portfolio, "USD Settlement", "USD"),
        %{
          date: ~D[2026-01-11],
          amount: "1850"
        }
      )

    mine = view_over!([world.depot], [])
    :ok = Settings.set_default_view(Actor.owner_ui(), mine.id)
    dashboard!("Board", stacked([{"total_value", "S"}, {"movers", "L"}]))

    everything = api_data("/api/v1/valuation?include_positions=false")
    scoped = api_data("/api/v1/views/#{mine.id}/valuation?include_positions=false")
    assert everything["unvalued_cash_count"] == 1
    refute scoped["total_with_cash"] == everything["total_with_cash"]

    view = open(conn, "/")

    assert text(view, "#dashboard-wealth-card") ==
             "#{mine.name} #{Format.money(Decimal.new(scoped["total_with_cash"]))} EUR"

    refute has_element?(view, "#dashboard-wealth [data-role='wealth-card-excluded-short']")
    basis = "#dashboard-movers [data-role='movers-basis']"
    wealth = "#dashboard-movers [data-role='movers-wealth-view']"
    assert String.starts_with?(text(view, basis), "View #{mine.name} · ")
    refute has_element?(view, wealth)

    view = conn |> put_preference_cookie("portfolixir_view", "total") |> open("/")
    assert String.starts_with?(text(view, basis), "View #{mine.name} · ")

    assert text(view, wealth, sep: "") ==
             "Wealth is currently scoped to the view “Everything”; this card shows " <>
               "“#{mine.name}”."
  end

  # User story (Sprint 31 D4):
  # As the operator whose widgets have nothing to report,
  # I want each drawn with a quiet line, in German too,
  # so that the grid keeps its shape and I know the widget looked.
  #
  # Acceptance criteria:
  # - One line per widget of the Overview that can have nothing to say.
  test "a widget with nothing to say keeps its frame and a quiet line", %{conn: conn} do
    world = base_world()
    clean = create_security!(name: "Clean Co", ticker: "CLN")
    {:ok, _} = Catalog.put_logo_attributes(clean, %{"logo_path" => "logos/cln.png"})
    deposit!(world, "1000", Date.add(Clock.today(), -40))
    buy!(world, clean, quantity: "2", price: "100", date: Date.add(Clock.today(), -30))
    put_quote!(clean, Clock.today(), "101")
    view = conn |> german() |> open("/")

    for {widget, role, line} <- [
          {"data-quality", "data-quality-empty", "Keine offenen Punkte."},
          {"upcoming", "upcoming-empty", "Nichts fällig in den nächsten 30 Tagen."},
          {"trades", "trades-card-empty", "Noch keine abgeschlossenen Verkäufe gebucht."},
          {"cycles", "cycles-empty", "Noch kein Wertpapier mit Zyklus-Ansicht."},
          {"snapshots", "snapshots-empty", "Noch kein Snapshot."}
        ] do
      assert {widget, texts(view, "#dashboard-#{widget} [data-role='#{role}']")} ==
               {widget, [line]}
    end
  end

  # User story (DESIGN.md → the privacy mode):
  # As the operator with the privacy mode on,
  # I want every widget of the Overview drawn with its amounts hidden and its
  # percentages kept,
  # so that a glance over my shoulder reads no money.
  #
  # Acceptance criteria:
  # - Every widget is drawn: no read fails on a masked amount.
  # - What a category lacks to its target shows no digit; the drift's points
  #   and the return stay.
  test "the privacy mode masks the widgets' amounts and keeps their percentages",
       %{conn: conn} do
    world = seed()
    tree = tree!("Steering")
    core = category!(tree, "Core")
    assign!(world.security, core)
    put_targets!(world, [{core, "0.3"}])
    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.7"))
    sell!(world, world.security, quantity: "2", price: "130", date: ~D[2026-02-10])
    deposit!(world, "5000", ~D[2026-01-09])

    view = conn |> put_preference_cookie("portfolixir_privacy", "on") |> open("/")

    lacks = texts(view, "[data-role='allocation-drift-arithmetic']")
    assert Enum.any?(lacks, &(&1 =~ "Core"))
    refute Enum.any?(lacks, &(&1 =~ ~r/\d/))
    assert Enum.any?(texts(view, "[data-role='drift-points']"), &(&1 =~ ~r/\d/))
    assert text(view, "#dashboard-performance [data-role='performance-ttwror']") =~ ~r/\d%$/
    refute text(view, "[data-role='dashboard-grid']") =~ "Computation failed"
  end
end
