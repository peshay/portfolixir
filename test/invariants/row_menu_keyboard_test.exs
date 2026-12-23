defmodule Portfolixir.Invariants.RowMenuKeyboardTest do
  use ExUnit.Case, async: true

  # User story (#858, board 05 of the 2026-09-23 pass):
  # As the operator working a list by keyboard,
  # I want every row menu to answer the same keys,
  # so that what I learn on one list works on the next.
  #
  # Acceptance criteria (WAI-ARIA menu pattern, DESIGN.md → Do's and Don'ts):
  # - The behaviour lives in the one hook every row menu mounts: no
  #   `role="menu"` in the web layer lacks it or the name of its kebab. What
  #   the keys do, and where the focus goes, is measured on /securities by
  #   test/browser/securities_polish_test.exs.
  test "every row menu mounts the shared hook and names the kebab that opened it" do
    menus =
      "lib/portfolixir_web/**/*.ex"
      |> Path.wildcard()
      |> Enum.flat_map(fn path ->
        ~r/<div\s[^>]*role="menu"[^>]*>/s
        |> Regex.scan(File.read!(path))
        |> Enum.map(fn [tag] -> {path, tag} end)
      end)

    refute Enum.empty?(menus)

    for {path, tag} <- menus do
      assert tag =~ ~s(phx-hook="PositionedMenu"), "#{path}: a row menu without the shared hook"
      assert tag =~ "data-trigger=", "#{path}: a row menu that does not name its kebab"
    end
  end

  # User story (#870; WCAG 2.4.6, 4.1.2):
  # As an operator using a screen reader,
  # I want every row's kebab named for its row,
  # so that a list of buttons is not the same name dozens of times — and the
  # surfaces cannot drift apart again, because there is only one kebab.
  #
  # Acceptance criteria:
  # - No module in the web layer draws a kebab of its own: the
  #   `row-actions__kebab` markup lives only in `AppShell.row_kebab/1`, whose
  #   names test/portfolixir_web/live/row_kebab_names_test.exs reads on the
  #   pages.
  # - The generic "Open actions menu" name is gone from the web layer.
  test "every row kebab is the shared trigger" do
    found =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          source = File.read!(path),
          text <- ["row-actions__kebab", "Open actions menu"],
          source =~ text,
          do: {path, text}

    assert found == [{"lib/portfolixir_web/components/app_shell.ex", "row-actions__kebab"}]
  end
end
