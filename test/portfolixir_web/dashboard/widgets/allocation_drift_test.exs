defmodule PortfolixirWeb.Dashboard.Widgets.AllocationDriftTest do
  # The module of the widget „Allokation und Drift“, drawn without a page
  # from an allocation as the read gives it. Its figures against the API's
  # are test/portfolixir_web/live/dashboard_drift_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, node!: 2, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.AllocationDrift
  alias PortfolixirWeb.Format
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
        top_level_target_sum: Decimal.new(1),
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

  # A row's bar: where the full part ends, the lighter part as `{from, width}`
  # and where the stroke stands, each in percent of the track or nil.
  defp bar(page, name) do
    row = node!(page, "[data-role='allocation-drift-row'][data-name='#{name}']")
    [bar] = Floki.find(row, "[data-role='target-bar'][aria-hidden='true']")

    place = fn part, property ->
      with [style] <- bar |> Floki.find(".target-bar__#{part}") |> Floki.attribute("style"),
           [_all, value] <- Regex.run(~r/(?:^|; )#{property}: ([^;]+)/, style),
           do: value,
           else: (_none -> nil)
    end

    {place.("value", "width"), {place.("difference", "left"), place.("difference", "width")},
     place.("target", "left")}
  end

  defp column(page, role),
    do: texts(page, "[data-role='allocation-drift-row'] [data-role='drift-#{role}']")

  defp note(page), do: text(page, "[data-role='allocation-drift-note']")

  # User story (Sprint 46 W5; the redesign of 2027-01-01, board 01 ④):
  # As the operator comparing what I hold with my plan,
  # I want the widest drift first, and under each row's figures a bar for the
  # actual weight with a stroke at the target,
  # so that I see at a glance where I am off and by how much.
  #
  # Acceptance criteria:
  # - Actual, target, drift and the amount to the target stand as columns whose
  #   units are in the head. The rows stand by the size of their drift,
  #   whichever side it is on, cash among them; a row without one comes last.
  # - The bar is full to the smaller of the two weights, lighter to the larger,
  #   and its stroke stands at the target; all bars have one scale, the next
  #   round weight over the largest, and the note names it.
  # - A row without a target has its bar and no stroke; cash overdrawn no bar.
  # - A drift from the operator's threshold on is marked, one under it is not,
  #   and no drift has the colour of a gain or a loss.
  # - The bars are hidden from a screen reader, which has the columns.
  test "the widest drift stands first, its bar from the actual weight to the target" do
    page =
      draw(
        [{"Near", "24", "20"}, {"Core", "30", "50"}, {"Legacy", "36", nil}, {"Edge", "0", "5"}],
        {"10", "25"}
      )

    assert texts(page, "[data-role='allocation-drift-table'] thead th") ==
             ["Category", "Actual %", "Target %", "Drift pp", "≈ to target EUR"]

    assert names(page, "row") == ["Core", "Cash", "Edge", "Near", "Legacy"]
    assert column(page, "actual") == ["30.0", "10.0", "0.0", "24.0", "36.0"]
    assert column(page, "target") == ["50.0", "25.0", "5.0", "20.0", "— No target"]

    minus = &Format.signed_percent(Decimal.new(&1))

    assert column(page, "points") == [
             minus.("-0.2"),
             minus.("-0.15"),
             minus.("-0.05"),
             "+4.0",
             "— No drift: the plan sets no target"
           ]

    assert bar(page, "Core") == {"50%", {"50%", "33.33%"}, "83.33%"}
    assert bar(page, "Near") == {"33.33%", {"33.33%", "6.67%"}, "33.33%"}
    assert bar(page, "Edge") == {"0%", {"0%", "8.33%"}, "8.33%"}
    assert bar(page, "Legacy") == {"60%", {nil, nil}, nil}

    assert note(page) ==
             "Bar actual, stroke target, scale 0 to 60%. Bold from #{Format.in_points("5")}. " <>
               "Display only, no order."

    assert page |> Floki.find("tr[data-off-target]") |> Floki.attribute("data-name") ==
             ["Core", "Cash", "Edge"]

    assert Floki.find(page, "td.is-positive, td.is-negative") == []

    overdrawn = draw([{"Core", "110", "90"}], {"-10", "10"})
    assert bar(overdrawn, "Cash") == {"0%", {"0%", "8.33%"}, "8.33%"}
  end

  # User story:
  # As the operator with a level of small weights, or without a plan,
  # I want the scale to fit what is drawn and the note to say what it is,
  # so that a bar is never read against the wrong length.
  #
  # Acceptance criteria:
  # - Each row: the largest weight of a level and the scale's end, in steps of
  #   10 %, of 1 % under 10 %, and of a tenth under 1 %.
  # - Without a plan the note names the bar alone, and neither bold nor amount.
  test "the scale of the bars is the next round weight, and the note names it" do
    for {largest, top} <- [
          {"96", "110%"},
          {"50", "60%"},
          {"12", "20%"},
          {"9", "10%"},
          {"3.1", "4%"},
          {"0.42", "0.5%"}
        ] do
      page = draw([{"Core", largest, largest}], {"0", "0"})
      assert {largest, note(page)} |> elem(1) =~ "scale 0 to #{top}."
    end

    bare =
      put_in(card([category(1, "Core", {"60", nil})], {"40", nil}).allocation.has_plan, false)

    assert note(render(bare)) == "Bar actual, scale 0 to 70%."
  end

  # User story (#1358, the line on a plan over 100 %):
  # As the operator whose plan asks for more than there is,
  # I want the widget to say so,
  # so that I do not read a drift that no trade could close as my own.
  #
  # Acceptance criteria:
  # - Top-level targets over 100 % are a warning line with their sum, on every
  #   level; the line takes its room from the rows. 100 % and less has none.
  test "a plan over 100 % says so" do
    over = fn sum, path ->
      card = card([category(1, "Core", {"60", "60"}, positions: [share("Alpha")])], {"40", "45"})
      card = put_in(card, [:allocation, :top_level_target_sum], Decimal.new(sum))
      card |> render(path) |> texts("[data-role='drift-over']")
    end

    said = ["⚠ Σ target top level 105.0% – over 100%"]
    assert over.("1.05", []) == said
    assert over.("1.05", [1]) == said
    assert over.("1", []) == []
    assert over.("0.8", []) == []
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

    assert Enum.sort(names(page, "row")) == ["Cash", "Core", "Empty", "Held", "Wished"]

    assert page
           |> texts("[data-role='allocation-drift-row'] button [data-name-slot]")
           |> Enum.sort() ==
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
  #   list has its subcategories, then its own securities.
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
  # I want each security's amount to its target where every row has it, and
  # under it the quantity, the price and that price's date,
  # so that I can check the arithmetic, and see where it is only a share.
  #
  # Acceptance criteria:
  # - Each row: a position as the read answers it, then its target, its drift,
  #   its amount and the line under them. The quantity and the amount carry
  #   the drift's sign turned, as the category's amount does.
  # - A quantity has six decimals at most and no zeros after the last; one
  #   that rounds to nothing is 0, without a sign.
  # - „pro rata“ stands where the hint is the category's, and only there.
  # - A position without a price says so, and one whose quote no exchange rate
  #   values says that; one without a hint has neither an amount nor a line.
  # - No row reads as an order, and the note says so on this level too, with
  #   what „pro rata“ means where a row says it. No bar: a security's line
  #   stands in its place.
  test "a security's row states its amount, its quantity, its price and what they rest on" do
    unpriced =
      own("Alpha", rebalance_quantity: nil, unit_price: nil, hint_basis: nil, price_date: nil)

    under = Format.signed_percent(Decimal.new("-0.05"))
    less = Format.signed_decimal(Decimal.new(-60), 2)
    fewer = Format.signed_decimal(Decimal.new("-1.5"), 1)
    bare = {"— No target", "— No drift: the plan sets no target"}

    for {what, position, {target, drift}, amount, line} <- [
          {"its own target", own("Alpha"), {"15.0", under}, "+500.00",
           "≈ +5 units · price 100.00 EUR of 2026-12-30"},
          {"a share of the category's drift", share("Alpha"), bare, less,
           "pro rata · ≈ #{fewer} units · price 40.00 EUR of 2026-12-29"},
          {"on its target",
           own("Alpha", drift_weight: "0", drift_value: "0", rebalance_quantity: "0"),
           {"15.0", "0.0"}, "0.00", "≈ 0 units · price 100.00 EUR of 2026-12-30"},
          {"not held yet", own("Alpha", held: false, price_date: nil, quote_date: ~D[2026-12-28]),
           {"15.0", under}, "+500.00", "≈ +5 units · price 100.00 EUR of 2026-12-28"},
          {"a long fraction", share("Alpha", rebalance_quantity: "-0.33333350000"), bare, less,
           "pro rata · ≈ +0.333334 units · price 40.00 EUR of 2026-12-29"},
          {"next to nothing", share("Alpha", rebalance_quantity: "0.0000004"), bare, less,
           "pro rata · ≈ 0 units · price 40.00 EUR of 2026-12-29"},
          {"a price under a cent", own("Alpha", unit_price: "0.00042"), {"15.0", under},
           "+500.00", "≈ +5 units · price 0.00042 EUR of 2026-12-30"},
          {"a price between two cents", own("Alpha", unit_price: "0.0037312345"), {"15.0", under},
           "+500.00", "≈ +5 units · price 0.00373 EUR of 2026-12-30"},
          {"no price", unpriced, {"15.0", under}, "+500.00", "no price"},
          {"a quote, and no rate for its currency", %{unpriced | quote_date: ~D[2026-12-30]},
           {"15.0", under}, "+500.00", "no exchange rate"},
          {"no hint", position("Alpha"), bare, nil, nil}
        ] do
      page =
        [category(1, "Core", {"20", "15"}, positions: [position])]
        |> card({"80", "85"})
        |> render([1])

      exact =
        page |> Floki.find("[data-role='drift-to-target'] [title]") |> Floki.attribute("title")

      assert {what, column(page, "target"), column(page, "points"), exact,
              texts(page, "[data-role='allocation-drift-hint']")} ==
               {what, [target], [drift], List.wrap(amount), List.wrap(line)}

      refute text(page, "[data-role='allocation-drift-table']") =~
               ~r/\b(buy|sell|order|rebalance|should|recommend)\b/i

      assert Floki.find(page, "[data-role='target-bar']") == []

      rata = " “pro rata”: no target of its own, a share of the category's drift by value."

      assert {what, texts(page, "[data-role='allocation-drift-note']")} ==
               {what,
                cond do
                  line == nil -> []
                  line =~ "pro rata" -> ["Display only, no order." <> rata]
                  true -> ["Display only, no order."]
                end}
    end
  end

  # User story:
  # As the operator holding two securities of one name,
  # I want each one's identifier in its line,
  # so that I know which amount is whose, also where neither has one.
  test "two securities of one name have their identifiers under it" do
    page =
      [
        category(1, "Core", {"20", "15"},
          positions: [
            share("Twin", twin_id: {:number, 7}),
            position("Twin", twin_id: {:number, 8}),
            position("Alone", twin_id: nil)
          ]
        )
      ]
      |> card({"80", "85"})
      |> render([1])

    assert [priced, plain] = texts(page, "[data-role='allocation-drift-hint']")
    assert priced =~ "7" and priced =~ "pro rata"
    assert plain =~ "8"
    refute plain =~ "units"
  end

  # User story:
  # As the operator with more categories or securities than a tile holds,
  # I want the rows left out counted beside a way to all of them,
  # so that a level never looks complete when it is not.
  #
  # Acceptance criteria:
  # - Each row: a level's subcategories and its securities, and how many rows
  #   the tile draws, in the level's order. Five rows with a bar fit, four
  #   securities with their line, eight without one; where they do not all fit,
  #   the line that counts them takes its room too.
  # - The line says how many of how many, and leads to the full size, which
  #   draws them all and counts nothing.
  # - The top level, with cash as its last row, counts the same way.
  test "a tile draws the rows it holds whole and counts the rest" do
    for {categories, securities, hint, drawn} <- [
          {5, 0, :none, 5},
          {8, 0, :none, 5},
          {0, 8, :none, 8},
          {0, 9, :none, 7},
          {0, 4, :share, 4},
          {0, 5, :share, 4},
          {1, 3, :share, 4},
          {1, 4, :share, 3},
          {9, 3, :share, 4}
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

    assert length(names(page, "row")) == 3

    # At the top level cash keeps its row.
    top = for n <- 1..8, do: {"Category #{n}", "10", "10"}
    page = draw(top, {"20", "20"})
    assert text(page, "[data-role='allocation-drift-rest']") =~ "5 of 9 rows"
    assert names(page, "row") == Enum.map(1..4, &"Category #{&1}") ++ ["Cash"]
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
  #   nothing hidden get no line. The line takes its room from the rows.
  test "a category off target that no row shows is named" do
    line = fn page -> texts(page, "[data-role='allocation-drift-unlisted']") end

    core = category(1, "Core", {"41", "40"})
    global = category(2, "Global", {"31", "24"}, under: 1)
    regional = category(3, "Regional", {"10", "16"}, under: 1)
    deep = category(4, "Deep", {"31", "20"}, under: 2, depth: 2)
    card = card([core, global, regional, deep, category(5, "Edge", {"9", "14"})], {"50", "46"})

    deep = "Deep " <> Format.signed_points(Decimal.new("0.11"))
    global = "Global " <> Format.signed_points(Decimal.new("0.07"))
    regional = "Regional " <> Format.signed_points(Decimal.new("-0.06"))

    page = render(card)
    assert line.(page) == ["Not listed here, at ±5\u00A0pp or more: #{deep} · 2 more"]

    assert page
           |> Floki.find("[data-role='allocation-drift-unlisted']")
           |> Floki.attribute("title") == ["#{deep}, #{global}, #{regional}"]

    assert line.(render(card, [1])) == ["Not listed here, at ±5\u00A0pp or more: #{deep}"]
    assert line.(render(card, [1, 2])) == []

    assert line.(render(card([core, category(2, "Near", {"31", "27"}, under: 1)], {"50", "60"}))) ==
             []

    # Six rows stand whole beside the line, not beside a second one.
    top = for n <- 11..15, do: category(n, "Category #{n}", {"5", "5"})
    hidden = category(18, "Hidden", {"9", "2"}, under: 11)
    said = "Hidden " <> Format.signed_points(Decimal.new("0.07"))

    for {unvalued, count} <- [{0, 6}, {1, 4}] do
      page = render(card(top ++ [hidden], {"75", "75"}, unvalued))
      assert line.(page) == ["Not listed here, at ±5\u00A0pp or more: #{said}"]
      assert {unvalued, length(names(page, "row"))} == {unvalued, count}
      assert List.last(names(page, "row")) == "Cash"
    end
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
  #   the top level get no line. The line takes its room from the rows.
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
    assert text(page, "[data-role='allocation-drift-rest']") =~ "4 of 8 rows"
    assert text(draw.(nil, 8, [1]), "[data-role='allocation-drift-rest']") =~ "5 of 8 rows"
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
  # - The line takes its room from the rows, so what the tile draws still stands
  #   whole.
  test "a level says how many of its securities have no value" do
    positions = for n <- 1..8, do: position("Security #{n}")
    core = category(1, "Core", {"20", "50"}, unvalued: 2, positions: positions)
    warning = fn page -> texts(page, "[data-role='drift-unvalued']") end

    warned = card([core], {"80", "50"}, 3)
    assert warning.(render(warned)) == ["⚠ 3 positions without a value"]
    page = render(warned, [1])
    assert warning.(page) == ["⚠ 2 positions without a value"]
    assert length(names(page, "row")) == 6

    complete = card([%{core | unvalued_position_count: 0}], {"80", "50"}, 1)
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

    assert {bars.("drift-to-target"), bars.("drift-quantity"), bars.("allocation-drift-hint")} ==
             {1, 1, 2}

    refute Floki.raw_html(page) =~ ~r/567|4[.,]32|131/

    assert column(page, "points") == [Format.signed_percent(Decimal.new("-0.05"))]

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

      for part <- ~w(table level note),
          do: assert(Floki.find(page, "[data-role='allocation-drift-#{part}']") == [])
    end
  end
end
