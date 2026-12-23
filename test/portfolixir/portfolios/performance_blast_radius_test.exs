defmodule Portfolixir.Portfolios.PerformanceBlastRadiusTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 6,
      sell!: 3
    ]

  alias Portfolixir.Derived.BlastRadius

  # User story (2026-07-29, ADR-0032 §3, issue #562):
  # As a local portfolio maintainer,
  # I want a write to invalidate only the portfolios it can actually change,
  # so that one booking does not make every other portfolio recompute.
  #
  # Acceptance criteria:
  # - "Affected" is resolved HISTORICALLY: a portfolio that once held a
  #   security is still affected by a quote for it, even after selling out.
  # - A booking and an account's write stay inside their portfolio. Composite
  #   foreign keys pin both legs of a transfer to it, so there is no second
  #   portfolio to invalidate.
  # - Anything the resolver cannot prove narrow invalidates everything, so a
  #   forgotten write kind costs a recomputation, never a wrong number.

  defp world!(name), do: base_world(name: name, cash_name: "#{name} cash", depot_name: name)

  test "a booking or an account's write invalidates the portfolio it belongs to, no other" do
    a = world!("A")
    b = world!("B")
    security = create_security!(ticker: nil)
    buy!(b, security, date: ~D[2024-01-02])
    second_cash = cash!(a.portfolio, "Second cash")

    for {write, type, record} <- [
          {"a buy", "transaction", buy!(a, security, date: ~D[2024-01-02])},
          {"a cash transfer", "transaction",
           cash_transfer!(a, a.cash, second_cash, "100", ~D[2024-02-02])},
          {"a cash account", "cash_account", a.cash},
          {"a depot", "securities_account", a.depot},
          {"a portfolio", "portfolio", a.portfolio}
        ] do
      assert BlastRadius.for_write(type, record) == [a.portfolio.id], write
    end
  end

  test "a quote invalidates every portfolio that EVER transacted the security" do
    sold_out = world!("Sold out")
    holder = world!("Holder")
    [held, shared, untraded] = for _ <- 1..3, do: create_security!(ticker: nil)

    for security <- [held, shared] do
      buy!(sold_out, security, date: ~D[2019-05-02])
      sell!(sold_out, security, date: ~D[2020-05-02])
    end

    buy!(holder, shared, date: ~D[2024-01-02])

    for {security, id, portfolios} <- [
          {"one a portfolio has sold out of", held.id, [sold_out]},
          {"one two portfolios transacted", shared.id, [sold_out, holder]},
          {"one nobody transacted", untraded.id, []}
        ] do
      assert BlastRadius.for_quote(id) == Enum.map(portfolios, & &1.portfolio.id), security
    end
  end

  # User story (ADR-0039, amendment of 2026-12-03; R-008, #1514):
  # As the operator's agent reading a portfolio's performance,
  # I want a rate write to reach every portfolio whose walk converts,
  # so that a stored walk is never served at a rate that was replaced.
  #
  # Acceptance criteria:
  # - The three currency sets the walk reads each put a portfolio in the
  #   radius on their own: a foreign cash account, a foreign security, and a
  #   delivery of a domestic security booked at a foreign price.
  # - A portfolio whose bookings, accounts and securities are all in its base
  #   currency stays out, with a buy and with a priced delivery.
  test "a rate invalidates the portfolios with a foreign account, security or booking, no other" do
    [account, security, booking, buyer, taker] =
      for name <- ["Account", "Security", "Booking", "Domestic buy", "Domestic delivery"],
          do: world!(name)

    domestic = create_security!(ticker: nil)
    cash!(account.portfolio, "USD cash", "USD")
    buy!(security, create_security!(ticker: nil, currency: "USD"), date: ~D[2024-03-02])
    buy!(buyer, domestic, date: ~D[2024-01-02])

    for {world, currency} <- [{booking, "USD"}, {taker, "EUR"}] do
      delivery!(world, "inbound_delivery", domestic, "10", ~D[2024-01-10],
        price: "100",
        currency_code: currency
      )
    end

    assert BlastRadius.for_exchange_rate() ==
             Enum.map([account, security, booking], & &1.portfolio.id)
  end

  # ADR-0032 §3.3, the safety net: widening is the only default.
  test "a write the resolver cannot place invalidates every portfolio" do
    for {write, type, record} <- [
          {"a type nobody wired up", "something_nobody_wired_up", %{}},
          {"a bucket", "bucket", %{id: 1}},
          {"a view", "view", %{id: 1}},
          # A bulk write journals an aggregate with no resource id.
          {"a booking without its fields", "transaction", %{}},
          {"a cash account without its portfolio", "cash_account", %{}}
        ] do
      assert BlastRadius.for_write(type, record) == :all, write
    end
  end
end
