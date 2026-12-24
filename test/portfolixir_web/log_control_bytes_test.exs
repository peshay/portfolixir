defmodule PortfolixirWeb.LogControlBytesTest do
  # The application's own endpoint runs under a Bandit listener on an
  # ephemeral loopback port, and the Logger is raised to the production level,
  # info. What is captured is what the console handler writes: a handler with
  # the console handler's filters and the default formatter, colours off, so
  # every control byte in the capture came from the request. What the filter
  # does to each character is test/portfolixir/log_escape_test.exs.
  #
  # Not async: it raises the global Logger level and adds a handler.
  # Loopback only, synthetic strings only, no credential sent, nothing written.
  use ExUnit.Case, async: false

  import Portfolixir.Assertions, only: [wait_until: 1]

  defmodule ConsoleMirror do
    @moduledoc false
    # A :logger handler that hands the test what its formatter writes.
    def log(event, %{config: %{pid: pid}, formatter: {module, config}}) do
      send(pid, {:console, IO.chardata_to_string(module.format(event, config))})
    end
  end

  # A C0 control or DEL other than TAB and the formatter's own LF; a C1
  # control (U+0080 to U+009F) or one of Unicode's line and paragraph
  # separators (U+2028, U+2029), as the console's UTF-8 carries them.
  defp control, do: ~r/[\x00-\x08\x0B-\x1F\x7F]|\xC2[\x80-\x9F]|\xE2\x80[\xA8\xA9]/

  # User story (security review 2026-10-12, H69):
  # As the operator who reads the application's log in a terminal,
  # I want what a request carries escaped before it reaches the console,
  # so that no request can forge a log line or send my terminal an escape
  # sequence.
  #
  # Acceptance criteria:
  # - The release's and the development server's console handler carry the
  #   escaping filter, beside the default remote group-leader filter.
  # - A request path or a WebSocket Origin carrying control characters is
  #   refused with 400, and no control byte reaches the console.
  # - The control characters above ASCII (N-31), which the listener admits in
  #   both, reach the console escaped.
  test "the release's and the development server's console handler escape control bytes" do
    # config.exs configures the console handler for every environment, and
    # neither prod.exs nor dev.exs replaces it.
    filters =
      "config/config.exs"
      |> Config.Reader.read!(env: :prod, target: :host)
      |> get_in([:logger, :default_handler, :filters])

    assert {&Portfolixir.LogEscape.filter/2, []} in Keyword.values(filters || [])
    assert Keyword.fetch!(filters, :remote_gl) == {&:logger_filters.remote_gl/2, :stop}

    for env <- [:prod, :dev] do
      config = Config.Reader.read!("config/#{env}.exs", env: env, target: :host)
      assert get_in(config, [:logger, :default_handler]) == nil, "#{env}"
    end
  end

  test "control characters in a request's path or Origin reach the console escaped" do
    mirror_console!()
    {server, port} = start_listener!()

    # Bandit refuses a C0 control in the request line and in a field value; it
    # admits bytes above ASCII in both, so that path is no route and that
    # origin is refused by the socket, which logs it.
    requests = [
      {"C0 controls in a path",
       get("/c0-path\e]0;SYNTHETIC-TITLE\a\e[31mRED\e[0m\rSYNTHETIC-OVERWRITE"), 400,
       "invalid characters"},
      {"C1 controls and a separator in a path",
       get("/c1-path\u009B31mRED\u0085SYNTHETIC-NEXT\u2028SYNTHETIC-LINE"), 404,
       ~S"/c1-path\u009B31mRED\u0085SYNTHETIC-NEXT\u2028SYNTHETIC-LINE"},
      {"C0 controls in an Origin",
       websocket("http://c0-origin.example\e]0;SYNTHETIC-TITLE\a\e[2K\e[1AHIDDEN"), 400,
       "invalid characters"},
      {"C1 controls in an Origin",
       websocket(
         "http://c1-origin.example\u009B31mRED" <>
           "\u008512:00:00.000 [warning] SYNTHETIC-FORGED-LINE\u009D0;SYNTHETIC-TITLE\u009C"
       ), 403,
       ~S"http://c1-origin.example\u009B31mRED\u008512:00:00.000 [warning] SYNTHETIC-FORGED-LINE"}
    ]

    for {name, request, status, logged} <- requests do
      {answer, console} = send_logged(server, port, request)
      assert answer == status, name
      assert console =~ logged, "#{name}: " <> inspect(console)
      refute console =~ control(), "#{name}: " <> inspect(console)
      refute console =~ ~r/^12:00:00\.000 \[warning\] SYNTHETIC-FORGED-LINE/m, name
    end
  end

  # -- the console ----------------------------------------------------------

  defp mirror_console! do
    level = Logger.level()
    Logger.configure(level: :info)

    # The console handler's filters as configured (the suite's own log-noise
    # filter on the running handler is left out).
    console = Application.get_env(:logger, :default_handler, [])

    :ok =
      :logger.add_handler(:console_mirror, ConsoleMirror, %{
        level: :all,
        filters: Keyword.get(console, :filters, []),
        filter_default: Keyword.get(console, :filter_default, :log),
        formatter: Logger.default_formatter(colors: [enabled: false]),
        config: %{pid: self()}
      })

    on_exit(fn ->
      :logger.remove_handler(:console_mirror)
      Logger.configure(level: level)
    end)
  end

  # The request's answer, and what the console handler wrote about it. The
  # events are captured too, so none counts as an uncaptured warning.
  defp send_logged(server, port, request) do
    {status, _captured} =
      ExUnit.CaptureLog.with_log([level: :info], fn ->
        status = status(port, request)
        # The connection's process ends after its last log line.
        wait_until(fn -> ThousandIsland.connection_pids(server) == {:ok, []} end)
        status
      end)

    {status, written("")}
  end

  defp written(text) do
    receive do
      {:console, more} -> written(text <> more)
    after
      0 -> text
    end
  end

  # -- the listener and its client -------------------------------------------

  defp start_listener! do
    http =
      :portfolixir
      |> Application.get_env(PortfolixirWeb.Endpoint, [])
      |> Keyword.get(:http, [])
      |> Keyword.merge(port: 0, ip: {127, 0, 0, 1}, startup_log: false)

    [spec] =
      Bandit.PhoenixAdapter.child_specs(PortfolixirWeb.Endpoint,
        otp_app: :portfolixir,
        http: http
      )

    server = PortfolixirWeb.TestListener.start!(spec)
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    {server, port}
  end

  defp get(path),
    do: "GET #{path} HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"

  defp websocket(origin) do
    "GET /live/websocket?vsn=2.0.0 HTTP/1.1\r\nHost: localhost\r\n" <>
      "Upgrade: websocket\r\nConnection: Upgrade\r\n" <>
      "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n" <>
      "Origin: #{origin}\r\n\r\n"
  end

  defp status(port, request) do
    {:ok, sock} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false])
    :ok = :gen_tcp.send(sock, request)

    {:ok, "HTTP/1." <> <<_minor, " ", code::binary-size(3), _rest::binary>>} =
      :gen_tcp.recv(sock, 0, 5_000)

    :gen_tcp.close(sock)
    String.to_integer(code)
  end
end
