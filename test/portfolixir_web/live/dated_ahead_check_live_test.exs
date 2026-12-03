defmodule PortfolixirWeb.DatedAheadCheckLiveTest do
  # #1509 (the architecture review of 2026-11-24, R-002; ADR-0004's
  # amendment of 2026-12-03, point 2): the check of bookings dated after
  # today gets its human view in the ledger checks' pattern (Sprint 23 V1,
  # board ux-design-2026-11-02-sprint23/01 ①a): a finding on the Overview's
  # data-quality line whose count is the read's row count, its link the
  # history filtered to exactly the read's rows, and a clamped note with
  # the read's note and remedy in the operator's words. A booking dated
  # ahead is named, not refused: a value-dated one is correct as it stands,
  # so the finding is at attention severity, not problem. Every name and
  # figure is synthetic.
  use PortfolixirWeb.ConnCase

  # The Overview at L, where the data-quality line draws its full sentences
  # (as `ledger_checks_live_test.exs` opens it).
  setup {Portfolixir.DashboardFixtures, :overview_at_m}

  import Ecto.Query, only: [where: 3]
  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Transactions.LedgerChecks

  defp german(conn),
    do:
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

  defp text(view, selector) do
    view
    |> element(selector)
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp read_rows(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get("/api/v1/transactions/dated_ahead")
    |> json_response(200)
    |> get_in(["data", "rows"])
  end

  defp history_ids(view) do
    view
    |> element("#transaction-list")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.attribute("tr[data-transaction]", "data-transaction")
    |> Enum.map(&String.to_integer/1)
    |> Enum.sort()
  end

  defp overview(conn) do
    {:ok, view, _html} = live(conn, "/")
    render_async(view)
    view
  end

  defp ahead(days), do: Date.add(Clock.today(), days)

  # User story (#1509, R-002):
  # As the operator reading the Overview,
  # I want the bookings dated after today named on the data-quality line,
  # with a link to exactly those bookings,
  # so that I see why the balance and the holdings do not show them yet,
  # and find a mistyped date.
  #
  # Acceptance criteria:
  # - Above zero the line names „eine Buchung mit Datum nach heute“ with
  #   „— sie zählt ab ihrem Datum“, linking to
  #   /transactions?dq=dated_ahead, at attention severity; two read in the
  #   plural; the count equals the read's row count.
  # - The filtered history shows exactly the read's ids, a clamped
  #   attention note with the read's note and remedy in the operator's
  #   words and „Alle Buchungen zeigen“, and the row's second line „zählt
  #   ab <date>“.
  # - At zero the finding is absent and the read is empty.
  test "a booking dated after today is an attention finding that opens the history on its rows",
       %{conn: conn} do
    world = base_world(name: "Ahead World", cash_name: "AW Cash", depot_name: "AW Depot")
    today_row = deposit!(world, "40.00", Clock.today())

    assert read_rows(conn) == []
    view = overview(conn)
    refute has_element?(view, ~s(#dashboard-dq-line [data-role="dq-dated-ahead"]))

    first = deposit!(world, "500.00", ahead(5))

    rows = read_rows(conn)
    assert Enum.map(rows, & &1["id"]) == [first.id]
    assert LedgerChecks.count("dated_ahead") == length(rows)

    view = overview(german(conn))

    assert has_element?(
             view,
             ~s(#dashboard-dq-line a[data-role="dq-dated-ahead"][href="/transactions?dq=dated_ahead"]),
             "eine Buchung mit Datum nach heute"
           )

    assert text(view, ~s(#dashboard-dq-line [data-effect-of="dq-dated-ahead"])) ==
             "— sie zählt ab ihrem Datum"

    assert has_element?(view, "#dashboard-data-quality .widget-findings__row.is-attention")
    refute has_element?(view, "#dashboard-data-quality .widget-findings__row.is-problem")

    {:ok, history, _html} = live(german(conn), "/transactions?dq=dated_ahead")

    assert history_ids(history) == [first.id]
    refute has_element?(history, ~s(tr[data-transaction="#{today_row.id}"]))
    assert has_element?(history, "#transaction-dq-note.data-note--attention.data-note--clamped")

    assert text(history, "#transaction-dq-note-text") ==
             "Gefiltert: 1 Buchung mit Datum nach heute — jede zählt ab ihrem Datum: bis " <>
               "dahin steht sie in keinem Saldo, keinem Bestand und keiner Summe, wie die " <>
               "Performance sie erst an ihrem Tag bucht. Eine valutierte Buchung ist so " <>
               "richtig; ein vertipptes Datum selbst korrigieren (Bearbeiten). Heute ist der " <>
               "Tag des Servers in seiner Zeitzone, mit leerem TZ der Tag in UTC. Nichts wird " <>
               "automatisch geändert."

    assert has_element?(
             history,
             ~s(#transaction-dq-note .data-note__actions a[href="/transactions"]),
             "Alle Buchungen zeigen"
           )

    assert text(history, ~s(tr[data-transaction="#{first.id}"] [data-role="dq-figure"])) ==
             "zählt ab #{Format.date(ahead(5), "de")}"

    # A second one: the count and the plural follow the read.
    second = deposit!(world, "25.00", ahead(9))
    assert length(read_rows(conn)) == 2

    view = overview(german(conn))

    assert text(view, ~s(#dashboard-dq-line a[data-role="dq-dated-ahead"])) ==
             "2 Buchungen mit Datum nach heute"

    assert text(view, ~s(#dashboard-dq-line [data-effect-of="dq-dated-ahead"])) ==
             "— sie zählen ab ihrem Datum"

    {:ok, history, _html} = live(conn, "/transactions?dq=dated_ahead")
    assert history_ids(history) == Enum.sort([first.id, second.id])

    assert text(history, "#transaction-dq-note-text") =~
             "Filtered: 2 bookings dated after today — each counts from its date"

    assert text(history, ~s(tr[data-transaction="#{second.id}"] [data-role="dq-figure"])) ==
             "counts from #{Format.date(ahead(9), "en")}"
  end

  # A split booked today whose rows are then dated tomorrow, as an
  # upgraded instance under another time zone can hold them.
  defp split_dated_ahead!(security) do
    {:ok, rows} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: Clock.today(),
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    ids = Enum.map(rows, & &1.id)

    {:ok, _updated} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Transaction
        |> where([t], t.id in ^ids)
        |> Repo.update_all(set: [date: ahead(1)])
      end)

    ids
  end

  # User story (Sprint 33 closing act, lane D, finding 4):
  # As the operator reading the filtered history,
  # I want the note to say how a split dated ahead is corrected,
  # so that I do not try „Bearbeiten“ on a row that refuses it.
  #
  # Acceptance criteria:
  # - With a split row among the listed bookings the note adds, in German,
  #   „Ein Split lehnt die Bearbeitung ab: ihn ganz löschen (Split
  #   löschen) und mit seinem Datum neu erfassen (Split erfassen).“, and
  #   the same sentence in English; without one the note stays as it is
  #   (the test above).
  test "a split dated ahead adds the split's correction to the note", %{conn: conn} do
    world = base_world(name: "Ahead Split", cash_name: "AS Cash", depot_name: "AS Depot")
    security = create_security!(name: "Ahead Split Equity", ticker: "ASE")
    deposit!(world, "1000.00", ahead(-10))
    buy!(world, security, quantity: "10", price: "100", date: ahead(-3))
    split_dated_ahead!(security)

    {:ok, history, _html} = live(german(conn), "/transactions?dq=dated_ahead")

    assert text(history, "#transaction-dq-note-text") =~
             "Nichts wird automatisch geändert. Ein Split lehnt die Bearbeitung ab: ihn ganz " <>
               "löschen (Split löschen) und mit seinem Datum neu erfassen (Split erfassen)."

    {:ok, history, _html} = live(conn, "/transactions?dq=dated_ahead")

    assert text(history, "#transaction-dq-note-text") =~
             "Nothing is changed automatically. A split refuses the edit: delete it whole " <>
               "(Delete split) and record it again with its date (Record split)."
  end
end
