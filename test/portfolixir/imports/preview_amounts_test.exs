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

    assert Map.new(accounts, fn {name, nets} -> {name, strings(nets)} end) == %{
             "Test-Cash" => %{"EUR" => "1498697.50"},
             "Tagesgeld" => %{"EUR" => "-400.00"},
             "US-Konto" => %{"USD" => "20.40"}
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

  # --- the world ---------------------------------------------------------------

  defp shown(%{kind: kind, currency: currency, count: count, sum: sum, largest: largest}),
    do: {kind, currency, count, Decimal.to_string(sum), Decimal.to_string(largest)}

  defp strings(nets),
    do: Map.new(nets, fn {currency, net} -> {currency, Decimal.to_string(net)} end)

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
