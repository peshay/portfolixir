defmodule Portfolixir.Invariants.MergeRefusalIdentifiersTest do
  @moduledoc """
  ADR-0054 §4 and #965's rule, applied to identifiers (security review
  2026-10-12, H11): a sentence a merge guard or a merge refusal writes names
  a record by its kind and id, and an identity by its kind. A stored ISIN,
  WKN or ticker is text a file, a provider or an earlier session wrote, so
  it travels as a data field beside the sentence, never inside it.

  This is the meta-test the row asks for. It reads the sentence writers'
  source, because a refusal the suite never triggers still reaches an agent
  the day it fires: no string the merge contexts or the merge's API modules
  build holds an identifier, however the string is put together. What the
  security merge's guards say of planted identifiers is run in
  `security_merge_test.exs`.
  """
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceValues

  @writers [
    "lib/portfolixir/lifecycle.ex",
    "lib/portfolixir/lifecycle/**/*.ex",
    "lib/portfolixir_web/controllers/api/v1/merge*.ex"
  ]

  # A variable, a field, a key or a function named after an identifier: the
  # word stands alone in the name (`old_isin`, not `raising`).
  @identifier ~r/(?:\A|_)(?:isin|wkn|ticker)s?\d*(?:_|\z)/

  # What puts a text together from what it is handed.
  @joins [
    {[:Enum], :join},
    {[:Enum], :map_join},
    {[:Enum], :intersperse},
    {[:IO], :chardata_to_string},
    {[:IO], :iodata_to_binary},
    {[:List], :to_string},
    {[:String], :replace},
    {:erlang, :iolist_to_binary},
    {:io_lib, :format}
  ]
  @translations ~w(gettext dgettext pgettext dpgettext ngettext dngettext pngettext dpngettext)a

  # How many there are, or whether there is one, is no identifier.
  @counted ~w(length count size map_size present?)a
  # What orders a list or picks from it is not shown with it.
  @picked ~w(sort_by uniq_by filter reject find)a

  # User story (security review 2026-10-12, H11):
  # As the maintainer keeping stored text out of the app's own sentences,
  # I want the build to refuse a merge sentence that holds an identifier,
  # so that a refusal no test triggers still names an identity by its kind.
  #
  # Acceptance criteria:
  # - The merge contexts and the merge's API modules exist where this test
  #   reads them.
  # - No string of them holds an ISIN, a WKN or a ticker: interpolated,
  #   concatenated or joined, from a field, a key, a variable or a function
  #   named after one, or from a variable or a function that comes to one.
  test "no merge guard or merge refusal writes a stored identifier into a string" do
    files = @writers |> Enum.flat_map(&Path.wildcard/1) |> Enum.sort()

    for writer <- ~w(lib/portfolixir/lifecycle.ex lib/portfolixir/lifecycle/security_merge.ex
                     lib/portfolixir_web/controllers/api/v1/merge_controller.ex
                     lib/portfolixir_web/controllers/api/v1/merged_away.ex),
        do: assert(writer in files)

    offenders =
      for path <- files, found <- identifiers(LibSource.read!(path)), do: "#{path}:#{found}"

    assert offenders == [],
           "a merge sentence holds a stored identifier; name it by its kind and " <>
             "carry the value as a data field:\n" <> Enum.join(offenders, "\n")
  end

  @refused [
    ~S|"security ##{source.id} (ISIN #{source.isin})"|,
    ~S|"(former ISIN #{old_isin}) is retired"|,
    ~S|"the ISIN " <> source.isin <> " is retired"|,
    ~S|"the WKN " <> Map.get(source, :wkn)|,
    ~S|"the ticker " <> source["ticker_symbol"]|,
    ~S|Enum.join(["the ISIN", source.isin, "is retired"], " ")|,
    ~S{["the ISIN ", source.isin] |> IO.iodata_to_binary()},
    ~S|Enum.map_join(rows, ", ", & &1.former_isin)|,
    ~S|"the ISINs #{Enum.join(isins, ", ")}"|,
    ~S|gettext("the ISIN %{value}", value: source.isin)|,
    ~S|"the ISIN #{String.upcase(source.isin)}"|,
    ~S|"the ISIN #{Map.get(row, "isin")}"|,
    ~S|"the ISIN #{old}"|,
    ~S|"the ISIN #{stored(source)}"|,
    ~S|"the ISIN #{if source.isin, do: source.isin, else: "none"}"|,
    ~S|"the security #{inspect(source)} is retired"|
  ]

  @written [
    ~S|"security ##{source.id}'s stored ISIN fails its check digit"|,
    ~S|"both carry #{kind(source)}"|,
    ~S|"#{length(isins)} ISINs, #{if source.isin, do: "one", else: "none"} on the source"|,
    ~S|"securities #{Enum.map_join(Enum.sort_by(rows, & &1.isin), ", ", & &1.id)}"|,
    ~S|"raising the rising price #{raising}"|,
    ~S|"a merge takes a security, got #{inspect(source.__struct__)}"|,
    ~S|%{detail: "its ISIN", source_isin: source.isin}|
  ]

  test "each way of writing an identifier into a string is refused, and nothing else" do
    for sentence <- @refused,
        do: assert(identifiers(module(sentence)) != [], "not refused: #{sentence}")

    for sentence <- @written,
        do: assert(identifiers(module(sentence)) == [], "refused: #{sentence}")
  end

  defp module(sentence) do
    """
    defmodule Portfolixir.Lifecycle.SyntheticMerge do
      def guard(source, row, rows, isins, old_isin, raising) do
        old = source.isin
        #{sentence}
      end

      defp stored(%{isin: isin}), do: isin
      defp kind(%{isin: nil}), do: "a WKN"
      defp kind(_source), do: "an ISIN"
    end
    """
  end

  # Every string built from an identifier in `source`: its line, and the names
  # that say so.
  defp identifiers(source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)

    for {_name, _head, body} = function <- LibSource.defs(tree),
        {line, operand} <- operands(body),
        names = named([operand | reached(operand, function, tree)]),
        names != [],
        uniq: true,
        do: "#{line}: #{Enum.join(names, ", ")}"
  end

  # What a variable or a function of the module's own can come to.
  defp reached({name, _, _} = operand, function, tree) when is_atom(name),
    do: operand |> SourceValues.of(function, tree) |> Enum.map(&elem(&1, 0))

  defp reached(_operand, _function, _tree), do: []

  # Each expression a string of `body` is built from, with the line.
  defp operands(body) do
    {_body, operands} =
      Macro.prewalk(body, [], fn node, found ->
        {node, Enum.map(parts(node), &{line(node), &1}) ++ found}
      end)

    Enum.reverse(operands)
  end

  defp parts({:<<>>, _, parts}) do
    for part <- parts, not is_binary(part) do
      case part do
        {:"::", _, [{{:., _, [Kernel, :to_string]}, _, [value]}, _type]} -> value
        {:"::", _, [value, _type]} -> value
        value -> value
      end
    end
  end

  defp parts({:<>, _, parts}), do: parts

  defp parts({{:., _, [{:__aliases__, _, module}, name]}, _, arguments})
       when {module, name} in @joins or module == [:Gettext],
       do: arguments

  defp parts({{:., _, [module, name]}, _, arguments}) when {module, name} in @joins, do: arguments

  defp parts({name, _, arguments}) when name in @translations and is_list(arguments),
    do: arguments

  defp parts(_node), do: []

  # The identifiers `expressions` name, a condition, a pattern and a count left
  # out.
  defp named(expressions) do
    {_tree, names} =
      Macro.prewalk(expressions, [], fn node, names ->
        node = shown(node)
        {node, names ++ names(node)}
      end)

    Enum.uniq(names)
  end

  defp shown({kind, _, [_condition, [{:do, _} | _] = branches]})
       when kind in [:if, :unless, :case],
       do: branches

  defp shown({:->, _, [_pattern, body]}), do: shown(body)
  defp shown({{:., _, [_module, name]}, _, _arguments}) when name in @counted, do: nil
  defp shown({name, _, arguments}) when name in @counted and is_list(arguments), do: nil
  defp shown({{:., _, [_module, name]}, _, [list, _by | _]}) when name in @picked, do: list
  # The name of a struct's module.
  defp shown({:inspect, _, [{{:., _, [_term, :__struct__]}, _, _}]}), do: nil
  defp shown(node), do: node

  # A record printed whole shows every identifier it holds.
  defp names({:inspect, _, arguments}) when is_list(arguments), do: ["inspect"]
  # A key of a map read as JSON.
  defp names({{:., _, _function}, _, arguments}), do: Enum.filter(arguments, &identifier?/1)
  defp names({name, _, _}) when is_atom(name), do: names(name)
  defp names(name) when is_atom(name), do: Enum.filter([Atom.to_string(name)], &identifier?/1)
  defp names(_node), do: []

  defp identifier?(name), do: is_binary(name) and name =~ @identifier and name =~ ~r/\A\w+\z/

  defp line({_form, meta, _args}), do: meta[:line]
end
