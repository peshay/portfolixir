defmodule PortfolixirWeb.DashboardReadCapTest do
  # A page's background reads, in capped tasks beside the page's own process
  # (#1204, Sprint 21, D-4 answer (b)): one per name at a time (the newest period
  # wins per scope) and at most four at work, whatever the layout holds. A
  # layout of forty widgets once started 321 workers in one burst (Sprint 31
  # closing act).
  #
  # async: false -- the probe counts the workers under the one
  # `Portfolixir.CappedTasks` supervisor, which other tests' pages share, and a
  # lowered heap cap holds for all of them.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest, only: [element: 2, live: 2, render_change: 2, render_hook: 3]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5, starter_path!: 1]
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, settle: 1, text: 2]

  alias Portfolixir.LoweredHeapCap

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

  # User story (#1204):
  # As the operator whose dashboard reads its figures in capped tasks,
  # I want a read the heap cap kills to end in the widget's own failure,
  # so that I read "Couldn't load the allocation." once, instead of a page
  # that drops, reconnects and starts the same read again.
  #
  # Acceptance criteria:
  # - A read killed at the cap reaches the page as a failed read, and the
  #   widget says so.
  # - The page's process survives the kill, and the next read lands.
  test "a read killed at the heap cap fails in its widget, and the page stays up", %{conn: conn} do
    world = base_world()
    security = create_security!(name: "Capped Synthetic Co")
    buy!(world, security, quantity: "8", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Portfolixir.Clock.today(), "110")
    [strategy, region] = for name <- ["Strategy", "Region"], do: tree!(name)
    for tree <- [strategy, region], do: assign!(security, category!(tree, "Core #{tree.name}"))

    page = open(conn, starter_path!("allocation_targets"))
    watch = Process.monitor(page.pid)
    # The test is linked to the page's client: a page that went down would
    # take the test with it before it could say so.
    Process.flag(:trap_exit, true)

    pick = fn tree ->
      page
      |> element("#dashboard-allocation form[phx-change='select_classification']")
      |> render_change(%{"classification_id" => "#{tree.id}"})

      settle(page)
    end

    # The runtime's report of the kill is captured, not asserted.
    capture_log(fn ->
      # The cap the next task takes as its first act, lowered after the page
      # mounted under its own and for this read only: 2 KiB, below what any
      # read holds, so the runtime kills the task at its first collection.
      # The call returns once every kill's report is logged, inside this
      # capture (#1440).
      outcome =
        LoweredHeapCap.run(2_048, fn ->
          try do
            pick.(region)
            text(page, "#dashboard-allocation [data-role='allocation-failed']")
          catch
            :exit, reason -> {:page_down, reason}
          end
        end)

      assert outcome == "Couldn't load the allocation."
      refute_received {:DOWN, ^watch, :process, _page, _reason}
    end)
  end

  # User story:
  # As the operator whose dashboard lands its valuation,
  # I want the twin accounts' portfolio names read in the background, beside the
  # valuation they qualify,
  # so that the page answers my clicks instead of reading three account lists each
  # time the valuation lands.
  test "the twin accounts' portfolio names are read in the background", %{conn: conn} do
    # Without a booking the page is the first steps alone and reads no figure.
    deposit!(base_world(), "1000", ~D[2026-01-10])
    path = starter_path!("holdings")
    {view, queries} = capture_all_queries(fn -> open(conn, path) end)

    # Twins are told apart over every account; the page itself reads one by its id.
    every_account = ~r/FROM "cash_accounts" AS \w+ ORDER BY/
    readers = for query <- queries, query.query =~ every_account, do: query.pid

    assert readers != []
    refute view.pid in readers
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
