defmodule PortfolixirWeb.Risk.CrashSectionTest do
  # What the Crashes section says for given windows, rendered as the Risk tab
  # renders it (ADR-0058 §9). Its events, its address and its lists against
  # the API stand in risk_crashes_live_test.exs, its look in
  # test/browser/crash_section_layout_test.exs. Every name and figure is
  # synthetic.
  # group: :crash_benchmark -- the world chooses the crash benchmark, one
  # settings row for the instance (`Portfolixir.LockTable` row 27).
  use Portfolixir.DataCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.CrashFixtures,
    only: [bear_market_world!: 0, choose_crash_benchmark!: 1, manual_window!: 3]

  import Portfolixir.WorldFixtures, only: [create_security!: 1, day: 1, put_quotes!: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, in_german: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.Risk.CrashSection

  # The section for a window, a list and „Im Depot“ or the whole catalogue;
  # `view_id` is the page's view, nil for none.
  defp section(view_id, window, list \\ "losers", universe \\ "catalogue") do
    render_component(CrashSection,
      id: "risk-crashes-section",
      params: %{"crash" => window, "crash_list" => list, "crash_universe" => universe},
      view_id: view_id,
      base_currency: "EUR"
    )
  end

  # The same section as the widget „Crashes“ draws it: the list and the
  # securities chosen in the widget's menu, the window alone in the section.
  defp widget(view_id, window, list, universe \\ "catalogue") do
    CrashSection
    |> render_component(
      id: "crash-widget-section",
      params: %{"crash" => window, "view" => to_string(view_id)},
      view_id: view_id,
      embedded: true,
      choice: %{"crash_list" => list, "crash_universe" => universe}
    )
    |> document()
  end

  # The window as the widget draws it: each figure's name, its value and the
  # line under it.
  defp window_figures(widget) do
    for cell <- Floki.find(widget, "[data-role=crash-window] .figure-grid__cell"),
        do:
          {text(cell, "dt"), text(cell, "[data-figure]"),
           cell |> Floki.find(".figure-grid__line") |> text()}
  end

  # The list's rows: the security, its return, the difference to the crash
  # benchmark and, for the rebounders, the days back.
  defp list_rows(html) do
    for row <- html |> document() |> Floki.find("table.crash-table tbody tr"),
        do: Enum.map(~w(.crash-name .crash-fig .crash-pp .crash-days), &text(row, &1))
  end

  # User story (ADR-0058 §5, F3):
  # As the operator,
  # I want the rebounders with the days each needed to its pre-crash close,
  # complete or provisional,
  # so that I see who recovered and whether the span is over.
  #
  # Acceptance criteria:
  # - Each row: the rise from the own low, the difference to the crash
  #   benchmark's in points, and the calendar days to the pre-crash close:
  #   0 when it never fell below it, „not yet“ when it is still under it.
  # - A finished recovery span: the window line names its end.
  # - An open one: „provisional“ and the day the span completes.
  test "the rebounders with their days back, over a finished and an open recovery span" do
    world = bear_market_world!()
    finished = section(world.view.id, world.bear, "rebounders")

    assert list_rows(finished) == [
             [
               "Synthetic Faller in depot",
               "+50.0%",
               "+38.9\u00A0pp",
               "Days to pre-crash close: 140"
             ],
             [
               "Synthetic Riser in depot",
               "+25.0%",
               "+13.9\u00A0pp",
               "Days to pre-crash close: 0"
             ],
             ["Synthetic Outsider", "+12.5%", "+1.4\u00A0pp", "Days to pre-crash close: not yet"]
           ]

    assert text(finished, "[data-role=crash-window]") ==
             "Unnamed detected High 2022-01-03 → low 2022-10-12 " <>
               "Synthetic Crash Index −25.0% in EUR recovered on 2023-06-01 " <>
               "Recovery measured to 2023-01-12 (low + 3 months)"

    open = section(world.view.id, world.recent, "rebounders", "depot")

    assert list_rows(open) == [
             ["Synthetic Riser", "+12.0%", "+4.7\u00A0pp", "Days to pre-crash close: 0"],
             ["Synthetic Faller", "+8.3%", "+1.1\u00A0pp", "Days to pre-crash close: not yet"]
           ]

    assert text(open, "[data-role=crash-window]") =~
             "Recovery measured to #{day(0)} provisional " <>
               "· complete on #{Date.shift(day(-40), month: 3)}"
  end

  # User story (ADR-0062, third amendment of 2027-01-01; board
  # ux-design-2027-01-01-sprint46/03):
  # As the operator reading „Crashes“ on a dashboard,
  # I want the fall chosen in one select, what it was in a few figures and the
  # list on one scale with its figures in columns,
  # so that the answer starts under the head and not under its switches.
  #
  # Acceptance criteria:
  # - The select names the window, its days and whether it was drawn by hand;
  #   the figures under it say what it does not: the crash benchmark's fall
  #   with its currency, the day it had recovered and, for the rebounders, the
  #   end of the recovery span with whether the span is over.
  # - The list's head says which list it is over which securities; each row has
  #   the return, the difference to the crash benchmark in points and, for the
  #   rebounders, the days until the old price was back, without a unit in the
  #   cells.
  # - A window drawn by hand has no fall of the benchmark to show; a running
  #   one has not recovered and says its low so far.
  # - The figures are the page's: the same ranking, drawn another way.
  test "the widget's window is one select and a few figures, its list one scale" do
    world = bear_market_world!()
    finished = widget(world.view.id, world.bear, "rebounders")

    assert texts(finished, "select option[selected]") == ["Unnamed · 2022-01-03–2022-10-12"]

    assert window_figures(finished) == [
             {"Crash benchmark", Format.signed_percentage(Decimal.new("-0.25")),
              "Synthetic Crash Index in EUR"},
             {"Recovered", "2023-06-01", ""},
             {"Recovery measured to", "2023-01-12", "low + 3 months"}
           ]

    assert texts(finished, "[data-role=measured] thead th") ==
             [
               "Rebounders in the whole catalogue",
               "Rise %",
               "vs. benchmark pp",
               "Days to pre-crash close"
             ]

    rows = Floki.find(finished, "[data-role=measured] tbody tr")

    parts = [
      "[data-name-slot]",
      "[data-role=crash-held]",
      "[data-role=crash-figure]",
      "[data-role=crash-difference]",
      "[data-role=crash-days] .measured__wide"
    ]

    assert for(row <- rows, do: Enum.flat_map(parts, &texts(row, &1))) == [
             ["Synthetic Faller", "in depot", "+50.0", "+38.9", "140"],
             ["Synthetic Riser", "in depot", "+25.0", "+13.9", "0"],
             ["Synthetic Outsider", "+12.5", "+1.4"]
           ]

    assert rows |> List.last() |> text("[data-role=crash-days]") == "not yet"

    manual = manual_window!("Synthetic War", ~D[2022-02-24], ~D[2022-03-09])
    drawn_by_hand = widget(world.view.id, manual, "losers", "depot")

    assert texts(drawn_by_hand, "select option[selected]") ==
             ["Synthetic War · 2022-02-24–2022-03-09 · manual"]

    assert window_figures(drawn_by_hand) == []

    running = widget(world.view.id, world.ongoing, "losers", "depot")
    assert hd(texts(running, "[data-role=measured] thead th")) == "Losers in depot"
    assert {"Recovered", "not yet", "Low so far #{day(-5)}"} in window_figures(running)
  end

  # User story (DESIGN.md, Crashes item 7):
  # As the operator reading a crash list,
  # I want its basis line short enough for one glance, in at most 25 words,
  # so that it says what was measured, against what and over which
  # securities, while the crash benchmark's own name stands in the „vs.“ head
  # and the windows' rule line.
  #
  # Acceptance criteria:
  # - What was measured: the fall; the rise to the recovery span's end, or to
  #   the last close, its day named, while the span is open.
  # - Against what: the crash benchmark by its role and its figure, never by
  #   its name, or that it has no price on those days.
  # - Over which securities: the catalogue's, the ones held today, or the
  #   ones the view holds today, as the API's computation basis names them.
  # - The same in German; each at most 25 words.
  test "the basis line names what was measured, against what and over which securities" do
    world = bear_market_world!()
    unpriced = manual_window!("Synthetic Early Fall", ~D[2019-01-02], ~D[2019-02-04])
    today_de = Format.date(day(0), "de")

    for {name, view_id, window, list, universe, english, german} <- [
          {"a fall over the catalogue", world.view.id, world.bear, "losers", "catalogue",
           "Basis: EUR price return from the window's high to its low · dashed: crash " <>
             "benchmark, same days (−25.0%) · only securities in the catalogue.",
           "Grundlage: Kursrendite in EUR, Hoch bis Tief des Fensters · gestrichelt: " <>
             "Crash-Benchmark, dieselben Tage (−25,0\u00A0%) · nur Wertpapiere im Katalog."},
          {"a finished recovery over what is held today", nil, world.bear, "rebounders", "depot",
           "Basis: EUR rise from own low to the recovery span's end · dashed: crash " <>
             "benchmark (+11.1%) · only securities held today.",
           "Grundlage: Anstieg in EUR vom eigenen Tief bis zum Ende der Erholungsspanne · " <>
             "gestrichelt: Crash-Benchmark (+11,1\u00A0%) · nur heute gehaltene Wertpapiere."},
          {"an open recovery over what the view holds", world.view.id, world.recent, "rebounders",
           "depot",
           "Basis: EUR rise from own low to the last close (#{day(0)}), span open · dashed: " <>
             "crash benchmark (+7.3%) · only securities the view holds today.",
           "Grundlage: Anstieg in EUR vom eigenen Tief bis zum letzten Schluss (#{today_de}), " <>
             "Spanne offen · gestrichelt: Crash-Benchmark (+7,3\u00A0%) · nur heute gehaltene " <>
             "Wertpapiere der Ansicht."},
          {"a fall before the crash benchmark's first close", nil, unpriced, "losers",
           "catalogue",
           "Basis: EUR price return from the window's high to its low · no comparison: crash " <>
             "benchmark unpriced · only securities in the catalogue.",
           "Grundlage: Kursrendite in EUR, Hoch bis Tief des Fensters · kein Vergleich: " <>
             "Crash-Benchmark ohne Kurs · nur Wertpapiere im Katalog."}
        ] do
      basis = fn -> text(section(view_id, window, list, universe), "[data-role=crash-basis]") end

      for {said, expected} <- [{basis.(), english}, {in_german(basis), german}] do
        assert said == expected, "#{name}: #{said}"
        assert said |> String.split() |> Enum.count(&(&1 =~ ~r/[\p{L}\p{N}]/u)) <= 25, name
      end
    end
  end

  # User story (FR-51):
  # As the operator showing the screen to someone,
  # I want the privacy mode to leave the Crashes section as it is,
  # so that percentages, dates and day counts stay readable while amounts
  # elsewhere hide.
  #
  # Acceptance criteria:
  # - The section renders the same with the privacy mode on and off, for
  #   the losers and the rebounders.
  test "the privacy mode leaves the section unchanged" do
    world = bear_market_world!()

    for list <- ~w(losers rebounders) do
      PrivacyMode.put(false)
      plain = section(world.view.id, world.bear, list)
      PrivacyMode.put(true)
      private = section(world.view.id, world.bear, list)

      assert private == plain, list
      refute private =~ "pf-mask", list
    end
  end

  # User story:
  # As the operator reading the app in German,
  # I want the section in the board's words,
  # so that it reads as the rest of the page.
  #
  # Acceptance criteria:
  # - The heading, the bar's labels and choices, the window's kind, the
  #   list's head and the windows' disclosure read in German.
  test "reads in German" do
    world = bear_market_world!()
    html = in_german(fn -> section(world.view.id, world.bear) end)

    for {selector, words} <- [
          {"h2", ["Crashes"]},
          {"label[for=crash-window]", ["Fenster"]},
          {"#crash-list-label", ["Liste"]},
          {"[data-role=crash-list] a", ["Verlierer", "Gewinner", "Erholer"]},
          {"#crash-universe-label", ["Wertpapiere"]},
          {"[data-role=crash-universe] a", ["Im Depot", "Ganzer Katalog"]},
          {"[data-role=crash-window] .badge", ["erkannt"]},
          {"table.crash-table thead .crash-plot", ["Kursrendite Hoch → Tief, EUR"]},
          {"#crash-windows summary", ["Crash-Fenster · 4 erkannt"]}
        ],
        do:
          assert(texts(html, selector) == words, "#{selector}: #{inspect(texts(html, selector))}")
  end

  # User story (#1366):
  # As the operator reading the crash windows on a phone,
  # I want each window as a row, as the app's phone lists are,
  # so that no table of seven columns scrolls sideways inside the section.
  #
  # Acceptance criteria:
  # - Every window, newest first: its name (or „unnamed“) over its high →
  #   low, the kind, for a detected one its longest gap, and the actions; on
  #   the right its decline over its recovery. (The 560 px swap is measured
  #   in Chromium by test/browser/crash_section_layout_test.exs.)
  # - Each action names its own window.
  test "every crash window is also a phone row with its actions" do
    world = bear_market_world!()
    war = manual_window!("Synthetic War", ~D[2022-02-24], ~D[2022-03-09])
    {:ok, _} = Crashes.name_window(Actor.owner_ui(), world.bear, %{"name" => "Synthetic Bear"})

    rows =
      section(world.view.id, world.bear)
      |> document()
      |> Floki.find("#crash-windows-phone-rows li.phone-row")

    parts = ~w(.phone-row__name .phone-row__ids .crash-window-row__actions .phone-row__figures)

    assert Enum.map(rows, fn row -> Enum.map(parts, &text(row, &1)) end) == [
             [
               "unnamed",
               "High #{day(-20)} → low #{day(-5)} provisional",
               "detected Gap, days: 15 Name",
               "−12.2% ongoing"
             ],
             [
               "unnamed",
               "High #{day(-60)} → low #{day(-40)}",
               "detected Gap, days: 20 Name",
               "−15.4% recovered on #{day(-20)}"
             ],
             ["Synthetic War", "High 2022-02-24 → low 2022-03-09", "manual Edit Delete", "—"],
             [
               "Synthetic Bear",
               "High 2022-01-03 → low 2022-10-12",
               "detected Gap, days: 282 Rename Delete name",
               "−25.0% recovered on 2023-06-01"
             ],
             [
               "unnamed",
               "High 2020-02-19 → low 2020-03-23",
               "detected Gap, days: 148 Name",
               "−30.0% recovered on 2020-08-18"
             ]
           ]

    for {row, key} <- Enum.zip(rows, [world.ongoing, world.recent, war, world.bear, world.spring]) do
      assert Floki.attribute(row, "data-key") == [key]
      assert row |> Floki.attribute("button", "phx-value-key") |> Enum.uniq() == [key]
    end
  end

  # User story (#1366):
  # As the operator reading the names without a window,
  # I want each name under the reason it has no window,
  # so that a name hidden only because another crash benchmark is chosen
  # does not read as if its closes had changed.
  #
  # Acceptance criteria:
  # - A name given for the current crash benchmark whose window the closes no
  #   longer start sits in a table of its own under that sentence.
  # - Names given for another benchmark sit in a table of their own under the
  #   sentence that the choice hides them, with no such remark beside each.
  # - The sentences read in German on a German page.
  test "the names without a window sit under the reason each has" do
    world = bear_market_world!()
    name! = &({:ok, _} = Crashes.name_window(Actor.owner_ui(), &1, %{"name" => &2}))
    name!.(world.bear, "Synthetic Bear 2022")

    # The closes change: the high moves a day, so no window starts on the
    # named day any more.
    put_quotes!(world.index, [{~D[2022-01-04], "121"}])

    former = create_security!(name: "Synthetic Old Index", ticker: "SOI")

    put_quotes!(former, [
      {~D[2023-07-31], "100"},
      {~D[2023-10-27], "85"},
      {~D[2024-03-01], "110"},
      {~D[2024-05-02], "95"}
    ])

    choose_crash_benchmark!(former)
    name!.("d:#{former.id}:2023-07-31", "Synthetic Correction")
    name!.("d:#{former.id}:2024-03-01", "Synthetic Dip")
    choose_crash_benchmark!(world.index)

    groups = fn ->
      for group <-
            section(world.view.id, world.recent)
            |> document()
            |> Floki.find("#crash-unmatched .crash-unmatched__group") do
        names =
          for row <- Floki.find(group, "tbody tr"),
              do: row |> Floki.find("td:not(.crash-actions)") |> Enum.map(&text/1)

        {Floki.attribute(group, "data-role"), text(group, "p.hint"), names}
      end
    end

    assert groups.() == [
             {["crash-unmatched-closes"],
              "1 name: the closes have changed, no detected window starts on this day any " <>
                "more. A name is never attached to another window by a guess.",
              [["Synthetic Bear 2022", "Synthetic Crash Index", "2022-01-03"]]},
             {["crash-unmatched-hidden"],
              "2 names: hidden because another crash benchmark is chosen; they return once " <>
                "their benchmark is the crash benchmark again.",
              [
                ["Synthetic Correction", "Synthetic Old Index", "2023-07-31"],
                ["Synthetic Dip", "Synthetic Old Index", "2024-03-01"]
              ]}
           ]

    assert Enum.map(in_german(groups), &elem(&1, 1)) == [
             "1 Name: Die Kurse haben sich geändert, an diesem Tag beginnt kein erkanntes " <>
               "Fenster mehr. Ein Name wird nie geraten einem anderen Fenster zugeordnet.",
             "2 Namen: ausgeblendet, weil ein anderer Crash-Benchmark gewählt ist; sie kehren " <>
               "zurück, sobald ihr Benchmark wieder Crash-Benchmark ist."
           ]
  end
end
