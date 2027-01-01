defmodule Portfolixir.Repo.Migrations.RefuseANewsItemItsFeedIsNotBoundTo do
  @moduledoc """
  ADR-0056 §4, #1497: an issuer's, a regulator's and a thematic feed's item is
  filed under the security or category its feed names. The ingest reads the
  feed under its lock and files by that row; this is the database's backstop
  for a writer that files by an older read.

  **A trigger, not a foreign key.** A key on `(feed_id, security_id)` would
  refuse every aggregator item a match has assigned, because an aggregator
  names no security. Telling the two apart in a key needs a column of its own
  on every stored item, a rewrite of the table. And the key would be checked
  between a merge's two moves, the feed's and its items', unless it waited for
  the commit, which the test sandbox never reaches.

  **A new item only.** An item stored before its feed moved is not checked, so
  a merge, a correction and a row an earlier release filed by an old binding
  block nothing. The feed's side is the application's: a feed with stored
  items keeps its binding (`Portfolixir.News.put_feed/3`).

  The feed's row is read `FOR SHARE`, so a binding cannot change between the
  check and the commit; the ingest holds it `FOR UPDATE` already. It raises a
  `check_violation` naming `news_items_feed_binding_check`, which
  `Portfolixir.News.Item.changeset/2` answers as an error on `feed_id`.

  Additive: one function and one trigger, over no stored row.
  """
  use Ecto.Migration

  def up do
    execute("""
    CREATE FUNCTION portfolixir_refuse_news_item_of_another_binding()
    RETURNS trigger AS $$
    DECLARE
      feed record;
    BEGIN
      SELECT security_id, category_id INTO feed
        FROM news_feeds WHERE id = NEW.feed_id FOR SHARE;

      IF FOUND AND (feed.security_id, feed.category_id)
           IS DISTINCT FROM (NEW.security_id, NEW.category_id) THEN
        RAISE EXCEPTION
          'news feed % is bound to another security or category than its item', NEW.feed_id
          USING ERRCODE = 'check_violation',
                CONSTRAINT = 'news_items_feed_binding_check',
                TABLE = 'news_items',
                COLUMN = 'feed_id';
      END IF;

      RETURN NULL;
    END;
    $$ LANGUAGE plpgsql;
    """)

    # After the row's own checks, which name what is wrong with it alone.
    execute("""
    CREATE TRIGGER news_items_refuse_another_binding
      AFTER INSERT ON news_items
      FOR EACH ROW WHEN (NEW.feed_id IS NOT NULL AND NEW.class <> 'aggregator')
      EXECUTE FUNCTION portfolixir_refuse_news_item_of_another_binding();
    """)
  end

  def down do
    execute("DROP TRIGGER news_items_refuse_another_binding ON news_items;")
    execute("DROP FUNCTION portfolixir_refuse_news_item_of_another_binding();")
  end
end
