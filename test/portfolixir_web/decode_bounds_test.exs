defmodule PortfolixirWeb.DecodeBoundsTest do
  # Serves the real endpoint with the locked Bandit on an ephemeral loopback
  # port, as Bandit.PhoenixAdapter serves it in a release, and talks to the
  # LiveView socket over a plain socket. Not async: it sets the
  # UI password and traces the JSON decoder globally. Loopback only.
  #
  # How the nesting is counted is `JsonDepth`'s own test; the cases here show
  # that the socket and the body parser ask it before they decode.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import PortfolixirWeb.WebSocketClient, only: [frame: 1, frame: 3, receive_frame: 1]

  alias PortfolixirWeb.WebSocketClient

  # The bounds this file pins: the socket's frame and message bound, the
  # JSON nesting bound, and the HTTP body bound.
  @frame_bound 524_288
  @depth_bound 100
  @body_bound 2_000_000

  @password "synthetic-decode-bounds-ui-password"

  describe "the LiveView socket" do
    setup do
      # The most protective documented setting: a UI password is set. The
      # socket path below needs none of it.
      previous = Application.get_env(:portfolixir, :ui_password)
      Application.put_env(:portfolixir, :ui_password, @password)
      on_exit(fn -> Application.put_env(:portfolixir, :ui_password, previous) end)

      server =
        PortfolixirWeb.TestListener.start!(
          {Bandit, plug: PortfolixirWeb.Endpoint, ip: :loopback, port: 0, startup_log: false}
        )

      %{server: server}
    end

    # User story (security review 2026-10-12, H02):
    # As the operator whose instance answers on the network,
    # I want the LiveView socket to refuse a message it should never have to
    # decode, before it decodes it,
    # so that a client without a password, cookie or token cannot spend the
    # server's CPU and memory on one oversized or deeply nested message.
    #
    # Acceptance criteria:
    # - An oversized text frame, and a message assembled from fragments past
    #   the same bound, are refused before any decode: no reply, and the
    #   transport's heap stays small.
    # - A message within the size bound but nested past the depth bound is
    #   refused before any decode.
    # - The socket's transport process runs under the heap cap.
    # - The socket line names the frame bound, and an ordinary message is
    #   still answered.
    test "a message past the size bound is refused before it is decoded", %{server: server} do
      half = :binary.copy("a", div(@frame_bound, 2) + 1)

      for {name, frames} <- [
            {"one frame of 8 MB, 4,000,000 lists deep", [frame(heartbeat(nested(4_000_000)))]},
            {"two fragments, each under the bound, together past it",
             [
               frame(~s([null,"1","phoenix","heartbeat",{"pad":") <> half, 0, 1),
               frame(half <> ~s("}]), 1, 0)
             ]}
          ] do
        {answer, decodes, heap_mb} = exchange(server, frames)

        refute answered?(answer), "#{name}: the socket answered #{inspect(answer)}"
        assert decodes == [], "#{name}: the socket decoded #{inspect(decodes)} bytes"
        assert heap_mb < 32, "#{name}: the transport's heap grew to #{heap_mb} MB"
      end
    end

    test "a message nested past the depth bound is refused before it is decoded",
         %{server: server} do
      payload = heartbeat(nested(@depth_bound))
      assert byte_size(payload) < @frame_bound

      {answer, decodes, _heap_mb} = exchange(server, [frame(payload)])

      refute answered?(answer), "the socket answered #{inspect(answer)}"
      assert decodes == []
    end

    test "the socket line bounds the frame, and a message at the depth bound is answered",
         %{server: server} do
      [{"/live", _socket, opts}] = PortfolixirWeb.Endpoint.__sockets__()
      assert opts[:websocket][:max_frame_size] == @frame_bound

      # The message is itself a list, one more level around these.
      payload = heartbeat(nested(@depth_bound - 1))
      {answer, decodes, _heap_mb} = exchange(server, [frame(payload)])

      assert answered?(answer), inspect(answer)
      assert decodes == [byte_size(payload)]
    end

    test "the transport process runs under the heap cap", %{server: server} do
      {sock, transport} = connect!(server)

      # Answered, so the process has been through the socket's start.
      :ok = :gen_tcp.send(sock, frame(heartbeat("{}")))
      assert answered?(receive_frame(sock))

      assert {:max_heap_size, cap} = Process.info(transport, :max_heap_size)
      assert cap.size == PortfolixirWeb.HeapCap.max_heap_words()
      assert cap.include_shared_binaries

      :gen_tcp.close(sock)
    end
  end

  # User story (security review 2026-10-12, H02):
  # As the operator whose API answers on the network,
  # I want a request body bounded in size and nesting before it is decoded,
  # so that a client without a token cannot make the server decode megabytes
  # of JSON before the token is checked.
  #
  # Acceptance criteria:
  # - The body bound is the largest documented API body with headroom: a
  #   body of exactly the bound passes the parser, one byte more answers 413
  #   and is never decoded.
  # - A body nested past the depth bound answers 400 without being decoded;
  #   a body nested exactly to the bound passes the parser.
  describe "a request body, before the token is checked" do
    test "the documented largest body is parsed, one byte more answers 413 undecoded",
         %{conn: conn} do
      at_bound = padded_json(@body_bound)
      assert byte_size(at_bound) == @body_bound

      # Parsed, then refused by the token check: the parser let it through.
      {result, _decodes} = traced_post(conn, at_bound)
      assert outcome(result) == 401

      {result, decodes} = traced_post(conn, padded_json(@body_bound + 1))
      assert outcome(result) == {:raised, Plug.Parsers.RequestTooLargeError, 413}
      assert decodes == []
    end

    test "a body nested to the depth bound is parsed, one level more answers 400 undecoded",
         %{conn: conn} do
      at_bound = nested(@depth_bound)
      {result, decodes} = traced_post(conn, at_bound)
      assert outcome(result) == 401
      assert decodes == [byte_size(at_bound)]

      {result, decodes} = traced_post(conn, nested(@depth_bound + 1))
      assert outcome(result) == {:raised, Plug.Parsers.ParseError, 400}
      assert decodes == []
    end
  end

  # --- texts -----------------------------------------------------------------

  defp nested(levels), do: :binary.copy("[", levels) <> :binary.copy("]", levels)

  defp heartbeat(payload), do: ~s([null,"1","phoenix","heartbeat",) <> payload <> "]"

  # A JSON object of exactly `bytes` bytes.
  defp padded_json(bytes) do
    shell = ~s({"pad":""})
    ~s({"pad":") <> :binary.copy("a", bytes - byte_size(shell)) <> ~s("})
  end

  # --- what a process decodes ------------------------------------------------

  # Posts `body` without a token, in a process of its own; answers the
  # response or what was raised, and the sizes of what the process decoded.
  defp traced_post(conn, body) do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("content-type", "application/json")

    task =
      Task.async(fn ->
        receive do
          :go -> :ok
        end

        try do
          Phoenix.ConnTest.dispatch(
            conn,
            PortfolixirWeb.Endpoint,
            :post,
            "/api/v1/portfolios",
            body
          )
        rescue
          error -> {:raised, error}
        end
      end)

    listen(task.pid)
    send(task.pid, :go)
    {result, _log} = with_log(fn -> Task.await(task, 60_000) end)
    {decodes, _heap_mb} = heard(task.pid)
    {result, decodes}
  end

  # The answer's status, or the exception the dispatch raised with its status.
  defp outcome(%Plug.Conn{status: status}), do: status
  defp outcome({:raised, error}), do: {:raised, error.__struct__, Plug.Exception.status(error)}

  # Tells the test of every text `pid` decodes and of its garbage collections.
  defp listen(pid) do
    # A pattern on a module nothing has called yet would match no function.
    Code.ensure_loaded!(Jason)
    assert :erlang.trace_pattern({Jason, :decode!, :_}, true, [:global]) > 0
    :erlang.trace(pid, true, [:call, :garbage_collection, {:tracer, self()}])
  end

  # What was told of `pid`, which has ended: the sizes of the texts it
  # decoded and the largest heap it held.
  defp heard(pid) do
    :erlang.trace_pattern({Jason, :decode!, :_}, false, [:global])
    hear(pid, :erlang.trace_delivered(pid), [], 0)
  end

  defp hear(pid, all, decodes, heap) do
    receive do
      {:trace, ^pid, :call, {Jason, :decode!, [json | _opts]}} ->
        hear(pid, all, [IO.iodata_length(json) | decodes], heap)

      {:trace, ^pid, _collection, info} when is_list(info) ->
        words =
          Keyword.get(info, :heap_size, 0) + Keyword.get(info, :old_heap_size, 0) +
            Keyword.get(info, :mbuf_size, 0)

        hear(pid, all, decodes, max(heap, words))

      {:trace_delivered, ^pid, ^all} ->
        {Enum.reverse(decodes), div(heap * :erlang.system_info(:wordsize), 1_000_000)}
    end
  end

  # --- the socket ------------------------------------------------------------

  # Sends `frames` over a connection of its own; answers the server's frame,
  # the sizes of what its transport process decoded and the most heap it held.
  defp exchange(server, frames) do
    {sock, transport} = connect!(server)
    monitor = Process.monitor(transport)
    listen(transport)

    # Bandit logs a refused frame as a protocol error as the transport ends:
    # captured until it has ended, not asserted.
    {answer, _log} =
      with_log(fn ->
        # Refused while it is still being sent, a frame may not go out whole.
        _ = :gen_tcp.send(sock, frames)
        answer = receive_frame(sock)
        :gen_tcp.close(sock)
        assert_receive {:DOWN, ^monitor, :process, _pid, _reason}, 10_000
        answer
      end)

    {decodes, heap_mb} = heard(transport)
    {answer, decodes, heap_mb}
  end

  # Upgrades a connection that carries no cookie, no CSRF token, no Origin and
  # no password; answers it with the process that serves it.
  defp connect!(server) do
    assert {101, sock} = WebSocketClient.open!(server, "/live/websocket?vsn=2.0.0")

    # An earlier connection's process may still be listed as it ends.
    {:ok, pids} = ThousandIsland.connection_pids(server)
    [transport] = Enum.filter(pids, &Process.alive?/1)
    {sock, transport}
  end

  # A reply with status "ok"; a closing frame, a closed socket and a silence
  # are no answer.
  defp answered?({:ok, 1, text}), do: text =~ ~s("phx_reply") and text =~ ~s("ok")
  defp answered?(_refused), do: false
end
