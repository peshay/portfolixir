defmodule Portfolixir.Invariants.FloatIslandTest do
  @moduledoc """
  AR-3 (`_bmad-output/planning-artifacts/epics.md`): Decimal discipline
  admits a contained float island for the operations `Decimal` does not
  have, **only for those, each one named**, each encoded as an explicit,
  tested exception and not a loophole. Widening the list needs an ADR.

  This gate makes the list mechanical: every `:math` call (and `Float.pow/2`
  and the power operator `**`) in the domain (`lib/portfolixir/**`) must be
  registered below with the record that named it, and every registered
  operation must still be there. `:math` reached any other way (an alias, an
  import, `apply/3`, a variable) is found as the atom and can never be
  registered: a float operation is called by its name.
  A new float operation, or an existing one copied into another module,
  fails the build until a record names it.

  What `Decimal` does have needs no float at all, so the functions a float
  comes into being in are listed too: a product or a sum taken in floats, in
  the valuation as in any other module, fails the build although it names no
  operation of the list.

  The web layer (`lib/portfolixir_web/**`) is outside the scan: it draws
  (chart geometry, axis ticks, a contrast ratio) and computes no figure that
  a payload serves; every figure it shows comes from a domain read.
  """
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  @sources Path.wildcard("lib/portfolixir/**/*.ex")

  # {file, function/arity} => the record that named it. AR-3 counts four
  # operations; `:math.pow/2` is one operation used in three places.
  @registered %{
    # AR-3's original exception: the IRR solver's Newton step.
    {"lib/portfolixir/portfolios/performance/irr.ex", "pow/2"} => "AR-3; ADR-0047 §4",
    # The daily compounding factor of a fixed-rate benchmark.
    {"lib/portfolixir/portfolios/performance/benchmark.ex", "pow/2"} => "ADR-0046; ADR-0047 §4",
    # The standard deviation and the correlation (FR-39, FR-40).
    {"lib/portfolixir/engines/statistics.ex", "sqrt/1"} => "ADR-0047 §4",
    # The analog band's price side: the logarithm of a cycle's factor and
    # the one step back (FR-58).
    {"lib/portfolixir/engines/cycles.ex", "log/1"} => "ADR-0060 §4",
    {"lib/portfolixir/engines/cycles.ex", "pow/2"} => "ADR-0060 §4"
  }

  # The functions in which a float comes into being or turns into a Decimal,
  # by file, with what they are there for. `:module` stands for a value
  # outside a function, such as an attribute.
  @float_functions %{
    "lib/portfolixir/portfolios/performance/irr.ex" =>
      {"the solver runs on floats from the scaled flows to the rounded root (AR-3; ADR-0034)",
       ~w(module annual_root span_root only_rate? rate_over newton npv_derivative numeric_flows
          npv bracketed? bisect finalize)a},
    "lib/portfolixir/portfolios/performance/benchmark.ex" =>
      {"a yearly rate's daily factor (ADR-0046)", [:daily_rate_factor]},
    "lib/portfolixir/engines/statistics.ex" =>
      {"the square root's way in and out (ADR-0047 §4)", [:square_root]},
    "lib/portfolixir/engines/cycles.ex" =>
      {"the logarithm's and the power's way in and out (ADR-0060 §4)", [:log_step, :float_of]},
    "lib/portfolixir/catalog/market_data_bounds.ex" =>
      {"a number a provider's JSON gave as a float, read once as a Decimal (ADR-0003)",
       [:to_decimal]}
  }

  # User story (AR-3, amended 2026-11-12 by ADR-0060 §4; Sprint 29 H5):
  # As the maintainer holding Decimal discipline,
  # I want every float operation in the domain registered with the record
  # that named it,
  # so that the island widens only by a decision, never by a call nobody
  # reviewed.
  #
  # Acceptance criteria:
  # - The `:math` and `Float.pow/2` calls under `lib/portfolixir/` are exactly
  #   the registered ones: none unregistered, none registered and gone.
  # - `:math.log/1` is registered, for the analog band only (ADR-0060 §4),
  #   as AR-3's fourth operation beside `:math.pow/2` and `:math.sqrt/1`.
  # - The functions in which a float comes into being, or a Decimal is made of
  #   one, are exactly the listed ones: the island's own and the one that reads
  #   a provider's number.
  test "the domain's float operations are exactly AR-3's registered ones" do
    found =
      for path <- @sources,
          operation <- float_operations(LibSource.read!(path)),
          uniq: true,
          do: {path, operation}

    unregistered = Enum.reject(found, &Map.has_key?(@registered, &1))
    gone = @registered |> Map.keys() |> Enum.reject(&(&1 in found))

    assert unregistered == [],
           "AR-3: a float operation outside the registered island; widening it needs " <>
             "an ADR and an entry here: #{inspect(unregistered)}"

    assert gone == [],
           "AR-3: a registered float operation is no longer in its module; take it off " <>
             "the list: #{inspect(gone)}"

    operations = found |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.sort()
    assert operations == ["log/1", "pow/2", "sqrt/1"]
  end

  test "floats come into being in the listed functions of the domain and in no other" do
    found =
      for path <- @sources, name <- float_functions(LibSource.read!(path)), do: {path, name}

    listed = for {path, {_reason, names}} <- @float_functions, name <- names, do: {path, name}

    assert found -- listed == [],
           "AR-3: a function works with floats; compute with Decimal, which has the operation"

    assert listed -- found == [], "a listed function works with no float any more"
  end

  # The attack. `:math` reached any other way than a direct call, a pipe or a
  # capture is found as the atom itself, which no record registers. The power
  # operator answers a float for a float or a negative exponent, so it needs a
  # record as `:math.pow/2` does. A call counts once, not again as its atom.
  test "each way to a float operation is found once, and prose is none" do
    for {body, expected} <- [
          {"def f(x), do: :math.exp(x)", ["exp/1"]},
          {"def f(x), do: x |> :math.log10()", ["log10/1"]},
          {"def f, do: &:math.tanh/1", ["tanh/1"]},
          {"def f(x), do: Float.pow(x, 2.0)", ["Float.pow/2"]},
          {"def f(x), do: x |> Decimal.to_float() |> Float.pow(1 / 365)", ["Float.pow/2"]},
          {"def f(list), do: Enum.map(list, &Float.pow(&1, 2))", ["Float.pow/2"]},
          {"def f(list), do: Enum.reduce(list, &Float.pow/2)", ["Float.pow/2"]},
          {"alias :math, as: M\n  def f(x), do: M.log(x)", ["the atom :math"]},
          {"import :math, only: [log: 1]\n  def f(x), do: log(x)", ["the atom :math"]},
          {"def f(x), do: apply(:math, :log, [x])", ["the atom :math"]},
          {"def f(x) do\n    m = :math\n    m.log(x)\n  end", ["the atom :math"]},
          {"def f(x), do: x ** 0.5", ["**/2"]},
          {"def f(x), do: Kernel.**(x, 0.5)", ["**/2"]},
          {"def f, do: &**/2", ["**/2"]},
          {"# :math.exp(1.0) in a comment\n  def f, do: \":math.cos(1.0)\"", []}
        ] do
      source = "defmodule Attack do\n  #{body}\nend\n"
      assert float_operations(source) == expected, body
    end
  end

  # A figure taken in floats, in each way a float comes into being: a
  # conversion, called, piped, captured, imported or handed on; `Float`; `/`; a
  # float written out. A capture's arity, prose and a guard make none.
  test "a function that works with floats is found by each way to one, and Decimal by none" do
    for {body, expected} <- [
          {"def value(q, p), do: Decimal.from_float(Decimal.to_float(q) * Decimal.to_float(p))",
           [:value]},
          {"defp cents(a), do: a |> Decimal.to_float() |> Kernel.*(100) |> round()", [:cents]},
          {"def f(list), do: Enum.map(list, &Decimal.to_float/1)", [:f]},
          {"import Decimal\n  def f(x), do: to_float(x)", [:f]},
          {"def f(x), do: apply(Decimal, :to_float, [x])", [:f]},
          {"def f(x), do: String.to_float(x)", [:f]},
          {"def f(x), do: :erlang.float(x)", [:f]},
          {"def f(x), do: Float.round(x, 2)", [:f]},
          {"def f(x), do: elem(Float.parse(x), 0)", [:f]},
          {"def share(part, whole), do: part / whole", [:share]},
          {"def f(list), do: Enum.map(list, &(&1 / 2))", [:f]},
          {"def f(x), do: x * 1.19", [:f]},
          {"@rate 0.25\n  def f(x), do: g(x, @rate)", [:module]},
          {"def f(q, p), do: Decimal.mult(q, p)", []},
          {"def f(list), do: Enum.map(list, &Decimal.abs/1)", []},
          {"def f(x) when is_float(x), do: :error", []},
          {"# 0.5, a / b\n  def f, do: \"to_float 0.5\"", []}
        ] do
      source = "defmodule Attack do\n  #{body}\nend\n"
      assert float_functions(source) == expected, body
    end
  end

  # Every `:math.fun(args)`, `&:math.fun/n`, `Float.pow/2` and the power
  # operator, however written, as "fun/arity"; and the atom `:math` anywhere
  # else (an alias, an import, `apply/3`, a variable), as "the atom :math". A
  # pipe is read as the call it stands for. A counted call is replaced by its
  # arguments, so its own `:math` is not seen again and only the arguments are
  # walked; a capture by an atom.
  defp float_operations(source) do
    {_ast, found} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk(&LibSource.unpipe/1)
      |> Macro.prewalk([], fn
        {:&, _, [{:/, _, [{called, _, _args}, arity]}]} = node, acc when is_integer(arity) ->
          case operation(called, arity) do
            nil -> {node, acc}
            operation -> {:captured, [operation | acc]}
          end

        {called, _, args} = node, acc when is_list(args) ->
          case operation(called, length(args)) do
            nil -> {node, acc}
            operation -> {args, [operation | acc]}
          end

        :math, acc ->
          {:math, ["the atom :math" | acc]}

        node, acc ->
          {node, acc}
      end)

    found
  end

  # The float operation a call or a capture names, or nil.
  defp operation({:., _, [:math, fun]}, arity), do: "#{fun}/#{arity}"
  defp operation({:., _, [{:__aliases__, _, [:Float]}, :pow]}, 2), do: "Float.pow/2"
  defp operation({:., _, [{:__aliases__, _, [:Kernel]}, :**]}, 2), do: "**/2"
  defp operation(:**, 2), do: "**/2"
  defp operation(_called, _arity), do: nil

  @float_makers ~w(to_float from_float float binary_to_float list_to_float)a
  @conversions ~w(to_float from_float)a

  # The functions of a source a float comes into being in, `:module` for a value
  # outside them.
  defp float_functions(source) do
    tree = LibSource.parse!(source)

    outside =
      Macro.prewalk(tree, fn
        {kind, _, [_head, _body]} when kind in [:def, :defp] -> :function
        node -> node
      end)

    for {name, _head, body} <- [{:module, nil, outside} | LibSource.defs(tree)],
        body |> Macro.prewalk(&without_arity/1) |> LibSource.found?(&makes_a_float?/1),
        uniq: true,
        do: name
  end

  # `&name/1` names a function; its `/` divides nothing.
  defp without_arity({:&, _, [{:/, _, [{_name, _, none} = named, arity]}]})
       when is_integer(arity) and (is_atom(none) or none == []),
       do: named

  defp without_arity(node), do: node

  defp makes_a_float?({:/, _, [_, _]}), do: true
  defp makes_a_float?({:__aliases__, _, path}), do: List.last(path) == :Float
  defp makes_a_float?({name, _, args}) when is_list(args), do: name in @conversions
  defp makes_a_float?(node), do: is_float(node) or node in @float_makers
end
