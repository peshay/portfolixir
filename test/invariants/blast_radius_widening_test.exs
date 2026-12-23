defmodule Portfolixir.Invariants.BlastRadiusWideningTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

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
  # - No catch-all, a guarded one included, returns `[]`: an empty list is a
  #   legitimate answer (nobody ever transacted this security), never a
  #   default, where it would mean "this write affects nothing".
  # - The check is AST-based, so a comment promising the same thing cannot pass
  #   for the guarantee.
  #
  # The exchange-rate resolver takes no argument, so it has no clause to fall
  # through: the three currency sets it reads are held by a portfolio of each
  # in `test/portfolixir/portfolios/performance_blast_radius_test.exs`, and the
  # foreign security's by any kind of booking in
  # `test/portfolixir/derived/blast_radius_test.exs`.

  # Every function in the module that resolves a radius from a record. The
  # per-security resolvers (#825) are held to the same rule: a security write
  # they cannot resolve widens to every security, never to none.
  @resolvers [
    :for_write,
    :for_quote,
    :transaction_radius,
    :securities_for_write,
    :securities_for_quote
  ]

  test "every radius resolver ends in a catch-all that widens to :all, and none answers []" do
    clauses =
      "lib/portfolixir/derived/blast_radius.ex"
      |> LibSource.read!()
      |> LibSource.parse!()
      |> LibSource.defs()
      |> Enum.group_by(&elem(&1, 0), fn {_name, head, body} ->
        {catch_all(head), Keyword.fetch!(body, :do)}
      end)

    for name <- @resolvers do
      group = Map.get(clauses, name, [])
      assert group != [], "expected #{name} to exist in BlastRadius — did it get renamed?"

      {last, answer} = List.last(group)

      assert last == :every_input,
             "the last clause of #{name} must be a catch-all, otherwise an unhandled write " <>
               "kind raises instead of widening"

      assert answer == :all,
             "the last clause of #{name} must return :all. A narrowing default is how " <>
               "targeted invalidation becomes a wrong number (ADR-0032 §3.3)."

      refute Enum.any?(group, fn {input, answer} -> input != :named and answer == [] end),
             "#{name} has a catch-all clause returning [] — see ADR-0032 §3.3"
    end
  end

  # What a clause's head takes: `:every_input` where each argument is an
  # underscored name, `:guarded` where a guard stands beside such arguments,
  # `:named` where an argument says what it is.
  defp catch_all({:when, _meta, [head | _guards]}),
    do: if(catch_all(head) == :named, do: :named, else: :guarded)

  defp catch_all({_name, _meta, args}),
    do: if(Enum.all?(args || [], &underscored?/1), do: :every_input, else: :named)

  defp underscored?({name, _meta, context}) when is_atom(name) and is_atom(context),
    do: name |> Atom.to_string() |> String.starts_with?("_")

  defp underscored?(_arg), do: false
end
