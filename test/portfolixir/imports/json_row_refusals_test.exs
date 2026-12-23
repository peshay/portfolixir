defmodule Portfolixir.Imports.JsonRowRefusalsTest do
  # Sprint 22 R3 (risk tier: import idempotency, ADR-0036). JSON v1 rows the
  # parser used to let through, each now refused at the preview with its
  # reason named, while the rest of the file previews and books: a `time` it
  # cannot read (#1306), a kind that needs a security without one (#1305), a
  # cash row with a negative `amount` (#1307), a row without the account or
  # depot it books on (#1044), and a row that moves shares without a positive
  # number of them, or at a price below 0. ADR-0053's notes of 2026-11-01 and
  # 2026-12-22 list them among its refusals.
  #
  # Every name and amount is synthetic.
  #
  # async: false — the applier's after-commit enrichment runs in a task that
  # needs the shared sandbox connection.
  use Portfolixir.DataCase, async: false

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  defp target(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end

  defp parse!(transactions) do
    body = ~s({"version": 1, "transactions": [#{Enum.join(transactions, ",\n")}]})
    {:ok, preview} = PortfolioPerformance.parse(body, filename: "refusals.json")
    preview
  end

  defp apply!(preview, portfolio) do
    {:ok, _result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    Ledger.list_transactions_for_portfolio(portfolio.id)
  end

  defp booked(transactions, type), do: Enum.filter(transactions, &(&1.type == type))

  @deposit ~s({"type": "DEPOSIT", "account": "Test-Cash", "date": "2025-03-01",
    "currency": "EUR", "amount": "1000.00"})

  defp removal(time),
    do: ~s({"type": "REMOVAL", "account": "Test-Cash", "date": "2025-03-03",
      "time": #{time}, "currency": "EUR", "amount": "25.00"})

  # User story (#1306):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a row whose time of day the parser cannot read named as that
  # row's error, with the forms it reads,
  # so that two same-day rows whose times were both dropped never fold into
  # one booking, the second counted as already imported.
  #
  # Acceptance criteria:
  # - Two removals of 25.00 on 2025-03-03 that differ only in their
  #   unreadable times ("9:15 AM", "2025-03-03T09:45") are two row errors,
  #   "unreadable time “9:15 AM”: use HH:MM or HH:MM:SS — row not imported",
  #   and neither is an entry.
  # - The apply books the deposit alone: Test-Cash 1000.00, no removal.
  # - The same two removals at "09:15" and "09:45:30" book twice, 25.00
  #   each.
  # - A blank time is no time, as an absent one is; a time that is not a
  #   string is unreadable too.
  test "an unreadable time is a row error, so two rows differing only in it never fold into one" do
    preview = parse!([@deposit, removal(~s("9:15 AM")), removal(~s("2025-03-03T09:45"))])

    assert Enum.map(preview.entries, & &1.kind) == ["deposit"]

    assert preview.errors == [
             %{
               row: 2,
               message: "unreadable time “9:15 AM”: use HH:MM or HH:MM:SS — row not imported"
             },
             %{
               row: 3,
               message:
                 "unreadable time “2025-03-03T09:45”: use HH:MM or HH:MM:SS — row not imported"
             }
           ]

    unreadable = apply!(preview, target("Unreadable"))
    assert booked(unreadable, "removal") == []
    assert [deposit] = booked(unreadable, "deposit")
    assert Decimal.equal?(deposit.gross_amount, Decimal.new("1000.00"))

    readable = parse!([@deposit, removal(~s("09:15")), removal(~s("09:45:30"))])
    assert readable.errors == []
    assert Enum.map(readable.entries, & &1.time) == [nil, ~T[09:15:00], ~T[09:45:30]]

    removals = readable |> apply!(target("Readable")) |> booked("removal")
    assert length(removals) == 2
    assert Enum.all?(removals, &Decimal.equal?(&1.gross_amount, Decimal.new("25.00")))

    blank = parse!([removal(~s("  ")), removal("null"), removal("915")])
    assert Enum.map(blank.entries, & &1.time) == [nil, nil]

    assert blank.errors == [
             %{row: 3, message: "unreadable time “915”: use HH:MM or HH:MM:SS — row not imported"}
           ]
  end

  @arbolia ~s("security": {"name": "Arbolia Inc.", "isin": "DE000ACME016", "currency": "EUR"})

  # User story (#1305):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a row of a kind that books on a security, but names none, named
  # as that row's error,
  # so that the preview never looks clean while the confirm then refuses
  # the whole file on "Security can't be blank".
  #
  # Acceptance criteria:
  # - A dividend of 12.50 without a `security` is "dividend without a
  #   security — row not imported"; a purchase, a sale, a delivery either
  #   way and a security transfer read the same in their own words.
  # - An interest payment, a fee or a tax without a security is no such
  #   row: it previews.
  # - The file's other rows book: the deposit of 1000.00, the purchase of
  #   10 Arbolia Inc. for 100.00, the interest of 12.50, the fee and the tax
  #   of 12.50 each; Test-Cash ends at 887.50.
  test "a row of a kind that books on a security, but names none, is a row error" do
    no_security = fn type, extra ->
      ~s({"type": "#{type}", "account": "Test-Cash", "portfolio": "Test-Depot",
        "date": "2025-03-04", "currency": "EUR", "amount": "12.50"#{extra}})
    end

    preview =
      parse!([
        @deposit,
        ~s({"type": "PURCHASE", "account": "Test-Cash", "portfolio": "Test-Depot",
          "date": "2025-03-02", "currency": "EUR", "amount": "100.00", "shares": "10",
          #{@arbolia}}),
        no_security.("DIVIDEND", ""),
        no_security.("PURCHASE", ~s(, "shares": "1")),
        no_security.("SALE", ~s(, "shares": "1")),
        no_security.("INBOUND_DELIVERY", ~s(, "shares": "1")),
        no_security.("OUTBOUND_DELIVERY", ~s(, "shares": "1")),
        no_security.("SECURITY_TRANSFER", ~s(, "shares": "1", "otherPortfolio": "Depot-2")),
        no_security.("INTEREST", ""),
        no_security.("FEE", ""),
        no_security.("TAX", "")
      ])

    assert preview.errors == [
             %{row: 3, message: "dividend without a security — row not imported"},
             %{row: 4, message: "purchase without a security — row not imported"},
             %{row: 5, message: "sale without a security — row not imported"},
             %{row: 6, message: "inbound delivery without a security — row not imported"},
             %{row: 7, message: "outbound delivery without a security — row not imported"},
             %{row: 8, message: "security transfer without a security — row not imported"}
           ]

    assert Enum.map(preview.entries, & &1.kind) == ~w(deposit buy interest fee tax)

    transactions = apply!(preview, portfolio = target("No security"))
    assert [buy] = booked(transactions, "buy")
    assert Decimal.equal?(buy.quantity, Decimal.new("10"))

    [cash] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
    balance = Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(cash.id)
    assert Decimal.equal?(balance, Decimal.new("887.50"))
  end

  # User story (#1044, every other kind):
  # As the operator dropping a JSON v1 file a converter wrote,
  # I want a row that names no account or no depot its kind books on named
  # as that row's error,
  # so that the confirm books the rest of the file instead of refusing all of
  # it on "Cash account can't be blank".
  #
  # Acceptance criteria:
  # - Of a deposit of 1000.00, a purchase of 10 Arbolia Inc. for 100.00 and
  #   one row of every kind without the `account` or the `portfolio` it books
  #   on, the deposit and the purchase book, Test-Cash ends at 900.00, and
  #   each other row is a row error.
  # - The apply skips nothing: every row it is given books.
  test "a row that names no account or depot its kind books on leaves the rest to book" do
    purchase =
      ~s({"type": "PURCHASE", "account": "Test-Cash", "portfolio": "Test-Depot",
        "date": "2025-03-02", "currency": "EUR", "amount": "100.00", "shares": "10",
        #{@arbolia}})

    incomplete = fn type, names ->
      ~s({"type": "#{type}", #{names}, "date": "2025-03-04", "currency": "EUR",
        "amount": "12.50", "shares": "1", #{@arbolia}})
    end

    without_account =
      for type <- ~w(PURCHASE SALE DIVIDEND INTEREST DEPOSIT REMOVAL FEE TAX TAX_REFUND
                     CASH_TRANSFER),
          do: incomplete.(type, ~s("portfolio": "Test-Depot", "otherAccount": "Test-Savings"))

    without_depot =
      for type <- ~w(PURCHASE SALE INBOUND_DELIVERY OUTBOUND_DELIVERY SECURITY_TRANSFER),
          do: incomplete.(type, ~s("account": "Test-Cash", "otherPortfolio": "Depot-2"))

    preview = parse!([@deposit, purchase] ++ without_account ++ without_depot)

    assert Enum.map(preview.entries, & &1.kind) == ~w(deposit buy)
    assert Enum.map(preview.errors, & &1.row) == Enum.to_list(3..17)

    portfolio = target("No account")
    assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert result.skipped_entries == []

    assert [cash] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
    balance = Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(cash.id)
    assert Decimal.equal?(balance, Decimal.new("900.00"))
  end

  # User story (a row's share count and price):
  # As the operator dropping a JSON v1 file a converter wrote,
  # I want a row that moves shares without a positive number of them, and a
  # purchase whose `amount` is below its own fees and taxes, named as that
  # row's error,
  # so that the confirm books the rest of the file instead of refusing all of
  # it on "quantity must be greater than 0" or "price must be greater than or
  # equal to 0".
  #
  # Acceptance criteria:
  # - A purchase, a sale, a delivery either way and a security transfer whose
  #   `shares` are 0, below 0, absent, or 0 once rounded to the twelve
  #   decimals the ledger keeps, are each "buy without a quantity above 0 —
  #   row not imported", each kind in its own words, in German "Kauf ohne
  #   Stückzahl über 0 — Zeile nicht übernommen".
  # - A purchase of 5.00 with a fee of 9.90 is "purchase with an amount of
  #   5.00, less than its fees and taxes of 9.90: the amount is the cash paid,
  #   fees and taxes included — row not imported"; a tax refund inside the row
  #   counts against them. A view that hides amounts hides both figures.
  # - A purchase whose `amount` is its fee alone books at a price of 0, and a
  #   dividend, which moves no shares, books without `shares`.
  # - Of a deposit of 1000.00, a purchase of 10 Arbolia Inc. for 100.00, that
  #   purchase of a fee of 3.00, a dividend of 12.50 and one of each refused
  #   row, the four book: Test-Cash ends at 909.50, and the apply skips
  #   nothing.
  describe "a row that moves shares, but not a positive number of them at a price of 0 or more" do
    defp share_row(type, fields) do
      ~s({"type": "#{type}", "account": "Test-Cash", "portfolio": "Test-Depot",
        "otherPortfolio": "Depot-2", "date": "2025-03-04", "currency": "EUR",
        #{fields}, #{@arbolia}})
    end

    defp fee_and_tax(fee, tax),
      do: ~s("units": [{"type": "FEE", "amount": "#{fee}"}, {"type": "TAX", "amount": "#{tax}"}])

    @no_shares [
      ~s("shares": "0"),
      ~s("shares": "-5"),
      ~s("shares": "0.0000000000004"),
      ~s("note": "no shares at all")
    ]

    test "leaves the rest of the file to book" do
      sound = [
        @deposit,
        share_row("PURCHASE", ~s("amount": "100.00", "shares": "10")),
        share_row("PURCHASE", ~s("amount": "3.00", "shares": "1", #{fee_and_tax("3.00", "0")})),
        share_row("DIVIDEND", ~s("amount": "12.50"))
      ]

      without_shares =
        for type <- ~w(PURCHASE SALE INBOUND_DELIVERY OUTBOUND_DELIVERY SECURITY_TRANSFER),
            shares <- @no_shares,
            do: share_row(type, ~s("amount": "50.00", #{shares}))

      below_its_fees =
        share_row("PURCHASE", ~s("amount": "5.00", "shares": "1", #{fee_and_tax("9.90", "0")}))

      preview = parse!(sound ++ without_shares ++ [below_its_fees])

      portfolio = target("Shares")
      assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
      assert result.skipped_entries == []

      assert Enum.map(preview.entries, & &1.kind) == ~w(deposit buy buy dividend)
      assert Enum.map(preview.errors, & &1.row) == Enum.to_list(5..25)

      assert [cash] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
      balance = Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(cash.id)
      assert Decimal.equal?(balance, Decimal.new("909.50"))

      buys = portfolio.id |> Ledger.list_transactions_for_portfolio() |> booked("buy")

      assert buys |> Enum.map(&{Decimal.to_string(&1.quantity), &1.price}) |> Enum.sort() ==
               [
                 {"1.000000000000", Decimal.new("0.000000")},
                 {"10.000000000000", Decimal.new("10.000000")}
               ]
    end

    for {type, kind, german} <- [
          {"PURCHASE", "buy", "Kauf"},
          {"SALE", "sell", "Verkauf"},
          {"INBOUND_DELIVERY", "inbound delivery", "Einlieferung"},
          {"OUTBOUND_DELIVERY", "outbound delivery", "Auslieferung"},
          {"SECURITY_TRANSFER", "transfer", "Umbuchung"}
        ] do
      test "names a #{type} without a quantity above 0 as its row's error" do
        rows =
          for shares <- @no_shares, do: share_row(unquote(type), ~s("amount": "50.00", #{shares}))

        message = "#{unquote(kind)} without a quantity above 0 — row not imported"

        assert %{entries: [], errors: errors} = parse!(rows)
        assert errors == for(row <- 1..4, do: %{row: row, message: message})

        german = Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> parse!(rows) end)

        assert Enum.map(german.errors, & &1.message) ==
                 List.duplicate(
                   "#{unquote(german)} ohne Stückzahl über 0 — Zeile nicht übernommen",
                   4
                 )
      end
    end

    test "names a purchase below its fees and taxes with both figures" do
      rows = [
        share_row("PURCHASE", ~s("amount": "5.00", "shares": "1", #{fee_and_tax("9.90", "0")})),
        share_row("PURCHASE", ~s("amount": "1005", "shares": "2", #{fee_and_tax("1000", "7.5")})),
        # A tax refund of 4.00 inside the row leaves 5.90 of the fee of 9.90.
        share_row(
          "PURCHASE",
          ~s("amount": "5.00", "shares": "1", #{fee_and_tax("9.90", "-4.00")})
        )
      ]

      preview = parse!(rows)
      assert preview.entries == []

      assert Enum.map(preview.errors, & &1.message) == [
               "purchase with an amount of 5.00, less than its fees and taxes of 9.90: the amount is the cash paid, fees and taxes included — row not imported",
               "purchase with an amount of 1,005.00, less than its fees and taxes of 1,007.50: the amount is the cash paid, fees and taxes included — row not imported",
               "purchase with an amount of 5.00, less than its fees and taxes of 5.90: the amount is the cash paid, fees and taxes included — row not imported"
             ]

      assert preview.figures == %{
               1 => ["5.00", "9.90"],
               2 => ["1,005.00", "1,007.50"],
               3 => ["5.00", "5.90"]
             }

      german = Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> parse!(rows) end)

      assert Enum.at(german.errors, 1).message ==
               "Kauf mit einem Betrag von 1.005,00, weniger als seine Gebühren und Steuern von 1.007,50: Der Betrag ist das gezahlte Geld einschließlich Gebühren und Steuern — Zeile nicht übernommen"
    end
  end

  # User story (a cash figure the ledger rounds to 0):
  # As the operator dropping a JSON v1 file a converter wrote with binary
  # floats,
  # I want the residue such a converter leaves read as the 0 it stands for,
  # so that it never makes the confirm refuse the whole file on "gross amount
  # must be greater than 0".
  #
  # Acceptance criteria:
  # - A purchase of 10 Arbolia Inc. for 100.00 with a TAX unit of -2.2e-16,
  #   and a delivery with one of -0.0000004, book without a tax refund: the
  #   ledger keeps six decimals, so there is none to split off. A FEE unit of
  #   -2.2e-16 on that purchase is no fee refund either.
  # - A fee of 0.0000004 is skipped as a fee of 0 is; an interest payment of
  #   0.0000004 is the row error a credit of 0 is.
  # - Test-Cash ends at 900.00: 1000.00 less 100.00.
  test "a cash figure that rounds to 0 is read as 0, and the rest of the file books" do
    units = fn tax, fee ->
      ~s("units": [{"type": "TAX", "amount": #{tax}}, {"type": "FEE", "amount": #{fee}}])
    end

    preview =
      parse!([
        @deposit,
        share_row(
          "PURCHASE",
          ~s("amount": "100.00", "shares": "10", #{units.("-2.2e-16", "-2.2e-16")})
        ),
        share_row("INBOUND_DELIVERY", ~s("shares": "2", #{units.("-0.0000004", "0")})),
        ~s({"type": "FEE", "account": "Test-Cash", "date": "2025-03-04", "currency": "EUR",
          "amount": "0.0000004"}),
        ~s({"type": "INTEREST", "account": "Test-Cash", "date": "2025-03-04",
          "currency": "EUR", "amount": "0.0000004"})
      ])

    portfolio = target("Rounds to 0")
    assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})

    assert Enum.map(preview.entries, &{&1.kind, &1.companion_entries}) ==
             [{"deposit", []}, {"buy", []}, {"inbound_delivery", []}, {"fee", []}]

    assert preview.errors == [
             %{
               row: 5,
               message:
                 "booking with Gesamtpreis 0.00: nothing would remain for the booking — row not imported. Enter the booking by hand."
             }
           ]

    assert result.created_transactions == 3

    assert result.skipped_entries == [
             %{row: 4, reason: "skipped: zero or missing gross_amount for fee"}
           ]

    assert [cash] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
    balance = Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(cash.id)
    assert Decimal.equal?(balance, Decimal.new("900.00"))
  end

  # User story (#1307):
  # As the operator dropping a Portfolio Performance JSON export,
  # I want a cash row with a negative `amount` named at the preview with
  # its real reason,
  # so that I learn to give the magnitude, instead of a silent preview and
  # an apply that skips the row as having no amount.
  #
  # Acceptance criteria:
  # - A removal of "-10.00" is "removal with a negative amount (-10.00):
  #   give the magnitude; the kind carries the sign — row not imported";
  #   a deposit, a sale and a transfer read the same in their own words.
  # - In German: "Entnahme mit negativem Betrag (-10,00): den Betrag ohne
  #   Vorzeichen angeben, die Art trägt es — Zeile nicht übernommen".
  # - The deposit of 1000.00 and a removal of 10.00 book; Test-Cash ends at
  #   990.00, and the apply skips nothing.
  test "a cash row with a negative amount is named at the preview with its reason" do
    negative = fn type, extra ->
      ~s({"type": "#{type}", "account": "Test-Cash", "portfolio": "Test-Depot",
        "date": "2025-03-05", "currency": "EUR", "amount": "-10.00"#{extra}})
    end

    rows = [
      @deposit,
      negative.("REMOVAL", ""),
      negative.("DEPOSIT", ""),
      negative.("SALE", ~s(, "shares": "1", #{@arbolia})),
      negative.("CASH_TRANSFER", ~s(, "otherAccount": "Test-Savings")),
      ~s({"type": "REMOVAL", "account": "Test-Cash", "date": "2025-03-05",
        "currency": "EUR", "amount": "10.00"})
    ]

    preview = parse!(rows)

    assert preview.errors == [
             %{
               row: 2,
               message:
                 "removal with a negative amount (-10.00): give the magnitude; the kind carries the sign — row not imported"
             },
             %{
               row: 3,
               message:
                 "deposit with a negative amount (-10.00): give the magnitude; the kind carries the sign — row not imported"
             },
             %{
               row: 4,
               message:
                 "sale with a negative amount (-10.00): give the magnitude; the kind carries the sign — row not imported"
             },
             %{
               row: 5,
               message:
                 "transfer with a negative amount (-10.00): give the magnitude; the kind carries the sign — row not imported"
             }
           ]

    assert preview.refused_credits == []
    assert Enum.map(preview.entries, & &1.kind) == ~w(deposit removal)

    german =
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        parse!([negative.("REMOVAL", "")])
      end)

    assert german.errors == [
             %{
               row: 1,
               message:
                 "Entnahme mit negativem Betrag (-10,00): den Betrag ohne Vorzeichen angeben, die Art trägt es — Zeile nicht übernommen"
             }
           ]

    {:ok, result} = Imports.apply(preview, %{portfolio_id: (portfolio = target("Negative")).id})
    assert result.skipped_entries == []

    [cash] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
    balance = Ledger.cash_balances(portfolio_id: portfolio.id) |> Map.fetch!(cash.id)
    assert Decimal.equal?(balance, Decimal.new("990.00"))
  end
end
