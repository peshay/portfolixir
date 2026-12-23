defmodule Portfolixir.Invariants.CssFloorSecondPassTest do
  use ExUnit.Case, async: true

  # Sprint 19 PR γ U5, board ux-design-2026-10-04/07-floor (Part 7 of the
  # design pass, picks J7 = A and J7.2 = A): what the floor's second pass
  # changed at the allocation's table. The same pass's touch targets and focus
  # rings are measured in test/browser/touch_and_focus_test.exs, how its pages
  # lie in test/browser/page_layout_test.exs.

  @css File.read!("priv/static/app.css")

  # User story (#1069 and #1071; board 07.3, rules ⑤ and ⑥):
  # As the operator reading the allocation tree,
  # I want its head row on the wrapper's top border and the Drift ⓘ's
  # sentence set as a sentence,
  # so that the table looks like every other table, and the explanation
  # reads from its left edge.
  #
  # Acceptance criteria:
  # - `.drift-table, .cash-table` carry no top margin: every call site sits
  #   in a bordered wrapper, so the margin was a 17 px band inside it.
  # - `.metric-tooltip p` sets `text-align: start` on the class, so a
  #   tooltip in a `th.num` no longer inherits the right alignment.
  test "the drift and cash tables are flush, and a tooltip reads from its start" do
    tables = block(".drift-table,\n.cash-table")
    refute tables =~ ~r/margin/

    assert block(".metric-tooltip p") =~ ~r/text-align:\s*start;/
  end

  defp block(selector) do
    case Regex.run(~r/\n#{Regex.escape(selector)} \{([^}]*)\}/, @css) do
      [_, body] -> body
      nil -> flunk("no top-level rule for #{inspect(selector)}")
    end
  end
end
