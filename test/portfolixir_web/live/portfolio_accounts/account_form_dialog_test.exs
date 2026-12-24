defmodule PortfolixirWeb.PortfolioAccounts.AccountFormDialogTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      bucket!: 2,
      cash!: 2,
      depot!: 3,
      portfolio!: 1,
      unique: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want one polished dialog that creates a depot together with its cash
  # account (with optional initial bucket tags) without any portfolio decision,
  # so that account creation is one coherent flow while the compatibility
  # record is resolved internally.
  #
  # Acceptance criteria:
  # - The page itself holds no create form; the dialog's asks for names, the
  #   link, the currency from a list and buckets, never for a portfolio, with
  #   a depot, with one linked to an account and for a cash account alone.
  # - The dialog creates the cash account and the depot linked to it in one
  #   flow, bound to the internal default portfolio.
  # - Checked buckets and an inline new tag become the initial membership of
  #   both created records.
  test "creates a depot with its cash account and initial tags", %{conn: conn} do
    tag = bucket!("Household")
    typed = unique("Kids")

    {:ok, view, _html} = live(conn, "/portfolios")
    refute has_element?(view, "#portfolios-workspace form")

    open_form(view, "depot")

    assert fields(view) == [
             {"input", "account[depot_name]"},
             {"select", "account[cash_account_id]"},
             {"input", "account[cash_name]"},
             {"select", "account[currency_code]"},
             {"input", "account[bucket_ids][]"},
             {"input", "account[new_tag]"}
           ]

    submit(view, %{
      "depot_name" => "Depot Neu",
      "cash_name" => "Verrechnungskonto",
      "currency_code" => "USD",
      "bucket_ids" => ["#{tag.id}"],
      "new_tag" => typed
    })

    assert text(view, "#accounts-result") =~ "Depot and cash account created"
    refute has_element?(view, "#account-form-dialog")

    assert [%{name: "Verrechnungskonto", currency_code: "USD"} = cash] =
             Portfolios.list_cash_accounts()

    assert [%{name: "Depot Neu"} = depot] = Portfolios.list_securities_accounts()
    assert depot.cash_account_id == cash.id

    assert [portfolio] = Portfolios.list_portfolios()

    assert {portfolio.name, cash.portfolio_id, depot.portfolio_id} ==
             {"Default", portfolio.id, portfolio.id}

    assert [kids] = Enum.filter(Buckets.list_buckets(), &(&1.name == typed))
    assert kids.dimension == "tag"
    both = Enum.sort([tag.id, kids.id])
    assert Enum.sort(Buckets.depot_default_bucket_ids(depot.id)) == both
    assert Enum.sort(Buckets.cash_account_bucket_ids(cash.id)) == both
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want to link a new depot to a cash account I already have,
  # so that the form never asks for a name or a currency it would ignore and
  # the account I have stays as it is.
  #
  # Acceptance criteria:
  # - The new-cash-account fields disappear when an existing account is
  #   chosen, and come back when it is not.
  # - The depot is linked to it; no cash account and no portfolio is created,
  #   and the initial buckets go to the depot only.
  test "links a depot to an existing cash account, which stays as it is", %{conn: conn} do
    # The account chosen is neither the first nor the last, by name or number.
    %{portfolio: portfolio, cash: first} = base_world(cash_name: "Alpha", depot_name: "Depot A")
    [cash, last] = Enum.map(["Giro", "Zeta"], &cash!(portfolio, &1))
    tag = bucket!("Household")
    {:ok, view, _html} = live(conn, "/portfolios")
    open_form(view, "depot")

    choose = fn id ->
      view
      |> element("#account-dialog-form")
      |> render_change(%{"account" => %{"cash_account_id" => id}})

      fields(view)
    end

    linked = [
      {"input", "account[depot_name]"},
      {"select", "account[cash_account_id]"},
      {"input", "account[bucket_ids][]"},
      {"input", "account[new_tag]"}
    ]

    assert choose.("#{cash.id}") == linked
    assert {"input", "account[cash_name]"} in choose.("")
    assert choose.("#{cash.id}") == linked

    submit(view, %{"depot_name" => "Zweitdepot", "bucket_ids" => ["#{tag.id}"]})

    assert [second] =
             Enum.filter(Portfolios.list_securities_accounts(), &(&1.name == "Zweitdepot"))

    assert {second.cash_account_id, second.portfolio_id} == {cash.id, portfolio.id}
    assert Enum.map(Portfolios.list_cash_accounts(), & &1.id) == [first.id, cash.id, last.id]
    assert Portfolios.count_portfolios() == 1
    assert Buckets.depot_default_bucket_ids(second.id) == [tag.id]
    assert Buckets.cash_account_bucket_ids(cash.id) == []
  end

  # A cash-only creation also honors the initial buckets (there is no depot to
  # tag, only the new cash account), and an installation with portfolios binds
  # the account to its earliest one: no further record appears. One scope
  # bucket is as many as an account may have.
  test "a cash account alone is tagged and bound to the earliest portfolio", %{conn: conn} do
    [mine, tag] = [bucket!("Mine", "scope"), bucket!("Household")]
    # By name the later one would come first.
    first = portfolio!("Zeta")
    portfolio!("Beta")

    {:ok, view, _html} = live(conn, "/portfolios")
    open_form(view, "cash")

    assert fields(view) == [
             {"input", "account[cash_name]"},
             {"select", "account[currency_code]"},
             {"input", "account[bucket_ids][]"},
             {"input", "account[new_tag]"}
           ]

    submit(view, %{"cash_name" => "Tagesgeld", "bucket_ids" => ["#{mine.id}", "#{tag.id}"]})

    assert text(view, "#accounts-result") =~ "Cash account created"
    assert [%{name: "Tagesgeld"} = cash] = Portfolios.list_cash_accounts()
    assert Enum.sort(Buckets.cash_account_bucket_ids(cash.id)) == [mine.id, tag.id]
    assert cash.portfolio_id == first.id
    assert Portfolios.count_portfolios() == 2
    assert Portfolios.list_securities_accounts() == []
  end

  # User story (ADR-0024, #491; ADR-0050 §4, #884, #921; security review
  # 2026-10-12, K13 and K14):
  # As the operator creating a depot with a new cash account and a new tag,
  # I want a save the depot refuses to say why at the field and to write
  # nothing at all,
  # so that no cash account or tag I did not mean to create stays behind and
  # a corrected retry is not refused on the name the leftover took.
  #
  # Acceptance criteria:
  # - A blank depot name, one another depot answers to (as its name or as a
  #   former one, padded or not) and one the text rule refuses are refused at
  #   the depot name; another depot is named by its name, never by its
  #   internal number.
  # - Nothing is written or journaled: no cash account, no tag.
  # - A corrected retry with the same cash account and tag then succeeds.
  test "a refused depot name writes nothing, and the corrected save goes through", %{conn: conn} do
    taken_depots!()
    tag = unique("Fresh tag")
    mark = journal_mark()

    {:ok, view, _html} = live(conn, "/portfolios")
    open_form(view, "depot")

    taken =
      "“Broker depot” is already the name of another depot. Choose another name, or merge or rename that depot."

    for {name, message} <- [
          {"   ", "can't be blank"},
          {"Broker depot", taken},
          {" Broker depot ", taken},
          {"Depot 2",
           "“Depot 2” is a former name of “Broker depot”: an import under this name books there. Choose another name or remove it from “Broker depot”."},
          {"Depot\u200BC",
           "must not contain invisible characters (format, bidirectional or tag characters); retype the text without them"},
          {"Depot\u0000X", "must not contain control characters or line breaks"}
        ] do
      submit(view, %{"depot_name" => name, "cash_name" => "Clearing", "new_tag" => tag})

      assert {name, text(view, "#account-depot_name-error")} == {name, message}
      assert {name, entries_since(mark)} == {name, []}
      refute tag in bucket_names(), name
      assert {name, account_names()} == {name, {["Broker depot", "Depot 1"], ["Giro"]}}
    end

    submit(view, %{"depot_name" => "Depot 3", "cash_name" => "Clearing", "new_tag" => tag})

    assert account_names() == {["Broker depot", "Depot 1", "Depot 3"], ["Clearing", "Giro"]}
    assert tag in bucket_names()
  end

  # User story (#921, pick H8.3; board 08-dialogs-copy):
  # As the operator creating an account on a German page,
  # I want a refused name to say why in German, in the words the rename
  # dialog already uses,
  # so that I do not read English and an internal "#4" under the field.
  test "refused names read in German, a depot's and a cash account's", %{conn: conn} do
    taken_depots!()

    for {mode, field, name, message} <- [
          {"depot", "depot_name", "Depot 1",
           "„Depot 1“ heißt bereits ein anderes Depot. Einen anderen Namen wählen oder jenes Depot zusammenführen oder umbenennen."},
          {"depot", "depot_name", "Depot 2",
           "„Depot 2“ ist ein früherer Name von „Broker depot“ — ein Import unter diesem Namen bucht dorthin. Einen anderen Namen wählen oder ihn bei „Broker depot“ entfernen."},
          {"depot", "depot_name", "Depot\u0000X",
           "darf keine Steuerzeichen und keine Zeilenumbrüche enthalten"},
          {"cash", "cash_name", "Giro",
           "„Giro“ heißt bereits ein anderes Verrechnungskonto. Einen anderen Namen wählen oder jenes Konto zusammenführen oder umbenennen."},
          {"cash", "cash_name", "", "darf nicht leer sein"}
        ] do
      {:ok, view, _html} = live(german(conn), "/portfolios")
      open_form(view, mode)
      submit(view, Map.merge(%{"cash_name" => "Neu"}, %{field => name}))

      assert {name, text(view, "#account-#{field}-error")} == {name, message}
      assert {name, account_names()} == {name, {["Broker depot", "Depot 1"], ["Giro"]}}
    end
  end

  # User story (ADR-0024 modification 2; fix round, tag/scope dimension
  # safety; security review 2026-10-12, K13):
  # As a local portfolio maintainer,
  # I want the dialog to refuse two scope buckets, and a new tag that carries
  # a scope bucket's name or one no bucket can have,
  # so that the creation flow says so before any record is written.
  test "refused initial buckets are the dialog's alert, and nothing is written", %{conn: conn} do
    [mine, partner] = Enum.map(["Mine", "Partner"], &bucket!(&1, "scope"))
    nul = "Tag\u0000Y"

    for {row, conn, buckets, message} <- [
          {"two scope buckets", conn, %{"bucket_ids" => ["#{mine.id}", "#{partner.id}"]},
           "Only one scope bucket per account — pick at most one."},
          {"a scope bucket's name", conn, %{"new_tag" => mine.name},
           "That name belongs to a scope bucket — pick a different tag name."},
          {"an over-long tag", conn, %{"new_tag" => String.duplicate("x", 120)},
           "The new tag could not be created."},
          {"a control character", conn, %{"new_tag" => nul},
           "New tag must not contain control characters or line breaks."},
          {"a control character, in German", german(conn), %{"new_tag" => nul},
           "Neuer Tag darf keine Steuerzeichen und keine Zeilenumbrüche enthalten."}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_form(view, "depot")
      submit(view, Map.merge(%{"depot_name" => "Depot 2", "cash_name" => "Neu"}, buckets))

      assert {row, text(view, "#account-form-dialog .alert-error[role='alert']")} ==
               {row, message}

      assert {row, account_names()} == {row, {[], []}}
      assert {row, Enum.sort(bucket_names())} == {row, Enum.sort([mine.name, partner.name])}
    end
  end

  # User story (security review 2026-10-12, K13; board 07):
  # As the operator correcting the account dialog after a refusal, with a
  # screen reader or without,
  # I want each submit to mark only what that submit refused, and the marked
  # field tied to the sentence that refuses it,
  # so that a field I already fixed is not still marked wrong and reaching the
  # field tells me why it was refused.
  test "each submit marks only the field it refused", %{conn: conn} do
    [mine, partner] = Enum.map(["Mine", "Partner"], &bucket!(&1, "scope"))
    {:ok, view, _html} = live(conn, "/portfolios")
    open_form(view, "depot")

    by_name = [{"account[depot_name]", "account-depot_name-error"}]
    by_tag = [{"account[new_tag]", "account-bucket-error"}]

    for {name, tag, buckets, marked, alert?} <- [
          {"Depot\u0000X", "", [], by_name, false},
          {"Depot 2", "Tag\u0000Y", [], by_tag, true},
          {"Depot\u0000X", "", [], by_name, false},
          {"Depot 2", mine.name, [], by_tag, true},
          {"Depot 2", "", [mine, partner], [], true}
        ] do
      submit(view, %{
        "depot_name" => name,
        "cash_name" => "Neu",
        "new_tag" => tag,
        "bucket_ids" => Enum.map(buckets, &"#{&1.id}")
      })

      assert {name, tag, marked_fields(view)} == {name, tag, marked}
      assert {name, tag, has_element?(view, "#account-bucket-error")} == {name, tag, alert?}
      assert {name, tag, has_element?(view, ".field-error")} == {name, tag, marked == by_name}
    end
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want the creation dialog to close via its X button and to step back to
  # the depot-or-cash choice,
  # so that I can abandon or correct the flow without reloading the page.
  test "Back returns to the choice, the X closes the dialog", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/portfolios")
    open_form(view, "depot")

    view |> element("#account-dialog-form button.button-ghost", "Back") |> render_click()
    refute has_element?(view, "#account-dialog-form")
    assert has_element?(view, "#account-form-dialog button[phx-value-mode='cash']")

    view |> element("#account-form-dialog header button[aria-label='Close']") |> render_click()
    refute has_element?(view, "#account-form-dialog")
  end

  # -- the dialog, used as the operator uses it --------------------------------

  defp open_form(view, mode) do
    view |> element("#add-account-button") |> render_click()
    view |> element("#account-form-dialog button[phx-value-mode='#{mode}']") |> render_click()
  end

  # A field `fields` does not name goes as it stands in the form.
  defp submit(view, fields),
    do: view |> form("#account-dialog-form", %{"account" => fields}) |> render_submit()

  # The form's fields: element and name, each once.
  defp fields(view) do
    for {tag, _, _} = node <- view |> document() |> Floki.find("#account-dialog-form [name]"),
        uniq: true,
        do: {tag, attribute(node, "[name]", "name")}
  end

  # The fields marked as refused, each with the id of the sentence it names.
  defp marked_fields(view) do
    for node <- view |> document() |> Floki.find("#account-dialog-form [aria-invalid]"),
        do:
          {attribute(node, "[aria-invalid]", "name"),
           attribute(node, "[aria-invalid]", "aria-describedby")}
  end

  # „Depot 1“ and „Broker depot“, once „Depot 2“, over the one account „Giro“.
  defp taken_depots! do
    %{portfolio: portfolio, cash: cash} = base_world(cash_name: "Giro", depot_name: "Depot 1")
    depot = depot!(portfolio, cash, "Depot 2")

    {:ok, _} =
      Portfolios.update_securities_account(Actor.owner_ui(), depot, %{name: "Broker depot"})
  end

  defp account_names do
    {Enum.sort(Enum.map(Portfolios.list_securities_accounts(), & &1.name)),
     Enum.sort(Enum.map(Portfolios.list_cash_accounts(), & &1.name))}
  end

  defp bucket_names, do: Enum.map(Buckets.list_buckets(), & &1.name)
end
