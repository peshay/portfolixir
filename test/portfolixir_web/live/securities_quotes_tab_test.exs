defmodule PortfolixirWeb.SecuritiesQuotesTabTest do
  # The Quotes tab of a security: its stored closes as a table and, on a
  # phone, as two-line rows (board ux-design-2026-10-02/07-phone-390, rule ①).
  # The note on manual quotes and its remedy are
  # securities_quote_release_live_test.exs, the ⓘ behind the basis line
  # security_page_explanations_live_test.exs. Every name and close is
  # synthetic; the dates count back from the host's day.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3, put_quote!: 4, split!: 3]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  @panel "#detail-tab-panel-quotes"
  @phone @panel <> " ul#quote-phone-rows.phone-rows"

  defp quotes(conn, security), do: open(conn, "/securities/#{security.id}?tab=quotes")

  defp day(back), do: Date.add(Clock.today(), -back)

  # The table's rows, each cell as it reads.
  defp table(view) do
    for row <- view |> document() |> Floki.find("#quotes-table-wrapper > table tbody tr"),
        do: texts(row, "td")
  end

  # The phone rows: the two parts of each, with the texts that stand in them.
  defp phone(view) do
    for row <- view |> document() |> Floki.find(@phone <> " > li") do
      for part <- Floki.children(row, include_text: false),
          do: texts(part, ".phone-row__body > *, .phone-row__figures > *")
    end
  end

  # User story (#1012; board 07, H7.1, pick A, rule ①):
  # As the operator reading a security's quotes, also on a 390 px phone,
  # I want the closes newest first, and on the phone each as a two-line row,
  # the date over its source, the close on the right,
  # so that I can tell which closes are manual without swiping a table
  # sideways.
  #
  # Acceptance criteria:
  # - The table states date, close with the security's currency, stored close
  #   and source; the phone rows stand in its order and are named "Quotes".
  # - A phone row has two parts and nothing else: no menu, and no stored
  #   figure, which would repeat the close.
  test "the closes stand newest first, in the table and in the phone rows", %{conn: conn} do
    nordwind = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")
    put_quote!(nordwind, day(3), "106.80")
    put_quote!(nordwind, day(2), "111.85", "portfolio_performance")
    put_quote!(nordwind, day(1), "112.40", "portfolio_performance")
    dates = for back <- [1, 2, 3], do: Format.date(day(back), "de")
    [newest, middle, oldest] = dates

    view = quotes(german(conn), nordwind)

    assert texts(view, "#quotes-table-wrapper thead th") ==
             ["Datum", "Schlusskurs", "Gespeichert", "Quelle"]

    assert table(view) == [
             [newest, "112,40 EUR", "112,40", "Portfolio Performance"],
             [middle, "111,85 EUR", "111,85", "Portfolio Performance"],
             [oldest, "106,80 EUR", "106,80", "Manuell"]
           ]

    assert view |> document() |> Floki.attribute(@phone, "aria-label") == ["Kurse"]

    assert phone(view) == [
             [[newest, "Portfolio Performance"], ["112,40 EUR"]],
             [[middle, "Portfolio Performance"], ["111,85 EUR"]],
             [[oldest, "Manuell"], ["106,80 EUR"]]
           ]
  end

  # User story (ADR-0028 §2, UX-DR10/11, #590; #1012, "A nach einem Split";
  # E17 closing-act review, finding 11):
  # As the operator reading a security's quotes,
  # I want each close on the basis the chart draws, the stored value beside
  # it, and the basis named,
  # so that the table matches the chart while the auditable input stays
  # visible, and the page never claims a split nobody booked.
  #
  # Acceptance criteria (a row each):
  # - After a 10:1 split the close from before it reads a tenth; the stored
  #   value stands in the table's column and under the phone row's close.
  # - A close the split did not touch, and every close without a split, has no
  #   second figure on the phone.
  # - The basis and the stored figure read in the page's language.
  test "a close a split adjusted keeps its stored value beside it, and the basis is named",
       %{conn: conn} do
    world = base_world(name: "Split Books")

    for {row, conn, ratio, basis, table, second_figures} <- [
          {"after a split", conn, {10, 1}, "Price basis: split-adjusted.",
           [["11.00 EUR", "11.00"], ["11.00 EUR", "110.00"]], [[], ["stored 110.00"]]},
          {"after a split, in German", german(conn), {10, 1}, "Kursbasis: split-bereinigt.",
           [["11,00 EUR", "11,00"], ["11,00 EUR", "110,00"]], [[], ["gespeichert 110,00"]]},
          {"without a split", conn, nil, "Price basis: as recorded.",
           [["11.00 EUR", "11.00"], ["110.00 EUR", "110.00"]], [[], []]}
        ] do
      security = create_security!(name: "Splitted Works, #{row}", asset_class: "equity")
      buy!(world, security, quantity: "10", price: "100", date: day(40))
      put_quote!(security, day(20), "110")
      put_quote!(security, day(5), "11")
      if ratio, do: split!(security, day(10), ratio)

      view = quotes(conn, security)

      assert view |> text(@panel <> " [data-role='quotes-basis']") |> String.starts_with?(basis),
             row

      assert view |> table() |> Enum.map(&Enum.slice(&1, 1, 2)) == table, row

      assert view
             |> document()
             |> Floki.find(@phone <> " > li")
             |> Enum.map(&texts(&1, ".phone-row__figure2")) == second_figures,
             row
    end
  end
end
