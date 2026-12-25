defmodule PortfolixirWeb.AllocationPositionsModeTest do
  # Wealth's tab „Allokation & Ziele“, its list of single positions beside the
  # tree. What the section says for a given read, the sentences of the drift's
  # basis in both languages among them, is dashboard/widgets/allocation_test.exs;
  # the order of the list dashboard_allocation_widgets_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [element: 2, has_element?: 2, render_click: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, money: 1, open: 2, text: 2, texts: 2]

  # 10 000 deposited; 5 units of a gold ETC at 1 000, quoted a few cents higher,
  # and 40 of an equity at 100; one more security is held but filed nowhere. The
  # plan puts 40 % on each category: it allocates 80 %, so drift measures against
  # that portion (ADR-0040 §2) and the gold sits a few cents off its target.
  # Answers the gold's position as the allocation route does.
  defp gold! do
    world = base_world()
    deposit!(world, "10000", day(-30))

    [gold, kestrel, _loose] =
      for {name, quantity, price, close} <- [
            {"Corvid Physical Test ETC", "5", "1000", "1000.1"},
            {"Kestrel Industrial Test NV", "40", "100", "100"},
            {"Loose Test Fund", "1", "0.01", "0.01"}
          ] do
        security = create_security!(name: name, ticker: nil)
        buy!(world, security, quantity: quantity, price: price, date: day(-29))
        put_quote!(security, day(0), close)
        security
      end

    tree = tree!("Strategy")
    [commodities, growth] = for name <- ~w(Commodities Growth), do: category!(tree, name)
    assign!(gold, commodities)
    assign!(kestrel, growth)
    put_targets!(world, [{commodities, "0.4"}, {growth, "0.4"}])

    data =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{tree.id}")

    assert [%{"name" => "Commodities", "positions" => [position]}, _growth] = data["categories"]
    position
  end

  defp click(view, role), do: view |> element("[data-role='#{role}']") |> render_click()

  # The cells of the one listed `role` row that names `security`.
  defp cells(view, role, security) do
    [row] =
      for row <- view |> document() |> Floki.find("tr[data-role='#{role}']"),
          text(row, "td:first-child [data-role='position-name']") == security,
          do: row

    texts(row, "td")
  end

  defp option(view, mode) do
    option = ".segmented-control[role='group'] [data-role='allocation-mode-#{mode}']"
    {"is-active" in classes(view, option), attribute(view, option, "aria-pressed")}
  end

  # User story (ADR-0023 "hints"; ADR-0040 §2 and §3):
  # As the operator working the positions list on a phone,
  # I want every row to say only what is true, no "Sell ≈ 0.00 units", cash
  # never "Unassigned", the drift and its hint in one pinned cell, a switch that
  # shows which list is on, and the drift to say what it measures against,
  # so that I can act on the list without a second guess or a sideways scroll.
  #
  # Acceptance criteria:
  # - A position without a drift of its own (filed nowhere, or valued at 0, where
  #   the read answers none) reads "—" and stands, with cash, after every row that
  #   has one, whichever way the drift sorts.
  test "the positions list says only what is true", %{conn: conn} do
    gold = gold!()

    # Off its target by less than the hint's two decimals show.
    assert Decimal.gt?(gold["rebalance_quantity"], 0)
    assert Decimal.lt?(gold["rebalance_quantity"], "0.005")
    drift = money(gold["drift_value"]) <> " EUR"

    view = open(conn, "/portfolio?tab=allocation")

    assert text(view, "[data-role='target-sum-top-level']") =~
             ~r/80\.0% — drift against the allocated portion$/

    refute "is-target-mismatch" in classes(view, "[data-role='target-sum-top-level']")

    assert text(view, "#tip-soll-ist [data-role='drift-basis-tip']") =~
             "The plan allocates 80.0%: each target is scaled up to that portion before the " <>
               "comparison, so 40.0% counts as 50.0%."

    assert {option(view, "tree"), option(view, "flat")} == {{true, "true"}, {false, "false"}}

    click(view, "toggle-all-categories")
    assert List.last(cells(view, "allocation-position", "Corvid Physical Test ETC")) == drift

    click(view, "allocation-mode-flat")
    assert {option(view, "tree"), option(view, "flat")} == {{false, "false"}, {true, "true"}}

    # The hint stands in the drift's cell, which is the pinned one.
    list = "[data-role='flat-positions'] "
    assert [_security, _category, _value, _weight, head] = texts(view, list <> "thead th")
    assert head =~ "Drift"
    assert has_element?(view, list <> "th.num.col-subject [data-role='flat-sort-drift']")

    assert [_name, "Commodities", _value, _weight, ^drift] =
             cells(view, "flat-position", "Corvid Physical Test ETC")

    assert [_name, "Growth", _value, _weight, kestrel] =
             cells(view, "flat-position", "Kestrel Industrial Test NV")

    assert kestrel =~ ~r/^-[\d,.]+ EUR Buy ≈ [\d.]+ units$/
    assert has_element?(view, list <> "td.col-subject [data-role='rebalance-hint']")

    assert [_name, "Unassigned", _value, _weight, "—"] =
             cells(view, "flat-position", "Loose Test Fund")

    assert [_name, "—" | _figures] = texts(view, "tr[data-role='flat-cash'] td")

    drifting = ["Corvid Physical Test ETC", "Kestrel Industrial Test NV"]
    listed = fn -> texts(view, list <> "tbody [data-role='position-name']") end
    assert listed.() == drifting ++ ["Loose Test Fund", "Cash"]
    click(view, "flat-sort-drift")
    assert listed.() == Enum.reverse(drifting) ++ ["Loose Test Fund", "Cash"]
  end
end
