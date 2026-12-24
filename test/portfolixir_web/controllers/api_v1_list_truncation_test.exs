defmodule PortfolixirWeb.ApiV1ListTruncationTest do
  # Issue #1254 (Sprint 22, A1): every capped list read under /api/v1 says
  # whether its cap cut rows. K17 gave the five delta reads `limit` and
  # `truncated`; the other capped reads answered a cut list with no flag, and
  # several did not echo the limit they applied, so an agent could not tell a
  # complete answer from a capped one. The sweep below covers every read that
  # applies a default or maximum row cap, the five delta reads included, so a
  # read added to the family without the fields fails here. Every name and
  # amount is synthetic.
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Fx
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.Snapshots

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    Map.put(seed!(), :conn, conn)
  end

  # User story:
  # As the operator whose agent reads lists over the API,
  # I want every capped list read to echo the limit it applied and say
  # whether that limit cut rows,
  # so that my agent never takes a capped answer for the whole one.
  #
  # Acceptance criteria:
  # - Every list read under /api/v1 that applies a default or maximum row cap
  #   carries `limit` (the cap it applied) and `truncated` (true when more
  #   rows matched than the answer holds), where the five delta reads carry
  #   them: at the top level beside `data` when `data` is the list, inside
  #   `data` when `data` is an object.
  # - A read whose cap cut rows answers truncated: true; one whose answer is
  #   whole answers truncated: false.
  # - The answer holds as many rows as its limit when it was cut; one that
  #   holds exactly its limit, with none left out, is whole.
  # - Without a limit it echoes the read's default. No plain read carries
  #   `has_more`, the delta reads' word for a page.
  # - A roll-up's cap is on the years of its annual matrix, and its
  #   `truncated` says whether years were left out.
  test "every capped list read echoes its limit and says when the cap cut rows", ctx do
    wrong =
      for {path, key, default} <- ctx.reads,
          {_limit, _truncated, count} = whole = answer(ctx.conn, path, key, %{"limit" => "1000"}),
          answers = [
            answer(ctx.conn, path, key, %{"limit" => "1"}),
            answer(ctx.conn, path, key, %{"limit" => "#{count}"}),
            whole,
            answer(ctx.conn, path, key, %{})
          ],
          count < 2 or
            answers != [
              {1, true, 1},
              {count, false, count},
              {1000, false, count},
              {default, false, count}
            ],
          do: {path, answers}

    assert wrong == []
  end

  # The quote read's limit keeps the newest rows, ascending: the row a cut
  # leaves out is the oldest, never the newest.
  test "a cut quote read keeps the newest rows and leaves out the oldest", ctx do
    body =
      ctx.conn
      |> get("/api/v1/securities/#{ctx.held.id}/quotes", %{"limit" => "1"})
      |> json_response(200)

    assert %{"limit" => 1, "truncated" => true, "data" => [row]} = body
    assert row["date"] == "2026-01-06"
  end

  # The limit a read echoes, whether it was cut and how many rows it holds: at
  # the top level where `data` is the list, beside the rows under `key` where
  # `data` is an object.
  defp answer(conn, path, key, params) do
    body = conn |> get(path, params) |> json_response(200)
    holder = if key, do: body["data"], else: body

    if is_map_key(body, "has_more"),
      do: :has_more,
      else: {holder["limit"], holder["truncated"], length(holder[key || "data"])}
  end

  # At least two rows behind every capped read and far fewer than 1000, so
  # limit=1 cuts one and limit=1000 cuts none. Returns each read's path, the key
  # of its rows and its default limit, and the security whose quotes are stored.
  defp seed! do
    world = base_world()
    today = Clock.today()
    traded = create_security!(name: "Traded Co", ticker: "TRD")
    held = create_security!(name: "Held Co", ticker: "HLD")
    noted = create_security!(name: "Noted Co", ticker: "NTD")

    # Two years of deposits, fees, closed trades: the three roll-ups.
    for year <- [2025, 2026] do
      deposit!(world, "1000", Date.new!(year, 1, 10))
      buy!(world, traded, quantity: "1", price: "100", fees: "1.50", date: Date.new!(year, 2, 1))
      sell!(world, traded, quantity: "1", price: "110", date: Date.new!(year, 3, 1))
    end

    # Two held positions with no research-log entry: the unreviewed queue.
    buy!(world, held, quantity: "1", price: "50", date: ~D[2026-04-01])
    buy!(world, traded, quantity: "1", price: "100", date: ~D[2026-04-01])

    # Two non-primary entries on an unheld security, each a dated block about
    # to lapse: a security's log, the uncorroborated and the expiring queues.
    for days <- [5, 12] do
      {:ok, _} =
        Knowledge.append_note(Actor.owner_ui(), %{
          security_id: noted.id,
          author: "agent",
          kind: "decision",
          body: "block for #{days} days",
          source_quality: "awareness",
          as_of: today,
          valid_until: Date.add(today, days)
        })
    end

    # Two past, unconfirmed, never-checked events and two due ones: a
    # security's events, the unconfirmed, stale and upcoming queues.
    for date <- [
          Date.add(today, -20),
          Date.add(today, -10),
          Date.add(today, 3),
          Date.add(today, 6)
        ] do
      {:ok, _} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: held.id,
          kind: "earnings",
          date: date,
          timing: "estimated",
          source_quality: "awareness"
        })
    end

    # Two manual stretches split by a provider row, and three quotes.
    {:ok, 3} =
      Quotes.upsert_many(held.id, [
        %{date: ~D[2026-01-02], close: "10", source: "manual"},
        %{date: ~D[2026-01-05], close: "11", source: "portfolio_performance"},
        %{date: ~D[2026-01-06], close: "12", source: "manual"}
      ])

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-02-10],
          rate: "1.25",
          source: "manual"
        },
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-02-11],
          rate: "1.26",
          source: "manual"
        }
      ])

    for {name, date} <- [{"first", ~D[2026-01-05]}, {"second", ~D[2026-02-01]}] do
      {:ok, _} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: name, as_of: date, view_id: nil})
    end

    for n <- 1..2 do
      {:ok, _} =
        PolicyRules.create_rule(
          Actor.owner_ui(),
          %{
            portfolio_id: world.portfolio.id,
            name: "Truncation cap #{n}",
            version: %{
              subject_type: "security",
              security_id: held.id,
              measure: "weight",
              kind: "cap",
              threshold: "50",
              severity: "hard"
            }
          },
          today: today
        )
    end

    two_merges!()

    reads = [
      {"/api/v1/transactions", nil, 10_000},
      {"/api/v1/securities", nil, 5_000},
      {"/api/v1/securities/#{noted.id}/notes", "entries", 1_000},
      {"/api/v1/securities/#{held.id}/events", "events", 1_000},
      {"/api/v1/portfolios/#{world.portfolio.id}/policy_rules", "rules", 1_000},
      {"/api/v1/journal", nil, 100},
      {"/api/v1/merges", nil, 100},
      {"/api/v1/exchange_rates", nil, 50_000},
      {"/api/v1/securities/#{held.id}/quotes", nil, 20_000},
      {"/api/v1/securities/#{held.id}/quotes/manual", "stretches", 100},
      {"/api/v1/snapshots", "snapshots", 1_000},
      {"/api/v1/realized_gains", "annual", 100},
      {"/api/v1/external_flows", "annual", 100},
      {"/api/v1/costs", "annual", 100},
      {"/api/v1/notes/unreviewed", "positions", 1_000},
      {"/api/v1/notes/uncorroborated", "entries", 1_000},
      {"/api/v1/notes/expiring", "entries", 1_000},
      {"/api/v1/events/upcoming", "events", 1_000},
      {"/api/v1/events/unconfirmed", "events", 1_000},
      {"/api/v1/events/stale", "events", 1_000}
    ]

    %{reads: reads, held: held}
  end

  defp two_merges! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Merged", base_currency_code: "EUR"})

    # Distinct bookings, so no merge meets a duplicate to choose about.
    [savings, old, older] =
      for {name, day} <- [{"Savings", 2}, {"Savings (old)", 3}, {"Savings (older)", 4}] do
        {:ok, cash} =
          Portfolios.create_cash_account(Actor.owner_ui(), %{
            portfolio_id: portfolio.id,
            name: name,
            currency_code: "EUR"
          })

        {:ok, _} =
          Ledger.create_transaction(Actor.owner_ui(), %{
            portfolio_id: portfolio.id,
            cash_account_id: cash.id,
            type: "deposit",
            date: Date.new!(2025, 1, day),
            gross_amount: "#{day}0.00",
            currency_code: "EUR"
          })

        cash
      end

    for {source, target} <- [{older, old}, {old, savings}] do
      {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)

      {:ok, _record, :applied} =
        Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{
          plan_digest: preview.plan_digest
        })
    end
  end
end
