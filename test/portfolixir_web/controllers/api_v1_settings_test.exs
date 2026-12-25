defmodule PortfolixirWeb.ApiV1SettingsTest do
  # Not async: a test names a token of its own in the app's configuration.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.WorldFixtures, only: [view!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 2, api_request: 3]

  alias Portfolixir.Actor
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
  # - Setting and clearing are each journaled under the name of the token that
  #   asked (security review 2026-10-12, H61), so that a switch of the scope
  #   the Wealth page and the dashboard open on is attributable.
  test "reads, sets and clears the default view, each write under its token" do
    token = String.duplicate("a", 40)
    previous = Application.get_env(:portfolixir, :api_tokens)
    Application.put_env(:portfolixir, :api_tokens, [{"mcp", token}])
    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, previous) end)

    conn = api_conn(build_conn(), token)
    read = fn -> conn |> get(@path) |> json_response(200) end
    put! = &(conn |> put(@path, Jason.encode!(%{view_id: &1})) |> json_response(200))

    view = view!("Mine", :all)
    everything = %{"data" => %{"view_id" => nil, "view" => nil}}
    mine = %{"data" => %{"view_id" => view.id, "view" => %{"id" => view.id, "name" => view.name}}}

    assert read.() == everything

    for {view_id, answer} <- [{view.id, mine}, {nil, everything}] do
      assert {view_id, put!.(view_id)} == {view_id, answer}
      assert {view_id, Settings.default_view_id(), read.()} == {view_id, view_id, answer}
    end

    assert [cleared, set] = Journal.list_entries(resource_type: "setting")
    assert {set.actor_type, set.actor_label} == {:api_token_rw, "mcp"}
    assert set.after["value"] == to_string(view.id)
    assert cleared.operation == :delete
    assert {cleared.actor_type, cleared.actor_label} == {:api_token_rw, "mcp"}
  end

  # Acceptance criteria:
  # - PUT with an unknown view id answers 404, with a malformed one or none
  #   422, and the view that was set stays the default.
  test "an unknown, a malformed and a missing view id leave the default as it was" do
    view = view!("Mine", :all)
    :ok = Settings.set_default_view(Actor.owner_ui(), view.id)

    for {body, status} <- [
          {%{view_id: view.id + 1_000_000}, 404},
          {%{view_id: "not-a-number"}, 422},
          {%{}, 422}
        ] do
      assert :put |> api_request(@path, body) |> json_response(status)
      assert {body, Settings.default_view_id()} == {body, view.id}
    end
  end
end
