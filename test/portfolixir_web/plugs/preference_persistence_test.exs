defmodule PortfolixirWeb.PreferencePersistenceTest do
  # The view, the benchmarks and the language a request carries, and what the
  # instance remembers of them, across the plugs, the login and the pages.
  # Which requests may change it is fetch_site_test.exs, which cookie counts
  # preference_cookie_test.exs, which values are a choice view_scope_test.exs
  # and benchmark_scope_test.exs beside this file.
  #
  # Not async: the password and the allowed hosts hold for every process.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 0, tree!: 1, view!: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2]

  import PortfolixirWeb.PreferenceCookieHelpers,
    only: [put_preference_cookie: 3, remembered: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Settings
  alias PortfolixirWeb.BenchmarkScope
  alias PortfolixirWeb.HostGuard
  alias PortfolixirWeb.LiveBenchmarkScope
  alias PortfolixirWeb.LiveLocale
  alias PortfolixirWeb.LiveViewScope
  alias PortfolixirWeb.UiAuth
  alias PortfolixirWeb.ViewScope

  @password "correct-horse-battery-staple"

  # One value for each of the three, as a link carries them.
  @choice "view=7&benchmark[]=security:9&locale=de"
  # And one that names none of them: a view and a rate it clears.
  @no_choice "view=nope&benchmark_rate=&locale=xx"

  setup do
    before =
      for key <- [:ui_password, HostGuard], do: {key, Application.get_env(:portfolixir, key)}

    on_exit(fn ->
      for {key, value} <- before, do: Application.put_env(:portfolixir, key, value)
    end)
  end

  defp set_password(value), do: Application.put_env(:portfolixir, :ui_password, value)

  defp from(conn, site), do: put_req_header(conn, "sec-fetch-site", site)

  # The browser that remembers its operator's own three choices.
  defp own_choices(conn) do
    conn
    |> put_preference_cookie("portfolixir_view", "total")
    |> put_preference_cookie("portfolixir_benchmarks", "rate:0.02")
    |> put_preference_cookie("portfolixir_locale", "en")
  end

  # What the response wrote under the three cookies; nil where it wrote none.
  defp written(response) do
    for name <- ~w(view benchmarks locale), do: remembered(response, "portfolixir_" <> name)
  end

  # What the next page of this browser is opened with.
  defp session(response) do
    for key <- [ViewScope.session_key(), BenchmarkScope.session_key(), "locale"],
        do: get_session(response, key)
  end

  defp language(response), do: response |> html_response(200) |> attribute("html", "lang")

  # User story (E25 S7, F18, and its review round, S7E-4):
  # As an operator whose browser also visits other sites,
  # I want a view, benchmark or language in another site's link to hold for the
  # page it opens at most,
  # so that no other site can rewrite what my instance remembers for me.
  #
  # Acceptance criteria:
  # - Such a request writes and deletes no preference cookie, also where its
  #   value would clear one; the session keeps the stored choices, and the
  #   next page reads them.
  # - The page itself is answered in the language it asks for.
  test "another site's link leaves the remembered choices as they were", %{conn: conn} do
    for site <- ["cross-site", "same-site"],
        {query, language} <- [{@choice, "de"}, {@no_choice, "en"}] do
      response = conn |> own_choices() |> from(site) |> get("/?" <> query)

      assert {site, query, language(response), written(response), session(response)} ==
               {site, query, language, [nil, nil, nil], ["total", ["rate:0.02"], "en"]}

      next = response |> recycle() |> from("same-origin") |> get("/")
      assert {language(next), session(next)} == {"en", ["total", ["rate:0.02"], "en"]}
    end
  end

  # User story (E25 S7 review round, S7E-2 and S7E-4):
  # As an operator who opened a page from another site's link,
  # I want its view and language to stay on that page, and the page's own links
  # not to carry them along,
  # so that my next click shows what I chose myself, and does not make the
  # foreign view my remembered one.
  #
  # Acceptance criteria:
  # - The page shows the carried view and language also once its socket is
  #   connected; the language's link and the privacy switch's name no view, with
  #   and without another parameter beside it.
  # - A live navigation from it shows the remembered view and language.
  # - On a page whose view is the remembered one, switching the language keeps
  #   it (ADR-0024).
  test "a foreign view and language end with their page", %{conn: conn} do
    targets = targets!()
    view = view!("Retirement", [])
    foreign = conn |> own_choices() |> from("cross-site")

    for other <- ["", "edit=targets&"] do
      page = open(foreign, "#{targets}?#{other}view=#{view.id}&locale=de")
      assert text(page, "[data-role='active-view']") =~ view.name
      assert attribute(page, "nav.locale-switcher", "aria-label") == "Sprache"

      for link <- ["#locale-en", "#privacy-mode"],
          do: refute(attribute(page, link, "href") =~ "view=", "#{link} beside #{other}")

      {:ok, next, _html} = live_redirect(page, to: targets)
      assert has_element?(next, "#view-switch-total.is-active")
      assert attribute(next, "nav.locale-switcher", "aria-label") == "Language"
    end

    own = conn |> from("same-origin") |> get("#{targets}?view=#{view.id}")
    german = own |> html_response(200) |> attribute("#locale-de", "href")
    switched = own |> recycle() |> from("same-origin") |> open(german)
    assert text(switched, "[data-role='active-view']") =~ view.name
  end

  # User story (security review 2026-10-12, H41):
  # As an operator who reaches my instance over plain HTTP at a LAN address,
  # where no browser says which site a request came from,
  # I want another site's link to change nothing there either,
  # so that the pages I open afterwards are the ones I chose.
  test "on a LAN address too, another site's link ends with its page", %{conn: conn} do
    # RFC 5737's range for documentation stands in for the operator's address.
    lan = "192.0.2.10"
    hosts = Application.get_env(:portfolixir, HostGuard)[:hosts] || []
    Application.put_env(:portfolixir, HostGuard, hosts: [lan | hosts])

    targets = targets!()
    view = view!("Retirement", [])

    attacked =
      %{conn | host: lan, port: 4000}
      |> own_choices()
      |> put_req_header("referer", "http://other.example/")
      |> get("/?view=#{view.id}&benchmark[]=security:9&locale=de")

    assert language(attacked) == "de"
    assert written(attacked) == [nil, nil, nil]
    assert session(attacked) == ["total", ["rate:0.02"], "en"]

    next = attacked |> recycle() |> open(targets)
    assert has_element?(next, "#view-switch-total.is-active")
    assert attribute(next, "nav.locale-switcher", "aria-label") == "Language"
  end

  # The three hooks read a choice the page's own address carries first, in the
  # shape the plugs accept, and the session's otherwise (S7E-4). An explicit
  # Everything is a choice; without any the default view stands (ADR-0024).
  test "a page mounts with its address's choice before the session's" do
    [default, stored, asked] = for name <- ["Default", "Stored", "Asked"], do: view!(name, [])
    :ok = Settings.set_default_view(Actor.owner_ui(), default.id)

    for {params, session, id} <- [
          {%{"view" => to_string(asked.id)}, stored.id, asked.id},
          {%{"view" => "total"}, stored.id, nil},
          {%{"tab" => "allocation"}, stored.id, stored.id},
          {:not_mounted_at_router, stored.id, stored.id},
          {%{}, "total", nil},
          {%{}, nil, default.id}
        ] do
      page = mounted(LiveViewScope, params, %{ViewScope.session_key() => session})
      assert {params, session, page.active_view_id} == {params, session, id}
    end

    for {params, selectors} <- [
          {%{"benchmark" => ["security:9"], "benchmark_rate" => "3"},
           ["security:9", "rate:0.03"]},
          {%{"tab" => "allocation"}, ["rate:0.02"]}
        ] do
      page = mounted(LiveBenchmarkScope, params, %{BenchmarkScope.session_key() => ["rate:0.02"]})
      assert {params, page.active_benchmark_selectors} == {params, selectors}
    end

    for {params, locale} <- [
          {%{"locale" => "EN-us"}, "en"},
          {%{"locale" => "fr"}, "de"},
          {%{}, "de"}
        ] do
      assert {params, mounted(LiveLocale, params, %{"locale" => "de"}).locale} == {params, locale}
    end
  end

  defp mounted(hook, params, session) do
    {:cont, socket} = hook.on_mount(:default, params, session, %Phoenix.LiveView.Socket{})
    socket.assigns
  end

  # User story (security review 2026-10-12, K02):
  # As an operator who locks the UI with a password,
  # I want a choice remembered only for a request the login lets in,
  # so that whoever reaches the instance without the password cannot obtain a
  # value it signed and plant it in my browser.
  #
  # Acceptance criteria:
  # - Without the login a request is sent there and gets no preference cookie,
  #   none deleted either, wherever it came from.
  # - With it, and on an instance without a password, a request from the
  #   instance or typed into the address bar is remembered, all three choices,
  #   and one that names none clears the view and the benchmarks.
  test "a choice is remembered where the login lets the request in" do
    for {password, logged_in?, site, path, answer, remembered?} <- [
          {nil, false, "none", "/", 200, true},
          {nil, false, "same-origin", "/", 200, true},
          {@password, true, "same-origin", "/", 200, true},
          {@password, false, "same-origin", "/", "/login?to=%2F", false},
          {@password, false, "none", "/", "/login?to=%2F", false},
          {@password, false, "same-origin", "/risk", "/login?to=%2Frisk", false},
          {@password, false, "cross-site", "/risk", "/login?to=%2Frisk", false}
        ],
        {query, choices} <- [
          {@choice, ["7", "security:9", "de"]},
          {@no_choice, [:deleted, :deleted, nil]}
        ] do
      set_password(password)
      browser = if logged_in?, do: logged_in(), else: build_conn()
      response = browser |> from(site) |> get(path <> "?" <> query)
      answered = if is_binary(answer), do: redirected_to(response), else: response.status
      cookies = if remembered?, do: choices, else: [nil, nil, nil]

      row = {password, logged_in?, site, path, query}
      assert {row, answered, written(response)} == {row, answer, cookies}
    end
  end

  # The address of a page that shows the view it reads: a target plan's.
  defp targets! do
    base_world()
    "/classifications/#{tree!("Strategy").id}"
  end

  defp logged_in do
    build_conn() |> Plug.Test.init_test_session(%{}) |> UiAuth.put_authenticated()
  end

  # User story (E25 S7 review round, S7E-2):
  # As an operator with a password whose login has expired,
  # I want a link that sends me through the login to lose its view, benchmark
  # and language on the way,
  # so that logging in never turns another site's choice into my remembered
  # one.
  #
  # Acceptance criteria:
  # - Neither the redirect to the login, nor its form, nor its answer names
  #   one of them, also where the link opens the login itself; every other
  #   parameter is kept.
  test "a choice does not ride through the login", %{conn: conn} do
    set_password(@password)
    kept = "/login?to=%2Fsecurities%3Ftab%3Dquotes"

    redirected =
      conn |> from("cross-site") |> get("/securities?tab=quotes&benchmark_rate=2&" <> @choice)

    assert redirected_to(redirected) == kept

    planted = "/login?to=" <> URI.encode_www_form("/securities?tab=quotes&" <> @choice)
    form = conn |> get(planted) |> html_response(200)
    assert attribute(form, "form", "action") == kept

    answer = post(conn, planted, %{"session" => %{"password" => @password}})
    assert redirected_to(answer) == "/securities?tab=quotes"
  end

  # The rule behind it, one row per parameter; that the path stays on this
  # instance is ui_auth_test.exs.
  test "the path back after the login names no preference" do
    for {path, back} <- [
          {"/risk?view=7", "/risk"},
          {"/risk?view=total&x=1", "/risk?x=1"},
          {"/risk?benchmark%5B%5D=security%3A9&crash=3", "/risk?crash=3"},
          {"/?locale=de&benchmark_rate=2&view[]=1", "/"},
          {"/securities?rail=collapsed&privacy=off&tab=quotes", "/securities?tab=quotes"},
          {"/risk?%76iew=7&crash=3", "/risk?crash=3"},
          {"/cashflow?year=2025&views=1", "/cashflow?year=2025&views=1"},
          {"/risk?%zz=1&view=7", "/risk?%zz=1"},
          {"//other.example/?view=1", "/"}
        ] do
      assert {path, UiAuth.safe_return_path(path)} == {path, back}
    end
  end

  # User story (security review 2026-10-12, K02):
  # As an operator who runs other web apps beside my instance on the same host
  # name,
  # I want the choices my instance wrote read back, and one it did not write
  # taken as none,
  # so that no other app on that name chooses what my pages show.
  #
  # Acceptance criteria:
  # - A planted cookie leaves the default view, no benchmark and the browser's
  #   language, on a page also behind the login.
  # - A choice the instance wrote opens the next page.
  test "only a choice the instance wrote opens the next page" do
    next = fn cookies ->
      build_conn() |> put_req_header("cookie", cookies) |> from("same-origin") |> get("/")
    end

    chosen = build_conn() |> from("same-origin") |> get("/?" <> @choice)

    own =
      Enum.map_join(chosen.resp_cookies, "; ", fn {name, cookie} -> "#{name}=#{cookie.value}" end)

    assert session(next.(own)) == [7, ["security:9"], "de"]

    planted = "portfolixir_view=7; portfolixir_benchmarks=security:9; portfolixir_locale=de"
    assert session(next.(planted)) == [nil, [], "en"]
  end

  test "a page opens on the default view, not on a planted one" do
    targets = targets!()
    [own, planted] = for name <- ["Own", "Planted"], do: view!(name, [])
    :ok = Settings.set_default_view(Actor.owner_ui(), own.id)

    for password <- [nil, @password] do
      set_password(password)

      page =
        logged_in()
        |> put_req_header("cookie", "portfolixir_view=#{planted.id}")
        |> from("none")
        |> open(targets)

      assert text(page, "[data-role='active-view']") =~ own.name, inspect(password)
    end
  end
end
