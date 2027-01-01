defmodule PortfolixirWeb.PrivacyModeTest do
  # Sprint 26 P1 (I22, FR-51; plan D-4): the privacy mode's switch, per
  # browser in a signed preference cookie, and the mask on the server for a
  # LiveView's first (disconnected) render and its connected one alike; and
  # the address the switch and the language's links beside it lead back to.
  # That neither carries another site's view is
  # preference_persistence_test.exs, the formatters' half
  # test/portfolixir_web/format_test.exs; every page of the shell is walked in
  # a real browser by test/browser/privacy_leak_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, settle: 1]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3, remembered: 2]

  alias PortfolixirWeb.PrivacyMode

  @cookie "portfolixir_privacy"

  defp from(conn, site), do: put_req_header(conn, "sec-fetch-site", site)

  # A world with a held position and cash: 30 shares bought at 42.10 from a
  # deposit of 5,000.00, quoted at 44.55.
  defp world! do
    world = base_world(name: "Privacy Portfolio")
    deposit!(world, "5000", ~D[2026-01-02])
    security = create_security!(name: "Privacy Fixture AG", ticker: "PFX")
    buy!(world, security, quantity: "30", price: "42.10", date: ~D[2026-01-05])
    put_quote!(security, ~D[2026-01-06], "44.55")

    {:ok, _tree} =
      Portfolixir.Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{
        name: "Strategy"
      })

    world
  end

  # The figures the world puts on „Bestände“, in every form a page or one of
  # its attributes could carry them (English separators, raw decimals).
  @figures ~w(5,000.00 5000 1,263.00 1263 1,336.50 1336.5 3,737.00 3737 42.10 44.55 5,073.50 5073.5)

  # An id in an address (the stacked chart's `tree=` and `category=`, a
  # view's or a security's id), in a chooser's option or in an event's
  # `phx-value-*` is a row id, not a figure: a sequence that happens to
  # reach 1263 must not read as the position's market value.
  @id_sites [
    ~r/([?&;](?:amp;)?[a-z_]*(?:tree|category|id|view|portfolio)=)\d+/,
    ~r/(<option[^>]*\svalue=")\d+(?=")/,
    ~r/(\sphx-value-[a-z-]+=")\d+(?=")/
  ]

  # A figure counts where it stands as a number of its own: "44.55" inside a
  # chart's coordinate "644.55" is not the quote. A plain substring match
  # read the one-year window's x-axis as a leak on the days its spacing put
  # a coordinate on one of the figures, so the test failed by the calendar.
  defp leaked(html) do
    html = Enum.reduce(@id_sites, html, &Regex.replace(&1, &2, "\\1ID"))
    Enum.filter(@figures, &Regex.match?(~r/(?<!\d)#{Regex.escape(&1)}(?!\d)/, html))
  end

  defp switch_tag(html) do
    [tag] = Regex.run(~r/<a[^>]*id="privacy-mode"[^>]*>/, html)
    tag
  end

  # User story (P1):
  # As the operator showing Portfolixir on a screen others can see,
  # I want one switch in the top bar that hides every amount, kept for this
  # browser across a reload,
  # so that I can open any page without a figure appearing first.
  #
  # Acceptance criteria:
  # - `?privacy=on` from this origin writes the signed `portfolixir_privacy`
  #   cookie (SameSite=Lax, Path=/, a year) and answers with a redirect to
  #   the same address without the parameter, its other parameters kept;
  #   `?privacy=off` deletes the cookie.
  # - With the cookie, a page's first render (no script) and its connected
  #   render carry none of the world's figures, in the text or in an
  #   attribute, and show the placeholder; the switch is pressed and links
  #   to `?privacy=off`.
  # - Without it, the figures are there and the switch is not pressed.
  test "the switch is remembered per browser and the page renders masked before and after it connects" do
    world!()

    on = build_conn() |> from("same-origin") |> get("/securities?tab=quotes&privacy=on")
    assert redirected_to(on, 302) == "/securities?tab=quotes"
    cookie = Map.fetch!(on.resp_cookies, @cookie)
    assert cookie.same_site == "Lax"
    assert cookie.path == "/"
    assert cookie.max_age == 60 * 60 * 24 * 365
    assert remembered(on, @cookie) == "on"

    masked = fn -> build_conn() |> put_preference_cookie(@cookie, "on") end

    first = masked.() |> get("/transactions") |> html_response(200)
    assert leaked(first) == []
    assert first =~ ~r/class="?pf-mask/
    assert switch_tag(first) =~ ~s(aria-pressed="true")
    assert switch_tag(first) =~ "privacy=off"

    board = starter_path!("holdings")
    {:ok, view, connected} = masked.() |> live(board)
    assert leaked(connected) == []
    settled = view |> settle() |> render()
    assert leaked(settled) == []
    assert settled =~ ~r/class="?pf-mask/

    {:ok, view, plain} = build_conn() |> live(board)
    assert leaked(view |> settle() |> render()) != []
    refute plain =~ ~r/class="?pf-mask/
    assert switch_tag(plain) =~ ~s(aria-pressed="false")
    assert switch_tag(plain) =~ "privacy=on"

    off = masked.() |> from("same-origin") |> get("/transactions?privacy=off")
    assert redirected_to(off, 302) == "/transactions"
    assert remembered(off, @cookie) == :deleted
  end

  # Acceptance criteria:
  # - A choice from another site is not remembered (`FetchSite`): it can
  #   hide the figures of the page it opens, never show them.
  # - A cookie this server did not sign, or of another value, is no choice.
  test "another site can hide the figures of one page but never show them" do
    world!()

    shown =
      build_conn()
      |> put_preference_cookie(@cookie, "on")
      |> from("cross-site")
      |> get("/transactions?privacy=off")

    assert shown.status == 200
    assert leaked(html_response(shown, 200)) == []
    refute Map.has_key?(shown.resp_cookies, @cookie)

    hidden = build_conn() |> from("cross-site") |> get("/transactions?privacy=on")
    assert leaked(html_response(hidden, 200)) == []
    refute Map.has_key?(hidden.resp_cookies, @cookie)

    planted = build_conn() |> put_req_header("cookie", @cookie <> "=on") |> get("/transactions")
    assert leaked(html_response(planted, 200)) != []

    other = build_conn() |> put_preference_cookie(@cookie, "yes") |> get("/transactions")
    assert leaked(html_response(other, 200)) != []
  end

  # User story (P1, the closing act's findings 4 and 5; security review
  # 2026-10-12, H26):
  # As the operator switching the mode on a page whose address carries a list,
  # a nested parameter or a preference,
  # I want the switch to keep the address as it was, without the preference,
  # so that the switch never answers an error page and never makes another
  # site's choice my remembered one.
  #
  # Acceptance criteria:
  # - Each row: an address opened with the choice, and the address it leads
  #   back to: every `privacy` pair is dropped, wherever it stands, every other
  #   pair is kept as written, repeated keys and their order included; a path a
  #   browser would read as another host's leads to the start.
  # - Each row: a page's address and the switch's link on it, which sets one
  #   `privacy`; a view, a benchmark and a language are left out, and a doubled
  #   leading slash stays this page's path, never a host.
  test "the switch keeps list and nested parameters, their order and repeats" do
    for {address, back} <- [
          {"/?benchmark[]=security:1&privacy=on", "/?benchmark[]=security:1"},
          {"/?a[b]=c&privacy=on", "/?a[b]=c"},
          {"/securities?cur[]=EUR&cur[]=USD&privacy=on&q=x",
           "/securities?cur[]=EUR&cur[]=USD&q=x"},
          {"/securities?privacy=off&q=a%26b&privacy=on", "/securities?q=a%26b"},
          {"/transactions?privacy=on", "/transactions"},
          {"http://www.example.com//securities/5?privacy=on&q=x", "/?q=x"},
          {"/securities/5\\6?privacy=on&q=x", "/?q=x"}
        ] do
      conn = build_conn() |> from("same-origin") |> get(address)
      assert {address, redirected_to(conn, 302)} == {address, back}
    end

    for {address, on, link} <- [
          {"/securities?cur[]=EUR&cur[]=USD", false,
           "/securities?cur[]=EUR&cur[]=USD&privacy=on"},
          {"/?privacy=on&a[b]=c&privacy=off", true, "/?a[b]=c&privacy=off"},
          {"/cashflow", false, "/cashflow?privacy=on"},
          {nil, false, "/?privacy=on"},
          {"/securities?view=3&q=x&benchmark[]=security:1&locale=de", false,
           "/securities?q=x&privacy=on"},
          {"//securities/5?tab=predictions", false, "/securities/5?tab=predictions&privacy=on"}
        ],
        do: assert({address, PrivacyMode.toggle_href(address, on)} == {address, link})
  end

  # User story (P1, the closing act's finding 5; Sprint 26's closing act, S3):
  # As the operator switching the mode or the language on a security's
  # Predictions tab or a filtered list,
  # I want either switch to bring me back to the page I was on, with its tab,
  # its filters and its comparison,
  # so that switching never takes me off the page.
  #
  # Acceptance criteria:
  # - On every page the three links go to the page's own address, path and
  #   query as written, with one `privacy` or one `locale` set; a `locale`
  #   already in the address is replaced, not repeated.
  # - After a patch inside the page (a detail tab) they follow the new address.
  # - Opened under a doubled leading slash they stay on this page, never a link
  #   to another host.
  test "both switches keep the page's address, its tab, filters and comparison", %{conn: conn} do
    world = base_world(name: "Privacy Switch")
    security = create_security!(name: "Privacy Fixture AG", ticker: "PFX")
    buy!(world, security, quantity: "3", price: "10", date: ~D[2026-01-05])
    detail = "/securities/#{security.id}"

    for address <- [
          detail <> "?tab=predictions",
          "/securities?q=Privacy&holding=all",
          "/securities?cur[]=EUR&cur[]=USD&q=x",
          "/cashflow?tab=realized&hindsight=rate&hindsight_rate=3",
          "/predictions?author=agent",
          starter_path!("holdings") <> "?period=ytd",
          "/transactions?keep=1",
          "/journal?keep=1",
          "/?keep=1"
        ],
        do: assert(conn |> open(address) |> switches() == switches_to(address))

    assert conn |> open("/journal?locale=de&keep=1") |> switches() ==
             switches_to("/journal?keep=1")

    view = open(conn, detail)
    view |> element("#detail-tab-predictions") |> render_click()
    assert switches(view) == switches_to(detail <> "?tab=predictions")

    doubled = get(conn, "http://www.example.com/" <> detail <> "?tab=predictions")

    assert doubled |> html_response(200) |> switches() ==
             switches_to(detail <> "?tab=predictions")
  end

  # Where the page's three links lead, and where they lead on `address`.
  defp switches(page),
    do:
      for(
        id <- ["privacy-mode", "locale-en", "locale-de"],
        do: attribute(page, "#" <> id, "href")
      )

  defp switches_to(address),
    do: for(choice <- ["privacy=on", "locale=en", "locale=de"], do: address <> "&" <> choice)
end
