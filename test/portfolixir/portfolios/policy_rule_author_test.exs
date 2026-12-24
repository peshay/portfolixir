defmodule Portfolixir.Portfolios.PolicyRuleAuthorTest do
  # ADR-0049 and its amendments on authors: every policy-rule version stores
  # who wrote it, and every rule who last named it, derived from the actor of
  # the write — never taken from input — so what an API token wrote reads as
  # the agent's.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [under_actor!: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, day: 1]

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.PolicyRule
  alias Portfolixir.Portfolios.PolicyRuleAuthorBackfill
  alias Portfolixir.Portfolios.PolicyRuleNameAuthorBackfill
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.PolicyRuleVersion

  defp weight_cap(security, attrs \\ %{}) do
    Map.merge(
      %{
        subject_type: "security",
        security_id: security.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      },
      attrs
    )
  end

  defp create!(actor, world, version) do
    {:ok, rule} =
      PolicyRules.create_rule(actor, %{
        portfolio_id: world.portfolio.id,
        name: "Single name at most 10 %",
        version: version
      })

    rule
  end

  # A version as the tables held it before authors were stored: no author,
  # created under `actor`'s journal entry — or, with `nil`, under none.
  # `opts` name the rule it belongs to (a new one by default) and its period:
  # a version closed days before the upgrade is what every rule edited or
  # retired on the previous release holds.
  defp legacy_version!(world, security, actor, opts \\ []) do
    rule = Keyword.get_lazy(opts, :rule, fn -> legacy_rule!(world) end)

    changeset =
      %PolicyRuleVersion{}
      |> PolicyRuleVersion.changeset(
        weight_cap(security, %{
          policy_rule_id: rule.id,
          valid_from: Keyword.get(opts, :valid_from, day(10))
        })
      )
      |> Ecto.Changeset.put_change(:valid_until, Keyword.get(opts, :valid_until))

    if actor do
      {:ok, %{record: version}} =
        Multi.new()
        |> Multi.insert(:record, changeset)
        |> Journal.record(actor,
          resource_type: "policy_rule_version",
          operation: :create,
          source: :record
        )
        |> Repo.transaction()

      version
    else
      under_actor!(fn -> Repo.insert!(changeset) end)
    end
  end

  defp legacy_rule!(world) do
    {:ok, %{record: rule}} =
      Multi.new()
      |> Multi.insert(
        :record,
        PolicyRule.changeset(%PolicyRule{}, %{portfolio_id: world.portfolio.id, name: "Legacy"})
      )
      |> Journal.record(Actor.owner_ui(),
        resource_type: "policy_rule",
        operation: :create,
        source: :record
      )
      |> Repo.transaction()

    rule
  end

  # What the database says to a raw statement whose journal actor is set, so
  # the journal guard is not what refuses it.
  defp raw_error(sql, params) do
    assert_raise Postgrex.Error, fn -> under_actor!(fn -> Repo.query!(sql, params) end) end
  end

  setup do
    world = base_world(name: "Author Portfolio")
    security = create_security!(name: "Nordic Timber Holdings AB", ticker: "NTH")
    %{world: world, security: security}
  end

  # User story:
  # As the operator whose agent writes policy rules with its API token,
  # I want every version to carry its author — operator for what I save on
  # the Risk page, agent for what an API or MCP token writes —
  # so that I can tell the agent's lines from my own without the journal.
  #
  # Acceptance criteria:
  # - A version created or added by the UI actor stores author operator; by
  #   a read-write or read-only API token, named or not, author agent.
  # - An `author` in the input is never read: the actor decides.
  # - A rename adds no version and changes no version's author; closing a
  #   version (an edit) keeps its author.
  test "a version's author is derived from the actor of the write, never from input",
       %{world: world, security: security} do
    rule = create!(Actor.owner_ui(), world, weight_cap(security, %{author: "agent"}))
    assert [%PolicyRuleVersion{author: :operator}] = rule.versions

    {:ok, agent_version} =
      PolicyRules.add_version(
        Actor.api_token_rw("mcp"),
        rule,
        weight_cap(security, %{
          threshold: "12",
          valid_from: day(3),
          author: "operator"
        })
      )

    assert agent_version.author == :agent

    {:ok, _renamed} = PolicyRules.rename_rule(Actor.api_token_rw(), rule, %{name: "Renamed"})

    assert [%{author: :operator, valid_until: until}, %{author: :agent}] =
             PolicyRules.get_rule(rule.id).versions

    assert until == day(2)

    unnamed = create!(Actor.api_token_rw(), world, weight_cap(security))
    assert [%{author: :agent}] = unnamed.versions

    read_only = create!(Actor.api_token_ro("reader"), world, weight_cap(security))
    assert [%{author: :agent}] = read_only.versions

    assert PolicyRuleVersion.author_for(Actor.owner_ui()) == :operator
    assert PolicyRuleVersion.author_for(Actor.api_token_rw("scripts")) == :agent
  end

  # User story:
  # As the operator relying on the author to tell the agent's lines apart,
  # I want the database to refuse a raw change of a version's author once it
  # is recorded, and any value outside operator and agent,
  # so that no path around the context can relabel who drew a line.
  #
  # Acceptance criteria:
  # - A raw UPDATE of a recorded author, to another value or to NULL, raises
  #   restrict_violation.
  # - A version stored before authors existed may be given one once (the
  #   upgrade's backfill); a value outside operator and agent raises
  #   check_violation.
  test "the database keeps a recorded author and the closed set", %{
    world: world,
    security: security
  } do
    rule =
      create!(Actor.owner_ui(), world, weight_cap(security, %{valid_from: day(5)}))

    [version] = rule.versions

    for value <- ["agent", nil] do
      error =
        raw_error("UPDATE policy_rule_versions SET author = $1 WHERE id = $2", [value, version.id])

      assert error.postgres.code == :restrict_violation
    end

    legacy = legacy_version!(world, security, nil)
    assert legacy.author == nil

    error =
      raw_error("UPDATE policy_rule_versions SET author = 'robot' WHERE id = $1", [legacy.id])

    assert error.postgres.code == :check_violation

    under_actor!(fn ->
      Repo.query!("UPDATE policy_rule_versions SET author = 'agent' WHERE id = $1", [legacy.id])
    end)

    assert Repo.get!(PolicyRuleVersion, legacy.id).author == :agent
  end

  # User story:
  # As the operator upgrading an instance whose agent already wrote rules, and
  # on which I edited and retired some,
  # I want the versions written before authors were stored to get the author
  # the journal recorded for their creation,
  # so that the agent's existing lines are marked from the first day.
  #
  # Acceptance criteria:
  # - A version with no author whose create entry names an API token gets
  #   agent; one the UI created gets operator; each backfilled row is
  #   journaled under the system_job actor it runs as.
  # - A version closed well before the upgrade (an edit's predecessor, or a
  #   retired rule's last line) gets its author like any other, and its
  #   period is unchanged.
  # - A version with no create entry keeps no author, and the report counts
  #   it as untraced.
  # - A second run writes and journals nothing.
  test "the backfill takes a stored version's author from its journaled creation", %{
    world: world,
    security: security
  } do
    edited = legacy_rule!(world)
    agent = Actor.api_token_rw("mcp")
    by = fn actor, opts -> legacy_version!(world, security, actor, opts) end

    rows = [
      {"an edit's predecessor",
       by.(agent, rule: edited, valid_from: day(-30), valid_until: day(-10)), :agent},
      {"its open successor", by.(agent, rule: edited, valid_from: day(-9)), :agent},
      {"a retired rule's last line",
       by.(Actor.owner_ui(), valid_from: day(-20), valid_until: day(-5)), :operator},
      {"a version the journal holds no creation of", by.(nil, []), nil}
    ]

    assert Enum.all?(rows, fn {_name, version, _author} -> version.author == nil end)

    backfill_entries = fn ->
      [resource_type: "policy_rule_version", actor_type: :system_job, limit: 1000]
      |> Journal.list_entries()
      |> length()
    end

    assert backfill_entries.() == 0

    actor = Actor.system_job("policy_author_backfill")
    assert {:ok, %{agent: 2, operator: 1, untraced: 1}} = PolicyRuleAuthorBackfill.run(actor)

    stored =
      for {name, %{id: id}, _author} <- rows do
        version = Repo.get!(PolicyRuleVersion, id)
        {name, version.author, version.valid_from, version.valid_until}
      end

    assert stored ==
             for({name, was, author} <- rows, do: {name, author, was.valid_from, was.valid_until})

    assert backfill_entries.() == 3

    assert {:ok, %{agent: 0, operator: 0, untraced: 1}} = PolicyRuleAuthorBackfill.run(actor)
    assert backfill_entries.() == 3
  end

  # User story:
  # As the operator whose agent can rename my rules with its token,
  # I want the rule to store who last named it, derived from the actor of
  # the write,
  # so that a name a token gave is told apart from mine without the journal.
  #
  # Acceptance criteria:
  # - A rule created by the UI actor stores name author operator; by an API
  #   token, agent. A `name_author` in the input is never read.
  # - A rename sets the name author from its actor, whatever it was; a rename
  #   to the stored name writes nothing and keeps it.
  # - The versions keep their own authors, and the database refuses a value
  #   outside operator and agent.
  test "a rule's name author is the actor of its create or its last rename",
       %{world: world, security: security} do
    rule =
      create!(Actor.owner_ui(), world, weight_cap(security))
      |> then(&PolicyRules.get_rule(&1.id))

    assert rule.name_author == :operator

    {:ok, by_agent} =
      PolicyRules.create_rule(Actor.api_token_rw("mcp"), %{
        portfolio_id: world.portfolio.id,
        name: "Agent's cap",
        name_author: "operator",
        version: weight_cap(security)
      })

    assert by_agent.name_author == :agent

    {:ok, renamed} =
      PolicyRules.rename_rule(Actor.api_token_rw("mcp"), rule, %{
        name: "Renamed by a token",
        name_author: "operator"
      })

    assert renamed.name_author == :agent
    assert [%{author: :operator}] = renamed.versions

    {:ok, same} =
      PolicyRules.rename_rule(Actor.owner_ui(), renamed, %{name: "Renamed by a token"})

    assert same.name_author == :agent

    {:ok, back} = PolicyRules.rename_rule(Actor.owner_ui(), renamed, %{name: "Mine again"})
    assert back.name_author == :operator

    error =
      raw_error("UPDATE policy_rules SET name_author = 'robot' WHERE id = $1", [rule.id])

    assert error.postgres.code == :check_violation
  end

  # User story:
  # As the operator upgrading an instance whose agent already renamed rules,
  # I want the rules stored before name authors existed to get the author of
  # their last journaled rename, or of the version written with their name,
  # so that the agent's existing labels are marked from the first day.
  #
  # Acceptance criteria:
  # - A rule whose last rename a token made gets agent, even when the
  #   operator created it; one the operator renamed last gets operator, even
  #   when a token renamed it before.
  # - A rule never renamed gets its first version's author; one with neither
  #   a rename nor an authored version keeps none, counted as untraced.
  # - Each backfilled row is journaled under the system_job actor it runs
  #   as; a second run writes and journals nothing.
  test "the name-author backfill takes the last rename's actor, else the first version's author",
       %{world: world, security: security} do
    renamed_by_agent = legacy_rule!(world)
    rename_entry!(renamed_by_agent, Actor.owner_ui())
    rename_entry!(renamed_by_agent, Actor.api_token_rw("mcp"))
    legacy_version!(world, security, Actor.owner_ui(), rule: renamed_by_agent)

    renamed_by_operator = legacy_rule!(world)
    rename_entry!(renamed_by_operator, Actor.api_token_rw("mcp"))
    rename_entry!(renamed_by_operator, Actor.owner_ui())

    never_renamed = legacy_rule!(world)
    first = [rule: never_renamed, valid_until: day(19)]
    legacy_version!(world, security, Actor.api_token_rw("mcp"), first)
    second = [rule: never_renamed, valid_from: day(20)]
    legacy_version!(world, security, Actor.owner_ui(), second)
    {:ok, _report} = PolicyRuleAuthorBackfill.run(Actor.system_job("policy_author_backfill"))

    untraced = legacy_rule!(world)

    for rule <- [renamed_by_agent, renamed_by_operator, never_renamed, untraced] do
      clear_name_author!(rule)
    end

    backfill_entries = fn ->
      [resource_type: "policy_rule", actor_type: :system_job, limit: 1000]
      |> Journal.list_entries()
      |> length()
    end

    assert backfill_entries.() == 0

    actor = Actor.system_job("policy_name_author_backfill")
    assert {:ok, %{agent: 2, operator: 1, untraced: 1}} = PolicyRuleNameAuthorBackfill.run(actor)

    assert Repo.get!(PolicyRule, renamed_by_agent.id).name_author == :agent
    assert Repo.get!(PolicyRule, renamed_by_operator.id).name_author == :operator
    assert Repo.get!(PolicyRule, never_renamed.id).name_author == :agent
    assert Repo.get!(PolicyRule, untraced.id).name_author == nil
    assert backfill_entries.() == 3

    assert {:ok, %{agent: 0, operator: 0, untraced: 1}} = PolicyRuleNameAuthorBackfill.run(actor)
    assert backfill_entries.() == 3
  end

  # A rename as an earlier release wrote it: the name changes, journaled
  # under `actor`, and no name author is stored.
  defp rename_entry!(rule, actor) do
    stored = Repo.get!(PolicyRule, rule.id)

    {:ok, _changes} =
      Multi.new()
      |> Multi.update(
        :record,
        PolicyRule.rename_changeset(stored, %{name: "Renamed #{System.unique_integer()}"})
      )
      |> Journal.record(actor,
        resource_type: "policy_rule",
        operation: :update,
        source: :record,
        before: stored
      )
      |> Repo.transaction()
  end

  # A rule as the tables held it before name authors were stored.
  defp clear_name_author!(rule) do
    under_actor!(fn ->
      Repo.query!("UPDATE policy_rules SET name_author = NULL WHERE id = $1", [rule.id])
    end)
  end
end
