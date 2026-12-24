defmodule PortfolixirWeb.ApiV1VersionTest do
  # FR-55 (#1429): GET /api/v1/version, the version the running instance was
  # built from. That reading it asks nothing of the network (plan D-8) is
  # held for all of lib/ by test/invariants/scope_b2_outbound_chokepoint_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  alias Portfolixir.BuildVersion

  # User story:
  # As the agent the operator runs,
  # I want one small read that names the version this instance was built
  # from, its kind and the link that explains it,
  # so that I know which release I am talking to without asking the
  # operator.
  #
  # Acceptance criteria:
  # - GET /api/v1/version answers the compiled version as BuildVersion.json/1
  #   gives it: kind, value, url, tag, branch, commit, date, source and a note.
  test "answers the compiled version", %{conn: conn} do
    data =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/version")
      |> json_response(200)
      |> Map.fetch!("data")

    expected =
      BuildVersion.current()
      |> BuildVersion.json()
      |> Jason.encode!()
      |> Jason.decode!()

    assert data == expected
    assert data["kind"] in ["release", "build", "unknown"]

    for key <- ~w(kind value url tag branch commit date source version_note) do
      assert Map.has_key?(data, key), key
    end
  end
end
