defmodule PortfolixirWeb.ImportsPreviewAmountsLiveTest do
  # Sprint 35 P3 (the security triage of 2026-11-11, N-03's second half and
  # its D-3; #1491, #1534; board `ux-design-2026-12-04-sprint35/01`, variant
  # A; risk tier, import idempotency): the import preview shows what the
  # confirm books. „Anzahl nach Art“ became the table „Was die Bestätigung
  # bucht“ — per kind and currency the count, the sum and the largest single
  # amount — and each cash account's mapping row says by how much its
  # balance moves. The figures are the dry run's; the context pins their
  # equality with the ledger in `Portfolixir.Imports.PreviewAmountsTest`.
  # Every name, amount and identifier is synthetic.
  use PortfolixirWeb.ConnCase

  import Ecto.Query
  import Phoenix.LiveViewTest
  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

  # The board's example: a deposit „1.500.000,00“ where 1.500,00 was meant.
  @misread @header <>
             """
             2025-01-02 00:00:00;Einlage;;;;1.500.000,00;;;1.500.000,00;Girokonto Beispielbank;;;
             2025-01-05 00:00:00;Einlage;;;;2.000,00;;;2.000,00;Girokonto Beispielbank;;;
             2025-01-14 10:00:00;Kauf;Nordwind Industrie AG;20;75,00;1.500,00;2,50;;1.502,50;Depot Beispiel;Girokonto Beispielbank;;
             2025-02-14 10:00:00;Kauf;Nordwind Industrie AG;10;80,00;800,00;2,50;;802,50;Depot Beispiel;Girokonto Beispielbank;;
             2025-03-01 00:00:00;Entnahme;;;;500,00;;;500,00;Girokonto Beispielbank;;;
             """

  # User story (N-03, D-3 of the security triage of 2026-11-11; board 01 A):
  # As the operator about to confirm a file whose deposit was misread
  # („1.500.000,00“ where 1.500,00 was meant),
  # I want the preview to show, per kind and currency, the count, the sum
  # and the largest single amount the confirm books, and under each cash
  # account by how much its balance moves,
  # so that the misread figure stands out before anything is booked.
  #
  # Acceptance criteria:
  # - The chips „Anzahl nach Art“ are gone; the table „Was die Bestätigung
  #   bucht“ reads, in German: Kauf 2 −2.305,00 EUR −1.502,50 EUR; Einlage 2
  #   +1.502.000,00 EUR +1.500.000,00 EUR; Entnahme 1 −500,00 EUR
  #   −500,00 EUR, with the columns Art, Anzahl, Summe, Größter Betrag.
  # - Under the table the basis: only the new bookings, under the mapping.
  # - The cash account's mapping row reads „Saldo bewegt sich um
  #   +1.499.195,00 EUR“; the depot's row names no amount.
  # - After the confirm the ledger's balance of the account is that amount.
  test "the preview's table and account line state what the confirm books", %{conn: conn} do
    {:ok, view, _html} = live(german(conn), "/imports")
    upload(view, "misread.csv", @misread, "text/csv")

    refute has_element?(view, ".kind-chips")
    assert text(view, "#import-books-title") == "Was die Bestätigung bucht"
    assert head(view) == ["Art", "Anzahl", "Summe", "Größter Betrag"]

    assert rows(view) == [
             ["Kauf", "2", "-2.305,00 EUR", "-1.502,50 EUR"],
             ["Einlage", "2", "+1.502.000,00 EUR", "+1.500.000,00 EUR"],
             ["Entnahme", "1", "-500,00 EUR", "-500,00 EUR"]
           ]

    assert text(view, "[data-role='import-books-basis']") ==
             "Nur die neuen Buchungen, unter der aktuellen Zuordnung. Bereits importierte, " <>
               "zurückgehaltene und interne Umbuchungen sind nicht dabei. Beträge so, " <>
               "wie sie das Konto bewegen."

    assert text(view, row("cash", "Girokonto Beispielbank") <> " [data-role='mapping-cash']") ==
             "Saldo bewegt sich um +1.499.195,00 EUR"

    refute has_element?(view, row("depot", "Depot Beispiel") <> " [data-role='mapping-cash']")

    view |> element("form#pp-import-apply") |> render_submit()
    render_async(view, 2_000)

    account = Repo.one!(from(c in CashAccount, where: c.name == "Girokonto Beispielbank"))
    assert Ledger.cash_balances()[account.id] |> Decimal.equal?(Decimal.new("1499195.00"))
  end

  # User story (N-03; board 01 A, the accessibility pass of plan D-5):
  # As the operator whose file books one kind in two currencies, reading the
  # preview with a screen reader,
  # I want one row per kind and currency, the kind written once on screen
  # but read on every row,
  # so that no sum adds two currencies and no row loses its kind.
  #
  # Acceptance criteria:
  # - Zinsen books +12,40 EUR on one row and +20,40 USD (largest +12,40
  #   USD) on the next; the USD row's kind cell shows nothing and carries
  #   „Zinsen“ for a screen reader, as the row's header (`th scope="row"`).
  # - Each account says its own currency: „Saldo bewegt sich um +12,40
  #   EUR“ and „… +20,40 USD“.
  test "a kind in two currencies is two rows, the second naming its kind to a screen reader",
       %{conn: conn} do
    {:ok, view, _html} = live(german(conn), "/imports")

    upload(
      view,
      "currencies.json",
      json([
        interest("Tagesgeld", "EUR", "12.40", "2025-02-10"),
        interest("US-Konto", "USD", "12.40", "2025-02-10"),
        interest("US-Konto", "USD", "8.00", "2025-03-10")
      ]),
      "application/json"
    )

    assert rows(view) == [
             ["Zinsen", "1", "+12,40 EUR", "+12,40 EUR"],
             ["Zinsen", "2", "+20,40 USD", "+12,40 USD"]
           ]

    [first, repeat] =
      view |> render() |> Floki.parse_document!() |> Floki.find("#import-books tbody tr")

    assert Floki.attribute(Floki.find(first, "th"), "scope") == ["row"]
    assert Floki.attribute(Floki.find(repeat, "th"), "scope") == ["row"]
    assert Floki.attribute(repeat, "class") == ["import-books__currency"]
    assert repeat |> Floki.find("th .visually-hidden") |> Floki.text() == "Zinsen"

    assert text(view, row("cash", "Tagesgeld") <> " [data-role='mapping-cash']") ==
             "Saldo bewegt sich um +12,40 EUR"

    assert text(view, row("cash", "US-Konto") <> " [data-role='mapping-cash']") ==
             "Saldo bewegt sich um +20,40 USD"
  end

  # User story (the closing act of Sprint 35, design and accessibility lens,
  # findings D2 and A4):
  # As the operator reading the table „Was die Bestätigung bucht“, and as
  # one who reads it with a screen reader,
  # I want a kind's currency rows banded together, and the table named,
  # so that two currencies of one kind read as one kind and table
  # navigation says which table it is in.
  #
  # Acceptance criteria:
  # - Every row of the second kind carries `import-books__band`, its
  #   currency-repeat row too; the first kind's rows carry none. The
  #   table's plain zebra stripe is off, the band draws instead.
  # - The `<table>` is labelled by the heading `#import-books-title`.
  test "a kind's currency rows share one band, and the table is named by its heading",
       %{conn: conn} do
    {:ok, view, _html} = live(german(conn), "/imports")

    upload(
      view,
      "bands.json",
      json([
        deposit("Tagesgeld", "100.00", "2025-02-01"),
        interest("Tagesgeld", "EUR", "12.40", "2025-02-10"),
        interest("US-Konto", "USD", "8.00", "2025-03-10")
      ]),
      "application/json"
    )

    doc = view |> render() |> Floki.parse_document!()

    classes =
      doc
      |> Floki.find("#import-books tbody tr")
      |> Enum.map(&(&1 |> Floki.attribute("class") |> Enum.join()))

    assert classes == ["", "import-books__band", "import-books__currency import-books__band"]

    assert doc |> Floki.find("table#import-books") |> Floki.attribute("aria-labelledby") ==
             ["import-books-title"]

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\.import-books \.data-table tbody tr:nth-child\(even\):not\(:hover\) > \* \{\s*background: var\(--color-bg-elevated\);/

    assert css =~
             ~r/\.import-books \.data-table tbody tr\.import-books__band:not\(:hover\) > \* \{\s*background:/
  end

  # User story (the closing act of Sprint 35, accessibility lens, A5):
  # As the operator who hears the account line read aloud,
  # I want the figure to end its sentence before the „why“ sentence starts,
  # so that a screen reader does not run the figure into the next sentence.
  #
  # Acceptance criteria:
  # - The line's text reads „Saldo bewegt sich um 0,00 EUR. Die neuen
  #   Buchungen …“, the stop visually hidden.
  # - Each amount of the why sentence keeps its figure and its currency on
  #   one line: they are joined by a no-break space (the UAT persona's
  #   finding 4, „+1.502.000,00“ | „EUR auf.“ at 1200 px).
  test "the account line's figure ends its sentence before the why sentence", %{conn: conn} do
    test_cash = stored_test_cash!()

    {:ok, _anchor} =
      Ledger.set_cash_balance(Actor.owner_ui(), test_cash, %{
        date: ~D[2025-06-01],
        amount: Decimal.new("1500.00")
      })

    file =
      json([
        deposit("Test-Cash", "2000.00", "2025-01-02"),
        deposit("Test-Cash", "100.00", "2025-02-01")
      ])

    {:ok, view, _html} = live(german(conn), "/imports")
    upload(view, "older.json", file, "application/json")

    line = row("cash", "Test-Cash") <> " [data-role='mapping-cash']"

    assert text(view, line) =~ ~r/^Saldo bewegt sich um 0,00 EUR\. Die neuen Buchungen bewegen/

    why_text =
      view
      |> element(line <> " [data-role='mapping-cash-why']")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()

    assert why_text =~ "+100,00\u00A0EUR. Davon"
    assert why_text =~ "+100,00\u00A0EUR auf."

    assert view
           |> element(line <> " .visually-hidden")
           |> render()
           |> Floki.parse_fragment!()
           |> Floki.text() == ". "
  end

  # User story (N-03; the privacy mode, Sprint 26 I22): As the operator who
  # imports while sharing my screen with the privacy mode on,
  # I want the table's and the account line's amounts hidden as every
  # figure is, the counts left,
  # so that the preview shows what it books without printing my figures.
  #
  # Acceptance criteria:
  # - Every sum and largest amount and the account line's amount is the bar;
  #   no digit of an amount is in the table's or the line's markup.
  # - The kinds and the counts stay.
  test "the privacy mode hides the amounts and keeps the counts", %{conn: conn} do
    {:ok, view, _html} = live(masked(conn), "/imports")
    upload(view, "misread.csv", @misread, "text/csv")

    assert rows(view) == [
             ["Kauf", "2", "EUR", "EUR"],
             ["Einlage", "2", "EUR", "EUR"],
             ["Entnahme", "1", "EUR", "EUR"]
           ]

    table = view |> element("#import-books") |> render()
    assert length(Regex.scan(~r/class="?pf-mask/, table)) == 6
    refute table =~ ~r/\d[.,]\d{2}/

    line =
      view
      |> element(row("cash", "Girokonto Beispielbank") <> " [data-role='mapping-cash']")
      |> render()

    assert line =~ "pf-mask"
    refute line =~ ~r/\d/
  end

  # User story (N-03; board 01 A, „die Beträge dimmen wie die Anzahlen“):
  # As the operator who changes a mapping in the preview,
  # I want the table and the account line to dim while the dry run counts
  # again, and to show the new amounts when it answers,
  # so that I never read the amounts made before my choice as the ones the
  # confirm books.
  #
  # Acceptance criteria:
  # - While the recount runs, the table and every account line are
  #   `aria-busy` and their figures dim (`.stale-value`).
  # - Mapped onto the stored Test-Cash, the file's deposit already booked
  #   there counts nowhere: the table answers with the one new booking,
  #   and nothing is busy any more.
  test "the amounts dim with the recount and follow the operator's choice", %{conn: conn} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    stored = [deposit("Test-Cash", "2000.00", "2025-01-02")]
    {:ok, preview} = Imports.parse_portfolio_performance(json(stored), filename: "stored.json")
    {:ok, _result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    test_cash = Repo.one!(from(c in CashAccount, where: c.name == "Test-Cash"))

    {:ok, view, _html} = live(german(conn), "/imports")

    upload(
      view,
      "renamed.json",
      json([
        deposit("Girokonto Neu", "2000.00", "2025-01-02"),
        deposit("Girokonto Neu", "150.00", "2025-02-02")
      ]),
      "application/json"
    )

    assert rows(view) == [["Einlage", "2", "+2.150,00 EUR", "+2.000,00 EUR"]]

    hold_refine!()

    view
    |> element("form#pp-import-apply")
    |> render_change(%{
      "cash" => %{Mapping.row_key("cash", "Girokonto Neu") => "existing:#{test_cash.id}"}
    })

    assert has_element?(view, "[data-role='import-books'][aria-busy='true'] .stale-value")

    assert has_element?(
             view,
             row("cash", "Girokonto Neu") <>
               " [data-role='mapping-cash'][aria-busy='true'] .stale-value"
           )

    release_refine!()
    render_async(view)

    refute has_element?(view, "[data-role='import-books'][aria-busy]")
    refute has_element?(view, "[data-role='mapping-cash'][aria-busy]")
    assert rows(view) == [["Einlage", "1", "+150,00 EUR", "+150,00 EUR"]]

    assert text(view, row("cash", "Girokonto Neu") <> " [data-role='mapping-cash']") ==
             "Saldo bewegt sich um +150,00 EUR"
  end

  # User story (the closing act of Sprint 35, finding on P3's account line;
  # board 01's purpose): As the operator who stated Test-Cash's balance on
  # 01.06.2025 (ADR-0009) and now imports a file with an older deposit,
  # I want the account line to say how today's balance of the account moves
  # and, where the new bookings' own cash differs, one sentence saying why,
  # so that the figure I hold against the bank statement is the one the
  # confirm leaves.
  #
  # Acceptance criteria:
  # - The line's figure reads „0,00 EUR“: the set balance absorbs the
  #   deposit, so the balance read does not move.
  # - Under it: „Die neuen Buchungen bewegen +100,00 EUR. Davon nimmt der
  #   gesetzte Saldo vom 01.06.2025 +100,00 EUR auf.“
  # - The kinds table still reads the deposit's own +100,00 EUR.
  # - In the privacy mode the sentence's amounts are the bar, its date stays.
  test "a set balance that absorbs the new bookings is named under the account line",
       %{conn: conn} do
    test_cash = stored_test_cash!()

    {:ok, _anchor} =
      Ledger.set_cash_balance(Actor.owner_ui(), test_cash, %{
        date: ~D[2025-06-01],
        amount: Decimal.new("1500.00")
      })

    file =
      json([
        deposit("Test-Cash", "2000.00", "2025-01-02"),
        deposit("Test-Cash", "100.00", "2025-02-01")
      ])

    {:ok, view, _html} = live(german(conn), "/imports")
    upload(view, "older.json", file, "application/json")

    assert rows(view) == [["Einlage", "1", "+100,00 EUR", "+100,00 EUR"]]

    line = row("cash", "Test-Cash") <> " [data-role='mapping-cash']"
    assert text(view, line <> " b") == "0,00 EUR"

    assert text(view, line <> " [data-role='mapping-cash-why']") ==
             "Die neuen Buchungen bewegen +100,00 EUR. " <>
               "Davon nimmt der gesetzte Saldo vom 01.06.2025 +100,00 EUR auf."

    {:ok, masked_view, _html} = live(masked(conn), "/imports")
    upload(masked_view, "older.json", file, "application/json")

    why =
      masked_view
      |> element(line <> " [data-role='mapping-cash-why']")
      |> render()

    assert why =~ "pf-mask"
    assert why =~ "01.06.2025"
    refute why =~ "100,00"
  end

  # User story (the closing act of Sprint 35, finding on P3's account line):
  # As the operator whose file holds a deposit dated tomorrow,
  # I want the account line to say that today's balance does not move yet,
  # and why,
  # so that the line agrees with the balance the ledger reads today
  # (ADR-0004, amendment of 2026-12-03).
  #
  # Acceptance criteria:
  # - The line's figure reads „0,00 EUR“.
  # - Under it: „Die neuen Buchungen bewegen +250,00 EUR. Davon sind
  #   +250,00 EUR nach heute datiert und zählen erst ab ihrem Datum.“
  # - An account whose bookings and balance agree has no such sentence.
  test "a booking dated after today is named under the account line", %{conn: conn} do
    _test_cash = stored_test_cash!()
    tomorrow = Date.to_iso8601(Date.add(Portfolixir.Clock.today(), 1))

    {:ok, view, _html} = live(german(conn), "/imports")

    upload(
      view,
      "ahead.json",
      json([
        deposit("Test-Cash", "2000.00", "2025-01-02"),
        deposit("Test-Cash", "250.00", tomorrow),
        deposit("Tagesgeld", "40.00", "2025-02-01")
      ]),
      "application/json"
    )

    line = row("cash", "Test-Cash") <> " [data-role='mapping-cash']"
    assert text(view, line <> " b") == "0,00 EUR"

    assert text(view, line <> " [data-role='mapping-cash-why']") ==
             "Die neuen Buchungen bewegen +250,00 EUR. " <>
               "Davon sind +250,00 EUR nach heute datiert und zählen erst ab ihrem Datum."

    assert text(view, row("cash", "Tagesgeld") <> " [data-role='mapping-cash']") ==
             "Saldo bewegt sich um +40,00 EUR"

    refute has_element?(view, row("cash", "Tagesgeld") <> " [data-role='mapping-cash-why']")
  end

  # User story (N-03; board 01 A): As the operator who has just dropped a
  # file, I want the preview to state no amount until the dry run has
  # judged the rows, so that every figure I read is what the confirm books.
  #
  # Acceptance criteria:
  # - Before the dry run answers, the table's place holds only the cue
  #   „Beträge werden gezählt · wird neu berechnet“, `aria-busy`, and no
  #   account line names an amount.
  # - Once it answers, the table stands and nothing is busy.
  test "before the dry run answers, no amount is stated", %{conn: conn} do
    hold_refine!()
    {:ok, view, _html} = live(german(conn), "/imports")

    view
    |> file_input("#pp-import-form", :pp_file, [
      %{
        name: "misread.csv",
        content: @misread,
        type: "text/csv",
        last_modified: 1_700_000_000_000
      }
    ])
    |> render_upload("misread.csv")

    assert text(view, "[data-role='import-books-pending'][aria-busy='true']") ==
             "Beträge werden gezählt · wird neu berechnet"

    refute has_element?(view, "#import-books")
    refute has_element?(view, "[data-role='mapping-cash']")

    release_refine!()
    render_async(view)

    refute has_element?(view, "[data-role='import-books-pending']")
    assert length(rows(view)) == 3
  end

  # --- the page ---------------------------------------------------------------

  defp german(conn), do: put_req_header(conn, "accept-language", "de-DE,de;q=0.9")

  defp masked(conn) do
    conn
    |> put_preference_cookie("portfolixir_privacy", "on")
    |> put_preference_cookie("portfolixir_locale", "de")
  end

  # A portfolio whose history holds Test-Cash's deposit of 2000.00 on
  # 2025-01-02; the stored account.
  defp stored_test_cash! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    stored = [deposit("Test-Cash", "2000.00", "2025-01-02")]
    {:ok, preview} = Imports.parse_portfolio_performance(json(stored), filename: "stored.json")
    {:ok, _result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    Repo.one!(from(c in CashAccount, where: c.name == "Test-Cash"))
  end

  defp upload(view, name, content, type) do
    view
    |> file_input("#pp-import-form", :pp_file, [
      %{name: name, content: content, type: type, last_modified: 1_700_000_000_000}
    ])
    |> render_upload(name)

    render_async(view)
  end

  defp hold_refine! do
    Application.put_env(:portfolixir, :imports_refine_gate, self())
    on_exit(fn -> Application.delete_env(:portfolixir, :imports_refine_gate) end)
  end

  defp release_refine! do
    assert_receive {:imports_refine_gate, task}, 5_000
    Application.delete_env(:portfolixir, :imports_refine_gate)
    send(task, {:imports_refine_gate, :release})
  end

  defp row(kind, name), do: "#mapping-#{kind}-#{Mapping.row_key(kind, name)}"

  defp head(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("#import-books thead th")
    |> Enum.map(&clean(Floki.text(&1)))
  end

  # Each body row's cells as their text; a currency-repeat row's kind is
  # read from its screen-reader text, as a screen reader reads it.
  defp rows(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("#import-books tbody tr")
    |> Enum.map(fn tr ->
      tr |> Floki.find("th, td") |> Enum.map(&clean(Floki.text(&1)))
    end)
  end

  defp text(view, selector), do: view |> element(selector) |> render() |> html_text()

  defp html_text(html), do: html |> Floki.parse_fragment!() |> Floki.text() |> clean()

  defp clean(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()

  # --- the files ----------------------------------------------------------------

  defp json(rows), do: Jason.encode!(%{"version" => 1, "transactions" => rows})

  defp deposit(account, amount, date) do
    %{
      "type" => "DEPOSIT",
      "account" => account,
      "date" => date,
      "currency" => "EUR",
      "amount" => Jason.Fragment.new(amount)
    }
  end

  defp interest(account, currency, amount, date) do
    %{
      "type" => "INTEREST",
      "account" => account,
      "date" => date,
      "currency" => currency,
      "amount" => Jason.Fragment.new(amount)
    }
  end
end
