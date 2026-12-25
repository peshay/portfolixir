defmodule PortfolixirWeb.ClassificationsViewScopeTest do
  # The classification page under a view: the view switcher is the page's one
  # scope, which its figures, the plan editor and the basis line read. What a
  # category is worth and made in a scope is
  # test/portfolixir/portfolios/category_result_test; here stands that the page
  # asks for the scope it shows. The view's cash target is
  # classifications_view_cash_test.
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_rate!: 3,
      put_targets!: 2,
      put_targets!: 3,
      sell!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      money: 1,
      open: 2,
      settle: 1,
      signed_percent: 1,
      text: 2,
      text: 3,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, remembered: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Format

  @owner Actor.owner_ui()

  # A portfolio in EUR whose one depot is in the view "Langfrist", and the tree
  # "Strategie": "Wachstum" over "Kern global" and "Plattformen".
  setup do
    euro = base_world()
    tree = tree!("Strategie")
    growth = category!(tree, "Wachstum")
    bucket = bucket!("Langfrist")
    :ok = Buckets.set_depot_default_buckets(@owner, euro.depot, [bucket.id])

    Map.merge(euro, %{
      tree: tree,
      core: category!(tree, "Kern global", parent_id: growth.id),
      platforms: category!(tree, "Plattformen", parent_id: growth.id),
      bucket: bucket,
      view: view!("Langfrist", [bucket])
    })
  end

  # The world with a second depot, which no view but Everything's holds.
  defp outside!(world) do
    accounts = [depot_name: "Untagged Depot", cash_name: "Untagged Cash"]
    Map.merge(world, add_depot(world.portfolio, accounts))
  end

  # Holdings on both sides of the view: a second EUR depot outside it, and a
  # USD portfolio whose depot is in it.
  #
  # - Kestrel Systems AG (EUR, in the view): 10 at 580, now 750, Plattformen.
  # - Harborline Freight Inc (USD, in the view): 10 at 150 USD, now 180,
  #   Plattformen; its cost was not paid in EUR.
  # - Lumen Basis ETF (EUR): 8 at 550 in the view and 2 at 550 outside it,
  #   now 600, Kern global: one security on both sides of the view.
  # - Corvid Index Fund (EUR, outside the view): 20 at 200, now 240, Kern
  #   global.
  # - Pellucid Holdings (EUR, in the view's depot, sold): Kern global.
  defp held!(%{core: core, platforms: platforms} = euro) do
    outside = outside!(euro)
    dollar = base_world(name: "Dollar", currency: "USD", depot_name: "Dollar Depot")
    :ok = Buckets.set_depot_default_buckets(@owner, dollar.depot, [euro.bucket.id])

    kestrel = filed!("Kestrel Systems AG", platforms)
    harborline = filed!("Harborline Freight Inc", platforms, currency: "USD")
    lumen = filed!("Lumen Basis ETF", core)
    corvid = filed!("Corvid Index Fund", core)
    pellucid = filed!("Pellucid Holdings", core)

    deposit!(euro, "30000", ~D[2026-01-01])
    deposit!(outside, "30000", ~D[2026-01-01])
    deposit!(dollar, "20000", ~D[2026-01-01], currency: "USD")

    buy!(euro, kestrel, quantity: "10", price: "580")
    buy!(euro, lumen, quantity: "8", price: "550")
    buy!(euro, pellucid, quantity: "5", price: "40", date: ~D[2026-01-02])
    sell!(euro, pellucid, quantity: "5", price: "45", date: ~D[2026-01-03])
    buy!(outside, corvid, quantity: "20", price: "200")
    buy!(outside, lumen, quantity: "2", price: "550")
    buy!(dollar, harborline, quantity: "10", price: "150", currency: "USD")

    put_quote!(kestrel, day(0), "750")
    put_quote!(harborline, day(0), "180")
    put_quote!(lumen, day(0), "600")
    put_quote!(corvid, day(0), "240")
    put_rate!("USD", day(-6), "1.1")

    outside
  end

  defp security!(name, opts \\ []),
    do: create_security!([name: name, ticker: nil] ++ opts)

  defp filed!(name, category, opts \\ []) do
    security = security!(name, opts)
    assign!(security, category)
    security
  end

  defp open(conn, tree, scope), do: open(conn, path(tree, scope))

  defp path(tree, %{id: id}), do: path(tree, "view=#{id}")
  defp path(tree, :everything), do: path(tree, "view=total")
  defp path(tree, query), do: "/classifications/#{tree.id}?" <> query

  defp show_all(page) do
    page
    |> element("form[phx-change='toggle_current_only']")
    |> render_change(%{"current_only" => "false"})
  end

  defp press(page, event), do: page |> element("button[phx-click='#{event}']") |> render_click()

  defp type_weight(page, category, percent) do
    page
    |> form("#soll-plan-form", %{"weights" => %{"#{category.id}" => percent}})
    |> render_submit()
  end

  defp weight_field(category, percent),
    do: "input[name='weights[#{category.id}]'][value='#{percent}']"

  # A category's row, as its head names the cells; "Unsorted" is one too.
  defp row(page, name) do
    summary = summary(page, name)
    cell = fn roles -> summary |> texts(roles) |> Enum.join(" ") end

    %{
      positions: cell.("[data-role$='-positions']"),
      value: cell.("[data-role$='-value']"),
      cost: cell.("[data-role$='-invested']"),
      result: cell.("[data-role$='-result']"),
      hidden: cell.("[data-role='without-holdings']")
    }
  end

  defp summary(page, name) do
    page
    |> document()
    |> Floki.find("summary.cat-summary")
    |> Enum.find(&(text(&1, ".cat-name__text") == name)) || flunk("no row for #{name}")
  end

  # The securities listed under `scope`, as {name, quantity, value}. The
  # quantity's unit word is the phone's (#1158).
  defp securities(page, scope \\ "section.tree") do
    page
    |> document()
    |> Floki.find("#{scope} [data-role='security-row']")
    |> Floki.filter_out(".row-quantity__unit")
    |> Enum.map(
      &{text(&1, ".row-name"), text(&1, "[data-role='security-quantity']"),
       text(&1, "[data-role='security-value']")}
    )
    |> Enum.sort()
  end

  # The basis line's sentence, its no-break spaces kept, without the tooltip.
  defp basis(page), do: text(page, "[data-role='category-result-basis'] > span", sep: "")

  defp refusal(page) do
    page
    |> text("#classifications-result-alert .data-note--problem .data-note__body", sep: "")
    |> String.trim_trailing(" ×")
  end

  defp stored(portfolio, tree) do
    for plan <- Targets.list_plans(portfolio.id, classification_id: tree.id),
        target <- Targets.list_targets(portfolio.id, plan: plan.id),
        do: {plan.view_id, Decimal.to_string(target.target_weight, :normal)}
  end

  # User story (#1091, the screen half; pick J10 A):
  # As a local portfolio maintainer steering a narrower slice of my holdings,
  # I want the classification screen to read the view I picked, with the view
  # switcher I know from Wealth,
  # so that a category's positions, value, cost and result are all about the
  # same scope, and the screen says which scope that is.
  #
  # Acceptance criteria:
  # - The Wealth page's view switcher stands in a controls row under the
  #   detail head, before the plan editor; the chosen view's chip is active.
  # - Under a view, "Positions" and "Value" read the view's positions, and
  #   "Cost" and "Result" the view's category result, in EUR. Opened, a
  #   category lists those positions only, with the view's quantity.
  # - Members the view holds none of are hidden under "current positions
  #   only" and counted as "+N not in the view"; without it they are rows of
  #   quantity 0 and no value.
  # - A category the view holds none of counts 0 positions, for a count is
  #   always computable; its other figures are the quiet dash.
  # - The basis line names the view, the currency and the price rule, and no
  #   line of it starts with a "·". The excluded note follows the view.
  # - Under "Everything" the row reads every portfolio, and the hidden
  #   members are "+N without holdings".
  test "the view switcher scopes every figure in the row and names the view",
       %{conn: conn, tree: tree, view: view} = world do
    outside = held!(world)
    bond = filed!("Tern Anleihe 2031", category!(tree, "Anleihen"))
    buy!(outside, bond, quantity: "5", price: "98")
    put_quote!(bond, day(0), "99")

    page = open(conn, tree, view)

    parts = ".detail-head, .workspace-section--controls > .view-switcher, #soll-editor"

    assert page |> document() |> Floki.find(parts) |> Floki.attribute("class") ==
             ["detail-head", "view-switcher", "workspace-section soll-editor"]

    assert texts(page, ".view-switcher [aria-current]") == [view.name]

    # Kern global: Lumen alone is in the view; Corvid is held outside it and
    # Pellucid nowhere: both "not in the view", hidden.
    assert row(page, "Kern global") == %{
             positions: "1",
             value: "4,800.00",
             cost: "4,400.00",
             result: "+400.00 +9.1%",
             hidden: "+2 not in the view"
           }

    # Plattformen: Kestrel and Harborline are both in the view; Harborline's
    # cost was not paid in EUR (J10.2), so cost and result are Kestrel's.
    assert row(page, "Plattformen") == %{
             positions: "2",
             value: "9,136.36",
             cost: "5,800.00",
             result: "+1,700.00 +29.3% 1/2",
             hidden: ""
           }

    assert row(page, "Wachstum") == %{
             positions: "3",
             value: "13,936.36",
             cost: "10,200.00",
             result: "+2,100.00 +20.6% 2/3",
             hidden: "+2 not in the view"
           }

    assert row(page, "Anleihen") == %{
             positions: "0",
             value: "—",
             cost: "—",
             result: "—",
             hidden: "+1 not in the view"
           }

    # The dash is the quiet one, and a figure that is there carries none.
    for {name, dashes} <- [{"Anleihen", 3}, {"Plattformen", 0}, {"Unsorted", 3}] do
      assert page |> summary(name) |> texts(".cat-na") |> length() == dashes, name
    end

    assert basis(page) ==
             "View #{view.name}\u00A0· in EUR\u00A0· Result: today's composition, " <>
               "not a period return\u00A0· prices: the newer of the latest quote and " <>
               "the last own booked price"

    assert text(page, "[data-role='category-result-excluded'] .data-note__text", sep: "") ==
             "1 position is not included in “Cost” and “Result” because its cost was not " <>
               "paid in EUR: Harborline Freight Inc (Plattformen), cost 1,500.00 USD. " <>
               "It is included in “Value”."

    # Lumen with its 8 units in the view, not its 2 outside it.
    in_view = [
      {"Harborline Freight Inc", "10.00", "1,636.36"},
      {"Kestrel Systems AG", "10.00", "7,500.00"},
      {"Lumen Basis ETF", "8.00", "4,800.00"}
    ]

    assert securities(page) == in_view

    all = show_all(page)

    assert securities(all) -- in_view == [
             {"Corvid Index Fund", "0.00", "—"},
             {"Pellucid Holdings", "0.00", "—"},
             {"Tern Anleihe 2031", "0.00", "—"}
           ]

    assert %{positions: "3", value: "4,800.00", hidden: ""} = row(all, "Kern global")

    page = open(conn, tree, :everything)
    assert texts(page, ".view-switcher [aria-current]") == ["Everything"]

    # Lumen's two units outside the view count here: 10 at 600, cost 5,500.
    assert row(page, "Kern global") == %{
             positions: "2",
             value: "10,800.00",
             cost: "9,500.00",
             result: "+1,300.00 +13.7%",
             hidden: "+1 without holdings"
           }

    assert %{positions: "4", value: "19,936.36", cost: "15,300.00"} = row(page, "Wachstum")

    assert row(page, "Anleihen") == %{
             positions: "1",
             value: "495.00",
             cost: "490.00",
             result: "+5.00 +1.0%",
             hidden: ""
           }

    assert basis(page) =~ ~r/^View Everything\x{00A0}· in EUR\x{00A0}· /u

    assert securities(page) == [
             {"Corvid Index Fund", "20.00", "4,800.00"},
             {"Harborline Freight Inc", "10.00", "1,636.36"},
             {"Kestrel Systems AG", "10.00", "7,500.00"},
             {"Lumen Basis ETF", "10.00", "6,000.00"},
             {"Tern Anleihe 2031", "5.00", "495.00"}
           ]
  end

  # User story (#1091, both directions):
  # As the operator who also asks the agent,
  # I want the classification screen to show what the API answers for the
  # same scope,
  # so that the agent and I never read two different results for one view.
  #
  # Acceptance criteria:
  # - Under a view, each category's cost, result and percentage on the
  #   screen are exactly the invested, result_abs and result_pct of GET
  #   /api/v1/views/:view_id/category-results, for every category it
  #   reports a cost for, and the note names exactly its excluded_members.
  # - Under "Everything", the same holds against GET /api/v1/category-results.
  test "the screen shows what the API's category-result read answers for the same scope",
       %{conn: conn, tree: tree, view: view} = world do
    held!(world)

    for {scope, read} <- [
          {view, "/api/v1/views/#{view.id}/category-results"},
          {:everything, "/api/v1/category-results"}
        ] do
      answer = api_data(read <> "?classification_id=#{tree.id}")
      page = open(conn, tree, scope)

      assert answer["base_currency"] == "EUR"
      assert basis(page) =~ "in EUR"

      assert Enum.sort(Enum.map(answer["categories"], & &1["name"])) ==
               ["Kern global", "Plattformen", "Wachstum"]

      for category <- answer["categories"] do
        summary = summary(page, category["name"])

        assert {text(summary, "[data-role='category-invested']"),
                text(summary, "[data-role='category-result'] > b"),
                text(summary, "[data-role='category-result'] > small")} ==
                 {money(category["invested"]),
                  Format.signed_decimal(Decimal.new(category["result_abs"]), 2),
                  signed_percent(category["result_pct"])},
               "#{read}: #{category["name"]}"
      end

      assert Enum.map(answer["excluded_members"], & &1["security_name"]) ==
               ["Harborline Freight Inc"]

      assert texts(page, "[data-role='category-result-excluded'] bdi") ==
               ["Harborline Freight Inc"]
    end
  end

  # Acceptance criteria (#1091, review round; the closing act of PR γ):
  # - "Unsorted" counts and values the unsorted positions the scope holds, and
  #   puts the rest in the slot the categories use: "+N not in the view", or
  #   "+N without holdings" under "Everything".
  # - With "current positions only" off every unsorted security is a row and
  #   the slot is gone. The value stays the held ones': a security no longer
  #   held is worth nothing and leaves no figure out.
  # - The slot's title is Unsorted's own (cascade layer 2): its securities are
  #   unassigned, and some were never held.
  # - The assignment nudge counts every unsorted security, which is what the
  #   row it links to shows: the visible ones plus the slot's count.
  test "Unsorted follows the scope and the toggle as a category does",
       %{conn: conn, tree: tree} = world do
    outside = outside!(world)
    [quillon, rookery, sable] = Enum.map(["Quillon", "Rookery", "Sable"], &security!/1)
    buy!(world, quillon, quantity: "3", price: "90")
    buy!(outside, rookery, quantity: "4", price: "70")
    buy!(world, sable, quantity: "2", price: "50", date: ~D[2026-01-02])
    sell!(world, sable, quantity: "2", price: "55", date: ~D[2026-01-03])
    put_quote!(quillon, day(0), "100")
    put_quote!(rookery, day(0), "75")

    in_view = [{"Quillon", "3.00", "300.00"}]
    held = in_view ++ [{"Rookery", "4.00", "300.00"}]
    unassigned = "Unassigned securities"

    for {scope, value, shown, hidden, title, all} <- [
          {world.view, "300.00", in_view, "+2 not in the view",
           "#{unassigned} with no position in this view, hidden by the filter",
           in_view ++ [{"Rookery", "0.00", "—"}, {"Sable", "0.00", "—"}]},
          {view!("Alle Konten", :all), "600.00", held, "+1 not in the view",
           "#{unassigned} with no position in this view, hidden by the filter",
           held ++ [{"Sable", "0.00", "—"}]},
          {:everything, "600.00", held, "+1 without holdings",
           "#{unassigned} without holdings, hidden by the filter",
           held ++ [{"Sable", "0.00", "—"}]}
        ] do
      row = inspect(scope)
      page = open(conn, tree, scope)

      assert %{positions: positions, value: ^value, hidden: ^hidden} = row(page, "Unsorted")
      assert {row, positions} == {row, "#{length(shown)}"}
      assert {row, securities(page, "#unsorted")} == {row, shown}

      assert {row, attribute(page, "#unsorted [data-role='without-holdings']", "title")} ==
               {row, title}

      assert text(page, "[data-role='assignment-nudge'] .data-note__text") =~
               "3 securities are in no category yet",
             row

      page = show_all(page)
      assert %{positions: "3", value: ^value, hidden: ""} = row(page, "Unsorted")
      assert {row, securities(page, "#unsorted")} == {row, all}
    end

    page = conn |> german() |> open(tree, :everything)

    assert attribute(page, "#unsorted [data-role='without-holdings']", "title") ==
             "Nicht zugeordnete Wertpapiere ohne Bestand, vom Filter ausgeblendet"
  end

  # Acceptance criteria (the closing act of PR γ, the edge-case hunter's #8):
  # - The result cell takes its sign colour from the figure as displayed
  #   (`Format.displayed_sign/2`, U2's rule): a result that reads 0.00 is
  #   unsigned and `is-flat`, never in the gain colour.
  # - Its percent is the house form, the sign and "%" glued on ("+9.1%"),
  #   as U2 and U3 made it on the Trades surfaces.
  test "a result that reads zero is flat, and the percent is glued",
       %{conn: conn, tree: tree, core: core} = world do
    level = filed!("Levelstone Fund", core)
    deposit!(world, "5000", ~D[2026-01-01])
    buy!(world, level, quantity: "10", price: "100")
    put_quote!(level, day(0), "100.0004")

    page = open(conn, tree, :everything)
    assert row(page, "Kern global").result == "0.00 0.0%"

    assert classes(summary(page, "Kern global"), "[data-role='category-result']") == [
             "cat-result",
             "is-flat"
           ]
  end

  # User story (#1091; pick J10 A):
  # As a local portfolio maintainer editing a view's target plan,
  # I want the plan editor to edit the plan of the view the screen reads,
  # with its head saying which view that is,
  # so that the plan's weights and the result beside them are about the
  # same scope, without a second picker that disagrees with the first.
  #
  # Acceptance criteria:
  # - Under a view the editor shows and saves that view's plan; the
  #   no-view plan is untouched.
  # - The head reads "Target plan" and "for view <name>" ("for view
  #   Everything" with no view).
  # - "Copy from another view…" lists the no-view plan as "Everything".
  # - An old `?soll_view=` link opens on the active view and is otherwise
  #   ignored.
  test "the plan editor edits the chosen view's plan and names the view",
       %{conn: conn, portfolio: portfolio, tree: tree, core: core, view: view} = world do
    put_targets!(world, [{core, "0.8"}])
    put_targets!(world, [{core, "0.4"}], view: view.id)

    page = open(conn, tree, view)
    assert text(page, "#soll-editor .soll-editor__head h2") == "Target plan"
    assert text(page, "[data-role='soll-editor-scope']") == "for view #{view.name}"
    assert has_element?(page, weight_field(core, "40"))
    assert has_element?(page, "#soll-copy-form option[value='total']", "Everything")

    type_weight(page, core, "45")
    assert Enum.sort(stored(portfolio, tree)) == Enum.sort([{nil, "0.8"}, {view.id, "0.45"}])

    for query <- ["view=total", "soll_view=#{view.id}"] do
      page = open(conn, tree, query)
      assert text(page, "[data-role='soll-editor-scope']") == "for view Everything", query
      assert has_element?(page, weight_field(core, "80")), query
    end
  end

  # User story (#1091; pick J10 A, "its side effect"):
  # As a local portfolio maintainer,
  # I want a view chosen on the classification screen to be the active view
  # on Wealth too,
  # so that there is one answer to "which view is active" across the app.
  #
  # Acceptance criteria:
  # - Each chip is a link to this tree with `?view=`; following it stores the
  #   choice the way Wealth's chips do (ViewScope's cookie), and Wealth then
  #   opens on that view.
  test "a chip is a navigation, and Wealth opens on the view it picked",
       %{conn: conn, tree: tree, view: view} do
    # On loopback, where the browser labels every request it sends, a choice
    # made by following the page's own links is remembered (H41).
    conn = %{conn | host: "localhost"}
    page = open(conn, tree, :everything)

    for {chip, scope} <- [{"total", :everything}, {view.id, view}] do
      assert attribute(page, "#view-switch-#{chip}", "href") == path(tree, scope)
    end

    followed = get(conn, path(tree, view))
    assert remembered(followed, "portfolixir_view") == "#{view.id}"

    wealth = followed |> recycle() |> open("/portfolio")
    assert has_element?(wealth, "#view-switch-#{view.id}.is-active")
  end

  # User story (#1091, review round; the coordinator's decision):
  # As a local portfolio maintainer,
  # I want a dot on a chip of the classification screen to mean that this
  # tree has a plan for that view: the plan the editor below would show,
  # active or draft,
  # so that the dot and the editor never contradict each other.
  #
  # Acceptance criteria:
  # - A view whose only plan for this tree is a draft carries the dot, and
  #   its editor shows the draft; without the draft it loses the dot.
  # - A view with a cash target, or with another tree's plan, carries none.
  # - "Everything" carries the dot when this tree has a no-view plan.
  test "a dot marks the views in which this tree has a plan the editor shows",
       %{conn: conn, portfolio: portfolio, tree: tree, core: core, view: view} = world do
    drafted = view!("Sparplan", :all)
    put_targets!(world, [{core, "0.7"}])

    # Sparplan: an active plan, duplicated into a draft, then the active
    # version deleted: the draft is the plan the editor shows.
    put_targets!(world, [{core, "0.3"}], view: drafted.id)
    [active] = Targets.list_plans(portfolio.id, classification_id: tree.id, view: drafted.id)
    {:ok, _draft} = Targets.duplicate_plan(@owner, active.id)
    {:ok, _} = Targets.delete_plan_version(@owner, active.id)

    :ok = Targets.set_cash_target(@owner, portfolio.id, "0.1", view: view.id)
    put_targets!(world, [{category!(tree!("Anders"), "Anders 1"), "1"}], view: view.id)

    page = open(conn, tree, :everything)
    dots = &(&1 |> document() |> Floki.find("[data-has-plan]") |> Floki.attribute("id"))
    assert dots.(page) == ["view-switch-total", "view-switch-#{drafted.id}"]

    page = open(conn, tree, drafted)
    assert has_element?(page, weight_field(core, "30"))

    press(page, "delete_soll_plan")
    assert text(page, "#classifications-result-status .data-note__body") =~ "Draft deleted"
    assert stored(portfolio, tree) == [{nil, "0.7"}]
    assert dots.(page) == ["view-switch-total"]

    page = open(conn, tree, view)
    refute has_element?(page, "#soll-plan-form")
    assert text(page, "[data-role='soll-empty'] p.hint") == "No plan for this view."
  end

  # Acceptance criteria (#1091; the I/O matrix's last rows):
  # - A view deleted while the page reads it degrades the screen to
  #   "Everything" with Wealth's notice, never a crash.
  test "a view deleted while the page reads it degrades to Everything",
       %{conn: conn, tree: tree, view: view} = world do
    held!(world)
    page = open(conn, tree, view)

    {:ok, _} = Buckets.delete_view(@owner, view)
    render_patch(page, "/classifications/#{tree.id}")
    # The first answer degrades the page and starts both reads again.
    settle(page)

    assert text(page, "[data-role='view-gone-notice']") ==
             "The selected view no longer exists — showing Everything."

    assert has_element?(page, "#view-switch-total.is-active")
    refute has_element?(page, "#view-switch-#{view.id}")
    assert basis(page) =~ "View Everything"
    assert row(page, "Kern global").positions == "2"
  end

  # Acceptance criteria (#1091, review round):
  # - A view deleted after the page loaded is noticed before a write of its
  #   plan or its cash target: the screen degrades to "Everything" with
  #   Wealth's notice and writes nothing, neither to the gone view nor to
  #   Everything.
  # - The write answers with a refusal that names the view and says nothing
  #   was written, beside the notice (the closing act of PR γ): the typed
  #   weights gave way to Everything's plan, and a muted hint alone did not
  #   say they were lost. It is brought into view and focused (#945).
  test "a plan write under a view deleted meanwhile writes nothing and says so",
       %{conn: conn, portfolio: portfolio, tree: tree, core: core} = world do
    put_targets!(world, [{core, "0.8"}])

    save_cash = fn page ->
      page |> form("#soll-view-cash-form", %{"cash_target" => "5"}) |> render_submit()
    end

    for {row, reader, planned?, act, refusal} <- [
          {"Save plan", conn, true, &type_weight(&1, core, "45"),
           &"The view “#{&1}” was deleted meanwhile; nothing was saved."},
          {"Save cash target", conn, true, save_cash,
           &"The view “#{&1}” was deleted meanwhile; nothing was saved."},
          {"Create plan", conn, false, &press(&1, "create_soll_plan"),
           &"The view “#{&1}” was deleted meanwhile; no plan was created."},
          {"Create plan, in German", german(conn), false, &press(&1, "create_soll_plan"),
           &"Die Ansicht „#{&1}“ wurde inzwischen gelöscht; es wurde kein Plan angelegt."},
          {"Delete plan", conn, true, &press(&1, "delete_soll_plan"),
           &"The view “#{&1}” was deleted meanwhile; nothing was deleted."}
        ] do
      view = view!("Ruhestand", :all)
      if planned?, do: put_targets!(world, [{core, "0.4"}], view: view.id)

      page = open(reader, tree, view)
      {:ok, _} = Buckets.delete_view(@owner, view)
      act.(page)

      assert {row, refusal(page)} == {row, refusal.(view.name)}
      assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
      assert has_element?(page, "[data-role='view-gone-notice']"), row
      assert has_element?(page, "#view-switch-total.is-active"), row

      assert {row, stored(portfolio, tree)} == {row, [{nil, "0.8"}]}
      assert {row, Targets.get_cash_target(portfolio.id)} == {row, nil}
    end
  end

  # Acceptance criteria (#1091, review round): a view that matches no
  # accounts says so, in Wealth's words, instead of leaving every row "—"
  # without a reason.
  test "a view that matches no accounts says so", %{conn: conn, tree: tree, view: view} do
    empty = view!("Nichts", [bucket!("Leer")])
    notice = "[data-role='view-matches-nothing']"

    assert conn |> open(tree, empty) |> text(notice) ==
             "This view matches no accounts — its included buckets are empty or no longer " <>
               "assigned. Edit the view under Views or tag accounts into its buckets."

    refute conn |> open(tree, view) |> has_element?(notice)
  end

  # Acceptance criteria (#1091): the scoped reads start with the tree they
  # read, so a tree that is gone says so and starts none.
  test "a tree that is gone says so and reads nothing", %{conn: conn, tree: tree, view: view} do
    {:ok, _} = Classifications.delete_classification(@owner, tree)

    page = open(conn, tree, view)
    assert text(page, ".workspace-page [role='alert']") == "Classification not found"
  end

  # User story (#1091, G2 of the review round; Sprint 37 L3, #1532, R-028):
  # As the operator who opens a built-in tree to plan on it,
  # I want the page to read the view as my own trees do and to say, where the
  # plan editor would stand, that such a plan is written over the API or by the
  # agent,
  # so that the missing editor is explained and I know the way.
  #
  # Acceptance criteria:
  # - A built-in tree has the switcher and the scoped figures, and neither the
  #   editor nor the view's cash row, which belongs to it.
  # - It carries the sentence naming the API and `portfolixir.targets.set` in
  #   the editor's place; a custom tree carries the editor and no sentence.
  test "a built-in tree reads the view and says where its plan is written",
       %{conn: conn, view: view} = world do
    held!(world)
    :ok = Targets.set_cash_target(@owner, world.portfolio.id, "0.05", view: view.id)
    :ok = Classifications.ensure_builtins()
    currency = Classifications.get_classification_by_key("currency")
    page = open(conn, currency, view)

    assert has_element?(page, ".workspace-section--controls #view-switch-#{view.id}.is-active")
    refute has_element?(page, "#soll-editor")
    refute has_element?(page, "#soll-view-cash-form")

    assert text(page, "[data-role='builtin-plan-note']") ==
             "A target plan on a built-in tree is written over the API or by the agent " <>
               "(portfolixir.targets.set)."

    # In the view: Kestrel and Lumen's 8 units; Corvid and Pellucid are not.
    assert %{positions: "2", value: "12,300.00", cost: "10,200.00", hidden: "+2 not in the view"} =
             row(page, "EUR – Euro")

    assert %{positions: "3", value: "18,300.00", hidden: "+1 without holdings"} =
             conn |> open(currency, :everything) |> row("EUR – Euro")

    page = open(conn, world.tree, view)
    assert has_element?(page, "#soll-editor #soll-view-cash-form")
    refute has_element?(page, "[data-role='builtin-plan-note']")
  end

  # Board 10 (review round, design), read in the stylesheet:
  # - The "+N not in the view" suffix sits beside the name and drops under it;
  #   it never cuts the name to an ellipsis. The name cell wraps at every
  #   width, not only on the phone, and the swatch keeps its size.
  # - The dash of a figure that cannot be computed is muted, at weight 400,
  #   never at the figures' weight.
  test "the name cell wraps its suffix at every width, and the dash is quiet" do
    css = File.read!("priv/static/app.css")
    top_level = Regex.replace(~r/@media[^{]*(\{(?:[^{}]++|(?1))*\})/, css, "")

    assert top_level =~
             ~r/\.cat-summary \.cat-name\s*\{[^}]*flex-wrap:\s*wrap;[^}]*row-gap:\s*0;/s

    assert top_level =~ ~r/\.cat-summary \.cat-swatch\s*\{[^}]*flex:\s*none;/s

    assert css =~
             ~r/\n\.cat-summary \.cat-na \{\n  color: var\(--color-text-muted\);\n  font-weight: 400;\n\}/
  end

  # User story (#1091, found while drawing; pick J10 A):
  # As a German-speaking maintainer,
  # I want the classification screen to name the scope in the words every
  # other screen uses,
  # so that "Ansicht" and "Alles" mean one thing across the app.
  #
  # Acceptance criteria:
  # - The editor's head reads "Soll-Plan" and "für Ansicht Langfrist", its
  #   button for a view without a plan "Plan anlegen", the basis line
  #   "Ansicht Langfrist · in EUR · …", the hidden count "+2 nicht in der
  #   Ansicht".
  # - Nothing on the classification screen says "Sicht" or "Gesamt".
  test "the German screen says Ansicht and Alles, never Sicht or Gesamt",
       %{conn: conn, tree: tree, core: core, view: view} = world do
    put_targets!(world, [{core, "0.6"}])
    for name <- ["Corvid Index Fund", "Pellucid Holdings"], do: filed!(name, core)

    page = conn |> german() |> open(tree, view)

    assert text(page, "#soll-editor .soll-editor__head h2") == "Soll-Plan"
    assert text(page, "[data-role='soll-editor-scope']") == "für Ansicht #{view.name}"
    assert text(page, "button[phx-click='create_soll_plan']") == "Plan anlegen"

    assert basis(page) ==
             "Ansicht #{view.name}\u00A0· in EUR\u00A0· Ergebnis: heutige Zusammensetzung, " <>
               "keine Periodenrendite\u00A0· Kurse: der neuere aus letztem Kurs und letztem " <>
               "eigenen Buchungspreis"

    assert row(page, "Kern global").hidden == "+2 nicht in der Ansicht"

    assert texts(page, "select[name='copy_from'] option") == ["— Ansicht wählen —", "Alles"]

    detail = text(page, ".classifications-detail")
    assert detail =~ "Aus anderer Ansicht übernehmen…"
    refute detail =~ ~r/\b(Sicht|Gesamt)\b/u
  end
end
