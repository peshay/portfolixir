defmodule Portfolixir.Fx.NonPositiveRateTest do
  # A stored exchange rate of zero. A release before 2026.10.1 judged a rate
  # before the column rounded it to 15 decimal places, so a finer one could be
  # stored as 0. Such a row is no rate to any read: the excluded-and-named and
  # missing-rate paths apply, the row itself stays, and the boot reports it.
  # Not async: the boot's switch and the rate source's answer are global.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, book_cash!: 5, put_rate!: 3]

  alias Portfolixir.Clock
  alias Portfolixir.Fx
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.Fx.HistoryGaps
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.Portfolios.ExternalFlows
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.Repo

  @switch :report_non_positive_rates_on_boot

  # Ten days ago: the day of the bookings and of the zero rate.
  setup do
    world = base_world(cash_currency: "USD")
    day = Date.add(Clock.today(), -10)
    %{world: world, day: day}
  end

  defp book!(world, type, amount, day),
    do: book_cash!(world, type, amount, day, currency_code: "USD")

  # The rate finer than the column, past today's changeset, as the older rule
  # let it through; the column keeps it as 0.
  defp plant_zero_rate!(day) do
    attrs = rate(day, "0.0000000000000001")
    refute ExchangeRate.changeset(%ExchangeRate{}, attrs).valid?

    store_past_changeset!(struct!(ExchangeRate, %{attrs | rate: Decimal.new(attrs.rate)}))
    row = stored_rate(day)
    assert digits(row.rate) == "0"
    row
  end

  defp rate(day, rate),
    do: %{base_currency: "EUR", quote_currency: "USD", date: day, rate: rate, source: "ecb"}

  defp stored_rate(day),
    do: Repo.get_by!(ExchangeRate, base_currency: "EUR", quote_currency: "USD", date: day)

  defp warnings(step), do: capture_log([level: :warning], fn -> assert step.() == :ok end)

  # User story (security review 2026-10-12, K06):
  # As the operator of an instance upgraded from a release before 2026.10.1,
  # I want a stored rate of zero to count as no rate wherever a rate is
  # looked up,
  # so that one bad day never takes the valuation, the Cash-flow page or the
  # performance family down.
  #
  # Acceptance criteria:
  # - With the zero as the newest rate, both valuation reads answer.
  # - With a plausible rate the next day, every read whose history crosses the
  #   day answers.
  test "every read answers over a zero rate, as the newest one and inside the history",
       %{world: world, day: day} do
    book!(world, "deposit", "100", day)
    book!(world, "interest", "1", day)
    plant_zero_rate!(day)
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}"

    for path <- [portfolio <> "/valuation", "/api/v1/valuation"], do: api_data(path)

    put_rate!("USD", Date.add(day, 1), "1.1")

    for path <- [
          portfolio <> "/valuation",
          "/api/v1/external_flows",
          portfolio <> "/income",
          portfolio <> "/performance"
        ],
        do: api_data(path)

    assert build_conn() |> get("/cashflow") |> html_response(200)
  end

  # User story (security review 2026-10-12, K06):
  # As the operator whose zero row sits on a day the provider never
  # publishes,
  # I want conversions of that day to take the rate before it,
  # so that the repair does not depend on a hand edit of the database.
  #
  # Acceptance criteria:
  # - A backfill of the business days around it leaves the row as it is.
  test "a zero row on a day the provider does not publish stays, and the day before is used" do
    # A Saturday at least two weeks back: the source publishes no rate on it.
    two_weeks_ago = Date.add(Clock.today(), -14)
    saturday = Date.add(Date.beginning_of_week(two_weeks_ago), -2)
    friday = Date.add(saturday, -1)
    monday = Date.add(saturday, 2)
    plant_zero_rate!(saturday)

    on_exit(&RateSync.Fake.clear_response/0)
    RateSync.Fake.put_history_response({:ok, [rate(friday, "1.1"), rate(monday, "1.25")]})

    assert {:ok, %{status: :ok, upserted: 2}} = RateSync.backfill()
    assert digits(stored_rate(saturday).rate) == "0"
    assert {:ok, euros} = Fx.convert(Decimal.new("110"), "USD", "EUR", saturday)
    assert euros |> Decimal.round(10) |> digits() == "100"
  end

  # User story (security review 2026-10-12, K06):
  # As the agent reading a converted figure,
  # I want a zero rate to give the same answer as a missing one in every
  # lookup,
  # so that the excluded-and-named and missing-rate paths apply, and no
  # stored row is deleted or changed by a read.
  test "every rate lookup treats a stored zero rate as no rate, and changes nothing",
       %{world: world, day: day} do
    book!(world, "deposit", "100", day)
    book!(world, "interest", "1", day)
    planted = plant_zero_rate!(day)
    one = Decimal.new("1")

    assert Fx.convert(one, "USD", "EUR", day) == {:error, :no_rate}
    assert Fx.convert(one, "EUR", "USD", day) == {:error, :no_rate}
    assert Fx.convert(one, "USD", "EUR") == {:error, :no_rate}
    assert Fx.convert_on(one, "USD", "EUR", day) == {:error, :no_rate}
    assert Fx.rate("USD", "EUR", day) == {:error, :no_rate}
    assert Fx.hub_rates(["USD", "EUR"]) == %{"EUR" => Decimal.new(1)}
    assert Fx.latest("EUR", "USD") == nil
    assert Fx.at_or_before("EUR", "USD", day) == nil
    assert Fx.hub_rate_before("USD", day) == nil
    assert Fx.series("USD", Date.add(day, -1)) == []

    # The interest and the deposit are left out and named.
    income = Income.for_portfolio(world.portfolio.id)
    assert income.excluded.count == 1
    assert [%{currency_code: "USD"}] = income.excluded.currencies
    assert ExternalFlows.report().excluded.count == 1

    assert stored_rate(day) == planted
  end

  # User story (security review 2026-10-12, K06):
  # As the operator of an upgraded instance,
  # I want the boot to report any stored rate that is not positive,
  # so that I know such a row exists, which no read uses, and can repair it.
  #
  # Acceptance criteria:
  # - One warning names the count and each pair and date; nothing is changed.
  # - Without such a row, or with the step switched off, there is none.
  test "the boot reports a stored non-positive rate and leaves it", %{day: day} do
    assert warnings(&Fx.report_non_positive_rates/0) == ""

    planted = plant_zero_rate!(day)
    warning = warnings(&Fx.report_non_positive_rates/0)
    assert warning =~ "1 stored exchange rate is not positive"
    assert warning =~ "EUR/USD on #{day}"
    assert stored_rate(day) == planted

    previous = Application.fetch_env(:portfolixir, @switch)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:portfolixir, @switch, value)
        :error -> Application.delete_env(:portfolixir, @switch)
      end
    end)

    Application.put_env(:portfolixir, @switch, true)
    assert warnings(&Fx.report_non_positive_rates_on_boot/0) =~ "EUR/USD on #{day}"

    Application.put_env(:portfolixir, @switch, false)
    assert warnings(&Fx.report_non_positive_rates_on_boot/0) == ""
  end

  # User story (security review 2026-10-12, K06):
  # As the operator whose earliest stored rate for a currency is such a row,
  # I want the history-gap read not to count it as coverage,
  # so that the automatic backfill fetches that currency's history while
  # every conversion treats the day as missing.
  test "a non-positive earliest rate does not count as history coverage",
       %{world: world, day: day} do
    book!(world, "deposit", "100", day)
    plant_zero_rate!(day)

    assert HistoryGaps.open() == %{"USD" => day}
    assert Map.has_key?(HistoryGaps.due(), "USD")
  end
end
