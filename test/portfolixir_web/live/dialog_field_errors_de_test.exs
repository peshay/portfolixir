defmodule PortfolixirWeb.DialogFieldErrorsDeTest do
  # What the accounts page's dialogs say on a German page about a name that
  # is refused (#921, pick H8.3, board 08-dialogs-copy): in German, in the
  # rename dialog's words, which address no one. The security dialog's field
  # errors are securities/security_form_dialog_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios

  defp field_error(view, field),
    do: text(view, "#account-dialog-form input[name$='[#{field}]'] ~ .field-error")

  defp choose(view, mode) do
    view
    |> element("#account-form-dialog button[phx-value-mode='#{mode}']")
    |> render_click()
  end

  defp submit_account(view, fields) do
    view
    |> form("#account-dialog-form", %{
      "account" => Map.merge(%{"currency_code" => "EUR", "new_tag" => ""}, fields)
    })
    |> render_submit()
  end

  # User story (#921; pick H8.3, board 08-dialogs-copy):
  # As the operator creating a depot on a German page,
  # I want a refused name to say why in German, in the words the rename
  # dialog already uses,
  # so that I do not read English and an internal "#4" under the field.
  #
  # Acceptance criteria:
  # - A depot name another depot carries reads "„Depot 1“ heißt bereits ein
  #   anderes Depot. Einen anderen Namen wählen oder jenes Depot
  #   zusammenführen oder umbenennen." — impersonal, no "Sie", no id.
  # - A depot name another depot carries as a former name reads the rename
  #   dialog's former-name sentence, naming that depot.
  # - A cash account name another cash account carries reads the cash
  #   account's sentence; a blank one reads "darf nicht leer sein".
  # - The cash account's currency is chosen from the known codes, EUR first
  #   chosen; there is no field to type one into (#491 item 6).
  test "the account create dialog's field errors read in German", %{conn: conn} do
    world = base_world(name: "Hauptportfolio", depot_name: "Depot 1", cash_name: "Giro")
    assert Portfolios.default_portfolio(Actor.owner_ui()).id == world.portfolio.id

    {:ok, sued} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Depot 2",
        cash_account_id: world.cash.id
      })

    {:ok, _} = Portfolios.update_securities_account(Actor.owner_ui(), sued, %{name: "Depot Süd"})

    view = open(german(conn), "/portfolios")
    view |> element("#add-account-button") |> render_click()
    choose(view, "depot")

    submit_account(view, %{
      "depot_name" => "Depot 1",
      "cash_account_id" => "",
      "cash_name" => "Neu"
    })

    assert field_error(view, "depot_name") ==
             "„Depot 1“ heißt bereits ein anderes Depot. Einen anderen Namen wählen oder jenes Depot zusammenführen oder umbenennen."

    submit_account(view, %{
      "depot_name" => "Depot 2",
      "cash_account_id" => "",
      "cash_name" => "Neu"
    })

    assert field_error(view, "depot_name") ==
             "„Depot 2“ ist ein früherer Name von „Depot Süd“ — ein Import unter diesem Namen bucht dorthin. Einen anderen Namen wählen oder ihn bei „Depot Süd“ entfernen."

    view |> element("#account-dialog-form button.button-ghost") |> render_click()
    choose(view, "cash")

    page = document(view)
    codes = "#account-dialog-form select[name='account[currency_code]'] option"
    assert Enum.all?(~w(EUR USD), &(&1 in Floki.attribute(page, codes, "value")))
    assert Floki.attribute(page, codes <> "[selected]", "value") == ["EUR"]
    assert Floki.find(page, "#account-dialog-form input[name='account[currency_code]']") == []

    submit_account(view, %{"cash_name" => "Giro"})

    assert field_error(view, "cash_name") ==
             "„Giro“ heißt bereits ein anderes Verrechnungskonto. Einen anderen Namen wählen oder jenes Konto zusammenführen oder umbenennen."

    submit_account(view, %{"cash_name" => ""})
    assert field_error(view, "cash_name") == "darf nicht leer sein"

    assert length(Portfolios.list_securities_accounts()) == 2
  end

  # User story (#921; pick H8.3, the finding inside the scope):
  # As the operator renaming a depot on a German page,
  # I want the refusal of a taken name to state the fact and the way out
  # without addressing me,
  # so that the dialog keeps the impersonal voice EXPERIENCE.md binds.
  #
  # Acceptance criteria:
  # - The rename dialog's taken-name sentence reads "… Einen anderen Namen
  #   wählen oder jenes Depot zusammenführen oder umbenennen." — no "Sie".
  # - No msgstr of the German catalog addresses the reader as "Sie".
  test "the rename dialog's taken-name refusal is impersonal", %{conn: conn} do
    world = base_world(name: "Umbenennen", depot_name: "Depot 1", cash_name: "Giro")

    {:ok, _second} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "Depot 2",
        cash_account_id: world.cash.id
      })

    view = open(german(conn), "/portfolios")

    view |> element("#account-kebab-#{world.depot.id}") |> render_click()

    view
    |> element("#account-row-menu-#{world.depot.id} [data-role='menu-rename']")
    |> render_click()

    view |> form("#rename-form", rename: %{name: "Depot 2"}) |> render_submit()

    assert text(view, "#rename-error") ==
             "„Depot 2“ heißt bereits ein anderes Depot. Einen anderen Namen wählen oder jenes Depot zusammenführen oder umbenennen."

    po = File.read!("priv/gettext/de/LC_MESSAGES/default.po")
    refute po =~ ~r/msgstr.*\b(Wählen|führen|benennen|geben|prüfen) Sie\b/
  end
end
