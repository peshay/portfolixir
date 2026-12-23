defmodule PortfolixirWeb.ListenerBoundsTest do
  # Every listener test starts the listener the way the release does --
  # Bandit.PhoenixAdapter.child_specs/2 with PortfolixirWeb.Endpoint as the
  # plug and the `http:` options a release boots with (Portfolixir.BootConfig)
  # -- on an ephemeral loopback port. The first test pins the release's figures;
  # the flood and the stalled header run against the same options with those
  # figures cut small.
  #
  # async: false -- it sets the environment variables config/runtime.exs
  # reads. Loopback only.
  use ExUnit.Case, async: false

  import Portfolixir.Assertions, only: [wait_until: 1]

  alias Portfolixir.BootConfig
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @moduletag :sweep

  @endpoint_mod PortfolixirWeb.Endpoint

  # The listener's bounds: acceptors, connections per acceptor, and the read
  # timeout that closes a connection whose client stops sending.
  @num_acceptors 10
  @num_connections 50
  @read_timeout 15_000

  setup_all do
    %{http: BootConfig.release!()[@endpoint_mod][:http]}
  end

  # User story (security review 2026-10-12, H09):
  # As the operator whose instance answers on the network,
  # I want the listener bounded for one operator and the companion,
  # so that a client without a credential cannot exhaust its connections,
  # hold a connection without finishing its request, or open unbounded
  # request processes through one connection.
  #
  # Acceptance criteria:
  # - The release's listener caps connections, closes a connection whose
  #   client stops sending, and serves no cleartext HTTP/2.
  # - A flood of connections whose headers never complete meets the
  #   listener's own cap.
  # - A connection whose headers stop arriving is closed.
  # - Both Compose files give the app a descriptor limit above the cap.
  # - The deployment guide (EN, DE) says the port sits behind a reverse
  #   proxy with header timeouts.
  test "the release's listener carries its bounds", %{http: http} do
    assert http[:thousand_island_options] == [
             num_acceptors: @num_acceptors,
             num_connections: @num_connections,
             read_timeout: @read_timeout
           ]

    # Off for two reasons: no connection then carries more than one request at
    # a time, and no request path holds a line feed, which the console's
    # escaping filter (Portfolixir.LogEscape) keeps for stack traces.
    assert http[:http_2_options] == [enabled: false]
    assert http[:websocket_options] == [max_fragmented_message_size: 524_288]
  end

  # User story (security review 2026-10-12, H09):
  # As the operator whose instance answers on the network,
  # I want the bounded listener to be the only one a release can open,
  # so that no port of it answers without a cap or a read timeout.
  #
  # Acceptance criteria:
  # - A release's endpoint is configured for plain HTTP and no TLS listener.
  # - No configuration file sets one, under no variable, and no module starts
  #   a server or a listening socket of its own: a second listener is added
  #   here with its bounds.
  test "the release opens no listener but the bounded one" do
    options = BootConfig.release!()[@endpoint_mod]
    assert Keyword.has_key?(options, :http)
    refute options[:https]

    sources = Path.wildcard("config/*.exs") ++ Path.wildcard("lib/**/*.ex")

    # The endpoint's adapter, which starts the one listener.
    assert for(
             path <- sources,
             found <- further_listeners(LibSource.read!(path)),
             do: {path, found}
           ) ==
             [{"config/config.exs", "Bandit"}]
  end

  test "a further listener is found however it is opened" do
    for {line, found} <- [
          {~s|config :portfolixir, Synthetic.Endpoint, https: [port: 4443]|, "https:"},
          {~s|if System.get_env("TLS_PORT"), do: config(:portfolixir, E, https: [port: 1])|,
           "https:"},
          {~s|children = [{Bandit, plug: Synthetic.Endpoint, scheme: :https, port: 4443}]|,
           "Bandit"},
          {~s|ThousandIsland.start_link(port: 4443, handler_module: H)|, "ThousandIsland"},
          {~s|children = [{Plug.Cowboy, scheme: :https, plug: P}]|, "Plug.Cowboy"},
          {~s|:ssl.listen(4443, options)|, "listen"},
          {~s|:gen_tcp.listen(4001, [:binary])|, "listen"},
          {~s|:inets.start(:httpd, port: 8080)|, "httpd"}
        ] do
      assert further_listeners(line) == [found], line
    end

    assert further_listeners(~s|config :portfolixir, E, url: [scheme: "https"], http: [ip: ip]|) ==
             []
  end

  test "a cleartext HTTP/2 connection is closed", %{http: http} do
    {_server, port} = start_listener!(http)
    sock = connect!(port, active: false)
    # The connection preface and an empty SETTINGS frame (RFC 9113 §3.4).
    :ok = :gen_tcp.send(sock, ["PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", <<0::24, 0x4, 0, 0::32>>])

    assert :gen_tcp.recv(sock, 0, 5_000) == {:error, :closed}
  end

  @tag :capture_log
  test "a flood of connections with unfinished headers is held at the cap", %{http: http} do
    # Two acceptors with room for five each. The release's listener waits five
    # seconds for room before it closes a connection past the cap; this one
    # closes it at once.
    {server, port} =
      start_listener!(http,
        num_acceptors: 2,
        num_connections: 5,
        max_connections_retry_count: 0
      )

    socks =
      for _ <- 1..40 do
        sock = connect!(port, active: true)
        _ = :gen_tcp.send(sock, "GET / HTTP/1.1\r\nHost: localhost\r\nX-Slow: ")
        sock
      end

    for n <- 1..30 do
      assert_receive {:tcp_closed, _sock}, 5_000, "only #{n - 1} of 40 were turned away"
    end

    # An acceptor turns a connection away only when it holds its five.
    {:ok, held} = ThousandIsland.connection_pids(server)
    assert length(held) in 5..10

    hang_up(server, socks)
  end

  @tag :capture_log
  test "a connection whose headers stop arriving is closed", %{http: http} do
    {server, port} = start_listener!(http, read_timeout: 300)
    sock = connect!(port, active: false)
    started = System.monotonic_time(:millisecond)
    :ok = :gen_tcp.send(sock, "GET / HTTP/1.1\r\nHost: localhost\r\nX-Slow: ")

    result = :gen_tcp.recv(sock, 0, 5_000)

    assert match?({:error, :closed}, result) or
             match?({:ok, <<"HTTP/1.", _, " 408", _::binary>>}, result),
           "an idle partial request header is still open: #{inspect(result)}"

    assert System.monotonic_time(:millisecond) - started >= 300
    hang_up(server, [sock])
  end

  test "both Compose files give the app a descriptor limit above the listener's cap" do
    cap = @num_acceptors * @num_connections

    for path <- ["docker-compose.yml", "docker-compose.dev.yml"] do
      [app] = Regex.run(~r/^  app:\n(?:    .*\n|\n)*/m, File.read!(path))

      nofile =
        Regex.run(
          ~r/^    ulimits:\n      nofile:\n        soft: (\d+)\n        hard: (\d+)$/m,
          app
        )

      assert nofile, "#{path}: the app service sets no descriptor limit"
      [_, soft, hard] = nofile

      assert String.to_integer(soft) == 4_096, path
      assert String.to_integer(hard) == 4_096, path
      assert String.to_integer(soft) > cap, path
    end
  end

  test "the deployment guide puts the port behind a reverse proxy with header timeouts" do
    for {path, phrase} <- [
          {"docs/home-deployment.md", "header timeouts"},
          {"docs/de/home-deployment.md", "Header-Timeouts"}
        ] do
      guide = path |> File.read!() |> String.replace(~r/\s+/, " ")
      assert guide =~ phrase, path
      assert guide =~ "HTTP/2", path
    end
  end

  # -- a second listener ------------------------------------------------------

  # The lines of `source` that open a listener beside the endpoint's own: the
  # endpoint's `https:` options, a server started by name, a socket that
  # listens.
  defp further_listeners(source) do
    {_tree, found} =
      source
      |> SourceAliases.resolve()
      |> Macro.prewalk([], fn node, found -> {node, further_listener(node) ++ found} end)

    Enum.reverse(found)
  end

  defp further_listener({:https, _options}), do: ["https:"]

  defp further_listener({:__aliases__, _, [server | _]})
       when server in [:Bandit, :ThousandIsland],
       do: ["#{server}"]

  defp further_listener({:__aliases__, _, [:Plug, :Cowboy | _]}), do: ["Plug.Cowboy"]
  defp further_listener({{:., _, [_module, :listen]}, _, _}), do: ["listen"]
  defp further_listener(server) when server in [:cowboy, :ranch, :httpd], do: ["#{server}"]
  defp further_listener(_node), do: []

  # -- the listener and its clients ------------------------------------------

  defp start_listener!(http, bounds \\ []) do
    listener =
      http
      |> Keyword.merge(port: 0, ip: {127, 0, 0, 1}, startup_log: false)
      |> Keyword.update!(:thousand_island_options, &Keyword.merge(&1, bounds))

    [spec] =
      Bandit.PhoenixAdapter.child_specs(@endpoint_mod, otp_app: :portfolixir, http: listener)

    server = PortfolixirWeb.TestListener.start!(spec)
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    {server, port}
  end

  defp connect!(port, opts) do
    {:ok, sock} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary | opts], 5_000)
    sock
  end

  # Closes the clients and waits until the listener's processes have logged
  # what they had to say, inside the test's log capture.
  defp hang_up(server, socks) do
    Enum.each(socks, &:gen_tcp.close/1)
    wait_until(fn -> ThousandIsland.connection_pids(server) == {:ok, []} end)
  end
end
