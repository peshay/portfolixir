defmodule PortfolixirWeb.ApiV1ListLimitsTest do
  # Every list read has a default and a maximum row count and says when it cut
  # rows, and the quote upsert has a row cap, so one authenticated call cannot
  # ask the instance to materialise an unbounded table (#771, #776, #1254).
  # Which reads refuse a malformed limit is api_v1_read_param_bounds_test's; the
  # reads of predictions, sales, movers, crashes and news hold their limits in
  # files of their own. Every name and amount is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      policy_rule!: 3,
      put_quote!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      rate_day: 0,
      research_note!: 2,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios.Snapshots
  alias PortfolixirWeb.Api.V1.ListLimit

  # User story:
  # As the operator whose agent reads lists over the API,
  # I want a missing limit to mean a generous default and an oversized limit to be capped,
  # so that a routine read never changes and a hostile one is bounded.
  #
  # Acceptance criteria:
  # - Absent or blank: the default. An integer or numeric string: itself, capped at the maximum.
  # - Zero, negative, non-numeric: an error naming the field.
  test "parses, defaults and caps the limit parameter" do
    for {params, parsed} <- [
          {%{}, {:ok, 100}},
          {%{"limit" => ""}, {:ok, 100}},
          {%{"limit" => "50"}, {:ok, 50}},
          {%{"limit" => 50}, {:ok, 50}},
          {%{"limit" => "999999"}, {:ok, 1_000}},
          {%{"limit" => 999_999}, {:ok, 1_000}},
          {%{"limit" => "0"}, {:error, :limit}},
          {%{"limit" => 0}, {:error, :limit}},
          {%{"limit" => "-5"}, {:error, :limit}},
          {%{"limit" => "abc"}, {:error, :limit}},
          {%{"limit" => "5x"}, {:error, :limit}},
          {%{"limit" => [1]}, {:error, :limit}}
        ],
        do: assert(ListLimit.parse(params, 100, 1_000) == parsed, inspect(params))
  end

  # User story (security review 2026-10-12, K17; #1254):
  # As the operator whose agent reads lists over the API,
  # I want an answer called truncated only when a row was left out,
  # so that a whole list as long as its limit is not taken for a part.
  #
  # Acceptance criteria:
  # - One row past the limit is fetched to know, and never answered.
  # - The page keeps the first rows; the quote history keeps the last.
  test "an answer is truncated only when a row past its limit is left out" do
    assert ListLimit.fetch(2) == 3

    for {rows, first, last, truncated} <- [
          {[], [], [], false},
          {[1], [1], [1], false},
          {[1, 2], [1, 2], [1, 2], false},
          {[1, 2, 3], [1, 2], [2, 3], true}
        ] do
      assert ListLimit.page(rows, 2) == {first, truncated}
      assert ListLimit.page_newest(rows, 2) == {last, truncated}
    end
  end

  # User story (#771, #776, #1254):
  # As the operator whose agent reads lists over the API,
  # I want every capped list read to echo the limit it applied and say
  # whether that limit cut rows,
  # so that my agent never takes a capped answer for the whole one.
  #
  # Acceptance criteria:
  # - A list read under /api/v1 carries `limit` (the cap it applied) and
  #   `truncated` (true when more rows matched than the answer holds): at the
  #   top level beside `data` when `data` is the list, inside `data` when
  #   `data` is an object.
  # - The answer holds as many rows as its limit when it was cut; one that
  #   holds exactly its limit, with none left out, is whole.
  # - A limit past the read's most is cut to it; without one the read applies
  #   its default. No plain read carries `has_more`, the delta reads' word for
  #   a page.
  # - A roll-up's cap is on the years of its annual matrix, and its
  #   `truncated` says whether years were left out.
  test "every capped list read echoes its limit and says when the cap cut rows" do
    wrong =
      for {path, key, default, most} <- capped_reads!(),
          {_limit, _truncated, count} = whole = answer(path, key, %{"limit" => "999999999"}),
          answers = [
            answer(path, key, %{"limit" => "1"}),
            answer(path, key, %{"limit" => "#{count}"}),
            whole,
            answer(path, key, %{})
          ],
          count < 2 or
            answers != [
              {1, true, 1},
              {count, false, count},
              {most, false, count},
              {default, false, count}
            ],
          do: {path, answers}

    assert wrong == []
  end

  # The limit a read echoes, whether it was cut and how many rows it holds: at
  # the top level where `data` is the list, beside the rows under `key` where
  # `data` is an object. An answer with `has_more` counts as none.
  defp answer(path, key, params) do
    body = api_conn() |> get(path, params) |> json_response(200)
    holder = if key, do: body["data"], else: body

    if is_map_key(body, "has_more"),
      do: {:has_more, body["has_more"], 0},
      else: {holder["limit"], holder["truncated"], length(holder[key || "data"])}
  end

  # At least two rows behind every capped read. Answers each read's path, the
  # key of its rows, its default limit and its most.
  defp capped_reads! do
    %{portfolio: portfolio} = world = base_world()

    [traded, held, noted] =
      for name <- ["Traded Co", "Held Co", "Noted Co"], do: create_security!(name: name)

    # Two years of deposits, interest, fees, closed trades: the four roll-ups.
    for year <- [2025, 2026] do
      deposit!(world, "1000", Date.new!(year, 1, 10))
      book_cash!(world, "interest", "5", Date.new!(year, 1, 20))
      buy!(world, traded, price: "100", fees: "1.50", date: Date.new!(year, 2, 1))
      sell!(world, traded, quantity: "1", price: "110", date: Date.new!(year, 3, 1))
    end

    # Two held positions with no research-log entry: the unreviewed queue.
    for security <- [held, traded], do: buy!(world, security, date: ~D[2026-04-01])

    # Two non-primary entries on an unheld security, each a dated block about
    # to lapse: a security's log, the uncorroborated and the expiring queues.
    for days <- [5, 12],
        do:
          research_note!(noted,
            kind: "decision",
            source_quality: "awareness",
            as_of: day(0),
            valid_until: day(days)
          )

    # Two past, unconfirmed, never-checked events and two due ones: a
    # security's events, the unconfirmed, stale and upcoming queues.
    for days <- [-20, -10, 3, 6] do
      {:ok, _} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: held.id,
          kind: "earnings",
          date: day(days),
          timing: "estimated",
          source_quality: "awareness"
        })
    end

    # Three quotes, the manual ones split into two stretches by a provider's.
    put_quote!(held, ~D[2026-01-02], "10", "manual")
    put_quote!(held, ~D[2026-01-05], "11", "portfolio_performance")
    put_quote!(held, ~D[2026-01-06], "12", "manual")

    for rate <- ["25.1", "25.2"], do: put_rate!("CZK", rate_day(), rate)

    for {name, date} <- [{"first", ~D[2026-01-05]}, {"second", ~D[2026-02-01]}],
        do: snapshot!(name, date)

    for n <- 1..2 do
      policy_rule!(world, "Truncation cap #{n}", %{
        subject_type: "security",
        security_id: held.id,
        measure: "weight",
        kind: "cap",
        threshold: "50",
        severity: "hard"
      })
    end

    savings = cash!(portfolio, "Savings")
    for n <- 1..2, do: merge_cash!(cash!(portfolio, "Savings, former #{n}"), savings)

    [
      {"/api/v1/transactions", nil, 10_000, 50_000},
      {"/api/v1/securities", nil, 5_000, 20_000},
      {"/api/v1/securities/#{noted.id}/notes", "entries", 1_000, 10_000},
      {"/api/v1/securities/#{held.id}/events", "events", 1_000, 10_000},
      {"/api/v1/portfolios/#{portfolio.id}/policy_rules", "rules", 1_000, 10_000},
      {"/api/v1/journal", nil, 100, 1_000},
      {"/api/v1/merges", nil, 100, 1_000},
      {"/api/v1/exchange_rates", nil, 50_000, 200_000},
      {"/api/v1/securities/#{held.id}/quotes", nil, 20_000, 50_000},
      {"/api/v1/securities/#{held.id}/quotes/manual", "stretches", 100, 1_000},
      {"/api/v1/snapshots", "snapshots", 1_000, 10_000},
      {"/api/v1/realized_gains", "annual", 100, 1_000},
      {"/api/v1/income", "annual", 100, 1_000},
      {"/api/v1/external_flows", "annual", 100, 1_000},
      {"/api/v1/costs", "annual", 100, 1_000},
      {"/api/v1/notes/unreviewed", "positions", 1_000, 10_000},
      {"/api/v1/notes/uncorroborated", "entries", 1_000, 10_000},
      {"/api/v1/notes/expiring", "entries", 1_000, 10_000},
      {"/api/v1/events/upcoming", "events", 1_000, 10_000},
      {"/api/v1/events/unconfirmed", "events", 1_000, 10_000},
      {"/api/v1/events/stale", "events", 1_000, 10_000}
    ]
  end

  # User story (#771, #776):
  # As the operator whose agent asks a list for less,
  # I want the cut to keep the rows that matter most in that read's own order,
  # so that a short answer is never the stale half of the long one.
  #
  # Acceptance criteria:
  # - A quote read keeps the newest rows of its window, ascending; a security's
  #   log its newest entries, while the thesis state reads the whole log; the
  #   expiring read the entries that lapse first; the snapshot list the newest.
  test "a cut keeps the rows its read puts first" do
    security = create_security!(name: "Logged Co")
    blocked = create_security!(name: "Blocked Co")
    log = "/api/v1/securities/#{security.id}/notes"

    put_quotes!(security, for(day <- 1..5, do: {Date.new!(2026, 1, day), "1#{day}"}))

    # The thesis is the oldest entry, so the cut leaves it out.
    research_note!(security,
      kind: "thesis",
      body: "synthetic thesis",
      as_of: ~D[2026-03-01],
      invalidation_condition: "a condition"
    )

    for day <- 2..3, do: research_note!(security, as_of: Date.new!(2026, 3, day))

    for days <- [20, 5, 12],
        do: research_note!(blocked, kind: "decision", as_of: day(0), valid_until: day(days))

    for {name, date} <- [
          {"older", ~D[2026-01-05]},
          {"newest", ~D[2026-03-01]},
          {"middle", ~D[2026-02-01]}
        ],
        do: snapshot!(name, date)

    for {path, key, field, kept} <- [
          {"/api/v1/securities/#{security.id}/quotes", nil, "date", ["2026-01-04", "2026-01-05"]},
          {log, "entries", "as_of", ["2026-03-03", "2026-03-02"]},
          {"/api/v1/notes/expiring", "entries", "days_until_expiry", [5, 12]},
          {"/api/v1/snapshots", "snapshots", "name", ["newest", "middle"]}
        ] do
      data = api_data(path <> "?limit=2")
      assert Enum.map(if(key, do: data[key], else: data), & &1[field]) == kept, path
    end

    assert %{"thesis_state" => %{"thesis" => "synthetic thesis"} = state} = api_data(log)
    assert api_data(log <> "?limit=2")["thesis_state"] == state
  end

  # User story (#776):
  # As the operator whose agent reads the cash-flow roll-ups,
  # I want a cut to keep the newest years and to name itself in the basis,
  # so that a shorter answer never reads as a shorter history.
  #
  # Acceptance criteria:
  # - The realized gains, the income, the external flows and the costs keep the
  #   newest years of their annual matrix.
  # - computation_basis.window says how many, or that the history is full, and
  #   where the years are the bookings' own that one dated ahead counts from
  #   its day (#1689).
  test "a roll-up's cut keeps the newest years and names itself in the basis" do
    world = base_world()
    security = create_security!(name: "Cut Co")

    for year <- [2024, 2025, 2026] do
      deposit!(world, "100", Date.new!(year, 1, 10))
      book_cash!(world, "interest", "5", Date.new!(year, 1, 20))
      buy!(world, security, price: "100", fees: "1.50", date: Date.new!(year, 2, 1))
      sell!(world, security, quantity: "1", price: "110", date: Date.new!(year, 3, 1))
    end

    booked = "grouped by booking date; a booking dated after today counts from its day"

    for {path, grouping} <- [
          {"/api/v1/realized_gains", "grouped by each trade's close date"},
          {"/api/v1/income", booked},
          {"/api/v1/external_flows", booked},
          {"/api/v1/costs", booked}
        ],
        {query, years, window} <- [
          {"?limit=2", [2026, 2025], "the newest 2 years of the full ledger history, "},
          {"", [2026, 2025, 2024], "full ledger history, "}
        ] do
      rollup = api_data(path <> query)
      assert Enum.map(rollup["annual"], & &1["year"]) == years, path <> query
      assert rollup["computation_basis"]["window"] == window <> grouping, path <> query
    end
  end

  # User story (ADR-0054, amendment of 2027-01-01, point 3; #776):
  # As the operating agent asking for one security's trades, a portfolio's
  # income or the realized gains,
  # I want to ask for the newest rows alone and be told how many there are,
  # so that fifteen years of payments do not come with every look at a figure.
  #
  # Acceptance criteria:
  # - A limit keeps the newest rows: of each leg of a security's trades, of the
  #   income's payments (transactions_limit over every portfolio), of the
  #   realized gains' trades (trades_limit), since limit is the years of these
  #   two, in the order they had.
  # - The answer says the limit, whether it cut rows and how many there are;
  #   without one it holds every row, as before.
  # - The figures beside the rows are those of the whole history: the FIFO
  #   matching, the income's years, the three figures of the realized gains.
  # - A limit that is no number is a 422 naming it.
  test "a read that answers every row by itself keeps the newest when asked" do
    %{portfolio: portfolio} = world = base_world()
    security = create_security!(name: "Traded Co")

    for month <- 1..3 do
      buy!(world, security, quantity: "2", price: "100", date: Date.new!(2026, month, 1))
      sell!(world, security, quantity: "1", price: "110", date: Date.new!(2026, month, 2))

      book_cash!(world, "dividend", "#{month}", Date.new!(2026, month, 3),
        security_id: security.id
      )
    end

    trades = "/api/v1/securities/#{security.id}/trades"
    income = "/api/v1/portfolios/#{portfolio.id}/income"
    gains = "/api/v1/realized_gains"

    whole = api_data(trades)
    assert {whole["limit"], whole["truncated"]} == {nil, false}
    assert whole["totals"] == %{"open_lots" => 2, "closed_trades" => 3, "orphan_sells" => 0}

    cut = api_data(trades <> "?limit=1")
    assert {cut["limit"], cut["truncated"], cut["totals"]} == {1, true, whole["totals"]}
    for leg <- ~w(open_lots closed_trades), do: assert(cut[leg] == Enum.take(whole[leg], -1), leg)
    assert hd(cut["closed_trades"])["close_date"] == "2026-03-02"
    assert cut["basis"]["bound"] =~ "the FIFO matcher always reads the whole history"

    for {limit, truncated} <- [{"2", true}, {"3", false}, {"999999999", false}],
        do: assert(api_data(trades <> "?limit=" <> limit)["truncated"] == truncated, limit)

    for {path, key, limit, truncated, total} <- [
          {income, "transactions", "limit", "truncated", "transactions_total"},
          {"/api/v1/income", "transactions", "transactions_limit", "transactions_truncated",
           "transactions_total"},
          {gains, "trades", "trades_limit", "trades_truncated", "trades_total"}
        ] do
      whole = api_data(path)
      assert {whole[limit], whole[truncated], whole[total]} == {nil, false, 3}, path
      assert length(whole[key]) == 3, path

      cut = api_data(path <> "?#{limit}=2")
      assert {cut[limit], cut[truncated], cut[total]} == {2, true, 3}, path
      assert cut[key] == Enum.take(whole[key], 2), path
      assert hd(cut[key])[if(path == gains, do: "close_date", else: "date")] =~ "2026-03", path

      changed = [key, limit, truncated]
      assert Map.drop(cut, changed) == Map.drop(whole, changed), path
    end

    for path <- [
          trades <> "?limit=0",
          income <> "?limit=x",
          "/api/v1/income?transactions_limit=0",
          gains <> "?trades_limit=-1"
        ] do
      [_path, name] = Regex.run(~r/\?(\w+)=/, path)
      assert api_errors(path) == %{name => ["is invalid"]}, path
    end
  end

  # User story:
  # As the operator,
  # I want a quote upsert refused past a row cap,
  # so that one request cannot carry an unbounded number of rows.
  #
  # Acceptance criteria:
  # - More rows than the cap answer 422 naming the cap; nothing is written.
  test "the quote upsert refuses more rows than the cap" do
    security = create_security!(name: "Cap Co")
    cap = ListLimit.quote_upsert_max_rows()

    rows =
      for i <- 1..(cap + 1),
          do: %{"date" => Date.to_iso8601(Date.add(~D[2000-01-01], i)), "close" => "1.00"}

    refused = api_request(:put, "/api/v1/securities/#{security.id}/quotes", %{"quotes" => rows})

    assert %{"errors" => %{"quotes" => [message]}} = json_response(refused, 422)
    assert message =~ Integer.to_string(cap)
    assert Quotes.range(security.id, ~D[1990-01-01], ~D[2100-01-01]) == []
  end

  defp snapshot!(name, date) do
    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: name, as_of: date, view_id: nil})
  end

  defp merge_cash!(source, target) do
    {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)
    plan = %{plan_digest: preview.plan_digest}

    {:ok, _, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, plan)
  end
end
