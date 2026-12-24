defmodule Portfolixir.Invariants.DisplayedDatesTest do
  # Sprint 19 PR γ U3 (issues 1061, 1087, 1088; board
  # ux-design-2026-10-04/05-dates-charts): UX-DR19 as amended on 2026-10-03
  # says a date the page only shows follows the page's language through
  # `Format.date`, and ISO stays where a date is entered or exchanged. The
  # issues listed the screens a reader found; the board found as many again
  # that no issue named. This meta-test keeps the sweep swept: it scans the
  # web layer's source, AST-based, so a mention in a comment or a doc string
  # never counts. A date a template prints with no call at all is read where it
  # shows, on every page in German: `test/browser/page_layout_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.LibSource
  alias PortfolixirWeb.Securities.FilterPopover
  alias PortfolixirWeb.TemplateTree

  # The API is the exchange format: its JSON keeps ISO by contract.
  @excluded_dirs ["lib/portfolixir_web/controllers/api/"]

  # In a HEEx template, an ISO date inside one of these attributes is a value
  # a machine reads, not text a reader sees.
  @machine_attributes ~w(datetime value href navigate patch)
  @machine_attribute_prefixes ~w(phx-value- data-)

  # Outside a template, the functions that build an ISO date for a machine,
  # each with its reason. Every entry must still make the call, so the list
  # never outlives its reason.
  @allowed %{
    {"lib/portfolixir_web/format.ex", :date} =>
      "the English form of a displayed date is ISO (UX-DR19)",
    {"lib/portfolixir_web/components/security_chart.ex", :payload_date} =>
      "the crosshair hook's JSON: the zoom sends the dates back as the custom range",
    {"lib/portfolixir_web/components/changed_since.ex", :since_value} =>
      "the since= URL value, the API's own parameter",
    {"lib/portfolixir_web/live/risk/policy_rule_dialog.ex", :valid_from_value} =>
      "the rule dialog's \"In force from\" input value",
    {"lib/portfolixir_web/live/securities/security_form_dialog.ex", :date_value} =>
      "the bond section's date input values",
    {"lib/portfolixir_web/live/securities/merge_dialog.ex", :isin_change_default} =>
      "the ISIN-change date input's default",
    {"lib/portfolixir_web/live/securities/quote_release_dialog.ex", :iso} =>
      "the release range's input values and its chips' phx-values",
    {"lib/portfolixir_web/live/securities/manual_quotes.ex", :datetime_value} =>
      "the datetime attribute of the note's <time>, built as safe markup",
    {"lib/portfolixir_web/live/securities_live.ex", :research_today_value} =>
      "the research entry's as-of input default",
    {"lib/portfolixir_web/live/journal_live.ex", :since_value} =>
      "the journal's „Seit“ input value, the API's since= date",
    {"lib/portfolixir_web/live/transaction_management_live.ex", :date_field_value} =>
      "the booking drawer's date input and the notes drawer's disabled one",
    {"lib/portfolixir_web/live/portfolio_live.ex", :period_pairs} =>
      "Wealth's from= and to= address values, the popover's own input format (#1432)",
    {"lib/portfolixir_web/live/risk/crash_section.ex", :holdings_link} =>
      "„Im Depot ansehen“: Wealth's from= and to= address values (Sprint 29 C6, F4)",
    # The S32 closing act's UAT, finding 9: the own period dialog's Von and
    # Bis show a stored day through `PortfolixirWeb.DateInput`, DD.MM.YYYY
    # in German; ISO is its English field value and the day it hands on.
    {"lib/portfolixir_web/date_input.ex", :value} =>
      "a date text input's value on an English page, read back by to_iso/1",
    {"lib/portfolixir_web/date_input.ex", :to_iso} =>
      "the typed date handed to the context and the API as ISO, never shown"
  }

  # User story:
  # As a German-speaking operator,
  # I want every date the app only shows me to read DD.MM.YYYY,
  # so that a screen nobody listed does not slip back to ISO beside the
  # screens a sweep fixed.
  #
  # Acceptance criteria:
  # - No template in lib/portfolixir_web renders `Date.to_iso8601`,
  #   `DateTime.to_iso8601`, `NaiveDateTime.to_iso8601`, `Date.to_string` or
  #   a `Calendar.strftime` with an ISO date format, except inside a
  #   `datetime`, `value`, `href`, `navigate`, `patch`, `phx-value-*` or
  #   `data-*` attribute.
  # - No function outside a template makes one of those calls unless it is
  #   on the allow-list with its reason; the API directory is out of scope.
  # - Every allow-list entry still makes the call.
  test "no template or LiveView renders an ISO date outside the allow-list" do
    calls = for path <- sources(), call <- iso_calls(LibSource.read!(path)), do: {path, call}

    offenders =
      for {path, call} <- calls, offender?(path, call) do
        "#{path}:#{call.line} — #{call.what}#{where(call)}"
      end

    assert offenders == [], """
    A displayed date goes through PortfolixirWeb.Format.date/2 (DD.MM.YYYY in
    German, ISO in English; UX-DR19, Sprint 19 U3). ISO is for a date a machine
    reads: put it in a `datetime`, `value`, `phx-value-*` or `data-*`
    attribute, or add the function to the allow-list here with its reason.
    #{Enum.join(offenders, "\n")}
    """

    for {{path, function}, _reason} <- @allowed do
      assert Enum.any?(calls, fn {p, call} ->
               p == path and call.context == {:code, function}
             end),
             "#{path} #{function} no longer builds an ISO date; remove it from the allow-list"
    end
  end

  test "the scan flags a displayed ISO date and passes a machine's" do
    misread =
      for {what, code, expected} <- [
            {"a cell's text", ~S|def r(assigns), do: ~H"<td><%= Date.to_iso8601(@d) %></td>"|,
             [{"Date.to_iso8601", {:template, :text}}]},
            {"a text in braces", ~S|def r(assigns), do: ~H"<b>{Date.to_iso8601(@d)}</b>"|,
             [{"Date.to_iso8601", {:template, :text}}]},
            {"a tooltip", ~S|def r(assigns), do: ~H"<b title={Date.to_iso8601(@d)}>x</b>"|,
             [{"Date.to_iso8601", {:template, {:attribute, "title"}}}]},
            {"a function's label",
             ~S|defp label(at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M")|,
             [{"Calendar.strftime", {:code, :label}}]},
            {"a time's machine value",
             ~S|def r(assigns), do: ~H"<time datetime={Date.to_iso8601(@d)}>x</time>"|, []},
            {"an input's value",
             ~S|def r(assigns), do: ~H"<input value={@d && Date.to_iso8601(@d)} />"|, []},
            {"a time of day", ~S|defp t(at), do: Calendar.strftime(at, "%H:%M")|, []},
            {"a doc string", ~S|@doc "Date.to_iso8601/1"|, []}
          ],
          flagged = Enum.reject(iso_calls("defmodule A do\n  #{code}\nend"), &machine?/1),
          read = Enum.map(flagged, &{&1.what, &1.context}),
          read != expected or Enum.any?(flagged, &(&1.line != 2)),
          do: "#{what}: #{inspect(flagged)}"

    assert misread == [], Enum.join(misread, "\n")
  end

  # The date fields that miss a part of the rule today: found wrong, not allowed.
  # Each part here is still missing, so a field put right leaves the list.
  @known_wrong %{
    {"merge_preview.ex", "merge[isin_changed_on]"} => ["pattern", "inputmode"],
    {"quote_release_dialog.ex", "release[from]"} => ["pattern"],
    {"quote_release_dialog.ex", "release[to]"} => ["pattern"]
  }

  # User story:
  # As a maintainer of a product whose every date field is ISO,
  # I want date entry to accept and display ISO in every field,
  # so that a date is entered one way whatever the browser's locale
  # (UX-DR19, issue 641 — a native date input renders the browser locale's
  # format, e.g. MM/DD/YYYY, and cannot be told otherwise).
  #
  # Acceptance criteria:
  # - No native date or time input ships in the web layer.
  # - A field for a date, known by its name, its placeholder or its pattern, is
  #   a text input with the YYYY-MM-DD placeholder and pattern, or with those of
  #   `PortfolixirWeb.DateInput`, ten characters long and without an inputmode:
  #   the digits' keypad of iOS has no dash.
  # - A type an input computes is a registered one, whose values a test reads.
  test "every date field is an ISO text input" do
    native =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          {line, number} <- path |> LibSource.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ ~r/type="(?:date|datetime-local|month|week|time)"/,
          do: "#{path}:#{number}"

    assert native == [], """
    Native date inputs render the browser locale's format and break the
    ISO-input rule (UX-DR19). Use the ISO text-input pattern instead
    (type="text" placeholder="YYYY-MM-DD"
    pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" — no numeric
    inputmode: the iOS digits keypad has no dash):
    #{Enum.join(native, "\n")}
    """

    inputs =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          input <- inputs(LibSource.read!(path)),
          do: {Path.basename(path), input}

    wrong =
      for {file, %{attrs: attrs}} <- inputs,
          missing = missing_parts(attrs),
          missing != [],
          into: %{},
          do: {{file, attrs["name"]}, missing}

    assert wrong == @known_wrong

    # The popover of the securities list's filters: the next test reads it.
    assert for({file, %{attrs: %{"type" => "{" <> _ = type}}} <- inputs, do: {file, type}) ==
             [{"filter_popover.ex", "{input_type(@field.type)}"}]
  end

  test "a filter's value is no native date input, whatever the column" do
    fields = SecurityFields.filterable()
    assert fields != []

    native =
      for field <- fields,
          html = render_component(FilterPopover, id: "filter", field_key: field.key),
          [type] <- Regex.scan(~r/<input type="([^"]*)"/, html, capture: :all_but_first),
          type not in ~w(text number),
          do: {field.key, type}

    assert native == []
  end

  test "a date field without a part of the rule is named, by whatever it is known" do
    iso = ~S|placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10"|

    for {what, input, expected} <- [
          {"an ISO field", ~s|type="text" name="to" #{iso}|, []},
          {"a field in the page's language",
           ~S|type="text" name="period[to]" placeholder={DateInput.placeholder()} pattern={DateInput.pattern()} maxlength="10"|,
           []},
          {"no pattern", ~S|type="text" name="x" placeholder="YYYY-MM-DD" maxlength="10"|,
           ["pattern"]},
          {"a digits' keypad", ~s|type="text" name="x" #{iso} inputmode="numeric"|,
           ["inputmode"]},
          {"another placeholder",
           ~S|type="text" name="x" placeholder="MM/DD/YYYY" pattern="[0-9/]+" maxlength="10"|,
           ["placeholder", "pattern"]},
          {"a name alone", ~S|type="text" name="snapshot[as_of]"|,
           ["placeholder", "pattern", "maxlength"]},
          {"a name that ends in its day", ~S|name="merge[isin_changed_on]"|,
           ["type", "placeholder", "pattern", "maxlength"]},
          {"no date", ~S|type="text" name="bucket[name]" placeholder={gettext("Name")}|, []},
          {"a hidden one", ~S|type="hidden" name="to" value={@to}|, []}
        ] do
      source = """
      defmodule A do
        def r(assigns), do: ~H'''
        <form><input #{input} /></form>
        '''
      end
      """

      assert Enum.map(inputs(source), &missing_parts(&1.attrs)) == [expected], what
    end
  end

  defp inputs(source) do
    for {_function, tags} <- TemplateTree.templates(source),
        {_id, %{tag: "input"} = input} <- Enum.sort(tags),
        do: input
  end

  # What a date field may say, in ISO or in the page's language.
  @date_field %{
    "type" => ["text"],
    "placeholder" => ["YYYY-MM-DD", "{DateInput.placeholder()}"],
    "pattern" => ["[0-9]{4}-[0-9]{2}-[0-9]{2}", "{DateInput.pattern()}"],
    "maxlength" => ["10"],
    "inputmode" => [nil]
  }

  defp missing_parts(attrs) do
    if date_field?(attrs) do
      for part <- ~w(type placeholder pattern maxlength inputmode),
          attrs[part] not in @date_field[part],
          do: part
    else
      []
    end
  end

  defp date_field?(%{"type" => type}) when type in ~w(hidden checkbox radio), do: false

  defp date_field?(attrs) do
    name = ~r/\w+(?=\]?$)/ |> Regex.run(attrs["name"] || "") |> List.wrap() |> Enum.join()

    name =~
      ~r/^(from|to|since|until|start|end|trough|time_stop|as_of)$|(^|_)(date|day|from|until|on)$/ or
      "#{attrs["placeholder"]}" =~ ~r/^[YMDTJ]+\W[YMDTJ]+\W[YMDTJ]+$|DateInput/ or
      attrs["pattern"] in @date_field["pattern"]
  end

  defp sources do
    "lib/portfolixir_web/**/*.ex"
    |> Path.wildcard()
    |> Enum.reject(fn path -> Enum.any?(@excluded_dirs, &String.starts_with?(path, &1)) end)
  end

  defp offender?(_path, %{context: {:template, _}} = call), do: not machine?(call)

  defp offender?(path, %{context: {:code, function}}),
    do: not Map.has_key?(@allowed, {path, function})

  defp machine?(%{context: {:template, {:attribute, name}}}),
    do:
      name in @machine_attributes or
        Enum.any?(@machine_attribute_prefixes, &String.starts_with?(name, &1))

  defp machine?(_call), do: false

  defp where(%{context: {:template, {:attribute, name}}}), do: " in the #{name} attribute"
  defp where(%{context: {:template, :text}}), do: " in template text"
  defp where(%{context: {:code, function}}), do: " in #{function}"

  # -- the scan ---------------------------------------------------------------

  @iso_formats ~r/%Y-%m|%F/

  # Every ISO date call in `source`: %{line, what, context}, where context is
  # {:code, function} outside a template and {:template, :text} or
  # {:template, {:attribute, name}} inside one.
  defp iso_calls(source) do
    source
    |> LibSource.parse!()
    |> walk(nil, [])
    |> Enum.reverse()
  end

  defp walk({kind, _meta, [head | _] = args}, _function, acc)
       when kind in [:def, :defp, :defmacro, :defmacrop] do
    walk(args, function_name(head), acc)
  end

  defp walk({:sigil_H, meta, [{:<<>>, _, parts}, _modifiers]}, _function, acc) do
    template = parts |> Enum.filter(&is_binary/1) |> Enum.join()
    # A heredoc's text starts on the line after its opening quotes.
    first_line = if meta[:delimiter] == ~s("""), do: meta[:line] + 1, else: meta[:line]
    Enum.reverse(template_calls(template, first_line)) ++ acc
  end

  defp walk({{:., _, [{:__aliases__, _, [module]}, fun]}, meta, args} = node, function, acc) do
    acc =
      case iso_call(module, fun, args) do
        nil -> acc
        what -> [%{line: meta[:line], what: what, context: {:code, function}} | acc]
      end

    walk_children(node, function, acc)
  end

  defp walk(node, function, acc), do: walk_children(node, function, acc)

  defp walk_children({left, _meta, right}, function, acc),
    do: walk(right, function, walk(left, function, acc))

  defp walk_children({left, right}, function, acc),
    do: walk(right, function, walk(left, function, acc))

  defp walk_children(list, function, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, function, &2))

  defp walk_children(_leaf, _function, acc), do: acc

  defp function_name({:when, _, [head | _]}), do: function_name(head)
  defp function_name({name, _, _}) when is_atom(name), do: name
  defp function_name(_head), do: nil

  defp iso_call(module, :to_iso8601, _args) when module in [:Date, :DateTime, :NaiveDateTime],
    do: "#{module}.to_iso8601"

  defp iso_call(:Date, :to_string, _args), do: "Date.to_string"

  # Piped or not, the format is the call's string argument.
  defp iso_call(:Calendar, :strftime, args) do
    if Enum.any?(args, &(is_binary(&1) and &1 =~ @iso_formats)), do: "Calendar.strftime"
  end

  defp iso_call(_module, _fun, _args), do: nil

  @template_call ~r/(?:Date|DateTime|NaiveDateTime)\.to_iso8601\b|Date\.to_string\b|Calendar\.strftime\([^)]*"[^"]*(?:%Y-%m|%F)/

  # A template is a string to the parser; its expressions are scanned as
  # text, each call classified by where it stands: inside an EEx tag it is
  # text the reader sees; inside `{…}` it is the value of the attribute the
  # brace opens, or text when the brace opens none.
  defp template_calls(template, start_line) do
    for [{offset, length}] <- Regex.scan(@template_call, template, return: :index) do
      before = binary_part(template, 0, offset)
      line = start_line + length(:binary.matches(before, "\n"))
      what = template |> binary_part(offset, length) |> String.replace(~r/\(.*/s, "")

      %{line: line, what: what, context: {:template, template_context(before)}}
    end
  end

  defp template_context(before) do
    if inside_eex?(before), do: :text, else: brace_context(before)
  end

  defp inside_eex?(before) do
    last_open = last_index(before, "<%")
    last_close = last_index(before, "%>")
    last_open != nil and (last_close == nil or last_open > last_close)
  end

  defp brace_context(before) do
    case open_brace(before) do
      nil ->
        :text

      prefix ->
        case Regex.run(~r/([A-Za-z_:][\w:.-]*)=\s*\z/, prefix) do
          [_, name] -> {:attribute, name}
          nil -> :text
        end
    end
  end

  # The text before the innermost unclosed `{` preceding the call, or nil.
  # A `#{` is a string's interpolation inside an expression, not the brace
  # an attribute or a text expression opens, so the walk passes it.
  defp open_brace(before) do
    chars = String.to_charlist(before)

    chars
    |> Enum.with_index()
    |> Enum.reverse()
    |> Enum.reduce_while(0, fn
      {?}, _index}, depth -> {:cont, depth + 1}
      {?{, index}, 0 -> if hash?(chars, index), do: {:cont, 0}, else: {:halt, {:found, index}}
      {?{, _index}, depth -> {:cont, depth - 1}
      _char, depth -> {:cont, depth}
    end)
    |> case do
      {:found, index} -> chars |> Enum.take(index) |> List.to_string()
      _none -> nil
    end
  end

  defp hash?(chars, index), do: index > 0 and Enum.at(chars, index - 1) == ?#

  defp last_index(text, pattern) do
    case :binary.matches(text, pattern) do
      [] -> nil
      matches -> matches |> List.last() |> elem(0)
    end
  end
end
