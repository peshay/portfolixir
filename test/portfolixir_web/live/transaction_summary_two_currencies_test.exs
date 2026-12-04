defmodule PortfolixirWeb.TransactionSummaryTwoCurrenciesTest do
  # --- S35 L4 begin ---
  # #1577 (Sprint 33's UAT): the Transactions page's summary summed a stored
  # cash transfer between accounts of two currencies in its sending account's
  # currency, so 600 EUR and 475 CHF read „Umbuchung: 2 · 1.075,00 EUR“
  # although the line sums per currency. Since #1490 no new such transfer is
  # stored; the ones stored before are listed by `?dq=cross_currency_transfer`
  # (`Ledger.CrossCurrencyTransfers`), never rewritten. Every name and figure
  # is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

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

  # The UAT's transfer, stored before the refusal (#1490) the way the
  # check's own tests store a pre-guard row: 475 meant as CHF, sent from the
  # EUR account to the CHF one.
  defp insert_cross_currency_transfer!(world, from, to) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: ~D[2026-03-04],
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: Decimal.new("475.00"),
          currency_code: "CHF"
        })
      end)

    row
  end

  # User story (#1577):
  # As the operator reading the Transactions page's summary,
  # I want a transfer stored between accounts of two currencies left out of
  # the per-currency sums, with a line that says how many were left out and
  # leads to where each is corrected,
  # so that no sum on the history adds two currencies into one figure.
  #
  # Acceptance criteria:
  # - With a 600 EUR transfer between two EUR accounts and a stored 475 CHF
  #   transfer from the EUR account to the CHF one, the summary reads
  #   „Umbuchung: 2 · 600,00 EUR“, not „1.075,00 EUR“: the kind counts both
  #   bookings, its sum only the one in one currency.
  # - The summary says „1 Umbuchung über zwei Währungen nicht summiert“ as a
  #   link to /transactions?dq=cross_currency_transfer, which lists exactly
  #   that transfer.
  # - Without such a transfer the line is absent and the sum is the whole.
  test "a stored transfer across two currencies is left out of the summary's sums and linked",
       %{conn: conn} do
    world = base_world(name: "Summary World", cash_name: "Euro Giro", depot_name: "SW Depot")

    {:ok, savings} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Euro Savings",
        currency_code: "EUR"
      })

    {:ok, francs} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Franken Konto",
        currency_code: "CHF"
      })

    {:ok, _same} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        type: "cash_transfer",
        date: ~D[2026-03-03],
        cash_account_id: world.cash.id,
        counter_cash_account_id: savings.id,
        gross_amount: "600.00",
        currency_code: "EUR"
      })

    {:ok, before, _html} = live(german(conn), "/transactions")

    assert text(before, ~s(.summary-type[data-type="cash_transfer"])) ==
             "Umbuchung: 1 · 600,00 EUR"

    refute has_element?(before, ~s([data-role="summary-left-out"]))

    stored = insert_cross_currency_transfer!(world, world.cash, francs)

    {:ok, view, _html} = live(german(conn), "/transactions")

    assert text(view, ~s(.summary-type[data-type="cash_transfer"])) == "Umbuchung: 2 · 600,00 EUR"

    assert has_element?(
             view,
             ~s(#transaction-summary a[data-role="summary-left-out"][href="/transactions?dq=cross_currency_transfer"])
           )

    assert text(view, ~s(#transaction-summary [data-role="summary-left-out"])) ==
             "1 Umbuchung über zwei Währungen nicht summiert"

    view |> element(~s(#transaction-summary a[data-role="summary-left-out"])) |> render_click()
    assert_patch(view, "/transactions?dq=cross_currency_transfer")
    assert has_element?(view, ~s(tr[data-transaction="#{stored.id}"]))
    assert has_element?(view, "#transaction-dq-note")
  end

  # --- S35 L4 end ---

  # --- S35 closing act begin ---
  # A stored transfer across two currencies, last changed at `changed_at`.
  defp insert_cross_currency_transfer!(world, from, to, amount, changed_at) do
    {:ok, row} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.insert!(%Transaction{
          portfolio_id: world.portfolio.id,
          type: "cash_transfer",
          date: ~D[2026-03-04],
          cash_account_id: from.id,
          counter_cash_account_id: to.id,
          gross_amount: Decimal.new(amount),
          currency_code: "CHF",
          inserted_at: changed_at,
          updated_at: changed_at
        })
      end)

    row
  end

  # User story (the L-lane lens of Sprint 35's closing act; Sprint 34's
  # process finding 2):
  # As the operator reading the history changed since a day,
  # I want the "not summed" line's link to keep that cut, and the focus to
  # land on the note that says what the list now shows,
  # so that the count I followed and the bookings it lists agree, and a
  # keyboard or screen-reader user hears where the link took them.
  #
  # Acceptance criteria:
  # - Two stored EUR→CHF transfers, last changed on 2026-01-01 and
  #   2026-12-04; on /transactions?since=2026-06-01 the line says
  #   „1 Umbuchung über zwei Währungen nicht summiert“ and links to
  #   /transactions?since=2026-06-01&dq=cross_currency_transfer.
  # - Followed, it lists the one transfer changed since, not the older one.
  # - The page moves the focus onto the filter's note,
  #   #transaction-dq-note, which takes it (tabindex -1).
  test "the not-summed link keeps the since cut and puts the focus on the filter's note",
       %{conn: conn} do
    world = base_world(name: "Since World", cash_name: "Euro Giro", depot_name: "SiW Depot")

    {:ok, francs} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Franken Konto",
        currency_code: "CHF"
      })

    old =
      insert_cross_currency_transfer!(
        world,
        world.cash,
        francs,
        "475.00",
        ~N[2026-01-01 00:00:00]
      )

    new =
      insert_cross_currency_transfer!(
        world,
        world.cash,
        francs,
        "300.00",
        ~N[2026-12-04 00:00:00]
      )

    {:ok, view, _html} = live(german(conn), "/transactions?since=2026-06-01")

    assert text(view, ~s(#transaction-summary [data-role="summary-left-out"])) ==
             "1 Umbuchung über zwei Währungen nicht summiert"

    view |> element(~s(#transaction-summary a[data-role="summary-left-out"])) |> render_click()
    assert_patch(view, "/transactions?since=2026-06-01&dq=cross_currency_transfer")

    assert has_element?(view, ~s(tr[data-transaction="#{new.id}"]))
    refute has_element?(view, ~s(tr[data-transaction="#{old.id}"]))

    assert_push_event(view, "focus-into-view", %{id: "transaction-dq-note"})
    assert has_element?(view, ~s(#transaction-dq-note[tabindex="-1"]))
  end

  # --- S35 closing act end ---
end
