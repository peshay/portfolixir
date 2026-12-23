defmodule Portfolixir.Invariants.DecimalInputTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # User story (#869, numeric half; DESIGN.md → Numeric inputs; board
  # ux-design-2026-09-24/05-numeric-inputs, "Die Regel dahinter"):
  # As a maintainer adding a figure to a form,
  # I want the one decimal-input rule to be the only one the web layer has,
  # so that the next form cannot bring back a fifth way of reading a comma or
  # a field left-aligned in proportional digits.
  #
  # Acceptance criteria:
  # - Every text input with `inputmode="decimal"` in a template carries
  #   `class="num"`. Browser number inputs (`type="number"`) are outside the
  #   rule: their value carries a point whatever the page's language.
  # - No web module other than `PortfolixirWeb.DecimalInput` turns a comma
  #   into a point by hand: by a replacement, by a split and a join, or one
  #   character at a time. *Why:* "1,250" typed on an English page is refused as
  #   ambiguous there, and would be read as 1.25 here.

  @web "lib/portfolixir_web/**/*.ex"

  test "every decimal text input carries class num" do
    inputs =
      for path <- Path.wildcard(@web),
          [tag] <- Regex.scan(~r/<input\b[^>]*?\/?>/s, File.read!(path)),
          tag =~ ~s(inputmode="decimal"),
          not (tag =~ ~s(type="number")),
          do: {path, tag}

    assert length(inputs) >= 12, "expected the twelve decimal text inputs of board 05"

    missing =
      for {path, tag} <- inputs,
          not Regex.match?(~r/class="(?:[^"]*\s)?num(?:\s[^"]*)?"/, tag),
          do: "#{path}: #{String.replace(tag, ~r/\s+/, " ")}"

    assert missing == [], "decimal inputs without class num:\n" <> Enum.join(missing, "\n")
  end

  test "only the shared helper reads a decimal comma" do
    offenders =
      for path <- Path.wildcard(@web),
          name <- comma_readers(LibSource.read!(path)),
          do: {path, name}

    assert offenders == [{"lib/portfolixir_web/decimal_input.ex", :read_plain}]
  end

  test "a comma turned into a point is found in each form, other commas and points are not" do
    for {body, found} <- [
          {~S'String.replace(amount, ",", ".")', true},
          {~S'amount |> String.trim() |> String.replace(",", ".")', true},
          {~S'String.replace(String.trim(amount), ",", ".")', true},
          {~S'String.replace(params["amount"] || "", [",", ";"], ".")', true},
          {~S'String.replace(amount, ~r/\s*,\s*/, ".")', true},
          {~S'String.replace(amount, @comma, @point)', true},
          {~S'String.replace(amount, ",", fn _ -> "." end)', true},
          {~S'Regex.replace(~r/,(\d+)$/, amount, ".\\1")', true},
          {~S':binary.replace(amount, ",", ".", [:global])', true},
          {~S'amount |> String.split(",") |> Enum.join(".")', true},
          {~S'with [whole, part] <- String.split(amount, ","), do: whole <> "." <> part', true},
          {~S'amount |> String.graphemes() |> Enum.map_join(fn "," -> "."; c -> c end)', true},
          {~S'for <<c <- amount>>, into: "", do: <<(case c do ?, -> ?.; c -> c end)>>', true},
          {~S'String.replace(amount, ".", ",")', false},
          {~S'String.replace(amount, ",", "")', false},
          {~S'String.replace(name, ~r/\.{2,3}/, ".")', false},
          {~S'value |> String.split(",") |> Enum.map(&String.trim/1)', false},
          {~S'hosts |> String.split(",") |> Enum.map(&String.split(&1, "."))', false},
          {~S'DecimalInput.parse(amount)', false}
        ] do
      source = """
      defmodule Attack do
        @comma ","
        @point "."
        def read(amount) do
          #{body}
        end
      end
      """

      assert comma_readers(source) == if(found, do: [:read], else: []), body
    end
  end

  # The functions of a source that take a comma out of a text and put a point
  # in: a replacement of the one by the other; a split at the comma with a point
  # joined in; a clause that answers the one with the other.
  defp comma_readers(source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)
    attributes = LibSource.attributes(tree)

    for {name, _head, body} <- LibSource.defs(tree),
        body = Macro.prewalk(body, &written_out(&1, attributes)),
        LibSource.found?(body, &replaces?/1) or splits_and_joins?(body) or
          LibSource.found?(body, &chooses?/1),
        uniq: true,
        do: name
  end

  defp written_out({:@, _, [{name, _, context}]} = attribute, attributes) when is_atom(context),
    do: Map.get(attributes, name, attribute)

  defp written_out(node, _attributes), do: node

  defp replaces?({{:., _, [_module, :replace]}, _, args}) do
    case Enum.drop_while(args, &(not comma?(&1))) do
      [_comma | written] -> point?(written)
      [] -> false
    end
  end

  defp replaces?(_node), do: false

  defp splits_and_joins?(body),
    do: LibSource.found?(body, &splits_at_a_comma?/1) and LibSource.found?(body, &joins?/1)

  defp splits_at_a_comma?({{:., _, [_module, :split]}, _, args}), do: Enum.any?(args, &comma?/1)
  defp splits_at_a_comma?(_node), do: false

  defp joins?({:<>, _, [left, right]}), do: "." in [left, right] or joins?(right)

  defp joins?({{:., _, [_module, name]}, _, args}) when name in [:join, :map_join],
    do: "." in args

  defp joins?(_node), do: false

  defp chooses?({:->, _, [[from], to]}), do: from in [",", ?,] and to in [".", ?.]
  defp chooses?(_node), do: false

  # The pattern of a split or a replacement: a text, a regex (its counts
  # `{2,3}` apart), or several.
  defp comma?(text) when is_binary(text), do: text =~ ","
  defp comma?(patterns) when is_list(patterns), do: Enum.any?(patterns, &comma?/1)

  defp comma?({:sigil_r, _, [{:<<>>, _, parts}, _modifiers]}),
    do: Enum.any?(parts, &(is_binary(&1) and String.replace(&1, ~r/\{\d*,\d*\}/, "") =~ ","))

  defp comma?(_pattern), do: false

  defp point?(replacement),
    do: LibSource.found?(replacement, &(is_binary(&1) and String.starts_with?(&1, ".")))
end
