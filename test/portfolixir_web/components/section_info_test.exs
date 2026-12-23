defmodule PortfolixirWeb.Components.SectionInfoTest do
  # `AppShell.section_info/1`, the section's ⓘ of board
  # `ux-design-2026-11-01-sprint22/01-i1` ① (I1, #1351): a section's method
  # sentences leave the page and sit in one ⓘ beside its heading. Where it
  # stands and how wide it opens is measured in
  # `test/browser/info_tips_placement_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.AppShell

  # User story (#1351, board 01 ①):
  # As the operator reading a section,
  # I want its method sentences behind one ⓘ beside its heading,
  # so that the section reads as its figures and its basis, and the method
  # is one tap away.
  #
  # Acceptance criteria:
  # - The ⓘ is the house `details.metric-tooltip`, inline, with the section
  #   modifier: a summary "ⓘ" named "About this section" and one
  #   `p[role="tooltip"]` holding one method sentence per line (`<br>`
  #   between lines, none before the first).
  test "a section's ⓘ holds its method sentences, one per line" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <AppShell.section_info>
        <:line>Contribution = end value − start value</:line>
        <:line>start value: the close of the day before the period</:line>
      </AppShell.section_info>
      """)

    tip =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(
        "details.metric-tooltip.metric-tooltip--inline.metric-tooltip--section[data-role='section-info']"
      )

    assert Enum.count(tip) == 1

    assert tip |> LazyHTML.query("summary[aria-label='About this section']") |> LazyHTML.text() ==
             "ⓘ"

    panel = LazyHTML.query(tip, "p[role='tooltip']")
    assert Enum.count(LazyHTML.query(panel, "br")) == 1

    # The <br> is the line break; text() joins the lines without one.
    assert panel |> LazyHTML.text() |> String.replace(~r/\s+/u, " ") |> String.trim() ==
             "Contribution = end value − start valuestart value: the close of the day before the period"
  end
end
