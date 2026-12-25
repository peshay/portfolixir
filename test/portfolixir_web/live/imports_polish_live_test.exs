defmodule PortfolixirWeb.ImportsPolishLiveTest do
  # An unsupported version string on the import page. Every value is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ImportsPage, only: [upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # User story (#1267):
  # As the operator dropping a JSON file whose version is a long string,
  # I want the file error to name it shortened, as the row messages do,
  # so that the error band does not fill with the file's text.
  #
  # Acceptance criteria:
  # - A version string past 40 characters is cut at 40 and the cut marked
  #   "…"; a short one is named whole.
  test "an unsupported version string is named shortened (#1267)", %{conn: conn} do
    long = String.duplicate("v", 41) <> String.duplicate("x", 500)

    view = open(german(conn), "/imports")
    page = upload(view, "long.json", ~s({"version": "#{long}", "transactions": []}))

    assert text(view, ".alert-error[role=alert]") =~
             "Nicht unterstützte PP-JSON-Version: " <> String.duplicate("v", 40) <> "…"

    # The 41st "v" and the run of "x" after it: long enough that the page's
    # random session tokens cannot contain it by chance, as "vx" could.
    refute page =~ "v" <> String.duplicate("x", 9)
  end
end
