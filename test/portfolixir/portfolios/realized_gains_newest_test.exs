defmodule Portfolixir.Portfolios.RealizedGainsNewestTest do
  # #1030 (Sprint 18 F7): the Overview card's read of the newest closed
  # trades — the realized report's own projection, computed without the rest
  # of the report.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Ledger.TradeReturn
  alias Portfolixir.Portfolios.RealizedGains

  # Closed trades whose order the read must keep exactly as the report has
  # it: a close-date tie across two securities, two sells of one security on
  # one day, a sell consuming two lots, a pound sale converted at its close
  # date's rate and one with no stored rate (excluded and named), a sale of
  # delivered-in shares (no trade) and trades older than the cut.
  defp seed! do
    world = base_world(name: "Newest World", cash_name: "Girokonto", depot_name: "Depot 1")
    deposit!(world, "100000", ~D[2023-01-02])

    gbp =
      Map.merge(
        world,
        add_depot(world.portfolio,
          currency: "GBP",
          cash_name: "GBP Konto",
          depot_name: "GBP Depot"
        )
      )

    old = create_security!(name: "Oldmoor Paper", ticker: nil)
    buy!(world, old, quantity: "3", price: "100", date: ~D[2023-02-01])
    sell!(world, old, quantity: "3", price: "110", date: ~D[2023-03-01])

    long = create_security!(name: "Longacre Rail", ticker: nil)
    buy!(world, long, quantity: "10", price: "100", date: ~D[2024-01-02])
    sell!(world, long, quantity: "10", price: "144", date: ~D[2026-01-01])

    tie_a = create_security!(name: "Tie Alpha", ticker: nil)
    buy!(world, tie_a, quantity: "5", price: "100", date: ~D[2024-03-01])
    buy!(world, tie_a, quantity: "5", price: "110", date: ~D[2024-09-02])
    sell!(world, tie_a, quantity: "10", price: "120", date: ~D[2026-03-10])

    tie_b = create_security!(name: "Tie Bravo", ticker: nil)
    buy!(world, tie_b, quantity: "4", price: "50", date: ~D[2026-02-02])
    sell!(world, tie_b, quantity: "4", price: "45", date: ~D[2026-03-10])

    twice = create_security!(name: "Twice Sold Co", ticker: nil)
    buy!(world, twice, quantity: "10", price: "10", date: ~D[2025-01-06])
    sell!(world, twice, quantity: "4", price: "12", date: ~D[2026-04-01])
    sell!(world, twice, quantity: "6", price: "9", date: ~D[2026-04-01])

    pound = create_security!(name: "Unrated Pound plc", ticker: nil, currency: "GBP")
    buy!(gbp, pound, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
    sell!(gbp, pound, quantity: "2", price: "30", date: ~D[2026-04-20], currency: "GBP")

    rated = create_security!(name: "Rated Pound plc", ticker: nil, currency: "GBP")
    buy!(gbp, rated, quantity: "2", price: "10", date: ~D[2025-01-09], currency: "GBP")
    sell!(gbp, rated, quantity: "2", price: "20", date: ~D[2026-04-16], currency: "GBP")
    put_rate!("GBP", ~D[2026-04-16], "0.80")

    delivered = create_security!(name: "Delivered Only AG", ticker: nil)
    deliver_untraded!(world, delivered, "5", date: ~D[2026-01-10])
    sell!(world, delivered, quantity: "5", price: "20", date: ~D[2026-05-01])

    world
  end

  # One more security sold at a gain, held a year and a half.
  defp sold_security!(world, n) do
    security = create_security!(name: "Extra Holdings #{n}", ticker: nil)
    buy!(world, security, quantity: "10", price: "100", date: ~D[2024-06-03])
    sell!(world, security, quantity: "10", price: "105", date: ~D[2025-12-01])
  end

  # How many queries `fun` sends, those of its tasks too (an Ecto preload of
  # several associations runs in tasks).
  defp queries(fun) do
    {_result, queries} = capture_all_queries(fun)
    length(queries)
  end

  # User story (#1030):
  # As a local portfolio maintainer landing on the Overview,
  # I want the closed-trades card read to be the realized report's newest
  # rows, computed without the rest of the report,
  # so that the card is cheaper and never a different card.
  #
  # Acceptance criteria:
  # - The newest `limit` converted trades, in the report's order (ties
  #   included), with the same fields and figures, the annualized return
  #   among them; a pound trade's result at its close date's rate.
  # - The same exclusions: count and named securities, over every trade.
  # - The same base currency.
  test "the newest trades are the report's own, cut to the limit" do
    seed!()
    report = RealizedGains.report()

    for limit <- [1, 3, 5, 50] do
      assert Map.take(RealizedGains.newest_trades(limit), [:base_currency, :trades, :excluded]) ==
               %{
                 base_currency: report.base_currency,
                 trades: Enum.take(report.trades, limit),
                 excluded: report.excluded
               }
    end

    newest = RealizedGains.newest_trades(5)

    # (40 - 20) GBP at 0.80 GBP a euro are 25 EUR.
    assert Enum.map(
             newest.trades,
             &{&1.security_name, &1.close_date,
              Decimal.to_string(Decimal.round(&1.realized_base, 2))}
           ) == [
             {"Rated Pound plc", ~D[2026-04-16], "25.00"},
             {"Twice Sold Co", ~D[2026-04-01], "8.00"},
             {"Twice Sold Co", ~D[2026-04-01], "-6.00"},
             {"Tie Bravo", ~D[2026-03-10], "-20.00"},
             {"Tie Alpha", ~D[2026-03-10], "150.00"}
           ]

    # #1198: excluded.by_reason tells a missing rate from a missing leg.
    assert newest.excluded == %{
             count: 1,
             securities: ["Unrated Pound plc"],
             by_reason: %{
               no_rate: %{count: 1, securities: ["Unrated Pound plc"]},
               missing_settlement_leg: %{count: 0, securities: []},
               # #1310: the third reason.
               third_currency: %{count: 0, securities: []},
               other_account_currency: %{count: 0, securities: []},
               zero_amount: %{count: 0, securities: []}
             }
           }

    assert Enum.all?(newest.trades, &Map.has_key?(&1, :annualized_return))
  end

  # User story (#1320, the Overview's polish list #1358; Sprint 31 D3):
  # As the operator reading the note under „Verkaufsrückblick“,
  # I want two left-out securities of one name told apart,
  # so that „Twin Pound plc“ twice does not read as one sale named twice.
  #
  # Acceptance criteria:
  # - The read names each left-out security by its id and name per reason
  #   (`excluded_securities`), one entry per security, by name then id, so
  #   the note can tell twins apart; the `excluded` summary stays the
  #   report's.
  test "the left-out securities carry their ids, twins apart" do
    world = base_world(name: "Twin World", cash_name: "Girokonto", depot_name: "Depot 1")

    gbp =
      Map.merge(
        world,
        add_depot(world.portfolio, currency: "GBP", cash_name: "GBP Konto", depot_name: "GBP")
      )

    twins =
      for isin <- ~w(GB0000000102 GB0000000101) do
        twin = create_security!(name: "Twin Pound plc", ticker: nil, currency: "GBP", isin: isin)
        buy!(gbp, twin, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
        # Sold in two parts: two sales left out, the security named once.
        sell!(gbp, twin, quantity: "1", price: "30", date: ~D[2026-04-20], currency: "GBP")
        sell!(gbp, twin, quantity: "1", price: "31", date: ~D[2026-04-21], currency: "GBP")
        twin
      end

    newest = RealizedGains.newest_trades(5)

    assert newest.excluded.by_reason.no_rate == %{count: 4, securities: ["Twin Pound plc"]}

    assert newest.excluded_securities.no_rate ==
             twins
             |> Enum.sort_by(& &1.id)
             |> Enum.map(&%{security_id: &1.id, security_name: "Twin Pound plc"})

    assert newest.excluded_securities.missing_settlement_leg == []
  end

  test "with no sell the newest trades are empty" do
    base_world(name: "Quiet World", cash_name: "Girokonto", depot_name: "Depot 1")

    assert RealizedGains.newest_trades(5) == %{
             base_currency: "EUR",
             trades: [],
             excluded_securities: %{
               no_rate: [],
               missing_settlement_leg: [],
               third_currency: [],
               other_account_currency: [],
               zero_amount: []
             },
             excluded: %{
               count: 0,
               securities: [],
               by_reason: %{
                 no_rate: %{count: 0, securities: []},
                 missing_settlement_leg: %{count: 0, securities: []},
                 # #1310: the third reason.
                 third_currency: %{count: 0, securities: []},
                 other_account_currency: %{count: 0, securities: []},
                 zero_amount: %{count: 0, securities: []}
               }
             }
           }
  end

  # How many trades `fun` annualizes, traced in a process of its own, so that
  # no other test's calls are counted.
  defp annualized(fun) do
    # A module that is not loaded yet has no function to trace.
    Code.ensure_loaded!(TradeReturn)
    session = :trace.session_create(:annualized_trades, self(), [])

    reader =
      Task.async(fn ->
        receive do: (:read -> fun.())
      end)

    assert :trace.function(session, {TradeReturn, :annualized, 2}, true, [:local]) == 1
    :trace.process(session, reader.pid, true, [:call])
    send(reader.pid, :read)
    Task.await(reader)
    delivered = :trace.delivered(session, reader.pid)
    assert_receive {:trace_delivered, _pid, ^delivered}
    :trace.session_destroy(session)
    calls(0)
  end

  defp calls(count) do
    receive do
      {:trace, _pid, :call, {TradeReturn, :annualized, _args}} -> calls(count + 1)
    after
      0 -> count
    end
  end

  # User story (#1030):
  # As the operator whose Overview is the landing page,
  # I want the read of the newest trades to compute only the trades it
  # returns,
  # so that it does not cost more with every trade I ever closed.
  #
  # Acceptance criteria:
  # - Its query count does not grow with the number of sold securities: the
  #   transactions are read once, not per security, and no latest close or
  #   open-lot rate is looked up. (The whole report's count does grow — about
  #   eight queries per sold security in the issue's probe.)
  # - Of the eight closed trades it annualizes the five it returns; the report
  #   annualizes them all.
  test "the read computes only the trades it returns, in queries that do not grow" do
    world = seed!()

    assert annualized(fn -> RealizedGains.newest_trades(5) end) == 5
    assert annualized(fn -> RealizedGains.report() end) == 8

    before_newest = queries(fn -> RealizedGains.newest_trades(5) end)
    before_report = queries(fn -> RealizedGains.report() end)

    for n <- 1..6, do: sold_security!(world, n)

    after_newest = queries(fn -> RealizedGains.newest_trades(5) end)
    after_report = queries(fn -> RealizedGains.report() end)

    assert after_newest == before_newest
    assert after_report > before_report
    assert after_newest < after_report
  end
end
