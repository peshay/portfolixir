defmodule PortfolixirWeb.NavigationTest do
  # The frame around every page: the sidebar, the top bar and the area tabs,
  # and the setup guide of an empty instance. Which entry a page marks, and
  # the phone's tab bar, are menu_test.exs; the collapsed rail, the theme and
  # the accent at work test/browser/rail_persists.js and storage_blocked.js;
  # when the line for a page without its connection is shown connection_line.js;
  # which language a request is answered in plugs/locale_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  # The links under `selector`, in the page's order: each one's text and
  # where it leads.
  defp links(source, selector) do
    source
    |> document()
    |> Floki.find(selector <> " a")
    |> Enum.map(&{text(&1), attribute(&1, "a", "href")})
  end

  # User story (ADR-0024; the cold-start review):
  # As a new user on an empty instance,
  # I want the Overview to lead me through what to set up, in order, and
  # every step and every count to take me there,
  # so that I start with an account and its depot, which the other pages ask
  # for first, and no "0" is a dead end.
  #
  # Acceptance criteria:
  # - The steps are a numbered list; none asks for a portfolio, and no count
  #   names one.
  test "an empty instance's Overview leads through the setup", %{conn: conn} do
    page = open(conn, "/")

    assert links(page, "#workflow-path > ol > li") == [
             {"Create one cash account", "/portfolios"},
             {"Link one depot to one cash account", "/portfolios"},
             {"Create securities", "/securities"},
             {"Record manual buy and sell transactions", "/transactions"},
             {"Review current holdings", "/transactions"}
           ]

    assert links(page, "section[aria-label='Setup counts']") == [
             {"Securities 0", "/securities"},
             {"Cash accounts 0", "/portfolios"},
             {"Depots 0", "/portfolios"},
             {"Transactions 0", "/transactions"}
           ]
  end

  # User story (the owner's report of 2027-01-01):
  # As the operator whose page never gets its live connection,
  # I want the first HTML to hold all it takes to say so,
  # so that a page with grey places is not wordless, whatever came after it.
  #
  # Acceptance criteria:
  # - The page as the server first sends it has the empty status region over
  #   its content, outside any part a widget draws, with the words in the
  #   page's language.
  # - The script that fills it stands before the two it must not depend on.
  test "the first HTML can say that the page has no connection", %{conn: conn} do
    for {reader, words} <- [
          {conn, "No connection to the server. The figures load once it is back."},
          {german(conn),
           "Keine Verbindung zum Server. Die Zahlen laden, sobald sie wieder steht."}
        ],
        path <- ["/", "/portfolio", "/securities"] do
      html = reader |> get(path) |> html_response(200)
      line = ".app-frame > .topbar + #connection-line[role='status']"

      assert {path, attribute(html, line, "data-words")} == {path, words}
      assert text(html, line) == ""
      assert [_main] = html |> document() |> Floki.find("#connection-line + main")

      scripts =
        for script <- html |> document() |> Floki.find("body > script"),
            do: attribute(script, "script", "id") || attribute(script, "script", "src")

      assert ["connection-line-script", "/vendor/phoenix.min.js" | _rest] = scripts
    end
  end

  # User story (ADR-0022 and its amendment of 2026-11-21):
  # As the operator,
  # I want the sidebar to list the dashboards, what I explore and, last, what
  # I maintain, each named after what it opens,
  # so that every destination answers a task.
  #
  # Acceptance criteria:
  # - Every entry is a link; there is none for a page that does not exist,
  #   and none for one a tab leads to (cash flow, imports).
  test "the sidebar lists the pages by what they are for", %{conn: conn} do
    page = open(conn, "/")

    entries = [
      {"Dashboards", [{"Overview Template", "/"}, {"New dashboard", "/dashboards/new"}]},
      {"Discover",
       [
         {"Wealth", "/portfolio"},
         {"Securities", "/securities"},
         {"News", "/news"},
         {"All widgets", "/widgets"}
       ]},
      {"Maintenance",
       [
         {"Transactions", "/transactions"},
         {"Accounts & depots", "/portfolios"},
         {"Views", "/buckets"},
         {"Classifications", "/classifications"},
         {"Audit journal", "/journal"}
       ]}
    ]

    groups = page |> document() |> Floki.find("#app-sidebar .nav-group")
    assert Enum.map(groups, &{text(&1, ".nav-group-head"), links(&1, "div")}) == entries

    named = for {_group, group} <- entries, {name, _path} <- group, do: name
    assert texts(page, "#app-sidebar nav .nav-link") == named
  end

  # User story (ADR-0022):
  # As the operator,
  # I want Wealth's pages to share one row of tabs, and the booking history
  # and the import another,
  # so that analytics live in one place and importing is one more way to
  # record transactions.
  #
  # Acceptance criteria:
  # - Every page of an area draws the same tabs and marks its own.
  test "the pages of an area share its tabs, each marking its own", %{conn: conn} do
    # Wealth's pages draw their tabs once there is an account.
    base_world()

    wealth = [
      {"Holdings", "/portfolio"},
      {"Allocation & targets", "/portfolio?tab=allocation"},
      {"Cash flow", "/cashflow"},
      {"Snapshots", "/snapshots"},
      {"Tax", "/tax"},
      {"Risk", "/risk"},
      {"Predictions", "/predictions"}
    ]

    transactions = [{"History", "/transactions"}, {"Import", "/imports"}]

    for tabs <- [wealth, transactions], {name, path} <- tabs do
      page = open(conn, path)
      assert {path, links(page, "nav[data-role='area-tabs']")} == {path, tabs}

      assert {path, texts(page, "[data-role='area-tabs'] [aria-current='page']")} ==
               {path, [name]}
    end
  end

  # User story:
  # As the operator on any page,
  # I want the theme, the accent and the language in the top bar, each choice
  # named, and one control for the sidebar,
  # so that how the app looks is set where I am and the frame stays simple.
  #
  # Acceptance criteria:
  # - Every stylesheet, icon, logo and script the frame names is served.
  # - The sidebar's one toggle stands in the top bar and works its checkbox.
  # - The theme offers the system's, light and dark, the accent the logo's
  #   three colours; each choice has a name and says whether it is the one.
  # - The theme's title, its hidden label and its group name it in the page's
  #   language: "Theme", "Erscheinungsbild".
  # - The language switch names both languages and marks the page's.
  test "the frame carries the app's look and the controls over it", %{conn: conn} do
    page = conn |> get("/") |> html_response(200) |> document()

    loaded =
      Floki.attribute(page, "head link, script", "src") ++
        Floki.attribute(page, "head link", "href") ++ Floki.attribute(page, "img", "src")

    for path <- ~w(/app.css /favicon.svg), do: assert(path in loaded)

    for path <- Enum.uniq(loaded), do: assert({path, get(conn, path).status} == {path, 200})
    assert attribute(page, "head meta[name='color-scheme']", "content") == "light dark"

    for brand <- ["#app-sidebar .brand", ".topbar .topbar-brand"] do
      marks = page |> Floki.find(brand <> " img") |> Floki.attribute("src")
      assert {brand, marks} == {brand, ~w(/images/logo-mark-light.svg /images/logo-mark-dark.svg)}
    end

    assert attribute(page, "#app-sidebar-toggle", "type") == "checkbox"

    assert attribute(page, ".topbar label[for='app-sidebar-toggle']", "aria-label") ==
             "Open navigation"

    assert texts(page, "#app-sidebar label, #app-sidebar button") == []

    for {control, name, choices} <- [
          {"theme", "Theme",
           [{"system", "System", "true"}, {"light", "Light", "false"}, {"dark", "Dark", "false"}]},
          {"accent", "Accent color",
           [{"violet", "Violet", "true"}, {"teal", "Teal", "false"}, {"coral", "Coral", "false"}]}
        ] do
      menu = ".topbar details[data-#{control}-control]"
      assert text(page, menu <> " > summary") == name
      assert attribute(page, menu <> " [role='group']", "aria-label") == name

      buttons = page |> Floki.find(menu <> " button")

      assert choices ==
               Enum.map(
                 buttons,
                 &{attribute(&1, "button", "data-#{control}-choice"), text(&1),
                  attribute(&1, "button", "aria-pressed")}
               )
    end

    for {conn, name} <- [{conn, "Theme"}, {german(conn), "Erscheinungsbild"}] do
      page = open(conn, "/")

      assert [name, name, name, name] == [
               attribute(page, "#theme-mode", "aria-label"),
               attribute(page, "#theme-mode summary", "title"),
               text(page, "#theme-mode summary"),
               attribute(page, "#theme-mode .theme-menu-list", "aria-label")
             ]
    end

    assert attribute(page, ".topbar nav.locale-switcher", "aria-label") == "Language"

    languages = page |> Floki.find(".locale-switcher a")

    assert Enum.map(
             languages,
             &{attribute(&1, "a", "aria-label"), attribute(&1, "a", "aria-current")}
           ) ==
             [{"English", "true"}, {"German", nil}]
  end

  # User story:
  # As the operator reading a page full of figures,
  # I want its title in the top bar and nowhere else, over a page as wide as
  # the window,
  # so that the height and the width go to the figures.
  #
  # Acceptance criteria:
  # - Every page of the sidebar bears its entry's name, once, as the page's one
  #   first-level heading.
  # - The content area holds the page's box and nothing beside it, so no page
  #   puts a header of its own above.
  test "every page is named once, in the top bar, over the full width", %{conn: conn} do
    base_world()
    sidebar = conn |> open("/") |> document() |> Floki.filter_out(".nav-badge")

    for {name, path} <- links(sidebar, "#app-sidebar nav") ++ [{"Imports", "/imports"}] do
      page = conn |> open(path) |> document()
      assert {path, texts(page, "#app-topbar-title .topbar-title-text")} == {path, [name]}
      assert {path, length(Floki.find(page, "h1"))} == {path, 1}

      content = Floki.find(page, "main.app-main--workspace > *")
      boxes = Floki.filter_out(content, ":not(.workspace-page, .workspace-panel)")
      assert {path, length(content), length(boxes)} == {path, 1, 1}
    end
  end

  # User story:
  # As the operator whose browser asks for German,
  # I want the app in German until I pick English in the top bar,
  # so that I read my language without setting it first.
  test "a page speaks the browser's language until the switch says another", %{conn: conn} do
    german = put_req_header(conn, "accept-language", "de-DE,de;q=0.9,en;q=0.8")

    for {path, entry, marked} <- [
          {"/", "Wertpapiere", "/?locale=de"},
          {"/?locale=en", "Securities", "/?locale=en"}
        ] do
      page = open(german, path)
      assert {path, text(page, "#nav-securities")} == {path, entry}
      assert {path, attribute(page, ".locale-switcher [aria-current]", "href")} == {path, marked}
    end
  end
end
