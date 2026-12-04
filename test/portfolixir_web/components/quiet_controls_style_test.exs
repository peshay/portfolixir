defmodule PortfolixirWeb.Components.QuietControlsStyleTest do
  # The closing act of Sprint 35, design and accessibility lens (D4, A1):
  # two quiet controls the sprint added drew no state of their own. The
  # import page's „Verwerfen“, disabled while an import runs (S35 L3), is a
  # bare `<button>`, which no disabled style reached; the Transactions
  # summary's „nicht summiert“ link (S35 L4) inherited the page's link
  # reset, the colour of the text around it and no underline (WCAG 1.4.1).
  # LiveViewTest renders no style, so the rules are pinned on the
  # stylesheet.
  use ExUnit.Case, async: true

  @css File.read!("priv/static/app.css")

  defp rule(selector) do
    case Regex.run(~r/(?:^|\n)#{Regex.escape(selector)} \{([^}]*)\}/, @css) do
      [_, body] -> body
      nil -> flunk("no rule for #{selector}")
    end
  end

  # User story (D4): As the operator whose import is running,
  # I want the disabled „Verwerfen“ to look disabled,
  # so that I do not press a button that does nothing.
  #
  # Acceptance criteria:
  # - A bare disabled button draws muted text, no shadow and the
  #   not-allowed cursor, and keeps that look under the pointer.
  test "a bare disabled button looks disabled, under the pointer too" do
    body = rule("button:not([class]):disabled")
    assert body =~ "color: var(--color-text-muted);"
    assert body =~ "cursor: not-allowed;"
    assert body =~ "box-shadow: none;"

    hover = rule("button:not([class]):disabled:hover")
    assert hover =~ "background: var(--color-bg-elevated);"
    assert hover =~ "border-color: var(--color-border);"
  end

  # User story (A1): As the operator reading the Transactions summary,
  # I want „N transfers across two currencies not summed“ to look like the
  # link it is, with the house's focus ring,
  # so that I see I can follow it to the transfers it counts.
  #
  # Acceptance criteria:
  # - `.summary-left-out` is underlined in the accent colour.
  # - It takes the 2 px accent focus ring of the text-like controls.
  test "the summary's left-out link is drawn as a link and takes the focus ring" do
    body = rule(".summary-left-out")
    assert body =~ "color: var(--color-accent);"
    assert body =~ "text-decoration: underline;"

    assert @css =~
             ~r/\.summary-left-out:focus-visible,\n(?:[^{]*\n)*\.search-field:focus-within \{/
  end
end
