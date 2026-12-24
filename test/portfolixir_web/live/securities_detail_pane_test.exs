defmodule PortfolixirWeb.SecuritiesDetailPaneTest do
  # The pane beside the securities list: how it opens, grows and closes, its
  # row of tabs, the line under its title that says how the position counts,
  # and the Classifications tab. What the other tabs show is a file each. Every
  # name and figure is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      delivery!: 6,
      put_quote!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Classifications
  alias Portfolixir.Clock

  @tabs ~w(overview chart transactions trades quotes holdings classifications research news
           predictions events)

  defp arbolia!, do: create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")

  defp click(view, selector), do: view |> element(selector) |> render_click()

  # The panels the pane holds: only the selected tab's is in the document.
  defp panels(view),
    do: view |> document() |> Floki.attribute("#security-detail-pane [role='tabpanel']", "id")

  defp selected_tabs(view),
    do: texts(view, "#detail-pane-tabs [role='tab'][aria-selected='true']")

  # User story (resizable split workspace; the row's link):
  # As a local portfolio maintainer,
  # I want the securities list to use the whole workspace until I pick a row,
  # and the picked security to open beside it under an address of its own,
  # so that the list stays dense for scanning and I keep its context while I
  # read one security.
  #
  # Acceptance criteria:
  # - Without a selection there is no pane and no splitter.
  # - A row's name links to /securities/:id; the click patches there, marks
  #   the row and opens the pane.
  # - The pane's close control goes back to the list alone.
  test "a row opens the pane beside the list, its close control leaves the list alone",
       %{conn: conn} do
    arbolia = arbolia!()
    row = "tr#security-row-#{arbolia.id}"
    view = open(conn, "/securities")

    alone = fn ->
      assert has_element?(view, "#securities-workspace.securities-workspace--list-only")
      assert has_element?(view, "#securities-list-pane #securities-table")
      refute has_element?(view, "#securities-detail-splitter")
      refute has_element?(view, "#security-detail-pane")
      refute has_element?(view, "#{row}.is-selected")
    end

    alone.()

    click(view, "#{row} a[href='/securities/#{arbolia.id}']")
    assert_patched(view, "/securities/#{arbolia.id}")
    assert has_element?(view, "#{row}.is-selected")
    assert text(view, "#security-detail-pane h2") == "Arbolia Inc."

    click(view, "#detail-pane-close")
    assert_patched(view, "/securities")
    alone.()
  end

  # User story (resizable split workspace):
  # As a local portfolio maintainer,
  # I want a security's address to open it in a resizable split workspace,
  # so that a link leads to the security and I keep the list beside it.
  #
  # Acceptance criteria:
  # - The address renders the list, the separator and the pane, and marks the
  #   security's row.
  # - The separator says it divides horizontally and names the list as what it
  #   resizes; its height is kept in the browser under a stable key.
  test "a security's address opens its pane beside the list, a separator between them",
       %{conn: conn} do
    arbolia = arbolia!()
    create_security!(name: "Borealis Corp.", ticker: "BORL")
    view = open(conn, "/securities/#{arbolia.id}")

    assert has_element?(view, "#securities-workspace.securities-workspace--split")

    # The list's row and its phone row.
    assert view |> document() |> Floki.attribute("#securities-list-pane .is-selected", "id") ==
             ["security-row-#{arbolia.id}", "security-phone-#{arbolia.id}"]

    assert text(view, "#security-detail-pane h2") == "Arbolia Inc."

    for {name, value} <- [
          {"role", "separator"},
          {"aria-orientation", "horizontal"},
          {"aria-controls", "securities-list-pane"},
          {"phx-hook", "SecuritySplitPane"},
          {"data-target", "securities-list-pane"},
          {"data-storage-key", "securities.detailSplitHeight"}
        ],
        do: assert(attribute(view, "#securities-detail-splitter", name) == value, name)

    assert has_element?(view, "#securities-list-pane")
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to expand the security's pane to the whole window,
  # so that I can read it with the most room for its chart.
  #
  # Acceptance criteria:
  # - The control in the pane's head switches full width on and off, and its
  #   name says which of the two it does.
  # - The Escape key does not close the pane: no key is bound on it.
  # - The close control works at full width too.
  test "the pane goes to full width and back, and closes from there by its control alone",
       %{conn: conn} do
    arbolia = arbolia!()
    view = open(conn, "/securities/#{arbolia.id}")
    toggle = "#detail-pane-fullscreen-toggle"

    state = fn ->
      {"detail-pane--fullscreen" in classes(view, "#security-detail-pane"),
       attribute(view, toggle, "aria-label")}
    end

    assert state.() == {false, "Maximize"}
    click(view, toggle)
    assert state.() == {true, "Exit fullscreen"}
    click(view, toggle)
    assert state.() == {false, "Maximize"}

    click(view, toggle)
    refute view |> element("#security-detail-pane") |> render() =~ "phx-window-key"
    click(view, "#detail-pane-close")
    refute has_element?(view, "#security-detail-pane")
  end

  # User story (#837, plan D-3, pick E4 = variant A of board
  # ux-design-2026-09-20/05-detail-tablist; the level: #668, DESIGN.md →
  # Components → Tabs):
  # As a local portfolio maintainer moving through the pane by keyboard or
  # with a screen reader,
  # I want the tab row to be one tab stop that I walk with the arrow keys,
  # so that "tab 2 of 11" is followed by an Arrow Right that does something,
  # and eleven tab stops no longer stand between me and the panel.
  #
  # Acceptance criteria:
  # - The row is a tablist of the second level; each tab is a `tab`.
  # - `tabindex="0"` sits on the selected tab, `"-1"` on the others; the stop
  #   moves with the selection. `aria-selected` is the string "true"/"false".
  # - `aria-controls` sits only on the selected tab and names a panel that
  #   exists; the other panels are not in the document.
  # - The row carries the `DetailTabs` hook, which handles Arrow Left/Right
  #   (wrapping) and Home/End.
  test "the tab row is one tab stop that follows the selection", %{conn: conn} do
    arbolia = arbolia!()
    view = open(conn, "/securities/#{arbolia.id}?tab=chart")

    row = "nav#detail-pane-tabs[role='tablist'][phx-hook='DetailTabs'][data-tab-level='2']"
    assert has_element?(view, row)

    stops = fn ->
      for tab <- view |> document() |> Floki.find("#detail-pane-tabs [role='tab']") do
        List.to_tuple(
          for name <- ~w(phx-value-tab tabindex aria-selected aria-controls),
              do: tab |> Floki.attribute(name) |> List.first()
        )
      end
    end

    one_stop_at = fn selected ->
      for tab <- @tabs do
        if tab == selected,
          do: {tab, "0", "true", "detail-tab-panel-#{tab}"},
          else: {tab, "-1", "false", nil}
      end
    end

    assert stops.() == one_stop_at.("chart")
    assert panels(view) == ["detail-tab-panel-chart"]

    click(view, "#detail-tab-quotes")
    assert stops.() == one_stop_at.("quotes")
    assert panels(view) == ["detail-tab-panel-quotes"]
  end

  test "the DetailTabs hook walks the row with the arrow keys, Home and End" do
    hook =
      "lib/portfolixir_web/layout_view.ex"
      |> File.read!()
      |> String.split("Hooks.DetailTabs")
      |> Enum.at(1)
      |> String.split("Hooks.")
      |> hd()

    for key <- ~w(ArrowRight ArrowLeft Home End) do
      assert hook =~ ~s("#{key}"), "the DetailTabs hook does not handle #{key}"
    end

    # Automatic activation: the focused tab is selected, so the stop and
    # the selection never disagree after the server patch.
    assert hook =~ "focus()"
    assert hook =~ "click()"
    assert hook =~ "preventDefault()"
  end

  # User story:
  # As a local portfolio maintainer,
  # I want detail tab clicks to show immediate loading feedback,
  # so that chart or transaction loading never feels like a dead click.
  #
  # Acceptance criteria:
  # - Tab controls dispatch a LiveView click event so the client receives
  #   the built-in `phx-click-loading` state immediately.
  # - The compact app stylesheet defines a visible loading state for tabs.
  test "a tab shows that it is loading while its panel is on the way", %{conn: conn} do
    view = open(conn, "/securities/#{arbolia!().id}")

    assert has_element?(
             view,
             "#detail-tab-chart[phx-click='select_detail_tab'][phx-value-tab='chart']"
           )

    css = File.read!("priv/static/app.css")
    assert css =~ ".detail-pane-tab.phx-click-loading"
    assert css =~ "cursor: progress"
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the selected tab in the address,
  # so that a link and a reload open the same tab.
  #
  # Acceptance criteria:
  # - Without a tab the address opens the Overview; `?tab=` opens that tab.
  # - An unknown value opens the Overview; no atom is made from it.
  test "the address names the tab that opens", %{conn: conn} do
    arbolia = arbolia!()

    for {query, tab, label} <- [
          {"", "overview", "Overview"},
          {"?tab=transactions", "transactions", "Transactions"},
          {"?tab=__bogus__", "overview", "Overview"}
        ] do
      view = open(conn, "/securities/#{arbolia.id}#{query}")
      row = "the address with #{inspect(query)}"
      assert selected_tabs(view) == [label], row
      assert panels(view) == ["detail-tab-panel-#{tab}"], row
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a click on a tab to swap the panel and to name the tab in the
  # address, on a German page too,
  # so that I read one part of a security at a time and can come back to it.
  test "a click on a tab swaps the panel and names the tab in the address", %{conn: conn} do
    arbolia = arbolia!()

    clicks = [
      {"chart", "?tab=chart", "Chart", "Diagramm"},
      {"transactions", "?tab=transactions", "Transactions", "Transaktionen"},
      {"trades", "?tab=trades", "Trades", "Trades"},
      {"overview", "", "Overview", "Übersicht"}
    ]

    english = open(conn, "/securities/#{arbolia.id}")
    german = conn |> german() |> open("/securities/#{arbolia.id}")

    for {tab, query, en, de} <- clicks, {view, label} <- [{english, en}, {german, de}] do
      view |> element("#detail-pane-tabs [role='tab']", label) |> render_click()
      assert_patched(view, "/securities/#{arbolia.id}#{query}")
      assert selected_tabs(view) == [label], label
      assert panels(view) == ["detail-tab-panel-#{tab}"], label
    end
  end

  # User story:
  # As a local portfolio maintainer opening a security that has nothing
  # booked or quoted yet,
  # I want a tab without rows to say so,
  # so that an empty panel does not read as one that failed to load.
  test "a tab without rows says what is missing", %{conn: conn} do
    arbolia = arbolia!()

    for {tab, sentence} <- [
          {"transactions", "No transactions for this security yet."},
          {"holdings", "No open positions for this security in any depot."},
          {"quotes", "No price history yet for the selected range."}
        ] do
      view = open(conn, "/securities/#{arbolia.id}?tab=#{tab}")
      assert text(view, "#detail-tab-panel-#{tab} .detail-tab-empty") == sentence, tab
    end
  end

  # User story (#406):
  # As a local portfolio maintainer,
  # I want the security's pane to state whether the position is counted in
  # the portfolio totals and, if not, why, by the price rules the totals use,
  # so that the pane and the portfolio page never contradict each other about
  # whether a price exists.
  #
  # Acceptance criteria:
  # - A held security with a price and no exchange rate to EUR states the
  #   price in its own currency and the missing rate; without any price it
  #   says that none is known. Neither is counted.
  # - One priced by the last own trade alone is counted, and says so.
  # - One valued by a current quote, and one nobody holds, show no line.
  test "the line under the title says how the position counts", %{conn: conn} do
    world = base_world()

    rows = [
      {"a quote without an exchange rate", "USD",
       fn security ->
         delivery!(world, "inbound_delivery", security, "5", ~D[2026-01-05], currency_code: "USD")
         put_quote!(security, ~D[2026-06-01], "120")
       end,
       [
         "Not counted in the portfolio totals — latest price 120.00 USD is known, but no " <>
           "exchange rate to EUR is stored. Sync exchange rates to include it."
       ]},
      {"no price at all", "EUR",
       &delivery!(world, "inbound_delivery", &1, "3", ~D[2026-01-05], []),
       [
         "Not counted in the portfolio totals — no price is known for this security (no quote " <>
           "and no own trade)."
       ]},
      {"an own trade and no quote", "EUR",
       &buy!(world, &1, quantity: "2", price: "30", date: ~D[2026-01-02]),
       [
         "No current quote — counted in the portfolio totals at the last own trade price of " <>
           "30.00 EUR (2026-01-02)."
       ]},
      {"a quote of today", "EUR",
       fn security ->
         buy!(world, security, quantity: "8", price: "100")
         put_quote!(security, Clock.today(), "110")
       end, []},
      {"held by nobody", "EUR", fn _security -> :ok end, []}
    ]

    for {name, currency, book, lines} <- rows do
      security = create_security!(name: "Co #{name}", ticker: nil, currency: currency)
      book.(security)
      view = open(conn, "/securities/#{security.id}")

      assert texts(view, "#security-detail-pane [data-role='detail-valuation-status']", sep: "") ==
               lines,
             name
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to put a security into a category of my own trees from its pane,
  # also into one that does not exist yet,
  # so that I close a gap in a classification while I read the security.
  describe "the Classifications tab" do
    defp assignments(tree), do: stored(tree).assignments

    defp stored(tree),
      do: Enum.find(Classifications.list_trees(), &(&1.classification.id == tree.id))

    defp choose(view, tree, value) do
      view
      |> element("form#sc-form-#{tree.id}")
      |> render_change(%{"classification_id" => "#{tree.id}", "category_id" => value})
    end

    test "a category is assigned and cleared, a value that is no id changes nothing",
         %{conn: conn} do
      arbolia = arbolia!()
      strategy = tree!("Strategy")
      core = category!(strategy, "Core")
      view = open(conn, "/securities/#{arbolia.id}?tab=classifications")

      form = "form#sc-form-#{strategy.id}"
      assert attribute(view, "#{form} select", "aria-label") == "Strategy"
      assert texts(view, "#{form} option") == ["— Unassigned —", "Core", "➕ New category…"]

      choose(view, strategy, "#{core.id}")
      assert assignments(strategy) == [%{security_id: arbolia.id, category_id: core.id}]
      assert text(view, "#{form} option[selected]") == "Core"

      choose(view, strategy, "not-a-number")
      assert assignments(strategy) == [%{security_id: arbolia.id, category_id: core.id}]

      choose(view, strategy, "")
      assert assignments(strategy) == []
      assert text(view, "#{form} option[selected]") == "— Unassigned —"
    end

    test "a new category is created and assigned in one go", %{conn: conn} do
      arbolia = arbolia!()
      strategy = tree!("Strategy")
      view = open(conn, "/securities/#{arbolia.id}?tab=classifications")

      choose(view, strategy, "__new__")
      view |> form("form.sc-new-category", %{"name" => "Core"}) |> render_submit()

      assert %{categories: [%{name: "Core"} = core], assignments: assignments} = stored(strategy)
      assert assignments == [%{security_id: arbolia.id, category_id: core.id}]
      refute has_element?(view, "form.sc-new-category")
    end
  end
end
