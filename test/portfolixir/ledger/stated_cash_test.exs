defmodule Portfolixir.Ledger.StatedCashTest do
  # ADR-0053, amendment of 2026-11-02 (#1371). Risk tier (how a stored
  # booking is corrected, ADR-0036): every figure is an exact Decimal.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport,
    only: [apply!: 2, csv: 1, isin: 2, json: 1, num: 1, parse!: 1, parse!: 2, purchase: 5]

  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.StatedCash
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @required "is required when quantity, price, fees, taxes or buy/sell change on a booking that stores its cash"

  # Synthetic figures only: an imported buy, 10 at 80.00 EUR, fees 5.00,
  # taxes 1.00, its cash 806.00 as the file stated it.
  setup do
    world = base_world(name: "Stated Cash", cash_name: "SC Cash", depot_name: "SC Depot")
    security = create_security!(name: "Stated Cash Co", ticker: "SCC", currency: "EUR")

    {:ok, buy} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{
          type: "buy",
          quantity: "10",
          price: "80.00",
          fees: "5.00",
          taxes: "1.00",
          gross_amount: "806.00"
        }),
        import_hash: String.duplicate("b", 64)
      )

    %{world: world, security: security, buy: buy}
  end

  defp trade_attrs(world, security, figures) do
    Map.merge(
      %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        date: ~D[2026-03-02],
        currency_code: "EUR"
      },
      figures
    )
  end

  defp dividend!(world, security, cash) do
    {:ok, dividend} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{type: "dividend", gross_amount: cash})
      )

    dividend
  end

  # An imported delivery stores no cash; the API takes one beside its price.
  defp delivery!(world, security, cash) do
    {:ok, delivery} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{
          type: "inbound_delivery",
          quantity: "10",
          price: "80.00",
          gross_amount: cash
        })
      )

    delivery
  end

  defp edit(row, attrs), do: Ledger.update_transaction(Actor.owner_ui(), row, attrs)

  defp messages(changeset, field) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, opts} ->
      Regex.replace(~r/%{(\w+)}/, message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key)) |> to_string()
      end)
    end)
    |> Map.get(field, [])
  end

  # User story (#1493, N-05):
  # As the operator whose trade carries a settlement amount,
  # I want the stated-cash rule to call a trade "booked in one currency"
  # only when its currency, its cash account's and its security's are all
  # known and the same,
  # so that a trade the rule cannot place (an update that clears its cash
  # account or its security, a currency not given) keeps the exemption its
  # settlement amount gave it before #1493, and is left to the required
  # fields' own refusal.
  #
  # Acceptance criteria:
  # - With the EUR buy's account and security, `one_currency?/3` is true
  #   for EUR and false for USD.
  # - It is false without a currency, a cash account or a security.
  # - A buy with a settlement amount and no cash account or no security
  #   does not fall under the rule (`applies?/1` false); the same buy with
  #   both does.
  test "a trade the rule cannot place keeps the settlement amount's exemption",
       %{world: world, security: security, buy: buy} do
    assert StatedCash.one_currency?("EUR", world.cash.id, security.id)
    refute StatedCash.one_currency?("USD", world.cash.id, security.id)

    refute StatedCash.one_currency?(nil, world.cash.id, security.id)
    refute StatedCash.one_currency?("EUR", nil, security.id)
    refute StatedCash.one_currency?("EUR", world.cash.id, nil)

    settled = %{buy | settlement_amount: Decimal.new("800.00")}

    assert StatedCash.applies?(settled)
    refute StatedCash.applies?(%{settled | cash_account_id: nil})
    refute StatedCash.applies?(%{settled | security_id: nil})
  end

  # User story (#1371):
  # As the operator correcting an imported buy whose cash is the broker's
  # figure,
  # I want an edit of its quantity, price, fees or taxes to state the cash
  # too, checked to the cent against the new figures,
  # so that the cash balance and the lot never read two costs for one
  # booking, and the broker's figure is never overwritten by a guess.
  #
  # Acceptance criteria (ADR-0053, amendment of 2026-11-02, point 1):
  # - A change of quantity, price, fees or taxes without gross_amount is
  #   refused on gross_amount, and the row is unchanged.
  # - Stated gross_amount within a cent of quantity × price + fees + taxes
  #   (a buy), plus the stored price's own rounding while the edit keeps
  #   it (quantity × half a unit of its last digit, at two places at
  #   least), is stored with the new figures;
  #   beyond that it is refused,
  #   the message naming the expected figure.
  # - An update that changes none of the four (a note, a date) keeps the
  #   stored cash without stating it, even on a row whose cash already
  #   misses its figures.
  describe "a buy that stores its cash" do
    test "a price edit without gross_amount is refused and changes nothing", %{buy: buy} do
      assert {:error, changeset} = edit(buy, %{"price" => "81.00"})
      assert messages(changeset, :gross_amount) == [@required]

      stored = Repo.get!(Transaction, buy.id)
      assert Decimal.equal?(stored.price, Decimal.new("80.00"))
      assert Decimal.equal?(stored.gross_amount, Decimal.new("806.00"))
    end

    test "each of quantity, fees and taxes triggers the rule", %{buy: buy} do
      for attrs <- [%{"quantity" => "11"}, %{"fees" => "6.00"}, %{"taxes" => "0"}] do
        assert {:error, changeset} = edit(buy, attrs)
        assert messages(changeset, :gross_amount) == [@required]
      end
    end

    test "a stated blank cash is not a cash", %{buy: buy} do
      assert {:error, changeset} = edit(buy, %{"price" => "81.00", "gross_amount" => nil})
      assert messages(changeset, :gross_amount) == [@required]
    end

    # The amendment keeps the broker's cash ("never re-derived on the
    # operator's behalf"): clearing it, with no figure changed, would let
    # the cash projection re-derive it (the sprint PR's closing act).
    test "a stated null or blank cash alone is refused and keeps the cash", %{buy: buy} do
      for cleared <- [nil, ""] do
        assert {:error, changeset} = edit(buy, %{"gross_amount" => cleared})
        assert messages(changeset, :gross_amount) == ["can't be blank"]
      end

      assert Decimal.equal?(Repo.get!(Transaction, buy.id).gross_amount, Decimal.new("806.00"))
    end

    test "a price edit stating the cash the new figures give is stored", %{buy: buy} do
      assert {:ok, updated} = edit(buy, %{"price" => "81.00", "gross_amount" => "816.00"})
      assert Decimal.equal?(updated.price, Decimal.new("81.00"))
      assert Decimal.equal?(updated.gross_amount, Decimal.new("816.00"))
    end

    test "a stated cash within a cent is stored as stated", %{buy: buy} do
      assert {:ok, updated} = edit(buy, %{"price" => "81.00", "gross_amount" => "816.01"})
      assert Decimal.equal?(updated.gross_amount, Decimal.new("816.01"))
    end

    test "a stated cash beyond its tolerance is refused naming the expected figure",
         %{buy: buy} do
      assert {:error, changeset} = edit(buy, %{"price" => "81.00", "gross_amount" => "806.00"})

      assert messages(changeset, :gross_amount) == [
               "does not match quantity × price, fees and taxes — expected 816.00"
             ]

      # A price the edit sets is exact: the cent alone (the sprint PR's
      # closing act). The stored price's own rounding, 10 × 0.005, stays
      # allowed while the price is unchanged.
      assert {:error, _} = edit(buy, %{"price" => "81.00", "gross_amount" => "816.02"})
      assert {:ok, _} = edit(buy, %{"price" => "81.00", "gross_amount" => "816.01"})
      assert {:ok, _} = edit(buy, %{"fees" => "5.00", "gross_amount" => "816.06"})
      assert {:error, _} = edit(buy, %{"fees" => "5.00", "gross_amount" => "816.07"})
      assert {:ok, _} = edit(buy, %{"price" => "80.00", "gross_amount" => "806.00"})
      assert Decimal.equal?(Repo.get!(Transaction, buy.id).gross_amount, Decimal.new("806.00"))
    end

    test "a note or a date edit keeps the cash without stating it", %{buy: buy} do
      assert {:ok, noted} = edit(buy, %{"notes" => "checked", "date" => "2026-03-03"})
      assert Decimal.equal?(noted.gross_amount, Decimal.new("806.00"))
      assert noted.date == ~D[2026-03-03]
    end

    # The amendment's point 1, "keeps the §2 relation on every write": a
    # cash stated alone is checked against the stored figures (the sprint
    # PR's closing act).
    test "a cash-only edit is checked against the stored figures", %{buy: buy} do
      for cash <- ["816.00", "5000.00"] do
        assert {:error, changeset} = edit(buy, %{"gross_amount" => cash})

        assert messages(changeset, :gross_amount) == [
                 "does not match quantity × price, fees and taxes — expected 806.00"
               ]
      end

      assert Decimal.equal?(Repo.get!(Transaction, buy.id).gross_amount, Decimal.new("806.00"))

      assert {:ok, same} = edit(buy, %{"gross_amount" => "806", "notes" => "same cash"})
      assert Decimal.equal?(same.gross_amount, Decimal.new("806.00"))

      assert {:ok, settled} = edit(buy, %{"gross_amount" => "806.01"})
      assert Decimal.equal?(settled.gross_amount, Decimal.new("806.01"))
    end

    test "an unchanged figure sent again does not trigger the rule", %{buy: buy} do
      assert {:ok, same} = edit(buy, %{"price" => "80", "fees" => "5", "notes" => "same"})
      assert Decimal.equal?(same.gross_amount, Decimal.new("806.00"))
    end
  end

  # Acceptance criteria (the sprint PR's closing act, #1371):
  # - A price the edit sets is exact, so its tolerance is the cent alone:
  #   100,000 shares at 0.11 (cash 11,000.00) re-priced to 0.10 with a cash
  #   of 10,499.00, 4.99 % off, is refused naming 10000.00, where half a
  #   unit of the price's last digit read 500.01; 10,000.01 is stored.
  test "a price the edit sets allows the cent alone, however low it is",
       %{world: world, security: security} do
    {:ok, penny} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{
          type: "buy",
          date: ~D[2026-03-05],
          quantity: "100000",
          price: "0.11",
          gross_amount: "11000.00"
        }),
        import_hash: String.duplicate("f", 64)
      )

    assert {:error, changeset} = edit(penny, %{"price" => "0.10", "gross_amount" => "10499.00"})

    assert messages(changeset, :gross_amount) == [
             "does not match quantity × price, fees and taxes — expected 10000.00"
           ]

    assert {:error, _} = edit(penny, %{"price" => "0.10", "gross_amount" => "10000.02"})
    assert Decimal.equal?(Repo.get!(Transaction, penny.id).gross_amount, Decimal.new("11000.00"))

    assert {:ok, repriced} = edit(penny, %{"price" => "0.10", "gross_amount" => "10000.01"})
    assert Decimal.equal?(repriced.gross_amount, Decimal.new("10000.01"))
  end

  # Acceptance criteria (Sprint 23's sprint PR closing act, coverage):
  # - A stated cash that does not read as a decimal keeps its own cast
  #   error alone, no mismatch beside it.
  # - derived_cash/5 derives nothing for a kind other than buy or sell.
  # - An imported buy is "as imported" until an update changes its cash:
  #   a note edit keeps it, a cash set on a row imported without one ends
  #   it; a row no import stored never is.
  test "the rule's edges: an unreadable cash, another kind, the cash as imported",
       %{world: world, security: security, buy: buy} do
    assert {:error, changeset} = edit(buy, %{"price" => "81.00", "gross_amount" => "abc"})
    assert messages(changeset, :gross_amount) == ["is invalid"]

    assert StatedCash.derived_cash("dividend", Decimal.new(1), Decimal.new(1), nil, nil) == nil

    assert {:ok, noted} = edit(buy, %{"notes" => "checked"})
    assert StatedCash.cash_as_imported?(noted)

    {:ok, bare} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{type: "buy", quantity: "2", price: "50.00"}),
        import_hash: String.duplicate("a", 64)
      )

    assert StatedCash.cash_as_imported?(bare)
    assert {:ok, stated} = edit(bare, %{"gross_amount" => "100.00"})
    refute StatedCash.cash_as_imported?(stated)

    {:ok, by_hand} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{
          type: "buy",
          quantity: "1",
          price: "50.00",
          gross_amount: "50.00"
        })
      )

    refute StatedCash.cash_as_imported?(by_hand)
  end

  # Acceptance criteria (a sell, whose cash is net of fees and taxes):
  # - The relation is quantity × price − fees − taxes.
  test "a sell states the cash net of its fees and taxes", %{world: world, security: security} do
    {:ok, sell} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{
          type: "sell",
          date: ~D[2026-03-09],
          quantity: "4",
          price: "90.00",
          fees: "3.00",
          taxes: "2.50",
          gross_amount: "354.50"
        })
      )

    assert {:error, changeset} = edit(sell, %{"price" => "91.00"})
    assert messages(changeset, :gross_amount) == [@required]

    assert {:error, changeset} = edit(sell, %{"price" => "91.00", "gross_amount" => "369.50"})

    assert messages(changeset, :gross_amount) == [
             "does not match quantity × price, fees and taxes — expected 358.50"
           ]

    assert {:ok, updated} = edit(sell, %{"price" => "91.00", "gross_amount" => "358.50"})
    assert Decimal.equal?(updated.gross_amount, Decimal.new("358.50"))
  end

  # Acceptance criteria (the amendment's point 1, "on every write"):
  # - Turning the buy into a sell flips the relation's sign, so it states
  #   the cash too: alone it is refused on gross_amount; with the buy's
  #   806.00 it is refused naming 794.00 (10 × 80.00 − 5.00 − 1.00); with
  #   794.00 it is stored.
  test "a buy turned into a sell states its cash", %{buy: buy} do
    assert {:error, changeset} = edit(buy, %{"type" => "sell"})
    assert messages(changeset, :gross_amount) == [@required]

    assert {:error, changeset} = edit(buy, %{"type" => "sell", "gross_amount" => "806.00"})

    assert messages(changeset, :gross_amount) == [
             "does not match quantity × price, fees and taxes — expected 794.00"
           ]

    assert Repo.get!(Transaction, buy.id).type == "buy"

    assert {:ok, sell} = edit(buy, %{"type" => "sell", "gross_amount" => "794.00"})
    assert sell.type == "sell"
    assert Decimal.equal?(sell.gross_amount, Decimal.new("794.00"))
  end

  # User story:
  # As the operator whose agent corrects a booking of the wrong kind,
  # I want a dividend or a delivery turned into a buy or a sell to keep or
  # state a cash its new figures give,
  # so that the cash balance and the lot never read two costs for a trade
  # that became one by an edit.
  #
  # Acceptance criteria (the amendment's point 1, "on every write"):
  # - A dividend whose cash is 100.00, turned into a buy of 10 at 81.00, is
  #   refused on gross_amount naming 810.00, whether it keeps the 100.00 or
  #   states it, and nothing moves; with 810.00 it is stored.
  # - The same into a sell with fees 3.00 and taxes 2.50 names 804.50.
  # - A delivery of 10 at 80.00 with a cash of 500.00 names 800.00; its
  #   price stays as stored, so a cash within the price's rounding (0.06) is
  #   stored and one beyond it refused.
  # - A delivery without a cash, turned into a buy that states 500.00, is
  #   refused the same way; stating none, it is stored and follows its
  #   figures.
  # - A kept cash the new figures give needs no statement.
  describe "another kind turned into a trade" do
    test "a dividend keeps or states the cash its new figures give",
         %{world: world, security: security} do
      dividend = dividend!(world, security, "100.00")
      as_buy = %{"type" => "buy", "quantity" => "10", "price" => "81.00"}

      for attrs <- [as_buy, Map.put(as_buy, "gross_amount", "100.00")] do
        assert {:error, changeset} = edit(dividend, attrs)

        assert messages(changeset, :gross_amount) == [
                 "does not match quantity × price, fees and taxes — expected 810.00"
               ]
      end

      as_sell = %{as_buy | "type" => "sell"} |> Map.merge(%{"fees" => "3.00", "taxes" => "2.50"})
      assert {:error, changeset} = edit(dividend, as_sell)

      assert messages(changeset, :gross_amount) == [
               "does not match quantity × price, fees and taxes — expected 804.50"
             ]

      stored = Repo.get!(Transaction, dividend.id)
      assert {stored.type, stored.quantity, stored.price} == {"dividend", nil, nil}
      assert Decimal.equal?(stored.gross_amount, Decimal.new("100.00"))

      assert {:ok, buy} = edit(dividend, Map.put(as_buy, "gross_amount", "810.00"))
      assert buy.type == "buy"
      assert Decimal.equal?(buy.gross_amount, Decimal.new("810.00"))
    end

    test "a delivery keeps or states the cash its figures give",
         %{world: world, security: security} do
      delivery = delivery!(world, security, "500.00")

      assert {:error, changeset} = edit(delivery, %{"type" => "buy"})

      assert messages(changeset, :gross_amount) == [
               "does not match quantity × price, fees and taxes — expected 800.00"
             ]

      assert {:error, _} = edit(delivery, %{"type" => "buy", "gross_amount" => "800.07"})
      assert Repo.get!(Transaction, delivery.id).type == "inbound_delivery"
      assert {:ok, buy} = edit(delivery, %{"type" => "buy", "gross_amount" => "800.06"})
      assert Decimal.equal?(buy.gross_amount, Decimal.new("800.06"))

      bare = delivery!(world, security, nil)
      assert {:error, changeset} = edit(bare, %{"type" => "buy", "gross_amount" => "500.00"})

      assert messages(changeset, :gross_amount) == [
               "does not match quantity × price, fees and taxes — expected 800.00"
             ]

      assert {:ok, %{type: "buy", gross_amount: nil}} = edit(bare, %{"type" => "buy"})
    end

    test "a kept cash that agrees needs no statement", %{world: world, security: security} do
      as_buy = %{"type" => "buy", "quantity" => "10", "price" => "81.00"}

      assert {:ok, kept} = edit(dividend!(world, security, "810.00"), as_buy)
      assert Decimal.equal?(kept.gross_amount, Decimal.new("810.00"))
    end
  end

  # User story (#1371, the follow-up to R2):
  # As the operator whose imports passed ADR-0053 §2,
  # I want an untouched imported trade never listed as a cash mismatch, and
  # never refused for stating the cash it stores,
  # so that the check names only rows whose cash and figures really part.
  #
  # An imported price is a rounded figure: a CSV row's is its Kurs cell, two
  # to four places; a JSON row's its cash net of fees and taxes ÷ shares, at
  # six. So quantity × price ± fees and taxes misses the cash by up to the
  # quantity × half a unit of the price's last digit.
  test "an imported trade within its price's rounding is not listed, and its cash is accepted",
       %{world: world} do
    csv_rows = [
      # 100,00 ÷ 7 = 14,285714…
      "2026-01-14 10:00:00;Kauf;Rounded Kurs AG;7;14,29;100,00;1,00;;101,00;SC Depot;SC Cash;;",
      # 15.234,56 ÷ 1.234 = 12,345672…
      "2026-01-15 10:00:00;Kauf;Rounded Kurs AG;1.234;12,3457;15.234,56;4,90;;15.239,46;SC Depot;SC Cash;;"
    ]

    # (1,000,000.00 − 4.90) ÷ 123,456.789 = 8.0999603…
    derived =
      purchase(
        {"SC Depot", "SC Cash"},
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
      |> Enum.filter(&(&1.date.month == 1))
      |> Enum.sort_by(& &1.date, Date)

    # The price stored, the cash, and what the figures miss it by.
    assert Enum.map(imported, &{digits(&1.price), digits(&1.gross_amount), digits(gap(&1))}) == [
             {"14.29", "101", "0.03"},
             {"12.3457", "15239.46", "0.0338"},
             {"8.09996", "1000000", "-0.04737156"}
           ]

    assert Enum.filter(imported, &listed?/1) == []
    [seven, large, json] = imported

    # The same cash beside unchanged figures; a fee corrected, the cash moved
    # by the same 0.50. The stored price keeps its rounding, 7 × 0.005.
    assert {:ok, _} = edit(large, %{"price" => "12.3457", "gross_amount" => "15239.46"})
    assert {:ok, moved} = edit(large, %{"fees" => "5.40", "gross_amount" => "15239.96"})
    assert {:ok, _} = edit(json, %{"fees" => "5.40", "gross_amount" => "1000000.50"})
    assert {:ok, seven} = edit(seven, %{"fees" => "1.50", "gross_amount" => "101.50"})
    assert {digits(moved.gross_amount), digits(seven.gross_amount)} == {"15239.96", "101.5"}
    refute listed?(seven)

    # Beyond the price's rounding (1,234 × 0.00005 = 0.0617) and the cent.
    assert {:error, changeset} = edit(moved, %{"fees" => "4.90", "gross_amount" => "15239.36"})

    assert messages(changeset, :gross_amount) == [
             "does not match quantity × price, fees and taxes — expected 15239.49"
           ]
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

  defp digits(%Decimal{} = n), do: n |> Decimal.normalize() |> Decimal.to_string(:normal)

  # Acceptance criteria (what the rule leaves alone):
  # - A trade without a stored cash amount still follows its figures.
  test "a trade without a stored cash amount takes a price edit alone",
       %{world: world, security: security} do
    {:ok, plain} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        trade_attrs(world, security, %{type: "buy", quantity: "2", price: "50"})
      )

    assert {:ok, updated} = edit(plain, %{"price" => "51"})
    assert is_nil(updated.gross_amount)
  end
end
