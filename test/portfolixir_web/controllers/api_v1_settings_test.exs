defmodule PortfolixirWeb.ApiV1SettingsTest do
  use PortfolixirWeb.ConnCase

  import PortfolixirWeb.ConnCase, only: [api_conn: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Journal
  alias Portfolixir.Settings

  @path "/api/v1/settings/default_view"

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want to read and set the default view preference,
  # so that the daily-check-in scope is scriptable and visible outside the UI
  # (ADR-0024: the default view steers the Wealth page and dashboard).
  #
  # Acceptance criteria:
  # - GET returns the current default: view_id null when unset (Everything),
  #   otherwise the id plus the view's id/name echo.
  # - PUT with a live view id persists it; PUT with view_id null clears back
  #   to Everything. No financial decimals are involved (n/a).
  # - PUT with an unknown view id returns 404 and changes nothing.
  # - PUT with a malformed view_id returns 422.
  # - Both routes require the bearer token.
  # - Setting and clearing are each journaled under the name of the token that
  #   asked (security review 2026-10-12, H61), so that a switch of the scope
  #   the Wealth page and the dashboard open on is attributable.
  test "reads, sets and clears the default view, each write under its token" do
    token = String.duplicate("a", 40)
    previous = Application.get_env(:portfolixir, :api_tokens)
    Application.put_env(:portfolixir, :api_tokens, [{"mcp", token}])
    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, previous) end)

    conn = api_conn(build_conn(), token)
    put! = &(conn |> put(@path, Jason.encode!(%{view_id: &1})) |> json_response(200))
    everything = %{"data" => %{"view_id" => nil, "view" => nil}}

    assert conn |> get(@path) |> json_response(200) == everything

    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Mine"})

    assert %{"data" => %{"view_id" => view_id, "view" => %{"name" => "Mine"}}} = put!.(view.id)
    assert view_id == view.id
    assert Settings.default_view_id() == view.id

    assert put!.(nil) == everything
    assert Settings.default_view_id() == nil

    assert [cleared, set] = Journal.list_entries(resource_type: "setting")
    assert {set.actor_type, set.actor_label} == {:api_token_rw, "mcp"}
    assert set.after["value"] == to_string(view.id)
    assert cleared.operation == :delete
    assert {cleared.actor_type, cleared.actor_label} == {:api_token_rw, "mcp"}
  end

  test "rejects unknown and malformed view ids" do
    for {view_id, status} <- [{999_999, 404}, {"not-a-number", 422}] do
      assert :put |> api_request(@path, %{view_id: view_id}) |> json_response(status)
      assert Settings.default_view_id() == nil
    end
  end

  test "requires the bearer token", %{conn: conn} do
    assert conn
           |> put_req_header("accept", "application/json")
           |> get(@path)
           |> json_response(401)
  end
end
