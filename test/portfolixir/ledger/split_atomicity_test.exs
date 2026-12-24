defmodule Portfolixir.Ledger.SplitAtomicityTest do
  # ADR-0028 §1; RISK-TIER (ADR-0036): booking a split and deleting one are
  # each one write (#912). A failure on any row of the event leaves the ledger
  # as it was and journals nothing — no portfolio is scaled while another is
  # not.
  #
  # Nothing in a correct write fails, so each test makes one fail: a trigger,
  # created inside the test's own transaction and rolled back with it, raises
  # on the event's second row.
  #
  # async: false — creating a trigger on `transactions` takes a lock every
  # concurrent test on the ledger would wait on.
  #
  # Every name, figure and date is synthetic.
  use Portfolixir.DataCase, async: false

  import Ecto.Query

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  # A security held at 40 in one portfolio and at 12 in a second one.
  defp held_twice do
    world_a = base_world(name: "Hauptportfolio", cash_name: "Girokonto", depot_name: "Depot 1")

    world_b =
      base_world(name: "Sparplan-Portfolio", cash_name: "Tagesgeld", depot_name: "Depot 2")

    security = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")
    buy!(world_a, security, quantity: "40", price: "62.50", date: ~D[2026-09-01])
    buy!(world_b, security, quantity: "12", price: "60", date: ~D[2026-09-02])
    {security, world_b.portfolio}
  end

  defp two_for_one(security) do
    %{
      security_id: security.id,
      date: ~D[2026-09-15],
      ratio_numerator: 2,
      ratio_denominator: 1
    }
  end

  defp stored_splits(security) do
    Repo.all(
      from(t in Transaction,
        where: t.type == "split" and t.security_id == ^security.id,
        select: t.id,
        order_by: t.id
      )
    )
  end

  # User story (ADR-0028 §1: the request fans out atomically):
  # As the operator booking a split of a security two portfolios hold,
  # I want both rows booked or neither,
  # so that a failure never leaves one portfolio scaled and the other not.
  #
  # Acceptance criteria:
  # - When the insert of the second portfolio's row fails, the call fails, no
  #   row of the split is stored and none is journaled.
  test "a failure on one portfolio's row books no split" do
    {security, second} = held_twice()
    refuse!("INSERT", "NEW.type = 'split' AND NEW.portfolio_id = #{second.id}")
    mark = journal_mark()

    assert_raise Postgrex.Error, ~r/synthetic refusal/, fn ->
      Splits.book_split(Actor.owner_ui(), two_for_one(security))
    end

    assert stored_splits(security) == []
    assert entries_since(mark) == []
  end

  # User story (U1, #912; ADR-0028 §1):
  # As the operator deleting a split booked in two portfolios,
  # I want the delete to remove both rows or neither,
  # so that a failure can never leave one portfolio scaled and the other not.
  #
  # Acceptance criteria:
  # - When the delete of any row of the event fails, the call fails, every
  #   row of the event is still stored and no delete is journaled.
  test "a failure on one row deletes nothing" do
    {security, _second} = held_twice()
    {:ok, [first, second]} = Splits.book_split(Actor.owner_ui(), two_for_one(security))
    refuse!("DELETE", "OLD.id = #{second.id}")
    mark = journal_mark()

    assert_raise Postgrex.Error, ~r/synthetic refusal/, fn ->
      Splits.delete_split(Actor.owner_ui(), first)
    end

    assert stored_splits(security) == [first.id, second.id]
    assert entries_since(mark) == []
  end

  # From here on the database refuses `write` on a booking where `row` holds.
  defp refuse!(write, row) do
    Repo.query!("""
    CREATE FUNCTION synthetic_refusal() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
      RAISE EXCEPTION 'synthetic refusal of this row';
    END
    $$
    """)

    Repo.query!("""
    CREATE TRIGGER synthetic_refusal BEFORE #{write} ON transactions
    FOR EACH ROW WHEN (#{row}) EXECUTE FUNCTION synthetic_refusal()
    """)

    :ok
  end
end
