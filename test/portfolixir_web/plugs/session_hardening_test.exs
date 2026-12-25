defmodule PortfolixirWeb.SessionHardeningTest do
  # Issue #759 (ADR-0045 §2): the session cookie's attributes and its reading
  # by the live socket, its signing salt, and the opt-in TLS posture, through
  # the endpoint's own plugs. What the variables are read as, and how a salt is
  # derived, is test/portfolixir/runtime_config_test.exs; whose forwarded
  # headers are believed, trusted_proxy_test.exs.
  #
  # async: false -- it sets force_ssl and the Host list of the application.
  use PortfolixirWeb.ConnCase, async: false

  import PortfolixirWeb.PageHelpers, only: [attribute: 3]

  alias Phoenix.Socket.Transport
  alias Plug.Session.Store
  alias Portfolixir.RuntimeConfig
  alias PortfolixirWeb.Endpoint
  alias PortfolixirWeb.HostGuard

  # User story:
  # As an operator running Portfolixir behind a TLS-terminating reverse proxy,
  # I want the session cookie to carry SameSite, HttpOnly and — over TLS — Secure,
  # so that the session that will carry the UI login cannot be replayed cross-site or over plain HTTP.
  #
  # Acceptance criteria:
  # - Every browser response sets the session cookie with SameSite=Lax and HttpOnly.
  # - Behind a proxy that sets x-forwarded-proto: https the cookie is also Secure.
  # - Over plain HTTP (no proxy header) the cookie is not Secure, so a loopback
  #   instance without TLS keeps working.
  test "the session cookie carries SameSite=Lax and HttpOnly", %{conn: conn} do
    cookie = session_cookie(get(conn, "/"))

    assert cookie =~ ~r/samesite=lax/i
    assert cookie =~ ~r/httponly/i
    refute cookie =~ ~r/;\s*secure/i
  end

  test "the session cookie is Secure behind a proxy that forwards https", %{conn: conn} do
    cookie =
      conn
      |> put_req_header("x-forwarded-proto", "https")
      |> get("/")
      |> session_cookie()

    assert cookie =~ ~r/;\s*secure/i
  end

  # User story:
  # As an operator,
  # I want the session cookie signed with a salt derived from my
  # SECRET_KEY_BASE,
  # so that no two installations share a salt printed in a public repository.
  test "the endpoint's session salt is derived, not the former literal" do
    salt = Endpoint.session_signing_salt()

    refute salt == "change_me"
    assert salt == RuntimeConfig.derived_salt(Endpoint.config(:secret_key_base), "session")
  end

  # User story (#759; E25 S1, F09; E25 S7, F23 and its review round, S7E-1):
  # As an operator whose instance terminates TLS itself or behind a proxy,
  # I want an opt-in switch that redirects plain HTTP and sets HSTS, and that
  # leaves the machine's own calls to the app alone,
  # so that the posture is one variable, no client marks its own plain request
  # as HTTPS, and the MCP companion never meets a redirect it would have to
  # follow to an address it was not configured for.
  #
  # Acceptance criteria:
  # - Off: plain HTTP is served, without HSTS.
  # - On, each row: a request over plain HTTP is redirected to https under the
  #   same name and carries no HSTS, or is served; only a request forwarded as
  #   https by a peer whose word counts is served with HSTS.
  # - The loopback names are served on plain HTTP (the container's own health
  #   check; the standalone companion's default base URL), and so is an
  #   internal name PORTFOLIXIR_FORCE_SSL_EXCLUDED_HOSTS gives.
  test "force_ssl redirects plain HTTP, and leaves loopback and the named hosts alone",
       %{conn: conn} do
    previous = Application.get_env(:portfolixir, :force_ssl)
    previous_hosts = Application.get_env(:portfolixir, HostGuard)

    on_exit(fn ->
      Application.put_env(:portfolixir, :force_ssl, previous)
      Application.put_env(:portfolixir, HostGuard, previous_hosts)
    end)

    hosts = ["app" | Keyword.fetch!(previous_hosts, :hosts)]
    Application.put_env(:portfolixir, HostGuard, hosts: hosts)

    loopback = {127, 0, 0, 1}
    https = [{"x-forwarded-proto", "https"}]
    to_https = {301, ["https://www.example.com/health"], false}
    served = {200, [], false}

    for {what, switch, host, peer, headers, answer} <- [
          {"off", "false", "www.example.com", loopback, [], served},
          {"on, the public name", "true", "www.example.com", loopback, [], to_https},
          {"on, 127.0.0.1", "true", "127.0.0.1", loopback, [], served},
          {"on, localhost", "true", "localhost", loopback, [], served},
          {"on, a named internal host", "true", "app", {172, 18, 0, 4}, [], served},
          {"on, https forwarded by a proxy on loopback", "true", "www.example.com", loopback,
           https, {200, [], true}},
          {"on, https claimed by a peer nobody named", "true", "www.example.com",
           {192, 168, 1, 50}, https, to_https}
        ] do
      Application.put_env(:portfolixir, :force_ssl, RuntimeConfig.force_ssl_opts(switch, "app"))
      conn = get(%{conn | host: host, remote_ip: peer, req_headers: headers}, "/health")
      hsts? = match?(["max-age=" <> _rest], get_resp_header(conn, "strict-transport-security"))

      assert {what, {conn.status, get_resp_header(conn, "location"), hsts?}} == {what, answer}
    end
  end

  # User story (security review 2026-10-12, K02):
  # As an operator whose browser also holds cookies another origin of the same
  # host name set,
  # I want my live pages to find the session my instance signed,
  # so that a cookie of the same name cannot keep every live page from
  # connecting.
  test "the live socket finds the session the instance signed among twins", %{conn: conn} do
    page = get(conn, "/")
    csrf = page |> html_response(200) |> attribute("meta[name='csrf-token']", "content")
    signed = "_portfolixir_key=" <> page.resp_cookies["_portfolixir_key"].value
    unsigned = "_portfolixir_key=x"

    for {name, cookies, found?} <- [
          {"its own", signed, true},
          {"an unsigned one first", unsigned <> "; " <> signed, true},
          {"an unsigned one last", signed <> "; " <> unsigned, true},
          {"two unsigned ones first", unsigned <> "; _portfolixir_key=y; " <> signed, true},
          {"its own under another signature", String.replace(signed, ~r/[^.]*$/, "x"), false}
        ] do
      session = socket_session(cookies, csrf)
      assert {name, is_map(session) and is_binary(session["_csrf_token"])} == {name, found?}
    end
  end

  # What the endpoint hands the /live socket (its `connect_info`).
  defp socket_session(cookies, csrf) do
    opts = Endpoint.session_options()
    store = Store.get(Keyword.fetch!(opts, :store))
    config = {"_csrf_token", store.init(Keyword.drop(opts, [:store, :key]))}
    query = URI.encode_query(%{"_csrf_token" => csrf, "vsn" => "2.0.0"})

    build_conn(:get, "/live/websocket?" <> query)
    |> put_req_header("cookie", cookies)
    |> Plug.Conn.fetch_query_params()
    |> Transport.connect_info(Endpoint,
      session: {Keyword.fetch!(opts, :key), store, config}
    )
    |> Map.fetch!(:session)
  end

  defp session_cookie(conn) do
    conn
    |> get_resp_header("set-cookie")
    |> Enum.find(&String.starts_with?(&1, "_portfolixir_key="))
    |> then(fn cookie ->
      assert cookie, "expected the session cookie to be set"
      cookie
    end)
  end
end
