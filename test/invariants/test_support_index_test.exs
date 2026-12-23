defmodule Portfolixir.Invariants.TestSupportIndexTest do
  use ExUnit.Case, async: true

  @index "test/support/README.md"

  # User story:
  # As the author of a test, human or agent,
  # I want test/support/README.md to name every helper the tests share,
  # so that I use the one there is instead of writing the next copy.
  #
  # Acceptance criteria:
  # - The module of every file under test/support stands in the table.
  # - Every function the table names is one its module has.
  test "the table names every module of test/support, and only functions that exist" do
    rows = rows()
    listed = Enum.flat_map(rows, fn {_functions, modules} -> modules end)

    unlisted =
      for path <- Path.wildcard("test/support/**/*.ex"),
          module = module_of(path),
          module not in listed,
          do: "#{path}: #{module}"

    assert unlisted == [], "not in #{@index}:\n" <> Enum.join(unlisted, "\n")

    unknown =
      for {functions, [_ | _] = modules} <- rows,
          function <- functions,
          not Enum.any?(modules, &(function in functions_of(&1))),
          do: "#{function} of #{Enum.join(modules, ", ")}"

    assert unknown == [], "#{@index} names what is not there:\n" <> Enum.join(unknown, "\n")
  end

  # Each line of the table as {["name/arity"], ["Module"]}.
  defp rows do
    for "| " <> row <- @index |> File.read!() |> String.split("\n"),
        [helpers, modules | _what] = String.split(row, " | ") do
      {functions_in(helpers), modules_in(modules)}
    end
  end

  defp functions_in(cell) do
    for [name, arities] <- Regex.scan(~r{`(\w+[!?]?)/([\d,]+)`}, cell, capture: :all_but_first),
        arity <- String.split(arities, ","),
        do: "#{name}/#{arity}"
  end

  defp modules_in(cell),
    do: ~r/`(Portfolixir[\w.]*)`/ |> Regex.scan(cell, capture: :all_but_first) |> List.flatten()

  defp functions_of(module) do
    for {name, arity} <- Module.concat([module]).__info__(:functions), do: "#{name}/#{arity}"
  end

  defp module_of(path) do
    [_, module] = Regex.run(~r/^defmodule ([\w.]+) do$/m, File.read!(path))
    module
  end
end
