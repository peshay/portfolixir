defmodule PortfolixirWeb.JournalLiveTest do
  # The operator's view of GET /api/v1/journal. Both read
  # PortfolixirWeb.Api.V1.JournalQuery, so the page and the API answer the
  # same rows for the same parameters. What a row says of an entry is
  # journal/row_test.exs, the cut „Seit“ journal_since_live_test.exs. Every
  # name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 1, text: 2, texts: 2, texts: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Journal.Entry
  alias Portfolixir.Knowledge
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Predictions
  alias Portfolixir.Repo
  alias PortfolixirWeb.Journal.Row

  # User story:
  # As the operator who lets an agent write,
  # I want one page listing every stored change, newest first, saying when
  # (in UTC), who made it, what was done and to which entry,
  # so that I can answer "what did the agent change?" without asking the
  # agent (U2; board 03, pick Q5 = A).
  #
  # Acceptance criteria:
  # - /journal is the page „Audit-Journal“ with its subtitle and the
  #   section „Einträge“.
  # - The rows are the API's rows for the same (no) parameters, in its
  #   order: newest first.
  # - A row reads the time in UTC to the second, the actor in words with
  #   the token's name as its second line, the operation in words and the
  #   entry as its kind, its id and its stored name.
  # - The basis line says the order, the count and that times are UTC.
  test "lists every entry newest first, as the API answers it", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{name: "Alder Creek Fund", currency_code: "EUR"})

    {:ok, _} =
      Catalog.update_security(Actor.api_token_rw("review seed"), security, %{
        name: "Alder Creek Fund A"
      })

    {:ok, view, _html} = live(conn, "/journal?locale=de")

    assert has_element?(view, "#app-topbar-title", "Audit-Journal")

    assert has_element?(
             view,
             "#app-topbar-subtitle",
             "Jede gespeicherte Änderung, wer sie machte und was vorher stand"
           )

    assert has_element?(view, "#journal-panel h2", "Einträge")

    api_ids = api_ids(%{})
    assert page_ids(view) == api_ids
    assert api_ids == Enum.sort(api_ids, :desc)

    [update, create | _] = page_ids(view)
    row = row_text(view, update)
    assert row =~ "Agent review seed"
    assert row =~ "Geändert"
    assert row =~ "Wertpapier #{security.id} · Alder Creek Fund A"
    assert row =~ ~r/\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}:\d{2}/

    assert row_text(view, create) =~ "Operator"
    assert row_text(view, create) =~ "Angelegt"

    assert basis(view) ==
             "Neueste zuerst · #{length(api_ids)} Einträge · ohne Was-wäre-wenn-Szenarien · Zeiten in UTC"
  end

  # User story:
  # As the operator whose filters select nothing,
  # I want the page to say so in one sentence and offer the whole journal,
  # so that an empty list never reads as a broken page.
  #
  # Acceptance criteria:
  # - With no entry for the parameters the API answers an empty list and
  #   the page shows „Kein Eintrag passt zu diesen Filtern.“, no table.
  # - „Alle Einträge zeigen“ leads back to /journal.
  # - A kind that no label knows stands in the kind select as the URL names
  #   it, so the select shows what the list is filtered by.
  test "an empty answer reads as one sentence", %{conn: conn} do
    params = %{"resource_type" => "a_later_kind"}
    assert api_ids(params) == []

    {:ok, view, _html} = live(conn, "/journal?locale=de&resource_type=a_later_kind")
    assert has_element?(view, "#journal-kind option[selected]", "a_later_kind")

    assert has_element?(view, "#journal-empty", "Kein Eintrag passt zu diesen Filtern.")
    assert has_element?(view, "#journal-empty a[href='/journal']", "Alle Einträge zeigen")
    refute has_element?(view, "table.journal-table")
  end

  # User story:
  # As the operator and the agent reading one journal,
  # I want every filter of the page to be the API's filter of the same name,
  # so that a link the agent hands over opens the rows it read, and what I
  # see is what it saw (two-way coverage, board 03 ②).
  #
  # Acceptance criteria:
  # - With actor_type, operation, resource_type and include_scenarios set at
  #   once, the page lists exactly what GET /api/v1/journal answers for
  #   them. The history holds one entry that each filter alone keeps out.
  # - The basis line names each filter in words.
  # - A what-if scenario's entry leaves the list with its checkbox.
  test "the filters of a link are the API's, all at once", %{conn: conn} do
    wanted = %{actor_type: :api_token_rw, operation: :delete, resource_type: "security"}
    deleted = entry!(wanted)
    what_if = entry!(Map.put(wanted, :scenario_id, 7))
    entry!(%{wanted | actor_type: :owner_ui})
    entry!(%{wanted | operation: :update})
    entry!(%{wanted | resource_type: "cash_account"})

    params = Map.put(Map.delete(wanted, :scenario_id), :include_scenarios, "true")

    {:ok, view, _html} =
      live(conn, "/journal?" <> URI.encode_query(Map.put(params, :locale, "de")))

    assert page_ids(view) == [what_if.id, deleted.id]
    assert api_ids(params) == [what_if.id, deleted.id]

    assert basis(view) ==
             "Neueste zuerst · 2 Einträge · Akteur Agent · Vorgang Gelöscht · " <>
               "Art Wertpapier · mit Was-wäre-wenn-Szenarien · Zeiten in UTC"

    view |> form("#journal-filters", %{"include_scenarios" => "false"}) |> render_change()
    assert page_ids(view) == [deleted.id]
  end

  # User story:
  # As the operator narrowing the journal,
  # I want the actor and the operation as chips, the kind as a select and
  # the what-if scenarios as a checkbox, each writing its parameter into
  # the URL,
  # so that the view I narrowed to is a link that reproduces it (board 03
  # ②; the history's `?since=` rule, #731).
  #
  # Acceptance criteria:
  # - Akteur: Alle · Operator · Agent · Import · System; one is pressed.
  # - Vorgang: Angelegt · Geändert · Gelöscht · Angelegt oder ersetzt; a
  #   pressed chip pressed again clears its filter.
  # - The kind select „Alle Arten“ and the checkbox „Was-wäre-wenn-Szenarien
  #   einbeziehen“ patch the URL too.
  test "the chips, the select and the checkbox write the API's parameters into the URL",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/journal?locale=de")

    assert has_element?(view, "#journal-chip-actor-all[aria-pressed='true']", "Alle")

    for {type, word} <- [
          {"owner_ui", "Operator"},
          {"api_token_rw", "Agent"},
          {"import_session", "Import"},
          {"system_job", "System"}
        ] do
      assert has_element?(view, "#journal-chip-actor-#{type}[aria-pressed='false']", word)
    end

    for {operation, word} <- [
          {"create", "Angelegt"},
          {"update", "Geändert"},
          {"delete", "Gelöscht"},
          {"upsert", "Angelegt oder ersetzt"}
        ] do
      assert has_element?(view, "#journal-chip-operation-#{operation}", word)
    end

    view |> element("#journal-chip-actor-api_token_rw") |> render_click()
    assert_patch(view, "/journal?actor_type=api_token_rw")
    assert has_element?(view, "#journal-chip-actor-api_token_rw[aria-pressed='true']")
    assert has_element?(view, "#journal-chip-actor-all[aria-pressed='false']")

    view |> element("#journal-chip-operation-delete") |> render_click()
    assert_patch(view, "/journal?actor_type=api_token_rw&operation=delete")

    view |> element("#journal-chip-operation-delete") |> render_click()
    assert_patch(view, "/journal?actor_type=api_token_rw")

    assert has_element?(view, "#journal-kind option[value='']", "Alle Arten")
    assert has_element?(view, "#journal-kind option[value='security']", "Wertpapier")
    assert has_element?(view, "label", "Was-wäre-wenn-Szenarien einbeziehen")

    view
    |> form("#journal-filters", %{"resource_type" => "security", "include_scenarios" => "true"})
    |> render_change()

    assert_patch(
      view,
      "/journal?resource_type=security&actor_type=api_token_rw&include_scenarios=true"
    )

    assert has_element?(view, "#journal-kind option[value='security'][selected]")
    assert Floki.attribute(document(view), "#journal-kind option", "value") == ["" | Row.kinds()]
    assert has_element?(view, "#journal-scenarios[checked]")

    view |> element("#journal-chip-actor-all") |> render_click()
    assert_patch(view, "/journal?resource_type=security&include_scenarios=true")
  end

  # User story:
  # As the operator reading one entry's change,
  # I want „Nur dieser Eintrag“ beside it to list that entry's history alone,
  # so that "what happened to this security?" is one click and a link, the
  # per-entity view board 03's variant B would have drawn on every page.
  #
  # Acceptance criteria:
  # - Each row links /journal?resource_type=…&resource_id=… .
  # - Followed, the page lists exactly what the API answers for those two
  #   parameters, and the basis line says „nur Wertpapier <id>“.
  # - „Alle Einträge zeigen“ leads back to the whole journal.
  # - An id without a kind (an agent's link) filters as the API does, and
  #   the basis line names the id alone: „nur <id>“.
  test "„Nur dieser Eintrag“ filters to one entry", %{conn: conn} do
    %{kept: kept} = write_some_history!()
    {:ok, view, _html} = live(conn, "/journal?locale=de")

    href = "/journal?resource_type=security&resource_id=#{kept.id}"
    [update | _] = api_ids(%{"resource_type" => "security", "resource_id" => "#{kept.id}"})

    view
    |> element("#journal-entry-#{update} a[href='#{href}']", "Nur dieser Eintrag")
    |> render_click()

    assert_patch(view, href)

    expected = api_ids(%{"resource_type" => "security", "resource_id" => "#{kept.id}"})
    assert length(expected) == 2
    assert page_ids(view) == expected

    assert basis(view) =~ "· nur Wertpapier #{kept.id} ·"

    assert has_element?(
             view,
             "[data-role='journal-entity-filter'] a[href='/journal']",
             "Alle Einträge zeigen"
           )

    {:ok, view, _html} = live(conn, "/journal?locale=de&resource_id=#{kept.id}")
    assert page_ids(view) == api_ids(%{"resource_id" => "#{kept.id}"})

    assert basis(view) =~ "· nur #{kept.id} ·"
  end

  # User story:
  # As the operator reading what an agent changed,
  # I want each change said in one line per changed field, with its stored
  # before and after values folded beneath, reduced to the fields that
  # changed, and a deletion said as one, with every value the record held,
  # so that I see what changed without reading the whole record twice
  # (board 03 ③).
  #
  # Acceptance criteria:
  # - The column „Änderung“ reads „name: Festgeld → Festgeld Plus“, the old
  #   value struck and muted; the timestamps stay in the fold.
  # - The fold „Gespeicherte Werte“ is closed and holds a table Feld ·
  #   Vorher · Danach whose fields are exactly the keys whose stored before
  #   and after differ in the API's entry.
  # - A created entry folds every stored value, its „Vorher“ „—“.
  # - A deletion reads „gelöscht, mit allen Werten“ and folds every value of
  #   the before-image, its „Danach“ „—“, whatever the after-image holds.
  # - An entry links its page where it has one (a booking, which has none of
  #   its own, the history); a deleted one is text.
  test "a change folds what changed, a creation and a deletion every value", %{conn: conn} do
    %{cash: cash, kept: kept, gone: gone, deposit: deposit} = write_some_history!()
    [change] = api_entries(cash, "cash_account", "update")
    [creation] = api_entries(kept, "security", "create")
    [deletion] = api_entries(gone, "security", "delete")
    [booking] = api_entries(deposit, "transaction", "create")

    {:ok, view, _html} = live(conn, "/journal?locale=de")

    changed =
      change["after"]
      |> Map.keys()
      |> Enum.filter(&(change["before"][&1] != change["after"][&1]))
      |> Enum.sort()

    assert "name" in changed
    refute "currency_code" in changed

    row = "#journal-entry-#{change["id"]}"
    assert has_element?(view, "table.journal-table th", "Änderung")
    assert has_element?(view, "#{row} a[href='/portfolios']", "Verrechnungskonto #{cash.id}")

    lines = change_lines(view, row)
    assert length(lines) == length(changed -- ["inserted_at", "updated_at"])
    assert "name: Festgeld → Festgeld Plus" in lines
    assert has_element?(view, "#{row} .journal-change__from", "Festgeld")

    fold = element(view, "#{row} details.journal-values:not([open])")
    assert text(fold, "summary") == "Gespeicherte Werte"
    assert texts(fold, "th") == ["Feld", "Vorher", "Danach"]
    assert Enum.map(folded(view, row), &hd/1) == changed
    assert ["name", "Festgeld", "Festgeld Plus"] in folded(view, row)

    row = "#journal-entry-#{creation["id"]}"
    assert has_element?(view, "#{row} a[href='/securities/#{kept.id}']")
    assert change_lines(view, row) == []
    cells = folded(view, row)
    assert Enum.map(cells, &hd/1) == creation["after"] |> Map.keys() |> Enum.sort()
    assert Enum.all?(cells, fn [_field, before, _after] -> before == "—" end)
    assert ["name", "—", "Alder Creek Fund"] in cells

    row = "#journal-entry-#{deletion["id"]}"
    assert text(view, "#{row} .cell-kind") == "Gelöscht"
    assert change_lines(view, row) == ["gelöscht, mit allen Werten"]
    assert has_element?(view, "#{row} .cell-name", "Wertpapier #{gone.id} · Brookfield Note")
    refute has_element?(view, "#{row} .cell-name a[href^='/securities']")
    cells = folded(view, row)
    assert Enum.map(cells, &hd/1) == deletion["before"] |> Map.keys() |> Enum.sort()
    assert Enum.all?(cells, fn [_field, _before, after_value] -> after_value == "—" end)
    assert ["name", "Brookfield Note", "—"] in cells

    assert has_element?(
             view,
             "#journal-entry-#{booking["id"]} a[href='/transactions']",
             "Transaktion #{deposit.id} · Einlage 05.05.2025"
           )
  end

  # User story (#1503, N-26):
  # As the operator reading the journal after a very large write,
  # I want its entry on the page with the size of the values it left out,
  # so that one entry never stops the page, nor reads as a change of nothing.
  #
  # Acceptance criteria:
  # - The entry keeps its row, in its place among the others, and its line
  #   says the size of each image; it has no fold of values.
  # - The entries beside it show their change as before.
  test "an entry too large for the page says the size of its values", %{conn: conn} do
    change = %{resource_type: "a_later_kind", operation: :update, before: %{"name" => "Fern"}}
    older = entry!(Map.put(change, :after, %{"name" => "Moss"}))
    large = entry!(Map.put(change, :after, %{"name" => String.duplicate("x", 5_000_000)}))
    newer = entry!(Map.put(change, :after, %{"name" => "Reed"}))

    {:ok, view, _html} = live(conn, "/journal?locale=de&resource_type=a_later_kind")

    assert page_ids(view) == [newer.id, large.id, older.id]

    assert change_lines(view, "#journal-entry-#{large.id}") ==
             ["Gespeicherte Werte wegen ihrer Größe ausgelassen: vorher 1 KB, danach 4,8 MB"]

    refute has_element?(view, "#journal-entry-#{large.id} details")
    assert change_lines(view, "#journal-entry-#{older.id}") == ["name: Fern → Moss"]
  end

  # User story:
  # As the operator reading further back than one page,
  # I want the page to page as the API does — a limit, and whether more
  # matched — and to say when the list is cut,
  # so that "the newest 100" never reads as "all 100" (UX-DR26), and a link
  # with a limit reproduces what the agent read.
  #
  # Acceptance criteria:
  # - ?limit=N lists the API's rows for limit=N; when the API answers
  #   truncated, the basis line says „die neuesten N Einträge“ and
  #   „Ältere Einträge zeigen“ links the next page, limit + 100.
  # - A whole answer offers no further page.
  # - At the API's maximum (1000) no further page exists: the page says so
  #   and that a filter reaches older entries.
  test "the page pages like the API", %{conn: conn} do
    for _entry <- 1..3, do: entry!(%{})

    {:ok, view, _html} = live(conn, "/journal?locale=de&limit=2")

    assert page_ids(view) == api_ids(%{"limit" => "2"})

    assert basis(view) ==
             "Neueste zuerst · die neuesten 2 Einträge · ohne Was-wäre-wenn-Szenarien · Zeiten in UTC"

    view |> element("a[data-role='journal-more']", "Ältere Einträge zeigen") |> render_click()
    assert_patch(view, "/journal?limit=102")

    assert page_ids(view) == api_ids(%{"limit" => "102"})
    refute has_element?(view, "[data-role='journal-more']")

    # The API's maximum, over entries written as rows (inserts are what the
    # append-only journal allows).
    row = %{actor_type: :system_job, operation: :create, resource_type: "setting"}
    now = DateTime.utc_now()
    Repo.insert_all(Entry, for(_entry <- 1..1000, do: Map.put(row, :inserted_at, now)))

    html = conn |> get("/journal?locale=de&limit=1000") |> html_response(200)
    assert length(Regex.scan(~r/<tr id="journal-entry-/, html)) == 1000
    refute html =~ "journal-more\""

    assert html =~
             "Hier stehen die neuesten 1000, mehr fasst eine Seite nicht; ein Filter erreicht ältere Einträge."
  end

  # User story:
  # As the operator reading the journal on a phone,
  # I want each entry as a two-line row — time, operation and actor over
  # the entry and its change — instead of a table that scrolls sideways,
  # so that the page works at 390 px as board 03's phone frame draws it
  # (UX-DR27).
  #
  # Acceptance criteria:
  # - Beside the table, ul.phone-rows.journal-rows holds one row per entry,
  #   in the table's order.
  # - A row's first line reads „<time> · <operation> · <actor> (<token>)“,
  #   then the entry (its link) with „Nur dieser Eintrag“, then the change
  #   lines and the fold of stored values.
  # Which of the two is shown at which width is the browser's
  # (test/browser/closing_act_layout_test.exs).
  test "under 560 px the entries are two-line rows", %{conn: conn} do
    %{cash: cash} = write_some_history!()

    [entry] = api_entries(cash, "cash_account", "update")

    doc = conn |> get("/journal?locale=de") |> html_response(200) |> document()

    assert ids(doc, "ul.phone-rows.journal-rows > li.phone-row[data-entry]") ==
             ids(doc, "table.journal-table tbody tr[data-entry]")

    row = Floki.find(doc, "ul.journal-rows > li[data-entry='#{entry["id"]}']")

    assert text(row, ".phone-row__name") =~
             ~r/^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}:\d{2} · Geändert · Agent \( ?review seed ?\)$/

    assert text(row, "a[href='/portfolios']") =~ "Verrechnungskonto #{cash.id}"

    assert text(row, "a[href='/journal?resource_type=cash_account&resource_id=#{cash.id}']") ==
             "Nur dieser Eintrag"

    assert Floki.find(row, ".journal-change__line") != []
    assert Floki.find(row, "details.journal-values") != []
  end

  # User story (ADR-0062 §8):
  # As the operator reading the audit journal,
  # I want a name an agent gave drawn as text,
  # so that a name cannot turn into markup on my screen.
  #
  # Acceptance criteria:
  # - A security created with markup in its name reads that name as text, and
  #   no element the name spells is in the page.
  # - A research note, whose image names its security by id alone, reads the
  #   same name, looked up by the page.
  test "a stored name is drawn as text, a note's its security's", %{conn: conn} do
    name = ~s[<img src=x onerror="alert(1)"> Kurzfristig]
    agent = Actor.api_token_rw("review seed")
    {:ok, security} = Catalog.create_security(agent, %{name: name, currency_code: "EUR"})

    {:ok, note} =
      Knowledge.append_note(agent, %{
        security_id: security.id,
        author: "agent",
        kind: "evidence",
        body: "A synthetic finding.",
        source_quality: "primary",
        as_of: ~D[2026-08-01]
      })

    {:ok, view, html} = live(conn, "/journal?locale=de")

    assert texts(view, "table.journal-table a[href='/securities/#{security.id}']") == [
             "Research-Notiz #{note.id} · #{name}",
             "Wertpapier #{security.id} · #{name}"
           ]

    refute html =~ "<img src=x"
    refute has_element?(view, "img[src=x]")
  end

  # The stored figures the next case books, and an ISO timestamp, whose
  # seconds may read like one of them (#1593) and are no amount.
  @figures ["123.45", "124.5", "17.5", "4.95", "1234.56"]
  @timestamp ~r/\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?Z?/

  # User story (Sprint 26 P1, I22, FR-51):
  # As the operator who switched the privacy mode on before sharing my
  # screen,
  # I want the audit journal to hide every stored amount, price and
  # quantity as the bar, in its change lines and in „Gespeicherte Werte“,
  # so that opening the journal shows no figure the rest of the app hides.
  #
  # Acceptance criteria:
  # - With the mode on, a buy's price, quantity and fees and a deposit's
  #   amount appear nowhere in the page's HTML, neither on the first render
  #   nor on the connected one; the bar stands in their place and no
  #   „••••“ is drawn as text.
  # - An update's change line „price: … → …“ keeps its field name and
  #   draws both values as the bar.
  # - Ids, dates, kinds and ratios stay: the booking's date, the type
  #   „buy“ and a prediction's probability 0.70 read as stored.
  # - With the mode off, the same search finds every one of the figures.
  test "the privacy mode hides stored amounts, prices and quantities", %{conn: conn} do
    world = base_world(name: "Masked Journal")
    deposit!(world, "1234.56", ~D[2026-01-02])
    security = create_security!(name: "Synthetic Journal Fund")

    buy =
      buy!(world, security, quantity: "17.5", price: "123.45", fees: "4.95", date: ~D[2026-01-05])

    {:ok, _changed} = Ledger.update_transaction(Actor.owner_ui(), buy, %{price: "124.5"})

    {:ok, _prediction} =
      Predictions.create_prediction(Actor.owner_ui(), %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.70",
        "benchmark" => "rate:0",
        "resolves_on" => Date.to_iso8601(Date.add(Clock.today(), 60))
      })

    masked = conn |> german() |> put_preference_cookie("portfolixir_privacy", "on")
    static = masked |> get("/journal") |> html_response(200)
    {:ok, view, _html} = live(masked, "/journal")

    for html <- [static, render(view)] do
      assert figures_in(html) == [], "the journal shows a figure with the privacy mode on"

      # The page's own text; the layout's script names the stand-in text.
      main = html |> document() |> Floki.find("main") |> Floki.raw_html()
      assert main =~ ~r/class="?pf-mask/
      refute main =~ "••••"
      assert html =~ "2026-01-05"
      assert html =~ ">buy<"
      assert html =~ "0.70"
    end

    update_id =
      Repo.one!(
        from(e in Entry,
          where:
            e.resource_type == "transaction" and e.resource_id == ^to_string(buy.id) and
              e.operation == :update,
          select: e.id
        )
      )

    line = view |> element("#journal-entry-#{update_id} .journal-change__line") |> render()
    assert line =~ "price"
    assert length(Regex.scan(~r/class="?pf-mask/, line)) == 2

    plain = conn |> get("/journal") |> html_response(200)
    assert figures_in(plain) == @figures
  end

  defp figures_in(html) do
    text = String.replace(html, @timestamp, "")
    Enum.filter(@figures, &String.contains?(text, &1))
  end

  # -- helpers ------------------------------------------------------------------

  # A short synthetic history: the operator creates two securities and a
  # cash account, the agent renames one security, deletes the other and
  # renames the cash account.
  defp write_some_history! do
    owner = Actor.owner_ui()
    agent = Actor.api_token_rw("review seed")

    {:ok, portfolio} =
      Portfolios.create_portfolio(owner, %{name: "Main", base_currency_code: "EUR"})

    {:ok, kept} =
      Catalog.create_security(owner, %{name: "Alder Creek Fund", currency_code: "EUR"})

    {:ok, gone} = Catalog.create_security(owner, %{name: "Brookfield Note", currency_code: "EUR"})

    {:ok, cash} =
      Portfolios.create_cash_account(owner, %{
        portfolio_id: portfolio.id,
        name: "Festgeld",
        currency_code: "EUR"
      })

    {:ok, kept} = Catalog.update_security(agent, kept, %{name: "Alder Creek Fund A"})
    {:ok, _} = Catalog.delete_security(agent, gone)
    {:ok, cash} = Portfolios.update_cash_account(agent, cash, %{name: "Festgeld Plus"})

    {:ok, deposit} =
      Ledger.create_transaction(agent, %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        type: "deposit",
        date: ~D[2025-05-05],
        gross_amount: "600.00",
        currency_code: "EUR"
      })

    %{kept: kept, gone: gone, cash: cash, deposit: deposit}
  end

  # One stored entry, past the writers.
  defp entry!(fields) do
    Repo.insert!(
      struct!(
        %Entry{actor_type: :owner_ui, operation: :create, resource_type: "setting"},
        fields
      )
    )
  end

  defp api_entries(%{id: id}, kind, operation) do
    api_data("/api/v1/journal", %{
      "resource_type" => kind,
      "resource_id" => "#{id}",
      "operation" => operation
    })
  end

  defp api_ids(params), do: Enum.map(api_data("/api/v1/journal", params), & &1["id"])

  defp page_ids(view), do: view |> document() |> ids("table.journal-table tbody tr[data-entry]")

  defp ids(doc, selector) do
    doc
    |> Floki.find(selector)
    |> Enum.flat_map(&Floki.attribute(&1, "data-entry"))
    |> Enum.map(&String.to_integer/1)
  end

  defp basis(view), do: text(view, "[data-role='journal-basis']")

  defp row_text(view, id), do: view |> element("#journal-entry-#{id}") |> text()

  # The change lines as they read on screen; the arrow's spoken words
  # („geändert in“) are for a screen reader only.
  defp change_lines(view, row) do
    view
    |> element(row)
    |> document()
    |> Floki.filter_out(".visually-hidden")
    |> texts(".journal-change__line", sep: "")
  end

  # The fold of stored values, `[field, before, after]` per row.
  defp folded(view, row) do
    view
    |> element("#{row} details.journal-values")
    |> document()
    |> Floki.find("tbody tr")
    |> Enum.map(&texts(&1, "td"))
  end
end
