defmodule PortfolixirWeb.RiskCrashesLiveTest do
  # The Crashes section on the page Risk (ADR-0058 §9), driven as the
  # operator drives it: the window chosen in the select, the list and the
  # universe switched, the crash benchmark chosen inline, a window named,
  # drawn and deleted, „Im Depot ansehen“ followed. Every list it shows is
  # compared with the API's answer for the same window, list and universe.
  # What the section says for given windows stands in
  # risk/crash_section_test.exs. Every name and figure is synthetic.
  # group: :crash_benchmark -- the crash benchmark is one settings row for the
  # instance (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest

  import Portfolixir.CrashFixtures,
    only: [
      bear_market_world!: 0,
      choose_crash_benchmark!: 1,
      falls_world!: 0,
      manual_window!: 3
    ]

  import Portfolixir.WorldFixtures,
    only: [buy!: 3, create_security!: 1, day: 1, put_quotes!: 2, view!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      open: 2,
      settle: 1,
      squish: 1,
      text: 2,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Crashes
  alias Portfolixir.Journal
  alias Portfolixir.Settings
  alias PortfolixirWeb.Format

  defp risk_path(world, pairs \\ []),
    do: "/risk?" <> URI.encode_query([{"view", world.view.id} | pairs])

  # The API's answer for the same window, list and universe.
  defp api(key, list, universe),
    do:
      api_data("/api/v1/crashes/#{URI.encode_www_form(key)}/rankings",
        list: list,
        universe: universe
      )

  # The rows the section shows: rank, security id, the exact return it
  # draws, and the figure it prints.
  defp screen_rows(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#risk-crashes table.crash-table tbody tr")
    |> Enum.map(fn row ->
      [rank] = LazyHTML.attribute(row, "data-rank")
      [id] = LazyHTML.attribute(row, "data-security-id")
      [return] = LazyHTML.attribute(row, "data-return")
      figure = row |> LazyHTML.query("[data-role=crash-figure]") |> LazyHTML.text() |> squish()
      {String.to_integer(rank), String.to_integer(id), Decimal.new(return), figure}
    end)
  end

  # The screen's list equals the API's, figure for figure, in its order.
  defp assert_same_as_api(view, key, list, universe) do
    data = api(key, list, universe)
    rows = screen_rows(view)

    assert length(rows) == length(data["entries"]),
           "the screen shows #{length(rows)} rows, the API #{length(data["entries"])}"

    for {{rank, id, return, figure}, entry} <- Enum.zip(rows, data["entries"]) do
      assert rank == entry["rank"]
      assert id == entry["security"]["id"]
      assert Decimal.equal?(return, Decimal.new(entry["return"]))
      assert figure == Format.signed_percentage(Decimal.new(entry["return"]))
    end

    data
  end

  # User story (ADR-0058 §9; board 01 ①, plan D-5 P1 to P4):
  # As the operator,
  # I want a Crashes section on the page Risk that opens on the newest
  # crash window, my view's holdings and the losers,
  # so that I see at once what the latest fall did to what I hold.
  #
  # Acceptance criteria:
  # - The section sits after „Risiko-Kennzahlen“ (P1).
  # - One bar of labelled controls, the window's select its first control
  #   (P2), then the list and the universe.
  # - It opens on the newest window (P4), „Im Depot“ (P3) and Verlierer,
  #   and the list it shows is the API's for view:<id>, figure for figure.
  # - Beside each figure the difference to the crash benchmark in points.
  test "opens after the portfolio metrics on the newest window, the view's holdings and the losers",
       %{conn: conn} do
    world = bear_market_world!()
    {:ok, view, html} = live(conn, risk_path(world))

    {metrics_at, _} = :binary.match(html, ~s(id="risk-metrics"))
    {crashes_at, _} = :binary.match(html, ~s(id="risk-crashes"))
    assert metrics_at < crashes_at

    controls =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(
        "#risk-crashes [data-role=crash-bar] select, #risk-crashes [data-role=crash-bar] [role=group]"
      )

    assert [first | _] = Enum.to_list(controls)
    assert LazyHTML.attribute(first, "id") == ["crash-window"]

    assert has_element?(view, "#crash-window option[selected][value='#{world.ongoing}']")
    assert has_element?(view, "[data-role=crash-list] a.is-active[data-list=losers]")
    assert has_element?(view, "[data-role=crash-universe] a.is-active[data-universe=depot]")

    data = assert_same_as_api(view, world.ongoing, "losers", "view:#{world.view.id}")
    assert [%{"security" => %{"name" => "Synthetic Faller"}}, _riser] = data["entries"]

    faller = hd(data["entries"])

    assert has_element?(
             view,
             "tr[data-security-id='#{world.faller.id}'] .crash-pp",
             Format.in_points(
               Format.plain_signed_decimal(Decimal.new(faller["vs_benchmark_pp"]), 1)
             )
           )
  end

  # User story (ADR-0058 §5, §9; board 01 ①, ②, ④; plan D-5 P4, P5):
  # As the operator,
  # I want to pick a window in the select and switch the list and the
  # universe, the choice kept in the address,
  # so that a reload or a link shows the same list.
  #
  # Acceptance criteria:
  # - Choosing a window patches the address (crash=<key>) and shows its
  #   list; Gewinner and „Ganzer Katalog“ patch too; each list equals the
  #   API's for the same window, list and universe.
  # - In the catalogue a held security carries „im Depot“, the API's held.
  # - The address alone opens the same choice.
  test "the window, the list and the universe are chosen as the operator does, each list the API's",
       %{conn: conn} do
    world = bear_market_world!()
    {:ok, view, _html} = live(conn, risk_path(world))

    view |> element("#crash-window-form") |> render_change(%{"crash" => world.bear})

    assert_patch(
      view,
      risk_path(world, crash: world.bear, crash_list: "losers", crash_universe: "depot")
    )

    assert_same_as_api(view, world.bear, "losers", "view:#{world.view.id}")

    view |> element("[data-role=crash-list] a[data-list=winners]") |> render_click()

    assert_patch(
      view,
      risk_path(world, crash: world.bear, crash_list: "winners", crash_universe: "depot")
    )

    assert_same_as_api(view, world.bear, "winners", "view:#{world.view.id}")

    view |> element("[data-role=crash-universe] a[data-universe=catalogue]") |> render_click()

    assert_patch(
      view,
      risk_path(world, crash: world.bear, crash_list: "winners", crash_universe: "catalogue")
    )

    data = assert_same_as_api(view, world.bear, "winners", "catalogue")

    for entry <- data["entries"] do
      held? =
        has_element?(
          view,
          "tr[data-security-id='#{entry["security"]["id"]}'] [data-role=crash-held]"
        )

      assert held? == entry["held"],
             "#{entry["security"]["name"]}: im Depot #{held?}, API #{entry["held"]}"
    end

    assert Enum.any?(data["entries"], & &1["held"])
    refute Enum.all?(data["entries"], & &1["held"])

    # The address alone opens the same choice.
    {:ok, again, _html} =
      live(
        conn,
        risk_path(world, crash: world.bear, crash_list: "winners", crash_universe: "catalogue")
      )

    assert has_element?(again, "#crash-window option[selected][value='#{world.bear}']")
    assert_same_as_api(again, world.bear, "winners", "catalogue")
  end

  # User story (ADR-0058 §2.5, §9, F4; #1366):
  # As the operator,
  # I want an ongoing window marked as such, and a window from before my
  # view's first booking to keep its list,
  # so that I take no moving low for a final one and can still read what fell.
  #
  # Acceptance criteria:
  # - The ongoing window: „läuft“ in its option, „vorläufig“ beside its low,
  #   the hint that the low and the lists move; a finished one has neither.
  # - The 2020 window ends before the view's first booking: its list answers.
  test "an ongoing window is marked, one before the view's first booking keeps its list",
       %{conn: conn} do
    world = bear_market_world!()
    {:ok, view, _html} = live(conn, risk_path(world))

    assert view |> element("#crash-window option[value='#{world.ongoing}']") |> render() =~
             "ongoing"

    assert view |> element("[data-role=crash-window]") |> render() =~ "provisional"
    assert has_element?(view, "[data-role=crash-ongoing-hint]")

    view |> element("#crash-window-form") |> render_change(%{"crash" => world.bear})
    refute view |> element("[data-role=crash-window]") |> render() =~ "provisional"
    refute has_element?(view, "[data-role=crash-ongoing-hint]")

    view |> element("#crash-window-form") |> render_change(%{"crash" => world.spring})
    assert_same_as_api(view, world.spring, "losers", "view:#{world.view.id}")
  end

  @comparison "#risk-crashes [data-role='dips-section'] "

  # The comparison's rows as the tab draws them and as the API answers them:
  # the name, and the figure of every fall that has one.
  defp compared(view) do
    for row <- view |> document() |> Floki.find(@comparison <> "[data-role='dips-row']") do
      figures = texts(row, "[data-role='dips-cell']:not(.is-missing)")
      {text(row, "th [data-name-slot]"), Enum.map(figures, &(&1 |> String.split() |> hd()))}
    end
  end

  defp compared(figure, query) do
    defaults = [universe: "held", min_depth: "dip", windows: 20, limit: 50]
    read = api_data("/api/v1/crashes/comparison", Keyword.merge(defaults, query))

    for row <- read["rows"] do
      {row["security"]["name"],
       for(
         cell <- row["cells"],
         value = cell[figure],
         do: Format.signed_percent(Decimal.new(value))
       )}
    end
  end

  defp press(view, selector) do
    view |> element(@comparison <> selector) |> render_click()
    settle(view)
  end

  # User story (Sprint 44 W2; ADR-0058's amendment of 2027-01-01, J3 to J5):
  # As the operator who reads one fall after the other on the Risk tab,
  # I want the table that lays them side by side above the lists of one window,
  # so that I see what fell along with the market before I open a single fall.
  #
  # Acceptance criteria:
  # - It stands above the bar that picks a window and holds every fall and
  #   every security, each figure GET /api/v1/crashes/comparison's.
  # - Its switches and its heads do what the widget's do, and leave the window,
  #   the list and the address alone. What none of them offers does nothing.
  # - With a view chosen „Im Depot“ is the view's holdings.
  # - It loads after the page, and is not there without a crash benchmark.
  test "the comparison stands above the lists of one window, its figures the API's", %{conn: conn} do
    %{keys: keys} = world = falls_world!()
    html = conn |> get("/risk") |> html_response(200)
    assert attribute(html, @comparison, "aria-labelledby") == "risk-dips-title"
    assert has_role?(html, "dips-skeleton")
    refute has_role?(html, "dips-table")

    {at, _} = :binary.match(html, ~s(data-role="dips-section"))
    {bar_at, _} = :binary.match(html, ~s(data-role="crash-bar"))
    assert at < bar_at

    view = open(conn, "/risk")
    assert [{_name, [_ | _]} | _] = compared(view)
    assert compared(view) == compared("return", order: "fell_less")
    assert view |> document() |> Floki.find(@comparison <> "th[data-key]") |> length() == 7

    press(view, "[data-role='dips-mode'] [phx-value-to='recovery']")
    assert compared(view) == compared("rise", order: "back_first")

    press(view, "[data-role='dips-depth'] [phx-value-to='crash']")
    assert compared(view) == compared("rise", order: "back_first", min_depth: "crash")

    press(view, "[data-role='dips-universe'] [phx-value-to='catalogue']")
    catalogue = [min_depth: "crash", universe: "catalogue"]
    assert compared(view) == compared("rise", [order: "back_first"] ++ catalogue)
    assert has_element?(view, "[data-role=crash-universe] a.is-active[data-universe=depot]")

    press(view, "[phx-value-by='#{keys.fourth}']")
    assert compared(view) == compared("rise", [order: "rise:" <> keys.fourth] ++ catalogue)
    assert view |> document() |> text(@comparison <> "[data-role='dips-status']") =~ "Spring"
    press(view, "[phx-value-by='#{keys.fourth}']")
    assert compared(view) == compared("rise", [order: "days_back:" <> keys.fourth] ++ catalogue)

    before = render(view)

    for {event, params} <- [
          {"dips_pick", %{"field" => "mode", "to" => "elsewhere"}},
          {"dips_pick", %{"field" => "elsewhere", "to" => "fall"}},
          {"dips_sort", %{"by" => "d:0:2001-01-01"}}
        ],
        do: view |> with_target("#risk-crashes") |> render_click(event, params)

    assert render(view) == before

    synthetic = view!("Synthetic Empty View", [])
    empty = open(conn, "/risk?view=#{synthetic.id}")
    assert has_element?(empty, @comparison <> "[data-role='dips-empty']")

    choose_crash_benchmark!(nil)
    refute conn |> open("/risk") |> has_element?(@comparison)
    assert world.index.id
  end

  # Acceptance criteria:
  # - With more than ten securities the tab draws the first ten of the order, so
  #   the lists of one window stay near, and a button shows all of them and the
  #   ten again. It says how many there are; with ten or fewer there is none.
  test "the comparison shows ten securities, and all of them on request", %{conn: conn} do
    falls_world!()
    view = open(conn, "/risk")
    refute has_element?(view, @comparison <> "[data-role='dips-all']")

    for n <- 1..9, do: create_security!(name: "Synthetic Extra #{n}", ticker: "SX#{n}")
    press(view, "[data-role='dips-universe'] [phx-value-to='catalogue']")
    all = compared("return", order: "fell_less", universe: "catalogue")
    assert length(all) == 13

    button = "[data-role='dips-all']"
    assert compared(view) == Enum.take(all, 10)
    assert has_element?(view, @comparison <> button <> "[aria-expanded=false]", "all 13")

    press(view, button)
    assert compared(view) == all
    assert has_element?(view, @comparison <> button <> "[aria-expanded=true]", "fewer")

    press(view, button)
    assert compared(view) == Enum.take(all, 10)
  end

  defp has_role?(html, role), do: html =~ ~s(data-role="#{role}")

  # User story (Sprint 44 W2; ADR-0058's amendment of 2027-01-01, J1, J2):
  # As the operator who saw a dip in the table,
  # I want to open it as I open a crash, and to give it a name,
  # so that its losers and rebounders are one choice away.
  #
  # Acceptance criteria:
  # - The select holds the crashes and the manual windows as before, and the
  #   dips under them in a group of their own.
  # - The section still opens on the newest crash, though a younger dip runs.
  # - A dip chosen shows its lists, the API's, and its line names it a dip.
  # - Behind the disclosure a dip is named as a crash is, and the comparison
  #   has the name at once.
  test "the select offers the dips in a group of their own, and a dip is opened and named",
       %{conn: conn} do
    %{keys: keys} = falls_world!()
    hand = manual_window!("Synthetic Hand Window", day(-600), day(-590))
    view = open(conn, "/risk")

    values = &(view |> document() |> Floki.find(&1) |> Floki.attribute("value"))
    assert values.("#crash-window > option") == [keys.sixth, hand, keys.fourth, keys.second]

    assert values.("#crash-window > optgroup[label^='Dips'] > option") ==
             [keys.last, keys.fifth, keys.third, keys.first]

    assert has_element?(view, "#crash-window option[selected][value='#{keys.sixth}']")
    refute view |> document() |> text("[data-role=crash-window]") =~ "Dip"

    view |> element("#crash-window-form") |> render_change(%{"crash" => keys.fifth})
    assert has_element?(view, "#crash-window optgroup option[selected][value='#{keys.fifth}']")
    assert view |> document() |> text("[data-role=crash-window]") =~ "Dip"
    assert [_ | _] = assert_same_as_api(view, keys.fifth, "losers", "held")["entries"]

    assert view |> document() |> text("#crash-windows summary") ==
             "Crash windows · 3 detected · 4 dips · 1 manual"

    row = "#crash-windows-table tr[data-key='#{keys.fifth}'] "
    assert has_element?(view, row, "Dip")
    view |> element(row <> "[data-role=crash-name-open]") |> render_click()

    view
    |> element("#crash-window-edit-form")
    |> render_submit(%{"window" => %{"name" => "Synthetic Sell-off"}})

    settle(view)

    assert view |> document() |> text(@comparison <> "th[data-key='#{keys.fifth}']") =~
             "Synthetic Sell-off"
  end

  # User story (ADR-0058 §1, F2; board 01 ⑦, board 02 ④ Q2):
  # As the operator,
  # I want the section to say when no crash benchmark is chosen, keep my
  # manual windows working without a reference, and let me choose the
  # benchmark right there,
  # so that I never need another page to start detecting crashes.
  #
  # Acceptance criteria:
  # - Unset and no manual window: one note with „Crash-Benchmark wählen“
  #   and the empty state.
  # - Unset with a manual window: its lists are the API's, no Pp. column,
  #   the basis says there is no comparison.
  # - „Crash-Benchmark wählen“ opens the disclosure with the picker's
  #   groups „Benchmarks“ and „Im Bestand“; saving stores the setting,
  #   journaled under the operator, and the detected windows appear.
  test "no crash benchmark: the note, manual windows without a reference, and the inline choice",
       %{conn: conn} do
    world = bear_market_world!()
    choose_crash_benchmark!(nil)

    {:ok, empty, _html} = live(conn, risk_path(world))
    assert has_element?(empty, "[data-role=crash-no-benchmark]")
    assert has_element?(empty, "#risk-crashes [data-role=crash-empty]")
    refute has_element?(empty, "#risk-crashes table.crash-table")

    key = manual_window!("Synthetic Hand Window", ~D[2022-01-03], ~D[2022-10-12])
    {:ok, view, _html} = live(conn, risk_path(world))
    assert has_element?(view, "[data-role=crash-no-benchmark]")
    assert has_element?(view, "#crash-window option[selected][value='#{key}']", "manual")

    data = assert_same_as_api(view, key, "losers", "view:#{world.view.id}")
    assert data["reference"] == nil
    refute has_element?(view, "#risk-crashes .crash-pp")
    assert view |> element("[data-role=crash-basis]") |> render() =~ "no crash benchmark chosen"

    # A flagged security, so the picker shows both groups.
    {:ok, _flagged} =
      Catalog.update_security(Actor.owner_ui(), world.index, %{is_benchmark: true})

    {:ok, view, _html} = live(conn, risk_path(world))

    view |> element("[data-role=crash-choose-benchmark]") |> render_click()
    assert has_element?(view, "details#crash-windows[open] form#crash-benchmark-form")
    assert has_element?(view, "#crash-benchmark-form optgroup[label='Benchmarks']")
    assert has_element?(view, "#crash-benchmark-form optgroup[label='In holdings']")

    # The closing act (board 02 ④ A): with none chosen, the select opens on
    # a disabled „— choose —“, never on the first security, and saving it
    # unchanged is refused in the form, writing nothing.
    assert has_element?(view, "#crash-benchmark option[value=''][disabled][selected]", "choose")
    refute has_element?(view, "#crash-benchmark optgroup option[selected]")

    html =
      view
      |> element("#crash-benchmark-form")
      |> render_submit(%{"crash_benchmark" => ""})

    assert html =~ "Choose a security"
    assert Settings.crash_benchmark_security_id() == nil
    assert has_element?(view, "#crash-benchmark-form .crash-form__errors")

    view
    |> element("#crash-benchmark-form")
    |> render_submit(%{"crash_benchmark" => Integer.to_string(world.index.id)})

    assert Settings.crash_benchmark_security_id() == world.index.id

    assert [%{resource_type: "setting", actor_type: :owner_ui, operation: :upsert} | _] =
             Journal.list_entries(resource_type: "setting")

    refute has_element?(view, "[data-role=crash-no-benchmark]")
    assert has_element?(view, "#crash-window option[value='#{world.ongoing}']")
    assert has_element?(view, "[data-role=crash-rule]", "Synthetic Crash Index")
  end

  # User story (ADR-0058 §3, §4, F1; board 01 ⑥):
  # As the operator,
  # I want to name a detected window, draw a manual window that overlaps
  # it, delete what I drew, and turn a name that lost its window into a
  # manual window by giving its low,
  # so that every window I talk about has a name and an honest kind.
  #
  # Acceptance criteria:
  # - „Benennen“ names the window: the select and the window line read the
  #   name, the write journaled as a crash window name.
  # - „Fenster anlegen“ draws a manual window overlapping the 2022 one; a
  #   low before the high is refused in the form and writes nothing; the
  #   window reads „manuell“ and its lists are the API's.
  # - „Löschen“ (with a confirmation) deletes it.
  # - A name given for another benchmark is listed without a window, its
  #   benchmark named; „Als manuelles Fenster anlegen …“ asks for the low,
  #   and saving makes a manual window and drops the name.
  test "name a window, draw and delete an overlapping manual one, make a lost name manual",
       %{conn: conn} do
    world = bear_market_world!()
    {:ok, view, _html} = live(conn, risk_path(world, crash: world.bear))

    view
    |> element(
      "#crash-windows-table button[data-role=crash-name-open][phx-value-key='#{world.bear}']"
    )
    |> render_click()

    view
    |> element("#crash-window-edit-form")
    |> render_submit(%{"window" => %{"name" => "Synthetic Bear 2022"}})

    assert has_element?(
             view,
             "#crash-window option[value='#{world.bear}']",
             "Synthetic Bear 2022"
           )

    assert has_element?(view, "[data-role=crash-window]", "Synthetic Bear 2022")

    assert [%{resource_type: "crash_window_name"}] =
             Journal.list_entries(resource_type: "crash_window_name")

    view |> element("button[data-role=crash-add-window]") |> render_click()

    refused =
      view
      |> element("#crash-window-edit-form")
      |> render_submit(%{
        "window" => %{
          "name" => "Synthetic War",
          "start" => "2022-03-01",
          "trough" => "2022-02-01"
        }
      })

    assert refused =~ "must be after start"
    assert Crashes.list_windows().manual == []

    view
    |> element("#crash-window-edit-form")
    |> render_submit(%{
      "window" => %{"name" => "Synthetic War", "start" => "2022-02-16", "trough" => "2022-03-07"}
    })

    assert [%{key: manual_key}] = Crashes.list_windows().manual

    assert_patch(
      view,
      risk_path(world, crash: manual_key, crash_list: "losers", crash_universe: "depot")
    )

    assert has_element?(view, "#crash-window option[selected][value='#{manual_key}']", "manual")
    assert has_element?(view, "[data-role=crash-window] .badge", "manual")
    assert has_element?(view, "#crash-windows-table tr[data-key='#{manual_key}']", "manual")
    assert_same_as_api(view, manual_key, "losers", "view:#{world.view.id}")

    delete =
      element(
        view,
        "#crash-windows-table button[data-role=crash-manual-delete][phx-value-key='#{manual_key}']"
      )

    assert render(delete) =~ "data-confirm"
    render_click(delete)
    assert Crashes.list_windows().manual == []
    refute has_element?(view, "#crash-window option[value='#{manual_key}']")

    old_key = lost_name!(world)
    {:ok, view, _html} = live(conn, risk_path(world))
    row = element(view, "#crash-unmatched tr[data-key='#{old_key}']")
    assert render(row) =~ "Synthetic Correction"
    assert render(row) =~ "Synthetic Old Index"
    # Its reason is its group's (#1366, board 02 ⑦).
    assert has_element?(
             view,
             "[data-role=crash-unmatched-hidden] tr[data-key='#{old_key}']"
           )

    view
    |> element("button[data-role=crash-from-name-open][phx-value-key='#{old_key}']")
    |> render_click()

    assert has_element?(view, "#crash-from-name-form input[name='window[trough]'][required]")

    view
    |> element("#crash-from-name-form")
    |> render_submit(%{"window" => %{"name" => "Synthetic Correction", "trough" => "2023-10-27"}})

    assert [%{name: "Synthetic Correction", start: ~D[2023-07-31], trough: ~D[2023-10-27]}] =
             Crashes.list_windows().manual

    assert Crashes.list_windows().unmatched_names == []
    refute has_element?(view, "#crash-unmatched")
  end

  # User story (Sprint 46 C2; ADR-0062's amendment of 2026-12-17, point 3: a
  # form opened by its address, from a closed list; its third amendment of
  # 2027-01-01, point 6):
  # As the operator who reads a fall without a name on a dashboard,
  # I want „Namen geben“ there to lead to the field that names this very fall,
  # so that I type the name at once and do not look for its row.
  #
  # Acceptance criteria:
  # - `/risk?form=name&crash=<key>` opens the form of the detected window `key`
  #   and chooses that window; opening writes nothing.
  # - Saving names it and leaves the address by a patch that replaces it;
  #   giving up leaves it too and writes nothing. A name refused keeps both.
  # - Another form, a window drawn by hand, a key no window has and a form
  #   without a key open the page as it is; so does a switch of the section,
  #   which drops the form from the address.
  test "the address opens the form that names one fall", %{conn: conn} do
    %{keys: keys} = falls_world!()
    by_hand = manual_window!("Synthetic drawn fall", -600, -520)
    address = &("/risk?" <> URI.encode_query(&1))
    form = "#crash-window-edit-form"
    left = address.(crash: keys.fifth, crash_list: "losers", crash_universe: "depot")
    names = fn -> length(Journal.list_entries(resource_type: "crash_window_name")) end
    before = names.()

    view = conn |> german() |> open(address.(form: "name", crash: keys.fifth))
    assert text(view, form <> " label") =~ Format.date(day(-700))
    assert has_element?(view, "#crash-windows[open]")
    assert has_element?(view, "#crash-window option[selected][value='#{keys.fifth}']")
    assert names.() == before

    view |> element(form) |> render_submit(%{"window" => %{"name" => ""}})
    refute_patched(view, left)
    assert has_element?(view, form)
    assert names.() == before

    view |> element(form) |> render_submit(%{"window" => %{"name" => "Synthetic Summer"}})
    assert patch_kind(view, left) == :replace
    refute has_element?(view, form)

    assert Enum.find(Crashes.list_windows(min_depth: :dip).detected, &(&1.key == keys.fifth)).name ==
             "Synthetic Summer"

    view = conn |> german() |> open(address.(form: "name", crash: keys.third))
    view |> element(form <> " button[phx-click='crash_cancel']") |> render_click()
    left = address.(crash: keys.third, crash_list: "losers", crash_universe: "depot")
    assert patch_kind(view, left) == :replace
    refute has_element?(view, form)
    assert names.() == before + 1

    for pairs <- [
          [form: "manual", crash: keys.third],
          [form: "name", crash: by_hand],
          [form: "name", crash: "d:0:2020-01-01"],
          [form: "name"]
        ] do
      view = conn |> german() |> open(address.(pairs))
      assert {pairs, has_element?(view, form)} == {pairs, false}
      view |> element("[data-role=crash-list] a[data-list='winners']") |> render_click()
      refute assert_patch(view) =~ "form="
    end

    # A form opened by its button is a step of the page, not of the address.
    view = conn |> german() |> open(address.(crash: keys.third))

    view
    |> element(
      "#crash-windows-table button[data-role=crash-name-open][phx-value-key='#{keys.third}']"
    )
    |> render_click()

    view |> element(form) |> render_submit(%{"window" => %{"name" => "Synthetic Winter"}})
    refute_patched(view, left)
  end

  # What kind of step the page's last patch to `to` is in the history.
  defp patch_kind(view, to) do
    %{proxy: {ref, topic, _}} = view
    assert_receive {^ref, {:patch, ^topic, %{to: ^to, kind: kind}}}
    kind
  end

  # User story (#1729):
  # As the operator with several crash windows, in the language I read,
  # I want the form that „Benennen“ or „Bearbeiten“ opens to say which window
  # it is for,
  # so that I do not name the wrong one.
  #
  # Acceptance criteria:
  # - Naming, the field asks for the name of the decline from its high's day;
  #   editing, a line over the fields names the window by both its days.
  # - A new window has no days yet, so the form names none.
  # - Each form names the button that opened it, which gets the focus back:
  #   in the table and in the phone row.
  test "a window's form says which window it is for", %{conn: conn} do
    world = bear_market_world!()
    hand = manual_window!("Synthetic War", ~D[2022-02-24], ~D[2022-03-09])

    for {conn, naming, editing} <- [
          {conn, "Name for the decline from 2022-01-03", "Window from 2022-02-24 to 2022-03-09"},
          {german(conn), "Name für den Rückgang ab 03.01.2022",
           "Fenster vom 24.02.2022 bis 09.03.2022"}
        ] do
      page = open(conn, risk_path(world))

      for {open, label, title, buttons} <- [
            {"[data-role=crash-name-open][phx-value-key='#{world.bear}']", naming, [], 2},
            {"[data-role=crash-manual-edit][phx-value-key='#{hand}']", "Name", [editing], 2},
            {"[data-role=crash-add-window]", "Name", [], 1}
          ] do
        page |> element("#crash-windows " <> scoped(open)) |> render_click()
        drawn = document(page)

        assert {open, drawn |> texts("#crash-window-edit-form label") |> hd()} == {open, label}
        assert {open, texts(drawn, "#crash-window-edit-title")} == {open, title}

        back = attribute(drawn, "#crash-window-edit-form", "data-focus-return")
        assert {open, drawn |> Floki.find(back) |> length()} == {open, buttons}
        assert Floki.find(drawn, back) == Floki.find(drawn, open)
      end
    end
  end

  # A row's button as the table shows it; a button of no row as it is.
  defp scoped("[data-role=crash-add-window]" = button), do: button
  defp scoped(button), do: "table " <> button

  # User story (ADR-0058 §3):
  # As the operator with a name whose window is gone,
  # I want to delete the name where it is listed,
  # so that a name I no longer need does not stay beside the windows.
  #
  # Acceptance criteria:
  # - „Löschen“ asks first and names the name; it leaves no name without a
  #   window, the list of them goes, and the operator's delete is journaled.
  test "a name without a window is deleted from its list", %{conn: conn} do
    world = bear_market_world!()
    key = lost_name!(world)
    {:ok, view, _html} = live(conn, risk_path(world))

    delete =
      element(view, "#crash-unmatched button[data-role=crash-unname][phx-value-key='#{key}']")

    assert render(delete) =~ ~s(data-confirm="Delete the name „Synthetic Correction“?")
    render_click(delete)

    assert Crashes.list_windows().unmatched_names == []
    refute has_element?(view, "#crash-unmatched")

    entries = Journal.list_entries(resource_type: "crash_window_name")

    assert [%{actor_type: :owner_ui, before: %{"name" => "Synthetic Correction"}}] =
             Enum.filter(entries, &(&1.operation == :delete))
  end

  # The key of a name given while another security was the crash benchmark.
  defp lost_name!(world) do
    other = create_security!(name: "Synthetic Old Index", ticker: "SOI")
    put_quotes!(other, [{~D[2023-07-31], "100"}, {~D[2023-10-27], "85"}])
    choose_crash_benchmark!(other)
    key = "d:#{other.id}:2023-07-31"
    {:ok, _} = Crashes.name_window(Actor.owner_ui(), key, %{"name" => "Synthetic Correction"})
    choose_crash_benchmark!(world.index)
    key
  end

  # User story (board 01 P3; ADR-0058 §5; the closing act, #1421):
  # As the operator who has chosen no view (Everything),
  # I want „Im Depot“ to list what I hold today in any depot,
  # so that the section opens on my holdings as it does with a view, and
  # the list is one the API reproduces.
  #
  # Acceptance criteria:
  # - With no view: „Im Depot“ is active and lists the API's universe
  #   `held`, without the security of the catalogue that has a figure in the
  #   same window and was never held; the catalogue is one click away; no
  #   line says a view is needed.
  test "with no view chosen „Im Depot“ lists today's holdings in any depot", %{conn: conn} do
    world = bear_market_world!()
    {:ok, view, _html} = live(conn, "/risk?view=total&crash=#{world.bear}")

    assert has_element?(view, "[data-role=crash-universe] .is-active[data-universe=depot]")
    assert has_element?(view, "[data-role=crash-universe] a[data-universe=catalogue]")
    refute has_element?(view, "[data-role=crash-depot-needs-view]")

    names = fn data -> Enum.map(data["entries"], & &1["security"]["name"]) end
    held = assert_same_as_api(view, world.bear, "losers", "held")
    assert names.(held) == ["Synthetic Faller", "Synthetic Riser"]

    view |> element("[data-role=crash-universe] a[data-universe=catalogue]") |> render_click()
    all = assert_same_as_api(view, world.bear, "losers", "catalogue")
    assert names.(all) == ["Synthetic Faller", "Synthetic Outsider", "Synthetic Riser"]
  end

  # User story (ADR-0058 §5: no answer is never a zero; board 01 ①):
  # As the operator,
  # I want the securities without an answer counted under the list, per
  # reason, and named on request,
  # so that a short list never hides who could not be measured.
  #
  # Acceptance criteria:
  # - The line counts the shown, the answered and the unanswered with
  #   their reasons as the API answers them.
  # - „anzeigen“ names each unanswered security with its reason.
  test "the unanswered are counted per reason and named on request", %{conn: conn} do
    world = bear_market_world!()

    {:ok, view, _html} =
      live(conn, risk_path(world, crash: world.ongoing, crash_universe: "catalogue"))

    data = api(world.ongoing, "losers", "catalogue")
    missing = data["unanswered"] |> Map.values() |> Enum.sum()
    assert missing > 0

    line = view |> element("[data-role=crash-unanswered]") |> render() |> squish()
    total = data["answered"] + missing
    assert line =~ "#{length(data["entries"])} of #{total} securities with an answer shown"
    assert line =~ "#{missing} without an answer"
    assert line =~ "#{data["unanswered"]["no_close_at_start"]} without a close at the window"

    view |> element("[data-role=crash-unanswered] button") |> render_click()
    assert has_element?(view, "[data-role=crash-unanswered-list] li", "Synthetic Outsider")
  end

  # The closing act (#1416, #1421; UAT-13's rule): two securities of one
  # name read the same in the crash list and in the crash benchmark's
  # select. A list row carries the identifier that tells its twin apart
  # (SecurityNames.put_twin_ids/2), the select's option the picker's tag.
  test "same-named securities are told apart in the list and in the benchmark select",
       %{conn: conn} do
    world = bear_market_world!()

    for {isin, low} <- [{"DE000TWIN011", "25"}, {"LU000TWIN022", "30"}] do
      twin = create_security!(name: "Synthetic Twin", ticker: nil, isin: isin)
      put_quotes!(twin, [{~D[2020-02-19], "50"}, {~D[2020-03-23], low}, {~D[2021-05-04], "40"}])
      buy!(world, twin, quantity: "1", price: "40", date: ~D[2021-05-04])
    end

    {:ok, view, _html} =
      live(conn, risk_path(world, crash: world.spring, crash_universe: "catalogue"))

    names =
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#risk-crashes table.crash-table tbody td.crash-name")
      |> Enum.map(&(&1 |> LazyHTML.text() |> squish()))
      |> Enum.filter(&String.starts_with?(&1, "Synthetic Twin"))

    assert [first, second] = names
    assert first =~ "Synthetic Twin ISIN DE000TWIN011"
    assert second =~ "Synthetic Twin ISIN LU000TWIN022"

    view |> element("button[data-role=crash-change-benchmark]") |> render_click()

    options =
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#crash-benchmark option")
      |> Enum.map(&(&1 |> LazyHTML.text() |> squish()))
      |> Enum.filter(&String.starts_with?(&1, "Synthetic Twin"))

    assert options == ["Synthetic Twin · DE000TWIN011", "Synthetic Twin · LU000TWIN022"]
  end

  # The closing act (#1421): a write refused because the window is gone (an
  # agent deleted it, or switched the crash benchmark away under an open
  # name form) says "the section was read again". It now is: the deleted
  # window leaves the select and the windows table, and the old benchmark's
  # window is no longer offered.
  test "a refused write reads the section again, as its message says", %{conn: conn} do
    world = bear_market_world!()

    key = manual_window!("Synthetic War", ~D[2022-02-24], ~D[2022-03-09])
    {:ok, view, _html} = live(conn, risk_path(world, crash: key))

    view
    |> element("#crash-windows-table button[data-role=crash-manual-edit][phx-value-key='#{key}']")
    |> render_click()

    {:ok, _deleted} = Crashes.delete_window(Actor.api_token_rw("mcp"), key)

    html =
      view
      |> element("#crash-window-edit-form")
      |> render_submit(%{"window" => %{"name" => "Synthetic War, renamed"}})

    assert html =~ "the section was read again"
    refute has_element?(view, "#crash-window option[value='#{key}']")
    refute has_element?(view, "#crash-windows-table tr[data-key='#{key}']")

    view
    |> element(
      "#crash-windows-table button[data-role=crash-name-open][phx-value-key='#{world.bear}']"
    )
    |> render_click()

    other = create_security!(name: "Synthetic Other Index", ticker: "SOI")
    put_quotes!(other, [{~D[2024-01-03], "100"}, {~D[2024-10-12], "80"}])
    {:ok, _other} = Settings.set_crash_benchmark(Actor.api_token_rw("mcp"), other.id)

    html =
      view
      |> element("#crash-window-edit-form")
      |> render_submit(%{"window" => %{"name" => "Synthetic Bear"}})

    assert html =~ "the section was read again"
    refute has_element?(view, "#crash-window option[value='#{world.bear}']")
  end

  # User story (#1366; board 02 ⑥; Sprint 29 C6 on #1458):
  # As the operator on an instance without a portfolio yet,
  # I want Risk to still show the crash lists over the whole catalogue,
  # so that the catalogue's crashes, which need no portfolio, are not out
  # of reach.
  #
  # Acceptance criteria:
  # - Without a portfolio, Risk shows its empty line and under it the
  #   Crashes section over the whole catalogue: its list is the API's
  #   `catalogue` for the newest window.
  # - The bar has no „Wertpapiere“ group, the window line no „Im Depot
  #   ansehen“, and no name carries „im Depot“; the windows and their form
  #   are there as with a portfolio.
  test "Risk without a portfolio reaches the catalogue's crash lists", %{conn: conn} do
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")
    put_quotes!(index, [{~D[2022-01-03], "120"}, {~D[2022-10-12], "90"}, {~D[2023-06-01], "125"}])
    faller = create_security!(name: "Synthetic Faller", ticker: "SFL")
    put_quotes!(faller, [{~D[2022-01-03], "50"}, {~D[2022-10-12], "30"}])
    riser = create_security!(name: "Synthetic Riser", ticker: "SRS")
    put_quotes!(riser, [{~D[2022-01-03], "20"}, {~D[2022-10-12], "22"}])
    choose_crash_benchmark!(index)
    key = "d:#{index.id}:2022-01-03"

    {:ok, view, _html} = live(conn, "/risk")

    assert has_element?(view, "[data-role=risk-empty]")

    assert has_element?(view, "#risk-crashes"),
           "Risk without a portfolio shows no Crashes section"

    assert_same_as_api(view, key, "losers", "catalogue")

    settle(view)
    assert compared(view) == compared("return", universe: "catalogue", order: "fell_less")
    refute has_element?(view, @comparison <> "[data-role='dips-universe']")

    refute has_element?(view, "[data-role=crash-universe]")
    refute has_element?(view, "[data-role=crash-held]")
    assert has_element?(view, "#crash-windows-table tr[data-key='#{key}']")

    view |> element("[data-role=crash-list] a[data-list=winners]") |> render_click()
    assert_same_as_api(view, key, "winners", "catalogue")
  end
end
