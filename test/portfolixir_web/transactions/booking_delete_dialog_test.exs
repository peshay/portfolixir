defmodule PortfolixirWeb.Transactions.BookingDeleteDialogTest do
  # The delete dialog's own contract: `prepare/2` builds what it shows,
  # `dialog/1` shows it, `delete/2` runs the confirmed delete. What the page
  # adds is live/transaction_delete_live_test. Every name, figure and date
  # is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book!: 3,
      book_cash!: 4,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      security_transfer!: 6,
      sell!: 3,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [text: 1, text: 2, text: 3, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Interleave
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias PortfolixirWeb.Transactions.BookingDeleteDialog

  @recomputed %{
    "en" => " Holdings, balances, returns and trades are recomputed without this booking.",
    "de" => " Bestände, Kontostände, Rendite und Trades werden ohne diese Buchung neu berechnet."
  }

  describe "what the dialog says" do
    # One portfolio: Girokonto with Depot 1 and Tagesgeld with Depot 2.
    setup do
      world = base_world(name: "Hauptportfolio", cash_name: "Girokonto", depot_name: "Depot 1")
      savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2")
      %{world: world, savings: Map.put(savings, :portfolio, world.portfolio)}
    end

    # User story (#912):
    # As the operator deleting a booking,
    # I want the dialog to say how many units each depot and how much money
    # each account has afterwards, today,
    # so that the sentence matches what the holdings and the balances show
    # after the delete.
    #
    # Acceptance criteria:
    # - A booking before a split states its quantity at today's count, on
    #   both sides of a transfer; one unit is a unit.
    # - A balance set after the booking bounds the money: until the day
    #   before it, the first one after the booking counts. Set on the
    #   booking's own day, it leaves the balance as set and names no amount.
    # - A set balance's own delete says the account follows its bookings
    #   again.
    test "the sentence states each depot and account as they stand afterwards",
         %{world: world, savings: savings} do
      doubled = create_security!(name: "Kestrel Robotik SE")
      halved = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")
      plain = create_security!(name: "Global Aktien ETF", ticker: "GAE")

      stated_balance!(savings.cash, "900", ~D[2026-08-31])
      set_balance = stated_balance!(savings.cash, "900", ~D[2026-09-30])
      stated_balance!(savings.cash, "900", ~D[2026-10-31])

      unchanged =
        " From the balance set on 2026-09-30 on, the balance of Tagesgeld stays unchanged."

      bleibt = " Ab dem am 30.09.2026 gesetzten Saldo bleibt der Stand von Tagesgeld unverändert."

      rows = [
        {"a buy before a split",
         buy!(world, doubled, quantity: "10", price: "80", date: ~D[2026-09-01]),
         "Afterwards Depot 1 holds 20 fewer units of Kestrel Robotik SE, and Girokonto has 800.00 EUR more.",
         "Danach hält Depot 1 20 Stück Kestrel Robotik SE weniger, und Girokonto hat 800,00 EUR mehr."},
        {"a sell before a split",
         sell!(world, doubled, quantity: "4", price: "90", date: ~D[2026-09-05]),
         "Afterwards Depot 1 holds 8 more units of Kestrel Robotik SE, and Girokonto has 360.00 EUR less.",
         "Danach hält Depot 1 8 Stück Kestrel Robotik SE mehr, und Girokonto hat 360,00 EUR weniger."},
        {"a security transfer before a split",
         security_transfer!(world, world.depot, savings.depot, doubled, "3", ~D[2026-09-05]),
         "Afterwards Depot 1 holds 6 more units of Kestrel Robotik SE, and Depot 2 holds 6 fewer units of Kestrel Robotik SE.",
         "Danach hält Depot 1 6 Stück Kestrel Robotik SE mehr, und Depot 2 hält 6 Stück Kestrel Robotik SE weniger."},
        {"a buy before a reverse split",
         buy!(world, halved, quantity: "10", price: "80", date: ~D[2026-09-01]),
         "Afterwards Depot 1 holds 5 fewer units of Nordwind Industrie AG, and Girokonto has 800.00 EUR more.",
         "Danach hält Depot 1 5 Stück Nordwind Industrie AG weniger, und Girokonto hat 800,00 EUR mehr."},
        {"one unit delivered in",
         delivery!(world, "inbound_delivery", plain, "1", ~D[2026-09-24]),
         "Afterwards Depot 1 holds 1 fewer unit of Global Aktien ETF.",
         "Danach hält Depot 1 1 Stück Global Aktien ETF weniger."},
        {"one unit transferred",
         security_transfer!(world, world.depot, savings.depot, plain, "1", ~D[2026-09-25]),
         "Afterwards Depot 1 holds 1 more unit of Global Aktien ETF, and Depot 2 holds 1 fewer unit of Global Aktien ETF.",
         "Danach hält Depot 1 1 Stück Global Aktien ETF mehr, und Depot 2 hält 1 Stück Global Aktien ETF weniger."},
        {"a removal", book_cash!(world, "removal", "300", ~D[2026-09-12]),
         "Afterwards Girokonto has 300.00 EUR more.", "Danach hat Girokonto 300,00 EUR mehr."},
        {"a deposit", deposit!(world, "400", ~D[2026-09-14]),
         "Afterwards Girokonto has 400.00 EUR less.", "Danach hat Girokonto 400,00 EUR weniger."},
        {"a removal before a set balance", book_cash!(savings, "removal", "300", ~D[2026-09-12]),
         "Afterwards Tagesgeld has 300.00 EUR more until 2026-09-29." <> unchanged,
         "Danach hat Tagesgeld bis zum 29.09.2026 300,00 EUR mehr." <> bleibt},
        {"a deposit before a set balance", deposit!(savings, "400", ~D[2026-09-14]),
         "Afterwards Tagesgeld has 400.00 EUR less until 2026-09-29." <> unchanged,
         "Danach hat Tagesgeld bis zum 29.09.2026 400,00 EUR weniger." <> bleibt},
        {"a deposit on a set balance's day", deposit!(savings, "50", ~D[2026-09-30]),
         "Afterwards the balance of Tagesgeld stays as set on 2026-09-30.",
         "Danach bleibt der Stand von Tagesgeld, wie er am 30.09.2026 gesetzt wurde."},
        {"a buy before a set balance, its fee in the amount",
         buy!(savings, plain, quantity: "40", price: "62.50", fees: "4.90", date: ~D[2026-09-22]),
         "Afterwards Depot 2 holds 40 fewer units of Global Aktien ETF, and Tagesgeld has 2,504.90 EUR more until 2026-09-29." <>
           unchanged,
         "Danach hält Depot 2 40 Stück Global Aktien ETF weniger, und Tagesgeld hat bis zum 29.09.2026 2.504,90 EUR mehr." <>
           bleibt},
        {"a sell before a set balance",
         sell!(savings, plain, quantity: "4", price: "90", date: ~D[2026-09-23]),
         "Afterwards Depot 2 holds 4 more units of Global Aktien ETF, and Tagesgeld has 360.00 EUR less until 2026-09-29." <>
           unchanged,
         "Danach hält Depot 2 4 Stück Global Aktien ETF mehr, und Tagesgeld hat bis zum 29.09.2026 360,00 EUR weniger." <>
           bleibt},
        {"a buy on a set balance's day",
         buy!(savings, plain, quantity: "2", price: "60", date: ~D[2026-09-30]),
         "Afterwards Depot 2 holds 2 fewer units of Global Aktien ETF, and the balance of Tagesgeld stays as set on 2026-09-30.",
         "Danach hält Depot 2 2 Stück Global Aktien ETF weniger, und der Stand von Tagesgeld bleibt, wie er am 30.09.2026 gesetzt wurde."},
        {"the set balance", set_balance,
         "Afterwards Tagesgeld carries no balance set on 2026-09-30; its balance follows the bookings again.",
         "Danach trägt Tagesgeld keinen am 30.09.2026 gesetzten Saldo mehr; sein Stand folgt wieder den Buchungen."}
      ]

      split!(doubled, ~D[2026-09-15], {2, 1})
      split!(halved, ~D[2026-09-15], {1, 2})

      for {row, booking, english, german} <- rows,
          {locale, sentence} <- [{"en", english}, {"de", german}] do
        assert consequence(dialog(booking, [world, savings], locale)) ==
                 sentence <> @recomputed[locale],
               "#{row}, #{locale}"
      end
    end

    # Acceptance criteria (#912): a transfer names what each of its accounts
    # has afterwards, each bounded by the balance set on that account.
    test "a cash transfer's sentence bounds each account by its own set balance",
         %{world: world, savings: savings} do
      transfer = cash_transfer!(world, world.cash, savings.cash, "200", ~D[2026-09-10])

      assert consequence(dialog(transfer, [world, savings])) ==
               "Afterwards Girokonto has 200.00 EUR more, and Tagesgeld has 200.00 EUR less." <>
                 @recomputed["en"]

      stated_balance!(world.cash, "900", ~D[2026-09-20])
      stated_balance!(savings.cash, "900", ~D[2026-09-25])

      assert consequence(dialog(transfer, [world, savings])) ==
               "Afterwards Girokonto has 200.00 EUR more until 2026-09-19, and Tagesgeld has " <>
                 "200.00 EUR less until 2026-09-24. From the balance set on 2026-09-20 on, the " <>
                 "balance of Girokonto stays unchanged. From the balance set on 2026-09-25 on, " <>
                 "the balance of Tagesgeld stays unchanged." <> @recomputed["en"]
    end

    # User story (#912):
    # As the operator deleting a booking,
    # I want the dialog's box to repeat the history's row: the kind, the
    # security, the account the sentence below names, the amount and the
    # size,
    # so that I see which booking goes before I confirm.
    #
    # Acceptance criteria:
    # - A booking that moves shares names its depot, one that moves only cash
    #   its cash account, also when an import recorded its depot; a transfer
    #   names both sides, the sender first.
    # - Each stored name is isolated on its own, so a direction control in it
    #   never reorders the name after it.
    test "the box names the booking and the account it moved",
         %{world: world, savings: savings} do
      fund = create_security!(name: "Global Aktien ETF")
      reordering = "Kestrel" <> <<0x202E::utf8>>

      turned =
        overwrite!(create_security!(name: "Kestrel", ticker: "KRS"), name: reordering)

      for {booking, kind, names, figure, size} <- [
            {buy!(world, fund, quantity: "40", price: "62.50", fees: "4.90"), "Buy",
             "<bdi>Global Aktien ETF</bdi> · <bdi>Depot 1</bdi>", "-2,504.90 EUR",
             "40 × 62.50 EUR"},
            {delivery!(world, "inbound_delivery", fund, "1", ~D[2026-01-02]), "Inbound delivery",
             "<bdi>Global Aktien ETF</bdi> · <bdi>Depot 1</bdi>", "—", "1 unit"},
            {book!(world, "dividend", %{
               security_id: fund.id,
               cash_account_id: world.cash.id,
               securities_account_id: world.depot.id,
               gross_amount: "48.75",
               date: ~D[2026-01-02]
             }), "Dividend", "<bdi>Global Aktien ETF</bdi> · <bdi>Girokonto</bdi>", "+48.75 EUR",
             nil},
            {deposit!(world, "400", ~D[2026-01-02]), "Deposit", "<bdi>Girokonto</bdi>",
             "+400.00 EUR", nil},
            {cash_transfer!(world, world.cash, savings.cash, "200", ~D[2026-01-02]),
             "Cash transfer", "<bdi>Girokonto</bdi> → <bdi>Tagesgeld</bdi>", "-200.00 EUR", nil},
            {security_transfer!(world, world.depot, savings.depot, fund, "3", ~D[2026-01-02]),
             "Security transfer",
             "<bdi>Global Aktien ETF</bdi> · <bdi>Depot 1</bdi> → <bdi>Depot 2</bdi>", "—",
             "3 units"},
            {buy!(world, turned, quantity: "1", price: "10"), "Buy",
             "<bdi>#{reordering}</bdi> · <bdi>Depot 1</bdi>", "-10.00 EUR", "1 × 10.00 EUR"}
          ] do
        dialog = dialog(booking, [world, savings])
        assert text(dialog, "#booking-delete-subject .phone-row__name") == "2026-01-02 · #{kind}"
        # One span holds the line, so a long name wraps inside the box.
        assert dialog =~ ~s(<span class="phone-row__ids"><span>#{names}</span></span>), kind
        assert text(dialog, "#booking-delete-subject .phone-row__figure") == figure, kind

        assert texts(dialog, "#booking-delete-subject .phone-row__figure2") == List.wrap(size),
               kind
      end
    end

    # User story (#912, #1090):
    # As the operator deleting a booking an import brought in,
    # I want the confirmation to say that a re-import of the same file books
    # it again, and what the journal keeps,
    # so that I am not surprised when it comes back.
    #
    # Acceptance criteria:
    # - Only a booking with an import hash carries the note, in the
    #   operator's words, never "content hash".
    test "only an imported booking says that a re-import books it again", %{world: world} do
      booked = deposit!(world, "400", ~D[2026-09-14])

      {:ok, imported} =
        Ledger.create_transaction(
          Actor.owner_ui(),
          %{
            type: "deposit",
            portfolio_id: world.portfolio.id,
            cash_account_id: world.cash.id,
            gross_amount: "48.75",
            currency_code: "EUR",
            date: ~D[2026-09-26]
          },
          import_hash: String.duplicate("a1", 32)
        )

      for {booking, locale, notes} <- [
            {booked, "en", []},
            {imported, "en",
             [
               "Attention This booking came from an import. Once deleted, the import no longer " <>
                 "knows it: a re-import of the same file books it again."
             ]},
            {imported, "de",
             [
               "Achtung Diese Buchung stammt aus einem Import. Gelöscht, kennt der Import sie " <>
                 "nicht mehr: Ein erneuter Import derselben Datei bucht sie wieder."
             ]}
          ] do
        assert texts(dialog(booking, [world], locale), ".data-note") == notes
      end

      assert text(dialog(booked, [world]), role("journal")) ==
               "The audit journal records the deletion with every value; the booking cannot be restored."

      assert text(dialog(booked, [world], "de"), role("journal")) ==
               "Das Audit-Journal hält die Löschung mit allen Werten fest; wiederherstellen lässt sich die Buchung nicht."
    end
  end

  # User story (#912, #1090):
  # As the operator who booked a split with the wrong ratio,
  # I want the dialog to name the portfolios whose rows go with it, and to
  # count no rows where there is one,
  # so that I read what is deleted in my words, not the ledger's.
  #
  # Acceptance criteria:
  # - The box, the portfolios, the journal's sentence, the button and the
  #   result each count the split's rows, from two on; German has a genitive
  #   of its own for one, for two and for more.
  test "a split's dialog counts the portfolios it is booked in" do
    first = base_world(name: "Hauptportfolio")
    second = base_world(name: "Sparplan-Portfolio")
    third = base_world(name: "Depot-Portfolio")

    for {worlds, rows, booked, journal, confirm, result} <- [
          {[first], [], "The split is booked only in Hauptportfolio.",
           {"The audit journal records the deletion of the split.",
            "Das Audit-Journal hält die Löschung des Splits fest."}, "Delete split",
           "Split deleted: Kestrel Robotik SE · 2:1 · 2026-09-15."},
          {[first, second], ["2 rows"],
           "The split is booked in 2 portfolios, Hauptportfolio and Sparplan-Portfolio; " <>
             "both rows are deleted in one step.",
           {"The audit journal records the deletion of both rows.",
            "Das Audit-Journal hält die Löschung beider Zeilen fest."}, "Delete split (2 rows)",
           "Split deleted: Kestrel Robotik SE · 2:1 · 2026-09-15, 2 rows."},
          {[first, second, third], ["3 rows"],
           "The split is booked in 3 portfolios, Hauptportfolio, Sparplan-Portfolio and " <>
             "Depot-Portfolio; all 3 rows are deleted in one step.",
           {"The audit journal records the deletion of all 3 rows.",
            "Das Audit-Journal hält die Löschung aller 3 Zeilen fest."}, "Delete split (3 rows)",
           "Split deleted: Kestrel Robotik SE · 2:1 · 2026-09-15, 3 rows."}
        ] do
      security = create_security!(name: "Kestrel Robotik SE")
      for world <- worlds, do: buy!(world, security, quantity: "10", date: ~D[2026-09-01])
      [row | _] = split!(security, ~D[2026-09-15], {2, 1})
      dialog = dialog(row, worlds)

      assert text(dialog, "#booking-delete-dialog-title") == "Delete split"
      assert text(dialog, "#booking-delete-subject .phone-row__name") == "2026-09-15 · Split"
      assert text(dialog, "#booking-delete-subject .phone-row__figure") == "2:1"
      assert texts(dialog, "#booking-delete-subject .phone-row__figure2") == rows

      assert consequence(dialog) ==
               booked <>
                 " Afterwards the holdings of Kestrel Robotik SE count without the split from " <>
                 "2026-09-15 on, and the chart computes its price series without it; stored " <>
                 "quotes stay as they are."

      german = dialog(row, worlds, "de")
      assert {text(dialog, role("journal")), text(german, role("journal"))} == journal
      assert text(dialog, "#booking-delete-confirm") == confirm

      deleting = BookingDeleteDialog.prepare(row, %{})
      assert {:ok, message} = BookingDeleteDialog.delete(Actor.owner_ui(), deleting)
      assert text(Phoenix.HTML.safe_to_string(message)) == result
      assert Splits.booked_on(security.id, ~D[2026-09-15]) == []
    end
  end

  # Another writer deleting between the dialog's read and its write, which a
  # page cannot time: it runs at an exact query through
  # `Portfolixir.Interleave`, and its write commits to the sandbox the way
  # another connection's would.
  describe "a delete another writer overtakes" do
    setup do
      world = base_world(name: "Hauptportfolio", cash_name: "Girokonto", depot_name: "Depot 1")

      other =
        base_world(name: "Sparplan-Portfolio", cash_name: "Tagesgeld", depot_name: "Depot 2")

      security = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")
      buy = buy!(world, security, quantity: "10", price: "80", date: ~D[2026-09-01])
      buy!(other, security, quantity: "6", price: "80", date: ~D[2026-09-02])
      %{security: security, buy: buy}
    end

    # User story (U1, #912; H2-A, A6):
    # As the operator confirming a delete while the agent deletes the same
    # booking,
    # I want "That transaction no longer exists." even when the agent's
    # delete lands between the dialog's read and its write,
    # so that the race reads as the row being gone, never as a crash.
    #
    # Acceptance criteria:
    # - A booking deleted right after the dialog re-read it answers :gone;
    #   one journal entry, the agent's.
    test "a booking deleted between the dialog's read and its delete is gone", %{buy: buy} do
      deleting = BookingDeleteDialog.prepare(buy, %{})

      assert {:gone, {:ok, _}} =
               Interleave.run(
                 &row_read?/1,
                 fn -> Ledger.delete_transaction(agent(), buy) end,
                 fn -> BookingDeleteDialog.delete(Actor.owner_ui(), deleting) end
               )

      assert Ledger.get_transaction(buy.id) == nil
    end

    # User story (U1, #912; H2-A, A4; the closing act, R5):
    # As the operator confirming a split's delete while the agent deletes one
    # of its rows,
    # I want the split's other listed rows deleted all the same,
    # so that no portfolio keeps the event the dialog promised to remove.
    #
    # Acceptance criteria:
    # - The row the delete anchored on, deleted between the event's read and
    #   the lock: the delete reads the event again and removes the other row.
    # - A split whose every row is gone before the dialog is built gives no
    #   dialog (`prepare/2` answers nil).
    test "a split row deleted between the event's read and the lock is read again",
         %{security: security} do
      [row_a, row_b] = split!(security, ~D[2026-09-15], {2, 1})
      deleting = BookingDeleteDialog.prepare(row_b, %{})

      {result, {:ok, _}} =
        Interleave.run(
          &event_read?/1,
          fn -> Ledger.delete_transaction(agent(), row_a) end,
          fn -> BookingDeleteDialog.delete(Actor.owner_ui(), deleting) end
        )

      assert {:ok, message} = result
      assert Phoenix.HTML.safe_to_string(message) =~ "Split deleted:"
      assert Splits.booked_on(security.id, ~D[2026-09-15]) == []

      assert BookingDeleteDialog.prepare(row_b, %{}) == nil
    end

    # User story (U1, #912; H2-A, A4 and A6; the closing act, R5):
    # As the operator confirming a split's delete that the agent first
    # extended and then deleted whole,
    # I want "That transaction no longer exists.",
    # so that a dialog with nothing left to show never opens anew.
    #
    # Acceptance criteria:
    # - The event gained a row (nothing deleted), and every row is deleted
    #   before the dialog is rebuilt: the delete answers :gone.
    test "a split changed and then deleted whole meanwhile is gone",
         %{security: security} do
      [row_a, _row_b] = split!(security, ~D[2026-09-15], {2, 1})
      deleting = BookingDeleteDialog.prepare(row_a, %{})

      third = base_world(name: "Depot-Portfolio", cash_name: "Kasse", depot_name: "Depot 3")
      buy!(third, security, quantity: "5", price: "80", date: ~D[2026-09-03])
      [_row_c] = split!(security, ~D[2026-09-15], {2, 1})

      rollback? = fn
        %{query: query} when is_binary(query) -> query =~ ~r/rollback/i
        _metadata -> false
      end

      assert {:gone, {:ok, [_, _, _]}} =
               Interleave.run(
                 rollback?,
                 fn -> Splits.delete_split(agent(), row_a) end,
                 fn -> BookingDeleteDialog.delete(Actor.owner_ui(), deleting) end
               )

      assert Splits.booked_on(security.id, ~D[2026-09-15]) == []
    end
  end

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # The one read of a booking by its id, outside any lock.
  defp row_read?(%{source: "transactions", query: query}),
    do: query =~ ~s{WHERE (t0."id" = $1)} and not (query =~ "FOR")

  defp row_read?(_metadata), do: false

  # The read of a split event's rows by its identity, outside any lock.
  defp event_read?(%{source: "transactions", query: query}),
    do: query =~ ~s{t0."type" = 'split'} and not (query =~ "FOR")

  defp event_read?(_metadata), do: false

  # The dialog of a stored booking as a page with these accounts and the
  # whole history shows it.
  defp dialog(%{id: id}, worlds, locale \\ "en") do
    context = %{
      cash_accounts: Enum.map(worlds, & &1.cash),
      securities_accounts: Enum.map(worlds, & &1.depot),
      transactions: Ledger.list_transactions()
    }

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      deleting = id |> Ledger.get_transaction() |> BookingDeleteDialog.prepare(context)

      render_component(&BookingDeleteDialog.dialog/1,
        deleting: deleting,
        focus_fallback: "#transaction-history-heading"
      )
    end)
  end

  defp role(role), do: "[data-role='booking-delete-#{role}']"

  defp consequence(dialog), do: text(dialog, role("consequence"), sep: "")
end
