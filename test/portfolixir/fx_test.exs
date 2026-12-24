defmodule Portfolixir.FxTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Fx

  # User story:
  # As a portfolio maintainer holding securities in several currencies,
  # I want amounts converted between currencies from stored EUR-hub rates,
  # so that values and weights are precise and meaningful in one base currency.
  #
  # Acceptance criteria:
  # - Same-currency conversion is the identity (no rounding).
  # - Direct, inverse, and cross-currency conversions triangulate through EUR.
  # - GBX (pence) is handled as GBP x 100.
  # - A missing rate path returns {:error, :no_rate} rather than a wrong number.
  # - A dated conversion uses the most recent rate on or before that date.

  defp rate(quote, value, date \\ ~D[2026-06-04]) do
    %{base_currency: "EUR", quote_currency: quote, date: date, rate: value, source: "manual"}
  end

  defp seed_rates! do
    {:ok, _} = Fx.upsert_many([rate("USD", "1.25"), rate("GBP", "0.8")])
  end

  defp d(value), do: Decimal.new(value)

  test "same-currency conversion is the identity" do
    assert {:ok, amount} = Fx.convert(d("100"), "USD", "USD")
    assert Decimal.equal?(amount, d("100"))
  end

  test "converts directly and inversely against the EUR hub" do
    seed_rates!()

    assert {:ok, usd} = Fx.convert(d("100"), "EUR", "USD")
    assert Decimal.equal?(usd, d("125"))

    assert {:ok, eur} = Fx.convert(d("100"), "USD", "EUR")
    assert Decimal.equal?(eur, d("80"))
  end

  test "triangulates a cross pair through EUR" do
    seed_rates!()

    assert {:ok, gbp} = Fx.convert(d("100"), "USD", "GBP")
    assert Decimal.equal?(gbp, d("64"))
  end

  test "treats GBX as GBP x 100 in both directions" do
    seed_rates!()

    assert {:ok, gbx} = Fx.convert(d("5"), "GBP", "GBX")
    assert Decimal.equal?(gbx, d("500"))

    assert {:ok, gbp} = Fx.convert(d("500"), "GBX", "GBP")
    assert Decimal.equal?(gbp, d("5"))

    assert {:ok, gbx_from_usd} = Fx.convert(d("1"), "USD", "GBX")
    assert Decimal.equal?(gbx_from_usd, d("64"))
  end

  test "returns :no_rate when no path to the target currency exists" do
    seed_rates!()
    assert {:error, :no_rate} = Fx.convert(d("100"), "USD", "JPY")
  end

  test "a dated conversion uses the most recent rate on or before the date" do
    {:ok, _} =
      Fx.upsert_many([
        rate("USD", "1.20", ~D[2026-05-31]),
        rate("USD", "1.25", ~D[2026-06-04])
      ])

    assert {:ok, on_date} = Fx.convert(d("100"), "EUR", "USD", ~D[2026-06-02])
    assert Decimal.equal?(on_date, d("120"))

    assert {:ok, latest} = Fx.convert(d("100"), "EUR", "USD")
    assert Decimal.equal?(latest, d("125"))
  end

  # User story:
  # As a maintainer wiring up a currency-aware report,
  # I want a single rate that turns one unit of any currency into another,
  # so that callers (weights, allocation drift) can scale figures without
  # re-deriving the EUR triangulation themselves.
  #
  # Acceptance criteria:
  # - rate/2 is the identity for the same currency, with no stored rate needed.
  # - rate/2 triangulates a cross pair through EUR (quote-per-unit, exact).
  # - rate/3 honours an as-of date.
  # - rate/2 returns {:error, :no_rate} when no path exists.
  test "rate/2 returns the EUR-triangulated quote-per-unit factor" do
    assert {:ok, identity} = Fx.rate("USD", "USD")
    assert Decimal.equal?(identity, d("1"))

    seed_rates!()

    # 1 USD = 0.8 EUR = 0.8 * 0.8 GBP = 0.64 GBP.
    assert {:ok, usd_to_gbp} = Fx.rate("USD", "GBP")
    assert Decimal.equal?(usd_to_gbp, d("0.64"))

    # 1 EUR = 1.25 USD.
    assert {:ok, eur_to_usd} = Fx.rate("EUR", "USD")
    assert Decimal.equal?(eur_to_usd, d("1.25"))
  end

  test "rate/3 uses the most recent rate on or before the as-of date" do
    {:ok, _} =
      Fx.upsert_many([
        rate("USD", "1.20", ~D[2026-05-31]),
        rate("USD", "1.25", ~D[2026-06-04])
      ])

    assert {:ok, on_date} = Fx.rate("EUR", "USD", ~D[2026-06-02])
    assert Decimal.equal?(on_date, d("1.20"))
  end

  test "rate/2 returns :no_rate when no path to the target currency exists" do
    seed_rates!()
    assert {:error, :no_rate} = Fx.rate("USD", "JPY")
  end

  # User story:
  # As a maintainer importing exchange rates,
  # I want a batch with any invalid row rejected as a whole,
  # so that a malformed feed never writes a partial, misleading rate history.
  #
  # Acceptance criteria:
  # - upsert_many/1 returns {:error, changeset} and writes nothing when a row
  #   fails validation.
  # - An empty batch is a no-op returning {:ok, 0}.
  test "upsert_many/1 rejects the whole batch when a row is invalid" do
    before = length(Fx.list_rates())

    # Second row has a non-positive rate, which the changeset rejects.
    assert {:error, %Ecto.Changeset{valid?: false}} =
             Fx.upsert_many([rate("USD", "1.25"), rate("GBP", "0")])

    assert length(Fx.list_rates()) == before
  end

  test "upsert_many/1 is a no-op for an empty batch" do
    assert {:ok, 0} = Fx.upsert_many([])
  end

  # User story:
  # As an operator backfilling the full ECB series,
  # I want the whole history stored in one run,
  # so that a long history is not the one thing the backfill cannot store.
  #
  # Acceptance criteria:
  # - A history one row longer than a single INSERT can bind (65,535
  #   parameters, seven a row) is stored whole and reported with its count.
  test "upsert_many/1 stores a history longer than one INSERT can bind" do
    # A currency no other test stores: two tests that store one rate of one
    # day wait for each other.
    rows = for back <- 1..9_363, do: rate("BRL", "6.#{back}", Date.add(~D[2026-06-04], -back))

    assert {:ok, 9_363} = Fx.upsert_many(rows)
    assert length(Fx.series("BRL", ~D[1990-01-01])) == 9_363
  end

  # User story (#937, the F13 pattern for rates):
  # As an operator whose rate sync and backfill write one batch each,
  # I want a batch that names one pair on one day twice refused, with that
  # pair and day named,
  # so that neither the database's chunking decides which rate wins nor the
  # run fails with an unspecific persistence error.
  #
  # Acceptance criteria:
  # - upsert_many/1 returns {:error, changeset} whose date error names the
  #   pair and the day, and writes nothing.
  # - The pair is compared as the changeset normalizes it (" usd" is USD).
  test "upsert_many/1 refuses a batch that names one pair on one day twice" do
    before = length(Fx.list_rates())

    assert {:error, %Ecto.Changeset{valid?: false} = changeset} =
             Fx.upsert_many([rate("USD", "1.25"), rate("GBP", "0.8"), rate(" usd", "1.26")])

    assert errors_on(changeset) == %{date: ["EUR/USD on 2026-06-04 is given more than once"]}
    assert length(Fx.list_rates()) == before
  end

  # User story (#937, F13's other half for rates):
  # As an operator whose rate sync and backfill write one batch each,
  # I want a batch with a row that is not a rate object refused with a named
  # error, as a quote batch is,
  # so that the writer keeps its {:error, changeset} contract instead of
  # raising inside the changeset.
  #
  # Acceptance criteria:
  # - upsert_many/1 returns {:error, changeset} whose rates error says the
  #   batch must be a list of rate objects, and writes nothing.
  test "upsert_many/1 refuses a row that is not a rate object, by name" do
    before = length(Fx.list_rates())

    assert {:error, %Ecto.Changeset{valid?: false} = changeset} =
             Fx.upsert_many([rate("USD", "1.25"), "EUR/GBP 0.8"])

    assert errors_on(changeset) == %{rates: ["must be a list of rate objects"]}
    assert length(Fx.list_rates()) == before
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
  # - convert_on/4 returns {:error, :no_rate} for a date with no stored row,
  #   even when an earlier row exists (where convert/4 would succeed).
  # - rate_on/3 is the identity for a same-currency pair with no stored rate.
  # - GBX still resolves as GBP x 100 on the exact-date path.
  test "convert_on/4 uses the rate of exactly that date" do
    {:ok, _} = Fx.upsert_many([rate("USD", "1.25", ~D[2026-06-04])])

    assert {:ok, converted} = Fx.convert_on(d("100"), "EUR", "USD", ~D[2026-06-04])
    assert Decimal.equal?(converted, d("125.00"))
  end

  test "convert_on/4 refuses a neighbouring date's rate where convert/4 accepts it" do
    {:ok, _} = Fx.upsert_many([rate("USD", "1.25", ~D[2026-06-04])])

    # convert/4 values at the most recent rate on or before -- right for a
    # valuation, wrong for a booking-date figure.
    assert {:ok, fallback} = Fx.convert(d("100"), "EUR", "USD", ~D[2026-06-05])
    assert Decimal.equal?(fallback, d("125.00"))

    assert {:error, :no_rate} = Fx.convert_on(d("100"), "EUR", "USD", ~D[2026-06-05])
    assert {:error, :no_rate} = Fx.rate_on("EUR", "USD", ~D[2026-06-03])
  end

  test "rate_on/3 is the identity for a same-currency pair and handles GBX" do
    assert {:ok, identity} = Fx.rate_on("USD", "USD", ~D[2026-06-04])
    assert Decimal.equal?(identity, d("1"))

    {:ok, _} = Fx.upsert_many([rate("GBP", "0.8", ~D[2026-06-04])])

    # 1 EUR = 0.8 GBP = 80 GBX.
    assert {:ok, gbx} = Fx.rate_on("EUR", "GBX", ~D[2026-06-04])
    assert Decimal.equal?(gbx, d("80.0"))

    assert {:error, :no_rate} = Fx.rate_on("EUR", "GBX", ~D[2026-06-05])
  end
end
