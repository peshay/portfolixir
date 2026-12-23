defmodule PortfolixirWeb.TransactionFocusReturnLiveTest do
  # What the ModalDialog hook does with the targets a dialog names (WCAG
  # 2.4.3), read on its source, as the row menu's is
  # (test/invariants/row_menu_keyboard_test.exs). That the delete dialog and
  # the drawers of the history name them is transaction_delete_live_test.
  use ExUnit.Case, async: true

  # Acceptance criteria:
  # - On close, an opener still on the page takes the focus; else the first
  #   of the named return targets that is on the page and visible (the phone
  #   row's kebab under 560 px, the table's above); else the fallback.
  # - The focus moves only when it was lost with the dialog — a dialog that
  #   opened from this one keeps it.
  # - A shown result is brought into view first; the target takes the focus
  #   without scrolling, and is brought into view only when it is out of it —
  #   below the sticky top bar, which the targets' scroll margin states.
  test "the ModalDialog hook returns the focus to a visible return target" do
    hook =
      "lib/portfolixir_web/layout_view.ex"
      |> File.read!()
      |> String.split("Hooks.ModalDialog")
      |> Enum.at(1)
      |> String.split("Hooks.PopoverDisclosure")
      |> hd()

    assert hook =~ ~s{getAttribute("data-focus-return")}
    assert hook =~ ~s{getAttribute("data-focus-result")}
    assert hook =~ "querySelectorAll"
    assert hook =~ "getClientRects().length"
    assert hook =~ "preventScroll: true"
    assert hook =~ ~s[scrollIntoView({ block: "nearest" })]
    assert hook =~ "document.activeElement"
    # "In view" is below the sticky top bar: the targets' scroll margin.
    assert hook =~ "scrollMarginTop"

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/#transactions-result \.data-note,\s*#transaction-history-heading,\s*#transaction-list \.row-actions__kebab,\s*#transaction-phone-rows \.row-actions__kebab \{\s*scroll-margin-top: calc\(var\(--topbar-height\) \+ var\(--space-3\)\);/
  end
end
