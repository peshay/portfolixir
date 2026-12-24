defmodule Portfolixir.Lifecycle.MergeIdentityCheckTest do
  # ADR-0050 §7 step 6 and §9, §16 invariants 9 and 10 (the closing act's
  # patch-coverage pass, #328 and #608; risk-tier: money and quantity
  # identity, ADR-0036). Every merge reads the target back after its writes
  # and compares it with the plan: the cash merge the target's balance on
  # every date with the sum of both accounts' kept rows, the depot and the
  # security merge the merged quantity with the fold of both sides' kept
  # rows. A difference is a bug in the merge, never an expected answer, so
  # it rolls the whole merge back with `identity_check_failed`.
  #
  # Nothing in a correct merge makes the check fail, so these tests make one
  # write land other than planned (`Portfolixir.MisplannedWrite`): a
  # trigger, created inside the test's own transaction and rolled back with
  # it, changes the amount or the quantity of every row the merge re-points.
  # The merge must notice, answer identity_check_failed naming the date and
  # both figures, and leave every table as it was. The API half (a 409, the
  # figures as strings) is merge_identity_check_controller_test.exs.
  #
  # async: false — creating a trigger on `transactions` takes a lock every
  # concurrent test on the ledger would wait on.
  #
  # Every name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: false

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]

  import Portfolixir.MergeWorlds, only: [dec: 1]

  import Portfolixir.WorldFixtures,
    only: [
      cash!: 2,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      depot!: 3,
      portfolio!: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Lifecycle
  alias Portfolixir.MisplannedWrite

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  setup do
    %{portfolio: portfolio!("Identity World")}
  end

  # User story:
  # As the operator merging two cash accounts,
  # I want a merge whose writes do not add up to the two accounts' sum
  # rolled back whole,
  # so that a bug in the merge can never leave a balance I did not approve.
  #
  # Acceptance criteria:
  # - A re-pointed row's amount changed by the write: the apply answers
  #   {:identity_check_failed, %{date, expected, actual}} with the planned
  #   and the written balance, and every table is unchanged.
  test "a cash merge whose write changes an amount rolls back", ctx do
    target = cash!(ctx.portfolio, "Savings")
    source = cash!(ctx.portfolio, "Savings (old)")
    deposit!(%{portfolio: ctx.portfolio, cash: target}, "500.00", ~D[2025-01-02])
    deposit!(%{portfolio: ctx.portfolio, cash: source}, "250.00", ~D[2025-01-03])
    {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)

    MisplannedWrite.install!("cash_account_id", "gross_amount")
    before = fingerprint()

    assert {:error, {:identity_check_failed, %{date: date, expected: expected, actual: actual}}} =
             Lifecycle.merge_cash_account(agent(), source.id, target.id, consent(preview))

    assert date == ~D[2025-01-03]
    assert {dec(expected), dec(actual)} == {dec("750"), dec("751")}
    assert fingerprint() == before
  end

  # User story:
  # As the operator merging two depots,
  # I want a merge whose writes do not fold to the planned position rolled
  # back whole,
  # so that a bug in the merge can never leave a quantity I did not approve.
  #
  # Acceptance criteria:
  # - A re-pointed row's quantity changed by the write: the apply answers
  #   {:identity_check_failed, %{date, security_id, expected, actual}}, and
  #   every table is unchanged.
  test "a depot merge whose write changes a quantity rolls back", ctx do
    cash = cash!(ctx.portfolio, "Broker cash")
    target = depot!(ctx.portfolio, cash, "Depot 1")
    source = depot!(ctx.portfolio, cash, "Depot 2")
    security = security!("Synthetic Identity ETF")

    deliver_untraded!(%{portfolio: ctx.portfolio, depot: target}, security, "10",
      date: ~D[2025-01-02]
    )

    deliver_untraded!(%{portfolio: ctx.portfolio, depot: source}, security, "4",
      date: ~D[2025-01-03]
    )

    {:ok, preview} = Lifecycle.preview_depot_merge(source.id, target.id)

    MisplannedWrite.install!("securities_account_id", "quantity")
    before = fingerprint()

    assert {:error,
            {:identity_check_failed,
             %{date: date, security_id: security_id, expected: expected, actual: actual}}} =
             Lifecycle.merge_depot(agent(), source.id, target.id, consent(preview))

    assert {date, security_id} == {~D[2025-01-03], security.id}
    assert {dec(expected), dec(actual)} == {dec("14"), dec("15")}
    assert fingerprint() == before
  end

  # User story:
  # As the operator merging a duplicate security into the one I keep,
  # I want a merge whose writes do not fold to the planned position rolled
  # back whole,
  # so that a bug in the merge can never leave a quantity I did not approve.
  #
  # Acceptance criteria:
  # - A re-pointed row's quantity changed by the write: the apply answers
  #   {:identity_check_failed, %{date, securities_account_id, security_id,
  #   expected, actual}}, and every table is unchanged.
  test "a security merge whose write changes a quantity rolls back", ctx do
    cash = cash!(ctx.portfolio, "Broker cash")
    depot = depot!(ctx.portfolio, cash, "Depot 1")
    target = security!("Synthetic Identity Fund")
    source = security!("Synthetic Identity Fund")

    deliver_untraded!(%{portfolio: ctx.portfolio, depot: depot}, target, "10",
      date: ~D[2025-01-02]
    )

    deliver_untraded!(%{portfolio: ctx.portfolio, depot: depot}, source, "4",
      date: ~D[2025-01-03]
    )

    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    MisplannedWrite.install!("security_id", "quantity")
    before = fingerprint()

    assert {:error, {:identity_check_failed, failure}} =
             Lifecycle.merge_security(agent(), source.id, target.id, consent(preview))

    assert Map.take(failure, [:date, :securities_account_id, :security_id]) ==
             %{date: ~D[2025-01-03], securities_account_id: depot.id, security_id: target.id}

    assert {dec(failure.expected), dec(failure.actual)} == {dec("14"), dec("15")}
    assert fingerprint() == before
  end

  # User story (#1689; ADR-0004, amendment of 2026-12-24):
  # As the operator merging accounts, depots or securities that hold a booking
  # dated ahead,
  # I want the merge to check that booking's day too, though no balance and no
  # holding shows it yet,
  # so that a wrong write is found at the merge and not on the day it counts.
  #
  # Acceptance criteria:
  # - Only the source's booking of next month lands other than planned: each of
  #   the three merges answers {:identity_check_failed, ...} on that day with
  #   the planned and the written figure, and every table is unchanged.
  test "every merge checks the day of a booking dated ahead", ctx do
    later = day(30)
    cash = cash!(ctx.portfolio, "Savings")
    old_cash = cash!(ctx.portfolio, "Savings (old)")
    deposit!(%{portfolio: ctx.portfolio, cash: cash}, "500.00", ~D[2025-01-02])
    deposit!(%{portfolio: ctx.portfolio, cash: old_cash}, "250.00", later)

    depot = depot!(ctx.portfolio, cash, "Depot 1")
    old_depot = depot!(ctx.portfolio, cash, "Depot 2")
    security = security!("Synthetic Identity ETF")
    duplicate = security!("Synthetic Identity ETF")

    for {depot, security, quantity, date} <- [
          {depot, security, "10", ~D[2025-01-02]},
          {old_depot, security, "4", later},
          {depot, duplicate, "4", later}
        ],
        do:
          deliver_untraded!(%{portfolio: ctx.portfolio, depot: depot}, security, quantity,
            date: date
          )

    MisplannedWrite.install!([
      {"cash_account_id", "gross_amount"},
      {"securities_account_id", "quantity"},
      {"security_id", "quantity"}
    ])

    before = fingerprint()

    for {preview, merge, source, target, planned, written} <- [
          {&Lifecycle.preview_cash_merge/2, &Lifecycle.merge_cash_account/4, old_cash, cash,
           "750", "751"},
          {&Lifecycle.preview_depot_merge/2, &Lifecycle.merge_depot/4, old_depot, depot, "14",
           "15"},
          {&Lifecycle.preview_security_merge/2, &Lifecycle.merge_security/4, duplicate, security,
           "14", "15"}
        ] do
      {:ok, plan} = preview.(source.id, target.id)

      assert {:error, {:identity_check_failed, failure}} =
               merge.(agent(), source.id, target.id, consent(plan))

      assert {failure.date, dec(failure.expected), dec(failure.actual)} ==
               {later, dec(planned), dec(written)}
    end

    assert fingerprint() == before
  end

  # --- world ----------------------------------------------------------------------

  defp security!(name), do: create_security!(name: name, ticker: nil)

  defp consent(preview), do: %{plan_digest: preview.plan_digest, collapse_key_equal: false}
end
