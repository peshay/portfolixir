defmodule PortfolixirWeb.Dashboard.WidgetSignTest do
  # The sign a widget's form is drawn with in the choice of widgets (ADR-0062's
  # third amendment of 2027-01-01, point 4; board
  # ux-design-2027-01-01-sprint46/02; plan D-4).
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.WidgetSign

  # User story:
  # As the operator choosing a widget from a list,
  # I want beside each name a small drawing of its form, a line, a table, a
  # ring, in the colours of the theme I use,
  # so that I see at a glance what kind of picture it is.
  #
  # Acceptance criteria:
  # - Every registered kind names a form there is a sign for, and every sign
  #   is some kind's.
  # - No two signs are the same drawing.
  # - A sign is an inline SVG of 56 by 40 units, hidden from a screen reader,
  #   which the name and the sentence beside it serve; its colours are the
  #   stylesheet's tokens: it holds no colour, no style and no text of its own.
  test "every kind's form has a drawing of its own, in the theme's colours" do
    forms = WidgetSign.forms()
    assert Enum.uniq(Enum.map(Widgets.kinds(), & &1.form)) |> Enum.sort() == Enum.sort(forms)
    assert length(forms) in 8..10

    drawings = for form <- forms, do: {form, rendered_to_string(WidgetSign.sign(%{form: form}))}
    assert drawings |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length() == length(forms)

    for {form, svg} <- drawings do
      assert [{"svg", attributes, _parts}] = Floki.parse_fragment!(svg), form
      attributes = Map.new(attributes)
      assert %{"class" => "widget-sign", "data-form" => ^form} = attributes
      assert attributes["viewbox"] == "0 0 56 40", form
      assert attributes["aria-hidden"] == "true", form
      assert svg |> Floki.parse_fragment!() |> Floki.text() |> String.trim() == "", form
      refute svg =~ ~r/#[0-9a-f]{3,8}\b|rgb|hsl|\sfill=|\sstroke=|\sstyle=/i, form
    end
  end

  # Acceptance criteria:
  # - Every class a sign's parts carry is coloured by the stylesheet, from a
  #   token: a part without a rule would be drawn black in both themes.
  test "the stylesheet colours every part of a sign" do
    css = File.read!("priv/static/app.css")

    classes =
      for form <- WidgetSign.forms(),
          [_all, class] <-
            Regex.scan(
              ~r/class="(widget-sign__[a-z-]+)"/,
              rendered_to_string(WidgetSign.sign(%{form: form}))
            ),
          uniq: true,
          do: class

    assert length(classes) >= 4

    for class <- classes do
      assert css =~ ~r/\.#{class} \{[^}]*(?:stroke|fill): var\(--color-/, class
    end
  end
end
