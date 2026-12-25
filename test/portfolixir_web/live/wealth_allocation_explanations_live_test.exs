defmodule PortfolixirWeb.WealthAllocationExplanationsLiveTest do
  # What Wealth's tab „Allokation & Ziele“ finds in a plan, and who reads the
  # portfolio names of twin accounts. That „Daten als Tabelle“ stays open across
  # a patch is measured in test/browser/wealth_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # World ETF filed in Core, then moved to Edge: its position target stays filed
  # in Core (stale) and steers Core against Core's own weight (conflict), so Core
  # counts its 50 % and Edge its 60 %: 110 % (overshoot).
  defp findings! do
    world = base_world()
    security = create_security!(name: "World ETF", ticker: nil)
    deposit!(world, "1000", day(-10))
    buy!(world, security, quantity: "8", price: "100", date: day(-10))
    put_quotes!(security, [{day(-10), "100"}, {day(0), "110"}])

    tree = tree!("Strategy")
    [core, edge] = for name <- ~w(Core Edge), do: category!(tree, name)
    assign!(security, core)
    put_targets!(world, [{core, "0.7"}, {edge, "0.6"}, {core, security, "0.5"}])
    assign!(security, edge)
  end

  @findings "#portfolio-allocation [role='status'].allocation-findings > *"

  # Each finding in its order: its role, its severity, its text and its remedy.
  # A finding clamps under an id of its own, and its text holds no link the
  # clamp could cut.
  defp findings(view) do
    for finding <- view |> document() |> Floki.find(@findings) do
      assert ["data-note", "data-note--" <> severity, "data-note--clamped"] =
               classes(finding, ":root")

      assert attribute(finding, ":root", "id")
      assert Floki.find(finding, ".data-note__text a") == []

      {attribute(finding, ":root", "data-role"), severity, text(finding, ".data-note__text"),
       texts(finding, ".data-note__actions a[href='/classifications']")}
    end
  end

  # User story:
  # As the operator reading a plan's findings above the drift table,
  # I want the problem first, each finding cut to its first lines, and each
  # remedy as a link of its own under the text,
  # so that the remedy stays one press away when the text is clamped, and no
  # sentence ends in half a link.
  test "the plan's findings: the problem leads, each clamps, its remedy in the actions",
       %{conn: conn} do
    findings!()
    view = open(conn, "/portfolio?tab=allocation")

    assert findings(view) == [
             {"target-conflict-note", "problem",
              "The position targets steer in Core: their sum overrides the stored category weight.",
              ["Align the position targets and the category weight on the Classifications page"]},
             {"plan-overshoot-note", "attention",
              "The plan's top-level targets sum to 110.0 % — more than 100 %. Drift keeps " <>
                "steering against the stored weights.",
              ["Trim the plan on the Classifications page"]},
             {"stale-target-note", "attention",
              "A position target filed in Core is stale: its security was moved or unassigned. " <>
                "It keeps counting there until it is re-filed.",
              ["Re-file it on the Classifications page"]}
           ]

    # Above 100 % the sum warns, and names no portion.
    assert text(view, "[data-role='target-sum-top-level']") =~ ~r/110\.0%$/
    assert "is-target-mismatch" in classes(view, "[data-role='target-sum-top-level']")

    assert conn |> german() |> open("/portfolio?tab=allocation") |> findings() == [
             {"target-conflict-note", "problem",
              "In Core steuern die Positionsziele: ihre Summe übersteuert das gespeicherte " <>
                "Kategoriegewicht.",
              ["Positionsziele und Kategoriegewicht auf der Klassifizierungsseite angleichen"]},
             {"plan-overshoot-note", "attention",
              "Die Top-Level-Ziele des Plans summieren sich auf 110,0 % — mehr als 100 %. Die " <>
                "Drift steuert weiter gegen die gespeicherten Gewichte.",
              ["Plan auf der Klassifizierungsseite kürzen"]},
             {"stale-target-note", "attention",
              "Ein in Core hinterlegtes Positionsziel ist veraltet: sein Wertpapier wurde " <>
                "verschoben oder die Zuordnung entfernt. Es zählt dort weiter, bis es neu " <>
                "hinterlegt wird.", ["Auf der Klassifizierungsseite neu hinterlegen"]}
           ]
  end

  # User story:
  # As the operator whose Wealth page lands its valuation,
  # I want the twin accounts' portfolio names read in the background, beside the
  # valuation they qualify,
  # so that the page answers my clicks instead of reading three account lists each
  # time the valuation lands.
  test "the twin accounts' portfolio names are read in the background", %{conn: conn} do
    base_world()
    {view, queries} = capture_all_queries(fn -> open(conn, "/portfolio") end)

    # Twins are told apart over every account; the page itself reads one by its id.
    every_account = ~r/FROM "cash_accounts" AS \w+ ORDER BY/
    readers = for query <- queries, query.query =~ every_account, do: query.pid

    assert readers != []
    refute view.pid in readers
  end
end
