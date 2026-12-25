defmodule PortfolixirWeb.ClassificationsLocalLinksTest do
  # Not async: the logged-in cases set the UI password, which the node shares.
  use PortfolixirWeb.ConnCase

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [tree!: 1, view!: 2]
  import PortfolixirWeb.PageHelpers, only: [settle: 1]

  alias Portfolixir.Auth.Throttle

  @origin "http://www.example.com"
  @past_bigint "99999999999999999999"
  @password "local-links-synthetic-password"

  # The hrefs of the locale switch and the view chips, by their ids.
  defp control_hrefs(html, ids) do
    doc = Floki.parse_document!(html)

    for id <- ids do
      case Floki.attribute(doc, "a##{id}", "href") do
        [href] -> {id, href}
        other -> flunk("expected exactly one a##{id}, got #{inspect(other)}")
      end
    end
  end

  # Where a browser goes when the link is clicked on a page at `page_url`.
  defp resolved_host(page_url, href), do: URI.merge(page_url, href).host

  # The named links of the page at `page_url` that a browser takes off the
  # instance, and every link of it that names a host without a scheme.
  defp leaving(page_url, html, ids) do
    controls =
      for {id, href} <- control_hrefs(html, ids),
          resolved_host(page_url, href) != "www.example.com",
          do: {page_url, id, href}

    hostless =
      for href <- html |> Floki.parse_document!() |> Floki.attribute("a", "href"),
          String.starts_with?(href, "//"),
          do: {page_url, "a", href}

    controls ++ hostless
  end

  # User story (security review 2026-10-12, H26):
  # As the operator clicking the language switch or a view chip on the
  # Classifications page,
  # I want every such link to point at a path on my own instance,
  # so that a control that looks like the app's own never leaves it, however
  # the address I opened was spelled.
  #
  # Acceptance criteria:
  # - The page builds its links from its route, never from the request's raw
  #   path: the locale and view hrefs are local paths under /classifications,
  #   on the static and the connected render, open UI or logged in.
  # - No link on the page is scheme-relative.
  # - The id-range guard builds its redirect from a normalised path, so an
  #   address the router accepts answers its redirect, never a 500.
  describe "the Classifications page links are local paths" do
    test "the list and the new form link the languages to the instance", %{conn: conn} do
      leaving =
        for path <- ["//classifications", "///classifications", "//classifications/new"] do
          response = get(conn, @origin <> path)
          assert response.request_path == path
          leaving(@origin <> path, html_response(response, 200), ~w(locale-en locale-de))
        end

      assert List.flatten(leaving) == []
    end

    test "a tree under a view links languages and views to its own path, static and connected",
         %{conn: conn} do
      tree = tree!("Synthetic Tree")
      view = view!("Synthetic View", :all)
      page = "#{@origin}//classifications/#{tree.id}"
      ids = ["locale-en", "locale-de", "view-switch-total", "view-switch-#{view.id}"]

      {:ok, live_view, static_html} = live(conn, page)

      for {drawing, html} <- [static: static_html, connected: live_view |> settle() |> render()] do
        assert {drawing, leaving(page, html, ids)} == {drawing, []}

        elsewhere =
          Enum.reject(control_hrefs(html, ids), fn {_id, href} ->
            String.starts_with?(href, "/classifications/#{tree.id}?")
          end)

        assert {drawing, elsewhere} == {drawing, []}
      end
    end
  end

  describe "with a UI password configured" do
    setup do
      previous = Application.get_env(:portfolixir, :ui_password)
      Application.put_env(:portfolixir, :ui_password, @password)
      on_exit(fn -> Application.put_env(:portfolixir, :ui_password, previous) end)
      :ok
    end

    test "an unauthenticated request returns to the root", %{conn: conn} do
      response = get(conn, @origin <> "//classifications")
      assert redirected_to(response) == "/login?to=%2F"
    end

    test "a logged-in operator gets local links too", %{conn: conn} do
      Throttle.success(:ui, Throttle.source_key(conn.remote_ip))
      logged_in = post(conn, "/login", %{"session" => %{"password" => @password}})
      assert redirected_to(logged_in) == "/"

      authed =
        conn
        |> Phoenix.ConnTest.recycle()
        |> Map.put(:remote_ip, conn.remote_ip)
        |> Plug.Test.init_test_session(Plug.Conn.get_session(logged_in))

      page = @origin <> "//classifications"
      html = authed |> get(page) |> html_response(200)
      assert leaving(page, html, ~w(locale-en locale-de)) == []
    end
  end

  describe "the id-range guard" do
    test "an out-of-range query id redirects to the normalised page, never a 500" do
      url = "#{@origin}//securities?id=#{@past_bigint}"

      {result, _log} =
        with_log(fn ->
          try do
            {:ok, get(build_conn(), url)}
          rescue
            exception -> {:raised, exception}
          end
        end)

      response =
        case result do
          {:ok, response} -> response
          {:raised, exception} -> flunk("#{url} raised: " <> Exception.message(exception))
        end

      assert redirected_to(response, 302) == "/securities"
    end
  end
end
