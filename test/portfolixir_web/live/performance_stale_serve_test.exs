defmodule PortfolixirWeb.PerformanceStaleServeTest do
  # What a page shows between a booking and the figure computed with it
  # (ADR-0032 §6 and §7, issue 562): the last known one, named as that, and
  # what is left where the computation fails. The memo itself is
  # test/portfolixir/derived/derived_test.exs.
  #
  # async: false -- the memo and the derived layer's switch are the whole VM's.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest,
    only: [element: 2, has_element?: 2, has_element?: 3, live: 2, render_click: 1]

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, item: 5, stacked: 1, starter_path!: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, exact: 2, node!: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, day: 1, delivery!: 6, put_quotes!: 2]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Repo

  @stale "[data-role='performance-stale']"
  @section "#dashboard-performance-section"
  @badge "[data-role='period-badge']"
  @basis "[data-role='performance-basis']"
  @tile_mark "[data-role='overview-stale']"

  @sizes ~w(S M L)

  setup do
    Memo.reset()
    # `lifetimes: []` keeps the registry's own, whatever config.exs sets.
    DerivedConfig.enable!(lifetimes: [])

    world = base_world()
    security = create_security!(name: "Nordic Timber Holdings AB")
    book = &buy!(world, security, quantity: "10", price: "100", date: &1)
    %{world: world, security: security, book: book}
  end

  # Computes the series, then books again: what was computed is the previous
  # generation now, the one a page shows while it computes the next.
  defp supersede!(book, date) do
    Performance.view_analysis(nil, base_currency: "EUR")
    book.(date)
    assert %{daily: [_ | _]} = Performance.previous_view_analysis(nil, base_currency: "EUR")
  end

  # The address of a dashboard of the section „Performance“ alone, as its item
  # keeps it.
  defp section!(settings \\ %{}) do
    dashboard = dashboard!("Series", [item("performance", "row", 1, 1, settings)])
    "/dashboards/#{dashboard.id}"
  end

  # `text` with the instant a series was computed at, which no test knows,
  # written as `<instant>`.
  defp timeless(text, instant), do: String.replace(text, instant, "<instant>")

  # User story (ADR-0032 §6, issue 562; ADR-0039 C4; the days as #1087 writes
  # them):
  # As the operator opening a dashboard right after a booking,
  # I want „Performance“ to draw the last known series at once, with what it
  # holds and that it is being recomputed, and the fresh one in its place as
  # soon as it is there,
  # so that a recomputation never puts a skeleton where a number could be, nor
  # an old number without its name.
  test "the section shows the superseded series named as that, then the fresh one", %{
    conn: conn,
    book: book
  } do
    path = section!()
    book.(~D[2024-01-02])
    {year_ago, today} = {Date.shift(day(0), year: -1), day(0)}

    for {conn, booked, stale, basis, instant} <- [
          {conn, ~D[2024-04-02],
           "Superseded series — One booking through 2024-01-02, computed <instant>, " <>
             "as of #{today}. Recomputing.", "#{year_ago} – #{today} · computed <instant>",
           ~r/\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC/},
          {german(conn), ~D[2024-05-02],
           "Überholte Kurve — 2 Buchungen bis 02.04.2024, berechnet <instant>, " <>
             "per #{german_day(today)}. Neuberechnung läuft.",
           "#{german_day(year_ago)} – #{german_day(today)} · berechnet <instant>",
           ~r/\d{2}\.\d{2}\.\d{4} \d{2}:\d{2} UTC/}
        ] do
      supersede!(book, booked)

      {:ok, page, html} = live(conn, path)
      assert html |> text(@stale) |> timeless(instant) == stale
      # The series is drawn with it, not a skeleton.
      assert node!(html, @badge)
      assert node!(html, "#{@section} figure[data-chart-mode='ttwror']")
      assert texts(html, "#{@section} [aria-busy='true']") == []

      settle(page)
      refute has_element?(page, @stale)
      assert node!(page, @badge)
      assert page |> text(@basis) |> timeless(instant) == basis
    end
  end

  # User story (ADR-0032 §6; #1366):
  # As the operator opening „Allokation & Ziele“ while the series is recomputed,
  # I want the summary line, which has no room for a last known figure's name,
  # to hold the return's place as busy,
  # so that I do not take the gap for a missing figure.
  test "the summary line holds the return's place as busy until it is there", %{
    conn: conn,
    book: book
  } do
    book.(~D[2024-01-02])
    supersede!(book, ~D[2024-04-02])
    {:ok, page, html} = live(conn, starter_path!("allocation_targets"))

    summary = "[data-role='kpi-summary']"
    waiting = ".value-slot-pending[aria-busy='true'][data-waits='performance']"
    assert attribute(html, summary, "aria-busy") == "true"
    assert [_slot] = texts(html, "#{summary} #{waiting}")

    settle(page)
    assert has_element?(page, "#{summary}:not([aria-busy]) strong", "%")
    refute has_element?(page, "#{summary} .value-slot-pending")
  end

  # User story (ADR-0032 §6):
  # As the operator whose section opens at the categories,
  # I want the last known return with its name while the bands are computed,
  # which have no last known answer, and nothing superseded once I have seen
  # the fresh series,
  # so that a switch never brings an old number back.
  test "a level has the superseded badge alone, and no switch brings it back", %{
    conn: conn,
    book: book
  } do
    path = section!(%{"level" => "category"})
    book.(~D[2024-01-02])
    supersede!(book, ~D[2024-04-02])

    {:ok, page, html} = live(conn, path)
    assert [_mark] = texts(html, @stale)
    assert node!(html, @badge)
    assert texts(html, "#{@section} figure") == []
    assert [_waiting] = texts(html, "#{@section} [aria-busy='true']")

    settle(page)
    refute has_element?(page, @stale)

    switched =
      page |> element("#{@section} button[phx-value-level='total']") |> render_click()

    assert texts(switched, @stale <> ", " <> @badge) == []
    settle(page)
    assert node!(page, @badge)
  end

  # User story (ADR-0032 §6; ADR-0039 C4, FR-1 property 3):
  # As the operator opening a dashboard with nothing computed yet,
  # I want no word of a superseded series, and the fresh one to say when it
  # was computed,
  # so that a figure is never silent about its age.
  test "the section without a superseded series names none, and dates the fresh one", %{
    conn: conn,
    book: book
  } do
    path = section!()
    book.(~D[2024-01-02])

    {:ok, page, html} = live(conn, path)
    assert html |> document() |> Floki.find(@stale <> ", " <> @badge) == []

    settle(page)
    refute has_element?(page, @stale)
    assert node!(page, @badge)
    assert text(page, @basis <> " [data-role='performance-as-of']") =~ ~r/computed .+ UTC$/
  end

  # A dashboard with „Total value“ at every size, over shares that came in at
  # 100 yesterday and are quoted at 110 today.
  defp totals!(%{world: world, security: security}) do
    delivery!(world, "inbound_delivery", security, "10", day(-1), price: "100")
    put_quotes!(security, [{day(-1), "100"}, {day(0), "110"}])
    dashboard!("Totals", stacked(for(size <- @sizes, do: {"total_value", size})))
  end

  # The tiles of a page, by size.
  defp tiles(source) do
    found = source |> document() |> Floki.find("[data-widget-kind='total_value']")
    assert length(found) == length(@sizes)
    Enum.zip(@sizes, found)
  end

  # User story (ADR-0032 §6, issue 562; #1090, UX-DR20; Sprint 34 C4):
  # As the operator opening a dashboard right after a booking,
  # I want the total's tile, at any size, to show the last known return named
  # as that until the total is there,
  # so that the tile is never a bare skeleton, nor an old number without its
  # name.
  #
  # Acceptance criteria:
  # - The tile names the return's period and how many bookings it holds, in
  #   the page's language, and shows no skeleton.
  # - Each language's page is opened after ten shares more were bought at 100
  #   today: the return is the one before them, the total the one with them.
  test "the total's tile shows the last known return at every size, then the total", context do
    totals!(context)
    {yesterday, today} = {day(-1), day(0)}

    for {conn, period, last_known, total} <- [
          {context.conn, "year to date",
           "Last known: +10.0% year to date — one booking through #{yesterday}, " <>
             "as of #{today}. Recomputing.", "Everything 1,200.00 EUR"},
          {german(context.conn), "seit Jahresbeginn",
           "Letzter Stand: +20,0\u00A0% seit Jahresbeginn — 2 Buchungen bis #{german_day(today)}, " <>
             "per #{german_day(today)}. Wird neu berechnet.", "Alles 1.300,00 EUR"}
        ] do
      supersede!(context.book, today)

      {:ok, page, html} = live(conn, "/")

      for {size, tile} <- tiles(html) do
        assert {size, text(tile, @tile_mark <> " > span")} == {size, period}
        assert {size, text(tile, "[data-role='stale-ttwror']")} == {size, last_known}
        assert {size, Floki.find(tile, "[data-role='overview-skeleton']")} == {size, []}
      end

      for {size, tile} <- tiles(settle(page)) do
        assert {size, Floki.find(tile, @tile_mark)} == {size, []}
        assert {size, exact(tile, "[data-slot='figure']")} == {size, total}
      end
    end
  end

  # User story (ADR-0032 §6, issue 562):
  # As the operator opening a dashboard with nothing computed yet,
  # I want the total's tile to say that it computes, and no last known figure,
  # so that no number stands there that was never computed.
  test "the total's tile without a superseded figure says that it computes", context do
    totals!(context)

    {:ok, page, html} = live(context.conn, "/")

    for {size, tile} <- tiles(html) do
      assert {size, text(tile, "[data-role='overview-skeleton']")} == {size, "computing"}
      assert {size, Floki.find(tile, @tile_mark)} == {size, []}
    end

    for {size, tile} <- tiles(settle(page)),
        do:
          assert({size, exact(tile, "[data-slot='figure']")} == {size, "Everything 1,100.00 EUR"})
  end

  # User story (ADR-0032 §6 and §7, point 5):
  # As a local portfolio maintainer whose series is being recomputed,
  # I want a recomputation that fails to say so where the mark stood,
  # so that a superseded number is never left standing as if it had been
  # confirmed, and no figure waits for an answer that will not come.
  #
  # Acceptance criteria:
  # - „Performance“ keeps the superseded series under an alert that it is
  #   superseded and which data it holds; the mark "Recomputing" is gone.
  # - Without an earlier series it says that the computation failed, and
  #   nothing in it is busy.
  # - The dashboard drops the last known figure and says that its figures
  #   could not be loaded; „Performance“ says it in its own tile.
  describe "a recomputation that fails" do
    # The failed walk's own report.
    @describetag :capture_log

    test "is an alert in the section, with an earlier series and without", %{
      conn: conn,
      book: book
    } do
      path = section!()
      book.(~D[2024-01-02])
      supersede!(book, ~D[2024-04-02])
      refuse_fresh_walks!()
      alert = "[data-role='performance-section-failed'][role='alert']"

      {:ok, page, first} = live(conn, path)
      assert [_mark] = texts(first, @stale)
      settle(page)

      assert text(page, alert) =~
               ~r/^Recomputation failed\. The shown series is superseded: One booking through 2024-01-02, computed .+\. Reload retries\.$/

      refute has_element?(page, @stale)
      assert text(page, @badge) =~ "(1Y)"
      assert texts(page, "[aria-busy='true']") == []

      Memo.reset()

      {:ok, page, first} = live(conn, path)
      assert texts(first, @stale) == []
      settle(page)

      assert text(page, alert) == "Computation failed. Reload retries."
      refute has_element?(page, @badge)
      assert texts(page, "[aria-busy='true']") == []
    end

    test "takes the last known figure off the dashboard", %{conn: conn, book: book} do
      book.(day(-1))
      supersede!(book, day(0))
      dashboard = dashboard!("Failed", stacked([{"total_value", "M"}, {"performance", "L"}]))
      # Two reads walk here, and one would find the other's walk in the memo:
      # without the closes no walk comes to an end.
      Repo.query!("ALTER TABLE security_quotes RENAME COLUMN close TO close_unreadable")

      {:ok, page, first} = live(conn, "/dashboards/#{dashboard.id}")
      assert [_mark] = texts(first, "#dashboard-wealth #{@tile_mark}")
      settle(page)

      assert text(page, "#dashboard-load-error") ==
               "Problem Couldn't load the dashboard figures."

      refute has_element?(page, @tile_mark)

      assert text(page, "#dashboard-performance [data-role='performance-failed']") ==
               "Computation failed. Reload retries."

      assert texts(page, "#dashboard-overview [aria-busy='true']") == []
    end
  end

  # The walk is stored in `derived_values`, as the application configures it.
  # A table that takes no further row ends the walk, and none of the page's
  # other reads, in an error; the sandbox takes the constraint back.
  defp refuse_fresh_walks! do
    DerivedConfig.enable!(lifetimes: [performance_view_analysis: :durable])
    Repo.query!("ALTER TABLE derived_values ADD CONSTRAINT refused CHECK (false) NOT VALID")
  end

  defp german_day(date), do: Calendar.strftime(date, "%d.%m.%Y")
end
