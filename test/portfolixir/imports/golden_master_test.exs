defmodule Portfolixir.Imports.GoldenMasterTest do
  @moduledoc """
  Golden-master regression of the Portfolio Performance import.

  Imports the checked-in synthetic exports through the real `Portfolixir.Imports`
  flow and asserts Decimal-exact derived outputs -- cash balances, positions and
  the portfolio valuation -- against figures derived by hand from the files. If
  import, projection, holdings or valuation behaviour drifts, the comparisons
  here fail, never silently rounding the difference away.
  """
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport, only: [apply!: 2, fixture!: 1, isin: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Valuation

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Golden target",
        base_currency_code: "EUR"
      })

    %{portfolio: portfolio}
  end

  # Imports the export `name`. Its two securities get ISINs no other test
  # stores, since two open inserts of one ISIN wait for each other.
  defp import!(name, portfolio) do
    body =
      fixture!(name)
      |> String.replace("USEXMPL10014", isin("XM", 1))
      |> String.replace("IEEXMPL20018", isin("XM", 2))

    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: name)
    apply!(preview, portfolio)
  end

  # Every cash account's balance by name, an account without a booking at 0.
  defp cash(portfolio) do
    balances = Ledger.cash_balances(portfolio_id: portfolio.id)

    Map.new(Portfolios.list_cash_accounts_for_portfolio(portfolio.id), fn account ->
      {account.name, exact(Map.get(balances, account.id, Decimal.new(0)))}
    end)
  end

  # Every open position by its depot's and its security's name.
  defp positions(portfolio) do
    depots =
      Map.new(Portfolios.list_securities_accounts_for_portfolio(portfolio.id), &{&1.id, &1.name})

    securities = Map.new(securities(portfolio), &{&1.id, &1.name})

    portfolio.id
    |> Ledger.positions_for_portfolio()
    |> Map.new(fn {{depot, security}, quantity} ->
      {{depots[depot], securities[security]}, exact(quantity)}
    end)
  end

  defp securities(portfolio) do
    for %{security: %{} = security} <- Ledger.list_transactions_for_portfolio(portfolio.id),
        uniq: true,
        do: security
  end

  defp exact(value), do: value |> Decimal.normalize() |> Decimal.to_string(:normal)

  # User story:
  # As a local portfolio maintainer importing my Portfolio Performance history,
  # I want a golden-master test that imports a known synthetic export and pins
  # the exact derived cash balances, positions and valuation,
  # so that any future change which silently alters import maths is caught by an
  # exact Decimal comparison rather than slipping through.
  #
  # Acceptance criteria:
  # - Importing sample.json yields the exact expected balance of each account.
  # - It yields the exact expected position of each depot, with Arbolia netted
  #   to zero (dropped) and Examplia World ending in Test-Depot-2.
  # - The portfolio valuation (cash + a priced position) is Decimal-exact.
  test "sample.json: exact cash, positions and valuation", %{portfolio: portfolio} do
    import!("sample.json", portfolio)

    # Test-Cash legs (all EUR, signs from Portfolixir.Ledger.Projection):
    #   buy            -1502.50
    #   sell           +1800.00
    #   dividend          +9.13
    #   interest          +4.55
    #   deposit        +5000.00
    #   removal         -250.00
    #   fee               -8.50
    #   tax              -50.00
    #   tax_refund       +15.00
    #   cash_transfer  -1000.00
    #   => 4017.68
    # Test-Cash-2: only the inbound leg of the cash transfer.
    assert cash(portfolio) == %{"Test-Cash" => "4017.68", "Test-Cash-2" => "1000"}

    # Arbolia: buy 10, sell 10 => 0, dropped from the positions.
    # Examplia World: inbound 5, outbound 2 => 3 in Test-Depot, then a transfer
    # of the 3 to Test-Depot-2 => Test-Depot 0 (dropped).
    world = "iShares Core Examplia World UCITS ETF"
    assert positions(portfolio) == %{{"Test-Depot-2", world} => "3"}

    # 3 at 90.00 = 270.00, in the base currency; cash 4017.68 + 1000.00.
    [%{id: id}] = Enum.filter(securities(portfolio), &(&1.isin == isin("XM", 2)))
    valuation = Valuation.for_portfolio(portfolio.id, prices: %{id => Decimal.new("90.00")})

    assert {exact(valuation.total_value), exact(valuation.total_cash)} == {"270", "5017.68"}
    assert exact(valuation.total_with_cash) == "5287.68"
    assert valuation.unvalued_count == 0
  end

  # User story:
  # As a maintainer who exported the same history as CSV instead of JSON,
  # I want the CSV import to produce the identical derived cash balances and
  # positions as the JSON import,
  # so that the chosen export format never changes my books.
  #
  # Acceptance criteria:
  # - Importing sample.csv yields the same exact cash balances and the same
  #   exact positions as sample.json.
  #
  # ADR-0053 §7, K1: sample.csv is the shape Portfolio Performance writes for
  # sample.json's history. Kurs and Betrag are PP's gross values, Gesamtpreis
  # the cash, Gesamtpreis = Betrag ∓ (Gebühren + Steuern) to the cent:
  #   Kauf       Kurs 150,00  Betrag 1.500,00  + 2,50          = 1.502,50
  #   Verkauf    Kurs 181,45  Betrag 1.814,50  − 2,50 − 12,00  = 1.800,00
  #   Dividende               Betrag    11,54  − 2,41          =     9,13
  #   Zinsen                  Betrag     5,75  − 1,20          =     4,55
  # Each row books its Gesamtpreis, so Test-Cash equals the JSON file's
  # 4017.68. Booking the Betrag instead gives 4038.29.
  test "sample.csv: the same cash and positions as sample.json", %{portfolio: portfolio} do
    import!("sample.csv", portfolio)

    assert cash(portfolio) == %{"Test-Cash" => "4017.68", "Test-Cash-2" => "1000"}

    world = "iShares Core Examplia World UCITS ETF"
    assert positions(portfolio) == %{{"Test-Depot-2", world} => "3"}
  end

  # User story:
  # As a maintainer whose Portfolio Performance CSV moves money and shares
  # between my own accounts and depots,
  # I want every transfer in the file to land once, in the direction it
  # moved, whichever export shape carried it,
  # so that no transfer books twice, none books reversed, and none turns a
  # depot into a cash account.
  #
  # Acceptance criteria (#1023):
  # - transfers.csv carries both sides of one cash transfer, a receiving side
  #   alone, and a depot transfer in the shape PP's "All transactions" export
  #   writes it ("Umbuchung (Ausgang)" with the security).
  # - Cash balances and depot positions are Decimal-exact, and the import
  #   creates no cash account named after a depot.
  test "transfers.csv: every transfer lands once, in the direction it moved", %{
    portfolio: portfolio
  } do
    import!("transfers.csv", portfolio)

    # Example-Cash:   +5000.00 deposit, -500.00 buy,
    #                 -1000.00 to Example-Cash-2 (both sides in the file, booked once),
    #                 +300.00 from Example-Cash-2 (the receiving side alone)
    # Example-Cash-2: -100.00 buy, +1000.00, -300.00
    assert cash(portfolio) == %{"Example-Cash" => "3800", "Example-Cash-2" => "600"}

    # Example-Depot:   10 bought, 4 transferred out.
    # Example-Depot-2: 2 bought, 4 transferred in.
    fund = "Example World Fund"

    assert positions(portfolio) == %{
             {"Example-Depot", fund} => "6",
             {"Example-Depot-2", fund} => "6"
           }
  end
end
