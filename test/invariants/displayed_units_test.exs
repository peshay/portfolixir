defmodule Portfolixir.Invariants.DisplayedUnitsTest do
  # Sprint 46 F2 (ADR-0062's third amendment of 2027-01-01, point 2): a figure
  # has one spelling on every screen, and `PortfolixirWeb.Format` writes it: the
  # true minus (U+2212), and "%" and "pp" (German „Pp“) joined to their figure.
  # Before it a template set the sign by hand, as "9.0%" on one screen and
  # "9.0 %" on the next, and a narrow cell broke the line between the two. This
  # scan keeps the sweep swept: it reads the web layer's code and templates as
  # trees, so a comment or a doc string never counts, and both catalogues. What
  # a widget prints in the end, `test/browser/figure_edges.js` reads.
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # `Format` is where units and signs are written; the controllers answer the
  # API, whose figures are plain decimals (ADR-0003).
  @excluded ["lib/portfolixir_web/format.ex", "lib/portfolixir_web/controllers/"]

  # The functions that write a unit themselves, each with its reason.
  @allowed %{
    {"lib/portfolixir_web/live/dashboard/widgets/positions.ex", "bound_percent"} =>
      "a percentage in a security's stored name, the operator's own text",
    {"lib/portfolixir_web/live/dashboard/widgets/monthly_returns.ex", "unit"} =>
      "the head over a year's figures, under the word „Year“",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "series_sign"} =>
      "the word of a choice: the chart's axis in per cent or in the currency",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "shown"} =>
      "the unit of the chart's axis, named over it",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex", "unit_words"} =>
      "the unit of the chart's axis, named over it",
    {"lib/portfolixir_web/live/risk/policy_rule_format.ex", "unit"} =>
      "the unit beside the rule dialog's field, whose figure is typed"
  }

  # The widgets whose unit still stands in a tag of its own, because another
  # lane of Sprint 46 rebuilds their template: the session empties this list
  # when it has merged them. A file put right leaves it.
  @rebuilt_by_another_lane %{}

  # User story:
  # As the operator comparing two figures on two screens,
  # I want a percentage, points and a loss spelled the same way on both,
  # so that I read a difference in the figures and never one in their writing.
  #
  # Acceptance criteria:
  # - No template, string or message in lib/portfolixir_web puts "%" or "pp"
  #   behind a figure: `Format.percentage/2`, `points/2` and their signed forms
  #   answer both together, `in_percent/2` and `in_points/2` join the unit to a
  #   figure already formatted, and a message takes the figure with its unit.
  #   A CSS length (`width: …%`) is no figure.
  # - No function answers a bare unit or a bare hyphen for a caller to join.
  # - No formatted figure stands in the attribute a machine reads, `value`,
  #   `style` or a coordinate of an SVG: those keep the plain decimal.
  # - A function or a file on a list here still does what the list says.
  test "no template, string or message spells a figure's unit or minus by hand" do
    found =
      for path <- sources(),
          {function, text} <- by_hand(LibSource.read!(path)),
          do: {path, function, text}

    wrong =
      for {path, function, text} <- found,
          not Map.has_key?(@allowed, {path, function}),
          function not in Map.get(@rebuilt_by_another_lane, path, []),
          do: "#{path} #{function}: #{text}"

    assert wrong == [], """
    A figure's unit and minus come from PortfolixirWeb.Format (ADR-0062, the third
    amendment of 2027-01-01, point 2): percentage/2, points/2, in_percent/2 or
    in_points/2, and a message takes the figure with its unit. What a machine
    reads takes the plain decimal (DecimalInput.value/2, Format.amount_attribute/1).
    #{Enum.join(wrong, "\n")}
    """

    listed =
      Map.keys(@allowed) ++
        for {path, functions} <- @rebuilt_by_another_lane, name <- functions, do: {path, name}

    done = listed -- for {path, function, _text} <- found, do: {path, function}
    assert done == [], "no longer written by hand; take it off its list: #{inspect(done)}"
  end

  # Acceptance criteria:
  # - No message of either catalogue puts a unit behind a placeholder, and no
  #   figure it states itself is spelled otherwise: "5%" in English, „5 %“ with
  #   a no-break space in German, a true minus in both.
  test "both catalogues spell a figure as the pages do" do
    wrong =
      for domain <- ~w(default errors),
          message <-
            Expo.PO.parse_file!("priv/gettext/de/LC_MESSAGES/#{domain}.po").messages,
          {language, text} <- texts(message),
          misspelled?(language, text),
          do: "#{language}: #{text}"

    assert wrong == [], Enum.join(wrong, "\n")
  end

  test "the scan flags each way to spell a figure by hand and passes what is none" do
    misread =
      for {what, code, expected} <- [
            # The template.
            {"a sign after an output", ~S|def r(a), do: ~H"<b><%= @p %>%</b>"|, ["…%"]},
            {"a sign after braces", ~S|def r(a), do: ~H"<b>{@p} %</b>"|, ["… %"]},
            {"points after an output", ~S|def r(a), do: ~H"<b><%= @p %> pp</b>"|, ["… pp"]},
            {"a sign in a tag of its own", ~S|def r(a), do: ~H"<b>{@p}<small>%</small></b>"|,
             ["…%"]},
            {"a hyphen before an output", ~S|def r(a), do: ~H"<b>-<%= @p %></b>"|, ["-…"]},
            {"a unit that is none", ~S|def r(a), do: ~H"<b>{@p} ppm, {@q}</b>"|, []},
            {"a field's unit", ~S|def r(a), do: ~H"<input value={@p} /><span>%</span>"|, []},
            {"a unit in the next cell", ~S|def r(a), do: ~H"<td>{@p}</td><td>% held</td>"|, []},
            {"a range", ~S|def r(a), do: ~H"<b>{@from}-{@to}</b>"|, []},
            # The attributes.
            {"a formatted figure in a field",
             ~S|def r(a), do: ~H"<input value={Format.decimal(@p, 2)} />"|,
             ["input value={Format.decimal(@p, 2)}"]},
            {"one in a style", ~S|def r(a), do: ~H"<i style={Format.percentage(@p)}></i>"|,
             ["i style={Format.percentage(@p)}"]},
            {"one as a coordinate", ~S|def r(a), do: ~H"<rect x={Format.percent(@p)} />"|,
             ["rect x={Format.percent(@p)}"]},
            {"a plain decimal in a field",
             ~S|def r(a), do: ~H"<input value={Format.amount_attribute(@p)} />"|, []},
            {"a component's figure", ~S|def r(a), do: ~H"<.stat value={Format.money(@p)} />"|,
             []},
            {"a width", ~S|def r(a), do: ~H'<i style={"width: #{@p}%"}></i>'|, []},
            # The code.
            {"a joined sign", ~S|def t(p), do: Format.percent(p) <> "%"|,
             [~S|Format.percent(p) <> "%"|]},
            {"a joined sign inside a text", ~S|def t(p), do: p <> " % of it"|,
             [~S|p <> " % of it"|]},
            {"an interpolated sign", ~S|def t(p), do: "about #{p} %"|, [~S|"about #{p} %"|]},
            {"interpolated points", ~S|def t(p), do: "#{p}\u00A0Pp off"|,
             [~S|"#{p}| <> "\u00A0" <> ~S|Pp off"|]},
            {"one in a template's expression", ~S|def r(a), do: ~H'<b title={"#{@p}%"}></b>'|,
             [~S|"#{@p}%"|]},
            {"a joined hyphen", ~S|def t(p), do: "-" <> Format.money(p)|,
             [~S|"-" <> Format.money(p)|]},
            {"an interpolated hyphen", ~S|def t(p), do: "sold (-#{Format.money(p)})"|,
             [~S|"sold (-#{Format.money(p)})"|]},
            {"a function's sign", ~S|def t(p), do: if(p, do: "-", else: "+")|, [~S|"-"|]},
            {"a clause's unit", ~S|def t(p), do: (case p do 1 -> "%" end)|, [~S|"%"|]},
            {"a width in code", ~S|def t(p), do: "width: #{p}%"|, []},
            {"an identifier", ~S|def t(p), do: "row-#{p}-#{p}" <> "-#{p}"|, []},
            {"a wildcard", ~S|def t(p), do: String.replace(p, "%", "")|, []},
            # The messages.
            {"a message's sign", ~S|def t(p), do: gettext("%{pct}% held", pct: p)|,
             [~S|"%{pct}% held"|]},
            {"a message's points", ~S|def t(p), do: gettext("%{pp} pp off", pp: p)|,
             [~S|"%{pp} pp off"|]},
            {"a figure a message states", ~S|def t, do: gettext("from 5 % on")|,
             [~S|"from 5 % on"|]},
            {"two figures in a row", ~S|def t(p), do: gettext("%{a}%{b}, 5% and −5", a: p, b: p)|,
             []},
            {"a doc string", ~S|@doc "5 % of %{x} %"|, []}
          ],
          read = for({_function, text} <- by_hand("defmodule A do\n  #{code}\nend"), do: text),
          read != expected,
          do: "#{what}: #{inspect(read)}, not #{inspect(expected)}"

    assert misread == [], Enum.join(misread, "\n")

    for {language, text, wrong?} <- [
          {:de, "ab %{pct} %", true},
          {:de, "ab %{pct}\u00A0%", true},
          {:de, "±%{pp} Pp", true},
          {:de, "ab 5 %", true},
          {:de, "ab 5%", true},
          {:de, "um 5\u00A0pp", true},
          {:de, "von -5 bis 5", true},
          {:de, "ab %{pct}, ab 5\u00A0%, um 5\u00A0Pp, von −5 an, %{a}%{b}", false},
          {:de, "am 2026-01-05 um 9-10 Uhr", false},
          {:en, "from 5 %", true},
          {:en, "from -5 on", true},
          {:en, "from 5%, 5\u00A0pp off", false}
        ],
        do: assert({text, misspelled?(language, text)} == {text, wrong?})
  end

  defp sources do
    "lib/portfolixir_web/**/*.ex"
    |> Path.wildcard()
    |> Enum.reject(&String.starts_with?(&1, @excluded))
  end

  # -- the source ---------------------------------------------------------------

  @unit "(?:%(?!\\{)|[Pp]p\\b)"
  @unit_first ~r/^[ \x{A0}]?#{@unit}/u
  # What stands before a length of a style: `width: `, `calc(`.
  @css_before ~r/(?:[a-z-]+: ?|calc\()$/
  @placeholder ~r/%\{\w+\}[ \x{A0}]?#{@unit}/u
  @hyphen_last ~r/(?:^|[\s(±≈])-$/u

  # Every place in `source` that spells a unit or a minus by hand, as
  # `{function, what it wrote}`; what stands outside a function is `"module"`.
  defp by_hand(source) do
    code =
      for {function, _head, body} <- source |> LibSource.parse!() |> LibSource.scopes(),
          node <- body |> Macro.prewalk(&undocumented/1) |> LibSource.nodes(),
          text <- in_code(node),
          do: {"#{function}", text}

    templates =
      for {function, tags} <- TemplateTree.templates(source),
          text <- in_text(tags) ++ in_attributes(tags) ++ in_expressions(tags),
          do: {"#{function}", text}

    Enum.uniq(code ++ templates)
  end

  defp undocumented({:@, _meta, [{name, _, _}]}) when name in [:doc, :moduledoc, :typedoc],
    do: nil

  defp undocumented({name, meta, [_ | _]}) when name in [:attr, :slot], do: {name, meta, []}
  defp undocumented(node), do: TemplateTree.compiled(node)

  defp in_code({:<>, _meta, [left, right]} = node),
    do: if(joined?(left, right), do: [Macro.to_string(node)], else: [])

  defp in_code({:<<>>, _meta, parts} = node) do
    if [nil | parts] |> Enum.zip(parts) |> Enum.any?(&interpolated?(&1, parts)),
      do: [Macro.to_string(node)],
      else: []
  end

  # A branch, a clause or a body that answers the sign alone.
  defp in_code({:do, sign}), do: alone(sign)
  defp in_code({:else, sign}), do: alone(sign)
  defp in_code({:->, _meta, [_head, sign]}), do: alone(sign)

  defp in_code(text) when is_binary(text),
    do: if(text =~ @placeholder or text =~ stated(:en), do: [inspect(text)], else: [])

  defp in_code(_node), do: []

  defp alone(sign) when sign in ["%", " %", "\u00A0%", "pp", " pp", "-"], do: [inspect(sign)]
  defp alone(_other), do: []

  defp joined?(left, right) do
    (not is_binary(left) and first(right) =~ @unit_first) or
      (is_binary(left) and left =~ @hyphen_last and figure?(right))
  end

  defp first({:<>, _meta, [left, _right]}), do: first(left)
  defp first({:<<>>, _meta, [text | _parts]}) when is_binary(text), do: text
  defp first(text) when is_binary(text), do: text
  defp first(_expression), do: ""

  # A part of a string and the one before it: a unit behind an expression that
  # is no length of a style, or a hyphen before a formatted figure.
  defp interpolated?({{:"::", _, _} = expression, text}, parts) when is_binary(text),
    do: text =~ @unit_first and not (before(expression, parts) =~ @css_before)

  defp interpolated?({text, {:"::", _, _} = expression}, _parts) when is_binary(text),
    do: text =~ @hyphen_last and figure?(expression)

  defp interpolated?(_pair, _parts), do: false

  defp before(expression, parts) do
    case Enum.take_while(parts, &(&1 != expression)) do
      [] -> ""
      earlier -> first(List.last(earlier))
    end
  end

  defp figure?(tree), do: Macro.to_string(tree) =~ ~r/\b(?:Format|Decimal)\./

  # -- the templates --------------------------------------------------------------

  # The tags that stand in a line of text; any other ends what is read before it.
  @in_line ~w(a abbr b em i small span strong sub sup)
  @output "\x01"

  defp in_text(tags) do
    for [found] <-
          Regex.scan(~r/\x{1}\s*#{@unit}|(?:^|[\s(±])-\x{1}(?!\s*-)/u, content(tags[0], tags)),
        do: found |> String.trim() |> String.replace(@output, "…")
  end

  defp content(tag, tags) do
    text =
      Enum.map_join(tag.children, fn
        {:text, text} -> Regex.replace(~r/<%=.*?%>|\{(?:[^{}]|\{[^{}]*\})*\}/s, text, @output)
        {:node, id} -> content(tags[id], tags)
      end)

    if tag.tag in @in_line, do: text, else: "\n|\n#{text}\n|\n"
  end

  @machine_attributes ~w(value style d x y x1 x2 y1 y2 cx cy r width height points transform)

  # A component's attribute is no element's: its template is read where it stands.
  defp in_attributes(tags) do
    for {_id, %{tag: <<letter, _::binary>> = tag, attrs: attrs}} <- Enum.sort(tags),
        letter in ?a..?z,
        name <- @machine_attributes,
        is_binary(attrs[name]) and attrs[name] =~ ~r/\bFormat\.(?!amount_attribute\b)/,
        do: "#{tag} #{name}=#{attrs[name]}"
  end

  # The compiled template writes an attribute's string into its static parts, so
  # its expression is read as it is written.
  defp in_expressions(tags) do
    for {_id, %{attrs: attrs}} <- Enum.sort(tags),
        {_name, "{" <> expression} <- Enum.sort(attrs),
        {:ok, tree} <- [LibSource.parse(String.slice(expression, 0..-2//1))],
        node <- LibSource.nodes(tree),
        text <- in_code(node),
        do: text
  end

  # -- the messages ---------------------------------------------------------------

  @loss ~r/(?:^|[\s(±])-\d/u

  defp misspelled?(language, text),
    do: text =~ @placeholder or text =~ @loss or text =~ stated(language)

  defp stated(:en), do: ~r/\d[ \x{A0}]%(?!\{)|\d(?:| )pp\b/u
  defp stated(:de), do: ~r/\d(?:| )%(?!\{)|\d(?:| )Pp\b|\d.?pp\b/u

  defp texts(%Expo.Message.Singular{} = message),
    do: [en: text(message.msgid), de: text(message.msgstr)]

  defp texts(%Expo.Message.Plural{} = message) do
    [en: text(message.msgid), en: text(message.msgid_plural)] ++
      for {_form, german} <- message.msgstr, do: {:de, text(german)}
  end

  defp text(parts), do: IO.iodata_to_binary(parts)
end
