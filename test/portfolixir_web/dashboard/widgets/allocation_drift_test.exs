defmodule PortfolixirWeb.Dashboard.Widgets.AllocationDriftTest do
  # The module of the widget „Allokation und Drift“, drawn without a page
  # from an allocation as the read gives it. Its figures against the API's
  # are test/portfolixir_web/live/dashboard_drift_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.AllocationDrift
  alias PortfolixirWeb.PrivacyMode

  # A row of the read: its weight and its target in percent, `nil` for a row
  # the plan does not name; the drift their difference, in 10,000 EUR.
  defp figures(actual, target) do
    [actual, target] = Enum.map([actual, target], &(&1 && Decimal.div(Decimal.new(&1), 100)))
    drift = target && Decimal.sub(actual, target)

    %{
      actual_weight: actual,
      target_weight: target,
      has_target: target != nil,
      drift_target_weight: target,
      drift_weight: drift,
      drift_value: drift && Decimal.mult(drift, 10_000)
    }
  end

  # The widget at L over the top-level categories `{name, actual, target}` and
  # the cash's `{actual, target}` of a plan as entered.
  defp draw(categories, cash) do
    rows =
      for {{name, actual, target}, id} <- Enum.with_index(categories, 1),
          do: category(id, name, {actual, target})

    rows |> card(cash) |> render()
  end

  # A category of the read, under the one `under` names.
  defp category(id, name, {actual, target}, opts \\ []) do
    actual
    |> figures(target)
    |> Map.merge(%{
      category_id: id,
      parent_id: opts[:under],
      depth: opts[:depth] || if(opts[:under], do: 1, else: 0),
      name: name,
      color: nil,
      unvalued_position_count: opts[:unvalued] || 0,
      child_target_sum: opts[:children] && Decimal.new(opts[:children]),
      positions: opts[:positions] || []
    })
  end

  # A position of the read without a target, a price or a hint, but for
  # what `figures` names.
  defp position(name, figures \\ []) do
    Map.merge(
      %{
        security_id: System.unique_integer([:positive]),
        security_name: name,
        weight: Decimal.new("0.1"),
        target_weight: nil,
        drift_target_weight: nil,
        drift_weight: nil,
        drift_value: nil,
        rebalance_quantity: nil,
        unit_price: nil,
        hint_basis: nil,
        held: true,
        stale: false,
        quote_date: nil
      },
      Map.new(figures, fn
        {field, value} when is_binary(value) -> {field, Decimal.new(value)}
        figure -> figure
      end)
    )
  end

  # A position on its own target and one on its category's drift, as the read
  # answers them.
  defp own(name, figures \\ []) do
    position(
      name,
      Keyword.merge(
        [
          target_weight: "0.15",
          drift_target_weight: "0.15",
          drift_weight: "-0.05",
          drift_value: "-500",
          rebalance_quantity: "-5",
          unit_price: "100",
          hint_basis: :own_target,
          price_date: ~D[2026-12-30]
        ],
        figures
      )
    )
  end

  defp share(name, figures \\ []) do
    position(
      name,
      Keyword.merge(
        [
          drift_value: "60",
          rebalance_quantity: "1.5",
          unit_price: "40",
          hint_basis: :category_share,
          price_date: ~D[2026-12-29]
        ],
        figures
      )
    )
  end

  defp card(categories, {cash_actual, cash_target}, unvalued \\ 0) do
    %{
      state: :ok,
      allocation: %{
        categories: categories,
        cash: figures(cash_actual, cash_target),
        unvalued_position_count: unvalued,
        has_plan: true,
        base_currency: "EUR"
      },
      portfolio_name: nil,
      view_id: nil,
      tree: %{id: 1, key: nil, name: "Steering"},
      plan_names: ["Plan"]
    }
  end

  # The widget at L, or at its full size, with the level `path` names open.
  defp render(card, path \\ [], full \\ false) do
    [item] = Widget.items([item("allocation_drift", "L", 1, 1)], nil, [])
    item = Map.merge(item, %{full: full, full_href: if(full, do: nil, else: "/?full=here")})

    document(render_component(&AllocationDrift.widget/1, item: item, card: card, open: path))
  end

  defp names(page, role),
    do:
      page |> Floki.find("[data-role='allocation-drift-#{role}']") |> Floki.attribute("data-name")

  # A bar's parts: each its name and its width.
  defp bar(page, of) do
    for part <- Floki.find(page, "[data-of='#{of}'] [data-role='drift-share-part']") do
      [name] = Floki.attribute(part, "data-name")
      [style] = Floki.attribute(part, "style")
      [_all, width] = Regex.run(~r/width: ([^;]+);/, style)
      {name, width}
    end
  end

  # User story:
  # As the operator comparing the two bars part by part,
  # I want both drawn to one scale, also under a plan above 100 %,
  # so that no part is cut at the tile's edge and an equal width is an equal
  # weight.
  #
  # Acceptance criteria:
  # - Each row: the plan, and the parts of „Actual“ and of „Target“. A part
  #   is as wide as its weight; where the targets sum to more than 100 %,
  #   both bars' parts are divided by that sum. A row without a target, or
  #   with a weight of zero or below, draws no part.
  test "the share bars take one scale, the larger sum where a plan is above 100 %" do
    for {plan, categories, cash, actual, target} <- [
          {"a full plan", [{"Core", "60", "50"}, {"Satellite", "30", "21"}], {"10", "29"},
           [{"Core", "60.00%"}, {"Satellite", "30.00%"}, {"Cash", "10.00%"}],
           [{"Core", "50.00%"}, {"Satellite", "21.00%"}, {"Cash", "29.00%"}]},
          {"above 100 %", [{"Core", "60", "60"}, {"Satellite", "30", "30"}], {"10", "15"},
           [{"Core", "57.14%"}, {"Satellite", "28.57%"}, {"Cash", "9.52%"}],
           [{"Core", "57.14%"}, {"Satellite", "28.57%"}, {"Cash", "14.29%"}]},
          {"a row without a target, cash overdrawn",
           [{"Core", "70", "80"}, {"Legacy", "20", nil}, {"New", "0", "20"}], {"-10", nil},
           [{"Core", "70.00%"}, {"Legacy", "20.00%"}], [{"Core", "80.00%"}, {"New", "20.00%"}]}
        ] do
      page = draw(categories, cash)
      assert {plan, bar(page, "actual")} == {plan, actual}
      assert {plan, bar(page, "target")} == {plan, target}
    end
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 4):
  # As the operator who sees a category drift,
  # I want its name to open it where something is below it,
  # so that a button never leads to an empty table.
  #
  # Acceptance criteria:
  # - A category with a subcategory, one with a security held and one with a
  #   security the plan names and nobody holds are buttons; one with neither,
  #   and cash, are names.
  test "a category with something below it is a button, any other row a name" do
    page =
      [
        category(1, "Core", {"50", "50"}),
        category(2, "Global", {"50", "50"}, under: 1),
        category(3, "Held", {"20", "20"}, positions: [share("Alpha Works")]),
        category(4, "Wished", {"0", "10"}, positions: [own("Beta Lines", held: false)]),
        category(5, "Empty", {"0", "10"})
      ]
      |> card({"30", "10"})
      |> render()

    assert names(page, "row") == ["Core", "Held", "Wished", "Empty", "Cash"]

    assert texts(page, "[data-role='allocation-drift-row'] button [data-name-slot]") ==
             ~w(Core Held Wished)

    assert Floki.find(page, "[data-role='allocation-drift-level']") == []
  end

  # User story:
  # As the operator with a level open while the tree changes,
  # I want the widget to stand on the nearest level that is still there,
  # so that it never shows an empty table or another category's rows.
  #
  # Acceptance criteria:
  # - Each row: the path that was opened, from the top, and the level drawn
  #   with the way back from it; the top level has none.
  # - A category that is gone gives way to the one it was opened from; so
  #   does one with nothing below it any more. One moved elsewhere keeps its
  #   level and leads back to where it now stands.
  # - The level names the category with its actual weight and its target; the
  #   table lists its subcategories, then its own securities.
  test "an open level that is gone gives way to the nearest one there is" do
    categories = [
      category(1, "Core", {"60", "50"}, positions: [share("Alpha Works")]),
      category(2, "Global", {"40", "30"}, under: 1),
      category(3, "Developed", {"40", nil}, under: 2, depth: 2, positions: [share("Beta Lines")]),
      category(4, "Emptied", {"0", "10"})
    ]

    top = {nil, nil, ~w(Core Emptied Cash)}

    core =
      {"Core · Actual 60.0% · Target 50.0%", "Back to all categories", ["Global", "Alpha Works"]}

    global = {"Global · Actual 40.0% · Target 30.0%", "Back to Core", ["Developed"]}

    developed =
      {"Developed · Actual 40.0% · Target — No target", "Back to Global", ["Beta Lines"]}

    for {what, path, drawn} <- [
          {"nothing opened", [], top},
          {"the first level", [1], core},
          {"the second", [1, 2], global},
          {"the third", [1, 2, 3], developed},
          {"the opened one gone", [1, 2, 99], global},
          {"it and its parent gone", [1, 98, 99], core},
          {"all of them gone", [97, 98, 99], top},
          {"emptied", [4], top},
          {"moved from a parent that is gone", [99, 2], global}
        ] do
      page = categories |> card({"40", "40"}) |> render(path)
      level = Floki.find(page, "[data-role='allocation-drift-level']")
      back = Floki.find(page, "[data-role='allocation-drift-back']")

      shown =
        if level != [], do: text(page, "[data-role='allocation-drift-here']")

      assert {what,
              {shown, back |> Floki.attribute("aria-label") |> List.first(), names(page, "row")}} ==
               {what, drawn}
    end
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 4; ADR-0023):
  # As the operator on a category's last level,
  # I want each security's quantity to its target, and under it the amount,
  # the price and that price's date,
  # so that I can check the arithmetic, and see where it is only a share.
  #
  # Acceptance criteria:
  # - Each row: a position as the read answers it, then its target, its drift,
  #   its quantity and the line under them. The quantity and the amount carry
  #   the drift's sign turned, as the category's amount does.
  # - A quantity has six decimals at most and no zeros after the last; one
  #   that rounds to nothing is 0, without a sign.
  # - „pro rata“ stands where the hint is the category's, and only there.
  # - A position without a price names its amount and says so, and one whose
  #   quote no exchange rate values says that; one without a
  #   hint has neither a quantity nor a line.
  # - No row reads as an order, and the note says so on this level too, with
  #   what „pro rata“ means where a row says it.
  test "a security's row states its quantity, its amount, its price and what they rest on" do
    unpriced =
      own("Alpha", rebalance_quantity: nil, unit_price: nil, hint_basis: nil, price_date: nil)

    for {what, position, drawn} <- [
          {"its own target", own("Alpha"),
           {"15.0%", "−5.0\u00A0pp", "+5 units", "≈ +500.00 EUR · price 100.00 EUR of 2026-12-30"}},
          {"a share of the category's drift", share("Alpha"),
           {"— No target", "— No drift: the plan sets no target", "−1.5 units",
            "pro rata · ≈ −60.00 EUR · price 40.00 EUR of 2026-12-29"}},
          {"on its target",
           own("Alpha", drift_weight: "0", drift_value: "0", rebalance_quantity: "0"),
           {"15.0%", "0.0\u00A0pp", "0 units", "≈ 0.00 EUR · price 100.00 EUR of 2026-12-30"}},
          {"not held yet", own("Alpha", held: false, price_date: nil, quote_date: ~D[2026-12-28]),
           {"15.0%", "−5.0\u00A0pp", "+5 units", "≈ +500.00 EUR · price 100.00 EUR of 2026-12-28"}},
          {"a long fraction", share("Alpha", rebalance_quantity: "-0.33333350000"),
           {"— No target", "— No drift: the plan sets no target", "+0.333334 units",
            "pro rata · ≈ −60.00 EUR · price 40.00 EUR of 2026-12-29"}},
          {"next to nothing", share("Alpha", rebalance_quantity: "0.0000004"),
           {"— No target", "— No drift: the plan sets no target", "0 units",
            "pro rata · ≈ −60.00 EUR · price 40.00 EUR of 2026-12-29"}},
          {"a price under a cent", own("Alpha", unit_price: "0.00042"),
           {"15.0%", "−5.0\u00A0pp", "+5 units",
            "≈ +500.00 EUR · price 0.00042 EUR of 2026-12-30"}},
          {"a price between two cents", own("Alpha", unit_price: "0.0037312345"),
           {"15.0%", "−5.0\u00A0pp", "+5 units",
            "≈ +500.00 EUR · price 0.00373 EUR of 2026-12-30"}},
          {"no price", unpriced, {"15.0%", "−5.0\u00A0pp", "", "≈ +500.00 EUR · no price"}},
          {"a quote, and no rate for its currency", %{unpriced | quote_date: ~D[2026-12-30]},
           {"15.0%", "−5.0\u00A0pp", "", "≈ +500.00 EUR · no exchange rate"}},
          {"no hint", position("Alpha"),
           {"— No target", "— No drift: the plan sets no target", "", nil}}
        ] do
      page =
        [category(1, "Core", {"20", "15"}, positions: [position])]
        |> card({"80", "85"})
        |> render([1])

      row = "[data-role='allocation-drift-row']"

      cells =
        for cell <- ~w(drift-target drift-points allocation-drift-arithmetic),
            do: text(page, "#{row} [data-role='#{cell}']")

      line =
        page
        |> texts("[data-role='allocation-drift-hint']")
        |> List.first()

      quantity = List.last(cells)
      quantity = if quantity == "", do: "", else: String.replace_prefix(quantity, "Alpha ", "")
      line = line && String.replace_prefix(line, "Alpha ", "")
      [target, drift, _quantity] = cells
      assert {what, {target, drift, quantity, line}} == {what, drawn}

      refute text(page, "[data-role='allocation-drift-table']") =~
               ~r/\b(buy|sell|order|rebalance|should|recommend)\b/i

      note = "≈ to target: display only, no order"
      rata = ". “pro rata”: no target of its own, a share of the category's drift by value"
      hinted? = line != nil

      assert {what, texts(page, "[data-role='allocation-drift-note']")} ==
               {what,
                cond do
                  not hinted? -> []
                  line =~ "pro rata" -> [note <> rata]
                  true -> [note]
                end}
    end
  end

  # User story:
  # As the operator with more categories or securities than a tile holds,
  # I want the rows left out counted beside a way to all of them,
  # so that a level never looks complete when it is not.
  #
  # Acceptance criteria:
  # - Each row: a level's subcategories and its securities, and how many rows
  #   the tile draws, in the level's order. Eight rows of one line fit, a
  #   security with its line under it is as high as two less a little; where
  #   they do not all fit, the line that counts them takes a row's room.
  # - The line says how many of how many, and leads to the full size, which
  #   draws them all and counts nothing.
  # - The top level, with cash as its last row, counts the same way.
  test "a tile draws the rows it holds whole and counts the rest" do
    for {categories, securities, hint, drawn} <- [
          {8, 0, :none, 8},
          {9, 0, :none, 7},
          {0, 8, :none, 8},
          {0, 4, :share, 4},
          {0, 5, :share, 4},
          {1, 4, :share, 5},
          {2, 4, :share, 4},
          {9, 3, :share, 7}
        ] do
      below = for n <- 1..categories//1, do: category(n + 1, "Part #{n}", {"1", "1"}, under: 1)

      positions =
        for n <- 1..securities//1,
            do: if(hint == :share, do: share("Security #{n}"), else: position("Security #{n}"))

      card = card([category(1, "Core", {"20", "15"}, positions: positions) | below], {"80", "85"})
      count = categories + securities
      all = names(render(card, [1], true), "row")
      page = render(card, [1])

      assert {categories, securities, length(all)} == {categories, securities, count}
      assert Floki.find(render(card, [1], true), "[data-role='allocation-drift-rest']") == []

      assert {categories, securities, names(page, "row")} ==
               {categories, securities, Enum.take(all, drawn)}

      line = if drawn < count, do: ["#{drawn} of #{count} rows Show all rows"], else: []

      assert {categories, securities, texts(page, "[data-role='allocation-drift-rest']")} ==
               {categories, securities, line}

      if line != [],
        do:
          assert(
            page
            |> Floki.find("[data-role='allocation-drift-rest'] a")
            |> Floki.attribute("href") == ["/?full=here"]
          )
    end

    # A twin's identifier takes a line of its own under its name.
    twins = for n <- 1..4, do: share("Security", twin_id: {:number, n})

    page =
      [category(1, "Core", {"20", "15"}, positions: twins)] |> card({"80", "85"}) |> render([1])

    assert length(names(page, "row")) == 2

    # At the top level cash keeps its row, and the bars draw every row's part,
    # also of a row the tile has no room for.
    top = for n <- 1..8, do: {"Category #{n}", "10", "10"}
    page = draw(top, {"20", "20"})
    assert text(page, "[data-role='allocation-drift-rest']") =~ "7 of 9 rows"
    assert names(page, "row") == Enum.map(1..6, &"Category #{&1}") ++ ["Cash"]

    for of <- ["actual", "target"] do
      assert {of, bar(page, of)} ==
               {of, Enum.map(1..8, &{"Category #{&1}", "10.00%"}) ++ [{"Cash", "20.00%"}]}
    end
  end

  # User story (Sprint 43, closing act):
  # As the operator whose top level reads calm,
  # I want a category far off target that I do not see to be named,
  # so that two drifts that cancel each other out are not missed.
  #
  # Acceptance criteria:
  # - Under the table the category with the widest drift of those off target
  #   (5 pp and more) that no drawn row shows, and how many more there are;
  #   all of them in the line's tooltip. On an open level: those under it.
  # - A category the level lists, one under the threshold, and a level with
  #   nothing hidden get no line. The line takes a row's room.
  test "a category off target that no row shows is named" do
    line = fn page -> texts(page, "[data-role='allocation-drift-unlisted']") end

    core = category(1, "Core", {"41", "40"})
    global = category(2, "Global", {"31", "24"}, under: 1)
    regional = category(3, "Regional", {"10", "16"}, under: 1)
    deep = category(4, "Deep", {"31", "20"}, under: 2, depth: 2)
    card = card([core, global, regional, deep, category(5, "Edge", {"9", "14"})], {"50", "46"})

    page = render(card)
    assert line.(page) == ["Not listed here, at ±5\u00A0pp or more: Deep +11.0\u00A0pp · 2 more"]

    assert page
           |> Floki.find("[data-role='allocation-drift-unlisted']")
           |> Floki.attribute("title") == [
             "Deep +11.0\u00A0pp, Global +7.0\u00A0pp, Regional −6.0\u00A0pp"
           ]

    assert line.(render(card, [1])) == [
             "Not listed here, at ±5\u00A0pp or more: Deep +11.0\u00A0pp"
           ]

    assert line.(render(card, [1, 2])) == []

    assert line.(render(card([core, category(2, "Near", {"31", "27"}, under: 1)], {"50", "60"}))) ==
             []

    # Eight rows stand whole without the line, and seven beside it.
    top = for n <- 11..17, do: category(n, "Category #{n}", {"5", "5"})
    full = card(top ++ [category(18, "Hidden", {"9", "2"}, under: 11)], {"65", "65"})
    page = render(full)
    assert line.(page) == ["Not listed here, at ±5\u00A0pp or more: Hidden +7.0\u00A0pp"]
    assert List.last(names(page, "row")) == "Cash"
    assert text(page, "[data-role='allocation-drift-rest']") =~ "6 of 8 rows"
    assert length(names(render(card(top, {"65", "65"})), "row")) == 8
  end

  # User story (Sprint 43, closing act):
  # As the operator whose subcategories' targets do not add up to their
  # category's,
  # I want the open level to say so,
  # so that amounts that point the other way than the category's have a reason.
  #
  # Acceptance criteria:
  # - Under the open level's table: the read's `child_target_sum` and the
  #   category's own target, as the plan has them.
  # - Sums that print alike, a level whose subcategories have no target, and
  #   the top level get no line. The line takes a row's room.
  test "targets that do not add up to their category's are named on its level" do
    line = fn page -> texts(page, "[data-role='allocation-drift-split']") end

    draw = fn sum, below, path ->
      core = category(1, "Core", {"41", "33"}, children: sum)
      others = for n <- 2..(below + 1), do: category(n, "Region #{n}", {"1", "1"}, under: 1)
      render(card([core | others], {"59", "67"}), path)
    end

    page = draw.("0.43", 2, [1])

    assert line.(page) == [
             "In the plan the subcategories' targets add up to 43.0%, not to 33.0%."
           ]

    assert line.(draw.("0.43", 2, [])) == []
    assert line.(draw.("0.3304", 2, [1])) == []
    assert line.(draw.(nil, 2, [1])) == []

    page = draw.("0.08", 8, [1])
    assert line.(page) == ["In the plan the subcategories' targets add up to 8.0%, not to 33.0%."]
    assert text(page, "[data-role='allocation-drift-rest']") =~ "6 of 8 rows"
    assert Floki.find(draw.(nil, 8, [1]), "[data-role='allocation-drift-rest']") == []
  end

  # User story (Sprint 43, closing act):
  # As the operator whose plan sets targets for the top level only,
  # I want the level I opened to say that nothing below has a target,
  # so that a column of dashes is not read as figures that are missing.
  #
  # Acceptance criteria:
  # - An open level with a plan and no drift in any row says so in one line,
  #   in the place of the line on the amounts; a level with one drift, the top
  #   level, and a tree without a plan do not.
  test "a level the plan sets no target in says so" do
    line = fn card, path ->
      texts(render(card, path), "[data-role='allocation-drift-untargeted']")
    end

    core = category(1, "Core", {"20", "30"})
    bare = category(2, "Part", {"20", nil}, under: 1, positions: [position("Alpha")])
    plan = card([core, bare], {"80", "70"})
    said = ["The plan sets no target on this level, so there is no drift here."]

    assert line.(plan, [1]) == said
    assert line.(plan, [1, 2]) == said
    assert line.(plan, []) == []
    assert line.(put_in(plan.allocation.has_plan, false), [1]) == []

    aimed = category(3, "Aimed", {"0", "5"}, under: 1)
    assert line.(card([core, bare, aimed], {"80", "70"}), [1]) == []
  end

  # User story:
  # As the operator who opened a category whose rows do not explain its target,
  # I want the level to say how many of its securities have no value,
  # so that a security without a price is missed by nobody.
  #
  # Acceptance criteria:
  # - The top level names the read's count, an open level its category's, which
  #   holds its subcategories' too; a level with none says nothing.
  # - The line takes a row's room, so what the tile draws still stands whole.
  test "a level says how many of its securities have no value" do
    below = for n <- 1..8, do: category(n + 1, "Part #{n}", {"1", "1"}, under: 1)
    core = category(1, "Core", {"20", "50"}, unvalued: 2)
    warning = fn page -> texts(page, "[data-role='drift-unvalued']") end

    warned = card([core | below], {"80", "50"}, 3)
    assert warning.(render(warned)) == ["⚠ 3 positions without a value"]
    page = render(warned, [1])
    assert warning.(page) == ["⚠ 2 positions without a value"]
    assert length(names(page, "row")) == 6

    complete = card([%{core | unvalued_position_count: 0} | below], {"80", "50"}, 1)
    assert warning.(render(complete)) == ["⚠ 1 position without a value"]
    page = render(complete, [1])
    assert warning.(page) == []
    assert length(names(page, "row")) == 8
  end

  # User story:
  # As the operator who shows the dashboard with the privacy mode on,
  # I want a security's quantity, its amount and its price hidden as every
  # amount is,
  # so that opening a category tells nobody what I hold.
  #
  # Acceptance criteria:
  # - The quantity, the amount and the price are each a bar, with their unit
  #   and their currency beside it; no digit of theirs stands in the widget.
  # - The weights, the drift and the price's date stay.
  test "in the privacy mode a security's quantity, amount and price are bars" do
    PrivacyMode.put(true)

    alpha =
      own("Alpha", drift_value: "-567.89", rebalance_quantity: "-4.321", unit_price: "131.42")

    page =
      [category(1, "Core", {"20", "15"}, positions: [alpha])]
      |> card({"80", "85"})
      |> render([1])

    bars = fn role -> length(Floki.find(page, "[data-role='#{role}'] .pf-mask")) end
    assert {bars.("drift-quantity"), bars.("allocation-drift-hint")} == {1, 2}
    refute Floki.raw_html(page) =~ ~r/567|4[.,]32|131/

    assert text(page, "[data-role='allocation-drift-row'] [data-role='drift-points']") ==
             "−5.0\u00A0pp"

    assert text(page, "[data-role='allocation-drift-hint']") =~ "of 2026-12-30"
  end

  # User story:
  # As the operator whose widget has nothing to draw yet,
  # I want one quiet line that says why,
  # so that no bar or row stands for a target that is not there.
  #
  # Acceptance criteria:
  # - Each row: what the read answered, and the line. Before it lands a
  #   skeleton stands instead of a line.
  test "a read that failed or found nothing is one line" do
    for {card, role, line} <- [
          {nil, "skeleton", ""},
          {:error, "failed", "Couldn't load the allocation."},
          {%{state: :no_tree}, "empty", "No classification to steer by yet."},
          {%{state: :no_portfolio}, "empty", "No portfolio yet."}
        ] do
      page = render(card)
      assert text(page, "[data-role='allocation-drift-#{role}']") == line

      for part <- ~w(shares table level note),
          do: assert(Floki.find(page, "[data-role='allocation-drift-#{part}']") == [])
    end
  end
end
