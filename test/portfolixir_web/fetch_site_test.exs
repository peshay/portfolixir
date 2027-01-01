defmodule PortfolixirWeb.FetchSiteTest do
  # `PortfolixirWeb.FetchSite` alone: which requests may change what the
  # browser remembers. That a remembered view, benchmark, language and privacy
  # mode ask it is plugs/preference_persistence_test.exs and
  # plugs/privacy_mode_test.exs.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.FetchSite

  # A LAN address the operator reaches the instance at, over plain HTTP.
  @lan "http://192.0.2.10:4000"

  # User story (E25 S7, F18; security review 2026-10-12, H41):
  # As an operator whose browser also visits other sites,
  # I want only my own requests to change what my instance remembers for me,
  # so that a link on another site changes at most the page it opens.
  #
  # Acceptance criteria:
  # - Where the browser says where a request came from, that decides: my
  #   instance's own pages and the address bar may, any other site may not,
  #   whatever else the request says.
  # - A browser says so to HTTPS and to loopback, so a request without the
  #   word is an older browser or a script there, and may.
  # - To plain HTTP elsewhere no browser says so; there only a request whose
  #   Referer names this instance's scheme, host and port may.
  test "the browser's word decides where it gives one" do
    for {origin, label, referer, remembered} <- [
          {@lan, "same-origin", nil, true},
          {@lan, "none", nil, true},
          {@lan, " Same-Origin ", nil, true},
          {@lan, "same-site", nil, false},
          {@lan, "cross-site", nil, false},
          {@lan, "cross-site", @lan <> "/transactions", false},
          {@lan, "", @lan <> "/transactions", false},
          {"http://localhost:4000", "cross-site", nil, false},
          {"https://wealth.example", "cross-site", nil, false}
        ] do
      assert {origin, label, referer, remember?(origin, label, referer)} ==
               {origin, label, referer, remembered}
    end
  end

  test "without it, HTTPS, loopback and the instance's own Referer may" do
    for {name, origin, referer, remembered} <- [
          {"HTTPS", "https://wealth.example", nil, true},
          {"HTTPS from another site", "https://wealth.example", "https://other.example/", true},
          {"localhost", "http://localhost:4000", nil, true},
          {"localhost in capitals", "http://LOCALHOST:4000", nil, true},
          {"a name under localhost", "http://wealth.localhost:4000", nil, true},
          {"the loopback address", "http://127.0.0.1:4000", nil, true},
          {"another loopback address", "http://127.8.8.8:4000", nil, true},
          {"the IPv6 loopback address", "http://[::1]:4000", nil, true},
          {"a name that ends like localhost", "http://notlocalhost:4000", nil, false},
          {"a name that begins like localhost", "http://localhost.example:4000", nil, false},
          {"a name that begins like the address", "http://127.0.0.1.example:4000", nil, false},
          {"another IPv6 address", "http://[2001:db8::1]:4000", nil, false},
          {"the LAN without a Referer", @lan, nil, false},
          {"the LAN from its own page", @lan, @lan <> "/securities?tab=quotes", true},
          {"a name in other letters", "http://wealth.lan:4000", "http://Wealth.LAN:4000/", true},
          {"an IPv6 address from its own page", "http://[2001:db8::1]:4000",
           "http://[2001:db8::1]:4000/", true},
          {"the LAN from another site", @lan, "http://other.example/", false},
          {"a host that begins like the LAN's", @lan, "http://192.0.2.10.other.example:4000/",
           false},
          {"another port of the LAN's host", @lan, "http://192.0.2.10:4001/transactions", false},
          {"another scheme of the LAN's host", @lan, "https://192.0.2.10:4000/", false},
          {"the LAN's address in another site's path", @lan,
           "http://other.example/http://192.0.2.10:4000/", false},
          {"a Referer without a host", @lan, "/transactions", false},
          {"a Referer that is no address", @lan, "not a url", false}
        ] do
      assert {name, remember?(origin, nil, referer)} == {name, remembered}
    end
  end

  defp remember?(origin, label, referer) do
    headers = [{"sec-fetch-site", label}, {"referer", referer}]

    :get
    |> Plug.Test.conn(origin <> "/?view=7")
    |> Plug.Conn.merge_req_headers(for {name, value} <- headers, value, do: {name, value})
    |> FetchSite.remember?()
  end
end
