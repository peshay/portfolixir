defmodule PortfolixirWeb.ImportsDonePageLiveTest do
  # What the import page says once the apply has landed, one case per list:
  # the rows it did not book as the file wrote them, each with its reason.
  # Which row lands in which list is pinned where the apply is, in
  # `Portfolixir.Imports.ApplierTest` and `Portfolixir.Imports.ReimportContractTest`;
  # the counts, the portfolio record and "Import another file" stand in
  # `PortfolixirWeb.ImportsLiveTest`, the bookings a correction would change in
  # `PortfolixirWeb.ImportsCorrectionLiveTest`. Every name, amount and
  # identifier is synthetic. async: false, since the preview store belongs to
  # the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      deposit: 4,
      interest: 3,
      interest: 4,
      json: 1,
      num: 1,
      parse!: 1,
      purchase: 5
    ]

  import Portfolixir.WorldFixtures, only: [cash!: 2, portfolio!: 1]
  import PortfolixirWeb.ImportsPage, only: [confirm: 1, confirm: 2, mapping_params: 1, upload: 3]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, text: 3, texts: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.ImportsLive

  # User story (#1207 (2), Sprint 21 γ7; board 07 ⑨; #1179):
  # As the operator who confirmed an import whose preview refused rows,
  # I want the done page to list those rows first, each with its remedy,
  # so that a refused sale I still have to book by hand is not forgotten once
  # the page says "Import complete".
  #
  # Acceptance criteria:
  # - The refused rows are counted and lead the lists, each with the message
  #   and the remedy the preview's warnings gave it.
  # - A JSON export's rows are entries, by their place in the file; a CSV's
  #   keep the row a spreadsheet shows, in the preview and when done.
  test "the rows the preview refused lead the lists, with their remedies", %{conn: conn} do
    portfolio!("PP Import Target")

    delivery = %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => "Depot Muster",
      "date" => "2026-01-15",
      "time" => "10:00",
      "currency" => "EUR",
      "amount" => num("100.00"),
      "shares" => num("10"),
      "security" => %{
        "name" => "Wrenfield Gardens AG",
        "isin" => "DE000EXMPL17",
        "currency" => "EUR"
      },
      "units" => [%{"type" => "TAX", "amount" => num("-0.40")}]
    }

    fee = %{"units" => [%{"type" => "FEE", "amount" => num("-2.00")}]}

    export =
      json([
        deposit("Test-Cash", "1000.00", "2026-01-02"),
        delivery,
        deposit("Test-Cash", "50.00", "2026-01-02"),
        interest("Test-Cash", "1.00", "2026-02-28", fee)
      ])

    refused = "[data-role='refused-rows']"
    view = open(conn, "/imports")
    upload(view, "refused.json", export)
    confirm(view)

    assert text(view, refused <> " p") == "2 entries the preview refused were not imported:"
    assert [first, second] = texts(view, refused <> " li", sep: "")

    assert first =~
             ~r/^Entry 2: inbound delivery with a tax refund of 0\.40: .* — entry not imported\. /

    assert second =~
             ~r/^Entry 4: booking with a negative fee \(-2\.00\): .* — entry not imported\. /

    view = open(german(conn), "/imports")
    upload(view, "refused.json", export)
    confirm(view)

    assert text(view, refused <> " p") ==
             "2 Einträge, die die Vorschau abgelehnt hat, sind nicht importiert:"

    lists = view |> document() |> Floki.find(".import-done > .import-skipped")
    assert Floki.attribute(lists, "data-role") == ["refused-rows", "duplicate-entries"]

    view = open(conn, "/imports")

    upload(
      view,
      "export.csv",
      csv([
        "2026-01-02;Einlage;;;;1.000,00;;;;Test-Cash;;;",
        "2026-01-05;Umbuchung (Ausgang);;;;100,00;;;;Test-Cash;;;"
      ])
    )

    row = "Row 3: transfer without a counter account — row not imported"
    assert text(view, "[data-role='parser-warnings'] pre") == row
    confirm(view)

    assert text(view, refused <> " p") == "One row the preview refused was not imported:"
    assert texts(view, refused <> " li", sep: "") == [row]
  end

  # User story (#962, Sprint 21 γ7; board 07 ⑨):
  # As the operator whose re-drop booked onto an account through the name it
  # carried before I renamed it,
  # I want the done page to count those bookings per name, beside the line for
  # records matched through a former ISIN,
  # so that I can see after the import which rows went to an account under an
  # old name.
  #
  # Acceptance criteria:
  # - Only bookings the import made are counted, not the rows imported under
  #   the old name before.
  # - The former ISIN's line and the one for rows the import collapsed onto
  #   one booking count in the singular for one.
  test "the bookings booked through a former name are counted per name", %{conn: conn} do
    portfolio = portfolio!("PP Import Target")
    fund = %{"name" => "Larkspur Rail AG", "isin" => "DE0001234565", "currency" => "EUR"}

    bought =
      &purchase({"Depot Muster", "Test-Cash"}, fund, {"5", &1}, &2, %{"time" => "10:00"})

    history = [
      deposit("Test-Cash", "1000.00", "2026-01-02"),
      interest("Tagesgeld", "1.25", "2026-01-31"),
      bought.("100.00", "2026-01-15")
    ]

    # One payment under the old name, one purchase under the former ISIN, and
    # one deposit written twice, at two precisions: two content hashes for one
    # booking.
    later = fn day ->
      [
        interest("Tagesgeld", "1.40", day),
        bought.("50.00", day),
        deposit("Test-Cash", "7.00", day, %{"time" => "09:00"}),
        deposit("Test-Cash", "7.0", day, %{"time" => "09:00"})
      ]
    end

    apply!(parse!(json(history)), portfolio)
    savings = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Tagesgeld"))
    {:ok, _} = Portfolios.update_cash_account(Actor.owner_ui(), savings, %{name: "Tagesgeld Neu"})
    stored = Enum.find(Catalog.list_securities(), &(&1.isin == "DE0001234565"))
    {:ok, _} = Catalog.record_isin_change(Actor.owner_ui(), stored, "DE0007654329")

    for {conn, day, alias_match, collapsed, heading, name} <- [
          {conn, "2026-03-31", "One record matched via a former ISIN.",
           "One entry collapsed onto the same resolved booking within this file.",
           "One booking booked through a former name:",
           "“Tagesgeld”, now Tagesgeld Neu · 1 booking"},
          {german(conn), "2026-06-30", "Ein Datensatz über eine frühere ISIN zugeordnet.",
           "Ein Eintrag fiel innerhalb dieser Datei auf dieselbe aufgelöste Buchung zusammen.",
           "Eine Buchung über einen früheren Namen gebucht:",
           "„Tagesgeld“, jetzt Tagesgeld Neu · 1 Buchung"}
        ] do
      view = open(conn, "/imports")
      upload(view, "history.json", json(history ++ later.(day)))
      confirm(view)

      assert text(view, "[data-role='alias-matches']") == alias_match
      assert text(view, "[data-role='collapsed-duplicates']") == collapsed
      matches = ".import-skipped[data-role='former-name-matches']"
      assert text(view, matches <> " p") == heading
      assert texts(view, matches <> " li", sep: "") == [name]
    end

    assert %{former_name_matches: [], former_name_bookings: 0} =
             apply!(parse!(json(history)), portfolio)
  end

  # User story:
  # As the operator reading which records no security could be found for,
  # I want each reason in my language, naming the securities by name,
  # so that I know what to decide when I import the file again, without the
  # applier's English, its record numbers or its ADR references.
  #
  # Acceptance criteria:
  # - Every cause the apply reports has its sentence. Which row meets which
  #   cause is pinned in `Portfolixir.Imports.ApplierSecurityLadderTest`.
  test "every cause no security resolves for has its reason in English and German" do
    foo = %{id: 4711, name: "Foo AG"}
    bar = %{id: 4712, name: "Bar Holding"}

    for {cause, english, german} <- [
          {{:ambiguous, :wkn, 2}, "2 existing securities share this identifier: WKN",
           "2 bestehende Wertpapiere teilen diesen Identifikator: WKN"},
          {{:ambiguous, :ticker, 3},
           "3 existing securities share this identifier: ticker and currency",
           "3 bestehende Wertpapiere teilen diesen Identifikator: Ticker und Währung"},
          {{:ambiguous, :name, 2},
           "2 existing securities share this identifier: name and currency",
           "2 bestehende Wertpapiere teilen diesen Identifikator: Name und Währung"},
          {{:identifier_veto, foo},
           "a likely match, “Foo AG”, differs on a stronger identifier — possibly an ISIN " <>
             "change not recorded yet",
           "ein wahrscheinlicher Treffer, „Foo AG“, weicht bei einem stärkeren Identifikator " <>
             "ab — möglicherweise ein noch nicht erfasster ISIN-Wechsel"},
          {{:cross_tier, [foo, bar]},
           "different identifiers point at different existing securities: “Foo AG” and “Bar " <>
             "Holding”",
           "verschiedene Identifikatoren zeigen auf verschiedene bestehende Wertpapiere: „Foo " <>
             "AG“ und „Bar Holding“"},
          {{:config_at_risk, [foo]},
           "creating it would leave strategy configuration (category assignments or position " <>
             "targets) stranded on: “Foo AG”",
           "das Anlegen würde Strategie-Konfiguration (Kategorie-Zuordnungen oder " <>
             "Positionsziele) stranden lassen auf: „Foo AG“"}
        ],
        {locale, words} <- [{"en", english}, {"de", german}] do
      reason =
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
          ImportsLive.unresolved_reason(%{cause: cause})
        end)

      assert {cause, reason} == {cause, words}
    end
  end

  # User story:
  # As the operator whose confirm could not book every record,
  # I want the records it left out counted and listed with their reasons,
  # so that no row is dropped silently.
  #
  # Acceptance criteria:
  # - The preview asks for one decision a file, answered "+ Create new"; the
  #   security it creates is in the way of a later row, which only the apply
  #   can tell.
  # - One record is counted in words, two in digits.
  test "the done page lists the records no security resolves for", %{conn: conn} do
    bought = fn name, identifiers, day ->
      security = Map.merge(%{"name" => name, "currency" => "EUR"}, identifiers)
      time = %{"time" => "10:00"}
      accounts = {"Depot Muster", "Test-Cash"}
      purchase(accounts, security, {"10", "100.00"}, "2026-01-#{day}", time)
    end

    veto =
      "ein wahrscheinlicher Treffer, „Foo AG“, weicht bei einem stärkeren Identifikator ab — " <>
        "möglicherweise ein noch nicht erfasster ISIN-Wechsel"

    for {conn, stored, rows, heading, records} <- [
          {german(conn), [%{name: "Foo Holding", isin: "XS000SYNTH43", wkn: "FOO025"}],
           [
             deposit("Test-Cash", "1000.00", "2026-01-02"),
             bought.("Foo AG", %{"isin" => "DE000EXMPL25", "wkn" => "FOO025"}, 15),
             bought.("Foo AG", %{"isin" => "DE000EXMPL33"}, 16),
             bought.("Foo AG", %{"isin" => "DE000EXMPL33"}, 17)
           ],
           "2 Datensätze konnten keinem Wertpapier zugeordnet werden und wurden nicht importiert:",
           ["Eintrag 3: " <> veto, "Eintrag 4: " <> veto]},
          {german(conn),
           [
             %{name: "Bar Holding", ticker_symbol: "BARH"},
             %{name: "Foo Ticker", isin: "XS000SYNTH68", wkn: "FTK001", ticker_symbol: "FNEU"}
           ],
           [
             deposit("Test-Cash", "1000.00", "2026-01-03"),
             bought.("Foo Neu AG", %{"wkn" => "SYN001", "ticker" => "FNEU"}, 18),
             bought.("Bar Holding", %{"wkn" => "SYN001", "ticker" => "BARH"}, 19)
           ],
           "Ein Datensatz konnte keinem Wertpapier zugeordnet werden und wurde nicht importiert:",
           [
             "Eintrag 3: verschiedene Identifikatoren zeigen auf verschiedene bestehende " <>
               "Wertpapiere: „Foo Neu AG“ und „Bar Holding“"
           ]},
          {conn, [%{name: "Ticker Fund", isin: "XS000SYNTH27", ticker_symbol: "TCKA"}],
           [
             deposit("Test-Cash", "1000.00", "2026-01-04"),
             bought.("Ticker Fund Neu", %{"isin" => "DE000EXMPL74", "ticker" => "TCKA"}, 20),
             bought.("Ticker Fund Other", %{"ticker" => "TCKA"}, 21)
           ], "One record could not be resolved to a security and was not imported:",
           ["Entry 3: 2 existing securities share this identifier: ticker and currency"]}
        ] do
      for attrs <- stored do
        attrs = Map.put(attrs, :currency_code, "EUR")
        {:ok, _security} = Catalog.create_security(Actor.owner_ui(), attrs)
      end

      body = json(rows)
      %{resolutions: resolutions} = Imports.resolve_securities(parse!(body))
      [decision] = for %{status: :needs_decision, key: key} <- resolutions, do: key
      create = %{"security" => %{decision => %{"choice" => "create"}}}

      view = open(conn, "/imports")
      upload(view, "synthetic.json", body)
      view |> element("form#pp-import-apply") |> render_change(create)
      confirm(view, create)

      unresolved = "[data-role='unresolved-entries']"
      assert text(view, unresolved <> " p") == heading
      assert texts(view, unresolved <> " li", sep: "") == records
    end
  end

  # User story (ADR-0050 §3, §5; board 04; #769, #884):
  # As the operator who drops an export again after merging an account,
  # I want the records already booked grouped by the check that caught them,
  # each group with its reason and each record named by what it books,
  # so that the expected mass of identical rows does not bury the few a merge
  # removed, and none of those reads as a lost booking.
  #
  # Acceptance criteria:
  # - The identical rows are closed, the other groups open.
  # - A refund split off a row is a record of its own, named by that row and
  #   its kind, never by an internal id; the preview counts it as an entry.
  # - The records, their days and amounts read in the page's language.
  test "the records already booked are grouped by the check that caught them", %{conn: conn} do
    portfolio = portfolio!("PP Import Target")

    refund = %{
      "type" => "DIVIDEND",
      "shares" => num("10"),
      "security" => %{"name" => "Synthetic AG", "currency" => "EUR"},
      "units" => [%{"type" => "TAX", "amount" => num("-1.00")}]
    }

    merged =
      deposit("Savings (old)", "250.00", "2025-02-01", %{
        "type" => "CASH_TRANSFER",
        "otherAccount" => "Savings"
      })

    file = fn deposited ->
      json([
        deposit("Giro", "100.00", "2025-01-02"),
        deposit("Giro", "20.00", "2025-03-16", refund),
        merged,
        deposit("Giro", deposited, "2025-01-03")
      ])
    end

    apply!(parse!(file.("5.00")), portfolio)
    merge_cash!(stored_cash!("Savings (old)"), stored_cash!("Savings"))

    for {conn, export, entries, heading, groups} <- [
          {conn, file.("5.0"), "5", "Skipped 5 records already booked:",
           [
             {"hash", :closed, "3 · an identical row was imported before (stored content hash)",
              [
                "Entry 1: Deposit 2025-01-02 · 100.00 EUR · Giro",
                "Entry 2: Dividend 2025-03-16 · Synthetic AG · 19.00 EUR · Giro",
                "Entry 2 (Tax refund): Tax refund 2025-03-16 · Synthetic AG · 1.00 EUR · Giro"
              ]},
             {"retired", :open,
              "1 · a row with this content was removed by a merge (retired content hash)",
              ["Entry 3: Cash transfer 2025-02-01 · 250.00 EUR · Savings (old) → Savings"]},
             {"economics", :open,
              "1 · an existing booking has the same date, security, quantity and amount",
              ["Entry 4: Deposit 2025-01-03 · 5.00 EUR · Giro"]}
           ]},
          {german(conn), json([merged]), "1", "Ein bereits gebuchter Datensatz übersprungen:",
           [
             {"retired", :open,
              "1 · eine Zeile mit diesem Inhalt wurde bei einer Zusammenführung entfernt " <>
                "(stillgelegter Inhalts-Hash)",
              ["Eintrag 1: Umbuchung 01.02.2025 · 250,00 EUR · Savings (old) → Savings"]}
           ]}
        ] do
      view = open(conn, "/imports")
      upload(view, "again.json", export)
      assert text(view, ".import-stats .import-stat-card:first-child .value") == entries
      confirm(view)

      assert text(view, "[data-role='duplicate-entries'] > p") == heading
      assert booked_groups(view) == groups
    end
  end

  # User story (ADR-0050 §2's third limit; board 04b):
  # As the operator whose merge adjusted a set balance,
  # I want the done page to list every booking made on or before that balance,
  # with the balance's account and day,
  # so that a booking that leaves the balance unchanged is never silent.
  test "a booking behind a set balance a merge adjusted is listed with it", %{conn: conn} do
    portfolio = portfolio!("PP Import Target")
    [old, survivor] = for name <- ["Savings (old)", "Savings"], do: cash!(portfolio, name)
    balance = %{date: ~D[2025-05-31], amount: "1200.00"}
    {:ok, _} = Ledger.set_cash_balance(Actor.owner_ui(), old, balance)
    merge_cash!(old, survivor)

    for {conn, before, later, heading, line} <- [
          {conn, "2025-04-15", "2025-07-01",
           "One booking lies on or before a set balance a merge adjusted; that balance absorbs " <>
             "its amount:",
           "Entry 1: Deposit 2025-04-15 · 50.00 EUR · Savings — set balance of Savings on " <>
             "2025-05-31"},
          {german(conn), "2025-04-16", "2025-07-02",
           "Eine Buchung liegt am oder vor einem gesetzten Saldo, den eine Zusammenführung " <>
             "angepasst hat; der Saldo nimmt ihren Betrag auf:",
           "Eintrag 1: Einlage 16.04.2025 · 50,00 EUR · Savings — gesetzter Saldo von Savings " <>
             "am 31.05.2025"}
        ] do
      view = open(conn, "/imports")

      upload(
        view,
        "behind.json",
        json([deposit("Savings", "50.00", before), deposit("Savings", "70.00", later)])
      )

      confirm(view)

      assert text(view, "[data-role='behind-restated-anchor'] p") == heading
      assert texts(view, "[data-role='behind-restated-anchor'] li", sep: "") == [line]
    end

    assert Ledger.count_transactions() == 5
  end

  # User story (ADR-0050 §5, #884):
  # As the operator whose two Portfolio Performance accounts map onto one
  # account,
  # I want a transfer between them skipped and listed,
  # so that one void row never aborts the whole import and the skip is not
  # silent.
  test "a transfer between two names of one account is listed, the rest is booked", %{conn: conn} do
    main = cash!(portfolio!("PP Import Target"), "Main account")
    onto_main = "existing:#{main.id}"

    export =
      json([
        deposit("Giro", "100.00", "2025-01-02"),
        deposit("Giro", "40.00", "2025-02-01", %{
          "type" => "CASH_TRANSFER",
          "otherAccount" => "Tagesgeld"
        })
      ])

    for {conn, heading, line} <- [
          {conn, "Skipped one internal transfer: both sides lead to the same account or depot.",
           "Entry 2: Cash transfer 2025-02-01 · Giro → Tagesgeld"},
          {german(conn),
           "Eine interne Umbuchung übersprungen: Beide Seiten führen auf dasselbe Konto oder " <>
             "Depot.", "Eintrag 2: Umbuchung 01.02.2025 · Giro → Tagesgeld"}
        ] do
      view = open(conn, "/imports")
      upload(view, "transfer.json", export)
      cash = %{"Giro" => onto_main, "Tagesgeld" => onto_main}
      confirm(view, mapping_params(%{"cash" => cash}))

      assert text(view, "[data-role='internal-transfers'] p") == heading
      assert texts(view, "[data-role='internal-transfers'] li", sep: "") == [line]
      assert [%{type: "deposit"}] = Ledger.list_transactions()
    end
  end

  # User story (board 01, found while drawing 1):
  # As the operator reading what an import skipped,
  # I want each skipped record named in the page's language, a split-off
  # refund by its row and its kind, under a heading that counts in words,
  # so that I can find each one in the file and know why it was left out.
  #
  # The refund's row is a fee without an amount, which the apply skips, and so
  # the refund split off it.
  test "the records that cannot be booked say why", %{conn: conn} do
    for {conn, file, lines, heading, records} <- [
          {german(conn), "skips.csv",
           [
             "2026-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Test-Cash;;;",
             "2026-03-02 00:00:00;Gebühren;;;;;;-1,00;;Test-Cash;;;"
           ], "2 nicht importierbare Datensätze übersprungen:",
           [
             "Zeile 3 (Steuererstattung): die Zeile selbst wurde nicht importiert",
             "Zeile 3: Gebühren ohne Betrag — nichts zu buchen"
           ]},
          {conn, "fee.csv", ["2026-03-09 00:00:00;Gebühren;;;;0,00;;;0,00;Test-Cash;;;"],
           "Skipped one unimportable record:", ["Row 2: Fee without an amount — nothing to book"]}
        ] do
      view = open(conn, "/imports")
      upload(view, file, csv(lines))
      confirm(view)

      assert text(view, "[data-role='skipped-entries'] p") == heading

      assert Enum.sort(texts(view, "[data-role='skipped-entries'] li", sep: "")) == records
    end
  end

  # User story (#1181, Sprint 21 γ7; board 07 ⑨): As the operator on the
  # import's done page, on Risk and on Tax, I want "View transactions",
  # "New rule" and "Cancel" drawn as the family's outline secondary button,
  # so that none of them reads as plain text or as disabled beside the
  # primary.
  #
  # Acceptance criteria:
  # - The done page's "View transactions" is `a.button-secondary` to
  #   `/transactions`, beside the primary.
  # - In `app.css`, `.button-secondary` joins `.button-ghost`'s two selector
  #   lists (shape; transparent fill, border and text colour) and its hover,
  #   all before `.button`, so Tax's `button button-secondary` keeps
  #   `.button`'s size; a link carrying it is an inline-flex box centred on
  #   its text, at least 34 px tall; the Tax-page rule that made it a muted
  #   text colour is gone.
  # - The focus ring's selector still names `.button-secondary`.
  test "the secondary action is the family's outline button", %{conn: conn} do
    view = open(conn, "/imports")
    upload(view, "first.json", json([deposit("Test-Cash", "1000.00", "2026-01-02")]))
    confirm(view)

    assert has_element?(
             view,
             ".import-done .actions a.button-secondary[href='/transactions']",
             "View transactions"
           )

    css = File.read!("priv/static/app.css")
    [before_button | _] = String.split(css, "\n.button,\n.button-danger {", parts: 2)

    assert before_button =~
             ~r/\.button-primary,\n\.button-ghost,\n\.button-secondary \{\n  font: inherit;/

    assert before_button =~
             ~r/\.button-ghost,\n\.button-secondary \{\n  background: transparent;\n  border-color: var\(--color-border\);\n  color: var\(--color-text\);\n\}/

    assert before_button =~ ~r/\.button-ghost:hover,\n\.button-secondary:hover \{/

    assert css =~
             ~r/a\.button-secondary \{\n  display: inline-flex;\n  align-items: center;\n  justify-content: center;\n  box-sizing: border-box;\n  min-height: 34px;\n  text-decoration: none;\n\}/

    refute css =~ ~r/\.button-secondary \{\n  color: var\(--color-text-muted\);\n\}/

    assert css =~
             ":is(.button, .button-primary, .button-ghost, .button-danger, .button-secondary):focus-visible"
  end

  # --- the world ---------------------------------------------------------------

  defp stored_cash!(name), do: Enum.find(Portfolios.list_cash_accounts(), &(&1.name == name))

  defp merge_cash!(source, target) do
    {:ok, %{plan_digest: digest}} = Lifecycle.preview_cash_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{plan_digest: digest})
  end

  # --- the page ----------------------------------------------------------------

  # The groups of the records already booked: the layer, whether it stands
  # open, its count with the reason, and its records.
  defp booked_groups(view) do
    for group <- view |> document() |> Floki.find("details[data-role='duplicate-group']") do
      [layer] = Floki.attribute(group, "data-layer")
      state = if Floki.attribute(group, "open") == [], do: :closed, else: :open
      {layer, state, text(group, "summary span", sep: ""), texts(group, "li", sep: "")}
    end
  end
end
