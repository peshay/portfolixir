defmodule PortfolixirWeb.ImportsUnseenNameLiveTest do
  # A name no stored booking knows, in a file whose other names are known
  # (ADR-0050 §2 as amended on 2026-10-07 and 2026-10-09; risk tier, import
  # idempotency): the import page prefills nothing for it and waits for the
  # operator, or for a dry run that finds every row under the name booked. P1
  # to P10 are the ADR's identities. Which names a file's rows leave unknown,
  # and that a first import (P3) and a file whose every name is known (P4)
  # leave none, is `Portfolixir.Imports.UnseenNameProbeTest`. async: false,
  # since the gate that holds a dry run and the preview store belong to the
  # whole instance.
  #
  # The world is the ADR's: Test-Cash, Tagesgeld and Depot Muster, imported
  # from Portfolio Performance and dropped again.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      attempt: 2,
      deposit: 3,
      deposit: 4,
      interest: 3,
      json: 1,
      parse!: 1,
      prefilled: 1,
      purchase: 5
    ]

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_cash!: 2]
  import Portfolixir.WorldFixtures, only: [cash!: 2, depot!: 3, portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      confirm: 1,
      hold_refine!: 0,
      mapping_params: 1,
      mapping_row: 2,
      release_refine!: 0,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  @cash_note "No booking under this name has been imported yet, though the file's other names have. If the account was renamed in Portfolio Performance, choose the existing account here; otherwise “+ Create new”."
  @depot_note "No booking under this name has been imported yet, though the file's other names have. If the depot was renamed in Portfolio Performance, choose the existing depot here; otherwise “+ Create new”."

  setup do
    portfolio = portfolio!("PP Import Target")
    apply!(parse!(history()), portfolio)
    %{portfolio: portfolio}
  end

  # User story:
  # As the operator who renamed an account or a depot in Portfolio Performance
  # and dropped its export again,
  # I want the renamed row to wait for my choice instead of prefilling a new
  # account, and the import to book nothing once I pick the one it was renamed
  # from,
  # so that one confirm never books that account's whole history a second
  # time.
  #
  # Acceptance criteria (P1 and P5):
  # - The row carries nothing but its note, which names both remedies; the
  #   other names keep their prefill. The confirm waits, described by the hint
  #   that names the row, and a submit of the undecided row writes nothing.
  # - Mapped onto the account it was renamed from, the row offers to remember
  #   the name, ticked, and keeps its note; the confirm inserts nothing and
  #   the name becomes a former name of that account.
  test "P1, P5: a renamed account or depot waits, and its old one books nothing", %{conn: conn} do
    cash = stored("cash", "Tagesgeld")
    depot = stored("depot", "Depot Muster")

    for {kind, name, old, others, export, note, hint, refusal} <- [
          {"cash", "Tagesgeld Extra", cash, [{"cash", "Test-Cash"}, {"depot", "Depot Muster"}],
           history(savings: "Tagesgeld Extra"), @cash_note, "cash account: Tagesgeld Extra",
           "Pick a target for cash account Tagesgeld Extra."},
          {"depot", "Depot Muster Neu", depot, [{"cash", "Test-Cash"}, {"cash", "Tagesgeld"}],
           history(depot: "Depot Muster Neu"), @depot_note, "target depot: Depot Muster Neu",
           "Pick a target and cash account for depot Depot Muster Neu."}
        ] do
      view = open(conn, "/imports")
      upload(view, "renamed.json", export)
      row = mapping_row(kind, name)

      assert chosen(view, kind, name) == ""
      assert noted(view) == [note]
      assert text(view, row <> " [data-role='mapping-unseen-name'] .data-note__body") == note

      for {kind, name} <- others,
          do: assert(chosen(view, kind, name) == "existing:#{stored(kind, name).id}")

      assert text(view, "#import-missing-hint") == "Still to map before import: " <> hint
      assert waits?(view), name

      before = counts()
      assert confirm(view) =~ refusal
      assert counts() == before

      choose(view, kind, name, "existing:#{old.id}")
      assert noted(view) == [note]

      assert text(view, row <> " [data-role='mapping-remember']") =~
               "“#{name}” becomes a former name of #{old.name}; once a booking under the name " <>
                 "has been imported, a future import maps the name by itself."

      assert has_element?(view, row <> " input[type='checkbox'][name^='remember'][checked]")
      refute waits?(view), name

      assert confirm(view) =~ "Created transactions: 0"
      assert counts() == before
      assert stored(kind, old.name).former_names == [name]
    end
  end

  # User story:
  # As the operator whose renamed account's or depot's new name already means
  # another one of mine,
  # I want that row to wait for my choice as well,
  # so that the history does not land on that other account a second time
  # (ADR-0050 §2: the prefill "looks legitimate").
  #
  # Acceptance criteria (P1 and P5 onto a live name, a former name, and a name
  # two accounts carry from before the name guard):
  # - The row is not prefilled although the name leads to an account, and no
  #   line claims that a former name matched, before or after that account is
  #   chosen by hand.
  # - The ambiguous name says so beneath the note.
  # - Mapped onto the account it was renamed from, the live name of another
  #   account is not remembered; nothing lands on that account.
  test "P1, P5: a name that leads to another account waits as well", %{
    conn: conn,
    portfolio: portfolio
  } do
    other = cash!(portfolio, "Reserve")
    main = stored("cash", "Test-Cash")
    festgeld = rename!(cash!(portfolio, "Festgeld alt"), "Festgeld")
    depot_two = depot!(portfolio, main, "Depot Zwei")
    depot_three = rename!(depot!(portfolio, main, "Depot alt"), "Depot Drei")
    for _twin <- 1..2, do: store_cash!(portfolio, "Zwilling")

    views =
      for {kind, name, leads_to, roles} <- [
            {"cash", "Reserve", other, ["mapping-unseen-name"]},
            {"cash", "Festgeld alt", festgeld, ["mapping-unseen-name"]},
            {"cash", "Zwilling", nil, ["mapping-unseen-name", "mapping-ambiguous"]},
            {"depot", "Depot Zwei", depot_two, ["mapping-unseen-name"]},
            {"depot", "Depot alt", depot_three, ["mapping-unseen-name"]}
          ],
          into: %{} do
        export = history([{if(kind == "cash", do: :savings, else: :depot), name}])
        view = open(conn, "/imports")
        upload(view, "renamed.json", export)
        row = mapping_row(kind, name)
        notes = view |> document() |> Floki.find(row <> " .mapping-target .data-note")

        assert {name, chosen(view, kind, name)} == {name, ""}
        assert {name, noted(view)} == {name, [unseen_note(kind)]}
        assert {name, Floki.attribute(notes, "data-role")} == {name, roles}
        refute has_element?(view, row <> " [data-role='mapping-basis']"), name
        assert waits?(view), name

        if leads_to do
          assert {name, resolved(export, kind, name)} == {name, {:existing, leads_to.id}}
          choose(view, kind, name, "existing:#{leads_to.id}")
          refute has_element?(view, row <> " [data-role='mapping-basis']"), name
          assert {name, noted(view)} == {name, [unseen_note(kind)]}
          refute waits?(view), name
        end

        {name, view}
      end

    live = views["Reserve"]
    choose(live, "cash", "Reserve", "existing:#{stored("cash", "Tagesgeld").id}")

    assert has_element?(
             live,
             mapping_row("cash", "Reserve") <> " [data-role='mapping-not-remembered']"
           )

    before = counts()
    assert confirm(live) =~ "Created transactions: 0"
    assert counts() == before
    refute Enum.any?(Ledger.list_transactions(), &(&1.cash_account_id == other.id))
    assert stored("cash", "Tagesgeld").former_names == []
  end

  # User story (#1195, Sprint 21 α8):
  # As the operator who re-drops a file whose names the stored history holds
  # under another hash, or under a name I mapped and remembered,
  # I want the row prefilled once the dry run finds every booking under the
  # name booked on the account it leads to, and the next drop to ask nothing
  # either,
  # so that a question I would answer without reading is never asked.
  #
  # Acceptance criteria (P6 and P8; each drop twice):
  # - The row names its bookings as imported, carries the account and no note,
  #   and the confirm waits for nothing.
  # - Each confirm inserts nothing.
  test "P6, P8: a file whose every row is booked asks nothing once the dry run answers", %{
    conn: conn,
    portfolio: portfolio
  } do
    extra = history(savings: "Tagesgeld Extra")
    three = "3 bookings already imported · nothing to create"

    for {world, prepare, export, kind, name, account, count} <- [
          {"the purchase re-exported at 10:30", fn -> :ok end, history(time: "10:30"), "depot",
           "Depot Muster", "Depot Muster", "1 booking already imported · nothing to create"},
          {"the name mapped and remembered",
           fn -> remember!(portfolio, savings: "Tagesgeld Extra") end, extra, "cash",
           "Tagesgeld Extra", "Tagesgeld", three},
          {"the account renamed in both programs",
           fn -> rename!(stored("cash", "Tagesgeld"), "Tagesgeld Extra") end, extra, "cash",
           "Tagesgeld Extra", "Tagesgeld Extra", three}
        ] do
      prepare.()
      account = stored(kind, account)

      for drop <- 1..2 do
        view = open(conn, "/imports")
        upload(view, "again.json", export)

        assert {world, drop, counted(view, kind, name)} == {world, drop, count}
        assert {world, chosen(view, kind, name)} == {world, "existing:#{account.id}"}
        assert {world, noted(view)} == {world, []}
        refute has_element?(view, "#import-missing-hint"), world
        refute waits?(view), world

        before = counts()
        assert confirm(view) =~ "Created transactions: 0"
        assert {world, counts()} == {world, before}
      end
    end
  end

  # User story (#1195, Sprint 21 α8):
  # As the operator who mapped a renamed name onto its old account or depot
  # and remembered it,
  # I want a later export that brings a new booking under that name to ask
  # once more, and the same file without it to be prefilled,
  # so that a remembered name never vouches for a booking on its own.
  #
  # Acceptance criteria (P7):
  # - Before the dry run answers, the file without a new booking is withheld;
  #   once it answers, the row carries the account and no note.
  # - With a new booking, the row stays withheld after the answer and claims
  #   no former name. Mapped, it inserts that one booking on the account; the
  #   next drop knows the name by its hash.
  test "P7: a remembered former name asks once more for a new booking", %{
    conn: conn,
    portfolio: portfolio
  } do
    fund = %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}
    depot = "Depot Muster Neu"

    for {kind, drift, name, old, row, known, asked, booked, after_it} <- [
          {"cash", [savings: "Tagesgeld Extra"], "Tagesgeld Extra", "Tagesgeld",
           interest("Tagesgeld Extra", "1.35", "2026-03-31"),
           "3 bookings already imported · nothing to create",
           "3 bookings already imported · 1 new",
           {"interest", ~D[2026-03-31], "1.35", "Tagesgeld", nil},
           "4 bookings already imported · nothing to create"},
          {"depot", [depot: depot], depot, "Depot Muster",
           purchase({depot, "Test-Cash"}, fund, {"1", "101.00"}, "2026-04-15", %{}),
           "1 booking already imported · nothing to create", "1 booking already imported · 1 new",
           {"buy", ~D[2026-04-15], "101", "Test-Cash", nil},
           "2 bookings already imported · nothing to create"}
        ] do
      account = stored(kind, old)
      note = unseen_note(kind)
      remember!(portfolio, drift)

      hold_refine!()
      view = open(conn, "/imports")
      choose_file(view, "renamed.json", history(drift))
      assert {chosen(view, kind, name), noted(view)} == {"", [note]}

      release_refine!()
      settle(view)
      assert {chosen(view, kind, name), noted(view)} == {"existing:#{account.id}", []}
      assert counted(view, kind, name) == known

      later = history(drift, [row])
      view = open(conn, "/imports")
      upload(view, "later.json", later)

      assert counted(view, kind, name) == asked
      assert {chosen(view, kind, name), noted(view)} == {"", [note]}
      refute has_element?(view, mapping_row(kind, name) <> " [data-role='mapping-basis']"), name
      assert waits?(view), name

      stored = Ledger.list_transactions()
      choose(view, kind, name, "existing:#{account.id}")
      assert confirm(view) =~ "Created transactions: 1"
      assert booked_since(stored) == [booked]

      view = open(conn, "/imports")
      upload(view, "later.json", later)
      assert {name, counted(view, kind, name)} == {name, after_it}
      assert {name, noted(view)} == {name, []}
    end
  end

  # User story (#1195, Sprint 21 α8):
  # As the operator reading the preview while its dry run still runs,
  # I want a withheld row to stay withheld until the dry run answers, a choice
  # I make meanwhile to stand, and a dry run that stops to release nothing,
  # so that nothing is ever prefilled on a guess.
  #
  # Acceptance criteria (P10; board 07 ④), on a cash account renamed in both
  # programs and a depot whose purchase was exported anew:
  # - Until the answer each row is withheld and its count provisional; the
  #   answer releases both.
  # - An account and a depot chosen for the rows before the answer stay
  #   chosen.
  # - A new deposit under a name two accounts carry stops the dry run: the
  #   rows' counts stay on the stored hashes and the rows stay withheld.
  test "P10: a withheld row waits for the dry run's answer, and a choice made before it stands",
       %{conn: conn, portfolio: portfolio} do
    rename!(stored("cash", "Tagesgeld"), "Tagesgeld Extra")
    drift = [savings: "Tagesgeld Extra", time: "10:30"]
    withheld = [{"cash", "Tagesgeld Extra"}, {"depot", "Depot Muster"}]
    both = &for {kind, name} <- withheld, do: chosen(&1, kind, name)

    hold_refine!()
    view = open(conn, "/imports")
    choose_file(view, "drifted.json", history(drift))

    assert {both.(view), noted(view)} == {["", ""], [@cash_note, @depot_note]}

    for {kind, name} <- withheld,
        do: assert(counted(view, kind, name) =~ "provisional · recomputing", name)

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: cash account: Tagesgeld Extra, " <>
               "target depot: Depot Muster"

    assert waits?(view)

    release_refine!()
    settle(view)

    released = for {kind, name} <- withheld, do: "existing:#{stored(kind, name).id}"
    assert {both.(view), noted(view)} == {released, []}
    refute render(view) =~ "provisional · recomputing"
    refute waits?(view)

    cash = "existing:#{cash!(portfolio, "Reserve").id}"
    depot = "existing:#{depot!(portfolio, stored("cash", "Test-Cash"), "Depot Zwei").id}"
    hold_refine!()
    view = open(conn, "/imports")
    choose_file(view, "drifted.json", history(drift))

    view
    |> element("form#pp-import-apply")
    |> render_change(
      mapping_params(%{
        "cash" => %{"Tagesgeld Extra" => cash},
        "depot" => %{"Depot Muster" => %{"target" => depot}}
      })
    )

    release_refine!()
    settle(view)
    assert both.(view) == [cash, depot]

    for _twin <- 1..2, do: store_cash!(portfolio, "Festgeld")
    stopped = history(drift, [deposit("Festgeld", "300.00", "2026-03-02")])
    view = open(conn, "/imports")
    upload(view, "stopped.json", stopped)

    assert counted(view, "cash", "Tagesgeld Extra") == "3 bookings new"
    assert counted(view, "depot", "Depot Muster") == "1 booking new"
    assert both.(view) == ["", ""]
    assert noted(view) == [@cash_note, @cash_note, @depot_note]
    assert waits?(view)
  end

  # User story (#1195, Sprint 21 α8; plan D-5, after H07 and H08):
  # As the operator who reloads the page, switches the language or opens a
  # second tab while a preview is parked,
  # I want a row the dry run released to stay released, and one it did not to
  # stay withheld,
  # so that a later visit shows what the answer showed.
  #
  # Acceptance criteria:
  # - A row released by an answer that came after the preview was parked is
  #   released on the next visit.
  # - A name renamed in both programs with one new booking (P9) waits after
  #   the answer, and on the next visit.
  test "a later visit shows what the dry run's answer showed", %{conn: conn} do
    released = session(conn, "PPPPPPPPPPPPPPPPPPPPP195")

    hold_refine!()
    view = open(released, "/imports")
    choose_file(view, "drifted.json", history(time: "10:30"))
    # The park the upload sent itself is handled before this render.
    assert chosen(view, "depot", "Depot Muster") == ""

    release_refine!()
    settle(view)
    depot = "existing:#{stored("depot", "Depot Muster").id}"

    for view <- [view, open(released, "/imports")],
        do: assert({chosen(view, "depot", "Depot Muster"), noted(view)} == {depot, []})

    name = "Tagesgeld Extra"
    rename!(stored("cash", "Tagesgeld"), name)
    withheld = session(build_conn(), "QQQQQQQQQQQQQQQQQQQQQ195")
    view = open(withheld, "/imports")
    more = [interest(name, "1.35", "2026-03-31")]
    upload(view, "newer.json", history([savings: name], more))

    for view <- [view, open(withheld, "/imports")] do
      assert counted(view, "cash", name) == "3 bookings already imported · 1 new"
      assert {chosen(view, "cash", name), noted(view)} == {"", [@cash_note]}
      assert waits?(view)
    end
  end

  # User story (#1195, Sprint 21 α8; plan D-5, after H07 and H08):
  # As the operator who drops another file in a second tab while the first
  # tab's dry run still runs,
  # I want the first tab's late answer to leave the second tab's file and
  # mapping alone,
  # so that a reload of the second tab shows the choice I made there.
  test "a late dry-run answer in one tab leaves another tab's parked mapping alone", %{conn: conn} do
    conn = session(conn, "TTTTTTTTTTTTTTTTTTTTT195")
    chosen = "existing:#{stored("cash", "Test-Cash").id}"

    hold_refine!()
    first = open(conn, "/imports")
    choose_file(first, "drifted.json", history(time: "10:30"))
    assert_receive {:imports_refine_gate, held}, 5_000
    Application.delete_env(:portfolixir, :imports_refine_gate)

    second = open(conn, "/imports")
    second |> element("button[phx-click='reset']") |> render_click()
    upload(second, "other.json", json([deposit("Second Cash", "50.00", "2026-02-02")]))
    choose(second, "cash", "Second Cash", chosen)

    send(held, {:imports_refine_gate, :release})
    settle(first)

    assert chosen(first, "depot", "Depot Muster") ==
             "existing:#{stored("depot", "Depot Muster").id}"

    assert conn |> open("/imports") |> chosen("cash", "Second Cash") == chosen
  end

  # User story:
  # As the operator whose account really is new in an export that also carries
  # known accounts,
  # I want "+ Create new" to book its rows on one new account,
  # so that the probe stops the default and never a choice.
  test "P2: \"+ Create new\" books the name's rows on one new account", %{conn: conn} do
    view = open(conn, "/imports")
    upload(view, "renamed.json", history(savings: "Tagesgeld Extra"))
    choose(view, "cash", "Tagesgeld Extra", "create:Tagesgeld Extra")
    refute waits?(view)

    {before, known} = {counts(), Ledger.list_transactions()}
    assert confirm(view) =~ "Created transactions: 3"
    assert counts() == %{before | cash: before.cash + 1, bookings: before.bookings + 3}

    assert booked_since(known) == [
             {"cash_transfer", ~D[2026-01-05], "500", "Test-Cash", "Tagesgeld Extra"},
             {"interest", ~D[2026-01-31], "1.25", "Tagesgeld Extra", nil},
             {"interest", ~D[2026-02-28], "1.3", "Tagesgeld Extra", nil}
           ]
  end

  # User story (board 01 ①, variant A; the α closing act):
  # As the operator who renamed a depot and the cash account it settles
  # through,
  # I want both rows to wait and the hint to name both for the depot, in my
  # language,
  # so that I know what to choose, and that the depot needs a target and a
  # cash account.
  test "a renamed depot and its renamed cash account wait together, in German too", %{conn: conn} do
    cash = "Test-Cash Neu"
    depot = "Depot Muster Neu"
    export = history(cash: cash, depot: depot)

    for {conn, notes, hint} <- [
          {conn, [@cash_note, @depot_note],
           "Still to map before import: cash account: Test-Cash Neu, " <>
             "depot and its cash account: Depot Muster Neu"},
          {german(conn),
           [
             "Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen dieser Datei schon. Wurde das Konto in Portfolio Performance umbenannt, hier das bestehende Konto wählen, sonst „+ Neu anlegen“.",
             "Unter diesem Namen ist noch keine Buchung importiert, unter den anderen Namen dieser Datei schon. Wurde das Depot in Portfolio Performance umbenannt, hier das bestehende Depot wählen, sonst „+ Neu anlegen“."
           ],
           "Vor dem Import noch zuzuordnen: Verrechnungskonto: Test-Cash Neu, " <>
             "Depot und Verrechnungskonto: Depot Muster Neu"}
        ] do
      view = open(conn, "/imports")
      upload(view, "renamed.json", export)
      assert {chosen(view, "cash", cash), chosen(view, "depot", depot)} == {"", ""}
      assert noted(view) == notes
      assert text(view, "#import-missing-hint") == hint
      assert waits?(view)
    end

    view = open(german(conn), "/imports")
    upload(view, "renamed.json", export)
    row = mapping_row("cash", cash)
    assert text(view, row <> " select option[selected]") == "Entscheiden…"
    assert text(view, row <> " .data-note__word") == "Achtung"

    choose(view, "cash", cash, "existing:#{stored("cash", "Test-Cash").id}")
    assert has_element?(view, row <> " [data-role='mapping-unseen-name']")

    assert text(view, row <> " [data-role='mapping-remember']") =~
             "„Test-Cash Neu“ wird früherer Name von Test-Cash; sobald eine Buchung unter dem " <>
               "Namen importiert ist, ordnet ein künftiger Import den Namen selbst zu."
  end

  # --- the export ----------------------------------------------------------------

  # The history the instance imported. `drift` renames any of its accounts as
  # Portfolio Performance exports it after a rename, and moves the purchase's
  # `time`, which the content hash carries and the economic key does not;
  # `more` are rows after it.
  defp history(drift \\ [], more \\ []) do
    cash = Keyword.get(drift, :cash, "Test-Cash")
    savings = Keyword.get(drift, :savings, "Tagesgeld")
    depot = Keyword.get(drift, :depot, "Depot Muster")
    time = Keyword.get(drift, :time, "10:00")
    fund = %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}
    transfer = %{"type" => "CASH_TRANSFER", "otherAccount" => savings}

    json([
      deposit(cash, "2000.00", "2026-01-02"),
      deposit(cash, "500.00", "2026-01-05", transfer),
      purchase({depot, cash}, fund, {"10", "1000.00"}, "2026-01-15", %{"time" => time}),
      interest(savings, "1.25", "2026-01-31"),
      interest(savings, "1.30", "2026-02-28") | more
    ])
  end

  # --- the world -----------------------------------------------------------------

  defp stored("cash", name), do: named(Portfolios.list_cash_accounts(), name)
  defp stored("depot", name), do: named(Portfolios.list_securities_accounts(), name)
  defp named(accounts, name), do: Enum.find(accounts, &(&1.name == name))

  defp rename!(%CashAccount{} = cash, name) do
    {:ok, renamed} = Portfolios.update_cash_account(Actor.owner_ui(), cash, %{name: name})
    renamed
  end

  defp rename!(depot, name) do
    {:ok, renamed} = Portfolios.update_securities_account(Actor.owner_ui(), depot, %{name: name})
    renamed
  end

  # The names the export carries for Tagesgeld and Depot Muster after `drift`
  # mapped onto the two and remembered, as the page sends it: it inserts
  # nothing and records what is a new name.
  defp remember!(portfolio, drift) do
    [savings, depot] =
      for {key, old} <- [savings: "Tagesgeld", depot: "Depot Muster"],
          do: Keyword.get(drift, key, old)

    existing = &{:existing, stored(&1, &2).id}

    assert {{:ok, _result}, written} =
             attempt(parse!(history(drift)), %{
               portfolio: {:existing, portfolio.id},
               cash_accounts: %{
                 "Test-Cash" => existing.("cash", "Test-Cash"),
                 savings => existing.("cash", "Tagesgeld")
               },
               depots: %{
                 depot => %{target: existing.("depot", "Depot Muster"), cash: "Test-Cash"}
               }
             })

    assert written == %{}

    for {kind, old, name} <- [{"cash", "Tagesgeld", savings}, {"depot", "Depot Muster", depot}],
        name != old,
        do: assert(stored(kind, old).former_names == [name])
  end

  # The account a name of the file resolves to by itself.
  defp resolved(export, "cash", name), do: prefilled(parse!(export)).cash_accounts[name]
  defp resolved(export, "depot", name), do: prefilled(parse!(export)).depots[name].target

  defp counts do
    %{
      cash: Portfolios.count_cash_accounts(),
      depots: Portfolios.count_securities_accounts(),
      securities: Catalog.count_securities(),
      bookings: Ledger.count_transactions()
    }
  end

  # The bookings that are not among `known`: kind, day, amount, and the names
  # of the accounts they stand on, by day.
  defp booked_since(known) do
    names = Map.new(Portfolios.list_cash_accounts(), &{&1.id, &1.name})
    known = MapSet.new(known, & &1.id)

    Ledger.list_transactions()
    |> Enum.reject(&(&1.id in known))
    |> Enum.sort_by(& &1.date, Date)
    |> Enum.map(
      &{&1.type, &1.date, digits(&1.gross_amount), names[&1.cash_account_id],
       names[&1.counter_cash_account_id]}
    )
  end

  # --- the page ------------------------------------------------------------------

  # A browser session of its own, whose parked preview goes with the test.
  defp session(conn, token) do
    on_exit(fn -> PreviewStore.delete(PreviewStore.key_for(token)) end)
    init_test_session(conn, %{"_csrf_token" => token})
  end

  defp choose(view, kind, name, choice) do
    choice = if kind == "depot", do: %{"target" => choice}, else: choice

    view
    |> element("form#pp-import-apply")
    |> render_change(mapping_params(%{kind => %{name => choice}}))

    settle(view)
  end

  # What a row sends for its account: its select's option, or, on a row with
  # no new booking, which shows none, its hidden input.
  defp chosen(view, kind, name) do
    field = if kind == "depot", do: "[name$='[target]']", else: "[name^='cash[']"
    row = mapping_row(kind, name)

    if has_element?(view, row <> " select" <> field),
      do: attribute(view, row <> " select#{field} option[selected]", "value"),
      else: attribute(view, row <> " input[type='hidden']" <> field, "value")
  end

  defp counted(view, kind, name),
    do: text(view, mapping_row(kind, name) <> " [data-role='mapping-count']")

  defp unseen_note("cash"), do: @cash_note
  defp unseen_note("depot"), do: @depot_note

  # The note of every name no stored booking knows.
  defp noted(view), do: texts(view, "[data-role='mapping-unseen-name'] .data-note__body")

  # Whether the confirm waits, described by the hint that says for what.
  defp waits?(view),
    do: has_element?(view, "#pp-import-confirm[disabled][aria-describedby='import-missing-hint']")
end
