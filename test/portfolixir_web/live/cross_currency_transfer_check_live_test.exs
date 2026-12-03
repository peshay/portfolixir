defmodule PortfolixirWeb.CrossCurrencyTransferCheckLiveTest do
  # #1490 (the security review of 2026-11-11, N-02, and its D-2): the
  # read-only check of cash transfers between two currencies gets its human
  # view in the ledger checks' pattern (Sprint 23 V1, board
  # ux-design-2026-11-02-sprint23/01 ①a): a problem finding on the
  # Overview's data-quality line whose count is the read's row count, its
  # link the history filtered to exactly the read's rows, and a clamped
  # problem note with the read's note and remedy in the operator's words.
  # Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase

  # The Overview at L, where the data-quality line draws its full sentences
  # (as `ledger_checks_live_test.exs` opens it).
  setup {Portfolixir.DashboardFixtures, :overview_at_m}

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo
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
    |> get("/api/v1/transactions/cross_currency_transfer")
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

  # A transfer stored before the refusal, inserted below the ledger the way
  # the other checks' tests store a pre-guard row.
  defp insert_cross_currency_transfer!(world, from, to, date) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: date,
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: Decimal.new("100.00"),
          currency_code: "EUR",
          settlement_fx_rate: Decimal.new("1.1")
        })
      end)

    row
  end

  # User story (#1490, N-02):
  # As the operator reading the Overview,
  # I want the cash transfers stored between accounts of two currencies
  # named on the data-quality line, with a link to exactly those bookings,
  # so that a transfer that moved one amount in two currencies is seen and
  # corrected by me, never rewritten behind my back.
  #
  # Acceptance criteria:
  # - Above zero the line names „eine Umbuchung zwischen Konten zweier
  #   Währungen“ with „— sie bewegt einen Betrag in zwei Währungen“, linking
  #   to /transactions?dq=cross_currency_transfer, at problem severity; two
  #   read in the plural; the count equals the read's row count.
  # - The filtered history shows exactly the read's ids, a clamped problem
  #   note with the read's note and remedy in the operator's words and
  #   „Alle Buchungen zeigen“, and the row's second line „abgebucht in USD,
  #   gutgeschrieben in EUR“.
  # - At zero the finding is absent and the read is empty.
  test "a transfer across two currencies is a problem finding that opens the history on its rows",
       %{conn: conn} do
    world = base_world(name: "Transfer World", cash_name: "Euro Cash", depot_name: "TW Depot")

    {:ok, dollars} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Dollar Cash",
        currency_code: "USD"
      })

    {:ok, savings} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Euro Savings",
        currency_code: "EUR"
      })

    assert read_rows(conn) == []
    view = overview(conn)
    refute has_element?(view, ~s(#dashboard-dq-line [data-role="dq-cross-currency-transfer"]))

    first = insert_cross_currency_transfer!(world, dollars, world.cash, ~D[2026-03-02])

    {:ok, other} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        type: "cash_transfer",
        date: ~D[2026-03-03],
        cash_account_id: world.cash.id,
        counter_cash_account_id: savings.id,
        gross_amount: "50.00",
        currency_code: "EUR"
      })

    rows = read_rows(conn)
    assert Enum.map(rows, & &1["id"]) == [first.id]
    assert LedgerChecks.count("cross_currency_transfer") == length(rows)

    view = overview(german(conn))

    assert has_element?(
             view,
             ~s(#dashboard-dq-line a[data-role="dq-cross-currency-transfer"][href="/transactions?dq=cross_currency_transfer"]),
             "eine Umbuchung zwischen Konten zweier Währungen"
           )

    assert text(view, ~s(#dashboard-dq-line [data-effect-of="dq-cross-currency-transfer"])) ==
             "— sie bewegt einen Betrag in zwei Währungen"

    assert has_element?(view, "#dashboard-data-quality .widget-findings__row.is-problem")

    {:ok, history, _html} = live(german(conn), "/transactions?dq=cross_currency_transfer")

    assert history_ids(history) == [first.id]
    refute has_element?(history, ~s(tr[data-transaction="#{other.id}"]))
    assert has_element?(history, "#transaction-dq-note.data-note--problem.data-note--clamped")

    assert text(history, "#transaction-dq-note-text") ==
             "Gefiltert: 1 Umbuchung zwischen Konten zweier Währungen — das Hauptbuch bucht " <>
               "den einen Betrag vom sendenden Konto ab und dem empfangenden gut, jeweils in " <>
               "dessen Währung, und wendet nie einen Kurs an; so ändert sich der Gesamtwert " <>
               "ohne Einlage oder Entnahme. Jede selbst korrigieren: die Umbuchung löschen und " <>
               "erfassen, was geschah, etwa eine Entnahme und eine Einlage, jede in der " <>
               "Währung ihres Kontos. Nichts wird automatisch geändert."

    assert has_element?(
             history,
             ~s(#transaction-dq-note .data-note__actions a[href="/transactions"]),
             "Alle Buchungen zeigen"
           )

    assert text(history, ~s(tr[data-transaction="#{first.id}"] [data-role="dq-figure"])) ==
             "abgebucht in USD, gutgeschrieben in EUR"

    assert text(history, ~s(li[data-transaction="#{first.id}"] [data-role="dq-figure"])) ==
             "abgebucht in USD, gutgeschrieben in EUR"

    # A second one: the count and the plural follow the read.
    second = insert_cross_currency_transfer!(world, dollars, savings, ~D[2026-03-04])
    assert length(read_rows(conn)) == 2

    view = overview(german(conn))

    assert text(view, ~s(#dashboard-dq-line a[data-role="dq-cross-currency-transfer"])) ==
             "2 Umbuchungen zwischen Konten zweier Währungen"

    assert text(view, ~s(#dashboard-dq-line [data-effect-of="dq-cross-currency-transfer"])) ==
             "— sie bewegen einen Betrag in zwei Währungen"

    {:ok, history, _html} = live(conn, "/transactions?dq=cross_currency_transfer")
    assert history_ids(history) == Enum.sort([first.id, second.id])

    assert text(history, "#transaction-dq-note-text") =~
             "Filtered: 2 cash transfers between accounts of two currencies — the ledger moves " <>
               "the one amount out of the sending account"

    assert text(history, ~s(tr[data-transaction="#{second.id}"] [data-role="dq-figure"])) ==
             "leaves in USD, arrives in EUR"
  end

  # User story (Sprint 33 closing act, the UAT persona at 393 px):
  # As the operator reading the filtered history on a phone,
  # I want the two-currency line under the amount to wrap on its own line,
  # so that it does not widen the figures and break the date and the kind
  # („Umbuchun / g“) in the row's first column.
  #
  # Acceptance criteria:
  # - On a phone row the check's line („abgebucht in USD, gutgeschrieben
  #   in EUR“) is the row's own note (`.phone-row__note`, a child of the
  #   row), not a figure in `.phone-row__figures`, whose width is the
  #   amount's alone.
  # - The stylesheet sets the note on the row's second grid line under the
  #   body and the figures (grid-row 2, grid-column 1 / -2), right-aligned
  #   and wrapping (white-space normal), so the first column keeps its
  #   width. Checked in a browser at 393 px (Chrome headless, the rendered
  #   page with app.css): the kind reads „Umbuchung“ on one line.
  test "on a phone the two-currency line wraps under the amount and leaves the kind whole",
       %{conn: conn} do
    world = base_world(name: "Narrow World", cash_name: "Narrow Euro", depot_name: "NW Depot")

    {:ok, dollars} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Narrow Dollar",
        currency_code: "USD"
      })

    row = insert_cross_currency_transfer!(world, dollars, world.cash, ~D[2026-03-02])

    {:ok, history, _html} = live(german(conn), "/transactions?dq=cross_currency_transfer")

    phone_row = ~s(li.phone-row[data-transaction="#{row.id}"])

    refute has_element?(history, phone_row <> ~s( .phone-row__figures [data-role="dq-figure"]))

    assert text(history, phone_row <> ~s( > .phone-row__note[data-role="dq-figure"])) ==
             "abgebucht in USD, gutgeschrieben in EUR"

    css = File.read!("priv/static/app.css")

    rule =
      case Regex.run(~r/#transaction-phone-rows \.phone-row__note \{([^}]*)\}/, css) do
        [_, rule] -> rule
        nil -> flunk("no rule for the history's phone-row note")
      end

    assert rule =~ ~r/grid-row:\s*2;/
    assert rule =~ ~r/grid-column:\s*1 \/ -2;/
    assert rule =~ ~r/white-space:\s*normal;/
    assert rule =~ ~r/text-align:\s*right;/
  end
end
