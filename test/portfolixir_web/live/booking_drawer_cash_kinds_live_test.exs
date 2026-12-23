defmodule PortfolixirWeb.BookingDrawerCashKindsLiveTest do
  # The seven one-amount cash kinds in the booking drawer (ADR-0036, risk
  # tier: money). The drawer writes through the ledger functions the API
  # uses, so what it stores is held against the API's answer to the same
  # write. Every name, figure and date is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book!: 3,
      book_cash!: 5,
      cash!: 2,
      cash_transfer!: 5,
      create_security!: 1,
      deposit!: 3
    ]

  import PortfolixirWeb.BookingDrawer,
    only: [change: 3, choices: 2, edit: 2, fields: 1, input: 2, record: 1, said: 1, save: 2]

  import PortfolixirWeb.ConnCase, only: [api_request: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Portfolios

  @direction "[data-role='cash-direction']"
  @sub "#booking-drawer .detail-pane-sub"

  # The fields a booking stores that the API and the drawer both write.
  @compared [
    :type,
    :date,
    :portfolio_id,
    :cash_account_id,
    :security_id,
    :gross_amount,
    :taxes,
    :fees,
    :currency_code,
    :securities_account_id,
    :quantity,
    :price,
    :settlement_fx_rate,
    :settlement_amount,
    :security_amount
  ]

  describe "with a depot" do
    # 1,000.00 on Test-Cash.
    setup do
      world = base_world(cash_name: "Test-Cash", depot_name: "Depot Muster")
      deposit!(world, "1000.00", ~D[2026-10-01])
      %{world: world, security: create_security!(name: "Arbolia Inc.", ticker: "ARBO")}
    end

    # User story:
    # As the operator whose import refused a sale and named "book the tax
    # refund by hand" as the remedy,
    # I want to book a tax refund in the drawer,
    # so that the import's remedy is finished on a screen, not over the API.
    #
    # Acceptance criteria:
    # - "Tax refund" turns the form into the cash form: a cash account, an
    #   optional security, the amount in the account's currency and the way
    #   the cash moves; no depot, quantity, price or taxes.
    # - Saving books the refund on Test-Cash in its currency, 1,000.00 →
    #   1,012.40, journaled as a create under the operator's actor.
    # - The API's answer for the same write stores the same fields and moves
    #   the balance by the same 12.40 (1,012.40 → 1,024.80).
    test "a tax refund books through the drawer as the API books it",
         %{conn: conn, world: world} do
      view = new_booking(conn, "tax_refund", world.cash)

      assert fields(view) == ~w(type date cash_account_id security_id gross_amount notes)
      assert text(view, amount_label()) == "Amount (EUR)"
      assert text(view, @direction) == "Credited to Test-Cash."
      assert text(view, @sub) == "Books to the chosen cash account, in its currency."

      save(view,
        date: "2026-10-08",
        gross_amount: "12.40",
        notes: "remedy of the refused sale"
      )

      refute has_element?(view, "#booking-drawer")
      assert said(view) == "Transaction recorded"

      assert [booked] = booked("tax_refund")
      assert_decimal(booked.gross_amount, "12.40")
      assert booked.currency_code == "EUR"
      assert booked.cash_account_id == world.cash.id
      assert booked.portfolio_id == world.portfolio.id
      assert booked.security_id == nil
      assert booked.notes == "remedy of the refused sale"
      assert balance(world.cash) == "1012.40"
      assert newest_entry(booked, :create).actor_type == :owner_ui

      api =
        api_request(:post, "/api/v1/transactions", %{
          "transaction" => %{
            "type" => "tax_refund",
            "date" => "2026-10-08",
            "portfolio_id" => world.portfolio.id,
            "cash_account_id" => world.cash.id,
            "gross_amount" => "12.40",
            "currency_code" => "EUR"
          }
        })

      assert %{"data" => %{"id" => api_id}} = json_response(api, 201)
      assert stored_fields(api_id) == stored_fields(booked.id)
      assert balance(world.cash) == "1024.80"
    end

    # User story:
    # As the operator booking any one-amount cash kind,
    # I want the kind to give the direction and the fields,
    # so that I never type a sign and never meet a field the kind does not
    # store.
    #
    # Acceptance criteria:
    # - The seven kinds book 10.00 each on Test-Cash: dividend, interest,
    #   deposit and tax refund credit it, removal, fee and tax debit it; the
    #   balance reads 1,000.00 + 4 × 10.00 − 3 × 10.00 = 1,010.00.
    # - A dividend asks for its security; interest, fee, tax and tax refund
    #   offer to name none; a deposit and a removal have no field for one.
    #   Taxes are a field of a dividend and of interest only.
    test "each cash kind books its direction and shows its own fields",
         %{conn: conn, world: world, security: security} do
      credit = "Credited to Test-Cash."
      debit = "Debited from Test-Cash."

      #  kind          direction  security select's first line  taxes  balance after its 10.00
      rows = [
        {"dividend", credit, "Select security", true, "1010.00"},
        {"interest", credit, "No security", true, "1020.00"},
        {"deposit", credit, nil, false, "1030.00"},
        {"removal", debit, nil, false, "1020.00"},
        {"fee", debit, "No security", false, "1010.00"},
        {"tax", debit, "No security", false, "1000.00"},
        {"tax_refund", credit, "No security", false, "1010.00"}
      ]

      view = open(conn, "/transactions")

      shown =
        for {kind, _direction, _security, _taxes?, _balance} <- rows do
          view |> record() |> change(:type, kind) |> change(:cash_account_id, world.cash.id)

          first = view |> choices(:security_id) |> List.first({nil, nil}) |> elem(1)
          direction = text(view, @direction)
          taxes? = "taxes" in fields(view)

          named = if kind == "dividend", do: [security_id: security.id], else: []
          save(view, [date: "2026-10-08", gross_amount: "10.00"] ++ named)

          {kind, direction, first, taxes?, balance(world.cash)}
        end

      assert shown == rows
    end

    # User story:
    # As the operator booking a fee on an account kept in US dollars,
    # I want the booking in that account's currency, whatever the form held,
    # so that the drawer never books a cash kind in another currency without
    # its rate.
    #
    # Acceptance criteria:
    # - The amount reads "Amount (USD)" once USD-Konto is chosen.
    # - A fee of 4.90 to USD-Konto is stored in USD, in USD-Konto's
    #   portfolio, and moves its balance from 0 to −4.90.
    test "a cash booking takes the chosen account's currency and portfolio", %{conn: conn} do
      usd =
        base_world(
          name: "Dollars",
          cash_name: "USD-Konto",
          depot_name: "Depot 2",
          currency: "USD"
        )

      view = new_booking(conn, "fee", usd.cash)
      assert text(view, amount_label()) == "Amount (USD)"

      save(view, date: "2026-10-08", gross_amount: "4.90")

      assert [fee] = booked("fee")
      assert fee.currency_code == "USD"
      assert fee.portfolio_id == usd.portfolio.id
      assert balance(usd.cash) == "-4.90"
    end

    # User story:
    # As the operator who typed a fee with a minus,
    # I want the refusal under the amount and on the page, with what I typed
    # kept,
    # so that I correct one figure instead of typing the booking again.
    test "a refused amount keeps the drawer and names the field", %{conn: conn, world: world} do
      view = new_booking(conn, "fee", world.cash)
      save(view, date: "2026-10-08", gross_amount: "-9.90")

      assert balance(world.cash) == "1000.00"
      assert has_element?(view, "input[name='transaction[gross_amount]'][aria-invalid='true']")
      assert input(view, :gross_amount) == "-9.90"
      assert text(view, "#tx-error-gross_amount") == "must be greater than 0"
      assert said(view) == "Amount must be greater than 0"
    end

    # User story:
    # As the operator whose dividend was booked with the wrong amount,
    # I want to correct its amount in the drawer,
    # so that the screen corrects what the API corrects, the balance moves by
    # the difference, and the journal records the edit.
    #
    # Acceptance criteria:
    # - Edit opens the same cash form, prefilled: 48.75 and taxes 8.61; the
    #   kind and the cash account are disabled, and the help line states that
    #   limit with "Delete…" as its remedy.
    # - Saving 50.00 with taxes 8.75 corrects the row in place (no second
    #   row): Test-Cash 1,048.75 → 1,050.00, by the difference 1.25.
    # - The journal holds one update under the operator's actor, its
    #   before-image 48.75 and its after-image 50.00.
    # - The API's PATCH of the same change to a twin dividend stores the same
    #   figures and moves the balance by the same 1.25 (1,098.75 → 1,100.00).
    test "a dividend corrected in the drawer moves the balance by the difference",
         %{conn: conn, world: world, security: security} do
      dividend = fn ->
        attrs = [security_id: security.id, taxes: "8.61"]
        book_cash!(world, "dividend", "48.75", ~D[2026-10-05], attrs)
      end

      corrected = dividend.()
      view = conn |> open("/transactions") |> edit(corrected)

      refute has_element?(view, "#note-form")
      assert has_element?(view, "#transaction-form select[name='transaction[type]'][disabled]")

      assert has_element?(
               view,
               "#transaction-form select[name='transaction[cash_account_id]'][disabled]"
             )

      assert {input(view, :gross_amount), input(view, :taxes)} == {"48.75", "8.61"}

      assert text(view, "#booking-edit-help") ==
               "The kind and the cash account of a booked transaction are fixed; a booking of the wrong kind or on the wrong account is deleted and recorded again. Delete…"

      assert has_element?(view, "#booking-edit-help button.link-button[phx-click='ask_delete']")
      refute has_element?(view, "[data-role='booking-imported']")

      save(view, gross_amount: "50.00", taxes: "8.75")

      refute has_element?(view, "#booking-drawer")
      assert said(view) == "Transaction updated"
      assert Ledger.count_transactions() == 2
      assert balance(world.cash) == "1050.00"

      entry = newest_entry(corrected, :update)
      assert entry.actor_type == :owner_ui
      assert Decimal.equal?(entry.before["gross_amount"], "48.75")
      assert Decimal.equal?(entry.after["gross_amount"], "50.00")

      twin = dividend.()
      assert balance(world.cash) == "1098.75"

      api =
        api_request(:patch, "/api/v1/transactions/#{twin.id}", %{
          "transaction" => %{"gross_amount" => "50.00", "taxes" => "8.75"}
        })

      assert json_response(api, 200)
      assert balance(world.cash) == "1100.00"
      assert stored_fields(corrected.id) == stored_fields(twin.id)

      stored = Ledger.get_transaction(corrected.id)
      assert_decimal(stored.gross_amount, "50.00")
      assert_decimal(stored.taxes, "8.75")
    end

    # User story:
    # As the operator correcting an imported dividend,
    # I want its kind and its cash account kept whatever the save carries,
    # and to be told what the next import does with my correction,
    # so that a correction never re-denominates a booking or changes what it
    # is.
    #
    # Acceptance criteria:
    # - An imported booking's edit carries one attention note.
    # - A save that carries another kind and another cash account changes
    #   the amount alone: the row stays a dividend on Test-Cash, its import
    #   hash kept, and Tagesgeld is untouched.
    test "an edit keeps the kind, the cash account and the import hash",
         %{conn: conn, world: world, security: security} do
      savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")
      hash = String.duplicate("c3", 32)

      imported =
        MergeWorlds.import_dividend!(
          {world.depot, world.cash},
          security,
          "80.00",
          ~D[2026-10-05],
          hash
        )

      view = conn |> open("/transactions") |> edit(imported)

      assert text(view, "[data-role='booking-imported']") =~
               "This booking came from an import. Corrected here, it stays so: a re-import of the same file does not book it again, and once its amount or taxes are changed, the import's correction names it as edited by hand."

      render_submit(view, "save_transaction", %{
        "transaction" => %{
          "type" => "fee",
          "cash_account_id" => to_string(savings.cash.id),
          "date" => "2026-10-05",
          "security_id" => to_string(security.id),
          "gross_amount" => "80.10",
          "taxes" => "12.00"
        }
      })

      stored = Ledger.get_transaction(imported.id)
      assert stored.type == "dividend"
      assert stored.cash_account_id == world.cash.id
      assert stored.import_hash == hash
      assert_decimal(stored.gross_amount, "80.10")
      assert balance(world.cash) == "1080.10"
      assert balance(savings.cash) == "0.00"
    end

    # User story:
    # As the operator opening Edit on a booking the cash form cannot carry,
    # I want the notes-only drawer, with a help line that names what the
    # screen books,
    # so that a corrected amount never sits beside a stale rate, and a
    # two-legged booking is never half-corrected.
    #
    # Acceptance criteria:
    # - A dividend booked in USD on the EUR account Test-Cash, with its rate
    #   stored, opens notes-only.
    # - A cash transfer opens notes-only, and its help line says what the
    #   screen books and how this booking is corrected.
    test "a booking in another currency than its account, and a transfer, stay notes-only",
         %{conn: conn, world: world} do
      usd = create_security!(name: "Wrenfield Gardens Corp", ticker: "WGC", currency: "USD")
      savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")

      foreign =
        book!(world, "dividend",
          security_id: usd.id,
          cash_account_id: world.cash.id,
          gross_amount: "80.00",
          currency_code: "USD",
          settlement_fx_rate: "0.8",
          settlement_amount: "64.00",
          date: ~D[2026-10-05]
        )

      transfer = cash_transfer!(world, world.cash, savings.cash, "200.00", ~D[2026-10-06])

      for booking <- [foreign, transfer] do
        view = conn |> open("/transactions") |> edit(booking)
        assert has_element?(view, "#note-form"), booking.type
        refute has_element?(view, "#transaction-form"), booking.type
      end

      view = conn |> open("/transactions") |> edit(transfer)

      assert text(view, "#booking-edit-help") =~
               "The date, amounts and accounts of this booking are fixed here; the screen books buys, sells and cash bookings, not this kind. The booking is corrected over the API or MCP, or it is deleted and booked again there."
    end

    # User story:
    # As the operator reading the page in German,
    # I want the cash form's direction and its sub line in German,
    # so that the new form reads like the rest of the drawer.
    test "the cash form reads German", %{conn: conn, world: world} do
      view = conn |> german() |> new_booking("tax_refund", world.cash)

      assert text(view, @direction) == "Wird Test-Cash gutgeschrieben."
      assert text(view, amount_label()) == "Betrag (EUR)"
      assert {"", "Kein Wertpapier"} = hd(choices(view, :security_id))
      assert text(view, @sub) == "Bucht auf das gewählte Verrechnungskonto, in dessen Währung."

      change(view, :type, "fee")
      assert text(view, @direction) == "Wird von Test-Cash abgebucht."
    end
  end

  describe "without a depot" do
    setup do
      {:ok, portfolio} =
        Portfolios.create_portfolio(Actor.owner_ui(), %{
          name: "Cash Only",
          base_currency_code: "EUR"
        })

      %{cash: cash!(portfolio, "Rücklage")}
    end

    # User story:
    # As the operator of an instance that holds cash accounts and no depot,
    # I want "Record transaction" to open the drawer on the cash form,
    # so that a deposit, a removal, interest, a fee, a tax or a tax refund is
    # booked on a screen, not over the API.
    #
    # Acceptance criteria:
    # - The drawer opens on a deposit and offers the kinds a cash account
    #   books alone; buy, sell and dividend need a depot and are absent.
    # - Saving books the deposit on the cash account in its currency:
    #   0.00 → 250.00.
    test "the drawer opens on a deposit, offers the cash kinds and books it",
         %{conn: conn, cash: cash} do
      view = conn |> open("/transactions") |> record()

      assert Enum.map(choices(view, :type), &elem(&1, 0)) ==
               ~w(interest deposit removal fee tax tax_refund)

      assert fields(view) == ~w(type date cash_account_id gross_amount notes)

      save(view, date: "2026-10-15", cash_account_id: cash.id, gross_amount: "250.00")

      refute has_element?(view, "#booking-drawer")
      assert [%{type: "deposit"} = deposit] = Ledger.list_transactions()
      assert deposit.cash_account_id == cash.id
      assert deposit.currency_code == "EUR"
      assert balance(cash) == "250.00"
    end

    # User story:
    # As the operator reading why the drawer offers no buy,
    # I want the setup line to say which bookings need a depot,
    # so that I do not open one for a deposit.
    test "the setup line says what needs a depot, in both languages", %{conn: conn} do
      view = open(conn, "/transactions")

      assert text(view, "#transaction-setup-empty p") =~
               "Buys and sells need a depot. Deposits, removals, interest, fees, taxes and tax refunds book on a cash account alone."

      assert has_element?(view, "#transaction-setup-empty a[href='/portfolios']")

      view = conn |> german() |> open("/transactions")

      assert text(view, "#transaction-setup-empty p") =~
               "Käufe und Verkäufe brauchen ein Depot. Einlagen, Entnahmen, Zinsen, Gebühren, Steuern und Steuererstattungen bucht ein Verrechnungskonto allein."

      assert text(view, "#open-booking") == "Transaktion erfassen"
    end
  end

  # The drawer open for a new booking of `kind` on `cash`.
  defp new_booking(conn, kind, cash) do
    conn
    |> open("/transactions")
    |> record()
    |> change(:type, kind)
    |> change(:cash_account_id, cash.id)
  end

  defp amount_label,
    do: "#transaction-form label:has(input[name='transaction[gross_amount]']) > span"

  defp booked(type), do: Enum.filter(Ledger.list_transactions(), &(&1.type == type))

  # At the cent; an account without a booking has none.
  defp balance(cash) do
    Ledger.cash_balances()
    |> Map.get(cash.id, Decimal.new(0))
    |> Decimal.round(2)
    |> Decimal.to_string(:normal)
  end

  defp stored_fields(id), do: Transaction |> Portfolixir.Repo.get!(id) |> Map.take(@compared)

  defp newest_entry(%{id: id}, operation) do
    [resource_type: "transaction", resource_id: to_string(id), operation: operation]
    |> Journal.list_entries()
    |> List.first()
  end
end
