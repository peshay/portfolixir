defmodule PortfolixirWeb.ImportsPreviewAmountsLiveTest do
  # The preview's table "What the confirm books" and each cash account's line
  # "Balance moves by" (risk tier, import idempotency). The figures are the
  # dry run's; `Portfolixir.Imports.PreviewAmountsTest` pins that they equal
  # what the confirm books, and test/browser/import_preview_amounts_test.exs
  # measures how both are drawn. async: false, since the gate that holds a dry
  # run belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      deposit: 4,
      interest: 3,
      interest: 4,
      json: 1,
      parse!: 1
    ]

  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      confirm: 1,
      hold_refine!: 0,
      mapping_row: 2,
      release_refine!: 0,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, open: 2, settle: 1, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  @books "#import-books"

  defp rows(view), do: texts(view, "#{@books} tbody tr")
  defp moves(name), do: mapping_row("cash", name) <> " [data-role='mapping-cash']"

  # User story (the security triage of 2026-11-11, N-03 and D-3; board
  # ux-design-2026-12-04-sprint35/01 A):
  # As the operator about to confirm a file whose deposit was misread
  # („1.500.000,00“ where 1.500,00 was meant),
  # I want the preview to show, per kind and currency, the count, the sum and
  # the largest single amount the confirm books, and under each cash account
  # by how much its balance moves,
  # so that the misread figure stands out before anything is booked.
  #
  # Acceptance criteria:
  # - One row per kind, each amount signed as it moves the account, and under
  #   the table what it counts.
  # - The cash account's row names its balance's move, the depot's no amount.
  # - After the confirm the ledger's balance of the account is that amount.
  test "the table and the account's line state what the confirm books", %{conn: conn} do
    view = open(german(conn), "/imports")

    upload(
      view,
      "misread.csv",
      csv([
        "2025-01-02;Einlage;;;;1.500.000,00;;;1.500.000,00;Girokonto;;;",
        "2025-01-05;Einlage;;;;2.000,00;;;2.000,00;Girokonto;;;",
        "2025-01-14;Kauf;Nordwind Industrie AG;20;75,00;1.500,00;2,50;;1.502,50;Depot;Girokonto;;",
        "2025-02-14;Kauf;Nordwind Industrie AG;10;80,00;800,00;2,50;;802,50;Depot;Girokonto;;",
        "2025-03-01;Entnahme;;;;500,00;;;500,00;Girokonto;;;"
      ])
    )

    assert text(view, "#import-books-title") == "Was die Bestätigung bucht"
    assert texts(view, "#{@books} thead th") == ["Art", "Anzahl", "Summe", "Größter Betrag"]

    assert rows(view) == [
             "Kauf 2 -2.305,00 EUR -1.502,50 EUR",
             "Einlage 2 +1.502.000,00 EUR +1.500.000,00 EUR",
             "Entnahme 1 -500,00 EUR -500,00 EUR"
           ]

    assert text(view, "[data-role='import-books-basis']") ==
             "Nur die neuen Buchungen, unter der aktuellen Zuordnung. Bereits importierte, " <>
               "zurückgehaltene und interne Umbuchungen sind nicht dabei. Beträge so, " <>
               "wie sie das Konto bewegen."

    assert text(view, moves("Girokonto")) == "Saldo bewegt sich um +1.499.195,00 EUR"
    refute has_element?(view, mapping_row("depot", "Depot") <> " [data-role='mapping-cash']")

    confirm(view)
    [account] = Portfolios.list_cash_accounts()
    assert_decimal(Ledger.cash_balances()[account.id], "1499195.00")
  end

  # User story (N-03; the closing act of Sprint 35, findings D2 and A4):
  # As the operator whose file books one kind in two currencies, on screen or
  # with a screen reader,
  # I want one row per kind and currency, a kind's rows banded together and
  # its name read on every one, in a table that has a name,
  # so that no sum adds two currencies and no row loses its kind.
  #
  # Acceptance criteria:
  # - Each row's header is its kind; the second currency's shows nothing and
  #   says the kind to a screen reader.
  # - The rows of every second kind carry the band the walk measures.
  # - The table is labelled by its heading; each account names its currency.
  test "a kind in two currencies is two rows of one band, each read with its kind", %{conn: conn} do
    view = open(conn, "/imports")
    usd = %{"currency" => "USD"}

    upload(
      view,
      "currencies.json",
      json([
        deposit("Tagesgeld", "100.00", "2025-02-01"),
        interest("Tagesgeld", "12.40", "2025-02-10"),
        interest("US-Konto", "12.40", "2025-02-10", usd),
        interest("US-Konto", "8.00", "2025-03-10", usd)
      ])
    )

    assert rows(view) == [
             "Deposit 1 +100.00 EUR +100.00 EUR",
             "Interest 1 +12.40 EUR +12.40 EUR",
             "Interest 2 +20.40 USD +12.40 USD"
           ]

    assert texts(view, "#{@books} tbody th[scope='row']") == ["Deposit", "Interest", "Interest"]
    assert text(view, "#{@books} tbody tr:nth-child(3) th > .visually-hidden") == "Interest"

    assert for(row <- 1..3, do: classes(view, "#{@books} tbody tr:nth-child(#{row})")) == [
             [],
             ["import-books__band"],
             ["import-books__currency", "import-books__band"]
           ]

    assert attribute(view, @books, "aria-labelledby") == "import-books-title"
    assert text(view, moves("Tagesgeld")) == "Balance moves by +112.40 EUR"
    assert text(view, moves("US-Konto")) == "Balance moves by +20.40 USD"
  end

  # Three deposits: one before the balance stated on Test-Cash, one dated
  # tomorrow, one plain.
  defp upload_deposits!(conn) do
    portfolio = portfolio!("PP Import Target")
    stored = deposit("Test-Cash", "2000.00", "2025-01-02")
    apply!(parse!(json([stored])), portfolio)
    [test_cash] = Portfolios.list_cash_accounts()
    stated_balance!(test_cash, "1500.00", ~D[2025-06-01])
    tomorrow = Clock.today() |> Date.add(1) |> Date.to_iso8601()

    view = open(conn, "/imports")

    upload(
      view,
      "deposits.json",
      json([
        stored,
        deposit("Test-Cash", "100.00", "2025-02-01"),
        deposit("Tagesgeld", "250.00", tomorrow),
        deposit("Girokonto", "40.00", "2025-02-01")
      ])
    )

    view
  end

  # User story (the closing act of Sprint 35, findings on the account line;
  # ADR-0009; ADR-0004, amendment of 2026-12-03):
  # As the operator who holds the account line against the bank statement,
  # I want it to say how today's balance moves and, where the new bookings'
  # own cash differs, why,
  # so that the figure is the one the confirm leaves.
  #
  # Acceptance criteria:
  # - A stop only a screen reader hears ends the figure before the reason, and
  #   a no-break space keeps each amount of the reason beside its currency.
  # - The table still counts the deposits' own cash.
  test "the account's line says why its balance moves otherwise than its bookings", %{conn: conn} do
    view = upload_deposits!(german(conn))

    for {name, line, stops} <- [
          {"Test-Cash",
           "Saldo bewegt sich um 0,00 EUR. Die neuen Buchungen bewegen +100,00\u00A0EUR. " <>
             "Davon nimmt der gesetzte Saldo vom 01.06.2025 +100,00\u00A0EUR auf.", ["."]},
          {"Tagesgeld",
           "Saldo bewegt sich um 0,00 EUR. Die neuen Buchungen bewegen +250,00\u00A0EUR. " <>
             "Davon sind +250,00\u00A0EUR nach heute datiert und zählen erst ab ihrem Datum.",
           ["."]},
          {"Girokonto", "Saldo bewegt sich um +40,00 EUR", []}
        ] do
      assert {name, text(view, moves(name), sep: "")} == {name, line}
      assert {name, texts(view, moves(name) <> " .visually-hidden")} == {name, stops}
    end

    assert rows(view) == ["Einlage 3 +390,00 EUR +250,00 EUR"]
  end

  # User story (N-03; the privacy mode, I22):
  # As the operator who imports while sharing my screen with the privacy mode
  # on,
  # I want the amounts of the table, of the account lines and of their reasons
  # hidden, the counts and the dates left,
  # so that the preview shows what it books without printing my figures.
  test "the privacy mode hides every amount and keeps the counts", %{conn: conn} do
    view = conn |> put_preference_cookie("portfolixir_privacy", "on") |> upload_deposits!()

    assert rows(view) == ["Deposit 3 EUR EUR"]
    assert length(texts(view, "#{@books} td .pf-mask")) == 2
    refute view |> element(@books) |> render() =~ ~r/\d[.,]\d{2}/

    for {name, line, masks} <- [
          {"Test-Cash",
           "Balance moves by EUR. The new bookings move \u00A0EUR. " <>
             "Of that, the set balance of 2025-06-01 absorbs \u00A0EUR.", 3},
          {"Tagesgeld",
           "Balance moves by EUR. The new bookings move \u00A0EUR. " <>
             "Of that, \u00A0EUR is dated after today and counts only from its date.", 3},
          {"Girokonto", "Balance moves by EUR", 1}
        ] do
      markup = view |> element(moves(name)) |> render()
      assert {name, text(markup, sep: "")} == {name, line}
      assert {name, length(texts(markup, ".pf-mask"))} == {name, masks}
      refute String.replace(markup, "2025-06-01", "") =~ ~r/\d/, markup
    end
  end

  # User story (N-03):
  # As the operator who has just dropped a file,
  # I want the preview to state no amount until the dry run has judged the
  # rows, and none when it could not judge them all,
  # so that every figure I read is what the confirm books.
  #
  # Acceptance criteria:
  # - Before the dry run answers, a busy cue stands in the table's place.
  # - A dry run that stops (a USD deposit onto the EUR account the same file
  #   opens) leaves the reason there, in German and in English.
  # - No account's line names an amount in either state.
  test "no amount is stated before the dry run answers, nor when it stops", %{conn: conn} do
    file =
      json([
        deposit("Neu-Konto", "50.00", "2025-01-02"),
        deposit("Neu-Konto", "20.00", "2025-01-03", %{"currency" => "USD"})
      ])

    hold_refine!()
    view = open(german(conn), "/imports")
    choose_file(view, "stops.json", file)

    pending = "[data-role='import-books-pending'][aria-busy='true']"
    assert text(view, pending) == "Beträge werden gezählt · wird neu berechnet"
    refute has_element?(view, "#{@books}, [data-role='mapping-cash']")

    release_refine!()
    settle(view)

    english = open(conn, "/imports")
    upload(english, "stops.json", file)

    for {page, sentence} <- [
          {view,
           "Keine Beträge: Der Trockenlauf hat vor dem Ende der Datei angehalten (ein Konto ist " <>
             "noch zu entscheiden, oder eine andere Änderung läuft), daher kann die Vorschau " <>
             "nicht sagen, was die Bestätigung bucht."},
          {english,
           "No amounts: the dry run stopped before the end of the file (an account still to " <>
             "decide, or another change in progress), so the preview cannot say what the " <>
             "confirm books."}
        ] do
      assert text(page, "[data-role='import-books-stopped']") == sentence
      refute has_element?(page, "[data-role='import-books-pending']")
      refute has_element?(page, "#{@books}, [data-role='mapping-cash']")
    end
  end
end
