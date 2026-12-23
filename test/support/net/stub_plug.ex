defmodule Portfolixir.StubPlug do
  @moduledoc """
  Answers of an outside host, for the request options an adapter takes
  (`req: recorded(fn conn -> send_json(conn, body) end)`).
  """

  import Plug.Conn

  @doc """
  Request options that answer every request with `answer` and note it for the
  calling test, which reads the list with `requests/0`.
  """
  @spec recorded((Plug.Conn.t() -> Plug.Conn.t())) :: keyword()
  def recorded(answer) when is_function(answer, 1) do
    test_pid = self()

    [
      plug: fn conn ->
        send(test_pid, {__MODULE__, conn.host, conn.request_path})
        answer.(conn)
      end
    ]
  end

  @doc "The `{host, path}` of each request `recorded/1` answered since the last call, in order."
  @spec requests() :: [{String.t(), String.t()}]
  def requests do
    receive do
      {__MODULE__, host, path} -> [{host, path} | requests()]
    after
      0 -> []
    end
  end

  @doc "Answers `body` as JSON."
  @spec send_json(Plug.Conn.t(), term(), Plug.Conn.status()) :: Plug.Conn.t()
  def send_json(conn, body, status \\ 200),
    do: send_as(conn, "application/json", Jason.encode!(body), status)

  @doc "Answers the bytes `body` as `content_type`."
  @spec send_as(Plug.Conn.t(), String.t(), binary(), Plug.Conn.status()) :: Plug.Conn.t()
  def send_as(conn, content_type, body, status \\ 200),
    do: conn |> put_resp_content_type(content_type) |> send_resp(status, body)
end
