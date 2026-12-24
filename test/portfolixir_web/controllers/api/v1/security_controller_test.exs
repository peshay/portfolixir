defmodule PortfolixirWeb.Api.V1.SecurityControllerTest do
  # The securities list and the flags its writes set. The list's data-quality
  # sets stand in `PortfolixirWeb.ApiV1DataQualityTest`.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 3,
      delivery!: 5,
      put_quotes!: 2
    ]

  import PortfolixirWeb.ConnCase,
    only: [api_data: 1, api_data: 2, api_errors: 1, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.SecurityFields

  # User story (#572, #839, #1103):
  # As the operating agent,
  # I want the securities read to narrow by the benchmark flag, by the
  # retired flag and by what is held,
  # so that I find a benchmark, a security I retired or a position without
  # reading the whole catalog and filtering it myself.
  #
  # Acceptance criteria:
  # - Each flag answers its securities with true and the others with false;
  #   blank counts as absent, and any other value is a 422 naming it.
  # - holding_status=held lists a security received only by a delivery, and
  #   not one delivered out in full; not_held is the complement, sorted by
  #   name either way too.
  # - The filters compose with each other, the search and the paging.
  # - A data-quality set that leaves retired securities or benchmarks out is
  #   not widened by asking for them: nothing matches.
  test "the list filters by its flags and by what is held, and refuses another value" do
    world = base_world()
    delivered = create_security!(name: "Delivered Co", ticker: "DLV")
    emptied = create_security!(name: "Emptied Co", ticker: "EMP")
    deliver_untraded!(world, delivered, "5")
    deliver_untraded!(world, emptied, "5")
    delivery!(world, "outbound_delivery", emptied, "5", ~D[2026-01-05])

    for {name, flags} <- [
          {"Retired Alpha AG", %{is_retired: true}},
          {"Retired Beta AG", %{is_retired: true}},
          {"Retired Index", %{is_retired: true, is_benchmark: true}}
        ] do
      security = create_security!(name: name, ticker: nil)
      {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, flags)
    end

    active = ["Delivered Co", "Emptied Co"]
    retired = ["Retired Alpha AG", "Retired Beta AG", "Retired Index"]

    rows = %{
      "is_benchmark=true" => ["Retired Index"],
      "is_benchmark=false" => active ++ ["Retired Alpha AG", "Retired Beta AG"],
      "is_benchmark=" => active ++ retired,
      "is_retired=true" => retired,
      "is_retired=false" => active,
      "is_retired=" => active ++ retired,
      "holding_status=held" => ["Delivered Co"],
      "holding_status=not_held" => ["Emptied Co" | retired],
      "holding_status=not_held&sort=name&direction=asc" => ["Emptied Co" | retired],
      "holding_status=not_held&sort=name&direction=desc" =>
        Enum.reverse(["Emptied Co" | retired]),
      "holding_status=all" => active ++ retired,
      "holding_status=" => active ++ retired,
      "is_retired=true&is_benchmark=false" => ["Retired Alpha AG", "Retired Beta AG"],
      "is_retired=true&query=Beta" => ["Retired Beta AG"],
      "is_retired=true&limit=1&offset=1" => ["Retired Beta AG"],
      "data_quality=missing_logo&is_retired=true" => [],
      "data_quality=missing_logo&is_retired=false" => active,
      "data_quality=missing_logo&is_benchmark=true" => [],
      "data_quality=stale_quote&is_retired=true" => []
    }

    answers =
      Map.new(rows, fn {query, _names} ->
        {query, Enum.map(api_data("/api/v1/securities?" <> query), & &1["name"])}
      end)

    assert answers == rows

    refused = [
      {"is_benchmark", "maybe"},
      {"is_retired", "yes"},
      {"is_retired", "1"},
      {"is_retired", "TRUE"},
      {"holding_status", "sold"}
    ]

    for {param, value} <- refused do
      assert api_errors("/api/v1/securities?#{param}=#{value}") == %{param => ["is invalid"]},
             "#{param}=#{value}"
    end
  end

  # User story (#572, #590, #1103):
  # As the operating agent,
  # I want a security's flags off until I set them, on create or later, and
  # to read them back in the detail and in a sparse list,
  # so that I manage a benchmark, a retired security and one whose provider
  # never adjusts for splits without the UI.
  #
  # Acceptance criteria:
  # - POST without a flag stores it off, with it on; PATCH sets and clears it.
  # - The detail read carries the flag, and `fields=` can ask for it alone.
  test "each flag is off by default, written by create and update, and read back" do
    for flag <- ~w(is_benchmark is_retired treat_quotes_as_raw) do
      post = fn attrs ->
        attrs = Map.merge(%{name: "Flag Co", currency_code: "EUR", asset_class: "etf"}, attrs)
        answer = api_request(:post, "/api/v1/securities", %{security: attrs})
        json_response(answer, 201)["data"]
      end

      plain = post.(%{})
      path = "/api/v1/securities/#{plain["id"]}"

      patch = fn on? ->
        json_response(api_request(:patch, path, %{security: %{flag => on?}}), 200)["data"]
      end

      assert plain[flag] == false, flag
      assert patch.(true)[flag] == true, flag
      assert api_data(path)[flag] == true, flag

      assert %{"id" => plain["id"], flag => true} in api_data("/api/v1/securities",
               fields: "id,#{flag}"
             ),
             flag

      assert patch.(false)[flag] == false, flag
      assert api_data(path)[flag] == false, flag
      assert post.(%{flag => true})[flag] == true, flag
    end
  end

  # User story (#1294):
  # As the agent walking the securities list page by page,
  # I want a walk by limit and offset over rows that share a sort value to
  # return each security once,
  # so that I neither skip nor repeat one. How every sort breaks its ties is
  # in `Portfolixir.CatalogTest`.
  test "a walk by limit and offset over tied rows returns each security once, in id order" do
    [first | _] =
      securities = for _n <- 1..4, do: create_security!(name: "Tied Security", ticker: nil)

    # The edited row moves behind the others in the table.
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), first, %{note: "edited"})

    walked =
      for offset <- 0..4,
          row <-
            api_data("/api/v1/securities",
              sort: "name",
              direction: "desc",
              limit: 1,
              offset: offset
            ),
          do: row["id"]

    assert walked == securities |> Enum.map(& &1.id) |> Enum.sort()
  end

  # User story (#1525, R-021; the order itself is catalog_test.exs and
  # catalog/quotes_metrics_test.exs):
  # As the operator's agent sorting the securities list,
  # I want every sort the list on the page offers, a trailing return among
  # them,
  # so that I read the securities in the order the operator sees.
  #
  # Acceptance criteria:
  # - Every sortable field of the registry is answered in both directions, in
  #   the Catalog's order.
  # - By the 1M and the 1Y return that order is not the ids'.
  test "the list is sorted by every field the page sorts by" do
    [slow, fast] =
      for {name, year_ago, month_ago} <- [{"Slow AG", "90", "95"}, {"Fast AG", "50", "80"}] do
        security = create_security!(name: name, ticker: nil)
        put_quotes!(security, [{day(-400), year_ago}, {day(-45), month_ago}, {day(-1), "100"}])
        security.id
      end

    sorted = fn key, direction ->
      "/api/v1/securities" |> api_data(sort: key, direction: direction) |> Enum.map(& &1["id"])
    end

    keys = Enum.map(SecurityFields.sortable(), & &1.key)

    for key <- keys, direction <- [:asc, :desc] do
      listed = Catalog.list_securities_with_metrics(sort: {key, direction})
      assert sorted.(key, direction) == Enum.map(listed, & &1.security.id), "#{key} #{direction}"
    end

    for key <- [:performance_1m, :performance_1y] do
      assert key in keys
      assert sorted.(key, :desc) == [fast, slow], "#{key}"
    end
  end
end
