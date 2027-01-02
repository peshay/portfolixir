defmodule PortfolixirWeb.DesignConformanceCssTest do
  # Rules of the design that hold on every page, also on one that no walk of
  # test/browser opens. What a page looks like is measured there
  # (tables_and_merge_preview.js, control_states.js); here stands which rule
  # of the stylesheet, or which markup, departs from the shared one.
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Portfolixir.Stylesheet

  # The generic rule, and how specific its `td.num` is: ids, classes,
  # elements.
  @generic "th.num, td.num { text-align: right; }"
  @td_num {0, 1, 1}

  # The cells that outrank the generic rule and stand on the left on purpose.
  @stacked "the row is a block of lines on a phone, its figures under their labels"
  @name "a row's name, no figure"
  @not_on_the_right_edge %{
    ".data-table thead th" => "the generic rule names this head itself (`thead th.num`)",
    ~s(.import-books tbody th[scope="row"]) => @name,
    ".dashboard-widget .widget-distance-table tbody th.widget-distance-table__name" => @name,
    ".widget-drift-table tbody th" => @name,
    ".months-table thead th" =>
      "a month's name over its shaded cells, whose figures stand in their middle",
    ".band-table thead th" => "turned on its side, a head is its line's name on the left",
    ".crash-table td.crash-days" => @stacked,
    ".crash-unmatched .crash-windows-table td.crash-actions" => @stacked,
    (".dashboard-widget .widget-distance-table tbody " <>
       "td:is(.widget-distance-table__high, .widget-distance-table__drawdown)") => @stacked,
    ".dashboard-grid > .dashboard-widget.widget--row table[data-rows] > tbody > tr > :is(td, th)" =>
      @stacked,
    ~s{.dashboard-grid > .dashboard-widget.widget--row table[data-rows="wide"] > tbody > tr > :is(td, th)} =>
      @stacked,
    ~s{.dashboard-grid > .dashboard-widget.widget--row table[data-rows="wider"] > tbody > tr > :is(td, th)} =>
      @stacked
  }

  @fields_and_buttons ~w(input select textarea button
                         .button .button-primary .button-ghost .button-danger)

  # The fields and buttons with a height of their own.
  @mark "a mark of 14 px, no box"
  @lines "a text of several lines"
  @not_the_shared_height %{
    ~s(input[type="checkbox"]) => @mark,
    ~s(input[type="radio"]) => @mark,
    ~s(.checkbox-row input[type="checkbox"]) => @mark,
    "textarea" => @lines,
    ".overview-notes textarea" => @lines,
    ".search-field input" => "the frame around it is the field",
    ".control-bar__group > select" => "as high as the options of the segmented control beside it",
    ".widget-allocation-switch select" => "as high as the switch beside it",
    ".liquidity-role-field select" => "a small choice inside a line of the accounts table",
    ".new-dashboard__name input" => "alone on its line, at the head of its dialog",
    ".fall__name > button" => "a fall's name; its target is the whole entry it stands in",
    ".crash-benchmark-form select" => "alone on its line, its buttons under it",
    ~s(.recolor-label input[type="color"]) =>
      "without effect: the shared least height is above it, so the swatch is 34 px too",
    ".crash-edit-form input" =>
      "30 px beside buttons of 34 px, against the rule: found on 2026-12-23, for the polish list"
  }

  # User story (#833, #869; DESIGN.md → Components → data-table.cell and
  # Numeric inputs; the test review, G-143):
  # As the maintainer reading any table in the app, or typing a figure,
  # I want no table and no form to take its figures off the right edge by a
  # rule of its own,
  # so that a column can be compared on a page that no walk measures too.
  #
  # Acceptance criteria:
  # - A rule that outranks the generic one (`td.num`), being more specific,
  #   as specific and later, or `!important`, sets no other alignment than
  #   the right one on a cell or an input, however it spells it.
  # - A cell that stands on the left on purpose is named with its reason, and
  #   a name no rule needs any more goes.
  test "no rule takes a figure off its column's right edge" do
    turned = turned_figures(Stylesheet.css())

    assert only_named(turned, @not_on_the_right_edge) == :ok,
           "a cell whose rule outranks the generic `.num` one excludes `.num`, or is named with " <>
             "its reason: #{inspect(only_named(turned, @not_on_the_right_edge))}"
  end

  # The check above, attacked, each rule after the generic one.
  test "a rule that takes a figure off the right edge is found however it is written" do
    refute_found = [
      "td { text-align: start; }",
      ".new-table td { text-align: right; }",
      ".new-table td:not(.num) { text-align: left; }",
      ".new-table caption { text-align: left; }"
    ]

    for css <- refute_found, do: assert({css, turned_figures(@generic <> css)} == {css, []})

    for {name, css, found} <- [
          {"a table's own cells", ".new-table th, .new-table td { text-align: start; }",
           [".new-table th", ".new-table td"]},
          {"cells by their place", ".new-table td:not(:first-child) { text-align: left; }",
           [".new-table td:not(:first-child)"]},
          {"either cell", ".new-table > tbody > tr > :is(td, th) { text-align: center; }",
           [".new-table > tbody > tr > :is(td, th)"]},
          {"on a phone", "@media (width < 600px) { .new-table td { text-align: left; } }",
           [".new-table td"]},
          {"without rank, but important", "td { text-align: left !important; }", ["td"]},
          {"a typed figure", ".new-form input { text-align: left; }", [".new-form input"]}
        ] do
      assert {name, turned_figures(@generic <> css)} == {name, found}
    end

    # As specific as the generic rule, a rule before it loses.
    assert turned_figures(".new-table td { text-align: left; }" <> @generic) == []
    assert turned_figures("#new td { text-align: left; }" <> @generic) == ["#new td"]
  end

  # User story (#412; DESIGN.md → Components → forms and inputs, UX-DR14; the
  # test review, G-144):
  # As the maintainer entering data on any page,
  # I want no form to give its fields or buttons a height of their own,
  # so that a row of them ends on one edge on a page no walk measures too.
  #
  # Acceptance criteria:
  # - A rule for an input, a select, a textarea or a button sets no other
  #   height than the shared 34 px, or inside an at-rule the 44 px of a touch
  #   screen.
  # - A compact control is named with its reason, and a name no rule needs any
  #   more goes.
  test "no rule gives a field or a button a height of its own" do
    own = own_heights(Stylesheet.css())

    assert only_named(own, @not_the_shared_height) == :ok,
           "a field or a button is 34 px high (44 px on a touch screen), or is named with its " <>
             "reason: #{inspect(only_named(own, @not_the_shared_height))}"
  end

  # The check above, attacked.
  test "a height of its own is found however it is written" do
    for css <- [
          ".new-form input { min-height: 34px; }",
          ".new-form label { min-height: 20px; }",
          "@media (pointer: coarse) { .new-form button { min-height: 44px; } }"
        ],
        do: assert({css, own_heights(css)} == {css, []})

    for {name, css, found} <- [
          {"every select", "select { min-height: 28px; }", ["select"]},
          {"one form's fields", ".inline-form input { min-height: 26px; }",
           [".inline-form input"]},
          {"two fields at once", ".new-form :is(input, select) { min-height: 30px; }",
           [".new-form :is(input, select)"]},
          {"a higher box", ".new-form > label select:focus { height: 40px; }",
           [".new-form > label select:focus"]},
          {"a button by its class", ".new-form .button-primary { min-height: 28px; }",
           [".new-form .button-primary"]},
          {"on a phone", "@media (width < 600px) { .new-form button { min-height: 28px; } }",
           [".new-form button"]},
          {"the touch height at a desk", ".new-form input { min-height: 44px; }",
           [".new-form input"]}
        ] do
      assert {name, own_heights(css)} == {name, found}
    end
  end

  # User story (#854, DESIGN.md → Data as table — one disclosure; board
  # ux-design-2026-09-23/04-tab-row-and-disclosure, "after"):
  # As a local portfolio maintainer opening a table behind a disclosure,
  # I want exactly one marker on the summary — the chevron that turns when it
  # opens —
  # so that the row does not read "▸ ›" with two arrows pointing at nothing.
  #
  # Acceptance criteria:
  # - No `.disclosure-summary::before` rule draws a triangle in app.css.
  # - Every `<summary>` of the class `disclosure-summary` in the templates,
  #   whatever else it carries, renders the chevron icon, so dropping the
  #   triangle leaves none of them without a marker. The one exception is a
  #   picker trigger whose own icon names it (the positions' "Columns"
  #   picker, converted to `.popover` by #850).
  test "a disclosure summary carries exactly one marker, the chevron" do
    refute File.read!("priv/static/app.css") =~ ~r/\.disclosure-summary::before\s*\{/

    summaries =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          [summary] <- Regex.scan(~r/<summary\b.*?<\/summary>/s, File.read!(path)),
          summary =~ ~r/\A<summary[^>]*\bdisclosure-summary\b/,
          not (summary =~ "gettext(\"Columns\")"),
          do: {path, summary}

    assert length(summaries) > 20

    missing =
      for {path, summary} <- summaries, not (summary =~ "disclosure-chevron"), do: path

    assert missing == [], "disclosure summaries without the chevron: #{inspect(missing)}"
  end

  defp only_named(found, named) do
    case {found -- Map.keys(named), Map.keys(named) -- found} do
      {[], []} -> :ok
      {unnamed, unneeded} -> [without_a_name: unnamed, named_for_nothing: unneeded]
    end
  end

  defp turned_figures(css) do
    rules = css |> Stylesheet.rules() |> Enum.with_index()
    {_rule, generic} = Enum.find(rules, fn {{list, _}, _} -> "td.num" in selectors(list) end)

    for {{list, declarations}, at} <- rules,
        [align] <- Regex.scan(~r/text-align:\s*([^;]+)/, declarations, capture: :all_but_first),
        not (align =~ ~r/^(?:right|end)\b/),
        selector <- selectors(list),
        names?(subject(selector), ~w(th td input)),
        not (selector =~ ":not(.num)"),
        align =~ "!important" or {specificity(selector), at} > {@td_num, generic},
        uniq: true,
        do: selector
  end

  defp own_heights(css) do
    css = Regex.replace(~r{/\*.*?\*/}s, css, "")
    outside = Regex.replace(~r/@(?:media|container|supports)[^{]*(\{(?:[^{}]|(?1))*\})/, css, "")
    always = MapSet.new(Stylesheet.rules(outside))

    for {list, declarations} = rule <- Stylesheet.rules(css),
        [height] <-
          Regex.scan(
            ~r/(?<![\w-])(?:min-)?(?:height|block-size):\s*([^;]+)/,
            declarations,
            capture: :all_but_first
          ),
        height != "34px" and (height != "44px" or rule in always),
        selector <- selectors(list),
        names?(subject(selector), @fields_and_buttons),
        uniq: true,
        do: selector
  end

  # A rule's selectors; a comma inside `:is()` parts none.
  defp selectors(list),
    do: ~r/,\s*(?![^()]*\))/ |> Regex.split(list) |> Enum.map(&String.trim/1)

  # The part of a selector that names the element itself, the last one.
  defp subject(selector) do
    [subject] = Regex.run(~r/(?:\((?:[^()]|\([^()]*\))*\)|\[[^\]]*\]|[^\s>+~()\[\]])+$/, selector)
    subject
  end

  # Whether a selector's subject is one of the elements (or classes) named, as
  # it stands or in a list (`:is(td, th)`).
  defp names?(subject, names) do
    listed =
      case Regex.run(~r/^:(?:is|where)\(([^()]*)\)/, subject, capture: :all_but_first) do
        [list] -> String.split(list, ~r/,\s*/)
        nil -> [subject]
      end

    Enum.any?(listed, &(Regex.run(~r/^\.?[\w-]+/, &1) in Enum.map(names, fn name -> [name] end)))
  end

  # Ids, classes and elements of a selector. A list inside `:is()` counts
  # whole, which errs towards more.
  defp specificity(selector) do
    classes = ~r/\[[^\]]*\]|:nth-[\w-]+\([^)]*\)|(?<!:):(?!(?:is|not|has|where)\()[\w-]+/
    selector = Regex.replace(classes, selector, ".c")

    [~r/#[\w-]+/, ~r/\.[\w-]+/, ~r/(?<![\w.#:-])[a-z][\w-]*/]
    |> Enum.map(&length(Regex.scan(&1, selector)))
    |> List.to_tuple()
  end
end
