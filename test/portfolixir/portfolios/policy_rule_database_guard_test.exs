defmodule Portfolixir.Portfolios.PolicyRuleDatabaseGuardTest do
  # ADR-0049 §4 at the database: what no write around the context may change
  # of a version or of a rule. No trigger guards the insert: the bounded date
  # and the context's refusal are the two layers there. The refusals of a
  # version's predicate and of its delete once it is in force, and of two
  # versions that overlap, are policy_rules_test.exs.
  #
  # async: false — a TRUNCATE takes a lock on the table that every
  # concurrent policy-rule test would wait on until this test ends.
  use Portfolixir.DataCase, async: false

  import Portfolixir.StoredRows, only: [store_past_changeset!: 1, under_actor!: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, day: 1, policy_rule!: 3, view!: 2]

  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.PolicyRuleVersion

  setup do
    world = base_world(name: "Guard Portfolio")
    security = create_security!(name: "Fjord Guard Energy ASA", ticker: "FGE")
    %{world: world, security: security}
  end

  defp rule!(world, security, valid_from) do
    policy_rule!(world, "Single name at most 10 %", %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard",
      valid_from: valid_from
    })
  end

  # A version whose period an earlier write left, days ago.
  defp past_version!(rule, security, valid_from, valid_until) do
    store_past_changeset!(%PolicyRuleVersion{
      policy_rule_id: rule.id,
      subject_type: :security,
      security_id: security.id,
      measure: :weight,
      kind: :cap,
      threshold: Decimal.new("10"),
      severity: :hard,
      valid_from: valid_from,
      valid_until: valid_until
    })
  end

  # What the database answers to a raw statement whose journal actor is set,
  # so the journal guard is not what refuses it: `:written`, or the code and
  # the message of the refusal.
  defp raw(sql, params \\ []) do
    under_actor!(fn -> Repo.query!(sql, params) end)
    :written
  rescue
    error in Postgrex.Error -> {error.postgres.code, error.postgres.message}
  end

  defp set(table, id, column, value) do
    raw("UPDATE #{table} SET #{column} = $2 WHERE id = $1", [id, value])
  end

  # `:refused` for the restriction whose message says `said`; anything else as
  # it was answered.
  defp refusal({:restrict_violation, message} = answer, said),
    do: if(message =~ said, do: :refused, else: answer)

  defp refusal(answer, _said), do: answer

  # User story:
  # As the operator relying on "what was the standard on date D" being a
  # read,
  # I want the database itself to refuse a raw write that moves a version
  # into another period, onto another rule, or to another predicate,
  # so that no path around the context can backdate or re-parent a standard.
  #
  # Acceptance criteria:
  # - A raw UPDATE of a scheduled version's valid_from, policy_rule_id or id,
  #   or of any column of its predicate, raises restrict_violation; every
  #   column of the table is one of them, or one named below that may move.
  # - So does one that moves the end of a version closed days ago, or that
  #   closes the version in force on a day long past.
  # - A scheduled version's valid_until and updated_at stay writable: that is
  #   how the context closes a version. Its author, fixed once known, is
  #   policy_rule_author_test.exs.
  test "a raw update of a version's identity, predicate or past period is refused",
       %{world: world, security: security} do
    scheduled_rule = rule!(world, security, day(30))
    other_rule = rule!(world, security, day(60))
    [scheduled] = PolicyRules.get_rule(scheduled_rule.id).versions

    edited = rule!(world, security, day(90))
    closed = past_version!(edited, security, day(-30), day(-10))
    open = past_version!(edited, security, day(-9), day(60))

    fixed = "identity, predicate and start never change"

    rows = [
      {"a scheduled version's start", scheduled, "valid_from", day(-400), fixed},
      {"its rule", scheduled, "policy_rule_id", other_rule.id, fixed},
      {"its id", scheduled, "id", scheduled.id + 1_000_000, fixed},
      {"what it is about", scheduled, "subject_type", "basis", fixed},
      {"its security", scheduled, "security_id", security.id + 1_000_000, fixed},
      {"its tree", scheduled, "classification_id", 1, fixed},
      {"its category", scheduled, "category_id", 1, fixed},
      {"its view", scheduled, "subject_view_id", 1, fixed},
      {"its measure", scheduled, "measure", "drift", fixed},
      {"a cap made a floor", scheduled, "kind", "floor", fixed},
      {"its line", scheduled, "threshold", Decimal.new("12"), fixed},
      {"its lower end", scheduled, "lower", Decimal.new("1"), fixed},
      {"its upper end", scheduled, "upper", Decimal.new("12"), fixed},
      {"its window", scheduled, "metric_window", "30d", fixed},
      {"its severity", scheduled, "severity", "warn", fixed},
      {"its note", scheduled, "note", "Changed", fixed},
      {"a closed version's end", closed, "valid_until", day(-9), "closed period"},
      {"a closed version opened again", closed, "valid_until", nil, "closed period"},
      {"the end of the version in force", open, "valid_until", day(-4), "backdated end"}
    ]

    got =
      for {name, %{id: id}, column, value, said} <- rows do
        {name, refusal(set("policy_rule_versions", id, column, value), said)}
      end

    assert got == for({name, _version, _column, _value, _said} <- rows, do: {name, :refused})

    # A column added later is refused here or named as one that may move.
    %{columns: columns} = Repo.query!("SELECT * FROM policy_rule_versions LIMIT 0")
    refused = for {_name, _version, column, _value, ^fixed} <- rows, do: column
    assert Enum.sort(columns -- refused) == ~w(author inserted_at updated_at valid_until)

    assert set("policy_rule_versions", scheduled.id, "valid_until", day(90)) == :written

    assert set("policy_rule_versions", scheduled.id, "updated_at", ~N[2026-01-02 03:04:05]) ==
             :written
  end

  # User story:
  # As the operator reading which context a rule was evaluated in,
  # I want a rule's id, portfolio and view fixed at the database,
  # so that a raw write cannot move a rule, with its whole history, into
  # another portfolio or view.
  #
  # Acceptance criteria:
  # - A raw UPDATE of a rule's portfolio_id, view_id or id raises
  #   restrict_violation; its name stays writable (the rename).
  test "a raw update of a rule's identity or context is refused, its name is not",
       %{world: world, security: security} do
    rule = rule!(world, security, day(0))

    rows = [
      {"portfolio_id", base_world(name: "Other Guard Portfolio").portfolio.id},
      {"view_id", view!("Guard view", :all).id},
      {"id", rule.id + 1_000_000}
    ]

    got =
      for {column, value} <- rows do
        {column, refusal(set("policy_rules", rule.id, column, value), "context never change")}
      end

    assert got == for({column, _value} <- rows, do: {column, :refused})
    assert set("policy_rules", rule.id, "name", "Renamed") == :written
  end

  # User story:
  # As the operator whose standards the database keeps,
  # I want TRUNCATE refused on both policy tables,
  # so that a statement-level wipe cannot remove versions in force that no
  # row-level DELETE may touch.
  #
  # Acceptance criteria:
  # - TRUNCATE policy_rule_versions and TRUNCATE policy_rules CASCADE each
  #   raise restrict_violation, and the rule and its version remain.
  test "TRUNCATE of either policy table is refused", %{world: world, security: security} do
    rule = rule!(world, security, day(0))

    for {table, sql} <- [
          {"policy_rule_versions", "TRUNCATE policy_rule_versions"},
          {"policy_rules", "TRUNCATE policy_rules CASCADE"}
        ] do
      assert {table, refusal(raw(sql), "TRUNCATE is not permitted")} == {table, :refused}
    end

    assert %{versions: [_version]} = PolicyRules.get_rule(rule.id)
  end
end
