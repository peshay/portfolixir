defmodule PortfolixirWeb.Transactions.HistoryTableTest do
  # The history's own words and figures, without a page: the summary of the
  # ledger's sums. What the page shows of them is the live tests'.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 5,
      delivery!: 6,
      further_depot: 3,
      security_transfer!: 6,
      sell!: 3,
      split_row!: 4
    ]

  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.CrossCurrencyTransfers
  alias Portfolixir.Ledger.History
  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.Transactions.HistoryTable

  # User story (#1517; #1209, #1577; ADR-0015):
  # As the operator reading the summary above the history,
  # I want the count and the cash moved of every kind the ledger books,
  # so that the line is right for all my bookings while the list holds only
  # the newest.
  #
  # Acceptance criteria:
  # - Every kind is counted, and summed per currency in its own direction: a
  #   trade with its fees and taxes, whether its cash is stated or follows
  #   from its figures; a trade across currencies in its account's currency;
  #   a booking without cash in its own, by its amount, else its quantity
  #   times its price, else zero.
  # - A transfer across two currencies is counted in its kind, added to no
  #   sum and counted as left out; a kind with no other booking has no sum.
  test "the summary counts and sums every kind over the whole filter" do
    world = base_world(cash_name: "Giro")
    savings = cash!(world.portfolio, "Savings", "EUR")
    other = further_depot(world, "Second", "EUR")
    dollars = further_depot(world, "Dollars", "USD")
    fund = create_security!(name: "Example Fund", ticker: "FUND")
    share = create_security!(name: "Example Share", ticker: "SHARE", currency: "USD")
    day = ~D[2026-03-02]

    buy!(world, fund, quantity: "10", price: "10.5", fees: "1.25", taxes: "0.5", date: day)
    stated = buy!(world, fund, quantity: "1", price: "10", date: day)
    overwrite!(stated, gross_amount: Decimal.new("10.99"))
    cross_trade!(world, share, quantity: "2", price: "10", settled: "18", gross: "18", date: day)
    sell!(world, fund, quantity: "1", price: "5", fees: "7", taxes: "1", date: day)

    for kind <- ~w(deposit removal interest fee tax tax_refund),
        do: book_cash!(world, kind, "3", day)

    book_cash!(dollars, "deposit", "8", day, currency_code: "USD")
    book_cash!(world, "dividend", "4", day, security_id: fund.id)
    book_cash!(world, "balance_adjustment", "-20", day)
    cash_transfer!(world, world.cash, savings, "200", day)
    delivery!(world, "inbound_delivery", fund, "2", day)
    delivery!(world, "inbound_delivery", fund, "3", day, price: "7")
    delivery!(world, "outbound_delivery", fund, "1", day)
    security_transfer!(world, world.depot, other.depot, fund, "1", day)
    split_row!(world.portfolio, fund, day, {2, 1})

    crossing = fn ->
      store_past_changeset!(%Transaction{
        portfolio_id: world.portfolio.id,
        type: "cash_transfer",
        date: day,
        cash_account_id: world.cash.id,
        counter_cash_account_id: dollars.cash.id,
        gross_amount: Decimal.new("50"),
        currency_code: "EUR"
      })
    end

    crossing.()
    crossing.()

    summary = summary(%{})

    assert Map.new(summary.by_type, &{&1.type, {&1.count, totals(&1)}}) == %{
             "balance_adjustment" => {1, %{"EUR" => "-20"}},
             "buy" => {3, %{"EUR" => "135.74"}},
             "cash_transfer" => {3, %{"EUR" => "200"}},
             "deposit" => {2, %{"EUR" => "3", "USD" => "8"}},
             "dividend" => {1, %{"EUR" => "4"}},
             "fee" => {1, %{"EUR" => "3"}},
             "inbound_delivery" => {2, %{"EUR" => "21"}},
             "interest" => {1, %{"EUR" => "3"}},
             "outbound_delivery" => {1, %{"EUR" => "0"}},
             "removal" => {1, %{"EUR" => "3"}},
             "security_transfer" => {1, %{"EUR" => "0"}},
             "sell" => {1, %{"EUR" => "-3"}},
             "split" => {1, %{"EUR" => "0"}},
             "tax" => {1, %{"EUR" => "3"}},
             "tax_refund" => {1, %{"EUR" => "3"}}
           }

    assert Enum.map(summary.by_type, & &1.type) == Enum.sort(Transaction.kinds())
    assert {summary.total, summary.left_out} == {21, 2}

    ids = CrossCurrencyTransfers.report().rows |> MapSet.new(& &1.id)
    held = HistoryTable.summarise(Ledger.list_transactions(), ids)

    assert Map.new(held.by_type, &{&1.type, {&1.count, totals(&1)}}) ==
             Map.new(summary.by_type, &{&1.type, {&1.count, totals(&1)}})

    assert %{total: 2, left_out: 2, by_type: [%{type: "cash_transfer", count: 2, totals: []}]} =
             summary(%{ids: ids})

    assert summary(%{types: []}) == %{total: 0, left_out: 0, by_type: []}
  end

  defp summary(filter), do: filter |> History.sums() |> HistoryTable.summarise()

  defp totals(%{totals: totals}) do
    Map.new(totals, &{&1.currency, &1.total |> Decimal.normalize() |> Decimal.to_string(:normal)})
  end
end
