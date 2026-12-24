defmodule PortfolixirWeb.Securities.SecurityFormDialogTest do
  # The dialog that creates and edits a security, on the securities page: its
  # steps, what a save writes, the security it finds already stored, and what
  # it says about a refused field. Its bond section is
  # bond_master_data_live_test.exs. Every security is synthetic; the provider
  # is the search's fake, asked for "quillmoor" because no other module stores
  # that listing's ISIN.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, buy!: 2, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias PortfolixirWeb.Securities.SecurityFormDialog

  @form "#security-dialog-form"

  defp click(view, selector, text \\ nil),
    do: view |> element(selector, text) |> render_click()

  defp open_new(conn) do
    view = open(conn, "/securities")
    click(view, "#open-new-dialog")
    view
  end

  defp choose(view, mode),
    do: click(view, "#security-form-dialog button[phx-value-mode='#{mode}']", nil)

  defp open_edit(conn, security) do
    view = open(conn, "/securities/#{security.id}")
    click(view, "#detail-edit")
    view
  end

  defp save(view, fields),
    do: view |> form(@form, %{"security" => fields}) |> render_submit()

  # The words under the form's field `name`; none when it is accepted.
  defp field_errors(view, name),
    do: texts(view, "#{@form} [name$='[#{name}]'] ~ .field-error")

  # The form's fields as the page shows them, by their name.
  defp shown(source) do
    for {_tag, _attributes, _children} = node <-
          source |> document() |> Floki.find("#{@form} [name^='security[']:not([type='hidden'])"),
        into: %{} do
      [name] = Floki.attribute(node, "name")
      {name |> String.trim_leading("security[") |> String.trim_trailing("]"), value(node)}
    end
  end

  defp value({"select", _attributes, _options} = node),
    do: node |> Floki.attribute("option[selected]", "value") |> List.first("")

  defp value({"textarea", _attributes, text}), do: text |> Floki.text() |> String.trim()

  defp value({"input", _attributes, _children} = node) do
    if Floki.attribute(node, "type") == ["checkbox"],
      do: Floki.attribute(node, "checked") != [],
      else: node |> Floki.attribute("value") |> List.first("")
  end

  # User story (#491 item 7):
  # As a local portfolio maintainer adding a security no search knows,
  # I want to enter it by hand, from the first step and from a search that
  # came up short,
  # so that an unlisted instrument can still be recorded.
  #
  # Acceptance criteria:
  # - The first step offers a security, a cryptocurrency and manual entry.
  # - "Not listed? Enter manually" in the search step and "Manual entry" in
  #   the first one open the same form, in EUR; Back leads to the first step.
  # - A save without a name is refused at the field and stores nothing; with
  #   one the dialog closes, and the security is stored, as entered by hand,
  #   and listed.
  test "a security no search knows is entered by hand", %{conn: conn} do
    view = open_new(conn)

    assert view
           |> document()
           |> Floki.attribute("#security-form-dialog .choose-card", "phx-value-mode") ==
             ~w(security crypto manual)

    choose(view, "security")
    click(view, "[data-role='manual-entry-link']")
    assert has_element?(view, @form)

    click(view, "#{@form} .modal-footer button", "Back")
    assert has_element?(view, "#security-form-dialog .choose-card")
    choose(view, "manual")
    assert text(view, "#security-form-dialog-title") == "Enter security details"
    assert %{"name" => "", "currency_code" => "EUR"} = shown(view)

    save(view, %{"name" => ""})
    assert field_errors(view, "name") == ["can't be blank"]
    assert Catalog.list_securities() == []

    save(view, %{"name" => "Unlisted Holding GmbH", "asset_class" => "equity"})
    refute has_element?(view, "#security-form-dialog")
    assert has_element?(view, "#securities-table td", "Unlisted Holding GmbH")

    assert [
             %{
               name: "Unlisted Holding GmbH",
               currency_code: "EUR",
               asset_class: "equity",
               provider: "manual"
             }
           ] = Catalog.list_securities()
  end

  # User story (#942; the F15 allow-list precedent, T-5):
  # As the operator whose security dialog writes what it shows,
  # I want a save to take only the fields the dialog renders,
  # so that a crafted form payload cannot set the provider marker or the
  # security's flags, and an unknown key does not throw the form away.
  #
  # Acceptance criteria:
  # - A manual save whose payload also carries provider, online_id,
  #   is_benchmark, is_retired, latest_feed, latest_feed_url and a key no
  #   field is named after stores the rendered fields and nothing else.
  test "a save takes only the fields the dialog renders", %{conn: conn} do
    view = open_new(conn)
    choose(view, "manual")

    view
    |> form(@form, %{"security" => %{"name" => "Allowlisted Holding AG"}})
    |> render_submit(%{
      "security" => %{
        "provider" => "coingecko",
        "online_id" => "synthetic-online-id",
        "is_benchmark" => "true",
        "is_retired" => "true",
        "latest_feed" => "COINGECKO",
        "latest_feed_url" => "https://quotes.example.invalid/latest",
        "zz_no_such_field_942" => "anything"
      }
    })

    assert [
             %{
               name: "Allowlisted Holding AG",
               provider: "manual",
               online_id: nil,
               is_benchmark: false,
               is_retired: false,
               latest_feed: nil,
               latest_feed_url: nil
             }
           ] = Catalog.list_securities()
  end

  # The fake's Quillmoor listing, found and opened at its market step.
  defp find_quillmoor(view) do
    choose(view, "security")

    view
    |> form("#security-dialog-search-form", %{"dialog_query" => "quillmoor"})
    |> render_change()

    click(view, "#security-form-dialog .search-result")
  end

  defp pick_market(view, name),
    do: click(view, "#security-form-dialog button[phx-click='pick_market']", name)

  # User story (#489, #491 item 3):
  # As a maintainer adding a security,
  # I want the dialog's own search to answer in the dialog, the usual market
  # recommended and the rest folded away,
  # so that a found security is stored in a few clicks and no keystroke
  # filters the table behind the dialog.
  #
  # Acceptance criteria:
  # - The search field takes the focus and has a name of its own, not the
  #   list's `query`; typing and Enter both list what the provider found.
  # - Of the two markets, Xetra in EUR is recommended and NASDAQ stands
  #   behind "More markets".
  # - The market picked fills the form, and Save as it stands stores the
  #   listing at that market, closes the dialog and lists the security.
  test "a found security is stored at the market picked", %{conn: conn} do
    view = open_new(conn)
    choose(view, "security")

    search = "#security-dialog-search-form"
    assert attribute(view, "#{search} input", "name") == "dialog_query"
    assert attribute(view, "#{search} input", "phx-mounted") =~ "focus"

    for {action, by} <- [{&render_change/1, "typing"}, {&render_submit/1, "Enter"}] do
      view |> form(search, %{"dialog_query" => "nothing listed"}) |> action.()
      assert texts(view, "#{search} .result-title") == [], by

      view |> form(search, %{"dialog_query" => "quillmoor"}) |> action.()
      assert texts(view, "#{search} .result-title") == ["Quillmoor Systems Inc."], by
    end

    click(view, "#security-form-dialog .search-result")

    assert text(view, "[data-role='market-recommended']") == "Xetra QM8 · EUR Recommended"
    assert text(view, "details[data-role='market-more'] .market-list") == "NASDAQ QLMR · USD"

    pick_market(view, "NASDAQ")

    assert %{
             "name" => "Quillmoor Systems Inc.",
             "ticker_symbol" => "QLMR",
             "isin" => "USEXMPL40060",
             "currency_code" => "USD",
             "exchange_code" => "XNAS",
             "asset_class" => "equity",
             "feed" => "PORTFOLIO_PERFORMANCE"
           } = shown(view)

    save(view, %{})
    refute has_element?(view, "#security-form-dialog")
    assert has_element?(view, "#securities-table td", "Quillmoor Systems Inc.")

    assert [
             %{
               isin: "USEXMPL40060",
               ticker_symbol: "QLMR",
               currency_code: "USD",
               provider: "portfolio_performance",
               online_id: "usexmpl40060",
               feed: "PORTFOLIO_PERFORMANCE"
             }
           ] = Catalog.list_securities()
  end

  # The security the Quillmoor listing matches, as an earlier search stored
  # it.
  defp stored_quillmoor! do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Quillmoor Systems Inc.",
        ticker_symbol: "QLMR",
        isin: "USEXMPL40060",
        currency_code: "USD",
        asset_class: "equity",
        provider: "portfolio_performance",
        online_id: "usexmpl40060",
        feed: "PORTFOLIO_PERFORMANCE",
        note: "kept across merges"
      })

    security
  end

  # User story:
  # As a local portfolio maintainer whose search finds a security I already
  # hold,
  # I want the dialog to say so and to write what I change to that security,
  # by either of its buttons,
  # so that I can fix a value such as the quote feed there and store no
  # second record of the same ISIN.
  #
  # Acceptance criteria:
  # - The form says "This security already exists" and names it.
  # - "Update existing" stores the form's values on it.
  # - "Merge online fields" stores the edits made in the form over what the
  #   listing says, and keeps the note.
  test "a listing already stored is updated, not stored twice", %{conn: conn} do
    existing = stored_quillmoor!()

    rows = [
      {"Update existing", "MANUAL",
       fn view -> save(view, %{"feed" => "MANUAL", "ticker_symbol" => "QLM2"}) end},
      {"Merge online fields", "COINGECKO",
       fn view ->
         view |> form(@form, %{"security" => %{"feed" => "COINGECKO"}}) |> render_change()
         click(view, "#{@form} button", "Merge online fields")
       end}
    ]

    for {button, feed, write} <- rows do
      view = open_new(conn)
      find_quillmoor(view)
      pick_market(view, "NASDAQ")

      assert text(view, "#{@form} [role='alert'] strong") == "This security already exists"

      assert text(view, "#{@form} [role='alert'] p") =~
               ~r/^Matching existing entry: Quillmoor Systems Inc\. · QLM[R2] · USEXMPL40060$/

      assert has_element?(view, "#{@form} button", button)

      write.(view)
      refute has_element?(view, "#security-form-dialog"), button

      assert [updated] = Catalog.list_securities()
      assert {updated.id, updated.feed} == {existing.id, feed}, button
      assert updated.note == "kept across merges", button
    end
  end

  # User story (ADR-0050 §11 and §16 invariant 15):
  # As the operator adding a listing the catalog already holds,
  # I want "Merge online fields" and "Update existing" from a listing in
  # another currency refused on a security with bookings,
  # so that picking the Xetra listing of a security booked in USD cannot turn
  # its booked history into EUR.
  #
  # Acceptance criteria:
  # - Both buttons leave the dialog open with the frozen-field error under
  #   the currency.
  # - The security keeps its currency, and none of the listing's other fields
  #   land.
  test "a listing in another currency is not written to a booked security", %{conn: conn} do
    existing = stored_quillmoor!()
    buy!(base_world(cash_currency: "USD"), existing, currency: "USD")

    for {button, write} <- [
          {"Merge online fields", &click(&1, "#{@form} button", "Merge online fields")},
          {"Update existing", &save(&1, %{})}
        ] do
      view = open_new(conn)
      find_quillmoor(view)
      pick_market(view, "Xetra")
      assert has_element?(view, "#{@form} button", button)

      write.(view)

      assert field_errors(view, "currency_code") == ["is frozen once referenced (1 booking)"],
             button
    end

    assert %{currency_code: "USD", ticker_symbol: "QLMR", exchange_code: nil} =
             Catalog.get_security(existing.id)
  end

  # User story (#804; ADR-0028 §2 escape hatch, #590):
  # As a local portfolio maintainer,
  # I want Edit to open the stored master data at once and to save what I
  # change in it,
  # so that I adjust an entry without the steps of adding one.
  #
  # Acceptance criteria:
  # - The dialog is titled "Edit security" and shows every field as stored,
  #   "Treat synced quotes as raw" included; the first step is not offered.
  # - Saved, every changed field is stored, the dialog closes and the page
  #   shows the new name; opened again it shows what was saved.
  test "Edit shows the stored fields and saves the changed ones", %{conn: conn} do
    stored = %{
      "name" => "Tarnowbrook AG",
      "ticker_symbol" => "TRNB",
      "isin" => "XS0000900018",
      "wkn" => "TRNB01",
      "currency_code" => "USD",
      "exchange_code" => "XNAS",
      "asset_class" => "equity",
      "feed" => "MANUAL",
      "feed_url" => "https://quotes.example.invalid/old",
      "treat_quotes_as_raw" => true,
      "note" => "As first entered"
    }

    changed = %{
      "name" => "Tarnowbrook Holding AG",
      "ticker_symbol" => "TRNH",
      "isin" => "XS0000900026",
      "wkn" => "TRNB02",
      "currency_code" => "EUR",
      "exchange_code" => "XETR",
      "asset_class" => "etf",
      "feed" => "PORTFOLIO_PERFORMANCE",
      "feed_url" => "https://quotes.example.invalid/new",
      "treat_quotes_as_raw" => false,
      "note" => "Edited in the dialog"
    }

    {:ok, security} = Catalog.create_security(Actor.owner_ui(), stored)

    view = open_edit(conn, security)
    assert text(view, "#security-form-dialog-title") == "Edit security"
    refute has_element?(view, "#security-form-dialog [phx-click='choose_mode']")
    assert Map.take(shown(view), Map.keys(stored)) == stored

    save(view, %{changed | "treat_quotes_as_raw" => "false"})
    refute has_element?(view, "#security-form-dialog")
    assert text(view, "#security-detail-pane h2") == "Tarnowbrook Holding AG"

    saved = Catalog.get_security(security.id)

    assert Map.new(changed, fn {field, _value} ->
             {field, Map.fetch!(saved, String.to_existing_atom(field))}
           end) == changed

    click(view, "#detail-edit")
    assert Map.take(shown(view), Map.keys(changed)) == changed
  end

  # User story:
  # As a local portfolio maintainer editing an imported security that has no
  # stored asset class,
  # I want the class its name says chosen,
  # so that a save states the class the page already shows.
  test "a security without a stored class opens with the inferred one" do
    bond = overwrite!(create_security!(name: "Anleihe USA 21/47"), asset_class: nil)

    html = render_component(SecurityFormDialog, id: "security-form-dialog", editing: bond)
    assert %{"asset_class" => "government_bond"} = shown(html)
  end

  # User story (#965):
  # As the operator giving a security an ISIN another security once carried,
  # I want the dialog to name that security by its name and its number,
  # so that I know which entry to look at; the agent's sentences stay free of
  # stored names.
  #
  # Acceptance criteria:
  # - The refusal stands at the ISIN field; nothing is written.
  test "an ISIN another security once carried is refused with that security's name",
       %{conn: conn} do
    security = create_security!(name: "Tarnowbrook AG", ticker: "TRNB", isin: "XS0000900034")
    renamed = create_security!(name: "Kranich Werke", ticker: nil, isin: "XS0000900042")
    {:ok, _} = Catalog.record_isin_change(Actor.owner_ui(), renamed, "XS0000900059")

    view = open_edit(conn, security)
    save(view, %{"name" => "Tarnowbrook Holding AG", "isin" => "XS0000900042"})

    assert field_errors(view, "isin") == [
             ~s|is recorded as a former ISIN of "Kranich Werke" (security ##{renamed.id}); | <>
               "delete that alias or record an ISIN change instead"
           ]

    assert %{name: "Tarnowbrook AG", isin: "XS0000900034"} = Catalog.get_security(security.id)
  end

  # User story (#921, pick H8.3, board 08-dialogs-copy):
  # As the operator entering a security on a German page,
  # I want a refused value explained under its field in German,
  # so that I see why nothing was saved.
  #
  # Acceptance criteria:
  # - A row each: the value, and the sentence under its field; no security is
  #   stored.
  test "a refused field of a new security says why in German", %{conn: conn} do
    too_long = String.duplicate("Nordwind ", 28) <> "AG I"
    assert String.length(too_long) == 256

    view = open_new(german(conn))
    choose(view, "manual")

    for {field, value, sentence} <- [
          {"name", "", "darf nicht leer sein"},
          {"name", too_long, "darf höchstens 255 Zeichen lang sein"}
        ] do
      save(view, %{field => value})
      assert field_errors(view, field) == [sentence], "#{field} #{value}"
    end

    assert Catalog.list_securities() == []
  end

  # User story (ADR-0050 §11 and §16 invariant 15; #921, pick H8.3):
  # As the operator correcting a security's master data,
  # I want a currency change on a security with bookings, and an ISIN that is
  # none, refused under their fields,
  # so that the edit cannot re-denominate its booked history, and I see why.
  #
  # Acceptance criteria:
  # - The dialog stays open with each reason, the currency's with its counts,
  #   in German on a German page; the security stays as it was.
  # - The same form saved with the stored currency and a new name lands.
  test "a booked security keeps its currency, and its other fields save", %{conn: conn} do
    security = create_security!(name: "Nordwind Industrie AG", ticker: "NWI")
    buy!(base_world(), security)
    put_quote!(security, ~D[2026-01-05], "100")
    unchanged = Catalog.get_security(security.id)

    view = open_edit(german(conn), security)

    save(view, %{"name" => "Nordwind AG", "isin" => "DE000000000"})

    assert field_errors(view, "isin") == [
             "ist keine ISIN (zwei Buchstaben, neun Buchstaben oder Ziffern und eine Prüfziffer)"
           ]

    save(view, %{"name" => "Nordwind AG", "isin" => "", "currency_code" => "USD"})

    assert field_errors(view, "currency_code") ==
             ["steht fest, sobald etwas darauf verweist (1 Buchung, 1 Kurs)"]

    assert Catalog.get_security(security.id) == unchanged

    save(view, %{"name" => "Nordwind AG", "isin" => "", "currency_code" => "EUR"})
    refute has_element?(view, "#security-form-dialog")
    assert %{name: "Nordwind AG", currency_code: "EUR"} = Catalog.get_security(security.id)
  end

  # User story (E25 S6 review round, R5):
  # As the operator editing a security another tab or the agent deleted
  # meanwhile,
  # I want the dialog to say the security is gone,
  # so that I do not read it as a problem with the name I typed.
  #
  # Acceptance criteria:
  # - The form carries one alert that names the gone security, and no error
  #   on the Name field.
  test "a save on a security deleted meanwhile names it as gone", %{conn: conn} do
    security = create_security!(name: "Tarnowbrook AG", ticker: "TRNB")
    view = open_edit(conn, security)
    {:ok, _} = Catalog.delete_security(Actor.api_token_rw("synthetic-agent"), security)

    save(view, %{"name" => "Tarnowbrook Holding AG"})

    assert text(view, "#{@form} [role='alert']") =~ "This security no longer exists"
    assert field_errors(view, "name") == []
  end
end
