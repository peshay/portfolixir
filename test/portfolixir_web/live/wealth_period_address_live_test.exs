defmodule PortfolixirWeb.WealthPeriodAddressLiveTest do
  # #1432 (Sprint 28 S5; plan amendment D-A1): the performance period on
  # Wealth rides the address, so the privacy and language switches, a view
  # chip, a Wealth tab and a reload keep it, and an arrival validates it
  # against the analysis' range. Its per-browser memory is a hook, read in a
  # real browser by test/browser/period_memory_test.exs; here the server
  # half: what the hook may ask for and what a pick hands it to remember.
  # What a period shows is performance_period_control_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2, view!: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 1]

  alias Portfolixir.Clock

  # Invented names and figures only: one deposit and one buy on 10 January
  # of last year, closes at that day, at last year's end and today, so the
  # analysis walks last year and this one.
  defp world do
    today = Clock.today()
    start = Date.new!(today.year - 1, 1, 10)
    world = base_world(name: "Period World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", start)
    security = create_security!(name: "Period Synthetic ETF")
    buy!(world, security, quantity: "8", price: "100", date: start)

    put_quotes!(security, [
      {start, "100"},
      {Date.new!(today.year - 1, 12, 31), "110"},
      {today, "121"}
    ])

    %{today: today, last_year: today.year - 1}
  end

  # A custom range from last year's end to today, as the address and the
  # form name it.
  defp range(w), do: [from: "#{w.last_year}-12-31", to: Date.to_iso8601(w.today)]

  # The period the control shows: the pressed token's name, or the applied
  # custom period's own words.
  defp shown(view) do
    pressed = "[data-role='period-tokens'] button[aria-pressed='true']"
    assert [button] = view |> document() |> Floki.find(pressed)
    List.first(Floki.attribute(button, "phx-value-period")) || text(button)
  end

  defp query(view, selector),
    do:
      (attribute(view, selector, "href") |> URI.parse()).query
      |> to_string()
      |> URI.decode_query()

  # User story (#1432, D-A1):
  # As the operator who picked a period on Wealth → Performance,
  # I want it kept when I switch the privacy mode or the language, change
  # the view or the tab, or reload,
  # so that the figures I read do not fall back to 1 year under my hand.
  #
  # Acceptance criteria:
  # - Picking a token, a year or a custom range patches the address:
  #   `period=`, `year=`, `from=` and `to=`.
  # - The privacy switch, the language switch, a view chip, the Wealth tabs
  #   (there and back) and the stacked chart's bar link with the period, and
  #   a followed link opens on it.
  test "a picked period rides the address through every switch", %{conn: conn} do
    w = world()
    other = view!("Period view", :all)
    view = open(conn, "/portfolio")
    assert shown(view) == "1y"

    form = "[data-role='period-range']"

    table = [
      {"a token", fn -> element(view, "button[phx-value-period='max']") |> render_click() end,
       [period: "max"], "max"},
      {"a year",
       fn -> element(view, "button[phx-value-year='#{w.last_year}']") |> render_click() end,
       [year: "#{w.last_year}"], "#{w.last_year}"},
      {"a range", fn -> view |> form(form, range(w)) |> render_submit() end, range(w),
       "#{range(w)[:from]} – #{range(w)[:to]}"}
    ]

    for {kind, pick, pairs, shown} <- table do
      pick.()
      address = assert_patch(view)
      asked = Map.new(pairs, fn {key, value} -> {to_string(key), value} end)

      assert {kind, address |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()} ==
               {kind, asked}

      settle(view)
      assert {kind, shown(view)} == {kind, shown}

      for link <- [
            "#privacy-mode",
            "#locale-de",
            "#view-switch-#{other.id}",
            "#area-tabs a[href*='tab=allocation']",
            "[data-role='stack-level'] a[data-level='total']"
          ] do
        kept = view |> query(link) |> Map.take(~w(period year from to))
        assert {kind, link, kept} == {kind, link, asked}
      end
    end

    # The tab and back, followed.
    allocation = open(conn, attribute(view, "#area-tabs a[href*='tab=allocation']", "href"))
    back = open(conn, attribute(allocation, "#area-tabs a.area-tab:first-child", "href"))
    assert shown(back) == "#{range(w)[:from]} – #{range(w)[:to]}"
  end

  # User story (#1432, D-A1; #1122, Sprint 21 γ1, board 01 ④, option 3):
  # As the operator opening a Wealth link, from the Overview's year-to-date
  # total or an old one whose period no longer fits the data,
  # I want the page on the period it names, or at 1 year with one line
  # saying that the period did not fit,
  # so that the figures I land on are the link's, and I never read an empty
  # or invented period as mine.
  #
  # Acceptance criteria:
  # - A token, a year with data and a range within the walked history open
  #   as asked, without the line; an address without a period opens at 1
  #   year, also after one that named one: the server stored nothing.
  # - A range wholly outside the walked history, a year without data, an
  #   unparsable or backwards range and an unknown token open at 1 year with
  #   the line, and the page's links go on without the period.
  # - The line leaves with the next pick.
  test "an arrival opens on its period, else at 1 year with one line", %{conn: conn} do
    w = world()
    year = "#{w.last_year}"

    table = [
      {[period: "ytd"], "ytd", :asked},
      {[year: year], year, :asked},
      {range(w), "#{range(w)[:from]} – #{range(w)[:to]}", :asked},
      {[], "1y", :asked},
      {[from: "2001-01-01", to: "2001-12-31"], "1y", :no_fit},
      {[year: "#{w.last_year - 5}"], "1y", :no_fit},
      {[from: "garbage", to: "#{w.today}"], "1y", :no_fit},
      {[from: "#{w.today}", to: "#{w.last_year}-01-01"], "1y", :no_fit},
      {[period: "bogus"], "1y", :no_fit},
      {[period: "2026-01-01..2026-02-01"], "1y", :no_fit}
    ]

    # Each arrival comes with the cookies and the session of the ones before.
    Enum.reduce(table, conn, fn {pairs, shown, answer}, conn ->
      address = "/portfolio?" <> URI.encode_query(pairs)
      conn = get(conn, address)
      view = open(conn, address)
      line? = has_element?(view, "[data-role='period-fallback']")

      assert {address, shown(view), line?} == {address, shown, answer == :no_fit}

      kept = view |> query("#locale-de") |> Map.take(~w(period year from to))
      asked = Map.new(pairs, fn {key, value} -> {to_string(key), value} end)
      assert {address, kept} == {address, if(answer == :asked, do: asked, else: %{})}

      if answer == :no_fit do
        view |> element("button[phx-value-period='ytd']") |> render_click()
        refute has_element?(view, "[data-role='period-fallback']"), address
      end

      conn
    end)
  end

  # User story (#1432, D-A1, the second half):
  # As the operator returning to Wealth through the sidebar,
  # I want the period I last picked in this browser,
  # so that I do not pick it again on every visit, and nothing of it is
  # kept on the server.
  #
  # Acceptance criteria:
  # - The page carries the memory hook, told whether the address named a
  #   period (then the address wins and nothing is restored).
  # - Each pick hands the hook the period's address pairs to keep.
  # - Asked to restore a remembered period on an address without one, the
  #   page patches to it in place; on an address that names one it does
  #   nothing; a remembered value that is no period changes nothing.
  test "a pick is handed to the browser's memory, which restores it on a bare address", %{
    conn: conn
  } do
    w = world()
    remembered = Map.new(range(w), fn {key, value} -> {to_string(key), value} end)

    view = open(conn, "/portfolio")
    assert has_element?(view, "#period-memory[phx-hook='PeriodMemory'][data-addressed='false']")

    view |> element("button[phx-value-period='max']") |> render_click()
    assert_push_event(view, "period-memory", %{period: %{"period" => "max"}})

    year = "#{w.last_year}"
    view |> element("#period-custom button[phx-value-year='#{year}']") |> render_click()
    assert_push_event(view, "period-memory", %{period: %{"year" => ^year}})

    fresh = open(conn, "/portfolio")

    render_hook(fresh, "restore_period", %{"period" => "forever"})
    refute_patched(fresh)
    assert shown(fresh) == "1y"

    render_hook(fresh, "restore_period", remembered)
    assert_patch(fresh, "/portfolio?" <> URI.encode_query(range(w)))
    settle(fresh)
    assert shown(fresh) == "#{range(w)[:from]} – #{range(w)[:to]}"

    linked = open(conn, "/portfolio?period=ytd")
    assert has_element?(linked, "#period-memory[data-addressed='true']")
    render_hook(linked, "restore_period", %{"period" => "max"})
    refute_patched(linked)
    assert shown(linked) == "ytd"
  end
end
