defmodule Portfolixir.Journal.AllowlistTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Journal.Allowlist

  # Market-data ingestion only: quote sync and FX-rate sync. Shrinking this set
  # is fine; growing it is a deliberate ADR amendment, not a silent change.
  # ADR-0056 B7 adds the news layer's staging area: items, stories and the
  # per-feed day counters; its closing act retention's tombstones (COR2) and
  # the day's record of dropped items (COR4). Sprint 28 N3 the digest's
  # consumers: each reader's confirmed position (ADR-0056 §9). Sprint 29 H3
  # the chain reader's state row per chain (ADR-0059 §9).
  @non_journaled ~w(security_quotes exchange_rates news_items news_clusters
                    news_feed_days news_item_tombstones news_feed_drops
                    news_digest_consumers chain_reads)

  # ADR-0018 §5 scope tables plus the ADR-0027 snapshot markers. Shrinking this
  # set (arming a table) is fine; growing it is an ADR amendment.
  @unarmed_scope ~w(views view_include_buckets view_exclude_buckets securities_account_buckets
                    cash_account_buckets position_bucket_overrides depot_snapshots settings)

  # User story:
  # As the operator relying on the audit journal,
  # I want every table the journal or its guard leaves out named in a closed
  # list with its reason,
  # so that a write path cannot silently escape the audit trail (ADR-0017,
  # ADR-0018 §5).
  #
  # That each listed table exists, stands in one list only and carries no
  # guard is read off the database in `test/write_actor_test.exs`.
  test "each list of exempt tables is exactly its closed set" do
    lists = [
      {"non_journaled_tables/0", Allowlist.non_journaled_tables(), @non_journaled},
      {"unarmed_scope_tables/0", Allowlist.unarmed_scope_tables(), @unarmed_scope}
    ]

    for {name, listed, closed} <- lists do
      assert Enum.sort(listed) == Enum.sort(closed), "Allowlist.#{name} is not its closed set"
    end
  end

  test "non_journaled?/1 reflects the list" do
    assert Allowlist.non_journaled?("security_quotes")
    assert Allowlist.non_journaled?("exchange_rates")
    refute Allowlist.non_journaled?("securities")
    refute Allowlist.non_journaled?("transactions")
  end
end
