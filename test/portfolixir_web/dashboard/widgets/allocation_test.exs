defmodule PortfolixirWeb.Dashboard.Widgets.AllocationTest do
  # The module of the section „Allokation“, drawn without a page, on maps in the shape
  # `Portfolixir.Portfolios.Allocation.for_portfolio/3` answers; the way to a
  # plan, which differs by whose tree it is, and a holding below zero on trees
  # that are stored. Its figures are
  # test/portfolixir/portfolios/allocation_test.exs, its reads and its controls
  # test/portfolixir_web/live/dashboard_allocation_widgets_test.exs.
  #
  # group: :builtin_classifications -- the hint of a tree without a plan is read
  # on a built-in tree, whose key is unique (see Portfolixir.ClassificationsTest).
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      delivery!: 5,
      deposit!: 3,
      put_quote!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, node!: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias PortfolixirWeb.ClassificationName
  alias PortfolixirWeb.Dashboard.Widgets.Allocation
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @legend "[data-role='allocation-legend']"

  # -- the maps: shares of 1 and amounts in EUR, as text --------------------------

  defp allocation(categories, changes \\ []) do
    Map.merge(
      %{
        classification_name: "Strategy",
        classification_key: nil,
        classification_built_in: false,
        base_currency: "EUR",
        total_value: Decimal.new(1000),
        has_plan: true,
        categories: categories,
        cash: cash(value: "0", share: "0"),
        top_level_target_sum: Decimal.new(1),
        drift_basis: "full_plan",
        unassigned: nil
      },
      Map.new(changes)
    )
  end

  # `target` is nil where the plan names none, as is then the drift.
  defp category(name, changes) do
    row = Keyword.merge([value: "0", share: "0", target: nil, drift: nil], changes)

    Map.merge(
      %{
        category_id: :erlang.phash2(name),
        parent_id: nil,
        depth: 0,
        name: name,
        color: nil,
        target_source: row[:target] && :own,
        child_target_sum: nil,
        conflict: false,
        has_stale: false,
        positions: []
      },
      row
      |> steering()
      |> Map.merge(Map.new(Keyword.drop(changes, ~w(value share target drift)a)))
    )
  end

  defp cash(changes) do
    row = Keyword.merge([target: nil, drift: nil, distributed: false], changes)
    row |> steering() |> Map.put(:distributed, row[:distributed])
  end

  defp steering(row) do
    %{
      market_value: decimal(row[:value]),
      actual_weight: decimal(row[:share]),
      target_weight: decimal(row[:target] || "0"),
      has_target: row[:target] != nil,
      drift_target_weight: decimal(row[:target]),
      drift_value: decimal(row[:drift])
    }
  end

  defp position(name, changes) do
    row =
      Keyword.merge(
        [quantity: "1", value: "0", share: "0", target: nil, drift: nil, trade: nil],
        changes
      )

    Map.merge(
      %{
        security_id: :erlang.phash2(name),
        security_name: name,
        quantity: decimal(row[:quantity]),
        market_value: decimal(row[:value]),
        weight: decimal(row[:share]),
        target_weight: decimal(row[:target]),
        drift_value: decimal(row[:drift]),
        rebalance_quantity: decimal(row[:trade]),
        held: true,
        stale: false,
        quote_date: nil,
        price_source: :quote,
        price_date: Clock.today(),
        retired: false
      },
      Map.new(Keyword.take(changes, ~w(held stale quote_date)a))
    )
  end

  # The holdings without a category: worth 100 EUR, a tenth of the whole.
  defp unassigned(positions),
    do: %{market_value: Decimal.new(100), actual_weight: Decimal.new("0.1"), positions: positions}

  defp decimal(nil), do: nil
  defp decimal(text), do: Decimal.new(text)

  # -- reading what is drawn ------------------------------------------------------

  defp body(allocation, state \\ []) do
    render_component(
      &Allocation.body/1,
      Allocation.initial_state()
      |> Map.merge(%{classification_id: 7, view_id: nil, currency: "EUR"})
      |> Map.merge(Allocation.prepare(allocation))
      |> Map.merge(Map.new(state))
    )
  end

  # The section over what the read of `tree` answers, every category open.
  defp read_and_draw(view_id, tree) do
    read = Allocation.read(view_id, tree.id)

    render_component(
      &Allocation.body/1,
      Allocation.initial_state()
      |> Map.merge(read)
      |> Map.put(:expanded, Allocation.toggle_all(read.allocation, MapSet.new()))
      |> Map.take(~w(allocation mode classification_id selected_segment expanded parent_map
           parents_with_children min_drift_pp flat_sort view_id view_name)a)
    )
  end

  # The ring's legend, each entry its name, its share, its amount without cents
  # and the exact one; the sum at its foot is the last.
  defp legend(drawn) do
    for row <- drawn |> document() |> Floki.find("#{@legend} tbody tr, #{@legend} tfoot tr") do
      {text(row, "th"), text(row, "[data-role='allocation-share']"),
       text(row, ".whole-amount__brief"),
       attribute(row, "[data-role='allocation-amount'] [title]", "title")}
    end
  end

  # Every row of the tree opened, down to the positions, and the flat list.
  defp tree(allocation, state \\ []),
    do: body(allocation, [expanded: Allocation.toggle_all(allocation, MapSet.new())] ++ state)

  defp flat(allocation, state \\ []), do: body(allocation, [mode: :flat] ++ state)

  # What `selector` says, and whether it wears the colour of targets that do not
  # fit.
  defp toned(drawn, selector) do
    warns = if "is-target-mismatch" in classes(drawn, selector), do: :warns, else: :plain
    {text(drawn, selector), warns}
  end

  # The cells of the one row `selector` names, or nil where it is not drawn.
  defp cells(drawn, selector) do
    case drawn |> document() |> Floki.find(selector) do
      [] -> nil
      [row] -> texts(row, "td")
    end
  end

  # User story (ADR-0040 §2 and §3, amendment of 2026-12-05):
  # As the operator whose plan does not add up to 100 %,
  # I want the section to say what its drift is measured against, with one worked
  # figure, and a sum above 100 % to stand out,
  # so that the target, the actual weight and the drift reconcile.
  #
  # Acceptance criteria:
  # - The plan's sum warns only above 100 %; below, which is a choice, it names
  #   the basis its drifts are measured against.
  # - The drift's ⓘ then says what is scaled up, and one target as it is stored
  #   and as it counts; a cash target is compared as it was entered.
  test "the plan's sum says what the drift is measured against" do
    portion = %{
      "en" => "— drift against the allocated portion",
      "de" => "— Abweichung gegen den verteilten Anteil"
    }

    # The basis the read answers, the plan's sum, the cash target, and the
    # category's target as stored and as compared; then the sum's clause, its
    # tone and what the drift's ⓘ adds.
    rows = [
      {"as stored", "full_plan", {"1", nil, "0.4", "0.4"}, "en", {"100.0%", :plain, nil}},
      {"cash alone", "full_plan", {"0.1", "0.1", nil, nil}, "en", {"10.0%", :plain, nil}},
      {"above 100 %", "full_plan", {"1.2", nil, "0.6", "0.6"}, "en", {"120.0%", :warns, nil}},
      {"a portion", "allocated_portion", {"0.8", nil, "0.4", "0.5"}, "en",
       {"80.0% #{portion["en"]}", :plain,
        "The plan allocates 80.0%: each target is scaled up to that portion before the " <>
          "comparison, so 40.0% counts as 50.0%. The unallocated rest does not show as drift."}},
      {"a portion", "allocated_portion", {"0.8", nil, "0.4", "0.5"}, "de",
       {"80,0\u00A0% #{portion["de"]}", :plain,
        "Der Plan verteilt 80,0\u00A0%: Jedes Soll wird vor dem Vergleich auf diesen Anteil " <>
          "hochgerechnet, 40,0\u00A0% zählen als 50,0\u00A0%. Der unverteilte Rest erscheint nicht als " <>
          "Abweichung."}},
      {"a portion beside cash", "allocated_portion", {"0.9", "0.1", "0.4", "0.45"}, "en",
       {"90.0% #{portion["en"]}", :plain,
        "The plan allocates 90.0%, 10.0% of it as the cash target: each category and " <>
          "position target is scaled up to fill what the cash target leaves before the " <>
          "comparison, so 40.0% counts as 45.0%. The cash target is compared as entered. " <>
          "The unallocated rest does not show as drift."}},
      {"a portion beside cash", "allocated_portion", {"0.9", "0.1", "0.4", "0.45"}, "de",
       {"90,0\u00A0% #{portion["de"]}", :plain,
        "Der Plan verteilt 90,0\u00A0%, davon 10,0\u00A0% als Cash-Ziel: Jedes Kategorie- und " <>
          "Positions-Soll wird vor dem Vergleich auf das hochgerechnet, was das Cash-Ziel " <>
          "übrig lässt, 40,0\u00A0% zählen als 45,0\u00A0%. Das Cash-Ziel wird wie eingegeben " <>
          "verglichen. Der unverteilte Rest erscheint nicht als Abweichung."}}
    ]

    label = %{"en" => "Σ target top level: ", "de" => "Σ Soll oberste Ebene: "}

    for {name, basis, plan, locale, {said, tone, tip}} <- rows do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)
      {sum, cash_target, target, compared} = plan
      core = category("Core", target: target, drift: "0", drift_target_weight: decimal(compared))

      drawn =
        body(
          allocation([core],
            cash: cash(value: "0", share: "0", target: cash_target, drift: "0"),
            drift_basis: basis,
            top_level_target_sum: Decimal.new(sum)
          )
        )

      at = {name, locale}
      total = {label[locale] <> said, tone}
      assert {at, toned(drawn, "[data-role='target-sum-top-level']")} == {at, total}

      tips = texts(drawn, "#tip-soll-ist [data-role='drift-basis-tip']")
      assert {at, tips} == {at, List.wrap(tip)}
    end
  end

  # User story (issue 319; ADR-0040 §3, DESIGN.md D3, #875; ADR-0040's
  # amendment of 2026-12-05, points 2 and 3):
  # As the operator setting target weights across a tree,
  # I want beside a parent what its children's targets add up to,
  # so that I spot targets that do not fit without being kept from saving
  # them.
  #
  # Acceptance criteria:
  # - A parent's hint compares the children's sum with its own target, a
  #   stored 0 % too, and warns where the two differ; a parent without a
  #   weight of its own is compared with nothing.
  test "a parent's hint says whether its children's targets fit" do
    for {name, {target, source, children}, hint} <- [
          {"children short of their parent", {"0.6", :own, "0.5"},
           {"subcategories: 50.0% of 60.0%", :warns}},
          {"children that add up", {"1", :own, "1"}, {"subcategories: 100.0% of 100.0%", :plain}},
          {"a plan set deeper in the tree", {"0.8", :children, "0.8"},
           {"subcategories Σ 80.0% (no own weight)", :plain}},
          {"a parent held at 0 %", {"0", :own, "0.3"}, {"subcategories: 30.0% of 0.0%", :warns}},
          {"a plan over 100 %", {"1.1", :own, "1.1"}, {"subcategories: 110.0% of 110.0%", :plain}}
        ] do
      parent =
        category("Core",
          target: target,
          drift: "0",
          target_source: source,
          child_target_sum: Decimal.new(children)
        )

      drawn = body(allocation([parent], top_level_target_sum: Decimal.new(target)))
      assert {name, toned(drawn, "[data-role='target-consistency-hint']")} == {name, hint}
    end
  end

  # User story (#468, #1532; ADR-0020; #1091, pick J10 A):
  # As the operator reading the allocation on a tree without a plan,
  # I want the hint to say where such a plan is written, by the API and the
  # agent on a built-in tree, whose page has no editor, by a link into the
  # editor on my own,
  # so that I am not sent to a dead end.
  #
  # Acceptance criteria:
  # - On a built-in tree the hint names the API and
  #   `portfolixir.targets.set` and carries no link, over a view too.
  # - On an own tree it links into the tree's page, on the view it reads.
  # - Only a view is called one, in the page's language too.
  test "the hint of a tree without a plan names the way to one" do
    deposit!(base_world(), "100", Clock.today())
    own = tree!("Regions")
    category!(own, "Europe")
    view = view!("Alles drin", :all)
    :ok = Classifications.ensure_builtins()

    built_in =
      Enum.find(Classifications.list_classifications(), &(&1.key == "asset_class"))

    everything = %{
      "en" => "No target plan yet — showing actual allocation only.",
      "de" => "Noch kein Soll-Plan — es wird nur die Ist-Aufteilung gezeigt."
    }

    agent = %{
      "en" =>
        "A target plan on a built-in tree is written over the API or by the agent " <>
          "(portfolixir.targets.set).",
      "de" =>
        "Ein Soll-Plan auf einem vordefinierten Baum wird über die API oder vom Agenten " <>
          "geschrieben (portfolixir.targets.set)."
    }

    for {tree, view_id, locale, words, links} <- [
          {built_in, nil, "en", "#{everything["en"]} #{agent["en"]}", []},
          {built_in, nil, "de", "#{everything["de"]} #{agent["de"]}", []},
          {built_in, view.id, "en",
           "No target plan for this view — showing actual allocation only. #{agent["en"]}", []},
          {own, nil, "en", "#{everything["en"]} Create a plan",
           ["/classifications/#{own.id}?view=total"]},
          {own, nil, "de", "#{everything["de"]} Plan anlegen",
           ["/classifications/#{own.id}?view=total"]},
          {own, view.id, "en",
           "No target plan for this view — showing actual allocation only. " <>
             "Create a plan for this view", ["/classifications/#{own.id}?view=#{view.id}"]},
          {own, view.id, "de",
           "Kein Soll-Plan für diese Ansicht — es wird nur die Ist-Aufteilung gezeigt. " <>
             "Plan für diese Ansicht anlegen", ["/classifications/#{own.id}?view=#{view.id}"]}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      hint =
        view_id |> read_and_draw(tree) |> node!("[data-role='no-plan-hint'][role='status']")

      row = {tree.name, view_id, locale}
      assert {row, text(hint)} == {row, words}
      assert {row, hint |> Floki.find("a") |> Floki.attribute("href")} == {row, links}
    end
  end

  # User story (#468; ADR-0020):
  # As the operator on a tree without a plan,
  # I want the actual weights alone,
  # so that no column stands empty and no sum of nothing is shown.
  #
  # Acceptance criteria:
  # - Neither the sum of the targets nor the columns of target and drift stand
  #   there; the hint stands on such a tree alone.
  test "a tree without a plan shows its actual weights alone" do
    held = [category("Core", value: "900", share: "0.9")]
    drawn = tree(allocation(held, has_plan: false))

    assert texts(drawn, "[data-role='target-sum-top-level']") == []
    assert length(texts(drawn, ".drift-table th")) == 3
    assert length(cells(drawn, "[data-role='allocation-category']")) == 3

    refute tree(allocation(held)) =~ "no-plan-hint"
  end

  # User story (UX-DR7, WCAG 1.4.1; ADR-0023, amendment of 2026-12-05; issue
  # 1149):
  # As the operator scanning the drifts,
  # I want an underweight coloured beside its minus sign, and nothing else,
  # so that it stands out, and no colour says what the figure does not.
  #
  # Acceptance criteria, on a category, a position, one no category names and
  # the cash, in the tree and in the flat list:
  # - Every figure is right-aligned; the drift is the table's subject, the
  #   column that stays in sight, and its head's tip says what it is.
  # - A drift that reads 0.00 is no underweight; one the plan sets no target
  #   for is a dash.
  test "a drift is coloured only where it reads as an underweight" do
    for {name, drift, shown, tone} <- [
          {"an underweight", "-92", "−92.00 EUR", ["is-negative"]},
          {"an overweight", "232", "232.00 EUR", []},
          {"one that reads as zero", "-0.004", "0.00 EUR", []},
          {"none", nil, "—", []}
        ] do
      row = [value: "100", share: "0.1", target: drift && "0.2", drift: drift]
      category = category("Core", row ++ [positions: [position("World ETF", row)]])
      allocation = allocation([category], cash: cash(row))
      loose = allocation([], unassigned: unassigned([position("Loose ETF", row)]))

      for {line, drawn, selector, count} <- [
            {"a category", tree(allocation), "[data-role='allocation-category']", 4},
            {"its position", tree(allocation), "[data-role='allocation-position']", 4},
            {"a position of none", tree(loose), "[data-role='allocation-position']", 4},
            {"the cash", tree(allocation), "[data-role='allocation-cash']", 4},
            {"a position in the list", flat(allocation), "[data-role='flat-position']", 3},
            {"one of no category in the list", flat(loose), "[data-role='flat-position']", 3},
            {"the cash in the list", flat(allocation), "[data-role='flat-cash']", 3}
          ] do
        at = {name, line}
        figures = drawn |> node!(selector) |> Floki.find("td.num")
        looks = List.duplicate(["num"], count - 1) ++ [["num", "col-subject" | tone]]
        assert {at, Enum.map(figures, &classes(&1, "td"))} == {at, looks}
        assert String.starts_with?(text(List.last(figures)), shown), inspect(at)
      end

      assert "col-subject" in classes(tree(allocation), ".drift-table th:last-child")
    end

    drawn = body(allocation([category("Core", target: "0.2", drift: "0")]))
    head = node!(drawn, ".drift-table th:last-child")
    assert attribute(head, "details > summary", "aria-label") == "Target/actual drift info"
    tip = attribute(drawn, ".drift-table", "aria-describedby")
    assert text(head, "##{tip}[role='tooltip']") =~ "drift is actual weight minus target weight"
  end

  # User story (#481 slice 2a and its fix round, ADR-0030; ADR-0023; #570):
  # As the operator steering per position, also one I do not own yet,
  # I want each position's row to say in words what is odd about it, and
  # what a corrective trade would look like,
  # so that the plan tells me what needs buying, and a blank hint reads as
  # „add a price“, not as a bug.
  #
  # Acceptance criteria, in the tree and in the flat list alike:
  # - The row shows the position's value, its actual share and its own
  #   target; the target's cell is empty without one.
  # - A planned position not held reads „not held“, inside a view „not held
  #   in this view“, with its whole underweight and what to buy; its hint
  #   names the day of the quote it is priced at, in the page's language.
  # - Without a quote the row says so, and how to get a hint.
  # - A target left behind by a move is „stale“ on the row it is about.
  # - A quantity below zero, which no depot can hold, is named as what it is:
  #   what an import left behind.
  test "a position's row says what is odd about it and what a trade would be" do
    unheld = [held: false, quantity: "0", target: "0.2", drift: "-216"]
    quoted = unheld ++ [trade: "-4.32", quote_date: ~D[2026-07-18]]

    held = [
      quantity: "8",
      value: "880",
      share: "0.815",
      target: "0.5",
      drift: "340",
      trade: "3.0909"
    ]

    add = "no quote — add a price to get a unit hint"

    moved =
      "This position target is stale: the security was moved or unassigned. It keeps counting " <>
        "under the category it was filed under until re-filed on the Classifications page."

    debris =
      "The derived holding quantity is negative — likely an unmodeled corporate action from an " <>
        "imported history. Repair the security's transaction history."

    # Each row's figures: value, actual share, target. The flat list has no
    # column for the target.
    for {name, locale, view, changes, chips, figures, drift, titles} <- [
          {"held", "en", nil, held, [], ["880.00", "81.5%", "50.0%"],
           "340.00 EUR Sell ≈ 3.09 units", []},
          {"not held", "en", nil, quoted, ["not held"], ["0.00", "0.0%", "20.0%"],
           "−216.00 EUR Buy ≈ 4.32 units", ["at quote from 2026-07-18"]},
          {"not held in the view", "en", 3, quoted, ["not held in this view"],
           ["0.00", "0.0%", "20.0%"], "−216.00 EUR Buy ≈ 4.32 units",
           ["at quote from 2026-07-18"]},
          {"not held, in German", "de", nil, quoted, ["ohne Bestand"],
           ["0,00", "0,0\u00A0%", "20,0\u00A0%"], "−216,00 EUR Kauf ≈ 4,32 Stück",
           ["zum Kurs vom 18.07.2026"]},
          {"no quote", "en", nil, unheld, ["not held", "no quote"], ["0.00", "0.0%", "20.0%"],
           "−216.00 EUR", [add]},
          {"a stale target", "en", nil, held ++ [stale: true], ["stale target"],
           ["880.00", "81.5%", "50.0%"], "340.00 EUR Sell ≈ 3.09 units", [moved]},
          {"below zero, without a target", "en", nil,
           [quantity: "-400", value: "-4000", share: "-0.4"], ["negative quantity"],
           ["−4,000.00", "−40.0%", ""], "—", [debris]}
        ] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)
      position = position("Moon ETF", changes)

      allocation =
        allocation([category("Core", target: "0.7", drift: "0", positions: [position])])

      named = Enum.join(["Moon ETF" | chips], " ")
      [value, share, _target] = figures

      for {mode, row, cells} <- [
            {:tree, node!(tree(allocation, view_id: view), "[data-role='allocation-position']"),
             [named] ++ figures ++ [drift]},
            {:flat, node!(flat(allocation, view_id: view), "[data-role='flat-position']"),
             [named, "Core", value, share, drift]}
          ] do
        at = {name, mode}
        assert {at, texts(row, "td")} == {at, cells}
        assert {at, texts(row, "td:first-child > span + span")} == {at, chips}
        assert {at, row |> Floki.find("[title]") |> Floki.attribute("title")} == {at, titles}
      end
    end
  end

  # User story (ADR-0023):
  # As the operator working the list position by position,
  # I want no hint where its quantity rounds to nothing,
  # so that I am never asked to sell 0.00 units; the drift stays.
  test "a hint says what it asks for, or is absent where that rounds to nothing" do
    for {quantity, hint} <- [
          {"0.005", " Sell ≈ 0.01 units"},
          {"0.0049", ""},
          {"0", ""},
          {"-0.0049", ""},
          {"-0.005", " Buy ≈ 0.01 units"},
          {nil, ""}
        ] do
      row = [value: "100", share: "0.1", target: "0.2", drift: "92"]
      held = position("World ETF", row ++ [trade: quantity])
      allocation = allocation([category("Core", row ++ [positions: [held]])])

      for {mode, drawn, selector} <- [
            {:tree, tree(allocation), "[data-role='allocation-position']"},
            {:flat, flat(allocation), "[data-role='flat-position']"}
          ] do
        at = {quantity, mode}
        assert {at, drawn |> cells(selector) |> List.last()} == {at, "92.00 EUR" <> hint}
      end
    end
  end

  # User story (issue #335, issue #407; ADR-0023, amendment of 2026-12-05):
  # As the operator steering a cash quote,
  # I want cash as a row beside the categories, and as a slice where there
  # is some,
  # so that an empty quote draws no phantom slice, and on the currency tree
  # each account counts in its own currency.
  #
  # Acceptance criteria:
  # - The row stands at zero with a dash for the target and the drift the
  #   plan does not set, each with its reason for a reader who hears it.
  # - On the currency tree, whose rows carry the cash, there is no row,
  #   slice or legend entry of its own.
  test "cash is a row of its own, and a slice only where there is some" do
    for {name, cash, in_tree, in_list, slices} <- [
          {"none, without a target", cash(value: "0", share: "0"),
           ["Cash", "0.00", "0.0%", "— No target", "— No drift: the plan sets no target"],
           ["Cash", "—", "0.00", "0.0%", "—"], []},
          {"some, with a target", cash(value: "200", share: "0.2", target: "0.1", drift: "100"),
           ["Cash", "200.00", "20.0%", "10.0%", "100.00 EUR"],
           ["Cash", "—", "200.00", "20.0%", "100.00 EUR"], ["#0ea5e9"]},
          {"in the currencies' rows", cash(value: "200", share: "0.2", distributed: true), nil,
           nil, []}
        ] do
      allocation =
        allocation([category("Core", value: "800", share: "0.8")], cash: cash)

      tree = tree(allocation)
      assert {name, cells(tree, "[data-role='allocation-cash']")} == {name, in_tree}
      assert {name, cells(flat(allocation), "[data-role='flat-cash']")} == {name, in_list}

      drawn = tree |> document() |> Floki.find("path.sunburst-seg[data-label='Cash']")
      assert {name, Enum.flat_map(drawn, &Floki.attribute(&1, "fill"))} == {name, slices}

      legend = Enum.filter(texts(tree, @legend <> " tbody th"), &(&1 == "Cash"))
      assert {name, length(legend)} == {name, length(slices)}
    end
  end

  # User story (owner request, reconsolidation follow-up and its fix round):
  # As the operator rebalancing,
  # I want the positions in one list by their signed drift, and sorted anew
  # by its heads,
  # so that the most overweight stands on top, the most underweight at the
  # bottom, and buys and sells never alternate.
  #
  # Acceptance criteria:
  # - The first order is the drift, overweight first; a click on a head
  #   sorts by it, a second one turns it over, and the head shows which.
  # - A category sorts by its name whatever its case.
  # - A row without the figure sorted by, cash and what is unassigned, stands
  #   last in either direction.
  test "the flat list ranks by signed drift, and by each head in both directions" do
    in_category = fn name, security, value, drift ->
      category(name,
        value: value,
        positions: [position(security, value: value, drift: drift)]
      )
    end

    allocation =
      allocation(
        [
          in_category.("Minor", "Small", "100", "-8"),
          in_category.("aggressive", "Tiny", "50", "6.8"),
          in_category.("Core", "World", "880", "232")
        ],
        unassigned: unassigned([position("Loose", value: "70")]),
        cash: cash(value: "30", share: "0.03")
      )

    for {clicks, order, head} <- [
          {[], ~w(World Tiny Small Loose Cash), "Drift ↓"},
          {["drift"], ~w(Small Tiny World Loose Cash), "Drift ↑"},
          {["value"], ~w(World Small Loose Tiny Cash), "Value ↓"},
          {["value", "value"], ~w(Cash Tiny Loose Small World), "Value ↑"},
          {["category"], ~w(Tiny World Small Loose Cash), "Category ↑"},
          {["category", "category"], ~w(Small World Tiny Loose Cash), "Category ↓"}
        ] do
      sort =
        Enum.reduce(clicks, Allocation.initial_state().flat_sort, fn key, sort ->
          {:ok, sort} = Allocation.sort(sort, key)
          sort
        end)

      drawn = flat(allocation, flat_sort: sort)
      assert {clicks, texts(drawn, "[data-role='position-name']")} == {clicks, order}
      assert {clicks, Enum.filter(texts(drawn, "th"), &(&1 =~ ~r/[↓↑]/))} == {clicks, [head]}
    end
  end

  # User story (#793; owner pick F1 of 2026-08-05; issue #730; #719):
  # As the operator reading the allocation's sunburst,
  # I want its plan, sum, view and day above it, the total in its centre,
  # the values in the legend, each slice named at a touch, and the same
  # figures as a table under it,
  # so that it is a chart of record, not a picture with prose.
  #
  # Acceptance criteria:
  # - Each slice carries its name, share, value and target for the tooltip,
  #   and a title of its own for a browser without the hook.
  # - The slices build up one after the other, the first at once.
  # - The centre is read out politely; the table is folded under the head
  #   the other charts' tables have, and says what it is.
  test "the sunburst names its plan, its total and its slices, and opens as a table" do
    tech = position("World ETF", value: "600", share: "0.6")

    core =
      category("Core", value: "600", share: "0.6", target: "0.7", drift: "-100", color: "#2563eb")

    child =
      category("Tech",
        value: "600",
        share: "0.6",
        parent_id: core.category_id,
        depth: 1,
        positions: [tech]
      )

    allocation =
      allocation([core, child],
        top_level_target_sum: Decimal.new("0.7"),
        cash: cash(value: "400", share: "0.4")
      )

    for {view, name} <- [{"Pension", "Pension"}, {nil, "Everything"}] do
      assert text(body(allocation, view_name: view), "[data-role='allocation-basis']") ==
               "Plan on Strategy · Σ target top level: 70.0% · View #{name}" <>
                 " · as of #{Format.date(Clock.today())}"
    end

    # Of several portfolios it is one, and the line names it: its total is not
    # the one of a tile beside it that reads them all.
    assert text(body(allocation, portfolio_name: "Synthetic"), "[data-role='allocation-basis']") =~
             ~r/\APortfolio Synthetic · Plan on Strategy · /

    drawn = body(allocation)
    assert attribute(drawn, "svg.sunburst", "phx-hook") == "SunburstTooltip"
    slices = drawn |> document() |> Floki.find("path.sunburst-seg")

    assert (for slice <- slices do
              read = &(slice |> Floki.attribute(&1) |> List.first())

              {read.("data-label"), read.("data-percent"), read.("data-value"),
               read.("data-target"), text(slice, "title")}
            end) == [
             {"Core", "60.0%", "600.00", "70.0%", "Core · 60.0%"},
             {"Tech", "60.0%", "600.00", nil, "Tech · 60.0%"},
             {"Cash", "40.0%", "400.00", nil, "Cash · 40.0%"},
             {"World ETF", "60.0%", "600.00", nil, "World ETF · 60.0%"}
           ]

    assert Enum.flat_map(slices, &Floki.attribute(&1, "style")) ==
             for(delay <- [0, 300, 600, 900], do: "--seg-delay: #{delay}ms")

    assert text(drawn, "[data-role='sunburst-centre'][aria-live='polite']") ==
             "Allocated 1,000.00 EUR 100.0%"

    assert legend(drawn) == [
             {"Core", "60.0", "600", "600.00"},
             {"Cash", "40.0", "400", "400.00"},
             {"Total", "100.0", "1,000", "1,000.00"}
           ]

    disclosure = "details[data-role='allocation-disclosure']"
    assert attribute(drawn, disclosure, "open") == nil
    assert text(drawn, disclosure <> " > summary.disclosure-summary") == "Data as table"

    assert text(drawn, disclosure <> " [data-role='allocation-table-purpose']") ==
             "Category, value, actual, target and drift — the sunburst as rows."

    assert cells(drawn, disclosure <> " [data-role='allocation-category'][data-name='Core']") ==
             ["▸ Core", "600.00", "60.0%", "70.0%", "−100.00 EUR"]
  end

  # User story (#499, #500 and the fix round):
  # As the operator with holdings no category names,
  # I want them under one name in the chart, its legend and the table, a row
  # that opens onto them, and the way to where I assign them,
  # so that a large unassigned share is something to act on, not a dead end.
  #
  # Acceptance criteria:
  # - The row opens onto its positions, each with its value and share, and a
  #   dash for the target and the drift it does not have; its figures stand at
  #   the right, as every row's.
  # - The line under the table says how much it is and links to the tree's
  #   page; without such holdings there is neither the row nor the line.
  test "what no category names is Unassigned, opens onto its positions and links on" do
    loose = unassigned([position("Loose ETF", value: "100", share: "0.1")])
    core = category("Core", value: "900", share: "0.9")
    allocation = allocation([core], unassigned: loose)

    closed = body(allocation)
    toggle = "[data-role='toggle-positions'][phx-value-category-id='unassigned']"

    assert {"Unassigned", "10.0", "100", "100.00"} in legend(closed)
    assert attribute(closed, "path[data-label='Unassigned']", "fill") == "#9ca3af"
    assert texts(closed, "tr:has(#{toggle}) td") == ["▸ Unassigned", "100.00", "10.0%", "—", "—"]
    assert length(texts(closed, "tr:has(#{toggle}) td.num")) == 4
    assert attribute(closed, toggle, "aria-expanded") == "false"
    assert texts(closed, "[data-role='allocation-position']") == []

    assert text(closed, "[data-role='unassigned-hint']") ==
             "10.0% of holdings aren't assigned to a category. " <>
               "Assign them on the Classifications page"

    assert attribute(closed, "[data-role='unassigned-hint'] a", "href") == "/classifications/7"

    {:ok, expanded} = Allocation.toggle_category(MapSet.new(), "unassigned")
    opened = body(allocation, expanded: expanded)

    assert attribute(opened, toggle, "aria-expanded") == "true"

    assert cells(opened, "[data-role='allocation-position']") ==
             ["Loose ETF", "100.00", "10.0%", "—", "—"]

    without = body(allocation([core]))
    refute text(without) =~ "Unassigned"
    assert document(without) |> Floki.find("[data-role='unassigned-hint']") == []
  end

  # User story (Sprint 46 W4; the redesign of 2027-01-01, board 01 ③):
  # As the operator reading what the ring is made of,
  # I want its legend as a table, the largest part first and the sum at its
  # foot,
  # so that I compare shares and amounts down a column and see that they are
  # the whole.
  #
  # Acceptance criteria:
  # - A head names the columns, the share in percent and the amount in the
  #   read's currency; the figures are without cents, the exact amount a
  #   tooltip and what a screen reader hears.
  # - The entries stand by their value, whatever the tree's order, what no
  #   category names and the cash among them; each wears its piece's colour.
  # - An entry the ring cannot draw, below zero, stands in the table too, so
  #   the column adds up to its foot; one with no value does not.
  # - With nothing to draw there is no table.
  # - The privacy mode hides the amounts and keeps the shares.
  test "the ring's legend is a table by size with the sum at its foot" do
    allocation =
      allocation(
        [
          category("Bonds", value: "150", share: "0.15", color: "#0f766e"),
          category("Equities", value: "500", share: "0.5", color: "#2563eb"),
          category("Planned only", value: "0", share: "0")
        ],
        unassigned:
          [position("Loose ETF", value: "50", share: "0.05")]
          |> unassigned()
          |> Map.merge(%{market_value: Decimal.new(50), actual_weight: Decimal.new("0.05")}),
        cash: cash(value: "300", share: "0.3")
      )

    drawn = body(allocation)

    assert texts(drawn, @legend <> " thead th") == ["Category", "%", "EUR"]

    assert legend(drawn) == [
             {"Equities", "50.0", "500", "500.00"},
             {"Cash", "30.0", "300", "300.00"},
             {"Bonds", "15.0", "150", "150.00"},
             {"Unassigned", "5.0", "50", "50.00"},
             {"Total", "100.0", "1,000", "1,000.00"}
           ]

    colour = &attribute(drawn, "path.sunburst-seg[data-label='#{&1}']", "fill")

    assert drawn
           |> document()
           |> Floki.find(@legend <> " tbody .entries__swatch")
           |> Floki.attribute("style") ==
             for(name <- ~w(Equities Cash Bonds Unassigned), do: "background:#{colour.(name)}")

    PrivacyMode.put(true)
    hidden = body(allocation)

    assert texts(hidden, @legend <> " tbody td[data-role='allocation-share']") ==
             ~w(50.0 30.0 15.0 5.0)

    refute text(hidden, @legend) =~ "500"
  end

  # User story (#1358, the line on the warning of a plan over 100 %):
  # As the operator whose plan asks for more than there is,
  # I want the note's link to open that plan's editor,
  # so that I do not look for the tree and the view again.
  #
  # Acceptance criteria:
  # - Each row: whether the tree is a built-in one, whose page has no plan
  #   editor, and where the note leads: to the editor, or nowhere but to the
  #   sentence on how such a plan is written.
  test "the note on a plan over 100 % opens that plan's editor" do
    for {built_in, href, said} <- [
          {false, ["/classifications/7?view=3&form=plan"], false},
          {true, [], true}
        ] do
      over =
        allocation([category("Core", value: "800", share: "0.8", target: "1.05")],
          top_level_target_sum: Decimal.new("1.05"),
          classification_built_in: built_in
        )

      note = over |> body(view_id: 3) |> node!("[data-role='plan-overshoot-note']")
      assert {built_in, note |> Floki.find("a") |> Floki.attribute("href")} == {built_in, href}
      assert {built_in, text(note) =~ ClassificationName.builtin_plan_note()} == {built_in, said}
    end
  end

  # User story (ADR-0023, amendment of 2026-12-05, point 4):
  # As the operator tapping a piece of the sunburst,
  # I want a target named only where the plan sets one,
  # so that cash, an unfiled holding and a category the plan leaves out never
  # read "target 0.0 %" for a target nobody set.
  #
  # Acceptance criteria:
  # - Every piece drawn stands in the table: the category the plan names carries
  #   its target for the pointer and for the tap; the category it leaves out and
  #   the cash without a target, whose weight the read answers as 0, carry none,
  #   and neither does the unassigned pot or a position.
  test "a piece of the sunburst carries a target only where its row has one" do
    # A quarter each.
    quarter = [value: "100", share: "0.25"]
    held = &[position(&1, quarter)]

    allocation =
      allocation(
        [
          category("Growth", quarter ++ [target: "0.4", positions: held.("World ETF")]),
          category("Legacy", quarter)
        ],
        unassigned: Map.put(unassigned(held.("Loose ETF")), :actual_weight, Decimal.new("0.25")),
        cash: cash(quarter)
      )

    pieces =
      for piece <- allocation |> body() |> document() |> Floki.find("path.sunburst-seg"),
          read = &attribute(piece, "path", &1),
          do: {read.("data-label"), read.("data-target"), read.("phx-value-target")}

    assert pieces == [
             {"Growth", "40.0%", "40.0%"},
             {"Legacy", nil, nil},
             {"Unassigned", nil, nil},
             {"Cash", nil, nil},
             {"World ETF", nil, nil},
             {"Loose ETF", nil, nil}
           ]
  end

  # User story:
  # As the operator reading an allocation that holds import debris,
  # I want a category an oversold holding takes below zero to stay in the table,
  # so that I find the debris and the healthy holding beside it, while the
  # sunburst stays a picture of what can be drawn.
  describe "a category an oversold holding takes below zero" do
    test "stays in the table and out of the picture" do
      # 500 − 520 = −20 beside 2 000 and 500 cash.
      drawn = debris(13, 20, 500)

      assert values(drawn) == [{"Satellites", "−20.00"}, {"Core", "2,000.00"}]

      marked =
        for row <- Floki.find(drawn, "tr[data-role='allocation-position']"),
            do:
              {text(row, "[data-role='position-name']"),
               texts(row, "[data-role='negative-holding']")}

      assert marked == [
               {"Sound Co.", []},
               {"Doomed Co.", ["negative quantity"]},
               {"Core Test Fund", []}
             ]

      assert slices(drawn) == ["Core", "Cash", "Core Test Fund"]

      assert legend(drawn) == [
               {"Core", "80.6", "2,000", "2,000.00"},
               {"Cash", "20.2", "500", "500.00"},
               {"Satellites", "#{Format.percent(Decimal.new("-0.008"))}",
                Format.whole_money(Decimal.new(-20)), Format.money(Decimal.new(-20))},
               {"Total", "100.0", "2,480", "2,480.00"}
             ]

      assert "is-undrawn" in classes(drawn, @legend <> " tbody tr:last-child .entries__swatch")
      refute "is-undrawn" in classes(drawn, @legend <> " tbody tr:first-child .entries__swatch")

      # The next category starts at twelve o'clock, the middle of the figure's
      # 140 units.
      assert "M 70.0 " <> _ = attribute(drawn, "path.sunburst-seg[data-label='Core']", "d")
    end

    test "draws nothing where the whole total is below zero" do
      # 500 − 1 200 = −700 beside 400: the total is −300, a share of which says
      # nothing.
      drawn = debris(30, 4, 0)

      assert values(drawn) == [{"Satellites", "−700.00"}, {"Core", "400.00"}]
      assert slices(drawn) == []
      assert legend(drawn) == []
    end
  end

  # Satellites holds Sound Co., 10 at 50, beside `oversold` shares of Doomed Co.
  # at 40 that left a depot which never held them; Core holds `core` at 100. The
  # deposit leaves `cash`.
  defp debris(oversold, core, cash) do
    world = base_world()
    deposit!(world, "#{500 + core * 100 + cash}", day(-9))

    [sound, doomed, fund] =
      for {name, close} <- [{"Sound Co.", "50"}, {"Doomed Co.", "40"}, {"Core Test Fund", "100"}] do
        security = create_security!(name: name)
        put_quote!(security, day(0), close)
        security
      end

    buy!(world, sound, quantity: "10", price: "50", date: day(-8))
    buy!(world, fund, quantity: "#{core}", price: "100", date: day(-8))
    delivery!(world, "outbound_delivery", doomed, "#{oversold}", day(-7))

    tree = tree!("Steering")
    satellites = category!(tree, "Satellites")
    assign!(sound, satellites)
    assign!(doomed, satellites)
    assign!(fund, category!(tree, "Core"))

    nil |> read_and_draw(tree) |> document()
  end

  defp values(drawn) do
    for row <- Floki.find(drawn, "tr[data-role='allocation-category']"),
        do: {attribute(row, "tr", "data-name"), row |> texts("td") |> Enum.at(1)}
  end

  defp slices(drawn),
    do: drawn |> Floki.find("path.sunburst-seg") |> Floki.attribute("data-label")
end
