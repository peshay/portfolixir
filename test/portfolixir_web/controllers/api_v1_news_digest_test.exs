defmodule PortfolixirWeb.ApiV1NewsDigestTest do
  # ADR-0056 §7, §9, §11, §14 item 5, B4 (Sprint 27, N7): the digest without
  # labels and without a consumer. Its budgets are
  # api_v1_news_budget_test.exs's, its labels
  # api_v1_news_label_reads_test.exs's, a consumer's
  # api_v1_news_digest_cursor_test.exs's.
  # Items are stored through the ingest at fixture times relative to now;
  # synthetic names and hosts only, no socket.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, bucket!: 1, buy!: 3, create_security!: 1, view!: 2, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.Repo

  @path "/api/v1/news/digest"

  setup do
    %{now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  defp hours_ago(now, hours), do: DateTime.add(now, -round(hours * 3600), :second)

  defp iso(%DateTime{} = at), do: DateTime.to_iso8601(at)

  # Stores one item per `{title, link}`; an aggregator's names its source.
  defp ingest!(feed, items, at) do
    source = if feed.class == :aggregator, do: "wire.example.com"

    parsed =
      for {title, link} <- items, do: %Parsed{title: title, link: link, source_domain: source}

    {:ok, %{stored: stored}} = Ingest.ingest(feed, parsed, at)
    assert stored == length(items)
  end

  defp issuer_feed!(security), do: feed!(%{class: "issuer", security_id: security.id})

  defp digest(query \\ []), do: api_data(@path, query)

  defp listed!(name), do: create_security!(name: name, ticker: nil, asset_class: "equity")

  # A held security; with `alias_token` the matcher finds it by that word.
  defp held!(world, name, alias_token \\ nil) do
    security = listed!(name)
    buy!(world, security, quantity: "1", price: "10")

    if alias_token do
      {:ok, _security} =
        Catalog.update_security(Actor.owner_ui(), security, %{
          news_aliases: [%{token: alias_token, context: [], case: "insensitive"}]
        })
    end

    security
  end

  defp story_of!(url), do: Repo.get_by!(Item, canonical_url: url).cluster_id

  # User story (ADR-0056 §7, §9, §11):
  # As the operator's agent starting a run,
  # I want one call that says which securities have something new since my
  # last run — each with a short name, a count and its top story — how many
  # are quiet, and how many items no security claims,
  # so that I spend context only on what changed, and an issuer's or a
  # regulator's story is never hidden behind a filter.
  #
  # Acceptance criteria:
  # - GET /api/v1/news/digest?since= answers one row per security with a story
  #   first seen after since: id, name (at most 20 characters), count and top
  #   {id, title, tier, at}; the top story is the best tier, then the newest;
  #   its title is cut to 45 characters with an ellipsis (the whole title is
  #   list's and get's).
  # - Issuer and regulatory stories always count; a story of aggregator
  #   items only, and a thematic story, only with include_unlabeled=true;
  #   the thematic ones then appear per category under categories.
  # - quiet counts the securities without a row and without a story the flag
  #   left out; hidden counts the aggregator and thematic stories
  #   include_unlabeled left out (C5), so news only from an aggregator never
  #   reads as quiet; unassigned and ambiguous count the aggregator items
  #   that became so after since that no security, or several, claim.
  # - since defaults to 24 hours before now and is echoed; as_of is the next
  #   since; a security of no portfolio, target or watch has no row.
  # - max_rows caps the rows: truncated is true and more counts the rows
  #   left out.
  test "one row per security with something new; aggregator stories only with include_unlabeled",
       %{now: now} do
    world = base_world(name: "Digest")
    north = held!(world, "Northwind Harbour Logistics AG", "Northwind")
    south = held!(world, "Southwind Shipping SE", "Southwind")
    quiet = held!(world, "Quiet Mills plc")
    outside = listed!("Outside Holdings")
    category = category!()

    for {feed, items, hours} <- [
          {issuer_feed!(north),
           [{"Northwind wins a port concession", "https://ir.example.com/n1"}], 5},
          {issuer_feed!(north),
           [{"Northwind names a new finance chief", "https://ir.example.com/n2"}], 2},
          {issuer_feed!(quiet), [{"Quiet Mills annual report", "https://ir.example.com/q"}], 48},
          {issuer_feed!(outside), [{"Outside Holdings news", "https://ir.example.com/o"}], 1},
          {feed!(%{class: "aggregator"}),
           [
             {"Southwind freight volumes slip", "https://agg.example.com/s"},
             {"Northwind and Southwind share a berth", "https://agg.example.com/ns"},
             {"Unrelated market chatter", "https://agg.example.com/u"}
           ], 3},
          {feed!(%{class: "thematic", category_id: category.id}),
           [{"Water tariffs rise across the region", "https://theme.example.com/w"}], 4}
        ],
        do: ingest!(feed, items, hours_ago(now, hours))

    data = digest()

    assert {:ok, since, 0} = DateTime.from_iso8601(data["since"])
    assert abs(DateTime.diff(since, hours_ago(now, 24))) <= 5
    assert {:ok, _as_of, 0} = DateTime.from_iso8601(data["as_of"])

    assert data["rows"] == [
             %{
               "id" => north.id,
               "name" => "Northwind Harbour L…",
               "count" => 2,
               "top" => %{
                 "id" => story_of!("https://ir.example.com/n2"),
                 "title" => "Northwind names a new finance chief",
                 "tier" => "primary",
                 "at" => iso(hours_ago(now, 2))
               }
             }
           ]

    # Southwind's only story is an aggregator's: hidden, so Southwind is not
    # quiet; the thematic story is hidden too.
    assert %{"quiet" => 1, "hidden" => 2, "unassigned" => 1, "ambiguous" => 1} = data
    assert data["truncated"] == false
    refute Map.has_key?(data, "categories")
    refute Map.has_key?(data, "more")

    unlabeled = digest(include_unlabeled: true)

    assert Enum.map(unlabeled["rows"], &{&1["id"], &1["count"], &1["top"]["tier"]}) == [
             {north.id, 2, "primary"},
             {south.id, 1, "awareness"}
           ]

    assert %{"quiet" => 1, "hidden" => 0} = unlabeled

    assert [%{"id" => category_id, "count" => 1, "top" => %{"title" => title}}] =
             unlabeled["categories"]

    assert category_id == category.id
    assert title == "Water tariffs rise across the region"

    assert [%{"id" => id, "count" => 1}] = digest(since: iso(hours_ago(now, 3)))["rows"]
    assert id == north.id

    capped = digest(include_unlabeled: true, max_rows: 1)
    assert %{"truncated" => true, "more" => 1, "rows" => [%{"id" => first}]} = capped
    assert first == north.id
  end

  # User story (ADR-0056 §9; Sprint 27 closing act, polish):
  # As the operator's agent working for one view,
  # I want the view's digest to read the view's securities, its counts
  # included,
  # so that a view does not report another's stories, every category's and
  # every unclaimed item as its own.
  #
  # Acceptance criteria:
  # - With view_id the rows, quiet and hidden are those of the securities the
  #   view holds, and ambiguous counts only the items naming one of them among
  #   their candidates; view_id is echoed.
  # - categories and unassigned are left out (a view holds securities, neither
  #   categories nor unclaimed items); without a view they stay, over the
  #   whole instance.
  # - A view that holds nothing answers zeros; an unknown one 404.
  test "a view's digest counts what that view holds", %{now: now} do
    kept = base_world(name: "Kept")
    other = base_world(name: "Other")
    north = held!(kept, "Northwind Harbour Logistics AG", "Northwind")
    south = held!(other, "Southwind Shipping SE", "Southwind")
    held!(other, "Eastwind Rail AG", "Eastwind")

    ingest!(
      issuer_feed!(north),
      [{"Northwind news", "https://ir.example.com/n"}],
      hours_ago(now, 1)
    )

    ingest!(
      issuer_feed!(south),
      [{"Southwind news", "https://ir.example.com/s"}],
      hours_ago(now, 2)
    )

    ingest!(
      feed!(%{class: "aggregator"}),
      [
        {"Northwind and Southwind share a berth", "https://agg.example.com/ns"},
        {"Southwind and Eastwind share a line", "https://agg.example.com/se"},
        {"Unrelated market chatter", "https://agg.example.com/u"}
      ],
      hours_ago(now, 3)
    )

    ingest!(
      feed!(%{class: "thematic", category_id: category!().id}),
      [{"Water tariffs rise across the region", "https://theme.example.com/w"}],
      hours_ago(now, 4)
    )

    for {name, view, rows, quiet, ambiguous} <- [
          {"one portfolio", view_over!([kept.depot], [kept.cash]), [north.id], 0, 1},
          {"everything", view!("All", :all), [north.id, south.id], 1, 2},
          {"nothing", view!("Empty", [bucket!("Empty")]), [], 0, 0}
        ],
        flag <- [false, true] do
      data = digest(view_id: view.id, include_unlabeled: flag)

      assert {name, data["view_id"], Enum.map(data["rows"], & &1["id"])} == {name, view.id, rows}

      assert {name, data["quiet"], data["ambiguous"], data["hidden"]} ==
               {name, quiet, ambiguous, 0}

      refute Map.has_key?(data, "categories"), name
      refute Map.has_key?(data, "unassigned"), name
    end

    instance = digest(include_unlabeled: true)
    assert length(instance["rows"]) == 2
    assert %{"unassigned" => 1, "ambiguous" => 2, "categories" => [_one]} = instance

    assert api_conn() |> get(@path, view_id: 999_999_999) |> json_response(404)
  end

  # User story (ADR-0056 §9, §11; Sprint 27 closing act, polish):
  # As the operator's agent,
  # I want the digest to refuse what it does not take, a parameter sent twice
  # or as a list among it,
  # so that `max_rows[]=5` is not read as a number it never was, and a
  # misspelt filter is never taken for one that ran.
  #
  # Acceptance criteria:
  # - Each answers 422 naming the parameter: a list or a map for a scalar; a
  #   value outside the parameter's shape; a parameter another read takes; a
  #   consumer that is no identifier, a cursor or a page without its consumer,
  #   and beside a consumer a since, a cursor it was never issued, and a page
  #   together with a cursor.
  # - None of them stores a consumer; nor do since and an empty consumer, which
  #   answer the digest without one: as_of, and no cursor.
  test "an unknown or malformed parameter answers 422 naming it" do
    for {query, key} <- [
          {"max_rows[]=5", "max_rows"},
          {"max_rows=0", "max_rows"},
          {"max_rows=many", "max_rows"},
          {"since[a]=2026-11-01", "since"},
          {"since=yesterday", "since"},
          {"view_id=x", "view_id"},
          {"include_unlabeled=yes", "include_unlabeled"},
          {"min_materiality=4", "min_materiality"},
          {"min_materiality=high", "min_materiality"},
          {"prompt_version=v%201", "prompt_version"},
          {"tone=1", "tone"},
          {"tier_min=secondary", "tier_min"},
          {"consumer=an%20agent", "consumer"},
          {"ack_cursor=c", "ack_cursor"},
          {"page=p", "page"},
          {"consumer=run&since=2026-11-01", "since"},
          {"consumer=run&page=p&ack_cursor=c", "page"},
          {"consumer=run&ack_cursor=c", "ack_cursor"},
          {"consumer=run&max_rows=0", "max_rows"}
        ] do
      errors = api_conn() |> get(@path <> "?" <> query) |> json_response(422) |> Map.get("errors")
      assert Map.keys(errors) == [key], "#{query}: #{inspect(errors)}"
    end

    for query <- [[since: "2026-11-01"], [consumer: ""]] do
      data = digest(query)
      assert {query, data["as_of"] != nil, data["cursor"]} == {query, true, nil}
    end

    assert Repo.aggregate(DigestConsumer, :count) == 0
  end
end
