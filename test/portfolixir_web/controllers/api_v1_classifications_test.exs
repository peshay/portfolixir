defmodule PortfolixirWeb.ApiV1ClassificationsTest do
  # The classification trees over the API: read, built, changed in place,
  # assigned to and deleted, and what a refused write answers. Which parents,
  # positions and texts are refused varies in
  # classifications/category_parent_test.exs and
  # classifications/category_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [category!: 2, category!: 3, create_security!: 1, tree!: 1]

  import PortfolixirWeb.ConnCase,
    only: [api_data: 1, api_errors: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Classifications

  @trees "/api/v1/classifications"

  # The data of a write that must answer `status`.
  defp written(method, path, body, status \\ 200),
    do: method |> api_request(path, body) |> json_response(status) |> Map.fetch!("data")

  defp deleted(path), do: :delete |> api_request(path) |> json_response(200) |> Map.fetch!("data")

  # User story:
  # As an API client (and the LLM behind it),
  # I want to read classification trees and build custom ones with assignments,
  # so that securities can be organised like folders, alongside the locked
  # built-in asset-class and currency trees.
  test "lists built-in classifications and manages custom trees" do
    Classifications.ensure_builtins()
    security = create_security!(name: "Arbolia", currency: "USD")

    asset = Enum.find(api_data(@trees), &(&1["key"] == "asset_class"))
    assert asset["built_in"] == true
    assert Enum.any?(asset["categories"], &(&1["key"] == "equity"))

    tree = written(:post, @trees, %{"classification" => %{"name" => "My Strategy"}}, 201)
    refute tree["built_in"]

    core = %{"category" => %{"name" => "Core", "color" => "#7C3AED"}}
    category = written(:post, "#{@trees}/#{tree["id"]}/categories", core, 201)
    assert category["color"] == "#7c3aed"

    slot = %{"security_id" => security.id, "category_id" => category["id"]}
    assignment = written(:put, "#{@trees}/#{tree["id"]}/assignments", slot)
    assert assignment["category_id"] == category["id"]

    # Built-in trees reject structural edits.
    locked =
      :post
      |> api_request("#{@trees}/#{asset["id"]}/categories", %{"category" => %{"name" => "Nope"}})
      |> json_response(422)

    assert locked["errors"]["detail"] =~ "built-in"
  end

  # User story (ADR-0054, amendment of 2027-01-01, point 3):
  # As the agent looking for the id of a tree or a category,
  # I want the trees with how many securities each category holds,
  # so that a name does not cost me a row per security and tree.
  #
  # Acceptance criteria:
  # - assignments=count leaves the assignments out and answers
  #   assignment_count on every category (its own rows, not its children's)
  #   and on the tree.
  # - assignments=all is the answer without the parameter; any other value is
  #   a 422 naming it.
  test "answers how many securities a category holds in place of the rows, when asked" do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    inner = category!(tree, "Inner", parent_id: core.id)
    empty = category!(tree, "Empty")

    for {name, category} <- [{"Alpha", core}, {"Beta", core}, {"Gamma", inner}] do
      security = create_security!(name: name)

      written(:put, "#{@trees}/#{tree.id}/assignments", %{
        "security_id" => security.id,
        "category_id" => category.id
      })
    end

    mine = fn path -> Enum.find(api_data(path), &(&1["id"] == tree.id)) end
    rows = mine.(@trees)
    counted = mine.(@trees <> "?assignments=count")

    assert length(rows["assignments"]) == 3
    refute Map.has_key?(rows, "assignment_count")
    assert mine.(@trees <> "?assignments=all") == rows

    assert counted["assignment_count"] == 3
    refute Map.has_key?(counted, "assignments")

    assert Map.new(counted["categories"], &{&1["id"], &1["assignment_count"]}) ==
             %{core.id => 2, inner.id => 1, empty.id => 0}

    assert Map.drop(counted, ["assignment_count", "categories"]) ==
             Map.drop(rows, ["assignments", "categories"])

    assert %{"assignments" => ["must be all or count"]} = api_errors(@trees <> "?assignments=few")
  end

  # User story:
  # As an API/MCP client refining a taxonomy,
  # I want to update and delete classifications and categories and bulk-assign
  # securities, so that I can maintain trees in place rather than only create.
  test "updates, bulk-assigns and deletes custom classification trees" do
    alpha = create_security!(name: "Alpha", ticker: "ALP")
    beta = create_security!(name: "Beta", ticker: "BET")

    tree = written(:post, @trees, %{"classification" => %{"name" => "Strategy"}}, 201)
    path = "#{@trees}/#{tree["id"]}"

    [parent, child] =
      for name <- ["Equity", "Core"],
          do: written(:post, "#{path}/categories", %{"category" => %{"name" => name}}, 201)

    # The tree's own fields, changed in place.
    renamed = %{"name" => "Strategy v2", "description" => "Core/satellite"}

    assert %{"name" => "Strategy v2", "description" => "Core/satellite"} =
             written(:patch, path, %{"classification" => renamed})

    # A category's: its description, its color and the category it stands under.
    moved = %{
      "description" => "Core holdings",
      "color" => "#2563EB",
      "parent_id" => parent["id"]
    }

    recolored = written(:patch, "#{path}/categories/#{child["id"]}", %{"category" => moved})
    assert Map.take(recolored, Map.keys(moved)) == %{moved | "color" => "#2563eb"}

    # The first assignment says it is new, one after a bulk move that it moved.
    slot = %{"security_id" => alpha.id, "category_id" => child["id"]}
    assert written(:put, "#{path}/assignments", slot)["status"] == "created"

    both = %{"category_id" => parent["id"], "security_ids" => [alpha.id, beta.id]}
    assert written(:put, "#{path}/assignments/bulk", both)["assigned"] == 2

    again = written(:put, "#{path}/assignments", slot)
    assert {again["status"], again["previous_category_id"]} == {"moved", parent["id"]}

    # A category goes with its assignments, a tree with everything in it.
    assert deleted("#{path}/categories/#{child["id"]}") == %{"deleted" => true}
    assert deleted(path) == %{"deleted" => true}
  end

  # User story (E25 S4, F11, #889; #940):
  # As the agent arranging a classification tree over the API,
  # I want a category that would loop the tree, cross classifications or
  # break a bound answered with a field error that says why,
  # so that my write cannot leave a tree every read has to walk forever, and
  # I learn the bound from the refusal, as the screen's operator does.
  test "a refused category answers 422 on its field and stores nothing" do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    below = category!(tree, "Below", parent_id: core.id)
    foreign = category!(tree!("Other"), "Foreign")
    base = "#{@trees}/#{tree.id}/categories"
    mark = journal_mark()

    for {method, path, category, errors} <- [
          {:patch, "#{base}/#{core.id}", %{"parent_id" => below.id},
           %{"parent_id" => ["would make the category its own ancestor"]}},
          {:post, base, %{"name" => "New", "parent_id" => foreign.id},
           %{"parent_id" => ["must belong to the same classification"]}},
          {:post, base, %{"name" => String.duplicate("a", 256)},
           %{"name" => ["should be at most 255 character(s)"]}}
        ] do
      answer = json_response(api_request(method, path, %{"category" => category}), 422)
      assert {category, answer} == {category, %{"errors" => errors}}
    end

    assert entries_since(mark) == []
  end

  # User story (security review 2026-10-12, H31):
  # As the agent ordering classifications and categories over the API,
  # I want a position the database cannot hold answered with a field error,
  # so that I learn the bound instead of meeting a server error.
  test "each route takes a position the database holds, and answers 422 for one it cannot" do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    categories = "#{@trees}/#{tree.id}/categories"

    routes = [
      {:post, @trees, "classification", %{"name" => "Satellite"}},
      {:patch, "#{@trees}/#{tree.id}", "classification", %{}},
      {:post, categories, "category", %{"name" => "Edge"}},
      {:patch, "#{categories}/#{core.id}", "category", %{}}
    ]

    write = fn {method, path, resource, attrs}, position ->
      api_request(method, path, %{resource => Map.put(attrs, "position", position)})
    end

    mark = journal_mark()

    for route <- routes do
      errors = %{"position" => ["must be less than or equal to 2147483647"]}
      answer = json_response(write.(route, 2_147_483_648), 422)
      assert {route, answer} == {route, %{"errors" => errors}}
    end

    assert entries_since(mark) == []

    for {method, _path, _resource, _attrs} = route <- routes do
      status = if method == :post, do: 201, else: 200
      answer = json_response(write.(route, 2_147_483_647), status)
      assert {route, answer["data"]["position"]} == {route, 2_147_483_647}
    end
  end
end
