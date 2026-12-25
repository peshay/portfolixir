defmodule PortfolixirWeb.ImportsSecurityMappingLiveTest do
  # The preview's step "Securities from the export": what the import makes of
  # each security the file names, and how the operator decides it. Which
  # stored security a reference reaches is `Portfolixir.Imports.SecurityResolverTest`,
  # what the apply does with a choice
  # `Portfolixir.Imports.ApplierSecurityLadderTest`; that no row renders the
  # catalog, however large, `PortfolixirWeb.ImportsUploadSizeBoundsTest`.
  # async: false, since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [apply!: 2, fixture!: 1, isin: 2, json: 1, parse!: 1, purchase: 4]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 1, assign!: 2, buy!: 2, category!: 2, portfolio!: 1, tree!: 1]

  import PortfolixirWeb.ImportsPage, only: [confirm: 1, upload: 3]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 2, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Ledger

  @step "#import-security-mapping"
  @no_decision "No decision needed: the import books nothing for this security. " <>
                 "An ISIN change recorded here still takes effect."

  # What the picker says where more securities match than it lists.
  @cut "More than 25 securities match; the first 25 by name are shown, " <>
         "and a narrower search finds the rest."

  setup do
    %{portfolio: portfolio!("PP Import Target")}
  end

  # User story:
  # As the operator reading what an import makes of its securities,
  # I want the ones it knows and the ones it will create each behind one
  # line, and a name the file spells differently noted,
  # so that I see a rename although the import never touches my own names.
  #
  # Acceptance criteria:
  # - Each line counts in the singular for one, in English and in German.
  # - A matched row says what it matched by, and the file's own name where it
  #   differs from the stored one.
  # - Both lists stay as the operator folded them when the page changes.
  test "a file's securities are one that matches and one that is new", %{conn: conn} do
    security!(%{name: "Stored Name AG", isin: isin("XF", 1)})

    export =
      json([
        bought(%{"name" => "File Name AG", "isin" => isin("XF", 1)}, "2026-01-15"),
        bought(%{"name" => "Sorrel Bay Foods AG"}, "2026-01-16")
      ])

    view = open(conn, "/imports")
    upload(view, "two.json", export)

    assert text(view, "#import-matched-securities summary") ==
             "1 security matches existing records"

    assert texts(view, "#import-matched-securities li") == [
             "File Name AG → Stored Name AG (matched via ISIN) " <>
               "— file name: File Name AG; stored name kept"
           ]

    assert text(view, "#import-plain-creates summary") == "1 new security will be created"

    for list <- ["#import-matched-securities", "#import-plain-creates"],
        do: assert(attribute(view, "details#{list}", "phx-hook") == "DisclosureState")

    view = open(german(conn), "/imports")
    upload(view, "two.json", export)

    assert text(view, "#import-matched-securities summary") ==
             "1 Wertpapier passt zu bestehenden Einträgen"

    assert text(view, "#import-plain-creates summary") == "1 neues Wertpapier wird angelegt"
  end

  # User story (#1203):
  # As the operator confirming a file whose second row names the security its
  # first row creates,
  # I want the preview to show the second row matched onto that creation and
  # the confirm to book both rows on it,
  # so that the preview says what the apply does, and the apply's check of
  # what I approved never aborts the import it describes.
  test "a row matched onto the file's own creation is confirmed as previewed", %{conn: conn} do
    view = open(conn, "/imports")

    upload(
      view,
      "own.json",
      json([
        bought(%{"name" => "Bar Holding", "isin" => "DE000BARH010"}, "2026-01-05"),
        bought(%{"name" => "Bar Holding"}, "2026-01-06")
      ])
    )

    assert text(view, "#import-plain-creates summary") == "1 new security will be created"

    assert texts(view, "#import-matched-securities li") == [
             "Bar Holding → Bar Holding (matched via name)"
           ]

    assert confirm(view) =~ "Created transactions: 2"

    assert [%{id: id, name: "Bar Holding"}] = Catalog.list_securities()
    assert Enum.map(Ledger.list_transactions(), & &1.security_id) == [id, id]
  end

  describe "securities whose bookings are all imported (#923)" do
    # The rows of an earlier import, and the catalog as it moved on since:
    # another security carries the WKN of Twin Fund and of Grown Fund, a
    # security that holds configuration carries the name of Kept Fund, and
    # Moved Fund has another name and WKN.
    defp imported!(portfolio) do
      twin = %{"name" => "Twin Fund", "wkn" => "TWN001"}
      grown = %{"name" => "Grown Fund", "wkn" => "GRW001"}

      rows = [
        bought(twin, "2026-01-05"),
        bought(twin, "2026-01-06"),
        bought(%{"name" => "Kept Fund"}, "2026-01-07"),
        bought(%{"name" => "Moved Fund", "wkn" => "MVD001"}, "2026-01-08"),
        bought(grown, "2026-01-09")
      ]

      apply!(parse!(json(rows)), portfolio)

      rename!("Kept Fund", %{name: "Placeholder Fund"})
      rename!("Moved Fund", %{name: "Elsewhere Fund", wkn: "MVD999"})
      configured!(%{name: "Kept Fund", currency_code: "USD"})
      security!(%{name: "Twin Fund B", wkn: "TWN001"})
      security!(%{name: "Grown Fund B", wkn: "GRW001"})

      %{rows: rows, grown: grown}
    end

    # User story (#923):
    # As the operator re-importing a file whose bookings of a security are
    # all imported already,
    # I want that security to need no decision,
    # so that a choice the import would never use does not hold it.
    #
    # Acceptance criteria:
    # - A security that several stored ones share an identifier with, and one
    #   whose creation would strand configuration, say how many bookings are
    #   imported and that nothing is created; they show no candidate and no
    #   acknowledgment, and the hint does not name them.
    # - One the import would create anew is not counted among the new ones.
    # - With one booking more, the security asks for its decision as ever.
    # - The confirm books that one booking and creates no security.
    test "ask for no decision, unless one booking is new", %{conn: conn, portfolio: portfolio} do
      %{rows: rows, grown: grown} = imported!(portfolio)
      export = json(rows ++ [bought(grown, "2026-02-09")])
      securities = Catalog.count_securities()

      view = open(conn, "/imports")
      upload(view, "grown.json", export)

      for {name, count} <- [
            {"Twin Fund", "2 bookings already imported · nothing to create"},
            {"Kept Fund", "1 booking already imported · nothing to create"}
          ] do
        row = row(view, name)

        assert {name, text(view, row <> " [data-role='mapping-count']")} == {name, count}

        assert {name, text(view, row <> " [data-role='mapping-basis']")} ==
                 {name, @no_decision}

        assert {name, text(view, row <> " .mapping-target__current")} ==
                 {name, "Map elsewhere…"}

        refute has_element?(view, row <> " .merge-target"), name
        refute has_element?(view, row <> " input[type='checkbox']"), name
      end

      assert text(view, "#import-plain-creates summary") == "0 new securities will be created"

      grown_row = row(view, "Grown Fund")
      assert text(view, grown_row) =~ "Several existing securities share this identifier"
      refute has_element?(view, grown_row <> " [data-role='mapping-basis']")

      assert texts(view, grown_row <> " .merge-target__balance") == [
               "1 booking",
               "0 bookings",
               ""
             ]

      assert text(view, "#import-missing-hint") ==
               "Still to map before import: security: Grown Fund"

      assert has_element?(view, "#pp-import-confirm[disabled]")

      view = open(german(conn), "/imports")
      upload(view, "grown.json", export)
      row = row(view, "Twin Fund")

      assert text(view, row <> " [data-role='mapping-count']") ==
               "2 Buchungen bereits importiert · nichts anzulegen"

      assert text(view, row <> " [data-role='mapping-basis']") ==
               "Keine Entscheidung nötig: Der Import bucht für dieses Wertpapier nichts. " <>
                 "Ein hier erfasster ISIN-Wechsel wird trotzdem wirksam."

      choose(view, "Grown Fund", %{"choice" => "existing:#{stored!("Grown Fund").id}"})
      refute has_element?(view, "#import-missing-hint")
      refute has_element?(view, "#pp-import-confirm[disabled]")
      confirm(view)

      assert text(view, "[data-role='security-overrides']") ==
               "1 Wertpapier wurde manuell zugeordnet."

      assert Ledger.count_transactions() == length(rows) + 1
      assert Catalog.count_securities() == securities
    end

    # User story (#923 review round):
    # As the operator whose stored bookings were deleted after the preview
    # opened,
    # I want the confirm of rows that needed no decision to stop and write
    # nothing, and those rows to ask for their decision again,
    # so that a booking that turns out new never books under a security
    # nobody chose.
    test "ask again once their bookings are gone, and the confirm writes nothing", %{
      conn: conn,
      portfolio: portfolio
    } do
      %{rows: rows} = imported!(portfolio)
      rows = Enum.reject(rows, &(&1["security"]["name"] == "Grown Fund"))
      securities = Catalog.count_securities()

      view = open(conn, "/imports")
      upload(view, "again.json", json(rows))
      refute has_element?(view, "#pp-import-confirm[disabled]")

      for booking <- Ledger.list_transactions(),
          do: {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), booking)

      assert confirm(view) =~ "Security data changed while this preview was open"
      assert Ledger.count_transactions() == 0
      assert Catalog.count_securities() == securities

      assert text(view, row(view, "Twin Fund")) =~
               "Several existing securities share this identifier"

      assert text(view, row(view, "Kept Fund")) =~ "strategy configuration"
      refute has_element?(view, @step <> " [data-role='mapping-basis']")
      assert text(view, "#import-plain-creates summary") == "1 new security will be created"
      assert has_element?(view, "#pp-import-confirm[disabled]")

      assert text(view, "#import-missing-hint") ==
               "Still to map before import: security: Twin Fund, security: Kept Fund"
    end
  end

  # User story (ADR-0029 §3; #923; ADR-0050 §3):
  # As the operator importing a file in which securities carry a new ISIN,
  # I want to map each onto the security I hold and record the change with it,
  # so that the next file finds it, and so that the change is not dropped
  # where every booking of the security is imported already.
  #
  # Acceptance criteria:
  # - A security with a new booking asks for its decision and says why; the
  #   change is offered once a stored security is chosen.
  # - One whose bookings are all imported asks for nothing and still takes
  #   the change through its search.
  # - The confirm records both changes with the former ISIN and books only
  #   the new booking, on the security that was chosen.
  test "an ISIN change is recorded, also where no booking is new", %{
    conn: conn,
    portfolio: portfolio
  } do
    held = %{"name" => "Held Fund", "isin" => isin("XF", 12)}
    fresh = %{"name" => "Fresh Fund", "isin" => isin("XF", 22)}
    apply!(parse!(json([bought(held, "2026-01-05")])), portfolio)
    old_held = rename!("Held Fund", %{isin: isin("XF", 11)})
    old_fresh = security!(%{name: "Fresh Fund", isin: isin("XF", 21)})
    aliases = Catalog.list_identifier_aliases(old_held)

    view = open(conn, "/imports")
    upload(view, "changed.json", json([bought(held, "2026-01-05"), bought(fresh, "2026-01-06")]))

    row = row(view, "Fresh Fund")
    assert text(view, row) =~ "A likely match differs on a stronger identifier"

    assert text(view, "#import-missing-hint") ==
             "Still to map before import: security: Fresh Fund"

    refute has_element?(view, row <> " input[type='checkbox']")
    choose(view, "Fresh Fund", %{"choice" => "existing:#{old_fresh.id}"})

    assert text(view, row) =~
             "Record #{isin("XF", 22)} as an ISIN change (the current ISIN #{isin("XF", 21)} " <>
               "becomes a former-ISIN alias)"

    row = row(view, "Held Fund")
    assert text(view, row <> " [data-role='mapping-basis']") == @no_decision
    view |> element(row <> " button", "Map elsewhere…") |> render_click()
    search(view, "Held Fund", "Held")
    choose(view, "Held Fund", %{"choice" => "existing:#{old_held.id}"})

    for name <- ["Fresh Fund", "Held Fund"] do
      choose(view, name, %{"record_isin_change" => "true"})
      assert has_element?(view, row(view, name) <> " input[type='checkbox'][checked]"), name
    end

    assert confirm(view) =~ "Created transactions: 1"

    for {old, former, now} <- [
          {old_fresh, [isin("XF", 21)], isin("XF", 22)},
          {old_held, [isin("XF", 11) | Enum.map(aliases, & &1.former_isin)], isin("XF", 12)}
        ] do
      stored = Catalog.get_security!(old.id)
      assert {old.name, stored.isin} == {old.name, now}

      assert {old.name, Enum.map(Catalog.list_identifier_aliases(stored), & &1.former_isin)} ==
               {old.name, former}
    end

    assert Enum.sort(Enum.map(Ledger.list_transactions(), & &1.security_id)) ==
             Enum.sort([old_held.id, old_fresh.id])
  end

  # User story (ADR-0029 §2):
  # As the operator whose file would create a security beside one that carries
  # my strategy configuration,
  # I want to confirm that creation on its own row,
  # so that a rename never leaves my targets behind without a word.
  test "a creation that would strand configuration waits for its acknowledgment", %{conn: conn} do
    kept = configured!(%{name: "Kept Fund", currency_code: "USD"})

    view = open(conn, "/imports")
    upload(view, "kept.json", json([bought(%{"name" => "Kept Fund"}, "2026-01-05")]))
    row = row(view, "Kept Fund")

    assert text(view, row) =~
             "Creating this security would leave strategy configuration (category assignments " <>
               "or position targets) stranded on: Kept Fund. Map it to the existing security, " <>
               "or explicitly confirm the creation."

    assert text(view, row <> " label:has([name$='[ack]'])") ==
             "Create anyway (existing configuration stays unchanged)"

    assert has_element?(view, "#pp-import-confirm[disabled]")

    choose(view, "Kept Fund", %{"choice" => "existing:#{kept.id}"})
    refute has_element?(view, row <> " [name$='[ack]']")
    refute has_element?(view, "#pp-import-confirm[disabled]")

    choose(view, "Kept Fund", %{"choice" => "create"})
    assert has_element?(view, "#pp-import-confirm[disabled]")

    choose(view, "Kept Fund", %{"ack" => "true"})
    assert has_element?(view, row <> " input[type='checkbox'][name$='[ack]'][checked]")
    refute has_element?(view, "#pp-import-confirm[disabled]")

    assert confirm(view) =~ "Created transactions: 1"
    assert [%{security_id: booked_on}] = Ledger.list_transactions()
    assert %{name: "Kept Fund", currency_code: "EUR"} = Catalog.get_security!(booked_on)
  end

  # User story:
  # As the operator whose confirm fails on a security it should create,
  # I want the reason with the field's own label, in the page's language,
  # so that I know what to correct instead of reading an internal term.
  #
  # The file's second row carries the ISIN of one stored security and the WKN
  # of another, so it asks; "+ Create new" then collides on the ISIN.
  test "a security that cannot be created says why", %{conn: conn} do
    security!(%{name: "Share Class A", isin: "DE000COLL006"})
    security!(%{name: "Share Class B", wkn: "AMB001"})

    for {conn, question, message} <- [
          {conn,
           "Different identifiers point at different existing securities. " <>
             "Decide which one this entry belongs to.",
           "Creating the security failed: ISIN has already been taken"},
          {german(conn),
           "Verschiedene Identifikatoren zeigen auf verschiedene bestehende Wertpapiere. " <>
             "Entscheiden, zu welchem dieser Eintrag gehört.",
           "Anlegen des Wertpapiers fehlgeschlagen: ISIN ist bereits vergeben"}
        ] do
      view = open(conn, "/imports")
      upload(view, "collides.json", fixture!("duplicate_isin_create.json"))
      assert text(view, row(view, "Second AG")) =~ question

      choose(view, "Second AG", %{"choice" => "create"})
      confirm(view)

      assert text(view, "p.alert-error[role='alert']") == message
      assert Ledger.count_transactions() == 0
    end
  end

  describe "mapping a security elsewhere (board ux-design-2026-10-27/02-imports-mapping, Q1 B)" do
    # One file with a security the import would create, one like it that the
    # operator holds under another name, and one that two stored securities
    # share an identifier with; the catalog holds those three.
    setup %{conn: conn} do
      larkspur = security!(%{name: "Larkspur Rail AG", isin: "DE0001234565"})
      bright = for _ <- 1..2, do: security!(%{name: "Brightwater Utilities SE", wkn: "BWU001"})

      view = open(conn, "/imports")

      upload(
        view,
        "mapping.json",
        json([
          bought(%{"name" => "Sorrel Bay Foods AG"}, "2026-01-15"),
          bought(%{"name" => "Larkspur Rail Holding AG", "isin" => "DE0007654329"}, "2026-01-16"),
          bought(%{"name" => "Brightwater Utilities SE", "wkn" => "BWU001"}, "2026-01-17")
        ])
      )

      %{view: view, larkspur: larkspur, bright: Enum.map(bright, & &1.id)}
    end

    # User story (H45, Sprint 21 γ7, Q1 B; #1342):
    # As the operator reviewing the securities a file creates,
    # I want each plain creation to read as its answer with one control to
    # map it elsewhere, and nothing suggested until I search,
    # so that the preview carries no catalog list per row and the common case
    # reads at a glance.
    #
    # Acceptance criteria:
    # - The row names what is created; "Map elsewhere…" opens a search beside
    #   the one card "+ Create new", checked.
    # - A search lists its hits as cards after the creation, each with its
    #   currency, ISIN, day of creation and bookings.
    # - One status region says how many were found, for assistive technology
    #   only, or in plain sight that none was; it stands before the first
    #   search, so that the first announcement is not lost.
    # - A pick closes the search into the row's line and is counted no longer
    #   as new; the confirm books on it.
    test "a new security is mapped onto a stored one through a search", %{
      view: view,
      larkspur: larkspur,
      bright: bright
    } do
      name = "Larkspur Rail Holding AG"
      row = row(view, name)

      assert text(view, "#import-plain-creates summary") == "2 new securities will be created"

      assert text(view, row <> " .mapping-target__current") ==
               "Created as new: #{name} Map elsewhere…"

      assert attribute(view, row <> " input[type='hidden'][name$='[choice]']", "value") ==
               "create"

      view |> element(row <> " button", "Map elsewhere…") |> render_click()
      picker = row <> " .mapping-remap[role='group'][aria-label='Map elsewhere: #{name}']"
      field = picker <> " input[type='search']"
      status = picker <> " [role='status'][data-role='remap-status']"
      cards = picker <> " .merge-target"

      assert attribute(view, field, "aria-label") ==
               "Search securities: name, ISIN, WKN or ticker"

      assert attribute(view, field, "placeholder") == "Name, ISIN, WKN or ticker"
      assert text(view, picker <> " legend") == "Map to"
      assert texts(view, cards) == ["+ Create new: #{name}"]
      assert has_element?(view, cards <> " input[value='create'][checked]")
      assert text(view, status) == ""

      assert text(view, picker <> " .mapping-remap__basis") ==
               "The catalog is searched by name, ISIN, WKN and ticker; nothing is suggested."

      search(view, name, "Lark")
      created = PortfolixirWeb.Format.date(NaiveDateTime.to_date(larkspur.inserted_at))

      assert texts(view, cards) == [
               "+ Create new: #{name}",
               "Larkspur Rail AG EUR · DE0001234565 · created #{created} 0 bookings"
             ]

      assert text(view, status <> " .visually-hidden") == "1 security matches."

      search(view, name, "Brightwater")
      assert text(view, status <> " .visually-hidden") == "2 securities match."

      search(view, name, "Nothing like it")
      assert text(view, status <> " .mapping-remap__empty") == "No security matches."
      refute has_element?(view, status <> " .visually-hidden")

      search(view, name, "Lark")
      choose(view, name, %{"choice" => "existing:#{larkspur.id}"})

      refute has_element?(view, row <> " .mapping-remap")

      assert text(view, row <> " .mapping-target__current") ==
               "Mapped to: Larkspur Rail AG · EUR · DE0001234565 Change…"

      assert has_element?(view, row <> " input[type='checkbox'][name$='[record_isin_change]']")
      assert text(view, "#import-plain-creates summary") == "1 new security will be created"

      choose(view, "Brightwater Utilities SE", %{"choice" => "existing:#{hd(bright)}"})
      assert confirm(view) =~ "Created transactions: 3"

      assert text(view, "[data-role='security-overrides']") ==
               "2 securities were mapped manually."

      assert Ledger.count_transactions_by_security([larkspur.id]) == %{larkspur.id => 1}
      refute stored!(name)
    end

    # User story (H45, Sprint 21 γ7, Q1 B; design critic D, DD-S2):
    # As the operator asked to decide between securities that share an
    # identifier,
    # I want the candidates themselves as the choices, with "+ Create new"
    # beside them and a search for the rare case that is neither,
    # so that the row answers its own question without listing the catalog.
    #
    # Acceptance criteria:
    # - The cards are the candidates and the creation, none chosen; the step
    #   lists nothing else of the catalog. The confirm waits for a card.
    # - The search lists only what the cards do not show, and says when
    #   nothing else is left.
    # - A security picked from the search joins the cards.
    test "a decision's candidates are its cards, and a search is one ask away", %{
      view: view,
      bright: [first | _] = bright
    } do
      name = "Brightwater Utilities SE"
      other = security!(%{name: "Brightwater Harbour AG"})
      row = row(view, name)
      cards = row <> " fieldset[id^='decision-cards'] .merge-target"

      assert ids(view, cards) == bright
      assert texts(view, cards <> " b") == [name, name, "+ Create new: #{name}"]
      refute has_element?(view, cards <> " input[checked]")
      refute has_element?(view, "#{@step} select, #{@step} option, #{@step} datalist")
      refute text(view, @step) =~ "Larkspur Rail AG"

      assert has_element?(view, "#pp-import-confirm[disabled]")
      assert text(view, "#import-missing-hint") == "Still to map before import: security: #{name}"

      choose(view, name, %{"choice" => "existing:#{first}"})
      assert has_element?(view, cards <> " input[value='existing:#{first}'][checked]")
      refute has_element?(view, row <> " input[type='checkbox']")
      refute has_element?(view, "#pp-import-confirm[disabled]")

      view |> element(row <> " button", "Search for another security…") |> render_click()
      hits = row <> " .mapping-remap .merge-target"

      search(view, name, "Brightwater Utilities")
      assert ids(view, hits) == []
      assert text(view, row <> " .mapping-remap__empty") == "No other security matches."

      search(view, name, "Brightwater")
      assert ids(view, hits) == [other.id]

      choose(view, name, %{"choice" => "existing:#{other.id}"})
      assert ids(view, cards) == bright ++ [other.id]
      refute has_element?(view, row <> " .mapping-remap")
    end

    # User story (UX-DR26, a cut list says so; the picker's cap of 25):
    # As the operator searching by a word that many securities carry,
    # I want the picker to say that it shows only the first of them,
    # so that I narrow the search instead of taking the 25 cards for all there
    # is.
    #
    # Acceptance criteria:
    # - Exactly 25 matches are the whole answer. With one more, the 25 stay
    #   and the region says in plain sight that the list is cut; the cap is
    #   never announced as the count.
    # - The candidates a decision already shows take no place in the 25.
    # - A narrower search finds the one that was cut.
    test "a search that finds more than 25 says that its list is cut", %{view: view} do
      for i <- 11..35, do: security!(%{name: "Brightwater Water Works #{i}"})
      created = "Sorrel Bay Foods AG"
      decision = "Brightwater Utilities SE"
      view |> element(row(view, created) <> " button", "Map elsewhere…") |> render_click()

      view
      |> element(row(view, decision) <> " button", "Search for another security…")
      |> render_click()

      searches = [{created, "Water Works"}, {decision, "Brightwater"}]
      hits = &(row(view, &1) <> " .mapping-remap .merge-target[data-id]")
      status = &(row(view, &1) <> " [data-role='remap-status']")

      for {name, word} <- searches do
        search(view, name, word)
        assert {name, length(ids(view, hits.(name)))} == {name, 25}
        assert {name, text(view, status.(name))} == {name, "25 securities match."}
      end

      last = security!(%{name: "Brightwater Water Works 36"})

      for {name, word} <- searches do
        search(view, name, word)
        assert {name, length(ids(view, hits.(name)))} == {name, 25}
        refute last.id in ids(view, hits.(name)), name
        assert {name, texts(view, status.(name) <> " > *")} == {name, [@cut]}
        assert has_element?(view, status.(name) <> " > p[data-role='remap-cut']"), name
      end

      search(view, created, "Water Works 36")
      assert ids(view, hits.(created)) == [last.id]
      assert text(view, status.(created)) == "1 security matches."
    end

    # User story (H45, Sprint 21 γ7, Q1 B; the γ7 review, R-S1): As the
    # operator mapping a security with the keyboard, I want the focus in the
    # search field when the picker opens, on "Change…" once I picked, and the
    # cards browsed with the arrow keys without each arrow committing a pick,
    # so that I never lose my place to the page's top and can look at every
    # card before I choose one.
    #
    # Acceptance criteria:
    # - At rest no row's control takes the focus (`phx-mounted` focus on no
    #   "Map elsewhere…").
    # - The opened picker's search field takes the focus as it mounts.
    # - After a pick, that row's "Change…" takes the focus as it mounts; no
    #   other row's control does.
    # - The picker's cards and a decision row's cards are a `RemapCards`
    #   group (`phx-hook`, an id of their own): the arrow keys, Home and End
    #   move the focus between the cards without checking one; Space or Enter
    #   picks the focused card, and Enter never submits the import.
    test "the picker keeps the keyboard's place: focus on open and on pick, cards browsed by arrow",
         %{view: view, larkspur: larkspur} do
      name = "Larkspur Rail Holding AG"
      row = row(view, name)
      assert focus_on_mount(view, @step <> " button.link-button") == []

      view |> element(row <> " button", "Map elsewhere…") |> render_click()
      assert focus_on_mount(view, row <> " .mapping-remap input[type='search']") == [true]

      groups = @step <> " fieldset.merge-targets"
      assert has_element?(view, groups <> "[phx-hook='RemapCards'][id^='remap-cards-']")
      assert has_element?(view, groups <> "[phx-hook='RemapCards'][id^='decision-cards-']")

      choose(view, name, %{"choice" => "existing:#{larkspur.id}"})
      assert focus_on_mount(view, row <> " button.link-button") == [true]
      assert focus_on_mount(view, row(view, "Sorrel Bay Foods AG") <> " button") == []

      hook = File.read!("lib/portfolixir_web/layout_view.ex")
      [_, remap_cards] = String.split(hook, "Hooks.RemapCards = {", parts: 2)
      [remap_cards | _] = String.split(remap_cards, "\n            };", parts: 2)

      for key <- ~w(ArrowDown ArrowUp ArrowRight ArrowLeft Home End Enter),
          do: assert(remap_cards =~ ~s("#{key}"), "RemapCards does not handle #{key}")

      assert remap_cards =~ "preventDefault"
      assert remap_cards =~ ".focus()"
    end
  end

  # User story (#1130; board ux-design-2026-11-03-sprint23-i1 ③):
  # As the operator whose full export misses securities that carry strategy
  # configuration,
  # I want them named in one note with the remedy in view, each a link to its
  # page,
  # so that a rename or an ISIN change does not leave my targets behind.
  test "configured securities the file misses are named, each a link to its page", %{
    conn: conn,
    portfolio: portfolio
  } do
    leftover = configured!(%{name: "Leftover AG", isin: "DE000LEFT003"})
    coin = configured!(%{name: "Leftover Coin"})
    world = Map.put(add_depot(portfolio), :portfolio, portfolio)
    for security <- [leftover, coin], do: buy!(world, security)

    view = open(conn, "/imports")
    upload(view, "sample.json", fixture!("sample.json"))

    note =
      "#import-unmatched-config.data-note--attention.data-note--clamped" <>
        "[data-role='unmatched-config']"

    assert text(view, note <> " .data-note__word") == "Attention"

    assert text(view, note <> " .data-note__text h3") ==
             "Configured securities this import does not touch"

    assert text(view, note <> " .data-note__text p") =~
             "Remedy: record the ISIN change on the security (or, without an ISIN, rename it " <>
               "in-app to match, or remap it below), then re-run the import."

    assert texts(view, note <> " .data-note__actions li", sep: "") == [
             "Leftover AG · DE000LEFT003",
             "Leftover Coin"
           ]

    for security <- [leftover, coin],
        do:
          assert(
            text(view, note <> " .data-note__actions a[href='/securities/#{security.id}']") ==
              security.name
          )

    refute has_element?(view, note <> " .data-note__text a")

    view = open(german(conn), "/imports")
    upload(view, "sample.json", fixture!("sample.json"))

    assert text(view, note <> " .data-note__text h3") ==
             "Konfigurierte Wertpapiere, die dieser Import nicht berührt"

    assert text(view, note <> " .data-note__text p") =~ "Abhilfe: den ISIN-Wechsel"
  end

  # User story (2026-07-29, issue #607):
  # As the operator importing a small file that adds a few bookings,
  # I want the check for leftover configuration to stay quiet and say why,
  # so that the note does not bury a real rename under every other configured
  # security in the portfolio.
  test "a file that adds a few bookings skips that check and says so", %{
    conn: conn,
    portfolio: portfolio
  } do
    world = Map.put(add_depot(portfolio), :portfolio, portfolio)
    for index <- 1..6, do: buy!(world, configured!(%{name: "Configured #{index} AG"}))

    view = open(conn, "/imports")
    upload(view, "sample.json", fixture!("sample.json"))

    refute has_element?(view, "#import-unmatched-config")

    assert text(view, "#import-unmatched-config-skipped") =~
             "Leftover-configuration check skipped: this file references only part of the " <>
               "transacted securities, so it reads as an incremental import rather than a full " <>
               "re-export."
  end

  # Acceptance criteria:
  # - At rest and with only the count, the search's status region adds no row
  #   and no gap to the picker (#1342); the line that says the list is cut
  #   takes its row.
  # - Under 560 px the note of the missed securities wraps like every note
  #   that carries a list (#1130).
  test "the step's look, as the stylesheet states it" do
    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\.mapping-remap__status:not\(:has\(\.mapping-remap__empty\)\) \{\s*position: absolute;/

    assert css =~
             ~r/\.mapping-remap__status:has\(\.mapping-remap__cut\) \{\s*position: static;/

    [_, phone] = String.split(css, "/* ②b A note that carries a list", parts: 2)
    [wrap_list | _] = String.split(phone, "{", parts: 2)
    assert wrap_list =~ ~s([data-role="unmatched-config"])
  end

  # --- the file and the catalog --------------------------------------------------

  # A purchase on `date` of `security`, as the file names it.
  defp bought(security, date) do
    security = Map.put_new(security, "currency", "EUR")
    purchase({"Test-Depot", "Test-Cash"}, security, {"10", "100.00"}, date)
  end

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), Map.merge(%{currency_code: "EUR"}, attrs))

    security
  end

  # A security filed under a category: it carries strategy configuration.
  defp configured!(attrs) do
    security = security!(attrs)
    assign!(security, category!(tree!("Strategy of #{security.name}"), "Core"))
    security
  end

  defp stored!(name), do: Enum.find(Catalog.list_securities(), &(&1.name == name))

  defp rename!(name, attrs) do
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), stored!(name), attrs)
    security
  end

  # --- the page ------------------------------------------------------------------

  # The key of the row that names the file's security `name`.
  defp key(view, name) do
    [key] =
      for row <- view |> document() |> Floki.find("#{@step} [data-security-row]"),
          row |> Floki.find(".source") |> Floki.text(deep: false) |> String.trim() == name,
          key <- Floki.attribute(row, "data-security-row"),
          do: key

    key
  end

  defp row(view, name), do: "#{@step} [data-security-row='#{key(view, name)}']"

  # The search field belongs to a form of its own, so typing in it searches
  # and never submits the import.
  defp search(view, name, words) do
    key = key(view, name)

    view
    |> element("form#remap-search-#{key}")
    |> render_change(%{"remap" => %{key => %{"q" => words}}})
  end

  defp choose(view, name, choice) do
    view
    |> element("form#pp-import-apply")
    |> render_change(%{"security" => %{key(view, name) => choice}})

    settle(view)
  end

  defp ids(view, selector) do
    for card <- view |> document() |> Floki.find(selector),
        id <- Floki.attribute(card, "data-id"),
        do: String.to_integer(id)
  end

  # For each element `selector` finds, whether it takes the focus as it
  # mounts (`phx-mounted` holding a focus command); elements without one
  # are left out.
  defp focus_on_mount(view, selector) do
    view
    |> document()
    |> Floki.find(selector)
    |> Enum.flat_map(&Floki.attribute(&1, "phx-mounted"))
    |> Enum.map(fn ops -> Enum.any?(Jason.decode!(ops), &match?(["focus", _], &1)) end)
  end
end
