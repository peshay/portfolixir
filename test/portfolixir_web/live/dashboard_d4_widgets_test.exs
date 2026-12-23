defmodule PortfolixirWeb.DashboardD4WidgetsTest do
  # What holds across the widgets of the Overview: a quiet line where one has
  # nothing to say, and the privacy mode.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios

  # Ten shares bought for 1000 and worth 1200 today, the account 1000 under.
  defp seed do
    world = base_world()
    security = create_security!(name: "ACME", ticker: nil)
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Clock.today(), "120")
    Map.put(world, :security, security)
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
