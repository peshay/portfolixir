defmodule PortfolixirWeb.Components.InlineResultTest do
  # `AppShell.inline_result/1` ({components.inline-result}) is rendered by
  # every page that answers an action in flow; these tests pin its markup,
  # the structure the stylesheet rules of
  # `test/invariants/css_shared_components_test.exs` select. Where its hook
  # puts the focus is walked in `test/browser/control_states_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias PortfolixirWeb.AppShell

  defp render_slot(assigns), do: render_component(&AppShell.inline_result/1, assigns)

  # The element children of one region (whitespace is not a child).
  defp region_children(html, region) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#slot-#{region} > *")
    |> Enum.count()
  end

  # User story (#1160, Sprint 21 γ8; board 08, "#1160"):
  # As the operator reading a page before any action,
  # I want an empty result slot to render nothing in its regions,
  # so that the stylesheet's `:has(> *)` takes no room for it at rest.
  #
  # Acceptance criteria:
  # - At rest both live regions exist (the announcement is never lost) and
  #   hold no element: whitespace only, which `:has(> *)` does not match.
  # - A note lands in the status region, a problem in the alert region, each
  #   as one element child.
  test "an empty slot's regions hold no element; a result is one child" do
    html = render_slot(%{id: "slot", result: nil})
    assert html =~ ~s(id="slot-status" role="status")
    assert html =~ ~s(id="slot-alert" role="alert")
    assert region_children(html, "status") == 0
    assert region_children(html, "alert") == 0

    note = render_slot(%{id: "slot", result: {:note, "Saved"}})
    assert region_children(note, "status") == 1
    assert region_children(note, "alert") == 0

    problem = render_slot(%{id: "slot", result: {:problem, "Refused"}})
    assert region_children(problem, "status") == 0
    assert region_children(problem, "alert") == 1
  end

  # User story (#1166, Sprint 21 γ8; board 08, N13 = A):
  # As the operator dismissing an action's answer with the keyboard,
  # I want the focus to go back to the control that produced it, else to the
  # section's heading,
  # so that the next Tab continues where I was, not at the top of the page.
  #
  # Acceptance criteria:
  # - The slot is served by the `InlineResult` hook and carries its targets:
  #   `data-focus-return` (a trigger the page names, optional) and
  #   `data-focus-fallback` (the section's heading, else the toolbar's first
  #   control); a slot that names neither carries neither attribute.
  # - The dismiss keeps its accessible name ("Dismiss") and is the one
  #   control the hook answers (`data-role="result-dismiss"`).
  test "the slot carries the dismiss's focus targets for its hook" do
    html =
      render_slot(%{
        id: "slot",
        result: {:note, "Saved"},
        focus_return: "#save-button",
        focus_fallback: "#section-heading"
      })

    slot = html |> LazyHTML.from_fragment() |> LazyHTML.query("#slot")
    assert LazyHTML.attribute(slot, "phx-hook") == ["InlineResult"]
    assert LazyHTML.attribute(slot, "data-focus-return") == ["#save-button"]
    assert LazyHTML.attribute(slot, "data-focus-fallback") == ["#section-heading"]

    dismiss =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#slot-status button[data-role='result-dismiss']")

    assert LazyHTML.attribute(dismiss, "aria-label") == ["Dismiss"]
    assert LazyHTML.attribute(dismiss, "type") == ["button"]

    bare = render_slot(%{id: "slot", result: nil})
    refute bare =~ "data-focus-return"
    refute bare =~ "data-focus-fallback"
    assert bare =~ ~s(phx-hook="InlineResult")
  end
end
