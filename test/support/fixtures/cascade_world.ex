defmodule Portfolixir.CascadeWorld do
  @moduledoc """
  What the three cascading deletes take with them: a tree, a category of it
  and a view, each with rows of every kind its delete reaches.
  """

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.ViewExcludeBucket
  alias Portfolixir.Buckets.ViewIncludeBucket
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  @doc """
  A portfolio whose security stands in the `:child` of a tree's `:root`:

    * the portfolio's `:plan` weighs the child and the security in it (two
      `:targets`);
    * the `:view` includes one bucket and excludes another (`:included`,
      `:excluded`), and has a `:view_plan` with a `:view_target` on the root
      and a `:snapshot`.

  Answers those rows with `:portfolio`, `:security`, `:tree` and the
  `:assignment`.
  """
  @spec cascade_world!() :: %{atom() => struct() | [struct()]}
  def cascade_world! do
    world = WorldFixtures.base_world(name: "Cascade Portfolio")

    security =
      WorldFixtures.create_security!(name: "Northwind Harbour Logistics AG", ticker: "NHL")

    tree = WorldFixtures.tree!("Strategy")
    root = WorldFixtures.category!(tree, "Growth")
    child = WorldFixtures.category!(tree, "Growth income", parent_id: root.id)
    assignment = WorldFixtures.assign!(security, child)

    targets = WorldFixtures.put_targets!(world, [{child, "0.4"}, {child, security, "0.2"}])

    [kept, left_out] = [WorldFixtures.bucket!("Kept"), WorldFixtures.bucket!("Left out")]
    view = WorldFixtures.view!("Strategy scope", [])
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [kept.id], [left_out.id])
    [view_target] = WorldFixtures.put_targets!(world, [{root, "0.5"}], view: view)

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Before the change",
        view_id: view.id,
        as_of: ~D[2026-07-01]
      })

    %{
      portfolio: world.portfolio,
      security: security,
      tree: tree,
      root: root,
      child: child,
      assignment: assignment,
      plan: Repo.get!(TargetPlan, hd(targets).plan_id),
      targets: targets,
      view: view,
      included: Repo.get_by!(ViewIncludeBucket, view_id: view.id),
      excluded: Repo.get_by!(ViewExcludeBucket, view_id: view.id),
      view_plan: Repo.get!(TargetPlan, view_target.plan_id),
      view_target: view_target,
      snapshot: snapshot
    }
  end
end
