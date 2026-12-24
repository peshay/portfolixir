defmodule Portfolixir.Lifecycle.DeleteTest do
  # ADR-0050 §11 and §16 invariant 11 (risk-tier: audit, ADR-0036): the three
  # delete paths, of a cash account, a depot and a security. A row is deleted
  # only when nothing references it; its memberships (bucket links, position
  # overrides, category assignments, position targets, former ISINs) are
  # removed through their journaled writers before it, never by a database
  # cascade (`lifecycle_foreign_key_dispositions_test.exs` reads that from the
  # database); the row is locked before the check, and the delete declares
  # every foreign key onto its table, so a reference that appears after the
  # check is a refusal, never a crash. Every name and figure is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [capture_queries: 1, entries_since: 1, journal_mark: 0]
  import Portfolixir.NewsFixtures, only: [feed!: 1, watched!: 2]
  import Portfolixir.PPExport, only: [isin: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      bucket!: 1,
      buy!: 2,
      buy!: 3,
      cash!: 2,
      cash_transfer!: 5,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      depot!: 3,
      put_quote!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      security_transfer!: 6,
      tree!: 1
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.PositionBucketOverride
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications.Assignment
  alias Portfolixir.Interleave
  alias Portfolixir.Journal.Serializer
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Lifecycle.Delete
  alias Portfolixir.Lifecycle.ForeignKeys
  alias Portfolixir.LockRace
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.StoredRows

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # The delete each context offers for the record.
  defp delete(%CashAccount{} = cash), do: Portfolios.delete_cash_account(agent(), cash)

  defp delete(%SecuritiesAccount{} = depot),
    do: Portfolios.delete_securities_account(agent(), depot)

  defp delete(%Security{} = security), do: Catalog.delete_security(agent(), security)

  defp stored?(%schema{id: id}), do: Repo.get(schema, id) != nil
  defp snapshot(%schema{id: id}), do: Serializer.snapshot(Repo.get!(schema, id))

  # A security with every membership a delete removes for it: two category
  # assignments, an override in each depot, a position target and a former
  # ISIN.
  defp member_security!(world) do
    security = create_security!(name: "Mistake ETF", ticker: "MST", isin: isin("XT", 41))
    core = category!(tree!("Strategy"), "Core")
    europe = category!(tree!("Region"), "Europe")
    assignments = for category <- [core, europe], do: assign!(security, category)
    put_targets!(world, [{core, "0.3"}, {core, security, "0.1"}])

    second = depot!(world.portfolio, world.cash, "Second Depot")
    bucket = bucket!("Family")

    for depot <- [world.depot, second],
        do: :ok = Buckets.set_position_override(Actor.owner_ui(), depot, security, [bucket.id])

    {:ok, %{security: security}} =
      Catalog.record_isin_change(Actor.owner_ui(), security, isin("XT", 42))

    %{security: security, assignments: assignments, depots: [world.depot, second]}
  end

  describe "a referenced row is not deleted (§11)" do
    # User story:
    # As the operator (or the agent) tidying up accounts and securities,
    # I want a delete of a row that still carries history to be refused with
    # what references it, counted, and with the remedy that can work,
    # so that I know a merge, not a delete, is what I am after, and the
    # history is never lost.
    #
    # Acceptance criteria:
    # - A cash account referenced by a booking through either leg or by a
    #   depot linked to it, a depot referenced through either leg, and a
    #   security carrying bookings, quotes or events is not deleted.
    # - The answer counts the referencing rows per table, a booking once
    #   whichever leg references the row.
    # - A merge carries all of these, so the remedy is a merge. A research
    #   note can neither move nor vanish (ADR-0044 §3, ADR-0050 §9): a
    #   security carrying one names retirement instead.
    # - Nothing is written: the row survives and no delete is journaled.
    test "the answer counts what references it and names a remedy that can work" do
      world = base_world()
      spare_cash = cash!(world.portfolio, "Spare")
      spare_depot = depot!(world.portfolio, world.cash, "Spare Depot")
      booked = create_security!(name: "Booked ETF", ticker: "BKD")
      noted = create_security!(name: "Noted ETF", ticker: "NTD")

      deposit!(world, "1000", ~D[2026-01-02])
      cash_transfer!(world, world.cash, spare_cash, "40", ~D[2026-02-02])
      buy!(world, booked, quantity: "5")
      security_transfer!(world, world.depot, spare_depot, booked, "2", ~D[2026-02-02])
      put_quotes!(booked, [{~D[2026-01-02], "100"}, {~D[2026-01-05], "101"}])

      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: booked.id,
          kind: "earnings",
          date: ~D[2026-11-04],
          timing: "exact",
          source_quality: "primary"
        })

      {:ok, _note} =
        Knowledge.append_note(Actor.owner_ui(), %{
          security_id: noted.id,
          author: "agent",
          kind: "evidence",
          body: "a dated finding",
          source_quality: "primary",
          as_of: ~D[2026-08-01]
        })

      mark = journal_mark()

      for {what, record, referenced_by, remedy} <- [
            {"a cash account", world.cash, %{"transactions" => 3, "securities_accounts" => 2},
             :merge},
            {"a cash account only a transfer goes to", spare_cash, %{"transactions" => 1},
             :merge},
            {"a depot", world.depot, %{"transactions" => 2}, :merge},
            {"a depot only a transfer goes to", spare_depot, %{"transactions" => 1}, :merge},
            {"a security with bookings, quotes and an event", booked,
             %{"transactions" => 2, "security_quotes" => 2, "security_events" => 1}, :merge},
            {"a security with a research note", noted, %{"security_notes" => 1}, :retire}
          ] do
        assert {what, delete(record)} == {what, {:error, {:referenced, referenced_by}}}
        assert {what, Delete.remedy(record, referenced_by)} == {what, remedy}
        assert stored?(record), what
      end

      assert entries_since(mark) == []
    end
  end

  describe "memberships are removed through their journaled writers (§11)" do
    # User story:
    # As the operator reading the audit journal after a delete,
    # I want every membership the deleted row carried to leave its own
    # journal entry, written by the same writer that set it,
    # so that no bucket link, override or category assignment vanishes behind
    # the database's back (ADR-0017, ADR-0024 point 4: view membership is
    # retroactive).
    #
    # Acceptance criteria:
    # - A cash account's bucket links and a depot's default buckets leave one
    #   aggregate entry each; every position override, a set-empty one
    #   included, every category assignment, position target and former ISIN
    #   leaves a delete of its own.
    # - They stand before the row's own delete entry, all under the deleting
    #   actor. A row without memberships leaves its delete entry alone.
    # - A delete entry keeps the row as stored in its before-image and stores
    #   a null after-image (ADR-0017, amendment of 2026-11-04).
    # - The buckets themselves survive.
    test "a cash account's bucket links leave one aggregate entry, before the row's" do
      world = base_world()
      buckets = for name <- ["Family", "Guest"], do: bucket!(name)
      tagged = cash!(world.portfolio, "Tagged")
      plain = cash!(world.portfolio, "Plain")
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), tagged, Enum.map(buckets, & &1.id))

      mark = journal_mark()
      assert {:ok, _} = delete(tagged)
      assert {:ok, _} = delete(plain)

      assert [links, row, plain_row] = entries_since(mark)
      assert links.resource_type == "cash_account_bucket_assignment"
      assert links.after == %{"id" => nil, "cash_account_id" => tagged.id, "bucket_ids" => []}

      for {entry, account} <- [{row, tagged}, {plain_row, plain}] do
        assert {entry.resource_type, entry.operation, entry.resource_id} ==
                 {"cash_account", :delete, "#{account.id}"}
      end

      assert Enum.uniq(for e <- [links, row, plain_row], do: e.actor_type) == [:api_token_rw]
      assert Buckets.cash_account_bucket_ids(tagged.id) == []
      assert Enum.all?(buckets, &stored?/1)
    end

    test "a depot's default buckets and overrides leave one entry per depot and per position" do
      world = base_world()
      family = bucket!("Family")
      depot = depot!(world.portfolio, world.cash, "Spare Depot")
      alpha = create_security!(name: "Alpha ETF", ticker: "ALP")
      beta = create_security!(name: "Beta ETF", ticker: "BET")

      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [family.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), depot, alpha, [family.id])
      :ok = Buckets.set_position_override(Actor.owner_ui(), depot, beta, [])

      mark = journal_mark()
      assert {:ok, _} = delete(depot)
      written = entries_since(mark)

      assert {%{resource_type: "securities_account", operation: :delete}, removed} =
               List.pop_at(written, -1)

      assert [defaults] = for(e <- removed, e.resource_type == "depot_bucket_assignment", do: e)

      assert defaults.after ==
               %{"id" => nil, "securities_account_id" => depot.id, "bucket_ids" => []}

      assert [_, _] = overrides = removed -- [defaults]

      for entry <- overrides do
        assert {entry.resource_type, entry.operation, entry.after} ==
                 {"position_bucket_override", :delete, nil}
      end

      assert Map.new(overrides, &{&1.before["security_id"], &1.before["bucket_ids"]}) ==
               %{alpha.id => [family.id], beta.id => []}

      assert Enum.uniq(for e <- written, do: e.actor_type) == [:api_token_rw]
      assert Buckets.position_override(depot.id, alpha.id) == :inherit
      assert Buckets.position_override(depot.id, beta.id) == :inherit
    end

    test "a security's assignments, overrides, targets and former ISINs leave a delete each" do
      world = base_world()
      member = member_security!(world)
      stored = snapshot(member.security)
      assignments = Enum.map(member.assignments, &snapshot/1)

      mark = journal_mark()
      assert {:ok, _} = delete(member.security)
      written = entries_since(mark)

      assert Enum.uniq(for e <- written, do: {e.operation, e.after, e.actor_type}) ==
               [{:delete, nil, :api_token_rw}]

      {row, removed} = List.pop_at(written, -1)
      assert {row.resource_type, row.resource_id} == {"security", "#{member.security.id}"}
      assert row.before == stored

      by_type = Enum.group_by(removed, & &1.resource_type, & &1.before)

      assert Map.new(by_type, fn {type, rows} -> {type, length(rows)} end) == %{
               "security_category_assignment" => 2,
               "position_bucket_override" => 2,
               "target" => 1,
               "security_identifier_alias" => 1
             }

      assert Enum.sort(by_type["security_category_assignment"]) == Enum.sort(assignments)

      assert by_type["position_bucket_override"] |> Enum.map(& &1["securities_account_id"]) ==
               Enum.map(member.depots, & &1.id)

      assert Repo.all(from(a in Assignment, where: a.security_id == ^member.security.id)) == []
      assert Buckets.position_override(world.depot.id, member.security.id) == :inherit
    end
  end

  describe "a race answers a refusal, never a crash (§11)" do
    # User story:
    # As the agent deleting an account while the operator books onto it,
    # I want a reference that appears after the check to refuse the delete
    # the way the check would have,
    # so that the race ends in a 409, never a 500, and nothing is half-done.
    #
    # Acceptance criteria:
    # - The removal step, reached with a reference the check did not see (it
    #   is called here directly, past the check), answers the referenced
    #   refusal with the references counted.
    # - The membership removals it had already made are rolled back with it,
    #   and nothing of it is journaled.
    test "a reference the check did not see is refused by a declared constraint" do
      world = base_world()
      family = bucket!("Family")
      raced = cash!(world.portfolio, "Raced")
      raced_depot = depot!(world.portfolio, world.cash, "Raced Depot")
      security = create_security!(name: "Raced ETF", ticker: "RCD")

      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), raced, [family.id])
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), raced_depot, [family.id])

      deposit!(%{world | cash: raced}, "10", ~D[2026-03-02])
      buy!(%{world | depot: raced_depot}, security)
      put_quote!(security, ~D[2026-03-02], "12")

      mark = journal_mark()

      for {record, referenced_by} <- [
            {raced, %{"transactions" => 1}},
            {raced_depot, %{"transactions" => 1}},
            {security, %{"transactions" => 1, "security_quotes" => 1}}
          ] do
        assert Delete.remove(agent(), record) == {:error, {:referenced, referenced_by}}
        assert stored?(record)
      end

      assert Buckets.cash_account_bucket_ids(raced.id) == [family.id]
      assert Buckets.depot_default_bucket_ids(raced_depot.id) == [family.id]
      assert entries_since(mark) == []
    end

    # User story:
    # As the maintainer of the delete path (and the operator deleting a
    # security while an agent merges another one into it, or edits its
    # classification, targets or aliases),
    # I want a delete to hold a row before it decides or removes anything on
    # it, in the order the merges lock,
    # so that a concurrent writer waits for the delete instead of slipping in
    # between, failing on a row that went, or closing a deadlock.
    #
    # Acceptance criteria:
    # - Each delete locks its row FOR UPDATE before it deletes it.
    # - A security's delete locks every depot its overrides name first, FOR
    #   NO KEY UPDATE: depots before securities, as the merge does (§10).
    # - Each membership it removes row by row (category assignments, position
    #   targets, former ISINs) is read FOR UPDATE before the first one goes.
    test "a delete locks before it removes, the depots of a security before the security" do
      world = base_world()

      locked = fn table, mode -> ~r/ FROM "#{table}" .*#{mode}/s end
      deleted = fn table -> ~r/^DELETE FROM "#{table}"/ end
      row = fn table -> {locked.(table, "FOR UPDATE"), deleted.(table)} end

      for {what, record, orders} <- [
            {"a cash account", cash!(world.portfolio, "Lock Cash"), [row.("cash_accounts")]},
            {"a depot", depot!(world.portfolio, world.cash, "Lock Depot"),
             [row.("securities_accounts")]},
            {"a security", member_security!(world).security,
             [
               row.("securities"),
               {locked.("securities_accounts", "FOR NO KEY UPDATE"),
                locked.("securities", "FOR UPDATE")},
               row.("security_category_assignments"),
               row.("portfolio_targets"),
               row.("security_identifier_aliases")
             ]}
          ] do
        {{:ok, _deleted}, queries} = capture_queries(fn -> delete(record) end)

        sent = fn pattern ->
          Enum.find_index(queries, &(&1.query =~ pattern)) ||
            flunk("#{what}: no query like #{inspect(pattern)}")
        end

        for {first, then} <- orders,
            do: assert(sent.(first) < sent.(then), "#{what}: #{inspect(then)} came first")
      end
    end

    # User story (the review of the commits after the closing act):
    # As the operator deleting a security while an agent tags one of its
    # positions,
    # I want a delete that meets a depot it did not lock first to refuse,
    # so that it never takes a depot after the security: that order closes
    # a lock cycle with the override writers, which hold the depot, then the
    # security.
    #
    # Acceptance criteria:
    # - An override committed between the delete's depot lookup and its lock
    #   on the security makes the delete answer {:error, :raced}: the
    #   security stays, and nothing is journaled.
    test "a security delete refuses a depot that gained an override after its lookup" do
      world = base_world()
      security = create_security!(name: "Late ETF", ticker: "LTE")

      override = %{
        securities_account_id: world.depot.id,
        security_id: security.id,
        bucket_id: bucket!("Late").id
      }

      mark = journal_mark()

      assert {{:error, :raced}, {1, _rows}} =
               Interleave.run(
                 LockRace.locks?("securities_accounts", "FOR NO KEY UPDATE"),
                 fn ->
                   StoredRows.under_actor!(fn ->
                     Repo.insert_all(PositionBucketOverride, [override])
                   end)
                 end,
                 fn -> delete(security) end
               )

      assert stored?(security)
      assert entries_since(mark) == []
    end

    # User story:
    # As the agent deleting a row the operator deleted a moment earlier,
    # I want the answer to be "it is gone", not a crash.
    #
    # Acceptance criteria:
    # - A delete of a row nothing references leaves exactly one entry, with
    #   the row as it was stored.
    # - A delete of a row that has vanished answers :not_found and journals
    #   nothing.
    test "a row that has vanished answers not found" do
      world = base_world()

      for {resource_type, record} <- [
            {"cash_account", cash!(world.portfolio, "Gone Cash")},
            {"securities_account", depot!(world.portfolio, world.cash, "Gone Depot")},
            {"security", create_security!(name: "Gone ETF", ticker: "GON")}
          ] do
        stored = snapshot(record)
        mark = journal_mark()

        assert {^resource_type, {:ok, _deleted}} = {resource_type, delete(record)}
        assert {resource_type, delete(record)} == {resource_type, {:error, :not_found}}

        assert [entry] = entries_since(mark)

        assert {entry.resource_type, entry.operation, entry.resource_id} ==
                 {resource_type, :delete, "#{record.id}"}

        assert {resource_type, entry.before, entry.after} == {resource_type, stored, nil}
      end
    end
  end

  # User story (ADR-0056 §2, B3):
  # As the agent that resolves ambiguous news items,
  # I want a deleted security to leave the candidates of every item that
  # listed it,
  # so that no item stays ambiguous between a security and an id that
  # answers 404.
  #
  # Acceptance criteria:
  # - An item left with one candidate is assigned to it, out of the
  #   ambiguous queue, and folded into that security's stories, as a
  #   merge's collapse assigns it.
  # - An item left with two or more stays ambiguous between them.
  # - The assigned item enters its security's scope at the delete
  #   (`scope_at`, ADR-0056 amendment of 2026-11-08, C3).
  test "a deleted security leaves the candidates of every news item" do
    alpha = watched!("Alphaport Holdings AG", "Alphaport")
    beta = watched!("Betaline Shipping AG", "Betaline")
    gamma = watched!("Gammaway Freight AG", "Gammaway")
    feed = feed!(%{class: "aggregator"})
    link = &"https://wire.example.com/n/#{&1}"

    items =
      for {n, title} <- [
            {1, "Alphaport and Betaline agree to merge"},
            {2, "Alphaport, Betaline and Gammaway form a pool"}
          ],
          do: %Parsed{title: title, link: link.(n), source_domain: "wire.example.com"}

    an_hour_ago = DateTime.add(DateTime.utc_now(), -3600)
    assert {:ok, %{stored: 2}} = Ingest.ingest(feed, items, an_hour_ago)
    [one, two] = for n <- [1, 2], do: Repo.get_by!(Item, canonical_url: link.(n))
    assert {one.assignment, Enum.sort(one.candidates)} == {:ambiguous, [alpha.id, beta.id]}

    assert {two.assignment, Enum.sort(two.candidates)} ==
             {:ambiguous, [alpha.id, beta.id, gamma.id]}

    assert {:ok, _deleted} = delete(beta)

    one = Repo.reload!(one)
    assert {one.assignment, one.security_id, one.candidates} == {:assigned, alpha.id, []}
    assert one.cluster_id, "the assigned item is folded into a story"
    # C3: it enters its security's scope at the delete, after its first sight.
    assert DateTime.compare(one.scope_at, one.first_seen_at) == :gt

    two = Repo.reload!(two)
    assert {two.assignment, Enum.sort(two.candidates)} == {:ambiguous, [alpha.id, gamma.id]}
  end

  describe "the delete path follows the disposition map (§14)" do
    # The removal writers and the declared constraints are read from
    # Portfolixir.Lifecycle.ForeignKeys, so a foreign key added to the map is
    # covered by the delete path, or this fails naming it.
    test "every :remove_journaled foreign key has a journaled remover" do
      declared =
        for %{delete: :remove_journaled, constraint: name} <- ForeignKeys.dispositions(),
            do: name

      assert Enum.sort(Delete.removers()) == Enum.sort(declared)
    end

    test "each delete declares every foreign key onto its table" do
      world = base_world()
      security = create_security!(name: "Declared ETF", ticker: "DCL")

      for {record, table} <- [
            {world.cash, "cash_accounts"},
            {world.depot, "securities_accounts"},
            {security, "securities"}
          ] do
        expected =
          for %{references: ^table, constraint: name} <- ForeignKeys.dispositions(), do: name

        declared =
          record
          |> Delete.delete_changeset()
          |> Map.fetch!(:constraints)
          |> Enum.map(& &1.constraint)

        assert Enum.sort(declared) == Enum.sort(expected), "#{table}"
      end
    end
  end
end
