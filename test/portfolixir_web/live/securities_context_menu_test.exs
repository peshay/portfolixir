defmodule PortfolixirWeb.SecuritiesContextMenuTest do
  # The menu of a row in the securities list: how it opens and closes, and
  # what its actions do. What an action answers on a security that is gone is
  # securities_vanished_row_test.exs, a refused delete
  # securities_delete_refusal_test.exs, the logo's two entries
  # securities_logo_render_test.exs and securities_logo_upload_test.exs.
  # Every security is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1, put_quote!: 3]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 1, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.SecuritiesPage,
    only: [open_row_menu: 2, pick_row_action: 3, result_note: 1, row_action: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Predictions

  # User story:
  # As a local portfolio maintainer,
  # I want a context menu on every row of the securities list, by its kebab
  # or a right-click, wide and on a phone,
  # so that I run an action on a security without a detour over the toolbar,
  # the detail pane or a dialog.
  #
  # Acceptance criteria:
  # - The row, wide or phone, sends the kebab's event on a right-click.
  # - The menu lists every action, in order, each for that security; one to
  #   copy what the security does not have is disabled.
  # - It closes without an action, and with one: Edit opens the dialog on
  #   that security.
  test "a row's menu offers every action for that security and closes", %{conn: conn} do
    security =
      create_security!(name: "Tarnowbrook AG", ticker: "TRNB", isin: "XS0000900067")

    bare = create_security!(name: "Amblewick", ticker: nil)
    view = open(conn, "/securities")

    # The kebab is read in the table: the phone row (#799) carries a second
    # one for the same security.
    for row <- ~w(security-row security-phone) do
      assert has_element?(view, ~s(##{row}-#{security.id}[phx-contextmenu="open_row_menu"])), row
    end

    open_row_menu(view, security)
    menu = "#row-menu-#{security.id}"

    items = view |> document() |> Floki.find("#{menu} button[role='menuitem']")

    assert for(item <- items, do: {text(item), Floki.attribute(item, "phx-value-action")}) == [
             {"Edit", ["edit"]},
             {"Sync prices", ["sync"]},
             {"Open detail", ["open"]},
             {"Copy ISIN", ["copy_isin"]},
             {"Copy ticker", ["copy_ticker"]},
             {"Update logo", ["update_logo"]},
             {"Manage logo…", ["manage_logo"]},
             {"Retire", ["retire"]},
             {"Mark as benchmark", ["benchmark"]},
             {"Merge into…", ["merge"]},
             {"Delete", ["delete"]}
           ]

    assert items |> Floki.attribute("phx-value-id") |> Enum.uniq() == ["#{security.id}"]
    assert Floki.attribute(items, "disabled") == []

    # Escape and a click beside the menu send this event.
    assert {attribute(view, menu, "phx-window-keydown"), attribute(view, menu, "phx-key")} ==
             {"close_row_menu", "Escape"}

    assert attribute(view, menu, "phx-click-away") == "close_row_menu"
    render_hook(view, "close_row_menu", %{})
    refute has_element?(view, ".row-context-menu")

    open_row_menu(view, bare)

    for action <- ~w(copy_isin copy_ticker) do
      assert has_element?(
               view,
               "#row-menu-#{bare.id} button[phx-value-action='#{action}'][disabled]"
             ),
             action
    end

    open_row_menu(view, security)
    pick_row_action(view, security, "edit")
    refute has_element?(view, ".row-context-menu")

    assert attribute(view, "#security-dialog-form input[name$='[name]']", "value") ==
             security.name
  end

  # User story (the row menu; ADR-0046 §1, #572 for the benchmark flag):
  # As a local portfolio maintainer,
  # I want to retire a security or mark it as a benchmark from its row, and
  # to take either back there,
  # so that I set both flags without the API and see which way the next click
  # goes.
  #
  # Acceptance criteria:
  # - Each entry's label says what the click does; the flag is stored, the
  #   note names the security, and the other flag stays as it was.
  test "an entry that sets a flag takes it back, and its label says which", %{conn: conn} do
    security = create_security!(name: "Tarnowbrook AG", ticker: "TRNB")
    view = open(conn, "/securities")

    for {action, label, flags, note} <- [
          {"retire", "Retire", {true, false}, "Retired Tarnowbrook AG"},
          {"retire", "Reactivate", {false, false}, "Reactivated Tarnowbrook AG"},
          {"benchmark", "Mark as benchmark", {false, true}, "Marked Tarnowbrook AG as benchmark"},
          {"benchmark", "Unmark benchmark", {false, false},
           "Tarnowbrook AG is no longer a benchmark"}
        ] do
      open_row_menu(view, security)

      assert text(view, "#row-menu-#{security.id} button[phx-value-action='#{action}']") == label
      pick_row_action(view, security, action)

      stored = Catalog.get_security(security.id)
      assert {stored.is_retired, stored.is_benchmark} == flags, label
      assert result_note(view) == note, label
    end
  end

  # User story (#572, ADR-0046 §1 — the human half of the flag):
  # As a local portfolio maintainer,
  # I want a security I marked as a benchmark never offered in a booking,
  # so that an index ETF I only compare against cannot be booked by accident.
  test "a benchmark is not offered in the booking form", %{conn: conn} do
    base_world()
    benchmark!("Synthetic Industrial Index")
    create_security!(name: "Bookable Co", ticker: "BOOK")

    view = open(conn, "/transactions")
    view |> element("#open-booking") |> render_click()

    offered = "#transaction-form select[name='transaction[security_id]'] option"
    assert has_element?(view, offered, "Bookable Co")
    refute has_element?(view, offered, "Synthetic Industrial Index")
  end

  # Since Sprint 29 B1 (#1416) a benchmark security needs a stored quote.
  defp benchmark!(name) do
    security = create_security!(name: name, ticker: nil)
    put_quote!(security, ~D[2020-01-02], "100")
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), security, %{is_benchmark: true})
    security
  end

  defp predict!(security, benchmark) do
    {:ok, _} =
      Predictions.create_prediction(Actor.api_token_rw("research-agent"), %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.70",
        "benchmark" => "security:#{benchmark.id}",
        "resolves_on" => Date.to_iso8601(Date.add(Clock.today(), 30)),
        "model" => "model-alpha-3"
      })
  end

  # User story (V1, #1365 line 2; board 02 part 3 ②, judgment call 8):
  # As the operator removing a security's benchmark flag,
  # I want the note to say how many recorded predictions keep measuring
  # against it,
  # so that I do not believe the flag rewrites recorded calls.
  #
  # Acceptance criteria:
  # - With predictions measuring against it the note counts them, in English
  #   and in German; since Sprint 29 B1 (#1416, ADR-0046's amendment of
  #   2026-11-07) the flag gates no new prediction, so it says no more.
  # - Without one the note is the shipped sentence alone.
  test "unflagging a benchmark counts the predictions that keep measuring against it",
       %{conn: conn} do
    security = create_security!(name: "Synthetic Gearworks AG", ticker: nil)

    for {conn, name, predictions, sentence} <- [
          {conn, "Synthetic Index A", 2,
           "Synthetic Index A is no longer a benchmark. 2 recorded predictions keep measuring against it."},
          {conn, "Synthetic Index B", 0, "Synthetic Index B is no longer a benchmark"},
          {german(conn), "Synthetic Index C", 1,
           "Synthetic Index C ist keine Benchmark mehr. 1 festgehaltene Prognose misst weiter an ihr."}
        ] do
      index = benchmark!(name)
      for _ <- 1..predictions//1, do: predict!(security, index)

      view = open(conn, "/securities")
      row_action(view, index, "benchmark")

      assert result_note(view) == sentence
      refute Catalog.get_security(index.id).is_benchmark
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a security's ISIN or ticker in the clipboard with one click,
  # so that I look it up elsewhere without retyping it.
  test "Copy ISIN and Copy ticker send the text and say so", %{conn: conn} do
    security =
      create_security!(name: "Tarnowbrook AG", ticker: "TRNB", isin: "XS0000900067")

    view = open(conn, "/securities")

    for {action, copied, note} <- [
          {"copy_isin", "XS0000900067", "ISIN copied"},
          {"copy_ticker", "TRNB", "Ticker copied"}
        ] do
      row_action(view, security, action)
      assert_push_event(view, "copy-to-clipboard", %{text: ^copied})
      assert result_note(view) == note
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to delete a security nothing refers to from its row,
  # so that a mistaken entry goes, and the journal says that it was me.
  test "Delete removes a security nothing refers to, as the operator's act", %{conn: conn} do
    security = create_security!(name: "Tarnowbrook AG", ticker: "TRNB")
    view = open(conn, "/securities")

    row_action(view, security, "delete")

    refute has_element?(view, "#security-row-#{security.id}")
    assert result_note(view) == "Deleted Tarnowbrook AG"
    assert Catalog.get_security(security.id) == nil

    assert [%{actor_type: :owner_ui}] =
             Journal.list_entries(
               resource_type: "security",
               operation: :delete,
               resource_id: to_string(security.id)
             )
  end
end
