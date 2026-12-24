defmodule PortfolixirWeb.SecuritiesContextMenuTest do
  # User story:
  # As a local portfolio maintainer,
  # I want a context menu on every security row (right-click or kebab on
  # desktop, kebab on mobile) so I can run the standard per-security actions
  # without jumping between toolbar, detail pane and dialog.
  #
  # Acceptance criteria exercised by this test module:
  # - Each row exposes a kebab button that opens the menu.
  # - Right-click (`phx-contextmenu`) opens the same menu.
  # - The menu offers Edit, Sync, Retire/Reactivate, Open detail, Copy ISIN,
  #   Copy ticker, Delete.
  # - Edit dispatches the form dialog directly into the confirm step with the
  #   editing security assigned.
  # - Retire toggles the `is_retired` flag.
  # - Mark as benchmark toggles the `is_benchmark` flag and says so, and a
  #   booking is then not offered the security.
  # - Copy emits a `push_event("copy-to-clipboard", %{text: ...})`.
  # - Delete on a security without transactions removes it.
  # - Delete on a security referenced by transactions surfaces a blocked
  #   confirmation modal rather than erroring out.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  defp create_security!(overrides \\ %{}) do
    base = %{
      name: "Arbolia Inc.",
      ticker_symbol: "ARBL",
      isin: "USEXMPL10014",
      currency_code: "USD",
      asset_class: "equity",
      provider: "manual"
    }

    {:ok, sec} = Catalog.create_security(Portfolixir.Actor.owner_ui(), Map.merge(base, overrides))
    sec
  end

  defp add_transaction!(security) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "Test Portfolio",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Cash",
        currency_code: "EUR"
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: "Depot"
      })

    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: ~D[2026-05-15],
        quantity: Decimal.new("1"),
        price: Decimal.new("100"),
        fees: Decimal.new("0"),
        taxes: Decimal.new("0"),
        currency_code: "EUR"
      })

    tx
  end

  # The kebab is scoped to the table: the phone row (#799) carries a second
  # kebab for the same security, hidden above 560 px by the stylesheet.
  test "clicking the kebab opens the row context menu with the expected actions",
       %{conn: conn} do
    sec = create_security!()
    {:ok, view, _html} = live(conn, "/securities")

    # A right-click on the row, wide or phone, sends the button's event.
    for row <- ~w(security-row security-phone) do
      assert has_element?(view, ~s(##{row}-#{sec.id}[phx-contextmenu="open_row_menu"])), row
    end

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    html = render(view)

    assert html =~ ~s(class="row-context-menu)
    assert html =~ ~s(phx-value-action="edit")
    assert html =~ ~s(phx-value-action="sync")
    assert html =~ ~s(phx-value-action="retire")
    assert html =~ ~s(phx-value-action="open")
    assert html =~ ~s(phx-value-action="copy_isin")
    assert html =~ ~s(phx-value-action="copy_ticker")
    assert html =~ ~s(phx-value-action="update_logo")
    assert html =~ ~s(phx-value-action="delete")
  end

  test "Edit action opens the form dialog directly at the confirm step",
       %{conn: conn} do
    sec = create_security!()
    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="edit"][phx-value-id="#{sec.id}"]))
    |> render_click()

    html = render(view)

    assert html =~ ~s(id="security-form-dialog")
    assert html =~ ~s(value="Arbolia Inc.")
    assert html =~ ~s(value="ARBL")
  end

  test "Retire action toggles is_retired", %{conn: conn} do
    sec = create_security!()
    refute Repo.get!(Security, sec.id).is_retired

    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="retire"][phx-value-id="#{sec.id}"]))
    |> render_click()

    assert Repo.get!(Security, sec.id).is_retired

    # Calling it again reactivates.
    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="retire"][phx-value-id="#{sec.id}"]))
    |> render_click()

    refute Repo.get!(Security, sec.id).is_retired
  end

  # User story (#572, ADR-0046 §1 — the human half of the flag):
  # As a local portfolio maintainer,
  # I want to mark a security as a benchmark from its row menu, and never be
  # offered it in a booking form,
  # so that an index ETF I only compare against cannot be booked by accident
  # and the flag is mine to set without the API.
  test "Mark as benchmark toggles is_benchmark and takes it off the booking form",
       %{conn: conn} do
    Portfolixir.WorldFixtures.base_world(name: "Solo")
    index = create_security!(%{name: "Index Proxy ETF", ticker_symbol: "IDXP", isin: nil})
    create_security!(%{name: "Bookable Co", ticker_symbol: "BOOK", isin: nil})
    {:ok, view, _html} = live(conn, "/securities")

    toggle = fn label ->
      view
      |> element(
        ~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{index.id}"])
      )
      |> render_click()

      view |> element("#row-menu-#{index.id} button[role='menuitem']", label) |> render_click()
    end

    toggle.("Mark as benchmark")
    assert Repo.get!(Security, index.id).is_benchmark
    assert has_element?(view, "#securities-action-result", "Marked Index Proxy ETF as benchmark")

    {:ok, booking, _html} = live(conn, "/transactions")
    booking |> element("#open-booking") |> render_click()
    offered = "#transaction-form select[name='transaction[security_id]'] option"
    assert has_element?(booking, offered, "Bookable Co")
    refute has_element?(booking, offered, "Index Proxy ETF")

    toggle.("Unmark benchmark")
    refute Repo.get!(Security, index.id).is_benchmark

    assert has_element?(
             view,
             "#securities-action-result",
             "Index Proxy ETF is no longer a benchmark"
           )
  end

  test "Copy ISIN emits a copy-to-clipboard event with the ISIN", %{conn: conn} do
    sec = create_security!(%{isin: "USEXMPL10014"})
    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="copy_isin"][phx-value-id="#{sec.id}"]))
    |> render_click()

    assert_push_event(view, "copy-to-clipboard", %{text: "USEXMPL10014"})
  end

  test "Copy ticker emits a copy-to-clipboard event with the ticker", %{conn: conn} do
    sec = create_security!(%{ticker_symbol: "ARBL"})
    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="copy_ticker"][phx-value-id="#{sec.id}"]))
    |> render_click()

    assert_push_event(view, "copy-to-clipboard", %{text: "ARBL"})
  end

  test "Delete without transactions removes the security", %{conn: conn} do
    sec = create_security!()
    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="delete"][phx-value-id="#{sec.id}"]))
    |> render_click()

    assert is_nil(Repo.get(Security, sec.id))

    # The page's delete is journaled as the operator's, not as an agent's.
    assert [%{actor_type: :owner_ui}] =
             Journal.list_entries(
               resource_type: "security",
               operation: :delete,
               resource_id: to_string(sec.id)
             )
  end

  test "Delete with transactions surfaces the blocked dialog instead of erroring",
       %{conn: conn} do
    sec = create_security!()
    _tx = add_transaction!(sec)

    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    view
    |> element(~s(button[phx-value-action="delete"][phx-value-id="#{sec.id}"]))
    |> render_click()

    html = render(view)

    # The security must still exist
    assert Repo.get(Security, sec.id)

    # A blocked dialog explains why and offers retire as an alternative
    # (since #918, pick H8.2 = A: by naming what still references it).
    assert has_element?(view, "#delete-blocked-dialog.confirm-delete-blocked")
    assert html =~ "still has 1 booking"

    assert html =~ ~s(phx-value-action="retire")
  end

  test "Close menu event clears the open menu state", %{conn: conn} do
    sec = create_security!()
    {:ok, view, _html} = live(conn, "/securities")

    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{sec.id}"]))
    |> render_click()

    assert has_element?(view, ".row-context-menu")

    render_hook(view, "close_row_menu", %{})

    refute has_element?(view, ".row-context-menu")
  end
end
