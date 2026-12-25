defmodule PortfolixirWeb.ImportsLiveTest do
  # The Imports page from the drop zone to the done page. async: false, since
  # the gates that hold a dry run or an apply, and the preview store, belong to
  # the whole instance. The cases that import without a portfolio record of
  # their own hold the page on a fresh instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [csv: 1, deposit: 3, fixture!: 1, isin: 2, json: 1, purchase: 4]

  import Portfolixir.WorldFixtures,
    only: [bucket!: 2, cash!: 3, depot!: 3, portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [confirm: 1, confirm: 2, mapping_params: 1, mapping_row: 2, upload: 3]

  import PortfolixirWeb.PageHelpers,
    only: [open: 2, settle: 1, text: 1, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Buckets
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  defp upload_sample(view), do: upload(view, "sample.json", fixture!("sample.json"))

  # What the sample leaves open: the depot of its transfer names no cash
  # account.
  defp sample_mapping do
    mapping_params(%{
      "depot" => %{
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    })
  end

  # User story:
  # As the operator with a Portfolio Performance export,
  # I want to drop it onto the Imports page or choose it there, and to review
  # what it would create before I confirm it,
  # so that my history gets in without SQL and without a surprise.
  test "the idle page takes a file by drop or by its button", %{conn: conn} do
    view = open(conn, "/imports")

    assert texts(view, "#pp-import-drop[phx-hook='PPImportDrop'][phx-drop-target] h2") ==
             ["Drop a Portfolio Performance export here"]

    assert has_element?(view, "#pp-import-form.import-drop-zone input[type='file']")
    assert texts(view, "#pp-import-form button[data-import-file-button]") == ["Choose file"]
  end

  test "an export previews with a choice for each account and its new securities folded", %{
    conn: conn
  } do
    portfolio!("PP Import Target")
    view = open(conn, "/imports")
    upload_sample(view)

    for {kind, name, choices} <- [
          {"cash", "Test-Cash", 1},
          {"cash", "Test-Cash-2", 1},
          {"depot", "Test-Depot", 2},
          {"depot", "Test-Depot-2", 2}
        ] do
      row = view |> element(mapping_row(kind, name)) |> render() |> Floki.parse_fragment!()
      assert {name, length(Floki.find(row, "select"))} == {name, choices}
    end

    assert has_element?(view, "form#pp-import-apply input[name='bucket_tag']")

    # Two securities the catalog lacks need no decision: one line, folded.
    securities = "#import-security-mapping details[data-role='plain-creates']"
    assert text(view, securities <> " > summary") == "2 new securities will be created"
    refute has_element?(view, securities <> "[open]")
    refute has_element?(view, "[data-role='security-decision']")

    assert text(view, "#import-missing-hint") =~
             ~r/^Still to map before import: [^,]*Test-Depot-2[^,]*$/
  end

  # User story (#1495, N-22 of the security review of 2026-11-11):
  # As the operator whose import is running,
  # I want the page to show that it runs and to take neither a second confirm
  # nor a discard until it has landed,
  # so that no file is booked twice and the done page shows what was booked.
  #
  # Acceptance criteria:
  # - The browser disables the confirm on the click itself (phx-disable-with).
  # - While the import runs, "Importing…" and "Discard" are disabled. A
  #   discard or a confirm sent anyway, by a stale tab or a double click,
  #   changes nothing: the preview and its form stay, and it stays stored for
  #   a later visit.
  # - Once it has landed, the done page shows its counts, and the focus the
  #   disabled buttons could not keep stands on the heading (Sprint 34's
  #   process finding 2).
  test "a running import holds off a second confirm and a discard, then shows its counts", %{
    conn: conn
  } do
    Application.put_env(:portfolixir, :imports_apply_gate, self())
    on_exit(fn -> Application.delete_env(:portfolixir, :imports_apply_gate) end)

    session_token = "L3L3L3L3L3L3L3L3L3L3L3L3"
    view = conn |> init_test_session(%{"_csrf_token" => session_token}) |> open("/imports")
    upload_sample(view)

    form = element(view, "form#pp-import-apply")
    render_change(form, sample_mapping())
    assert has_element?(view, "#pp-import-confirm[phx-disable-with='Importing…']:not([disabled])")
    refute has_element?(view, "#pp-import-discard[disabled]")

    render_submit(form)
    assert_receive {:imports_apply_gate, task}, 5_000

    render_hook(view, "reset", %{})
    render_submit(form)

    assert text(view, "#pp-import-confirm[disabled]") == "Importing…"

    # The button of no class is the one that looks disabled, as
    # `test/browser/control_states_test.exs` measures it.
    assert text(view, "#pp-import-discard:not([class])[disabled]") == "Discard"
    refute has_element?(view, "#pp-import-form")
    assert {_preview, _mapping} = PreviewStore.get(PreviewStore.key_for(session_token))

    # A second confirm would wait at the gate for a release of its own.
    send(task, {:imports_apply_gate, :release})
    settle(view)

    assert text(view, "h2#import-done-heading[tabindex='-1']") == "Import complete"
    assert_push_event(view, "focus-into-view", %{id: "import-done-heading"})
    assert text(view, ".import-done") =~ "Created transactions: 13 · Skipped duplicates: 0"
    assert length(Ledger.list_transactions()) == 13
  end

  # User story (#1173, board 01 ⑥; #1178, board 07 ⑨):
  # As the operator importing into an instance that holds no portfolio record,
  # I want the preview to name the record the import creates, and the done
  # page to say that it was created,
  # so that nobody has to guess where the import books.
  #
  # Acceptance criteria:
  # - Both name the record as the import creates it, its name and currency,
  #   in English and in German.
  # - "Import another file" brings the drop zone back. The next file is
  #   previewed and booked as on a fresh page, into the same record, and
  #   neither page says anything about it (UX-DR2).
  # - A CSV, whose trades name no ISIN, previews without a parser warning and
  #   can be confirmed as the page prefilled it.
  test "a first import names the portfolio record it creates, a later one does not", %{
    conn: conn
  } do
    # Under the preview's format line, and under the done page's counts.
    record = "[data-role='import-portfolio']"
    in_preview = ".workspace-section > h2 + p.muted + p.muted" <> record
    when_done = ".import-done > p.muted" <> record
    view = open(conn, "/imports")
    upload(view, "first.json", json([deposit("Test-Cash", "1000.00", "2026-01-02")]))

    assert text(view, in_preview, sep: "") ==
             "No portfolio record yet: the import creates “Default” (EUR) and books into it."

    confirm(view)

    assert text(view, when_done, sep: "") ==
             "The import created the portfolio record “Default” (EUR) and booked into it."

    assert [%{id: id, name: "Default", base_currency_code: "EUR"}] = Portfolios.list_portfolios()

    view |> element(".import-done button", "Import another file") |> render_click()
    refute has_element?(view, ".import-done")
    upload(view, "second.json", json([deposit("Tagesgeld", "20.00", "2026-01-03")]))
    assert text(view, ".import-stats .import-stat-card:first-child .value") == "1"
    refute has_element?(view, record)

    confirm(view)
    assert text(view, ".import-done") =~ "Created transactions: 1"
    refute has_element?(view, record)
    assert Enum.map(Ledger.list_transactions(), & &1.portfolio_id) == [id, id]
  end

  test "a German first import from a CSV names the portfolio record it creates", %{conn: conn} do
    record = "[data-role='import-portfolio']"
    view = conn |> german() |> open("/imports")

    upload(
      view,
      "first.csv",
      csv([
        "2026-01-02;Einlage;;;;2.000,00;;;;Test-Cash;;;",
        "2026-01-15 10:00:00;Kauf;Example Fund;10;100,00;1.000,00;;;;Depot Muster;Test-Cash;;"
      ])
    )

    assert text(view, record, sep: "") ==
             "Noch kein Portfoliodatensatz: Der Import legt „Default“ (EUR) an und bucht darin."

    assert text(view, ".workspace-section > h2 + p.muted") == "Quellformat: CSV"
    refute has_element?(view, "#parser-warnings-box")
    refute has_element?(view, "#pp-import-confirm[disabled]")
    confirm(view)

    assert text(view, record, sep: "") ==
             "Der Import hat den Portfoliodatensatz „Default“ (EUR) angelegt und darin gebucht."

    assert text(view, ".import-done") =~ "Erzeugte Transaktionen: 2"
  end

  # User story (#1174; board 01 ⑦):
  # As the operator whose import creates accounts,
  # I want the bucket tag to start empty and to say that it is optional,
  # so that an import never invents a group I did not name.
  #
  # Acceptance criteria:
  # - The panel offers the tag, in the page's language, over an empty field.
  # - Confirmed untouched or blank, the import creates no bucket; a tag typed
  #   into the field tags the accounts it creates.
  # - A confirm that still carries the "No tag" choice of a page from before
  #   the field started empty tags nothing.
  test "the bucket tag is optional: only a name typed into it tags the new accounts", %{
    conn: conn
  } do
    for {conn, placeholder, sentence} <- [
          {conn, "e.g. PP Import",
           "Bucket tag for new accounts Optional: a bucket tag for the accounts this import creates."},
          {german(conn), "z. B. PP Import",
           "Bucket-Tag für neue Konten Optional: ein Bucket-Tag für die Konten, die dieser Import anlegt."}
        ] do
      view = open(conn, "/imports")
      upload(view, "file.json", json([deposit("Test-Cash", "1.00", "2026-01-02")]))
      panel = element(view, "#import-bucket-tag")
      field = "#import-bucket-tag input[name='bucket_tag'][value=''][maxlength='100']"
      assert has_element?(view, field <> "[placeholder='#{placeholder}']"), placeholder
      assert String.starts_with?(text(panel), sentence), text(panel)
    end

    for {row, sent, buckets} <- [
          {"untouched", %{}, []},
          {"blank", %{"bucket_tag" => "   "}, []},
          {"no tag chosen", %{"bucket_tag" => "Never", "bucket_skip" => "true"}, []},
          {"typed", %{"bucket_tag" => " Reserves "}, ["Reserves"]}
        ] do
      view = open(conn, "/imports")
      upload(view, "file.json", json([deposit(row, "1.00", "2026-01-02")]))
      confirm(view, sent)
      account = Repo.get_by!(CashAccount, name: row)
      tags = Buckets.cash_account_bucket_ids(account.id)
      named = for bucket <- Buckets.list_buckets(), do: {bucket.name, bucket.id in tags}
      assert {row, named} == {row, Enum.map(buckets, &{&1, true})}
    end
  end

  # User story (fix round, tag pre-validation; security review 2026-10-12,
  # K13):
  # As the operator importing with a bucket tag,
  # I want a tag that cannot be used refused before anything is applied, with
  # the reason in my language,
  # so that a bad tag never stops an import at its very end.
  #
  # Acceptance criteria:
  # - A tag that names a scope bucket, one over 100 characters and one with a
  #   control character are each refused with their reason; the page stays on
  #   its preview, and nothing is written.
  test "a bucket tag that cannot be used is refused before anything is applied", %{conn: conn} do
    scope = bucket!("Household", "scope")
    body = json([deposit("Test-Cash", "1.00", "2026-01-02")])

    pages =
      for {locale, conn} <- [en: conn, de: german(conn)], into: %{} do
        view = open(conn, "/imports")
        upload(view, "file.json", body)
        {locale, view}
      end

    for {tag, locale, reason} <- [
          {scope.name, :en,
           "The bucket tag names an existing scope bucket. Scope buckets are exclusive and " <>
             "cannot be used as import tags — pick a different tag name."},
          {String.duplicate("x", 101), :en,
           "The bucket tag is too long — bucket names carry at most 100 characters."},
          {"PP\u0000Import", :en, "New tag must not contain control characters or line breaks."},
          {"PP\u0000Import", :de,
           "Neuer Tag darf keine Steuerzeichen und keine Zeilenumbrüche enthalten."}
        ] do
      confirm(pages[locale], %{"bucket_tag" => tag})
      assert {tag, text(pages[locale], "p.alert-error")} == {tag, reason}
      assert has_element?(pages[locale], "#pp-import-confirm:not([disabled])"), inspect(tag)
    end

    assert {Ledger.list_transactions(), Portfolios.list_cash_accounts()} == {[], []}
    assert Enum.map(Buckets.list_buckets(), & &1.id) == [scope.id]
  end

  # User story:
  # As the operator who mapped an account of the file onto one in another
  # currency,
  # I want the page to say in my language which row the ledger refused and
  # why, and to stay on the preview,
  # so that I can correct the mapping and confirm again.
  test "a confirm the ledger refuses says why and leaves the preview to correct", %{conn: conn} do
    portfolio = portfolio!("PP Import Target")
    cash = cash!(portfolio, "Verrechnung", "USD")
    depot = depot!(portfolio, cash, "Test-Depot")
    fund = %{"name" => "Example Fund", "isin" => isin("DE", 7), "currency" => "EUR"}
    row = purchase({"Test-Depot", "Test-Cash"}, fund, {"10", "1000.00"}, "2026-01-15")

    onto_usd =
      mapping_params(%{
        "cash" => %{"Test-Cash" => "existing:#{cash.id}"},
        "depot" => %{
          "Test-Depot" => %{"target" => "existing:#{depot.id}", "cash" => "existing:#{cash.id}"}
        }
      })

    [view, _german] =
      for {conn, refusal} <- [
            {conn, "Entry 1: Exchange rate is required for a cross-currency settlement"},
            {german(conn),
             "Eintrag 1: Wechselkurs ist für eine Abrechnung in einer anderen Währung erforderlich"}
          ] do
        view = open(conn, "/imports")
        upload(view, "file.json", json([row]))
        confirm(view, onto_usd)
        assert text(view, "p.alert-error[role='alert']") == refusal
        assert has_element?(view, "#pp-import-confirm:not([disabled])"), refusal
        assert Ledger.list_transactions() == []
        view
      end

    confirm(
      view,
      mapping_params(%{
        "cash" => %{"Test-Cash" => "create:Test-Cash"},
        "depot" => %{
          "Test-Depot" => %{"target" => "existing:#{depot.id}", "cash" => "pp:Test-Cash"}
        }
      })
    )

    assert text(view, ".import-done") =~ "Created transactions: 1"
  end

  # User story:
  # As a local portfolio maintainer reviewing an imperfect import,
  # I want parser warnings in a scrollable copyable box,
  # so that I can keep deterministic row-level diagnostics with my source file.
  #
  # Acceptance criteria:
  # - Parser warnings render in one `attention` data note (UX-DR17; board
  #   ux-design-2026-10-04/09-import-correction retired the accent banner),
  #   its severity word and glyph from `AppShell.data_note`, the scrollable
  #   row list and the copy button inside it.
  # - A copy button pushes the existing copy-to-clipboard event.
  # - Copied text uses stable `Row N: message` lines.
  test "parser warnings render in a copyable attention note", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")

    upload(view, "unknown_kind.json", fixture!("unknown_kind.json"))

    assert has_element?(view, "#parser-warnings-box.data-note.data-note--attention")
    refute has_element?(view, "#parser-warnings-box.import-warning-box")
    assert has_element?(view, "#parser-warnings-box .data-note__word", "Attention")
    assert has_element?(view, "#parser-warnings-box .data-note__icon[aria-hidden='true'] svg")
    assert has_element?(view, "#parser-warnings-box h3", "Parser warnings")
    assert has_element?(view, "#parser-warnings-box #copy-parser-warnings")
    assert has_element?(view, "#parser-warnings-box pre", "Entry 1")
    assert has_element?(view, "#parser-warnings-box pre", "MYSTERY_KIND")
    assert has_element?(view, ".import-stat-card.warning", "Warnings")

    # A labelled region, never a live region (the data note's announcement
    # rule), and a scroller a keyboard can reach.
    assert has_element?(
             view,
             "#parser-warnings-box[role='region'][aria-labelledby='parser-warnings-title']"
           )

    assert has_element?(view, "#parser-warnings-box h3#parser-warnings-title")
    refute has_element?(view, "#parser-warnings-box[role='status']")
    refute has_element?(view, "#parser-warnings-box[aria-live]")
    assert has_element?(view, "#parser-warnings-box pre[tabindex='0']")

    view |> element("#copy-parser-warnings") |> render_click()

    assert_push_event(view, "copy-to-clipboard", %{
      text: ~s|Entry 1: unknown PP transaction type "MYSTERY_KIND"|
    })
  end

  # User story (#1140; board ux-design-2026-10-07/01-import-preview ④):
  # As the operator reading the parser warnings on a phone,
  # I want the row list to take the note's full width under its word,
  # so that the rows are not squeezed into about 240 px beside the glyph and
  # "ACHTUNG", and a third warning is not hidden by the scroller.
  #
  # Acceptance criteria (rule ①):
  # - Under 560 px the parser-warnings note wraps: the glyph and the word form
  #   a heading row and the body takes the note's full width.
  # - It is the correction note's rule, written as ONE selector list with it
  #   and with the mapping row's notes, not a copy.
  test "the parser-warnings note takes the full width under 560 px (#1140)" do
    [block] =
      Regex.run(
        ~r/@media \(max-width: 560px\) \{\s*#import-correction-table-wrapper.*?\n\}/s,
        File.read!("priv/static/app.css")
      )

    assert block =~
             ~r/\[data-role="parser-warnings"\],\s*#import-correction \.data-note,\s*\[data-role="mapping-unseen-name"\],\s*\[data-role="mapping-ambiguous"\] \{\s*flex-wrap: wrap;\s*\}/

    assert block =~
             ~r/\[data-role="parser-warnings"\] \.data-note__body,\s*#import-correction \.data-note__body,\s*\[data-role="mapping-unseen-name"\] \.data-note__body,\s*\[data-role="mapping-ambiguous"\] \.data-note__body \{\s*flex-basis: 100%;\s*\}/
  end

  # #1044 review round: the row list follows the `.data-note__body .mono`
  # precedent DESIGN.md's amendment of 2026-10-06 names, which keeps the
  # note's 12 px; at 0.85rem (13.6 px) the rows read larger than the note's
  # text and its 13 px heading.
  test "the parser warnings' rows keep the note's 12 px" do
    rows_rule = css_rule(File.read!("priv/static/app.css"), ".parser-warnings__rows")

    assert rows_rule =~ ~r/font: 12px\/[0-9.]+ var\(--font-mono\);/
    refute rows_rule =~ "rem/"
  end

  # User story:
  # As a local portfolio maintainer who accidentally uploads a file
  # from an incompatible Portfolio Performance version,
  # I want the imports page to surface a readable error message,
  # so that I understand why the upload was rejected without seeing
  # an opaque internal error.
  #
  # Acceptance criteria:
  # - Uploading a JSON file with an unsupported version shows an error alert.
  # - The view stays on the idle stage (no preview is rendered).
  test "uploading an unsupported PP version shows a parse error and stays idle",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")

    upload(view, "invalid_version.json", fixture!("invalid_version.json"))

    html = render(view)
    assert html =~ "Unsupported PP JSON version"
    assert has_element?(view, "p.alert-error")
    refute html =~ "Preview"
  end

  # User story (#909; board ux-design-2026-10-02/07-phone-390, H7.5, pick A):
  # As the operator importing in German, on a phone or on the desktop,
  # I want "Verrechnungskonten" to stay inside its summary card,
  # so that the label does not run past the card's edge — and at 390 px past
  # the screen's.
  #
  # Acceptance criteria:
  # - The import's summary cards (the preview's and the result's) name the
  #   cash accounts through a card-scoped msgid (context "import summary"),
  #   whose German carries a soft hyphen at the compound joint:
  #   "Verrechnungs|konten" (the bar marks U+00AD), so a card too narrow for the word breaks
  #   it there, with a hyphen, in every browser; a wide card shows nothing.
  # - English keeps "Cash accounts", and every other "Cash accounts" in the
  #   app keeps its own msgstr without the soft hyphen.
  test "the import cards' German cash-account label breaks at its joint", %{conn: conn} do
    soft = "Verrechnungs\u00ADkonten"

    {:ok, view, _html} = live(conn, "/imports?locale=de")

    upload(view, "zero_amount_tax.json", fixture!("zero_amount_tax.json"))

    assert view |> element(".import-stats") |> render() =~
             ~s(<span class="label">#{soft}</span>)

    submit_params = %{
      "cash" => %{"Cash" => "create:Cash"},
      "depot" => %{"Depot" => %{"target" => "create:Depot", "cash" => "pp:Cash"}}
    }

    view |> element("form#pp-import-apply") |> render_change(mapping_params(submit_params))
    view |> element("form#pp-import-apply") |> render_submit(mapping_params(submit_params))
    done_html = render_async(view, 1_000)

    assert done_html =~ "Import abgeschlossen"
    assert done_html =~ ~s(<span class="label">#{soft}</span>)

    {:ok, _view, accounts_html} = live(conn, "/portfolios?locale=de")
    refute accounts_html =~ "\u00AD"

    {:ok, view, _html} = live(conn, "/imports?locale=en")

    upload(view, "zero_amount_tax.json", fixture!("zero_amount_tax.json"))

    assert view |> element(".import-stats") |> render() =~
             ~s(<span class="label">Cash accounts</span>)
  end

  defp css_rule(css, selector) do
    escaped_selector = Regex.escape(selector)
    [_, rule] = Regex.run(~r/#{escaped_selector}\s*\{([^}]*)\}/, css)
    rule
  end

  # User story (#768):
  # As an operator who drops a file larger than the import is sized for,
  # I want the page to say so in words, with the cap,
  # so that I know to split the export rather than wonder why nothing happened.
  #
  # Acceptance criteria:
  # - Over the row cap the view stays on the intake stage and names the cap.
  test "names the row cap when a file is larger than the import is sized for", %{conn: conn} do
    Application.put_env(:portfolixir, :import_max_rows, 1)
    on_exit(fn -> Application.delete_env(:portfolixir, :import_max_rows) end)

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    html = render(view)
    assert html =~ "sized for at most 1"
    refute html =~ "pp-mapping-form"
  end

  describe "rows that fail alone (#1044, #948; board ux-design-2026-10-04/09-import-correction)" do
    # User story (#1044):
    # As a German-speaking operator importing a Portfolio Performance CSV with
    # one transfer row whose Gegenkonto is blank,
    # I want the preview to name that row in an attention note and the rest of
    # the file to import,
    # so that one incomplete row neither blocks nor fails the whole file.
    #
    # Acceptance criteria:
    # - The preview's heading reads "Vorschau", never the Overview's
    #   "Übersicht".
    # - One attention note holds "Zeile 8: Umbuchung ohne Gegenkonto — Zeile
    #   nicht übernommen" (the row a spreadsheet shows, #1128), and the
    #   "Warnungen" card counts it.
    # - Confirming books the six sound rows; the bad row books nothing.
    test "a CSV transfer without a Gegenkonto is named in German and the rest imports",
         %{conn: conn} do
      portfolio!("PP Import Target")

      body = """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      2025-01-02 00:00:00;Einlage;;;;100,00;;;100,00;Giro;;;
      2025-01-03 00:00:00;Einlage;;;;200,00;;;200,00;Giro;;;
      2025-01-04 00:00:00;Einlage;;;;300,00;;;300,00;Tagesgeld;;;
      2025-01-05 00:00:00;Entnahme;;;;10,00;;;10,00;Giro;;;
      2025-01-06 00:00:00;Zinsen;;;;1,50;;;1,50;Tagesgeld;;;
      2025-01-07 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Giro;Tagesgeld;;
      2025-01-08 10:00:00;Umbuchung (Ausgang);;;;75,00;;;75,00;Giro;;;
      """

      conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
      {:ok, view, _html} = live(conn, "/imports")
      upload(view, "export.csv", body)

      assert has_element?(view, ".workspace-section > h2", "Vorschau")
      refute has_element?(view, ".workspace-section > h2", "Übersicht")

      assert has_element?(
               view,
               "#parser-warnings-box.data-note--attention .data-note__word",
               "Achtung"
             )

      assert has_element?(
               view,
               "#parser-warnings-box pre",
               "Zeile 8: Umbuchung ohne Gegenkonto — Zeile nicht übernommen"
             )

      assert view |> element(".import-stat-card.warning") |> render() =~ ">1<"

      view
      |> element("form#pp-import-apply")
      |> render_submit(
        mapping_params(%{"cash" => %{"Giro" => "create:Giro", "Tagesgeld" => "create:Tagesgeld"}})
      )

      assert render_async(view, 1_000) =~ "Import abgeschlossen"

      transactions = Ledger.list_transactions()
      assert length(transactions) == 6
      refute Enum.any?(transactions, &(&1.date == ~D[2025-01-08]))
    end
  end
end
