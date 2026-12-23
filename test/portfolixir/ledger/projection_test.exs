defmodule Portfolixir.Ledger.ProjectionTest do
  # What each booking kind does to cash and quantities, and the folds over it,
  # on plain rows (ADR-0011). The reads over stored bookings are
  # cash_balances_test and ledger_holdings_for_portfolio_test.
  use ExUnit.Case, async: true

  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction

  @cash 1
  @cash_b 2
  @depot 11
  @depot_b 12
  @security 21
  @portfolio 31

  defp d(value), do: Decimal.new(value)
  defp plain(figure), do: figure |> Decimal.normalize() |> Decimal.to_string(:normal)

  # A booking of `kind` with every field that kind has; `attrs` change them.
  defp booking(kind, attrs \\ []) do
    %{
      id: 1,
      type: kind,
      date: ~D[2026-04-01],
      currency_code: "EUR",
      portfolio_id: @portfolio,
      cash_account_id: nil,
      counter_cash_account_id: nil,
      securities_account_id: nil,
      counter_securities_account_id: nil,
      security_id: nil,
      quantity: nil,
      price: nil,
      fees: nil,
      taxes: nil,
      gross_amount: nil
    }
    |> Map.merge(fields(kind))
    |> Map.merge(Map.new(attrs))
  end

  defp fields("buy") do
    %{
      cash_account_id: @cash,
      securities_account_id: @depot,
      security_id: @security,
      quantity: d("10"),
      price: d("50"),
      fees: d("5"),
      taxes: d("2"),
      gross_amount: d("507")
    }
  end

  defp fields("sell") do
    %{
      fields("buy")
      | quantity: d("4"),
        price: d("60"),
        fees: d("3"),
        taxes: d("1"),
        gross_amount: d("236")
    }
  end

  defp fields("cash_transfer"),
    do: %{cash_account_id: @cash, counter_cash_account_id: @cash_b, gross_amount: d("50")}

  defp fields(kind) when kind in ~w(inbound_delivery outbound_delivery),
    do: %{securities_account_id: @depot, security_id: @security, quantity: d("3")}

  defp fields("security_transfer"),
    do: Map.put(fields("inbound_delivery"), :counter_securities_account_id, @depot_b)

  defp fields("split"),
    do: %{security_id: @security, split_ratio_numerator: 2, split_ratio_denominator: 1}

  # The cash kinds, and any kind this file has not been taught.
  defp fields(_kind),
    do: %{cash_account_id: @cash, security_id: @security, gross_amount: d("100")}

  # User story (ADR-0011, ADR-0009, ADR-0028 §1):
  # As a maintainer adding a booking kind to the ledger,
  # I want what a kind does to cash and to quantities, and whether it is money
  # or shares from outside, said in one place,
  # so that balances, positions and the performance walk pick it up without an
  # edit in each.
  #
  # Acceptance criteria:
  # - Each kind has its row here: the legs it moves cash and quantity by, and
  #   whether it is a flow from outside. A kind without a row fails.
  # - A trade moves its gross amount, fees and taxes included; where none is
  #   stored, quantity x price with them.
  # - A stated balance sets the account instead of adding to it. A split is a
  #   leg of its own shape, so a fold that does not know it fails.
  # - The kind's cash figure is the leg of its own account (#1209).
  # - A kind the projection does not know raises.
  test "each kind has one effect on cash and quantities" do
    buy = [{@cash, :add, "-507"}]
    sell = [{@cash, :add, "236"}]
    no_gross = [gross_amount: nil]

    # The kind and its fields; the cash legs, the quantity legs, the flow.
    rows = [
      {"deposit", [], [{@cash, :add, "100"}], [], :external},
      {"removal", [], [{@cash, :add, "-100"}], [], :external},
      {"dividend", [], [{@cash, :add, "100"}], [], :internal},
      {"interest", [], [{@cash, :add, "100"}], [], :internal},
      {"tax_refund", [], [{@cash, :add, "100"}], [], :internal},
      {"fee", [], [{@cash, :add, "-100"}], [], :internal},
      {"tax", [], [{@cash, :add, "-100"}], [], :internal},
      {"buy", [], buy, [{@depot, @security, "10"}], :internal},
      {"buy", no_gross, buy, [{@depot, @security, "10"}], :internal},
      {"sell", [], sell, [{@depot, @security, "-4"}], :internal},
      {"sell", no_gross, sell, [{@depot, @security, "-4"}], :internal},
      {"cash_transfer", [], [{@cash, :add, "-50"}, {@cash_b, :add, "50"}], [], :internal},
      {"inbound_delivery", [], [], [{@depot, @security, "3"}], :external},
      {"outbound_delivery", [], [], [{@depot, @security, "-3"}], :external},
      {"security_transfer", [], [], [{@depot, @security, "-3"}, {@depot_b, @security, "3"}],
       :internal},
      {"balance_adjustment", [], [{@cash, :set, "100"}], [], :external},
      {"split", [], [],
       [{:scale, %{portfolio_id: @portfolio, security_id: @security, ratio: {2, 1}}}], :internal}
    ]

    for {kind, attrs, cash, quantities, flow} <- rows do
      booking = booking(kind, attrs)
      effect = Projection.effects(booking)

      moved = for {account, {op, amount}} <- effect.cash, do: {account, op, plain(amount)}

      held =
        for leg <- effect.quantities do
          case leg do
            {:scale, _scale} -> leg
            {depot, security, delta} -> {depot, security, plain(delta)}
          end
        end

      assert {kind, moved, held, effect.external} == {kind, cash, quantities, flow == :external}

      figure = Projection.cash_amount(booking)
      own = for {@cash, _op, amount} <- cash, do: amount
      assert {kind, List.wrap(figure && plain(figure))} == {kind, own}
    end

    taught = for {kind, _attrs, _cash, _quantities, _flow} <- rows, uniq: true, do: kind
    assert Enum.sort(taught) == Enum.sort(Transaction.kinds())

    assert_raise FunctionClauseError, fn -> Projection.effects(booking("share_split")) end
  end

  # User story (ADR-0009, ADR-0011):
  # As a local portfolio maintainer,
  # I want an account's balance folded from its bookings, whatever their
  # order, and a balance I state to stand from its day,
  # so that external cash stays current without mirroring every booking.
  #
  # Acceptance criteria:
  # - Every kind moves the accounts its legs name; a leg without an account is
  #   in no balance.
  # - A stated balance takes in the bookings up to and on its day; later ones
  #   move it. The latest one counts, and may be negative.
  test "a balance sums the bookings since the last stated one" do
    stated = &booking("balance_adjustment", id: &1, date: &2, gross_amount: d(&3))
    deposit = &booking("deposit", id: &1, date: &2, gross_amount: d(&3))
    [january, may, june] = [~D[2026-01-01], ~D[2026-05-01], ~D[2026-06-01]]

    rows = [
      # 100 - 100 + 3 x 100 - 2 x 100 - 507 + 236 - 50.
      {"each kind once",
       for(kind <- Transaction.kinds(), kind != "balance_adjustment", do: booking(kind)),
       %{@cash => "-221", @cash_b => "50"}},
      {"stated, with a booking on its day and one after",
       [
         booking("removal", id: 4, date: ~D[2026-06-05], gross_amount: d("250")),
         deposit.(1, january, "1000"),
         stated.(2, june, "4250"),
         deposit.(3, june, "100")
       ], %{@cash => "4000"}},
      {"stated twice", [stated.(2, june, "-50"), stated.(1, may, "1000")], %{@cash => "-50"}},
      {"no account", [booking("deposit", cash_account_id: nil)], %{}}
    ]

    for {name, bookings, balances} <- rows do
      folded = Projection.cash_balances(bookings)

      assert {name, Map.new(folded, fn {id, balance} -> {id, plain(balance)} end)} ==
               {name, balances}
    end
  end

  # User story (ADR-0011; ADR-0028 §1, §3):
  # As a local portfolio maintainer whose shares are bought, delivered, moved
  # and split,
  # I want the quantity a depot holds folded from its bookings,
  # so that every read counts the same shares.
  #
  # Acceptance criteria:
  # - Every kind moves the depots its legs name; an emptied position is gone.
  # - A split scales what its own portfolio held before the day, whatever the
  #   ids, to six places, and nothing in another portfolio.
  test "a position sums the quantities, scaled by its portfolio's splits" do
    before = ~D[2026-03-01]

    rows = [
      # 10 - 4 + 3 - 3 - 3; the split of the day finds nothing held yet.
      {"each kind once", Enum.map(Transaction.kinds(), &booking/1),
       %{@depot => "3", @depot_b => "3"}},
      {"bought and delivered out",
       [booking("buy"), booking("outbound_delivery", id: 2, quantity: d("10"))], %{}},
      {"a split after a buy", [booking("buy", date: before), booking("split", id: 2)],
       %{@depot => "20"}},
      {"a split that does not come out even",
       [
         booking("buy", date: before),
         booking("split", id: 2, split_ratio_numerator: 1, split_ratio_denominator: 3)
       ], %{@depot => "3.333333"}},
      {"another portfolio's split",
       [booking("buy", date: before), booking("split", id: 2, portfolio_id: 99)],
       %{@depot => "10"}},
      {"a buy on the split's day",
       [booking("buy", date: before), booking("buy", id: 2), booking("split", id: 3)],
       %{@depot => "30"}}
    ]

    for {name, bookings, held} <- rows do
      folded = Positions.calculate(bookings)

      assert {name, Map.new(folded, fn {key, quantity} -> {key, plain(quantity)} end)} ==
               {name, Map.new(held, fn {depot, quantity} -> {{depot, @security}, quantity} end)}
    end
  end

  # User story (#1209):
  # As the operator reading the transaction history,
  # I want a row's amount to be the cash its booking moved in its account, read
  # from the leg the balance folds,
  # so that the column and the balance can never disagree.
  #
  # Acceptance criteria:
  # - Fees and taxes are in a buy's figure and out of a sale's; a sale whose
  #   fees exceed its proceeds moves negative cash. A stored gross amount is
  #   taken as it is.
  # - A figure of zero has no sign; a stated balance is that balance, sign
  #   kept; a booking that moves no cash has none.
  # - A transfer's figure is its sending account's.
  test "a booking's cash figure is what it moved in its own account" do
    bare =
      &booking(&1, quantity: d(&2), price: d(&3), fees: d(&4), taxes: d(&5), gross_amount: nil)

    rows = [
      {"a buy", bare.("buy", "20", "48.20", "1.00", "0"), "-965"},
      {"a sale", bare.("sell", "5", "60", "1.00", "0.50"), "298.5"},
      {"a sale below its costs", bare.("sell", "1", "0", "1.00", "0"), "-1"},
      {"a buy at no cost", bare.("buy", "1", "0", "0", "0"), "0"},
      {"a buy with its amount stored", booking("buy", gross_amount: d("806.00")), "-806"},
      {"a sale with its amount stored", booking("sell", gross_amount: d("240")), "240"},
      {"an overdraft stated", booking("balance_adjustment", gross_amount: d("-12.50")), "-12.5"},
      {"a transfer", booking("cash_transfer"), "-50"},
      {"a delivery", booking("inbound_delivery"), nil}
    ]

    for {name, booking, figure} <- rows do
      amount = Projection.cash_amount(booking)
      assert {name, amount && plain(amount)} == {name, figure}
    end
  end

  # User story (#414):
  # As a maintainer reading one account's history,
  # I want each row to carry the balance the account stood at after it,
  # so that I can follow the money down the page instead of adding it up.
  #
  # Acceptance criteria:
  # - The balances run in the order of the days, with a stated balance last in
  #   its own, which sets the figure instead of adding to it.
  # - A row of another account carries none; a transfer moves both its
  #   accounts, each in its own series.
  # - The last one is the account's balance: one arithmetic, not two.
  test "a running balance follows one account's bookings in the order of their days" do
    [january, february, june, july] = [
      ~D[2026-01-01],
      ~D[2026-02-01],
      ~D[2026-06-01],
      ~D[2026-07-01]
    ]

    deposit = &booking("deposit", id: &1, date: &2, gross_amount: d(&3))
    transfer = booking("cash_transfer", id: 2, date: february, gross_amount: d("250"))

    # The bookings; the account read, and the balance after each booking's id.
    rows = [
      {"a deposit, a buy and a fee",
       [
         booking("fee", id: 3, date: june, gross_amount: d("10")),
         booking("buy", id: 2, date: february, gross_amount: d("200")),
         deposit.(1, january, "1000")
       ], @cash, %{1 => "1000", 2 => "800", 3 => "790"}},
      {"written newest first",
       [
         booking("removal", id: 1, date: june, gross_amount: d("300")),
         deposit.(2, january, "1000")
       ], @cash, %{2 => "1000", 1 => "700"}},
      {"a stated balance",
       [
         deposit.(1, january, "1000"),
         booking("balance_adjustment", id: 2, date: june, gross_amount: d("42")),
         deposit.(3, june, "5"),
         deposit.(4, july, "8")
       ], @cash, %{1 => "1000", 3 => "1005", 2 => "42", 4 => "50"}},
      {"another account's deposit",
       [
         deposit.(1, january, "1000"),
         booking("deposit", id: 2, date: february, cash_account_id: @cash_b)
       ], @cash, %{1 => "1000"}},
      {"a transfer, sent", [deposit.(1, january, "1000"), transfer], @cash,
       %{1 => "1000", 2 => "750"}},
      {"a transfer, received", [deposit.(1, january, "1000"), transfer], @cash_b, %{2 => "250"}}
    ]

    for {name, bookings, account, balances} <- rows do
      series = Projection.cash_balance_series(bookings, account)

      assert {name, Map.new(series, fn {id, balance} -> {id, plain(balance)} end)} ==
               {name, balances}

      last = bookings |> Projection.replay_sort() |> Enum.filter(&series[&1.id]) |> List.last()
      assert {name, series[last.id]} == {name, Projection.cash_balances(bookings)[account]}
    end
  end
end
