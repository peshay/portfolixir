defmodule PortfolixirWeb.ApiV1DossierNewsTest do
  # ADR-0056 §9's extension (Sprint 28, N6; plan D-8, carry-forward 4):
  # securities.dossier gains a news block — the stories of the last 7 days,
  # how many are primary, their highest materiality, and the newest primary
  # story — held to about 50 tokens on the text the companion returns.
  #
  # The block is also the fixture dossier-news.json, which the companion's
  # test (news-budget.test.ts) runs through `callTool` and counts again
  # (`PortfolixirWeb.CompanionBudget`). Synthetic names and hosts only. A
  # rating locks its domain until the test ends, so every rated domain is this
  # file's own.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.CompanionBudget, only: [fixture!: 2, tokens: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  alias Portfolixir.Actor
  alias Portfolixir.News.Cluster
  alias Portfolixir.News.Item
  alias Portfolixir.News.Reads
  alias Portfolixir.News.Sources
  alias Portfolixir.News.Stories
  alias Portfolixir.NewsFixtures
  alias Portfolixir.Repo

  # About 50 tokens: characters / 4 of the block as the companion spells it.
  @budget 50

  @tag_a <<0xE0041::utf8>>

  # One story of `security`: an item of an issuer feed (primary) or of an
  # aggregator feed on a domain of this module rated secondary, first seen
  # `hours` ago, clustered.
  defp story!(security, title, class, hours) do
    domain = "dossier-#{System.unique_integer([:positive])}.example.org"
    {:ok, _} = Sources.put_source(Actor.owner_ui(), domain, :secondary)

    feed =
      if class == :issuer,
        do: NewsFixtures.issuer_feed!(security),
        else: NewsFixtures.feed!(%{class: "aggregator"})

    at = NewsFixtures.hours_ago(DateTime.utc_now(), hours)

    item =
      NewsFixtures.stored_item!(feed, %{
        title: title,
        domain: domain,
        security_id: security.id,
        assignment: :assigned,
        first_seen_at: at
      })

    # At the item's own clock, as the ingest files an item at its fetch's:
    # one filed by a later clock enters its scope then (ADR-0056 F5), and
    # this story is to count as `hours` old.
    {:ok, _} = Stories.recluster({:security, security.id}, "en", at)
    Repo.get!(Cluster, Repo.get!(Item, item.id).cluster_id)
  end

  defp dossier(security),
    do: api_conn() |> get("/api/v1/securities/#{security.id}/dossier") |> json_response(200)

  # User story (ADR-0056 §9, "securities.dossier gains a news block"):
  # As the operating agent starting a research run from the dossier,
  # I want to see at once how much news the security had this week, how
  # much of it primary, the most material label, and the newest primary
  # story,
  # so that I know whether to read the news before I read anything else.
  #
  # Acceptance criteria:
  # - news.count_7d counts the security's stories that had a member enter
  #   their scope within 7 days (news.list's since), primary_7d those whose
  #   best tier is primary; max_materiality is the highest materiality of
  #   their active labels (newest prompt version); newest_primary is its
  #   newest primary story at any age (id, title cut at 50 as the companion
  #   spells it, at), the order of news.list.
  # - A story older than 7 days is not counted; a security whose only release
  #   is older still names it (D7), and one without news answers 0, 0 and
  #   nulls.
  # - parts.news names news.list.
  # - With a title of 160 tag characters, the block holds 50 tokens on the
  #   companion's text (ids at their widest), and it is the fixture the
  #   companion's test measures.
  test "the dossier carries the news block within its budget" do
    security = NewsFixtures.security!("Dossier News AG")
    hostile = String.pad_trailing("Profit warning ", 160, @tag_a)

    _old = story!(security, "Dossier News AG older release", :issuer, 24 * 10)
    issuer = story!(security, hostile, :issuer, 30)
    wire = story!(security, "Dossier News AG on the wire", :aggregator, 5)
    _other = story!(security, "Dossier News AG in the press", :aggregator, 2)
    NewsFixtures.label!(wire.id, materiality: 3)
    NewsFixtures.label!(issuer.id, materiality: 1)

    data = dossier(security)["data"]
    block = data["news"]

    assert data["parts"]["news"] =~ "portfolixir.news.list"
    assert %{"count_7d" => 3, "primary_7d" => 1, "max_materiality" => 3} = block

    assert %{"id" => id, "title" => title, "at" => at} = block["newest_primary"]
    assert id == issuer.id
    assert String.ends_with?(title, "…")
    assert Reads.spelled_width(title) <= 50
    assert {:ok, _at, 0} = DateTime.from_iso8601(at)

    cost = block |> Jason.encode!() |> tokens()
    assert cost <= @budget, "news block: #{cost} tokens"

    answer = %{"data" => %{"security_id" => security.id, "news" => block}}
    fixture!("dossier-news", Jason.encode!(answer))

    quiet = NewsFixtures.security!("Dossier Quiet AG")

    assert dossier(quiet)["data"]["news"] == %{
             "count_7d" => 0,
             "primary_7d" => 0,
             "max_materiality" => nil,
             "newest_primary" => nil
           }

    silent = NewsFixtures.security!("Dossier Silent AG")
    last = story!(silent, "Dossier Silent AG annual report", :issuer, 24 * 10)

    assert %{
             "count_7d" => 0,
             "primary_7d" => 0,
             "newest_primary" => %{"id" => id, "title" => "Dossier Silent AG annual report"}
           } = dossier(silent)["data"]["news"]

    assert id == last.id
  end
end
