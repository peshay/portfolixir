defmodule PortfolixirWeb.ImportsUploadSizeBoundsTest do
  # What the Imports page survives. The sizes a parser refuses, and what it
  # holds of a file, are in `Portfolixir.Imports.ParserRobustnessTest`.
  # async: false, since the dry run's gate belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.PPExport, only: [csv: 1]
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [
      choose_file: 3,
      hold_refine!: 0,
      mapping_row: 2,
      release_refine!: 0,
      upload: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [settle: 1, text: 2]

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
end
