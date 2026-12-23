defmodule PortfolixirWeb.MenuTest do
  # Sprint 31 D7 (FR-60; ADR-0022's amendment of 2026-11-21, points 1 to 5;
  # ADR-0062 §6, §9; planning board ux-design-2026-11-21-sprint31/01 ① and
  # ④; idea board ux-design-2026-11-21-idea-i56/02, A): the menu of three
  # groups — Dashboards, Entdecken, Pflege at the foot — and, on a compact
  # window, the tab bar with „Mehr“ and the dashboard switcher in the
  # title. Which layout shows is CSS's choice by the window's size
  # (test/browser/tab_bar_test.exs measures it); this file holds the markup.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable`); every module that creates one
  # joins this group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers, only: [document: 1, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards

  defp groups(view) do
    view
    |> document()
    |> Floki.find("#app-sidebar .nav-group")
    |> Enum.map(fn group ->
      {group |> Floki.find(".nav-group-head") |> Floki.text() |> String.trim(),
       ids(group, "a.nav-link")}
    end)
  end

  # The entries the menu marks. What the eye reads (`is-active`) and what a
  # screen reader does (`aria-current`) are the same ones.
  defp active(view) do
    doc = document(view)
    marked = ids(doc, "#app-sidebar a.nav-link.is-active")
    assert ids(doc, "#app-sidebar a.nav-link[aria-current='page']") == marked
    marked
  end

  defp ids(nodes, selector),
    do: nodes |> Floki.find(selector) |> Enum.flat_map(&Floki.attribute(&1, "id"))

  @discover ~w(nav-portfolio nav-securities nav-news nav-widgets)
  @maintenance ~w(nav-transactions nav-portfolios nav-buckets nav-classifications nav-journal)

  # User story:
  # As the operator opening a fresh instance,
  # I want the menu to list the dashboards first, then what I explore,
  # then the maintenance pages quietly at the foot,
  # so that what I read comes first and what the agent mostly keeps does
  # not take the top.
  #
  # Acceptance criteria:
  # - Three groups in this order: „Dashboards“, „Entdecken“, „Pflege“.
  # - With none stored, „Dashboards“ holds the template „Überblick“ marked
  #   „Vorlage“ (it opens /), then „Neues Dashboard“ (/dashboards/new).
  # - „Entdecken“ holds Vermögen, Wertpapiere, Nachrichten, „Alle Widgets“
  #   (/widgets); „Pflege“, marked quiet, Transaktionen, Konten & Depots,
  #   Ansichten, Klassifizierungen, Audit-Journal.
  test "a fresh instance's menu: the template, Entdecken, Pflege at the foot", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?locale=de")

    assert groups(view) == [
             {"Dashboards", ["nav-dashboard", "nav-new-dashboard"]},
             {"Entdecken", @discover},
             {"Pflege", @maintenance}
           ]

    assert has_element?(view, "#nav-dashboard[href='/']", "Überblick")
    assert has_element?(view, "#nav-dashboard .nav-badge", "Vorlage")
    assert has_element?(view, "#nav-new-dashboard[href='/dashboards/new']", "Neues Dashboard")
    assert has_element?(view, "#nav-portfolio[href='/portfolio']", "Vermögen")
    assert has_element?(view, "#nav-widgets[href='/widgets']", "Alle Widgets")
    assert has_element?(view, "#nav-journal[href='/journal']", "Audit-Journal")
    assert has_element?(view, "#app-sidebar .nav-group--quiet #nav-journal")
    refute has_element?(view, "#app-sidebar .nav-group--quiet #nav-securities")
    assert active(view) == ["nav-dashboard"]

    # Each group is a group named by its title, so a screen reader says
    # which group a link is in (Sprint 31 closing act, the a11y lens).
    for group <- view |> document() |> Floki.find("#app-sidebar .nav-group") do
      assert Floki.attribute(group, "role") == ["group"]
      [labelled_by] = Floki.attribute(group, "aria-labelledby")
      assert [_head] = Floki.find(group, ".nav-group-head ##{labelled_by}")
    end
  end

  # User story:
  # As the operator with dashboards of my own,
  # I want them in the menu in the order I gave them, and the one I read
  # marked,
  # so that I switch between them in one step.
  #
  # Acceptance criteria:
  # - The stored dashboards in `position` order, each linking
  #   /dashboards/:id under its name; no template entry and no „Vorlage“.
  # - On / the first is the current entry; on /dashboards/:id that one,
  #   and no other.
  test "stored dashboards in their order, the one read marked", %{conn: conn} do
    {:ok, alpha} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Alpha"})
    {:ok, beta} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Beta"})
    {:ok, gamma} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Gamma"})
    {:ok, _} = Dashboards.reposition_dashboard(Actor.owner_ui(), gamma.id, 1)
    {:ok, _} = Dashboards.reposition_dashboard(Actor.owner_ui(), alpha.id, 2)
    {:ok, _} = Dashboards.reposition_dashboard(Actor.owner_ui(), beta.id, 3)

    {:ok, view, _html} = live(conn, "/?locale=de")

    ids = Enum.map([gamma, alpha, beta], &"nav-dashboard-#{&1.id}")
    assert hd(groups(view)) == {"Dashboards", ids ++ ["nav-new-dashboard"]}
    assert has_element?(view, "#nav-dashboard-#{beta.id}[href='/dashboards/#{beta.id}']", "Beta")
    refute has_element?(view, "#nav-dashboard")
    refute has_element?(view, "#app-sidebar .nav-badge")
    assert active(view) == ["nav-dashboard-#{gamma.id}"]

    {:ok, view, _html} = live(conn, "/dashboards/#{beta.id}?locale=de")
    assert active(view) == ["nav-dashboard-#{beta.id}"]
  end

  # User story:
  # As the operator on any page, opened from the menu, a bookmark or a link
  # to a page of the old menu,
  # I want the menu, and on a phone the tab bar, to mark the one entry the
  # page belongs to,
  # so that I always see where I am, and the menu of three groups broke no
  # link (ADR-0022's amendment, D-7).
  #
  # Acceptance criteria:
  # - Every address of the menu, of its areas' tabs and of the old menu
  #   opens a page that marks exactly one entry and exactly one tab.
  # - The renamed /income redirects to /cashflow.
  test "every page opens and marks the entry and the tab it belongs to", %{conn: conn} do
    pages = [
      {"/", "nav-dashboard", "tab-dashboards"},
      {"/dashboards/new", "nav-new-dashboard", "tab-dashboards"},
      {"/portfolio", "nav-portfolio", "tab-more"},
      {"/portfolio?tab=allocation", "nav-portfolio", "tab-more"},
      {"/cashflow", "nav-portfolio", "tab-more"},
      {"/snapshots", "nav-portfolio", "tab-more"},
      {"/tax", "nav-portfolio", "tab-more"},
      {"/risk", "nav-portfolio", "tab-more"},
      {"/predictions", "nav-portfolio", "tab-more"},
      {"/securities", "nav-securities", "tab-securities"},
      {"/news", "nav-news", "tab-news"},
      {"/widgets", "nav-widgets", "tab-more"},
      {"/transactions", "nav-transactions", "tab-more"},
      {"/imports", "nav-transactions", "tab-more"},
      {"/portfolios", "nav-portfolios", "tab-more"},
      {"/buckets", "nav-buckets", "tab-more"},
      {"/classifications", "nav-classifications", "tab-more"},
      {"/classifications/new", "nav-classifications", "tab-more"},
      {"/journal", "nav-journal", "tab-more"}
    ]

    for {path, entry, tab} <- pages do
      {:ok, view, _html} = live(conn, path)
      assert active(view) == [entry], "#{path} marks #{inspect(active(view))}"

      tabs = view |> document() |> ids("#app-tabbar .is-active")
      assert tabs == [tab], "#{path} marks the tabs #{inspect(tabs)}"
    end

    assert conn |> get("/income") |> redirected_to() == "/cashflow"
  end

  # User story:
  # As the operator on a phone,
  # I want the menu as a tab bar at the foot — Dashboards, Wertpapiere,
  # Nachrichten, Mehr — with the rest in „Mehr“,
  # so that I reach every page with a thumb (ADR-0022's amendment, point 5).
  #
  # Acceptance criteria:
  # - #app-tabbar holds four entries: „Dashboards“ (/), „Wertpapiere“,
  #   „Nachrichten“ and „Mehr“, a button opening the sheet #app-more.
  # - The sheet holds the rest of „Entdecken“ (Vermögen, „Alle Widgets“)
  #   and all of „Pflege“, under their group names.
  test "the compact tab bar and its „Mehr“ sheet", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?locale=de")

    assert texts(view, "#app-tabbar .app-tab") == [
             "Dashboards",
             "Wertpapiere",
             "Nachrichten",
             "Mehr"
           ]

    assert has_element?(view, "#app-tabbar a#tab-dashboards[href='/'][aria-current='page']")
    assert has_element?(view, "#app-tabbar a#tab-securities[href='/securities']")
    assert has_element?(view, "#app-tabbar a#tab-news[href='/news']")
    assert has_element?(view, "#app-tabbar button#tab-more[popovertarget='app-more']")

    sheet = view |> document() |> Floki.find("#app-more[popover]")
    assert texts(sheet, "h3") == ["Entdecken", "Pflege"]

    assert sheet |> Floki.find("a") |> Enum.flat_map(&Floki.attribute(&1, "href")) ==
             ~w(/portfolio /widgets /transactions /portfolios /buckets /classifications /journal)
  end

  # User story:
  # As the operator on a phone reading a dashboard,
  # I want to switch dashboards from the title, „Überblick ▾“,
  # so that the tab „Dashboards“ needs no list of its own.
  #
  # Acceptance criteria:
  # - On a dashboard the title is also a button that opens
  #   #dashboard-switcher, which lists the menu's dashboard entries, the
  #   one read marked, then „Neues Dashboard“.
  # - Another page's title is no switcher.
  test "the dashboard switcher in the title", %{conn: conn} do
    {:ok, alpha} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Alpha"})
    {:ok, beta} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Beta"})

    {:ok, view, _html} = live(conn, "/dashboards/#{beta.id}?locale=de")

    assert has_element?(
             view,
             "#app-topbar-title button.topbar-switcher[popovertarget='dashboard-switcher']",
             "Beta"
           )

    links = view |> document() |> Floki.find("#dashboard-switcher[popover] a")

    assert Enum.flat_map(links, &Floki.attribute(&1, "href")) ==
             ["/dashboards/#{alpha.id}", "/dashboards/#{beta.id}", "/dashboards/new"]

    assert has_element?(view, "#dashboard-switcher a[aria-current='page']", "Beta")

    {:ok, other, _html} = live(conn, "/securities?locale=de")
    refute has_element?(other, ".topbar-switcher")
    refute has_element?(other, "#dashboard-switcher")
  end
end
