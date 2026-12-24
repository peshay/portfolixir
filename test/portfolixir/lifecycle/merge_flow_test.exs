defmodule Portfolixir.Lifecycle.MergeFlowTest do
  # ADR-0050 §7, §8, §10 and §12 (#328; risk-tier: the merge record,
  # ADR-0036): what the three merges share, without a merge. `consent/1`
  # reads the operator's word; `choose/2` and `recorded_choice/2` say when the
  # choice over equal bookings is needed and what a record keeps of it;
  # `buckets_phrase/1` names buckets in a refusal; `transaction/1` holds a
  # merge's one transaction; `each/2` runs its per-row writes; `jsonable/1` is
  # the form a merge record stores. Every value is synthetic.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Imports.Applier
  alias Portfolixir.Lifecycle.MergeFlow
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.WorldFixtures

  defmodule RecordingRepo do
    @moduledoc false
    def transaction(fun, opts) do
      send(self(), {:transaction_opts, opts})
      {:ok, fun.()}
    end
  end

  # User story (ADR-0050 §8, §10):
  # As the operator, or the agent, applying a merge,
  # I want it to need the digest of the preview I approved, and my choice
  # over equal bookings as a plain yes or no,
  # so that no merge runs over a plan I did not see, and nothing is dropped
  # because of a value that only looks like a yes.
  test "consent/1 reads the digest and the choice, and refuses what is neither" do
    no_digest = {:error, {:invalid, :plan_digest, "can't be blank"}}
    no_choice = {:error, {:invalid, :collapse_key_equal, "must be true or false"}}

    for {params, answer} <- [
          {%{plan_digest: "abc"}, {:ok, "abc", nil}},
          {%{plan_digest: "abc", collapse_key_equal: nil}, {:ok, "abc", nil}},
          {%{plan_digest: "abc", collapse_key_equal: true}, {:ok, "abc", true}},
          {%{plan_digest: "abc", collapse_key_equal: false}, {:ok, "abc", false}},
          {%{plan_digest: "abc", collapse_key_equal: "true"}, no_choice},
          {%{}, no_digest},
          {%{plan_digest: ""}, no_digest},
          {%{plan_digest: 7, collapse_key_equal: true}, no_digest}
        ],
        do: assert({params, MergeFlow.consent(params)} == {params, answer})
  end

  # User story (ADR-0050 §8, #1159):
  # As the operator merging two accounts that hold equal bookings,
  # I want to be asked whether they are one booking or two, and only then,
  # so that no booking is dropped by a default, and a merge record names no
  # decision that nobody took.
  #
  # Acceptance criteria:
  # - Without equal pairs nothing is collapsed, whatever was sent, and the
  #   record keeps no choice.
  # - With pairs a missing choice is refused, saying how many there are; a
  #   choice made is taken and recorded as made.
  test "choose/2 asks for the choice over equal bookings, recorded_choice/2 keeps it" do
    pair = %{source_id: 1, target_id: 2}
    required = {:error, {:choice_required, :collapse_key_equal, 2}}

    for {pairs, sent, choice, recorded} <- [
          {[], nil, {:ok, false}, nil},
          {[], false, {:ok, false}, nil},
          {[], true, {:ok, true}, nil},
          {[pair, pair], nil, required, nil},
          {[pair], false, {:ok, false}, false},
          {[pair], true, {:ok, true}, true}
        ] do
      row = "#{length(pairs)} pairs, #{inspect(sent)} sent"
      assert {row, MergeFlow.choose(pairs, sent)} == {row, choice}
      assert {row, MergeFlow.recorded_choice(pairs, sent)} == {row, recorded}
    end
  end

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

  # User story (the closing act, EH-2):
  # As the operator merging an account with years of bookings,
  # I want the merge to run to its end instead of failing at 15 seconds,
  # so that no account is too large to merge.
  #
  # A merge writes one journal entry per moved row in one transaction, and
  # DBConnection's default 15 s checkout capped it at a few thousand bookings:
  # 8,000 deposits raised before, and took about 19 s with the timeout. A test
  # that waits 15 s is not one to run on every change, so this pins the option.
  #
  # Acceptance criteria:
  # - The merge's transaction is opened with a timeout of at least ten
  #   minutes; an import's apply and dry run have the same.
  test "a merge's transaction, and an import's, outlive the 15 s default" do
    assert {:ok, :done} = MergeFlow.transaction(fn -> :done end, RecordingRepo)
    assert_received {:transaction_opts, opts}
    assert Keyword.fetch!(opts, :timeout) == MergeFlow.transaction_timeout()
    assert MergeFlow.transaction_timeout() >= :timer.minutes(10)
    assert Applier.transaction_timeout() >= :timer.minutes(10)
  end
end
