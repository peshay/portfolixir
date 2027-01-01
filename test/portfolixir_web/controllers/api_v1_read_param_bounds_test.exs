defmodule PortfolixirWeb.ApiV1ReadParamBoundsTest do
  # A filter a read takes is applied or refused by name, never dropped (R-019),
  # and none reaches the database in a form it cannot hold, which failed in the
  # query with a 500 (E25 S4, F70 and G24; #856). The parsers hold the values;
  # each read proves with one bad value per parameter that it asks them. An id
  # past the bigint range is api_v1_id_range_test's.
  use PortfolixirWeb.ConnCase, async: true
  @moduletag :sweep

  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1, api_errors: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Api.V1.BasisParam
  alias PortfolixirWeb.Api.V1.Contract
  alias PortfolixirWeb.Api.V1.DateParam
  alias PortfolixirWeb.Api.V1.IdParam
  alias PortfolixirWeb.Api.V1.IntegerParam
  alias PortfolixirWeb.Api.V1.TextParam

  @nul "a\u0000b"
  @huge "99999999999999999999"

  # Bought a week before today rather than on a fixed day: the reads that walk
  # the ledger day by day walk from the first booking to today, so a fixed date
  # made the walk below slower every day it aged.
  defp world do
    booked_on = Date.add(Clock.today(), -7)
    security = create_security!(name: "Sable Ridge Minerals", ticker: "SRM")
    world = base_world()
    booking = buy!(world, security, date: booked_on)
    Map.merge(world, %{security: security, booking: booking, booked_on: booked_on})
  end

  # User story (#856, R-019):
  # As the operator's agent filtering a read,
  # I want a value of the wrong form refused, and an empty one read as absent,
  # so that a typo never reads as "no filter".
  #
  # Acceptance criteria:
  # - A date is YYYY-MM-DD from 1900-01-01 to 2999-12-31.
  # - A text is one line of at most 255 characters the database can compare.
  # - A number is whole, not negative and within the read's bound; a year is
  #   1 to 9999; an id is a positive whole number.
  test "each parser takes its own form, an empty value as absent, and refuses the rest" do
    days = &IntegerParam.parse(&1, &2, 30, IntegerParam.max_days())
    long = String.duplicate("a", 256)

    for {name, parse, absent, taken, refused, refusal} <- [
          {"a date", &DateParam.parse/2, nil,
           [{"1900-01-01", ~D[1900-01-01]}, {"2999-12-31", ~D[2999-12-31]}],
           ["1899-12-31", "3000-01-01", "-5000-01-01", "5874898-01-01"] ++
             ["20260102", "2026-1-2", "2026-99-99", "not-a-date", ["2026-01-02"]], :error},
          {"a text", &TextParam.parse/2, nil,
           [{"Sable", "Sable"}, {String.duplicate("a", 255), String.duplicate("a", 255)}],
           [@nul, long, ["a"]], :error},
          {"a number", days, 30, [{"0", 0}, {"3650", 3650}, {7, 7}],
           ["3651", @huge, "-1", "1.5", "1abc", ["1"]], {:error, "key"}},
          {"a year", &IntegerParam.year/2, nil, [{"1", 1}, {"9999", 9999}],
           ["0", "10000", "20255", @huge, "-2025", "2025.0", "FY2025", "abc"], {:error, "key"}},
          {"an id", &IdParam.optional/2, nil, [{"7", 7}],
           ["abc", "0", "-1", "1.5", "IE00B4L5Y983", "25107x", ["1"]], {:error, "key"}}
        ] do
      for empty <- [%{}, %{"key" => nil}, %{"key" => ""}],
          do: assert(parse.(empty, "key") == {:ok, absent}, "#{name}: #{inspect(empty)}")

      for {raw, value} <- taken,
          do: assert(parse.(%{"key" => raw}, "key") == {:ok, value}, "#{name}: #{inspect(raw)}")

      for raw <- refused,
          do: assert(parse.(%{"key" => raw}, "key") == refusal, "#{name}: #{inspect(raw)}")
    end
  end

  # The parameters each read is asked with, by what a malformed one looks like.
  # A read that takes a new one adds it here: nothing else compares the list
  # with what the reads take.
  @texts ~w(query holder institution resource_type resource_id type kind status jurisdiction
    direction series projection period fields view sort level scale author model list universe
    include tier_min min_materiality prompt_version cursor window base_currency benchmark
    holding_status logo_status data_quality is_retired is_benchmark held_only
    include_positions include_superseded include_retired include_unanswered include_unlabeled
    min_drift tax_context risk_free_rate hhi_bands stock_thresholds etf_thresholds
    asset_class_caps consumer ack_cursor page max_rows assignment actor_type operation
    include_scenarios security_id portfolio_id
    securities_account_id classification_id category_id cluster_id plan_id view_id target_id
    running_balance_for min_depth include_manual order trades_limit calendar
    transactions_limit entries assignments basis)
  @numbers ~w(offset days year top_n tax_year windows)
  @dates ~w(from to as_of since due_before)

  @portfolio "/api/v1/portfolios/:portfolio_id"
  @security "/api/v1/securities/:security_id"
  @bands ~w(category_id classification_id level scale sort)

  # What each read refuses by name when it is malformed; a read that is not
  # listed refuses nothing. `basis` is refused by every read that states one,
  # before it looks at anything else (api_v1_basis_param_test). The performance reads cut a day long past to their
  # history and answer a malformed range or year under `period`
  # (api_v1_performance_test); the contract takes any day as `since`. `days` is
  # cut to the read's most where it is not listed, and so is every `limit`.
  @refuses %{
    "/api/v1/classifications" => ~w(assignments),
    "/api/v1/contract" => ~w(entries),
    "/api/v1/journal" => ~w(actor_type limit operation resource_id resource_type since),
    "/api/v1/securities/search" => ~w(type),
    "/api/v1/securities" => ~w(data_quality fields holding_status is_benchmark is_retired
      limit logo_status offset projection query since sort),
    "/api/v1/securities/:id/merge_preview" => ~w(target_id),
    "/api/v1/cash_accounts/:id/merge_preview" => ~w(target_id),
    "/api/v1/securities_accounts/:id/merge_preview" => ~w(target_id),
    (@security <> "/quotes") => ~w(from limit to),
    (@security <> "/quotes/manual") => ~w(from limit to),
    (@security <> "/trades") => ~w(from limit to),
    (@security <> "/metrics") => ~w(as_of),
    (@security <> "/cycles") => ~w(include),
    (@security <> "/notes") => ~w(limit since),
    (@security <> "/events") => ~w(limit since),
    "/api/v1/notes/unreviewed" => ~w(days limit),
    "/api/v1/notes/uncorroborated" => ~w(include_superseded limit security_id),
    "/api/v1/notes/expiring" => ~w(days limit security_id),
    "/api/v1/predictions" => ~w(author due_before limit model security_id status),
    "/api/v1/predictions/calibration" => ~w(author from model to),
    "/api/v1/events/upcoming" => ~w(held_only kind limit),
    "/api/v1/events/unconfirmed" => ~w(held_only kind limit security_id),
    "/api/v1/events/stale" => ~w(held_only kind limit security_id),
    "/api/v1/sales/hindsight" => ~w(benchmark from include limit portfolio_id security_id to),
    (@portfolio <> "/holdings") => ~w(fields securities_account_id security_id),
    (@portfolio <> "/valuation") => ~w(include_positions view),
    (@portfolio <> "/income") => ~w(limit),
    (@portfolio <> "/performance") => ~w(calendar view),
    (@portfolio <> "/performance/benchmark") => ~w(benchmark view),
    (@portfolio <> "/performance/contribution") => ~w(view),
    (@portfolio <> "/performance/bands") => ["view" | @bands],
    (@portfolio <> "/trading_activity") => ~w(view),
    (@portfolio <> "/allocation") => ~w(include_positions min_drift tax_context view),
    (@portfolio <> "/category-results") => ~w(view),
    (@portfolio <> "/risk") => ~w(asset_class_caps etf_thresholds hhi_bands risk_free_rate
      stock_thresholds view),
    (@portfolio <> "/policy_rules") => ~w(as_of include_retired limit since view),
    (@portfolio <> "/policy_findings") => ~w(status view),
    (@portfolio <> "/targets") => ~w(classification_id plan_id since view),
    (@portfolio <> "/position_targets") => ~w(classification_id min_drift plan_id since view),
    (@portfolio <> "/cash_target") => ~w(view),
    (@portfolio <> "/plans") => ~w(classification_id),
    "/api/v1/views/:view_id/valuation" => ~w(include_positions),
    "/api/v1/valuation" => ~w(include_positions),
    "/api/v1/views/:view_id/performance" => ~w(calendar),
    "/api/v1/performance" => ~w(calendar),
    "/api/v1/views/:view_id/performance/benchmark" => ~w(benchmark),
    "/api/v1/performance/benchmark" => ~w(benchmark),
    "/api/v1/views/:view_id/performance/bands" => ["base_currency" | @bands],
    "/api/v1/performance/bands" => ["base_currency" | @bands],
    "/api/v1/views/:view_id/movers" => ~w(include_unanswered limit window),
    "/api/v1/movers" => ~w(include_unanswered limit window),
    "/api/v1/tax/parameters" => ~w(jurisdiction),
    "/api/v1/tax/profiles" => ~w(holder),
    "/api/v1/tax/allowance_orders" => ~w(holder institution tax_year),
    "/api/v1/tax/statement_snapshots" => ~w(holder institution tax_year),
    "/api/v1/tax/trim_budget" => ~w(holder tax_year),
    "/api/v1/news/stories" => ~w(assignment category_id cluster_id cursor fields limit
      min_materiality prompt_version security_id since tier_min),
    "/api/v1/news/stories/:id" => ~w(prompt_version),
    "/api/v1/news/digest" => ~w(ack_cursor consumer include_unlabeled max_rows
      min_materiality page prompt_version since view_id),
    "/api/v1/news/registry" => ~w(cursor limit),
    "/api/v1/news/unlabeled" => ~w(limit prompt_version),
    "/api/v1/crashes" => ~w(min_depth),
    "/api/v1/crashes/comparison" => ~w(include_manual limit min_depth order universe windows),
    "/api/v1/crashes/:key/rankings" => ~w(include_unanswered limit list projection universe),
    "/api/v1/transactions" => ~w(fields from limit portfolio_id running_balance_for
      securities_account_id security_id since to),
    "/api/v1/merges" => ~w(limit),
    "/api/v1/exchange_rates" => ~w(limit),
    "/api/v1/snapshots" => ~w(limit),
    "/api/v1/realized_gains" => ~w(limit trades_limit),
    "/api/v1/income" => ~w(limit transactions_limit),
    "/api/v1/external_flows" => ~w(limit),
    "/api/v1/costs" => ~w(limit)
  }

  # The reads that end on another status than 200: this world holds no such
  # record, and an account or a security is not merged into itself.
  @ends %{
    "/api/v1/crashes/:key/rankings" => 404,
    "/api/v1/dashboards/:id" => 404,
    "/api/v1/news/items/:id" => 404,
    "/api/v1/news/stories/:id" => 404,
    "/api/v1/policy_rules/:id" => 404,
    "/api/v1/portfolios/:portfolio_id/snapshots/:id/comparison" => 404,
    "/api/v1/predictions/:id" => 404,
    "/api/v1/tax/statement_snapshots/:id" => 404,
    "/api/v1/cash_accounts/:id/merge_preview" => 409,
    "/api/v1/securities/:id/merge_preview" => 409,
    "/api/v1/securities_accounts/:id/merge_preview" => 409
  }

  # User story (E25 S4, F70 and G24; #856; R-019):
  # As the operator's agent filtering any read,
  # I want each filter it takes refused by name when it is malformed,
  # so that a garbled call costs me one round trip, and neither fails nor
  # answers as if I had not filtered.
  #
  # Acceptance criteria:
  # - Every GET route under /api/v1, read from the router, is asked with the
  #   parameters listed above, all malformed at once; the routes are the reads
  #   the contract names, none left out. What it refuses by name is left out the
  #   next time, so that the parameters behind it are read too, until it answers.
  # - It refuses the parameters listed for it, no more and no fewer, and then
  #   ends in its answer. None fails or hangs on the way.
  # - A date is malformed before what the database holds and after it. A
  #   `limit` that is no number is refused by every read that takes one, and one
  #   past what the database counts is cut to the read's most.
  test "every read refuses its malformed parameters by name until it answers" do
    ids = ids(world())

    paths = reads()
    assert Enum.sort(paths) == Enum.sort(for "GET " <> path <- Contract.endpoints(), do: path)
    assert Map.keys(@refuses) -- paths == []

    asked = &walk(filled(&1, ids), needed(&1, ids), malformed(&1, &2, &3), [])

    basis = MapSet.new(BasisParam.routes(), &("/api/v1" <> &1))
    refuses = &(Map.get(@refuses, &1, []) ++ if(&1 in basis, do: ["basis"], else: []))

    wrong =
      for path <- paths,
          status = Map.get(@ends, path, 200),
          early = asked.(path, "-5000-01-01", "many"),
          late = asked.(path, "5874898-01-01", @huge),
          early != {status, Enum.sort(refuses.(path))} or elem(late, 0) != status,
          do: {path, early, late}

    assert wrong == []
  end

  # User story (#856, R-019):
  # As the operator's agent passing a count, a horizon or a year,
  # I want one past the read's bound refused by name, and one the read needs
  # named when I leave it out,
  # so that a typo costs me one round trip, not a request that never answers.
  #
  # Acceptance criteria:
  # - The securities list's `offset` and the research log's `days` are refused
  #   one past their bound, a performance read's `year` before any calendar.
  # - Every read that cannot answer without a parameter names it when it is
  #   absent; an empty year "is required" by the trim budget as well.
  # - A wrong filter beside a right one is refused, an unknown portfolio stays a
  #   404 whatever the filter.
  test "a read refuses a number past its bound and names a parameter it misses" do
    %{portfolio: portfolio, security: security} = world = world()
    of_portfolio = "/api/v1/portfolios/#{portfolio.id}"
    ids = ids(world)
    days = IntegerParam.max_days() + 1

    for {path, errors} <- [
          {"/api/v1/securities?offset=#{IntegerParam.max_offset() + 1}",
           %{"offset" => ["is invalid"]}},
          {"/api/v1/notes/unreviewed?days=#{days}", %{"days" => ["is invalid"]}},
          {"/api/v1/notes/expiring?days=#{days}", %{"days" => ["is invalid"]}},
          {of_portfolio <> "/performance?year=-#{@huge}", %{"period" => ["is invalid"]}},
          {"/api/v1/tax/trim_budget?holder=Owner&tax_year=", %{"tax_year" => ["is required"]}},
          {of_portfolio <> "/holdings?security_id=#{security.id}&securities_account_id=abc",
           %{"securities_account_id" => ["is invalid"]}}
        ],
        do: assert(api_errors(path) == errors, path)

    for path <- reads(), needed = needed(path, ids), key <- Map.keys(needed) do
      assert [^key] = filled(path, ids) |> api_errors(Map.delete(needed, key)) |> Map.keys(),
             "#{path} without #{key}"
    end

    unknown = "/api/v1/portfolios/#{portfolio.id + 1_000_000}/plans?classification_id=abc"
    assert api_conn() |> get(unknown) |> json_response(404)
  end

  # User story (R-019, #1301's rule; E25 S4, F70 and G24):
  # As the operator's agent narrowing a read,
  # I want the filter applied, and an empty one read as none,
  # so that the rows I read are the ones I asked for.
  #
  # Acceptance criteria:
  # - A date narrows the transactions, a text the securities.
  # - A security or a depot narrows a portfolio's holdings, a classification
  #   its plans, a `tax_year` the tax statements and the allowance orders.
  # - One that no row has answers an empty list, an empty value every row.
  test "a filter narrows a read to its rows, an empty one leaves them all" do
    %{portfolio: portfolio, depot: depot, security: sable} = world = world()
    birch = create_security!(name: "Birch Hollow Works", ticker: "BHW")
    buy!(world, birch, date: world.booked_on)

    [core, regions] =
      for name <- ["Core tree", "Regions tree"] do
        tree = tree!(name)
        put_targets!(world, [{category!(tree, "Equity"), "0.5"}])
        tree
      end

    for year <- [2024, 2025] do
      statement!("Owner", "Narrowed Bank", Date.new!(year, 12, 31), %{
        taxable_income: "100.00",
        allowance_granted: "1000.00",
        allowance_used: "100.00"
      })

      allowance_order!("Owner", "Narrowed Bank", year, "500.00")
    end

    of_portfolio = "/api/v1/portfolios/#{portfolio.id}"
    from = &Date.add(world.booked_on, &1)
    both = Enum.sort([sable.id, birch.id])
    trees = Enum.sort([core.id, regions.id])

    for {path, field, rows} <- [
          {"/api/v1/transactions", "security_id",
           [{"?from=#{from.(-4)}", both}, {"?from=#{from.(1)}", []}, {"?from=", both}]},
          {"/api/v1/securities", "id",
           [{"?query=Sable", [sable.id]}, {"?query=Maple", []}, {"?query=", both}]},
          {of_portfolio <> "/holdings", "security_id",
           [
             {"", both},
             {"?security_id=#{sable.id}", [sable.id]},
             {"?security_id=#{birch.id + 1_000_000}", []},
             {"?securities_account_id=#{depot.id}", both},
             {"?securities_account_id=#{depot.id + 1_000_000}", []},
             {"?security_id=&securities_account_id=", both}
           ]},
          {of_portfolio <> "/plans", "classification_id",
           [
             {"", trees},
             {"?classification_id=#{core.id}", [core.id]},
             {"?classification_id=#{regions.id + 1_000_000}", []},
             {"?classification_id=", trees}
           ]},
          {"/api/v1/tax/statement_snapshots", "tax_year",
           [
             {"", [2024, 2025]},
             {"?tax_year=2025", [2025]},
             {"?tax_year=2031", []},
             {"?tax_year=", [2024, 2025]}
           ]},
          {"/api/v1/tax/allowance_orders", "tax_year",
           [
             {"", [2024, 2025]},
             {"?tax_year=2025", [2025]},
             {"?tax_year=2031", []},
             {"?tax_year=", [2024, 2025]}
           ]}
        ],
        {query, expected} <- rows do
      data = api_data(path <> query)
      listed = if is_map(data), do: data["plans"], else: data
      assert listed |> Enum.map(& &1[field]) |> Enum.sort() == expected, path <> query
    end

    assert %{"tax_year" => 2025, "allowance_granted" => "1000"} =
             api_data("/api/v1/tax/trim_budget?holder=Owner&tax_year=2025")
  end

  defp reads do
    PortfolixirWeb.Router
    |> Phoenix.Router.routes()
    |> Enum.filter(&(&1.verb == :get and String.starts_with?(&1.path, "/api/v1/")))
    |> Enum.map(& &1.path)
    |> Enum.uniq()
  end

  # Asks with what is still malformed, leaving out what the read refuses by
  # name. Answers the status the read ends on and what it refused, or what
  # stopped it.
  defp walk(path, needed, malformed, refused) do
    conn = get(api_conn(), path, Map.merge(needed, malformed))

    if conn.status == 422 do
      errors = json_response(conn, 422)["errors"]

      case named(errors, malformed) do
        [] -> {errors, Enum.sort(refused)}
        names -> walk(path, needed, Map.drop(malformed, names), refused ++ taken(errors, names))
      end
    else
      {conn.status, Enum.sort(refused)}
    end
  rescue
    exception -> {exception.__struct__, Map.keys(malformed)}
  end

  defp named(%{"period" => _}, %{"from" => _}), do: ["from", "to"]
  defp named(errors, malformed), do: Enum.filter(Map.keys(errors), &is_map_key(malformed, &1))

  # A read with a closed list of parameters names the ones it does not take.
  defp taken(errors, names),
    do: Enum.reject(names, &(errors[&1] == nil or hd(errors[&1]) =~ "is unknown"))

  # The listed parameters malformed. The allocation reads answer a malformed
  # classification as an unknown one, 404, so theirs stays well-formed.
  defp malformed(path, far, limit) do
    texts =
      if path =~ ~r/allocation$|category-results$/,
        do: @texts -- ["classification_id"],
        else: @texts

    for {keys, value} <- [{texts, @nul}, {@numbers, @huge}, {@dates, far}, {["limit"], limit}],
        key <- keys,
        into: %{},
        do: {key, value}
  end

  # What a read cannot answer without, well-formed.
  defp needed(path, ids) do
    case path |> String.split("/") |> List.last() do
      "merge_preview" -> %{"target_id" => id_before(path, ids)}
      "benchmark" -> %{"benchmark" => "rate:0.02"}
      "allocation" -> %{"classification_id" => ids["classifications"]}
      "category-results" -> %{"classification_id" => ids["classifications"]}
      "profiles" -> %{"holder" => "Owner"}
      "stories" -> %{"security_id" => ids["securities"]}
      "trim_budget" -> %{"holder" => "Owner", "tax_year" => "2025"}
      "unlabeled" -> %{"prompt_version" => "v1"}
      _other -> %{}
    end
  end

  # The world's records by the path segment that holds their id.
  defp ids(world) do
    %{
      "portfolios" => world.portfolio.id,
      "securities" => world.security.id,
      "cash_accounts" => world.cash.id,
      "securities_accounts" => world.depot.id,
      "transactions" => world.booking.id,
      "classifications" => tree!("Core tree").id,
      "buckets" => bucket!("Core").id,
      "views" => view!("Core", :all).id
    }
  end

  defp filled(path, ids) do
    Regex.replace(~r/([a-z_]+)\/:[a-z_]+/, path, fn _whole, segment ->
      "#{segment}/#{Map.get(ids, segment, 1)}"
    end)
  end

  defp id_before(path, ids), do: Map.fetch!(ids, path |> String.split("/") |> Enum.at(3))
end
