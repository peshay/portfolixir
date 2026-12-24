defmodule PortfolixirWeb.Api.V1.PolicyRuleControllerTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      policy_rule!: 3,
      policy_rule!: 4,
      put_quote!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 1, api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.PolicyRuleVersion

  defp today, do: Portfolixir.Clock.today()

  setup %{conn: conn} do
    world = base_world(name: "Rules API")
    security = create_security!(name: "Helios Solar Systems SE", ticker: "HSS")
    %{conn: api_conn(conn), world: world, security: security}
  end

  defp weight_cap(security) do
    %{
      "subject_type" => "security",
      "security_id" => security.id,
      "measure" => "weight",
      "kind" => "cap",
      "threshold" => "10",
      "severity" => "hard",
      "note" => "one name never above a tenth"
    }
  end

  # A cap in force for thirty days.
  defp past_cap!(world, security, name) do
    start = Date.add(today(), -30)
    version = Map.put(weight_cap(security), "valid_from", start)
    policy_rule!(world, name, version, today: start)
  end

  # User story (FR-43, ADR-0049 §8, §9):
  # As the operator's agent,
  # I want to write the operator's cap as a rule over the JSON API and read
  # it back,
  # so that the next scheduled run reads the standard from the instance
  # instead of from its prompt.
  #
  # Acceptance criteria:
  # - POST creates the rule with its first version and answers 201; the
  #   thresholds come back as Decimal strings and the closed sets as strings.
  # - The write is journaled under the API token.
  # - The list read returns the rule with its status and the version in
  #   force; the show read returns its whole version history.
  # - The list's rules_note calls a rule a stored standard, not the
  #   operator's, and names the audit journal as where its author is read
  #   (E25 S7, G30; T-8).
  test "creates, lists and shows a rule", %{conn: conn, world: world, security: security} do
    %{"data" => created} =
      conn
      |> post("/api/v1/portfolios/#{world.portfolio.id}/policy_rules", %{
        "rule" => %{"name" => "Single name at most 10 %", "version" => weight_cap(security)}
      })
      |> json_response(201)

    assert created["name"] == "Single name at most 10 %"
    assert created["status"] == "in_force"
    assert created["view_id"] == nil
    version = created["version_in_force"]
    assert version["threshold"] == "10"
    assert version["measure"] == "weight"
    assert version["subject_type"] == "security"
    assert version["security_id"] == security.id
    assert version["severity"] == "hard"
    assert version["valid_from"] == Date.to_iso8601(today())
    assert version["valid_until"] == nil

    assert [%{actor_type: :api_token_rw} | _] = Journal.list_entries(resource_type: "policy_rule")

    list = api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules")

    assert [row] = list["rules"]
    assert row["id"] == created["id"]
    assert list["as_of"] == Date.to_iso8601(today())

    refute list["rules_note"] =~ "operator's"

    for words <- ["A rule is a stored standard", "the audit journal", "never an action"],
        do: assert(list["rules_note"] =~ words)

    shown = api_data("/api/v1/policy_rules/#{created["id"]}")

    assert [%{"threshold" => "10"}] = shown["versions"]
  end

  # User story (E25 S7, G30, the author half; T-8):
  # As the operator whose agent writes rules with its API token,
  # I want every version in the rules read and every finding to say who
  # wrote it,
  # so that the agent reads, and I can check, which lines are its own
  # without the journal.
  #
  # Acceptance criteria:
  # - A version created or added over the API reads author "agent", whatever
  #   the body says; one saved on the Risk page reads "operator".
  # - The list read carries author on version_in_force and next_version, the
  #   show read on every version, oldest first.
  # - A finding carries author, the author of the version in force.
  test "versions and findings carry the author the write's actor decided",
       %{conn: conn, world: world, security: security} do
    rule = policy_rule!(world, "Cap", weight_cap(security))

    %{"data" => added} =
      conn
      |> post("/api/v1/policy_rules/#{rule.id}/versions", %{
        "version" =>
          weight_cap(security)
          |> Map.put("threshold", "12")
          |> Map.put("valid_from", Date.to_iso8601(Date.add(today(), 1)))
          |> Map.put("author", "operator")
      })
      |> json_response(201)

    assert added["author"] == "agent"

    %{"data" => created} =
      conn
      |> post("/api/v1/portfolios/#{world.portfolio.id}/policy_rules", %{
        "rule" => %{
          "name" => "Written by the agent",
          "version" => Map.put(weight_cap(security), "author", "operator")
        }
      })
      |> json_response(201)

    assert created["version_in_force"]["author"] == "agent"

    list = api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules")

    by_id = Map.new(list["rules"], &{&1["id"], &1})
    assert by_id[rule.id]["version_in_force"]["author"] == "operator"
    assert by_id[rule.id]["next_version"]["author"] == "agent"

    shown = api_data("/api/v1/policy_rules/#{rule.id}")
    assert Enum.map(shown["versions"], & &1["author"]) == ["operator", "agent"]

    findings = api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_findings")

    authors = Map.new(findings["findings"], &{&1["rule_id"], &1["author"]})
    assert authors == %{rule.id => "operator", created["id"] => "agent"}
  end

  # Acceptance criteria (ADR-0049 §4, §8):
  # - POST .../versions is the edit: it adds a version from today and the
  #   previous one is closed the day before, both readable.
  # - POST .../retire ends the version in force — yesterday, or tonight when
  #   it only started today; the default list no longer shows a retired
  #   rule, include_retired=true does, and retiring it again is a 409.
  # - A rule whose version has been in force cannot be deleted: 409 naming
  #   the remedy.
  test "edits by version, retires, and refuses to delete a rule in force",
       %{conn: conn, world: world, security: security} do
    rule = past_cap!(world, security, "Cap")

    %{"data" => added} =
      conn
      |> post("/api/v1/policy_rules/#{rule.id}/versions", %{
        "version" => Map.put(weight_cap(security), "threshold", "12")
      })
      |> json_response(201)

    assert added["threshold"] == "12"

    shown = api_data("/api/v1/policy_rules/#{rule.id}")
    assert [first, second] = shown["versions"]
    assert first["valid_until"] == Date.to_iso8601(Date.add(today(), -1))
    assert second["valid_from"] == Date.to_iso8601(today())

    %{"errors" => %{"detail" => detail}} =
      conn |> delete("/api/v1/policy_rules/#{rule.id}") |> json_response(409)

    assert detail =~ "retire"

    # The version in force started today, so retiring it ends it tonight: a
    # version that has been the standard is never shortened to nothing.
    %{"data" => same_day} =
      conn |> post("/api/v1/policy_rules/#{rule.id}/retire", %{}) |> json_response(200)

    assert List.last(same_day["versions"])["valid_until"] == Date.to_iso8601(today())

    older = past_cap!(world, security, "Older cap")

    conn |> post("/api/v1/policy_rules/#{older.id}/retire", %{}) |> json_response(200)

    %{"rules" => listed} = api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules")

    refute Enum.any?(listed, &(&1["id"] == older.id))

    %{"rules" => with_retired} =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules?include_retired=true")

    assert %{"status" => "retired"} = Enum.find(with_retired, &(&1["id"] == older.id))

    %{"errors" => %{"detail" => again}} =
      conn |> post("/api/v1/policy_rules/#{older.id}/retire", %{}) |> json_response(409)

    assert again =~ "already retired"
  end

  # Acceptance criteria (ADR-0049 §4, §9):
  # - as_of= reads the standard in force on a past date.
  # - view= narrows the list to one evaluation context.
  test "reads the standard in force on a date, and per context",
       %{world: world, security: security} do
    rule = past_cap!(world, security, "Cap")

    {:ok, _} =
      PolicyRules.add_version(
        Actor.owner_ui(),
        rule,
        Map.put(weight_cap(security), "threshold", "12")
      )

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Kern #{System.unique_integer([:positive])}"})

    _scoped =
      policy_rule!(
        world,
        "Cash floor in the core",
        %{
          "subject_type" => "cash",
          "measure" => "weight",
          "kind" => "floor",
          "threshold" => "5",
          "severity" => "warn"
        },
        view_id: view.id
      )

    past = Date.to_iso8601(Date.add(today(), -10))

    %{"rules" => rules} =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules?as_of=#{past}")

    assert [%{"version_in_force" => %{"threshold" => "10"}}] =
             Enum.filter(rules, &(&1["id"] == rule.id))

    %{"rules" => [scoped]} =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules?view=#{view.id}")

    assert scoped["view_id"] == view.id
  end

  # Acceptance criteria (ADR-0049 §8, the error contract):
  # - A predicate that does not fit its measure is a 422 naming the field
  #   under "version".
  # - A malformed as_of, include_retired, view, limit or since is a 422
  #   naming the parameter; an unknown portfolio or rule is a 404.
  test "answers the error contract", %{conn: conn, world: world, security: security} do
    %{"errors" => %{"version" => %{"window" => [_ | _]}}} =
      conn
      |> post("/api/v1/portfolios/#{world.portfolio.id}/policy_rules", %{
        "rule" => %{
          "name" => "Vol",
          "version" => %{
            "subject_type" => "basis",
            "measure" => "volatility",
            "kind" => "cap",
            "threshold" => "15",
            "severity" => "warn"
          }
        }
      })
      |> json_response(422)

    %{"errors" => %{"name" => [_ | _]}} =
      conn
      |> post("/api/v1/portfolios/#{world.portfolio.id}/policy_rules", %{
        "rule" => %{"name" => "", "version" => weight_cap(security)}
      })
      |> json_response(422)

    for {param, value} <- [
          {"as_of", "yesterday"},
          {"include_retired", "maybe"},
          {"view", "abc"},
          {"limit", "-1"},
          {"since", "whenever"}
        ] do
      %{"errors" => errors} =
        conn
        |> get("/api/v1/portfolios/#{world.portfolio.id}/policy_rules?#{param}=#{value}")
        |> json_response(422)

      assert Map.has_key?(errors, param), "expected #{param} to be named, got #{inspect(errors)}"
    end

    conn |> get("/api/v1/portfolios/999999999/policy_rules") |> json_response(404)
    conn |> get("/api/v1/policy_rules/999999999") |> json_response(404)
    conn |> post("/api/v1/policy_rules/999999999/retire", %{}) |> json_response(404)

    conn
    |> post("/api/v1/portfolios/999999999/policy_rules", %{
      "rule" => %{"name" => "x", "version" => weight_cap(security)}
    })
    |> json_response(404)
  end

  # User story (ADR-0049 §8 — referenced objects are protected):
  # As the operator's agent cleaning up the catalog,
  # I want a delete that would leave a rule without its subject refused with
  # the rules named,
  # so that I learn which standard reads the object instead of meeting a
  # 500 or an unexplained "referenced by existing records".
  #
  # Acceptance criteria:
  # - Deleting a security, a category, a classification or a view a rule
  #   version (or a rule's context) references answers 409.
  # - The answer names the rules (id, name, status) and states the remedy:
  #   a rule that has been in force keeps its subject as part of its history;
  #   retiring stops its evaluation, and only a rule never in force is deleted.
  # - The detail names each rule by its id and status, never by its stored
  #   name, which travels in errors.policy_rules (#965; ADR-0054 §4).
  test "deleting what a rule reads is a 409 naming the rules",
       %{conn: conn, world: world, security: security} do
    {:ok, tree} =
      Portfolixir.Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, fixed} =
      Portfolixir.Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Fixed income"
      })

    # A child: deleting its parent would delete it too (closing act, both
    # hunters — the parent's delete answered 422 without the rules' names).
    {:ok, bonds} =
      Portfolixir.Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        parent_id: fixed.id,
        name: "Bonds"
      })

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{
        name: "Spekulativ #{System.unique_integer([:positive])}"
      })

    security_rule = policy_rule!(world, "Single name at most 10 %", weight_cap(security))

    category_rule =
      policy_rule!(world, "Bonds in band", %{
        "subject_type" => "category",
        "classification_id" => tree.id,
        "category_id" => bonds.id,
        "measure" => "drift",
        "kind" => "band",
        "lower" => "-3",
        "upper" => "3",
        "severity" => "warn"
      })

    view_rule =
      policy_rule!(
        world,
        "Cash floor in the view",
        %{
          "subject_type" => "cash",
          "measure" => "weight",
          "kind" => "floor",
          "threshold" => "5",
          "severity" => "warn"
        },
        view_id: view.id
      )

    for {path, rule} <- [
          {"/api/v1/securities/#{security.id}", security_rule},
          {"/api/v1/classifications/#{tree.id}/categories/#{bonds.id}", category_rule},
          {"/api/v1/classifications/#{tree.id}/categories/#{fixed.id}", category_rule},
          {"/api/v1/classifications/#{tree.id}", category_rule},
          {"/api/v1/views/#{view.id}", view_rule}
        ] do
      %{"errors" => errors} = conn |> delete(path) |> json_response(409)

      assert [%{"id" => id, "name" => name, "status" => "in_force"}] = errors["policy_rules"],
             "expected #{path} to name the rule, got #{inspect(errors)}"

      assert id == rule.id
      assert name == rule.name
      assert errors["detail"] =~ "is read by 1 policy rule(s): ##{rule.id} (in_force). "
      refute errors["detail"] =~ rule.name
      assert errors["detail"] =~ "retire"
    end

    assert Portfolixir.Catalog.get_security(security.id)
    assert Buckets.get_view(view.id)
  end

  # Acceptance criteria (ADR-0049 §8; FR-38 row delta):
  # - Retiring on a named day ends the version in force that day; a malformed
  #   day, or one before yesterday, is a 422 on `valid_until` and nothing ends.
  # - `since=` returns a rule whose own row is older than the cut when one of
  #   its versions changed after it — a new version is a change to the rule.
  test "retires on a named day and reads a rule's new version as a change",
       %{conn: conn, world: world, security: security} do
    ending = past_cap!(world, security, "Ends on a named day")

    for {bad, message} <- [
          {"soon", "is invalid"},
          {Date.to_iso8601(Date.add(today(), -5)), "cannot be before"}
        ] do
      %{"errors" => errors} =
        conn
        |> post("/api/v1/policy_rules/#{ending.id}/retire", %{"valid_until" => bad})
        |> json_response(422)

      assert Enum.any?(errors["valid_until"], &(&1 =~ message))
    end

    day = Date.add(today(), 5)

    %{"data" => retired} =
      conn
      |> post("/api/v1/policy_rules/#{ending.id}/retire", %{"valid_until" => Date.to_iso8601(day)})
      |> json_response(200)

    assert [%{"valid_until" => until}] = retired["versions"]
    assert until == Date.to_iso8601(day)

    edited = past_cap!(world, security, "Gets a new version")
    untouched = past_cap!(world, security, "Stays as it is")
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -3 * 86_400, :second)

    # Test-only clock control, as the delta-read tests do: backdate the rows
    # under a transaction-local journal actor so the cut falls between them.
    Portfolixir.Repo.query!(
      "SELECT set_config('portfolixir.journal_actor', 'test_backdate', true)"
    )

    Portfolixir.Repo.query!("UPDATE policy_rules SET updated_at = $1", [old])
    Portfolixir.Repo.query!("UPDATE policy_rule_versions SET updated_at = $1", [old])

    conn
    |> post("/api/v1/policy_rules/#{edited.id}/versions", %{
      "version" => Map.put(weight_cap(security), "threshold", "12")
    })
    |> json_response(201)

    cut = Date.to_iso8601(Date.add(today(), -1))

    %{"rules" => delta} =
      api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_rules?since=#{cut}")

    ids = Enum.map(delta, & &1["id"])
    assert edited.id in ids
    refute untouched.id in ids
  end

  # User story (#872, ADR-0049 §4 and §8 as amended by the Sprint 16 plan D-6):
  # As the operator's agent,
  # I want to rename a rule over the API,
  # so that a rule whose line was raised can say so without being retired —
  # retiring and re-creating it would split the history the rule exists to
  # keep.
  #
  # Acceptance criteria:
  # - PATCH /api/v1/policy_rules/:id with a name answers 200 with the rule and
  #   its versions, unchanged in number and content; the rename is journaled
  #   under the token with the previous name.
  # - Only the name is read, as on PATCH /api/v1/plans/:id. A predicate field,
  #   a version, or the context in the same body is refused 422 naming each
  #   such field and where it belongs, and nothing is written; any other key
  #   is ignored.
  # - A retired rule can be renamed. A blank, missing or non-text name is 422
  #   on name; an unknown or malformed id is 404.
  test "renames a rule outside the versioning", %{conn: conn, world: world, security: security} do
    rule = past_cap!(world, security, "Single name at most 8 %")

    before = api_data("/api/v1/policy_rules/#{rule.id}")

    %{"data" => renamed} =
      conn
      |> patch("/api/v1/policy_rules/#{rule.id}", %{
        "name" => "Single name at most 10 %",
        "status" => "retired",
        # An author in a body is ignored, on a rename as on every write
        # (E25 S7, G30): the actor decides it (closing-act finding CR-5).
        "author" => "agent"
      })
      |> json_response(200)

    assert renamed["id"] == rule.id
    assert renamed["name"] == "Single name at most 10 %"
    assert renamed["status"] == "in_force"
    assert renamed["view_id"] == nil
    assert renamed["versions"] == before["versions"]

    assert [%{actor_type: :api_token_rw, operation: :update} = entry | _] =
             Journal.list_entries(resource_type: "policy_rule")

    assert entry.before["name"] == "Single name at most 8 %"
    assert entry.after["name"] == "Single name at most 10 %"

    # The predicate and the context are not a rename's: named, nothing written.
    %{"errors" => errors} =
      conn
      |> patch("/api/v1/policy_rules/#{rule.id}", %{
        "name" => "Changed twice",
        "threshold" => "12",
        "version" => %{"threshold" => "12"},
        "view_id" => 7
      })
      |> json_response(422)

    assert [threshold_error] = errors["threshold"]
    assert threshold_error =~ "POST /api/v1/policy_rules/#{rule.id}/versions"
    assert [_] = errors["version"]
    assert [view_error] = errors["view_id"]
    assert view_error =~ "context"
    refute Map.has_key?(errors, "name")

    unchanged = api_data("/api/v1/policy_rules/#{rule.id}")
    assert unchanged["name"] == "Single name at most 10 %"
    assert unchanged["versions"] == before["versions"]

    # Retired, the rule is still renamable.
    conn |> post("/api/v1/policy_rules/#{rule.id}/retire", %{}) |> json_response(200)

    %{"data" => retired} =
      conn
      |> patch("/api/v1/policy_rules/#{rule.id}", %{"name" => "Old single-name cap"})
      |> json_response(200)

    assert retired["name"] == "Old single-name cap"
    assert retired["status"] == "retired"

    %{"errors" => %{"name" => [_ | _]}} =
      conn |> patch("/api/v1/policy_rules/#{rule.id}", %{"name" => "  "}) |> json_response(422)

    %{"errors" => %{"name" => [_ | _]}} =
      conn |> patch("/api/v1/policy_rules/#{rule.id}", %{}) |> json_response(422)

    %{"errors" => %{"name" => [_ | _]}} =
      conn |> patch("/api/v1/policy_rules/#{rule.id}", %{"name" => 42}) |> json_response(422)

    conn |> patch("/api/v1/policy_rules/999999999", %{"name" => "x"}) |> json_response(404)
    conn |> patch("/api/v1/policy_rules/abc", %{"name" => "x"}) |> json_response(404)

    # The S3/S4/D review round (LD-2): the rule's own read shape carries its
    # versions too; sent back with a new name, they are refused the same way
    # rather than silently dropped.
    %{"errors" => errors} =
      conn
      |> patch("/api/v1/policy_rules/#{rule.id}", %{
        "name" => "Read shape sent back",
        "version_in_force" => %{"threshold" => "12"},
        "next_version" => nil,
        "versions" => []
      })
      |> json_response(422)

    for key <- ["version_in_force", "next_version", "versions"] do
      assert [message] = errors[key], key
      assert message =~ "POST /api/v1/policy_rules/#{rule.id}/versions"
    end

    assert PolicyRules.get_rule(rule.id).name == "Old single-name cap"
  end

  # Closing-act finding CR-5: the fields a rename refuses are derived from the
  # version schema, so a column added to the version is refused too, whether
  # anyone meant it or not. The body holds every column of the schema, so a
  # new one fails this test until someone decides whether a rename refuses it;
  # an author is ignored, as on every write.
  test "a rename refuses the predicate and period fields of a version, and no others",
       %{conn: conn, world: world, security: security} do
    rule = policy_rule!(world, "Single name at most 10 %", weight_cap(security))

    body =
      for field <- PolicyRuleVersion.__schema__(:fields),
          into: %{"name" => "Renamed"},
          do: {to_string(field), "synthetic"}

    %{"errors" => errors} =
      conn |> patch("/api/v1/policy_rules/#{rule.id}", body) |> json_response(422)

    assert errors |> Map.keys() |> Enum.sort() ==
             ~w(category_id classification_id kind lower measure note security_id severity
                subject_type subject_view_id threshold upper valid_from valid_until window)

    assert PolicyRules.get_rule(rule.id).name == "Single name at most 10 %"
  end

  # User story (security review 2026-10-12, H14; T-16):
  # As the operator whose agent can rename my rules with its token,
  # I want the rule and its finding to say who gave the rule its name, apart
  # from the version's author,
  # so that a later agent session does not read the agent's label beside my
  # authorship.
  #
  # Acceptance criteria:
  # - After a token's rename the rule reads name_author "agent" and its
  #   finding rule_name_author "agent", whatever the body said; the version
  #   and the finding's author stay the operator's.
  # - After the operator's own rename both read "operator" again.
  test "the rule and its finding name who gave the rule its name",
       %{conn: conn, world: world, security: security} do
    start = Date.add(today(), -3)
    deposit!(world, "1000", start)
    buy!(world, security, quantity: "5", price: "100", date: start)
    put_quote!(security, start, "100")
    rule = policy_rule!(world, "Single name at most 10 %", weight_cap(security))

    reads = fn ->
      shown = api_data("/api/v1/policy_rules/#{rule.id}")

      %{"findings" => [finding]} =
        api_data("/api/v1/portfolios/#{world.portfolio.id}/policy_findings")

      %{
        rule: {shown["name"], shown["name_author"]},
        versions: Enum.map(shown["versions"], & &1["author"]),
        finding: {finding["rule_name"], finding["rule_name_author"]},
        finding_author: finding["author"]
      }
    end

    named = fn name, author ->
      %{
        rule: {name, author},
        versions: ["operator"],
        finding: {name, author},
        finding_author: "operator"
      }
    end

    assert reads.() == named.("Single name at most 10 %", "operator")

    body = %{"name" => "Named by a token", "name_author" => "operator", "author" => "operator"}
    conn |> patch("/api/v1/policy_rules/#{rule.id}", body) |> json_response(200)
    assert reads.() == named.("Named by a token", "agent")

    {:ok, _renamed} =
      PolicyRules.rename_rule(Actor.owner_ui(), rule, %{"name" => "Named by the operator"})

    assert reads.() == named.("Named by the operator", "operator")
  end
end
