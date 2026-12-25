defmodule PortfolixirWeb.ImportsExplanationsLiveTest do
  # The parser warnings of the import preview, which a long file could push the
  # mapping down with (board ux-design-2026-11-03-sprint23-i1). async: false,
  # since the preview store belongs to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.PPExport, only: [deposit: 3, json: 1, num: 1]
  import PortfolixirWeb.ImportsPage, only: [upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # User story (Sprint 23, Lane I, Imports; board
  # ux-design-2026-11-03-sprint23-i1 ③ ⑦):
  # As the operator previewing a Portfolio Performance export,
  # I want the parser warnings cut to two lines with their remedy in view,
  # so that the mapping stays near the top and nothing they say is lost.
  #
  # Acceptance criteria:
  # - The heading and the rows stand in the clamped text, the copy button in
  #   the actions.
  #
  # The notes that nothing is new and that configured securities are missing
  # clamp too; they are read with their steps, in
  # `PortfolixirWeb.ImportsAccountMappingLiveTest` and
  # `PortfolixirWeb.ImportsSecurityMappingLiveTest`.
  test "the parser warnings clamp with their remedy in view", %{conn: conn} do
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
