defmodule PortfolixirWeb.PerformanceStaleServeTest do
  # What the pages show while a performance series is computed again
  # (ADR-0032 §6 and §7): the last known one, marked, and what is left where
  # the computation fails. The memo itself is
  # test/portfolixir/derived/derived_test.exs. async: false -- the memo and the
  # derived layer's switch are the instance's.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Portfolixir.DashboardFixtures,
    only: [dashboard!: 2, overview_until_sprint33!: 0, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, day: 1]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, settle: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Classifications
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  setup do
    Memo.reset()
    # `lifetimes: []` keeps the registry defaults this file was written
    # against, independent of what config.exs activates.
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  # Ten shares, bought at 100 on `date`.
  defp world!(date) do
    Classifications.ensure_builtins()
    world = base_world(name: "Stale", cash_name: "Stale Cash", depot_name: "Stale Depot")
    security = create_security!(name: "Stale AG", ticker: nil)
    buy!(world, security, quantity: "10", price: "100", date: date)
    Map.put(world, :security, security)
  end

  # The same, its series computed once and then superseded by a booking: the
  # previous generation is now what §6 serves. The surfaces read the
  # cross-portfolio view walk (#577), so that is the scope superseded here; the
  # per-portfolio memo keeps its own §6 coverage in the memo integration test.
  defp superseded_world!(date) do
    world = world!(date)
    Performance.view_analysis(nil, base_currency: "EUR")
    buy!(world, world.security, quantity: "10", price: "110", date: ~D[2024-04-02])
    assert %{daily: [_ | _]} = Performance.previous_view_analysis(nil, base_currency: "EUR")
    world
  end

  @chart_mark "[data-role='performance-stale']"
  @tile_mark "[data-role='overview-stale']"
  @badge "[data-role='period-badge']"

  # User story (2026-07-29, ADR-0032 §6, issue #562):
  # As a local portfolio maintainer,
  # I want the last known series shown immediately while a fresh one computes,
  # so that a recomputation never puts a skeleton where a number could be.
  #
  # Acceptance criteria:
  # - The superseded series renders IMMEDIATELY, labelled with the data it
  #   contains (booking count, newest booking, as-of) and a recomputing
  #   marker — never as a bare number (owner requirement).
  # - When the fresh series lands, the banner disappears in the same update.
  # - Wealth's other tab, whose summary line has no room for that label,
  #   holds the figure's place with the app's busy placeholder.
  # - The dashboard's „Gesamtwert“ serves the last known YTD figure the same
  #   way, at S and at M. Its label and its sentence say the period in words,
  #   "year to date", in German "seit Jahresbeginn" (#1090; UX-DR20).
  # - Without a superseded generation, the skeleton renders as before.
  describe "while a fresh series computes" do
    test "the Wealth chart serves the superseded series labelled, then swaps", %{conn: conn} do
      superseded_world!(~D[2024-01-02])
      {:ok, page, first} = live(conn, "/portfolio")

      assert text(first, @chart_mark) =~
               ~r/Superseded series — One booking through 2024-01-02, computed .+\. Recomputing\.$/

      # The series itself renders: a number, not a skeleton.
      assert [_badge] = texts(first, @badge)

      swapped = render_async(page)
      assert texts(swapped, @chart_mark) == []
      assert [_badge] = texts(swapped, @badge)
    end

    # #1366: the busy-marker rule of busy_placeholders_test, found by the
    # browser privacy walk on #1436.
    test "the Allocation tab marks its return busy", %{conn: conn} do
      superseded_world!(~D[2024-01-02])
      {:ok, page, first} = live(conn, "/portfolio?tab=allocation")

      summary = "[data-role='kpi-summary']"
      waiting = ".value-slot-pending[aria-busy='true'][data-waits='performance']"
      assert attribute(first, summary, "aria-busy") == "true"
      assert [_slot] = texts(first, "#{summary} #{waiting}")

      settle(page)
      assert has_element?(page, "#{summary}:not([aria-busy]) strong", "%")
      refute has_element?(page, "#{summary} .value-slot-pending")
    end

    test "the chart without an earlier series loads as before", %{conn: conn} do
      world!(~D[2024-01-02])
      {:ok, page, first} = live(conn, "/portfolio")
      assert texts(first, @chart_mark) == []

      loaded = render_async(page)
      assert [_badge] = texts(loaded, @badge)
      refute loaded =~ "Superseded series"
    end

    # „Gesamtwert“ stands at S on an „Überblick“ stored up to Sprint 33, at M
    # in the template since (Sprint 34 C5).
    test "the dashboard tile serves the last known YTD figure, then swaps", %{conn: conn} do
      # A booking of the last days, so the YTD summary carries a TTWROR.
      superseded_world!(day(-30))
      overview_until_sprint33!()
      german_day = &Format.date(day(&1), "de")

      # The page's first answer starts no read, so it leaves the figure
      # superseded.
      for {language, conn, label, sentence} <- [
            {"en", conn, "year to date",
             "Last known: 0.0% year to date — one booking through #{day(-30)}, " <>
               "as of #{day(0)}. Recomputing."},
            {"de", german(conn), "seit Jahresbeginn",
             "Letzter Stand: 0,0% seit Jahresbeginn — eine Buchung bis #{german_day.(-30)}, " <>
               "per #{german_day.(0)}. Wird neu berechnet."}
          ] do
        html = conn |> get("/") |> html_response(200)
        assert {language, text(html, "#{@tile_mark} > span")} == {language, label}
        assert {language, text(html, "[data-role='stale-ttwror']")} == {language, sentence}
      end

      assert_served_then_swapped(conn, "/")
    end

    test "„Gesamtwert“ at M serves the last known YTD figure, then swaps", %{conn: conn} do
      superseded_world!(day(-30))
      dashboard = dashboard!("Mittel", stacked([{"total_value", "M"}]))
      page = assert_served_then_swapped(conn, "/dashboards/#{dashboard.id}")
      assert has_element?(page, "#dashboard-wealth [data-slot='figure'] #dashboard-wealth-card")
    end

    defp assert_served_then_swapped(conn, path) do
      {:ok, page, first} = live(conn, path)

      # Singular with one seeded booking (ngettext, issue 636).
      assert text(first, "#dashboard-wealth #{@tile_mark}") =~
               "Last known: 0.0% year to date — one booking through #{day(-30)}, " <>
                 "as of #{day(0)}. Recomputing."

      swapped = render_async(page)
      assert texts(swapped, @tile_mark) == []
      assert [_card] = texts(swapped, "#dashboard-wealth-card")
      page
    end

    test "the dashboard without an earlier figure shows the plain skeleton", %{conn: conn} do
      world!(day(-30))
      {:ok, page, first} = live(conn, "/")
      assert texts(first, @tile_mark) == []

      settle(page)
      assert has_element?(page, "#dashboard-wealth-card")
    end
  end

  # User story (ADR-0039 C4, FR-1 property 3; Sprint 19 PR γ U3; board 05,
  # found while drawing 3, the superseded-series sentence, and #1087's basis
  # line):
  # As an operator reading a series that is being recomputed, and then the
  # fresh one,
  # I want the sentence that says what the shown series holds, and the line
  # under the chart, to give their days and their compute instant as my
  # language writes them,
  # so that a served series is never silent about its freshness, and the
  # sentence no longer mixes "02.01.2024" with "2026-10-04 00:09 UTC".
  #
  # Acceptance criteria:
  # - The fresh series' basis line names its compute instant, which for a
  #   durable value can be older than the page.
  # - In German the superseded series names its last booking "02.01.2024", its
  #   compute instant "DD.MM.YYYY HH:MM UTC" and its as-of day DD.MM.YYYY, and
  #   the fresh series' basis line reads "<from> – <to> · berechnet
  #   DD.MM.YYYY HH:MM UTC".
  test "both series name their days and their compute instant in the page's language",
       %{conn: conn} do
    superseded_world!(~D[2024-01-02])
    {:ok, page, first} = live(conn, "/portfolio?locale=de")

    sentence = text(first, @chart_mark)
    assert sentence =~ "02.01.2024"
    assert sentence =~ ~r/\d{2}\.\d{2}\.\d{4} \d{2}:\d{2} UTC/
    refute sentence =~ ~r/\b\d{4}-\d{2}-\d{2}\b/

    settle(page)

    assert text(page, "[data-role='performance-basis']") =~
             ~r/^\d{2}\.\d{2}\.\d{4} – \d{2}\.\d{2}\.\d{4} · berechnet \d{2}\.\d{2}\.\d{4} \d{2}:\d{2} UTC$/

    {:ok, page, _first} = live(conn, "/portfolio?locale=en")
    settle(page)
    assert text(page, "[data-role='performance-as-of']") =~ ~r/\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC/
    refute has_element?(page, @chart_mark)
  end

  # User story (ADR-0032 §6 and §7, point 5):
  # As a local portfolio maintainer whose series is being recomputed,
  # I want a recomputation that fails to say so where the mark stood,
  # so that a superseded number is never left standing as if it had been
  # confirmed, and no figure waits for an answer that will not come.
  #
  # Acceptance criteria:
  # - Wealth keeps the superseded series under an alert that it is superseded
  #   and which data it holds; the mark "Recomputing" is gone, and so is the
  #   contribution's table, which would answer a figure the badge does not show.
  # - Without an earlier series Wealth says that the computation failed, and
  #   no figure of the performance is busy: each is a dash.
  # - The dashboard drops the last known figure and says that its figures
  #   could not be loaded; „Performance“ says it in its own tile.
  describe "a recomputation that fails" do
    # The failed walk's own report.
    @describetag :capture_log

    test "is an alert on Wealth, with an earlier series and without", %{conn: conn} do
      superseded_world!(~D[2024-01-02])
      refuse_fresh_walks!()
      alert = "[data-role='performance-failed'][role='alert']"

      {:ok, page, first} = live(conn, "/portfolio")
      assert [_mark] = texts(first, @chart_mark)
      settle(page)

      assert text(page, alert) =~
               ~r/^Recomputation failed\. The shown series is superseded: One booking through 2024-01-02, computed .+\. Reload retries\.$/

      refute has_element?(page, @chart_mark)
      assert text(page, @badge) =~ "(1Y)"
      assert has_element?(page, "[data-role='contribution-failed']")
      assert texts(page, "[aria-busy='true']") == []

      Memo.reset()

      {:ok, page, first} = live(conn, "/portfolio")
      assert texts(first, @chart_mark) == []
      settle(page)

      assert text(page, alert) == "Computation failed. Reload retries."
      refute has_element?(page, @badge)
      assert texts(page, "#portfolio-kpis strong.stat-empty") == ["—", "—", "—", "—"]
      assert texts(page, "[data-waits='performance']") == []
    end

    test "takes the last known figure off the dashboard", %{conn: conn} do
      superseded_world!(day(-30))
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
  # A table that takes no further row ends Wealth's walk, and none of its
  # other reads, in an error; the sandbox takes the constraint back.
  defp refuse_fresh_walks! do
    DerivedConfig.enable!(lifetimes: [performance_view_analysis: :durable])
    Repo.query!("ALTER TABLE derived_values ADD CONSTRAINT refused CHECK (false) NOT VALID")
  end
end
