defmodule PortfolixirWeb.ApiV1CategoryResultsTest do
  # What each category of a tree cost, is worth and returned, over the API
  # (ADR-0041; ADR-0051 §6): one portfolio, one portfolio in a view, a view
  # over every portfolio, and everything. The figures and which member is left
  # out are held by test/portfolixir/portfolios/category_result_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deliver_untraded!: 3,
      put_quote!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets

  # One category with Alpha, bought at 100 and worth 150 today, and Dark,
  # delivered in with neither a quote nor a trade to price it.
  defp world do
    world = base_world()
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    alpha = create_security!(name: "Alpha AG")
    dark = create_security!(name: "Dark AG")
    for security <- [alpha, dark], do: assign!(security, core)

    buy!(world, alpha, quantity: "10", price: "100")
    deliver_untraded!(world, dark, "10")
    put_quote!(alpha, Date.utc_today(), "150")

    Map.merge(world, %{
      core: core,
      alpha: alpha,
      dark: dark,
      portfolio_path: "/api/v1/portfolios/#{world.portfolio.id}",
      query: "/category-results?classification_id=#{tree.id}",
      tree: tree
    })
  end

  # User story (ADR-0041 §§1, 3, 4, 7; ADR-0010):
  # As the LLM agent maintaining this portfolio,
  # I want each category's cost, value and result in one call, with the rows
  # behind it and the rows it could not cover,
  # so that I can answer "how is Core doing?" without joining the holdings to
  # the tree myself, and without mistaking a gap for a zero.
  #
  # Acceptance criteria:
  # - Every figure is a decimal string; the category states how many of its
  #   members it covers and names the others with the reason.
  # - Each member's row says where its price comes from and of which day.
  # - The basis says what "invested" counts and how a member is priced.
  test "a category states its cost, value and result, its rows and its gaps" do
    world = world()
    data = api_data(world.portfolio_path <> world.query)

    assert data["basis"] == "current_composition"

    for said <- [
          "Invested is the members' base_cost, without the buys' fees and taxes, " <>
            "so the result is before them",
          "Each member is priced by the valuation's rule: its latest quote, " <>
            "or its last own booked price where that is newer or no quote exists"
        ],
        do: assert(data["basis_note"] =~ said, said)

    figures = %{
      "invested" => "1000",
      "current_value" => "1500",
      "result_abs" => "500",
      "result_pct" => "0.5"
    }

    dark = %{
      "security_id" => world.dark.id,
      "security_name" => "Dark AG",
      "reason" => "no_usable_price"
    }

    assert [core] = data["categories"]
    assert {[position], core} = Map.pop!(core, "positions")

    assert core ==
             Map.merge(figures, %{
               "category_id" => world.core.id,
               "parent_id" => nil,
               "name" => "Core",
               "covered_count" => 1,
               "member_count" => 2,
               "excluded" => [dark]
             })

    row =
      Map.merge(figures, %{
        "security_id" => world.alpha.id,
        "security_name" => "Alpha AG",
        "quantity" => "10",
        "price_source" => "quote",
        "price_date" => Date.to_iso8601(Date.utc_today())
      })

    assert Map.take(position, Map.keys(row)) == row

    assert data["excluded_members"] ==
             [Map.merge(dark, %{"category_id" => world.core.id, "native_costs" => []})]
  end

  # User story (#901; ADR-0041 §1, ADR-0051 §6):
  # As the LLM agent maintaining this portfolio,
  # I want the category result of one portfolio, of that portfolio in a view,
  # or of a view across every portfolio,
  # so that I answer at the scope the operator's question names.
  #
  # Acceptance criteria:
  # - Each form counts its scope's positions, an account once, and states the
  #   scope in fields and in its basis; the two with a view echo it.
  test "the result is of a portfolio, of it in a view, or of a view across all" do
    world = world()
    tagged = bucket!("Retirement")
    view = view!("Retired", [tagged])

    # The view holds Alpha and Dark here and Alpha in a second portfolio, but
    # not this portfolio's second depot with Gamma.
    second = base_world()
    gamma = create_security!(name: "Gamma AG")
    assign!(gamma, world.core)
    put_quote!(gamma, Date.utc_today(), "25")

    untagged = add_depot(world.portfolio, depot_name: "Untagged", cash_name: "Untagged Cash")
    buy!(Map.merge(world, untagged), gamma, quantity: "4", price: "25")
    buy!(second, world.alpha, quantity: "5", price: "120")

    for depot <- [world.depot, second.depot],
        do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [tagged.id])

    portfolio = world.portfolio.id
    of_view = "/api/v1/views/#{view.id}"

    for {path, scope, portfolio_id, view_id, said, figures} <- [
          {world.portfolio_path <> world.query, "portfolio", portfolio, nil,
           "Scope: the positions of portfolio #{portfolio}", {"1100", "1600", "500", 3}},
          {world.portfolio_path <> world.query <> "&view=#{view.id}", "portfolio", portfolio,
           view.id, "that match view #{view.id}", {"1000", "1500", "500", 2}},
          {of_view <> world.query, "view", nil, view.id,
           "across every portfolio, each account counted once, in EUR",
           {"1600", "2250", "650", 2}}
        ] do
      data = api_data(path)

      assert {path, data["scope"], data["portfolio_id"], data["view_id"]} ==
               {path, scope, portfolio_id, view_id}

      assert data["base_currency"] == "EUR"
      echoed = if view_id, do: %{"id" => view.id, "name" => view.name}
      assert {path, data["view"]} == {path, echoed}
      assert data["basis_note"] =~ said, path

      assert data["basis_note"] =~
               "excluded_members names each member left out, once across the tree.",
             path

      assert [core] = data["categories"]

      assert {path,
              {core["invested"], core["current_value"], core["result_abs"], core["member_count"]}} ==
               {path, figures}
    end
  end

  # User story (#1091; ADR-0041 §4):
  # As the agent asked how each category is doing across everything held,
  # I want a member that cannot be counted in EUR left out and named, with
  # what it cost in its own currency,
  # so that I give the figure the screen shows and say what it leaves out.
  #
  # Acceptance criteria:
  # - Without a scope the read answers every portfolio, in EUR; a view of
  #   everything answers the same categories and members.
  # - A member of a portfolio kept in another currency is out of the sum, and
  #   named with its reason, its category and its cost.
  test "a member held in another base currency is left out and named with its cost" do
    world = world()
    dollar = base_world(currency: "USD")
    harborline = create_security!(name: "Harborline Freight Inc", currency: "USD")
    assign!(harborline, world.core)
    buy!(dollar, harborline, quantity: "10", price: "150", currency: "USD")
    put_quote!(harborline, Date.utc_today(), "180")

    data = api_data("/api/v1" <> world.query)

    assert Map.take(data, ~w(scope portfolio_id view_id base_currency classification_id)) == %{
             "scope" => "all",
             "portfolio_id" => nil,
             "view_id" => nil,
             "base_currency" => "EUR",
             "classification_id" => world.tree.id
           }

    refute Map.has_key?(data, "view")

    assert data["basis_note"] =~
             "Scope: the positions of every portfolio, each account counted once, in EUR"

    assert [%{"invested" => "1000", "result_abs" => "500"} = core] = data["categories"]
    assert {core["covered_count"], core["member_count"]} == {1, 3}

    assert Enum.map(data["excluded_members"], &Map.delete(&1, "category_id")) == [
             %{
               "security_id" => world.dark.id,
               "security_name" => "Dark AG",
               "reason" => "no_usable_price",
               "native_costs" => []
             },
             %{
               "security_id" => harborline.id,
               "security_name" => "Harborline Freight Inc",
               "reason" => "missing_base_cost",
               "native_costs" => [%{"amount" => "1500", "currency" => "USD"}]
             }
           ]

    assert Enum.uniq(Enum.map(data["excluded_members"], & &1["category_id"])) == [world.core.id]

    of_view = api_data("/api/v1/views/#{view!("Everything", :all).id}" <> world.query)
    same = ~w(basis base_currency categories classification_id excluded_members)
    assert Map.take(of_view, same) == Map.take(data, same)
  end

  # Acceptance criteria (#1091): the read of everything takes no scope: a
  # `view` or a `portfolio_id` beside it changes nothing, as on
  # GET /api/v1/valuation.
  test "the read of everything ignores a view and a portfolio" do
    world = world()
    view = view!("Narrow", [])
    path = "/api/v1" <> world.query

    assert api_data(path <> "&view=#{view.id}&portfolio_id=#{base_world().portfolio.id}") ==
             api_data(path)
  end

  # Acceptance criteria:
  # - On every form a read without a classification answers 422, an unknown one
  #   404; so does a portfolio or a view that is not there, and a `view` that
  #   is no id 422.
  test "a read without a classification, or of what is not there, is refused" do
    world = world()
    of_view = "/api/v1/views/#{view!("Everything", :all).id}"

    required = {422, %{"classification_id" => ["is required"]}}
    not_found = {404, %{"detail" => "not found"}}

    for {path, {status, errors}} <-
          [
            {world.portfolio_path <> world.query <> "&view=abc",
             {422, %{"view" => ["is invalid"]}}},
            {world.portfolio_path <> world.query <> "&view=9999999", not_found},
            {"/api/v1/portfolios/9999999" <> world.query, not_found},
            {"/api/v1/views/9999999" <> world.query, not_found}
          ] ++
            for(
              form <- ["/api/v1", world.portfolio_path, of_view],
              {query, refusal} <- [
                {"", required},
                {"?classification_id=9999999", not_found},
                {"?classification_id=abc", not_found}
              ],
              do: {"#{form}/category-results#{query}", refusal}
            ) do
      answer = api_conn() |> get(path) |> json_response(status)
      assert {path, answer} == {path, %{"errors" => errors}}
    end
  end
end
