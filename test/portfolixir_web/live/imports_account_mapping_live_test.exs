defmodule PortfolixirWeb.ImportsAccountMappingLiveTest do
  # The preview's steps "Cash accounts from the export" and "Depots from the
  # export": the account each name of the file is mapped onto, what its row
  # says, and what the confirm makes of a choice. Which account a name leads
  # to, and what remembering writes, is
  # `Portfolixir.Imports.FormerNamesReimportTest`; the tag that tells
  # same-named accounts apart `PortfolixirWeb.AccountNamesTest`; a name the
  # stored history does not know `PortfolixirWeb.ImportsUnseenNameLiveTest`;
  # a row while a dry run runs `PortfolixirWeb.ImportsRecountLiveTest`.
  # async: false, since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      attempt: 2,
      deposit: 3,
      deposit: 4,
      interest: 3,
      json: 1,
      num: 1,
      parse!: 1,
      purchase: 4
    ]

  import Portfolixir.StoredRows, only: [store_cash!: 2, store_depot!: 3]
  import Portfolixir.WorldFixtures, only: [cash!: 2, depot!: 3, portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [confirm: 1, mapping_params: 1, mapping_row: 2, upload: 3]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, settle: 1, text: 2, text: 3, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  @fund %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}
  @nothing_new "No mapping needed: the import books nothing under this name."

  setup do
    %{portfolio: portfolio!("PP Import Target")}
  end

  # User story (#1168; ADR-0050 §3):
  # As the operator who drops an export again whose bookings are all
  # imported,
  # I want the preview to lead with that and to ask for no mapping,
  # so that a file that books nothing does not read like a fresh import.
  #
  # Acceptance criteria:
  # - The note leads, above the cards and outside the form, and says once, in
  #   the page's language, that nothing is created; no bucket tag is offered.
  # - Each row shows one line in its selects' place, whatever it would ask
  #   otherwise, and sends under their names what was prefilled.
  # - The confirm waits for nothing and changes nothing in the database.
  test "a file with nothing new leads with it, asks for nothing and books nothing", %{
    conn: conn,
    portfolio: portfolio
  } do
    history = [
      deposit("Test-Cash", "2000.00", "2026-01-02"),
      purchase({"Depot Muster", "Test-Cash"}, @fund, {"10", "1000.00"}, "2026-01-15"),
      interest("Tagesgeld", "1.25", "2026-01-31")
    ]

    apply!(parse!(json(history)), portfolio)
    test_cash = stored("cash", "Test-Cash")

    # A depot whose rows name no cash account, and a name mapped onto another
    # account without remembering it.
    more = [delivery("Depot Zwei"), interest("Savings", "1.35", "2026-03-31")]

    {{:ok, _result}, %{bookings: 2, depots: 1}} =
      attempt(parse!(json(more)), %{
        cash_accounts: %{"Savings" => {:existing, test_cash.id}},
        depots: %{
          "Depot Zwei" => %{target: {:create, "Depot Zwei"}, cash: {:existing, test_cash.id}}
        },
        remember: %{cash_accounts: %{"Savings" => false}}
      })

    # A second account of one name, from before the name guard.
    store_cash!(portfolio, "Tagesgeld")

    view = open(conn, "/imports")
    upload(view, "again.json", json(history ++ more))

    one = "1 booking already imported · nothing to create"
    two = "2 bookings already imported · nothing to create"

    for {row, kind, name, count, sent} <- [
          {"a known account", "cash", "Test-Cash", two, ["existing:#{test_cash.id}"]},
          {"a name two accounts carry", "cash", "Tagesgeld", one, [""]},
          {"a name no account carries", "cash", "Savings", one, ["create:Savings"]},
          {"a known depot", "depot", "Depot Muster", one,
           ["existing:#{stored("depot", "Depot Muster").id}", "pp:Test-Cash"]},
          {"a depot without a cash account in the file", "depot", "Depot Zwei", one,
           ["existing:#{stored("depot", "Depot Zwei").id}", ""]}
        ] do
      assert {row, selects(view, kind, name)} == {row, []}
      assert {row, sent(view, kind, name)} == {row, Enum.zip(fields(kind, name), sent)}
      assert {row, target(view, kind, name)} == {row, @nothing_new}
      assert {row, counted(view, kind, name)} == {row, count}
    end

    note = "#nothing-to-import-note.data-note--clamped[data-role='nothing-to-import']"
    assert has_element?(view, note <> " + .import-stats")
    refute has_element?(view, "form#pp-import-apply [data-role='nothing-to-import']")

    assert texts(view, "[data-role='nothing-to-import'] .data-note__text") == [
             "All 5 entries are already imported. The import creates nothing: " <>
               "no booking, no account, no depot, no security."
           ]

    refute has_element?(view, "input[name='bucket_tag']")
    refute has_element?(view, "#import-missing-hint")
    refute waits?(view)

    before = fingerprint()
    assert confirm(view) =~ "Created transactions: 0"
    assert fingerprint() == before

    view = open(german(conn), "/imports")
    upload(view, "again.json", json(history ++ more))

    assert text(view, note <> " .data-note__text") ==
             "Alle 5 Einträge sind bereits importiert. Der Import legt nichts an: " <>
               "keine Buchung, kein Konto, kein Depot, kein Wertpapier."

    assert target(view, "cash", "Test-Cash") ==
             "Keine Zuordnung nötig: Der Import bucht unter diesem Namen nichts."
  end

  # User story (#1168):
  # As the operator who drops an export again with a few new bookings,
  # I want only the rows that book something to ask for a mapping,
  # so that I decide what matters and nothing else.
  #
  # Acceptance criteria:
  # - A name with a new booking keeps its selects, and the bucket tag is
  #   offered.
  # - A cash account with nothing new keeps its select as long as a depot
  #   with a new booking names it as its cash account.
  test "a row with a new booking asks, and the cash account its depot names", %{
    conn: conn,
    portfolio: portfolio
  } do
    history = [
      deposit("Test-Cash", "2000.00", "2026-01-02"),
      purchase({"Depot Muster", "Test-Cash"}, @fund, {"10", "1000.00"}, "2026-01-15"),
      interest("Tagesgeld", "1.25", "2026-01-31")
    ]

    apply!(parse!(json(history)), portfolio)
    new = [interest("Tagesgeld", "1.40", "2026-03-31"), delivery("Depot Muster")]

    view = open(conn, "/imports")
    upload(view, "newer.json", json(history ++ new))

    for {kind, name, count} <- [
          {"cash", "Tagesgeld", "1 booking already imported · 1 new"},
          {"depot", "Depot Muster", "1 booking already imported · 1 new"},
          {"cash", "Test-Cash", "2 bookings already imported · nothing to create"}
        ] do
      assert {name, counted(view, kind, name)} == {name, count}
      assert {name, selects(view, kind, name)} == {name, fields(kind, name)}
    end

    refute has_element?(view, "[data-role='mapping-nothing-new']")
    refute has_element?(view, "[data-role='nothing-to-import']")
    assert has_element?(view, "#import-bucket-tag input[name='bucket_tag']")

    linked = "existing:#{stored("cash", "Test-Cash").id}"
    choose(view, %{"depot" => %{"Depot Muster" => %{"cash" => linked}}})
    assert selects(view, "cash", "Test-Cash") == []
    assert target(view, "cash", "Test-Cash") == @nothing_new
  end

  # User story (#475):
  # As the operator whose confirm is disabled,
  # I want the page to name the choice that is still missing,
  # so that I do not have to hunt for the empty select.
  #
  # The hints for an account and for a depot without a target are read with
  # the names the stored history does not know.
  test "a depot whose rows name no cash account asks for one", %{conn: conn} do
    view = open(conn, "/imports")
    rows = [deposit("Giro", "10.00", "2025-01-02"), delivery("Depot Zwei")]
    upload(view, "delivery.json", json(rows))

    assert chosen(view, "depot", "Depot Zwei") == ["create:Depot Zwei", ""]

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: cash account for depot: Depot Zwei"

    assert waits?(view)

    choose(view, %{"depot" => %{"Depot Zwei" => %{"cash" => "pp:Giro"}}})
    refute has_element?(view, "#import-missing-hint")
    refute waits?(view)

    assert confirm(view) =~ "Created transactions: 2"
    assert stored("depot", "Depot Zwei").cash_account_id == stored("cash", "Giro").id
  end

  # User story (#884; ADR-0050 §4):
  # As the operator with two accounts of one name from before the name guard,
  # I want that name left undecided and the two told apart in the list,
  # so that no booking lands on whichever of them is read first.
  #
  # Acceptance criteria:
  # - The select says "Decide…"; the note names both accounts and says why
  #   there is no prefill; the confirm waits.
  # - A cash account is told apart by its depots, a depot by its cash
  #   account.
  # - Once chosen, the bookings land on the chosen ones, and nothing offers to
  #   remember a name that is not one account's.
  test "a name two accounts carry is not prefilled, and the two are told apart", %{
    conn: conn,
    portfolio: portfolio
  } do
    [cash_a, cash_b] = for _twin <- 1..2, do: store_cash!(portfolio, "Verrechnung")
    for name <- ["Depot 1", "Depot 2"], do: depot!(portfolio, cash_a, name)
    depot!(portfolio, cash_b, "Depot 3")

    [depot_a, depot_b] =
      for name <- ["Giro", "Tagesgeld"],
          do: store_depot!(portfolio, cash!(portfolio, name), "Sparplan")

    view = open(conn, "/imports")

    upload(
      view,
      "twins.json",
      json([
        deposit("Verrechnung", "10.00", "2025-01-02"),
        purchase({"Sparplan", "Giro"}, @fund, {"10", "100.00"}, "2025-01-03")
      ])
    )

    for {kind, name, options, sentence} <- [
          {"cash", "Verrechnung",
           [{cash_a, "Verrechnung · at Depot 1, Depot 2"}, {cash_b, "Verrechnung · at Depot 3"}],
           "2 cash accounts are named “Verrechnung” (at Depot 1, Depot 2; at Depot 3), " <>
             "so there is no prefill."},
          {"depot", "Sparplan",
           [{depot_a, "Sparplan · with Giro"}, {depot_b, "Sparplan · with Tagesgeld"}],
           "2 depots are named “Sparplan” (with Giro; with Tagesgeld), so there is no prefill."}
        ] do
      row = mapping_row(kind, name)
      assert {name, hd(chosen(view, kind, name))} == {name, ""}
      assert {name, text(view, row <> " option[value=''][selected]")} == {name, "Decide…"}

      for {account, label} <- options,
          do: assert(option(view, kind, name, "existing:#{account.id}") == label)

      assert text(view, row <> " [data-role='mapping-ambiguous'] .data-note__body", sep: "") ==
               sentence <>
                 " The choice holds for this import's new bookings and cannot be remembered " <>
                 "while more than one account carries the name. Once only one does, the import " <>
                 "maps the name to it: renaming or merging under Accounts & depots."
    end

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: cash account: Verrechnung, target depot: Sparplan"

    assert waits?(view)

    for cash <- [stored("cash", "Tagesgeld"), cash_b] do
      choose(view, %{
        "cash" => %{"Verrechnung" => "existing:#{cash.id}"},
        "depot" => %{"Sparplan" => %{"target" => "existing:#{depot_b.id}"}}
      })

      refute has_element?(view, "[data-role='mapping-remember']")
      refute has_element?(view, "[data-role='mapping-not-remembered']")
    end

    refute waits?(view)
    assert confirm(view) =~ "Created transactions: 2"

    booked = Enum.map(Ledger.list_transactions(), &{&1.cash_account_id, &1.securities_account_id})
    assert Enum.sort(booked) == [{cash_b.id, nil}, {stored("cash", "Giro").id, depot_b.id}]
  end

  # User story (#884; ADR-0050 §4):
  # As the operator whose export names an account I have,
  # I want "+ Create new" for its name shown as impossible with its reason,
  # so that I never pick what the name guard would refuse at the end.
  test "\"+ Create new\" is disabled for a name that is taken, and says why", %{
    conn: conn,
    portfolio: portfolio
  } do
    rename!(cash!(portfolio, "Giro"), "Main account")
    cash!(portfolio, "Tagesgeld")
    for _twin <- 1..2, do: store_cash!(portfolio, "Zwilling")

    names = [
      {"Giro", "a former name of Main account"},
      {"Tagesgeld", "an account already has this name"},
      {"Zwilling", "the name of 2 accounts"}
    ]

    view = open(conn, "/imports")
    rows = for {name, _reason} <- names, do: deposit(name, "1.00", "2025-01-02")
    upload(view, "taken.json", json(rows))

    for {name, reason} <- names do
      assert has_element?(
               view,
               mapping_row("cash", name) <> " option[value='create:#{name}'][disabled]"
             ),
             name

      assert option(view, "cash", name, "create:#{name}") ==
               "+ Create new: #{name} — not possible: #{reason}"
    end

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: cash account: Zwilling"

    # Sent anyway, each counts as not chosen.
    choose(view, %{"cash" => Map.new(names, fn {name, _reason} -> {name, "create:#{name}"} end)})

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: cash account: Giro, " <>
               "cash account: Tagesgeld, cash account: Zwilling"

    assert waits?(view)
  end

  describe "a name mapped onto another of my accounts (ADR-0050 §4)" do
    # Three names of the file go onto Household: one no account carries, one
    # that is the former name of Main account, one that is Tagesgeld's name.
    setup %{conn: conn, portfolio: portfolio} do
      main = rename!(cash!(portfolio, "Giro"), "Main account")
      tagesgeld = cash!(portfolio, "Tagesgeld")
      household = cash!(portfolio, "Household")

      view = open(conn, "/imports")
      names = ["Cash EUR", "Giro", "Tagesgeld"]
      rows = for name <- names, do: deposit(name, "10.00", "2025-01-02")
      upload(view, "remap.json", json(rows))
      onto = %{"cash" => Map.new(names, &{&1, "existing:#{household.id}"})}

      %{view: view, onto: onto, main: main, tagesgeld: tagesgeld, household: household}
    end

    # User story (ADR-0050 §4: "the preview says so before the import is
    # applied"):
    # As the operator who maps a name of the file onto another account,
    # I want its row to say what remembering the choice does, or why it
    # cannot be remembered, and the result to say what was remembered,
    # so that no remembered name moves or fails without a word.
    #
    # Acceptance criteria:
    # - Only a changed row carries the box, ticked; not the prefill, nor
    #   "+ Create new".
    # - A name moved from another account names the account it leaves.
    # - Another account's own name is not offered, with the remedy.
    test "is remembered unless it is another account's own name", %{view: view} = world do
      %{onto: onto, main: main, tagesgeld: tagesgeld, household: household} = world
      refute has_element?(view, "[data-role='mapping-remember']")
      refute has_element?(view, "[data-role='mapping-not-remembered']")

      choose(view, onto)

      for {name, sentence} <- [
            {"Cash EUR",
             "“Cash EUR” becomes a former name of Household; once a booking under the name has " <>
               "been imported, a future import maps the name by itself."},
            {"Giro",
             "“Giro” becomes a former name of Household and is then no longer a former name of " <>
               "Main account."}
          ] do
        assert remember(view, name) == {"Remember this mapping", :ticked, sentence}
      end

      refute has_element?(view, mapping_row("cash", "Tagesgeld") <> " input[type='checkbox']")
      not_offered = mapping_row("cash", "Tagesgeld") <> " [data-role='mapping-not-remembered']"

      assert text(view, not_offered, sep: "") ==
               "“Tagesgeld” is already the name of another account; the choice holds for this " <>
                 "import only. Merging or renaming that account changes this: Accounts & depots."

      assert has_element?(view, not_offered <> " a[href='/portfolios']")

      choose(view, %{"cash" => %{"Cash EUR" => "create:Cash EUR"}})
      refute has_element?(view, mapping_row("cash", "Cash EUR") <> " input[type='checkbox']")

      choose(view, onto)
      assert confirm(view) =~ "Created transactions: 3"

      assert texts(view, "[data-role='remembered-names'] li", sep: "") == [
               "“Cash EUR” is now a former name of Household.",
               "“Giro” is now a former name of Household and no longer of Main account."
             ]

      assert Enum.map(Ledger.list_transactions(), & &1.cash_account_id) ==
               List.duplicate(household.id, 3)

      assert former_names([main, tagesgeld, household]) == [[], [], ["Cash EUR", "Giro"]]
    end

    # User story:
    # As the operator who maps a name for once,
    # I want to untick the box and read what the next import suggests,
    # so that a single remap moves no name.
    test "holds for this import only once the box is unticked",
         %{view: view, onto: onto} = world do
      choose(view, onto)
      choose(view, %{"remember" => %{"cash" => %{"Cash EUR" => "false", "Giro" => "false"}}})

      for {name, suggested} <- [{"Cash EUR", "+ Create new: Cash EUR"}, {"Giro", "Main account"}] do
        assert remember(view, name) ==
                 {"Remember this mapping", :unticked,
                  "Holds for this import only. A future import suggests “#{suggested}” again."}
      end

      assert confirm(view) =~ "Created transactions: 3"
      refute has_element?(view, "[data-role='remembered-names']")
      assert former_names([world.main, world.tagesgeld, world.household]) == [["Giro"], [], []]
    end
  end

  # User story (ADR-0050 §3, §4):
  # As the operator re-importing a later export after renaming an account,
  # I want its row to count what is imported and what is new and to say why
  # it is prefilled, and a prefill I leave alone to be remembered by nobody,
  # so that I see what the import does, and a former name an agent removes
  # while my preview is open stays removed.
  test "a former name prefills its account and says so; the prefill is not remembered", %{
    conn: conn,
    portfolio: portfolio
  } do
    history = [
      deposit("Giro", "100.00", "2025-01-02"),
      deposit("Tagesgeld", "50.00", "2025-01-03")
    ]

    apply!(parse!(json(history)), portfolio)
    main = rename!(stored("cash", "Giro"), "Main account")

    newer = for name <- ["Giro", "Tagesgeld"], do: deposit(name, "25.00", "2025-02-01")
    view = open(conn, "/imports")
    upload(view, "newer.json", json(history ++ newer))
    assert chosen(view, "cash", "Giro") == ["existing:#{main.id}"]
    assert counted(view, "cash", "Giro") == "1 booking already imported · 1 new"

    # The one line that explains a prefill is this row's.
    assert texts(view, "[data-role='mapping-basis']") == [
             "matched by a former name — Main account, formerly “Giro”"
           ]

    assert has_element?(view, mapping_row("cash", "Giro") <> " [data-role='mapping-basis']")

    agent = Actor.api_token_rw("synthetic-agent")
    {:ok, _account} = AccountNames.remove_former_name(agent, main, "Giro")

    assert confirm(view) =~ "Created transactions: 2"
    tagesgeld = stored("cash", "Tagesgeld")

    assert Enum.sort(Enum.map(Ledger.list_transactions(), & &1.cash_account_id)) ==
             Enum.sort([main.id, main.id, tagesgeld.id, tagesgeld.id])

    assert former_names([main]) == [[]]
  end

  # User story (ADR-0050 §10):
  # As the operator whose preview sat open while its account was merged away,
  # I want the confirm to stop, to say why and to map the name anew,
  # so that nothing books onto an account that is gone.
  test "a mapping onto an account merged away since writes nothing and is mapped anew", %{
    conn: conn,
    portfolio: portfolio
  } do
    old = cash!(portfolio, "Savings (old)")
    survivor = cash!(portfolio, "Savings")

    view = open(conn, "/imports")
    upload(view, "stale.json", json([deposit("Savings (old)", "100.00", "2025-01-02")]))
    assert chosen(view, "cash", "Savings (old)") == ["existing:#{old.id}"]
    merge!(old, survivor)

    assert confirm(view) =~
             "An account mapped in this preview was merged or deleted since it was opened"

    assert Ledger.list_transactions() == []
    assert chosen(view, "cash", "Savings (old)") == ["existing:#{survivor.id}"]

    assert confirm(view) =~ "Created transactions: 1"
    assert Enum.map(Ledger.list_transactions(), & &1.cash_account_id) == [survivor.id]
  end

  # User story (ADR-0050 §3):
  # As the operator re-importing a re-saved export after merging two of its
  # accounts,
  # I want each row to say that its bookings are there and that the transfer
  # between the two is dropped, although no content hash matches,
  # so that the preview says what the import does: create nothing.
  test "after a merge, a re-saved file counts nothing new and names the dropped transfer", %{
    conn: conn,
    portfolio: portfolio
  } do
    # The amounts written with other digits, so that every hash differs.
    export = fn digits ->
      transfer = %{"type" => "CASH_TRANSFER", "otherAccount" => "Tagesgeld"}

      json([
        deposit("Giro", "100." <> digits, "2025-01-02"),
        deposit("Tagesgeld", "50." <> digits, "2025-01-03"),
        deposit("Giro", "20." <> digits, "2025-02-01", transfer)
      ])
    end

    apply!(parse!(export.("00")), portfolio)
    merge!(stored("cash", "Tagesgeld"), stored("cash", "Giro"))

    view = open(conn, "/imports")
    upload(view, "resaved.json", export.("0"))

    for name <- ["Giro", "Tagesgeld"] do
      assert {name, counted(view, "cash", name)} ==
               {name,
                "1 booking already imported · 1 internal transfer dropped · nothing to create"}
    end

    assert text(view, "[data-role='nothing-to-import'] .data-note__text") ==
             "2 entries are already imported. 1 internal transfer is dropped: both of its " <>
               "accounts are one account now. The import creates nothing: no booking, " <>
               "no account, no depot, no security."

    before = Ledger.count_transactions()
    assert confirm(view) =~ "Created transactions: 0"
    assert Ledger.count_transactions() == before
  end

  # User story (security review, F42):
  # As the operator mapping an export whose account names contain brackets,
  # I want each row to keep exactly the choice I make,
  # so that a name from the file never rewrites another row's choice.
  #
  # The choice is sent as a browser sends the form: every field under the
  # name the page gave it, decoded on the way in.
  test "a name with brackets changes no other row's choice", %{conn: conn, portfolio: portfolio} do
    main = "existing:#{cash!(portfolio, "Main").id}"
    trade = &purchase({&1, "Victim"}, @fund, {"1", "1.00"}, "2024-01-15")

    view = open(conn, "/imports")

    upload(
      view,
      "brackets.json",
      json([
        deposit("Victim", "100.00", "2024-01-15"),
        deposit("Victim][x", "200.00", "2024-01-15"),
        trade.("D1"),
        trade.("D1][cash")
      ])
    )

    names = view |> document() |> Floki.attribute("#pp-import-apply select", "name")
    assert length(names) == 6
    refute Enum.any?(names, &(&1 =~ ~r/Victim|D1/)), inspect(names)

    view
    |> form("#pp-import-apply",
      cash: %{Mapping.row_key("cash", "Victim][x") => main},
      depot: %{Mapping.row_key("depot", "D1") => %{cash: main}}
    )
    |> render_change()

    settle(view)
    assert chosen(view, "cash", "Victim") == ["create:Victim"]
    assert chosen(view, "cash", "Victim][x") == [main]
    assert chosen(view, "depot", "D1") == ["create:D1", main]
    assert chosen(view, "depot", "D1][cash") == ["create:D1][cash", "pp:Victim"]
  end

  # User story (#1168):
  # As the operator reading a re-drop on a desktop,
  # I want a depot row with nothing to map to read like the cash rows,
  # so that all rows with nothing new line up.
  #
  # Acceptance criteria (board 01, rule ③):
  # - Above 720 px a depot row whose target is its last child (no cash
  #   select) takes the cash rows' two columns; under 720 px every row is one
  #   column already, so the rule sits in a `min-width: 721px` block.
  test "a depot row with no select takes the cash rows' columns above 720 px (rule ③)" do
    assert File.read!("priv/static/app.css") =~
             ~r/@media \(min-width: 721px\) \{\s*\.mapping-row\.depot:has\(> \.mapping-target:last-child\) \{\s*grid-template-columns: minmax\(10rem, 1fr\) minmax\(14rem, 1\.4fr\);\s*\}\s*\}/
  end

  test "the mapping row goes single-column under 720 px (board 04)" do
    app_css = File.read!("priv/static/app.css")

    assert app_css =~
             ~r/@media \(max-width: 720px\) \{\s*\.mapping-row,\s*\.mapping-row\.depot \{\s*grid-template-columns: 1fr;/
  end

  # --- the world -----------------------------------------------------------------

  # Shares delivered into a depot: a booking that names no cash account.
  defp delivery(depot) do
    %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => depot,
      "date" => "2026-03-02",
      "currency" => "EUR",
      "amount" => num("200.00"),
      "shares" => num("2"),
      "security" => @fund
    }
  end

  defp stored("cash", name), do: named(Portfolios.list_cash_accounts(), name)
  defp stored("depot", name), do: named(Portfolios.list_securities_accounts(), name)
  defp named(accounts, name), do: Enum.find(accounts, &(&1.name == name))

  defp former_names(accounts),
    do: for(account <- accounts, do: Repo.reload!(account).former_names)

  defp rename!(cash, name) do
    {:ok, renamed} = Portfolios.update_cash_account(Actor.owner_ui(), cash, %{name: name})
    renamed
  end

  defp merge!(source, target) do
    {:ok, %{plan_digest: digest}} = Lifecycle.preview_cash_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{plan_digest: digest})
  end

  # --- the page ------------------------------------------------------------------

  # Changes the mapping, written with the file's own names, and waits for the
  # recount.
  defp choose(view, mapping) do
    view |> element("form#pp-import-apply") |> render_change(mapping_params(mapping))
    settle(view)
  end

  # The form fields of a name: its account, and a depot's cash account.
  defp fields("cash", name), do: ["cash[#{Mapping.row_key("cash", name)}]"]

  defp fields("depot", name) do
    key = Mapping.row_key("depot", name)
    ["depot[#{key}][target]", "depot[#{key}][cash]"]
  end

  # The names of a row's selects, and the option each of them has selected.
  defp selects(view, kind, name),
    do: view |> document() |> Floki.attribute(mapping_row(kind, name) <> " select", "name")

  defp chosen(view, kind, name) do
    view
    |> document()
    |> Floki.attribute(mapping_row(kind, name) <> " select option[selected]", "value")
  end

  defp option(view, kind, name, value),
    do: text(view, mapping_row(kind, name) <> ~s( .mapping-target option[value="#{value}"]))

  # What a row without selects sends, by field.
  defp sent(view, kind, name) do
    for input <-
          view |> document() |> Floki.find(mapping_row(kind, name) <> " input[type='hidden']"),
        [field] = Floki.attribute(input, "name"),
        [value] = Floki.attribute(input, "value"),
        do: {field, value}
  end

  # Everything a row says under its name's select, or in its place.
  defp target(view, kind, name), do: text(view, mapping_row(kind, name) <> " .mapping-target")

  defp counted(view, kind, name),
    do: text(view, mapping_row(kind, name) <> " [data-role='mapping-count']", sep: "")

  # The box that remembers a changed row's choice: its label, its state and
  # the sentence under it.
  defp remember(view, name) do
    box = mapping_row("cash", name) <> " [data-role='mapping-remember']"
    ticked? = has_element?(view, box <> " input[type='checkbox'][name^='remember'][checked]")

    {text(view, box <> " label"), if(ticked?, do: :ticked, else: :unticked),
     text(view, box <> " small")}
  end

  # Whether the confirm waits, described by the hint that says for what.
  defp waits?(view),
    do: has_element?(view, "#pp-import-confirm[disabled][aria-describedby='import-missing-hint']")
end
