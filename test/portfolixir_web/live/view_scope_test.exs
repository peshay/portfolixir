defmodule PortfolixirWeb.ViewScopeLiveTest do
  # The view a page opens on (ADR-0024), on the page of a classification, which
  # keeps the one picked: what a request keeps of a choice is
  # plugs/view_scope_test.exs, the row of views itself
  # components/view_switcher_test.exs, what the page shows under a view
  # classifications_view_scope_test.exs. A dashboard takes its view from its
  # address alone (dashboard_page_test.exs).
  # group: :dashboards -- the async modules that store the default view or that
  # the migration's notice is dismissed never run at the same time: each is one
  # row for the instance (Settings), and a sandboxed test holds it until it
  # ends, so another module's write of the same key would wait for that long.
  # The group is the dashboards' because dashboard_page_test.exs creates one
  # and stores the default view, and a module has one group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.WorldFixtures, only: [base_world: 0, tree!: 1, view!: 2]
  import PortfolixirWeb.PageHelpers, only: [texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Settings

  # The instance on loopback, where the browser labels every request it
  # sends, so a choice made by following the page's own links is remembered
  # (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # User story (ADR-0024):
  # As a local portfolio maintainer,
  # I want the view I picked kept from page to page, and before I pick one the
  # view I made my default,
  # so that I read my trees on the slice of my wealth I steer.
  #
  # Acceptance criteria:
  # - A view picked by its link is active on that page and on the next.
  # - Without a choice the default view is active, without a default
  #   Everything.
  # - Everything, picked, wins over the default as any view does.
  test "the picked view is active, else the default one, else Everything", %{conn: conn} do
    base_world()
    page = "/classifications/#{tree!("Strategy").id}"
    [mine, other] = [view!("Mine", :all), view!("Other", :all)]

    for {default, visited, active} <- [
          {nil, [page], "Everything"},
          {nil, [page <> "?view=#{other.id}"], other.name},
          {nil, [page <> "?view=#{other.id}", page], other.name},
          {mine, [page], mine.name},
          {mine, [page <> "?view=total", page], "Everything"},
          {mine, [page <> "?view=#{other.id}", page], other.name}
        ] do
      :ok = Settings.set_default_view(Actor.owner_ui(), default && default.id)
      html = visited |> Enum.reduce(conn, &get(&2, &1)) |> html_response(200)

      assert texts(html, ".view-switcher__options a[aria-current='true']") == [active],
             "default #{inspect(default && default.name)}, visited #{inspect(visited)}"
    end
  end
end
