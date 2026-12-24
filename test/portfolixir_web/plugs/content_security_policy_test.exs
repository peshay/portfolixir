defmodule PortfolixirWeb.ContentSecurityPolicyTest do
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.PageHelpers, only: [document: 1]

  alias Portfolixir.LibSource
  alias PortfolixirWeb.ContentSecurityPolicy

  # User story (#382 — Sprint 11 Lane C):
  # As the operator of a self-hosted instance,
  # I want every browser page to carry a Content-Security-Policy that allows
  # only the instance's own scripts plus the root layout's inline scripts
  # through a per-request nonce,
  # so that a script injected into a page cannot run even where some
  # rendering escaped, and the Sobelow gate runs with no ignore.
  #
  # Acceptance criteria:
  # - A browser response carries a CSP whose script-src names 'self' and a
  #   nonce, with no 'unsafe-inline' and no 'unsafe-eval' among the sources.
  # - Every inline script the page answers with carries that request's nonce,
  #   the root layout's three among them, so a fourth cannot be left blocked.
  # - Two requests never share a nonce.
  # - The socket origin of the request's own host is allowed for connect-src.
  # - Phoenix's other secure headers stay.
  test "browser pages carry a nonce-bearing policy and the inline scripts use it",
       %{conn: conn} do
    response = get(conn, "/")
    [policy] = get_resp_header(response, "content-security-policy")

    assert [_, nonce] = Regex.run(~r{script-src 'self' 'nonce-([A-Za-z0-9+/=]+)'}, policy)
    refute policy =~ "unsafe-eval"
    refute Regex.match?(~r/script-src[^;]*unsafe-inline/, policy)
    assert policy =~ "default-src 'self'"
    assert policy =~ "object-src 'none'"
    assert policy =~ "base-uri 'self'"
    assert policy =~ "frame-ancestors 'self'"
    assert policy =~ "form-action 'self'"
    assert policy =~ "connect-src 'self' ws://www.example.com wss://www.example.com"

    inline = inline_scripts(response)
    assert Enum.reject(inline, fn {_id, own} -> own == nonce end) == []

    for id <- ~w(theme-boot live-view-client-script theme-control-script),
        do: assert(List.keymember?(inline, id, 0), "#{id} is no inline script of the page")

    [other] = conn |> get("/") |> get_resp_header("content-security-policy")
    refute other == policy

    assert get_resp_header(response, "x-content-type-options") == ["nosniff"]
    assert get_resp_header(response, "referrer-policy") == ["strict-origin-when-cross-origin"]
  end

  # User story:
  # As the operator,
  # I want the login page and the logout page to carry the same policy,
  # so that the open half of the browser surface is not the unprotected half.
  test "the open browser pipeline carries the policy too", %{conn: conn} do
    for path <- ["/login", "/logout"] do
      response = get(conn, path)
      [policy] = get_resp_header(response, "content-security-policy")
      assert [_, nonce] = Regex.run(~r{'nonce-([A-Za-z0-9+/=]+)'}, policy), path

      for {id, own} <- inline_scripts(response), do: assert(own == nonce, "#{path}: #{id}")
    end
  end

  test "the JSON API is unchanged: no browser policy on a JSON response", %{conn: conn} do
    response =
      conn
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/portfolios")

    assert json_response(response, 200)
    assert get_resp_header(response, "content-security-policy") == []
  end

  # The pipelines' static header (what Sobelow reads) and the per-request
  # policy are the same text apart from the nonce and the socket origin, so
  # the two cannot drift.
  test "the static policy is the per-request policy without its nonce and socket origin" do
    static = ContentSecurityPolicy.static_policy()
    dynamic = ContentSecurityPolicy.policy("n0nce+/=", "example.test:4000")

    assert dynamic
           |> String.replace(" 'nonce-n0nce+/='", "")
           |> String.replace(" ws://example.test:4000 wss://example.test:4000", "") == static

    assert static =~ "script-src 'self';"
    refute static =~ "nonce"
  end

  # User story:
  # As the operator,
  # I want both browser pipelines to set the static policy ahead of the plug
  # that replaces it,
  # so that a page which ever loses the plug still admits no foreign script.
  # Read from the router's source: an answered page shows the plug's policy.
  test "both browser pipelines set the static policy first" do
    router = "lib/portfolixir_web/router.ex" |> LibSource.read!() |> LibSource.parse!()

    {:%{}, _meta, headers} = LibSource.attributes(router).secure_headers
    policy = headers |> Map.new() |> Map.fetch!("content-security-policy")
    assert Macro.to_string(policy) == "PortfolixirWeb.ContentSecurityPolicy.static_policy()"

    plugs =
      for {:pipeline, _meta, [name, [do: {:__block__, _, plugs}]]} <- LibSource.nodes(router),
          name in [:browser, :browser_open],
          into: %{},
          do:
            {name,
             plugs
             |> Enum.map(&Macro.to_string/1)
             |> Enum.filter(&(&1 =~ ~r/secure_browser_headers|ContentSecurityPolicy/))}

    both = [
      "plug(:put_secure_browser_headers, @secure_headers)",
      "plug(PortfolixirWeb.ContentSecurityPolicy)"
    ]

    assert plugs == %{browser: both, browser_open: both}
  end

  test "a nonce is fresh, base64 and long enough per request" do
    nonces = for _ <- 1..20, do: ContentSecurityPolicy.generate_nonce()
    assert length(Enum.uniq(nonces)) == 20

    for nonce <- nonces do
      assert {:ok, bytes} = Base.decode64(nonce)
      assert byte_size(bytes) >= 16
    end
  end

  # User story:
  # As the operator reaching the instance under the host name I typed,
  # I want connect-src to name that host's own WebSocket origin, port
  # included, and never a character that did not come from a host name,
  # so that the LiveView client connects and the header stays a policy.
  test "connect-src names the host as the browser sent it, or falls back to the parsed host" do
    policy = fn conn ->
      conn
      |> ContentSecurityPolicy.call([])
      |> get_resp_header("content-security-policy")
      |> hd()
    end

    sent = build_conn() |> host_header("portfolio.local:4000") |> policy.()
    assert sent =~ "connect-src 'self' ws://portfolio.local:4000 wss://portfolio.local:4000;"

    # Not a host name: the parsed host and its non-standard port instead.
    fallback = %{build_conn() | port: 4000} |> host_header("evil host/;") |> policy.()
    assert fallback =~ "connect-src 'self' ws://www.example.com:4000 wss://www.example.com:4000;"
    refute fallback =~ "evil"

    # A standard port is not spelled out.
    standard = %{build_conn() | port: 443} |> policy.()
    assert standard =~ "connect-src 'self' ws://www.example.com wss://www.example.com;"
  end

  # User story (security review 2026-10-12, H38; board 01 of
  # ux-design-2026-10-27):
  # As the operator choosing a logo file in the Manage-logo dialog,
  # I want the chosen image to preview,
  # so that I see the file before it is stored.
  #
  # Acceptance criteria:
  # - img-src admits exactly 'self', data: and blob: (the upload preview's
  #   object URL), in the per-request and the static policy alike; no
  #   foreign origin and no scheme wildcard.
  test "img-src admits the page's own blob: images for the logo upload's preview",
       %{conn: conn} do
    [policy] = conn |> get("/") |> get_resp_header("content-security-policy")

    for header <- [policy, ContentSecurityPolicy.static_policy()] do
      assert [_, sources] = Regex.run(~r/(?:^|; )img-src ([^;]+)/, header)
      assert String.split(sources) == ["'self'", "data:", "blob:"]
    end
  end

  # The scripts a page runs from its own text, each with its nonce. One with a
  # `src` is the policy's 'self', and a JSON payload runs nothing.
  defp inline_scripts(response) do
    for {"script", attributes, _text} <- scripts(response),
        attributes = Map.new(attributes),
        not is_map_key(attributes, "src") and attributes["type"] != "application/json",
        do: {attributes["id"], attributes["nonce"]}
  end

  defp scripts(response),
    do: response |> html_response(200) |> document() |> Floki.find("script")

  # The raw header as a browser sends it; Plug.Conn.put_req_header/3 refuses
  # the host header in tests, and the plug reads the header, not the field.
  defp host_header(conn, value),
    do: %{conn | req_headers: [{"host", value} | conn.req_headers]}
end
