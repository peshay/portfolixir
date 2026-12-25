defmodule Portfolixir.Ledger.StatedCashTest do
  # ADR-0053, amendment of 2026-11-02 and second one of 2026-12-24. Risk tier
  # (how a stored booking is corrected, ADR-0036): every figure is an exact
  # Decimal, every figure synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.PPExport,
    only: [apply!: 2, csv: 1, isin: 2, json: 1, num: 1, parse!: 1, parse!: 2, purchase: 5]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 0, book!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.StatedCash
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Repo

  @required "is required when quantity, price, fees, taxes or buy/sell change on a booking that stores its cash"
  @settlement "is required when quantity, price, fees, taxes, buy/sell or the cash change on a booking that stores its settlement"
  @blank "can't be blank"
  @in_pounds "is stored in USD: state it in GBP"
  @anew "is required when quantity, price or currency change: the stored amount belongs to the old figures"

  setup do
    world = base_world()

    %{
      world: world,
      security: create_security!(name: "Stated Cash Co", ticker: "SCC", currency: "EUR"),
      foreign: create_security!(name: "Larchwood Test Inc.", ticker: "LTI", currency: "USD"),
      twin: create_security!(name: "Larchwood Test Corp.", ticker: "LTC", currency: "USD"),
      pound: create_security!(name: "Larchwood Test plc", ticker: "LTP", currency: "GBP")
    }
  end

  # The stored trades the tables edit, each with its cash as a file or a
  # statement gave it.
  #
  # - `:buy`: 10 at 80.00, fees 5.00, taxes 1.00: 806.00.
  # - `:sell`: 4 at 90.00, fees 3.00, taxes 2.50: 354.50.
  # - `:penny`: 100,000 at 0.11: 11,000.00.
  # - `:fraction`: 2.9 at 34.15, which is 99.035: 99.04.
  # - `:legless`: the buy in a USD security, booked in EUR without its
  #   settlement (ADR-0015, amendment of 2026-11-01): 806.00.
  # - `:abroad`: the USD security paid in EUR as an import books it, 10 at
  #   181.818 EUR: 1,818.18 EUR = 2,000.00 USD.
  # - `:abroad_sell`: 4 of it at 90.00 EUR, fees 3.00, taxes 2.50: 354.50,
  #   settled 360.00 EUR = 450.00 USD.
  # - `:abroad_no_cash`: the same buy without its cash, as an import before the
  #   cash was stored left it: its account pays quantity × price.
  # - `:in_dollars`: 10 at 200.00 USD, as the drawer books it: 1,818.18 EUR =
  #   2,000.00 USD.
  # - `:credited`: a dividend of the USD security, 806.00 EUR = 900.00 USD.
  # - `:coupon`: an interest of the same amounts, which may name no security.
  # - `:delivered`: a delivery of 10 of it at 181.818 EUR, 1,818.18 EUR =
  #   2,000.00 USD.
  defp stored!(:buy, w), do: import_trade!(w, w.security, "buy", ~w(10 80.00 5.00 1.00 806.00))
  defp stored!(:sell, w), do: import_trade!(w, w.security, "sell", ~w(4 90.00 3.00 2.50 354.50))

  defp stored!(:penny, w),
    do: import_trade!(w, w.security, "buy", ~w(100000 0.11 0 0 11000.00))

  defp stored!(:fraction, w),
    do: import_trade!(w, w.security, "buy", ~w(2.9 34.15 0 0 99.04))

  defp stored!(:legless, w),
    do: import_trade!(w, w.foreign, "buy", ~w(10 80.00 5.00 1.00 806.00))

  defp stored!(:abroad, w) do
    legs = settled("1818.18", "2000.00", "0.90909")
    import_trade!(w, w.foreign, "buy", ~w(10 181.818 0 0 1818.18), legs)
  end

  defp stored!(:abroad_sell, w) do
    legs = settled("360.00", "450.00", "0.8")
    import_trade!(w, w.foreign, "sell", ~w(4 90.00 3.00 2.50 354.50), legs)
  end

  defp stored!(:in_dollars, w) do
    legs = Map.put(settled("1818.18", "2000.00", "0.90909"), :currency_code, "USD")
    import_trade!(w, w.foreign, "buy", ~w(10 200.00 0 0 1818.18), legs)
  end

  defp stored!(:abroad_no_cash, w) do
    legs = settled("1818.18", "2000.00", "0.90909")
    import_trade!(w, w.foreign, "buy", ["10", "181.818", "0", "0", nil], legs)
  end

  defp stored!(:credited, w), do: credit!(w, "dividend")
  defp stored!(:coupon, w), do: credit!(w, "interest")

  defp stored!(:delivered, %{world: world} = w) do
    legs = settled("1818.18", "2000.00", "0.90909")
    fields = Map.merge(legs, %{quantity: "10", price: "181.818", gross_amount: "1818.18"})
    book!(world, "inbound_delivery", Map.merge(trade_attrs(world, w.foreign), fields))
  end

  defp credit!(%{world: world, foreign: foreign}, kind) do
    legs = settled("806.00", "900.00", "0.895556")
    fields = Map.put(legs, :gross_amount, "806.00")
    book!(world, kind, Map.merge(trade_attrs(world, foreign), fields))
  end

  defp settled(settlement, security, rate),
    do: %{settlement_amount: settlement, security_amount: security, settlement_fx_rate: rate}

  defp import_trade!(%{world: world}, security, type, figures, fields \\ %{}) do
    [quantity, price, fees, taxes, cash] = figures

    world
    |> trade_attrs(security)
    |> Map.merge(%{
      type: type,
      quantity: quantity,
      price: price,
      fees: fees,
      taxes: taxes,
      gross_amount: cash
    })
    |> Map.merge(fields)
    |> MergeWorlds.import_row!("#{type}-#{security.id}-#{System.unique_integer([:positive])}")
  end

  defp trade_attrs(world, security) do
    %{
      portfolio_id: world.portfolio.id,
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      security_id: security.id,
      date: ~D[2026-03-02],
      currency_code: "EUR"
    }
  end

  defp edit(row, attrs), do: Ledger.update_transaction(Actor.owner_ui(), row, attrs)

  # What an edit leaves: the cash stored, or the messages on the cash. An
  # edit that is stored changes the fields it names and no other, a refused
  # one none.
  defp outcome(row, attrs) do
    before = figures(row)

    case edit(row, attrs) do
      {:ok, _updated} ->
        named = Map.keys(attrs)
        assert Map.drop(figures(row), named) == Map.drop(before, named)
        {:stored, figures(row)["gross_amount"]}

      {:error, changeset} ->
        assert figures(row) == before
        {:refused, errors_on(changeset)[:gross_amount]}
    end
  end

  # Every field an edit could move, by name, its figures as plain text.
  defp figures(%{id: id}) do
    Transaction
    |> Repo.get!(id)
    |> Map.take(Transaction.__schema__(:fields) -- [:updated_at])
    |> Map.new(fn
      {field, %Decimal{} = value} -> {to_string(field), digits(value)}
      {field, value} -> {to_string(field), value}
    end)
  end

  defp mismatch(expected),
    do: {:refused, ["does not match quantity × price, fees and taxes — expected #{expected}"]}

  # User story:
  # As the operator whose trade carries a settlement amount,
  # I want the stated-cash rule to call a trade "booked in its cash account's
  # currency" only when its currency, its cash account and its security are
  # all known and the first two agree,
  # so that a trade the rule cannot place (an update that clears its cash
  # account or its security, a currency not given) keeps the exemption its
  # settlement amount gives it, and is left to the required fields' own
  # refusal.
  test "a trade the rule cannot place keeps the settlement amount's exemption",
       %{world: world, security: security, foreign: foreign} = context do
    assert StatedCash.in_account_currency?("EUR", world.cash.id, security.id)
    assert StatedCash.in_account_currency?("EUR", world.cash.id, foreign.id)

    for {currency, cash_id, security_id} <- [
          {"USD", world.cash.id, security.id},
          {nil, world.cash.id, security.id},
          {"EUR", nil, security.id},
          {"EUR", world.cash.id, nil}
        ] do
      refute StatedCash.in_account_currency?(currency, cash_id, security_id)
    end

    settled = %{stored!(:buy, context) | settlement_amount: Decimal.new("800.00")}

    assert StatedCash.applies?(settled)
    refute StatedCash.applies?(%{settled | cash_account_id: nil})
    refute StatedCash.applies?(%{settled | security_id: nil})

    assert StatedCash.applies?(stored!(:abroad, context))
    assert StatedCash.applies?(stored!(:abroad_no_cash, context))
    refute StatedCash.applies?(stored!(:in_dollars, context))
  end

  # User story:
  # As the operator correcting a trade whose cash is the broker's figure,
  # I want an edit of its quantity, price, fees, taxes or side to state the
  # cash too,
  # so that the cash balance and the lot never read two costs for one
  # booking, and the broker's figure is never overwritten by a guess.
  #
  # Acceptance criteria (ADR-0053, amendment of 2026-11-02, point 1):
  # - Each of the five, changed without a cash, is refused on it; an empty
  #   cash states none. A trade stored without its settlement follows the
  #   rule in its stored currency.
  # - The cash cleared alone is refused as blank: it would be worked out
  #   anew. A cash that does not read is refused as unreadable, alone.
  # - The booking is as it was.
  test "a changed figure without a stated cash is refused", context do
    rows = [
      {:buy, %{"quantity" => "11"}, @required},
      {:buy, %{"price" => "81.00"}, @required},
      {:buy, %{"fees" => "6.00"}, @required},
      {:buy, %{"taxes" => "0"}, @required},
      {:buy, %{"type" => "sell"}, @required},
      {:sell, %{"price" => "91.00"}, @required},
      {:legless, %{"price" => "81.00"}, @required},
      {:buy, %{"price" => "81.00", "gross_amount" => nil}, @required},
      {:buy, %{"gross_amount" => nil}, @blank},
      {:buy, %{"gross_amount" => ""}, @blank},
      {:buy, %{"price" => "81.00", "gross_amount" => "abc"}, "is invalid"}
    ]

    outcomes =
      for {stored, attrs, _message} <- rows,
          do: {stored, attrs, outcome(stored!(stored, context), attrs)}

    assert outcomes == for({s, attrs, message} <- rows, do: {s, attrs, {:refused, [message]}})
  end

  # User story:
  # As the operator stating the cash of a corrected trade,
  # I want it held against the new figures,
  # so that a typo in either is refused with the cash the figures give,
  # while the broker's rounding stands.
  #
  # Acceptance criteria (ADR-0053, amendment of 2026-11-02, point 1):
  # - The cash is quantity × price plus fees and taxes on a buy, less them
  #   on a sell, within a cent. Both are rounded to the cent first: 2.9 at
  #   34.51 are 100.079, read as 100.08, so 100.09 is a cent off.
  # - A price the edit leaves as stored carries its own rounding too:
  #   quantity × half a unit of its last digit, 0.05 for 10 at 80.00. A
  #   price the edit sets carries none, however many shares it prices:
  #   100,000 at 0.10 allow a cent, not 500.01.
  # - A cash stated alone is held against the stored figures.
  # - A trade worth nothing, without a cost, states an empty cash: none moves.
  # - A trade stored without its settlement stays in its stored currency.
  test "a stated cash is stored within its tolerance and refused beyond it", context do
    rows = [
      {:buy, %{"price" => "81", "gross_amount" => "816"}, {:stored, "816"}},
      {:buy, %{"price" => "81", "gross_amount" => "816.01"}, {:stored, "816.01"}},
      {:buy, %{"price" => "81", "gross_amount" => "816.02"}, mismatch("816.00")},
      {:buy, %{"price" => "81", "gross_amount" => "806"}, mismatch("816.00")},
      {:buy, %{"fees" => "6", "gross_amount" => "807.06"}, {:stored, "807.06"}},
      {:buy, %{"fees" => "6", "gross_amount" => "807.07"}, mismatch("807.00")},
      {:buy, %{"gross_amount" => "806.06"}, {:stored, "806.06"}},
      {:buy, %{"gross_amount" => "806.07"}, mismatch("806.00")},
      {:buy, %{"gross_amount" => "5000"}, mismatch("806.00")},
      {:buy, %{"type" => "sell", "gross_amount" => "794"}, {:stored, "794"}},
      {:buy, %{"type" => "sell", "gross_amount" => "806"}, mismatch("794.00")},
      {:sell, %{"price" => "91", "gross_amount" => "358.5"}, {:stored, "358.5"}},
      {:sell, %{"price" => "91", "gross_amount" => "369.5"}, mismatch("358.50")},
      {:penny, %{"price" => "0.1", "gross_amount" => "10000.01"}, {:stored, "10000.01"}},
      {:penny, %{"price" => "0.1", "gross_amount" => "10000.02"}, mismatch("10000.00")},
      {:penny, %{"price" => "0.1", "gross_amount" => "10499"}, mismatch("10000.00")},
      {:fraction, %{"price" => "34.51", "gross_amount" => "100.09"}, {:stored, "100.09"}},
      {:fraction, %{"price" => "34.51", "gross_amount" => "100.094"}, {:stored, "100.094"}},
      {:fraction, %{"price" => "34.51", "gross_amount" => "100.1"}, mismatch("100.08")},
      {:legless, %{"price" => "81", "gross_amount" => "816"}, {:stored, "816"}},
      {:fraction, %{"price" => "0", "gross_amount" => nil}, {:stored, nil}},
      {:buy, %{"price" => "0", "gross_amount" => nil}, {:refused, [@required]}}
    ]

    outcomes =
      for {stored, attrs, _outcome} <- rows do
        row = stored!(stored, context)
        outcome = outcome(row, attrs)

        if match?({:stored, _}, outcome),
          do: assert(Map.take(figures(row), Map.keys(attrs)) == attrs)

        {stored, attrs, outcome}
      end

    assert outcomes == rows
  end

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015):
  # As the operator correcting an imported trade of a dollar security paid
  # from my euro account,
  # I want its settlement stated with its cash when a figure changes,
  # so that the euros the account moved, the dollars they bought and the
  # shares never tell of two trades.
  #
  # Acceptance criteria:
  # - A changed quantity, price, fee, tax or side alone is refused on the
  #   cash, on the settlement amount and on the security amount; so is one
  #   that leaves out or empties any of them, on that one. A cash changed
  #   alone asks for the other two. A trade that stores no cash is asked for
  #   the two it stores.
  # - The same where the edit books the trade in its security's currency, and
  #   where it brings one priced in dollars, a dividend or a delivery into
  #   its account's currency: the dollars of the old size are never left.
  # - The booking is as it was.
  test "a trade booked in its account's currency is refused on each amount left out", context do
    all = ~w(gross_amount settlement_amount security_amount)a
    both = ~w(settlement_amount security_amount)a
    halved = %{"quantity" => "5", "gross_amount" => "909.09"}
    in_euros = Map.put(halved, "settlement_amount", "909.09")
    in_dollars = %{"currency_code" => "USD", "price" => "200", "quantity" => "5"}
    bought = Map.merge(in_euros, %{"type" => "buy", "price" => "181.818"})

    rows = [
      {:abroad, %{"quantity" => "5"}, all},
      {:abroad, %{"price" => "190.00"}, all},
      {:abroad, %{"fees" => "1.00"}, all},
      {:abroad, %{"taxes" => "1.00"}, all},
      {:abroad, %{"type" => "sell"}, all},
      {:abroad_sell, %{"quantity" => "2"}, all},
      {:abroad_sell, %{"price" => "91.00"}, all},
      {:abroad, halved, both},
      {:abroad, in_euros, [:security_amount]},
      {:abroad, Map.put(in_euros, "security_amount", nil), [:security_amount]},
      {:abroad, Map.merge(in_euros, %{"settlement_amount" => "", "security_amount" => "1000"}),
       [:settlement_amount]},
      {:abroad, %{"gross_amount" => "1818.19"}, both},
      {:abroad_no_cash, %{"quantity" => "5"}, both},
      {:abroad_no_cash, %{"quantity" => "5", "settlement_amount" => "909.09"},
       [:security_amount]},
      {:abroad, in_dollars, all},
      {:abroad, %{"currency_code" => "USD", "price" => "100"}, all},
      {:abroad, Map.merge(in_dollars, in_euros), [:security_amount]},
      {:in_dollars, Map.merge(in_euros, %{"currency_code" => "EUR", "price" => "181.818"}),
       [:security_amount]},
      {:credited, bought, [:security_amount]},
      {:credited, Map.merge(bought, %{"currency_code" => "USD", "price" => "200"}),
       [:security_amount]},
      {:credited, %{"type" => "buy", "quantity" => "10", "price" => "80.6"}, both},
      {:delivered, bought, [:security_amount]}
    ]

    outcomes =
      for {stored, attrs, _fields} <- rows, do: {stored, attrs, refusals(stored, attrs, context)}

    assert outcomes ==
             for({stored, attrs, fields} <- rows, do: {stored, attrs, Map.new(fields, &asked/1)})
  end

  defp asked(:gross_amount), do: {:gross_amount, [@required]}
  defp asked(leg), do: {leg, [@settlement]}

  # Every reason an edit is refused for, by field; the row is as it was.
  defp refusals(stored, attrs, context) do
    row = stored!(stored, context)
    before = figures(row)

    case edit(row, of_security(attrs, context)) do
      {:error, changeset} ->
        assert figures(row) == before
        errors_on(changeset)

      {:ok, _updated} ->
        {:stored, figures(row)}
    end
  end

  # A row names the security it moves a trade to by its key in the context,
  # none by nil.
  defp of_security(%{"security_id" => key} = attrs, context) when not is_nil(key),
    do: %{attrs | "security_id" => Map.fetch!(context, key).id}

  defp of_security(attrs, _context), do: attrs

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015):
  # As the operator who gives such a trade another security or empties one of
  # its amounts,
  # I want to be asked for the amount instead of having it relabelled or lost,
  # so that dollars are never read as pounds and a position keeps its cost.
  #
  # Acceptance criteria:
  # - A security in a third currency asks for the security amount in it,
  #   naming both; with a changed quantity every amount is asked for. Another
  #   dollar security changes nothing.
  # - Each amount set to null or blank alone "can't be blank", as the cash.
  test "an amount is never read in another currency, nor emptied alone", context do
    to_pounds = %{"security_id" => :pound}
    blank = [@blank]

    rows = [
      {:abroad, to_pounds, %{security_amount: [@in_pounds]}},
      {:abroad_no_cash, to_pounds, %{security_amount: [@in_pounds]}},
      {:abroad, Map.put(to_pounds, "quantity", "5"),
       Map.new(~w(gross_amount settlement_amount security_amount)a, &asked/1)},
      {:abroad, %{"security_amount" => ""}, %{security_amount: blank}},
      {:abroad, %{"settlement_amount" => nil}, %{settlement_amount: blank}},
      {:abroad, %{"settlement_amount" => nil, "security_amount" => nil},
       %{settlement_amount: blank, security_amount: blank}},
      {:abroad_no_cash, %{"security_amount" => nil}, %{security_amount: blank}}
    ]

    outcomes =
      for {stored, attrs, _errors} <- rows, do: {stored, attrs, refusals(stored, attrs, context)}

    assert outcomes == rows

    moved = stored!(:abroad, context)
    assert outcome(moved, of_security(%{"security_id" => :twin}, context)) == {:stored, "1818.18"}
  end

  # User story (ADR-0053, second amendment of 2026-12-24; ADR-0015):
  # As the operator stating the three amounts of such a corrected trade,
  # I want them held against its new figures and against each other,
  # so that a typo in one is named and the broker's rounding stands.
  #
  # Acceptance criteria:
  # - The cash agrees with quantity × price with the fees and taxes, all in
  #   the account's currency, to the cent; an unchanged price keeps its own
  #   rounding, 5 × 0.0005 for 181.818.
  # - The settlement amount agrees with that cash (ADR-0015's guard), and
  #   the rate is what the two amounts give, also where one of them alone
  #   changes.
  # - A trade the edit books in its security's currency, or brings from
  #   there, is stored with the amounts it states. One brought from there with
  #   its price alone keeps its own: they agree with the new figures.
  # - A trade without a cash is stored without one, and one stated for it is
  #   held against the figures.
  test "the amounts stated for a trade in its account's currency agree with its figures",
       context do
    halved = &Map.merge(%{"quantity" => "5"}, legs(&1, &2, &3))
    wrong = %{gross_amount: ["does not match quantity × price, fees and taxes — expected 909.09"]}

    apart = %{
      gross_amount: [
        "must equal the settlement amount plus fees and taxes (1818.18), within 0.01"
      ]
    }

    no_cash = Map.delete(halved.("909.09", "909.09", "1000"), "gross_amount")
    in_dollars = %{"currency_code" => "USD", "price" => "200"}
    in_euros = %{"currency_code" => "EUR", "price" => "181.818"}
    in_pounds = %{"security_id" => :pound, "security_amount" => "1545.45"}

    rows = [
      {:abroad, halved.("909.09", "909.09", "1000"), ~w(909.09 909.09 1000 0.90909)},
      {:abroad, Map.merge(halved.("909.09", "909.09", "1000"), in_dollars),
       ~w(909.09 909.09 1000 0.90909)},
      {:in_dollars, Map.merge(halved.("909.09", "909.09", "1000"), in_euros),
       ~w(909.09 909.09 1000 0.90909)},
      {:in_dollars, in_euros, ~w(1818.18 1818.18 2000 0.90909)},
      {:abroad_no_cash, no_cash, [nil | ~w(909.09 1000 0.90909)]},
      {:abroad_no_cash, halved.("909.09", "909.09", "1000"), ~w(909.09 909.09 1000 0.90909)},
      {:abroad_no_cash, halved.("1818.18", "1818.18", "2000"), wrong},
      {:abroad, in_pounds, ~w(1818.18 1818.18 1545.45 1.176473)},
      {:abroad, %{"security_amount" => "2010"}, ~w(1818.18 1818.18 2010 0.904567)},
      {:abroad, halved.("909.1", "909.1", "1000"), ~w(909.1 909.1 1000 0.9091)},
      {:abroad, halved.("909.11", "909.11", "1000"), wrong},
      {:abroad, halved.("1818.18", "1818.18", "2000"), wrong},
      {:abroad, halved.("909.09", "1818.18", "2000"), apart},
      {:abroad, Map.merge(%{"price" => "190"}, legs("1900", "1900", "2090")),
       ~w(1900 1900 2090 0.909091)},
      {:abroad, Map.merge(%{"fees" => "5"}, legs("1823.18", "1818.18", "2000")),
       ~w(1823.18 1818.18 2000 0.90909)},
      {:abroad_sell, Map.merge(%{"quantity" => "2"}, legs("174.5", "180", "225")),
       ~w(174.5 180 225 0.8)},
      {:abroad_sell, Map.merge(%{"taxes" => "0"}, legs("357", "360", "450")), ~w(357 360 450 0.8)}
    ]

    outcomes =
      for {stored, attrs, _outcome} <- rows do
        row = stored!(stored, context)

        case edit(row, of_security(attrs, context)) do
          {:ok, _updated} ->
            assert Map.take(figures(row), Map.keys(attrs)) == of_security(attrs, context)
            fields = ~w(gross_amount settlement_amount security_amount settlement_fx_rate)
            {stored, attrs, Enum.map(fields, &figures(row)[&1])}

          {:error, changeset} ->
            {stored, attrs, errors_on(changeset)}
        end
      end

    assert outcomes == rows
  end

  defp legs(cash, settlement, security) do
    %{
      "gross_amount" => cash,
      "settlement_amount" => settlement,
      "security_amount" => security
    }
  end

  # User story (ADR-0053, third amendment of 2026-12-24; ADR-0015; #1698):
  # As the operator correcting a trade priced in its security's currency,
  # I want each amount it stores stated with a changed quantity, price or
  # booking currency,
  # so that the account never pays for ten shares what the holding counts as
  # five.
  #
  # Acceptance criteria:
  # - A changed quantity or price alone is refused on the cash, on the
  #   settlement amount and on the security amount; one that leaves out or
  #   empties any of them, on that one.
  # - So is the booking currency changed alone to the security's: the price of
  #   181.818 would be read in dollars beside 2,000.00 USD.
  # - A security in a third currency, with the booking currency, asks for the
  #   three.
  # - The booking is as it was.
  test "a trade priced in its security's currency is refused on each amount left out", context do
    all = ~w(gross_amount settlement_amount security_amount)a
    stated = legs("909.09", "909.09", "1000")
    halved = Map.put(stated, "quantity", "5")

    rows = [
      {:in_dollars, %{"quantity" => "5"}, all},
      {:in_dollars, %{"price" => "210"}, all},
      {:in_dollars, Map.delete(halved, "gross_amount"), [:gross_amount]},
      {:in_dollars, Map.delete(halved, "settlement_amount"), [:settlement_amount]},
      {:in_dollars, Map.delete(halved, "security_amount"), [:security_amount]},
      {:in_dollars, Map.put(halved, "security_amount", ""), [:security_amount]},
      {:abroad, %{"currency_code" => "USD"}, all},
      {:in_dollars, %{"security_id" => :pound, "currency_code" => "GBP"}, all}
    ]

    outcomes =
      for {stored, attrs, _fields} <- rows, do: {stored, attrs, refusals(stored, attrs, context)}

    assert outcomes ==
             for(
               {stored, attrs, fields} <- rows,
               do: {stored, attrs, Map.new(fields, &{&1, [@anew]})}
             )
  end

  # User story (ADR-0053, third amendment of 2026-12-24; ADR-0015; #1698):
  # As the operator stating the amounts of a trade priced in dollars,
  # I want the dollars held against its quantity and its price,
  # so that the holding's cost and the settlement tell of one trade.
  #
  # Acceptance criteria:
  # - The three amounts of the new figures are stored, and the rate is what
  #   the two settlement amounts give.
  # - A security amount agrees with quantity × price within the price's own
  #   rounding and a cent, 5 × 0.005 + 0.01 for 200.00, also for a price the
  #   edit sets: 3 at 33.33 are the 100.00 a statement prints. One beyond it
  #   is refused with the amount the figures give, also when it is stated
  #   alone.
  # - A changed fee or side states the cash alone, as the settlement guard
  #   asks.
  # - A trade worth nothing states no cash: none moves.
  test "a security amount agrees with quantity × price", context do
    five = &Map.merge(%{"quantity" => "5"}, legs("909.09", "909.09", &1))
    worthless = Map.merge(%{"price" => "0"}, legs(nil, "0", "0"))

    rows = [
      {:in_dollars, five.("1000"), ~w(909.09 909.09 1000 0.90909)},
      {:in_dollars, five.("1000.03"), ~w(909.09 909.09 1000.03 0.909063)},
      {:in_dollars, five.("1000.04"), not_figures("1000.00")},
      {:in_dollars, five.("2000"), not_figures("1000.00")},
      {:in_dollars,
       Map.merge(%{"quantity" => "3", "price" => "33.33"}, legs("90.91", "90.91", "100")),
       ~w(90.91 90.91 100 0.9091)},
      {:in_dollars, %{"security_amount" => "1000"}, not_figures("2000.00")},
      {:in_dollars, %{"fees" => "5", "gross_amount" => "1823.18"},
       ~w(1823.18 1818.18 2000 0.90909)},
      {:in_dollars, %{"type" => "sell"}, ~w(1818.18 1818.18 2000 0.90909)},
      {:in_dollars, worthless, [nil | ~w(0 0 0.90909)]},
      {:abroad, Map.put(legs("1818.18", "1818.18", "1818.18"), "currency_code", "USD"),
       ~w(1818.18 1818.18 1818.18 1)},
      {:abroad, Map.put(legs("1818.18", "1818.18", "2000"), "currency_code", "USD"),
       not_figures("1818.18")}
    ]

    outcomes =
      for {stored, attrs, _outcome} <- rows do
        row = stored!(stored, context)

        case edit(row, attrs) do
          {:ok, _updated} ->
            fields = ~w(gross_amount settlement_amount security_amount settlement_fx_rate)
            {stored, attrs, Enum.map(fields, &figures(row)[&1])}

          {:error, changeset} ->
            {stored, attrs, errors_on(changeset)}
        end
      end

    assert outcomes == rows
  end

  defp not_figures(expected),
    do: %{security_amount: ["does not match quantity × price — expected #{expected}"]}

  # User story (ADR-0053, third amendment of 2026-12-24; #1698):
  # As the operator or the agent booking a trade priced in its security's
  # currency,
  # I want a security amount that its quantity and price do not give refused,
  # so that the contradiction is never stored in the first place.
  #
  # Acceptance criteria:
  # - A buy and a sell of 10 at 200.00 USD with a security amount of 1,000.00
  #   USD are refused on it, naming 2,000.00; so is a trade in one currency.
  # - The amount within the price's rounding is stored: 3 at 33.33 beside
  #   100.00. A trade without a security amount is stored without one.
  # - A trade booked in its account's currency is not compared: its quantity ×
  #   price is in another currency than its security amount.
  test "a new trade's security amount agrees with quantity × price",
       %{world: world} = context do
    dollars = %{currency_code: "USD", quantity: "10", price: "200.00", gross_amount: "1818.18"}
    legs = &Map.put(dollars, :security_amount, &1)
    settled = &Map.merge(legs.(&1), %{settlement_amount: "1818.18"})
    thirds = %{quantity: "3", price: "33.33", gross_amount: "90.91", settlement_amount: "90.91"}

    rows = [
      {:foreign, "buy", settled.("1000"), not_figures("2000.00")},
      {:foreign, "sell", settled.("1000"), not_figures("2000.00")},
      {:foreign, "buy", settled.("2000"), "2000"},
      {:foreign, "buy", Map.merge(settled.("100"), thirds), "100"},
      {:foreign, "buy", Map.put(dollars, :settlement_fx_rate, "0.90909"), nil},
      {:foreign, "buy", Map.put(legs.("1000"), :settlement_fx_rate, "0.90909"),
       not_figures("2000.00")},
      {:foreign, "buy", %{settled.("2000") | currency_code: "EUR", price: "181.818"}, "2000"},
      {:security, "buy",
       %{
         currency_code: "EUR",
         quantity: "10",
         price: "80",
         gross_amount: "800",
         security_amount: "900"
       }, not_figures("800.00")}
    ]

    outcomes =
      for {of, type, fields, _outcome} <- rows do
        attrs =
          world
          |> trade_attrs(Map.fetch!(context, of))
          |> Map.merge(fields)
          |> Map.put(:type, type)

        case Ledger.create_transaction(Actor.owner_ui(), attrs) do
          {:ok, stored} -> {of, type, fields, figures(stored)["security_amount"]}
          {:error, changeset} -> {of, type, fields, errors_on(changeset)}
        end
      end

    assert outcomes == rows
  end

  # User story (ADR-0053, third amendment of 2026-12-24; #1698):
  # As the operator with a booking that an old edit left contradicting itself,
  # I want its note, its date and its fee still editable, and its amounts
  # corrected by stating them,
  # so that a row the check lists is never locked.
  #
  # Acceptance criteria:
  # - 5 at 200.00 USD beside the 2,000.00 USD and 1,818.18 EUR of ten takes a
  #   note, a date, its own figures sent again, a fee with its cash and
  #   another dollar security; its amounts stay as they are.
  # - Its three amounts stated are stored without a changed figure, and so is
  #   its quantity set back to ten with the amounts it has.
  test "a trade that contradicts itself stays correctable", context do
    kept = ~w(1818.18 1818.18 2000)
    broken = fn -> overwrite!(stored!(:in_dollars, context), quantity: Decimal.new("5")) end

    rows = [
      {%{"notes" => "checked", "date" => ~D[2026-03-03]}, kept},
      {%{"quantity" => "5", "price" => "200", "currency_code" => "USD", "notes" => "same"}, kept},
      {%{"fees" => "5", "gross_amount" => "1823.18"}, ~w(1823.18 1818.18 2000)},
      {%{"security_id" => :twin}, kept},
      {legs("909.09", "909.09", "1000"), ~w(909.09 909.09 1000)},
      {Map.put(legs("1818.18", "1818.18", "2000"), "quantity", "10"), kept}
    ]

    outcomes =
      for {attrs, _amounts} <- rows do
        row = broken.()
        result = edit(row, of_security(attrs, context))
        assert {attrs, {:ok, _updated}} = {attrs, result}
        {attrs, Enum.map(~w(gross_amount settlement_amount security_amount), &figures(row)[&1])}
      end

    assert outcomes == rows
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 2; #1699):
  # As the agent correcting a delivery of a dollar security into a euro
  # account,
  # I want each amount it stores asked for with a changed quantity, price or
  # booking currency,
  # so that one share never costs the 2,000.00 USD of ten.
  #
  # Acceptance criteria:
  # - An inbound and an outbound delivery refuse a changed quantity, price or
  #   currency alone on the cash, the settlement amount and the security
  #   amount, and one that leaves out one of them on that one; so does a buy
  #   turned into a delivery of another size. The booking is as it was.
  # - Stated, the amounts are stored as they are, with their rate: a delivery
  #   moves no cash, so they are held against nothing. An amount set to null
  #   goes.
  # - A note, a date, a fee, the other side and a delivery without a settlement
  #   ask for nothing.
  test "a delivery states the settlement it stores with its figures", context do
    all = ~w(gross_amount settlement_amount security_amount)a
    one = Map.put(legs("181.82", "181.82", "200"), "quantity", "1")
    out = &Map.put(&1, "type", "outbound_delivery")
    none = legs(nil, nil, nil)

    refused = [
      {:delivered, %{"quantity" => "1"}, all},
      {:delivered, %{"price" => "190"}, all},
      {:delivered, %{"currency_code" => "USD"}, all},
      {:delivered, out.(%{"quantity" => "1"}), all},
      {:delivered, Map.delete(one, "security_amount"), [:security_amount]},
      {:delivered, Map.delete(one, "settlement_amount"), [:settlement_amount]},
      {:in_dollars, out.(%{"quantity" => "1"}), all}
    ]

    outcomes =
      for {stored, attrs, _fields} <- refused,
          do: {stored, attrs, refusals(stored, attrs, context)}

    assert outcomes ==
             for(
               {stored, attrs, fields} <- refused,
               do: {stored, attrs, Map.new(fields, &{&1, [@anew]})}
             )

    kept = ~w(1818.18 1818.18 2000 0.90909)

    taken = [
      {:delivered, one, ~w(181.82 181.82 200 0.9091)},
      {:delivered, Map.merge(one, legs("181.82", "190", "210")), ~w(181.82 190 210 0.904762)},
      {:delivered, Map.merge(one, none), [nil, nil, nil, "0.90909"]},
      {:delivered, %{"notes" => "checked", "date" => ~D[2026-03-03], "fees" => "5"}, kept},
      {:delivered, out.(%{"quantity" => "10"}), kept}
    ]

    assert amounts_after(taken, context) == taken

    world = context.world
    fields = %{quantity: "10", price: "80"}
    plain = Map.merge(trade_attrs(world, context.security), fields)
    row = book!(world, "inbound_delivery", plain)
    assert {:ok, _updated} = edit(row, %{"quantity" => "1", "price" => "81"})
  end

  # What each edit leaves in the three amounts and the rate.
  defp amounts_after(rows, context) do
    for {stored, attrs, _amounts} <- rows do
      row = stored!(stored, context)
      result = edit(row, of_security(attrs, context))
      assert {stored, attrs, {:ok, _updated}} = {stored, attrs, result}
      fields = ~w(gross_amount settlement_amount security_amount settlement_fx_rate)
      {stored, attrs, Enum.map(fields, &figures(row)[&1])}
    end
  end

  # User story (ADR-0053, third amendment of 2026-12-24, point 2; ADR-0015;
  # #1699):
  # As the agent giving a stored booking the right security,
  # I want its amount in the old security's currency asked for in the new
  # one's, whatever the booking's kind,
  # so that 900.00 USD of a dividend are never read as pounds.
  #
  # Acceptance criteria:
  # - A dividend, an interest and a delivery refuse a pound security without its
  #   `security_amount`, naming both currencies; so does each of them, and a
  #   buy, a security in the account's own currency.
  # - Stated in the new currency it is stored; stated as null it goes.
  # - Another dollar security, and a booking that stores none, ask nothing;
  #   nor does an interest that names no security any more: no currency reads
  #   its amount.
  test "a new security in another currency asks for the security amount of every kind",
       context do
    to = &%{"security_id" => &1}
    in_euros = "is stored in USD: state it in EUR"

    refused = [
      {:credited, to.(:pound), %{security_amount: [@in_pounds]}},
      {:delivered, to.(:pound), %{security_amount: [@in_pounds]}},
      {:credited, to.(:security), %{security_amount: [in_euros]}},
      {:delivered, to.(:security), %{security_amount: [in_euros]}},
      {:abroad, to.(:security), %{security_amount: [in_euros]}},
      {:coupon, to.(:pound), %{security_amount: [@in_pounds]}}
    ]

    outcomes =
      for {stored, attrs, _errors} <- refused,
          do: {stored, attrs, refusals(stored, attrs, context)}

    assert outcomes == refused

    pounds = Map.put(to.(:pound), "security_amount", "700")

    taken = [
      {:credited, pounds, ~w(806 806 700 1.151429)},
      {:credited, Map.put(pounds, "security_amount", nil), ["806", "806", nil, "0.895556"]},
      {:delivered, pounds, ~w(1818.18 1818.18 700 2.5974)},
      {:credited, to.(:twin), ~w(806 806 900 0.895556)},
      {:delivered, to.(:twin), ~w(1818.18 1818.18 2000 0.90909)},
      {:coupon, to.(nil), ~w(806 806 900 0.895556)},
      {:abroad, Map.put(to.(:security), "security_amount", nil),
       ["1818.18", "1818.18", nil, "0.90909"]}
    ]

    assert amounts_after(taken, context) == taken

    fields = %{gross_amount: "100.00"}
    plain = Map.merge(trade_attrs(context.world, context.foreign), fields)
    row = book!(context.world, "dividend", plain)
    assert {:ok, _updated} = edit(row, %{"security_id" => context.pound.id})
  end

  # User story:
  # As the operator noting something on a trade,
  # I want its stored cash kept without stating it,
  # so that an edit that changes no figure never asks for one, not even on
  # an old booking whose cash misses its figures.
  test "an edit that changes no figure keeps the cash", context do
    misses = overwrite!(stored!(:buy, context), gross_amount: Decimal.new("500.00"))

    rows = [
      {stored!(:buy, context), %{"notes" => "checked", "date" => ~D[2026-03-03]}, "806"},
      {stored!(:buy, context), %{"price" => "80", "fees" => "5", "notes" => "same"}, "806"},
      {stored!(:buy, context), %{"gross_amount" => "806", "notes" => "same cash"}, "806"},
      {misses, %{"notes" => "checked"}, "500"},
      {stored!(:abroad, context), %{"notes" => "checked", "quantity" => "10"}, "1818.18"}
    ]

    for {row, attrs, cash} <- rows do
      assert {attrs, outcome(row, attrs)} == {attrs, {:stored, cash}}
      assert Map.take(figures(row), Map.keys(attrs)) == attrs
    end
  end

  # User story:
  # As the operator correcting a booking that is no trade with a broker's
  # cash, or stops being one,
  # I want its figures and its cash taken as I send them,
  # so that the rule asks only where a broker's figure stands.
  #
  # Acceptance criteria:
  # - A trade that stores no cash takes a price alone, and its cash follows.
  # - A dividend takes its withheld tax alone and keeps its credit.
  # - A buy turned into a delivery, which moves no cash, may clear it.
  test "a booking the rule does not cover is stored as sent", %{world: world, security: security} do
    no_cash = %{"type" => "inbound_delivery", "gross_amount" => nil, "cash_account_id" => nil}

    rows = [
      {"buy", %{quantity: "2", price: "50"}, %{"price" => "51"}, nil},
      {"dividend", %{gross_amount: "100.00"}, %{"taxes" => "5"}, "100"},
      {"buy", %{quantity: "10", price: "80.00", gross_amount: "800.00"}, no_cash, nil}
    ]

    for {type, stored, attrs, cash} <- rows do
      row = book!(world, type, Map.merge(trade_attrs(world, security), stored))
      assert {attrs, outcome(row, attrs)} == {attrs, {:stored, cash}}
      assert Map.take(figures(row), Map.keys(attrs)) == attrs
    end
  end

  # User story:
  # As the operator whose agent corrects a booking of the wrong kind,
  # I want a dividend or a delivery turned into a buy or a sell to keep or
  # state a cash its new figures give,
  # so that the cash balance and the lot never read two costs for a trade
  # that became one by an edit.
  #
  # Acceptance criteria (the amendment's point 1, "on every write"):
  # - A dividend of 100.00 turned into a buy of 10 at 81.00 is refused
  #   naming 810.00, whether it keeps the 100.00 or states it; into a sell
  #   with fees 3.00 and taxes 2.50 it is refused naming 804.50.
  # - A delivery of 10 at 80.00 keeps its price, so a cash within that
  #   price's rounding is stored and one beyond it refused; one without a
  #   cash that states none follows its figures.
  # - A kept cash the new figures give needs no statement.
  # - A dividend turned into a buy that names no quantity and no price is
  #   refused on those: it has no figures to name a cash from.
  test "another kind turned into a trade states a cash its figures give",
       %{world: world, security: security} do
    buy = %{"type" => "buy", "quantity" => "10", "price" => "81"}
    sell = %{buy | "type" => "sell"} |> Map.merge(%{"fees" => "3", "taxes" => "2.5"})
    delivered = %{type: "inbound_delivery", quantity: "10", price: "80.00"}

    rows = [
      {%{type: "dividend", gross_amount: "100.00"}, buy, mismatch("810.00")},
      {%{type: "dividend", gross_amount: "100.00"}, Map.put(buy, "gross_amount", "100"),
       mismatch("810.00")},
      {%{type: "dividend", gross_amount: "100.00"}, sell, mismatch("804.50")},
      {%{type: "dividend", gross_amount: "100.00"}, Map.put(buy, "gross_amount", "810"),
       {:stored, "810"}},
      {%{type: "dividend", gross_amount: "810.00"}, buy, {:stored, "810"}},
      {%{type: "dividend", gross_amount: "100.00"}, %{"type" => "buy"}, {:refused, nil}},
      {Map.put(delivered, :gross_amount, "500.00"), %{"type" => "buy"}, mismatch("800.00")},
      {Map.put(delivered, :gross_amount, "500.00"),
       %{"type" => "buy", "gross_amount" => "800.07"}, mismatch("800.00")},
      {Map.put(delivered, :gross_amount, "500.00"),
       %{"type" => "buy", "gross_amount" => "800.06"}, {:stored, "800.06"}},
      {delivered, %{"type" => "buy", "gross_amount" => "500"}, mismatch("800.00")},
      {delivered, %{"type" => "buy"}, {:stored, nil}}
    ]

    outcomes =
      for {stored, attrs, _outcome} <- rows do
        row = book!(world, stored.type, Map.merge(trade_attrs(world, security), stored))
        {stored, attrs, outcome(row, attrs)}
      end

    assert outcomes == rows
  end

  # User story (ADR-0053 §2):
  # As the operator whose files were imported,
  # I want an untouched imported trade never listed as a cash mismatch, and
  # never refused for stating the cash it stores,
  # so that the check names only rows whose cash and figures really part.
  #
  # An imported price is a rounded figure: a CSV row's is its Kurs cell, two
  # to four places; a JSON row's its cash net of fees and taxes ÷ shares, at
  # six. So quantity × price ± fees and taxes misses the cash by up to the
  # quantity × half a unit of the price's last digit.
  #
  # Acceptance criteria:
  # - None of the three rows is listed; each takes the cash it stores beside
  #   its unchanged price, and one moved by as much as its fee.
  # - A cash beyond the price's rounding and the cent is refused.
  test "an imported trade within its price's rounding is not listed, and its cash is accepted",
       %{world: world} do
    csv_rows = [
      # 100,00 ÷ 7 = 14,285714…
      "2026-01-14 10:00:00;Kauf;Rounded Kurs AG;7;14,29;100,00;1,00;;101,00;Main Depot;Local Cash;;",
      # 15.234,56 ÷ 1.234 = 12,345672…
      "2026-01-15 10:00:00;Kauf;Rounded Kurs AG;1.234;12,3457;15.234,56;4,90;;15.239,46;Main Depot;Local Cash;;"
    ]

    # (1,000,000.00 − 4.90) ÷ 123,456.789 = 8.0999603…
    derived =
      purchase(
        {"Main Depot", "Local Cash"},
        %{"name" => "Derived Price AG", "isin" => isin("XG", 1), "currency" => "EUR"},
        {"123456.789", "1000000.00"},
        "2026-01-16",
        %{"units" => [%{"type" => "FEE", "amount" => num("4.90")}]}
      )

    apply!(parse!(csv(csv_rows), "rounded.csv"), world.portfolio)
    apply!(parse!(json([derived])), world.portfolio)

    imported =
      world.portfolio.id
      |> Ledger.list_transactions_for_portfolio()
      |> Enum.sort_by(& &1.date, Date)

    # The price stored, the cash, and what the figures miss it by.
    assert Enum.map(imported, &{digits(&1.price), digits(&1.gross_amount), digits(gap(&1))}) == [
             {"14.29", "101", "0.03"},
             {"12.3457", "15239.46", "0.0338"},
             {"8.09996", "1000000", "-0.04737156"}
           ]

    assert Enum.filter(imported, &listed?/1) == []
    [seven, large, json] = imported

    rows = [
      {large, %{"price" => "12.3457", "gross_amount" => "15239.46"}, {:stored, "15239.46"}},
      {large, %{"fees" => "5.4", "gross_amount" => "15239.96"}, {:stored, "15239.96"}},
      {json, %{"fees" => "5.4", "gross_amount" => "1000000.5"}, {:stored, "1000000.5"}},
      # The stored price keeps its rounding, 7 × 0.005.
      {seven, %{"fees" => "1.5", "gross_amount" => "101.5"}, {:stored, "101.5"}},
      # Beyond the price's rounding (1,234 × 0.00005 = 0.0617) and the cent.
      {large, %{"fees" => "4.9", "gross_amount" => "15239.36"}, mismatch("15239.49")}
    ]

    for {%{id: id}, attrs, outcome} <- rows,
        do: assert({attrs, outcome(Repo.get!(Transaction, id), attrs)} == {attrs, outcome})

    refute listed?(seven)
  end

  # What a trade's figures give above the cash it stores.
  defp gap(%Transaction{} = buy) do
    buy.quantity
    |> Decimal.mult(buy.price)
    |> Decimal.add(buy.fees)
    |> Decimal.add(buy.taxes)
    |> Decimal.sub(buy.gross_amount)
  end

  defp listed?(%Transaction{id: id}), do: id in Enum.map(StatedCash.report().rows, & &1.id)

  # User story:
  # As the operator reading a trade's stored cash in the drawer,
  # I want it called the import's only while it is,
  # so that a cash I corrected is not taken for the file's.
  #
  # Acceptance criteria:
  # - An imported trade's cash is as imported until an update changes it,
  #   also one set where the file gave none; a note leaves it so.
  # - The cash of a trade no import stored never is.
  test "a cash is as imported until an update changes it",
       %{world: world, security: security} = context do
    imported = stored!(:buy, context)

    assert {:ok, noted} = edit(imported, %{"notes" => "checked"})
    assert StatedCash.cash_as_imported?(noted)
    assert {:ok, repriced} = edit(noted, %{"price" => "81.00", "gross_amount" => "816.00"})
    refute StatedCash.cash_as_imported?(repriced)

    without = Map.merge(trade_attrs(world, security), %{type: "buy", quantity: "2", price: "50"})
    bare = MergeWorlds.import_row!(without, String.duplicate("a", 64))
    assert StatedCash.cash_as_imported?(bare)
    assert {:ok, stated} = edit(bare, %{"gross_amount" => "100.00"})
    refute StatedCash.cash_as_imported?(stated)

    refute StatedCash.cash_as_imported?(book!(world, "buy", without))
  end

  test "the figures of a kind that is no trade give no cash" do
    one = Decimal.new(1)

    assert digits(StatedCash.derived_cash("buy", one, one, nil, nil)) == "1"
    assert StatedCash.derived_cash("dividend", one, one, nil, nil) == nil
  end
end
