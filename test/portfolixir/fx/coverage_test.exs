defmodule Portfolixir.Fx.CoverageTest do
  # What is stored of the exchange rates of each currency the instance uses.
  # Synthetic names, figures and dates.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 4,
      put_rate!: 3
    ]

  alias Portfolixir.Fx.Coverage

  # User story (#1620, ADR-0062's second amendment of 2027-01-01, point 4):
  # As the operator whose totals leave out what no stored rate converts,
  # I want to see per currency from which day to which day rates are stored,
  # and from which day I have bookings in it,
  # so that I know whether today's rates are missing, or the historical ones,
  # before I fetch any.
  #
  # Acceptance criteria:
  # - Each currency of an account, a booking or a booked security is listed
  #   once, by its code; the euro never, since every rate is against it; pence
  #   are read as pounds, whose rate converts them.
  # - A currency answers its first and its newest stored day, the newest rate
  #   and its earliest booking, and whether that booking is older than the
  #   first stored day.
  # - A currency without a stored rate answers none of the days and is a gap
  #   as soon as a booking is in it. A currency that is only stored, and used
  #   nowhere, is not listed.
  test "each used currency answers what is stored of it and from when it is booked" do
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    cash!(world.portfolio, "Franc Cash", "CHF")

    pence = create_security!(name: "Pence Share", ticker: "PNC", currency: "GBX")
    buy!(world, pence, quantity: "1", price: "10", date: ~D[2024-03-01])
    deposit!(dollars, "100", ~D[2023-05-02], currency: "USD")

    put_rate!("USD", ~D[2024-01-02], "1.10")
    put_rate!("USD", ~D[2024-06-03], "1.08")
    put_rate!("GBP", ~D[2024-02-01], "0.85")
    put_rate!("SEK", ~D[2024-02-01], "11.2")

    assert plain(Coverage.list()) == [
             %{
               currency: "CHF",
               first_date: nil,
               newest_date: nil,
               newest_rate: nil,
               first_booking_date: nil,
               gap: false
             },
             %{
               currency: "GBP",
               first_date: ~D[2024-02-01],
               newest_date: ~D[2024-02-01],
               newest_rate: Decimal.new("0.85"),
               first_booking_date: ~D[2024-03-01],
               gap: false
             },
             %{
               currency: "USD",
               first_date: ~D[2024-01-02],
               newest_date: ~D[2024-06-03],
               newest_rate: Decimal.new("1.08"),
               first_booking_date: ~D[2023-05-02],
               gap: true
             }
           ]
  end

  # A rate as it was typed, without the zeros its column adds.
  defp plain(list) do
    for row <- list,
        do: Map.update!(row, :newest_rate, &(&1 && Decimal.normalize(&1)))
  end

  test "an instance in euros alone uses no other currency" do
    base_world() |> deposit!("100", ~D[2024-01-02], currency: "EUR")
    put_rate!("USD", ~D[2024-01-02], "1.10")

    assert Coverage.list() == []
  end

  test "a booked currency without a stored rate is a gap" do
    [cash_currency: "NOK"]
    |> base_world()
    |> deposit!("100", ~D[2024-01-02], currency: "NOK")

    assert [%{currency: "NOK", newest_date: nil, gap: true}] = Coverage.list()
  end
end
