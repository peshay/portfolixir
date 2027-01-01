defmodule Portfolixir.FxTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]
  import Portfolixir.WorldFixtures, only: [put_rate!: 3]

  alias Portfolixir.Fx

  # Days of this module's own: a rate is one row a day, and another async test
  # that stores the same one would wait.
  @day ~D[2001-03-05]
  @earlier ~D[2001-03-01]

  defp rate(quote, value, date \\ @day),
    do: %{base_currency: "EUR", quote_currency: quote, date: date, rate: value, source: "manual"}

  # What a row reads: the rate, and what 100 units become.
  defp read({:ok, rate}, {:ok, amount}), do: {digits(rate), digits(amount)}
  defp read({:error, reason}, {:error, reason}), do: reason

  # User story:
  # As a portfolio maintainer holding securities in several currencies,
  # I want amounts converted between currencies from stored EUR-hub rates, and
  # the rate itself where a report scales figures of its own,
  # so that values and weights are precise and meaningful in one base currency.
  #
  # Acceptance criteria:
  # - Same-currency conversion is the identity, with no stored rate needed.
  # - Direct, inverse, and cross-currency conversions triangulate through EUR.
  # - GBX (pence) is handled as GBP x 100.
  # - A missing rate path returns {:error, :no_rate} rather than a wrong number.
  test "an undated conversion goes through the euro's rates" do
    put_rate!("USD", @day, "1.25")
    put_rate!("GBP", @day, "0.8")

    rows = [
      {"JPY", "JPY", {"1", "100"}},
      {"EUR", "USD", {"1.25", "125"}},
      {"USD", "EUR", {"0.8", "80"}},
      {"USD", "GBP", {"0.64", "64"}},
      {"GBP", "GBX", {"100", "10000"}},
      {"GBX", "GBP", {"0.01", "1"}},
      {"USD", "GBX", {"64", "6400"}},
      {"USD", "JPY", :no_rate},
      {"JPY", "USD", :no_rate}
    ]

    converted =
      for {from, to, _expected} <- rows,
          do: {from, to, read(Fx.rate(from, to), Fx.convert(Decimal.new("100"), from, to))}

    assert converted == rows
  end

  # Acceptance criteria:
  # - A conversion as of a date uses the most recent rate on or before it, one
  #   without a date the latest; before the first rate there is none.
  test "a dated conversion uses the most recent rate on or before the date" do
    put_rate!("USD", @earlier, "1.20")
    put_rate!("USD", @day, "1.25")

    rows = [
      {Date.add(@earlier, -1), :no_rate},
      {@earlier, {"1.2", "120"}},
      {Date.add(@day, -1), {"1.2", "120"}},
      {@day, {"1.25", "125"}},
      {nil, {"1.25", "125"}}
    ]

    converted =
      for {date, _expected} <- rows do
        amount = Fx.convert(Decimal.new("100"), "EUR", "USD", date)
        {date, read(Fx.rate("EUR", "USD", date), amount)}
      end

    assert converted == rows
  end

  # User story (ADR-0035):
  # As a local portfolio maintainer,
  # I want the rates loaded in bulk for a page to answer exactly what the
  # single lookup answers,
  # so that converting from the loaded rates cannot change a figure.
  #
  # Acceptance criteria:
  # - The newest rate of each currency, the hub itself as 1, the pence from
  #   the pound; a currency without a rate is absent.
  # - Every pair gives the same rate, the same converted amount and the same
  #   refusal both ways.
  test "hub_rates/1 answers for every pair what the single lookup answers" do
    put_rate!("USD", @earlier, "1.05")
    put_rate!("USD", @day, "1.25")
    put_rate!("GBP", @day, "0.8")
    currencies = ["EUR", "USD", "GBP", "GBX", "NOK"]

    rates = Fx.hub_rates(currencies)

    assert Map.new(rates, fn {currency, rate} -> {currency, digits(rate)} end) ==
             %{"EUR" => "1", "USD" => "1.25", "GBP" => "0.8", "GBX" => "80"}

    amount = Decimal.new("1234.5678")

    differing =
      for from <- currencies,
          to <- currencies,
          bulk =
            {Fx.rate_from_hub_rates(from, to, rates),
             Fx.convert_with_hub_rates(amount, from, to, rates)},
          single = {Fx.rate(from, to), Fx.convert(amount, from, to)},
          bulk != single,
          do: {from, to, bulk, single}

    assert differing == []
  end

  # User story (#724, D-1 signed 2026-08-20 -- risk-tier verification pass on
  # the invariant at stake, per ADR-0036 step 2):
  # As a local portfolio maintainer reading a realized-gains figure,
  # I want a conversion that refuses a neighbouring date's rate,
  # so that a historical fact tied to its booking date is either converted at
  # that date or excluded and named -- never quietly valued at another day's
  # rate, which is a wrong number wearing the right units.
  #
  # Acceptance criteria:
  # - convert_on/4 uses the rate stored on exactly that date.
  # - It answers {:error, :no_rate} for a date with no stored row, even when an
  #   earlier row exists (where convert/4 succeeds).
  # - rate_on/3 is the identity for a same-currency pair with no stored rate.
  # - GBX still resolves as GBP x 100 on the exact-date path.
  test "a booking-date conversion uses the rate of exactly that date" do
    put_rate!("USD", @day, "1.25")
    put_rate!("GBP", @day, "0.8")
    before = Date.add(@day, -1)
    later = Date.add(@day, 1)

    rows = [
      {"EUR", "USD", @day, {"1.25", "125"}},
      {"EUR", "USD", before, :no_rate},
      {"EUR", "USD", later, :no_rate},
      {"USD", "GBP", @day, {"0.64", "64"}},
      {"EUR", "GBX", @day, {"80", "8000"}},
      {"EUR", "GBX", later, :no_rate},
      {"JPY", "JPY", @day, {"1", "100"}}
    ]

    converted =
      for {from, to, date, _expected} <- rows do
        amount = Fx.convert_on(Decimal.new("100"), from, to, date)
        {from, to, date, read(Fx.rate_on(from, to, date), amount)}
      end

    assert converted == rows

    assert {:ok, carried} = Fx.convert(Decimal.new("100"), "EUR", "USD", later)
    assert_decimal(carried, "125")
  end

  # User story (ADR-0035, #1611; Sprint 45's closing act):
  # As a local portfolio maintainer with thousands of bookings in foreign
  # currencies,
  # I want the rates of all their days loaded at once to answer exactly what
  # the single lookup answers,
  # so that a report converts without a query per booking and no figure
  # changes by it.
  #
  # Acceptance criteria:
  # - Every pair and day gives the same amount, digit for digit, and the same
  #   refusal both ways: `:on` the rate of exactly that day, `:through` the most
  #   recent one on or before it. So do the days before the first rate, between
  #   two and after the last, the hub, the pence and a currency without a rate.
  # - The rates of any number of bookings are two queries, of none none.
  test "dated_rates/2 answers for every pair and day what the single lookup answers" do
    put_rate!("USD", @earlier, "1.07")
    put_rate!("USD", @day, "1.23")
    put_rate!("GBP", Date.add(@earlier, 1), "0.83")
    currencies = ["EUR", "USD", "GBP", "GBX", "NOK"]
    days = for offset <- -2..6, do: Date.add(@earlier, offset)
    needed = for currency <- currencies, day <- days, do: {currency, day}
    amount = Decimal.new("1234.5678")

    for {reading, single} <- [on: &Fx.convert_on/4, through: &Fx.convert/4] do
      {rates, queries} = capture_queries(fn -> Fx.dated_rates(needed, reading) end)
      assert length(queries) == 2

      differing =
        for from <- currencies,
            to <- currencies,
            day <- days,
            bulk = Fx.convert_dated(amount, from, to, day, rates),
            bulk != single.(amount, from, to, day),
            do: {reading, from, to, day, bulk}

      assert differing == []

      # A day asked alone is the first of its series, which opens with a
      # carried rate.
      alone = Date.add(@earlier, 2)
      rates = Fx.dated_rates([{"USD", alone}, {"EUR", alone}], reading)

      assert Fx.convert_dated(amount, "USD", "EUR", alone, rates) ==
               single.(amount, "USD", "EUR", alone)
    end

    assert {%{}, []} = capture_queries(fn -> Fx.dated_rates([], :on) end)
  end

  # User story:
  # As an operator backfilling the full ECB series,
  # I want the whole history stored in one run,
  # so that a long history is not the one thing the backfill cannot store.
  #
  # Acceptance criteria:
  # - A history one row longer than a single INSERT can bind (65,535
  #   parameters, seven a row) is stored whole and reported with its count.
  test "a history longer than one INSERT can bind is stored whole" do
    # A currency no other test stores: two tests that store one rate of one
    # day wait for each other.
    rows = for back <- 1..9_363, do: rate("BRL", "6.#{back}", Date.add(@day, -back))

    assert {:ok, 9_363} = Fx.upsert_many(rows)
    assert length(Fx.series("BRL", Date.add(@day, -9_363))) == 9_363
  end

  # User story (#937, the F13 pattern for rates):
  # As an operator whose rate sync and backfill write one batch each,
  # I want a batch that holds a row the store cannot take refused as a whole,
  # with that row named,
  # so that a malformed feed never writes a partial, misleading rate history,
  # and neither the database's chunking decides which rate wins nor the run
  # fails with an unspecific persistence error.
  #
  # Acceptance criteria:
  # - upsert_many/1 returns {:error, changeset} and writes nothing when a row
  #   fails validation, when two rows name one pair on one day (compared as
  #   the changeset normalizes them: " usd" is USD), or when a row is no rate
  #   object.
  test "a batch with a row the store cannot take is refused whole" do
    rows = [
      {[rate("USD", "1.25"), rate("GBP", "0")], %{rate: ["must be greater than 0"]}},
      {[rate("USD", "1.25"), rate("GBP", "0.8"), rate(" usd", "1.26")],
       %{date: ["EUR/USD on 2001-03-05 is given more than once"]}},
      {[rate("USD", "1.25"), "EUR/GBP 0.8"], %{rates: ["must be a list of rate objects"]}}
    ]

    refused =
      for {batch, _errors} <- rows do
        assert {:error, %Ecto.Changeset{} = changeset} = Fx.upsert_many(batch)
        {batch, errors_on(changeset)}
      end

    assert refused == rows
    assert Fx.list_rates() == []
  end
end
