defmodule PortfolixirWeb.LiveSocketOriginTest do
  # Which origins a release and development accept, and what each signs with,
  # is release_config_test.exs's and dev_config_test.exs's subject.
  #
  # async: false -- it changes the running endpoint's configuration and the UI
  # password.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import PortfolixirWeb.PageHelpers, only: [attribute: 3]

  alias Phoenix.LiveView.Debug
  alias Portfolixir.BootConfig
  alias PortfolixirWeb.WebSocketClient

  @moduletag :sweep

  # The name of a page that has its own name lead to this machine.
  @foreign "rebind.attacker.example"

  # The page the server signed the session for.
  @portfolios %{
    view: PortfolixirWeb.PortfolioAccountsLive,
    live_session: :browser,
    path: "/portfolios"
  }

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

  # User story (security review 2026-10-12, K18; 2026-11, N-01):
  # As an operator who runs Portfolixir from source,
  # I want the live socket to refuse a page of a foreign name, and behind a UI
  # password a session that did not log in,
  # so that a website I open cannot read or write my records through that
  # socket, even with a session signed by the server's own key.
  #
  # Acceptance criteria:
  # - Under the origins config/dev.exs sets, the handshake is refused.
  # - With the origin check open, the page is refused at its mount once a UI
  #   password is set, whichever live page of the router it asks for. Without
  #   one it opens: what is refused is a session the server otherwise takes.
  describe "a page of a foreign name with a session the server signed" do
    setup %{conn: conn} do
      origins = @endpoint.config(:check_origin)
      password = Application.get_env(:portfolixir, :ui_password)

      on_exit(fn ->
        accept_origins(origins)
        Application.put_env(:portfolixir, :ui_password, password)
      end)

      server =
        PortfolixirWeb.TestListener.start!(
          {Bandit,
           plug: @endpoint, scheme: :http, ip: {127, 0, 0, 1}, port: 0, startup_log: false}
        )

      # Signed for a visitor who never logged in.
      Application.put_env(:portfolixir, :ui_password, nil)
      %{server: server, page: get(conn, @portfolios.path)}
    end

    test "is refused at the handshake under development's origins", context do
      hosts = %{"PHX_HOST" => nil, "PORTFOLIXIR_ALLOWED_HOSTS" => nil}
      accept_origins(BootConfig.source_run!(hosts)[@endpoint][:check_origin])

      log = capture_log(fn -> assert open_page(context) == {403, nil} end)

      assert log =~ "Could not check origin"
      assert log =~ @foreign
    end

    test "is refused at the mount by the UI password alone", context do
      accept_origins(false)

      assert {101, %{"status" => "ok"}} = open_page(context)

      Application.put_env(:portfolixir, :ui_password, "synthetic-operator-password")

      assert {101, %{"status" => "error", "response" => %{"redirect" => %{"to" => "/login"}}}} =
               open_page(context)
    end

    test "is refused at the mount of every live page of the router", context do
      accept_origins(false)
      Application.put_env(:portfolixir, :ui_password, "synthetic-operator-password")

      pages = live_pages()
      assert @portfolios in pages

      opened =
        for page <- pages,
            answer = open_page(context, page),
            not to_login?(answer),
            do: {page.path, answer}

      assert opened == []
    end
  end

  defp to_login?({101, %{"status" => "error", "response" => response}}),
    do: get_in(response, ["redirect", "to"]) == "/login"

  defp to_login?(_opened), do: false

  # Every live page of the router: its view, the live session that serves it
  # and its path, the parameters filled in.
  defp live_pages do
    for %{metadata: %{phoenix_live_view: {view, _action, _opts, live_session}}} = route <-
          Phoenix.Router.routes(PortfolixirWeb.Router) do
      path = String.replace(route.path, ~r/:\w+/, "1")
      %{view: view, live_session: live_session.name, path: path}
    end
  end

  # The one setting of the running endpoint: `config_change/2` would drop every
  # default the application's configuration does not name.
  defp accept_origins(origins) do
    :ets.insert(@endpoint, {:check_origin, origins})
    Phoenix.Config.clear_cache(@endpoint)
  end

  # What the foreign page's script sends: the handshake with its own name in
  # Host and Origin, then the join of the `live` page. The handshake's status
  # and the answer to the join.
  defp open_page(%{server: server, page: page}, live \\ @portfolios) do
    html = html_response(page, 200)
    csrf_token = attribute(html, "meta[name=csrf-token]", "content")

    {status, sock} =
      WebSocketClient.open!(
        server,
        "/live/websocket?" <> URI.encode_query(_csrf_token: csrf_token, vsn: "2.0.0"),
        [
          {"host", @foreign},
          {"origin", "http://#{@foreign}"},
          {"cookie", "_portfolixir_key=" <> page.resp_cookies["_portfolixir_key"].value}
        ]
      )

    reply = if status == 101, do: join(sock, html, csrf_token, live)
    :gen_tcp.close(sock)
    {status, reply}
  end

  defp join(sock, html, csrf_token, live) do
    message = %{
      "url" => "http://#{@foreign}#{live.path}",
      "params" => %{"_csrf_token" => csrf_token, "_mounts" => 0},
      "session" => html |> attribute("[data-phx-main]", "data-phx-session") |> signed_for(live),
      "static" => attribute(html, "[data-phx-main]", "data-phx-static")
    }

    topic = "lv:" <> attribute(html, "[data-phx-main]", "id")
    frame = WebSocketClient.frame(Jason.encode!(["1", "1", topic, "phx_join", message]))
    :ok = :gen_tcp.send(sock, frame)
    {:ok, 1, text} = WebSocketClient.receive_frame(sock)
    ["1", "1", ^topic, "phx_reply", reply] = Jason.decode!(text)

    # The page runs under the endpoint: gone before the test's database is.
    pages = for %{pid: pid, topic: ^topic} <- Debug.list_liveviews(), do: Process.monitor(pid)
    :gen_tcp.close(sock)
    for page <- pages, do: assert_receive({:DOWN, ^page, :process, _pid, _reason}, 5_000)

    reply
  end

  # The session the server signed for its page, as it signs one for `live`.
  defp signed_for(session, @portfolios), do: session

  defp signed_for(session, live) do
    salt = @endpoint.config(:live_view)[:signing_salt]
    {:ok, {version, signed}} = Phoenix.Token.verify(@endpoint, salt, session)

    signed = %{
      signed
      | view: live.view,
        root_view: live.view,
        live_session_name: live.live_session
    }

    Phoenix.Token.sign(@endpoint, salt, {version, signed})
  end
end
