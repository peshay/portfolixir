defmodule Portfolixir.Invariants.PhxValueValueTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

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
        path |> LibSource.read!() |> offending_lines() |> Enum.map(&"#{path}:#{&1}")
      end)

    assert offenders == [],
           """
           `phx-value-value` is overwritten by the element's own DOM `value`
           before the event is sent, so the parameter arrives empty. Rename the
           attribute (e.g. `phx-value-option`) and match the new key in the
           handler; a key built at run time (`"phx-value-" <> field`) is
           refused too, since its field can be `value`:

           #{Enum.join(offenders, "\n")}
           """
  end

  # The gate's attack (story workflow, rule 5): each form the key reaches
  # the markup in is refused, the name in prose and another suffix are
  # not. Every spelling is checked and every one missed is named.
  test "the check refuses the key as an attribute, a quoted string, a tuple and a keyword" do
    attacks = [
      ~S|<button phx-click="x" phx-value-value={@v}>|,
      ~S|{"phx-value-value", value}|,
      ~S|[{"phx-click", "x"}, {"phx-value-value", value}]|,
      ~S|["phx-value-value": value]|,
      ~S|{:"phx-value-value", value}|,
      ~S|el.setAttribute("phx-value-value", "x");|,
      # Sprint 42 closing act, lens 3 F5: five spellings that render the
      # key and passed the check.
      ~S|<button phx-click="x" phx-value-value ={@v}>|,
      "<button phx-click=\"x\" phx-value-value\n  ={@v}>",
      ~S|<button phx-click="x" phx-value-Value={@v}>|,
      ~S|{"phx-value-" <> field, value}|,
      ~S|{~s(phx-value-value), value}|,
      ~S|Phoenix.HTML.attributes_escape(phx: [value: [value: v]])|
    ]

    assert Enum.reject(attacks, &clobbered_key?/1) == []

    allowed = [
      ~S|# `phx-value-value` on a button therefore always arrives empty --|,
      ~S|overwrites a `phx-value-value` with the element's own DOM value, so|,
      ~S|(test/invariants/phx_value_value_test.exs; Sprint 42 closing act,|,
      ~S|{"phx-value-choice", value}|,
      ~S|<button phx-value-option={@v}>|
    ]

    assert Enum.filter(allowed, &clobbered_key?/1) == []
  end

  # The key as markup or as a string that becomes markup, in any letter
  # case and with any space before its `=` (Sprint 42 closing act, lens 3
  # F5): the name itself outside backticks -- an attribute, a quoted
  # string, an atom, a sigil, `phx_value_value:` --; a key built at run
  # time from `phx-value-`, whose field can be `value`; and the nested
  # keyword `phx: [value: [value: v]]` that `Phoenix.HTML.attributes_escape/1`
  # renders as the key. The name in prose, between backticks, stays
  # allowed, and so does a longer name such as this file's.
  @key ~r/(?<![\w-])phx[-_]value[-_]value(?![\w-])/i
  @built ~r/phx[-_]value[-_](?:["')\]}|>]\s*<>|#\{)/i
  @backticked ~r/`[^`\n]*`/

  defp clobbered_key?(source), do: offending_lines(source) != []

  defp offending_lines(source) do
    text = Regex.replace(@backticked, source, &String.duplicate(" ", byte_size(&1)))

    matched =
      [@key, @built]
      |> Enum.flat_map(&Regex.scan(&1, text, return: :index))
      |> Enum.map(fn [{at, _len} | _] -> line_of(text, at) end)

    Enum.uniq(Enum.sort(matched ++ nested_keyword_lines(source)))
  end

  defp line_of(text, at), do: text |> binary_part(0, at) |> String.split("\n") |> length()

  # `phx: [value: [value: v]]` and every other nesting `attributes_escape`
  # joins with dashes into `phx-value-value`, read from the code, not the
  # text. A template, or a snippet that is not Elixir, has none.
  defp nested_keyword_lines(source) do
    case LibSource.parse(source) do
      {:ok, ast} ->
        {_, lines} = Macro.prewalk(ast, [], &collect_nested/2)
        lines

      {:error, _} ->
        []
    end
  end

  defp collect_nested({_call, meta, args} = node, lines) when is_list(args) do
    line = Keyword.get(meta, :line, 1)
    found = for arg <- args, nested_key?(arg), do: line
    {node, found ++ lines}
  end

  defp collect_nested(node, lines), do: {node, lines}

  defp nested_key?(list) when is_list(list) do
    Enum.any?(list, fn
      {key, value} when is_list(value) ->
        dasherized(key) == "phx" and "value-value" in nested_names(value)

      _other ->
        false
    end)
  end

  defp nested_key?(_arg), do: false

  defp nested_names(list) do
    Enum.flat_map(list, fn
      {key, value} when is_list(value) ->
        name = dasherized(key)
        [name | Enum.map(nested_names(value), &(name <> "-" <> &1))]

      {key, _value} ->
        [dasherized(key)]

      _other ->
        []
    end)
  end

  defp dasherized(key) when is_atom(key),
    do: key |> Atom.to_string() |> String.replace("_", "-") |> String.downcase()

  defp dasherized(key) when is_binary(key), do: String.downcase(key)
  defp dasherized(_key), do: ""
end
