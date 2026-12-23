defmodule PortfolixirWeb.LiveSocketOriginTest do
  # Which origins a release and development accept is release_config_test.exs's
  # and dev_endpoint_configuration_test.exs's subject.
  use PortfolixirWeb.ConnCase, async: true

  import ExUnit.CaptureLog

  # User story (#1006, Sprint 18 Lane M, the closing act's review round):
  # As an operator whose browser also has other sites open,
  # I want the LiveView socket to refuse a handshake from a foreign origin,
  # so that another page cannot open a socket under my session and read what
  # my screens show.
  #
  # Acceptance criteria:
  # - A websocket handshake whose Origin is not the instance's own is refused
  #   with 403. The socket inherits the endpoint's check_origin; an override
  #   on the socket line turns this red. sobelow's Config.CSWH check cannot
  #   see that override behind its fingerprint skip (.sobelow-skips).
  test "the LiveView socket refuses a handshake from a foreign origin", %{conn: conn} do
    log =
      capture_log(fn ->
        conn =
          conn
          |> put_req_header("origin", "https://foreign.example")
          |> get("/live/websocket")

        assert conn.status == 403
      end)

    assert log =~ "Could not check origin"
    assert log =~ "https://foreign.example"
  end
end
