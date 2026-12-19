defmodule Portfolixir.Invariants.PhxValueValueTest do
  use ExUnit.Case, async: true

  # User story (Sprint 7 UAT walkthrough, pr-review-checklist section G):
  # As a maintainer whose LiveView tests all pass,
  # I want a meta-test that fails when a clickable element carries
  # `phx-value-value`,
  # so that a control which works in every test and does nothing in a browser
  # cannot ship again.
  #
  # Why this is a rule and not a preference: LiveView's client collects the
  # `phx-value-*` attributes into the event payload and THEN runs
  #
  #     if(el.value !== undefined && !(el instanceof HTMLFormElement)){
  #       meta.value = el.value
  #     }
  #
  # (phoenix_live_view.esm.js, `extractMeta`). Every element with a `value`
  # property -- a <button> above all -- therefore has its `phx-value-value`
  # overwritten by its own DOM value, which for a button without a `value`
  # attribute is the empty string. The event still fires, the handler still
  # matches, and the parameter is silently blank.
  #
  # `render_click/1` cannot catch this: LiveViewTest reads the attributes off
  # the markup and never simulates the DOM property, so the test passes on a
  # control that is dead in the browser. That is exactly what happened to the
  # transaction history's filter chips, and only a walkthrough in a real
  # browser found it.
  #
  # Acceptance criteria:
  # - No `phx-value-value` in any web template or LiveView.
  # - The check names the substitute (any other suffix, e.g.
  #   `phx-value-option`) so the fix is obvious from the failure.
  # - The key is refused in every form that reaches the markup, not only
  #   as a HEEx attribute: as a quoted string, so in a tuple of a dynamic
  #   attribute list (`{"phx-value-value", value}`), in a keyword with a
  #   quoted key (`"phx-value-value": value`) and in a script's
  #   `setAttribute("phx-value-value", …)`. The name in prose, between
  #   backticks, stays allowed. *Why:* the dashboard's prediction chips
  #   built `{"phx-value-value", value}` in a helper, which the check's
  #   `phx-value-value=` never saw, so every chip of „Kalibrierung“ and
  #   „Alle Prognosen“ sent an empty value in a browser while the gate
  #   said none could (Sprint 42 closing act, lens 2 F1).

  @roots ["lib/portfolixir_web"]

  test "no clickable element carries the clobbered phx-value-value" do
    offenders =
      @roots
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "/**/*.{ex,heex}")))
      |> Enum.flat_map(fn path ->
        path
        |> File.read!()
        |> String.split("\n")
        |> Enum.with_index(1)
        # The attribute, not the name in prose: the two call sites that
        # explain WHY the name is unusable must not trip the check that
        # enforces it.
        |> Enum.filter(fn {line, _n} -> clobbered_key?(line) end)
        |> Enum.map(fn {_line, n} -> "#{path}:#{n}" end)
      end)

    assert offenders == [],
           """
           `phx-value-value` is overwritten by the element's own DOM `value`
           before the event is sent, so the parameter arrives empty. Rename the
           attribute (e.g. `phx-value-option`) and match the new key in the
           handler:

           #{Enum.join(offenders, "\n")}
           """
  end

  # The gate's attack (story workflow, rule 5): each form the key reaches
  # the markup in is refused, the name in prose and another suffix are
  # not.
  test "the check refuses the key as an attribute, a quoted string, a tuple and a keyword" do
    for line <- [
          ~S|<button phx-click="x" phx-value-value={@v}>|,
          ~S|{"phx-value-value", value}|,
          ~S|[{"phx-click", "x"}, {"phx-value-value", value}]|,
          ~S|["phx-value-value": value]|,
          ~S|{:"phx-value-value", value}|,
          ~S|el.setAttribute("phx-value-value", "x");|
        ] do
      assert clobbered_key?(line), "not refused: " <> line
    end

    for line <- [
          ~S|# `phx-value-value` on a button therefore always arrives empty --|,
          ~S|overwrites a `phx-value-value` with the element's own DOM value, so|,
          ~S|{"phx-value-choice", value}|,
          ~S|<button phx-value-option={@v}>|
        ] do
      refute clobbered_key?(line), "refused: " <> line
    end
  end

  # The key as markup or as a string that becomes markup: the HEEx
  # attribute, or the name between double quotes (a tuple's or a keyword's
  # key, an atom, a script's attribute name).
  defp clobbered_key?(line),
    do: String.contains?(line, ["phx-value-value=", ~s|"phx-value-value"|])
end
