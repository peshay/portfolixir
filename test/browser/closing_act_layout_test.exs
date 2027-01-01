defmodule PortfolixirWeb.Browser.ClosingActLayoutTest do
  # Where Sprint 26's closing act found a box in the wrong place (the design
  # critic's and the UAT persona's findings), in a real browser. LiveViewTest
  # renders the server's markup and applies no CSS, so this test boots the
  # endpoint on a free loopback port and drives Chromium through
  # `closing_act_layout.js` with Playwright, as
  # `PortfolixirWeb.Browser.InfoTipsPlacementTest` does.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.DashboardFixtures, only: [section_path!: 2]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.BrowserWalk
  alias PortfolixirWeb.PreferenceCookieHelpers

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("closing_act_layout.js", __DIR__)

  setup do
    %{base_url: serve!()}
  end

  defp run!(case_name, base_url, args),
    do: BrowserWalk.run!(@script, Map.merge(args, %{base_url: base_url, case: case_name}))

  # User story (Sprint 26 closing act, design critic V4):
  # As the operator deleting a classification or one of its categories,
  # I want the delete dialog to open in the middle of the screen,
  # so that it reads as the app's modal and not as a box stuck to the page's
  # left edge.
  #
  # Acceptance criteria:
  # - At 1200 px the classification's and the category's delete dialogs on
  #   /classifications/:id lie centred: their left and right distances to
  #   the viewport differ by at most 1 px.
  test "the classification page's delete dialogs open centred", %{base_url: base_url} do
    _world = base_world(name: "Dialog Portfolio")
    owner = Actor.owner_ui()
    {:ok, classification} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(owner, %{
        classification_id: classification.id,
        name: "Growth"
      })

    security = create_security!(name: "Northwind Harbour Logistics AG", ticker: "NHL")
    {:ok, _} = Classifications.assign_security(owner, security.id, classification.id, category.id)

    result =
      run!("delete_dialogs", base_url, %{
        classification_id: classification.id,
        category_id: category.id
      })

    assert result == %{"ok" => true}
  end

  # User story (Sprint 26 closing act, design critic V3 and V1):
  # As the operator reading a security's Trades tab and its Predictions tab,
  # I want "After the sale" to end where its table ends and an ⓘ to open
  # whole in fullscreen,
  # so that no blank band pushes the legend away, no table scrolls inside
  # the page, and no line of the computation basis is cut off.
  #
  # Acceptance criteria:
  # - On /securities/:id?tab=trades at 1200 px, "After the sale"'s table
  #   wrapper is as tall as its table (2 px of borders allowed), the legend
  #   follows it within 16 px, and the wrapper does not scroll on its own;
  #   the same in fullscreen.
  # - In fullscreen, the Predictions tab's ⓘ opens with no box between it
  #   and the scrolling pane cutting its panel.
  test "After the sale ends with its table, and a fullscreen tab's ⓘ opens whole",
       %{base_url: base_url} do
    world = base_world(name: "Trades Portfolio")
    security = create_security!(name: "Synthetic Sold Fund", ticker: "SSF")

    put_quotes!(security, [
      {~D[2025-01-02], "60"},
      {~D[2025-07-09], "71"},
      {~D[2025-08-08], "72"},
      {~D[2025-10-09], "73"}
    ])

    buy!(world, security, quantity: "20", price: "60", date: ~D[2025-01-02])
    sell!(world, security, quantity: "20", price: "71", date: ~D[2025-07-09])

    assert run!("trades_tab", base_url, %{security_id: security.id}) == %{"ok" => true}
  end

  # User story (Sprint 26 closing act, design critic on P1):
  # As the operator on a phone with the privacy switch in the top bar,
  # I want the page's title to show whole,
  # so that "Konten & Depots" does not read "Konten & D…".
  #
  # Acceptance criteria:
  # - At 390 px, in German with the privacy mode on, the top bar's title on
  #   /securities, /transactions, /portfolios and /journal is not cut
  #   (`#app-topbar-title` scrollWidth ≤ clientWidth), and the page does not
  #   scroll sideways.
  # - The journal, on the way (ADR-0062; UX-DR27; Sprint 24's closing act,
  #   J3): from 561 px its entries are the table, up to 560 px rows whose
  #   parts stand one below the other; and the field „Seit“ shows its
  #   placeholder and a date whole, in Inter and in the fallback font.
  # - The history, on the way, under the check of transfers between two
  #   currencies (Sprint 33's closing act, the UAT persona): the check's line
  #   stands below the date, the kind and the amount, from the row's start to
  #   the amount's end, and wraps in a narrower row; „Umbuchung“ stays whole.
  test "the top bar's longest titles fit at 390 px beside the privacy switch",
       %{base_url: base_url} do
    world = base_world(name: "Phone Portfolio")
    dollars = cash!(world.portfolio, "Dollar Cash", "USD")

    # Stored before a transfer between two currencies was refused.
    store_past_changeset!(%Transaction{
      portfolio_id: world.portfolio.id,
      type: "cash_transfer",
      date: ~D[2026-03-02],
      cash_account_id: dollars.id,
      counter_cash_account_id: world.cash.id,
      gross_amount: Decimal.new("100.00"),
      currency_code: "EUR",
      settlement_fx_rate: Decimal.new("1.1")
    })

    cookies =
      for {name, value} <- [{"portfolixir_locale", "de"}, {"portfolixir_privacy", "on"}] do
        [
          name,
          name
          |> PreferenceCookieHelpers.cookie_pair(value)
          |> String.split("=", parts: 2)
          |> List.last()
        ]
      end

    result =
      run!("topbar_titles", base_url, %{
        cookies: cookies,
        paths: [
          "/securities",
          "/transactions?dq=cross_currency_transfer",
          "/portfolios",
          "/journal"
        ]
      })

    assert result == %{"ok" => true}
  end

  # User story (I23; Sprint 27's closing act, design critic D1, D2 and D5):
  # As the operator reading the stacked chart on a phone,
  # I want each legend row's figures beside its name and the axis readable,
  # so that the value, share and change do not scroll out of the legend.
  #
  # Acceptance criteria:
  # - At 390 px, in the section „Performance“ at „Kategorien“ and in a drilled
  #   category whose securities carry long names, the legend does not scroll
  #   on its own, every figure cell lies inside the legend's box and the
  #   viewport, and the page does not scroll sideways.
  # - The stack's axis labels are 12 CSS px, the chart language's type
  #   (ADR-0062's amendment of 2026-12-08, rule 5; Sprint 38 K3 replaced
  #   the 9 px labels drawn in the plot's view box).
  # - A drill from the legend by keyboard leaves the focus on the
  #   breadcrumb's current item (D5).
  test "the stacked chart's legend keeps its figures in view at 390 px", %{base_url: base_url} do
    world = base_world(name: "Phone Stack", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "100000", ~D[2025-01-02])
    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    for {name, price} <- [
          {"Northwind Harbour Logistics International Holdings AG", "1234.56"},
          {"Synthetic Global Infrastructure Opportunities Fund", "987.65"}
        ] do
      security = create_security!(name: name)
      buy!(world, security, quantity: "12", price: price, date: ~D[2025-01-02])
      put_quotes!(security, [{~D[2025-01-02], price}])
      {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)
    end

    result =
      run!("stack_phone", base_url, %{
        path: stack_path!(),
        category: "Growth",
        securities: 2
      })

    assert result == %{"ok" => true}
  end

  # --- Sprint 28 S2 begin ---
  # Polish: the stacked plot (#1366), the line of 2026-11-08; plan amendment D-A5,
  # board 07 ④; DESIGN.md "Labelled controls start on one edge".
  #
  # User story:
  # As the operator choosing the stack's classification and sort on a phone,
  # I want the two controls to start on one edge when the bar wraps,
  # so that they read as one column, not offset by their labels' widths.
  #
  # Acceptance criteria:
  # - At 1200 px, in English and in German, the bar's labels and controls
  #   stand on one line.
  # - At 390 px, in both languages, the classification's select and the sort's
  #   segmented control share one left edge (±1 px), each label beside its
  #   control in a column or above it; no control leaves the bar and the page
  #   does not scroll sideways.
  # - Each of the above in Inter and in DejaVu Sans, the fallback a device
  #   without Inter draws in (PR 2's closing act; test/browser/fonts.js).
  test "the stacked chart's bar is one line at 1200 px and its controls share one edge at 390 px",
       %{base_url: base_url} do
    world = base_world(name: "Bar Stack", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-01-02])
    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    security = create_security!(name: "Synthetic Growth Fund")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2025-01-02])
    put_quotes!(security, [{~D[2025-01-02], "100"}])
    {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)

    locales =
      Map.new(["en", "de"], fn locale ->
        {locale,
         "portfolixir_locale"
         |> PreferenceCookieHelpers.cookie_pair(locale)
         |> String.split("=", parts: 2)
         |> List.last()}
      end)

    result =
      run!("stack_bar_edge", base_url, %{
        path: stack_path!(),
        locales: locales
      })

    assert result == %{"ok" => true}
  end

  # --- Sprint 28 S2 end ---

  # The owner's report of 2026-11-11 (the performance chart on a tablet):
  # switching the level from Total to Categories moved the bar's
  # controls from the right edge to the left one.
  #
  # User story:
  # As the operator switching the stack's level,
  # I want the level's control to stay where it is,
  # so that the next click lands where my eye already is.
  #
  # Acceptance criteria:
  # - At 1200, 1100, 1024, 900 and 390 px, in English and in German, the
  #   level's segmented control in the section's head stands at the same place
  #   (±1 px) at the level Total and, pressed, at the level Categories,
  #   whether the section keeps neither of them or one, where „Ansicht merken“
  #   comes and goes beside it (the owner's word of 2026-11-11, again).
  # - At the level Total, which has no filter path, no breadcrumb is
  #   rendered.
  # - Each of the above in Inter and in DejaVu Sans (PR 2's closing act;
  #   test/browser/fonts.js).
  test "the level's control stays where it is from Total to Categories",
       %{base_url: base_url} do
    world = base_world(name: "Switch Stack", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-01-02])
    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    security = create_security!(name: "Synthetic Switch Fund")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2025-01-02])
    put_quotes!(security, [{~D[2025-01-02], "100"}])
    {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)

    locales =
      Map.new(["en", "de"], fn locale ->
        {locale,
         "portfolixir_locale"
         |> PreferenceCookieHelpers.cookie_pair(locale)
         |> String.split("=", parts: 2)
         |> List.last()}
      end)

    for kept <- ["security", "category"] do
      path = section_path!("performance", %{"mode" => "value", "level" => kept})
      result = run!("level_switch", base_url, %{path: path, locales: locales})
      assert {kept, result} == {kept, %{"ok" => true}}
    end
  end

  # The section „Performance“ kept at „Wert“ and „Kategorien“, those of the one
  # classification the case stores.
  defp stack_path!, do: section_path!("performance", %{"mode" => "value", "level" => "category"})
end
