defmodule Portfolixir.Invariants.CostFoldKindCoverageTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.LibSource

  # User story (ADR-0028 §3):
  # As a maintainer extending the ledger with a new booking kind,
  # I want a meta-test that fails when the moving-average cost fold does not
  # name the kind explicitly,
  # so that the fold's former silent catch-all can never absorb a kind with
  # cost semantics (the AR-7 loud-failure gate only covers folds dispatching
  # through Projection.effects/1 — the cost fold does not, so this test is
  # its gate).
  #
  # Acceptance criteria:
  # - Every apply_cost_effect clause narrows the transaction kind: a literal
  #   `%{type: "..."}` pattern, or a `type in [...]` / `type in @attr` guard.
  # - No clause is a catch-all over kinds.
  # - The union of narrowed kinds equals Transaction.kinds/0 exactly: each
  #   kind is either explicitly handled or explicitly listed as cost-neutral.

  @ledger_source "lib/portfolixir/ledger.ex"

  test "apply_cost_effect names every transaction kind explicitly, with no catch-all" do
    tree = @ledger_source |> LibSource.read!() |> LibSource.parse!()

    attributes =
      for {name, value} <- LibSource.attributes(tree),
          strings?(value),
          into: %{},
          do: {name, value}

    clauses = for {:apply_cost_effect, head, _body} <- LibSource.defs(tree), do: first_arg(head)

    assert clauses != [],
           "Could not find any apply_cost_effect clause in #{@ledger_source}"

    {covered, offenders} =
      Enum.reduce(clauses, {[], []}, fn {arg, guard}, {covered, offenders} ->
        case narrowed_kinds(arg, guard, attributes) do
          {:ok, kinds} -> {kinds ++ covered, offenders}
          :catch_all -> {covered, [Macro.to_string(arg) | offenders]}
        end
      end)

    assert offenders == [],
           "apply_cost_effect must not have a catch-all over kinds (ADR-0028 §3); " <>
             "every kind is explicitly handled or explicitly cost-neutral. " <>
             "Offending argument patterns: #{inspect(offenders)}"

    assert Enum.sort(Enum.uniq(covered)) == Enum.sort(Transaction.kinds()),
           "apply_cost_effect kind coverage must equal Transaction.kinds/0. " <>
             "Missing: #{inspect(Transaction.kinds() -- covered)}, " <>
             "unknown: #{inspect(Enum.uniq(covered) -- Transaction.kinds())}"
  end

  # The kinds that take shares out of a depot and earn nothing, each with its
  # reason. `position_costs/1` answers 0 for a kind it does not know as a sale,
  # so one that sells and is not known there fails here.
  @no_sale %{
    "outbound_delivery" => "the shares leave without a price anybody paid for them",
    "security_transfer" => "the shares go to another depot and take their cost along"
  }

  # User story (R-005, #1511; ADR-0028 §3):
  # As the operator reading what a position's sales have earned,
  # I want every kind of booking that takes shares out of a depot to realize
  # its price less their cost, or to be named as one that sells nothing,
  # so that a new kind of sale cannot stand in the figure as a zero.
  test "a kind that takes shares out realizes their result, or is named as no sale" do
    taken_out =
      for kind <- Transaction.kinds(),
          %{quantity: held, realized_result: realized} = figures_after(kind),
          Decimal.lt?(held, 10),
          do: {kind, realized && Decimal.to_string(realized)}

    assert {"sell", "300"} in taken_out

    assert_registry(
      for({kind, realized} <- taken_out, realized != "300", do: kind),
      @no_sale,
      "kinds that take shares out and realize nothing"
    )
  end

  # User story (ADR-0011):
  # As the operator whose balances and positions fold every booking's effect,
  # I want a kind of booking the projection was not taught to stop it, whatever
  # the booking holds,
  # so that a kind added later is never booked with a sign somebody guessed.
  test "the projection takes no kind it was not taught, whatever the booking holds" do
    untaught = "share_split"
    refute untaught in Transaction.kinds()

    for booking <- [%Transaction{type: untaught}, booking(untaught, ~D[2024-02-10], "130")] do
      assert_raise FunctionClauseError, fn -> Projection.effects(booking) end
    end
  end

  # The figures of ten shares bought at 100, after a booking of `kind` over ten
  # shares at 130.
  defp figures_after(kind) do
    bought = booking("buy", ~D[2024-01-10], "100")

    [bought, booking(kind, ~D[2024-02-10], "130")]
    |> Ledger.position_costs()
    |> Map.fetch!({bought.securities_account_id, bought.security_id})
  end

  # A booking with every field a kind can ask for.
  defp booking(kind, date, price) do
    %Transaction{
      id: Date.to_gregorian_days(date),
      type: kind,
      date: date,
      portfolio_id: 1,
      securities_account_id: 1,
      counter_securities_account_id: 2,
      cash_account_id: 1,
      counter_cash_account_id: 2,
      security_id: 1,
      security: %Security{currency_code: "EUR"},
      currency_code: "EUR",
      quantity: Decimal.new(10),
      price: Decimal.new(price),
      gross_amount: Decimal.mult(10, price),
      split_ratio_numerator: 2,
      split_ratio_denominator: 1
    }
  end

  # `{first argument, guard or nil}` of a clause's head.
  defp first_arg({:when, _meta, [head, guard]}), do: {head |> first_arg() |> elem(0), guard}
  defp first_arg({_name, _meta, [argument | _rest]}), do: {argument, nil}

  defp strings?(value), do: is_list(value) and Enum.all?(value, &is_binary/1)

  # The kinds a clause narrows to: a literal `%{type: "..."}` pattern, or a
  # `%{type: var}` pattern whose guard constrains `var in <literal list or
  # string-list attribute>`. Anything else is a catch-all over kinds.
  defp narrowed_kinds(arg, guard, attributes) do
    case type_pattern(arg) do
      kind when is_binary(kind) -> {:ok, [kind]}
      {:var, name} -> guard_kinds(name, guard, attributes)
      :none -> :catch_all
    end
  end

  # Unwrap `pattern = var` / `var = pattern` and read the `:type` key.
  defp type_pattern({:=, _meta, [left, right]}) do
    case type_pattern(left) do
      :none -> type_pattern(right)
      found -> found
    end
  end

  defp type_pattern({:%{}, _meta, pairs}) when is_list(pairs) do
    case List.keyfind(pairs, :type, 0) do
      {:type, value} when is_binary(value) -> value
      {:type, {name, _meta, context}} when is_atom(name) and is_atom(context) -> {:var, name}
      _other -> :none
    end
  end

  defp type_pattern(_other), do: :none

  # Find `var in <list>` inside the guard and resolve the list.
  defp guard_kinds(_var, nil, _attributes), do: :catch_all

  defp guard_kinds(var, guard, attributes) do
    lists =
      for {:in, _meta, [{^var, _var_meta, context}, list]} when is_atom(context) <-
            LibSource.nodes(guard),
          do: list

    Enum.find_value(lists, :catch_all, fn
      list when is_list(list) ->
        if strings?(list), do: {:ok, list}, else: nil

      {:@, _meta, [{name, _name_meta, nil}]} ->
        case Map.fetch(attributes, name) do
          {:ok, kinds} -> {:ok, kinds}
          :error -> nil
        end

      _other ->
        nil
    end)
  end
end
