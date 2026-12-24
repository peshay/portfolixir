defmodule PortfolixirWeb.SecuritiesLogoUploadTest do
  # "Manage logo": the dialog that says where a security's logo comes from,
  # takes an image from the operator's own machine and removes a logo. What
  # the store takes and refuses is catalog/logo_store_test.exs. No network:
  # a request that left would run into the recording stub; every security and
  # file is synthetic.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.LogoFixtures, only: [png: 0, stub_logo_lookup!: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Journal
  alias PortfolixirWeb.Securities.LogoOverrideDialog

  @dialog "#logo-override-dialog"
  @form "#logo-upload-form"
  @file_input "#{@form} input[type='file']"
  @save "#{@form} button[type='submit']"
  @clear "#{@form} button[data-role='clear-logo-file']"
  @remove "#{@dialog} button[phx-click='remove_logo_override']"
  @refusal "#logo-upload-error.field-error"

  setup do
    dir = stub_logo_lookup!(recorded(&send_as(&1, "text/html", "<html></html>")))
    %{dir: dir, security: create_security!(name: "Synthetic Holding AG", asset_class: "equity")}
  end

  defp manage(view, security) do
    render_click(view, "row_action", %{"action" => "manage_logo", "id" => "#{security.id}"})
    view
  end

  defp choose(view, name, content, type) do
    view
    |> file_input(@form, :logo, [%{name: name, content: content, type: type}])
    |> render_upload(name)
  end

  defp save(view), do: view |> element(@form) |> render_submit()

  defp status(security), do: security.id |> Catalog.get_security!() |> Catalog.logo_status()

  # User story (security review 2026-10-12, H38; board 01 of
  # ux-design-2026-10-27):
  # As the operator setting a logo no lookup found,
  # I want to choose an image, see its name before it is stored, read under
  # the chooser why a file is refused, and take the logo away again,
  # so that I store the image I meant and a wrong logo does not stay.
  #
  # Acceptance criteria:
  # - Nothing chosen: the file input is named "Image file", the types and the
  #   size named are the store's own, "Save logo" is off.
  # - A refused file is a field error of the input, "Save logo" is off, and
  #   nothing is stored; "Remove the selection" takes both away.
  # - A saved image is a manual logo no lookup replaces, and stands in the
  #   row.
  # - "Remove logo" leaves the security without one, for good.
  # - The journal names the operator for both, and nothing beside them.
  test "an image is chosen, refused with its reason, stored, and removed again",
       %{conn: conn, security: security, dir: dir} do
    row = "#security-row-#{security.id} .security-logo--row"
    view = conn |> open("/securities") |> manage(security)

    input = attribute(view, @file_input, "id")
    assert texts(view, ~s(#{@form} label[for="#{input}"])) == ["Image file", "Choose image…"]

    assert text(view, "#logo-upload-help") ==
             "PNG, JPEG or WebP, at most 256 KB. The image is stored on this instance; discovery does not overwrite it."

    assert LogoStore.upload_max_bytes() == 256 * 1024

    assert view |> attribute(@file_input, "accept") |> String.split(",") |> Enum.sort() ==
             Enum.sort(LogoStore.upload_accept())

    assert has_element?(view, "#{@save}[disabled]")
    refute has_element?(view, "#{@form} .logo-override__chosen")

    for {file, content, type, refusal} <- [
          {"arbolia-banner.png", png() <> :binary.copy(<<0>>, 300 * 1024), "image/png",
           "File too large."},
          {"arbolia.gif", "GIF89a", "image/gif", "File type not accepted."},
          # Its type passes; the store reads its bytes once it is saved.
          {"not-an-image.png", "GIF89a, not a PNG", "image/png",
           "The file is not a readable image."}
        ] do
      choose(view, file, content, type)
      if has_element?(view, "#{@save}:not([disabled])"), do: save(view)

      assert text(view, @refusal) == refusal, file
      assert attribute(view, @file_input, "aria-invalid") == "true", file

      assert attribute(view, @file_input, "aria-describedby") ==
               "logo-upload-help logo-upload-error",
             file

      assert has_element?(view, "#{@save}[disabled]"), file
      assert File.ls!(dir) == [], file

      view |> element(@clear) |> render_click()
      refute has_element?(view, @refusal), file
    end

    choose(view, "arbolia-logo.png", png(), "image/png")
    assert text(view, "#{@form} .logo-override__file") == "arbolia-logo.png 1 KB"
    assert attribute(view, @clear, "aria-label") == "Remove the selection"

    save(view)
    refute has_element?(view, @dialog)
    assert has_element?(view, "#securities-action-result-status", "Logo updated")
    assert attribute(view, row, "src") == "/security_logos/#{security.id}.png"
    assert %{has_logo: true, locked: true, source: "manual"} = status(security)
    assert File.read!(Path.join(dir, "#{security.id}.png")) == png()

    view |> manage(security) |> element(@remove) |> render_click()
    refute has_element?(view, @dialog)
    assert has_element?(view, "#securities-action-result-status", "Logo removed")
    assert text(view, row) == "S"
    assert %{has_logo: false, locked: true} = status(security)
    assert requests() == []

    entries =
      Journal.list_entries(
        resource_type: "security",
        resource_id: "#{security.id}",
        operation: :update
      )

    assert for(e <- entries, do: {e.actor_type, e.after["attributes"]["logo_source"]}) ==
             [{:owner_ui, nil}, {:owner_ui, "manual"}]
  end

  # User story (security review 2026-10-12, H38):
  # As the operator of a server that others can reach,
  # I want the dialog to take a file and no address,
  # so that nothing typed into the page makes the server ask a host of the
  # typist's choosing.
  test "the dialog has no field for an address, and one sent to the page is not fetched",
       %{conn: conn, security: security} do
    view = conn |> open("/securities") |> manage(security)
    refute has_element?(view, "#{@dialog} input:not([type='file'])")

    render_click(view, "save_logo_url", %{
      "logo" => %{"url" => "https://collector.example/ui.png"}
    })

    assert requests() == []
    refute status(security).has_logo
  end

  # User story (#933, board mockups/ux-design-2026-10-04/
  # 07b-logo-dialog-missing-file; board 01 of ux-design-2026-10-27):
  # As the operator opening "Manage logo", perhaps after the logo files were
  # lost,
  # I want one sentence on the state of this security's logo, "Remove logo"
  # wherever there is one to remove, and nothing chosen beforehand,
  # so that the dialog never tells me that a logo is set, or that I chose
  # none, for a logo I lost, and I can set it again.
  test "the dialog names the state of the logo and leaves the way back open",
       %{conn: conn, security: none_found, dir: dir} do
    logo! = fn name, source ->
      security = create_security!(name: name, asset_class: "equity")

      {:ok, security} =
        Catalog.put_logo_attributes(security, %{
          "logo_path" => "/security_logos/#{security.id}.png",
          "logo_source" => source,
          "logo_locked" => source == "manual"
        })

      security
    end

    lost = logo!.("Lanzhuo", "manual")
    by_hand = logo!.("Meridian", "manual")
    found = logo!.("Kestrel", "companieslogo")
    for security <- [by_hand, found], do: File.write!(Path.join(dir, "#{security.id}.png"), png())

    refused = create_security!(name: "Nordwind", asset_class: "equity")
    {:ok, _} = LogoStore.remove_logo(Actor.owner_ui(), refused, storage_dir: dir)

    assert {:ok, %{marked: 1}} = LogoStore.reconcile_missing_files(storage_dir: dir)
    view = open(conn, "/securities")

    for {security, state, removable?} <- [
          {none_found, "No logo found yet.", true},
          {found, "Current logo source: found automatically", true},
          {by_hand, "A manual logo is set (discovery will not overwrite it).", true},
          {refused, "This security is set to have no logo.", false},
          {lost, "The stored logo file is missing. Upload the image again, or remove the logo.",
           true}
        ] do
      manage(view, security)
      assert texts(view, "#{@dialog} .modal-body > p") == [security.name, state]
      assert has_element?(view, "#{@remove}:not([disabled])") == removable?, state
      refute has_element?(view, "#{@form} .logo-override__chosen"), state
    end

    choose(view, "lanzhuo.png", png(), "image/png")
    save(view)
    assert %{has_logo: true, file_missing: false} = status(lost)
  end

  # User story (PRD NFR-7):
  # As the operator who reads the app in German,
  # I want the dialog's words in German,
  # so that I read one language.
  test "the German dialog", %{conn: conn, security: security} do
    view = conn |> german() |> open("/securities") |> manage(security)

    assert texts(view, "#{@form} label") == ["Bilddatei", "Bild wählen…"]
    assert text(view, "#logo-upload-help") =~ "PNG, JPEG oder WebP, höchstens 256 KB."
    assert text(view, @save) == "Logo speichern"
  end

  # User story (board 01 of ux-design-2026-10-27, found while drawing 1;
  # EXPERIENCE.md → Amendment 2026-09-12 → Voice and Tone):
  # As the operator reading where a logo came from,
  # I want words for every source the store can write,
  # so that no adapter's stored name reaches the sentence.
  test "every source of a logo has words, never its stored name" do
    sources =
      :portfolixir
      |> Application.fetch_env!(LogoStore)
      |> Keyword.fetch!(:allowed_hosts)
      |> Map.keys()
      |> Enum.map(&Atom.to_string/1)

    assert "manual" in sources

    for {locale, by_hand, found} <- [
          {"en", "manually uploaded", "found automatically"},
          {"de", "manuell hochgeladen", "automatisch gefunden"}
        ],
        source <- [nil | sources] do
      expected = if source == "manual", do: by_hand, else: found

      Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
        assert LogoOverrideDialog.source_label(source) == expected, "#{source} in #{locale}"
      end)
    end
  end
end
