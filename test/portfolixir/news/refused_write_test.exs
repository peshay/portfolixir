defmodule Portfolixir.News.RefusedWriteTest do
  # One write the database refuses never stops the others (ADR-0056 §2, A1).
  # Not async: a case adds a check to a news table inside its sandbox
  # transaction (rolled back with it), which locks the table for every other
  # test meanwhile.
  use Portfolixir.DataCase, async: false

  @moduletag :capture_log

  import Ecto.Query
  import Portfolixir.NewsFixtures

  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.Repo

  # User story:
  # As the operator whose feed may carry one item the database will not take,
  # I want that item refused alone, and the rest of the answer stored,
  # so that one bad item cannot stop a feed from storing anything.
  #
  # Acceptance criteria:
  # - An item the database refuses where the changeset did not is counted
  #   `invalid` in its own savepoint; the items before and after it in the
  #   same answer are stored.
  test "an item the database refuses is invalid alone" do
    feed = feed!(%{class: "issuer", security_id: security!().id})

    Repo.query!(
      "ALTER TABLE news_items ADD CONSTRAINT synthetic_refusal " <>
        "CHECK (title <> 'Refused by the database')"
    )

    items =
      for {title, n} <- Enum.with_index(["First", "Refused by the database", "Third"]),
          do: %Parsed{title: title, link: "https://newsroom.example.com/n/#{n}"}

    assert {:ok, %{stored: 2, invalid: 1}} = Ingest.ingest(feed, items, DateTime.utc_now())

    stored = from(i in Item, where: i.feed_id == ^feed.id, order_by: i.id, select: i.title)
    assert Repo.all(stored) == ["First", "Third"]
  end
end
