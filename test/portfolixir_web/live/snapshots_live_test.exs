defmodule PortfolixirWeb.SnapshotsLiveTest do
  # The page „Snapshots“: the comparison against a frozen state, the list
  # that picks and deletes, the form that freezes, and the page's address. The
  # comparison's own states are dashboard/widgets/snapshot_comparison_test, its
  # figures test/portfolixir/portfolios/snapshot_comparison_test; that a form
  # opened by a link stops below the sticky top bar is
  # test/browser/widget_links_arrive_test. Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, lines: 2, node!: 2, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Snapshots

  # What a whole amount is to the cent, which a screen reader reads.
  @exact ".whole-amount__exact"
  @comparison "[data-role='snapshot-comparison'] "
  @row "[data-role='snapshot-row']"
  @alert "#snapshots-action-result-alert[role='alert']"

  defp snapshot!(name, as_of, view_id \\ nil) do
    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: name, as_of: as_of, view_id: view_id})

    snapshot
  end

  defp compared(view), do: text(view, @comparison <> "h2", sep: "")

  defp disclosure_open?(view),
    do: view |> node!("details.snapshot-create") |> Floki.attribute("open") != []

  # Opens the row's menu and presses its one entry.
  defp delete_from_menu(view, snapshot) do
    view |> element("#snapshot-kebab-#{snapshot.id}") |> render_click()
    view |> element("[role='menu'] button[phx-click='delete_snapshot']") |> render_click()
  end

  # User story (ADR-0027; #671, #708, #796, #1321):
  # As a local portfolio maintainer who restructured the depot,
  # I want the Snapshots tab to open on the comparison with the newest frozen
  # state: what is held now, what holding would have made, what the trades cost,
  # on a stated basis and with what is left out named,
  # so that "was the restructuring worth it?" is answered without a click.
  #
  # Acceptance criteria:
  # - The comparison stands above the list. It shows the real return, the
  #   frozen one, its values then and today under the chart, and, where trades cost
  #   something, the return before those costs, the costs and whether they are
  #   earned back, together (ADR-0027 amendment of 2026-08-15 §4).
  # - The cost definition and the limitation sit behind the heading's ⓘ, the
  #   page's explanation behind the list's; the basis is a line under the chart.
  # - The positions left out are the one note.
  # - The chart's data is also a table of weekly rows behind a disclosure that
  #   says what it is for (UX-DR10).
  # - A returned amount has a text space before its currency.
  test "the page opens on the whole comparison, in the operator's language", %{conn: conn} do
    # Five shares at 110 on the snapshot's day, and two positions without a
    # quote, 60 in all. Five days later one more share for 110 and a fee of
    # 40; five days after that a close of 120.
    #   frozen: 5 x 120 / (5 x 110) - 1 = +9.1 %
    #   real, before the fee: 780 / 720 - 1 = +8.3 %
    #   real: 720 / 760 x 780 / 720 - 1 = +2.6 %
    world = base_world()
    stock = create_security!(name: "EUR Stock", ticker: nil)
    deposit!(world, "610", day(-60))
    buy!(world, stock, quantity: "5", price: "110", date: day(-60))

    for name <- ["Unquoted Alpha", "Unquoted Beta"] do
      unquoted = create_security!(name: name, ticker: nil)
      buy!(world, unquoted, quantity: "3", price: "10", date: day(-50))
    end

    put_quotes!(stock, [{day(-60), "110"}, {day(-10), "120"}])
    snapshot!("Before restructuring", day(-20))
    deposit!(world, "150", day(-15))
    buy!(world, stock, quantity: "1", price: "110", date: day(-15), fees: "40")

    [iso, dotted] = for format <- ["%Y-%m-%d", "%d.%m.%Y"], do: &Calendar.strftime(&1, format)
    {then, damals} = {iso.(day(-20)), dotted.(day(-20))}

    page = [
      {@comparison <> "header h2", "Comparison against “Before restructuring”",
       "Vergleich gegen „Before restructuring“"},
      {@comparison <> "[data-role='comparison-scope']", "Everything · #{then}",
       "Alles · #{damals}"},
      {@comparison <> "[data-role='kpi-real']", "Real (TTWROR) +2.6% net, all costs included",
       "Real (TTWROR) +2,6\u00A0% netto, alle Kosten enthalten"},
      {@comparison <> "[data-role='kpi-frozen']", "Frozen (buy-and-hold) +9.1%",
       "Eingefroren (Buy-and-hold) +9,1\u00A0%"},
      {@comparison <> "[data-role='comparison-values'] .figure-grid__cell:first-child dt",
       "Frozen holdings on #{then}", "Eingefrorene Bestände am #{damals}"},
      {@comparison <> "[data-role='comparison-values'] .figure-grid__cell:first-child #{@exact}",
       "550.00", "550,00"},
      {@comparison <> "[data-role='comparison-values'] .figure-grid__cell:last-child dt",
       "Frozen holdings today", "Eingefrorene Bestände heute"},
      {@comparison <> "[data-role='comparison-values'] .figure-grid__cell:last-child #{@exact}",
       "600.00", "600,00"},
      {@comparison <> "[data-role='pre-cost-return']",
       "Real before transaction costs +8.3% fees and taxes on trades excluded",
       "Real vor Transaktionskosten +8,3\u00A0% Gebühren und Steuern auf Handelsgeschäfte ausgenommen"},
      {@comparison <> "[data-role='transaction-costs'] dt", "Transaction costs",
       "Transaktionskosten"},
      {@comparison <> "[data-role='transaction-costs'] #{@exact}", "40.00", "40,00"},
      {@comparison <> "[data-role='transaction-costs'] .figure-grid__line",
       "Earned back? Behind even before costs",
       "Wieder verdient? Nein, auch ohne Kosten im Rückstand"},
      {@comparison <> ".comparison-notes > .data-note--clamped .data-note__text",
       "Not included: 2 positions with no usable quote or exchange rate at the as-of date — Unquoted Alpha, Unquoted Beta",
       "Nicht enthalten: 2 Positionen ohne verwendbaren Kurs oder Wechselkurs zum Stichtag — Unquoted Alpha, Unquoted Beta"},
      {@comparison <> "[data-role='comparison-legend']", "Frozen (buy-and-hold) Real (TTWROR)",
       "Eingefroren (Buy-and-hold) Real (TTWROR)"},
      {@comparison <> "[data-role='comparison-basis']",
       "since #{then} · in EUR · gross, price development only",
       "seit #{damals} · in EUR · brutto, nur Kursentwicklung"},
      {@comparison <> "[data-role='comparison-disclosure'] > summary.disclosure-summary",
       "Data as table", "Daten als Tabelle"},
      {@comparison <> "[data-role='disclosure-purpose']",
       "Both series as weekly rows — the chart data without the chart.",
       "Beide Reihen als Wochenzeilen — die Chartdaten ohne den Chart."},
      {"[data-role='snapshots-info'] > [role='tooltip']",
       "A snapshot freezes the holdings held on a date — as a marker on the ledger, copying nothing. A later comparison shows whether keeping them would have beaten the real performance.",
       "Ein Snapshot friert die Bestände eines Stichtags ein — als Marker im Ledger, ohne etwas zu kopieren. Ein späterer Vergleich zeigt, ob Halten die reale Performance geschlagen hätte."},
      {"details.snapshot-create > summary.disclosure-summary", "New snapshot", "Neuer Snapshot"}
    ]

    {:ok, view, _html} = live(conn, "/snapshots")
    {:ok, view_de, _html} = live(german(conn), "/snapshots")

    for {selector, english, german} <- page do
      assert {selector, text(view, selector, sep: "")} == {selector, english}
      assert {selector, text(view_de, selector, sep: "")} == {selector, german}
    end

    info = @comparison <> ".section-title > [data-role='section-info'] > [role='tooltip']"

    assert lines(view, info) == [
             "Real (TTWROR): net, all costs included. Real before transaction costs: fees and taxes on trades excluded.",
             "Transaction costs = fees and taxes booked on trades since then; standalone fees, taxes and dividend withholding stay inside the return on both sides",
             "The comparison is gross and price development only — dividends are not yet included."
           ]

    assert lines(view_de, info) == [
             "Real (TTWROR): netto, alle Kosten enthalten. Real vor Transaktionskosten: Gebühren und Steuern auf Handelsgeschäfte ausgenommen.",
             "Transaktionskosten = seitdem auf Handelsgeschäften gebuchte Gebühren und Steuern; eigenständige Gebühren, Steuern und Quellensteuer auf Dividenden bleiben auf beiden Seiten in der Rendite",
             "Der Vergleich ist brutto und nur Kursentwicklung — Dividenden sind noch nicht enthalten."
           ]

    assert has_element?(view, @comparison <> "figure svg[role='img'] .quote-line")

    # Every seventh day from the snapshot's on, and today.
    assert texts(view, @comparison <> "[data-role='comparison-table'] tbody tr") == [
             "#{then} 550.00 0.0% 0.0%",
             "#{iso.(day(-13))} 550.00 0.0% −5.3%",
             "#{iso.(day(-6))} 600.00 +9.1% +2.6%",
             "#{iso.(day(0))} 600.00 +9.1% +2.6%"
           ]

    assert view
           |> document()
           |> Floki.find("[data-role='snapshot-comparison'], [data-role='snapshot-list']")
           |> Floki.attribute("data-role") == ["snapshot-comparison", "snapshot-list"]
  end

  # User story (#796):
  # As a local portfolio maintainer with several frozen states,
  # I want the newest compared at once and any other a click away,
  # so that each comparison has an address of its own.
  #
  # Acceptance criteria:
  # - The list names each snapshot's scope and day, newest first, and marks the
  #   one compared, and it alone.
  # - A row's name leads to that snapshot's address and swaps the comparison;
  #   opening the address opens that comparison.
  test "the list opens on the newest snapshot, and a row's name compares another", %{conn: conn} do
    base_world()
    stocks = view!("Stocks", :all)
    older = snapshot!("Year start", day(-40), stocks.id)
    snapshot!("Before restructuring", day(-20))

    {:ok, view, _html} = live(conn, "/snapshots")

    assert compared(view) == "Comparison against “Before restructuring”"

    assert texts(view, @row) == [
             "Before restructuring In comparison Everything #{day(-20)}",
             "Year start #{stocks.name} #{day(-40)}"
           ]

    assert text(view, @row <> ".is-selected") =~ "Before restructuring In comparison"

    view |> element("a[data-role='snapshot-select']", "Year start") |> render_click()
    assert_patch(view, "/snapshots?snapshot=#{older.id}")

    {:ok, opened, _html} = live(conn, "/snapshots?snapshot=#{older.id}")

    for page <- [view, opened] do
      assert compared(page) == "Comparison against “Year start”"
      assert text(page, @comparison <> "[data-role='comparison-scope']") =~ stocks.name
      assert text(page, @row <> ".is-selected") =~ "Year start In comparison"
    end
  end

  # User story (ADR-0027, #796, #836):
  # As a local portfolio maintainer clearing out old markers,
  # I want a snapshot's deletion in its row's menu, behind a question,
  # so that no row carries a button that deletes at a slip.
  #
  # Acceptance criteria:
  # - The row's button says whether its menu is open: `aria-expanded` is
  #   "false" or "true", never absent or without a value.
  # - "Delete" is in that menu alone and asks first.
  # - Deleting another snapshot leaves the comparison picked on screen; deleting
  #   the one compared falls back to the newest; without one there is no
  #   comparison.
  test "a snapshot is deleted from its row's menu", %{conn: conn} do
    base_world()
    chosen = snapshot!("Year start", day(-60))
    other = snapshot!("Spring", day(-40))
    newest = snapshot!("Before restructuring", day(-20))

    {:ok, view, _html} = live(conn, "/snapshots?snapshot=#{chosen.id}")

    kebab = "#snapshot-kebab-#{other.id}"
    assert attribute(view, kebab, "aria-expanded") == "false"
    assert texts(view, "[role='menu'], button[phx-click='delete_snapshot']") == []

    view |> element(kebab) |> render_click()
    assert attribute(view, kebab, "aria-expanded") == "true"
    assert text(view, "[role='menu']") == "Delete"

    assert attribute(view, "[role='menu'] button", "data-confirm") ==
             "Delete this snapshot marker? No transactions are affected."

    delete_from_menu(view, other)
    assert Enum.map(Snapshots.list_snapshots(), & &1.name) == [newest.name, chosen.name]
    assert compared(view) == "Comparison against “Year start”"

    delete_from_menu(view, chosen)
    assert_patch(view, "/snapshots")
    assert compared(view) == "Comparison against “Before restructuring”"

    delete_from_menu(view, newest)
    assert Snapshots.list_snapshots() == []
    assert texts(view, Enum.join([@row, @comparison], ", ")) == []
  end

  # Acceptance criteria (ADR-0027):
  # - Deleting a snapshot already gone, by another tab, the API or the agent,
  #   takes its row away without an error.
  # - An id that is no number deletes nothing.
  test "deleting a snapshot already deleted elsewhere takes its row away", %{conn: conn} do
    base_world()
    snapshot = snapshot!("Racy", day(-20))
    {:ok, view, _html} = live(conn, "/snapshots")

    assert render_click(view, "delete_snapshot", %{"id" => "abc"}) =~ "Racy"
    assert [_] = Snapshots.list_snapshots()

    {:ok, _} = Snapshots.delete_snapshot(Actor.owner_ui(), snapshot.id)
    delete_from_menu(view, snapshot)

    assert texts(view, @row) == []
    assert text(view, @alert) == ""
  end

  # Acceptance criteria (ADR-0027; #1366):
  # - Picking a snapshot that is gone, and an address that names none, say so
  #   in the page's alert region; the page stays, without a comparison.
  # - The note's × closes it.
  test "a snapshot deleted elsewhere cannot be compared, and the page says so", %{conn: conn} do
    base_world()
    snapshot = snapshot!("Fleeting", day(-20))
    {:ok, view, _html} = live(conn, "/snapshots")
    {:ok, _} = Snapshots.delete_snapshot(Actor.owner_ui(), snapshot.id)

    view |> element("a[data-role='snapshot-select']", "Fleeting") |> render_click()
    {:ok, opened, _html} = live(conn, "/snapshots?snapshot=#{snapshot.id}")

    for page <- [view, opened] do
      assert text(page, @alert) =~ "Could not load the comparison"
      assert texts(page, @comparison) == []

      page |> element("[data-role='result-dismiss']") |> render_click()
      refute has_element?(page, "[data-role='result-dismiss']")
      assert has_element?(page, "#snapshot-create-form")
    end
  end

  # User story (ADR-0027; Sprint 42, ADR-0062's amendment of 2026-12-17):
  # As a local portfolio maintainer about to restructure,
  # I want to freeze the state under a name and see it compared,
  # so that the form's visit ends with the save.
  #
  # Acceptance criteria:
  # - A save stores the name, the day and the scope, lists the new snapshot and
  #   compares it at its address; the form is closed.
  # - A save from `/snapshots?form=new` replaces that address in the history, so
  #   back does not reopen the empty form; one from the form opened by hand
  #   leaves the comparison it came from a step back.
  test "a save stores the snapshot, compares it and closes the form", %{conn: conn} do
    base_world()
    stocks = view!("Stocks", :all)

    # The address the form stands on, what is typed, and how the save writes
    # the history. The first is the page's first snapshot.
    for {address, name, as_of, view_id, kind} <- [
          {"/snapshots?form=new", "Nach dem Verkauf", day(0), nil, :replace},
          {"/snapshots", "Vor dem Verkauf", day(-10), stocks.id, :push}
        ] do
      {:ok, view, _html} = live(conn, address)

      view
      |> form("#snapshot-create-form",
        snapshot: %{name: name, as_of: Date.to_iso8601(as_of), view_id: view_id || ""}
      )
      |> render_submit()

      assert %{id: id, as_of: ^as_of, view_id: ^view_id} =
               Enum.find(Snapshots.list_snapshots(), &(&1.name == name))

      assert patch_kind(view, "/snapshots?snapshot=#{id}") == kind, address
      assert compared(view) == "Comparison against “#{name}”"
      assert text(view, @row <> ".is-selected") =~ name
      refute disclosure_open?(view), address
    end
  end

  # How a patch writes the history: `assert_patch/2` matches the client
  # proxy's message on its address alone, and that message carries the
  # patch's `kind` too (`:replace` for `push_patch(..., replace: true)`,
  # `:push` otherwise), as the browser's LiveView client receives it.
  defp patch_kind(view, to) do
    %{proxy: {ref, topic, _}} = view
    assert_receive {^ref, {:patch, ^topic, %{to: ^to, kind: kind}}}
    kind
  end

  # User story (ADR-0027; Sprint 42 closing act, lens 2 F3):
  # As the operator whose new snapshot is refused,
  # I want the form to stay open with what I typed beside the error,
  # so that I correct the one field instead of typing all of it again.
  #
  # Acceptance criteria:
  # - The error is an alert that names the field; that field, and it alone, is
  #   marked invalid and points at the error.
  # - The name, the day and the scope stand as typed; nothing is stored.
  test "a refused save keeps the form open, the error beside what was typed", %{conn: conn} do
    base_world()
    stocks = view!("Stocks", :all)
    # A name is unique within its scope.
    snapshot!("Twice", day(-20), stocks.id)

    for {name, as_of, field, error} <- [
          {"Twice", "2026-03-01", "name", "name has already been taken"},
          {"Probe A", "2099-01-01", "as_of", "as_of must not lie in the future"}
        ] do
      {:ok, view, _html} = live(conn, "/snapshots")
      refute disclosure_open?(view)

      view
      |> form("#snapshot-create-form",
        snapshot: %{name: name, as_of: as_of, view_id: stocks.id}
      )
      |> render_submit()

      assert disclosure_open?(view), field
      assert text(view, "#snapshot-form-error[role='alert']") == error

      invalid = "#snapshot-create-form [aria-invalid='true']"
      assert attribute(view, invalid, "name") == "snapshot[#{field}]"
      assert attribute(view, invalid, "aria-describedby") == "snapshot-form-error"

      assert attribute(view, "[name='snapshot[name]']", "value") == name
      assert attribute(view, "[name='snapshot[as_of]']", "value") == as_of
      assert text(view, "[name='snapshot[view_id]'] option[selected]") == stocks.name
      assert [_twice] = Snapshots.list_snapshots()
    end
  end

  test "without an account the page says what a snapshot needs", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/snapshots")
    assert html =~ "Snapshots need a depot with a cash account."
  end

  # User story (Sprint 42 L1; ADR-0062's amendment of 2026-12-17, point 3):
  # As the operator who followed „Neuer Snapshot →“ from a dashboard,
  # I want the page to open with its form open and the first field focused,
  # so that I name the snapshot at once instead of finding the disclosure far
  # down the page.
  #
  # Acceptance criteria:
  # - `form=new` opens the disclosure and focuses the name (the layout's
  #   `phx:focus-into-view`). The comparison is the newest's, as without `form`.
  # - Opening writes nothing.
  # - Without `form` the disclosure is closed.
  test "form=new opens the form, its first field focused", %{conn: conn} do
    base_world()
    snapshot!("Vor dem Verkauf", day(-10))

    {:ok, closed, _html} = live(conn, "/snapshots")
    refute disclosure_open?(closed)

    {:ok, view, _html} = live(conn, "/snapshots?form=new")

    assert disclosure_open?(view)
    assert has_element?(view, "details.snapshot-create form input#snapshot-create-name")
    assert_push_event(view, "focus-into-view", %{id: "snapshot-create-name"})
    assert compared(view) == "Comparison against “Vor dem Verkauf”"
    assert [_] = Snapshots.list_snapshots()
  end

  # Acceptance criteria (Sprint 42 L1):
  # - Any other `form` leaves the page as it is: the disclosure closed, no
  #   field focused.
  test "an unknown form opens the page as it is", %{conn: conn} do
    base_world()
    {:ok, view, _html} = live(conn, "/snapshots")

    for form <- ["New", "new ", "", "statement", "new;order"] do
      render_patch(view, "/snapshots?" <> URI.encode_query(form: form))

      refute disclosure_open?(view), form
      # What a patch pushes has arrived when its markup is back: no wait.
      refute_push_event(view, "focus-into-view", %{id: _id}, 0)
    end

    render_patch(view, "/snapshots?form=new")
    assert disclosure_open?(view)
    assert_push_event(view, "focus-into-view", %{id: "snapshot-create-name"}, 0)
  end
end
