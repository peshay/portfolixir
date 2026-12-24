defmodule Portfolixir.Portfolios.CostsTest do
  # Issue #726: the Costs facet — fees and taxes at OVERVIEW level only (the
  # "only" is the requirement: no per-instrument or per-transaction cost
  # table). The facet sums the fee/tax LEGS riding any transaction plus the
  # standalone fee/tax bookings, and nets tax refunds against taxes — it
  # never touches gross amounts, whose fee-inclusiveness differs between buy
  # (inclusive) and sell (net), which is exactly why summing legs is the
  # honest series.
  use Portfolixir.DataCase

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.WorldFixtures

  defp standalone!(world, type, amount, date, cash \\ nil) do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: (cash || world.cash).id,
        type: type,
        date: date,
        gross_amount: amount,
        currency_code: (cash || world.cash).currency_code
      })

    tx
  end

  # User story (issue #726):
  # As a local portfolio maintainer,
  # I want what the portfolio cost to run — fees and taxes per period,
  # so that costs are one readable figure, not a per-transaction ledger.
  #
  # Acceptance criteria (exact Decimal expectations):
  # - The per-transaction fee/tax legs AND the standalone fee/tax kinds are
  #   summed; a tax_refund nets against taxes.
  # - Foreign-currency costs convert at the EUR-hub rate stored on their
  #   booking date itself, never an earlier one (ADR-0046's amendment of
  #   2026-11-04); an unconvertible cost is excluded and named by currency.
  # - The payload states the series (legs + standalone kinds, refunds
  #   netted, gross amounts untouched), window, reference and gap
  #   treatment.
  test "sums fee and tax legs plus standalone bookings, netting refunds" do
    world = WorldFixtures.base_world()
    security = WorldFixtures.create_security!(name: "Charged ETF", ticker: "CHG")

    # Legs riding a buy: 9.90 fees, 2.10 taxes (January).
    WorldFixtures.buy!(world, security,
      quantity: "10",
      price: "100",
      fees: "9.90",
      taxes: "2.10",
      date: ~D[2026-01-15]
    )

    # Standalone bookings: a 12.00 fee and a 30.00 tax in February, and a
    # 10.00 tax refund in March that nets against taxes.
    standalone!(world, "fee", "12.00", ~D[2026-02-10])
    standalone!(world, "tax", "30.00", ~D[2026-02-15])
    standalone!(world, "tax_refund", "10.00", ~D[2026-03-05])

    report = Costs.report(base_currency: "EUR")

    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.months[1].fees, Decimal.new("9.90"))
    assert Decimal.equal?(year.months[1].taxes, Decimal.new("2.10"))
    assert Decimal.equal?(year.months[2].fees, Decimal.new("12.00"))
    assert Decimal.equal?(year.months[2].taxes, Decimal.new("30.00"))
    assert Decimal.equal?(year.months[3].taxes, Decimal.new("-10.00"))
    assert Decimal.equal?(year.fees_total, Decimal.new("21.90"))
    assert Decimal.equal?(year.taxes_total, Decimal.new("22.10"))
    assert Decimal.equal?(year.total, Decimal.new("44.00"))

    assert report.excluded.count == 0
    assert report.computation_basis.series =~ "legs"
    assert report.computation_basis.series =~ "refund"
    assert report.computation_basis.gaps =~ "excluded"
  end

  test "an unconvertible cost is excluded from the totals and named by currency" do
    world = WorldFixtures.base_world()
    standalone!(world, "fee", "5.00", ~D[2026-04-01])

    %{cash: gbp_cash} =
      WorldFixtures.add_depot(world.portfolio,
        currency: "GBP",
        cash_name: "GBP Cash",
        depot_name: "GBP Depot"
      )

    standalone!(world, "fee", "3.00", ~D[2026-04-02], gbp_cash)

    report = Costs.report(base_currency: "EUR")

    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.fees_total, Decimal.new("5.00"))
    assert report.excluded.count == 1
    assert report.excluded.currencies == ["GBP"]

    # A rate stored for the day before does not bring it in: the cost
    # converts at its own day's rate, never an earlier one (#1356).
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "GBP",
          date: ~D[2026-04-01],
          rate: "0.80",
          source: "manual"
        }
      ])

    report = Costs.report(base_currency: "EUR")
    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.fees_total, Decimal.new("5.00"))
    assert report.excluded.count == 1
    assert report.excluded.currencies == ["GBP"]

    # Storing the rate FOR THAT COST'S OWN DATE brings it in.
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "GBP",
          date: ~D[2026-04-02],
          rate: "0.80",
          source: "manual"
        }
      ])

    report = Costs.report(base_currency: "EUR")
    assert [%{year: 2026} = year] = report.annual
    # 3.00 GBP ÷ 0.80 = 3.75 EUR.
    assert Decimal.equal?(year.fees_total, Decimal.new("8.75"))
    assert report.excluded.count == 0
  end

  # -- the ADR-0015 amendment of 2026-10-07: the account's currency (#1107) ------

  defp rate!(quote_currency, date, rate) do
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: quote_currency,
          date: date,
          rate: rate,
          source: "manual"
        }
      ])
  end

  # User story (#1107, the ADR-0015 amendment's identity 2):
  # As a maintainer who buys a USD security through my EUR account,
  # I want the Costs facet to count the fees and taxes my broker charged in
  # euros as euros,
  # so that the facet and the performance walk read one figure for the same
  # booked costs, and it is the cash the trade moved beyond its settlement.
  #
  # Acceptance criteria (exact Decimal expectations, risk-tier):
  # - Buy 10 at 100 USD settled 790.00 EUR, fees 5.00 and taxes 1.00 EUR,
  #   1 EUR = 1.25 USD: the month reads fees 5.00, taxes 1.00, total 6.00 EUR
  #   (before the amendment 4.00, 0.80 and 4.80).
  # - The total equals the walk's trade costs for that day and the cash
  #   minus the settlement (796.00 − 790.00).
  # - computation_basis says the costs are read in the cash account's
  #   currency.
  test "a cross-currency trade's fees and taxes are read in its cash account's currency (identity 2)" do
    world = WorldFixtures.base_world(name: "Cost Cross", cash_name: "Cost Cash")
    fund = WorldFixtures.create_security!(name: "Cost Fund", ticker: "CSF", currency: "USD")

    # 1 EUR = 1.25 USD from before the walk's first day and on the booking
    # date itself, the one date the facet reads.
    rate!("USD", ~D[2026-05-01], "1.25")
    rate!("USD", ~D[2026-05-05], "1.25")
    WorldFixtures.deposit!(world, "2000", ~D[2026-05-04])

    buy =
      WorldFixtures.cross_trade!(world, fund,
        quantity: "10",
        price: "100",
        settled: "790.00",
        fees: "5.00",
        taxes: "1.00",
        gross: "796.00",
        date: ~D[2026-05-05]
      )

    report = Costs.report(base_currency: "EUR")

    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.months[5].fees, Decimal.new("5.00"))
    assert Decimal.equal?(year.months[5].taxes, Decimal.new("1.00"))
    assert Decimal.equal?(year.total, Decimal.new("6.00"))
    assert report.excluded.count == 0

    %{daily: daily} = Performance.analysis(world.portfolio.id, today: ~D[2026-05-10])
    walk_costs = daily |> Enum.find(&(&1.date == ~D[2026-05-05])) |> Performance.trade_costs_of()
    assert Decimal.equal?(year.total, walk_costs)
    assert Decimal.equal?(year.total, Decimal.sub(buy.gross_amount, buy.settlement_amount))

    assert report.computation_basis.currency =~ "cash account's currency"
  end

  # User story (#1210, Sprint 21 γ4; board ux-design-2026-10-09/04-wealth-income
  # ④; ADR-0015's amendment of 2026-10-07, identity 2):
  # As the operating LLM agent and the operator reading the Costs report,
  # I want each month's total of fees and taxes served with its basis,
  # so that a January with 5.00 of fees and 1.00 of taxes reads 6.00 without
  # anyone adding the two by hand.
  #
  # Acceptance criteria (exact Decimal expectations):
  # - Every month carries `total` = its fees + its taxes: identity 2's month
  #   reads 6.00 EUR, a month with a 10.00 refund only -10.00, an empty month
  #   0.
  # - The twelve month totals sum to the year's total.
  # - computation_basis.totals states how a month's and a year's totals are
  #   formed.
  test "every month carries its total of fees and taxes, with its basis (#1210)" do
    world = WorldFixtures.base_world(name: "Month Totals", cash_name: "Totals Cash")
    fund = WorldFixtures.create_security!(name: "Totals Fund", ticker: "TTF", currency: "USD")

    rate!("USD", ~D[2026-05-01], "1.25")
    rate!("USD", ~D[2026-05-05], "1.25")
    WorldFixtures.deposit!(world, "2000", ~D[2026-05-04])

    WorldFixtures.cross_trade!(world, fund,
      quantity: "10",
      price: "100",
      settled: "790.00",
      fees: "5.00",
      taxes: "1.00",
      gross: "796.00",
      date: ~D[2026-05-05]
    )

    standalone!(world, "tax_refund", "10.00", ~D[2026-07-03])

    report = Costs.report(base_currency: "EUR")

    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.months[5].total, Decimal.new("6.00"))
    assert Decimal.equal?(year.months[7].total, Decimal.new("-10.00"))
    assert Decimal.equal?(year.months[1].total, Decimal.new("0"))

    month_sum =
      year.months |> Map.values() |> Enum.reduce(Decimal.new(0), &Decimal.add(&1.total, &2))

    assert Decimal.equal?(month_sum, year.total)

    assert report.computation_basis.totals =~ "fees plus its taxes"
    assert report.computation_basis.totals =~ "year"
  end

  # User story (#1107):
  # As a maintainer whose account's currency has no stored rate on a day,
  # I want a cost that cannot be converted named by the currency it is in,
  # the account's,
  # so that the note tells me which rate to fetch.
  #
  # Acceptance criteria:
  # - A cross-currency trade through a GBP account with no GBP rate, priced
  #   in USD which has one, is excluded and named GBP (before the amendment
  #   it was converted from USD, as if its fees were dollars).
  # - A cross-currency trade through a EUR account, priced in CHF which has
  #   no rate, is converted from EUR (before: excluded and named CHF).
  test "a cost that cannot be converted is named by its cash account's currency" do
    world = WorldFixtures.base_world(name: "Cost Names", cash_name: "Euro Cost Cash")

    pound_world =
      Map.merge(
        world,
        WorldFixtures.add_depot(world.portfolio,
          cash_currency: "GBP",
          cash_name: "Pound Cost Cash",
          depot_name: "Pound Cost Depot"
        )
      )

    dollar =
      WorldFixtures.create_security!(name: "Dollar Cost Co", ticker: "DCC", currency: "USD")

    franc = WorldFixtures.create_security!(name: "Franc Cost AG", ticker: "FCA", currency: "CHF")

    rate!("USD", ~D[2026-06-02], "1.25")

    # 4 at 50 USD settled 160.00 GBP, fees 2.00 GBP: no GBP rate is stored.
    WorldFixtures.cross_trade!(pound_world, dollar,
      quantity: "4",
      price: "50",
      settled: "160.00",
      fees: "2.00",
      gross: "162.00",
      date: ~D[2026-06-02]
    )

    # 2 at 90 CHF settled 190.00 EUR, fees 3.00 EUR: no CHF rate is stored.
    WorldFixtures.cross_trade!(world, franc,
      quantity: "2",
      price: "90",
      settled: "190.00",
      fees: "3.00",
      gross: "193.00",
      date: ~D[2026-06-02]
    )

    report = Costs.report(base_currency: "EUR")

    assert [%{year: 2026} = year] = report.annual
    assert Decimal.equal?(year.fees_total, Decimal.new("3.00"))
    assert report.excluded.count == 1
    assert report.excluded.currencies == ["GBP"]
  end

  # -- the series rule, shared (ADR-0046, amended 2026-11-04) -------------------

  defp booking!(world, attrs) do
    {:ok, tx} =
      Ledger.create_transaction(
        Portfolixir.Actor.owner_ui(),
        Map.merge(%{portfolio_id: world.portfolio.id, currency_code: "EUR"}, attrs)
      )

    tx
  end

  # Decimals as their normalised strings, so the pin reads the figures.
  defp printable(%Decimal{} = value),
    do: value |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp printable(%{} = map) when not is_struct(map),
    do: Map.new(map, fn {k, v} -> {k, printable(v)} end)

  defp printable(list) when is_list(list), do: Enum.map(list, &printable/1)
  defp printable(other), do: other

  # User story (Sprint 24 B1; ADR-0046, amended 2026-11-04, point 2):
  # As the owner who reads the Costs facet,
  # I want its report unchanged when the benchmark comparison starts
  # reusing its series rule,
  # so that the facet and the comparison's costs_paid are one rule, and
  # sharing it moves no figure I already read.
  #
  # Acceptance criteria (exact Decimal expectations):
  # - Every cost-bearing kind: a buy's and a sell's fee and tax legs, a
  #   dividend's tax leg, a delivery's fee leg (no cash account: read in its
  #   own currency), the standalone fee and tax, a tax_refund netted, a fee
  #   in a USD account at its own day's rate, and a GBP fee with no rate
  #   excluded and named; every other kind adds nothing.
  # - The whole report (matrix, totals, excluded, notes and basis) is the
  #   pinned literal, before and after the rule is shared.
  test "the facet's whole report is pinned across every cost-bearing kind" do
    world = WorldFixtures.base_world(name: "Pinned Costs", cash_name: "Pin Cash")
    security = WorldFixtures.create_security!(name: "Pinned ETF", ticker: "PIN")

    dollar =
      WorldFixtures.add_depot(world.portfolio,
        cash_currency: "USD",
        cash_name: "Pin Dollar Cash",
        depot_name: "Pin Dollar Depot"
      )

    pound =
      WorldFixtures.add_depot(world.portfolio,
        cash_currency: "GBP",
        cash_name: "Pin Pound Cash",
        depot_name: "Pin Pound Depot"
      )

    rate!("USD", ~D[2025-12-01], "1.25")
    rate!("USD", ~D[2026-03-03], "1.60")

    WorldFixtures.deposit!(world, "5000", ~D[2025-12-01])
    # 2025-12: a buy with fees 4.00 and taxes 1.00.
    WorldFixtures.buy!(world, security,
      quantity: "10",
      price: "100",
      fees: "4.00",
      taxes: "1.00",
      date: ~D[2025-12-01]
    )

    # 2026-01: a sell with fees 3.00 and taxes 7.00, a dividend taxed 2.50.
    WorldFixtures.sell!(world, security,
      quantity: "2",
      price: "110",
      fees: "3.00",
      taxes: "7.00",
      date: ~D[2026-01-10]
    )

    booking!(world, %{
      type: "dividend",
      cash_account_id: world.cash.id,
      security_id: security.id,
      gross_amount: "10.00",
      taxes: "2.50",
      date: ~D[2026-01-20]
    })

    # 2026-02: a delivery carrying a 1.50 fee, a standalone fee 6.00, a tax
    # 9.00 and a refund 4.00; a deposit and an interest booking add nothing.
    booking!(world, %{
      type: "inbound_delivery",
      securities_account_id: world.depot.id,
      security_id: security.id,
      quantity: "1",
      price: "100",
      fees: "1.50",
      date: ~D[2026-02-02]
    })

    standalone!(world, "fee", "6.00", ~D[2026-02-03])
    standalone!(world, "tax", "9.00", ~D[2026-02-04])
    standalone!(world, "tax_refund", "4.00", ~D[2026-02-05])
    standalone!(world, "interest", "1.00", ~D[2026-02-06])

    # 2026-03: 8.00 USD at 1.60 = 5.00 EUR; 2.00 GBP has no rate.
    standalone!(world, "fee", "8.00", ~D[2026-03-03], dollar.cash)
    standalone!(world, "fee", "2.00", ~D[2026-03-04], pound.cash)

    report = Costs.report(base_currency: "EUR")

    zero_month = %{fees: "0", taxes: "0", total: "0"}

    assert printable(report.annual) == [
             %{
               year: 2026,
               months:
                 Map.merge(Map.new(1..12, &{&1, zero_month}), %{
                   1 => %{fees: "3", taxes: "9.5", total: "12.5"},
                   2 => %{fees: "7.5", taxes: "5", total: "12.5"},
                   3 => %{fees: "5", taxes: "0", total: "5"}
                 }),
               fees_total: "15.5",
               taxes_total: "14.5",
               total: "30"
             },
             %{
               year: 2025,
               months:
                 Map.merge(Map.new(1..12, &{&1, zero_month}), %{
                   12 => %{fees: "4", taxes: "1", total: "5"}
                 }),
               fees_total: "4",
               taxes_total: "1",
               total: "5"
             }
           ]

    assert report.excluded == %{count: 1, currencies: ["GBP"]}
    assert report.base_currency == "EUR"
    assert report.limit == nil
    assert report.truncated == false

    assert report.conversion_note ==
             "Each cost converted to EUR via the EUR hub at the rate stored on its own booking " <>
               "date; a cost with no stored rate for that date is excluded from the totals and " <>
               "named by its currency."

    assert report.computation_basis == %{
             series:
               "fee and tax legs riding any transaction plus standalone fee/tax bookings, " <>
                 "with tax_refund netted against taxes; gross amounts are never summed " <>
                 "(a buy's gross includes its legs, a sell's is net of them)",
             currency:
               "each cost is read in its cash account's currency, the currency of the cash leg " <>
                 "it is part of, and converted from that currency at the EUR hub rate stored on " <>
                 "its booking date: a cross-currency trade's fees and taxes (ADR-0015) are never " <>
                 "read in the security's currency; a booking without a cash account is read in " <>
                 "its own currency; an excluded cost is named by the currency it was read in",
             totals:
               "each month's total is that month's fees plus its taxes, both after the " <>
                 "conversion above; a year's fees_total, taxes_total and total sum its " <>
                 "twelve months; an excluded cost is in no total",
             window: "full ledger history, grouped by booking date",
             reference: "EUR hub rates on each booking date itself",
             gaps: "a cost with no stored booking-date rate is excluded from the totals and named"
           }
  end

  # User story (I17; ADR-0046, amended 2026-11-04, identities 1 to 4, each at
  # a moving rate where it has one: the Sprint 24 plan's D-9):
  # As the owner reading "was it worth it" beside a frictionless benchmark,
  # I want what my portfolio paid in fees and taxes in a window,
  # so that the figure reads the window's own bookings, no others, and a
  # window without a cost reads 0 instead of leaving me to guess.
  #
  # Acceptance criteria (exact Decimal expectations):
  # - Both ends of the window count; the day before it does not.
  # - A USD cost converts at the rate stored on its own booking day, not at a
  #   later one of the window: 5.00 at 1.25 is 4.00 EUR, never 3.125.
  # - A tax_refund is netted against the taxes, each at its own day's rate.
  # - A cost without a stored rate on its day is left out and named, never
  #   read as a cost of zero.
  test "paid/4 sums the fees and taxes booked in a window" do
    # No USD rate on 10 February itself.
    for {date, rate} <- [
          {~D[2026-02-02], "1.25"},
          {~D[2026-02-05], "1.25"},
          {~D[2026-02-11], "1.25"},
          {~D[2026-02-15], "1.60"},
          {~D[2026-02-20], "1.60"}
        ],
        do: rate!("USD", date, rate)

    window = %{start_date: ~D[2026-02-01], end_date: ~D[2026-02-28]}
    security = WorldFixtures.create_security!(name: "Charged Fund", ticker: "CHG")

    for {name, bookings, fees, taxes, excluded} <- [
          {"no cost", [{:buy, "0", ~D[2026-02-10]}], "0", "0", []},
          {"a fee on the first day", [{:buy, "5.00", ~D[2026-02-01]}], "5", "0", []},
          {"a fee on the last day", [{:buy, "5.00", ~D[2026-02-28]}], "5", "0", []},
          {"a fee the day before", [{:buy, "5.00", ~D[2026-01-31]}], "0", "0", []},
          {"a USD fee", [{"fee", "USD", "5.00", ~D[2026-02-02]}], "4", "0", []},
          {"a tax and a refund",
           [
             {"tax", "EUR", "10.00", ~D[2026-02-05]},
             {"tax_refund", "EUR", "2.00", ~D[2026-02-15]}
           ], "0", "8", []},
          # 10.00 at 1.25 = 8.00, 2.00 at 1.60 = 1.25.
          {"a USD tax and refund",
           [
             {"tax", "USD", "10.00", ~D[2026-02-05]},
             {"tax_refund", "USD", "2.00", ~D[2026-02-15]}
           ], "0", "6.75", []},
          {"a USD fee without a rate",
           [{"fee", "EUR", "5.00", ~D[2026-02-10]}, {"fee", "USD", "7.00", ~D[2026-02-10]}], "5",
           "0", ["USD"]}
        ] do
      world = WorldFixtures.base_world(name: "Paid #{name}")
      dollars = %{world | cash: WorldFixtures.cash!(world.portfolio, "Dollars", "USD")}

      for booking <- bookings do
        case booking do
          {:buy, fees, date} -> WorldFixtures.buy!(world, security, fees: fees, date: date)
          {type, "EUR", amount, date} -> standalone!(world, type, amount, date)
          {type, "USD", amount, date} -> standalone!(dollars, type, amount, date)
        end
      end

      paid =
        Costs.paid(
          {:portfolio, world.portfolio.id, :unscoped},
          window.start_date,
          window.end_date,
          "EUR"
        )

      assert {name, digits(paid.fees), digits(paid.taxes)} == {name, fees, taxes}
      assert {name, paid.excluded} == {name, %{count: length(excluded), currencies: excluded}}
      assert {paid.window, paid.computation_basis.window} == {window, window}
      assert paid.computation_basis.gaps =~ "excluded"
    end
  end
end
