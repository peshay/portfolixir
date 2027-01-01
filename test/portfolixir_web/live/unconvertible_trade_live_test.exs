defmodule PortfolixirWeb.UnconvertibleTradeLiveTest do
  # A closed trade without a result, because the sale or a buy it closes has no
  # figure in the sale's currency (ADR-0015, the amendment of 2026-10-09, point
  # 3), as the three places that show closed trades say it: the security's
  # Trades tab, the Trades facet of Cash flow and the Overview's sale review.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      add_depot: 2,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1, texts: 2, texts: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  setup do
    euro = base_world()
    franc = add_depot(euro.portfolio, cash_currency: "CHF", cash_name: "Franc", depot_name: "F")
    dollar = add_depot(euro.portfolio, cash_currency: "USD", cash_name: "Dollar", depot_name: "D")
    %{world: %{euro: euro, franc: Map.merge(euro, franc), dollar: Map.merge(euro, dollar)}}
  end

  defp dollar_share!(name), do: create_security!(name: name, ticker: nil, currency: "USD")

  # Ten shares sold, which close the buys: how each is booked is `book/5`'s name.
  defp trade!(world, security, buys, {sale, sold}) do
    quantity = div(10, length(buys))
    for {buy, bought} <- buys, do: book(buy, world, security, bought, quantity)
    book(sale, world, security, sold, 10)
  end

  # Imported into the euro account without a stored rate: no figure in dollars.
  defp book(:bought_in_euros, world, security, date, quantity) do
    figures = [quantity: quantity, price: "80", gross_amount: 80 * quantity]
    account_trade!(world.euro, "buy", security, date, figures)
  end

  # A free allotment, imported the same way.
  defp book(:bought_for_nothing, world, security, date, quantity),
    do: account_trade!(world.euro, "buy", security, date, quantity: quantity, price: "0")

  # Paid from a dollar account: no figure in euros, and no rate gives it one.
  defp book(:bought_from_dollars, world, security, date, quantity) do
    buy!(world.dollar, security, quantity: quantity, price: "100", currency: "USD", date: date)
  end

  # Priced in dollars, paid from the franc or the euro account: every figure stands.
  defp book(:bought_from_francs, world, security, date, quantity) do
    price = [quantity: quantity, price: "100", settled: 90 * quantity]

    cross_trade!(
      world.franc,
      security,
      price ++ [fees: "2", gross: 90 * quantity + 2, date: date]
    )
  end

  defp book(:bought_with_its_leg, world, security, date, quantity) do
    price = [quantity: quantity, price: "50", settled: 50 * quantity]
    cross_trade!(world.euro, security, price ++ [gross: 50 * quantity, date: date])
  end

  # Stored priced in francs through the euro account, before #1199 refused it.
  defp book(:bought_priced_in_francs, world, security, date, quantity) do
    store_booking!(world.euro, security, %{
      type: "buy",
      date: date,
      quantity: Decimal.new(quantity),
      price: Decimal.new("90"),
      fees: Decimal.new("5"),
      currency_code: "CHF",
      security_amount: Decimal.new(100 * quantity),
      settlement_amount: Decimal.new(80 * quantity),
      settlement_fx_rate: Decimal.new("0.888889"),
      gross_amount: Decimal.new(80 * quantity + 5)
    })
  end

  defp book(:sold_priced_in_francs, world, security, date, 10) do
    store_booking!(world.euro, security, %{
      type: "sell",
      date: date,
      quantity: Decimal.new("10"),
      price: Decimal.new("110"),
      fees: Decimal.new("3"),
      currency_code: "CHF",
      security_amount: Decimal.new("1222.22"),
      settlement_amount: Decimal.new("1100.00"),
      settlement_fx_rate: Decimal.new("0.900000"),
      gross_amount: Decimal.new("1097.00")
    })
  end

  # By hand at 120 dollars, into the euro account.
  defp book(:sold_in_dollars, world, security, date, 10) do
    price = [type: "sell", quantity: "10", price: "120", settled: "960.00"]
    cross_trade!(world.euro, security, price ++ [fees: "3.00", gross: "957.00", date: date])
  end

  # Imported in the currency of the account it is paid into, its legs beside.
  defp book(:sold_in_euros, world, security, date, 10) do
    legs = [security_amount: "1200", settlement_amount: "960", settlement_fx_rate: "0.8"]
    figures = [quantity: "10", price: "96", gross_amount: "960"]
    account_trade!(world.euro, "sell", security, date, figures ++ legs)
  end

  defp book(:sold_into_francs, world, security, date, 10) do
    legs = [security_amount: "1250", settlement_amount: "1000", settlement_fx_rate: "0.8"]
    figures = [quantity: "10", price: "100", fees: "3", gross_amount: "997"]
    account_trade!(world.franc, "sell", security, date, figures ++ legs)
  end

  # The trades of one dollar share, one after the other: the buys, the sale that
  # closes them, what stands for the missing figures (the tooltip, and the
  # sentence a screen reader hears), and the note.
  @trades [
    %{
      name: "a buy without its leg",
      buys: [bought_in_euros: ~D[2024-02-12]],
      sale: {:sold_in_dollars, ~D[2025-03-03]},
      title: "Not convertible: a buy in EUR has no figure in USD",
      heard: "not convertible, a buy in EUR with no figure in USD",
      note:
        "1 trade not convertible: the buy of 2024-02-12 is booked in EUR and has no figure in " <>
          "USD, the sale's currency; the trade's cost and result are missing, and it counts in " <>
          "no total. Remedy: a rate for 2024-02-12 — “Fetch historical rates” on Accounts & " <>
          "depots → “Exchange rates” stores it and derives the figure from it — or the figure in USD on the " <>
          "booking.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 12.02.2024 ist in EUR gebucht und hat keinen " <>
          "Gegenwert in USD, der Währung des Verkaufs; Einstand und Ergebnis des Trades fehlen, " <>
          "und er zählt in keiner Summe. Abhilfe: ein Wechselkurs für den 12.02.2024 — " <>
          "„Historische Wechselkurse nachladen“ unter Konten & Depots → „Wechselkurse“ speichert ihn und " <>
          "leitet daraus den Gegenwert ab — oder der Gegenwert in USD an der Buchung."
    },
    %{
      name: "two buys without their leg",
      buys: [bought_in_euros: ~D[2025-03-10], bought_in_euros: ~D[2025-03-12]],
      sale: {:sold_in_dollars, ~D[2025-03-17]},
      title: "Not convertible: a buy in EUR has no figure in USD",
      heard: "not convertible, a buy in EUR with no figure in USD",
      note:
        "1 trade not convertible: 2 buys it closes, of 2025-03-10, 2025-03-12, have no figure in " <>
          "USD, the sale's currency; the trade's cost and result are missing, and it counts in " <>
          "no total. Remedy: a rate for each of those dates — “Fetch historical rates” on " <>
          "Accounts & depots → “Exchange rates” stores them and derives the figures from them — or the figures " <>
          "in USD on the bookings.",
      de:
        "1 Trade ohne Umrechnung: 2 Käufe, die er schließt, vom 10.03.2025, 12.03.2025, haben " <>
          "keinen Gegenwert in USD, der Währung des Verkaufs; Einstand und Ergebnis des Trades " <>
          "fehlen, und er zählt in keiner Summe. Abhilfe: ein Wechselkurs für jeden dieser Tage " <>
          "— „Historische Wechselkurse nachladen“ unter Konten & Depots → „Wechselkurse“ speichert sie und " <>
          "leitet daraus die Gegenwerte ab — oder die Gegenwerte in USD an den Buchungen."
    },
    %{
      name: "two buys of one day",
      buys: [bought_in_euros: ~D[2025-04-07], bought_in_euros: ~D[2025-04-07]],
      sale: {:sold_in_dollars, ~D[2025-04-14]},
      title: "Not convertible: a buy in EUR has no figure in USD",
      heard: "not convertible, a buy in EUR with no figure in USD",
      note:
        "1 trade not convertible: 2 buys it closes, of 2025-04-07, have no figure in USD, the " <>
          "sale's currency; the trade's cost and result are missing, and it counts in no total. " <>
          "Remedy: a rate for that date — “Fetch historical rates” on Accounts & depots → “Exchange rates” " <>
          "stores it and derives the figures from it — or the figures in USD on the bookings.",
      de:
        "1 Trade ohne Umrechnung: 2 Käufe, die er schließt, vom 07.04.2025, haben keinen " <>
          "Gegenwert in USD, der Währung des Verkaufs; Einstand und Ergebnis des Trades fehlen, " <>
          "und er zählt in keiner Summe. Abhilfe: ein Wechselkurs für diesen Tag — „Historische " <>
          "Wechselkurse nachladen“ unter Konten & Depots → „Wechselkurse“ speichert ihn und leitet daraus die " <>
          "Gegenwerte ab — oder die Gegenwerte in USD an den Buchungen."
    },
    %{
      name: "a buy priced in a third currency",
      buys: [bought_priced_in_francs: ~D[2025-05-05]],
      sale: {:sold_into_francs, ~D[2025-05-12]},
      title:
        "Not convertible: a buy priced in CHF, neither the security's nor its account's currency",
      heard:
        "not convertible, a buy priced in CHF, neither the security's nor its account's currency",
      note:
        "1 trade not convertible: the buy of 2025-05-05 is priced in a currency that is neither " <>
          "the security's nor its account's (CHF); the trade's cost and result are missing, and " <>
          "it counts in no total. Remedy: correct the stored booking's currency or amounts.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 05.05.2025 ist in einer Währung bepreist, die " <>
          "weder die des Wertpapiers noch die seines Kontos ist (CHF); Einstand und Ergebnis des " <>
          "Trades fehlen, und er zählt in keiner Summe. Abhilfe: Währung oder Beträge der " <>
          "gespeicherten Buchung korrigieren."
    },
    # The buy's currency is named, not the sale's.
    %{
      name: "the same buy, sold in dollars",
      buys: [bought_priced_in_francs: ~D[2025-06-02]],
      sale: {:sold_in_dollars, ~D[2025-06-09]},
      title:
        "Not convertible: a buy priced in CHF, neither the security's nor its account's currency",
      heard:
        "not convertible, a buy priced in CHF, neither the security's nor its account's currency",
      note:
        "1 trade not convertible: the buy of 2025-06-02 is priced in a currency that is neither " <>
          "the security's nor its account's (CHF); the trade's cost and result are missing, and " <>
          "it counts in no total. Remedy: correct the stored booking's currency or amounts.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 02.06.2025 ist in einer Währung bepreist, die " <>
          "weder die des Wertpapiers noch die seines Kontos ist (CHF); Einstand und Ergebnis des " <>
          "Trades fehlen, und er zählt in keiner Summe. Abhilfe: Währung oder Beträge der " <>
          "gespeicherten Buchung korrigieren."
    },
    # Each buy with its own remedy.
    %{
      name: "a buy without its leg beside one priced in a third currency",
      buys: [bought_in_euros: ~D[2025-07-07], bought_priced_in_francs: ~D[2025-07-09]],
      sale: {:sold_in_dollars, ~D[2025-07-14]},
      title:
        "Not convertible: a buy priced in CHF, neither the security's nor its account's currency",
      heard:
        "not convertible, a buy priced in CHF, neither the security's nor its account's currency",
      note:
        "1 trade not convertible: the buy of 2025-07-09 is priced in a currency that is neither " <>
          "the security's nor its account's (CHF); the trade's cost and result are missing, and " <>
          "it counts in no total. Remedy: correct the stored booking's currency or amounts. " <>
          "Beside it, the buy of 2025-07-07 has no figure in USD, the sale's currency. Remedy: a " <>
          "rate for 2025-07-07 — “Fetch historical rates” on Accounts & depots → “Exchange rates” stores it " <>
          "and derives the figure from it — or the figure in USD on the booking.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 09.07.2025 ist in einer Währung bepreist, die " <>
          "weder die des Wertpapiers noch die seines Kontos ist (CHF); Einstand und Ergebnis des " <>
          "Trades fehlen, und er zählt in keiner Summe. Abhilfe: Währung oder Beträge der " <>
          "gespeicherten Buchung korrigieren. Daneben hat der Kauf vom 07.07.2025 keinen " <>
          "Gegenwert in USD, der Währung des Verkaufs. Abhilfe: ein Wechselkurs für den " <>
          "07.07.2025 — „Historische Wechselkurse nachladen“ unter Konten & Depots → „Wechselkurse“ speichert " <>
          "ihn und leitet daraus den Gegenwert ab — oder der Gegenwert in USD an der Buchung."
    },
    %{
      name: "a sale priced in a third currency",
      buys: [bought_from_francs: ~D[2025-08-04]],
      sale: {:sold_priced_in_francs, ~D[2025-08-11]},
      title:
        "Not convertible: the sale is priced in CHF, neither the security's nor its account's " <>
          "currency",
      heard:
        "not convertible, the sale priced in CHF, neither the security's nor its account's " <>
          "currency",
      note:
        "1 trade not convertible: the sale of 2025-08-11 is priced in a currency that is neither " <>
          "the security's nor its account's (CHF); the trade's cost and result are missing, and " <>
          "it counts in no total. Remedy: correct the stored booking's currency or amounts.",
      de:
        "1 Trade ohne Umrechnung: Der Verkauf vom 11.08.2025 ist in einer Währung bepreist, die " <>
          "weder die des Wertpapiers noch die seines Kontos ist (CHF); Einstand und Ergebnis des " <>
          "Trades fehlen, und er zählt in keiner Summe. Abhilfe: Währung oder Beträge der " <>
          "gespeicherten Buchung korrigieren."
    },
    %{
      name: "a buy paid in another currency than the sale",
      buys: [bought_from_dollars: ~D[2025-09-01]],
      sale: {:sold_in_euros, ~D[2025-09-08]},
      title: "Not convertible: a buy paid in another currency than EUR, the sale's",
      heard: "not convertible, a buy paid in another currency than EUR, the sale's",
      note:
        "1 trade not convertible: the buy of 2025-09-01 was paid in another currency than the " <>
          "sale's (EUR), and none of its stored figures can be in EUR; the trade's cost and " <>
          "result are missing, and it counts in no total. Remedy: correct the stored bookings' " <>
          "currency or amounts.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 01.09.2025 wurde in einer anderen Währung als der " <>
          "des Verkaufs (EUR) bezahlt, und keiner seiner gespeicherten Werte kann in EUR stehen; " <>
          "Einstand und Ergebnis des Trades fehlen, und er zählt in keiner Summe. Abhilfe: " <>
          "Währung oder Beträge der gespeicherten Buchungen korrigieren."
    },
    %{
      name: "a buy of amount zero",
      buys: [bought_for_nothing: ~D[2025-10-06]],
      sale: {:sold_in_dollars, ~D[2025-10-13]},
      title: "Not convertible: a buy of zero amount has no figure in USD",
      heard: "not convertible, a buy of zero amount with no figure in USD",
      note:
        "1 trade not convertible: the buy of 2025-10-06 has an amount of zero and no figure in " <>
          "USD, the sale's currency, which the rate backfill does not complete; the trade's cost " <>
          "and result are missing, and it counts in no total. Remedy: enter the buy's figures in " <>
          "USD on the booking by hand.",
      de:
        "1 Trade ohne Umrechnung: Der Kauf vom 06.10.2025 hat einen Betrag von null und keinen " <>
          "Gegenwert in USD, der Währung des Verkaufs, den das Nachladen der Kurse nicht " <>
          "ergänzt; Einstand und Ergebnis des Trades fehlen, und er zählt in keiner Summe. " <>
          "Abhilfe: die Beträge des Kaufs in USD von Hand auf der Buchung erfassen."
    }
  ]

  # User story (#1198, board 09-money-states N8 A; #1310, #1311):
  # As the operator looking at a security whose sale has no result,
  # I want the trade kept as a row whose missing figures say why, and a note
  # that names the booking and what fixes it,
  # so that the trade stays on its page and I am not sent to a rate where no
  # rate helps.
  #
  # Acceptance criteria:
  # - The row keeps Opened, Closed, Quantity, Avg sell and Days. Avg buy, p. a.,
  #   the result and "%" are a dash with the reason in its tooltip and in words
  #   for a screen reader; the phone row says "not convertible".
  # - The note has one sentence a trade, however many buys it closes: the
  #   booking by its date, a day named once, and the remedy. The rate backfill,
  #   named as the Cash flow page labels it, is the remedy only of a buy that
  #   lacks its leg; any other booking is to be corrected.
  # - A trade whose buys lack a figure for two causes names both.
  test "the Trades tab keeps the trade as a row and names the booking and its remedy",
       %{conn: conn, world: world} do
    fund = dollar_share!("Dollar Fund")
    for trade <- @trades, do: trade!(world, fund, trade.buys, trade.sale)

    page = "/securities/#{fund.id}?tab=trades"
    english = conn |> open(page) |> document()
    german = conn |> german() |> open(page) |> document()

    rows = Floki.find(english, "#detail-closed-trades-table tbody tr")
    assert length(rows) == length(@trades)

    for {row, trade} <- Enum.zip(rows, @trades) do
      dashes = reasons(row, "td[data-role=trade-unconvertible]")
      said = {trade.title, "— " <> trade.heard}
      assert {trade.name, dashes} == {trade.name, List.duplicate(said, 4)}
    end

    dash = "— not convertible, a buy in EUR with no figure in USD"

    assert rows |> hd() |> texts("td") ==
             ["2024-02-12", "2025-03-03", "10.0000", dash, "120.00", "385", dash, dash, dash]

    phone = "#detail-closed-trades-phone-rows li .phone-row__figures"
    assert texts(english, phone) == for(trade <- @trades, do: "— not convertible " <> trade.heard)
    assert ["— ohne Umrechnung ohne Umrechnung, " <> _reason | _rest] = texts(german, phone)

    note = "[data-role=trades-unavailable] .data-note__text > span"
    named = fn sentences -> Enum.zip(Enum.map(@trades, & &1.name), sentences) end
    assert named.(texts(english, note)) == named.(Enum.map(@trades, & &1.note))
    assert named.(texts(german, note)) == named.(Enum.map(@trades, & &1.de))
  end

  # Each cell's tooltip and its text.
  defp reasons(row, cells) do
    for cell <- Floki.find(row, cells) do
      [title] = Floki.attribute(cell, "title")
      {title, text(cell)}
    end
  end

  describe "the totals" do
    setup do
      dashboard!("Sales", stacked([{"sale_review", "L"}]))
      :ok
    end

    defp facet(conn), do: open(conn, "/cashflow?tab=realized")
    defp review(conn), do: open(conn, "/")

    # The sentences of a note, in its order.
    defp left_out(view, note), do: texts(view, "#{note} .data-note__text > [data-role]", sep: "")

    # User story (#1198, N8 A, the aggregates; board 09's strings; #1196):
    # As the operator reading the Trades facet and the Overview's sale review,
    # I want the trade out of every row and total and named with its reason,
    # so that the totals are right and I know it is a missing figure, not a
    # missing rate.
    #
    # Acceptance criteria:
    # - The facet lists the other trade alone. Its note is the one reason's
    #   sentence, without a line of counts, then what the backfill does: it also
    #   derives the figures imported bookings lack.
    # - The sale review lists the other trade alone; its sentence ends on where
    #   the backfill is.
    # - A name that ends in a full stop ends its sentence once.
    test "leave out a sale whose buy lacks its leg and point to the backfill",
         %{conn: conn, world: world} do
      put_rate!("USD", ~D[2026-08-13], "1.25")
      wren = create_security!(name: "Wrenfield Gardens AG", ticker: nil)
      buy!(world.euro, wren, quantity: "10", price: "50", date: ~D[2026-07-01])
      sell!(world.euro, wren, quantity: "10", price: "60", date: ~D[2026-08-13])

      buys = [bought_in_euros: ~D[2025-02-12]]
      trade!(world, dollar_share!("Arbolia Inc."), buys, {:sold_in_dollars, ~D[2026-08-13]})

      english = facet(conn)

      assert left_out(english, "#realized-excluded") == [
               "1 sale is not convertible — a buy it closes has no figure in the sale's " <>
                 "currency — and is excluded from every total: Arbolia Inc.",
               "The daily rate sync cannot fill a past date. The backfill fetches the " <>
                 "historical ECB series once, stores every published day and derives from it " <>
                 "the settlement legs imported buys and sells lack; a day the ECB did not " <>
                 "publish stays excluded."
             ]

      assert ["Wrenfield Gardens AG " <> _figures] =
               texts(english, "#realized-trades-table tr[data-role='realized-trade']")

      assert conn |> german() |> facet() |> left_out("#realized-excluded") == [
               "1 Verkauf ist ohne Umrechnung — ein Kauf, den er schließt, hat keinen Gegenwert " <>
                 "in der Währung des Verkaufs — und aus jeder Summe ausgeschlossen: Arbolia Inc.",
               "Die tägliche Synchronisation der Wechselkurse kann einen vergangenen Tag nicht " <>
                 "nachtragen. Das Nachladen holt die historische EZB-Reihe einmalig, speichert " <>
                 "jeden veröffentlichten Tag und leitet daraus die Gegenwerte ab, die " <>
                 "importierten Käufen und Verkäufen fehlen; ein Tag, den die EZB nicht " <>
                 "veröffentlicht hat, bleibt ausgeschlossen."
             ]

      english = review(conn)

      assert left_out(english, "#trades-card-excluded") == [
               "1 sale not convertible — a buy it closes has no figure in the sale's currency — " <>
                 "is left out of the trades: Arbolia Inc. Historical rates are fetched under " <>
                 "Accounts & depots → “Exchange rates”."
             ]

      assert ["Wrenfield Gardens AG " <> _figures] =
               texts(english, "#dashboard-trades [data-role='closed-trade']")

      assert conn |> german() |> review() |> left_out("#trades-card-excluded") == [
               "1 Verkauf ohne Umrechnung — ein Kauf, den er schließt, hat keinen Gegenwert in " <>
                 "der Währung des Verkaufs — fehlt bei den Trades: Arbolia Inc. Historische " <>
                 "Wechselkurse werden unter Konten & Depots → „Wechselkurse“ nachgeladen."
             ]
    end

    # User story (#1351 closing act, pick Q1; #1208; Sprint 23 I1, Income):
    # As the operator reading a clamped note that leaves sales out for more than
    # one reason, on a phone,
    # I want every reason's count in the note's first line,
    # so that no excluded sale hides behind "more".
    #
    # Acceptance criteria:
    # - The first line counts each reason; the facet then names each reason's
    #   sales without a second count, the sale review in a sentence of its own.
    # - The pointer to the backfill stands once, on the missing rate.
    test "lead with every reason's count when a rate is missing too",
         %{conn: conn, world: world} do
      put_rate!("USD", ~D[2026-08-13], "1.25")
      buys = [bought_in_euros: ~D[2025-02-12]]
      trade!(world, dollar_share!("Arbolia Inc."), buys, {:sold_in_dollars, ~D[2026-08-13]})

      buys = [bought_with_its_leg: ~D[2026-01-05]]
      trade!(world, dollar_share!("Kestrel Inc."), buys, {:sold_in_dollars, ~D[2026-03-02]})

      assert conn |> facet() |> left_out("#realized-excluded") |> Enum.take(3) == [
               "Excluded from every total: 1 sale with no stored rate; 1 sale whose buy has no " <>
                 "figure in its currency.",
               "No stored rate: Kestrel Inc.",
               "Buy without a figure in the sale's currency: Arbolia Inc."
             ]

      assert conn |> german() |> facet() |> left_out("#realized-excluded") |> Enum.take(3) == [
               "Aus jeder Summe ausgeschlossen: 1 Verkauf ohne gespeicherten Wechselkurs; " <>
                 "1 Verkauf, dessen Kauf keinen Gegenwert in seiner Währung hat.",
               "Ohne gespeicherten Wechselkurs: Kestrel Inc.",
               "Kauf ohne Gegenwert in der Währung des Verkaufs: Arbolia Inc."
             ]

      assert conn |> review() |> left_out("#trades-card-excluded") == [
               "Left out of the trades: 1 sale with no stored rate; 1 sale whose buy has no " <>
                 "figure in its currency.",
               "1 sale with no stored rate on its close date is left out of the trades: " <>
                 "Kestrel Inc. Historical rates are fetched under Accounts & depots → “Exchange " <>
                 "rates”.",
               "1 sale not convertible — a buy it closes has no figure in the sale's currency — " <>
                 "is left out of the trades: Arbolia Inc."
             ]

      assert conn |> german() |> review() |> left_out("#trades-card-excluded") == [
               "Fehlt bei den Trades: 1 Verkauf ohne gespeicherten Wechselkurs; 1 Verkauf, " <>
                 "dessen Kauf keinen Gegenwert in seiner Währung hat.",
               "1 Verkauf ohne gespeicherten Wechselkurs an seinem Schlussdatum fehlt bei den " <>
                 "Trades: Kestrel Inc. Historische Wechselkurse werden unter Konten & Depots → " <>
                 "„Wechselkurse“ nachgeladen.",
               "1 Verkauf ohne Umrechnung — ein Kauf, den er schließt, hat keinen Gegenwert in " <>
                 "der Währung des Verkaufs — fehlt bei den Trades: Arbolia Inc."
             ]
    end

    # User story (#1310; #1359):
    # As the operator whose sale is left out because it is priced in a third
    # currency,
    # I want that said in a sentence of its own,
    # so that I am not told a buy lacks a figure a rate would give it.
    #
    # Acceptance criteria:
    # - The facet's note is that sentence alone: no backfill is offered.
    test "say of a sale priced in a third currency that no rate fixes it",
         %{conn: conn, world: world} do
      buys = [bought_from_francs: ~D[2025-04-01]]
      trade!(world, dollar_share!("Franc Fund"), buys, {:sold_priced_in_francs, ~D[2025-05-02]})

      assert conn |> facet() |> left_out("#realized-excluded") == [
               "1 sale is not convertible — it or a buy it closes is priced in a currency that " <>
                 "is neither the security's nor its account's — and is excluded from every " <>
                 "total: Franc Fund."
             ]

      assert conn |> german() |> facet() |> left_out("#realized-excluded") == [
               "1 Verkauf ist ohne Umrechnung — er oder ein Kauf, den er schließt, ist weder in " <>
                 "der Währung des Wertpapiers noch in der seines Kontos bepreist — und aus jeder " <>
                 "Summe ausgeschlossen: Franc Fund."
             ]
    end

    # User story (#1310, #1311; the Overview's polish list #1358, Sprint 31 D3):
    # As the operator reading the note under the sale review,
    # I want the sales no rate can fix named first, each reason in a sentence of
    # its own, and the pointer to the rate backfill last, after the sentence it
    # helps with,
    # so that it does not read as covering a sale it cannot help.
    test "end the sale review's note on the backfill, after the sales no rate fixes",
         %{conn: conn, world: world} do
      for {name, buy, sale} <- [
            {"Arbolia Inc.", :bought_in_euros, :sold_in_dollars},
            {"Franc Fund", :bought_priced_in_francs, :sold_into_francs},
            {"Dollar Fund", :bought_from_dollars, :sold_in_euros},
            {"Allotted Fund", :bought_for_nothing, :sold_in_dollars}
          ] do
        trade!(world, dollar_share!(name), [{buy, ~D[2025-04-01]}], {sale, ~D[2025-05-02]})
      end

      assert conn |> review() |> left_out("#trades-card-excluded") == [
               "Left out of the trades: 1 sale whose buy has no figure in its currency; 1 sale " <>
                 "priced in a third currency; 1 sale whose buy was paid in another currency; " <>
                 "1 sale whose buy has an amount of zero.",
               "1 sale not convertible — it or a buy it closes is priced in a currency that is " <>
                 "neither the security's nor its account's — is left out of the trades: Franc " <>
                 "Fund.",
               "1 sale not convertible — a buy it closes was paid in another currency than the " <>
                 "sale's, which no stored figure bridges — is left out of the trades: Dollar " <>
                 "Fund.",
               "1 sale not convertible — a buy it closes has an amount of zero, which the rate " <>
                 "backfill does not complete — is left out of the trades: Allotted Fund.",
               "1 sale not convertible — a buy it closes has no figure in the sale's currency — " <>
                 "is left out of the trades: Arbolia Inc. Historical rates are fetched under " <>
                 "Accounts & depots → “Exchange rates”."
             ]
    end
  end
end
