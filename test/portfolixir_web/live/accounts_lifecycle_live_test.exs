defmodule PortfolixirWeb.AccountsLifecycleLiveTest do
  # ADR-0050 §4, §11, §12 on Accounts & depots (L5a, #328; board
  # 01-accounts-lifecycle, pick G1-A: the existing row menu, one dialog per
  # action; board 13-l5a-merged-from, G13.1-A). Every name is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2, store_cash!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      bucket!: 1,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      depot!: 3,
      portfolio!: 1
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, text: 2, text: 3, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount

  @former_note "#rename-dialog details > #rename-former-names-note"

  defp world do
    portfolio = portfolio!("Main")
    giro = cash!(portfolio, "Giro")
    depot = depot!(portfolio, giro, "Depot 1")
    old = cash!(portfolio, "Tagesgeld (alt)")
    depot_2 = depot!(portfolio, old, "Depot 2")
    festgeld = cash!(portfolio, "Festgeld", "USD")

    %{
      portfolio: portfolio,
      giro: giro,
      depot: depot,
      old: old,
      depot_2: depot_2,
      festgeld: festgeld
    }
  end

  # User story:
  # As the operator tidying up my accounts,
  # I want every depot and cash account row to carry its own row menu with
  # rename, merge and delete, ordered by consequence,
  # so that I change an account's identity where the account is listed.
  #
  # Acceptance criteria:
  # - The depot row, the cash row of a pair and a lone cash account each carry
  #   a kebab named for its entity; the repeated row of a shared account
  #   carries none.
  # - The menu lists Rename, Tag separately (the depot row of a pair that is
  #   tagged together only), Merge into…, then Delete last in danger colour.
  # - A split pair's depot row keeps its kebab.
  test "every entity row carries its own row menu, ordered by consequence", %{conn: conn} do
    w = world()
    {:ok, view, _html} = live(conn, "/portfolios")

    assert label(view, "#account-kebab-#{w.depot.id}") == "Actions for Depot 1"
    assert label(view, "#cash-kebab-#{w.giro.id}") == "Actions for Giro"
    assert label(view, "#cash-kebab-#{w.festgeld.id}") == "Actions for Festgeld"

    view |> element("#account-kebab-#{w.depot.id}") |> render_click()

    assert items(view, "#account-row-menu-#{w.depot.id}") ==
             ["Rename", "Tag separately", "Merge into…", "Delete"]

    assert has_element?(
             view,
             "#account-row-menu-#{w.depot.id} .row-context-menu__item--danger:last-child",
             "Delete"
           )

    view |> element("#cash-kebab-#{w.festgeld.id}") |> render_click()
    refute has_element?(view, "#account-row-menu-#{w.depot.id}")
    assert items(view, "#cash-row-menu-#{w.festgeld.id}") == ["Rename", "Merge into…", "Delete"]

    # Split the pair: the depot row keeps its kebab, without "Tag separately".
    view |> element("#account-kebab-#{w.depot.id}") |> render_click()
    view |> element("#split-pair-#{w.depot.id}") |> render_click()
    view |> element("#account-kebab-#{w.depot.id}") |> render_click()
    assert items(view, "#account-row-menu-#{w.depot.id}") == ["Rename", "Merge into…", "Delete"]
  end

  test "the repeated row of a shared cash account carries no kebab", %{conn: conn} do
    w = world()
    depot_3 = depot!(w.portfolio, w.giro, "Depot 3")
    {:ok, view, _html} = live(conn, "/portfolios")

    assert has_element?(view, "#account-row-depot-#{w.depot.id} #cash-kebab-#{w.giro.id}")
    refute has_element?(view, "#account-row-depot-#{depot_3.id} #cash-kebab-#{w.giro.id}")
    assert has_element?(view, "#account-kebab-#{depot_3.id}")
  end

  # User story:
  # As the operator renaming an account,
  # I want the rename dialog to say what happens to the old name,
  # so that I know whether an import that still names it books here.
  #
  # Acceptance criteria:
  # - "Rename" opens a dialog titled for the account, with the name field.
  # - It says the current name stays a former name, so an import naming it
  #   keeps booking here — or, while another account of the kind carries that
  #   name as its live name, that it is not kept and an import naming it books
  #   to that other account (the MCP rename description's two cases).
  # - Saving renames the account; the row updates in place, with the old name
  #   as its former-name line; the dialog closes and no banner appears.
  test "a rename says that the old name keeps booking here, and keeps it as a former name", %{
    conn: conn
  } do
    w = world()

    # The account and the depot in whose row it stands.
    table = [
      {"cash", w.giro, w.depot, "Rename — Giro",
       "The current name “Giro” stays a former name: an import that still names it keeps booking to this account.",
       "Hauptkonto", "former: Giro"},
      {"depot", w.depot_2, w.depot_2, "Rename — Depot 2",
       "The current name “Depot 2” stays a former name: an import that still names it keeps booking to this depot.",
       "Broker", "former: Depot 2"}
    ]

    for {kind, account, depot, title, consequence, name, former_line} <- table do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu_item(view, kind, account.id, "rename")
      assert {kind, text(view, "#rename-dialog h2", sep: "")} == {kind, title}
      assert {kind, former_case(view)} == {kind, consequence}

      view |> form("#rename-form", rename: %{name: name}) |> render_submit()

      assert %{name: ^name, former_names: former_names} = stored(account)
      assert {kind, former_names} == {kind, [account.name]}
      refute has_element?(view, "#rename-dialog"), kind
      # No banner: since #1064 (J7 = A) the page's one result slot is
      # `#accounts-result`, and a rename leaves it empty.
      refute has_element?(view, "#accounts-result .data-note"), kind

      assert {kind, texts(view, "#account-row-depot-#{depot.id} [data-role='account-former']")} ==
               {kind, [former_line]}
    end
  end

  test "the rename dialog says when the old name is not kept", %{conn: conn} do
    w = world()
    # A name two accounts shared before the name guard existed.
    store_cash!(w.portfolio, "Giro")

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu_item(view, "cash", w.giro.id, "rename")

    assert former_case(view) ==
             "Another cash account is also named “Giro”, so the current name is not kept: an import that names it books to that account. Merge or rename that account to change this."
  end

  # User story (closing-act finding EH-5):
  # As the operator whose account was stored with a trailing space before
  # names were trimmed, next to one of the same name without it,
  # I want saving the rename dialog unchanged to change nothing,
  # so that I am not refused for an edit I never made.
  #
  # Acceptance criteria:
  # - Submitting the stored name, which the dialog trims, closes the dialog
  #   with no error and no write; the stored name stays as it was.
  test "saving an untrimmed legacy name unchanged writes nothing", %{conn: conn} do
    w = world()
    legacy = store_cash!(w.portfolio, "Tagesgeld ")
    _twin = cash!(w.portfolio, "Tagesgeld")

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu_item(view, "cash", legacy.id, "rename")
    html = view |> form("#rename-form", rename: %{name: "Tagesgeld "}) |> render_submit()

    refute html =~ "is already the name of another cash account"
    refute has_element?(view, "#rename-dialog")
    assert Portfolios.get_cash_account(legacy.id).name == "Tagesgeld "
  end

  # User story:
  # As the operator choosing a name another account answers to,
  # I want the refusal at the field, naming the account and the way out,
  # so that I do not route an old export onto the wrong account.
  #
  # Acceptance criteria:
  # - A name another account of the kind carries, as its live or as a former
  #   name, is refused at the field, naming that account and the way out
  #   (DESIGN.md G1-A; review finding M-5, board 14 ⑤); nothing is written and
  #   the dialog stays.
  # - The German sentence states the fact and the way out without addressing
  #   the reader (#921, pick H8.3).
  test "a name another account answers to is refused at the field", %{conn: conn} do
    w = world()
    {:ok, _} = Portfolios.update_cash_account(Actor.owner_ui(), w.festgeld, %{name: "Tagesgeld"})

    table = [
      {conn, "cash", w.giro, "Festgeld",
       "“Festgeld” is a former name of “Tagesgeld”: an import under this name books there. Choose another name or remove it from “Tagesgeld”."},
      {conn, "cash", w.giro, "Tagesgeld (alt)",
       "“Tagesgeld (alt)” is already the name of another cash account. Choose another name, or merge or rename that account."},
      {german(conn), "depot", w.depot, "Depot 2",
       "„Depot 2“ heißt bereits ein anderes Depot. Einen anderen Namen wählen oder jenes Depot zusammenführen oder umbenennen."}
    ]

    for {conn, kind, account, name, refusal} <- table do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu_item(view, kind, account.id, "rename")
      view |> form("#rename-form", rename: %{name: name}) |> render_submit()

      assert {name, text(view, "#rename-error", sep: "")} == {name, refusal}
      assert has_element?(view, "#rename-form input[aria-invalid='true']"), name
      assert {name, stored(account).name} == {name, account.name}
    end
  end

  # User story (#965; #1191, Sprint 21 γ8, board 08):
  # As the operator renaming an account that keeps a former name another
  # account carries as its name (a state from before the name guard),
  # I want the refusal at the field in my language, its field named,
  # so that the dialog does not print a sentence that starts with a verb or
  # one written for the agent.
  #
  # Acceptance criteria:
  # - The refusal names the field, the name and the account that carries it;
  #   nothing is written.
  test "a rename that would keep a former name another account carries is refused", %{conn: conn} do
    w = world()
    overwrite!(w.giro, former_names: ["Festgeld"])

    for {conn, refusal} <- [
          {conn,
           ~s|Former names include "Festgeld", the name of cash account ##{w.festgeld.id} | <>
             "in this portfolio"},
          {german(conn),
           "Frühere Namen enthalten „Festgeld“, den Namen von Verrechnungskonto " <>
             "##{w.festgeld.id} in diesem Portfolio"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu_item(view, "cash", w.giro.id, "rename")
      view |> form("#rename-form", rename: %{name: "Hauptkonto"}) |> render_submit()

      assert text(view, "#rename-error", sep: "") == refusal
      assert stored(w.giro).name == "Giro"
    end
  end

  # User story (E25 S7, G20 on the L5a rename):
  # As the operator renaming an account on screen,
  # I want a name carrying a character I cannot see refused at the field,
  # naming that character by its code point,
  # so that no hidden text reaches the agent through an account name or,
  # after a merge, through a former name.
  #
  # Acceptance criteria:
  # - A name with a zero-width space (a cash account) or a bidirectional
  #   control (a depot) is refused at the field with the text rule's message
  #   naming the code point, a blank one with the request for a name; the field
  #   is marked invalid and nothing is written.
  test "a blank name and one with an invisible character are refused at the field", %{conn: conn} do
    w = world()

    for {kind, account, name, refusal} <- [
          {"cash", w.giro, "  ", "Enter a name."},
          {"cash", w.giro, "Giro\u200B2",
           "Name must not contain invisible characters (U+200B); retype the text without them"},
          {"depot", w.depot, "Depot \u202E1",
           "Name must not contain invisible characters (U+202E); retype the text without them"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu_item(view, kind, account.id, "rename")
      view |> form("#rename-form", rename: %{name: name}) |> render_submit()

      assert text(view, "#rename-error", sep: "") == refusal
      assert has_element?(view, "#rename-form input[aria-invalid='true']"), refusal
      assert {name, stored(account).name} == {name, account.name}
    end
  end

  # User story (#966; pick H8.5 = A, board 08-dialogs-copy; DESIGN.md G12.2-B):
  # As the operator renaming a depot whose name was stored with a character I
  # cannot see, before every writer refused one,
  # I want the rename dialog to say so under the field, and to mark a former
  # name that still carries such a character,
  # so that I can retype the name and decide, seeing it, whether an import may
  # keep finding the depot under the old spelling.
  #
  # Acceptance criteria:
  # - With the stored name in the field, one attention note follows the form,
  #   its disclosure spelling the character's code point; typed in anew, the
  #   note goes.
  # - Former names carrying such characters add one note inside the open
  #   "Former names", above the list, whose rows carry no mark of their own:
  #   an import that writes one exactly so keeps booking to this account.
  # - Clean names carry neither note.
  test "the rename dialog marks a stored and a former name with invisible characters", %{
    conn: conn
  } do
    w = world()
    overwrite!(w.depot, name: "Depot\u200B Nord", former_names: ["Depot 9", "Depot\u200B Alt"])

    for {conn, name_note, former_note, disclosure} <- [
          {conn, "The name contains 1 invisible character. Typed in anew, it is clean.",
           "A former name contains 1 invisible character. An import that writes it exactly so keeps booking to this depot.",
           "Names with the characters made visible"},
          {german(conn), "Der Name enthält 1 unsichtbares Zeichen. Neu eingegeben ist er sauber.",
           "Ein früherer Name enthält 1 unsichtbares Zeichen. Ein Import, der ihn genau so schreibt, bucht weiter auf dieses Depot.",
           "Namen mit sichtbar gemachten Zeichen"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu_item(view, "depot", w.depot.id, "rename")

      assert text(view, "#rename-name-note") =~ name_note
      assert text(view, "#rename-name-note") =~ "Depot[U+200B] Nord"
      assert "data-note--attention" in classes(view, "#rename-name-note")

      assert text(view, @former_note) =~ former_note
      assert text(view, @former_note) =~ disclosure
      assert text(view, @former_note) =~ "Depot[U+200B] Alt"
      refute text(view, @former_note) =~ "Depot 9"
      refute has_element?(view, "[data-role='former-names'] [data-role='invisible-text-note']")

      view |> form("#rename-form", rename: %{name: "Depot Nord"}) |> render_change()
      refute has_element?(view, "#rename-name-note")
    end
  end

  test "clean names carry no note, several affected former names share one", %{conn: conn} do
    w = world()

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu_item(view, "cash", w.giro.id, "rename")
    refute has_element?(view, "#rename-dialog [data-role='invisible-text-note']")
    refute has_element?(view, "#rename-dialog [data-role='former-names']")

    overwrite!(w.giro, former_names: ["Giro\u200B", "Tages\u200Bgeld"])

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu_item(view, "cash", w.giro.id, "rename")
    refute has_element?(view, "#rename-name-note")

    assert text(view, @former_note) =~
             "Former names contain 2 invisible characters. An import that writes one of them exactly so keeps booking to this account."
  end

  # User story:
  # As the operator,
  # I want an account's former names listed where I rename it, each
  # removable with a confirmation that says what removing costs,
  # so that I can stop an old name from routing imports here.
  #
  # Acceptance criteria:
  # - The dialog lists the former names under "Former names", each with
  #   Remove, whose confirmation reads "An import that still names '<name>'
  #   will then create a new account." (a new depot for a depot).
  # - Removing takes effect at once, journaled; the dialog stays open and a
  #   typed name stays typed.
  # - The row shows its newest former name and how many more ("+N").
  # - An account without one has no such list (the case above).
  test "lists former names and removes one with its consequence stated", %{conn: conn} do
    w = world()
    {:ok, giro} = Portfolios.update_cash_account(Actor.owner_ui(), w.giro, %{name: "Giro 2"})
    {:ok, _giro} = Portfolios.update_cash_account(Actor.owner_ui(), giro, %{name: "Hauptkonto"})

    {:ok, _} =
      Portfolios.update_securities_account(Actor.owner_ui(), w.depot_2, %{name: "Depot zwei"})

    {:ok, view, _html} = live(conn, "/portfolios")

    assert view
           |> element("#account-row-depot-#{w.depot.id} [data-role='account-former']")
           |> render() =~
             "former: Giro 2 +1"

    open_menu_item(view, "cash", w.giro.id, "rename")
    assert former_names(view) == ["Giro", "Giro 2"]

    remove = "#rename-dialog [data-role='remove-former-name'][phx-value-name='Giro']"

    assert attribute(view, remove, "data-confirm") ==
             "Remove “Giro” as a former name? An import that still names 'Giro' will then create a new account."

    view |> element("#rename-form") |> render_change(%{rename: %{name: "Typed"}})
    view |> element(remove) |> render_click()

    assert Portfolios.get_cash_account(w.giro.id).former_names == ["Giro 2"]
    assert former_names(view) == ["Giro 2"]
    assert has_element?(view, "#rename-form input[value='Typed']")

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu_item(view, "depot", w.depot_2.id, "rename")

    assert attribute(view, "#rename-dialog [data-role='remove-former-name']", "data-confirm") ==
             "Remove “Depot 2” as a former name? An import that still names 'Depot 2' will then create a new depot."
  end

  # User story (H17, security review 2026-10-12, Q6 A):
  # As the operator deleting an account that is still in use,
  # I want one question in the words of its kind, then a refusal that says
  # what uses it and offers the merge instead,
  # so that I never lose history and know the way forward.
  #
  # Acceptance criteria:
  # - Delete on a referenced account asks once: a referenced account's delete
  #   is refused and nothing changes.
  # - It then opens "Cannot delete", naming its bookings and linked depots,
  #   counted; the account stands.
  # - "Merge into…" in that dialog opens the merge's first step for it.
  test "a referenced account's delete asks, then is refused with Merge instead", %{conn: conn} do
    w = world()
    deposit!(%{portfolio: w.portfolio, cash: w.old}, "100.00", ~D[2025-01-02])
    deposit!(%{portfolio: w.portfolio, cash: w.old}, "50.00", ~D[2025-01-03])

    buy!(
      %{portfolio: w.portfolio, depot: w.depot, cash: w.giro},
      create_security!(ticker: nil),
      date: ~D[2025-01-03]
    )

    table = [
      {"cash", w.old,
       "Delete “Tagesgeld (alt)”? If the account still has bookings or a linked depot, the deletion is refused and nothing changes.",
       "“Tagesgeld (alt)” still has 2 bookings and 1 linked depot (Depot 2) — merge it first.",
       "Merge Tagesgeld (alt) Step 1 of 2 · Target"},
      {"depot", w.depot,
       "Delete “Depot 1”? If the depot still has bookings, the deletion is refused and nothing changes.",
       "“Depot 1” still has 1 booking — merge it first.", "Merge Depot 1 Step 1 of 2 · Target"}
    ]

    for {kind, account, question, refusal, merge_title} <- table do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_menu(view, kind, account.id)
      assert {kind, delete_question(view, kind, account.id)} == {kind, question}
      menu_item(view, kind, account.id, "delete") |> render_click()

      assert {kind, text(view, "#delete-blocked-dialog h2")} == {kind, "Cannot delete"}
      assert text(view, "#delete-blocked-dialog") =~ refusal, kind
      assert stored(account), kind

      view |> element("#delete-blocked-dialog [data-role='merge-instead']") |> render_click()
      refute has_element?(view, "#delete-blocked-dialog"), kind
      assert {kind, text(view, "#merge-dialog h2")} == {kind, merge_title}
    end
  end

  # User story (H17):
  # As the operator deleting an account from its row menu,
  # I want Delete to ask once whatever the menu saw when it opened,
  # so that an account whose bookings went away while the menu was open is
  # never deleted without the question every destructive click asks.
  #
  # Acceptance criteria:
  # - A menu opened while the account had bookings asks without claiming the
  #   account is free.
  # - When the bookings are gone by the click, the account is deleted after
  #   that question and the page says so.
  test "Delete asks although the bookings went while the menu was open", %{conn: conn} do
    w = world()
    account = cash!(w.portfolio, "Tagesgeld")
    booking = deposit!(%{portfolio: w.portfolio, cash: account}, "100.00", ~D[2025-01-02])

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu(view, "cash", account.id)

    # The booking goes while the menu is open (another tab, or the agent).
    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), booking)

    assert delete_question(view, "cash", account.id) ==
             "Delete “Tagesgeld”? If the account still has bookings or a linked depot, the deletion is refused and nothing changes."

    menu_item(view, "cash", account.id, "delete") |> render_click()

    refute stored(account)
    refute has_element?(view, "#delete-blocked-dialog")
    assert text(view, "#accounts-result", sep: "") =~ "“Tagesgeld” deleted."
  end

  # User story:
  # As the operator deleting an account nothing uses,
  # I want one confirmation that says it is unused, then the delete,
  # so that destructive actions are confirmed once, never twice.
  #
  # Acceptance criteria:
  # - Delete on an unreferenced account carries one confirmation naming it
  #   and saying it has no bookings and no linked depot; with buckets it adds
  #   that its bucket assignments are removed with it.
  # - Confirming deletes it (journaled, its bucket links first) and the row
  #   disappears.
  test "an unreferenced account is deleted after one confirmation", %{conn: conn} do
    w = world()
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), w.festgeld, [bucket!("Reserve").id])

    {:ok, view, _html} = live(conn, "/portfolios")
    open_menu(view, "cash", w.festgeld.id)

    assert delete_question(view, "cash", w.festgeld.id) ==
             "Delete “Festgeld”? The account has no bookings and no linked depot. Its bucket assignments are removed with it."

    menu_item(view, "cash", w.festgeld.id, "delete") |> render_click()

    refute stored(w.festgeld)
    refute has_element?(view, "#account-row-cash-#{w.festgeld.id}")
  end

  # User story:
  # As the operator looking at an account that absorbed another,
  # I want the row to say it was merged from that account and when,
  # so that a merge does not look like a rename (board 13, G13.1-A).
  #
  # Acceptance criteria:
  # - The survivor's row carries "merged from <source> · <date>", the newest
  #   merge and "+N" for older ones.
  # - The source's name is not repeated in the "former" line; a former name
  #   it carried is.
  # - In the rename dialog the merged name carries its origin line.
  test "the survivor says what it was merged from", %{conn: conn} do
    w = world()
    source = cash!(w.portfolio, "Sparkonto")

    {:ok, source} =
      Portfolios.update_cash_account(Actor.owner_ui(), source, %{name: "Tagesgeld 2"})

    tagesgeld = cash!(w.portfolio, "Tagesgeld")
    merge_cash!(source, tagesgeld)

    {:ok, view, _html} = live(conn, "/portfolios?locale=de")
    row = "#account-row-cash-#{tagesgeld.id}"
    today = Portfolixir.Clock.today() |> Calendar.strftime("%d.%m.%Y")

    assert text(view, "#{row} [data-role='account-merged-from']", sep: "") =~
             "zusammengeführt aus Tagesgeld 2 · #{today}"

    former = view |> element("#{row} [data-role='account-former']") |> render()
    assert former =~ "früher: Sparkonto"
    refute former =~ "Tagesgeld 2"

    # A second merge into the same account: the newest is named, "+1" counts
    # the older one.
    third = cash!(w.portfolio, "Tagesgeld 3")
    merge_cash!(third, tagesgeld)
    {:ok, view, _html} = live(conn, "/portfolios?locale=de")

    assert text(view, "#{row} [data-role='account-merged-from']", sep: "") =~
             "zusammengeführt aus Tagesgeld 3 · #{today} +1"

    open_menu_item(view, "cash", tagesgeld.id, "rename")

    assert view |> element("#rename-dialog [data-role='former-names']") |> render() =~
             "zusammengeführt am #{today}"
  end

  # User story:
  # As a German-locale operator,
  # I want the lifecycle controls in German,
  # so that the menu, the dialogs and the confirmations read as the boards do.
  test "translates the lifecycle controls for the German locale", %{conn: conn} do
    w = world()
    {:ok, view, _html} = live(conn, "/portfolios?locale=de")

    view |> element("#cash-kebab-#{w.festgeld.id}") |> render_click()

    assert items(view, "#cash-row-menu-#{w.festgeld.id}") ==
             ["Umbenennen", "Zusammenführen in…", "Löschen"]

    assert delete_question(view, "cash", w.festgeld.id) ==
             "„Festgeld“ löschen? Das Konto hat keine Buchungen und kein verknüpftes Depot."

    open_menu_item(view, "cash", w.giro.id, "rename")
    assert has_element?(view, "#rename-dialog h2", "Umbenennen — Giro")

    assert former_case(view) ==
             "Der bisherige Name „Giro“ bleibt als früherer Name gespeichert: Ein Import, der ihn noch nennt, bucht weiter auf dieses Konto."
  end

  test "a forged or stale lifecycle event changes nothing", %{conn: conn} do
    w = world()
    {:ok, view, _html} = live(conn, "/portfolios")

    for {event, payload} <- [
          {"row_rename", %{"kind" => "cash", "id" => "999999"}},
          {"row_rename", %{"kind" => "vault", "id" => "#{w.giro.id}"}},
          {"row_delete", %{"kind" => "cash", "id" => "abc"}},
          {"row_merge", %{"kind" => "depot"}},
          {"open_account_menu", %{"kind" => "cash", "id" => "-1"}}
        ] do
      render_hook(view, event, payload)
    end

    refute has_element?(view, "#rename-dialog")
    refute has_element?(view, "#merge-dialog")
    assert Portfolios.get_cash_account(w.giro.id)
  end

  # -- helpers ----------------------------------------------------------------

  defp open_menu(view, "cash", id),
    do: view |> element("#cash-kebab-#{id}") |> render_click()

  defp open_menu(view, "depot", id),
    do: view |> element("#account-kebab-#{id}") |> render_click()

  defp menu_item(view, kind, id, item),
    do: element(view, "#{menu(kind, id)} [data-role='menu-#{item}']")

  defp menu("cash", id), do: "#cash-row-menu-#{id}"
  defp menu("depot", id), do: "#account-row-menu-#{id}"

  defp open_menu_item(view, kind, id, item) do
    open_menu(view, kind, id)
    view |> menu_item(kind, id, item) |> render_click()
  end

  defp delete_question(view, kind, id),
    do: attribute(view, "#{menu(kind, id)} [data-role='menu-delete']", "data-confirm")

  defp former_case(view),
    do: text(view, "#rename-dialog [data-role='rename-former-case']", sep: "")

  defp stored(%CashAccount{id: id}), do: Portfolios.get_cash_account(id)
  defp stored(%SecuritiesAccount{id: id}), do: Portfolios.get_securities_account(id)

  defp items(view, menu),
    do: view |> element(menu) |> texts(".row-context-menu__item", sep: "")

  defp former_names(view),
    do:
      texts(view, "#rename-dialog [data-role='former-names'] li [data-role='former-name']",
        sep: ""
      )

  defp label(view, selector), do: attribute(view, selector, "aria-label")

  defp merge_cash!(source, target) do
    {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{
        plan_digest: preview.plan_digest
      })
  end
end
