defmodule PortfolixirWeb.TrustedProxyTest do
  # Issue #771 (ADR-0045 §2): behind the documented reverse proxy every client
  # arrives from the proxy's address, so the throttle would lock the operator
  # out together with a guesser. A named proxy's forwarding headers fix that;
  # an unnamed one's are never believed. Which blocks a variable names is
  # runtime_config_test.exs's subject. Addresses are documentation ranges
  # (RFC 5737, RFC 3849) and the Docker bridge's.
  #
  # async: false -- it sets the trusted proxies and the UI password.
  use PortfolixirWeb.ConnCase, async: false

  alias Portfolixir.Auth.Throttle
  alias PortfolixirWeb.TrustedProxy

  @proxy {172, 18, 0, 1}
  @docker {{172, 16, 0, 0}, 12}
  @loopback_v6 {0, 0, 0, 0, 0, 0, 0, 1}

  setup do
    previous =
      Map.new([:trusted_proxies, :ui_password], &{&1, Application.get_env(:portfolixir, &1)})

    on_exit(fn ->
      for {key, value} <- previous, do: Application.put_env(:portfolixir, key, value)
    end)
  end

  # User story (#771; E25 S1, F03):
  # As an operator running the instance behind a reverse proxy,
  # I want the throttle to count the client that the proxy I named vouches for,
  # so that a guesser locks out itself, not everyone behind the proxy, and no
  # client chooses its own source.
  #
  # Acceptance criteria:
  # - From a named proxy, the last hop of x-forwarded-for that is not itself a
  #   named proxy becomes the source; every header line counts, in order
  #   (RFC 9110 field-line combining).
  # - Without such a hop the source stays as it was.
  # - From any other peer the header is ignored.
  test "believes x-forwarded-for only from a named proxy" do
    rows = [
      # {what happens, peer, named blocks, header lines, source}
      {"no proxy is named", @proxy, [], ["203.0.113.5"], @proxy},
      {"another peer than the named proxy", {10, 0, 0, 9}, [@docker], ["203.0.113.5"],
       {10, 0, 0, 9}},
      {"the named proxy", @proxy, [@docker], ["203.0.113.5"], {203, 0, 113, 5}},
      {"a named proxy over IPv6", @loopback_v6, [@docker, {@loopback_v6, 128}], ["2001:db8::9"],
       {0x2001, 0xDB8, 0, 0, 0, 0, 0, 9}},
      {"a second named proxy in the chain", @proxy, [@docker], ["198.51.100.7, 172.20.0.2"],
       {198, 51, 100, 7}},
      {"the client writes a line of its own", @proxy, [@docker], ["192.0.2.10", "203.0.113.5"],
       {203, 0, 113, 5}},
      {"a named proxy adds a line of its own", @proxy, [@docker],
       ["192.0.2.10, 198.51.100.7", "172.20.0.2"], {198, 51, 100, 7}},
      {"every hop is a named proxy", @proxy, [@docker], ["172.20.0.2, 172.31.255.254"], @proxy},
      {"the last hop is no address", @proxy, [@docker], ["203.0.113.5, not-an-address"], @proxy},
      {"no header", @proxy, [@docker], [], @proxy}
    ]

    for {what, peer, blocks, lines, source} <- rows do
      conn = forwarded(peer, blocks, Enum.map(lines, &{"x-forwarded-for", &1}))
      assert conn.remote_ip == source, "#{what}: #{inspect(conn.remote_ip)}"
    end
  end

  # User story (E25 S1, F09; security review 2026-10-12, H04):
  # As an operator behind a reverse proxy that terminates TLS,
  # I want the scheme it forwards believed from it and from loopback alone,
  # so that no client marks its own plain request as HTTPS.
  #
  # Acceptance criteria:
  # - A named proxy is judged by the address it connects from, not by the
  #   client it names in the same request.
  # - What is not believed is taken off the request, so that no later plug
  #   (Plug.SSL reads the header itself) believes it.
  test "believes x-forwarded-proto only from loopback or a named proxy" do
    rows = [
      # {what happens, peer, named blocks, scheme, the header that is left}
      {"loopback, no proxy named", {127, 0, 0, 1}, [], :https, ["https"]},
      {"loopback over IPv6, a proxy named", @loopback_v6, [@docker], :https, ["https"]},
      {"the named proxy", @proxy, [@docker], :https, ["https"]},
      {"another peer than the named proxy", {192, 168, 1, 50}, [@docker], :http, []},
      {"no proxy is named", @proxy, [], :http, []}
    ]

    for {what, peer, blocks, scheme, left} <- rows do
      headers = [{"x-forwarded-proto", "https"}, {"x-forwarded-for", "203.0.113.5"}]
      conn = forwarded(peer, blocks, headers)

      assert {conn.scheme, get_req_header(conn, "x-forwarded-proto")} == {scheme, left}, what
    end
  end

  # User story (security review 2026-10-12, H04):
  # As an operator with a UI password,
  # I want one client that rotates its X-Forwarded-For still locked out of
  # the login after repeated wrong passwords,
  # so that the per-source lock holds.
  test "a client that connects directly and rotates its X-Forwarded-For is locked out" do
    peer = {192, 0, 2, 77}
    clear = fn -> Throttle.success(:ui, Throttle.source_key(peer)) end
    clear.()
    on_exit(clear)

    Application.put_env(:portfolixir, :ui_password, "synthetic-operator-password")
    Application.put_env(:portfolixir, :trusted_proxies, [{@proxy, 32}])

    statuses =
      for n <- 1..(Throttle.max_failures() + 1) do
        %{build_conn() | remote_ip: peer}
        |> put_req_header("x-forwarded-for", "2001:db8:4:#{Integer.to_string(n, 16)}::1")
        |> post("/login", %{"session" => %{"password" => "wrong-#{n}"}})
        |> Map.fetch!(:status)
      end

    assert Enum.frequencies(statuses) == %{401 => Throttle.max_failures(), 429 => 1}
    assert List.last(statuses) == 429
  end

  # A request from `peer` with `headers`, after the plug, where `blocks` are
  # the named proxies.
  defp forwarded(peer, blocks, headers) do
    Application.put_env(:portfolixir, :trusted_proxies, blocks)
    TrustedProxy.call(%{build_conn() | remote_ip: peer, req_headers: headers}, [])
  end
end
