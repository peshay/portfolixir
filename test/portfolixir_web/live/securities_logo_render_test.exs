defmodule PortfolixirWeb.SecuritiesLogoRenderTest do
  # A security's logo in the list and in its pane, what stands in for it, and
  # the lookup started from a row or for the whole list. The dialog that sets
  # one by hand is securities_logo_upload_test.exs; which source is asked is
  # catalog/logo_lookup_test.exs. No network: a stub answers every lookup;
  # every security is synthetic.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.LogoFixtures, only: [logo_dir!: 0, png: 0, stub_logo_lookup!: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.StubPlug,
    only: [recorded: 1, requests: 0, send_as: 3, send_json: 2, send_json: 3]

  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_request: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, node!: 2, open: 2, text: 1, text: 2]

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.LoweredHeapCap

  @result "#securities-action-result"
  @pane "#security-detail-pane .security-logo--lg"

  # Gives the security a logo from `source`; one the operator set is locked.
  defp logo!(security, source) do
    {:ok, security} =
      Catalog.put_logo_attributes(security, %{
        "logo_path" => path(security),
        "logo_source" => source,
        "logo_locked" => source == "manual"
      })

    security
  end

  defp path(security), do: "/security_logos/#{security.id}.png"

  # What stands before the name: a stored image, a flag or a letter.
  defp mark(view, selector) do
    classes = classes(view, selector)

    cond do
      "security-logo--flag" in classes -> {:flag, text(view, selector)}
      "security-logo--initial" in classes -> {:initial, text(view, selector)}
      true -> {:image, attribute(view, selector, "src")}
    end
  end

  defp in_row(security), do: "#security-row-#{security.id} .security-logo--row"

  defp look_up(view, security) do
    render_click(view, "row_action", %{"action" => "update_logo", "id" => "#{security.id}"})
  end

  # Where the lookup's answer stands and what it says, once it is there.
  defp answer(view) do
    wait_until(fn -> has_element?(view, "#{@result} .data-note") end)
    refute has_element?(view, "#{@result} .inline-result__busy")

    region = if has_element?(view, "#{@result}-alert .data-note"), do: "alert", else: "status"

    {region,
     view
     |> node!("#{@result}-#{region} .data-note__body")
     |> Floki.filter_out("button")
     |> text()}
  end

  # User story (#1334 for a bond of no country):
  # As the operator scanning the list,
  # I want a mark beside each name: its logo, for a bond without one the flag
  # of its country, for anything else its first letter,
  # so that I find a security at a glance and "XS" never reads as a country.
  test "each security stands beside its logo, its country's flag or its first letter",
       %{conn: conn} do
    stored = logo!(create_security!(name: "Meridian Global Equity ETF"), "wikipedia")

    bond = &create_security!(name: &1, isin: &2, asset_class: &3)
    german = bond.("Gravonia Federal Bond", "DEEXMPL20530", "bond")

    # Stored before a security's class was read from its name.
    unclassed =
      overwrite!(bond.("Anleihe USA 21/47", "USEXMPL21490", "bond"), asset_class: nil)

    shown = [
      {stored, {:image, path(stored)}},
      {create_security!(name: "arbolia Inc.", asset_class: "equity"), {:initial, "A"}},
      {german, {:flag, "🇩🇪"}},
      {bond.("Union of Examplia Treasury Note", "USEXMPL23215", "government_bond"), {:flag, "🇺🇸"}},
      {unclassed, {:flag, "🇺🇸"}},
      {bond.("Larkspur Supranational 2033", "XSLARKSPUR33", "bond"), {:initial, "L"}}
    ]

    list = open(conn, "/securities")
    for {security, mark} <- shown, do: assert(mark(list, in_row(security)) == mark, security.name)

    for {security, mark} <- [{stored, {:image, path(stored)}}, {german, {:flag, "🇩🇪"}}] do
      assert conn |> open("/securities/#{security.id}") |> mark(@pane) == mark,
             "#{security.name} in its pane"
    end
  end

  # User story (#933):
  # As the operator with the list open while logos are found in the
  # background, and whose logo files can be lost with their volume,
  # I want a row to change with its logo, without a reload,
  # so that the list shows a logo once it is there and never a broken image.
  #
  # Acceptance criteria:
  # - A logo stored by the background queue replaces the row's letter.
  # - Once the reconciliation finds the files gone, the letter and the flag
  #   are back, for a logo that was found and for one set by hand, whose path
  #   is kept; the pane shows the letter too.
  # - Both securities are on the list of those without a logo.
  test "a row changes when its logo is stored and when its file is gone", %{conn: conn} do
    dir = logo_dir!()
    found = create_security!(name: "Arbolia Inc.", asset_class: "equity")

    by_hand =
      logo!(
        create_security!(
          name: "Gravonia Federal Bond",
          isin: "DEEXMPL20530",
          asset_class: "bond"
        ),
        "manual"
      )

    list = open(conn, "/securities")
    assert mark(list, in_row(found)) == {:initial, "A"}
    assert mark(list, in_row(by_hand)) == {:image, path(by_hand)}

    {:ok, _stored} =
      LogoStore.download_and_store(found, "https://example.test/logo.png", :wikipedia,
        req: recorded(&send_as(&1, "image/png", png())),
        storage_dir: dir
      )

    assert mark(list, in_row(found)) == {:image, path(found)}

    File.rm!(Path.join(dir, "#{found.id}.png"))
    assert {:ok, %{marked: 2}} = LogoStore.reconcile_missing_files(storage_dir: dir)

    assert mark(list, in_row(found)) == {:initial, "A"}
    assert mark(list, in_row(by_hand)) == {:flag, "🇩🇪"}
    assert conn |> open("/securities/#{found.id}") |> mark(@pane) == {:initial, "A"}
    assert Catalog.get_security!(by_hand.id).attributes["logo_path"] == path(by_hand)

    missing = open(conn, "/securities?dq=missing_logo")
    for security <- [found, by_hand], do: assert(has_element?(missing, in_row(security)))
  end

  # User story (#566):
  # As the operator who chose "Update logo" on a row,
  # I want the page to say that it is looking, and then what came of it: a
  # note, or a problem in the region a screen reader reads at once, there
  # until I dismiss it,
  # so that I know whether the logo is new without watching the row.
  @tag :capture_log
  test "a lookup shows that it runs, then its answer until it is dismissed", %{conn: conn} do
    stub_logo_lookup!(recorded(&wikipedia/1))
    view = open(conn, "/securities")

    for {name, asset_class, answer} <- [
          {"Arbolia Inc.", "equity", {"status", "Logo updated"}},
          {"Kestrel Point AG", "equity", {"alert", "Logo lookup failed"}},
          {"Physical Bullion", "commodity", {"status", "No logo source available"}}
        ] do
      security = create_security!(name: name, asset_class: asset_class)

      assert view |> look_up(security) |> text("#{@result} .inline-result__busy") ==
               "Looking up logo…",
             name

      assert answer(view) == answer, name

      view |> element("#{@result} .inline-result__dismiss") |> render_click()
      refute has_element?(view, "#{@result} .data-note"), name
    end
  end

  # The encyclopedia knows Arbolia and its logo, and refuses to answer for
  # any other company.
  defp wikipedia(%{request_path: "/logo.png"} = conn), do: send_as(conn, "image/png", png())

  defp wikipedia(%{request_path: "/api/rest_v1/page/summary/Arbolia" <> _} = conn),
    do: send_json(conn, %{"originalimage" => %{"source" => "https://example.test/logo.png"}})

  defp wikipedia(conn), do: send_json(conn, %{}, 403)

  # User story (#941):
  # As the operator who chose "Update logo" on a row,
  # I want the busy note to end with the failure note when the lookup's task
  # is killed (the heap cap kills a task past it), and the action to work
  # again,
  # so that a killed lookup does not leave the action dead until I reload.
  test "a lookup whose task is killed ends as a failed one, and the next one runs",
       %{conn: conn} do
    # A coin no source knows: a lookup that runs reads its name in lower case
    # and answers "No logo source available" without a request, so the
    # failure can only be the kill. At 252 characters that read allocates past
    # a cap of 2 KiB, which the first lookup's task alone takes.
    coin =
      create_security!(
        name: String.duplicate("Capped Coin ", 21),
        ticker: nil,
        asset_class: "crypto"
      )

    view = open(conn, "/securities")

    # The runtime's report of the kill is captured, not asserted (#1440).
    ExUnit.CaptureLog.capture_log(fn ->
      assert LoweredHeapCap.run(2_048, fn ->
               look_up(view, coin)
               answer(view)
             end) == {"alert", "Logo lookup failed"}
    end)

    look_up(view, coin)
    assert answer(view) == {"status", "No logo source available"}
  end

  # User story (#1271):
  # As the operator who locked a security's logo by choosing it by hand,
  # I want "Update logo" in the row's menu and "Search again" in the dialog to
  # leave it alone, as the API's rediscovery does,
  # so that no click replaces a logo the API refuses to replace (ADR-0002).
  test "a locked logo is looked up neither from the row, nor the dialog, nor the API",
       %{conn: conn} do
    stub_logo_lookup!(recorded(&send_as(&1, "image/png", png())))
    security = logo!(create_security!(name: "Lanzhuo Inc.", asset_class: "equity"), "manual")
    before = Catalog.logo_status(security)
    view = open(conn, "/securities")

    look_up(view, security)
    assert answer(view) == {"status", "No logo source available"}
    view |> element("#{@result} .inline-result__dismiss") |> render_click()

    render_click(view, "row_action", %{"action" => "manage_logo", "id" => "#{security.id}"})
    view |> element("#logo-override-dialog button", "Search again") |> render_click()
    assert answer(view) == {"status", "No logo source available"}

    answer = api_request(:post, "/api/v1/securities/#{security.id}/logo/discover")
    assert %{"data" => %{"result" => "no_source"}} = json_response(answer, 200)

    assert requests() == []
    assert security.id |> Catalog.get_security!() |> Catalog.logo_status() == before
  end

  # User story (security review 2026-10-12, H39):
  # As the operator whose logo sources limit how often they are asked,
  # I want "Retry logo lookup for all" refused by the server while the page
  # shows it queued, and not only by a button that is off,
  # so that no event a client sends asks every source again. (That a retry
  # leaves a running one alone is catalog/logo_discovery_test.exs.)
  test "the lookup for the whole list is queued once", %{conn: conn} do
    create_security!(name: "Arbolia Inc.", asset_class: "equity")
    stub_logo_lookup!(recorded(&send_json(&1, %{}, 404)))
    prior = Application.fetch_env!(:portfolixir, :enable_logo_discovery)
    Application.put_env(:portfolixir, :enable_logo_discovery, true)
    on_exit(fn -> Application.put_env(:portfolixir, :enable_logo_discovery, prior) end)

    view = open(conn, "/securities?dq=missing_logo")
    view |> element("#retry-missing-logos") |> render_click()
    assert asked_by_the_queue() != []

    assert has_element?(view, "#retry-missing-logos[disabled]")

    assert answer(view) ==
             {"status", "Logo lookup queued for all securities without a logo."}

    # The button is off; a client can push its event all the same.
    render_click(view, "retry_missing_logos")
    assert asked_by_the_queue() == []
  end

  # The requests of the background queue, once it has nothing left to do. The
  # page's word to it is in its mailbox before the click returns.
  defp asked_by_the_queue do
    wait_until(fn ->
      queue = :sys.get_state(LogoDiscovery)
      :queue.is_empty(queue.queue) and not queue.scheduled?
    end)

    requests()
  end
end
