defmodule PortfolixirWeb.ViewScopeTest do
  # `PortfolixirWeb.ViewScope` alone: what a request's `?view=` and its
  # remembered choice leave for the page and for the next request. Which
  # requests may change the choice at all is preference_persistence_test.exs;
  # what a page does with it is live/view_scope_test.exs.
  use ExUnit.Case, async: true

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3, remembered: 2]

  alias PortfolixirWeb.ViewScope

  # User story (issue #446, ADR-0024):
  # As a local portfolio maintainer,
  # I want the view I picked kept from page to page, Everything included,
  # so that every page shows the same slice of my wealth until I pick another.
  #
  # Acceptance criteria:
  # - A view's id and an explicit Everything are kept in the session, for this
  #   request, and in the cookie, for the next ones. Everything is a choice of
  #   its own: "never chose" falls back to the default view, it does not.
  # - A value that names no view clears the choice.
  # - Without a choice on the address the session takes the cookie's, whatever
  #   it held before, and the cookie stays as it is.
  test "a choice is kept, one that names no view clears it, and none keeps the last" do
    table = [
      # {query, cookie sent, session afterwards, cookie written}
      {"view=7", nil, 7, "7"},
      {"view=7", "42", 7, "7"},
      {"view=%207%20", nil, 7, "7"},
      {"view=total", nil, "total", "total"},
      {"view=not-a-number", "42", nil, :deleted},
      {"view=7x", "42", nil, :deleted},
      {"view=0", "42", nil, :deleted},
      {"view=-7", "42", nil, :deleted},
      {"view=", "42", nil, :deleted},
      {"view[]=7", "42", nil, :deleted},
      {"", "42", 42, nil},
      {"", "total", "total", nil},
      {"", "garbage", nil, nil},
      {"", nil, nil, nil}
    ]

    for {query, cookie, session, written} <- table do
      conn = request(query, cookie)

      assert {Plug.Conn.get_session(conn, "active_view_id"), remembered(conn, "portfolixir_view")} ==
               {session, written},
             "?#{query} with the cookie #{inspect(cookie)}"
    end
  end

  # A request of the instance's own page, whose session still holds a view
  # from before.
  defp request(query, cookie) do
    conn =
      :get
      |> Plug.Test.conn("/?" <> query)
      |> Map.put(:secret_key_base, PortfolixirWeb.Endpoint.config(:secret_key_base))
      |> Plug.Conn.put_req_header("sec-fetch-site", "same-origin")

    conn = if cookie, do: put_preference_cookie(conn, "portfolixir_view", cookie), else: conn

    conn
    |> Plug.Test.init_test_session(%{"active_view_id" => 99})
    |> ViewScope.call(ViewScope.init([]))
  end
end
