defmodule PortfolixirWeb.RedirectControllerTest do
  # The addresses of the pages a dashboard took the place of (ADR-0062's
  # second amendment of 2027-01-01, points 5 and 6; #1620): each leads to the
  # stored starter, or to its template. That the login stands before them is
  # test/portfolixir_web/ui_auth_test.exs.
  #
  # group: :dashboards -- stores dashboards through the context, whose create
  # takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, template_copy!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Journal.Entry
  alias Portfolixir.Repo

  defp answer(conn, path), do: conn |> get(path) |> redirected_to()

  defp dashboard(key, query \\ ""),
    do: "/dashboards/#{template_copy!(key).id}" <> query

  # User story (#1620):
  # As the operator who opens a link to Wealth from a note, from an agent's
  # answer or from the browser's history,
  # I want the dashboard that took its place,
  # so that the links I kept stay good.
  #
  # Acceptance criteria:
  # - /portfolio leads to the dashboard stored from „Bestände“, its tab
  #   „allocation“ to the one from „Allokation & Ziele“, any other tab to the
  #   first.
  # - With two copies of a template the first in the menu answers, whichever
  #   was made first. A dashboard of the operator's own never does.
  test "Wealth's addresses lead to the stored starters", %{conn: conn} do
    dashboard!("Mine", [])
    holdings = template_copy!("holdings")
    allocation = dashboard("allocation_targets")

    for path <- ["/portfolio", "/portfolio?tab=holdings", "/portfolio?tab=__nope__"],
        do: assert(answer(conn, path) == "/dashboards/#{holdings.id}", path)

    assert answer(conn, "/portfolio?tab=allocation") == allocation

    second = template_copy!("holdings")
    assert answer(conn, "/portfolio") == "/dashboards/#{holdings.id}"
    {:ok, _moved} = Dashboards.reposition_dashboard(Actor.owner_ui(), second.id, 1)
    assert answer(conn, "/portfolio") == "/dashboards/#{second.id}"
  end

  # User story (#1620):
  # As the operator who kept a link to a tab of the cash flow page,
  # I want the dashboard to open at the section that draws it now,
  # so that the link still shows my costs and not the first thing on the page.
  #
  # Acceptance criteria:
  # - /cashflow leads to the dashboard stored from „Cashflow“, and each of its
  #   four tabs opens one section at its full size; any other tab opens the
  #   dashboard.
  # - /income, the page's first address, opens the section „Erträge“.
  # - A view, a period and a year go along. What the page alone knew, the
  #   comparison of „Nach dem Verkauf“, stays behind.
  test "the cash flow page's addresses lead to its sections", %{conn: conn} do
    cashflow = dashboard("cashflow")

    for {asked, kept} <- [
          {"/cashflow", ""},
          {"/cashflow?tab=__nope__", ""},
          {"/cashflow?tab[]=costs", ""},
          {"/cashflow?tab=income", "?full=income"},
          {"/cashflow?tab=flows", "?full=external_flows"},
          {"/cashflow?tab=costs", "?full=costs"},
          {"/cashflow?tab=realized", "?full=realized_gains"},
          {"/cashflow?tab=realized&hindsight=rate&hindsight_rate=3", "?full=realized_gains"},
          {"/cashflow?year=2025", "?period=year%3A2025"},
          {"/cashflow?tab=costs&view=7&period=ytd", "?full=costs&scope=7&period=ytd"},
          {"/income", "?full=income"},
          {"/income?year=2025", "?full=income&period=year%3A2025"}
        ],
        do: assert(answer(conn, asked) == cashflow <> kept, asked)
  end

  # Acceptance criteria:
  # - Without a copy the address leads to „Neues Dashboard“ with the template
  #   in front, and stores nothing: no dashboard and no journal entry.
  test "without a stored starter an address leads to its template and stores nothing",
       %{conn: conn} do
    dashboard!("Mine", [])
    entries = Repo.aggregate(Entry, :count)

    for {path, template} <- [
          {"/portfolio", "holdings"},
          {"/portfolio?view=total&period=ytd", "holdings"},
          {"/portfolio?tab=allocation", "allocation_targets"},
          {"/cashflow?tab=costs&view=total", "cashflow"},
          {"/income", "cashflow"}
        ],
        do: assert(answer(conn, path) == "/dashboards/new?template=#{template}", path)

    assert [%{name: "Mine"}] = Dashboards.list_dashboards()
    assert Repo.aggregate(Entry, :count) == entries
  end

  # User story (#1620):
  # As the operator whose link names a view, a period or a benchmark,
  # I want the dashboard to open with them,
  # so that the link shows what it was kept for.
  #
  # Acceptance criteria:
  # - The view goes along as the dashboard's scope, Everything included; a
  #   period a dashboard knows as it is, a year as the period of that year;
  #   the benchmarks as they are.
  # - What a dashboard cannot open with stays behind: a range of two days, a
  #   period and a view that are none, a widget's own switches.
  test "a view, a period and the benchmarks of an address go along", %{conn: conn} do
    holdings = dashboard("holdings")

    for {asked, kept} <- [
          {"view=7", "?scope=7"},
          {"view=total", "?scope=total"},
          {"view=__nope__", ""},
          {"period=ytd", "?period=ytd"},
          {"period=saved:3", ""},
          {"period=__nope__", ""},
          {"period[]=ytd", ""},
          {"period=year&year=2025", "?period=year%3A2025"},
          {"year=__nope__", ""},
          {"period=custom&from=2025-01-02&to=2025-02-03", ""},
          {"view=7&period=max&level=category&sort=change&scale=ttwror", "?scope=7&period=max"},
          {"benchmark[]=security:4&benchmark[]=security:5&benchmark_rate=2",
           "?benchmark%5B%5D=security%3A4&benchmark%5B%5D=security%3A5&benchmark_rate=2"}
        ],
        do: assert(answer(conn, "/portfolio?" <> asked) == holdings <> kept, asked)
  end
end
