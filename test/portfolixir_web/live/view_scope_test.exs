defmodule PortfolixirWeb.ViewScopeLiveTest do
  # The active view on Wealth (/portfolio): which one the page opens on, that
  # every figure reads it, and what is left when it is gone. What a request
  # keeps of a choice is plugs/view_scope_test.exs, the row of views itself
  # components/view_switcher_test.exs, the figures of a view
  # test/portfolixir/portfolios/view_valuation_test.exs.
  # group: :dashboards -- the async modules that store the default view or that
  # the migration's notice is dismissed never run at the same time: each is one
  # row for the instance (Settings), and a sandboxed test holds it until it
  # ends, so another module's write of the same key would wait for that long.
  # The group is the dashboards' because dashboard_page_test.exs creates one
  # and stores the default view, and a module has one group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_rate!: 3,
      rate_day: 0,
      unique: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [money: 1, open: 2, settle: 1, signed_percent: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Settings

  # The instance on loopback, where the browser labels every request it
  # sends, so a choice made by following the page's own links is remembered
  # (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # Two portfolios, the second with base USD (#1124's review seed in small):
  # the first holds Alpha Works in its EUR depot, the second Bravo Freight in
  # its USD depot. The view shows the second depot alone, through two buckets
  # that both hold it.
  #
  #   Everything  Alpha 10 × 110 = 1,100, Bravo 4 × 55 USD, cash 2,000 − 1,000
  #               EUR and −200 USD
  #   the view    Bravo
  defp two_depots(_context) do
    # Inside the year the page opens with, whatever the day is.
    bought = Date.add(Clock.today(), -30)
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")

    overseas =
      base_world(
        name: "Overseas",
        currency: "USD",
        cash_name: "Overseas Cash",
        depot_name: "Overseas Depot"
      )

    alpha = create_security!(name: "Alpha Works", ticker: "ALPW")
    bravo = create_security!(name: "Bravo Freight", ticker: "BRVF", currency: "USD")

    deposit!(home, "2000", bought)
    buy!(home, alpha, quantity: "10", price: "100", date: bought)
    buy!(overseas, bravo, quantity: "4", price: "50", date: bought, currency: "USD")
    put_quote!(alpha, Date.add(bought, 1), "110")
    put_quote!(bravo, Date.add(bought, 1), "55")

    buckets = [bucket!("Overseas"), bucket!("Household")]
    ids = Enum.map(buckets, & &1.id)
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), overseas.depot, ids)

    %{view: view!("Overseas view", buckets)}
  end

  # Without a stored rate the USD depot counts in no EUR total.
  defp dollar_rate(_context), do: put_rate!("USD", rate_day(), "1.25")

  defp positions(page), do: texts(page, "#holdings-positions-table tbody td.cell-name")

  defp delete!(view), do: {:ok, _view} = Buckets.delete_view(Actor.owner_ui(), view)

  # What the page says once the view it showed is gone: that it shows
  # Everything, once, and no word of the view.
  defp assert_everything_shown(page, view) do
    assert texts(page, "[data-role='view-gone-notice'][role='status']") ==
             ["The selected view no longer exists — showing Everything."]

    assert texts(page, "[data-role='active-view']") == []
    assert texts(page, ".view-switcher__options a[aria-current='true']") == ["Everything"]
    refute has_element?(page, "#view-switch-#{view.id}")
    refute render(page) =~ "load the wealth figures"
  end

  # User story (ADR-0024):
  # As a local portfolio maintainer,
  # I want the view I picked kept from page to page, and before I pick one the
  # view I made my default,
  # so that every analytics surface shows the same slice of my wealth and my
  # daily check-in starts on the one I steer.
  #
  # Acceptance criteria:
  # - A view picked by its link is active on that page and on the next.
  # - Without a choice the default view is active, without a default
  #   Everything.
  # - Everything, picked, wins over the default as any view does.
  test "the picked view is active, else the default one, else Everything", %{conn: conn} do
    base_world()
    [mine, other] = [view!("Mine", :all), view!("Other", :all)]

    for {default, visited, active} <- [
          {nil, ["/portfolio"], "Everything"},
          {nil, ["/portfolio?view=#{other.id}"], other.name},
          {nil, ["/portfolio?view=#{other.id}", "/portfolio"], other.name},
          {mine, ["/portfolio"], mine.name},
          {mine, ["/portfolio?view=total", "/portfolio"], "Everything"},
          {mine, ["/portfolio?view=#{other.id}", "/portfolio"], other.name}
        ] do
      :ok = Settings.set_default_view(Actor.owner_ui(), default && default.id)
      page = visited |> Enum.reduce(conn, &get(&2, &1)) |> html_response(200)

      assert texts(page, ".view-switcher__options a[aria-current='true']") == [active],
             "default #{inspect(default && default.name)}, visited #{inspect(visited)}"
    end
  end

  # User story (ADR-0024):
  # As a local portfolio maintainer,
  # I want a "set as default" affordance on the view picker,
  # so that I can pin my daily scope without editing configuration.
  #
  # Acceptance criteria:
  # - The button on the page of a view I picked before stores that view as the
  #   default, and the page then marks it as the default.
  test "set as default stores the active view as the default", %{conn: conn} do
    base_world()
    mine = view!("Mine", :all)
    page = conn |> get("/portfolio?view=#{mine.id}") |> open("/portfolio")

    page |> element("[data-role='set-default-view']") |> render_click()

    assert Settings.default_view_id() == mine.id
    assert has_element?(page, "[data-role='default-view-marker']")
  end

  # User story (ADR-0024 modification 4; #1124, Sprint 20 plan D-8):
  # As a local portfolio maintainer with a second portfolio,
  # I want the whole page to read the view I picked,
  # so that a holding the totals count is a row I can find, and I know what a
  # view's figures cover.
  #
  # Acceptance criteria:
  # - Under Everything the positions table lists every portfolio's holdings;
  #   under a view the positions it holds, and no others.
  # - A view is named below the row of views. Where its buckets share an
  #   account, the total says that each account is counted once; under its
  #   performance stands that today's membership covers the whole history.
  #   Everything says none of the three.
  # - Neither says that the view matches no account.
  describe "the scope of the page" do
    setup [:two_depots, :dollar_rate]

    test "rows and notes follow the view", %{conn: conn, view: view} do
      notes = ~w(active-view overlap-badge composition-label view-matches-nothing)

      for {picked, rows, shown} <- [
            {"total", ["Alpha Works", "Bravo Freight"], []},
            {view.id, ["Bravo Freight"],
             [
               "Scoped to view: #{view.name}",
               "Overlapping buckets — accounts counted once",
               "Composition as of today — the view's current bucket membership is applied " <>
                 "to the whole history."
             ]}
          ] do
        path = "/portfolio?view=#{picked}"
        page = conn |> get(path) |> open(path)

        assert positions(page) == rows
        assert Enum.flat_map(notes, &texts(page, "[data-role='#{&1}']")) == shown
      end
    end
  end

  # User story (fix round, matches-nothing views):
  # As a local portfolio maintainer whose view's only include bucket was
  # deleted,
  # I want the Wealth picker area to say the view matches no accounts,
  # so that the 0 total reads as a definition issue, not missing data.
  test "a view that matches no account says so", %{conn: conn} do
    base_world()
    bucket = bucket!("Orphan")
    view = view!("Empty", [bucket])
    {:ok, _bucket} = Buckets.delete_bucket(Actor.owner_ui(), bucket)

    path = "/portfolio?view=#{view.id}"
    page = conn |> get(path) |> open(path)

    assert text(page, "[data-role='view-matches-nothing'][role='status']") =~
             "This view matches no accounts"
  end

  # User story (S40 G1, #1530, R-026; #1124; FR-41 review round, ADR-0051 §12):
  # As a local portfolio maintainer whose view was deleted in a second
  # session,
  # I want „Vermögen“ to fall back to Everything for every figure at once,
  # so that no total, summary or position is left over from a view that no
  # longer exists beside figures of another scope, and nothing of mine ends on
  # a dead "Couldn't load".
  #
  # Acceptance criteria:
  # - Whatever the next step is, a period on Holdings, a period on the
  #   address of Allocation & targets or a rate sync, the page then shows
  #   Everything's figures, each the API's answer for Everything over the
  #   same period: the header's total, securities and cash, the TTWROR, the
  #   summary line, the positions.
  # - The contribution table lists Everything's positions, its sum the badge's
  #   money figure.
  # - The page says once that the view is gone, and the row of views no longer
  #   offers it.
  describe "a view deleted behind the open page" do
    setup :two_depots

    test "leaves no figure behind on Holdings", %{conn: conn, view: view} do
      dollar_rate(%{})
      path = "/portfolio?view=#{view.id}"
      page = conn |> get(path) |> open(path)

      # Bravo's 4 × 55 USD at 1.25, its depot alone; bought for 160.
      assert text(page, "#count-kpi-total [data-count-digits]") == "176.00"
      assert sum_and_badge(page) == ["+16.00 EUR", "+16.00 EUR"]

      delete!(view)
      page |> element("button[phx-value-period='max']") |> render_click()
      settle(page)

      assert_everything_shown(page, view)
      assert header(page) == api_header()

      performance = api_data("/api/v1/performance?period=max")
      assert text(page, "#kpi-ttwror strong") == signed_percent(performance["ttwror"])

      assert positions(page) == ["Alpha Works", "Bravo Freight"]

      assert texts(page, "#contribution-table [data-role='contribution-row'] td:first-child") ==
               ["Alpha Works not held at the start", "Bravo Freight not held at the start"]

      assert sum_and_badge(page) == ["+116.00 EUR", "+116.00 EUR"]
    end

    test "leaves no figure behind on Allocation & targets", %{conn: conn, view: view} do
      dollar_rate(%{})
      path = "/portfolio?tab=allocation&view=#{view.id}"
      page = conn |> get(path) |> open(path)
      assert text(page, "[data-role='kpi-summary']") =~ "Total incl. cash 176.00 EUR"

      delete!(view)
      render_patch(page, path <> "&period=max")
      settle(page)

      assert_everything_shown(page, view)
      [total | _] = api_header()
      performance = api_data("/api/v1/performance?period=max")
      summary = text(page, "[data-role='kpi-summary']")

      assert summary =~ "Total incl. cash #{total} EUR"
      assert summary =~ "TTWROR Max #{signed_percent(performance["ttwror"])}"
    end

    # Without a rate the page offers the sync, and its answer reads the
    # figures again.
    test "leaves no figure behind after a rate sync", %{conn: conn, view: view} do
      path = "/portfolio?view=#{view.id}"
      page = conn |> get(path) |> open(path)
      assert header(page) == ["0.00", "0.00", "0.00"]

      delete!(view)
      page |> element("#portfolio-data-quality button[phx-click='sync_rates']") |> render_click()
      settle(page)

      assert_everything_shown(page, view)
      assert header(page) == api_header()
      # The EUR depot and its cash account: 1,100 + 1,000.
      assert hd(header(page)) == "2,100.00"
    end

    # The header's total, securities and cash.
    defp header(page) do
      for figure <- [
            "#count-kpi-total [data-count-digits]",
            "#count-kpi-securities [data-count-digits]",
            "[data-role='cash-amount'] b"
          ],
          do: text(page, figure)
    end

    defp api_header do
      valuation = api_data("/api/v1/valuation")
      for key <- ~w(total_with_cash total_value total_cash), do: money(valuation[key])
    end

    defp sum_and_badge(page) do
      [
        text(page, "#contribution-table [data-role='contribution-sum-figure']"),
        text(page, "[data-role='period-badge'] [data-role='period-badge-money']")
      ]
    end
  end

  # User story (ADR-0024; fix round, migration notice edge state):
  # As a local portfolio maintainer whose portfolios were just migrated,
  # I want a one-time "your portfolios are now views" notice on the Wealth
  # page, so that I understand where my groupings went — once.
  #
  # Acceptance criteria:
  # - After the ADR-0024 seed the notice lists the seeded views.
  # - Dismissed, it is gone from the page and from the next visit.
  # - Without a seeded view left there is no notice: it never announces an
  #   empty list.
  describe "the notice of the migration" do
    setup do
      name = unique("Main")
      base_world(name: name)
      {:ok, _summary} = Buckets.seed_scope_buckets_at_head(Actor.owner_ui())
      %{name: name}
    end

    test "lists the seeded views until it is dismissed", %{conn: conn, name: name} do
      page = open(conn, "/portfolio")
      assert text(page, "[data-role='migration-notice'] h2") == "Portfolios are now views"
      assert texts(page, "[data-role='migration-views'] li") == [name]

      page |> element("[data-role='dismiss-migration-notice']") |> render_click()
      refute has_element?(page, "[data-role='migration-notice']")

      refute conn |> get("/portfolio") |> html_response(200) =~ "migration-notice"
    end

    test "is gone with the last seeded view", %{conn: conn} do
      Enum.each(Buckets.migration_summary().views, &delete!/1)
      refute conn |> get("/portfolio") |> html_response(200) =~ "migration-notice"
    end
  end
end
