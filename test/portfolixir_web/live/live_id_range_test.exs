defmodule PortfolixirWeb.LiveIdRangeTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  # It opens every live route.
  @moduletag :sweep

  @past_bigint "99999999999999999999999"

  @id_keys ~w(id security_id classification_id category_id transaction_id view_id view
              security_ids)

  # User story (#855, the #840 guarantee extended to the pages):
  # As the operator following a link with a mangled id,
  # I want the page to open without it rather than answer a server error,
  # so that a bad URL costs me nothing but the id.
  #
  # Acceptance criteria:
  # - On every live route, an id-shaped query parameter past the bigint range
  #   is dropped by a redirect to the same page without it — never an HTTP
  #   500 on the static render or a crash on the connected one.
  # - An in-range id and a malformed one keep the answer they had.
  test "an id past the bigint range never reaches the database from a page", %{conn: conn} do
    pages = Enum.reject(live_routes(), &String.contains?(&1, ":"))
    assert "/securities" in pages

    for path <- pages, key <- @id_keys do
      url = "#{path}?#{key}=#{@past_bigint}"

      case live(conn, url) do
        {:ok, _view, _html} ->
          flunk("#{url} rendered with the out-of-range id instead of dropping it")

        {:error, {kind, %{to: to}}} when kind in [:redirect, :live_redirect] ->
          refute to =~ @past_bigint, "#{url} redirected with the id still in it: #{to}"
          assert URI.parse(to).path == path
      end
    end

    # The static render too: an HTTP 302, never a 500.
    conn = get(conn, "/securities?id=#{@past_bigint}")
    assert redirected_to(conn, 302) == "/securities"

    # An in-range unknown id keeps its old answer (the page renders).
    assert {:ok, _view, _html} = live(build_conn(), "/securities?id=999999")
  end

  # User story (E25 S4, F16):
  # As the operator following a link with a mangled path id,
  # I want the page to send me to its index whatever else the URL carries,
  # so that no query key can make the guard mistake a path id for its own.
  #
  # Acceptance criteria:
  # - A path id past the range redirects to the route's index even when the
  #   query carries a key of the same name, in range or not.
  # - The guard reads which params are path params from the router's match,
  #   so every path param of every live route is checked.
  test "an out-of-range path id redirects to the index regardless of query keys", %{conn: conn} do
    with_id = Enum.filter(live_routes(), &String.contains?(&1, ":"))
    assert "/securities/:id" in with_id and "/classifications/:id" in with_id

    for route <- with_id,
        query <- ["", "?id=1", "?id=#{@past_bigint}", "?id=abc", "?id[]=1"] do
      path = String.replace(route, ~r/:\w+/, @past_bigint)
      index = Path.dirname(path)
      assert {:error, {kind, %{to: to}}} = live(conn, path <> query)
      assert kind in [:redirect, :live_redirect]
      assert URI.parse(to).path == index, "#{path}#{query} went to #{to}"

      conn = get(build_conn(), path <> query)
      assert redirected_to(conn, 302) =~ index
    end
  end

  # Every live route of the router, so a page added later is asked too.
  defp live_routes do
    PortfolixirWeb.Router.__routes__()
    |> Enum.filter(&(&1.plug == Phoenix.LiveView.Plug))
    |> Enum.map(& &1.path)
    |> Enum.uniq()
  end
end
