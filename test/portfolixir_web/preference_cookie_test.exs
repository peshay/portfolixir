defmodule PortfolixirWeb.PreferenceCookieTest do
  # `PortfolixirWeb.PreferenceCookie` alone: which cookie counts as a
  # remembered choice, and how one is written. The choices kept in one, and
  # that none is written before the login, are
  # plugs/preference_persistence_test.exs.
  use ExUnit.Case, async: true

  import PortfolixirWeb.PreferenceCookieHelpers, only: [cookie_pair: 2, remembered: 2]

  alias PortfolixirWeb.PreferenceCookie

  @name "portfolixir_view"

  # User story (security review 2026-10-12, K02):
  # As an operator who runs other web apps beside my instance on the same host
  # name, or behind the same parent domain,
  # I want only what my instance itself wrote taken as my choice,
  # so that no other origin that shares the name chooses what my pages show.
  #
  # Acceptance criteria:
  # - A value this server did not sign, or signed for another cookie, is none.
  # - A name sent twice is none, in either order and also with a value it
  #   signed: which came first is the planter's choice.
  test "a choice is one value under its name, signed for it" do
    own = cookie_pair(@name, "total")
    "portfolixir_locale=" <> signed_for_another = cookie_pair("portfolixir_locale", "7")

    for {name, headers, choice} <- [
          {"its own", [own], "total"},
          {"its own among others", ["a=1; #{own}; b=2"], "total"},
          {"none", ["a=1"], nil},
          {"an unsigned one", ["#{@name}=7"], nil},
          {"one signed for another cookie", ["#{@name}=#{signed_for_another}"], nil},
          {"a planted twin first", ["#{@name}=7; #{own}"], nil},
          {"a planted twin last", ["#{own}; #{@name}=7"], nil},
          {"a signed twin", ["#{cookie_pair(@name, "7")}; #{own}"], nil},
          {"a twin in a header of its own", ["#{@name}=7", own], nil}
        ] do
      assert {name, "http://wealth.example/" |> request(headers) |> PreferenceCookie.read(@name)} ==
               {name, choice}
    end
  end

  # User story (security review 2026-10-12, K02):
  # As an operator who reaches my instance over HTTPS,
  # I want a choice remembered under a name no other origin can set,
  # so that neither a sibling domain nor a page over plain HTTP stands for it.
  #
  # Acceptance criteria:
  # - Over HTTPS the name carries the prefix `__Host-`, which a browser takes
  #   only with `Secure`, without a domain and for the whole site; a cookie
  #   without it is not read there, nor one with it over plain HTTP.
  # - A choice is remembered for a year, and forgotten under the same name.
  test "over HTTPS only the host's own name is written and read" do
    host_name = "__Host-" <> @name
    plain = "http://wealth.example/"
    https = "https://wealth.example/"

    for {address, written, other} <- [{plain, @name, host_name}, {https, host_name, @name}] do
      stored = address |> request([]) |> PreferenceCookie.put(@name, "total")
      assert Map.keys(stored.resp_cookies) == [written]
      assert remembered(stored, written) == "total"

      cookie = stored.resp_cookies[written]
      assert Map.get(cookie, :secure, false) == (address == https)
      assert Map.take(cookie, ~w(domain path same_site)a) == %{path: "/", same_site: "Lax"}
      assert cookie.max_age == 365 * 24 * 60 * 60

      forgotten = address |> request([]) |> PreferenceCookie.delete(@name)
      assert Map.keys(forgotten.resp_cookies) == [written]
      assert remembered(forgotten, written) == :deleted

      both = [cookie_pair(written, "7") <> "; " <> cookie_pair(other, "8")]
      assert address |> request(both) |> PreferenceCookie.read(@name) == "7", address

      assert address |> request([cookie_pair(other, "8")]) |> PreferenceCookie.read(@name) == nil,
             address
    end
  end

  defp request(address, cookie_headers) do
    conn =
      :get
      |> Plug.Test.conn(address)
      |> Map.put(:secret_key_base, PortfolixirWeb.Endpoint.config(:secret_key_base))
      |> Plug.Test.init_test_session(%{})

    %{conn | req_headers: Enum.map(cookie_headers, &{"cookie", &1}) ++ conn.req_headers}
  end
end
