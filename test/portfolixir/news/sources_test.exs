defmodule Portfolixir.News.SourcesTest do
  # ADR-0056 §3 and B5 (Sprint 27, N5): the tier table and the tier an item
  # is stored with. Synthetic domains only, every rated one this module's
  # own (`*.sources-test.example.*`): a domain two async modules rate holds
  # the unique index under one's uncommitted row and blocks the other
  # (Sprint 28, #1424's likely flake). What a rating does to the stored items
  # is retier_test's.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.News.Source
  alias Portfolixir.News.Sources
  alias Portfolixir.Repo

  @agent Actor.api_token_rw("synthetic-agent")
  @seeder Actor.system_job("synthetic-seed")

  # User story (ADR-0056 §3, B5):
  # As the operator and the agent who read a story's tier,
  # I want an item's tier to come from the source table, with `primary`
  # given only by construction to an issuer's or a regulator's own feed,
  # so that no claim inside an item, and no domain an aggregator names,
  # makes its item primary.
  #
  # Acceptance criteria:
  # - An unknown domain reads `awareness`.
  # - An `issuer` or `regulatory` item is `primary` whatever its domain's
  #   row says, unless the domain is `blocked`, which drops it.
  # - An `aggregator` or `thematic` item takes its domain's tier, capped
  #   at `secondary`: a domain rated `primary` gives `secondary`.
  # - A `blocked` domain answers `blocked` for every class.
  # - A domain's row covers its subdomains unless a subdomain has a row
  #   of its own; `www.` and case do not matter.
  describe "tier_for/2 (§3, B5)" do
    test "an item's tier follows its class and its domain's rating" do
      ratings = [nil, :awareness, :secondary, :primary, :blocked]
      by_construction = [:primary, :primary, :primary, :primary, :blocked]
      by_domain = [:awareness, :awareness, :secondary, :secondary, :blocked]

      for {class, tiers} <- [
            issuer: by_construction,
            regulatory: by_construction,
            aggregator: by_domain,
            thematic: by_domain
          ],
          do: assert({class, Enum.map(ratings, &Sources.tier(class, &1))} == {class, tiers})

      # The same rule on a stored rating, and on a domain without one.
      {:ok, _} = Sources.put_source(@agent, "wire.sources-test.example.com", :primary)
      assert Sources.tier_for("wire.sources-test.example.com", :aggregator) == :secondary
      assert Sources.tier_for("wire.sources-test.example.com", :issuer) == :primary
      assert Sources.tier_for("unrated.example.com", :aggregator) == :awareness
    end

    test "a blocked domain is blocked for every class, its subdomains with it" do
      {:ok, _} = Sources.put_source(@agent, "spam.sources-test.example.net", :blocked)

      for domain <- ["spam.sources-test.example.net", "deep.cdn.spam.sources-test.example.net"],
          class <- [:issuer, :regulatory, :aggregator, :thematic],
          do:
            assert({domain, class, Sources.tier_for(domain, class)} == {domain, class, :blocked})

      for {domain, blocked?} <- [
            {"spam.sources-test.example.net", true},
            {"WWW.Spam.Sources-Test.Example.Net.", true},
            {"x.spam.sources-test.example.net", true},
            {"notspam.sources-test.example.net", false},
            {"example.net", false},
            {"unrated.example.org", false}
          ],
          do: assert({domain, Sources.blocked?(domain)} == {domain, blocked?})
    end

    test "a subdomain's own row wins over its parent's; www and case do not matter" do
      {:ok, _} = Sources.put_source(@agent, "daily.sources-test.example.com", :secondary)
      {:ok, _} = Sources.put_source(@agent, "blog.daily.sources-test.example.com", :awareness)

      assert Sources.tier_for("www.daily.sources-test.example.com", :aggregator) == :secondary
      assert Sources.tier_for("Markets.Daily.Sources-Test.Example.COM", :aggregator) == :secondary
      assert Sources.tier_for("blog.daily.sources-test.example.com", :aggregator) == :awareness
      assert Sources.tier_for("a.blog.daily.sources-test.example.com", :aggregator) == :awareness

      assert Sources.lookup([
               "markets.daily.sources-test.example.com",
               "blog.daily.sources-test.example.com",
               "x.example"
             ]) ==
               %{
                 "markets.daily.sources-test.example.com" => :secondary,
                 "blog.daily.sources-test.example.com" => :awareness
               }
    end

    # N-11: what a lookup costs is bounded by the names it is given, not by
    # their labels. A name longer than a domain name (253 bytes) is no
    # domain: it is looked up as itself only, so no row decides it. A
    # single-label row still matches only itself.
    test "a name longer than a domain name is looked up as itself only" do
      {:ok, _} = Sources.put_source(@agent, "long.sources-test.example.net", :blocked)
      {:ok, _} = Sources.put_source(@agent, "sources-test-single", :blocked)

      inside = String.duplicate("a.", 100) <> "long.sources-test.example.net"
      beyond = String.duplicate("a.", 300) <> "long.sources-test.example.net"
      assert byte_size(inside) <= 253 and byte_size(beyond) > 253

      assert Sources.lookup([inside, beyond]) == %{inside => :blocked}
      refute Sources.blocked?(beyond)

      assert Sources.blocked?("sources-test-single")
      refute Sources.blocked?("x.sources-test-single")
    end
  end

  # User story (ADR-0056 §3, B7; ADR-0044 §2's invariant):
  # As the operator or the agent correcting a source's tier by hand,
  # I want my correction kept when a seed later rates the same domain,
  # and every write journaled with who made it,
  # so that a seed never silently undoes a judgement, and a tier change
  # can be traced to its writer.
  #
  # Acceptance criteria:
  # - The domain is stored normalized: trimmed, lower-case, without a
  #   trailing dot or a leading `www.`.
  # - A hand write overwrites a seed's row and a hand row; a seed write
  #   overwrites a seed's row, and leaves a hand row as it is
  #   (`{:kept, row}`).
  # - Every write that changes the row is one journal entry under its actor,
  #   `news_source`, with the before and after images; a kept row and an
  #   identical write record none.
  # - A tier outside the four or a malformed domain is a changeset error.
  describe "put_source/4 (§3, B7)" do
    test "a hand correction is never overwritten by a later seed, each change journaled once" do
      domain = "wire.sources-test.example.com"

      # The writes on one domain, in turn: by whom, the tier sent, the answer
      # with the row it leaves, and what the journal gains.
      writes = [
        {"a seed's first", :seed, :secondary, {:ok, :secondary, :seed}, [{nil, "secondary"}]},
        {"a seed over a seed", :seed, :awareness, {:ok, :awareness, :seed},
         [{"secondary", "awareness"}]},
        {"a hand over a seed", :hand, :primary, {:ok, :primary, :hand},
         [{"awareness", "primary"}]},
        {"the same again", :hand, :primary, {:ok, :primary, :hand}, []},
        {"a seed over a hand", :seed, :blocked, {:kept, :primary, :hand}, []},
        {"a hand over a hand", :hand, :blocked, {:ok, :blocked, :hand}, [{"primary", "blocked"}]}
      ]

      Enum.reduce(writes, {nil, 0}, fn {name, by, tier, answer, gained}, {id, journaled} ->
        actor = if by == :seed, do: @seeder, else: @agent

        {told, row} =
          Sources.put_source(actor, " WWW.Wire.Sources-Test.Example.com. ", tier, set_by: by)

        assert {name, {told, row.tier, row.set_by}} == {name, answer}
        assert {name, Repo.all(Source)} == {name, [row]}
        assert row.domain == domain
        assert id in [nil, row.id]

        entries = Journal.list_entries(resource_type: "news_source", order: :asc)
        new = Enum.drop(entries, journaled)

        assert {name, Enum.map(new, &{&1.before["tier"], &1.after["tier"]})} == {name, gained}

        for entry <- new do
          assert {entry.actor_type, entry.actor_label} == {actor.type, actor.label}
          assert {entry.operation, entry.resource_id} == {:upsert, to_string(row.id)}
          assert entry.after["set_by"] == to_string(by)
        end

        {row.id, length(entries)}
      end)
    end

    test "a bad tier or domain is a changeset error, and nothing is written" do
      assert {:error, changeset} =
               Sources.put_source(@agent, "daily.sources-test.example.com", :gold)

      assert %{tier: ["is invalid"]} = errors_on(changeset)

      assert {:error, changeset} = Sources.put_source(@agent, "https://x.example/a", :secondary)
      assert %{domain: [_message]} = errors_on(changeset)

      assert {:error, changeset} = Sources.put_source(@agent, "bücher.example", :secondary)
      assert %{domain: [_message]} = errors_on(changeset)

      assert Repo.aggregate(Source, :count) == 0
      assert Journal.list_entries(resource_type: "news_source") == []
    end
  end

  # User story (ADR-0056 §3):
  # As the operator who rates a source once,
  # I want the spellings a feed gives a host name read as the one name the
  # table holds,
  # so that a rating reaches every item of its source.
  #
  # Acceptance criteria:
  # - A name is trimmed and lower-cased; a trailing dot and one leading `www.`
  #   go, and no other part of it.
  # - An international name stays in its own letters. The table stores punycode
  #   only, so it matches no row and reads `awareness`.
  test "normalize_domain/1 reads the spellings of a host name as one" do
    for {spelling, stored} <- [
          {"  WWW.Example.COM. ", "example.com"},
          {"www.www.example.com", "www.example.com"},
          {"www", "www"},
          {"news.example.com", "news.example.com"},
          {"Bücher.example", "bücher.example"}
        ],
        do: assert({spelling, Sources.normalize_domain(spelling)} == {spelling, stored})

    assert Sources.tier_for("Bücher.example", :aggregator) == :awareness
  end
end
