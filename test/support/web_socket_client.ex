defmodule PortfolixirWeb.WebSocketClient do
  @moduledoc """
  A WebSocket client over a plain socket, for the tests that need the server's
  own answer to a handshake or a frame: the test client of `Phoenix.ChannelTest`
  and `Phoenix.LiveViewTest` starts after both.
  """

  @timeout 10_000

  @doc """
  Asks `server` (a `PortfolixirWeb.TestListener`) to upgrade a connection at
  `path` with `headers` over a client's usual ones; answers the response's
  status and the socket, which is the caller's to close.
  """
  @spec open!(pid(), String.t(), [{String.t(), String.t()}]) :: {pos_integer(), :gen_tcp.socket()}
  def open!(server, path, headers \\ []) do
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    {:ok, sock} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false, packet: :raw])

    lines =
      %{
        "host" => "localhost",
        "upgrade" => "websocket",
        "connection" => "Upgrade",
        "sec-websocket-key" => "dGhlIHNhbXBsZSBub25jZQ==",
        "sec-websocket-version" => "13"
      }
      |> Map.merge(Map.new(headers))
      |> Enum.map(fn {name, value} -> [name, ": ", value, "\r\n"] end)

    :ok = :gen_tcp.send(sock, ["GET ", path, " HTTP/1.1\r\n", lines, "\r\n"])
    "HTTP/1.1 " <> <<status::binary-size(3), _rest::binary>> = recv_head(sock, "")
    {String.to_integer(status), sock}
  end

  defp recv_head(sock, head) do
    if String.contains?(head, "\r\n\r\n") do
      head
    else
      {:ok, data} = :gen_tcp.recv(sock, 0, @timeout)
      recv_head(sock, head <> data)
    end
  end

  @doc """
  A client's frame, by default a whole text message. `fin` 0 opens a
  fragmented message, opcode 0 continues it. A client frame must be masked; a
  zero mask key leaves the bytes as they are.
  """
  @spec frame(binary(), 0 | 1, 0..15) :: iodata()
  def frame(payload, fin \\ 1, opcode \\ 1) do
    len = byte_size(payload)

    header =
      cond do
        len < 126 -> <<fin::1, 0::3, opcode::4, 1::1, len::7>>
        len < 65_536 -> <<fin::1, 0::3, opcode::4, 1::1, 126::7, len::16>>
        true -> <<fin::1, 0::3, opcode::4, 1::1, 127::7, len::64>>
      end

    [header, <<0, 0, 0, 0>>, payload]
  end

  @doc "The server's next frame, or why there is none."
  @spec receive_frame(:gen_tcp.socket()) ::
          {:ok, opcode :: 0..15, payload :: binary()} | {:error, term()}
  def receive_frame(sock) do
    with {:ok, <<_fin::1, _rsv::3, opcode::4, 0::1, len7::7>>} <- recv(sock, 2),
         {:ok, len} <- frame_length(sock, len7),
         {:ok, payload} <- recv(sock, len) do
      {:ok, opcode, payload}
    end
  end

  defp frame_length(sock, 126), do: with({:ok, <<len::16>>} <- recv(sock, 2), do: {:ok, len})
  defp frame_length(sock, 127), do: with({:ok, <<len::64>>} <- recv(sock, 8), do: {:ok, len})
  defp frame_length(_sock, len), do: {:ok, len}

  # `:gen_tcp` reads 0 as "whatever is there".
  defp recv(_sock, 0), do: {:ok, ""}
  defp recv(sock, len), do: :gen_tcp.recv(sock, len, @timeout)
end
