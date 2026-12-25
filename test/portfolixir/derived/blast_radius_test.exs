defmodule Portfolixir.Derived.BlastRadiusTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book!: 3,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 6,
      depot!: 3,
      sell!: 3,
      split!: 3,
      split_row!: 4
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Crashes.ManualWindow
  alias Portfolixir.Crashes.WindowName
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios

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

  # User story (ADR-0032 section 3.2):
  # As a local portfolio maintainer whose second portfolio sold a security
  # before it split,
  # I want the split to renew that portfolio's walk too, though it gets no
  # row of its own,
  # so that the days it held the security are read in the units of today.
  test "a split invalidates every portfolio that EVER transacted the security" do
    [holder, sold_out, elsewhere] = for name <- ["Holder", "Sold out", "Other"], do: world!(name)
    [security, other] = for _ <- 1..2, do: create_security!(ticker: nil)

    for world <- [holder, sold_out], do: buy!(world, security, date: ~D[2024-01-02])
    sell!(sold_out, security, date: ~D[2024-02-01])
    buy!(elsewhere, other, date: ~D[2024-01-02])

    assert [row] = split!(security, ~D[2024-03-01], {2, 1})
    assert row.portfolio_id == holder.portfolio.id

    assert BlastRadius.for_write("transaction", row) ==
             [holder.portfolio.id, sold_out.portfolio.id]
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

  # User story (ADR-0032 §3; ADR-0039, amendment of 2026-12-03):
  # As the operator's agent reading a portfolio's performance,
  # I want a rate write to reach a portfolio through any booking of a foreign
  # security, whatever its kind,
  # so that no stored walk is served at a rate that was replaced.
  #
  # Acceptance criteria:
  # - A EUR portfolio whose only foreign touch is one booking that names a USD
  #   security, itself booked in EUR, is in the exchange-rate radius, for every
  #   kind of booking there is.
  # - The same booking of a EUR security keeps the portfolio out.
  # - A new kind takes part as soon as `Transaction.kinds/0` names it: it fails
  #   here until its fields are known.
  test "a rate invalidates a portfolio by any kind of booking of a foreign security" do
    [domestic, foreign] =
      for currency <- ["EUR", "USD"], do: create_security!(ticker: nil, currency: currency)

    reached =
      for kind <- Transaction.kinds() do
        [out, into] = for security <- [domestic, foreign], do: booked!(kind, security)
        radius = BlastRadius.for_exchange_rate()
        {kind, domestic: out in radius, foreign: into in radius}
      end

    assert reached == for(kind <- Transaction.kinds(), do: {kind, domestic: false, foreign: true})
  end

  # The id of a new EUR portfolio whose only booking is one of `kind`, in EUR,
  # that names `security`.
  defp booked!(kind, security) do
    world = base_world(name: "#{kind} #{security.currency_code}")
    book_one!(kind, world, security)
    world.portfolio.id
  end

  # A split's row carries its security's currency.
  defp book_one!("split", world, security),
    do: split_row!(world.portfolio, security, ~D[2024-01-10], {2, 1})

  defp book_one!(kind, world, security) do
    trade = %{securities_account_id: world.depot.id, quantity: "10"}
    cash = %{cash_account_id: world.cash.id, gross_amount: "100"}

    fields =
      case kind do
        kind when kind in ~w(buy sell) ->
          Map.merge(trade, %{cash_account_id: world.cash.id, price: "10"})

        kind when kind in ~w(inbound_delivery outbound_delivery) ->
          Map.put(trade, :price, "10")

        "security_transfer" ->
          counter = depot!(world.portfolio, world.cash, "Second depot")
          Map.put(trade, :counter_securities_account_id, counter.id)

        "cash_transfer" ->
          Map.put(cash, :counter_cash_account_id, cash!(world.portfolio, "Second cash").id)

        kind
        when kind in ~w(dividend interest deposit removal fee tax tax_refund balance_adjustment) ->
          cash
      end

    book!(world, kind, Map.merge(fields, %{security_id: security.id, date: ~D[2024-01-10]}))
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

  # User story (E25 S6, F53):
  # As the operator whose pages are served from derived values,
  # I want a research entry or a security event — a write that moves no
  # figure — to leave every portfolio's derived values current,
  # so that a stream of notes does not keep the refresher recomputing every
  # portfolio's walk.
  #
  # Acceptance criteria:
  # - A note append and an event create, update and delete leave every
  #   portfolio's basis version unchanged.
  # - The answer is resolved per struct: the same resource type with a record
  #   of another shape still widens to every portfolio.
  test "note and event writes leave other portfolios' basis versions unchanged" do
    actor = Actor.owner_ui()

    {:ok, portfolio} =
      Portfolios.create_portfolio(actor, %{name: "Radius Folio", base_currency_code: "EUR"})

    {:ok, security} = Catalog.create_security(actor, %{name: "Radius AG", currency_code: "EUR"})
    basis = DataVersion.portfolio_basis(portfolio.id)
    before = DataVersion.current(basis)

    {:ok, _note} =
      Knowledge.append_note(
        actor,
        %{
          security_id: security.id,
          author: "operator",
          kind: "evidence",
          body: "A synthetic observation.",
          source_quality: "unverified",
          as_of: ~D[2026-01-15]
        },
        today: ~D[2026-01-15]
      )

    {:ok, event} =
      Events.create_event(actor, %{
        security_id: security.id,
        kind: "earnings",
        date: ~D[2026-10-15],
        timing: "exact",
        source_quality: "unverified"
      })

    {:ok, event} = Events.update_event(actor, event, %{note: "Moved to the afternoon."})
    {:ok, _event} = Events.delete_event(actor, event)

    assert DataVersion.current(basis) == before
  end

  # Acceptance criteria (ADR-0032 §3.3's allowlist, ADR-0039; ADR-0058 §3, §4):
  # - A note, an event, a crash window's name and a manual crash window move no
  #   portfolio's and no security's figures: none of them is a figure, and the
  #   crash rankings are read at request time. (A halving moves its security's
  #   cycles: security_basis_test.exs.)
  # - The answer is per struct: a record of another shape widens to every
  #   portfolio.
  test "knowledge about a security or a crash moves no figure, per struct" do
    for {type, record} <- [
          {"security_note", %SecurityNote{security_id: 1}},
          {"security_event", %SecurityEvent{security_id: 1}},
          {"crash_window_name", %WindowName{}},
          {"crash_manual_window", %ManualWindow{}}
        ] do
      assert {type, BlastRadius.for_write(type, record)} == {type, []}
      assert {type, BlastRadius.securities_for_write(type, record)} == {type, []}
      assert {type, BlastRadius.for_write(type, Map.from_struct(record))} == {type, :all}
    end
  end
end
