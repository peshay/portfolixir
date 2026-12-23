defmodule PortfolixirWeb.SecuritiesLogoLockedTest do
  # The Securities page's "Update logo" and "Search again" go through the
  # same locked-security check as the API's POST .../logo/discover (#1271).
  # No network: any outbound request runs into a recording Req `plug:` stub.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.LogoFixtures, only: [png: 0, stub_logo_lookup!: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3]
  import PortfolixirWeb.ConnCase, only: [api_request: 2]
  import PortfolixirWeb.PageHelpers, only: [text: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog

  setup do
    stub_logo_lookup!(recorded(&send_as(&1, "image/png", png())))

    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Lanzhuo Inc.",
        currency_code: "USD",
        provider: "manual",
        asset_class: "equity"
      })

    {:ok, locked} =
      Catalog.put_logo_attributes(Actor.owner_ui(), security, %{
        "logo_path" => "/security_logos/#{security.id}.png",
        "logo_source" => "manual",
        "logo_locked" => true
      })

    %{locked: locked}
  end

  # The lookup is a task that sends the page its answer: no read of the page.
  defp logo_answer(view) do
    wait_until(fn ->
      page = text(view)
      if not String.contains?(page, "Looking up logo…"), do: page
    end)
  end

  # User story (#1271):
  # As the operator who locked a security's logo by choosing it by hand,
  # I want "Update logo" on the Securities page to leave that logo alone,
  # as the API's rediscovery already does,
  # so that the screen and the agent get the same answer (ADR-0002) and a
  # click on the page cannot replace a logo the API refuses to replace.
  #
  # Acceptance criteria:
  # - "Update logo" and the dialog's "Search again" on a locked row make no
  #   lookup request and keep the logo's path, source and lock unchanged.
  # - The page answers "No logo source available", the note for the API's
  #   `"result": "no_source"`, which the API answers for the same row.
  test "a locked security's logo update is refused on the page as on the API",
       %{conn: conn, locked: locked} do
    before = Catalog.logo_status(locked)
    {:ok, view, _html} = live(conn, "/securities")
    update = %{"action" => "update_logo", "id" => Integer.to_string(locked.id)}

    render_hook(view, "row_action", update)
    assert logo_answer(view) =~ "No logo source available"

    render_click(view, "row_action", %{"action" => "manage_logo", "id" => "#{locked.id}"})
    render_hook(view, "row_action", update)
    assert logo_answer(view) =~ "No logo source available"

    assert requests() == []
    assert Catalog.logo_status(Catalog.get_security(locked.id)) == before

    answer = api_request(:post, "/api/v1/securities/#{locked.id}/logo/discover")
    assert %{"data" => %{"result" => "no_source"}} = json_response(answer, 200)
    assert Catalog.logo_status(Catalog.get_security(locked.id)) == before
  end
end
