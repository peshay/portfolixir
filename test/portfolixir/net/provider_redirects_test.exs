defmodule Portfolixir.Net.ProviderRedirectsTest do
  # E25 S3, F27 (#888): every provider adapter is built on the bounded client,
  # so every adapter inherits its redirect guard. The upstream here answers
  # each adapter's every request with a redirect to a target the policy
  # refuses.
  use ExUnit.Case, async: true

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_json: 2]

  alias Portfolixir.Net.AdapterCalls

  @landing "/redirect-landing"

  # User story:
  # As an operator whose instance syncs quotes and rates and searches and
  # looks up logos at third parties,
  # I want no provider able to move a request of mine with a redirect,
  # so that an impersonated or hostile provider cannot turn my scheduled sync
  # into a request to my own network or to a host of its choosing.
  #
  # Acceptance criteria:
  # - For every adapter request, a redirect to another host, to a private
  #   address or to plain http is refused: the landing target is never
  #   requested and the adapter returns an error or not-found, never data.
  test "no adapter follows a redirect the URL policy refuses" do
    # The plug answers any host, so a followed downgrade to plain http on the
    # adapter's own host would show by its path.
    targets = [
      {"another host", fn _own_host -> "https://elsewhere.test" end},
      {"a private address", fn _own_host -> "https://10.0.0.5" end},
      {"plain http", fn own_host -> "http://#{own_host}" end}
    ]

    for {adapter, call} <- AdapterCalls.all(), {target, origin} <- targets do
      name = "#{adapter}, redirected to #{target}"

      result =
        call.(
          recorded(fn
            %{request_path: @landing} = conn ->
              send_json(conn, %{})

            conn ->
              conn
              |> Plug.Conn.put_resp_header("location", origin.(conn.host) <> @landing)
              |> Plug.Conn.send_resp(302, "")
          end)
        )

      refute match?({:ok, [_ | _]}, result), "#{name}, returned data: #{inspect(result)}"
      refute match?({:ok, url} when is_binary(url), result), "#{name}: #{inspect(result)}"
      refute match?({:ok, %{}}, result), "#{name}: #{inspect(result)}"

      requests = requests()
      assert requests != [], "#{name}: no request at all"
      refute Enum.any?(requests, fn {_host, path} -> path == @landing end), "#{name}: followed"
    end
  end
end
