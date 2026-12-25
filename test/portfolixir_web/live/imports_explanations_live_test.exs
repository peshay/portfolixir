defmodule PortfolixirWeb.ImportsExplanationsLiveTest do
  # The two notes of the import preview that a long file could push the
  # mapping down with (board ux-design-2026-11-03-sprint23-i1). async: false,
  # since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport,
    only: [apply!: 2, deposit: 3, json: 1, num: 1, parse!: 1, purchase: 4]

  import Portfolixir.WorldFixtures, only: [portfolio!: 1]
  import PortfolixirWeb.ImportsPage, only: [upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # User story (Sprint 23, Lane I, Imports; board
  # ux-design-2026-11-03-sprint23-i1 ③ ⑦):
  # As the operator previewing a Portfolio Performance export,
  # I want each note cut to two lines with its remedy in view,
  # so that the mapping stays near the top and nothing a note says is lost.
  #
  # Acceptance criteria:
  # - „Alle 2 Einträge sind bereits importiert. …“ (`nothing-to-import`)
  #   clamps: `data-note--clamped`, an id, the sentence in its text.
  # - The parser warnings clamp the same way: the heading and the rows in
  #   the text, the copy button in the actions.
  # - „Quellformat: JSON“ stays.
  #
  # The note of the configured securities a file misses clamps too; it is read
  # in `PortfolixirWeb.ImportsSecurityMappingLiveTest`.
  test "the preview's notes clamp with their remedy in view", %{conn: conn} do
    fund = %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}

    history =
      json([
        deposit("Test-Cash", "2000.00", "2026-01-02"),
        purchase({"Depot Muster", "Test-Cash"}, fund, {"10", "1000.00"}, "2026-01-15")
      ])

    apply!(parse!(history), portfolio!("PP Import Target"))

    view = open(german(conn), "/imports")
    upload(view, "history.json", history)

    assert has_element?(view, "p.muted", "Quellformat: JSON")

    nothing = "#nothing-to-import-note.data-note--clamped[data-role='nothing-to-import']"

    assert text(view, nothing <> " .data-note__text") ==
             "Alle 2 Einträge sind bereits importiert. Der Import legt nichts an: " <>
               "keine Buchung, kein Konto, kein Depot, kein Wertpapier."

    # A delivery with a tax refund: a parser warning, the rest previews.
    delivery = %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => "Test-Depot",
      "date" => "2026-02-03",
      "currency" => "EUR",
      "amount" => num("999.60"),
      "shares" => num("10"),
      "security" => %{"name" => "Arbolia Inc.", "currency" => "EUR"},
      "units" => [%{"type" => "TAX", "amount" => num("-0.40")}]
    }

    view = open(german(conn), "/imports")
    upload(view, "refund.json", json([deposit("Test-Cash", "2000.00", "2026-02-02"), delivery]))

    box = "#parser-warnings-box.data-note--clamped[data-role='parser-warnings']"
    assert text(view, box <> " .data-note__text h3") == "Parser-Warnungen"
    assert text(view, box <> " .data-note__text pre") =~ ~r/^Eintrag 2: Einlieferung/
    assert has_element?(view, box <> " .data-note__actions button#copy-parser-warnings")
    refute has_element?(view, box <> " .data-note__text button")
  end
end
