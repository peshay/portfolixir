defmodule PortfolixirWeb.ApiV1ClassificationsTest do
  # The classification and category routes: what a refused write answers.
  # Which parents, positions and texts are refused varies in
  # classifications/category_parent_test.exs and
  # classifications/category_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [category!: 2, category!: 3, tree!: 1]
  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  @routes "/api/v1/classifications"

  setup do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    %{tree: tree, core: core, below: category!(tree, "Below", parent_id: core.id)}
  end

  # User story (E25 S4, F11, #889; #940):
  # As the agent arranging a classification tree over the API,
  # I want a category that would loop the tree, cross classifications or
  # break a bound answered with a field error that says why,
  # so that my write cannot leave a tree every read has to walk forever, and
  # I learn the bound from the refusal, as the screen's operator does.
  test "a refused category answers 422 on its field and stores nothing", world do
    %{tree: tree, core: core, below: below} = world
    foreign = category!(tree!("Other"), "Foreign")
    base = "#{@routes}/#{tree.id}/categories"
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
  test "each route takes a position the database holds, and answers 422 for one it cannot",
       %{tree: tree, core: core} do
    categories = "#{@routes}/#{tree.id}/categories"

    routes = [
      {:post, @routes, "classification", %{"name" => "Satellite"}},
      {:patch, "#{@routes}/#{tree.id}", "classification", %{}},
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
