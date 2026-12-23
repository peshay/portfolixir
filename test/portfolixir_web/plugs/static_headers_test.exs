defmodule PortfolixirWeb.StaticHeadersTest do
  # Plug.Static runs ahead of the router, and the endpoint answers some
  # requests without it, so the browser pipeline's headers reach neither.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.LogoFixtures, only: [store_logo!: 0]

  # User story (#763; E25 S7, F07):
  # As an operator with the UI open in one tab,
  # I want my stored logos and the app's own assets served as what they are
  # and refused to any other site,
  # so that a browser never re-interprets a stored file, and a page elsewhere
  # cannot probe which companies I hold by loading their logos from my
  # instance.
  #
  # Acceptance criteria:
  # - Every static asset, a stored logo and a page carry
  #   x-content-type-options: nosniff and cross-origin-resource-policy:
  #   same-origin.
  test "assets, stored logos and pages are neither sniffed nor embedded elsewhere",
       %{conn: conn} do
    for path <- [
          "/app.css",
          "/favicon.svg",
          "/vendor/phoenix.min.js",
          "/vendor/phoenix_live_view.min.js",
          "/security_logos/#{store_logo!()}",
          "/login"
        ] do
      response = get(conn, path)
      assert response.status == 200, path
      assert get_resp_header(response, "x-content-type-options") == ["nosniff"], path
      assert get_resp_header(response, "cross-origin-resource-policy") == ["same-origin"], path
    end
  end

  # User story (E25 S7, F07; closing-act finding SR-1):
  # As an operator relying on SECURITY.md's word that every browser response
  # carries a Content-Security-Policy and Cross-Origin-Resource-Policy,
  # I want the responses the router never builds — the error page of an
  # unknown path, the refusal of a foreign Host, the answer to a body the
  # parser refuses — to carry them too,
  # so that the claim holds for every response rather than every routed one.
  #
  # Acceptance criteria:
  # - An unknown path answers 404 with cross-origin-resource-policy
  #   same-origin and the static content-security-policy.
  # - A request under a foreign Host answers 421 with both.
  # - A malformed JSON body answers 400 with both; asked for JSON, with the
  #   resource policy and no browser policy, as every JSON answer.
  # - A page keeps its per-request policy: the nonce, not the static text.
  test "every response carries the resource policy and a content-security-policy",
       %{conn: conn} do
    static = PortfolixirWeb.ContentSecurityPolicy.static_policy()

    unknown = conn |> put_req_header("accept", "text/html") |> get("/no/such/page")
    foreign = get(%{conn | host: "foreign.example"}, "/login")

    for {name, status, answer, policies} <- [
          {"an unknown path", 404, {unknown.status, unknown.resp_headers}, [static]},
          {"a foreign Host", 421, {foreign.status, foreign.resp_headers}, [static]},
          {"an unreadable body, asked for a page", 400, unreadable(conn, "text/html"), [static]},
          {"an unreadable body, asked for JSON", 400, unreadable(conn, "application/json"), []}
        ] do
      assert {^status, headers} = answer, name
      assert {"cross-origin-resource-policy", "same-origin"} in headers, name
      assert for({"content-security-policy", policy} <- headers, do: policy) == policies, name
    end

    [page_policy] = conn |> get("/login") |> get_resp_header("content-security-policy")
    assert page_policy =~ "'nonce-"
  end

  defp unreadable(conn, accept) do
    {status, headers, _body} =
      assert_error_sent(400, fn ->
        conn
        |> put_req_header("accept", accept)
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/portfolios", "{not json")
      end)

    {status, headers}
  end
end
