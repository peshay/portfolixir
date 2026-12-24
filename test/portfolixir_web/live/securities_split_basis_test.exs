defmodule PortfolixirWeb.SecuritiesSplitBasisTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 1, buy!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quote, as: SecurityQuote
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Repo

  defp insert_quote!(security, date, close, source) do
    {:ok, _} =
      %SecurityQuote{}
      |> SecurityQuote.changeset(%{
        security_id: security.id,
        date: date,
        close: Decimal.new(close),
        source: source
      })
      |> Repo.insert()
  end

  defp world_with_split do
    world = base_world(name: "Web World", cash_name: "Web Cash", depot_name: "Web Depot")
    security = create_security!(name: "Web Co", ticker: "WEB", asset_class: "equity")
    today = Date.utc_today()
    buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -40))

    insert_quote!(security, Date.add(today, -20), "110", "manual")
    insert_quote!(security, Date.add(today, -5), "11", "manual")

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: Date.add(today, -10),
        ratio_numerator: 10,
        ratio_denominator: 1
      })

    {world, security}
  end

  # User story (ADR-0028 §2, UX-DR10/11, issue #590):
  # As a user of the chart-as-table (Quotes tab),
  # I want each row to show the displayed (adjusted) close with the stored
  # value still reachable and the basis stated,
  # so that the table matches the chart while the auditable input stays
  # visible.
  test "the quotes tab states the basis and keeps stored values reachable", %{conn: conn} do
    {_world, security} = world_with_split()

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=quotes")

    assert has_element?(view, "#detail-tab-panel-quotes [data-role='quotes-basis']")
    html = view |> element("#detail-tab-panel-quotes") |> render()
    assert html =~ "split-adjusted"

    # Displayed close 11.00 (adjusted) with the stored 110.00 still shown.
    assert html =~ "11.00"
    assert html =~ "110.00"
  end
end
