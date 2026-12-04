defmodule Portfolixir.Imports.PreviewAmountsTest do
  # Sprint 35 P3 (the security triage of 2026-11-11, N-03's second half and
  # its D-3; #1491, #1534; board `ux-design-2026-12-04-sprint35/01`, variant
  # A; risk tier, import idempotency): the preview's dry run says what the
  # confirm books, per kind and currency and per cash account, from the rows
  # it would write. The pin here is the equality the board rests on: the
  # preview's sums are the ledger's cash moved by the confirm, exactly. The
  # page that shows them is `PortfolixirWeb.ImportsPreviewAmountsLiveTest`.
  # Every name, amount and identifier is synthetic.
  # async: false — the applier's after-commit enrichment runs in a task that
  # outlives an async test's connection.
  use Portfolixir.DataCase, async: false

  import Ecto.Query

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @fund %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}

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
  #   sending leg of a transfer are negative.
  # - The preview's sums equal the ledger's cash moved by the confirm,
  #   exactly: per cash account the balance after the confirm less the
  #   balance before, per kind and currency the cash of the bookings the
  #   confirm stored.
  test "the preview's sums are the ledger's cash moved by the confirm, per account and currency" do
    portfolio = portfolio!()
    {:ok, _result} = Imports.apply(parse!(history()), %{portfolio_id: portfolio.id})

    preview = parse!(history() ++ drop())
    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts}} = counts.amounts

    assert Enum.map(kinds, &shown/1) == [
             {"buy", "EUR", 1, "-1002.50", "-1002.50"},
             {"deposit", "EUR", 1, "1500000.00", "1500000.00"},
             {"removal", "EUR", 1, "-700.00", "-700.00"},
             {"interest", "USD", 2, "20.40", "12.40"},
             {"cash_transfer", "EUR", 1, "-300.00", "-300.00"}
           ]

    # An account's figure is the difference of two balance reads, so it
    # carries the stored bookings' scale: compared as the exact value.
    assert Map.new(accounts, fn {name, nets} -> {name, exact(nets)} end) == %{
             "Test-Cash" => %{"EUR" => "1498697.5"},
             "Tagesgeld" => %{"EUR" => "-400"},
             "US-Konto" => %{"USD" => "20.4"}
           }

    before_ids = MapSet.new(Repo.all(from(t in Transaction, select: t.id)))
    before = balances(portfolio)

    {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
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

    assert Map.new(kinds, &{{&1.kind, &1.currency}, {&1.count, exact(&1.sum)}}) ==
             Map.new(stored, fn {key, {count, sum}} -> {key, {count, exact(sum)}} end)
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
    preview = parse!(history() ++ drop())
    counts = Imports.reimport_counts(preview)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts}} = counts.amounts
    assert {"deposit", "EUR", 2, "1502000.00", "1500000.00"} in Enum.map(kinds, &shown/1)

    portfolio = Portfolios.default_portfolio(Actor.owner_ui())
    {:ok, _result} = Imports.apply(preview, %{portfolio_id: portfolio.id})

    assert Map.new(accounts, fn {name, nets} -> {name, exact(nets)} end) ==
             Map.new(balances(portfolio), fn {name, balance} ->
               currency = Repo.one!(from(c in CashAccount, where: c.name == ^name)).currency_code
               {name, %{currency => exact(balance)}}
             end)
  end

  # User story (the closing act of Sprint 35, finding on P3's account line):
  # As the operator who stated a cash account's balance after its last
  # booking (ADR-0009) and then imports a file with an older deposit on it,
  # I want the preview's account figure to say how today's balance of the
  # account moves — here not at all, because the stated balance absorbs the
  # deposit — and why it differs from the deposit's own cash,
  # so that the figure I hold against the bank statement is the one the
  # confirm leaves.
  #
  # Acceptance criteria:
  # - The kinds table still reads the deposit's own cash, +100.00.
  # - The account figure (`cash_accounts`, Test-Cash, EUR) reads 0: exactly
  #   the change of `Ledger.cash_balances/1` (cut at today) across the
  #   confirm.
  # - `balance_causes` names why it differs: the bookings' cash +100.00,
  #   absorbed +100.00 by the set balance of 2025-06-01, nothing dated
  #   ahead.
  test "a set balance after the new rows absorbs them: the account figure is the balance read's move" do
    portfolio = portfolio!()
    {:ok, _result} = Imports.apply(parse!(history()), %{portfolio_id: portfolio.id})
    test_cash = Repo.one!(from(c in CashAccount, where: c.name == "Test-Cash"))

    {:ok, _anchor} =
      Ledger.set_cash_balance(Actor.owner_ui(), test_cash, %{
        date: ~D[2025-06-01],
        amount: Decimal.new("1500.00")
      })

    preview = parse!(history() ++ [deposit("Test-Cash", "100.00", "2025-02-01")])
    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts} = amounts} = counts.amounts
    assert Enum.map(kinds, &shown/1) == [{"deposit", "EUR", 1, "100.00", "100.00"}]

    assert_moved_as_read(portfolio, preview, "Test-Cash", accounts["Test-Cash"]["EUR"])
    assert Decimal.equal?(accounts["Test-Cash"]["EUR"], 0)

    %{"EUR" => causes} = amounts.balance_causes["Test-Cash"]
    assert Decimal.equal?(causes.booked, Decimal.new("100.00"))
    assert Decimal.equal?(causes.absorbed, Decimal.new("100.00"))
    assert causes.anchored_on == ~D[2025-06-01]
    assert Decimal.equal?(causes.ahead, 0)
  end

  # User story (the closing act of Sprint 35, finding on P3's account line):
  # As the operator whose file holds a deposit dated tomorrow,
  # I want the preview's account figure to say that today's balance does not
  # move yet, and that the deposit counts from its date,
  # so that the figure matches the balance the ledger reads today (ADR-0004,
  # amendment of 2026-12-03).
  #
  # Acceptance criteria:
  # - The kinds table reads the deposit's own cash, +250.00.
  # - The account figure (`cash_accounts`, Test-Cash, EUR) reads 0, the
  #   change of `Ledger.cash_balances/1` across the confirm.
  # - `balance_causes`: the bookings' cash +250.00, all of it dated ahead,
  #   nothing absorbed, no set balance.
  test "a row dated after today moves the bookings' cash but not today's balance read" do
    portfolio = portfolio!()
    {:ok, _result} = Imports.apply(parse!(history()), %{portfolio_id: portfolio.id})
    tomorrow = Date.to_iso8601(Date.add(Portfolixir.Clock.today(), 1))

    preview = parse!(history() ++ [deposit("Test-Cash", "250.00", tomorrow)])
    counts = Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    assert {:ok, %{kinds: kinds, cash_accounts: accounts} = amounts} = counts.amounts
    assert Enum.map(kinds, &shown/1) == [{"deposit", "EUR", 1, "250.00", "250.00"}]

    assert_moved_as_read(portfolio, preview, "Test-Cash", accounts["Test-Cash"]["EUR"])
    assert Decimal.equal?(accounts["Test-Cash"]["EUR"], 0)

    %{"EUR" => causes} = amounts.balance_causes["Test-Cash"]
    assert Decimal.equal?(causes.booked, Decimal.new("250.00"))
    assert Decimal.equal?(causes.absorbed, 0)
    assert causes.anchored_on == nil
    assert Decimal.equal?(causes.ahead, Decimal.new("250.00"))
  end

  # User story (N-03): As the operator looking at a preview before its dry
  # run has answered, I want no amount stated from the hash layers alone,
  # so that a figure on the page is always the confirm's.
  #
  # Acceptance criteria:
  # - `dry_run: false` answers `amounts: :error`.
  test "the hash layers alone state no amount" do
    portfolio = portfolio!()
    counts = Imports.reimport_counts(parse!(drop()), portfolio_id: portfolio.id, dry_run: false)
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
      parse!([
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
    {:ok, _result} = Imports.apply(parse!(history() ++ drop()), %{portfolio_id: portfolio.id})

    preview =
      parse!(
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

    {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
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

  # A figure compared across stores of different scales: the exact value,
  # its trailing zeros dropped.
  defp exact(%Decimal{} = value), do: value |> Decimal.normalize() |> Decimal.to_string(:normal)
  defp exact(nets) when is_map(nets), do: Map.new(nets, fn {c, net} -> {c, exact(net)} end)

  # Each cash account of the portfolio by name, its balance as the ledger
  # reads it.
  defp balances(portfolio) do
    names = Map.new(Repo.all(from(c in CashAccount, select: {c.id, c.name})))

    [portfolio_id: portfolio.id]
    |> Ledger.cash_balances()
    |> Map.new(fn {id, balance} -> {Map.fetch!(names, id), balance} end)
  end

  # The preview's figure for `name` is the change of the ledger's balance
  # read across the confirm, exactly.
  defp assert_moved_as_read(portfolio, preview, name, shown) do
    before = Map.get(balances(portfolio), name, Decimal.new(0))
    {:ok, _result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    moved = Decimal.sub(Map.fetch!(balances(portfolio), name), before)
    assert Decimal.equal?(moved, shown), "#{name}: #{moved} moved, #{shown} shown"
  end

  defp deposit(account, amount, date) do
    %{
      "type" => "DEPOSIT",
      "account" => account,
      "date" => date,
      "currency" => "EUR",
      "amount" => num(amount)
    }
  end

  defp delivery(shares, amount, date) do
    %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => "Depot Muster",
      "date" => date,
      "currency" => "EUR",
      "amount" => num(amount),
      "shares" => num(shares),
      "security" => @fund
    }
  end

  defp history do
    [
      %{
        "type" => "DEPOSIT",
        "account" => "Test-Cash",
        "date" => "2025-01-02",
        "currency" => "EUR",
        "amount" => num("2000.00")
      },
      %{
        "type" => "CASH_TRANSFER",
        "account" => "Test-Cash",
        "otherAccount" => "Tagesgeld",
        "date" => "2025-01-05",
        "currency" => "EUR",
        "amount" => num("500.00")
      }
    ]
  end

  defp drop do
    [
      %{
        "type" => "DEPOSIT",
        "account" => "Test-Cash",
        "date" => "2025-02-01",
        "currency" => "EUR",
        "amount" => num("1500000.00")
      },
      %{
        "type" => "PURCHASE",
        "account" => "Test-Cash",
        "portfolio" => "Depot Muster",
        "date" => "2025-02-03",
        "time" => "10:00",
        "currency" => "EUR",
        "amount" => num("1002.50"),
        "shares" => num("10"),
        "security" => @fund,
        "units" => [%{"type" => "FEE", "amount" => num("2.50")}]
      },
      %{
        "type" => "CASH_TRANSFER",
        "account" => "Test-Cash",
        "otherAccount" => "Tagesgeld",
        "date" => "2025-02-05",
        "currency" => "EUR",
        "amount" => num("300.00")
      },
      %{
        "type" => "REMOVAL",
        "account" => "Tagesgeld",
        "date" => "2025-02-07",
        "currency" => "EUR",
        "amount" => num("700.00")
      },
      interest("US-Konto", "12.40", "2025-02-10"),
      interest("US-Konto", "8.00", "2025-03-10")
    ]
  end

  defp interest(account, amount, date) do
    %{
      "type" => "INTEREST",
      "account" => account,
      "date" => date,
      "currency" => "USD",
      "amount" => num(amount)
    }
  end

  defp num(digits), do: Jason.Fragment.new(digits)

  defp parse!(rows) do
    body = Jason.encode!(%{"version" => 1, "transactions" => rows})
    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.json")
    preview
  end

  defp portfolio! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    portfolio
  end
end
