defmodule Portfolixir.Ledger.CashBalancesTest do
  # The cash balances read from stored bookings. What each kind moves, and the
  # fold over it, is projection_test.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 2,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      sell!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger

  setup do
    world = base_world(name: "Balances", cash_name: "Giro", depot_name: "Depot")
    %{world: world, savings: cash!(world.portfolio, "Savings")}
  end

  defp balances(opts \\ []) do
    Map.new(Ledger.cash_balances(opts), fn {id, balance} ->
      {id, balance |> Decimal.normalize() |> Decimal.to_string(:normal)}
    end)
  end

  # User story:
  # As a local portfolio maintainer (and the LLM working a depot),
  # I want each cash account's balance derived from the ledger,
  # so that I can reason about cash quote and floors without storing balances.
  #
  # Acceptance criteria:
  # - The balance sums every stored booking that moves the account, each kind
  #   in its own direction, a trade with its fees and taxes; a delivery moves
  #   shares only.
  # - A portfolio's read has its own accounts and no others.
  test "a balance sums an account's stored bookings", %{world: world, savings: savings} do
    security = create_security!(name: "Synthetic Co", ticker: nil)
    day = ~D[2026-04-01]
    deposit!(world, "1000", day)
    buy!(world, security, quantity: "10", price: "50", fees: "5", taxes: "2", date: day)
    sell!(world, security, quantity: "4", price: "60", fees: "3", taxes: "1", date: day)
    book_cash!(world, "dividend", "30", day, security_id: security.id)

    for {kind, amount} <- [interest: 8, fee: 4, tax: 6, tax_refund: 2, removal: 100],
        do: book_cash!(world, "#{kind}", amount, day)

    cash_transfer!(world, world.cash, savings, "50", day)
    delivery!(world, "inbound_delivery", security, "3", day)
    other = base_world(name: "Other", cash_name: "Other Giro", depot_name: "Other Depot")
    deposit!(other, "7", day)

    # 1000 - 507 + 236 + 30 + 8 - 4 - 6 + 2 - 100 - 50
    own = %{world.cash.id => "609", savings.id => "50"}
    assert balances(portfolio_id: world.portfolio.id) == own
    assert balances() == Map.put(own, other.cash.id, "7")
  end

  # User story (ADR-0009):
  # As a local portfolio maintainer,
  # I want to state a cash account's balance as of a day,
  # so that external cash stays current without mirroring every booking.
  #
  # Acceptance criteria:
  # - The stated balance is stored as a booking of its own and stands for
  #   everything up to its day; a later booking moves it.
  # - The next one replaces it and may be an overdraft.
  test "a stated balance stands from its day on", %{world: world} do
    state =
      &Ledger.set_cash_balance(Actor.owner_ui(), world.cash, %{"date" => &1, "amount" => &2})

    deposit!(world, "1000", ~D[2026-01-01])

    assert {:ok, stated} = state.("2026-06-01", "4250")
    assert %{type: "balance_adjustment", currency_code: "EUR", date: ~D[2026-06-01]} = stated
    assert {stated.portfolio_id, stated.cash_account_id} == {world.portfolio.id, world.cash.id}
    assert balances() == %{world.cash.id => "4250"}

    deposit!(world, "100", ~D[2026-06-01])
    book_cash!(world, "removal", "250", ~D[2026-06-05])
    assert balances() == %{world.cash.id => "4000"}

    assert {:ok, _stated} = state.("2026-07-01", "-50")
    book_cash!(world, "fee", "5", ~D[2026-07-02])
    assert balances() == %{world.cash.id => "-55"}
  end

  # User story (#670):
  # As a local portfolio maintainer reading a derived cash balance,
  # I want to know the date of the newest booking behind it,
  # so that the balance shown per account row states its basis.
  #
  # Acceptance criteria:
  # - The date is the newest booking's that moves the account, whichever was
  #   written last; a delivery moves none.
  # - An account without such a booking has no date.
  test "a balance's date is its newest booking's", %{world: world, savings: savings} do
    security = create_security!(name: "Synthetic Co", ticker: nil)
    book_cash!(world, "removal", "100", ~D[2026-04-02])
    deposit!(world, "1000", ~D[2026-03-01])
    delivery!(world, "inbound_delivery", security, "3", ~D[2026-05-02])

    for opts <- [[], [portfolio_id: world.portfolio.id]] do
      dates = Ledger.cash_activity_dates(opts)
      assert dates == %{world.cash.id => ~D[2026-04-02]}
      refute Map.has_key?(dates, savings.id)
    end
  end
end
