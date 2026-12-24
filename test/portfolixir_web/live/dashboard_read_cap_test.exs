defmodule PortfolixirWeb.DashboardReadCapTest do
  # A page's background reads: one per name at a time (the newest period
  # wins per scope) and at most four at work, whatever the layout holds. A
  # layout of forty widgets once started 321 workers in one burst (Sprint 31
  # closing act).
  #
  # async: false -- the probe counts the workers under the one
  # `Portfolixir.CappedTasks` supervisor, which other tests' pages share.
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest, only: [live: 2, render_hook: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3, view!: 2]

  import PortfolixirWeb.PageHelpers, only: [document: 1, settle: 1]

  # The page's reads at work at once (`DashboardLive`'s `@max_reads`), and
  # the slack a sample may catch: a worker that has answered but not yet
  # exited while the next one starts.
  @cap 4
  @slack 2

  # Each item asks two reads of its own view, so a dozen would put 24 to
  # work at once.
  @items 12

  # User story:
  # As the operator whose dashboard holds many widgets on many views,
  # I want the page to run only a few reads at once, and a burst of period
  # switches to read only the period I stopped on,
  # so that one layout cannot load the machine with hundreds of walks.
  #
  # Acceptance criteria:
  # - A dozen items on views of their own, opened and switched through the
  #   seven other periods: never more than the cap (4) and a small slack of
  #   workers in flight at once.
  # - Every read still lands: once the page is no longer busy, every item
  #   draws its change for the period it stopped on (Max).
  test "a layout's reads are capped and the newest period wins per scope", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Capped Synthetic Co")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "120")

    layout =
      for n <- 0..(@items - 1) do
        view = view!("Capped view #{n}", :all)
        item("total_value", "S", rem(n, 4) * 3 + 1, div(n, 4) * 2 + 1, %{"view_id" => view.id})
      end

    dashboard = dashboard!("Wide", layout)

    parent = self()
    sampler = spawn_link(fn -> sample(parent, 0) end)
    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")

    for period <- ~w(1d 1w 1m 3m ytd 3y max),
        do: render_hook(view, "set_period", %{"period" => period})

    settle(view)
    send(sampler, :stop)
    assert_receive {:peak, peak}
    assert peak in 1..(@cap + @slack), "#{peak} workers in flight at once"

    page = document(view)
    assert Floki.attribute(page, "#dashboard-grid", "aria-busy") == []
    changes = Floki.find(page, "[data-role='card-period-change']")

    assert length(changes) == @items
    assert Enum.all?(changes, &(Floki.text(&1) =~ "TTWROR · Max")), inspect(changes)
    assert Enum.all?(changes, &(Floki.find(&1, ".value-skeleton") == [])), inspect(changes)
  end

  defp sample(parent, peak) do
    receive do
      :stop -> send(parent, {:peak, peak})
    after
      5 ->
        workers = length(Task.Supervisor.children(Portfolixir.CappedTasks))
        sample(parent, max(peak, workers))
    end
  end
end
