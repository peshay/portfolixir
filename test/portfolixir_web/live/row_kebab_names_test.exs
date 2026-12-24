defmodule PortfolixirWeb.RowKebabNamesTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios.Snapshots

  # User story (#870; WCAG 2.4.6 and 4.1.2):
  # As an operator using a screen reader, tabbing a list or listing the
  # page's buttons,
  # I want each row's actions button to say which row it acts on,
  # so that I do not hear "Open actions menu" dozens of times and guess.
  #
  # Acceptance criteria:
  # - The button is named "Actions for <the row>", on the table's row and on
  #   the phone row alike: a security, a depot, a view, a bucket, a snapshot
  #   and a tree by its name; a booking by its kind, its subject and its
  #   date; a statement by its institution and date, an allowance order by
  #   its institution.
  # - On a German page the name and its parts are German.
  # - No page shows the old name.
  test "every row's actions button is named after its row", %{conn: conn} do
    world = base_world(cash_name: "Girokonto", depot_name: "Depot 1")
    security = create_security!(name: "Nordic Timber Holdings AB", ticker: "NTH")
    buy = buy!(world, security, quantity: "10", price: "124", date: ~D[2026-09-01])
    deposit = deposit!(world, "5000", ~D[2026-08-15])
    bucket = bucket!("Spielgeld")
    view = view!("Spekulativ", [])
    tree = tree!("Strategie")
    statement = statement!("Owner", "Example Bank", ~D[2025-12-31], %{taxable_income: "12000"})
    order = allowance_order!("Owner", "Second Bank", 2025, "1000")

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Vor dem Umbau", as_of: ~D[2026-09-02]})

    for {conn, path, names} <- [
          {conn, "/securities",
           [
             {"#row-kebab-#{security.id}", "Actions for Nordic Timber Holdings AB"},
             {"#phone-kebab-#{security.id}", "Actions for Nordic Timber Holdings AB"}
           ]},
          {conn, "/transactions",
           [
             {"#tx-kebab-#{buy.id}", "Actions for Buy, Nordic Timber Holdings AB, 2026-09-01"},
             {"#tx-phone-kebab-#{buy.id}",
              "Actions for Buy, Nordic Timber Holdings AB, 2026-09-01"},
             {"#tx-kebab-#{deposit.id}", "Actions for Deposit, Girokonto, 2026-08-15"}
           ]},
          {conn, "/portfolios", [{"#account-kebab-#{world.depot.id}", "Actions for Depot 1"}]},
          {conn, "/buckets",
           [
             {"#view-kebab-#{view.id}", "Actions for #{view.name}"},
             {"#bucket-kebab-#{bucket.id}", "Actions for #{bucket.name}"}
           ]},
          {conn, "/snapshots", [{"#snapshot-kebab-#{snapshot.id}", "Actions for Vor dem Umbau"}]},
          {conn, "/tax?holder=Owner&year=2025",
           [
             {"#tax-row-kebab-statement-#{statement.id}", "Actions for Example Bank, 2025-12-31"},
             {"#tax-row-kebab-order-#{order.id}", "Actions for Second Bank"}
           ]},
          {conn, "/classifications", [{"#tree-kebab-#{tree.id}", "Actions for Strategie"}]},
          {german(conn), "/securities",
           [{"#row-kebab-#{security.id}", "Aktionen für Nordic Timber Holdings AB"}]},
          {german(conn), "/transactions",
           [
             {"#tx-kebab-#{buy.id}", "Aktionen für Kauf, Nordic Timber Holdings AB, 01.09.2026"}
           ]}
        ] do
      {:ok, page, _html} = live(conn, path)
      refute render(page) =~ "Open actions menu", path
      page = document(page)

      for {button, name} <- names,
          do: assert(attribute(page, button, "aria-label") == name, "#{path} #{button}")
    end
  end
end
