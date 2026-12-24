defmodule PortfolixirWeb.ImportsLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Buckets
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  @fixtures Path.expand("../../support/fixtures/portfolio_performance", __DIR__)

  defp sample_json_path, do: Path.join(@fixtures, "sample.json")

  # The preview's counts are refined in the background once the file is
  # parsed (the closing act, EH-1); the helper answers the page after that.
  defp upload_payload(view, name, content, type) do
    file_input(view, "#pp-import-form", :pp_file, [
      %{
        name: name,
        content: content,
        type: type,
        last_modified: 1_700_000_000_000
      }
    ])
    |> render_upload(name)

    render_async(view)
  end

  defp upload_sample(view) do
    upload_payload(view, "sample.json", File.read!(sample_json_path()), "application/json")
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to drag my Portfolio Performance export onto the new
  # /imports page, review and re-map any depots/cash accounts that
  # don't yet exist in Portfolixir, and confirm the import,
  # so that bulk-loading my historical bookkeeping is a single
  # workflow without writing SQL by hand.

  test "renders the dropzone in the idle state", %{conn: conn} do
    {:ok, view, html} = live(conn, "/imports")

    assert html =~ "Imports"
    assert has_element?(view, "form#pp-import-form.import-drop-zone")
    assert has_element?(view, "[phx-hook='PPImportDrop']")
    assert has_element?(view, "input[type='file']")
    assert has_element?(view, "[data-import-file-button]")
  end

  test "auto-upload advances to preview with mapping form", %{conn: conn} do
    _portfolio = setup_portfolio()
    {:ok, view, _html} = live(conn, "/imports")

    upload_sample(view)
    html = render(view)

    assert html =~ "Preview"
    assert html =~ "Buy"
    assert html =~ "Dividend"
    assert has_element?(view, "form#pp-import-apply input[name='bucket_tag']")

    assert has_element?(
             view,
             ~s(form#pp-import-apply select[name="cash[#{row_key("cash", "Test-Cash")}]"])
           )

    assert has_element?(
             view,
             ~s(form#pp-import-apply select[name="depot[#{row_key("depot", "Test-Depot")}][target]"])
           )

    assert has_element?(
             view,
             ~s(form#pp-import-apply select[name="depot[#{row_key("depot", "Test-Depot")}][cash]"])
           )
  end

  # User story:
  # As a German local portfolio maintainer,
  # I want the import preview to show Portfolio Performance transaction labels,
  # so that the preview reads like the source export instead of raw database keys.
  #
  # Acceptance criteria:
  # - Every kind in the table „Was die Bestätigung bucht“ (Sprint 35 P3,
  #   which replaced the kind chips) renders its translated label.
  # - German labels use PP-like names for the 13 supported kinds.
  # - Raw kind keys are not visible in the table's text.
  test "german preview renders translated transaction kind labels", %{conn: conn} do
    conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9,en;q=0.8")

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    table = element(view, "#import-books tbody") |> render()

    for label <- [
          "Kauf",
          "Verkauf",
          "Dividende",
          "Zinsen",
          "Einlage",
          "Entnahme",
          "Gebühren",
          "Steuern",
          "Steuererstattung",
          "Umbuchung",
          "Einlieferung",
          "Auslieferung",
          "Wertpapierumbuchung"
        ] do
      assert table =~ label
    end

    for raw <- [
          "buy",
          "sell",
          "tax_refund",
          "cash_transfer",
          "inbound_delivery",
          "outbound_delivery",
          "security_transfer"
        ] do
      refute table =~ ~r/>\s*#{raw}\s*</
    end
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

    upload_payload(
      view,
      "unknown_kind.json",
      File.read!(Path.join(@fixtures, "unknown_kind.json")),
      "application/json"
    )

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

  # User story (#1128; board ux-design-2026-10-07/01-import-preview ⑤):
  # As the operator who opens the file in a spreadsheet to find the row a
  # parser warning names,
  # I want the warning to name the row the spreadsheet shows,
  # so that I land on that row and not on the one above it.
  #
  # Acceptance criteria:
  # - The CSV row a spreadsheet shows as 7, the header being row 1, reads
  #   "Zeile 7: Umbuchung ohne Gegenkonto — Zeile nicht übernommen" in the
  #   German parser-warnings note; nothing in it names row 6.
  test "a CSV row error names the row a spreadsheet shows (#1128)", %{conn: conn} do
    conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
    {:ok, view, _html} = live(conn, "/imports")

    upload_payload(
      view,
      "rows.csv",
      """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      2026-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Test-Cash;;;
      2026-01-05 00:00:00;Einlage;;;;500,00;;;500,00;Tagesgeld;;;
      2026-02-02 00:00:00;Zinsen;;;;1,20;;;1,20;Tagesgeld;;;
      2026-03-02 00:00:00;Zinsen;;;;1,30;;;1,30;Tagesgeld;;;
      2026-04-02 00:00:00;Entnahme;;;;100,00;;;100,00;Test-Cash;;;
      2026-05-04 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Test-Cash;;;
      2026-06-02 00:00:00;Zinsen;;;;1,40;;;1,40;Tagesgeld;;;
      """,
      "text/csv"
    )

    rows = view |> element("#parser-warnings-box pre") |> render()
    assert rows =~ "Zeile 7: Umbuchung ohne Gegenkonto — Zeile nicht übernommen"
    refute rows =~ "Zeile 6"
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
  # As a local portfolio maintainer confirming a bulk import,
  # I want the confirm button to show a busy state immediately on click
  # and become disabled, so that I get instant feedback that the import
  # is running and cannot accidentally submit twice.
  #
  # Acceptance criteria:
  # - The confirm button carries phx-disable-with="Importing…".
  # - After submit, the button is disabled and the view shows "Importing…".
  # - After the async apply completes, the view renders the :done stage.
  # - A second submit while applying is a no-op (double-submit guard).
  test "confirm button has phx-disable-with and shows busy state while applying, then done",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    # Complete the mapping via phx-change so the confirm button becomes enabled.
    # The auto-detected initial mapping leaves Test-Depot-2 without a linked cash
    # account (no account field on SECURITY_TRANSFER rows), so we must supply the
    # full mapping before checking the enabled/disabled state.
    view |> element("form#pp-import-apply") |> render_change(keyed(submit_params))

    # Before submit: confirm button is enabled and carries phx-disable-with.
    assert has_element?(
             view,
             "#pp-import-confirm[phx-disable-with='Importing…']"
           )

    refute has_element?(view, "#pp-import-confirm[disabled]")

    # Trigger submit; the handler sets :applying and starts the async task.
    # render_submit returns the intermediate (applying) HTML before the task finishes.
    applying_html = view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))

    # The returned HTML reflects the applying state: button text changes and disabled is set.
    # We assert on applying_html (not `view`) because the async task may complete before
    # has_element? queries live state, making the button no longer disabled.
    assert applying_html =~ "Importing…"
    assert applying_html =~ ~r/id="pp-import-confirm"[^>]*disabled/

    # Wait for the async :apply_import task to complete and handle_async to fire.
    done_html = render_async(view, 1_000)

    assert done_html =~ "Import complete"
    assert done_html =~ "Created transactions: 13"
    assert done_html =~ "Skipped duplicates: 0"
  end

  # --- S35 L3 begin ---
  # User story (#1495, N-22 of the security review of 2026-11-11):
  # As a local portfolio maintainer whose import is running,
  # I want „Discard“ to wait for it: disabled while the import applies, and
  # a discard sent anyway (a stale tab, a double click) ignored,
  # so that the page's double-submit guard stays up until the import has
  # landed, and the done page shows what it booked.
  #
  # Acceptance criteria:
  # - While the apply is held, #pp-import-discard is disabled beside the
  #   disabled „Importing…“ confirm.
  # - A "reset" sent while it applies changes nothing: the preview and its
  #   form stay, the confirm stays disabled, the preview stays stored.
  # - Released, the apply lands and the done page shows its counts.
  # - The focus, which the disabled buttons could not keep, lands on the
  #   done page's heading „Import complete“ (#import-done-heading, which
  #   takes it), as the page's other results take it (focus-into-view;
  #   Sprint 34's process finding 2, the closing act).
  test "discard waits for a running import and the done page shows its counts (#1495)",
       %{conn: conn} do
    Application.put_env(:portfolixir, :imports_apply_gate, self())
    on_exit(fn -> Application.delete_env(:portfolixir, :imports_apply_gate) end)

    session_token = "L3L3L3L3L3L3L3L3L3L3L3L3"
    conn = init_test_session(conn, %{"_csrf_token" => session_token})

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    view |> element("form#pp-import-apply") |> render_change(keyed(submit_params))
    refute has_element?(view, "#pp-import-discard[disabled]")

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    assert_receive {:imports_apply_gate, task}, 5_000

    # The button of no class is the one that looks disabled, as
    # `test/browser/control_states_test.exs` measures it.
    assert has_element?(view, "#pp-import-discard:not([class])[disabled]", "Discard")
    assert has_element?(view, "#pp-import-confirm[disabled]", "Importing…")

    render_hook(view, "reset", %{})

    assert has_element?(view, "form#pp-import-apply")
    assert has_element?(view, "#pp-import-confirm[disabled]", "Importing…")
    assert has_element?(view, "#pp-import-discard[disabled]")
    refute has_element?(view, "form#pp-import-form.import-drop-zone")
    assert {_preview, _mapping} = PreviewStore.get(PreviewStore.key_for(session_token))

    send(task, {:imports_apply_gate, :release})
    done_html = render_async(view, 5_000)

    assert done_html =~ "Import complete"
    assert done_html =~ "Created transactions: 13"
    assert done_html =~ "Skipped duplicates: 0"

    # --- S35 closing act begin ---
    assert_push_event(view, "focus-into-view", %{id: "import-done-heading"})
    assert has_element?(view, ~s(h2#import-done-heading[tabindex="-1"]), "Import complete")
    # --- S35 closing act end ---
  end

  # --- S35 L3 end ---

  # User story (#475):
  # As a maintainer mapping a PP import, I want to know exactly which mapping is
  # still missing while Confirm is disabled, so I do not have to hunt for the
  # empty dropdown behind a dead button.
  #
  # Acceptance criteria:
  # - While the mapping is incomplete, a status hint next to Confirm names the
  #   still-missing item(s) and Confirm is disabled.
  # - Completing the mapping clears the hint and enables Confirm.
  test "names the still-missing mapping next to a disabled Confirm (#475)", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    # The auto-detected mapping leaves Test-Depot-2 without a linked cash
    # account, so Confirm is disabled and the hint must name what blocks it.
    assert has_element?(view, "#pp-import-confirm[disabled]")
    hint = view |> element("#import-missing-hint") |> render()
    assert hint =~ "Test-Depot-2"

    # The Confirm button is associated with the hint for assistive tech.
    assert has_element?(view, "#pp-import-confirm[aria-describedby='import-missing-hint']")

    # Completing the mapping clears the hint and enables Confirm.
    view
    |> element("form#pp-import-apply")
    |> render_change(
      keyed(%{
        "cash" => %{
          "Test-Cash" => "create:Test-Cash",
          "Test-Cash-2" => "create:Test-Cash-2"
        },
        "depot" => %{
          "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
          "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
        }
      })
    )

    refute has_element?(view, "#pp-import-confirm[disabled]")
    refute has_element?(view, "#import-missing-hint")
  end

  # User story:
  # As a maintainer importing a PP export that contains a degenerate zero-amount
  # record (e.g. a 0 EUR tax line), I want the import to finish and tell me which
  # records it skipped (#482), so one bad row does not silently abort the batch.
  test "surfaces zero-amount records skipped during apply (#482)", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")

    upload_payload(
      view,
      "zero_amount_tax.json",
      File.read!(Path.join(@fixtures, "zero_amount_tax.json")),
      "application/json"
    )

    submit_params = %{
      "cash" => %{"Cash" => "create:Cash"},
      "depot" => %{"Depot" => %{"target" => "create:Depot", "cash" => "pp:Cash"}}
    }

    view |> element("form#pp-import-apply") |> render_change(keyed(submit_params))
    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    done_html = render_async(view, 1_000)

    assert done_html =~ "Import complete"
    # deposit + buy + cashless delivery imported; the 0 EUR tax skipped.
    assert done_html =~ "Created transactions: 3"
    assert done_html =~ "unimportable"
    # In the page's words, not the applier's (board
    # ux-design-2026-10-07/01-import-preview, found while drawing 1).
    assert done_html =~ "Tax without an amount — nothing to book"
    refute done_html =~ "gross_amount"
  end

  # User story (ADR-0024, epic story 5):
  # As a local portfolio maintainer importing a Portfolio Performance export,
  # I want the preview to offer an editable bucket tag for the accounts it
  # will create — instead of asking me to pick or name a portfolio —
  # so that a fresh import lands already grouped, with nothing to rename
  # afterwards.
  #
  # Acceptance criteria:
  # - The Target-portfolio picker disappears; the portfolio binding happens
  #   internally via Portfolios.default_portfolio/1 (import actor).
  # - The preview shows an editable bucket-tag field. Since #1174 (board
  #   ux-design-2026-10-07/01-import-preview ⑦) it starts empty with its
  #   placeholder, and the empty field is the "no tag" its former skip box
  #   said, so there is no box.
  # - On apply the NEWLY created depots/cash accounts get the (tag-dimension)
  #   bucket; existing-mapped accounts keep their tags untouched.
  # - A bucket with the entered name is reused, not duplicated.
  # - Re-applying the same file stays a no-op and does not duplicate bucket
  #   assignments; blank tag behaves like skip; no new accounts → no bucket.
  test "preview shows an editable bucket tag instead of a portfolio picker",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)
    html = render(view)

    # The Target-portfolio picker is gone.
    refute has_element?(view, "select[name='portfolio_choice']")
    refute html =~ "Target portfolio"
    refute html =~ "Create new portfolio"

    # The editable bucket tag starts empty, with its placeholder (#1174).
    assert has_element?(view, "input[name='bucket_tag'][value=''][placeholder='e.g. PP Import']")
    refute has_element?(view, "input[name='bucket_skip']")
    assert html =~ "bucket tag"
  end

  test "confirming binds internally to the default portfolio and tags the new accounts",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "PP Import 2026-07-12",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    html = render_async(view, 1_000)

    assert html =~ "Import complete"
    assert html =~ "Created transactions: 13"
    assert html =~ "Skipped duplicates: 0"

    # The internal default portfolio was created under the import actor —
    # the admin list shows it with source Import; the user never named it.
    assert [%{name: "Default", source: :import}] =
             Portfolios.portfolio_admin_list() |> Enum.map(&Map.take(&1, [:name, :source]))

    [portfolio] = Portfolios.list_portfolios()
    assert length(Ledger.list_transactions_for_portfolio(portfolio.id)) == 13

    # Every newly created account carries the tag-dimension bucket.
    [bucket] = Buckets.list_buckets()
    assert bucket.name == "PP Import 2026-07-12"
    assert bucket.dimension == "tag"

    for depot <- Portfolios.list_securities_accounts() do
      assert Buckets.depot_default_bucket_ids(depot.id) == [bucket.id]
    end

    for cash <- Portfolios.list_cash_accounts() do
      assert Buckets.cash_account_bucket_ids(cash.id) == [bucket.id]
    end
  end

  # User story (fix round, tag pre-validation):
  # As a local portfolio maintainer importing a PP export,
  # I want a bucket tag that names an existing scope bucket — or exceeds the
  # 100-character bucket limit — rejected BEFORE the apply starts,
  # so that a bad tag never aborts a whole import at the very end with an
  # opaque dump.
  #
  # Acceptance criteria:
  # - A tag equal to a scope bucket's name shows a clear error and applies
  #   nothing (no transactions, page stays on preview).
  # - A 101-character tag is rejected the same way (the input also carries
  #   maxlength="100" as the first line of defence).
  test "a tag naming a scope bucket is rejected before apply", %{conn: conn} do
    {:ok, _scope} =
      Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{
        name: "Haushalt",
        dimension: "scope"
      })

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "Haushalt",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    html = view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))

    refute html =~ "Import complete"
    assert has_element?(view, "p.alert-error")
    assert html =~ "scope bucket"
    refute html =~ "%Ecto."

    # Nothing was applied: no transactions, no accounts, no extra bucket.
    assert Ledger.list_transactions() == []
    assert Portfolios.list_securities_accounts() == []
    assert [%{dimension: "scope"}] = Buckets.list_buckets()
  end

  test "a 101-character tag is rejected before apply", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    # The rendered input carries the maxlength guard.
    assert has_element?(view, "input[name='bucket_tag'][maxlength='100']")

    submit_params = %{
      "bucket_tag" => String.duplicate("x", 101),
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    html = view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))

    refute html =~ "Import complete"
    assert has_element?(view, "p.alert-error")
    assert html =~ "at most 100 characters"

    assert Ledger.list_transactions() == []
    assert Buckets.list_buckets() == []
  end

  # User story (security review 2026-10-12, K13):
  # As the operator importing a PP export with a bucket tag,
  # I want a tag the database cannot hold named before anything is applied,
  # so that the page says why in my language instead of stopping.
  #
  # Acceptance criteria:
  # - A tag with a NUL answers "New tag <message>." in the page's language,
  #   in English and in German, and the page stays alive on its preview.
  # - Nothing is written: no transaction, no account, no bucket.
  test "a tag the text rule refuses is named before apply, in English and German",
       %{conn: conn} do
    Process.flag(:trap_exit, true)

    submit_params = %{
      "bucket_tag" => "PP\u0000Import",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    for {locale, message} <- [
          {"en", "New tag must not contain control characters or line breaks."},
          {"de", "Neuer Tag darf keine Steuerzeichen und keine Zeilenumbrüche enthalten."}
        ] do
      {:ok, view, _html} =
        conn
        |> Phoenix.ConnTest.recycle()
        |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
          "portfolixir_locale",
          locale
        )
        |> live("/imports")

      upload_sample(view)

      {html, _log} =
        ExUnit.CaptureLog.with_log(fn ->
          view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
        end)

      assert Process.alive?(view.pid)
      refute html =~ "Import complete"

      alert =
        view
        |> element("p.alert-error")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.text()
        |> String.trim()

      assert alert == message, locale

      assert Ledger.list_transactions() == []
      assert Portfolios.list_securities_accounts() == []
      assert Portfolios.list_cash_accounts() == []
      assert Buckets.list_buckets() == []
    end
  end

  test "re-applying the same file is a no-op and does not duplicate bucket assignments",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "PP Import",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    assert render_async(view, 1_000) =~ "Import complete"

    [bucket] = Buckets.list_buckets()

    # Second run of the same file: everything maps to the now-existing
    # accounts, so nothing new is created and nothing re-tagged.
    cash = Portfolios.list_cash_accounts() |> Map.new(&{&1.name, &1.id})
    depots = Portfolios.list_securities_accounts() |> Map.new(&{&1.name, &1.id})

    second_params = %{
      "bucket_tag" => "PP Import",
      "cash" => %{
        "Test-Cash" => "existing:#{cash["Test-Cash"]}",
        "Test-Cash-2" => "existing:#{cash["Test-Cash-2"]}"
      },
      "depot" => %{
        "Test-Depot" => %{
          "target" => "existing:#{depots["Test-Depot"]}",
          "cash" => "existing:#{cash["Test-Cash"]}"
        },
        "Test-Depot-2" => %{
          "target" => "existing:#{depots["Test-Depot-2"]}",
          "cash" => "existing:#{cash["Test-Cash"]}"
        }
      }
    }

    view |> element("button", "Import another file") |> render_click()
    upload_sample(view)
    view |> element("form#pp-import-apply") |> render_submit(keyed(second_params))
    html = render_async(view, 1_000)

    assert html =~ "Import complete"
    assert html =~ "Created transactions: 0"
    assert html =~ "Skipped duplicates: 13"

    assert [%{id: bucket_id}] = Buckets.list_buckets()
    assert bucket_id == bucket.id

    for depot <- Portfolios.list_securities_accounts() do
      assert Buckets.depot_default_bucket_ids(depot.id) == [bucket.id]
    end

    for cash <- Portfolios.list_cash_accounts() do
      assert Buckets.cash_account_bucket_ids(cash.id) == [bucket.id]
    end
  end

  test "accounts mapped to existing records keep their tags; existing bucket names are reused",
       %{conn: conn} do
    portfolio = setup_portfolio()

    {:ok, existing_cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Test-Cash",
        currency_code: "EUR"
      })

    {:ok, existing_depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: existing_cash.id,
        name: "Test-Depot"
      })

    {:ok, mine} = Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{name: "Mine"})

    :ok =
      Buckets.set_depot_default_buckets(Portfolixir.Actor.owner_ui(), existing_depot, [mine.id])

    # The entered tag collides with an existing bucket — it must be reused.
    {:ok, reused} = Buckets.create_bucket(Portfolixir.Actor.owner_ui(), %{name: "Familie"})

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "Familie",
      "cash" => %{
        "Test-Cash" => "existing:#{existing_cash.id}",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{
          "target" => "existing:#{existing_depot.id}",
          "cash" => "existing:#{existing_cash.id}"
        },
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash-2"}
      }
    }

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    assert render_async(view, 1_000) =~ "Import complete"

    # No third bucket appeared; the entered name reused "Familie".
    assert Buckets.list_buckets() |> Enum.map(& &1.name) |> Enum.sort() == ["Familie", "Mine"]

    # The existing depot keeps exactly its own tag; only the new depot got tagged.
    assert Buckets.depot_default_bucket_ids(existing_depot.id) == [mine.id]
    assert Buckets.cash_account_bucket_ids(existing_cash.id) == []

    new_depot =
      Portfolios.list_securities_accounts() |> Enum.find(&(&1.name == "Test-Depot-2"))

    assert Buckets.depot_default_bucket_ids(new_depot.id) == [reused.id]
  end

  test "a blank tag and the skip option create no bucket", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "Never Created",
      "bucket_skip" => "true",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    # Skip wins over the entered name.
    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    assert render_async(view, 1_000) =~ "Import complete"
    assert Buckets.list_buckets() == []

    for depot <- Portfolios.list_securities_accounts() do
      assert Buckets.depot_default_bucket_ids(depot.id) == []
    end
  end

  test "a blank tag field behaves like skip", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "bucket_tag" => "   ",
      "cash" => %{
        "Test-Cash" => "create:Test-Cash",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    assert render_async(view, 1_000) =~ "Import complete"
    assert Buckets.list_buckets() == []
  end

  # User story:
  # As a local portfolio maintainer mid-way through mapping an import,
  # I want to switch the UI language without losing my uploaded preview or mapping,
  # so that I can continue on the confirmation step in my preferred language
  # without re-uploading the file.
  #
  # Acceptance criteria:
  # - After upload and preview, switching locale (simulated as a remount with a
  #   different locale in the session) keeps the stage at :preview.
  # - The parsed preview data (entry count, format) is still present.
  # - The user-defined mapping is preserved on remount.
  test "switching locale after upload preserves preview and mapping across remount",
       %{conn: conn} do
    _portfolio = setup_portfolio()

    # Locale switches happen inside the same browser session.  We give the
    # session a fixed CSRF token so both LiveView mounts share the same
    # PreviewStore key, mirroring what happens in production where the
    # browser cookie holds the session across a remount.
    #
    # The token must be exactly 24 chars of base64url (18 raw bytes) so that
    # Plug.CSRFProtection.dump_state_from_session/1 considers it valid and
    # leaves it intact.  An invalid-length token causes CSRF protection to
    # generate a fresh random token in its before_send hook, overwriting the
    # seeded value and breaking the key we expect to read from PreviewStore.
    session_token = "AAAAAAAAAAAAAAAAAAAAAAAA"
    conn = init_test_session(conn, %{"_csrf_token" => session_token})

    # First mount — upload and advance to preview.
    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    html = render(view)
    assert html =~ "Preview"
    assert html =~ "Buy"

    # Change the mapping so we can verify it is preserved after remount.
    view
    |> element("form#pp-import-apply")
    |> render_change(
      keyed(%{
        "bucket_tag" => "My Preserved Tag",
        "cash" => %{"Test-Cash" => "create:Test-Cash", "Test-Cash-2" => "create:Test-Cash-2"},
        "depot" => %{
          "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
          "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
        }
      })
    )

    # Verify PreviewStore holds the entry under our session token.
    # The store is keyed by a hash of the session token (#768), never the token.
    assert {_preview, mapping} = PreviewStore.get(PreviewStore.key_for(session_token))
    assert mapping.bucket_tag == "My Preserved Tag"

    # Simulate locale switch: remount the LiveView on the same session.
    # In production the live_session :browser re-runs LiveLocale.on_mount which
    # calls mount/3 fresh.  Here we re-call live/2 with the same session conn.
    {:ok, view2, html2} = live(conn, "/imports")

    # The user should land back on the preview step, not the empty upload form.
    assert html2 =~ "Preview"
    assert html2 =~ "Buy"

    # The mapping bucket tag should still be present.
    assert render(view2) =~ "My Preserved Tag"

    # Cleanup: verify the store entry is deleted after a successful import.
    view2
    |> element("form#pp-import-apply")
    |> render_submit(
      keyed(%{
        "bucket_tag" => "My Preserved Tag",
        "cash" => %{
          "Test-Cash" => "create:Test-Cash",
          "Test-Cash-2" => "create:Test-Cash-2"
        },
        "depot" => %{
          "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
          "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
        }
      })
    )

    html3 = render_async(view2, 1_000)

    assert html3 =~ "Import complete"
    assert PreviewStore.get(PreviewStore.key_for(session_token)) == nil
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

    upload_payload(
      view,
      "invalid_version.json",
      File.read!(Path.join(@fixtures, "invalid_version.json")),
      "application/json"
    )

    html = render(view)
    assert html =~ "Unsupported PP JSON version"
    assert has_element?(view, "p.alert-error")
    refute html =~ "Preview"
  end

  # User story:
  # As a local portfolio maintainer whose import fails due to a
  # currency mismatch between the imported transactions and an existing
  # cash account, I want the imports page to surface a readable error
  # message and re-enable the confirm button so that I can correct the
  # mapping and retry, without losing my progress.
  #
  # Acceptance criteria:
  # - After async apply returns {:error, reason}, the page stays on the
  #   :preview stage (not :done).
  # - An error alert is rendered with the per-row validation message.
  # - The confirm button is re-enabled (applying resets to false).
  test "async import error surfaces message and re-enables confirm button",
       %{conn: conn} do
    {view, html} = apply_into_usd_account(conn)

    # The import must not have succeeded — we stay on preview, not done.
    refute html =~ "Import complete"
    refute html =~ "Created transactions"

    # An error alert must be visible with the changeset message, its field
    # named by the label, never the changeset key (board
    # ux-design-2026-10-04/09-import-correction, found while drawing).
    assert has_element?(view, "p.alert-error")
    error = view |> element("p.alert-error[role='alert']") |> render()
    assert html =~ "Entry 1"
    assert error =~ "Exchange rate is required for a cross-currency settlement"
    refute error =~ "settlement_fx_rate"

    # The confirm button must be re-enabled (applying reset to false).
    refute has_element?(view, "#pp-import-confirm[disabled]")
  end

  # The review round: a German page states the cross-currency refusal in
  # German, its field and its rule alike.
  test "the cross-currency refusal reads in German", %{conn: conn} do
    conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
    {view, _html} = apply_into_usd_account(conn)

    error = view |> element("p.alert-error[role='alert']") |> render()

    assert error =~
             "Eintrag 1: Wechselkurs ist für eine Abrechnung in einer anderen Währung erforderlich"
  end

  defp apply_into_usd_account(conn) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Error Test Portfolio",
        base_currency_code: "EUR"
      })

    # Create a USD cash account with the same PP name as in sample.json.
    # The sample's first transaction is a EUR buy through "Test-Cash", so
    # mapping it to this USD account triggers the settlement_fx_rate
    # validation failure — the applier returns {:error, reason} for the
    # row and Imports.apply/2 returns {:ok, {:error, reason}}.
    {:ok, usd_cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Test-Cash",
        currency_code: "USD"
      })

    {:ok, usd_depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: usd_cash.id,
        name: "Test-Depot"
      })

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)

    submit_params = %{
      "cash" => %{
        "Test-Cash" => "existing:#{usd_cash.id}",
        "Test-Cash-2" => "create:Test-Cash-2"
      },
      "depot" => %{
        "Test-Depot" => %{
          "target" => "existing:#{usd_depot.id}",
          "cash" => "existing:#{usd_cash.id}"
        },
        "Test-Depot-2" => %{
          "target" => "create:Test-Depot-2",
          "cash" => "pp:Test-Cash-2"
        }
      }
    }

    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    {view, render_async(view, 1_000)}
  end

  # User story (ADR-0029 §2 — the security-mapping override step):
  # As a local portfolio maintainer reviewing an import,
  # I want every to-be-created security listed with its ladder result,
  # ambiguity/veto conflicts to REQUIRE a decision before apply,
  # config-at-risk creations to require a per-row acknowledgment,
  # and the pre-apply inverse check to list configured securities the import
  # does not touch,
  # so that a re-import can never silently duplicate a security or strand my
  # strategy configuration.

  describe "security mapping step (ADR-0029 §2)" do
    defp fixture!(name), do: File.read!(Path.join(@fixtures, name))

    defp create_security!(attrs) do
      {:ok, security} =
        Portfolixir.Catalog.create_security(
          Portfolixir.Actor.owner_ui(),
          Map.merge(%{name: "Example AG", currency_code: "EUR"}, attrs)
        )

      security
    end

    defp attach_assignment!(security) do
      {:ok, classification} =
        Portfolixir.Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{
          name: "Strategy #{System.unique_integer([:positive])}"
        })

      {:ok, category} =
        Portfolixir.Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
          classification_id: classification.id,
          name: "Core"
        })

      {:ok, _} =
        Portfolixir.Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          classification.id,
          category.id
        )

      :ok
    end

    defp resolution_key!(fixture_name, finder) do
      {:ok, preview} =
        Portfolixir.Imports.parse_portfolio_performance(fixture!(fixture_name),
          filename: fixture_name
        )

      %{resolutions: resolutions} = Portfolixir.Imports.resolve_securities(preview)
      Enum.find(resolutions, finder).key
    end

    test "plain unambiguous creations stay collapsed as a summary", %{conn: conn} do
      _portfolio = setup_portfolio()
      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      html = render(view)
      assert has_element?(view, "#import-security-mapping")
      assert has_element?(view, "details[data-role='plain-creates']")
      assert html =~ "2 new securities will be created"
      refute has_element?(view, "[data-role='security-decision']")
      # Plain creations demand no attention: the still-to-map hint (driven by
      # sample.json's unmapped counter depot) lists no security rows.
      refute html =~ "security: "
    end

    test "security count summaries are grammatical for a single item (ngettext)", %{conn: conn} do
      _portfolio = setup_portfolio()

      # Singular create: ambiguous_wkn.json references exactly one security and
      # nothing pre-exists to match it.
      {:ok, view, _html} = live(conn, "/imports")

      upload_payload(
        view,
        "ambiguous_wkn.json",
        fixture!("ambiguous_wkn.json"),
        "application/json"
      )

      html = render(view)
      assert html =~ "1 new security will be created"
      refute html =~ "1 new securities will be created"

      # Singular match: pre-create the one referenced security so it matches via
      # the WKN tier and the matched summary renders in the singular.
      create_security!(%{name: "Ambiguous Fund", wkn: "AMB001", currency_code: "EUR"})
      {:ok, view2, _html} = live(conn, "/imports")

      upload_payload(
        view2,
        "ambiguous_wkn.json",
        fixture!("ambiguous_wkn.json"),
        "application/json"
      )

      html2 = render(view2)
      assert html2 =~ "1 security matches existing records"
      refute html2 =~ "1 securities match existing records"
    end

    test "an ambiguous identifier requires a decision before apply", %{conn: conn} do
      _portfolio = setup_portfolio()
      chosen = create_security!(%{name: "Share Class A", wkn: "AMB001"})
      _other = create_security!(%{name: "Share Class B", wkn: "AMB001"})

      {:ok, view, _html} = live(conn, "/imports")

      upload_payload(
        view,
        "ambiguous_wkn.json",
        fixture!("ambiguous_wkn.json"),
        "application/json"
      )

      html = render(view)
      assert has_element?(view, "[data-role='security-decision']")
      assert html =~ "Share Class A"
      assert has_element?(view, "#pp-import-confirm[disabled]")
      assert html =~ "Still to map before import:"
      assert html =~ "security: Ambiguous Fund"

      key = resolution_key!("ambiguous_wkn.json", &(&1.status == :needs_decision))

      view
      |> element("form#pp-import-apply")
      |> render_change(%{"security" => %{key => %{"choice" => "existing:#{chosen.id}"}}})

      refute has_element?(view, "#pp-import-confirm[disabled]")
    end

    test "a config-at-risk creation requires the per-row acknowledgment", %{conn: conn} do
      _portfolio = setup_portfolio()
      at_risk = create_security!(%{name: "Ambiguous Fund", currency_code: "USD"})
      attach_assignment!(at_risk)

      {:ok, view, _html} = live(conn, "/imports")

      upload_payload(
        view,
        "ambiguous_wkn.json",
        fixture!("ambiguous_wkn.json"),
        "application/json"
      )

      html = render(view)
      assert has_element?(view, "[data-role='security-decision']")
      assert html =~ "strategy configuration"
      assert has_element?(view, "#pp-import-confirm[disabled]")

      key = resolution_key!("ambiguous_wkn.json", &(&1.status == :config_at_risk))

      view
      |> element("form#pp-import-apply")
      |> render_change(%{"security" => %{key => %{"choice" => "create", "ack" => "true"}}})

      refute has_element?(view, "#pp-import-confirm[disabled]")
    end

    # User story (#923; board 09 ③, the account rows' rule of board 04,
    # note 4):
    # As the operator re-importing a file whose bookings of an ambiguous
    # security are all imported already,
    # I want that security's row to need no decision,
    # so that a choice the import would never use does not hold it.
    #
    # Acceptance criteria:
    # - The row takes the account rows' anatomy: "N bookings already
    #   imported · nothing to create" under the file's name, and a basis line
    #   under the select instead of the decision text and the candidates.
    # - Confirm is enabled, the still-to-map hint names no security, and
    #   confirming books nothing and creates no security, without an error.
    test "an ambiguous identifier whose bookings are all imported needs no decision", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      rows = [ambiguous_purchase("2024-04-01")]
      apply_auto!(portfolio, rows)
      _twin = create_security!(%{name: "Share Class B", wkn: "AMB001"})
      securities = Portfolixir.Catalog.count_securities()

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      row = view |> element("[data-role='security-decision']") |> render()

      assert row =~
               ~r/1 booking already imported · <b>nothing to create<\/b><\/span>/

      assert row =~
               "No decision needed: the import books nothing for this security. " <>
                 "An ISIN change recorded here still takes effect."

      refute row =~ "Several existing securities share this identifier"
      refute has_element?(view, "[data-role='security-decision'] ul")
      refute has_element?(view, "#pp-import-confirm[disabled]")
      refute has_element?(view, "#import-missing-hint")

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"
      assert Portfolixir.Catalog.count_securities() == securities
    end

    # User story (#923 review round):
    # As the operator whose stored bookings were deleted after the preview
    # opened,
    # I want Confirm on rows that needed no decision to stop and write
    # nothing, and those rows to ask for their decision again,
    # so that a booking that turns out new never books under a security
    # nobody chose.
    #
    # Acceptance criteria:
    # - With an all-imported config-at-risk row and an all-imported ambiguous
    #   row, deleting their bookings after the upload and confirming answers
    #   the divergence message, writes no transaction and creates no
    #   security.
    # - The refreshed preview shows both decisions again, Confirm is disabled
    #   and the hint names both securities.
    test "rows that needed no decision fail closed when their bookings are gone, and ask again",
         %{conn: conn} do
      portfolio = setup_portfolio()
      at_risk = create_security!(%{name: "Ambiguous Fund", currency_code: "USD"})
      attach_assignment!(at_risk)
      placeholder = create_security!(%{name: "Placeholder Fund"})
      twin_a = create_security!(%{name: "Twin Share A", wkn: "TWN001"})
      _twin_b = create_security!(%{name: "Twin Share B", wkn: "TWN001"})

      twin_row =
        Map.put(ambiguous_purchase("2024-04-02"), "security", %{
          "name" => "Twin Share",
          "wkn" => "TWN001",
          "currency" => "EUR"
        })

      rows = [ambiguous_purchase("2024-04-01"), twin_row]
      {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(pp_json(rows))
      resolutions = Portfolixir.Imports.resolve_securities(preview).resolutions
      risk = Enum.find(resolutions, &(&1.status == :config_at_risk))
      ambiguous = Enum.find(resolutions, &(&1.status == :needs_decision))

      {:ok, %{created_transactions: 2}} =
        Portfolixir.Imports.apply(preview, %{
          portfolio_id: portfolio.id,
          security_mappings: %{
            risk.key => {:existing, placeholder.id},
            ambiguous.key => {:existing, twin_a.id}
          }
        })

      securities = Portfolixir.Catalog.count_securities()

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")
      refute has_element?(view, "#pp-import-confirm[disabled]")

      for tx <- Ledger.list_transactions() do
        {:ok, _} = Ledger.delete_transaction(Portfolixir.Actor.owner_ui(), tx)
      end

      view |> element("form#pp-import-apply") |> render_submit()

      assert render_async(view, 1_000) =~
               "Security data changed while this preview was open"

      assert Ledger.list_transactions() == []
      assert Portfolixir.Catalog.count_securities() == securities

      html = render(view)
      assert html =~ "strategy configuration"
      assert html =~ "Several existing securities share this identifier"
      refute html =~ "No decision needed"
      assert has_element?(view, "#pp-import-confirm[disabled]")

      hint = view |> element("#import-missing-hint") |> render()
      assert hint =~ "security: Ambiguous Fund"
      assert hint =~ "security: Twin Share"
    end

    # Acceptance criteria (#923 review round):
    # - A security the ladder would create, whose bookings are all imported,
    #   is not counted among the new securities: the apply never reaches it,
    #   so it creates nothing.
    test "a security whose bookings are all imported is not counted as new", %{conn: conn} do
      portfolio = setup_portfolio()
      rows = [ambiguous_purchase("2024-04-01")]
      apply_auto!(portfolio, rows)

      [imported] = Portfolixir.Catalog.list_securities()

      {:ok, _} =
        Portfolixir.Catalog.update_security(Portfolixir.Actor.owner_ui(), imported, %{
          name: "Renamed Fund",
          wkn: "AMB999"
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      summary = view |> element("details[data-role='plain-creates'] summary") |> render()
      assert summary =~ "0 new securities will be created"
      refute summary =~ "1 new security will be created"
      refute has_element?(view, "#pp-import-confirm[disabled]")
    end

    # Acceptance criteria (#923, board 09 ③ in German):
    # - The row reads "2 Buchungen bereits importiert · nichts anzulegen" and
    #   "Keine Entscheidung nötig: …".
    test "the all-imported security row reads as the board draws it, in German", %{conn: conn} do
      portfolio = setup_portfolio()
      rows = [ambiguous_purchase("2024-04-01"), ambiguous_purchase("2024-04-02")]
      apply_auto!(portfolio, rows)
      _twin = create_security!(%{name: "Share Class B", wkn: "AMB001"})

      conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      count = view |> element("[data-role='security-decision'] [data-role='mapping-count']")
      assert render(count) =~ ~r/2 Buchungen bereits importiert · <b>nichts anzulegen<\/b>/

      assert view
             |> element("[data-role='security-decision'] [data-role='mapping-basis']")
             |> render() =~
               "Keine Entscheidung nötig: Der Import bucht für dieses Wertpapier nichts. " <>
                 "Ein hier erfasster ISIN-Wechsel wird trotzdem wirksam."
    end

    # Acceptance criteria (#923):
    # - With one booking of the ambiguous security imported and one new, the
    #   row keeps today's rule: the decision text, no basis line, Confirm
    #   disabled and the security named in the still-to-map hint.
    test "an ambiguous identifier with one new booking still requires a decision", %{conn: conn} do
      portfolio = setup_portfolio()
      apply_auto!(portfolio, [ambiguous_purchase("2024-04-01")])
      _twin = create_security!(%{name: "Share Class B", wkn: "AMB001"})

      rows = [ambiguous_purchase("2024-04-01"), ambiguous_purchase("2024-04-02")]

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "grown.json", pp_json(rows), "application/json")

      row = view |> element("[data-role='security-decision']") |> render()
      assert row =~ "Several existing securities share this identifier"
      refute row =~ "No decision needed"
      assert has_element?(view, "#pp-import-confirm[disabled]")
      assert view |> element("#import-missing-hint") |> render() =~ "security: Ambiguous Fund"
    end

    # User story (#923; ADR-0050 §3):
    # As the operator re-importing a file whose security changed its ISIN,
    # I want an ISIN change I record on a row needing no decision to be
    # carried out,
    # so that the change is not dropped because every booking is imported.
    #
    # Acceptance criteria:
    # - The row needs no decision, and its select still offers the existing
    #   security with the ISIN-change box.
    # - Confirming with that choice records the ISIN change and books nothing.
    test "an ISIN change chosen on an all-imported security row is carried out", %{conn: conn} do
      portfolio = setup_portfolio()
      existing = create_security!(%{name: "Example Fund", isin: "DE000OLD0006"})

      rows = [
        Map.put(
          ambiguous_purchase("2024-04-01"),
          "security",
          %{"name" => "Example Fund", "isin" => "DE000NEW0003", "currency" => "EUR"}
        )
      ]

      {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(pp_json(rows))
      [res] = Portfolixir.Imports.resolve_securities(preview).resolutions
      assert %{status: :needs_decision, conflict: %{type: :identifier_veto}} = res

      {:ok, %{created_transactions: 1}} =
        Portfolixir.Imports.apply(preview, %{
          portfolio_id: portfolio.id,
          security_mappings: %{res.key => {:existing, existing.id}}
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      assert view |> element("[data-role='security-decision']") |> render() =~
               "nothing to create"

      refute has_element?(view, "#pp-import-confirm[disabled]")

      view
      |> element("form#pp-import-apply")
      |> render_change(%{
        "security" => %{
          res.key => %{"choice" => "existing:#{existing.id}", "record_isin_change" => "true"}
        }
      })

      assert has_element?(
               view,
               ~s([data-role='security-decision'] input[type="checkbox"][name="security[#{res.key}][record_isin_change]"][checked])
             )

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"

      updated = Portfolixir.Catalog.get_security!(existing.id)
      assert updated.isin == "DE000NEW0003"

      assert [%{former_isin: "DE000OLD0006"}] =
               Portfolixir.Catalog.list_identifier_aliases(updated)
    end

    # User story (#923):
    # As the operator re-importing a file whose security would strand
    # configuration if created, but whose bookings are all imported,
    # I want the row to need no acknowledgment,
    # so that a creation the import would never make does not hold it.
    #
    # Acceptance criteria:
    # - The row needs no decision and shows no acknowledgment box; Confirm is
    #   enabled with "+ Create new" still selected.
    # - Confirming creates no security and books nothing.
    test "a config-at-risk row whose bookings are all imported needs no acknowledgment", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      at_risk = create_security!(%{name: "Ambiguous Fund", currency_code: "USD"})
      attach_assignment!(at_risk)
      placeholder = create_security!(%{name: "Placeholder Fund"})

      rows = [ambiguous_purchase("2024-04-01")]
      {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(pp_json(rows))
      [res] = Portfolixir.Imports.resolve_securities(preview).resolutions
      assert res.status == :config_at_risk

      {:ok, %{created_transactions: 1}} =
        Portfolixir.Imports.apply(preview, %{
          portfolio_id: portfolio.id,
          security_mappings: %{res.key => {:existing, placeholder.id}}
        })

      securities = Portfolixir.Catalog.count_securities()

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      row = view |> element("[data-role='security-decision']") |> render()
      assert row =~ "nothing to create"
      assert row =~ "No decision needed"
      refute row =~ "strategy configuration"
      refute has_element?(view, ~s(input[name="security[#{res.key}][ack]"]))

      # H45, Q1 B: the choice rides as the row's hidden input; the row says
      # nothing is created and offers the remap only on ask.
      assert has_element?(
               view,
               ~s(input[type="hidden"][name="security[#{res.key}][choice]"][value="create"])
             )

      refute row =~ "Created as new"

      refute has_element?(view, "#pp-import-confirm[disabled]")

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"
      assert Portfolixir.Catalog.count_securities() == securities
    end

    test "the pre-apply inverse check lists configured securities the import misses",
         %{conn: conn} do
      portfolio = setup_portfolio()
      leftover = create_security!(%{name: "Leftover AG", isin: "DE000LEFT003"})
      attach_assignment!(leftover)

      {:ok, cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: "Cash",
          currency_code: "EUR"
        })

      {:ok, depot} =
        Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: "Depot"
        })

      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          type: "buy",
          date: ~D[2024-01-02],
          currency_code: "EUR",
          security_id: leftover.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          quantity: Decimal.new("1"),
          price: Decimal.new("10"),
          gross_amount: Decimal.new("10")
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      html = render(view)
      assert has_element?(view, "#import-unmatched-config")
      assert html =~ "Leftover AG"
      assert html =~ "record the ISIN change"
      # The guidance must also reach the ISIN-less case (crypto), where
      # recording an ISIN change is impossible: rename in-app or remap.
      assert html =~ "rename"
      assert html =~ "remap"
    end

    # User story (#1130, Sprint 21 γ7; board ux-design-2026-10-09/07-imports
    # ⑤): As the operator whose file misses securities that carry strategy
    # configuration, I want that finding as an attention data note with its
    # word and glyph, each security a link to its page, so that it reads as
    # a finding like the page's other notes and the accent banner UX-DR17
    # retired is gone from the page and from the stylesheet.
    #
    # Acceptance criteria:
    # - `#import-unmatched-config` is ONE `attention` data note
    #   (`data-role="unmatched-config"`): the severity word, the heading
    #   "Configured securities this import does not touch", the remedy
    #   sentence and the list, the strings unchanged.
    # - Each listed security links to its page, its ISIN beside it.
    # - Nothing on the page and nothing in `app.css` carries
    #   `.import-warning-box`; under 560 px the note joins the ONE selector
    #   list of notes that carry a list.
    test "the leftover-configuration list is an attention data note linking each security",
         %{conn: conn} do
      portfolio = setup_portfolio()
      leftover = create_security!(%{name: "Leftover AG", isin: "DE000LEFT003"})
      attach_assignment!(leftover)

      {:ok, cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: "Cash",
          currency_code: "EUR"
        })

      {:ok, depot} =
        Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: "Depot"
        })

      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          type: "buy",
          date: ~D[2024-01-02],
          currency_code: "EUR",
          security_id: leftover.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          quantity: Decimal.new("1"),
          price: Decimal.new("10"),
          gross_amount: Decimal.new("10")
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      note =
        "#import-unmatched-config.data-note.data-note--attention[data-role='unmatched-config']"

      assert has_element?(view, note <> " .data-note__word", "Attention")

      assert has_element?(
               view,
               note <> " .data-note__body h3",
               "Configured securities this import does not touch"
             )

      assert has_element?(view, note <> " .data-note__body p", "record the ISIN change")

      assert view |> element(note <> " li") |> render() |> Floki.parse_fragment!() |> Floki.text() =~
               "Leftover AG · DE000LEFT003"

      assert has_element?(view, note <> " li a[href='/securities/#{leftover.id}']", "Leftover AG")

      refute render(view) =~ "import-warning-box"

      css = File.read!("priv/static/app.css")
      refute css =~ ".import-warning-box"

      [_, phone] = String.split(css, "/* ②b A note that carries a list", parts: 2)
      [wrap_list | _] = String.split(phone, "{", parts: 2)
      assert wrap_list =~ ~s([data-role="unmatched-config"])
    end

    # User story (2026-07-29, issue #607):
    # As a maintainer importing a small file that adds a few bookings,
    # I want the leftover-configuration check to stay quiet and say why,
    # so that the panel does not bury a real rename under every other
    # configured security in the portfolio.
    #
    # Acceptance criteria:
    # - An incremental file renders no leftover panel.
    # - It renders the reason instead of nothing at all.
    test "an incremental file skips the leftover check and says so", %{conn: conn} do
      portfolio = setup_portfolio()

      # Six transacted, configured securities the sample file does not touch:
      # below half coverage AND above the noise floor, so the check is skipped.
      for index <- 1..6 do
        security = create_security!(%{name: "Configured #{index} AG", isin: "DE000CFG00#{index}"})
        attach_assignment!(security)
        transact!(portfolio, security, index)
      end

      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      html = render(view)

      refute has_element?(view, "#import-unmatched-config")
      assert has_element?(view, "#import-unmatched-config-skipped")
      assert html =~ "incremental import rather than a full re-export"
      # The panel's own heading is what must be absent; the security names
      # still appear in the remap dropdowns, which is unrelated.
      refute html =~ "Configured securities this import does not touch"
    end

    # User story (2026-07-29, issue #609):
    # As a maintainer importing an export in which a security was renamed,
    # I want the matched preview row to say the file calls it something else,
    # so that the rename is visible even though the import never renames my
    # stored master data (ADR-0029 §2).
    #
    # Acceptance criteria:
    # - The matched row notes the file's name and says the stored one is kept.
    # - The stored security is unchanged.
    test "a matched row notes a name that differs in the file", %{conn: conn} do
      _portfolio = setup_portfolio()
      stored = create_security!(%{name: "Renamed Long Ago AG", isin: "USEXMPL10014"})

      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      html = render(view)

      assert html =~ "file name: Arbolia Inc.; stored name kept"
      assert Portfolixir.Catalog.get_security(stored.id).name == "Renamed Long Ago AG"
    end

    defp transact!(portfolio, security, index) do
      {:ok, cash} =
        Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          name: "Cash #{index}",
          currency_code: "EUR"
        })

      {:ok, depot} =
        Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: "Depot #{index}"
        })

      {:ok, _} =
        Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          type: "buy",
          date: ~D[2024-01-02],
          currency_code: "EUR",
          security_id: security.id,
          securities_account_id: depot.id,
          cash_account_id: cash.id,
          quantity: Decimal.new("1"),
          price: Decimal.new("10"),
          gross_amount: Decimal.new("10")
        })
    end

    # The second file row's ISIN DE000COLL006 selects one stored security and
    # its WKN AMB001 another, so the user must decide; the first row matches
    # the stored ISIN. The user then deliberately forces the second row to
    # create with that ISIN, which collides on the unique ISIN index and makes
    # the applier return {:security_create_failed, changeset}. (Before #1203
    # the first row created the ISIN and two stored securities shared the
    # WKN; the preview now resolves the second row onto the first row's
    # creation, as the apply does, so it asks for no decision there.)
    defp force_duplicate_isin_create(conn) do
      _portfolio = setup_portfolio()
      _a = create_security!(%{name: "Share Class A", isin: "DE000COLL006"})
      _b = create_security!(%{name: "Share Class B", wkn: "AMB001"})

      {:ok, view, _html} = live(conn, "/imports")

      upload_payload(
        view,
        "duplicate_isin_create.json",
        fixture!("duplicate_isin_create.json"),
        "application/json"
      )

      decision_key =
        resolution_key!("duplicate_isin_create.json", &(&1.status == :needs_decision))

      mapping = %{
        "cash" => %{"Test-Cash" => "create:Test-Cash"},
        "depot" => %{
          "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"}
        },
        "security" => %{decision_key => %{"choice" => "create"}}
      }

      view |> element("form#pp-import-apply") |> render_change(keyed(mapping))
      view |> element("form#pp-import-apply") |> render_submit(keyed(mapping))

      {view, render_async(view, 1_000)}
    end

    test "a failed security creation surfaces a friendly per-field message, not a raw tuple",
         %{conn: conn} do
      {view, html} = force_duplicate_isin_create(conn)

      # The friendly message names the offending field by its label (board
      # ux-design-2026-10-04/09-import-correction, found while drawing: an
      # insert rejection printed the changeset key `isin`); the raw tuple
      # leaks neither the tag nor an inspected struct.
      error = view |> element("p.alert-error[role='alert']") |> render()
      assert error =~ "Creating the security failed: ISIN has already been taken"
      refute error =~ "isin"
      refute html =~ "security_create_failed"
      refute html =~ "Ecto.Changeset"
    end

    # The review round: the label and the rule both in the page's language.
    test "a failed security creation reads in German, label and rule alike", %{conn: conn} do
      conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
      {view, _html} = force_duplicate_isin_create(conn)

      error = view |> element("p.alert-error[role='alert']") |> render()
      assert error =~ "Anlegen des Wertpapiers fehlgeschlagen: ISIN ist bereits vergeben"
    end

    test "remapping onto an existing security can record the ISIN change end-to-end",
         %{conn: conn} do
      _portfolio = setup_portfolio()
      acme = create_security!(%{name: "Acme AG", isin: "DE000ACME016", wkn: "ACM111"})

      {:ok, view, _html} = live(conn, "/imports")

      upload_payload(
        view,
        "wrong_ordering_new_identity.json",
        fixture!("wrong_ordering_new_identity.json"),
        "application/json"
      )

      assert has_element?(view, "[data-role='security-decision']")
      assert has_element?(view, "#pp-import-confirm[disabled]")

      key = resolution_key!("wrong_ordering_new_identity.json", &(&1.status == :needs_decision))

      view
      |> element("form#pp-import-apply")
      |> render_change(%{"security" => %{key => %{"choice" => "existing:#{acme.id}"}}})

      # The remap's entry ISIN differs from the security's current ISIN: the
      # record-as-ISIN-change offer appears (override durability).
      assert has_element?(
               view,
               "input[type='checkbox'][name=\"security[#{key}][record_isin_change]\"]"
             )

      view
      |> element("form#pp-import-apply")
      |> render_submit(%{
        "security" => %{
          key => %{"choice" => "existing:#{acme.id}", "record_isin_change" => "true"}
        }
      })

      html = render_async(view, 1_000)
      assert html =~ "Import complete"

      updated = Portfolixir.Catalog.get_security!(acme.id)
      assert updated.isin == "DE000ACME115"
      assert [alias_row] = Portfolixir.Catalog.list_identifier_aliases(updated)
      assert alias_row.former_isin == "DE000ACME016"

      assert [transaction] = Ledger.list_transactions()
      assert transaction.security_id == acme.id
    end
  end

  # E25 S5 (F42): the page addresses cash and depot rows by an opaque key;
  # these tests name the rows by their file name and translate here.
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

    upload_payload(
      view,
      "zero_amount_tax.json",
      File.read!(Path.join(@fixtures, "zero_amount_tax.json")),
      "application/json"
    )

    assert view |> element(".import-stats") |> render() =~
             ~s(<span class="label">#{soft}</span>)

    submit_params = %{
      "cash" => %{"Cash" => "create:Cash"},
      "depot" => %{"Depot" => %{"target" => "create:Depot", "cash" => "pp:Cash"}}
    }

    view |> element("form#pp-import-apply") |> render_change(keyed(submit_params))
    view |> element("form#pp-import-apply") |> render_submit(keyed(submit_params))
    done_html = render_async(view, 1_000)

    assert done_html =~ "Import abgeschlossen"
    assert done_html =~ ~s(<span class="label">#{soft}</span>)

    {:ok, _view, accounts_html} = live(conn, "/portfolios?locale=de")
    refute accounts_html =~ "\u00AD"

    {:ok, view, _html} = live(conn, "/imports?locale=en")

    upload_payload(
      view,
      "zero_amount_tax.json",
      File.read!(Path.join(@fixtures, "zero_amount_tax.json")),
      "application/json"
    )

    assert view |> element(".import-stats") |> render() =~
             ~s(<span class="label">Cash accounts</span>)
  end

  defp row_key(kind, name), do: Mapping.row_key(kind, name)

  defp keyed(%{} = params) do
    params
    |> key_rows("cash", "cash")
    |> key_rows("depot", "depot")
    |> Map.update("remember", nil, fn
      %{} = remember -> remember |> key_rows("cash", "cash") |> key_rows("depot", "depot")
      other -> other
    end)
    |> Enum.reject(fn {_field, value} -> is_nil(value) end)
    |> Map.new()
  end

  defp key_rows(params, field, kind) do
    case Map.get(params, field) do
      %{} = rows ->
        Map.put(params, field, Map.new(rows, fn {name, v} -> {row_key(kind, name), v} end))

      _other ->
        params
    end
  end

  defp setup_portfolio do
    {:ok, p} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    p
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

  # User story (#769):
  # As an operator who drops the same export twice,
  # I want the second run to list the rows it skipped in the page's own words,
  # so that "already booked" is a sentence in my language, not an internal reason.
  #
  # Acceptance criteria:
  # - The result stage lists every skipped row with a translated reason.
  test "the second import of one file lists the skipped rows in words", %{conn: conn} do
    mapping = %{
      "cash" => %{"Test-Cash" => "create:Test-Cash", "Test-Cash-2" => "create:Test-Cash-2"},
      "depot" => %{
        "Test-Depot" => %{"target" => "create:Test-Depot", "cash" => "pp:Test-Cash"},
        "Test-Depot-2" => %{"target" => "create:Test-Depot-2", "cash" => "pp:Test-Cash"}
      }
    }

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)
    view |> element("form#pp-import-apply") |> render_submit(keyed(mapping))
    assert render_async(view, 1_000) =~ "Created transactions: 13"

    {:ok, view, _html} = live(conn, "/imports")
    upload_sample(view)
    view |> element("form#pp-import-apply") |> render_change(keyed(mapping))
    html = view |> element("form#pp-import-apply") |> render_submit()
    html = if html =~ "Import complete", do: html, else: render_async(view, 1_000)

    assert html =~ "Skipped 13 records already booked:"

    assert html =~
             ~r/<b>13<\/b>\s*·\s*an identical row was imported before \(stored content hash\)/

    assert html =~ "Entry 1: Buy 2024-01-15"
    refute html =~ "already booked: an"
  end

  # User story (ADR-0050 §5, #884):
  # As an operator whose two Portfolio Performance accounts map onto one
  # account,
  # I want a transfer between them skipped and listed on the result,
  # so that one void row never aborts the whole import and the skip is not
  # silent.
  #
  # Acceptance criteria:
  # - The import completes and books the other rows.
  # - The result lists the internal transfer with its row, kind, date and the
  #   two file names.
  test "the result lists an internal transfer instead of failing", %{conn: conn} do
    portfolio = setup_portfolio()

    {:ok, main} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Main account",
        currency_code: "EUR"
      })

    body =
      pp_json([
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "100.00"},
        %{
          "type" => "CASH_TRANSFER",
          "account" => "Giro",
          "otherAccount" => "Tagesgeld",
          "date" => "2025-02-01",
          "amount" => "40.00"
        }
      ])

    {:ok, view, _html} = live(conn, "/imports")
    upload_payload(view, "transfer.json", body, "application/json")

    view
    |> element("form#pp-import-apply")
    |> render_submit(
      keyed(%{
        "cash" => %{"Giro" => "existing:#{main.id}", "Tagesgeld" => "existing:#{main.id}"}
      })
    )

    html = render_async(view, 1_000)

    assert html =~ "Import complete"
    assert html =~ "Created transactions: 1"
    assert has_element?(view, "[data-role='internal-transfers']")
    assert html =~ "Skipped one internal transfer: both sides lead to the same account or depot."
    assert html =~ "Entry 2: Cash transfer 2025-02-01 · Giro → Tagesgeld"
  end

  # User story (Sprint 19 PR γ U3; board 05, found while drawing 3 — the
  # import result lists):
  # As a German-speaking operator reading an import's result,
  # I want a skipped row's date as DD.MM.YYYY,
  # so that the result reads its dates the way the rest of the page does.
  #
  # Acceptance criteria:
  # - The internal transfer's line reads its day "01.02.2025".
  test "the German result names a skipped transfer's day as DD.MM.YYYY", %{conn: conn} do
    portfolio = setup_portfolio()

    {:ok, main} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Main account",
        currency_code: "EUR"
      })

    body =
      pp_json([
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "100.00"},
        %{
          "type" => "CASH_TRANSFER",
          "account" => "Giro",
          "otherAccount" => "Tagesgeld",
          "date" => "2025-02-01",
          "amount" => "40.00"
        }
      ])

    {:ok, view, _html} = live(conn, "/imports?locale=de")
    upload_payload(view, "transfer.json", body, "application/json")

    view
    |> element("form#pp-import-apply")
    |> render_submit(
      keyed(%{
        "cash" => %{"Giro" => "existing:#{main.id}", "Tagesgeld" => "existing:#{main.id}"}
      })
    )

    render_async(view, 1_000)

    list = view |> element("[data-role='internal-transfers']") |> render()
    assert list =~ "01.02.2025 · Giro → Tagesgeld"
    refute list =~ "2025-02-01"
  end

  # User story (ADR-0050 §3, #884):
  # As a German-speaking operator re-importing an export after a merge removed
  # one of its rows,
  # I want the result to say in my language why that row was skipped,
  # so that a row a merge removed is never mistaken for a lost booking.
  #
  # Acceptance criteria:
  # - The row whose content hash a merge retired is listed among the records
  #   already booked, with the retired-hash reason in German.
  test "a row a merge removed is named as such, in German", %{conn: conn} do
    portfolio = setup_portfolio()

    body =
      pp_json([
        %{
          "type" => "CASH_TRANSFER",
          "account" => "Savings (old)",
          "otherAccount" => "Savings",
          "date" => "2025-02-01",
          "amount" => "250.00"
        }
      ])

    {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(body)

    {:ok, _} =
      Portfolixir.Imports.apply(preview, %{
        cash_accounts: %{
          "Savings (old)" => {:create, "Savings (old)"},
          "Savings" => {:create, "Savings"}
        },
        depots: %{}
      })

    [transfer] = Ledger.list_transactions()
    {:ok, _} = Ledger.delete_transaction(Portfolixir.Actor.owner_ui(), transfer)

    {:ok, record} =
      Portfolixir.Lifecycle.record_merge(Portfolixir.Actor.owner_ui(), %{
        kind: "cash_account",
        source_id: transfer.cash_account_id,
        target_id: transfer.counter_cash_account_id,
        portfolio_id: portfolio.id,
        source_snapshot: %{"name" => "Savings (old)"},
        manifest: %{},
        plan_digest: "sha256:synthetic-plan"
      })

    {:ok, _} =
      Portfolixir.Lifecycle.retire_import_hash(Portfolixir.Actor.owner_ui(), %{
        import_hash: transfer.import_hash,
        former_transaction_id: transfer.id,
        merge_record_id: record.id,
        reason: "internal_transfer"
      })

    conn = put_req_header(conn, "accept-language", "de-DE,de;q=0.9")
    {:ok, view, _html} = live(conn, "/imports")
    upload_payload(view, "transfer.json", body, "application/json")
    html = view |> element("form#pp-import-apply") |> render_submit()
    html = if html =~ "Import abgeschlossen", do: html, else: render_async(view, 1_000)

    assert html =~ "Ein bereits gebuchter Datensatz übersprungen:"

    assert html =~
             ~r/<b>1<\/b>\s*·\s*eine Zeile mit diesem Inhalt wurde bei einer Zusammenführung entfernt \(stillgelegter Inhalts-Hash\)/

    # The row's day reads the page's language (Sprint 19 U3, board 05).
    assert html =~ "Eintrag 1: Umbuchung 01.02.2025 · 250,00 EUR · Savings (old) → Savings"
    assert has_element?(view, "[data-role='duplicate-group'][data-layer='retired'][open]")
  end

  describe "former names in the mapping step (ADR-0050 §4, §10; L2, #884)" do
    # User story:
    # As the operator re-importing after renaming an imported account,
    # I want the preview to prefill the renamed account for the old name,
    # so that the import books there instead of creating the old name again.
    #
    # Acceptance criteria:
    # - The file's old name is prefilled with the renamed account.
    # - Confirming books the new row there and creates no account.
    test "the preview prefills a renamed account by its former name", %{conn: conn} do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")

      {:ok, main} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Giro",
            "date" => "2025-01-02",
            "amount" => "100.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "renamed.json", body, "application/json")

      assert has_element?(
               view,
               ~s(select[name="cash[#{row_key("cash", "Giro")}]"] option[value="existing:#{main.id}"][selected])
             )

      view |> element("form#pp-import-apply") |> render_submit()
      html = render_async(view, 1_000)

      assert html =~ "Created transactions: 1"
      assert Portfolios.count_cash_accounts() == 1
      assert [%{cash_account_id: cash_id}] = Ledger.list_transactions()
      assert cash_id == main.id
    end

    # User story:
    # As the operator with two accounts of one name from before the name
    # guard,
    # I want the preview to leave that name undecided and hold the import,
    # so that no row books onto whichever account happens to be read last.
    #
    # Acceptance criteria:
    # - The name's select offers "Decide…", selected, and prefills nothing.
    # - Confirm is disabled and the hint names the cash account.
    test "an ambiguous name is not prefilled and holds the import", %{conn: conn} do
      portfolio = setup_portfolio()
      legacy_cash_account!(portfolio, "Giro")
      legacy_cash_account!(portfolio, "Giro")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Giro",
            "date" => "2025-01-02",
            "amount" => "100.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "ambiguous.json", body, "application/json")

      assert has_element?(
               view,
               ~s(select[name="cash[#{row_key("cash", "Giro")}]"] option[value=""][selected])
             )

      assert has_element?(view, "#pp-import-confirm[disabled]")
      assert view |> element("#import-missing-hint") |> render() =~ "cash account: Giro"
    end

    # User story:
    # As the operator mapping an export's account onto one of mine under
    # another name,
    # I want the mapping remembered by default,
    # so that the next import prefills it by itself.
    #
    # Acceptance criteria:
    # - Confirming a remap onto a differently named account leaves the file
    #   name as a former name of that account.
    # - A remap submitted with remember false is not remembered.
    test "a manual remap is remembered by default, and not when switched off", %{conn: conn} do
      portfolio = setup_portfolio()
      broker = cash_account!(portfolio, "Broker EUR")
      second = cash_account!(portfolio, "Second EUR")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Cash EUR",
            "date" => "2025-01-02",
            "amount" => "100.00"
          },
          %{"type" => "DEPOSIT", "account" => "Other", "date" => "2025-01-03", "amount" => "5.00"}
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "remap.json", body, "application/json")

      view
      |> element("form#pp-import-apply")
      |> render_submit(
        keyed(%{
          "cash" => %{"Cash EUR" => "existing:#{broker.id}", "Other" => "existing:#{second.id}"},
          "remember" => %{"cash" => %{"Other" => "false"}}
        })
      )

      assert render_async(view, 1_000) =~ "Created transactions: 2"

      assert Repo.get!(Portfolixir.Portfolios.CashAccount, broker.id).former_names == [
               "Cash EUR"
             ]

      assert Repo.get!(Portfolixir.Portfolios.CashAccount, second.id).former_names == []
    end

    # User story:
    # As the operator mapping an export's account onto another of my accounts
    # while its name is the former name of a third,
    # I want the preview to say, before I confirm, that remembering moves the
    # name, and the import to move it unless I untick "remember",
    # so that a remembered remap never re-routes an old export silently
    # (ADR-0050 §4: "remembering moves it to Y, and the preview says so
    # before the import is applied"; board 04, note 3).
    #
    # Acceptance criteria:
    # - The changed row states that the name becomes a former name of the
    #   chosen account and is then no longer one of the account that has it.
    # - Confirming books the row on the chosen account and moves the name.
    # - The result says where the name moved from.
    # - Unticked, the name stays where it is.
    test "a remap that moves another account's former name says so, and moves it", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")

      {:ok, main} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      household = cash_account!(portfolio, "Household")

      body =
        pp_json([
          %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "10.00"}
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "move.json", body, "application/json")

      view
      |> element("form#pp-import-apply")
      |> render_change(keyed(%{"cash" => %{"Giro" => "existing:#{household.id}"}}))

      remember = view |> element(row("cash", "Giro") <> " [data-role='mapping-remember']")

      assert render(remember) =~
               "“Giro” becomes a former name of Household and is then no longer a former name of Main account."

      assert has_element?(
               view,
               row("cash", "Giro") <>
                 ~s( input[type="checkbox"][name="remember[cash][#{row_key("cash", "Giro")}]"][checked])
             )

      view |> element("form#pp-import-apply") |> render_submit()
      html = render_async(view, 1_000)

      assert html =~ "Created transactions: 1"
      assert [%{cash_account_id: cash_id}] = Ledger.list_transactions()
      assert cash_id == household.id

      # The names sit in <bdi> since #968 (pick H8.8); the words read as before.
      assert view
             |> element("[data-role='remembered-names']")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.text() =~
               "“Giro” is now a former name of Household and no longer of Main account."

      assert Repo.get!(Portfolixir.Portfolios.CashAccount, main.id).former_names == []
      assert Repo.get!(Portfolixir.Portfolios.CashAccount, household.id).former_names == ["Giro"]
    end

    test "unticked, a remap leaves another account's former name where it is", %{conn: conn} do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")

      {:ok, main} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      household = cash_account!(portfolio, "Household")

      body =
        pp_json([
          %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "10.00"}
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "move.json", body, "application/json")

      params =
        keyed(%{
          "cash" => %{"Giro" => "existing:#{household.id}"},
          "remember" => %{"cash" => %{"Giro" => "false"}}
        })

      view |> element("form#pp-import-apply") |> render_change(params)

      assert view |> element(row("cash", "Giro") <> " [data-role='mapping-remember']") |> render() =~
               "Holds for this import only. A future import suggests “Main account” again."

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 1"
      refute has_element?(view, "[data-role='remembered-names']")

      assert Repo.get!(Portfolixir.Portfolios.CashAccount, main.id).former_names == ["Giro"]
      assert Repo.get!(Portfolixir.Portfolios.CashAccount, household.id).former_names == []
    end

    # User story:
    # As the agent that removed an account's former name while the operator
    # had an import preview open,
    # I want confirming that preview not to write the name back,
    # so that the removal holds: a prefilled choice is the preview's, not a
    # remap the operator made.
    #
    # Acceptance criteria:
    # - Confirming the unchanged prefill books the row as shown.
    # - The removed former name is not written back.
    test "an unchanged prefill is never remembered, so a removal made meanwhile holds", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")

      {:ok, main} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      body =
        pp_json([
          %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "10.00"}
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "prefill.json", body, "application/json")

      assert has_element?(
               view,
               ~s(select[name="cash[#{row_key("cash", "Giro")}]"] option[value="existing:#{main.id}"][selected])
             )

      {:ok, _} =
        AccountNames.remove_former_name(
          Portfolixir.Actor.api_token_rw("synthetic-agent"),
          main,
          "Giro"
        )

      view |> element("form#pp-import-apply") |> render_submit()

      assert render_async(view, 1_000) =~ "Created transactions: 1"
      assert Repo.get!(Portfolixir.Portfolios.CashAccount, main.id).former_names == []
    end

    # User story:
    # As the operator whose preview sat open while its account was merged
    # away,
    # I want the confirm to stop, say why, and refresh the account mapping,
    # so that nothing books onto an account that is gone.
    #
    # Acceptance criteria:
    # - The apply writes nothing and the page names the cause.
    # - The account mapping is recomputed from the current accounts.
    test "a mapping that names an account merged away since is refreshed", %{conn: conn} do
      portfolio = setup_portfolio()
      old = cash_account!(portfolio, "Savings (old)")
      survivor = cash_account!(portfolio, "Savings")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Savings (old)",
            "date" => "2025-01-02",
            "amount" => "100.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "stale.json", body, "application/json")

      assert has_element?(
               view,
               ~s|select[name="cash[#{row_key("cash", "Savings (old)")}]"] option[value="existing:#{old.id}"][selected]|
             )

      {:ok, _} =
        Portfolixir.Lifecycle.record_merge(Portfolixir.Actor.owner_ui(), %{
          kind: "cash_account",
          source_id: old.id,
          target_id: survivor.id,
          portfolio_id: portfolio.id,
          source_snapshot: %{"name" => "Savings (old)"},
          manifest: %{},
          plan_digest: "sha256:synthetic-plan"
        })

      {:ok, _} = Portfolios.delete_cash_account(Portfolixir.Actor.owner_ui(), old)

      view |> element("form#pp-import-apply") |> render_submit()
      html = render_async(view, 1_000)

      assert html =~
               "An account mapped in this preview was merged or deleted since it was opened"

      assert Ledger.list_transactions() == []

      assert has_element?(
               view,
               ~s|select[name="cash[#{row_key("cash", "Savings (old)")}]"] option[value="create:Savings (old)"][selected]|
             )
    end
  end

  describe "what each mapping row says before the import (ADR-0050 §3, §4; L5b, boards 04 G4-A and 04b, #884)" do
    # User story:
    # As the operator re-importing a later export,
    # I want every account row to say how many of its bookings are already
    # imported and how many are new, and why it is prefilled when that is not
    # obvious,
    # so that I see what the import will do before I confirm it.
    #
    # Acceptance criteria:
    # - A row counts its already-imported bookings and its new ones; with none
    #   new it says there is nothing to create.
    # - A row prefilled through a former name says so, naming the account and
    #   the name.
    # - A whole file already imported says once, above the confirm, that the
    #   import creates nothing; the confirm stays enabled.
    test "counts per row, the former-name prefill, and a file with nothing new", %{conn: conn} do
      portfolio = setup_portfolio()

      rows = [
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "100.00"},
        %{
          "type" => "DEPOSIT",
          "account" => "Tagesgeld",
          "date" => "2025-01-03",
          "amount" => "50.00"
        }
      ]

      apply_auto!(portfolio, rows)
      giro = Repo.get_by!(Portfolixir.Portfolios.CashAccount, name: "Giro")

      {:ok, _} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      newer =
        rows ++
          [
            %{
              "type" => "DEPOSIT",
              "account" => "Giro",
              "date" => "2025-02-01",
              "amount" => "25.00"
            }
          ]

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "newer.json", pp_json(newer), "application/json")

      assert view |> element(row("cash", "Giro") <> " [data-role='mapping-count']") |> render() =~
               ~r/1 booking already imported\s*·\s*<b>1 new<\/b>/

      assert view
             |> element(row("cash", "Tagesgeld") <> " [data-role='mapping-count']")
             |> render() =~
               ~r/1 booking already imported\s*·\s*<b>nothing to create<\/b>/

      assert view |> element(row("cash", "Giro") <> " [data-role='mapping-basis']") |> render() =~
               "matched by a former name — Main account, formerly “Giro”"

      refute has_element?(view, row("cash", "Tagesgeld") <> " [data-role='mapping-basis']")
      refute has_element?(view, "[data-role='nothing-to-import']")

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "same.json", pp_json(rows), "application/json")

      assert view |> element("[data-role='nothing-to-import']") |> render() =~
               "All 2 entries are already imported. The import creates nothing: no booking, no account, no depot, no security."

      refute has_element?(view, "#pp-import-confirm[disabled]")
    end

    # User story:
    # As the operator re-importing a re-saved export after merging two of
    # its accounts,
    # I want each row to say that its bookings are already there and that the
    # transfer between the two is dropped, even though no content hash
    # matches,
    # so that the preview says what the import will do: create nothing.
    #
    # Acceptance criteria (review finding F2; board 04's count segments):
    # - The merged-away name's row reads "1 booking already imported · 1
    #   internal transfer dropped · nothing to create".
    # - The file says once, above the confirm, that the import creates
    #   nothing, naming the dropped transfer; confirming creates nothing.
    test "after a merge, a drifted re-export counts nothing new and names the dropped transfer",
         %{conn: conn} do
      portfolio = setup_portfolio()

      rows = fn digits ->
        [
          %{
            "type" => "DEPOSIT",
            "account" => "Giro",
            "date" => "2025-01-02",
            "amount" => digits.giro
          },
          %{
            "type" => "DEPOSIT",
            "account" => "Tagesgeld",
            "date" => "2025-01-03",
            "amount" => digits.tagesgeld
          },
          %{
            "type" => "CASH_TRANSFER",
            "account" => "Giro",
            "otherAccount" => "Tagesgeld",
            "date" => "2025-02-01",
            "amount" => digits.transfer
          }
        ]
      end

      apply_auto!(portfolio, rows.(%{giro: "100.00", tagesgeld: "50.00", transfer: "20.00"}))
      giro = Repo.get_by!(Portfolixir.Portfolios.CashAccount, name: "Giro")
      tagesgeld = Repo.get_by!(Portfolixir.Portfolios.CashAccount, name: "Tagesgeld")

      {:ok, merge} = Portfolixir.Lifecycle.preview_cash_merge(tagesgeld.id, giro.id)

      {:ok, _record, :applied} =
        Portfolixir.Lifecycle.merge_cash_account(
          Portfolixir.Actor.owner_ui(),
          tagesgeld.id,
          giro.id,
          %{
            plan_digest: merge.plan_digest
          }
        )

      drifted = rows.(%{giro: "100.0", tagesgeld: "50.0", transfer: "20.0"})

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "resaved.json", pp_json(drifted), "application/json")

      assert view
             |> element(row("cash", "Tagesgeld") <> " [data-role='mapping-count']")
             |> render() =~
               ~r/1 booking already imported\s*·\s*1 internal transfer dropped\s*·\s*<b>nothing to create<\/b>/

      assert view |> element("[data-role='nothing-to-import']") |> render() =~
               "2 entries are already imported. 1 internal transfer is dropped: both of its accounts are one account now. The import creates nothing"

      before = Portfolixir.Ledger.count_transactions()

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"
      assert Portfolixir.Ledger.count_transactions() == before
    end

    # User story:
    # As the operator whose export still names an account I once imported
    # under another account's name without remembering it,
    # I want the "+ Create new" row to say that nothing is created when all
    # its bookings are already there,
    # so that a prefill of "create" does not read as a new account.
    #
    # Acceptance criteria:
    # - A row with no new booking prefilled "+ Create new" says the import
    #   books nothing under the name; confirming creates nothing. Since #1168
    #   (board ux-design-2026-10-07/01-import-preview ②) such a row shows no
    #   select: one line stands in its place, and the prefill rides along as a
    #   hidden input under the select's name.
    test "a create-new row with nothing new says it creates nothing", %{conn: conn} do
      portfolio = setup_portfolio()
      reserve = cash_account!(portfolio, "Reserve")

      rows = [
        %{
          "type" => "DEPOSIT",
          "account" => "Savings",
          "date" => "2025-01-02",
          "amount" => "10.00"
        }
      ]

      {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(pp_json(rows))

      {:ok, _} =
        Portfolixir.Imports.apply(preview, %{
          cash_accounts: %{"Savings" => {:existing, reserve.id}},
          depots: %{},
          remember: %{cash_accounts: %{"Savings" => false}}
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "savings.json", pp_json(rows), "application/json")

      assert has_element?(
               view,
               ~s(#{row("cash", "Savings")} input[type="hidden"][name="cash[#{row_key("cash", "Savings")}]"][value="create:Savings"])
             )

      refute has_element?(view, row("cash", "Savings") <> " select")

      assert view
             |> element(row("cash", "Savings") <> " [data-role='mapping-nothing-new']")
             |> render() =~ "No mapping needed: the import books nothing under this name."

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"
      assert Portfolios.count_cash_accounts() == 1
    end

    # User story:
    # As the operator remapping an export's account onto one of mine under
    # another name,
    # I want a "remember" box in exactly that row, ticked, saying what it
    # does, and saying what happens when I untick it,
    # so that each remap is decided where it is made (pick G4 = A).
    #
    # Acceptance criteria:
    # - No box while the prefill stands, or on a change to "+ Create new".
    # - A change onto a differently named account shows the box, ticked, with
    #   the name that becomes a former name of which account.
    # - Unticked, the line says the choice holds for this import only and
    #   what a future import suggests instead.
    # - The result names the remembered mapping.
    test "the remember box appears only on a changed prefill and says what it does", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      broker = cash_account!(portfolio, "Broker EUR")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Cash EUR",
            "date" => "2025-01-02",
            "amount" => "100.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "remap.json", body, "application/json")

      refute has_element?(view, "[data-role='mapping-remember']")

      assert view
             |> element(row("cash", "Cash EUR") <> " [data-role='mapping-count']")
             |> render() =~
               "<b>1 booking new</b>"

      form = element(view, "form#pp-import-apply")
      render_change(form, keyed(%{"cash" => %{"Cash EUR" => "existing:#{broker.id}"}}))

      remember = view |> element(row("cash", "Cash EUR") <> " [data-role='mapping-remember']")

      assert render(remember) =~
               "“Cash EUR” becomes a former name of Broker EUR; once a booking under the name has been imported, a future import maps the name by itself."

      assert has_element?(
               view,
               ~s(#{row("cash", "Cash EUR")} input[type="checkbox"][name="remember[cash][#{row_key("cash", "Cash EUR")}]"][checked])
             )

      render_change(form, keyed(%{"remember" => %{"cash" => %{"Cash EUR" => "false"}}}))

      assert render(remember) =~
               "Holds for this import only. A future import suggests “+ Create new: Cash EUR” again."

      refute has_element?(view, ~s(#{row("cash", "Cash EUR")} input[type="checkbox"][checked]))

      render_change(
        form,
        keyed(%{
          "cash" => %{"Cash EUR" => "create:Cash EUR"},
          "remember" => %{"cash" => %{"Cash EUR" => "true"}}
        })
      )

      refute has_element?(view, "[data-role='mapping-remember']")

      render_change(form, keyed(%{"cash" => %{"Cash EUR" => "existing:#{broker.id}"}}))
      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 1"

      assert view
             |> element("[data-role='remembered-names']")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.text() =~
               "“Cash EUR” is now a former name of Broker EUR."
    end

    # User story:
    # As the operator remapping a name that is still another account's live
    # name,
    # I want the row to say why it cannot be remembered and what would change
    # that,
    # so that the default never makes the import fail (ADR-0050 §4).
    #
    # Acceptance criteria:
    # - No box; the row says the name is already another account's name, the
    #   choice holds for this import only, and names the remedy.
    # - Confirming books the row on the chosen account and remembers nothing.
    test "a remap of another account's live name is not offered, and says why", %{conn: conn} do
      portfolio = setup_portfolio()
      _tagesgeld = cash_account!(portfolio, "Tagesgeld")
      reserve = cash_account!(portfolio, "Reserve")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Tagesgeld",
            "date" => "2025-01-02",
            "amount" => "10.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "live.json", body, "application/json")

      view
      |> element("form#pp-import-apply")
      |> render_change(keyed(%{"cash" => %{"Tagesgeld" => "existing:#{reserve.id}"}}))

      refute has_element?(view, "[data-role='mapping-remember']")

      note = view |> element(row("cash", "Tagesgeld") <> " [data-role='mapping-not-remembered']")

      assert render(note) =~
               "“Tagesgeld” is already the name of another account; the choice holds for this import only. Merging or renaming that account changes this:"

      assert has_element?(
               view,
               row("cash", "Tagesgeld") <>
                 " [data-role='mapping-not-remembered'] a[href='/portfolios']"
             )

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 1"
      assert [%{cash_account_id: cash_id}] = Ledger.list_transactions()
      assert cash_id == reserve.id
      assert Repo.get!(Portfolixir.Portfolios.CashAccount, reserve.id).former_names == []
    end

    # User story (#884 F1, F7; board 04b):
    # As the operator with two accounts of one name from before the name
    # guard,
    # I want each of them in the list told apart by what distinguishes it,
    # and "+ Create new" for that name shown as impossible with its reason,
    # so that I can pick the right one, and nothing I pick fails the import.
    #
    # Acceptance criteria:
    # - Same-named cash accounts carry their linked depot after a middle dot
    #   ("· at Depot 1"); a depot of a shared name carries its cash account.
    # - The ambiguous row's note names both, and why there is no prefill.
    # - "+ Create new" for the name is disabled, saying it is the name of two
    #   accounts; the confirm stays disabled until an account is chosen.
    test "same-named accounts are told apart, and creating that name is shown as impossible", %{
      conn: conn
    } do
      portfolio = setup_portfolio()
      first = legacy_cash_account!(portfolio, "Verrechnungskonto")
      second = legacy_cash_account!(portfolio, "Verrechnungskonto")
      depot!(portfolio, first, "Depot 1")
      depot!(portfolio, second, "Depot 2")
      legacy_depot!(portfolio, first, "Sparplan")
      legacy_depot!(portfolio, second, "Sparplan")

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Verrechnungskonto",
            "date" => "2025-01-02",
            "amount" => "10.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "twins.json", body, "application/json")

      select = ~s(select[name="cash[#{row_key("cash", "Verrechnungskonto")}]"])

      assert view |> element(select <> ~s( option[value="existing:#{first.id}"])) |> render() =~
               "Verrechnungskonto · at Depot 1, Sparplan"

      assert view |> element(select <> ~s( option[value="existing:#{second.id}"])) |> render() =~
               "Verrechnungskonto · at Depot 2, Sparplan"

      assert view
             |> element(select <> ~s( option[value="create:Verrechnungskonto"][disabled]))
             |> render() =~
               "+ Create new: Verrechnungskonto — not possible: the name of 2 accounts"

      note =
        view |> element(row("cash", "Verrechnungskonto") <> " [data-role='mapping-ambiguous']")

      assert render(note) =~
               "2 cash accounts are named “Verrechnungskonto” (at Depot 1, Sparplan; at Depot 2, Sparplan), so there is no prefill."

      assert has_element?(view, "#pp-import-confirm[disabled]")

      render_change(
        element(view, "form#pp-import-apply"),
        keyed(%{"cash" => %{"Verrechnungskonto" => "create:Verrechnungskonto"}})
      )

      assert has_element?(view, "#pp-import-confirm[disabled]")

      assert view |> element("#import-missing-hint") |> render() =~
               "cash account: Verrechnungskonto"
    end

    test "same-named depots carry their cash account in the depot lists", %{conn: conn} do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")
      tagesgeld = cash_account!(portfolio, "Tagesgeld")
      a = legacy_depot!(portfolio, giro, "Depot")
      b = legacy_depot!(portfolio, tagesgeld, "Depot")

      {:ok, view, _html} = live(conn, "/imports")
      upload_sample(view)

      select = ~s(select[name="depot[#{row_key("depot", "Test-Depot")}][target]"])

      assert view |> element(select <> ~s( option[value="existing:#{a.id}"])) |> render() =~
               "Depot · with Giro"

      assert view |> element(select <> ~s( option[value="existing:#{b.id}"])) |> render() =~
               "Depot · with Tagesgeld"
    end

    # User story (#884 F7; board 04b, pick G4b = A):
    # As the operator whose export names an account I renamed,
    # I want "+ Create new" for that name shown as impossible, naming whose
    # name it is,
    # so that I never pick a choice the name guard would refuse at the end.
    #
    # Acceptance criteria:
    # - A former name: "+ Create new: X — not possible: a former name of Y",
    #   disabled.
    # - A live name: "… — not possible: an account already has this name".
    # - A create choice for such a name, sent anyway, counts as not made.
    test "creating a name the guard refuses is disabled with its reason", %{conn: conn} do
      portfolio = setup_portfolio()
      giro = cash_account!(portfolio, "Giro")

      {:ok, _main} =
        Portfolios.update_cash_account(Portfolixir.Actor.owner_ui(), giro, %{
          name: "Main account"
        })

      _tagesgeld = cash_account!(portfolio, "Tagesgeld")

      body =
        pp_json([
          %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "1.00"},
          %{
            "type" => "DEPOSIT",
            "account" => "Tagesgeld",
            "date" => "2025-01-02",
            "amount" => "2.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "taken.json", body, "application/json")

      assert view
             |> element(
               ~s(select[name="cash[#{row_key("cash", "Giro")}]"] option[value="create:Giro"][disabled])
             )
             |> render() =~ "+ Create new: Giro — not possible: a former name of Main account"

      assert view
             |> element(
               ~s(select[name="cash[#{row_key("cash", "Tagesgeld")}]"] option[value="create:Tagesgeld"][disabled])
             )
             |> render() =~
               "+ Create new: Tagesgeld — not possible: an account already has this name"

      refute has_element?(view, "#pp-import-confirm[disabled]")

      render_change(
        element(view, "form#pp-import-apply"),
        keyed(%{"cash" => %{"Giro" => "create:Giro"}})
      )

      assert has_element?(view, "#pp-import-confirm[disabled]")
      assert view |> element("#import-missing-hint") |> render() =~ "cash account: Giro"
    end

    # User story (board 04, note 4):
    # As the operator whose export names an ambiguous account whose bookings
    # are all imported already,
    # I want that row to need no decision,
    # so that a name nothing will book to never holds the import.
    #
    # Acceptance criteria:
    # - The row says nothing is to be created and carries no attention note.
    # - The confirm is enabled, and confirming creates nothing.
    test "an ambiguous name whose bookings are all imported needs no decision", %{conn: conn} do
      portfolio = setup_portfolio()

      rows = [
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "100.00"}
      ]

      apply_auto!(portfolio, rows)
      legacy_cash_account!(portfolio, "Giro")

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")

      assert view |> element(row("cash", "Giro") <> " [data-role='mapping-count']") |> render() =~
               "nothing to create"

      refute has_element?(view, "[data-role='mapping-ambiguous']")
      refute has_element?(view, "#pp-import-confirm[disabled]")

      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 0"
      assert Portfolios.count_cash_accounts() == 2
    end

    # User story (board 04b, the result):
    # As the operator whose merge adjusted a set balance,
    # I want the import result to list every booking it made on or before
    # that balance, with the balance's account and date,
    # so that a booking that leaves the balance unchanged is never silent
    # (ADR-0050 §2's third limit).
    #
    # Acceptance criteria:
    # - The result lists the row with its kind, date, amount and file
    #   account, and the set balance of the survivor that absorbs it.
    test "the result lists a booking behind a set balance a merge adjusted", %{conn: conn} do
      portfolio = setup_portfolio()
      old = cash_account!(portfolio, "Savings (old)")
      survivor = cash_account!(portfolio, "Savings")

      {:ok, _anchor} =
        Ledger.set_cash_balance(Portfolixir.Actor.owner_ui(), old, %{
          date: ~D[2025-05-31],
          amount: "1200.00"
        })

      {:ok, preview} = Portfolixir.Lifecycle.preview_cash_merge(old.id, survivor.id)

      {:ok, _record, :applied} =
        Portfolixir.Lifecycle.merge_cash_account(
          Portfolixir.Actor.owner_ui(),
          old.id,
          survivor.id,
          %{plan_digest: preview.plan_digest}
        )

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Savings",
            "date" => "2025-04-15",
            "amount" => "50.00"
          },
          %{
            "type" => "DEPOSIT",
            "account" => "Savings",
            "date" => "2025-07-01",
            "amount" => "70.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "behind.json", body, "application/json")
      view |> element("form#pp-import-apply") |> render_submit()
      assert render_async(view, 1_000) =~ "Created transactions: 2"

      list = view |> element("[data-role='behind-restated-anchor']") |> render()

      assert list =~
               "One booking lies on or before a set balance a merge adjusted; that balance absorbs its amount:"

      assert list =~
               "Entry 1: Deposit 2025-04-15 · 50.00 EUR · Savings — set balance of Savings on 2025-05-31"

      refute list =~ "Entry 2"
    end

    # User story (Sprint 19 PR γ U3; board 05, found while drawing 3 — the
    # import result lists):
    # As a German-speaking operator whose merge adjusted a set balance,
    # I want the result's line to name the booking's day and the balance's
    # day as DD.MM.YYYY,
    # so that the two dates in one German sentence read the German way.
    #
    # Acceptance criteria:
    # - The line reads the booking "15.04.2025" and the balance "31.05.2025".
    test "the German result names both days of a booking behind a set balance", %{conn: conn} do
      portfolio = setup_portfolio()
      old = cash_account!(portfolio, "Savings (old)")
      survivor = cash_account!(portfolio, "Savings")

      {:ok, _anchor} =
        Ledger.set_cash_balance(Portfolixir.Actor.owner_ui(), old, %{
          date: ~D[2025-05-31],
          amount: "1200.00"
        })

      {:ok, preview} = Portfolixir.Lifecycle.preview_cash_merge(old.id, survivor.id)

      {:ok, _record, :applied} =
        Portfolixir.Lifecycle.merge_cash_account(
          Portfolixir.Actor.owner_ui(),
          old.id,
          survivor.id,
          %{plan_digest: preview.plan_digest}
        )

      body =
        pp_json([
          %{
            "type" => "DEPOSIT",
            "account" => "Savings",
            "date" => "2025-04-15",
            "amount" => "50.00"
          }
        ])

      {:ok, view, _html} = live(conn, "/imports?locale=de")
      upload_payload(view, "behind.json", body, "application/json")
      view |> element("form#pp-import-apply") |> render_submit()
      render_async(view, 1_000)

      list = view |> element("[data-role='behind-restated-anchor']") |> render()
      assert list =~ "15.04.2025"
      assert list =~ "31.05.2025"
      refute list =~ ~r/\b\d{4}-\d{2}-\d{2}\b/
    end

    # User story (board 04, the result):
    # As the operator reading the result of a re-import,
    # I want the skipped bookings grouped by the check that caught them, each
    # group counted, and each row named by what it books,
    # so that the expected mass of identical rows does not bury the few a
    # merge removed.
    #
    # Acceptance criteria:
    # - One group per layer, its count and reason in the summary; the
    #   identical-row group closed, the others open.
    # - Each row names its kind, date, amount and file account.
    test "the result groups the skipped bookings by layer", %{conn: conn} do
      portfolio = setup_portfolio()

      rows = [
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-02", "amount" => "100.00"},
        %{"type" => "DEPOSIT", "account" => "Giro", "date" => "2025-01-03", "amount" => "5.00"}
      ]

      apply_auto!(portfolio, rows)

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "again.json", pp_json(rows), "application/json")
      view |> element("form#pp-import-apply") |> render_submit()
      render_async(view, 1_000)

      group = view |> element("[data-role='duplicate-group'][data-layer='hash']")
      html = render(group)

      assert html =~
               ~r/<b>2<\/b>\s*·\s*an identical row was imported before \(stored content hash\)/

      assert html =~ "Entry 1: Deposit 2025-01-02 · 100.00 EUR · Giro"
      assert html =~ "Entry 2: Deposit 2025-01-03 · 5.00 EUR · Giro"
      refute has_element?(view, "[data-role='duplicate-group'][data-layer='hash'][open]")
    end

    test "the mapping row goes single-column under 720 px (board 04)" do
      app_css = File.read!("priv/static/app.css")

      assert app_css =~
               ~r/@media \(max-width: 720px\) \{\s*\.mapping-row,\s*\.mapping-row\.depot \{\s*grid-template-columns: 1fr;/
    end
  end

  defp row(kind, name), do: "#mapping-#{kind}-#{row_key(kind, name)}"

  # Imports `rows` once through the auto-resolving path, so their content
  # hashes are held and their accounts exist.
  defp apply_auto!(portfolio, rows) do
    {:ok, preview} = Portfolixir.Imports.parse_portfolio_performance(pp_json(rows))
    {:ok, _result} = Portfolixir.Imports.apply(preview, %{portfolio_id: portfolio.id})
    :ok
  end

  defp depot!(portfolio, cash, name) do
    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: name
      })

    depot
  end

  # A duplicate depot name from before the name guard, inserted the way the
  # old writer did.
  defp legacy_depot!(portfolio, cash, name) do
    {:ok, %{account: account}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(
        :account,
        Ecto.Changeset.change(%Portfolixir.Portfolios.SecuritiesAccount{}, %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          name: name
        })
      )
      |> Portfolixir.Journal.record(Portfolixir.Actor.owner_ui(),
        resource_type: "securities_account",
        operation: :create,
        source: :account
      )
      |> Repo.transaction()

    account
  end

  defp cash_account!(portfolio, name) do
    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: "EUR"
      })

    cash
  end

  # A duplicate name from before the name guard, inserted the way the old
  # writer did.
  defp legacy_cash_account!(portfolio, name) do
    {:ok, %{account: account}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(
        :account,
        Ecto.Changeset.change(%Portfolixir.Portfolios.CashAccount{}, %{
          portfolio_id: portfolio.id,
          name: name,
          currency_code: "EUR"
        })
      )
      |> Portfolixir.Journal.record(Portfolixir.Actor.owner_ui(),
        resource_type: "cash_account",
        operation: :create,
        source: :account
      )
      |> Repo.transaction()

    account
  end

  # A purchase of the security `ambiguous_wkn.json` names, on `date`: its
  # WKN becomes ambiguous once a second security carries it.
  defp ambiguous_purchase(date) do
    %{
      "type" => "PURCHASE",
      "account" => "Test-Cash",
      "portfolio" => "Test-Depot",
      "date" => date,
      "amount" => "500.00",
      "shares" => "5",
      "security" => %{"name" => "Ambiguous Fund", "wkn" => "AMB001", "currency" => "EUR"}
    }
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
      _portfolio = setup_portfolio()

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
      upload_payload(view, "export.csv", body, "text/csv")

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
        keyed(%{"cash" => %{"Giro" => "create:Giro", "Tagesgeld" => "create:Tagesgeld"}})
      )

      assert render_async(view, 1_000) =~ "Import abgeschlossen"

      transactions = Ledger.list_transactions()
      assert length(transactions) == 6
      refute Enum.any?(transactions, &(&1.date == ~D[2025-01-08]))
    end

    # User story (#948):
    # As an operator importing a Portfolio Performance JSON export whose rows
    # carry currency codes Portfolixir does not know,
    # I want those rows named in the preview and the rest imported,
    # so that no account is ever created in such a currency.
    #
    # Acceptance criteria:
    # - The attention note names each row with its currency, quoted as the
    #   file wrote it, upper-cased.
    # - Confirming books the sound row and creates no account in either code.
    test "a JSON row in an unlisted currency is named and the rest imports", %{conn: conn} do
      _portfolio = setup_portfolio()

      body =
        Jason.encode!(%{
          "version" => 1,
          "transactions" => [
            %{
              "type" => "DEPOSIT",
              "account" => "Giro",
              "date" => "2025-01-02",
              "currency" => "EUR",
              "amount" => "100.00"
            },
            %{
              "type" => "DEPOSIT",
              "account" => "Tagesgeld",
              "date" => "2025-01-03",
              "currency" => "xeu",
              "amount" => "50.00"
            },
            %{
              "type" => "DEPOSIT",
              "account" => "Giro",
              "date" => "2025-01-04",
              "currency" => "EURO",
              "amount" => "20.00"
            }
          ]
        })

      {:ok, view, _html} = live(conn, "/imports")
      upload_payload(view, "export.json", body, "application/json")

      assert has_element?(
               view,
               "#parser-warnings-box pre",
               "Entry 2: currency “XEU” is not supported — entry not imported"
             )

      assert has_element?(
               view,
               "#parser-warnings-box pre",
               "Entry 3: currency “EURO” is not supported — entry not imported"
             )

      view
      |> element("form#pp-import-apply")
      |> render_submit(keyed(%{"cash" => %{"Giro" => "create:Giro"}}))

      assert render_async(view, 1_000) =~ "Created transactions: 1"
      assert Enum.map(Portfolios.list_cash_accounts(), & &1.currency_code) == ["EUR"]
    end
  end

  # User story (#1203, Sprint 21 α9):
  # As the operator confirming a file whose second row names the security its
  # first row creates,
  # I want the preview to show the second row matched onto that creation and
  # the confirm to book both rows on it,
  # so that the preview says what the apply does, and the apply's check of
  # what I approved never aborts the import it describes.
  #
  # Acceptance criteria:
  # - "Bar Holding" with an ISIN on row 1, without one on row 2: the preview
  #   lists one security to create and one matched "via name" onto "Bar
  #   Holding"; the confirm creates one security and two bookings on it.
  test "a row matched onto the file's own creation is confirmed as previewed", %{conn: conn} do
    _portfolio = setup_portfolio()

    bar = %{"name" => "Bar Holding", "currency" => "EUR"}

    rows =
      for {day, security} <- [
            {"2026-01-05", Map.put(bar, "isin", "DE000BARH010")},
            {"2026-01-06", bar}
          ] do
        %{
          "type" => "PURCHASE",
          "account" => "Giro",
          "portfolio" => "Depot",
          "date" => day,
          "amount" => Jason.Fragment.new("100.00"),
          "shares" => Jason.Fragment.new("1"),
          "security" => security
        }
      end

    {:ok, view, _html} = live(conn, "/imports")
    upload_payload(view, "synthetic.json", pp_json(rows), "application/json")

    assert view |> element("[data-role='plain-creates'] summary") |> render() =~
             "1 new security will be created"

    assert view |> element("[data-role='matched-securities']") |> render() =~
             "matched via name"

    view |> element("form#pp-import-apply") |> render_submit()
    html = render_async(view, 1_000)

    assert html =~ "Created transactions: 2"
    assert [security] = Portfolixir.Catalog.list_securities()
    assert security.name == "Bar Holding"

    assert Enum.map(Ledger.list_transactions(), & &1.security_id) == [security.id, security.id]
  end

  # A synthetic Portfolio Performance JSON export; amounts stay strings, never
  # floats, and every row books in EUR.
  defp pp_json(rows) do
    Jason.encode!(%{
      "version" => 1,
      "transactions" => Enum.map(rows, &Map.put(&1, "currency", "EUR"))
    })
  end
end
