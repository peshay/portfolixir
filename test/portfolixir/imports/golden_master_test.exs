defmodule Portfolixir.Imports.GoldenMasterTest do
  @moduledoc """
  Golden-master regression of the Portfolio Performance import.

  Imports the checked-in synthetic exports, and the two examples of the MCP
  companion's `import_converter` prompt, through the real `Portfolixir.Imports`
  flow and asserts Decimal-exact derived outputs -- cash balances, positions and
  the portfolio valuation -- against figures derived by hand from the files. If
  import, projection, holdings or valuation behaviour drifts, the comparisons
  here fail, never silently rounding the difference away.
  """
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.PPExport, only: [apply!: 2, fixture!: 1, isin: 2, parse!: 2, redrop!: 2]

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
      {account.name, digits(Map.get(balances, account.id, Decimal.new(0)))}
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
      {{depots[depot], securities[security]}, digits(quantity)}
    end)
  end

  defp securities(portfolio) do
    for %{security: %{} = security} <- Ledger.list_transactions_for_portfolio(portfolio.id),
        uniq: true,
        do: security
  end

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

    assert {digits(valuation.total_value), digits(valuation.total_cash)} == {"270", "5017.68"}
    assert digits(valuation.total_with_cash) == "5287.68"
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

  # The example that stands between the markers `name` in the companion's
  # `import_converter` prompt, the format a user's agent writes a converter for.
  defp example!(name) do
    source = File.read!("mcp-server/src/prompts.ts")

    case Regex.run(~r/\/\/ BEGIN #{name}\n[^`]*`(.*?)`;\n\/\/ END #{name}/s, source) do
      [_, body] -> body
      nil -> flunk("the prompt carries no #{name} block")
    end
  end

  # User story (A4, #983):
  # As the operator whose agent wrote a converter from my bank's export,
  # I want the CSV the import_converter prompt teaches to be read without an
  # error and to book the cash the prompt says it books,
  # so that the file I drop is the file I meant, and dropping it twice books
  # nothing twice.
  #
  # Acceptance criteria:
  # - Every row is read, into the kinds the prompt names; the one warning is
  #   the CSV's documented missing ISIN.
  # - Betrag is each row's cash effect: a buy's includes its fees and taxes, a
  #   sell's is net of them, a dividend's is net of the withheld tax; the
  #   example keeps quantity × price consistent with it to the cent.
  # - Applied with every account created, the cash balances and positions are
  #   exact. Applied again, it books nothing.
  test "the import_converter prompt's CSV example: exact cash and positions, booked once", %{
    portfolio: portfolio
  } do
    preview = parse!(example!("PP CSV V1 EXAMPLE"), "converted.csv")
    assert Enum.all?(preview.entries, &(&1.warnings in [[], ["csv-without-isin"]]))

    assert Enum.map(preview.entries, & &1.kind) ==
             ~w(deposit buy buy dividend sell interest fee cash_transfer)

    for %{kind: kind} = entry when kind in ["buy", "sell"] <- preview.entries do
      trade = Decimal.mult(entry.quantity, entry.price)
      costs = Decimal.add(entry.fees, entry.taxes)
      cash = if kind == "buy", do: Decimal.add(trade, costs), else: Decimal.sub(trade, costs)
      assert {entry.source_row, digits(entry.gross_amount)} == {entry.source_row, digits(cash)}
    end

    assert [{"7.36", "2.64"}] =
             for(
               %{kind: "dividend"} = entry <- preview.entries,
               do: {digits(entry.gross_amount), digits(entry.taxes)}
             )

    assert apply!(preview, portfolio).created_transactions == 8

    # 10,000.00 − 3,221.00 − 501.50 + 7.36 + 612.50 + 3.10 − 4.90 − 1,000.00
    assert cash(portfolio) == %{"Example Bank Cash" => "5895.56", "Example Savings" => "1000"}

    # Sample Industrial Corp: 10 bought, 10 sold.
    assert positions(portfolio) ==
             %{{"Example Broker Depot", "Example World Equity Fund"} => "40"}

    redrop!(preview, portfolio)
  end

  # User story (A4, #983):
  # As the operator whose export carries another currency or ISINs,
  # I want the JSON v1 variant the prompt describes to import as well,
  # so that a foreign-currency account and its securities keep what the CSV
  # cannot carry.
  test "the import_converter prompt's JSON example: its currency, its ISIN and exact cash", %{
    portfolio: portfolio
  } do
    preview = parse!(example!("PP JSON V1 EXAMPLE"), "converted.json")

    assert Enum.map(preview.entries, &{&1.kind, &1.currency_code}) == [
             {"deposit", "USD"},
             {"buy", "USD"}
           ]

    assert [%{price: price, security: %{isin: "XXEXAMPLE019"}}] =
             Enum.filter(preview.entries, &(&1.kind == "buy"))

    assert digits(price) == "60"

    assert apply!(preview, portfolio).created_transactions == 2

    assert [%{name: "Example USD Cash", currency_code: "USD"}] =
             Portfolios.list_cash_accounts_for_portfolio(portfolio.id)

    # 2,000.00 − 1,203.00
    assert cash(portfolio) == %{"Example USD Cash" => "797"}
  end
end
