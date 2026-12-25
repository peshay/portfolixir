defmodule PortfolixirWeb.ImportsRecountLiveTest do
  # Board 07 ② of the 2026-10-09 pass, pick N20 A (#1180; close to the risk
  # tier, import idempotency): a mapping row's count after the operator's
  # choice. A change starts the page's dry run again under the operator's
  # mapping; while it runs, the changed row's count dims and, once the
  # answer has not come within the seconds-class rule's half second, carries
  # the cue "counted before the choice · recomputing"; its answer is what
  # the confirm then skips and books. The context's equality is pinned in
  # `Portfolixir.Imports.ReimportContractTest`.
  #
  # The board's world: Test-Cash, Tagesgeld and Depot Muster, imported from
  # Portfolio Performance; then "Tagesgeld" is renamed "Tagesgeld Extra" in
  # Portfolio Performance and exported again. Every name, amount and
  # identifier is synthetic.
  use PortfolixirWeb.ConnCase

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Portfolixir.PPExport

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      hold_refine!: 0,
      mapping_params: 1,
      mapping_row: 2,
      release_refine!: 0,
      release_refine!: 1,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [text: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @fund %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}

  # User story (#1180, Sprint 21 γ7, pick N20 A): As the operator who maps a
  # renamed Portfolio Performance account onto the account it was renamed
  # from, I want the row's count to follow my choice, so that "N bookings
  # new" is what the confirm books and not the count made before I chose.
  #
  # Acceptance criteria:
  # - Before the choice the withheld row reads "4 bookings new" (every row
  #   under the new name misses its hash).
  # - Mapped onto Tagesgeld, the row reads "3 bookings already imported ·
  #   1 new" once the recount answers.
  # - The confirm then books exactly the one booking the row counts new and
  #   skips the five the file's rows count already imported: the page's
  #   "Created transactions: 1 · Skipped duplicates: 5", and one booking
  #   more in the ledger.
  test "a row's count follows the operator's choice, and the confirm books what it says",
       %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    drop =
      history(savings: "Tagesgeld Extra") ++ [interest("Tagesgeld Extra", "1.40", "2026-03-31")]

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(drop))

    assert count_text(view, "cash", "Tagesgeld Extra") == "4 bookings new"

    view
    |> element("form#pp-import-apply")
    |> render_change(
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})
    )

    render_async(view)

    assert count_text(view, "cash", "Tagesgeld Extra") ==
             "3 bookings already imported · 1 new"

    before = Ledger.count_transactions()
    view |> element("form#pp-import-apply") |> render_submit()
    html = render_async(view, 2_000)

    assert html =~ "Created transactions: 1"
    assert html =~ "Skipped duplicates: 5"
    assert Ledger.count_transactions() == before + 1
  end

  # User story (#1180, Sprint 21 γ7, pick N20 A; board 07, found while
  # drawing 10): As the operator who has just chosen an account, I want the
  # row to say that its count was made before my choice while the recount
  # runs, and to say nothing for a recount that answers at once, so that I
  # neither read the old count as the new one nor see a cue flicker.
  #
  # Acceptance criteria:
  # - While the recount runs, the changed row's count is `aria-busy` at
  #   once and its figure dims (`.stale-value`); the cue is not shown yet.
  # - After half a second without an answer the cue stands under it:
  #   "counted before the choice · recomputing". A row the operator did not
  #   change carries neither.
  # - The answer replaces the count, and the cue and the busy state go.
  test "while the recount runs, the changed row dims at once and carries the cue after half a second",
       %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    drop =
      history(savings: "Tagesgeld Extra") ++ [interest("Tagesgeld Extra", "1.40", "2026-03-31")]

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(drop))

    hold_refine!()

    view
    |> element("form#pp-import-apply")
    |> render_change(
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})
    )

    count = mapping_row("cash", "Tagesgeld Extra") <> " [data-role='mapping-count']"
    assert has_element?(view, count <> "[aria-busy='true'] .stale-value")
    refute render(view) =~ "counted before the choice"

    Process.sleep(600)

    assert text(view, count <> " .recomputing-cue") ==
             "counted before the choice · recomputing"

    refute has_element?(
             view,
             mapping_row("cash", "Test-Cash") <> " [data-role='mapping-count'][aria-busy]"
           )

    release_refine!()
    render_async(view)

    refute has_element?(view, count <> "[aria-busy]")
    refute render(view) =~ "counted before the choice"
    assert count_text(view, "cash", "Tagesgeld Extra") == "3 bookings already imported · 1 new"
  end

  # User story (#1180, Sprint 21 γ7, pick N20 A): As the operator whose
  # choice makes a whole file a re-import, I want the lead note and the
  # cards to follow the recount, while the row I chose keeps its control,
  # so that the page says the import books nothing and I can still change
  # my choice.
  #
  # Acceptance criteria:
  # - The renamed history mapped onto Tagesgeld recounts to "3 bookings
  #   already imported · nothing to create".
  # - The lead note "nothing to import" now leads the preview.
  # - The row keeps its select with the choice selected (a recount never
  #   swaps a row the operator chose for the "No mapping needed" line).
  test "a recount that finds nothing new leads with the note and keeps the chosen row's select",
       %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(history(savings: "Tagesgeld Extra")))

    refute has_element?(view, "[data-role='nothing-to-import']")

    view
    |> element("form#pp-import-apply")
    |> render_change(
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})
    )

    render_async(view)

    assert count_text(view, "cash", "Tagesgeld Extra") ==
             "3 bookings already imported · nothing to create"

    assert has_element?(view, "[data-role='nothing-to-import']")

    assert has_element?(
             view,
             mapping_row("cash", "Tagesgeld Extra") <>
               " select[name='cash[#{Mapping.row_key("cash", "Tagesgeld Extra")}]'] option[selected][value='existing:#{tagesgeld.id}']"
           )
  end

  # User story (#1180, Sprint 21 γ7, pick N20 A; security review
  # 2026-10-12, H07 and H08, the parked preview): As the operator who
  # reloads the page or switches the language after a choice, I want the
  # recounted row to read as it did, and a choice the page had not yet
  # counted to be counted then, so that a remount never shows the count
  # made before my choice as the count after it.
  #
  # Acceptance criteria:
  # - After the recount answered, a remount shows "3 bookings already
  #   imported · 1 new" on the chosen row, with the choice selected.
  # - A choice parked before its recount answered is counted by the
  #   remount: it reads "3 bookings already imported · 1 new" once the
  #   remount's dry run answers.
  test "a remount shows the recounted row, and counts a choice parked before its answer",
       %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    drop =
      history(savings: "Tagesgeld Extra") ++ [interest("Tagesgeld Extra", "1.40", "2026-03-31")]

    conn = init_test_session(conn, %{"_csrf_token" => "RRRRRRRRRRRRRRRRRRRRRR80"})
    key = PreviewStore.key_for("RRRRRRRRRRRRRRRRRRRRRR80")
    on_exit(fn -> PreviewStore.delete(key) end)
    choose = mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(drop))
    view |> element("form#pp-import-apply") |> render_change(choose)
    render_async(view)

    {:ok, remounted, _html} = live(conn, "/imports")
    render_async(remounted)

    assert count_text(remounted, "cash", "Tagesgeld Extra") ==
             "3 bookings already imported · 1 new"

    assert has_element?(
             remounted,
             mapping_row("cash", "Tagesgeld Extra") <>
               " option[selected][value='existing:#{tagesgeld.id}']"
           )

    PreviewStore.delete(key)
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(drop))
    hold_refine!()
    view |> element("form#pp-import-apply") |> render_change(choose)

    # The remount counts the parked choice itself; both dry runs, the first
    # page's and the remount's, wait at the seam until released.
    {:ok, remounted, _html} = live(conn, "/imports")
    release_refine!(2)
    render_async(remounted)

    assert count_text(remounted, "cash", "Tagesgeld Extra") ==
             "3 bookings already imported · 1 new"
  end

  # User story (#1180, Sprint 21 γ7, pick N20 A; the γ7 review, R-S3 (a)):
  # As the operator who changes a row's choice twice while the page is
  # still counting, I want one count at a time and the last choice counted
  # once the running count answers, so that the page never races two dry
  # runs and the count I read follows my last choice.
  #
  # Acceptance criteria:
  # - While the page's first dry run has not answered, two changes start no
  #   second dry run.
  # - Once the first answers, the page counts again under the last choice:
  #   the row reads "3 bookings already imported · 1 new" (Tagesgeld), not
  #   "4 bookings new" (the first choice, "+ Create new").
  test "one dry run at a time, and a change made during one is counted when it answers",
       %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    drop =
      history(savings: "Tagesgeld Extra") ++ [interest("Tagesgeld Extra", "1.40", "2026-03-31")]

    hold_refine!()
    {:ok, view, _html} = live(conn, "/imports")
    choose_file(view, "synthetic.json", json(drop))
    assert_receive {:imports_refine_gate, first}, 5_000

    form = element(view, "form#pp-import-apply")

    render_change(
      form,
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "create:Tagesgeld Extra"}})
    )

    render_change(
      form,
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})
    )

    refute_receive {:imports_refine_gate, _second}, 300

    Application.delete_env(:portfolixir, :imports_refine_gate)
    send(first, {:imports_refine_gate, :release})
    # The first run's answer, then the count it starts under the last choice.
    render_async(view)
    render_async(view)

    assert count_text(view, "cash", "Tagesgeld Extra") == "3 bookings already imported · 1 new"
  end

  # User story (#1180, Sprint 21 γ7, pick N20 A; ADR-0050 as amended on
  # 2026-10-09, #1195; the γ7 review, R-S3 (b)): As the operator who maps a
  # withheld name onto the account it was renamed from, I want the recount
  # under my choice to count its rows as booked but not to release the name
  # as known, so that the release stays judged on the name's own resolution
  # and the row keeps saying why it asked.
  #
  # Acceptance criteria:
  # - The renamed history mapped onto Tagesgeld recounts to "3 bookings
  #   already imported · nothing to create".
  # - The row keeps its unseen-name note: the mapped recount releases
  #   nothing.
  test "a recount under the operator's mapping releases no withheld name", %{conn: conn} do
    portfolio = portfolio!()
    applied!(portfolio, history())
    tagesgeld = named!(CashAccount, "Tagesgeld")

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "synthetic.json", json(history(savings: "Tagesgeld Extra")))
    note = mapping_row("cash", "Tagesgeld Extra") <> " [data-role='mapping-unseen-name']"
    assert has_element?(view, note)

    view
    |> element("form#pp-import-apply")
    |> render_change(
      mapping_params(%{"cash" => %{"Tagesgeld Extra" => "existing:#{tagesgeld.id}"}})
    )

    render_async(view)

    assert count_text(view, "cash", "Tagesgeld Extra") ==
             "3 bookings already imported · nothing to create"

    assert has_element?(view, note)
  end

  # --- the exports ---------------------------------------------------------------

  defp history(names \\ []) do
    savings = Keyword.get(names, :savings, "Tagesgeld")

    [
      deposit("Test-Cash", "2000.00", "2026-01-02"),
      %{
        "type" => "CASH_TRANSFER",
        "account" => "Test-Cash",
        "otherAccount" => savings,
        "date" => "2026-01-05",
        "currency" => "EUR",
        "amount" => num("500.00")
      },
      purchase({"Depot Muster", "Test-Cash"}, @fund, {"10", "1000.00"}, "2026-01-15", %{
        "time" => "10:00"
      }),
      interest(savings, "1.25", "2026-01-31"),
      interest(savings, "1.30", "2026-02-28")
    ]
  end

  defp applied!(portfolio, rows) do
    {:ok, _result} = Imports.apply(parse!(json(rows)), %{portfolio_id: portfolio.id})
    :ok
  end

  # --- reading the page --------------------------------------------------------------

  defp count_text(view, kind, name),
    do: text(view, mapping_row(kind, name) <> " [data-role='mapping-count']")

  # --- the world -------------------------------------------------------------

  defp portfolio! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    portfolio
  end

  defp named!(schema, name), do: Repo.one!(from(a in schema, where: a.name == ^name))
end
