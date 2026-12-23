defmodule PortfolixirWeb.TransactionSellPreviewTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      put_quote!: 3,
      sell!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Repo
  alias PortfolixirWeb.ExcludedSales
  alias PortfolixirWeb.Format

  # Synthetic figures only.

  defp world do
    world = base_world(name: "Sell Form", cash_name: "SF Cash", depot_name: "SF Depot")
    security = create_security!(name: "SF Equity", ticker: "SFE", asset_class: "equity")
    Map.put(world, :security, security)
  end

  defp booking(date, quantity, price), do: [date: date, quantity: quantity, price: price]

  defp change_form(view, params) do
    base = %{
      "type" => "sell",
      "date" => "2026-06-01",
      "securities_account_id" => "",
      "security_id" => "",
      "quantity" => "",
      "price" => "",
      "fees" => "0",
      "taxes" => "0",
      "notes" => ""
    }

    # #803: the form lives in the drawer the history's head opens.
    view |> element("#open-booking") |> render_click()

    view
    |> element("#transaction-form")
    |> render_change(%{"transaction" => Map.merge(base, params)})
  end

  # EUR-hub rates, units of USD per 1 EUR.
  defp usd_rates!(rates) do
    {:ok, _} =
      Fx.upsert_many(
        for {date, rate} <- rates do
          %{base_currency: "EUR", quote_currency: "USD", date: date, rate: rate, source: "manual"}
        end
      )
  end

  # Each lot row's cells, as the drawer shows them.
  defp shown_rows(view) do
    for row <-
          view
          |> render()
          |> Floki.parse_document!()
          |> Floki.find("#sell-lot-preview-table tbody tr"),
        do: row |> Floki.find("td") |> Enum.map(&text/1)
  end

  # The preview as the drawer shows it: each lot's open date, quantity used
  # and gross gain, the total, and the shortfall line (nil without one).
  defp shown_preview(view) do
    doc = view |> render() |> Floki.parse_document!() |> Floki.find("#sell-lot-preview")

    lots =
      for [date, quantity, _buy_price, gain | _rest] <- shown_rows(view),
          do: {date, quantity, gain}

    %{
      lots: lots,
      total: doc |> Floki.find(~s([data-role="preview-total"])) |> text(),
      shortfall:
        case Floki.find(doc, ~s([data-role="sell-shortfall"])) do
          [] -> nil
          line -> text(line)
        end
    }
  end

  defp text(node), do: node |> Floki.text() |> String.split() |> Enum.join(" ")

  # The sell of `date` as the trades read states it once it is stored.
  defp closed_trade(security, date) do
    trades = Ledger.list_trades_for_security(security.id)
    assert trades.orphan_sells == []
    assert [trade] = Enum.filter(trades.closed_trades, &(&1.close_date == date))

    %{
      lots:
        for lot <- trade.lots do
          quantity = lot.quantity |> Decimal.normalize() |> Decimal.to_string(:normal)
          {Date.to_iso8601(lot.open_date), quantity}
        end,
      total:
        if(trade.realized_pnl_abs,
          do: Format.signed_decimal(trade.realized_pnl_abs, 2) <> " " <> trade.currency_code,
          else: "—"
        )
    }
  end

  # 10 shares bought or sold as an import books them: priced in the account's
  # euros, with their worth in dollars beside it where `usd` gives one.
  defp import_trade!(w, security, type, date, price, usd) do
    euros = Decimal.mult(10, price)

    legs =
      if usd,
        do: %{
          security_amount: usd,
          settlement_amount: euros,
          settlement_fx_rate: Decimal.div(euros, usd)
        },
        else: %{}

    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(legs, %{
          portfolio_id: w.portfolio.id,
          securities_account_id: w.depot.id,
          cash_account_id: w.cash.id,
          security_id: security.id,
          type: type,
          date: date,
          quantity: "10",
          price: price,
          gross_amount: euros,
          currency_code: "EUR"
        })
      )

    tx
  end

  # User story (issue #620):
  # As a local portfolio maintainer entering a sell on the transaction form,
  # I want to see which FIFO purchase tranches the sale would consume and
  # the resulting gross gain, right where the sale is decided,
  # so that I can judge the sale before booking it.
  #
  # Acceptance criteria:
  # - With two buys (10 @ 100, 10 @ 120) and a sell of 15 @ 150, the panel
  #   lists both tranches (10 and 5 consumed) with per-tranche gross gains
  #   +500.00 and +150.00 and the total +650.00.
  # - The figure is labelled a gross gain with an explanatory tooltip and
  #   carries no tax wording.
  test "entering a sell shows the consumed FIFO tranches and the gross gain", %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(w, w.security, quantity: "10", price: "120", date: ~D[2026-02-02])

    {:ok, view, _html} = live(conn, "/transactions")

    html =
      change_form(view, %{
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(w.security.id),
        "quantity" => "15",
        "price" => "150"
      })

    assert html =~ "sell-lot-preview"
    assert html =~ "2026-01-02"
    assert html =~ "2026-02-02"
    assert html =~ "+500.00"
    assert html =~ "+150.00"
    assert html =~ "+650.00"
    assert html =~ "Gross gain"

    # The tooltip explains what the figure is and is not — and never as a
    # tax figure (ADR-0031 correction 1).
    assert html =~ "before fees"

    preview_html =
      case Regex.run(~r/<section id="sell-lot-preview".*?<\/section>/s, html) do
        [section] -> section
        _ -> html
      end

    refute preview_html =~ ~r/tax/i
    refute preview_html =~ ~r/steuer/i
  end

  # User story (Sprint 19 PR γ U3, the sweep):
  # As a German-speaking maintainer entering a sell,
  # I want each consumed tranche's open date as DD.MM.YYYY,
  # so that the preview reads its dates the way the history beside it does.
  #
  # Acceptance criteria:
  # - The tranches read "02.01.2026" and "02.02.2026"; the preview prints no
  #   ISO date (the date field above it keeps ISO).
  test "the German preview names each tranche's open date as DD.MM.YYYY", %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(w, w.security, quantity: "10", price: "120", date: ~D[2026-02-02])

    {:ok, view, _html} = live(conn, "/transactions?locale=de")

    change_form(view, %{
      "securities_account_id" => to_string(w.depot.id),
      "security_id" => to_string(w.security.id),
      "quantity" => "15",
      "price" => "150"
    })

    dates =
      view
      |> element("#sell-lot-preview-table")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.find("tbody tr td:first-child")
      |> Enum.map(&(&1 |> Floki.text() |> String.trim()))

    assert dates == ["02.01.2026", "02.02.2026"]
  end

  # User story (#1337; board 03 ①, Sprint 22 R10):
  # As a German-speaking operator entering a sell,
  # I want the preview's purchase prices and quantities in the history's
  # format,
  # so that one booking reads the same on both surfaces of the page.
  #
  # Acceptance criteria:
  # - A lot bought at 24 reads "24,00 EUR" (the history's stored-figure rule:
  #   its stored digits, at least two), one at 26.4 "26,40 EUR".
  # - A fractional quantity reads "2,5", never "2.5"; so does an uncovered
  #   shortfall.
  # - The history's price cell of the same buy reads "24,00".
  test "the German preview prints prices and quantities in the history's format",
       %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "5", price: "24", date: ~D[2026-01-02])
    buy!(w, w.security, quantity: "5", price: "26.4", date: ~D[2026-02-02])

    {:ok, view, _html} = live(conn, "/transactions?locale=de")

    change_form(view, %{
      "securities_account_id" => to_string(w.depot.id),
      "security_id" => to_string(w.security.id),
      "quantity" => "7,5",
      "price" => "30"
    })

    rows =
      view
      |> element("#sell-lot-preview-table")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.find("tbody tr")
      |> Enum.map(fn row ->
        row
        |> Floki.find("td")
        |> Enum.take(3)
        |> Enum.map(&(&1 |> Floki.text() |> String.split() |> Enum.join(" ")))
      end)

    assert rows == [
             ["02.01.2026", "5", "24,00 EUR"],
             ["02.02.2026", "2,5", "26,40 EUR"]
           ]

    history_prices =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find(~s(#transaction-list td[data-role="price"]))
      |> Enum.map(&(&1 |> Floki.text() |> String.split() |> Enum.join()))

    assert "24,00EUR" in history_prices

    change_form(view, %{
      "securities_account_id" => to_string(w.depot.id),
      "security_id" => to_string(w.security.id),
      "quantity" => "12,5",
      "price" => "30"
    })

    assert view |> element(~s([data-role="sell-shortfall"])) |> render() =~ "2,5 der"
  end

  # Acceptance criteria (board 03, found while drawing 1; Sprint 22 R10):
  # - The lot table fits the drawer: it no longer sizes to its max-content,
  #   its headings wrap, and a figure keeps its currency on its line, so the
  #   gross gain is not cut off at the drawer's width.
  test "the lot table fits the drawer instead of cutting off the gross gain" do
    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\.data-table-wrapper > #sell-lot-preview-table\s*\{[^}]*min-width:\s*min-content/

    assert css =~ ~r/\n#sell-lot-preview-table th\s*\{[^}]*white-space:\s*normal/
    assert css =~ ~r/\n#sell-lot-preview-table td\s*\{[^}]*white-space:\s*nowrap/
  end

  # User story (no preview outside a sell):
  # As a maintainer entering a buy,
  # I want no lot-consumption panel,
  # so that the preview appears only where a sale is decided.
  test "a buy shows no lot-consumption preview", %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])

    {:ok, view, _html} = live(conn, "/transactions")

    html =
      change_form(view, %{
        "type" => "buy",
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(w.security.id),
        "quantity" => "5",
        "price" => "110"
      })

    refute html =~ "sell-lot-preview"
  end

  # User story (price fallback + comma input):
  # As a German-locale maintainer typing "7,5" without a price yet,
  # I want the preview priced at the latest stored close,
  # so that the tranche view appears as soon as security and quantity exist.
  test "the preview prices at the latest close and accepts a comma quantity", %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])
    put_quote!(w.security, ~D[2026-05-01], "130")

    {:ok, view, _html} = live(conn, "/transactions")

    html =
      change_form(view, %{
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(w.security.id),
        "quantity" => "7,5"
      })

    assert html =~ "sell-lot-preview"
    # 7.5 x (130 - 100) = 225.00, at the latest stored price.
    assert html =~ "+225.00"
    assert html =~ "latest stored price"
  end

  # User story (over-sell warning):
  # As a maintainer entering more quantity than the open lots cover,
  # I want the shortfall named in the preview,
  # so that an over-sell is visible before booking.
  test "an over-sell names the uncovered shortfall", %{conn: conn} do
    w = world()
    buy!(w, w.security, quantity: "10", price: "100", date: ~D[2026-01-02])

    {:ok, view, _html} = live(conn, "/transactions")

    html =
      change_form(view, %{
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(w.security.id),
        "quantity" => "12",
        "price" => "150"
      })

    assert html =~ "not covered by open lots"
  end

  # User story (issues #620, #809):
  # As a maintainer correcting a stored sell in the drawer,
  # I want the preview to show the lots and the gain its closed trade has once
  # I save,
  # so that I correct a booking on the figures the correction leads to.
  #
  # Acceptance criteria:
  # - The booking under correction is no part of its own match: its lots count
  #   as open, no shortfall is named that the save does not leave, and a
  #   security sold off completely still shows its lots.
  # - The sale is matched at its place in the ledger's order: a sell booked
  #   after it, or later on its day, takes the lots it leaves.
  # - Moved behind another sell, it shows the lots that sell leaves.
  # - Every preview equals the closed trade the trades read serves after the
  #   save (no fees and no taxes here, so its result is the gross gain).
  @first_buy {~D[2026-01-05], "5", "40"}
  @second_buy {~D[2026-02-05], "5", "60"}

  for {name, buys, other_sells, stored, changes, lots, total} <- [
        {"with another lot still open", [@first_buy, @second_buy], [],
         {~D[2026-03-05], "5", "50"}, %{"price" => "55"}, [{"2026-01-05", "5", "+75.00 EUR"}],
         "+75.00 EUR"},
        {"raised within the shares its lot holds", [{~D[2026-01-05], "10", "40"}], [],
         {~D[2026-03-05], "6", "50"}, %{"quantity" => "7"}, [{"2026-01-05", "7", "+70.00 EUR"}],
         "+70.00 EUR"},
        {"that sold everything held", [@first_buy], [], {~D[2026-03-05], "5", "50"},
         %{"price" => "55"}, [{"2026-01-05", "5", "+75.00 EUR"}], "+75.00 EUR"},
        {"with a later sell stored", [@first_buy, @second_buy], [{~D[2026-04-05], "5", "70"}],
         {~D[2026-03-05], "5", "50"}, %{"price" => "55"}, [{"2026-01-05", "5", "+75.00 EUR"}],
         "+75.00 EUR"},
        {"moved behind another sell", [@first_buy, @second_buy], [{~D[2026-04-05], "5", "70"}],
         {~D[2026-03-05], "5", "50"}, %{"date" => "2026-05-05"},
         [{"2026-02-05", "5", "-50.00 EUR"}], "-50.00 EUR"}
      ] do
    @buys buys
    @other_sells other_sells
    @stored stored
    @changes changes
    @lots lots
    @total total

    test "a stored sell #{name} previews the trade the save leaves", %{conn: conn} do
      w = world()

      for {date, quantity, price} <- @buys,
          do: buy!(w, w.security, booking(date, quantity, price))

      {date, quantity, price} = @stored
      sell = sell!(w, w.security, booking(date, quantity, price))

      for {date, quantity, price} <- @other_sells,
          do: sell!(w, w.security, booking(date, quantity, price))

      {:ok, view, _html} = live(conn, "/transactions")
      render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})
      drawer = form(view, "#transaction-form", transaction: @changes)
      render_change(drawer)

      preview = shown_preview(view)
      assert preview == %{lots: @lots, total: @total, shortfall: nil}

      render_submit(drawer)

      assert closed_trade(w.security, Repo.reload!(sell).date) == %{
               lots: Enum.map(preview.lots, fn {date, quantity, _gain} -> {date, quantity} end),
               total: preview.total
             }
    end
  end

  test "a stored sell keeps its place among the sells of its day", %{conn: conn} do
    w = world()
    buy!(w, w.security, booking(~D[2026-01-05], "5", "40"))
    buy!(w, w.security, booking(~D[2026-02-05], "5", "60"))
    first = sell!(w, w.security, booking(~D[2026-03-05], "5", "50"))
    second = sell!(w, w.security, booking(~D[2026-03-05], "5", "50"))

    {:ok, view, _html} = live(conn, "/transactions")

    for {sell, lot} <- [
          {first, {"2026-01-05", "5", "+75.00 EUR"}},
          {second, {"2026-02-05", "5", "-25.00 EUR"}}
        ] do
      render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})
      view |> form("#transaction-form", transaction: %{"price" => "55"}) |> render_change()
      assert %{lots: [^lot], shortfall: nil} = shown_preview(view)
    end
  end

  # User story (issue #620):
  # As a maintainer entering a forgotten sell after a later one is stored,
  # I want the preview matched on the sell's own date,
  # so that it names the lots the booked sale closes, not those the later
  # sell left.
  #
  # Acceptance criteria:
  # - Dated before the stored sell, the new one shows the first lot; the
  #   closed trade has that lot and that gain once it is booked.
  # - Dated before the first buy, it shows no lot and the whole quantity as
  #   not covered.
  # - A date not typed yet reads as today; a date that is none shows no
  #   preview, as a quantity that is none does.
  test "a sell entered with an earlier date previews the lots open on that date",
       %{conn: conn} do
    w = world()
    buy!(w, w.security, booking(~D[2026-01-05], "5", "40"))
    buy!(w, w.security, booking(~D[2026-02-05], "5", "60"))
    sell!(w, w.security, booking(~D[2026-04-05], "5", "70"))

    {:ok, view, _html} = live(conn, "/transactions")

    entered = %{
      "securities_account_id" => to_string(w.depot.id),
      "security_id" => to_string(w.security.id),
      "quantity" => "5",
      "price" => "55"
    }

    change_form(view, Map.put(entered, "date", "2026-01-04"))

    assert shown_preview(view) == %{
             lots: [],
             total: "",
             shortfall: "5 of the entered quantity is not covered by open lots."
           }

    change_form(view, Map.put(entered, "date", ""))
    assert %{lots: [{"2026-02-05", "5", "-25.00 EUR"}]} = shown_preview(view)

    change_form(view, Map.put(entered, "date", "2026-03"))
    refute has_element?(view, "#sell-lot-preview")

    change_form(view, Map.put(entered, "date", "2026-03-05"))
    preview = shown_preview(view)

    assert preview == %{
             lots: [{"2026-01-05", "5", "+75.00 EUR"}],
             total: "+75.00 EUR",
             shortfall: nil
           }

    view |> form("#transaction-form") |> render_submit()

    assert closed_trade(w.security, ~D[2026-03-05]) == %{
             lots: [{"2026-01-05", "5"}],
             total: "+75.00 EUR"
           }
  end

  # User story (#569/#620 agreement):
  # As a maintainer selling an imported cross-currency position,
  # I want the preview to show the same price/currency decomposition as the
  # holdings and lot surfaces — or an honest dash,
  # so that the two surfaces cannot disagree.
  test "a cross-currency tranche shows the ADR-0033 decomposition", %{conn: conn} do
    w = base_world(name: "SF FX", cash_name: "SFF Cash", depot_name: "SFF Depot")
    security = create_security!(name: "SF US Equity", ticker: "SFU", currency: "USD")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-01-15],
        quantity: "10",
        price: "80.00",
        currency_code: "EUR",
        security_amount: "1000.00",
        settlement_amount: "800.00",
        settlement_fx_rate: "0.80"
      })

    # Current hub rate 1 EUR = 1.25 USD (0.80 EUR/USD).
    {:ok, _} =
      Portfolixir.Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-06-01],
          rate: "1.25",
          source: "manual"
        }
      ])

    {:ok, view, _html} = live(conn, "/transactions")

    html =
      change_form(view, %{
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(security.id),
        "quantity" => "10",
        "price" => "110"
      })

    assert html =~ "sell-lot-preview"
    # Native gross gain 10 x (110 - 100) = +100.00 USD; decomposition at
    # 0.80: price (1100-1000) x 0.8 = +80.00, currency 1000 x 0.8 - 800 = 0.
    assert html =~ "+100.00"
    assert html =~ "Price return"
    assert html =~ "Currency return"
    assert html =~ "+80.00"
  end

  # User story (issue #620; ADR-0015: a trade's rate is the one it settled at):
  # As a maintainer correcting a dollar sale of last spring in the drawer,
  # I want its currency return and base total at the sale's own rate,
  # so that a rate that moved since does not turn its result around.
  #
  # Acceptance criteria:
  # - 10 bought at 100 USD for 800 EUR, sold at 110 USD for 990 EUR: price
  #   return +90.00, currency return +100.00, total +190.00 EUR, which is what
  #   the two bookings moved, whatever rates are stored since.
  # - Another settlement amount moves them with it: 880 EUR, the rate the lot
  #   was bought at, leaves +80.00, 0.00 and +80.00.
  # - While no settlement figure is typed, the rate stored on or before the
  #   sale's date stands in (0.80 EUR a dollar, as for 880 EUR), never the
  #   latest one.
  test "a cross-currency sale is decomposed at its own rate, not at today's", %{conn: conn} do
    w = base_world(name: "SF FX", cash_name: "SFF Cash", depot_name: "SFF Depot")
    security = create_security!(name: "SF US Equity", ticker: "SFU", currency: "USD")

    usd_rates!([{~D[2026-01-05], "1.25"}, {~D[2026-06-01], "2"}])

    cross_trade!(
      w,
      security,
      booking(~D[2026-01-05], "10", "100") ++ [settled: "800", gross: "800"]
    )

    sell =
      cross_trade!(
        w,
        security,
        booking(~D[2026-03-05], "10", "110") ++ [type: "sell", settled: "990", gross: "990"]
      )

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})

    for {target, changes, decomposition} <- [
          {"notes", %{"notes" => "checked"}, ["+90.00", "+100.00", "+190.00 EUR"]},
          {"settlement_amount", %{"settlement_amount" => "880"},
           ["+80.00", "0.00", "+80.00 EUR"]},
          {"notes", %{"settlement_amount" => "", "settlement_fx_rate" => ""},
           ["+80.00", "0.00", "+80.00 EUR"]}
        ] do
      view
      |> form("#transaction-form", transaction: changes)
      |> render_change(%{"_target" => ["transaction", target]})

      assert [["2026-01-05", "10", "100.00 USD", "+100.00 USD" | ^decomposition]] =
               shown_rows(view)
    end
  end

  # User story (issue #620; ADR-0015, amendment of 2026-10-09, point 2: a
  # closed trade is in its sell's currency):
  # As a maintainer correcting an imported sale of a dollar security,
  # I want the preview to read its price in the euros it is booked in,
  # so that it shows the gain its closed trade states, not a euro price set
  # against a dollar cost.
  #
  # Acceptance criteria:
  # - 10 bought at 80 EUR (1,000 USD), sold at 88 EUR (1,100 USD): +80.00 EUR,
  #   its lot at 80.00 EUR, whatever booked the lot; corrected to 90 EUR,
  #   +100.00 EUR.
  # - A sale stored without its worth in dollars reads the same; its currency
  #   return is a dash where no rate is stored for it.
  # - A lot with no figure in euros shows a dash and says why, and so does the
  #   total, as its closed trade does.
  # - Every total equals the closed trade's result after the save, in amount
  #   and currency.
  @unchanged %{"notes" => "checked"}

  for {name, lot, usd, changes, row, total} <- [
        {"with its lot imported", :imported, "1100", @unchanged,
         ["80.00 EUR", "+80.00 EUR", "+80.00", "0.00", "+80.00 EUR"], "+80.00 EUR"},
        {"corrected in its price", :imported, "1100", %{"price" => "90"},
         ["80.00 EUR", "+100.00 EUR", "+100.00", "0.00", "+100.00 EUR"], "+100.00 EUR"},
        {"with its lot booked in dollars", :booked, "1100", @unchanged,
         ["80.00 EUR", "+80.00 EUR", "+80.00", "0.00", "+80.00 EUR"], "+80.00 EUR"},
        {"without its worth in dollars", :imported, nil, @unchanged,
         ["80.00 EUR", "+80.00 EUR", "—", "—", "—"], "+80.00 EUR"},
        {"without it, like its lot", :bare, nil, @unchanged,
         ["80.00 EUR", "+80.00 EUR", "—", "—", "—"], "+80.00 EUR"},
        {"with its lot paid in dollars", :paid_in_dollars, "1100", @unchanged, ["—", "—"], "—"}
      ] do
    @lot lot
    @usd usd
    @changes changes
    @row row
    @total total

    test "a sale imported in euros, #{name}, previews the trade the save leaves", %{conn: conn} do
      w = base_world(name: "SF FX", cash_name: "SFF Cash", depot_name: "SFF Depot")
      security = create_security!(name: "SF US Equity", ticker: "SFU", currency: "USD")
      in_dollars = booking(~D[2026-01-05], "10", "100")

      case @lot do
        :imported ->
          import_trade!(w, security, "buy", ~D[2026-01-05], "80", "1000")

        :bare ->
          import_trade!(w, security, "buy", ~D[2026-01-05], "80", nil)

        :booked ->
          cross_trade!(w, security, in_dollars ++ [settled: "800", gross: "800"])

        :paid_in_dollars ->
          accounts = [currency: "USD", cash_name: "SFF Dollars", depot_name: "SFF Dollar Depot"]
          dollar_world = Map.merge(w, add_depot(w.portfolio, accounts))
          buy!(dollar_world, security, in_dollars ++ [currency: "USD"])
      end

      sell = import_trade!(w, security, "sell", ~D[2026-03-05], "88", @usd)

      {:ok, view, _html} = live(conn, "/transactions")
      render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})
      drawer = form(view, "#transaction-form", transaction: @changes)
      render_change(drawer)

      assert [["2026-01-05", "10" | @row]] = shown_rows(view)
      assert %{total: @total, shortfall: nil} = shown_preview(view)

      why = ~s(#sell-lot-preview-table td[title^="Buy paid in another currency"])
      assert has_element?(view, why) == (@total == "—")

      render_submit(drawer)

      assert closed_trade(security, ~D[2026-03-05]) == %{
               lots: [{"2026-01-05", "10"}],
               total: @total
             }
    end
  end

  # User story (issue #1625 beside #1369):
  # As a maintainer who picks a dollar depot for a sale imported in euros, which
  # the save refuses,
  # I want the preview to state no gain and say why,
  # so that it never reads the price of 88 euros as 88 dollars.
  test "a sale imported in euros has no gain on a dollar depot", %{conn: conn} do
    w = base_world(name: "SF FX", cash_name: "SFF Cash", depot_name: "SFF Depot")
    security = create_security!(name: "SF US Equity", ticker: "SFU", currency: "USD")
    accounts = [currency: "USD", cash_name: "SFF Dollars", depot_name: "SFF Dollar Depot"]
    dollars = add_depot(w.portfolio, accounts)
    import_trade!(w, security, "buy", ~D[2026-01-05], "80", "1000")
    sell = import_trade!(w, security, "sell", ~D[2026-03-05], "88", "1100")

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(sell.id)})
    chosen = %{"securities_account_id" => to_string(dollars.depot.id)}
    view |> form("#transaction-form", transaction: chosen) |> render_change()

    assert %{total: "—", lots: [{"2026-01-05", "10", "—"}]} = shown_preview(view)
    why = ExcludedSales.definition(:third_currency)
    assert has_element?(view, ~s(#sell-lot-preview-table td[title="#{why}"]))
  end

  # User story (issue #1369; ADR-0028, a sale dated before a split):
  # As a maintainer entering a forgotten sale from before a split,
  # I want the price hint to say that its figure is in the shares of that day,
  # so that I do not look for a price the history and the quotes never had.
  #
  # Acceptance criteria (10 bought at 100, split 2:1 on 2026-03-01, a buy at 55
  # on 2026-03-05, then a quote of 56):
  # - Dated the day before the split, the sale is priced at 110.00, then at
  #   112.00, and the hint names the source and "in the shares of the sale's
  #   day"; in German too.
  # - Dated after it, the hint names the stored price as it stands.
  test "the price hint says when a split since restated the stored price", %{conn: conn} do
    w = world()
    buy!(w, w.security, booking(~D[2026-01-02], "10", "100"))

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: w.security.id,
        date: ~D[2026-03-01],
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    buy!(w, w.security, booking(~D[2026-03-05], "1", "55"))

    hint = fn locale, date ->
      {:ok, view, _html} = live(conn, "/transactions?locale=#{locale}")

      change_form(view, %{
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(w.security.id),
        "quantity" => "10",
        "date" => date
      })

      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find(~s([data-role="preview-price-hint"]))
      |> text()
    end

    assert hint.("en", "2026-02-28") ==
             "Priced at the last own trade price, in the shares of the sale's day: " <>
               "110.00 (2026-03-05)."

    assert hint.("de", "2026-02-28") ==
             "Bepreist zum letzten eigenen Handelspreis, in den Stücken des Verkaufstags: " <>
               "110,00 (05.03.2026)."

    assert hint.("en", "2026-03-06") == "Priced at the last own trade price: 55.00 (2026-03-05)."

    put_quote!(w.security, ~D[2026-03-06], "56")

    assert hint.("en", "2026-02-28") ==
             "Priced at the latest stored price, in the shares of the sale's day: 112.00."

    assert hint.("de", "2026-02-28") ==
             "Bepreist zum zuletzt gespeicherten Preis, in den Stücken des Verkaufstags: 112,00."

    assert hint.("en", "2026-03-06") == "Priced at the latest stored price: 56.00."
  end

  # User story (issue #1369, honesty over availability):
  # As a maintainer entering a sale of a dollar security last bought in euros,
  # I want no price named where no stored rate turns those euros into dollars,
  # so that the hint does not state a price there is none of.
  #
  # Acceptance criteria:
  # - The gain and the total are a dash that says no price is available, and
  #   no line above the lots names a price.
  test "a last trade price no rate converts is no price, and no hint names one", %{conn: conn} do
    w = base_world(name: "SF FX", cash_name: "SFF Cash", depot_name: "SFF Depot")
    security = create_security!(name: "SF US Equity", ticker: "SFU", currency: "USD")
    in_dollars = booking(~D[2026-01-05], "10", "100")
    cross_trade!(w, security, in_dollars ++ [settled: "800", gross: "800"])
    import_trade!(w, security, "buy", ~D[2026-02-05], "80", nil)

    {:ok, view, _html} = live(conn, "/transactions")

    change_form(view, %{
      "securities_account_id" => to_string(w.depot.id),
      "security_id" => to_string(security.id),
      "quantity" => "10",
      "date" => "2026-03-05"
    })

    assert [["2026-01-05", "10", "100.00 USD", "—", "—", "—", "—"]] = shown_rows(view)
    assert %{total: "—"} = shown_preview(view)
    refute has_element?(view, ~s([data-role="preview-price-hint"]))

    why = ~s(#sell-lot-preview-table td[title="No price is available for this security."])
    assert has_element?(view, why)
  end
end
