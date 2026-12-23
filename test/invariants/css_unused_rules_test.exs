defmodule Portfolixir.Invariants.CssUnusedRulesTest do
  # What the pages stopped drawing stays gone from the stylesheet and from the
  # sources: a removed part listed here by name, and any form called „compact“.
  # Classes of one word are read by PortfolixirWeb.CssUnusedBareClassTest.
  use ExUnit.Case, async: true

  alias Portfolixir.Stylesheet

  @sources ["lib/portfolixir_web/**/*.{ex,heex}", "priv/static/**/*.js"]

  # {the removed part, its name in a selector, a class, an attribute or a slot}
  @removed [
    # Sprint 32 E4 took it from „Gesamtwert“.
    {"the KPI strip", ~r/kpi-strip/},
    # Since Sprint 34 C2 an S draws its slots, not the section's band.
    {"the band of „Kennzahlen“ at S", ~r/key-figures--s\b/},
    # A size decides a tile's content and the width only its arrangement
    # (ADR-0062's amendments of 2026-12-08, point 3, and 2026-12-13, point 1).
    {"a widget's compact form", ~r/widget__compact|data-form=["'{]*compact|<:compact\b/}
  ]

  # User story:
  # As the maintainer reading the stylesheet,
  # I want no rule for a part no page draws, and no source that brings a
  # removed part back,
  # so that a reader is not sent looking for it and a widget keeps one design
  # per size.
  #
  # Acceptance criteria:
  # - No selector of app.css and no template or script names a removed part,
  #   whatever state or size of a widget would draw it.
  # - Every class of app.css whose name says „compact“ stands in a template or
  #   a script.
  test "nothing styles or draws a removed part, and each compact class is drawn" do
    sources = @sources |> Enum.flat_map(&Path.wildcard/1) |> Enum.map(&{&1, File.read!(&1)})
    assert length(sources) > 100
    assert length(Stylesheet.rules()) > 1000

    assert unused(Stylesheet.rules(), sources) == []
  end

  # The attack: each part styled inside a list or an at-rule, and drawn.
  test "the check names a removed part's rule and its markup, and an undrawn compact class" do
    for {css, source, offenders} <- [
          {".kpi-strip strong { gap: 8px; }", "", ["the KPI strip: rule .kpi-strip strong"]},
          {"", ~s(<div class="kpi-strip">), ["the KPI strip: a.ex"]},
          {".key-figures, .key-figures--s { gap: 8px; }", "",
           ["the band of „Kennzahlen“ at S: rule .key-figures, .key-figures--s"]},
          {~s|@container dashboard (width >= 720px) { .a [data-form="compact"] { gap: 8px; } }|,
           "", [~s(a widget's compact form: rule .a [data-form="compact"])]},
          {"", ~s(<div data-form="compact">), ["a widget's compact form: a.ex"]},
          {"", ~s(<div class="widget__compact">), ["a widget's compact form: a.ex"]},
          {"", "<:compact :if={@item.size == \"row\"}>", ["a widget's compact form: a.ex"]},
          {".stat--compact strong { gap: 8px; } .stat--compact:hover { gap: 4px; }",
           ~s(class="stat"), ["nothing draws .stat--compact"]},
          {".stat--compact { gap: 8px; } /* .kpi-strip { gap: 8px; } */",
           ~s(class="stat stat--compact"), []}
        ] do
      assert unused(Stylesheet.rules(css), [{"a.ex", source}]) == offenders, css <> source
    end
  end

  defp unused(rules, sources) do
    selectors = Enum.map(rules, &elem(&1, 0))

    removed =
      for {part, name} <- @removed,
          place <-
            for(selector <- selectors, selector =~ name, do: "rule " <> selector) ++
              for({path, text} <- sources, text =~ name, do: path),
          do: "#{part}: #{place}"

    removed ++
      for class <- compact_classes(selectors),
          name = ~r/(?<![\w-])#{Regex.escape(class)}(?![\w-])/,
          not Enum.any?(sources, fn {_path, text} -> text =~ name end),
          do: "nothing draws .#{class}"
  end

  defp compact_classes(selectors) do
    ~r/\.(-?[A-Za-z_][\w-]*compact[\w-]*|compact[\w-]*)/
    |> Regex.scan(Enum.join(selectors, " "), capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
  end
end
