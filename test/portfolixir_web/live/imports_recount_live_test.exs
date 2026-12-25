defmodule PortfolixirWeb.ImportsRecountLiveTest do
  # A mapping row's count and the preview's amounts after the operator's
  # choice: the page runs its dry run again under the changed mapping
  # (ADR-0050; risk tier, import idempotency). That a count under a mapping
  # is what the apply skips and books is pinned in
  # `Portfolixir.Imports.ReimportContractTest`. async: false, since the gate
  # that holds a dry run and the preview store belong to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [wait_until: 1]

  import Portfolixir.PPExport,
    only: [apply!: 2, deposit: 3, interest: 3, isin: 2, json: 1, num: 1, parse!: 1, purchase: 5]

  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      confirm: 1,
      hold_refine!: 0,
      mapping_params: 1,
      mapping_row: 2,
      release_refine!: 0,
      release_refine!: 1,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [open: 2, settle: 1, text: 2, texts: 2]

  alias Phoenix.LiveView.Channel
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  @renamed "Tagesgeld Extra"

  # The rename's own rows, and one booking the history does not hold.
  @booked "3 bookings already imported"
  @cue "counted before the choice · recomputing"

  # Test-Cash, Tagesgeld and Depot Muster stand imported; Portfolio
  # Performance then renamed Tagesgeld and exported the history again.
  setup do
    "PP Import Target" |> portfolio!() |> then(&apply!(parse!(json(history("Tagesgeld"))), &1))
    [tagesgeld] = Enum.filter(Portfolios.list_cash_accounts(), &(&1.name == "Tagesgeld"))
    %{tagesgeld: tagesgeld}
  end

  defp history(savings) do
    fund = %{"name" => "Example Fund", "isin" => isin("XF", 1), "currency" => "EUR"}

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
      purchase({"Depot Muster", "Test-Cash"}, fund, {"10", "1000.00"}, "2026-01-15", %{
        "time" => "10:00"
      }),
      interest(savings, "1.25", "2026-01-31"),
      interest(savings, "1.30", "2026-02-28")
    ]
  end

  defp one_more, do: json(history(@renamed) ++ [interest(@renamed, "1.40", "2026-03-31")])

  # Puts the renamed account's row on `choice`; does not wait for the count.
  defp choose(view, choice) do
    params = mapping_params(%{"cash" => %{@renamed => choice}})
    view |> element("form#pp-import-apply") |> render_change(params)
  end

  defp count(name), do: mapping_row("cash", name) <> " [data-role='mapping-count']"
  defp moves(name), do: mapping_row("cash", name) <> " [data-role='mapping-cash']"
  defp books(view), do: texts(view, "#import-books tbody tr")

  # User story (#1180; board 07 of 2026-10-09, pick N20 A; board
  # ux-design-2026-12-04-sprint35/01 A):
  # As the operator who maps a renamed Portfolio Performance account onto the
  # account it was renamed from,
  # I want the row's count and the amounts to follow my choice, and to say
  # that they were made before it while they are counted again,
  # so that what I read is what the confirm books.
  #
  # Acceptance criteria:
  # - Under the new name every row misses its hash: "4 bookings new".
  # - From the choice until the answer the row's count, the table and the
  #   account's line are busy and their figures dim. A row the operator did
  #   not change is not busy.
  # - Half a second without an answer brings the cue "counted before the
  #   choice · recomputing", not earlier, so that a quick answer never
  #   flickers.
  # - The answer replaces the figures and takes the dim and the cue away; the
  #   confirm then books the one booking and skips the five.
  test "a choice dims the count and the amounts until they say what the confirm books", %{
    conn: conn,
    tagesgeld: tagesgeld
  } do
    view = open(conn, "/imports")
    upload(view, "synthetic.json", one_more())

    assert text(view, count(@renamed)) == "4 bookings new"
    assert text(view, moves(@renamed)) == "Balance moves by +503.95 EUR"

    assert books(view) == [
             "Interest 3 +3.95 EUR +1.40 EUR",
             "Cash transfer 1 -500.00 EUR -500.00 EUR"
           ]

    hold_refine!()
    choose(view, "existing:#{tagesgeld.id}")

    dimmed = [
      count(@renamed) <> "[aria-busy='true'] .stale-value",
      moves(@renamed) <> "[aria-busy='true'] .stale-value",
      "[data-role='import-books'][aria-busy='true'] tbody.stale-value"
    ]

    for selector <- dimmed, do: assert(has_element?(view, selector), selector)
    refute has_element?(view, count("Test-Cash") <> "[aria-busy]")
    refute has_element?(view, ".recomputing-cue")

    wait_until(fn -> has_element?(view, ".recomputing-cue") end)
    assert text(view, count(@renamed) <> " .recomputing-cue") == @cue
    assert text(view, ".recomputing-cue.import-books__cue") == @cue

    release_refine!()
    settle(view)

    refute has_element?(view, "#imports-workspace [aria-busy]")
    refute has_element?(view, "#imports-workspace .stale-value")
    refute has_element?(view, ".recomputing-cue")
    assert text(view, count(@renamed)) == @booked <> " · 1 new"
    assert text(view, moves(@renamed)) == "Balance moves by +1.40 EUR"
    assert books(view) == ["Interest 1 +1.40 EUR +1.40 EUR"]

    before = Ledger.count_transactions()
    confirm(view)
    assert text(view, ".import-done") =~ "Created transactions: 1 · Skipped duplicates: 5"
    assert Ledger.count_transactions() == before + 1
  end

  # User story (#1180; ADR-0050 as amended on 2026-10-09, #1195):
  # As the operator whose choice makes a whole file a re-import,
  # I want the page to say that the import books nothing while the row I
  # chose keeps its control and its reason,
  # so that I can still change the choice and see why I was asked.
  #
  # Acceptance criteria:
  # - The lead note "nothing to import" and the table's "Nothing" follow the
  #   recount.
  # - The row keeps its select with the choice, instead of the "No mapping
  #   needed" line, and its note that the history does not know the name: a
  #   count under the operator's choice releases no name.
  test "a choice that leaves nothing new says so, and the chosen row keeps its select and note",
       %{conn: conn, tagesgeld: tagesgeld} do
    view = open(conn, "/imports")
    upload(view, "synthetic.json", json(history(@renamed)))

    note = mapping_row("cash", @renamed) <> " [data-role='mapping-unseen-name']"
    refute has_element?(view, "[data-role='nothing-to-import']")
    assert has_element?(view, note)

    choose(view, "existing:#{tagesgeld.id}")
    settle(view)

    assert text(view, count(@renamed)) == @booked <> " · nothing to create"
    assert has_element?(view, "[data-role='nothing-to-import']")

    assert text(view, "[data-role='import-books-empty']") ==
             "Nothing: the confirm books no new booking."

    assert has_element?(view, chosen(tagesgeld))
    assert has_element?(view, note)
  end

  defp chosen(account),
    do:
      mapping_row("cash", @renamed) <> " select option[selected][value='existing:#{account.id}']"

  # User story (#1180; security review 2026-10-12, H07 and H08):
  # As the operator who reloads the page after a choice,
  # I want the recounted row to read as it did, and a choice the page had not
  # yet counted to be counted then,
  # so that a later visit never shows the count made before my choice as the
  # count after it.
  test "a later visit shows the recounted row, and counts a choice parked before its answer", %{
    conn: conn,
    tagesgeld: tagesgeld
  } do
    session_token = "RRRRRRRRRRRRRRRRRRRRRR80"
    on_exit(fn -> PreviewStore.delete(PreviewStore.key_for(session_token)) end)
    conn = init_test_session(conn, %{"_csrf_token" => session_token})

    view = open(conn, "/imports")
    upload(view, "synthetic.json", one_more())
    choose(view, "existing:#{tagesgeld.id}")
    settle(view)

    visit = open(conn, "/imports")
    assert text(visit, count(@renamed)) == @booked <> " · 1 new"
    assert has_element?(visit, chosen(tagesgeld))

    # Another choice, counted, then the first one again, held uncounted.
    choose(view, "create:#{@renamed}")
    settle(view)
    assert text(view, count(@renamed)) == "4 bookings new"

    hold_refine!()
    choose(view, "existing:#{tagesgeld.id}")

    # The visit counts the parked choice itself: two dry runs wait.
    {:ok, visit, _html} = live(conn, "/imports")
    release_refine!(2)
    settle(visit)
    assert text(visit, count(@renamed)) == @booked <> " · 1 new"
  end

  # User story (#1180):
  # As the operator who changes a row's choice twice while the page is still
  # counting,
  # I want one count at a time and my last choice counted once the running
  # count answers,
  # so that the page never races two dry runs and the count follows my last
  # choice.
  test "one dry run runs at a time, and the last choice made during it is counted next", %{
    conn: conn,
    tagesgeld: tagesgeld
  } do
    hold_refine!()
    view = open(conn, "/imports")
    choose_file(view, "synthetic.json", one_more())
    assert {:ok, [_dry_run] = running} = Channel.async_pids(view.pid)

    choose(view, "create:#{@renamed}")
    choose(view, "existing:#{tagesgeld.id}")
    assert Channel.async_pids(view.pid) == {:ok, running}

    release_refine!()
    settle(view)
    assert text(view, count(@renamed)) == @booked <> " · 1 new"
  end
end
