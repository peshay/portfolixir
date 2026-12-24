defmodule Portfolixir.SeededUpgrade.NewsTest do
  # ADR-0056 (Sprint 27, N2 and the closing act): the news layer's migrations
  # over the rows an earlier release left (docs/development/guide.md,
  # "Upgrade migrations over legacy rows"). The first two follow each other,
  # so one upgrade runs both: the new tables, whose foreign keys point at the
  # catalog an instance already holds, and three columns with CHECKs and a
  # NOT NULL on `securities`. The third adds `news_items.scope_at`,
  # backfilled, with a CHECK and a NOT NULL. Every value is synthetic.
  #
  # async: false -- see Portfolixir.SeededUpgrade, "Where the cases run".
  use ExUnit.Case, async: false

  import Portfolixir.SeededUpgrade, only: [insert!: 3, journaled!: 2, query!: 2, query!: 3]

  alias Portfolixir.SeededUpgrade

  @moduletag :seeded_upgrade

  # The migrations before each upgrade.
  @before_news 20_261_105_170_000
  @before_scope_at 20_261_108_130_600

  # User story (ADR-0056 §2, §4):
  # As the operator upgrading an instance whose catalog holds securities of
  # every kind and a classification of my own,
  # I want the news layer added without touching a row,
  # so that the release boots, the first feed can be registered at once, and
  # every security reads as having no CIK, no aliases and no watch until I
  # or the agent set them.
  #
  # Acceptance criteria:
  # - Seeded with a security carrying the bond master data, one with only a
  #   name, and a category, the database migrates to head through both
  #   migrations and holds both securities, news_cik NULL, news_aliases []
  #   and news_watch false.
  # - After the upgrade, an issuer feed on a seeded security and a thematic
  #   feed on the seeded category are stored; an issuer feed without a
  #   security is refused by its binding check, a CIK of the wrong shape by
  #   its own.
  @tag seeded_upgrade: [20_261_107_120_000, 20_261_107_120_100]
  test "the news tables and identity do not stop the upgrade over a catalog",
       %{seeded_upgrade: migrations} do
    upgrade = SeededUpgrade.upgrade!(from: @before_news, seed: &seed_catalog/1)
    seeded = upgrade.seeded

    assert migrations -- upgrade.migrated == []
    assert List.last(upgrade.migrated) == SeededUpgrade.head()

    assert query!(
             upgrade,
             "SELECT name, news_cik, news_aliases, news_watch FROM securities ORDER BY id"
           ).rows == [["Gamma 2.5% 2031", nil, [], false], ["Delta", nil, [], false]]

    # Feeds are journal-armed (B7): each write names an actor.
    journaled!(upgrade, fn ->
      insert_feed!(upgrade, class: "issuer", security_id: seeded.bond)
      insert_feed!(upgrade, class: "thematic", category_id: seeded.category)
    end)

    assert_raise Postgrex.Error, ~r/news_feeds_binding_check/, fn ->
      journaled!(upgrade, fn -> insert_feed!(upgrade, class: "issuer") end)
    end

    assert query!(upgrade, "SELECT count(*) FROM news_feeds").rows == [[2]]

    assert_raise Postgrex.Error, ~r/securities_news_cik_check/, fn ->
      journaled!(upgrade, fn ->
        query!(upgrade, "UPDATE securities SET news_cik = '123' WHERE id = $1", [seeded.bond])
      end)
    end
  end

  # User story (ADR-0056 amendment of 2026-11-08, C3; Sprint 27 closing
  # act, COR3):
  # As the operator upgrading an instance that has collected news,
  # I want the column that says when an item entered its scope added and
  # filled from each stored item's first sight,
  # so that the release boots and a `since` read answers as it did.
  #
  # Acceptance criteria:
  # - Seeded with an aggregator feed and an unassigned item, the database
  #   migrates to head and the item reads `scope_at` = `first_seen_at`.
  # - A `scope_at` before the first sight written afterwards is refused.
  @tag seeded_upgrade: 20_261_108_140_000
  test "scope_at does not stop the upgrade over stored news items",
       %{seeded_upgrade: migration} do
    upgrade = SeededUpgrade.upgrade!(from: @before_scope_at, seed: &seed_item/1)
    item = upgrade.seeded

    assert migration in upgrade.migrated

    assert query!(upgrade, "SELECT scope_at = first_seen_at FROM news_items WHERE id = $1", [item]).rows ==
             [[true]]

    assert_raise Postgrex.Error, ~r/news_items_scope_at_check/, fn ->
      query!(
        upgrade,
        "UPDATE news_items SET scope_at = first_seen_at - interval '1 second' WHERE id = $1",
        [item]
      )
    end
  end

  defp seed_catalog(db) do
    bond =
      insert!(db, "securities",
        name: "Gamma 2.5% 2031",
        currency_code: "EUR",
        coupon_rate: Decimal.new("2.5"),
        maturity_date: ~D[2031-06-01]
      )

    insert!(db, "securities", name: "Delta", currency_code: "USD")

    themes = insert!(db, "classifications", name: "Themes")

    category =
      insert!(db, "classification_categories", classification_id: themes, name: "Water")

    %{bond: bond, category: category}
  end

  defp seed_item(db) do
    insert!(db, "news_items",
      feed_id: insert_feed!(db, class: "aggregator"),
      class: "aggregator",
      assignment: "unassigned",
      first_seen_at: ~N[2026-11-07 09:00:00],
      published_at: ~N[2026-11-07 09:00:00],
      title: "Synthetic headline",
      canonical_url: "https://press.example.com/1",
      domain: "press.example.com",
      tier: "secondary",
      language: "en",
      content_hash: String.duplicate("a", 64),
      title_norm_hash: String.duplicate("a", 64),
      title_words: ["headline", "synthetic"]
    )
  end

  defp insert_feed!(db, fields) do
    url = "https://feeds.example.com/#{System.unique_integer([:positive])}"
    insert!(db, "news_feeds", fields ++ [url: url, interval_minutes: 15, language: "en"])
  end
end
