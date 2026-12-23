defmodule PortfolixirWeb.ApiV1NewsPolishTest do
  # The `note_ids` of `news.get`, capped with a flag (#1356; Sprint 30 plan,
  # A2). Items are stored through the ingest; synthetic names and hosts only,
  # no socket.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query
  import Portfolixir.NewsFixtures, only: [security!: 1, story!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.News.Item
  alias Portfolixir.Repo

  # User story (#1356; ADR-0056 §9's 400 tokens):
  # As the operator's agent reading one story,
  # I want its note_ids capped, with a flag when the cap left notes out,
  # so that a story promoted to many notes still fits its budget.
  #
  # Acceptance criteria:
  # - A story or item with more than three notes answers the newest three,
  #   ascending, and `note_ids_truncated: true` (three keep the widest
  #   story within its 400 tokens).
  # - One with three or fewer answers them all and no flag.
  test "news.get caps note_ids at three and says so" do
    security = security!("Cedar Lane AG")
    many = story!(security)
    few = story!(security)

    promote!(many, Enum.to_list(1001..1008))
    promote!(few, [2001, 2002])

    story = api_data("/api/v1/news/stories/#{many.id}")
    assert story["note_ids"] == [1006, 1007, 1008]
    assert story["note_ids_truncated"] == true

    item_id = Repo.one!(from(i in Item, where: i.cluster_id == ^many.id, select: i.id))
    item = api_data("/api/v1/news/items/#{item_id}")
    assert item["note_ids"] == [1006, 1007, 1008]
    assert item["note_ids_truncated"] == true

    story = api_data("/api/v1/news/stories/#{few.id}")
    assert story["note_ids"] == [2001, 2002]
    refute Map.has_key?(story, "note_ids_truncated")
  end

  defp promote!(cluster, note_ids) do
    Repo.update_all(from(i in Item, where: i.cluster_id == ^cluster.id),
      set: [status: :promoted, note_ids: note_ids]
    )
  end
end
