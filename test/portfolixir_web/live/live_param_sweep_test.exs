defmodule PortfolixirWeb.LiveParamSweepTest do
  @moduledoc false
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Portfolixir.LibSource
  alias PortfolixirWeb.LiveSource

  @web "lib/portfolixir_web/"

  # What reads a number or a date out of a text: every parse, cast,
  # from_iso8601 and new of the number and date modules, and the conversions
  # that raise on anything else.
  @raw "(?:(?:Integer|Float|Decimal|Date|Time|DateTime|NaiveDateTime|Calendar\\.ISO|Ecto\\.Type)" <>
         "\\.(?:parse|cast|from_iso8601|new)\\w*!?|" <>
         "(?:String|List|:erlang|:string)\\.(?:\\w+_)?to_(?:integer|float))"

  # The calls of one, each by its file and function, with what bounds it. The
  # first six read what a client sends; the others are handed the app's own
  # figures.
  @registered %{
    {"live_param.ex", :integer, "Integer.parse"} =>
      "the whole text, inside the range its caller names",
    {"view_scope.ex", :normalize, "Integer.parse"} =>
      "a positive id, only compared with the ids of the stored views",
    {"benchmark_scope.ex", :normalize_selector, "Integer.parse"} =>
      "a positive id up to the last a column holds",
    {"benchmark_scope.ex", :parse_decimal, "Decimal.parse"} =>
      "at most 32 characters, then the range and scale of Benchmark.exact_rate/1",
    {"date_input.ex", :to_iso, "String.to_integer"} => "one to four digits",
    {"date_input.ex", :to_iso, "Date.new"} =>
      "a year of at most four digits, handed on as ISO for the changeset to bound",
    {"components/cycle_chart.ex", :number, "Float.parse"} => "a coordinate the chart wrote",
    {"components/security_chart.ex", :chart_decimal, "Decimal.new"} =>
      "a stored close or booking",
    {"live/dashboard/widgets/allocation.ex", :min_drift_decimal, "Decimal.new"} =>
      "one of the page's drift steps",
    {"live/dashboard/widgets/allocation.ex", :target_mismatch?, "Decimal.new"} =>
      "a whole number",
    {"live/dashboard/widgets/crash_chart.ex", :read, "Date.from_iso8601!"} =>
      "the ends of a period the app resolved",
    {"live/dashboard/widgets/monthly_returns.ex", :title, "Date.new!"} =>
      "a month of a year the calendar read answered",
    {"live/dashboard/widgets/trading_activity.ex", :figure_width, "Decimal.new"} =>
      "a count of the trading activity's read",
    {"live/dashboard/widgets/trading_activity.ex", :plot_month, "Decimal.new"} =>
      "a sum or a count of the trading activity's read",
    {"live/portfolio/stacked_chart.ex", :tick_label, "Decimal.new"} =>
      "a percent the chart rounded",
    {"live/risk/crash_section.ex", :bar_style, "Decimal.new"} =>
      "a place on the track the section wrote",
    {"live/securities/security_form_dialog.ex", :chain_help, "Decimal.new"} =>
      "a known chain's interval",
    {"live/securities/security_form_dialog.ex", :estimate_text, "Decimal.new"} =>
      "a stored block height",
    {"live/securities_live.ex", :decimal_for_display, "Decimal.new"} =>
      "a figure of the security's reads",
    {"live/securities_live.ex", :range_to_dates, "Date.new!"} =>
      "the first day of the current year"
  }

  # User story (E25 S4, F16, F17, #868; the test review, G-198 and G-199):
  # As the maintainer adding a page or a control,
  # I want a test to name any part of the web layer that parses an id, an
  # integer, a date or a decimal by itself,
  # so that the bounded rule every page shares is not bypassed by a local copy
  # the way `/snapshots?snapshot=` and `/tax?year=` once were.
  #
  # Acceptance criteria:
  # - No file of lib/portfolixir_web/ outside the controllers, whose parameters
  #   the API's own sweeps send past their bounds, calls a raw parser on
  #   anything but literals, in a template neither, except the calls
  #   registered above, each with its bound.
  # - None gives such a module another name or imports it.
  # - A registered function that calls another parser is refused, and so is a
  #   registered call that is gone.
  test "the web layer parses no id, integer, date or decimal by itself" do
    for {what, code, found} <- [
          {"through the shared rules",
           "def f(p), do: {LiveParam.year(p), BoundedDate.parse(p), BoundedDecimal.parse(p)}",
           []},
          {"a literal", ~S|def f(x), do: Decimal.add(x, Decimal.new("0.5"))|, []},
          {"a literal in a template", ~S|def f(assigns), do: ~H"<%= Decimal.new(0) %>"|, []},
          {"the page's own date", "def f(d), do: Date.to_iso8601(d)", []},
          {"named in a comment and a doc string",
           ~s|# Date.from_iso8601(d)\n@doc "Date.from_iso8601(d)"\ndef f(d), do: d|, []},
          {"a bang and a rescue", "def f(d) do\n  Date.from_iso8601!(d)\nrescue\n  _ -> nil\nend",
           ["Date.from_iso8601!"]},
          {"a new from a text", "defp f(x), do: Decimal.new(x)", ["Decimal.new"]},
          {"a cast in a pipe", "def f(x), do: x |> String.trim() |> Decimal.cast()",
           ["Decimal.cast"]},
          {"floats", "def f(x), do: {Float.parse(x), String.to_float(x)}",
           ["Float.parse", "String.to_float"]},
          {"handed on as a function", "def f(xs), do: Enum.map(xs, &String.to_integer/1)",
           ["String.to_integer"]},
          {"Erlang's own", "def f(x), do: :erlang.binary_to_integer(x)",
           [":erlang.binary_to_integer"]},
          {"a date from its parts", "def f(y), do: Date.new!(y, 1, 1)", ["Date.new!"]},
          {"in a template", ~S|def f(assigns), do: ~H"<b title={Date.from_iso8601!(@d)}>x</b>"|,
           ["Date.from_iso8601!"]},
          {"under another name", "alias Date, as: D\ndef f(d), do: D.from_iso8601!(d)",
           ["alias Date"]},
          {"imported", "import Integer, only: [parse: 1]\ndef f(x), do: parse(x)",
           ["import Integer"]}
        ] do
      calls = for {_function, call} <- raw_calls("defmodule Probe do\n#{code}\nend"), do: call
      assert {what, Enum.sort(calls)} == {what, found}
    end

    gained = """
    defmodule Probe do
      def f(year, date), do: {Date.new!(year, 1, 1), Date.from_iso8601(date)}
    end
    """

    assert judge([{"probe.ex", gained}], [
             {"probe.ex", :f, "Date.new!"},
             {"probe.ex", :g, "Date.new!"}
           ]) ==
             {[{"probe.ex", :f, "Date.from_iso8601"}], [{"probe.ex", :g, "Date.new!"}]}

    sources =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          file = String.replace_prefix(path, @web, ""),
          not String.starts_with?(file, "controllers/"),
          do: {file, LibSource.read!(path)}

    {refused, gone} = judge(sources, Map.keys(@registered))

    assert refused == [],
           "parse through PortfolixirWeb.LiveParam, BoundedDate or BoundedDecimal: " <>
             inspect(refused)

    assert gone == []
  end

  # User story (E25 S4, F17):
  # As the maintainer,
  # I want every page and component to end its event handling with a clause
  # that ignores what it does not know,
  # so that a new control's event cannot become a crash for every other name.
  #
  # Acceptance criteria:
  # - The last `handle_event/3` clause of every LiveView and LiveComponent
  #   matches any event and any payload.
  test "every page and component ends handle_event with a catch-all clause" do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    live_modules =
      Enum.filter(modules, fn module ->
        Code.ensure_loaded?(module) and function_exported?(module, :__live__, 0)
      end)

    assert length(live_modules) > 10

    missing =
      for module <- live_modules, not LiveSource.catch_all_event?(module), do: inspect(module)

    assert missing == [], "no catch-all handle_event/3 in: " <> Enum.join(missing, ", ")
  end

  # The calls in `sources` (file and text) that are not registered, and the
  # registered ones no source holds.
  defp judge(sources, registered) do
    calls =
      for {file, source} <- sources,
          {function, call} <- raw_calls(source),
          uniq: true,
          do: {file, function, call}

    {calls -- registered, registered -- calls}
  end

  # The raw parsers a source calls, each with the function that calls it.
  defp raw_calls(source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)

    for(call <- collect(tree, &renamed/1), do: {:module, call}) ++
      for {name, _head, body} <- LibSource.defs(tree),
          call <- collect(body, &raw/1),
          do: {name, call}
  end

  defp collect(tree, read) do
    {_tree, calls} = Macro.prewalk(tree, [], &{&1, read.(&1) ++ &2})
    Enum.uniq(calls)
  end

  defp raw({{:., _, [module, function]}, _, args}) do
    call = "#{name(module)}.#{function}"
    if call =~ ~r/^#{@raw}$/ and not literals?(args), do: [call], else: []
  end

  defp raw({:sigil_H, _, [{:<<>>, _, [template]}, _]}) do
    for [_all, call | args] <- Regex.scan(~r/(?<![\w.])(#{@raw})(?:\(([^()]*)\))?/, template),
        not (List.to_string(args) =~ ~r/^[\d"'.,\s-]+$/),
        do: call
  end

  defp raw(_node), do: []

  # `alias Date, as: D` and `import Date`, which leave a call without the name
  # of its module.
  defp renamed({directive, _, [{:__aliases__, _, _} = module | opts]})
       when directive in [:alias, :import] do
    hides? = directive == :import or match?([[{:as, _}]], opts)

    if hides? and "#{name(module)}.parse" =~ ~r/^#{@raw}$/,
      do: ["#{directive} #{name(module)}"],
      else: []
  end

  defp renamed(_node), do: []

  defp name({:__aliases__, _, _} = module), do: Macro.to_string(module)
  defp name(module) when is_atom(module), do: inspect(module)
  defp name(_computed), do: nil

  defp literals?(args),
    do: args != [] and Enum.all?(args, &(is_number(&1) or is_binary(&1)))
end
