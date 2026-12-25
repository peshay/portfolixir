defmodule PortfolixirWeb.ApiV1DryRunDeleteTest do
  # Sprint 25 X1 (#894, idea F21; plan D-4): DELETE of a classification, a
  # category and a view takes dry_run=true, which answers what the delete
  # would remove, or the refusal it would answer, and writes nothing. That
  # the rows named are the rows removed is dry_run_delete_test.exs's.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Portfolixir.CascadeWorld, only: [cascade_world!: 0]
  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [policy_rule!: 3, policy_rule!: 4]
  import PortfolixirWeb.ConnCase, only: [api_request: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Repo

  defp tree_path(t), do: "/api/v1/classifications/#{t.tree.id}"
  defp category_path(t), do: tree_path(t) <> "/categories/#{t.root.id}"
  defp view_path(t), do: "/api/v1/views/#{t.view.id}"

  # User story (X1, #894):
  # As the operator's agent about to delete a classification, a category or
  # a view over the API,
  # I want DELETE with dry_run=true to answer what the delete would remove,
  # so that I can tell the operator before anything goes.
  #
  # Acceptance criteria:
  # - 200 with data {dry_run: true, would_remove: {kind: {count, ids}}}, one
  #   entry per kind the delete reaches, also where the delete itself
  #   answers 204.
  # - Nothing is written: every table and the journal are as before.
  # - The delete without dry_run then takes the record: asked again, it is
  #   not found.
  test "DELETE with dry_run=true answers what goes and writes nothing" do
    # Each row deletes in a world of its own.
    for {path, dry_run, record, kinds, answer} <- [
          {&tree_path/1, &Classifications.dry_run_delete_classification/2, :tree,
           ~w(assignments categories classifications target_plans targets),
           {200, ~s({"data":{"deleted":true}})}},
          {&category_path/1, &Classifications.dry_run_delete_category/2, :root,
           ~w(assignments categories targets), {200, ~s({"data":{"deleted":true}})}},
          {&view_path/1, &Buckets.dry_run_delete_view/2, :view,
           ~w(depot_snapshots target_plans targets view_exclude_buckets view_include_buckets views),
           {204, ""}}
        ] do
      t = cascade_world!()
      path = path.(t)
      {:ok, taken} = dry_run.(Actor.owner_ui(), Map.fetch!(t, record))
      before = fingerprint()

      asked = api_request(:delete, path <> "?dry_run=true") |> json_response(200)

      assert {path, fingerprint()} == {path, before}
      source = %{data: %{dry_run: true, would_remove: taken}}
      assert {path, asked} == {path, source |> Jason.encode!() |> Jason.decode!()}
      assert {path, Enum.sort(Map.keys(asked["data"]["would_remove"]))} == {path, kinds}

      deleted = api_request(:delete, path)
      assert {path, deleted.status, deleted.resp_body} == {path, elem(answer, 0), elem(answer, 1)}
      assert api_request(:delete, path).status == 404, path
    end
  end

  # User story (X1, #894):
  # As the operator's agent asking first,
  # I want a delete the server refuses refused by its dry run with the same
  # status and body,
  # so that a dry run never promises a delete that would not happen.
  #
  # Acceptance criteria:
  # - A built-in classification and a category of it: 422, the same body as
  #   the delete's.
  # - A category and a view a policy rule reads: 409 naming the rules, the
  #   same body as the delete's.
  # - An unknown id: 404, the same body.
  # - Nothing is written by any of them.
  test "a refused delete's dry run answers the same status and body" do
    t = cascade_world!()
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")
    equity = Repo.get_by!(Category, key: "equity")

    policy_rule!(t, "Offshore wind in band", %{
      "subject_type" => "category",
      "classification_id" => t.tree.id,
      "category_id" => t.child.id,
      "measure" => "drift",
      "kind" => "band",
      "lower" => "-3",
      "upper" => "3",
      "severity" => "warn"
    })

    policy_rule!(
      t,
      "Cash floor in the view",
      %{
        "subject_type" => "cash",
        "measure" => "weight",
        "kind" => "floor",
        "threshold" => "5",
        "severity" => "warn"
      },
      view_id: t.view.id
    )

    before = fingerprint()

    for {path, status} <- [
          {"/api/v1/classifications/#{asset.id}", 422},
          {"/api/v1/classifications/#{asset.id}/categories/#{equity.id}", 422},
          {tree_path(t), 409},
          {category_path(t), 409},
          {view_path(t), 409},
          {"/api/v1/views/999999999", 404},
          {"/api/v1/classifications/999999999", 404}
        ] do
      dry_run = api_request(:delete, path <> "?dry_run=true") |> json_response(status)
      assert {path, api_request(:delete, path) |> json_response(status)} == {path, dry_run}
    end

    assert fingerprint() == before
  end

  # User story (X1, #894, and Sprint 25's closing act):
  # As the operator's agent asking a cascading delete what it would remove,
  # I want a dry_run that is neither true nor false, misspelled or empty
  # refused,
  # so that a typo never turns a question into a delete.
  #
  # Acceptance criteria:
  # - Any dry_run but true and false, an empty one included, answers 422
  #   errors.dry_run ["is invalid"], on each of the three routes.
  # - A parameter that is not dry_run answers 422 naming it, beside a
  #   dry_run=true too (api_v1_delete_params_test.exs asks every route that
  #   deletes).
  # - Nothing is deleted by any of them; dry_run=false is the real delete.
  test "a dry_run that is neither true nor false, or misspelled, answers 422 and deletes nothing" do
    t = cascade_world!()
    before = fingerprint()
    invalid = %{"dry_run" => ["is invalid"]}
    unknown = %{"dryRun" => ["is unknown: this delete takes only dry_run"]}

    for path <- [category_path(t), tree_path(t), view_path(t)],
        {query, errors} <- [
          {"dry_run=yes", invalid},
          {"dry_run=1", invalid},
          {"dry_run=TRUE", invalid},
          {"dry_run=", invalid},
          {"dryRun=true", unknown},
          {"dry_run=true&dryRun=true", unknown}
        ] do
      answer = api_request(:delete, "#{path}?#{query}")

      assert {path, query, answer.status, Jason.decode!(answer.resp_body)} ==
               {path, query, 422, %{"errors" => errors}}
    end

    assert fingerprint() == before

    assert api_request(:delete, view_path(t) <> "?dry_run=false") |> response(204)
    refute Buckets.get_view(t.view.id)
  end
end
