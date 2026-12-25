defmodule PortfolixirWeb.ClassificationTreeRowsTest do
  # The rows of a classification's tree (`/classifications/:id`): what a
  # category's row and a security's row show of the holdings and of the
  # category result. How that result adds up its members is
  # test/portfolixir/portfolios/category_result_test, the words of the note on
  # the members left out components/category_excluded_note_test, a view's figures
  # classifications_view_scope_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      delivery!: 5,
      deliver_untraded!: 3,
      deposit!: 3,
      deposit!: 4,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.ClassificationPage, only: [show_all: 1, tree_row: 2, tree_row_node: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      money: 1,
      node!: 2,
      open: 2,
      settle: 1,
      text: 2,
      text: 3,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  setup do
    world = base_world()
    deposit!(world, "100000", ~D[2026-01-01])
    Map.put(world, :tree, tree!("Strategy"))
  end

  # A security bought for `price` a share and quoted at `quote` today, or not
  # at all; one no rule can value was delivered in, never traded or quoted.
  defp bought!(world, name, quantity, price, quote \\ nil, opts \\ []) do
    security = security!(name)
    buy!(world, security, [quantity: quantity, price: price] ++ opts)
    if quote, do: put_quote!(security, day(0), quote)
    security
  end

  defp unpriced!(world, name) do
    security = security!(name)
    deliver_untraded!(world, security, "3")
    security
  end

  defp security!(name, opts \\ []),
    do: create_security!([name: name, ticker: nil] ++ opts)

  defp filed!(tree, name, securities) do
    category = category!(tree, name)
    for security <- securities, do: assign!(security, category)
    category
  end

  defp open_tree(conn, tree), do: open(conn, path(tree))
  defp path(tree), do: "/classifications/#{tree.id}"

  # The basis line's sentence, its no-break spaces kept, without the tooltip.
  defp basis(page), do: text(page, "[data-role='category-result-basis'] > span", sep: "")
  defp about_the_result(page), do: text(page, "[data-role='category-result-info'] p")

  # A security's row in the tree.
  defp row(%{id: id}), do: "li[data-role='security-row'][data-security-id='#{id}']"

  # User story (#805, review C8, variant A, picked 2026-09-14; #712, ADR-0041):
  # As a local portfolio maintainer reading a classification tree,
  # I want the figures of a category's row in named columns under one head,
  # Positions, Value, Cost and Result, with an empty category showing "—" and
  # the hidden-positions count as a muted suffix of the name,
  # so that a row reads as a table line, and "how is my Core doing?" is
  # answered where its positions stand.
  #
  # Acceptance criteria:
  # - Until the holdings and the result have landed the figures are dashes, not
  #   a zero that would read as "worth nothing", and the tree is busy.
  # - The row counts and adds the members held today; "Current positions only"
  #   off shows the others too, and the "+N without holdings" beside the name
  #   goes.
  # - The cost leaves out the buys' fees and taxes, and the line's ⓘ says so
  #   (#1212); the percentage is the result over the cost.
  # - A category without a member counts 0, for a count is always computable;
  #   its other figures are dashes.
  # - The basis line names the scope, the currency and that the figures are
  #   about today's composition, and no line of it starts with a "·".
  # - With no member left out there is no note and no all-clear (UX-DR2).
  test "a category's row counts and adds its held members under the tree's head",
       %{conn: conn, tree: tree} = world do
    active = bought!(world, "Active ETF", "10", "100", "110", fees: "2.00", taxes: "0.50")
    sold = bought!(world, "Sold ETF", "5", "50")
    sell!(world, sold, quantity: "5", price: "60", date: ~D[2026-01-03])
    filed!(tree, "Core", [active, sold])
    filed!(tree, "Empty", [])

    # The first drawing, before any read has answered.
    {:ok, page, first} = live(conn, path(tree))
    assert %{value: "—", cost: "—", result: "—"} = tree_row(first, "Core")
    assert attribute(first, "section.tree", "aria-busy") == "true"

    page = settle(page)
    assert attribute(page, "section.tree", "aria-busy") == nil
    assert text(page, "[data-role='tree-head']") == "Category Positions Value Cost Result"

    assert tree_row(page, "Core") == %{
             positions: "1",
             value: "1,100.00",
             cost: "1,000.00",
             result: "+100.00 +10.0%",
             hidden: "+1 without holdings"
           }

    assert tree_row(page, "Empty") == %{
             positions: "0",
             value: "—",
             cost: "—",
             result: "—",
             hidden: ""
           }

    # The count is a suffix of the name, not a figure of its own.
    assert has_element?(page, ".cat-name [data-role='without-holdings']")

    assert basis(page) ==
             "View Everything\u00A0· in EUR\u00A0· Result: today's composition, not a period " <>
               "return\u00A0· prices: the newer of the latest quote and the last own booked price"

    assert about_the_result(page) ==
             "Cost and result cover the positions filed here today, in EUR — a statement about " <>
               "the current composition, not a period return. Cost is what the shares cost " <>
               "without the buys' fees and taxes, so the result is before them; a closed " <>
               "trade's cost includes them. A position whose cost was not paid in EUR is left " <>
               "out of both and named above; “Value” still counts it when it has a value."

    refute has_element?(page, "[data-role='category-result-excluded']")
    assert texts(page, "#{row(active)} .row-name") == ["Active ETF"]
    refute has_element?(page, row(sold))

    all = show_all(page)
    assert %{positions: "2", value: "1,100.00", hidden: ""} = tree_row(all, "Core")
    assert text(all, "#{row(sold)} [data-role='security-quantity']") == "0.00 units"

    # On a German page.
    page = conn |> german() |> open_tree(tree)

    assert text(page, "[data-role='tree-head']") ==
             "Kategorie Positionen Wert Einstand Ergebnis"

    assert tree_row(page, "Core") == %{
             positions: "1",
             value: "1.100,00",
             cost: "1.000,00",
             result: "+100,00 +10,0%",
             hidden: "+1 ohne Bestand"
           }

    assert basis(page) ==
             "Ansicht Alles\u00A0· in EUR\u00A0· Ergebnis: heutige Zusammensetzung, keine " <>
               "Periodenrendite\u00A0· Kurse: der neuere aus letztem Kurs und letztem eigenen " <>
               "Buchungspreis"

    assert about_the_result(page) =~
             "Der Einstand ist, was die Anteile ohne Gebühren und Steuern der Käufe " <>
               "gekostet haben, das Ergebnis also vor ihnen; der Einstand eines " <>
               "abgeschlossenen Trades enthält sie."
  end

  # User story (#1048, pick J10.2 A; #1368, plan R3; ADR-0041 §1 and §4):
  # As a local portfolio maintainer reading a category's cost and result,
  # I want the row to add the members that have both, in EUR, and to say how
  # many those are,
  # so that a partial sum never reads as a complete one and a loss never
  # reads as a gain.
  #
  # Acceptance criteria:
  # - A member without a quote counts at its last own trade price.
  # - A member no rule can value, and one whose cost was not paid in EUR, are
  #   in neither figure, and the row says how many of its members are ("1/2");
  #   the value still counts the one paid in USD.
  # - The result carries its sign in the text, not only in the colour
  #   (UX-DR7); the colour follows the figure as displayed, so one that reads
  #   0.00 is unsigned and flat (`Format.displayed_sign/2`).
  test "a category's result adds the members it can and takes its sign from what it shows",
       %{conn: conn, tree: tree} = world do
    traded = bought!(world, "Traded AG", "10", "40")
    buy!(world, traded, quantity: "10", price: "50", date: ~D[2026-02-02])

    filed!(tree, "Trade price", [bought!(world, "Quoted ETF", "10", "100", "110"), traded])

    filed!(tree, "Unpriced", [
      bought!(world, "Losing AG", "10", "100", "80"),
      unpriced!(world, "Dark AG")
    ])

    filed!(tree, "Foreign", [bought!(world, "Kestrel AG", "10", "580", "750"), paid_in_dollars!()])

    filed!(tree, "Level", [bought!(world, "Levelstone Fund", "10", "100", "100.0004")])

    page = open_tree(conn, tree)

    for {category, value, cost, result, tone} <- [
          {"Trade price", "2,100.00", "1,900.00", "+200.00 +10.5%", "is-positive"},
          {"Unpriced", "800.00 without 1 position", "1,000.00", "-200.00 -20.0% 1/2",
           "is-negative"},
          {"Foreign", "9,136.36", "5,800.00", "+1,700.00 +29.3% 1/2", "is-positive"},
          {"Level", "1,000.00", "1,000.00", "0.00 0.0%", "is-flat"}
        ] do
      row = tree_row(page, category)
      assert {category, row.value, row.cost, row.result} == {category, value, cost, result}

      assert classes(tree_row_node(page, category), "[data-role='category-result']") ==
               ["cat-result", tone],
             category
    end

    # What the stylesheet's rule for a sub-figure names (read below).
    partial = "[data-role='category-result-partial']"
    assert page |> tree_row_node("Foreign") |> classes(partial) == ["cat-result-partial"]
  end

  # Ten "Harborline Freight Inc" for 1,500.00 USD in a USD portfolio, now worth
  # 1,800.00 USD, 1,636.36 EUR.
  defp paid_in_dollars! do
    dollar = base_world(name: "Dollar", currency: "USD")
    harborline = security!("Harborline Freight Inc", currency: "USD")
    deposit!(dollar, "20000", ~D[2026-01-01], currency: "USD")
    buy!(dollar, harborline, quantity: "10", price: "150", currency: "USD")
    put_quote!(harborline, day(0), "180")
    put_rate!("USD", day(-4), "1.1")
    harborline
  end

  # User story (#1119; Sprint 23, Lane I, board ux-design-2026-11-03-sprint23-i1 ③):
  # As the operator reading a classification tree, with a screen reader too,
  # I want each note that names rows left out announced as it arrives, cut to
  # two lines with its count first and its remedy in view,
  # so that I hear of it, the tree stays near the top and nothing it leaves
  # out is hidden.
  #
  # Acceptance criteria:
  # - The empty status region stands before the result has loaded; the note on
  #   the members left out lands inside it, between the basis line and the
  #   tree's head. It lists each member with its category and its cost or its
  #   reason, and says how many "Value" counts, as the rows below it do.
  # - The assignment nudge counts the securities filed nowhere and leads to
  #   them.
  # - Both are attention notes that clamp and never fold, the list and the link
  #   in their actions, not in the text.
  test "the members left out and the unsorted are named above the tree",
       %{conn: conn, tree: tree} = world do
    filed!(tree, "Core", [unpriced!(world, "Dark AG")])
    filed!(tree, "Platforms", [paid_in_dollars!()])
    bought!(world, "Loose Ends plc", "1", "50")

    region = "[role='status'][data-role='category-result-excluded-region']"
    {:ok, page, first} = live(conn, path(tree))
    refute first =~ "category-result-basis"
    assert {"div", _attrs, []} = node!(first, region)

    page = settle(page)
    note = region <> " > [data-role='category-result-excluded']"
    nudge = "[role='status'] > #assignment-nudge"

    for selector <- [note, nudge] do
      assert classes(page, selector) == [
               "data-note",
               "data-note--attention",
               "data-note--clamped"
             ]

      for control <- ~w(a button details) do
        assert texts(page, "#{selector} .data-note__text #{control}") == [], control
      end
    end

    assert text(page, note <> " .data-note__text") ==
             "2 positions are not included in “Cost” and “Result”. 1 of them is included in “Value”."

    left_out = note <> " .data-note__actions [data-role='category-result-excluded-list'] li"

    lines =
      for line <- page |> document() |> Floki.find(left_out),
          do: line |> Floki.children(include_text: false) |> Enum.map(&text(&1, sep: ""))

    assert Enum.sort(lines) == [
             ["Dark AG", "Core", "no usable price"],
             ["Harborline Freight Inc", "Platforms", "cost 1,500.00 USD, not paid in EUR"]
           ]

    parts = ~w(category-result-basis category-result-excluded tree-head)

    assert page
           |> document()
           |> Floki.find(Enum.map_join(parts, ", ", &"[data-role='#{&1}']"))
           |> Floki.attribute("data-role") == parts

    assert text(page, nudge <> " .data-note__text") ==
             "1 security is in no category yet and does not count toward the target/actual allocation."

    assert text(page, nudge <> " .data-note__actions a[href='#unsorted']") == "Unsorted"

    page = conn |> german() |> open_tree(tree)

    assert text(page, nudge <> " .data-note__text") ==
             "1 Wertpapier ist noch keiner Kategorie zugeordnet und fließt nicht in die SOLL-IST-Allokation ein."

    assert text(page, nudge <> " .data-note__actions a[href='#unsorted']") == "Nicht zugeordnet"
  end

  # User story (#1362's S2 line; Sprint 23's UAT persona on #1377; ADR-0041 §4):
  # As the operator reading a category's value beside the agent's answer,
  # I want the value of a category whose members are not all priced to be
  # the sum of the priced ones, with how many it leaves out beneath,
  # so that the screen and the category result the agent reads state the
  # same figure, and a dash means only that nothing is priced.
  #
  # Acceptance criteria:
  # - Each category reads the `current_value` that GET
  #   /api/v1/category-results reports for it, with "without N positions"
  #   beneath where it leaves some out.
  # - A parent counts the members its sub-categories leave out, too.
  # - A category with no priced member keeps the dash and no note; a
  #   category whose every member is priced has no note, also with "current
  #   positions only" off, when a sold member is listed.
  test "a category shows its priced members' sum and names what it leaves out",
       %{conn: conn, tree: tree} = world do
    filed!(tree, "Bond", [
      bought!(world, "Kestrel Treasury 2031", "10", "100", "150.37"),
      unpriced!(world, "Moorland Water Bond")
    ])

    equity =
      filed!(tree, "Equity", [
        bought!(world, "Saltmarsh Mining plc", "7", "40", "41.25"),
        unpriced!(world, "Brightwater Tools AG")
      ])

    small = category!(tree, "Small caps", parent_id: equity.id)
    assign!(unpriced!(world, "Fernhill Bonus AG"), small)

    filed!(tree, "Dormant", [unpriced!(world, "Larchmere Dormant AG")])
    sold = bought!(world, "Sold Money Fund", "1", "50")
    sell!(world, sold, quantity: "1", price: "50", date: ~D[2026-01-03])
    filed!(tree, "Cash-like", [bought!(world, "Greywell Money Fund", "2", "500", "501.10"), sold])

    answers =
      "/api/v1/category-results?classification_id=#{tree.id}"
      |> api_data()
      |> Map.fetch!("categories")
      |> Map.new(&{&1["name"], &1})

    rows = [
      {"Bond", 1, 2, "1,503.70", " without 1 position", "1.503,70 ohne 1 Position"},
      {"Equity", 1, 3, "288.75", " without 2 positions", "288,75 ohne 2 Positionen"},
      {"Cash-like", 1, 1, "1,002.20", "", "1.002,20"}
    ]

    page = open_tree(conn, tree)

    for {category, covered, members, value, left_out, _german} <- rows do
      answer = answers[category]

      assert {category, answer["covered_count"], answer["member_count"]} ==
               {category, covered, members}

      assert {category, money(answer["current_value"])} == {category, value}
      assert {category, tree_row(page, category).value} == {category, value <> left_out}
    end

    assert tree_row(page, "Dormant").value == "—"
    assert %{positions: "2", value: "1,002.20"} = page |> show_all() |> tree_row("Cash-like")

    page = conn |> german() |> open_tree(tree)

    for {category, _covered, _members, _value, _left_out, german} <- rows do
      assert {category, tree_row(page, category).value} == {category, german}
    end
  end

  # User story (the handbook's "Unsorted follows the view the same way"):
  # As the operator with a new tree, whose securities all start unsorted,
  # I want Unsorted's value to be the sum of its priced positions, with how
  # many it leaves out beneath, as every category's value is,
  # so that one delivered holding without a price does not blank the worth
  # of all the others.
  #
  # Acceptance criteria:
  # - Two unsorted holdings, one worth 120.00 and one no rule can price,
  #   read "120.00" with "without 1 position" („ohne 1 Position“) beneath.
  # - With "current positions only" off the row lists a security never held
  #   as well; it is worth nothing and is not counted as left out.
  # - Unsorted keeps the dash, and no note, where nothing it holds is
  #   priced, and where it holds nothing.
  # - The same two filed into a category read the same there.
  test "Unsorted shows its priced positions' sum and names what it leaves out",
       %{conn: conn, tree: tree} = world do
    bond = filed!(tree, "Bond", [])
    priced = bought!(world, "Kestrel Treasury 2031", "4", "25", "30")
    unpriced = unpriced!(world, "Moorland Water Bond")
    never_held = security!("Tarnside Never Held plc")

    page = open_tree(conn, tree)
    assert tree_row(page, "Unsorted").value == "120.00 without 1 position"

    all = show_all(page)
    assert texts(all, row(never_held)) != []
    assert tree_row(all, "Unsorted").value == "120.00 without 1 position"

    german = conn |> german() |> open_tree(tree)
    assert tree_row(german, "Nicht zugeordnet").value == "120,00 ohne 1 Position"

    for {row, filed, category, unsorted} <- [
          {"the priced one filed", priced, "120.00", "—"},
          {"both filed", unpriced, "120.00 without 1 position", "—"}
        ] do
      assign!(filed, bond)
      page = open_tree(conn, tree)

      assert {row, tree_row(page, "Bond").value, tree_row(page, "Unsorted").value} ==
               {row, category, unsorted}
    end
  end

  # User story (#1368, plan R3, board 02 ①c; #570; #1158, board 06 ③):
  # As a local portfolio maintainer reading a category's positions,
  # I want each row to say what its figures stand on, and to drag it into
  # another category,
  # so that I see which value is a trade price rather than a quote, and which
  # holding is debris of an import rather than a position.
  #
  # Acceptance criteria:
  # - A value at the last own trade price names it („zum Handelspreis“), one at
  #   a quote does not.
  # - A negative derived quantity is marked in words, not by colour alone
  #   (UX-DR7); a normally held one is not.
  # - The quantity has its unit word, which the phone's row shows, and the row
  #   is the drag source.
  test "a security's row names its price's source and a negative quantity",
       %{conn: conn, tree: tree} = world do
    quoted = bought!(world, "Quoted ETF", "10", "100", "110")
    traded = bought!(world, "Traded AG", "20", "50")
    doomed = security!("Doomed Co.")
    delivery!(world, "outbound_delivery", doomed, "500", ~D[2026-02-02])
    filed!(tree, "Core", [quoted, traded, doomed])

    page = open_tree(conn, tree)
    german = conn |> german() |> open_tree(tree)

    for {row, security, quantity, value, mark, menge, wert} <- [
          {"at a quote", quoted, "10.00 units", "1,100.00", [], "10,00 Stück", "1.100,00"},
          {"at its trade price", traded, "20.00 units", "at trade price 1,000.00", [],
           "20,00 Stück", "zum Handelspreis 1.000,00"},
          {"negative", doomed, "-500.00 units", "—", ["negative quantity"], "-500,00 Stück", "—"}
        ] do
      cell = &text(&1, row(security) <> " [data-role='security-#{&2}']")

      assert {row, cell.(page, "quantity"), cell.(page, "value")} == {row, quantity, value}
      assert {row, cell.(german, "quantity"), cell.(german, "value")} == {row, menge, wert}
      assert {row, texts(page, row(security) <> " [data-role='negative-holding']")} == {row, mark}

      assert {row, attribute(page, row(security), "draggable"),
              attribute(page, row(security), "data-drag-security")} ==
               {row, "true", "#{security.id}"}
    end
  end

  # Read in the stylesheet:
  # - #1158 (Sprint 21 γ6, board 06 ③; UX-DR27): the list of rows never wraps
  #   as a flex line, which took the width of its widest row and pushed the
  #   figures past a phone's edge. Under 560 px of the page the row is a grid:
  #   the name, wrapping, over "TICKER · CCY", the value over the quantity
  #   with its unit word, which only this row shows.
  # - Board 10 (ux-design-2026-10-04/10-category-results), rules ② and ③: the
  #   partial count "1/2" is the result's sub-figure, the percentage's size,
  #   muted, weight 500, and the note keeps its distance from the basis line.
  # - #1362: the count of the members a value leaves out stands beneath it,
  #   muted.
  test "a security's row takes two lines on a phone, and a partial count is a sub-figure" do
    css = File.read!("priv/static/app.css")

    assert css =~ ~r/\n\.classifications-detail \.cat-securities \{[^}]*flex-wrap: nowrap;/
    assert css =~ ~r/\n\.dnd-row \.row-quantity__unit \{\s*display: none;\s*\}/

    phone =
      case Regex.run(
             ~r/@container classifications \(max-width: 560px\) \{\n  \/\* Security rows on two lines[^\n]*\n(.*?)\n\}\n/s,
             css
           ) do
        [_, body] -> body
        nil -> flunk("no 560 px container block for the two-line security row")
      end

    assert phone =~
             ~r/\.dnd-row \{[^}]*display: grid;[^}]*grid-template-columns: auto auto minmax\(0, 1fr\) auto;/

    assert phone =~ ~r/\.row-name \{[^}]*grid-column: 1 \/ 4;[^}]*white-space: normal;/
    assert phone =~ ~r/\.row-value \{[^}]*grid-column: 4;[^}]*grid-row: 1;/
    assert phone =~ ~r/\.row-quantity \{[^}]*grid-column: 4;[^}]*grid-row: 2;/
    assert phone =~ ~r/\.row-quantity__unit \{\s*display: inline;/

    assert css =~
             ~r/\.cat-result-partial\s*\{[^}]*font-size:\s*0\.72rem;[^}]*font-weight:\s*500;[^}]*color:\s*var\(--color-text-muted\)/s

    assert css =~
             ~r/\.classifications-detail \[data-role="category-result-excluded"\]\s*\{[^}]*margin-top:\s*0\.5rem/s

    assert css =~
             ~r/\n\.cat-value \.cell-note \{[^}]*display: block;[^}]*color: var\(--color-text-muted\);/
  end
end
