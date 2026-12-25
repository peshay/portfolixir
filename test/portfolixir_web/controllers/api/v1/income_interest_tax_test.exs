defmodule PortfolixirWeb.Api.V1.IncomeInterestTaxTest do
  # #1309, D-5 (Sprint 22 plan): Income reads the withheld tax on an interest
  # row as it does on a dividend. The ledger stores an interest booking's
  # net cash in gross_amount and its withheld tax in taxes, exactly as it
  # stores a dividend's; the report used to drop the tax for interest, so
  # its gross, tax and net disagreed with what the ledger holds. Nothing
  # stored changes: the same rows now read gross = net + tax, coupons (an
  # interest booking naming its bond, #928) included. Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.WorldFixtures

  defp book!(world, attrs) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(
          %{
            portfolio_id: world.portfolio.id,
            cash_account_id: world.cash.id,
            currency_code: world.cash.currency_code
          },
          attrs
        )
      )

    tx
  end

  # One EUR year booked alike: a dividend and an account interest row with
  # the same net 73.62 and tax 26.38, a coupon naming its bond (net 36.81,
  # tax 13.19) and an untaxed account interest row (15.00).
  defp eur_world do
    world = WorldFixtures.base_world(name: "Synthetic Interest Book", currency: "EUR")
    payer = WorldFixtures.create_security!(name: "Synthetic Payer", ticker: "SYP")

    bond =
      WorldFixtures.create_security!(
        name: "Synthetic Bond 2030",
        ticker: "SYB",
        asset_class: "bond"
      )

    book!(world, %{
      type: "dividend",
      security_id: payer.id,
      date: ~D[2025-03-14],
      gross_amount: "73.62",
      taxes: "26.38"
    })

    book!(world, %{type: "interest", date: ~D[2025-06-30], gross_amount: "73.62", taxes: "26.38"})

    book!(world, %{
      type: "interest",
      security_id: bond.id,
      date: ~D[2025-09-15],
      gross_amount: "36.81",
      taxes: "13.19"
    })

    book!(world, %{type: "interest", date: ~D[2025-12-31], gross_amount: "15.00"})

    Map.merge(world, %{payer: payer, bond: bond})
  end

  test "the Income page shows the taxed interest row's gross, tax and net", %{conn: conn} do
    eur_world()

    {:ok, view, _html} = live(conn, "/cashflow")

    row =
      view
      |> element("#income-positions tbody tr", "Interest")
      |> render()

    assert row =~ "115.00"
    assert row =~ "26.38"
    assert row =~ "88.62"

    bond_row =
      view
      |> element("#income-positions tbody tr", "Synthetic Bond 2030")
      |> render()

    assert bond_row =~ "50.00"
    assert bond_row =~ "13.19"
    assert bond_row =~ "36.81"
  end
end
