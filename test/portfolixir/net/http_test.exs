defmodule Portfolixir.Net.HttpTest do
  # Issue #763: every outbound client is built through one bounded Req —
  # a body cap enforced while streaming, a connect timeout, and a deadline on
  # the whole request — so a slow or oversized upstream costs at most the cap.
  use ExUnit.Case, async: true

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0]

  alias Portfolixir.Net.Http

  @hosts ["upstream.test"]
  @url "https://upstream.test/x"

  # User story:
  # As an operator whose instance fetches from third parties on a schedule,
  # I want an oversized response cut off at a byte cap while it streams,
  # so that a misbehaving upstream cannot fill the instance's memory.
  #
  # Acceptance criteria:
  # - A body under the cap arrives intact and is still JSON-decoded.
  # - A body over the cap is cut and reported as an error naming both sizes,
  #   not a response.
  # - A Content-Length over the cap is refused before the body is read; one
  #   that is not a number is ignored.
  test "a body arrives whole up to the byte cap and is refused past it" do
    req = Http.new(max_bytes: 100, allowed_hosts: @hosts)
    at_cap = String.duplicate("a", 100)
    json = [{"content-type", "application/json"}]

    for {name, headers, body, answer} <- [
          {"at the cap", [], at_cap, {:ok, at_cap}},
          {"JSON", json, ~s({"a": 1}), {:ok, %{"a" => 1}}},
          {"a declared length that is no number", [{"content-length", "not-a-number"}], "ok",
           {:ok, "ok"}},
          {"a byte over the cap", [], at_cap <> "a", {:error, 101}},
          {"a declared length over the cap", [{"content-length", "5000"}], "ok", {:error, 5000}}
        ] do
      plug = fn conn ->
        conn |> Plug.Conn.merge_resp_headers(headers) |> Plug.Conn.send_resp(200, body)
      end

      answered =
        case Http.get(req, url: @url, plug: plug) do
          {:ok, %Req.Response{status: 200, body: body}} -> {:ok, body}
          {:error, %Http.BodyTooLarge{limit: 100, size: size}} -> {:error, size}
        end

      assert answered == answer, name
    end

    assert Exception.message(%Http.BodyTooLarge{limit: 10, size: 20}) ==
             "upstream body of 20 bytes exceeds the 10-byte cap"
  end

  # User story:
  # As an operator,
  # I want a hung upstream to cost a bounded wall-clock time,
  # so that a scheduler tick or an API call never waits forever on a socket
  # that trickles one byte per receive timeout.
  #
  # Acceptance criteria:
  # - A request that does not finish inside the deadline returns {:error, :deadline}.
  # - A redirect chain runs under one deadline, not one per hop.
  test "one deadline bounds a hung request and a whole redirect chain" do
    hung = fn conn ->
      Process.sleep(:infinity)
      conn
    end

    # Two hops of 40 ms pass a deadline of 100 ms, the four of the hop cap do not.
    chain = fn conn ->
      Process.sleep(40)
      conn |> Plug.Conn.put_resp_header("location", "/next") |> Plug.Conn.send_resp(302, "")
    end

    for {name, deadline_ms, plug} <- [
          {"a hung request", 50, hung},
          {"a slow chain", 100, chain}
        ] do
      req = Http.new(max_bytes: 100, allowed_hosts: @hosts, deadline_ms: deadline_ms)
      assert Http.get(req, url: @url, plug: plug) == {:error, :deadline}, name
    end
  end

  # User story:
  # As an operator whose sync runs on a schedule,
  # I want a request its provider refused sent once,
  # so that an upstream in trouble is not asked again within the same tick.
  #
  # Acceptance criteria:
  # - An answered 503, which Req by itself would ask again, is the response
  #   after one request.
  test "an answered 503 is requested once" do
    req = Http.new(max_bytes: 100, allowed_hosts: @hosts)
    answer = recorded(&Plug.Conn.send_resp(&1, 503, ""))

    assert {:ok, %Req.Response{status: 503}} = Http.get(req, [url: @url] ++ answer)
    assert requests() == [{"upstream.test", "/x"}]
  end

  # User story:
  # As a caller of a bounded client,
  # I want a failure inside the adapter returned as a value,
  # so that a scheduler tick never crashes on one upstream.
  #
  # Acceptance criteria:
  # - An exception or an exit inside the request is {:error, term}.
  test "adapter failures are values" do
    req = Http.new(max_bytes: 100, allowed_hosts: @hosts)

    assert {:error, %RuntimeError{message: "boom"}} =
             Http.get(req, url: @url, plug: fn _conn -> raise "boom" end)

    assert {:error, {:exit, :boom}} = Http.get(req, url: @url, plug: fn _conn -> exit(:boom) end)
  end
end
