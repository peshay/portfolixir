defmodule Portfolixir.DryRunDeleteTest do
  # Sprint 25 X1 (#894, idea F21; plan D-4): the three cascading deletes —
  # a classification, a category, a view — answer a dry run by running the
  # real delete in a transaction that always rolls back, so the answer is
  # what the delete does, refusals included, never a count computed beside
  # it.
  #
  # Not async: the refresher and the post-commit process are stood in for by
  # this test's own process under their registered names, which are global.
  use Portfolixir.DataCase, async: false

  import Portfolixir.CascadeWorld, only: [cascade_world!: 0]
  import Portfolixir.DatabaseProbe, only: [deletes_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      category!: 2,
      policy_rule!: 3,
      policy_rule!: 4,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.View
  alias Portfolixir.Buckets.ViewExcludeBucket
  alias Portfolixir.Buckets.ViewIncludeBucket
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Assignment
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Journal.Cascades
  alias Portfolixir.Portfolios.Snapshot
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets

  defp owner, do: Actor.owner_ui()

  # The kinds a dry run answers, and the table each one reads.
  @kinds %{
    classifications: Classification,
    categories: Category,
    assignments: Assignment,
    target_plans: TargetPlan,
    targets: Target,
    depot_snapshots: Snapshot,
    view_include_buckets: ViewIncludeBucket,
    view_exclude_buckets: ViewExcludeBucket,
    views: View
  }

  # The kinds whose rows the journal names one by one, and its name for each.
  # The bucket sets of a view stand in the view's own entry
  # (buckets/views_test.exs).
  @journaled %{
    classifications: "classification",
    categories: "category",
    assignments: "security_category_assignment",
    target_plans: "target_plan",
    targets: "target",
    depot_snapshots: "snapshot",
    views: "view"
  }

  # The rows of every kind a delete removed, whatever its dry run lists: the
  # ids before it ran and not after, read by the test itself.
  defp removed_by(delete) do
    ids = fn ->
      Map.new(@kinds, fn {kind, schema} ->
        {kind, schema |> select([r], r.id) |> Repo.all() |> MapSet.new()}
      end)
    end

    before = ids.()
    assert {:ok, _} = delete.()
    after_delete = ids.()

    for {kind, held} <- before,
        gone = MapSet.difference(held, after_delete[kind]),
        gone != MapSet.new(),
        into: %{} do
      {kind, listed(gone)}
    end
  end

  defp listed(ids), do: %{count: Enum.count(ids), ids: Enum.sort(ids)}

  # Stands in for the refresher and the post-commit process, which a write
  # tells, outside its transaction, that the derived layer moved.
  # A forwarder registered under each name hands every message it gets to
  # the test, tagged with the name.
  @listened [Portfolixir.Derived.Refresher, Portfolixir.Derived.PostCommit]

  defp listen_for_derived_notifications do
    test = self()

    for name <- @listened do
      refute Process.whereis(name), "#{inspect(name)} runs in the test env"
      forwarder = spawn(fn -> forward(name, test) end)
      Process.register(forwarder, name)

      on_exit(fn ->
        ref = Process.monitor(forwarder)
        Process.exit(forwarder, :kill)
        assert_receive {:DOWN, ^ref, :process, ^forwarder, _reason}
      end)
    end
  end

  defp forward(name, test) do
    receive do
      {:flush, from} -> send(from, {:flushed, name})
      message -> send(test, {:told, name, message})
    end

    forward(name, test)
  end

  # Every message the test process sent a forwarder before this call has
  # reached the test once each forwarder answers: one sender, one order.
  defp flush_forwarders do
    for name <- @listened do
      send(name, {:flush, self()})
      assert_receive {:flushed, ^name}
    end
  end

  # What the forwarders heard since the last call, by the name it was sent to.
  defp told do
    flush_forwarders()
    heard([])
  end

  defp heard(messages) do
    receive do
      {:told, name, message} -> heard([{name, message} | messages])
    after
      0 -> Enum.reverse(messages)
    end
  end

  # User story (X1, #894; E25 S6, #891):
  # As the operator's agent about to delete a classification, a category or a
  # view,
  # I want to ask what the delete would remove before it runs,
  # so that I can name to the operator every category, assignment, plan,
  # target and snapshot it takes with it, and only then delete; and as the
  # operator reading the journal afterwards,
  # I want an entry of its own for every row the delete removed,
  # so that what went is traceable after it is gone, not only its parent.
  #
  # Acceptance criteria:
  # - The dry run answers, per kind, the count and the ids of the rows the
  #   delete would remove, and the real delete that follows removes exactly
  #   those rows. A category takes no plan, and a view leaves the plan that
  #   is not its own.
  # - The journal has one delete entry for each of them, the record itself
  #   included, and for nothing else.
  # - A dry run writes nothing: the content of every table, the journal
  #   included, is the same after it (D-8.2).
  # - Nothing outside the transaction is told: neither the derived layer's
  #   refresher nor its post-commit process hears of the dry run; the real
  #   delete does tell them (the control).
  test "a dry run names the rows its delete removes and journals, and writes nothing" do
    listen_for_derived_notifications()

    # Each row deletes in a world of its own: what one takes, the next would
    # not find.
    for {name, record, dry_run, delete, taken} <- [
          {"a classification", :tree, &Classifications.dry_run_delete_classification/2,
           &Classifications.delete_classification/2,
           fn t ->
             %{
               classifications: [t.tree],
               categories: [t.root, t.child],
               assignments: [t.assignment],
               target_plans: [t.plan, t.view_plan],
               targets: [t.view_target | t.targets]
             }
           end},
          {"a category", :root, &Classifications.dry_run_delete_category/2,
           &Classifications.delete_category/2,
           fn t ->
             %{
               categories: [t.root, t.child],
               assignments: [t.assignment],
               targets: [t.view_target | t.targets]
             }
           end},
          {"a view", :view, &Buckets.dry_run_delete_view/2, &Buckets.delete_view/2,
           fn t ->
             %{
               views: [t.view],
               view_include_buckets: [t.included],
               view_exclude_buckets: [t.excluded],
               target_plans: [t.view_plan],
               targets: [t.view_target],
               depot_snapshots: [t.snapshot]
             }
           end}
        ] do
      t = cascade_world!()
      record = Map.fetch!(t, record)

      expected =
        Map.new(taken.(t), fn {kind, rows} -> {kind, rows |> Enum.map(& &1.id) |> listed()} end)

      told()
      before = fingerprint()
      assert {name, dry_run.(owner(), record)} == {name, {:ok, expected}}
      assert {name, "writes", fingerprint()} == {name, "writes", before}
      assert {name, "tells", told()} == {name, "tells", []}

      mark = journal_mark()
      removed = removed_by(fn -> delete.(owner(), record) end)
      assert {name, "removes", removed} == {name, "removes", expected}

      journaled =
        for {kind, type} <- @journaled, rows = expected[kind], into: %{}, do: {type, rows.ids}

      assert {name, "journals", deletes_since(mark)} == {name, "journals", journaled}

      messages = told()
      assert {Portfolixir.Derived.PostCommit, :notified} in messages, name

      assert Enum.any?(
               messages,
               &match?({Portfolixir.Derived.Refresher, {:"$gen_cast", {:notify, _bases}}}, &1)
             ),
             name
    end
  end

  # User story (X1, #894):
  # As the operator's agent asking what a delete would do,
  # I want a delete the real call refuses to be refused by the dry run in
  # the same words,
  # so that the dry run never promises a delete that would not happen.
  #
  # Acceptance criteria:
  # - A built-in classification's dry run answers {:error, :builtin_locked},
  #   and so does the one of a category of it, which keeps the target filed
  #   under it.
  # - A classification, a category and a view a policy rule reads answer
  #   {:error, {:policy_rules, rules}} with the rules the real delete names.
  # - A view deleted meanwhile answers {:error, :not_found}, as the real
  #   delete does.
  # - Every refusal writes nothing.
  test "a refused delete's dry run answers the same refusal and writes nothing" do
    t = cascade_world!()
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")
    euro = Repo.get_by!(Category, key: "EUR")
    put_targets!(t, [{euro, "0.4"}])

    category_rule =
      policy_rule!(t, "Growth income in band", %{
        "subject_type" => "category",
        "classification_id" => t.tree.id,
        "category_id" => t.child.id,
        "measure" => "drift",
        "kind" => "band",
        "lower" => "-3",
        "upper" => "3",
        "severity" => "warn"
      })

    view_rule =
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

    gone = view!("Gone", [])
    {:ok, _} = Buckets.delete_view(owner(), gone)

    classification =
      {&Classifications.dry_run_delete_classification/2, &Classifications.delete_classification/2}

    category = {&Classifications.dry_run_delete_category/2, &Classifications.delete_category/2}
    view = {&Buckets.dry_run_delete_view/2, &Buckets.delete_view/2}
    before = fingerprint()

    for {name, {dry_run, delete}, record, refusal} <- [
          {"a built-in tree", classification, asset, :builtin_locked},
          {"a category of a built-in tree", category, euro, :builtin_locked},
          {"a tree a rule reads", classification, t.tree, {:policy_rules, [category_rule.id]}},
          {"a category a rule reads below it", category, t.root,
           {:policy_rules, [category_rule.id]}},
          {"a view a rule reads", view, t.view, {:policy_rules, [view_rule.id]}},
          {"a view deleted meanwhile", view, gone, :not_found}
        ] do
      assert {^name, {:error, answered}} = {name, dry_run.(owner(), record)}
      assert {name, rule_ids(answered)} == {name, refusal}
      assert {name, delete.(owner(), record)} == {name, {:error, answered}}
    end

    assert fingerprint() == before
  end

  defp rule_ids({:policy_rules, rules}), do: {:policy_rules, Enum.map(rules, & &1.id)}
  defp rule_ids(refusal), do: refusal

  # User story (X1, #894):
  # As the operator's agent reading a dry run,
  # I want every kind of row a delete can remove named in its answer, with
  # a count of 0 where it removes none,
  # so that a cascade added later cannot remove rows the dry run never lists.
  #
  # Acceptance criteria:
  # - Each dry run answers every kind, and its kinds' tables cover every
  #   table a cascading foreign key of `Journal.Cascades` removes for that
  #   delete and for the deletes it calls (a category's, a plan version's).
  test "a dry run names every table its delete's cascades reach" do
    classification = tree!("Empty")
    category = category!(tree!("One category"), "Alone")
    view = view!("Empty", [])

    plan = {Targets, :delete_plan_version, 2}
    category_delete = {Classifications, :delete_category, 2}

    for {dry_run, record, reached} <- [
          {&Classifications.dry_run_delete_classification/2, classification,
           [{Classifications, :delete_classification, 2}, category_delete, plan]},
          {&Classifications.dry_run_delete_category/2, category, [category_delete]},
          {&Buckets.dry_run_delete_view/2, view, [{Buckets, :delete_view, 2}, plan]}
        ] do
      assert {:ok, answer} = dry_run.(owner(), record)

      # The record alone goes; every other kind is answered with none.
      removed =
        for {kind, %{count: count, ids: ids}} <- answer, count > 0 or ids != [], do: {kind, ids}

      assert [{own_kind, [own_id]}] = removed
      assert {@kinds[own_kind], own_id} == {record.__struct__, record.id}

      tables = MapSet.new(answer, fn {kind, _none} -> @kinds[kind].__schema__(:source) end)

      cascaded =
        Cascades.cascades()
        |> Enum.filter(&(&1.removed_by in reached))
        |> MapSet.new(& &1.table)

      assert MapSet.subset?(cascaded, tables),
             "#{inspect(record.__struct__)}: #{inspect(MapSet.difference(cascaded, tables))} unnamed"
    end
  end
end
