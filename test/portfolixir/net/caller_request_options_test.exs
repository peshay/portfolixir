defmodule Portfolixir.Net.CallerRequestOptionsTest do
  # #1356 (Sprint 27's SEC1 fixer on #1422): the Yahoo, ECB and logo adapters
  # merged whatever `req:` options their caller handed them into the bounded
  # request -- another base URL, headers, a plug. Each stayed host-bound by
  # its allow-list, so nothing escaped, but the news fetcher had already
  # stopped taking any. Now they take one option from a caller, a test's
  # `plug:`, and only where the configuration allows it
  # (`config :portfolixir, Portfolixir.Net.TestPlug, allow: true`, the test
  # configuration's); anything else is refused before a request is built.
  #
  # async: false -- one case turns the configuration's allowance off.
  # Every name and answer is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0]

  alias Portfolixir.Fx.RateSync.Ecb
  alias Portfolixir.Net.AdapterCalls
  alias Portfolixir.Net.TestPlug

  # A test's transport: it reports every request and answers 404.
  defp stub, do: recorded(&Plug.Conn.send_resp(&1, 404, ""))

  # The call is refused: it raises ArgumentError naming the option, or an
  # adapter that turns its own exceptions into a value answers an error.
  defp assert_refused(name, call, options) do
    result =
      try do
        call.(options)
      rescue
        error in ArgumentError ->
          assert Exception.message(error) =~ "takes no request option from its caller", name
          :raised
      end

    assert result == :raised or match?({:error, _}, result), "#{name}: #{inspect(result)}"
    assert requests() == [], "#{name} sent a request"
  end

  # User story (#1356):
  # As the operator whose instance asks Yahoo, the ECB, Wikipedia,
  # companieslogo.com, CoinGecko and the Portfolio Performance search,
  # I want each adapter to send only the request it builds itself,
  # so that no caller can add a host, a header or a transport to it.
  #
  # Acceptance criteria:
  # - A caller's base URL, header or any option beside a plug is refused,
  #   plug included, and no request is made.
  # - Without the configuration's allowance a caller's plug alone is
  #   refused too, and no request is made.
  # - With it, a test's plug alone still answers the adapter's request.
  test "every adapter refuses a caller's request options and sends no request" do
    header = [headers: [{"x-caller", "synthetic"}]]

    for {name, call} <- AdapterCalls.all(),
        options <- [stub() ++ [base_url: "https://elsewhere.test"] ++ header, header] do
      assert_refused(name, call, options)
    end
  end

  test "a caller's plug is refused unless the configuration allows a test's" do
    allowed = Application.fetch_env!(:portfolixir, TestPlug)
    on_exit(fn -> Application.put_env(:portfolixir, TestPlug, allowed) end)

    Application.put_env(:portfolixir, TestPlug, allow: false)
    for {name, call} <- AdapterCalls.all(), do: assert_refused(name, call, stub())

    # Allowed, as the test configuration has it: the plug answers.
    Application.put_env(:portfolixir, TestPlug, allowed)
    assert {:error, _} = Ecb.fetch(req: stub())
    assert [{"www.ecb.europa.eu", _path}] = requests()
  end
end
