defmodule Portfolixir.LockRace.PolicyRuleTest do
  # ADR-0049 §4, §8: the writers of one policy rule take turns on it, raced on
  # two real connections by the lock-order harness (#996). A version added
  # concurrently is a new row, which no lock on the versions a writer reads
  # can hold: each writer locks the rule itself first.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits; the scratch database keeps each case's rows, so every assertion
  # is about the case's own rule. Every name is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, day: 1, policy_rule!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.LockRace
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Repo

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # User story:
  # As the operator changing a rule while the agent adds a version to it,
  # I want the two writes to take turns on the rule,
  # so that no version starting after a retirement survives it, and none is
  # left behind by a delete or beside another.
  #
  # Acceptance criteria:
  # - Each writer waits while a concurrent add holds its version stored but
  #   not committed, and then reads that version too.
  # - A second add from an earlier day replaces it.
  # - A retirement leaves no version that has not started.
  # - A delete removes it with the rule.
  test "each writer waits for a concurrent add and reads its version", %{db: db} do
    world = base_world(name: "Rule Race Portfolio")
    security = create_security!(name: "Harbour Lock Shipping ASA", ticker: "HLS")

    cap = fn threshold, from ->
      %{
        subject_type: "security",
        security_id: security.id,
        measure: "weight",
        kind: "cap",
        threshold: threshold,
        severity: "hard",
        valid_from: from
      }
    end

    owner = Actor.owner_ui()
    agent = Actor.api_token_rw("synthetic-agent")

    # {the second writer, the rule's first day, its write, the versions left}
    rows = [
      {"add_version", 0, &PolicyRules.add_version(owner, &1, cap.("9", day(5))),
       [{"10", day(0), day(4)}, {"9", day(5), nil}]},
      # A version that started today ends today at the earliest.
      {"retire_rule", 0, &PolicyRules.retire_rule(owner, &1, %{}), [{"10", day(0), day(0)}]},
      {"delete_rule", 30, &PolicyRules.delete_rule(owner, &1), :no_rule}
    ]

    for {writer, first_day, write, left} <- rows do
      rule = policy_rule!(world, "Raced by #{writer}", cap.("10", day(first_day)))
      add = fn -> PolicyRules.add_version(agent, rule, cap.("11", day(40))) end

      {added, written} =
        LockRace.race!(
          db,
          {add, LockRace.query?(~s(INSERT INTO "policy_rule_versions"))},
          fn -> write.(rule) end
        )

      assert {writer, {:ok, %{author: :agent}}} = {writer, added}
      assert {writer, {:ok, _row}} = {writer, written}
      assert {writer, versions(rule)} == {writer, left}
    end
  end

  defp versions(rule) do
    case PolicyRules.get_rule(rule.id) do
      nil -> :no_rule
      %{versions: all} -> for v <- all, do: {digits(v.threshold), v.valid_from, v.valid_until}
    end
  end
end
