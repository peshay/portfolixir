defmodule Portfolixir.Invariants.BlastRadiusWideningTest do
  use ExUnit.Case, async: true

  # User story (2026-07-29, ADR-0032 §3.3; carried forward by ADR-0039):
  # As a maintainer who accepted targeted cache invalidation,
  # I want a mechanical gate that fails if the blast-radius resolver ever gains
  # a default clause that answers NARROWLY,
  # so that a write kind nobody wired up degrades to "recompute everything" and
  # never to "recompute nothing".
  #
  # Acceptance criteria:
  # - Every clause group that resolves a radius ends in a catch-all returning
  #   `:all`.
  # - The check is AST-based, so a comment promising the same thing cannot pass
  #   for the guarantee.
  #
  # This mirrors the meta-test that keeps `Ledger.Projection.effects/1` free of
  # a defensive fallback — same technique, opposite direction: there the danger
  # is a fallback that swallows, here it is a fallback that narrows.

  @source File.read!("lib/portfolixir/derived/blast_radius.ex")

  # Every function in the module that resolves a radius from a record. The
  # arity-0 exchange-rate resolver has no clause to fall through and is read
  # by its own test below. The per-security resolvers (#825) are held to the same rule: a security
  # write they cannot resolve widens to every security, never to none.
  @resolvers [
    :for_write,
    :for_quote,
    :transaction_radius,
    :securities_for_write,
    :securities_for_quote
  ]

  test "every radius resolver ends in a catch-all that widens to :all" do
    clauses = clauses_by_name(@source)

    for name <- @resolvers do
      group = Map.get(clauses, name, [])

      assert group != [], "expected #{name} to exist in BlastRadius — did it get renamed?"

      {args, body} = List.last(group)

      assert Enum.all?(args, &wildcard?/1),
             "the last clause of #{name}/#{length(args)} must be a catch-all, " <>
               "otherwise an unhandled write kind raises instead of widening"

      assert body == :all,
             "the last clause of #{name}/#{length(args)} must return :all. " <>
               "A narrowing default is how targeted invalidation becomes a wrong number " <>
               "(ADR-0032 §3.3)."
    end
  end

  test "no resolver clause returns an empty list as a default" do
    # `[]` is a legitimate ANSWER (nobody ever transacted this security), but
    # never a default: it would mean "this write affects nothing", which is the
    # exact failure the widening rule exists to prevent.
    clauses = clauses_by_name(@source)

    for name <- @resolvers, {args, body} <- Map.get(clauses, name, []) do
      refute Enum.all?(args, &wildcard?/1) and body == [],
             "#{name} has a catch-all clause returning [] — see ADR-0032 §3.3"
    end
  end

  # The arity-0 resolver (ADR-0039, amendment of 2026-12-03; R-008, #1514).
  # An exchange-rate write carries no record, so it cannot fall through to a
  # catch-all; its widening rule is that it reads every currency set the walk
  # converts in (`Performance.init_fx/4`): a cash account's currency, an
  # ever-transacted security's currency, and a booking's own currency. A set
  # the resolver does not read is a portfolio whose walk a rate moves and
  # whose stored answer is served fresh all the same.
  @exchange_rate_sets [
    :foreign_account_portfolios,
    :foreign_security_portfolios,
    :foreign_booking_portfolios
  ]

  test "the exchange-rate resolver reads every currency set the walk converts in" do
    clauses = clauses_by_name(@source)

    assert [{[], body}] = Map.get(clauses, :for_exchange_rate, []),
           "expected for_exchange_rate/0 to exist in BlastRadius, with one clause"

    called = local_calls(body)

    for set <- @exchange_rate_sets do
      assert set in called,
             "for_exchange_rate/0 must read #{set}: the walk converts in that currency, " <>
               "so a rate write that leaves it out serves a stale walk as fresh " <>
               "(ADR-0039, amendment of 2026-12-03)"

      assert [{[], set_body}] = Map.get(clauses, set, []),
             "expected #{set}/0 to exist in BlastRadius, with one clause"

      assert compares_with_base?(set_body),
             "#{set}/0 must select portfolios whose base currency differs from a " <>
               "currency_code, otherwise it is not a currency set"
    end
  end

  defp local_calls(ast) do
    {_ast, names} =
      Macro.prewalk(ast, [], fn
        {name, _meta, []} = node, acc when is_atom(name) -> {node, [name | acc]}
        node, acc -> {node, acc}
      end)

    names
  end

  defp compares_with_base?(ast) do
    {_ast, found?} =
      Macro.prewalk(ast, false, fn
        {:!=, _meta, [left, right]} = node, acc ->
          {node,
           acc or Enum.sort([field(left), field(right)]) == [:base_currency_code, :currency_code]}

        node, acc ->
          {node, acc}
      end)

    found?
  end

  defp field({{:., _meta, [_source, name]}, _call_meta, []}) when is_atom(name), do: name
  defp field(_ast), do: nil

  defp clauses_by_name(source) do
    source
    |> Code.string_to_quoted!()
    |> collect_clauses()
    |> Enum.reverse()
    |> Enum.group_by(fn {name, _args, _body} -> name end, fn {_name, args, body} ->
      {args, body}
    end)
  end

  defp collect_clauses(ast) do
    {_ast, clauses} =
      Macro.prewalk(ast, [], fn
        {kind, _meta, [head, body]} = node, acc when kind in [:def, :defp] ->
          case clause(head, body) do
            nil -> {node, acc}
            entry -> {node, [entry | acc]}
          end

        node, acc ->
          {node, acc}
      end)

    clauses
  end

  # `def name(args) when guard, do: body` — unwrap the guard to reach the head.
  defp clause({:when, _meta, [head | _guards]}, body), do: clause(head, body)

  defp clause({name, _meta, args}, body) when is_atom(name) and is_list(args) do
    {name, args, body_value(body)}
  end

  # `def name do` — an arity-0 head carries no argument list.
  defp clause({name, _meta, context}, body) when is_atom(name) and is_atom(context) do
    {name, [], body_value(body)}
  end

  defp clause(_head, _body), do: nil

  defp body_value([{:do, value}]), do: value
  defp body_value(value), do: value

  defp wildcard?({name, _meta, context}) when is_atom(name) and is_atom(context) do
    name |> Atom.to_string() |> String.starts_with?("_")
  end

  defp wildcard?(_arg), do: false
end
