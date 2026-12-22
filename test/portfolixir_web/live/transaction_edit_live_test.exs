defmodule PortfolixirWeb.TransactionEditLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, create_security!: 1, deposit!: 3]

  alias Portfolixir.Imports
  alias Portfolixir.Ledger

  # User story (#809; review C6 variant C; AGENTS.md → "API And MCP Coverage",
  # the two-way rule):
  # As a local portfolio maintainer who mis-booked a transaction,
  # I want to correct it from the history,
  # so that a correction does not require the API or the agent — the update
  # capability has existed since before the coverage rule and had no human
  # view.
  #
  # Acceptance criteria:
  # - Every history row's menu carries "Edit"; it opens the #803 booking
  #   drawer pre-filled with that booking.
  # - Saving carries `Ledger.update_transaction/3`: the row changes in place
  #   (no second row) and the derived holdings follow.
  # - A refused edit keeps the drawer open with the entered values and the
  #   field errors, exactly as creation does.
  # - No new API or MCP surface: this is the view for a capability that
  #   already exists.

  setup do
    world = base_world(name: "Edit World", cash_name: "EW Cash", depot_name: "EW Depot")
    security = create_security!(name: "Edit Co", ticker: "EDT")
    deposit!(world, "10000", ~D[2026-01-01])
    tx = buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-05])

    %{world: world, security: security, transaction: tx}
  end

  defp held_quantity(world, security) do
    world.portfolio.id
    |> Ledger.holdings_for_portfolio()
    |> Enum.find(&(&1.security_id == security.id))
    |> case do
      nil -> nil
      holding -> holding.quantity
    end
  end

  defp balance(cash), do: Map.fetch!(Ledger.cash_balances(), cash.id)

  # The drawer's Edit on `tx`, saved with `changed` over its prefilled fields.
  defp save_edit(conn, tx, changed) do
    {:ok, view, _html} = live(conn, "/transactions")
    view |> element("#tx-kebab-#{tx.id}") |> render_click()
    view |> element("#tx-edit-#{tx.id}") |> render_click()
    view |> form("#transaction-form", %{"transaction" => changed}) |> render_submit()
    view
  end

  test "the row menu opens the booking drawer pre-filled and the save updates in place",
       %{conn: conn, world: world, security: security, transaction: tx} do
    {:ok, view, _html} = live(conn, "/transactions")

    refute has_element?(view, "#booking-drawer")

    view |> element("#tx-kebab-#{tx.id}") |> render_click()
    assert has_element?(view, "#tx-row-menu-#{tx.id}")

    view |> element("#tx-edit-#{tx.id}") |> render_click()

    assert has_element?(view, "dialog#booking-drawer")
    drawer = view |> element("#booking-drawer") |> render()
    assert drawer =~ "Edit transaction"
    assert drawer =~ ~s(value="10")
    assert drawer =~ ~s(value="2026-01-05")

    view
    |> form("#transaction-form", %{
      "transaction" => %{
        "type" => "buy",
        "date" => "2026-01-05",
        "securities_account_id" => to_string(world.depot.id),
        "security_id" => to_string(security.id),
        "quantity" => "12",
        "price" => "100"
      }
    })
    |> render_submit()

    refute has_element?(view, "#booking-drawer")
    assert Ledger.count_transactions() == 2
    assert Decimal.equal?(Ledger.get_transaction(tx.id).quantity, Decimal.new("12"))
    assert Decimal.equal?(held_quantity(world, security), Decimal.new("12"))
  end

  test "a refused edit keeps the drawer open with the values and the errors",
       %{conn: conn, world: world, security: security, transaction: tx} do
    {:ok, view, _html} = live(conn, "/transactions")

    view |> element("#tx-kebab-#{tx.id}") |> render_click()
    view |> element("#tx-edit-#{tx.id}") |> render_click()

    view
    |> form("#transaction-form", %{
      "transaction" => %{
        "type" => "buy",
        "date" => "2026-01-05",
        "securities_account_id" => to_string(world.depot.id),
        "security_id" => to_string(security.id),
        "quantity" => "-1",
        "price" => "100"
      }
    })
    |> render_submit()

    assert has_element?(view, "#booking-drawer")
    assert Decimal.equal?(Ledger.get_transaction(tx.id).quantity, Decimal.new("10"))
  end

  test "closing the drawer returns it to recording a new transaction",
       %{conn: conn, transaction: tx} do
    {:ok, view, _html} = live(conn, "/transactions")

    view |> element("#tx-kebab-#{tx.id}") |> render_click()
    view |> element("#tx-edit-#{tx.id}") |> render_click()
    assert view |> element("#booking-drawer") |> render() =~ "Edit transaction"

    view |> element("#booking-cancel") |> render_click()
    refute has_element?(view, "#booking-drawer")

    view |> element("#open-booking") |> render_click()
    drawer = view |> element("#booking-drawer") |> render()
    assert drawer =~ "Record transaction"
    refute drawer =~ ~s(value="2026-01-05")
  end

  # User story (docs/handbook/transactions.md, "Recording a booking" and
  # "Correcting a booking"):
  # As a local portfolio maintainer who booked a trade to the wrong depot,
  # I want its correction to move the cash with the depot, as a new booking
  # takes the chosen depot's cash account,
  # so that both cash balances are right without a field the drawer does not
  # show.
  #
  # Acceptance criteria:
  # - A buy of 10 at 100 moved to another depot of the portfolio books to
  #   that depot's cash account: the first account has its 1,000 back, the
  #   second pays them.
  # - A depot of another portfolio is no different: the booking, its
  #   portfolio and its cash move there.
  # - An edit that leaves the depot as stored leaves the cash account as
  #   stored: a row imported with another account than its depot's keeps it
  #   when only its note changes.
  test "a buy moved to another depot books to that depot's cash account",
       %{conn: conn, world: world, transaction: tx} do
    other = add_depot(world.portfolio, cash_name: "EW Cash 2", depot_name: "EW Depot 2")
    deposit!(%{world | cash: other.cash}, "5000", ~D[2026-01-01])

    view = save_edit(conn, tx, %{"securities_account_id" => to_string(other.depot.id)})

    refute has_element?(view, "#booking-drawer")
    stored = Ledger.get_transaction(tx.id)
    assert stored.securities_account_id == other.depot.id
    assert stored.cash_account_id == other.cash.id
    assert Decimal.equal?(balance(world.cash), Decimal.new("10000"))
    assert Decimal.equal?(balance(other.cash), Decimal.new("4000"))
  end

  test "a buy moved to a depot of another portfolio takes its portfolio and its cash account",
       %{conn: conn, world: world, transaction: tx} do
    other = base_world(name: "Edit World 2", cash_name: "EW Cash B", depot_name: "EW Depot B")
    deposit!(other, "5000", ~D[2026-01-01])

    view = save_edit(conn, tx, %{"securities_account_id" => to_string(other.depot.id)})

    refute has_element?(view, "#booking-drawer")
    stored = Ledger.get_transaction(tx.id)
    assert stored.portfolio_id == other.portfolio.id
    assert stored.securities_account_id == other.depot.id
    assert stored.cash_account_id == other.cash.id
    assert Decimal.equal?(balance(world.cash), Decimal.new("10000"))
    assert Decimal.equal?(balance(other.cash), Decimal.new("4000"))
  end

  test "a note on an imported row paired with another account leaves the account as stored",
       %{conn: conn, world: world} do
    other = add_depot(world.portfolio, cash_name: "EW Cash 2", depot_name: "EW Depot 2")

    # The file pays the buy on the first depot from the second one's account.
    body =
      Jason.encode!(%{
        "version" => 1,
        "transactions" => [
          %{
            "type" => "PURCHASE",
            "account" => "EW Cash 2",
            "portfolio" => "EW Depot",
            "date" => "2026-01-16",
            "currency" => "EUR",
            "amount" => 100.0,
            "shares" => 4,
            "security" => %{"name" => "Arbolia Inc.", "currency" => "EUR"}
          }
        ]
      })

    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.json")
    assert {:ok, _result} = Imports.apply(preview, %{portfolio_id: world.portfolio.id})

    assert [imported] = Enum.filter(Ledger.list_transactions(), &is_binary(&1.import_hash))
    assert imported.securities_account_id == world.depot.id
    assert imported.cash_account_id == other.cash.id

    view = save_edit(conn, imported, %{"notes" => "paid from the second account"})

    refute has_element?(view, "#booking-drawer")
    stored = Ledger.get_transaction(imported.id)
    assert stored.notes == "paid from the second account"
    assert stored.securities_account_id == world.depot.id
    assert stored.cash_account_id == other.cash.id
    assert Decimal.equal?(balance(other.cash), Decimal.new("-100"))
  end
end
