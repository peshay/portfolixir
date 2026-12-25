defmodule PortfolixirWeb.ApiV1VersionTest do
  # FR-55 (#1429): GET /api/v1/version, the version the running instance was
  # built from. That reading it asks nothing of the network (plan D-8) is
  # held for all of lib/ by test/invariants/scope_b2_outbound_chokepoint_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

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
  test "answers the compiled version" do
    data = api_data("/api/v1/version")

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
