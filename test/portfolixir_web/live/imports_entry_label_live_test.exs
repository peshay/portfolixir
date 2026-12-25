defmodule PortfolixirWeb.ImportsEntryLabelLiveTest do
  # A JSON export numbers its rows by their place in the `transactions` list,
  # not by a line of the file, so the import page calls them entries; a CSV
  # keeps the row a spreadsheet shows (#1179, #1128). The preview's warnings
  # and its correction section are read in imports_correction_live_test.exs.
  use PortfolixirWeb.ConnCase

  import Portfolixir.PPExport, only: [apply!: 2, csv: 1, deposit: 3, json: 1, parse!: 1]
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]
  import PortfolixirWeb.ImportsPage, only: [confirm: 1, upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]

  # User story (#1179, Sprint 21 γ7; board 07 ⑥ and ⑨): As the operator
  # reading the done page of a JSON import, I want its lists to name rows as
  # entries too, and a CSV's to keep rows, so that the word means one thing
  # per format.
  #
  # Acceptance criteria:
  # - A JSON file dropped again lists its skipped records as "Entry 1: …",
  #   never "Row 1: …".
  # - A CSV file's parser warning still reads "Row N: … — row not
  #   imported".
  test "a JSON done page names entries, and a CSV keeps rows", %{conn: conn} do
    body = json([deposit("Test-Cash", "1000.00", "2026-01-02")])
    apply!(parse!(body), portfolio!("PP Import Target"))

    view = open(conn, "/imports")
    upload(view, "history.json", body)
    confirm(view)

    skipped = text(view, "[data-role='duplicate-entries']")
    assert skipped =~ "Entry 1: Deposit"
    refute skipped =~ "Row 1"

    view = open(conn, "/imports")

    upload(
      view,
      "export.csv",
      csv([
        "2026-01-02;Einlage;;;;1.000,00;;;;Test-Cash;;;",
        "2026-01-05;Umbuchung (Ausgang);;;;100,00;;;;Test-Cash;;;"
      ])
    )

    assert text(view, "[data-role='parser-warnings'] pre") ==
             "Row 3: transfer without a counter account — row not imported"
  end
end
