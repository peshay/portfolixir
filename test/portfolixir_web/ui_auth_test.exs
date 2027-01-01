defmodule PortfolixirWeb.UiAuthTest do
  # Issue #764 (ADR-0045 §1): the optional password of the web UI. Unset means
  # the UI is open; set, every browser route and the LiveView socket mount
  # require a session that logged in. The passwords are synthetic.
  #
  # async: false -- it sets the UI password, the sessions' lifetime and the log
  # level, and trips the login's shared throttle.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import Portfolixir.LogoFixtures, only: [store_logo!: 0]

  alias Plug.Conn
  alias Plug.Crypto.KeyGenerator
  alias Portfolixir.Auth.Throttle
  alias Portfolixir.BootConfig
  alias PortfolixirWeb.UiAuth

  @password "correct-horse-battery-staple"
  @other_password "a-different-operator-password"
  @day 24 * 60 * 60

  setup do
    previous =
      Map.new([:ui_password, :session_days], &{&1, Application.get_env(:portfolixir, &1)})

    # Neither the attempts of a test before this one nor those made here count
    # against another test's logins and tokens.
    clear = fn -> :ets.match_delete(Throttle, {{:_, :_}, :_, :_, :_}) end
    clear.()

    on_exit(fn ->
      clear.()
      for {key, value} <- previous, do: Application.put_env(:portfolixir, key, value)
    end)

    Application.put_env(:portfolixir, :ui_password, @password)
    Application.put_env(:portfolixir, :session_days, nil)
  end

  # User story (#764):
  # As an operator who has not set a UI password,
  # I want the instance to behave exactly as before,
  # so that an upgrade changes nothing until I choose to.
  #
  # Acceptance criteria:
  # - With no password configured every page, the socket mount and the stored
  #   logos are open, and the login page says so instead of offering a form.
  # - No password is right then, not even an empty one.
  test "with no password configured nothing changes", %{conn: conn} do
    logo = "/security_logos/#{store_logo!()}"

    for {what, unset} <- [{"no password", nil}, {"an empty password", ""}] do
      Application.put_env(:portfolixir, :ui_password, unset)

      for path <- ["/", "/transactions", logo, "/login"],
          do: assert({what, path, get(conn, path).status} == {what, path, 200})

      assert match?({:ok, _view, _html}, live(conn, "/transactions")), what

      html = conn |> get("/login") |> html_response(200)
      refute html =~ ~s(name="session[password]"), what
      assert html =~ "PORTFOLIXIR_UI_PASSWORD", what

      for candidate <- ["anything", "", nil],
          do: refute(UiAuth.valid_password?(candidate), "#{what}: #{inspect(candidate)}")
    end
  end

  # User story (ADR-0045 §1; #777):
  # As the operator who sets PORTFOLIXIR_UI_PASSWORD in the instance's
  # environment, and PORTFOLIXIR_SESSION_DAYS beside it,
  # I want the web UI to take both from there,
  # so that one variable switches the login on and nothing else has to be
  # configured. That Compose hands both on is compose_test.exs's subject.
  test "the password and the login's days come from the environment", %{conn: conn} do
    Application.put_env(:portfolixir, :ui_password, nil)
    env = %{"PORTFOLIXIR_UI_PASSWORD" => @password, "PORTFOLIXIR_SESSION_DAYS" => "7"}

    BootConfig.with_env(env, fn ->
      assert redirected_to(get(conn, "/transactions")) == "/login?to=%2Ftransactions"
      assert log_in(conn).resp_cookies["_portfolixir_key"][:max_age] == 7 * @day
    end)
  end

  # User story (#777; E25 S1, F02):
  # As the operator of a home instance,
  # I want the server to decide which session is logged in, by its age and by
  # the password it was opened with,
  # so that neither an old copied cookie nor one opened under a password I
  # changed is worth anything.
  #
  # Acceptance criteria:
  # - A session older than the lifetime is refused although its signature
  #   still verifies; so is one without a stamp or without a binding, issued
  #   before either existed.
  # - PORTFOLIXIR_SESSION_DAYS=0 has no expiry on the server: the browser is
  #   the one that forgets the login.
  test "a session is logged in while it is flagged, fresh and bound to the password" do
    now = System.os_time(:second)
    other = with_password(@other_password, &UiAuth.password_fingerprint/0)

    for {what, days, changed, logged_in?} <- [
          {"a new login", nil, %{}, true},
          {"30 days less a minute old", nil, %{UiAuth.stamp_key() => now - 30 * @day + 60}, true},
          {"30 days and a minute old", nil, %{UiAuth.stamp_key() => now - 30 * @day - 60}, false},
          {"past a set lifetime", 7, %{UiAuth.stamp_key() => now - 7 * @day - 60}, false},
          {"without a stamp", nil, %{UiAuth.stamp_key() => nil}, false},
          {"without a binding", nil, %{UiAuth.fingerprint_key() => nil}, false},
          {"bound to another password", nil, %{UiAuth.fingerprint_key() => other}, false},
          {"without the flag", nil, %{UiAuth.session_key() => nil}, false},
          {"three years old, no lifetime", 0, %{UiAuth.stamp_key() => now - 1095 * @day}, true},
          {"another password, no lifetime", 0, %{UiAuth.fingerprint_key() => other}, false}
        ] do
      Application.put_env(:portfolixir, :session_days, days)
      assert UiAuth.authenticated?(Map.merge(session(now), changed)) == logged_in?, what
    end

    refute UiAuth.authenticated?(nil)
  end

  # User story (#764):
  # As an operator who follows a link to the login page,
  # I want to be returned to a path on this instance only,
  # so that no link can take me elsewhere with my password just typed. Which
  # parameters the path keeps is preference_persistence_test.exs's subject, as
  # is that the login returns to it.
  test "the path to return to is one on this instance, anything else the home page" do
    for own <- ["/", "/tax", "/securities?tab=quotes"] do
      assert UiAuth.safe_return_path(own) == own
    end

    for other <- [
          nil,
          "",
          "tax",
          "https://evil.test/",
          "//evil.test",
          "javascript:alert(1)",
          "/https://evil.test",
          "/\\evil.test",
          # What Phoenix's redirect would refuse, after a correct password.
          "/\t/evil.test",
          "/a b",
          "/a\x7F",
          "/%09/evil.test",
          "/a%0Ab",
          "/a%0ab",
          "/a%0Db",
          "/a%0db"
        ] do
      assert UiAuth.safe_return_path(other) == "/", inspect(other)
    end
  end

  # User story (#777):
  # As the operator of a home instance,
  # I want my login to survive a browser restart,
  # so that I am asked for the password about once a month, not every day.
  test "the login cookie lives as long as the login", %{conn: conn} do
    # With zero days it dies with the browser.
    for {days, max_age} <- [{nil, {:ok, 30 * @day}}, {7, {:ok, 7 * @day}}, {0, :error}] do
      Application.put_env(:portfolixir, :session_days, days)
      cookie = log_in(conn).resp_cookies["_portfolixir_key"]
      assert Map.fetch(cookie, :max_age) == max_age, inspect(days)
    end
  end

  # Key hygiene (E25 S1, F02, review round): the fingerprint's HMAC key is
  # derived from SECRET_KEY_BASE for this one purpose, the way the cookie
  # signing keys are, never the raw secret itself.
  test "the password fingerprint is keyed with a key derived for it" do
    secret_key_base = PortfolixirWeb.Endpoint.config(:secret_key_base)
    message = "portfolixir.ui_password." <> @password

    keyed_with = fn key ->
      :hmac |> :crypto.mac(:sha256, key, message) |> Base.url_encode64(padding: false)
    end

    derived = KeyGenerator.generate(secret_key_base, "portfolixir.ui_password_fingerprint")

    refute UiAuth.password_fingerprint() == keyed_with.(secret_key_base)
    assert UiAuth.password_fingerprint() == keyed_with.(derived)
  end

  # User story (#764):
  # As an operator who set PORTFOLIXIR_UI_PASSWORD,
  # I want every page to require the password once per browser session,
  # so that reaching the port is no longer enough to read or write my ledger.
  #
  # Acceptance criteria:
  # - An unauthenticated request to a page, live or not, redirects to /login
  #   with the path to return to; a stored logo is behind the login too.
  # - The right password unlocks them; the wrong one answers 401 with the form
  #   and counts against the source.
  # - Logout clears the session.
  describe "with a password configured" do
    test "a visitor is sent to the login, with the path to return to", %{conn: conn} do
      assert redirected_to(get(conn, "/transactions")) == "/login?to=%2Ftransactions"

      assert {:error, {:redirect, %{to: "/login?to=%2Ftransactions"}}} =
               live(conn, "/transactions")
    end

    test "the wrong password is refused and throttled", %{conn: conn} do
      # A body that is not the form's shape is a wrong password, not a crash.
      assert post(conn, "/login", %{"session" => "abc"}).status == 401

      for _ <- 1..(Throttle.max_failures() - 1) do
        assert conn |> log_in("wrong") |> html_response(401) =~ "Wrong password"
      end

      locked = log_in(conn)
      assert [_retry] = get_resp_header(locked, "retry-after")
      html = html_response(locked, 429)
      # The lockout is about the source, not the field: a form-level alert.
      assert html =~ ~s(id="login-lockout")
      refute html =~ ~s(aria-invalid)
    end

    # User story (security review 2026-10-12, H21):
    # As the operator logged in while someone guesses my password from many
    # addresses,
    # I want my open session to keep working once the login ceiling is
    # tripped,
    # so that the defence against guessing never locks me out of a session I
    # already hold.
    #
    # Acceptance criteria:
    # - With the UI ceiling tripped, a login from a source that never failed
    #   answers 429.
    # - The session opened before keeps loading pages and mounting the
    #   LiveView socket.
    test "a tripped login ceiling leaves open sessions working", %{conn: conn} do
      response = log_in(conn)
      assert redirected_to(response) == "/"
      session = next_request(response)

      {ceiling, _window} = Throttle.scope_ceiling(:ui)
      for i <- 1..ceiling, do: Throttle.failure(:ui, "ceiling-source-#{i}")

      assert log_in(%{build_conn() | remote_ip: {10, 77, 0, 1}}).status == 429

      assert session |> get("/transactions") |> html_response(200)
      assert {:ok, _view, _html} = live(session, "/transactions")
    end

    test "the session pages carry the locale switcher", %{conn: conn} do
      html = conn |> get("/login?to=%2Ftax") |> html_response(200)
      assert html =~ ~s(href="/login?locale=de&amp;to=%2Ftax")
      assert conn |> get("/login?locale=de") |> html_response(200) =~ "Anmelden"
    end

    test "stored logos sit behind the login", %{conn: conn} do
      logo = "/security_logos/#{store_logo!()}"
      assert redirected_to(get(conn, logo)) =~ "/login?to="
      assert conn |> logged_in() |> get(logo) |> response(200)
    end

    # User story (Sprint 31 UAT, finding 1):
    # As the operator on a phone, upright or turned sideways, with a UI
    # password set,
    # I want „Abmelden“ in „Mehr“,
    # so that I can end the session where the sidebar is not the menu.
    #
    # Acceptance criteria:
    # - With a password the sheet „Mehr“ ends with „Abmelden“, a link to
    #   the logout page, as the sidebar's foot does.
    # - Without one the sheet has no such link (menu_test.exs lists its
    #   entries).
    test "„Mehr“ carries „Abmelden“ as the sidebar does", %{conn: conn} do
      {:ok, view, _html} = live(logged_in(conn), "/?locale=de")

      assert has_element?(view, "#sidebar-logout[href='/logout']")
      assert has_element?(view, "#app-more a#more-logout[href='/logout']", "Abmelden")
    end

    test "logout clears the session", %{conn: conn} do
      conn = logged_in(conn)
      assert conn |> get("/") |> html_response(200) =~ "Log out"

      # The link opens a one-button page; only the POST changes state.
      assert conn |> get("/logout") |> html_response(200) =~ ~s(action="/logout" method="post")
      assert conn |> get("/") |> html_response(200) =~ "Log out"

      # The login named a socket id; the logout tells every LiveView on it to go.
      live_socket_id = Conn.get_session(conn, "live_socket_id")
      assert "ui_sessions:" <> _ = live_socket_id
      PortfolixirWeb.Endpoint.subscribe(live_socket_id)

      logged_out = post(conn, "/logout")
      assert redirected_to(logged_out) == "/login"
      assert_receive %Phoenix.Socket.Broadcast{event: "disconnect", topic: ^live_socket_id}
      # The browser is told to forget the cookie.
      assert logged_out.resp_cookies["_portfolixir_key"][:max_age] == 0
    end

    # User story (E25 S1, F10):
    # As an operator logging in to the web UI,
    # I want the login to start a fresh CSRF token,
    # so that a token minted before I authenticated cannot act on my session.
    #
    # Acceptance criteria:
    # - The CSRF token in the session differs after a successful login.
    # - A form token minted before the login is rejected on the logout POST.
    # - Preference keys in the session (the locale) survive the login.
    test "a login rotates the CSRF token", %{conn: conn} do
      # The login page's own language link, which the browser labels.
      login_page =
        conn
        |> with_csrf()
        |> put_req_header("sec-fetch-site", "same-origin")
        |> get("/login?locale=de")

      pre_login_token = form_csrf_token(html_response(login_page, 200))
      pre_login_session_token = Conn.get_session(login_page, "_csrf_token")
      assert is_binary(pre_login_session_token)

      # Before the login no preference cookie is written (K02), so the
      # language rides the session: the login POST names it, as the German
      # login page's own request does.
      logged_in =
        login_page
        |> with_its_cookies()
        |> put_req_header("sec-fetch-site", "same-origin")
        |> post("/login?locale=de", %{
          "_csrf_token" => pre_login_token,
          "session" => %{"password" => @password}
        })

      # The pre-login token was valid: the login POST it carried went through.
      assert redirected_to(logged_in) == "/"
      refute Conn.get_session(logged_in, "_csrf_token") == pre_login_session_token
      assert Conn.get_session(logged_in, "locale") == "de"

      # A page behind the login answers 200 only to a logged-in session.
      home = logged_in |> with_its_cookies() |> get("/")
      assert html_response(home, 200)

      # Through the endpoint, the pre-login token is refused on the logout
      # POST, and the session it tried to end is still logged in.
      assert_error_sent(403, fn ->
        home |> with_its_cookies() |> post("/logout", %{"_csrf_token" => pre_login_token})
      end)

      assert home |> with_its_cookies() |> get("/") |> html_response(200)

      # The token the logged-in page carries is the one that logs out.
      logged_out =
        home
        |> with_its_cookies()
        |> post("/logout", %{"_csrf_token" => form_csrf_token(html_response(home, 200))})

      assert redirected_to(logged_out) == "/login"
    end

    # User story (NFR-9 B1):
    # As an operator whose browser keeps a session cookie anyone at that
    # browser can read, because it is signed and not encrypted,
    # I want a login to leave neither the UI password nor an API token in it,
    # so that a copied cookie ends with the session and opens nothing else.
    #
    # Acceptance criteria:
    # - No cookie the login or the page after it sets holds the password or a
    #   configured API token, whatever its key is called.
    test "the cookies a login leaves hold neither the password nor an API token",
         %{conn: conn} do
      tokens = ["synthetic-agent-token", Application.fetch_env!(:portfolixir, :api_token)]
      Application.put_env(:portfolixir, :api_tokens, Enum.map(tokens, &{"agent", &1}))
      on_exit(fn -> Application.delete_env(:portfolixir, :api_tokens) end)

      logged_in = log_in(conn)
      home = logged_in |> with_its_cookies() |> get("/?locale=de")
      assert html_response(home, 200)

      cookies =
        for %{resp_cookies: set} <- [logged_in, home], {name, %{value: signed}} <- set do
          ["SFMyNTY", payload, _signature] = String.split(signed, ".")
          {name, Base.url_decode64!(payload, padding: false)}
        end

      # The session as the browser holds it, read without the server's key.
      assert {_name, session} = List.keyfind(cookies, "_portfolixir_key", 0)
      assert %{"ui_authenticated" => true} = :erlang.binary_to_term(session, [:safe])

      for {name, content} <- cookies, secret <- [@password | tokens] do
        assert :binary.match(content, secret) == :nomatch, "#{name} holds #{secret}"
      end
    end

    # User story (E25 S1, F02):
    # As an operator who changes the UI password,
    # I want every session logged in under the old password to end,
    # so that changing the password is a lever against a copied session cookie.
    #
    # Acceptance criteria:
    # - After the configured password changes, an existing session is sent to
    #   the login page and the LiveView mount halts — also for a page rendered
    #   before the change whose socket connects after it.
    # - Logging in again with the new password works.
    test "a password change ends existing sessions", %{conn: conn} do
      session = logged_in(conn)
      # A tab rendered before the change, whose socket connects after it:
      # the HTTP plug has already answered, so only the mount can refuse.
      rendered = get(session, "/transactions")
      assert html_response(rendered, 200)

      # The binding is a keyed fingerprint, never the password itself.
      fingerprint = Conn.get_session(session, UiAuth.fingerprint_key())
      assert is_binary(fingerprint)
      refute fingerprint =~ @password

      Application.put_env(:portfolixir, :ui_password, @other_password)

      assert redirected_to(get(session, "/transactions")) == "/login?to=%2Ftransactions"
      assert {:error, {:redirect, %{to: "/login"}}} = live(rendered)

      again = conn |> log_in(@other_password) |> next_request()
      assert again |> get("/transactions") |> html_response(200)
    end

    # User story (#777):
    # As the operator of a home instance,
    # I want my login renewed while I keep using the app,
    # so that it ends only when I stay away.
    #
    # Acceptance criteria:
    # - A stamp as old as half the lifetime, or a day, is rewritten; a more
    #   recent one is left alone, so most requests write no cookie.
    # - Without a lifetime there is nothing to renew.
    test "using the app slides the window, but not on every request", %{conn: conn} do
      now = System.os_time(:second)

      for {days, age, renewed?} <- [
            {nil, @day + 60, true},
            {nil, @day - 60, false},
            {1, div(@day, 2) + 60, true},
            {1, div(@day, 2) - 60, false},
            {0, 1095 * @day, false}
          ] do
        Application.put_env(:portfolixir, :session_days, days)
        visited = conn |> init_test_session(session(now - age)) |> get("/")

        assert html_response(visited, 200)
        stamp = Conn.get_session(visited, UiAuth.stamp_key())
        assert if(renewed?, do: stamp >= now, else: stamp == now - age), inspect({days, age})
      end
    end

    # User story (security review 2026-10-12, H25):
    # As the operator who set a UI password,
    # I want neither a right nor a wrong login to write the password to the
    # log, at any level,
    # so that a debug log handed to someone never carries it.
    #
    # Acceptance criteria:
    # - At :debug, a wrong and a right login leave the log without the
    #   password, while the log holds the login's request lines.
    test "a login leaves the password out of the log at debug level", %{conn: conn} do
      level = Logger.level()
      Logger.configure(level: :debug)
      on_exit(fn -> Logger.configure(level: level) end)

      log =
        capture_log([level: :debug], fn ->
          assert log_in(conn, @password <> "x").status == 401
          assert redirected_to(log_in(conn)) == "/"
        end)

      assert log =~ "POST /login"
      refute log =~ @password
    end

    # User story (security review 2026-10-12, H25):
    # As the operator whose browser holds a logged-in session,
    # I want the JSON API to answer only its bearer token,
    # so that a page I visit cannot reach the API through my session, and the
    # UI password never works as an API credential.
    #
    # Acceptance criteria:
    # - A request carrying a logged-in session and no bearer token answers 401.
    # - A request carrying the UI password as its bearer token answers 401.
    # - The API token still answers 200 (the control).
    test "the API refuses a UI session and the UI password", %{conn: conn} do
      bearer = &put_req_header(&1, "authorization", "Bearer " <> &2)

      for {what, request, status} <- [
            {"a logged-in session", logged_in(conn), 401},
            {"the UI password", bearer.(build_conn(), @password), 401},
            {"the API token", bearer.(build_conn(), "test-api-token"), 200}
          ] do
        request = put_req_header(request, "accept", "application/json")
        assert get(request, "/api/v1/portfolios").status == status, what
      end
    end
  end

  defp log_in(conn, password \\ @password),
    do: post(conn, "/login", %{"session" => %{"password" => password}})

  defp logged_in(conn) do
    response = log_in(conn)
    assert redirected_to(response) == "/"
    next_request(response)
  end

  # The browser's next request: the session the response wrote.
  defp next_request(response) do
    response
    |> recycle()
    |> Map.put(:remote_ip, response.remote_ip)
    |> init_test_session(Conn.get_session(response))
  end

  # The session a login at `stamp` leaves.
  defp session(stamp) do
    %{
      UiAuth.session_key() => true,
      UiAuth.stamp_key() => stamp,
      UiAuth.fingerprint_key() => UiAuth.password_fingerprint()
    }
  end

  defp with_password(password, fun) do
    Application.put_env(:portfolixir, :ui_password, password)
    result = fun.()
    Application.put_env(:portfolixir, :ui_password, @password)
    result
  end

  # The next request with nothing but the response's cookies, CSRF protection
  # on.
  defp with_its_cookies(response) do
    response |> recycle() |> Map.put(:remote_ip, response.remote_ip) |> with_csrf()
  end

  # ConnTest skips CSRF protection by default; these requests keep it on.
  defp with_csrf(conn), do: Conn.put_private(conn, :plug_skip_csrf_protection, false)

  defp form_csrf_token(html) do
    [_, token] =
      Regex.run(~r/(?:name="_csrf_token" value|name="csrf-token" content)="([^"]+)"/, html)

    token
  end
end
