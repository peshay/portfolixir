defmodule PortfolixirWeb.ImportsUploadSizeBoundsTest do
  # What the Imports page survives, and how large it gets. The sizes a parser
  # refuses, and what it holds of a file, are in
  # `Portfolixir.Imports.ParserRobustnessTest`.
  # async: false, since the dry run's gate and the preview store belong to the
  # whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.PPExport, only: [csv: 1]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      hold_refine!: 0,
      mapping_row: 2,
      release_refine!: 0,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PreviewStore

  # One browser session, whose preview is parked for its later visits: 24
  # characters of base64url, or the CSRF protection puts a token of its own in
  # its place.
  @token "HHHHHHHHHHHHHHHHHHHHHH45"

  # A page of a file at a cap, in bytes.
  @page_bound 2_000_000

  setup %{conn: conn} do
    key = PreviewStore.key_for(@token)
    on_exit(fn -> PreviewStore.delete(key) end)
    %{conn: init_test_session(conn, %{"_csrf_token" => @token}), key: key}
  end

  # User story (security review 2026-10-12, H58):
  # As the operator dropping an export whose bookings carry notes,
  # I want the Imports page to preview it and count what it books,
  # so that an ordinary file of mine can be previewed and applied.
  #
  # Acceptance criteria:
  # - An export of 2,000 deposits, each with a note of 100 bytes, previews,
  #   and the dry run behind the preview answers for all of them: the
  #   account's row says by how much its balance moves.
  test "an export of 2,000 bookings with a long note each previews and is counted",
       %{conn: conn} do
    note = String.duplicate("n", 100)

    rows =
      for day <- 1..2_000,
          do: "#{Date.add(~D[2015-01-01], day)};Einlage;;;;10,00;;;10,00;Test-Cash;;#{note};"

    portfolio!("Import target")
    {:ok, view, _html} = live(conn, "/imports")

    # The page and its dry run share the test's one connection: the run
    # starts once the page has read what it shows.
    hold_refine!()
    choose_file(view, "noted.csv", csv(rows))
    release_refine!()
    settle(view)

    assert text(view, mapping_row("cash", "Test-Cash") <> " [data-role='mapping-cash']") ==
             "Balance moves by +20,000.00 EUR"
  end

  # User story (security review 2026-10-12, H59):
  # As the operator dropping a file on the Imports page,
  # I want a file with more rows than the import is sized for refused before
  # its rows are built,
  # so that the page answers with the row cap's message instead of being
  # stopped by its own memory bound.
  #
  # Acceptance criteria:
  # - A CSV of 6 MB of empty lines is refused with the row cap's message, and
  #   the page takes the next file.
  test "a CSV of 6 MB of empty lines is refused with the row cap, and the page lives",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")

    assert upload(view, "rows.csv", csv([]) <> String.duplicate("\n", 6_000_000)) =~
             "sized for at most"

    assert has_element?(view, "form#pp-import-form.import-drop-zone")
  end

  # User story (E25 S5, F35, board 11):
  # As the operator dropping an export that names more accounts and depots
  # than one preview can show,
  # I want a named file error that says how to split the export,
  # so that the page never renders a preview too large to use.
  #
  # Acceptance criteria:
  # - A file past the cap is a named file error in the error band, the text
  #   names no number, and nothing is parked.
  # - A file at the cap previews, and its page stays bounded: every depot row
  #   offers each cash account of the file exactly once.
  test "a file past the cap on account names is a file error, one at the cap a bounded page",
       %{conn: conn, key: key} do
    %{accounts: cap} = PortfolioPerformance.max_names()
    half = div(cap, 2)
    long = String.duplicate("x", 40)

    purchases = fn depots ->
      csv(
        for i <- 1..depots,
            do:
              "2024-01-15;Kauf;Synthetic AG;1;1,00;1,00;;;1,00;Depot #{long} #{i};Cash #{long} #{i};;"
      )
    end

    portfolio!("Import target")
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "too-many.csv", purchases.(half + 1))

    message = text(view, ".alert-error[role=alert]")

    assert message =~
             "The file names too many different accounts, depots or securities for one preview."

    refute message =~ ~r/\d/
    assert PreviewStore.get(key) == nil

    page = upload(view, "at-cap.csv", purchases.(half))
    assert byte_size(page) < @page_bound

    accounts = Enum.sort(for i <- 1..half, do: "(import) Cash #{long} #{i}")
    depots = page |> document() |> Floki.find(".mapping-row.depot")
    assert length(depots) == half

    for depot <- depots do
      offered = texts(depot, "select[name$='[cash]'] option")
      assert Enum.filter(offered, &(&1 =~ "(import)")) == accounts
    end
  end

  # User story (security review 2026-10-12, H45; Sprint 21 γ7, Q1 B):
  # As the operator who drops an export naming many securities the catalog
  # does not hold,
  # I want the preview's security step to stay small whatever the catalog
  # holds,
  # so that the page renders, and renders again on every return to it, instead
  # of sending the whole catalog once per row.
  #
  # Acceptance criteria (board ux-design-2026-10-27/02-imports-mapping, Q1 B):
  # - A file at the parser's security cap previews with a row for each
  #   security and without a select: a row's remap control, a search loaded on
  #   demand, opens only when the operator asks.
  # - A security the catalog holds twice asks for a decision. A security of
  #   the catalog the file does not name is not on the page.
  # - A later visit, as a plain load and connected, stays within the same
  #   bounds.
  test "a file at the cap on securities previews without the catalog, on every visit",
       %{conn: conn, key: key} do
    %{securities: cap} = PortfolioPerformance.max_names()
    portfolio!("Import target")
    for i <- 1..5, _twin <- 1..2, do: create_security!(name: "File Security #{i}")
    for i <- 1..5, do: create_security!(name: "Catalog Security #{i}")

    export =
      csv(
        for i <- 1..cap,
            do: "2024-01-15;Kauf;File Security #{i};1;1,00;1,00;;;1,00;Depot;Cash;;"
      )

    {:ok, view, _html} = live(conn, "/imports")
    hold_refine!()
    choose_file(view, "at-cap.csv", export)
    release_refine!()
    uploaded = view |> settle() |> render()

    # The preview is parked, so each visit renders it again.
    assert PreviewStore.get(key) != nil
    load = conn |> get("/imports") |> html_response(200)
    visited = conn |> open("/imports") |> render()

    for {visit, page} <- [upload: uploaded, load: load, visit: visited] do
      assert {visit, byte_size(page) < @page_bound} == {visit, true}
      refute page =~ "Catalog Security", "#{visit} names a security of the catalog"
    end

    for {visit, page} <- [upload: uploaded, visit: visited] do
      step = page |> document() |> Floki.find("#import-security-mapping")
      assert {visit, Floki.find(step, "select, option")} == {visit, []}
      assert {visit, length(Floki.find(step, "[data-role='security-decision']"))} == {visit, 5}
      named = Regex.scan(~r/File Security \d+/, text(step)) |> List.flatten() |> Enum.uniq()
      assert {visit, length(named)} == {visit, cap}
    end
  end
end
