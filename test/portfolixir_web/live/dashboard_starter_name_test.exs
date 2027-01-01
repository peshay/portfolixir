defmodule PortfolixirWeb.DashboardStarterNameTest do
  # A starter keeps the name the boot stored, „Overview“, while every screen
  # shows it in the page's language until it is renamed (the S32 closing
  # act). The rule itself, and a renamed starter's, is
  # test/portfolixir/dashboards/dashboard_test.exs.
  #
  # group: :dashboards -- the starters' seed and a create take the count
  # lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters

  @title "#app-topbar-title .topbar-title-text"

  # „Überblick“, the first of the starters stored.
  defp seeded! do
    {:ok, %{stored: ["overview" | _screens]}} = Starters.seed()
    hd(Dashboards.list_dashboards())
  end

  # User story:
  # As the operator whose page speaks German,
  # I want the starter dashboard named „Überblick“ wherever its name
  # stands until I rename it,
  # so that the sidebar, the title and the gallery speak one language.
  #
  # Acceptance criteria:
  # - The seeded starter is stored as „Overview“ with its template key.
  # - On a German page its sidebar entry, the page title and the dashboard
  #   switcher say „Überblick“; on an English page „Overview“.
  # - „Alle Widgets“' picker offers it as „Überblick“.
  # - The gallery counts the name as taken: the dialog for „Überblick“
  #   suggests „Überblick (2)“.
  # - The API answers the stored name, „Overview“, whatever the language
  #   asked for.
  test "an unrenamed starter is named in the page's language; the stored name stays", %{
    conn: conn
  } do
    overview = seeded!()
    assert {overview.name, overview.template_key} == {"Overview", "overview"}

    path = "/dashboards/#{overview.id}"
    places = ["#nav-dashboard-#{overview.id}", @title, "#app-topbar-title .topbar-switcher__name"]

    view = conn |> german() |> open(path)
    assert Enum.map(places, &text(view, &1)) == List.duplicate("Überblick", 3)
    refute render(view) =~ ">Overview<"

    english = open(conn, path <> "?locale=en")
    assert Enum.map(places, &text(english, &1)) == List.duplicate("Overview", 3)

    widgets = conn |> german() |> open("/widgets")

    widgets
    |> element("[data-role='widget-card'][data-widget-kind='snapshots']")
    |> render_click()

    widgets |> element("[data-role='add-widget']") |> render_click()
    # The picker lists every stored dashboard, the other starters after it.
    assert text(widgets, "li:first-child [data-role='add-to']") == "Überblick"

    gallery = conn |> german() |> open("/dashboards/new")
    gallery |> element("[data-template='overview']") |> render_click()

    assert attribute(gallery, "#new-dashboard-form input[name='dashboard[name]']", "value") ==
             "Überblick (2)"

    answer =
      api_conn()
      |> put_req_header("accept-language", "de")
      |> get("/api/v1" <> path)
      |> json_response(200)

    assert answer["data"]["name"] == "Overview"
    assert Dashboards.get_dashboard(overview.id).name == "Overview"
  end

  # User story (Sprint 34 closing act, correctness lens, finding 4):
  # As the operator who edits the starter on a German page,
  # I want „Fertig“ to compare what I typed, trimmed, with the name as it
  # is shown,
  # so that a stray space does not rename the starter and a name I typed
  # is never answered „gespeichert“ while nothing was stored.
  #
  # Acceptance criteria:
  # - „Überblick “ (a trailing space) is no rename: the stored name stays
  #   „Overview“ with its template key, so the starter keeps following the
  #   page's language, and with the layout untouched the bar says
  #   „Keine Änderungen zu speichern.“ (until the closing act it stored
  #   „Überblick“, a German name for good).
  # - „Mein Blick“ typed is stored as typed and the bar says „Dashboard
  #   gespeichert.“.
  test "the typed name, trimmed, is compared with the name as shown", %{conn: conn} do
    overview = seeded!()

    edit = fn name ->
      view = conn |> german() |> open("/dashboards/#{overview.id}")
      view |> element("[data-role='edit-start']") |> render_click()
      view |> element("#dashboard-edit-name-form") |> render_change(%{"name" => name})
      view |> element("[data-role='edit-done']") |> render_click()
      view
    end

    view = edit.("Überblick ")
    stored = Dashboards.get_dashboard(overview.id)
    assert {stored.name, stored.lock_version} == {"Overview", overview.lock_version}
    assert text(view, "#dashboard-edit-status") == "Keine Änderungen zu speichern."
    assert text(view, @title) == "Überblick"

    view = edit.("Mein Blick")
    assert Dashboards.get_dashboard(overview.id).name == "Mein Blick"
    assert text(view, "#dashboard-edit-status") == "Dashboard gespeichert."
  end
end
