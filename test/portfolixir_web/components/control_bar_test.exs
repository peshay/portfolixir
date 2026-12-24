defmodule PortfolixirWeb.Components.ControlBarTest do
  # `ControlBar.bar/1`, the one bar of labelled controls (issue 1435,
  # Sprint 29 L1; DESIGN.md, amendment of 2026-11-08 "Labelled controls
  # start on one edge", and the anatomy of the control bar; board
  # `ux-design-2026-11-12-sprint29/06-control-bar`, inventory §1 and §2).
  # The markup is pinned here, with a rule in `app.css` for every width a bar
  # can name; where the boxes land is measured in
  # `test/browser/control_bar_test.exs`. The stacked chart's bar, its first
  # user, is in `stacked_chart_bar_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.ControlBar

  @css File.read!("priv/static/app.css")

  defp query(html, selector), do: html |> LazyHTML.from_fragment() |> LazyHTML.query(selector)

  defp count(html, selector), do: html |> query(selector) |> Enum.count()

  # User story (issue 1435, inventory §2):
  # As the developer building a bar of labelled controls,
  # I want one component that takes each control with its label,
  # so that every bar lays its controls out by the same rule and none is
  # built as a wrapping row of label and control pairs again.
  #
  # Acceptance criteria:
  # - The bar is `div.control-bar` with its fold and its floor as classes
  #   (`control-bar--fold-760 control-bar--floor-330` by default), the
  #   caller's attributes passed through.
  # - Each group is `.control-bar__group`: its label `.control-bar__label`
  #   first, then the caller's control, one element.
  # - A label for a select or a field is `<label for>`; a segmented
  #   control's or a chip family's label is a `span` with the id the control
  #   names in its `aria-labelledby`.
  # - A group can be a form (its id and `phx-change`), so a select's change
  #   reaches the LiveView with the label inside the form.
  # - A group without a label keeps its control in the control column
  #   (`.control-bar__group--bare`), as the journal's checkbox will (board
  #   06 ①).
  # - The head (the stacked chart's breadcrumb) stands before the controls,
  #   outside them.
  test "a group is its label, then its control; a select's label is a label for it" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <ControlBar.bar data-role="probe-bar">
        <:head><nav data-role="probe-head">Path</nav></:head>
        <:group label="Level" label_id="probe-level-label">
          <div class="segmented-control" role="group" aria-labelledby="probe-level-label">
            <button type="button" class="segmented-control__option">One</button>
          </div>
        </:group>
        <:group label="Tree" for="probe-tree" form={[id: "probe-form", "phx-change": "pick"]}>
          <select id="probe-tree" name="tree"><option value="1">A</option></select>
        </:group>
        <:group>
          <label><input type="checkbox" name="all" /> All</label>
        </:group>
      </ControlBar.bar>
      """)

    assert count(
             html,
             "div.control-bar.control-bar--fold-760.control-bar--floor-330[data-role='probe-bar']"
           ) == 1

    assert count(html, ".control-bar > nav[data-role='probe-head'] + .control-bar__controls") ==
             1

    assert count(html, ".control-bar__controls > .control-bar__group") == 3

    assert count(
             html,
             "span.control-bar__group > span.control-bar__label#probe-level-label:first-child + div.segmented-control"
           ) == 1

    assert count(
             html,
             "form#probe-form.control-bar__group[phx-change='pick'] > label.control-bar__label[for='probe-tree']:first-child + select#probe-tree"
           ) == 1

    assert count(html, ".control-bar__group.control-bar__group--bare > label > input") == 1
    assert count(html, ".control-bar__group--bare .control-bar__label") == 0
    assert html |> query(".control-bar__label") |> LazyHTML.text() =~ "Level"
  end

  # User story (S37 closing act, L):
  # As the developer labelling a field whose unit stands behind it as a
  # decorative sign,
  # I want to give the label that unit for a screen reader,
  # so that the field's name says what the figure is while the bar looks
  # and measures as before.
  #
  # Acceptance criteria:
  # - `label_unit` is written after the label's text inside the label, in
  #   a `span.visually-hidden`, with a space before it.
  # - A group without `label_unit` has no such span.
  test "a label can carry its unit for a screen reader" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <ControlBar.bar>
        <:group label="Share" label_unit="in percent" for="probe-share">
          <input id="probe-share" type="number" />
        </:group>
        <:group label="Tree" for="probe-tree">
          <select id="probe-tree" name="tree"><option value="1">A</option></select>
        </:group>
      </ControlBar.bar>
      """)

    assert html |> query("label[for='probe-share']") |> LazyHTML.text() == "Share in percent"

    assert html |> query("label[for='probe-share'] > span.visually-hidden") |> LazyHTML.text() ==
             " in percent"

    assert html |> query("label[for='probe-tree']") |> LazyHTML.text() == "Tree"
    assert count(html, "label[for='probe-tree'] span") == 0
  end

  # User story (issue 1435, inventory §2 "When the bar folds"):
  # As the developer moving a bar onto the component,
  # I want to say at which width the bar becomes a label column and at
  # which its labels move above their controls,
  # so that a bar whose families never fit one line folds always, and one
  # whose full-width control cannot stand beside a label column takes the
  # floor.
  #
  # Acceptance criteria:
  # - `fold` is one of 560, 760, 780, 860, 900, 960 or `:always`; `floor`
  #   one of 330, 380, 560 or `:always`; each becomes the class
  #   `control-bar--fold-<w>` / `control-bar--floor-<w>` (780, 860 and 380
  #   since PR 2's closing act measured the bars in the fallback font too,
  #   where 840 and 340 left the sale's comparison 6.5 px and the stacked
  #   chart's label column none).
  # - A width outside these lists is refused when the bar renders, so no bar
  #   carries a class without a rule.
  test "the fold and the floor are named widths, each a class" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <ControlBar.bar fold={:always} floor={560}>
        <:group label="Account" label_id="probe-account-label">
          <div role="group" aria-labelledby="probe-account-label">chips</div>
        </:group>
      </ControlBar.bar>
      """)

    assert count(html, "div.control-bar.control-bar--fold-always.control-bar--floor-560") == 1

    html =
      rendered_to_string(~H"""
      <ControlBar.bar fold={780} floor={380}>
        <:group label="Account">x</:group>
      </ControlBar.bar>
      """)

    assert count(html, "div.control-bar.control-bar--fold-780.control-bar--floor-380") == 1

    # The widths the fallback font retired are refused.
    assert_raise ArgumentError, ~r/fold/, fn ->
      rendered_to_string(~H"""
      <ControlBar.bar fold={840}>
        <:group label="Account">x</:group>
      </ControlBar.bar>
      """)
    end

    assert_raise ArgumentError, ~r/floor/, fn ->
      rendered_to_string(~H"""
      <ControlBar.bar floor={340}>
        <:group label="Account">x</:group>
      </ControlBar.bar>
      """)
    end

    assert_raise ArgumentError, ~r/fold/, fn ->
      rendered_to_string(~H"""
      <ControlBar.bar fold={700}>
        <:group label="Account">x</:group>
      </ControlBar.bar>
      """)
    end
  end

  # User story (issue 1435, inventory §2 "When the bar folds"):
  # As the developer naming a width for a bar,
  # I want every width the component accepts to have its rule,
  # so that no bar carries a class the stylesheet does not know.
  #
  # Acceptance criteria:
  # - Each `fold` and each `floor` the component renders has its class's rule
  #   in app.css, inside the container query of that width, or outside any
  #   for `:always`.
  # - app.css has no rule for a width the component refuses.
  test "every width a bar can name has its rule" do
    queries = Regex.scan(~r/@container control-bar \(max-width: (\d+)px\) \{(.*?)\n\}/s, @css)
    ruled = for [_, width, block] <- queries, rule <- rules(block), do: {width, rule}

    for {width, {_kind, named}} <- ruled, do: assert(named == width)

    always = Enum.filter(rules(@css), fn {_kind, width} -> width == "always" end)
    widths = [:always | Enum.to_list(300..1000//10)]

    folds = for width <- widths, renders?(width, :always), do: {"fold", "#{width}"}
    floors = for width <- widths, renders?(:always, width), do: {"floor", "#{width}"}

    in_css = Enum.uniq(always ++ Enum.map(ruled, fn {_width, rule} -> rule end))
    assert Enum.sort(in_css) == Enum.sort(folds ++ floors)
  end

  # The widths a stylesheet's text gives the controls a layout for.
  defp rules(css) do
    for [_, kind, width] <-
          Regex.scan(~r/\.control-bar--(fold|floor)-(\w+) > \.control-bar__controls/, css),
        do: {kind, width}
  end

  defp renders?(fold, floor) do
    assigns = %{fold: fold, floor: floor}

    rendered_to_string(~H"""
    <ControlBar.bar fold={@fold} floor={@floor}>
      <:group label="Account">x</:group>
    </ControlBar.bar>
    """) =~ "control-bar--fold-#{fold} control-bar--floor-#{floor}"
  rescue
    ArgumentError -> false
  end
end
