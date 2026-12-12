defmodule PortfolixirWeb.SecuritiesTransactionsGrossTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.Repo
  alias Portfolixir.WorldFixtures

  defp book!(world, security, type, cash, tax, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: type,
        date: date,
        gross_amount: cash,
        fees: "0",
        taxes: tax,
        currency_code: "EUR"
      })

    tx
  end

  defp gross_cell(view, tx) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(
      ~s(#detail-tab-panel-transactions tr[data-tx-id="#{tx.id}"] td[data-role="gross"])
    )
    |> Floki.text()
    |> String.trim()
  end

  # User story (#1331; Sprint 22 plan D-6, board 02 ②):
  # As a local portfolio maintainer,
  # I want a dividend's Brutto on the security's Transaktionen tab to be the
  # gross Income reads — the cash credited plus the tax withheld —
  # so that one booking has one gross figure on every screen.
  #
  # Acceptance criteria:
  # - A dividend of 7.50 cash with 1.98 tax withheld reads Brutto 9.48.
  # - An interest booking on the security (a bond's coupon) reads the same
  #   way: 10.00 cash with 2.50 tax reads 12.50 (#1309's rule).
  # - The figure is Income's own: its per-transaction gross for the booking.
  test "a dividend's and a coupon's Brutto are the cash plus the withheld tax",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Gross World")
    security = WorldFixtures.create_security!(name: "Wrenfield Example AG", ticker: "WRG")

    dividend = book!(world, security, "dividend", "7.50", "1.98", ~D[2026-03-12])
    coupon = book!(world, security, "interest", "10.00", "2.50", ~D[2026-04-01])

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=transactions")

    assert gross_cell(view, dividend) == "9.48"
    assert gross_cell(view, coupon) == "12.50"

    assert Decimal.equal?(Income.gross_of(dividend), Decimal.new("9.48"))
    assert Decimal.equal?(Income.gross_of(coupon), Decimal.new("12.50"))
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want a trade's Brutto on the security's Transaktionen tab held against
  # the booking the agent reads,
  # so that the figure the tab computes and the stored booking cannot drift
  # apart unnoticed.
  #
  # Acceptance criteria (the registry row `securities_live.ex tx_gross/1` in
  # page_figures_have_a_twin_test.exs):
  # - Period: none; one booking's own fields.
  # - A buy written as the importer writes it (its gross_amount the cash
  #   moved, fees included) and a buy written as the API writes it (no
  #   gross_amount) each read Brutto = quantity × price of
  #   GET /api/v1/transactions/:id, to the printed cent.
  # - The imported buy's stored gross_amount is not that figure: the tab's
  #   Brutto leaves the fees out. The security merge preview prints that
  #   stored amount for the same booking (its own pin in
  #   securities_merge_live_test.exs, "an equal booking's amount is the
  #   stored booking's").
  test "a trade's Brutto is the booking's quantity × price", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Gross Pin World")
    security = WorldFixtures.create_security!(name: "Brackenridge Example SE", ticker: "BRX")

    imported =
      import!(%{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-02-03],
        quantity: "10",
        price: "150.37",
        fees: "2.50",
        gross_amount: "1506.20",
        currency_code: "EUR"
      })

    {:ok, api_buy} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        cash_account_id: world.cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-02-10],
        quantity: "3.5",
        price: "99.99",
        fees: "1.00",
        taxes: "0",
        currency_code: "EUR"
      })

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=transactions")

    for tx <- [imported, api_buy] do
      booking =
        conn
        |> put_req_header("accept", "application/json")
        |> put_req_header("authorization", "Bearer test-api-token")
        |> get("/api/v1/transactions/#{tx.id}")
        |> json_response(200)
        |> Map.fetch!("data")

      twin = Decimal.mult(Decimal.new(booking["quantity"]), Decimal.new(booking["price"]))
      page = view |> gross_cell(tx) |> String.replace(",", "") |> Decimal.new()

      assert Decimal.equal?(page, Decimal.round(twin, 2)), "#{tx.id}: page #{page}, API #{twin}"
    end

    assert gross_cell(view, imported) == "1,503.70"
    assert gross_cell(view, api_buy) == "349.97"
    assert Decimal.equal?(Repo.reload!(imported).gross_amount, Decimal.new("1506.20"))
  end

  # Written the way the Portfolio Performance importer writes a trade.
  defp import!(attrs) do
    {:ok, %{transaction: tx}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, Transaction.import_changeset(%Transaction{}, attrs))
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()

    tx
  end
end
