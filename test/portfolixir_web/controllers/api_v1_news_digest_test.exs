defmodule PortfolixirWeb.ApiV1NewsDigestTest do
  # ADR-0056 §7, §9, §11, §14 item 5, B4 (Sprint 27, N7): the digest without
  # labels and without a consumer cursor. Its budgets are
  # api_v1_news_budget_test.exs's, its labels api_v1_news_label_reads_test.exs's.
  # Items are stored through the ingest at fixture times relative to now;
  # synthetic names and hosts only, no socket.
  use PortfolixirWeb.ConnCase

  import Portfolixir.NewsFixtures, only: [category!: 0, feed!: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.News.Ingest
  alias Portfolixir.News.Item
  alias Portfolixir.News.Parser.Item, as: Parsed
  alias Portfolixir.Repo

  @agent_token String.duplicate("a", 40)

  setup %{conn: conn} do
    previous = Application.get_env(:portfolixir, :api_tokens)
    Application.put_env(:portfolixir, :api_tokens, [{"mcp", @agent_token}])
    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, previous) end)

    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer " <> @agent_token)

    %{conn: conn, now: DateTime.utc_now() |> DateTime.truncate(:second)}
  end

  defp hours_ago(now, hours), do: DateTime.add(now, -round(hours * 3600), :second)

  defp iso(%DateTime{} = at), do: DateTime.to_iso8601(at)

  defp item(title, link, attrs \\ %{}),
    do: struct!(Parsed, Map.merge(%{title: title, link: link}, attrs))

  defp ingest!(feed, items, at) do
    {:ok, %{stored: stored}} = Ingest.ingest(feed, items, at)
    assert stored == length(items)
  end

  defp issuer_feed!(security), do: feed!(%{class: "issuer", security_id: security.id})

  defp digest(conn, query \\ []),
    do: get(conn, "/api/v1/news/digest?" <> URI.encode_query(query))

  defp held!(world, name, aliases \\ []) do
    security = create_security!(name: name, ticker: nil, asset_class: "equity")
    buy!(world, security, quantity: "1", price: "10")

    if aliases != [] do
      {:ok, security} =
        Catalog.update_security(Actor.owner_ui(), security, %{
          news_aliases: Enum.map(aliases, &%{token: &1, context: [], case: "insensitive"})
        })

      security
    else
      security
    end
  end

  defp story_of!(url), do: Repo.get_by!(Item, canonical_url: url).cluster_id

  # User story (ADR-0056 §7, §9, §11):
  # As the operator's agent starting a run,
  # I want one call that says which securities of a view have something new
  # since my last run — each with a short name, a count and its top story —
  # how many are quiet, and how many items no security claims,
  # so that I spend context only on what changed, and an issuer's or a
  # regulator's story is never hidden behind a filter.
  #
  # Acceptance criteria:
  # - GET /api/v1/news/digest?view_id=&since= answers one row per security
  #   the view holds with a story first seen after since: id, name (at most
  #   20 characters), count and top {id, title, tier, at}; the top story is
  #   the best tier, then the newest; its title is cut to 50 characters
  #   (100 before S28 N2) with an ellipsis (the whole title is list's and
  #   get's).
  # - Issuer and regulatory stories always count; a story of aggregator
  #   items only, and a thematic story, only with include_unlabeled=true
  #   (§7: include_unlabeled acts on aggregator and thematic stories); the
  #   thematic ones then appear per category under categories.
  # - quiet counts the view's securities without a row and without a story
  #   the flag left out; hidden counts the aggregator and thematic stories
  #   include_unlabeled left out (C5), so news only from an aggregator never
  #   reads as quiet; unassigned and ambiguous count the aggregator items
  #   that became so after since that no security, or several, claim.
  # - since defaults to 24 hours before now and is echoed; as_of is the next
  #   since; a security the view does not hold has no row.
  # - max_rows caps the rows: truncated is true and more counts the rows
  #   left out.
  describe "GET /api/v1/news/digest" do
    test "one row per security with something new; aggregator stories only with include_unlabeled",
         %{conn: conn, now: now} do
      world = base_world(name: "Digest", cash_name: "Cash", depot_name: "Depot")
      north = held!(world, "Northwind Harbour Logistics AG", ["Northwind"])
      south = held!(world, "Southwind Shipping SE", ["Southwind"])
      quiet = held!(world, "Quiet Mills plc")
      outside = create_security!(name: "Outside Holdings", ticker: nil, asset_class: "equity")

      ingest!(
        issuer_feed!(north),
        [item("Northwind wins a port concession", "https://ir.example.com/n1")],
        hours_ago(now, 5)
      )

      ingest!(
        issuer_feed!(north),
        [item("Northwind names a new finance chief", "https://ir.example.com/n2")],
        hours_ago(now, 2)
      )

      ingest!(
        issuer_feed!(quiet),
        [item("Quiet Mills annual report", "https://ir.example.com/q")],
        hours_ago(now, 48)
      )

      ingest!(
        issuer_feed!(outside),
        [item("Outside Holdings news", "https://ir.example.com/o")],
        hours_ago(now, 1)
      )

      ingest!(
        feed!(%{class: "aggregator"}),
        [
          item("Southwind freight volumes slip", "https://agg.example.com/s", %{
            source_domain: "wire.example.com"
          }),
          item("Northwind and Southwind share a berth", "https://agg.example.com/ns", %{
            source_domain: "wire.example.com"
          }),
          item("Unrelated market chatter", "https://agg.example.com/u", %{
            source_domain: "wire.example.com"
          })
        ],
        hours_ago(now, 3)
      )

      category = category!()

      ingest!(
        feed!(%{class: "thematic", category_id: category.id}),
        [item("Water tariffs rise across the region", "https://theme.example.com/w")],
        hours_ago(now, 4)
      )

      response = conn |> digest() |> json_response(200)
      data = response["data"]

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

      # Without a view: the news universe (held, targeted or watched), so
      # Outside Holdings, held by no one, is not in it either. Southwind's
      # only story is an aggregator's: hidden, so Southwind is not quiet;
      # the thematic story is hidden too.
      assert data["quiet"] == 1
      assert data["hidden"] == 2
      assert data["unassigned"] == 1
      assert data["ambiguous"] == 1
      assert data["truncated"] == false
      refute Map.has_key?(data, "categories")
      refute Map.has_key?(data, "more")

      unlabeled =
        conn |> digest(include_unlabeled: true) |> json_response(200) |> Map.fetch!("data")

      assert Enum.map(unlabeled["rows"], &{&1["id"], &1["count"]}) == [
               {north.id, 2},
               {south.id, 1}
             ]

      assert [south_row] = Enum.filter(unlabeled["rows"], &(&1["id"] == south.id))
      assert south_row["top"]["tier"] == "awareness"
      assert unlabeled["quiet"] == 1
      assert unlabeled["hidden"] == 0

      assert [%{"id" => category_id, "count" => 1, "top" => %{"title" => title}}] =
               unlabeled["categories"]

      assert category_id == category.id
      assert title == "Water tariffs rise across the region"

      narrow = conn |> digest(since: iso(hours_ago(now, 3))) |> json_response(200)
      assert [%{"id" => id, "count" => 1}] = narrow["data"]["rows"]
      assert id == north.id

      capped = conn |> digest(include_unlabeled: true, max_rows: 1) |> json_response(200)
      assert %{"truncated" => true, "more" => 1, "rows" => [%{"id" => first}]} = capped["data"]
      assert first == north.id
    end

    test "a view's digest reads the securities that view holds", %{conn: conn, now: now} do
      kept = base_world(name: "Kept", cash_name: "Kept cash", depot_name: "Kept depot")
      other = base_world(name: "Other", cash_name: "Other cash", depot_name: "Other depot")
      inside = held!(kept, "Inside Holdings")
      outside = held!(other, "Outside Holdings")

      {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Digest bucket"})
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), kept.depot, [bucket.id])
      {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Digest", include_all: false})
      :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])

      ingest!(
        issuer_feed!(inside),
        [item("Inside news", "https://ir.example.com/i")],
        hours_ago(now, 1)
      )

      ingest!(
        issuer_feed!(outside),
        [item("Outside news", "https://ir.example.com/o")],
        hours_ago(now, 1)
      )

      data = conn |> digest(view_id: view.id) |> json_response(200) |> Map.fetch!("data")

      assert data["view_id"] == view.id
      assert [%{"id" => id}] = data["rows"]
      assert id == inside.id
      assert data["quiet"] == 0

      everything = conn |> digest() |> json_response(200) |> Map.fetch!("data")
      assert length(everything["rows"]) == 2

      assert conn |> digest(view_id: 999_999_999) |> json_response(404)
    end

    # User story (Sprint 27 closing act, polish):
    # As the agent reading a view's digest with include_unlabeled,
    # I want its counts to be the view's, not the whole instance's,
    # so that a view without holdings does not report every category's
    # stories and every unclaimed item as its own.
    #
    # Acceptance criteria:
    # - With a view_id, categories and unassigned are left out (a view
    #   holds securities, neither categories nor unclaimed items), and
    #   ambiguous counts only the items naming one of the view's securities
    #   among their candidates; without a view they stay instance-wide.
    test "a view's digest leaves out categories and unassigned, and scopes ambiguous",
         %{conn: conn, now: now} do
      kept = base_world(name: "Kept", cash_name: "Kept cash", depot_name: "Kept depot")
      held = held!(kept, "Northwind Harbour Logistics AG", ["Northwind"])
      _other = held!(kept, "Southwind Shipping SE", ["Southwind"])
      _third = held!(kept, "Eastwind Rail AG", ["Eastwind"])

      {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Empty bucket"})
      {:ok, empty} = Buckets.create_view(Actor.owner_ui(), %{name: "Empty", include_all: false})
      :ok = Buckets.set_view_buckets(Actor.owner_ui(), empty, [bucket.id], [])

      ingest!(
        feed!(%{class: "aggregator"}),
        [
          item("Northwind and Southwind share a berth", "https://agg.example.com/ns", %{
            source_domain: "wire.example.com"
          }),
          item("Southwind and Eastwind share a line", "https://agg.example.com/se", %{
            source_domain: "wire.example.com"
          }),
          item("Unrelated market chatter", "https://agg.example.com/u", %{
            source_domain: "wire.example.com"
          })
        ],
        hours_ago(now, 3)
      )

      ingest!(
        feed!(%{class: "thematic", category_id: category!().id}),
        [item("Water tariffs rise across the region", "https://theme.example.com/w")],
        hours_ago(now, 4)
      )

      everything =
        conn |> digest(include_unlabeled: true) |> json_response(200) |> Map.fetch!("data")

      assert %{"unassigned" => 1, "ambiguous" => 2, "categories" => [_one]} = everything

      none =
        conn
        |> digest(view_id: empty.id, include_unlabeled: true)
        |> json_response(200)
        |> Map.fetch!("data")

      assert %{"rows" => [], "quiet" => 0, "ambiguous" => 0, "hidden" => 0} = none
      refute Map.has_key?(none, "categories")
      refute Map.has_key?(none, "unassigned")

      {:ok, all_view} = Buckets.create_view(Actor.owner_ui(), %{name: "All", include_all: true})

      viewed =
        conn |> digest(view_id: all_view.id) |> json_response(200) |> Map.fetch!("data")

      assert viewed["ambiguous"] == 2
      assert viewed["hidden"] == 0
      refute Map.has_key?(viewed, "unassigned")
      assert held.id
    end

    # User story (Sprint 27 closing act, polish):
    # As the agent whose client may send a parameter twice or as a list,
    # I want a scalar parameter given as a list refused,
    # so that `max_rows[]=5` is not read as a number it never was.
    #
    # Acceptance criteria:
    # - A list or a map for any parameter of news.list or news.digest
    #   answers 422 naming it.
    test "a list for a scalar parameter answers 422 naming it", %{conn: conn} do
      security = create_security!(name: "Listed Holdings", ticker: nil, asset_class: "equity")

      for {path, key} <- [
            {"/api/v1/news/digest?max_rows[]=5", "max_rows"},
            {"/api/v1/news/digest?since[a]=2026-11-01", "since"},
            {"/api/v1/news/stories?security_id=#{security.id}&limit[]=5", "limit"},
            {"/api/v1/news/stories?security_id[]=#{security.id}", "security_id"}
          ] do
        errors = conn |> get(path) |> json_response(422) |> Map.fetch!("errors")
        assert Map.has_key?(errors, key), "#{path}: #{inspect(errors)}"
      end
    end

    # The consumer cursor's parameters (S28 N3) and the labels' (N2) take
    # only their own shapes; a consumer outside the identifier shape and a
    # cursor without its consumer are refused, never read past.
    test "an unknown or malformed parameter answers 422 naming it", %{conn: conn} do
      for {query, key} <- [
            {[consumer: "an agent"], "consumer"},
            {[ack_cursor: "c"], "ack_cursor"},
            {[min_materiality: 4], "min_materiality"},
            {[min_materiality: "high"], "min_materiality"},
            {[prompt_version: "v 1"], "prompt_version"},
            {[tone: 1], "tone"},
            {[tier_min: "secondary"], "tier_min"},
            {[include_unlabeled: "yes"], "include_unlabeled"},
            {[max_rows: 0], "max_rows"},
            {[max_rows: "many"], "max_rows"},
            {[since: "yesterday"], "since"},
            {[view_id: "x"], "view_id"}
          ] do
        errors = conn |> digest(query) |> json_response(422) |> Map.fetch!("errors")
        assert Map.has_key?(errors, key), "#{inspect(query)}: #{inspect(errors)}"
      end
    end
  end
end
