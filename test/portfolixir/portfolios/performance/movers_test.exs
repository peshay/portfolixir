defmodule Portfolixir.Portfolios.Performance.MoversTest do
  # Sprint 30 Lane T, T1 (FR-59, idea I32, ADR-0061 §2 to §6): the tops
  # and flops per calendar window, two rankings over one window, derived at
  # every read. Risk tier (money math): every figure below is an exact
  # Decimal derived by hand in the comments, at Decimal's default context
  # (34 significant digits, half-up), and was recomputed independently in
  # Python's `decimal` at the same precision. The price side must agree with
  # `WindowReturn` (sale hindsight's function) and the money side with
  # ADR-0051's contribution read („Beitrag je Position“) to the last digit. The file
  # is long and stays one: each case writes the bookings and closes of its own
  # world out, so that its figures can be followed by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2, store_close!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      deliver_untraded!: 4,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios.Performance.Contribution
  alias Portfolixir.Portfolios.Performance.Movers
  alias Portfolixir.Portfolios.Performance.SaleHindsight
  alias Portfolixir.Portfolios.Performance.WindowReturn

  # The keys metrics_carry_no_verdict_test.exs refuses anywhere in a metric
  # payload; T2 walks the API's answer with it, this file the read's.
  @forbidden ~w(signal recommend rating score action alert verdict advice)

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{currency_code: "EUR", asset_class: "fund"}, attrs)
      )

    security
  end

  defp names(entries), do: Enum.map(entries, & &1.security.name)

  defp read!(view_id, window, opts) do
    assert {:ok, read} = Movers.read(view_id, window, opts)
    read
  end

  defp entry(entries, security), do: Enum.find(entries, &(&1.security.id == security.id))

  defp all_entries(ranking), do: ranking.highest ++ ranking.lowest

  # -- §3: the windows and their start days -------------------------------------

  # User story (FR-59, ADR-0061 §3):
  # As the operator glancing at what moved this week, month, quarter or year,
  # I want each window to start from the close that stands for the day before
  # it,
  # so that "this week" means since last week's close, on every weekday.
  #
  # Acceptance criteria:
  # - week: the day before this ISO week's Monday, on a Monday and a Sunday
  #   too; month: the last day of the previous month; quarter: the last day
  #   of the previous calendar quarter; ytd: 31 December of the previous
  #   year; 1y: one year back, 29 February mapping to 28 February; day: no
  #   single start day.
  # - Every window ends on the as-of day; an unknown window is refused.
  test "each window's start day" do
    for {window, as_of, start_on} <- [
          # A Monday's week starts from the Sunday before it, so from Friday's
          # close for a share; the Sunday of the same week from that Sunday.
          {"week", ~D[2026-11-16], ~D[2026-11-15]},
          {"week", ~D[2026-11-18], ~D[2026-11-15]},
          {"week", ~D[2026-11-21], ~D[2026-11-15]},
          {"week", ~D[2026-11-22], ~D[2026-11-15]},
          # New Year's Day 2026 is a Thursday: its week starts in December.
          {"week", ~D[2026-01-01], ~D[2025-12-28]},
          # A month's first day starts from the previous month's last, the leap
          # day included.
          {"month", ~D[2026-11-01], ~D[2026-10-31]},
          {"month", ~D[2026-03-01], ~D[2026-02-28]},
          {"month", ~D[2024-03-01], ~D[2024-02-29]},
          {"month", ~D[2024-03-15], ~D[2024-02-29]},
          {"month", ~D[2024-02-29], ~D[2024-01-31]},
          # A quarter's first day starts from the previous quarter's last.
          {"quarter", ~D[2026-04-01], ~D[2026-03-31]},
          {"quarter", ~D[2024-05-15], ~D[2024-03-31]},
          {"quarter", ~D[2026-11-19], ~D[2026-09-30]},
          {"quarter", ~D[2024-02-29], ~D[2023-12-31]},
          # On 1 January the quarter, the month and the year to date all start
          # from 31 December.
          {"quarter", ~D[2026-01-01], ~D[2025-12-31]},
          {"month", ~D[2026-01-01], ~D[2025-12-31]},
          {"ytd", ~D[2026-01-01], ~D[2025-12-31]},
          {"ytd", ~D[2026-11-19], ~D[2025-12-31]},
          {"ytd", ~D[2024-02-29], ~D[2023-12-31]},
          # 29 February maps to 28 February a year back, and nothing maps to it.
          {"1y", ~D[2028-02-29], ~D[2027-02-28]},
          {"1y", ~D[2024-02-29], ~D[2023-02-28]},
          {"1y", ~D[2025-02-28], ~D[2024-02-28]},
          {"1y", ~D[2025-03-01], ~D[2024-03-01]},
          {"1y", ~D[2026-11-19], ~D[2025-11-19]},
          # "Tag" has no single start day: it is per security (price) and one
          # day D (money).
          {"day", ~D[2026-11-19], nil}
        ] do
      assert {window, as_of, Movers.start_on(window, as_of)} == {window, as_of, start_on}
    end

    assert Movers.windows() == ~w(day week month quarter ytd 1y)
    assert {:error, :invalid_window} = Movers.read(nil, "2y", today: ~D[2026-11-19])
    assert {:error, :invalid_window} = Movers.read(nil, :week, today: ~D[2026-11-19])
  end

  # -- §3 and the Consequences: the price side is WindowReturn's ----------------

  # User story (FR-59, ADR-0061 §3, the plan's D-1 criterion 7):
  # As the agent comparing this week's move with what a sale missed,
  # I want a security's week here to be sale hindsight's window return over
  # the same dates,
  # so that two surfaces never show two figures for one move.
  #
  # Acceptance criteria:
  # - The week's price return is WindowReturn.price_return(security, S, T):
  #   the start close stands for the Sunday before the Monday (Friday's
  #   close), each close converts at its own date's EUR-hub rate, one
  #   division.
  # - Sale hindsight's span over the same two dates (a sale on S, its latest
  #   close on T) answers the same Decimal to the last digit, beside the
  #   price as booked, in USD.
  # - The row names both closes, their dates and their EUR values.
  test "a security's week equals sale hindsight's WindowReturn over the same dates" do
    world =
      base_world(
        name: "Harbor World",
        cash_currency: "USD",
        cash_name: "Harbor Cash",
        depot_name: "Harbor Depot"
      )

    harbor = security!(%{name: "Harbor Freight Inc", currency_code: "USD", ticker_symbol: "HBF"})
    put_rate!("USD", ~D[2026-10-01], "1.17")
    put_rate!("USD", ~D[2026-11-06], "1.1612")
    put_rate!("USD", ~D[2026-11-12], "1.1587")
    deposit!(world, "5000", ~D[2026-10-01], currency: "USD")
    buy!(world, harbor, quantity: "10", price: "110", date: ~D[2026-10-01], currency: "USD")
    put_quotes!(harbor, [{~D[2026-11-06], "120.40"}, {~D[2026-11-12], "126.10"}])
    # Two of ten sold on the week's start day; eight are held at T.
    sell!(world, harbor, quantity: "2", price: "121", date: ~D[2026-11-08], currency: "USD")

    today = ~D[2026-11-12]
    read = read!(nil, "week", today: today)

    assert read.start_on == ~D[2026-11-08]
    assert read.end_on == today
    assert [row] = read.price_return.highest
    assert read.price_return.lowest == []

    # (126.10 x 1.1612) / (120.40 x 1.1587) - 1, one division at 34 digits:
    # 146.42732 / 139.50748 - 1 = 0.049601928154676724144110408990256.
    assert Decimal.to_string(row.return) == "0.049601928154676724144110408990256"
    assert row.start.stands_for == ~D[2026-11-08]
    assert row.start.date == ~D[2026-11-06]
    assert_decimal(row.start.close, "120.40")
    assert row.end.date == ~D[2026-11-12]
    assert_decimal(row.end.close, "126.10")

    assert {:ok, direct} = WindowReturn.price_return(harbor, ~D[2026-11-08], today)
    assert Decimal.to_string(row.return) == Decimal.to_string(direct.return)
    assert row.start == direct.start and row.end == direct.end

    %{rows: [sale]} = SaleHindsight.report(today: today)
    assert_decimal(sale.price, "121")
    assert sale.currency_code == "USD"
    latest = Enum.find(sale.spans, &(&1.span == "latest"))
    assert latest.end_on == today
    assert Decimal.to_string(latest.security.return) == Decimal.to_string(row.return)
  end

  # -- §3: "Tag" per security on the price side, one day D on the money side -----

  # User story (FR-59, ADR-0061 §3 and §6.3; board 04's weekend state):
  # As the operator looking on a Monday morning before the shares' closes
  # arrive,
  # I want each security's "Tag" to be its last close against the one before,
  # and the money side's day to be the last day any held security closed,
  # so that a share reads Friday against Thursday and a coin its Sunday, and
  # each row says so.
  #
  # Acceptance criteria:
  # - Price, day: per security, its latest close E (on or before T) against
  #   the close before it P, by WindowReturn.price_return(security, P, E);
  #   the row carries P and E.
  # - Money, day: the window [D, D], D the latest day on or before T on which
  #   a close of any security the scope holds is stored, named in the answer.
  # - A weekend's "Tag" reads the same: the share Friday against Thursday.
  # - On a Monday before the Monday closes, the week has moved nothing yet.
  test "day is per security on the price side and the last close day on the money side" do
    world = base_world(name: "Tag World", cash_name: "Tag Cash", depot_name: "Tag Depot")
    view = view_over!([world.depot], [world.cash])
    share = security!(%{name: "Linden Works AG", asset_class: "equity"})
    coin = security!(%{name: "Kestrel Coin", asset_class: "crypto"})

    deposit!(world, "1000", ~D[2026-11-01])
    buy!(world, share, quantity: "10", price: "48", date: ~D[2026-11-02])
    buy!(world, coin, quantity: "2", price: "190", date: ~D[2026-11-02])
    put_quotes!(share, [{~D[2026-11-12], "50"}, {~D[2026-11-13], "52"}])

    put_quotes!(coin, [
      {~D[2026-11-13], "200"},
      {~D[2026-11-14], "210"},
      {~D[2026-11-15], "205"}
    ])

    # Monday 16 November, no Monday close yet.
    monday = read!(view.id, "day", today: ~D[2026-11-16])
    assert monday.start_on == nil
    assert monday.end_on == ~D[2026-11-16]

    # Share: Friday 52 against Thursday 50: 52 / 50 - 1 = 0.04.
    # Coin: Sunday 205 against Saturday 210: 205 / 210 - 1 = -1/42.
    assert [%{} = top] = monday.price_return.highest
    assert [%{} = bottom] = monday.price_return.lowest
    assert top.security.id == share.id
    assert_decimal(top.return, "0.04")
    assert {top.start.date, top.end.date} == {~D[2026-11-12], ~D[2026-11-13]}
    assert bottom.security.id == coin.id
    assert Decimal.to_string(bottom.return) == "-0.0238095238095238095238095238095238"
    assert {bottom.start.date, bottom.end.date} == {~D[2026-11-14], ~D[2026-11-15]}

    {:ok, direct} = WindowReturn.price_return(coin, ~D[2026-11-14], ~D[2026-11-15])
    assert bottom.return == direct.return

    # Money: D is Sunday, the coin's last close; only the coin moved.
    # Share 10 x 52 -> 10 x 52 = 0, a contribution of exactly 0, so it stands
    # in neither half and is counted (board 04 ②); coin 2 x 210 -> 2 x 205 =
    # -10, the one answered entry, so the highest half.
    money = monday.contribution
    assert {money.from, money.to} == {~D[2026-11-15], ~D[2026-11-15]}
    assert [%{contribution: coin_day} = coin_row] = money.highest
    assert money.lowest == []
    assert money.unanswered == %{no_valuation: 0, zero_contribution: 1}
    refute money.computation_basis.gaps =~ "there is no day D"
    assert coin_row.security.id == coin.id
    assert_decimal(coin_day, "-10")

    {:ok, wealth} =
      Contribution.for_view(view.id,
        period: {:range, ~D[2026-11-15], ~D[2026-11-15]},
        base_currency: "EUR",
        today: ~D[2026-11-16]
      )

    assert Enum.find(wealth.positions, &(&1.security_id == coin.id)).contribution == coin_day

    # The weekend's "Tag" is the same answer on the Sunday: Friday against
    # Thursday for the share, Sunday against Saturday for the coin.
    sunday = read!(view.id, "day", today: ~D[2026-11-15])
    assert names(sunday.price_return.highest) == ["Linden Works AG"]
    assert names(sunday.price_return.lowest) == ["Kestrel Coin"]
    assert {sunday.contribution.from, sunday.contribution.to} == {~D[2026-11-15], ~D[2026-11-15]}

    # On the Saturday the coin rose: 210 / 200 - 1 = 0.05 above the share's
    # 0.04; its day's money 2 x (210 - 200) = 20.
    saturday = read!(view.id, "day", today: ~D[2026-11-14])
    assert [coin_top] = saturday.price_return.highest
    assert coin_top.security.id == coin.id
    assert_decimal(coin_top.return, "0.05")

    assert {saturday.contribution.from, saturday.contribution.to} ==
             {~D[2026-11-14], ~D[2026-11-14]}

    assert_decimal(hd(saturday.contribution.highest).contribution, "20")

    # The Monday's week starts from Sunday: the share's start and end closes
    # are both Friday's, the coin's both Sunday's; neither moved. Equal
    # figures order by name: Kestrel before Linden.
    week = read!(view.id, "week", today: ~D[2026-11-16])
    assert week.start_on == ~D[2026-11-15]
    assert names(week.price_return.highest) == ["Kestrel Coin"]
    assert names(week.price_return.lowest) == ["Linden Works AG"]
    for row <- all_entries(week.price_return), do: assert_decimal(row.return, "0")
    linden = entry(all_entries(week.price_return), share)
    assert {linden.start.date, linden.end.date} == {~D[2026-11-13], ~D[2026-11-13]}
    assert {week.contribution.from, week.contribution.to} == {~D[2026-11-16], ~D[2026-11-16]}
  end

  # -- §2, §6.4, §6.6, §6.7: the universes, a split, a trade inside the window ---

  # User story (FR-59, ADR-0061 §2, §6.4, §6.6, §6.7):
  # As the operator reading this week's tops and flops,
  # I want the price ranking over what I hold today and the money ranking
  # over every position the week touched,
  # so that a split is not a crash, a position bought and sold inside the
  # week shows what it made, and both agree with „Beitrag je Position“.
  #
  # Acceptance criteria:
  # - A split inside the window reads in the current display basis: 200
  #   before a 2:1 split and 102 after is +2 %, not -49 %.
  # - A security bought and sold inside the window is not ranked by price; it
  #   is ranked by contribution, held_at_end false.
  # - A security bought inside the window and held at its end is ranked by
  #   its price return over the whole window; the purchase moves only its
  #   contribution.
  # - A position held over the whole window without flows reads the same
  #   sign in both rankings.
  # - Each contribution equals „Beitrag je Position“ (ADR-0051's view read) for the
  #   custom window S + 1 to T, every term of the row.
  # - Nothing outside the view is ranked.
  # - A security flagged as a benchmark is ranked like any other held one.
  test "a split, a round trip and the scope: both rankings, the contribution read's figures" do
    world = base_world(name: "Week World", cash_name: "Week Cash", depot_name: "Week Depot")
    outside = add_depot(world.portfolio, cash_name: "Outside Cash", depot_name: "Outside Depot")
    view = view_over!([world.depot], [world.cash])

    alder = security!(%{name: "Alder Split SE", asset_class: "equity"})
    birch = security!(%{name: "Birch Trade NV", asset_class: "equity"})
    cedar = security!(%{name: "Cedar Hold PLC", asset_class: "equity"})
    dune = security!(%{name: "Dune Late AG", asset_class: "equity"})
    yonder = security!(%{name: "Yonder Fund"})
    {:ok, _cedar} = Catalog.update_security(Actor.owner_ui(), cedar, %{is_benchmark: true})

    deposit!(world, "2000", ~D[2026-11-01])
    buy!(world, alder, quantity: "5", price: "200", date: ~D[2026-11-02])
    buy!(world, cedar, quantity: "4", price: "25", date: ~D[2026-11-02])

    put_quotes!(alder, [{~D[2026-11-06], "200"}, {~D[2026-11-10], "101"}, {~D[2026-11-12], "102"}])

    put_quotes!(cedar, [{~D[2026-11-06], "25"}, {~D[2026-11-12], "24"}])
    put_quotes!(birch, [{~D[2026-11-06], "39"}, {~D[2026-11-10], "42"}, {~D[2026-11-12], "45"}])

    split!(alder, ~D[2026-11-10], {2, 1})

    # Bought and sold inside the week: 3 at 40 with 1.50 fees, 3 at 44.
    buy!(world, birch, quantity: "3", price: "40", fees: "1.50", date: ~D[2026-11-09])
    sell!(world, birch, quantity: "3", price: "44", date: ~D[2026-11-11])

    # Bought inside the week and held: 2 at 52 on the Tuesday.
    put_quotes!(dune, [{~D[2026-11-06], "50"}, {~D[2026-11-12], "55"}])
    buy!(world, dune, quantity: "2", price: "52", date: ~D[2026-11-10])

    # Outside the view, held and moving: in neither ranking.
    outside_world = %{portfolio: world.portfolio, depot: outside.depot, cash: outside.cash}
    deposit!(outside_world, "500", ~D[2026-11-01])
    buy!(outside_world, yonder, quantity: "1", price: "100", date: ~D[2026-11-02])
    put_quotes!(yonder, [{~D[2026-11-06], "100"}, {~D[2026-11-12], "150"}])

    today = ~D[2026-11-12]
    read = read!(view.id, "week", today: today)
    assert read.view_id == view.id

    # Price: Dune 50 -> 55 is 0.1 over the whole week, bought on Tuesday or
    # not; Alder 200 / 2 = 100 -> 102 is 0.02; Cedar 25 -> 24 is -0.04.
    # Birch is not held at T; Yonder is outside the view.
    price = read.price_return
    assert names(price.highest) == ["Dune Late AG", "Alder Split SE"]
    assert names(price.lowest) == ["Cedar Hold PLC"]
    assert price.answered == 3
    assert_decimal(hd(price.highest).return, "0.1")
    alder_price = entry(price.highest, alder)
    assert_decimal(alder_price.return, "0.02")
    assert_decimal(alder_price.start.stored_close, "200")
    assert_decimal(alder_price.start.close, "100")
    assert_decimal(hd(price.lowest).return, "-0.04")

    # Money over 9 to 12 November: Alder 10 x 102 - 5 x 200 = 20; Birch
    # 0 - 0 - (120 - 132) - 1.50 = 10.50; Dune 2 x 55 - 0 - 104 = 6; Cedar
    # 4 x 24 - 4 x 25 = -4.
    money = read.contribution
    assert {money.from, money.to} == {~D[2026-11-09], today}
    assert names(money.highest) == ["Alder Split SE", "Birch Trade NV"]
    assert names(money.lowest) == ["Cedar Hold PLC", "Dune Late AG"]
    assert money.answered == 4
    assert_decimal(entry(money.lowest, dune).contribution, "6")
    assert_decimal(entry(money.lowest, dune).net_flows, "104")

    alder_money = entry(money.highest, alder)
    birch_money = entry(money.highest, birch)
    cedar_money = entry(money.lowest, cedar)
    assert_decimal(alder_money.contribution, "20")
    assert_decimal(birch_money.contribution, "10.50")
    assert_decimal(birch_money.costs, "1.50")
    assert birch_money.held_at_end == false
    assert alder_money.held_at_end == true
    assert_decimal(cedar_money.contribution, "-4")

    # §6.7: a position held over the whole window without flows reads one
    # sign in both rankings.
    for {security, money_row} <- [{alder, alder_money}, {cedar, cedar_money}] do
      price_row = entry(all_entries(price), security)
      assert Decimal.compare(price_row.return, 0) == Decimal.compare(money_row.contribution, 0)
    end

    # „Beitrag je Position“ for the same own period, the read the
    # section makes, term for term.
    {:ok, wealth} =
      Contribution.for_view(view.id,
        period: {:range, ~D[2026-11-09], today},
        base_currency: "EUR",
        today: today
      )

    for row <- all_entries(money) do
      table = Enum.find(wealth.positions, &(&1.security_id == row.security.id))

      for key <- [:contribution, :start_value, :end_value, :net_flows, :income, :costs] do
        assert Decimal.to_string(Map.fetch!(row, key)) ==
                 Decimal.to_string(Map.fetch!(table, key)),
               "#{row.security.name} #{key}"
      end

      assert {row.held_at_start, row.held_at_end, row.unvalued_days} ==
               {table.held_at_start, table.held_at_end, table.unvalued_days}
    end

    assert length(wealth.positions) == 4

    # Everything: Yonder joins both rankings, 100 -> 150 and 1 x 50.
    everything = read!(nil, "week", today: today)
    assert everything.view_id == nil
    assert names(everything.price_return.highest) == ["Yonder Fund", "Dune Late AG"]
    assert names(everything.price_return.lowest) == ["Cedar Hold PLC", "Alder Split SE"]

    assert names(everything.contribution.highest) ==
             ["Yonder Fund", "Alder Split SE", "Birch Trade NV"]

    assert names(everything.contribution.lowest) == ["Cedar Hold PLC", "Dune Late AG"]
  end

  # User story (FR-59, ADR-0061 §3 and §6 item 7, as corrected in Sprint 30's
  # closing act, money lens, finding 2):
  # As the operator holding a dollar, a pence and a euro fund,
  # I want each week's return and contribution in EUR to the last digit, and
  # the basis to say at which day's rate each side converts,
  # so that a rise in the fund's currency that is a loss in mine reads as both.
  #
  # Acceptance criteria:
  # - The price side converts each close at the close's own date's rate, the
  #   money side values each day at that day's rate. The two sides read one
  #   sign for a position held over the whole window without flows only when
  #   each close is dated on the day it stands for, or no rate is stored after
  #   it up to that day.
  #
  # Every figure was recomputed in Python's `decimal` at 34 digits, half-up, by
  # a script of the money lens's own, never copied from the read.
  test "USD, GBX and EUR over a week: each side at its own day's rate" do
    world = base_world(name: "FX World", cash_name: "FX Cash", depot_name: "FX Depot")
    view = view_over!([world.depot], [world.cash])

    for {currency, date, rate} <- [
          {"USD", ~D[2026-10-01], "1.05"},
          {"USD", ~D[2026-11-06], "1.07"},
          {"USD", ~D[2026-11-12], "1.13"},
          {"GBP", ~D[2026-10-01], "0.84"},
          {"GBP", ~D[2026-11-06], "0.85"},
          {"GBP", ~D[2026-11-12], "0.86"}
        ],
        do: put_rate!(currency, date, rate)

    # The last fund's latest close is Monday's: its return converts it at
    # Monday's rate (still 1.07), (100.5 x 1.07) / (100 x 1.07) - 1, its value
    # on Thursday at Thursday's, 100.5 / 1.13 - 100 / 1.07.
    for {name, currency, quantity, {first, close_on, last}} <- [
          {"Uniform USD", "USD", "3", {"123", ~D[2026-11-12], "135.3"}},
          {"Golf GBX", "GBX", "7", {"5000", ~D[2026-11-12], "5210"}},
          {"Echo EUR", "EUR", "2", {"50", ~D[2026-11-12], "49"}},
          {"Sign USD", "USD", "1", {"100", ~D[2026-11-09], "100.5"}}
        ] do
      security = security!(%{name: name, currency_code: currency})
      deliver_untraded!(world, security, quantity, date: ~D[2026-10-01])
      put_quotes!(security, [{~D[2026-11-06], first}, {close_on, last}])
    end

    read = read!(view.id, "week", today: ~D[2026-11-12])

    assert Enum.map(read.price_return.highest, &{&1.security.name, digits(&1.return)}) == [
             {"Uniform USD", "0.041592920353982300884955752212389"},
             {"Golf GBX", "0.02988372093023255813953488372093"}
           ]

    assert Enum.map(read.price_return.lowest, &{&1.security.name, digits(&1.return)}) == [
             {"Echo EUR", "-0.02"},
             {"Sign USD", "0.005"}
           ]

    money = &{&1.security.name, digits(&1.contribution)}

    assert Enum.map(read.contribution.highest, money) == [
             {"Uniform USD", "14.3437267388967000248118435199735"},
             {"Golf GBX", "12.3050615595075239398084815321475"}
           ]

    assert Enum.map(read.contribution.lowest, money) == [
             {"Sign USD", "-4.51989082788851211645025225374245"},
             {"Echo EUR", "-2"}
           ]

    [uniform, golf] = read.contribution.highest
    [sign, _echo] = read.contribution.lowest
    assert digits(uniform.start_value) == "344.8598130841121495327102803738318"
    assert digits(golf.end_value) == "424.0697674418604651162790697674417"
    assert {sign.held_at_start, sign.held_at_end, digits(sign.net_flows)} == {true, true, "0"}

    assert read.contribution.computation_basis.figure =~
             "each day's value converts at that day's stored EUR-hub rate"
  end

  # -- §4: the halves, never sharing a name ---------------------------------------

  # Eleven funds of one unit each, bought at 100 and closing 100 on the
  # Friday before the week; each closes at 100 + x on T, a price return of
  # x / 100 and a contribution of x. Three of them fall by the same 3.
  @moves [7, -3, 12, 0, -3, 5, 1, -3, 9, -12, 3]

  defp halves_world(moves) do
    world = base_world(name: "Halves World", cash_name: "Halves Cash", depot_name: "Halves Depot")
    view = view_over!([world.depot], [world.cash])
    deposit!(world, "5000", ~D[2026-11-01])

    for {move, index} <- Enum.with_index(moves) do
      fund = security!(%{name: "Fund #{<<?A + index>>}"})
      buy!(world, fund, quantity: "1", price: "100", date: ~D[2026-11-02])

      put_quotes!(fund, [{~D[2026-11-06], "100"}, {~D[2026-11-12], Integer.to_string(100 + move)}])
    end

    view
  end

  defp figures(entries, key), do: Enum.map(entries, &digits(Map.fetch!(&1, key)))

  # User story (FR-59, ADR-0061 §4 and §6.2; board 04's states):
  # As the operator reading the highest and the lowest of a window,
  # I want the two halves cut from one sorted list,
  # so that a name never stands in both, a short list reads as halves, and a
  # single holding reads as one highest and no lowest.
  #
  # Acceptance criteria:
  # - With n answered entries and a limit k, highest takes min(k, ceil(n/2))
  #   of the largest, descending, and lowest min(k, floor(n/2)) of the rest,
  #   ascending, also where some are equal: n = 11 and k = 5 read 5 and 5;
  #   k = 50 reads 6 and 5; n = 10 reads 5 and 5; n = 0 reads none. n = 1, one
  #   highest and no lowest, is read below, where only one security has a
  #   figure.
  # - The money side's fund that ends where it started contributes exactly
  #   0 and is counted, not ranked (board 04 ②), so there n is 10, where the
  #   price side ranks its return of 0.
  # - The limit is 1 to 50, default 5; below half the count each half is as
  #   long as the limit, and those between stand in neither.
  test "the halves never share a name: n = 11, 10 and 0" do
    view = halves_world(@moves)
    today = ~D[2026-11-12]

    read = read!(view.id, "week", today: today)
    assert read.limit == 5
    price = read.price_return
    assert price.answered == 11
    assert figures(price.highest, :return) == ~w(0.12 0.09 0.07 0.05 0.03)
    assert figures(price.lowest, :return) == ~w(-0.12 -0.03 -0.03 -0.03 0)
    money = read.contribution
    assert money.answered == 10
    assert money.unanswered == %{no_valuation: 0, zero_contribution: 1}
    assert figures(money.highest, :contribution) == ~w(12 9 7 5 3)
    assert figures(money.lowest, :contribution) == ~w(-12 -3 -3 -3 1)

    wide = read!(view.id, "week", today: today, limit: 50)
    assert figures(wide.price_return.highest, :return) == ~w(0.12 0.09 0.07 0.05 0.03 0.01)
    assert figures(wide.price_return.lowest, :return) == ~w(-0.12 -0.03 -0.03 -0.03 0)
    assert figures(wide.contribution.highest, :contribution) == ~w(12 9 7 5 3)
    assert figures(wide.contribution.lowest, :contribution) == ~w(-12 -3 -3 -3 1)

    for {ranking, n} <- [{wide.price_return, 11}, {wide.contribution, 10}] do
      ids = Enum.map(all_entries(ranking), & &1.security.id)
      assert length(ids) == n and length(Enum.uniq(ids)) == n
    end

    # Under half the count, each half is the front of the one above.
    for limit <- [1, 3] do
      narrow = read!(view.id, "week", today: today, limit: limit)
      assert {limit, narrow.price_return.highest} == {limit, Enum.take(price.highest, limit)}
      assert {limit, narrow.price_return.lowest} == {limit, Enum.take(price.lowest, limit)}
      assert {limit, narrow.contribution.highest} == {limit, Enum.take(money.highest, limit)}
      assert {limit, narrow.contribution.lowest} == {limit, Enum.take(money.lowest, limit)}
    end

    # An empty view: n = 0 on both sides, never a list of zeros.
    empty = read!(view_over!([], []).id, "week", today: today)
    assert empty.price_return.answered == 0
    assert {empty.price_return.highest, empty.price_return.lowest} == {[], []}
    assert {empty.contribution.highest, empty.contribution.lowest} == {[], []}
    assert empty.contribution.answered == 0

    assert {:error, :invalid_limit} = Movers.read(view.id, "week", today: today, limit: 0)
    assert {:error, :invalid_limit} = Movers.read(view.id, "week", today: today, limit: 51)
    assert {:error, :invalid_limit} = Movers.read(view.id, "week", today: today, limit: "5")
    assert {:error, :view_not_found} = Movers.read(9_999_999, "week", today: today)
  end

  # -- §4: ties by ADR-0058 G1's full order ------------------------------------------

  # User story (FR-59, ADR-0061 §4 and §6.1):
  # As the agent reading the same ranking twice,
  # I want equal figures ordered by the name case-folded, the ISIN, the
  # ticker, the WKN and the currency, never by an id or the order rows were
  # stored in,
  # so that a rank never depends on how the database answered.
  #
  # Acceptance criteria:
  # - Every key of ADR-0058 G1 decides a tie where the keys before it are
  #   equal; a missing value sorts after a present one.
  # - The highest half takes the first of that order, the lowest half the
  #   rest in the same order, on both rankings.
  # - The name is folded beyond ASCII, and by code point: "Ä" and "ä" are one
  #   letter, after "z". A figure equal in value ties, however it is written.
  #
  # Every fund but the two umlauts closes 100 then 101: a return of 0.01 and a
  # contribution of 1 each, equal and not 0, since a contribution of exactly 0
  # is in neither half (board 04 ②). The dollar's hub rate is 1, so its 1
  # dollar is 1 EUR too.
  test "ties follow the full order on every key" do
    world = base_world(name: "Tie World", cash_name: "Tie Cash", depot_name: "Tie Depot")
    view = view_over!([world.depot], [world.cash])
    put_rate!("USD", ~D[2026-11-01], "1")

    # Created out of order, so neither creation nor id order is the answer.
    specs = [
      {"usd", %{name: "Same Fund", currency_code: "USD"}},
      {"wkn", %{name: "Same Fund", wkn: "A0SAM1"}},
      {"ticker-b-wkn2", %{name: "Same Fund", ticker_symbol: "BBB", wkn: "A0SAM2"}},
      {"isin2", %{name: "same fund", isin: "XS0MOVERS045"}},
      {"ticker-a", %{name: "SAME FUND", ticker_symbol: "AAA"}},
      {"ticker-b-nowkn", %{name: "Same Fund", ticker_symbol: "BBB"}},
      {"eur", %{name: "Same Fund"}},
      {"ash", %{name: "Ash Fund"}},
      {"isin1", %{name: "Same Fund", isin: "XS0MOVERS037"}},
      {"ticker-b-wkn1", %{name: "Same Fund", ticker_symbol: "BBB", wkn: "A0SAM0"}},
      # Equal on every key: the one created first stands first.
      {"twin-first", %{name: "Zeta Twin"}},
      {"twin-second", %{name: "Zeta Twin"}},
      {"umlaut-isin2", %{name: "ÄPFEL FONDS", isin: "XS0MOVERS029"}},
      {"umlaut-isin1", %{name: "äpfel fonds", isin: "XS0MOVERS011"}}
    ]

    securities =
      Map.new(specs, fn {key, attrs} ->
        # Two units from 50 to 50.5: the same 0.01 and the same 1, by other
        # numbers.
        {quantity, first, last} =
          if key =~ "umlaut", do: {"2", "50", "50.5"}, else: {"1", "100", "101"}

        security = security!(attrs)
        deliver_untraded!(world, security, quantity, date: ~D[2026-11-02])
        put_quotes!(security, [{~D[2026-11-06], first}, {~D[2026-11-12], last}])
        {key, security.id}
      end)

    expected =
      Enum.map(
        ~w(ash isin1 isin2 ticker-a ticker-b-wkn1 ticker-b-wkn2 ticker-b-nowkn wkn eur usd) ++
          ~w(twin-first twin-second umlaut-isin1 umlaut-isin2),
        &Map.fetch!(securities, &1)
      )

    read = read!(view.id, "week", today: ~D[2026-11-12], limit: 50)

    for ranking <- [read.price_return, read.contribution] do
      assert ranking.answered == 14
      assert Enum.map(ranking.highest, & &1.security.id) == Enum.take(expected, 7)
      assert Enum.map(ranking.lowest, & &1.security.id) == Enum.drop(expected, 7)
    end

    for row <- all_entries(read.price_return), do: assert_decimal(row.return, "0.01")
    for row <- all_entries(read.contribution), do: assert_decimal(row.contribution, "1")
  end

  # User story (the Overview's polish list #1358; Sprint 31 D3; ADR-0061 §4):
  # As the operator reading two securities equal on every key — the
  # figure, the name, the ISIN, the ticker, the WKN and the currency —
  # I want them in one half,
  # so that one name never stands in both „Höchste“ and „Niedrigste“.
  #
  # Acceptance criteria:
  # - n = 2 twins: both in the highest half, none in the lowest, the one
  #   created first before the other, whichever has the lower id.
  # - n = 4 with twins across the cut (5, 3, 3, 1): the cut moves past the
  #   twins while the half stays within the limit, so highest reads 5, 3, 3
  #   and lowest 1.
  # - With a limit the moved cut would pass, the twins leave the half
  #   instead: limit 1 and n = 2 twins read no highest and no lowest, each
  #   still answered.
  test "twins stand in one half, never one in each" do
    today = ~D[2026-11-12]
    world = base_world(name: "Twin World", cash_name: "Twin Cash", depot_name: "Twin Depot")
    view = view_over!([world.depot], [world.cash])

    twin = fn close ->
      security = security!(%{name: "Zeta Twin"})
      deliver_untraded!(world, security, "1", date: ~D[2026-11-02])
      put_quotes!(security, [{~D[2026-11-06], "100"}, {~D[2026-11-12], close}])
      security
    end

    [a, b] = [twin.("103"), twin.("103")]
    earlier = ~N[2026-11-02 08:00:00]
    later = ~N[2026-11-02 08:01:00]

    for {created, order} <- [
          {{earlier, earlier}, [a.id, b.id]},
          {{earlier, later}, [a.id, b.id]},
          {{later, earlier}, [b.id, a.id]}
        ] do
      overwrite!(a, inserted_at: elem(created, 0))
      overwrite!(b, inserted_at: elem(created, 1))
      read = read!(view.id, "week", today: today)

      for ranking <- [read.price_return, read.contribution] do
        assert ranking.answered == 2
        assert {created, Enum.map(ranking.highest, & &1.security.id)} == {created, order}
        assert ranking.lowest == []
      end
    end

    narrow = read!(view.id, "week", today: today, limit: 1)

    for ranking <- [narrow.price_return, narrow.contribution] do
      assert {ranking.answered, ranking.highest, ranking.lowest} == {2, [], []}
    end

    for {name, close} <- [{"Alpha Fund", "105"}, {"Omega Fund", "101"}] do
      security = security!(%{name: name})
      deliver_untraded!(world, security, "1", date: ~D[2026-11-02])
      put_quotes!(security, [{~D[2026-11-06], "100"}, {~D[2026-11-12], close}])
    end

    four = read!(view.id, "week", today: today)
    assert figures(four.price_return.highest, :return) == ~w(0.05 0.03 0.03)
    assert names(four.price_return.highest) == ["Alpha Fund", "Zeta Twin", "Zeta Twin"]
    assert names(four.price_return.lowest) == ["Omega Fund"]
    assert names(four.contribution.lowest) == ["Omega Fund"]
  end

  # User story (the Overview's polish list #1358, decided: bound P by the
  # same 7 days; ADR-0061's amendments of 2026-11-19 and 2026-11-21):
  # As the operator reading „Tag“,
  # I want a row's latest close, the close before it and the money side's day
  # each no older than 7 days, and no day read from a stored close of 0,
  # so that a share quoted again after months does not read its months as
  # one day's move.
  #
  # Acceptance criteria:
  # - E, the latest close, is at most 7 calendar days before the as-of day T,
  #   else no_close_at_end; P, the close before E, at most 7 before E, else
  #   one_close_only.
  # - The money side's day D is the latest close's day, at most 7 days before
  #   T; without one there is no window, and the basis says so.
  # - A close of 0 is no close: E, P and D skip it.
  test "„Tag“ stands on closes of the last 7 days, never on a close of 0" do
    # T is 12 November; one unit is held. `price` is P, E and the return, or
    # why there is none; `day` is D, `earned` the contributions ranked.
    for row <- [
          %{
            name: "P 7 days before E",
            closes: [{~D[2026-11-05], "10"}, {~D[2026-11-12], "11"}],
            price: {~D[2026-11-05], ~D[2026-11-12], "0.1"},
            day: ~D[2026-11-12],
            earned: ["1"]
          },
          %{
            name: "P 8 days before E",
            closes: [{~D[2026-11-04], "10"}, {~D[2026-11-12], "11"}],
            price: :one_close_only,
            day: ~D[2026-11-12],
            earned: ["1"]
          },
          %{
            name: "E 7 days before T",
            closes: [{~D[2026-11-04], "10"}, {~D[2026-11-05], "12"}],
            price: {~D[2026-11-04], ~D[2026-11-05], "0.2"},
            day: ~D[2026-11-05],
            earned: ["2"]
          },
          %{
            name: "E 8 days before T",
            closes: [{~D[2026-11-03], "10"}, {~D[2026-11-04], "12"}],
            price: :no_close_at_end,
            day: nil,
            earned: []
          },
          %{
            name: "a 0 between P and E",
            closes: [{~D[2026-11-10], "10"}, {~D[2026-11-11], "0"}, {~D[2026-11-12], "11"}],
            price: {~D[2026-11-10], ~D[2026-11-12], "0.1"},
            day: ~D[2026-11-12],
            earned: ["1"]
          },
          %{
            name: "a 0 brings no close 8 days before E within reach",
            closes: [{~D[2026-11-04], "10"}, {~D[2026-11-11], "0"}, {~D[2026-11-12], "11"}],
            price: :one_close_only,
            day: ~D[2026-11-12],
            earned: ["1"]
          },
          %{
            name: "a 0 after E",
            closes: [{~D[2026-11-10], "10"}, {~D[2026-11-11], "12"}, {~D[2026-11-12], "0"}],
            price: {~D[2026-11-10], ~D[2026-11-11], "0.2"},
            day: ~D[2026-11-11],
            earned: ["2"]
          }
        ] do
      world = base_world(name: row.name)
      view = view_over!([world.depot], [world.cash])
      security = security!(%{name: row.name})
      deliver_untraded!(world, security, "1", date: ~D[2026-10-01])
      for {date, close} <- row.closes, do: store_close!(security, date, close)

      read = read!(view.id, "day", today: ~D[2026-11-12])

      price =
        case read.price_return do
          %{highest: [top], lowest: []} ->
            {top.start.date, top.end.date, digits(top.return)}

          %{highest: [], lowest: [], unanswered: reasons} ->
            Enum.find_value(reasons, fn {reason, count} -> count == 1 && reason end)
        end

      money = read.contribution
      earned = Enum.map(money.highest, &digits(&1.contribution))

      assert {row.name, price} == {row.name, row.price}
      assert {row.name, money.from, money.to} == {row.name, row.day, row.day}
      assert {row.name, earned, money.lowest} == {row.name, row.earned, []}

      basis = money.computation_basis
      assert {row.name, basis.window.day_on} == {row.name, row.day}
      assert {row.name, basis.gaps =~ "there is no day D"} == {row.name, row.day == nil}
      assert read.price_return.computation_basis.window.rule =~ "at most 7 calendar days before E"
    end
  end

  # -- §4: no answer, never a zero -----------------------------------------------------

  # User story (FR-59, ADR-0061 §4; board 04: unpriced funds):
  # As the operator whose view holds a fund nobody quotes,
  # I want a security without a figure counted under its reason, and a
  # position valued on no day or contributing exactly zero counted apart,
  # so that neither fills the lowest half with a zero it never earned.
  #
  # Acceptance criteria:
  # - Price: no_close_at_start, no_close_at_end and no_fx_rate are counted,
  #   and for day also one_close_only; include_unanswered lists them in the
  #   tie order with the reason.
  # - Price: a single answer is one highest and no lowest.
  # - Money: a position valued on no day of the window is counted
  #   no_valuation, not ranked, also one sold on the window's first day, whose
  #   proceeds would otherwise read as a contribution.
  # - Money: a position with some unvalued days stays ranked, a gain made of
  #   days at zero marked by its unvalued_days and its reason (the Overview's
  #   polish list #1358, decided: the mark is the answer, not a removal).
  # - Money: a position whose contribution is exactly 0, one held or one
  #   bought and sold at one price, stands in neither half and is counted
  #   zero_contribution (board 04 ②; ADR-0061's amendment of 2026-11-19,
  #   third precision; Sprint 30 closing act, design critic, finding 4).
  test "the unanswered are counted by reason, never ranked as a zero" do
    world = base_world(name: "Gap World", cash_name: "Gap Cash", depot_name: "Gap Depot")
    view = view_over!([world.depot], [world.cash])

    steady = security!(%{name: "Steady Fund"})
    fresh = security!(%{name: "Fresh Listing"})
    single = security!(%{name: "Single Print"})
    stale = security!(%{name: "Stale Quote"})
    franc = security!(%{name: "Franc Fund", currency_code: "CHF"})
    unquoted = security!(%{name: "Unquoted Trust"})
    gone = security!(%{name: "Gone Fund"})
    trip = security!(%{name: "Round Trip"})

    for security <- [steady, fresh, single, stale, franc, unquoted, gone],
        do: deliver_untraded!(world, security, "1", date: ~D[2026-11-02])

    sell!(world, gone, quantity: "1", price: "25", date: ~D[2026-11-09])
    buy!(world, trip, quantity: "2", price: "7", date: ~D[2026-11-09])
    sell!(world, trip, quantity: "2", price: "7", date: ~D[2026-11-10])

    put_quotes!(steady, [{~D[2026-11-06], "10"}, {~D[2026-11-12], "11"}])
    put_quotes!(fresh, [{~D[2026-11-10], "20"}, {~D[2026-11-12], "21"}])
    put_quotes!(single, [{~D[2026-11-12], "5"}])
    put_quotes!(stale, [{~D[2026-11-03], "8"}])
    put_quotes!(franc, [{~D[2026-11-06], "30"}, {~D[2026-11-12], "33"}])

    today = ~D[2026-11-12]
    week = read!(view.id, "week", today: today, include_unanswered: true)

    # Only Steady has both closes in EUR: 11 / 10 - 1 = 0.1. Gone and the round
    # trip are not held at the week's end, so the price side does not ask for
    # them.
    price = week.price_return
    assert price.answered == 1
    assert names(price.highest) == ["Steady Fund"]
    assert price.lowest == []
    assert_decimal(hd(price.highest).return, "0.1")

    assert price.unanswered == %{no_close_at_start: 3, no_close_at_end: 1, no_fx_rate: 1}

    assert Enum.map(price.unanswered_entries, &{&1.security.name, &1.reason}) == [
             {"Franc Fund", "no_fx_rate"},
             {"Fresh Listing", "no_close_at_start"},
             {"Single Print", "no_close_at_start"},
             {"Stale Quote", "no_close_at_end"},
             {"Unquoted Trust", "no_close_at_start"}
           ]

    # Money over 9 to 12 November: Fresh 0 -> 21 (unvalued on the 8th, the
    # baseline, and the 9th), Single 0 -> 5 (unvalued 8th to 11th), Steady
    # 10 -> 11, Stale 8 -> 8. Franc has no rate path, Unquoted and Gone no
    # price on any day: no_valuation. The baseline counts since ADR-0051's
    # amendment of 2026-11-19 (#1472). Stale's 0 and the round trip's, 14 less
    # 14, are figures no half shows (board 04 ②): counted zero_contribution, so
    # three answered split two over one.
    money = week.contribution
    assert money.answered == 3
    assert names(money.highest) == ["Fresh Listing", "Single Print"]
    assert figures(money.highest, :contribution) == ~w(21 5)
    assert names(money.lowest) == ["Steady Fund"]
    assert figures(money.lowest, :contribution) == ~w(1)

    assert {entry(money.highest, fresh).unvalued_days, entry(money.highest, single).unvalued_days} ==
             {2, 4}

    assert entry(money.highest, fresh).unvalued_reason == :no_price
    assert entry(money.lowest, steady).unvalued_days == 0
    assert money.unanswered == %{no_valuation: 3, zero_contribution: 2}

    assert Enum.map(money.unanswered_entries, &{&1.security.name, &1.reason}) == [
             {"Franc Fund", "no_valuation"},
             {"Gone Fund", "no_valuation"},
             {"Round Trip", "zero_contribution"},
             {"Stale Quote", "zero_contribution"},
             {"Unquoted Trust", "no_valuation"}
           ]

    assert money.computation_basis.gaps =~ "zero_contribution"
    assert money.computation_basis.halves =~ "exactly 0"

    # Day: Steady 11 against 10 (P on the 6th, the close before E), Fresh 21
    # against 20 = 0.05; Stale's last close is older than 7 days, Unquoted has
    # none, Single only one.
    day = read!(view.id, "day", today: today)
    assert day.price_return.answered == 2
    assert names(day.price_return.highest) == ["Steady Fund"]
    assert names(day.price_return.lowest) == ["Fresh Listing"]
    assert hd(day.price_return.highest).start.date == ~D[2026-11-06]
    assert_decimal(hd(day.price_return.lowest).return, "0.05")
    refute Map.has_key?(day.price_return, :unanswered_entries)

    assert day.price_return.unanswered == %{
             no_close_at_start: 0,
             no_close_at_end: 2,
             no_fx_rate: 1,
             one_close_only: 1
           }
  end

  # User story (FR-59, ADR-0061 §4):
  # As the operator whose view holds nothing but funds nobody quotes,
  # I want both rankings empty in every window, with every fund counted,
  # so that an empty list reads as "no figure", never as "nothing held".
  test "a view without a single figure has empty halves in every window" do
    world = base_world(name: "Dark World", cash_name: "Dark Cash", depot_name: "Dark Depot")
    view = view_over!([world.depot], [world.cash])

    for name <- ["Dark A", "Dark B"],
        do: deliver_untraded!(world, security!(%{name: name}), "1", date: ~D[2026-11-02])

    for {window, price_reason, money_listed} <- [
          # Without a close there is no day D, so the money side asks nobody.
          {"day", "no_close_at_end", []},
          {"week", "no_close_at_start", ["Dark A", "Dark B"]},
          {"month", "no_close_at_start", ["Dark A", "Dark B"]},
          {"quarter", "no_close_at_start", ["Dark A", "Dark B"]},
          {"ytd", "no_close_at_start", ["Dark A", "Dark B"]},
          {"1y", "no_close_at_start", ["Dark A", "Dark B"]}
        ] do
      read = read!(view.id, window, today: ~D[2026-11-12], include_unanswered: true)

      for ranking <- [read.price_return, read.contribution],
          do:
            assert(
              {window, ranking.highest, ranking.lowest, ranking.answered} == {window, [], [], 0}
            )

      listed = fn ranking ->
        Enum.map(ranking.unanswered_entries, &{&1.security.name, &1.reason})
      end

      assert {window, listed.(read.price_return)} ==
               {window, [{"Dark A", price_reason}, {"Dark B", price_reason}]}

      assert {window, listed.(read.contribution)} ==
               {window, Enum.map(money_listed, &{&1, "no_valuation"})}
    end
  end

  # -- 29 February, the year and the month ---------------------------------------------

  # User story (FR-59, ADR-0061 §3):
  # As the operator reading a window on a leap day,
  # I want both rankings to start from that window's own start day,
  # so that the year's figure is never the quarter's.
  #
  # Acceptance criteria:
  # - Read on 29 February 2024, each calendar window's price return starts from
  #   the close that stands for its start day, a Friday's for a Sunday, and
  #   its contribution from the day after; each figure exact.
  test "each window's two rankings start from its start day, read on 29 February" do
    world = base_world(name: "Leap World", cash_name: "Leap Cash", depot_name: "Leap Depot")
    view = view_over!([world.depot], [world.cash])
    leap = security!(%{name: "Leap Fund"})
    deposit!(world, "500", ~D[2023-01-10])
    buy!(world, leap, quantity: "2", price: "75", date: ~D[2023-01-10])

    put_quotes!(leap, [
      {~D[2023-02-28], "80"},
      {~D[2023-12-29], "88"},
      {~D[2024-01-31], "90"},
      {~D[2024-02-23], "91"},
      {~D[2024-02-29], "92"}
    ])

    # 92 over the start's close, less 1, at 34 digits; two units' difference.
    for {window, start_on, closed_on, return, contribution} <- [
          {"1y", ~D[2023-02-28], ~D[2023-02-28], "0.15", "24"},
          {"ytd", ~D[2023-12-31], ~D[2023-12-29], "0.045454545454545454545454545454545", "8"},
          {"quarter", ~D[2023-12-31], ~D[2023-12-29], "0.045454545454545454545454545454545", "8"},
          {"month", ~D[2024-01-31], ~D[2024-01-31], "0.022222222222222222222222222222222", "4"},
          {"week", ~D[2024-02-25], ~D[2024-02-23], "0.010989010989010989010989010989011", "2"}
        ] do
      read = read!(view.id, window, today: ~D[2024-02-29])
      assert {window, read.start_on} == {window, start_on}

      assert [price] = read.price_return.highest, window
      assert {window, price.start.date, digits(price.return)} == {window, closed_on, return}

      assert {window, read.contribution.from, read.contribution.to} ==
               {window, Date.add(start_on, 1), ~D[2024-02-29]}

      assert [money] = read.contribution.highest, window
      assert {window, digits(money.contribution)} == {window, contribution}
    end
  end

  # User story (FR-59, ADR-0061 §8, derived at every read):
  # As the operator who has held a fund for years,
  # I want a read to ask the database no more often than in the first year,
  # so that the card does not slow down with every day of closes stored.
  test "a longer history costs no further query" do
    today = ~D[2026-11-12]
    world = base_world(name: "Long World", cash_name: "Long Cash", depot_name: "Long Depot")
    view = view_over!([world.depot], [world.cash])
    fund = security!(%{name: "Long Fund"})

    # One unit more from `first` days ago on, and a close a day until `last`.
    hold = fn first, last ->
      deliver_untraded!(world, fund, "1", date: Date.add(today, -first))
      put_quotes!(fund, for(ago <- last..first, do: {Date.add(today, -ago), "#{1000 - ago}"}))
    end

    queries_by_window = fn ->
      for window <- Movers.windows() do
        {read, queries} = capture_queries(fn -> read!(view.id, window, today: today) end)
        assert {window, read.price_return.answered, read.contribution.answered} == {window, 1, 1}
        {window, length(queries)}
      end
    end

    hold.(380, 0)
    first_year = queries_by_window.()
    hold.(500, 381)
    assert queries_by_window.() == first_year
  end

  # -- §5 and §7: the basis in every payload, no verdict -------------------------------

  defp keys(map) when is_map(map) and not is_struct(map),
    do: Enum.flat_map(map, fn {key, value} -> [key | keys(value)] end)

  defp keys(list) when is_list(list), do: Enum.flat_map(list, &keys/1)
  defp keys(_value), do: []

  # User story (FR-59, ADR-0061 §5 and §7; AGENTS.md's metric rule):
  # As the agent checking a ranking by hand,
  # I want each ranking to state its input series, window, scope, universe,
  # close lookup, currency, tie order, split rule and gaps, with no
  # reference, and no key that reads as a verdict,
  # so that I can reproduce it and nothing in it tells me what to do.
  #
  # Acceptance criteria:
  # - Both rankings carry computation_basis with input_series, window,
  #   scope, universe, currency, ties, halves and gaps, and reference null.
  # - The window names its key and the dates its rows stand on, the scope its
  #   view or that there is none; day names its per-row rule and D.
  # - The contribution's figure names its terms and its gaps say that prices
  #   and rates are carried forward; it claims nothing the ranking does not do:
  #   not ADR-0051's table basis, nor its one list, largest first, that sums
  #   to a total.
  # - No key of the payload contains a word the no-verdict invariant
  #   forbids.
  test "each ranking states its basis and carries no verdict key" do
    world = base_world(name: "Basis World", cash_name: "Basis Cash", depot_name: "Basis Depot")
    view = view_over!([world.depot], [world.cash])
    fund = security!(%{name: "Basis Fund"})
    unquoted = security!(%{name: "Basis Unquoted"})
    deposit!(world, "500", ~D[2026-11-01])
    buy!(world, fund, quantity: "1", price: "100", date: ~D[2026-11-02])
    deliver_untraded!(world, unquoted, "1", date: ~D[2026-11-02])
    put_quotes!(fund, [{~D[2026-11-06], "100"}, {~D[2026-11-12], "101"}])

    for {view_id, window} <- [{nil, "week"} | Enum.map(Movers.windows(), &{view.id, &1})] do
      read = read!(view_id, window, today: ~D[2026-11-12], include_unanswered: true)

      for ranking <- [read.price_return, read.contribution] do
        basis = ranking.computation_basis

        for key <- [:input_series, :window, :scope, :universe, :currency, :ties, :halves, :gaps],
            do: assert(Map.has_key?(basis, key), "#{window}: #{key}")

        assert basis.reference == nil
        assert basis.currency == "EUR"
        assert basis.window.key == window
        assert basis.window.end_on == ~D[2026-11-12]
        assert basis.window.start_on == read.start_on, window
        assert basis.scope.view_id == view_id
      end

      price_basis = read.price_return.computation_basis
      money = read.contribution
      assert price_basis.staleness_days == 7
      assert price_basis.gaps =~ "no_fx_rate"
      assert {window, price_basis.gaps =~ "one_close_only"} == {window, window == "day"}
      assert price_basis.halves =~ "min(5, ceil(n / 2))"
      assert money.computation_basis.gaps =~ "no_valuation"

      assert Map.take(money.computation_basis.window, [:from, :to]) ==
               Map.take(money, [:from, :to]),
             window

      for term <- ~w(net_flows income costs),
          do: assert(money.computation_basis.figure =~ term, term)

      assert money.computation_basis.gaps =~ "most recent stored point on or before each day"
      refute Map.has_key?(money.computation_basis, :table_basis)
      refute Map.has_key?(money, :totals)

      stated = inspect(money.computation_basis, limit: :infinity, printable_limit: :infinity)

      for claim <- ["no share, rank or label", "largest first", "totals.result"],
          do: refute(stated =~ claim, claim)

      offenders =
        read
        |> keys()
        |> Enum.filter(fn key ->
          downcased = String.downcase(to_string(key))
          Enum.any?(@forbidden, &String.contains?(downcased, &1))
        end)

      assert offenders == [], "#{window}: #{inspect(offenders)}"
    end

    day = read!(view.id, "day", today: ~D[2026-11-12])
    assert day.price_return.computation_basis.window.start_on == nil
    assert day.contribution.computation_basis.window.day_on == ~D[2026-11-12]
  end
end
