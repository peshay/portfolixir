defmodule Portfolixir.Imports.ApplierSettlementTest do
  # Risk-tier: money (ADR-0036; ADR-0015, ADR-0033, ADR-0053 §1). The three
  # settlement legs an apply stores on a trade across currencies, and the rows
  # it refuses because their currencies do not fit. The importer books through
  # the validator the API and the booking form share.
  #
  # All figures are synthetic (the ADR-0033 fixture family): 1 EUR = 1.25 USD
  # and 0.90 CHF from 2026-01-15 on, 1.60 USD from 2026-02-15 on, and no rate
  # before.
  #
  # async: false: the rate days are shared with other tests, and two inserts
  # of one rate wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.PPExport

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, cash!: 3, create_security!: 1, put_quote!: 3, put_rate!: 3]

  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  @usd %{"name" => "Imported US Equity", "isin" => "US0000000002", "currency" => "USD"}
  @eur %{"name" => "Imported EU Equity", "isin" => isin("DE", 1), "currency" => "EUR"}

  setup do
    put_rate!("USD", ~D[2026-01-15], "1.25")
    put_rate!("USD", ~D[2026-02-15], "1.60")
    put_rate!("CHF", ~D[2026-01-15], "0.90")
    usd = create_security!(name: @usd["name"], isin: @usd["isin"], currency: "USD", ticker: "IUS")
    %{portfolio: base_world().portfolio, usd: usd}
  end

  defp file(rows), do: rows |> json() |> parse!()

  # A purchase of `security`, in EUR unless `fields` say otherwise.
  defp buy(date, security, units, fields \\ %{}),
    do: purchase({"PP Depot", "PP Cash"}, security, units, date, fields)

  # The stored booking of `date` as {cash, settled in the account's currency,
  # traded in the security's, settled for one unit of it}.
  defp legs(portfolio, date) do
    [booking] =
      Enum.filter(
        Ledger.list_transactions_for_portfolio(portfolio.id),
        &(Date.to_iso8601(&1.date) == date)
      )

    {digits(booking.gross_amount), digits(booking.settlement_amount),
     digits(booking.security_amount), digits(booking.settlement_fx_rate)}
  end

  # User story (ADR-0033; #569, #395):
  # As a maintainer importing an export that books a USD security's trades in
  # euros,
  # I want the settlement legs stored with the trade, read from its cash net
  # of fees and taxes and the rate stored for its day,
  # so that the cost fold carries an honest pair and looks no rate up later.
  # Without a rate the legs stay empty instead of guessed, and a trade in one
  # currency has none.
  test "a trade across currencies stores its legs from its cash and its day's rate",
       %{portfolio: portfolio} do
    fee = %{"units" => [%{"type" => "FEE", "amount" => num("4.95")}]}
    sale = %{"type" => "SALE"}

    rows = [
      {"no rate stored for the day", buy("2026-01-14", @usd, {"10", "800.00"}),
       {"800", nil, nil, nil}},
      {"a buy", buy("2026-01-15", @usd, {"10", "800.00"}), {"800", "800", "1000", "0.8"}},
      {"a buy with a fee", buy("2026-01-16", @usd, {"13", "805.03"}, fee),
       {"805.03", "800.08", "1000.1", "0.8"}},
      {"a sale after the rate moved", buy("2026-03-01", @usd, {"5", "400.00"}, sale),
       {"400", "400", "640", "0.625"}},
      {"one currency", buy("2026-03-02", @eur, {"10", "800.00"}), {"800", nil, nil, nil}}
    ]

    apply!(file(for {_what, row, _legs} <- rows, do: row), portfolio)

    for {what, row, expected} <- rows do
      assert {what, legs(portfolio, row["date"])} == {what, expected}
    end
  end

  # User story (ADR-0015, amendment of 2026-10-09, point 6):
  # As the operator who imported a dollar share before a rate was stored for
  # its day, and whose export writes the row a minute later since,
  # I want the row recognised once the rate is there,
  # so that the legs it would carry now never book the purchase twice.
  test "a booking stored without its legs is found after the rate came",
       %{portfolio: portfolio} do
    row = buy("2026-01-14", @usd, {"10", "800.00"}, %{"time" => "10:30"})
    apply!(file([row]), portfolio)
    assert legs(portfolio, "2026-01-14") == {"800", nil, nil, nil}

    put_rate!("USD", ~D[2026-01-14], "1.25")

    assert redrop!(file([%{row | "time" => "10:31"}]), portfolio) == %{1 => :economics}
  end

  # User story (ADR-0053 §1 meets ADR-0033):
  # As a maintainer importing a CSV that buys a USD security against a euro
  # account,
  # I want the legs read off the cash the row books, its Gesamtpreis, net of
  # fees and taxes,
  # so that the trade amount is the file's Betrag, not its shares at a Kurs
  # the export rounds (13 × 61.54 = 800.02).
  test "a CSV buy settles on its Gesamtpreis net of fees and taxes",
       %{portfolio: portfolio, usd: usd} do
    preview =
      parse!(
        csv([
          "2026-01-15 10:00:00;Kauf;Imported US Equity;13;61,54;800,08;4,95;1,05;806,08;PP Depot;PP Cash;;"
        ]),
        "pp.csv"
      )

    # The CSV carries no currency, so the preview's choice names the USD
    # security, as the operator makes it.
    %{resolutions: [%{key: key}]} = Imports.resolve_securities(preview)

    assert {{:ok, _result}, %{bookings: 1}} =
             attempt(preview, %{
               portfolio_id: portfolio.id,
               security_mappings: %{key => {:existing, usd.id}}
             })

    assert legs(portfolio, "2026-01-15") == {"806.08", "800.08", "1000.1", "0.8"}
  end

  # User story (a delivery row without a price moves quantity at zero cost,
  # docs/handbook/imports.md):
  # As a maintainer importing a JSON export that delivers shares of a USD
  # security into a euro depot,
  # I want the position to keep the cost and the gain of its buy,
  # so that a delivery, which a JSON row never prices, does not blank it.
  test "a JSON delivery booked in EUR leaves the USD position's cost and gain",
       %{portfolio: portfolio, usd: usd} do
    put_quote!(usd, ~D[2026-02-02], "110.00")

    delivery = %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => "PP Depot",
      "date" => "2026-02-02",
      "currency" => "EUR",
      "amount" => num("170.00"),
      "shares" => num("2"),
      "security" => @usd
    }

    apply!(file([buy("2026-01-15", @usd, {"10", "800.00"}), delivery]), portfolio)

    assert [stored] =
             portfolio.id
             |> Ledger.list_transactions_for_portfolio()
             |> Enum.filter(&(&1.type == "inbound_delivery"))

    assert {stored.currency_code, stored.price, stored.security_amount} == {"EUR", nil, nil}

    # 10 for 1,000 USD and 2 for nothing, at a close of 110 USD.
    assert [holding] = Ledger.holdings_for_portfolio(portfolio.id)

    assert {digits(holding.quantity), digits(holding.cost_basis),
            digits(holding.unrealized_pnl_abs)} == {"12", "1000", "320"}
  end

  # User story (#1199, #1490 N-02, #388; the ADR-0015 amendment of 2026-10-09;
  # H53, the ADR-0050 amendment of the same day, point 2):
  # As the operator importing into accounts that exist, or that the file opens,
  # I want a row whose currencies do not fit refused by its row, nothing of
  # the file booked, and the preview's dry run to stop on the same row,
  # so that no amount is booked in a currency it is not in, and the preview
  # counts no row on a run the apply would not finish.
  #
  # Each file holds the stored buy again at another time, which a finished dry
  # run counts under `economics`; one that stops leaves it `new`.
  test "a row whose currencies do not fit is refused by its row, in the dry run as in the apply",
       %{portfolio: portfolio} do
    apply!(file([buy("2026-01-15", @usd, {"10", "800.00"})]), portfolio)
    cash!(portfolio, "Dollar Konto", "USD")
    assert %{"PP Cash" => "EUR"} = currencies()

    moved = buy("2026-01-15", @usd, {"10", "800.00"}, %{"time" => "10:30"})
    assert counted(file([moved]), portfolio) == %{economics: 1}

    in_dollars = &deposit(&1, "20.00", "2026-01-16", %{"currency" => "USD"})

    transfer = %{
      "type" => "CASH_TRANSFER",
      "account" => "Dollar Konto",
      "otherAccount" => "PP Cash",
      "date" => "2026-03-02",
      "currency" => "EUR",
      "amount" => num("100.00")
    }

    no_rate = %{settlement_fx_rate: ["is required for a cross-currency settlement"]}

    files = [
      {"a trade in neither its security's currency nor its account's",
       [buy("2026-01-15", @usd, {"8", "720.00"}, %{"currency" => "CHF"})],
       %{
         currency_code: [
           "must be USD (the security's currency) or EUR (the cash account's)"
         ]
       }},
      {"a deposit in another currency than its account's", [in_dollars.("PP Cash")], no_rate},
      {"a deposit in another currency than the account the file opens for it",
       [deposit("PP Savings", "50.00", "2026-01-16"), in_dollars.("PP Savings")], no_rate},
      {"a transfer between accounts of two currencies", [transfer],
       %{
         cash_account_id: [
           "holds USD and the receiving account EUR: a cash transfer moves one amount " <>
             "between two accounts of one currency"
         ]
       }}
    ]

    for {what, rows, errors} <- files do
      preview = file([moved | rows])
      last = length(rows) + 1
      {answer, wrote} = attempt(preview, %{portfolio_id: portfolio.id})

      assert {:error, %{row: ^last, reason: {:insert_failed, changeset}}} = answer, what
      assert {what, errors_on(changeset)} == {what, errors}
      assert {what, wrote} == {what, %{}}
      assert {what, counted(preview, portfolio)} == {what, %{new: last}}
    end
  end

  defp currencies, do: Map.new(Portfolios.list_cash_accounts(), &{&1.name, &1.currency_code})

  defp counted(preview, portfolio) do
    %{total: total} = Imports.reimport_counts(preview, portfolio_id: portfolio.id)
    Map.reject(total, fn {_layer, rows} -> rows == 0 end)
  end
end
