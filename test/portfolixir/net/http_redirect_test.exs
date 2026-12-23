defmodule Portfolixir.Net.HttpRedirectTest do
  # E25 S3, F27 (#888): the bounded client follows a redirect only through a
  # guard — every hop re-checks the URL policy against the client's own host
  # allow-list, a downgrade to plain http is refused, hops are capped, and a
  # header that could carry a credential never reaches another host. The
  # resolver in test config never touches DNS.
  use ExUnit.Case, async: true

  alias Portfolixir.Net.Http

  @start "https://a.example.com/start"

  # What a request carries beside the client's credentials.
  @kept ~w(accept accept-encoding host user-agent)

  # An upstream that sends the path of each request through `chain`, a map of
  # path to `Location`, and answers "final" to a path the map does not hold.
  # Each hop is reported with its headers.
  defp upstream(chain) do
    test_pid = self()

    fn conn ->
      url = %URI{scheme: "#{conn.scheme}", host: conn.host, port: conn.port}
      send(test_pid, {:hop, URI.to_string(%{url | path: conn.request_path}), conn.req_headers})

      case Map.fetch(chain, conn.request_path) do
        {:ok, location} ->
          conn |> Plug.Conn.put_resp_header("location", location) |> Plug.Conn.send_resp(302, "")

        :error ->
          Plug.Conn.send_resp(conn, 200, "final")
      end
    end
  end

  # The `{url, headers}` of each hop the upstream answered, in order.
  defp hops do
    receive do
      {:hop, url, headers} -> [{url, headers} | hops()]
    after
      0 -> []
    end
  end

  # User story:
  # As an operator whose instance fetches quotes, rates, search results and
  # logos from third parties,
  # I want a provider's redirect followed only when its target passes the same
  # URL policy a direct request would, on the provider's own hosts,
  # so that a hostile or impersonated provider cannot point my server at my
  # network, at another scheme or at a host of its choosing.
  #
  # Acceptance criteria:
  # - A redirect to a host outside the client's allow-list, to a non-public
  #   address, an allowed name's included, or to plain http makes no second
  #   request and is an error value.
  # - A redirect to an allowed public https host is followed.
  # - A relative Location is resolved against the current hop.
  test "follows a redirect only to a target the policy allows" do
    req =
      Http.new(max_bytes: 1_000, allowed_hosts: ["a.example.com", "b.example.com", ".test"])

    for {location, answer} <- [
          {"https://b.example.com/final", {:followed, "https://b.example.com/final"}},
          {"/relative", {:followed, "https://a.example.com/relative"}},
          {"https://evil.example.org/final", {:refused, :host_not_allowed}},
          {"http://a.example.com/final", {:refused, :scheme}},
          {"https://10.0.0.5/final", {:refused, :host_not_allowed}},
          {"https://user:pw@b.example.com/final", {:refused, :userinfo}},
          # The resolver answers a private address for this name.
          {"https://internal.test/final", {:refused, :private_address}}
        ] do
      result = Http.get(req, url: @start, plug: upstream(%{"/start" => location}))
      requested = Enum.map(hops(), &elem(&1, 0))

      case answer do
        {:followed, target} ->
          assert {:ok, %Req.Response{status: 200, body: "final"}} = result
          assert requested == [@start, target], location

        {:refused, reason} ->
          assert result == {:error, {:url_not_allowed, reason}}, location
          assert requested == [@start], location
      end
    end
  end

  # User story:
  # As an operator,
  # I want a redirect chain capped at a few hops,
  # so that a looping upstream costs a bounded number of requests.
  #
  # Acceptance criteria:
  # - A chain longer than the cap is {:error, :too_many_redirects}.
  # - The first request goes only to a host on the client's allow-list.
  test "caps the hops and refuses a first request outside the allow-list" do
    req = Http.new(max_bytes: 1_000, allowed_hosts: ["a.example.com"])
    loop = upstream(%{"/start" => "/start"})

    assert Http.get(req, url: @start, plug: loop) == {:error, :too_many_redirects}
    assert length(hops()) == 4

    for {url, reason} <- [
          {"https://evil.example.org/x", :host_not_allowed},
          {"http://a.example.com/x", :scheme}
        ] do
      assert Http.get(req, url: url, plug: loop) == {:error, {:url_not_allowed, reason}}, url
      assert hops() == [], url
    end
  end

  # User story (its last two criteria: the closing act's mutation re-run,
  # F27):
  # As an operator who configured a provider API key,
  # I want every header that could carry a credential dropped the moment a
  # redirect changes the origin,
  # so that my key is only ever sent to the provider it belongs to.
  #
  # Acceptance criteria:
  # - A same-host hop keeps the client's headers.
  # - After a host change only the user agent and accept headers survive:
  #   authorization, cookies and any client-specific key header are gone, and
  #   they stay gone if a later hop returns to the first host.
  # - A hop to another port of the same host is a hop to another origin.
  # - A credential handed to Req as the `auth` option rather than as a header
  #   is not rebuilt for another origin.
  test "a credential reaches only the hops before the first change of origin" do
    agent = {"user-agent", "portfolixir-test"}
    bearer = {"authorization", "Bearer synthetic"}
    keys = [bearer, {"cookie", "session=synthetic"}, {"x-synthetic-api-key", "synthetic-key"}]

    for {name, headers, options, chain, hops} <- [
          {"another host and back", keys, [],
           %{
             "/start" => "/same-host",
             "/same-host" => "https://b.example.com/other",
             "/other" => "https://a.example.com/back"
           },
           [
             {@start, keys},
             {"https://a.example.com/same-host", keys},
             {"https://b.example.com/other", []},
             {"https://a.example.com/back", []}
           ]},
          {"another port of the same host", keys, [],
           %{"/start" => "https://a.example.com:8443/other"},
           [{@start, keys}, {"https://a.example.com:8443/other", []}]},
          {"Req's auth option", [], [auth: {:bearer, "synthetic"}],
           %{"/start" => "https://b.example.com/other"},
           [{@start, [bearer]}, {"https://b.example.com/other", []}]}
        ] do
      req =
        Http.new(
          max_bytes: 1_000,
          allowed_hosts: ["a.example.com", "b.example.com"],
          headers: [agent | headers]
        )

      assert {:ok, %Req.Response{status: 200}} =
               Http.get(req, [url: @start, plug: upstream(chain)] ++ options)

      carried =
        for {url, headers} <- hops() do
          assert agent in headers, name
          {url, headers |> Enum.reject(&(elem(&1, 0) in @kept)) |> Enum.sort()}
        end

      assert carried == hops, name
    end
  end
end
