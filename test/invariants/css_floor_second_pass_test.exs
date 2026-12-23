defmodule Portfolixir.Invariants.CssFloorSecondPassTest do
  use ExUnit.Case, async: true

  # Sprint 19 PR γ U5, board ux-design-2026-10-04/07-floor (Part 7 of the
  # design pass, picks J7 = A and J7.2 = A): what the floor's second pass
  # changed in how a page lies. The touch targets and the focus rings of the
  # same pass are measured in test/browser/touch_and_focus_test.exs.

  @css File.read!("priv/static/app.css")

  # User story (#1085, J7.2 = A; the review of U5):
  # As the operator reading Accounts & depots on a desktop,
  # I want "letzte Buchung 22.09.2026" on one line, as the board draws it,
  # so that the longer words do not make every cash row 15 px taller.
  #
  # Acceptance criteria:
  # - From 1200 px the balance's date line does not wrap (German on the
  #   demo seed needs 1140 px; 1200 leaves room for longer names); below, the
  #   accounts table's own width (issue 1145) decides, and it wraps.
  test "the balance's date is one line on a wide screen" do
    [_, body] =
      Regex.run(
        ~r/@media \(min-width: 1200px\) \{\s*\.cash-balance__asof \{([^}]*)\}\s*\}/,
        @css
      ) || flunk("no wide-screen rule for the balance's date")

    assert body =~ ~r/white-space:\s*nowrap;/
    refute block(".cash-balance__asof") =~ ~r/white-space/
  end

  # User story (#1085, rule ⑦; the review of U5):
  # As the operator on a phone,
  # I want the role label visible in the card, and hidden only where the
  # column head states it,
  # so that no width shows the label twice or not at all.
  #
  # Acceptance criteria:
  # - The label is hidden only inside `@container accounts (width >= 840px)`,
  #   the exact complement of the card layout's `(width < 840px)` (#1145,
  #   N15 = A, Sprint 21 board 05; it was `@media (width > 640px)` against
  #   `(max-width: 640px)`); at fractional widths between 640 and 641 px
  #   `min-width: 641px` left both off.
  # - Its own rule hides nothing, and no other rule names it.
  test "the role label is hidden only where the table shows its head, and visible in the card" do
    base = block(".liquidity-role-field__label")
    assert base =~ ~r/display:\s*inline;/
    refute base =~ ~r/(position|clip|overflow|width|height):/

    [_, hidden] =
      Regex.run(
        ~r/@container accounts \(width >= 840px\) \{\s*\.accounts-table \.liquidity-role-field__label \{([^}]*)\}\s*\}/,
        @css
      ) || flunk("the role label is not hidden where the head shows")

    assert hidden =~ ~r/position:\s*absolute;/
    assert hidden =~ ~r/clip:\s*rect\(0 0 0 0\);/

    named = Regex.scan(~r/[^{}]*\.liquidity-role-field__label[^{}]*\{/, @css)
    assert length(named) == 2, "the label's own rule and the one that hides it beside the head"

    refute @css =~ "@media (min-width: 641px)"
  end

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

  # User story (#1064, J7 = A; board 07, J7):
  # As the operator whose page answers an action at its top,
  # I want the answer to keep the gutter the old alert had,
  # so that the note does not touch the screen's edge.
  #
  # Acceptance criteria:
  # - A page's result slot (`.inline-result--page`) that is a direct child of
  #   a workspace page takes the band's own side gutter, the one
  #   `.workspace-page > .alert-*` took, and 12 px above a result.
  # - At rest it takes no room: its regions keep no margin until they hold a
  #   result (`:has(> *)`; they always hold whitespace, so `:empty` never
  #   matched), and in a section's grid the empty slot leaves the flow, so
  #   the grid adds no gap for it.
  test "a page's result slot keeps the alert's footprint" do
    assert block(".workspace-page > .inline-result--page") =~
             ~r/margin-inline:\s*clamp\(16px, 2\.4vw, 28px\);/

    assert block(".inline-result.inline-result--page > .inline-result__region") =~
             ~r/margin:\s*0;/

    assert block(".inline-result.inline-result--page > .inline-result__region:has(> *)") =~
             ~r/margin:\s*12px 0 0;/

    # Widened to every inline result in a section's grid (#1160, Sprint 21
    # γ8): a page slot is one of them.
    assert block(".workspace-section > .inline-result:not(:has(.inline-result__region > *))") =~
             ~r/position:\s*absolute;/
  end

  defp block(selector) do
    case Regex.run(~r/\n#{Regex.escape(selector)} \{([^}]*)\}/, @css) do
      [_, body] -> body
      nil -> flunk("no top-level rule for #{inspect(selector)}")
    end
  end
end
