defmodule PortfolixirWeb.ImportsCorrectionConfirmLiveTest do
  # The confirm of the import page's section "Already imported, with a
  # different amount" (ADR-0053 §6, A10 to A12; risk tier, money): its dialog,
  # when it is offered, what it answers, and what is said when the import is
  # confirmed without it. What the section lists is
  # `PortfolixirWeb.ImportsCorrectionLiveTest`; what the confirm writes
  # `Portfolixir.Imports.CashCorrectionTest`. async: false, since a case puts a
  # trigger on the bookings' table and the gate that holds a dry run belongs to
  # the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import Portfolixir.PPExport, only: [apply!: 2, parse!: 1, parse!: 2]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.ImportCorrection,
    only: [
      balance: 1,
      booked: 2,
      booked: 3,
      correct: 1,
      drifted: 1,
      drop!: 3,
      edit!: 3,
      figures: 2,
      gross_csv: 0,
      import_earlier!: 2,
      open_dialog: 1,
      refund_csv: 0,
      said: 2,
      sales: 1,
      state: 2,
      subject: 1
    ]

  import PortfolixirWeb.ImportsPage,
    only: [choose_file: 3, confirm: 1, hold_refine!: 0, release_refine!: 0]

  import PortfolixirWeb.PageHelpers, only: [open: 2, settle: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @section "#import-correction"
  @lines "#import-correction-table tbody tr"
  @total ".import-correction__total"
  @open "#import-correction-open"
  @dialog "#import-correction-dialog"
  @consequence "[data-role='import-correction-consequence']"
  @result "#import-correction-result [role='status']"
  @refusal "#import-correction-result [role='alert']"
  @pending "[data-role='import-correction-pending']"
  @recalculated "Balances, valuation, return and income are recalculated."

  @june {"2026-06-15", "15:30"}
  @august {"2026-08-17", "15:30"}

  setup do
    %{portfolio: portfolio!("Correction target")}
  end

  defp corrections, do: Journal.list_entries(resource_type: "transaction", operation: :update)

  describe "the dialog and its confirm" do
    # User story (ADR-0053 §6; board ux-design-2026-10-04/09 A, the anatomy of
    # the booking's delete dialog):
    # As the operator who wants the listed bookings corrected,
    # I want a confirm that says what changes, how the old amounts are kept
    # and that a re-import books nothing,
    # so that I can correct them knowing nothing is lost.
    #
    # Acceptance criteria:
    # - Cancel takes the focus, the confirm is primary, not danger, and names
    #   the act.
    # - Cancel closes the dialog and writes nothing.
    test "says what changes and keeps the old amounts in the journal", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(gross_csv(), portfolio)

      for {conn, title, subject, sentences, act} <- [
            {conn, "Correct booked amounts",
             "4 bookings Rows 3, 4, 5, 6 · Girokonto, Tagesgeld −20.61 EUR Difference",
             [
               {@consequence,
                "Afterwards Girokonto has 19.41 EUR less and Tagesgeld has 1.20 EUR less. " <>
                  @recalculated},
               {"[data-role='import-correction-journal']",
                "Each change is kept in the journal with the previous amount; the import " <>
                  "hashes stay as they are, so importing the same file again books nothing."}
             ], "Correct 4 bookings"},
            {german(conn), "Gebuchte Beträge korrigieren",
             "4 Buchungen Zeilen 3, 4, 5, 6 · Girokonto, Tagesgeld −20,61 EUR Differenz",
             [
               {@consequence,
                "Danach hat Girokonto 19,41 EUR weniger und Tagesgeld 1,20 EUR weniger. " <>
                  "Kontostände, Bewertung, Rendite und Erträge werden neu berechnet."},
               {"[data-role='import-correction-journal']",
                "Jede Änderung wird mit dem bisherigen Betrag im Journal festgehalten; die " <>
                  "Import-Hashes bleiben, wie sie sind, also bucht ein erneuter Import " <>
                  "derselben Datei nichts."}
             ], "4 Buchungen korrigieren"}
          ] do
        view = drop!(conn, "export.csv", gross_csv())
        refute has_element?(view, @dialog)
        open_dialog(view)

        assert text(view, "dialog#{@dialog}.modal.import-correction-dialog h2") == title
        assert subject(view) == subject

        for {selector, words} <- sentences,
            do: assert(said(view, "#{@dialog} #{selector}") == words)

        assert text(view, "#import-correction-confirm.button-primary") == act
        refute has_element?(view, "#{@dialog} .button-danger")

        view |> element("#{@dialog} .button-ghost[autofocus]") |> render_click()
        refute has_element?(view, @dialog)
        assert has_element?(view, @section)
      end

      assert {balance("Girokonto"), balance("Tagesgeld")} == {"10326.04", "5.75"}
      assert corrections() == []
    end

    # User story (ADR-0053 §6, K7; Sprint 40 P3, #1603, the registry row of
    # `imports_live.ex correction_totals/1`):
    # As the operator who confirms the correction,
    # I want each account's balance, as my agent reads it, to change by what
    # the section said, and one line to say so where the finding stood,
    # so that the page's sum and the balances cannot drift apart, while
    # "Confirm import" still writes nothing.
    #
    # Acceptance criteria:
    # - GET /api/v1/cash_accounts, after less before, is the section's total
    #   per account.
    # - Each change is journaled as the import correction's.
    # - Importing the file afterwards books nothing and names nothing
    #   uncorrected; dropping it again lists nothing.
    test "the total per account is each account's balance change across the confirm", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(gross_csv(), portfolio)
      view = drop!(conn, "export.csv", gross_csv())
      [_together, per_account] = view |> said(@total) |> String.split(": ")

      balances = fn ->
        Map.new(api_data("/api/v1/cash_accounts"), &{&1["name"], Decimal.new(&1["balance"])})
      end

      before = balances.()
      open_dialog(view)
      correct(view)

      changes =
        for {name, now} <- Enum.sort(balances.()),
            do: "#{name} #{now |> Decimal.sub(before[name]) |> Format.decimal(2)} EUR"

      assert per_account == Enum.join(changes, ", ") <> "."
      assert changes == ["Girokonto −19.41 EUR", "Tagesgeld −1.20 EUR"]

      refute has_element?(view, "#{@dialog}, #{@section}")

      assert said(view, @result) =~
               "4 bookings corrected: Girokonto −19.41 EUR, Tagesgeld −1.20 EUR. " <>
                 "The journal keeps the previous amounts."

      assert Enum.map(corrections(), &{&1.actor_type, &1.actor_label}) ==
               List.duplicate({:owner_ui, "import correction"}, 4)

      confirm(view)
      assert text(view, ".import-done") =~ "Created transactions: 0 · Skipped duplicates: 5"
      refute has_element?(view, "[data-role='correction-not-applied']")
      refute conn |> drop!("export.csv", gross_csv()) |> has_element?(@section)
    end

    # User story (#1194; ADR-0053 A11, K22):
    # As the operator confirming the correction of a sale whose cash agrees
    # with the file and whose price does not,
    # I want the result to say that the price was corrected and the cash kept,
    # so that it never reads "One booking corrected" with nothing named.
    test "a confirm that changes only a price says so", %{conn: conn, portfolio: portfolio} do
      apply!(parse!(sales([@june])), portfolio)
      [sale] = booked(portfolio, "sell")

      for {conn, words} <- [
            {conn,
             "One booking corrected: the price, the cash kept. The journal keeps the previous price."},
            {german(conn),
             "Eine Buchung korrigiert: der Kurs, der Betrag bleibt. Das Journal hält den " <>
               "bisherigen Kurs."}
          ] do
        # As an import before A2 stored it; no edit is journaled.
        overwrite!(sale, price: Decimal.new("12.50"))
        view = drop!(conn, "history.json", sales([@june]))
        open_dialog(view)
        correct(view)

        assert said(view, @result) =~ words
        assert digits(Repo.get!(Transaction, sale.id).price) == "10"
      end
    end

    # User story (#1197; board ux-design-2026-10-09/07 ⑧):
    # As the operator correcting bookings on an account whose balance I set by
    # hand,
    # I want the dialog and the result to name the set balance that absorbs
    # the change, and how much of it,
    # so that I am not told the balance moves when it does not.
    #
    # Acceptance criteria:
    # - A balance set after the bookings absorbs all of it, one set between
    #   them the part before it, one set before them nothing, and is not
    #   named.
    test "a set balance that absorbs the change is named in the dialog and the result", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)
      [test_cash] = Portfolios.list_cash_accounts()

      prices =
        "On the sale of Arbolia Inc. on 2026-06-15, the price changes with it: 10.00 EUR. " <>
          "On the sale of Arbolia Inc. on 2026-08-17, the price changes with it: 10.00 EUR. "

      for {set_on, dialog, result, left} <- [
            {~D[2026-09-01],
             "On Test-Cash, the set balance of 2026-09-01 absorbs the 50.00 EUR: its balance " <>
               "stays as it is. ",
             "Test-Cash −50.00 EUR — the set balance of 2026-09-01 holds Test-Cash's balance. ",
             "0"},
            {~D[2026-07-01],
             "Afterwards Test-Cash has 25.00 EUR less. On Test-Cash, the set balance of " <>
               "2026-07-01 absorbs 25.00 EUR of the 50.00 EUR: its balance changes by " <>
               "−25.00 EUR. ",
             "Test-Cash −50.00 EUR — the set balance of 2026-07-01 holds 25.00 EUR of " <>
               "Test-Cash's change. ", "-25"},
            {~D[2026-04-01], "Afterwards Test-Cash has 50.00 EUR less. ",
             "Test-Cash −50.00 EUR. ", "-50"}
          ] do
        anchor = stated_balance!(test_cash, "1000.00", set_on)
        view = drop!(conn, "history.json", sales([@june, @august]))
        open_dialog(view)
        assert said(view, "#{@dialog} #{@consequence}") == dialog <> prices <> @recalculated

        before = balance("Test-Cash")
        correct(view)
        assert said(view, @result) =~ "2 bookings corrected: " <> result <> "The journal"
        moved = Decimal.sub(balance("Test-Cash"), before)
        assert {set_on, digits(moved)} == {set_on, left}

        # As the older reading stored them, for the next row.
        {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), anchor)

        for sale <- booked(portfolio, "sell"),
            do: overwrite!(sale, gross_amount: Decimal.new("120.00"), price: Decimal.new("12.50"))
      end
    end
  end

  describe "while the dry run compares by date and figures" do
    # User story (#1205; ADR-0053 A12 and its consequences):
    # As the operator dropping a drifted re-export of a large history,
    # I want the page to answer at once and the section to say that it is
    # still comparing, without a confirm, until the dry run answers,
    # so that the page never freezes on the upload and I never confirm a
    # list that is still growing.
    #
    # Acceptance criteria:
    # - What the import hash found is listed at once.
    test "the section lists what the hash found and offers no confirm", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)

      for {june, cue, at_once} <- [
            {drifted(@june), "comparing by date and figures", 0},
            {@june, "found by import hash · comparing by date and figures", 1}
          ] do
        hold_refine!()
        view = open(conn, "/imports")
        choose_file(view, "history.json", sales([june, drifted(@august)]))

        assert text(view, "#{@section} [aria-busy='true'] #{@pending}") == cue
        assert length(texts(view, @lines)) == at_once
        refute has_element?(view, "#{@open}, #{@total}")

        release_refine!()
        settle(view)

        refute has_element?(view, @pending)
        assert figures(view, 2) == ["4", "+120.00", "+95.00", "−25.00"]
        assert state(view, 2) =~ "Found by its date and figures"
        assert text(view, @open) == "Correct 2 bookings…"
      end
    end

    # User story (#1205; ADR-0053 A12 and its note of 2026-10-31):
    # As the operator whose page could not compare by date and figures (its
    # dry run stopped), who confirms the one booking the section lists,
    # I want the confirm to write that booking alone, and to name one it
    # finds that the list did not show,
    # so that a confirm never writes a booking its dialog did not offer.
    test "a stopped dry run's confirm writes only the line it listed", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june, @august]), portfolio)
      assert balance("Test-Cash") == "1090"

      hold_refine!()
      view = open(conn, "/imports")
      choose_file(view, "history.json", sales([@june, drifted(@august)]))
      assert_receive {:imports_refine_gate, held}, 5_000
      Application.delete_env(:portfolixir, :imports_refine_gate)

      capture_log(fn ->
        Process.exit(held, :kill)
        settle(view)
      end)

      refute has_element?(view, @pending)
      assert text(view, @open) == "Correct one booking…"
      open_dialog(view)
      correct(view)

      assert said(view, @result) =~
               "One booking corrected: Test-Cash −25.00 EUR. The journal keeps the previous " <>
                 "amount. One more booking with a different amount from the file was found " <>
                 "since the list was shown and is not corrected. Drop the same file again to " <>
                 "correct it."

      assert balance("Test-Cash") == "1065"
      [august] = booked(portfolio, "sell", ~D[2026-08-17])
      assert digits(august.gross_amount) == "120"
    end
  end

  describe "a confirm that writes nothing" do
    # User story (ADR-0053 §6, idempotent):
    # As the operator who confirms a correction another tab already made,
    # I want the result to say nothing was corrected,
    # so that a second confirm never claims a change.
    test "says so when the bookings were corrected meanwhile", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(refund_csv(), portfolio)
      view = drop!(conn, "refund.csv", refund_csv())
      open_dialog(view)

      assert {:ok, [_one]} =
               Imports.correct_cash(
                 Imports.correction_actor(),
                 parse!(refund_csv(), "refund.csv")
               )

      correct(view)

      assert said(view, @result) =~
               "No booking was corrected: each already agrees with this file."

      assert [_one] = corrections()
    end

    # User story (ADR-0053 §6):
    # As the operator whose correction the ledger refuses,
    # I want the result to name the row as the page names it, the reason,
    # and that nothing was corrected,
    # so that one refused booking never leaves the others half-corrected.
    #
    # Acceptance criteria:
    # - The refund's account holds another currency than the booking, a state
    #   no public write reaches: the ledger refuses the update.
    test "names the row the ledger refused, and the reason", %{conn: conn, portfolio: portfolio} do
      apply!(parse!(refund_csv(), "refund.csv"), portfolio)
      [refund] = booked(portfolio, "tax_refund")
      # The importer's own edit: a hand edit would be kept (A11).
      edit!(refund, "26.00", Actor.import_session())
      [test_cash] = Portfolios.list_cash_accounts()
      overwrite!(test_cash, currency_code: "USD")

      view = drop!(conn, "refund.csv", refund_csv())
      open_dialog(view)
      correct(view)

      assert said(view, @refusal) =~
               "Row 4 (Tax refund): the correction was refused: Exchange rate is required for " <>
                 "a cross-currency settlement. Nothing was corrected."

      assert digits(Repo.get!(Transaction, refund.id).gross_amount) == "26"
      assert [_the_edit] = corrections()
    end

    # User story (ADR-0053 §6):
    # As the operator whose correction fails for a reason no rule names,
    # I want the page to say it failed and that nothing was corrected,
    # so that I never read a half-done write as done.
    #
    # Acceptance criteria:
    # - The database raises on the write: the section is read again and still
    #   lists the booking.
    test "says so when the write fails unexpectedly", %{conn: conn, portfolio: portfolio} do
      import_earlier!(refund_csv(), portfolio)
      view = drop!(conn, "refund.csv", refund_csv())
      open_dialog(view)

      Repo.query!("""
      CREATE FUNCTION synthetic_failing_write() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        RAISE EXCEPTION 'synthetic failure';
      END
      $$
      """)

      Repo.query!("""
      CREATE TRIGGER synthetic_failing_write BEFORE UPDATE ON transactions
      FOR EACH ROW EXECUTE FUNCTION synthetic_failing_write()
      """)

      capture_log(fn -> correct(view) end)

      assert said(view, @refusal) =~ "The correction failed unexpectedly. Nothing was corrected."
      assert figures(view, 1) == ["4", "+120.00", "+95.00", "−25.00"]
    end
  end

  describe "the import confirmed without the correction" do
    # User story (ADR-0053 §6, K8):
    # As the operator who confirms the import and leaves the correction,
    # I want the result to say which bookings stayed uncorrected and how to
    # correct them,
    # so that nothing is dropped silently.
    test "names the bookings left uncorrected and the way to correct them", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(gross_csv(), portfolio)

      for {conn, sentence} <- [
            {conn,
             "4 bookings already imported with a different amount from the file are not " <>
               "corrected. Drop the same file again to correct them."},
            {german(conn),
             "4 bereits importierte Buchungen mit anderem Betrag als in der Datei sind nicht " <>
               "korrigiert. Dieselbe Datei erneut ablegen, um sie zu korrigieren."}
          ] do
        view = drop!(conn, "export.csv", gross_csv())
        confirm(view)
        assert text(view, "[data-role='correction-not-applied']") == sentence
        assert balance("Girokonto") == "10326.04"
      end
    end

    # User story (#1205; ADR-0053 A12):
    # As the operator who confirms the import while a row found by its date
    # and figures is left uncorrected,
    # I want the skip list to say that the row is already imported with a
    # different amount, and the amount stored,
    # so that two lines under "is not corrected" no list says it has the
    # same amount.
    #
    # Acceptance criteria:
    # - The refund stored beside the sale keeps the group of the same figures
    #   to itself.
    test "lists a row found by its figures as differing, with the amount stored", %{
      conn: conn,
      portfolio: portfolio
    } do
      import_earlier!(sales([@june]), portfolio)

      for {conn, head, line, economics} <- [
            {conn, "1 · already imported, with a different amount — not corrected by this import",
             "Entry 3: Sell 2026-06-15 · Arbolia Inc. · 95.00 EUR · Test-Cash — 120.00 EUR stored",
             "Entry 3 (Tax refund): "},
            {german(conn),
             "1 · bereits importiert, mit anderem Betrag — von diesem Import nicht korrigiert",
             "Eintrag 3: Verkauf 15.06.2026 · Arbolia Inc. · 95,00 EUR · Test-Cash — 120,00 EUR " <>
               "gespeichert", "Eintrag 3 (Steuererstattung): "}
          ] do
        view = drop!(conn, "history.json", sales([drifted(@june)]))
        confirm(view)

        assert has_element?(view, "[data-role='correction-not-applied']")
        differs = "[data-role='duplicate-group'][data-layer='differs'][open]"
        assert said(view, differs <> " summary") == head
        assert texts(view, differs <> " li") == [line]

        assert [refund] =
                 texts(view, "[data-role='duplicate-group'][data-layer='economics'] li")

        assert String.starts_with?(refund, economics)
      end
    end
  end
end
