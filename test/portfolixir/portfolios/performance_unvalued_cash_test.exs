defmodule Portfolixir.Portfolios.PerformanceUnvaluedCashTest do
  # The cash accounts a walk counted zero for want of an exchange rate, named on
  # the performance and the contribution read (#1055; ADR-0051 §10).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 5,
      cash!: 3,
      deposit!: 3,
      deposit!: 4,
      put_rate!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-09-30]

  # A CHF account of `portfolio`, a world the bookings take.
  defp franc_account!(portfolio, name),
    do: %{portfolio: portfolio, cash: cash!(portfolio, name, "CHF")}

  # A EUR portfolio with a Giro in EUR and a "Tagesgeld CHF":
  #
  #   2026-07-01  deposit 1000 EUR into the Giro
  #   2026-07-14  deposit 2000 CHF into Tagesgeld CHF
  #   2026-08-01  CHF's first stored rate, EUR/CHF 0.8 (1 CHF = 1.25 EUR)
  #
  # The walk counts the CHF balance zero from 07-14 to 07-31 (18 days) and
  # at 2500 EUR from 08-01, so the money result of the whole history is
  # 3500 − 0 − 1000 = 2500, all of it value that came without an exchange
  # rate (ADR-0010, amendment of 2026-12-24, #1690).
  defp franc_world(name \\ "Franc World") do
    world = base_world(name: name, cash_name: "Giro", depot_name: "Depot")
    franc = franc_account!(world.portfolio, "Tagesgeld CHF")
    deposit!(world, "1000", ~D[2026-07-01])
    deposit!(franc, "2000", ~D[2026-07-14], currency: "CHF")
    put_rate!("CHF", ~D[2026-08-01], "0.8")
    Map.merge(world, %{franc: franc})
  end

  # The accounts a read names, each balance as its digits.
  defp named(read),
    do: Enum.map(read.unvalued_cash_accounts, &%{&1 | balance: digits(&1.balance)})

  defp reads(pid, period) do
    {:ok, performance} = Performance.for_portfolio(pid, period: period, today: @today)
    {:ok, contribution} = Contribution.for_portfolio(pid, period: period, today: @today)
    [performance: performance, contribution: contribution]
  end

  # What a read says of `world`'s account, valued again by the window's end.
  defp entry(world, balance, days, first_rate_date) do
    %{
      cash_account_id: world.cash.id,
      name: world.cash.name,
      currency_code: world.cash.currency_code,
      balance: balance,
      unvalued_days: days,
      unvalued_reason: :no_rate,
      unvalued_through_end: false,
      first_rate_date: first_rate_date
    }
  end

  # User story (#1055, ADR-0051 §10):
  # As a local portfolio maintainer who paid money into a CHF account before
  # the instance held any CHF rate,
  # I want both period reads to name that account, with its balance in its
  # own currency, the days it counted zero and the date its first rate came,
  # so that what came into my total that day reads as a deposit that became
  # visible, not as a currency gain or a return.
  #
  # Acceptance criteria:
  # - The performance and the contribution read both carry the account in
  #   `unvalued_cash_accounts`: its native balance, 18 days without a value,
  #   the reason, not through the window's end, and the first rate's date.
  # - The balance is in the end value and the money result, as value without an
  #   exchange rate; the return and the currency effect on cash hold none of
  #   it (corrected by #1690: they read 2.5 and 2500).
  # - The walk records the account on the days it counted zero and on no other;
  #   the analysis names the account and its currency's first rate date.
  # - `computation_basis.gaps` of both reads says where such accounts are named.
  test "a balance held before its currency's first rate is named on both reads" do
    world = franc_world()
    pid = world.portfolio.id
    [performance: performance, contribution: contribution] = reads(pid, "max")

    for {name, read} <- [performance: performance, contribution: contribution] do
      assert {name, named(read)} == {name, [entry(world.franc, "2000", 18, ~D[2026-08-01])]}
      assert {name, read.computation_basis.gaps =~ "unvalued_cash_accounts"} == {name, true}
    end

    refute contribution.computation_basis.gaps =~ "no account is named"

    assert performance.start_date == ~D[2026-07-01]
    assert_decimal(performance.start_value, "0")
    assert_decimal(performance.end_value, "3500")
    assert_decimal(performance.net_external_flows, "1000")
    assert_decimal(performance.ttwror, "0")
    assert_decimal(performance.unrated_value, "2500")
    assert contribution.positions == []
    assert_decimal(contribution.remainder.unrated_value, "2500")
    assert_decimal(contribution.remainder.cash_currency_effect, "0")
    assert_decimal(contribution.remainder.interest, "0")
    assert_decimal(contribution.remainder.standalone_fees_and_taxes, "0")
    assert_decimal(contribution.totals.result, "2500")
    assert_decimal(contribution.totals.remainder, "2500")

    analysis = Performance.analysis(pid, today: @today)
    id = world.franc.cash.id

    recorded =
      for %{unvalued_cash: held} = day <- analysis.daily, {account, balance} <- held do
        {day.date, account, digits(balance)}
      end

    assert recorded ==
             for(day <- Date.range(~D[2026-07-14], ~D[2026-07-31]), do: {day, id, "2000"})

    assert analysis.cash_labels == %{id => %{name: "Tagesgeld CHF", currency_code: "CHF"}}
    assert analysis.first_rate_dates == %{"CHF" => ~D[2026-08-01]}
  end

  # User story (#1055, ADR-0051 §10):
  # As a local portfolio maintainer switching periods,
  # I want the account named exactly when the period holds days it counted
  # zero, and its first rate's date only when that rate arrived inside it,
  # so that the note changes with the period, as the result does.
  #
  # Acceptance criteria:
  # - A window that ends before the first rate names no rate date: the account
  #   still counts zero through its end.
  # - The day before the window, whose close is the start value, counts among
  #   the days, so a window that opens on the first rate's day, and holds the
  #   whole balance in its result, names the account with that one day.
  # - A window that starts after the first rate, one before the history and one
  #   without a walked day name nothing.
  test "the accounts named follow the window" do
    world = franc_world()
    pid = world.portfolio.id
    opening = {:range, ~D[2026-08-01], ~D[2026-09-30]}

    # The days without a value, whether through the end, the first rate.
    table = [
      {{:range, ~D[2026-07-01], ~D[2026-07-31]}, {18, true, nil}},
      {{:range, ~D[2026-07-01], ~D[2026-07-20]}, {7, true, nil}},
      # 07-19, the start value's day, to 07-31.
      {{:range, ~D[2026-07-20], ~D[2026-08-15]}, {13, false, ~D[2026-08-01]}},
      {opening, {1, false, ~D[2026-08-01]}},
      {"ytd", {18, false, ~D[2026-08-01]}},
      {{:range, ~D[2026-08-02], ~D[2026-09-30]}, nil},
      {{:range, ~D[2025-01-01], ~D[2025-12-31]}, nil},
      {{:year, 2027}, nil}
    ]

    for read <- [:performance, :contribution] do
      answered =
        for {period, _expected} <- table do
          case named(reads(pid, period)[read]) do
            [] ->
              {period, nil}

            [%{balance: "2000"} = account] ->
              {period,
               {account.unvalued_days, account.unvalued_through_end, account.first_rate_date}}
          end
        end

      assert {read, answered} == {read, table}
    end

    assert_decimal(reads(pid, opening)[:contribution].remainder.unrated_value, "2500")
    assert Performance.unvalued_cash_accounts(Performance.analysis(pid), nil, nil) == []
  end

  # User story (#1055, ADR-0051 §10):
  # As a local portfolio maintainer whose CHF account was emptied for a few
  # days before any rate existed,
  # I want only the days a balance actually counted zero to be counted,
  # so that an empty account is never named for money it did not hold.
  #
  # Acceptance criteria:
  # - A day on which the account's balance is zero is not counted, though
  #   its currency has no rate; the balance named is the last counted day's.
  # - An account refilled before the first rate keeps that rate's date; one
  #   emptied for good brought nothing into the result when the rate came, so
  #   it names no date.
  # - The accounts stand by name.
  test "a day the account is empty does not count" do
    world = base_world(name: "Emptied World", cash_name: "Giro", depot_name: "Depot")
    refilled = franc_account!(world.portfolio, "Tagesgeld CHF")
    emptied = franc_account!(world.portfolio, "Leer CHF")
    deposit!(world, "1000", ~D[2026-07-01])

    for account <- [refilled, emptied] do
      deposit!(account, "500", ~D[2026-07-14], currency: "CHF")
      book_cash!(account, "removal", "500", ~D[2026-07-20], currency_code: "CHF")
    end

    deposit!(refilled, "300", ~D[2026-07-25], currency: "CHF")
    put_rate!("CHF", ~D[2026-08-01], "0.8")

    for {name, read} <- reads(world.portfolio.id, "max") do
      assert {name, named(read)} ==
               {name,
                [
                  # 07-14 to 07-19.
                  entry(emptied, "500", 6, nil),
                  # The same days and 07-25 to 07-31.
                  entry(refilled, "300", 13, ~D[2026-08-01])
                ]}
    end
  end

  # User story (#1055, ADR-0051 §6 and §10):
  # As a local portfolio maintainer reading a view across my portfolios,
  # I want every account that counted zero in the view named, and none the
  # view leaves out,
  # so that the view's note speaks about the same accounts as its total.
  #
  # Acceptance criteria:
  # - Two portfolios with one CHF account each, whose walks start on
  #   different days: without a view both are named, by name, each with the
  #   currency's first rate date, the one the merged walk keeps for CHF.
  # - A view of one portfolio's accounts names that one, across portfolios and
  #   on the portfolio narrowed by it; the other portfolio narrowed by it names
  #   none.
  # - A portfolio whose every balance was valued names none.
  test "a view names the accounts in its scope" do
    first = franc_world()
    second = base_world(name: "Second Franc", cash_name: "Giro Two", depot_name: "Depot Two")
    savings = franc_account!(second.portfolio, "Sparkonto CHF")
    deposit!(second, "100", ~D[2026-07-20])
    deposit!(savings, "400", ~D[2026-07-21], currency: "CHF")

    valued = base_world(name: "Valued World", cash_name: "Giro Three", depot_name: "Depot Three")
    deposit!(valued, "100", ~D[2026-07-01])

    view = view_over!([], [first.cash, first.franc.cash])

    of_first = entry(first.franc, "2000", 18, ~D[2026-08-01])
    of_second = entry(savings, "400", 11, ~D[2026-08-01])

    table = [
      {"no view", [nil], [of_second, of_first]},
      {"the view across portfolios", [view.id], [of_first]},
      {"the portfolio in the view", [first.portfolio.id, view.id], [of_first]},
      {"the portfolio outside the view", [second.portfolio.id, view.id], []},
      {"a portfolio valued throughout", [valued.portfolio.id, nil], []}
    ]

    for read <- [Performance, Contribution] do
      answered =
        for {name, scope, _named} <- table do
          {:ok, result} =
            case scope do
              [view_id] ->
                read.for_view(view_id, period: "max", today: @today)

              [portfolio_id, view_id] ->
                read.for_portfolio(portfolio_id, view: view_id, period: "max", today: @today)
            end

          {name, named(result)}
        end

      assert {read, answered} == {read, for({name, _, named} <- table, do: {name, named})}
    end

    assert Performance.view_analysis(nil, today: @today).first_rate_dates == %{
             "CHF" => ~D[2026-08-01]
           }

    refute Map.has_key?(Performance.analysis(valued.portfolio.id, today: @today), :cash_labels)
  end

  # User story (#1055, ADR-0051 §10):
  # As a local portfolio maintainer whose portfolio is kept in CHF,
  # I want an account the base currency could not value yet named the same
  # way, whichever end of the conversion lacked its rate,
  # so that a CHF base reads like a EUR one.
  #
  # Acceptance criteria:
  # - A CHF-base portfolio funded in EUR and USD before CHF's first stored
  #   rate names both accounts on the performance and the contribution read,
  #   with CHF's first rate date: EUR, the hub, needs only the base's rate,
  #   and USD's rate, carried in from before the walk, is a path from the
  #   walk's first day on.
  test "a base other than the hub names what it cannot value yet" do
    world =
      base_world(
        name: "Swiss World",
        currency: "CHF",
        cash_currency: "EUR",
        cash_name: "Giro EUR",
        depot_name: "Depot"
      )

    broker = %{portfolio: world.portfolio, cash: cash!(world.portfolio, "Broker USD", "USD")}

    put_rate!("USD", ~D[2026-06-10], "1.25")
    deposit!(world, "1000", ~D[2026-07-14])
    deposit!(broker, "500", ~D[2026-07-14], currency: "USD")
    put_rate!("CHF", ~D[2026-08-01], "0.8")

    for {name, read} <- reads(world.portfolio.id, "max") do
      assert {name, named(read)} ==
               {name,
                [
                  entry(broker, "500", 18, ~D[2026-08-01]),
                  entry(world, "1000", 18, ~D[2026-08-01])
                ]}
    end

    assert Performance.analysis(world.portfolio.id, today: @today).first_rate_dates == %{
             "EUR" => ~D[2026-08-01],
             "USD" => ~D[2026-08-01]
           }
  end
end
