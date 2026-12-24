defmodule Portfolixir.Lifecycle.MergeFlowTest do
  # ADR-0050 §7 and §12 (#328; risk-tier: the merge record, ADR-0036): the
  # helpers every merge kind shares. `buckets_phrase/1` names buckets in a
  # refusal; `transaction/1` answers a lock cycle the merge lost; `each/2`
  # runs a merge's per-row writes and must stop at the first refusal, so
  # nothing is written after a row the merge could not write; `jsonable/1`
  # is the form a merge record stores, which must read the same whichever
  # kind of value the snapshot holds. Every value is synthetic.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Lifecycle.MergeFlow
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.WorldFixtures

  # User story (#978, #965; ADR-0054 §4):
  # As the operator, or the agent, reading why a merge was refused over the
  # view membership of its two sides,
  # I want each bucket named by its id, lowest first,
  # so that I can find it, rather than read the charlist (`~c"AB"`) that
  # `inspect/1` prints for a list of small ids, and so that a stored name
  # that reads like an instruction never sits inside the app's own sentence.
  test "buckets_phrase/1 names the buckets by id: none, one, several" do
    for {ids, phrase} <- [
          {[], "no bucket"},
          {[?A], "the bucket #65"},
          {[?B, ?A], "the buckets #65, #66"}
        ],
        do: assert({ids, MergeFlow.buckets_phrase(ids)} == {ids, phrase})
  end

  # User story:
  # As the maintainer of a merge's writes,
  # I want the per-row loop to stop at the first row it cannot write,
  # so that a refusal is the last write the merge attempts before it rolls
  # back.
  #
  # Acceptance criteria:
  # - Every item answering :ok gives :ok.
  # - The first {:error, reason} is the answer, and no later item runs.
  test "each/2 stops at the first refusal and answers it" do
    assert MergeFlow.each([1, 2, 3], fn _item -> :ok end) == :ok

    parent = self()

    answer =
      MergeFlow.each([1, 2, 3], fn item ->
        send(parent, {:visited, item})
        if item == 2, do: {:error, {:refused, item}}, else: :ok
      end)

    assert answer == {:error, {:refused, 2}}
    assert_received {:visited, 1}
    assert_received {:visited, 2}
    refute_received {:visited, 3}
  end

  # User story:
  # As the maintainer reading a merge record,
  # I want its snapshot and manifest stored as plain JSON,
  # so that a record reads the same in every client and never changes with
  # a struct's representation.
  #
  # Acceptance criteria:
  # - Keys become strings; a Decimal its normalized string; a date and a
  #   timestamp (naive or UTC) ISO 8601; an atom its name; nil and booleans
  #   stay; lists and maps are converted all the way down.
  test "jsonable/1 is the plain JSON a merge record stores" do
    assert MergeFlow.jsonable(%{
             amount: Decimal.new("12.500"),
             date: ~D[2025-06-30],
             inserted_at: ~N[2025-06-30 10:15:00],
             merged_at: ~U[2025-06-30 10:15:00Z],
             reason: :collapsed_duplicate,
             superseded_by: nil,
             retires_hash: true,
             rows: [%{id: 7, quantity: Decimal.new("5")}]
           }) == %{
             "amount" => "12.5",
             "date" => "2025-06-30",
             "inserted_at" => "2025-06-30T10:15:00",
             "merged_at" => "2025-06-30T10:15:00Z",
             "reason" => "collapsed_duplicate",
             "superseded_by" => nil,
             "retires_hash" => true,
             "rows" => [%{"id" => 7, "quantity" => "5"}]
           }
  end

  # User story (ADR-0050 §10, "every race ends in a clean 409, never a 500"):
  # As the agent whose merge lost a lock cycle to a concurrent import,
  # I want a clean answer I can act on,
  # so that I show the operator a fresh preview instead of a server error.
  #
  # Acceptance criteria:
  # - A merge transaction the database aborts over a lock, as one side of a
  #   deadlock or past the session's lock timeout, answers {:error, :raced}
  #   (which each merge turns into plan_changed with a fresh preview), and
  #   writes nothing.
  # - Any other database error still raises.
  test "a merge the database aborts over a lock answers raced, any other error raises" do
    abort = fn code ->
      MergeFlow.transaction(fn ->
        WorldFixtures.base_world(name: "Written before #{code}")
        Repo.query!("DO $$ BEGIN RAISE EXCEPTION 'synthetic' USING ERRCODE = '#{code}'; END $$")
      end)
    end

    for {row, code} <- [{"a deadlock", "40P01"}, {"a lock timeout", "55P03"}] do
      assert {row, abort.(code)} == {row, {:error, :raced}}
      refute Repo.get_by(Portfolio, name: "Written before #{code}"), row
    end

    assert_raise Postgrex.Error, ~r/division_by_zero/, fn -> abort.("22012") end
  end
end
