defmodule Portfolixir.Imports.PreviewAmountsTest do
  # Sprint 35 P3 (the security triage of 2026-11-11, N-03's second half and
  # its D-3; #1491, #1534; board `ux-design-2026-12-04-sprint35/01`, variant
  # A; risk tier, import idempotency): the preview's dry run says what the
  # confirm books, per kind and currency and per cash account, from the rows
  # it would write. The pin here is the equality the board rests on: the
  # preview's sums are the ledger's cash moved by the confirm, exactly. The
  # page that shows them is `PortfolixirWeb.ImportsPreviewAmountsLiveTest`.
  # Every name, amount and identifier is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @fund %{"name" => "Example Fund", "isin" => isin("XP", 1), "currency" => "EUR"}

  # User story (N-03, D-3 of the security triage of 2026-11-11):
  # As the operator about to confirm an import whose file holds a misread
  # deposit („1.500.000,00“ where 1.500,00 was meant),
  # I want the preview to say what the confirm books — per kind and currency
  # the count, the sum and the largest single amount, and per cash account
  # the amount its balance moves by —
  # so that I catch the misread figure before it is booked.
  #
  # Acceptance criteria:
  # - Only the rows the confirm writes count: the file's two rows already
  #   imported count nowhere.
  # - One row per kind and currency, never added across currencies: the two
  #   USD interest payments are their own row.
  # - Each amount is signed as the booking moves its account: a buy and the
  #   sending leg of a transfer are negative. The largest is the largest by
  #   its magnitude, whichever way it moves the account.
  # - A tax refund split off a row counts under its own kind, so the counts
  #   add up to the bookings.
  # - The preview's sums equal the ledger's cash moved by the confirm,
  #   exactly: per cash account the balance after the confirm less the
  #   balance before, per kind and currency the cash of the bookings the
  #   confirm stored.
  test "the preview's sums are the ledger's cash moved by the confirm, per account and currency" do
    portfolio = portfolio!()
    apply!(export(history()), portfolio)

    preview = export(history() ++ drop())
    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts}} = counts.amounts

    assert Enum.map(kinds, &shown/1) == [
             {"buy", "EUR", 1, "-1002.50", "-1002.50"},
             {"dividend", "EUR", 1, "20.00", "20.00"},
             {"deposit", "EUR", 1, "1500000.00", "1500000.00"},
             {"removal", "EUR", 2, "-800.00", "-700.00"},
             {"interest", "USD", 2, "20.40", "12.40"},
             {"tax_refund", "EUR", 1, "1.00", "1.00"},
             {"cash_transfer", "EUR", 1, "-300.00", "-300.00"}
           ]

    # An account's figure is the difference of two balance reads, so it
    # carries the stored bookings' scale: compared as the exact value.
    assert Map.new(accounts, fn {name, nets} -> {name, per_currency(nets)} end) == %{
             "Test-Cash" => %{"EUR" => "1498718.5"},
             "Tagesgeld" => %{"EUR" => "-500"},
             "US-Konto" => %{"USD" => "20.4"}
           }

    before_ids = MapSet.new(Repo.all(from(t in Transaction, select: t.id)))
    before = balances(portfolio)

    result = apply!(preview, portfolio)
    assert result.created_transactions == Enum.sum(Enum.map(kinds, & &1.count))

    moved =
      portfolio
      |> balances()
      |> Enum.map(fn {name, balance} ->
        {name, Decimal.sub(balance, Map.get(before, name, Decimal.new(0)))}
      end)
      |> Enum.reject(fn {_name, delta} -> Decimal.equal?(delta, 0) end)
      |> Map.new()

    assert Map.keys(moved) |> Enum.sort() == Map.keys(accounts) |> Enum.sort()

    for {name, nets} <- accounts do
      [{_currency, net}] = Map.to_list(nets)
      assert Decimal.equal?(moved[name], net), "#{name}: #{moved[name]} moved, #{net} shown"
    end

    stored =
      from(t in Transaction, where: t.portfolio_id == ^portfolio.id)
      |> Repo.all()
      |> Enum.reject(&MapSet.member?(before_ids, &1.id))
      |> Enum.group_by(&{&1.type, &1.currency_code}, &Projection.cash_amount/1)
      |> Map.new(fn {key, amounts} ->
        {key, {length(amounts), Enum.reduce(amounts, &Decimal.add/2)}}
      end)

    assert Map.new(kinds, &{{&1.kind, &1.currency}, {&1.count, digits(&1.sum)}}) ==
             Map.new(stored, fn {key, {count, sum}} -> {key, {count, digits(sum)}} end)
  end

  # User story (N-03): As the operator whose first import opens the ledger,
  # I want the preview to say what the confirm books before any portfolio
  # exists, so that the first file's misread deposit shows too.
  #
  # Acceptance criteria:
  # - With no portfolio yet, the amounts are counted (not `:error`), and the
  #   deposit row reads +1500000.00 EUR.
  # - They equal what the confirm then books into the portfolio it creates.
  test "before the first import, the amounts are what the first confirm books" do
    preview = export(history() ++ drop())
    counts = Imports.reimport_counts(preview)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts}} = counts.amounts
    assert {"deposit", "EUR", 2, "1502000.00", "1500000.00"} in Enum.map(kinds, &shown/1)

    portfolio = Portfolios.default_portfolio(Actor.owner_ui())
    apply!(preview, portfolio)

    assert Map.new(accounts, fn {name, nets} -> {name, per_currency(nets)} end) ==
             Map.new(balances(portfolio), fn {name, balance} ->
               currency = Repo.one!(from(c in CashAccount, where: c.name == ^name)).currency_code
               {name, %{currency => digits(balance)}}
             end)
  end

  # User story:
  # As the operator who stated a cash account's balance after its last
  # booking (ADR-0009) and imports an older deposit on it, or whose file holds
  # a deposit dated tomorrow,
  # I want the preview's account figure to say how today's balance of the
  # account moves (in both cases not at all) and why it differs from the
  # deposit's own cash,
  # so that the figure I hold against the bank statement is the one the
  # confirm leaves (ADR-0004, amendment of 2026-12-03).
  #
  # Acceptance criteria:
  # - The kinds table still reads the deposit's own cash.
  # - The account figure reads 0: exactly the change of
  #   `Ledger.cash_balances/1` (cut at today) across the confirm.
  # - `balance_causes` names why it differs from the bookings' cash: the older
  #   deposit is absorbed by the balance set on 2025-06-01, which it names;
  #   tomorrow's is dated ahead, under no set balance.
  test "a deposit under a set balance, or dated ahead, moves no balance today, with its cause" do
    portfolio = portfolio!()
    apply!(export(history()), portfolio)
    test_cash = Repo.one!(from(c in CashAccount, where: c.name == "Test-Cash"))

    {:ok, _anchor} =
      Ledger.set_cash_balance(Actor.owner_ui(), test_cash, %{
        date: ~D[2025-06-01],
        amount: Decimal.new("1500.00")
      })

    tomorrow = Date.to_iso8601(Date.add(Portfolixir.Clock.today(), 1))

    for {account, amount, date, causes} <- [
          {"Test-Cash", "100.00", "2025-02-01",
           %{booked: "100", absorbed: "100", anchored_on: ~D[2025-06-01], ahead: "0"}},
          {"Tagesgeld", "250.00", tomorrow,
           %{booked: "250", absorbed: "0", anchored_on: nil, ahead: "250"}}
        ] do
      preview = export(history() ++ [deposit(account, amount, date)])

      assert {:ok, %{kinds: kinds, cash_accounts: accounts} = amounts} =
               Imports.reimport_counts(preview, portfolio_id: portfolio.id).amounts

      assert Enum.map(kinds, &shown/1) == [{"deposit", "EUR", 1, amount, amount}]
      assert {account, per_currency(accounts[account])} == {account, %{"EUR" => "0"}}

      %{"EUR" => named} = amounts.balance_causes[account]
      figures = Map.new([:booked, :absorbed, :ahead], &{&1, digits(Map.fetch!(named, &1))})
      assert Map.put(figures, :anchored_on, named.anchored_on) == causes

      before = Map.fetch!(balances(portfolio), account)
      apply!(preview, portfolio)
      assert Decimal.equal?(Map.fetch!(balances(portfolio), account), before), account
    end
  end

  # User story (N-03): As the operator looking at a preview before its dry
  # run has answered, I want no amount stated from the hash layers alone,
  # so that a figure on the page is always the confirm's.
  #
  # Acceptance criteria:
  # - `dry_run: false` answers `amounts: :error`.
  test "the hash layers alone state no amount" do
    portfolio = portfolio!()
    counts = Imports.reimport_counts(export(drop()), portfolio_id: portfolio.id, dry_run: false)
    assert counts.amounts == :error
  end

  # User story (N-03): As the operator whose first file the confirm would
  # refuse (a USD deposit onto the EUR account the same file opens, with no
  # rate stored),
  # I want the preview to state no amount before the first import either,
  # so that a figure on the page is never one of a run the confirm stops.
  #
  # Acceptance criteria:
  # - With no portfolio yet, the dry run against the empty portfolio stops
  #   on the USD deposit, and `amounts` is `:error`.
  # - The confirm refuses the same row: row 2, nothing booked.
  test "before the first import, a dry run that stops states no amount" do
    preview =
      export([
        deposit("Neu-Konto", "50.00", "2025-01-02"),
        Map.put(deposit("Neu-Konto", "20.00", "2025-01-03"), "currency", "USD")
      ])

    assert Imports.reimport_counts(preview).amounts == :error

    portfolio = portfolio!()

    assert {:error, %{row: 2}} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert Repo.aggregate(Transaction, :count) == 0
  end

  # User story (N-03): As the operator importing a file that delivers the
  # same fund into the depot twice,
  # I want the preview's table to count both deliveries in one row of
  # their kind, with no amount, since a delivery moves shares and no cash,
  # so that the table says what the confirm books without inventing a sum.
  #
  # Acceptance criteria:
  # - One `inbound_delivery` row: count 2, currency, sum and largest nil.
  # - No account line: no cash account moves.
  # - The confirm books exactly the two deliveries.
  test "two deliveries are one row of their kind, with no amount" do
    portfolio = portfolio!()
    apply!(export(history() ++ drop()), portfolio)

    preview =
      export(
        history() ++
          drop() ++
          [delivery("6", "300.00", "2025-04-01"), delivery("4", "200.00", "2025-04-02")]
      )

    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts, balance_causes: causes}} =
             counts.amounts

    assert kinds == [
             %{kind: "inbound_delivery", currency: nil, count: 2, sum: nil, largest: nil}
           ]

    assert accounts == %{}
    assert causes == %{}

    result = apply!(preview, portfolio)
    assert result.created_transactions == 2

    assert Repo.aggregate(
             from(t in Transaction,
               where: t.portfolio_id == ^portfolio.id and t.type == "inbound_delivery"
             ),
             :count
           ) == 2
  end

  # --- the world ---------------------------------------------------------------

  defp shown(%{kind: kind, currency: currency, count: count, sum: sum, largest: largest}),
    do: {kind, currency, count, Decimal.to_string(sum), Decimal.to_string(largest)}

  # An account's net in each currency.
  defp per_currency(nets), do: Map.new(nets, fn {code, net} -> {code, digits(net)} end)

  # Each cash account of the portfolio by name, its balance as the ledger
  # reads it.
  defp balances(portfolio) do
    names = Map.new(Repo.all(from(c in CashAccount, select: {c.id, c.name})))

    [portfolio_id: portfolio.id]
    |> Ledger.cash_balances()
    |> Map.new(fn {id, balance} -> {Map.fetch!(names, id), balance} end)
  end

  defp delivery(shares, amount, date) do
    {"Depot Muster", "Test-Cash"}
    |> purchase(@fund, {shares, amount}, date, %{"type" => "INBOUND_DELIVERY"})
    |> Map.delete("account")
  end

  defp transfer(from, to, amount, date),
    do: deposit(from, amount, date, %{"type" => "CASH_TRANSFER", "otherAccount" => to})

  defp history do
    [
      deposit("Test-Cash", "2000.00", "2025-01-02"),
      transfer("Test-Cash", "Tagesgeld", "500.00", "2025-01-05")
    ]
  end

  defp drop do
    fee = %{"type" => "FEE", "amount" => num("2.50")}
    usd = %{"currency" => "USD"}

    [
      deposit("Test-Cash", "1500000.00", "2025-02-01"),
      purchase({"Depot Muster", "Test-Cash"}, @fund, {"10", "1002.50"}, "2025-02-03", %{
        "time" => "10:00",
        "units" => [fee]
      }),
      transfer("Test-Cash", "Tagesgeld", "300.00", "2025-02-05"),
      deposit("Tagesgeld", "100.00", "2025-02-06", %{"type" => "REMOVAL"}),
      deposit("Tagesgeld", "700.00", "2025-02-07", %{"type" => "REMOVAL"}),
      interest("US-Konto", "12.40", "2025-02-10", usd),
      interest("US-Konto", "8.00", "2025-03-10", usd),
      deposit("Test-Cash", "21.00", "2025-03-16", %{
        "type" => "DIVIDEND",
        "security" => @fund,
        "units" => [%{"type" => "TAX", "amount" => num("-1.00")}]
      })
    ]
  end

  defp export(rows), do: parse!(json(rows))

  defp portfolio!, do: portfolio!("PP Import Target")
end
