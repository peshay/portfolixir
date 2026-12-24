defmodule Portfolixir.Lifecycle.SecurityMergeCarryTest do
  # What a security merge moves onto the kept security besides the bookings:
  # quotes, category assignments, position targets, events, halvings, news,
  # and that nothing else names the source afterwards (ADR-0050 §9 and its
  # §16 invariant 11, ADR-0048, ADR-0056 §2 and §4, ADR-0059 §13; risk-tier,
  # ADR-0036). What it decides about identifiers and master data is
  # security_merge_identity_test.exs. Every name, amount, identifier and quote
  # is synthetic.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.NewsFixtures, only: [feed!: 1, stored_item!: 2, story!: 2]
  import Portfolixir.PPExport, only: [isin: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      put_quote!: 4,
      put_quotes!: 2,
      put_targets!: 2,
      put_targets!: 3,
      tree!: 1,
      unique: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quote, as: SecurityQuote
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Assignment
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Lifecycle
  alias Portfolixir.News.Item
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.Targets

  setup do
    %{
      target: create_security!(name: "Carry Fund", ticker: nil),
      source: create_security!(name: "Carry Fund", ticker: nil)
    }
  end

  # User story:
  # As the operator merging a duplicate security that carries its own
  # price history,
  # I want its quotes on the days the security I keep has none moved over,
  # and on a day both have one the kept security's close to win, with the
  # dropped close recorded and a dropped manual close shown to me first,
  # so that no price I typed vanishes unseen and the kept history is never
  # overwritten.
  #
  # Acceptance criteria:
  # - The preview counts the source's quotes, the ones that move and the
  #   collisions, and lists each collision whose source quote is manual
  #   with both closes.
  # - After the apply the target keeps its own close on each collision
  #   date, and holds the source's quote, with its source, on every other
  #   date.
  # - No quote write is journaled; the manifest lists every moved quote
  #   and every dropped one with its date, close and source and the
  #   target's close that won.
  # - Both securities' quote bases are bumped.
  test "the source's quotes fill the target's gaps; on a collision the target wins", ctx do
    provider!(ctx.target, [{~D[2025-03-03], "50.00"}, {~D[2025-03-04], "51.00"}])
    put_quotes!(ctx.source, [{~D[2025-03-03], "49.50"}, {~D[2025-03-06], "53.25"}])
    provider!(ctx.source, [{~D[2025-03-04], "50.90"}, {~D[2025-03-05], "52.00"}])

    preview = preview!(ctx)
    assert Enum.all?(preview.guards, & &1.passed)
    assert %{source_count: 4, moved_count: 2, collision_count: 2} = preview.quotes

    assert [manual] = preview.quotes.manual_collisions
    assert manual.date == ~D[2025-03-03]
    assert n(manual.source_close) == dec("49.5")
    assert n(manual.target_close) == dec("50")
    assert manual.target_source == "auto"

    t_basis = DataVersion.security_basis(ctx.target.id)
    s_basis = DataVersion.security_basis(ctx.source.id)
    {t_before, s_before} = {DataVersion.current(t_basis), DataVersion.current(s_basis)}
    mark = journal_mark()

    record = merge!(ctx, preview)

    assert stored_quotes(ctx.target) == [
             {~D[2025-03-03], dec("50"), "auto"},
             {~D[2025-03-04], dec("51"), "auto"},
             {~D[2025-03-05], dec("52"), "auto"},
             {~D[2025-03-06], dec("53.25"), "manual"}
           ]

    assert stored_quotes(ctx.source) == []
    refute Enum.any?(entries_since(mark), &(&1.resource_type == "security_quotes"))

    assert Enum.sort(Enum.map(record.manifest["quotes"]["moved"], & &1["date"])) ==
             ["2025-03-05", "2025-03-06"]

    assert Enum.sort_by(record.manifest["quotes"]["dropped"], & &1["date"]) == [
             %{
               "date" => "2025-03-03",
               "close" => "49.5",
               "source" => "manual",
               "target_close" => "50",
               "target_source" => "auto"
             },
             %{
               "date" => "2025-03-04",
               "close" => "50.9",
               "source" => "auto",
               "target_close" => "51",
               "target_source" => "auto"
             }
           ]

    assert DataVersion.current(t_basis) > t_before
    assert DataVersion.current(s_basis) > s_before
  end

  # User story:
  # As the operator whose duplicate security sits in my own classification
  # trees,
  # I want its category assignments moved where the security I keep has
  # none in that tree, and the kept security's to win where it has one,
  # each change listed first,
  # so that my classification survives the merge without a silent
  # re-filing.
  #
  # Acceptance criteria:
  # - The preview lists, per classification of the source, the move or
  #   the drop with both categories.
  # - The source's assignment where the target has none is re-pointed
  #   (the same row, one journaled update); where the target has one, the
  #   source's is deleted (one journaled delete) and the target's stays.
  test "category assignments move where the target has none, else the target's wins", ctx do
    style = tree!("Style")
    {growth, value} = {category!(style, "Growth"), category!(style, "Value")}
    sector = tree!("Sector")
    tech = category!(sector, "Tech")
    assign!(ctx.target, value)
    dropped = assign!(ctx.source, growth)
    moved = assign!(ctx.source, tech)

    preview = preview!(ctx)

    assert Map.new(preview.configuration.category_assignments, &{&1.classification_id, &1}) == %{
             style.id => %{
               classification_id: style.id,
               classification_name: "Style",
               source_category_id: growth.id,
               source_category_name: "Growth",
               target_category_id: value.id,
               target_category_name: "Value",
               action: :drop
             },
             sector.id => %{
               classification_id: sector.id,
               classification_name: "Sector",
               source_category_id: tech.id,
               source_category_name: "Tech",
               target_category_id: nil,
               target_category_name: nil,
               action: :move
             }
           }

    mark = journal_mark()
    record = merge!(ctx, preview)

    assert Classifications.get_assignment(ctx.target.id, style.id).category_id == value.id
    assert %{id: id, category_id: category_id} = Repo.reload!(moved)
    assert Classifications.get_assignment(ctx.target.id, sector.id).id == id
    assert category_id == tech.id
    assert Repo.all(from(a in Assignment, where: a.security_id == ^ctx.source.id)) == []

    assert entries(mark, "security_category_assignment") ==
             Enum.sort([{:update, moved.id}, {:delete, dropped.id}])

    assert %{"moved" => [%{"classification_id" => moved_in}], "dropped" => [%{} = lost]} =
             record.manifest["category_assignments"]

    assert {moved_in, lost["classification_id"]} == {sector.id, style.id}
  end

  # User story:
  # As the operator whose duplicate security carries position targets in
  # active, draft and archived plan versions,
  # I want each moved onto the security I keep, unless the kept security
  # already has a row in that plan or the row would no longer sit under
  # the kept security's category — then it is deleted and listed with
  # its reason,
  # so that no plan version ends with two rows for one security or a
  # target that steers a category the security is not in.
  #
  # Acceptance criteria:
  # - Region (the target's category Europe): the source's rows in the
  #   archived and the active plan move; in the draft that already holds
  #   the target's row, the source's is deleted as `collides`.
  # - Style (the target's category Value wins over the source's Growth):
  #   the source's row under Growth is deleted as `stale`.
  # - Each move is one journaled `target` update of the same row, each
  #   deletion one journaled `target` delete.
  test "position targets move, or are deleted where they collide or go stale", ctx do
    world = base_world()
    europe = category!(tree!("Region"), "Europe")
    style = tree!("Style")
    {growth, value} = {category!(style, "Growth"), category!(style, "Value")}
    for security <- [ctx.target, ctx.source], do: assign!(security, europe)
    assign!(ctx.target, value)
    assign!(ctx.source, growth)

    put_targets!(world, [{europe, ctx.source, "0.2"}])
    [archived_row] = position_rows(ctx.source)
    {:ok, draft} = Targets.duplicate_plan(Actor.owner_ui(), archived_row.plan_id)
    {:ok, _} = Targets.activate_plan(Actor.owner_ui(), draft)
    {:ok, second_draft} = Targets.duplicate_plan(Actor.owner_ui(), draft.id)
    put_targets!(world, [{europe, ctx.target, "0.3"}], plan: second_draft.id)
    put_targets!(world, [{growth, ctx.source, "0.1"}])

    rows = Map.new(position_rows(ctx.source), &{&1.plan_id, &1})
    active_row = Map.fetch!(rows, draft.id)
    colliding_row = Map.fetch!(rows, second_draft.id)
    [stale_row] = Enum.filter(Map.values(rows), &(&1.classification_id == style.id))

    preview = preview!(ctx)

    assert position_plan(preview) == %{
             archived_row.id => {:move, nil},
             active_row.id => {:move, nil},
             colliding_row.id => {:drop, :collides},
             stale_row.id => {:drop, :stale}
           }

    assert Enum.find(preview.configuration.position_targets, &(&1.id == archived_row.id)).plan_status ==
             "archived"

    mark = journal_mark()
    record = merge!(ctx, preview)

    assert Repo.reload!(archived_row).security_id == ctx.target.id
    assert Repo.reload!(active_row).security_id == ctx.target.id
    refute Repo.reload(colliding_row)
    refute Repo.reload(stale_row)
    assert position_rows(ctx.source) == []

    assert entries(mark, "target") ==
             Enum.sort([
               {:update, archived_row.id},
               {:update, active_row.id},
               {:delete, colliding_row.id},
               {:delete, stale_row.id}
             ])

    assert Enum.sort(Enum.map(record.manifest["position_targets"]["deleted"], & &1["reason"])) ==
             ["collides", "stale"]
  end

  # User story:
  # As the operator whose duplicate security carries position targets in
  # a plan on a built-in tree (asset class, currency),
  # I want each row moved where the kept security's derived category still
  # covers it, and deleted as stale where it does not,
  # so that a plan on a built-in tree never steers a category the kept
  # security is not in.
  #
  # Acceptance criteria:
  # - In the currency tree both are EUR: the source's row moves.
  # - In the asset-class tree the kept security is an equity: the source's
  #   row under ETF is deleted as stale.
  test "position targets in a built-in tree follow the kept security's category", ctx do
    world = base_world()
    :ok = Classifications.ensure_builtins()
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), ctx.target, %{asset_class: "equity"})

    put_targets!(world, [{builtin("currency", "EUR"), ctx.source, "0.2"}])
    [currency_row] = position_rows(ctx.source)
    put_targets!(world, [{builtin("asset_class", "etf"), ctx.source, "0.1"}])
    [^currency_row, asset_row] = position_rows(ctx.source)

    preview = preview!(ctx)

    assert position_plan(preview) ==
             %{currency_row.id => {:move, nil}, asset_row.id => {:drop, :stale}}

    merge!(ctx, preview)

    assert Repo.reload!(currency_row).security_id == ctx.target.id
    refute Repo.reload(asset_row)
  end

  # User story:
  # As the operator whose duplicate security carries calendar events,
  # I want them moved onto the security I keep, and a same-kind event on
  # the same day on both listed as a possible duplicate,
  # so that no event vanishes and I can clean up a double entry myself.
  #
  # Acceptance criteria:
  # - Every source event moves (one journaled update each) and nothing is
  #   deleted. The earnings date both carry is listed as a possible
  #   duplicate; the source's ex-dividend date of that day and its earnings
  #   date of the next quarter are not.
  test "security events move; a same-kind, same-day pair is listed", ctx do
    t_event = event!(ctx.target, "earnings", ~D[2026-10-30])
    s_twin = event!(ctx.source, "earnings", ~D[2026-10-30])
    s_dividend = event!(ctx.source, "ex_dividend", ~D[2026-10-30])
    s_next = event!(ctx.source, "earnings", ~D[2027-01-29])
    moved = [s_twin.id, s_dividend.id, s_next.id]

    preview = preview!(ctx)

    assert Enum.sort(Enum.map(preview.events.moved, & &1.id)) == Enum.sort(moved)

    assert preview.events.possible_duplicates == [
             %{
               source_event_id: s_twin.id,
               target_event_id: t_event.id,
               kind: :earnings,
               date: ~D[2026-10-30]
             }
           ]

    mark = journal_mark()
    merge!(ctx, preview)

    assert Enum.sort(Enum.map(Events.list_for_security(ctx.target.id), & &1.id)) ==
             Enum.sort([t_event.id | moved])

    assert entries(mark, "security_event") == Enum.sort(for id <- moved, do: {:update, id})
  end

  # User story (ADR-0048's amendment of 2026-11-12, item 8):
  # As the operator merging two listings of one coin, both bound to the same
  # chain,
  # I want a halving both carry kept once, the target's, and a halving only
  # the source carries moved,
  # so that the merged security has one row per halving and the unique
  # height never breaks the merge.
  #
  # Acceptance criteria:
  # - Both bound to litecoin, the source with 840,000 and 1,680,000, the
  #   target with 840,000: the preview moves 1,680,000 and drops the source's
  #   840,000 with reason :height_held.
  # - After the merge the target holds its own 840,000 and the moved
  #   1,680,000; the journal has one delete and one update; the merge record
  #   lists the dropped row.
  test "between securities of one chain a halving the target holds is dropped, others move" do
    ctx = coins!(:litecoin, :litecoin)
    t_840 = halving!(ctx.target, 840_000)
    s_840 = halving!(ctx.source, 840_000)
    s_1680 = halving!(ctx.source, 1_680_000)

    preview = preview!(ctx)
    assert Enum.map(preview.events.moved, & &1.id) == [s_1680.id]

    assert preview.events.dropped == [
             %{
               id: s_840.id,
               kind: :halving,
               date: ~D[2019-08-05],
               chain_height: 840_000,
               reason: :height_held
             }
           ]

    assert preview.events.possible_duplicates == []

    mark = journal_mark()
    record = merge!(ctx, preview)

    assert Map.new(Events.list_for_security(ctx.target.id), &{&1.id, &1.chain_height}) ==
             %{t_840.id => 840_000, s_1680.id => 1_680_000}

    assert entries(mark, "security_event") ==
             Enum.sort([{:delete, s_840.id}, {:update, s_1680.id}])

    assert [%{"id" => dropped_id, "reason" => "height_held"}] =
             record.manifest["security_events"]["dropped"]

    assert dropped_id == s_840.id
  end

  # User story (ADR-0048's amendment of 2026-11-12, item 8):
  # As the operator merging a coin onto a security of another chain or of
  # none,
  # I want every halving of the source dropped, journaled,
  # so that no fact about one chain lands on a security of another.
  #
  # Acceptance criteria:
  # - Source bound to litecoin, target bound to bitcoin_cash or unbound:
  #   both source halvings are dropped with reason :chain_differs, nothing
  #   moves, and the target holds no halving afterwards.
  test "onto another chain or none every halving of the source is dropped" do
    for target_chain <- [:bitcoin_cash, nil] do
      ctx = coins!(:litecoin, target_chain)
      ids = for height <- [840_000, 1_680_000], do: halving!(ctx.source, height).id

      preview = preview!(ctx)
      mark = journal_mark()
      merge!(ctx, preview)

      assert {target_chain, preview.events.moved} == {target_chain, []}

      assert {target_chain, Map.new(preview.events.dropped, &{&1.id, &1.reason})} ==
               {target_chain, Map.new(ids, &{&1, :chain_differs})}

      assert {target_chain, Events.count_halvings(ctx.target.id)} == {target_chain, 0}

      assert {target_chain, entries(mark, "security_event")} ==
               {target_chain, for(id <- Enum.sort(ids), do: {:delete, id})}
    end
  end

  # User story (ADR-0056 §2, §4):
  # As the operator merging a duplicate security into the one I keep,
  # I want its news feeds, stories and items to follow it onto the target,
  # so that the merge goes through and no news about the company is lost
  # or left pointing at a security that no longer exists.
  #
  # Acceptance criteria:
  # - The source's issuer feed is bound to the target, with one journal
  #   entry naming the merge's actor.
  # - The source's story and its item, and an item outside any story, name
  #   the target; the story's item follows it.
  # - An ambiguous item that listed the source and another security lists
  #   the target and that security, sorted; one that listed the source and
  #   the target is assigned to the target, its candidates empty.
  # - The manifest carries no news key: every key of it has words on the
  #   list of merge records, and items are not journaled.
  test "the source's feeds, stories and items move onto the target", ctx do
    other = create_security!(name: "Larkspur Robotics Inc", ticker: nil)

    feed = feed!(%{class: "issuer", security_id: ctx.source.id})
    story = story!(ctx.source, feed: feed)
    told = Repo.get_by!(Item, cluster_id: story.id)
    loose = stored_item!(feed, %{title: "Annual meeting", domain: "ir.example.com"})

    [with_other, with_target] =
      for candidate <- [other, ctx.target] do
        stored_item!(feed!(%{class: "aggregator"}), %{
          title: "Quarterly figures",
          domain: "wire.example.com",
          assignment: :ambiguous,
          candidates: [ctx.source.id, candidate.id]
        })
      end

    preview = preview!(ctx)
    assert Enum.all?(preview.guards, & &1.passed)

    mark = journal_mark()
    record = merge!(ctx, preview)

    for {what, row} <- [feed: feed, story: story, item: told, loose_item: loose],
        do: assert({what, Repo.reload!(row).security_id} == {what, ctx.target.id})

    assert Repo.reload!(told).cluster_id == story.id

    assert %{assignment: :ambiguous, candidates: candidates} = Repo.reload!(with_other)
    assert candidates == Enum.sort([ctx.target.id, other.id])

    assert %{assignment: :assigned, security_id: assigned, candidates: []} =
             Repo.reload!(with_target)

    assert assigned == ctx.target.id
    refute Map.has_key?(record.manifest, "news")

    assert [entry] = Enum.filter(entries_since(mark), &(&1.resource_type == "news_feed"))
    assert {entry.operation, entry.resource_id} == {:update, to_string(feed.id)}
    assert entry.actor_label == "synthetic-agent"
    assert entry.before["security_id"] == ctx.source.id
    assert entry.after["security_id"] == ctx.target.id
  end

  # User story:
  # As the maintainer auditing a security merge,
  # I want a source that carries bookings, quotes, configuration, events and
  # former identifiers merged with nothing left pointing at it and every
  # change accounted for,
  # so that the hardened delete of the source never drops a reference and
  # the journal and the manifest reconstruct the merge.
  #
  # Acceptance criteria:
  # - After the merge no row of any table references the source.
  # - No row is touched twice by the merge's journal entries, and each names
  #   the merge's actor.
  test "nothing references the source afterwards, and every change is journaled once", ctx do
    world = base_world()
    {before, source_isin, target_isin} = {isin("XT", 31), isin("XT", 32), isin("XT", 33)}

    buy!(world, ctx.target, quantity: "4", price: "110.00", date: ~D[2025-01-10])
    buy!(world, ctx.source, quantity: "4", price: "110.00", date: ~D[2025-02-10])

    {:ok, source} =
      Catalog.update_security(Actor.owner_ui(), ctx.source, %{isin: before, wkn: "SRC001"})

    {:ok, _} =
      Catalog.record_isin_change(Actor.owner_ui(), source, source_isin,
        changed_on: ~D[2024-06-01]
      )

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), ctx.target, %{isin: target_isin})

    europe = category!(tree!("Region"), "Europe")
    assign!(ctx.source, europe)
    put_targets!(world, [{europe, ctx.source, "0.25"}])
    event!(ctx.source, "earnings", ~D[2026-10-30])
    provider!(ctx.source, [{~D[2025-03-05], "52.00"}])
    put_quotes!(ctx.target, [{~D[2025-03-05], "51.00"}])

    mark = journal_mark()
    merge!(ctx, preview!(ctx), %{identity_choice: :keep_target_isin})

    assert references_to(ctx.source.id) == %{}
    assert Repo.get(Security, ctx.source.id) == nil

    entries = entries_since(mark)
    touched = Enum.frequencies_by(entries, &{&1.resource_type, &1.resource_id, &1.operation})

    assert Map.reject(touched, fn {_row, times} -> times == 1 end) == %{}
    assert entries |> Enum.map(& &1.actor_label) |> Enum.uniq() == ["synthetic-agent"]
  end

  # --- the merge ------------------------------------------------------------------

  defp preview!(ctx) do
    {:ok, preview} = Lifecycle.preview_security_merge(ctx.source.id, ctx.target.id)
    preview
  end

  defp merge!(ctx, preview, choices \\ %{}) do
    {:ok, record, :applied} =
      Lifecycle.merge_security(
        agent(),
        ctx.source.id,
        ctx.target.id,
        Map.put(choices, :plan_digest, preview.plan_digest)
      )

    record
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # What the journal says was done to the rows of `resource_type` since `mark`.
  defp entries(mark, resource_type) do
    mark
    |> entries_since()
    |> Enum.filter(&(&1.resource_type == resource_type))
    |> Enum.map(&{&1.operation, String.to_integer(&1.resource_id)})
    |> Enum.sort()
  end

  # Every table with a `security_id` column, counted for `id`: the source
  # must be referenced by nothing once it is gone.
  defp references_to(id) do
    %{rows: tables} =
      Repo.query!("""
      SELECT table_name FROM information_schema.columns
      WHERE table_schema = 'public' AND column_name = 'security_id'
      ORDER BY table_name
      """)

    tables
    |> Map.new(fn [table] ->
      %{rows: [[count]]} =
        Repo.query!(~s[SELECT count(*) FROM "#{table}" WHERE security_id = $1], [id])

      {table, count}
    end)
    |> Map.reject(fn {_table, count} -> count == 0 end)
  end

  # --- what the two carry ---------------------------------------------------------

  # Closes as the quote sync writes them.
  defp provider!(security, rows),
    do: for({date, close} <- rows, do: put_quote!(security, date, close, "auto"))

  defp stored_quotes(security) do
    from(q in SecurityQuote, where: q.security_id == ^security.id, order_by: q.date)
    |> Repo.all()
    |> Enum.map(&{&1.date, n(&1.close), &1.source})
  end

  defp builtin(tree, category) do
    %{id: id} = Classifications.get_classification_by_key(tree)
    Repo.get_by!(Category, classification_id: id, key: category)
  end

  defp position_rows(security),
    do: Repo.all(from(t in Target, where: t.security_id == ^security.id, order_by: t.id))

  defp position_plan(preview),
    do: Map.new(preview.configuration.position_targets, &{&1.id, {&1.action, &1.reason}})

  # Two listings of one coin.
  defp coins!(source_chain, target_chain) do
    name = unique("Coin Twin")

    [target, source] =
      for chain <- [target_chain, source_chain] do
        coin = create_security!(name: name, ticker: nil, asset_class: "crypto")
        {:ok, coin} = Catalog.update_security(agent(), coin, %{halving_chain: chain})
        coin
      end

    %{target: target, source: source}
  end

  defp halving!(security, height) do
    fields = %{chain_height: height, confirmed: true}
    event!(security, "halving", ~D[2019-08-05], fields)
  end

  defp event!(security, kind, date, fields \\ %{}) do
    {:ok, event} =
      Events.create_event(
        agent(),
        Map.merge(
          %{
            security_id: security.id,
            kind: kind,
            date: date,
            timing: "exact",
            source_quality: "primary"
          },
          fields
        )
      )

    event
  end

  defp dec(value), do: value |> Decimal.new() |> Decimal.normalize()
  defp n(%Decimal{} = value), do: Decimal.normalize(value)
end
