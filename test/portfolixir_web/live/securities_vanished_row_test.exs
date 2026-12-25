defmodule PortfolixirWeb.SecuritiesVanishedRowTest do
  # A row action that finds its security gone — deleted or merged away over
  # the API, MCP or another tab — reloads the list and says in one note why
  # the row went (#920, pick H8.6 = A, board 08-dialogs-copy). Every name is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.PPExport, only: [isin: 2]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, click: 3, document: 1, node!: 2, open: 2, text: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.SecuritiesPage,
    only: [open_row_menu: 2, pick_row_action: 3, result_note: 1, row_action: 3]

  import PortfolixirWeb.SecurityDialog,
    only: [find_listing: 2, open_new: 1, pick_market: 2, save: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Lifecycle

  @result "#securities-action-result"
  @dialogs "#security-form-dialog, #delete-blocked-dialog, #security-merge-dialog"
  # Where the page draws a row: the table, the phone's list, the open menu.
  @places ~w(security-row security-phone row-menu)

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  # Without a stored class and with none to infer from the name, a row
  # offers the asset-class select.
  defp security!(name, isin \\ nil, asset_class \\ nil) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        isin: isin,
        currency_code: "EUR",
        asset_class: asset_class
      })

    security
  end

  defp delete!(security), do: {:ok, _} = Catalog.delete_security(agent(), security)

  defp merge!(source, target) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_security(agent(), source.id, target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: false,
        identity_choice: "keep_target_isin"
      })
  end

  # Another writer deletes `security` right after the page's next read of a
  # security, before the page writes to it: the handler runs in the page's
  # own process, on the event of that read.
  defp delete_after_next_read(view, security) do
    page = view.pid
    handler = "vanished-row-#{security.id}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, %{source: source}, _config ->
          if self() == page and source == "securities" do
            :telemetry.detach(handler)
            delete!(security)
          end
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp row?(view, security), do: has_element?(view, "#security-row-#{security.id}")

  # What the operator has open before the security goes, and the click after.
  defp prepare(view, security, {:menu, _action}), do: open_row_menu(view, security)
  defp prepare(_view, _security, {:select, _row}), do: :ok

  defp prepare(view, security, {:refusal, _button}) do
    put_quote!(security, ~D[2026-01-05], "100")
    row_action(view, security, "delete")
    assert has_element?(view, "#delete-blocked-dialog")
  end

  defp act(view, security, {:menu, action}), do: pick_row_action(view, security, action)

  defp act(view, _security, {:refusal, button}),
    do: view |> element("#delete-blocked-dialog .modal-footer button", button) |> render_click()

  defp act(view, security, {:select, row}),
    do: view |> form("##{row}-#{security.id}", asset_class: "equity") |> render_change()

  # User story (#920; pick H8.6 = A, board 08-dialogs-copy; the closing act's
  # finding, board 03-gamma-surface-repairs, G1, WCAG 2.4.3):
  # As the operator acting on a row whose security another writer merged
  # away or deleted since the list loaded,
  # I want the list reloaded with one note saying why the row went, brought
  # to me,
  # so that a click does not silently do nothing, a vanished row does not
  # read as a lost click, and no asset class reads as stored that nothing
  # holds.
  #
  # Acceptance criteria (a row each): the security, how it went, the action,
  # and the note.
  # - The row is gone, and no dialog is open.
  # - The note calls the security what the stale list called it, twins by
  #   name and ISIN, and links a merged one's survivor, also one the list
  #   did not show yet. The survivor stands in the list and keeps its class.
  # - The page is asked to bring the note into view and to focus it.
  test "an action on a security that is gone reloads the list and says why", %{conn: conn} do
    twin = {"Meridian Global Equity ETF", "XS0000900125"}
    listed = {"Ferrumfield Holdings", "XS0000900133"}

    stored =
      for {name, isin} = key <- [twin, listed], into: %{}, do: {key, security!(name, isin, "etf")}

    rows = [
      {{"Meridian Global Equity ETF", "XS0000900141"}, {:merged, twin}, {:menu, "edit"},
       "“Meridian Global Equity ETF · XS0000900141” was merged into " <>
         "Meridian Global Equity ETF · XS0000900125 meanwhile; the list is reloaded."},
      {{"Halvorsen Bond 2031", "XS0000900158"},
       {:merged, {"Halvorsen Bond 2031 (EUR)", "XS0000900166"}}, {:menu, "edit"},
       "“Halvorsen Bond 2031” was merged into Halvorsen Bond 2031 (EUR) meanwhile; the list is reloaded."},
      {{"Kestrelmoor", "XS0000900174"}, {:merged, listed}, {:refusal, "Merge into…"},
       "“Kestrelmoor” was merged into Ferrumfield Holdings meanwhile; the list is reloaded."},
      {{"Ferrumfield", "XS0000900182"}, {:merged, listed}, {:select, "phone-quick-assign"},
       "“Ferrumfield” was merged into Ferrumfield Holdings meanwhile; the list is reloaded."},
      {{"Tarnowbrook", nil}, :deleted, {:select, "quick-assign"},
       "“Tarnowbrook” was deleted meanwhile; the list is reloaded."},
      {{"Helios Solar Systems SE", nil}, :deleted, {:menu, "retire"},
       "“Helios Solar Systems SE” was deleted meanwhile; the list is reloaded."}
    ]

    for {{name, isin}, went, action, note} <- rows do
      gone = security!(name, isin)
      view = open(conn, "/securities")
      prepare(view, gone, action)

      survivor =
        case went do
          :deleted ->
            delete!(gone)
            nil

          {:merged, {name, isin} = key} ->
            survivor = stored[key] || security!(name, isin, "etf")
            merge!(gone, survivor)
            survivor
        end

      act(view, gone, action)

      assert result_note(view) == note
      assert_push_event(view, "focus-into-view", %{id: "securities-action-result"})
      refute row?(view, gone), note
      refute has_element?(view, @dialogs), note

      if survivor do
        assert attribute(view, "#{@result} a", "href") =~ ~r"^/securities/#{survivor.id}(\?|$)",
               note

        assert row?(view, survivor), note
        assert Catalog.get_security(survivor.id).asset_class == "etf", note
      else
        refute has_element?(view, "#{@result} a"), note
      end
    end
  end

  # User story (the same):
  # As the operator using whatever a row or its menu offers, on a security
  # another writer deleted since the list loaded,
  # I want the same answer from every one of them,
  # so that no control of a row does nothing without a word.
  #
  # Acceptance criteria:
  # - Every control the page draws in a row, in the table, in the phone's list
  #   and in the open menu, drops the row and leaves the note. They are read
  #   from the page; only the kebab, which opens the menu, is left out.
  test "every control of a row says that its security is gone", %{conn: conn} do
    row = offering!("Amblewick", 90_300)
    view = open(conn, "/securities")
    open_row_menu(view, row)
    controls = controls(view, row)

    assert controls |> Enum.map(fn {place, _event, _control} -> place end) |> Enum.uniq() ==
             @places

    rows =
      for {control, n} <- Enum.with_index(controls, 1),
          do: {control, offering!("Tarnowbrook #{n}", 90_300 + n)}

    view = open(conn, "/securities")

    for {{place, event, control}, gone} <- rows do
      if place == "row-menu", do: open_row_menu(view, gone)
      delete!(gone)
      use_control(view, event, "##{place}-#{gone.id} #{control}")

      assert {place, control, result_note(view)} ==
               {place, control, "“#{gone.name}” was deleted meanwhile; the list is reloaded."}

      refute row?(view, gone), control
    end
  end

  # A security whose row offers every control: with an ISIN and a ticker to
  # copy, and without an asset class.
  defp offering!(name, number) do
    create_security!(
      name: name,
      isin: isin("XS", number),
      ticker: "T#{number}",
      asset_class: nil
    )
  end

  # What stands in `security`'s row, in its three places, and sends an event:
  # the place, the event and the selector within the place.
  defp controls(view, security) do
    page = document(view)

    for place <- @places,
        node <- Floki.find(page, "##{place}-#{security.id} *"),
        event <- ~w(phx-click phx-change phx-submit),
        handler <- Floki.attribute(node, event),
        handler != "open_row_menu" do
      action =
        for name <- Floki.attribute(node, "phx-value-action"), do: "[phx-value-action='#{name}']"

      {place, event, "[#{event}='#{handler}']#{action}"}
    end
  end

  defp use_control(view, "phx-click", control), do: view |> element(control) |> render_click()

  defp use_control(view, "phx-change", control),
    do: view |> form(control, asset_class: "equity") |> render_change()

  # User story (the same):
  # As the operator whose click on a row meets a delete by another writer
  # between the page's read and its write,
  # I want the row dropped and the same note,
  # so that no flag or class reads as stored that nothing holds.
  test "a security deleted under the action's own write is gone all the same", %{conn: conn} do
    for action <- [{:select, "quick-assign"}, {:menu, "retire"}, {:menu, "benchmark"}] do
      security = security!("Tarnowbrook")
      view = open(conn, "/securities")
      prepare(view, security, action)
      delete_after_next_read(view, security)

      act(view, security, action)

      assert Catalog.get_security(security.id) == nil

      assert {action, result_note(view)} ==
               {action, "“Tarnowbrook” was deleted meanwhile; the list is reloaded."}

      refute row?(view, security), inspect(action)
    end
  end

  # User story (the same):
  # As the operator with the detail pane open on a security another writer
  # deleted, on a German page,
  # I want the pane closed and the note in German,
  # so that I do not read on in a record that is gone.
  test "the detail pane on a security that is gone closes, and the note is German",
       %{conn: conn} do
    gone = security!("Helios Solar Systems SE")
    other = security!("Nordic Timber Holdings AB")

    view = open(german(conn), "/securities/#{gone.id}")
    assert has_element?(view, "#security-detail-pane")

    open_row_menu(view, gone)
    delete!(gone)
    pick_row_action(view, gone, "delete")

    assert_patch(view, "/securities")
    refute has_element?(view, "#security-detail-pane")

    assert result_note(view) ==
             "„Helios Solar Systems SE“ wurde inzwischen gelöscht; die Liste ist neu geladen."

    assert row?(view, other)
  end

  # User story (#920; the closing act, H11):
  # As the operator reading why a row went,
  # I want each name in the note set apart from its sentence,
  # so that a name an earlier release stored with a direction override turns
  # none of the words around it.
  #
  # Acceptance criteria:
  # - The note of a merged row holds the row's name and the survivor's each in
  #   a <bdi>, the note of a deleted row its name; outside them the sentence
  #   holds no part of a name.
  test "each name in the note stands in an element of its own", %{conn: conn} do
    [merged, survivor, deleted] =
      for {name, isin} <- [
            {"Helios", "XS0000900190"},
            {"Meridian", "XS0000900208"},
            {"Nordic", nil}
          ] do
        overwrite!(security!(name, isin), name: name <> " \u202EDNUF")
      end

    view = open(conn, "/securities")

    open_row_menu(view, merged)
    merge!(merged, survivor)
    pick_row_action(view, merged, "edit")

    assert names_and_sentence(view) ==
             {[merged.name, survivor.name],
              "Note “” was merged into meanwhile; the list is reloaded."}

    open_row_menu(view, deleted)
    delete!(deleted)
    pick_row_action(view, deleted, "retire")

    assert names_and_sentence(view) ==
             {[deleted.name], "Note “” was deleted meanwhile; the list is reloaded."}
  end

  # User story (#1072, board 08.3; H8.6):
  # As the operator merging a found listing's online fields into the security
  # it matched,
  # I want a match that another writer deleted or merged away meanwhile to
  # close the dialog, reload the list and say why,
  # so that the page does not restart silently and lose my search, and I can
  # go where the online fields belong now.
  #
  # Acceptance criteria (a row each):
  # - "Merge online fields" and "Update existing", the same conflict's save,
  #   answer alike: the dialog is gone, and the note, which takes the focus,
  #   says what became of the match.
  # - The note names a match the stale list never showed from the dialog's own
  #   record, and links the survivor of a merged one.
  test "a match gone while the dialog was open closes it and says why", %{conn: conn} do
    merge = &click(&1, "#security-dialog-form button", "Merge online fields")
    save = &save(&1, %{"name" => "Fernhollow Optics Inc."})

    for {row, listed?, press} <- [
          {"merged into, deleted", true, merge},
          {"updated, deleted", true, save},
          {"never listed, deleted", false, merge}
        ] do
      stored = if listed?, do: fernhollow!()
      view = open_new(conn)
      stored = stored || fernhollow!()
      pick_match(view)
      delete!(stored)
      press.(view)

      refute has_element?(view, @dialogs), row

      assert {row, result_note(view)} ==
               {row, "“Fernhollow Optics Inc.” was deleted meanwhile; the list is reloaded."}

      assert_push_event(view, "focus-into-view", %{id: "securities-action-result"})
    end

    match = fernhollow!()
    survivor = create_security!(name: "Fernhollow Holdings Inc.", currency: "USD")
    view = open_new(conn)
    pick_match(view)
    merge!(match, survivor)
    merge.(view)

    refute has_element?(view, @dialogs)

    assert result_note(view) ==
             "“Fernhollow Optics Inc.” was merged into Fernhollow Holdings Inc. " <>
               "meanwhile; the list is reloaded."

    link = ~s(#{@result} a[href^="/securities/#{survivor.id}"] bdi)
    assert text(view, link) == "Fernhollow Holdings Inc."
  end

  # The security the canned listing "fernhollow" matches.
  defp fernhollow! do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Fernhollow Optics Inc.",
        ticker_symbol: "FNHL",
        isin: "USEXMPL40086",
        currency_code: "USD",
        asset_class: "equity",
        provider: "portfolio_performance",
        online_id: "usexmpl40086",
        feed: "PORTFOLIO_PERFORMANCE"
      })

    security
  end

  # Finds that listing in the open dialog, whose form then names the match.
  defp pick_match(view) do
    find_listing(view, "fernhollow")
    pick_market(view, "NASDAQ")

    assert text(view, "#security-dialog-form [role='alert'] strong") ==
             "This security already exists"
  end

  # The note's names, and what is left of its sentence without them.
  defp names_and_sentence(view) do
    note = node!(view, "#{@result} [role=status]")
    {texts(note, "bdi", sep: ""), note |> Floki.filter_out("bdi, button") |> text(sep: "")}
  end

  # User story (#920, the closing act's H8.6 finding; board
  # ux-review-2026-10-03/03-gamma-surface-repairs, G1; WCAG 2.4.3):
  # As the operator using the keyboard or a screen reader,
  # I want the focus moved to the result only when my control went with its
  # row,
  # so that an ordinary result leaves me where I was, and a vanished row does
  # not drop me on the page's start.
  #
  # Acceptance criteria:
  # - The result can take the focus without joining the tab order.
  # - An ordinary result asks for neither the focus nor to be brought into
  #   view. Where a note that does comes to rest is
  #   test/browser/security_page_test.exs.
  test "only the note of a row that is gone takes the focus", %{conn: conn} do
    kept = security!("Amblewick")
    view = open(conn, "/securities")
    assert attribute(view, @result, "tabindex") == "-1"

    act(view, kept, {:select, "quick-assign"})

    assert result_note(view) == "Asset class saved."
    refute_push_event(view, "focus-into-view", %{id: "securities-action-result"})
    assert Catalog.get_security(kept.id).asset_class == "equity"
  end
end
