defmodule Portfolixir.Fx.HistoryGapsTest do
  # #1120 (Sprint 20 PR α, A4; the plan's D-5). The one-shot history
  # backfill runs by itself, once, when needed: when a booking or a cash
  # account in a non-EUR currency predates that currency's earliest stored
  # rate. This module pins that condition, and the guard that keeps it from
  # firing again for a currency a completed run already sought (a currency
  # the ECB does not publish, a booking before 1999). Invented names,
  # figures and dates only.
  #
  # async: false -- the guard's record is one settings row, which another
  # async module's uncommitted write would make this one wait for.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      delivery!: 6,
      deposit!: 4,
      put_rate!: 3
    ]

  alias Portfolixir.Fx.HistoryGaps

  # User story (#1120, D-5):
  # As an operator who imported years of history in a foreign currency,
  # I want the instance to know which currency's stored rates do not reach
  # back to its first booking, and from which day,
  # so that the historical rates can be fetched by themselves, only when a
  # booking needs them.
  #
  # Acceptance criteria:
  # - A booking in a non-EUR currency dated before that currency's earliest
  #   stored rate names the currency with its earliest booking date.
  # - A booking on the day of the earliest stored rate, or after it, names
  #   nothing.
  # - EUR is never named: it is the hub and needs no rate.
  # - A currency with no stored rate at all is named.
  # - The currency of the cash account a booking settles through counts
  #   even when the booking is priced in another currency (a cross-currency
  #   trade, ADR-0015), and so does the portfolio's base currency; a GBX
  #   price is read as GBP, the stored currency it derives from.
  # - The security's currency counts too: the import books a dollar share
  #   bought from a euro account in EUR (ADR-0033; the import's own booking
  #   is in history_backfill_test.exs), and the position is still valued in
  #   dollars.
  describe "open/0, the condition" do
    test "a currency booked before its earliest stored rate, or with none stored, is named" do
      put_rate!("USD", ~D[2021-05-17], "1.25")
      put_rate!("CHF", ~D[2021-05-17], "0.8")

      for {currency, days} <- [
            {"USD", [~D[2021-06-01], ~D[2021-05-16], ~D[2021-05-17]]},
            {"CHF", [~D[2021-06-01], ~D[2021-05-17]]},
            {"TWD", [~D[2021-06-01], ~D[2021-06-02]]},
            {"EUR", [~D[2021-03-15]]}
          ] do
        world = base_world(name: currency, cash_currency: currency)
        for day <- days, do: deposit!(world, "500", day, currency: currency)
      end

      assert HistoryGaps.open() == %{"TWD" => ~D[2021-06-01], "USD" => ~D[2021-05-16]}
    end

    test "a booking is in its own currency, its account's, its security's and its portfolio's" do
      share = fn currency ->
        create_security!(name: "Examplia #{currency}", ticker: nil, currency: currency)
      end

      # A euro-priced fund bought through a franc account.
      franc = base_world(name: "Franken", cash_currency: "CHF", cash_name: "Konto CHF")
      settled = [quantity: "10", price: "100", settled: "1250", gross: "1250"]
      cross_trade!(franc, share.("EUR"), settled ++ [date: ~D[2021-02-08]])

      # Bought through a euro account: a share quoted and booked in pence,
      # and one quoted in kronor but booked in euros, as the import books it.
      euro = base_world(name: "Euro")
      cross_trade!(euro, share.("GBX"), settled ++ [date: ~D[2021-02-09]])
      buy!(euro, share.("SEK"), currency: "EUR", date: ~D[2021-02-10])

      # Euros in a portfolio kept in dollars.
      dollar = base_world(name: "Dollar", currency: "USD", cash_currency: "EUR")
      deposit!(dollar, "100", ~D[2021-02-11], currency: "EUR")

      # A euro share delivered at a price in kroner: the booking alone names them.
      priced = [price: "1300", currency_code: "NOK"]
      delivery!(euro, "inbound_delivery", share.("EUR"), "10", ~D[2021-02-12], priced)

      assert HistoryGaps.open() == %{
               "CHF" => ~D[2021-02-08],
               "GBP" => ~D[2021-02-09],
               "NOK" => ~D[2021-02-12],
               "SEK" => ~D[2021-02-10],
               "USD" => ~D[2021-02-11]
             }
    end
  end

  # User story (#1120, D-5, "once"):
  # As an operator whose history holds a currency the ECB does not publish,
  # or a booking before 1999,
  # I want a completed backfill to settle that currency for good,
  # so that the instance does not fetch the whole series again on every
  # start and every import for a gap no fetch can close.
  #
  # Acceptance criteria:
  # - due/0 is open/0 less the currencies a completed run already sought.
  # - A sought currency stays open: the gap is still there, and still named
  #   by the walk; it is only no longer due.
  # - A currency not yet sought is due beside a sought one.
  # - Recording is cumulative and idempotent.
  describe "due/0, the guard" do
    test "a currency a completed run already sought is open but no longer due" do
      world = base_world(cash_currency: "TWD", cash_name: "Konto TWD")
      deposit!(world, "9000", ~D[2021-04-01], currency: "TWD")

      assert HistoryGaps.due() == %{"TWD" => ~D[2021-04-01]}

      assert :ok = HistoryGaps.record_sought(["TWD"])

      assert HistoryGaps.open() == %{"TWD" => ~D[2021-04-01]}
      assert HistoryGaps.due() == %{}

      dollar = base_world(name: "Dollar", cash_currency: "USD", cash_name: "Broker USD")
      deposit!(dollar, "500", ~D[2021-03-15], currency: "USD")

      assert HistoryGaps.due() == %{"USD" => ~D[2021-03-15]}

      assert :ok = HistoryGaps.record_sought(["USD"])
      assert :ok = HistoryGaps.record_sought(["USD"])

      assert HistoryGaps.sought() == ["TWD", "USD"]
      assert HistoryGaps.due() == %{}
    end

    test "recording no currency leaves the record as it was" do
      assert :ok = HistoryGaps.record_sought([])
      assert Portfolixir.Settings.get("fx_history_backfill_sought") == nil
      assert HistoryGaps.sought() == []
    end
  end
end
