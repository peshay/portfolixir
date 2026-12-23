defmodule PortfolixirWeb.SecuritiesVanishedRowTest do
  # Sprint 18 pick H8.6 = A (#920; board ux-design-2026-10-02/08-dialogs-copy):
  # a row action that finds its security gone — deleted or merged away over
  # the API, MCP or another tab — reloads the list, drops a detail pane on the
  # vanished security, and says in one note why the row went. A merge names
  # and links the survivor. The API and MCP are unchanged.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [put_quotes!: 2]
  import PortfolixirWeb.PageHelpers, only: [node!: 2, open: 2, text: 2, texts: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Lifecycle

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  defp german(conn),
    do:
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

  defp security!(name, isin) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        isin: isin,
        currency_code: "EUR",
        asset_class: "etf"
      })

    security
  end

  # No stored class and none to infer from the name, so its row offers the
  # asset-class select.
  defp unclassified!(name, isin \\ nil) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{name: name, isin: isin, currency_code: "EUR"})

    security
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
            {:ok, _} = Catalog.delete_security(agent(), security)
          end
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp merge!(source, target) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_security(agent(), source.id, target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: false,
        identity_choice: "keep_target_isin"
      })
  end

  defp open_menu(view, security) do
    view
    |> element(
      ~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{security.id}"])
    )
    |> render_click()
  end

  defp click(view, security, action) do
    view
    |> element(~s(#row-menu-#{security.id} button[phx-value-action="#{action}"]))
    |> render_click()
  end

  defp note_text(view) do
    view
    |> element("#securities-action-result [role=status]")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.split()
    |> Enum.join(" ")
  end

  defp row?(view, security),
    do: has_element?(view, ~s(#securities-table tr[phx-value-id="#{security.id}"]))

  # User story (#920; pick H8.6 = A, board 08-dialogs-copy):
  # As the operator acting on a row whose security another writer merged
  # away or deleted since the list loaded,
  # I want the list reloaded with one note saying why the row went,
  # so that a click on Edit, Retire or Merge into… does not silently do
  # nothing, and a vanished row does not read as a lost click.
  #
  # Acceptance criteria:
  # - Edit on a merged-away row reloads the list without the row and shows
  #   a note: "“Meridian Global Equity ETF · XS0000300029” was merged into
  #   Meridian Global Equity ETF · XS0000300011 meanwhile; the list is
  #   reloaded." — the names as the stale list told the twins apart, the
  #   survivor a link to its detail, each name in <bdi>.
  # - Retire on a deleted row reloads the list without it: "“Helios Solar
  #   Systems SE” was deleted meanwhile; the list is reloaded."
  # - No dialog opens for the vanished security.
  test "a row action on a vanished security reloads the list and says why", %{conn: conn} do
    target = security!("Meridian Global Equity ETF", "XS0000300011")
    source = security!("Meridian Global Equity ETF", "XS0000300029")
    helios = security!("Helios Solar Systems SE", nil)

    {:ok, view, _html} = live(conn, "/securities")

    open_menu(view, source)
    merge!(source, target)
    click(view, source, "edit")

    refute row?(view, source)
    assert row?(view, target)
    refute has_element?(view, "#security-form-dialog")

    assert note_text(view) =~
             "“Meridian Global Equity ETF · XS0000300029” was merged into Meridian Global Equity ETF · XS0000300011 meanwhile; the list is reloaded."

    assert has_element?(
             view,
             ~s(#securities-action-result a[href^="/securities/#{target.id}"] bdi),
             "Meridian Global Equity ETF · XS0000300011"
           )

    open_menu(view, helios)
    {:ok, _} = Catalog.delete_security(agent(), helios)
    click(view, helios, "retire")

    refute row?(view, helios)

    assert note_text(view) =~
             "“Helios Solar Systems SE” was deleted meanwhile; the list is reloaded."
  end

  # User story (#920, the closing act's H8.6 finding; board
  # ux-review-2026-10-03/03-gamma-surface-repairs, G1):
  # As the operator using the keyboard or a screen reader on a row whose
  # security vanished,
  # I want the note brought into view and the focus put on it,
  # so that I read why the row went instead of losing the focus to the page
  # with the note 1142 px above the window (WCAG 2.4.3).
  #
  # Acceptance criteria:
  # - The result slot can take the focus without joining the tab order:
  #   `#securities-action-result[tabindex="-1"]`.
  # - The vanished-row path asks the page to bring the slot into view and
  #   focus it (`focus-into-view`, the slot's id); the page's listener
  #   scrolls it to the top of the window, below the sticky top bar
  #   (`scroll-margin-top`), and focuses it without scrolling again — never
  #   `<body>`.
  # - An ordinary result does not move the focus: its control is still on
  #   the page.
  test "the vanished row's note is brought into view and takes the focus", %{conn: conn} do
    helios = security!("Helios Solar Systems SE", nil)
    other = security!("Nordic Timber Holdings AB", nil)

    {:ok, view, _html} = live(conn, "/securities")
    assert has_element?(view, ~s(#securities-action-result[tabindex="-1"]))

    open_menu(view, other)
    click(view, other, "retire")
    refute_push_event(view, "focus-into-view", %{id: "securities-action-result"})

    open_menu(view, helios)
    {:ok, _} = Catalog.delete_security(agent(), helios)
    click(view, helios, "retire")

    assert_push_event(view, "focus-into-view", %{id: "securities-action-result"})
    assert note_text(view) =~ "“Helios Solar Systems SE” was deleted meanwhile"

    layout = File.read!("lib/portfolixir_web/layout_view.ex")
    [_, listener] = String.split(layout, ~s{"phx:focus-into-view"}, parts: 2)
    listener = listener |> String.split("\n            });\n", parts: 2) |> hd()
    assert listener =~ ~s[scrollIntoView({ block: "start" })]
    assert listener =~ "focus({ preventScroll: true })"

    css = File.read!("priv/static/app.css")

    assert css =~
             ~r/\n#securities-action-result \{\s*scroll-margin-top: calc\(var\(--topbar-height\) \+ var\(--space-3\)\);/

    assert css =~
             ~r/\n#securities-action-result:focus-visible \{\s*outline: 2px solid var\(--color-accent\);/
  end

  # Acceptance criteria:
  # - A detail pane open on the security that vanished closes with the
  #   reload (the URL drops its id) and the note stays.
  # - The delete's own "not found" branch says the same.
  # - The note reads in German.
  test "the detail pane on the vanished security closes, and the note reads in German",
       %{conn: conn} do
    helios = security!("Helios Solar Systems SE", nil)
    other = security!("Nordic Timber Holdings AB", nil)

    {:ok, view, _html} = live(german(conn), "/securities/#{helios.id}")
    assert has_element?(view, "[data-role='overview-basis']")

    open_menu(view, helios)
    {:ok, _} = Catalog.delete_security(agent(), helios)
    click(view, helios, "delete")

    assert_patch(view, "/securities")
    refute has_element?(view, "[data-role='overview-basis']")

    assert note_text(view) =~
             "„Helios Solar Systems SE“ wurde inzwischen gelöscht; die Liste ist neu geladen."

    assert row?(view, other)
  end

  # User story (#920; pick H8.6 = A, with #918's "Cannot delete"):
  # As the operator taking "Cannot delete"'s way out on a security another
  # writer merged away while the dialog stood open,
  # I want the dialog to close and the note to say where the security went,
  # so that "Merge into…" does not open a merge for a row that is gone.
  #
  # Acceptance criteria:
  # - "Merge into…" in "Cannot delete" on a security merged away meanwhile
  #   closes the dialog, opens no merge dialog, drops the row, and the note
  #   names the survivor and links it.
  test "Cannot delete's way out on a security merged away meanwhile closes and says why",
       %{conn: conn} do
    target = security!("Meridian Global Equity ETF", "XS0000300011")
    source = security!("Meridian Global Equity ETF", "XS0000300029")
    put_quotes!(source, [{~D[2026-01-05], "100"}, {~D[2026-01-06], "101"}])

    {:ok, view, _html} = live(conn, "/securities")

    open_menu(view, source)
    click(view, source, "delete")
    assert has_element?(view, "#delete-blocked-dialog [data-role='delete-blocked-merge']")

    merge!(source, target)

    view
    |> element("#delete-blocked-dialog [data-role='delete-blocked-merge']")
    |> render_click()

    refute has_element?(view, "#delete-blocked-dialog")
    refute has_element?(view, "#security-merge-dialog")
    refute row?(view, source)

    assert note_text(view) =~
             "“Meridian Global Equity ETF · XS0000300029” was merged into Meridian Global Equity ETF · XS0000300011 meanwhile; the list is reloaded."

    assert has_element?(view, ~s(#securities-action-result a[href^="/securities/#{target.id}"]))
  end

  # User story (#920; pick H8.6 = A):
  # As the operator acting on a row that was merged into a security created
  # after the list loaded,
  # I want the note to name that survivor all the same,
  # so that the link leads somewhere I can recognise.
  #
  # Acceptance criteria:
  # - The survivor, absent from the list the page showed, is named by its
  #   stored name and linked to its detail.
  test "a survivor the list did not show yet is named from the catalog", %{conn: conn} do
    source = security!("Halvorsen Shipping Bond 2031", "XS0000300029")

    {:ok, view, _html} = live(conn, "/securities")

    survivor = security!("Halvorsen Shipping Bond 2031 (EUR)", "XS0000300011")
    open_menu(view, source)
    merge!(source, survivor)
    click(view, source, "edit")

    refute row?(view, source)
    assert row?(view, survivor)

    assert note_text(view) =~
             "“Halvorsen Shipping Bond 2031” was merged into Halvorsen Shipping Bond 2031 (EUR) meanwhile; the list is reloaded."

    assert has_element?(
             view,
             ~s(#securities-action-result a[href^="/securities/#{survivor.id}"] bdi),
             "Halvorsen Shipping Bond 2031 (EUR)"
           )
  end

  # User story:
  # As the operator picking an asset class in the row of a security another
  # writer deleted or merged away since the list loaded,
  # I want the list reloaded with one note saying why the row went,
  # so that I do not take a class for stored that nothing holds.
  #
  # Acceptance criteria:
  # - On a deleted security, the table's select drops the row and the note
  #   says "“Tarnowbrook” was deleted meanwhile; the list is reloaded.";
  #   the note is brought into view and takes the focus.
  # - On a merged-away security, the phone row's select drops the row and the
  #   note names the survivor and links it; the survivor keeps its class.
  # - The select on a row whose security is still there saves as before.
  test "picking an asset class on a vanished security reloads the list and says why",
       %{conn: conn} do
    deleted = unclassified!("Tarnowbrook")
    source = unclassified!("Ferrumfield", "XS0000300029")
    kept = unclassified!("Amblewick")
    survivor = security!("Ferrumfield Holdings", "XS0000300011")

    {:ok, view, _html} = live(conn, "/securities")

    {:ok, _} = Catalog.delete_security(agent(), deleted)
    view |> form("#quick-assign-#{deleted.id}", asset_class: "equity") |> render_change()

    refute row?(view, deleted), "the row of the deleted security stays"

    assert note_text(view) =~ "“Tarnowbrook” was deleted meanwhile; the list is reloaded."
    assert_push_event(view, "focus-into-view", %{id: "securities-action-result"})

    merge!(source, survivor)
    view |> form("#phone-quick-assign-#{source.id}", asset_class: "equity") |> render_change()

    refute row?(view, source)

    assert note_text(view) =~
             "“Ferrumfield” was merged into Ferrumfield Holdings meanwhile; the list is reloaded."

    assert has_element?(view, ~s(#securities-action-result a[href^="/securities/#{survivor.id}"]))
    assert Catalog.get_security(survivor.id).asset_class == "etf"

    view |> form("#quick-assign-#{kept.id}", asset_class: "equity") |> render_change()

    assert row?(view, kept)
    assert note_text(view) =~ "Asset class saved."
    assert Catalog.get_security(kept.id).asset_class == "equity"
  end

  # Acceptance criteria:
  # - A security deleted after the action read it and before it wrote is gone
  #   all the same: every action of the row that writes to the security drops
  #   the row and says so, as the delete's own "not found" does.
  for {name, action} <- [
        {"the asset-class select", "asset class"},
        {"Retire", "retire"},
        {"the benchmark flag", "benchmark"}
      ] do
    test "#{name} on a security deleted under its write drops the row and says why",
         %{conn: conn} do
      security = unclassified!("Tarnowbrook")
      {:ok, view, _html} = live(conn, "/securities")

      case unquote(action) do
        "asset class" ->
          delete_after_next_read(view, security)
          view |> form("#quick-assign-#{security.id}", asset_class: "equity") |> render_change()

        action ->
          open_menu(view, security)
          delete_after_next_read(view, security)
          click(view, security, action)
      end

      assert note_text(view) =~ "“Tarnowbrook” was deleted meanwhile; the list is reloaded."
      refute row?(view, security)
    end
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
            {"Helios", "XS0000300029"},
            {"Meridian", "XS0000300011"},
            {"Nordic", nil}
          ] do
        overwrite!(security!(name, isin), name: name <> " \u202EDNUF")
      end

    view = open(conn, "/securities")

    open_menu(view, merged)
    merge!(merged, survivor)
    click(view, merged, "edit")

    assert names_and_sentence(view) ==
             {[merged.name, survivor.name],
              "Note “” was merged into meanwhile; the list is reloaded."}

    open_menu(view, deleted)
    {:ok, _} = Catalog.delete_security(agent(), deleted)
    click(view, deleted, "retire")

    assert names_and_sentence(view) ==
             {[deleted.name], "Note “” was deleted meanwhile; the list is reloaded."}
  end

  # The note's names, and what is left of its sentence without them.
  defp names_and_sentence(view) do
    note = node!(view, "#securities-action-result [role=status]")
    {texts(note, "bdi", sep: ""), note |> Floki.filter_out("bdi, button") |> text(sep: "")}
  end
end
