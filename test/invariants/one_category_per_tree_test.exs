defmodule Portfolixir.Invariants.OneCategoryPerTreeTest do
  use Portfolixir.DataCase, async: true

  # The gate it backs, as registered in scope_b7_gate_registry_test.exs:
  #   gate:gated.partial_weight_classifications
  #
  # User story:
  # As the operator who reads an allocation as a plain sum of positions,
  # I want the database to hold a security in at most one category of a tree
  # and no share of it,
  # so that a security split over several categories by weight cannot arrive as
  # a column or a table before the decision AGENTS.md asks for is taken.
  #
  # Acceptance criteria:
  # - An assignment is a security, a tree and a category, each required, and no
  #   further value; a unique index holds one per security and tree.
  # - Every other table that names a security beside a category or a tree is
  #   listed with what it says about the two, and none of them assigns.
  # - Every stored weight is listed with what it weighs, and none weighs a
  #   security's place in a tree.
  # - The check refuses a weight on the assignment, a second assignment per tree
  #   and a new table or column of that kind (self-test).

  @assignments "security_category_assignments"

  # `table => what it says`, for a table with both a security and a category or
  # a tree.
  @other_links %{
    "portfolio_targets" =>
      "a target the operator sets for a category, or for one security under it (ADR-0008): " <>
        "what the portfolio should hold, not where the security belongs",
    "policy_rule_versions" => "a rule's subject: one security, or one category (ADR-0049)",
    "news_feeds" => "what a feed is about: one security, or one category (ADR-0056)",
    "news_items" => "what a news item was filed under: one security, or one category (ADR-0056)",
    "news_clusters" => "what a story was filed under: one security, or one category (ADR-0056)"
  }

  # `table.column => what it weighs`.
  @weights %{
    "portfolio_targets.target_weight" => "a category's target share of the portfolio",
    "portfolio_target_plans.cash_target_weight" => "cash's target share of the portfolio"
  }

  test "a security stands in one category of a tree, and no share of it is stored" do
    assert problems(schema()) == [],
           "Partial-weight classifications need their own decision first (AGENTS.md, Hard " <>
             "Rules):\n" <> Enum.join(problems(schema()), "\n")

    for {entry, meaning} <- Map.merge(@other_links, @weights),
        do: assert(String.length(meaning) > 20, entry)
  end

  test "a weight, a second place in a tree and a further link are refused" do
    today = schema()

    for {changed, problem} <- [
          {put_in(today.columns[@assignments]["part"], "YES"),
           "security_category_assignments: a security, a tree and a category, nothing else"},
          {put_in(today.columns[@assignments]["classification_id"], "YES"),
           "security_category_assignments: a security, a tree and a category, nothing else"},
          {%{today | unique: []},
           "security_category_assignments: no index holds one category per security and tree"},
          {%{today | unique: [~w(category_id classification_id security_id)]},
           "security_category_assignments: no index holds one category per security and tree"},
          {put_in(today.links["security_exposures"], ~w(classification_categories securities)),
           "security_exposures: links a security to a category or a tree, not listed"},
          {put_in(today.links["security_mix"], ~w(classifications securities)),
           "security_mix: links a security to a category or a tree, not listed"},
          {put_in(today.columns["securities"]["category_weights"], "YES"),
           "securities.category_weights: a stored weight, not listed"},
          {%{today | links: Map.delete(today.links, "news_feeds")},
           "news_feeds: listed, links the two no longer"}
        ] do
      assert problems(changed) == [problem]
    end
  end

  # What the check reads of the database: every column with whether it may be
  # empty, the unique indexes of the assignments that hold for every row, and the
  # tables each table points at.
  defp schema do
    columns =
      for [table, column, nullable] <-
            rows("""
            SELECT table_name, column_name, is_nullable FROM information_schema.columns
            WHERE table_schema = current_schema()
            """),
          reduce: %{},
          do: (tables ->
                 Map.update(tables, table, %{column => nullable}, &Map.put(&1, column, nullable)))

    unique =
      for [names] <-
            rows("""
            SELECT array_agg(a.attname::text ORDER BY a.attname)
            FROM pg_index i
            JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY (i.indkey)
            WHERE i.indrelid = '#{@assignments}'::regclass
              AND i.indisunique AND i.indisvalid AND i.indpred IS NULL
              AND NOT i.indisprimary
            GROUP BY i.indexrelid
            """),
          do: names

    links =
      for [table, targets] <-
            rows("""
            SELECT conrelid::regclass::text, array_agg(DISTINCT confrelid::regclass::text)
            FROM pg_constraint
            WHERE contype = 'f' AND connamespace = current_schema()::regnamespace
            GROUP BY conrelid
            """),
          into: %{},
          do: {table, targets}

    %{columns: columns, unique: unique, links: links}
  end

  defp rows(sql), do: Repo.query!(sql).rows

  defp problems(%{columns: columns, unique: unique, links: links}) do
    linking =
      for {table, targets} <- links,
          table != @assignments,
          "securities" in targets,
          Enum.any?(~w(classification_categories classifications), &(&1 in targets)),
          do: table

    weights =
      for {table, names} <- columns,
          {name, _nullable} <- names,
          name =~ ~r/weight|share|percent|exposure|proportion/,
          do: "#{table}.#{name}"

    assignment =
      Map.new(
        ~w(id security_id classification_id category_id inserted_at updated_at),
        &{&1, "NO"}
      )

    [
      {columns[@assignments] != assignment,
       "#{@assignments}: a security, a tree and a category, nothing else"},
      {~w(classification_id security_id) not in unique,
       "#{@assignments}: no index holds one category per security and tree"}
    ]
    |> Enum.flat_map(fn {wrong?, problem} -> if wrong?, do: [problem], else: [] end)
    |> Kernel.++(
      unlisted(linking, @other_links, "links a security to a category or a tree, not listed")
    )
    |> Kernel.++(unlisted(Map.keys(@other_links), linking, "listed, links the two no longer"))
    |> Kernel.++(unlisted(weights, @weights, "a stored weight, not listed"))
    |> Kernel.++(unlisted(Map.keys(@weights), weights, "listed, stored no longer"))
  end

  defp unlisted(found, listed, problem) when is_map(listed),
    do: unlisted(found, Map.keys(listed), problem)

  defp unlisted(found, listed, problem),
    do: Enum.map(found -- listed, &"#{&1}: #{problem}")
end
