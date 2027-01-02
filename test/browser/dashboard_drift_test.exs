defmodule PortfolixirWeb.Browser.DashboardDriftTest do
  # „Allokation und Drift“ opened in place, in a real browser: what the press
  # draws, whether it stands whole in its tile, where the focus and the page
  # stand after it (`dashboard_drift.js`, which says what each case measures).
  # The levels and their figures against the API:
  # test/portfolixir_web/live/dashboard_drift_widgets_test.exs; a row's words:
  # test/portfolixir_web/dashboard/widgets/allocation_drift_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_drift.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    %{found: run!(@script, %{base_url: base_url, path: world!(), locales: locales()})}
  end

  # Invented names and figures: three levels, names as long as a fund's legal
  # one, a category's as long as a phone is wide, quantities with six decimals, amounts of seven digits, and more rows
  # than a tile holds on each kind of level: ten categories at the top, twelve
  # below one of them, twelve securities in another.
  defp world! do
    world = base_world()
    today = Clock.today()
    deposit!(world, "20000000", Date.add(today, -40))
    tree = tree!("Steering")
    core = category!(tree, "Core")
    global = category!(tree, "Global", parent_id: core.id)
    regional = category!(tree, "Regional", parent_id: core.id)
    satellite = category!(tree, "Satellite")
    broad = category!(tree, "Broad Markets of Emerging and Frontier Regions in One")
    regions = for n <- 1..12, do: category!(tree, "Region #{n}", parent_id: broad.id)
    reserves = for n <- 1..6, do: category!(tree, "Reserve #{n}")

    hold! = fn category, name, quantity, price ->
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: quantity, price: price, date: Date.add(today, -30))
      put_quote!(security, today, price)
      assign!(security, category)
      security
    end

    long = "Synthetic Global Equity Accumulating Index Fund Class"
    first = hold!.(global, long <> " A", "20000", "137.31")
    hold!.(global, long <> " B", "15000", "91.07")
    hold!.(regional, "Synthetic Northern Timber and Paper Holdings", "9000", "61.3")
    hold!.(core, "Synthetic Harbour Works Registered Shares", "4000", "48.9")

    held =
      for n <- 1..12 do
        hold!.(satellite, "Synthetic Satellite Holding Number #{n}", "#{3000 + n * 100}", "33.77")
      end

    # Two of one name, which their numbers tell apart.
    for _twin <- 1..2, do: hold!.(global, long <> " C", "100", "10")

    # Held and without a value, no rate leading from the yen: the warning line
    # of the top level, of Core, of Global and of Satellite.
    for category <- [global, satellite] do
      security = create_security!(name: "Synthetic Yen Holding", ticker: nil, currency: "JPY")
      buy!(world, security, quantity: "10", price: "10", date: Date.add(today, -30))
      put_quote!(security, today, "10")
      assign!(security, category)
    end

    put_targets!(
      world,
      [
        {core, "0.4"},
        {global, "0.25"},
        {regional, "0.15"},
        {global, first, "0.2"},
        {satellite, "0.05"},
        {satellite, hd(held), "0.02"},
        {broad, "0.12"}
      ] ++ Enum.map(regions, &{&1, "0.01"}) ++ Enum.map(reserves, &{&1, "0.01"})
    )

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.35"))

    dashboard =
      dashboard!("Drift", [
        item("allocation_drift", "L", 1, 1),
        item("movers", "L", 7, 1),
        item("allocation_drift", "L", 1, 5),
        item("movers", "L", 7, 5),
        item("distance_to_high", "L", 1, 9)
      ])

    "/dashboards/#{dashboard.id}"
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 4):
  # As the operator on a phone, a tablet or a desk, with a finger, a mouse or
  # the keyboard,
  # I want a category to open where I press it and every row of it whole,
  # so that I read the quantity without losing my place on the page.
  #
  # Acceptance criteria:
  # - A press draws the category's level in place of the table, the focus on
  #   the way back, seen in the window; the widget's twin stays as it was.
  # - On every level, at every width and in both fonts, no row, figure or note
  #   is cut, hidden or over the footer.
  # - Each way back puts the page where it stood, the focus on the category.
  test "a category opens where it is pressed, whole, and leads back to where the page stood",
       %{found: found} do
    for question <- ~w(opens whole back), do: assert_answers(found, question)
  end

  # User story:
  # As the operator without a pointer, or without sight,
  # I want every level reached and left by the keyboard, and each step told,
  # so that the quantities are mine too.
  test "the keyboard and a screen reader reach every level and come back", %{found: found} do
    for question <- ~w(keyboard reader), do: assert_answers(found, question)
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each rule broken on purpose and seen named,
  # so that a check that measures nothing cannot pass for one that does.
  test "the walk names a cut row, a hidden line, a wrong column, a lost place and a lost focus",
       %{found: found} do
    for {broken, says} <- [
          {"high", "over the footer"},
          {"transparent", "transparent"},
          {"column", "off „Actual %“"},
          {"scroll", "it stood at"},
          {"focus", "the focus stands on"}
        ] do
      assert {broken, true} ==
               {broken, Enum.any?(found["attack"][broken], &String.contains?(&1, says))},
             inspect(found["attack"][broken])
    end
  end
end
