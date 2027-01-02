defmodule PortfolixirWeb.DashboardAnatomyTest do
  # The widget anatomy as shared components (Sprint 32 L1; board
  # ux-design-2026-11-25-sprint32/07 ②; D-12; DESIGN.md → "The widget
  # anatomy and the one surface"): the head on one line, the headline
  # figure, the list row, the bar under comparable figures, the warning
  # line and the one-line footer, each one function component in
  # `PortfolixirWeb.Dashboard.Widget` that every kind draws with. This
  # module checks the markup each component draws; what the browser makes
  # of it (one line, nothing cut, no box, the one surface) is measured by
  # test/browser/widget_anatomy_test.exs. Synthetic values only.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # An item as the page hands it to a kind (`Widget.items/3`, then
  # `Widget.with_period/3`): „Tops und Flops“ at S on a stored dashboard.
  defp item(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "movers",
        index: 0,
        size: "S",
        col: 1,
        row: 1,
        w: 3,
        h: 2,
        uid: "",
        takes_view: true,
        settings: %{},
        scope: nil,
        dangling: false,
        period: "1y",
        period_state: :follows,
        period_label: "1Y",
        dashboard_period: "1y",
        dashboard_period_label: "1Y",
        pin_note: nil,
        periods: ~w(1y),
        pinnable: true
      },
      overrides
    )
  end

  defp parse(html), do: Floki.parse_fragment!(html)

  defp classes(list), do: list |> Enum.join(" ") |> String.split()

  # The text a sighted reader sees: the visually hidden words left out.
  defp visible(node) do
    node
    |> Floki.filter_out(".visually-hidden")
    |> Floki.text()
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  defp frame(item, extra \\ []) do
    assigns = Map.merge(%{item: item, warning: false}, Map.new(extra))

    rendered_to_string(~H"""
    <Widget.frame
      id="probe"
      item={@item}
      title="Tops und Flops"
      scope_label="View Everything"
      action_href="/classifications/3?form=plan"
      action_label="Edit targets →"
    >
      <:info>Basis</:info>
      <:switch>
        <span class="segmented-control">Price return · Contribution</span>
      </:switch>
      <:warning :if={@warning} href="/transactions" link="Details →">3 not in the total</:warning>
      <p>Body</p>
    </Widget.frame>
    """)
    |> parse()
  end

  # User story (board 07 ②, 1: „Kopf, eine Zeile“):
  # As the operator scanning a dashboard,
  # I want each widget's head on one line — its title, ⓘ, the period as a
  # small mark, the widget's own switch and ⋯ —,
  # so that no widget spends a second line on its period and every body
  # starts at the same depth.
  #
  # Acceptance criteria:
  # - The head holds, in this order, the title (its full text in a
  #   tooltip, for a tile too narrow for it), the ⓘ, the period mark, the
  #   widget's switch and the ⋯ menu; nothing of the head stands outside
  #   it.
  # - The period mark shows the period alone („1Y“; pinned „Max“ after a
  #   pin drawn in the app's stroke set, not the emoji: Sprint 41 K1); the
  #   words „follows ·“ and „own:“ stay for a screen reader and in its
  #   tooltip, so the mark reads as before to an agent or a test.
  test "the head holds title, ⓘ, the period mark, the switch and ⋯ on one line" do
    doc = frame(item())
    [head] = Floki.find(doc, "#probe > .widget__head")

    order =
      head
      |> Floki.find(
        "h2, [data-role='section-info'], [data-role='widget-period'], [data-anatomy='switch'], [data-role='widget-menu']"
      )
      |> Enum.map(fn {tag, attrs, _} ->
        Enum.find_value(attrs, tag, fn
          {"data-role", role} -> role
          {"data-anatomy", part} -> part
          _ -> nil
        end)
      end)

    assert order == ["h2", "section-info", "widget-period", "switch", "widget-menu"]
    assert Floki.attribute(head, "h2", "title") == ["Tops und Flops"]

    [mark] = Floki.find(head, "[data-role='widget-period']")
    assert visible(mark) == "1Y"
    assert Floki.text(mark) == "follows · 1Y"
    assert Floki.attribute(mark, "title") == ["follows · 1Y"]

    # A kind that reads the period itself, so no „→ …“ follows the mark.
    pinned =
      frame(
        item(%{kind: "performance", period: "max", period_state: :pinned, period_label: "Max"})
      )

    [mark] = Floki.find(pinned, "[data-role='widget-period']")
    assert visible(mark) == "Max"
    assert Floki.text(mark) == "own: Max"
    # The pin is the stroke set's glyph, 12 px, hidden from a screen
    # reader as the emoji was (K1).
    assert [svg] = Floki.find(mark, "svg[data-icon='pin']")
    assert Floki.attribute(svg, "aria-hidden") == ["true"]
    assert Floki.attribute(svg, "width") == ["12"]
  end

  # User story (board 07 ②, 6 and 7: „Warnung als Zeile“, „Fuß, eine
  # Zeile“):
  # As the operator reading a widget whose total leaves something out,
  # I want the warning as one line in the footer with a link, and the
  # footer itself one line — the scope at the left, one link named for
  # what is done there at the right (since Sprint 41 F4 only a form's or a
  # worklist's) —,
  # so that a warning never takes the widget's room as a box.
  #
  # Acceptance criteria:
  # - The frame's warning slot draws one line in the footer: the ⚠ glyph
  #   hidden from a screen reader, the words, a link; before the scope and
  #   the link.
  # - The footer holds the scope and one link; no box (no data note).
  test "a warning is one line in the footer, and the footer holds the scope and one link" do
    doc = frame(item(), warning: true)
    [foot] = Floki.find(doc, "#probe > .widget__foot")

    [warning] = Floki.find(foot, "[data-anatomy='warning']")
    assert elem(warning, 0) == "p"
    assert Floki.attribute(warning, ".widget-warning__glyph", "aria-hidden") == ["true"]
    assert visible(warning) == "⚠ 3 not in the total Details →"
    assert Floki.attribute(warning, "a", "href") == ["/transactions"]

    assert Floki.find(foot, ".data-note") == []
    assert Floki.text(Floki.find(foot, "[data-role='widget-scope']")) == "View Everything"
    assert foot |> Floki.children() |> Enum.count(&match?({"a", _, _}, &1)) == 1

    assert Floki.find(frame(item()), "[data-anatomy='warning']") == []
  end

  # User story (board 07 ②, 2: „Eine Hauptzahl-Form“):
  # As the operator comparing two widgets' headline figures,
  # I want one form for every headline figure — a small label over the
  # figure, 28 px at S, 34 px as the hero of M and up, 24 px for a
  # secondary figure, a short muted line under it — coloured only when it
  # is a plus or a minus,
  # so that five headline sizes become three and a colour always means a
  # sign.
  #
  # Acceptance criteria:
  # - The label stands before the figure, the sub line after it.
  # - Its size class is one of S, M (hero) and secondary.
  # - A positive Decimal colours the figure as a gain, a negative one as a
  #   loss; zero, a total without a sign and nil carry no colour.
  test "the headline figure is label over figure, in three sizes, coloured only by its sign" do
    figure = fn size, sign ->
      assigns = %{size: size, sign: sign}

      rendered_to_string(~H"""
      <Widget.figure label="Total" size={@size} sign={@sign} role="probe-figure">
        88.307,02<:unit>EUR</:unit>
        <:sub>+8.0 % TTWROR · 1Y</:sub>
      </Widget.figure>
      """)
      |> parse()
    end

    doc = figure.(:s, nil)
    [node] = Floki.find(doc, "[data-anatomy='figure']")
    parts = node |> Floki.children() |> Enum.map(&(&1 |> Floki.attribute("class") |> classes()))

    assert parts == [
             ["widget-figure__label"],
             ["widget-figure__value", "num"],
             ["widget-figure__sub"]
           ]

    assert Floki.attribute(node, "data-role") == ["probe-figure"]
    assert Floki.text(Floki.find(node, ".widget-figure__unit")) == "EUR"

    for {size, class} <- [
          s: "widget-figure--s",
          m: "widget-figure--m",
          secondary: "widget-figure--secondary"
        ] do
      assert [_] = Floki.find(figure.(size, nil), "." <> class)
    end

    value = fn sign ->
      figure.(:s, sign)
      |> Floki.find(".widget-figure__value")
      |> Floki.attribute("class")
      |> classes()
    end

    assert value.(Decimal.new("8.0")) == ["widget-figure__value", "num", "is-positive"]
    assert value.(Decimal.new("-0.6")) == ["widget-figure__value", "num", "is-negative"]
    assert value.(Decimal.new("0")) == ["widget-figure__value", "num"]
    assert value.(nil) == ["widget-figure__value", "num"]
  end

  # User story:
  # As the operator with a total too long for a small tile,
  # I want the figure to give way in size before its unit leaves its line,
  # and a hidden one to say nothing of how long it is,
  # so that the tile is read whole, and the privacy mode keeps what it hides.
  #
  # Acceptance criteria:
  # - A figure given its text (`fit`) carries the text's length for the styles.
  # - While the privacy mode is on, an amount's length is nowhere in the
  #   markup; a date, which the mode shows, keeps its own.
  test "a figure that fits its tile carries its length, a hidden one none" do
    figure = fn text ->
      assigns = %{text: text}

      rendered_to_string(~H"""
      <Widget.figure fit={@text}><%= @text %><:unit>EUR</:unit></Widget.figure>
      """)
      |> parse()
      |> Floki.find("[data-anatomy='figure']")
    end

    length = fn node -> {Floki.attribute(node, "data-fit"), Floki.attribute(node, "style")} end
    total = Decimal.new("1753898.12")

    assert total |> Format.whole_money("de") |> figure.() |> length.() ==
             {["data-fit"], ["--figure-length: 9"]}

    PrivacyMode.put(true)
    assert total |> Format.whole_money("de") |> figure.() |> length.() == {[], [""]}
    assert "13.12.2026" |> figure.() |> length.() == {["data-fit"], ["--figure-length: 10"]}
  end

  # User story (board 07 ②, 3 and 4: „Listen wie der Verkaufsrückblick“,
  # „Balken bei vergleichbaren Zahlen“; the owner on 2026-11-25: „das war
  # hilfreich“):
  # As the operator reading a list of positions,
  # I want each row as the sales review draws it, the name on one line, the
  # figure at the right and never cut, and under comparable figures a bar
  # from the centre: a plus to the right, a minus to the left, the largest
  # listed filling 45 %,
  # so that I see at a glance which figure is large, on the phone too.
  #
  # Acceptance criteria:
  # - A named row keeps its label to one line, the whole name in its tooltip;
  #   a row without a tooltip (a sentence) wraps. The figure and the sub line
  #   stand in their own parts.
  # - The bar is hidden from a screen reader and fills its share of the
  #   largest figure; a figure that reads zero, and a list of zeros, fill
  #   nothing, and a row without a figure to compare has no bar.
  test "a list row holds its name, its figure and the bar under it" do
    name = "Allianz SE vinkulierte Namens-Aktien"

    row = fn title, value, largest ->
      assigns = %{title: title, name: name, value: value, largest: largest}

      rendered_to_string(~H"""
      <Widget.row title={@title} bar_value={@value} bar_largest={@largest}>
        <:name><%= @name %></:name>
        <:sub>sold 18.10.2026</:sub>
        <:figure>+31.4 %</:figure>
      </Widget.row>
      """)
      |> parse()
    end

    for {title, label} <- [
          {name, ["widget-row__label", "is-one-line"]},
          {nil, ["widget-row__label"]}
        ] do
      doc = row.(title, nil, nil)
      assert doc |> Floki.attribute(".widget-row__label", "class") |> classes() == label
      assert Floki.attribute(doc, ".widget-row__label", "title") == List.wrap(title)
      assert visible(Floki.find(doc, ".widget-row__label")) == name
      assert visible(Floki.find(doc, ".widget-row__name .widget-row__sub")) == "sold 18.10.2026"
      assert visible(Floki.find(doc, ".widget-row__figure")) == "+31.4 %"
      assert Floki.find(doc, "[data-anatomy='bar']") == []
    end

    for {value, largest, fill} <- [
          {"400", "400", {"is-over", "width: 45.0%"}},
          {"-200", "400", {"is-under", "width: 22.5%"}},
          {"0.001", "400", nil},
          {"0", "0", nil}
        ] do
      doc = row.(name, Decimal.new(value), Decimal.new(largest))
      [bar] = Floki.find(doc, "[data-anatomy='bar']")
      assert Floki.attribute(bar, "aria-hidden") == ["true"], value

      drawn =
        for node <- Floki.find(bar, ".widget-bar__fill"),
            ["widget-bar__fill", side] = classes(Floki.attribute(node, "class")),
            do: {side, hd(Floki.attribute(node, "style"))}

      assert {value, drawn} == {value, List.wrap(fill)}
    end
  end
end
