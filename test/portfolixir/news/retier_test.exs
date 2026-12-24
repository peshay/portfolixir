defmodule Portfolixir.News.RetierTest do
  # ADR-0056 E1 (amendment of 2026-11-12; Sprint 29, N1, #1444): a write to
  # `news_sources` that changes a row's tier re-rates, in its transaction,
  # the stored items that are not promoted and that the row now decides.
  # Risk tier STORED DATA: an item's tier becomes a lasting
  # `source_quality` once it is promoted (§3, D6), so every assertion here
  # names the exact tier, story and count. The order tests (a fetch and a
  # promotion racing a rating) are on two real connections in
  # `Portfolixir.LockRace.NewsRetierOrderTest`.
  #
  # Synthetic names and hosts only; every rated domain is this module's own
  # (`retier-<n>.example.org`), so no async module holds its row.
  use Portfolixir.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  import Portfolixir.NewsFixtures,
    only: [category!: 0, feed!: 1, security!: 0, security!: 1, stored_item!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.LockRace
  alias Portfolixir.News
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.News.Source
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
  alias Portfolixir.Repo

  @agent Actor.api_token_rw("synthetic-agent")
  @seeder Actor.system_job("synthetic-seed")

  defp domain, do: "retier-#{System.unique_integer([:positive])}.example.org"

  defp rate!(domain, tier, opts \\ []) do
    actor = if opts[:set_by] == :seed, do: @seeder, else: @agent
    {:ok, %Source{}} = Sources.put_source(actor, domain, tier, opts)
  end

  # One stored item of `class` from `domain`, with the tier its domain has
  # now: on `opts[:security]` (issuer and aggregator) or `opts[:category]`
  # (thematic), left between `opts[:candidates]`, or unassigned. Published
  # `opts[:at]` seconds after a fixed hour; titled `opts[:title]`; naming
  # `opts[:note_ids]`.
  defp item!(class, domain, opts) do
    at = DateTime.add(~U[2026-11-10 09:00:00.000000Z], Keyword.get(opts, :at, 0), :second)

    feed =
      case class do
        :issuer -> feed!(%{class: "issuer", security_id: opts[:security].id})
        :thematic -> feed!(%{class: "thematic", category_id: opts[:category].id})
        :aggregator -> feed!(%{class: "aggregator"})
      end

    # An aggregator's item finds its security by its words, not by its feed.
    filed =
      case {opts[:security], opts[:candidates]} do
        {nil, nil} -> %{}
        {nil, candidates} -> %{assignment: :ambiguous, candidates: Enum.map(candidates, & &1.id)}
        {security, nil} -> %{assignment: :assigned, security_id: security.id}
      end

    attrs = %{
      title: Keyword.fetch!(opts, :title),
      domain: domain,
      first_seen_at: at,
      published_at_claimed: at,
      note_ids: Keyword.get(opts, :note_ids, [])
    }

    stored_item!(feed, Map.merge(attrs, filed))
  end

  defp cluster!(security) do
    {:ok, _} = Stories.recluster({:security, security.id}, "en", DateTime.utc_now(), full: true)
  end

  defp reload(%Item{id: id}), do: Repo.get(Item, id)
  defp story_of(%Item{} = item), do: Repo.get!(Cluster, reload(item).cluster_id)

  defp members(%Cluster{id: id}),
    do: Repo.all(from(i in Item, where: i.cluster_id == ^id, select: i.id, order_by: i.id))

  # A story's own row beside the members it has: their ids, its count of
  # them, its representative and its best tier.
  defp whole(%Cluster{id: id}) do
    story = Repo.get!(Cluster, id)
    {members(story), story.member_count, story.representative_item_id, story.best_tier}
  end

  # The journal's entries of the row of `domain`, the last first.
  defp entries(domain) do
    case Repo.get_by(Source, domain: domain) do
      nil -> []
      %Source{id: id} -> Journal.list_entries(resource_type: "news_source", resource_id: "#{id}")
    end
  end

  defp last_entry(domain), do: hd(entries(domain))

  defp counts(entry),
    do: Map.take(entry.after, ~w(items_rerated items_removed items_kept_promoted))

  # Runs `rating` and moves `item` into another scope each of the first
  # `moves` times it has taken the matcher's lock, the first lock after its
  # read of the items. The move is made inside the rating's transaction, so
  # an attempt's rollback undoes it and the next one meets it anew, as one
  # more assignment in that window would. Answers the rating's result and
  # its number of attempts.
  defp while_moving(%Item{id: id}, moves, rating) do
    test = self()
    handler = {__MODULE__, make_ref()}
    matcher_lock? = LockRace.query?("/* news matcher */")

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, metadata, _config ->
          if self() == test and matcher_lock?.(metadata) do
            attempt = Process.get(handler, 0) + 1
            Process.put(handler, attempt)

            if attempt <= moves,
              do: Repo.update_all(from(i in Item, where: i.id == ^id), set: [language: "de"])
          end
        end,
        nil
      )

    result =
      try do
        rating.()
      after
        :telemetry.detach(handler)
      end

    {result, Process.get(handler, 0)}
  end

  # User story (ADR-0056 E1; triage C2 of 2026-11-10):
  # As the operator who rates a source after its items were stored,
  # I want the stored items that rating decides to carry the tier the table
  # now gives them, and each story's representative chosen again from them,
  # so that no story, digest or later research entry keeps a tier my table
  # no longer allows.
  #
  # Acceptance criteria:
  # - A write that changes a row's tier gives every unpromoted stored item
  #   it decides (the domain or a subdomain, by the longest suffix)
  #   `Sources.tier(class, rated)`, B5's cap included: an aggregator or
  #   thematic item is at most secondary; an issuer item stays primary.
  # - Each touched story's representative and best tier are chosen again by
  #   the representative rule; the story keeps its id.
  # - A row more specific than the written one keeps its items.
  # - The journal entry of the write carries, beside the prior and the new
  #   tier, items_rerated, items_removed and items_kept_promoted.
  describe "a tier change re-rates the stored items the row decides" do
    test "a downgrade re-rates them and chooses the story's representative again" do
      security = security!()
      rated = domain()
      other = domain()
      rate!(rated, :secondary)
      title = "Northwind Harbour wins a port contract"

      # The unrated domain's item is the earlier; the rated one represents
      # the story while it is secondary.
      early = item!(:aggregator, other, security: security, title: title, at: 0)
      late = item!(:aggregator, rated, security: security, title: title, at: 60)
      issuer = item!(:issuer, rated, security: security, title: "Northwind Harbour AGM date")
      open = item!(:aggregator, "markets." <> rated, title: "A market wrap", at: 30)
      cluster!(security)

      story = story_of(late)
      assert members(story) == Enum.sort([early.id, late.id])
      assert {story.representative_item_id, story.best_tier} == {late.id, :secondary}

      assert {reload(late).tier, reload(open).tier, reload(issuer).tier} ==
               {:secondary, :secondary, :primary}

      assert {:ok, %Source{tier: :awareness, set_by: :hand}} =
               Sources.put_source(@agent, rated, :awareness)

      assert reload(late).tier == :awareness
      assert reload(open).tier == :awareness
      assert reload(early).tier == :awareness
      assert reload(issuer).tier == :primary

      story = Repo.get!(Cluster, story.id)
      assert members(story) == Enum.sort([early.id, late.id])
      assert {story.representative_item_id, story.best_tier} == {early.id, :awareness}

      entry = last_entry(rated)
      assert {entry.before["tier"], entry.after["tier"]} == {"secondary", "awareness"}

      assert counts(entry) == %{
               "items_rerated" => 2,
               "items_removed" => 0,
               "items_kept_promoted" => 0
             }
    end

    test "an upgrade re-rates them up to B5's cap, the first rating of a domain included" do
      security = security!()
      category = category!()
      unrated = domain()
      other = domain()
      title = "Northwind Harbour opens a terminal"

      early = item!(:aggregator, other, security: security, title: title, at: 0)
      late = item!(:aggregator, unrated, security: security, title: title, at: 60)
      issuer = item!(:issuer, unrated, security: security, title: "Northwind Harbour dividend")
      thematic = item!(:thematic, "www." <> unrated, category: category, title: "Water week")
      cluster!(security)
      {:ok, _} = Stories.recluster({:category, category.id}, "en", DateTime.utc_now(), full: true)

      story = story_of(late)
      assert {story.representative_item_id, story.best_tier} == {early.id, :awareness}

      assert {:ok, %Source{tier: :primary}} = Sources.put_source(@agent, unrated, :primary)

      # B5: an aggregator or a thematic item is at most secondary.
      assert reload(late).tier == :secondary
      assert reload(thematic).tier == :secondary
      assert reload(issuer).tier == :primary
      assert reload(early).tier == :awareness

      story = Repo.get!(Cluster, story.id)
      assert {story.representative_item_id, story.best_tier} == {late.id, :secondary}
      assert story_of(thematic).best_tier == :secondary

      entry = last_entry(unrated)
      assert {entry.before, entry.after["tier"]} == {nil, "primary"}

      assert counts(entry) == %{
               "items_rerated" => 2,
               "items_removed" => 0,
               "items_kept_promoted" => 0
             }
    end

    test "a more specific row elsewhere keeps its items; the result follows the rows" do
      parent = domain()
      child = "markets." <> parent
      rate!(child, :awareness)

      direct = item!(:aggregator, "news." <> parent, title: "Harbour wrap one")
      covered = item!(:aggregator, child, title: "Harbour wrap two")
      deeper = item!(:aggregator, "x." <> child, title: "Harbour wrap three")

      rate!(parent, :secondary)

      assert {reload(direct).tier, reload(covered).tier, reload(deeper).tier} ==
               {:secondary, :awareness, :awareness}

      assert counts(last_entry(parent))["items_rerated"] == 1

      # Two overlapping rows: each re-rates only what its own row decides.
      rate!(child, :secondary)
      rate!(parent, :awareness)

      assert {reload(direct).tier, reload(covered).tier, reload(deeper).tier} ==
               {:awareness, :secondary, :secondary}

      assert counts(last_entry(child))["items_rerated"] == 2
      assert counts(last_entry(parent))["items_rerated"] == 1
    end
  end

  # User story (ADR-0056 §3, E1 rule 1):
  # As the operator who rates or blocks one domain,
  # I want the stored items it reaches to be the ones the next fetch reads
  # that rating for,
  # so that a rating never takes another source's items along, and a
  # subdomain never escapes it.
  #
  # Acceptance criteria:
  # - A row reaches its domain and every subdomain, not a name that only
  #   looks alike, its own parent, or a domain that starts with its labels.
  # - However the name is spelled, it is one row. `www.` is taken off once,
  #   so `www.www.<domain>` is the row `www.<domain>`, which `www.<domain>`
  #   itself does not read.
  # - A rating and a block reach the same items, count each of them, and
  #   leave every item with the tier the ingest gives its domain.
  test "a row decides the items whose domain the ingest looks up in it, and no others" do
    [d, spelled, twice] = for _ <- 1..3, do: domain()
    puny = "xn--bcher-#{System.unique_integer([:positive])}-kva.example"

    for {what, written, stored, covered, outside} <- [
          {"a domain", d, d, [d, "x.#{d}", "deep.x.#{d}", "www.#{d}", "www.www.#{d}"],
           [
             "evil-#{d}",
             "x#{d}",
             "#{d}x",
             "#{d}.evil.net",
             String.replace(d, ".example.org", "-example.org"),
             "example.org"
           ]},
          {"a domain in capitals, with www., spaces and a last dot",
           "  WWW.#{String.upcase(spelled)}.  ", spelled, [spelled, "news.#{spelled}"], []},
          {"a domain under two www.", "www.www.#{twice}", "www.#{twice}",
           ["www.www.#{twice}", "a.www.#{twice}"], [twice, "www.#{twice}"]},
          {"an international name in its stored form", puny, puny, ["news.#{puny}"],
           ["news.#{String.replace_prefix(puny, "xn--", "")}"]}
        ] do
      domains = covered ++ outside
      items = for name <- domains, do: item!(:aggregator, name, title: name)

      tiers = fn inside ->
        Map.new(domains, &{&1, if(&1 in covered, do: inside, else: :awareness)})
      end

      for {tier, counted, left} <- [
            {:secondary, "items_rerated", :secondary},
            {:blocked, "items_removed", nil}
          ] do
        assert {:ok, %Source{domain: row}} = Sources.put_source(@agent, written, tier)
        assert {what, row} == {what, stored}

        now = Map.new(items, &{&1.domain, (item = reload(&1)) && item.tier})
        assert {what, now} == {what, tiers.(left)}
        looked_up = Map.new(domains, &{&1, Sources.tier_for(&1, :aggregator)})
        assert {what, looked_up} == {what, tiers.(tier)}
        assert {what, counts(last_entry(stored))[counted]} == {what, length(covered)}
      end
    end
  end

  # User story (ADR-0056 E1, "Order"):
  # As the operator who rates a source while my agent assigns its items,
  # I want the rating to start again when an item moved to another story
  # under it, and to be refused when that goes on,
  # so that no rating is written whose items it did not re-rate.
  #
  # Acceptance criteria:
  # - Two moves: the third attempt writes and re-rates the item.
  # - Three: the write is refused on the domain, asking to send it again,
  #   and leaves the row, the journal and the item as they were; a first
  #   rating leaves no row.
  test "a rating whose items move meanwhile runs again, at most three times" do
    security = security!()

    refused = %{
      domain: ["its items moved between stories while it was rated: send it again"]
    }

    for {what, prior, tier, moves, answer, row, item_tier, journaled} <- [
          {"two moves", :secondary, :awareness, 2, :awareness, :awareness, :awareness, 1},
          {"three moves", :secondary, :awareness, 3, refused, :secondary, :secondary, 0},
          {"three moves under a first rating", nil, :secondary, 3, refused, nil, :awareness, 0}
        ] do
      rated = domain()
      if prior, do: rate!(rated, prior)
      # Assigned, but in no story yet: its language can change without one.
      item = item!(:aggregator, rated, security: security, title: "A moving wrap")
      written = length(entries(rated))

      {result, attempts} =
        while_moving(item, moves, fn -> Sources.put_source(@agent, rated, tier) end)

      answered =
        case result do
          {:ok, source} -> source.tier
          {:error, changeset} -> errors_on(changeset)
        end

      assert {what, answered, attempts} == {what, answer, 3}
      source = Repo.get_by(Source, domain: rated)
      assert {what, source && source.tier} == {what, row}
      assert {what, length(entries(rated)) - written} == {what, journaled}
      assert %Item{language: "en", tier: now} = reload(item)
      assert {what, now} == {what, item_tier}
    end
  end

  # User story (ADR-0056 E1 rules 3 and 4; §12):
  # As the operator who blocks a source after its items were stored,
  # I want its stored items that no entry names removed, as the ingest
  # would not have stored them, and their stories kept whole,
  # so that a blocked source stands for no story and can never become a
  # research entry's source.
  #
  # Acceptance criteria:
  # - Every unpromoted item the blocked row decides is removed, whatever
  #   its class: assigned ones leave their stories through
  #   `Stories.remove/5` (a story left without a member is deleted, one that
  #   lost a member keeps its id, is recounted and represented by the best
  #   member left), those in no story, unassigned or left between several
  #   securities, are deleted.
  # - The journal entry counts them in items_removed.
  # - A later fetch that lists one again drops it as blocked
  #   (`dropped_blocked`); no tombstone is needed.
  describe "a block removes the unpromoted items it decides" do
    test "through their stories, and a later fetch drops them at ingest" do
      security = security!()
      blocked = domain()
      other = domain()
      rate!(blocked, :secondary)
      shared = "Northwind Harbour signs a charter"

      kept = item!(:aggregator, other, security: security, title: shared, at: 0)
      lost = item!(:aggregator, blocked, security: security, title: shared, at: 60)
      alone = item!(:aggregator, blocked, security: security, title: "Harbour rumour mill")
      issuer = item!(:issuer, "ir." <> blocked, security: security, title: "Northwind results")
      cluster!(security)

      shared_story = story_of(kept)
      alone_story = story_of(alone)
      issuer_story = story_of(issuer)
      assert shared_story.representative_item_id == lost.id
      assert shared_story.member_count == 2

      feed = feed!(%{class: "aggregator"})

      parsed = %Parsed{
        title: "A wrap naming nobody",
        link: "https://search.example.com/r?u=retier-block",
        source_domain: blocked
      }

      {:ok, %{stored: 1}} = Ingest.ingest(feed, [parsed], DateTime.utc_now())
      open = Repo.get_by!(Item, feed_id: feed.id)
      assert {open.assignment, open.tier} == {:unassigned, :secondary}

      between =
        item!(:aggregator, "x." <> blocked,
          candidates: [security, security!("Southwind Harbour AG")],
          title: "A wrap naming two"
        )

      stories = Enum.sort([shared_story.id, alone_story.id, issuer_story.id])
      assert Repo.all(from(c in Cluster, select: c.id, order_by: c.id)) == stories

      assert {:ok, %Source{tier: :blocked}} = Sources.put_source(@agent, blocked, :blocked)

      for item <- [lost, alone, issuer, open, between], do: assert(reload(item) == nil)
      assert reload(kept).tier == :awareness

      assert Repo.all(from(c in Cluster, select: c.id)) == [shared_story.id]
      assert whole(shared_story) == {[kept.id], 1, kept.id, :awareness}

      assert counts(last_entry(blocked)) == %{
               "items_rerated" => 0,
               "items_removed" => 5,
               "items_kept_promoted" => 0
             }

      assert {:ok, %{stored: 0, known: 0, dropped_blocked: 1}} =
               Ingest.ingest(feed, [parsed], DateTime.utc_now())
    end

    test "a category's story loses its representative and stays whole" do
      category = category!()
      blocked = domain()
      rate!(blocked, :secondary)
      title = "Water week opens in the harbour"

      kept = item!(:thematic, domain(), category: category, title: title, at: 0)
      lost = item!(:thematic, blocked, category: category, title: title, at: 60)
      {:ok, _} = Stories.recluster({:category, category.id}, "en", DateTime.utc_now(), full: true)

      story = story_of(kept)
      assert whole(story) == {Enum.sort([kept.id, lost.id]), 2, lost.id, :secondary}

      rate!(blocked, :blocked)

      assert reload(lost) == nil
      assert whole(story) == {[kept.id], 1, kept.id, :awareness}
    end
  end

  # User story (ADR-0056 E1 rule 5; ADR-0044):
  # As the operator whose research log names a story's items,
  # I want an item that was promoted to keep the tier it was promoted at,
  # whatever its source is rated later, and the rating to say how many it
  # left,
  # so that the item and the append-only entry never disagree about the
  # moment it was written.
  #
  # Acceptance criteria:
  # - A downgrade and a block leave a promoted item's tier, status and
  #   story as they are, and the note's source_quality with them.
  # - An item that names a note without being promoted is kept the same way,
  #   whether a security holds it or none does.
  # - Each write counts them in items_kept_promoted, and neither re-rates
  #   nor removes them; an item beside them that names no note follows the
  #   rating.
  # - A member that joined the story after its promotion is no part of the
  #   entry: a block removes it, and the promoted one represents the story.
  describe "a promoted item keeps its tier" do
    test "a downgrade and a block leave it, and count it" do
      security = security!()
      rated = domain()
      rate!(rated, :secondary)

      member = item!(:aggregator, rated, security: security, title: "Northwind wins a tender")
      # A note id no note has: what counts is that the item names one.
      noted = [security: security, title: "Harbour strike ends", note_ids: [9_999_001]]
      noted = item!(:aggregator, rated, noted)
      open = item!(:aggregator, rated, title: "A noted wrap", note_ids: [9_999_001])
      plain = item!(:aggregator, rated, title: "A plain wrap")
      cluster!(security)
      story = story_of(member)

      {:ok, %SecurityNote{source_quality: :unverified} = note} =
        News.append_note_from_story(
          @agent,
          %{"security_id" => security.id, "author" => "agent", "body" => "Kept."},
          story.id
        )

      assert reload(member).status == :promoted

      for {tier, plain_tier, moved} <- [
            {:awareness, :awareness, %{"items_rerated" => 1, "items_removed" => 0}},
            {:blocked, nil, %{"items_rerated" => 0, "items_removed" => 1}}
          ] do
        assert {:ok, %Source{tier: ^tier}} = Sources.put_source(@agent, rated, tier)

        assert %Item{tier: :secondary, status: :promoted, note_ids: [note_id]} = reload(member)
        assert note_id == note.id
        assert story_of(member).id == story.id
        assert {reload(noted).tier, reload(open).tier} == {:secondary, :secondary}
        plain = reload(plain)
        assert {tier, plain && plain.tier} == {tier, plain_tier}
        assert counts(last_entry(rated)) == Map.put(moved, "items_kept_promoted", 3)
      end

      assert Repo.get!(SecurityNote, note.id).source_quality == :unverified
    end

    test "a member that joined the story after its promotion goes with a block" do
      security = security!()
      rated = domain()
      rate!(rated, :secondary)
      title = "Northwind Harbour wins the canal tender"

      first = item!(:aggregator, domain(), security: security, title: title, at: 0)
      cluster!(security)
      story = story_of(first)

      {:ok, _note} =
        News.append_note_from_story(
          @agent,
          %{"security_id" => security.id, "author" => "agent", "body" => "Kept."},
          story.id
        )

      # Its better tier makes the later member the representative.
      late = item!(:aggregator, rated, security: security, title: title, at: 60)
      cluster!(security)
      assert whole(story) == {Enum.sort([first.id, late.id]), 2, late.id, :secondary}

      rate!(rated, :blocked)

      assert reload(late) == nil
      assert %Item{status: :promoted, tier: :awareness} = reload(first)
      assert whole(story) == {[first.id], 1, first.id, :awareness}
    end
  end

  # User story (ADR-0056 E1 "Which writes"; Sprint 29 plan D-7):
  # As the operator who corrected a source by hand,
  # I want a later seed of the same domain to change nothing, stored items
  # included, while a seed onto a domain nobody rated by hand re-rates as a
  # hand write does,
  # so that a seed never undoes my correction through the items, and a
  # changed default leaves no frozen tier behind.
  #
  # Acceptance criteria:
  # - A seed write onto a hand row answers {:kept, row}, journals nothing
  #   and leaves every stored item's tier as it is.
  # - A seed write onto a seed row that changes its tier re-rates, journaled
  #   under the seed's actor with its counts.
  # - A write that changes the row but not its tier (a hand write of the
  #   seed's tier) re-rates nothing and counts zero.
  # - Nor does one that leaves every item the tier it has: `primary` over
  #   `secondary` (B5 caps an aggregator's item, an issuer's is primary
  #   already), or a first `awareness`, which an unrated domain's items have.
  #   The same write again is no write.
  describe "which writes re-rate" do
    test "a seed onto a hand row is a no-op; onto a seed row it re-rates" do
      by_hand = domain()
      seeded = domain()
      rate!(by_hand, :secondary)
      rate!(seeded, :secondary, set_by: :seed)

      hand_item = item!(:aggregator, by_hand, title: "Harbour wrap by hand")
      seed_item = item!(:aggregator, seeded, title: "Harbour wrap seeded")
      entries_before = length(Journal.list_entries(resource_type: "news_source"))

      assert {:kept, %Source{tier: :secondary, set_by: :hand}} =
               Sources.put_source(@seeder, by_hand, :blocked, set_by: :seed)

      assert %Item{tier: :secondary} = reload(hand_item)
      assert length(Journal.list_entries(resource_type: "news_source")) == entries_before

      assert {:ok, %Source{tier: :awareness, set_by: :seed}} =
               Sources.put_source(@seeder, seeded, :awareness, set_by: :seed)

      assert reload(seed_item).tier == :awareness
      entry = last_entry(seeded)
      assert entry.actor_label == "synthetic-seed"
      assert counts(entry)["items_rerated"] == 1

      # The hand write of the seed's tier changes set_by only.
      assert {:ok, %Source{tier: :awareness, set_by: :hand}} =
               Sources.put_source(@agent, seeded, :awareness)

      assert reload(seed_item).tier == :awareness

      assert counts(last_entry(seeded)) == %{
               "items_rerated" => 0,
               "items_removed" => 0,
               "items_kept_promoted" => 0
             }
    end

    test "a write that leaves every item its tier counts none" do
      security = security!()

      for {what, prior, tier, journaled} <- [
            {"the same tier again", :secondary, :secondary, 0},
            {"primary over secondary", :secondary, :primary, 1},
            {"a first awareness", nil, :awareness, 1}
          ] do
        rated = domain()
        if prior, do: rate!(rated, prior)

        items = [
          item!(:aggregator, "x." <> rated, title: "Harbour wrap"),
          item!(:issuer, "ir." <> rated, security: security, title: "Northwind results #{tier}")
        ]

        before = Enum.map(items, &reload/1)
        written = length(entries(rated))

        assert {^what, {:ok, %Source{tier: ^tier}}} =
                 {what, Sources.put_source(@agent, rated, tier)}

        assert {what, Enum.map(items, &reload/1)} == {what, before}
        assert {what, length(entries(rated)) - written} == {what, journaled}

        assert {what, counts(last_entry(rated))} ==
                 {what, %{"items_rerated" => 0, "items_removed" => 0, "items_kept_promoted" => 0}}
      end
    end
  end
end
