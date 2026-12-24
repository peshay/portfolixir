defmodule Portfolixir.Invariants.CssAccentContrastTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1]

  alias Portfolixir.Stylesheet
  alias PortfolixirWeb.AppShell

  # The WCAG 2.x contrast of the colour tokens, computed from their values in
  # app.css. A translucent tint is laid over the surface under it in sRGB, as
  # DESIGN.md's computed contrast table does it.

  @themes [root: :light, light: :light, system_dark: :dark, dark: :dark]
  @floor 4.5

  # {text, ink, [ground]}: a ground is a surface, or a tint and the surface
  # under it. "accent" is measured for each accent the operator can choose.
  @surfaces ~w(color-bg color-bg-elevated color-bg-muted)
  @panel "color-bg-elevated"
  @texts [
    {"a link or a word in the accent", "color-accent", @surfaces},
    {"a link on the accent's tint", "color-accent", [{"color-accent-soft", @panel}]},
    {"a link in an attention note", "color-accent", [{"color-warning-soft", @panel}]},
    {"a link in a problem note", "color-accent", [{"color-danger-soft", @panel}]},
    {"the label on the accent's fill", "color-on-accent", ["color-accent"]},
    {"a gain", "color-positive", ["color-bg", @panel, {"color-danger-soft", @panel}]},
    {"a loss", "color-danger", ["color-bg", @panel, {"color-danger-soft", @panel}]},
    {"an attention note and its pending cue", "color-warning",
     [{"color-warning-soft", @panel}, {"color-warning-soft", "color-bg"}]},
    {"the dash of a month that sums to zero", "color-text-muted", [@panel, "color-bg"]},
    {"the arrow of a merge record", "color-text-muted", [@panel, "color-bg"]}
  ]

  # {text, selector, property, value}: the rule that gives a text of @texts
  # its colour or its ground.
  @drawn [
    {"an attention note's text", ".data-note--attention", "color", "var(--color-warning)"},
    {"an attention note's tint", ".data-note--attention", "background",
     "var(--color-warning-soft)"},
    {"the pending cue in a note", ".data-note .recomputing-cue", "color", "inherit"},
    {"the dash of a month", ".matrix-zero", "color", "var(--color-text-muted)"},
    {"the arrow of a merge record", ".merge-record__arrow", "color", "var(--color-text-muted)"}
  ]

  # {ink, mode, figures}: the ratios board 04-number-colours states, on the
  # canvas, a panel and the problem tint over a panel.
  @board [
    {"color-positive", :light, ["5.11", "5.47", "4.56"]},
    {"color-danger", :light, ["5.08", "5.44", "4.53"]},
    {"color-positive", :dark, ["10.32", "9.40", "8.51"]},
    {"color-danger", :dark, ["7.14", "6.50", "5.89"]}
  ]

  # User story:
  # As the operator reading in either theme and under any accent,
  # I want every link, signed figure, note and quiet mark to stand at 4.5:1 or
  # more on whatever surface it sits on,
  # so that no accent and no theme makes a word hard to read (UX-DR8; issues
  # 908, 1149, 1180; board 04-number-colours of
  # ux-design-2026-11-02-sprint23).
  test "every text clears the text floor on each ground it stands on, in every theme and accent" do
    low =
      for {theme, _mode} <- @themes,
          accent <- Stylesheet.accents(),
          {text, ink, grounds} <- @texts,
          ground <- grounds,
          ratio = ratio(theme, accent, ink, ground),
          ratio < @floor,
          uniq: true,
          do:
            "#{text}: #{ink} on #{inspect(ground)} under #{accent} in #{theme} " <>
              "measures #{Float.round(ratio, 2)}:1"

    assert low == [], "below #{@floor}:1:\n" <> Enum.join(low, "\n")

    for {text, selector, property, value} <- @drawn do
      set =
        for {list, name, set} <- Stylesheet.declarations(),
            selector in parts(list),
            do: {name, set}

      assert for({^property, taken} <- set, do: taken) == [value],
             "#{text}: #{selector} sets #{inspect(set)}"

      refute List.keymember?(set, "opacity", 0), "#{text}: #{selector} fades with an opacity"
    end

    for {ink, mode, figures} <- @board, {theme, ^mode} <- @themes do
      measured =
        for ground <- ["color-bg", @panel, {"color-danger-soft", @panel}],
            do: theme |> ratio(nil, ink, ground) |> figure()

      assert measured == figures,
             "#{ink} in #{theme} measures #{inspect(measured)}, the board #{inspect(figures)}"
    end
  end

  # User story:
  # As the operator choosing an accent in the top bar,
  # I want those offered to be those the stylesheet defines,
  # so that each one is measured above.
  test "the top bar offers the accents that are measured" do
    offered =
      (&AppShell.shell/1)
      |> render_component(%{inner_block: []})
      |> document()
      |> Floki.attribute("[data-accent-choice]", "data-accent-choice")

    assert Enum.sort(offered) == Enum.sort(Stylesheet.accents())
  end

  # The computation reproduces DESIGN.md's archived figures, so the floor above
  # is the table's and not a second method's.
  test "the computation reproduces the recorded ratios" do
    assert_in_delta contrast({124, 58, 237, 1.0}, {246, 247, 250, 1.0}), 5.32, 0.005
    assert_in_delta contrast({225, 29, 72, 1.0}, {246, 247, 250, 1.0}), 4.38, 0.005
    assert_in_delta contrast({185, 28, 28, 1.0}, {255, 228, 230, 1.0}), 5.39, 0.005
  end

  # User story (issues 1170 and 1180):
  # As the designer reading DESIGN.md's computed contrast table,
  # I want its chart rows measured against the colour the chart frame paints
  # and its cue rows against the note's tint over a panel, each with the ratio
  # app.css gives,
  # so that a marker, an axis value or a cue the table passes does pass on the
  # screen.
  test "the design document's rows state the ratio the stylesheet gives" do
    rows =
      "_bmad-output/planning-artifacts/design-language/DESIGN.md"
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&String.starts_with?(&1, "| "))

    # The chart frame paints the canvas in both themes (test/browser/chart_axis_test.exs).
    frame = "color-bg"
    tint = {"color-warning-soft", @panel}

    for {pair, ink, theme, ground} <- [
          {"tx-buy-dark #10b981 / bg #f6f7fa (the chart frame)", "#10b981", :root, frame},
          {"tx-sell #ef4444 / bg (the chart frame)", "#ef4444", :root, frame},
          {"buy marker as built, positive #0f766e / bg (the chart frame)", "color-positive",
           :root, frame},
          {"sell marker as built, danger #ce1b42 / bg (the chart frame)", "color-danger", :root,
           frame},
          {"chart axis, text-muted #5a6577 / bg (the chart frame)", "color-text-muted", :root,
           frame},
          {"tx-buy-dark #10b981 / bg-dark #0b0f14 (the chart frame)", "#10b981", :system_dark,
           frame},
          {"tx-sell #ef4444 / bg-dark (the chart frame)", "#ef4444", :system_dark, frame},
          {"buy marker as built, positive-dark #2dd4bf / bg-dark (the chart frame)",
           "color-positive", :system_dark, frame},
          {"sell marker as built, danger-dark #fb7185 / bg-dark (the chart frame)",
           "color-danger", :system_dark, frame},
          {"chart axis, text-muted-dark #8b97a8 / bg-dark (the chart frame)", "color-text-muted",
           :system_dark, frame},
          {"recomputing-cue in an attention note, warning #b45309 / warning-soft over bg-elevated",
           "color-warning", :root, tint},
          {"recomputing-cue in an attention note, warning-dark #fbbf24 / warning-soft-dark over bg-elevated-dark",
           "color-warning", :system_dark, tint}
        ] do
      row = Enum.find(rows, &String.starts_with?(&1, "| #{pair} |")) || flunk("no row: #{pair}")
      [_pair, stated | _] = row |> String.split("|", trim: true) |> Enum.map(&String.trim/1)
      measured = theme |> ratio(nil, ink, ground) |> figure()

      assert String.trim(stated, "*") == measured,
             "#{pair}: the table says #{stated}, app.css #{measured}"
    end

    refute Enum.any?(rows, &(&1 =~ ~r/^\| (tx-buy|tx-sell)[^|]*chart-surface/)),
           "a marker row is still measured against chart-surface"
  end

  defp parts(selector), do: String.split(selector, ", ")

  defp ratio(theme, accent, ink, {tint, surface}) do
    contrast(
      color(theme, accent, ink),
      flatten(color(theme, accent, tint), color(theme, accent, surface))
    )
  end

  defp ratio(theme, accent, ink, surface),
    do: contrast(color(theme, accent, ink), color(theme, accent, surface))

  defp figure(ratio), do: :erlang.float_to_binary(ratio, decimals: 2)

  defp color(_theme, _accent, "#" <> _ = literal), do: parse(literal)
  defp color(theme, accent, token), do: theme |> Stylesheet.token!(token, accent) |> parse()

  defp parse("#" <> hex) when byte_size(hex) == 6 do
    <<r::binary-2, g::binary-2, b::binary-2>> = hex
    {String.to_integer(r, 16), String.to_integer(g, 16), String.to_integer(b, 16), 1.0}
  end

  defp parse("rgb(" <> rest) do
    [r, g, b, a] =
      Regex.run(~r/^(\d+) (\d+) (\d+) \/ ([\d.]+)\)$/, rest, capture: :all_but_first)

    {alpha, ""} = Float.parse(a)
    {String.to_integer(r), String.to_integer(g), String.to_integer(b), alpha}
  end

  # --- WCAG 2.x ----------------------------------------------------------------

  defp flatten({r, g, b, a}, {br, bg, bb, _}) do
    {round(a * r + (1 - a) * br), round(a * g + (1 - a) * bg), round(a * b + (1 - a) * bb), 1.0}
  end

  defp contrast(fg, bg) do
    {l1, l2} = {luminance(fg), luminance(bg)}
    (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
  end

  defp luminance({r, g, b, _}) do
    0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
  end

  defp channel(value) do
    c = value / 255
    if c <= 0.03928, do: c / 12.92, else: :math.pow((c + 0.055) / 1.055, 2.4)
  end
end
